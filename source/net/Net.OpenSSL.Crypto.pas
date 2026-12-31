{******************************************************************************}
{                                                                              }
{       Additional OpenSSL bindings: key generation/signing/PEM (needed for ACME etc.)                  }
{                                                                              }
{******************************************************************************}
unit Net.OpenSSL.Crypto;

(*
  Declares and uses by itself the libcrypto functions needed for ACME / JWS / CSR (TLS is the job of Net.Tls).
  - libcrypto is the same one as TLS uses: functions are obtained from the module TOpenSslLibrary found and loaded.

  Supported operations:
    - EC P-256 key pair generation (EVP_PKEY_keygen / OpenSSL 3.x)
    - EC public key coordinate extraction (X, Y; 32 bytes each)
    - EC private key raw extraction (32 bytes)
    - Private key PEM ↔ EVP_PKEY round trip
    - ES256 signing (raw input, returns R||S 64 bytes)
    - ES256 verification (for round-trip tests)
*)

interface

{$REGION 'uses'}
uses
  {$IFDEF MSWINDOWS}
  Winapi.Windows,
  {$ENDIF}
  System.SysUtils,
  System.Classes,
  System.DateUtils,
  System.Hash.Crypto,
  System.Hash.IO,
  System.NetEncoding;
{$ENDREGION}

type
  /// <summary>Exception raised by the additional OpenSSL functions.</summary>
  EOpenSSLCrypto = class(Exception);

  /// <summary>Handle of an EVP_PKEY (one key). Release it with TOpenSSLCrypto.FreeKey.</summary>
  PEVP_PKEY = type Pointer;

  /// <summary>Static class entry point of the additional OpenSSL functions.</summary>
  TOpenSSLCrypto = class
  strict private
    class var FLoaded: Boolean;
    class procedure EnsureLoaded; static;
  public
    /// <summary>Generates an EC P-256 (secp256r1) key pair. nil on failure.</summary>
    class function GenerateP256Key: PEVP_PKEY; static;
    /// <summary>Generates an EC P-384 (secp384r1) key pair.</summary>
    class function GenerateP384Key: PEVP_PKEY; static;
    /// <summary>Generates an EC P-521 (secp521r1) key pair.</summary>
    class function GenerateP521Key: PEVP_PKEY; static;

    /// <summary>Extracts the uncompressed coordinates (X, Y, 32 bytes each) of an EC public key.</summary>
    class procedure GetECPublicXY(const APKey: PEVP_PKEY; out AX, AY: TBytes); static;
    /// <summary>Returns the modulus (n) and exponent (e) of an RSA public key as big-endian bytes (when making a JWK).</summary>
    class procedure GetRsaPublicNE(const APKey: PEVP_PKEY; out AN, AE: TBytes); static;

    /// <summary>Extracts the raw scalar (32 bytes) of an EC private key.</summary>
    class function GetECPrivateRaw(const APKey: PEVP_PKEY): TBytes; static;

    /// <summary>Private key → PEM string.</summary>
    class function PrivateKeyToPem(const APKey: PEVP_PKEY): string; static;

    /// <summary>PEM string → private key. nil on failure.</summary>
    class function PemToPrivateKey(const APem: string): PEVP_PKEY; static;

    /// <summary>ES256 signature. The input is the raw message (SHA-256 applied internally). Returns R||S, 32 bytes each = 64 bytes.</summary>
    class function SignES256(const APKey: PEVP_PKEY; const AMsg: TBytes): TBytes; static;

    /// <summary>ES256 verification.</summary>
    class function VerifyES256(const APKey: PEVP_PKEY; const AMsg, ASigRaw: TBytes): Boolean; static;

    /// <summary>ES384 signature (SHA-384, P-384). Returns R||S, 48 bytes each = 96 bytes.</summary>
    class function SignES384(const APKey: PEVP_PKEY; const AMsg: TBytes): TBytes; static;
    /// <summary>ES384 verification.</summary>
    class function VerifyES384(const APKey: PEVP_PKEY; const AMsg, ASigRaw: TBytes): Boolean; static;

    /// <summary>ES512 signature (SHA-512, P-521). Returns R||S, 66 bytes each = 132 bytes.</summary>
    class function SignES512(const APKey: PEVP_PKEY; const AMsg: TBytes): TBytes; static;
    /// <summary>ES512 verification.</summary>
    class function VerifyES512(const APKey: PEVP_PKEY; const AMsg, ASigRaw: TBytes): Boolean; static;

    /// <summary>Generates an Ed25519 key pair.</summary>
    class function GenerateEd25519Key: PEVP_PKEY; static;
    /// <summary>Generates an RSA key pair (2048 bits by default).</summary>
    class function GenerateRsaKey(const ABits: Integer = 2048): PEVP_PKEY; static;
    /// <summary>EdDSA (Ed25519) signature. Returns 64 bytes.</summary>
    class function SignEd25519(const APKey: PEVP_PKEY; const AMsg: TBytes): TBytes; static;
    /// <summary>EdDSA (Ed25519) verification.</summary>
    class function VerifyEd25519(const APKey: PEVP_PKEY; const AMsg, ASig: TBytes): Boolean; static;

    /// <summary>RS256 (RSASSA-PKCS1-v1_5 + SHA-256) signature. APKey is an RSA private key.</summary>
    class function SignRS256(const APKey: PEVP_PKEY; const AMsg: TBytes): TBytes; static;
    /// <summary>RS256 verification.</summary>
    class function VerifyRS256(const APKey: PEVP_PKEY; const AMsg, ASig: TBytes): Boolean; static;
    /// <summary>Makes an RSA public key from modulus (n) and exponent (e) (big-endian bytes). nil if it cannot.</summary>
    class function BuildRsaPublic(const AModulus, AExponent: TBytes): PEVP_PKEY; static;

    /// <summary>PS256 (RSASSA-PSS + SHA-256) signature. APKey is an RSA private key.</summary>
    class function SignPS256(const APKey: PEVP_PKEY; const AMsg: TBytes): TBytes; static;
    /// <summary>PS256 verification.</summary>
    class function VerifyPS256(const APKey: PEVP_PKEY; const AMsg, ASig: TBytes): Boolean; static;

    /// <summary>Random bytes (e.g. for CEK/IV generation).</summary>
    class function RandomBytes(const ALen: Integer): TBytes; static;

    /// <summary>
    ///   AES-256-GCM encryption. Returns ciphertext + 16B tag (in a separate out). AKey=32B, AIv=12B recommended.
    /// </summary>
    /// <param name="AAad">Additional Authenticated Data (for JWE, ASCII(b64url(header)))</param>
    /// <param name="AOutTag">Output: 16-byte authentication tag</param>
    class function AesGcmEncrypt(const AKey, AIv, APlaintext, AAad: TBytes;
      out AOutTag: TBytes): TBytes; static;
    /// <summary>AES-256-GCM decryption. Returns empty TBytes if tag verification fails.</summary>
    class function AesGcmDecrypt(const AKey, AIv, ACiphertext, AAad, ATag: TBytes): TBytes; static;
    /// <summary>Error injection for tests: replaces the EVP_DecryptUpdate function pointer with AFn and returns the previous value.</summary>
    /// <remarks>Warning: do not call in production code. Always restore the replaced pointer with the returned value: it is global and shared by all threads.</remarks>
    class function ExchangeDecryptUpdate(const AFn: Pointer): Pointer; static;

    /// <summary>RSA-OAEP key wrap. AHash='SHA1' (RSA-OAEP) or 'SHA256' (RSA-OAEP-256).</summary>
    class function RsaOaepEncrypt(const APubKey: PEVP_PKEY; const AData: TBytes;
      const AHash: string = 'SHA1'): TBytes; static;
    /// <summary>RSA-OAEP unwrap.</summary>
    class function RsaOaepDecrypt(const APrivKey: PEVP_PKEY; const AData: TBytes;
      const AHash: string = 'SHA1'): TBytes; static;

    /// <summary>AES-KW wrap (RFC 3394). AKek is 16/24/32 bytes. ACek is a multiple of 8 bytes.</summary>
    class function AesKeyWrap(const AKek, ACek: TBytes): TBytes; static;
    /// <summary>AES-KW unwrap. The input is the wrap result (8 bytes larger).</summary>
    class function AesKeyUnwrap(const AKek, AWrapped: TBytes): TBytes; static;

    /// <summary>AES-256-CBC encryption (PKCS#7 padding). Key 32B, IV 16B.</summary>
    class function AesCbcEncrypt(const AKey, AIv, APlaintext: TBytes): TBytes; static;
    /// <summary>AES-256-CBC decryption.</summary>
    class function AesCbcDecrypt(const AKey, AIv, ACiphertext: TBytes): TBytes; static;
    /// <summary>AES-CFB128 encryption (stream cipher, no padding). Key 16/24/32B selects AES-128/192/256. IV 16B.
    ///   Used for SNMP v3 privacy etc. nil if the key or IV length is wrong.</summary>
    class function AesCfb128Encrypt(const AKey, AIv, APlaintext: TBytes): TBytes; static;
    /// <summary>AES-CFB128 decryption. The inverse of AesCfb128Encrypt, with Key 16/24/32B and IV 16B.</summary>
    class function AesCfb128Decrypt(const AKey, AIv, ACiphertext: TBytes): TBytes; static;
    /// <summary>MD4 16B digest (NTLM etc.). Uses OpenSSL EVP_md4.</summary>
    class function Md4Bytes(const AData: TBytes): TBytes; static;
    /// <summary>HMAC-SHA-256, -384 or -512. AHashName=SHA256/SHA384/SHA512.</summary>
    class function Hmac(const AKey, AData: TBytes; const AHashName: string): TBytes; static;

    /// <summary>Derives the ECDH shared secret (own private key + peer public key).</summary>
    class function EcDhDeriveSecret(const AMyPriv, APeerPub: PEVP_PKEY): TBytes; static;

    /// <summary>EC public key (uncompressed 65/97/133B = 0x04 || X || Y) → reconstructed EVP_PKEY.</summary>
    /// <param name="ACurve">'P-256'/'P-384'/'P-521'</param>
    class function BuildEcPublicFromOctets(const ACurve: string;
      const APubOctets: TBytes): PEVP_PKEY; static;

    /// <summary>Frees a key.</summary>
    class procedure FreeKey(var APKey: PEVP_PKEY); static;

    /// <summary>
    ///   PKCS#10 CSR (X509_REQ) DER builder. Used for the ACME finalize body.
    /// </summary>
    /// <param name="APKey">Signing key (usually the domain key)</param>
    /// <param name="ACommonName">Subject CN. If an empty string, only SAN is used</param>
    /// <param name="ADnsNames">SAN (DNS) list</param>
    class function BuildCsrDer(const APKey: PEVP_PKEY; const ACommonName: string;
      const ADnsNames: TArray<string>): TBytes; static;

    /// <summary>Splits an X509 certificate PEM chain into DERs (first = leaf).</summary>
    class function SplitPemChain(const APem: string): TArray<TBytes>; static;

    /// <summary>Extracts notAfter (UTC) of a leaf certificate (DER). 0 (TDateTime) on failure.</summary>
    class function GetCertNotAfterUtc(const ACertDer: TBytes): TDateTime; static;
    /// <summary>notAfter (UTC) of the first certificate of a leaf certificate PEM chain.</summary>
    class function GetLeafNotAfterUtc(const APemChain: string): TDateTime; static;
    /// <summary>ASN.1 TIME string ('YYMMDDhhmmssZ' UTCTime or 'YYYYMMDDhhmmssZ' GeneralizedTime) → UTC TDateTime.</summary>
    class function ParseAsn1TimeString(const ATimeStr: string): TDateTime; static;

    /// <summary>
    ///   TLS-ALPN-01 (RFC 8737) self-signed certificate builder.
    ///   X.509 v3 DER including SAN (DNS:domain) + critical acme extension (OID 1.3.6.1.5.5.7.1.31).
    /// </summary>
    /// <param name="AKey">Signing key (P-256 recommended)</param>
    /// <param name="ADomain">Target domain (SAN/CN)</param>
    /// <param name="AKeyAuthorization">ACME keyAuthorization (token.thumbprint). Embedded as an octet string after SHA-256.</param>
    /// <param name="AValiditySec">Validity period (seconds). Default 7 days</param>
    class function BuildAcmeTlsAlpn01Cert(const AKey: PEVP_PKEY;
      const ADomain, AKeyAuthorization: string;
      const AValiditySec: Integer = 7 * 24 * 3600): TBytes; static;

    /// <summary>X.509 DER → PEM ('-----BEGIN CERTIFICATE-----' block).</summary>
    class function CertDerToPem(const ADer: TBytes): string; static;

    /// <summary>Extracts the AKI (Authority Key Identifier) keyIdentifier (octets) of an X.509. Empty TBytes if none.</summary>
    class function GetCertAuthorityKeyId(const ACertDer: TBytes): TBytes; static;
    /// <summary>serialNumber octets of an X.509 (big-endian, leading 0 padding not removed). Empty TBytes on failure.</summary>
    class function GetCertSerialBytes(const ACertDer: TBytes): TBytes; static;
    /// <summary>
    ///   ACME ARI (RFC 9773) cert identifier = base64url(AKI) + '.' + base64url(serial).
    ///   Empty string if either cannot be extracted.
    /// </summary>
    class function GetAriCertIdentifier(const ACertDer: TBytes): string; static;
    /// <summary>Creates the ARI identifier from the leaf certificate of a PEM chain.</summary>
    class function GetAriCertIdentifierFromPem(const APemChain: string): string; static;
  end;

implementation

{$REGION 'uses'}
uses
  Net.Tls.OpenSsl;
{$ENDREGION}

{$REGION 'OpenSSL 동적 함수 포인터'}
type
  PBIO = Pointer;
  PX509 = Pointer;

const
  NID_X9_62_prime256v1         = 415;
  EVP_PKEY_EC                  = 408;   // NID_X9_62_id_ecPublicKey
  EVP_PKEY_OP_PARAMGEN         = 1 shl 2;
  EVP_PKEY_OP_KEYGEN           = 1 shl 3;
  EVP_PKEY_ALG_CTRL            = $1000;
  EVP_PKEY_CTRL_EC_PARAMGEN_CURVE_NID = EVP_PKEY_ALG_CTRL + 1;

  // OSSL_PARAM type 식별자
  OSSL_PARAM_INTEGER           = 1;
  OSSL_PARAM_UNSIGNED_INTEGER  = 2;
  OSSL_PARAM_REAL              = 3;
  OSSL_PARAM_UTF8_STRING       = 4;
  OSSL_PARAM_OCTET_STRING      = 5;
  OSSL_PARAM_UTF8_PTR          = 6;
  OSSL_PARAM_OCTET_PTR         = 7;

