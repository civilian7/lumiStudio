unit Net.Http.Router;

{ Which handler answers a request: a tree with one level for each segment of the path. A literal segment goes before a
  parameter, a parameter before the rest of the path; within one pattern the order of registration counts.

  Nodes, routes and middlewares are only ever added, and linked in when they are complete. So requests read the tree
  without a lock while somebody adds to it; a route that is no longer wanted is switched off (Enabled). }

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.SyncObjs,
  System.Generics.Collections,
  Net.Types,
  Net.Text,
  Net.Http.Exchange;
{$ENDREGION}

type
  THttpRouter = class;

  /// <summary>One registered route. Owned by the router.</summary>
  THttpRoute = class
  strict private
    FRouter: THttpRouter;
    FMethods: TArray<string>;
    FPattern: string;
    FNames: TArray<string>;
    FHandler: THttpHandler;
    FMaxBodyBytes: Int64;
    FEnabled: Boolean;
    procedure SetMaxBodyBytes(AValue: Int64);
  private
    FOrder: Integer;
    FNextRoute: THttpRoute;
  public
    constructor Create(ARouter: THttpRouter; const AMethods: TArray<string>; const APattern: string;
      const ANames: TArray<string>; const AHandler: THttpHandler);
    function Takes(const AMethod: string): Boolean;
    property Pattern: string read FPattern;
    property Methods: TArray<string> read FMethods;
    property ParameterNames: TArray<string> read FNames;
    property Handler: THttpHandler read FHandler;
    /// <summary>Body limit of this route. -1 means the server's, 0 means none. Compared before the body is received. It is
    /// honored even if the server's OnRequest is set, but only for a route attached to that server's Router.</summary>
    property MaxBodyBytes: Int64 read FMaxBodyBytes write SetMaxBodyBytes;
    /// <summary>Turned off, it is as if it did not exist. Change it at any time.</summary>
    property Enabled: Boolean read FEnabled write FEnabled;
  end;

  /// <summary>A tree of path segments. Routes can be registered even while the server is running.
  ///   Patterns: literal segments (ASCII case-insensitive), ":name" (one segment), "*" or ":name(*)" as the last segment
  ///   (all of the remaining path, also empty).
  ///   A trailing slash of the request path makes no difference.</summary>
  THttpRouter = class
  strict private
    const
      MaxParameters = 32;
    type
      TNodeKind = (rnLiteral, rnParameter, rnRest);
      TNode = class
        Kind: TNodeKind;
        { lower case }
        Text: string;
        FirstChild: TNode;
        NextSibling: TNode;
        FirstRoute: THttpRoute;
      end;
      TMiddleware = class
        { lower case, without a slash at its end; empty: all }
        Prefix: string;
        Handler: THttpHandler;
        Following: TMiddleware;
      end;
      TSpan = record
        First: Integer;
        Count: Integer;
      end;
      TWalk = record
        Path: string;
        { empty: collect every route of the path }
        Method: string;
        Spans: array[0..MaxParameters - 1] of TSpan;
        SpanCount: Integer;
        Found: THttpRoute;
        All: TArray<THttpRoute>;
      end;
    var
      FLock: TCriticalSection;
      FRoot: TNode;
      FNodes: TObjectList<TObject>;
      FFirstMiddleware: TMiddleware;
      FLastMiddleware: TMiddleware;
      FRouteCount: Integer;
      FHasLimits: Boolean;
    function ChildFor(AParent: TNode; AKind: TNodeKind; const AText: string): TNode;
    function Visit(ANode: TNode; APosition: Integer; var AWalk: TWalk): Boolean;
    function RouteHere(ANode: TNode; var AWalk: TWalk): Boolean;
    function Find(const APath, AMethod: string; var AWalk: TWalk): Boolean;
    function FindRoute(const ARequest: THttpRequest; var AWalk: TWalk): Boolean;
    procedure RunRoutes(AContext: THttpContext; const AWalk: TWalk);
    procedure AnswerMissing(AContext: THttpContext);
  private
    procedure NoteLimit;
  public
    constructor Create;
    destructor Destroy; override;
    /// <summary>AMethod: a name, joined ones like "GET|PUT", or "*" (all).</summary>
    function Add(const AMethod, APattern: string; const AHandler: THttpHandler): THttpRoute;
    function Get(const APattern: string; const AHandler: THttpHandler): THttpRoute;
    function Post(const APattern: string; const AHandler: THttpHandler): THttpRoute;
    function Put(const APattern: string; const AHandler: THttpHandler): THttpRoute;
    function Patch(const APattern: string; const AHandler: THttpHandler): THttpRoute;
    function Delete(const APattern: string; const AHandler: THttpHandler): THttpRoute;
    /// <summary>Functions that run before the handler, in the order registered. If one answers or calls Defer, it ends
