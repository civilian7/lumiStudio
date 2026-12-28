unit ApiClientFormatTests;

{ The API client's engine without a network: what version 2 of the file adds, where secret values go, the checks, the
  values taken out of a response, imports and the Pascal code. }

interface

uses
  fpcunit,
  testregistry,
  TestChk;

type
  TApiClientFormatTests = class(TTestCase)
  published
    procedure Format2_RoundTrip;
    procedure Format2_OnlyWhenNeeded;
    procedure Secrets_LeaveTheCollectionFile;
    procedure Secrets_OfTwoRequestsOfOneName;
    procedure Environments_EditAndSave;
    procedure Environments_SecretWithoutValueIsMissing;
    procedure Mask_AllWritings;
    procedure Items_MoveAndDuplicate;
    procedure Json_Indented;
    procedure Environments_MovedToAnotherFolder;
    procedure JsonPath_Values;
    procedure Checks_Compare;
    procedure Captures_IntoTheSession;
    procedure Variables_OfARequest;
    procedure Curl_FormAndFile;
    procedure Import_Postman;
    procedure Import_PostmanEnvironment;
    procedure Import_OpenApiJson;
    procedure Import_OpenApiYaml;
    procedure Import_RejectsOthers;
    procedure Pascal_KeepsSecretsOut;
    procedure PrivateFile_Exposed;
  end;

implementation

uses
  System.SysUtils,
  System.IOUtils,
  Net.ApiClient.Model,
  Net.ApiClient.Env,
  Net.ApiClient.Runner,
  Net.ApiClient.Checks,
  Net.ApiClient.Import,
  Net.ApiClient.Code,
  Net.ApiClient.Curl;

function NewFolder: string;
begin
  Result := TPath.Combine(TPath.GetTempPath, 'lumi-api-' + TGUID.NewGuid.ToString);
  ForceDirectories(Result);
end;

function SecretPair(const AName, AValue: string): TApiKeyValue;
begin
  Result := TApiKeyValue.Create(AName, AValue);
  Result.Secret := True;
end;

procedure TApiClientFormatTests.Format2_RoundTrip;
begin
  var LColl := autofree TApiCollection.Create;
  LColl.Name := 'n';
  LColl.Options.TimeoutSec := 5;
  LColl.Options.NoRedirects := True;
  LColl.Options.ProxyKind := apkCustom;
  LColl.Options.Proxy := 'proxy:3128';
  var LItem := LColl.Root.AddRequest('up', 'POST', '/u');
  LItem.Body.Kind := abkMultipart;
  var LFile := TApiKeyValue.Create('f', 'a.txt');
  LFile.IsFile := True;
  LItem.Body.Fields := [LFile, TApiKeyValue.Create('t', 'x')];
  LItem.Auth.Kind := aakApiKey;
  LItem.Auth.KeyName := 'X-Key';
  LItem.Auth.Token := '{{key}}';
  LItem.Auth.KeyInQuery := True;
  LItem.Checks := [TApiCheck.Create(acsHeader, 'ETag', actExists, ''), TApiCheck.Create(acsStatus, '', actEqual, '2xx')];
  LItem.Checks[1].Enabled := False;
  var LCapture := Default(TApiCapture);
  LCapture.Name := 'id';
  LCapture.Source := acpJson;
  LCapture.Path := 'data.id';
  LCapture.Enabled := True;
  LItem.Captures := [LCapture];
  var LQuery := LColl.Root.AddRequest('q', 'POST', '/g');
  LQuery.Body.Kind := abkGraphQL;
  LQuery.Body.Text := '{ a }';
  LQuery.Body.Variables := '{"x":1}';

  var LJson := LColl.ToJson;
  Chk.IsTrue(LJson.Contains('"lumi-api/2"'));
  var LBack := autofree TApiCollection.FromJson(LJson);
  Chk.AreEqual(LJson, LBack.ToJson, 'read and written again: the same bytes');
  var LRead := LBack.AllRequests[0];
  Chk.IsTrue(LRead.Body.Fields[0].IsFile);
  Chk.AreEqual(Ord(aakApiKey), Ord(LRead.Auth.Kind));
  Chk.IsTrue(LRead.Auth.KeyInQuery);
  Chk.AreEqual(2, Integer(Length(LRead.Checks)));
  Chk.IsFalse(LRead.Checks[1].Enabled);
  Chk.AreEqual('data.id', LRead.Captures[0].Path);
  Chk.AreEqual('{"x":1}', LBack.AllRequests[1].Body.Variables);
  Chk.AreEqual(5, LBack.Options.TimeoutSec);
  Chk.IsTrue(LBack.Options.NoRedirects);
  Chk.AreEqual('proxy:3128', LBack.Options.Proxy);
