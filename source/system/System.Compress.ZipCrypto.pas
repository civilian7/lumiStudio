unit System.Compress.ZipCrypto;

{ The two encryptions of ZIP files: WinZip's AES (AE-1 and AE-2: AES in counter mode, HMAC-SHA1, keys by PBKDF2) over
  Windows' CNG (OpenSSL's libcrypto on Linux), for reading and writing; and the old ZipCrypto, broken long ago, for reading only. The caller lays out
  salt, verifier and code around the data; System.Zip and System.Compress do not read encrypted files. }

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Compress;
{$ENDREGION}

const
  AesStrength256 = 3;

type
  { a password is needed, or the one given is wrong }
  ECompressPasswordError = class(ECompressError);

  { a key or a hash of CNG, a context of OpenSSL }
  TCryptHandle = {$IFDEF MSWINDOWS}THandle{$ELSE}Pointer{$ENDIF};

  TZipCipher = class abstract
  public
    procedure Decrypt(AData: PByte; ACount: Integer); virtual; abstract;
  end;

  { AES strength as ZIP numbers it: 1 = 128, 2 = 192, 3 = 256 bits }
  TZipAes = class(TZipCipher)
  private
    FKey: TCryptHandle;
    FHmac: TCryptHandle;
    FVerifier: array[0..1] of Byte;
    procedure Apply(AData: PByte; ACount: Integer);
    procedure Authenticate(AData: PByte; ACount: Integer);
  protected
    FCounter: UInt64;
    { the key stream; all of it is used up at the start }
    FPad: TBytes;
    FPadUsed: Integer;
    procedure SetKey(AKey: PByte; ASize: Integer); virtual;
    { fills FPad with the encrypted counters that follow }
    procedure MakePad; virtual;
  public
    constructor Create(const APassword, ASalt: TBytes; AStrength: Integer);
    destructor Destroy; override;
    procedure Encrypt(AData: PByte; ACount: Integer);
    procedure Decrypt(AData: PByte; ACount: Integer); override;
    { the 10 bytes after the data; once, at the end }
    function Code: TBytes;
    { the 2 bytes before the data: a wrong password is found out by them (but for 1 of 65536) }
    function Verifier: UInt16;
    class function SaltSize(AStrength: Integer): Integer; static;
    class function RandomSalt(AStrength: Integer): TBytes; static;
  end;

  TZipCrypto = class(TZipCipher)
  private
    FKeys: array[0..2] of Cardinal;
    procedure Update(AByte: Byte);
  public
    constructor Create(const APassword: TBytes);
    procedure Decrypt(AData: PByte; ACount: Integer); override;
  end;

implementation

{$REGION 'uses'}
uses
{$IFNDEF MSWINDOWS}
  dl,
  System.Internal.OsApi,
{$ENDIF}
  System.Lang;
{$ENDREGION}

