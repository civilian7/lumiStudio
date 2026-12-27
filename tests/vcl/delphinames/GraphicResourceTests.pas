/// <summary>LoadFromResourceName and LoadFromResourceID of the graphics, from a module that is not the program.</summary>
unit GraphicResourceTests;

interface

{$REGION 'uses'}
uses
  Winapi.Windows,
  System.SysUtils,
  System.Classes,
  System.Types,
  System.UITypes,
  fpcunit,
  testregistry,
  TestChk,
  Vcl.Graphics,
  Vcl.Image.Types,
  Vcl.Image.Bridge.Graphic,
  Vcl.Imaging.jpeg;
{$ENDREGION}

type
  { a copy of one of Windows' libraries with pictures put into its resources, as a package has its own }
  TGraphicResourceTests = class(TTestCase)
  private
    FFileName: string;
    FModule: THandle;
    procedure CheckRed(AGraphic: TGraphic; const AWhat: string);
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    { TImageGraphic (Delphi's TPngImage) had neither (2026-12-27) }
    procedure Png_FromTheGivenModule;
    procedure Jpeg_FromTheGivenModule;
    procedure Png_DrawsItself;
    procedure Bitmap_ByItsNumber;
    procedure Icon_FromAModule;
    procedure Missing_SaysTheName;
  end;

implementation

const
  PICTURE_WIDTH = 6;

procedure PutResource(AUpdate: THandle; AType, AName: PWideChar; const AData: TBytes);
begin
  Chk.IsTrue(UpdateResource(AUpdate, AType, AName, 0, @AData[0], Length(AData)), 'a resource is written');
end;

function Encoded(ABitmap: TBitmap; AFormat: TImageFormat): TBytes;
begin
  var Picture := TImageGraphic.Create;
  var Target := TBytesStream.Create;
  try
    Picture.Assign(ABitmap);
    Picture.Image.SaveToStream(Target, AFormat, 100);
    Result := Copy(Target.Bytes, 0, Target.Size);
  finally
    Target.Free;
    Picture.Free;
  end;
end;

procedure TGraphicResourceTests.SetUp;
begin
  var Folder: array[0..MAX_PATH] of Char;
  GetSystemDirectory(@Folder[0], MAX_PATH);
  FFileName := ExtractFilePath(ParamStr(0)) + 'GraphicResources.dll';
  Chk.IsTrue(CopyFile(PChar(IncludeTrailingPathDelimiter(string(PChar(@Folder[0]))) + 'version.dll'), PChar(FFileName),
    False), 'copied');

  var Red := TBitmap.Create;
  var Whole := TBytesStream.Create;
  try
    Red.PixelFormat := pf24bit;
    Red.SetSize(PICTURE_WIDTH, 4);
    Red.Canvas.Brush.Color := clRed;
    Red.Canvas.FillRect(Rect(0, 0, PICTURE_WIDTH, 4));
    var Png := Encoded(Red, ifPNG);
    Red.SaveToStream(Whole);
    var Update := BeginUpdateResource(PChar(FFileName), False);
    Chk.IsTrue(Update <> 0, 'opened');
    PutResource(Update, MAKEINTRESOURCE(10), 'PICTURE', Png);
    PutResource(Update, MAKEINTRESOURCE(10), MAKEINTRESOURCE(7), Png);
    PutResource(Update, MAKEINTRESOURCE(10), 'PHOTO', Encoded(Red, ifJPEG));
    { a bitmap resource is the file without its header }
    var Bits := Copy(Whole.Bytes, SizeOf(TBitmapFileHeader), Whole.Size - SizeOf(TBitmapFileHeader));
    PutResource(Update, MAKEINTRESOURCE(2), MAKEINTRESOURCE(8), Bits);
    PutResource(Update, MAKEINTRESOURCE(2), 'BLOCK', Bits);
    Chk.IsTrue(EndUpdateResource(Update, False), 'written');
  finally
    Whole.Free;
    Red.Free;
  end;
  FModule := LoadLibraryEx(PChar(FFileName), 0, LOAD_LIBRARY_AS_DATAFILE);
  Chk.IsTrue(FModule <> 0, 'loaded');
end;

procedure TGraphicResourceTests.TearDown;
begin
  if FModule <> 0 then
    FreeLibrary(FModule);
  DeleteFile(PChar(FFileName));
end;

procedure TGraphicResourceTests.CheckRed(AGraphic: TGraphic; const AWhat: string);
begin
  Chk.AreEqual(PICTURE_WIDTH, AGraphic.Width, AWhat + ': its width');
  var Drawn := TBitmap.Create;
  try
    Drawn.PixelFormat := pf32bit;
    Drawn.SetSize(PICTURE_WIDTH, 4);
    Drawn.Canvas.Draw(0, 0, AGraphic);
    var Point := Drawn.Canvas.Pixels[2, 2];
    { a JPEG is not exact }
    Chk.IsTrue((GetRValue(Point) > 245) and (GetGValue(Point) < 10) and (GetBValue(Point) < 10), AWhat + ': its color');
  finally
    Drawn.Free;
  end;
end;

procedure TGraphicResourceTests.Png_FromTheGivenModule;
begin
  var Picture := TImageGraphic.Create;
  try
    Picture.LoadFromResourceName(FModule, 'PICTURE');
    CheckRed(Picture, 'by name');
  finally
    Picture.Free;
  end;
  Picture := TImageGraphic.Create;
  try
    Picture.LoadFromResourceID(FModule, 7);
    CheckRed(Picture, 'by number');
  finally
    Picture.Free;
  end;
end;

procedure TGraphicResourceTests.Jpeg_FromTheGivenModule;
begin
  var Photo := TJPEGImage.Create;
  try
    Photo.LoadFromResourceName(FModule, 'PHOTO');
    CheckRed(Photo, 'a JPEG');
  finally
    Photo.Free;
  end;
end;

{ TPngImage's Draw is public in Delphi }
procedure TGraphicResourceTests.Png_DrawsItself;
begin
  var Picture := TImageGraphic.Create;
  var Drawn := TBitmap.Create;
  try
    Picture.LoadFromResourceName(FModule, 'PICTURE');
    Drawn.PixelFormat := pf32bit;
    Drawn.SetSize(20, 20);
    Picture.Draw(Drawn.Canvas, Rect(10, 10, 20, 20));
    Chk.IsTrue(Drawn.Canvas.Pixels[15, 15] = clRed, 'where it was told');
    Chk.IsFalse(Drawn.Canvas.Pixels[5, 5] = clRed, 'and nowhere else');
  finally
    Drawn.Free;
    Picture.Free;
  end;
end;

procedure TGraphicResourceTests.Bitmap_ByItsNumber;
begin
  var Block := TBitmap.Create;
  try
    Block.LoadFromResourceName(FModule, 'BLOCK');
    CheckRed(Block, 'by name');
    Block.SetSize(1, 1);
    Block.LoadFromResourceID(FModule, 8);
    CheckRed(Block, 'by number');
  finally
    Block.Free;
  end;
end;

procedure TGraphicResourceTests.Icon_FromAModule;
begin
  var Shell := LoadLibrary('shell32.dll');
  var Icon := TIcon.Create;
  try
    Icon.LoadFromResourceID(Shell, 1);
    Chk.AreEqual(GetSystemMetrics(SM_CXICON), Icon.Width, 'LoadIcon''s size');
  finally
    Icon.Free;
    FreeLibrary(Shell);
  end;
end;

procedure TGraphicResourceTests.Missing_SaysTheName;
begin
  var Picture := TImageGraphic.Create;
  var Icon := TIcon.Create;
  try
    Picture.LoadFromResourceName(FModule, 'PICTURE');
    var Told := '';
    try
      { the program has none of that name: the other module is not looked in }
      Picture.LoadFromResourceName(HInstance, 'PICTURE');
    except
      on E: EResNotFound do
        Told := E.Message;
    end;
    Chk.IsTrue(Pos('PICTURE', Told) > 0, 'the name: ' + Told);
    CheckRed(Picture, 'the picture it had stays');

    Told := '';
    try
      Picture.LoadFromResourceID(FModule, 4711);
    except
      on E: EResNotFound do
        Told := E.Message;
    end;
    Chk.IsTrue(Pos('4711', Told) > 0, 'the number: ' + Told);

    Told := '';
    try
      Icon.LoadFromResourceName(FModule, 'NOICON');
    except
      on E: EResNotFound do
        Told := E.Message;
    end;
    Chk.IsTrue(Pos('NOICON', Told) > 0, 'an icon''s: ' + Told);
  finally
    Icon.Free;
    Picture.Free;
  end;
end;

initialization
  RegisterTest(TGraphicResourceTests);

end.
