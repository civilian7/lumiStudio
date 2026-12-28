unit CryptoTests;

{ Net.OpenSSL.Crypto and the JWT units over it; the text form of IPv6 addresses. }

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Json,
  fpcunit,
  testregistry;
{$ENDREGION}

type
  TCryptoTests = class(TTestCase)
  strict private
    function Claims: TJsonObject;
  published
    procedure RS256_SignsAndVerifies;
    procedure RS256_FromNumbers;
    procedure Jwks_ComesOverHttp;
    procedure ES_AllThree;
    procedure PS256_AndEdDSA;
    procedure Keys_AsPem;
    procedure Certificate_IsRead;
    procedure AesGcm_ThereAndBack;
    procedure Ipv6_Text;
  end;

implementation

{$REGION 'uses'}
uses
  System.NetEncoding,
  System.DateUtils,
  Net.Http.Exchange,
  Net.Http.Server,
  Net.OpenSSL.Crypto,
  Net.JwtRSA,
  Net.JwtES256,
  Net.JwtAlg,
  Net.IpUtils,
  TestCertificates,
  TestChk;
{$ENDREGION}

{ another last letter of the signature would not always be another signature: the one in its middle is }
function Spoiled(const AToken: string): string;
begin
  Result := AToken;
  var At := Length(AToken) - 20;
  Result[At] := if Result[At] = 'A' then 'B' else 'A';
end;

function TCryptoTests.Claims: TJsonObject;
begin
  Result := TJsonObject.Create;
  Result.S['sub'] := 'kim';
  Result.S['iss'] := 'here';
end;

procedure TCryptoTests.RS256_SignsAndVerifies;
var
  Modulus, Exponent: TBytes;
  Found: TJsonObject;
begin
  var Key := TOpenSSLCrypto.GenerateRsaKey;
  var Given := Claims;
  try
    TOpenSSLCrypto.GetRsaPublicNE(Key, Modulus, Exponent);
    Chk.AreEqual(256, Length(Modulus), '2048 bits');
    var Token := EncodeRS256(Given, TOpenSSLCrypto.PrivateKeyToPem(Key), 60, 'k1');
    Chk.AreEqual('RS256', JwtAlg(Token), 'its algorithm');
    Chk.IsTrue(TryDecodeRS256(Token, Modulus, Exponent, Found), 'verified');
    Chk.AreEqual('kim', Found.S['sub'], 'who');
    Found.Free;
    Chk.IsFalse(TryDecodeRS256(Spoiled(Token), Modulus, Exponent, Found), 'a changed signature');
    Modulus[10] := Modulus[10] xor 1;
    Chk.IsFalse(TryDecodeRS256(Token, Modulus, Exponent, Found), 'another key');
  finally
    Given.Free;
    TOpenSSLCrypto.FreeKey(Key);
  end;
end;

procedure TCryptoTests.RS256_FromNumbers;
var
  Modulus, Exponent: TBytes;
begin
  var Key := TOpenSSLCrypto.GenerateRsaKey;
  var Text := TEncoding.UTF8.GetBytes('a text');
  try
    TOpenSSLCrypto.GetRsaPublicNE(Key, Modulus, Exponent);
    var Signature := TOpenSSLCrypto.SignRS256(Key, Text);
    var PublicKey := TOpenSSLCrypto.BuildRsaPublic(Modulus, Exponent);
    try
      Chk.IsTrue(TOpenSSLCrypto.VerifyRS256(PublicKey, Text, Signature), 'verified');
      Text[0] := 0;
      Chk.IsFalse(TOpenSSLCrypto.VerifyRS256(PublicKey, Text, Signature), 'another text');
    finally
      TOpenSSLCrypto.FreeKey(PublicKey);
    end;
  finally
    TOpenSSLCrypto.FreeKey(Key);
  end;
end;

procedure TCryptoTests.Jwks_ComesOverHttp;
var
  Modulus, Exponent, FoundModulus, FoundExponent: TBytes;
begin
  var Key := TOpenSSLCrypto.GenerateRsaKey;
  TOpenSSLCrypto.GetRsaPublicNE(Key, Modulus, Exponent);
  TOpenSSLCrypto.FreeKey(Key);
  var Text := Format('{"keys":[{"kty":"RSA","kid":"k1","use":"sig","alg":"RS256","n":"%s","e":"%s"}]}',
    [B64UrlEncodeBytes(Modulus), B64UrlEncodeBytes(Exponent)]);
  var Server := THttpServer.Create;
  var Keys := TJwks.Create;
  try
    Server.Router.Get('/keys',
      procedure(AContext: THttpContext)
      begin
        AContext.Reply.Json(Text);
      end);
    Chk.IsTrue(Server.Start('127.0.0.1', 0).Ok, 'the server listens');
    Chk.IsTrue(Keys.LoadFromUrl(Format('http://127.0.0.1:%d/keys', [Server.Port])), 'loaded');
    Chk.IsTrue(Keys.TryGetKey('k1', FoundModulus, FoundExponent), 'the key');
    Chk.AreEqual(B64UrlEncodeBytes(Modulus), B64UrlEncodeBytes(FoundModulus), 'its number');
    Chk.IsFalse(Keys.LoadFromUrl(Format('http://127.0.0.1:%d/none', [Server.Port])), 'not there');
    Chk.AreEqual(1, Keys.Count, 'what there was stays');
  finally
    Keys.Free;
    Server.Free;
  end;
