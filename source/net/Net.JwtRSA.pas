{******************************************************************************}
{                                                                              }
{       Delphi network library                                                          }
{                                                                              }
{       RS256 (JWT) verification: OpenSSL RSA public key signature verification (for accepting external IdP tokens)       }
{                                                                              }
{******************************************************************************}
unit Net.JwtRSA;

{
  RS256 JWT verification. Unlike HS256 (symmetric, System.Hash), it is an RSA asymmetric signature, so OpenSSL is used.
  External IdPs (Auth0/Keycloak/Google/Entra) sign with RS256 and expose public keys as JWKS (n,e), so the public key
  is built from the modulus (n) and exponent (e) of the JWK for verification (Net.OpenSSL.Crypto).

  - VerifyRS256: signing-input + signature + (n,e) → whether valid.
  - TryDecodeRS256: verifies the whole token (signature + exp) → claims.
}

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.Json,
  System.JsonHelpers,
  System.DateUtils,
  System.NetEncoding,
  System.SyncObjs,
  System.Generics.Collections;
{$ENDREGION}

type
  /// <summary>One RSA public key JWK (raw bytes of modulus n and exponent e).</summary>
  TJwkRSA = record
    Modulus: TBytes;
    Exponent: TBytes;
  end;

  /// <summary>
  ///   JWKS (JSON Web Key Set): map of kid → RSA public key. Parses and keeps an external IdP's .well-known/jwks.json,
  ///   and the BearerRS256 middleware looks up a key by the kid of the token header.
  ///   Thread safe (verification is looked up by several IO threads at once; renewal is occasional).
  /// </summary>
  TJwks = class
  private
    FKeys: TDictionary<string, TJwkRSA>;
    FLock: TCriticalSection;
    FUrl: string;
    FShutdown: Integer;
    FRefreshThread: TThread;
  public
    constructor Create;
    destructor Destroy; override;

    /// <summary>Parses JWKS JSON and replaces the keys (kty=RSA only). A key without kid has an empty string key.</summary>
    procedure LoadFromJson(const AJson: string);
    /// <summary>
    ///   Fetches synchronously once from the JWKS URL and replaces the keys (IdP .well-known/jwks.json).
    ///   Must be called from somewhere other than an IO thread (synchronous HTTP). Returns whether it succeeded.
    /// </summary>
    function LoadFromUrl(const AUrl: string): Boolean;
    /// <summary>
    ///   Fetches once immediately, then a background thread renews automatically every ARefreshSec (handles key
    ///   rotation). Middleware only reads the cache, so it does not block. The thread is cleaned up when the object is
    ///   freed.
    /// </summary>
    procedure StartAutoRefresh(const AUrl: string; const ARefreshSec: Integer = 3600);
    /// <summary>Looks up an RSA public key (n,e) by kid. If kid is an empty string and there is one key, returns that key.</summary>
    function TryGetKey(const AKid: string; out AModulus, AExponent: TBytes): Boolean;
    /// <summary>Number of keys kept.</summary>
    function Count: Integer;
  end;

const
  /// <summary>Clock skew (seconds) always allowed for nbf: even if JwtLeewaySec is smaller, nbf is given this much.</summary>
  JWT_NBF_MIN_LEEWAY_SEC = 5;

var
  /// <summary>Clock skew (seconds) allowed when verifying JWT exp/nbf. Default 0 (strict). Shared by HS256/RS256.</summary>
  JwtLeewaySec: Integer = 0;

  /// <summary>Minimum modulus length (bytes) of VerifyRS256. 0=disabled (default, compatibility).
  ///   256=enforce RSA-2048, 384=RSA-3072. Opt-in rejection of forged weak keys.</summary>
  JwtRsaMinModulusBytes: Integer = 0;

/// <summary>Extracts the alg value of a JWT header (empty string if none). For alg confusion defense.</summary>
function JwtAlg(const AToken: string): string;
/// <summary>Time validity of the payload's exp/nbf (JwtLeewaySec allowed). With ARequireExp=True (default), tokens
///   without exp are rejected (prevents tokens that never expire). A missing nbf passes.</summary>
function JwtTimeValid(const AClaims: TJsonObject; const ARequireExp: Boolean = True): Boolean;

/// <summary>Decodes a base64url string into bytes (shared by JWT segments and JWK n,e).</summary>
function B64UrlDecodeBytes(const AStr: string): TBytes;

