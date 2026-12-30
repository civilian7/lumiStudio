unit Vcl.Canvas;

interface

{$REGION 'uses'}
uses
  System.Types,
  System.Classes,
  System.UITypes,
  System.Generics.Collections,
  Vcl.Graphics;
{$ENDREGION}

type
  /// <summary>ARGB packed color, <c>$AARRGGBB</c>. Carries alpha together with the color.
  ///   It differs from the VCL <c>TColor</c> (<c>$00BBGGRR</c>, no alpha) in both byte order and the presence of
  ///   alpha: conversion must go through <see cref="ToArgb"/>.
  ///
  ///   <para>Why it is a record and not <c>type Cardinal</c>: the concrete canvas has integer and <c>TColor</c>
  ///   overloads side by side. With an alias integer type, <c>TColor</c> (= <c>Integer</c>) would silently convert
  ///   implicitly to an ARGB parameter, so in a call with <c>Single</c> coordinates the float overload would be
  ///   chosen and a VCL color such as <c>clRed</c> misread as ARGB (colors reversed and alpha 0, yet it compiles).
  ///   A record blocks that conversion path and forces going through <see cref="ToArgb"/>.</para>
  /// </summary>
  TColorArgb = record
    /// <summary>The raw packed <c>$AARRGGBB</c> value.</summary>
    Value: Cardinal;

    { ---- Creation (class function) ---- }

    /// <summary>Converts a VCL <c>TColor</c> to opaque (alpha=255) ARGB.
    ///   System colors (<c>clWindow</c> and so on) are resolved to real RGB with <c>ColorToRGB</c>, then R/B are
    ///   swapped.</summary>
    /// <param name="AColor">VCL color (including system colors).</param>
    /// <returns>ARGB color with alpha=255.</returns>
    class function FromColor(AColor: TColor): TColorArgb; static;
    /// <summary>Makes an opaque (alpha=255) color from R/G/B (each 0 to 255).</summary>
    class function FromRGB(AR, AG, AB: Byte): TColorArgb; static;
    /// <summary>Makes a color from R/G/B/A (each 0 to 255).</summary>
    class function FromRGBA(AR, AG, AB, AA: Byte): TColorArgb; static;
    /// <summary>Makes a color from A/R/G/B (each 0 to 255). The base constructor that packs the components
/// directly.</summary>
    class function FromARGB(AA, AR, AG, AB: Byte): TColorArgb; static;
    /// <summary>Wraps a raw value already packed as <c>$AARRGGBB</c> as it is.</summary>
    class function FromValue(AValue: Cardinal): TColorArgb; static;
    /// <summary>Makes a color from the HSV color space.</summary>
    /// <param name="AH">Hue 0 to 360. Out of range wraps with a period of 360.</param>
    /// <param name="ASat">Saturation 0 to 1. Clamped if out of range.</param>
    /// <param name="AV">Value 0 to 1. Clamped if out of range.</param>
    /// <param name="AAlpha">Alpha 0 to 255 (default 255).</param>
    class function FromHSV(AH, ASat, AV: Single; AAlpha: Byte = 255): TColorArgb; static;
    /// <summary>Makes a color from the HSL color space.</summary>
    /// <param name="AH">Hue 0 to 360. Out of range wraps with a period of 360.</param>
    /// <param name="ASat">Saturation 0 to 1.</param>
    /// <param name="AL">Lightness 0 to 1.</param>
    /// <param name="AAlpha">Alpha 0 to 255 (default 255).</param>
    class function FromHSL(AH, ASat, AL: Single; AAlpha: Byte = 255): TColorArgb; static;
    /// <summary>Parses a hex color string. Accepts <c>#RGB</c> / <c>#RRGGBB</c> / <c>#AARRGGBB</c> and
    ///   <c>RRGGBB</c> without <c>#</c>. 3 and 6 digits are read as opaque (alpha=255).</summary>
    /// <param name="AHex">Color string (leading <c>#</c> optional).</param>
    /// <returns>The parsed color. If the format is wrong, fully transparent (<c>Value=0</c>) is returned (no
    ///   exception is raised).</returns>
    class function FromHex(const AHex: string): TColorArgb; static;
    /// <summary>Makes a gray color (R=G=B=<c>AGray</c>).</summary>
    /// <param name="AGray">Gray value 0 to 255.</param>
    /// <param name="AAlpha">Alpha 0 to 255 (default 255).</param>
    class function FromGray(AGray: Byte; AAlpha: Byte = 255): TColorArgb; static;

    { ---- Constants ---- }

    /// <summary>Fully transparent (<c>Value=0</c>).</summary>
    class function Transparent: TColorArgb; static;
    /// <summary>Opaque white (<c>$FFFFFFFF</c>).</summary>
    class function White: TColorArgb; static;
    /// <summary>Opaque black (<c>$FF000000</c>).</summary>
    class function Black: TColorArgb; static;

    { ---- Components ---- }

    /// <summary>Alpha component (0 to 255).</summary>
    function  A: Byte;
    /// <summary>Red component (0 to 255).</summary>
    function  R: Byte;
    /// <summary>Green component (0 to 255).</summary>
    function  G: Byte;
    /// <summary>Blue component (0 to 255).</summary>
    function  B: Byte;
    /// <summary>Alpha as a real number 0.0 to 1.0.</summary>
    function  AlphaF: Single;
    /// <summary>Red as a real number 0.0 to 1.0.</summary>
    function  RedF: Single;
    /// <summary>Green as a real number 0.0 to 1.0.</summary>
    function  GreenF: Single;
    /// <summary>Blue as a real number 0.0 to 1.0.</summary>
    function  BlueF: Single;

    { ---- Conversion/output ---- }

    /// <summary>To a VCL <c>TColor</c>, dropping alpha. Use <see cref="SplitArgb"/> if alpha is needed too.</summary>
    function  ToColor: TColor;
    /// <summary>Outputs as a hex string.</summary>
    /// <param name="AWithAlpha">True gives <c>#AARRGGBB</c> (8 digits), False <c>#RRGGBB</c> (6 digits, alpha
    ///   omitted).</param>
    function  ToHex(AWithAlpha: Boolean = False): string;
    /// <summary>Splits into HSV components.</summary>
    /// <param name="AH">Hue 0 to 360.</param>
    /// <param name="ASat">Saturation 0 to 1.</param>
    /// <param name="AV">Value 0 to 1.</param>
    procedure ToHSV(out AH, ASat, AV: Single);
    /// <summary>Splits into HSL components.</summary>
    /// <param name="AH">Hue 0 to 360.</param>
    /// <param name="ASat">Saturation 0 to 1.</param>
    /// <param name="AL">Lightness 0 to 1.</param>
    procedure ToHSL(out AH, ASat, AL: Single);

    { ---- Manipulation (returns TColorArgb) ---- }

    /// <summary>The color with only alpha replaced by <c>AAlpha</c> (0 to 255).</summary>
    function  WithAlpha(AAlpha: Byte): TColorArgb;
    /// <summary>The color with only alpha replaced by <c>AAlpha</c> (0.0 to 1.0).</summary>
    function  WithAlphaF(AAlpha: Single): TColorArgb;
    /// <summary>The color with the given opacity (0.0 to 1.0). The same as <see cref="WithAlphaF"/>.</summary>
    function  WithOpacity(AOpacity: Single): TColorArgb;
    /// <summary>The color with only the red component replaced.</summary>
    function  WithRed(AValue: Byte): TColorArgb;
    /// <summary>The color with only the green component replaced.</summary>
    function  WithGreen(AValue: Byte): TColorArgb;
    /// <summary>The color with only the blue component replaced.</summary>
    function  WithBlue(AValue: Byte): TColorArgb;
    /// <summary>The color with HSL lightness raised by <c>AAmount</c> (0 to 1) (hue, saturation and alpha
/// kept).</summary>
    function  Lighten(AAmount: Single): TColorArgb;
    /// <summary>The color with HSL lightness lowered by <c>AAmount</c> (0 to 1) (hue, saturation and alpha
/// kept).</summary>
    function  Darken(AAmount: Single): TColorArgb;
    /// <summary>The color with HSL saturation raised by <c>AAmount</c> (0 to 1).</summary>
    function  Saturate(AAmount: Single): TColorArgb;
    /// <summary>The color with HSL saturation lowered by <c>AAmount</c> (0 to 1).</summary>
    function  Desaturate(AAmount: Single): TColorArgb;
    /// <summary>The color converted to luminance-based grayscale (alpha kept).</summary>
    function  Grayscale: TColorArgb;
    /// <summary>The color with RGB inverted (alpha kept).</summary>
    function  Invert: TColorArgb;
    /// <summary>Premultiplied color with RGB multiplied by alpha (the alpha value is kept).</summary>
    function  Premultiply: TColorArgb;

    { ---- Blending ---- }

    /// <summary>Linearly interpolates with another color (all components and alpha).</summary>
    /// <param name="AOther">Target color.</param>
    /// <param name="AT">Interpolation factor 0 to 1. 0 gives itself, 1 gives <c>AOther</c>.</param>
    function  Blend(const AOther: TColorArgb; AT: Single): TColorArgb;
    /// <summary>Alias of <see cref="Blend"/>.</summary>
    function  Mix(const AOther: TColorArgb; AT: Single): TColorArgb;
    /// <summary>Composites <c>AOver</c> on top of itself with source-over (alpha based).</summary>
    /// <param name="AOver">Color laid on top.</param>
    function  AlphaBlend(const AOver: TColorArgb): TColorArgb;
    /// <summary>Composites itself on top of <c>ABg</c> with source-over.</summary>
    /// <param name="ABg">Background color.</param>
    function  Over(const ABg: TColorArgb): TColorArgb;

    { ---- Analysis ---- }

    /// <summary>WCAG relative luminance (0 to 1). Weighted 0.2126/0.7152/0.0722 after sRGB linearization.</summary>
    function  Luminance: Single;
    /// <summary>Whether it is a dark color (luminance below the WCAG black/white split point).</summary>
    function  IsDark: Boolean;
    /// <summary>Whether it is a light color (the opposite of <see cref="IsDark"/>).</summary>
    function  IsLight: Boolean;
    /// <summary>WCAG contrast ratio with another color, <c>(L1+0.05)/(L2+0.05)</c> (1.0 to 21.0).</summary>
    function  ContrastRatio(const AOther: TColorArgb): Single;
    /// <summary>Whether the value equals another color.</summary>
    function  Equals(const AOther: TColorArgb): Boolean;

    class operator Equal(const ALeft, ARight: TColorArgb): Boolean;
    class operator NotEqual(const ALeft, ARight: TColorArgb): Boolean;
  end;

const
  /// <summary>Fully transparent (no color, <c>Value=0</c>). Convenience constant matching Delphi