/// there.</summary>
    procedure Use(const AHandler: THttpHandler); overload;
    /// <summary>Only for APrefix and the paths below it. "/api", "/api/" and "/api/*" are the same.</summary>
    procedure Use(const APrefix: string; const AHandler: THttpHandler); overload;
    /// <summary>Handles one request. On return it has answered or deferred. 404 if nothing matches; if only the method
    /// differs, 405 with Allow; for OPTIONS, 204 with Allow. HEAD is received by the GET route.</summary>
    procedure Handle(AContext: THttpContext);
    /// <summary>Body limit of the route this request will go to. -1 if not set. For HEAD it also looks at the GET
/// route.</summary>
    function BodyLimitOf(const ARequest: THttpRequest): Int64;
    property HasLimits: Boolean read FHasLimits;
    property RouteCount: Integer read FRouteCount;
  end;

implementation

{ THttpRoute }

constructor THttpRoute.Create(ARouter: THttpRouter; const AMethods: TArray<string>; const APattern: string;
  const ANames: TArray<string>; const AHandler: THttpHandler);
begin
  inherited Create;
  FRouter := ARouter;
  FMethods := AMethods;
  FPattern := APattern;
  FNames := ANames;
  FHandler := AHandler;
  FMaxBodyBytes := -1;
  FEnabled := True;
end;

function THttpRoute.Takes(const AMethod: string): Boolean;
begin
  if FEnabled then
    for var Known in FMethods do
      if (Known = AMethod) or (Known = '*') then
        Exit(True);
  Result := False;
end;

procedure THttpRoute.SetMaxBodyBytes(AValue: Int64);
begin
  FMaxBodyBytes := AValue;
  if AValue >= 0 then
    FRouter.NoteLimit;
end;

{ THttpRouter }

constructor THttpRouter.Create;
begin
  inherited Create;
  FLock := TCriticalSection.Create;
  FNodes := TObjectList<TObject>.Create(True);
  FRoot := TNode.Create;
  FNodes.Add(FRoot);
end;

destructor THttpRouter.Destroy;
begin
  FNodes.Free;
  FLock.Free;
  inherited;
end;

procedure THttpRouter.NoteLimit;
begin
  FHasLimits := True;
end;

{ under the lock }
function THttpRouter.ChildFor(AParent: TNode; AKind: TNodeKind; const AText: string): TNode;
begin
  Result := AParent.FirstChild;
  var Last: TNode := nil;
  while Result <> nil do
  begin
    if (Result.Kind = AKind) and (Result.Text = AText) then
      Exit;
    Last := Result;
    Result := Result.NextSibling;
  end;

  Result := TNode.Create;
  FNodes.Add(Result);
  Result.Kind := AKind;
  Result.Text := AText;
  { readers may be on their way through: linked in when it is complete }
  WriteBarrier;
  if Last = nil then
    AParent.FirstChild := Result
  else
    Last.NextSibling := Result;
end;

function THttpRouter.Add(const AMethod, APattern: string; const AHandler: THttpHandler): THttpRoute;
var
  Names: TArray<string>;
