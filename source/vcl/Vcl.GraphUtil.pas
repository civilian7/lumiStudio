unit Vcl.GraphUtil;

{ Of Delphi's Vcl.GraphUtil, what is here: GradientFillCanvas, ColorToWebColorName. }

interface

{$REGION 'uses'}
uses
  System.Types,
  System.UITypes,
  Vcl.Graphics;
{$ENDREGION}

{ ARect filled from AStartColor to AEndColor: from the left to the right (gdHorizontal), or from the top down }
procedure GradientFillCanvas(const ACanvas: TCanvas; const AStartColor, AEndColor: TColor; const ARect: TRect;
  const Direction: TGradientDirection);

{ The name of a web color ('clWebSnow'), or #RRGGBB for a color that has none. A system color gives what it is now;
  the two colors of two names are clWebCyan and clWebMagenta }
function ColorToWebColorName(Color: TColor): string;

implementation

{$REGION 'uses'}
uses
  Winapi.Windows,
  System.SysUtils,
  System.Classes,
  System.UIConsts;
{$ENDREGION}

type
  TDrawnCanvas = class(TCanvas);

procedure GradientFillCanvas(const ACanvas: TCanvas; const AStartColor, AEndColor: TColor; const ARect: TRect;
  const Direction: TGradientDirection);

  function Corner(X, Y: Integer; AColor: TColor): TTriVertex;
  begin
    var Rgb := Cardinal(ColorToRGB(AColor));
    Result := Default(TTriVertex);
    Result.x := X;
    Result.y := Y;
    { 16 bits each }
    Result.Red := GetRValue(Rgb) shl 8;
    Result.Green := GetGValue(Rgb) shl 8;
    Result.Blue := GetBValue(Rgb) shl 8;
  end;

var
  Corners: array[0..1] of TTriVertex;
  Mesh: TGradientRect;
begin
  if (ARect.Right <= ARect.Left) or (ARect.Bottom <= ARect.Top) then
    Exit;
  Corners[0] := Corner(ARect.Left, ARect.Top, AStartColor);
  Corners[1] := Corner(ARect.Right, ARect.Bottom, AEndColor);
  Mesh.UpperLeft := 0;
  Mesh.LowerRight := 1;
  GradientFill(ACanvas.Handle, @Corners[0], 2, @Mesh, 1,
    if Direction = gdHorizontal then GRADIENT_FILL_RECT_H else GRADIENT_FILL_RECT_V);
  TDrawnCanvas(ACanvas).Changed;
end;

function ColorToWebColorName(Color: TColor): string;
begin
  var Shown := ColorToRGB(Color);
  for var Known in WebColorNames do
    if Known.Value = Shown then
      Exit(Known.Name);

  Result := Format('#%.2X%.2X%.2X', [GetRValue(Shown), GetGValue(Shown), GetBValue(Shown)]);
end;

end.
