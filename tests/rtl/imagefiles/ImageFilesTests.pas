unit ImageFilesTests;

{ System.ImageFiles: every kind by its first bytes, what only looks like one, heads cut short, an offset, a stream that
  keeps its position, a file whatever its name. }

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.IOUtils,
  System.StrUtils,
  System.ImageFiles,
  fpcunit,
  testregistry;
{$ENDREGION}

type
  TImageFilesTests = class(TTestCase)
  published
    procedure EveryKind;
    procedure HeifAndAvif;
    procedure NotAPicture;
    procedure CutShort;
    procedure AtAnOffset;
    procedure StreamAndFile;
    procedure Names;
  end;

implementation

{ '#' and two hexadecimal digits are a byte, the rest its letters }
function Bytes(const AText: string): TBytes;
begin
  Result := nil;
  var I := 1;
  while I <= Length(AText) do
    if AText[I] = '#' then
    begin
      Result := Result + [Byte(StrToInt('$' + Copy(AText, I + 1, 2)))];
      Inc(I, 3);
    end
    else
    begin
      Result := Result + [Byte(Ord(AText[I]))];
      Inc(I);
    end;
end;

const
  PngHead = '#89PNG#0D#0A#1A#0A';
  BmpHead = 'BM#36#00#00#00#00#00#00#00#36#00#00#00#28#00#00#00';
  IconHead = '#00#00#01#00#01#00#10#10#00#00#01#00#20#00#28#01#00#00#16#00#00#00';

type
  { gives a few bytes at a time, as one from a network does }
  TSlowStream = class(TBytesStream)
  public
    function Read(var Buffer; Count: LongInt): LongInt; override;
  end;

function TSlowStream.Read(var Buffer; Count: LongInt): LongInt;
begin
  Result := inherited Read(Buffer, if Count > 3 then 3 else Count);
end;

procedure Expect(AKind: TImageFileKind; const AText: string);
begin
  TAssert.AssertEquals(AText, Ord(AKind), Ord(ImageFileKindOf(Bytes(AText))));
end;

procedure TImageFilesTests.EveryKind;
begin
  Expect(ikJpeg, '#FF#D8#FF#E0#00#10JFIF');
  Expect(ikPng, PngHead);
  Expect(ikGif, 'GIF87a');
  Expect(ikGif, 'GIF89a#01#00');
  Expect(ikBmp, BmpHead);
  Expect(ikWebP, 'RIFF#24#00#00#00WEBPVP8 ');
  Expect(ikTiff, 'II#2A#00#08#00#00#00');
  Expect(ikTiff, 'MM#00#2A#00#00#00#08');
  Expect(ikTiff, 'II#2B#00#08#00#00#00');
  Expect(ikTiff, 'MM#00#2B#00#08#00#00');
  Expect(ikHeif, '#00#00#00#18ftypheic#00#00#00#00mif1heic');
  Expect(ikIcon, IconHead);
  Expect(ikPsd, '8BPS#00#01');
  Expect(ikJpegXL, '#FF#0A#FA#7F');
  Expect(ikJpegXL, '#00#00#00#0CJXL #0D#0A#87#0A');
end;

