{******************************************************************************}
{                                                                              }
{       JWT ES256 — ECDSA P-256 서명/검증 (alg=ES256)                           }
{                                                                              }
{******************************************************************************}
unit Net.JwtES256;

(*
  ES256(JWT) 발급/검증. RFC 7518 §3.4 — ECDSA P-256 + SHA-256.
  서명 raw = R(32) || S(32) = 64 byte (DER 아닌 raw concatenation).

  사용:
    var Key := TOpenSSLCrypto.GenerateP256Key;
    try
      var Tok := EncodeES256(JO('{"sub":"u1"}'), Key, 3600);
      if TryDecodeES256(Tok, Key, Claims) then ...
    finally
      TOpenSSLCrypto.FreeKey(Key);
    end;

  외부 IdP 가 ES256 으로 서명한 토큰 검증도 지원 — JWKS 의 x/y(base64url, 32B each) → EVP_PKEY.
*)

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.Json,
  System.JsonHelpers,
  System.NetEncoding,
  System.Hash,
  System.DateUtils,

  Net.OpenSSL,
  Net.OpenSSL.Crypto;
{$ENDREGION}

type
  /// <summary>ES256/ES384/ES512 JWT 모듈의 예외 타입.</summary>
  EJwtES256 = class(Exception);

/// <summary>ES256 JWT 발급(alg=ES256).</summary>
/// <param name="AClaims">클레임 객체(호출자 소유)</param>
/// <param name="APKey">EC P-256 개인키</param>
/// <param name="AExpiresInSec">>0 이면 exp 자동 부여</param>
function EncodeES256(const AClaims: TJsonObject; const APKey: PEVP_PKEY;
  const AExpiresInSec: Integer = 0): string;

/// <summary>ES256 서명 raw(64B = R||S).</summary>
function SignES256Jwt(const ASigningInput: string; const APKey: PEVP_PKEY): TBytes;

/// <summary>ES256 JWT 검증(서명 + exp(필수)·nbf). exp 없는 토큰은 거부한다.</summary>
/// <param name="AToken">JWT 토큰 문자열</param>
/// <param name="APKey">검증용 EC P-256 키(공개키 포함)</param>
/// <param name="AClaims">성공 시 클레임(호출자 Free). 실패 시 nil.</param>
function TryDecodeES256(const AToken: string; const APKey: PEVP_PKEY;
  out AClaims: TJsonObject): Boolean;

/// <summary>iss/aud 추가 검증. aud 는 문자열이나 문자열 배열(RFC 7519)이다.</summary>
function TryDecodeES256Ex(const AToken: string; const APKey: PEVP_PKEY;
  const AExpectedIssuer, AExpectedAudience: string;
  out AClaims: TJsonObject): Boolean;

// ES384 (P-384 + SHA-384)
/// <summary>ES384(P-384 + SHA-384) JWT 를 발급한다. AExpiresInSec 가 0보다 크면 exp 를 자동으로 붙인다.</summary>
function EncodeES384(const AClaims: TJsonObject; const APKey: PEVP_PKEY;
  const AExpiresInSec: Integer = 0): string;
/// <summary>ES384 JWT 의 서명과 exp 를 검증한다. 성공하면 클레임을 AClaims 로 돌려준다(호출자 소유).</summary>
function TryDecodeES384(const AToken: string; const APKey: PEVP_PKEY;
  out AClaims: TJsonObject): Boolean;

// ES512 (P-521 + SHA-512)
/// <summary>ES512(P-521 + SHA-512) JWT 를 발급한다. AExpiresInSec 가 0보다 크면 exp 를 자동으로 붙인다.</summary>
function EncodeES512(const AClaims: TJsonObject; const APKey: PEVP_PKEY;
  const AExpiresInSec: Integer = 0): string;
/// <summary>ES512 JWT 의 서명과 exp 를 검증한다. 성공하면 클레임을 AClaims 로 돌려준다(호출자 소유).</summary>
function TryDecodeES512(const AToken: string; const APKey: PEVP_PKEY;
  out AClaims: TJsonObject): Boolean;