begin
  if not Assigned(AHandler) then
    raise ENetError.Create('router: a route without a handler');
  var Methods := AMethod.ToUpperInvariant.Split(['|']);
  if Methods = nil then
    raise ENetError.Create('router: a route without a method');
  for var Method in Methods do
    if not IsToken(Method) then
      raise ENetError.CreateFmt('router: "%s" is not a method', [AMethod]);
  var Pattern := if APattern.StartsWith('/') then APattern else '/' + APattern;

  { looked through before anything is added, so that a bad pattern leaves nothing behind }
  Names := nil;
  var Segments := Pattern.Substring(1).Split(['/']);
  if (Length(Segments) > 0) and (Segments[High(Segments)] = '') then
    SetLength(Segments, High(Segments));
  for var I := 0 to High(Segments) do
  begin
    var Segment := Segments[I];
    var IsRest := (Segment = '*') or (Segment.StartsWith(':') and Segment.EndsWith('(*)'));
    if Segment = '' then
      raise ENetError.CreateFmt('router: an empty segment in "%s"', [APattern]);
    if IsRest and (I < High(Segments)) then
      raise ENetError.CreateFmt('router: something follows the rest of the path in "%s"', [APattern]);
    if IsRest then
      Names := Names + [if Segment = '*' then '*' else Segment.Substring(1, Length(Segment) - 4)]
    else if Segment.StartsWith(':') then
      Names := Names + [Segment.Substring(1)]
    else if Segment.IndexOfAny([':', '*']) >= 0 then
      raise ENetError.CreateFmt('router: ":" and "*" are for whole segments only: "%s"', [APattern]);
    if Segment.StartsWith(':') and ((Names[High(Names)] = '') or (Names[High(Names)].IndexOfAny(['(', ')', ':', '*']) >= 0)) then
      raise ENetError.CreateFmt('router: a parameter needs a plain name: "%s"', [APattern]);
  end;
  if Length(Names) > MaxParameters then
    raise ENetError.CreateFmt('router: too many parameters in "%s"', [APattern]);

  Result := THttpRoute.Create(Self, Methods, Pattern, Names, AHandler);
  FLock.Enter;
  try
    FNodes.Add(Result);
    var Node := FRoot;
    for var Segment in Segments do
      if (Segment = '*') or Segment.EndsWith('(*)') then
        Node := ChildFor(Node, rnRest, '')
      else if Segment.StartsWith(':') then
        Node := ChildFor(Node, rnParameter, '')
      else
        Node := ChildFor(Node, rnLiteral, AsciiLower(Segment));

    Inc(FRouteCount);
    Result.FOrder := FRouteCount;
    WriteBarrier;
    if Node.FirstRoute = nil then
      Node.FirstRoute := Result
    else
    begin
      var Last := Node.FirstRoute;
      while Last.FNextRoute <> nil do
        Last := Last.FNextRoute;
      Last.FNextRoute := Result;
    end;
  finally
    FLock.Leave;
  end;
end;

function THttpRouter.Get(const APattern: string; const AHandler: THttpHandler): THttpRoute;
begin
  Result := Add('GET', APattern, AHandler);
end;

function THttpRouter.Post(const APattern: string; const AHandler: THttpHandler): THttpRoute;
begin
  Result := Add('POST', APattern, AHandler);
end;

function THttpRouter.Put(const APattern: string; const AHandler: THttpHandler): THttpRoute;
begin
  Result := Add('PUT', APattern, AHandler);
end;

function THttpRouter.Patch(const APattern: string; const AHandler: THttpHandler): THttpRoute;
begin
  Result := Add('PATCH', APattern, AHandler);
end;

function THttpRouter.Delete(const APattern: string; const AHandler: THttpHandler): THttpRoute;
begin
  Result := Add('DELETE', APattern, AHandler);
end;

procedure THttpRouter.Use(const AHandler: THttpHandler);
begin
  Use('', AHandler);
end;

