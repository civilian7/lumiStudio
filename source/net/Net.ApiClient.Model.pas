/// <summary>
///   REST API 테스트 클라이언트(lumi-api)의 컬렉션 모델 — 폴더·요청 트리와 JSON 파일(<c>*.lumiapi</c>) 읽기/쓰기.
/// </summary>
/// <remarks>
///   <para>파일 형식은 <c>docs/design/api-client.md</c> §4. 최상위 <c>format</c> 은 <c>lumi-api/1</c>, 1 에 없던
///   것(파일 본문, API 키, 검사 조건, 값 추출, 비밀 변수, 옵션)을 쓰면 <c>lumi-api/2</c> — 앞 판이 모르는 것을 버리고 다시
///   저장하지 않게 그 파일을 거절하도록.</para>
///   <para>비밀 값(<c>VisitSecrets</c>)은 <c>ToJson</c> 이 적지 않는다. 값은 <c>Net.ApiClient.Env</c> 가 비밀 파일에 둔다.</para>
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
  /// <summary>1 에 없던 것을 쓰는 파일의 표지.</summary>
  API_FORMAT_2 = 'lumi-api/2';
  /// <summary>컬렉션 파일 확장자.</summary>
  API_EXT = '.lumiapi';

type
  /// <summary>이름·값 한 쌍(쿼리·헤더·폼 필드·변수). <c>Enabled</c> 가 False 면 보내지 않는다.</summary>
  TApiKeyValue = record
    Name: string;
    Value: string;
    Enabled: Boolean;
    /// <summary>변수의 비밀 값 — 공유 파일에 적지 않는다.</summary>
    Secret: Boolean;
    /// <summary>multipart 의 파일 필드 — <c>Value</c> 가 경로다.</summary>
    IsFile: Boolean;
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
    abkRaw,
    /// <summary><c>multipart/form-data</c> — 글과 파일 필드.</summary>
    abkMultipart,
    /// <summary>파일 하나를 그대로(<c>FileName</c>).</summary>
    abkBinary,
    /// <summary>GraphQL — 쿼리는 <c>Text</c>, 변수(JSON)는 <c>Variables</c>. JSON 으로 묶어 보낸다.</summary>
    abkGraphQL
  );

  /// <summary>요청 본문.</summary>
  TApiBody = record
    Kind: TApiBodyKind;
    Text: string;
    Fields: TApiKeyValues;
    ContentType: string;
    /// <summary><c>abkBinary</c> 의 파일. 상대 경로는 컬렉션 파일의 폴더부터.</summary>
    FileName: string;
    /// <summary><c>abkGraphQL</c> 의 변수(JSON 객체).</summary>
    Variables: string;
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
    aakOAuth2Client,
    /// <summary>API 키 — <c>KeyName</c> 헤더(또는 쿼리)에 <c>Token</c>.</summary>
    aakApiKey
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
    KeyName: string;
    KeyInQuery: Boolean;
  end;

  /// <summary>검사할 것.</summary>
  TApiCheckSubject = (acsStatus, acsTime, acsHeader, acsJson, acsBody);
  /// <summary>검사하는 법.</summary>
  TApiCheckTest = (actEqual, actNotEqual, actAtMost, actAtLeast, actContains, actMatches, actExists, actMissing);

  /// <summary>응답 검사 한 줄.</summary>
  TApiCheck = record
    Enabled: Boolean;
    Subject: TApiCheckSubject;
    /// <summary>JSON 경로나 헤더 이름.</summary>
    Path: string;
    Test: TApiCheckTest;
    Value: string;
    class function Create(ASubject: TApiCheckSubject; const APath: string; ATest: TApiCheckTest;
      const AValue: string): TApiCheck; static;
  end;

  TApiChecks = TArray<TApiCheck>;

  /// <summary>값을 꺼낼 곳.</summary>
  TApiCaptureSource = (acpJson, acpHeader, acpCookie, acpBody);

  /// <summary>응답에서 꺼내 변수에 담는 한 줄. 뒤의 요청이 <c>{{Name}}</c> 으로 쓴다.</summary>
  TApiCapture = record
    Enabled: Boolean;
    Name: string;
    Source: TApiCaptureSource;
    /// <summary>JSON 경로, 헤더·쿠키 이름, 또는 정규식(첫 묶음, 없으면 전체).</summary>
    Path: string;
    Secret: Boolean;
  end;

  TApiCaptures = TArray<TApiCapture>;

  /// <summary>프록시를 고르는 법.</summary>
  TApiProxyKind = (apkDefault, apkNone, apkCustom);

  /// <summary>컬렉션의 보내기 옵션. 0·False 가 기본이라 <c>Default(TApiOptions)</c> 를 그대로 쓴다.</summary>
  /// <remarks>인증서를 검증하지 않는 것은 여기 없다 — 남이 준 파일을 여는 것만으로 검증이 꺼지면 안 된다.</remarks>
  TApiOptions = record
    /// <summary>0 이면 <c>API_TIMEOUT_SEC</c>.</summary>
    TimeoutSec: Integer;
    NoRedirects: Boolean;
    NoCookies: Boolean;
    ProxyKind: TApiProxyKind;
    /// <summary><c>[계정:암호@]호스트:포트</c>.</summary>
    Proxy: string;
    /// <summary>더 믿을 인증 기관의 PEM 파일.</summary>
    AuthorityFile: string;
  end;

  /// <summary>비밀 자리 하나. <c>AKey</c> 는 파일 안에서 그 자리를 가리킨다.</summary>
  TApiSecretVisitor = reference to procedure(const AKey: string; var AValue: string);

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
    Checks: TApiChecks;
    Captures: TApiCaptures;
    constructor Create(AParent: TApiItem);
    destructor Destroy; override;
    /// <summary>요청 하나를 덧붙인다(폴더에서만).</summary>
    function AddRequest(const AName, AMethod, AUrl: string): TApiItem;
    /// <summary>폴더 하나를 덧붙인다(폴더에서만).</summary>
    function AddFolder(const AName: string): TApiItem;
    /// <summary>같은 내용의 새 항목(부모 없음). 기록·보내기 스냅샷에 쓴다.</summary>
    function Clone: TApiItem;
    /// <summary>바로 뒤에 같은 항목을 하나 더 만든다(최상위 폴더에서는 nil).</summary>
    function Duplicate: TApiItem;
    /// <summary>다른 폴더의 그 자리로. 제 안으로 옮기는 것이면 거짓이고 그대로다.</summary>
    function MoveTo(AFolder: TApiItem; AIndex: Integer): Boolean;
    /// <summary>이 항목이거나 그 아래에 있는가.</summary>
    function Holds(AItem: TApiItem): Boolean;
    /// <summary>폴더 이름부터 <c>/</c> 로 이은 이름.</summary>
    function Path: string;
    /// <summary>아래의 모든 요청(요청이면 저 하나), 깊이 우선.</summary>
    function Requests: TArray<TApiItem>;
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
    Options: TApiOptions;
    constructor Create;
    destructor Destroy; override;
    /// <summary>JSON 텍스트에서 읽는다. 형식이 다르면 <c>EApiFormat</c>.</summary>
    class function FromJson(const AJson: string): TApiCollection; static;
    /// <summary>파일에서 읽는다(UTF-8).</summary>
    class function LoadFromFile(const AFileName: string): TApiCollection; static;
    /// <summary>JSON 텍스트 — 키 순서 고정, 들여쓰기 2칸, 줄 끝 LF. 그대로 적힌 비밀 값은 빠진다.</summary>
    function ToJson: string;
    /// <summary>같은 내용의 새 컬렉션(비밀 값까지).</summary>
    function Clone: TApiCollection;
    /// <summary>비밀 자리를 모두 돈다: 비밀 변수, 인증의 비밀, 인증을 싣는 헤더, 프록시의 계정.</summary>
    procedure VisitSecrets(const AVisit: TApiSecretVisitor);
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

