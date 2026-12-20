/// <summary>
///   REST API 테스트 클라이언트(lumi-api)의 컬렉션 모델 — 폴더·요청 트리와 JSON 파일(<c>*.lumiapi</c>) 읽기/쓰기.
/// </summary>
/// <remarks>
///   <para>파일 형식은 <c>docs/design/api-client.md</c> §4. 최상위 <c>format</c> 은 <c>lumi-api/1</c>.</para>
///   <para>주의: 저장은 키 순서를 고정하고 빈 값은 쓰지 않는다 — 저장할 때마다 순서가 바뀌면 git diff·리뷰가 안 된다.
///   읽고 바로 쓰면 같은 바이트가 나와야 한다(시험이 확인).</para>
/// </remarks>
unit Net.ApiClient.Model;

interface

uses
  System.SysUtils,
  System.Generics.Collections,
  System.Json;

const
  /// <summary>파일 형식 표지.</summary>
  API_FORMAT = 'lumi-api/1';
  /// <summary>컬렉션 파일 확장자.</summary>
  API_EXT = '.lumiapi';

type
  /// <summary>이름·값 한 쌍(쿼리·헤더·폼 필드·변수). <c>Enabled</c> 가 False 면 보내지 않는다.</summary>
  TApiKeyValue = record
    Name: string;
    Value: string;
    Enabled: Boolean;
    class function Create(const AName, AValue: string; AEnabled: Boolean = True): TApiKeyValue; static;
  end;

  TApiKeyValues = TArray<TApiKeyValue>;

  /// <summary>본문 종류.</summary>
  TApiBodyKind = (
    /// <summary>본문 없음.</summary>
    abkNone,
    /// <summary>JSON 텍스트 — <c>Content-Type: application/json</c>.</summary>
    abkJson,
    /// <summary>폼 필드 — <c>application/x-www-form-urlencoded</c>.</summary>
    abkForm,
    /// <summary>원문 — <c>ContentType</c> 을 그대로.</summary>
    abkRaw
  );

  /// <summary>요청 본문.</summary>
  TApiBody = record
    Kind: TApiBodyKind;
    Text: string;
    Fields: TApiKeyValues;
    ContentType: string;
  end;

  /// <summary>인증 종류.</summary>
  TApiAuthKind = (
    /// <summary>위(폴더·컬렉션)의 것을 쓴다.</summary>
    aakInherit,
    /// <summary>인증 없음 — 위의 것도 쓰지 않는다.</summary>
    aakNone,
    /// <summary><c>Authorization: Bearer 토큰</c>.</summary>
    aakBearer,
    /// <summary><c>Authorization: Basic</c>.</summary>
    aakBasic,
    /// <summary>OAuth2 password grant 로 토큰을 받아 Bearer 로 붙인다(만료 전 갱신).</summary>
    aakOAuth2Password,
    /// <summary>OAuth2 client_credentials grant.</summary>
    aakOAuth2Client
  );

  /// <summary>인증 설정. 값에는 <c>{{변수}}</c> 를 쓸 수 있다.</summary>
  TApiAuth = record
    Kind: TApiAuthKind;
    Token: string;
    Username: string;
    Password: string;
    TokenUrl: string;
    ClientId: string;
    ClientSecret: string;
    Scope: string;
  end;

  /// <summary>응답 검사(명령줄 실행기·2단계). 0·빈 값은 검사하지 않는다.</summary>
  TApiExpect = record
    Status: Integer;
    MaxMs: Integer;
    /// <summary>JSON 경로 → 기대값(<c>exists</c> 는 있기만 하면).</summary>
    Json: TApiKeyValues;
  end;

  TApiItem = class;
  TApiItems = TObjectList<TApiItem>;

  /// <summary>컬렉션의 항목 — 폴더이거나 요청이다.</summary>
  TApiItem = class
  strict private
    FItems: TApiItems;
    FParent: TApiItem;
  public
    Name: string;
    IsFolder: Boolean;
    Method: string;
    Url: string;
    Query: TApiKeyValues;
    Headers: TApiKeyValues;
    Body: TApiBody;
    Auth: TApiAuth;
    Expect: TApiExpect;
    constructor Create(AParent: TApiItem);
    destructor Destroy; override;
    /// <summary>요청 하나를 덧붙인다(폴더에서만).</summary>
    function AddRequest(const AName, AMethod, AUrl: string): TApiItem;
    /// <summary>폴더 하나를 덧붙인다(폴더에서만).</summary>
    function AddFolder(const AName: string): TApiItem;
    /// <summary>같은 내용의 새 항목(부모 없음). 기록·보내기 스냅샷에 쓴다.</summary>
    function Clone: TApiItem;
    /// <summary>위로 거슬러 «위의 것을 쓴다»가 아닌 첫 인증. 없으면 <c>aakNone</c>.</summary>
    function EffectiveAuth(const ACollectionAuth: TApiAuth): TApiAuth;
    /// <summary>폴더의 하위 항목. 요청이면 빈 목록.</summary>
    property Items: TApiItems read FItems;
    property Parent: TApiItem read FParent;
  end;

  /// <summary>컬렉션 — 파일 하나.</summary>
  TApiCollection = class
  strict private
    FRoot: TApiItem;
    function GetItems: TApiItems;
  public
    Name: string;
    /// <summary>컬렉션 변수(환경보다 약하다 — 같은 이름이면 환경이 이긴다).</summary>
    Variables: TApiKeyValues;
    Auth: TApiAuth;
    constructor Create;
    destructor Destroy; override;
    /// <summary>JSON 텍스트에서 읽는다. 형식이 다르면 <c>EApiFormat</c>.</summary>
    class function FromJson(const AJson: string): TApiCollection; static;
    /// <summary>파일에서 읽는다(UTF-8).</summary>
    class function LoadFromFile(const AFileName: string): TApiCollection; static;
    /// <summary>JSON 텍스트 — 키 순서 고정, 들여쓰기 2칸, 줄 끝 LF.</summary>
    function ToJson: string;
    /// <summary>
    ///   파일로 쓴다(UTF-8). 이미 있는 파일이면 그 파일의 BOM·줄 끝을 그대로 따르고, 새 파일은 BOM 없이 CRLF 로 쓴다.
    /// </summary>
    /// <remarks>
    ///   주의: 줄 끝을 바꿔 쓰면 내용이 같아도 모든 줄이 diff 에 나온다 — 스캐폴드가 찍은 파일(BOM·CRLF)을 처음 저장할 때
    ///   그랬다.
    /// </remarks>
    procedure SaveToFile(const AFileName: string);
    /// <summary>모든 요청을 깊이 우선 순서로.</summary>
    function AllRequests: TArray<TApiItem>;
    /// <summary>최상위 폴더(이름 없음). 하위 항목이 곧 컬렉션의 항목이다.</summary>
    property Root: TApiItem read FRoot;
    property Items: TApiItems read GetItems;
  end;

  /// <summary>컬렉션 파일 형식 오류.</summary>
  EApiFormat = class(Exception);

