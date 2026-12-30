/// <summary>
///   The single source of color. Gathers what is needed to handle <c>TColor</c> without <c>Vcl.Graphics</c>:
///   the <c>clXxx</c> constants, <c>ColorToRGB</c>, web notation conversion, blending, and a <c>TColor</c> helper.
/// </summary>
/// <remarks>
///   Warning: add new color utilities here. Declaring another record helper for <c>TColor</c> in another unit breaks
///   code that uses both (a type can have only one helper in scope).
///   <para>Font, pen and brush types are in <c>Vcl.UITypes</c>, and the color type of the D2D canvas is
///   <c>TColorArgb</c> of <c>Vcl.Canvas</c>.</para>
/// </remarks>
unit Vcl.Color;

interface

{$REGION 'uses'}
uses
  System.Math,
  System.SysUtils,
  System.UITypes,
  System.UIConsts,
  Winapi.Windows;
{$ENDREGION}

{$REGION 'VCL 색 상수'}
// Replaces the clXxx of Vcl.Graphics. All values come from TColorRec of System.UITypes, so not one color is
// hard-coded here: if the RTL changes a value, this changes with it.
const
  // System colors: the actual RGB must be resolved with ColorToRGB (GetSysColor).
  clSystemColor             = TColorRec.SystemColor;
  clScrollBar               = TColorRec.SysScrollBar;
  clBackground              = TColorRec.SysBackground;
  clActiveCaption           = TColorRec.SysActiveCaption;
  clInactiveCaption         = TColorRec.SysInactiveCaption;
  clMenu                    = TColorRec.SysMenu;
  clWindow                  = TColorRec.SysWindow;
  clWindowFrame             = TColorRec.SysWindowFrame;
  clMenuText                = TColorRec.SysMenuText;
  clWindowText              = TColorRec.SysWindowText;
  clCaptionText             = TColorRec.SysCaptionText;
  clActiveBorder            = TColorRec.SysActiveBorder;
  clInactiveBorder          = TColorRec.SysInactiveBorder;
  clAppWorkSpace            = TColorRec.SysAppWorkSpace;
  clHighlight               = TColorRec.SysHighlight;
  clHighlightText           = TColorRec.SysHighlightText;
  clBtnFace                 = TColorRec.SysBtnFace;
  clBtnShadow               = TColorRec.SysBtnShadow;
  clGrayText                = TColorRec.SysGrayText;
  clBtnText                 = TColorRec.SysBtnText;
  clInactiveCaptionText     = TColorRec.SysInactiveCaptionText;
  clBtnHighlight            = TColorRec.SysBtnHighlight;
  cl3DDkShadow              = TColorRec.Sys3DDkShadow;
  cl3DLight                 = TColorRec.Sys3DLight;
  clInfoText                = TColorRec.SysInfoText;
  clInfoBk                  = TColorRec.SysInfoBk;
  clHotLight                = TColorRec.SysHotLight;
  clGradientActiveCaption   = TColorRec.SysGradientActiveCaption;
  clGradientInactiveCaption = TColorRec.SysGradientInactiveCaption;
  clMenuHighlight           = TColorRec.SysMenuHighlight;
  clMenuBar                 = TColorRec.SysMenuBar;
  clNone                    = TColorRec.SysNone;
  clDefault                 = TColorRec.SysDefault;

  // Basic colors
  clBlack      = TColorRec.Black;
  clMaroon     = TColorRec.Maroon;
  clGreen      = TColorRec.Green;
  clOlive      = TColorRec.Olive;
  clNavy       = TColorRec.Navy;
  clPurple     = TColorRec.Purple;
  clTeal       = TColorRec.Teal;
  clGray       = TColorRec.Gray;
  clSilver     = TColorRec.Silver;
  clRed        = TColorRec.Red;
  clLime       = TColorRec.Lime;
  clYellow     = TColorRec.Yellow;
  clBlue       = TColorRec.Blue;
  clFuchsia    = TColorRec.Fuchsia;
  clAqua       = TColorRec.Aqua;
  clLtGray     = TColorRec.LtGray;
  clDkGray     = TColorRec.DkGray;
  clWhite      = TColorRec.White;
  clMoneyGreen = TColorRec.MoneyGreen;
  clSkyBlue    = TColorRec.LegacySkyBlue;
  clCream      = TColorRec.Cream;
  clMedGray    = TColorRec.MedGray;

  // Web colors (CSS names)
  clWebSnow                 = TColorRec.Snow;
  clWebFloralWhite          = TColorRec.FloralWhite;
  clWebLavenderBlush        = TColorRec.LavenderBlush;
  clWebOldLace              = TColorRec.OldLace;
  clWebIvory                = TColorRec.Ivory;
  clWebCornSilk             = TColorRec.CornSilk;
  clWebBeige                = TColorRec.Beige;
  clWebAntiqueWhite         = TColorRec.AntiqueWhite;
  clWebWheat                = TColorRec.Wheat;
  clWebAliceBlue            = TColorRec.AliceBlue;
  clWebGhostWhite           = TColorRec.GhostWhite;
  clWebLavender             = TColorRec.Lavender;
  clWebSeashell             = TColorRec.Seashell;
  clWebLightYellow          = TColorRec.LightYellow;
  clWebPapayaWhip           = TColorRec.PapayaWhip;
  clWebNavajoWhite          = TColorRec.NavajoWhite;
  clWebMoccasin             = TColorRec.Moccasin;
  clWebBurlywood            = TColorRec.Burlywood;
  clWebAzure                = TColorRec.Azure;
  clWebMintcream            = TColorRec.Mintcream;
  clWebHoneydew             = TColorRec.Honeydew;
  clWebLinen                = TColorRec.Linen;
  clWebLemonChiffon         = TColorRec.LemonChiffon;
  clWebBlanchedAlmond       = TColorRec.BlanchedAlmond;
  clWebBisque               = TColorRec.Bisque;
  clWebPeachPuff            = TColorRec.PeachPuff;
  clWebTan                  = TColorRec.Tan;
  clWebYellow               = TColorRec.Yellow;
  clWebDarkOrange           = TColorRec.DarkOrange;
  clWebRed                  = TColorRec.Red;
  clWebDarkRed              = TColorRec.DarkRed;
  clWebMaroon               = TColorRec.Maroon;
  clWebIndianRed            = TColorRec.IndianRed;
  clWebSalmon               = TColorRec.Salmon;
  clWebCoral                = TColorRec.Coral;
  clWebGold                 = TColorRec.Gold;
  clWebTomato               = TColorRec.Tomato;
  clWebCrimson              = TColorRec.Crimson;
  clWebBrown                = TColorRec.Brown;
  clWebChocolate            = TColorRec.Chocolate;
  clWebSandyBrown           = TColorRec.SandyBrown;
  clWebLightSalmon          = TColorRec.LightSalmon;
  clWebLightCoral           = TColorRec.LightCoral;
  clWebOrange               = TColorRec.Orange;
  clWebOrangeRed            = TColorRec.OrangeRed;
  clWebFirebrick            = TColorRec.Firebrick;
  clWebSaddleBrown          = TColorRec.SaddleBrown;
  clWebSienna               = TColorRec.Sienna;
  clWebPeru                 = TColorRec.Peru;
  clWebDarkSalmon           = TColorRec.DarkSalmon;
  clWebRosyBrown            = TColorRec.RosyBrown;
  clWebPaleGoldenrod        = TColorRec.PaleGoldenrod;
  clWebLightGoldenrodYellow = TColorRec.LightGoldenrodYellow;
  clWebOlive                = TColorRec.Olive;
  clWebForestGreen          = TColorRec.ForestGreen;
  clWebGreenYellow          = TColorRec.GreenYellow;
  clWebChartreuse           = TColorRec.Chartreuse;
  clWebLightGreen           = TColorRec.LightGreen;
  clWebAquamarine           = TColorRec.Aquamarine;
  clWebSeaGreen             = TColorRec.SeaGreen;
  clWebGoldenRod            = TColorRec.GoldenRod;
  clWebKhaki                = TColorRec.Khaki;
  clWebOliveDrab            = TColorRec.OliveDrab;
  clWebGreen                = TColorRec.Green;
  clWebYellowGreen          = TColorRec.YellowGreen;
  clWebLawnGreen            = TColorRec.LawnGreen;
  clWebPaleGreen            = TColorRec.PaleGreen;
  clWebMediumAquamarine     = TColorRec.MediumAquamarine;
  clWebMediumSeaGreen       = TColorRec.MediumSeaGreen;
  clWebDarkGoldenRod        = TColorRec.DarkGoldenRod;
  clWebDarkKhaki            = TColorRec.DarkKhaki;
  clWebDarkOliveGreen       = TColorRec.DarkOliveGreen;
  clWebDarkgreen            = TColorRec.Darkgreen;
  clWebLimeGreen            = TColorRec.LimeGreen;
  clWebLime                 = TColorRec.Lime;
  clWebSpringGreen          = TColorRec.SpringGreen;
  clWebMediumSpringGreen    = TColorRec.MediumSpringGreen;
  clWebDarkSeaGreen         = TColorRec.DarkSeaGreen;
  clWebLightSeaGreen        = TColorRec.LightSeaGreen;
  clWebPaleTurquoise        = TColorRec.PaleTurquoise;
  clWebLightCyan            = TColorRec.LightCyan;
  clWebLightBlue            = TColorRec.LightBlue;
  clWebLightSkyBlue         = TColorRec.LightSkyBlue;
  clWebCornFlowerBlue       = TColorRec.CornFlowerBlue;
  clWebDarkBlue             = TColorRec.DarkBlue;
  clWebIndigo               = TColorRec.Indigo;
  clWebMediumTurquoise      = TColorRec.MediumTurquoise;
  clWebTurquoise            = TColorRec.Turquoise;
  clWebCyan                 = TColorRec.Cyan;
  clWebAqua                 = TColorRec.Aqua;
  clWebPowderBlue           = TColorRec.PowderBlue;
  clWebSkyBlue              = TColorRec.SkyBlue;
  clWebRoyalBlue            = TColorRec.RoyalBlue;
  clWebMediumBlue           = TColorRec.MediumBlue;
  clWebMidnightBlue         = TColorRec.MidnightBlue;
  clWebDarkTurquoise        = TColorRec.DarkTurquoise;
  clWebCadetBlue            = TColorRec.CadetBlue;
  clWebDarkCyan             = TColorRec.DarkCyan;
  clWebTeal                 = TColorRec.Teal;
  clWebDeepskyBlue          = TColorRec.DeepskyBlue;
  clWebDodgerBlue           = TColorRec.DodgerBlue;
  clWebBlue                 = TColorRec.Blue;
  clWebNavy                 = TColorRec.Navy;
  clWebDarkViolet           = TColorRec.DarkViolet;
  clWebDarkOrchid           = TColorRec.DarkOrchid;
  clWebMagenta              = TColorRec.Magenta;
  clWebFuchsia              = TColorRec.Fuchsia;
  clWebDarkMagenta          = TColorRec.DarkMagenta;
  clWebMediumVioletRed      = TColorRec.MediumVioletRed;
  clWebPaleVioletRed        = TColorRec.PaleVioletRed;
  clWebBlueViolet           = TColorRec.BlueViolet;
  clWebMediumOrchid         = TColorRec.MediumOrchid;
  clWebMediumPurple         = TColorRec.MediumPurple;
  clWebPurple               = TColorRec.Purple;
  clWebDeepPink             = TColorRec.DeepPink;
  clWebLightPink            = TColorRec.LightPink;
  clWebViolet               = TColorRec.Violet;
  clWebOrchid               = TColorRec.Orchid;
  clWebPlum                 = TColorRec.Plum;
  clWebThistle              = TColorRec.Thistle;
  clWebHotPink              = TColorRec.HotPink;
  clWebPink                 = TColorRec.Pink;
  clWebLightSteelBlue       = TColorRec.LightSteelBlue;
  clWebMediumSlateBlue      = TColorRec.MediumSlateBlue;
  clWebLightSlateGray       = TColorRec.LightSlateGray;
  clWebWhite                = TColorRec.White;
  clWebLightgrey            = TColorRec.Lightgrey;
  clWebGray                 = TColorRec.Gray;
  clWebSteelBlue            = TColorRec.SteelBlue;
  clWebSlateBlue            = TColorRec.SlateBlue;
  clWebSlateGray            = TColorRec.SlateGray;
  clWebWhiteSmoke           = TColorRec.WhiteSmoke;
  clWebSilver               = TColorRec.Silver;
  clWebDimGray              = TColorRec.DimGray;
  clWebMistyRose            = TColorRec.MistyRose;
  clWebDarkSlateBlue        = TColorRec.DarkSlateBlue;
  clWebDarkSlategray        = TColorRec.DarkSlategray;
  clWebGainsboro            = TColorRec.Gainsboro;
  clWebDarkGray             = TColorRec.DarkGray;
  clWebBlack                = TColorRec.Black;
{$ENDREGION}

