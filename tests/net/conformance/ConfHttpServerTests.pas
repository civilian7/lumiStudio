unit ConfHttpServerTests;

{ Conformance of the HTTP server, from the wire: a server is started on a free loopback port, a raw TCP client
  writes request bytes and reads what comes back. Nothing here uses the library's own client.
  docs\design\net-rewrite\50-http-server.md. }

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
  TConfHttpServerTests = class(TTestCase)
  strict private
    FServer: TConfServer;
    function Dial: TRawConnection;
    function Exchange(const ARequest: string; AHeadRequest: Boolean = False): TRawResponse;
    function TempFile(const AName, AContent: string): string;
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure Get_BodyLengthAndStandardHeaders;
    procedure KeepAlive_SameConnectionServesMany;
    procedure Http10_ClosesUnlessKeepAliveAsked;
    procedure ConnectionClose_IsHonoured;
    procedure Pipelined_AnsweredInRequestOrder;
    procedure Post_ContentLengthBody;
    procedure Post_ChunkedBodyInPieces;
    procedure Expect100_ContinueBeforeBody;
    procedure Head_HeadersOfGetWithoutBody;
    procedure NotFound_MethodNotAllowed_Options;
    procedure PathParameters_QueryAndDecoding;
    procedure Path_DotSegmentsAndEscapes;
    procedure AbsoluteFormTarget_IsAccepted;
    procedure Malformed_400AndClose;
    procedure Limits_431And413;
    procedure Cookies_ReadAndSet;
    procedure Form_UrlEncoded;
    procedure Form_MultipartUpload;
    procedure Compression_NegotiatedForText;
    procedure File_ValidatorsAndRange;
    procedure EventStream_ChunkedEvents;
    procedure Reply_FromAnotherThreadLater;
    procedure HandlerException_Is500WithoutDetails;
    procedure Middleware_CanAnswerFirst;
    procedure Redirect_And204;
    procedure ClientGoesAwayMidRequest_ConnectionIsReclaimed;
    procedure Stop_ClosesOpenConnections;
  end;

implementation

const
  CRLF = #13#10;

{ TConfHttpServerTests }

procedure TConfHttpServerTests.SetUp;
begin
  FServer := TConfServer.Create;
end;

procedure TConfHttpServerTests.TearDown;
begin
  FreeAndNil(FServer);
end;

function TConfHttpServerTests.Dial: TRawConnection;
begin
  Result := TRawConnection.Dial(FServer.Port);
end;

function TConfHttpServerTests.Exchange(const ARequest: string; AHeadRequest: Boolean): TRawResponse;
begin
  var Connection := Dial;
  try
    Connection.SendText(ARequest);
    Result := ReadRawResponse(Connection, AHeadRequest);
  finally
    Connection.Free;
  end;
end;

function TConfHttpServerTests.TempFile(const AName, AContent: string): string;
begin
  var Folder := ExtractFilePath(ParamStr(0)) + 'conf-files';
  ForceDirectories(Folder);
  Result := IncludeTrailingPathDelimiter(Folder) + AName;
  var Stream := TFileStream.Create(Result, fmCreate);
  try
    var Data := Latin1Bytes(AContent);
    if Length(Data) > 0 then
      Stream.WriteBuffer(Data[0], Length(Data));
  finally
    Stream.Free;
  end;
end;

