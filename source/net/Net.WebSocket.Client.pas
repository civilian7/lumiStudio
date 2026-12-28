unit Net.WebSocket.Client;

{ The WebSocket client: one connection at a time, opened again by the user when that is wanted.

  The handshake is a protocol of its own that is not ready until the answer has been checked. So the limit for
  connecting covers names, TCP, TLS and the answer, and a connection that fails before that was never open. Then
  TWebSocketProtocol takes its place.

  The factory for TLS and the proxy are those of the HTTP client, with the same defaults: one line of the program sets
  them for both. A proxy is always asked for a tunnel, for ws too (RFC 6455, 4.1). }

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.SyncObjs,
  Net.Types,
  Net.Url,
  Net.Threads,
  Net.Pool,
  Net.Protocol,
  Net.Links,
  Net.Http.Headers,
  Net.Http.Proxy,
  Net.Http.Client,
  Net.WebSocket.Wire,
  Net.WebSocket.Links;
{$ENDREGION}

type
  /// <summary>서버가 답했다. 답이 없었으면 AStatus 가 0 이다.</summary>
  TWebSocketResponseEvent = reference to procedure(AStatus: Integer; const AHeaders: THttpHeaders);

  /// <summary>wsConnecting 은 답을 확인할 때까지, wsClosing 은 OnClosed 가 돌아갈 때까지다.</summary>
  TWebSocketClientState = (wcsClosed, wcsConnecting, wcsOpen, wcsClosing);

  /// <summary>WebSocket 클라이언트. 만든 쪽이 Free 한다. 설정은 Open 전에 정하고, 연 연결에는 바뀐 것이 미치지 않는다. 메서드는 아무
  ///   스레드에서나 부른다. 리다이렉트는 따라가지 않는다: 101 이 아닌 답은 모두 실패다. 스스로 다시 붙지 않는다.</summary>
  TWebSocketClient = class
  strict private
    type
      TRoute = record
        { where the socket goes: the server or the proxy }
        Host: string;
        Port: Word;
        ViaProxy: Boolean;
        { the server, for the tunnel }
        Authority: string;
        Authorization: string;
        { and for TLS }
        Secure: Boolean;
        Server: string;
        Tls: TClientTlsSettings;
        TlsFactory: TTlsProtocolFactory;
      end;
    var
      FGroup: TLinkGroup;
      FLock: TCriticalSection;
      FUrl: string;
      { those of the connection that is, or the last one }
      FRoute: TRoute;
      FHold: IInterface;
      FAttempt: TWebSocketShared;
      FCaller: TWebSocketCaller;
      FAnswered: TWebSocketResponseEvent;
      { the user's, once it is open }
      FLink: TWebSocketLink;
      { for the time before }
      FDialled: TNetLink;
      { from Open until its OnClosed has returned }
      FBusy: Boolean;
      FTelling: Boolean;
      FCancelled: Boolean;
      { Open was called while OnClosed ran }
      FAgain: Boolean;
      FSilent: Boolean;
    function PlanRoute(out ARoute: TRoute; out AParts: TUrlParts): TNetError;
    function BuildStack: TNetProtocol;
    function MakeHead(const AParts: TUrlParts; out AKey: string; out AHead: TBytes): TNetError;
    function Prepare: TNetError;
    function Dial: TNetError;
    procedure Answered;
    procedure Opened(ALink: TNetLink);
    procedure Finished(const AError: TNetError);
    procedure EndAttempt(const AEnd: TWebSocketEnd);
    function GetState: TWebSocketClientState;
    function GetLink: TWebSocketLink;
  public
    /// <summary>한도와 시한.</summary>
    Options: TWebSocketOptions;
    /// <summary>연결 층의 한도. ConnectMs 는 이름 풀기부터 서버의 답까지이고 넘으면 nfTimeout 이다.</summary>
    Transport: TLinkOptions;
    /// <summary>하위 프로토콜. 바라는 차례로.</summary>
    Protocols: TArray<string>;
    /// <summary>요청에 더할 헤더(Origin, Authorization, Cookie 등). Host 는 바꿀 수 있고, 핸드셰이크의 헤더를 적으면 Open 이
    ///   실패한다.</summary>
    Headers: THttpHeaders;
    /// <summary>OnClosed 는 성공한 Open 마다 한 번 온다: 붙지 못했을 때도 온다(OnOpened 없이, 코드 1006, Error.Code 는 서버가
    ///   거절한 HTTP 상태).</summary>
    Handlers: TWebSocketHandlers;
    /// <summary>OnOpened 나 OnClosed 바로 앞에 한 번.</summary>
    OnResponse: TWebSocketResponseEvent;
    /// <summary>거칠 프록시. 만들 때 THttpClient.DefaultProxy 를 받는다. ws 도 wss 도 CONNECT 로 지난다. 시스템의 것은
    /// TProxySettings.FromSystem 으로 얻는다.</summary>
    Proxy: TProxySettings;
    /// <summary>서버를 믿을 근거(wss).</summary>
    Tls: TClientTlsSettings;
    /// <summary>wss 에 필요하다. 만들 때 THttpClient.DefaultTlsFactory 를 받는다: 프로그램이 한 줄
    /// THttpClient.DefaultTlsFactory := OpenSslTls(Net.Http.Client.Tls)을 적으면 https 와 wss 가 모두 된다.</summary>
    TlsFactory: TTlsProtocolFactory;
    /// <param name="AUrl">ws:// 나 wss://.</param>
    /// <param name="APool">nil 이면 프로세스가 나눠 쓰는 것.</param>
    constructor Create(const AUrl: string; APool: TNetPool = nil);
    procedure BeforeDestruction; override;
    /// <summary>끊고, 도는 처리기가 끝나기를 기다린다. 그 뒤로는 OnClosed 도 오지 않는다. 자기 처리기 안에서 부르면 ENetError 이고
    ///   객체는 그대로다: 거기서는 FreeLater 를 쓴다.</summary>
    destructor Destroy; override;
    /// <summary>어디서나 부를 수 있는 Free. 곧바로 돌아오고, 그 뒤로 이 객체를 쓰지 않는다. 처리기는 더 불리지 않는다.</summary>
    procedure FreeLater;
    /// <summary>붙기를 시작한다. 시작도 못 하면 그 까닭이고, 그때는 아무 처리기도 불리지 않는다. 이미 붙었거나 붙는 중이면 아무 일도 하지
    ///   않는다. OnClosed 안에서 부르면 그 처리기가 돌아간 뒤에 붙는다.</summary>
    function Open: TNetError;
    /// <summary>열려 있으면 닫기를 시작하고, 붙는 중이면 그만둔다. 거짓이면 할 일이 없었다.</summary>
    function Close(ACode: Integer = WsCloseNormal; const AReason: string = ''): Boolean;
    /// <summary>바로 끊는다.</summary>
    function Abort: Boolean;
    /// <summary>열리지 않았으면 srClosed. 쌓아 두지 않는다.</summary>
    function Send(const AText: string): TSendResult; overload;
    function Send(const AData: TBytes): TSendResult; overload;
    /// <summary>주소. Open 전에 바꾼다.</summary>
    property Url: string read FUrl write FUrl;
    property State: TWebSocketClientState read GetState;
    /// <summary>지금이나 마지막 연결의 핸들. 열리기 전에는 빈 핸들이다. 나머지 보내기는 여기 있다.</summary>
    property Link: TWebSocketLink read GetLink;
  end;

implementation

{$REGION 'uses'}
uses
  Net.Http.Wire,
  Net.WebSocket.Session,
  Net.WebSocket.Handshake,
  {$I Net.Backend.inc};
{$ENDREGION}

resourcestring
  SWsUrl = 'WebSocket 주소가 아님: %s';
  SWsNoTls = '이 프로그램에는 TLS 가 없음(TlsFactory)';
  SWsAnswerTime = '서버가 시한 안에 핸드셰이크에 답하지 않음';
  SWsProxy = '프록시: %s';
  SWsReserved = '핸드셰이크가 정하는 헤더: %s';
  SWsNoAnswer = '답이 오기 전에 서버가 연결을 끊음';
  SWsOwnHandler = '자기 처리기 안에서는 해제할 수 없음. FreeLater 를 쓸 것';

type
  { one connection of the client }
  TWebSocketAttempt = class(TWebSocketShared)
  public
    { for the protocol }
    Head: TBytes;
    Key: string;
    Offered: TArray<string>;
    Options: TWebSocketOptions;
    Handlers: TWebSocketHandlers;
    { from it: complete before the first notice }
    Status: Integer;
    Headers: THttpHeaders;
  end;

  { sends the request and checks the answer }
  TWebSocketOpening = class(TNetProtocol)
  strict private
    FHold: IInterface;
    FAttempt: TWebSocketAttempt;
    FReader: TWireReader;
    procedure Judge(const AHead: TWireHead; var AOutput: TNetOutput);
  public
    constructor Create(AAttempt: TWebSocketAttempt);
    destructor Destroy; override;
    function IsReady: Boolean; override;
    procedure Started(var AOutput: TNetOutput); override;
    procedure Received(AData: PByte; ACount: Integer; var AOutput: TNetOutput); override;
    procedure PeerFinished(var AOutput: TNetOutput); override;
    procedure Expired(var AOutput: TNetOutput); override;
  end;

  { frees a client on a thread of the pool }
  PFreeJob = ^TFreeJob;
  TFreeJob = record
    Target: TPoolTarget;
    Client: TWebSocketClient;
  end;

procedure RunFreeJob(AOwner: Pointer; const AEvent: TBackendEvent);
begin
  var Job := PFreeJob(AOwner);
  Job.Client.Free;
  Dispose(Job);
end;

{ TWebSocketOpening }

constructor TWebSocketOpening.Create(AAttempt: TWebSocketAttempt);
begin
  inherited Create;
  FHold := AAttempt;
  FAttempt := AAttempt;
  FReader := TWireReader.Create(wsResponses, TWireLimits.Standard);
  FReader.ExpectAnswerTo('GET');
end;

destructor TWebSocketOpening.Destroy;
begin
  FReader.Free;
  inherited;
end;

function TWebSocketOpening.IsReady: Boolean;
begin
  Result := False;
end;

procedure TWebSocketOpening.Started(var AOutput: TNetOutput);
begin
  AOutput.Send(FAttempt.Head);
end;

procedure TWebSocketOpening.Judge(const AHead: TWireHead; var AOutput: TNetOutput);
begin
  FAttempt.Status := AHead.StatusCode;
  FAttempt.Headers := AHead.Headers;
  var Verdict := WebSocketCheckResponse(AHead.StatusCode, WebSocketFieldsOf(AHead.Headers), FAttempt.Key,
    FAttempt.Offered, FAttempt.Options.Compress);
  if not Verdict.Error.Ok then
  begin
    AOutput.Fail(Verdict.Error.Kind, Verdict.Error.Text);
    AOutput.Error := Verdict.Error;
    Exit;
  end;

  FAttempt.Protocol := Verdict.Protocol;
  var Settings := FAttempt.Options.ToSettings(wrClient, Verdict.Deflate, Assigned(FAttempt.Handlers.OnPiece));
  var Rest := FReader.TakeRest;
  AOutput.Become(TWebSocketProtocol.Create(FAttempt, Settings, FAttempt.Handlers), Pointer(Rest), Length(Rest));
end;

procedure TWebSocketOpening.Received(AData: PByte; ACount: Integer; var AOutput: TNetOutput);
begin
  FReader.Feed(AData, ACount);
  for var I := 0 to FReader.EventCount - 1 do
  begin
    var Event := FReader.Events[I];
    case Event.Kind of
      weFailed:
        begin
          var Failure := FReader.Failure.ToNetError;
          AOutput.Fail(Failure.Kind, Failure.Text);
          Exit;
        end;
      weHead:
        if not FReader.Heads[Event.HeadNo].Interim then
        begin
          Judge(FReader.Heads[Event.HeadNo], AOutput);
          Exit;
        end;
    end;
  end;
end;

procedure TWebSocketOpening.PeerFinished(var AOutput: TNetOutput);
begin
  AOutput.Fail(nfClosed, SWsNoAnswer);
end;

{ the limit for connecting has run out, and it was this one the connection waited for }
procedure TWebSocketOpening.Expired(var AOutput: TNetOutput);
begin
  AOutput.Fail(nfTimeout, SWsAnswerTime);
end;

{ TWebSocketClient }

constructor TWebSocketClient.Create(const AUrl: string; APool: TNetPool);
begin
  inherited Create;
  FUrl := AUrl;
  FLock := TCriticalSection.Create;
  FGroup := TLinkGroup.Create(if APool = nil then TNetPool.Shared else APool);
  Options := TWebSocketOptions.Default(wrClient);
  Transport := TLinkOptions.Default;
  Proxy := THttpClient.DefaultProxy;
  TlsFactory := THttpClient.DefaultTlsFactory;
  FGroup.OnConnected := Opened;
  FGroup.OnNotice := procedure(ALink: TNetLink; ANotice: TNetNotice)
    begin
      if not FSilent then
        FCaller.Noticed(ANotice);
    end;
  FGroup.OnWritable := procedure(ALink: TNetLink)
    begin
      if not FSilent then
        FCaller.Writable;
    end;
  FGroup.OnConnectFailed := procedure(ALink: TNetLink; const AError: TNetError)
    begin
      Finished(AError);
    end;
  FGroup.OnDisconnected := procedure(ALink: TNetLink; const AError: TNetError)
    begin
      Finished(AError);
    end;
end;

procedure TWebSocketClient.BeforeDestruction;
begin
  { before anything is taken apart, so that the object stays usable }
  if (FGroup <> nil) and FGroup.InOwnNotice then
    raise ENetError.Create(SWsOwnHandler);
  inherited;
end;

destructor TWebSocketClient.Destroy;
begin
  FSilent := True;
  if FGroup <> nil then
  begin
    FGroup.Stop;
    { at the end of the program connections may be left, and what they hold with them }
    if not FGroup.WaitIdle then
      Exit;
    FGroup.Free;
  end;
  FCaller.Free;
  FLock.Free;
  inherited;
end;

procedure TWebSocketClient.FreeLater;
var
  Job: PFreeJob;
begin
  New(Job);
  Job.Target.OnEvent := RunFreeJob;
  Job.Client := Self;
  FLock.Enter;
  FSilent := True;
  FLock.Leave;
  { told when the last handler has returned; then Free has nothing to wait for }
  FGroup.StopThen(Job);
end;

function TWebSocketClient.PlanRoute(out ARoute: TRoute; out AParts: TUrlParts): TNetError;
begin
  ARoute := Default(TRoute);
  if not TrySplitUrl(FUrl, AParts) or ((AParts.Scheme <> 'ws') and (AParts.Scheme <> 'wss')) then
    Exit(TNetError.Make(nfInvalid, Format(SWsUrl, [FUrl])));
  ARoute.Server := WithoutBrackets(AParts.Host);
  ARoute.Secure := AParts.IsSecure;
  ARoute.Tls := Tls;
  ARoute.TlsFactory := TlsFactory;
  if ARoute.Secure and not Assigned(ARoute.TlsFactory) then
    Exit(TNetError.Make(nfTls, SWsNoTls));

  ARoute.ViaProxy := Proxy.AppliesTo(AParts.Host);
  if ARoute.ViaProxy then
  begin
    ARoute.Host := WithoutBrackets(Proxy.Host);
    ARoute.Port := Proxy.Port;
    ARoute.Authority := AParts.Host + ':' + IntToStr(AParts.Port);
    ARoute.Authorization := Proxy.Authorization;
  end
  else
  begin
    ARoute.Host := ARoute.Server;
    ARoute.Port := AParts.Port;
  end;
  Result := TNetError.None;
end;

{ the handshake over TLS over the tunnel }
function TWebSocketClient.BuildStack: TNetProtocol;
begin
  Result := TWebSocketOpening.Create(TWebSocketAttempt(FAttempt));
  var Lower: TNetProtocol := nil;
  if FRoute.Secure then
    try
      Lower := FRoute.TlsFactory(FRoute.Server, FRoute.Tls);
      if Lower = nil then
        raise ENetError.Create(SWsNoTls);
    except
      Result.Free;
      raise;
    end;
  if FRoute.ViaProxy then
  begin
    var Tunnel := TConnectTunnel.Create(FRoute.Authority, FRoute.Authorization);
    if Lower = nil then
      Lower := Tunnel
    else
      Lower.Over(Tunnel);
  end;
  if Lower <> nil then
    Result.Over(Lower);
end;

function TWebSocketClient.MakeHead(const AParts: TUrlParts; out AKey: string; out AHead: TBytes): TNetError;
var
  Fields: THttpHeaders;
begin
  AHead := nil;
  AKey := WebSocketNewKey;
  Fields := Default(THttpHeaders);
  Fields.Add('Host', if Headers.Has('Host') then Headers['Host'] else AParts.HostHeader);
  for var Field in WebSocketRequestFields(AKey, Protocols, Options.Compress) do
    Fields.Add(Field.Name, Field.Value);
  for var I := 0 to Headers.Count - 1 do
  begin
    var Name := Headers.Items[I].Name;
    if SameText(Name, 'Host') then
      Continue;
    if SameText(Name, 'Upgrade') or SameText(Name, 'Connection') or SameText(Name, 'Content-Length')
      or SameText(Name, 'Transfer-Encoding') or Name.StartsWith('Sec-WebSocket-', True) then
      Exit(TNetError.Make(nfInvalid, Format(SWsReserved, [Name])));
    Fields.Add(Name, Headers.Items[I].Value);
  end;

  Result := TNetError.None;
  try
    AHead := BuildRequestHead('GET', EncodeUrlTarget(AParts.Target), Fields);
  except
    on E: ENetError do
      Result := TNetError.Make(nfInvalid, E.Message);
  end;
end;

{ everything a connection needs, taken from the settings of now }
function TWebSocketClient.Prepare: TNetError;
var
  Route: TRoute;
  Parts: TUrlParts;
  Key: string;
  Head: TBytes;
begin
  { first those who hear of a failure, too }
  var Attempt := TWebSocketAttempt.Create;
  FHold := Attempt;
  FAttempt := Attempt;
  FAnswered := OnResponse;
  FreeAndNil(FCaller);
  FCaller := TWebSocketCaller.Create(TWebSocketLink.Make(Attempt), Handlers);

  Result := PlanRoute(Route, Parts);
  if Result.Ok then
    Result := MakeHead(Parts, Key, Head);
  if not Result.Ok then
    Exit;

  FRoute := Route;
  Attempt.Head := Head;
  Attempt.Key := Key;
  Attempt.Offered := Copy(Protocols);
  Attempt.Options := Options;
  Attempt.Handlers := Handlers;
  var Question := Pos('?', Parts.Target);
  Attempt.Path := if Question = 0 then Parts.Target else Copy(Parts.Target, 1, Question - 1);
  { no connection is there now }
  FGroup.Options := Transport;
end;

{ once it is begun the connection may be over, and another be there, before Connect returns }
function TWebSocketClient.Dial: TNetError;
var
  Stack: TNetProtocol;
begin
  try
    Stack := BuildStack;
  except
    { a certificate that cannot be read, no library }
    on E: Exception do
      Exit(TNetError.Make(nfTls, E.Message));
  end;
  FGroup.Connect(FRoute.Host, FRoute.Port, Stack, -1,
    procedure(ALink: TNetLink)
    begin
      FLock.Enter;
      FDialled := ALink;
      var Cancelled := FCancelled;
      FLock.Leave;
      if Cancelled then
        ALink.Abort;
    end, Result);
end;

function TWebSocketClient.Open: TNetError;
begin
  { nobody would tell how it goes on }
  if TNetThread.Refuses then
    Exit(TNetError.Make(nfCancelled, 'the program is ending'));
  Result := TNetError.None;
  FLock.Enter;
  try
    if FSilent then
      Exit(TNetError.Make(nfCancelled, ''));
    if FBusy then
    begin
      if FTelling then
        FAgain := True;
      Exit;
    end;
    Result := Prepare;
    if not Result.Ok then
      Exit;
    FBusy := True;
    { FreeLater may come from another thread meanwhile }
    FGroup.Hold;
    FCancelled := False;
    FDialled := Default(TNetLink);
    FLink := Default(TWebSocketLink);
  finally
    FLock.Leave;
  end;

  Result := Dial;
  if not Result.Ok then
  begin
    FLock.Enter;
    FBusy := False;
    FLock.Leave;
  end;
  FGroup.Release;
end;

{ in the notice lane, before the first handler }
procedure TWebSocketClient.Answered;
begin
  if FSilent or not Assigned(FAnswered) then
    Exit;
  var Attempt := TWebSocketAttempt(FAttempt);
  try
    FAnswered(Attempt.Status, Attempt.Headers);
  except
    on E: Exception do
      if Assigned(Attempt.Handlers.OnFault) then
        try
          Attempt.Handlers.OnFault(FCaller.Link, E);
        except
          on Exception do;
        end;
  end;
  FAnswered := nil;
end;

procedure TWebSocketClient.Opened(ALink: TNetLink);
begin
  FAttempt.Link := ALink;
  FLock.Enter;
  FLink := FCaller.Link;
  FLock.Leave;
  Answered;
end;

procedure TWebSocketClient.Finished(const AError: TNetError);
begin
  { it may have been open for the protocol and gone before anybody was told }
  if FAttempt.Phase <> TWebSocketShared.phEnded then
  begin
    var Final := Default(TWebSocketEnd);
    Final.Code := WsCloseAbnormal;
    Final.Error := AError;
    if FRoute.ViaProxy and (AError.Kind in [nfDns, nfRefused, nfUnreachable]) then
    begin
      Final.Error.Kind := nfProxy;
      Final.Error.Text := Format(SWsProxy, [AError.Text]);
    end;
    FAttempt.Finish(Final);
  end;
  EndAttempt(FAttempt.Ended);
end;

procedure TWebSocketClient.EndAttempt(const AEnd: TWebSocketEnd);
begin
  var Final := AEnd;
  while True do
  begin
    FLock.Enter;
    FTelling := True;
    FLock.Leave;

    Answered;
    if not FSilent then
      FCaller.Ended(Final, True);

    FLock.Enter;
    FTelling := False;
    var Again := FAgain and not FSilent;
    FAgain := False;
    if not Again then
      FBusy := False
    else
    begin
      FCancelled := False;
      FDialled := Default(TNetLink);
      FLink := Default(TWebSocketLink);
    end;
    { nobody is there to take the answer of this Open: OnClosed tells it }
    var Failure := if Again then Prepare else TNetError.None;
    FLock.Leave;
    if not Again then
      Exit;
    if Failure.Ok then
      Failure := Dial;
    if Failure.Ok then
      Exit;
    Final := Default(TWebSocketEnd);
    Final.Code := WsCloseAbnormal;
    Final.Error := Failure;
  end;
end;

function TWebSocketClient.GetLink: TWebSocketLink;
begin
  FLock.Enter;
  Result := FLink;
  FLock.Leave;
end;

function TWebSocketClient.GetState: TWebSocketClientState;
begin
  FLock.Enter;
  try
    if not FBusy then
      Result := wcsClosed
    else if FTelling or (FAttempt.Phase >= TWebSocketShared.phClosing) then
      Result := wcsClosing
    else if FLink.Id = 0 then
      Result := wcsConnecting
    else
      Result := wcsOpen;
  finally
    FLock.Leave;
  end;
end;

function TWebSocketClient.Close(ACode: Integer; const AReason: string): Boolean;
begin
  var Open := Link;
  if Open.Id <> 0 then
    Exit(Open.Close(ACode, AReason));

  { a wrong code is told whatever the state }
  WebSocketBuildClose(ACode, AReason);
  Result := Abort;
end;

function TWebSocketClient.Abort: Boolean;
begin
  FLock.Enter;
  try
    { an Open that waits for OnClosed to return is taken back }
    Result := FAgain or (FBusy and not FTelling and not FCancelled);
    FAgain := False;
    if not FBusy or FTelling then
      Exit;
    FCancelled := True;
    if FLink.Id <> 0 then
      Result := FLink.Abort
    else
      FDialled.Abort;
  finally
    FLock.Leave;
  end;
end;

function TWebSocketClient.Send(const AText: string): TSendResult;
begin
  Result := Link.Send(AText);
end;

function TWebSocketClient.Send(const AData: TBytes): TSendResult;
begin
  Result := Link.Send(AData);
end;

end.