/// <summary>Encodes bytes as base64url (padding removed).</summary>
function B64UrlEncodeBytes(const ABytes: TBytes): string;

/// <summary>
///   Signs the signing-input with an RSA private key (PEM) using SHA-256 RS256 (returns the signature bytes).
/// </summary>
function SignRS256(const ASigningInput, APrivateKeyPem: string): TBytes;

/// <summary>
///   Issues an RS256 JWT with an RSA private key (PEM) (alg=RS256). Adds exp if AExpiresInSec&gt;0.
/// </summary>
function EncodeRS256(const AClaims: TJsonObject; const APrivateKeyPem: string;
  const AExpiresInSec: Integer = 0; const AKid: string = ''): string;

/// <summary>
///   RS256 signature verification. Checks the SHA-256 signature of the signing-input ("header.payload") with an RSA
///   public key (raw bytes of modulus n and exponent e).
/// </summary>
/// <param name="ASigningInput">"base64url(header).base64url(payload)"</param>
/// <param name="ASignature">Raw signature bytes (the base64url-decoded 3rd segment)</param>
/// <param name="AModulus">RSA modulus n (raw bytes)</param>
/// <param name="AExponent">RSA public exponent e (raw bytes, usually 0x010001)</param>
/// <remarks>Repeated calls with the same (n, e) reuse the built public key (up to 64).</remarks>
function VerifyRS256(const ASigningInput: string; const ASignature, AModulus, AExponent: TBytes): Boolean;

/// <summary>Number of public keys VerifyRS256 is holding (for diagnostics). The same (n, e) is built only once.</summary>
function JwtRsaCachedKeyCount: Integer;

/// <summary>Verifies an RS256 JWT (signature + exp + iss/aud). Returns the payload claims on success (the caller frees them).
///   Empty AExpectedIss = iss not verified. Empty AExpectedAud = aud not verified.
///   Defends against audience confusion (reuse of a token meant for another RP).</summary>
function TryDecodeRS256Ex(const AToken: string; const AModulus, AExponent: TBytes;
  const AExpectedIss, AExpectedAud: string; out AClaims: TJsonObject): Boolean; overload;

/// <summary>
///   Full RS256 JWT verification (signature + exp). Returns the payload claims on success (the caller frees them).
/// </summary>
function TryDecodeRS256(const AToken: string; const AModulus, AExponent: TBytes;
  out AClaims: TJsonObject): Boolean;

implementation

{$REGION 'uses'}
uses
  System.Math,

  Net.Http.Client,
  Net.Http.Client.Tls,
  Net.OpenSSL.Crypto,
  Net.TextDecode;
{$ENDREGION}

function B64UrlDecodeBytes(const AStr: string): TBytes;
var
  LStr: string;
begin
  LStr := AStr.Replace('-', '+', [rfReplaceAll]).Replace('_', '/', [rfReplaceAll]);
  case Length(LStr) mod 4 of
    2: LStr := LStr + '==';
    3: LStr := LStr + '=';
  end;
  Result := TNetEncoding.Base64String.DecodeStringToBytes(LStr);
end;

function JwtAlg(const AToken: string): string;
var
  LParts: TArray<string>;
  LHeader: TJsonObject;
  LDecoded: string;
begin
  Result := '';
  LParts := AToken.Split(['.']);
  if (Length(LParts) < 1) or (LParts[0] = '') then Exit;

  // B64UrlDecodeBytes/UTF8 디코드/JSON 파싱이 잘못된 토큰에 대해 예외를 던질 수 있다.
  // 호출자(SameText(JwtAlg(...), 'HS256') 등)가 alg confusion 검사를 통과시킬 수 있도록
  // 모든 실패는 빈 문자열로 일관 반환(예외 전파로 인증 미들웨어가 깨지지 않게).
  try
    LDecoded := TEncoding.UTF8.GetString(B64UrlDecodeBytes(LParts[0]));
    LHeader := TJsonHelper.TryParseObj(LDecoded);
  except
    Exit;
  end;
  if (LHeader <> nil) then
  try
    try
      Result := LHeader.Str('alg');
    except
      Result := '';
    end;
  finally
    LHeader.Free;
  end;
end;