procedure THttpRouter.Use(const APrefix: string; const AHandler: THttpHandler);
begin
  if not Assigned(AHandler) then
    raise ENetError.Create('router: a middleware without a handler');
  var Prefix := AsciiLower(APrefix);
  if Prefix.EndsWith('*') then
    SetLength(Prefix, Length(Prefix) - 1);
  while Prefix.EndsWith('/') do
    SetLength(Prefix, Length(Prefix) - 1);
  if (Prefix <> '') and not Prefix.StartsWith('/') then
    Prefix := '/' + Prefix;
  { a pattern here would silently guard nothing }
  if Prefix.IndexOfAny(['*', ':']) >= 0 then
    raise ENetError.CreateFmt('router: a middleware takes a prefix, not a pattern: "%s"', [APrefix]);

  var Fresh := TMiddleware.Create;
  Fresh.Prefix := Prefix;
  Fresh.Handler := AHandler;
  FLock.Enter;
  try
    FNodes.Add(Fresh);
    WriteBarrier;
    if FLastMiddleware = nil then
      FFirstMiddleware := Fresh
    else
      FLastMiddleware.Following := Fresh;
    FLastMiddleware := Fresh;
  finally
    FLock.Leave;
  end;
end;

{ ALower against ACount letters of APath from AFirst }
function SameSegment(const APath: string; AFirst, ACount: Integer; const ALower: string): Boolean;
begin
  if Length(ALower) <> ACount then
    Exit(False);
  for var I := 1 to ACount do
  begin
    var Letter := APath[AFirst + I - 1];
    if (Letter >= 'A') and (Letter <= 'Z') then
      Letter := Char(Ord(Letter) + 32);
    if Letter <> ALower[I] then
      Exit(False);
  end;
  Result := True;
end;

function THttpRouter.RouteHere(ANode: TNode; var AWalk: TWalk): Boolean;
begin
  var Route := ANode.FirstRoute;
  while Route <> nil do
  begin
    if AWalk.Method = '' then
    begin
      if Route.Enabled then
        AWalk.All := AWalk.All + [Route];
    end
    else if Route.Takes(AWalk.Method) then
    begin
      AWalk.Found := Route;
      Exit(True);
    end;
    Route := Route.FNextRoute;
  end;
  Result := False;
end;

{ APosition: the first letter of the next segment. True: found, and the walk is over }
function THttpRouter.Visit(ANode: TNode; APosition: Integer; var AWalk: TWalk): Boolean;
begin
  var Total := Length(AWalk.Path);
  var IsEnd := APosition > Total;
  if IsEnd and RouteHere(ANode, AWalk) then
    Exit(True);

  var Finish := APosition;
  while (Finish <= Total) and (AWalk.Path[Finish] <> '/') do
    Inc(Finish);
  var Depth := AWalk.SpanCount;

  if not IsEnd then
  begin
    var Child := ANode.FirstChild;
    while Child <> nil do
    begin
      if (Child.Kind = rnLiteral) and SameSegment(AWalk.Path, APosition, Finish - APosition, Child.Text)
        and Visit(Child, Finish + 1, AWalk) then
        Exit(True);
      Child := Child.NextSibling;
    end;

    Child := ANode.FirstChild;
    while Child <> nil do
    begin
      if Child.Kind = rnParameter then
      begin
        AWalk.Spans[Depth].First := APosition;
        AWalk.Spans[Depth].Count := Finish - APosition;
        AWalk.SpanCount := Depth + 1;
        if Visit(Child, Finish + 1, AWalk) then
          Exit(True);
        AWalk.SpanCount := Depth;
      end;
      Child := Child.NextSibling;
    end;
  end;

  var Rest := ANode.FirstChild;
  while Rest <> nil do
  begin
    if Rest.Kind = rnRest then
    begin
      AWalk.Spans[Depth].First := APosition;
      AWalk.Spans[Depth].Count := if IsEnd then 0 else Total - APosition + 1;
      AWalk.SpanCount := Depth + 1;
      if RouteHere(Rest, AWalk) then
        Exit(True);
      AWalk.SpanCount := Depth;
    end;
    Rest := Rest.NextSibling;
  end;
  Result := False;
end;

function THttpRouter.Find(const APath, AMethod: string; var AWalk: TWalk): Boolean;
begin
  AWalk.Path := APath;
  AWalk.Method := AMethod;
  AWalk.SpanCount := 0;
  AWalk.Found := nil;
  AWalk.All := nil;
  { "*" of OPTIONS and the authority of CONNECT are not paths }
  if (APath = '') or (APath[1] <> '/') then
    Exit(False);
  Result := Visit(FRoot, 2, AWalk);
