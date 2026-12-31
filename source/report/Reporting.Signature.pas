unit Reporting.Signature;

{ A document's own values, signed: the code on a page (SignatureCode) carries them as a JWS (RFC 7515, ES256: ECDSA over
  P-256 with SHA-256), so whoever holds the public key can tell that they are the issuer's and unchanged - with this
  unit or with any JOSE library. The values are shown to a person, who compares them with the paper; nothing here
  compares a scanned picture. A copy of the whole document carries the same code: it is not told apart.
  The keys are PEM files as OpenSSL writes them (PKCS #8, SubjectPublicKeyInfo). The cipher is the system's own: Windows' CNG, on
  Linux OpenSSL 3. }

interface

{$REGION 'uses'}
uses
  System.SysUtils;
{$ENDREGION}

type
  EReportSignature = class(Exception);

  TReportSignedField = record
    Name, Value: string;
    class function Make(const AName, AValue: string): TReportSignedField; static;
  end;

  { what checks a signature; it is no secret }
  TReportPublicKey = record
  private
    { X and Y, 32 bytes each }
    FPoint: TBytes;
  public
    class function FromPem(const AText: string): TReportPublicKey; static;
    class function FromFile(const AFileName: string): TReportPublicKey; static;
    function ToPem: string;
    { a short name of the key, written in what it signs }
    function KeyId: string;
    function Verify(const AData, ASignature: TBytes): Boolean;
  end;

  { What signs: the issuer's secret. It belongs to the application, never to a template }
  TReportSigningKey = class
  private
    { the system's: bcrypt's, or an EVP_PKEY }
    FKey: NativeUInt;
    FPublicKey: TReportPublicKey;
    { X, Y and the secret number }
    procedure Import(const APoint, ASecret: TBytes);
    function ExportSecret: TBytes;
  public
    { a new key }
    constructor Create;
    constructor CreateFromPem(const AText: string; const APassword: string = '');
    constructor CreateFromFile(const AFileName: string; const APassword: string = '');
    destructor Destroy; override;
    { with a password the key is encrypted (PBES2, AES-256) }
    function ToPem(const APassword: string = ''): string;
    { R and S, 32 bytes each }
    function Sign(const AData: TBytes): TBytes;
    property PublicKey: TReportPublicKey read FPublicKey;
  end;

  TReportSignatureState = (
    { no signed code, or not a whole one }
    ssUnreadable,
    { signed with a key that was not given }
    ssUnknownKey,
    { the values are not what was signed }
    ssAltered,
    ssGenuine);

  TReportSignatureCheck = record
    State: TReportSignatureState;
    KeyId: string;
    { only of a genuine one: what is not proved is not shown }
    Fields: TArray<TReportSignedField>;
  end;

  TReportSignature = class
  public
    { what the code carries }
    class function Encode(AKey: TReportSigningKey; const AFields: TArray<TReportSignedField>): string; static;
    { as long as a signed one, and signed by nobody: for the look of a design }
    class function Sample(const AFields: TArray<TReportSignedField>): string; static;
    { AText: as a reader read it; what stands before a # (a web address) is not looked at }
    class function Check(const AText: string; const AKeys: TArray<TReportPublicKey>): TReportSignatureCheck; static;
  end;

implementation

{$REGION 'uses'}
uses
  System.Classes,
  System.IOUtils,
  System.Lang,
  System.Json,
  {$IFDEF LINUX}
  Reporting.OpenSsl,
  {$ENDIF}
  System.Crypt;
{$ENDREGION}

resourcestring
  SSignatureKeyFile = '서명 키 파일이 아닙니다. P-256 키를 담은 PEM(PKCS #8) 파일이어야 합니다';
  SSignaturePublicFile = '공개 키 파일이 아닙니다. P-256 공개 키를 담은 PEM 파일이어야 합니다';
  SSignaturePassword = '서명 키의 암호가 맞지 않습니다';
  SSignaturePasswordNeeded = '서명 키에 암호가 걸려 있습니다';
  SSignatureFieldName = '서명할 항목의 이름이 비었거나 겹칩니다: %s';

{$REGION 'keys and ciphers of the system'}
const
  NUMBER_SIZE = 32;

procedure Wipe(var ABytes: TBytes);
begin
  if Length(ABytes) > 0 then
    FillChar(ABytes[0], Length(ABytes), 0);
  ABytes := nil;
end;

{$IFDEF MSWINDOWS}
type
  TReportKeyHandle = THandle;

const
  bcrypt = 'bcrypt.dll';
  BCRYPT_BLOCK_PADDING = 1;
  BCRYPT_ALG_HANDLE_HMAC_FLAG = 8;
  PUBLIC_MAGIC = $31534345;
  PRIVATE_MAGIC = $32534345;

type
  TKeyBlob = packed record
    Magic, PartSize: Cardinal;
    { X, Y and, in a private one, the secret }
    Parts: array[0..3 * NUMBER_SIZE - 1] of Byte;
  end;

function BCryptOpenAlgorithmProvider(out AAlgorithm: THandle; AId, AImplementation: PWideChar; AFlags: Cardinal): Integer;
  stdcall; external bcrypt;
function BCryptCloseAlgorithmProvider(AAlgorithm: THandle; AFlags: Cardinal): Integer; stdcall; external bcrypt;
function BCryptSetProperty(AObject: THandle; AProperty: PWideChar; AInput: Pointer; ASize, AFlags: Cardinal): Integer;
  stdcall; external bcrypt;
function BCryptGenerateKeyPair(AAlgorithm: THandle; out AKey: THandle; ABits, AFlags: Cardinal): Integer; stdcall;
  external bcrypt;
function BCryptFinalizeKeyPair(AKey: THandle; AFlags: Cardinal): Integer; stdcall; external bcrypt;
function BCryptImportKeyPair(AAlgorithm, AImportKey: THandle; ABlobType: PWideChar; out AKey: THandle; ABlob: Pointer;
  ASize, AFlags: Cardinal): Integer; stdcall; external bcrypt;
function BCryptExportKey(AKey, AExportKey: THandle; ABlobType: PWideChar; ABlob: Pointer; ASize: Cardinal;
  out AWritten: Cardinal; AFlags: Cardinal): Integer; stdcall; external bcrypt;
function BCryptDestroyKey(AKey: THandle): Integer; stdcall; external bcrypt;
function BCryptSignHash(AKey: THandle; APadding, AHash: Pointer; AHashSize: Cardinal; ASignature: Pointer;
  ASize: Cardinal; out AWritten: Cardinal; AFlags: Cardinal): Integer; stdcall; external bcrypt;
function BCryptVerifySignature(AKey: THandle; APadding, AHash: Pointer; AHashSize: Cardinal; ASignature: Pointer;
  ASize, AFlags: Cardinal): Integer; stdcall; external bcrypt;
function BCryptDeriveKeyPBKDF2(AAlgorithm: THandle; APassword: Pointer; APasswordSize: Cardinal; ASalt: Pointer;
  ASaltSize: Cardinal; ARounds: UInt64; AOutput: Pointer; AOutputSize, AFlags: Cardinal): Integer; stdcall;
  external bcrypt;
function BCryptGenerateSymmetricKey(AAlgorithm: THandle; out AKey: THandle; AKeyObject: Pointer; AObjectSize: Cardinal;
  ASecret: Pointer; ASecretSize, AFlags: Cardinal): Integer; stdcall; external bcrypt;
function BCryptEncrypt(AKey: THandle; AInput: Pointer; AInputSize: Cardinal; APadding, AVector: Pointer;
  AVectorSize: Cardinal; AOutput: Pointer; AOutputSize: Cardinal; out AWritten: Cardinal; AFlags: Cardinal): Integer;
  stdcall; external bcrypt;
function BCryptDecrypt(AKey: THandle; AInput: Pointer; AInputSize: Cardinal; APadding, AVector: Pointer;
  AVectorSize: Cardinal; AOutput: Pointer; AOutputSize: Cardinal; out AWritten: Cardinal; AFlags: Cardinal): Integer;
  stdcall; external bcrypt;

procedure Require(AStatus: Integer);
begin
  if AStatus < 0 then
    raise EOSError.CreateFmt('bcrypt: 0x%.8x', [Cardinal(AStatus)]);
end;

function OpenAlgorithm(const AName: string; AFlags: Cardinal = 0): THandle;
begin
  Require(BCryptOpenAlgorithmProvider(Result, PWideChar(AName), nil, AFlags));
end;

{ the key a file's password makes, and the file's AES-256-CBC with it }
function Cipher(const APassword: string; const ASalt, AVector, AData: TBytes; ARounds: Integer; AEncrypts: Boolean;
  out AResult: TBytes): Boolean;
begin
  var Password := TEncoding.UTF8.GetBytes(APassword);
  var Secret: TBytes;
  SetLength(Secret, 32);
  var Hash := OpenAlgorithm('SHA256', BCRYPT_ALG_HANDLE_HMAC_FLAG);
  try
    Require(BCryptDeriveKeyPBKDF2(Hash, Pointer(Password), Length(Password), Pointer(ASalt), Length(ASalt), ARounds,
      @Secret[0], Length(Secret), 0));
  finally
    BCryptCloseAlgorithmProvider(Hash, 0);
    Wipe(Password);
  end;

  var Algorithm := OpenAlgorithm('AES');
  var Key: THandle := 0;
  try
    var Chaining: string := 'ChainingModeCBC';
    Require(BCryptSetProperty(Algorithm, 'ChainingMode', PWideChar(Chaining), (Length(Chaining) + 1) * SizeOf(Char), 0));
    Require(BCryptGenerateSymmetricKey(Algorithm, Key, nil, 0, @Secret[0], Length(Secret), 0));
    { the call changes the vector it is given }
    var Vector := Copy(AVector);
    var Written: Cardinal := 0;
    SetLength(AResult, Length(AData) + 16);
    var Status := if AEncrypts then
        BCryptEncrypt(Key, Pointer(AData), Length(AData), nil, @Vector[0], Length(Vector), @AResult[0], Length(AResult),
          Written, BCRYPT_BLOCK_PADDING)
      else
        BCryptDecrypt(Key, Pointer(AData), Length(AData), nil, @Vector[0], Length(Vector), @AResult[0], Length(AResult),
          Written, BCRYPT_BLOCK_PADDING);
    Result := Status >= 0;
    SetLength(AResult, if Result then Written else 0);
  finally
    if Key <> 0 then
      BCryptDestroyKey(Key);
    BCryptCloseAlgorithmProvider(Algorithm, 0);
    Wipe(Secret);
  end;
end;

function ImportKey(const APoint, ASecret: TBytes; out AKey: TReportKeyHandle): Boolean;
begin
  Result := False;
  AKey := 0;
  if (Length(APoint) <> 2 * NUMBER_SIZE) or not (Length(ASecret) in [0, NUMBER_SIZE]) then
    Exit;

  var Blob := Default(TKeyBlob);
  Blob.Magic := if ASecret = nil then PUBLIC_MAGIC else PRIVATE_MAGIC;
  Blob.PartSize := NUMBER_SIZE;
  Move(APoint[0], Blob.Parts[0], 2 * NUMBER_SIZE);
  if ASecret <> nil then
    Move(ASecret[0], Blob.Parts[2 * NUMBER_SIZE], NUMBER_SIZE);
  var Kind: string := if ASecret = nil then 'ECCPUBLICBLOB' else 'ECCPRIVATEBLOB';
  var Algorithm := OpenAlgorithm('ECDSA_P256');
  try
    { a point that is not on the curve is refused here }
    Result := BCryptImportKeyPair(Algorithm, 0, PWideChar(Kind), AKey, @Blob,
      8 + 2 * NUMBER_SIZE + Length(ASecret), 0) >= 0;
  finally
    BCryptCloseAlgorithmProvider(Algorithm, 0);
    FillChar(Blob, SizeOf(Blob), 0);
  end;
end;

procedure FreeKey(AKey: TReportKeyHandle);
begin
  if AKey <> 0 then
    BCryptDestroyKey(AKey);
end;

function NewKey(out APoint: TBytes): TReportKeyHandle;
begin
  var Algorithm := OpenAlgorithm('ECDSA_P256');
  try
    Require(BCryptGenerateKeyPair(Algorithm, Result, 256, 0));
    Require(BCryptFinalizeKeyPair(Result, 0));
  finally
    BCryptCloseAlgorithmProvider(Algorithm, 0);
  end;

  var Blob: TKeyBlob;
  var Written: Cardinal;
  Require(BCryptExportKey(Result, 0, 'ECCPUBLICBLOB', @Blob, SizeOf(Blob), Written, 0));
  SetLength(APoint, 2 * NUMBER_SIZE);
  Move(Blob.Parts[0], APoint[0], 2 * NUMBER_SIZE);
end;

function SecretOf(AKey: TReportKeyHandle): TBytes;
begin
  var Blob: TKeyBlob;
  var Written: Cardinal;
  Require(BCryptExportKey(AKey, 0, 'ECCPRIVATEBLOB', @Blob, SizeOf(Blob), Written, 0));
  SetLength(Result, NUMBER_SIZE);
  Move(Blob.Parts[2 * NUMBER_SIZE], Result[0], NUMBER_SIZE);
  FillChar(Blob, SizeOf(Blob), 0);
end;

function SignHash(AKey: TReportKeyHandle; const AHash: TBytes): TBytes;
begin
  var Written: Cardinal;
  SetLength(Result, 2 * NUMBER_SIZE);
  Require(BCryptSignHash(AKey, nil, @AHash[0], Length(AHash), @Result[0], Length(Result), Written, 0));
end;

function VerifyHash(AKey: TReportKeyHandle; const AHash, ASignature: TBytes): Boolean;
begin
  Result := BCryptVerifySignature(AKey, nil, @AHash[0], Length(AHash), @ASignature[0], Length(ASignature), 0) = 0;
end;
{$ELSE}
{ the key a file's password makes, and the file's AES-256-CBC with it }
function Cipher(const APassword: string; const ASalt, AVector, AData: TBytes; ARounds: Integer; AEncrypts: Boolean;
  out AResult: TBytes): Boolean;
begin
  var Password := TEncoding.UTF8.GetBytes(APassword);
  var Secret := TCrypt.PBKDF2(Password, ASalt, ARounds, 32);
  try
    Result := AesCbc(Secret, AVector, AData, AEncrypts, True, AResult);
  finally
    Wipe(Password);
    Wipe(Secret);
  end;
end;
{$ENDIF}
{$ENDREGION}

{$REGION 'DER and PEM'}
const
  TAG_INTEGER = $02;
  TAG_BITS = $03;
  TAG_OCTETS = $04;
  TAG_NULL = $05;
  TAG_OBJECT = $06;
  TAG_SEQUENCE = $30;
  TAG_PUBLIC = $A1;

  { id-ecPublicKey and prime256v1, each an object identifier }
  OID_EC: TBytes = [$06, $07, $2A, $86, $48, $CE, $3D, $02, $01, $06, $08, $2A, $86, $48, $CE, $3D, $03, $01, $07];
  OID_PBES2: TBytes = [$06, $09, $2A, $86, $48, $86, $F7, $0D, $01, $05, $0D];
  OID_PBKDF2: TBytes = [$06, $09, $2A, $86, $48, $86, $F7, $0D, $01, $05, $0C];
  OID_HMAC_SHA256: TBytes = [$06, $08, $2A, $86, $48, $86, $F7, $0D, $02, $09];
  OID_AES256_CBC: TBytes = [$06, $09, $60, $86, $48, $01, $65, $03, $04, $01, $2A];

  LABEL_PUBLIC = 'PUBLIC KEY';
  LABEL_PRIVATE = 'PRIVATE KEY';
  LABEL_ENCRYPTED = 'ENCRYPTED PRIVATE KEY';

  PASSWORD_ROUNDS = 600000;
  { a file that asks for more is made to keep the program busy }
  MOST_ROUNDS = 10000000;

type
  { reads a DER value's parts one after another; what does not fit is no key }
  TDerReader = record
    Bytes: TBytes;
    Place: Integer;
    class function Over(const ABytes: TBytes): TDerReader; static;
    function AtEnd: Boolean;
    function NextTag: Integer;
    function Read(ATag: Integer; out AContent: TBytes): Boolean;
    { an object identifier, or several, as they stand }
    function Skip(const AExpected: TBytes): Boolean;
  end;

class function TDerReader.Over(const ABytes: TBytes): TDerReader;
begin
  Result.Bytes := ABytes;
  Result.Place := 0;
end;

function TDerReader.AtEnd: Boolean;
begin
  Result := Place >= Length(Bytes);
end;

function TDerReader.NextTag: Integer;
begin
  Result := if AtEnd then -1 else Bytes[Place];
end;

function TDerReader.Read(ATag: Integer; out AContent: TBytes): Boolean;
begin
  AContent := nil;
  if (NextTag <> ATag) or (Place + 1 >= Length(Bytes)) then
    Exit(False);

  var Start := Place + 2;
  var Size: Integer := Bytes[Place + 1];
  if Size >= $80 then
  begin
    var Digits := Size and $7F;
    if not (Digits in [1, 2]) or (Start + Digits > Length(Bytes)) then
      Exit(False);
    Size := 0;
    for var I := 1 to Digits do
    begin
      Size := Size shl 8 or Bytes[Start];
      Inc(Start);
    end;
  end;
  if Start + Size > Length(Bytes) then
    Exit(False);

  AContent := Copy(Bytes, Start, Size);
  Place := Start + Size;
  Result := True;
end;

function TDerReader.Skip(const AExpected: TBytes): Boolean;
begin
  Result := (Place + Length(AExpected) <= Length(Bytes)) and
    CompareMem(@Bytes[Place], @AExpected[0], Length(AExpected));
  if Result then
    Inc(Place, Length(AExpected));
end;

function Der(ATag: Byte; const AContent: TBytes): TBytes;
begin
  var Size := Length(AContent);
  if Size < $80 then
    Result := [ATag, Byte(Size)]
  else if Size < $100 then
    Result := [ATag, $81, Byte(Size)]
  else
    Result := [ATag, $82, Byte(Size shr 8), Byte(Size)];
  Result := Result + AContent;
end;

function PemOf(const ALabel: string; const ABytes: TBytes): string;
begin
  var Text := TCrypt.Base64Encode(ABytes).Replace(#13, '').Replace(#10, '');
  Result := '-----BEGIN ' + ALabel + '-----'#10;
  var Place := 1;
  while Place <= Length(Text) do
  begin
    Result := Result + Copy(Text, Place, 64) + #10;
    Inc(Place, 64);
  end;
  Result := Result + '-----END ' + ALabel + '-----'#10;
end;

function ReadPem(const AText, ALabel: string; out ABytes: TBytes): Boolean;
begin
  ABytes := nil;
  var Opening := '-----BEGIN ' + ALabel + '-----';
  var First := Pos(Opening, AText);
  var Last := Pos('-----END ' + ALabel + '-----', AText);
  if (First = 0) or (Last < First) then
    Exit(False);

  Inc(First, Length(Opening));
  try
    ABytes := TCrypt.Base64Decode(Trim(Copy(AText, First, Last - First)).Replace(#13, '').Replace(#10, ''));
  except
    on Error: Exception do
      ABytes := nil;
  end;
  Result := ABytes <> nil;
end;

{ a point as it is written in a key: no spare bits, uncompressed }
function ReadPoint(const ABits: TBytes; out APoint: TBytes): Boolean;
begin
  Result := (Length(ABits) = 2 + 2 * NUMBER_SIZE) and (ABits[0] = 0) and (ABits[1] = 4);
  APoint := if Result then Copy(ABits, 2, 2 * NUMBER_SIZE) else nil;
end;

function PublicDer(const APoint: TBytes): TBytes;
begin
  Result := Der(TAG_SEQUENCE, Der(TAG_SEQUENCE, OID_EC) + Der(TAG_BITS, TBytes.Create(0, 4) + APoint));
end;

function PrivateDer(const APoint, ASecret: TBytes): TBytes;
begin
  var Key := Der(TAG_SEQUENCE, Der(TAG_INTEGER, [1]) + Der(TAG_OCTETS, ASecret) +
    Der(TAG_PUBLIC, Der(TAG_BITS, TBytes.Create(0, 4) + APoint)));
  Result := Der(TAG_SEQUENCE, Der(TAG_INTEGER, [0]) + Der(TAG_SEQUENCE, OID_EC) + Der(TAG_OCTETS, Key));
  Wipe(Key);
end;

function ReadPrivateDer(const ABytes: TBytes; out APoint, ASecret: TBytes): Boolean;
begin
  var Whole, Part, Key, Bits: TBytes;
  APoint := nil;
  ASecret := nil;
  var Reader := TDerReader.Over(ABytes);
  if not Reader.Read(TAG_SEQUENCE, Whole) then
    Exit(False);
  Reader := TDerReader.Over(Whole);
  if not Reader.Read(TAG_INTEGER, Part) or not Reader.Read(TAG_SEQUENCE, Part) then
    Exit(False);
  var Algorithm := TDerReader.Over(Part);
  if not Algorithm.Skip(OID_EC) or not Reader.Read(TAG_OCTETS, Key) then
    Exit(False);

  Reader := TDerReader.Over(Key);
  if not Reader.Read(TAG_SEQUENCE, Whole) then
    Exit(False);
  Reader := TDerReader.Over(Whole);
  if not Reader.Read(TAG_INTEGER, Part) or not Reader.Read(TAG_OCTETS, ASecret) then
    Exit(False);
  { the curve once more, which some programs write }
  if Reader.NextTag = $A0 then
    Reader.Read($A0, Part);
  if not Reader.Read(TAG_PUBLIC, Part) then
    Exit(False);
  Reader := TDerReader.Over(Part);
  Result := Reader.Read(TAG_BITS, Bits) and ReadPoint(Bits, APoint) and (Length(ASecret) = NUMBER_SIZE);
end;

function EncryptedDer(const AKey: TBytes; const APassword: string): TBytes;
begin
  var Salt := TCrypt.RandomBytes(16);
  var Vector := TCrypt.RandomBytes(16);
  var Encrypted: TBytes;
  if not Cipher(APassword, Salt, Vector, AKey, PASSWORD_ROUNDS, True, Encrypted) then
    raise EReportSignature.Create(SRes(@SSignaturePassword));
  var Rounds: TBytes := [PASSWORD_ROUNDS shr 16, PASSWORD_ROUNDS shr 8 and $FF, PASSWORD_ROUNDS and $FF];
  var Hash := Der(TAG_SEQUENCE, OID_HMAC_SHA256 + Der(TAG_NULL, nil));
  var Derivation := Der(TAG_SEQUENCE, OID_PBKDF2 + Der(TAG_SEQUENCE, Der(TAG_OCTETS, Salt) + Der(TAG_INTEGER, Rounds) +
    Hash));
  var Scheme := Der(TAG_SEQUENCE, OID_AES256_CBC + Der(TAG_OCTETS, Vector));
  Result := Der(TAG_SEQUENCE, Der(TAG_SEQUENCE, OID_PBES2 + Der(TAG_SEQUENCE, Derivation + Scheme)) +
    Der(TAG_OCTETS, Encrypted));
end;

{ False: not a file of this kind. A password that does not open it raises }
function ReadEncryptedDer(const ABytes: TBytes; const APassword: string; out AKey: TBytes): Boolean;
begin
  var Whole, Part, Salt, Vector, Encrypted, Number: TBytes;
  AKey := nil;
  var Reader := TDerReader.Over(ABytes);
  if not Reader.Read(TAG_SEQUENCE, Whole) then
    Exit(False);
  Reader := TDerReader.Over(Whole);
  if not Reader.Read(TAG_SEQUENCE, Part) or not Reader.Read(TAG_OCTETS, Encrypted) then
    Exit(False);
  Reader := TDerReader.Over(Part);
  if not Reader.Skip(OID_PBES2) or not Reader.Read(TAG_SEQUENCE, Part) then
    Exit(False);
  Reader := TDerReader.Over(Part);
  var Derivation, Scheme: TBytes;
  if not Reader.Read(TAG_SEQUENCE, Derivation) or not Reader.Read(TAG_SEQUENCE, Scheme) then
    Exit(False);

  Reader := TDerReader.Over(Derivation);
  if not Reader.Skip(OID_PBKDF2) or not Reader.Read(TAG_SEQUENCE, Part) then
    Exit(False);
  Reader := TDerReader.Over(Part);
  if not Reader.Read(TAG_OCTETS, Salt) or not Reader.Read(TAG_INTEGER, Number) or not (Length(Number) in [1..4]) then
    Exit(False);
  if Reader.NextTag = TAG_INTEGER then
    Reader.Read(TAG_INTEGER, Part);
  if not Reader.Read(TAG_SEQUENCE, Part) then
    Exit(False);
  Reader := TDerReader.Over(Part);
  if not Reader.Skip(OID_HMAC_SHA256) then
    Exit(False);

  Reader := TDerReader.Over(Scheme);
  if not Reader.Skip(OID_AES256_CBC) or not Reader.Read(TAG_OCTETS, Vector) or (Length(Vector) <> 16) then
    Exit(False);
  var Rounds: Int64 := 0;
  for var Digit in Number do
    Rounds := Rounds shl 8 or Digit;
  if (Rounds < 1) or (Rounds > MOST_ROUNDS) then
    Exit(False);

  if APassword = '' then
    raise EReportSignature.Create(SRes(@SSignaturePasswordNeeded));
  if not Cipher(APassword, Salt, Vector, Encrypted, Rounds, False, AKey) then
    raise EReportSignature.Create(SRes(@SSignaturePassword));
  Result := True;
end;
{$ENDREGION}

{$REGION 'JWS'}
function ToUrlText(const ABytes: TBytes): string;
begin
  Result := TCrypt.Base64Encode(ABytes).Replace(#13, '').Replace(#10, '').Replace('+', '-').Replace('/', '_')
    .Replace('=', '');
end;

{ strictly: one text for one value, or a changed letter could pass }
function FromUrlText(const AText: string; out ABytes: TBytes): Boolean;
begin
  ABytes := nil;
  if AText = '' then
    Exit(False);
  for var Letter in AText do
    if not CharInSet(Letter, ['A'..'Z', 'a'..'z', '0'..'9', '-', '_']) then
      Exit(False);
  try
    ABytes := TCrypt.Base64Decode(AText.Replace('-', '+').Replace('_', '/') +
      StringOfChar('=', (4 - Length(AText) mod 4) mod 4));
  except
    on Error: Exception do
      Exit(False);
  end;
  Result := ToUrlText(ABytes) = AText;
end;

function JsonText(const AText: string): string;
begin
  Result := '"';
  for var Letter in AText do
    Result := Result + (if CharInSet(Letter, ['"', '\']) then '\' + Letter else if Letter < ' ' then
      Format('\u%.4x', [Ord(Letter)]) else Letter);
  Result := Result + '"';
end;

{ what is signed: the header and the fields, in their order }
function SignedPart(const AKeyId: string; const AFields: TArray<TReportSignedField>): string;
begin
  var Json := '';
  for var I := 0 to High(AFields) do
  begin
    var Taken := AFields[I].Name = '';
    for var J := 0 to I - 1 do
      Taken := Taken or (AFields[J].Name = AFields[I].Name);
    if Taken then
      raise EReportSignature.Create(SRes(@SSignatureFieldName, [AFields[I].Name]));
    Json := Json + (if I = 0 then '' else ',') + JsonText(AFields[I].Name) + ':' + JsonText(AFields[I].Value);
  end;
  Result := ToUrlText(TEncoding.UTF8.GetBytes('{"alg":"ES256","kid":' + JsonText(AKeyId) + '}')) + '.' +
    ToUrlText(TEncoding.UTF8.GetBytes('{' + Json + '}'));
end;

function ParseObject(const ABytes: TBytes): TJsonObject;
begin
  Result := nil;
  try
    var Parsed := TJsonBaseObject.Parse(TEncoding.UTF8.GetString(ABytes));
    if Parsed is TJsonObject then
      Result := TJsonObject(Parsed)
    else
      Parsed.Free;
  except
    { not JSON }
    on Error: Exception do
      Result := nil;
  end;
end;
{$ENDREGION}

{$REGION 'keys'}
class function TReportSignedField.Make(const AName, AValue: string): TReportSignedField;
begin
  Result.Name := AName;
  Result.Value := AValue;
end;

class function TReportPublicKey.FromPem(const AText: string): TReportPublicKey;
begin
  Result.FPoint := nil;
  var Bytes, Whole, Part, Bits: TBytes;
  if ReadPem(AText, LABEL_PUBLIC, Bytes) then
  begin
    var Reader := TDerReader.Over(Bytes);
    if Reader.Read(TAG_SEQUENCE, Whole) then
    begin
      Reader := TDerReader.Over(Whole);
      if Reader.Read(TAG_SEQUENCE, Part) and Reader.Read(TAG_BITS, Bits) then
      begin
        Reader := TDerReader.Over(Part);
        if Reader.Skip(OID_EC) then
          ReadPoint(Bits, Result.FPoint);
      end;
    end;
  end;

  var Key: TReportKeyHandle;
  if not ImportKey(Result.FPoint, nil, Key) then
    raise EReportSignature.Create(SRes(@SSignaturePublicFile));
  FreeKey(Key);
end;

class function TReportPublicKey.FromFile(const AFileName: string): TReportPublicKey;
begin
  Result := FromPem(TFile.ReadAllText(AFileName, TEncoding.UTF8));
end;

function TReportPublicKey.ToPem: string;
begin
  Result := PemOf(LABEL_PUBLIC, PublicDer(FPoint));
end;

function TReportPublicKey.KeyId: string;
begin
  Result := Copy(ToUrlText(TCrypt.Hash(PublicDer(FPoint))), 1, 8);
end;

function TReportPublicKey.Verify(const AData, ASignature: TBytes): Boolean;
begin
  var Key: TReportKeyHandle;
  if (Length(ASignature) <> 2 * NUMBER_SIZE) or not ImportKey(FPoint, nil, Key) then
    Exit(False);
  try
    Result := VerifyHash(Key, TCrypt.Hash(AData), ASignature);
  finally
    FreeKey(Key);
  end;
end;

constructor TReportSigningKey.Create;
begin
  inherited Create;
  FKey := NewKey(FPublicKey.FPoint);
end;

constructor TReportSigningKey.CreateFromPem(const AText, APassword: string);
begin
  inherited Create;
  var Bytes, Point, Secret: TBytes;
  try
    var Known := False;
    var Encrypted: TBytes;
    if ReadPem(AText, LABEL_ENCRYPTED, Encrypted) then
    begin
      Known := ReadEncryptedDer(Encrypted, APassword, Bytes);
      { about one wrong password in 256 leaves what looks like a padding }
      if Known and not ReadPrivateDer(Bytes, Point, Secret) then
        raise EReportSignature.Create(SRes(@SSignaturePassword));
    end
    else
      Known := ReadPem(AText, LABEL_PRIVATE, Bytes) and ReadPrivateDer(Bytes, Point, Secret);
    if not Known then
      raise EReportSignature.Create(SRes(@SSignatureKeyFile));
    Import(Point, Secret);
  finally
    Wipe(Secret);
    Wipe(Bytes);
  end;
end;

constructor TReportSigningKey.CreateFromFile(const AFileName, APassword: string);
begin
  CreateFromPem(TFile.ReadAllText(AFileName, TEncoding.UTF8), APassword);
end;

destructor TReportSigningKey.Destroy;
begin
  FreeKey(FKey);
  inherited;
end;

procedure TReportSigningKey.Import(const APoint, ASecret: TBytes);
begin
  var Key: TReportKeyHandle;
  if not ImportKey(APoint, ASecret, Key) then
    raise EReportSignature.Create(SRes(@SSignatureKeyFile));
  FKey := Key;
  FPublicKey.FPoint := Copy(APoint);
  { a file whose two halves are not of one key would sign what nobody can check }
  var Probe: TBytes := [1];
  if not FPublicKey.Verify(Probe, Sign(Probe)) then
    raise EReportSignature.Create(SRes(@SSignatureKeyFile));
end;

function TReportSigningKey.ExportSecret: TBytes;
begin
  Result := SecretOf(FKey);
end;

function TReportSigningKey.ToPem(const APassword: string): string;
begin
  var Secret := ExportSecret;
  var Key := PrivateDer(FPublicKey.FPoint, Secret);
  try
    Result := if APassword = '' then PemOf(LABEL_PRIVATE, Key) else PemOf(LABEL_ENCRYPTED, EncryptedDer(Key, APassword));
  finally
    Wipe(Key);
    Wipe(Secret);
  end;
end;

function TReportSigningKey.Sign(const AData: TBytes): TBytes;
begin
  Result := SignHash(FKey, TCrypt.Hash(AData));
end;
{$ENDREGION}

{$REGION 'TReportSignature'}
class function TReportSignature.Encode(AKey: TReportSigningKey; const AFields: TArray<TReportSignedField>): string;
begin
  Result := SignedPart(AKey.PublicKey.KeyId, AFields);
  Result := Result + '.' + ToUrlText(AKey.Sign(TEncoding.UTF8.GetBytes(Result)));
end;

class function TReportSignature.Sample(const AFields: TArray<TReportSignedField>): string;
begin
  { an uneven one, for a code that looks like one }
  var Unsigned: TBytes;
  SetLength(Unsigned, 2 * NUMBER_SIZE);
  for var I := 0 to High(Unsigned) do
    Unsigned[I] := (I * 97 + 41) and $FF;
  Result := SignedPart('--------', AFields) + '.' + ToUrlText(Unsigned);
end;

class function TReportSignature.Check(const AText: string; const AKeys: TArray<TReportPublicKey>): TReportSignatureCheck;
begin
  Result := Default(TReportSignatureCheck);
  var Written := AText.Replace(#13, '').Replace(#10, '').Replace(#9, '').Replace(' ', '');
  Written := Written.Substring(Written.LastIndexOf('#') + 1);
  var Parts := Written.Split(['.']);
  var Header, Payload, Signature: TBytes;
  if (Length(Parts) <> 3) or not FromUrlText(Parts[0], Header) or not FromUrlText(Parts[1], Payload) or
    not FromUrlText(Parts[2], Signature) or (Length(Signature) <> 2 * NUMBER_SIZE) then
    Exit;

  var Heading := ParseObject(Header);
  try
    { the way of signing is ours, not what the code says }
    if (Heading = nil) or not Heading.Contains('alg') or (Heading.S['alg'] <> 'ES256') or not Heading.Contains('kid') then
      Exit;
    Result.KeyId := Heading.S['kid'];
  finally
    Heading.Free;
  end;

  Result.State := ssUnknownKey;
  var Signed := TEncoding.UTF8.GetBytes(Parts[0] + '.' + Parts[1]);
  for var Key in AKeys do
    if Key.KeyId = Result.KeyId then
      Result.State := if (Result.State = ssGenuine) or Key.Verify(Signed, Signature) then ssGenuine else ssAltered;
  if Result.State <> ssGenuine then
    Exit;

  var Fields := ParseObject(Payload);
  try
    if Fields = nil then
      Result.State := ssUnreadable
    else
      for var I := 0 to Fields.Count - 1 do
        Result.Fields := Result.Fields + [TReportSignedField.Make(Fields.Names[I], Fields.Items[I].Value)];
  finally
    Fields.Free;
  end;
end;

{$ENDREGION}

var
  ReportingSignatureResStrings: array[0..4] of TResStringItem;

initialization
  ReportingSignatureResStrings[0].Res := @SSignatureKeyFile; ReportingSignatureResStrings[0].Name := 'SSignatureKeyFile';
  ReportingSignatureResStrings[1].Res := @SSignaturePublicFile; ReportingSignatureResStrings[1].Name := 'SSignaturePublicFile';
  ReportingSignatureResStrings[2].Res := @SSignaturePassword; ReportingSignatureResStrings[2].Name := 'SSignaturePassword';
  ReportingSignatureResStrings[3].Res := @SSignaturePasswordNeeded; ReportingSignatureResStrings[3].Name := 'SSignaturePasswordNeeded';
  ReportingSignatureResStrings[4].Res := @SSignatureFieldName; ReportingSignatureResStrings[4].Name := 'SSignatureFieldName';
  RegisterLangStrings('Reporting.Signature', ReportingSignatureResStrings);

finalization
  UnregisterLangStrings(ReportingSignatureResStrings);

end.
