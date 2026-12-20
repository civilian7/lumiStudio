unit ApiClientRunnerTests;

{ lumi-api 실행기 — 프로세스 안 HTTP 서버를 상대로 보낸다: 변수·쿼리·헤더·본문, 추적 헤더, problem+json, OAuth2 토큰
  받기·재사용·갱신, 연결 실패. }

interface

uses
  fpcunit,
  testregistry,
  TestChk,
  Net.HttpServer,
  Net.ApiClient.Model,
  Net.ApiClient.Runner;

type
  TApiClientRunnerTests = class(TTestCase)
  strict private
    FServer: IHttpServer;
    FRunner: TApiRunner;
    FColl: TApiCollection;
    function Url(const APath: string): string;
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure Get_SendsQueryHeadersAndTrace;
    procedure Post_JsonAndFormBodies;
    procedure Problem_IsRecognized;
    procedure OAuth2_FetchesOnceThenRefreshes;
    procedure OAuth2_ExplicitAuthorizationWins;
    procedure Unreachable_ReportsErrorNotException;
    procedure Prepare_ReportsMissingVariables;
  end;

implementation

uses
  System.SysUtils,
  System.Classes,
  System.SyncObjs,
  Net.HttpServer.Base,
  Net.HttpParams,
  System.Json,
  Net.ApiClient.Env;

var
  GPasswordGrants: Integer;
  GRefreshGrants: Integer;
  GExpiresIn: Integer;

function BodyOf(const ARequest: IHttpRequest): string;
begin
  Result := '';
  if ARequest.Body is TStream then
  begin
    var LStream := TStream(ARequest.Body);
    var LBytes: TBytes;
    SetLength(LBytes, LStream.Size);
    LStream.Position := 0;
    LStream.ReadBuffer(LBytes, Length(LBytes));
    Result := TEncoding.UTF8.GetString(LBytes);
  end
  else
  begin
    if ARequest.Body is THttpUrlParams then
    begin
      Result := THttpUrlParams(ARequest.Body).Encode;
    end;
  end;
end;

procedure TApiClientRunnerTests.SetUp;
begin
  GPasswordGrants := 0;
  GRefreshGrants := 0;
  GExpiresIn := 3600;
  FServer := THttpServer.Create(1, False);
  FServer.Listen('127.0.0.1', 0);

  FServer.All('/echo',
    procedure(const ARequest: IHttpRequest; const AResponse: IHttpResponse; var AHandled: Boolean)
    begin
      AHandled := True;
      var LObj := TJsonObject.Create;
      try
        LObj.S['method'] := ARequest.Method;
        LObj.S['path'] := ARequest.RawPathAndParams;
        LObj.S['x-a'] := ARequest.Header['X-A'];
        LObj.S['contentType'] := ARequest.Header['Content-Type'];
        LObj.S['traceparent'] := ARequest.Header['traceparent'];
        LObj.S['authorization'] := ARequest.Header['Authorization'];
        LObj.S['body'] := BodyOf(ARequest);
        AResponse.Json(LObj.ToJSON(True));
      finally
        LObj.Free;
      end;
    end);

  FServer.Get('/problem',
    procedure(const ARequest: IHttpRequest; const AResponse: IHttpResponse; var AHandled: Boolean)
    begin
      AHandled := True;
      AResponse.StatusCode := 404;
      AResponse.ContentType := 'application/problem+json';
      AResponse.Send('{"type":"about:blank","title":"Not Found","status":404,"detail":"no order 7"}');
    end);

  FServer.Post('/token',
    procedure(const ARequest: IHttpRequest; const AResponse: IHttpResponse; var AHandled: Boolean)
    begin
      AHandled := True;
      var LForm := THttpUrlParams.Create;
      try
        LForm.Decode(BodyOf(ARequest));
        var LGrant := LForm['grant_type'];
        if (LForm['client_id'] <> 'app') or
          ((LGrant = 'password') and ((LForm['username'] <> 'dev') or (LForm['password'] <> 'pw'))) then
        begin
          AResponse.StatusCode := 400;
          AResponse.Json('{"error":"invalid_grant"}');
          Exit;
        end;

        var LN: Integer;
        if LGrant = 'password' then
        begin
          LN := TInterlocked.Increment(GPasswordGrants);
        end
        else
        begin
          LN := 100 + TInterlocked.Increment(GRefreshGrants);
        end;

        AResponse.Json(Format('{"access_token":"t%d","refresh_token":"r%d","expires_in":%d}',
          [LN, LN, GExpiresIn]));
      finally
        LForm.Free;
      end;
    end);

  FServer.Start;
  Chk.IsTrue(FServer.Active, '사전 조건: 시험 서버');

  FRunner := TApiRunner.Create;
  FRunner.TimeoutSec := 10;
  FColl := TApiCollection.Create;
  FColl.Variables := [TApiKeyValue.Create('base', Format('http://127.0.0.1:%d', [FServer.Port]))];