/// <summary>값이 비밀을 직접 담았는가 — 비었거나 <c>{{변수}}</c>·<c>env:</c> 참조면 아니다.</summary>
function ApiIsLiteral(const AValue: string): Boolean;

/// <summary>주소에서 <c>?</c> 뒤의 쿼리를 떼어 낸다. 떼어 낸 이름과 값은 인코딩을 푼 것이다.</summary>
function ApiSplitUrl(const AUrl: string; out AQuery: TApiKeyValues): string;

/// <summary>JSON 글을 들여쓴다. 빈칸만 바꾼다: 수의 자릿수, 키 순서, <c>{{변수}}</c> 는 적힌 그대로다. 짝이 맞지 않으면
///   그대로 돌려준다.</summary>
function ApiIndentJson(const AText: string): string;

/// <summary>인증을 싣는 헤더인가(Authorization, Cookie, X-API-Key …).</summary>
function ApiIsSecretHeader(const AName: string): Boolean;

/// <summary>UTF-8 로 쓴다. 이미 있는 파일이면 그 BOM·줄 끝을 따르고, 새 파일은 BOM 없이 CRLF.</summary>
procedure ApiWriteText(const AFileName, AText: string);

const
  /// <summary>시간 제한의 기본값(초).</summary>
  API_TIMEOUT_SEC = 30;
  CHECK_SUBJECT_NAMES: array[TApiCheckSubject] of string = ('status', 'time', 'header', 'json', 'body');
  CHECK_TEST_NAMES: array[TApiCheckTest] of string = ('=', '!=', '<=', '>=', 'contains', 'matches', 'exists',
    'missing');
  CAPTURE_SOURCE_NAMES: array[TApiCaptureSource] of string = ('json', 'header', 'cookie', 'body');