procedure TConfHttpServerTests.Get_BodyLengthAndStandardHeaders;
begin
  FServer.Route('GET', '/hello',
    procedure(const ARequest: TConfRequest; const AResponse: TConfResponse)
    begin
      AResponse.SendText('hello ' + #$D55C);
    end);
  FServer.Start;

  var Response := Exchange('GET /hello HTTP/1.1' + CRLF + 'Host: test' + CRLF + CRLF);
  Chk.IsTrue(Response.Complete, 'a whole response');
  Chk.AreEqual('HTTP/1.1 200 OK', Response.StatusLine, 'the status line');
  Chk.AreEqual('hello ' + #$D55C, Response.BodyText, 'the body, UTF-8');
  Chk.AreEqual('9', Response.Header('Content-Length'), 'the length in bytes');
  Chk.AreEqual('text/html; charset=utf-8', LowerCase(Response.Header('Content-Type')), 'the type of a text answer');
  { current behaviour: no Date header is sent (RFC 9110 6.6.1 says an origin server with a clock should). Whether the
    new one sends it is a decision, so neither is checked here. }
  Chk.AreEqual('keep-alive', LowerCase(Response.Header('Connection')), 'the answer says the connection stays');
  Chk.IsTrue(Response.HasHeader('Server'), 'Server');
end;

procedure TConfHttpServerTests.KeepAlive_SameConnectionServesMany;
begin
  FServer.Route('GET', '/id',
    procedure(const ARequest: TConfRequest; const AResponse: TConfResponse)
    begin
      AResponse.SendText(UIntToStr(ARequest.ConnectionId));
    end);
  FServer.Start;

  var Connection := Dial;
  try
    var First := '';
    for var I := 1 to 5 do
    begin
      Connection.SendText('GET /id HTTP/1.1' + CRLF + 'Host: test' + CRLF + CRLF);
      var Response := ReadRawResponse(Connection);
      Chk.AreEqual(200, Response.StatusCode, Format('answer %d', [I]));
      if I = 1 then
        First := Response.BodyText
      else
        Chk.AreEqual(First, Response.BodyText, 'the same connection');
    end;
    Chk.IsTrue(Connection.SilentFor(300), 'the connection stays open and silent');
    Chk.AreEqual(1, FServer.ConnectionCount, 'one connection');
  finally
    Connection.Free;
  end;

  Chk.IsTrue(FServer.WaitConnectionCount(0), 'gone when the client closes');
end;

procedure TConfHttpServerTests.Http10_ClosesUnlessKeepAliveAsked;
begin
  FServer.Route('GET', '/x',
    procedure(const ARequest: TConfRequest; const AResponse: TConfResponse)
    begin
      if ARequest.KeepAlive then
        AResponse.SendText('keep ' + ARequest.Version)
      else
        AResponse.SendText('close ' + ARequest.Version);
    end);
  FServer.Start;

  var Connection := Dial;
  try
    Connection.SendText('GET /x HTTP/1.0' + CRLF + CRLF);
    var Response := ReadRawResponse(Connection);
    Chk.AreEqual(200, Response.StatusCode, 'HTTP/1.0 needs no Host');
    Chk.AreEqual('close HTTP/1.0', Response.BodyText, 'not kept alive');
    Chk.IsTrue(Connection.ClosedWithin(3000), 'the server closes');
  finally
    Connection.Free;
  end;

  Connection := Dial;
  try
    Connection.SendText('GET /x HTTP/1.0' + CRLF + 'Connection: keep-alive' + CRLF + CRLF);
    var Response := ReadRawResponse(Connection);
    Chk.AreEqual('keep HTTP/1.0', Response.BodyText, 'kept alive when asked');
    Chk.IsTrue(Connection.SilentFor(300), 'stays open');
    Connection.SendText('GET /x HTTP/1.0' + CRLF + 'Connection: keep-alive' + CRLF + CRLF);
    Chk.AreEqual(200, ReadRawResponse(Connection).StatusCode, 'and serves again');
  finally
    Connection.Free;
  end;
end;

procedure TConfHttpServerTests.ConnectionClose_IsHonoured;
begin
  FServer.Route('GET', '/x',
    procedure(const ARequest: TConfRequest; const AResponse: TConfResponse)
    begin
      AResponse.SendText('bye');
    end);
  FServer.Start;

  var Connection := Dial;
  try
    Connection.SendText('GET /x HTTP/1.1' + CRLF + 'Host: test' + CRLF + 'Connection: close' + CRLF + CRLF);
    var Response := ReadRawResponse(Connection);
    Chk.AreEqual('bye', Response.BodyText, 'the whole body arrives before the close');
    Chk.AreEqual('close', LowerCase(Response.Header('Connection')), 'the answer says close');
    Chk.IsTrue(Connection.ClosedWithin(3000), 'and the server closes');
  finally
    Connection.Free;
  end;
end;

procedure TConfHttpServerTests.Pipelined_AnsweredInRequestOrder;
begin
  FServer.Route('GET', '/n/:n',
    procedure(const ARequest: TConfRequest; const AResponse: TConfResponse)
    begin
      { the first is the slowest: its answer must still come first }
      if ARequest.PathParam('n') = '1' then
        Sleep(200);
      AResponse.SendText('answer ' + ARequest.PathParam('n'));
    end);
  FServer.Start;

  var Connection := Dial;
  try
    var Requests := '';
    for var I := 1 to 6 do
      Requests := Requests + Format('GET /n/%d HTTP/1.1', [I]) + CRLF + 'Host: test' + CRLF + CRLF;
    Connection.SendText(Requests);

    for var I := 1 to 6 do
    begin
      var Response := ReadRawResponse(Connection);
      Chk.AreEqual(Format('answer %d', [I]), Response.BodyText, Format('position %d', [I]));
    end;
  finally
    Connection.Free;
  end;
end;

procedure TConfHttpServerTests.Post_ContentLengthBody;
begin
  FServer.Route('POST', '/echo',
    procedure(const ARequest: TConfRequest; const AResponse: TConfResponse)
    begin
      AResponse.SetContentType('application/octet-stream');
      AResponse.SetHeader('X-Size', IntToStr(ARequest.BodySize));
      AResponse.SendBytes(ARequest.BodyBytes);
    end);
  FServer.Start;

  var Body := '';
  for var I := 0 to 999 do
    Body := Body + Char(I mod 256);

  var Response := Exchange('POST /echo HTTP/1.1' + CRLF + 'Host: test' + CRLF
    + 'Content-Type: application/octet-stream' + CRLF + 'Content-Length: 1000' + CRLF + CRLF + Body);
  Chk.AreEqual(200, Response.StatusCode, 'ok');
  Chk.AreEqual('1000', Response.Header('X-Size'), 'the size the handler saw');
  Chk.AreEqual(Body, Latin1Text(Response.Body), 'every byte back');
  Chk.AreEqual('application/octet-stream', Response.Header('Content-Type'), 'the type that was set');

  Response := Exchange('POST /echo HTTP/1.1' + CRLF + 'Host: test' + CRLF + 'Content-Length: 0' + CRLF + CRLF);
  Chk.AreEqual(200, Response.StatusCode, 'an empty body');
  Chk.AreEqual('0', Response.Header('Content-Length'), 'an empty answer has a length of zero');
end;

procedure TConfHttpServerTests.Post_ChunkedBodyInPieces;
begin
  FServer.Route('POST', '/echo',
    procedure(const ARequest: TConfRequest; const AResponse: TConfResponse)
    begin
      AResponse.SetContentType('application/octet-stream');
      AResponse.SendBytes(ARequest.BodyBytes);
    end);
  FServer.Start;

  var Connection := Dial;
  try
    Connection.SendText('POST /echo HTTP/1.1' + CRLF + 'Host: test' + CRLF + 'Content-Type: application/octet-stream'
      + CRLF + 'Transfer-Encoding: chunked' + CRLF + CRLF);
    Sleep(30);
    Connection.SendText('5' + CRLF + 'hel');
    Sleep(30);
    Connection.SendText('lo' + CRLF + '6;ext=1' + CRLF + ' world' + CRLF);
    Sleep(30);
    Connection.SendText('0' + CRLF + 'X-Trailer: t' + CRLF + CRLF);

    var Response := ReadRawResponse(Connection);
    Chk.AreEqual(200, Response.StatusCode, 'ok');
    Chk.AreEqual('hello world', Response.BodyText, 'the chunks joined');

    { the connection is still good for the next request }
    Connection.SendText('POST /echo HTTP/1.1' + CRLF + 'Host: test' + CRLF + 'Content-Type: application/octet-stream'
      + CRLF + 'Content-Length: 2' + CRLF + CRLF + 'ok');
    Chk.AreEqual('ok', ReadRawResponse(Connection).BodyText, 'the next request on the same connection');
  finally
    Connection.Free;
  end;
end;

procedure TConfHttpServerTests.Expect100_ContinueBeforeBody;
begin
  FServer.Route('POST', '/echo',
    procedure(const ARequest: TConfRequest; const AResponse: TConfResponse)
    begin
      AResponse.SendText(ARequest.BodyText);
    end);
  FServer.Start;

  var Connection := Dial;
  try
    Connection.SendText('POST /echo HTTP/1.1' + CRLF + 'Host: test' + CRLF + 'Content-Type: text/plain' + CRLF
      + 'Content-Length: 5' + CRLF + 'Expect: 100-continue' + CRLF + CRLF);
    var Interim := Connection.ReadUntil(CRLF + CRLF, 3000);
    Chk.AreEqual('HTTP/1.1 100 Continue' + CRLF + CRLF, Interim, 'the interim answer, with no headers');

    Connection.SendText('hello');
    var Response := ReadRawResponse(Connection);
    Chk.AreEqual(200, Response.StatusCode, 'then the final answer');
    Chk.AreEqual('hello', Response.BodyText, 'with the body that followed');
  finally
    Connection.Free;
  end;
end;

procedure TConfHttpServerTests.Head_HeadersOfGetWithoutBody;
begin
  FServer.Route('GET', '/doc',
    procedure(const ARequest: TConfRequest; const AResponse: TConfResponse)
    begin
      AResponse.SendText('0123456789');
    end);
  FServer.Start;

  var Connection := Dial;
  try
    Connection.SendText('HEAD /doc HTTP/1.1' + CRLF + 'Host: test' + CRLF + CRLF);
    var Response := ReadRawResponse(Connection, True);
    Chk.AreEqual(200, Response.StatusCode, 'HEAD is answered by the GET route');
    Chk.AreEqual('10', Response.Header('Content-Length'), 'the length GET would have');
    Chk.IsTrue(Connection.SilentFor(300), 'no body bytes follow');

    Connection.SendText('GET /doc HTTP/1.1' + CRLF + 'Host: test' + CRLF + CRLF);
    Response := ReadRawResponse(Connection);
    Chk.AreEqual('HTTP/1.1 200 OK', Response.StatusLine, 'the next answer starts cleanly');
    Chk.AreEqual('0123456789', Response.BodyText, 'with its body');
  finally
    Connection.Free;
  end;
end;

procedure TConfHttpServerTests.NotFound_MethodNotAllowed_Options;
begin
  FServer.Route('GET', '/thing',
    procedure(const ARequest: TConfRequest; const AResponse: TConfResponse)
    begin
      AResponse.SendText('thing');
    end);
  FServer.Route('PUT', '/thing',
    procedure(const ARequest: TConfRequest; const AResponse: TConfResponse)
    begin
      AResponse.SendText('put');
    end);
  FServer.Start;

  var Response := Exchange('GET /nothing HTTP/1.1' + CRLF + 'Host: test' + CRLF + CRLF);
  Chk.AreEqual(404, Response.StatusCode, 'no such path');
  Chk.AreEqual('HTTP/1.1 404 Not Found', Response.StatusLine, 'the status line');

  Response := Exchange('DELETE /thing HTTP/1.1' + CRLF + 'Host: test' + CRLF + CRLF);
  Chk.AreEqual(405, Response.StatusCode, 'the path exists, the method does not');
  var Allow := ',' + UpperCase(StringReplace(Response.Header('Allow'), ' ', '', [rfReplaceAll])) + ',';
  Chk.Contains(Allow, ',GET,', 'Allow lists GET');
  Chk.Contains(Allow, ',PUT,', 'Allow lists PUT');
  Chk.Contains(Allow, ',HEAD,', 'Allow lists HEAD because GET is there');

  Response := Exchange('OPTIONS /thing HTTP/1.1' + CRLF + 'Host: test' + CRLF + CRLF);
  Chk.AreEqual(204, Response.StatusCode, 'OPTIONS is answered by the server');
  Chk.Contains(UpperCase(Response.Header('Allow')), 'PUT', 'with Allow');

  Response := Exchange('GET /THING/ HTTP/1.1' + CRLF + 'Host: test' + CRLF + CRLF);
  Chk.AreEqual(200, Response.StatusCode, 'a route ignores case and one slash at the end');
end;

procedure TConfHttpServerTests.PathParameters_QueryAndDecoding;
begin
  FServer.Route('GET', '/users/:id/files/:name',
    procedure(const ARequest: TConfRequest; const AResponse: TConfResponse)
    begin
      AResponse.SendText(ARequest.PathParam('id') + '|' + ARequest.PathParam('name') + '|' + ARequest.Query('q')
        + '|' + ARequest.Query('missing') + '|' + ARequest.Path + '|' + ARequest.Method + '|' + ARequest.HostName);
    end);
  FServer.Start;

  var Response := Exchange('GET /users/42/files/a%20b%2Bc+d?q=x+y%26z&other=1 HTTP/1.1' + CRLF + 'Host: test:81'
    + CRLF + CRLF);
  Chk.AreEqual(200, Response.StatusCode, 'ok');
  Chk.AreEqual('42|a b+c+d|x y&z||/users/42/files/a b+c+d|GET|test', Response.BodyText,
    'the path is percent-decoded (a plus stays), the query is form-decoded (a plus is a space)');
end;

procedure TConfHttpServerTests.Path_DotSegmentsAndEscapes;
begin
  FServer.Route('GET', '/a/b',
    procedure(const ARequest: TConfRequest; const AResponse: TConfResponse)
    begin
      AResponse.SendText(ARequest.Path);
    end);
  FServer.Start;

  var Response := Exchange('GET /a/x/../b HTTP/1.1' + CRLF + 'Host: test' + CRLF + CRLF);
  Chk.AreEqual(200, Response.StatusCode, 'dot segments are removed before routing');
  Chk.AreEqual('/a/b', Response.BodyText, 'the handler sees the normal path');

  Response := Exchange('GET /a/%2e%2e/a/b HTTP/1.1' + CRLF + 'Host: test' + CRLF + CRLF);
  Chk.AreEqual(200, Response.StatusCode, 'encoded dots are dots');

  Response := Exchange('GET /../a/b HTTP/1.1' + CRLF + 'Host: test' + CRLF + CRLF);
  Chk.AreEqual(400, Response.StatusCode, 'a path above the root');

  Response := Exchange('GET /a/%5Cb HTTP/1.1' + CRLF + 'Host: test' + CRLF + CRLF);
  Chk.AreEqual(400, Response.StatusCode, 'a backslash in a path');

  Response := Exchange('GET /a/b%00 HTTP/1.1' + CRLF + 'Host: test' + CRLF + CRLF);
  Chk.AreEqual(400, Response.StatusCode, 'a NUL in a path');
end;

procedure TConfHttpServerTests.AbsoluteFormTarget_IsAccepted;
begin
  FServer.Route('GET', '/abs',
    procedure(const ARequest: TConfRequest; const AResponse: TConfResponse)
    begin
      AResponse.SendText(ARequest.Path + '|' + ARequest.Query('k'));
    end);
  FServer.Start;

  var Response := Exchange('GET http://other.test:8080/abs?k=v HTTP/1.1' + CRLF + 'Host: test' + CRLF + CRLF);
  Chk.AreEqual(200, Response.StatusCode, 'ok');
  Chk.AreEqual('/abs|v', Response.BodyText, 'the path and the query of the absolute form');
end;

procedure TConfHttpServerTests.Malformed_400AndClose;

  procedure CheckRefused(const ARequest: string; ACode: Integer; const AWhat: string);
  begin
    var Connection := Dial;
    try
      Connection.SendText(ARequest);
      var Response := ReadRawResponse(Connection);
      Chk.AreEqual(ACode, Response.StatusCode, AWhat);
      Chk.IsTrue(Connection.ClosedWithin(7000), AWhat + ': the connection is closed');
    finally
      Connection.Free;
    end;
  end;

begin
  FServer.Route('GET', '/',
    procedure(const ARequest: TConfRequest; const AResponse: TConfResponse)
    begin
      AResponse.SendText('root');
    end);
  FServer.Start;

  CheckRefused('NONSENSE' + CRLF + CRLF, 400, 'not a request line');
  CheckRefused('GET / HTTP/1.1' + CRLF + CRLF, 400, 'HTTP/1.1 without Host');
  CheckRefused('GET / HTTP/2.0' + CRLF + 'Host: test' + CRLF + CRLF, 505, 'a version that is not served');
  CheckRefused('GET / HTTP/1.1' + #10 + 'Host: test' + #10 + #10, 400, 'LF line ends');
  CheckRefused('POST / HTTP/1.1' + CRLF + 'Host: test' + CRLF + 'Content-Length: 3' + CRLF
    + 'Transfer-Encoding: chunked' + CRLF + CRLF + '0' + CRLF + CRLF, 400, 'a length and chunked together');
  CheckRefused('POST / HTTP/1.1' + CRLF + 'Host: test' + CRLF + 'Content-Length: 1' + CRLF + 'Content-Length: 1'
    + CRLF + CRLF + 'a', 400, 'two lengths');

  { a good request after all that: the server is unharmed }
  Chk.AreEqual('root', Exchange('GET / HTTP/1.1' + CRLF + 'Host: test' + CRLF + CRLF).BodyText, 'still serving');
end;

procedure TConfHttpServerTests.Limits_431And413;
begin
  FServer.Route('POST', '/up',
    procedure(const ARequest: TConfRequest; const AResponse: TConfResponse)
    begin
      AResponse.SendText(IntToStr(ARequest.BodySize));
    end);
  FServer.SetMaxHeadBytes(2048);
  FServer.SetMaxHeaderLines(8);
  FServer.SetMaxBodyBytes(1000);
  FServer.Start;

  var Response := Exchange('POST /up HTTP/1.1' + CRLF + 'Host: test' + CRLF + 'X-Big: ' + StringOfChar('a', 4000)
    + CRLF + 'Content-Length: 0' + CRLF + CRLF);
  Chk.AreEqual(431, Response.StatusCode, 'a head over the limit');

  var Lines := '';
  for var I := 1 to 10 do
    Lines := Lines + Format('X-%d: v', [I]) + CRLF;
  Response := Exchange('POST /up HTTP/1.1' + CRLF + 'Host: test' + CRLF + Lines + 'Content-Length: 0' + CRLF + CRLF);
  Chk.AreEqual(431, Response.StatusCode, 'too many header lines');

  var Connection := Dial;
  try
    { the body is not sent: the refusal comes from the declared length alone }
    Connection.SendText('POST /up HTTP/1.1' + CRLF + 'Host: test' + CRLF + 'Content-Length: 1001' + CRLF + CRLF);
    Response := ReadRawResponse(Connection);
    Chk.AreEqual(413, Response.StatusCode, 'a declared body over the limit');
    Chk.IsTrue(Connection.ClosedWithin(7000), 'and the connection is closed');
  finally
    Connection.Free;
  end;

  Response := Exchange('POST /up HTTP/1.1' + CRLF + 'Host: test' + CRLF + 'Content-Type: text/plain' + CRLF
    + 'Content-Length: 1000' + CRLF + CRLF + StringOfChar('b', 1000));
  Chk.AreEqual(200, Response.StatusCode, 'a body of exactly the limit');
  Chk.AreEqual('1000', Response.BodyText, 'all of it');
end;

procedure TConfHttpServerTests.Cookies_ReadAndSet;
begin
  FServer.Route('GET', '/cookie',
    procedure(const ARequest: TConfRequest; const AResponse: TConfResponse)
    var
      Cookie: TConfSetCookie;
    begin
      Cookie := Default(TConfSetCookie);
      Cookie.Name := 'sid';
      Cookie.Value := 'a b';
      Cookie.MaxAge := 60;
      Cookie.Path := '/';
      Cookie.HttpOnly := True;
      AResponse.AddCookie(Cookie);

      Cookie := Default(TConfSetCookie);
      Cookie.Name := 'theme';
      Cookie.Value := 'dark';
      AResponse.AddCookie(Cookie);

      AResponse.SendText(ARequest.Cookie('a') + '|' + ARequest.Cookie('b') + '|' + ARequest.Cookie('none'));
    end);
  FServer.Start;

  var Response := Exchange('GET /cookie HTTP/1.1' + CRLF + 'Host: test' + CRLF + 'Cookie: a=1; b=x%20y' + CRLF + CRLF);
  Chk.AreEqual('1|x y|', Response.BodyText, 'request cookies, percent-decoded');
  Chk.AreEqual(2, Response.HeaderCount('Set-Cookie'), 'one Set-Cookie line per cookie');
  Chk.Contains(Response.HeaderText, 'Set-Cookie: sid=a%20b; Max-Age=60; Path=/; HttpOnly', 'the first cookie');
  Chk.Contains(Response.HeaderText, 'Set-Cookie: theme=dark', 'the second cookie');
end;

procedure TConfHttpServerTests.Form_UrlEncoded;
begin
  FServer.Route('POST', '/form',
    procedure(const ARequest: TConfRequest; const AResponse: TConfResponse)
    begin
      AResponse.SendText(ARequest.FormField('name') + '|' + ARequest.FormField('note') + '|' + ARequest.Query('q'));
    end);
  FServer.Start;

  var Body := 'name=%ED%95%9C&note=a+b%26c';
  var Response := Exchange('POST /form?q=1 HTTP/1.1' + CRLF + 'Host: test' + CRLF
    + 'Content-Type: application/x-www-form-urlencoded' + CRLF + Format('Content-Length: %d', [Length(Body)]) + CRLF
    + CRLF + Body);
  Chk.AreEqual(#$D55C + '|a b&c|1', Response.BodyText, 'form fields are decoded; the query is separate');
end;

procedure TConfHttpServerTests.Form_MultipartUpload;
begin
  FServer.Route('POST', '/upload',
    procedure(const ARequest: TConfRequest; const AResponse: TConfResponse)
    begin
      AResponse.SendText(Format('%d|%s|%s|%d', [ARequest.PartCount, ARequest.FormField('title'),
        ARequest.PartFileName('doc'), Length(ARequest.PartBytes('doc'))]));
    end);
  FServer.Start;

  var Body := '--BbB' + CRLF + 'Content-Disposition: form-data; name="title"' + CRLF + CRLF + 'my title' + CRLF
    + '--BbB' + CRLF + 'Content-Disposition: form-data; name="doc"; filename="a.bin"' + CRLF
    + 'Content-Type: application/octet-stream' + CRLF + CRLF + #0#1#2#3#4 + CRLF + '--BbB--' + CRLF;
  var Response := Exchange('POST /upload HTTP/1.1' + CRLF + 'Host: test' + CRLF
    + 'Content-Type: multipart/form-data; boundary=BbB' + CRLF + Format('Content-Length: %d', [Length(Body)]) + CRLF
    + CRLF + Body);
  Chk.AreEqual(200, Response.StatusCode, 'ok');
  if kbMultipartNamesNotRead in ConfKnownBugs then
    Chk.IsTrue(Response.BodyText.StartsWith('2|'), 'known bug: two parts arrive, without their names')
  else
    Chk.AreEqual('2|my title|a.bin|5', Response.BodyText, 'the field and the file');

  Response := Exchange('POST /upload HTTP/1.1' + CRLF + 'Host: test' + CRLF
    + 'Content-Type: multipart/form-data' + CRLF + 'Content-Length: 3' + CRLF + CRLF + 'abc');
  Chk.AreEqual(400, Response.StatusCode, 'multipart without a boundary');
end;

procedure TConfHttpServerTests.Compression_NegotiatedForText;
begin
  FServer.Route('GET', '/text',
    procedure(const ARequest: TConfRequest; const AResponse: TConfResponse)
    begin
      AResponse.SetContentType('text/plain; charset=utf-8');
      AResponse.SendText(StringOfChar('a', 5000));
    end);
  FServer.Route('GET', '/small',
    procedure(const ARequest: TConfRequest; const AResponse: TConfResponse)
    begin
      AResponse.SetContentType('text/plain; charset=utf-8');
      AResponse.SendText(StringOfChar('a', 100));
    end);
  FServer.Route('GET', '/binary',
    procedure(const ARequest: TConfRequest; const AResponse: TConfResponse)
    begin
      AResponse.SetContentType('application/octet-stream');
      AResponse.SendText(StringOfChar('a', 5000));
    end);
  FServer.Start;

  var Response := Exchange('GET /text HTTP/1.1' + CRLF + 'Host: test' + CRLF + 'Accept-Encoding: gzip' + CRLF + CRLF);
  Chk.IsTrue(Response.Complete, 'a whole response');
  Chk.AreEqual('gzip', Response.Header('Content-Encoding'), 'gzip when the client takes it');
  Chk.Contains(LowerCase(Response.Header('Vary')), 'accept-encoding', 'Vary');
  Chk.IsTrue(Length(Response.Body) < 1000, 'smaller on the wire');
  Chk.AreEqual($1F, Integer(Response.Body[0]), 'a gzip stream');
  Chk.AreEqual($8B, Integer(Response.Body[1]), 'a gzip stream (2)');

  Response := Exchange('GET /text HTTP/1.1' + CRLF + 'Host: test' + CRLF + CRLF);
  Chk.IsFalse(Response.HasHeader('Content-Encoding'), 'as it is when the client did not ask');
  Chk.AreEqual(5000, Length(Response.Body), 'the whole body');

  Response := Exchange('GET /small HTTP/1.1' + CRLF + 'Host: test' + CRLF + 'Accept-Encoding: gzip' + CRLF + CRLF);
  Chk.IsFalse(Response.HasHeader('Content-Encoding'), 'a small body is not compressed');

  Response := Exchange('GET /binary HTTP/1.1' + CRLF + 'Host: test' + CRLF + 'Accept-Encoding: gzip' + CRLF + CRLF);
  Chk.IsFalse(Response.HasHeader('Content-Encoding'), 'a type that is not text is not compressed');
  Chk.AreEqual(5000, Length(Response.Body), 'the whole body');
end;

procedure TConfHttpServerTests.File_ValidatorsAndRange;
begin
  var FileName := TempFile('range.txt', '0123456789abcdefghij');
  FServer.Route('GET', '/file',
    procedure(const ARequest: TConfRequest; const AResponse: TConfResponse)
    begin
      AResponse.SendFile(FileName);
    end);
  FServer.Route('GET', '/missing',
    procedure(const ARequest: TConfRequest; const AResponse: TConfResponse)
    begin
      AResponse.SendFile(FileName + '.none');
    end);
  FServer.Start;

  var Response := Exchange('GET /file HTTP/1.1' + CRLF + 'Host: test' + CRLF + CRLF);
  Chk.AreEqual(200, Response.StatusCode, 'ok');
  Chk.AreEqual('0123456789abcdefghij', Response.BodyText, 'the file');
  Chk.AreEqual('text/plain', Response.Header('Content-Type').Split([';'])[0], 'the type from the extension');
  var ETag := Response.Header('ETag');
  Chk.IsTrue(ETag <> '', 'an ETag');
  Chk.IsTrue(Response.HasHeader('Last-Modified'), 'Last-Modified');
  Chk.AreEqual('bytes', Response.Header('Accept-Ranges'), 'ranges are offered');

  Response := Exchange('GET /file HTTP/1.1' + CRLF + 'Host: test' + CRLF + 'If-None-Match: ' + ETag + CRLF + CRLF);
  Chk.AreEqual(304, Response.StatusCode, 'the same ETag');
  Chk.AreEqual(0, Length(Response.Body), 'no body');

  Response := Exchange('GET /file HTTP/1.1' + CRLF + 'Host: test' + CRLF + 'If-None-Match: "other"' + CRLF + CRLF);
  Chk.AreEqual(200, Response.StatusCode, 'another ETag');

  Response := Exchange('GET /file HTTP/1.1' + CRLF + 'Host: test' + CRLF + 'Range: bytes=2-5' + CRLF + CRLF);
  Chk.AreEqual(206, Response.StatusCode, 'a range');
  Chk.AreEqual('2345', Response.BodyText, 'both ends are included');
  Chk.AreEqual('bytes 2-5/20', Response.Header('Content-Range'), 'Content-Range');

  Response := Exchange('GET /file HTTP/1.1' + CRLF + 'Host: test' + CRLF + 'Range: bytes=15-' + CRLF + CRLF);
  Chk.AreEqual('fghij', Response.BodyText, 'an open end');

  Response := Exchange('GET /file HTTP/1.1' + CRLF + 'Host: test' + CRLF + 'Range: bytes=-3' + CRLF + CRLF);
  Chk.AreEqual('hij', Response.BodyText, 'the last three');

  Response := Exchange('GET /file HTTP/1.1' + CRLF + 'Host: test' + CRLF + 'Range: bytes=50-60' + CRLF + CRLF);
  Chk.AreEqual(416, Response.StatusCode, 'a range past the end');
  Chk.AreEqual('bytes */20', Response.Header('Content-Range'), 'the size is told');

  Response := Exchange('GET /file HTTP/1.1' + CRLF + 'Host: test' + CRLF + 'Range: bytes=0-1,4-5' + CRLF + CRLF);
  Chk.AreEqual(200, Response.StatusCode, 'several ranges: the whole file');

  Response := Exchange('HEAD /file HTTP/1.1' + CRLF + 'Host: test' + CRLF + CRLF, True);
  Chk.AreEqual('20', Response.Header('Content-Length'), 'HEAD tells the size');

  Response := Exchange('GET /missing HTTP/1.1' + CRLF + 'Host: test' + CRLF + CRLF);
  Chk.AreEqual(404, Response.StatusCode, 'a file that is not there');
end;

procedure TConfHttpServerTests.EventStream_ChunkedEvents;
begin
  FServer.Route('GET', '/events',
    procedure(const ARequest: TConfRequest; const AResponse: TConfResponse)
    begin
      var Events := AResponse.OpenEventStream;
      TThread.CreateAnonymousThread(
        procedure
        begin
          Sleep(50);
          Events.SendData('one');
          Sleep(50);
          Events.SendEvent('tick', 'two');
          Sleep(50);
          Events.Close;
        end).Start;
    end);
  FServer.Start;

  var Connection := Dial;
  try
    Connection.SendText('GET /events HTTP/1.1' + CRLF + 'Host: test' + CRLF + CRLF);
    var Response := ReadRawResponse(Connection);
    Chk.IsTrue(Response.Complete, 'the stream ends when it is closed');
    Chk.AreEqual(200, Response.StatusCode, 'ok');
    Chk.AreEqual('text/event-stream', Response.Header('Content-Type').Split([';'])[0], 'the type');
    Chk.AreEqual('chunked', LowerCase(Response.Header('Transfer-Encoding')), 'chunked');
    Chk.AreEqual('no-cache', LowerCase(Response.Header('Cache-Control')), 'not cached');
    Chk.Contains(Response.BodyText, 'data: one'#10#10, 'the first event');
    Chk.Contains(Response.BodyText, 'event: tick'#10'data: two'#10#10, 'the named event');
  finally
    Connection.Free;
  end;
end;

procedure TConfHttpServerTests.Reply_FromAnotherThreadLater;
begin
  FServer.Route('GET', '/later',
    procedure(const ARequest: TConfRequest; const AResponse: TConfResponse)
    begin
      var Response := AResponse;
      TThread.CreateAnonymousThread(
        procedure
        begin
          Sleep(150);
          Response.SendText('late');
        end).Start;
    end);
  FServer.Route('GET', '/now',
    procedure(const ARequest: TConfRequest; const AResponse: TConfResponse)
    begin
      AResponse.SendText('now');
    end);
  FServer.Start;

  var Connection := Dial;
  try
    Connection.SendText('GET /later HTTP/1.1' + CRLF + 'Host: test' + CRLF + CRLF + 'GET /now HTTP/1.1' + CRLF
      + 'Host: test' + CRLF + CRLF);
    Chk.AreEqual('late', ReadRawResponse(Connection).BodyText, 'the handler may return before it answers');
    Chk.AreEqual('now', ReadRawResponse(Connection).BodyText, 'and the next answer waits for its turn');
  finally
    Connection.Free;
  end;
end;

procedure TConfHttpServerTests.HandlerException_Is500WithoutDetails;
begin
  FServer.Route('GET', '/boom',
    procedure(const ARequest: TConfRequest; const AResponse: TConfResponse)
    begin
      raise Exception.Create('secret-detail-12345');
    end);
  FServer.Route('GET', '/ok',
    procedure(const ARequest: TConfRequest; const AResponse: TConfResponse)
    begin
      AResponse.SendText('ok');
    end);
  FServer.Start;

  var Response := Exchange('GET /boom HTTP/1.1' + CRLF + 'Host: test' + CRLF + CRLF);
  Chk.AreEqual(500, Response.StatusCode, 'an exception in a handler');
  Chk.IsFalse(Response.BodyText.Contains('secret-detail-12345'), 'its message is not sent out');
  Chk.AreEqual('ok', Exchange('GET /ok HTTP/1.1' + CRLF + 'Host: test' + CRLF + CRLF).BodyText, 'still serving');
end;

procedure TConfHttpServerTests.Middleware_CanAnswerFirst;
begin
  FServer.Use(
    procedure(const ARequest: TConfRequest; const AResponse: TConfResponse; var AStop: Boolean)
    begin
      AResponse.SetHeader('X-Seen', 'yes');
      if ARequest.Path.StartsWith('/private') then
      begin
        AResponse.SendStatus(401, 'who are you');
        AStop := True;
      end;
    end);
  FServer.Route('GET', '/private/x',
    procedure(const ARequest: TConfRequest; const AResponse: TConfResponse)
    begin
      AResponse.SendText('private');
    end);
  FServer.Route('GET', '/public',
    procedure(const ARequest: TConfRequest; const AResponse: TConfResponse)
    begin
      AResponse.SendText('public');
    end);
  FServer.Start;

  var Response := Exchange('GET /private/x HTTP/1.1' + CRLF + 'Host: test' + CRLF + CRLF);
  Chk.AreEqual(401, Response.StatusCode, 'the middleware answered');
  Chk.AreEqual('who are you', Response.BodyText, 'with its text');
  Chk.AreEqual('text/plain; charset=utf-8', LowerCase(Response.Header('Content-Type')), 'a status answer is plain text');
  Chk.AreEqual('nosniff', LowerCase(Response.Header('X-Content-Type-Options')), 'and is not to be sniffed');

  Response := Exchange('GET /public HTTP/1.1' + CRLF + 'Host: test' + CRLF + CRLF);
  Chk.AreEqual('public', Response.BodyText, 'the route runs after a middleware that did not stop');
  Chk.AreEqual('yes', Response.Header('X-Seen'), 'a header set by the middleware is in the answer');
end;

procedure TConfHttpServerTests.Redirect_And204;
begin
  FServer.Route('GET', '/old',
    procedure(const ARequest: TConfRequest; const AResponse: TConfResponse)
    begin
      AResponse.Redirect('/new?x=1');
    end);
  FServer.Route('DELETE', '/thing',
    procedure(const ARequest: TConfRequest; const AResponse: TConfResponse)
    begin
      AResponse.SetStatus(204);
      AResponse.SendText('');
    end);
  FServer.Start;

  var Response := Exchange('GET /old HTTP/1.1' + CRLF + 'Host: test' + CRLF + CRLF);
  Chk.AreEqual(302, Response.StatusCode, 'a redirect');
  Chk.AreEqual('/new?x=1', Response.Header('Location'), 'where to');

  var Connection := Dial;
  try
    Connection.SendText('DELETE /thing HTTP/1.1' + CRLF + 'Host: test' + CRLF + CRLF);
    Response := ReadRawResponse(Connection);
    Chk.AreEqual('HTTP/1.1 204 No Content', Response.StatusLine, '204');
    Chk.IsFalse(Response.HasHeader('Content-Length'), '204 states no length');
    Chk.IsFalse(Response.HasHeader('Transfer-Encoding'), 'and is not chunked');
    Chk.IsTrue(Connection.SilentFor(300), 'no body follows and the connection stays');
  finally
    Connection.Free;
  end;
end;

procedure TConfHttpServerTests.ClientGoesAwayMidRequest_ConnectionIsReclaimed;
begin
  var Calls := 0;
  FServer.Route('POST', '/up',
    procedure(const ARequest: TConfRequest; const AResponse: TConfResponse)
    begin
      AtomicIncrement(Calls);
      AResponse.SendText('done');
    end);
  FServer.Start;

  for var I := 1 to 20 do
  begin
    var Connection := Dial;
    try
      case I mod 3 of
        0:
          Connection.SendText('POST /up HTTP/1.1' + CRLF + 'Host: te');
        1:
          Connection.SendText('POST /up HTTP/1.1' + CRLF + 'Host: test' + CRLF + 'Content-Length: 100' + CRLF + CRLF
            + 'only this much');
        2:
          Connection.SendText('POST /up HTTP/1.1' + CRLF + 'Host: test' + CRLF + 'Transfer-Encoding: chunked' + CRLF
            + CRLF + '10' + CRLF + 'half');
      end;
    finally
      Connection.Free;
    end;
  end;

  Chk.IsTrue(FServer.WaitConnectionCount(0, 5000), 'every abandoned connection is given back');
  Chk.AreEqual(0, Calls, 'a request that never completed is never handled');
end;

procedure TConfHttpServerTests.Stop_ClosesOpenConnections;
begin
  FServer.Route('GET', '/x',
    procedure(const ARequest: TConfRequest; const AResponse: TConfResponse)
    begin
      AResponse.SendText('x');
    end);
  FServer.Start;
  var Port := FServer.Port;

  var Connection := Dial;
  try
    Connection.SendText('GET /x HTTP/1.1' + CRLF + 'Host: test' + CRLF + CRLF);
    Chk.AreEqual('x', ReadRawResponse(Connection).BodyText, 'served');

    FServer.Stop;
    Chk.IsTrue(Connection.ClosedWithin(3000), 'an idle connection is closed when the server stops');
  finally
    Connection.Free;
  end;

  var Refused := False;
  try
    TRawConnection.Dial(Port).Free;
  except
    Refused := True;
  end;
  Chk.IsTrue(Refused, 'nothing listens on the port any more');
end;

initialization
  RegisterTest(TConfHttpServerTests);

end.
