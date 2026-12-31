/// <summary>
///   Cryptography facade (stage 1: Windows CNG + System.Hash.* + DPAPI, no dependencies).
///     Hash/HMAC/PBKDF2 = System.Hash.Crypto, Base64/Hex = RTL, AES-256-GCM (password) and secure RNG = CNG
///     (bcrypt.dll, system), DPAPI = crypt32.dll. Argon2id, Ed25519 and secretbox (XSalsa20-Poly1305) are Delphi
///     implementations (System.Crypt.Argon2, Ed25519, SecretBox) in the same formats as libsodium, so hashes,
///     signatures and sealed boxes made by libsodium are read as they are. There is no external DLL.
///     All methods are thread-safe (no shared mutable state, per-call handles).
/// </summary>
/// <remarks>
///   <para>On Linux AES-256-GCM is that of OpenSSL 3 (libcrypto.so.3; the format is the same, so each system reads what the
///   other encrypted), random numbers come from the kernel's getrandom, and ProtectData uses a key file instead of DPAPI: 32
///   random bytes, made by the first ProtectData (mode 0600).</para>
///   <list type="bullet">
///     <item><c>dsMachine</c>: <c>/etc/lumi/machine.key</c> (the variable <c>LUMI_MACHINE_KEY</c> names another).</item>
///     <item><c>dsUser</c>: <c>$XDG_CONFIG_HOME/lumi/user.key</c>, else <c>~/.config/lumi/user.key</c>.</item>
///   </list>
///   <para>Warning: this is weaker than DPAPI. The key is a file, tied to no logon password or hardware, so whoever has both
///   the key file and the protected data can read it (a removed disk, a backup with both, root). It guards against losing the
///   data alone: keep the key file out of the backup or apart. Unlike on Windows, <c>dsMachine</c> is read not by every
///   account of the computer but only by those that can read the key file (its owner and root).</para>
///   <para>A key file that is a link, belongs to neither root nor us, or that others can read or write, or whose folder
///   others can write, is not used: ECryptError. Without the key file the data is lost. Neither system reads what the other
///   protected with ProtectData.</para>
/// </remarks>
unit System.Crypt;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes;
{$ENDREGION}

resourcestring
  SNtStatusFailed = '%s 실패 (NTSTATUS=0x%.8x)';
  SAes256KeyMustBe32Bytes = 'AES-256 키는 32바이트';
  SAesGcmNonceMustBe12Bytes = 'AES-GCM nonce 는 12바이트';
  SDecryptFailedWrongPasswordOrTampered = '복호 실패(비번 오류 또는 변조)';
  SInvalidCiphertextHeaderNotSCC1 = '잘못된 암호문 헤더(SCC1 아님)';
  SAesGcmTagMustBe16Bytes = 'AES-GCM 인증 태그는 16바이트';
  SHexDecodeOddLength = 'HexDecode: 입력 길이가 홀수입니다(유효한 hex 아님)';
  SHexDecodeInvalidChar = 'HexDecode: 유효하지 않은 hex 문자(위치 %d)';
  SDpapiProtectFailed = 'DPAPI Protect 실패';
  SDpapiUnprotectFailed = 'DPAPI Unprotect 실패';
  SEd25519PrivateKeyMustBe64Bytes = 'Ed25519 개인키는 64바이트';
  SSecretboxKeyNonceSizeRequired = 'key=32B, nonce=24B 필요';
  SArgumentError = '인자 오류';
  SSecretboxDecryptFailedAuthFailed = 'secretbox 복호 실패(인증 실패)';