end;

procedure TApiClientFormatTests.Format2_OnlyWhenNeeded;
begin
  var LColl := autofree TApiCollection.Create;
  var LItem := LColl.Root.AddRequest('a', 'GET', '/a');
  LItem.Checks := [TApiCheck.Create(acsStatus, '', actEqual, '200'), TApiCheck.Create(acsTime, '', actAtMost, '900'),
    TApiCheck.Create(acsJson, 'a.b', actEqual, '1'), TApiCheck.Create(acsJson, 'c', actExists, '')];
  var LJson := LColl.ToJson;
  Chk.IsTrue(LJson.Contains('"lumi-api/1"'), 'what version 1 can say stays version 1');
  Chk.IsTrue(LJson.Contains('"expect"'));
  var LBack := autofree TApiCollection.FromJson(LJson);
  Chk.AreEqual(4, Integer(Length(LBack.AllRequests[0].Checks)));
  Chk.AreEqual(Ord(actExists), Ord(LBack.AllRequests[0].Checks[3].Test));

  LItem.Checks := [TApiCheck.Create(acsJson, 'c', actExists, ''), TApiCheck.Create(acsStatus, '', actEqual, '200')];
  Chk.IsTrue(LColl.ToJson.Contains('"lumi-api/2"'), 'another order is not what "expect" holds');
end;

procedure TApiClientFormatTests.Secrets_LeaveTheCollectionFile;
begin
  var LDir := NewFolder;
  try
    var LFile := TPath.Combine(LDir, 'a' + API_EXT);
    var LColl := autofree TApiCollection.Create;
    LColl.Variables := [SecretPair('pw', 'hunter-22'), TApiKeyValue.Create('open', 'yes')];
    LColl.Auth.Kind := aakBearer;
    LColl.Auth.Token := 'token-literal';
    LColl.Options.ProxyKind := apkCustom;
    LColl.Options.Proxy := 'me:proxy-pass@proxy:3128';
    var LItem := LColl.Root.AddFolder('f').AddRequest('r', 'GET', '/r');
    LItem.Headers := [TApiKeyValue.Create('Cookie', 'sid=cookie-literal'), TApiKeyValue.Create('X-API-Key', '{{pw}}')];

    var LEnvs := autofree TApiEnvironments.Create;
    LEnvs.KeepSecrets(LColl, LFile);
    LEnvs.SaveToFolder(LDir);
    LColl.SaveToFile(LFile);
    var LText := TFile.ReadAllText(LFile);
    for var LSecret in ['hunter-22', 'token-literal', 'proxy-pass', 'cookie-literal'] do
    begin
      Chk.IsFalse(LText.Contains(LSecret), LSecret + ' is not in the shared file');
      Chk.IsTrue(TFile.ReadAllText(TPath.Combine(LDir, API_ENV_PRIVATE_FILE)).Contains(LSecret), LSecret + ' is kept');
    end;

    Chk.IsTrue(LText.Contains('{{pw}}'), 'a reference is not a secret');
    Chk.AreEqual('hunter-22', LColl.Variables[0].Value, 'the open collection keeps its values');

    var LAgain := autofree TApiEnvironments.Create;
    LAgain.LoadFromFolder(LDir);
    Chk.AreEqual(0, Integer(Length(LAgain.Names)), 'the part of a collection is no environment');
    var LBack := autofree TApiCollection.LoadFromFile(LFile);
    LAgain.RestoreSecrets(LBack, LFile);
    Chk.AreEqual('hunter-22', LBack.Variables[0].Value);
    Chk.AreEqual('token-literal', LBack.Auth.Token);
    Chk.AreEqual('me:proxy-pass@proxy:3128', LBack.Options.Proxy);
    Chk.AreEqual('sid=cookie-literal', LBack.AllRequests[0].Headers[0].Value);
    LAgain.KeepSecrets(LBack, LFile);
    Chk.IsFalse(LAgain.Changed, 'nothing to write when nothing changed');
  finally
    TDirectory.Delete(LDir, True);
  end;
end;

