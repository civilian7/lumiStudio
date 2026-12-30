unit Setup.Payload;

{ What Setup installs, behind its own program: the file's sections end, there the payload begins, and a signature made
  later comes after it (signtool appends its certificates and changes the program's headers only).

    header       TPayloadHeader: sizes and the SHA-256 of the manifest
    manifest     JSON, LZMA2: the program's data (Setup.Manifest) and the table of the chunks and files
    chunks       each a solid LZMA2 stream of its own: files one after the other

  Every file has its SHA-256 in the manifest, the manifest its own in the header: nothing is used that does not match.
  The uninstaller is Setup's own program with another, small payload (Kind uninstall): it is not packed again, only what
  differs is in the manifest. }

interface

{$REGION 'uses'}
uses
  Winapi.Windows, System.SysUtils, System.Json, Setup.Common;
{$ENDREGION}

const
  PayloadMagic: array[0..15] of AnsiChar = 'LumiSetupPack'#26#13#10;
  PayloadVersion = 1;
  KindSetup = 1;
  KindUninstall = 2;

type
  TPayloadHeader = packed record
    Magic: array[0..15] of AnsiChar;
    Version, Kind: Cardinal;
    { the whole payload with this header: a file cut off while it was loaded is told by it }
    Size: Int64;
    ManifestPacked, ManifestSize: Cardinal;
    ManifestProperty: Cardinal;
    ManifestHash: THashBytes;
    Crc: Integer;
  end;

  TPayloadChunk = record
    { in the file, from the payload's start }
    Offset: Int64;
    PackedSize, Size: Integer;
    Dictionary: Byte;
  end;

  { a setup program's payload, open for reading; Chunk may be called by several threads }
  TPayload = class
  strict private
    FHandle: THandle;
    FStart, FFileSize: Int64;
    FManifest: TJsonObject;
    FKind: Cardinal;
    FChunks: TArray<TPayloadChunk>;
    procedure ReadAt(AOffset: Int64; var ABuffer; ASize: Cardinal);
    procedure Load(const AFileName: string);
  public
    { raises ESetupError: TextNoPayload, TextDamaged (Setup.Texts) }
    constructor Create(const AFileName: string);
    destructor Destroy; override;
    { there is a payload in AFileName }
    class function Has(const AFileName: string): Boolean; static;
    { chunk AIndex unpacked }
    function Chunk(AIndex: Integer): TBytes;
    { the program in front of the payload (what the uninstaller is made of) }
    function ProgramBytes: TBytes;
    property Manifest: TJsonObject read FManifest;
    property Kind: Cardinal read FKind;
    property Chunks: TArray<TPayloadChunk> read FChunks;
  end;

{ a program as it was before it was packed (TransformCallInstructions) }
procedure UnfilterProgram(var ABytes: TBytes);
{ where a program's sections end: where a payload begins. 0: not a program for 64-bit Windows }
function EndOfImage(const AHead: TBytes): Int64;
{ the places in a program's headers a signature changes: the checksum, and the entry that says where the signature is }
procedure SignaturePlaces(const AHead: TBytes; out AChecksum, ADirectory: Integer);

implementation

{$REGION 'uses'}
uses
  System.Math, System.Classes, Setup.Lzma, Setup.Texts;
{$ENDREGION}

const
  HeadSize = 4096;

function EndOfImage(const AHead: TBytes): Int64;
begin
  Result := 0;
  if (Length(AHead) < 512) or (PWord(@AHead[0])^ <> $5A4D) then
    Exit;
  var Pe := PInteger(@AHead[$3C])^;
  if (Pe < $40) or (Pe + 24 > Length(AHead)) or (PCardinal(@AHead[Pe])^ <> $4550) or (PWord(@AHead[Pe + 4])^ <> $8664) then
    Exit;
  var Sections := PWord(@AHead[Pe + 6])^;
  var Section := Pe + 24 + PWord(@AHead[Pe + 20])^;
  for var I := 0 to Sections - 1 do
  begin
    if Section + 40 > Length(AHead) then
      Exit(0);
    var RawSize := Int64(PCardinal(@AHead[Section + 16])^);
    var RawOffset := Int64(PCardinal(@AHead[Section + 20])^);
    if (RawSize > 0) and (RawOffset + RawSize > Result) then
      Result := RawOffset + RawSize;
    Inc(Section, 40);
  end;
end;

procedure UnfilterProgram(var ABytes: TBytes);
begin
  if Length(ABytes) > 0 then
    TransformCallInstructions(ABytes[0], Length(ABytes), False);
end;

procedure SignaturePlaces(const AHead: TBytes; out AChecksum, ADirectory: Integer);
begin
  var Optional := PInteger(@AHead[$3C])^ + 24;
  AChecksum := Optional + 64;
  { the directories of a PE32+ begin at 112; the fifth is the certificates' }
  ADirectory := Optional + 112 + 4 * 8;
end;

{ TPayload }

constructor TPayload.Create(const AFileName: string);
begin
  FHandle := INVALID_HANDLE_VALUE;
  Load(AFileName);
end;

destructor TPayload.Destroy;
begin
  FManifest.Free;
  if FHandle <> INVALID_HANDLE_VALUE then
    CloseHandle(FHandle);
  inherited;
end;

procedure TPayload.ReadAt(AOffset: Int64; var ABuffer; ASize: Cardinal);
begin
  { a place of its own for each read: threads share the handle }
  var Place := Default(TOverlapped);
  Place.Offset := DWORD(AOffset);
  Place.OffsetHigh := DWORD(AOffset shr 32);
  var Got: DWORD := 0;
  if not ReadFile(FHandle, ABuffer, ASize, Got, @Place) or (Got <> ASize) then
    raise ESetupError.Create(SetupText(txDamaged));
end;

procedure TPayload.Load(const AFileName: string);
begin
  FHandle := CreateFile(PChar(LongPath(AFileName)), GENERIC_READ, FILE_SHARE_READ or FILE_SHARE_DELETE, nil, OPEN_EXISTING,
    FILE_ATTRIBUTE_NORMAL, 0);
  if FHandle = INVALID_HANDLE_VALUE then
    raise ESetupError.CreateFmt('%s: %s', [AFileName, SysErrorMessage(GetLastError)]);
  if not GetFileSizeEx(FHandle, FFileSize) then
    RaiseLastOSError;
  var Head: TBytes;
  SetLength(Head, Min(FFileSize, HeadSize));
  if Length(Head) > 0 then
    ReadAt(0, Head[0], Length(Head));
  FStart := EndOfImage(Head);
  if (FStart = 0) or (FStart + SizeOf(TPayloadHeader) > FFileSize) then
    raise ESetupError.Create(SetupText(txNoPayload));
  var Header: TPayloadHeader;
  ReadAt(FStart, Header, SizeOf(Header));
  if not CompareMem(@Header.Magic, @PayloadMagic, SizeOf(PayloadMagic)) then
    raise ESetupError.Create(SetupText(txNoPayload));
  if (Header.Crc <> Crc32Of(Header, SizeOf(Header) - SizeOf(Header.Crc))) or (Header.Version <> PayloadVersion) or
    (Header.Size > FFileSize - FStart) or (Int64(Header.ManifestPacked) + SizeOf(Header) > Header.Size) or
    (Header.ManifestSize = 0) or (Header.ManifestSize > $10000000) then
    raise ESetupError.Create(SetupText(txDamaged));
  FKind := Header.Kind;
  var PackedBytes, Text: TBytes;
  SetLength(PackedBytes, Header.ManifestPacked);
  SetLength(Text, Header.ManifestSize);
  ReadAt(FStart + SizeOf(Header), PackedBytes[0], Length(PackedBytes));
  if not LzmaDecode(PackedBytes[0], Length(PackedBytes), Byte(Header.ManifestProperty), Text[0], Length(Text)) or
    not SameHash(Sha256(Text[0], Length(Text)), Header.ManifestHash) then
    raise ESetupError.Create(SetupText(txDamaged));
  FManifest := TJsonObject.Parse(Text, TEncoding.UTF8) as TJsonObject;
  { the chunks lie one after the other behind the manifest }
  var Offset := FStart + SizeOf(Header) + Header.ManifestPacked;
  var List := FManifest.A['chunks'];
  SetLength(FChunks, List.Count);
  for var I := 0 to List.Count - 1 do
  begin
    var Item := List.A[I];
    FChunks[I].Offset := Offset;
    FChunks[I].PackedSize := Item.I[0];
    FChunks[I].Size := Item.I[1];
    FChunks[I].Dictionary := Byte(Item.I[2]);
    if (FChunks[I].PackedSize <= 0) or (FChunks[I].Size <= 0) then
      raise ESetupError.Create(SetupText(txDamaged));
    Inc(Offset, FChunks[I].PackedSize);
  end;
  if Offset - FStart <> Header.Size then
    raise ESetupError.Create(SetupText(txDamaged));
end;

class function TPayload.Has(const AFileName: string): Boolean;
begin
  try
    var Payload := autofree TPayload.Create(AFileName);
    Result := True;
  except
    Result := False;
  end;
end;

function TPayload.Chunk(AIndex: Integer): TBytes;
begin
  if (AIndex < 0) or (AIndex > High(FChunks)) then
    raise ESetupError.Create(SetupText(txDamaged));
  var PackedBytes: TBytes;
  SetLength(PackedBytes, FChunks[AIndex].PackedSize);
  ReadAt(FChunks[AIndex].Offset, PackedBytes[0], Length(PackedBytes));
  SetLength(Result, FChunks[AIndex].Size);
  if not LzmaDecode(PackedBytes[0], Length(PackedBytes), FChunks[AIndex].Dictionary, Result[0], Length(Result)) then
    raise ESetupError.Create(SetupText(txDamaged));
end;

function TPayload.ProgramBytes: TBytes;
begin
  SetLength(Result, FStart);
  ReadAt(0, Result[0], FStart);
end;

end.
