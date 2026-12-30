{ The calls of CNG that System.Compress.ZipCrypto makes, over OpenSSL's libcrypto on Linux. A status below 0 is a
  failure, as there. }

const
  AlgorithmAesEcb = nil;
  AlgorithmHmacSha1 = nil;
  CryptoLibrary = 'libcrypto.so.3';

type
  TKindCall = function: Pointer; cdecl;

  TCryptoApi = record
    Pbkdf2: function(APassword: Pointer; APasswordSize: LongInt; ASalt: Pointer; ASaltSize, AIterations: LongInt;
      ADigest: Pointer; AKeySize: LongInt; AKey: Pointer): LongInt; cdecl;
    Sha1: function: Pointer; cdecl;
    { by the size of the key: 16, 24, 32 bytes }
    Aes: array[0..2] of TKindCall;
    NewCipher: function: Pointer; cdecl;
    FreeCipher: procedure(AContext: Pointer); cdecl;
    StartCipher: function(AContext, ACipher, AEngine, AKey, AVector: Pointer): LongInt; cdecl;
    Encrypt: function(AContext, AOutput: Pointer; out AOutputSize: LongInt; AInput: Pointer; AInputSize: LongInt): LongInt; cdecl;
    NewHmac: function: Pointer; cdecl;
    FreeHmac: procedure(AContext: Pointer); cdecl;
    StartHmac: function(AContext, AKey: Pointer; AKeySize: LongInt; ADigest, AEngine: Pointer): LongInt; cdecl;
    AddHmac: function(AContext, AData: Pointer; ASize: SizeUInt): LongInt; cdecl;
    EndHmac: function(AContext, AOutput: Pointer; out ASize: Cardinal): LongInt; cdecl;
  end;

var
  Crypto: TCryptoApi;
  CryptoLock: TRTLCriticalSection;
  CryptoIsLoaded: Boolean;

{ Never unloaded, as OpenSSL wants it }
procedure LoadCrypto;

  function Need(AHandle: Pointer; const AName: AnsiString): Pointer;
  begin
    Result := dlsym(AHandle, PAnsiChar(AName));
    if Result = nil then
      raise ECompressError.Create(CryptoLibrary + ': ' + string(AName));
  end;

begin
  EnterCriticalSection(CryptoLock);
  try
    if CryptoIsLoaded then
      Exit;
    var Handle := dlopen(PAnsiChar(CryptoLibrary), RTLD_NOW);
    if Handle = nil then
      raise ECompressError.Create(string(AnsiString(dlerror())));
    @Crypto.Pbkdf2 := Need(Handle, 'PKCS5_PBKDF2_HMAC');
    @Crypto.Sha1 := Need(Handle, 'EVP_sha1');
    @Crypto.Aes[0] := Need(Handle, 'EVP_aes_128_ecb');
    @Crypto.Aes[1] := Need(Handle, 'EVP_aes_192_ecb');
    @Crypto.Aes[2] := Need(Handle, 'EVP_aes_256_ecb');
    @Crypto.NewCipher := Need(Handle, 'EVP_CIPHER_CTX_new');
    @Crypto.FreeCipher := Need(Handle, 'EVP_CIPHER_CTX_free');
    @Crypto.StartCipher := Need(Handle, 'EVP_EncryptInit_ex');
    @Crypto.Encrypt := Need(Handle, 'EVP_EncryptUpdate');
    @Crypto.NewHmac := Need(Handle, 'HMAC_CTX_new');
    @Crypto.FreeHmac := Need(Handle, 'HMAC_CTX_free');
    @Crypto.StartHmac := Need(Handle, 'HMAC_Init_ex');
    @Crypto.AddHmac := Need(Handle, 'HMAC_Update');
    @Crypto.EndHmac := Need(Handle, 'HMAC_Final');
    CryptoIsLoaded := True;
  finally
    LeaveCriticalSection(CryptoLock);
  end;
end;

{ OpenSSL says 1 when it worked }
function StatusOf(AResult: LongInt): Integer;
begin
  Result := if AResult = 1 then 0 else -1;
end;

function BCryptGenRandom(AAlgorithm: THandle; ABuffer: PByte; ASize, AFlags: Cardinal): Integer;
begin
  Result := if OsRandomBytes(ABuffer, ASize) = 0 then 0 else -1;
end;

function BCryptDeriveKeyPBKDF2(APrf: Pointer; APassword: PByte; APasswordSize: Cardinal; ASalt: PByte;
  ASaltSize: Cardinal; AIterations: UInt64; AKey: PByte; AKeySize, AFlags: Cardinal): Integer;
begin
  LoadCrypto;
  Result := StatusOf(Crypto.Pbkdf2(APassword, APasswordSize, ASalt, ASaltSize, AIterations, Crypto.Sha1(), AKeySize, AKey));
end;

function BCryptGenerateSymmetricKey(AAlgorithm: Pointer; out AKey: TCryptHandle; AObject: PByte; AObjectSize: Cardinal;
  ASecret: PByte; ASecretSize, AFlags: Cardinal): Integer;
begin
  AKey := nil;
  if (ASecretSize <> 16) and (ASecretSize <> 24) and (ASecretSize <> 32) then
    Exit(-1);
  LoadCrypto;
  AKey := Crypto.NewCipher();
  Result := if AKey = nil then -1
    else StatusOf(Crypto.StartCipher(AKey, Crypto.Aes[ASecretSize div 8 - 2](), nil, ASecret, nil));
end;

procedure BCryptDestroyKey(AKey: TCryptHandle);
begin
  Crypto.FreeCipher(AKey);
end;

{ whole blocks: each is written as it comes }
function BCryptEncrypt(AKey: TCryptHandle; AInput: PByte; AInputSize: Cardinal; APadding: Pointer; AVector: PByte;
  AVectorSize: Cardinal; AOutput: PByte; AOutputSize: Cardinal; out AResult: Cardinal; AFlags: Cardinal): Integer;
var
  Size: LongInt;
begin
  Result := StatusOf(Crypto.Encrypt(AKey, AOutput, Size, AInput, AInputSize));
  AResult := Size;
  if AResult <> AInputSize then
    Result := -1;
end;

function BCryptCreateHash(AAlgorithm: Pointer; out AHash: TCryptHandle; AObject: PByte; AObjectSize: Cardinal;
  ASecret: PByte; ASecretSize, AFlags: Cardinal): Integer;
begin
  LoadCrypto;
  AHash := Crypto.NewHmac();
  Result := if AHash = nil then -1 else StatusOf(Crypto.StartHmac(AHash, ASecret, ASecretSize, Crypto.Sha1(), nil));
end;

function BCryptHashData(AHash: TCryptHandle; AInput: PByte; AInputSize, AFlags: Cardinal): Integer;
begin
  Result := StatusOf(Crypto.AddHmac(AHash, AInput, AInputSize));
end;

function BCryptFinishHash(AHash: TCryptHandle; AOutput: PByte; AOutputSize, AFlags: Cardinal): Integer;
var
  Size: Cardinal;
begin
  Result := StatusOf(Crypto.EndHmac(AHash, AOutput, Size));
  if Size <> AOutputSize then
    Result := -1;
end;

procedure BCryptDestroyHash(AHash: TCryptHandle);
begin
  Crypto.FreeHmac(AHash);
end;
