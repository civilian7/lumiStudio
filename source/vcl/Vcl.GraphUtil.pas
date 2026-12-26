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
  Vcl.Color;
{$ENDREGION}

type
  TDrawnCanvas = class(TCanvas);

const
  WebColorNames: array[0..137] of TIdentMapEntry = (
    (Value: clWebSnow; Name: 'clWebSnow'),
    (Value: clWebFloralWhite; Name: 'clWebFloralWhite'),
    (Value: clWebLavenderBlush; Name: 'clWebLavenderBlush'),
    (Value: clWebOldLace; Name: 'clWebOldLace'),
    (Value: clWebIvory; Name: 'clWebIvory'),
    (Value: clWebCornSilk; Name: 'clWebCornSilk'),
    (Value: clWebBeige; Name: 'clWebBeige'),
    (Value: clWebAntiqueWhite; Name: 'clWebAntiqueWhite'),
    (Value: clWebWheat; Name: 'clWebWheat'),
    (Value: clWebAliceBlue; Name: 'clWebAliceBlue'),
    (Value: clWebGhostWhite; Name: 'clWebGhostWhite'),
    (Value: clWebLavender; Name: 'clWebLavender'),
    (Value: clWebSeashell; Name: 'clWebSeashell'),
    (Value: clWebLightYellow; Name: 'clWebLightYellow'),
    (Value: clWebPapayaWhip; Name: 'clWebPapayaWhip'),
    (Value: clWebNavajoWhite; Name: 'clWebNavajoWhite'),
    (Value: clWebMoccasin; Name: 'clWebMoccasin'),
    (Value: clWebBurlywood; Name: 'clWebBurlywood'),
    (Value: clWebAzure; Name: 'clWebAzure'),
    (Value: clWebMintcream; Name: 'clWebMintcream'),
    (Value: clWebHoneydew; Name: 'clWebHoneydew'),
    (Value: clWebLinen; Name: 'clWebLinen'),
    (Value: clWebLemonChiffon; Name: 'clWebLemonChiffon'),
    (Value: clWebBlanchedAlmond; Name: 'clWebBlanchedAlmond'),
    (Value: clWebBisque; Name: 'clWebBisque'),
    (Value: clWebPeachPuff; Name: 'clWebPeachPuff'),
    (Value: clWebTan; Name: 'clWebTan'),
    (Value: clWebYellow; Name: 'clWebYellow'),
    (Value: clWebDarkOrange; Name: 'clWebDarkOrange'),
    (Value: clWebRed; Name: 'clWebRed'),
    (Value: clWebDarkRed; Name: 'clWebDarkRed'),
    (Value: clWebMaroon; Name: 'clWebMaroon'),
    (Value: clWebIndianRed; Name: 'clWebIndianRed'),
    (Value: clWebSalmon; Name: 'clWebSalmon'),
    (Value: clWebCoral; Name: 'clWebCoral'),
    (Value: clWebGold; Name: 'clWebGold'),
    (Value: clWebTomato; Name: 'clWebTomato'),
    (Value: clWebCrimson; Name: 'clWebCrimson'),
    (Value: clWebBrown; Name: 'clWebBrown'),
    (Value: clWebChocolate; Name: 'clWebChocolate'),
    (Value: clWebSandyBrown; Name: 'clWebSandyBrown'),
    (Value: clWebLightSalmon; Name: 'clWebLightSalmon'),
    (Value: clWebLightCoral; Name: 'clWebLightCoral'),
    (Value: clWebOrange; Name: 'clWebOrange'),
    (Value: clWebOrangeRed; Name: 'clWebOrangeRed'),
    (Value: clWebFirebrick; Name: 'clWebFirebrick'),
    (Value: clWebSaddleBrown; Name: 'clWebSaddleBrown'),
    (Value: clWebSienna; Name: 'clWebSienna'),
    (Value: clWebPeru; Name: 'clWebPeru'),
    (Value: clWebDarkSalmon; Name: 'clWebDarkSalmon'),
    (Value: clWebRosyBrown; Name: 'clWebRosyBrown'),
    (Value: clWebPaleGoldenrod; Name: 'clWebPaleGoldenrod'),
    (Value: clWebLightGoldenrodYellow; Name: 'clWebLightGoldenrodYellow'),
    (Value: clWebOlive; Name: 'clWebOlive'),
    (Value: clWebForestGreen; Name: 'clWebForestGreen'),
    (Value: clWebGreenYellow; Name: 'clWebGreenYellow'),
    (Value: clWebChartreuse; Name: 'clWebChartreuse'),
    (Value: clWebLightGreen; Name: 'clWebLightGreen'),
    (Value: clWebAquamarine; Name: 'clWebAquamarine'),
    (Value: clWebSeaGreen; Name: 'clWebSeaGreen'),
    (Value: clWebGoldenRod; Name: 'clWebGoldenRod'),
    (Value: clWebKhaki; Name: 'clWebKhaki'),
    (Value: clWebOliveDrab; Name: 'clWebOliveDrab'),
    (Value: clWebGreen; Name: 'clWebGreen'),
    (Value: clWebYellowGreen; Name: 'clWebYellowGreen'),
    (Value: clWebLawnGreen; Name: 'clWebLawnGreen'),
    (Value: clWebPaleGreen; Name: 'clWebPaleGreen'),
    (Value: clWebMediumAquamarine; Name: 'clWebMediumAquamarine'),
    (Value: clWebMediumSeaGreen; Name: 'clWebMediumSeaGreen'),
    (Value: clWebDarkGoldenRod; Name: 'clWebDarkGoldenRod'),
    (Value: clWebDarkKhaki; Name: 'clWebDarkKhaki'),
    (Value: clWebDarkOliveGreen; Name: 'clWebDarkOliveGreen'),
    (Value: clWebDarkgreen; Name: 'clWebDarkgreen'),
    (Value: clWebLimeGreen; Name: 'clWebLimeGreen'),
    (Value: clWebLime; Name: 'clWebLime'),
    (Value: clWebSpringGreen; Name: 'clWebSpringGreen'),
    (Value: clWebMediumSpringGreen; Name: 'clWebMediumSpringGreen'),
    (Value: clWebDarkSeaGreen; Name: 'clWebDarkSeaGreen'),
    (Value: clWebLightSeaGreen; Name: 'clWebLightSeaGreen'),
    (Value: clWebPaleTurquoise; Name: 'clWebPaleTurquoise'),
    (Value: clWebLightCyan; Name: 'clWebLightCyan'),
    (Value: clWebLightBlue; Name: 'clWebLightBlue'),
    (Value: clWebLightSkyBlue; Name: 'clWebLightSkyBlue'),
    (Value: clWebCornFlowerBlue; Name: 'clWebCornFlowerBlue'),
    (Value: clWebDarkBlue; Name: 'clWebDarkBlue'),
    (Value: clWebIndigo; Name: 'clWebIndigo'),
    (Value: clWebMediumTurquoise; Name: 'clWebMediumTurquoise'),
    (Value: clWebTurquoise; Name: 'clWebTurquoise'),
    (Value: clWebCyan; Name: 'clWebCyan'),
    (Value: clWebPowderBlue; Name: 'clWebPowderBlue'),
    (Value: clWebSkyBlue; Name: 'clWebSkyBlue'),
    (Value: clWebRoyalBlue; Name: 'clWebRoyalBlue'),
    (Value: clWebMediumBlue; Name: 'clWebMediumBlue'),
    (Value: clWebMidnightBlue; Name: 'clWebMidnightBlue'),
    (Value: clWebDarkTurquoise; Name: 'clWebDarkTurquoise'),
    (Value: clWebCadetBlue; Name: 'clWebCadetBlue'),
    (Value: clWebDarkCyan; Name: 'clWebDarkCyan'),
    (Value: clWebTeal; Name: 'clWebTeal'),
    (Value: clWebDeepskyBlue; Name: 'clWebDeepskyBlue'),
    (Value: clWebDodgerBlue; Name: 'clWebDodgerBlue'),
    (Value: clWebBlue; Name: 'clWebBlue'),
    (Value: clWebNavy; Name: 'clWebNavy'),
    (Value: clWebDarkViolet; Name: 'clWebDarkViolet'),
    (Value: clWebDarkOrchid; Name: 'clWebDarkOrchid'),
    (Value: clWebMagenta; Name: 'clWebMagenta'),
    (Value: clWebDarkMagenta; Name: 'clWebDarkMagenta'),
    (Value: clWebMediumVioletRed; Name: 'clWebMediumVioletRed'),
    (Value: clWebPaleVioletRed; Name: 'clWebPaleVioletRed'),
    (Value: clWebBlueViolet; Name: 'clWebBlueViolet'),
    (Value: clWebMediumOrchid; Name: 'clWebMediumOrchid'),
    (Value: clWebMediumPurple; Name: 'clWebMediumPurple'),
    (Value: clWebPurple; Name: 'clWebPurple'),
    (Value: clWebDeepPink; Name: 'clWebDeepPink'),
    (Value: clWebLightPink; Name: 'clWebLightPink'),
    (Value: clWebViolet; Name: 'clWebViolet'),
    (Value: clWebOrchid; Name: 'clWebOrchid'),
    (Value: clWebPlum; Name: 'clWebPlum'),
    (Value: clWebThistle; Name: 'clWebThistle'),
    (Value: clWebHotPink; Name: 'clWebHotPink'),
    (Value: clWebPink; Name: 'clWebPink'),
    (Value: clWebLightSteelBlue; Name: 'clWebLightSteelBlue'),
    (Value: clWebMediumSlateBlue; Name: 'clWebMediumSlateBlue'),
    (Value: clWebLightSlateGray; Name: 'clWebLightSlateGray'),
    (Value: clWebWhite; Name: 'clWebWhite'),
    (Value: clWebLightgrey; Name: 'clWebLightgrey'),
    (Value: clWebGray; Name: 'clWebGray'),
    (Value: clWebSteelBlue; Name: 'clWebSteelBlue'),
    (Value: clWebSlateBlue; Name: 'clWebSlateBlue'),
    (Value: clWebSlateGray; Name: 'clWebSlateGray'),
    (Value: clWebWhiteSmoke; Name: 'clWebWhiteSmoke'),
    (Value: clWebSilver; Name: 'clWebSilver'),
    (Value: clWebDimGray; Name: 'clWebDimGray'),
    (Value: clWebMistyRose; Name: 'clWebMistyRose'),
    (Value: clWebDarkSlateBlue; Name: 'clWebDarkSlateBlue'),
    (Value: clWebDarkSlategray; Name: 'clWebDarkSlategray'),
    (Value: clWebGainsboro; Name: 'clWebGainsboro'),
    (Value: clWebDarkGray; Name: 'clWebDarkGray'),
    (Value: clWebBlack; Name: 'clWebBlack')
  );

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