type
  /// <summary>
  ///   Hash algorithm.
  /// </summary>
  THashAlgo = (haMD5, haSHA1, haSHA256, haSHA384, haSHA512);

  /// <summary>
  ///   DPAPI protection scope.
  /// </summary>
  TDPAPIScope = (dsUser, dsMachine);

  /// <summary>Exception that reports encryption or decryption failures, invalid ciphertext or hex input, and the like.</summary>
  ECryptError = class(Exception);

  /// <summary>
  ///   Cryptographic primitives (class methods only).
  /// </summary>
  TCrypt = class
  public
    { ── Hash/HMAC (System.Hash.*) ── }
    /// <summary>
    ///   Hash bytes.
    /// </summary>
    class function  Hash(const AData: TBytes; AAlgo: THashAlgo = haSHA256): TBytes; static;
    /// <summary>
    ///   Hash as lowercase hex.
    /// </summary>
    class function  HashHex(const AData: TBytes; AAlgo: THashAlgo = haSHA256): string; static;
    /// <summary>
    ///   Hex hash of a UTF-8 string.
    /// </summary>
    class function  HashString(const AText: string; AAlgo: THashAlgo = haSHA256): string; static;
    /// <summary>
    ///   HMAC bytes.
    /// </summary>
    class function  HMAC(const AData, AKey: TBytes; AAlgo: THashAlgo = haSHA256): TBytes; static;

    { ── Random numbers (CNG)/KDF (System.Hash.*) ── }
    /// <summary>
    ///   Secure random bytes (BCryptGenRandom).
    /// </summary>
    class function  RandomBytes(ALen: Integer): TBytes; static;
    /// <summary>
    ///   PBKDF2-HMAC key derivation (RFC 8018). Uses the hash of AAlgo as is.
    /// </summary>
    class function  PBKDF2(const APassword, ASalt: TBytes; AIterations, ADkLen: Integer; AAlgo: THashAlgo = haSHA256): TBytes; static;

    { ── Symmetric encryption (password based, AES-256-GCM, authenticated) ── }
    /// <summary>
    ///   Encrypts with a password. Output is self-describing (SCC1|iters|salt|nonce|tag|cipher). Integrity guaranteed.
    /// </summary>
    class function  Encrypt(const APlain: TBytes; const APassword: string; AIterations: Integer = 200000): TBytes; static;
    /// <summary>
    ///   Decrypts the result of Encrypt. Raises an exception on a wrong password or tampering.
    /// </summary>
    class function  Decrypt(const ABlob: TBytes; const APassword: string): TBytes; static;
    /// <summary>
    ///   Encrypts a UTF-8 string.
    /// </summary>
    class function  EncryptString(const AText, APassword: string): TBytes; static;
    /// <summary>
    ///   Decrypts a string.
    /// </summary>
    class function  DecryptString(const ABlob: TBytes; const APassword: string): string; static;

    { ── Raw AES-256-GCM (key 32B, nonce 12B) ── }
    /// <summary>
    ///   AES-256-GCM encryption. Returns the ciphertext; ATag (16B) is an out parameter.
    /// </summary>
    class function  EncryptGCM(const APlain, AKey, ANonce: TBytes; out ATag: TBytes): TBytes; static;
    /// <summary>
    ///   AES-256-GCM decryption. Raises an exception if the tag does not match.
    /// </summary>
    class function  DecryptGCM(const ACipher, AKey, ANonce, ATag: TBytes): TBytes; static;

    { ── Encoding (RTL) ── }
    /// <summary>Encodes a byte array as a standard Base64 string without line breaks. Adds = padding where needed.</summary>
    class function  Base64Encode(const AData: TBytes): string; static;
    /// <summary>Converts a standard or URL-safe Base64 string to a byte array. Spaces and line breaks are ignored.</summary>
    /// <remarks>Warning: characters after the first = are ignored without being checked.</remarks>
    class function  Base64Decode(const AText: string): TBytes; static;
    /// <summary>The string made by joining each byte as two lowercase hex digits.</summary>
    class function  HexEncode(const AData: TBytes): string; static;
    /// <summary>Converts hex digits two at a time to bytes, case-insensitive. ECryptError on odd length or failure.</summary>
    /// <remarks>Warning: a single hex digit followed by a null character (#0) is converted as a one-digit value.</remarks>
    class function  HexDecode(const AText: string): TBytes; static;

    { ── DPAPI (crypt32, no password needed, tied to the user or machine) ── }
    /// <summary>
    ///   DPAPI protect.
    /// </summary>
    class function  ProtectData(const AData: TBytes; AScope: TDPAPIScope = dsUser): TBytes; static;
    /// <summary>
    ///   DPAPI unprotect.
    /// </summary>
    class function  UnprotectData(const AData: TBytes): TBytes; static;
    /// <summary>
    ///   DPAPI protect, with additional entropy.
    /// </summary>
    /// <param name="AData">Bytes to wrap.</param>
    /// <param name="AEntropy">Additional entropy. The same value must be given to unwrap.</param>
    /// <param name="AScope">Protection scope. Default is user.</param>
    /// <returns>The wrapped bytes.</returns>
    /// <exception cref="ECryptError">CryptProtectData failed</exception>
    /// <remarks>Even if another program of the same user reads the file, one CryptUnprotectData call does not
    ///   unwrap it without the entropy. This only blocks general tools that try to unwrap any DPAPI blob.</remarks>
    class function  ProtectDataWithEntropy(const AData, AEntropy: TBytes; AScope: TDPAPIScope = dsUser): TBytes; static;
    /// <summary>
    ///   Unwraps bytes wrapped with ProtectDataWithEntropy.
    /// </summary>
    /// <param name="AData">The wrapped bytes.</param>
    /// <param name="AEntropy">The entropy given when wrapping.</param>
    /// <returns>The original bytes.</returns>
    /// <exception cref="ECryptError">The entropy differs, the blob is from another user or PC, or it is corrupt</exception>
    class function  UnprotectDataWithEntropy(const AData, AEntropy: TBytes): TBytes; static;

    { ── Modern (Argon2id, Ed25519, secretbox: same formats as libsodium) ── }
    /// <summary>
    ///   Whether modern cryptography is available. It is a Delphi implementation, so this is always True. Kept so that
    ///   callers that branched on this value still compile.
    /// </summary>
    class function  ModernAvailable: Boolean; static;
    /// <summary>
    ///   Password hash (self-contained string for storage). Argon2id (<c>$argon2id$v=19$m=65536,t=2,p=1$…</c>),
    ///   the same as the default (INTERACTIVE) of libsodium <c>crypto_pwhash_str</c>.
    /// </summary>
    class function  PasswordHash(const APassword: string): string; static;
    /// <summary>
    ///   Verifies a hash made with <see cref="PasswordHash"/>. The format is told apart by prefix: Argon2id, Argon2i
    ///   (including those made by libsodium), PBKDF2-SHA256 (<c>$pbkdf2-sha256$</c>). False for an unknown format or a
    ///   corrupt string.
    /// </summary>
    class function  PasswordVerify(const AHash, APassword: string): Boolean; static;
    /// <summary>
    ///   Generates an Ed25519 key pair (APublicKey 32B, APrivateKey 64B = seed 32B + public key 32B, as in libsodium).
    /// </summary>
    class procedure SignKeypair(out APublicKey, APrivateKey: TBytes); static;
    /// <summary>
    ///   Ed25519 signature (64B). Deterministic: the same key and message give the same signature.
    /// </summary>
    /// <exception cref="ECryptError">The private key is not 64 bytes</exception>
    class function  Sign(const AMsg, APrivateKey: TBytes): TBytes; static;
    /// <summary>
    ///   Ed25519 verification. False for a wrong length, a small-order point or a non-canonical S (libsodium rules).
    /// </summary>
    class function  Verify(const AMsg, ASignature, APublicKey: TBytes): Boolean; static;
    /// <summary>
    ///   secretbox (XSalsa20-Poly1305) encryption. AKey32 (32B) + ANonce24 (24B). Output = MAC (16B) + ciphertext.
    /// </summary>
    class function  SecretBox(const APlain, AKey32, ANonce24: TBytes): TBytes; static;
    /// <summary>
    ///   secretbox decryption. Raises an exception if authentication fails.
    /// </summary>
    /// <exception cref="ECryptError">The key or nonce length is wrong, or authentication failed</exception>
    class function  SecretBoxOpen(const ABox, AKey32, ANonce24: TBytes): TBytes; static;

    { ── API key protection (DPAPI wrapper) ── }
    /// <summary>
    ///   Encrypts an API key with DPAPI (dsUser) and returns it as a Base64 string.
    ///   Returns an empty string for empty input.
    /// </summary>
    class function  EncryptAPIKey(const AKey: string): string; static;
    /// <summary>
    ///   Decrypts Base64-encoded DPAPI ciphertext. If DPAPI decryption fails, returns an empty string
    ///   (migration compatibility); if the input is not Base64, treats it as a legacy plaintext value and returns it
    ///   as is.
    /// </summary>
    class function  DecryptAPIKey(const AEncrypted: string): string; static;
    /// <summary>
    ///   Returns whether at least one decryption has failed since the most recent DecryptAPIKey call and resets the
    ///   flag (for a one-time notice when all keys are lost because the user profile or machine changed).
    /// </summary>
    class function  ConsumeDecryptFailureFlag: Boolean; static;
  end;

