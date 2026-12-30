/// <summary>
///   The single place where a <c>TGraphic</c> is rendered into an opaque bitmap.
/// </summary>
/// <remarks>
///   <para>Warning: why this is GDI, and why there must be no GDI anywhere but here.
///   <c>TGraphic.Draw(ACanvas: TCanvas)</c> is a virtual dispatch. The caller does not know which class the passed
///   picture is (the report graphic registry accepts external registrations too), and <c>TCanvasBase</c> has no
///   contract that takes a <c>TGraphic</c>. So this one operation cannot be moved to D2D: gathering what cannot be
///   moved in one place is all this unit does.</para>
///
///   <para>Warning: "paint the background, then put the picture on it" is done only here
///   (<c>SCReport.Classes</c>, <c>PictureGraphics</c>, <c>PNGGraphics</c>, <c>BarcodeQR</c>, <c>Vcl.Barcode</c> and
///   <c>SCGenogram.Export.Image</c> call this). Copying it at each place lets the background color,
///   <c>Canvas.Lock</c> and <c>Brush.Style</c> drift apart little by little until the intent cannot be told.</para>
///
///   <para>Warning: a solid fill (<see cref="FillBitmap32"/>) needs no GDI. Writing into the DIB directly is faster,
///   and the result is guaranteed even where a D2D render target cannot be opened.</para>
/// </remarks>
unit Vcl.BitmapRaster;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Types,
  System.UITypes,
  Winapi.Windows,
  Vcl.Graphics;
{$ENDREGION}

/// <summary>Fills a <c>pf32bit</c> bitmap with a solid color (without using GDI).</summary>
/// <param name="ABitmap">Bitmap to fill. If <c>nil</c> or of size 0, nothing happens.</param>
/// <param name="AColor">Fill color. System colors are resolved with <c>ColorToRGB</c>.</param>
/// <param name="AOpaque">Whether to fill the fourth byte with 255. <c>False</c> gives 0, the same result as GDI
///   <c>FillRect</c>, so give <c>True</c> only for pictures handed to a path that looks at alpha.</param>
/// <remarks>
///   Warning: nothing is done if it is not <c>pf32bit</c>: the pixel width of <c>ScanLine</c> differs and it would
///   silently overwrite the wrong places. Set <c>PixelFormat</c> before calling.
/// </remarks>
procedure FillBitmap32(ABitmap: TBitmap; AColor: TColor; AOpaque: Boolean = False);

/// <summary>
///   Renders a picture on an opaque background and returns it as a new <c>pf32bit</c> bitmap.
/// </summary>
/// <param name="AGraphic">Picture to render. If <c>nil</c> or empty, <c>nil</c> is returned.</param>
/// <param name="AWidth">Result bitmap width (px). Raised to 1 if less than 1.</param>
/// <param name="AHeight">Result bitmap height (px). Raised to 1 if less than 1.</param>
/// <param name="ABackColor">Background color. Keeps pictures without alpha (BMP, JPEG) from becoming wholly
///   transparent.</param>
/// <returns>A bitmap owned by the caller. <c>nil</c> on failure.</returns>
/// <remarks>
///   Warning: if the size differs from the original it is stretched with <c>StretchDraw</c>; the aspect ratio is
///   not kept. If it must be kept, the caller calculates the size and passes it.
/// </remarks>
function RasterizeGraphic(AGraphic: TGraphic; AWidth, AHeight: Integer;
  ABackColor: TColor): TBitmap;

/// <summary>Lays a background on an existing bitmap and renders the picture on it.</summary>
/// <param name="ABitmap">Bitmap to receive it. Neither its size nor its <c>PixelFormat</c> is changed.</param>
/// <param name="AGraphic">Picture to render. If <c>nil</c>, only the background is painted.</param>
/// <param name="ABackColor">Background color.</param>
/// <remarks>
///   <para>Warning: size and format are not touched, so set them before calling. Unlike
///   <see cref="RasterizeGraphic"/>, this is for places that receive a bitmap held by someone else, and the
///   receiver sometimes chose a format such as <c>pf24bit</c> on purpose
///   (<c>SCReport.Graphics.PictureGraphics.ConvertToBitmapSize</c>).</para>
///
///   <para>Warning: so the background fill differs too: for <c>pf32bit</c> it writes into the DIB directly, and
///   otherwise it paints with <c>Canvas.FillRect</c>.</para>
/// </remarks>
procedure RasterizeGraphicTo(ABitmap: TBitmap; AGraphic: TGraphic; ABackColor: TColor);

implementation

{$REGION 'uses'}
uses
  System.Math;
{$ENDREGION}

procedure FillBitmap32(ABitmap: TBitmap; AColor: TColor; AOpaque: Boolean);
begin
  if not Assigned(ABitmap) or (ABitmap.PixelFormat <> pf32bit) then
  begin
    Exit;
  end;

  if (ABitmap.Width <= 0) or (ABitmap.Height <= 0) then
  begin
    Exit;
  end;

  var LRgb := ColorToRGB(AColor);
  var LFill := (Cardinal(GetRValue(LRgb)) shl 16) or
    (Cardinal(GetGValue(LRgb)) shl 8) or Cardinal(GetBValue(LRgb));
  if AOpaque then
  begin
    LFill := LFill or $FF000000;
  end;

  for var Y := 0 to ABitmap.Height - 1 do
  begin
    var LRow := PCardinal(ABitmap.ScanLine[Y]);
    for var X := 0 to ABitmap.Width - 1 do
    begin
      LRow^ := LFill;
      Inc(LRow);
    end;
  end;
end;

procedure RasterizeGraphicTo(ABitmap: TBitmap; AGraphic: TGraphic; ABackColor: TColor);
begin
  if not Assigned(ABitmap) or (ABitmap.Width <= 0) or (ABitmap.Height <= 0) then
  begin
    Exit;
  end;

  var LDest := Rect(0, 0, ABitmap.Width, ABitmap.Height);

  if ABitmap.PixelFormat = pf32bit then
  begin
    FillBitmap32(ABitmap, ABackColor);
  end
  else
  begin
    ABitmap.Canvas.Brush.Color := ABackColor;
    ABitmap.Canvas.Brush.Style := bsSolid;
    ABitmap.Canvas.FillRect(LDest);
  end;

  if not Assigned(AGraphic) or AGraphic.Empty then
  begin
    Exit;
  end;

  { 주의: 여기가 이 유닛이 존재하는 이유다 — 이 한 줄만은 D2D 로 옮길 수 없다.
    유닛 머리 주석 참조. }
  ABitmap.Canvas.Lock;
  try
    if (AGraphic.Width = ABitmap.Width) and (AGraphic.Height = ABitmap.Height) then
    begin
      ABitmap.Canvas.Draw(0, 0, AGraphic);
    end
    else
    begin
      ABitmap.Canvas.StretchDraw(LDest, AGraphic);
    end;
  finally
    ABitmap.Canvas.Unlock;
  end;
end;

function RasterizeGraphic(AGraphic: TGraphic; AWidth, AHeight: Integer;
  ABackColor: TColor): TBitmap;
begin
  Result := nil;
  if not Assigned(AGraphic) or AGraphic.Empty then
  begin
    Exit;
  end;

  Result := TBitmap.Create;
  try
    Result.PixelFormat := pf32bit;
    Result.SetSize(Max(1, AWidth), Max(1, AHeight));
    RasterizeGraphicTo(Result, AGraphic, ABackColor);
  except
    FreeAndNil(Result);
    raise;
  end;
end;

end.
