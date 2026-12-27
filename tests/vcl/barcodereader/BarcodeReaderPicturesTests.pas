unit BarcodeReaderPicturesTests;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Types,
  System.UITypes,
  fpcunit,
  testregistry,
  TestChk,
  Vcl.Graphics,
  System.Barcode.Reader,
  Vcl.BarcodeReader;
{$ENDREGION}

type
  TBarcodeReaderPicturesTests = class(TTestCase)
  strict private
    FReader: TBarcodeReader;
    FBitmap: TBitmap;
    procedure DrawCode(AFormat: TPixelFormat);
    procedure CheckRead(const AWhat: string);
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure Bitmap_OfAnyFormat;
    procedure Bitmap_ReadUpright;
    procedure Empty_IsNothing;
  end;

implementation

{$REGION 'uses'}
uses
  System.Barcode.Types,
  System.Barcode.Engine;
{$ENDREGION}

const
  Module = 3;
  Margin = 30;

procedure TBarcodeReaderPicturesTests.SetUp;
begin
  FReader := TBarcodeReader.Create(nil);
  FBitmap := TBitmap.Create;
end;

procedure TBarcodeReaderPicturesTests.TearDown;
begin
  FreeAndNil(FBitmap);
  FreeAndNil(FReader);
end;

procedure TBarcodeReaderPicturesTests.DrawCode(AFormat: TPixelFormat);
begin
  var Code := TBarcodeEngine.EncodeDefault(bcsCode128, 'BITMAP-7');
  Chk.IsTrue(Length(Code.Rects) > 0, Code.ErrorText);
  FBitmap.PixelFormat := AFormat;
  FBitmap.SetSize(Round(Code.Width) * Module + 2 * Margin, Round(Code.Height) * Module + 2 * Margin);
  FBitmap.Canvas.Brush.Color := clWhite;
  FBitmap.Canvas.FillRect(Rect(0, 0, FBitmap.Width, FBitmap.Height));
  FBitmap.Canvas.Brush.Color := clBlack;
  for var Bar in Code.Rects do
    FBitmap.Canvas.FillRect(Rect(Margin + Round(Bar.X * Module), Margin + Round(Bar.Y * Module),
      Margin + Round((Bar.X + Bar.W) * Module), Margin + Round((Bar.Y + Bar.H) * Module)));
end;

procedure TBarcodeReaderPicturesTests.CheckRead(const AWhat: string);
begin
  var Found := FReader.ReadGraphic(FBitmap);
  Chk.AreEqual(1, Integer(Length(Found)), AWhat);
  Chk.AreEqual('BITMAP-7', Found[0].Text, AWhat);
  Chk.IsTrue(Found[0].Kind = bkCode128, AWhat);
end;

procedure TBarcodeReaderPicturesTests.Bitmap_OfAnyFormat;
begin
  DrawCode(pf32bit);
  CheckRead('32 bits');
  FreeAndNil(FBitmap);
  FBitmap := TBitmap.Create;
  DrawCode(pf24bit);
  CheckRead('24 bits');
  FreeAndNil(FBitmap);
  FBitmap := TBitmap.Create;
  DrawCode(pf1bit);
  CheckRead('black and white');
end;

{ a code at the top of the bitmap is found at the top }
procedure TBarcodeReaderPicturesTests.Bitmap_ReadUpright;
begin
  DrawCode(pf32bit);
  var Whole := TBitmap.Create;
  try
    Whole.PixelFormat := pf32bit;
    Whole.SetSize(FBitmap.Width, FBitmap.Height * 3);
    Whole.Canvas.Brush.Color := clWhite;
    Whole.Canvas.FillRect(Rect(0, 0, Whole.Width, Whole.Height));
    Whole.Canvas.Draw(0, 0, FBitmap);
    var Found := FReader.ReadGraphic(Whole);
    Chk.AreEqual(1, Integer(Length(Found)), 'found');
    Chk.IsTrue(Found[0].Bounds.Bottom < FBitmap.Height, 'in the upper third');
    Chk.IsTrue(Abs(Found[0].Angle) < 2, 'upright');
  finally
    Whole.Free;
  end;
end;

procedure TBarcodeReaderPicturesTests.Empty_IsNothing;
begin
  Chk.AreEqual(0, Integer(Length(FReader.ReadGraphic(nil))), 'no graphic');
  Chk.AreEqual(0, Integer(Length(FReader.ReadGraphic(FBitmap))), 'an empty one');
end;

initialization
  RegisterTest(TBarcodeReaderPicturesTests);

end.