/// <c>clNone</c>/<c>clDefault</c>.</summary>
  argbNone: TColorArgb = (Value: $00000000);         // Transparent (no color)
  /// <summary>Fully transparent (<c>Value=0</c>). The same value as <c>argbNone</c>.</summary>
  argbTransparent: TColorArgb = (Value: $00000000);  // Transparent
    { ---- Basic 16 colors (Delphi clXxx → sclXxx) ---- }
    argbBlack: TColorArgb = (Value: $FF000000);   // Delphi clBlack (#000000)
    argbMaroon: TColorArgb = (Value: $FF800000);   // Delphi clMaroon (#800000)
    argbGreen: TColorArgb = (Value: $FF008000);   // Delphi clGreen (#008000)
    argbOlive: TColorArgb = (Value: $FF808000);   // Delphi clOlive (#808000)
    argbNavy: TColorArgb = (Value: $FF000080);   // Delphi clNavy (#000080)
    argbPurple: TColorArgb = (Value: $FF800080);   // Delphi clPurple (#800080)
    argbTeal: TColorArgb = (Value: $FF008080);   // Delphi clTeal (#008080)
    argbGray: TColorArgb = (Value: $FF808080);   // Delphi clGray (#808080)
    argbSilver: TColorArgb = (Value: $FFC0C0C0);   // Delphi clSilver (#C0C0C0)
    argbRed: TColorArgb = (Value: $FFFF0000);   // Delphi clRed (#FF0000)
    argbLime: TColorArgb = (Value: $FF00FF00);   // Delphi clLime (#00FF00)
    argbYellow: TColorArgb = (Value: $FFFFFF00);   // Delphi clYellow (#FFFF00)
    argbBlue: TColorArgb = (Value: $FF0000FF);   // Delphi clBlue (#0000FF)
    argbFuchsia: TColorArgb = (Value: $FFFF00FF);   // Delphi clFuchsia (#FF00FF)
    argbAqua: TColorArgb = (Value: $FF00FFFF);   // Delphi clAqua (#00FFFF)
    argbWhite: TColorArgb = (Value: $FFFFFFFF);   // Delphi clWhite (#FFFFFF)

    { ---- Convenience colors ---- }
    argbMoneyGreen: TColorArgb = (Value: $FFC0DCC0);   // Delphi clMoneyGreen (#C0DCC0)
    argbSkyBlue: TColorArgb = (Value: $FFA6CAF0);   // Delphi clSkyBlue (#A6CAF0)
    argbCream: TColorArgb = (Value: $FFFFFBF0);   // Delphi clCream (#FFFBF0)
    argbMedGray: TColorArgb = (Value: $FFA0A0A0);   // Delphi clMedGray (#A0A0A0)

    { ---- Web colors (Delphi clWebXxx → sclWebXxx) ---- }
    argbWebSnow: TColorArgb = (Value: $FFFFFAFA);   // Delphi clWebSnow (#FFFAFA)
    argbWebFloralWhite: TColorArgb = (Value: $FFFFFAF0);   // Delphi clWebFloralWhite (#FFFAF0)
    argbWebLavenderBlush: TColorArgb = (Value: $FFFFF0F5);   // Delphi clWebLavenderBlush (#FFF0F5)
    argbWebOldLace: TColorArgb = (Value: $FFFDF5E6);   // Delphi clWebOldLace (#FDF5E6)
    argbWebIvory: TColorArgb = (Value: $FFFFFFF0);   // Delphi clWebIvory (#FFFFF0)
    argbWebCornSilk: TColorArgb = (Value: $FFFFF8DC);   // Delphi clWebCornSilk (#FFF8DC)
    argbWebBeige: TColorArgb = (Value: $FFF5F5DC);   // Delphi clWebBeige (#F5F5DC)
    argbWebAntiqueWhite: TColorArgb = (Value: $FFFAEBD7);   // Delphi clWebAntiqueWhite (#FAEBD7)
    argbWebWheat: TColorArgb = (Value: $FFF5DEB3);   // Delphi clWebWheat (#F5DEB3)
    argbWebAliceBlue: TColorArgb = (Value: $FFF0F8FF);   // Delphi clWebAliceBlue (#F0F8FF)
    argbWebGhostWhite: TColorArgb = (Value: $FFF8F8FF);   // Delphi clWebGhostWhite (#F8F8FF)
    argbWebLavender: TColorArgb = (Value: $FFE6E6FA);   // Delphi clWebLavender (#E6E6FA)
    argbWebSeashell: TColorArgb = (Value: $FFFFF5EE);   // Delphi clWebSeashell (#FFF5EE)
    argbWebLightYellow: TColorArgb = (Value: $FFFFFFE0);   // Delphi clWebLightYellow (#FFFFE0)
    argbWebPapayaWhip: TColorArgb = (Value: $FFFFEFD5);   // Delphi clWebPapayaWhip (#FFEFD5)
    argbWebNavajoWhite: TColorArgb = (Value: $FFFFDEAD);   // Delphi clWebNavajoWhite (#FFDEAD)
    argbWebMoccasin: TColorArgb = (Value: $FFFFE4B5);   // Delphi clWebMoccasin (#FFE4B5)
    argbWebBurlywood: TColorArgb = (Value: $FFDEB887);   // Delphi clWebBurlywood (#DEB887)
    argbWebAzure: TColorArgb = (Value: $FFF0FFFF);   // Delphi clWebAzure (#F0FFFF)
    argbWebMintcream: TColorArgb = (Value: $FFF5FFFA);   // Delphi clWebMintcream (#F5FFFA)
    argbWebHoneydew: TColorArgb = (Value: $FFF0FFF0);   // Delphi clWebHoneydew (#F0FFF0)
    argbWebLinen: TColorArgb = (Value: $FFFAF0E6);   // Delphi clWebLinen (#FAF0E6)
    argbWebLemonChiffon: TColorArgb = (Value: $FFFFFACD);   // Delphi clWebLemonChiffon (#FFFACD)
    argbWebBlanchedAlmond: TColorArgb = (Value: $FFFFEBCD);   // Delphi clWebBlanchedAlmond (#FFEBCD)
    argbWebBisque: TColorArgb = (Value: $FFFFE4C4);   // Delphi clWebBisque (#FFE4C4)
    argbWebPeachPuff: TColorArgb = (Value: $FFFFDAB9);   // Delphi clWebPeachPuff (#FFDAB9)
    argbWebTan: TColorArgb = (Value: $FFD2B48C);   // Delphi clWebTan (#D2B48C)
    argbWebYellow: TColorArgb = (Value: $FFFFFF00);   // Delphi clWebYellow (#FFFF00)
    argbWebDarkOrange: TColorArgb = (Value: $FFFF8C00);   // Delphi clWebDarkOrange (#FF8C00)
    argbWebRed: TColorArgb = (Value: $FFFF0000);   // Delphi clWebRed (#FF0000)
    argbWebDarkRed: TColorArgb = (Value: $FF8B0000);   // Delphi clWebDarkRed (#8B0000)
    argbWebMaroon: TColorArgb = (Value: $FF800000);   // Delphi clWebMaroon (#800000)
    argbWebIndianRed: TColorArgb = (Value: $FFCD5C5C);   // Delphi clWebIndianRed (#CD5C5C)
    argbWebSalmon: TColorArgb = (Value: $FFFA8072);   // Delphi clWebSalmon (#FA8072)
    argbWebCoral: TColorArgb = (Value: $FFFF7F50);   // Delphi clWebCoral (#FF7F50)
    argbWebGold: TColorArgb = (Value: $FFFFD700);   // Delphi clWebGold (#FFD700)
    argbWebTomato: TColorArgb = (Value: $FFFF6347);   // Delphi clWebTomato (#FF6347)
    argbWebCrimson: TColorArgb = (Value: $FFDC143C);   // Delphi clWebCrimson (#DC143C)
    argbWebBrown: TColorArgb = (Value: $FFA52A2A);   // Delphi clWebBrown (#A52A2A)
    argbWebChocolate: TColorArgb = (Value: $FFD2691E);   // Delphi clWebChocolate (#D2691E)
    argbWebSandyBrown: TColorArgb = (Value: $FFF4A460);   // Delphi clWebSandyBrown (#F4A460)
    argbWebLightSalmon: TColorArgb = (Value: $FFFFA07A);   // Delphi clWebLightSalmon (#FFA07A)
    argbWebLightCoral: TColorArgb = (Value: $FFF08080);   // Delphi clWebLightCoral (#F08080)
    argbWebOrange: TColorArgb = (Value: $FFFFA500);   // Delphi clWebOrange (#FFA500)
    argbWebOrangeRed: TColorArgb = (Value: $FFFF4500);   // Delphi clWebOrangeRed (#FF4500)
    argbWebFirebrick: TColorArgb = (Value: $FFB22222);   // Delphi clWebFirebrick (#B22222)
    argbWebSaddleBrown: TColorArgb = (Value: $FF8B4513);   // Delphi clWebSaddleBrown (#8B4513)
    argbWebSienna: TColorArgb = (Value: $FFA0522D);   // Delphi clWebSienna (#A0522D)
    argbWebPeru: TColorArgb = (Value: $FFCD853F);   // Delphi clWebPeru (#CD853F)
    argbWebDarkSalmon: TColorArgb = (Value: $FFE9967A);   // Delphi clWebDarkSalmon (#E9967A)
    argbWebRosyBrown: TColorArgb = (Value: $FFBC8F8F);   // Delphi clWebRosyBrown (#BC8F8F)
    argbWebPaleGoldenrod: TColorArgb = (Value: $FFEEE8AA);   // Delphi clWebPaleGoldenrod (#EEE8AA)
    argbWebLightGoldenrodYellow: TColorArgb = (Value: $FFFAFAD2);   // Delphi clWebLightGoldenrodYellow (#FAFAD2)
    argbWebOlive: TColorArgb = (Value: $FF808000);   // Delphi clWebOlive (#808000)
    argbWebForestGreen: TColorArgb = (Value: $FF228B22);   // Delphi clWebForestGreen (#228B22)
    argbWebGreenYellow: TColorArgb = (Value: $FFADFF2F);   // Delphi clWebGreenYellow (#ADFF2F)
    argbWebChartreuse: TColorArgb = (Value: $FF7FFF00);   // Delphi clWebChartreuse (#7FFF00)
    argbWebLightGreen: TColorArgb = (Value: $FF90EE90);   // Delphi clWebLightGreen (#90EE90)
    argbWebAquamarine: TColorArgb = (Value: $FF7FFFD4);   // Delphi clWebAquamarine (#7FFFD4)
    argbWebSeaGreen: TColorArgb = (Value: $FF2E8B57);   // Delphi clWebSeaGreen (#2E8B57)
    argbWebGoldenRod: TColorArgb = (Value: $FFDAA520);   // Delphi clWebGoldenRod (#DAA520)
    argbWebKhaki: TColorArgb = (Value: $FFF0E68C);   // Delphi clWebKhaki (#F0E68C)
    argbWebOliveDrab: TColorArgb = (Value: $FF6B8E23);   // Delphi clWebOliveDrab (#6B8E23)
    argbWebGreen: TColorArgb = (Value: $FF008000);   // Delphi clWebGreen (#008000)
    argbWebYellowGreen: TColorArgb = (Value: $FF9ACD32);   // Delphi clWebYellowGreen (#9ACD32)
    argbWebLawnGreen: TColorArgb = (Value: $FF7CFC00);   // Delphi clWebLawnGreen (#7CFC00)
    argbWebPaleGreen: TColorArgb = (Value: $FF98FB98);   // Delphi clWebPaleGreen (#98FB98)
    argbWebMediumAquamarine: TColorArgb = (Value: $FF66CDAA);   // Delphi clWebMediumAquamarine (#66CDAA)
    argbWebMediumSeaGreen: TColorArgb = (Value: $FF3CB371);   // Delphi clWebMediumSeaGreen (#3CB371)
    argbWebDarkGoldenRod: TColorArgb = (Value: $FFB8860B);   // Delphi clWebDarkGoldenRod (#B8860B)
    argbWebDarkKhaki: TColorArgb = (Value: $FFBDB76B);   // Delphi clWebDarkKhaki (#BDB76B)
    argbWebDarkOliveGreen: TColorArgb = (Value: $FF556B2F);   // Delphi clWebDarkOliveGreen (#556B2F)
    argbWebDarkgreen: TColorArgb = (Value: $FF006400);   // Delphi clWebDarkgreen (#006400)
    argbWebLimeGreen: TColorArgb = (Value: $FF32CD32);   // Delphi clWebLimeGreen (#32CD32)
    argbWebLime: TColorArgb = (Value: $FF00FF00);   // Delphi clWebLime (#00FF00)
    argbWebSpringGreen: TColorArgb = (Value: $FF00FF7F);   // Delphi clWebSpringGreen (#00FF7F)
    argbWebMediumSpringGreen: TColorArgb = (Value: $FF00FA9A);   // Delphi clWebMediumSpringGreen (#00FA9A)
    argbWebDarkSeaGreen: TColorArgb = (Value: $FF8FBC8F);   // Delphi clWebDarkSeaGreen (#8FBC8F)
    argbWebLightSeaGreen: TColorArgb = (Value: $FF20B2AA);   // Delphi clWebLightSeaGreen (#20B2AA)
    argbWebPaleTurquoise: TColorArgb = (Value: $FFAFEEEE);   // Delphi clWebPaleTurquoise (#AFEEEE)
    argbWebLightCyan: TColorArgb = (Value: $FFE0FFFF);   // Delphi clWebLightCyan (#E0FFFF)
    argbWebLightBlue: TColorArgb = (Value: $FFADD8E6);   // Delphi clWebLightBlue (#ADD8E6)
    argbWebLightSkyBlue: TColorArgb = (Value: $FF87CEFA);   // Delphi clWebLightSkyBlue (#87CEFA)
    argbWebCornFlowerBlue: TColorArgb = (Value: $FF6495ED);   // Delphi clWebCornFlowerBlue (#6495ED)
    argbWebDarkBlue: TColorArgb = (Value: $FF00008B);   // Delphi clWebDarkBlue (#00008B)
    argbWebIndigo: TColorArgb = (Value: $FF4B0082);   // Delphi clWebIndigo (#4B0082)
    argbWebMediumTurquoise: TColorArgb = (Value: $FF48D1CC);   // Delphi clWebMediumTurquoise (#48D1CC)
    argbWebTurquoise: TColorArgb = (Value: $FF40E0D0);   // Delphi clWebTurquoise (#40E0D0)
    argbWebCyan: TColorArgb = (Value: $FF00FFFF);   // Delphi clWebCyan (#00FFFF)
    argbWebAqua: TColorArgb = (Value: $FF00FFFF);   // Delphi clWebAqua (#00FFFF)
    argbWebPowderBlue: TColorArgb = (Value: $FFB0E0E6);   // Delphi clWebPowderBlue (#B0E0E6)
    argbWebSkyBlue: TColorArgb = (Value: $FF87CEEB);   // Delphi clWebSkyBlue (#87CEEB)
    argbWebRoyalBlue: TColorArgb = (Value: $FF4169E1);   // Delphi clWebRoyalBlue (#4169E1)
    argbWebMediumBlue: TColorArgb = (Value: $FF0000CD);   // Delphi clWebMediumBlue (#0000CD)
    argbWebMidnightBlue: TColorArgb = (Value: $FF191970);   // Delphi clWebMidnightBlue (#191970)
    argbWebDarkTurquoise: TColorArgb = (Value: $FF00CED1);   // Delphi clWebDarkTurquoise (#00CED1)
    argbWebCadetBlue: TColorArgb = (Value: $FF5F9EA0);   // Delphi clWebCadetBlue (#5F9EA0)
    argbWebDarkCyan: TColorArgb = (Value: $FF008B8B);   // Delphi clWebDarkCyan (#008B8B)
    argbWebTeal: TColorArgb = (Value: $FF008080);   // Delphi clWebTeal (#008080)
    argbWebDeepskyBlue: TColorArgb = (Value: $FF00BFFF);   // Delphi clWebDeepskyBlue (#00BFFF)
    argbWebDodgerBlue: TColorArgb = (Value: $FF1E90FF);   // Delphi clWebDodgerBlue (#1E90FF)
    argbWebBlue: TColorArgb = (Value: $FF0000FF);   // Delphi clWebBlue (#0000FF)
    argbWebNavy: TColorArgb = (Value: $FF000080);   // Delphi clWebNavy (#000080)
    argbWebDarkViolet: TColorArgb = (Value: $FF9400D3);   // Delphi clWebDarkViolet (#9400D3)
    argbWebDarkOrchid: TColorArgb = (Value: $FF9932CC);   // Delphi clWebDarkOrchid (#9932CC)
    argbWebMagenta: TColorArgb = (Value: $FFFF00FF);   // Delphi clWebMagenta (#FF00FF)
    argbWebFuchsia: TColorArgb = (Value: $FFFF00FF);   // Delphi clWebFuchsia (#FF00FF)
    argbWebDarkMagenta: TColorArgb = (Value: $FF8B008B);   // Delphi clWebDarkMagenta (#8B008B)
    argbWebMediumVioletRed: TColorArgb = (Value: $FFC71585);   // Delphi clWebMediumVioletRed (#C71585)
    argbWebPaleVioletRed: TColorArgb = (Value: $FFDB7093);   // Delphi clWebPaleVioletRed (#DB7093)
    argbWebBlueViolet: TColorArgb = (Value: $FF8A2BE2);   // Delphi clWebBlueViolet (#8A2BE2)
    argbWebMediumOrchid: TColorArgb = (Value: $FFBA55D3);   // Delphi clWebMediumOrchid (#BA55D3)
    argbWebMediumPurple: TColorArgb = (Value: $FF9370DB);   // Delphi clWebMediumPurple (#9370DB)
    argbWebPurple: TColorArgb = (Value: $FF800080);   // Delphi clWebPurple (#800080)
    argbWebDeepPink: TColorArgb = (Value: $FFFF1493);   // Delphi clWebDeepPink (#FF1493)
    argbWebLightPink: TColorArgb = (Value: $FFFFB6C1);   // Delphi clWebLightPink (#FFB6C1)
    argbWebViolet: TColorArgb = (Value: $FFEE82EE);   // Delphi clWebViolet (#EE82EE)
    argbWebOrchid: TColorArgb = (Value: $FFDA70D6);   // Delphi clWebOrchid (#DA70D6)
    argbWebPlum: TColorArgb = (Value: $FFDDA0DD);   // Delphi clWebPlum (#DDA0DD)
    argbWebThistle: TColorArgb = (Value: $FFD8BFD8);   // Delphi clWebThistle (#D8BFD8)
    argbWebHotPink: TColorArgb = (Value: $FFFF69B4);   // Delphi clWebHotPink (#FF69B4)
    argbWebPink: TColorArgb = (Value: $FFFFC0CB);   // Delphi clWebPink (#FFC0CB)
    argbWebLightSteelBlue: TColorArgb = (Value: $FFB0C4DE);   // Delphi clWebLightSteelBlue (#B0C4DE)
    argbWebMediumSlateBlue: TColorArgb = (Value: $FF7B68EE);   // Delphi clWebMediumSlateBlue (#7B68EE)
    argbWebLightSlateGray: TColorArgb = (Value: $FF778899);   // Delphi clWebLightSlateGray (#778899)
    argbWebWhite: TColorArgb = (Value: $FFFFFFFF);   // Delphi clWebWhite (#FFFFFF)
    argbWebLightgrey: TColorArgb = (Value: $FFD3D3D3);   // Delphi clWebLightgrey (#D3D3D3)
    argbWebGray: TColorArgb = (Value: $FF808080);   // Delphi clWebGray (#808080)
    argbWebSteelBlue: TColorArgb = (Value: $FF4682B4);   // Delphi clWebSteelBlue (#4682B4)
    argbWebSlateBlue: TColorArgb = (Value: $FF6A5ACD);   // Delphi clWebSlateBlue (#6A5ACD)
    argbWebSlateGray: TColorArgb = (Value: $FF708090);   // Delphi clWebSlateGray (#708090)
    argbWebWhiteSmoke: TColorArgb = (Value: $FFF5F5F5);   // Delphi clWebWhiteSmoke (#F5F5F5)
    argbWebSilver: TColorArgb = (Value: $FFC0C0C0);   // Delphi clWebSilver (#C0C0C0)
    argbWebDimGray: TColorArgb = (Value: $FF696969);   // Delphi clWebDimGray (#696969)
    argbWebMistyRose: TColorArgb = (Value: $FFFFE4E1);   // Delphi clWebMistyRose (#FFE4E1)
    argbWebDarkSlateBlue: TColorArgb = (Value: $FF483D8B);   // Delphi clWebDarkSlateBlue (#483D8B)
    argbWebDarkSlategray: TColorArgb = (Value: $FF2F4F4F);   // Delphi clWebDarkSlategray (#2F4F4F)
    argbWebGainsboro: TColorArgb = (Value: $FFDCDCDC);   // Delphi clWebGainsboro (#DCDCDC)
    argbWebDarkGray: TColorArgb = (Value: $FFA9A9A9);   // Delphi clWebDarkGray (#A9A9A9)
    argbWebBlack: TColorArgb = (Value: $FF000000);   // Delphi clWebBlack (#000000)

type
  /// <summary>Reference point of vertical text alignment.</summary>
  /// <remarks>
  ///   Warning: this is what keeps <c>Vcl.StdCtrls</c> from being dragged in. If <c>TLabel.Layout</c> published
  ///   the RTL's <c>TTextLayout</c>, that type exists only in <c>Vcl.StdCtrls</c>, so every app that wants to give
  ///   a value would have to use the standard VCL control unit too, and in a screen built with platform controls
  ///   <c>TButton</c> and <c>TLabel</c> would become reachable by name.
  ///   Warning: why the name is not <c>TD2DTextLayout</c>: <c>Vcl.Direct2D</c> already uses that name for the
  ///   DirectWrite layout object. Many places use both units, so it would collide. So a name that pairs with the
  ///   horizontal alignment <c>TAlignment</c> was chosen.
  /// </remarks>
  TVertAlign = (
    svaTop,
    svaCenter,
    svaBottom
  );

  /// <summary>How a bitmap brush handles outside its bounds.</summary>
  TBitmapExtend = (
    beClamp,
    beWrap,
    beMirror
  );

  { ---- Gradient stops · font metrics ----
    Warning: they are pure values with no D2D types at all, so they are here and not in Vcl.Direct2D: placed in the
    D2D unit, the APIs that pass them could not be raised to the backend-neutral contract
    (raising them would make Vcl.Canvas pull in Vcl.Direct2D, a cycle). The same situation as TStrokeStyle. }

  /// <summary>Gradient color stop.</summary>
  TGradientStop = record
    /// <summary>Color of the stop.</summary>
    Color: TColor;
    /// <summary>Alpha value of the stop. 0.0 (fully transparent) to 1.0 (fully opaque).</summary>
    Alpha: Single;
    /// <summary>Position on the gradient axis. 0.0 (start point) to 1.0 (end point).</summary>
    Offset: Single;
  end;

  /// <summary>
  ///   Vertical metrics (px) of the current font. They are the design unit values of IDWriteFontFace scaled by the
  ///   font size, so they do not depend on glyph content (unlike measuring by laying out a string such as 'Ag').
  /// </summary>
  TFontMetrics = record
    /// <summary>Ascent height above the baseline (px).</summary>
    Ascent: Single;
    /// <summary>Descent depth below the baseline (px).</summary>
    Descent: Single;
    /// <summary>Recommended line gap (px): space added to Ascent+Descent.</summary>
    LineGap: Single;
    /// <summary>Recommended line height (px) = Ascent + Descent + LineGap.</summary>
    LineHeight: Single;
    /// <summary>x height of lowercase letters (px).</summary>
    XHeight: Single;
    /// <summary>Height of capital letters (px).</summary>
    CapHeight: Single;
    /// <summary>Distance from the box top to the baseline (px) = Ascent + LineGap. A convenience field added up
    ///   beforehand so callers do not compute "top + Height − Descent" every time.</summary>
    Baseline: Single;
    /// <summary>Distance the underline drops below the baseline (px, positive = downward).
    ///   The value of DWRITE_FONT_METRICS.underlinePosition (negative, em units) with the sign flipped and scaled:
    ///   a value the font itself reports instead of a heuristic such as "Ascent + Descent/3".</summary>
    UnderlinePosition: Single;
    /// <summary>Recommended underline thickness (px). Scaled value of DWRITE_FONT_METRICS.underlineThickness.</summary>
    UnderlineThickness: Single;
    /// <summary>Distance the strikethrough sits above the baseline (px, positive = upward).
    ///   Scaled value of DWRITE_FONT_METRICS.strikethroughPosition.</summary>
    StrikethroughPosition: Single;
    /// <summary>Recommended strikethrough thickness (px). Scaled value of
/// DWRITE_FONT_METRICS.strikethroughThickness.</summary>
    StrikethroughThickness: Single;
  end;

  { ---- Line and arrow shapes ----
    Warning: they are here, not in Vcl.Direct2D. They are pure value types with no D2D types mixed in, so placed
    in the D2D unit, drawing APIs that take them as arguments could not be raised to the backend-neutral contract:
    the moment they were raised, Vcl.Canvas would pull in Vcl.Direct2D and make a cycle. }
  /// <summary>Line end cap shape.</summary>
  TCapStyle = (
    csFlat,
    csSquare,
    csRound,
    csTriangle
  );

  /// <summary>Line join shape.</summary>
  TLineJoin = (
    ljMiter,
    ljBevel,
    ljRound
  );

  /// <summary>Stroke style. A solid line when DashPattern is empty.</summary>
  /// <remarks>
  ///   The dash cap has no separate field and reuses <c>StartCap</c> as it is
  ///   (<c>LProps.dashCap := CCap[AStroke.StartCap]</c> in GetStrokeStyle): there is no real need to give the two
  ///   ends of a dash a shape different from the line start cap, so no field was added. This is a deliberate choice
  ///   and not a bug.
  ///   <c>class operator Initialize</c> initializes to the same defaults as <c>SolidStroke</c> (cap=csFlat,
  ///   join=ljMiter, MiterLimit=10), so declaring <c>var LS: TStrokeStyle;</c> directly is safe, but to fill in a
  ///   dash pattern too, creating with <c>SolidStroke</c>/<c>DashStroke</c> is recommended.
  /// </remarks>
  TStrokeStyle = record
    /// <summary>Array of dash on/off lengths (multiples of the line width). A solid line when empty.</summary>
    DashPattern: TArray<Single>;
    /// <summary>Start offset of the dash pattern (multiple of the line width).</summary>
    DashOffset: Single;
    /// <summary>Shape of the starting end of the line.</summary>
    StartCap: TCapStyle;
    /// <summary>Shape of the finishing end of the line.</summary>
    EndCap: TCapStyle;
    /// <summary>Join shape where the line segments bend.</summary>
    LineJoin: TLineJoin;
    /// <summary>Multiple limiting the sharpness when ljMiter.</summary>
    MiterLimit: Single;
    /// <summary>Initializes to the defaults (the same as SolidStroke): prevents the problem (M-3) where scalar fields
    /// such as MiterLimit stay garbage with a var declaration without initialization and CreateStrokeStyle
    /// fails.</summary>
    class operator Initialize(out ADest: TStrokeStyle);
  end;
  /// <summary>2×3 affine transform matrix: the common representation of translation, rotation and scaling.</summary>
  /// <remarks>
  ///   <para>A point <c>(x, y)</c> moves to <c>(x*M11 + y*M21 + DX, x*M12 + y*M22 + DY)</c>.
  ///   D2D's <c>D2D_MATRIX_3X2_F</c>, PDF's <c>cm</c> and SVG's <c>matrix(...)</c> all use this order, so no backend
  ///   needs to rearrange components.</para>
  ///
  ///   <para>Warning: a positive rotation is clockwise in screen coordinates (the y axis points down, so it looks
  ///   opposite to the math convention). GDI's <c>lfEscapement</c> is counterclockwise, so the sign flips.</para>
  /// </remarks>
  TMatrix = record
    M11: Single;
    M12: Single;
    M21: Single;
    M22: Single;
    DX: Single;
    DY: Single;

    /// <summary>Identity matrix: changes nothing.</summary>
    class function Identity: TMatrix; static;
    /// <summary>Translation matrix.</summary>
    class function Translation(ADX, ADY: Single): TMatrix; static;
    /// <summary>Scaling matrix about the origin (0,0).</summary>
    class function Scaling(ASX, ASY: Single): TMatrix; static;
    /// <summary>Clockwise rotation matrix in degrees about (ACX, ACY).</summary>
    class function Rotation(ADegrees, ACX, ACY: Single): TMatrix; static;

    /// <summary>Composite matrix that applies this matrix first and <c>AOuter</c> afterwards.</summary>
    /// <remarks>Warning: the order is the meaning: it must be <c>inner.Concat(outer)</c> to be "nesting".
    ///   Reversing it moves the rotation center to the wrong place.</remarks>
    function Concat(const AOuter: TMatrix): TMatrix;
  end;

  /// <summary>Picture handle issued by a canvas. 0 means "none".</summary>
  /// <remarks>
  ///   Warning: it is meaningful only on the canvas that issued it. Passing it to another canvas draws the wrong
  ///   picture or nothing; the value is just an integer, so the compiler cannot stop it.
  /// </remarks>
  TCanvasImage = type Integer;

  /// <summary>How the pixels passed are laid out in memory.</summary>
  /// <remarks>
  ///   Warning: Windows bitmaps are BGR. Passing them as RGB swaps red and blue, and the picture looks plausible,
  ///   so it is hard to spot by eye.
  /// </remarks>
  TCanvasPixelFormat = (
    /// <summary>4 bytes B,G,R,A: the order of Windows <c>pf32bit</c> and <c>TColorArgb</c> arrays.</summary>
    /// <remarks>Alpha is taken as not premultiplied.</remarks>
    scpfBgra32,
    /// <summary>4 bytes B,G,R,A with the colors already multiplied by alpha (PBGRA).</summary>
    /// <remarks>
    ///   Warning: this is what a WIC decode gives. Passing it as <c>scpfBgra32</c> makes the backend multiply once
    ///   more and translucent parts get darker; the picture looks plausible, so it is hard to spot by eye.
    ///   D2D uses this format as it is, and the document backends (PDF, SVG) convert it back before embedding.
    /// </remarks>
    scpfPBgra32,
    /// <summary>4 bytes R,G,B,A.</summary>
    scpfRgba32,
    /// <summary>3 bytes B,G,R: Windows <c>pf24bit</c>.</summary>
    scpfBgr24,
    /// <summary>3 bytes R,G,B.</summary>
    scpfRgb24,
    /// <summary>1 byte grayscale.</summary>
    scpfGray8,
    /// <summary>4 bytes B,G,R,X: the fourth byte is treated as a discarded slot, not alpha.</summary>
    /// <remarks>
    ///   Warning: the VCL <c>TBitmap</c> (<c>pf32bit</c>) is exactly this. The place is 4 bytes, but the fourth byte
    ///   of pixels drawn by GDI often stays 0. Reading it as alpha makes it "fully transparent" and the whole
    ///   picture disappears.
    ///   <para>Instead of each caller forcing alpha with <c>or $FF000000</c> and repeating this concept by hand, it
    ///   is stated by the format.</para>
    ///   <para>Warning: it means "opaque", not "alpha 1.0". The backend does not read the fourth byte and takes it
    ///   as 255.</para>
    /// </remarks>
    scpfBgrx32
  );

  TCanvasBase = class;

  { ---- Persistent drawing state ----

    Warning: why there are two sets. When drawing widgets each shape has a different color, so taking it as an
    argument is shorter (<c>FillRect(r, clRed)</c>). But when typesetting and drawing a document, one style spans
    hundreds of calls: a line of text, a set of table borders and an underline all have the same color and
    thickness. Reassembling the color at every call there is not only repetition but invites the kind of mistake
    that goes unseen even if only one place is wrong.

    Warning: the font is persistent state too: <c>SetFont</c> and <c>FontFamily</c>/<c>FontSize</c> are that, and the
    pen and brush are handled the same way.

    Warning: everything below is a convenience layer on top of the existing virtual methods. Not one line of a
    backend changes. A new backend gets the persistent state for free by implementing only <c>DrawLineEx</c>,
    <c>FillRect</c> and <c>DrawText</c>. }

  /// <summary>Persistent line drawing state of the canvas.</summary>
  TCanvasPen = class(TObject)
  private
    FColor: TColor;
    FStroke: TStrokeStyle;
    FVisible: Boolean;
    FWidth: Single;
  public
    constructor Create;

    /// <summary>Line color.</summary>
    property Color: TColor read FColor write FColor;
    /// <summary>Line shape (solid, dash, caps, join). Made with <see cref="SolidStroke"/>/<see cref="DashStroke"/>.