/// <summary>lumi-api 파일이 쓰는 JSON 직렬화 설정(들여쓰기 2칸, LF).</summary>
function ApiJsonConfig: TJsonSerializationConfig;

/// <summary>메서드 이름을 대문자로 다듬는다. 비면 <c>GET</c>.</summary>
function ApiNormalizeMethod(const AMethod: string): string;

/// <summary>
///   이름·값 목록을 편집용 텍스트로 — 한 줄에 하나, <c>이름 + 구분자 + 값</c>. 꺼 둔 것은 줄 앞에 <c>#</c>.
///   헤더는 <c>': '</c>, 쿼리·폼은 <c>'='</c> 를 쓴다.
/// </summary>
function ApiPairsToText(const APairs: TApiKeyValues; const ASeparator: string): string;

/// <summary>
///   <see cref="ApiPairsToText"/> 의 반대. 빈 줄은 건너뛰고, 구분자가 없으면 값이 빈 이름으로 본다.
///   구분자 앞뒤 공백은 지운다(값 안의 공백은 그대로).
/// </summary>
function ApiPairsFromText(const AText: string; const ASeparator: string): TApiKeyValues;

implementation

uses
  System.Classes,
  System.IOUtils;

resourcestring
  SApiNotCollection = '컬렉션 파일이 아닙니다(format 이 %s 가 아님): %s';
  SApiBadJson = '컬렉션 JSON 을 읽지 못했습니다: %s';