type
  { C's long }
  TCLong = {$IFDEF MSWINDOWS}LongInt{$ELSE}Int64{$ENDIF};

  Tfn_EVP_PKEY_free = procedure(pkey: PEVP_PKEY); cdecl;
  Tfn_EVP_sha256 = function: Pointer; cdecl;
  Tfn_EVP_DigestSignInit = function(ctx, ppctx, atype, e: Pointer; pkey: PEVP_PKEY): Integer; cdecl;
  Tfn_EVP_DigestSignFinal = function(ctx, sig: Pointer; var siglen: NativeUInt): Integer; cdecl;
  Tfn_BIO_new = function(atype: Pointer): PBIO; cdecl;
  Tfn_BIO_s_mem = function: Pointer; cdecl;
  Tfn_BIO_new_mem_buf = function(buf: Pointer; len: Integer): PBIO; cdecl;
  Tfn_BIO_read = function(b: PBIO; data: Pointer; dlen: Integer): Integer; cdecl;
  Tfn_BIO_free = function(b: PBIO): Integer; cdecl;
  Tfn_PEM_read_bio_PrivateKey = function(bp: PBIO; x, cb, u: Pointer): PEVP_PKEY; cdecl;
  Tfn_BN_free = procedure(a: Pointer); cdecl;
  Tfn_d2i_X509 = function(a: Pointer; var ppin: PByte; length: TCLong): PX509; cdecl;
  Tfn_X509_free = procedure(a: PX509); cdecl;

  Tfn_EVP_PKEY_CTX_new_id  = function(id: Integer; e: Pointer): Pointer; cdecl;
  Tfn_EVP_PKEY_CTX_free    = procedure(ctx: Pointer); cdecl;
  Tfn_EVP_PKEY_keygen_init = function(ctx: Pointer): Integer; cdecl;
  Tfn_EVP_PKEY_keygen      = function(ctx: Pointer; var pkey: PEVP_PKEY): Integer; cdecl;
  Tfn_EVP_PKEY_CTX_ctrl    = function(ctx: Pointer; keytype, optype, cmd, p1: Integer; p2: Pointer): Integer; cdecl;
  Tfn_EVP_PKEY_get_bn_param = function(pkey: PEVP_PKEY; const key_name: PAnsiChar; var bn: Pointer): Integer; cdecl;
  Tfn_EVP_PKEY_get_octet_string_param = function(pkey: PEVP_PKEY; const key_name: PAnsiChar;
    buf: Pointer; max_buf_size: NativeUInt; var out_len: NativeUInt): Integer; cdecl;

  Tfn_EVP_MD_CTX_new       = function: Pointer; cdecl;
  Tfn_EVP_MD_CTX_free      = procedure(ctx: Pointer); cdecl;
  Tfn_EVP_DigestUpdate     = function(ctx: Pointer; data: Pointer; len: NativeUInt): Integer; cdecl;
  Tfn_EVP_DigestInit_ex    = function(ctx, atype, e: Pointer): Integer; cdecl;
  Tfn_EVP_DigestFinal_ex   = function(ctx, md: Pointer; var s: Cardinal): Integer; cdecl;
  Tfn_EVP_md4              = function: Pointer; cdecl;
  Tfn_OSSL_PROVIDER_load   = function(libctx: Pointer; const name: PAnsiChar): Pointer; cdecl;
  Tfn_EVP_DigestVerifyInit2 = function(ctx, ppctx, atype, e: Pointer; pkey: PEVP_PKEY): Integer; cdecl;
  Tfn_EVP_DigestVerifyFinal = function(ctx: Pointer; sig: Pointer; siglen: NativeUInt): Integer; cdecl;

  Tfn_PEM_write_bio_PrivateKey = function(bp: PBIO; x: PEVP_PKEY; enc: Pointer;
    kstr: Pointer; klen: Integer; cb: Pointer; u: Pointer): Integer; cdecl;

  Tfn_BN_num_bits          = function(a: Pointer): Integer; cdecl;
  Tfn_BN_bn2bin            = function(a: Pointer; buf: Pointer): Integer; cdecl;

  // CSR 빌더용
  Tfn_X509_REQ_new         = function: Pointer; cdecl;
  Tfn_X509_REQ_free        = procedure(req: Pointer); cdecl;
  Tfn_X509_REQ_set_version = function(req: Pointer; ver: NativeUInt): Integer; cdecl;
  Tfn_X509_REQ_set_subject_name = function(req, name: Pointer): Integer; cdecl;
  Tfn_X509_REQ_set_pubkey  = function(req: Pointer; pkey: PEVP_PKEY): Integer; cdecl;
  Tfn_X509_REQ_sign        = function(req: Pointer; pkey: PEVP_PKEY; md: Pointer): Integer; cdecl;
  Tfn_X509_REQ_add_extensions = function(req, exts: Pointer): Integer; cdecl;
  Tfn_i2d_X509_REQ         = function(req: Pointer; var pp: PByte): Integer; cdecl;

  Tfn_X509_NAME_new        = function: Pointer; cdecl;
  Tfn_X509_NAME_free       = procedure(name: Pointer); cdecl;
  Tfn_X509_NAME_add_entry_by_txt = function(name: Pointer; field: PAnsiChar;
    type_: Integer; bytes: PAnsiChar; len, loc, set_: Integer): Integer; cdecl;

  Tfn_X509V3_EXT_conf_nid  = function(conf, ctx: Pointer; ext_nid: Integer; value: PAnsiChar): Pointer; cdecl;
  Tfn_X509_EXTENSION_free  = procedure(ext: Pointer); cdecl;

  Tfn_OPENSSL_sk_new_null  = function: Pointer; cdecl;
  Tfn_OPENSSL_sk_push      = function(sk, data: Pointer): Integer; cdecl;
  Tfn_OPENSSL_sk_free      = procedure(sk: Pointer); cdecl;
  Tfn_OPENSSL_sk_pop_free  = procedure(sk, free_func: Pointer); cdecl;

  // notAfter 추출용
  Tfn_X509_get0_notAfter   = function(x: PX509): Pointer; cdecl;
  Tfn_ASN1_STRING_length   = function(s: Pointer): Integer; cdecl;
  Tfn_ASN1_STRING_get0_data = function(s: Pointer): PByte; cdecl;

  // X509 빌더 (ALPN-01 self-signed cert)
  Tfn_X509_new             = function: PX509; cdecl;
  Tfn_X509_set_version     = function(x: PX509; ver: TCLong): Integer; cdecl;
  Tfn_X509_set_subject_name = function(x: PX509; name: Pointer): Integer; cdecl;
  Tfn_X509_set_issuer_name = function(x: PX509; name: Pointer): Integer; cdecl;
  Tfn_X509_set_serialNumber = function(x: PX509; serial: Pointer): Integer; cdecl;
  Tfn_X509_set_pubkey      = function(x: PX509; pkey: PEVP_PKEY): Integer; cdecl;
  Tfn_X509_getm_notBefore  = function(x: PX509): Pointer; cdecl;
  Tfn_X509_getm_notAfter   = function(x: PX509): Pointer; cdecl;
  Tfn_X509_gmtime_adj      = function(asn1_time: Pointer; offset: TCLong): Pointer; cdecl;
  Tfn_X509_add_ext         = function(x: PX509; ext: Pointer; loc: Integer): Integer; cdecl;
  Tfn_X509_sign            = function(x: PX509; pkey: PEVP_PKEY; md: Pointer): Integer; cdecl;
  Tfn_i2d_X509             = function(x: PX509; var pp: PByte): Integer; cdecl;
  Tfn_PEM_write_bio_X509   = function(bp: PBIO; x: PX509): Integer; cdecl;

  Tfn_ASN1_INTEGER_new     = function: Pointer; cdecl;
  Tfn_ASN1_INTEGER_free    = procedure(a: Pointer); cdecl;
  Tfn_ASN1_INTEGER_set     = function(a: Pointer; v: TCLong): Integer; cdecl;
  Tfn_ASN1_OCTET_STRING_new = function: Pointer; cdecl;
  Tfn_ASN1_OCTET_STRING_free = procedure(a: Pointer); cdecl;
  Tfn_ASN1_OCTET_STRING_set = function(a: Pointer; data: Pointer; len: Integer): Integer; cdecl;

  Tfn_X509_EXTENSION_create_by_OBJ = function(ex, obj: Pointer; crit: Integer; data: Pointer): Pointer; cdecl;
  Tfn_OBJ_txt2obj          = function(text: PAnsiChar; no_name: Integer): Pointer; cdecl;
  Tfn_ASN1_OBJECT_free     = procedure(a: Pointer); cdecl;

  // ARI 식별자(AKI, serial) 용
  Tfn_X509_get0_authority_key_id = function(x: PX509): Pointer; cdecl;
  Tfn_X509_get0_serialNumber = function(x: PX509): Pointer; cdecl;

  Tfn_EVP_sha384           = function: Pointer; cdecl;
  Tfn_EVP_sha512           = function: Pointer; cdecl;

  Tfn_EVP_DigestSign       = function(ctx: Pointer; sigret: PByte; var siglen: NativeUInt;
    tbs: PByte; tbslen: NativeUInt): Integer; cdecl;
  Tfn_EVP_DigestVerify     = function(ctx: Pointer; sigret: PByte; siglen: NativeUInt;
    tbs: PByte; tbslen: NativeUInt): Integer; cdecl;
  Tfn_EVP_RSA_gen          = function(bits: Cardinal): PEVP_PKEY; cdecl;
  Tfn_EVP_PKEY_CTX_set_params = function(ctx: Pointer; params: Pointer): Integer; cdecl;
  Tfn_EVP_PKEY_CTX_set_rsa_padding = function(ctx: Pointer; pad: Integer): Integer; cdecl;
  Tfn_EVP_PKEY_CTX_set_rsa_pss_saltlen = function(ctx: Pointer; saltlen: Integer): Integer; cdecl;

  // AES-GCM
  Tfn_EVP_aes_128_gcm      = function: Pointer; cdecl;
  Tfn_EVP_aes_192_gcm      = function: Pointer; cdecl;
  Tfn_EVP_aes_256_gcm      = function: Pointer; cdecl;
  Tfn_EVP_aes_128_wrap     = function: Pointer; cdecl;
  Tfn_EVP_aes_192_wrap     = function: Pointer; cdecl;
  Tfn_EVP_aes_256_wrap     = function: Pointer; cdecl;
  Tfn_EVP_aes_256_cbc      = function: Pointer; cdecl;
  Tfn_EVP_aes_128_cbc      = function: Pointer; cdecl;
  Tfn_EVP_aes_128_cfb128   = function: Pointer; cdecl;

  Tfn_EVP_PKEY_derive_init = function(ctx: Pointer): Integer; cdecl;
  Tfn_EVP_PKEY_derive_set_peer = function(ctx: Pointer; peer: PEVP_PKEY): Integer; cdecl;
  Tfn_EVP_PKEY_derive      = function(ctx: Pointer; key: PByte; var keylen: NativeUInt): Integer; cdecl;
  Tfn_EVP_PKEY_CTX_new_from_name = function(libctx: Pointer; name: PAnsiChar; propq: PAnsiChar): Pointer; cdecl;
  Tfn_EVP_PKEY_fromdata_init = function(ctx: Pointer): Integer; cdecl;
  Tfn_EVP_PKEY_fromdata    = function(ctx: Pointer; var pkey: PEVP_PKEY; selection: Integer; params: Pointer): Integer; cdecl;
  Tfn_EVP_CIPHER_CTX_set_flags = procedure(ctx: Pointer; flags: Integer); cdecl;
  Tfn_EVP_CIPHER_CTX_new   = function: Pointer; cdecl;
  Tfn_EVP_CIPHER_CTX_free  = procedure(ctx: Pointer); cdecl;
  Tfn_EVP_EncryptInit_ex   = function(ctx, cipher, impl: Pointer; key, iv: PByte): Integer; cdecl;
  Tfn_EVP_EncryptUpdate    = function(ctx: Pointer; outBuf: PByte; var outLen: Integer;
    inBuf: PByte; inLen: Integer): Integer; cdecl;
  Tfn_EVP_EncryptFinal_ex  = function(ctx: Pointer; outBuf: PByte; var outLen: Integer): Integer; cdecl;
  Tfn_EVP_DecryptInit_ex   = function(ctx, cipher, impl: Pointer; key, iv: PByte): Integer; cdecl;
  Tfn_EVP_DecryptUpdate    = function(ctx: Pointer; outBuf: PByte; var outLen: Integer;
    inBuf: PByte; inLen: Integer): Integer; cdecl;
  Tfn_EVP_DecryptFinal_ex  = function(ctx: Pointer; outBuf: PByte; var outLen: Integer): Integer; cdecl;
  Tfn_EVP_CIPHER_CTX_ctrl  = function(ctx: Pointer; cmd, p1: Integer; p2: Pointer): Integer; cdecl;
  Tfn_RAND_bytes           = function(buf: PByte; num: Integer): Integer; cdecl;
  Tfn_EVP_sha1             = function: Pointer; cdecl;
  Tfn_EVP_PKEY_encrypt_init = function(ctx: Pointer): Integer; cdecl;
  Tfn_EVP_PKEY_encrypt     = function(ctx: Pointer; outBuf: PByte; var outLen: NativeUInt;
    inBuf: PByte; inLen: NativeUInt): Integer; cdecl;
  Tfn_EVP_PKEY_decrypt_init = function(ctx: Pointer): Integer; cdecl;
  Tfn_EVP_PKEY_decrypt     = function(ctx: Pointer; outBuf: PByte; var outLen: NativeUInt;
    inBuf: PByte; inLen: NativeUInt): Integer; cdecl;
  Tfn_EVP_PKEY_CTX_set_rsa_oaep_md = function(ctx, md: Pointer): Integer; cdecl;
  Tfn_EVP_PKEY_CTX_set_rsa_mgf1_md = function(ctx, md: Pointer): Integer; cdecl;
  Tfn_EVP_PKEY_CTX_new     = function(pkey, e: Pointer): Pointer; cdecl;

var
  pf_EVP_PKEY_free: Tfn_EVP_PKEY_free;
  pf_EVP_sha256: Tfn_EVP_sha256;
  pf_EVP_DigestSignInit: Tfn_EVP_DigestSignInit;
  pf_EVP_DigestSignFinal: Tfn_EVP_DigestSignFinal;
  pf_BIO_new: Tfn_BIO_new;
  pf_BIO_s_mem: Tfn_BIO_s_mem;
  pf_BIO_new_mem_buf: Tfn_BIO_new_mem_buf;
  pf_BIO_read: Tfn_BIO_read;
  pf_BIO_free: Tfn_BIO_free;
  pf_PEM_read_bio_PrivateKey: Tfn_PEM_read_bio_PrivateKey;
  pf_BN_free: Tfn_BN_free;
  pf_d2i_X509: Tfn_d2i_X509;
  pf_X509_free: Tfn_X509_free;
  pf_EVP_PKEY_CTX_new_id:  Tfn_EVP_PKEY_CTX_new_id;
  pf_EVP_PKEY_CTX_free:    Tfn_EVP_PKEY_CTX_free;
  pf_EVP_PKEY_keygen_init: Tfn_EVP_PKEY_keygen_init;
  pf_EVP_PKEY_keygen:      Tfn_EVP_PKEY_keygen;
  pf_EVP_PKEY_CTX_ctrl:    Tfn_EVP_PKEY_CTX_ctrl;
  pf_EVP_PKEY_get_bn_param: Tfn_EVP_PKEY_get_bn_param;
  pf_EVP_PKEY_get_octet_string_param: Tfn_EVP_PKEY_get_octet_string_param;
  pf_EVP_MD_CTX_new:       Tfn_EVP_MD_CTX_new;
  pf_EVP_MD_CTX_free:      Tfn_EVP_MD_CTX_free;
  pf_EVP_DigestUpdate:     Tfn_EVP_DigestUpdate;
  pf_EVP_DigestInit_ex:    Tfn_EVP_DigestInit_ex;
  pf_EVP_DigestFinal_ex:   Tfn_EVP_DigestFinal_ex;
  pf_EVP_md4:              Tfn_EVP_md4;
  pf_OSSL_PROVIDER_load:   Tfn_OSSL_PROVIDER_load;
  pf_EVP_DigestVerifyInit2: Tfn_EVP_DigestVerifyInit2;
  pf_EVP_DigestVerifyFinal: Tfn_EVP_DigestVerifyFinal;
  pf_PEM_write_bio_PrivateKey: Tfn_PEM_write_bio_PrivateKey;
  pf_BN_num_bits:          Tfn_BN_num_bits;
  pf_BN_bn2bin:            Tfn_BN_bn2bin;

  pf_X509_REQ_new:         Tfn_X509_REQ_new;
  pf_X509_REQ_free:        Tfn_X509_REQ_free;
  pf_X509_REQ_set_version: Tfn_X509_REQ_set_version;
  pf_X509_REQ_set_subject_name: Tfn_X509_REQ_set_subject_name;
  pf_X509_REQ_set_pubkey:  Tfn_X509_REQ_set_pubkey;
  pf_X509_REQ_sign:        Tfn_X509_REQ_sign;
  pf_X509_REQ_add_extensions: Tfn_X509_REQ_add_extensions;
  pf_i2d_X509_REQ:         Tfn_i2d_X509_REQ;
  pf_X509_NAME_new:        Tfn_X509_NAME_new;
  pf_X509_NAME_free:       Tfn_X509_NAME_free;
  pf_X509_NAME_add_entry_by_txt: Tfn_X509_NAME_add_entry_by_txt;
  pf_X509V3_EXT_conf_nid:  Tfn_X509V3_EXT_conf_nid;
  pf_X509_EXTENSION_free:  Tfn_X509_EXTENSION_free;
  pf_OPENSSL_sk_new_null:  Tfn_OPENSSL_sk_new_null;
  pf_OPENSSL_sk_push:      Tfn_OPENSSL_sk_push;
  pf_OPENSSL_sk_free:      Tfn_OPENSSL_sk_free;
  pf_OPENSSL_sk_pop_free:  Tfn_OPENSSL_sk_pop_free;

  pf_X509_get0_notAfter:   Tfn_X509_get0_notAfter;
  pf_ASN1_STRING_length:   Tfn_ASN1_STRING_length;
  pf_ASN1_STRING_get0_data: Tfn_ASN1_STRING_get0_data;

  pf_X509_new:             Tfn_X509_new;
  pf_X509_set_version:     Tfn_X509_set_version;
  pf_X509_set_subject_name: Tfn_X509_set_subject_name;
  pf_X509_set_issuer_name: Tfn_X509_set_issuer_name;
  pf_X509_set_serialNumber: Tfn_X509_set_serialNumber;
  pf_X509_set_pubkey:      Tfn_X509_set_pubkey;
  pf_X509_getm_notBefore:  Tfn_X509_getm_notBefore;
  pf_X509_getm_notAfter:   Tfn_X509_getm_notAfter;
  pf_X509_gmtime_adj:      Tfn_X509_gmtime_adj;
  pf_X509_add_ext:         Tfn_X509_add_ext;
  pf_X509_sign:            Tfn_X509_sign;
  pf_i2d_X509:             Tfn_i2d_X509;
  pf_PEM_write_bio_X509:   Tfn_PEM_write_bio_X509;
  pf_ASN1_INTEGER_new:     Tfn_ASN1_INTEGER_new;
  pf_ASN1_INTEGER_free:    Tfn_ASN1_INTEGER_free;
  pf_ASN1_INTEGER_set:     Tfn_ASN1_INTEGER_set;
  pf_ASN1_OCTET_STRING_new: Tfn_ASN1_OCTET_STRING_new;
  pf_ASN1_OCTET_STRING_free: Tfn_ASN1_OCTET_STRING_free;
  pf_ASN1_OCTET_STRING_set: Tfn_ASN1_OCTET_STRING_set;
  pf_X509_EXTENSION_create_by_OBJ: Tfn_X509_EXTENSION_create_by_OBJ;
  pf_OBJ_txt2obj:          Tfn_OBJ_txt2obj;
  pf_ASN1_OBJECT_free:     Tfn_ASN1_OBJECT_free;


  pf_X509_get0_authority_key_id: Tfn_X509_get0_authority_key_id;
  pf_X509_get0_serialNumber: Tfn_X509_get0_serialNumber;


  pf_EVP_sha384:           Tfn_EVP_sha384;
  pf_EVP_sha512:           Tfn_EVP_sha512;
  pf_EVP_DigestSign:       Tfn_EVP_DigestSign;
  pf_EVP_DigestVerify:     Tfn_EVP_DigestVerify;
  pf_EVP_RSA_gen:          Tfn_EVP_RSA_gen;
  pf_EVP_PKEY_CTX_set_params: Tfn_EVP_PKEY_CTX_set_params;
  pf_EVP_PKEY_CTX_set_rsa_padding: Tfn_EVP_PKEY_CTX_set_rsa_padding;
  pf_EVP_PKEY_CTX_set_rsa_pss_saltlen: Tfn_EVP_PKEY_CTX_set_rsa_pss_saltlen;
  pf_EVP_aes_128_gcm:      Tfn_EVP_aes_128_gcm;
  pf_EVP_aes_192_gcm:      Tfn_EVP_aes_192_gcm;
  pf_EVP_aes_256_gcm:      Tfn_EVP_aes_256_gcm;
  pf_EVP_aes_128_wrap:     Tfn_EVP_aes_128_wrap;
  pf_EVP_aes_192_wrap:     Tfn_EVP_aes_192_wrap;
  pf_EVP_aes_256_wrap:     Tfn_EVP_aes_256_wrap;
  pf_EVP_aes_256_cbc:      Tfn_EVP_aes_256_cbc;
  pf_EVP_aes_128_cbc:      Tfn_EVP_aes_128_cbc;
  pf_EVP_aes_128_cfb128:   Tfn_EVP_aes_128_cfb128;
  pf_EVP_aes_192_cfb128:   Tfn_EVP_aes_128_cfb128;
  pf_EVP_aes_256_cfb128:   Tfn_EVP_aes_128_cfb128;
  pf_EVP_PKEY_derive_init: Tfn_EVP_PKEY_derive_init;
  pf_EVP_PKEY_derive_set_peer: Tfn_EVP_PKEY_derive_set_peer;
  pf_EVP_PKEY_derive:      Tfn_EVP_PKEY_derive;
  pf_EVP_PKEY_CTX_new_from_name: Tfn_EVP_PKEY_CTX_new_from_name;
  pf_EVP_PKEY_fromdata_init: Tfn_EVP_PKEY_fromdata_init;
  pf_EVP_PKEY_fromdata:    Tfn_EVP_PKEY_fromdata;
  pf_EVP_CIPHER_CTX_set_flags: Tfn_EVP_CIPHER_CTX_set_flags;
  pf_EVP_CIPHER_CTX_new:   Tfn_EVP_CIPHER_CTX_new;
  pf_EVP_CIPHER_CTX_free:  Tfn_EVP_CIPHER_CTX_free;
  pf_EVP_EncryptInit_ex:   Tfn_EVP_EncryptInit_ex;
  pf_EVP_EncryptUpdate:    Tfn_EVP_EncryptUpdate;
  pf_EVP_EncryptFinal_ex:  Tfn_EVP_EncryptFinal_ex;
  pf_EVP_DecryptInit_ex:   Tfn_EVP_DecryptInit_ex;
  pf_EVP_DecryptUpdate:    Tfn_EVP_DecryptUpdate;
  pf_EVP_DecryptFinal_ex:  Tfn_EVP_DecryptFinal_ex;
  pf_EVP_CIPHER_CTX_ctrl:  Tfn_EVP_CIPHER_CTX_ctrl;
  pf_RAND_bytes:           Tfn_RAND_bytes;
  pf_EVP_sha1:             Tfn_EVP_sha1;
  pf_EVP_PKEY_encrypt_init: Tfn_EVP_PKEY_encrypt_init;
  pf_EVP_PKEY_encrypt:     Tfn_EVP_PKEY_encrypt;
  pf_EVP_PKEY_decrypt_init: Tfn_EVP_PKEY_decrypt_init;
  pf_EVP_PKEY_decrypt:     Tfn_EVP_PKEY_decrypt;
  pf_EVP_PKEY_CTX_set_rsa_oaep_md: Tfn_EVP_PKEY_CTX_set_rsa_oaep_md;
  pf_EVP_PKEY_CTX_set_rsa_mgf1_md: Tfn_EVP_PKEY_CTX_set_rsa_mgf1_md;
  pf_EVP_PKEY_CTX_new:     Tfn_EVP_PKEY_CTX_new;
{$ENDREGION}

{$IFDEF LINUX}
{ what the routine below calls on Windows, for a library TOpenSslLibrary has loaded }
type
  HMODULE = NativeUInt;

const
  RTLD_NOW = 2;
  RTLD_NOLOAD = 4;

function dlopen(AName: PAnsiChar; AFlags: Integer): Pointer; cdecl; external 'c';
function dlsym(AModule: Pointer; AName: PAnsiChar): Pointer; cdecl; external 'c';

function GetModuleHandle(const AName: string): HMODULE;
begin
  Result := HMODULE(dlopen(PAnsiChar(UTF8Encode(AName)), RTLD_NOW or RTLD_NOLOAD));
end;

function GetProcAddress(AModule: HMODULE; const AName: string): Pointer;
begin
  Result := dlsym(Pointer(AModule), PAnsiChar(UTF8Encode(AName)));
end;
{$ENDIF}

class procedure TOpenSSLCrypto.EnsureLoaded;
var
  LHandle: HMODULE;

  function _G(const AName: string): Pointer;
  begin
    Result := GetProcAddress(LHandle, PChar(AName));
    if (Result = nil) then
      raise EOpenSSLCrypto.CreateFmt('libcrypto: %s not found', [AName]);
  end;

begin
  if FLoaded then Exit;
  // TLS 와 같은 libcrypto. 이미 올라와 있으므로 핸들만 얻는다.
  TOpenSslLibrary.Load;
  LHandle := GetModuleHandle(PChar(TOpenSslLibrary.CryptoPath));
  if (LHandle = 0) then
    raise EOpenSSLCrypto.Create('libcrypto handle not available');

  @pf_EVP_PKEY_free := _G('EVP_PKEY_free');
  @pf_EVP_sha256 := _G('EVP_sha256');
  @pf_EVP_DigestSignInit := _G('EVP_DigestSignInit');
  @pf_EVP_DigestSignFinal := _G('EVP_DigestSignFinal');
  @pf_BIO_new := _G('BIO_new');
  @pf_BIO_s_mem := _G('BIO_s_mem');
  @pf_BIO_new_mem_buf := _G('BIO_new_mem_buf');
  @pf_BIO_read := _G('BIO_read');
  @pf_BIO_free := _G('BIO_free');
  @pf_PEM_read_bio_PrivateKey := _G('PEM_read_bio_PrivateKey');
  @pf_BN_free := _G('BN_free');
  @pf_d2i_X509 := _G('d2i_X509');
  @pf_X509_free := _G('X509_free');
  @pf_EVP_PKEY_CTX_new_id  := _G('EVP_PKEY_CTX_new_id');
  @pf_EVP_PKEY_CTX_free    := _G('EVP_PKEY_CTX_free');
  @pf_EVP_PKEY_keygen_init := _G('EVP_PKEY_keygen_init');
  @pf_EVP_PKEY_keygen      := _G('EVP_PKEY_keygen');
  @pf_EVP_PKEY_CTX_ctrl    := _G('EVP_PKEY_CTX_ctrl');
  @pf_EVP_PKEY_get_bn_param := _G('EVP_PKEY_get_bn_param');
  @pf_EVP_PKEY_get_octet_string_param := _G('EVP_PKEY_get_octet_string_param');
  @pf_EVP_MD_CTX_new       := _G('EVP_MD_CTX_new');
  @pf_EVP_MD_CTX_free      := _G('EVP_MD_CTX_free');
  @pf_EVP_DigestUpdate     := _G('EVP_DigestUpdate');
  @pf_EVP_DigestInit_ex    := _G('EVP_DigestInit_ex');
  @pf_EVP_DigestFinal_ex   := _G('EVP_DigestFinal_ex');
  @pf_EVP_md4              := _G('EVP_md4');
  @pf_OSSL_PROVIDER_load   := _G('OSSL_PROVIDER_load');
  // MD4 는 OpenSSL 3.0+ legacy provider 에 있다(기본 비활성) — 함께 올린다.
  // 주의: <b>default 를 먼저 올린다.</b> provider 를 하나라도 명시적으로 올리면 default 는 더 이상 저절로 올라오지
  //   않는다 — legacy 만 올리면 이 코드가 OpenSSL 을 처음 만지는 프로세스에서 RSA·EC 키 생성이 모두 nil 이 된다
  //   (TLS 가 먼저 돌아 default 가 이미 올라온 프로세스에서는 드러나지 않는다).
  if Assigned(pf_OSSL_PROVIDER_load) then
  begin
    pf_OSSL_PROVIDER_load(nil, 'default');
    pf_OSSL_PROVIDER_load(nil, 'legacy');
  end;
  @pf_EVP_DigestVerifyInit2 := _G('EVP_DigestVerifyInit');
  @pf_EVP_DigestVerifyFinal := _G('EVP_DigestVerifyFinal');
  @pf_PEM_write_bio_PrivateKey := _G('PEM_write_bio_PrivateKey');
  @pf_BN_num_bits          := _G('BN_num_bits');
  @pf_BN_bn2bin            := _G('BN_bn2bin');

  @pf_X509_REQ_new         := _G('X509_REQ_new');
  @pf_X509_REQ_free        := _G('X509_REQ_free');
  @pf_X509_REQ_set_version := _G('X509_REQ_set_version');
  @pf_X509_REQ_set_subject_name := _G('X509_REQ_set_subject_name');
  @pf_X509_REQ_set_pubkey  := _G('X509_REQ_set_pubkey');
  @pf_X509_REQ_sign        := _G('X509_REQ_sign');
  @pf_X509_REQ_add_extensions := _G('X509_REQ_add_extensions');
  @pf_i2d_X509_REQ         := _G('i2d_X509_REQ');
  @pf_X509_NAME_new        := _G('X509_NAME_new');
  @pf_X509_NAME_free       := _G('X509_NAME_free');
  @pf_X509_NAME_add_entry_by_txt := _G('X509_NAME_add_entry_by_txt');
  @pf_X509V3_EXT_conf_nid  := _G('X509V3_EXT_conf_nid');
  @pf_X509_EXTENSION_free  := _G('X509_EXTENSION_free');
  @pf_OPENSSL_sk_new_null  := _G('OPENSSL_sk_new_null');
  @pf_OPENSSL_sk_push      := _G('OPENSSL_sk_push');
  @pf_OPENSSL_sk_free      := _G('OPENSSL_sk_free');
  @pf_OPENSSL_sk_pop_free  := _G('OPENSSL_sk_pop_free');

  @pf_X509_get0_notAfter   := _G('X509_get0_notAfter');
  @pf_ASN1_STRING_length   := _G('ASN1_STRING_length');
  @pf_ASN1_STRING_get0_data := _G('ASN1_STRING_get0_data');

  @pf_X509_new             := _G('X509_new');
  @pf_X509_set_version     := _G('X509_set_version');
  @pf_X509_set_subject_name := _G('X509_set_subject_name');
  @pf_X509_set_issuer_name := _G('X509_set_issuer_name');
  @pf_X509_set_serialNumber := _G('X509_set_serialNumber');
  @pf_X509_set_pubkey      := _G('X509_set_pubkey');
  @pf_X509_getm_notBefore  := _G('X509_getm_notBefore');
  @pf_X509_getm_notAfter   := _G('X509_getm_notAfter');
  @pf_X509_gmtime_adj      := _G('X509_gmtime_adj');
  @pf_X509_add_ext         := _G('X509_add_ext');
  @pf_X509_sign            := _G('X509_sign');
  @pf_i2d_X509             := _G('i2d_X509');
  @pf_PEM_write_bio_X509   := _G('PEM_write_bio_X509');
  @pf_ASN1_INTEGER_new     := _G('ASN1_INTEGER_new');
  @pf_ASN1_INTEGER_free    := _G('ASN1_INTEGER_free');
  @pf_ASN1_INTEGER_set     := _G('ASN1_INTEGER_set');
  @pf_ASN1_OCTET_STRING_new := _G('ASN1_OCTET_STRING_new');
  @pf_ASN1_OCTET_STRING_free := _G('ASN1_OCTET_STRING_free');
  @pf_ASN1_OCTET_STRING_set := _G('ASN1_OCTET_STRING_set');
  @pf_X509_EXTENSION_create_by_OBJ := _G('X509_EXTENSION_create_by_OBJ');
  @pf_OBJ_txt2obj          := _G('OBJ_txt2obj');
  @pf_ASN1_OBJECT_free     := _G('ASN1_OBJECT_free');


  @pf_X509_get0_authority_key_id := _G('X509_get0_authority_key_id');
  @pf_X509_get0_serialNumber := _G('X509_get0_serialNumber');


  @pf_EVP_sha384           := _G('EVP_sha384');
  @pf_EVP_sha512           := _G('EVP_sha512');
  @pf_EVP_DigestSign       := _G('EVP_DigestSign');
  @pf_EVP_DigestVerify     := _G('EVP_DigestVerify');
  // EVP_RSA_gen 은 OpenSSL 3.0+ 에 있지만 일부 빌드에서 export 안 됨 — optional 로딩.
  @pf_EVP_RSA_gen          := GetProcAddress(LHandle, 'EVP_RSA_gen');
  @pf_EVP_PKEY_CTX_set_params := GetProcAddress(LHandle, 'EVP_PKEY_CTX_set_params');
  @pf_EVP_PKEY_CTX_set_rsa_padding := GetProcAddress(LHandle, 'EVP_PKEY_CTX_set_rsa_padding');
  @pf_EVP_PKEY_CTX_set_rsa_pss_saltlen := GetProcAddress(LHandle, 'EVP_PKEY_CTX_set_rsa_pss_saltlen');

  @pf_EVP_aes_128_gcm      := _G('EVP_aes_128_gcm');
  @pf_EVP_aes_192_gcm      := _G('EVP_aes_192_gcm');
  @pf_EVP_aes_256_gcm      := _G('EVP_aes_256_gcm');
  @pf_EVP_aes_128_wrap     := _G('EVP_aes_128_wrap');
  @pf_EVP_aes_192_wrap     := _G('EVP_aes_192_wrap');
  @pf_EVP_aes_256_wrap     := _G('EVP_aes_256_wrap');
  @pf_EVP_aes_256_cbc      := _G('EVP_aes_256_cbc');
  @pf_EVP_aes_128_cbc      := _G('EVP_aes_128_cbc');
  @pf_EVP_aes_128_cfb128   := _G('EVP_aes_128_cfb128');
  @pf_EVP_aes_192_cfb128   := _G('EVP_aes_192_cfb128');
  @pf_EVP_aes_256_cfb128   := _G('EVP_aes_256_cfb128');
  @pf_EVP_PKEY_derive_init := _G('EVP_PKEY_derive_init');
  @pf_EVP_PKEY_derive_set_peer := _G('EVP_PKEY_derive_set_peer');
  @pf_EVP_PKEY_derive      := _G('EVP_PKEY_derive');
  @pf_EVP_PKEY_CTX_new_from_name := GetProcAddress(LHandle, 'EVP_PKEY_CTX_new_from_name');
  @pf_EVP_PKEY_fromdata_init := GetProcAddress(LHandle, 'EVP_PKEY_fromdata_init');
  @pf_EVP_PKEY_fromdata    := GetProcAddress(LHandle, 'EVP_PKEY_fromdata');
  @pf_EVP_CIPHER_CTX_set_flags := _G('EVP_CIPHER_CTX_set_flags');
  @pf_EVP_CIPHER_CTX_new   := _G('EVP_CIPHER_CTX_new');
  @pf_EVP_CIPHER_CTX_free  := _G('EVP_CIPHER_CTX_free');
  @pf_EVP_EncryptInit_ex   := _G('EVP_EncryptInit_ex');
  @pf_EVP_EncryptUpdate    := _G('EVP_EncryptUpdate');
  @pf_EVP_EncryptFinal_ex  := _G('EVP_EncryptFinal_ex');
  @pf_EVP_DecryptInit_ex   := _G('EVP_DecryptInit_ex');
  @pf_EVP_DecryptUpdate    := _G('EVP_DecryptUpdate');
  @pf_EVP_DecryptFinal_ex  := _G('EVP_DecryptFinal_ex');
  @pf_EVP_CIPHER_CTX_ctrl  := _G('EVP_CIPHER_CTX_ctrl');
  @pf_RAND_bytes           := _G('RAND_bytes');
  @pf_EVP_sha1             := _G('EVP_sha1');
  @pf_EVP_PKEY_encrypt_init := _G('EVP_PKEY_encrypt_init');
  @pf_EVP_PKEY_encrypt     := _G('EVP_PKEY_encrypt');
  @pf_EVP_PKEY_decrypt_init := _G('EVP_PKEY_decrypt_init');
  @pf_EVP_PKEY_decrypt     := _G('EVP_PKEY_decrypt');
  @pf_EVP_PKEY_CTX_set_rsa_oaep_md := _G('EVP_PKEY_CTX_set_rsa_oaep_md');
  @pf_EVP_PKEY_CTX_set_rsa_mgf1_md := _G('EVP_PKEY_CTX_set_rsa_mgf1_md');
  @pf_EVP_PKEY_CTX_new     := _G('EVP_PKEY_CTX_new');

  FLoaded := True;
end;

const
  NID_secp384r1 = 715;
  NID_secp521r1 = 716;

function _GenerateECKeyByNid(const ACurveNid: Integer): PEVP_PKEY;
var
  LCtx: Pointer;
begin
  Result := nil;
  LCtx := pf_EVP_PKEY_CTX_new_id(EVP_PKEY_EC, nil);
  if (LCtx = nil) then raise EOpenSSLCrypto.Create('EVP_PKEY_CTX_new_id failed');
  try
    if pf_EVP_PKEY_keygen_init(LCtx) <= 0 then
      raise EOpenSSLCrypto.Create('EVP_PKEY_keygen_init failed');
    if pf_EVP_PKEY_CTX_ctrl(LCtx, EVP_PKEY_EC,
         EVP_PKEY_OP_PARAMGEN or EVP_PKEY_OP_KEYGEN,
         EVP_PKEY_CTRL_EC_PARAMGEN_CURVE_NID, ACurveNid, nil) <= 0 then
      raise EOpenSSLCrypto.Create('set EC paramgen curve failed');
    if pf_EVP_PKEY_keygen(LCtx, Result) <= 0 then
      raise EOpenSSLCrypto.Create('EVP_PKEY_keygen failed');
  finally
    pf_EVP_PKEY_CTX_free(LCtx);
  end;
end;

class function TOpenSSLCrypto.GenerateP256Key: PEVP_PKEY;
var
  LCtx: Pointer;
begin
  EnsureLoaded;
  Result := nil;
  LCtx := pf_EVP_PKEY_CTX_new_id(EVP_PKEY_EC, nil);
  if (LCtx = nil) then
    raise EOpenSSLCrypto.Create('EVP_PKEY_CTX_new_id failed');
  try
    if pf_EVP_PKEY_keygen_init(LCtx) <= 0 then
      raise EOpenSSLCrypto.Create('EVP_PKEY_keygen_init failed');

    // EVP_PKEY_CTX_set_ec_paramgen_curve_nid 의 매크로 전개.
    if pf_EVP_PKEY_CTX_ctrl(LCtx, EVP_PKEY_EC,
         EVP_PKEY_OP_PARAMGEN or EVP_PKEY_OP_KEYGEN,
         EVP_PKEY_CTRL_EC_PARAMGEN_CURVE_NID,
         NID_X9_62_prime256v1, nil) <= 0 then
      raise EOpenSSLCrypto.Create('set EC paramgen curve failed');

    if pf_EVP_PKEY_keygen(LCtx, Result) <= 0 then
    begin
      Result := nil;
      raise EOpenSSLCrypto.Create('EVP_PKEY_keygen failed');
    end;
  finally
    pf_EVP_PKEY_CTX_free(LCtx);
  end;
end;

class procedure TOpenSSLCrypto.GetECPublicXY(const APKey: PEVP_PKEY; out AX, AY: TBytes);
var
  LBuf: array[0..255] of Byte;
  LLen: NativeUInt;
begin
  EnsureLoaded;
  LLen := 0;
  // OSSL_PKEY_PARAM_PUB_KEY = "pub" 의 비압축 옥텟(0x04 || X || Y).
  if pf_EVP_PKEY_get_octet_string_param(APKey, 'pub',
       @LBuf[0], SizeOf(LBuf), LLen) <= 0 then
    raise EOpenSSLCrypto.Create('get pub octet failed');
  if (LLen < 65) or (LBuf[0] <> $04) then
    raise EOpenSSLCrypto.Create('unexpected EC pub format');

  SetLength(AX, 32);
  SetLength(AY, 32);
  Move(LBuf[1], AX[0], 32);
  Move(LBuf[33], AY[0], 32);
end;

class procedure TOpenSSLCrypto.GetRsaPublicNE(const APKey: PEVP_PKEY; out AN, AE: TBytes);

  function ReadBn(const AName: PAnsiChar): TBytes;
  var
    LBn: Pointer;
  begin
    LBn := nil;
    if pf_EVP_PKEY_get_bn_param(APKey, AName, LBn) <= 0 then
      raise EOpenSSLCrypto.Create('get RSA param failed');
    try
      SetLength(Result, (pf_BN_num_bits(LBn) + 7) div 8);
      if Length(Result) > 0 then
        pf_BN_bn2bin(LBn, @Result[0]);
    finally
      pf_BN_free(LBn);
    end;
  end;

begin
  EnsureLoaded;
  AN := ReadBn('n');
  AE := ReadBn('e');
end;

class function TOpenSSLCrypto.GetECPrivateRaw(const APKey: PEVP_PKEY): TBytes;
var
  LBn: Pointer;
  LNumBytes: Integer;
  LTmp: TBytes;
begin
  EnsureLoaded;
  LBn := nil;
  if pf_EVP_PKEY_get_bn_param(APKey, 'priv', LBn) <= 0 then
    raise EOpenSSLCrypto.Create('get priv BN failed');
  try
    LNumBytes := (pf_BN_num_bits(LBn) + 7) div 8;
    if (LNumBytes <= 0) or (LNumBytes > 32) then
      raise EOpenSSLCrypto.Create('invalid priv size');
    SetLength(LTmp, LNumBytes);
    pf_BN_bn2bin(LBn, @LTmp[0]);
    // 좌측 0-padding 으로 32 byte 정렬
    SetLength(Result, 32);
    FillChar(Result[0], 32, 0);
    Move(LTmp[0], Result[32 - LNumBytes], LNumBytes);
  finally
    pf_BN_free(LBn);
  end;
end;

class function TOpenSSLCrypto.PrivateKeyToPem(const APKey: PEVP_PKEY): string;
var
  LBio: PBIO;
  LBuf: TBytes;
  LRead: Integer;
  LSb: TStringBuilder;
  LChunk: array[0..4095] of AnsiChar;
begin
  EnsureLoaded;
  LBio := pf_BIO_new(pf_BIO_s_mem);
  if (LBio = nil) then raise EOpenSSLCrypto.Create('BIO_new failed');
  try
    if pf_PEM_write_bio_PrivateKey(LBio, APKey, nil, nil, 0, nil, nil) <= 0 then
      raise EOpenSSLCrypto.Create('PEM_write_bio_PrivateKey failed');

    LSb := TStringBuilder.Create;
    try
      repeat
        LRead := pf_BIO_read(LBio, @LChunk[0], SizeOf(LChunk));
        if (LRead > 0) then
        begin
          SetLength(LBuf, LRead);
          Move(LChunk[0], LBuf[0], LRead);
          LSb.Append(TEncoding.ASCII.GetString(LBuf));
        end;
      until (LRead <= 0);
      Result := LSb.ToString;
    finally
      LSb.Free;
    end;
  finally
    pf_BIO_free(LBio);
  end;
end;

class function TOpenSSLCrypto.PemToPrivateKey(const APem: string): PEVP_PKEY;
var
  LBytes: TBytes;
  LBio: PBIO;
begin
  EnsureLoaded;
  LBytes := TEncoding.ASCII.GetBytes(APem);
  if (Length(LBytes) = 0) then Exit(nil);
  LBio := pf_BIO_new_mem_buf(@LBytes[0], Length(LBytes));
  if (LBio = nil) then Exit(nil);
  try
    Result := pf_PEM_read_bio_PrivateKey(LBio, nil, nil, nil);
  finally
    pf_BIO_free(LBio);
  end;
end;

class function TOpenSSLCrypto.GenerateP384Key: PEVP_PKEY;
begin
  EnsureLoaded;
  Result := _GenerateECKeyByNid(NID_secp384r1);
end;

class function TOpenSSLCrypto.GenerateP521Key: PEVP_PKEY;
begin
  EnsureLoaded;
  Result := _GenerateECKeyByNid(NID_secp521r1);
end;

function _ParseDerEcdsa(const ADer: TBytes; out AR, AS_: TBytes): Boolean;
var
  P, LTotal, LRLen, LSLen: Integer;
begin
  Result := False;
  if (Length(ADer) < 8) or (ADer[0] <> $30) then Exit;
  P := 1;
  if (ADer[P] and $80) <> 0 then
  begin
    var LLB := ADer[P] and $7F;
    if (LLB <> 1) and (LLB <> 2) then Exit;
    if (LLB = 1) then
    begin Inc(P); LTotal := ADer[P]; end
    else
    begin
      Inc(P);
      LTotal := (Integer(ADer[P]) shl 8) or Integer(ADer[P + 1]);
      Inc(P);
    end;
  end
  else
    LTotal := ADer[P];
  Inc(P);
  if (LTotal + P > Length(ADer)) then Exit;

  if (ADer[P] <> $02) then Exit;
  Inc(P);
  LRLen := ADer[P]; Inc(P);
  if (LRLen <= 0) or (P + LRLen > Length(ADer)) then Exit;
  SetLength(AR, LRLen);
  Move(ADer[P], AR[0], LRLen);
  Inc(P, LRLen);

  if (ADer[P] <> $02) then Exit;
  Inc(P);
  LSLen := ADer[P]; Inc(P);
  if (LSLen <= 0) or (P + LSLen > Length(ADer)) then Exit;
  SetLength(AS_, LSLen);
  Move(ADer[P], AS_[0], LSLen);

  Result := True;
end;

function _PadComponent(const ABn: TBytes; const ALen: Integer): TBytes;
var
  LStart: Integer;
  LCopy: Integer;
begin
  LStart := 0;
  while (LStart < Length(ABn) - 1) and (ABn[LStart] = 0) do Inc(LStart);
  LCopy := Length(ABn) - LStart;
  if (LCopy > ALen) then
    raise EOpenSSLCrypto.CreateFmt('ECDSA component > %d bytes', [ALen]);
  SetLength(Result, ALen);
  FillChar(Result[0], ALen, 0);
  Move(ABn[LStart], Result[ALen - LCopy], LCopy);
end;

function _SignECDSAGeneric(const APKey: PEVP_PKEY; const AMsg: TBytes;
  const AMd: Pointer; const AComponentLen: Integer): TBytes;
var
  LMdCtx: Pointer;
  LSigLen: NativeUInt;
  LDer, LR, LS, LRp, LSp: TBytes;
begin
  LMdCtx := pf_EVP_MD_CTX_new;
  if (LMdCtx = nil) then raise EOpenSSLCrypto.Create('EVP_MD_CTX_new failed');
  try
    if pf_EVP_DigestSignInit(LMdCtx, nil, AMd, nil, APKey) <= 0 then
      raise EOpenSSLCrypto.Create('EVP_DigestSignInit failed');
    if pf_EVP_DigestUpdate(LMdCtx, Pointer(AMsg), Length(AMsg)) <= 0 then
      raise EOpenSSLCrypto.Create('EVP_DigestUpdate failed');

    LSigLen := 0;
    if pf_EVP_DigestSignFinal(LMdCtx, nil, LSigLen) <= 0 then
      raise EOpenSSLCrypto.Create('EVP_DigestSignFinal(size) failed');
    SetLength(LDer, LSigLen);
    if pf_EVP_DigestSignFinal(LMdCtx, @LDer[0], LSigLen) <= 0 then
      raise EOpenSSLCrypto.Create('EVP_DigestSignFinal(sign) failed');
    SetLength(LDer, LSigLen);

    if not _ParseDerEcdsa(LDer, LR, LS) then
      raise EOpenSSLCrypto.Create('ECDSA DER parse failed');
    LRp := _PadComponent(LR, AComponentLen);
    LSp := _PadComponent(LS, AComponentLen);
    SetLength(Result, AComponentLen * 2);
    Move(LRp[0], Result[0], AComponentLen);
    Move(LSp[0], Result[AComponentLen], AComponentLen);
  finally
    pf_EVP_MD_CTX_free(LMdCtx);
  end;
end;

function _RawToDer(const AR, AS_: TBytes): TBytes;

  procedure _Trim(const ASrc: TBytes; out ADst: TBytes);
  var
    LStart, LExtra: Integer;
  begin
    LStart := 0;
    while (LStart < Length(ASrc) - 1) and (ASrc[LStart] = 0) do Inc(LStart);
    LExtra := 0;
    if (ASrc[LStart] and $80) <> 0 then LExtra := 1;
    SetLength(ADst, Length(ASrc) - LStart + LExtra);
    if (LExtra = 1) then ADst[0] := 0;
    Move(ASrc[LStart], ADst[LExtra], Length(ASrc) - LStart);
  end;

var
  LR, LS: TBytes;
  LTotal, LHdrLen: Integer;
begin
  _Trim(AR, LR);
  _Trim(AS_, LS);
  LTotal := 2 + Length(LR) + 2 + Length(LS);
  if (LTotal < 128) then
  begin
    SetLength(Result, 2 + LTotal);
    Result[0] := $30;
    Result[1] := LTotal;
    LHdrLen := 2;
  end
  else
  begin
    SetLength(Result, 3 + LTotal);
    Result[0] := $30;
    Result[1] := $81;
    Result[2] := LTotal;
    LHdrLen := 3;
  end;
  Result[LHdrLen] := $02;
  Result[LHdrLen + 1] := Length(LR);
  Move(LR[0], Result[LHdrLen + 2], Length(LR));
  Result[LHdrLen + 2 + Length(LR)] := $02;
  Result[LHdrLen + 3 + Length(LR)] := Length(LS);
  Move(LS[0], Result[LHdrLen + 4 + Length(LR)], Length(LS));
end;

function _VerifyECDSAGeneric(const APKey: PEVP_PKEY; const AMsg, ASigRaw: TBytes;
  const AMd: Pointer; const AComponentLen: Integer): Boolean;
var
  LMdCtx: Pointer;
  LR, LS, LDer: TBytes;
begin
  Result := False;
  if (Length(ASigRaw) <> AComponentLen * 2) then Exit;
  SetLength(LR, AComponentLen); Move(ASigRaw[0], LR[0], AComponentLen);
  SetLength(LS, AComponentLen); Move(ASigRaw[AComponentLen], LS[0], AComponentLen);
  LDer := _RawToDer(LR, LS);

  LMdCtx := pf_EVP_MD_CTX_new;
  if (LMdCtx = nil) then Exit;
  try
    if pf_EVP_DigestVerifyInit2(LMdCtx, nil, AMd, nil, APKey) <= 0 then Exit;
    if pf_EVP_DigestUpdate(LMdCtx, Pointer(AMsg), Length(AMsg)) <= 0 then Exit;
    Result := pf_EVP_DigestVerifyFinal(LMdCtx, @LDer[0], Length(LDer)) = 1;
  finally
    pf_EVP_MD_CTX_free(LMdCtx);
  end;
end;

class function TOpenSSLCrypto.SignES384(const APKey: PEVP_PKEY; const AMsg: TBytes): TBytes;
begin
  EnsureLoaded;
  Result := _SignECDSAGeneric(APKey, AMsg, pf_EVP_sha384, 48);
end;

class function TOpenSSLCrypto.VerifyES384(const APKey: PEVP_PKEY; const AMsg, ASigRaw: TBytes): Boolean;
begin
  EnsureLoaded;
  Result := _VerifyECDSAGeneric(APKey, AMsg, ASigRaw, pf_EVP_sha384, 48);
end;

class function TOpenSSLCrypto.SignES512(const APKey: PEVP_PKEY; const AMsg: TBytes): TBytes;
begin
  EnsureLoaded;
  Result := _SignECDSAGeneric(APKey, AMsg, pf_EVP_sha512, 66);
end;

class function TOpenSSLCrypto.VerifyES512(const APKey: PEVP_PKEY; const AMsg, ASigRaw: TBytes): Boolean;
begin
  EnsureLoaded;
  Result := _VerifyECDSAGeneric(APKey, AMsg, ASigRaw, pf_EVP_sha512, 66);
end;

const
  NID_ED25519 = 1087;
  EVP_PKEY_ED25519_  = NID_ED25519;
  EVP_PKEY_RSA_      = 6;
  RSA_PKCS1_PSS_PADDING_ = 6;
  EVP_PKEY_CTRL_RSA_PADDING_     = EVP_PKEY_ALG_CTRL + 1;
  EVP_PKEY_CTRL_RSA_PSS_SALTLEN_ = EVP_PKEY_ALG_CTRL + 2;
  RSA_PSS_SALTLEN_DIGEST = -1;
  EVP_PKEY_OP_TYPE_SIG = 248;   // sign|verify|verifyrecover|signctx|verifyctx

class function TOpenSSLCrypto.GenerateEd25519Key: PEVP_PKEY;
var
  LCtx: Pointer;
begin
  EnsureLoaded;
  Result := nil;
  LCtx := pf_EVP_PKEY_CTX_new_id(EVP_PKEY_ED25519_, nil);
  if (LCtx = nil) then raise EOpenSSLCrypto.Create('Ed25519 CTX_new_id failed');
  try
    if pf_EVP_PKEY_keygen_init(LCtx) <= 0 then
      raise EOpenSSLCrypto.Create('Ed25519 keygen_init failed');
    if pf_EVP_PKEY_keygen(LCtx, Result) <= 0 then
      raise EOpenSSLCrypto.Create('Ed25519 keygen failed');
  finally
    pf_EVP_PKEY_CTX_free(LCtx);
  end;
end;

type
  TOsslParam = record
    Key: PAnsiChar;
    DataType: Cardinal;
    Data: Pointer;
    DataSize: NativeUInt;
    ReturnSize: NativeUInt;
  end;

class function TOpenSSLCrypto.GenerateRsaKey(const ABits: Integer): PEVP_PKEY;
var
  LCtx: Pointer;
  LBits: Cardinal;
  LParams: array[0..1] of TOsslParam;
begin
  EnsureLoaded;

  // 1) EVP_RSA_gen 가능하면 단축 호출.
  if Assigned(pf_EVP_RSA_gen) then
  begin
    Result := pf_EVP_RSA_gen(ABits);
    if (Result <> nil) then Exit;
  end;

  // 2) Polyfill: EVP_PKEY_CTX + OSSL_PARAM("bits", uint)
  if not Assigned(pf_EVP_PKEY_CTX_set_params) then
    raise EOpenSSLCrypto.Create('Neither EVP_RSA_gen nor EVP_PKEY_CTX_set_params available '
      + '— PemToPrivateKey 로 외부 RSA PEM 사용');

  // 주의: OpenSSL 3 에서 EVP_RSA_gen 은 매크로라 내보내지 않고, CTX_new_id(RSA) 는 공급자 구성에 따라 nil 이다 —
  //   이름으로 고르는 3.0 방식을 먼저 쓴다.
  LCtx := nil;
  if Assigned(pf_EVP_PKEY_CTX_new_from_name) then
    LCtx := pf_EVP_PKEY_CTX_new_from_name(nil, 'RSA', nil);
  if (LCtx = nil) then
    LCtx := pf_EVP_PKEY_CTX_new_id(EVP_PKEY_RSA_, nil);
  if (LCtx = nil) then raise EOpenSSLCrypto.Create('RSA CTX_new_id failed');
  try
    if pf_EVP_PKEY_keygen_init(LCtx) <= 0 then
      raise EOpenSSLCrypto.Create('RSA keygen_init failed');

    LBits := ABits;
    LParams[0].Key := 'bits';
    LParams[0].DataType := OSSL_PARAM_UNSIGNED_INTEGER;
    LParams[0].Data := @LBits;
    LParams[0].DataSize := SizeOf(LBits);
    LParams[0].ReturnSize := 0;
    LParams[1] := Default(TOsslParam);   // OSSL_PARAM_END

    if pf_EVP_PKEY_CTX_set_params(LCtx, @LParams[0]) <= 0 then
      raise EOpenSSLCrypto.Create('CTX_set_params(bits) failed');

    Result := nil;
    if pf_EVP_PKEY_keygen(LCtx, Result) <= 0 then
      raise EOpenSSLCrypto.Create('RSA keygen failed');
  finally
    pf_EVP_PKEY_CTX_free(LCtx);
  end;
end;

class function TOpenSSLCrypto.SignEd25519(const APKey: PEVP_PKEY; const AMsg: TBytes): TBytes;
var
  LMdCtx: Pointer;
  LSigLen: NativeUInt;
  LPctx: Pointer;
begin
  EnsureLoaded;
  LMdCtx := pf_EVP_MD_CTX_new;
  if (LMdCtx = nil) then raise EOpenSSLCrypto.Create('MD_CTX_new failed');
  try
    LPctx := nil;
    // Ed25519 는 hash 알고 NULL 로 전달(키 타입이 prehash 결정).
    if pf_EVP_DigestSignInit(LMdCtx, @LPctx, nil, nil, APKey) <= 0 then
      raise EOpenSSLCrypto.Create('Ed25519 DigestSignInit failed');

    LSigLen := 64;   // Ed25519 표준 서명 길이
    SetLength(Result, LSigLen);
    if pf_EVP_DigestSign(LMdCtx, @Result[0], LSigLen,
       Pointer(AMsg), Length(AMsg)) <= 0 then
      raise EOpenSSLCrypto.Create('Ed25519 DigestSign failed');
    SetLength(Result, LSigLen);
  finally
    pf_EVP_MD_CTX_free(LMdCtx);
  end;
end;

class function TOpenSSLCrypto.VerifyEd25519(const APKey: PEVP_PKEY; const AMsg, ASig: TBytes): Boolean;
var
  LMdCtx: Pointer;
  LPctx: Pointer;
begin
  EnsureLoaded;
  Result := False;
  if (Length(ASig) <> 64) then Exit;
  LMdCtx := pf_EVP_MD_CTX_new;
  if (LMdCtx = nil) then Exit;
  try
    LPctx := nil;
    if pf_EVP_DigestVerifyInit2(LMdCtx, @LPctx, nil, nil, APKey) <= 0 then Exit;
    Result := pf_EVP_DigestVerify(LMdCtx, @ASig[0], Length(ASig),
      Pointer(AMsg), Length(AMsg)) = 1;
  finally
    pf_EVP_MD_CTX_free(LMdCtx);
  end;
end;

class function TOpenSSLCrypto.SignPS256(const APKey: PEVP_PKEY; const AMsg: TBytes): TBytes;
var
  LMdCtx: Pointer;
  LSigLen: NativeUInt;
  LPctx: Pointer;
begin
  EnsureLoaded;
  LMdCtx := pf_EVP_MD_CTX_new;
  if (LMdCtx = nil) then raise EOpenSSLCrypto.Create('MD_CTX_new failed');
  try
    LPctx := nil;
    if pf_EVP_DigestSignInit(LMdCtx, @LPctx, pf_EVP_sha256, nil, APKey) <= 0 then
      raise EOpenSSLCrypto.Create('PS256 DigestSignInit failed');
    // PSS padding + saltlen (OpenSSL 3.x 직접 함수 호출, ctrl 매크로 대신)
    if Assigned(pf_EVP_PKEY_CTX_set_rsa_padding) then
    begin
      if pf_EVP_PKEY_CTX_set_rsa_padding(LPctx, RSA_PKCS1_PSS_PADDING_) <= 0 then
        raise EOpenSSLCrypto.Create('set RSA-PSS padding failed');
      if pf_EVP_PKEY_CTX_set_rsa_pss_saltlen(LPctx, RSA_PSS_SALTLEN_DIGEST) <= 0 then
        raise EOpenSSLCrypto.Create('set RSA-PSS salt length failed');
    end
    else
    begin
      if pf_EVP_PKEY_CTX_ctrl(LPctx, EVP_PKEY_RSA_, -1,
           EVP_PKEY_CTRL_RSA_PADDING_, RSA_PKCS1_PSS_PADDING_, nil) <= 0 then
        raise EOpenSSLCrypto.Create('set RSA-PSS padding failed');
      if pf_EVP_PKEY_CTX_ctrl(LPctx, EVP_PKEY_RSA_, EVP_PKEY_OP_TYPE_SIG,
           EVP_PKEY_CTRL_RSA_PSS_SALTLEN_, RSA_PSS_SALTLEN_DIGEST, nil) <= 0 then
        raise EOpenSSLCrypto.Create('set RSA-PSS salt length failed');
    end;

    if pf_EVP_DigestUpdate(LMdCtx, Pointer(AMsg), Length(AMsg)) <= 0 then
      raise EOpenSSLCrypto.Create('DigestUpdate failed');
    LSigLen := 0;
    if pf_EVP_DigestSignFinal(LMdCtx, nil, LSigLen) <= 0 then
      raise EOpenSSLCrypto.Create('PS256 size probe failed');
    SetLength(Result, LSigLen);
    if pf_EVP_DigestSignFinal(LMdCtx, @Result[0], LSigLen) <= 0 then
      raise EOpenSSLCrypto.Create('PS256 sign failed');
    SetLength(Result, LSigLen);
  finally
    pf_EVP_MD_CTX_free(LMdCtx);
  end;
end;

class function TOpenSSLCrypto.VerifyPS256(const APKey: PEVP_PKEY; const AMsg, ASig: TBytes): Boolean;
var
  LMdCtx: Pointer;
  LPctx: Pointer;
begin
  Result := False;
  // 서명은 남이 보낸 값이다 — 빈 서명은 @ASig[0] 를 읽기 전에 거부한다.
  if (Length(ASig) = 0) or (APKey = nil) then Exit;
  EnsureLoaded;
  LMdCtx := pf_EVP_MD_CTX_new;
  if (LMdCtx = nil) then Exit;
  try
    LPctx := nil;
    if pf_EVP_DigestVerifyInit2(LMdCtx, @LPctx, pf_EVP_sha256, nil, APKey) <= 0 then Exit;
    if Assigned(pf_EVP_PKEY_CTX_set_rsa_padding) then
    begin
      if pf_EVP_PKEY_CTX_set_rsa_padding(LPctx, RSA_PKCS1_PSS_PADDING_) <= 0 then Exit;
      if pf_EVP_PKEY_CTX_set_rsa_pss_saltlen(LPctx, RSA_PSS_SALTLEN_DIGEST) <= 0 then Exit;
    end
    else
    begin
      if pf_EVP_PKEY_CTX_ctrl(LPctx, EVP_PKEY_RSA_, -1,
           EVP_PKEY_CTRL_RSA_PADDING_, RSA_PKCS1_PSS_PADDING_, nil) <= 0 then Exit;
      if pf_EVP_PKEY_CTX_ctrl(LPctx, EVP_PKEY_RSA_, EVP_PKEY_OP_TYPE_SIG,
           EVP_PKEY_CTRL_RSA_PSS_SALTLEN_, RSA_PSS_SALTLEN_DIGEST, nil) <= 0 then Exit;
    end;
    if pf_EVP_DigestUpdate(LMdCtx, Pointer(AMsg), Length(AMsg)) <= 0 then Exit;
    Result := pf_EVP_DigestVerifyFinal(LMdCtx, @ASig[0], Length(ASig)) = 1;
  finally
    pf_EVP_MD_CTX_free(LMdCtx);
  end;
end;

const
  EVP_CTRL_AEAD_SET_IVLEN = $9;
  EVP_CTRL_AEAD_GET_TAG = $10;
  EVP_CTRL_AEAD_SET_TAG = $11;

class function TOpenSSLCrypto.RandomBytes(const ALen: Integer): TBytes;
begin
  EnsureLoaded;
  SetLength(Result, ALen);
  if (ALen <= 0) then Exit;
  if pf_RAND_bytes(@Result[0], ALen) <> 1 then
    raise EOpenSSLCrypto.Create('RAND_bytes failed');
end;

class function TOpenSSLCrypto.AesGcmEncrypt(const AKey, AIv, APlaintext, AAad: TBytes;
  out AOutTag: TBytes): TBytes;
var
  LCtx: Pointer;
  LCipher: Pointer;
  LOutLen, LFinalLen: Integer;
  LPos: Integer;
  LDummy: Integer;
begin
  EnsureLoaded;
  case Length(AKey) of
    16: LCipher := pf_EVP_aes_128_gcm;
    24: LCipher := pf_EVP_aes_192_gcm;
    32: LCipher := pf_EVP_aes_256_gcm;
  else
    raise EOpenSSLCrypto.Create('AES-GCM key must be 16/24/32 bytes');
  end;
  LCtx := pf_EVP_CIPHER_CTX_new;
  if (LCtx = nil) then raise EOpenSSLCrypto.Create('EVP_CIPHER_CTX_new failed');
  try
    if pf_EVP_EncryptInit_ex(LCtx, LCipher, nil, nil, nil) <> 1 then
      raise EOpenSSLCrypto.Create('EncryptInit(cipher) failed');
    if pf_EVP_CIPHER_CTX_ctrl(LCtx, EVP_CTRL_AEAD_SET_IVLEN, Length(AIv), nil) <> 1 then
      raise EOpenSSLCrypto.Create('Set IV length failed');
    if pf_EVP_EncryptInit_ex(LCtx, nil, nil, @AKey[0], @AIv[0]) <> 1 then
      raise EOpenSSLCrypto.Create('EncryptInit(key/iv) failed');

    // AAD 입력(outBuf=nil 로 update)
    if (Length(AAad) > 0) then
    begin
      LDummy := 0;
      if pf_EVP_EncryptUpdate(LCtx, nil, LDummy, @AAad[0], Length(AAad)) <> 1 then
        raise EOpenSSLCrypto.Create('EncryptUpdate(AAD) failed');
    end;

    SetLength(Result, Length(APlaintext) + 16);   // GCM 은 동일 크기 + 일부 padding 여유
    LPos := 0;
    LOutLen := 0;
    if (Length(APlaintext) > 0) then
    begin
      if pf_EVP_EncryptUpdate(LCtx, @Result[0], LOutLen,
           @APlaintext[0], Length(APlaintext)) <> 1 then
        raise EOpenSSLCrypto.Create('EncryptUpdate failed');
      LPos := LOutLen;
    end;
    LFinalLen := 0;
    if pf_EVP_EncryptFinal_ex(LCtx, @Result[LPos], LFinalLen) <> 1 then
      raise EOpenSSLCrypto.Create('EncryptFinal failed');
    SetLength(Result, LPos + LFinalLen);

    SetLength(AOutTag, 16);
    if pf_EVP_CIPHER_CTX_ctrl(LCtx, EVP_CTRL_AEAD_GET_TAG, 16, @AOutTag[0]) <> 1 then
      raise EOpenSSLCrypto.Create('Get GCM tag failed');
  finally
    pf_EVP_CIPHER_CTX_free(LCtx);
  end;
end;

class function TOpenSSLCrypto.AesGcmDecrypt(const AKey, AIv, ACiphertext, AAad, ATag: TBytes): TBytes;
var
  LCtx: Pointer;
  LCipher: Pointer;
  LOutLen, LFinalLen: Integer;
  LPos: Integer;
  LDummy: Integer;
  LOk: Boolean;
begin
  EnsureLoaded;
  Result := nil;
  if (Length(ATag) <> 16) then Exit;
  case Length(AKey) of
    16: LCipher := pf_EVP_aes_128_gcm;
    24: LCipher := pf_EVP_aes_192_gcm;
    32: LCipher := pf_EVP_aes_256_gcm;
  else Exit;
  end;
  LCtx := pf_EVP_CIPHER_CTX_new;
  if (LCtx = nil) then Exit;
  LOk := False;
  try
    if pf_EVP_DecryptInit_ex(LCtx, LCipher, nil, nil, nil) <> 1 then Exit;
    if pf_EVP_CIPHER_CTX_ctrl(LCtx, EVP_CTRL_AEAD_SET_IVLEN, Length(AIv), nil) <> 1 then Exit;
    if pf_EVP_DecryptInit_ex(LCtx, nil, nil, @AKey[0], @AIv[0]) <> 1 then Exit;

    if (Length(AAad) > 0) then
    begin
      LDummy := 0;
      if pf_EVP_DecryptUpdate(LCtx, nil, LDummy, @AAad[0], Length(AAad)) <> 1 then Exit;
    end;

    SetLength(Result, Length(ACiphertext) + 16);
    LPos := 0;
    LOutLen := 0;
    if (Length(ACiphertext) > 0) then
    begin
      if pf_EVP_DecryptUpdate(LCtx, @Result[0], LOutLen,
           @ACiphertext[0], Length(ACiphertext)) <> 1 then Exit;
      LPos := LOutLen;
    end;

    // tag 설정(Final 전)
    if pf_EVP_CIPHER_CTX_ctrl(LCtx, EVP_CTRL_AEAD_SET_TAG, 16, @ATag[0]) <> 1 then Exit;

    LFinalLen := 0;
    if pf_EVP_DecryptFinal_ex(LCtx, @Result[LPos], LFinalLen) <> 1 then Exit;   // tag 검증 실패
    SetLength(Result, LPos + LFinalLen);
    LOk := True;
  finally
    pf_EVP_CIPHER_CTX_free(LCtx);
    // 주의: <b>실패하면 어느 단계든 nil 을 돌려준다.</b> 버퍼를 잡은 뒤(DecryptUpdate 이후) 실패하면 검증되지 않은
    //   평문(또는 빈 버퍼)이 그대로 나가, 호출자가 nil 검사만으로는 위조를 가려내지 못한다.
    if not LOk then
    begin
      Result := nil;
    end;
  end;
end;

class function TOpenSSLCrypto.ExchangeDecryptUpdate(const AFn: Pointer): Pointer;
begin
  // 먼저 로드한다 — 그래야 나중의 첫 로드가 바꾼 포인터를 덮어쓰지 않는다
  EnsureLoaded;
  Result := @pf_EVP_DecryptUpdate;
  @pf_EVP_DecryptUpdate := AFn;
end;

const
  RSA_PKCS1_OAEP_PADDING_ = 4;

function _SelectMd(const AHashName: string): Pointer;
begin
  if SameText(AHashName, 'SHA1') then Result := pf_EVP_sha1()
  else if SameText(AHashName, 'SHA256') then Result := pf_EVP_sha256()
  else if SameText(AHashName, 'SHA384') then Result := pf_EVP_sha384()
  else if SameText(AHashName, 'SHA512') then Result := pf_EVP_sha512()
  else Result := pf_EVP_sha1();
end;

class function TOpenSSLCrypto.RsaOaepEncrypt(const APubKey: PEVP_PKEY;
  const AData: TBytes; const AHash: string): TBytes;
var
  LCtx: Pointer;
  LOutLen: NativeUInt;
  LMd: Pointer;
begin
  EnsureLoaded;
  Result := nil;
  if (APubKey = nil) or (Length(AData) = 0) then Exit;
  LMd := _SelectMd(AHash);

  LCtx := pf_EVP_PKEY_CTX_new(APubKey, nil);
  if (LCtx = nil) then raise EOpenSSLCrypto.Create('EVP_PKEY_CTX_new failed');
  try
    if pf_EVP_PKEY_encrypt_init(LCtx) <= 0 then
      raise EOpenSSLCrypto.Create('encrypt_init failed');
    if pf_EVP_PKEY_CTX_set_rsa_padding(LCtx, RSA_PKCS1_OAEP_PADDING_) <= 0 then
      raise EOpenSSLCrypto.Create('set OAEP padding failed');
    if pf_EVP_PKEY_CTX_set_rsa_oaep_md(LCtx, LMd) <= 0 then
      raise EOpenSSLCrypto.Create('set OAEP md failed');
    if pf_EVP_PKEY_CTX_set_rsa_mgf1_md(LCtx, LMd) <= 0 then
      raise EOpenSSLCrypto.Create('set MGF1 md failed');

    LOutLen := 0;
    if pf_EVP_PKEY_encrypt(LCtx, nil, LOutLen, @AData[0], Length(AData)) <= 0 then
      raise EOpenSSLCrypto.Create('encrypt size probe failed');
    SetLength(Result, LOutLen);
    if pf_EVP_PKEY_encrypt(LCtx, @Result[0], LOutLen,
         @AData[0], Length(AData)) <= 0 then
      raise EOpenSSLCrypto.Create('encrypt failed');
    SetLength(Result, LOutLen);
  finally
    pf_EVP_PKEY_CTX_free(LCtx);
  end;
end;

class function TOpenSSLCrypto.RsaOaepDecrypt(const APrivKey: PEVP_PKEY;
  const AData: TBytes; const AHash: string): TBytes;
var
  LCtx: Pointer;
  LOutLen: NativeUInt;
  LMd: Pointer;
begin
  EnsureLoaded;
  Result := nil;
  if (APrivKey = nil) or (Length(AData) = 0) then Exit;
  LMd := _SelectMd(AHash);

  LCtx := pf_EVP_PKEY_CTX_new(APrivKey, nil);
  if (LCtx = nil) then Exit;
  try
    if pf_EVP_PKEY_decrypt_init(LCtx) <= 0 then Exit;
    if pf_EVP_PKEY_CTX_set_rsa_padding(LCtx, RSA_PKCS1_OAEP_PADDING_) <= 0 then Exit;
    if pf_EVP_PKEY_CTX_set_rsa_oaep_md(LCtx, LMd) <= 0 then Exit;
    if pf_EVP_PKEY_CTX_set_rsa_mgf1_md(LCtx, LMd) <= 0 then Exit;

    LOutLen := 0;
    if pf_EVP_PKEY_decrypt(LCtx, nil, LOutLen, @AData[0], Length(AData)) <= 0 then Exit;
    SetLength(Result, LOutLen);
    if pf_EVP_PKEY_decrypt(LCtx, @Result[0], LOutLen,
         @AData[0], Length(AData)) <= 0 then
    begin
      Result := nil;
      Exit;
    end;
    SetLength(Result, LOutLen);
  finally
    pf_EVP_PKEY_CTX_free(LCtx);
  end;
end;

const
  EVP_CIPHER_CTX_FLAG_WRAP_ALLOW_ = $1;

const
  EVP_PKEY_PUBLIC_KEY_ = $86;

class function TOpenSSLCrypto.EcDhDeriveSecret(const AMyPriv, APeerPub: PEVP_PKEY): TBytes;
var
  LCtx: Pointer;
  LLen: NativeUInt;
begin
  EnsureLoaded;
  Result := nil;
  if (AMyPriv = nil) or (APeerPub = nil) then Exit;

  LCtx := pf_EVP_PKEY_CTX_new(AMyPriv, nil);
  if (LCtx = nil) then raise EOpenSSLCrypto.Create('CTX_new(my priv) failed');
  try
    if pf_EVP_PKEY_derive_init(LCtx) <= 0 then
      raise EOpenSSLCrypto.Create('derive_init failed');
    if pf_EVP_PKEY_derive_set_peer(LCtx, APeerPub) <= 0 then
      raise EOpenSSLCrypto.Create('derive_set_peer failed');
    LLen := 0;
    if pf_EVP_PKEY_derive(LCtx, nil, LLen) <= 0 then
      raise EOpenSSLCrypto.Create('derive(size) failed');
    SetLength(Result, LLen);
    if pf_EVP_PKEY_derive(LCtx, @Result[0], LLen) <= 0 then
      raise EOpenSSLCrypto.Create('derive failed');
    SetLength(Result, LLen);
  finally
    pf_EVP_PKEY_CTX_free(LCtx);
  end;
end;

class function TOpenSSLCrypto.BuildEcPublicFromOctets(const ACurve: string;
  const APubOctets: TBytes): PEVP_PKEY;
var
  LCtx: Pointer;
  LParams: array[0..2] of TOsslParam;
  LCurve: AnsiString;
begin
  EnsureLoaded;
  Result := nil;
  if (Length(APubOctets) < 1) or (APubOctets[0] <> $04) then Exit;
  if not Assigned(pf_EVP_PKEY_CTX_new_from_name)
     or not Assigned(pf_EVP_PKEY_fromdata) then
    raise EOpenSSLCrypto.Create('EVP_PKEY_fromdata API not available (need OpenSSL 3.0+)');

  LCurve := AnsiString(ACurve);

  LCtx := pf_EVP_PKEY_CTX_new_from_name(nil, 'EC', nil);
  if (LCtx = nil) then raise EOpenSSLCrypto.Create('CTX_new_from_name(EC) failed');
  try
    if pf_EVP_PKEY_fromdata_init(LCtx) <= 0 then
      raise EOpenSSLCrypto.Create('fromdata_init failed');

    LParams[0].Key := 'group';
    LParams[0].DataType := OSSL_PARAM_UTF8_STRING;
    LParams[0].Data := PAnsiChar(LCurve);
    LParams[0].DataSize := Length(LCurve);
    LParams[0].ReturnSize := 0;

    LParams[1].Key := 'pub';
    LParams[1].DataType := OSSL_PARAM_OCTET_STRING;
    LParams[1].Data := @APubOctets[0];
    LParams[1].DataSize := Length(APubOctets);
    LParams[1].ReturnSize := 0;

    LParams[2] := Default(TOsslParam);

    if pf_EVP_PKEY_fromdata(LCtx, Result, EVP_PKEY_PUBLIC_KEY_, @LParams[0]) <= 0 then
      raise EOpenSSLCrypto.Create('fromdata failed');
  finally
    pf_EVP_PKEY_CTX_free(LCtx);
  end;
end;

class function TOpenSSLCrypto.AesCbcEncrypt(const AKey, AIv, APlaintext: TBytes): TBytes;
var
  LCtx: Pointer;
  LOut, LFinal: Integer;
begin
  EnsureLoaded;
  Result := nil;
  if (Length(AKey) <> 32) or (Length(AIv) <> 16) then Exit;
  LCtx := pf_EVP_CIPHER_CTX_new;
  if (LCtx = nil) then Exit;
  try
    if pf_EVP_EncryptInit_ex(LCtx, pf_EVP_aes_256_cbc, nil, @AKey[0], @AIv[0]) <> 1 then Exit;
    SetLength(Result, Length(APlaintext) + 32);
    LOut := 0;
    if (Length(APlaintext) > 0) then
    begin
      if pf_EVP_EncryptUpdate(LCtx, @Result[0], LOut, @APlaintext[0], Length(APlaintext)) <> 1 then
      begin Result := nil; Exit; end;
    end;
    LFinal := 0;
    if pf_EVP_EncryptFinal_ex(LCtx, @Result[LOut], LFinal) <> 1 then
    begin Result := nil; Exit; end;
    SetLength(Result, LOut + LFinal);
  finally
    pf_EVP_CIPHER_CTX_free(LCtx);
  end;
end;

class function TOpenSSLCrypto.AesCbcDecrypt(const AKey, AIv, ACiphertext: TBytes): TBytes;
var
  LCtx: Pointer;
  LOut, LFinal: Integer;
begin
  EnsureLoaded;
  Result := nil;
  if (Length(AKey) <> 32) or (Length(AIv) <> 16) then Exit;
  if (Length(ACiphertext) = 0) or (Length(ACiphertext) mod 16 <> 0) then Exit;
  LCtx := pf_EVP_CIPHER_CTX_new;
  if (LCtx = nil) then Exit;
  try
    if pf_EVP_DecryptInit_ex(LCtx, pf_EVP_aes_256_cbc, nil, @AKey[0], @AIv[0]) <> 1 then Exit;
    SetLength(Result, Length(ACiphertext));
    LOut := 0;
    if pf_EVP_DecryptUpdate(LCtx, @Result[0], LOut, @ACiphertext[0], Length(ACiphertext)) <> 1 then
    begin Result := nil; Exit; end;
    LFinal := 0;
    if pf_EVP_DecryptFinal_ex(LCtx, @Result[LOut], LFinal) <> 1 then
    begin Result := nil; Exit; end;
    SetLength(Result, LOut + LFinal);
  finally
    pf_EVP_CIPHER_CTX_free(LCtx);
  end;
end;

// 키 길이로 EVP_aes_{128,192,256}_cfb128 을 고른다. 길이가 다르거나 함수가 없으면 nil.
function _AesCfbCipher(const AKeyLen: Integer): Pointer;
begin
  Result := nil;
  case AKeyLen of
    16: if Assigned(pf_EVP_aes_128_cfb128) then Result := pf_EVP_aes_128_cfb128;
    24: if Assigned(pf_EVP_aes_192_cfb128) then Result := pf_EVP_aes_192_cfb128;
    32: if Assigned(pf_EVP_aes_256_cfb128) then Result := pf_EVP_aes_256_cfb128;
  end;
end;

class function TOpenSSLCrypto.AesCfb128Encrypt(const AKey, AIv, APlaintext: TBytes): TBytes;
var
  LCtx, LCipher: Pointer;
  LOut, LFinal: Integer;
begin
  EnsureLoaded;
  Result := nil;
  if (Length(AIv) <> 16) then Exit;
  if (Length(APlaintext) = 0) then Exit(nil);
  LCipher := _AesCfbCipher(Length(AKey));
  if (LCipher = nil) then Exit;
  LCtx := pf_EVP_CIPHER_CTX_new;
  if (LCtx = nil) then Exit;
  try
    if pf_EVP_EncryptInit_ex(LCtx, LCipher, nil, @AKey[0], @AIv[0]) <> 1 then Exit;
    SetLength(Result, Length(APlaintext));
    LOut := 0;
    if pf_EVP_EncryptUpdate(LCtx, @Result[0], LOut, @APlaintext[0], Length(APlaintext)) <> 1 then
    begin Result := nil; Exit; end;
    LFinal := 0;
    if pf_EVP_EncryptFinal_ex(LCtx, @Result[LOut], LFinal) <> 1 then
    begin Result := nil; Exit; end;
    SetLength(Result, LOut + LFinal);
  finally
    pf_EVP_CIPHER_CTX_free(LCtx);
  end;
end;

class function TOpenSSLCrypto.AesCfb128Decrypt(const AKey, AIv, ACiphertext: TBytes): TBytes;
var
  LCtx, LCipher: Pointer;
  LOut, LFinal: Integer;
begin
  EnsureLoaded;
  Result := nil;
  if (Length(AIv) <> 16) then Exit;
  if (Length(ACiphertext) = 0) then Exit(nil);
  LCipher := _AesCfbCipher(Length(AKey));
  if (LCipher = nil) then Exit;
  LCtx := pf_EVP_CIPHER_CTX_new;
  if (LCtx = nil) then Exit;
  try
    if pf_EVP_DecryptInit_ex(LCtx, LCipher, nil, @AKey[0], @AIv[0]) <> 1 then Exit;
    SetLength(Result, Length(ACiphertext));
    LOut := 0;
    if pf_EVP_DecryptUpdate(LCtx, @Result[0], LOut, @ACiphertext[0], Length(ACiphertext)) <> 1 then
    begin Result := nil; Exit; end;
    LFinal := 0;
    if pf_EVP_DecryptFinal_ex(LCtx, @Result[LOut], LFinal) <> 1 then
    begin Result := nil; Exit; end;
    SetLength(Result, LOut + LFinal);
  finally
    pf_EVP_CIPHER_CTX_free(LCtx);
  end;
end;

class function TOpenSSLCrypto.Md4Bytes(const AData: TBytes): TBytes;
var
  LCtx: Pointer;
  LOutLen: Cardinal;
begin
  EnsureLoaded;
  Result := nil;
  if (pf_EVP_md4 = nil) then
    raise EOpenSSLCrypto.Create('EVP_md4 not exported by libcrypto');
  LCtx := pf_EVP_MD_CTX_new;
  if (LCtx = nil) then Exit;
  try
    if pf_EVP_DigestInit_ex(LCtx, pf_EVP_md4, nil) <= 0 then Exit;
    if (Length(AData) > 0) then
      if pf_EVP_DigestUpdate(LCtx, @AData[0], Length(AData)) <= 0 then Exit;
    SetLength(Result, 16);
    LOutLen := 16;
    if pf_EVP_DigestFinal_ex(LCtx, @Result[0], LOutLen) <= 0 then
    begin Result := nil; Exit; end;
    SetLength(Result, LOutLen);
  finally
    pf_EVP_MD_CTX_free(LCtx);
  end;
end;

class function TOpenSSLCrypto.Hmac(const AKey, AData: TBytes; const AHashName: string): TBytes;
begin
  if SameText(AHashName, 'SHA256') then
  begin
    Result := THmac.MacBytes(daSHA256, AKey, AData);
  end
  else if SameText(AHashName, 'SHA384') then
  begin
    Result := THmac.MacBytes(daSHA384, AKey, AData);
  end
  else if SameText(AHashName, 'SHA512') then
  begin
    Result := THmac.MacBytes(daSHA512, AKey, AData);
  end
  else
  begin
    raise EOpenSSLCrypto.CreateFmt('Hmac: unknown hash %s', [AHashName]);
  end;
end;

class function TOpenSSLCrypto.AesKeyWrap(const AKek, ACek: TBytes): TBytes;
var
  LCipher, LCtx: Pointer;
  LOut, LFinal: Integer;
begin
  EnsureLoaded;
  Result := nil;
  case Length(AKek) of
    16: LCipher := pf_EVP_aes_128_wrap;
    24: LCipher := pf_EVP_aes_192_wrap;
    32: LCipher := pf_EVP_aes_256_wrap;
  else
    raise EOpenSSLCrypto.Create('AES-KW KEK must be 16/24/32 bytes');
  end;
  if (Length(ACek) mod 8 <> 0) or (Length(ACek) < 16) then
    raise EOpenSSLCrypto.Create('AES-KW CEK must be 8-byte multiple, >= 16');

  LCtx := pf_EVP_CIPHER_CTX_new;
  if (LCtx = nil) then raise EOpenSSLCrypto.Create('CIPHER_CTX_new failed');
  try
    pf_EVP_CIPHER_CTX_set_flags(LCtx, EVP_CIPHER_CTX_FLAG_WRAP_ALLOW_);
    // IV=NULL → 표준 IV (0xA6A6A6A6A6A6A6A6)
    if pf_EVP_EncryptInit_ex(LCtx, LCipher, nil, @AKek[0], nil) <> 1 then
      raise EOpenSSLCrypto.Create('wrap init failed');
    SetLength(Result, Length(ACek) + 16);
    LOut := 0;
    if pf_EVP_EncryptUpdate(LCtx, @Result[0], LOut, @ACek[0], Length(ACek)) <> 1 then
      raise EOpenSSLCrypto.Create('wrap update failed');
    LFinal := 0;
    if pf_EVP_EncryptFinal_ex(LCtx, @Result[LOut], LFinal) <> 1 then
      raise EOpenSSLCrypto.Create('wrap final failed');
    SetLength(Result, LOut + LFinal);
  finally
    pf_EVP_CIPHER_CTX_free(LCtx);
  end;
end;

class function TOpenSSLCrypto.AesKeyUnwrap(const AKek, AWrapped: TBytes): TBytes;
var
  LCipher, LCtx: Pointer;
  LOut, LFinal: Integer;
begin
  EnsureLoaded;
  Result := nil;
  case Length(AKek) of
    16: LCipher := pf_EVP_aes_128_wrap;
    24: LCipher := pf_EVP_aes_192_wrap;
    32: LCipher := pf_EVP_aes_256_wrap;
  else Exit;
  end;
  if (Length(AWrapped) < 24) or (Length(AWrapped) mod 8 <> 0) then Exit;
  LCtx := pf_EVP_CIPHER_CTX_new;
  if (LCtx = nil) then Exit;
  try
    pf_EVP_CIPHER_CTX_set_flags(LCtx, EVP_CIPHER_CTX_FLAG_WRAP_ALLOW_);
    if pf_EVP_DecryptInit_ex(LCtx, LCipher, nil, @AKek[0], nil) <> 1 then Exit;
    SetLength(Result, Length(AWrapped));
    LOut := 0;
    if pf_EVP_DecryptUpdate(LCtx, @Result[0], LOut, @AWrapped[0], Length(AWrapped)) <> 1 then
    begin Result := nil; Exit; end;
    LFinal := 0;
    if pf_EVP_DecryptFinal_ex(LCtx, @Result[LOut], LFinal) <> 1 then
    begin Result := nil; Exit; end;
    SetLength(Result, LOut + LFinal);
  finally
    pf_EVP_CIPHER_CTX_free(LCtx);
  end;
end;

class function TOpenSSLCrypto.SignES256(const APKey: PEVP_PKEY; const AMsg: TBytes): TBytes;
var
  LMdCtx: Pointer;
  LSigLen: NativeUInt;
  LDer: TBytes;

  function _ParseDerEcdsa(const ADer: TBytes; out AR, AS_: TBytes): Boolean;
  var
    P, LTotal, LRLen, LSLen: Integer;
  begin
    Result := False;
    if (Length(ADer) < 8) or (ADer[0] <> $30) then Exit;
    P := 1;
    if (ADer[P] and $80) <> 0 then
    begin
      // 긴 길이(>127): 1 byte 형식만 처리(P-256 ECDSA 는 최대 ~72 byte 라 충분)
      var LLB := ADer[P] and $7F;
      if (LLB <> 1) then Exit;
      Inc(P);
      LTotal := ADer[P];
    end
    else
      LTotal := ADer[P];
    Inc(P);
    if (LTotal + P > Length(ADer)) then Exit;

    if (ADer[P] <> $02) then Exit;
    Inc(P);
    LRLen := ADer[P]; Inc(P);
    if (LRLen <= 0) or (P + LRLen > Length(ADer)) then Exit;
    SetLength(AR, LRLen);
    Move(ADer[P], AR[0], LRLen);
    Inc(P, LRLen);

    if (ADer[P] <> $02) then Exit;
    Inc(P);
    LSLen := ADer[P]; Inc(P);
    if (LSLen <= 0) or (P + LSLen > Length(ADer)) then Exit;
    SetLength(AS_, LSLen);
    Move(ADer[P], AS_[0], LSLen);

    Result := True;
  end;

  function _Pad32(const ABn: TBytes): TBytes;
  var
    LSrc: TBytes;
    LStart: Integer;
  begin
    LSrc := ABn;
    LStart := 0;
    // 선행 0x00 제거(DER INTEGER 부호용)
    while (LStart < Length(LSrc) - 1) and (LSrc[LStart] = 0) do
      Inc(LStart);
    var LCopy := Length(LSrc) - LStart;
    if (LCopy > 32) then
      raise EOpenSSLCrypto.Create('ECDSA component > 32 bytes');
    SetLength(Result, 32);
    FillChar(Result[0], 32, 0);
    Move(LSrc[LStart], Result[32 - LCopy], LCopy);
  end;

var
  LR, LS: TBytes;
begin
  EnsureLoaded;
  LMdCtx := pf_EVP_MD_CTX_new;
  if (LMdCtx = nil) then raise EOpenSSLCrypto.Create('EVP_MD_CTX_new failed');
  try
    if pf_EVP_DigestSignInit(LMdCtx, nil, pf_EVP_sha256, nil, APKey) <= 0 then
      raise EOpenSSLCrypto.Create('EVP_DigestSignInit failed');
    if pf_EVP_DigestUpdate(LMdCtx, Pointer(AMsg), Length(AMsg)) <= 0 then
      raise EOpenSSLCrypto.Create('EVP_DigestUpdate failed');

    LSigLen := 0;
    if pf_EVP_DigestSignFinal(LMdCtx, nil, LSigLen) <= 0 then
      raise EOpenSSLCrypto.Create('EVP_DigestSignFinal(size) failed');
    SetLength(LDer, LSigLen);
    if pf_EVP_DigestSignFinal(LMdCtx, @LDer[0], LSigLen) <= 0 then
      raise EOpenSSLCrypto.Create('EVP_DigestSignFinal(sign) failed');
    SetLength(LDer, LSigLen);

    if not _ParseDerEcdsa(LDer, LR, LS) then
      raise EOpenSSLCrypto.Create('ECDSA DER parse failed');

    SetLength(Result, 64);
    var LRp := _Pad32(LR);
    var LSp := _Pad32(LS);
    Move(LRp[0], Result[0], 32);
    Move(LSp[0], Result[32], 32);
  finally
    pf_EVP_MD_CTX_free(LMdCtx);
  end;
end;

class function TOpenSSLCrypto.VerifyES256(const APKey: PEVP_PKEY; const AMsg, ASigRaw: TBytes): Boolean;
var
  LMdCtx: Pointer;
  LDer: TBytes;

  function _RawToDer(const AR, AS_: TBytes): TBytes;
  var
    LR, LS: TBytes;
    LRStart, LSStart: Integer;

    procedure _Trim(const ASrc: TBytes; out ADst: TBytes; out AStart: Integer);
    begin
      AStart := 0;
      while (AStart < Length(ASrc) - 1) and (ASrc[AStart] = 0) do
        Inc(AStart);
      // INTEGER 가 음수처럼 보이지 않도록 high bit 가 1 이면 0x00 prefix
      var LExtra := 0;
      if (ASrc[AStart] and $80) <> 0 then LExtra := 1;
      SetLength(ADst, Length(ASrc) - AStart + LExtra);
      if (LExtra = 1) then ADst[0] := 0;
      Move(ASrc[AStart], ADst[LExtra], Length(ASrc) - AStart);
    end;

  begin
    _Trim(AR, LR, LRStart);
    _Trim(AS_, LS, LSStart);
    var LTotal := 2 + Length(LR) + 2 + Length(LS);
    SetLength(Result, 2 + LTotal);
    Result[0] := $30;
    Result[1] := LTotal;
    Result[2] := $02;
    Result[3] := Length(LR);
    Move(LR[0], Result[4], Length(LR));
    Result[4 + Length(LR)] := $02;
    Result[5 + Length(LR)] := Length(LS);
    Move(LS[0], Result[6 + Length(LR)], Length(LS));
  end;

var
  LR, LS: TBytes;
begin
  EnsureLoaded;
  if (Length(ASigRaw) <> 64) then Exit(False);
  SetLength(LR, 32); Move(ASigRaw[0], LR[0], 32);
  SetLength(LS, 32); Move(ASigRaw[32], LS[0], 32);
  LDer := _RawToDer(LR, LS);

  LMdCtx := pf_EVP_MD_CTX_new;
  if (LMdCtx = nil) then Exit(False);
  try
    if pf_EVP_DigestVerifyInit2(LMdCtx, nil, pf_EVP_sha256, nil, APKey) <= 0 then Exit(False);
    if pf_EVP_DigestUpdate(LMdCtx, Pointer(AMsg), Length(AMsg)) <= 0 then Exit(False);
    Result := pf_EVP_DigestVerifyFinal(LMdCtx, @LDer[0], Length(LDer)) = 1;
  finally
    pf_EVP_MD_CTX_free(LMdCtx);
  end;
end;

class function TOpenSSLCrypto.SignRS256(const APKey: PEVP_PKEY; const AMsg: TBytes): TBytes;
begin
  EnsureLoaded;
  Result := nil;
  var Context: Pointer := pf_EVP_MD_CTX_new();
  if Context = nil then
    raise EOpenSSLCrypto.Create('EVP_MD_CTX_new failed');
  try
    { PKCS#1 v1.5 is the padding a key signs with when none is asked for }
    if pf_EVP_DigestSignInit(Context, nil, pf_EVP_sha256(), nil, APKey) <> 1 then
      raise EOpenSSLCrypto.Create('RS256: EVP_DigestSignInit failed');

    if pf_EVP_DigestUpdate(Context, Pointer(AMsg), Length(AMsg)) <> 1 then
      raise EOpenSSLCrypto.Create('RS256: EVP_DigestUpdate failed');

    var Count: NativeUInt := 0;
    if pf_EVP_DigestSignFinal(Context, nil, Count) <> 1 then
      raise EOpenSSLCrypto.Create('RS256: EVP_DigestSignFinal(size) failed');
    SetLength(Result, Count);
    if pf_EVP_DigestSignFinal(Context, Pointer(Result), Count) <> 1 then
      raise EOpenSSLCrypto.Create('RS256: EVP_DigestSignFinal failed');
    SetLength(Result, Count);
  finally
    pf_EVP_MD_CTX_free(Context);
  end;
end;

class function TOpenSSLCrypto.VerifyRS256(const APKey: PEVP_PKEY; const AMsg, ASig: TBytes): Boolean;
begin
  EnsureLoaded;
  Result := False;
  if (APKey = nil) or (ASig = nil) then
    Exit;
  var Context: Pointer := pf_EVP_MD_CTX_new();
  if Context = nil then
    Exit;
  try
    Result := (pf_EVP_DigestVerifyInit2(Context, nil, pf_EVP_sha256(), nil, APKey) = 1) and
      (pf_EVP_DigestVerify(Context, Pointer(ASig), Length(ASig), Pointer(AMsg), Length(AMsg)) = 1);
  finally
    pf_EVP_MD_CTX_free(Context);
  end;
end;

class function TOpenSSLCrypto.BuildRsaPublic(const AModulus, AExponent: TBytes): PEVP_PKEY;

  { OSSL_PARAM_UNSIGNED_INTEGER is in the byte order of the machine }
  function Reversed(const ABytes: TBytes): TBytes;
  begin
    SetLength(Result, Length(ABytes));
    for var I := 0 to High(ABytes) do
      Result[High(ABytes) - I] := ABytes[I];
  end;

var
  Params: array[0..2] of TOsslParam;
begin
  EnsureLoaded;
  Result := nil;
  if (AModulus = nil) or (AExponent = nil) then
    Exit;
  if not Assigned(pf_EVP_PKEY_CTX_new_from_name) or not Assigned(pf_EVP_PKEY_fromdata_init) or
    not Assigned(pf_EVP_PKEY_fromdata) then
    raise EOpenSSLCrypto.Create('EVP_PKEY_fromdata API not available (need OpenSSL 3.0+)');

  var Modulus := Reversed(AModulus);
  var Exponent := Reversed(AExponent);
  FillChar(Params, SizeOf(Params), 0);
  Params[0].Key := 'n';
  Params[0].DataType := OSSL_PARAM_UNSIGNED_INTEGER;
  Params[0].Data := Pointer(Modulus);
  Params[0].DataSize := Length(Modulus);
  Params[1].Key := 'e';
  Params[1].DataType := OSSL_PARAM_UNSIGNED_INTEGER;
  Params[1].Data := Pointer(Exponent);
  Params[1].DataSize := Length(Exponent);

  var Context := pf_EVP_PKEY_CTX_new_from_name(nil, 'RSA', nil);
  if Context = nil then
    Exit;
  try
    if (pf_EVP_PKEY_fromdata_init(Context) <> 1) or
      (pf_EVP_PKEY_fromdata(Context, Result, EVP_PKEY_PUBLIC_KEY_, @Params[0]) <> 1) then
      Result := nil;
  finally
    pf_EVP_PKEY_CTX_free(Context);
  end;
end;

class procedure TOpenSSLCrypto.FreeKey(var APKey: PEVP_PKEY);
begin
  if (APKey <> nil) then
  begin
    pf_EVP_PKEY_free(APKey);
    APKey := nil;
  end;
end;

const
  MBSTRING_UTF8         = $1000 or 1;
  NID_subject_alt_name  = 85;

class function TOpenSSLCrypto.BuildCsrDer(const APKey: PEVP_PKEY;
  const ACommonName: string; const ADnsNames: TArray<string>): TBytes;
var
  LReq, LName, LExts, LExt: Pointer;
  LSan: AnsiString;
  LCN: AnsiString;
  LLen: Integer;
  LPtr, LStart: PByte;
  LBuf: TBytes;
begin
  EnsureLoaded;
  LReq := pf_X509_REQ_new;
  if (LReq = nil) then raise EOpenSSLCrypto.Create('X509_REQ_new failed');
  LName := nil; LExts := nil; LExt := nil;
  try
    if pf_X509_REQ_set_version(LReq, 0) <= 0 then
      raise EOpenSSLCrypto.Create('set_version failed');

    LName := pf_X509_NAME_new;
    if (LName = nil) then raise EOpenSSLCrypto.Create('X509_NAME_new failed');
    if (ACommonName <> '') then
    begin
      LCN := AnsiString(ACommonName);
      if pf_X509_NAME_add_entry_by_txt(LName, 'CN', MBSTRING_UTF8,
           PAnsiChar(LCN), -1, -1, 0) <= 0 then
        raise EOpenSSLCrypto.Create('add CN failed');
    end;
    if pf_X509_REQ_set_subject_name(LReq, LName) <= 0 then
      raise EOpenSSLCrypto.Create('set_subject_name failed');

    if pf_X509_REQ_set_pubkey(LReq, APKey) <= 0 then
      raise EOpenSSLCrypto.Create('set_pubkey failed');

    // SAN extension(있을 때)
    if (Length(ADnsNames) > 0) then
    begin
      LSan := '';
      for var I := 0 to High(ADnsNames) do
      begin
        if (I > 0) then LSan := LSan + ',';
        LSan := LSan + 'DNS:' + AnsiString(ADnsNames[I]);
      end;
      LExt := pf_X509V3_EXT_conf_nid(nil, nil, NID_subject_alt_name, PAnsiChar(LSan));
      if (LExt = nil) then raise EOpenSSLCrypto.Create('X509V3_EXT_conf_nid(SAN) failed');

      LExts := pf_OPENSSL_sk_new_null;
      if (LExts = nil) then raise EOpenSSLCrypto.Create('sk_new_null failed');
      if pf_OPENSSL_sk_push(LExts, LExt) <= 0 then
        raise EOpenSSLCrypto.Create('sk_push failed');
      // push 후 소유권 이전 — local 변수 비움
      LExt := nil;

      if pf_X509_REQ_add_extensions(LReq, LExts) <= 0 then
        raise EOpenSSLCrypto.Create('add_extensions failed');
    end;

    if pf_X509_REQ_sign(LReq, APKey, pf_EVP_sha256) <= 0 then
      raise EOpenSSLCrypto.Create('X509_REQ_sign failed');

    // DER 길이 → 버퍼 → 인코드
    LPtr := nil;
    LLen := pf_i2d_X509_REQ(LReq, LPtr);
    if (LLen <= 0) then raise EOpenSSLCrypto.Create('i2d_X509_REQ(size) failed');
    SetLength(LBuf, LLen);
    LStart := PByte(@LBuf[0]);
    LPtr := LStart;
    LLen := pf_i2d_X509_REQ(LReq, LPtr);
    if (LLen <= 0) then raise EOpenSSLCrypto.Create('i2d_X509_REQ failed');
    SetLength(LBuf, LLen);
    Result := LBuf;
  finally
    if (LExt <> nil) then pf_X509_EXTENSION_free(LExt);
    if (LExts <> nil) then pf_OPENSSL_sk_pop_free(LExts, @pf_X509_EXTENSION_free);
    if (LName <> nil) then pf_X509_NAME_free(LName);
    pf_X509_REQ_free(LReq);
  end;
end;

class function TOpenSSLCrypto.ParseAsn1TimeString(const ATimeStr: string): TDateTime;
var
  LLen: Integer;
  Y, M, D, H, Mi, Se: Word;

  function _Pair(P: Integer): Integer;
  begin
    if (P + 1 > Length(ATimeStr)) then Exit(-1);
    if not CharInSet(ATimeStr[P], ['0'..'9']) or not CharInSet(ATimeStr[P + 1], ['0'..'9']) then Exit(-1);
    Result := (Ord(ATimeStr[P]) - Ord('0')) * 10 + (Ord(ATimeStr[P + 1]) - Ord('0'));
  end;

begin
  Result := 0;
  LLen := Length(ATimeStr);
  if (LLen < 13) then Exit;
  if (ATimeStr[LLen] <> 'Z') then Exit;

  // UTCTime: YYMMDDhhmmssZ (13). GeneralizedTime: YYYYMMDDhhmmssZ (15).
  if (LLen = 13) then
  begin
    Y := _Pair(1);
    if (Y = $FFFF) then Exit;
    if (Y < 50) then Y := Y + 2000 else Y := Y + 1900;
    M := _Pair(3);  D := _Pair(5);
    H := _Pair(7);  Mi := _Pair(9);  Se := _Pair(11);
  end
  else if (LLen = 15) then
  begin
    if not CharInSet(ATimeStr[1], ['0'..'9']) or not CharInSet(ATimeStr[2], ['0'..'9']) then Exit;
    Y := (Ord(ATimeStr[1]) - Ord('0')) * 1000 + (Ord(ATimeStr[2]) - Ord('0')) * 100
         + _Pair(3);
    M := _Pair(5);  D := _Pair(7);
    H := _Pair(9);  Mi := _Pair(11);  Se := _Pair(13);
  end
  else
    Exit;

  if (M < 1) or (M > 12) or (D < 1) or (D > 31)
     or (H > 23) or (Mi > 59) or (Se > 60) then Exit;

  try
    Result := EncodeDate(Y, M, D) + EncodeTime(H, Mi, Se, 0);
  except
    Result := 0;
  end;
end;

class function TOpenSSLCrypto.GetCertNotAfterUtc(const ACertDer: TBytes): TDateTime;
var
  LCert: PX509;
  LP: PByte;
  LTime: Pointer;
  LData: PByte;
  LLen: Integer;
  LStr: AnsiString;
  LUnicode: string;
begin
  EnsureLoaded;
  Result := 0;
  if (Length(ACertDer) = 0) then Exit;

  LP := PByte(@ACertDer[0]);
  LCert := pf_d2i_X509(nil, LP, Length(ACertDer));
  if (LCert = nil) then Exit;
  try
    LTime := pf_X509_get0_notAfter(LCert);
    if (LTime = nil) then Exit;
    LLen := pf_ASN1_STRING_length(LTime);
    LData := pf_ASN1_STRING_get0_data(LTime);
    if (LLen <= 0) or (LData = nil) then Exit;

    SetLength(LStr, LLen);
    Move(LData^, LStr[1], LLen);
    LUnicode := string(LStr);
    Result := ParseAsn1TimeString(LUnicode);
  finally
    pf_X509_free(LCert);
  end;
end;

class function TOpenSSLCrypto.GetLeafNotAfterUtc(const APemChain: string): TDateTime;
var
  LChain: TArray<TBytes>;
begin
  Result := 0;
  LChain := SplitPemChain(APemChain);
  if (Length(LChain) > 0) then
    Result := GetCertNotAfterUtc(LChain[0]);
end;

class function TOpenSSLCrypto.SplitPemChain(const APem: string): TArray<TBytes>;
var
  LLines: TArray<string>;
  LCurB64: TStringBuilder;
  LInCert: Boolean;
  LCount: Integer;
begin
  EnsureLoaded;
  LLines := APem.Split([#10]);
  LCurB64 := TStringBuilder.Create;
  try
    LInCert := False;
    LCount := 0;
    SetLength(Result, 0);
    for var LRaw in LLines do
    begin
      var LLine := LRaw.Trim([#13, #10, ' ', #9]);
      if LLine.StartsWith('-----BEGIN CERTIFICATE') then
      begin
        LInCert := True;
        LCurB64.Clear;
      end
      else if LLine.StartsWith('-----END CERTIFICATE') then
      begin
        LInCert := False;
        SetLength(Result, LCount + 1);
        Result[LCount] := TNetEncoding.Base64.DecodeStringToBytes(LCurB64.ToString);
        Inc(LCount);
        LCurB64.Clear;
      end
      else if LInCert then
        LCurB64.Append(LLine);
    end;
  finally
    LCurB64.Free;
  end;
end;

const
  ACME_TLS_EXTENSION_OID = '1.3.6.1.5.5.7.1.31';

class function TOpenSSLCrypto.BuildAcmeTlsAlpn01Cert(const AKey: PEVP_PKEY;
  const ADomain, AKeyAuthorization: string; const AValiditySec: Integer): TBytes;
var
  LCert: PX509;
  LName: Pointer;
  LSerial: Pointer;
  LSan, LExt, LObj, LOctet: Pointer;
  LSanCsv: AnsiString;
  LCnAnsi: AnsiString;
  LHash: TBytes;
  LDer: array[0..33] of Byte;
  LLen: Integer;
  LPtr, LStart: PByte;
  LBuf: TBytes;
begin
  EnsureLoaded;
  LCert := pf_X509_new;
  if (LCert = nil) then raise EOpenSSLCrypto.Create('X509_new failed');
  LName := nil; LSerial := nil; LSan := nil; LExt := nil; LObj := nil; LOctet := nil;
  try
    if pf_X509_set_version(LCert, 2) <= 0 then   // v3
      raise EOpenSSLCrypto.Create('X509_set_version failed');

    // serial = 1 (TLS-ALPN-01 임시 cert 라 단순값으로 충분)
    LSerial := pf_ASN1_INTEGER_new;
    if (LSerial = nil) then raise EOpenSSLCrypto.Create('ASN1_INTEGER_new failed');
    pf_ASN1_INTEGER_set(LSerial, 1);
    if pf_X509_set_serialNumber(LCert, LSerial) <= 0 then
      raise EOpenSSLCrypto.Create('X509_set_serialNumber failed');

    // subject = issuer = CN=<domain> (self-signed)
    LName := pf_X509_NAME_new;
    if (LName = nil) then raise EOpenSSLCrypto.Create('X509_NAME_new failed');
    LCnAnsi := AnsiString(ADomain);
    if pf_X509_NAME_add_entry_by_txt(LName, 'CN', MBSTRING_UTF8,
         PAnsiChar(LCnAnsi), -1, -1, 0) <= 0 then
      raise EOpenSSLCrypto.Create('X509_NAME_add_entry_by_txt failed');
    if pf_X509_set_subject_name(LCert, LName) <= 0 then
      raise EOpenSSLCrypto.Create('set_subject_name failed');
    if pf_X509_set_issuer_name(LCert, LName) <= 0 then
      raise EOpenSSLCrypto.Create('set_issuer_name failed');

    if pf_X509_set_pubkey(LCert, AKey) <= 0 then
      raise EOpenSSLCrypto.Create('set_pubkey failed');

    // 유효기간(now ~ now+AValiditySec)
    pf_X509_gmtime_adj(pf_X509_getm_notBefore(LCert), 0);
    pf_X509_gmtime_adj(pf_X509_getm_notAfter(LCert), AValiditySec);

    // SAN extension (DNS:<domain>)
    LSanCsv := AnsiString('DNS:' + ADomain);
    LSan := pf_X509V3_EXT_conf_nid(nil, nil, NID_subject_alt_name, PAnsiChar(LSanCsv));
    if (LSan = nil) then raise EOpenSSLCrypto.Create('SAN ext failed');
    if pf_X509_add_ext(LCert, LSan, -1) <= 0 then
      raise EOpenSSLCrypto.Create('add SAN ext failed');

    // acme extension (OID 1.3.6.1.5.5.7.1.31, critical)
    // value(DER) = OCTET STRING wrapping SHA-256(keyAuthorization)
    //            = 04 20 <32 bytes>
    LHash := THashIO.DigestString(daSHA256, AKeyAuthorization);
    if (Length(LHash) <> 32) then
      raise EOpenSSLCrypto.Create('SHA-256 hash size unexpected');
    LDer[0] := $04;
    LDer[1] := $20;
    Move(LHash[0], LDer[2], 32);

    LOctet := pf_ASN1_OCTET_STRING_new;
    if (LOctet = nil) then raise EOpenSSLCrypto.Create('ASN1_OCTET_STRING_new failed');
    if pf_ASN1_OCTET_STRING_set(LOctet, @LDer[0], 34) <= 0 then
      raise EOpenSSLCrypto.Create('ASN1_OCTET_STRING_set failed');

    LObj := pf_OBJ_txt2obj(PAnsiChar(AnsiString(ACME_TLS_EXTENSION_OID)), 1);
    if (LObj = nil) then raise EOpenSSLCrypto.Create('OBJ_txt2obj failed');

    LExt := pf_X509_EXTENSION_create_by_OBJ(nil, LObj, 1 {critical}, LOctet);
    if (LExt = nil) then raise EOpenSSLCrypto.Create('X509_EXTENSION_create_by_OBJ failed');

    if pf_X509_add_ext(LCert, LExt, -1) <= 0 then
      raise EOpenSSLCrypto.Create('add acme ext failed');

    if pf_X509_sign(LCert, AKey, pf_EVP_sha256) <= 0 then
      raise EOpenSSLCrypto.Create('X509_sign failed');

    // DER 출력
    LPtr := nil;
    LLen := pf_i2d_X509(LCert, LPtr);
    if (LLen <= 0) then raise EOpenSSLCrypto.Create('i2d_X509(size) failed');
    SetLength(LBuf, LLen);
    LStart := PByte(@LBuf[0]);
    LPtr := LStart;
    LLen := pf_i2d_X509(LCert, LPtr);
    if (LLen <= 0) then raise EOpenSSLCrypto.Create('i2d_X509 failed');
    SetLength(LBuf, LLen);
    Result := LBuf;
  finally
    if (LExt <> nil) then pf_X509_EXTENSION_free(LExt);
    if (LObj <> nil) then pf_ASN1_OBJECT_free(LObj);
    if (LOctet <> nil) then pf_ASN1_OCTET_STRING_free(LOctet);
    if (LSan <> nil) then pf_X509_EXTENSION_free(LSan);
    if (LName <> nil) then pf_X509_NAME_free(LName);
    if (LSerial <> nil) then pf_ASN1_INTEGER_free(LSerial);
    pf_X509_free(LCert);
  end;
end;

class function TOpenSSLCrypto.GetCertAuthorityKeyId(const ACertDer: TBytes): TBytes;
var
  LCert: PX509;
  LP: PByte;
  LAki: Pointer;
  LData: PByte;
  LLen: Integer;
begin
  EnsureLoaded;
  Result := nil;
  if (Length(ACertDer) = 0) then Exit;

  LP := PByte(@ACertDer[0]);
  LCert := pf_d2i_X509(nil, LP, Length(ACertDer));
  if (LCert = nil) then Exit;
  try
    LAki := pf_X509_get0_authority_key_id(LCert);
    if (LAki = nil) then Exit;
    LLen := pf_ASN1_STRING_length(LAki);
    LData := pf_ASN1_STRING_get0_data(LAki);
    if (LLen <= 0) or (LData = nil) then Exit;
    SetLength(Result, LLen);
    Move(LData^, Result[0], LLen);
  finally
    pf_X509_free(LCert);
  end;
end;

class function TOpenSSLCrypto.GetCertSerialBytes(const ACertDer: TBytes): TBytes;
var
  LCert: PX509;
  LP: PByte;
  LSerial: Pointer;
  LData: PByte;
  LLen: Integer;
begin
  EnsureLoaded;
  Result := nil;
  if (Length(ACertDer) = 0) then Exit;

  LP := PByte(@ACertDer[0]);
  LCert := pf_d2i_X509(nil, LP, Length(ACertDer));
  if (LCert = nil) then Exit;
  try
    LSerial := pf_X509_get0_serialNumber(LCert);
    if (LSerial = nil) then Exit;
    // ASN1_INTEGER 는 ASN1_STRING 의 alias. data = magnitude (big-endian unsigned bytes).
    LLen := pf_ASN1_STRING_length(LSerial);
    LData := pf_ASN1_STRING_get0_data(LSerial);
    if (LLen <= 0) or (LData = nil) then Exit;
    SetLength(Result, LLen);
    Move(LData^, Result[0], LLen);
  finally
    pf_X509_free(LCert);
  end;
end;

class function TOpenSSLCrypto.GetAriCertIdentifier(const ACertDer: TBytes): string;
var
  LAki, LSer: TBytes;

  function _B64Url(const AB: TBytes): string;
  begin
    Result := TNetEncoding.Base64.EncodeBytesToString(AB);
    Result := StringReplace(Result, '+', '-', [rfReplaceAll]);
    Result := StringReplace(Result, '/', '_', [rfReplaceAll]);
    while (Length(Result) > 0) and (Result[Length(Result)] = '=') do
      SetLength(Result, Length(Result) - 1);
    Result := StringReplace(Result, #13, '', [rfReplaceAll]);
    Result := StringReplace(Result, #10, '', [rfReplaceAll]);
  end;

begin
  Result := '';
  LAki := GetCertAuthorityKeyId(ACertDer);
  LSer := GetCertSerialBytes(ACertDer);
  if (Length(LAki) = 0) or (Length(LSer) = 0) then Exit;
  Result := _B64Url(LAki) + '.' + _B64Url(LSer);
end;

class function TOpenSSLCrypto.GetAriCertIdentifierFromPem(const APemChain: string): string;
var
  LChain: TArray<TBytes>;
begin
  Result := '';
  LChain := SplitPemChain(APemChain);
  if (Length(LChain) > 0) then
    Result := GetAriCertIdentifier(LChain[0]);
end;

class function TOpenSSLCrypto.CertDerToPem(const ADer: TBytes): string;
var
  LB64: string;
  LSb: TStringBuilder;
  I, LineLen: Integer;
begin
  EnsureLoaded;
  if (Length(ADer) = 0) then Exit('');
  LB64 := TNetEncoding.Base64.EncodeBytesToString(ADer);
  // CRLF 정리
  LB64 := StringReplace(LB64, #13, '', [rfReplaceAll]);
  LB64 := StringReplace(LB64, #10, '', [rfReplaceAll]);

  LSb := TStringBuilder.Create;
  try
    LSb.Append('-----BEGIN CERTIFICATE-----'#10);
    I := 1;
    while (I <= Length(LB64)) do
    begin
      LineLen := Length(LB64) - I + 1;
      if (LineLen > 64) then LineLen := 64;
      LSb.Append(System.Copy(LB64, I, LineLen));
      LSb.Append(#10);
      Inc(I, LineLen);
    end;
    LSb.Append('-----END CERTIFICATE-----'#10);
    Result := LSb.ToString;
  finally
    LSb.Free;
  end;
end;

end.