/// </summary>
    property Stroke: TStrokeStyle read FStroke write FStroke;
    /// <summary>If False no line is drawn (the place of GDI's <c>psClear</c>).</summary>
    property Visible: Boolean read FVisible write FVisible;
    /// <summary>Line width (px).</summary>
    property Width: Single read FWidth write FWidth;
  end;

  /// <summary>Persistent fill state of the canvas.</summary>
  TCanvasBrush = class(TObject)
  private
    FColor: TColor;
    FVisible: Boolean;
  public
    constructor Create;

    /// <summary>Fill color.</summary>
    property Color: TColor read FColor write FColor;
    /// <summary>If False, nothing is filled (the place of GDI's <c>bsClear</c>).</summary>
    property Visible: Boolean read FVisible write FVisible;
  end;

  /// <summary>Persistent font state of the canvas.</summary>
  /// <remarks>Warning: family, size, bold and italic are not held here separately: the canvas's
  ///   <see cref="TCanvasBase.SetFont"/> is the single source and this object only reads and writes it.
  ///   Holding them separately would make the values diverge from code that calls <c>SetFont</c> directly.</remarks>
  TCanvasFont = class(TObject)
  private
    FCanvas: TCanvasBase;   { Owner. The canvas holds the lifetime }
    FColor: TColor;
    FStrikeOut: Boolean;
    FUnderline: Boolean;
    function  GetName: string;
    function  GetSize: Single;
    function  GetStyle: TFontStyles;
    procedure SetName(const AValue: string);
    procedure SetSize(const AValue: Single);
    procedure SetStyle(const AValue: TFontStyles);
  public
    constructor Create(const ACanvas: TCanvasBase);

    /// <summary>Font color. <c>DrawText</c>/<c>TextOut</c> without arguments write with this color.</summary>
    property Color: TColor read FColor write FColor;
    /// <summary>Font family.</summary>
    property Name: string read GetName write SetName;
    /// <summary>Font size (pt).</summary>
    property Size: Single read GetSize write SetSize;
    /// <summary>Bold, italic, underline, strikethrough.</summary>
    /// <remarks>
    ///   <para>Underline and strikethrough are outside the <c>SetFont</c> contract, so they are held here and drawn
    ///   directly at the position and thickness the font reports (<see cref="TFontMetrics"/>) when writing text.
    ///   </para>
    ///
    ///   <para>Warning: so <c>SetFont</c> only reverts bold and italic and leaves underline and strikethrough.
    ///   The asymmetry is easy to miss: if underline was turned on earlier and only the font is changed with
    ///   <c>SetFont</c>, the underline comes along. To set all four at once, assign to this property rather than
    ///   using <c>SetFont</c>.</para>
    /// </remarks>
    property Style: TFontStyles read GetStyle write SetStyle;
  end;

  /// <summary>One set of persistent drawing state held by <see cref="TCanvasBase.PushState"/>.</summary>
  TCanvasState = record
    BrushColor: TColor;
    BrushVisible: Boolean;
    FontColor: TColor;
    FontName: string;
    FontSize: Single;
    FontStyle: TFontStyles;
    PenColor: TColor;
    PenPos: TPoint;
    PenStroke: TStrokeStyle;
    PenVisible: Boolean;
    PenWidth: Single;
  end;

const
  /// <summary>Upper limit of the blur (standard deviation) <c>DrawGlowText</c> accepts.</summary>
  GLOW_BLUR_MAX = 1000;
  /// <summary>Upper limit of the glow intensity <c>DrawGlowText</c> accepts.</summary>
  GLOW_INTENSITY_MAX = 8;

type
  /// <summary>Abstract canvas providing common convenience methods and pen, brush and font state on top of the
/// per-backend drawing operations.</summary>
  /// <remarks>
  ///   Backend-neutral drawing surface. Lets the same rendering code swap between raster (D2D) and vector (SVG)
  ///   backends.
  ///
  ///   <para>Why it is an abstract class and not an interface: the owning control creates and frees the canvas as
  ///   an object reference and "lends" it to the renderer. As an interface, reference counting would conflict with
  ///   this ownership model (early Destroy on release of a temporary reference → double free with the owner's Free)
  ///   and a workaround base that disables RC would be needed. The unique advantage of interfaces (types from
  ///   different inheritance hierarchies can implement them) is not used here, so an abstract class is simpler and
  ///   cheaper to call (FillRect is called thousands of times in a render loop).</para>
  ///
  ///   <para>Coordinates are <c>Single</c> and colors are ARGB packed. Integer coordinates and separate
  ///   <c>TColor</c>+alpha do not pass this boundary: both are lossy conversions.
  ///   D2D itself is float native (<c>D2D1RectF</c>), so float coordinates reduce conversions rather than add
  ///   them.</para>
  ///
  ///   <para>Convenience overloads for integer/<c>TColor</c> are put on the concrete class. Putting them here would
  ///   multiply the implementation cost by the number of backends and make overload resolution ambiguous for scalar
  ///   arguments.</para>
  /// </remarks>
  TCanvasBase = class abstract
  strict private
    class var FNextId: Integer;
  private
    FBrush: TCanvasBrush;
    FBoldWeight: Integer;
    FFont: TCanvasFont;
    FPen: TCanvasPen;
    FPenPos: TPoint;
    FStateStack: TStack<TCanvasState>;
    FId: Cardinal;
    procedure DrawBitmapBuffered(ABitmap: TBitmap; const ADest: TRect;
      ASmooth, AForceOpaque: Boolean);
    /// <summary>Builds up the points as one path (including the integer coordinate +0.5 convention).</summary>
    /// <param name="APoints">Vertices. Must not be empty; the caller checks.</param>
    /// <param name="AClose">If True, <c>ClosePath</c> at the end.</param>
    procedure PathFromPoints(const APoints: array of TPoint; AClose: Boolean);
  protected
    procedure SetBoldWeight(AWeight: Integer); virtual;
    /// <summary>Draws only the glow of <see cref="DrawGlowText"/> (the caller draws the text on top).</summary>
    /// <remarks>
    ///   The values arrive already filtered: the text is not empty, <c>ABlur</c> is greater than 0 and at most
    ///   <c>GLOW_BLUR_MAX</c>, and <c>AIntensity</c> is greater than 0 and at most <c>GLOW_INTENSITY_MAX</c>.
    ///   Warning: the base draws nothing: on a surface that cannot blur, only the text appears.
    /// </remarks>
    procedure DrawTextGlow(const ARect: TRect; const AText: string; AAlignment: TAlignment;
      AGlowColor: TColor; ABlur, AIntensity, AAlpha: Single; APadding: Integer; ATrimming: Boolean;
      AUnderline, AStrikeOut: Boolean); virtual;
  public
    /// <summary>A number that differs per instance. Never reused.</summary>
    /// <remarks>
    ///   Warning: do not identify a canvas by pointer. If the address of a freed canvas is reused, it is misjudged as
    ///   "the same canvas" and handles issued by the old one are used on the new one: the list is empty, so nothing
    ///   is drawn and no exception is raised.
    ///   (The report picture cache dropped pictures from the second drawing on because of this. The earlier version
    ///   was safe by chance because it held a <c>ID2D1RenderTarget</c> reference.)
    /// </remarks>
    property Id: Cardinal read FId;

    constructor Create;
    destructor Destroy; override;

    { ---- Persistent drawing state ----
      See the "Persistent drawing state" comment above the declaration. All of it rests on the virtual methods
      below. }

    /// <summary>Persistent line state. Argument-less versions such as <c>DrawRect</c> and <c>PenLineTo</c> read this.
/// </summary>
    property Pen: TCanvasPen read FPen;
    /// <summary>Persistent fill state. Argument-less versions such as <c>FillRect</c> read this.</summary>
    property Brush: TCanvasBrush read FBrush;
    /// <summary>Persistent font state. A window that reads and writes <c>SetFont</c> and adds color, underline and
/// strikethrough.</summary>
    property Font: TCanvasFont read FFont;

    /// <summary>Weight of bold text (<c>ABold</c> of <c>SetFont</c>, <c>fsBold</c>). The default is 600.</summary>
    /// <remarks>600 (Semibold) is the emphasis text of Windows 11 screens. Code drawing documents can choose 700
    ///   (Bold) to get the same weight as Delphi and Word. Warning: the two differ only for fonts that have a separate
    ///   Semibold (Segoe UI, Cascadia Code …): fonts without it, such as Malgun Gothic and Arial, give Bold at 600
    ///   too. Measured values change with it, so set it before measuring.</remarks>
    property BoldWeight: Integer read FBoldWeight write SetBoldWeight;

    /// <summary>Holds <see cref="Pen"/>, <see cref="Brush"/>, <see cref="Font"/> and the pen position as one set.
    ///   Restore with <see cref="PopState"/>.</summary>
    /// <remarks>
    ///   <para>Warning: always pair them with <c>try..finally</c>. If an exception escapes between push and pop, the
    ///   state leaks into what is drawn next: it draws with the wrong color and thickness after the exception has
    ///   passed, so the cause is hard to pin down.</para>
    ///
    ///   <para>It is a different stack from <c>PushClip</c> and <c>PushTransform</c>. Clip and transform are state of
    ///   the drawing target (backend), while this is the state of the drawing tools.</para>
    /// </remarks>
    procedure PushState;
    /// <summary>Restores the state at the last <see cref="PushState"/>.</summary>
    /// <remarks>Warning: if nothing was pushed, nothing happens. A picture with an unmatched pop is already wrong,
    ///   but raising an exception here would make the whole screen disappear while drawing, a worse ending.</remarks>
    procedure PopState;
    /// <summary>Number of states currently pushed. Used to check that the pairs match.</summary>
    function  StateDepth: Integer;

    /// <summary>Moves the pen position (does not draw).</summary>
    /// <remarks>Warning: it differs from <see cref="MoveTo"/>, which builds a path: that one makes a path buffer
    ///   closed by <c>FillPath</c>/<c>StrokePath</c>, while this one draws a segment at once for every
    ///   <c>PenLineTo</c>.</remarks>
    /// <param name="AX">X to move to.</param>
    /// <param name="AY">Y to move to.</param>
    procedure PenMoveTo(AX, AY: Integer);
    /// <summary>Draws with <see cref="Pen"/> from the pen position to (AX, AY) and moves the pen position.</summary>
    /// <param name="AX">End point X.</param>
    /// <param name="AY">End point Y.</param>
    procedure PenLineTo(AX, AY: Integer);

    /// <summary>Fills with <see cref="Brush"/> and outlines with <see cref="Pen"/>.</summary>
    /// <param name="ARect">Target rectangle.</param>
    procedure PaintRect(const ARect: TRect);
    /// <summary>Ellipse filled with <see cref="Brush"/> and outlined with <see cref="Pen"/>.</summary>
    /// <param name="ARect">Rectangle the ellipse goes into.</param>
    procedure PaintEllipse(const ARect: TRect);
    /// <summary>Polygon filled with <see cref="Brush"/> and outlined with <see cref="Pen"/>.</summary>
    /// <param name="APoints">Vertices. The last point is joined to the first automatically.</param>
    /// <remarks>Warning: the pen position is not moved, the same as GDI's <c>Polygon</c>.
    ///   The outline is drawn as one path (dashes continue and joins apply).</remarks>
    procedure PaintPolygon(const APoints: array of TPoint);
    /// <summary>Draws a polyline with <see cref="Pen"/> (not closed).</summary>
    /// <param name="APoints">Vertices.</param>
    /// <remarks>Warning: the pen position is not moved, the same as GDI's <c>Polyline</c>.</remarks>
    procedure PenPolyline(const APoints: array of TPoint);

    /// <summary>Writes text with <see cref="Font"/>. <c>AY</c> is relative to the top, and the baseline is always
    ///   <c>AY + GetFontMetrics.Ascent</c> (the same as GDI's <c>TextOut</c>).</summary>
    /// <remarks>Underline and strikethrough are drawn directly at the position and thickness the font reports.
    ///   <para>Warning: it differs from <c>DrawText</c>, which puts the font's line gap (LineGap) above the text and
    ///   draws. The one that fits a box measured with <see cref="TextExtent"/> is this method.</para></remarks>
    /// <param name="AX">Left.</param>
    /// <param name="AY">Top.</param>
    /// <param name="AText">Text to write.</param>
    procedure TextOut(AX, AY: Integer; const AText: string);
    /// <summary>Measures text with the current font and returns integer sizes.</summary>
    /// <remarks>Warning: the height is not <c>MeasureText.cy</c> (a layout height mixed with line spacing) but
    ///   Ascent+Descent. Many places set the box height from this value, and with line spacing mixed in it would grow
    ///   by several pixels per font.</remarks>
    /// <param name="AText">Text to measure.</param>
    /// <returns>Size in integer pixels.</returns>
    function  TextExtent(const AText: string): TSize;
  public
    { Warning: some of the methods below have overload not because this class has methods of the same name, but
      because the concrete canvas (TD2DCanvas) also has the existing integer/TColor signatures under the same
      names: Delphi requires the base to be overload too in order to overload across the inheritance boundary.
      Without it, the concrete class's existing API would hide the base method and the backend-neutral path would
      not call it. }

    /// <summary>Starts drawing. False if there is no target or the device is lost; the caller skips this frame.