type
  /// <summary>Re-opens the RTL's <c>TColor</c> here.</summary>
  /// <remarks>
  ///   Delphi's uses is not transitive, so without this a consumer would have to list both <c>Vcl.Color</c> and
  ///   <c>System.UITypes</c>. Being an alias, it is exactly the same as the RTL type.
  /// </remarks>
  TColor = System.UITypes.TColor;

  /// <summary>
  ///   <c>TColor</c> extension helper. Add all new TColor utilities here.
  /// </summary>
  TColorHelper = record helper for TColor
  public
    /// <summary>
    ///   Brightness adjustment (adds or subtracts ADelta on the R/G/B channels, clamped to [0,255]).
    ///     ADelta &gt; 0 lighter, &lt; 0 darker.
    /// </summary>
    function AdjustBrightness(ADelta: Integer): TColor;

    /// <summary>The color moved from this color toward <paramref name="ATo"/> by <paramref name="AT"/>.</summary>
    /// <param name="ATo">Color to mix with.</param>
    /// <param name="AT">0 gives itself, 1 the other color. Out of range is cut to the ends.</param>
    /// <returns>Linearly interpolated color.</returns>
    function Blend(ATo: TColor; AT: Single): TColor;

    /// <summary>
    ///   Background color of a small surface laid on a background (key cap, code background). On a light background
    ///   it moves darker and on a dark background lighter by ADelta.
    /// </summary>
    /// <param name="ADelta">Brightness to move. The default is 22.</param>
    /// <returns>A color slightly distinct from the background.</returns>
    /// <remarks>
    ///   Warning: the background decides which way to move. A fixed color shows only in light or only in dark: after
    ///   changing the theme the surface is buried in the background and seems to disappear.
    /// </remarks>
    function SubtleContrast(ADelta: Integer = 22): TColor;

    /// <summary>Converts to web notation <c>#rrggbb</c>. System colors are resolved to the actual RGB.</summary>
    /// <returns>A 7-character hex string starting with <c>#</c>.</returns>
    function ToWebHex: string;
  end;

  /// <summary>
  ///   Grey palette
  /// </summary>
  TGrey = class
  public
    const G02=$050505; G04=$0A0A0A; G06=$0F0F0F; G08=$141414; G10=$1A1A1A;
    const G12=$1F1F1F; G14=$242424; G16=$292929; G18=$2E2E2E; G20=$333333;
    const G22=$383838; G24=$3D3D3D; G26=$424242; G28=$474747; G30=$4D4D4D;
    const G32=$525252; G34=$575757; G36=$5C5C5C; G38=$616161; G40=$666666;
    const G42=$6B6B6B; G44=$707070; G46=$757575; G48=$7A7A7A; G50=$808080;
    const G52=$858585; G54=$8A8A8A; G56=$8F8F8F; G58=$949494; G60=$999999;
    const G62=$9E9E9E; G64=$A3A3A3; G66=$A8A8A8; G68=$ADADAD; G70=$B3B3B3;
    const G72=$B8B8B8; G74=$BDBDBD; G76=$C2C2C2; G78=$C7C7C7; G80=$CCCCCC;
    const G82=$D1D1D1; G84=$D6D6D6; G86=$DBDBDB; G88=$E0E0E0; G90=$E6E6E6;
    const G92=$EBEBEB; G94=$F0F0F0; G96=$F5F5F5; G98=$FAFAFA; G99=$FCFCFC;
  end;

