unit Vcl.TablerIcons.Paint;

{ Drawing the Tabler icons on a canvas. }

interface

{$REGION 'uses'}
uses
  System.SysUtils, Vcl.Graphics, Vcl.TablerIcons;
{$ENDREGION}

{ a square of premultiplied BGRA pixels laid over the canvas, scaled to ASide }
procedure TablerDrawPixels(ACanvas: TCanvas; const APixels: TArray<Cardinal>; ASize, AX, AY, ASide: Integer);
{ how much each pixel of ASide x ASide is covered by the icon drawn with lines of AStroke }
function TablerRender(AIcon: TTablerIcon; ASide: Integer; AStroke: Single): TBytes;
{ a coverage of ASize x ASize in AColor, scaled to ASide }
procedure TablerDrawCoverage(ACanvas: TCanvas; const ACoverage: TBytes; ASize, AX, AY, ASide: Integer; AColor: TColor);

implementation

{$REGION 'uses'}
uses
  Winapi.Windows, Vcl.Svg;
{$ENDREGION}

procedure TablerDrawPixels(ACanvas: TCanvas; const APixels: TArray<Cardinal>; ASize, AX, AY, ASide: Integer);
begin
  if Length(APixels) < ASize * ASize then
    Exit;
  var Info := Default(TBitmapInfo);
  Info.bmiHeader.biSize := SizeOf(Info.bmiHeader);
  Info.bmiHeader.biWidth := ASize;
  Info.bmiHeader.biHeight := -ASize;
  Info.bmiHeader.biPlanes := 1;
  Info.bmiHeader.biBitCount := 32;
  Info.bmiHeader.biCompression := BI_RGB;
  var Bits: Pointer := nil;
  var Section := CreateDIBSection(0, Info, DIB_RGB_COLORS, Bits, 0, 0);
  if Section = 0 then
    Exit;
  Move(APixels[0], Bits^, ASize * ASize * SizeOf(Cardinal));
  var Memory := CreateCompatibleDC(0);
  var Previous := SelectObject(Memory, Section);
  var Blend := Default(TBlendFunction);
  Blend.BlendOp := AC_SRC_OVER;
  Blend.SourceConstantAlpha := 255;
  Blend.AlphaFormat := AC_SRC_ALPHA;
  Winapi.Windows.AlphaBlend(ACanvas.Handle, AX, AY, ASide, ASide, Memory, 0, 0, ASize, ASize, Blend);
  SelectObject(Memory, Previous);
  DeleteDC(Memory);
  DeleteObject(Section);
end;

function TablerRender(AIcon: TTablerIcon; ASide: Integer; AStroke: Single): TBytes;
begin
  Result := nil;
  var Drawing := TSvgIcon.CreateFromSvg(AIcon.Svg(AStroke));
  try
    var Pixels: TArray<Cardinal>;
    if not Drawing.RenderBuffer(ASide, clBlack, Pixels) then
      Exit;
    SetLength(Result, ASide * ASide);
    for var I := 0 to High(Result) do
      Result[I] := Pixels[I] shr 24;
  finally
    Drawing.Free;
  end;
end;

procedure TablerDrawCoverage(ACanvas: TCanvas; const ACoverage: TBytes; ASize, AX, AY, ASide: Integer; AColor: TColor);
begin
  if Length(ACoverage) < ASize * ASize then
    Exit;
  var Color := ColorToRGB(AColor);
  var Pixels: TArray<Cardinal>;
  SetLength(Pixels, ASize * ASize);
  for var I := 0 to High(Pixels) do
  begin
    var Coverage := Cardinal(ACoverage[I]);
    { premultiplied BGRA }
    Pixels[I] := (Coverage shl 24) or ((GetRValue(Color) * Coverage div 255) shl 16) or
      ((GetGValue(Color) * Coverage div 255) shl 8) or (GetBValue(Color) * Coverage div 255);
  end;
  TablerDrawPixels(ACanvas, Pixels, ASize, AX, AY, ASide);
end;

end.