procedure TApiClientFormatTests.Secrets_OfTwoRequestsOfOneName;
begin
  var LColl := autofree TApiCollection.Create;
  for var LToken in ['first', 'second'] do
  begin
    var LItem := LColl.Root.AddRequest('same', 'GET', '/');
    LItem.Auth.Kind := aakBearer;
    LItem.Auth.Token := LToken;
  end;

  var LEnvs := autofree TApiEnvironments.Create;
  LEnvs.KeepSecrets(LColl, 'x.lumiapi');
  var LBack := autofree TApiCollection.FromJson(LColl.ToJson);
  Chk.AreEqual('', LBack.AllRequests[1].Auth.Token);
  LEnvs.RestoreSecrets(LBack, 'x.lumiapi');
  Chk.AreEqual('first', LBack.AllRequests[0].Auth.Token);
  Chk.AreEqual('second', LBack.AllRequests[1].Auth.Token);
end;

procedure TApiClientFormatTests.Environments_EditAndSave;
begin
  var LDir := NewFolder;
  try
    TFile.WriteAllText(TPath.Combine(LDir, API_ENV_FILE), '{"dev":{"Base":"http://a","user":"u"},"old":{}}');
    var LEnvs := autofree TApiEnvironments.Create;
    LEnvs.LoadFromFolder(LDir);
    Chk.IsFalse(LEnvs.Changed);
    Chk.AreEqual('Base', LEnvs.Variables('dev')[0].Name, 'as it was written');
    LEnvs.SetVariables('dev', [TApiKeyValue.Create('Base', 'http://b'), SecretPair('user', 'secret-user'),
      SecretPair('pw', 'secret-pw')]);
    Chk.IsTrue(LEnvs.Rename('old', 'new'));
    Chk.IsFalse(LEnvs.Rename('new', 'dev'), 'a name is taken once');
    Chk.IsFalse(LEnvs.Add('*x'));
    LEnvs.SaveToFolder(LDir);
    var LShared := TFile.ReadAllText(TPath.Combine(LDir, API_ENV_FILE));
    Chk.IsFalse(LShared.Contains('secret-'), 'no secret value in the shared file');
    Chk.IsTrue(LShared.Contains('"pw"'), 'its name is');

    var LBack := autofree TApiEnvironments.Create;
    LBack.LoadFromFolder(LDir);
    Chk.AreEqual(2, Integer(Length(LBack.Names)));
    Chk.AreEqual('new', LBack.Names[1]);
    var LVariables := LBack.Variables('dev');
    Chk.AreEqual(3, Integer(Length(LVariables)));
    Chk.IsTrue(LVariables[2].Secret);
    Chk.AreEqual('secret-pw', LVariables[2].Value);
  finally
    TDirectory.Delete(LDir, True);
  end;
end;

procedure TApiClientFormatTests.Environments_SecretWithoutValueIsMissing;
begin
  var LEnvs := autofree TApiEnvironments.Create;
  LEnvs.SetVariables('dev', [SecretPair('pw', '')]);
  var LContext := autofree TApiContext.Create(nil, LEnvs, 'dev', nil, '');
  Chk.AreEqual(1, Integer(Length(ApiExpand('{{pw}}', LContext.Lookup).Missing)), 'missing, not sent as an empty value');
end;

procedure TApiClientFormatTests.Mask_AllWritings;
begin
  var LSecrets: TArray<string> := ['p&ss "word"', 'ab'];
  Chk.AreEqual('x *** y', ApiMask('x p&ss "word" y', LSecrets));
  Chk.AreEqual('?q=***&z=1', ApiMask('?q=' + ApiUrlEncode('p&ss "word"') + '&z=1', LSecrets));
  Chk.AreEqual('{"a":"***"}', ApiMask('{"a":"p&ss \"word\""}', LSecrets));
  Chk.AreEqual('cab ***', ApiMask('cab ab', LSecrets), 'a short one only where it stands alone');
  Chk.AreEqual('same', ApiMask('same', ['', ' ']));
end;

procedure TApiClientFormatTests.Items_MoveAndDuplicate;
begin
  var LColl := autofree TApiCollection.Create;
  var LFolder := LColl.Root.AddFolder('f');
  var LInner := LFolder.AddFolder('g');
  var LItem := LColl.Root.AddRequest('r', 'GET', '/');
  Chk.IsFalse(LFolder.MoveTo(LInner, 0), 'a folder does not go into itself');
  Chk.IsTrue(LItem.MoveTo(LInner, 0));
  Chk.AreEqual('f/g/r', LItem.Path);
  Chk.AreEqual(1, LColl.Items.Count);
  var LCopy := LFolder.Duplicate;
  Chk.AreEqual(2, LColl.Items.Count);
  Chk.AreEqual(2, Integer(Length(LColl.AllRequests)));
  Chk.AreEqual('f/g/r', LCopy.Requests[0].Path);
