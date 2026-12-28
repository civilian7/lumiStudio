unit ApiClientSendTests;

{ The API client's engine against a server inside the test (127.0.0.1 only): the kinds of body, an API key, options,
  cookies, cancelling one request, a folder run in order, and what the history keeps. }

interface

uses
  fpcunit,
  testregistry,
  TestChk,
  Net.Http.Server,
  Net.ApiClient.Model,
  Net.ApiClient.Env,
  Net.ApiClient.Runner;

type
  TApiClientSendTests = class(TTestCase)
  strict private
    FServer: THttpServer;
    FRunner: TApiRunner;
    FColl: TApiCollection;
    FSession: TApiSession;
    FFolder: string;
    function Context: TApiContext;
    function Send(const AItem: TApiItem): TApiResponse;
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure Multipart_SendsFieldsAndFiles;
    procedure Binary_SendsTheFile;
    procedure MissingFile_IsAnError;
    procedure GraphQL_IsOneJson;
    procedure ApiKey_InHeaderAndQuery;
    procedure Redirects_AsTheOptionSays;
    procedure Cookies_AreKeptAndCanBeOff;
    procedure Charset_OfTheResponse;
    procedure Cancel_StopsThatOneOnly;
    procedure Proxy_UnreadableIsAnError;
    procedure Suite_PassesValuesOn;
    procedure Suite_StopsOnFailure;
    procedure History_HidesSecrets;
  end;

implementation

uses
  System.SysUtils,
  System.Classes,
  System.IOUtils,
  System.Diagnostics,
  System.Json,
  Net.Http.Exchange,
  Net.ApiClient.Suite,
  Net.ApiClient.History;

procedure TApiClientSendTests.SetUp;
begin
  FFolder := TPath.Combine(TPath.GetTempPath, 'lumi-api-send-' + TGUID.NewGuid.ToString);
  ForceDirectories(FFolder);
  FServer := THttpServer.Create;
  FServer.Router.Add('*', '/echo',
    procedure(AContext: THttpContext)
    begin
      var LObj := autofree TJsonObject.Create;
      LObj.S['path'] := AContext.Request.Target;
      LObj.S['contentType'] := AContext.Request.Header('Content-Type');
      LObj.S['key'] := AContext.Request.Header('X-Key');
      LObj.S['cookie'] := AContext.Request.Header('Cookie');
      LObj.S['authorization'] := AContext.Request.Header('Authorization');
      LObj.S['body'] := AContext.Request.BodyText;
      var LParts := '';
      for var LPart in AContext.Request.Parts do
      begin
        LParts := LParts + LPart.Name + '|' + LPart.FileName + '|' + LPart.Text + #10;
      end;

      LObj.S['parts'] := LParts;
      AContext.Reply.Json(LObj.ToJSON(True));
    end);
  FServer.Router.Get('/moved',
    procedure(AContext: THttpContext)
    begin
      AContext.Reply.Redirect('/echo');
    end);
  FServer.Router.Get('/login',
    procedure(AContext: THttpContext)
    begin
      AContext.Reply.Headers['Set-Cookie'] := 'sid=s-42; Path=/';
      AContext.Reply.Json('{"token":"tok-abcdef","id":42}');
    end);
  FServer.Router.Get('/latin',
    procedure(AContext: THttpContext)
    begin
      AContext.Reply.ContentType := 'text/plain; charset=iso-8859-1';
      AContext.Reply.Bytes([Ord('c'), Ord('a'), Ord('f'), $E9]);
    end);
  FServer.Router.Get('/slow',
    procedure(AContext: THttpContext)
    begin
      Sleep(3000);
      AContext.Reply.Text('late');
    end);
  Chk.IsTrue(FServer.Start('127.0.0.1', 0).Ok, 'the test server');
  FRunner := TApiRunner.Create;
  FSession := TApiSession.Create;
  FColl := TApiCollection.Create;
  FColl.Options.TimeoutSec := 10;
  FColl.Variables := [TApiKeyValue.Create('base', Format('http://127.0.0.1:%d', [FServer.Port]))];
end;

procedure TApiClientSendTests.TearDown;
begin
  FColl.Free;
  FRunner.Free;
  FSession.Free;
  FreeAndNil(FServer);
  TDirectory.Delete(FFolder, True);
end;

function TApiClientSendTests.Context: TApiContext;
begin
  Result := TApiContext.Create(FColl, nil, '', FSession, FFolder);
end;

function TApiClientSendTests.Send(const AItem: TApiItem): TApiResponse;
begin
  var LContext := autofree Context;
  var LSnapshot := autofree ApiSnapshot(AItem, FColl);
  Result := FRunner.Send(LSnapshot, LContext);
end;

function Echoed(const AResponse: TApiResponse; const AName: string): string;
begin
  Chk.AreEqual('', AResponse.Error);
  var LObj := autofree ParseJsonObject(AResponse.BodyText);
  Result := LObj.S[AName];
end;

