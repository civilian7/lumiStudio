/// <summary>
///   다른 도구의 파일을 lumi-api 로 — Postman 컬렉션(v2.0·v2.1)과 환경, OpenAPI 3(JSON·YAML), lumi-api 자신.
/// </summary>
/// <remarks>
///   <para>옮기지 못한 것(스크립트, 모르는 인증)은 버리지 않고 <c>Warnings</c> 에 적는다.</para>
///   <para>비밀로 표시됐거나 이름이 비밀처럼 보이는 변수는 비밀 변수가 된다 — 가져온 파일의 토큰이 공유 파일에 적히지
///   않게.</para>
/// </remarks>
unit Net.ApiClient.Import;

interface

uses
  System.SysUtils,
  Net.ApiClient.Model;

type
  /// <summary>가져온 것.</summary>
  TApiImported = record
    /// <summary>컬렉션. 환경 파일이었으면 nil. 부르는 쪽이 해제한다.</summary>
    Collection: TApiCollection;
    /// <summary>환경 파일이었을 때의 이름과 변수.</summary>
    EnvironmentName: string;
    Environment: TApiKeyValues;
    Warnings: TArray<string>;
  end;

  /// <summary>아는 형식이 아님.</summary>
  EApiImport = class(Exception);

/// <summary>글의 형식을 알아보고 읽는다.</summary>
/// <param name="AName">파일에 이름이 없을 때 쓸 이름.</param>
function ApiImport(const AText: string; const AName: string = ''): TApiImported;

function ApiImportFile(const AFileName: string): TApiImported;

implementation

uses
  System.Lang,
  System.Classes,
  System.IOUtils,
  System.Yaml,
  System.Json,
  System.NetEncoding,
  System.Generics.Collections,
  Net.ApiClient.Env;

resourcestring
  SApiImportUnknown = 'Postman 컬렉션, Postman 환경, OpenAPI 3 파일이 아닙니다.';
  SApiImportSwagger2 = 'OpenAPI 2(Swagger) 파일은 읽지 않습니다. OpenAPI 3 으로 바꿔 주십시오.';
  SApiImportPostman1 = 'Postman 컬렉션 v1 은 읽지 않습니다. v2.1 로 내보내 주십시오.';
  SApiImportScripts = '스크립트 %d개를 뺐습니다.';
  SApiImportAuth = '«%s»: 인증 «%s» 을 옮기지 못했습니다.';
  SApiImportExamples = '저장된 응답 %d개를 뺐습니다.';

var
  GResStrings: array[0..5] of TResStringItem;

type
  TWarnings = TList<string>;

{ these never make what is not there, as O[] and A[] do }
function Child(const AObject: TJsonObject; const AName: string): TJsonObject;
begin
  Result := if (AObject <> nil) and (AObject.Types[AName] = jdtObject) then AObject.Values[AName].ObjectValue else nil;
end;

function Items(const AObject: TJsonObject; const AName: string): TJsonArray;
begin
  Result := if (AObject <> nil) and (AObject.Types[AName] = jdtArray) then AObject.Values[AName].ArrayValue else nil;
end;

function ObjectAt(const AArray: TJsonArray; AIndex: Integer): TJsonObject;
begin
  Result := if AArray.Types[AIndex] = jdtObject then AArray.Values[AIndex].ObjectValue else nil;
end;

function Text(const AObject: TJsonObject; const AName: string): string;
begin
  Result := '';
  if AObject = nil then
  begin
    Exit;
  end;

  case AObject.Types[AName] of
    jdtNone:
      Result := '';
    jdtObject, jdtArray:
    begin
      var LValue := AObject.Values[AName];
      var LNode: TJsonBaseObject := nil;
      if LValue.Typ = jdtArray then
      begin
        LNode := LValue.ArrayValue;
      end
      else
      begin
        LNode := LValue.ObjectValue;
      end;

      Result := if LNode = nil then '' else LNode.ToJSON(True);
    end;
  else
    Result := AObject.S[AName];
  end;
end;

function CountOf(const AArray: TJsonArray): Integer;
begin
  Result := if AArray = nil then 0 else AArray.Count;
end;

