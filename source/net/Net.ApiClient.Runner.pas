/// <summary>
///   lumi-api 실행 — 요청을 변수로 풀어(준비) 보내고 응답을 받는다. OAuth2 토큰은 받아 두고 만료 전에 갱신한다.
/// </summary>
/// <remarks>
///   <para>요청마다 <c>traceparent</c> 를 붙인다(이미 있으면 그것을 쓴다) — sc-host 로그의 trace id 와 같아서 로그
///   뷰어에서 그 요청의 서버 로그만 걸러 볼 수 있다.</para>
///   <para>주의: <c>Send</c> 는 블로킹이다. 화면에서는 작업 스레드에서 부르고, <c>Cancel</c> 은 다른 스레드에서 부른다.</para>
/// </remarks>
unit Net.ApiClient.Runner;

interface

uses
  System.SysUtils,
  System.Classes,
  System.SyncObjs,
  System.Generics.Collections,
  Net.HttpClient,
  Net.ApiClient.Model,
  Net.ApiClient.Env;

type
  /// <summary>보낼 준비가 된 요청 — 변수를 모두 풀고 인증 헤더까지 붙인 것.</summary>
  TApiPrepared = record
    Method: string;
    Url: string;
    Headers: TApiKeyValues;
    Body: TBytes;
    /// <summary>값을 찾지 못한 변수 — 보내기 전에 보여 준다.</summary>
    Missing: TArray<string>;
    TraceId: string;
    /// <summary>이름으로 헤더 값. 없으면 빈 값.</summary>
    function Header(const AName: string): string;
  end;

  /// <summary>응답.</summary>
  TApiResponse = class
  public
    Method: string;
    Url: string;
    StatusCode: Integer;
    StatusText: string;
    Headers: TApiKeyValues;
    Body: TBytes;
    ContentType: string;
    ElapsedMs: Int64;
    TraceId: string;
    /// <summary>보내지 못했을 때(연결 실패·시간 초과·취소) 이유. 비면 응답을 받은 것이다.</summary>
    Error: string;
    /// <summary>본문을 UTF-8 로 읽은 텍스트.</summary>
    function BodyText: string;
    /// <summary>JSON 응답인가(<c>application/json</c>·<c>+json</c>).</summary>
    function IsJson: Boolean;
    /// <summary>JSON 이면 들여쓴 텍스트, 아니면 <c>BodyText</c>.</summary>
    function PrettyBody: string;
    /// <summary>problem+json(RFC 9457)이면 제목·설명을 꺼낸다.</summary>
    function TryProblem(out ATitle, ADetail: string): Boolean;
    /// <summary>이름으로 헤더 값.</summary>
    function Header(const AName: string): string;
  end;

  /// <summary>OAuth2 토큰 보관 — 키(토큰 주소·클라이언트·사용자·범위)마다 하나.</summary>
  TApiTokenCache = class
  strict private
    type
      TEntry = record
        Access: string;
        Refresh: string;
        ExpiresAt: TDateTime;
      end;
    var
      FLock: TCriticalSection;
      FTokens: TDictionary<string, TEntry>;
  public
    constructor Create;
    destructor Destroy; override;
    /// <summary>
    ///   인증 헤더 값(<c>Bearer …</c>·<c>Basic …</c>). 비면 붙이지 않는다. OAuth2 는 필요하면 토큰을 받거나 갱신한다.
    /// </summary>
    /// <param name="AAuth">변수가 풀린 인증 설정.</param>
    /// <param name="AClient">토큰 요청에 쓸 HTTP 클라이언트.</param>
    function AuthorizationOf(const AAuth: TApiAuth; const AClient: IHttpClient): string;
    /// <summary>받아 둔 토큰을 모두 버린다.</summary>
    procedure Clear;
  end;

  /// <summary>토큰을 받지 못함.</summary>
  EApiAuth = class(Exception);

  /// <summary>요청 실행기.</summary>
  TApiRunner = class
  strict private
    FClient: IHttpClient;
    FTokens: TApiTokenCache;
    function GetTimeoutSec: Integer;
    procedure SetTimeoutSec(AValue: Integer);
    function GetVerifyCert: Boolean;
    procedure SetVerifyCert(AValue: Boolean);
    function GetFollowRedirects: Boolean;
    procedure SetFollowRedirects(AValue: Boolean);
  public
    constructor Create;
    destructor Destroy; override;
    /// <summary>
    ///   변수를 풀고 인증 헤더를 붙인다(토큰이 필요하면 여기서 받는다). 보내지는 않는다 — curl 내보내기·미리 보기에도 쓴다.
    /// </summary>
    /// <param name="AWithAuth">False 면 인증 헤더를 붙이지 않는다(토큰을 받으러 가지 않는다).</param>
    function Prepare(const AItem: TApiItem; const ACollection: TApiCollection; const ALookup: TApiLookup;
      AWithAuth: Boolean = True): TApiPrepared;
    /// <summary>준비된 요청을 보낸다. 실패해도 예외 대신 <c>Error</c> 를 채운 응답을 돌려준다.</summary>
    function SendPrepared(const APrepared: TApiPrepared): TApiResponse;
    /// <summary>준비하고 보낸다.</summary>
    function Send(const AItem: TApiItem; const ACollection: TApiCollection;
      const ALookup: TApiLookup): TApiResponse;
    /// <summary>진행 중인 요청을 모두 끊는다(다른 스레드에서).</summary>
    procedure Cancel;
    property Tokens: TApiTokenCache read FTokens;
    /// <summary>시간 제한(초). 기본 30.</summary>
    property TimeoutSec: Integer read GetTimeoutSec write SetTimeoutSec;
    property VerifyCert: Boolean read GetVerifyCert write SetVerifyCert;
    property FollowRedirects: Boolean read GetFollowRedirects write SetFollowRedirects;
  end;