{ 주의: RTL 의 "is TJSONNumber" 대응 — System.Json 은 정수·롱·실수를 따로 센다.
  L[] 는 문자열 "123" 도 숫자로 받아 주므로, 형식이 틀린 토큰을 거르려면
  타입을 <b>엄격히</b> 봐야 한다. }
function IsJsonNumber(const AObj: TJsonObject; const AKey: string): Boolean;
begin
  Result := AObj.Contains(AKey) and (AObj.Types[AKey] in [jdtInt, jdtLong, jdtULong, jdtFloat]);
end;

function JwtTimeValid(const AClaims: TJsonObject; const ARequireExp: Boolean): Boolean;
var
  LNow: Int64;
begin
  LNow := DateTimeToUnix(Now, False);

  // exp: 만료(leeway 만큼 관대)
  // 주의: "is TJSONNumber" 대응 — System.Json 은 정수·롱·실수를 따로 센다. 문자열 "123" 을
  //   숫자로 받아 주면 형식이 틀린 토큰이 통과하므로 타입을 엄격히 본다.
  if not IsJsonNumber(AClaims, 'exp') then
  begin
    // exp 부재 토큰은 무기한 → 기본적으로 거부(secure-by-default). OAuth 발급 토큰은 항상 exp 보유.
    if ARequireExp then Exit(False);
  end
  else if (LNow - JwtLeewaySec >= AClaims.L['exp']) then
    Exit(False);

  // nbf: 아직 유효 전(leeway 만큼 관대)
  // 주의: nbf 는 JwtLeewaySec 이 0 이어도 JWT_NBF_MIN_LEEWAY_SEC 만큼은 봐준다. IdP 는 nbf=iat=발급 시각으로
  //   찍으므로, 발급자 시계가 1초 미만만 앞서도 방금 받은 토큰이 초 경계에 따라 들쭉날쭉 거부된다
  //   (mock-oauth2-server 와 0.2초 차이에서 id_token 넷 중 하나). 만료(exp)는 그대로 엄격하다.
  if IsJsonNumber(AClaims, 'nbf') and (LNow + Max(JwtLeewaySec, JWT_NBF_MIN_LEEWAY_SEC) < AClaims.L['nbf']) then
    Exit(False);

  Result := True;
end;


function B64UrlEncodeBytes(const ABytes: TBytes): string;
begin
  Result := TNetEncoding.Base64String.EncodeBytesToString(ABytes);
  Result := Result.Replace('+', '-', [rfReplaceAll]).Replace('/', '_', [rfReplaceAll]).Replace('=', '', [rfReplaceAll]);
end;

function SignRS256(const ASigningInput, APrivateKeyPem: string): TBytes;
begin
  Result := nil;
  var Key := TOpenSSLCrypto.PemToPrivateKey(APrivateKeyPem);
  if Key = nil then
    Exit;
  try
    try
      Result := TOpenSSLCrypto.SignRS256(Key, TEncoding.UTF8.GetBytes(ASigningInput));
    except
      { a key of another kind }
      on EOpenSSLCrypto do
        Result := nil;
    end;
  finally
    TOpenSSLCrypto.FreeKey(Key);
  end;
end;

function EncodeRS256(const AClaims: TJsonObject; const APrivateKeyPem: string;
  const AExpiresInSec: Integer; const AKid: string): string;
var
  LHeader, LPayload: TJsonObject;
  LSigningInput: string;
  LSig: TBytes;
begin
  LHeader := TJsonObject.Create;
  LPayload := AClaims.Clone;
  try
    LHeader.S['alg'] := 'RS256';
    LHeader.S['typ'] := 'JWT';
    // 키를 교체하는 동안 검증 쪽이 어느 공개키로 볼지 고르게 한다(JWKS 의 kid).
    if (AKid <> '') then
      LHeader.S['kid'] := AKid;

    if (AExpiresInSec > 0) then
    begin
      { 같은 키에 다시 넣으면 덮어쓴다 — RTL 처럼 먼저 떼어낼 필요가 없다. }
      LPayload.L['exp'] := DateTimeToUnix(Now, False) + AExpiresInSec;
    end;

    LSigningInput :=
      B64UrlEncodeBytes(TEncoding.UTF8.GetBytes(LHeader.ToJSON)) + '.' +
      B64UrlEncodeBytes(TEncoding.UTF8.GetBytes(LPayload.ToJSON));

    LSig := SignRS256(LSigningInput, APrivateKeyPem);
    if (Length(LSig) = 0) then
      Exit('');

    Result := LSigningInput + '.' + B64UrlEncodeBytes(LSig);
  finally
    LHeader.Free;
    LPayload.Free;
  end;