{$REGION '색 유틸'}
/// <summary>Resolves a system color to the actual RGB. Positive colors are returned as they are.</summary>
/// <param name="AColor">VCL color. A negative value is a system color.</param>
/// <returns>Actual RGB value in $00BBGGRR form.</returns>
/// <remarks>
///   Warning: always go through this before splitting a color into bytes. System colors such as <c>clWindow</c> are
///   negative with a <c>GetSysColor</c> index in the low byte, so splitting them into R/G/B as they are silently
///   gives the wrong color: it compiles and shows only on screen.
/// </remarks>
function ColorToRGB(AColor: TColor): Longint;

/// <summary>Converts a <c>TColor</c> to a name (<c>'clRed'</c>) or a hex string.</summary>
/// <param name="AColor">Color to convert.</param>
/// <returns>The name if there is one, otherwise a hex string.</returns>
/// <remarks>The implementation is the RTL's (<c>System.UIConsts</c>). Re-opened here to handle colors in one place.
/// </remarks>
function ColorToString(AColor: TColor): string;

/// <summary>Linearly interpolates two colors.</summary>
/// <param name="AFrom">Start color.</param>
/// <param name="ATo">End color.</param>
/// <param name="AT">0 gives <paramref name="AFrom"/>, 1 gives <paramref name="ATo"/>.</param>
/// <returns>Mixed color.</returns>
function BlendColor(AFrom, ATo: TColor; AT: Single): TColor;

