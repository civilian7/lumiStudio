/// <summary>The EXIF orientation: a phone writes the picture as its sensor saw it and says how to turn it.</summary>
unit PhotosTests;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.IOUtils,
  Winapi.Windows,
  Winapi.ActiveX,
  fpcunit,
  testregistry,
  TestChk,
  Vcl.Graphics,
  Vcl.Direct2D,
  Vcl.Image,
  Vcl.Image.Types,
  Vcl.Wic;
{$ENDREGION}

type
  TPhotosTests = class(TTestCase)
  strict private
    { a JPEG of 64 x 32: red and green above blue and white; 0 writes no orientation }
    function Photo(AOrientation: Integer): TBytes;
    { the corners from the left above, by the letters R G B W }
    function CornersOf(ABitmap: TBitmap): string;
    procedure CheckUpright(ABitmap: TBitmap; AOrientation: Integer; const AWhat: string);
  protected
    procedure SetUp; override;
  published
    procedure Bytes_ComeUpright;
    procedure File_ComesUpright;
    procedure Thumbnail_FitsTheBoxUpright;
    procedure SmallThumbnail_IsUprightToo;
    procedure ImageData_IsUpright;
    procedure CanvasPicture_IsUpright;
    procedure UnknownOrientation_StaysAsItIs;
    procedure SavedAgain_IsNotTurnedTwice;
  end;

implementation

const
  QuarterColors: array[0..3] of TColor = (clRed, clLime, clBlue, clWhite);
  { by the EXIF value; 0: none written }
  Upright: array[0..8] of string = ('RGBW', 'RGBW', 'GRWB', 'WBGR', 'BWRG', 'RBGW', 'BRWG', 'WGBR', 'GWRB');

procedure TPhotosTests.SetUp;
begin
  inherited;
  CoInitialize(nil);
end;

function TPhotosTests.Photo(AOrientation: Integer): TBytes;
begin
  var Bitmap := autofree TBitmap.Create;
  Bitmap.PixelFormat := pf24bit;
  Bitmap.SetSize(64, 32);
  for var I := 0 to 3 do
  begin
    Bitmap.Canvas.Brush.Color := QuarterColors[I];
    Bitmap.Canvas.FillRect(Rect((I mod 2) * 32, (I div 2) * 16, (I mod 2) * 32 + 32, (I div 2) * 16 + 16));
  end;
  var Stream := autofree TBytesStream.Create;
  Chk.IsTrue(TWic.SaveToStream(Bitmap, Stream, wfJpeg, 100), 'the JPEG is written');
  Result := Copy(Stream.Bytes, 0, Stream.Size);
  if AOrientation = 0 then
    Exit;
  { an APP1 segment after the start mark: TIFF, big endian, one entry $0112 of type SHORT }
  var Exif: TBytes := [$FF, $E1, 0, 34, Ord('E'), Ord('x'), Ord('i'), Ord('f'), 0, 0, Ord('M'), Ord('M'), 0, 42,
    0, 0, 0, 8, 0, 1, $01, $12, 0, 3, 0, 0, 0, 1, 0, Byte(AOrientation), 0, 0, 0, 0, 0, 0];
  Result := Copy(Result, 0, 2) + Exif + Copy(Result, 2, Length(Result) - 2);
end;

function LetterOf(AColor: TColor): Char;
begin
  var Red := GetRValue(AColor) > 128;
  var Green := GetGValue(AColor) > 128;
  var Blue := GetBValue(AColor) > 128;
  Result := if Red and Green and Blue then 'W' else if Red and not Green and not Blue then 'R'
    else if Green and not Red and not Blue then 'G' else if Blue and not Red and not Green then 'B' else '?';
end;

function TPhotosTests.CornersOf(ABitmap: TBitmap): string;
begin
  Result := '';
  for var I := 0 to 3 do
    Result := Result + LetterOf(ABitmap.Canvas.Pixels[ABitmap.Width * (1 + 2 * (I mod 2)) div 4,
      ABitmap.Height * (1 + 2 * (I div 2)) div 4]);
end;

procedure TPhotosTests.CheckUpright(ABitmap: TBitmap; AOrientation: Integer; const AWhat: string);
begin
  var Where := Format('%s, orientation %d', [AWhat, AOrientation]);
  Chk.IsTrue(ABitmap <> nil, Where + ': read');
  Chk.AreEqual(AOrientation >= 5, ABitmap.Height > ABitmap.Width, Where + ': upright or lying');
  Chk.AreEqual(Upright[AOrientation], CornersOf(ABitmap), Where);