end;

{ TJwks }

var
  { 갱신 스레드가 도는 것들 — 프로그램이 끝날 때 해제되지 않은 채 남아 있으면 그 스레드를 멈춘다 }
  GRefreshLock: TCriticalSection;
  GRefreshing: TList<TJwks>;

constructor TJwks.Create;
begin
  inherited Create;
  FKeys := TDictionary<string, TJwkRSA>.Create;
  FLock := TCriticalSection.Create;
end;

destructor TJwks.Destroy;
begin
  AtomicExchange(FShutdown, 1);
  if (FRefreshThread <> nil) then
  begin
    GRefreshLock.Enter;
    GRefreshing.Remove(Self);
    GRefreshLock.Leave;
    FRefreshThread.WaitFor;
    FRefreshThread.Free;
  end;
  FLock.Free;
  FKeys.Free;
  inherited Destroy;
end;

procedure TJwks.LoadFromJson(const AJson: string);
var
  LRoot: TJsonObject;
  LKeys: TJsonArray;
  LKey: TJsonObject;
  LKid: string;
  LJwk: TJwkRSA;
  I: Integer;
begin
  LRoot := TJsonHelper.TryParseObj(AJson);
  if (LRoot = nil) then Exit;

  try
    LKeys := LRoot.PathArr('keys');
    if (LKeys = nil) then Exit;

    FLock.Enter;
    try
      FKeys.Clear;
      for I := 0 to LKeys.Count - 1 do
      begin
        if (LKeys.Types[I] <> jdtObject) then Continue;
        LKey := LKeys.O[I];
        // RSA 키만 처리
        if not SameText(LKey.S['kty'], 'RSA') then Continue;

        LJwk.Modulus := B64UrlDecodeBytes(LKey.S['n']);
        LJwk.Exponent := B64UrlDecodeBytes(LKey.S['e']);
        if (Length(LJwk.Modulus) = 0) or (Length(LJwk.Exponent) = 0) then Continue;

        LKid := LKey.S['kid'];
        FKeys.AddOrSetValue(LKid, LJwk);
      end;
    finally
      FLock.Leave;
    end;
  finally
    LRoot.Free;
  end;
end;

function TJwks.LoadFromUrl(const AUrl: string): Boolean;
begin
  var Client := THttpClient.Create;
  try
    if not Assigned(Client.TlsFactory) then
      Client.TlsFactory := OpenSslTls;
    var Answer := Client.Get(AUrl);
    Result := Answer.StatusCode = 200;
    if Result then
      LoadFromJson(Answer.Text);
  finally
    Client.Free;
  end;
end;

procedure TJwks.StartAutoRefresh(const AUrl: string; const ARefreshSec: Integer);
var
  LSec: Integer;
begin
  // 두 번 호출 시 첫 스레드 영구 누수 — 한 번만 시작하도록 가드.
  if (FRefreshThread <> nil) then Exit;
  FUrl := AUrl;
  LSec := ARefreshSec;
  if (LSec <= 0) then
    LSec := 3600;

  LoadFromUrl(AUrl);   // 즉시 1회(호출 컨텍스트 = IO 스레드 아님)

  FRefreshThread := TThread.CreateAnonymousThread(
    procedure
    var
      I: Integer;
    begin
      while (AtomicCmpExchange(FShutdown, 0, 0) = 0) do
      begin
        // 종료에 빠르게 반응하도록 100ms 단위로 분할 대기
        for I := 0 to LSec * 10 - 1 do
        begin
          if (AtomicCmpExchange(FShutdown, 0, 0) <> 0) then Break;
          Sleep(100);
        end;
        if (AtomicCmpExchange(FShutdown, 0, 0) <> 0) then Break;

        try
          LoadFromUrl(FUrl);   // 실패해도 기존 캐시 유지(다음 주기 재시도)
        except
        end;
      end;
    end);
  FRefreshThread.FreeOnTerminate := False;
  FRefreshThread.Start;

  GRefreshLock.Enter;
  GRefreshing.Add(Self);
  GRefreshLock.Leave;