end;

procedure TApiClientFormatTests.Environments_MovedToAnotherFolder;
begin
  var LDir := NewFolder;
  try
    TFile.WriteAllText(TPath.Combine(LDir, API_ENV_FILE), '{"dev":{"base":"theirs","user":"u","pw":"env:"},"qa":{"x":"1"}}');
    TFile.WriteAllText(TPath.Combine(LDir, API_ENV_PRIVATE_FILE), '{"dev":{"pw":"their-pw"},"*b.lumiapi":{"k":"v"}}');
    var LEnvs := autofree TApiEnvironments.Create;
    LEnvs.SetShared('dev', 'base', 'ours');
    LEnvs.SetPrivate('*old.lumiapi', 'k', 'left-behind');
    LEnvs.MoveToFolder(LDir);
    LEnvs.SaveToFolder(LDir);

    var LBack := autofree TApiEnvironments.Create;
    LBack.LoadFromFolder(LDir);
    var LValue: string;
    Chk.IsTrue(LBack.TryGet('dev', 'base', LValue));
    Chk.AreEqual('ours', LValue);
    Chk.IsTrue(LBack.TryGet('dev', 'pw', LValue));
    Chk.AreEqual('their-pw', LValue);
    Chk.IsTrue(LBack.Has('qa'), 'what was there stays');
    var LPrivate := TFile.ReadAllText(TPath.Combine(LDir, API_ENV_PRIVATE_FILE));
    Chk.IsTrue(LPrivate.Contains('*b.lumiapi'), 'so do the secrets of the collection beside');
    Chk.IsFalse(LPrivate.Contains('left-behind'), 'those of the old folder do not come along');
  finally
    TDirectory.Delete(LDir, True);
  end;
end;

procedure TApiClientFormatTests.Json_Indented;
begin
  Chk.AreEqual('{'#10'  "a": 1.10,'#10'  "b": ['#10'    {{x}},'#10'    "c:,\"{"'#10'  ],'#10'  "e": {}'#10'}',
    ApiIndentJson('{"a":1.10,"b":[{{x}},"c:,\"{"],"e":{ }}'), 'only the spaces change');
  for var LText in ['{"a":', 'plain', '"open', '}{'] do
  begin
    Chk.AreEqual(LText, ApiIndentJson(LText));
  end;
end;

procedure TApiClientFormatTests.JsonPath_Values;
const
  JSON = '{"a":{"b":[{"id":7},{"id":"x y"}]},"c.d":true,"n":null,"t":"12345","e":[],"f":1.5}';
var
  LValue: string;

  procedure Expect(const APath, AValue: string);
  begin
    Chk.IsTrue(ApiJsonValue(JSON, APath, LValue), APath);
    Chk.AreEqual(AValue, LValue, APath);
  end;

begin
  Expect('a.b[0].id', '7');
  Expect('$.a.b[1].id', 'x y');
  Expect('$[''c.d'']', 'true');
  Expect('n', 'null');
  Expect('a.b[0]', '{"id":7}');
  Expect('a.b.length()', '2');
  Expect('t.length()', '5');
  Expect('e.length()', '0');
  Expect('f', '1.5');
  for var LPath in ['a.x', 'a.b[2]', 'a.b[x]', 't.u', 'a[0]'] do
  begin
    Chk.IsFalse(ApiJsonValue(JSON, LPath, LValue), LPath);
  end;

  Chk.IsTrue(ApiJsonValue('[1,2]', '$[1]', LValue));
  Chk.AreEqual('2', LValue);
  Chk.IsFalse(ApiJsonValue('no json', 'a', LValue));
end;

function SampleResponse: TApiResponse;
begin
  Result := TApiResponse.Create;
  Result.StatusCode := 201;
  Result.ElapsedMs := 120;
  Result.ContentType := 'application/json';
  Result.Headers := [TApiKeyValue.Create('ETag', '"abc"'), TApiKeyValue.Create('Set-Cookie', 'sid=s-1; Path=/'),
    TApiKeyValue.Create('Set-Cookie', 'other=2')];
  Result.Body := TEncoding.UTF8.GetBytes('{"id":7,"name":"kim","token":"t-secret-1"}');
end;