/// </summary>
    function  BeginDraw: Boolean; overload; virtual; abstract;
    /// <summary>Ends drawing. The implementation defensively cleans up unreleased clips.</summary>
    procedure EndDraw; virtual; abstract;
    /// <summary>Fills the whole surface with the given color.</summary>
    procedure Clear(const AColor: TColorArgb); overload; virtual; abstract;

    /// <summary>Solid rectangle fill.</summary>
    procedure FillRect(const ARect: TRectF; const AColor: TColorArgb); overload; virtual; abstract;
    /// <summary>Draws only the rectangle outline (no fill).</summary>
    procedure StrokeRect(const ARect: TRectF; const AColor: TColorArgb; AWidth: Single); virtual; abstract;
    /// <summary>Straight line segment.</summary>
    procedure DrawLine(AX1, AY1, AX2, AY2: Single; const AColor: TColorArgb; AWidth: Single); overload; virtual; abstract;
    /// <summary>Solid circle fill.</summary>
    procedure FillCircle(ACX, ACY, AR: Single; const AColor: TColorArgb); overload; virtual; abstract;

    /// <summary>Fills a rectangle with a two-color linear gradient.</summary>
    procedure FillRectGradient(const ARect: TRectF; const AColor1, AColor2: TColorArgb;
      AVertical: Boolean = True); virtual; abstract;
    /// <summary>Fills the current path with a two-color linear gradient.</summary>
    /// <param name="ABounds">Reference rectangle that decides the gradient axis.</param>
    procedure FillPathGradient(const AColor1, AColor2: TColorArgb; const ABounds: TRectF;
      AVertical: Boolean = True); virtual; abstract;

    /// <summary>Starts a new path (clears the previous path buffer).</summary>
    procedure BeginPath; virtual; abstract;
    /// <summary>Moves to the start point of a new subpath.</summary>
    procedure MoveTo(AX, AY: Single); virtual; abstract;
    /// <summary>Connects a straight line from the current point.</summary>
    procedure LineTo(AX, AY: Single); virtual; abstract;
    /// <summary>Connects a cubic Bézier curve.</summary>
    procedure BezierTo(ACX1, ACY1, ACX2, ACY2, AX, AY: Single); virtual; abstract;
    /// <summary>Adds an arc segment to the path (angles in radians).</summary>
    procedure PathArc(ACx, ACy, AR: Single; AStartRad, ASweepRad: Single); virtual; abstract;
    /// <summary>Closes the current subpath.</summary>
    procedure ClosePath; virtual; abstract;
    /// <summary>Fills the current path with a solid color.</summary>
    procedure FillPath(const AColor: TColorArgb); virtual; abstract;
    /// <summary>Strokes the current path with a solid color.</summary>
    procedure StrokePath(const AColor: TColorArgb; AWidth: Single); virtual; abstract;
    /// <summary>Strokes the current path with a two-color linear gradient.</summary>
    procedure StrokePathGradient(const AColor1, AColor2: TColorArgb; const ABounds: TRectF;
      AVertical: Boolean; AWidth: Single); virtual; abstract;
    /// <summary>Strokes the current path dashed or dotted.</summary>
    /// <param name="ADotted">True for dotted, False for dashed.</param>
    procedure StrokePathDashed(const AColor: TColorArgb; AWidth: Single; ADotted: Boolean); virtual; abstract;

    { ---- Path combinations (concrete methods made from the primitives above, not implemented per backend) ---- }

    /// <summary>
    ///   Connects the points to the current path. With <paramref name="ASmooth"/> they are joined with a curve.
    /// </summary>
    /// <param name="APts">Points to connect. Nothing is done if empty.</param>
    /// <param name="ASmooth">
    ///   If True, Catmull-Rom is converted to cubic Béziers to connect them. Ignored if there are fewer than 3
    ///   points.
    /// </param>
    /// <remarks>
    ///   <para><c>BeginPath</c> is called by the caller, because it must be possible to join it with other path
    ///   pieces.</para>
    ///   <para>Warning: the curve is not finely sampled and joined with straight lines. In a small graph where the
    ///   sample spacing is a few pixels, those lines look angular as they are. Passing Béziers lets the backend make
    ///   the curve for the resolution. The control points of the Catmull-Rom segment p1→p2 are
    ///   c1 = p1+(p2-p0)/6, c2 = p2-(p3-p1)/6.</para>
    /// </remarks>
    procedure PathPolyline(const APts: TArray<TPointF>; ASmooth: Boolean = False);

    /// <summary>
    ///   Puts an annular sector (a donut slice) with an empty middle into the current path and closes it.
    /// </summary>
    /// <param name="ACx">Center X.</param>
    /// <param name="ACy">Center Y.</param>
    /// <param name="AOuter">Outer radius.</param>
    /// <param name="AInner">Inner radius. If 0 it becomes a sector (pie slice).</param>
    /// <param name="AStartRad">Start angle (radians). 3 o'clock is 0 and clockwise is positive.</param>
    /// <param name="ASweepRad">Sweep angle (radians).</param>
    /// <remarks>
    ///   <c>BeginPath</c> is called by the caller. Pie and donut slices, gauge range bands and progress rings are all
    ///   drawn with this one.
    /// </remarks>
    procedure PathArcBand(ACx, ACy, AOuter, AInner, AStartRad, ASweepRad: Single);

    /// <summary>Specifies the font for later <c>DrawText</c>/<c>MeasureText</c>. <c>ASize</c> is in pt.</summary>
    /// <remarks><c>AItalic</c> is a parameter that the original <c>ICPCanvas</c> did not have: <c>SetFont</c> of the
    ///   existing concrete platform canvas already takes 4 parameters, so keeping the base at 3 would make the two
    ///   signatures ambiguous because of default values (<c>SetFont(F, 10, True)</c> matches both). The cost of the
    ///   backend implementation is practically 0, so absorbing it into the base is better.</remarks>
    procedure SetFont(const AFamily: string; ASize: Single; ABold: Boolean = False;
      AItalic: Boolean = False); virtual; abstract;
    /// <summary>Text size (px) with the current font.</summary>
    function  MeasureText(const AText: string): TSizeF; virtual; abstract;
    /// <summary>Draws text. <c>AY</c> is relative to the top, not the baseline.</summary>
    /// <param name="AAngle">Rotation angle (degrees). 0 means no rotation.</param>
    procedure DrawText(const AText: string; AX, AY: Single; const AColor: TColorArgb;
      AAlign: TAlignment = taLeftJustify; AAngle: Single = 0); overload; virtual; abstract;

    /// <summary>Pushes a rectangular clip onto the stack.</summary>
    procedure PushClip(const ARect: TRectF); overload; virtual; abstract;

    /// <summary>
    ///   Pushes the current path buffer onto the stack as a clip shape: a non-rectangular clip.
    /// </summary>
    /// <remarks>
    ///   <para>The shape made with <c>BeginPath</c>…<c>ClosePath</c> is used as the clip as it is. It is needed for
    ///   shapes whose bounding rectangle is not the clip itself, such as ellipses, triangles and diamonds: clipping
    ///   with a rectangle lets the content stick out at the corners outside the shape.</para>
    ///
    ///   <para>Warning: it is the same LIFO stack as <c>PushClip</c>. Whichever pushed, one <see cref="PopClip"/>
    ///   closes it.</para>
    ///
    ///   <para>Warning: it must push onto the stack even on failure. If an empty path or an unsupporting backend is
    ///   not counted as a push, the following <c>PopClip</c> peels off someone else's clip and the wrong place gets
    ///   cut or leaks.</para>
    ///
    ///   <para>Warning: this call does not consume the path buffer: after pushing, the same path can be painted with
    ///   <c>FillPath</c>.</para>
    /// </remarks>
    procedure PushClipPath; virtual; abstract;

    /// <summary>Applies overall opacity to what is drawn afterwards. Close with <see cref="PopClip"/>.</summary>
    /// <param name="AOpacity">0 (fully transparent) to 1 (opaque).</param>
    /// <remarks>
    ///   <para>Warning: it is the same LIFO stack as <c>PushClip</c>: the one that closes it is <c>PopClip</c>.
    ///   </para>
    ///
    ///   <para>Warning: the base implementation does nothing but still pushes onto the stack. Opaque output on a
    ///   backend without layers is accepted, but if the push were not counted, the following <c>PopClip</c> would
    ///   peel off someone else's clip and cut the wrong place, a far worse ending.</para>
    /// </remarks>
    procedure PushOpacity(AOpacity: Single); virtual;

    /// <summary>Pushes a clip of a rounded rectangle. Close with <see cref="PopClip"/>.</summary>
    /// <param name="ARect">Clip area.</param>
    /// <param name="ARadius">Corner radius (px). 0 is the same as <see cref="PushClip"/>.</param>
    /// <remarks>
    ///   Warning: the content of the path buffer is undefined after this call: the base implementation draws a
    ///   rounded rectangle into the buffer, while D2D uses a native layer and does not touch it.
    ///   Using a path made before the call after it gives a different picture per backend.
    ///   If a path is needed, make it again after this call.
    /// </remarks>
    procedure PushClipRoundRect(const ARect: TRectF; ARadius: Single); virtual;

    /// <summary>Pops the most recent <c>PushClip</c>/<c>PushClipPath</c>.</summary>
    procedure PopClip; virtual; abstract;

    /// <summary>Pushes <c>AMatrix</c> multiplied onto the current transform (does not overwrite it).</summary>
    /// <remarks>
    ///   <para>Warning: clips and transforms must be properly nested. D2D keeps them as separate stacks, but the
    ///   document backends (PDF, SVG) have one stack, because PDF's <c>q</c>/<c>Q</c> saves and restores clip and
    ///   coordinate system together. So crossing them (<c>PushClip</c> → <c>PushTransform</c> → <c>PopClip</c> →
    ///   <c>PopTransform</c>) puts the coordinate system out of step only in PDF and SVG. Close in the reverse order
    ///   of opening.</para>
    ///
    ///   <para>Warning: it pushes onto the stack even on failure, for the same reason as
    ///   <see cref="PushClipPath"/>.</para>
    /// </remarks>
    procedure PushTransform(const AMatrix: TMatrix); overload; virtual; abstract;
    /// <summary>Reverts the most recent <c>PushTransform</c>.</summary>
    procedure PopTransform; virtual; abstract;

    /// <summary>Pushes a rotation by <c>ADegrees</c> (clockwise) about (ACX, ACY).</summary>
    procedure RotateAround(ACX, ACY, ADegrees: Single); overload; virtual;
    /// <summary>Pushes a translation.</summary>
    procedure TranslateBy(ADX, ADY: Single); virtual;
    /// <summary>Pushes a scaling about the origin (0,0).</summary>
    procedure ScaleBy(ASX, ASY: Single); virtual;

    /// <summary>Draws a pixel grid (for heatmaps).</summary>
    /// <param name="ARgba"><c>AGridW * AGridH</c> colors filled row by row from the top left. Pass translucent
    ///   colors with RGB already multiplied by alpha (premultiplied).</param>
    /// <param name="ASmooth">True for interpolated scaling, False for nearest neighbor (keeps pixel edges).</param>
    /// <remarks>
    ///   Warning: do not use it for pictures: every call passes all the pixels, so the document backends embed the
    ///   same picture anew each time it is drawn. Draw pictures by registering them once with
    ///   <see cref="CreateImage"/>/<see cref="DrawImage"/> and drawing them many times.
    ///   This one suits index grids where one cell is the meaning (heatmap, legend): the SVG backend emits a
    ///   rectangle per cell when few cells are visible and a single picture when there are many.
    /// </remarks>
    procedure DrawPixels(const ARect: TRectF; const ARgba: TArray<TColorArgb>;
      AGridW, AGridH: Integer; ASmooth: Boolean); virtual; abstract;

    /// <summary>
    ///   Registers a picture from pixels and receives a handle.
    /// </summary>
    /// <param name="AWidth">Number of pixels across.</param>
    /// <param name="AHeight">Number of pixels down.</param>
    /// <param name="APixels">Pointer to the first pixel of the first row.</param>
    /// <param name="AStride">
    ///   Bytes per row. If negative, the rows are stacked bottom-up (as in a Windows DIB); then <c>APixels</c> points
    ///   to the last row.
    /// </param>
    /// <param name="AFormat">How the pixels are laid out in memory.</param>
    /// <returns>A handle meaningful only on this canvas. 0 on failure.</returns>
    /// <remarks>
    ///   <para>Warning: why a handle: the document backends (PDF, SVG) embed pictures in the file. Passing pixels at
    ///   each drawing would embed several copies of the same picture and multiply the file size. Registering once
    ///   and drawing many times is why this contract exists.</para>
    ///
    ///   <para>Warning: the canvas manages the lifetime. When the canvas goes away, the registered pictures go too.
    ///   Creating pictures continually on a long-lived canvas such as a screen canvas makes them pile up, so release
    ///   them with <see cref="ReleaseImage"/>.</para>
    /// </remarks>
    function  CreateImage(AWidth, AHeight: Integer; APixels: PByte; AStride: Integer;
      AFormat: TCanvasPixelFormat): TCanvasImage; virtual; abstract;

    /// <summary>Draws a registered picture fitted to a rectangle.</summary>
    /// <param name="AImage">Handle given by <see cref="CreateImage"/>. Nothing is done if 0.</param>
    /// <param name="ARect">Where to put it. The aspect ratio is not kept; the caller decides.</param>
    /// <param name="AOpacity">Opacity 0.0 to 1.0.</param>
    /// <param name="ASmooth">True for interpolated scaling, False for nearest neighbor.</param>
    procedure DrawImage(AImage: TCanvasImage; const ARect: TRectF;
      AOpacity: Single = 1.0; ASmooth: Boolean = True); virtual; abstract;

    /// <summary>Releases a registered picture.</summary>
    /// <remarks>
    ///   Warning: backends that already embedded it in a document (PDF) do nothing: there is no way to take back
    ///   what was embedded. So the default implementation is empty, and the caller may always call it.
    /// </remarks>
    procedure ReleaseImage(AImage: TCanvasImage); virtual;

    { ---- VCL-style convenience layer ----

      Warning: why VCL colors and coordinates are mixed into a portable contract: the report engine's drawing code
      calls this shape of <c>TD2DCanvas</c> in 211 places. Widening that contract to <c>TCanvasBase</c> takes one of
      two ways: move the 211 call sites by hand to <c>TColorArgb</c> and <c>TRectF</c>, or put this layer here.
      The former changes colors and coordinates 211 times in drawing code, giving 211 places where a plausible but
      different picture can come out, with no way to catch it mechanically.

      Warning: there is only one implementation. Reducing it here to primitive commands makes D2D, PDF and SVG give
      the same result. D2D keeps its native implementation with <c>override</c> and loses no quality.

      Warning: what exposes D2D types is not raised here (<c>DrawBitmap(ID2D1Bitmap)</c>,
      <c>CreateBitmapFrom…</c>, <c>PushLayerGeometry</c>). Places using them must move to
      <see cref="CreateImage"/>/<see cref="DrawImage"/>: they cannot be ported. }

    /// <summary>Outlines with <see cref="Pen"/> only (no fill).</summary>
    /// <remarks>The version without a color argument reads the persistent state: color, width and dash come from
    ///   <c>Pen</c>.</remarks>
    /// <param name="ARect">Target rectangle.</param>
    procedure DrawRect(const ARect: TRect); overload;
    /// <summary>Rectangle outline (VCL color).</summary>
    procedure DrawRect(const ARect: TRect; AColor: TColor; AAlpha: Single = 1.0;
      AWidth: Single = 1.0); overload; virtual;
    /// <summary>Rectangle outline, floating-point version.</summary>
    /// <remarks>The coordinates are used as given. Unlike the integer version, half the stroke width is not pulled
    /// inward, so to fit a 1px line to pixels the caller gives x.5 coordinates.</remarks>
    /// <param name="ARect">Rectangle the center line of the stroke passes through.</param>
    /// <param name="AColor">Line color (including alpha).</param>
    /// <param name="AWidth">Line width (device independent pixels).</param>
    procedure DrawRect(const ARect: TRectF; const AColor: TColorArgb; AWidth: Single = 1.0); overload; virtual;
    /// <summary>Horizontal line.</summary>
    procedure DrawHLine(AX1, AX2, AY: Integer; AColor: TColor; AAlpha: Single = 1.0;
      AWidth: Single = 1.0); virtual;
    /// <summary>Vertical line.</summary>
    procedure DrawVLine(AX, AY1, AY2: Integer; AColor: TColor; AAlpha: Single = 1.0;
      AWidth: Single = 1.0); virtual;
    /// <summary>Rounded rectangle fill.</summary>
    procedure FillRoundRect(const ARect: TRect; ARadius: Integer; AColor: TColor;
      AAlpha: Single = 1.0); overload; virtual;
    /// <summary>Rounded rectangle outline.</summary>
    procedure DrawRoundRectOutline(const ARect: TRect; ARadius: Integer; AColor: TColor;
      AAlpha: Single = 1.0; AWidth: Single = 1.0); overload; virtual;
    /// <summary>Ellipse fill.</summary>
    procedure FillEllipse(const ARect: TRect; AColor: TColor; AAlpha: Single = 1.0);
      overload; virtual;
    /// <summary>Rounded rectangle fill, floating-point version.</summary>
    /// <remarks>The integer version rounds coordinates to pixel edges, so drawing things whose size changes
    /// continuously (progress bar, slider track) moves in one-pixel steps. This version draws partial pixels with
    /// antialiasing.</remarks>
    /// <param name="ARect">Rectangle to fill.</param>
    /// <param name="ARadius">Corner radius. Half the height gives a pill shape.</param>
    /// <param name="AColor">Fill color (including alpha).</param>
    procedure FillRoundRect(const ARect: TRectF; ARadius: Single; const AColor: TColorArgb); overload; virtual;
    /// <summary>Rounded rectangle outline, floating-point version.</summary>
    /// <remarks>The coordinates are used as given (without the half-stroke inset of the integer version).</remarks>
    /// <param name="ARect">Rectangle the center line of the stroke passes through.</param>
    /// <param name="ARadius">Corner radius.</param>
    /// <param name="AColor">Line color (including alpha).</param>
    /// <param name="AWidth">Line width.</param>
    procedure DrawRoundRectOutline(const ARect: TRectF; ARadius: Single; const AColor: TColorArgb;
      AWidth: Single = 1.0); overload; virtual;
    /// <summary>Ellipse fill, floating-point version.</summary>
    /// <param name="ARect">Rectangle circumscribing the ellipse.</param>
    /// <param name="AColor">Fill color (including alpha).</param>
    procedure FillEllipse(const ARect: TRectF; const AColor: TColorArgb); overload; virtual;
    /// <summary>Rectangle fill with a linear gradient between two colors.</summary>
    procedure FillGradientRect(const ARect: TRect; AFrom, ATo: TColor;
      AVertical: Boolean = True; AAlpha: Single = 1.0); overload; virtual;
    /// <summary>Polygon fill.</summary>
    procedure FillPolygon(const APoints: array of TPoint; AColor: TColor;
      AAlpha: Single = 1.0); overload; virtual;
    /// <summary>Polygon outline.</summary>
    procedure DrawPolygon(const APoints: array of TPoint; AColor: TColor;
      AAlpha: Single = 1.0; AWidth: Single = 1.0); overload; virtual;
    /// <summary>Arc (in degrees, clockwise in screen coordinates).</summary>
    procedure DrawArc(ACX, ACY: Single; AR: Single; AStartDeg, ASweepDeg: Single;
      AColor: TColor; AAlpha: Single = 1.0; AWidth: Single = 1.0); overload; virtual;
    /// <summary>Check mark.</summary>
    procedure DrawCheckmark(ACX, ACY, ASize: Integer; AColor: TColor;
      AAlpha: Single = 1.0; AStrokeWidth: Single = 1.5); virtual;
    /// <summary>Dotted focus rectangle.</summary>
    procedure DrawFocusRect(const ARect: TRect; AColor: TColor;
      AAlpha: Single = 0.5); overload; virtual;

    /// <summary>Draws a VCL <c>TBitmap</c> fitted to the target rectangle, opaque.</summary>
    /// <param name="ABitmap">Bitmap to draw. If <c>nil</c> or of size 0, nothing happens.</param>
    /// <param name="ADest">Where to put it. The aspect ratio is not kept.</param>
    /// <param name="ASmooth">Whether to interpolate when scaling.</param>
    /// <remarks>
    ///   <para>Warning: alpha is forced to be filled. Even in a <c>pf32bit</c> bitmap the fourth byte of pixels
    ///   drawn by VCL/GDI often stays <c>0</c>. Passed as it is, the backend reads it as "fully transparent" and the
    ///   picture disappears entirely with no exception. For a bitmap that really carries alpha use
    ///   <see cref="DrawBitmapAlpha"/>.</para>
    ///
    ///   <para>Warning: why the implementation is <see cref="CreateImage"/> and not <see cref="DrawPixels"/>:
    ///   <c>DrawPixels</c> is for index grids, so the SVG backend emits a small picture as a rectangle per cell and
    ///   embeds a large one anew at each drawing. The D2D method of the same name uses <c>DrawPixels</c> (there it is
    ///   just a bitmap upload), and that implementation must not be moved here.</para>
    ///
    ///   <para>Warning: it draws once and releases with <see cref="ReleaseImage"/>, so calling it every frame copies
    ///   the pixels every time. For a picture drawn repeatedly, the caller should cache the handle.</para>
    /// </remarks>
    procedure DrawBitmap(ABitmap: TBitmap; const ADest: TRect;
      ASmooth: Boolean = True); overload; virtual;
    /// <summary>Draws a VCL <c>TBitmap</c> preserving the alpha channel.</summary>
    /// <remarks>Warning: pixels drawn with GDI often keep alpha 0: sending such a bitmap here makes it all
    ///   transparent and nothing appears. If unsure, use <see cref="DrawBitmap"/> (forced opaque).</remarks>
    procedure DrawBitmapAlpha(ABitmap: TBitmap; const ADest: TRect;
      ASmooth: Boolean = True); virtual;

    /// <summary>Fills a rectangle with a linear gradient of several stops with the axis given directly.</summary>
    /// <param name="AStops">Color stops (at least 2). <c>Offset</c> is 0.0 to 1.0 on the axis.</param>
    /// <param name="AStart">Start point of the axis.</param>
    /// <param name="AEnd">End point of the axis.</param>
    /// <remarks>
    ///   Warning: the base implementation discards the middle stops: the contract has only two-color gradients, so
    ///   only the first and last are used. A backend that must keep all stops overrides it (D2D is native). If a CSS
    ///   multi-color gradient looks like two colors, it is here.
    /// </remarks>
    procedure FillGradientRectPoints(const ARect: TRect;
      const AStops: TArray<TGradientStop>; const AStart, AEnd: TPoint); virtual;

    /// <summary>Fills a rectangle with a radial gradient of several stops.</summary>
    /// <remarks>Warning: the base implementation approximates it with a vertical two-color linear one: the contract
    ///   has no radial. A backend where the shape matters overrides it.</remarks>
    procedure FillRadialGradientEx(const ARect: TRect;
      const AStops: TArray<TGradientStop>; const ACenter: TPoint;
      ARadiusX, ARadiusY: Single); virtual;

    /// <summary>Fills a rectangle by repeating a registered picture as tiles.</summary>
    /// <param name="ATile">The place one copy takes. It is repeated at this size until <c>ARect</c> is covered.
    ///   </param>
    /// <param name="AExtendX">On horizontal overflow: whether to repeat or stretch the edge.</param>
    /// <param name="AExtendY">On vertical overflow.</param>
    /// <remarks>
    ///   Warning: the base implementation repeats DrawImage inside a clip: it is correct on any backend, but drawing
    ///   increases with the number of tiles. A backend that can paint at once with a brush overrides it.
    ///   Warning: a tile size of 0 would be an infinite loop; it is blocked here.
    /// </remarks>
    procedure FillRectImageTiled(const ARect: TRect; AImage: TCanvasImage;
      const ATile: TRect; AExtendX: TBitmapExtend = beWrap;
      AExtendY: TBitmapExtend = beWrap; AAlpha: Single = 1.0); virtual;

    /// <summary>Vertical metrics (px) of the current font.</summary>
    /// <remarks>Warning: the base implementation estimates with <see cref="MeasureText"/>: it is a value from
    ///   measuring and dividing text, not one the font reports. Underline and strikethrough positions differ
    ///   slightly. A backend with exact values overrides it (D2D gets them from DirectWrite).</remarks>
    function  GetFontMetrics: TFontMetrics; virtual;
    /// <summary>How far below <c>Ascent</c> <c>DrawText</c> puts the baseline of the first line (px).</summary>
    /// <remarks>It is the font's line gap (LineGap) plus however much a fallback font mixed into the line enlarges
    ///   it. 0 if neither exists.</remarks>
    /// <param name="AText">Text to draw.</param>
    function  LeadingAbove(const AText: string): Single; virtual;

    /// <summary>Font family of the last <see cref="SetFont"/>. An empty string if never set.</summary>
    function  FontFamily: string; virtual;
    /// <summary>Size (pt) of the last <see cref="SetFont"/>. 0 if never set.</summary>
    function  FontSize: Single; virtual;
    /// <summary>Whether the last <see cref="SetFont"/> was bold. False if never set.</summary>
    /// <remarks>Warning: together with <see cref="FontFamily"/> and <see cref="FontSize"/> it exists to restore the
    ///   font state completely. Missing any of the three makes save/restore half done and the weight of the previous
    ///   element leaks into the next.</remarks>
    function  FontBold: Boolean; virtual;
    /// <summary>Whether the last <see cref="SetFont"/> was italic. False if never set.</summary>
    function  FontItalic: Boolean; virtual;

    /// <summary>Draws the current path with the given dash, caps and join.</summary>
    /// <param name="AStroke">Style made with <see cref="SolidStroke"/>/<see cref="DashStroke"/>.
    ///   <c>DashPattern</c> is in multiples of the line width (not px).</param>
    /// <remarks>
    ///   Warning: the base implementation is an approximation: if there are dashes it passes only to
    ///   <see cref="StrokePathDashed"/>, so the pattern lengths, caps and join are not applied. A backend that must
    ///   draw accurately overrides it (D2D, PDF and SVG all did). Where the approximation remains, the line shape
    ///   differs only on that backend, so check this when adding a new backend.
    /// </remarks>
    procedure StrokePathEx(const AColor: TColorArgb; AWidth: Single;
      const AStroke: TStrokeStyle); virtual;

    /// <summary>Line (VCL color, integer coordinates).</summary>
    /// <remarks>Warning: it applies a 0.5px pixel-center offset: drawn at integer coordinates as they are, a 1px line
    ///   straddles two rows and blurs. The same coordinate convention as <see cref="DrawLineEx"/>.</remarks>
    procedure DrawLine(AX1, AY1, AX2, AY2: Integer; AColor: TColor; AAlpha: Single = 1.0;
      AWidth: Single = 1.0); overload; virtual;
    /// <summary>Draws a line with the given dash, cap and join.</summary>
    procedure DrawLineEx(AX1, AY1, AX2, AY2: Integer; AColor: TColor;
      const AStroke: TStrokeStyle; AAlpha: Single = 1.0; AWidth: Single = 1.0); virtual;
    /// <summary>Draws a rectangle outline with the given dash, cap and join.</summary>
    procedure DrawRectEx(const ARect: TRect; AColor: TColor;
      const AStroke: TStrokeStyle; AAlpha: Single = 1.0; AWidth: Single = 1.0); virtual;
    /// <summary>Draws a rounded rectangle outline with the given dash, cap and join.</summary>
    procedure DrawRoundRectOutlineEx(const ARect: TRect; ARadius: Integer; AColor: TColor;
      const AStroke: TStrokeStyle; AAlpha: Single = 1.0; AWidth: Single = 1.0); virtual;
    /// <summary>Ellipse outline.</summary>
    procedure DrawEllipse(const ARect: TRect; AColor: TColor; AAlpha: Single = 1.0;
      AWidth: Single = 1.0); overload; virtual;
    /// <summary>Ellipse outline, floating-point version.</summary>
    /// <remarks>The coordinates are used as given. The integer version reduces the radius by half the stroke width so
    /// the stroke does not go outside the rectangle and get cut, but this version does not.</remarks>
    /// <param name="ARect">Bounding rectangle of the ellipse the center line of the stroke passes through.</param>
    /// <param name="AColor">Line color (including alpha).</param>
    /// <param name="AWidth">Line width.</param>
    procedure DrawEllipse(const ARect: TRectF; const AColor: TColorArgb; AWidth: Single = 1.0); overload; virtual;
    /// <summary>Fills with <see cref="Brush"/> only (no outline).</summary>
    /// <remarks>The version without a color argument reads the persistent state. Nothing is done if
    ///   <c>Brush.Visible</c> is False.</remarks>
    /// <param name="ARect">Target rectangle.</param>
    procedure FillRect(const ARect: TRect); overload;
    /// <summary>Rectangle fill (VCL color).</summary>
    procedure FillRect(const ARect: TRect; AColor: TColor; AAlpha: Single = 1.0);
      overload; virtual;
    /// <summary>Circle fill (VCL color).</summary>
    procedure FillCircle(ACX, ACY, ARadius: Integer; AColor: TColor;
      AAlpha: Single = 1.0); overload; virtual;
    /// <summary>Draws text relative to the top left (VCL color).</summary>
    /// <remarks>Warning: the base does not interpret <c>&amp;</c> as an accelerator: the contract has no way to
    ///   underline only one character. D2D overrides it to interpret it.</remarks>
    procedure DrawText(const AText: string; AX, AY: Integer; AColor: TColor;
      AAlpha: Single = 1.0); overload; virtual;

    /// <summary>Draws text inside a rectangle. Vertically always centered, horizontally <c>AAlignment</c>.</summary>
    /// <param name="APadding">Inner margin on both left and right. The width available for text is
    ///   <c>ARect.Width - 2 * APadding</c>.</param>
    /// <param name="ATrimming">If True, a single line cut to <c>…</c> when overflowing.
    ///   If False, wraps by words.</param>
    /// <param name="AUnderline">Underline the whole text.</param>
    /// <param name="AStrikeOut">Strikethrough the whole text.</param>
    /// <remarks>
    ///   <para>Warning: <c>&amp;</c> is only removed: the base has no way to underline only one character. A backend
    ///   that needs the accelerator underline overrides it (D2D does).</para>
    ///
    ///   <para>Warning: the underline and strikethrough positions of the base are approximations: font metrics
    ///   (underlinePosition and so on) are not in the contract, so they are placed by a ratio of the text height.
    ///   </para>
    /// </remarks>
    procedure DrawTextRect(const ARect: TRect; const AText: string; AAlignment: TAlignment;
      AColor: TColor; AAlpha: Single = 1.0; APadding: Integer = 4; ATrimming: Boolean = True;
      AUnderline: Boolean = False; AStrikeOut: Boolean = False); virtual;

    /// <summary>Draws text with a glow (neon) spreading along its shape behind it. The blur is matched to the font
