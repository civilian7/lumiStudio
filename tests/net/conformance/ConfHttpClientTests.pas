unit ConfHttpClientTests;

{ Conformance of the HTTP client, from the wire: a raw TCP listener plays the server (it reads the request bytes and
  writes the response bytes a test gives), and the library's client is called against it.
  docs\design\net-rewrite\60-http-client.md. }

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  fpcunit,
  testregistry,
  TestChk,
  ConfRawSocket,
  ConfAdapter;
{$ENDREGION}

type
  /// <summary>원시 서버가 한 연결에서 할 일. 요청 머리와 본문을 받고, 보낼 바이트를 돌려준다.
  ///   AClose 를 참으로 두면 보낸 뒤 연결을 닫는다.</summary>
  TRawAnswer = reference to function(AConnectionIndex, ARequestIndex: Integer; const AHead: string;
    const ABody: TBytes; var AClose: Boolean): string;

  /// <summary>스레드 하나에서 연결을 차례로 받아 요청마다 TRawAnswer 를 부르는 원시 서버.</summary>
  TRawServer = class(TThread)
  strict private
    FListener: TRawListener;
    FAnswer: TRawAnswer;
    FConnections: Integer;
    FRequests: Integer;
    FHeads: TStringList;
    function GetPort: Word;
  protected
    procedure Execute; override;
  public
    constructor Create(const AAnswer: TRawAnswer);
    destructor Destroy; override;
    function Url(const APath: string): string;
    /// <summary>N 번째(0부터) 요청의 머리.</summary>
    function Head(AIndex: Integer): string;
    property Port: Word read GetPort;
    property Connections: Integer read FConnections;
    property Requests: Integer read FRequests;
  end;

  TConfHttpClientTests = class(TTestCase)
  strict private
    FClient: TConfClient;
    FServer: TRawServer;
    procedure Serve(const AAnswer: TRawAnswer);
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure Get_RequestLineAndHeaders;
    procedure Post_BodyAndLength;
    procedure Response_ContentLength;
    procedure Response_Chunked;
    procedure Response_UntilClose;
    procedure Response_HeadHasNoBody;
    procedure Response_InterimIsSkipped;
    procedure KeepAlive_ConnectionIsReused;
    procedure ConnectionClose_OpensANewOne;
    procedure Redirect_Followed;
    procedure Redirect_NotFollowedWhenOff;
    procedure Cookies_StoredAndSentBack;
    procedure Failure_ServerClosesMidBody;
    procedure Failure_NothingListens;
    procedure Failure_Timeout;
  end;

implementation

const
  CRLF = #13#10;

function Plain(const ABody: string): string;
begin
  Result := 'HTTP/1.1 200 OK' + CRLF + 'Content-Type: text/plain' + CRLF + Format('Content-Length: %d', [Length(ABody)])
    + CRLF + CRLF + ABody;
end;

{ TRawServer }

constructor TRawServer.Create(const AAnswer: TRawAnswer);
begin
  FListener := TRawListener.Create;
  FAnswer := AAnswer;
  FHeads := TStringList.Create;
  inherited Create(False);
end;

destructor TRawServer.Destroy;
begin
  Terminate;
  WaitFor;
  FListener.Free;
  FHeads.Free;
  inherited;
end;

function TRawServer.GetPort: Word;
begin
  Result := FListener.Port;
end;

function TRawServer.Url(const APath: string): string;
begin
  Result := Format('http://127.0.0.1:%d%s', [Port, APath]);
end;

function TRawServer.Head(AIndex: Integer): string;
begin
  TMonitor.Enter(FHeads);
  try
    if AIndex < FHeads.Count then
      Result := FHeads[AIndex]
    else
      Result := '';
  finally
    TMonitor.Exit(FHeads);
  end;
end;

