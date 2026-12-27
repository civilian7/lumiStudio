{******************************************************************************}
{                                                                              }
{       Delphi network library                                                          }
{                                                                              }
{       Copyright (c) 2017 WiNDDRiVER(soulawing@gmail.com)                     }
{                                                                              }
{       Homepage: https://github.com/winddriver/Delphi-Cross-Socket            }
{                                                                              }
{******************************************************************************}
unit Net.HttpAuth;

{
  HTTP 인증 계층.

  - IAuthPrincipal: 인증된 주체(subject/claims/roles). 미들웨어가 요청의 보관함(THttpContext.Items)에
    부착하고, 핸들러는 GetPrincipal(AContext) 로 읽는다.
  - TJwt: JWT(HS256) 발급/검증(base64url + HMAC-SHA256 + exp). 로그인 엔드포인트에서
    TJwt.Encode 로 토큰을 발급한다.
  - THttpAuth: 인증/인가 미들웨어
      Bearer(secret)        - Authorization: Bearer <jwt> 검증 → principal 부착
      ApiKey(header, valid) - API 키 검증 → principal 부착
      RequireAuthenticated  - 미인증 시 401
      RequireRole(role)     - 미인증 401 / 역할 미달 403

  사용 예:
    Server.Router.Use(THttpAuth.Bearer('secret'));     // 전역: 토큰 있으면 주체 부착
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
  /// <summary>인증 거부(401·403) 응답의 <b>본문</b>을 만드는 규칙.</summary>
  /// <param name="AContext">요청. 상태 코드까지 이 프로시저가 보낸다.</param>
  /// <param name="AStatus">401 또는 403.</param>
  /// <remarks>
  ///   <para>주의: <b>왜 훅인가.</b> 이 유닛은 HTTP 계층이라 상위(REST)의 오류 표현
  ///   (RFC 9457 <c>problem+json</c> 등)을 알 수 없다. 그렇다고 <c>SendStatus</c> 로
  ///   <c>text/plain</c> 을 내면, 나머지 오류를 전부 한 모양으로 통일해 둔 앱에서
  ///   <b>401·403 만 모양이 달라</b> 클라이언트가 그 하나 때문에 분기해야 한다.</para>
  ///
  ///   <para>주의: <b>비어 있으면 지금까지와 똑같이 동작한다</b>(<c>SendStatus</c>) — 이 훅을
  ///   모르는 앱은 아무 영향을 받지 않는다.</para>
  ///
  ///   <para>주의: <b><c>WWW-Authenticate</c> 는 이 훅이 만들지 않는다.</b> 호출부가 이미
  ///   헤더로 넣어 두었고, 그것이 없는 401 은 클라이언트가 <b>어떻게 재인증할지 모른다</b>
  ///   (RFC 9110 §11.6.1). 훅은 <b>본문만</b> 책임진다.</para>
  ///
  ///   <para>주의: <b>여기서 예외를 던지지 않는다.</b> 응답을 보내는 경로다 — 던지면 거부해야
  ///   할 요청이 <b>아무 응답도 못 받는다</b>.</para>
  /// </remarks>
  TAuthDenyProc = reference to procedure(AContext: THttpContext;
    const AStatus: Integer);

  /// <summary>HTTP 인증 시 사용자 비밀번호를 가져오는 콜백(Basic/Digest)</summary>
  TAuthGetPasswordProc = reference to procedure(AContext: THttpContext; const AUserName: string; var ACorrectPassword: string);

  /// <summary>인증된 주체(클레임/역할).</summary>
  IAuthPrincipal = interface
  ['{6E1B2A44-3C7D-4E9A-9B1F-2D8C5A0E7B33}']
    /// <summary>주체 식별자 조회(Subject 속성의 구현).</summary>
    function GetSubject: string;
    /// <summary>클레임 값 조회. 없으면 빈 문자열.</summary>
    function GetClaim(const AName: string): string;
    /// <summary>인증 여부 조회. 기본 구현은 주체 객체가 있으면 항상 True.</summary>
    function GetIsAuthenticated: Boolean;
    /// <summary>역할 보유 여부(대소문자 무시).</summary>
    function HasRole(const ARole: string): Boolean;
    /// <summary>클레임 존재 여부. 값이 빈 문자열이어도 존재하면 True.</summary>
    function HasClaim(const AName: string): Boolean;
    /// <summary>scope 보유 여부(대소문자 구분).</summary>
    function HasScope(const AScope: string): Boolean;

    /// <summary>주체 식별자(JWT sub)</summary>
    property Subject: string read GetSubject;
    /// <summary>클레임 값(없으면 빈 문자열)</summary>
    property Claims[const AName: string]: string read GetClaim; default;
    /// <summary>인증 여부</summary>
    property IsAuthenticated: Boolean read GetIsAuthenticated;
  end;

  /// <summary>IAuthPrincipal 기본 구현.</summary>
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

    /// <summary>클레임 값을 설정(같은 이름이면 덮어쓴다).</summary>
    procedure SetClaim(const AName, AValue: string);
    /// <summary>역할 추가. 빈 문자열과 중복은 무시한다.</summary>
    procedure AddRole(const ARole: string);
    /// <summary>scope 추가. 빈 문자열과 중복은 무시한다.</summary>
    procedure AddScope(const AScope: string);
    /// <summary>역할 보유 여부(대소문자 무시).</summary>
    function HasRole(const ARole: string): Boolean;
    /// <summary>클레임 존재 여부. 값이 빈 문자열이어도 존재하면 True.</summary>
    function HasClaim(const AName: string): Boolean;
    /// <summary>scope 보유 여부(대소문자 구분).</summary>
    function HasScope(const AScope: string): Boolean;
  end;

  /// <summary>JWT(HS256) 발급/검증. exp/nbf 시계 오차는 Net.JwtRSA.JwtLeewaySec.</summary>
  TJwt = class
  public
    const
      /// <summary>
      ///   <c>AExpiresInSec</c> 를 주지 않았을 때의 뜻 — 클레임에 <c>exp</c> 가 있으면 그대로, 없으면
      ///   <see cref="DefaultExpiresInSec"/> 뒤 만료.
      /// </summary>
      ExpiresFromClaims = -1;
      /// <summary>클레임에 <c>exp</c> 가 없을 때 붙이는 기본 수명(초).</summary>
      DefaultExpiresInSec = 3600;

    /// <summary>클레임 객체로 토큰 발급.</summary>
    /// <param name="AExpiresInSec">
    ///   0 보다 크면 지금부터 그만큼 뒤로 <c>exp</c> 를 정한다(클레임의 <c>exp</c> 를 덮는다).
    ///   <see cref="ExpiresFromClaims"/>(기본)면 클레임의 <c>exp</c> 를 쓰고, 없으면 <see cref="DefaultExpiresInSec"/>.
    ///   0 이면 클레임에 <c>exp</c> 가 꼭 있어야 한다.
    /// </param>
    /// <remarks>주의: <c>exp</c> 없는 토큰은 만들지 않는다 — <see cref="TryDecode"/> 가 그런 토큰을 거부하기 때문이다.</remarks>
    /// <exception cref="EArgumentException">비밀이 비었거나, <c>AExpiresInSec</c> 가 0 인데 클레임에 <c>exp</c> 가 없다.</exception>
    class function Encode(const AClaims: TJsonObject; const ASecret: string;
      const AExpiresInSec: Integer = ExpiresFromClaims): string; overload; static;
    /// <summary>subject 만으로 간단 발급. <c>AExpiresInSec</c> 를 주지 않으면 <see cref="DefaultExpiresInSec"/> 뒤 만료.</summary>
    class function Encode(const ASubject, ASecret: string;
      const AExpiresInSec: Integer = ExpiresFromClaims): string; overload; static;
    /// <summary>토큰 검증(HS256 서명 + exp). 성공 시 클레임 반환(호출자가 Free).</summary>
    class function TryDecode(const AToken, ASecret: string; out AClaims: TJsonObject): Boolean; static;
  end;

  /// <summary>인증/인가 미들웨어 네임스페이스.</summary>
  THttpAuth = class
  public
    /// <summary>HTTP Basic 인증. 성공 시 주체(subject=사용자명) 부착.</summary>
    class function Basic(const AAuthGetPasswordProc: TAuthGetPasswordProc; const ARealm: string = ''): THttpHandler; static;
    /// <summary>HTTP Digest 인증. 성공 시 주체(subject=사용자명) 부착.</summary>
    /// <remarks>
    ///   <para>nonce 마다 받은 <c>nc</c> 를 기억해 같거나 작은 값은 거부한다(재전송 차단). <c>qop</c> 없이 오는
    ///   RFC 2069 클라이언트의 nonce 는 한 번만 쓸 수 있다. 기억은 nonce 유효 시간(5분)이 지나면 버린다.</para>
    /// </remarks>
    class function Digest(const AAuthGetPasswordProc: TAuthGetPasswordProc; const ARealm: string = ''): THttpHandler; static;

    /// <summary>
    ///   JWT Bearer 인증. 성공 시 주체 부착. ARequired=False 면 토큰 없을 때 익명 통과.
    ///   AIsRevoked(jti) 가 주어지면 폐기된 토큰(블랙리스트)을 거부(로그아웃/RevokeAccessToken 연계).
    /// </summary>
    /// <exception cref="EArgumentException">비밀이 비었다 — 빈 키의 HMAC 은 누구나 만들 수 있다.</exception>
    class function Bearer(const ASecret: string; const ARequired: Boolean = True;
      const AIsRevoked: TFunc<string, Boolean> = nil): THttpHandler; static;

    /// <summary>
    ///   RS256 Bearer 인증(외부 IdP 토큰 수용). 토큰 헤더의 kid 로 JWKS 에서 공개키를 찾아
    ///   RS256 서명 검증 + iss/aud 확인 → 주체 부착. AIssuer/AAudience 가 ''이면 해당 검증 생략.
    /// </summary>
    /// <param name="AJwks">IdP 공개키 집합(앱이 소유/갱신)</param>
    /// <param name="AIssuer">기대 발급자(iss). ''이면 검증 안 함</param>
    /// <param name="AAudience">기대 대상(aud). ''이면 검증 안 함</param>
    /// <param name="ARequired">True 면 검증 실패 시 401, False 면 익명 통과</param>
    /// <param name="AIsRevoked">jti 폐기 확인 콜백(주어지면 블랙리스트 토큰 거부)</param>
    class function BearerRS256(const AJwks: TJwks; const AIssuer: string = '';
      const AAudience: string = ''; const ARequired: Boolean = True;
      const AIsRevoked: TFunc<string, Boolean> = nil): THttpHandler; static;
    /// <summary>API 키 인증. AValidate(key)가 주체를 반환(nil=무효).</summary>
    class function ApiKey(const AHeaderName: string; const AValidate: TFunc<string, IAuthPrincipal>;
      const ARequired: Boolean = True): THttpHandler; static;
    /// <summary>인증 필수(미인증 401).</summary>
    class function RequireAuthenticated: THttpHandler; static;
    /// <summary>역할 필수(미인증 401 / 역할 미달 403).</summary>
    class function RequireRole(const ARole: string): THttpHandler; static;
    /// <summary>OAuth scope 필수(미인증 401 / scope 미달 403). 토큰의 scope/scp 클레임 기준.</summary>
    class function RequireScope(const AScope: string): THttpHandler; static;

    /// <summary>
    ///   쿠키 세션 인증 미들웨어. 쿠키(ACookieName)의 SID → 세션 조회 → principal 부착.
    ///   세션이 없으면 익명 통과(RequireAuthenticated 와 조합). 세션 Values 의 'sub'/'roles'
    ///   (콤마 구분)을 주체/역할로 매핑.
    /// </summary>
    class function Session(const ASessions: ISessions; const ACookieName: string = 'SID'): THttpHandler; static;

    /// <summary>
    ///   로그인: 세션 생성 + SID 쿠키(HttpOnly) 설정. 반환된 세션에 앱이 추가 정보(roles 등)를
    ///   저장한다. AMaxAgeSec=0 이면 브라우저 세션 쿠키, ASecure 면 HTTPS 전용.
    /// </summary>
    class function CreateSession(AContext: THttpContext; const ASessions: ISessions;
      const ASubject: string; const ACookieName: string = 'SID';
      const AMaxAgeSec: Integer = 0; const ASecure: Boolean = False;
      const ASameSite: TCookieSameSite = csUnset): ISession; static;

    /// <summary>로그아웃: SID 세션 삭제 + 쿠키 만료.</summary>
    class procedure DestroySession(AContext: THttpContext;
      const ASessions: ISessions; const ACookieName: string = 'SID'); static;
  end;

var
  /// <summary>인증 거부(401·403) 응답의 본문을 만드는 규칙. 비면 상태 코드만 보낸다.</summary>
  /// <remarks>
  ///   주의: <b>프로세스 전역이다.</b> 오류 표현은 앱 하나가 통째로 정하는 것이지 미들웨어마다
  ///   다를 이유가 없다 — 다르면 그것이 정확히 이 훅으로 고치려는 문제다.
  ///   주의: 기동 때 한 번 채우고 그 뒤 바꾸지 않는 것이 계약이다(그래서 잠금이 없다).
  /// </remarks>
  HttpAuthOnDeny: TAuthDenyProc = nil;

/// <summary>요청에 인증 주체를 부착한다.</summary>
procedure SetPrincipal(AContext: THttpContext; const APrincipal: IAuthPrincipal);
/// <summary>요청에서 인증 주체를 읽는다(없으면 nil).</summary>
function GetPrincipal(AContext: THttpContext): IAuthPrincipal;
/// <summary>JWT 클레임으로 주체를 생성한다(sub/roles 자동 매핑).</summary>
function PrincipalFromClaims(const AClaims: TJsonObject): IAuthPrincipal;

/// <summary>
///   RFC 7616(및 그 앞의 RFC 2617) 의 Digest <c>response</c> 해시를 계산한다.
///   알고리즘은 MD5 고정이다.
/// </summary>
/// <param name="AUser">사용자명.</param>
/// <param name="ARealm">서버가 <c>WWW-Authenticate</c> 로 알린 realm.</param>
/// <param name="APassword">그 사용자의 비밀번호(평문).</param>
/// <param name="AMethod">요청 메서드(<c>GET</c> 등).</param>
/// <param name="AUri">클라이언트가 보낸 <c>uri</c> 파라미터 값.</param>
/// <param name="ANonce">클라이언트가 되보낸 <c>nonce</c>.</param>
/// <param name="ANonceCount">
///   <c>nc</c>. <paramref name="AQop"/> 가 비면 쓰이지 않는다.
/// </param>
/// <param name="ACnonce">
///   <c>cnonce</c>. <paramref name="AQop"/> 가 비면 쓰이지 않는다.
/// </param>
/// <param name="AQop">
///   <c>qop</c>(보통 <c>auth</c>). <b>빈 문자열이면 RFC 2069 형식</b>
///   (<c>MD5(HA1:nonce:HA2)</c>)으로 계산한다 — qop 없이 오는 옛 클라이언트용.
/// </param>
/// <returns>소문자 16진 32글자.</returns>
/// <remarks>
///   주의: <b>16진은 반드시 소문자다.</b> 규격이 그렇게 정했고, 무엇보다 이 알고리즘은
///   해시 결과를 <b>문자열로 이어 붙여 다시 해싱</b>하므로 <b>대소문자가 곧 다른 입력</b>이다.
///   대문자로 내면 규격 클라이언트와 값이 영원히 달라져 <b>인증이 성립하지 않는다</b>.
///   눈으로는 보이지 않고 <b>시험값으로만</b> 드러나므로 RFC 2617 §3.5 의 값으로 고정해 두었다
///   (<c>tests\TestNet.HttpAuth.pas</c>).
///   주의: <c>TUtils.BytesToHex</c> 는 소문자를 낸다(<c>System.Utils</c> 의 자체 표 <c>'a'..'f'</c> —
///   RTL <c>System.Classes.BinToHex</c> 와 다르다). <c>LowerCase</c> 는 그 사실에 기대지 않기
///   위한 안전장치다.
///   주의: <c>AQop</c> 에는 <b>클라이언트가 보낸 값</b>을 넘긴다. <c>auth</c> 로 박으면
///   <c>qop</c> 없이 오는 RFC 2069 클라이언트와 값이 어긋난다.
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
//   TUtils.BytesToHex 도 소문자를 내지만(System.Utils 의 자체 표 'a'..'f'), 그 사실에 기대지
//   않는다 — 이 알고리즘은 대소문자가 곧 다른 입력이라 조용히 어긋나면 원인을 찾기 어렵다.
function HexLower(const ABytes: TBytes): string; inline;
begin
  Result := LowerCase(TUtils.BytesToHex(ABytes));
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
  LSecret := TUtils.BytesToHex(TCrypt.RandomBytes(32));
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
              var LExpect := TUtils.BytesToHex(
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
        var LSig := TUtils.BytesToHex(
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
