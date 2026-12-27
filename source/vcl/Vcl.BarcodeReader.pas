unit Vcl.BarcodeReader;

{ TBarcodeReader (System.Barcode.Reader) on the pictures of a screen: with this unit in the uses clause it reads
  bitmaps and the clipboard too.

    for var Found in BarcodeReader1.ReadClipboard do
      Edit1.Text := Found.Text; }

interface

{$REGION 'uses'}
uses
  System.Barcode.Reader,
  Vcl.Graphics;
{$ENDREGION}

type
  TBarcodeReaderPictures = class helper for TBarcodeReader
  public
    { a bitmap, an icon, a picture's Graphic: as it is drawn on white. Empty when there is nothing in it }
    function ReadGraphic(AGraphic: TGraphic): TArray<TBarcodeFound>;
    { the picture on the clipboard (a screen capture, a copied picture). Empty when there is none }
    function ReadClipboard: TArray<TBarcodeFound>;
  end;

implementation

{$REGION 'uses'}
uses
  System.Types,
  System.UITypes,
  Winapi.Windows,
  Vcl.Clipbrd;
{$ENDREGION}

function TBarcodeReaderPictures.ReadGraphic(AGraphic: TGraphic): TArray<TBarcodeFound>;
begin
  if (AGraphic = nil) or AGraphic.Empty or (AGraphic.Width <= 0) or (AGraphic.Height <= 0) then
    Exit(nil);

  var Drawn := TBitmap.Create;
  try
    Drawn.PixelFormat := pf32bit;
    Drawn.SetSize(AGraphic.Width, AGraphic.Height);
    Drawn.Canvas.Brush.Color := clWhite;
    Drawn.Canvas.FillRect(Rect(0, 0, Drawn.Width, Drawn.Height));
    Drawn.Canvas.Draw(0, 0, AGraphic);
    GdiFlush;

    { the rows of a bitmap lie the lowest first }
    var Stride := 0;
    if Drawn.Height > 1 then
      Stride := Integer(NativeInt(Drawn.ScanLine[1]) - NativeInt(Drawn.ScanLine[0]));
    Result := ReadBgra(Drawn.ScanLine[0], Drawn.Width, Drawn.Height, Stride);
  finally
    Drawn.Free;
  end;
end;

function TBarcodeReaderPictures.ReadClipboard: TArray<TBarcodeFound>;
begin
  if not Clipboard.HasFormat(CF_DIB) and not Clipboard.HasFormat(CF_BITMAP) then
    Exit(nil);

  var Copied := TBitmap.Create;
  try
    Copied.Assign(Clipboard);
    Result := ReadGraphic(Copied);
  finally
    Copied.Free;
  end;
end;

end.