procedure TApiClientFormatTests.Checks_Compare;
begin
  var LResponse := autofree SampleResponse;
  var LColl := autofree TApiCollection.Create;
  LColl.Variables := [TApiKeyValue.Create('who', 'kim')];
  var LContext := autofree TApiContext.Create(LColl, nil, '', nil, '');
  var LGood: TApiChecks := [TApiCheck.Create(acsStatus, '', actEqual, '201'), TApiCheck.Create(acsStatus, '', actEqual, '2xx'),
    TApiCheck.Create(acsStatus, '', actNotEqual, '5xx'), TApiCheck.Create(acsTime, '', actAtMost, '120'),
    TApiCheck.Create(acsHeader, 'etag', actContains, 'abc'), TApiCheck.Create(acsHeader, 'X-No', actMissing, ''),
    TApiCheck.Create(acsJson, 'id', actEqual, '7.0'), TApiCheck.Create(acsJson, 'id', actAtLeast, '7'),
    TApiCheck.Create(acsJson, 'name', actEqual, '{{who}}'), TApiCheck.Create(acsBody, '', actMatches, '"id":\d+')];
  for var LResult in ApiCheckResponse(LResponse, LGood, LContext) do
  begin
    Chk.IsTrue(LResult.Passed, CHECK_SUBJECT_NAMES[LResult.Check.Subject] + ' ' + CHECK_TEST_NAMES[LResult.Check.Test]);
  end;

  var LBad: TApiChecks := [TApiCheck.Create(acsStatus, '', actEqual, '200'), TApiCheck.Create(acsTime, '', actAtMost, '119'),
    TApiCheck.Create(acsJson, 'nope', actExists, ''), TApiCheck.Create(acsJson, 'nope', actEqual, ''),
    TApiCheck.Create(acsBody, '', actMatches, '(')];
  var LResults := ApiCheckResponse(LResponse, LBad, LContext);
  Chk.AreEqual(5, Integer(Length(LResults)));
  for var LResult in LResults do
  begin
    Chk.IsFalse(LResult.Passed, CHECK_SUBJECT_NAMES[LResult.Check.Subject] + ' ' + CHECK_TEST_NAMES[LResult.Check.Test]);
  end;

  LBad[0].Enabled := False;
  Chk.AreEqual(4, Integer(Length(ApiCheckResponse(LResponse, LBad, LContext))), 'one that is off is not made');
end;

procedure TApiClientFormatTests.Captures_IntoTheSession;

  function Capture(const AName: string; ASource: TApiCaptureSource; const APath: string; ASecret: Boolean): TApiCapture;
  begin
    Result.Enabled := True;
    Result.Name := AName;
    Result.Source := ASource;
    Result.Path := APath;
    Result.Secret := ASecret;
  end;

begin
  var LResponse := autofree SampleResponse;
  var LSession := autofree TApiSession.Create;
  var LColl := autofree TApiCollection.Create;
  LColl.Variables := [TApiKeyValue.Create('id', 'old')];
  var LContext := autofree TApiContext.Create(LColl, nil, '', LSession, '');
  var LResults := ApiCaptureValues(LResponse, [Capture('id', acpJson, 'id', False), Capture('sid', acpCookie, 'sid', False),
    Capture('tag', acpHeader, 'ETag', False), Capture('who', acpBody, '"name":"(\w+)"', False),
    Capture('tok', acpJson, 'token', True), Capture('no', acpJson, 'no', False)], LContext);
  Chk.AreEqual(6, Integer(Length(LResults)));
  Chk.IsFalse(LResults[5].Found);
  Chk.AreEqual('7 s-1 "abc" kim t-secret-1', LContext.Expand('{{id}} {{sid}} {{tag}} {{who}} {{tok}}'),
    'what was taken out goes before the variables of the file');
  Chk.AreEqual('a ***', ApiMask('a t-secret-1', LContext.Secrets));
  Chk.AreEqual('b ***', ApiMask('b t-secret-1', LResponse.Secrets));
end;

