unit Net.HttpFilters;

{ Handlers that go before the routes of a Net.Http.Server.THttpServer (Router.Use): headers every reply gets, and what
  is decided from the request alone.

    Server.Router.Use(THttpFilters.SecurityHeaders);
    Server.Router.Use('/api', THttpFilters.Cors);
    Server.Router.Use('/api', THttpFilters.RateLimit(100, 60));

  A filter writes its headers into the reply before the route runs, so a route can still replace or remove one. What
  needs the finished reply (ETag, ResponseTime) waits for its head (THttpContext.OnHead).

  A limit for bodies is not a filter: it has to be known before the body is received. It is
  THttpServer.Options.MaxBodyBytes, and THttpRoute.MaxBodyBytes for one route. }

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  Net.Http.Exchange;
{$ENDREGION}

const
  /// <summary>RequestID 가 번호를 두는 자리(THttpContext.Items).</summary>
  RequestIdItem = 'request-id';

type
  /// <summary>다른 출처의 페이지에 무엇을 허락할지. Default 는 모든 출처, 쿠키 없음이다.</summary>
  TCorsRules = record
    /// <summary>허락할 출처(<c>https://app.example.com</c>). 비면 모두.</summary>
    Origins: TArray<string>;
    Methods: string;
    /// <summary>허락할 요청 헤더. 비면 사전 요청이 물은 것을 그대로 허락한다.</summary>
    RequestHeaders: string;
    /// <summary>페이지가 읽어도 되는 응답 헤더.</summary>
    ExposedHeaders: string;
    /// <summary>쿠키와 인증 헤더를 허락한다. Origins 가 비어 있으면 예외다.</summary>
    AllowCredentials: Boolean;
    /// <summary>브라우저가 사전 요청의 답을 기억할 초. 0 이면 적지 않는다.</summary>
    MaxAgeSec: Integer;
    class function Default: TCorsRules; static;
  end;

  /// <summary>보안 헤더의 값. 빈 것은 내지 않는다.</summary>
  TSecurityHeaderRules = record
    FrameOptions: string;
    ReferrerPolicy: string;
    ContentSecurityPolicy: string;
    PermissionsPolicy: string;
    class function Default: TSecurityHeaderRules; static;
  end;

  /// <summary>라우트보다 먼저 도는 처리기들.</summary>
  THttpFilters = class
  public
    /// <summary>다른 출처의 페이지가 부를 수 있게 한다. 사전 요청(OPTIONS)에는 여기서 답한다.</summary>
    class function Cors: THttpHandler; overload; static;
    class function Cors(const ARules: TCorsRules): THttpHandler; overload; static;
    /// <summary>브라우저가 이 이름을 https 로만 열게 한다. https 로 온 요청의 답에만 붙는다(RFC 6797 7.2).</summary>
    class function Hsts(AMaxAgeSec: Integer = 31536000; AIncludeSubDomains: Boolean = True): THttpHandler; static;
    /// <summary>답을 어디에도 남기지 않게 한다(Cache-Control: no-store).</summary>
    class function NoCache: THttpHandler; static;
    class function SecurityHeaders: THttpHandler; overload; static;
    class function SecurityHeaders(const ARules: TSecurityHeaderRules): THttpHandler; overload; static;
    /// <summary>상대 주소마다 AWindowSec 초에 AMaxRequests 개까지. 넘으면 429 와 Retry-After 다. IPv6 은 앞 64비트를 한 상대로
    ///   센다. 프록시 뒤에서는 모든 요청이 프록시의 것으로 세어진다.</summary>
    class function RateLimit(AMaxRequests, AWindowSec: Integer): THttpHandler; static;
    /// <summary>요청에 번호를 붙여 답에도 싣는다. 온 번호가 쓸 만하면(글자, 숫자, - _ . 로 64자까지) 그것을 쓴다. 처리기는
    ///   RequestIdItem 으로 읽는다.</summary>
    class function RequestID(const AHeaderName: string = 'X-Request-ID'): THttpHandler; static;
    /// <summary>요청을 다 받은 때부터 답의 머리가 나갈 때까지 걸린 시간(<c>12.3ms</c>).</summary>
    class function ResponseTime(const AHeaderName: string = 'X-Response-Time'): THttpHandler; static;
    /// <summary>메모리에 있는 200 답의 내용으로 ETag 를 만들고, 클라이언트가 이미 가진 것이면 304 로 바꾼다. 스트림과 파일은 건드리지
    ///   않는다(파일의 태그는 Net.Http.Files 가 붙인다).</summary>
    class function ETag: THttpHandler; static;
    /// <summary>StaticFolder 와 같은 폴더에서, 클라이언트가 받는다면 옆에 있는 .br 이나 .gz 로 답한다. 없으면 넘어가므로 뒤에
    ///   StaticFolder 를 둔다.</summary>
    class function PrecompressedStatic(const APrefix, AFolder: string): THttpHandler; static;
  end;

