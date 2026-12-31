unit Net.WebSocket.Server;

{ WebSocket on the HTTP server: a handler that answers the handshake and gives the connection to Net.WebSocket.Links.
  Everything before that is ordinary HTTP: the same port, router, middleware and TLS. }

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  Net.Types,
  Net.Text,
  Net.Links,
  Net.Protocol,
  Net.Http.Exchange,
  Net.WebSocket.Wire,
  Net.WebSocket.Links;
{$ENDREGION}

type
  /// <summary>One connection just before it is accepted. The hook modifies it.</summary>
  TWebSocketApproval = record
  private
    FStatus: Integer;
  public
    /// <summary>Path parameters of the route.</summary>
    Params: TNameValues;
    /// <summary>Handlers of this connection. If each connection needs different ones, make them here: variables the handlers
/// capture become that connection's state.</summary>
    Handlers: TWebSocketHandlers;
    Options: TWebSocketOptions;
    /// <summary>Supported subprotocols. The first one here, in the order the client wrote, is chosen.</summary>
    Protocols: TArray<string>;
    /// <summary>Rejects. 400 through 599; anything else becomes 403.</summary>
    procedure Refuse(AStatus: Integer = 403);
  end;

  /// <summary>Decides by looking at the request's headers, address and cookies. Runs on the HTTP handler's thread, and
/// exceptions become the answer like those of an HTTP handler.</summary>
  TWebSocketApproveEvent = reference to procedure(const ARequest: THttpRequest; var AApproval: TWebSocketApproval);

  /// <summary>One place that accepts WebSocket.</summary>
  TWebSocketSetup = record
    Handlers: TWebSocketHandlers;
    Options: TWebSocketOptions;
    /// <summary>Origins to accept ('https://a.example'). All if empty. Requests without an Origin (not a browser) are always
    ///   accepted. Otherwise 403.</summary>
    Origins: TArray<string>;
    /// <summary>Supported subprotocols.</summary>
    Protocols: TArray<string>;
    /// <summary>For each request whose handshake and Origin are right.</summary>
    OnApprove: TWebSocketApproveEvent;
    /// <summary>A request that is not an upgrade. 426 if not set.</summary>
    OnPlain: THttpHandler;
    class function Default: TWebSocketSetup; static;
  end;

/// <summary>Handler to attach to a router: Router.Get('/chat', WebSocketRoute(Setup)).</summary>
function WebSocketRoute(const ASetup: TWebSocketSetup): THttpHandler;

/// <summary>Opens inside a handler. An answer goes out for any request. True means it becomes a WebSocket. If already
/// answered, does nothing and returns False.</summary>
function OpenWebSocket(AContext: THttpContext; const ASetup: TWebSocketSetup): Boolean; overload;
/// <summary>Opens on a request to be answered later (Defer). OnPlain is not called.</summary>
function OpenWebSocket(const AReply: THttpReply; const ASetup: TWebSocketSetup): Boolean; overload;

implementation

{$REGION 'uses'}
uses
  System.SyncObjs,
  Net.WebSocket.Handshake;
{$ENDREGION}