procedure TApiClientFormatTests.Variables_OfARequest;
begin
  var LColl := autofree TApiCollection.Create;
  LColl.Variables := [TApiKeyValue.Create('base', 'http://{{host}}'), TApiKeyValue.Create('host', 'h'), SecretPair('k', 'v-1')];
  var LItem := LColl.Root.AddRequest('r', 'GET', '{{base}}/{{nope}}');
  LItem.Auth.Kind := aakBearer;
  LItem.Auth.Token := '{{k}}';
  var LContext := autofree TApiContext.Create(LColl, nil, '', nil, '');
  var LVariables := ApiVariablesOf(LItem, LContext);
  Chk.AreEqual(4, Integer(Length(LVariables)));
  Chk.AreEqual(Ord(aorCollection), Ord(LVariables[0].Origin));
  Chk.AreEqual(Ord(aorNone), Ord(LVariables[1].Origin));
  Chk.IsTrue(LVariables[2].Secret);
  Chk.AreEqual('host', LVariables[3].Name, 'the ones the values name too');
end;

procedure TApiClientFormatTests.Curl_FormAndFile;
begin
  var LItem := autofree ApiFromCurl('curl http://h/u -F "name=kim" -F "doc=@C:\a b\x.pdf;type=application/pdf"');
  Chk.AreEqual('POST', LItem.Method);
  Chk.AreEqual(Ord(abkMultipart), Ord(LItem.Body.Kind));
  Chk.IsTrue(LItem.Body.Fields[1].IsFile);
  Chk.AreEqual('C:\a b\x.pdf', LItem.Body.Fields[1].Value);
  var LPrepared := Default(TApiPrepared);
  LPrepared.Method := 'POST';
  LPrepared.Url := 'http://h/u';
  LPrepared.Parts := LItem.Body.Fields;
  var LBack := autofree ApiFromCurl(ApiToCurl(LPrepared));
  Chk.AreEqual(2, Integer(Length(LBack.Body.Fields)));
  Chk.AreEqual('C:\a b\x.pdf', LBack.Body.Fields[1].Value);

  var LFile := autofree ApiFromCurl('curl --data-binary @data.bin http://h/u');
  Chk.AreEqual(Ord(abkBinary), Ord(LFile.Body.Kind));
  Chk.AreEqual('data.bin', LFile.Body.FileName);
end;

procedure TApiClientFormatTests.Import_Postman;
const
  JSON = '''
    {"info":{"name":"Shop","schema":"https://schema.getpostman.com/json/collection/v2.1.0/collection.json"},
     "variable":[{"key":"base","value":"http://h"},{"key":"apiToken","value":"abc-123"}],
     "auth":{"type":"bearer","bearer":[{"key":"token","value":"{{apiToken}}","type":"string"}]},
     "event":[{"listen":"test","script":{"exec":["x"]}}],
     "item":[
      {"name":"Orders","auth":{"type":"apikey","apikey":[{"key":"key","value":"X-K"},{"key":"value","value":"{{k}}"},{"key":"in","value":"query"}]},
       "item":[
        {"name":"Get","request":{"method":"GET","header":[{"key":"Accept","value":"*/*"},{"key":"Off","value":"1","disabled":true}],
          "url":{"raw":"{{base}}/orders/:id/:line?full=1","query":[{"key":"full","value":"1"},{"key":"skip","value":"2","disabled":true}],
                 "variable":[{"key":"id","value":"7"},{"key":"line"}]}},"response":[{},{}]},
        {"name":"Make","event":[{"listen":"prerequest"}],"request":{"method":"POST","url":"{{base}}/orders?a=b%20c",
          "auth":{"type":"noauth"},"body":{"mode":"raw","raw":"{\"n\":1}","options":{"raw":{"language":"json"}}}}},
        {"name":"Up","request":{"method":"POST","url":{"raw":"{{base}}/up"},
          "body":{"mode":"formdata","formdata":[{"key":"f","type":"file","src":"/tmp/a.txt"},{"key":"t","value":"x","type":"text"}]}}},
        {"name":"Form","request":{"method":"POST","url":{"raw":"{{base}}/form"},
          "body":{"mode":"urlencoded","urlencoded":[{"key":"a","value":"1"}]}}},
        {"name":"Graph","request":{"method":"POST","url":{"raw":"{{base}}/g"},
          "body":{"mode":"graphql","graphql":{"query":"{ a }","variables":"{\"x\":1}"}}}}
       ]},
      {"name":"Ping","request":"http://h/ping"},
      {"name":"Digest","request":{"method":"GET","url":"http://h/d","auth":{"type":"digest"}}}
     ]}
    ''';