const
  AUTH_NAMES: array[TApiAuthKind] of string = ('inherit', 'none', 'bearer', 'basic', 'oauth2-password',
    'oauth2-client');
  BODY_NAMES: array[TApiBodyKind] of string = ('none', 'json', 'form', 'raw');

{$REGION 'helpers'}
/// <summary>저장 형식 — 들여쓰기 2칸, 줄 끝 LF. 주의: 전역 JsonSerializationConfig 를 바꾸지 않는다(스레드 안전하지 않다).</summary>
function ApiJsonConfig: TJsonSerializationConfig;
begin
  Result := JsonSerializationConfig;
  Result.LineBreak := #10;
  Result.IndentChar := '  ';
end;

function ApiNormalizeMethod(const AMethod: string): string;
begin
  Result := Trim(AMethod).ToUpper;
  if Result = '' then
  begin
    Result := 'GET';
  end;
end;

function ApiPairsToText(const APairs: TApiKeyValues; const ASeparator: string): string;
begin
  var LLines: TArray<string> := nil;
  for var LPair in APairs do
  begin
    var LLine := LPair.Name + ASeparator + LPair.Value;
    if not LPair.Enabled then
    begin
      LLine := '#' + LLine;
    end;

    LLines := LLines + [LLine];
  end;

  Result := string.Join(sLineBreak, LLines);
end;