/// <summary>새 trace id(32자 16진).</summary>
function ApiNewTraceId: string;

/// <summary><c>traceparent</c> 헤더 값에서 trace id 를 꺼낸다. 아니면 빈 값.</summary>
function ApiTraceIdOf(const ATraceParent: string): string;

/// <summary>퍼센트 인코딩(쿼리·폼 값).</summary>
function ApiUrlEncode(const AValue: string): string;

implementation

uses
  System.DateUtils,
  System.NetEncoding,
  System.Diagnostics,
  Net.HttpParams,
  System.Json;

resourcestring
  SApiTokenFailed = '토큰을 받지 못했습니다(%d): %s';
  SApiTokenNoUrl = '토큰 주소(tokenUrl)가 비어 있습니다.';
  SApiTokenNoAccess = '토큰 응답에 access_token 이 없습니다: %s';
  SApiNoResponse = '응답이 없습니다';

const
  /// <summary>만료 이만큼 전이면 미리 갱신한다(초).</summary>
  TOKEN_SKEW_SEC = 30;

{$REGION 'functions'}
function ApiNewTraceId: string;
begin
  Result := TGUID.NewGuid.ToString.Replace('{', '').Replace('}', '').Replace('-', '').ToLower;
end;

function ApiTraceIdOf(const ATraceParent: string): string;
begin
  var LParts := ATraceParent.Trim.Split(['-']);
  if (Length(LParts) = 4) and (Length(LParts[1]) = 32) then
  begin
    Exit(LowerCase(LParts[1]));
  end;

  Result := '';
end;

function ApiUrlEncode(const AValue: string): string;
begin
  Result := TNetEncoding.URL.EncodeForm(AValue);
end;

function FindValue(const APairs: TApiKeyValues; const AName: string): string;
begin
  for var LPair in APairs do
  begin
    if SameText(LPair.Name, AName) then
    begin
      Exit(LPair.Value);
    end;
  end;

  Result := '';
end;

function HasHeader(const APairs: TApiKeyValues; const AName: string): Boolean;
begin
  for var LPair in APairs do
  begin
    if SameText(LPair.Name, AName) then
    begin
      Exit(True);
    end;
  end;

  Result := False;
end;

