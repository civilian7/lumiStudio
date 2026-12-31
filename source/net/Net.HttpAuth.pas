unit Net.HttpAuth;

{
  HTTP authentication layer.

  - IAuthPrincipal: the authenticated principal (subject/claims/roles). Middleware attaches it to the request's
    store (THttpContext.Items), and handlers read it with GetPrincipal(AContext).
  - TJwt: issues and verifies JWT (HS256) (base64url + HMAC-SHA256 + exp). A login endpoint issues tokens with
    TJwt.Encode.
  - THttpAuth: authentication/authorization middleware
      Bearer(secret)        - verifies Authorization: Bearer <jwt> → attaches principal
      ApiKey(header, valid) - verifies an API key → attaches principal
      RequireAuthenticated  - 401 if not authenticated
      RequireRole(role)     - 401 if not authenticated / 403 if role is missing

  Example:
    Server.Router.Use(THttpAuth.Bearer('secret'));     // global: attaches the principal if there is a token
    Server.Router.Use('/admin', THttpAuth.RequireRole('admin'));
    Server.Router.Get('/me', procedure(AContext: THttpContext) begin
      var P := GetPrincipal(AContext); AContext.Reply.Text(P.Subject); end);
}

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.DateUtils,
  System.Json,
  System.JsonHelpers,
  System.Hash.Crypto,
  System.Hash.IO,
  System.NetEncoding,
  System.Generics.Collections,
  System.SyncObjs,
  System.Rtti,

  System.Crypt,
  System.Utils,

  Net.JwtRSA,
  Net.Text,
  Net.Http.Exchange,
  Net.Http.Cookies,
  Net.HttpSessions;
{$ENDREGION}

