unit Vcl.Report.Svg;

{ The SVG pictures of a report, drawn as large as they are on the paper. In a program with Vcl.Report. }

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  Reporting.Engine;
{$ENDREGION}

{ a PNG }
function DrawReportSvg(const ASvg: string; AWidth, AHeight: Double; ADpi: Integer): TBytes;

implementation

{$REGION 'uses'}
uses
  System.Math,
  Vcl.Direct2D;
{$ENDREGION}

const
  { a page of A4 at 360 an inch }
  MaxDots = 12500000;

function DrawReportSvg(const ASvg: string; AWidth, AHeight: Double; ADpi: Integer): TBytes;
begin
  Result := nil;
  if (AWidth <= 0) or (AHeight <= 0) then
    Exit;
  var DotsPerMm: Double := ADpi / 25.4;
  if AWidth * AHeight * Sqr(DotsPerMm) > MaxDots then
    DotsPerMm := Sqrt(MaxDots / (AWidth * AHeight));
  var Width := Max(Round(AWidth * DotsPerMm), 1);
  var Height := Max(Round(AHeight * DotsPerMm), 1);

  var Dots: TArray<Cardinal>;
  if RenderSvgToBuffer(UTF8Encode(ASvg), Width, Height, Dots) then
    Result := EncodeBufferToPng(Dots, Width, Height, True);
end;

initialization
  ReportSvgDrawer := DrawReportSvg;

finalization
  ReportSvgDrawer := nil;

end.