const
{$IFDEF MSWINDOWS}
  bcrypt = 'bcrypt.dll';
  { CNG's pseudo handles (Windows 10): no provider to open and close for every file }
  AlgorithmAesEcb = THandle($1B1);
  AlgorithmHmacSha1 = THandle($A1);
{$ENDIF}
  UseSystemRandom = 2;
  PadBlocks = 4096;
  BlockSize = 16;
  Iterations = 1000;

{$IFDEF MSWINDOWS}
function BCryptGenRandom(AAlgorithm: THandle; ABuffer: PByte; ASize, AFlags: Cardinal): Integer; stdcall;
  external bcrypt;
function BCryptDeriveKeyPBKDF2(APrf: THandle; APassword: PByte; APasswordSize: Cardinal; ASalt: PByte;
  ASaltSize: Cardinal; AIterations: UInt64; AKey: PByte; AKeySize, AFlags: Cardinal): Integer; stdcall;
  external bcrypt;
function BCryptGenerateSymmetricKey(AAlgorithm: THandle; out AKey: THandle; AObject: PByte; AObjectSize: Cardinal;
  ASecret: PByte; ASecretSize, AFlags: Cardinal): Integer; stdcall; external bcrypt;
function BCryptDestroyKey(AKey: THandle): Integer; stdcall; external bcrypt;
function BCryptEncrypt(AKey: THandle; AInput: PByte; AInputSize: Cardinal; APadding: Pointer; AVector: PByte;
  AVectorSize: Cardinal; AOutput: PByte; AOutputSize: Cardinal; out AResult: Cardinal; AFlags: Cardinal): Integer;
  stdcall; external bcrypt;
function BCryptCreateHash(AAlgorithm: THandle; out AHash: THandle; AObject: PByte; AObjectSize: Cardinal;
  ASecret: PByte; ASecretSize, AFlags: Cardinal): Integer; stdcall; external bcrypt;
function BCryptHashData(AHash: THandle; AInput: PByte; AInputSize, AFlags: Cardinal): Integer; stdcall;
  external bcrypt;
function BCryptFinishHash(AHash: THandle; AOutput: PByte; AOutputSize, AFlags: Cardinal): Integer; stdcall;
  external bcrypt;
function BCryptDestroyHash(AHash: THandle): Integer; stdcall; external bcrypt;
{$ELSE}
{$I System.Compress.ZipCrypto.Linux.inc}
{$ENDIF}

procedure CheckStatus(AStatus: Integer);
begin
  if AStatus < 0 then
    raise ECompressError.Create(SRes(@SCompressCryptFailed, [Cardinal(AStatus)]));
end;

{ TZipAes }

class function TZipAes.SaltSize(AStrength: Integer): Integer;
begin
  Result := 4 + 4 * AStrength;
end;

class function TZipAes.RandomSalt(AStrength: Integer): TBytes;
begin
  SetLength(Result, SaltSize(AStrength));
  CheckStatus(BCryptGenRandom(0, @Result[0], Length(Result), UseSystemRandom));
end;

constructor TZipAes.Create(const APassword, ASalt: TBytes; AStrength: Integer);
begin
  inherited Create;
  if (AStrength < 1) or (AStrength > 3) then
    raise ECompressError.Create(SRes(@SCompressUnknownCipher));

  var Password := APassword;
  if Password = nil then
    raise ECompressPasswordError.Create(SRes(@SCompressPasswordNeeded));
  var KeySize := 8 + 8 * AStrength;
  var Keys: TBytes;
  SetLength(Keys, KeySize * 2 + 2);
  CheckStatus(BCryptDeriveKeyPBKDF2(AlgorithmHmacSha1, @Password[0], Length(Password), @ASalt[0], Length(ASalt),
    Iterations, @Keys[0], Length(Keys), 0));
  SetKey(@Keys[0], KeySize);
  CheckStatus(BCryptCreateHash(AlgorithmHmacSha1, FHmac, nil, 0, @Keys[KeySize], KeySize, 0));
  FVerifier[0] := Keys[KeySize * 2];
  FVerifier[1] := Keys[KeySize * 2 + 1];
  FillChar(Keys[0], Length(Keys), 0);

  SetLength(FPad, PadBlocks * BlockSize);
  FPadUsed := Length(FPad);
end;

procedure TZipAes.SetKey(AKey: PByte; ASize: Integer);
begin
  CheckStatus(BCryptGenerateSymmetricKey(AlgorithmAesEcb, FKey, nil, 0, AKey, ASize, 0));
end;

destructor TZipAes.Destroy;
begin
  if FKey <> {$IFDEF MSWINDOWS}0{$ELSE}nil{$ENDIF} then
    BCryptDestroyKey(FKey);
  if FHmac <> {$IFDEF MSWINDOWS}0{$ELSE}nil{$ENDIF} then
    BCryptDestroyHash(FHmac);
  inherited;
end;

{ WinZip's counter: little-endian from 1, unlike the usual big-endian one, so the blocks are made here and encrypted
  as they are }
procedure TZipAes.MakePad;
begin
  var Block := PUInt64(@FPad[0]);
  for var I := 1 to PadBlocks do
  begin
    Inc(FCounter);
    Block^ := FCounter;
    Inc(Block);
    Block^ := 0;
    Inc(Block);
  end;
  var Written: Cardinal := 0;
  CheckStatus(BCryptEncrypt(FKey, @FPad[0], Length(FPad), nil, nil, 0, @FPad[0], Length(FPad), Written, 0));
  FPadUsed := 0;
end;

procedure TZipAes.Apply(AData: PByte; ACount: Integer);
begin
  while ACount > 0 do
  begin
    if FPadUsed = Length(FPad) then
      MakePad;
    var Count := Length(FPad) - FPadUsed;
    if Count > ACount then
      Count := ACount;
    var Pad: PByte := @FPad[FPadUsed];
    Inc(FPadUsed, Count);
    Dec(ACount, Count);
    while Count >= 8 do
    begin
      PUInt64(AData)^ := PUInt64(AData)^ xor PUInt64(Pad)^;
      Inc(AData, 8);
      Inc(Pad, 8);
      Dec(Count, 8);
    end;
    while Count > 0 do
    begin
      AData^ := AData^ xor Pad^;
      Inc(AData);
      Inc(Pad);
      Dec(Count);
    end;
  end;
end;

procedure TZipAes.Authenticate(AData: PByte; ACount: Integer);
begin
  if ACount > 0 then
    CheckStatus(BCryptHashData(FHmac, AData, ACount, 0));
end;

procedure TZipAes.Encrypt(AData: PByte; ACount: Integer);
begin
  Apply(AData, ACount);
  Authenticate(AData, ACount);
end;

procedure TZipAes.Decrypt(AData: PByte; ACount: Integer);
begin
  Authenticate(AData, ACount);
  Apply(AData, ACount);
end;

function TZipAes.Code: TBytes;
begin
  SetLength(Result, 20);
  CheckStatus(BCryptFinishHash(FHmac, @Result[0], 20, 0));
  SetLength(Result, 10);
end;

function TZipAes.Verifier: UInt16;
begin
  Result := FVerifier[0] or (FVerifier[1] shl 8);
end;

{ TZipCrypto }

var
  CrcTable: array[Byte] of Cardinal;

procedure MakeCrcTable;
begin
  for var I := 0 to 255 do
  begin
    var Value: Cardinal := I;
    for var J := 1 to 8 do
      Value := if Odd(Value) then (Value shr 1) xor $EDB88320 else Value shr 1;
    CrcTable[I] := Value;
  end;
end;

constructor TZipCrypto.Create(const APassword: TBytes);
begin
  inherited Create;
  FKeys[0] := 305419896;
  FKeys[1] := 591751049;
  FKeys[2] := 878082192;
  for var Value in APassword do
    Update(Value);
end;

{$PUSH}{$Q-}{$R-}
procedure TZipCrypto.Update(AByte: Byte);
begin
  FKeys[0] := CrcTable[Byte(FKeys[0] xor AByte)] xor (FKeys[0] shr 8);
  FKeys[1] := Cardinal(UInt64(FKeys[1] + (FKeys[0] and $FF)) * 134775813 + 1);
  FKeys[2] := CrcTable[Byte(FKeys[2] xor (FKeys[1] shr 24))] xor (FKeys[2] shr 8);
end;

procedure TZipCrypto.Decrypt(AData: PByte; ACount: Integer);
begin
  for var I := 1 to ACount do
  begin
    var Mix: Cardinal := (FKeys[2] or 2) and $FFFF;
    AData^ := AData^ xor Byte((Mix * (Mix xor 1)) shr 8);
    Update(AData^);
    Inc(AData);
  end;
end;
{$POP}

initialization
  MakeCrcTable;
{$IFNDEF MSWINDOWS}
  InitCriticalSection(CryptoLock);

finalization
  DoneCriticalSection(CryptoLock);
{$ENDIF}

end.