/// <summary>Converts a color name or hex string to a <c>TColor</c>.</summary>
/// <param name="AName">A name such as <c>'clRed'</c> or a hex string.</param>
/// <returns>Converted color. <c>clBlack</c> if it cannot be interpreted.</returns>
function StringToColor(const AName: string): TColor;

/// <summary>Converts a <c>TColor</c> to web notation <c>#rrggbb</c>.</summary>
/// <param name="AColor">Color to convert. System colors are accepted too.</param>
/// <returns>A 7-character string starting with <c>#</c>.</returns>
function TColorToWebHex(AColor: TColor): string;

/// <summary>Tries to interpret a color name. Raises no exception on failure.</summary>
/// <param name="AName">String to interpret.</param>
/// <param name="AColor">Filled only on success.</param>
/// <returns>True if interpretation succeeded.</returns>
function TryStringToColor(const AName: string; var AColor: TColor): Boolean;

/// <summary>Converts web notation <c>#rrggbb</c> to a <c>TColor</c>.</summary>
/// <param name="AHex"><c>#</c> is optional. Anything but 6 digits counts as failure.</param>
/// <returns>Converted color. If the format is wrong, <c>clFuchsia</c> is returned so that it stands out.</returns>
function WebHexToTColor(const AHex: string): TColor;
{$ENDREGION}