implementation

uses
  System.NetEncoding,
  System.Lang,
  System.Classes,
  System.IOUtils;

resourcestring
  SApiNotCollection = '컬렉션 파일이 아닙니다(format 이 %s 가 아님): %s';
  SApiBadJson = '컬렉션 JSON 을 읽지 못했습니다: %s';

var
  GResStrings: array[0..1] of TResStringItem;

const
  AUTH_NAMES: array[TApiAuthKind] of string = ('inherit', 'none', 'bearer', 'basic', 'oauth2-password',
    'oauth2-client', 'apikey');
  BODY_NAMES: array[TApiBodyKind] of string = ('none', 'json', 'form', 'raw', 'multipart', 'binary', 'graphql');
  PROXY_NAMES: array[TApiProxyKind] of string = ('default', 'none', 'custom');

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

function ApiIsLiteral(const AValue: string): Boolean;
begin
  var LValue := Trim(AValue);
  if (LValue = '') or LValue.StartsWith('env:', True) then
  begin
    Exit(False);
  end;

  var LOpen := Pos('{{', LValue);
  Result := (LOpen = 0) or (Pos('}}', LValue, LOpen + 2) = 0);
end;

function ApiSplitUrl(const AUrl: string; out AQuery: TApiKeyValues): string;
begin
  AQuery := nil;
  var LQuestion := Pos('?', AUrl);
  if LQuestion = 0 then
  begin
    Exit(AUrl);
  end;

  Result := Copy(AUrl, 1, LQuestion - 1);
  for var LPart in Copy(AUrl, LQuestion + 1, MaxInt).Split(['&']) do
  begin
    if LPart <> '' then
    begin
      var LEqual := Pos('=', LPart);
      var LName := if LEqual = 0 then LPart else Copy(LPart, 1, LEqual - 1);
      var LValue := if LEqual = 0 then '' else Copy(LPart, LEqual + 1, MaxInt);
      AQuery := AQuery + [TApiKeyValue.Create(TNetEncoding.URL.Decode(LName), TNetEncoding.URL.Decode(LValue))];
    end;
  end;
end;

function ApiIndentJson(const AText: string): string;
const
  { deeper than any real document; what is deeper is left as it came }
  MAX_LEVEL = 200;
