{******************************************************************************}
{                                                                              }
{       JWT ES256: ECDSA P-256 signing/verification (alg=ES256)                           }
{                                                                              }
{******************************************************************************}
unit Net.JwtES256;

(*
  ES256 (JWT) issuing/verification. RFC 7518 §3.4: ECDSA P-256 + SHA-256.
  Raw signature = R(32) || S(32) = 64 bytes (raw concatenation, not DER).

  Usage:
    var Key := TOpenSSLCrypto.GenerateP256Key;
    try
      var Tok := EncodeES256(JO('{"sub":"u1"}'), Key, 3600);
      if TryDecodeES256(Tok, Key, Claims) then ...
    finally
      TOpenSSLCrypto.FreeKey(Key);
    end;

  Also supports verifying tokens an external IdP signed with ES256: x/y of the JWKS (base64url, 32B each) → EVP_PKEY.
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

  Net.OpenSSL.Crypto;
{$ENDREGION}

type
  /// <summary>Exception type of the ES256/ES384/ES512 JWT module.</summary>
  EJwtES256 = class(Exception);

/// <summary>Issues an ES256 JWT (alg=ES256).</summary>
/// <param name="AClaims">Claims object (owned by the caller)</param>
/// <param name="APKey">EC P-256 private key</param>
/// <param name="AExpiresInSec">If >0, exp is added automatically</param>
function EncodeES256(const AClaims: TJsonObject; const APKey: PEVP_PKEY;
  const AExpiresInSec: Integer = 0): string;

/// <summary>Raw ES256 signature (64B = R||S).</summary>
function SignES256Jwt(const ASigningInput: string; const APKey: PEVP_PKEY): TBytes;

/// <summary>Verifies an ES256 JWT (signature + exp (required) and nbf). Tokens without exp are rejected.</summary>
/// <param name="AToken">JWT token string</param>
/// <param name="APKey">EC P-256 key for verification (includes the public key)</param>
/// <param name="AClaims">Claims on success (the caller frees them). nil on failure.</param>
function TryDecodeES256(const AToken: string; const APKey: PEVP_PKEY;
  out AClaims: TJsonObject): Boolean;

/// <summary>Additionally verifies iss/aud. aud is a string or an array of strings (RFC 7519).</summary>
function TryDecodeES256Ex(const AToken: string; const APKey: PEVP_PKEY;
  const AExpectedIssuer, AExpectedAudience: string;
  out AClaims: TJsonObject): Boolean;

// ES384 (P-384 + SHA-384)
/// <summary>Issues an ES384 (P-384 + SHA-384) JWT. Adds exp automatically if AExpiresInSec is greater than 0.</summary>
function EncodeES384(const AClaims: TJsonObject; const APKey: PEVP_PKEY;
  const AExpiresInSec: Integer = 0): string;
/// <summary>Verifies the signature and exp of an ES384 JWT. On success returns the claims in AClaims (owned by the caller).</summary>
function TryDecodeES384(const AToken: string; const APKey: PEVP_PKEY;
  out AClaims: TJsonObject): Boolean;

// ES512 (P-521 + SHA-512)
/// <summary>Issues an ES512 (P-521 + SHA-512) JWT. Adds exp automatically if AExpiresInSec is greater than 0.</summary>
function EncodeES512(const AClaims: TJsonObject; const APKey: PEVP_PKEY;
  const AExpiresInSec: Integer = 0): string;
/// <summary>Verifies the signature and exp of an ES512 JWT. On success returns the claims in AClaims (owned by the caller).</summary>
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