function FormEncode(const AFields: TApiKeyValues): string;
begin
  Result := '';
  for var LField in AFields do
  begin
    if not LField.Enabled then
    begin
      Continue;
    end;

    if Result <> '' then
    begin
      Result := Result + '&';
    end;

    Result := Result + ApiUrlEncode(LField.Name) + '=' + ApiUrlEncode(LField.Value);
  end;
end;
{$ENDREGION}

{$REGION 'TApiPrepared'}
function TApiPrepared.Header(const AName: string): string;
begin
  Result := FindValue(Headers, AName);
end;
{$ENDREGION}

{$REGION 'TApiResponse'}
function TApiResponse.BodyText: string;
begin
  Result := TEncoding.UTF8.GetString(Body);
end;

function TApiResponse.IsJson: Boolean;
begin
  var LType := LowerCase(ContentType);
  Result := LType.Contains('application/json') or LType.Contains('+json');
end;

function TApiResponse.PrettyBody: string;
begin
  Result := BodyText;
  if not IsJson or (Trim(Result) = '') then
  begin
    Exit;
  end;

  try
    var LValue := TJsonBaseObject.Parse(Result);
    try
      Result := LValue.ToJSON(ApiJsonConfig, False);
    finally
      LValue.Free;
    end;
  except
    // 주의: 깨진 JSON 은 그대로 보여 준다 — 서버가 무엇을 보냈는지가 곧 진단 정보다.
    on E: EJsonException do
    begin
      Result := BodyText;
    end;
  end;
end;

function TApiResponse.TryProblem(out ATitle, ADetail: string): Boolean;
begin
  ATitle := '';
  ADetail := '';
  Result := False;
  if not LowerCase(ContentType).Contains('problem+json') then
  begin
    Exit;
  end;

  try
    var LValue := TJsonBaseObject.Parse(BodyText);
    try
      if LValue is TJsonObject then
      begin
        ATitle := TJsonObject(LValue).S['title'];
        ADetail := TJsonObject(LValue).S['detail'];
        Result := (ATitle <> '') or (ADetail <> '');
      end;
    finally
      LValue.Free;
    end;
  except
    on E: EJsonException do
    begin
      Result := False;
    end;
  end;
end;

function TApiResponse.Header(const AName: string): string;
begin
  Result := FindValue(Headers, AName);
end;
{$ENDREGION}

{$REGION 'TApiTokenCache'}
constructor TApiTokenCache.Create;
begin
  inherited Create;
  FLock := TCriticalSection.Create;
  FTokens := TDictionary<string, TEntry>.Create;
end;

destructor TApiTokenCache.Destroy;
begin
  FTokens.Free;
  FLock.Free;
  inherited;
end;

procedure TApiTokenCache.Clear;
begin
  FLock.Enter;
  try
    FTokens.Clear;
  finally
    FLock.Leave;
  end;
end;

function TApiTokenCache.AuthorizationOf(const AAuth: TApiAuth; const AClient: IHttpClient): string;

  function Grant(const AForm: string): TEntry;
  begin
    var LHeaders := THttpHeader.Create;
    try
      LHeaders.Add('Content-Type', 'application/x-www-form-urlencoded');
      LHeaders.Add('Accept', 'application/json');
      var LStream := TBytesStream.Create;
      try
        var LResp := AClient.Request('POST', AAuth.TokenUrl, LHeaders, TEncoding.UTF8.GetBytes(AForm), LStream);
        var LText := TEncoding.UTF8.GetString(LStream.Bytes, 0, LStream.Size);
        if (LResp = nil) or (LResp.StatusCode <> 200) then
        begin
          var LCode := 0;
          if LResp <> nil then
          begin
            LCode := LResp.StatusCode;
          end;

          raise EApiAuth.CreateFmt(SApiTokenFailed, [LCode, LText]);
        end;

        var LValue := TJsonBaseObject.Parse(LText);
        try
          if not (LValue is TJsonObject) or (TJsonObject(LValue).S['access_token'] = '') then
          begin
            raise EApiAuth.CreateFmt(SApiTokenNoAccess, [LText]);
          end;

          var LObj := TJsonObject(LValue);
          Result.Access := LObj.S['access_token'];
          Result.Refresh := LObj.S['refresh_token'];
          var LExpires := LObj.I['expires_in'];
          if LExpires <= 0 then
          begin
            LExpires := 300;
          end;

          Result.ExpiresAt := IncSecond(Now, LExpires);
        finally
          LValue.Free;
        end;
      finally
        LStream.Free;
      end;
    finally
      LHeaders.Free;
    end;
  end;

  function BaseForm: string;
  begin
    Result := 'client_id=' + ApiUrlEncode(AAuth.ClientId);
    if AAuth.ClientSecret <> '' then
    begin
      Result := Result + '&client_secret=' + ApiUrlEncode(AAuth.ClientSecret);
    end;

    if AAuth.Scope <> '' then
    begin
      Result := Result + '&scope=' + ApiUrlEncode(AAuth.Scope);
    end;
  end;