implementation

{$REGION 'uses'}
uses
{$IFDEF MSWINDOWS}
  Winapi.Windows,
{$ELSE}
  BaseUnix,
  dl,
  Syscall,
  System.Internal.LinuxIo,
  System.Internal.OsApi,
{$ENDIF}
  System.NetEncoding,
  System.Base64,
  System.CrashReport,
  System.Crypt.Argon2,
  System.Crypt.Ed25519,
  System.Crypt.SecretBox,
  System.Hash.Base,
  System.Hash.Crypto,
  System.Lang,
  System.Utils;
{$ENDREGION}

{$REGION 'CNG (bcrypt.dll) 바인딩'}
{$IFDEF MSWINDOWS}
const
  bcrypt = 'bcrypt.dll';
  BCRYPT_AES_ALGORITHM    = 'AES';
  BCRYPT_CHAINING_MODE    = 'ChainingMode';
  BCRYPT_CHAIN_MODE_GCM   = 'ChainingModeGCM';
  BCRYPT_OBJECT_LENGTH    = 'ObjectLength';
  BCRYPT_USE_SYSTEM_PREFERRED_RNG = $00000002;
  BCRYPT_AUTH_MODE_CHAIN_CALLS_FLAG = $00000001;
  BCRYPT_INIT_AUTH_MODE_INFO_VERSION = 1;
{$ENDIF}

const
  { 저장된 값(암호문 머리, 해시 문자열)이 말하는 PBKDF2 반복 횟수의 상한 — 그 값은 남이 만든 것일 수 있고, 태그·해시를
    확인하기 전에 그만큼 돈다($7FFFFFFF 이면 멈춘 것과 같다). }
  MaxStoredIterations = 10000000;

{$IFDEF MSWINDOWS}
type
  BCRYPT_AUTHENTICATED_CIPHER_MODE_INFO = record
    cbSize: ULONG;
    dwInfoVersion: ULONG;
    pbNonce: PByte;     cbNonce: ULONG;
    pbAuthData: PByte;  cbAuthData: ULONG;
    pbTag: PByte;       cbTag: ULONG;
    pbMacContext: PByte; cbMacContext: ULONG;
    cbAAD: ULONG;
    cbData: UInt64;
    dwFlags: ULONG;
  end;

function BCryptOpenAlgorithmProvider(out phAlgorithm: THandle; pszAlgId, pszImplementation: PWideChar; dwFlags: ULONG): Integer; stdcall; external bcrypt;
function BCryptCloseAlgorithmProvider(hAlgorithm: THandle; dwFlags: ULONG): Integer; stdcall; external bcrypt;
function BCryptGenRandom(hAlgorithm: THandle; pbBuffer: PByte; cbBuffer, dwFlags: ULONG): Integer; stdcall; external bcrypt;
function BCryptSetProperty(hObject: THandle; pszProperty: PWideChar; pbInput: PByte; cbInput, dwFlags: ULONG): Integer; stdcall; external bcrypt;
function BCryptGetProperty(hObject: THandle; pszProperty: PWideChar; pbOutput: PByte; cbOutput: ULONG; out pcbResult: ULONG; dwFlags: ULONG): Integer; stdcall; external bcrypt;
function BCryptGenerateSymmetricKey(hAlgorithm: THandle; out phKey: THandle; pbKeyObject: PByte; cbKeyObject: ULONG; pbSecret: PByte; cbSecret, dwFlags: ULONG): Integer; stdcall; external bcrypt;
function BCryptDestroyKey(hKey: THandle): Integer; stdcall; external bcrypt;
function BCryptEncrypt(hKey: THandle; pbInput: PByte; cbInput: ULONG; pPaddingInfo: Pointer; pbIV: PByte; cbIV: ULONG; pbOutput: PByte; cbOutput: ULONG; out pcbResult: ULONG; dwFlags: ULONG): Integer; stdcall; external bcrypt;
function BCryptDecrypt(hKey: THandle; pbInput: PByte; cbInput: ULONG; pPaddingInfo: Pointer; pbIV: PByte; cbIV: ULONG; pbOutput: PByte; cbOutput: ULONG; out pcbResult: ULONG; dwFlags: ULONG): Integer; stdcall; external bcrypt;

