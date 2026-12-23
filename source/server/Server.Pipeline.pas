unit Server.Pipeline;

{ What a request goes through, whatever brought it - the HTTP listener or a test: request number, access log, size,
  how many at a time, CORS, who calls, may they, the input, the service, the answer. A failure anywhere is an answer
  in application/problem+json (RFC 9457) with the request's number. }

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.TypInfo,
  System.Generics.Collections,
  System.Json,
  Server.Auth,
  Server.Config,
  Server.Contract,
  Server.Counts,
  Server.Validation;
{$ENDREGION}

const
  JsonContentType = 'application/json; charset=utf-8';
  ProblemContentType = 'application/problem+json; charset=utf-8';

type
  { a request as the pipeline sees it }
  TServerRequest = class
  public
    Method: string;
    { as they came, still percent-encoded }
    Path, Query: string;
    Body: TBytes;
    { a body came, even one that is not in Body (a form with files is taken apart on the way) }
    HasBody: Boolean;
    PeerAddress: string;
    function Header(const AHeader: string): string; virtual; abstract;
  end;

  TServerAnswer = class
  strict private
    FHeaders: TStringList;
  public
    Status: Integer;
    ContentType, Body: string;
    { the connection takes no more requests }
    ClosesConnection: Boolean;
    constructor Create;
    destructor Destroy; override;
    procedure SetHeader(const AHeader, AValue: string);
    procedure SetJson(AStatus: Integer; const AJson: string);
    procedure SetProblem(AStatus: Integer; const ADetail, ARequestId: string; const AFaults: TInputFaults = nil);
    { Name=value }
    property Headers: TStringList read FHeaders;
  end;

  { a route at its full address }
  TPipelineRoute = class
  strict private
    FCounts: TRequestCounts;
  public
    ServiceName: string;
    { /orders/:id }
    FullPath: string;
    Segments: TArray<string>;
    Route: TServiceRoute;
    { the service's and the route's; none for an anonymous one }
    Roles: TArray<string>;
    constructor Create;
    destructor Destroy; override;
    { the path with its names left out: two routes with one shape and one method are in each other's way }
    function Shape: string;
    property Counts: TRequestCounts read FCounts;
  end;

  { a service that was started }
  TPipelineService = class
  public
    Name: string;
    PackageName: string;
    Service: TLumiService;
    Routes: TServiceRoutes;
    { the record of its settings; nil: it reads none }
    SettingsType: PTypeInfo;
    constructor Create(const ARegistration: TServiceRegistration);
    destructor Destroy; override;
  end;

  { what the log and the counts say of a request, found out on its way }
  TRequestTrace = record
    Route: TPipelineRoute;
    UserName: string;
    { not one of the health addresses: those are asked all the time by whatever watches the server }
    IsCounted: Boolean;
  end;

  TServicePipeline = class
  strict private
    FActive: Integer;
    FConfig: TServerConfig;
    FCounts: TRequestCounts;
    FDescribing: Boolean;
    FDraining, FRetiring: Boolean;
    FOpenApi: string;
    FReady: Boolean;
    FRoutes: TObjectList<TPipelineRoute>;
    FServices: TObjectList<TPipelineService>;
    FSource: TDatabaseSource;
    FTokens: TTokenReader;
    procedure AddRoute(const AServiceName: string; ARoute: TServiceRoute; const AServiceRoles: TArray<string>);
    { the user the request may be served for; raises what refuses it }
    procedure Authorize(ARoute: TPipelineRoute; AUser: TServiceUser);
    procedure CallService(ARoute: TPipelineRoute; ARequest: TServerRequest; AAnswer: TServerAnswer;
      const ARequestId: string; AUser: TServiceUser);
    { True: the request was CORS's own question and is answered }
    function DoCors(ARequest: TServerRequest; AAnswer: TServerAnswer): Boolean;
    function DoHealth(ARequest: TServerRequest; AAnswer: TServerAnswer; const ARequestId: string): Boolean;
    procedure DoRequest(ARequest: TServerRequest; AAnswer: TServerAnswer; const ARequestId: string;
      var ATrace: TRequestTrace);
    procedure DoServices(ARequest: TServerRequest; AAnswer: TServerAnswer; const ARequestId: string;
      var ATrace: TRequestTrace);
    function GetReady: Boolean;
    procedure StartService(AService: TPipelineService; AChecking: Boolean);
    { nil: no route of this method; AAllowed: the methods the address has }
    function FindRoute(const AMethod: string; const ASegments: TArray<string>; out AAllowed: string): TPipelineRoute;
    function ReadBody(ARequest: TServerRequest): TJsonObject;
  protected
    { nil: no token; raises a 401 for one that is not to be trusted }
    function Authenticate(ARequest: TServerRequest): TServiceUser; virtual;
    { before anything else; True: the request is answered. An EServiceError is an answer as well }
    function AnswerFirst(ARequest: TServerRequest; AAnswer: TServerAnswer; const ARequestId: string): Boolean; virtual;
    { the line of the access log }
    procedure WriteAccess(ARequest: TServerRequest; AAnswer: TServerAnswer; const ALine: string;
      AElapsedMs: Int64); virtual;
  public
    { ASource and ATokens are the caller's; both may be nil. ADescribing: the services are added for their shape, AConfig
      says nothing of them }
    constructor Create(AConfig: TServerConfig; ASource: TDatabaseSource; ATokens: TTokenReader;
      ADescribing: Boolean = False);
    destructor Destroy; override;

    { makes the service, starts it and takes its routes in; EServiceSetup says what is wrong with it }
    procedure AddService(const ARegistration: TServiceRegistration; AChecking: Boolean);
    { every service is started: from now on ready }
    procedure SetReady;
    { no request more; those under way go on }
    procedure BeginDrain;
    { True when none is under way any more }
    function WaitUntilIdle(ASeconds: Integer): Boolean;

    { never raises }
    procedure Handle(ARequest: TServerRequest; AAnswer: TServerAnswer);
    { an answer to what never became a request (a broken one, one too large) }
    procedure Refuse(AStatus: Integer; const AText, APeerAddress: string; AAnswer: TServerAnswer);

    { the document at /openapi.json; '' for none }
    property OpenApi: string read FOpenApi write FOpenApi;
    property ActiveRequests: Integer read FActive;
    { of all requests but those for the health addresses }
    property Counts: TRequestCounts read FCounts;
    { another worker takes the new connections: those there are answered as ever, and closed with their next answer }
    procedure BeginRetire;
    { the keys the tokens are checked with are there }
    function HasKeys: Boolean;
    property Draining: Boolean read FDraining;
    { it serves: started, with the keys of the tokens, not stopping }
    property Ready: Boolean read GetReady;
    property Services: TObjectList<TPipelineService> read FServices;
    property Routes: TObjectList<TPipelineRoute> read FRoutes;
  end;

{ the reason phrase of a status }
function StatusTitle(AStatus: Integer): string;
{ the values of an address after the ?, decoded; the caller's to free }
function QueryValues(const AQuery: string): TStringList;

implementation

{$REGION 'uses'}
uses
  System.DateUtils,
  System.Diagnostics,
  System.Log,
  Net.TextDecode,
  Server.Databases,
  Server.Secrets;
{$ENDREGION}

const
  LogTag = 'request';
  AccessTag = 'access';
  RetrySeconds = '1';
  RequestIdHeader = 'X-Request-Id';
  { no service's: a name of one has no point in it }
  OpenApiAddress = '/openapi.json';
  LongestRequestId = 64;
  { a request past this is told in the log: it holds a place others wait for }
  SlowMilliseconds = 10000;

function StatusTitle(AStatus: Integer): string;
begin
  Result := case AStatus of
    400: 'Bad Request';
    401: 'Unauthorized';
    403: 'Forbidden';
    404: 'Not Found';
    405: 'Method Not Allowed';
    408: 'Request Timeout';
    409: 'Conflict';
    410: 'Gone';
    412: 'Precondition Failed';
    413: 'Content Too Large';
    414: 'URI Too Long';
    415: 'Unsupported Media Type';
    422: 'Unprocessable Content';
    428: 'Precondition Required';
    429: 'Too Many Requests';
    431: 'Request Header Fields Too Large';
    500: 'Internal Server Error';
    501: 'Not Implemented';
    502: 'Bad Gateway';
    503: 'Service Unavailable';
    504: 'Gateway Timeout';
  else
    'Error';
end;

type
  { an answer that is not the service's: raised within the pipeline only }
  ERefused = class(EServiceError)
  public
    Faults: TInputFaults;
  end;

function Refusal(AStatus: Integer; const AText: string; const AFaults: TInputFaults = nil): ERefused;
begin
  Result := ERefused.Create(AStatus, AText);
  Result.Faults := AFaults;
end;

{ TServerAnswer }

constructor TServerAnswer.Create;
begin
  inherited Create;
  FHeaders := TStringList.Create;
  Status := 500;
end;

destructor TServerAnswer.Destroy;
begin
  FHeaders.Free;
  inherited Destroy;
end;

procedure TServerAnswer.SetHeader(const AHeader, AValue: string);
begin
  FHeaders.Values[AHeader] := AValue;
end;

procedure TServerAnswer.SetJson(AStatus: Integer; const AJson: string);
begin
  Status := AStatus;
  Body := AJson;
  ContentType := if AJson = '' then '' else JsonContentType;
end;

procedure TServerAnswer.SetProblem(AStatus: Integer; const ADetail, ARequestId: string; const AFaults: TInputFaults);
begin
  var Problem := autofree TJsonObject.Create;
  Problem.S['type'] := 'about:blank';
  Problem.S['title'] := StatusTitle(AStatus);
  Problem.I['status'] := AStatus;
  if ADetail <> '' then
    Problem.S['detail'] := HideSecrets(ADetail);
  Problem.S['requestId'] := ARequestId;
  for var Fault in AFaults do
  begin
    var Entry := Problem.A['errors'].AddObject;
    Entry.S['field'] := Fault.Field;
    Entry.S['rule'] := Fault.Rule;
    Entry.S['text'] := Fault.Text;
  end;

  Status := AStatus;
  ContentType := ProblemContentType;
  Body := Problem.ToJSON;
end;

{ TPipelineRoute }

constructor TPipelineRoute.Create;
begin
  inherited Create;
  FCounts := TRequestCounts.Create;
end;

destructor TPipelineRoute.Destroy;
begin
  FCounts.Free;
  inherited Destroy;
end;

function TPipelineRoute.Shape: string;
begin
  Result := '';
  for var Segment in Segments do
    Result := Result + '/' + (if Segment.StartsWith(':') then ':' else Segment);
end;

{ addresses }

function HexDigit(ACharacter: Char): Integer;
begin
  Result := case ACharacter of
    '0'..'9': Ord(ACharacter) - Ord('0');
    'a'..'f': Ord(ACharacter) - Ord('a') + 10;
    'A'..'F': Ord(ACharacter) - Ord('A') + 10;
  else
    -1;
end;

{ %EA%B0%80 to its text; in a query + is a blank }
function DecodePart(const AText: string; AInQuery: Boolean): string;
begin
  var Source := TEncoding.UTF8.GetBytes(AText);
  var Decoded: TBytes := nil;
  SetLength(Decoded, Length(Source));
  var Count := 0;
  var Place := 0;
  while Place < Length(Source) do
  begin
    var Value := Source[Place];
    if Value = Ord('%') then
    begin
      var High4 := if Place + 2 < Length(Source) then HexDigit(Chr(Source[Place + 1])) else -1;
      var Low4 := if Place + 2 < Length(Source) then HexDigit(Chr(Source[Place + 2])) else -1;
      if (High4 < 0) or (Low4 < 0) then
        raise Refusal(400, 'the address has a broken % code');
      Value := High4 * 16 + Low4;
      Inc(Place, 2);
    end
    else if AInQuery and (Value = Ord('+')) then
      Value := Ord(' ');
    Decoded[Count] := Value;
    Inc(Count);
    Inc(Place);
  end;

  if not TryUtf8Decode(Decoded, 0, Count, Result) or Result.Contains(#0) then
    raise Refusal(400, 'the address is not UTF-8 text');
end;

{ /orders/7 -> orders, 7; a / at the end counts for nothing }
function PathSegments(const APath: string): TArray<string>;
begin
  Result := nil;
  var Text := APath;
  if Text.StartsWith('/') then
    Text := Text.Substring(1);
  if Text.EndsWith('/') then
    Text := Text.Substring(0, Length(Text) - 1);
  if Text <> '' then
    Result := Text.Split(['/']);
end;

function QueryValues(const AQuery: string): TStringList;
begin
  Result := TStringList.Create;
  try
    for var Part in AQuery.Split(['&']) do
    begin
      if Part = '' then
        Continue;
      var Equal := Part.IndexOf('=');
      var Key := if Equal < 0 then Part else Part.Substring(0, Equal);
      var Value := if Equal < 0 then '' else Part.Substring(Equal + 1);
      Key := DecodePart(Key, True);
      { the first of a name counts; = in a name would be read as the value's }
      if (Key <> '') and not Key.Contains('=') and (Result.IndexOfName(Key) < 0) then
        Result.Add(Key + '=' + DecodePart(Value, True));
    end;
  except
    Result.Free;
    raise;
  end;
end;

{ the number a proxy in front gave is kept when it is one; it goes to the log and back as it is }
function RequestIdOf(const AGiven: string): string;
begin
  var IsGood := (AGiven <> '') and (Length(AGiven) <= LongestRequestId);
  for var Character in AGiven do
    IsGood := IsGood and CharInSet(Character, ['0'..'9', 'a'..'z', 'A'..'Z', '-', '_', '.']);
  if IsGood then
    Exit(AGiven);
  Result := TGUID.NewGuid.ToString.Replace('{', '').Replace('}', '').Replace('-', '').ToLower;
end;

{ a line of the log stays one line whatever the caller put into the address }
function OneLine(const AText: string): string;
begin
  Result := AText;
  for var I := 1 to Length(Result) do
    if Ord(Result[I]) < 32 then
      Result[I] := '?';
end;

{ TPipelineService }

constructor TPipelineService.Create(const ARegistration: TServiceRegistration);
begin
  inherited Create;
  Name := ARegistration.Name;
  PackageName := ARegistration.PackageName;
  Service := ARegistration.ServiceClass.Create;
  Routes := TServiceRoutes.Create(Name);
end;

destructor TPipelineService.Destroy;
begin
  { the routes hold the service's methods }
  Routes.Free;
  Service.Free;
  inherited Destroy;
end;

{ TServicePipeline }

constructor TServicePipeline.Create(AConfig: TServerConfig; ASource: TDatabaseSource; ATokens: TTokenReader;
  ADescribing: Boolean);
begin
  inherited Create;
  FDescribing := ADescribing;
  FCounts := TRequestCounts.Create;
  FConfig := AConfig;
  FSource := ASource;
  FTokens := ATokens;
  FRoutes := TObjectList<TPipelineRoute>.Create(True);
  FServices := TObjectList<TPipelineService>.Create(True);
end;

destructor TServicePipeline.Destroy;
begin
  FRoutes.Free;
  FServices.Free;
  FCounts.Free;
  inherited Destroy;
end;

{ letters, digits and - : what an address carries without a code }
function IsServiceName(const AText: string): Boolean;
begin
  Result := AText <> '';
  for var Character in AText do
    Result := Result and CharInSet(Character, ['0'..'9', 'a'..'z', '-']);
end;

procedure TServicePipeline.StartService(AService: TPipelineService; AChecking: Boolean);
begin
  var Settings := FConfig.ServiceSettings(AService.Name);
  var Host := autofree TServiceHost.Create(AService.Name, Settings, AChecking, FDescribing);
  try
    AService.Service.Start(Host);
  except
    { settings were asked for and there are none to give: the shape is known all the same }
    if not (FDescribing and Host.SettingsRead) then
      raise;
  end;
  AService.SettingsType := Host.SettingsType;
  if (Settings <> nil) and not Host.SettingsRead then
    raise EServiceSetup.Create('the configuration has settings the service does not read');
end;

procedure TServicePipeline.AddService(const ARegistration: TServiceRegistration; AChecking: Boolean);
begin
  var Name := ARegistration.Name;
  if not IsServiceName(Name) or (Name = 'health') then
    raise EServiceSetup.CreateFmt('service "%s": the name must be of a-z, 0-9 and -, and not "health"', [Name]);
  if ARegistration.ContractVersion <> ServiceContractVersion then
    raise EServiceSetup.CreateFmt('service "%s" was built for contract %d, the server has %d: build it again',
      [Name, ARegistration.ContractVersion, ServiceContractVersion]);

  try
    var Added := TPipelineService.Create(ARegistration);
    FServices.Add(Added);
    StartService(Added, AChecking);

    var Declared := Added.Routes;
    Added.Service.Routes(Declared);
    if Declared.Items.Count = 0 then
      raise EServiceSetup.Create('it has no route');
    for var Database in Declared.Databases do
      if not FDescribing and not FConfig.Databases.ContainsKey(Database) then
        raise EServiceSetup.CreateFmt('it uses the database "%s", which the configuration does not have', [Database]);
    for var Route in Declared.Items do
      AddRoute(Name, Route, Declared.Roles);
  except
    on E: Exception do
      raise EServiceSetup.CreateFmt('service "%s": %s', [Name, E.Message]);
  end;
end;

procedure TServicePipeline.AddRoute(const AServiceName: string; ARoute: TServiceRoute;
  const AServiceRoles: TArray<string>);
begin
  if ARoute.Anonymous and (Length(ARoute.Roles) > 0) then
    raise EServiceSetup.CreateFmt('%s "%s": anonymous and with a role', [ARoute.Method, ARoute.Path]);

  var Added := TPipelineRoute.Create;
  FRoutes.Add(Added);
  Added.ServiceName := AServiceName;
  Added.FullPath := '/' + AServiceName + (if ARoute.Path = '/' then '' else ARoute.Path);
  Added.Segments := PathSegments(Added.FullPath);
  Added.Route := ARoute;
  if not ARoute.Anonymous then
    Added.Roles := AServiceRoles + ARoute.Roles;

  var Names := autofree TStringList.Create;
  for var Segment in Added.Segments do
    if (Segment = '') or (Segment = ':') then
      raise EServiceSetup.CreateFmt('%s "%s": an empty part in the path', [ARoute.Method, ARoute.Path])
    else if Segment.StartsWith(':') then
    begin
      if Names.IndexOf(Segment) >= 0 then
        raise EServiceSetup.CreateFmt('%s "%s": %s twice', [ARoute.Method, ARoute.Path, Segment]);
      Names.Add(Segment);
    end;

  for var Other in FRoutes do
    if (Other <> Added) and (Other.Route.Method = ARoute.Method) and (Other.Shape = Added.Shape) then
      raise EServiceSetup.CreateFmt('%s %s and %s are the same address', [ARoute.Method, Other.FullPath,
        Added.FullPath]);
end;

procedure TServicePipeline.SetReady;
begin
  FReady := True;
end;

procedure TServicePipeline.BeginDrain;
begin
  FDraining := True;
end;

function TServicePipeline.GetReady: Boolean;
begin
  Result := FReady and not FDraining and HasKeys;
end;

procedure TServicePipeline.BeginRetire;
begin
  FRetiring := True;
end;

function TServicePipeline.HasKeys: Boolean;
begin
  Result := (FTokens = nil) or FTokens.IsReady;
end;

function TServicePipeline.WaitUntilIdle(ASeconds: Integer): Boolean;
begin
  var Watch := TStopwatch.StartNew;
  while (FActive > 0) and (Watch.ElapsedMilliseconds < Int64(ASeconds) * 1000) do
    Sleep(20);
  Result := FActive = 0;
end;

function TServicePipeline.FindRoute(const AMethod: string; const ASegments: TArray<string>;
  out AAllowed: string): TPipelineRoute;
begin
  Result := nil;
  AAllowed := '';
  var Allowed := autofree TStringList.Create;
  Allowed.StrictDelimiter := True;
  for var Candidate in FRoutes do
  begin
    var Fits := Length(Candidate.Segments) = Length(ASegments);
    if Fits then
      for var I := 0 to High(ASegments) do
        Fits := Fits and (Candidate.Segments[I].StartsWith(':') or (Candidate.Segments[I] = ASegments[I]));
    if not Fits then
      Continue;

    if Allowed.IndexOf(Candidate.Route.Method) < 0 then
      Allowed.Add(Candidate.Route.Method);
    if Candidate.Route.Method <> AMethod then
      Continue;

    { the first part that differs decides: /orders/new before /orders/:id }
    if Result = nil then
      Result := Candidate
    else
      for var I := 0 to High(ASegments) do
        if Candidate.Segments[I].StartsWith(':') <> Result.Segments[I].StartsWith(':') then
        begin
          if Result.Segments[I].StartsWith(':') then
            Result := Candidate;
          Break;
        end;
  end;
  if Allowed.IndexOf('GET') >= 0 then
    Allowed.Add('HEAD');
  AAllowed := string.Join(', ', Allowed.ToStringArray);
end;

function TServicePipeline.Authenticate(ARequest: TServerRequest): TServiceUser;
begin
  Result := nil;
  var Given := ARequest.Header('Authorization');
  if Given = '' then
    Exit;

  if Given.StartsWith('Bearer ', True) and (FTokens <> nil) then
    Result := FTokens.ReadUser(Given.Substring(7).Trim);
  if Result = nil then
    raise Refusal(401, 'the token is not valid');
end;

procedure TServicePipeline.Authorize(ARoute: TPipelineRoute; AUser: TServiceUser);
begin
  if ARoute.Route.Anonymous then
    Exit;
  if AUser.IsAnonymous then
    raise Refusal(401, 'a token is needed');

  for var Asked in ARoute.Roles do
  begin
    var Has := False;
    for var Role in Asked.Split(['|']) do
      Has := Has or AUser.HasRole(Role);
    if not Has then
      raise Refusal(403, 'the caller has not the role this needs');
  end;
end;

function TServicePipeline.ReadBody(ARequest: TServerRequest): TJsonObject;
begin
  if not ARequest.HasBody then
    raise Refusal(400, 'the request has no body');

  { the part before "; charset=..." }
  var MediaType := ARequest.Header('Content-Type').ToLower;
  var Semicolon := MediaType.IndexOf(';');
  if Semicolon >= 0 then
    MediaType := MediaType.Substring(0, Semicolon);
  MediaType := MediaType.Trim;
  if (MediaType <> 'application/json') and
    not (MediaType.StartsWith('application/') and MediaType.EndsWith('+json')) then
    raise Refusal(415, 'the body must be application/json');

  var Text: string;
  if not TryUtf8Decode(ARequest.Body, Text) then
    raise Refusal(400, 'the body is not UTF-8 text');
  if Text.StartsWith(#$FEFF) then
    Text := Text.Substring(1);

  var Parsed: TJsonBaseObject := nil;
  try
    Parsed := TJsonBaseObject.Parse(Text);
  except
    { the parser's own words may quote the body }
    on E: EJsonParserException do
      raise Refusal(400, Format('the body is not JSON: line %d, column %d', [E.LineNum, E.Column]));
  end;
  if not (Parsed is TJsonObject) then
  begin
    Parsed.Free;
    raise Refusal(400, 'the body must be a JSON object');
  end;
  Result := TJsonObject(Parsed);
end;

procedure TServicePipeline.CallService(ARoute: TPipelineRoute; ARequest: TServerRequest; AAnswer: TServerAnswer;
  const ARequestId: string; AUser: TServiceUser);
begin
  var Declared := ARoute.Route;
  var PathValues := TStringList.Create;
  var Query := TStringList.Create;
  var Call := autofree TServiceCall.Create(ARequestId, AUser, PathValues, Query, FSource, FConfig.Limits.pageRows);
  var QueryGiven := autofree QueryValues(ARequest.Query);
  Query.Assign(QueryGiven);

  var Input := autofree if Declared.Input <> nil then ReadBody(ARequest)
    else if Declared.Query <> nil then QueryInput(Query, Declared.Query) else nil;
  var InputNames: TArray<string> := nil;
  if Input <> nil then
  begin
    for var I := 0 to Input.Count - 1 do
      InputNames := InputNames + [Input.Names[I]];
    var Faults := CheckInput(Input, if Declared.Input <> nil then Declared.Input else Declared.Query);
    if Length(Faults) > 0 then
      raise Refusal(400, 'the input is not valid: ' + FaultsText(Faults), Faults);
  end;

  var Given := PathSegments(ARequest.Path);
  for var I := 0 to High(ARoute.Segments) do
    if ARoute.Segments[I].StartsWith(':') then
      PathValues.Add(ARoute.Segments[I].Substring(1) + '=' + DecodePart(Given[I], False));
  Call.SetInputNames(InputNames);

  AAnswer.SetJson(Declared.Status, Declared.Work(Call, Input));
end;

function TServicePipeline.DoCors(ARequest: TServerRequest; AAnswer: TServerAnswer): Boolean;
begin
  Result := False;
  var Origin := ARequest.Header('Origin');
  if (Origin = '') or (Length(FConfig.Cors.origins) = 0) then
    Exit;

  AAnswer.SetHeader('Vary', 'Origin');
  var IsAllowed := False;
  for var Allowed in FConfig.Cors.origins do
    IsAllowed := IsAllowed or (Allowed = '*') or SameText(Allowed, Origin);
  if not IsAllowed then
    Exit;

  AAnswer.SetHeader('Access-Control-Allow-Origin', OneLine(Origin));
  AAnswer.SetHeader('Access-Control-Expose-Headers', RequestIdHeader);
  if (ARequest.Method <> 'OPTIONS') or (ARequest.Header('Access-Control-Request-Method') = '') then
    Exit;

  AAnswer.SetHeader('Access-Control-Allow-Methods', 'GET, POST, PUT, PATCH, DELETE');
  AAnswer.SetHeader('Access-Control-Allow-Headers', 'Authorization, Content-Type, ' + RequestIdHeader);
  AAnswer.SetHeader('Access-Control-Max-Age', '600');
  AAnswer.SetJson(204, '');
  Result := True;
end;

function TServicePipeline.DoHealth(ARequest: TServerRequest; AAnswer: TServerAnswer;
  const ARequestId: string): Boolean;
begin
  var IsLive := ARequest.Path = '/health/live';
  Result := IsLive or (ARequest.Path = '/health/ready');
  if not Result then
    Exit;

  AAnswer.SetHeader('Cache-Control', 'no-store');
  if (ARequest.Method <> 'GET') and (ARequest.Method <> 'HEAD') then
  begin
    AAnswer.SetHeader('Allow', 'GET, HEAD');
    AAnswer.SetProblem(405, '', ARequestId);
  end
  else if IsLive then
    AAnswer.SetJson(200, '{"status":"live"}')
  else if FDraining then
    AAnswer.SetProblem(503, 'the server is stopping', ARequestId)
  else if not Ready then
    AAnswer.SetProblem(503, 'the server is starting', ARequestId)
  else
    AAnswer.SetJson(200, '{"status":"ready"}');
end;

procedure TServicePipeline.DoServices(ARequest: TServerRequest; AAnswer: TServerAnswer; const ARequestId: string;
  var ATrace: TRequestTrace);
begin
  if DoCors(ARequest, AAnswer) then
    Exit;

  { a service's method has no HEAD: it is the GET, and the listener sends no body }
  var Method := if ARequest.Method = 'HEAD' then 'GET' else ARequest.Method;
  if (FOpenApi <> '') and (ARequest.Path = OpenApiAddress) and (Method = 'GET') then
  begin
    AAnswer.SetJson(200, FOpenApi);
    Exit;
  end;

  var Segments := PathSegments(ARequest.Path);
  for var I := 0 to High(Segments) do
    Segments[I] := DecodePart(Segments[I], False);
  var Allowed: string;
  var Route := FindRoute(Method, Segments, Allowed);
  if Route = nil then
  begin
    if Allowed = '' then
      raise Refusal(404, 'there is nothing at this address');
    AAnswer.SetHeader('Allow', Allowed);
    if Method = 'OPTIONS' then
    begin
      AAnswer.SetJson(204, '');
      Exit;
    end;
    raise Refusal(405, 'this address takes ' + Allowed);
  end;
  ATrace.Route := Route;

  var User := Authenticate(ARequest);
  if User = nil then
    User := TServiceUser.Create('', nil);
  try
    ATrace.UserName := User.Name;
    Authorize(Route, User);
    CallService(Route, ARequest, AAnswer, ARequestId, User);
  finally
    User.Free;
  end;
end;

procedure TServicePipeline.DoRequest(ARequest: TServerRequest; AAnswer: TServerAnswer; const ARequestId: string;
  var ATrace: TRequestTrace);
begin
  if AnswerFirst(ARequest, AAnswer, ARequestId) or DoHealth(ARequest, AAnswer, ARequestId) then
    Exit;
  ATrace.IsCounted := True;
  if Length(ARequest.Body) > FConfig.Limits.bodyBytes then
    raise Refusal(413, Format('the body is larger than %d bytes', [FConfig.Limits.bodyBytes]));

  { counted before looking at the draining: a stop that sees none under way has none coming either }
  var Active := AtomicIncrement(FActive);
  try
    if FDraining then
    begin
      AAnswer.ClosesConnection := True;
      raise Refusal(503, 'the server is stopping');
    end;
    if Active > FConfig.Limits.concurrentRequests then
      raise Refusal(503, 'the server is busy');
    DoServices(ARequest, AAnswer, ARequestId, ATrace);
  finally
    AtomicDecrement(FActive);
  end;
end;

function TServicePipeline.AnswerFirst(ARequest: TServerRequest; AAnswer: TServerAnswer;
  const ARequestId: string): Boolean;
begin
  Result := False;
end;

procedure TServicePipeline.WriteAccess(ARequest: TServerRequest; AAnswer: TServerAnswer; const ALine: string;
  AElapsedMs: Int64);
begin
  if AElapsedMs >= SlowMilliseconds then
    TLog.Instance.Warn(ALine + ' slow', AccessTag)
  else
    TLog.Instance.Info(ALine, AccessTag);
end;

procedure TServicePipeline.Handle(ARequest: TServerRequest; AAnswer: TServerAnswer);
begin
  var Watch := TStopwatch.StartNew;
  var RequestId := RequestIdOf(ARequest.Header(RequestIdHeader));
  var Trace := Default(TRequestTrace);
  AAnswer.SetHeader(RequestIdHeader, RequestId);
  AAnswer.SetHeader('X-Content-Type-Options', 'nosniff');

  try
    DoRequest(ARequest, AAnswer, RequestId, Trace);
  except
    on E: ERefused do
      AAnswer.SetProblem(E.Status, E.Message, RequestId, E.Faults);
    on E: EServiceError do
      { a status that is no error's would make a failure look like a success }
      if (E.Status >= 400) and (E.Status <= 599) then
        AAnswer.SetProblem(E.Status, E.Message, RequestId)
      else
      begin
        TLog.Instance.Error(HideSecrets(Format('%s EServiceError with status %d: %s', [RequestId, E.Status,
          OneLine(E.Message)])), LogTag);
        AAnswer.SetProblem(500, '', RequestId);
      end;
    on E: EDatabaseBusy do
    begin
      TLog.Instance.Warn(HideSecrets($'{RequestId} {OneLine(E.Message)}'), LogTag);
      AAnswer.SetProblem(503, 'the server is busy', RequestId);
    end;
    on E: Exception do
    begin
      TLog.Instance.Error(HideSecrets(Format('%s %s %s failed: %s: %s', [RequestId, ARequest.Method,
        OneLine(ARequest.Path), E.ClassName, OneLine(E.Message)])), LogTag);
      AAnswer.SetProblem(500, '', RequestId);
    end;
  end;

  if AAnswer.Status = 401 then
    AAnswer.SetHeader('WWW-Authenticate', 'Bearer');
  if AAnswer.Status = 503 then
    AAnswer.SetHeader('Retry-After', RetrySeconds);
  if FDraining or FRetiring then
    AAnswer.ClosesConnection := True;

  var Microseconds := Watch.ElapsedTicks * 1000000 div TStopwatch.Frequency;
  if Trace.IsCounted then
    FCounts.Add(AAnswer.Status, Microseconds);
  if Trace.Route <> nil then
    Trace.Route.Counts.Add(AAnswer.Status, Microseconds);

  var Elapsed := Microseconds div 1000;
  { without what is after the ? : people put names and numbers of persons there }
  var Line := Format('%s %s %s %d %dms %s %s', [RequestId, OneLine(ARequest.Method), OneLine(ARequest.Path),
    AAnswer.Status, Elapsed, ARequest.PeerAddress, if Trace.UserName = '' then '-' else OneLine(Trace.UserName)]);
  WriteAccess(ARequest, AAnswer, HideSecrets(Line), Elapsed);
end;

procedure TServicePipeline.Refuse(AStatus: Integer; const AText, APeerAddress: string; AAnswer: TServerAnswer);
begin
  var RequestId := RequestIdOf('');
  AAnswer.SetHeader(RequestIdHeader, RequestId);
  { a failure of the listener's own: its text is for the log }
  if AStatus >= 500 then
    TLog.Instance.Error(HideSecrets(Format('%s the listener failed: %s', [RequestId, OneLine(AText)])), LogTag);
  AAnswer.SetProblem(AStatus, if AStatus >= 500 then '' else AText, RequestId);
  AAnswer.ClosesConnection := True;
  TLog.Instance.Info(Format('%s refused %d %s', [RequestId, AStatus, APeerAddress]), AccessTag);
end;

end.