/// height.</summary>
    /// <param name="AColor">Text color.</param>
    /// <param name="AGlowColor">Glow color. With <c>clNone</c> only the text is drawn.</param>
    procedure DrawGlowText(const ARect: TRect; const AText: string; AAlignment: TAlignment;
      AColor, AGlowColor: TColor); overload;
    /// <summary>Draws text with a glow (neon) spreading along its shape behind it.</summary>
    /// <param name="ARect">Where the text goes. The text comes out at the same place as with
    ///   <see cref="DrawTextRect"/>, and the glow spreads outside it too (use <c>PushClip</c> to confine it).
    ///   </param>
    /// <param name="AColor">Text color.</param>
    /// <param name="AGlowColor">Glow color. With <c>clNone</c> only the text is drawn.</param>
    /// <param name="ABlur">Gaussian standard deviation (canvas units, the same as <c>DrawShadow</c>). The glow
    ///   spreads up to three times this. If 0 or less, or not a number, only the text is drawn; above
    ///   <c>GLOW_BLUR_MAX</c> it is taken as that value.</param>
    /// <param name="AIntensity">Glow intensity. 1 is the blur as it is, 2 is two layers. If 0 or less, or not a
    ///   number, only the text is drawn; above <c>GLOW_INTENSITY_MAX</c> it is taken as that value.</param>
    /// <param name="AAlpha">Opacity of both text and glow.</param>
    /// <remarks>
    ///   D2D canvases (screen, bitmap, printing) remember the blurred shape: with the same text, font and size,
    ///   changing color, intensity or position does not blur again. SVG writes it with <c>filter</c>. Other surfaces
    ///   draw only the text.
    /// </remarks>
    procedure DrawGlowText(const ARect: TRect; const AText: string; AAlignment: TAlignment;
      AColor, AGlowColor: TColor; ABlur: Single; AIntensity: Single = 1.0; AAlpha: Single = 1.0;
      APadding: Integer = 4; ATrimming: Boolean = True; AUnderline: Boolean = False;
      AStrikeOut: Boolean = False); overload;

    /// <summary>Text width (integer, rounded up).</summary>
    /// <remarks>Warning: measured with <see cref="MeasureText"/> and rounded up: rounding down cuts off the last
    ///   character.</remarks>
    function  TextWidth(const AText: string): Integer; virtual;
    /// <summary>Text height (integer, rounded up).</summary>
    function  TextHeight(const AText: string): Integer; virtual;

    /// <summary>Total height (px) when wrapped by words within the given width.</summary>
    /// <param name="AText">String to measure.</param>
    /// <param name="AMaxWidth">Wrap width (px).</param>
    /// <returns>Number of wrapped lines × line height.</returns>
    /// <remarks>Warning: the base implementation wraps the same way as <see cref="DrawTextRect"/>: if the two
    ///   diverge, the measured height and the drawn height differ and text sticks out of the box.
    ///   A backend with a layout engine such as DirectWrite overrides it.</remarks>
    function  TextHeightForWidth(const AText: string; AMaxWidth: Integer): Integer; virtual;

    /// <summary>
    ///   Measures the cumulative width per character. Result <c>[i]</c> is the width (px) from the start of the string
    ///   to the <c>i+1</c>th character, and the last element equals the width of <see cref="MeasureText"/>.
    /// </summary>
    /// <param name="AText">String to measure. An empty array if empty.</param>
    /// <returns>Array of cumulative widths of length <c>Length(AText)</c>.</returns>
    /// <remarks>
    ///   Warning: measuring one character at a time and adding is wrong. Because of kerning and letter spacing a
    ///   partial sum does not equal the whole (the <c>GetTextExtentExPoint</c> comment from the GDI days, saying
    ///   "characters are compressed on some devices", is about this). Line break positions, caret coordinates and
    ///   justification all hang on this array, so the backend must measure it at once.
    ///
    ///   <para>The base implementation calls <c>MeasureText</c> on growing prefixes: correct on any backend, but
    ///   proportional to the square of the character count. A backend with per-character metrics overrides it (D2D
    ///   gets DirectWrite cluster metrics at once).</para>
    /// </remarks>
    function  MeasureCharWidths(const AText: string): TArray<Single>; virtual;

    /// <summary>Counts the characters that fit in the given width.</summary>
    /// <param name="AText">String to measure.</param>
    /// <param name="AMaxWidth">Allowed width (px).</param>
    /// <returns>Number of characters that fit. 0 if not even one fits, <c>Length(AText)</c> if all fit.</returns>
    /// <remarks>Judged on top of <see cref="MeasureCharWidths"/>, so backends need no separate implementation.
    /// </remarks>
    function  MeasureFitCount(const AText: string; const AMaxWidth: Single): Integer; virtual;
  end;

/// <summary>Default solid stroke (flat cap, miter join).</summary>
function SolidStroke: TStrokeStyle;
/// <summary>Dash stroke. ADashes alternates line and gap lengths as multiples of the line width (for example
/// [4, 4]).</summary>
function DashStroke(const ADashes: array of Single): TStrokeStyle;

/// <summary>Converts a VCL <c>TColor</c> plus a separate alpha into ARGB packed form.
///   <para>This is the only boundary between the two color models, so only this needs to be exact:</para>
///   <list type="bullet">
///     <item><c>TColor</c> is <c>$00BBGGRR</c> and ARGB is <c>$AARRGGBB</c>: R/B are swapped.</item>
///     <item>System colors such as <c>clBtnFace</c> have an index in the high byte, so they must first be resolved
///       to real RGB with <c>ColorToRGB</c>.</item>
///   </list></summary>
/// <param name="AColor">VCL color (including system colors).</param>
/// <param name="AAlpha">Opacity 0.0 to 1.0. Clamped if out of range.</param>
/// <returns>ARGB packed color.</returns>
function ToArgb(AColor: TColor; AAlpha: Single = 1.0): TColorArgb;

/// <summary>Wraps a raw value already packed as <c>$AARRGGBB</c> as it is.
///   Do not pass a VCL <c>TColor</c>: the byte order differs and colors are reversed.
///   To make one from a <c>TColor</c>, always use <see cref="ToArgb"/>.</summary>
/// <param name="AValue">32-bit value already packed in ARGB order.</param>
/// <returns><c>TColorArgb</c> holding the same value.</returns>
function Argb(AValue: Cardinal): TColorArgb;

/// <summary>Returns the VCL <c>TColor</c> and alpha from an ARGB packed color.
///   It is a lossy direction, so do not use it at the canvas boundary; use it only where it meets an existing VCL
///   API.</summary>
/// <param name="AArgb">ARGB packed color.</param>
/// <param name="AAlpha">Extracted opacity 0.0 to 1.0.</param>
/// <returns>VCL color with alpha removed.</returns>
function SplitArgb(AArgb: TColorArgb; out AAlpha: Single): TColor;

implementation

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Math;
{$ENDREGION}

{ 경로 헬퍼 — 선언 위치보다 앞에서 쓰이므로 여기에 forward 로 알린다. }
procedure PathEllipse(ACanvas: TCanvasBase; const ARect: TRectF); forward;
procedure PathRoundRect(ACanvas: TCanvasBase; const ARect: TRectF; ARadius: Single); forward;

const
  // WCAG 상 흑/백과의 대비가 같아지는 상대 휘도 분기점 sqrt(1.05*0.05)-0.05 ≈ 0.179.
  LUMINANCE_DARK_PIVOT = 0.179;

{$REGION 'TColorArgb helpers'}
// 0.0~1.0 로 클램프한다.
function ClampF01(const AValue: Single): Single;
begin
  if AValue < 0.0 then
  begin
    Result := 0.0;
  end
  else
  if AValue > 1.0 then
  begin
    Result := 1.0;
  end
  else
  begin
    Result := AValue;
  end;
end;

// 0~255 정수로 클램프한다.
function ClampByte(const AValue: Integer): Byte;
begin
  if AValue < 0 then
  begin
    Result := 0;
  end
  else
  if AValue > 255 then
  begin
    Result := 255;
  end
  else
  begin
    Result := Byte(AValue);
  end;
end;

// sRGB 성분(0~1)을 선형 광량으로 변환한다(WCAG 감마 확장).
function SrgbToLinear(const AC: Single): Single;
begin
  if AC <= 0.03928 then
  begin
    Result := AC / 12.92;
  end
  else
  begin
    Result := Power((AC + 0.055) / 1.055, 2.4);
  end;
end;

// RGB(0~1)에서 색상(Hue, 0~360)을 계산한다. HSV/HSL 공용.
function HueFromRGB(const AR, AG, AB, AMax, ADelta: Single): Single;
begin
  if SameValue(ADelta, 0.0) then
  begin
    Result := 0.0;
    Exit;
  end;

  var LHue: Single;
  if SameValue(AMax, AR) then
  begin
    LHue := 60.0 * ((AG - AB) / ADelta);
  end
  else
  if SameValue(AMax, AG) then
  begin
    LHue := 60.0 * ((AB - AR) / ADelta + 2.0);
  end
  else
  begin
    LHue := 60.0 * ((AR - AG) / ADelta + 4.0);
  end;

  if LHue < 0.0 then
  begin
    LHue := LHue + 360.0;
  end;

  Result := LHue;
end;

// '$' 없는 16진 문자열을 Cardinal 로 파싱한다(형식·범위 검증).
function TryHexToCardinal(const AHex: string; out AValue: Cardinal): Boolean;
begin
  var LValue: Int64 := 0;
  Result := (AHex <> '') and TryStrToInt64('$' + AHex, LValue) and
    (LValue >= 0) and (LValue <= Int64($FFFFFFFF));
  if Result then
  begin
    AValue := Cardinal(LValue);
  end;
end;
{$ENDREGION}

{$REGION 'TColorArgb'}
class function TColorArgb.FromColor(AColor: TColor): TColorArgb;
begin
  // 시스템 색(clWindow 등)은 상위 바이트가 인덱스라 ColorToRGB 로 실제 RGB 로 해석한다.
  var LRgb := Cardinal(ColorToRGB(AColor));
  Result := TColorArgb.FromARGB(255, LRgb and $FF, (LRgb shr 8) and $FF, (LRgb shr 16) and $FF);
end;

class function TColorArgb.FromRGB(AR, AG, AB: Byte): TColorArgb;
begin
  Result := TColorArgb.FromARGB(255, AR, AG, AB);
end;

class function TColorArgb.FromRGBA(AR, AG, AB, AA: Byte): TColorArgb;
begin
  Result := TColorArgb.FromARGB(AA, AR, AG, AB);
end;

class function TColorArgb.FromARGB(AA, AR, AG, AB: Byte): TColorArgb;
begin
  Result.Value := (Cardinal(AA) shl 24) or (Cardinal(AR) shl 16) or
    (Cardinal(AG) shl 8) or Cardinal(AB);
end;

class function TColorArgb.FromValue(AValue: Cardinal): TColorArgb;
begin
  Result.Value := AValue;
end;

class function TColorArgb.FromHSV(AH, ASat, AV: Single; AAlpha: Byte): TColorArgb;
begin
  var LH := AH - Floor(AH / 360.0) * 360.0;   // 0~360 으로 감싼다.
  var LS := ClampF01(ASat);
  var LV := ClampF01(AV);

  var LC := LV * LS;
  var LHp := LH / 60.0;
  var LX := LC * (1.0 - Abs(Frac(LHp / 2.0) * 2.0 - 1.0));
  var LM := LV - LC;

  var LR := 0.0;
  var LG := 0.0;
  var LB := 0.0;
  case Trunc(LHp) of
    0:
      begin
        LR := LC;
        LG := LX;
      end;
    1:
      begin
        LR := LX;
        LG := LC;
      end;
    2:
      begin
        LG := LC;
        LB := LX;
      end;
    3:
      begin
        LG := LX;
        LB := LC;
      end;
    4:
      begin
        LR := LX;
        LB := LC;
      end;
  else
    begin
      LR := LC;
      LB := LX;
    end;
  end;

  Result := TColorArgb.FromARGB(AAlpha,
    ClampByte(Round((LR + LM) * 255.0)),
    ClampByte(Round((LG + LM) * 255.0)),
    ClampByte(Round((LB + LM) * 255.0)));
end;