procedure TApiClientSendTests.Multipart_SendsFieldsAndFiles;
begin
  TFile.WriteAllText(TPath.Combine(FFolder, 'note.txt'), 'inside');
  var LItem := FColl.Root.AddRequest('m', 'POST', '{{base}}/echo');
  LItem.Body.Kind := abkMultipart;
  var LFile := TApiKeyValue.Create('doc', 'note.txt');
  LFile.IsFile := True;
  LItem.Body.Fields := [TApiKeyValue.Create('who', '{{base}}'), LFile, TApiKeyValue.Create('off', 'x', False)];
  var LResponse := autofree Send(LItem);
  Chk.IsTrue(Echoed(LResponse, 'contentType').StartsWith('multipart/form-data; boundary='));
  Chk.AreEqual(Format('who||http://127.0.0.1:%d'#10'doc|note.txt|inside'#10, [FServer.Port]), Echoed(LResponse, 'parts'));
end;

procedure TApiClientSendTests.Binary_SendsTheFile;
begin
  TFile.WriteAllText(TPath.Combine(FFolder, 'b.bin'), 'raw-bytes');
  var LItem := FColl.Root.AddRequest('b', 'PUT', '{{base}}/echo');
  LItem.Body.Kind := abkBinary;
  LItem.Body.FileName := 'b.bin';
  LItem.Body.ContentType := 'application/x-test';
  var LResponse := autofree Send(LItem);
  Chk.AreEqual('raw-bytes', Echoed(LResponse, 'body'));
  Chk.AreEqual('application/x-test', Echoed(LResponse, 'contentType'));
end;

procedure TApiClientSendTests.MissingFile_IsAnError;
begin
  var LItem := FColl.Root.AddRequest('b', 'PUT', '{{base}}/echo');
  LItem.Body.Kind := abkBinary;
  LItem.Body.FileName := 'nowhere.bin';
  var LResponse := autofree Send(LItem);
  Chk.AreEqual(0, LResponse.StatusCode);
  Chk.Contains(LResponse.Error, 'nowhere.bin');
end;

procedure TApiClientSendTests.GraphQL_IsOneJson;
begin
  var LItem := FColl.Root.AddRequest('g', 'POST', '{{base}}/echo');
  LItem.Body.Kind := abkGraphQL;
  LItem.Body.Text := 'query($id: Int) { order(id: $id) { name } }';
  LItem.Body.Variables := '{"id": 7}';
  var LResponse := autofree Send(LItem);
  var LSent := autofree ParseJsonObject(Echoed(LResponse, 'body'));
  Chk.AreEqual(LItem.Body.Text, LSent.S['query']);
  Chk.AreEqual(7, LSent.O['variables'].I['id']);
  LItem.Body.Variables := '[1]';
  var LBad := autofree Send(LItem);
  Chk.AreNotEqual('', LBad.Error);
end;

procedure TApiClientSendTests.ApiKey_InHeaderAndQuery;
begin
  FColl.Auth.Kind := aakApiKey;
  FColl.Auth.KeyName := 'X-Key';
  FColl.Auth.Token := 'k 1';
  var LItem := FColl.Root.AddFolder('f').AddRequest('k', 'GET', '{{base}}/echo');
  var LResponse := autofree Send(LItem);
  Chk.AreEqual('k 1', Echoed(LResponse, 'key'), 'inherited from the collection');
  FColl.Auth.KeyInQuery := True;
  var LInQuery := autofree Send(LItem);
  Chk.AreEqual('/echo?X-Key=k+1', Echoed(LInQuery, 'path'));
end;

procedure TApiClientSendTests.Redirects_AsTheOptionSays;
begin
  var LItem := FColl.Root.AddRequest('r', 'GET', '{{base}}/moved');
  var LFollowed := autofree Send(LItem);
  Chk.AreEqual(200, LFollowed.StatusCode);
  Chk.AreEqual(1, LFollowed.Hops);
  FColl.Options.NoRedirects := True;
  var LStayed := autofree Send(LItem);
  Chk.AreEqual(302, LStayed.StatusCode);
end;

procedure TApiClientSendTests.Cookies_AreKeptAndCanBeOff;
begin
  var LLogin := FColl.Root.AddRequest('l', 'GET', '{{base}}/login');
  var LEcho := FColl.Root.AddRequest('e', 'GET', '{{base}}/echo');
  Send(LLogin).Free;
  var LWith := autofree Send(LEcho);
  Chk.AreEqual('sid=s-42', Echoed(LWith, 'cookie'));
  Chk.AreEqual(1, Integer(Length(FRunner.CookiesFor(LWith.Url))));
  FColl.Options.NoCookies := True;
  var LWithout := autofree Send(LEcho);
  Chk.AreEqual('', Echoed(LWithout, 'cookie'));
end;

procedure TApiClientSendTests.Charset_OfTheResponse;
begin
  var LResponse := autofree Send(FColl.Root.AddRequest('c', 'GET', '{{base}}/latin'));
  Chk.AreEqual('caf' + #$E9, LResponse.BodyText);
end;

procedure TApiClientSendTests.Cancel_StopsThatOneOnly;
begin
  var LContext := autofree Context;
  var LItem := autofree ApiSnapshot(FColl.Root.AddRequest('s', 'GET', '{{base}}/slow'), FColl);
  var LCancel := autofree TApiCancel.Create;
  var LStopper := TThread.CreateAnonymousThread(
    procedure
    begin
      Sleep(200);
      LCancel.Cancel;
    end);
  LStopper.FreeOnTerminate := False;
  LStopper.Start;
  var LWatch := TStopwatch.StartNew;
  var LResponse := autofree FRunner.Send(LItem, LContext, LCancel);
  LStopper.WaitFor;
  LStopper.Free;
  Chk.AreEqual(0, LResponse.StatusCode);
  Chk.AreNotEqual('', LResponse.Error);
  Chk.IsTrue(LWatch.ElapsedMilliseconds < 2000, 'did not wait for the server');
  var LOther := autofree Send(FColl.Root.AddRequest('e', 'GET', '{{base}}/echo'));
  Chk.AreEqual(200, LOther.StatusCode, 'the runner goes on');
end;

procedure TApiClientSendTests.Proxy_UnreadableIsAnError;
begin
  FColl.Options.ProxyKind := apkCustom;
  FColl.Options.Proxy := '';
  var LResponse := autofree Send(FColl.Root.AddRequest('e', 'GET', '{{base}}/echo'));
  Chk.AreNotEqual('', LResponse.Error);
end;

procedure TApiClientSendTests.Suite_PassesValuesOn;
begin
  var LLogin := FColl.Root.AddRequest('login', 'GET', '{{base}}/login');
  var LToken := Default(TApiCapture);
  LToken.Enabled := True;
  LToken.Name := 'tok';
  LToken.Source := acpJson;
  LToken.Path := 'token';
  LToken.Secret := True;
  LLogin.Captures := [LToken];
  var LUse := FColl.Root.AddFolder('f').AddRequest('use', 'GET', '{{base}}/echo');
  LUse.Auth.Kind := aakBearer;
  LUse.Auth.Token := '{{tok}}';
  LUse.Checks := [TApiCheck.Create(acsJson, 'authorization', actEqual, 'Bearer {{tok}}')];

  var LContext := autofree Context;
  var LSuite := autofree TApiSuite.Create(FColl.Root, FColl);
  Chk.AreEqual(2, LSuite.Count);
  { the run has its own copies }
  FColl.Root.Items.Clear;
  var LSeen := '';
  LSuite.Run(FRunner, LContext, nil, False,
    procedure(const AOutcome: TApiOutcome)
    begin
      LSeen := LSeen + AOutcome.Path + '=' + BoolToStr(AOutcome.Passed, True) + ' ';
      AOutcome.Free;
    end);
  Chk.AreEqual('login=True f/use=True ', LSeen);
end;

procedure TApiClientSendTests.Suite_StopsOnFailure;
begin
  for var I := 1 to 3 do
  begin
    FColl.Root.AddRequest('r' + IntToStr(I), 'GET', '{{base}}/echo').Checks :=
      [TApiCheck.Create(acsStatus, '', actEqual, if I = 2 then '500' else '200')];
  end;

  for var LStop in [False, True] do
  begin
    var LContext := autofree Context;
    var LSuite := autofree TApiSuite.Create(FColl.Root, FColl);
    var LCount := 0;
    LSuite.Run(FRunner, LContext, nil, LStop,
      procedure(const AOutcome: TApiOutcome)
      begin
        Inc(LCount);
        AOutcome.Free;
      end);
    Chk.AreEqual(if LStop then 2 else 3, LCount);
  end;
end;

procedure TApiClientSendTests.History_HidesSecrets;
begin
  var LPair := TApiKeyValue.Create('pw', 'p&ss-w0rd');
  LPair.Secret := True;
  FColl.Variables := FColl.Variables + [LPair];
  FColl.Auth.Kind := aakBasic;
  FColl.Auth.Username := 'kim';
  FColl.Auth.Password := '{{pw}}';
  var LItem := FColl.Root.AddRequest('h', 'POST', '{{base}}/echo');
  LItem.Query := [TApiKeyValue.Create('key', '{{pw}}')];
  LItem.Body.Kind := abkJson;
  LItem.Body.Text := '{"password":"{{pw}}"}';
  var LResponse := autofree Send(LItem);
  Chk.IsTrue(Echoed(LResponse, 'authorization').StartsWith('Basic '), 'the server says it all back');
  var LBase64 := Copy(Echoed(LResponse, 'authorization'), 7, MaxInt);

  var LHistory := autofree TApiHistory.Create(TPath.Combine(FFolder, 'h.jsonl'));
  LHistory.Append(LItem, LResponse);
  var LText := TFile.ReadAllText(LHistory.FileName);
  Chk.IsFalse(LText.Contains('w0rd'), LText);
  Chk.IsFalse(LText.Contains(LBase64), LText);
  Chk.IsTrue(LHistory.Recent[0].Url.EndsWith('?key=***'), LHistory.Recent[0].Url);
  Chk.IsTrue(LHistory.Recent[0].RequestJson.Contains('{{pw}}'), 'sent again with the value of then');
end;

initialization
  RegisterTest(TApiClientSendTests);

end.