end;

{ 받는 중인 것은 연결 제한까지 걸릴 수 있으므로 오래 기다리지 않는다 }
procedure StopRefreshing;
begin
  GRefreshLock.Enter;
  try
    for var Keys in GRefreshing do
      AtomicExchange(Keys.FShutdown, 1);

    var GiveUpAt := TThread.GetTickCount64 + 1000;
    for var Keys in GRefreshing do
    begin
      while not Keys.FRefreshThread.Finished and (TThread.GetTickCount64 < GiveUpAt) do
        Sleep(1);
    end;
  finally
    GRefreshLock.Leave;
  end;
end;

function TJwks.TryGetKey(const AKid: string; out AModulus, AExponent: TBytes): Boolean;
var
  LJwk: TJwkRSA;
  LPair: TPair<string, TJwkRSA>;
begin
  Result := False;
  AModulus := nil;
  AExponent := nil;

  FLock.Enter;
  try
    if FKeys.TryGetValue(AKid, LJwk) then
      Result := True
    // kid 미지정인데 키가 1개뿐이면 그 키 사용(단일 키 IdP 편의)
    else if (AKid = '') and (FKeys.Count = 1) then
    begin
      for LPair in FKeys do
      begin
        LJwk := LPair.Value;
        Result := True;
        Break;
      end;
    end;

    if Result then
    begin
      AModulus := LJwk.Modulus;
      AExponent := LJwk.Exponent;
    end;
  finally
    FLock.Leave;
  end;
end;

function TJwks.Count: Integer;
begin
  FLock.Enter;
  try
    Result := FKeys.Count;
  finally
    FLock.Leave;
  end;
end;

const
  RSA_KEY_CACHE_MAX = 64;

var
  GRsaKeyLock: TCriticalSection;
  GRsaKeys: TDictionary<string, PEVP_PKEY>;

// 같은 JWK 로 거듭 검증할 때 EVP_PKEY 를 매번 짓지 않게 키를 붙들어 둔다.
// 주의: 캐시에 든 키는 <b>해제하지 않는다</b> — 다른 스레드가 검증에 쓰는 중일 수 있고 참조 카운트 API 를
//   들이지 않았다. 그래서 RSA_KEY_CACHE_MAX 를 넘으면 더 넣지 않고 그 호출만 임시 키를 쓴다. 공개키 몇십 개라
//   프로세스 수명 동안 붙들어도 작다. EVP_PKEY 하나를 여러 스레드가 검증에 함께 쓰는 것은 OpenSSL 1.1 이상에서 안전하다.
function _AcquireRsaPkey(const AModulus, AExponent: TBytes; out ATemporary: Boolean): PEVP_PKEY;
var
  LKey: string;
begin
  ATemporary := False;
  LKey := TNetEncoding.Base64String.EncodeBytesToString(AModulus) + '.' +
    TNetEncoding.Base64String.EncodeBytesToString(AExponent);
  GRsaKeyLock.Enter;
  try
    if GRsaKeys.TryGetValue(LKey, Result) then
    begin
      Exit;
    end;

    Result := TOpenSSLCrypto.BuildRsaPublic(AModulus, AExponent);
    if (Result = nil) then
    begin
      Exit;
    end;

    if (GRsaKeys.Count < RSA_KEY_CACHE_MAX) then
    begin
      GRsaKeys.Add(LKey, Result);
    end
    else
    begin
      ATemporary := True;
    end;
  finally
    GRsaKeyLock.Leave;
  end;
end;

function JwtRsaCachedKeyCount: Integer;
begin
  GRsaKeyLock.Enter;
  try
    Result := GRsaKeys.Count;
  finally
    GRsaKeyLock.Leave;
  end;
end;

function VerifyRS256(const ASigningInput: string; const ASignature, AModulus, AExponent: TBytes): Boolean;
var
  LPkey: PEVP_PKEY;
  LTemporary: Boolean;