{ the first brand names the codec, or else the first of the others that does }
procedure TImageFilesTests.HeifAndAvif;
begin
  Expect(ikHeif, '#00#00#00#10ftypheix#00#00#00#00');
  Expect(ikHeif, '#00#00#00#14ftypmif1#00#00#00#00heic');
  Expect(ikHeif, '#00#00#00#14ftypmsf1#00#00#00#00hevc');
  Expect(ikHeif, '#00#00#00#14ftypmif1#00#00#00#00miaf');
  Expect(ikHeif, '#00#00#00#1Cftypheic#00#00#00#00mif1heicavif');
  Expect(ikAvif, '#00#00#00#14ftypavif#00#00#00#00mif1');
  Expect(ikAvif, '#00#00#00#18ftypavif#00#00#00#00mif1heic');
  Expect(ikAvif, '#00#00#00#10ftypavis#00#00#00#00');
  Expect(ikAvif, '#00#00#00#18ftypmif1#00#00#00#00mif1avif');
  { far down the list }
  Expect(ikAvif, '#00#00#00#50ftypmif1#00#00#00#00' + DupeString('miaf', 15) + 'avif');
  { a video, and a brand after the box, which is not the file's }
  Expect(ikUnknown, '#00#00#00#14ftypisom#00#00#00#00mp42');
  Expect(ikUnknown, '#00#00#00#10ftypisom#00#00#00#00heic');
  { a text }
  Expect(ikUnknown, 'the ftypheic box');
end;

procedure TImageFilesTests.NotAPicture;
begin
  Expect(ikUnknown, '');
  Expect(ikUnknown, 'BMW 320d');
  Expect(ikUnknown, 'BMW 320d and a longer text after it');
  Expect(ikUnknown, 'BM');
  Expect(ikUnknown, 'GIF is a word here');
  Expect(ikUnknown, 'RIFF#24#00#00#00WAVEfmt ');
  { no picture in it, more than 255, a first picture inside the list, a cursor }
  Expect(ikUnknown, '#00#00#01#00#00#00#10#10#00#00#01#00#20#00#28#01#00#00#16#00#00#00');
  Expect(ikUnknown, '#00#00#01#00BM#36#00#00#00#00#00#00#00#36#00#00#00#28#00#00#00');
  Expect(ikUnknown, '#00#00#01#00#02#00#10#10#00#00#01#00#20#00#28#01#00#00#16#00#00#00');
  Expect(ikUnknown, '#00#00#02#00#01#00#10#10#00#00#01#00#20#00#28#01#00#00#16#00#00#00');
  { a binary form in a Delphi resource begins like a JPEG XL }
  Expect(ikUnknown, '#FF#0A#00TFORM1#00#30#10');
  Expect(ikUnknown, '8BPS is a word here');
  Expect(ikUnknown, '%PDF-1.7');
end;

procedure TImageFilesTests.CutShort;
begin
  for var Head in TArray<string>.Create(PngHead, BmpHead, IconHead, 'GIF89a', 'RIFF#24#00#00#00WEBP', '#00#00#00#10ftypheic', '8BPS#00#01', '#FF#D8#FF') do
  begin
    var Data := Bytes(Head);
    AssertTrue(Head, ImageFileKindOf(Data) <> ikUnknown);
    for var I := 0 to High(Data) do
      AssertEquals(Head + ' cut to ' + IntToStr(I), Ord(ikUnknown), Ord(ImageFileKindOf(Copy(Data, 0, I))));
  end;
end;

procedure TImageFilesTests.AtAnOffset;
begin
  var Data := Bytes('TBitmap' + BmpHead);
  AssertEquals(Ord(ikUnknown), Ord(ImageFileKindOf(Data)));
  AssertEquals(Ord(ikBmp), Ord(ImageFileKindOf(Data, 7)));
  AssertEquals(Ord(ikUnknown), Ord(ImageFileKindOf(Data, Length(Data))));
  AssertEquals(Ord(ikUnknown), Ord(ImageFileKindOf(Data, High(Integer))));
  AssertEquals(Ord(ikUnknown), Ord(ImageFileKindOf(Data, -1)));
end;

procedure TImageFilesTests.StreamAndFile;
begin
  var Data := Bytes('123' + PngHead);
  var Stream := TBytesStream.Create(Data);
  try
    Stream.Position := 3;
    AssertEquals(Ord(ikPng), Ord(ImageFileKindOf(Stream)));
    AssertEquals('position', 3, Integer(Stream.Position));
    Stream.Position := Stream.Size;
    AssertEquals('nothing left', Ord(ikUnknown), Ord(ImageFileKindOf(Stream)));
    AssertEquals('position at the end', Integer(Stream.Size), Integer(Stream.Position));
  finally
    Stream.Free;
  end;

  var Slow := TSlowStream.Create(Data);
  try
    Slow.Position := 3;
    AssertEquals('in pieces', Ord(ikPng), Ord(ImageFileKindOf(Slow)));
    AssertEquals('position', 3, Integer(Slow.Position));
  finally
    Slow.Free;
  end;

  var FileName := TPath.Combine(ExtractFilePath(ParamStr(0)), 'renamed.txt');
  TFile.WriteAllBytes(FileName, Bytes(PngHead));
  try
    AssertEquals(Ord(ikPng), Ord(ImageFileKindOf(FileName)));
    TFile.WriteAllBytes(FileName, nil);
    AssertEquals('an empty file', Ord(ikUnknown), Ord(ImageFileKindOf(FileName)));
  finally
    TFile.Delete(FileName);
  end;
  try
    ImageFileKindOf(FileName);
    Fail('a file that is not there');
  except
    on EFOpenError do;
  end;
end;

procedure TImageFilesTests.Names;
begin
  AssertEquals('', ImageFileExtension(ikUnknown) + ImageFileMediaType(ikUnknown));
  AssertEquals('.jpg image/jpeg', ImageFileExtension(ikJpeg) + ' ' + ImageFileMediaType(ikJpeg));
  for var Kind := Succ(ikUnknown) to High(TImageFileKind) do
    AssertTrue(ImageFileExtension(Kind).StartsWith('.') and ImageFileMediaType(Kind).StartsWith('image/'));
end;

initialization
  RegisterTest(TImageFilesTests);
end.