implementation

{$REGION '색 유틸'}

function ColorToRGB(AColor: TColor): Longint;
begin
  if AColor < 0 then
  begin
    Result := GetSysColor(AColor and $000000FF);
  end
  else
  begin
    Result := AColor;
  end;
end;

// 주의: RTL 을 전체 네임스페이스로 한정해 부른다 — 같은 이름이 이 유닛에도 있어서,
//   한정하지 않으면 자기 자신을 불러 스택이 터진다(컴파일은 통과한다).
function ColorToString(AColor: TColor): string;
begin
  Result := System.UIConsts.ColorToString(AColor);
end;

function BlendColor(AFrom, ATo: TColor; AT: Single): TColor;
begin
  if AT <= 0 then
  begin
    Exit(AFrom);
  end;

  if AT >= 1 then
  begin
    Exit(ATo);
  end;

  var LF := ColorToRGB(AFrom);
  var LT := ColorToRGB(ATo);
  var LR := Round(GetRValue(LF) + (Integer(GetRValue(LT)) - Integer(GetRValue(LF))) * AT);
  var LG := Round(GetGValue(LF) + (Integer(GetGValue(LT)) - Integer(GetGValue(LF))) * AT);
  var LB := Round(GetBValue(LF) + (Integer(GetBValue(LT)) - Integer(GetBValue(LF))) * AT);
  Result := TColor(RGB(LR, LG, LB));
