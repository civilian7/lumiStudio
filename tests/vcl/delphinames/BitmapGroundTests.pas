/// <summary>What a new or a larger TBitmap shows before anything is drawn on it. The values are what a program built
/// with Delphi 13 printed (2026-12-28).</summary>
unit BitmapGroundTests;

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
  Vcl.Graphics,
  Vcl.PixelBuffer,
  Vcl.PixelBuffer.Vcl,
  Vcl.Wic,
  Vcl.Forms;
{$ENDREGION}

type
  TBitmapGroundTests = class(TTestCase)
  private
    FBitmap: TBitmap;
    procedure CheckPoint(X, Y: Integer; AColor: TColor; const AWhat: string);
    { the four bytes of a 32 bit point }
    procedure CheckBytes(X, Y: Integer; AValue: Cardinal; const AWhat: string);
    { the bitmap written as a PNG and read again }
    function ThroughPng: TBitmap;
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure New_IsWhite;
    procedure New_IsWhiteInEveryFormat;
    procedure New_HasTheBrushOfCanvas;
    procedure ClearBrush_LeavesZero;
    procedure Larger_KeepsThePictureAndFillsTheRest;
    procedure FourthByte_IsAsInDelphi;
    procedure Assigned_IsTheOther;
    procedure Png_OfWhatGdiDrew_IsNotClear;
    procedure Png_OfWrittenAlpha_KeepsIt;
    procedure ClearPicture_StaysClearInAPixelBuffer;
    procedure ShowException_Unattended_ReturnsAtOnce;
  end;

implementation

procedure TBitmapGroundTests.SetUp;
begin
  FBitmap := TBitmap.Create;
end;

procedure TBitmapGroundTests.TearDown;
begin
  FreeAndNil(FBitmap);
end;

procedure TBitmapGroundTests.CheckPoint(X, Y: Integer; AColor: TColor; const AWhat: string);
begin
  CheckEquals(IntToHex(ColorToRGB(AColor), 6), IntToHex(FBitmap.Canvas.Pixels[X, Y], 6), AWhat);
end;

procedure TBitmapGroundTests.CheckBytes(X, Y: Integer; AValue: Cardinal; const AWhat: string);
begin
  var Row := PCardinal(FBitmap.ScanLine[Y]);
  Inc(Row, X);
  CheckEquals(IntToHex(AValue, 8), IntToHex(Row^, 8), AWhat);
end;

function TBitmapGroundTests.ThroughPng: TBitmap;
begin
  var Stream := autofree TBytesStream.Create;
  CheckTrue(TWic.SaveToStream(FBitmap, Stream), 'written');
  Stream.Position := 0;
  Result := TWic.LoadFromStream(Stream);
  CheckTrue(Assigned(Result), 'read');
end;

procedure TBitmapGroundTests.New_IsWhite;
begin
  FBitmap.SetSize(4, 4);
  CheckPoint(1, 1, clWhite, 'SetSize');
  FBitmap.Free;
  FBitmap := TBitmap.Create;
  FBitmap.Width := 4;
  FBitmap.Height := 4;
  CheckPoint(3, 3, clWhite, 'Width and Height');
  FBitmap.Free;
  FBitmap := TBitmap.Create(4, 4);
  CheckPoint(0, 0, clWhite, 'Create');
end;

procedure TBitmapGroundTests.New_IsWhiteInEveryFormat;
begin
  for var Format := pf1bit to pf32bit do
    for var IsFirst := False to True do
    begin
      FBitmap.Free;
      FBitmap := TBitmap.Create;
      if IsFirst then
        FBitmap.PixelFormat := Format;
      FBitmap.SetSize(5, 4);
      FBitmap.PixelFormat := Format;
      CheckPoint(4, 3, clWhite, IntToStr(Ord(Format)));
    end;
  FBitmap.Free;
  FBitmap := TBitmap.Create;
  FBitmap.Monochrome := True;
  FBitmap.SetSize(5, 4);
  CheckPoint(4, 3, clWhite, 'Monochrome');
end;

procedure TBitmapGroundTests.New_HasTheBrushOfCanvas;
begin
  for var Format := pf4bit to pf32bit do
  begin
    FBitmap.Free;
    FBitmap := TBitmap.Create;
    FBitmap.PixelFormat := Format;
    FBitmap.Canvas.Brush.Color := clRed;
    FBitmap.SetSize(5, 4);
    CheckPoint(4, 3, clRed, IntToStr(Ord(Format)));
  end;
  FBitmap.Free;
  FBitmap := TBitmap.Create;
  FBitmap.PixelFormat := pf1bit;
  FBitmap.Canvas.Brush.Color := clRed;
  FBitmap.SetSize(5, 4);
  CheckPoint(4, 3, clBlack, 'one bit: the nearer of the two');
end;

procedure TBitmapGroundTests.ClearBrush_LeavesZero;
begin
  FBitmap.PixelFormat := pf32bit;
  FBitmap.Canvas.Brush.Style := bsClear;
  FBitmap.SetSize(4, 4);
  CheckBytes(1, 1, 0, 'nothing');
end;