{ crypt32 DPAPI }
type
  DATA_BLOB = record
    cbData: DWORD;
    pbData: PByte;
  end;

const
  crypt32 = 'crypt32.dll';
  CRYPTPROTECT_UI_FORBIDDEN  = $1;
  CRYPTPROTECT_LOCAL_MACHINE = $4;

function CryptProtectData(pDataIn: Pointer; szDescr: PWideChar; pOptionalEntropy: Pointer; pvReserved, pPromptStruct: Pointer; dwFlags: DWORD; pDataOut: Pointer): BOOL; stdcall; external crypt32;
function CryptUnprotectData(pDataIn: Pointer; ppszDescr: Pointer; pOptionalEntropy: Pointer; pvReserved, pPromptStruct: Pointer; dwFlags: DWORD; pDataOut: Pointer): BOOL; stdcall; external crypt32;

procedure CheckNT(AStatus: Integer; const AWhat: string);
begin
  if AStatus <> 0 then
    raise ECryptError.Create(SRes(@SNtStatusFailed, [AWhat, AStatus]));
end;
{$ENDREGION}

{$REGION 'CNG AES-256-GCM 내부'}
function PtrOf(const B: TBytes): PByte; inline;
begin
  if Length(B) > 0 then
    Result := @B[0]
  else
    Result := nil;
end;

procedure GcmCore(AEncrypt: Boolean; const AKey, ANonce, AIn: TBytes; var AOut: TBytes; var ATag: TBytes);
var
  hAlg, hKey: THandle;
  LObjLen, LResult: ULONG;
  LKeyObj: TBytes;
  LInfo: BCRYPT_AUTHENTICATED_CIPHER_MODE_INFO;
begin
  if Length(AKey) <> 32 then
    raise ECryptError.Create(SRes(@SAes256KeyMustBe32Bytes));

  // GCM nonce 는 12바이트 고정 (암호화 경로와 일치)
  if Length(ANonce) <> 12 then
    raise ECryptError.Create(SRes(@SAesGcmNonceMustBe12Bytes));

  CheckNT(BCryptOpenAlgorithmProvider(hAlg, BCRYPT_AES_ALGORITHM, nil, 0), 'OpenAlg');
  try
    CheckNT(BCryptSetProperty(hAlg, BCRYPT_CHAINING_MODE,
      PByte(PWideChar(BCRYPT_CHAIN_MODE_GCM)),
      (Length(BCRYPT_CHAIN_MODE_GCM) + 1) * SizeOf(WideChar), 0), 'SetGCM');

    CheckNT(BCryptGetProperty(hAlg, BCRYPT_OBJECT_LENGTH, @LObjLen, SizeOf(LObjLen), LResult, 0), 'ObjLen');
    SetLength(LKeyObj, LObjLen);

    CheckNT(BCryptGenerateSymmetricKey(hAlg, hKey, PtrOf(LKeyObj), LObjLen, PtrOf(AKey), Length(AKey), 0), 'GenKey');
    try
      FillChar(LInfo, SizeOf(LInfo), 0);
      LInfo.cbSize := SizeOf(LInfo);
      LInfo.dwInfoVersion := BCRYPT_INIT_AUTH_MODE_INFO_VERSION;
      LInfo.pbNonce := PtrOf(ANonce);
      LInfo.cbNonce := Length(ANonce);

      if AEncrypt then
      begin
        SetLength(ATag, 16);
        LInfo.pbTag := PtrOf(ATag);
        LInfo.cbTag := Length(ATag);
        SetLength(AOut, Length(AIn));
        CheckNT(BCryptEncrypt(hKey, PtrOf(AIn), Length(AIn), @LInfo, nil, 0, PtrOf(AOut), Length(AOut), LResult, 0), 'Encrypt');
        SetLength(AOut, LResult);
      end
      else
      begin
        LInfo.pbTag := PtrOf(ATag);
        LInfo.cbTag := Length(ATag);
        SetLength(AOut, Length(AIn));
        var LStatus := BCryptDecrypt(hKey, PtrOf(AIn), Length(AIn), @LInfo, nil, 0, PtrOf(AOut), Length(AOut), LResult, 0);
        if LStatus <> 0 then
          raise ECryptError.Create(SRes(@SDecryptFailedWrongPasswordOrTampered));

        SetLength(AOut, LResult);
      end;
    finally
      BCryptDestroyKey(hKey);
    end;
  finally
    BCryptCloseAlgorithmProvider(hAlg, 0);
    // CNG 키 오브젝트는 확장된 키 스케줄(비밀)을 보유 — 0으로 소거
    if Length(LKeyObj) > 0 then
      FillChar(LKeyObj[0], Length(LKeyObj), 0);
  end;
end;
{$ENDREGION}