type
  /// <summary>Rule that builds the body of an authentication rejection (401, 403) response.</summary>
  /// <param name="AContext">The request. This procedure sends it, including the status code.</param>
  /// <param name="AStatus">401 or 403.</param>
  /// <remarks>
  ///   <para>Warning: why a hook. This unit is the HTTP layer, so it cannot know the error representation of the
  ///   layers above (REST) (RFC 9457 <c>problem+json</c> etc.). But sending <c>text/plain</c> with <c>SendStatus</c>
  ///   would make only 401 and 403 look different in an app that has unified all other errors into one shape,
  ///   and the client would have to branch for that alone.</para>
  ///
  ///   <para>Warning: if empty it behaves as before (<c>SendStatus</c>): apps that do not know this hook are not
  ///   affected.</para>
  ///
  ///   <para>Warning: this hook does not create <c>WWW-Authenticate</c>. The caller has already put it in the
  ///   headers, and without it a 401 leaves the client not knowing how to re-authenticate
  ///   (RFC 9110 §11.6.1). The hook is responsible for the body only.</para>
  ///
  ///   <para>Warning: do not raise an exception here. This is the path that sends the response: if you raise, the
  ///   request that should be rejected gets no response at all.</para>
  /// </remarks>
  TAuthDenyProc = reference to procedure(AContext: THttpContext;
    const AStatus: Integer);

  /// <summary>Callback that gets the user's password for HTTP authentication (Basic/Digest)</summary>
  TAuthGetPasswordProc = reference to procedure(AContext: THttpContext; const AUserName: string; var ACorrectPassword: string);

  /// <summary>An authenticated principal (claims/roles).</summary>
  IAuthPrincipal = interface
  ['{6E1B2A44-3C7D-4E9A-9B1F-2D8C5A0E7B33}']
    /// <summary>Gets the principal identifier (implementation of the Subject property).</summary>
    function GetSubject: string;
    /// <summary>Gets a claim value. Empty string if absent.</summary>
    function GetClaim(const AName: string): string;
    /// <summary>Gets whether authenticated. The default implementation is always True if there is a principal object.</summary>
    function GetIsAuthenticated: Boolean;
    /// <summary>Whether it has the role (case-insensitive).</summary>
    function HasRole(const ARole: string): Boolean;
    /// <summary>Whether the claim exists. True if it exists even with an empty string value.</summary>
    function HasClaim(const AName: string): Boolean;
    /// <summary>Whether it has the scope (case-sensitive).</summary>
    function HasScope(const AScope: string): Boolean;

    /// <summary>Principal identifier (JWT sub)</summary>
    property Subject: string read GetSubject;
    /// <summary>Claim value (empty string if absent)</summary>
    property Claims[const AName: string]: string read GetClaim; default;
    /// <summary>Whether authenticated</summary>
    property IsAuthenticated: Boolean read GetIsAuthenticated;
  end;

  /// <summary>Default implementation of IAuthPrincipal.</summary>
  TAuthPrincipal = class(TInterfacedObject, IAuthPrincipal)
  private
    FSubject: string;
    FClaims: TDictionary<string, string>;
    FRoles: TList<string>;
    FScopes: TList<string>;
    function GetSubject: string;
    function GetClaim(const AName: string): string;
    function GetIsAuthenticated: Boolean;
  public
    constructor Create(const ASubject: string);
    destructor Destroy; override;

    /// <summary>Sets a claim value (overwrites one with the same name).</summary>
    procedure SetClaim(const AName, AValue: string);
    /// <summary>Adds a role. Empty strings and duplicates are ignored.</summary>
    procedure AddRole(const ARole: string);
    /// <summary>Adds a scope. Empty strings and duplicates are ignored.</summary>
    procedure AddScope(const AScope: string);
    /// <summary>Whether it has the role (case-insensitive).</summary>
    function HasRole(const ARole: string): Boolean;
    /// <summary>Whether the claim exists. True if it exists even with an empty string value.</summary>
    function HasClaim(const AName: string): Boolean;
    /// <summary>Whether it has the scope (case-sensitive).</summary>
    function HasScope(const AScope: string): Boolean;
  end;

  /// <summary>Issues and verifies JWT (HS256). The exp/nbf clock skew is Net.JwtRSA.JwtLeewaySec.</summary>
  TJwt = class
  public
    const
      /// <summary>
      ///   Meaning when <c>AExpiresInSec</c> is not given: if the claims have <c>exp</c> it is used as is, otherwise it
      ///   expires after <see cref="DefaultExpiresInSec"/>.
      /// </summary>
      ExpiresFromClaims = -1;
      /// <summary>Default lifetime (seconds) added when the claims have no <c>exp</c>.</summary>
      DefaultExpiresInSec = 3600;

    /// <summary>Issues a token from a claims object.</summary>
    /// <param name="AExpiresInSec">
    ///   If greater than 0, sets <c>exp</c> that far from now (overrides the claims' <c>exp</c>).
    ///   With <see cref="ExpiresFromClaims"/> (default) the claims' <c>exp</c> is used, or
    ///   <see cref="DefaultExpiresInSec"/> if absent. With 0 the claims must have <c>exp</c>.
    /// </param>
    /// <remarks>Warning: tokens without <c>exp</c> are not made, because <see cref="TryDecode"/> rejects such tokens.</remarks>
    /// <exception cref="EArgumentException">The secret is empty, or <c>AExpiresInSec</c> is 0 and the claims have no <c>exp</c>.</exception>
    class function Encode(const AClaims: TJsonObject; const ASecret: string;
      const AExpiresInSec: Integer = ExpiresFromClaims): string; overload; static;
    /// <summary>Simple issue with only a subject. Without <c>AExpiresInSec</c> it expires after <see cref="DefaultExpiresInSec"/>.</summary>
    class function Encode(const ASubject, ASecret: string;
      const AExpiresInSec: Integer = ExpiresFromClaims): string; overload; static;
    /// <summary>Verifies a token (HS256 signature + exp). Returns the claims on success (the caller frees them).</summary>
    class function TryDecode(const AToken, ASecret: string; out AClaims: TJsonObject): Boolean; static;
  end;

  /// <summary>Namespace of authentication/authorization middleware.</summary>
  THttpAuth = class
  public
    /// <summary>HTTP Basic authentication. Attaches the principal (subject=user name) on success.</summary>
    class function Basic(const AAuthGetPasswordProc: TAuthGetPasswordProc; const ARealm: string = ''): THttpHandler; static;
    /// <summary>HTTP Digest authentication. Attaches the principal (subject=user name) on success.</summary>
    /// <remarks>
    ///   <para>Remembers the <c>nc</c> received for each nonce and rejects equal or smaller values (replay blocking).
    ///   The nonce of an RFC 2069 client that comes without <c>qop</c> can be used only once. The memory is discarded
    ///   after the nonce lifetime (5 minutes).</para>
    /// </remarks>
    class function Digest(const AAuthGetPasswordProc: TAuthGetPasswordProc; const ARealm: string = ''): THttpHandler; static;

    /// <summary>
    ///   JWT Bearer authentication. Attaches the principal on success. With ARequired=False, anonymous passes when there
    ///   is no token. If AIsRevoked(jti) is given, revoked tokens (blacklist) are rejected (works with
    ///   logout/RevokeAccessToken).
    /// </summary>
    /// <exception cref="EArgumentException">The secret is empty: anyone can make an HMAC with an empty key.</exception>
    class function Bearer(const ASecret: string; const ARequired: Boolean = True;
      const AIsRevoked: TFunc<string, Boolean> = nil): THttpHandler; static;

    /// <summary>
    ///   RS256 Bearer authentication (accepts tokens of an external IdP). Finds the public key in the JWKS by the kid of
    ///   the token header, verifies the RS256 signature and checks iss/aud → attaches the principal. If AIssuer or
    ///   AAudience is '', that check is skipped.
    /// </summary>
    /// <param name="AJwks">Set of IdP public keys (owned and renewed by the app)</param>
    /// <param name="AIssuer">Expected issuer (iss). Not checked if ''</param>
    /// <param name="AAudience">Expected audience (aud). Not checked if ''</param>
    /// <param name="ARequired">If True, 401 on verification failure; if False, passes as anonymous</param>
    /// <param name="AIsRevoked">Callback checking jti revocation (if given, blacklisted tokens are rejected)</param>
    class function BearerRS256(const AJwks: TJwks; const AIssuer: string = '';
      const AAudience: string = ''; const ARequired: Boolean = True;
      const AIsRevoked: TFunc<string, Boolean> = nil): THttpHandler; static;
    /// <summary>API key authentication. AValidate(key) returns the principal (nil=invalid).</summary>
    class function ApiKey(const AHeaderName: string; const AValidate: TFunc<string, IAuthPrincipal>;
      const ARequired: Boolean = True): THttpHandler; static;
    /// <summary>Authentication required (401 if not authenticated).</summary>
    class function RequireAuthenticated: THttpHandler; static;
    /// <summary>Role required (401 if not authenticated / 403 if the role is missing).</summary>
    class function RequireRole(const ARole: string): THttpHandler; static;
    /// <summary>OAuth scope required (401 if not authenticated / 403 if the scope is missing). Based on the token's scope/scp claim.</summary>
    class function RequireScope(const AScope: string): THttpHandler; static;

    /// <summary>
    ///   Cookie session authentication middleware. SID of the cookie (ACookieName) → session lookup → attaches the
    ///   principal. Passes as anonymous if there is no session (combine with RequireAuthenticated). Maps 'sub'/'roles'
    ///   (comma separated) of the session Values to subject/roles.
    /// </summary>
    class function Session(const ASessions: ISessions; const ACookieName: string = 'SID'): THttpHandler; static;

    /// <summary>
    ///   Login: creates a session and sets the SID cookie (HttpOnly). The app stores extra information (roles etc.) in
    ///   the returned session. AMaxAgeSec=0 makes a browser session cookie; ASecure makes it HTTPS only.
    /// </summary>
    class function CreateSession(AContext: THttpContext; const ASessions: ISessions;
      const ASubject: string; const ACookieName: string = 'SID';
      const AMaxAgeSec: Integer = 0; const ASecure: Boolean = False;
      const ASameSite: TCookieSameSite = csUnset): ISession; static;

    /// <summary>Logout: deletes the SID session and expires the cookie.</summary>
    class procedure DestroySession(AContext: THttpContext;
      const ASessions: ISessions; const ACookieName: string = 'SID'); static;
  end;

var
  /// <summary>Rule that builds the body of an authentication rejection (401, 403) response. If empty, only the status code is sent.</summary>
  /// <remarks>
  ///   Warning: it is process-wide. The error representation is decided by one app as a whole, so there is no
  ///   reason for it to differ per middleware: a difference is exactly the problem this hook is meant to fix.
  ///   Warning: the contract is to fill it once at startup and not change it afterwards (so there is no lock).
  /// </remarks>
  HttpAuthOnDeny: TAuthDenyProc = nil;

/// <summary>Attaches an authentication principal to the request.</summary>
procedure SetPrincipal(AContext: THttpContext; const APrincipal: IAuthPrincipal);
/// <summary>Reads the authentication principal from the request (nil if none).</summary>
function GetPrincipal(AContext: THttpContext): IAuthPrincipal;
/// <summary>Creates a principal from JWT claims (sub/roles mapped automatically).</summary>
function PrincipalFromClaims(const AClaims: TJsonObject): IAuthPrincipal;