end;

{ the one that answers this request: for HEAD that of GET if it has none of its own }
function THttpRouter.FindRoute(const ARequest: THttpRequest; var AWalk: TWalk): Boolean;
begin
  Result := Find(ARequest.Path, ARequest.Method, AWalk) or ((ARequest.Method = 'HEAD') and Find(ARequest.Path, 'GET', AWalk));
end;

procedure THttpRouter.RunRoutes(AContext: THttpContext; const AWalk: TWalk);
begin
  var Route := AWalk.Found;
  while (Route <> nil) and not AContext.Handled do
  begin
    if Route.Takes(AWalk.Method) then
    begin
      AContext.Path.Clear;
      AContext.RoutePattern := Route.Pattern;
      for var I := 0 to High(Route.ParameterNames) do
        AContext.Path.Add(Route.ParameterNames[I], Copy(AWalk.Path, AWalk.Spans[I].First, AWalk.Spans[I].Count));
      Route.Handler(AContext);
    end;
    Route := Route.FNextRoute;
  end;
end;

procedure THttpRouter.AnswerMissing(AContext: THttpContext);
var
  Walk: TWalk;
begin
  var Method := AContext.Request.Method;
  if (Method = 'OPTIONS') and (AContext.Request.Path = '*') then
  begin
    { asks for nothing in particular (RFC 9110 9.3.7) }
    AContext.Reply.SendStatus(204);
    Exit;
  end;
  Find(AContext.Request.Path, '', Walk);
  if Walk.All = nil then
  begin
    AContext.Reply.SendStatus(404);
    Exit;
  end;

  { in the order they were registered; the walk gives the order of precedence }
  for var I := 1 to High(Walk.All) do
  begin
    var Route := Walk.All[I];
    var Place := I - 1;
    while (Place >= 0) and (Walk.All[Place].FOrder > Route.FOrder) do
    begin
      Walk.All[Place + 1] := Walk.All[Place];
      Dec(Place);
    end;
    Walk.All[Place + 1] := Route;
  end;
  var Allowed := '';
  var HasGet := False;
  for var Route in Walk.All do
    for var Known in Route.Methods do
      if (Known <> '*') and (Known <> 'OPTIONS') and not (', ' + Allowed + ', ').Contains(', ' + Known + ', ') then
      begin
        HasGet := HasGet or (Known = 'GET');
        Allowed := if Allowed = '' then Known else Allowed + ', ' + Known;
      end;
  if HasGet and not (', ' + Allowed + ', ').Contains(', HEAD, ') then
    Allowed := Allowed + ', HEAD';
  AContext.Reply.Headers['Allow'] := if Allowed = '' then 'OPTIONS' else Allowed + ', OPTIONS';
  AContext.Reply.SendStatus(if Method = 'OPTIONS' then 204 else 405);
end;

procedure THttpRouter.Handle(AContext: THttpContext);
var
  Walk: TWalk;
begin
  var Path := AContext.Request.Path;
  var Middleware := FFirstMiddleware;
  while Middleware <> nil do
  begin
    var Count := Length(Middleware.Prefix);
    if (Count = 0) or ((Length(Path) >= Count) and SameSegment(Path, 1, Count, Middleware.Prefix)
      and ((Length(Path) = Count) or (Path[Count + 1] = '/'))) then
    begin
      Middleware.Handler(AContext);
      if AContext.Handled then
        Exit;
    end;
    Middleware := Middleware.Following;
  end;

  if FindRoute(AContext.Request, Walk) then
  begin
    RunRoutes(AContext, Walk);
    { the handlers looked at it and left it }
    if not AContext.Handled then
      AContext.Reply.SendStatus(404);
  end
  else
    AnswerMissing(AContext);
end;

function THttpRouter.BodyLimitOf(const ARequest: THttpRequest): Int64;
var
  Walk: TWalk;
begin
  Result := -1;
  if FindRoute(ARequest, Walk) then
    Result := Walk.Found.MaxBodyBytes;
end;

end.