{$ELSE}
{$I System.Crypt.Linux.inc}
{$ENDIF}

{$REGION 'TCrypt'}
const
  CMagic: array[0..3] of Byte = (Ord('S'), Ord('C'), Ord('C'), Ord('1'));

const
  DIGEST_OF: array[THashAlgo] of TDigestAlgo = (daMD5, daSHA1, daSHA256, daSHA384, daSHA512);

class function TCrypt.Hash(const AData: TBytes; AAlgo: THashAlgo): TBytes;
begin
  Result := TDigest.HashBytes(DIGEST_OF[AAlgo], AData);
end;

class function TCrypt.HashHex(const AData: TBytes; AAlgo: THashAlgo): string;
begin
  Result := HexEncode(Hash(AData, AAlgo));
end;

class function TCrypt.HashString(const AText: string; AAlgo: THashAlgo): string;
begin
  Result := HashHex(TEncoding.UTF8.GetBytes(AText), AAlgo);
end;

class function TCrypt.HMAC(const AData, AKey: TBytes; AAlgo: THashAlgo): TBytes;
begin
  Result := THmac.MacBytes(DIGEST_OF[AAlgo], AKey, AData);
end;

class function TCrypt.RandomBytes(ALen: Integer): TBytes;
begin
  SetLength(Result, ALen);
  if ALen > 0 then
{$IFDEF MSWINDOWS}
    CheckNT(BCryptGenRandom(0, @Result[0], ALen, BCRYPT_USE_SYSTEM_PREFERRED_RNG), 'GenRandom');
{$ELSE}
  begin
    var LStatus := OsRandomBytes(@Result[0], ALen);
    if LStatus <> 0 then
      raise ECryptError.Create(SysErrorMessage(LStatus));
  end;
{$ENDIF}
end;

class function TCrypt.PBKDF2(const APassword, ASalt: TBytes; AIterations, ADkLen: Integer; AAlgo: THashAlgo): TBytes;
begin
  if (AIterations < 1) or (ADkLen < 0) then
    raise ECryptError.Create(SRes(@SArgumentError));

  Result := Pbkdf2Hmac(DIGEST_OF[AAlgo], APassword, ASalt, Cardinal(AIterations), ADkLen);
end;

class function TCrypt.Encrypt(const APlain: TBytes; const APassword: string; AIterations: Integer): TBytes;
var
  LSalt, LNonce, LTag, LCipher, LKey: TBytes;
  LPos: Integer;
begin
  LSalt := RandomBytes(16);
  LNonce := RandomBytes(12);
  LKey := PBKDF2(TEncoding.UTF8.GetBytes(APassword), LSalt, AIterations, 32, haSHA256);
  try
    LCipher := EncryptGCM(APlain, LKey, LNonce, LTag);

    { SCC1(4) | iters(4) | salt(16) | nonce(12) | tag(16) | cipher }
    SetLength(Result, 4 + 4 + 16 + 12 + 16 + Length(LCipher));
    Move(CMagic[0], Result[0], 4);
    var LIt: UInt32 := AIterations;
    Move(LIt, Result[4], 4);
    Move(LSalt[0], Result[8], 16);
    Move(LNonce[0], Result[24], 12);
    Move(LTag[0], Result[36], 16);
    LPos := 52;
    if Length(LCipher) > 0 then
      Move(LCipher[0], Result[LPos], Length(LCipher));
  finally
    // 유도된 대칭키는 비밀 — 스코프 이탈 전 0으로 소거
    if Length(LKey) > 0 then
      FillChar(LKey[0], Length(LKey), 0);
  end;
end;

class function TCrypt.Decrypt(const ABlob: TBytes; const APassword: string): TBytes;
var
  LSalt, LNonce, LTag, LCipher, LKey: TBytes;
  LIt: UInt32;
begin
  if (Length(ABlob) < 52) or (ABlob[0] <> CMagic[0]) or (ABlob[1] <> CMagic[1]) or (ABlob[2] <> CMagic[2]) or (ABlob[3] <> CMagic[3]) then
    raise ECryptError.Create(SRes(@SInvalidCiphertextHeaderNotSCC1));

  Move(ABlob[4], LIt, 4);
  if (LIt = 0) or (LIt > MaxStoredIterations) then
    raise ECryptError.Create(SRes(@SInvalidCiphertextHeaderNotSCC1));
  SetLength(LSalt, 16);  Move(ABlob[8], LSalt[0], 16);
  SetLength(LNonce, 12); Move(ABlob[24], LNonce[0], 12);
  SetLength(LTag, 16);   Move(ABlob[36], LTag[0], 16);
  SetLength(LCipher, Length(ABlob) - 52);
  if Length(LCipher) > 0 then
    Move(ABlob[52], LCipher[0], Length(LCipher));

  LKey := PBKDF2(TEncoding.UTF8.GetBytes(APassword), LSalt, LIt, 32, haSHA256);
  try
    Result := DecryptGCM(LCipher, LKey, LNonce, LTag);
  finally
    // 유도된 대칭키는 비밀 — 스코프 이탈 전 0으로 소거
    if Length(LKey) > 0 then
      FillChar(LKey[0], Length(LKey), 0);
  end;
end;

class function TCrypt.EncryptString(const AText, APassword: string): TBytes;
begin
  Result := Encrypt(TEncoding.UTF8.GetBytes(AText), APassword);
end;

class function TCrypt.DecryptString(const ABlob: TBytes; const APassword: string): string;
begin
  Result := TEncoding.UTF8.GetString(Decrypt(ABlob, APassword));
