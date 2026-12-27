# Reading barcodes

`TBarcodeReader` finds barcodes and QR codes in a picture and reads them: a photo file, a scanned document, a bitmap, a screen copied to the clipboard. It is on the **Additional** page of the palette. A program without a screen uses the unit `System.Barcode.Reader` alone.

```pascal
uses
  System.Barcode.Reader, Vcl.BarcodeReader;

procedure TForm1.OpenButtonClick(Sender: TObject);
begin
  for var Found in BarcodeReader1.ReadFile('C:\Scans\box.jpg') do
    Memo1.Lines.Add(BarcodeKindName(Found.Kind) + ': ' + Found.Text);
end;
```

| Function | What it reads |
|---|---|
| `ReadFile`, `ReadImage` | A picture file or its content (PNG, JPEG, BMP, GIF, TIFF, WebP). A phone's photo is read upright, as it was held. |
| `ReadGraphic` | A bitmap or another `TGraphic` (`Vcl.BarcodeReader`) |
| `ReadClipboard` | The picture on the clipboard (`Vcl.BarcodeReader`) |
| `ReadGray`, `ReadBgra` | Pixels in memory |

A result holds the text (`Text`), the bytes it was made from (`Content`), the kind (`Kind`), the four corners (`Corners`) and the angle (`Angle`). The angle of a linear barcode can be off by about 20 degrees. A picture without a barcode is not an error: the result is empty. A picture that cannot be opened, or a missing `lumibarcode.dll`, raises `EBarcodeReaderError`, which says why.

## Kinds

Only the kinds in `Kinds` are looked for. The default is QR Code, Data Matrix, Code 128, Code 39, EAN-13, EAN-8 and ITF. Turn on UPC-A, UPC-E, Code 93, Codabar, PDF417 and Aztec only where you use them. With every kind on, reading is slower, and letters or the lines of a table are sometimes read as a barcode.

A part of an ITF symbol reads as a shorter number. Results shorter than `ItfMinLength` are dropped; the default is 14, the length of the ITF-14 on a carton. Lower it if you use shorter ones.

## Speed and accuracy

- `TryHarder` (on by default) also finds codes that lie on their side, are blurred, or are white on black. For clean pictures copied from a screen you can turn it off.
- `FindTilted` (on by default) turns the picture and looks again, only when nothing was found. It is for bars photographed at a slant, and a picture without a barcode takes that much longer.
- Read large pictures, such as a scanned A4 page, on a worker thread. Several threads can share one component as long as none of them changes a property.

A photo that is badly blurred or has glare on the code is not read. Treat what was read as input, and let the program check that the product exists.

A QR code with Korean text is read whether it is UTF-8 or EUC-KR.
