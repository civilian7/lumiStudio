unit System.ImageFiles;

{ What kind of picture bytes are, by the bytes themselves and not by a file's name: a photo that was renamed, a BLOB of a
  database, something a browser sent. Only the head is read and nothing is decoded, so a known kind says neither that the
  picture is whole nor that this PC can draw it.

    if ImageFileKindOf(Bytes) in [ikJpeg, ikPng] then
      FileName := FileName + ImageFileExtension(ImageFileKindOf(Bytes));

  Most camera raw files have the head of a TIFF, and are told as one. }

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes;
{$ENDREGION}

type
  { ikHeif: HEIC, the photos of an iPhone, and other HEIF }
  TImageFileKind = (ikUnknown, ikJpeg, ikPng, ikGif, ikBmp, ikWebP, ikTiff, ikHeif, ikAvif, ikIcon, ikPsd, ikJpegXL);
  TImageFileKinds = set of TImageFileKind;

{ the kind of the picture that begins at AOffset (from 0); ikUnknown for an offset outside the bytes }
function ImageFileKindOf(const AData: TBytes; AOffset: Integer = 0): TImageFileKind; overload;
{ of the picture at the stream's position, which is the same afterwards: a stream that can go back }
function ImageFileKindOf(AStream: TStream): TImageFileKind; overload;
{ of a file; one that cannot be opened is an exception (EFOpenError) }
function ImageFileKindOf(const AFileName: string): TImageFileKind; overload;

{ '.jpg'; '' for ikUnknown }
function ImageFileExtension(AKind: TImageFileKind): string;
{ 'image/jpeg', what HTTP and mail call it; '' for ikUnknown }
function ImageFileMediaType(AKind: TImageFileKind): string;

implementation

const
  { enough for every head, and for 60 brands of a HEIF file }
  HeadSize = 256;

  Extensions: array[TImageFileKind] of string = ('', '.jpg', '.png', '.gif', '.bmp', '.webp', '.tif', '.heic', '.avif', '.ico',
    '.psd', '.jxl');
  MediaTypes: array[TImageFileKind] of string = ('', 'image/jpeg', 'image/png', 'image/gif', 'image/bmp', 'image/webp',
    'image/tiff', 'image/heic', 'image/avif', 'image/x-icon', 'image/vnd.adobe.photoshop', 'image/jxl');

function ImageFileKindOf(const AData: TBytes; AOffset: Integer): TImageFileKind;
var
  { what there is of the picture's head }
  Count: Integer;

  function Has(APlace: Integer; const ABytes: array of Byte): Boolean;
  begin
    if APlace + Length(ABytes) > Count then
      Exit(False);
    for var I := 0 to High(ABytes) do
      if AData[AOffset + APlace + I] <> ABytes[I] then
        Exit(False);
    Result := True;
  end;

  function HasText(APlace: Integer; const AText: string): Boolean;
  begin
    if APlace + Length(AText) > Count then
      Exit(False);
    for var I := 1 to Length(AText) do
      if AData[AOffset + APlace + I - 1] <> Ord(AText[I]) then
        Exit(False);
    Result := True;
  end;

  { 'BM' begins a text too ("BMW"): the size of the header that follows is one of those there are }
  function IsBitmap: Boolean;
  begin
    Result := HasText(0, 'BM') and Has(15, [0, 0, 0]) and (AData[AOffset + 14] in [12, 16, 40, 52, 56, 64, 108, 124]);
  end;

  { 0 0 1 0 begins other data too: up to 255 pictures, and the first of them is after the list of all }
  function IsIcon: Boolean;
  begin
    if not Has(0, [0, 0, 1, 0]) or not Has(5, [0]) or (Count < 22) then
      Exit(False);
    var PictureCount: Cardinal := AData[AOffset + 4];
    var FirstAt := Cardinal(AData[AOffset + 18]) or (Cardinal(AData[AOffset + 19]) shl 8) or
      (Cardinal(AData[AOffset + 20]) shl 16) or (Cardinal(AData[AOffset + 21]) shl 24);
    Result := (PictureCount > 0) and (FirstAt >= 6 + 16 * PictureCount);
  end;

  { a JPEG XL without a container has two bytes of its own only. FF 0A 00 and a name is a form in a Delphi resource }
  function IsJpegXL: Boolean;
  begin
    if Has(0, [0, 0, 0, 12, $4A, $58, $4C, $20, $0D, $0A, $87, $0A]) then
      Exit(True);
    if not Has(0, [$FF, $0A]) or (Count < 4) then
      Exit(False);
    Result := (AData[AOffset + 2] <> 0) or not (AData[AOffset + 3] in [Ord('A')..Ord('Z'), Ord('_'), Ord('a')..Ord('z')]);
  end;

  function KindOfBrand(APlace: Integer): TImageFileKind;
  const
    HeifBrands: array[0..7] of string = ('heic', 'heix', 'heim', 'heis', 'hevc', 'hevx', 'hevm', 'hevs');
  begin
    if HasText(APlace, 'avif') or HasText(APlace, 'avis') then
      Exit(ikAvif);
    for var Brand in HeifBrands do
      if HasText(APlace, Brand) then
        Exit(ikHeif);
    Result := ikUnknown;
  end;

  { an ISO media file: its brands tell a picture from a video. The first is the file's own; when that names no codec
    ('mif1' is any HEIF), the first of the others that does }
  function KindOfMedia: TImageFileKind;
  begin
    if not Has(0, [0, 0]) then
      Exit(ikUnknown);
    Result := KindOfBrand(8);
    if Result <> ikUnknown then
      Exit;

    var IsPicture := HasText(8, 'mif1') or HasText(8, 'msf1');
    var BoxSize := AData[AOffset + 2] * 256 + AData[AOffset + 3];
    { after the first brand and its version }
    var Place := 16;
    while (Place + 4 <= BoxSize) and (Place + 4 <= Count) do
    begin
      Result := KindOfBrand(Place);
      if Result <> ikUnknown then
        Exit;
      IsPicture := IsPicture or HasText(Place, 'mif1') or HasText(Place, 'msf1');
      Inc(Place, 4);
    end;
    Result := if IsPicture then ikHeif else ikUnknown;
  end;

begin
  Result := ikUnknown;
  if (AOffset < 0) or (AOffset >= Length(AData)) then
    Exit;

  Count := Length(AData) - AOffset;
  if Count > HeadSize then
    Count := HeadSize;

  if Has(0, [$FF, $D8, $FF]) then
    Result := ikJpeg
  else if Has(0, [$89, $50, $4E, $47, $0D, $0A, $1A, $0A]) then
    Result := ikPng
  else if HasText(0, 'GIF87a') or HasText(0, 'GIF89a') then
    Result := ikGif
  { RIFF is a sound's or a video's too }
  else if HasText(0, 'RIFF') and HasText(8, 'WEBP') then
    Result := ikWebP
  { either byte order; 43: of more than 4 GB }
  else if Has(0, [$49, $49, 42, 0]) or Has(0, [$4D, $4D, 0, 42]) or Has(0, [$49, $49, 43, 0, 8, 0]) or Has(0, [$4D, $4D, 0, 43, 0, 8]) then
    Result := ikTiff
  else if HasText(4, 'ftyp') then
    Result := KindOfMedia
  { version 1, or 2 for the large ones }
  else if HasText(0, '8BPS') and (Has(4, [0, 1]) or Has(4, [0, 2])) then
    Result := ikPsd
  else if IsBitmap then
    Result := ikBmp
  else if IsIcon then
    Result := ikIcon
  else if IsJpegXL then
    Result := ikJpegXL;
end;

function ImageFileKindOf(AStream: TStream): TImageFileKind;
var
  Head: TBytes;
begin
  var Start := AStream.Position;
  SetLength(Head, HeadSize);
  var Count := 0;
  try
    { a stream may give less than it has at once }
    while Count < HeadSize do
    begin
      var Got := AStream.Read(Head[Count], HeadSize - Count);
      if Got <= 0 then
        Break;
      Inc(Count, Got);
    end;
  finally
    AStream.Position := Start;
  end;
  SetLength(Head, Count);
  Result := ImageFileKindOf(Head);
end;

function ImageFileKindOf(const AFileName: string): TImageFileKind;
begin
  var Stream := TFileStream.Create(AFileName, fmOpenRead or fmShareDenyNone);
  try
    Result := ImageFileKindOf(Stream);
  finally
    Stream.Free;
  end;
end;

function ImageFileExtension(AKind: TImageFileKind): string;
begin
  Result := Extensions[AKind];
end;

function ImageFileMediaType(AKind: TImageFileKind): string;
begin
  Result := MediaTypes[AKind];
end;

end.