end;

class function TCrypt.EncryptGCM(const APlain, AKey, ANonce: TBytes; out ATag: TBytes): TBytes;
begin
  GcmCore(True, AKey, ANonce, APlain, Result, ATag);
end;

class function TCrypt.DecryptGCM(const ACipher, AKey, ANonce, ATag: TBytes): TBytes;
var
  LTag: TBytes;
begin
  // 변조/위조 저항을 위해 전체 길이(16B) 태그만 허용 (절단 태그 거부)
  if Length(ATag) <> 16 then
    raise ECryptError.Create(SRes(@SAesGcmTagMustBe16Bytes));

  LTag := Copy(ATag);
  GcmCore(False, AKey, ANonce, ACipher, Result, LTag);
end;

class function TCrypt.Base64Encode(const AData: TBytes): string;
begin
  Result := TBase64.Encode(AData);
end;

class function TCrypt.Base64Decode(const AText: string): TBytes;
begin
  Result := TBase64.Decode(AText);
end;

class function TCrypt.HexEncode(const AData: TBytes): string;
begin
  Result := HashToHex(AData);
end;

class function TCrypt.HexDecode(const AText: string): TBytes;
begin
  { 홀수 길이는 조용히 절단하지 않고, 비-hex 문자는 raw EConvertError 대신 명확한 도메인 예외로. }
  if Odd(Length(AText)) then
    raise ECryptError.Create(SRes(@SHexDecodeOddLength));

  SetLength(Result, Length(AText) div 2);
  for var I := 0 to Length(Result) - 1 do
  begin
    var LByte: Integer;
    if not TryStrToInt('$' + Copy(AText, I * 2 + 1, 2), LByte) then
      raise ECryptError.Create(SRes(@SHexDecodeInvalidChar, [I * 2 + 1]));

    Result[I] := Byte(LByte);
  end;
end;

class function TCrypt.ProtectData(const AData: TBytes; AScope: TDPAPIScope): TBytes;
{$IFDEF MSWINDOWS}
var
  LIn, LOut: DATA_BLOB;
  LFlags: DWORD;
begin
  LIn.cbData := Length(AData);
  LIn.pbData := PtrOf(AData);
  LFlags := CRYPTPROTECT_UI_FORBIDDEN;   { 비대화형(UI 프롬프트 금지) }
  if AScope = dsMachine then
  begin
    LFlags := LFlags or CRYPTPROTECT_LOCAL_MACHINE;
  end;

  if not CryptProtectData(@LIn, nil, nil, nil, nil, LFlags, @LOut) then
    raise ECryptError.Create(SRes(@SDpapiProtectFailed));

  try
    SetLength(Result, LOut.cbData);
    if LOut.cbData > 0 then
      Move(LOut.pbData^, Result[0], LOut.cbData);
  finally
    LocalFree(HLOCAL(LOut.pbData));
  end;
end;
{$ELSE}
begin
  Result := ProtectWithKeyFile(AData, nil, AScope);
end;
{$ENDIF}

class function TCrypt.UnprotectData(const AData: TBytes): TBytes;
{$IFDEF MSWINDOWS}
var
  LIn, LOut: DATA_BLOB;
begin
  LIn.cbData := Length(AData);
  LIn.pbData := PtrOf(AData);
  if not CryptUnprotectData(@LIn, nil, nil, nil, nil, CRYPTPROTECT_UI_FORBIDDEN, @LOut) then
    raise ECryptError.Create(SRes(@SDpapiUnprotectFailed));

  try
    SetLength(Result, LOut.cbData);
    if LOut.cbData > 0 then
      Move(LOut.pbData^, Result[0], LOut.cbData);
  finally
    LocalFree(HLOCAL(LOut.pbData));
  end;
end;
{$ELSE}
begin
  Result := UnprotectWithKeyFile(AData, nil);
end;
{$ENDIF}

class function TCrypt.ProtectDataWithEntropy(const AData, AEntropy: TBytes; AScope: TDPAPIScope): TBytes;
{$IFDEF MSWINDOWS}
begin
  var LIn: DATA_BLOB;
  LIn.cbData := Length(AData);
  LIn.pbData := PtrOf(AData);

  var LEntropy: DATA_BLOB;
  LEntropy.cbData := Length(AEntropy);
  LEntropy.pbData := PtrOf(AEntropy);

  var LFlags: DWORD := CRYPTPROTECT_UI_FORBIDDEN;

  if AScope = dsMachine then
  begin
    LFlags := LFlags or CRYPTPROTECT_LOCAL_MACHINE;
  end;

  var LOut: DATA_BLOB;

  if not CryptProtectData(@LIn, nil, @LEntropy, nil, nil, LFlags, @LOut) then
  begin
    raise ECryptError.Create(SRes(@SDpapiProtectFailed));
  end;

  try
    SetLength(Result, LOut.cbData);

    if LOut.cbData > 0 then
    begin
      Move(LOut.pbData^, Result[0], LOut.cbData);
    end;
  finally
    LocalFree(HLOCAL(LOut.pbData));
  end;
end;
{$ELSE}
begin
  Result := ProtectWithKeyFile(AData, AEntropy, AScope);
end;
{$ENDIF}