end;

procedure TApiClientRunnerTests.TearDown;
begin
  FColl.Free;
  FRunner.Free;
  if Assigned(FServer) then
  begin
    FServer.Stop;
  end;

  FServer := nil;
end;

function TApiClientRunnerTests.Url(const APath: string): string;
begin
  Result := '{{base}}' + APath;
end;

function Lookup(const AColl: TApiCollection): TApiLookup;
begin
  Result := ApiLookupOf(nil, '', AColl);
end;

function JsonOf(const AResp: TApiResponse): TJsonObject;
begin
  Result := TJsonObject.Parse(AResp.BodyText) as TJsonObject;
end;

procedure TApiClientRunnerTests.Get_SendsQueryHeadersAndTrace;
begin
  var LReq := FColl.Root.AddRequest('echo', 'GET', Url('/echo?fixed=1'));
  LReq.Query := [TApiKeyValue.Create('q', 'a b&c'), TApiKeyValue.Create('off', 'x', False)];
  LReq.Headers := [TApiKeyValue.Create('X-A', '{{base}}')];
  var LResp := FRunner.Send(LReq, FColl, Lookup(FColl));
  try
    Chk.AreEqual('', LResp.Error);
    Chk.AreEqual(200, LResp.StatusCode);
    Chk.IsTrue(LResp.IsJson);
    var LObj := JsonOf(LResp);
    try
      Chk.AreEqual('/echo?fixed=1&q=a+b%26c', LObj.S['path'], '쿼리는 인코딩해 덧붙이고, 꺼 둔 것은 뺀다');
      Chk.AreEqual(Format('http://127.0.0.1:%d', [FServer.Port]), LObj.S['x-a'], '헤더 값도 변수를 푼다');
      Chk.AreEqual(LResp.TraceId, ApiTraceIdOf(LObj.S['traceparent']), '서버가 받은 trace id = 응답에 적힌 것');
      Chk.AreEqual('', LObj.S['authorization'], '인증 없음');
    finally
      LObj.Free;
    end;

    Chk.IsTrue(LResp.PrettyBody.Contains(#10 + '  "method"'), 'JSON 은 들여써서 보여 준다');
  finally
    LResp.Free;
  end;
end;

procedure TApiClientRunnerTests.Post_JsonAndFormBodies;
begin
  var LReq := FColl.Root.AddRequest('json', 'POST', Url('/echo'));
  LReq.Body.Kind := abkJson;
  LReq.Body.Text := '{"base":"{{base}}","name":"한글"}';
  var LResp := FRunner.Send(LReq, FColl, Lookup(FColl));
  try
    var LObj := JsonOf(LResp);
    try
      Chk.AreEqual('application/json', LObj.S['contentType'], 'JSON 본문이면 Content-Type 을 붙인다');
      Chk.Contains(LObj.S['body'], '"name":"한글"', 'UTF-8 로 보낸다');
      Chk.Contains(LObj.S['body'], '"base":"http://127.0.0.1:', '본문도 변수를 푼다');
    finally
      LObj.Free;
    end;
  finally
    LResp.Free;
  end;

  LReq := FColl.Root.AddRequest('form', 'POST', Url('/echo'));
  LReq.Body.Kind := abkForm;
  LReq.Body.Fields := [TApiKeyValue.Create('a', '1 2'), TApiKeyValue.Create('b', '&'),
    TApiKeyValue.Create('off', 'x', False)];
  LResp := FRunner.Send(LReq, FColl, Lookup(FColl));
  try
    var LObj := JsonOf(LResp);
    try
      Chk.AreEqual('application/x-www-form-urlencoded', LObj.S['contentType']);
      // 주의: 시험 서버는 받은 폼을 풀었다가 다시 인코딩해 돌려준다 — 바이트가 아니라 푼 값을 본다.
      var LForm := THttpUrlParams.Create;
      try
        LForm.Decode(LObj.S['body']);
        Chk.AreEqual('1 2', LForm['a']);
        Chk.AreEqual('&', LForm['b']);
        Chk.AreEqual('', LForm['off'], '꺼 둔 필드는 보내지 않는다');
      finally
        LForm.Free;
      end;
    finally
      LObj.Free;
    end;
  finally
    LResp.Free;
  end;
end;

procedure TApiClientRunnerTests.Problem_IsRecognized;
begin
  var LReq := FColl.Root.AddRequest('p', 'GET', Url('/problem'));
  var LResp := FRunner.Send(LReq, FColl, Lookup(FColl));
  try
    Chk.AreEqual(404, LResp.StatusCode);
    Chk.AreEqual('', LResp.Error, '오류 상태도 응답이다');
    var LTitle, LDetail: string;
    Chk.IsTrue(LResp.TryProblem(LTitle, LDetail));
    Chk.AreEqual('Not Found', LTitle);
    Chk.AreEqual('no order 7', LDetail);
  finally
    LResp.Free;
  end;
end;

procedure TApiClientRunnerTests.OAuth2_FetchesOnceThenRefreshes;
begin
  FColl.Auth.Kind := aakOAuth2Password;
  FColl.Auth.TokenUrl := Url('/token');
  FColl.Auth.ClientId := 'app';
  FColl.Auth.Username := 'dev';
  FColl.Auth.Password := '{{pw}}';
  FColl.Variables := FColl.Variables + [TApiKeyValue.Create('pw', 'pw')];
  var LReq := FColl.Root.AddRequest('echo', 'GET', Url('/echo'));

  for var I := 1 to 3 do
  begin
    var LResp := FRunner.Send(LReq, FColl, Lookup(FColl));
    try
      var LObj := JsonOf(LResp);
      try
        Chk.AreEqual('Bearer t1', LObj.S['authorization'], '받아 둔 토큰을 다시 쓴다');
      finally
        LObj.Free;
      end;
    finally
      LResp.Free;
    end;
  end;

  Chk.AreEqual(1, GPasswordGrants, '토큰은 한 번만 받는다');

  // 곧 만료될 토큰 — 다음 보내기는 refresh_token 으로 갱신한다.
  FRunner.Tokens.Clear;
  GExpiresIn := 5;
  FRunner.Send(LReq, FColl, Lookup(FColl)).Free;
  var LResp := FRunner.Send(LReq, FColl, Lookup(FColl));
  try
    var LObj := JsonOf(LResp);
    try
      Chk.AreEqual('Bearer t101', LObj.S['authorization'], '만료가 가까우면 refresh 로 갱신');
    finally
      LObj.Free;
    end;
  finally
    LResp.Free;
  end;

  Chk.AreEqual(2, GPasswordGrants);
  Chk.AreEqual(1, GRefreshGrants);

  // 틀린 비밀번호 — 보내지 않고 이유를 알린다.
  FRunner.Tokens.Clear;
  FColl.Variables := [FColl.Variables[0], TApiKeyValue.Create('pw', 'wrong')];
  LResp := FRunner.Send(LReq, FColl, Lookup(FColl));
  try
    Chk.AreEqual(0, LResp.StatusCode);
    Chk.Contains(LResp.Error, 'invalid_grant');
  finally
    LResp.Free;
  end;
end;

procedure TApiClientRunnerTests.OAuth2_ExplicitAuthorizationWins;
begin
  FColl.Auth.Kind := aakOAuth2Password;
  FColl.Auth.TokenUrl := Url('/token');
  var LReq := FColl.Root.AddRequest('echo', 'GET', Url('/echo'));
  LReq.Headers := [TApiKeyValue.Create('Authorization', 'Bearer mine')];
  var LResp := FRunner.Send(LReq, FColl, Lookup(FColl));
  try
    var LObj := JsonOf(LResp);
    try
      Chk.AreEqual('Bearer mine', LObj.S['authorization']);
    finally
      LObj.Free;
    end;
  finally
    LResp.Free;
  end;

  Chk.AreEqual(0, GPasswordGrants, '직접 넣은 Authorization 이 있으면 토큰을 받으러 가지 않는다');
end;

procedure TApiClientRunnerTests.Unreachable_ReportsErrorNotException;
begin
  var LPort := FServer.Port;
  FServer.Stop;
  var LReq := FColl.Root.AddRequest('x', 'GET', Format('http://127.0.0.1:%d/echo', [LPort]));
  var LResp := FRunner.Send(LReq, FColl, Lookup(FColl));
  try
    Chk.AreEqual(0, LResp.StatusCode);
    Chk.AreNotEqual('', LResp.Error, '보내지 못한 이유');
  finally
    LResp.Free;
  end;
end;

procedure TApiClientRunnerTests.Prepare_ReportsMissingVariables;
begin
  var LReq := FColl.Root.AddRequest('x', 'GET', '{{host}}/a/{{id}}');
  var LPrep := FRunner.Prepare(LReq, FColl, Lookup(FColl));
  Chk.AreEqual(2, Integer(Length(LPrep.Missing)));
  Chk.AreEqual('host', LPrep.Missing[0]);
  Chk.AreNotEqual('', LPrep.Header('traceparent'));
end;

initialization
  RegisterTest(TApiClientRunnerTests);

end.