implementation

{$REGION 'uses'}
uses
  System.Classes,
  System.Diagnostics,
  System.Generics.Collections,
  System.SyncObjs,
  System.Hash.Crypto,
  System.Hash.IO,
  Net.Types,
  Net.Text,
  Net.Http.Headers,
  Net.Http.Files;
{$ENDREGION}

{$REGION 'CORS'}

class function TCorsRules.Default: TCorsRules;
begin
  Result.Origins := nil;
  Result.Methods := 'GET, HEAD, POST, PUT, PATCH, DELETE';
  Result.RequestHeaders := '';
  Result.ExposedHeaders := '';
  Result.AllowCredentials := False;
  Result.MaxAgeSec := 600;
end;

class function THttpFilters.Cors: THttpHandler;
begin
  Result := Cors(TCorsRules.Default);
end;

class function THttpFilters.Cors(const ARules: TCorsRules): THttpHandler;
begin
  { any site could act with the visitor's sign-in then }
  if ARules.AllowCredentials and (Length(ARules.Origins) = 0) then
    raise EArgumentException.Create('THttpFilters.Cors: AllowCredentials needs a list of origins');

  var Rules := ARules;
  Result :=
    procedure(AContext: THttpContext)
    begin
      var Reply := AContext.Reply;
      var Listed := Length(Rules.Origins) > 0;
      { the reply differs by origin, also the one that allows nothing: a cache has to know }
      if Listed then
        Reply.AddVary('Origin');

      var Origin := AContext.Request.Header('Origin');
      if Origin = '' then
        Exit;
      if Listed then
      begin
        var Known := False;
        for var Allowed in Rules.Origins do
          Known := Known or SameAsciiText(Allowed, Origin);
        if not Known then
          Exit;
      end;

      Reply.Headers['Access-Control-Allow-Origin'] := if Listed then Origin else '*';
      if Rules.AllowCredentials then
        Reply.Headers['Access-Control-Allow-Credentials'] := 'true';

      if (AContext.Request.Method <> 'OPTIONS') or (AContext.Request.Header('Access-Control-Request-Method') = '') then
      begin
        Reply.Headers['Access-Control-Expose-Headers'] := Rules.ExposedHeaders;
        Exit;
      end;

      { the browser asks before it sends the request itself }
      Reply.Headers['Access-Control-Allow-Methods'] := Rules.Methods;
      var Asked := AContext.Request.Header('Access-Control-Request-Headers');
      if Rules.RequestHeaders <> '' then
        Reply.Headers['Access-Control-Allow-Headers'] := Rules.RequestHeaders
      else if Asked <> '' then
      begin
        Reply.Headers['Access-Control-Allow-Headers'] := Asked;
        Reply.AddVary('Access-Control-Request-Headers');
      end;
      if Rules.MaxAgeSec > 0 then
        Reply.Headers['Access-Control-Max-Age'] := IntToStr(Rules.MaxAgeSec);
      Reply.SendStatus(204);
    end;
end;

{$ENDREGION}

{$REGION 'headers'}

class function THttpFilters.Hsts(AMaxAgeSec: Integer; AIncludeSubDomains: Boolean): THttpHandler;
begin
  var Value := 'max-age=' + IntToStr(AMaxAgeSec) + (if AIncludeSubDomains then '; includeSubDomains' else '');
  Result :=
    procedure(AContext: THttpContext)
    begin
      if AContext.Request.Secure then
        AContext.Reply.Headers['Strict-Transport-Security'] := Value;
    end;
end;

class function THttpFilters.NoCache: THttpHandler;
begin
  Result :=
    procedure(AContext: THttpContext)
    begin
      AContext.Reply.Headers['Cache-Control'] := 'no-store';
    end;
end;

class function TSecurityHeaderRules.Default: TSecurityHeaderRules;
begin
  Result.FrameOptions := 'SAMEORIGIN';
  Result.ReferrerPolicy := 'strict-origin-when-cross-origin';
  Result.ContentSecurityPolicy := '';
  Result.PermissionsPolicy := '';
end;

class function THttpFilters.SecurityHeaders: THttpHandler;
begin
  Result := SecurityHeaders(TSecurityHeaderRules.Default);
end;

class function THttpFilters.SecurityHeaders(const ARules: TSecurityHeaderRules): THttpHandler;
begin
  var Rules := ARules;
  Result :=
    procedure(AContext: THttpContext)
    begin
      var Reply := AContext.Reply;
      Reply.Headers['X-Content-Type-Options'] := 'nosniff';
      Reply.Headers['X-Frame-Options'] := Rules.FrameOptions;
      Reply.Headers['Referrer-Policy'] := Rules.ReferrerPolicy;
      Reply.Headers['Content-Security-Policy'] := Rules.ContentSecurityPolicy;
      Reply.Headers['Permissions-Policy'] := Rules.PermissionsPolicy;
    end;
end;

{$ENDREGION}

{$REGION 'rate limit'}

type
  { how many requests each peer has sent in its window }
  TPeerCounts = class(TInterfacedObject)
  strict private
    type
      TWindow = record
        Since: Int64;
        Requests: Integer;
      end;
    const
      { above this many peers those whose window is over are dropped, at most once a window }
      ManyPeers = 4096;
    var
      FLock: TCriticalSection;
      FPeers: TDictionary<string, TWindow>;
      FMostRequests: Integer;
      FWindowMs: Int64;
      FSwept: Int64;
    procedure Sweep(ANow: Int64);
  public
    constructor Create(AMostRequests, AWindowSec: Integer);
    destructor Destroy; override;
    { 0: it may pass; else the seconds until it may again }
    function Take(const APeer: string): Integer;
  end;

constructor TPeerCounts.Create(AMostRequests, AWindowSec: Integer);
begin
  inherited Create;
  FMostRequests := AMostRequests;
  FWindowMs := Int64(AWindowSec) * 1000;
  FLock := TCriticalSection.Create;
  FPeers := TDictionary<string, TWindow>.Create;
end;

destructor TPeerCounts.Destroy;
begin
  FPeers.Free;
  FLock.Free;
  inherited;
end;

procedure TPeerCounts.Sweep(ANow: Int64);
begin
  FSwept := ANow;
  for var Entry in FPeers.ToArray do
    if ANow - Entry.Value.Since >= FWindowMs then
      FPeers.Remove(Entry.Key);
end;

function TPeerCounts.Take(const APeer: string): Integer;
var
  Window: TWindow;
begin
  var Time := Int64(TThread.GetTickCount64);
  FLock.Enter;
  try
    if (FPeers.Count >= ManyPeers) and (Time - FSwept >= FWindowMs) then
      Sweep(Time);

    if not FPeers.TryGetValue(APeer, Window) or (Time - Window.Since >= FWindowMs) then
    begin
      Window.Since := Time;
      Window.Requests := 0;
    end;
    if Window.Requests >= FMostRequests then
      Exit(Integer((Window.Since + FWindowMs - Time + 999) div 1000));

    Inc(Window.Requests);
    FPeers.AddOrSetValue(APeer, Window);
    Result := 0;
  finally
    FLock.Leave;
  end;
end;

{ one household or machine has a /64 of IPv6 and can use every address of it }
function PeerKey(const APeer: TNetAddress): string;
begin
  if APeer.Family <> nfaIpv6 then
    Exit(APeer.HostText);

  var Network := APeer;
  Network.Scope := 0;
  for var I := 8 to 15 do
    Network.Bytes[I] := 0;
  Result := Network.HostText;
end;

class function THttpFilters.RateLimit(AMaxRequests, AWindowSec: Integer): THttpHandler;
begin
  if (AMaxRequests <= 0) or (AWindowSec <= 0) then
    raise EArgumentException.Create('THttpFilters.RateLimit: the count and the window must be above 0');

  var Counts := TPeerCounts.Create(AMaxRequests, AWindowSec);
  { lives as long as the handler }
  var Keep: IInterface := Counts;
  Result :=
    procedure(AContext: THttpContext)
    begin
      if Keep = nil then
        Exit;
      var Wait := Counts.Take(PeerKey(AContext.Request.Peer));
      if Wait = 0 then
        Exit;
      AContext.Reply.Headers['Retry-After'] := IntToStr(Wait);
      AContext.Reply.SendStatus(429);
    end;
end;

{$ENDREGION}

{$REGION 'request ID, time'}

function IsUsableId(const AText: string): Boolean;
begin
  Result := (AText <> '') and (Length(AText) <= 64);
  if Result then
    for var Letter in AText do
      if not CharInSet(Letter, ['A'..'Z', 'a'..'z', '0'..'9', '-', '_', '.']) then
        Exit(False);
end;

class function THttpFilters.RequestID(const AHeaderName: string): THttpHandler;
begin
  var HeaderName := AHeaderName;
  Result :=
    procedure(AContext: THttpContext)
    begin
      var Id := AContext.Request.Header(HeaderName);
      if not IsUsableId(Id) then
        Id := LowerCase(TGUID.NewGuid.ToString.Replace('{', '').Replace('}', '').Replace('-', ''));
      AContext.Items[RequestIdItem] := Id;
      AContext.Reply.Headers[HeaderName] := Id;
    end;
end;

class function THttpFilters.ResponseTime(const AHeaderName: string): THttpHandler;
begin
  var HeaderName := AHeaderName;
  Result :=
    procedure(AContext: THttpContext)
    begin
      var Watch := TStopwatch.StartNew;
      AContext.OnHead(
        procedure(AAnswered: THttpContext)
        begin
          AAnswered.Reply.Headers[HeaderName] := FormatFloat('0.0', Watch.Elapsed.TotalMilliseconds,
            TFormatSettings.Invariant) + 'ms';
        end);
    end;
end;

{$ENDREGION}

{$REGION 'ETag'}

procedure TagReply(AContext: THttpContext);
begin
  var Reply := AContext.Reply;
  if (Reply.Status <> 200) or (Reply.Headers['ETag'] <> '') or (Pos('no-store', LowerCase(Reply.Headers['Cache-Control'])) > 0) then
    Exit;
  var Content := Reply.Body;
  if Length(Content) = 0 then
    Exit;

  { weak: the same content may go out compressed }
  var Tag := 'W/"' + Copy(THashIO.DigestHex(daSHA256, Content), 1, 32) + '"';
  Reply.Headers['ETag'] := Tag;
  if EntityTagListed(AContext.Request.Header('If-None-Match'), Tag) then
  begin
    Reply.Status := 304;
    Reply.DropBody;
  end;
end;

class function THttpFilters.ETag: THttpHandler;
begin
  Result :=
    procedure(AContext: THttpContext)
    begin
      if (AContext.Request.Method = 'GET') or (AContext.Request.Method = 'HEAD') then
        AContext.OnHead(TagReply);
    end;
end;

{$ENDREGION}

{$REGION 'files compressed beforehand'}

function TakesCoding(const AAcceptEncoding, ACoding: string): Boolean;
var
  Weight: string;
begin
  Result := False;
  for var Item in AAcceptEncoding.Split([',']) do
    if SameAsciiText(HeaderMainValue(Item), ACoding) then
      Exit(not TryGetParameter(Item, 'q', Weight) or (StrToFloatDef(Weight, 0, TFormatSettings.Invariant) > 0));
end;

class function THttpFilters.PrecompressedStatic(const APrefix, AFolder: string): THttpHandler;
begin
  { what may be shown of the folder is decided there, for these names too }
  var Folder := StaticFolder(APrefix, AFolder);
  Result :=
    procedure(AContext: THttpContext)
    const
      Codings: array[0..1] of string = ('br', 'gzip');
      Extensions: array[0..1] of string = ('.br', '.gz');
    begin
      var Reply := AContext.Reply;
      { the plain file that may follow is one of several forms too }
      Reply.AddVary('Accept-Encoding');
      var Path := AContext.Request.Path;
      { a range is one of the plain file }
      if Path.EndsWith('/') or (AContext.Request.Header('Range') <> '') then
        Exit;

      var Accepted := AContext.Request.Header('Accept-Encoding');
      for var I := 0 to High(Codings) do
      begin
        if not TakesCoding(Accepted, Codings[I]) then
          Continue;
        Reply.ContentType := MediaTypeOfFile(Path);
        Reply.Headers['Content-Encoding'] := Codings[I];
        AContext.Request.Path := Path + Extensions[I];
        try
          Folder(AContext);
        finally
          AContext.Request.Path := Path;
        end;
        if AContext.Handled then
          Exit;
        Reply.ContentType := '';
        Reply.Headers['Content-Encoding'] := '';
      end;
    end;
end;

{$ENDREGION}

end.