implementation

uses
  Net.JwtRSA;   // JwtTimeValid 공유

function B64UrlEnc(const AData: TBytes): string;
begin
  Result := TNetEncoding.Base64.EncodeBytesToString(AData);
  Result := StringReplace(Result, '+', '-', [rfReplaceAll]);
  Result := StringReplace(Result, '/', '_', [rfReplaceAll]);
  while (Length(Result) > 0) and (Result[Length(Result)] = '=') do
    SetLength(Result, Length(Result) - 1);
  Result := StringReplace(Result, #13, '', [rfReplaceAll]);
  Result := StringReplace(Result, #10, '', [rfReplaceAll]);
end;

function B64UrlDec(const AText: string): TBytes;
var S: string;
begin
  S := AText;
  S := StringReplace(S, '-', '+', [rfReplaceAll]);
  S := StringReplace(S, '_', '/', [rfReplaceAll]);
  while (Length(S) mod 4) <> 0 do S := S + '=';
  Result := TNetEncoding.Base64.DecodeStringToBytes(S);
end;

function SignES256Jwt(const ASigningInput: string; const APKey: PEVP_PKEY): TBytes;
begin
  if (APKey = nil) then
    raise EJwtES256.Create('SignES256: nil key');
  Result := TOpenSSLCrypto.SignES256(APKey, TEncoding.UTF8.GetBytes(ASigningInput));
  if (Length(Result) <> 64) then
    raise EJwtES256.Create('SignES256: unexpected sig length');
end;

function EncodeES256(const AClaims: TJsonObject; const APKey: PEVP_PKEY;
  const AExpiresInSec: Integer): string;
var
  LHeader: TJsonObject;
  LHeaderJson, LPayloadJson, LSigningInput: string;
  LSig: TBytes;
begin
  LHeader := TJsonObject.Create;
  try
    LHeader.S['alg'] := 'ES256';
    LHeader.S['typ'] := 'JWT';
    LHeaderJson := LHeader.ToJSON;
  finally
    LHeader.Free;
  end;
  // 호출자의 클레임 객체는 고치지 않는다 — 같은 객체로 토큰을 여러 번 만들 때 앞의 exp 가 남지 않게.
  var LPayload := AClaims.Clone;
  try
    if (AExpiresInSec > 0) then
      LPayload.L['exp'] := DateTimeToUnix(TTimeZone.Local.ToUniversalTime(Now)) + AExpiresInSec;
    LPayloadJson := LPayload.ToJSON;
  finally
    LPayload.Free;
  end;

  LSigningInput := B64UrlEnc(TEncoding.UTF8.GetBytes(LHeaderJson))
    + '.' + B64UrlEnc(TEncoding.UTF8.GetBytes(LPayloadJson));
  LSig := SignES256Jwt(LSigningInput, APKey);
  Result := LSigningInput + '.' + B64UrlEnc(LSig);
end;

function _JwtAlg(const AToken: string): string;
var
  LParts: TArray<string>;
  LBytes: TBytes;
  LJson: TJsonObject;
begin
  Result := '';
  LParts := AToken.Split(['.']);
  if (Length(LParts) <> 3) then Exit;
  try
    LBytes := B64UrlDec(LParts[0]);
    LJson := TJsonHelper.TryParseObj(TEncoding.UTF8.GetString(LBytes));
    if Assigned(LJson) then
    try
      Result := LJson.Str('alg');
    finally
      LJson.Free;
    end;
  except
    Result := '';
  end;
end;

function TryDecodeES256(const AToken: string; const APKey: PEVP_PKEY;
  out AClaims: TJsonObject): Boolean;
var
  LParts: TArray<string>;
  LSigningInput: string;
  LSig: TBytes;
  LPayloadJson: string;
begin
  Result := False;
  AClaims := nil;
  if (APKey = nil) then Exit;

  LParts := AToken.Split(['.']);
  if (Length(LParts) <> 3) then Exit;
  // alg 확인 (alg confusion 방어)
  if not SameText(_JwtAlg(AToken), 'ES256') then Exit;

  LSigningInput := LParts[0] + '.' + LParts[1];
  try
    LSig := B64UrlDec(LParts[2]);
  except Exit; end;
  if (Length(LSig) <> 64) then Exit;

  if not TOpenSSLCrypto.VerifyES256(APKey,
       TEncoding.UTF8.GetBytes(LSigningInput), LSig) then Exit;

  try
    LPayloadJson := TEncoding.UTF8.GetString(B64UrlDec(LParts[1]));
    AClaims := TJsonHelper.TryParseObj(LPayloadJson);
    if not Assigned(AClaims) then Exit;
  except Exit; end;

  // exp(필수)·nbf 검증 — RS256·HS256 과 같은 규칙(JwtTimeValid)
  // 주의: exp 없는 토큰은 무기한이라 거부한다. 따로 짜면 알고리즘마다 규칙이 갈라진다(nbf 를 빠뜨리는 식으로).
  if not JwtTimeValid(AClaims) then
  begin
    AClaims.Free;
    AClaims := nil;
    Exit;
  end;
  Result := True;
end;

function TryDecodeES256Ex(const AToken: string; const APKey: PEVP_PKEY;
  const AExpectedIssuer, AExpectedAudience: string;
  out AClaims: TJsonObject): Boolean;

  function AudMatches(const AObj: TJsonObject): Boolean;
  var
    LArr: TJsonArray;
    I: Integer;
  begin
    Result := False;
    if not AObj.Contains('aud') then
    begin
      Exit;
    end;

    if (AObj.Types['aud'] = jdtString) then
    begin
      Result := (AObj.S['aud'] = AExpectedAudience);
    end
    else
    if (AObj.Types['aud'] = jdtArray) then
    begin
      LArr := AObj.A['aud'];
      for I := 0 to LArr.Count - 1 do
      begin
        if (LArr.Types[I] = jdtString) and (LArr.S[I] = AExpectedAudience) then
        begin
          Exit(True);
        end;
      end;
    end;
  end;

var
  LIss: string;
begin
  Result := TryDecodeES256(AToken, APKey, AClaims);
  if not Result then Exit;
  if (AExpectedIssuer <> '') then
  begin
    LIss := AClaims.Str('iss');
    if (LIss <> AExpectedIssuer) then
    begin
      AClaims.Free; AClaims := nil;
      Exit(False);
    end;
  end;
  // aud 는 문자열 하나이거나 문자열 배열이다(RFC 7519 §4.1.3)
  if (AExpectedAudience <> '') and not AudMatches(AClaims) then
  begin
    AClaims.Free; AClaims := nil;
    Exit(False);
  end;
end;

// ====== ES384 / ES512 일반화된 헬퍼 ======
type
  TEsAlg = (esa256, esa384, esa512);

function _EsName(const A: TEsAlg): string;
begin
  case A of esa256: Result := 'ES256'; esa384: Result := 'ES384';
            esa512: Result := 'ES512'; end;
end;

function _EsSign(const A: TEsAlg; const Key: PEVP_PKEY; const Msg: TBytes): TBytes;
begin
  case A of
    esa256: Result := TOpenSSLCrypto.SignES256(Key, Msg);
    esa384: Result := TOpenSSLCrypto.SignES384(Key, Msg);
    esa512: Result := TOpenSSLCrypto.SignES512(Key, Msg);
  end;
end;

function _EsVerify(const A: TEsAlg; const Key: PEVP_PKEY; const Msg, Sig: TBytes): Boolean;
begin
  case A of
    esa256: Result := TOpenSSLCrypto.VerifyES256(Key, Msg, Sig);
    esa384: Result := TOpenSSLCrypto.VerifyES384(Key, Msg, Sig);
    esa512: Result := TOpenSSLCrypto.VerifyES512(Key, Msg, Sig);
  else Result := False;
  end;
end;

function _EsExpectedSigLen(const A: TEsAlg): Integer;
begin
  case A of esa256: Result := 64; esa384: Result := 96;
            esa512: Result := 132; else Result := 0; end;
end;

function _EncodeEs(const A: TEsAlg; const AClaims: TJsonObject;
  const APKey: PEVP_PKEY; const AExpiresInSec: Integer): string;
var
  LHeader: TJsonObject;
  LHeaderJson, LPayloadJson, LSigningInput: string;
  LSig: TBytes;
begin
  LHeader := TJsonObject.Create;
  try
    LHeader.S['alg'] := _EsName(A);
    LHeader.S['typ'] := 'JWT';
    LHeaderJson := LHeader.ToJSON;
  finally LHeader.Free; end;
  // 호출자의 클레임 객체는 고치지 않는다 — 같은 객체로 토큰을 여러 번 만들 때 앞의 exp 가 남지 않게.
  var LPayload := AClaims.Clone;
  try
    if (AExpiresInSec > 0) then
      LPayload.L['exp'] := DateTimeToUnix(TTimeZone.Local.ToUniversalTime(Now)) + AExpiresInSec;
    LPayloadJson := LPayload.ToJSON;
  finally
    LPayload.Free;
  end;
  LSigningInput := B64UrlEnc(TEncoding.UTF8.GetBytes(LHeaderJson))
    + '.' + B64UrlEnc(TEncoding.UTF8.GetBytes(LPayloadJson));
  LSig := _EsSign(A, APKey, TEncoding.UTF8.GetBytes(LSigningInput));
  Result := LSigningInput + '.' + B64UrlEnc(LSig);
end;

function _TryDecodeEs(const A: TEsAlg; const AToken: string; const APKey: PEVP_PKEY;
  out AClaims: TJsonObject): Boolean;
var
  LParts: TArray<string>;
  LSigningInput: string;
  LSig: TBytes;
begin
  Result := False; AClaims := nil;
  if (APKey = nil) then Exit;
  LParts := AToken.Split(['.']);
  if (Length(LParts) <> 3) then Exit;
  if not SameText(_JwtAlg(AToken), _EsName(A)) then Exit;
  LSigningInput := LParts[0] + '.' + LParts[1];
  try LSig := B64UrlDec(LParts[2]); except Exit; end;
  if (Length(LSig) <> _EsExpectedSigLen(A)) then Exit;
  if not _EsVerify(A, APKey, TEncoding.UTF8.GetBytes(LSigningInput), LSig) then Exit;
  try
    AClaims := TJsonHelper.TryParseObj(TEncoding.UTF8.GetString(B64UrlDec(LParts[1])));
    if not Assigned(AClaims) then Exit;
  except Exit; end;
  // exp(필수)·nbf — RS256·HS256 과 같은 규칙
  if not JwtTimeValid(AClaims) then
  begin
    AClaims.Free;
    AClaims := nil;
    Exit;
  end;
  Result := True;
end;

function EncodeES384(const AClaims: TJsonObject; const APKey: PEVP_PKEY;
  const AExpiresInSec: Integer): string;
begin Result := _EncodeEs(esa384, AClaims, APKey, AExpiresInSec); end;

function TryDecodeES384(const AToken: string; const APKey: PEVP_PKEY;
  out AClaims: TJsonObject): Boolean;
begin Result := _TryDecodeEs(esa384, AToken, APKey, AClaims); end;

function EncodeES512(const AClaims: TJsonObject; const APKey: PEVP_PKEY;
  const AExpiresInSec: Integer): string;
begin Result := _EncodeEs(esa512, AClaims, APKey, AExpiresInSec); end;

function TryDecodeES512(const AToken: string; const APKey: PEVP_PKEY;
  out AClaims: TJsonObject): Boolean;
begin Result := _TryDecodeEs(esa512, AToken, APKey, AClaims); end;

end.
