{******************************************************************************}
{                                                                              }
{       Delphi network library                                                          }
{                                                                              }
{       RS256(JWT) 검증 — OpenSSL RSA 공개키 서명 검증(외부 IdP 토큰 수용용)       }
{                                                                              }
{******************************************************************************}
unit Net.JwtRSA;

{
  RS256 JWT 검증. HS256(대칭, System.Hash)과 달리 RSA 비대칭 서명이라 OpenSSL 을 쓴다.
  외부 IdP(Auth0/Keycloak/Google/Entra)는 RS256 으로 서명하고 공개키를 JWKS(n,e)로
  노출하므로, JWK 의 modulus(n)/exponent(e)로 공개키를 구성해 EVP_DigestVerify(SHA-256)한다.

  - VerifyRS256: signing-input + 서명 + (n,e) → 유효 여부.
  - TryDecodeRS256: 토큰 전체 검증(서명 + exp) → 클레임.
  키 빌드는 OpenSSL 3.x 에서도 export 되는 legacy 경로(RSA_set0_key + EVP_PKEY_assign)를 쓴다.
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
  /// <summary>RSA 공개키 JWK 한 개(modulus n, exponent e 의 raw bytes).</summary>
  TJwkRSA = record
    Modulus: TBytes;
    Exponent: TBytes;
  end;

  /// <summary>
  ///   JWKS(JSON Web Key Set) — kid → RSA 공개키 맵. 외부 IdP 의 .well-known/jwks.json
  ///   을 파싱해 보관하며, BearerRS256 미들웨어가 토큰 헤더의 kid 로 키를 조회한다.
  ///   스레드 안전(검증은 다중 IO 스레드 동시 조회, 갱신은 가끔).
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

    /// <summary>JWKS JSON 을 파싱해 키를 교체한다(kty=RSA 만). kid 없으면 빈 문자열 키.</summary>
    procedure LoadFromJson(const AJson: string);
    /// <summary>
    ///   JWKS URL 에서 동기로 1회 fetch 해 키를 교체한다(IdP .well-known/jwks.json).
    ///   반드시 IO 스레드가 아닌 곳에서 호출(동기 HTTP). 성공 여부 반환.
    /// </summary>
    function LoadFromUrl(const AUrl: string): Boolean;
    /// <summary>
    ///   즉시 1회 fetch 후, 백그라운드 스레드가 ARefreshSec 마다 자동 갱신(키 회전 대응).
    ///   미들웨어는 캐시만 읽으므로 블로킹되지 않는다. 객체 해제 시 스레드 정리.
    /// </summary>
    procedure StartAutoRefresh(const AUrl: string; const ARefreshSec: Integer = 3600);
    /// <summary>kid 로 RSA 공개키(n,e)를 조회. kid 가 빈 문자열이고 키가 1개면 그 키 반환.</summary>
    function TryGetKey(const AKid: string; out AModulus, AExponent: TBytes): Boolean;
    /// <summary>보관 중인 키 개수.</summary>
    function Count: Integer;
  end;

const
  /// <summary>nbf 에 늘 허용하는 시계 오차(초) — JwtLeewaySec 이 이보다 작아도 nbf 는 이만큼 봐준다.</summary>
  JWT_NBF_MIN_LEEWAY_SEC = 5;

var
  /// <summary>JWT exp/nbf 검증 시 허용할 시계 오차(초). 기본 0(엄격). HS256/RS256 공용.</summary>
  JwtLeewaySec: Integer = 0;

  /// <summary>VerifyRS256 의 최소 modulus 길이(바이트). 0=비활성(기본, 호환성).
  ///   256=RSA-2048 강제, 384=RSA-3072. 위조된 약한 키 거부 옵트인.</summary>
  JwtRsaMinModulusBytes: Integer = 0;

/// <summary>JWT 헤더의 alg 값을 추출(없으면 빈 문자열). alg confusion 방어용.</summary>
function JwtAlg(const AToken: string): string;
/// <summary>페이로드의 exp/nbf 시각 유효성(JwtLeewaySec 허용). ARequireExp=True(기본)면 exp 없는 토큰 거부
///   (무기한 토큰 방지). nbf 는 없으면 통과.</summary>
function JwtTimeValid(const AClaims: TJsonObject; const ARequireExp: Boolean = True): Boolean;

/// <summary>base64url 문자열을 바이트로 디코드(JWT segment/JWK n,e 공용).</summary>
function B64UrlDecodeBytes(const AStr: string): TBytes;

/// <summary>바이트를 base64url 로 인코드(패딩 제거).</summary>
function B64UrlEncodeBytes(const ABytes: TBytes): string;

/// <summary>
///   RSA 개인키(PEM)로 signing-input 을 SHA-256 RS256 서명한다(서명 bytes 반환).
/// </summary>
function SignRS256(const ASigningInput, APrivateKeyPem: string): TBytes;

/// <summary>
///   RSA 개인키(PEM)로 RS256 JWT 를 발급한다(alg=RS256). AExpiresInSec&gt;0 이면 exp 부여.
/// </summary>
function EncodeRS256(const AClaims: TJsonObject; const APrivateKeyPem: string;
  const AExpiresInSec: Integer = 0; const AKid: string = ''): string;

/// <summary>
///   RS256 서명 검증. RSA 공개키(modulus n, exponent e 의 raw bytes)로
///   signing-input("header.payload")의 SHA-256 서명을 확인한다.
/// </summary>
/// <param name="ASigningInput">"base64url(header).base64url(payload)"</param>
/// <param name="ASignature">서명 raw bytes(base64url 디코드된 3번째 세그먼트)</param>
/// <param name="AModulus">RSA modulus n (raw bytes)</param>
/// <param name="AExponent">RSA public exponent e (raw bytes, 보통 0x010001)</param>
/// <remarks>같은 (n, e) 로 거듭 부르면 지어 둔 공개키를 다시 쓴다(최대 64개).</remarks>
function VerifyRS256(const ASigningInput: string; const ASignature, AModulus, AExponent: TBytes): Boolean;

/// <summary>VerifyRS256 이 붙들어 둔 공개키 수(진단용). 같은 (n, e) 는 한 번만 짓는다.</summary>
function JwtRsaCachedKeyCount: Integer;

/// <summary>RS256 JWT 검증(서명 + exp + iss/aud). 성공 시 페이로드 클레임 반환(호출자 Free).
///   AExpectedIss 빈 값 = iss 검증 안 함. AExpectedAud 빈 값 = aud 검증 안 함.
///   audience confusion(다른 RP 용 토큰 재사용) 방어.</summary>
function TryDecodeRS256Ex(const AToken: string; const AModulus, AExponent: TBytes;
  const AExpectedIss, AExpectedAud: string; out AClaims: TJsonObject): Boolean; overload;

/// <summary>
///   RS256 JWT 전체 검증(서명 + exp). 성공 시 페이로드 클레임 반환(호출자가 Free).
/// </summary>
function TryDecodeRS256(const AToken: string; const AModulus, AExponent: TBytes;
  out AClaims: TJsonObject): Boolean;

implementation

{$REGION 'uses'}
uses
  System.Math,

  Net.OpenSSL,
  Net.HttpClient,
  Net.TextDecode;
{$ENDREGION}

const
  EVP_PKEY_RSA = 6;   // openssl/evp.h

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
var
  LBio, LPkey, LCtx: Pointer;
  LPemBytes, LInput: TBytes;
  LSigLen: NativeUInt;
begin
  Result := nil;

  TSSLTools.LoadSSL;
  if not Assigned(EVP_DigestSignInit) or not Assigned(PEM_read_bio_PrivateKey) then
    Exit;

  // PEM → BIO → EVP_PKEY(개인키)
  LPemBytes := TEncoding.UTF8.GetBytes(APrivateKeyPem);
  LBio := BIO_new_mem_buf(@LPemBytes[0], Length(LPemBytes));
  if (LBio = nil) then Exit;
  try
    LPkey := PEM_read_bio_PrivateKey(LBio, nil, nil, nil);
    if (LPkey = nil) then Exit;
    try
      LCtx := EVP_MD_CTX_new;
      if (LCtx = nil) then Exit;
      try
        if (EVP_DigestSignInit(LCtx, nil, EVP_sha256, nil, LPkey) <> 1) then Exit;

        LInput := TEncoding.UTF8.GetBytes(ASigningInput);
        if (EVP_DigestUpdate(LCtx, @LInput[0], Length(LInput)) <> 1) then Exit;

        // 1차: 서명 길이 조회 → 버퍼 할당 → 2차: 실제 서명
        LSigLen := 0;
        if (EVP_DigestSignFinal(LCtx, nil, LSigLen) <> 1) or (LSigLen = 0) then Exit;
        SetLength(Result, LSigLen);
        if (EVP_DigestSignFinal(LCtx, @Result[0], LSigLen) <> 1) then
        begin
          Result := nil;
          Exit;
        end;
        SetLength(Result, LSigLen);
      finally
        EVP_MD_CTX_free(LCtx);
      end;
    finally
      EVP_PKEY_free(LPkey);
    end;
  finally
    BIO_free(LBio);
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
var
  LClient: IHttpClient;
  LResp: IHttpClientResponse;
  LStream: TStringStream;
begin
  Result := False;
  LClient := THttpClient.Create(2);
  LStream := TStringStream.Create('', TEncoding.UTF8);
  try
    LResp := LClient.Get(AUrl, LStream);
    if (LResp <> nil) and (LResp.StatusCode = 200) then
    begin
      LoadFromJson(LStream.DataString);
      Result := True;
    end;
  finally
    LStream.Free;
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

// (n, e) → EVP_PKEY. 실패하면 nil.
function _BuildRsaPkey(const AModulus, AExponent: TBytes): PEVP_PKEY;
var
  LBnN, LBnE, LRsa: Pointer;
begin
  Result := nil;
  LBnN := BN_bin2bn(@AModulus[0], Length(AModulus), nil);
  LBnE := BN_bin2bn(@AExponent[0], Length(AExponent), nil);
  if (LBnN = nil) or (LBnE = nil) then
  begin
    if (LBnN <> nil) then BN_free(LBnN);
    if (LBnE <> nil) then BN_free(LBnE);
    Exit;
  end;

  // RSA 공개키 구성. set0_key 성공 시 RSA 가 n,e 소유권 인수.
  LRsa := RSA_new;
  if (LRsa = nil) or (RSA_set0_key(LRsa, LBnN, LBnE, nil) <> 1) then
  begin
    BN_free(LBnN);
    BN_free(LBnE);
    Exit;   // RSA leak 은 비정상(OOM) 경로뿐
  end;

  // EVP_PKEY 로 래핑. assign 은 성공 시에만 소유권 이전 → 실패 시 RSA(=n,e 포함)를 직접 해제.
  Result := EVP_PKEY_new;
  if (Result = nil) then
  begin
    RSA_free(LRsa);
    Exit;
  end;
  if (EVP_PKEY_assign(Result, EVP_PKEY_RSA, LRsa) <> 1) then
  begin
    RSA_free(LRsa);
    EVP_PKEY_free(Result);
    Result := nil;
  end;
end;

// 같은 JWK 로 거듭 검증할 때 BIGNUM·RSA·EVP_PKEY 를 매번 짓지 않게 키를 붙들어 둔다.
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

    Result := _BuildRsaPkey(AModulus, AExponent);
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
  LCtx: Pointer;
  LInput: TBytes;
begin
  Result := False;

  if (Length(ASignature) = 0) or (Length(AModulus) = 0) or (Length(AExponent) = 0) then
    Exit;

  // 약한 키 거부: JwtRsaMinModulusBytes>0 이면 modulus 가 그 이상이어야 함(예: 256B=2048bit).
  // 기본 0 = 호환성 유지. 다중 IdP/멀티테넌트 환경에서 위조 위험 차단용 옵트인.
  if (JwtRsaMinModulusBytes > 0) and (Length(AModulus) < JwtRsaMinModulusBytes) then
    Exit;

  // crypto DLL 로드 보장(평문 HTTP 서버라 TLS 미사용이어도 필요)
  TSSLTools.LoadSSL;
  if not Assigned(EVP_DigestVerifyInit) or not Assigned(RSA_set0_key) then
    Exit;

  LPkey := _AcquireRsaPkey(AModulus, AExponent, LTemporary);
  if (LPkey = nil) then
    Exit;

  LCtx := EVP_MD_CTX_new;
  if (LCtx = nil) then
  begin
    if LTemporary then EVP_PKEY_free(LPkey);
    Exit;
  end;

  try
    if (EVP_DigestVerifyInit(LCtx, nil, EVP_sha256, nil, LPkey) <> 1) then Exit;

    LInput := TEncoding.UTF8.GetBytes(ASigningInput);
    if (EVP_DigestUpdate(LCtx, @LInput[0], Length(LInput)) <> 1) then Exit;

    Result := (EVP_DigestVerifyFinal(LCtx, @ASignature[0], Length(ASignature)) = 1);
  finally
    EVP_MD_CTX_free(LCtx);
    if LTemporary then
      EVP_PKEY_free(LPkey);   // RSA 도 함께 해제(assign 했으므로)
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
  GRsaKeyLock := TCriticalSection.Create;
  GRsaKeys := TDictionary<string, PEVP_PKEY>.Create;

finalization
  // 주의: 든 키는 풀지 않는다 — 종료 순서상 OpenSSL 정리가 먼저 끝났을 수 있다. 메모리는 프로세스와 함께 돌아간다.
  FreeAndNil(GRsaKeys);
  FreeAndNil(GRsaKeyLock);

end.