{$REGION 'Postman'}
{ objects of key, value and disabled; a path variable of an old file has "id" for its key }
function PostmanPairs(const AArray: TJsonArray): TApiKeyValues;
begin
  Result := nil;
  for var I := 0 to CountOf(AArray) - 1 do
  begin
    var LObj := ObjectAt(AArray, I);
    if LObj = nil then
    begin
      Continue;
    end;

    var LName := Text(LObj, 'key');
    if LName = '' then
    begin
      LName := Text(LObj, 'id');
    end;

    var LEnabled := not LObj.B['disabled'] and (not LObj.Contains('enabled') or LObj.B['enabled']);
    var LPair := TApiKeyValue.Create(LName, Text(LObj, 'value'), LEnabled);
    if SameText(Text(LObj, 'type'), 'file') then
    begin
      LPair.IsFile := True;
      { one path, or a list of them }
      var LFiles := Items(LObj, 'src');
      LPair.Value := if CountOf(LFiles) > 0 then LFiles.S[0] else Text(LObj, 'src');
    end;

    Result := Result + [LPair];
  end;
end;

function PostmanVariables(const AArray: TJsonArray): TApiKeyValues;
begin
  Result := PostmanPairs(AArray);
  for var I := 0 to High(Result) do
  begin
    Result[I].Secret := (ObjectAt(AArray, I) <> nil) and SameText(Text(ObjectAt(AArray, I), 'type'), 'secret') or
      ApiLooksSecret(Result[I].Name) and ApiIsLiteral(Result[I].Value);
  end;
end;