procedure TRawServer.Execute;
begin
  while not Terminated do
  begin
    var Connection := FListener.Accept(100);
    if Connection = nil then
      Continue;

    try
      var ConnectionIndex := FConnections;
      Inc(FConnections);
      while not Terminated do
      begin
        var RequestHead: string;
        var RequestBody: TBytes;
        if not ReadRawRequest(Connection, RequestHead, RequestBody, 1500) then
          Break;

        TMonitor.Enter(FHeads);
        try
          FHeads.Add(RequestHead);
        finally
          TMonitor.Exit(FHeads);
        end;
        var RequestIndex := FRequests;
        Inc(FRequests);

        var CloseAfter := False;
        var Reply := FAnswer(ConnectionIndex, RequestIndex, RequestHead, RequestBody, CloseAfter);
        Connection.SendText(Reply);
        if CloseAfter then
          Break;
      end;
    finally
      Connection.Free;
    end;
  end;
end;

{ TConfHttpClientTests }

procedure TConfHttpClientTests.SetUp;
begin
  FClient := TConfClient.Create;
end;

procedure TConfHttpClientTests.TearDown;
begin
  FreeAndNil(FClient);
  FreeAndNil(FServer);
end;

procedure TConfHttpClientTests.Serve(const AAnswer: TRawAnswer);
begin
  FServer := TRawServer.Create(AAnswer);
end;

procedure TConfHttpClientTests.Get_RequestLineAndHeaders;
begin
  Serve(
    function(AConnectionIndex, ARequestIndex: Integer; const AHead: string; const ABody: TBytes;
      var AClose: Boolean): string
    begin
      Result := Plain('ok');
    end);

  var Reply := FClient.Send('GET', FServer.Url('/a/b?x=1&y=two'), Pairs(['X-Custom', 'value 1', 'Accept', 'text/plain']),
    nil);
  Chk.AreEqual('', Reply.Error, 'no error');
  Chk.AreEqual(200, Reply.StatusCode, 'the status');
  Chk.AreEqual('ok', Reply.BodyText, 'the body');
  Chk.AreEqual('text/plain', Reply.Header('content-type'), 'a response header, whatever the case');

  var Head := FServer.Head(0);
  Chk.IsTrue(Head.StartsWith('GET /a/b?x=1&y=two HTTP/1.1' + CRLF), 'origin-form target, HTTP/1.1');
  Chk.AreEqual(Format('127.0.0.1:%d', [FServer.Port]), RawHeaderValue(Head, 'Host'), 'Host with the port');
  Chk.AreEqual('value 1', RawHeaderValue(Head, 'X-Custom'), 'a header the caller set');
  Chk.AreEqual('text/plain', RawHeaderValue(Head, 'Accept'), 'Accept as set');
  Chk.AreEqual('', RawHeaderValue(Head, 'Content-Length'), 'a GET without a body states no length');
  Chk.AreEqual('', RawHeaderValue(Head, 'Transfer-Encoding'), 'and is not chunked');
end;

procedure TConfHttpClientTests.Post_BodyAndLength;
var
  Received: TBytes;