class function TCrypt.UnprotectDataWithEntropy(const AData, AEntropy: TBytes): TBytes;
{$IFDEF MSWINDOWS}
begin
  var LIn: DATA_BLOB;
  LIn.cbData := Length(AData);
  LIn.pbData := PtrOf(AData);

  var LEntropy: DATA_BLOB;
  LEntropy.cbData := Length(AEntropy);
  LEntropy.pbData := PtrOf(AEntropy);

  var LOut: DATA_BLOB;

  if not CryptUnprotectData(@LIn, nil, @LEntropy, nil, nil, CRYPTPROTECT_UI_FORBIDDEN, @LOut) then
  begin
    raise ECryptError.Create(SRes(@SDpapiUnprotectFailed));
  end;

  try
    SetLength(Result, LOut.cbData);

    if LOut.cbData > 0 then
    begin
      Move(LOut.pbData^, Result[0], LOut.cbData);
    end;
  finally
    LocalFree(HLOCAL(LOut.pbData));
  end;
end;
{$ELSE}
begin
  Result := UnprotectWithKeyFile(AData, AEntropy);
end;
{$ENDIF}

{ ── API 키 보호 (구 SCAICrypto 통합) ── }
var
  GDecryptFailed: Boolean = False;

class function TCrypt.ConsumeDecryptFailureFlag: Boolean;
begin
  Result := GDecryptFailed;
  GDecryptFailed := False;
end;

class function TCrypt.DecryptAPIKey(const AEncrypted: string): string;
begin
  if AEncrypted = '' then
  begin
    Exit('');
  end;

  var LBytes: TBytes;
  try
    LBytes := Base64Decode(AEncrypted);
  except
    on E: Exception do
    begin
      { Base64 가 아니면 평문 저장된 레거시 값으로 간주하고 그대로 반환. }
      ODS('[Crypto] Base64 decode error: %s — fallback plaintext', [E.Message]);
      TCrashReport.Breadcrumb('[Crypto] dpapi_fallback_plaintext len=' + IntToStr(Length(AEncrypted)));
      Exit(AEncrypted);
    end;
  end;

  if Length(LBytes) = 0 then
  begin
    TCrashReport.Breadcrumb('[Crypto] dpapi_fallback_plaintext empty_bytes');
    Exit(AEncrypted);
  end;

  try
    Result := TEncoding.UTF8.GetString(UnprotectData(LBytes));
  except
    on E: Exception do
    begin
      { DPAPI 복호화 실패 — 사용자 프로필/머신 변경 시 모든 키가 동시에 실패.
        플래그를 세워 UI 가 시작 시 1회 안내. 원본 base64 노출 방지. }
      GDecryptFailed := True;
      TCrashReport.Breadcrumb(Format(
        '[Crypto] DPAPI decrypt failed len=%d — user/machine migration?',
        [Length(AEncrypted)]));
      ODS('[Crypto] DPAPI decrypt failed (len=%d) — returning empty', [Length(AEncrypted)]);
      Exit('');
    end;
  end;
end;

class function TCrypt.EncryptAPIKey(const AKey: string): string;
begin
  if AKey = '' then
  begin
    Exit('');
  end;

  Result := Base64Encode(ProtectData(TEncoding.UTF8.GetBytes(AKey), dsUser));
end;

class function TCrypt.ModernAvailable: Boolean;
begin
  Result := True;
end;

const
  PBKDF2_PREFIX = '$pbkdf2-sha256$';

function PhcB64Decode(const AText: string): TBytes;
begin
  var LText := AText;
  while Length(LText) mod 4 <> 0 do
  begin
    LText := LText + '=';
  end;

  Result := TNetEncoding.Base64String.DecodeStringToBytes(LText);
end;

{ 길이가 같으면 내용과 무관하게 같은 시간이 걸린다 — 비교 시간으로 해시를 한 바이트씩 맞혀 가지 못하게. }
function ConstantTimeEquals(const A, B: TBytes): Boolean;
begin
  if Length(A) <> Length(B) then
  begin
    Exit(False);
  end;

  var LDiff: Byte := 0;
  for var I := 0 to High(A) do
  begin
    LDiff := LDiff or (A[I] xor B[I]);
  end;

  Result := LDiff = 0;
end;

function Pbkdf2PasswordVerify(const AHash, APassword: string): Boolean;
begin
  Result := False;
  // i=<반복>$<솔트>$<해시>
  var LParts := Copy(AHash, Length(PBKDF2_PREFIX) + 1, MaxInt).Split(['$']);
  if (Length(LParts) <> 3) or not LParts[0].StartsWith('i=') then
  begin
    Exit;
  end;

  var LIterations: Integer;
  if not TryStrToInt(Copy(LParts[0], 3, MaxInt), LIterations) or (LIterations <= 0) or
    (LIterations > MaxStoredIterations) then
  begin
    Exit;
  end;

  var LSalt := PhcB64Decode(LParts[1]);
  var LExpected := PhcB64Decode(LParts[2]);
  if (Length(LSalt) = 0) or (Length(LExpected) = 0) then
  begin
    Exit;
  end;

  var LActual := TCrypt.PBKDF2(TEncoding.UTF8.GetBytes(APassword), LSalt, LIterations, Length(LExpected), haSHA256);
  Result := ConstantTimeEquals(LActual, LExpected);
end;

const
  // libsodium crypto_pwhash_str 의 INTERACTIVE 기본값
  ARGON2_ITERATIONS = 2;
  ARGON2_MEM_KIB = 65536;
  ARGON2_SALT_LEN = 16;