function ApiPairsFromText(const AText: string; const ASeparator: string): TApiKeyValues;
begin
  Result := nil;
  var LSep := Trim(ASeparator);
  for var LRaw in AText.Replace(#13#10, #10).Replace(#13, #10).Split([#10]) do
  begin
    var LLine := Trim(LRaw);
    if LLine = '' then
    begin
      Continue;
    end;

    var LEnabled := True;
    if LLine.StartsWith('#') then
    begin
      LEnabled := False;
      LLine := Trim(Copy(LLine, 2, MaxInt));
    end;

    var LPos := Pos(LSep, LLine);
    if LPos = 0 then
    begin
      Result := Result + [TApiKeyValue.Create(LLine, '', LEnabled)];
    end
    else
    begin
      Result := Result + [TApiKeyValue.Create(Trim(Copy(LLine, 1, LPos - 1)),
        Trim(Copy(LLine, LPos + Length(LSep), MaxInt)), LEnabled)];
    end;
  end;
end;

class function TApiKeyValue.Create(const AName, AValue: string; AEnabled: Boolean): TApiKeyValue;
begin
  Result.Name := AName;
  Result.Value := AValue;
  Result.Enabled := AEnabled;
end;

function AuthKindOf(const AName: string): TApiAuthKind;
begin
  for var LKind := Low(TApiAuthKind) to High(TApiAuthKind) do
  begin
    if SameText(AUTH_NAMES[LKind], AName) then
    begin
      Exit(LKind);
    end;
  end;

  Result := aakInherit;
end;

function BodyKindOf(const AName: string): TApiBodyKind;
begin
  for var LKind := Low(TApiBodyKind) to High(TApiBodyKind) do
  begin
    if SameText(BODY_NAMES[LKind], AName) then
    begin
      Exit(LKind);
    end;
  end;

  Result := abkNone;
end;

function ReadPairs(const AArray: TJsonArray): TApiKeyValues;
begin
  Result := nil;
  if AArray = nil then
  begin
    Exit;
  end;

  for var I := 0 to AArray.Count - 1 do
  begin
    var LObj := AArray.O[I];
    var LEnabled := not LObj.Contains('enabled') or LObj.B['enabled'];
    Result := Result + [TApiKeyValue.Create(LObj.S['name'], LObj.S['value'], LEnabled)];
  end;
end;

procedure WritePairs(const AObj: TJsonObject; const AKey: string; const APairs: TApiKeyValues);
begin
  if Length(APairs) = 0 then
  begin
    Exit;
  end;

  var LArr := AObj.A[AKey];
  for var LPair in APairs do
  begin
    var LItem := LArr.AddObject;
    LItem.S['name'] := LPair.Name;
    LItem.S['value'] := LPair.Value;
    if not LPair.Enabled then
    begin
      LItem.B['enabled'] := False;
    end;
  end;
end;

function ReadAuth(const AObj: TJsonObject): TApiAuth;
begin
  Result := Default(TApiAuth);
  if AObj = nil then
  begin
    Exit;
  end;

  Result.Kind := AuthKindOf(AObj.S['type']);
  Result.Token := AObj.S['token'];
  Result.Username := AObj.S['username'];
  Result.Password := AObj.S['password'];
  Result.TokenUrl := AObj.S['tokenUrl'];
  Result.ClientId := AObj.S['clientId'];
  Result.ClientSecret := AObj.S['clientSecret'];
  Result.Scope := AObj.S['scope'];
end;

procedure WriteAuth(const AObj: TJsonObject; const AAuth: TApiAuth);
begin
  if AAuth.Kind = aakInherit then
  begin
    Exit;
  end;

  var LAuth := AObj.O['auth'];
  LAuth.S['type'] := AUTH_NAMES[AAuth.Kind];

  // 주의: 종류마다 쓰는 필드만 적는다 — 빈 키가 줄지어 있으면 diff 가 읽히지 않는다.
  for var LPair in TArray<TPair<string, string>>.Create(
    TPair<string, string>.Create('token', AAuth.Token),
    TPair<string, string>.Create('tokenUrl', AAuth.TokenUrl),
    TPair<string, string>.Create('clientId', AAuth.ClientId),
    TPair<string, string>.Create('clientSecret', AAuth.ClientSecret),
    TPair<string, string>.Create('username', AAuth.Username),
    TPair<string, string>.Create('password', AAuth.Password),
    TPair<string, string>.Create('scope', AAuth.Scope)) do
  begin
    if LPair.Value <> '' then
    begin
      LAuth.S[LPair.Key] := LPair.Value;
    end;
  end;
end;
{$ENDREGION}

{$REGION 'TApiItem'}
constructor TApiItem.Create(AParent: TApiItem);
begin
  inherited Create;
  FParent := AParent;
  FItems := TApiItems.Create(True);
  Method := 'GET';
end;

destructor TApiItem.Destroy;
begin
  FItems.Free;
  inherited;
end;

function TApiItem.AddRequest(const AName, AMethod, AUrl: string): TApiItem;
begin
  Result := TApiItem.Create(Self);
  Result.Name := AName;
  Result.Method := ApiNormalizeMethod(AMethod);
  Result.Url := AUrl;
  FItems.Add(Result);
end;

function TApiItem.AddFolder(const AName: string): TApiItem;
begin
  Result := TApiItem.Create(Self);
  Result.Name := AName;
  Result.IsFolder := True;
  FItems.Add(Result);
end;

function TApiItem.Clone: TApiItem;
begin
  Result := TApiItem.Create(nil);
  Result.Name := Name;
  Result.IsFolder := IsFolder;
  Result.Method := Method;
  Result.Url := Url;
  Result.Query := Copy(Query);
  Result.Headers := Copy(Headers);
  Result.Body := Body;
  Result.Body.Fields := Copy(Body.Fields);
  Result.Auth := Auth;
  Result.Expect := Expect;
  Result.Expect.Json := Copy(Expect.Json);
  for var LChild in FItems do
  begin
    var LCopy := LChild.Clone;
    LCopy.FParent := Result;
    Result.FItems.Add(LCopy);
  end;
end;

function TApiItem.EffectiveAuth(const ACollectionAuth: TApiAuth): TApiAuth;
begin
  var LItem := Self;
  while LItem <> nil do
  begin
    if LItem.Auth.Kind <> aakInherit then
    begin
      Exit(LItem.Auth);
    end;

    LItem := LItem.Parent;
  end;

  Result := ACollectionAuth;
  if Result.Kind = aakInherit then
  begin
    Result.Kind := aakNone;
  end;
end;
{$ENDREGION}

{$REGION 'read/write items'}
procedure ReadItems(const AArray: TJsonArray; const AParent: TApiItem);
begin
  if AArray = nil then
  begin
    Exit;
  end;

  for var I := 0 to AArray.Count - 1 do
  begin
    var LObj := AArray.O[I];
    if LObj.Contains('folder') then
    begin
      var LFolder := AParent.AddFolder(LObj.S['folder']);
      LFolder.Auth := ReadAuth(LObj.O['auth']);
      ReadItems(LObj.A['items'], LFolder);
      Continue;
    end;

    var LReq := AParent.AddRequest(LObj.S['name'], LObj.S['method'], LObj.S['url']);
    LReq.Query := ReadPairs(LObj.A['query']);
    LReq.Headers := ReadPairs(LObj.A['headers']);
    if LObj.Contains('body') then
    begin
      var LBody := LObj.O['body'];
      LReq.Body.Kind := BodyKindOf(LBody.S['type']);
      LReq.Body.Text := LBody.S['text'];
      LReq.Body.ContentType := LBody.S['contentType'];
      LReq.Body.Fields := ReadPairs(LBody.A['fields']);
    end;

    LReq.Auth := ReadAuth(LObj.O['auth']);
    if LObj.Contains('expect') then
    begin
      var LExp := LObj.O['expect'];
      LReq.Expect.Status := LExp.I['status'];
      LReq.Expect.MaxMs := LExp.I['maxMs'];
      if LExp.Contains('json') then
      begin
        var LJson := LExp.O['json'];
        for var K := 0 to LJson.Count - 1 do
        begin
          LReq.Expect.Json := LReq.Expect.Json + [TApiKeyValue.Create(LJson.Names[K], LJson.S[LJson.Names[K]])];
        end;
      end;
    end;
  end;
end;

procedure WriteItems(const AArray: TJsonArray; const AParent: TApiItem);
begin
  for var LItem in AParent.Items do
  begin
    var LObj := AArray.AddObject;
    if LItem.IsFolder then
    begin
      LObj.S['folder'] := LItem.Name;
      WriteAuth(LObj, LItem.Auth);
      WriteItems(LObj.A['items'], LItem);
      Continue;
    end;

    LObj.S['name'] := LItem.Name;
    LObj.S['method'] := LItem.Method;
    LObj.S['url'] := LItem.Url;
    WritePairs(LObj, 'query', LItem.Query);
    WritePairs(LObj, 'headers', LItem.Headers);
    if LItem.Body.Kind <> abkNone then
    begin
      var LBody := LObj.O['body'];
      LBody.S['type'] := BODY_NAMES[LItem.Body.Kind];
      if LItem.Body.ContentType <> '' then
      begin
        LBody.S['contentType'] := LItem.Body.ContentType;
      end;

      if LItem.Body.Kind = abkForm then
      begin
        WritePairs(LBody, 'fields', LItem.Body.Fields);
      end
      else
      begin
        LBody.S['text'] := LItem.Body.Text;
      end;
    end;

    WriteAuth(LObj, LItem.Auth);
    var LExp := LItem.Expect;
    if (LExp.Status <> 0) or (LExp.MaxMs <> 0) or (Length(LExp.Json) > 0) then
    begin
      var LE := LObj.O['expect'];
      if LExp.Status <> 0 then
      begin
        LE.I['status'] := LExp.Status;
      end;

      if LExp.MaxMs <> 0 then
      begin
        LE.I['maxMs'] := LExp.MaxMs;
      end;

      for var LPair in LExp.Json do
      begin
        LE.O['json'].S[LPair.Name] := LPair.Value;
      end;
    end;
  end;
end;
{$ENDREGION}

{$REGION 'TApiCollection'}
constructor TApiCollection.Create;
begin
  inherited Create;
  FRoot := TApiItem.Create(nil);
  FRoot.IsFolder := True;
end;

destructor TApiCollection.Destroy;
begin
  FRoot.Free;
  inherited;
end;

function TApiCollection.GetItems: TApiItems;
begin
  Result := FRoot.Items;
end;

class function TApiCollection.FromJson(const AJson: string): TApiCollection;
var
  LValue: TJsonBaseObject;
begin
  try
    LValue := TJsonObject.Parse(AJson);
  except
    on E: Exception do
    begin
      raise EApiFormat.CreateFmt(SApiBadJson, [E.Message]);
    end;
  end;

  try
    if not (LValue is TJsonObject) or (TJsonObject(LValue).S['format'] <> API_FORMAT) then
    begin
      raise EApiFormat.CreateFmt(SApiNotCollection, [API_FORMAT, Copy(AJson, 1, 60)]);
    end;

    var LObj := TJsonObject(LValue);
    Result := TApiCollection.Create;
    try
      Result.Name := LObj.S['name'];
      Result.Variables := ReadPairs(LObj.A['variables']);
      Result.Auth := ReadAuth(LObj.O['auth']);
      ReadItems(LObj.A['items'], Result.Root);
    except
      Result.Free;
      raise;
    end;
  finally
    LValue.Free;
  end;
end;

class function TApiCollection.LoadFromFile(const AFileName: string): TApiCollection;
begin
  Result := FromJson(TFile.ReadAllText(AFileName, TEncoding.UTF8));
end;

function TApiCollection.ToJson: string;
begin
  var LObj := TJsonObject.Create;
  try
    LObj.S['format'] := API_FORMAT;
    LObj.S['name'] := Name;
    WritePairs(LObj, 'variables', Variables);
    WriteAuth(LObj, Auth);
    WriteItems(LObj.A['items'], FRoot);
    Result := LObj.ToJSON(ApiJsonConfig, False);
  finally
    LObj.Free;
  end;
end;

procedure TApiCollection.SaveToFile(const AFileName: string);
begin
  var LBom := False;
  var LCrLf := True;
  if TFile.Exists(AFileName) then
  begin
    var LOld := TFile.ReadAllBytes(AFileName);
    LBom := (Length(LOld) >= 3) and (LOld[0] = $EF) and (LOld[1] = $BB) and (LOld[2] = $BF);
    LCrLf := False;
    for var I := 0 to High(LOld) do
    begin
      if LOld[I] = 10 then
      begin
        LCrLf := (I > 0) and (LOld[I - 1] = 13);
        Break;
      end;
    end;
  end;

  var LText := ToJson;
  if LCrLf then
  begin
    LText := LText.Replace(#10, #13#10);
  end;

  TFile.WriteAllText(AFileName, LText, TUTF8Encoding.Create(LBom));
end;

function TApiCollection.AllRequests: TArray<TApiItem>;
var
  LList: TList<TApiItem>;

  procedure Walk(const AItem: TApiItem);
  begin
    for var LChild in AItem.Items do
    begin
      if LChild.IsFolder then
      begin
        Walk(LChild);
      end
      else
      begin
        LList.Add(LChild);
      end;
    end;
  end;

begin
  LList := TList<TApiItem>.Create;
  try
    Walk(FRoot);
    Result := LList.ToArray;
  finally
    LList.Free;
  end;
end;
{$ENDREGION}

end.
