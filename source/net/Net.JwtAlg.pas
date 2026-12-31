{******************************************************************************}
{                                                                              }
{       Additional JWT algorithms: PS256(RSA-PSS) + EdDSA(Ed25519)                     }
{                                                                              }
{******************************************************************************}
unit Net.JwtAlg;

(*
  - PS256: RSASSA-PSS + SHA-256 (RFC 7518 §3.5). The key is RSA (2048+).
  - EdDSA (Ed25519): Edwards-curve DSA, no hash (the key itself is the prehash). 64B signature.

  Usage:
    var Key := TOpenSSLCrypto.GenerateEd25519Key;
    try
      var Tok := EncodeEdDSA(Claims, Key, 3600);
      if TryDecodeEdDSA(Tok, Key, Out) then ...
    finally
      TOpenSSLCrypto.FreeKey(Key);
    end;
*)

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.Json,
  System.JsonHelpers,
  System.NetEncoding,
  System.DateUtils,

  Net.OpenSSL.Crypto;
{$ENDREGION}

type
  /// <summary>Exception type of the PS256/EdDSA JWT module.</summary>
  EJwtAlg = class(Exception);

/// <summary>Issues a PS256 (RSA-PSS SHA-256) JWT. Adds exp automatically if AExpiresInSec is greater than 0.</summary>
function EncodePS256(const AClaims: TJsonObject; const APKey: PEVP_PKEY;
  const AExpiresInSec: Integer = 0): string;
/// <summary>Verifies the signature and exp (required) and nbf of a PS256 JWT. On success returns the claims in AClaims (owned by the caller).</summary>
function TryDecodePS256(const AToken: string; const APKey: PEVP_PKEY;
  out AClaims: TJsonObject): Boolean;

/// <summary>Issues an Ed25519-based EdDSA JWT. Adds exp automatically if AExpiresInSec is greater than 0.</summary>
function EncodeEdDSA(const AClaims: TJsonObject; const APKey: PEVP_PKEY;
  const AExpiresInSec: Integer = 0): string;
/// <summary>Verifies the signature and exp (required) and nbf of an EdDSA JWT. On success returns the claims in AClaims (owned by the caller).</summary>
function TryDecodeEdDSA(const AToken: string; const APKey: PEVP_PKEY;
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
    try Result := LJson.Str('alg');
    finally LJson.Free; end;
  except Result := ''; end;
end;

function _EncodeWith(const AAlg: string; const AClaims: TJsonObject;
  const APKey: PEVP_PKEY; const AExpires: Integer;
  const ASignFn: TFunc<PEVP_PKEY, TBytes, TBytes>): string;
var
  LHeader: TJsonObject;
  LHeaderJson, LPayloadJson, LSigningInput: string;
  LSig: TBytes;
begin
  LHeader := TJsonObject.Create;
  try
    LHeader.S['alg'] := AAlg;
    LHeader.S['typ'] := 'JWT';
    LHeaderJson := LHeader.ToJSON;
  finally LHeader.Free; end;
  // 호출자의 클레임 객체는 고치지 않는다 — 같은 객체로 토큰을 여러 번 만들 때 앞의 exp 가 남지 않게.
  var LPayload := AClaims.Clone;
  try
    if (AExpires > 0) then
      LPayload.L['exp'] := DateTimeToUnix(TTimeZone.Local.ToUniversalTime(Now)) + AExpires;
    LPayloadJson := LPayload.ToJSON;
  finally
    LPayload.Free;
  end;
  LSigningInput := B64UrlEnc(TEncoding.UTF8.GetBytes(LHeaderJson))
    + '.' + B64UrlEnc(TEncoding.UTF8.GetBytes(LPayloadJson));
  LSig := ASignFn(APKey, TEncoding.UTF8.GetBytes(LSigningInput));
  Result := LSigningInput + '.' + B64UrlEnc(LSig);
end;

function _TryDecodeWith(const AExpectedAlg: string; const AToken: string;
  const APKey: PEVP_PKEY; const AVerifyFn: TFunc<PEVP_PKEY, TBytes, TBytes, Boolean>;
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
  if not SameText(_JwtAlg(AToken), AExpectedAlg) then Exit;
  LSigningInput := LParts[0] + '.' + LParts[1];
  try LSig := B64UrlDec(LParts[2]); except Exit; end;
  if not AVerifyFn(APKey, TEncoding.UTF8.GetBytes(LSigningInput), LSig) then Exit;
  try
    AClaims := TJsonHelper.TryParseObj(TEncoding.UTF8.GetString(B64UrlDec(LParts[1])));
    if not Assigned(AClaims) then Exit;
  except Exit; end;
  // exp(필수)·nbf — RS256·HS256 과 같은 규칙(JwtTimeValid). exp 없는 토큰은 무기한이라 거부한다.
  if not JwtTimeValid(AClaims) then
  begin
    AClaims.Free;
    AClaims := nil;
    Exit;
  end;
  Result := True;
end;

function EncodePS256(const AClaims: TJsonObject; const APKey: PEVP_PKEY;
  const AExpiresInSec: Integer): string;
begin
  Result := _EncodeWith('PS256', AClaims, APKey, AExpiresInSec,
    function(K: PEVP_PKEY; M: TBytes): TBytes
    begin Result := TOpenSSLCrypto.SignPS256(K, M); end);
end;

function TryDecodePS256(const AToken: string; const APKey: PEVP_PKEY;
  out AClaims: TJsonObject): Boolean;
begin
  Result := _TryDecodeWith('PS256', AToken, APKey,
    function(K: PEVP_PKEY; M, S: TBytes): Boolean
    begin Result := TOpenSSLCrypto.VerifyPS256(K, M, S); end,
    AClaims);
end;

function EncodeEdDSA(const AClaims: TJsonObject; const APKey: PEVP_PKEY;
  const AExpiresInSec: Integer): string;
begin
  Result := _EncodeWith('EdDSA', AClaims, APKey, AExpiresInSec,
    function(K: PEVP_PKEY; M: TBytes): TBytes
    begin Result := TOpenSSLCrypto.SignEd25519(K, M); end);
end;

function TryDecodeEdDSA(const AToken: string; const APKey: PEVP_PKEY;
  out AClaims: TJsonObject): Boolean;
begin
  Result := _TryDecodeWith('EdDSA', AToken, APKey,
    function(K: PEVP_PKEY; M, S: TBytes): Boolean
    begin Result := TOpenSSLCrypto.VerifyEd25519(K, M, S); end,
    AClaims);
end;

end.