/// <summary>
///   Computes the Digest <c>response</c> hash of RFC 7616 (and RFC 2617 before it).
///   The algorithm is fixed to MD5.
/// </summary>
/// <param name="AUser">User name.</param>
/// <param name="ARealm">The realm the server announced with <c>WWW-Authenticate</c>.</param>
/// <param name="APassword">That user's password (plain text).</param>
/// <param name="AMethod">Request method (<c>GET</c> etc.).</param>
/// <param name="AUri">Value of the <c>uri</c> parameter the client sent.</param>
/// <param name="ANonce">The <c>nonce</c> the client sent back.</param>
/// <param name="ANonceCount">
///   <c>nc</c>. Not used if <paramref name="AQop"/> is empty.
/// </param>
/// <param name="ACnonce">
///   <c>cnonce</c>. Not used if <paramref name="AQop"/> is empty.
/// </param>
/// <param name="AQop">
///   <c>qop</c> (usually <c>auth</c>). If empty, computed in the RFC 2069 form
///   (<c>MD5(HA1:nonce:HA2)</c>), for old clients that come without qop.
/// </param>
/// <returns>32 lower-case hex characters.</returns>
/// <remarks>
///   Warning: the hex must be lower case. The specification says so, and above all this algorithm
///   concatenates hash results as strings and hashes them again, so a different case is a different input.
///   With upper case the value would never match that of a conforming client and authentication would not
///   succeed. It is invisible to the eye and shows up only with test values, so it is pinned with the values
///   of RFC 2617 §3.5 (<c>tests\TestNet.HttpAuth.pas</c>).
///   Warning: pass the value the client sent as <c>AQop</c>. Hard-coding <c>auth</c> gives a mismatch with
///   RFC 2069 clients that come without <c>qop</c>.
/// </remarks>
function HttpDigestResponse(const AUser, ARealm, APassword, AMethod, AUri,
  ANonce, ANonceCount, ACnonce, AQop: string): string;

implementation

{$REGION 'uses'}
uses
  Net.TextDecode;
{$ENDREGION}

const
  { 요청의 보관함에서 인증 주체의 자리 }
  PrincipalItem = 'auth.principal';

{ Authorization 의 "이름=값, 이름="값"" 목록(RFC 9110 11.2). 따옴표 안의 쉼표와 역슬래시를 안다. 같은 이름이 두 번 오면 어느 쪽을 믿을지
  알 수 없으므로 빈 목록이다. 이름은 대소문자를 무시한다. }