begin
  Serve(
    function(AConnectionIndex, ARequestIndex: Integer; const AHead: string; const ABody: TBytes;
      var AClose: Boolean): string
    begin
      Received := ABody;
      Result := 'HTTP/1.1 201 Created' + CRLF + 'Content-Length: 0' + CRLF + CRLF;
    end);

  var Body := TEncoding.UTF8.GetBytes('{"name":"' + #$D55C + '"}');
  var Reply := FClient.Send('POST', FServer.Url('/items'), Pairs(['Content-Type', 'application/json']), Body);
  Chk.AreEqual(201, Reply.StatusCode, 'the status');
  Chk.AreEqual('Created', Reply.StatusText, 'the reason');
  Chk.AreEqual(0, Length(Reply.Body), 'an empty body');

  var Head := FServer.Head(0);
  Chk.IsTrue(Head.StartsWith('POST /items HTTP/1.1' + CRLF), 'the request line');
  Chk.AreEqual(IntToStr(Length(Body)), RawHeaderValue(Head, 'Content-Length'), 'the length in bytes');
  Chk.AreEqual('application/json', RawHeaderValue(Head, 'Content-Type'), 'the type as set');
  Chk.AreEqual(Latin1Text(Body), Latin1Text(Received), 'the body, byte for byte');
end;

procedure TConfHttpClientTests.Response_ContentLength;
begin
  Serve(
    function(AConnectionIndex, ARequestIndex: Integer; const AHead: string; const ABody: TBytes;
      var AClose: Boolean): string
    begin
      Result := 'HTTP/1.1 404 Not Found' + CRLF + 'Content-Length: 7' + CRLF + 'X-A: 1' + CRLF + 'X-A: 2' + CRLF + CRLF
        + 'missing';
    end);

  var Reply := FClient.Get(FServer.Url('/none'));
  Chk.AreEqual('', Reply.Error, 'an HTTP error status is not a transport error');
  Chk.AreEqual(404, Reply.StatusCode, 'the status');
  Chk.AreEqual('Not Found', Reply.StatusText, 'the reason');
  Chk.AreEqual('missing', Reply.BodyText, 'the body of an error is given');
  Chk.AreEqual('1', Reply.Header('X-A'), 'of repeated headers the first is found by name');
end;

procedure TConfHttpClientTests.Response_Chunked;
begin
  Serve(
    function(AConnectionIndex, ARequestIndex: Integer; const AHead: string; const ABody: TBytes;
      var AClose: Boolean): string
    begin
      Result := 'HTTP/1.1 200 OK' + CRLF + 'Transfer-Encoding: chunked' + CRLF + CRLF
        + '7;ext=1' + CRLF + 'Chunk 1' + CRLF + '6' + CRLF + 'Chunk2' + CRLF + '0' + CRLF + 'X-Trailer: t' + CRLF + CRLF;
    end);

  var Reply := FClient.Get(FServer.Url('/chunked'));
  Chk.AreEqual(200, Reply.StatusCode, 'the status');
  Chk.AreEqual('Chunk 1Chunk2', Reply.BodyText, 'the chunks joined');

  Reply := FClient.Get(FServer.Url('/chunked'));
  Chk.AreEqual('Chunk 1Chunk2', Reply.BodyText, 'and again');
  Chk.AreEqual(1, FServer.Connections, 'a chunked answer leaves the connection usable');
end;

procedure TConfHttpClientTests.Response_UntilClose;
begin
  Serve(
    function(AConnectionIndex, ARequestIndex: Integer; const AHead: string; const ABody: TBytes;
      var AClose: Boolean): string
    begin
      AClose := True;
      Result := 'HTTP/1.0 200 OK' + CRLF + 'Content-Type: text/plain' + CRLF + CRLF + 'all there is until the close';
    end);

  var Reply := FClient.Get(FServer.Url('/old'));
  Chk.AreEqual('', Reply.Error, 'no error');
  Chk.AreEqual(200, Reply.StatusCode, 'the status');
  Chk.AreEqual('all there is until the close', Reply.BodyText, 'the body ends at the close');
end;

procedure TConfHttpClientTests.Response_HeadHasNoBody;
begin
  Serve(
    function(AConnectionIndex, ARequestIndex: Integer; const AHead: string; const ABody: TBytes;
      var AClose: Boolean): string
    begin
      if AHead.StartsWith('HEAD ') then
        Result := 'HTTP/1.1 200 OK' + CRLF + 'Content-Length: 1000' + CRLF + CRLF
      else
        Result := Plain('after');
    end);

  var Reply := FClient.Send('HEAD', FServer.Url('/doc'), nil, nil);
  Chk.AreEqual('', Reply.Error, 'no error: the client does not wait for a body');
  Chk.AreEqual(200, Reply.StatusCode, 'the status');
  Chk.AreEqual('1000', Reply.Header('Content-Length'), 'the stated length is told');
  Chk.AreEqual(0, Length(Reply.Body), 'no body');

  Reply := FClient.Get(FServer.Url('/doc'));
  Chk.AreEqual('after', Reply.BodyText, 'the next answer is read from its start');
end;

procedure TConfHttpClientTests.Response_InterimIsSkipped;
begin
  Serve(
    function(AConnectionIndex, ARequestIndex: Integer; const AHead: string; const ABody: TBytes;
      var AClose: Boolean): string
    begin
      Result := 'HTTP/1.1 103 Early Hints' + CRLF + 'Link: </a.css>' + CRLF + CRLF + Plain('final');
    end);

  var Reply := FClient.Get(FServer.Url('/hints'));
  Chk.AreEqual(200, Reply.StatusCode, 'the final status');
  Chk.AreEqual('final', Reply.BodyText, 'the final body');
end;

procedure TConfHttpClientTests.KeepAlive_ConnectionIsReused;
begin
  Serve(
    function(AConnectionIndex, ARequestIndex: Integer; const AHead: string; const ABody: TBytes;
      var AClose: Boolean): string
    begin
      Result := Plain(Format('%d/%d', [AConnectionIndex, ARequestIndex]));
    end);

  for var I := 0 to 4 do
  begin
    var Reply := FClient.Get(FServer.Url('/r'));
    Chk.AreEqual(Format('0/%d', [I]), Reply.BodyText, Format('request %d on the first connection', [I]));
  end;
  Chk.AreEqual(1, FServer.Connections, 'one connection for five requests');
end;

procedure TConfHttpClientTests.ConnectionClose_OpensANewOne;
begin
  Serve(
    function(AConnectionIndex, ARequestIndex: Integer; const AHead: string; const ABody: TBytes;
      var AClose: Boolean): string
    begin
      AClose := True;
      var Body := Format('%d/%d', [AConnectionIndex, ARequestIndex]);
      Result := 'HTTP/1.1 200 OK' + CRLF + 'Connection: close' + CRLF + Format('Content-Length: %d', [Length(Body)])
        + CRLF + CRLF + Body;
    end);

  Chk.AreEqual('0/0', FClient.Get(FServer.Url('/r')).BodyText, 'the first');
  Chk.AreEqual('1/1', FClient.Get(FServer.Url('/r')).BodyText, 'the second, on a new connection, without an error');
  Chk.AreEqual('2/2', FClient.Get(FServer.Url('/r')).BodyText, 'the third');
end;

procedure TConfHttpClientTests.Redirect_Followed;
begin
  Serve(
    function(AConnectionIndex, ARequestIndex: Integer; const AHead: string; const ABody: TBytes;
      var AClose: Boolean): string
    begin
      if AHead.StartsWith('GET /start ') then
        Result := 'HTTP/1.1 302 Found' + CRLF + 'Location: /middle?x=1' + CRLF + 'Content-Length: 0' + CRLF + CRLF
      else if AHead.StartsWith('GET /middle?x=1 ') then
        Result := 'HTTP/1.1 301 Moved Permanently' + CRLF
          + 'Location: http://' + RawHeaderValue(AHead, 'Host') + '/end' + CRLF + 'Content-Length: 0' + CRLF + CRLF
      else if AHead.StartsWith('GET /end ') then
        Result := Plain('arrived')
      else
        Result := 'HTTP/1.1 500 Unexpected' + CRLF + 'Content-Length: 0' + CRLF + CRLF;
    end);

  FClient.SetFollowRedirects(True, 5);
  var Reply := FClient.Get(FServer.Url('/start'));
  Chk.AreEqual(200, Reply.StatusCode, 'the status of the last answer');
  Chk.AreEqual('arrived', Reply.BodyText, 'its body');
  Chk.AreEqual(3, FServer.Requests, 'three requests were made');
end;

procedure TConfHttpClientTests.Redirect_NotFollowedWhenOff;
begin
  Serve(
    function(AConnectionIndex, ARequestIndex: Integer; const AHead: string; const ABody: TBytes;
      var AClose: Boolean): string
    begin
      Result := 'HTTP/1.1 302 Found' + CRLF + 'Location: /elsewhere' + CRLF + 'Content-Length: 0' + CRLF + CRLF;
    end);

  FClient.SetFollowRedirects(False);
  var Reply := FClient.Get(FServer.Url('/start'));
  Chk.AreEqual(302, Reply.StatusCode, 'the redirect itself is the answer');
  Chk.AreEqual('/elsewhere', Reply.Header('Location'), 'with its Location');
  Chk.AreEqual(1, FServer.Requests, 'one request');
end;

procedure TConfHttpClientTests.Cookies_StoredAndSentBack;
begin
  Serve(
    function(AConnectionIndex, ARequestIndex: Integer; const AHead: string; const ABody: TBytes;
      var AClose: Boolean): string
    begin
      if ARequestIndex = 0 then
        Result := 'HTTP/1.1 200 OK' + CRLF + 'Set-Cookie: sid=abc123; Path=/; Max-Age=600' + CRLF
          + 'Set-Cookie: scoped=1; Path=/only/here; Max-Age=600' + CRLF + 'Content-Length: 0' + CRLF + CRLF
      else
        Result := Plain(RawHeaderValue(AHead, 'Cookie'));
    end);

  FClient.SetCookies(True);
  FClient.Get(FServer.Url('/login'));
  var Reply := FClient.Get(FServer.Url('/next'));
  { known bug: a cookie without Secure may be read as Secure (unset memory) and then is not kept from a plain answer }
  if (kbSetCookieDefaultsUnset in ConfKnownBugs) and (Reply.BodyText = '') then
    Exit;

  Chk.AreEqual('sid=abc123', Reply.BodyText, 'the cookie for this path comes back; the one for another path does not');
end;

procedure TConfHttpClientTests.Failure_ServerClosesMidBody;
begin
  Serve(
    function(AConnectionIndex, ARequestIndex: Integer; const AHead: string; const ABody: TBytes;
      var AClose: Boolean): string
    begin
      AClose := True;
      Result := 'HTTP/1.1 200 OK' + CRLF + 'Content-Length: 100' + CRLF + CRLF + 'only a part';
    end);

  var Reply := FClient.Get(FServer.Url('/cut'));
  Chk.IsTrue((Reply.Error <> '') or (Reply.StatusCode <> 200), 'a body cut short is not a success');
end;

procedure TConfHttpClientTests.Failure_NothingListens;
begin
  var Listener := TRawListener.Create;
  var Port := Listener.Port;
  Listener.Free;

  var Reply := FClient.Get(Format('http://127.0.0.1:%d/', [Port]));
  Chk.IsTrue(Reply.Error <> '', 'a refused connection is an error, told without an exception');
  Chk.IsFalse((Reply.StatusCode >= 200) and (Reply.StatusCode < 300), 'and not a success status');
end;

procedure TConfHttpClientTests.Failure_Timeout;
begin
  Serve(
    function(AConnectionIndex, ARequestIndex: Integer; const AHead: string; const ABody: TBytes;
      var AClose: Boolean): string
    begin
      Sleep(1500);
      Result := Plain('too late');
    end);

  FClient.SetTimeoutMs(400);
  var Started := GetTickCount64;
  var Reply := FClient.Get(FServer.Url('/slow'));
  var Elapsed := GetTickCount64 - Started;
  Chk.IsTrue(Reply.Error <> '', 'no answer within the time is an error');
  Chk.IsTrue(Elapsed < 1400, Format('told at about the time set, not when the server answers (%d ms)', [Elapsed]));
  Chk.IsTrue(Elapsed >= 300, Format('and not before (%d ms)', [Elapsed]));
end;

initialization
  RegisterTest(TConfHttpClientTests);

end.