end;

procedure TPhotosTests.Bytes_ComeUpright;
begin
  for var I := 0 to 8 do
  begin
    var Bitmap := autofree TWic.LoadFromBytes(Photo(I));
    CheckUpright(Bitmap, I, 'bytes');
    Chk.AreEqual(64 * 32, Bitmap.Width * Bitmap.Height, 'no pixel lost');
  end;
end;

procedure TPhotosTests.File_ComesUpright;
begin
  var FileName := TPath.GetTempFileName;
  try
    TFile.WriteAllBytes(FileName, Photo(6));
    var Bitmap := autofree TWic.LoadFromFile(FileName);
    CheckUpright(Bitmap, 6, 'file');
  finally
    TFile.Delete(FileName);
  end;
end;

{ the box is meant for the picture as it is seen }
procedure TPhotosTests.Thumbnail_FitsTheBoxUpright;
begin
  var FileName := TPath.GetTempFileName;
  try
    for var I := 0 to 8 do
    begin
      TFile.WriteAllBytes(FileName, Photo(I));
      var Bitmap := autofree TWic.LoadThumbnail(FileName, 100, 16);
      CheckUpright(Bitmap, I, 'thumbnail');
      Chk.AreEqual(16, Bitmap.Height, 'as high as the box');
      Chk.AreEqual(if I >= 5 then 8 else 32, Bitmap.Width, 'its width');
    end;
  finally
    TFile.Delete(FileName);
  end;
end;

procedure TPhotosTests.SmallThumbnail_IsUprightToo;
begin
  var FileName := TPath.GetTempFileName;
  try
    TFile.WriteAllBytes(FileName, Photo(8));
    var Bitmap := autofree TWic.LoadThumbnail(FileName, 32, 64);
    CheckUpright(Bitmap, 8, 'smaller than the box');
    Chk.AreEqual(64, Bitmap.Height, 'not made smaller');
  finally
    TFile.Delete(FileName);
  end;
end;

procedure TPhotosTests.ImageData_IsUpright;
begin
  for var I := 0 to 8 do
  begin
    var Image: IImage := TImageData.Create;
    Image.LoadFromBytes(Photo(I));
    Chk.AreEqual(if I >= 5 then 32 else 64, Image.Width, 'width');
    { through a format without the tag: what is seen is what the pixels say }
    var Stream := autofree TBytesStream.Create;
    Image.SaveToStream(Stream, ifPNG);
    var Bitmap := autofree TWic.LoadFromBytes(Copy(Stream.Bytes, 0, Stream.Size));
    CheckUpright(Bitmap, I, 'image data');
  end;
end;

procedure TPhotosTests.CanvasPicture_IsUpright;
begin
  for var I := 0 to 8 do
  begin
    var Width, Height: Integer;
    var Pixels: TArray<Cardinal>;
    Chk.IsTrue(SCDecodeImageToBuffer(Photo(I), Width, Height, Pixels), 'decoded');
    Chk.AreEqual(if I >= 5 then 32 else 64, Width, 'width');
    var Seen := '';
    for var J := 0 to 3 do
    begin
      var Pixel := Pixels[Height * (1 + 2 * (J div 2)) div 4 * Width + Width * (1 + 2 * (J mod 2)) div 4];
      Seen := Seen + LetterOf(RGB((Pixel shr 16) and $FF, (Pixel shr 8) and $FF, Pixel and $FF));
    end;
    Chk.AreEqual(Upright[I], Seen, Format('canvas, orientation %d', [I]));
  end;
end;

procedure TPhotosTests.UnknownOrientation_StaysAsItIs;
begin
  var Bitmap := autofree TWic.LoadFromBytes(Photo(9));
  CheckUpright(Bitmap, 0, 'a value that means nothing');
end;

procedure TPhotosTests.SavedAgain_IsNotTurnedTwice;
begin
  var Bitmap := autofree TWic.LoadFromBytes(Photo(6));
  var Stream := autofree TMemoryStream.Create;
  Chk.IsTrue(TWic.SaveToStream(Bitmap, Stream, wfJpeg, 100), 'saved');
  Stream.Position := 0;
  var Again := autofree TWic.LoadFromStream(Stream);
  CheckUpright(Again, 6, 'saved and read');
end;

initialization
  RegisterTest(TPhotosTests);

end.