function ReadAuthParams(const AText: string): TNameValues;
begin
  var LResult: TNameValues;
  var I := 1;
  while True do
  begin
    while (I <= Length(AText)) and CharInSet(AText[I], [' ', #9, ',']) do
      Inc(I);
    if I > Length(AText) then
      Exit(LResult);

    var LFrom := I;
    while (I <= Length(AText)) and not CharInSet(AText[I], ['=', ',', ' ', #9]) do
      Inc(I);
    var LName := Copy(AText, LFrom, I - LFrom);
    while (I <= Length(AText)) and CharInSet(AText[I], [' ', #9]) do
      Inc(I);
    if (LName = '') or (I > Length(AText)) or (AText[I] <> '=') or LResult.Has(LName) then
      Exit(Default(TNameValues));

    Inc(I);
    while (I <= Length(AText)) and CharInSet(AText[I], [' ', #9]) do
      Inc(I);
    var LValue := '';
    if (I <= Length(AText)) and (AText[I] = '"') then
    begin
      Inc(I);
      while (I <= Length(AText)) and (AText[I] <> '"') do
      begin
        if (AText[I] = '\') and (I < Length(AText)) then
          Inc(I);
        LValue := LValue + AText[I];
        Inc(I);
      end;
      if I > Length(AText) then
        Exit(Default(TNameValues));
      Inc(I);
    end
    else
      while (I <= Length(AText)) and not CharInSet(AText[I], [',', ' ', #9]) do
      begin
        LValue := LValue + AText[I];
        Inc(I);
      end;
    LResult.Add(LName, LValue);
  end;
end;

{$REGION '유틸: base64url / HMAC / 상수시간 비교'}
function B64UrlEncode(const ABytes: TBytes): string;
begin
  Result := TNetEncoding.Base64String.EncodeBytesToString(ABytes);
  Result := Result.Replace('+', '-', [rfReplaceAll]).Replace('/', '_', [rfReplaceAll]).Replace('=', '', [rfReplaceAll]);
end;

function B64UrlDecode(const AStr: string): TBytes;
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

function SignHS256(const ASigningInput, ASecret: string): TBytes;
begin
  Result := THmac.MacBytes(daSHA256, TEncoding.UTF8.GetBytes(ASecret), TEncoding.UTF8.GetBytes(ASigningInput));
end;

// 주의: Digest 는 소문자 16진을 쓴다(RFC 7616).
//   이 알고리즘은 대소문자가 곧 다른 입력이다. THashIO.ToHex 는 소문자를 낸다.
function HexLower(const ABytes: TBytes): string; inline;
begin
  Result := THashIO.ToHex(ABytes);
end;

function HttpDigestResponse(const AUser, ARealm, APassword, AMethod, AUri,
  ANonce, ANonceCount, ACnonce, AQop: string): string;
begin
  var LHA1 := HexLower(THashIO.DigestString(daMD5, AUser + ':' + ARealm + ':' + APassword));
  var LHA2 := HexLower(THashIO.DigestString(daMD5, AMethod + ':' + AUri));

  if AQop = '' then
  begin
    // RFC 2069 — qop 를 모르는 옛 클라이언트.
    Result := HexLower(THashIO.DigestString(daMD5, LHA1 + ':' + ANonce + ':' + LHA2));
    Exit;
  end;

  Result := HexLower(THashIO.DigestString(daMD5,
    LHA1 + ':' + ANonce + ':' + ANonceCount + ':' + ACnonce + ':' + AQop + ':' + LHA2));
end;

// 길이 누출 외에는 상수시간(타이밍 공격 완화)
function BytesEqual(const A, B: TBytes): Boolean;
var
  I: Integer;
  LDiff: Byte;
begin
  if Length(A) <> Length(B) then Exit(False);
  LDiff := 0;
  for I := 0 to High(A) do
    LDiff := LDiff or (A[I] xor B[I]);
  Result := (LDiff = 0);
end;

{ 문자열은 그대로, 그 밖(숫자·배열·객체)은 JSON 표기로. }
function ClaimToStr(const AObj: TJsonObject; const AKey: string): string;
begin
  case AObj.Types[AKey] of
    jdtString:
      Result := AObj.S[AKey];
    jdtArray:
      Result := AObj.A[AKey].ToJSON;
    jdtObject:
      Result := AObj.O[AKey].ToJSON;
  else
    Result := AObj.Values[AKey].Value;
  end;
end;
{$ENDREGION}

{ TAuthPrincipal }

constructor TAuthPrincipal.Create(const ASubject: string);
begin
  inherited Create;
  FSubject := ASubject;
  FClaims := TDictionary<string, string>.Create;
  FRoles := TList<string>.Create;
  FScopes := TList<string>.Create;
end;

destructor TAuthPrincipal.Destroy;
begin
  FreeAndNil(FClaims);
  FreeAndNil(FRoles);
  FreeAndNil(FScopes);
  inherited Destroy;
end;

function TAuthPrincipal.GetSubject: string;
begin
  Result := FSubject;
end;

function TAuthPrincipal.GetClaim(const AName: string): string;
begin
  if not FClaims.TryGetValue(AName, Result) then
    Result := '';
end;

function TAuthPrincipal.GetIsAuthenticated: Boolean;
begin
  // 주체 객체가 존재하면 인증된 것으로 본다
  Result := True;
end;

procedure TAuthPrincipal.SetClaim(const AName, AValue: string);
begin
  FClaims.AddOrSetValue(AName, AValue);
end;

procedure TAuthPrincipal.AddRole(const ARole: string);
begin
  if (ARole <> '') and not HasRole(ARole) then
    FRoles.Add(ARole);
end;

procedure TAuthPrincipal.AddScope(const AScope: string);
begin
  if (AScope <> '') and not HasScope(AScope) then
    FScopes.Add(AScope);
end;

function TAuthPrincipal.HasRole(const ARole: string): Boolean;
var
  LRole: string;
begin
  for LRole in FRoles do
    if SameText(LRole, ARole) then
      Exit(True);
  Result := False;
end;

function TAuthPrincipal.HasScope(const AScope: string): Boolean;
var
  LScope: string;
begin
  // scope 는 대소문자 구분(OAuth 관례)
  for LScope in FScopes do
    if (LScope = AScope) then
      Exit(True);
  Result := False;
end;

function TAuthPrincipal.HasClaim(const AName: string): Boolean;
begin
  Result := FClaims.ContainsKey(AName);
end;

{ TJwt }

class function TJwt.Encode(const AClaims: TJsonObject; const ASecret: string;
  const AExpiresInSec: Integer): string;
var
  LHeader, LPayload: TJsonObject;
  LSigningInput: string;
begin
  if (ASecret = '') then
  begin
    raise EArgumentException.Create('JWT secret must not be empty');
  end;

  LHeader := TJsonObject.Create;
  LPayload := AClaims.Clone;   // 호출자 객체 보존
  try
    LHeader.S['alg'] := 'HS256';
    LHeader.S['typ'] := 'JWT';

    if (AExpiresInSec > 0) then
    begin
      { 같은 키에 다시 넣으면 덮어쓴다 — RTL 처럼 먼저 떼어낼 필요가 없다. }
      LPayload.L['exp'] := DateTimeToUnix(Now, False) + AExpiresInSec;
    end
    else
    if not LPayload.Contains('exp') then
    begin
      if (AExpiresInSec = 0) then
      begin
        raise EArgumentException.Create('JWT without exp would be rejected by TryDecode; pass AExpiresInSec or an exp claim');
      end;

      LPayload.L['exp'] := DateTimeToUnix(Now, False) + DefaultExpiresInSec;
    end;

    LSigningInput :=
      B64UrlEncode(TEncoding.UTF8.GetBytes(LHeader.ToJSON)) + '.' +
      B64UrlEncode(TEncoding.UTF8.GetBytes(LPayload.ToJSON));

    Result := LSigningInput + '.' + B64UrlEncode(SignHS256(LSigningInput, ASecret));
  finally
    LHeader.Free;
    LPayload.Free;
  end;
end;

class function TJwt.Encode(const ASubject, ASecret: string; const AExpiresInSec: Integer): string;
var
  LClaims: TJsonObject;
begin
  LClaims := TJsonObject.Create;
  try
    LClaims.S['sub'] := ASubject;
    Result := Encode(LClaims, ASecret, AExpiresInSec);
  finally
    LClaims.Free;
  end;
end;

class function TJwt.TryDecode(const AToken, ASecret: string; out AClaims: TJsonObject): Boolean;
var
  LParts: TArray<string>;
  LSigningInput: string;
  LPayload: string;
  LObj: TJsonObject;
begin
  AClaims := nil;

  LParts := AToken.Split(['.']);
  if (Length(LParts) <> 3) then Exit(False);

  // alg confusion 방어: 헤더 alg 가 HS256 이 아니면(none/RS256 등) 거부
  if not SameText(JwtAlg(AToken), 'HS256') then Exit(False);

  // 서명 검증(HS256)
  LSigningInput := LParts[0] + '.' + LParts[1];
  if not BytesEqual(SignHS256(LSigningInput, ASecret), B64UrlDecode(LParts[2])) then
    Exit(False);

  // 페이로드 파싱
  // 주의: 잘못된 UTF-8 은 거부한다 — 엄격 디코드가 예외를 내면 Try 가 False 대신 예외를 던진다.
  if not TryUtf8Decode(B64UrlDecode(LParts[1]), LPayload) then Exit(False);
  LObj := TJsonHelper.TryParseObj(LPayload);
  if (LObj = nil) then Exit(False);

  // exp/nbf 검증(leeway 적용)
  if not JwtTimeValid(LObj) then
  begin
    LObj.Free;
    Exit(False);
  end;

  AClaims := LObj;
  Result := True;
end;

{ 헬퍼 }

procedure SetPrincipal(AContext: THttpContext; const APrincipal: IAuthPrincipal);
begin
  AContext.Items[PrincipalItem] := TValue.From<IAuthPrincipal>(APrincipal);
end;

function GetPrincipal(AContext: THttpContext): IAuthPrincipal;
begin
  var LValue := AContext.Items[PrincipalItem];
  Result := if LValue.IsEmpty then nil else LValue.AsType<IAuthPrincipal>;
end;

function PrincipalFromClaims(const AClaims: TJsonObject): IAuthPrincipal;
var
  LP: TAuthPrincipal;
  LRole: string;
  LScopeKey: string;
  LScope: string;
  I: Integer;
begin
  LP := TAuthPrincipal.Create(AClaims.Str('sub'));

  for var LPair in AClaims do
    LP.SetClaim(LPair.Name, ClaimToStr(AClaims, LPair.Name));

  // roles: JSON 배열 또는 콤마/공백 구분 문자열
  if AClaims.Contains('roles') then
  begin
    if (AClaims.Types['roles'] = jdtArray) then
    begin
      var LRoles := AClaims.A['roles'];
      for I := 0 to LRoles.Count - 1 do
        LP.AddRole(LRoles.Values[I].Value)
    end
    else if (AClaims.Types['roles'] = jdtString) then
    begin
      for LRole in AClaims.S['roles'].Split([',', ' ']) do
        LP.AddRole(LRole.Trim);
    end;
  end;

  // scope: 표준 'scope'(공백 구분 문자열, RFC 6749) 또는 'scp'(배열/문자열, Azure AD)
  LScopeKey := '';
  if AClaims.Contains('scope') then
    LScopeKey := 'scope'
  else if AClaims.Contains('scp') then
    LScopeKey := 'scp';

  if (LScopeKey <> '') then
  begin
    if (AClaims.Types[LScopeKey] = jdtArray) then
    begin
      var LScopes := AClaims.A[LScopeKey];
      for I := 0 to LScopes.Count - 1 do
        LP.AddScope(LScopes.Values[I].Value)
    end
    else if (AClaims.Types[LScopeKey] = jdtString) then
    begin
      for LScope in AClaims.S[LScopeKey].Split([' ', ',']) do
        LP.AddScope(LScope.Trim);
    end;
  end;

  Result := LP;
end;

/// <summary>인증 거부 응답을 보낸다. 훅이 있으면 그것으로, 없으면 상태 코드만.</summary>
/// <remarks>
///   주의: <b>훅이 던져도 응답은 나가야 한다.</b> 여기서 예외가 새면 거부해야 할 요청이
///   아무 응답도 못 받고 연결만 끊긴다 — 클라이언트는 «서버가 죽었다»로 읽는다.
///   그때는 원래 동작(<c>SendStatus</c>)으로 물러난다.
/// </remarks>
procedure AuthDeny(AContext: THttpContext; const AStatus: Integer);
begin
  if Assigned(HttpAuthOnDeny) then
  begin
    try
      HttpAuthOnDeny(AContext, AStatus);
      if AContext.Handled then
        Exit;
    except
      // 아래 기본 동작으로 물러난다.
    end;
  end;

  AContext.Reply.SendStatus(AStatus);
end;

{ THttpAuth }

class function THttpAuth.Basic(const AAuthGetPasswordProc: TAuthGetPasswordProc;
  const ARealm: string): THttpHandler;
var
  LProc: TAuthGetPasswordProc;
  LRealm: string;
begin
  LProc := AAuthGetPasswordProc;
  LRealm := ARealm;
  Result :=
    procedure(AContext: THttpContext)
    var
      LAuthStr, LUser, LPass, LCorrectPassword: string;
      LSep: Integer;
    begin
      LAuthStr := AContext.Request.Header('Authorization');
      if LAuthStr.StartsWith('Basic', True) then
        LAuthStr := LAuthStr.Substring(6).Trim
      else
        LAuthStr := '';

      LUser := '';
      LPass := '';
      LCorrectPassword := #0;
      if (LAuthStr <> '') then
      begin
        // 주의: UTF-8 이 아닌 자격은 자격 없음으로 본다(401) — 대체 문자로 풀어 비교하지 않는다.
        // 주의: 받는 변수는 따로 둔다 — out 인자는 부르기 전에 비워지므로 같은 변수를 넘기면 풀 글이 사라진다.
        var LCredentials := '';
        if not TryUtf8Decode(TNetEncoding.Base64String.DecodeStringToBytes(LAuthStr), LCredentials) then
        begin
          LCredentials := '';
        end;
        // 첫 ':' 만 분리(비밀번호 내 ':' 허용, RFC 7617)
        LSep := LCredentials.IndexOf(':');
        if (LSep >= 0) then
        begin
          LUser := LCredentials.Substring(0, LSep);
          LPass := LCredentials.Substring(LSep + 1);
          if Assigned(LProc) then
            LProc(AContext, LUser, LCorrectPassword);
        end;
      end;

      // 401 조건:
      //  - 사용자명 없음
      //  - LProc 미할당(콜백 등록 안 됨 → 비밀번호 검증 불가)
      //  - 콜백이 LCorrectPassword 를 갱신하지 않아 초기값 #0 그대로
      //    (LUser 미지/접근 거부 의도). 클라가 우연히 #0 을 보내도 통과 차단.
      //  - 일반 불일치
      // 주의: <b>비밀번호는 <c>ConstTimeEqual</c> 로 비교한다 — <c>&lt;&gt;</c> 로 되돌리지 말 것.</b>
      //   델파이의 문자열 비교는 처음 다른 바이트에서 멈추므로 응답 시간이 «맞은 접두어
      //   길이»를 따라 달라진다. 그러면 비밀번호를 한 글자씩 알아낼 수 있다.
      //   주의: <b>되돌려도 기능 테스트는 전부 통과한다</b>(맞으면 통과·틀리면 거부는 그대로다).
      //     자동으로 잡히지 않으므로 이 주석이 방어의 전부다.
      //   주의: 벤치마크에서 <b>Basic 이 ApiKey 보다 <u>싸게</u></b> 나오면 의심하라 —
      //     상수 시간 비교는 일부러 비싸므로, 싸다는 것은 곧 안 하고 있다는 뜻이다.
      if (LUser = '')
        or (not Assigned(LProc))
        or (LCorrectPassword = #0) or (LCorrectPassword = '')
        or (not ConstTimeEqual(LPass, LCorrectPassword)) then
      begin
        AContext.Reply.Headers['WWW-Authenticate'] := Format('Basic realm="%s"', [LRealm]);
        AuthDeny(AContext, 401);
        Exit;
      end;

      // 인증 성공 → 주체 부착(subject=사용자명)
      SetPrincipal(AContext, TAuthPrincipal.Create(LUser));
    end;
end;

type
  /// <summary>Digest nonce 마다 마지막으로 받은 nc — 같은 응답을 다시 보내는 재전송을 막는다.</summary>
  IDigestNonceLog = interface
    ['{6F1B3C1E-6A57-4C1F-9B8E-3B2D7C0E5A41}']
    /// <summary>인증에 성공한 요청의 (nonce, nc) 를 받아들일지. nc 가 그 nonce 의 이전 값보다 커야 받는다.</summary>
    function Accept(const ANonce: string; ANonceTs, ANc, ANow: Int64): Boolean;
  end;

  TDigestNonceUse = record
    Ts: Int64;
    LastNc: Int64;
  end;

  TDigestNonceLog = class(TInterfacedObject, IDigestNonceLog)
  strict private
    FLock: TCriticalSection;
    FMaxEntries: Integer;
    FSeen: TDictionary<string, TDigestNonceUse>;
    FTtlSec: Int64;
    procedure Prune(ANow: Int64);
  public
    constructor Create(ATtlSec: Int64; AMaxEntries: Integer);
    destructor Destroy; override;
    function Accept(const ANonce: string; ANonceTs, ANc, ANow: Int64): Boolean;
  end;

constructor TDigestNonceLog.Create(ATtlSec: Int64; AMaxEntries: Integer);
begin
  inherited Create;
  FTtlSec := ATtlSec;
  FMaxEntries := AMaxEntries;
  FLock := TCriticalSection.Create;
  FSeen := TDictionary<string, TDigestNonceUse>.Create;
end;

destructor TDigestNonceLog.Destroy;
begin
  FSeen.Free;
  FLock.Free;
  inherited;
end;

procedure TDigestNonceLog.Prune(ANow: Int64);
begin
  var LStale := TList<string>.Create;
  try
    for var LPair in FSeen do
    begin
      if (Abs(ANow - LPair.Value.Ts) > FTtlSec) then
      begin
        LStale.Add(LPair.Key);
      end;
    end;

    for var LKey in LStale do
    begin
      FSeen.Remove(LKey);
    end;
  finally
    LStale.Free;
  end;
end;

function TDigestNonceLog.Accept(const ANonce: string; ANonceTs, ANc, ANow: Int64): Boolean;
begin
  FLock.Enter;
  try
    var LUse: TDigestNonceUse;
    if FSeen.TryGetValue(ANonce, LUse) then
    begin
      if (ANc <= LUse.LastNc) then
      begin
        Exit(False);
      end;

      LUse.LastNc := ANc;
      FSeen[ANonce] := LUse;
      Exit(True);
    end;

    if (FSeen.Count >= FMaxEntries) then
    begin
      Prune(ANow);
      // 주의: 비워도 꽉 차 있으면 새 nonce 를 받지 않는다(실패 쪽으로 닫는다) — 기억을 지워 자리를 내면
      //   지운 nonce 의 응답을 다시 보낼 수 있다. 클라이언트는 401 의 새 nonce 로 다시 시도한다.
      if (FSeen.Count >= FMaxEntries) then
      begin
        Exit(False);
      end;
    end;

    LUse.Ts := ANonceTs;
    LUse.LastNc := ANc;
    FSeen.Add(ANonce, LUse);
    Result := True;
  finally
    FLock.Leave;
  end;
end;

class function THttpAuth.Digest(const AAuthGetPasswordProc: TAuthGetPasswordProc;
  const ARealm: string): THttpHandler;
const
  // 서버측 nonce 유효 윈도. 그 안의 재전송은 nonce 별 nc 기억이 막는다.
  NONCE_TTL_SEC: Int64 = 300;
  // nc 를 기억할 nonce 수의 상한 — 인증에 성공한 요청만 들어오므로 정상 부하에서는 닿지 않는다.
  NONCE_LOG_MAX = 100000;
var
  LProc: TAuthGetPasswordProc;
  LRealm: string;
  LSecret: string;   // 프로세스 수명 동안 일정한 서명 키(랜덤 발급).
  LNonceLog: IDigestNonceLog;
begin
  LNonceLog := TDigestNonceLog.Create(NONCE_TTL_SEC, NONCE_LOG_MAX);
  LProc := AAuthGetPasswordProc;
  LRealm := ARealm;
  // 프로세스마다 새 비밀(서명 키). 재시작 시 발급된 nonce 는 모두 무효 — 의도된 동작.
  // 주의: 시각 + Random 을 MD5 한 값은 추측 가능하다(시각은 공개, RandSeed 는 32비트) — 비밀이 새면
  //   누구나 유효한 nonce 를 위조한다. 그래서 CSPRNG 에서 바로 뽑는다.
  LSecret := THashIO.ToHex(TCrypt.RandomBytes(32));
  Result :=
    procedure(AContext: THttpContext)
    var
      LUserName, LCorrectPassword: string;
      LNonce, LUserResponse, LCorrectResponse, LSubmittedNonce: string;
      LAuthStr: string;
      LAuthParams: TNameValues;
      LNonceValid, LUriValid: Boolean;
      LDigestUri: string;
      LNonceTs, LNc: Int64;
    begin
      LAuthStr := AContext.Request.Header('Authorization');
      if LAuthStr.StartsWith('Digest', True) then
        LAuthStr := LAuthStr.Substring(7)
      else
        LAuthStr := '';

      LCorrectPassword := #0;
      LNonceValid := False;
      LUriValid := False;
      LNonceTs := 0;
      LNc := -1;
      if (LAuthStr <> '') then
      begin
        LAuthParams := ReadAuthParams(LAuthStr);

        LUserName := LAuthParams['username'];
        if (LUserName <> '') and Assigned(LProc) then
        begin
          LProc(AContext, LUserName, LCorrectPassword);
        end;

        // 주의: <b>uri= 는 실제 요청 대상과 같아야 한다</b>(RFC 7616 §3.4.6). 응답 해시는 클라이언트가
        //   보낸 uri 로 계산하므로, 대조하지 않으면 /public 에 쓴 Authorization 헤더를 그대로
        //   /admin 에 재사용할 수 있다.
        LDigestUri := LAuthParams['uri'];
        LUriValid := (LDigestUri <> '') and (LDigestUri = AContext.Request.Target);

        LSubmittedNonce := LAuthParams['nonce'];
        // ValidateNonce 인라인: ts$sig 파싱 + 5분 윈도 + HMAC 검증.
        LNonceValid := False;
        var LParts2 := LSubmittedNonce.Split(['$']);
        if (Length(LParts2) = 2) then
        begin
          var LTs := StrToInt64Def(LParts2[0], 0);
          if (LTs > 0) then
          begin
            var LNow := DateTimeToUnix(Now, False);
            if (Abs(LNow - LTs) <= NONCE_TTL_SEC) then
            begin
              var LExpect := THashIO.ToHex(
                THashIO.DigestString(daMD5, IntToStr(LTs) + ':' + LSecret));
              // 주의: <b>이 서명도 비밀(<c>LSecret</c>)에서 나온 값</b>이라 상수 시간으로 비교한다.
              //   짧게 끊기는 비교면 nonce 서명을 한 글자씩 알아내 <b>임의 nonce 를 위조</b>할
              //   수 있고, 그러면 아래 «서버가 발급한 nonce 인가» 검사가 통째로 무력해진다.
              //   주의: <c>SameText</c> 를 쓰던 자리다 — 대소문자 무시를 잃지 않도록 양쪽을
              //     <c>UpperCase</c> 로 맞춘 뒤 비교한다(둘 다 16진 문자열이다).
              LNonceValid := ConstTimeEqual(UpperCase(LExpect), UpperCase(LParts2[1]));
              LNonceTs := LTs;
            end;
          end;
        end;

        // 주의: <c>qop</c> 를 <b>클라이언트가 보낸 값</b>으로 쓴다. <c>auth</c> 로 박으면
        //   qop 없이 오는 옛 클라이언트(RFC 2069)와 값이 어긋난다.
        LCorrectResponse := HttpDigestResponse(
          LUserName, LRealm, LCorrectPassword,
          AContext.Request.Method, LDigestUri,
          LSubmittedNonce,
          LAuthParams['nc'],
          LAuthParams['cnonce'],
          LAuthParams['qop']);

        LUserResponse := LAuthParams['response'];

        // nc 는 8자리 16진(RFC 7616 §3.4). qop 가 없으면(RFC 2069) nc 가 없으니 0 으로 둔다 — 그 nonce 는 한 번만 쓴다.
        if (LAuthParams['qop'] = '') then
        begin
          LNc := 0;
        end
        else
        begin
          var LNcText := LAuthParams['nc'];
          if (LNcText <> '') and (LNcText.Length <= 8) then
          begin
            LNc := StrToInt64Def('$' + LNcText, -1);
          end;

          if (LNc <= 0) then
          begin
            LNc := -1;
          end;
        end;
      end;

      // 401 조건:
      //  - Authorization 헤더 없음
      //  - 응답 해시 불일치
      //  - 서버 발급 nonce 가 아니거나 만료(임의 nonce 사용 차단)
      // 주의: <b>응답 해시도 상수 시간으로 비교한다</b> — 이것은 비밀번호에서 나온 값이라
      //   짧게 끊기는 비교면 응답 시간으로 앞에서부터 맞춰 볼 수 있다.
      //   주의: <c>HttpDigestResponse</c> 는 소문자를 내므로 받은 쪽도 소문자로 맞춘다.
      //     규격은 소문자지만 대문자로 보내는 클라이언트가 있어도 통과시킨다.
      // 주의: <b>모르는 사용자·콜백 없음·빈 비밀번호는 해시 대조 전에 거부한다</b>(Basic 과 같다).
      //   콜백이 비밀번호를 채우지 않으면 초기값 #0 으로 응답 해시가 계산되므로, 대조만 하면
      //   공격자가 같은 #0 으로 해시를 만들어 아무 사용자 이름으로나 통과한다.
      if (LAuthStr = '')
        or (LUserName = '')
        or (not Assigned(LProc))
        or (LCorrectPassword = #0) or (LCorrectPassword = '')
        or (not LUriValid)
        or (not ConstTimeEqual(LowerCase(LUserResponse), LCorrectResponse))
        or (not LNonceValid)
        or (LNc < 0)
        // 주의: nc 기억은 맨 끝에 본다 — 해시가 맞은 요청만 기록해야 남이 nc 를 미리 써 버리지 못한다.
        or (not LNonceLog.Accept(LSubmittedNonce, LNonceTs, LNc, DateTimeToUnix(Now, False))) then
      begin
        // IssueNonce 인라인: ts$sig 발급.
        var LTs := DateTimeToUnix(Now, False);
        var LSig := THashIO.ToHex(
          THashIO.DigestString(daMD5, IntToStr(LTs) + ':' + LSecret));
        LNonce := IntToStr(LTs) + '$' + LSig;
        AContext.Reply.Headers['WWW-Authenticate'] := Format('Digest realm="%s", qop=auth, nonce="%s"', [LRealm, LNonce]);
        AuthDeny(AContext, 401);
        Exit;
      end;

      SetPrincipal(AContext, TAuthPrincipal.Create(LUserName));
    end;
end;

class function THttpAuth.Bearer(const ASecret: string; const ARequired: Boolean;
  const AIsRevoked: TFunc<string, Boolean>): THttpHandler;
var
  LSecret: string;
  LRequired: Boolean;
  LIsRevoked: TFunc<string, Boolean>;
begin
  if (ASecret = '') then
  begin
    raise EArgumentException.Create('THttpAuth.Bearer: secret must not be empty');
  end;

  LSecret := ASecret;
  LRequired := ARequired;
  LIsRevoked := AIsRevoked;
  Result :=
    procedure(AContext: THttpContext)
    var
      LAuth, LToken: string;
      LClaims: TJsonObject;
    begin

      LAuth := AContext.Request.Header('Authorization');
      if LAuth.StartsWith('Bearer ', True) then
      begin
        LToken := LAuth.Substring(7).Trim;
        if TJwt.TryDecode(LToken, LSecret, LClaims) then
        try
          // 폐기(블랙리스트) 토큰이면 인증 실패 처리
          if not (Assigned(LIsRevoked) and LIsRevoked(LClaims.Str('jti'))) then
          begin
            SetPrincipal(AContext, PrincipalFromClaims(LClaims));
            Exit;   // 인증 성공 → 다음 단계로
          end;
        finally
          LClaims.Free;
        end;
      end;

      // 토큰 없음/검증 실패
      if LRequired then
      begin
        AContext.Reply.Headers['WWW-Authenticate'] := 'Bearer';
        AuthDeny(AContext, 401);
      end;
      // ARequired=False 면 익명으로 통과
    end;
end;

function AuthClaimsValid(const AClaims: TJsonObject; const AIssuer, AAudience: string): Boolean;
var
  I: Integer;
begin
  // iss 검증
  if (AIssuer <> '') and (AClaims.Str('iss') <> AIssuer) then
    Exit(False);

  // aud 검증(문자열 또는 배열)
  if (AAudience <> '') then
  begin
    { 주의: Contains 로 먼저 본다 — Types[] 만으로는 「없음」과 「형식 이상」이 섞인다. }
    if not AClaims.Contains('aud') then
      Exit(False);

    if (AClaims.Types['aud'] = jdtString) then
    begin
      if (AClaims.S['aud'] <> AAudience) then Exit(False);
    end
    else if (AClaims.Types['aud'] = jdtArray) then
    begin
      var LAud := AClaims.A['aud'];
      for I := 0 to LAud.Count - 1 do
        if (LAud.Values[I].Value = AAudience) then
          Exit(True);
      Exit(False);
    end
    else
      Exit(False);   // audience 를 요구하는데 aud 클레임이 형식 이상
  end;

  Result := True;
end;

class function THttpAuth.BearerRS256(const AJwks: TJwks; const AIssuer, AAudience: string;
  const ARequired: Boolean; const AIsRevoked: TFunc<string, Boolean>): THttpHandler;
var
  LJwks: TJwks;
  LIssuer, LAudience: string;
  LRequired: Boolean;
  LIsRevoked: TFunc<string, Boolean>;
begin
  LJwks := AJwks;
  LIssuer := AIssuer;
  LAudience := AAudience;
  LRequired := ARequired;
  LIsRevoked := AIsRevoked;
  Result :=
    procedure(AContext: THttpContext)
    var
      LAuth, LToken, LKid, LHeaderText: string;
      LParts: TArray<string>;
      LHeaderObj, LClaims: TJsonObject;
      LN, LE: TBytes;
      LHeaderOk: Boolean;
    begin

      LAuth := AContext.Request.Header('Authorization');
      if LAuth.StartsWith('Bearer ', True) and (LJwks <> nil) then
      begin
        LToken := LAuth.Substring(7).Trim;
        LParts := LToken.Split(['.']);
        if (Length(LParts) = 3) then
        begin
          // 헤더에서 kid 추출
          // 주의: UTF-8 이 아닌 헤더는 검증까지 가지 않고 401 로 끝낸다 — kid 없이 기본 키로 넘어가지 않게.
          LKid := '';
          LHeaderOk := TryUtf8Decode(B64UrlDecodeBytes(LParts[0]), LHeaderText);
          LHeaderObj := nil;
          if LHeaderOk then
          begin
            LHeaderObj := TJsonHelper.TryParseObj(LHeaderText);
          end;
          if (LHeaderObj <> nil) then
          try
            LKid := LHeaderObj.Str('kid');
          finally
            LHeaderObj.Free;
          end;

          // kid → 공개키 → RS256 검증 → iss/aud → 폐기 확인
          if LHeaderOk and LJwks.TryGetKey(LKid, LN, LE) and TryDecodeRS256(LToken, LN, LE, LClaims) then
          try
            if AuthClaimsValid(LClaims, LIssuer, LAudience)
              and not (Assigned(LIsRevoked) and LIsRevoked(LClaims.Str('jti'))) then
            begin
              SetPrincipal(AContext, PrincipalFromClaims(LClaims));
              Exit;   // 인증 성공
            end;
          finally
            LClaims.Free;
          end;
        end;
      end;

      if LRequired then
      begin
        AContext.Reply.Headers['WWW-Authenticate'] := 'Bearer';
        AuthDeny(AContext, 401);
      end;
    end;
end;

class function THttpAuth.ApiKey(const AHeaderName: string;
  const AValidate: TFunc<string, IAuthPrincipal>; const ARequired: Boolean): THttpHandler;
var
  LHeader: string;
  LValidate: TFunc<string, IAuthPrincipal>;
  LRequired: Boolean;
begin
  LHeader := AHeaderName;
  LValidate := AValidate;
  LRequired := ARequired;
  Result :=
    procedure(AContext: THttpContext)
    var
      LKey: string;
      LPrincipal: IAuthPrincipal;
    begin

      LKey := AContext.Request.Header(LHeader);
      if (LKey <> '') and Assigned(LValidate) then
      begin
        LPrincipal := LValidate(LKey);
        if (LPrincipal <> nil) then
        begin
          SetPrincipal(AContext, LPrincipal);
          Exit;
        end;
      end;

      if LRequired then
      begin
        AuthDeny(AContext, 401);
      end;
    end;
end;

class function THttpAuth.RequireAuthenticated: THttpHandler;
begin
  Result :=
    procedure(AContext: THttpContext)
    var
      LPrincipal: IAuthPrincipal;
    begin
      LPrincipal := GetPrincipal(AContext);
      if (LPrincipal = nil) or (not LPrincipal.IsAuthenticated) then
      begin
        AuthDeny(AContext, 401);
        Exit;
      end;
    end;
end;

class function THttpAuth.RequireRole(const ARole: string): THttpHandler;
var
  LRole: string;
begin
  LRole := ARole;
  Result :=
    procedure(AContext: THttpContext)
    var
      LPrincipal: IAuthPrincipal;
    begin
      LPrincipal := GetPrincipal(AContext);
      if (LPrincipal = nil) or (not LPrincipal.IsAuthenticated) then
      begin
        AuthDeny(AContext, 401);
        Exit;
      end;

      if not LPrincipal.HasRole(LRole) then
      begin
        AuthDeny(AContext, 403);
        Exit;
      end;

    end;
end;

class function THttpAuth.RequireScope(const AScope: string): THttpHandler;
var
  LScope: string;
begin
  LScope := AScope;
  Result :=
    procedure(AContext: THttpContext)
    var
      LPrincipal: IAuthPrincipal;
    begin
      LPrincipal := GetPrincipal(AContext);
      if (LPrincipal = nil) or (not LPrincipal.IsAuthenticated) then
      begin
        AuthDeny(AContext, 401);
        Exit;
      end;

      if not LPrincipal.HasScope(LScope) then
      begin
        AuthDeny(AContext, 403);
        Exit;
      end;

    end;
end;

class function THttpAuth.Session(const ASessions: ISessions; const ACookieName: string): THttpHandler;
var
  LSessions: ISessions;
  LCookie: string;
begin
  LSessions := ASessions;
  LCookie := ACookieName;
  Result :=
    procedure(AContext: THttpContext)
    var
      LSid, LRole: string;
      LSession: ISession;
      LPrincipal: TAuthPrincipal;
    begin

      LSid := AContext.Request.Cookies[LCookie];
      if (LSid = '') or (LSessions = nil) then Exit;

      if not LSessions.TryGetSession(LSid, LSession) then Exit;

      // 세션 → principal(sub + roles 콤마 구분). SetPrincipal 이 인터페이스로 소유권을 가져가므로
      // 그 전(AddRole 루프)에 예외가 나면 객체가 누수 → try/except 로 직접 해제.
      LPrincipal := TAuthPrincipal.Create(LSession.Values['sub']);
      try
        for LRole in LSession.Values['roles'].Split([',', ' ']) do
          LPrincipal.AddRole(LRole.Trim);
      except
        LPrincipal.Free;
        raise;
      end;
      SetPrincipal(AContext, LPrincipal);
    end;
end;

class function THttpAuth.CreateSession(AContext: THttpContext; const ASessions: ISessions;
  const ASubject, ACookieName: string; const AMaxAgeSec: Integer; const ASecure: Boolean;
  const ASameSite: TCookieSameSite): ISession;
begin
  Result := ASessions.AddSession;   // 자동 SID
  Result.Values['sub'] := ASubject;
  // HttpOnly 쿠키(XSS 토큰 탈취 방어). path=/, AMaxAgeSec=0 이면 브라우저 세션 쿠키.
  var LCookie := TReplyCookie.Make(ACookieName, Result.SessionID);
  LCookie.Path := '/';
  LCookie.MaxAge := AMaxAgeSec;
  LCookie.HttpOnly := True;
  LCookie.Secure := ASecure;
  LCookie.SameSite := ASameSite;
  AContext.Reply.SetCookie(LCookie);
end;

class procedure THttpAuth.DestroySession(AContext: THttpContext; const ASessions: ISessions; const ACookieName: string);
var
  LSid: string;
begin
  LSid := AContext.Request.Cookies[ACookieName];
  if (LSid <> '') and (ASessions <> nil) then
    ASessions.RemoveSession(LSid);

  // 쿠키 만료(Max-Age<=0)
  var LCookie := TReplyCookie.Make(ACookieName, '');
  LCookie.Path := '/';
  LCookie.MaxAge := -1;
  LCookie.HttpOnly := True;
  AContext.Reply.SetCookie(LCookie);
end;

end.