class function TCrypt.PasswordHash(const APassword: string): string;
begin
  var LPassword := TEncoding.UTF8.GetBytes(APassword);
  try
    Result := Argon2HashString(atArgon2id, ARGON2_ITERATIONS, ARGON2_MEM_KIB, 1, LPassword, RandomBytes(ARGON2_SALT_LEN));
  finally
    if Length(LPassword) > 0 then
    begin
      FillChar(LPassword[0], Length(LPassword), 0);
    end;
  end;
end;

class function TCrypt.PasswordVerify(const AHash, APassword: string): Boolean;
begin
  if AHash.StartsWith(PBKDF2_PREFIX) then
  begin
    Exit(Pbkdf2PasswordVerify(AHash, APassword));
  end;

  if not AHash.StartsWith('$argon2') then
  begin
    Exit(False);
  end;

  var LPassword := TEncoding.UTF8.GetBytes(APassword);
  try
    Result := Argon2VerifyString(AHash, LPassword);
  finally
    if Length(LPassword) > 0 then
    begin
      FillChar(LPassword[0], Length(LPassword), 0);
    end;
  end;
end;

class procedure TCrypt.SignKeypair(out APublicKey, APrivateKey: TBytes);
begin
  var LSeed := RandomBytes(32);
  try
    APublicKey := Ed25519PublicKey(LSeed);
    APrivateKey := LSeed + APublicKey;
  finally
    FillChar(LSeed[0], Length(LSeed), 0);
  end;
end;

class function TCrypt.Sign(const AMsg, APrivateKey: TBytes): TBytes;
begin
  if Length(APrivateKey) <> 64 then
  begin
    raise ECryptError.Create(SRes(@SEd25519PrivateKeyMustBe64Bytes));
  end;

  Result := Ed25519Sign(AMsg, APrivateKey);
end;

class function TCrypt.Verify(const AMsg, ASignature, APublicKey: TBytes): Boolean;
begin
  Result := Ed25519Verify(AMsg, ASignature, APublicKey);
end;

class function TCrypt.SecretBox(const APlain, AKey32, ANonce24: TBytes): TBytes;
begin
  if (Length(AKey32) <> 32) or (Length(ANonce24) <> 24) then
  begin
    raise ECryptError.Create(SRes(@SSecretboxKeyNonceSizeRequired));
  end;

  Result := SecretBoxSeal(APlain, AKey32, ANonce24);
end;

class function TCrypt.SecretBoxOpen(const ABox, AKey32, ANonce24: TBytes): TBytes;
begin
  if (Length(AKey32) <> 32) or (Length(ANonce24) <> 24) or (Length(ABox) < 16) then
  begin
    raise ECryptError.Create(SRes(@SArgumentError));
  end;

  if not System.Crypt.SecretBox.SecretBoxOpen(ABox, AKey32, ANonce24, Result) then
  begin
    raise ECryptError.Create(SRes(@SSecretboxDecryptFailedAuthFailed));
  end;
end;
{$ENDREGION}

var
  CryptResStrings: array[0..13] of TResStringItem;

initialization
{$IFNDEF MSWINDOWS}
  InitCriticalSection(CryptoLock);
{$ENDIF}
  CryptResStrings[0].Res := @SNtStatusFailed; CryptResStrings[0].Name := 'SNtStatusFailed';
  CryptResStrings[1].Res := @SAes256KeyMustBe32Bytes; CryptResStrings[1].Name := 'SAes256KeyMustBe32Bytes';
  CryptResStrings[2].Res := @SAesGcmNonceMustBe12Bytes; CryptResStrings[2].Name := 'SAesGcmNonceMustBe12Bytes';
  CryptResStrings[3].Res := @SDecryptFailedWrongPasswordOrTampered; CryptResStrings[3].Name := 'SDecryptFailedWrongPasswordOrTampered';
  CryptResStrings[4].Res := @SInvalidCiphertextHeaderNotSCC1; CryptResStrings[4].Name := 'SInvalidCiphertextHeaderNotSCC1';
  CryptResStrings[5].Res := @SAesGcmTagMustBe16Bytes; CryptResStrings[5].Name := 'SAesGcmTagMustBe16Bytes';
  CryptResStrings[6].Res := @SHexDecodeOddLength; CryptResStrings[6].Name := 'SHexDecodeOddLength';
  CryptResStrings[7].Res := @SHexDecodeInvalidChar; CryptResStrings[7].Name := 'SHexDecodeInvalidChar';
  CryptResStrings[8].Res := @SDpapiProtectFailed; CryptResStrings[8].Name := 'SDpapiProtectFailed';
  CryptResStrings[9].Res := @SDpapiUnprotectFailed; CryptResStrings[9].Name := 'SDpapiUnprotectFailed';
  CryptResStrings[10].Res := @SEd25519PrivateKeyMustBe64Bytes; CryptResStrings[10].Name := 'SEd25519PrivateKeyMustBe64Bytes';
  CryptResStrings[11].Res := @SSecretboxKeyNonceSizeRequired; CryptResStrings[11].Name := 'SSecretboxKeyNonceSizeRequired';
  CryptResStrings[12].Res := @SArgumentError; CryptResStrings[12].Name := 'SArgumentError';
  CryptResStrings[13].Res := @SSecretboxDecryptFailedAuthFailed; CryptResStrings[13].Name := 'SSecretboxDecryptFailedAuthFailed';
  RegisterLangStrings('System.Crypt', CryptResStrings);

finalization
  UnregisterLangStrings(CryptResStrings);
{$IFNDEF MSWINDOWS}
  DoneCriticalSection(CryptoLock);
{$ENDIF}

end.
