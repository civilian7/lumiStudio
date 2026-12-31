unit Reporting.OpenSsl;

{ The ciphers of a report on Linux, by the system's OpenSSL 3 (libcrypto.so.3), where Windows has its own (bcrypt.dll):
  AES-CBC for a protected PDF and a signing key's file, ECDSA over P-256 for the signed code. }

interface

{$REGION 'uses'}
uses
  System.SysUtils;
{$ENDREGION}

type
  { an EVP_PKEY; 0: none }
  TReportKeyHandle = NativeUInt;

{ AKey 16 or 32 bytes (AES-128, AES-256), AVector 16. APadded: PKCS #7; else AData is of whole blocks. False: what was decrypted has no padding
  (a wrong key) }
function AesCbc(const AKey, AVector, AData: TBytes; AEncrypts, APadded: Boolean; out AResult: TBytes): Boolean;

{ APoint: X and Y; ASecret: nil for a public key. False: no key of the curve. FreeKey frees it }
function ImportKey(const APoint, ASecret: TBytes; out AKey: TReportKeyHandle): Boolean;
function NewKey(out APoint: TBytes): TReportKeyHandle;
procedure FreeKey(AKey: TReportKeyHandle);
function SecretOf(AKey: TReportKeyHandle): TBytes;
{ R and S, 32 bytes each }
function SignHash(AKey: TReportKeyHandle; const AHash: TBytes): TBytes;
function VerifyHash(AKey: TReportKeyHandle; const AHash, ASignature: TBytes): Boolean;

implementation

{$REGION 'uses'}
uses
  System.Lang,
  System.SyncObjs,
  dl;
{$ENDREGION}

resourcestring
  SReportNoCryptoLibrary = '보고서의 암호화와 서명에 필요한 libcrypto.so.3(OpenSSL 3)을 쓸 수 없습니다: %s';

const
  NUMBER_SIZE = 32;

type
  TOpenSslApi = record
    CipherContextNew: function: Pointer; cdecl;
    CipherContextFree: procedure(AContext: Pointer); cdecl;
    CipherContextPadding: function(AContext: Pointer; APads: LongInt): LongInt; cdecl;
    Aes128Cbc, Aes256Cbc: function: Pointer; cdecl;
    CipherInit: function(AContext, ACipher, AEngine: Pointer; AKey, AVector: PByte; AEncrypts: LongInt): LongInt; cdecl;
    CipherUpdate: function(AContext: Pointer; AOut: PByte; var AOutSize: LongInt; AIn: PByte; AInSize: LongInt): LongInt;
      cdecl;
    CipherFinal: function(AContext: Pointer; AOut: PByte; var AOutSize: LongInt): LongInt; cdecl;
    ReadPublicKey: function(AKey: Pointer; var APlace: PByte; ASize: NativeInt): Pointer; cdecl;
    ReadPrivateKey: function(AKey: Pointer; var APlace: PByte; ASize: NativeInt): Pointer; cdecl;
    KeyFree: procedure(AKey: Pointer); cdecl;
    KeyBytes: function(AKey: Pointer; AName: PAnsiChar; AOut: PByte; AMost: NativeUInt; out ASize: NativeUInt): LongInt;
      cdecl;
    KeyNumber: function(AKey: Pointer; AName: PAnsiChar; var ANumber: Pointer): LongInt; cdecl;
    NumberBytes: function(ANumber: Pointer; AOut: PByte; ASize: LongInt): LongInt; cdecl;
    NumberFree: procedure(ANumber: Pointer); cdecl;
    ContextNamed: function(ALibrary: Pointer; AName, AProperties: PAnsiChar): Pointer; cdecl;
    ContextOf: function(AKey, AEngine: Pointer): Pointer; cdecl;
    ContextFree: procedure(AContext: Pointer); cdecl;
    GenerateInit: function(AContext: Pointer): LongInt; cdecl;
    SetGroup: function(AContext: Pointer; AName: PAnsiChar): LongInt; cdecl;
    Generate: function(AContext: Pointer; var AKey: Pointer): LongInt; cdecl;
    SignInit: function(AContext: Pointer): LongInt; cdecl;
    Sign: function(AContext: Pointer; ASignature: PByte; var ASize: NativeUInt; AHash: PByte; AHashSize: NativeUInt):
      LongInt; cdecl;
    VerifyInit: function(AContext: Pointer): LongInt; cdecl;
    Verify: function(AContext: Pointer; ASignature: PByte; ASize: NativeUInt; AHash: PByte; AHashSize: NativeUInt):
      LongInt; cdecl;
  end;

var
  ApiLock: TCriticalSection;
  ApiIsLoaded: Boolean;
  LoadedApi: TOpenSslApi;

function Api: TOpenSslApi;

  function Need(AHandle: Pointer; const AName: AnsiString): Pointer;
  begin
    Result := dlsym(AHandle, PAnsiChar(AName));
    if Result = nil then
      raise EOSError.Create(SRes(@SReportNoCryptoLibrary, [string(AName)]));
  end;

begin
  ApiLock.Enter;
  try
    if not ApiIsLoaded then
    begin
      { the system's: a security update of it is one for us too. Never unloaded, as OpenSSL wants it }
      var Handle := dlopen('libcrypto.so.3', RTLD_NOW);
      if Handle = nil then
        raise EOSError.Create(SRes(@SReportNoCryptoLibrary, [string(AnsiString(dlerror()))]));
      @LoadedApi.CipherContextNew := Need(Handle, 'EVP_CIPHER_CTX_new');
      @LoadedApi.CipherContextFree := Need(Handle, 'EVP_CIPHER_CTX_free');
      @LoadedApi.CipherContextPadding := Need(Handle, 'EVP_CIPHER_CTX_set_padding');
      @LoadedApi.Aes128Cbc := Need(Handle, 'EVP_aes_128_cbc');
      @LoadedApi.Aes256Cbc := Need(Handle, 'EVP_aes_256_cbc');
      @LoadedApi.CipherInit := Need(Handle, 'EVP_CipherInit_ex');
      @LoadedApi.CipherUpdate := Need(Handle, 'EVP_CipherUpdate');
      @LoadedApi.CipherFinal := Need(Handle, 'EVP_CipherFinal_ex');
      @LoadedApi.ReadPublicKey := Need(Handle, 'd2i_PUBKEY');
      @LoadedApi.ReadPrivateKey := Need(Handle, 'd2i_AutoPrivateKey');
      @LoadedApi.KeyFree := Need(Handle, 'EVP_PKEY_free');
      @LoadedApi.KeyBytes := Need(Handle, 'EVP_PKEY_get_octet_string_param');
      @LoadedApi.KeyNumber := Need(Handle, 'EVP_PKEY_get_bn_param');
      @LoadedApi.NumberBytes := Need(Handle, 'BN_bn2binpad');
      @LoadedApi.NumberFree := Need(Handle, 'BN_clear_free');
      @LoadedApi.ContextNamed := Need(Handle, 'EVP_PKEY_CTX_new_from_name');
      @LoadedApi.ContextOf := Need(Handle, 'EVP_PKEY_CTX_new');
      @LoadedApi.ContextFree := Need(Handle, 'EVP_PKEY_CTX_free');
      @LoadedApi.GenerateInit := Need(Handle, 'EVP_PKEY_keygen_init');
      @LoadedApi.SetGroup := Need(Handle, 'EVP_PKEY_CTX_set_group_name');
      @LoadedApi.Generate := Need(Handle, 'EVP_PKEY_generate');
      @LoadedApi.SignInit := Need(Handle, 'EVP_PKEY_sign_init');
      @LoadedApi.Sign := Need(Handle, 'EVP_PKEY_sign');
      @LoadedApi.VerifyInit := Need(Handle, 'EVP_PKEY_verify_init');
      @LoadedApi.Verify := Need(Handle, 'EVP_PKEY_verify');
      ApiIsLoaded := True;
    end;
    Result := LoadedApi;
  finally
    ApiLock.Leave;
  end;
end;

procedure Require(ASucceeded: Boolean; const AWhat: string);
begin
  if not ASucceeded then
    raise EOSError.CreateFmt('libcrypto: %s', [AWhat]);
end;

function AesCbc(const AKey, AVector, AData: TBytes; AEncrypts, APadded: Boolean; out AResult: TBytes): Boolean;
begin
  Require((Length(AKey) in [16, 32]) and (Length(AVector) = 16), 'AES-CBC');
  var Ssl := Api;
  var Context := Ssl.CipherContextNew();
  Require(Context <> nil, 'EVP_CIPHER_CTX_new');
  try
    var Algorithm := if Length(AKey) = 16 then Ssl.Aes128Cbc() else Ssl.Aes256Cbc();
    Require(Ssl.CipherInit(Context, Algorithm, nil, @AKey[0], @AVector[0], Ord(AEncrypts)) = 1, 'EVP_CipherInit_ex');
    Ssl.CipherContextPadding(Context, Ord(APadded));
    { of its own: AResult may be AData }
    var Text: TBytes;
    SetLength(Text, Length(AData) + 16);
    var Size: LongInt := 0;
    if AData <> nil then
      Require(Ssl.CipherUpdate(Context, @Text[0], Size, @AData[0], Length(AData)) = 1, 'EVP_CipherUpdate');
    var Rest: LongInt := 0;
    Result := Ssl.CipherFinal(Context, @Text[Size], Rest) = 1;
    Require(Result or not AEncrypts, 'EVP_CipherFinal_ex');
    SetLength(Text, if Result then Size + Rest else 0);
    AResult := Text;
  finally
    { wipes the key in it }
    Ssl.CipherContextFree(Context);
  end;
end;

function ImportKey(const APoint, ASecret: TBytes; out AKey: TReportKeyHandle): Boolean;
const
  { everything of a P-256 key's DER that is the same in each: SubjectPublicKeyInfo, and PKCS #8 before the secret and
    between it and the point }
  PublicStart: TBytes = [$30, $59, $30, $13, $06, $07, $2A, $86, $48, $CE, $3D, $02, $01, $06, $08, $2A, $86, $48, $CE,
    $3D, $03, $01, $07, $03, $42, $00, $04];
  PrivateStart: TBytes = [$30, $81, $87, $02, $01, $00, $30, $13, $06, $07, $2A, $86, $48, $CE, $3D, $02, $01, $06, $08,
    $2A, $86, $48, $CE, $3D, $03, $01, $07, $04, $6D, $30, $6B, $02, $01, $01, $04, $20];
  PrivateMiddle: TBytes = [$A1, $44, $03, $42, $00, $04];
begin
  AKey := 0;
  if (Length(APoint) <> 2 * NUMBER_SIZE) or not (Length(ASecret) in [0, NUMBER_SIZE]) then
    Exit(False);
  var Der := if ASecret = nil then PublicStart + APoint else PrivateStart + ASecret + PrivateMiddle + APoint;
  var Place: PByte := @Der[0];
  { a point that is not on the curve is refused here }
  if ASecret = nil then
    AKey := TReportKeyHandle(Api.ReadPublicKey(nil, Place, Length(Der)))
  else
    AKey := TReportKeyHandle(Api.ReadPrivateKey(nil, Place, Length(Der)));
  FillChar(Der[0], Length(Der), 0);
  Result := AKey <> 0;
end;

function NewKey(out APoint: TBytes): TReportKeyHandle;
begin
  var Ssl := Api;
  var Key: Pointer := nil;
  var Context := Ssl.ContextNamed(nil, 'EC', nil);
  Require(Context <> nil, 'EVP_PKEY_CTX_new_from_name');
  try
    Require((Ssl.GenerateInit(Context) = 1) and (Ssl.SetGroup(Context, 'P-256') = 1) and (Ssl.Generate(Context, Key) = 1),
      'EVP_PKEY_generate');
  finally
    Ssl.ContextFree(Context);
  end;

  { 4, X and Y }
  var Point: array[0..2 * NUMBER_SIZE] of Byte;
  var Size: NativeUInt := 0;
  if (Ssl.KeyBytes(Key, 'pub', @Point[0], SizeOf(Point), Size) <> 1) or (Size <> SizeOf(Point)) or (Point[0] <> 4) then
  begin
    Ssl.KeyFree(Key);
    Require(False, 'EVP_PKEY_get_octet_string_param');
  end;
  SetLength(APoint, 2 * NUMBER_SIZE);
  Move(Point[1], APoint[0], 2 * NUMBER_SIZE);
  Result := TReportKeyHandle(Key);
end;

procedure FreeKey(AKey: TReportKeyHandle);
begin
  if AKey <> 0 then
    Api.KeyFree(Pointer(AKey));
end;

function SecretOf(AKey: TReportKeyHandle): TBytes;
begin
  var Ssl := Api;
  var Number: Pointer := nil;
  Require(Ssl.KeyNumber(Pointer(AKey), 'priv', Number) = 1, 'EVP_PKEY_get_bn_param');
  try
    SetLength(Result, NUMBER_SIZE);
    Require(Ssl.NumberBytes(Number, @Result[0], NUMBER_SIZE) = NUMBER_SIZE, 'BN_bn2binpad');
  finally
    Ssl.NumberFree(Number);
  end;
end;

{ OpenSSL writes a signature as DER: a sequence of two whole numbers }
function DerNumber(const ASignature: TBytes; AStart: Integer): TBytes;
begin
  var First := AStart;
  while (First < AStart + NUMBER_SIZE - 1) and (ASignature[First] = 0) do
    Inc(First);
  Result := Copy(ASignature, First, AStart + NUMBER_SIZE - First);
  if Result[0] >= $80 then
    Result := TBytes.Create(0) + Result;
  Result := TBytes.Create($02, Length(Result)) + Result;
end;

{ the number at APlace of ADer, into the 32 bytes of ASignature that end before AEnd }
procedure TakeNumber(const ADer: TBytes; var APlace: Integer; var ASignature: TBytes; AEnd: Integer);
begin
  Require((APlace + 1 < Length(ADer)) and (ADer[APlace] = $02) and (APlace + 2 + ADer[APlace + 1] <= Length(ADer)),
    'ECDSA-Sig-Value');
  var Size: Integer := ADer[APlace + 1];
  var Start := APlace + 2;
  APlace := Start + Size;
  while (Size > NUMBER_SIZE) and (ADer[Start] = 0) do
  begin
    Inc(Start);
    Dec(Size);
  end;
  Require(Size in [1..NUMBER_SIZE], 'ECDSA-Sig-Value');
  Move(ADer[Start], ASignature[AEnd - Size], Size);
end;

function SignHash(AKey: TReportKeyHandle; const AHash: TBytes): TBytes;
begin
  var Ssl := Api;
  var Context := Ssl.ContextOf(Pointer(AKey), nil);
  Require(Context <> nil, 'EVP_PKEY_CTX_new');
  try
    { a P-256 one has 72 at most }
    var Der: TBytes;
    SetLength(Der, 128);
    var Size: NativeUInt := Length(Der);
    Require((Ssl.SignInit(Context) = 1) and (Ssl.Sign(Context, @Der[0], Size, @AHash[0], Length(AHash)) = 1),
      'EVP_PKEY_sign');
    SetLength(Der, Size);
    SetLength(Result, 2 * NUMBER_SIZE);
    FillChar(Result[0], Length(Result), 0);
    var Place := 2;
    TakeNumber(Der, Place, Result, NUMBER_SIZE);
    TakeNumber(Der, Place, Result, 2 * NUMBER_SIZE);
  finally
    Ssl.ContextFree(Context);
  end;
end;

function VerifyHash(AKey: TReportKeyHandle; const AHash, ASignature: TBytes): Boolean;
begin
  if Length(ASignature) <> 2 * NUMBER_SIZE then
    Exit(False);
  var Numbers := DerNumber(ASignature, 0) + DerNumber(ASignature, NUMBER_SIZE);
  var Der := TBytes.Create($30, Length(Numbers)) + Numbers;
  var Ssl := Api;
  var Context := Ssl.ContextOf(Pointer(AKey), nil);
  Require(Context <> nil, 'EVP_PKEY_CTX_new');
  try
    Result := (Ssl.VerifyInit(Context) = 1) and
      (Ssl.Verify(Context, @Der[0], Length(Der), @AHash[0], Length(AHash)) = 1);
  finally
    Ssl.ContextFree(Context);
  end;
end;

var
  ReportingOpenSslResStrings: array[0..0] of TResStringItem;

initialization
  ApiLock := TCriticalSection.Create;
  ReportingOpenSslResStrings[0].Res := @SReportNoCryptoLibrary; ReportingOpenSslResStrings[0].Name := 'SReportNoCryptoLibrary';
  RegisterLangStrings('Reporting.OpenSsl', ReportingOpenSslResStrings);

finalization
  UnregisterLangStrings(ReportingOpenSslResStrings);
  FreeAndNil(ApiLock);

end.