begin
  case AAuth.Kind of
    aakBearer:
    begin
      if AAuth.Token = '' then
      begin
        Exit('');
      end;

      Exit('Bearer ' + AAuth.Token);
    end;

    aakBasic:
    begin
      var LPair := TEncoding.UTF8.GetBytes(AAuth.Username + ':' + AAuth.Password);
      Exit('Basic ' + TNetEncoding.Base64String.EncodeBytesToString(LPair));
    end;

    aakOAuth2Password, aakOAuth2Client:
    begin
      if AAuth.TokenUrl = '' then
      begin
        raise EApiAuth.Create(SApiTokenNoUrl);
      end;
    end;
  else
    Exit('');
  end;

  var LKey := string.Join(#1, [AAuth.TokenUrl, AAuth.ClientId, AAuth.Username, AAuth.Scope, Ord(AAuth.Kind).ToString]);
  var LEntry: TEntry;
  var LHave: Boolean;
  FLock.Enter;
  try
    LHave := FTokens.TryGetValue(LKey, LEntry);
  finally
    FLock.Leave;
  end;

  if LHave and (IncSecond(Now, TOKEN_SKEW_SEC) < LEntry.ExpiresAt) then
  begin
    Exit('Bearer ' + LEntry.Access);
  end;

  var LNew: TEntry;
  var LDone := False;
  if LHave and (LEntry.Refresh <> '') then
  begin
    // 주의: 갱신이 실패하면(토큰 회전·만료) 처음부터 다시 받는다 — 사용자가 손댈 일이 아니다.
    try
      LNew := Grant('grant_type=refresh_token&refresh_token=' + ApiUrlEncode(LEntry.Refresh) + '&' + BaseForm);
      LDone := True;
    except
      on E: EApiAuth do
      begin
        LDone := False;
      end;
    end;
  end;

  if not LDone then
  begin
    if AAuth.Kind = aakOAuth2Password then
    begin
      LNew := Grant('grant_type=password&username=' + ApiUrlEncode(AAuth.Username) + '&password=' +
        ApiUrlEncode(AAuth.Password) + '&' + BaseForm);
    end
    else
    begin
      LNew := Grant('grant_type=client_credentials&' + BaseForm);
    end;
  end;

  FLock.Enter;
  try
    FTokens.AddOrSetValue(LKey, LNew);
  finally
    FLock.Leave;
  end;

  Result := 'Bearer ' + LNew.Access;
end;
{$ENDREGION}

{$REGION 'TApiRunner'}
constructor TApiRunner.Create;
begin
  inherited Create;
  // 주의: 서버당 연결 상한을 올린다 — 인자 하나짜리 생성자는 2 라 동시 요청이 그 뒤에서 몇 초씩 기다린다.
  FClient := THttpClient.Create(2, 16);
  FClient.Timeout := 30;
  FTokens := TApiTokenCache.Create;
end;

destructor TApiRunner.Destroy;
begin
  FTokens.Free;
  FClient := nil;
  inherited;
end;

function TApiRunner.GetTimeoutSec: Integer;
begin
  Result := FClient.Timeout;
end;

procedure TApiRunner.SetTimeoutSec(AValue: Integer);
begin
  FClient.Timeout := AValue;
end;

function TApiRunner.GetVerifyCert: Boolean;
begin
  Result := FClient.VerifyCert;
end;

procedure TApiRunner.SetVerifyCert(AValue: Boolean);
begin
  FClient.VerifyCert := AValue;
end;

function TApiRunner.GetFollowRedirects: Boolean;
begin
  Result := FClient.FollowRedirects;
end;

procedure TApiRunner.SetFollowRedirects(AValue: Boolean);
begin
  FClient.FollowRedirects := AValue;
end;

procedure TApiRunner.Cancel;
begin
  FClient.CancelAll;
end;

function TApiRunner.Prepare(const AItem: TApiItem; const ACollection: TApiCollection;
  const ALookup: TApiLookup; AWithAuth: Boolean): TApiPrepared;
var
  LMissing: TList<string>;

  function X(const AText: string): string;
  begin
    var LRes := ApiExpand(AText, ALookup);
    for var LName in LRes.Missing do
    begin
      if not LMissing.Contains(LName) then
      begin
        LMissing.Add(LName);
      end;
    end;

    Result := LRes.Text;
  end;

begin
  LMissing := TList<string>.Create;
  try
    Result.Method := ApiNormalizeMethod(AItem.Method);

    // URL + 쿼리
    var LUrl := X(Trim(AItem.Url));
    var LQuery := '';
    for var LPair in AItem.Query do
    begin
      if not LPair.Enabled then
      begin
        Continue;
      end;

      if LQuery <> '' then
      begin
        LQuery := LQuery + '&';
      end;

      LQuery := LQuery + ApiUrlEncode(X(LPair.Name)) + '=' + ApiUrlEncode(X(LPair.Value));
    end;

    if LQuery <> '' then
    begin
      if LUrl.Contains('?') then
      begin
        LUrl := LUrl + '&' + LQuery;
      end
      else
      begin
        LUrl := LUrl + '?' + LQuery;
      end;
    end;

    Result.Url := LUrl;

    // 헤더
    Result.Headers := nil;
    for var LPair in AItem.Headers do
    begin
      if LPair.Enabled and (Trim(LPair.Name) <> '') then
      begin
        Result.Headers := Result.Headers + [TApiKeyValue.Create(X(LPair.Name), X(LPair.Value))];
      end;
    end;

    // 본문
    Result.Body := nil;
    case AItem.Body.Kind of
      abkJson:
      begin
        Result.Body := TEncoding.UTF8.GetBytes(X(AItem.Body.Text));
        if not HasHeader(Result.Headers, 'Content-Type') then
        begin
          Result.Headers := Result.Headers + [TApiKeyValue.Create('Content-Type', 'application/json')];
        end;
      end;

      abkForm:
      begin
        var LFields: TApiKeyValues := nil;
        for var LField in AItem.Body.Fields do
        begin
          if LField.Enabled then
          begin
            LFields := LFields + [TApiKeyValue.Create(X(LField.Name), X(LField.Value))];
          end;
        end;

        Result.Body := TEncoding.UTF8.GetBytes(FormEncode(LFields));
        if not HasHeader(Result.Headers, 'Content-Type') then
        begin
          Result.Headers := Result.Headers + [TApiKeyValue.Create('Content-Type',
            'application/x-www-form-urlencoded')];
        end;
      end;

      abkRaw:
      begin
        Result.Body := TEncoding.UTF8.GetBytes(X(AItem.Body.Text));
        if (AItem.Body.ContentType <> '') and not HasHeader(Result.Headers, 'Content-Type') then
        begin
          Result.Headers := Result.Headers + [TApiKeyValue.Create('Content-Type', AItem.Body.ContentType)];
        end;
      end;
    end;

    // 추적 — 사용자가 넣은 traceparent 가 있으면 그것을 따른다.
    var LTraceParent := FindValue(Result.Headers, 'traceparent');
    Result.TraceId := ApiTraceIdOf(LTraceParent);
    if Result.TraceId = '' then
    begin
      Result.TraceId := ApiNewTraceId;
      var LSpan := Copy(ApiNewTraceId, 1, 16);
      Result.Headers := Result.Headers + [TApiKeyValue.Create('traceparent',
        '00-' + Result.TraceId + '-' + LSpan + '-01')];
    end;

    // 인증 — 사용자가 Authorization 을 직접 넣었으면 그것이 이긴다.
    if AWithAuth and not HasHeader(Result.Headers, 'Authorization') then
    begin
      var LCollAuth := Default(TApiAuth);
      if Assigned(ACollection) then
      begin
        LCollAuth := ACollection.Auth;
      end;

      var LAuth := AItem.EffectiveAuth(LCollAuth);
      LAuth.Token := X(LAuth.Token);
      LAuth.Username := X(LAuth.Username);
      LAuth.Password := X(LAuth.Password);
      LAuth.TokenUrl := X(LAuth.TokenUrl);
      LAuth.ClientId := X(LAuth.ClientId);
      LAuth.ClientSecret := X(LAuth.ClientSecret);
      LAuth.Scope := X(LAuth.Scope);
      var LValue := FTokens.AuthorizationOf(LAuth, FClient);
      if LValue <> '' then
      begin
        Result.Headers := Result.Headers + [TApiKeyValue.Create('Authorization', LValue)];
      end;
    end;

    Result.Missing := LMissing.ToArray;
  finally
    LMissing.Free;
  end;
end;

function TApiRunner.SendPrepared(const APrepared: TApiPrepared): TApiResponse;
begin
  Result := TApiResponse.Create;
  Result.Method := APrepared.Method;
  Result.Url := APrepared.Url;
  Result.TraceId := APrepared.TraceId;
  var LHeaders := THttpHeader.Create;
  var LStream := TBytesStream.Create;
  var LWatch := TStopwatch.StartNew;
  try
    for var LPair in APrepared.Headers do
    begin
      LHeaders.Add(LPair.Name, LPair.Value, True);
    end;

    try
      var LResp := FClient.Request(APrepared.Method, APrepared.Url, LHeaders, APrepared.Body, LStream);
      Result.ElapsedMs := LWatch.ElapsedMilliseconds;
      if LResp = nil then
      begin
        Result.Error := SApiNoResponse;
        Exit;
      end;

      Result.StatusCode := LResp.StatusCode;
      Result.StatusText := LResp.StatusText;
      Result.ContentType := LResp.ContentType;
      for var LPair in LResp.Header do
      begin
        Result.Headers := Result.Headers + [TApiKeyValue.Create(LPair.Name, LPair.Value)];
      end;

      Result.Body := Copy(LStream.Bytes, 0, LStream.Size);
      // 주의: 연결이 없는 응답은 서버가 보낸 것이 아니다 — 클라이언트가 연결 실패(400 «Connect failed»)·시간 초과(408)·
      //   잘못된 URL 을 그렇게 지어 알린다. 서버의 400 과 섞으면 «서버가 요청을 거절했다»로 잘못 읽힌다.
      if (LResp.Connection = nil) or (Result.StatusCode = 0) then
      begin
        Result.StatusCode := 0;
        Result.Error := LResp.StatusText;
        if Result.Error = '' then
        begin
          Result.Error := SApiNoResponse;
        end;
      end;
    except
      on E: Exception do
      begin
        Result.ElapsedMs := LWatch.ElapsedMilliseconds;
        Result.Error := E.Message;
      end;
    end;
  finally
    LStream.Free;
    LHeaders.Free;
  end;
end;

function TApiRunner.Send(const AItem: TApiItem; const ACollection: TApiCollection;
  const ALookup: TApiLookup): TApiResponse;
var
  LPrepared: TApiPrepared;
begin
  try
    LPrepared := Prepare(AItem, ACollection, ALookup);
  except
    on E: Exception do
    begin
      Result := TApiResponse.Create;
      Result.Method := AItem.Method;
      Result.Url := AItem.Url;
      Result.Error := E.Message;
      Exit;
    end;
  end;

  Result := SendPrepared(LPrepared);
end;
{$ENDREGION}

end.
