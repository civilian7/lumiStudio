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
  /// <summary>받아들이기 직전의 연결 하나. 훅이 고친다.</summary>
  TWebSocketApproval = record
  private
    FStatus: Integer;
  public
    /// <summary>라우트의 경로 매개변수.</summary>
    Params: TNameValues;
    /// <summary>이 연결의 처리기. 연결마다 다른 것이 필요하면 여기서 만든다: 처리기가 붙잡은 변수가 그 연결의 상태가 된다.</summary>
    Handlers: TWebSocketHandlers;
    Options: TWebSocketOptions;
    /// <summary>지원하는 하위 프로토콜. 클라이언트가 적은 차례로 보아 여기 있는 첫 것이 된다.</summary>
    Protocols: TArray<string>;
    /// <summary>거절한다. 400 부터 599 까지이고 그 밖은 403 이 된다.</summary>
    procedure Refuse(AStatus: Integer = 403);
  end;

  /// <summary>요청의 헤더, 주소, 쿠키를 보고 정한다. HTTP 처리기의 스레드에서 돌고, 예외는 HTTP 처리기의 것과 같이 답이 된다.</summary>
  TWebSocketApproveEvent = reference to procedure(const ARequest: THttpRequest; var AApproval: TWebSocketApproval);

  /// <summary>WebSocket 을 받는 자리 하나.</summary>
  TWebSocketSetup = record
    Handlers: TWebSocketHandlers;
    Options: TWebSocketOptions;
    /// <summary>받을 Origin('https://a.example'). 비면 모두 받는다. Origin 이 없는 요청(브라우저가 아닌 것)은 늘 받는다. 아니면 403.
    ///   </summary>
    Origins: TArray<string>;
    /// <summary>지원하는 하위 프로토콜.</summary>
    Protocols: TArray<string>;
    /// <summary>핸드셰이크와 Origin 이 맞는 요청마다.</summary>
    OnApprove: TWebSocketApproveEvent;
    /// <summary>업그레이드가 아닌 요청. 정하지 않으면 426.</summary>
    OnPlain: THttpHandler;
    class function Default: TWebSocketSetup; static;
  end;

/// <summary>라우터에 거는 처리기: Router.Get('/chat', WebSocketRoute(Setup)).</summary>
function WebSocketRoute(const ASetup: TWebSocketSetup): THttpHandler;

/// <summary>처리기 안에서 연다. 어떤 요청이든 답이 나간다. 참이면 WebSocket 이 된다. 이미 답했으면 아무것도 하지 않고 거짓이다.</summary>
function OpenWebSocket(AContext: THttpContext; const ASetup: TWebSocketSetup): Boolean; overload;
/// <summary>나중에 답하는 요청(Defer)에서 연다. OnPlain 은 불리지 않는다.</summary>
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