begin
  Result := False;

  if (Length(ASignature) = 0) or (Length(AModulus) = 0) or (Length(AExponent) = 0) then
    Exit;

  // 약한 키 거부: JwtRsaMinModulusBytes>0 이면 modulus 가 그 이상이어야 함(예: 256B=2048bit).
  // 기본 0 = 호환성 유지. 다중 IdP/멀티테넌트 환경에서 위조 위험 차단용 옵트인.
  if (JwtRsaMinModulusBytes > 0) and (Length(AModulus) < JwtRsaMinModulusBytes) then
    Exit;

  LPkey := _AcquireRsaPkey(AModulus, AExponent, LTemporary);
  if (LPkey = nil) then
    Exit;
  try
    Result := TOpenSSLCrypto.VerifyRS256(LPkey, TEncoding.UTF8.GetBytes(ASigningInput), ASignature);
  finally
    if LTemporary then
      TOpenSSLCrypto.FreeKey(LPkey);
  end;
end;

function TryDecodeRS256(const AToken: string; const AModulus, AExponent: TBytes;
  out AClaims: TJsonObject): Boolean;
begin
  Result := TryDecodeRS256Ex(AToken, AModulus, AExponent, '', '', AClaims);
end;

function TryDecodeRS256Ex(const AToken: string; const AModulus, AExponent: TBytes;
  const AExpectedIss, AExpectedAud: string; out AClaims: TJsonObject): Boolean;

  { aud 는 문자열 하나이거나 문자열 배열이다(RFC 7519 §4.1.3). }
  function AudMatches(const AObj: TJsonObject): Boolean;
  var
    LArr: TJsonArray;
    I: Integer;
  begin
    Result := False;
    if not AObj.Contains('aud') then Exit;

    if (AObj.Types['aud'] = jdtString) then
      Result := SameStr(AObj.S['aud'], AExpectedAud)
    else if (AObj.Types['aud'] = jdtArray) then
    begin
      LArr := AObj.A['aud'];
      for I := 0 to LArr.Count - 1 do
        if (LArr.Types[I] = jdtString) and SameStr(LArr.S[I], AExpectedAud) then
          Exit(True);
    end;
  end;

var
  LParts: TArray<string>;
  LSigningInput: string;
  LObj: TJsonObject;
  LIss: string;
  LPayload: string;
begin
  AClaims := nil;

  LParts := AToken.Split(['.']);
  if (Length(LParts) <> 3) then Exit(False);

  // alg confusion 방어: 헤더 alg 가 RS256 이 아니면(none/HS256 등) 거부
  if not SameText(JwtAlg(AToken), 'RS256') then Exit(False);

  LSigningInput := LParts[0] + '.' + LParts[1];
  if not VerifyRS256(LSigningInput, B64UrlDecodeBytes(LParts[2]), AModulus, AExponent) then
    Exit(False);

  // 주의: 잘못된 UTF-8 페이로드는 거부한다 — 엄격 디코드의 예외가 Try 밖으로 새지 않게.
  if not TryUtf8Decode(B64UrlDecodeBytes(LParts[1]), LPayload) then Exit(False);
  LObj := TJsonHelper.TryParseObj(LPayload);
  if (LObj = nil) then Exit(False);

  // exp/nbf 검증(leeway 적용)
  if not JwtTimeValid(LObj) then
  begin
    LObj.Free;
    Exit(False);
  end;

  // iss 검증 — 발급자 신뢰 경계 강제.
  if (AExpectedIss <> '') then
  begin
    LIss := LObj.Str('iss');
    if not SameStr(LIss, AExpectedIss) then
    begin
      LObj.Free;
      Exit(False);
    end;
  end;

  // aud 검증 — 다른 RP 용 토큰 재사용(audience confusion) 차단. RFC 7519 §4.1.3.
  if (AExpectedAud <> '') then
  begin
    if not AudMatches(LObj) then
    begin
      LObj.Free;
      Exit(False);
    end;
  end;

  AClaims := LObj;
  Result := True;
end;

initialization
  GRefreshLock := TCriticalSection.Create;
  GRefreshing := TList<TJwks>.Create;
  GRsaKeyLock := TCriticalSection.Create;
  GRsaKeys := TDictionary<string, PEVP_PKEY>.Create;

finalization
  // 잠금과 목록은 남겨 둔다: 다른 유닛이 자기 TJwks 를 이보다 늦게 해제할 수 있다
  StopRefreshing;
  // 주의: 든 키는 풀지 않는다 — 종료 순서상 OpenSSL 정리가 먼저 끝났을 수 있다. 메모리는 프로세스와 함께 돌아간다.
  FreeAndNil(GRsaKeys);
  FreeAndNil(GRsaKeyLock);

end.