begin
  var LImported := ApiImport(JSON);
  var LColl := autofree LImported.Collection;
  Chk.AreEqual('Shop', LColl.Name);
  Chk.AreEqual(Ord(aakBearer), Ord(LColl.Auth.Kind));
  Chk.AreEqual('{{apiToken}}', LColl.Auth.Token);
  Chk.IsTrue(LColl.Variables[1].Secret, 'a token written into the file becomes a secret');
  Chk.IsFalse(LColl.ToJson.Contains('abc-123'));
  Chk.AreEqual(3, LColl.Items.Count);
  var LFolder := LColl.Items[0];
  Chk.AreEqual(Ord(aakApiKey), Ord(LFolder.Auth.Kind));
  Chk.IsTrue(LFolder.Auth.KeyInQuery);
  var LRequests := LColl.AllRequests;
  Chk.AreEqual(7, Integer(Length(LRequests)));
  Chk.AreEqual('{{base}}/orders/7/{{line}}', LRequests[0].Url);
  Chk.AreEqual(2, Integer(Length(LRequests[0].Query)));
  Chk.IsFalse(LRequests[0].Query[1].Enabled);
  Chk.IsFalse(LRequests[0].Headers[1].Enabled);
  Chk.AreEqual(Ord(aakInherit), Ord(LRequests[0].Auth.Kind));
  Chk.AreEqual('b c', LRequests[1].Query[0].Value);
  Chk.AreEqual(Ord(aakNone), Ord(LRequests[1].Auth.Kind));
  Chk.AreEqual(Ord(abkJson), Ord(LRequests[1].Body.Kind));
  Chk.IsTrue(LRequests[2].Body.Fields[0].IsFile);
  Chk.AreEqual('/tmp/a.txt', LRequests[2].Body.Fields[0].Value);
  Chk.AreEqual(Ord(abkForm), Ord(LRequests[3].Body.Kind));
  Chk.AreEqual('{"x":1}', LRequests[4].Body.Variables);
  Chk.AreEqual('http://h/ping', LRequests[5].Url);
  Chk.AreEqual(3, Integer(Length(LImported.Warnings)), 'the scripts, the answers kept and the digest authentication');
end;

procedure TApiClientFormatTests.Import_PostmanEnvironment;
begin
  var LImported := ApiImport('{"id":"1","name":"dev","values":[{"key":"base","value":"http://h","enabled":true},' +
    '{"key":"off","value":"1","enabled":false},{"key":"pw","value":"x","type":"secret","enabled":true}],' +
    '"_postman_variable_scope":"environment"}');
  Chk.IsTrue(LImported.Collection = nil);
  Chk.AreEqual('dev', LImported.EnvironmentName);
  Chk.AreEqual(2, Integer(Length(LImported.Environment)));
  Chk.IsTrue(LImported.Environment[1].Secret);
end;

const
  OPENAPI_JSON = '''
    {"openapi":"3.0.3","info":{"title":"Pets"},"servers":[{"url":"https://{host}/v1/","variables":{"host":{"default":"h"}}}],
     "security":[{"key":[]}],
     "components":{"securitySchemes":{"key":{"type":"apiKey","in":"header","name":"X-K"}},
      "schemas":{"Pet":{"type":"object","properties":{"id":{"type":"integer","readOnly":true},"name":{"type":"string","example":"nabi"},
        "tags":{"type":"array","items":{"type":"string"}},"parent":{"$ref":"#/components/schemas/Pet"}}}}},
     "paths":{"/pets/{petId}":{"parameters":[{"name":"petId","in":"path","required":true,"schema":{"type":"integer"}}],
       "get":{"tags":["pet"],"summary":"One","security":[],"parameters":[{"name":"full","in":"query","schema":{"type":"boolean"}}]},
       "put":{"tags":["pet"],"requestBody":{"content":{"application/json":{"schema":{"$ref":"#/components/schemas/Pet"}}}}}},
      "/photo":{"post":{"requestBody":{"content":{"multipart/form-data":{"schema":{"properties":{"f":{"type":"string","format":"binary"}}}}}}}}}}
    ''';

procedure TApiClientFormatTests.Import_OpenApiJson;
begin
  var LImported := ApiImport(OPENAPI_JSON);
  var LColl := autofree LImported.Collection;
  Chk.AreEqual('Pets', LColl.Name);
  Chk.AreEqual('https://h/v1', LColl.Variables[0].Value);
  Chk.AreEqual(Ord(aakApiKey), Ord(LColl.Auth.Kind));
  Chk.AreEqual('X-K', LColl.Auth.KeyName);
  Chk.AreEqual(2, LColl.Items.Count, 'a folder for the tag, and the request without one');
  var LRequests := LColl.AllRequests;
  Chk.AreEqual('{{base}}/pets/{{petId}}', LRequests[0].Url);
  Chk.AreEqual('One', LRequests[0].Name);
  Chk.AreEqual(Ord(aakNone), Ord(LRequests[0].Auth.Kind));
  Chk.IsFalse(LRequests[0].Query[0].Enabled, 'one that is not required is off');
  Chk.AreEqual('PUT /pets/{petId}', LRequests[1].Name);
  Chk.Contains(LRequests[1].Body.Text, '"name": "nabi"');
  Chk.IsFalse(LRequests[1].Body.Text.Contains('"id"'), 'what the server alone writes is left out');
  Chk.IsTrue(LRequests[2].Body.Fields[0].IsFile);