class function TColorArgb.FromHSL(AH, ASat, AL: Single; AAlpha: Byte): TColorArgb;
begin
  var LH := AH - Floor(AH / 360.0) * 360.0;
  var LS := ClampF01(ASat);
  var LL := ClampF01(AL);

  var LC := (1.0 - Abs(2.0 * LL - 1.0)) * LS;
  var LHp := LH / 60.0;
  var LX := LC * (1.0 - Abs(Frac(LHp / 2.0) * 2.0 - 1.0));
  var LM := LL - LC / 2.0;

  var LR := 0.0;
  var LG := 0.0;
  var LB := 0.0;
  case Trunc(LHp) of
    0:
      begin
        LR := LC;
        LG := LX;
      end;
    1:
      begin
        LR := LX;
        LG := LC;
      end;
    2:
      begin
        LG := LC;
        LB := LX;
      end;
    3:
      begin
        LG := LX;
        LB := LC;
      end;
    4:
      begin
        LR := LX;
        LB := LC;
      end;
  else
    begin
      LR := LC;
      LB := LX;
    end;
  end;

  Result := TColorArgb.FromARGB(AAlpha,
    ClampByte(Round((LR + LM) * 255.0)),
    ClampByte(Round((LG + LM) * 255.0)),
    ClampByte(Round((LB + LM) * 255.0)));
end;

class function TColorArgb.FromHex(const AHex: string): TColorArgb;
begin
  var LHex := AHex.Trim;
  if LHex.StartsWith('#') then
  begin
    LHex := LHex.Substring(1);
  end;

  var LCard: Cardinal := 0;
  case LHex.Length of
    3:
      begin
        // #RGB → RRGGBB 확장(불투명).
        var LExpanded := string(LHex.Chars[0]) + LHex.Chars[0] +
          LHex.Chars[1] + LHex.Chars[1] + LHex.Chars[2] + LHex.Chars[2];
        if TryHexToCardinal(LExpanded, LCard) then
        begin
          Result.Value := $FF000000 or LCard;
        end
        else
        begin
          Result.Value := 0;
        end;
      end;
    6:
      begin
        if TryHexToCardinal(LHex, LCard) then
        begin
          Result.Value := $FF000000 or LCard;
        end
        else
        begin
          Result.Value := 0;
        end;
      end;
    8:
      begin
        if TryHexToCardinal(LHex, LCard) then
        begin
          Result.Value := LCard;
        end
        else
        begin
          Result.Value := 0;
        end;
      end;
  else
    Result.Value := 0;   // 알 수 없는 길이 → 투명
  end;
end;

class function TColorArgb.FromGray(AGray: Byte; AAlpha: Byte): TColorArgb;
begin
  Result := TColorArgb.FromARGB(AAlpha, AGray, AGray, AGray);
end;

class function TColorArgb.Transparent: TColorArgb;
begin
  Result.Value := $00000000;
end;

class function TColorArgb.White: TColorArgb;
begin
  Result.Value := $FFFFFFFF;
end;

class function TColorArgb.Black: TColorArgb;
begin
  Result.Value := $FF000000;
end;

function TColorArgb.A: Byte;
begin
  Result := (Value shr 24) and $FF;
end;

function TColorArgb.R: Byte;
begin
  Result := (Value shr 16) and $FF;
end;

function TColorArgb.G: Byte;
begin
  Result := (Value shr 8) and $FF;
end;

function TColorArgb.B: Byte;
begin
  Result := Value and $FF;
end;

function TColorArgb.AlphaF: Single;
begin
  Result := A / 255;
end;

function TColorArgb.RedF: Single;
begin
  Result := R / 255;
end;

function TColorArgb.GreenF: Single;
begin
  Result := G / 255;
end;

function TColorArgb.BlueF: Single;
begin
  Result := B / 255;
end;

function TColorArgb.ToColor: TColor;
begin
  Result := TColor(R or (G shl 8) or (B shl 16));   // ARGB → BGR
end;

function TColorArgb.ToHex(AWithAlpha: Boolean): string;
begin
  if AWithAlpha then
  begin
    Result := '#' + IntToHex(Value, 8);
  end
  else
  begin
    Result := '#' + IntToHex(Value and $00FFFFFF, 6);
  end;
end;

procedure TColorArgb.ToHSV(out AH, ASat, AV: Single);
begin
  var LR := RedF;
  var LG := GreenF;
  var LB := BlueF;

  var LMax := Max(LR, Max(LG, LB));
  var LMin := Min(LR, Min(LG, LB));
  var LDelta := LMax - LMin;

  AV := LMax;
  if SameValue(LMax, 0.0) then
  begin
    ASat := 0.0;
  end
  else
  begin
    ASat := LDelta / LMax;
  end;

  AH := HueFromRGB(LR, LG, LB, LMax, LDelta);
end;

procedure TColorArgb.ToHSL(out AH, ASat, AL: Single);
begin
  var LR := RedF;
  var LG := GreenF;
  var LB := BlueF;

  var LMax := Max(LR, Max(LG, LB));
  var LMin := Min(LR, Min(LG, LB));
  var LDelta := LMax - LMin;

  AL := (LMax + LMin) / 2.0;
  if SameValue(LDelta, 0.0) then
  begin
    ASat := 0.0;
  end
  else
  begin
    ASat := LDelta / (1.0 - Abs(2.0 * AL - 1.0));
  end;

  AH := HueFromRGB(LR, LG, LB, LMax, LDelta);
end;

function TColorArgb.WithAlpha(AAlpha: Byte): TColorArgb;
begin
  Result := TColorArgb.FromARGB(AAlpha, R, G, B);
end;

function TColorArgb.WithAlphaF(AAlpha: Single): TColorArgb;
begin
  Result := WithAlpha(ClampByte(Round(ClampF01(AAlpha) * 255.0)));
end;

function TColorArgb.WithOpacity(AOpacity: Single): TColorArgb;
begin
  Result := WithAlphaF(AOpacity);
end;

function TColorArgb.WithRed(AValue: Byte): TColorArgb;
begin
  Result := TColorArgb.FromARGB(A, AValue, G, B);
end;

function TColorArgb.WithGreen(AValue: Byte): TColorArgb;
begin
  Result := TColorArgb.FromARGB(A, R, AValue, B);
end;

function TColorArgb.WithBlue(AValue: Byte): TColorArgb;
begin
  Result := TColorArgb.FromARGB(A, R, G, AValue);
end;

function TColorArgb.Lighten(AAmount: Single): TColorArgb;
begin
  var LH: Single;
  var LS: Single;
  var LL: Single;
  ToHSL(LH, LS, LL);
  Result := TColorArgb.FromHSL(LH, LS, ClampF01(LL + AAmount), A);
end;

function TColorArgb.Darken(AAmount: Single): TColorArgb;
begin
  var LH: Single;
  var LS: Single;
  var LL: Single;
  ToHSL(LH, LS, LL);
  Result := TColorArgb.FromHSL(LH, LS, ClampF01(LL - AAmount), A);
end;

function TColorArgb.Saturate(AAmount: Single): TColorArgb;
begin
  var LH: Single;
  var LS: Single;
  var LL: Single;
  ToHSL(LH, LS, LL);
  Result := TColorArgb.FromHSL(LH, ClampF01(LS + AAmount), LL, A);
end;

function TColorArgb.Desaturate(AAmount: Single): TColorArgb;
begin
  var LH: Single;
  var LS: Single;
  var LL: Single;
  ToHSL(LH, LS, LL);
  Result := TColorArgb.FromHSL(LH, ClampF01(LS - AAmount), LL, A);
end;

function TColorArgb.Grayscale: TColorArgb;
begin
  var LGray := ClampByte(Round(0.2126 * R + 0.7152 * G + 0.0722 * B));
  Result := TColorArgb.FromARGB(A, LGray, LGray, LGray);
end;

function TColorArgb.Invert: TColorArgb;
begin
  Result := TColorArgb.FromARGB(A, 255 - R, 255 - G, 255 - B);
end;

function TColorArgb.Premultiply: TColorArgb;
begin
  var LA := AlphaF;
  Result := TColorArgb.FromARGB(A,
    ClampByte(Round(R * LA)),
    ClampByte(Round(G * LA)),
    ClampByte(Round(B * LA)));
end;

function TColorArgb.Blend(const AOther: TColorArgb; AT: Single): TColorArgb;
begin
  var LT := ClampF01(AT);
  Result := TColorArgb.FromARGB(
    ClampByte(Round(A + (AOther.A - A) * LT)),
    ClampByte(Round(R + (AOther.R - R) * LT)),
    ClampByte(Round(G + (AOther.G - G) * LT)),
    ClampByte(Round(B + (AOther.B - B) * LT)));
end;

function TColorArgb.Mix(const AOther: TColorArgb; AT: Single): TColorArgb;
begin
  Result := Blend(AOther, AT);
end;

function TColorArgb.AlphaBlend(const AOver: TColorArgb): TColorArgb;
begin
  var LoA := AOver.AlphaF;
  var LsA := AlphaF;
  var LoutA := LoA + LsA * (1.0 - LoA);
  if SameValue(LoutA, 0.0) then
  begin
    Result.Value := 0;
    Exit;
  end;

  Result := TColorArgb.FromARGB(
    ClampByte(Round(LoutA * 255.0)),
    ClampByte(Round((AOver.R * LoA + R * LsA * (1.0 - LoA)) / LoutA)),
    ClampByte(Round((AOver.G * LoA + G * LsA * (1.0 - LoA)) / LoutA)),
    ClampByte(Round((AOver.B * LoA + B * LsA * (1.0 - LoA)) / LoutA)));
end;

function TColorArgb.Over(const ABg: TColorArgb): TColorArgb;
begin
  Result := ABg.AlphaBlend(Self);
end;

function TColorArgb.Luminance: Single;
begin
  Result := 0.2126 * SrgbToLinear(RedF) +
    0.7152 * SrgbToLinear(GreenF) +
    0.0722 * SrgbToLinear(BlueF);
end;

function TColorArgb.IsDark: Boolean;
begin
  Result := Luminance < LUMINANCE_DARK_PIVOT;
end;

function TColorArgb.IsLight: Boolean;
begin
  Result := not IsDark;
end;

function TColorArgb.ContrastRatio(const AOther: TColorArgb): Single;
begin
  var L1 := Luminance;
  var L2 := AOther.Luminance;
  if L1 < L2 then
  begin
    var LTmp := L1;
    L1 := L2;
    L2 := LTmp;
  end;

  Result := (L1 + 0.05) / (L2 + 0.05);
end;

function TColorArgb.Equals(const AOther: TColorArgb): Boolean;
begin
  Result := Value = AOther.Value;
end;

class operator TColorArgb.Equal(const ALeft, ARight: TColorArgb): Boolean;
begin
  Result := ALeft.Value = ARight.Value;
end;

class operator TColorArgb.NotEqual(const ALeft, ARight: TColorArgb): Boolean;
begin
  Result := ALeft.Value <> ARight.Value;
end;
{$ENDREGION}

{$REGION 'TCanvasBase'}

{ ---- VCL 식 편의 계층 ----
  주의: 전부 <b>원시 명령으로 풀어</b> 둔다 — 백엔드마다 다시 짜지 않는다. }

procedure TCanvasBase.DrawRect(const ARect: TRect; AColor: TColor;
  AAlpha, AWidth: Single);
begin
  StrokeRect(TRectF(ARect), ToArgb(AColor, AAlpha), AWidth);
end;

procedure TCanvasBase.DrawHLine(AX1, AX2, AY: Integer; AColor: TColor;
  AAlpha, AWidth: Single);
begin
  DrawLine(AX1, AY, AX2, AY, ToArgb(AColor, AAlpha), AWidth);
end;

procedure TCanvasBase.DrawVLine(AX, AY1, AY2: Integer; AColor: TColor;
  AAlpha, AWidth: Single);
begin
  DrawLine(AX, AY1, AX, AY2, ToArgb(AColor, AAlpha), AWidth);
end;

{ 타원 경로 — 4분원을 3차 베지어로 근사(최대 오차 0.03% 미만).
  주의: 채우기(FillEllipse)와 테두리(DrawEllipse)가 <b>같은</b> 헬퍼를 써야 두 모양이 겹친다.
  따로 만들면 한쪽만 고쳐지는 날 테두리가 채움 밖으로 삐져나온다. }
procedure PathEllipse(ACanvas: TCanvasBase; const ARect: TRectF);
begin
  var LCx := (ARect.Left + ARect.Right) / 2;
  var LCy := (ARect.Top + ARect.Bottom) / 2;
  var LRx := ARect.Width / 2;
  var LRy := ARect.Height / 2;
  var LKx := LRx * 0.5522847;
  var LKy := LRy * 0.5522847;

  ACanvas.BeginPath;
  ACanvas.MoveTo(LCx - LRx, LCy);
  ACanvas.BezierTo(LCx - LRx, LCy - LKy, LCx - LKx, LCy - LRy, LCx, LCy - LRy);
  ACanvas.BezierTo(LCx + LKx, LCy - LRy, LCx + LRx, LCy - LKy, LCx + LRx, LCy);
  ACanvas.BezierTo(LCx + LRx, LCy + LKy, LCx + LKx, LCy + LRy, LCx, LCy + LRy);
  ACanvas.BezierTo(LCx - LKx, LCy + LRy, LCx - LRx, LCy + LKy, LCx - LRx, LCy);
  ACanvas.ClosePath;
end;

{ 둥근 사각형 경로 — 채우기와 테두리가 같은 모양을 써야 어긋나지 않는다. }
procedure PathRoundRect(ACanvas: TCanvasBase; const ARect: TRectF; ARadius: Single);
begin
  var LR := ARadius;
  if LR > ARect.Width / 2 then
  begin
    LR := ARect.Width / 2;
  end;

  if LR > ARect.Height / 2 then
  begin
    LR := ARect.Height / 2;
  end;

  if LR <= 0 then
  begin
    ACanvas.BeginPath;
    ACanvas.MoveTo(ARect.Left, ARect.Top);
    ACanvas.LineTo(ARect.Right, ARect.Top);
    ACanvas.LineTo(ARect.Right, ARect.Bottom);
    ACanvas.LineTo(ARect.Left, ARect.Bottom);
    ACanvas.ClosePath;

    Exit;
  end;

  { 주의: 원의 4분 호를 베지어로 근사하는 계수. 직접 계산하면 모서리가 미묘하게 각진다. }
  var LK := LR * 0.5522847;

  ACanvas.BeginPath;
  ACanvas.MoveTo(ARect.Left + LR, ARect.Top);
  ACanvas.LineTo(ARect.Right - LR, ARect.Top);
  ACanvas.BezierTo(ARect.Right - LR + LK, ARect.Top, ARect.Right, ARect.Top + LR - LK,
    ARect.Right, ARect.Top + LR);
  ACanvas.LineTo(ARect.Right, ARect.Bottom - LR);
  ACanvas.BezierTo(ARect.Right, ARect.Bottom - LR + LK, ARect.Right - LR + LK, ARect.Bottom,
    ARect.Right - LR, ARect.Bottom);
  ACanvas.LineTo(ARect.Left + LR, ARect.Bottom);
  ACanvas.BezierTo(ARect.Left + LR - LK, ARect.Bottom, ARect.Left, ARect.Bottom - LR + LK,
    ARect.Left, ARect.Bottom - LR);
  ACanvas.LineTo(ARect.Left, ARect.Top + LR);
  ACanvas.BezierTo(ARect.Left, ARect.Top + LR - LK, ARect.Left + LR - LK, ARect.Top,
    ARect.Left + LR, ARect.Top);
  ACanvas.ClosePath;
end;

{$REGION 'TStrokeStyle'}
class operator TStrokeStyle.Initialize(out ADest: TStrokeStyle);
begin
  { SolidStroke 와 동일한 기본값 — var 블록에서 초기화 없이 선언해도(M-3)
    MiterLimit 등이 쓰레기값으로 남지 않게 한다. }
  ADest.DashPattern := nil;
  ADest.DashOffset := 0;
  ADest.StartCap := csFlat;
  ADest.EndCap := csFlat;
  ADest.LineJoin := ljMiter;
  ADest.MiterLimit := 10;
end;

function SolidStroke: TStrokeStyle;
begin
  Result.DashPattern := nil;
  Result.DashOffset := 0;
  Result.StartCap := csFlat;
  Result.EndCap := csFlat;
  Result.LineJoin := ljMiter;
  Result.MiterLimit := 10;
end;

function DashStroke(const ADashes: array of Single): TStrokeStyle;
begin
  Result := SolidStroke;

  SetLength(Result.DashPattern, Length(ADashes));
  for var I := 0 to High(ADashes) do
  begin
    Result.DashPattern[I] := ADashes[I];
  end;
end;
{$ENDREGION}

{$REGION 'TMatrix'}
class function TMatrix.Identity: TMatrix;
begin
  Result.M11 := 1;
  Result.M12 := 0;
  Result.M21 := 0;
  Result.M22 := 1;
  Result.DX := 0;
  Result.DY := 0;
end;

class function TMatrix.Translation(ADX, ADY: Single): TMatrix;
begin
  Result := TMatrix.Identity;
  Result.DX := ADX;
  Result.DY := ADY;
end;

class function TMatrix.Scaling(ASX, ASY: Single): TMatrix;
begin
  Result := TMatrix.Identity;
  Result.M11 := ASX;
  Result.M22 := ASY;
end;

class function TMatrix.Rotation(ADegrees, ACX, ACY: Single): TMatrix;
begin
  var LRad := DegToRad(ADegrees);
  var LSin := Sin(LRad);
  var LCos := Cos(LRad);

  Result.M11 := LCos;
  Result.M12 := LSin;
  Result.M21 := -LSin;
  Result.M22 := LCos;

  { 중심 기준 회전 = 원점으로 옮김 → 회전 → 되돌림. 그 합성의 이동 성분이 이것이다. }
  Result.DX := ACX - ACX * LCos + ACY * LSin;
  Result.DY := ACY - ACX * LSin - ACY * LCos;
end;

function TMatrix.Concat(const AOuter: TMatrix): TMatrix;
begin
  Result.M11 := M11 * AOuter.M11 + M12 * AOuter.M21;
  Result.M12 := M11 * AOuter.M12 + M12 * AOuter.M22;
  Result.M21 := M21 * AOuter.M11 + M22 * AOuter.M21;
  Result.M22 := M21 * AOuter.M12 + M22 * AOuter.M22;
  Result.DX := DX * AOuter.M11 + DY * AOuter.M21 + AOuter.DX;
  Result.DY := DX * AOuter.M12 + DY * AOuter.M22 + AOuter.DY;
end;
{$ENDREGION}

procedure TCanvasBase.RotateAround(ACX, ACY, ADegrees: Single);
begin
  PushTransform(TMatrix.Rotation(ADegrees, ACX, ACY));
end;

procedure TCanvasBase.TranslateBy(ADX, ADY: Single);
begin
  PushTransform(TMatrix.Translation(ADX, ADY));
end;

procedure TCanvasBase.ScaleBy(ASX, ASY: Single);
begin
  PushTransform(TMatrix.Scaling(ASX, ASY));
end;

procedure TCanvasBase.PushClipRoundRect(const ARect: TRectF; ARadius: Single);
begin
  if ARadius <= 0 then
  begin
    PushClip(ARect);
    Exit;
  end;

  { PathRoundRect 가 BeginPath 부터 한다 — 여기서 버퍼가 덮이는 것이
    선언부 주의: 가 말하는 그 차이다. }
  PathRoundRect(Self, ARect, ARadius);
  PushClipPath;
end;

procedure TCanvasBase.DrawTextRect(const ARect: TRect; const AText: string;
  AAlignment: TAlignment; AColor: TColor; AAlpha: Single; APadding: Integer;
  ATrimming: Boolean; AUnderline, AStrikeOut: Boolean);
const
  ELLIPSIS = '…';
var
  LLines: TArray<string>;