{ v2.1 keeps an authentication's values as pairs of key and value, v2.0 as an object }
function AuthValue(const AAuth: TJsonObject; const AKind, AName: string): string;
begin
  var LPairs := Items(AAuth, AKind);
  if LPairs = nil then
  begin
    Exit(Text(Child(AAuth, AKind), AName));
  end;

  Result := '';
  for var I := 0 to LPairs.Count - 1 do
  begin
    if (ObjectAt(LPairs, I) <> nil) and SameText(Text(ObjectAt(LPairs, I), 'key'), AName) then
    begin
      Exit(Text(ObjectAt(LPairs, I), 'value'));
    end;
  end;
end;

function PostmanAuth(const AOwner: TJsonObject; const AName: string; const AWarnings: TWarnings): TApiAuth;
begin
  Result := Default(TApiAuth);
  var LAuth := Child(AOwner, 'auth');
  if LAuth = nil then
  begin
    Exit;
  end;

  var LKind := LowerCase(Text(LAuth, 'type'));
  if LKind = 'noauth' then
  begin
    Result.Kind := aakNone;
  end
  else if LKind = 'bearer' then
  begin
    Result.Kind := aakBearer;
    Result.Token := AuthValue(LAuth, LKind, 'token');
  end
  else if LKind = 'basic' then
  begin
    Result.Kind := aakBasic;
    Result.Username := AuthValue(LAuth, LKind, 'username');
    Result.Password := AuthValue(LAuth, LKind, 'password');
  end
  else if LKind = 'apikey' then
  begin
    Result.Kind := aakApiKey;
    Result.KeyName := AuthValue(LAuth, LKind, 'key');
    Result.Token := AuthValue(LAuth, LKind, 'value');
    Result.KeyInQuery := SameText(AuthValue(LAuth, LKind, 'in'), 'query');
  end
  else if LKind = 'oauth2' then
  begin
    var LGrant := LowerCase(AuthValue(LAuth, LKind, 'grant_type'));
    Result.TokenUrl := AuthValue(LAuth, LKind, 'accessTokenUrl');
    Result.ClientId := AuthValue(LAuth, LKind, 'clientId');
    Result.ClientSecret := AuthValue(LAuth, LKind, 'clientSecret');
    Result.Scope := AuthValue(LAuth, LKind, 'scope');
    if LGrant = 'client_credentials' then
    begin
      Result.Kind := aakOAuth2Client;
    end
    else if LGrant = 'password_credentials' then
    begin
      Result.Kind := aakOAuth2Password;
      Result.Username := AuthValue(LAuth, LKind, 'username');
      Result.Password := AuthValue(LAuth, LKind, 'password');
    end
    else
    begin
      { a grant that needs a browser: the token it had got }
      Result := Default(TApiAuth);
      Result.Kind := aakBearer;
      Result.Token := AuthValue(LAuth, LKind, 'accessToken');
      AWarnings.Add(Format(SRes(@SApiImportAuth), [AName, LKind + (if LGrant = '' then '' else ' ' + LGrant)]));
    end;
  end
  else if LKind <> '' then
  begin
    AWarnings.Add(Format(SRes(@SApiImportAuth), [AName, LKind]));
  end;
end;

procedure SplitUrl(const AItem: TApiItem; const AUrl: string);
begin
  var LQuestion := Pos('?', AUrl);
  AItem.Url := if LQuestion = 0 then AUrl else Copy(AUrl, 1, LQuestion - 1);
  if (LQuestion = 0) or (Length(AItem.Query) > 0) then
  begin
    Exit;
  end;

  for var LPart in Copy(AUrl, LQuestion + 1, MaxInt).Split(['&']) do
  begin
    if LPart <> '' then
    begin
      var LEqual := Pos('=', LPart);
      var LName := if LEqual = 0 then LPart else Copy(LPart, 1, LEqual - 1);
      var LValue := if LEqual = 0 then '' else Copy(LPart, LEqual + 1, MaxInt);
      AItem.Query := AItem.Query + [TApiKeyValue.Create(TNetEncoding.URL.Decode(LName), TNetEncoding.URL.Decode(LValue))];
    end;
  end;
end;

{ ":id" in an address, whose value the file keeps beside it, is that value, or a variable of that name }
function WithPathVariables(const AUrl: string; const AVariables: TApiKeyValues): string;
begin
  var LParts := AUrl.Split(['/']);
  for var I := 0 to High(LParts) do
  begin
    for var LVariable in AVariables do
    begin
      if (LVariable.Name <> '') and (LParts[I] = ':' + LVariable.Name) then
      begin
        LParts[I] := if LVariable.Value <> '' then LVariable.Value else '{{' + LVariable.Name + '}}';
      end;
    end;
  end;

  Result := string.Join('/', LParts);
end;

function ContentTypeOf(const ALanguage: string): string;
begin
  if SameText(ALanguage, 'xml') then
  begin
    Exit('application/xml');
  end;

  if SameText(ALanguage, 'html') then
  begin
    Exit('text/html');
  end;

  if SameText(ALanguage, 'javascript') then
  begin
    Exit('application/javascript');
  end;

  Result := 'text/plain';
end;

procedure ReadPostmanBody(const ABody: TJsonObject; const AItem: TApiItem);
begin
  if (ABody = nil) or ABody.B['disabled'] then
  begin
    Exit;
  end;

  var LMode := LowerCase(Text(ABody, 'mode'));
  if LMode = 'raw' then
  begin
    AItem.Body.Text := Text(ABody, 'raw');
    var LLanguage := Text(Child(Child(ABody, 'options'), 'raw'), 'language');
    var LIsJson := SameText(LLanguage, 'json');
    if LLanguage = '' then
    begin
      LIsJson := Trim(AItem.Body.Text).StartsWith('{') or Trim(AItem.Body.Text).StartsWith('[');
    end;

    if LIsJson then
    begin
      AItem.Body.Kind := abkJson;
    end
    else
    begin
      if AItem.Body.Text <> '' then
      begin
        AItem.Body.Kind := abkRaw;
        AItem.Body.ContentType := ContentTypeOf(LLanguage);
      end;
    end;
  end;

  if LMode = 'urlencoded' then
  begin
    AItem.Body.Kind := abkForm;
    AItem.Body.Fields := PostmanPairs(Items(ABody, 'urlencoded'));
  end;

  if LMode = 'formdata' then
  begin
    AItem.Body.Kind := abkMultipart;
    AItem.Body.Fields := PostmanPairs(Items(ABody, 'formdata'));
  end;

  if LMode = 'file' then
  begin
    AItem.Body.Kind := abkBinary;
    AItem.Body.FileName := Text(Child(ABody, 'file'), 'src');
  end;

  if LMode = 'graphql' then
  begin
    AItem.Body.Kind := abkGraphQL;
    AItem.Body.Text := Text(Child(ABody, 'graphql'), 'query');
    AItem.Body.Variables := Text(Child(ABody, 'graphql'), 'variables');
  end;
end;

procedure ReadPostmanItems(const AArray: TJsonArray; const AParent: TApiItem; const AWarnings: TWarnings;
  var AScripts, AExamples: Integer);
begin
  for var I := 0 to CountOf(AArray) - 1 do
  begin
    var LObj := ObjectAt(AArray, I);
    if LObj = nil then
    begin
      Continue;
    end;

    var LName := Text(LObj, 'name');
    Inc(AScripts, CountOf(Items(LObj, 'event')));
    Inc(AExamples, CountOf(Items(LObj, 'response')));
    if Items(LObj, 'item') <> nil then
    begin
      var LFolder := AParent.AddFolder(LName);
      LFolder.Auth := PostmanAuth(LObj, LName, AWarnings);
      ReadPostmanItems(Items(LObj, 'item'), LFolder, AWarnings, AScripts, AExamples);
      Continue;
    end;

    { a request can be only its address }
    var LRequest := Child(LObj, 'request');
    var LMethod := Text(LRequest, 'method');
    var LItem := AParent.AddRequest(LName, if LMethod = '' then 'GET' else LMethod, '');
    if LRequest = nil then
    begin
      SplitUrl(LItem, Text(LObj, 'request'));
      Continue;
    end;

    var LUrl := Child(LRequest, 'url');
    if LUrl = nil then
    begin
      SplitUrl(LItem, Text(LRequest, 'url'));
    end
    else
    begin
      LItem.Query := PostmanPairs(Items(LUrl, 'query'));
      SplitUrl(LItem, Text(LUrl, 'raw'));
      LItem.Url := WithPathVariables(LItem.Url, PostmanPairs(Items(LUrl, 'variable')));
    end;

    LItem.Headers := PostmanPairs(Items(LRequest, 'header'));
    if (Length(LItem.Headers) = 0) and (LRequest.Types['header'] = jdtString) then
    begin
      LItem.Headers := ApiPairsFromText(Text(LRequest, 'header'), ': ');
    end;

    LItem.Auth := PostmanAuth(LRequest, LName, AWarnings);
    ReadPostmanBody(Child(LRequest, 'body'), LItem);
  end;
end;

function ReadPostman(const ARoot: TJsonObject; const AName: string; const AWarnings: TWarnings): TApiCollection;
begin
  Result := TApiCollection.Create;
  try
    Result.Name := Text(Child(ARoot, 'info'), 'name');
    if Result.Name = '' then
    begin
      Result.Name := AName;
    end;

    Result.Variables := PostmanVariables(Items(ARoot, 'variable'));
    Result.Auth := PostmanAuth(ARoot, Result.Name, AWarnings);
    var LScripts := CountOf(Items(ARoot, 'event'));
    var LExamples := 0;
    ReadPostmanItems(Items(ARoot, 'item'), Result.Root, AWarnings, LScripts, LExamples);
    if LScripts > 0 then
    begin
      AWarnings.Add(Format(SRes(@SApiImportScripts), [LScripts]));
    end;

    if LExamples > 0 then
    begin
      AWarnings.Add(Format(SRes(@SApiImportExamples), [LExamples]));
    end;
  except
    Result.Free;
    raise;
  end;
end;
{$ENDREGION}

{$REGION 'OpenAPI'}
{ "#/components/schemas/Order" followed, at most a few steps: a document can name itself }
function Resolve(const ARoot: TJsonObject; AObject: TJsonObject): TJsonObject;
const
  MAX_STEPS = 8;
begin
  Result := AObject;
  for var I := 1 to MAX_STEPS do
  begin
    if (Result = nil) or not Result.Contains('$ref') then
    begin
      Exit;
    end;

    var LRef := Text(Result, '$ref');
    Result := nil;
    if LRef.StartsWith('#/') then
    begin
      Result := ARoot;
      for var LStep in Copy(LRef, 3, MaxInt).Split(['/']) do
      begin
        Result := Child(Result, LStep.Replace('~1', '/').Replace('~0', '~'));
      end;
    end;
  end;

  Result := nil;
end;

{ a value of the schema as JSON text }
function ExampleOf(const ARoot: TJsonObject; ASchema: TJsonObject; ADepth: Integer): string;
const
  MAX_DEPTH = 5;

  function Quoted(const AText: string): string;
  begin
    var LArray := autofree TJsonArray.Create;
    LArray.Add(AText);
    var LText := LArray.ToJSON(True);
    Result := Copy(LText, 2, Length(LText) - 2);
  end;

  { a value of the document as it is written: a text in quotes, the rest bare }
  function ValueText(const AObject: TJsonObject; const AName: string): string;
  begin
    Result := if AObject.Types[AName] = jdtString then Quoted(AObject.S[AName]) else Text(AObject, AName);
  end;

begin
  ASchema := Resolve(ARoot, ASchema);
  if (ASchema = nil) or (ADepth > MAX_DEPTH) then
  begin
    Exit('null');
  end;

  for var LName in ['example', 'default', 'const'] do
  begin
    if ASchema.Contains(LName) and (Text(ASchema, LName) <> '') then
    begin
      Exit(ValueText(ASchema, LName));
    end;
  end;

  if CountOf(Items(ASchema, 'examples')) > 0 then
  begin
    var LFirst := Items(ASchema, 'examples');
    Exit(if LFirst.Types[0] = jdtString then Quoted(LFirst.S[0]) else LFirst.S[0]);
  end;

  if CountOf(Items(ASchema, 'enum')) > 0 then
  begin
    var LFirst := Items(ASchema, 'enum');
    Exit(if LFirst.Types[0] = jdtString then Quoted(LFirst.S[0]) else LFirst.S[0]);
  end;

  { the parts of an "allOf" are one object }
  var LFields := autofree TStringList.Create;
  var LParts: TArray<TJsonObject> := [ASchema];
  for var I := 0 to CountOf(Items(ASchema, 'allOf')) - 1 do
  begin
    LParts := LParts + [Resolve(ARoot, ObjectAt(Items(ASchema, 'allOf'), I))];
  end;

  for var LPart in LParts do
  begin
    var LProperties := Child(LPart, 'properties');
    if LProperties = nil then
    begin
      Continue;
    end;

    for var I := 0 to LProperties.Count - 1 do
    begin
      var LName := LProperties.Names[I];
      var LProperty := Resolve(ARoot, Child(LProperties, LName));
      { what only the server writes is not sent }
      if (LProperty <> nil) and not LProperty.B['readOnly'] then
      begin
        LFields.Add(Quoted(LName) + ':' + ExampleOf(ARoot, LProperty, ADepth + 1));
      end;
    end;
  end;

  if LFields.Count > 0 then
  begin
    Exit('{' + string.Join(',', LFields.ToStringArray) + '}');
  end;

  for var LName in ['oneOf', 'anyOf'] do
  begin
    if CountOf(Items(ASchema, LName)) > 0 then
    begin
      Exit(ExampleOf(ARoot, ObjectAt(Items(ASchema, LName), 0), ADepth + 1));
    end;
  end;

  { OpenAPI 3.1 writes the type as a list: ["string", "null"] }
  var LKinds := Items(ASchema, 'type');
  var LKind := if CountOf(LKinds) > 0 then LKinds.S[0] else Text(ASchema, 'type');
  if LKind = 'array' then
  begin
    Exit('[' + ExampleOf(ARoot, Child(ASchema, 'items'), ADepth + 1) + ']');
  end;

  if (LKind = 'integer') or (LKind = 'number') then
  begin
    Exit('0');
  end;

  if LKind = 'boolean' then
  begin
    Exit('false');
  end;

  if LKind = 'string' then
  begin
    var LFormat := Text(ASchema, 'format');
    Exit(if LFormat = 'date-time' then '"{{$isoTimestamp}}"' else if LFormat = 'uuid' then '"{{$guid}}"' else '""');
  end;

  Result := '{}';
end;

{ the example written for the whole body, or one made of its schema }
function BodyExample(const ARoot, AMedia: TJsonObject): string;
begin
  if AMedia.Contains('example') then
  begin
    Exit(Text(AMedia, 'example'));
  end;

  var LExamples := Child(AMedia, 'examples');
  if (LExamples <> nil) and (LExamples.Count > 0) then
  begin
    var LFirst := Resolve(ARoot, Child(LExamples, LExamples.Names[0]));
    if (LFirst <> nil) and LFirst.Contains('value') then
    begin
      Exit(Text(LFirst, 'value'));
    end;
  end;

  Result := ExampleOf(ARoot, Child(AMedia, 'schema'), 0);
end;

function Indented(const AJson: string): string;
begin
  Result := AJson;
  try
    var LValue := TJsonBaseObject.Parse(AJson);
    try
      Result := TrimRight(LValue.ToJSON(ApiJsonConfig, False));
    finally
      LValue.Free;
    end;
  except
    on E: EJsonException do
    begin
      Result := AJson;
    end;
  end;
end;

procedure ReadOpenApiBody(const ARoot, AOperation: TJsonObject; const AItem: TApiItem);
begin
  var LContent := Child(Resolve(ARoot, Child(AOperation, 'requestBody')), 'content');
  if (LContent = nil) or (LContent.Count = 0) then
  begin
    Exit;
  end;

  { JSON if the operation takes it, else the first kind }
  var LType := LContent.Names[0];
  for var I := LContent.Count - 1 downto 0 do
  begin
    if LowerCase(LContent.Names[I]).Contains('json') then
    begin
      LType := LContent.Names[I];
    end;
  end;

  var LMedia := Child(LContent, LType);
  if LMedia = nil then
  begin
    Exit;
  end;

  if LowerCase(LType).Contains('json') then
  begin
    AItem.Body.Kind := abkJson;
    AItem.Body.Text := Indented(BodyExample(ARoot, LMedia));
    if not SameText(LType, 'application/json') then
    begin
      AItem.Headers := AItem.Headers + [TApiKeyValue.Create('Content-Type', LType)];
    end;

    Exit;
  end;

  if SameText(LType, 'multipart/form-data') or SameText(LType, 'application/x-www-form-urlencoded') then
  begin
    AItem.Body.Kind := if SameText(LType, 'multipart/form-data') then abkMultipart else abkForm;
    var LProperties := Child(Resolve(ARoot, Child(LMedia, 'schema')), 'properties');
    if LProperties <> nil then
    begin
      for var I := 0 to LProperties.Count - 1 do
      begin
        var LProperty := Resolve(ARoot, Child(LProperties, LProperties.Names[I]));
        var LField := TApiKeyValue.Create(LProperties.Names[I], '');
        LField.IsFile := (AItem.Body.Kind = abkMultipart) and (Text(LProperty, 'format') = 'binary');
        if not LField.IsFile then
        begin
          LField.Value := ExampleOf(ARoot, LProperty, 0).Trim(['"']);
        end;

        AItem.Body.Fields := AItem.Body.Fields + [LField];
      end;
    end;

    Exit;
  end;

  if SameText(LType, 'application/octet-stream') then
  begin
    AItem.Body.Kind := abkBinary;
    AItem.Body.ContentType := LType;
    Exit;
  end;

  AItem.Body.Kind := abkRaw;
  AItem.Body.ContentType := LType;
  if LMedia.Contains('example') then
  begin
    AItem.Body.Text := Text(LMedia, 'example');
  end;
end;

procedure AddVariable(const ACollection: TApiCollection; const AName, AValue: string; ASecret: Boolean = False);
begin
  for var LVariable in ACollection.Variables do
  begin
    if SameText(LVariable.Name, AName) then
    begin
      Exit;
    end;
  end;

  var LPair := TApiKeyValue.Create(AName, AValue);
  LPair.Secret := ASecret;
  ACollection.Variables := ACollection.Variables + [LPair];
end;

{ the authentication a "security" list asks for; its values are variables of the collection }
function OpenApiAuth(const ARoot, AOwner: TJsonObject; const ACollection: TApiCollection; const AName: string;
  const AWarnings: TWarnings): TApiAuth;
begin
  Result := Default(TApiAuth);
  var LNeeds := Items(AOwner, 'security');
  if LNeeds = nil then
  begin
    Exit;
  end;

  if (LNeeds.Count = 0) or (ObjectAt(LNeeds, 0) = nil) or (ObjectAt(LNeeds, 0).Count = 0) then
  begin
    Result.Kind := aakNone;
    Exit;
  end;

  var LScheme := Resolve(ARoot, Child(Child(Child(ARoot, 'components'), 'securitySchemes'), ObjectAt(LNeeds, 0).Names[0]));
  var LKind := LowerCase(Text(LScheme, 'type'));
  if (LKind = 'http') and SameText(Text(LScheme, 'scheme'), 'basic') then
  begin
    Result.Kind := aakBasic;
    Result.Username := '{{username}}';
    Result.Password := '{{password}}';
    AddVariable(ACollection, 'username', '');
    AddVariable(ACollection, 'password', '', True);
    Exit;
  end;

  if (LKind = 'apikey') and not SameText(Text(LScheme, 'in'), 'cookie') then
  begin
    Result.Kind := aakApiKey;
    Result.KeyName := Text(LScheme, 'name');
    Result.KeyInQuery := SameText(Text(LScheme, 'in'), 'query');
    Result.Token := '{{apiKey}}';
    AddVariable(ACollection, 'apiKey', '', True);
    Exit;
  end;

  var LFlow := Child(Child(LScheme, 'flows'), 'clientCredentials');
  var LIsPassword := LFlow = nil;
  if LIsPassword then
  begin
    LFlow := Child(Child(LScheme, 'flows'), 'password');
  end;

  if (LKind = 'oauth2') and (LFlow <> nil) then
  begin
    Result.Kind := if LIsPassword then aakOAuth2Password else aakOAuth2Client;
    Result.TokenUrl := Text(LFlow, 'tokenUrl');
    if Result.TokenUrl.StartsWith('/') then
    begin
      Result.TokenUrl := '{{base}}' + Result.TokenUrl;
    end;

    Result.ClientId := '{{clientId}}';
    Result.ClientSecret := '{{clientSecret}}';
    AddVariable(ACollection, 'clientId', '');
    AddVariable(ACollection, 'clientSecret', '', True);
    if LIsPassword then
    begin
      Result.Username := '{{username}}';
      Result.Password := '{{password}}';
      AddVariable(ACollection, 'username', '');
      AddVariable(ACollection, 'password', '', True);
    end;

    Exit;
  end;

  if (LKind = 'http') or (LKind = 'oauth2') or (LKind = 'openidconnect') then
  begin
    Result.Kind := aakBearer;
    Result.Token := '{{token}}';
    AddVariable(ACollection, 'token', '', True);
    Exit;
  end;

  AWarnings.Add(Format(SRes(@SApiImportAuth), [AName, LKind]));
end;

function ReadOpenApi(const ARoot: TJsonObject; const AName: string; const AWarnings: TWarnings): TApiCollection;
const
  METHODS: array[0..6] of string = ('get', 'post', 'put', 'patch', 'delete', 'head', 'options');
begin
  Result := TApiCollection.Create;
  try
    Result.Name := Text(Child(ARoot, 'info'), 'title');
    if Result.Name = '' then
    begin
      Result.Name := AName;
    end;

    var LServer: TJsonObject := if CountOf(Items(ARoot, 'servers')) > 0 then ObjectAt(Items(ARoot, 'servers'), 0) else nil;
    var LBase := Text(LServer, 'url');
    var LServerVariables := Child(LServer, 'variables');
    if LServerVariables <> nil then
    begin
      for var I := 0 to LServerVariables.Count - 1 do
      begin
        LBase := LBase.Replace('{' + LServerVariables.Names[I] + '}',
          Text(Child(LServerVariables, LServerVariables.Names[I]), 'default'));
      end;
    end;

    { a server given by its path alone is on the host the document came from, which nobody knows here }
    if not LBase.Contains('://') then
    begin
      LBase := 'http://localhost' + LBase;
    end;

    AddVariable(Result, 'base', LBase.TrimRight(['/']));
    Result.Auth := OpenApiAuth(ARoot, ARoot, Result, Result.Name, AWarnings);

    var LPaths := Child(ARoot, 'paths');
    if LPaths = nil then
    begin
      Exit;
    end;

    for var I := 0 to LPaths.Count - 1 do
    begin
      var LPathName := LPaths.Names[I];
      var LPath := Resolve(ARoot, Child(LPaths, LPathName));
      for var LMethod in METHODS do
      begin
        var LOperation := Child(LPath, LMethod);
        if LOperation = nil then
        begin
          Continue;
        end;

        { a folder for each tag }
        var LParent := Result.Root;
        var LTags := Items(LOperation, 'tags');
        if CountOf(LTags) > 0 then
        begin
          LParent := nil;
          for var LFolder in Result.Items do
          begin
            if LFolder.IsFolder and (LFolder.Name = LTags.S[0]) then
            begin
              LParent := LFolder;
            end;
          end;

          if LParent = nil then
          begin
            LParent := Result.Root.AddFolder(LTags.S[0]);
          end;
        end;

        var LTitle := Text(LOperation, 'summary');
        if LTitle = '' then
        begin
          LTitle := UpperCase(LMethod) + ' ' + LPathName;
        end;

        var LItem := LParent.AddRequest(LTitle, UpperCase(LMethod), '{{base}}' + LPathName);
        for var LOwner in [LPath, LOperation] do
        begin
          for var K := 0 to CountOf(Items(LOwner, 'parameters')) - 1 do
          begin
            var LParameter := Resolve(ARoot, ObjectAt(Items(LOwner, 'parameters'), K));
            if LParameter = nil then
            begin
              Continue;
            end;

            var LName := Text(LParameter, 'name');
            var LValue := Text(LParameter, 'example');
            if LValue = '' then
            begin
              LValue := ExampleOf(ARoot, Child(LParameter, 'schema'), 0).Trim(['"']);
              if (LValue = 'null') or (LValue = '{}') then
              begin
                LValue := '';
              end;
            end;

            var LPlace := Text(LParameter, 'in');
            if LPlace = 'path' then
            begin
              LItem.Url := LItem.Url.Replace('{' + LName + '}', '{{' + LName + '}}');
              AddVariable(Result, LName, LValue);
            end;

            var LPair := TApiKeyValue.Create(LName, LValue, LParameter.B['required']);
            if LPlace = 'query' then
            begin
              LItem.Query := LItem.Query + [LPair];
            end;

            if LPlace = 'header' then
            begin
              LItem.Headers := LItem.Headers + [LPair];
            end;
          end;
        end;

        LItem.Auth := OpenApiAuth(ARoot, LOperation, Result, LTitle, AWarnings);
        ReadOpenApiBody(ARoot, LOperation, LItem);
      end;
    end;
  except
    Result.Free;
    raise;
  end;
end;

procedure WriteYaml(const AObject: TJsonObject; const ANode: TYamlNode); forward;

procedure WriteYamlItems(const AArray: TJsonArray; const ANode: TYamlNode);
begin
  for var I := 0 to ANode.Count - 1 do
  begin
    var LChild := ANode.Items[I];
    case LChild.Kind of
      yknMap:
        WriteYaml(AArray.AddObject, LChild);
      yknSeq:
        WriteYamlItems(AArray.AddArray, LChild);
      yknNull:
        AArray.Add('');
    else
      AArray.Add(LChild.Scalar);
    end;
  end;
end;

{ a document in YAML as the same document in JSON }
procedure WriteYaml(const AObject: TJsonObject; const ANode: TYamlNode);
begin
  for var LKey in ANode.Keys do
  begin
    var LChild := ANode.Map[LKey];
    case LChild.Kind of
      yknMap:
        WriteYaml(AObject.O[LKey], LChild);
      yknSeq:
        WriteYamlItems(AObject.A[LKey], LChild);
      yknNull:
        AObject.S[LKey] := '';
    else
      var LNumber: Int64;
      var LReal: Double;
      if LChild.ScalarStyle <> yssPlain then
      begin
        AObject.S[LKey] := LChild.Scalar;
      end
      else if SameText(LChild.Scalar, 'true') or SameText(LChild.Scalar, 'false') then
      begin
        AObject.B[LKey] := SameText(LChild.Scalar, 'true');
      end
      else if TryStrToInt64(LChild.Scalar, LNumber) and (IntToStr(LNumber) = LChild.Scalar) then
      begin
        AObject.L[LKey] := LNumber;
      end
      { "3.0" of the version is a text to its reader, and a number like it reads the same as one }
      else if TryStrToFloat(LChild.Scalar, LReal, TFormatSettings.Invariant) and (LKey <> 'openapi') and
        (LKey <> 'version') then
      begin
        AObject.F[LKey] := LReal;
      end
      else
      begin
        AObject.S[LKey] := LChild.Scalar;
      end;
    end;
  end;
end;
{$ENDREGION}

function ApiImport(const AText: string; const AName: string): TApiImported;
begin
  Result := Default(TApiImported);
  var LRoot := autofree TJsonObject.Create;
  var LText := Trim(AText);
  try
    if LText.StartsWith('{') then
    begin
      LRoot.FromJSON(LText);
    end
    else
    begin
      var LDocument := autofree TYamlDoc.Create;
      LDocument.LoadFromString(AText);
      if (LDocument.Root <> nil) and (LDocument.Root.Kind = yknMap) then
      begin
        WriteYaml(LRoot, LDocument.Root);
      end;
    end;
  except
    on E: Exception do
    begin
      raise EApiImport.Create(SRes(@SApiImportUnknown) + ' ' + E.Message);
    end;
  end;

  var LWarnings := autofree TWarnings.Create;
  if Text(LRoot, 'format').StartsWith('lumi-api/') then
  begin
    Result.Collection := TApiCollection.FromJson(AText);
  end
  else if Text(LRoot, 'openapi').StartsWith('3') then
  begin
    Result.Collection := ReadOpenApi(LRoot, AName, LWarnings);
  end
  else if LRoot.Contains('swagger') then
  begin
    raise EApiImport.Create(SRes(@SApiImportSwagger2));
  end
  else if (Child(LRoot, 'info') <> nil) and (Items(LRoot, 'item') <> nil) then
  begin
    Result.Collection := ReadPostman(LRoot, AName, LWarnings);
  end
  else if Items(LRoot, 'values') <> nil then
  begin
    Result.EnvironmentName := Text(LRoot, 'name');
    if Result.EnvironmentName = '' then
    begin
      Result.EnvironmentName := AName;
    end;

    for var LPair in PostmanVariables(Items(LRoot, 'values')) do
    begin
      { an environment here has no switched-off variables }
      if LPair.Enabled then
      begin
        Result.Environment := Result.Environment + [LPair];
      end;
    end;
  end
  else if (Items(LRoot, 'requests') <> nil) and LRoot.Contains('order') then
  begin
    raise EApiImport.Create(SRes(@SApiImportPostman1));
  end
  else
  begin
    raise EApiImport.Create(SRes(@SApiImportUnknown));
  end;

  Result.Warnings := LWarnings.ToArray;
end;

function ApiImportFile(const AFileName: string): TApiImported;
begin
  Result := ApiImport(TFile.ReadAllText(AFileName, TEncoding.UTF8), TPath.GetFileNameWithoutExtension(AFileName));
end;

initialization
  GResStrings[0].Res := @SApiImportUnknown; GResStrings[0].Name := 'SApiImportUnknown';
  GResStrings[1].Res := @SApiImportSwagger2; GResStrings[1].Name := 'SApiImportSwagger2';
  GResStrings[2].Res := @SApiImportPostman1; GResStrings[2].Name := 'SApiImportPostman1';
  GResStrings[3].Res := @SApiImportScripts; GResStrings[3].Name := 'SApiImportScripts';
  GResStrings[4].Res := @SApiImportAuth; GResStrings[4].Name := 'SApiImportAuth';
  GResStrings[5].Res := @SApiImportExamples; GResStrings[5].Name := 'SApiImportExamples';
  RegisterLangStrings('Net.ApiClient.Import', GResStrings);

finalization
  UnregisterLangStrings(GResStrings);

end.