var
  LOut: TStringBuilder;
  LLevel: Integer;

  procedure NewLine;
  begin
    LOut.Append(#10).Append(' ', LLevel * 2);
  end;

begin
  Result := AText;
  LLevel := 0;
  LOut := TStringBuilder.Create(Length(AText) * 2);
  try
    var I := 1;
    while I <= Length(AText) do
    begin
      var LChar := AText[I];
      if LChar <= ' ' then
      begin
        Inc(I);
        Continue;
      end;

      { a text, and a variable outside one, as they are }
      if (LChar = '"') or ((LChar = '{') and (I < Length(AText)) and (AText[I + 1] = '{')) then
      begin
        var LStart := I;
        if LChar = '{' then
        begin
          I := Pos('}}', AText, I + 2) + 1;
          if I = 1 then
          begin
            Exit;
          end;
        end
        else
        begin
          Inc(I);
          while (I <= Length(AText)) and (AText[I] <> '"') do
          begin
            I := I + (if AText[I] = '\' then 2 else 1);
          end;

          if I > Length(AText) then
          begin
            Exit;
          end;
        end;

        LOut.Append(Copy(AText, LStart, I - LStart + 1));
        Inc(I);
        Continue;
      end;

      if CharInSet(LChar, ['{', '[']) then
      begin
        var LNext := I + 1;
        while (LNext <= Length(AText)) and (AText[LNext] <= ' ') do
        begin
          Inc(LNext);
        end;

        if (LNext <= Length(AText)) and CharInSet(AText[LNext], ['}', ']']) then
        begin
          LOut.Append(LChar).Append(AText[LNext]);
          I := LNext + 1;
          Continue;
        end;

        Inc(LLevel);
        if LLevel > MAX_LEVEL then
        begin
          Exit;
        end;

        LOut.Append(LChar);
        NewLine;
      end
      else if CharInSet(LChar, ['}', ']']) then
      begin
        Dec(LLevel);
        if LLevel < 0 then
        begin
          Exit;
        end;

        NewLine;
        LOut.Append(LChar);
      end
      else if LChar = ',' then
      begin
        LOut.Append(LChar);
        NewLine;
      end
      else if LChar = ':' then
      begin
        LOut.Append(': ');
      end
      else
      begin
        LOut.Append(LChar);
      end;

      Inc(I);
    end;

    if LLevel = 0 then
    begin
      Result := LOut.ToString;
    end;
  finally
    LOut.Free;
  end;
end;

function ApiIsSecretHeader(const AName: string): Boolean;
begin
  for var LName in TArray<string>.Create('Authorization', 'Proxy-Authorization', 'Cookie', 'X-API-Key', 'API-Key',
    'ApiKey', 'X-Auth-Token', 'X-Access-Token') do
  begin
    if SameText(LName, Trim(AName)) then
    begin
      Exit(True);
    end;
  end;

  Result := False;
end;

procedure ApiWriteText(const AFileName, AText: string);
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

  var LText := AText;
  if LCrLf then
  begin
    LText := LText.Replace(#10, #13#10);
  end;

  TFile.WriteAllText(AFileName, LText, TUTF8Encoding.Create(LBom));
end;

class function TApiCheck.Create(ASubject: TApiCheckSubject; const APath: string; ATest: TApiCheckTest;
  const AValue: string): TApiCheck;
begin
  Result.Enabled := True;
  Result.Subject := ASubject;
  Result.Path := APath;
  Result.Test := ATest;
  Result.Value := AValue;
end;

class function TApiKeyValue.Create(const AName, AValue: string; AEnabled: Boolean): TApiKeyValue;
begin
  Result.Secret := False;
  Result.IsFile := False;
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
    var LPair := TApiKeyValue.Create(LObj.S['name'], LObj.S['value'], LEnabled);
    LPair.Secret := LObj.Contains('secret') and LObj.B['secret'];
    LPair.IsFile := LObj.Contains('type') and SameText(LObj.S['type'], 'file');
    Result := Result + [LPair];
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
    if LPair.IsFile then
    begin
      LItem.S['type'] := 'file';
    end;

    if LPair.Secret then
    begin
      LItem.B['secret'] := True;
    end;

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
  Result.KeyName := AObj.S['keyName'];
  Result.KeyInQuery := SameText(AObj.S['in'], 'query');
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
    TPair<string, string>.Create('keyName', AAuth.KeyName),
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

  if (AAuth.Kind = aakApiKey) and AAuth.KeyInQuery then
  begin
    LAuth.S['in'] := 'query';
  end;
end;

function IndexOfName(const ANames: array of string; const AName: string): Integer;
begin
  for var I := 0 to High(ANames) do
  begin
    if SameText(ANames[I], AName) then
    begin
      Exit(I);
    end;
  end;

  Result := -1;
end;

{ the checks as version 1's "expect" wrote them: a status, a longest time, JSON values }
function ReadExpect(const AObj: TJsonObject): TApiChecks;
begin
  Result := nil;
  if AObj.I['status'] <> 0 then
  begin
    Result := Result + [TApiCheck.Create(acsStatus, '', actEqual, AObj.S['status'])];
  end;

  if AObj.I['maxMs'] <> 0 then
  begin
    Result := Result + [TApiCheck.Create(acsTime, '', actAtMost, AObj.S['maxMs'])];
  end;

  if AObj.Contains('json') then
  begin
    var LJson := AObj.O['json'];
    for var I := 0 to LJson.Count - 1 do
    begin
      var LValue := LJson.S[LJson.Names[I]];
      if LValue = 'exists' then
      begin
        Result := Result + [TApiCheck.Create(acsJson, LJson.Names[I], actExists, '')];
      end
      else
      begin
        Result := Result + [TApiCheck.Create(acsJson, LJson.Names[I], actEqual, LValue)];
      end;
    end;
  end;
end;

{ True: "expect" holds these checks, in this order, and reads back as they are }
function FitsExpect(const AChecks: TApiChecks): Boolean;
begin
  Result := False;
  var LPlace := 0;
  for var I := 0 to High(AChecks) do
  begin
    var LCheck := AChecks[I];
    if not LCheck.Enabled then
    begin
      Exit;
    end;

    var LNumber: Integer;
    case LCheck.Subject of
      acsStatus:
      begin
        if (LPlace > 0) or (LCheck.Test <> actEqual) or not TryStrToInt(LCheck.Value, LNumber) or
          (LNumber.ToString <> LCheck.Value) or (LNumber = 0) then
        begin
          Exit;
        end;

        LPlace := 1;
      end;

      acsTime:
      begin
        if (LPlace > 1) or (LCheck.Test <> actAtMost) or not TryStrToInt(LCheck.Value, LNumber) or
          (LNumber.ToString <> LCheck.Value) or (LNumber = 0) then
        begin
          Exit;
        end;

        LPlace := 2;
      end;

      acsJson:
      begin
        if not (((LCheck.Test = actEqual) and (LCheck.Value <> 'exists')) or
          ((LCheck.Test = actExists) and (LCheck.Value = ''))) or (LCheck.Path = '') then
        begin
          Exit;
        end;

        for var K := 0 to I - 1 do
        begin
          if (AChecks[K].Subject = acsJson) and (AChecks[K].Path = LCheck.Path) then
          begin
            Exit;
          end;
        end;

        LPlace := 3;
      end;
    else
      Exit;
    end;
  end;

  Result := True;
end;

procedure WriteExpect(const AObj: TJsonObject; const AChecks: TApiChecks);
begin
  for var LCheck in AChecks do
  begin
    case LCheck.Subject of
      acsStatus:
        AObj.I['status'] := StrToInt(LCheck.Value);
      acsTime:
        AObj.I['maxMs'] := StrToInt(LCheck.Value);
      acsJson:
        if LCheck.Test = actExists then
        begin
          AObj.O['json'].S[LCheck.Path] := 'exists';
        end
        else
        begin
          AObj.O['json'].S[LCheck.Path] := LCheck.Value;
        end;
    end;
  end;
end;

function ReadChecks(const AArray: TJsonArray): TApiChecks;
begin
  Result := nil;
  for var I := 0 to AArray.Count - 1 do
  begin
    var LObj := AArray.O[I];
    var LSubject := IndexOfName(CHECK_SUBJECT_NAMES, LObj.S['what']);
    var LTest := IndexOfName(CHECK_TEST_NAMES, LObj.S['test']);
    if (LSubject < 0) or (LTest < 0) then
    begin
      Continue;
    end;

    var LCheck := TApiCheck.Create(TApiCheckSubject(LSubject), LObj.S['path'], TApiCheckTest(LTest), LObj.S['value']);
    LCheck.Enabled := not LObj.Contains('enabled') or LObj.B['enabled'];
    Result := Result + [LCheck];
  end;
end;

procedure WriteChecks(const AArray: TJsonArray; const AChecks: TApiChecks);
begin
  for var LCheck in AChecks do
  begin
    var LObj := AArray.AddObject;
    LObj.S['what'] := CHECK_SUBJECT_NAMES[LCheck.Subject];
    if LCheck.Path <> '' then
    begin
      LObj.S['path'] := LCheck.Path;
    end;

    LObj.S['test'] := CHECK_TEST_NAMES[LCheck.Test];
    if LCheck.Value <> '' then
    begin
      LObj.S['value'] := LCheck.Value;
    end;

    if not LCheck.Enabled then
    begin
      LObj.B['enabled'] := False;
    end;
  end;
end;

function ReadCaptures(const AArray: TJsonArray): TApiCaptures;
begin
  Result := nil;
  for var I := 0 to AArray.Count - 1 do
  begin
    var LObj := AArray.O[I];
    var LSource := IndexOfName(CAPTURE_SOURCE_NAMES, LObj.S['from']);
    if LSource < 0 then
    begin
      Continue;
    end;

    var LCapture := Default(TApiCapture);
    LCapture.Name := LObj.S['name'];
    LCapture.Source := TApiCaptureSource(LSource);
    LCapture.Path := LObj.S['path'];
    LCapture.Secret := LObj.Contains('secret') and LObj.B['secret'];
    LCapture.Enabled := not LObj.Contains('enabled') or LObj.B['enabled'];
    Result := Result + [LCapture];
  end;
end;

procedure WriteCaptures(const AArray: TJsonArray; const ACaptures: TApiCaptures);
begin
  for var LCapture in ACaptures do
  begin
    var LObj := AArray.AddObject;
    LObj.S['name'] := LCapture.Name;
    LObj.S['from'] := CAPTURE_SOURCE_NAMES[LCapture.Source];
    LObj.S['path'] := LCapture.Path;
    if LCapture.Secret then
    begin
      LObj.B['secret'] := True;
    end;

    if not LCapture.Enabled then
    begin
      LObj.B['enabled'] := False;
    end;
  end;
end;

function ReadOptions(const AObj: TJsonObject): TApiOptions;
begin
  Result := Default(TApiOptions);
  Result.TimeoutSec := AObj.I['timeoutSec'];
  Result.NoRedirects := AObj.Contains('redirects') and not AObj.B['redirects'];
  Result.NoCookies := AObj.Contains('cookies') and not AObj.B['cookies'];
  var LProxy := IndexOfName(PROXY_NAMES, AObj.S['proxyKind']);
  if LProxy >= 0 then
  begin
    Result.ProxyKind := TApiProxyKind(LProxy);
  end;

  Result.Proxy := AObj.S['proxy'];
  Result.AuthorityFile := AObj.S['authorityFile'];
end;

function HasOptions(const AOptions: TApiOptions): Boolean;
begin
  Result := (AOptions.TimeoutSec <> 0) or AOptions.NoRedirects or AOptions.NoCookies or
    (AOptions.ProxyKind <> apkDefault) or (AOptions.Proxy <> '') or (AOptions.AuthorityFile <> '');
end;

procedure WriteOptions(const AObj: TJsonObject; const AOptions: TApiOptions);
begin
  if AOptions.TimeoutSec <> 0 then
  begin
    AObj.I['timeoutSec'] := AOptions.TimeoutSec;
  end;

  if AOptions.NoRedirects then
  begin
    AObj.B['redirects'] := False;
  end;

  if AOptions.NoCookies then
  begin
    AObj.B['cookies'] := False;
  end;

  if AOptions.ProxyKind <> apkDefault then
  begin
    AObj.S['proxyKind'] := PROXY_NAMES[AOptions.ProxyKind];
  end;

  if AOptions.Proxy <> '' then
  begin
    AObj.S['proxy'] := AOptions.Proxy;
  end;

  if AOptions.AuthorityFile <> '' then
  begin
    AObj.S['authorityFile'] := AOptions.AuthorityFile;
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
  Result.Checks := Copy(Checks);
  Result.Captures := Copy(Captures);
  for var LChild in FItems do
  begin
    var LCopy := LChild.Clone;
    LCopy.FParent := Result;
    Result.FItems.Add(LCopy);
  end;
end;

function TApiItem.Duplicate: TApiItem;
begin
  if FParent = nil then
  begin
    Exit(nil);
  end;

  Result := Clone;
  Result.FParent := FParent;
  FParent.FItems.Insert(FParent.FItems.IndexOf(Self) + 1, Result);
end;

function TApiItem.Holds(AItem: TApiItem): Boolean;
begin
  while (AItem <> nil) and (AItem <> Self) do
  begin
    AItem := AItem.FParent;
  end;

  Result := AItem <> nil;
end;

function TApiItem.MoveTo(AFolder: TApiItem; AIndex: Integer): Boolean;
begin
  if (FParent = nil) or (AFolder = nil) or not AFolder.IsFolder or Holds(AFolder) then
  begin
    Exit(False);
  end;

  FParent.FItems.Extract(Self);
  FParent := AFolder;
  if (AIndex < 0) or (AIndex > AFolder.FItems.Count) then
  begin
    AIndex := AFolder.FItems.Count;
  end;

  AFolder.FItems.Insert(AIndex, Self);
  Result := True;
end;

function TApiItem.Path: string;
begin
  Result := Name;
  var LFolder := FParent;
  while (LFolder <> nil) and (LFolder.FParent <> nil) do
  begin
    Result := LFolder.Name + '/' + Result;
    LFolder := LFolder.FParent;
  end;
end;

function TApiItem.Requests: TArray<TApiItem>;
begin
  if not IsFolder then
  begin
    Exit([Self]);
  end;

  Result := nil;
  for var LChild in FItems do
  begin
    Result := Result + LChild.Requests;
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
      LReq.Body.FileName := LBody.S['file'];
      LReq.Body.Variables := LBody.S['variables'];
    end;

    LReq.Auth := ReadAuth(LObj.O['auth']);
    if LObj.Contains('checks') then
    begin
      LReq.Checks := ReadChecks(LObj.A['checks']);
    end
    else
    begin
      if LObj.Contains('expect') then
      begin
        LReq.Checks := ReadExpect(LObj.O['expect']);
      end;
    end;

    if LObj.Contains('captures') then
    begin
      LReq.Captures := ReadCaptures(LObj.A['captures']);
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

      case LItem.Body.Kind of
        abkForm, abkMultipart:
          WritePairs(LBody, 'fields', LItem.Body.Fields);
        abkBinary:
          LBody.S['file'] := LItem.Body.FileName;
      else
        LBody.S['text'] := LItem.Body.Text;
      end;

      if (LItem.Body.Kind = abkGraphQL) and (LItem.Body.Variables <> '') then
      begin
        LBody.S['variables'] := LItem.Body.Variables;
      end;
    end;

    WriteAuth(LObj, LItem.Auth);
    if Length(LItem.Checks) > 0 then
    begin
      if FitsExpect(LItem.Checks) then
      begin
        WriteExpect(LObj.O['expect'], LItem.Checks);
      end
      else
      begin
        WriteChecks(LObj.A['checks'], LItem.Checks);
      end;
    end;

    if Length(LItem.Captures) > 0 then
    begin
      WriteCaptures(LObj.A['captures'], LItem.Captures);
    end;
  end;
end;

{ something version 1 did not know: its reader would drop it, and save the file without it }
function NeedsFormat2(const AItem: TApiItem): Boolean;
begin
  Result := (AItem.Auth.Kind = aakApiKey) or (AItem.Body.Kind in [abkMultipart, abkBinary, abkGraphQL]) or
    (Length(AItem.Captures) > 0) or not FitsExpect(AItem.Checks);
  for var LChild in AItem.Items do
  begin
    Result := Result or NeedsFormat2(LChild);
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
      raise EApiFormat.CreateFmt(SRes(@SApiBadJson), [E.Message]);
    end;
  end;

  try
    if not (LValue is TJsonObject) or ((TJsonObject(LValue).S['format'] <> API_FORMAT) and
      (TJsonObject(LValue).S['format'] <> API_FORMAT_2)) then
    begin
      raise EApiFormat.CreateFmt(SRes(@SApiNotCollection), [API_FORMAT, Copy(AJson, 1, 60)]);
    end;

    var LObj := TJsonObject(LValue);
    Result := TApiCollection.Create;
    try
      Result.Name := LObj.S['name'];
      Result.Variables := ReadPairs(LObj.A['variables']);
      Result.Auth := ReadAuth(LObj.O['auth']);
      if LObj.Contains('options') then
      begin
        Result.Options := ReadOptions(LObj.O['options']);
      end;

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

function TApiCollection.Clone: TApiCollection;
begin
  Result := TApiCollection.Create;
  Result.Name := Name;
  Result.Variables := Copy(Variables);
  Result.Auth := Auth;
  Result.Options := Options;
  Result.FRoot.Free;
  Result.FRoot := FRoot.Clone;
end;

procedure TApiCollection.VisitSecrets(const AVisit: TApiSecretVisitor);

  procedure VisitAuth(const APlace: string; var AAuth: TApiAuth);
  begin
    AVisit(APlace + 'auth/token', AAuth.Token);
    AVisit(APlace + 'auth/password', AAuth.Password);
    AVisit(APlace + 'auth/clientSecret', AAuth.ClientSecret);
  end;

  procedure VisitItems(const APlace: string; const AParent: TApiItem);
  begin
    var LSeen := autofree TDictionary<string, Integer>.Create;
    for var LItem in AParent.Items do
    begin
      { two of one name in a folder are told apart by their order }
      var LCount := 0;
      LSeen.TryGetValue(LItem.Name, LCount);
      LSeen.AddOrSetValue(LItem.Name, LCount + 1);
      var LPlace := APlace + LItem.Name;
      if LCount > 0 then
      begin
        LPlace := LPlace + '#' + IntToStr(LCount + 1);
      end;

      LPlace := LPlace + '/';
      VisitAuth(LPlace, LItem.Auth);
      for var I := 0 to High(LItem.Headers) do
      begin
        if ApiIsSecretHeader(LItem.Headers[I].Name) then
        begin
          AVisit(LPlace + 'headers/' + LowerCase(LItem.Headers[I].Name), LItem.Headers[I].Value);
        end;
      end;

      VisitItems(LPlace, LItem);
    end;
  end;

begin
  for var I := 0 to High(Variables) do
  begin
    if Variables[I].Secret then
    begin
      AVisit('variables/' + Variables[I].Name, Variables[I].Value);
    end;
  end;

  if Options.Proxy.Contains('@') or (Options.ProxyKind = apkCustom) and (Options.Proxy = '') then
  begin
    AVisit('proxy', Options.Proxy);
  end;

  VisitAuth('', Auth);
  VisitItems('items/', FRoot);
end;

function TApiCollection.ToJson: string;
begin
  { written from a copy without its secrets, so that no path here can leave one in the file }
  var LCopy := autofree Clone;
  LCopy.VisitSecrets(
    procedure(const AKey: string; var AValue: string)
    begin
      if ApiIsLiteral(AValue) then
      begin
        AValue := '';
      end;
    end);

  var LIsNew := HasOptions(LCopy.Options) or (LCopy.Auth.Kind = aakApiKey) or NeedsFormat2(LCopy.FRoot);
  for var LPair in LCopy.Variables do
  begin
    LIsNew := LIsNew or LPair.Secret;
  end;

  var LObj := TJsonObject.Create;
  try
    LObj.S['format'] := if LIsNew then API_FORMAT_2 else API_FORMAT;
    LObj.S['name'] := LCopy.Name;
    WritePairs(LObj, 'variables', LCopy.Variables);
    WriteAuth(LObj, LCopy.Auth);
    if HasOptions(LCopy.Options) then
    begin
      WriteOptions(LObj.O['options'], LCopy.Options);
    end;

    WriteItems(LObj.A['items'], LCopy.FRoot);
    Result := LObj.ToJSON(ApiJsonConfig, False);
  finally
    LObj.Free;
  end;
end;

procedure TApiCollection.SaveToFile(const AFileName: string);
begin
  ApiWriteText(AFileName, ToJson);
end;

function TApiCollection.AllRequests: TArray<TApiItem>;
begin
  Result := FRoot.Requests;
end;
{$ENDREGION}

initialization
  GResStrings[0].Res := @SApiNotCollection; GResStrings[0].Name := 'SApiNotCollection';
  GResStrings[1].Res := @SApiBadJson; GResStrings[1].Name := 'SApiBadJson';
  RegisterLangStrings('Net.ApiClient.Model', GResStrings);

finalization
  UnregisterLangStrings(GResStrings);

end.