end;

procedure TCryptoTests.ES_AllThree;
var
  Found: TJsonObject;
begin
  var Given := Claims;
  var Small := TOpenSSLCrypto.GenerateP256Key;
  var Middle := TOpenSSLCrypto.GenerateP384Key;
  var Large := TOpenSSLCrypto.GenerateP521Key;
  try
    var Token := EncodeES256(Given, Small, 60);
    Chk.IsTrue(TryDecodeES256(Token, Small, Found), 'ES256');
    Found.Free;
    Chk.IsFalse(TryDecodeES256(Spoiled(Token), Small, Found), 'ES256, a changed signature');
    Token := EncodeES384(Given, Middle, 60);
    Chk.IsTrue(TryDecodeES384(Token, Middle, Found), 'ES384');
    Found.Free;
    Token := EncodeES512(Given, Large, 60);
    Chk.IsTrue(TryDecodeES512(Token, Large, Found), 'ES512');
    Found.Free;
  finally
    Given.Free;
    TOpenSSLCrypto.FreeKey(Small);
    TOpenSSLCrypto.FreeKey(Middle);
    TOpenSSLCrypto.FreeKey(Large);
  end;
end;

procedure TCryptoTests.PS256_AndEdDSA;
var
  Found: TJsonObject;
begin
  var Given := Claims;
  var Rsa := TOpenSSLCrypto.GenerateRsaKey;
  var Edwards := TOpenSSLCrypto.GenerateEd25519Key;
  try
    var Token := EncodePS256(Given, Rsa, 60);
    Chk.IsTrue(TryDecodePS256(Token, Rsa, Found), 'PS256');
    Found.Free;
    Chk.IsFalse(TryDecodePS256(Spoiled(Token), Rsa, Found), 'PS256, a changed signature');
    Token := EncodeEdDSA(Given, Edwards, 60);
    Chk.IsTrue(TryDecodeEdDSA(Token, Edwards, Found), 'EdDSA');
    Found.Free;
    Chk.IsFalse(TryDecodeEdDSA(Spoiled(Token), Edwards, Found), 'EdDSA, a changed signature');
  finally
    Given.Free;
    TOpenSSLCrypto.FreeKey(Rsa);
    TOpenSSLCrypto.FreeKey(Edwards);
  end;
end;

procedure TCryptoTests.Keys_AsPem;
begin
  var Text := TEncoding.UTF8.GetBytes('a text');
  var Key := TOpenSSLCrypto.GenerateP256Key;
  var Pem := TOpenSSLCrypto.PrivateKeyToPem(Key);
  var Again := TOpenSSLCrypto.PemToPrivateKey(Pem);
  try
    Chk.Contains(Pem, 'PRIVATE KEY', 'as text');
    Chk.IsTrue(TOpenSSLCrypto.VerifyES256(Key, Text, TOpenSSLCrypto.SignES256(Again, Text)), 'the same key');
  finally
    TOpenSSLCrypto.FreeKey(Key);
    TOpenSSLCrypto.FreeKey(Again);
  end;
end;

procedure TCryptoTests.Certificate_IsRead;
begin
  Chk.AreEqual(2125, YearOf(TOpenSSLCrypto.GetLeafNotAfterUtc(TestCertificate)), 'when it ends');
  Chk.AreEqual(1, Length(TOpenSSLCrypto.SplitPemChain(TestCertificate)), 'one certificate');
end;

procedure TCryptoTests.AesGcm_ThereAndBack;
var
  Tag: TBytes;
begin
  var Key := TOpenSSLCrypto.RandomBytes(32);
  var Start := TOpenSSLCrypto.RandomBytes(12);
  var Text := TEncoding.UTF8.GetBytes('비밀');
  var Hidden := TOpenSSLCrypto.AesGcmEncrypt(Key, Start, Text, nil, Tag);
  Chk.AreEqual('비밀', TEncoding.UTF8.GetString(TOpenSSLCrypto.AesGcmDecrypt(Key, Start, Hidden, nil, Tag)), 'back');
end;

procedure TCryptoTests.Ipv6_Text;
var
  Address: TIpAddress;
begin
  Chk.IsTrue(TIpAddress.TryParse('2001:DB8:0:0::1', Address), 'read');
  Chk.AreEqual('2001:db8::1', Address.ToString, 'written in the short form');
  Chk.IsFalse(TIpAddress.TryParse('2001:::1', Address), 'not an address');
end;

initialization
  RegisterTest(TCryptoTests);

end.