end;

function StringToColor(const AName: string): TColor;
begin
  Result := System.UIConsts.StringToColor(AName);
end;

function TColorToWebHex(AColor: TColor): string;
begin
  var LRgb := Cardinal(ColorToRGB(AColor));
  Result := Format('#%.2x%.2x%.2x', [LRgb and $FF, (LRgb shr 8) and $FF, (LRgb shr 16) and $FF]);
end;

function TryStringToColor(const AName: string; var AColor: TColor): Boolean;
begin
  Result := System.UIConsts.TryStringToColor(AName, AColor);
end;

function WebHexToTColor(const AHex: string): TColor;
begin
  var LHex := AHex;
  if (Length(LHex) > 0) and (LHex[1] = '#') then
  begin
    LHex := Copy(LHex, 2, MaxInt);
  end;

  if Length(LHex) <> 6 then
  begin
    Exit(clFuchsia);
  end;

  var LR := StrToIntDef('$' + Copy(LHex, 1, 2), 0);
  var LG := StrToIntDef('$' + Copy(LHex, 3, 2), 0);
  var LB := StrToIntDef('$' + Copy(LHex, 5, 2), 0);
  Result := TColor(LR or (LG shl 8) or (LB shl 16));
end;

{$ENDREGION}

function TColorHelper.AdjustBrightness(ADelta: Integer): TColor;
begin
  var LRgb := ColorToRGB(Self);
  var R := Max(0, Min(255, Integer(GetRValue(LRgb)) + ADelta));
  var G := Max(0, Min(255, Integer(GetGValue(LRgb)) + ADelta));
  var B := Max(0, Min(255, Integer(GetBValue(LRgb)) + ADelta));
  Result := TColor(RGB(R, G, B));
end;

function TColorHelper.Blend(ATo: TColor; AT: Single): TColor;
begin
  Result := BlendColor(Self, ATo, AT);
end;

function TColorHelper.SubtleContrast(ADelta: Integer = 22): TColor;
begin
  var LRgb := ColorToRGB(Self);

  { 밝기 합 384 = 채널 평균 128. 이 위면 밝은 배경으로 보고 어둡게 내린다. }
  if Integer(GetRValue(LRgb)) + Integer(GetGValue(LRgb)) + Integer(GetBValue(LRgb)) > 384 then
  begin
    Result := TColor(LRgb).AdjustBrightness(-ADelta);
  end
  else
  begin
    Result := TColor(LRgb).AdjustBrightness(ADelta);
  end;
end;

function TColorHelper.ToWebHex: string;
begin
  Result := TColorToWebHex(Self);
end;

end.