end;

procedure TApiClientFormatTests.Import_OpenApiYaml;
begin
  var LImported := ApiImport(string.Join(#10, TArray<string>.Create(
    'openapi: 3.0.0',
    'info:',
    '  title: Yaml',
    '  version: "1"',
    'servers:',
    '  - url: http://h:81',
    'paths:',
    '  /a/{id}:',
    '    get:',
    '      summary: Read',
    '      parameters:',
    '        - name: id',
    '          in: path',
    '          required: true',
    '          example: 5',
    '        - name: q',
    '          in: query',
    '          required: true',
    '          schema:',
    '            type: string',
    '')));
  var LColl := autofree LImported.Collection;
  Chk.AreEqual('http://h:81', LColl.Variables[0].Value);
  Chk.AreEqual('5', LColl.Variables[1].Value);
  Chk.AreEqual('{{base}}/a/{{id}}', LColl.AllRequests[0].Url);
  Chk.IsTrue(LColl.AllRequests[0].Query[0].Enabled);
end;

procedure TApiClientFormatTests.Import_RejectsOthers;
begin
  for var LText in ['{"a":1}', 'hello', '{"swagger":"2.0"}', '{broken'] do
  begin
    Chk.WillRaise(
      procedure
      begin
        ApiImport(LText).Collection.Free;
      end, EApiImport);
  end;
end;

procedure TApiClientFormatTests.Pascal_KeepsSecretsOut;
begin
  var LColl := autofree TApiCollection.Create;
  LColl.Variables := [TApiKeyValue.Create('base', 'http://h'), SecretPair('api-token', 'very-secret')];
  var LItem := LColl.Root.AddRequest('r', 'POST', '{{base}}/a');
  LItem.Query := [TApiKeyValue.Create('q', 'a b'), TApiKeyValue.Create('t', '{{api-token}}')];
  LItem.Headers := [TApiKeyValue.Create('X-A', 'it''s'), TApiKeyValue.Create('Cookie', 'literal-cookie')];
  LItem.Auth.Kind := aakBearer;
  LItem.Auth.Token := '{{api-token}}';
  LItem.Body.Kind := abkJson;
  LItem.Body.Text := '{' + #10 + '  "a": 1' + #10 + '}';
  var LContext := autofree TApiContext.Create(LColl, nil, '', nil, '');
  var LSnapshot := autofree ApiSnapshot(LItem, LColl);
  var LCode := ApiToPascal(LSnapshot, LContext);
  Chk.IsFalse(LCode.Contains('very-secret'), LCode);
  Chk.IsFalse(LCode.Contains('literal-cookie'), LCode);
  Chk.Contains(LCode, 'function SendRequest(const AApiToken, ACookie: string): IHttpReply;');
  Chk.Contains(LCode, '.Header(''X-A'', ''it''''s'')');
  Chk.Contains(LCode, '.Bearer(AApiToken)');
  Chk.Contains(LCode, '''?q='' + ''a+b''');
  Chk.Contains(LCode, '#13#10');
end;

procedure TApiClientFormatTests.PrivateFile_Exposed;
begin
  var LDir := NewFolder;
  try
    var LInner := TPath.Combine(LDir, 'api');
    ForceDirectories(LInner);
    Chk.IsFalse(ApiPrivateFileExposed(LInner), 'no repository');
    ForceDirectories(TPath.Combine(LDir, '.git'));
    Chk.IsTrue(ApiPrivateFileExposed(LInner));
    TFile.WriteAllText(TPath.Combine(LDir, '.gitignore'), 'bin/' + #10 + API_ENV_PRIVATE_FILE + #10);
    Chk.IsFalse(ApiPrivateFileExposed(LInner));
  finally
    TDirectory.Delete(LDir, True);
  end;
end;

initialization
  RegisterTest(TApiClientFormatTests);

end.