begin
  if AText = '' then
  begin
    Exit;
  end;

  { 주의: 패딩은 좌우 <b>양쪽</b>에 먹는다. 한쪽만 빼면 오른쪽 글자가 여백을 파고든다. }
  var LLeft := ARect.Left + APadding;
  var LRight := ARect.Right - APadding;
  var LAvail := LRight - LLeft;
  if (LAvail <= 0) or (ARect.Height <= 0) then
  begin
    Exit;
  end;

  { 주의: '&' 는 지우기만 한다 — 선언부 주의: 참조. '&&' 는 글자 '&' 다. }
  var LText := StringReplace(AText, '&&', #1, [rfReplaceAll]);
  LText := StringReplace(LText, '&', '', [rfReplaceAll]);
  LText := StringReplace(LText, #1, '&', [rfReplaceAll]);

  if ATrimming then
  begin
    { 한 줄 — 넘치면 뒤에서부터 줄이고 … 를 붙인다. }
    if MeasureText(LText).cx > LAvail then
    begin
      var LDots := MeasureText(ELLIPSIS).cx;
      while (LText <> '') and (MeasureText(LText).cx + LDots > LAvail) do
      begin
        Delete(LText, Length(LText), 1);
      end;

      LText := LText + ELLIPSIS;
    end;

    LLines := [LText];
  end
  else
  begin
    { 낱말 단위 줄바꿈 — 한 낱말이 통째로 넘치면 그 줄에 혼자 둔다(잘라 내지 않는다). }
    LLines := [];
    var LCur := '';
    for var LWord in LText.Split([' '], TStringSplitOptions.None) do
    begin
      var LTry := LCur;
      if LTry <> '' then
      begin
        LTry := LTry + ' ';
      end;

      LTry := LTry + LWord;

      if (LCur <> '') and (MeasureText(LTry).cx > LAvail) then
      begin
        LLines := LLines + [LCur];
        LCur := LWord;
      end
      else
      begin
        LCur := LTry;
      end;
    end;

    LLines := LLines + [LCur];
  end;

  var LLineH := MeasureText('Ag').cy;
  if LLineH <= 0 then
  begin
    Exit;
  end;

  { 세로 가운데 — 줄 묶음 전체를 기준으로 놓는다(줄마다 따로 놓으면 겹친다). }
  var LTop := ARect.Top + (ARect.Height - LLineH * Length(LLines)) / 2;
  var LArgb := ToArgb(AColor, AAlpha);

  { 넘치는 줄이 사각형 밖으로 새지 않게 잘라 둔다 — 세로 가운데라 위아래 양쪽으로 샌다. }
  PushClip(TRectF(ARect));
  try
    for var I := 0 to High(LLines) do
    begin
      var LW := MeasureText(LLines[I]).cx;
      var LY := LTop + I * LLineH;

      { 주의: 타입을 적는다 — LLeft 가 Integer 라 추론에 맡기면 정수가 되어, 가운데 정렬의
        나눗셈에서 E2010 이 난다(고쳐도 반올림으로 한 픽셀씩 어긋난다). }
      var LX: Single := LLeft;
      case AAlignment of
        taCenter:
          LX := LLeft + (LAvail - LW) / 2;
        taRightJustify:
          LX := LRight - LW;
      end;

      DrawText(LLines[I], LX, LY, LArgb);

      { 주의: 위치는 근사다 — 글꼴 메트릭이 계약에 없어 글자 높이의 비율로 놓는다. }
      if AUnderline then
      begin
        DrawLine(LX, LY + LLineH * 0.88, LX + LW, LY + LLineH * 0.88, LArgb, 1);
      end;

      if AStrikeOut then
      begin
        DrawLine(LX, LY + LLineH * 0.55, LX + LW, LY + LLineH * 0.55, LArgb, 1);
      end;
    end;
  finally
    PopClip;
  end;
end;

procedure TCanvasBase.DrawTextGlow(const ARect: TRect; const AText: string; AAlignment: TAlignment;
  AGlowColor: TColor; ABlur, AIntensity, AAlpha: Single; APadding: Integer; ATrimming: Boolean;
  AUnderline, AStrikeOut: Boolean);
begin
end;

procedure TCanvasBase.DrawGlowText(const ARect: TRect; const AText: string; AAlignment: TAlignment;
  AColor, AGlowColor: TColor);
const
  { of the height of a line }
  BLUR_OF_LINE = 0.12;
  INTENSITY = 2.0;
begin
  DrawGlowText(ARect, AText, AAlignment, AColor, AGlowColor, TextHeight('Ag') * BLUR_OF_LINE, INTENSITY);
end;

procedure TCanvasBase.DrawGlowText(const ARect: TRect; const AText: string; AAlignment: TAlignment;
  AColor, AGlowColor: TColor; ABlur, AIntensity, AAlpha: Single; APadding: Integer; ATrimming: Boolean;
  AUnderline, AStrikeOut: Boolean);
begin
  if AText = '' then
  begin
    Exit;
  end;

  { 주의: NaN 은 크기 비교보다 먼저 거른다 — 비교 결과가 항상 거짓이고 무효 연산 예외가 날 수도 있다. }
  var LNumbers := not (IsNan(ABlur) or IsInfinite(ABlur) or IsNan(AIntensity) or IsInfinite(AIntensity));
  if LNumbers and (ABlur > 0) and (AIntensity > 0) and (AAlpha > 0) and (AGlowColor <> clNone) then
  begin
    DrawTextGlow(ARect, AText, AAlignment, AGlowColor, Min(ABlur, GLOW_BLUR_MAX),
      Min(AIntensity, GLOW_INTENSITY_MAX), Min(AAlpha, 1), APadding, ATrimming, AUnderline, AStrikeOut);
  end;

  DrawTextRect(ARect, AText, AAlignment, AColor, AAlpha, APadding, ATrimming, AUnderline, AStrikeOut);
end;

procedure TCanvasBase.FillRect(const ARect: TRect; AColor: TColor; AAlpha: Single);
begin
  FillRect(TRectF(ARect), ToArgb(AColor, AAlpha));
end;

procedure TCanvasBase.FillCircle(ACX, ACY, ARadius: Integer; AColor: TColor;
  AAlpha: Single);
begin
  PathEllipse(Self, TRectF.Create(ACX - ARadius, ACY - ARadius,
    ACX + ARadius, ACY + ARadius));
  FillPath(ToArgb(AColor, AAlpha));
end;

procedure TCanvasBase.DrawText(const AText: string; AX, AY: Integer;
  AColor: TColor; AAlpha: Single);
begin
  DrawText(AText, AX, AY, ToArgb(AColor, AAlpha));
end;

{ 정지점 배열의 처음·끝 색을 뽑는다. 비었으면 검정 두 개. }
procedure EdgeStops(const AStops: TArray<TGradientStop>; out AFrom, ATo: TColorArgb);
begin
  if Length(AStops) = 0 then
  begin
    AFrom := TColorArgb.FromColor(clBlack);
    ATo := AFrom;

    Exit;
  end;

  AFrom := ToArgb(AStops[0].Color, AStops[0].Alpha);
  ATo := ToArgb(AStops[High(AStops)].Color, AStops[High(AStops)].Alpha);
end;

procedure TCanvasBase.FillGradientRectPoints(const ARect: TRect;
  const AStops: TArray<TGradientStop>; const AStart, AEnd: TPoint);
begin
  var LFrom: TColorArgb;
  var LTo: TColorArgb;
  EdgeStops(AStops, LFrom, LTo);

  { 주의: 축이 세로에 가까운지 가로에 가까운지로만 나눈다 — 계약의 그라디언트가 그 둘뿐이다.
    비스듬한 축은 가까운 쪽으로 눕는다(선언부 주의: 참조). }
  var LVertical := Abs(AEnd.Y - AStart.Y) >= Abs(AEnd.X - AStart.X);

  { 축이 거꾸로면 색도 뒤집는다 — 안 하면 <b>그라디언트가 반대로</b> 흐른다. }
  if (LVertical and (AEnd.Y < AStart.Y)) or (not LVertical and (AEnd.X < AStart.X)) then
  begin
    var LSwap := LFrom;
    LFrom := LTo;
    LTo := LSwap;
  end;

  FillRectGradient(TRectF(ARect), LFrom, LTo, LVertical);
end;

procedure TCanvasBase.FillRadialGradientEx(const ARect: TRect;
  const AStops: TArray<TGradientStop>; const ACenter: TPoint;
  ARadiusX, ARadiusY: Single);
begin
  var LFrom: TColorArgb;
  var LTo: TColorArgb;
  EdgeStops(AStops, LFrom, LTo);

  { 계약에 방사형이 없다 — 세로 선형으로 근사한다(선언부 주의: 참조). }
  FillRectGradient(TRectF(ARect), LFrom, LTo, True);
end;

procedure TCanvasBase.FillRectImageTiled(const ARect: TRect; AImage: TCanvasImage;
  const ATile: TRect; AExtendX, AExtendY: TBitmapExtend; AAlpha: Single);
begin
  if (AImage = 0) or ARect.IsEmpty then
  begin
    Exit;
  end;

  { 주의: 타일 크기가 0 이면 되풀이가 끝나지 않는다. }
  var LW := ATile.Width;
  var LH := ATile.Height;
  if (LW <= 0) or (LH <= 0) then
  begin
    Exit;
  end;

  { 늘이기(beClamp)는 반복하지 않는다 — 한 장을 그 방향으로 사각형 끝까지 편다. }
  var LStepX := LW;
  var LStepY := LH;
  if AExtendX = beClamp then
  begin
    LStepX := Max(LW, ARect.Width);
  end;

  if AExtendY = beClamp then
  begin
    LStepY := Max(LH, ARect.Height);
  end;

  { 주의: 타일 원점(ATile.Left/Top)에서 시작해 사각형 왼쪽 위까지 <b>뒤로</b> 물러난다 —
    원점을 무시하고 ARect 에서 시작하면 이웃한 요소끼리 무늬가 어긋난다. }
  var LX0 := ATile.Left;
  while LX0 > ARect.Left do
  begin
    Dec(LX0, LStepX);
  end;

  var LY0 := ATile.Top;
  while LY0 > ARect.Top do
  begin
    Dec(LY0, LStepY);
  end;

  PushClip(TRectF(ARect));
  try
    var LY := LY0;
    while LY < ARect.Bottom do
    begin
      var LX := LX0;
      while LX < ARect.Right do
      begin
        DrawImage(AImage, TRectF.Create(LX, LY, LX + LStepX, LY + LStepY), AAlpha);
        Inc(LX, LStepX);
      end;

      Inc(LY, LStepY);
    end;
  finally
    PopClip;
  end;
end;

function TCanvasBase.GetFontMetrics: TFontMetrics;
begin
  { 주의: 글꼴이 알려주는 값이 아니라 <b>글자를 재어 나눈</b> 어림이다(선언부 주의: 참조).
    'Ag' 는 상승부와 하강부를 모두 가진 가장 짧은 조합이다. }
  var LH := MeasureText('Ag').cy;
  var LX := MeasureText('x').cy;

  Result := Default(TFontMetrics);
  Result.Ascent := LH * 0.8;
  Result.Descent := LH * 0.2;
  Result.LineGap := 0;
  Result.LineHeight := LH;
  Result.XHeight := LX * 0.5;
  Result.CapHeight := LH * 0.7;
  Result.Baseline := Result.Ascent;
  Result.UnderlinePosition := LH * 0.12;
  Result.UnderlineThickness := Max(1, LH * 0.06);
  Result.StrikethroughPosition := LH * 0.25;
  Result.StrikethroughThickness := Result.UnderlineThickness;
end;

procedure TCanvasBase.SetBoldWeight(AWeight: Integer);
begin
  FBoldWeight := EnsureRange(AWeight, 1, 999);
end;

function TCanvasBase.LeadingAbove(const AText: string): Single;
begin
  Result := 0;
end;

function TCanvasBase.FontFamily: string;
begin
  Result := '';
end;

function TCanvasBase.FontSize: Single;
begin
  Result := 0;
end;

procedure TCanvasBase.PushOpacity(AOpacity: Single);
begin
  { 레이어가 없는 백엔드는 투명도를 못 먹인다 — 그래도 클립 스택에는 쌓아 PopClip 과
    짝을 맞춘다(선언부 주의: 참조). 기반에는 스택이 없으므로 클립 없는 클립을 하나 민다. }
  PushClip(Rect(-MaxInt div 2, -MaxInt div 2, MaxInt div 2, MaxInt div 2));
end;

function TCanvasBase.FontBold: Boolean;
begin
  Result := False;
end;

function TCanvasBase.FontItalic: Boolean;
begin
  Result := False;
end;

procedure TCanvasBase.StrokePathEx(const AColor: TColorArgb; AWidth: Single;
  const AStroke: TStrokeStyle);
begin
  if Length(AStroke.DashPattern) = 0 then
  begin
    StrokePath(AColor, AWidth);
    Exit;
  end;

  { 근사 — 첫 대시가 굵기 이하면 점, 아니면 파선으로 본다(선언부 주의: 참조). }
  StrokePathDashed(AColor, AWidth, AStroke.DashPattern[0] <= 1.5);
end;

procedure TCanvasBase.DrawLine(AX1, AY1, AX2, AY2: Integer; AColor: TColor;
  AAlpha, AWidth: Single);
begin
  DrawLine(AX1 + 0.5, AY1 + 0.5, AX2 + 0.5, AY2 + 0.5, ToArgb(AColor, AAlpha), AWidth);
end;

procedure TCanvasBase.DrawLineEx(AX1, AY1, AX2, AY2: Integer; AColor: TColor;
  const AStroke: TStrokeStyle; AAlpha, AWidth: Single);
begin
  { 주의: DrawLine 과 같은 0.5px 픽셀 중심 오프셋 — 안 주면 1px 선이 두 행에 걸쳐 흐려진다. }
  BeginPath;
  MoveTo(AX1 + 0.5, AY1 + 0.5);
  LineTo(AX2 + 0.5, AY2 + 0.5);
  StrokePathEx(ToArgb(AColor, AAlpha), AWidth, AStroke);
end;

procedure TCanvasBase.DrawRectEx(const ARect: TRect; AColor: TColor;
  const AStroke: TStrokeStyle; AAlpha, AWidth: Single);
begin
  var LR := TRectF(ARect);

  BeginPath;
  MoveTo(LR.Left + 0.5, LR.Top + 0.5);
  LineTo(LR.Right - 0.5, LR.Top + 0.5);
  LineTo(LR.Right - 0.5, LR.Bottom - 0.5);
  LineTo(LR.Left + 0.5, LR.Bottom - 0.5);
  ClosePath;
  StrokePathEx(ToArgb(AColor, AAlpha), AWidth, AStroke);
end;

procedure TCanvasBase.DrawRoundRectOutlineEx(const ARect: TRect; ARadius: Integer;
  AColor: TColor; const AStroke: TStrokeStyle; AAlpha, AWidth: Single);
begin
  { 채우기와 <b>같은</b> 경로 헬퍼를 쓴다 — 따로 만들면 모양이 미묘하게 어긋난다. }
  PathRoundRect(Self, TRectF(ARect), ARadius);
  StrokePathEx(ToArgb(AColor, AAlpha), AWidth, AStroke);
end;

procedure TCanvasBase.DrawEllipse(const ARect: TRect; AColor: TColor;
  AAlpha, AWidth: Single);
begin
  PathEllipse(Self, TRectF(ARect));
  StrokePath(ToArgb(AColor, AAlpha), AWidth);
end;

procedure TCanvasBase.FillRoundRect(const ARect: TRect; ARadius: Integer;
  AColor: TColor; AAlpha: Single);
begin
  PathRoundRect(Self, TRectF(ARect), ARadius);
  FillPath(ToArgb(AColor, AAlpha));
end;

procedure TCanvasBase.DrawRoundRectOutline(const ARect: TRect; ARadius: Integer;
  AColor: TColor; AAlpha, AWidth: Single);
begin
  PathRoundRect(Self, TRectF(ARect), ARadius);
  StrokePath(ToArgb(AColor, AAlpha), AWidth);
end;

procedure TCanvasBase.FillEllipse(const ARect: TRect; AColor: TColor; AAlpha: Single);
begin
  PathEllipse(Self, TRectF(ARect));
  FillPath(ToArgb(AColor, AAlpha));
end;

procedure TCanvasBase.DrawRect(const ARect: TRectF; const AColor: TColorArgb; AWidth: Single);
begin
  StrokeRect(ARect, AColor, AWidth);
end;

procedure TCanvasBase.FillRoundRect(const ARect: TRectF; ARadius: Single; const AColor: TColorArgb);
begin
  PathRoundRect(Self, ARect, ARadius);
  FillPath(AColor);
end;

procedure TCanvasBase.DrawRoundRectOutline(const ARect: TRectF; ARadius: Single;
  const AColor: TColorArgb; AWidth: Single);
begin
  PathRoundRect(Self, ARect, ARadius);
  StrokePath(AColor, AWidth);
end;

procedure TCanvasBase.FillEllipse(const ARect: TRectF; const AColor: TColorArgb);
begin
  PathEllipse(Self, ARect);
  FillPath(AColor);
end;

procedure TCanvasBase.DrawEllipse(const ARect: TRectF; const AColor: TColorArgb; AWidth: Single);
begin
  PathEllipse(Self, ARect);
  StrokePath(AColor, AWidth);
end;

procedure TCanvasBase.FillGradientRect(const ARect: TRect; AFrom, ATo: TColor;
  AVertical: Boolean; AAlpha: Single);
begin
  FillRectGradient(TRectF(ARect), ToArgb(AFrom, AAlpha), ToArgb(ATo, AAlpha), AVertical);
end;

procedure TCanvasBase.FillPolygon(const APoints: array of TPoint; AColor: TColor;
  AAlpha: Single);
begin
  if Length(APoints) < 3 then
  begin
    Exit;
  end;

  BeginPath;
  MoveTo(APoints[0].X, APoints[0].Y);
  for var I := 1 to High(APoints) do
  begin
    LineTo(APoints[I].X, APoints[I].Y);
  end;

  ClosePath;
  FillPath(ToArgb(AColor, AAlpha));
end;

procedure TCanvasBase.DrawPolygon(const APoints: array of TPoint; AColor: TColor;
  AAlpha, AWidth: Single);
begin
  if Length(APoints) < 2 then
  begin
    Exit;
  end;

  BeginPath;
  MoveTo(APoints[0].X, APoints[0].Y);
  for var I := 1 to High(APoints) do
  begin
    LineTo(APoints[I].X, APoints[I].Y);
  end;

  ClosePath;
  StrokePath(ToArgb(AColor, AAlpha), AWidth);
end;

procedure TCanvasBase.DrawArc(ACX, ACY, AR, AStartDeg, ASweepDeg: Single;
  AColor: TColor; AAlpha, AWidth: Single);
begin
  BeginPath;

  { 주의: <c>PathArc</c> 는 라디안을 받는다 — 도를 그대로 넘기면 호가 몇 바퀴를 돈다.
    시작점으로 펜을 먼저 옮긴다(안 하면 앞 경로와 이어진다). }
  var LStart := DegToRad(AStartDeg);
  MoveTo(ACX + AR * Cos(LStart), ACY + AR * Sin(LStart));
  PathArc(ACX, ACY, AR, LStart, DegToRad(ASweepDeg));
  StrokePath(ToArgb(AColor, AAlpha), AWidth);
end;

procedure TCanvasBase.DrawCheckmark(ACX, ACY, ASize: Integer; AColor: TColor;
  AAlpha, AStrokeWidth: Single);
begin
  { 짧은 획 → 긴 획. 비율은 D2D 판과 같게 맞춘다. }
  var LH := ASize / 2;

  BeginPath;
  MoveTo(ACX - LH * 0.75, ACY);
  LineTo(ACX - LH * 0.15, ACY + LH * 0.6);
  LineTo(ACX + LH * 0.8, ACY - LH * 0.65);
  StrokePath(ToArgb(AColor, AAlpha), AStrokeWidth);
end;

procedure TCanvasBase.DrawFocusRect(const ARect: TRect; AColor: TColor; AAlpha: Single);
begin
  var LR := TRectF(ARect);

  BeginPath;
  MoveTo(LR.Left, LR.Top);
  LineTo(LR.Right, LR.Top);
  LineTo(LR.Right, LR.Bottom);
  LineTo(LR.Left, LR.Bottom);
  ClosePath;
  StrokePathDashed(ToArgb(AColor, AAlpha), 1, True);
end;

{ TBitmap 을 BGRA 버퍼로 옮겨 한 번 등록하고 그린 뒤 놓는다.
  AForceOpaque 면 네 번째 바이트를 255 로 덮는다(GDI 가 그린 픽셀은 0 인 채 남는다). }
procedure TCanvasBase.DrawBitmapBuffered(ABitmap: TBitmap; const ADest: TRect;
  ASmooth, AForceOpaque: Boolean);
var
  LSrc: TBitmap;
  LOwned: Boolean;
  LBuf: TArray<Cardinal>;
begin
  if (ABitmap = nil) or (ABitmap.Width <= 0) or (ABitmap.Height <= 0) then
  begin
    Exit;
  end;

  { ScanLine 을 4바이트 단위로 읽으려면 픽셀당 4바이트여야 한다. 형식이 다르면
    넘긴 비트맵을 건드리지 않고 32비트 사본을 만들어 쓴다. }
  LOwned := ABitmap.PixelFormat <> pf32bit;
  if LOwned then
  begin
    LSrc := TBitmap.Create;
  end
  else
  begin
    LSrc := ABitmap;
  end;

  try
    if LOwned then
    begin
      LSrc.PixelFormat := pf32bit;
      LSrc.Canvas.Brush.Style := bsClear;   { 새 비트맵의 흰 바탕이 아니라 0(투명)에서 시작한다 }
      LSrc.SetSize(ABitmap.Width, ABitmap.Height);
      LSrc.Canvas.Draw(0, 0, ABitmap);
    end;

    { DIB 는 아래에서 위로 쌓이므로 ScanLine 의 행 간격이 음수다. 여기서 위에서
      아래로 다시 담아 스트라이드를 양수로 만든다 — 어차피 알파를 덮으려면
      한 벌 복사해야 하고, 그 김에 방향까지 맞춘다. }
    SetLength(LBuf, LSrc.Width * LSrc.Height);
    for var Y := 0 to LSrc.Height - 1 do
    begin
      var LLine := PCardinal(LSrc.ScanLine[Y]);
      var LRow := Y * LSrc.Width;
      for var X := 0 to LSrc.Width - 1 do
      begin
        if AForceOpaque then
        begin
          LBuf[LRow + X] := (LLine^ and $00FFFFFF) or $FF000000;
        end
        else
        begin
          LBuf[LRow + X] := LLine^;
        end;

        Inc(LLine);
      end;
    end;

    var LImage := CreateImage(LSrc.Width, LSrc.Height, PByte(LBuf), LSrc.Width * 4,
      scpfBgra32);
    if LImage = 0 then
    begin
      Exit;
    end;

    try
      DrawImage(LImage, TRectF(ADest), 1.0, ASmooth);
    finally
      ReleaseImage(LImage);
    end;
  finally
    if LOwned then
    begin
      LSrc.Free;
    end;
  end;
end;

procedure TCanvasBase.DrawBitmap(ABitmap: TBitmap; const ADest: TRect;
  ASmooth: Boolean);
begin
  DrawBitmapBuffered(ABitmap, ADest, ASmooth, True);
end;

procedure TCanvasBase.DrawBitmapAlpha(ABitmap: TBitmap; const ADest: TRect;
  ASmooth: Boolean);
begin
  DrawBitmapBuffered(ABitmap, ADest, ASmooth, False);
end;

function TCanvasBase.TextWidth(const AText: string): Integer;
begin
  { 주의: 올린다 — 내림하면 마지막 글자가 한 픽셀씩 잘린다. }
  Result := Ceil(MeasureText(AText).cx);
end;

function TCanvasBase.TextHeight(const AText: string): Integer;
begin
  Result := Ceil(MeasureText(AText).cy);
end;

function TCanvasBase.TextHeightForWidth(const AText: string; AMaxWidth: Integer): Integer;
begin
  var LLineH := Ceil(MeasureText('Ag').cy);
  if (AText = '') or (AMaxWidth <= 0) or (LLineH <= 0) then
  begin
    Exit(LLineH);
  end;

  { DrawTextRect 의 접는 방식과 <b>글자 하나까지 같아야 한다</b>(선언부 주의: 참조) —
    낱말 단위로 넘기고, 한 낱말이 통째로 넘치면 그 줄에 혼자 둔다. }
  var LLines := 1;
  var LCur := '';
  for var LWord in AText.Split([' '], TStringSplitOptions.None) do
  begin
    var LTry := LCur;
    if LTry <> '' then
    begin
      LTry := LTry + ' ';
    end;

    LTry := LTry + LWord;

    if (LCur <> '') and (MeasureText(LTry).cx > AMaxWidth) then
    begin
      Inc(LLines);
      LCur := LWord;
    end
    else
    begin
      LCur := LTry;
    end;
  end;

  Result := LLines * LLineH;
end;

function TCanvasBase.MeasureCharWidths(const AText: string): TArray<Single>;
begin
  var LLen := Length(AText);
  SetLength(Result, LLen);
  if LLen = 0 then
  begin
    Exit;
  end;

  { 앞에서부터 잘라 가며 잰다. 글자 수의 제곱에 비례하지만 <b>어느 백엔드에서도 맞다</b> —
    글자 하나씩 재어 더하는 방식은 커닝 때문에 틀린다. 글자 단위 메트릭이 있는 백엔드는
    이 메서드를 override 해서 한 번에 받는다. }
  for var I := 1 to LLen do
  begin
    Result[I - 1] := MeasureText(Copy(AText, 1, I)).cx;
  end;
end;

function TCanvasBase.MeasureFitCount(const AText: string; const AMaxWidth: Single): Integer;
begin
  Result := 0;
  if (AText = '') or (AMaxWidth <= 0) then
  begin
    Exit;
  end;

  var LWidths := MeasureCharWidths(AText);
  for var I := 0 to High(LWidths) do
  begin
    if LWidths[I] > AMaxWidth then
    begin
      Exit;
    end;

    Result := I + 1;
  end;
end;

constructor TCanvasBase.Create;
begin
  inherited Create;

  FId := Cardinal(AtomicIncrement(FNextId));   // 워커에서도 만든다: 두 캔버스가 같은 번호를 받으면 안 된다

  FBoldWeight := 600;
  FPen := TCanvasPen.Create;
  FBrush := TCanvasBrush.Create;
  FFont := TCanvasFont.Create(Self);
  FStateStack := TStack<TCanvasState>.Create;
end;

destructor TCanvasBase.Destroy;
begin
  FreeAndNil(FStateStack);
  FreeAndNil(FFont);
  FreeAndNil(FBrush);
  FreeAndNil(FPen);

  inherited Destroy;
end;

procedure TCanvasBase.PushState;
var
  LState: TCanvasState;
begin
  LState.PenColor := FPen.Color;
  LState.PenStroke := FPen.Stroke;
  LState.PenVisible := FPen.Visible;
  LState.PenWidth := FPen.Width;
  LState.PenPos := FPenPos;

  LState.BrushColor := FBrush.Color;
  LState.BrushVisible := FBrush.Visible;

  LState.FontColor := FFont.Color;
  LState.FontName := FFont.Name;
  LState.FontSize := FFont.Size;
  LState.FontStyle := FFont.Style;

  FStateStack.Push(LState);
end;

procedure TCanvasBase.PopState;
begin
  if FStateStack.Count = 0 then
  begin
    Exit;
  end;

  var LState := FStateStack.Pop;

  FPen.Color := LState.PenColor;
  FPen.Stroke := LState.PenStroke;
  FPen.Visible := LState.PenVisible;
  FPen.Width := LState.PenWidth;
  FPenPos := LState.PenPos;

  FBrush.Color := LState.BrushColor;
  FBrush.Visible := LState.BrushVisible;

  FFont.Color := LState.FontColor;

  { 주의: 글꼴은 한 번에 되돌린다 — Name·Size·Style 을 따로 대입하면 setter 마다 SetFont 가
    불려 중간 조합(옛 크기 + 새 가족)으로 캐시가 한 번 더 만들어진다. }
  if LState.FontName <> '' then
  begin
    SetFont(LState.FontName, LState.FontSize,
      fsBold in LState.FontStyle, fsItalic in LState.FontStyle);
    FFont.FUnderline := fsUnderline in LState.FontStyle;
    FFont.FStrikeOut := fsStrikeOut in LState.FontStyle;
  end;
end;

function TCanvasBase.StateDepth: Integer;
begin
  Result := FStateStack.Count;
end;

{ ---- 상주 상태로 그리는 판 ---- }

procedure TCanvasBase.PenMoveTo(AX, AY: Integer);
begin
  FPenPos := Point(AX, AY);
end;

procedure TCanvasBase.PenLineTo(AX, AY: Integer);
begin
  if FPen.Visible then
  begin
    DrawLineEx(FPenPos.X, FPenPos.Y, AX, AY, FPen.Color, FPen.Stroke, 1.0, FPen.Width);
  end;

  { 주의: 긋지 않아도 위치는 옮긴다 — GDI 도 그렇고, 그러지 않으면 보이지 않는 도막
    하나를 건너뛴 다음 선이 엉뚱한 곳에서 시작한다. }
  FPenPos := Point(AX, AY);
end;

procedure TCanvasBase.FillRect(const ARect: TRect);
begin
  if not FBrush.Visible then
  begin
    Exit;
  end;

  FillRect(ARect, FBrush.Color);
end;

procedure TCanvasBase.DrawRect(const ARect: TRect);
begin
  if not FPen.Visible then
  begin
    Exit;
  end;

  DrawRectEx(ARect, FPen.Color, FPen.Stroke, 1.0, FPen.Width);
end;

procedure TCanvasBase.PaintRect(const ARect: TRect);
begin
  FillRect(ARect);
  DrawRect(ARect);
end;

procedure TCanvasBase.PaintEllipse(const ARect: TRect);
begin
  if FBrush.Visible then
  begin
    FillEllipse(ARect, FBrush.Color);
  end;

  if FPen.Visible then
  begin
    DrawEllipse(ARect, FPen.Color, 1.0, FPen.Width);
  end;
end;

{ 점들을 <b>하나의 경로</b>로 쌓는다 — 아래 둘이 공유한다.

  주의: <b>도막을 하나씩 긋지 않는 까닭</b>. <c>PenLineTo</c> 를 되풀이해 그리면
  도막마다 스트로크가 따로 나가 셋이 어긋난다:
    ① <b>대시가 꼭짓점마다 처음부터 다시 시작한다</b> — 굵기 1px 에서도 눈에 띈다.
       경로로 그으면 패턴이 도형을 따라 <b>이어진다</b>.
    ② 이음새(<c>LineJoin</c>·<c>MiterLimit</c>)가 적용될 자리가 없다 — 굵은 펜에서
       모서리에 톱니가 생긴다. <c>TStrokeStyle</c> 이 그 값을 들고 있는데도 버려진다.
    ③ 백엔드 호출이 1회가 아니라 N회가 된다.
  주의: <c>+0.5</c> 는 이 유닛의 정수 좌표 관례다(<c>DrawLineEx</c>·<c>DrawRectEx</c> 와 같다) —
  안 주면 1px 선이 두 행에 걸쳐 흐려진다. }
procedure TCanvasBase.PathFromPoints(const APoints: array of TPoint; AClose: Boolean);
begin
  BeginPath;
  MoveTo(APoints[0].X + 0.5, APoints[0].Y + 0.5);
  for var I := 1 to High(APoints) do
  begin
    LineTo(APoints[I].X + 0.5, APoints[I].Y + 0.5);
  end;

  if AClose then
  begin
    ClosePath;
  end;
end;

procedure TCanvasBase.PaintPolygon(const APoints: array of TPoint);
begin
  if Length(APoints) < 2 then
  begin
    Exit;
  end;

  if FBrush.Visible then
  begin
    FillPolygon(APoints, FBrush.Color);
  end;

  if not FPen.Visible then
  begin
    Exit;
  end;

  { 주의: 펜 위치는 옮기지 않는다 — GDI 의 <c>Polygon</c> 도 현재 위치를 건드리지 않는다.
    옮기면 이 뒤의 <c>PenLineTo</c> 가 엉뚱한 곳에서 시작한다. }
  PathFromPoints(APoints, True);
  StrokePathEx(ToArgb(FPen.Color, 1.0), FPen.Width, FPen.Stroke);
end;

procedure TCanvasBase.PenPolyline(const APoints: array of TPoint);
begin
  if (Length(APoints) < 2) or not FPen.Visible then
  begin
    Exit;
  end;

  { 주의: <c>Polygon</c> 과 달리 닫지 않는다. 펜 위치를 옮기지 않는 것은 같다(GDI 의
    <c>Polyline</c> 도 그렇다). }
  PathFromPoints(APoints, False);
  StrokePathEx(ToArgb(FPen.Color, 1.0), FPen.Width, FPen.Stroke);
end;

procedure TCanvasBase.TextOut(AX, AY: Integer; const AText: string);
begin
  if AText = '' then
  begin
    Exit;
  end;

  var LLeading := LeadingAbove(AText);
  if LLeading = 0 then
    DrawText(AText, AX, AY, FFont.Color)
  else
  begin
    TranslateBy(0, -LLeading);
    try
      DrawText(AText, AX, AY, FFont.Color);
    finally
      PopTransform;
    end;
  end;

  var LStyle := FFont.Style;
  if (LStyle * [fsUnderline, fsStrikeOut]) = [] then
  begin
    Exit;
  end;

  { 주의: 밑줄·취소선 위치는 <b>글꼴이 알려 준 값</b>을 쓴다 — 「글자 높이의 몇 할」 같은
    어림으로 놓으면 글꼴을 바꿀 때마다 줄이 글자를 파고들거나 멀리 떨어진다. }
  var LMetrics := GetFontMetrics;
  var LWidth := Ceil(MeasureText(AText).cx);
  var LBaseline := AY + LMetrics.Ascent;

  if fsUnderline in LStyle then
  begin
    var LY := Round(LBaseline + LMetrics.UnderlinePosition);
    DrawHLine(AX, AX + LWidth, LY, FFont.Color, 1.0, Max(1, LMetrics.UnderlineThickness));
  end;

  if fsStrikeOut in LStyle then
  begin
    var LY := Round(LBaseline - LMetrics.StrikethroughPosition);
    DrawHLine(AX, AX + LWidth, LY, FFont.Color, 1.0, Max(1, LMetrics.StrikethroughThickness));
  end;
end;

function TCanvasBase.TextExtent(const AText: string): TSize;
begin
  var LMetrics := GetFontMetrics;
  Result.cx := Ceil(MeasureText(AText).cx);
  Result.cy := Ceil(LMetrics.Ascent + LMetrics.Descent);
end;

{$REGION 'TCanvasPen'}
constructor TCanvasPen.Create;
begin
  inherited Create;

  FColor := clBlack;
  FStroke := SolidStroke;
  FVisible := True;
  FWidth := 1;
end;
{$ENDREGION}

{$REGION 'TCanvasBrush'}
constructor TCanvasBrush.Create;
begin
  inherited Create;

  FColor := clWhite;
  FVisible := True;
end;
{$ENDREGION}

{$REGION 'TCanvasFont'}
constructor TCanvasFont.Create(const ACanvas: TCanvasBase);
begin
  inherited Create;

  FCanvas := ACanvas;
  FColor := clBlack;
end;

function TCanvasFont.GetName: string;
begin
  Result := FCanvas.FontFamily;
end;

function TCanvasFont.GetSize: Single;
begin
  Result := FCanvas.FontSize;
end;

function TCanvasFont.GetStyle: TFontStyles;
begin
  Result := [];

  if FCanvas.FontBold then
  begin
    Include(Result, fsBold);
  end;

  if FCanvas.FontItalic then
  begin
    Include(Result, fsItalic);
  end;

  if FUnderline then
  begin
    Include(Result, fsUnderline);
  end;

  if FStrikeOut then
  begin
    Include(Result, fsStrikeOut);
  end;
end;

procedure TCanvasFont.SetName(const AValue: string);
begin
  FCanvas.SetFont(AValue, GetSize, FCanvas.FontBold, FCanvas.FontItalic);
end;

procedure TCanvasFont.SetSize(const AValue: Single);
begin
  FCanvas.SetFont(GetName, AValue, FCanvas.FontBold, FCanvas.FontItalic);
end;

procedure TCanvasFont.SetStyle(const AValue: TFontStyles);
begin
  FUnderline := fsUnderline in AValue;
  FStrikeOut := fsStrikeOut in AValue;
  FCanvas.SetFont(GetName, GetSize, fsBold in AValue, fsItalic in AValue);
end;
{$ENDREGION}

procedure TCanvasBase.ReleaseImage(AImage: TCanvasImage);
begin
  { 놓을 것이 없는 백엔드는 그대로 둔다 — 부르는 쪽은 언제나 불러도 된다. }
end;

procedure TCanvasBase.PathPolyline(const APts: TArray<TPointF>; ASmooth: Boolean);
begin
  var LN := Length(APts);

  if LN = 0 then
  begin
    Exit;
  end;

  MoveTo(APts[0].X, APts[0].Y);

  { 점이 둘뿐이면 곡선을 만들 제어점이 나오지 않는다 — 직선으로 잇는다. }
  if (LN < 3) or not ASmooth then
  begin
    for var I := 1 to LN - 1 do
    begin
      LineTo(APts[I].X, APts[I].Y);
    end;

    Exit;
  end;

  for var I := 0 to LN - 2 do
  begin
    { 양 끝에서는 바깥쪽 이웃이 없으므로 자기 자신을 이웃으로 삼는다. }
    var LP0 := APts[Max(0, I - 1)];
    var LP1 := APts[I];
    var LP2 := APts[I + 1];
    var LP3 := APts[Min(LN - 1, I + 2)];

    BezierTo(
      LP1.X + (LP2.X - LP0.X) / 6, LP1.Y + (LP2.Y - LP0.Y) / 6,
      LP2.X - (LP3.X - LP1.X) / 6, LP2.Y - (LP3.Y - LP1.Y) / 6,
      LP2.X, LP2.Y);
  end;
end;

procedure TCanvasBase.PathArcBand(ACx, ACy, AOuter, AInner, AStartRad, ASweepRad: Single);
begin
  if (AOuter <= 0) or IsZero(ASweepRad) then
  begin
    Exit;
  end;

  { 바깥 호를 정방향으로 그린다. }
  PathArc(ACx, ACy, AOuter, AStartRad, ASweepRad);

  if AInner > 0 then
  begin
    { 안쪽 호를 역방향으로 되짚어 띠를 닫는다.
      주의: PathArc 는 경로가 열려 있으면 시작점까지 직선으로 이어 주므로,
      바깥 호 끝 → 안쪽 호 끝을 잇는 변이 저절로 생긴다. }
    PathArc(ACx, ACy, AInner, AStartRad + ASweepRad, -ASweepRad);
  end
  else
  begin
    { 안쪽 반지름이 없으면 중심으로 모아 부채꼴로 만든다. }
    LineTo(ACx, ACy);
  end;

  ClosePath;
end;
{$ENDREGION}

function Argb(AValue: Cardinal): TColorArgb;
begin
  Result.Value := AValue;
end;

function ToArgb(AColor: TColor; AAlpha: Single): TColorArgb;
begin
  // 시스템 색(clBtnFace 등)은 상위 바이트가 팔레트 인덱스라 그대로 쓰면 안 된다.
  var LRgb := Cardinal(ColorToRGB(AColor));

  var LR := LRgb and $FF;           // TColor 는 BGR 순서 — 최하위가 R
  var LG := (LRgb shr 8) and $FF;
  var LB := (LRgb shr 16) and $FF;

  var LA := Cardinal(Round(EnsureRange(AAlpha, 0.0, 1.0) * 255));

  Result.Value := (LA shl 24) or (LR shl 16) or (LG shl 8) or LB;
end;

function SplitArgb(AArgb: TColorArgb; out AAlpha: Single): TColor;
begin
  AAlpha := AArgb.AlphaF;
  Result := AArgb.ToColor;
end;

end.