type
  { the connection's place in the HTTP server }
  TWebSocketTaker = class(TLinkTaker)
  strict private
    FHold: IInterface;
    FShared: TWebSocketShared;
    FCaller: TWebSocketCaller;
    FStopping: Integer;
  public
    constructor Create(AShared: TWebSocketShared; const AHandlers: TWebSocketHandlers);
    destructor Destroy; override;
    procedure Taken(ALink: TNetLink); override;
    procedure Noticed(ALink: TNetLink; ANotice: TNetNotice); override;
    procedure Writable(ALink: TNetLink); override;
    procedure Disconnected(ALink: TNetLink; const AError: TNetError); override;
    procedure Stopping(ALink: TNetLink); override;
  end;

{ TWebSocketApproval }

procedure TWebSocketApproval.Refuse(AStatus: Integer);
begin
  FStatus := if (AStatus < 400) or (AStatus > 599) then 403 else AStatus;
end;

{ TWebSocketSetup }

class function TWebSocketSetup.Default: TWebSocketSetup;
begin
  Result := System.Default(TWebSocketSetup);
  Result.Options := TWebSocketOptions.Default(wrServer);
end;

{ TWebSocketTaker }

constructor TWebSocketTaker.Create(AShared: TWebSocketShared; const AHandlers: TWebSocketHandlers);
begin
  inherited Create;
  FHold := AShared;
  FShared := AShared;
  FCaller := TWebSocketCaller.Create(TWebSocketLink.Make(AShared), AHandlers);
end;

destructor TWebSocketTaker.Destroy;
begin
  FCaller.Free;
  inherited;
end;

procedure TWebSocketTaker.Taken(ALink: TNetLink);
begin
  FShared.Link := ALink;
end;

procedure TWebSocketTaker.Noticed(ALink: TNetLink; ANotice: TNetNotice);
begin
  var WasOpen := FCaller.Opened;
  FCaller.Noticed(ANotice);
  { Stop came between the answer and the first notice }
  if not WasOpen and FCaller.Opened and (FStopping <> 0) then
    FShared.Close(WsCloseGoingAway, '');
end;

procedure TWebSocketTaker.Writable(ALink: TNetLink);
begin
  FCaller.Writable;
end;

procedure TWebSocketTaker.Disconnected(ALink: TNetLink; const AError: TNetError);
begin
  { the protocol has said it, unless it never began }
  if FShared.Phase = TWebSocketShared.phEnded then
    FCaller.Ended(FShared.Ended, False);
end;

procedure TWebSocketTaker.Stopping(ALink: TNetLink);
begin
  TInterlocked.Exchange(FStopping, 1);
  FShared.Close(WsCloseGoingAway, '');
end;

{ opening }

procedure Put(const AReply: THttpReply; const AFields: TWebSocketFields);
begin
  for var Field in AFields do
    if not SameText(Field.Name, 'Connection') then
      AReply.Headers[Field.Name] := Field.Value;
end;

function Refuse(const AReply: THttpReply; AStatus: Integer; const AFields: TWebSocketFields): Boolean;
var
  Nothing: TBytes;
begin
  Put(AReply, AFields);
  AReply.Status := AStatus;
  Nothing := nil;
  AReply.Bytes(Nothing);
  Result := False;
end;

function Open(const AReply: THttpReply; const AParams: TNameValues; const ASetup: TWebSocketSetup): Boolean;
var
  Rules: TWebSocketServerRules;
  Approval: TWebSocketApproval;
begin
  if AReply.Sent then
    Exit(False);

  var Request := AReply.Request;
  var Fields := WebSocketFieldsOf(Request.Headers);
  Rules.Origins := ASetup.Origins;
  Rules.Protocols := ASetup.Protocols;
  Rules.Deflate := ASetup.Options.Compress;
  var Verdict := WebSocketCheckRequest(Request.Method, Request.Version, Fields, Rules);
  if Verdict.Outcome = woNotUpgrade then
    Exit(Refuse(AReply, 426, [TWebSocketField.Make('Upgrade', 'websocket')]));
  if Verdict.Outcome = woRefused then
    Exit(Refuse(AReply, Verdict.Status, Verdict.Fields));
  { the two readers of the same headers do not agree }
  if not Request.WantsUpgrade then
    Exit(Refuse(AReply, 400, nil));

  Approval := Default(TWebSocketApproval);
  Approval.Params := AParams;
  Approval.Handlers := ASetup.Handlers;
  Approval.Options := ASetup.Options;
  Approval.Protocols := ASetup.Protocols;
  if Assigned(ASetup.OnApprove) then
  begin
    ASetup.OnApprove(Request, Approval);
    if Approval.FStatus <> 0 then
      Exit(Refuse(AReply, Approval.FStatus, nil));
    Rules.Protocols := Approval.Protocols;
    Rules.Deflate := Approval.Options.Compress;
    Verdict := WebSocketCheckRequest(Request.Method, Request.Version, Fields, Rules);
  end;

  Put(AReply, Verdict.Fields);
  var Shared := TWebSocketShared.Create;
  var Hold: IInterface := Shared;
  Shared.Path := Request.Path;
  Shared.Protocol := Verdict.Protocol;
  var Settings := Approval.Options.ToSettings(wrServer, Verdict.Deflate, Assigned(Approval.Handlers.OnPiece));
  Result := AReply.Upgrade(TWebSocketProtocol.Create(Shared, Settings, Approval.Handlers),
    TWebSocketTaker.Create(Shared, Approval.Handlers));
end;

function OpenWebSocket(AContext: THttpContext; const ASetup: TWebSocketSetup): Boolean;
begin
  if Assigned(ASetup.OnPlain) and not AContext.Reply.Sent then
  begin
    var Rules := Default(TWebSocketServerRules);
    var Request := AContext.Request;
    if WebSocketCheckRequest(Request.Method, Request.Version, WebSocketFieldsOf(Request.Headers), Rules).Outcome
      = woNotUpgrade then
    begin
      ASetup.OnPlain(AContext);
      Exit(False);
    end;
  end;
  Result := Open(AContext.Reply, AContext.Path, ASetup);
end;

function OpenWebSocket(const AReply: THttpReply; const ASetup: TWebSocketSetup): Boolean;
begin
  Result := Open(AReply, Default(TNameValues), ASetup);
end;

function WebSocketRoute(const ASetup: TWebSocketSetup): THttpHandler;
begin
  var Setup := ASetup;
  Result := procedure(AContext: THttpContext)
    begin
      OpenWebSocket(AContext, Setup);
    end;
end;

end.