procedure TBitmapGroundTests.Larger_KeepsThePictureAndFillsTheRest;
begin
  for var Format := pf4bit to pf32bit do
  begin
    FBitmap.Free;
    FBitmap := TBitmap.Create;
    FBitmap.PixelFormat := Format;
    FBitmap.SetSize(4, 4);
    FBitmap.Canvas.Brush.Color := clBlue;
    FBitmap.Canvas.FillRect(Rect(0, 0, 4, 4));
    FBitmap.Canvas.Brush.Color := clRed;
    FBitmap.SetSize(8, 8);
    CheckPoint(3, 3, clBlue, 'the picture');
    CheckPoint(4, 3, clRed, 'right');
    CheckPoint(3, 4, clRed, 'below');
    CheckPoint(7, 7, clRed, 'the corner');
    FBitmap.SetSize(6, 2);
    CheckPoint(3, 1, clBlue, 'smaller: the picture');
    CheckPoint(5, 1, clRed, 'smaller: the rest');
  end;
end;

procedure TBitmapGroundTests.FourthByte_IsAsInDelphi;
begin
  FBitmap.PixelFormat := pf32bit;
  FBitmap.SetSize(4, 4);
  CheckBytes(1, 1, $FFFFFFFF, 'no canvas yet');
  for var I := 0 to 3 do
    PCardinal(FBitmap.ScanLine[I])^ := $80402010;
  FBitmap.SetSize(8, 8);
  CheckBytes(0, 0, $80402010, 'the points written');
  CheckBytes(6, 1, $FFFFFFFF, 'right');
  CheckBytes(1, 6, $FFFFFFFF, 'below');
  CheckPoint(1, 1, clWhite, 'the canvas is there now');
  FBitmap.SetSize(9, 8);
  CheckBytes(8, 1, $00FFFFFF, 'filled by its brush');
  FBitmap.SetSize(0, 0);
  FBitmap.SetSize(4, 4);
  CheckBytes(1, 1, $00FFFFFF, 'from nothing');
end;

procedure TBitmapGroundTests.Assigned_IsTheOther;
begin
  var Other := autofree TBitmap.Create;
  Other.PixelFormat := pf32bit;
  Other.Canvas.Brush.Color := clRed;
  Other.SetSize(4, 4);
  FBitmap.Assign(Other);
  FBitmap.SetSize(8, 8);
  CheckBytes(1, 1, $00FF0000, 'the picture');
  CheckBytes(6, 6, $FFFFFFFF, 'its brush does not come along');
end;

{ on the ground of a new bitmap the fourth byte is 255, of what GDI draws 0: the lines were clear in the file }
procedure TBitmapGroundTests.Png_OfWhatGdiDrew_IsNotClear;
begin
  FBitmap.PixelFormat := pf32bit;
  FBitmap.SetSize(20, 20);
  FBitmap.Canvas.Brush.Color := clBlack;
  FBitmap.Canvas.FillRect(Rect(5, 5, 15, 15));
  CheckBytes(10, 10, 0, 'GDI leaves the fourth byte 0');
  var Read := autofree ThroughPng;
  Read.PixelFormat := pf32bit;
  var Row := PCardinal(Read.ScanLine[10]);
  Inc(Row, 10);
  CheckEquals('FF000000', IntToHex(Row^, 8), 'black, and not clear');

  { a copy knows it too }
  var Copied := TBitmap.Create;
  Copied.Assign(FBitmap);
  FBitmap.Free;
  FBitmap := Copied;
  var Again := autofree ThroughPng;
  Row := PCardinal(Again.ScanLine[10]);
  Inc(Row, 10);
  CheckEquals('FF000000', IntToHex(Row^, 8), 'the copy');
end;

procedure TBitmapGroundTests.Png_OfWrittenAlpha_KeepsIt;
begin
  FBitmap.PixelFormat := pf32bit;
  FBitmap.SetSize(20, 20);
  for var I := 0 to 19 do
  begin
    var Point := PCardinal(FBitmap.ScanLine[I]);
    for var J := 0 to 19 do
    begin
      Point^ := if J < 10 then 0 else $FF0000FF;
      Inc(Point);
    end;
  end;
  var Read := autofree ThroughPng;
  var Row := PCardinal(Read.ScanLine[10]);
  CheckEquals(0, Integer(Row^ shr 24), 'clear');
  Inc(Row, 15);
  CheckEquals('FF0000FF', IntToHex(Row^, 8), 'blue');
end;

{ copied through a 32 bit bitmap: from the white of a new one the clear points came out white }
procedure TBitmapGroundTests.ClearPicture_StaysClearInAPixelBuffer;
begin
  FBitmap.SetSize(4, 4);   { pfDevice: not the 32 bit one that is read as it is }
  for var I := 0 to 3 do
    FillChar(FBitmap.ScanLine[I]^, 16, 0);
  FBitmap.AlphaFormat := afDefined;
  var Buffer := autofree TPixelBuffer.Create;
  CheckTrue(PixelBufferFromBitmap(Buffer, FBitmap));
  CheckEquals('00000000', IntToHex(PCardinal(Buffer.ScanLine(1))^, 8));
end;

procedure TBitmapGroundTests.ShowException_Unattended_ReturnsAtOnce;
begin
  var Failure := autofree Exception.Create('shown');
  var Before := Application.Unattended;
  Application.Unattended := True;
  try
    Application.ShowException(nil);
    Application.ShowException(Failure);
  finally
    Application.Unattended := Before;
  end;
end;

initialization
  RegisterTest(TBitmapGroundTests);
end.
