unit Reporting.PdfCrypt;

{ The protection of a PDF: AES-256 as ISO 32000-2 has it (security handler revision 6). Readers since Acrobat X open it.
  The cipher is Windows' own. }

interface

{$REGION 'uses'}
uses
  System.SysUtils;
{$ENDREGION}

type
  { What a PDF asks for and allows. A reader keeps to what is allowed by itself; the open password is what really closes
    the file }
  TReportPdfProtection = record
    { asked for when the file is opened; empty: anyone opens it }
    OpenPassword: string;
    { opens it with everything allowed; empty while something is not allowed: one nobody knows }
    OwnerPassword: string;
    AllowPrint: Boolean;
    AllowCopy: Boolean;
    AllowModify: Boolean;
    { no protection: no passwords, everything allowed }
    class function None: TReportPdfProtection; static;
    class function WithPassword(const AOpenPassword: string): TReportPdfProtection; static;
    function IsNeeded: Boolean;
  end;

  TPdfCipher = class
  private
    {$IFDEF MSWINDOWS}
    FAlgorithm: THandle;
    {$ENDIF}
    FKey: TBytes;
    FEncryptEntry: string;
    FFileId: string;
    function Cbc(const AKey, AVector, AData: TBytes; APadded: Boolean): TBytes;
    function HashOf(const APassword, ASalt, AUserKey: TBytes): TBytes;
  public
    constructor Create(const AProtection: TReportPdfProtection);
    destructor Destroy; override;
    { a string's or a stream's bytes as they go into the file: a random vector, then the cipher }
    function Encrypt(const AData: TBytes): TBytes;
    { the Encrypt dictionary; its own strings stay as they are }
    property EncryptEntry: string read FEncryptEntry;
    { the trailer's /ID }
    property FileId: string read FFileId;
  end;

function HexOf(const ABytes: TBytes): string;

implementation

{$REGION 'uses'}
uses
  System.Math,
  {$IFDEF LINUX}
  Reporting.OpenSsl,
  {$ENDIF}
  System.Crypt;
{$ENDREGION}

{$IFDEF MSWINDOWS}
const
  bcrypt = 'bcrypt.dll';
  BCRYPT_BLOCK_PADDING = 1;

function BCryptOpenAlgorithmProvider(out AAlgorithm: THandle; AId, AImplementation: PWideChar; AFlags: Cardinal): Integer;
  stdcall; external bcrypt;
function BCryptCloseAlgorithmProvider(AAlgorithm: THandle; AFlags: Cardinal): Integer; stdcall; external bcrypt;
function BCryptSetProperty(AObject: THandle; AProperty: PWideChar; AInput: Pointer; ASize, AFlags: Cardinal): Integer;
  stdcall; external bcrypt;
function BCryptGenerateSymmetricKey(AAlgorithm: THandle; out AKey: THandle; AKeyObject: Pointer; AObjectSize: Cardinal;
  ASecret: Pointer; ASecretSize, AFlags: Cardinal): Integer; stdcall; external bcrypt;
function BCryptDestroyKey(AKey: THandle): Integer; stdcall; external bcrypt;
function BCryptEncrypt(AKey: THandle; AInput: Pointer; AInputSize: Cardinal; APadding: Pointer; AVector: Pointer;
  AVectorSize: Cardinal; AOutput: Pointer; AOutputSize: Cardinal; out AWritten: Cardinal; AFlags: Cardinal): Integer;
  stdcall; external bcrypt;

procedure Require(AStatus: Integer);
begin
  if AStatus < 0 then
    raise EOSError.CreateFmt('bcrypt: 0x%.8x', [Cardinal(AStatus)]);
end;
{$ENDIF}

function HexOf(const ABytes: TBytes): string;
begin
  Result := '';
  SetLength(Result, Length(ABytes) * 2);
  const Digits = '0123456789ABCDEF';
  for var I := 0 to High(ABytes) do
  begin
    Result[I * 2 + 1] := Digits[ABytes[I] shr 4 + 1];
    Result[I * 2 + 2] := Digits[ABytes[I] and 15 + 1];
  end;
end;

{$REGION 'TReportPdfProtection'}
class function TReportPdfProtection.None: TReportPdfProtection;
begin
  Result.OpenPassword := '';
  Result.OwnerPassword := '';
  Result.AllowPrint := True;
  Result.AllowCopy := True;
  Result.AllowModify := True;
end;

class function TReportPdfProtection.WithPassword(const AOpenPassword: string): TReportPdfProtection;
begin
  Result := None;
  Result.OpenPassword := AOpenPassword;
end;

function TReportPdfProtection.IsNeeded: Boolean;
begin
  Result := (OpenPassword <> '') or (OwnerPassword <> '') or not (AllowPrint and AllowCopy and AllowModify);
end;
{$ENDREGION}

{$REGION 'TPdfCipher'}
constructor TPdfCipher.Create(const AProtection: TReportPdfProtection);

  { UTF-8, 127 bytes at most }
  function BytesOf(const APassword: string): TBytes;
  begin
    Result := TEncoding.UTF8.GetBytes(APassword);
    if Length(Result) > 127 then
      SetLength(Result, 127);
  end;

begin
  inherited Create;
  {$IFDEF MSWINDOWS}
  Require(BCryptOpenAlgorithmProvider(FAlgorithm, 'AES', nil, 0));
  const Mode: UnicodeString = 'ChainingModeCBC';
  Require(BCryptSetProperty(FAlgorithm, 'ChainingMode', PWideChar(Mode), (Length(Mode) + 1) * 2, 0));
  {$ENDIF}

  FKey := TCrypt.RandomBytes(32);
  var Nothing: TBytes := nil;
  var ZeroVector: TBytes;
  SetLength(ZeroVector, 16);

  var OpenPassword := BytesOf(AProtection.OpenPassword);
  var UserCheck := TCrypt.RandomBytes(8);
  var UserSalt := TCrypt.RandomBytes(8);
  var UserEntry := HashOf(OpenPassword, UserCheck, Nothing) + UserCheck + UserSalt;
  var UserKey := Cbc(HashOf(OpenPassword, UserSalt, Nothing), ZeroVector, FKey, False);

  var OwnerPassword := BytesOf(AProtection.OwnerPassword);
  if OwnerPassword = nil then
    { without limits the open password is all there is; with them no known password may lift them }
    OwnerPassword := if AProtection.AllowPrint and AProtection.AllowCopy and AProtection.AllowModify then OpenPassword
      else TCrypt.RandomBytes(32);
  var OwnerCheck := TCrypt.RandomBytes(8);
  var OwnerSalt := TCrypt.RandomBytes(8);
  var OwnerEntry := HashOf(OwnerPassword, OwnerCheck, UserEntry) + OwnerCheck + OwnerSalt;
  var OwnerKey := Cbc(HashOf(OwnerPassword, OwnerSalt, UserEntry), ZeroVector, FKey, False);

  { reading aloud (bit 10) is always allowed; the bits without a meaning are 1 }
  var Allowed: Cardinal := $FFFFF2C0;
  if AProtection.AllowPrint then
    Allowed := Allowed or $804;
  if AProtection.AllowCopy then
    Allowed := Allowed or $10;
  if AProtection.AllowModify then
    Allowed := Allowed or $528;
  var Permissions: TBytes := [Byte(Allowed), Byte(Allowed shr 8), Byte(Allowed shr 16), Byte(Allowed shr 24), $FF, $FF,
    $FF, $FF, Ord('T'), Ord('a'), Ord('d'), Ord('b')];
  { one block: with a vector of zeros the same as without chaining }
  Permissions := Cbc(FKey, ZeroVector, Permissions + TCrypt.RandomBytes(4), False);

  FEncryptEntry := Format('<</Filter/Standard/V 5/R 6/Length 256/CF<</StdCF<</CFM/AESV3/AuthEvent/DocOpen/Length 32>>>>' +
    '/StmF/StdCF/StrF/StdCF/O<%s>/U<%s>/OE<%s>/UE<%s>/P %d/Perms<%s>>>', [HexOf(OwnerEntry), HexOf(UserEntry),
    HexOf(OwnerKey), HexOf(UserKey), Integer(Allowed), HexOf(Permissions)]);
  FFileId := HexOf(TCrypt.RandomBytes(16));
end;

destructor TPdfCipher.Destroy;
begin
  {$IFDEF MSWINDOWS}
  if FAlgorithm <> 0 then
    BCryptCloseAlgorithmProvider(FAlgorithm, 0);
  {$ENDIF}
  inherited;
end;

function TPdfCipher.Cbc(const AKey, AVector, AData: TBytes; APadded: Boolean): TBytes;
begin
  {$IFDEF LINUX}
  AesCbc(AKey, AVector, AData, True, APadded, Result);
  {$ELSE}
  var KeyHandle: THandle;
  Require(BCryptGenerateSymmetricKey(FAlgorithm, KeyHandle, nil, 0, @AKey[0], Length(AKey), 0));
  try
    { it is written over }
    var Vector := Copy(AVector);
    var Flags: Cardinal := if APadded then BCRYPT_BLOCK_PADDING else 0;
    Result := nil;
    SetLength(Result, Length(AData) + (if APadded then 16 - Length(AData) mod 16 else 0));
    var Written: Cardinal;
    { nothing to encrypt is still padded, and no address is refused: a report without a title }
    var Input: Pointer := if AData = nil then @Vector[0] else Pointer(AData);
    Require(BCryptEncrypt(KeyHandle, Input, Length(AData), nil, @Vector[0], 16, Pointer(Result), Length(Result),
      Written, Flags));
    SetLength(Result, Written);
  finally
    BCryptDestroyKey(KeyHandle);
  end;
  {$ENDIF}
end;

{ ISO 32000-2, algorithm 2.B }
function TPdfCipher.HashOf(const APassword, ASalt, AUserKey: TBytes): TBytes;
begin
  Result := TCrypt.Hash(APassword + ASalt + AUserKey, haSHA256);
  var Round := 0;
  repeat
    Inc(Round);
    var Once := APassword + Copy(Result) + AUserKey;
    var Repeated: TBytes;
    SetLength(Repeated, Length(Once) * 64);
    for var I := 0 to 63 do
      Move(Once[0], Repeated[I * Length(Once)], Length(Once));
    var Mixed := Cbc(Copy(Result, 0, 16), Copy(Result, 16, 16), Repeated, False);
    var Sum := 0;
    for var I := 0 to 15 do
      Inc(Sum, Mixed[I]);
    var Algorithm := if Sum mod 3 = 0 then haSHA256 else if Sum mod 3 = 1 then haSHA384 else haSHA512;
    Result := TCrypt.Hash(Mixed, Algorithm);
    if (Round >= 64) and (Mixed[High(Mixed)] <= Round - 32) then
      Break;
  until False;
  SetLength(Result, 32);
end;

function TPdfCipher.Encrypt(const AData: TBytes): TBytes;
begin
  var Vector := TCrypt.RandomBytes(16);
  Result := Vector + Cbc(FKey, Vector, AData, True);
end;
{$ENDREGION}

end.
