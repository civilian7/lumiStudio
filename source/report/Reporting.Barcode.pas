unit Reporting.Barcode;

{ The barcode items of a report, encoded by the platform's barcodes (System.Barcode.Engine, lumibarcode.dll). Using
  this unit is all: it gives the engine its encoder. Vcl.Report uses it; a program without a screen names it itself. }

interface

{$REGION 'uses'}
uses
  Reporting.Engine;
{$ENDREGION}

{ a symbology by its name without "bcs" (qrcode, code128 ...), as a template writes it. AWidth, AHeight: the room, for the
  codes of rows (PDF417): a wide one makes a low, long code. 0: the usual shape }
function EncodeReportBarcode(const ASymbology, AText: string; AWidth: Double = 0;
  AHeight: Double = 0): TReportBarcodeImage;

implementation

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Math,
  System.TypInfo,
  System.Lang,
  System.Barcode.Types,
  System.Barcode.Options,
  System.Barcode.Engine,
  Reporting.Pages;
{$ENDREGION}

resourcestring
  SReportNoSymbology = '모르는 바코드 종류입니다: %s';

const
  { a row of PDF417: start, two indicators and stop, and 17 modules for each column; three modules high }
  PDF417_ENDS = 69;
  { the compact one has no right side }
  COMPACT_ENDS = 35;
  PDF417_COLUMN = 17;
  PDF417_ROW = 3;
  PDF417_MAX_COLUMNS = 30;
  PDF417_MAX_ROWS = 90;
  PDF417_MAX_WORDS = 928;
  MICROPDF417_MAX_COLUMNS = 4;

{ how large a module can be in the room }
function ModuleIn(AWidth, AHeight, ACodeWidth, ACodeHeight: Double): Double;
begin
  Result := Min(AWidth / ACodeWidth, AHeight / ACodeHeight);
end;

{ the number of columns with the largest modules; 0: as it is. AFirst: the code in its usual shape }
function ColumnsFor(const AFirst: TBarcodeGeometry; AEnds: Integer; AWidth, AHeight: Double): Integer;
begin
  Result := 0;
  var FirstColumns := Round((AFirst.Width - AEnds) / PDF417_COLUMN);
  { what is in it, its filling too }
  var Words := FirstColumns * AFirst.Rows;
  var Best := ModuleIn(AWidth, AHeight, AFirst.Width, AFirst.Height);
  for var I := 1 to PDF417_MAX_COLUMNS do
  begin
    var RowCount := Max(3, Ceil(Words / I));
    if (RowCount > PDF417_MAX_ROWS) or (RowCount * I > PDF417_MAX_WORDS) then
      Continue;
    var Module := ModuleIn(AWidth, AHeight, AEnds + PDF417_COLUMN * I, PDF417_ROW * RowCount);
    if Module > Best then
    begin
      Best := Module;
      Result := I;
    end;
  end;
end;

{ AGeometry in the shape that suits the room; what cannot be made so stays }
procedure FitRows(ASymbology: TBarcodeSymbology; const AText: string; const AOptions: TBarcodeOptions; AWidth,
  AHeight: Double; var AGeometry: TBarcodeGeometry);

  procedure TryColumns(AColumns: Integer);
  begin
    var Options := AOptions;
    Options.Option2 := AColumns;
    var Other := TBarcodeEngine.Encode(ASymbology, AText, Options);
    if Other.IsValid and not Other.IsEmpty and (ModuleIn(AWidth, AHeight, Other.Width, Other.Height) >
      ModuleIn(AWidth, AHeight, AGeometry.Width, AGeometry.Height)) then
      AGeometry := Other;
  end;

begin
  if ASymbology in [bcsPdf417, bcsPdf417Comp] then
  begin
    var Columns := ColumnsFor(AGeometry, if ASymbology = bcsPdf417 then PDF417_ENDS else COMPACT_ENDS, AWidth, AHeight);
    if Columns > 0 then
      TryColumns(Columns);
  end
  else if ASymbology = bcsMicroPdf417 then
    for var I := 1 to MICROPDF417_MAX_COLUMNS do
      TryColumns(I);
end;

function EncodeReportBarcode(const ASymbology, AText: string; AWidth, AHeight: Double): TReportBarcodeImage;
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

  if (AWidth > 0) and (AHeight > 0) then
    FitRows(Symbology, AText, Options, AWidth, AHeight, Geometry);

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
