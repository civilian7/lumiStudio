unit Reporting.Barcode;

{ The barcode items of a report, encoded by the platform's barcodes (System.Barcode.Engine, lumibarcode.dll). Using
  this unit is all: it gives the engine its encoder. Vcl.Report uses it; a program without a screen names it itself. }

interface

{$REGION 'uses'}
uses
  Reporting.Engine;
{$ENDREGION}

{ a symbology by its name without "bcs" (qrcode, code128 ...), as a template writes it }
function EncodeReportBarcode(const ASymbology, AText: string): TReportBarcodeImage;

implementation

{$REGION 'uses'}
uses
  System.SysUtils,
  System.TypInfo,
  System.Lang,
  System.Barcode.Types,
  System.Barcode.Options,
  System.Barcode.Engine,
  Reporting.Pages;
{$ENDREGION}

resourcestring
  SReportNoSymbology = '모르는 바코드 종류입니다: %s';

function EncodeReportBarcode(const ASymbology, AText: string): TReportBarcodeImage;
begin
  Result := Default(TReportBarcodeImage);
  var Ordinal := GetEnumValue(TypeInfo(TBarcodeSymbology), 'bcs' + ASymbology);
  if Ordinal < 0 then
  begin
    Result.Error := SRes(@SReportNoSymbology, [ASymbology]);
    Exit;
  end;

  var Symbology := TBarcodeSymbology(Ordinal);
  var Options := TBarcodeOptions.Create;
  { the report writes the text itself, in its own font }
  Options.ShowText := False;
  Options.WhitespaceWidth := 0;
  Options.WhitespaceHeight := 0;
  var Geometry := TBarcodeEngine.Encode(Symbology, AText, Options);
  if not Geometry.IsValid or Geometry.IsEmpty then
  begin
    Result.Error := Geometry.ErrorText;
    Exit;
  end;

  Result.Width := Geometry.Width;
  Result.Height := Geometry.Height;
  Result.IsMatrix := (Geometry.Rows > 1) or (bccFixedRatio in TBarcodeEngine.Caps(Symbology));
  SetLength(Result.Bars, Length(Geometry.Rects));
  for var I := 0 to High(Geometry.Rects) do
    Result.Bars[I] := TReportRect.Make(Geometry.Rects[I].X, Geometry.Rects[I].Y, Geometry.Rects[I].W,
      Geometry.Rects[I].H);
end;

var
  ReportBarcodeResStrings: array[0..0] of TResStringItem;

initialization
  ReportBarcodeResStrings[0].Res := @SReportNoSymbology; ReportBarcodeResStrings[0].Name := 'SReportNoSymbology';
  RegisterLangStrings('Reporting.Barcode', ReportBarcodeResStrings);
  ReportBarcodeEncoder := EncodeReportBarcode;

finalization
  ReportBarcodeEncoder := nil;
  UnregisterLangStrings(ReportBarcodeResStrings);

end.
