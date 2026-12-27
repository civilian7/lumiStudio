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
  /// <summary>ARGB 패킹 색 — <c>$AARRGGBB</c>. 알파를 색과 함께 운반한다.
  ///   VCL <c>TColor</c>(<c>$00BBGGRR</c>, 알파 없음)와는 <b>바이트 순서와 알파 유무가 모두 다르다</b> —
  ///   변환은 반드시 <see cref="ToArgb"/> 를 거칠 것.
  ///
  ///   <para><b>왜 <c>type Cardinal</c> 이 아니라 record 인가</b> — 구상 캔버스는 정수/<c>TColor</c>
  ///   오버로드를 나란히 갖는다. 별칭 정수형이면 <c>TColor</c>(=<c>Integer</c>)가 ARGB 파라미터로
  ///   조용히 암시 변환되어, 좌표가 <c>Single</c> 인 호출에서 실수 오버로드가 선택되고
  ///   <c>clRed</c> 같은 VCL 색이 ARGB 로 오독된다(색이 뒤집히고 알파가 0 이 되는데 컴파일은
  ///   통과한다). record 는 그 변환 경로를 막아 <see cref="ToArgb"/> 를 거치도록 강제한다.</para>
  /// </summary>
  TColorArgb = record
    /// <summary>패킹된 <c>$AARRGGBB</c> 원시 값.</summary>
    Value: Cardinal;

    { ---- 생성 (class function) ---- }

    /// <summary>VCL <c>TColor</c> 를 불투명(alpha=255) ARGB 로 변환한다.
    ///   시스템 색(<c>clWindow</c> 등)은 <c>ColorToRGB</c> 로 실제 RGB 로 해석한 뒤 R/B 를 스왑한다.</summary>
    /// <param name="AColor">VCL 색(시스템 색 포함).</param>
    /// <returns>alpha=255 인 ARGB 색.</returns>
    class function FromColor(AColor: TColor): TColorArgb; static;
    /// <summary>R/G/B(각 0~255)로 불투명(alpha=255) 색을 만든다.</summary>
    class function FromRGB(AR, AG, AB: Byte): TColorArgb; static;
    /// <summary>R/G/B/A(각 0~255)로 색을 만든다.</summary>
    class function FromRGBA(AR, AG, AB, AA: Byte): TColorArgb; static;
    /// <summary>A/R/G/B(각 0~255)로 색을 만든다. 성분을 직접 패킹하는 기본 생성자.</summary>
    class function FromARGB(AA, AR, AG, AB: Byte): TColorArgb; static;
    /// <summary>이미 <c>$AARRGGBB</c> 로 패킹된 원시 값을 그대로 감싼다.</summary>
    class function FromValue(AValue: Cardinal): TColorArgb; static;
    /// <summary>HSV 색공간에서 색을 만든다.</summary>
    /// <param name="AH">색상(Hue) 0~360. 범위를 벗어나면 360 주기로 감싼다.</param>
    /// <param name="ASat">채도(Saturation) 0~1. 범위를 벗어나면 클램프.</param>
    /// <param name="AV">명도(Value) 0~1. 범위를 벗어나면 클램프.</param>
    /// <param name="AAlpha">알파 0~255(기본 255).</param>
    class function FromHSV(AH, ASat, AV: Single; AAlpha: Byte = 255): TColorArgb; static;
    /// <summary>HSL 색공간에서 색을 만든다.</summary>
    /// <param name="AH">색상(Hue) 0~360. 범위를 벗어나면 360 주기로 감싼다.</param>
    /// <param name="ASat">채도(Saturation) 0~1.</param>
    /// <param name="AL">밝기(Lightness) 0~1.</param>
    /// <param name="AAlpha">알파 0~255(기본 255).</param>
    class function FromHSL(AH, ASat, AL: Single; AAlpha: Byte = 255): TColorArgb; static;
    /// <summary>16진 색 문자열을 파싱한다. <c>#RGB</c> / <c>#RRGGBB</c> / <c>#AARRGGBB</c> 및
    ///   <c>#</c> 없는 <c>RRGGBB</c> 형태를 허용한다. 3·6자리는 불투명(alpha=255)으로 해석한다.</summary>
    /// <param name="AHex">색 문자열(선행 <c>#</c> 선택).</param>
    /// <returns>파싱한 색. <b>형식이 잘못되면 완전 투명(<c>Value=0</c>)</b>을 반환한다(예외를 던지지 않는다).</returns>
    class function FromHex(const AHex: string): TColorArgb; static;
    /// <summary>회색조 색을 만든다(R=G=B=<c>AGray</c>).</summary>
    /// <param name="AGray">회색 값 0~255.</param>
    /// <param name="AAlpha">알파 0~255(기본 255).</param>
    class function FromGray(AGray: Byte; AAlpha: Byte = 255): TColorArgb; static;

    { ---- 상수 ---- }

    /// <summary>완전 투명(<c>Value=0</c>).</summary>
    class function Transparent: TColorArgb; static;
    /// <summary>불투명 흰색(<c>$FFFFFFFF</c>).</summary>
    class function White: TColorArgb; static;
    /// <summary>불투명 검정(<c>$FF000000</c>).</summary>
    class function Black: TColorArgb; static;

    { ---- 성분 ---- }

    /// <summary>알파 성분(0~255).</summary>
    function  A: Byte;
    /// <summary>빨강 성분(0~255).</summary>
    function  R: Byte;
    /// <summary>초록 성분(0~255).</summary>
    function  G: Byte;
    /// <summary>파랑 성분(0~255).</summary>
    function  B: Byte;
    /// <summary>알파를 0.0~1.0 실수로.</summary>
    function  AlphaF: Single;
    /// <summary>빨강을 0.0~1.0 실수로.</summary>
    function  RedF: Single;
    /// <summary>초록을 0.0~1.0 실수로.</summary>
    function  GreenF: Single;
    /// <summary>파랑을 0.0~1.0 실수로.</summary>
    function  BlueF: Single;

    { ---- 변환/출력 ---- }

    /// <summary>알파를 버리고 VCL <c>TColor</c> 로. 알파까지 필요하면 <see cref="SplitArgb"/> 를 쓸 것.</summary>
    function  ToColor: TColor;
    /// <summary>16진 문자열로 출력한다.</summary>
    /// <param name="AWithAlpha">True 면 <c>#AARRGGBB</c>(8자리), False 면 <c>#RRGGBB</c>(6자리, 알파 생략).</param>
    function  ToHex(AWithAlpha: Boolean = False): string;
    /// <summary>HSV 성분으로 분해한다.</summary>
    /// <param name="AH">색상 0~360.</param>
    /// <param name="ASat">채도 0~1.</param>
    /// <param name="AV">명도 0~1.</param>
    procedure ToHSV(out AH, ASat, AV: Single);
    /// <summary>HSL 성분으로 분해한다.</summary>
    /// <param name="AH">색상 0~360.</param>
    /// <param name="ASat">채도 0~1.</param>
    /// <param name="AL">밝기 0~1.</param>
    procedure ToHSL(out AH, ASat, AL: Single);

    { ---- 조작 (TColorArgb 반환) ---- }

    /// <summary>알파만 <c>AAlpha</c>(0~255)로 교체한 색.</summary>
    function  WithAlpha(AAlpha: Byte): TColorArgb;
    /// <summary>알파만 <c>AAlpha</c>(0.0~1.0)로 교체한 색.</summary>
    function  WithAlphaF(AAlpha: Single): TColorArgb;
    /// <summary>불투명도(0.0~1.0)를 지정한 색. <see cref="WithAlphaF"/> 와 동일.</summary>
    function  WithOpacity(AOpacity: Single): TColorArgb;
    /// <summary>빨강 성분만 교체한 색.</summary>
    function  WithRed(AValue: Byte): TColorArgb;
    /// <summary>초록 성분만 교체한 색.</summary>
    function  WithGreen(AValue: Byte): TColorArgb;
    /// <summary>파랑 성분만 교체한 색.</summary>
    function  WithBlue(AValue: Byte): TColorArgb;
    /// <summary>HSL 밝기를 <c>AAmount</c>(0~1)만큼 올린 색(색상·채도·알파 유지).</summary>
    function  Lighten(AAmount: Single): TColorArgb;
    /// <summary>HSL 밝기를 <c>AAmount</c>(0~1)만큼 내린 색(색상·채도·알파 유지).</summary>
    function  Darken(AAmount: Single): TColorArgb;
    /// <summary>HSL 채도를 <c>AAmount</c>(0~1)만큼 올린 색.</summary>
    function  Saturate(AAmount: Single): TColorArgb;
    /// <summary>HSL 채도를 <c>AAmount</c>(0~1)만큼 내린 색.</summary>
    function  Desaturate(AAmount: Single): TColorArgb;
    /// <summary>휘도 기반 회색조로 변환한 색(알파 유지).</summary>
    function  Grayscale: TColorArgb;
    /// <summary>RGB 를 반전한 색(알파 유지).</summary>
    function  Invert: TColorArgb;
    /// <summary>RGB 에 알파를 곱한 프리멀티플라이드 색(알파 값은 유지).</summary>
    function  Premultiply: TColorArgb;

    { ---- 혼합 ---- }

    /// <summary>다른 색과 선형 보간한다(모든 성분·알파).</summary>
    /// <param name="AOther">대상 색.</param>
    /// <param name="AT">보간 계수 0~1. 0 이면 자신, 1 이면 <c>AOther</c>.</param>
    function  Blend(const AOther: TColorArgb; AT: Single): TColorArgb;
    /// <summary><see cref="Blend"/> 의 별칭.</summary>
    function  Mix(const AOther: TColorArgb; AT: Single): TColorArgb;
    /// <summary><c>AOver</c> 를 자신 위에 source-over 합성한다(알파 기반).</summary>
    /// <param name="AOver">위에 얹을 색.</param>
    function  AlphaBlend(const AOver: TColorArgb): TColorArgb;
    /// <summary>자신을 <c>ABg</c> 위에 source-over 합성한다.</summary>
    /// <param name="ABg">바탕 색.</param>
    function  Over(const ABg: TColorArgb): TColorArgb;

    { ---- 분석 ---- }

    /// <summary>WCAG 상대 휘도(0~1). sRGB 선형화 후 0.2126/0.7152/0.0722 가중.</summary>
    function  Luminance: Single;
    /// <summary>어두운 색인지(휘도가 WCAG 흑/백 분기점 미만).</summary>
    function  IsDark: Boolean;
    /// <summary>밝은 색인지(<see cref="IsDark"/> 의 반대).</summary>
    function  IsLight: Boolean;
    /// <summary>다른 색과의 WCAG 명암비 <c>(L1+0.05)/(L2+0.05)</c>(1.0~21.0).</summary>
    function  ContrastRatio(const AOther: TColorArgb): Single;
    /// <summary>다른 색과 값이 같은지.</summary>
    function  Equals(const AOther: TColorArgb): Boolean;

    class operator Equal(const ALeft, ARight: TColorArgb): Boolean;
    class operator NotEqual(const ALeft, ARight: TColorArgb): Boolean;
  end;

const
  /// <summary>완전 투명(색 없음, <c>Value=0</c>). 델파이 <c>clNone</c>/<c>clDefault</c> 대응 편의 상수.</summary>
  argbNone: TColorArgb = (Value: $00000000);         // 투명(색 없음)
  /// <summary>완전 투명(<c>Value=0</c>). <c>argbNone</c> 과 동일 값.</summary>
  argbTransparent: TColorArgb = (Value: $00000000);  // 투명
    { ---- 기본 16색 (델파이 clXxx → sclXxx) ---- }
    argbBlack: TColorArgb = (Value: $FF000000);   // 델파이 clBlack (#000000)
    argbMaroon: TColorArgb = (Value: $FF800000);   // 델파이 clMaroon (#800000)
    argbGreen: TColorArgb = (Value: $FF008000);   // 델파이 clGreen (#008000)
    argbOlive: TColorArgb = (Value: $FF808000);   // 델파이 clOlive (#808000)
    argbNavy: TColorArgb = (Value: $FF000080);   // 델파이 clNavy (#000080)
    argbPurple: TColorArgb = (Value: $FF800080);   // 델파이 clPurple (#800080)
    argbTeal: TColorArgb = (Value: $FF008080);   // 델파이 clTeal (#008080)
    argbGray: TColorArgb = (Value: $FF808080);   // 델파이 clGray (#808080)
    argbSilver: TColorArgb = (Value: $FFC0C0C0);   // 델파이 clSilver (#C0C0C0)
    argbRed: TColorArgb = (Value: $FFFF0000);   // 델파이 clRed (#FF0000)
    argbLime: TColorArgb = (Value: $FF00FF00);   // 델파이 clLime (#00FF00)
    argbYellow: TColorArgb = (Value: $FFFFFF00);   // 델파이 clYellow (#FFFF00)
    argbBlue: TColorArgb = (Value: $FF0000FF);   // 델파이 clBlue (#0000FF)
    argbFuchsia: TColorArgb = (Value: $FFFF00FF);   // 델파이 clFuchsia (#FF00FF)
    argbAqua: TColorArgb = (Value: $FF00FFFF);   // 델파이 clAqua (#00FFFF)
    argbWhite: TColorArgb = (Value: $FFFFFFFF);   // 델파이 clWhite (#FFFFFF)

    { ---- 편의색 ---- }
    argbMoneyGreen: TColorArgb = (Value: $FFC0DCC0);   // 델파이 clMoneyGreen (#C0DCC0)
    argbSkyBlue: TColorArgb = (Value: $FFA6CAF0);   // 델파이 clSkyBlue (#A6CAF0)
    argbCream: TColorArgb = (Value: $FFFFFBF0);   // 델파이 clCream (#FFFBF0)
    argbMedGray: TColorArgb = (Value: $FFA0A0A0);   // 델파이 clMedGray (#A0A0A0)

    { ---- 웹 컬러 (델파이 clWebXxx → sclWebXxx) ---- }
    argbWebSnow: TColorArgb = (Value: $FFFFFAFA);   // 델파이 clWebSnow (#FFFAFA)
    argbWebFloralWhite: TColorArgb = (Value: $FFFFFAF0);   // 델파이 clWebFloralWhite (#FFFAF0)
    argbWebLavenderBlush: TColorArgb = (Value: $FFFFF0F5);   // 델파이 clWebLavenderBlush (#FFF0F5)
    argbWebOldLace: TColorArgb = (Value: $FFFDF5E6);   // 델파이 clWebOldLace (#FDF5E6)
    argbWebIvory: TColorArgb = (Value: $FFFFFFF0);   // 델파이 clWebIvory (#FFFFF0)
    argbWebCornSilk: TColorArgb = (Value: $FFFFF8DC);   // 델파이 clWebCornSilk (#FFF8DC)
    argbWebBeige: TColorArgb = (Value: $FFF5F5DC);   // 델파이 clWebBeige (#F5F5DC)
    argbWebAntiqueWhite: TColorArgb = (Value: $FFFAEBD7);   // 델파이 clWebAntiqueWhite (#FAEBD7)
    argbWebWheat: TColorArgb = (Value: $FFF5DEB3);   // 델파이 clWebWheat (#F5DEB3)
    argbWebAliceBlue: TColorArgb = (Value: $FFF0F8FF);   // 델파이 clWebAliceBlue (#F0F8FF)
    argbWebGhostWhite: TColorArgb = (Value: $FFF8F8FF);   // 델파이 clWebGhostWhite (#F8F8FF)
    argbWebLavender: TColorArgb = (Value: $FFE6E6FA);   // 델파이 clWebLavender (#E6E6FA)
    argbWebSeashell: TColorArgb = (Value: $FFFFF5EE);   // 델파이 clWebSeashell (#FFF5EE)
    argbWebLightYellow: TColorArgb = (Value: $FFFFFFE0);   // 델파이 clWebLightYellow (#FFFFE0)
    argbWebPapayaWhip: TColorArgb = (Value: $FFFFEFD5);   // 델파이 clWebPapayaWhip (#FFEFD5)
    argbWebNavajoWhite: TColorArgb = (Value: $FFFFDEAD);   // 델파이 clWebNavajoWhite (#FFDEAD)
    argbWebMoccasin: TColorArgb = (Value: $FFFFE4B5);   // 델파이 clWebMoccasin (#FFE4B5)
    argbWebBurlywood: TColorArgb = (Value: $FFDEB887);   // 델파이 clWebBurlywood (#DEB887)
    argbWebAzure: TColorArgb = (Value: $FFF0FFFF);   // 델파이 clWebAzure (#F0FFFF)
    argbWebMintcream: TColorArgb = (Value: $FFF5FFFA);   // 델파이 clWebMintcream (#F5FFFA)
    argbWebHoneydew: TColorArgb = (Value: $FFF0FFF0);   // 델파이 clWebHoneydew (#F0FFF0)
    argbWebLinen: TColorArgb = (Value: $FFFAF0E6);   // 델파이 clWebLinen (#FAF0E6)
    argbWebLemonChiffon: TColorArgb = (Value: $FFFFFACD);   // 델파이 clWebLemonChiffon (#FFFACD)
    argbWebBlanchedAlmond: TColorArgb = (Value: $FFFFEBCD);   // 델파이 clWebBlanchedAlmond (#FFEBCD)
    argbWebBisque: TColorArgb = (Value: $FFFFE4C4);   // 델파이 clWebBisque (#FFE4C4)
    argbWebPeachPuff: TColorArgb = (Value: $FFFFDAB9);   // 델파이 clWebPeachPuff (#FFDAB9)
    argbWebTan: TColorArgb = (Value: $FFD2B48C);   // 델파이 clWebTan (#D2B48C)
    argbWebYellow: TColorArgb = (Value: $FFFFFF00);   // 델파이 clWebYellow (#FFFF00)
    argbWebDarkOrange: TColorArgb = (Value: $FFFF8C00);   // 델파이 clWebDarkOrange (#FF8C00)
    argbWebRed: TColorArgb = (Value: $FFFF0000);   // 델파이 clWebRed (#FF0000)
    argbWebDarkRed: TColorArgb = (Value: $FF8B0000);   // 델파이 clWebDarkRed (#8B0000)
    argbWebMaroon: TColorArgb = (Value: $FF800000);   // 델파이 clWebMaroon (#800000)
    argbWebIndianRed: TColorArgb = (Value: $FFCD5C5C);   // 델파이 clWebIndianRed (#CD5C5C)
    argbWebSalmon: TColorArgb = (Value: $FFFA8072);   // 델파이 clWebSalmon (#FA8072)
    argbWebCoral: TColorArgb = (Value: $FFFF7F50);   // 델파이 clWebCoral (#FF7F50)
    argbWebGold: TColorArgb = (Value: $FFFFD700);   // 델파이 clWebGold (#FFD700)
    argbWebTomato: TColorArgb = (Value: $FFFF6347);   // 델파이 clWebTomato (#FF6347)
    argbWebCrimson: TColorArgb = (Value: $FFDC143C);   // 델파이 clWebCrimson (#DC143C)
    argbWebBrown: TColorArgb = (Value: $FFA52A2A);   // 델파이 clWebBrown (#A52A2A)
    argbWebChocolate: TColorArgb = (Value: $FFD2691E);   // 델파이 clWebChocolate (#D2691E)
    argbWebSandyBrown: TColorArgb = (Value: $FFF4A460);   // 델파이 clWebSandyBrown (#F4A460)
    argbWebLightSalmon: TColorArgb = (Value: $FFFFA07A);   // 델파이 clWebLightSalmon (#FFA07A)
    argbWebLightCoral: TColorArgb = (Value: $FFF08080);   // 델파이 clWebLightCoral (#F08080)
    argbWebOrange: TColorArgb = (Value: $FFFFA500);   // 델파이 clWebOrange (#FFA500)
    argbWebOrangeRed: TColorArgb = (Value: $FFFF4500);   // 델파이 clWebOrangeRed (#FF4500)
    argbWebFirebrick: TColorArgb = (Value: $FFB22222);   // 델파이 clWebFirebrick (#B22222)
    argbWebSaddleBrown: TColorArgb = (Value: $FF8B4513);   // 델파이 clWebSaddleBrown (#8B4513)
    argbWebSienna: TColorArgb = (Value: $FFA0522D);   // 델파이 clWebSienna (#A0522D)
    argbWebPeru: TColorArgb = (Value: $FFCD853F);   // 델파이 clWebPeru (#CD853F)
    argbWebDarkSalmon: TColorArgb = (Value: $FFE9967A);   // 델파이 clWebDarkSalmon (#E9967A)
    argbWebRosyBrown: TColorArgb = (Value: $FFBC8F8F);   // 델파이 clWebRosyBrown (#BC8F8F)
    argbWebPaleGoldenrod: TColorArgb = (Value: $FFEEE8AA);   // 델파이 clWebPaleGoldenrod (#EEE8AA)
    argbWebLightGoldenrodYellow: TColorArgb = (Value: $FFFAFAD2);   // 델파이 clWebLightGoldenrodYellow (#FAFAD2)
    argbWebOlive: TColorArgb = (Value: $FF808000);   // 델파이 clWebOlive (#808000)
    argbWebForestGreen: TColorArgb = (Value: $FF228B22);   // 델파이 clWebForestGreen (#228B22)
    argbWebGreenYellow: TColorArgb = (Value: $FFADFF2F);   // 델파이 clWebGreenYellow (#ADFF2F)
    argbWebChartreuse: TColorArgb = (Value: $FF7FFF00);   // 델파이 clWebChartreuse (#7FFF00)
    argbWebLightGreen: TColorArgb = (Value: $FF90EE90);   // 델파이 clWebLightGreen (#90EE90)
    argbWebAquamarine: TColorArgb = (Value: $FF7FFFD4);   // 델파이 clWebAquamarine (#7FFFD4)
    argbWebSeaGreen: TColorArgb = (Value: $FF2E8B57);   // 델파이 clWebSeaGreen (#2E8B57)
    argbWebGoldenRod: TColorArgb = (Value: $FFDAA520);   // 델파이 clWebGoldenRod (#DAA520)
    argbWebKhaki: TColorArgb = (Value: $FFF0E68C);   // 델파이 clWebKhaki (#F0E68C)
    argbWebOliveDrab: TColorArgb = (Value: $FF6B8E23);   // 델파이 clWebOliveDrab (#6B8E23)
    argbWebGreen: TColorArgb = (Value: $FF008000);   // 델파이 clWebGreen (#008000)
    argbWebYellowGreen: TColorArgb = (Value: $FF9ACD32);   // 델파이 clWebYellowGreen (#9ACD32)
    argbWebLawnGreen: TColorArgb = (Value: $FF7CFC00);   // 델파이 clWebLawnGreen (#7CFC00)
    argbWebPaleGreen: TColorArgb = (Value: $FF98FB98);   // 델파이 clWebPaleGreen (#98FB98)
    argbWebMediumAquamarine: TColorArgb = (Value: $FF66CDAA);   // 델파이 clWebMediumAquamarine (#66CDAA)
    argbWebMediumSeaGreen: TColorArgb = (Value: $FF3CB371);   // 델파이 clWebMediumSeaGreen (#3CB371)
    argbWebDarkGoldenRod: TColorArgb = (Value: $FFB8860B);   // 델파이 clWebDarkGoldenRod (#B8860B)
    argbWebDarkKhaki: TColorArgb = (Value: $FFBDB76B);   // 델파이 clWebDarkKhaki (#BDB76B)
    argbWebDarkOliveGreen: TColorArgb = (Value: $FF556B2F);   // 델파이 clWebDarkOliveGreen (#556B2F)
    argbWebDarkgreen: TColorArgb = (Value: $FF006400);   // 델파이 clWebDarkgreen (#006400)
    argbWebLimeGreen: TColorArgb = (Value: $FF32CD32);   // 델파이 clWebLimeGreen (#32CD32)
    argbWebLime: TColorArgb = (Value: $FF00FF00);   // 델파이 clWebLime (#00FF00)
    argbWebSpringGreen: TColorArgb = (Value: $FF00FF7F);   // 델파이 clWebSpringGreen (#00FF7F)
    argbWebMediumSpringGreen: TColorArgb = (Value: $FF00FA9A);   // 델파이 clWebMediumSpringGreen (#00FA9A)
    argbWebDarkSeaGreen: TColorArgb = (Value: $FF8FBC8F);   // 델파이 clWebDarkSeaGreen (#8FBC8F)
    argbWebLightSeaGreen: TColorArgb = (Value: $FF20B2AA);   // 델파이 clWebLightSeaGreen (#20B2AA)
    argbWebPaleTurquoise: TColorArgb = (Value: $FFAFEEEE);   // 델파이 clWebPaleTurquoise (#AFEEEE)
    argbWebLightCyan: TColorArgb = (Value: $FFE0FFFF);   // 델파이 clWebLightCyan (#E0FFFF)
    argbWebLightBlue: TColorArgb = (Value: $FFADD8E6);   // 델파이 clWebLightBlue (#ADD8E6)
    argbWebLightSkyBlue: TColorArgb = (Value: $FF87CEFA);   // 델파이 clWebLightSkyBlue (#87CEFA)
    argbWebCornFlowerBlue: TColorArgb = (Value: $FF6495ED);   // 델파이 clWebCornFlowerBlue (#6495ED)
    argbWebDarkBlue: TColorArgb = (Value: $FF00008B);   // 델파이 clWebDarkBlue (#00008B)
    argbWebIndigo: TColorArgb = (Value: $FF4B0082);   // 델파이 clWebIndigo (#4B0082)
    argbWebMediumTurquoise: TColorArgb = (Value: $FF48D1CC);   // 델파이 clWebMediumTurquoise (#48D1CC)
    argbWebTurquoise: TColorArgb = (Value: $FF40E0D0);   // 델파이 clWebTurquoise (#40E0D0)
    argbWebCyan: TColorArgb = (Value: $FF00FFFF);   // 델파이 clWebCyan (#00FFFF)
    argbWebAqua: TColorArgb = (Value: $FF00FFFF);   // 델파이 clWebAqua (#00FFFF)
    argbWebPowderBlue: TColorArgb = (Value: $FFB0E0E6);   // 델파이 clWebPowderBlue (#B0E0E6)
    argbWebSkyBlue: TColorArgb = (Value: $FF87CEEB);   // 델파이 clWebSkyBlue (#87CEEB)
    argbWebRoyalBlue: TColorArgb = (Value: $FF4169E1);   // 델파이 clWebRoyalBlue (#4169E1)
    argbWebMediumBlue: TColorArgb = (Value: $FF0000CD);   // 델파이 clWebMediumBlue (#0000CD)
    argbWebMidnightBlue: TColorArgb = (Value: $FF191970);   // 델파이 clWebMidnightBlue (#191970)
    argbWebDarkTurquoise: TColorArgb = (Value: $FF00CED1);   // 델파이 clWebDarkTurquoise (#00CED1)
    argbWebCadetBlue: TColorArgb = (Value: $FF5F9EA0);   // 델파이 clWebCadetBlue (#5F9EA0)
    argbWebDarkCyan: TColorArgb = (Value: $FF008B8B);   // 델파이 clWebDarkCyan (#008B8B)
    argbWebTeal: TColorArgb = (Value: $FF008080);   // 델파이 clWebTeal (#008080)
    argbWebDeepskyBlue: TColorArgb = (Value: $FF00BFFF);   // 델파이 clWebDeepskyBlue (#00BFFF)
    argbWebDodgerBlue: TColorArgb = (Value: $FF1E90FF);   // 델파이 clWebDodgerBlue (#1E90FF)
    argbWebBlue: TColorArgb = (Value: $FF0000FF);   // 델파이 clWebBlue (#0000FF)
    argbWebNavy: TColorArgb = (Value: $FF000080);   // 델파이 clWebNavy (#000080)
    argbWebDarkViolet: TColorArgb = (Value: $FF9400D3);   // 델파이 clWebDarkViolet (#9400D3)
    argbWebDarkOrchid: TColorArgb = (Value: $FF9932CC);   // 델파이 clWebDarkOrchid (#9932CC)
    argbWebMagenta: TColorArgb = (Value: $FFFF00FF);   // 델파이 clWebMagenta (#FF00FF)
    argbWebFuchsia: TColorArgb = (Value: $FFFF00FF);   // 델파이 clWebFuchsia (#FF00FF)
    argbWebDarkMagenta: TColorArgb = (Value: $FF8B008B);   // 델파이 clWebDarkMagenta (#8B008B)
    argbWebMediumVioletRed: TColorArgb = (Value: $FFC71585);   // 델파이 clWebMediumVioletRed (#C71585)
    argbWebPaleVioletRed: TColorArgb = (Value: $FFDB7093);   // 델파이 clWebPaleVioletRed (#DB7093)
    argbWebBlueViolet: TColorArgb = (Value: $FF8A2BE2);   // 델파이 clWebBlueViolet (#8A2BE2)
    argbWebMediumOrchid: TColorArgb = (Value: $FFBA55D3);   // 델파이 clWebMediumOrchid (#BA55D3)
    argbWebMediumPurple: TColorArgb = (Value: $FF9370DB);   // 델파이 clWebMediumPurple (#9370DB)
    argbWebPurple: TColorArgb = (Value: $FF800080);   // 델파이 clWebPurple (#800080)
    argbWebDeepPink: TColorArgb = (Value: $FFFF1493);   // 델파이 clWebDeepPink (#FF1493)
    argbWebLightPink: TColorArgb = (Value: $FFFFB6C1);   // 델파이 clWebLightPink (#FFB6C1)
    argbWebViolet: TColorArgb = (Value: $FFEE82EE);   // 델파이 clWebViolet (#EE82EE)
    argbWebOrchid: TColorArgb = (Value: $FFDA70D6);   // 델파이 clWebOrchid (#DA70D6)
    argbWebPlum: TColorArgb = (Value: $FFDDA0DD);   // 델파이 clWebPlum (#DDA0DD)
    argbWebThistle: TColorArgb = (Value: $FFD8BFD8);   // 델파이 clWebThistle (#D8BFD8)
    argbWebHotPink: TColorArgb = (Value: $FFFF69B4);   // 델파이 clWebHotPink (#FF69B4)
    argbWebPink: TColorArgb = (Value: $FFFFC0CB);   // 델파이 clWebPink (#FFC0CB)
    argbWebLightSteelBlue: TColorArgb = (Value: $FFB0C4DE);   // 델파이 clWebLightSteelBlue (#B0C4DE)
    argbWebMediumSlateBlue: TColorArgb = (Value: $FF7B68EE);   // 델파이 clWebMediumSlateBlue (#7B68EE)
    argbWebLightSlateGray: TColorArgb = (Value: $FF778899);   // 델파이 clWebLightSlateGray (#778899)
    argbWebWhite: TColorArgb = (Value: $FFFFFFFF);   // 델파이 clWebWhite (#FFFFFF)
    argbWebLightgrey: TColorArgb = (Value: $FFD3D3D3);   // 델파이 clWebLightgrey (#D3D3D3)
    argbWebGray: TColorArgb = (Value: $FF808080);   // 델파이 clWebGray (#808080)
    argbWebSteelBlue: TColorArgb = (Value: $FF4682B4);   // 델파이 clWebSteelBlue (#4682B4)
    argbWebSlateBlue: TColorArgb = (Value: $FF6A5ACD);   // 델파이 clWebSlateBlue (#6A5ACD)
    argbWebSlateGray: TColorArgb = (Value: $FF708090);   // 델파이 clWebSlateGray (#708090)
    argbWebWhiteSmoke: TColorArgb = (Value: $FFF5F5F5);   // 델파이 clWebWhiteSmoke (#F5F5F5)
    argbWebSilver: TColorArgb = (Value: $FFC0C0C0);   // 델파이 clWebSilver (#C0C0C0)
    argbWebDimGray: TColorArgb = (Value: $FF696969);   // 델파이 clWebDimGray (#696969)
    argbWebMistyRose: TColorArgb = (Value: $FFFFE4E1);   // 델파이 clWebMistyRose (#FFE4E1)
    argbWebDarkSlateBlue: TColorArgb = (Value: $FF483D8B);   // 델파이 clWebDarkSlateBlue (#483D8B)
    argbWebDarkSlategray: TColorArgb = (Value: $FF2F4F4F);   // 델파이 clWebDarkSlategray (#2F4F4F)
    argbWebGainsboro: TColorArgb = (Value: $FFDCDCDC);   // 델파이 clWebGainsboro (#DCDCDC)
    argbWebDarkGray: TColorArgb = (Value: $FFA9A9A9);   // 델파이 clWebDarkGray (#A9A9A9)
    argbWebBlack: TColorArgb = (Value: $FF000000);   // 델파이 clWebBlack (#000000)

type
  /// <summary>텍스트 세로 정렬 기준점.</summary>
  /// <remarks>
  ///   주의: <b>이것이 있어야 <c>Vcl.StdCtrls</c> 가 끌려 들어오지 않는다</b>.
  ///   <c>TLabel.Layout</c> 이 RTL 의 <c>TTextLayout</c> 을 공개하면 그 타입이
  ///   <c>Vcl.StdCtrls</c> 에만 있어, <b>값을 주려는 모든 앱</b>이 표준 VCL 컨트롤 유닛을
  ///   함께 uses 해야 한다 — SC 컨트롤로 지은 화면에 <c>TButton</c>·<c>TLabel</c> 이 이름으로
  ///   닿게 된다.
  ///   주의: <b>이름이 <c>TD2DTextLayout</c> 이 아닌 까닭</b>: 그 이름은 <c>Vcl.Direct2D</c> 가
  ///   DirectWrite 레이아웃 <b>객체</b>에 이미 쓰고 있다. 두 유닛을 함께 uses 하는 곳이
  ///   많아 충돌한다. 그래서 가로 정렬 <c>TAlignment</c> 과 <b>짝</b>이 되는 이름을 골랐다.
  /// </remarks>
  TVertAlign = (
    svaTop,
    svaCenter,
    svaBottom
  );

  /// <summary>비트맵 브러시의 경계 밖 처리 방식.</summary>
  TBitmapExtend = (
    beClamp,
    beWrap,
    beMirror
  );

  { ---- 그라디언트 정지점 · 글꼴 메트릭 ----
    주의: D2D 타입이 하나도 없는 순수 값이라 Vcl.Direct2D 가 아니라 여기 둔다 — D2D 유닛에
    두면 이것을 주고받는 API 를 백엔드 중립 계약으로 올릴 수 없다
    (올리면 Vcl.Canvas 가 Vcl.Direct2D 를 물어 순환). TStrokeStyle 과 같은 사정이다. }

  /// <summary>그라디언트 색 정지점.</summary>
  TGradientStop = record
    /// <summary>정지점의 색상.</summary>
    Color: TColor;
    /// <summary>정지점의 알파값. 0.0(완전 투명) ~ 1.0(완전 불투명).</summary>
    Alpha: Single;
    /// <summary>그라디언트 축 위의 위치. 0.0(시작점) ~ 1.0(끝점).</summary>
    Offset: Single;
  end;

  /// <summary>
  ///   현재 폰트의 수직 메트릭(px). IDWriteFontFace 의 디자인 단위 값을 폰트 크기로
  ///   스케일한 것이므로 글리프 내용에 좌우되지 않는다('Ag' 같은 문자열을 레이아웃해
  ///   재는 방식과 다르다).
  /// </summary>
  TFontMetrics = record
    /// <summary>베이스라인 위 상승 높이(px).</summary>
    Ascent: Single;
    /// <summary>베이스라인 아래 하강 깊이(px).</summary>
    Descent: Single;
    /// <summary>권장 줄 간격(px) — Ascent+Descent 에 더해지는 여백.</summary>
    LineGap: Single;
    /// <summary>권장 줄 높이(px) = Ascent + Descent + LineGap.</summary>
    LineHeight: Single;
    /// <summary>소문자 x 높이(px).</summary>
    XHeight: Single;
    /// <summary>대문자 높이(px).</summary>
    CapHeight: Single;
    /// <summary>박스 top 에서 베이스라인까지의 거리(px) = Ascent + LineGap. 호출자가
    ///   "top + Height − Descent" 를 매번 다시 계산하지 않도록 미리 더해 둔 편의 필드.</summary>
    Baseline: Single;
    /// <summary>밑줄이 베이스라인에서 아래로 떨어지는 거리(px, 양수 = 아래쪽).
    ///   DWRITE_FONT_METRICS.underlinePosition(음수, em 단위)을 부호 반전 후 스케일한 값 —
    ///   "Ascent + Descent/3" 같은 휴리스틱 대신 폰트가 스스로 알려주는 값이다.</summary>
    UnderlinePosition: Single;
    /// <summary>권장 밑줄 두께(px). DWRITE_FONT_METRICS.underlineThickness 스케일 값.</summary>
    UnderlineThickness: Single;
    /// <summary>취소선이 베이스라인에서 위로 떠 있는 거리(px, 양수 = 위쪽).
    ///   DWRITE_FONT_METRICS.strikethroughPosition 스케일 값.</summary>
    StrikethroughPosition: Single;
    /// <summary>권장 취소선 두께(px). DWRITE_FONT_METRICS.strikethroughThickness 스케일 값.</summary>
    StrikethroughThickness: Single;
  end;

  { ---- 선·화살표 모양 ----
    주의: <b>Vcl.Direct2D 가 아니라 여기 둔다</b>. D2D 타입이 하나도 섞이지 않은 순수
    값 타입이라, D2D 유닛에 두면 이것을 인자로 받는 그리기 API 를 백엔드 중립
    계약으로 올릴 수 없다 — 올리는 순간 Vcl.Canvas 가 Vcl.Direct2D 를 물어 순환이 된다. }
  /// <summary>선 끝 모양.</summary>
  TCapStyle = (
    csFlat,
    csSquare,
    csRound,
    csTriangle
  );

  /// <summary>선 이음새 모양.</summary>
  TLineJoin = (
    ljMiter,
    ljBevel,
    ljRound
  );

  /// <summary>스트로크 스타일. DashPattern 이 비면 실선.</summary>
  /// <remarks>
  ///   대시 캡(dash cap)은 별도 필드 없이 <c>StartCap</c> 을 그대로 재사용한다
  ///   (GetStrokeStyle 에서 <c>LProps.dashCap := CCap[AStroke.StartCap]</c>) — 대시 조각의
  ///   양 끝 모양을 선 시작 캡과 다르게 지정할 필요가 실제로 없어 필드를 늘리지 않은
  ///   의도적 선택이며 버그가 아니다.
  ///   <c>class operator Initialize</c> 가 <c>SolidStroke</c> 와 동일한 기본값(캡=csFlat,
  ///   조인=ljMiter, MiterLimit=10)으로 초기화하므로 <c>var LS: TStrokeStyle;</c> 처럼 바로
  ///   선언해도 안전하지만, 대시 패턴까지 채우려면 <c>SolidStroke</c>/<c>DashStroke</c> 로
  ///   생성하는 것을 권장한다.
  /// </remarks>
  TStrokeStyle = record
    /// <summary>대시 온/오프 길이 배열(선 굵기의 배수). 비어 있으면 실선.</summary>
    DashPattern: TArray<Single>;
    /// <summary>대시 패턴의 시작 오프셋(선 굵기의 배수).</summary>
    DashOffset: Single;
    /// <summary>선의 시작 끝 모양.</summary>
    StartCap: TCapStyle;
    /// <summary>선의 끝 끝 모양.</summary>
    EndCap: TCapStyle;
    /// <summary>선분이 꺾이는 지점의 이음새 모양.</summary>
    LineJoin: TLineJoin;
    /// <summary>ljMiter 일 때 뾰족함을 제한하는 배수.</summary>
    MiterLimit: Single;
    /// <summary>기본값(SolidStroke 와 동일)으로 초기화 — 초기화 없는 var 선언 시 MiterLimit
    /// 등 스칼라 필드가 쓰레기값으로 남아 CreateStrokeStyle 이 실패하는 문제(M-3)를 막는다.</summary>
    class operator Initialize(out ADest: TStrokeStyle);
  end;
  /// <summary>2×3 아핀 변환 행렬 — 이동·회전·확대의 공통 표현.</summary>
  /// <remarks>
  ///   <para>점 <c>(x, y)</c> 는 <c>(x*M11 + y*M21 + DX, x*M12 + y*M22 + DY)</c> 로 옮겨진다.
  ///   D2D 의 <c>D2D_MATRIX_3X2_F</c> · PDF 의 <c>cm</c> · SVG 의 <c>matrix(...)</c> 가
  ///   모두 이 순서라 백엔드마다 성분을 재배열할 일이 없다.</para>
  ///
  ///   <para>주의: <b>회전 방향은 화면 좌표계 기준 시계방향</b>이 양수다(y 축이 아래로 향하므로
  ///   수학 관례와 반대로 보인다). GDI 의 <c>lfEscapement</c> 는 반시계라 부호가 뒤집힌다.</para>
  /// </remarks>
  TMatrix = record
    M11: Single;
    M12: Single;
    M21: Single;
    M22: Single;
    DX: Single;
    DY: Single;

    /// <summary>항등 행렬 — 아무것도 바꾸지 않는다.</summary>
    class function Identity: TMatrix; static;
    /// <summary>평행이동 행렬.</summary>
    class function Translation(ADX, ADY: Single): TMatrix; static;
    /// <summary>원점(0,0) 기준 확대·축소 행렬.</summary>
    class function Scaling(ASX, ASY: Single): TMatrix; static;
    /// <summary>(ACX, ACY) 를 중심으로 도 단위 시계방향 회전 행렬.</summary>
    class function Rotation(ADegrees, ACX, ACY: Single): TMatrix; static;

    /// <summary>이 행렬을 먼저, <c>AOuter</c> 를 나중에 적용하는 합성 행렬.</summary>
    /// <remarks>주의: 순서가 곧 의미다 — <c>안쪽.Concat(바깥쪽)</c> 이라야 「중첩」이 된다.
    ///   뒤집으면 회전 중심이 엉뚱한 곳으로 간다.</remarks>
    function Concat(const AOuter: TMatrix): TMatrix;
  end;

  /// <summary>
  ///   백엔드 중립 드로잉 표면. 같은 렌더링 코드가 <b>래스터(D2D)</b>와 <b>벡터(SVG)</b>
  ///   백엔드를 갈아끼울 수 있게 한다.
  ///
  ///   <para><b>왜 인터페이스가 아니라 추상 클래스인가</b> — 캔버스는 소유 컨트롤이 객체 참조로
  ///   생성·해제하면서 렌더러에는 "빌려주는" 형태로 넘긴다. 인터페이스로 만들면 참조 카운팅이
  ///   이 소유권 모델과 충돌해(임시 참조 해제 시 조기 Destroy → 소유자의 Free 와 이중 해제)
  ///   RC 를 무력화하는 우회 베이스가 따로 필요해진다. 인터페이스의 고유 장점(서로 다른 상속
  ///   계층의 타입도 구현 가능)은 여기서 쓰이지 않으므로, 추상 클래스가 더 단순하고
  ///   호출 비용도 낮다(렌더 루프에서 FillRect 가 수천 번 불린다).</para>
  ///
  ///   <para>좌표는 <c>Single</c>, 색은 ARGB 패킹으로 통일한다. 정수 좌표·<c>TColor</c>+알파
  ///   분리 방식은 이 경계를 통과하지 않는다 — 둘 다 손실 방향 변환이기 때문이다.
  ///   D2D 자체가 실수 네이티브(<c>D2D1RectF</c>)라 실수 좌표는 변환을 늘리는 게 아니라 줄인다.</para>
  ///
  ///   <para>편의를 위한 정수/<c>TColor</c> 오버로드는 <b>구상 클래스에</b> 둔다. 여기에 두면
  ///   백엔드 수만큼 구현 비용이 곱해지고, 스칼라 인자에서 오버로드 해소가 모호해진다.</para>
  /// </summary>
  /// <summary>캔버스가 발급한 그림 손잡이. 0 은 「없음」.</summary>
  /// <remarks>
  ///   주의: <b>발급한 캔버스에서만 뜻이 있다.</b> 다른 캔버스에 넘기면 엉뚱한 그림이
  ///   그려지거나 아무것도 안 그려진다 — 값이 그냥 정수라 컴파일러가 못 막는다.
  /// </remarks>
  TCanvasImage = type Integer;

  /// <summary>넘기는 화소가 메모리에 놓인 방식.</summary>
  /// <remarks>
  ///   주의: <b>윈도 비트맵은 BGR 이다.</b> RGB 로 알고 넘기면 빨강과 파랑이 맞바뀌는데,
  ///   그림이 그럴듯해 보여서 눈으로 잘 안 걸린다.
  /// </remarks>
  TCanvasPixelFormat = (
    /// <summary>B,G,R,A 4바이트 — 윈도 <c>pf32bit</c> 와 <c>TColorArgb</c> 배열이 이 순서다.</summary>
    /// <remarks>알파는 <b>곱하지 않은</b> 것으로 본다.</remarks>
    scpfBgra32,
    /// <summary>B,G,R,A 4바이트인데 색이 <b>이미 알파로 곱해진</b> 것(PBGRA).</summary>
    /// <remarks>
    ///   주의: <b>WIC 디코드 결과가 이것이다.</b> <c>scpfBgra32</c> 로 넘기면 백엔드가 한 번 더
    ///   곱해 <b>반투명이 어두워진다</b> — 그림이 그럴듯해서 눈으로 잘 안 걸린다.
    ///   D2D 는 이 형식을 그대로 쓰고, 문서 백엔드(PDF·SVG)는 되돌려서 싣는다.
    /// </remarks>
    scpfPBgra32,
    /// <summary>R,G,B,A 4바이트.</summary>
    scpfRgba32,
    /// <summary>B,G,R 3바이트 — 윈도 <c>pf24bit</c>.</summary>
    scpfBgr24,
    /// <summary>R,G,B 3바이트.</summary>
    scpfRgb24,
    /// <summary>회색조 1바이트.</summary>
    scpfGray8,
    /// <summary>B,G,R,<b>X</b> 4바이트 — 넷째 바이트를 <b>알파가 아니라 버리는 칸</b>으로 본다.</summary>
    /// <remarks>
    ///   주의: <b>VCL <c>TBitmap</c>(<c>pf32bit</c>)이 정확히 이것이다.</b> 자리는 4바이트인데
    ///   GDI 가 그린 픽셀의 넷째 바이트는 <b>0 으로 남는 일이 흔하다</b>. 그것을 알파로 읽으면
    ///   「완전 투명」이 되어 <b>그림이 통째로 사라진다</b>.
    ///   <para>부르는 쪽마다 <c>or $FF000000</c> 으로 알파를 강제해 이 개념을 <b>손으로
    ///   되풀이</b>하지 않고, 형식으로 말한다.</para>
    ///   <para>주의: <b>「불투명」이라는 뜻이지 「알파 1.0」이 아니다.</b> 백엔드는 넷째 바이트를
    ///   <b>읽지 않고</b> 255 로 친다.</para>
    /// </remarks>
    scpfBgrx32
  );

  TCanvasBase = class;

  { ---- 상주 그리기 상태 ----

    주의: <b>왜 두 벌인가.</b> 위젯을 그릴 때는 모양마다 색이 달라 인자로 받는 편이 짧다
    (<c>FillRect(r, clRed)</c>). 그런데 문서를 조판해 그릴 때는 <b>한 스타일이 수백 호출에
    걸친다</b> — 글자 한 줄, 표 테두리 한 벌, 밑줄 한 줄이 모두 같은 색·같은 굵기다.
    그 자리에서 호출마다 색을 다시 조립하는 것은 되풀이일 뿐 아니라 <b>한 곳만 틀려도
    눈으로 안 걸리는</b> 종류의 실수를 부른다.

    주의: <b>글꼴도 상주 상태다.</b> <c>SetFont</c> 와 <c>FontFamily</c>/<c>FontSize</c> 가
    그것이다 — 펜·브러시도 같은 방식으로 둔다.

    주의: <b>아래는 전부 기존 가상 메서드 위에 얹은 편의층이다.</b> 백엔드는 한 줄도 고치지
    않는다. 새 백엔드도 <c>DrawLineEx</c>·<c>FillRect</c>·<c>DrawText</c> 만 구현하면
    상주 상태가 공짜로 따라온다. }

  /// <summary>캔버스에 상주하는 선 그리기 상태.</summary>
  TCanvasPen = class(TObject)
  private
    FColor: TColor;
    FStroke: TStrokeStyle;
    FVisible: Boolean;
    FWidth: Single;
  public
    constructor Create;

    /// <summary>선 색.</summary>
    property Color: TColor read FColor write FColor;
    /// <summary>선 모양(실선·대시·캡·조인). <see cref="SolidStroke"/>/<see cref="DashStroke"/> 로 만든다.</summary>
    property Stroke: TStrokeStyle read FStroke write FStroke;
    /// <summary>False 면 선을 <b>긋지 않는다</b>(GDI 의 <c>psClear</c> 자리).</summary>
    property Visible: Boolean read FVisible write FVisible;
    /// <summary>선 굵기(px).</summary>
    property Width: Single read FWidth write FWidth;
  end;

  /// <summary>캔버스에 상주하는 채우기 상태.</summary>
  TCanvasBrush = class(TObject)
  private
    FColor: TColor;
    FVisible: Boolean;
  public
    constructor Create;

    /// <summary>채움 색.</summary>
    property Color: TColor read FColor write FColor;
    /// <summary>False 면 <b>채우지 않는다</b>(GDI 의 <c>bsClear</c> 자리).</summary>
    property Visible: Boolean read FVisible write FVisible;
  end;

  /// <summary>캔버스에 상주하는 글꼴 상태.</summary>
  /// <remarks>주의: 가족·크기·굵게·기울임은 <b>여기에 따로 담지 않는다</b> — 캔버스의
  ///   <see cref="TCanvasBase.SetFont"/> 가 단일 원본이고 이 객체는 그것을 읽고 쓸 뿐이다.
  ///   따로 담아 두면 <c>SetFont</c> 를 직접 부른 코드와 값이 갈라진다.</remarks>
  TCanvasFont = class(TObject)
  private
    FCanvas: TCanvasBase;   { 소유자. 수명은 캔버스가 쥔다 }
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

    /// <summary>글꼴 색. 인자 없는 <c>DrawText</c>/<c>TextOut</c> 이 이 색으로 쓴다.</summary>
    property Color: TColor read FColor write FColor;
    /// <summary>글꼴 가족.</summary>
    property Name: string read GetName write SetName;
    /// <summary>글꼴 크기(pt).</summary>
    property Size: Single read GetSize write SetSize;
    /// <summary>굵게·기울임·밑줄·취소선.</summary>
    /// <remarks>
    ///   <para>밑줄·취소선은 <c>SetFont</c> 계약 밖이라 여기에 담고, 글자를 쓸 때 글꼴이
    ///   알려 준 위치·두께(<see cref="TFontMetrics"/>)로 직접 긋는다.</para>
    ///
    ///   <para>주의: <b>그래서 <c>SetFont</c> 는 굵게·기울임만 되돌리고 밑줄·취소선은 남긴다.</b>
    ///   비대칭이라 놓치기 쉽다 — 앞에서 밑줄을 켠 채 <c>SetFont</c> 로 글꼴만 바꾸면
    ///   <b>밑줄이 따라온다</b>. 네 가지를 한 번에 정하려면 <c>SetFont</c> 가 아니라
    ///   <b>이 프로퍼티</b>에 대입한다.</para>
    /// </remarks>
    property Style: TFontStyles read GetStyle write SetStyle;
  end;

  /// <summary><see cref="TCanvasBase.PushState"/> 가 담아 두는 상주 그리기 상태 한 벌.</summary>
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
  /// <summary><c>DrawGlowText</c> 가 받는 흐림(표준편차)의 상한.</summary>
  GLOW_BLUR_MAX = 1000;
  /// <summary><c>DrawGlowText</c> 가 받는 빛 세기의 상한.</summary>
  GLOW_INTENSITY_MAX = 8;

type
  /// <summary>백엔드별 그리기 연산 위에 공통 편의 메서드와 펜·브러시·글꼴 상태를 제공하는 추상 캔버스.</summary>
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
    /// <summary>점들을 하나의 경로로 쌓는다(정수 좌표 +0.5 관례 포함).</summary>
    /// <param name="APoints">꼭짓점들. 비어 있지 않아야 한다 — 부르는 쪽이 검사한다.</param>
    /// <param name="AClose">True 면 마지막에 <c>ClosePath</c>.</param>
    procedure PathFromPoints(const APoints: array of TPoint; AClose: Boolean);
  protected
    procedure SetBoldWeight(AWeight: Integer); virtual;
    /// <summary><see cref="DrawGlowText"/> 의 빛만 그린다(글자는 부르는 쪽이 그 위에 그린다).</summary>
    /// <remarks>
    ///   값은 이미 걸러져 온다: 글자는 비어 있지 않고, <c>ABlur</c> 는 0 보다 크고 <c>GLOW_BLUR_MAX</c> 이하,
    ///   <c>AIntensity</c> 는 0 보다 크고 <c>GLOW_INTENSITY_MAX</c> 이하다.
    ///   주의: 기반은 아무것도 그리지 않는다 — 흐림을 못 하는 면에서는 글자만 나온다.
    /// </remarks>
    procedure DrawTextGlow(const ARect: TRect; const AText: string; AAlignment: TAlignment;
      AGlowColor: TColor; ABlur, AIntensity, AAlpha: Single; APadding: Integer; ATrimming: Boolean;
      AUnderline, AStrikeOut: Boolean); virtual;
  public
    /// <summary>인스턴스마다 다른 번호. <b>절대 재사용되지 않는다.</b></summary>
    /// <remarks>
    ///   주의: <b>캔버스를 포인터로 식별하지 말 것.</b> 해제된 캔버스의 <b>주소가 재사용</b>되면
    ///   「같은 캔버스」로 오판해, 그 캔버스가 발급했던 손잡이를 새 캔버스에 대고 쓰게 된다 —
    ///   목록이 비어 있으므로 <b>아무것도 안 그려지고</b> 예외도 나지 않는다.
    ///   (리포트 그림 캐시가 이것 때문에 두 번째 그리기부터 그림을 빠뜨렸다.
    ///   앞선 판은 <c>ID2D1RenderTarget</c> 참조를 들고 있어 우연히 안전했다.)
    /// </remarks>
    property Id: Cardinal read FId;

    constructor Create;
    destructor Destroy; override;

    { ---- 상주 그리기 상태 ----
      선언부 위쪽 「상주 그리기 상태」 주석 참조. 전부 아래 가상 메서드 위에 얹혀 있다. }

    /// <summary>상주 선 상태. <c>DrawRect</c>·<c>PenLineTo</c> 등 인자 없는 판이 이것을 읽는다.</summary>
    property Pen: TCanvasPen read FPen;
    /// <summary>상주 채움 상태. <c>FillRect</c> 등 인자 없는 판이 이것을 읽는다.</summary>
    property Brush: TCanvasBrush read FBrush;
    /// <summary>상주 글꼴 상태. <c>SetFont</c> 를 읽고 쓰는 창구이며 색·밑줄·취소선을 더 얹는다.</summary>
    property Font: TCanvasFont read FFont;

    /// <summary>굵은 글자의 굵기(<c>SetFont</c> 의 <c>ABold</c>, <c>fsBold</c>). 기본 600.</summary>
    /// <remarks>600(Semibold)은 Windows 11 화면의 강조 글자다. 문서를 그리는 쪽은 700(Bold)을 고르면 델파이·Word 와 같은
    ///   굵기가 된다. 주의: 둘이 다른 것은 Semibold 를 따로 가진 글꼴(Segoe UI, Cascadia Code …)뿐이다 — 맑은 고딕·Arial 처럼
    ///   없는 글꼴은 600 에도 Bold 가 나온다. 잰 값도 함께 바뀌므로 재기 전에 정한다.</remarks>
    property BoldWeight: Integer read FBoldWeight write SetBoldWeight;

    /// <summary><see cref="Pen"/>·<see cref="Brush"/>·<see cref="Font"/> 와 펜 위치를 한 벌로
    ///   담아 둔다. <see cref="PopState"/> 로 되돌린다.</summary>
    /// <remarks>
    ///   <para>주의: <b>반드시 <c>try..finally</c> 로 짝을 맞춘다.</b> push 와 pop 사이에서 예외가
    ///   빠져나가면 그 상태가 <b>다음에 그리는 것으로 새어 나간다</b> — 엉뚱한 색·굵기로
    ///   그려지는데 예외는 이미 지나가 버려 원인을 짚기 어렵다.</para>
    ///
    ///   <para><c>PushClip</c>·<c>PushTransform</c> 과 <b>다른 스택</b>이다. 클립·변환은
    ///   그리기 대상(백엔드)의 상태이고 이것은 <b>그리는 도구</b>의 상태다.</para>
    /// </remarks>
    procedure PushState;
    /// <summary>마지막 <see cref="PushState"/> 시점의 상태로 되돌린다.</summary>
    /// <remarks>주의: 쌓인 것이 없으면 <b>아무것도 하지 않는다</b>. 짝이 안 맞는 pop 이 있는
    ///   그림은 이미 틀린 것이지만, 여기서 예외를 던지면 그리는 도중에 화면이 통째로
    ///   사라져 더 나쁜 결말이 된다.</remarks>
    procedure PopState;
    /// <summary>지금 쌓여 있는 상태 수. 짝이 맞는지 확인할 때 쓴다.</summary>
    function  StateDepth: Integer;

    /// <summary>펜 위치를 옮긴다(긋지 않는다).</summary>
    /// <remarks>주의: 경로를 쌓는 <see cref="MoveTo"/> 와 <b>다른 것</b>이다 — 그쪽은
    ///   <c>FillPath</c>/<c>StrokePath</c> 로 닫는 경로 버퍼를 만들고, 이쪽은 <c>PenLineTo</c>
    ///   한 번마다 <b>곧바로 한 도막을 긋는다</b>.</remarks>
    /// <param name="AX">옮길 X.</param>
    /// <param name="AY">옮길 Y.</param>
    procedure PenMoveTo(AX, AY: Integer);
    /// <summary>펜 위치에서 (AX, AY) 까지 <see cref="Pen"/> 으로 긋고 펜 위치를 옮긴다.</summary>
    /// <param name="AX">끝점 X.</param>
    /// <param name="AY">끝점 Y.</param>
    procedure PenLineTo(AX, AY: Integer);

    /// <summary><see cref="Brush"/> 로 채우고 <see cref="Pen"/> 으로 두른다.</summary>
    /// <param name="ARect">대상 사각형.</param>
    procedure PaintRect(const ARect: TRect);
    /// <summary><see cref="Brush"/> 로 채우고 <see cref="Pen"/> 으로 두른 타원.</summary>
    /// <param name="ARect">타원이 들어갈 사각형.</param>
    procedure PaintEllipse(const ARect: TRect);
    /// <summary><see cref="Brush"/> 로 채우고 <see cref="Pen"/> 으로 두른 다각형.</summary>
    /// <param name="APoints">꼭짓점들. 마지막 점은 첫 점과 자동으로 이어진다.</param>
    /// <remarks>주의: <b>펜 위치를 옮기지 않는다</b> — GDI 의 <c>Polygon</c> 과 같다.
    ///   테두리는 <b>한 경로</b>로 긋는다(대시가 이어지고 이음새가 먹는다).</remarks>
    procedure PaintPolygon(const APoints: array of TPoint);
    /// <summary><see cref="Pen"/> 으로 꺾은선을 긋는다(닫지 않는다).</summary>
    /// <param name="APoints">꼭짓점들.</param>
    /// <remarks>주의: <b>펜 위치를 옮기지 않는다</b> — GDI 의 <c>Polyline</c> 과 같다.</remarks>
    procedure PenPolyline(const APoints: array of TPoint);

    /// <summary><see cref="Font"/> 로 글자를 쓴다. <c>AY</c> 는 <b>상단 기준</b>이고, 기준선은 언제나
    ///   <c>AY + GetFontMetrics.Ascent</c> 다(GDI 의 <c>TextOut</c> 과 같다).</summary>
    /// <remarks>밑줄·취소선은 글꼴이 알려 준 위치·두께로 직접 긋는다.
    ///   <para>주의: <c>DrawText</c> 와 다르다 — 그쪽은 글꼴의 줄 사이 여백(LineGap)을 글자 <b>위</b>에 넣고 그린다.
    ///   <see cref="TextExtent"/> 로 잰 상자에 맞는 것은 이 메서드다.</para></remarks>
    /// <param name="AX">왼쪽.</param>
    /// <param name="AY">상단.</param>
    /// <param name="AText">쓸 글자.</param>
    procedure TextOut(AX, AY: Integer; const AText: string);
    /// <summary>현재 글꼴로 글자를 재어 정수 크기로 돌려준다.</summary>
    /// <remarks>주의: 높이는 <c>MeasureText.cy</c>(=줄 간격이 섞인 레이아웃 높이)가 아니라
    ///   <b>Ascent+Descent</b> 다. 상자 높이를 이 값으로 잡는 자리가 많아, 줄 간격이 섞이면
    ///   글꼴마다 몇 픽셀씩 커진다.</remarks>
    /// <param name="AText">잴 글자.</param>
    /// <returns>정수 픽셀 크기.</returns>
    function  TextExtent(const AText: string): TSize;
  public
    { 주의: 아래 메서드 중 일부에 붙은 overload 는 이 클래스 안에 동명 메서드가 있어서가 아니라,
      구상 캔버스(TD2DCanvas)가 기존 정수/TColor 시그니처를 같은 이름으로 함께 갖기
      때문이다 — 델파이는 상속 경계를 넘어 오버로드하려면 베이스 쪽도 overload 여야 한다.
      이것이 없으면 구상 클래스의 기존 API 가 베이스 메서드를 '가리는'(hide) 것이 되어
      백엔드 중립 경로에서 호출되지 않는다. }

    /// <summary>그리기 시작. 대상이 없거나 디바이스 손실이면 False — 호출자는 이번 프레임을 건너뛴다.</summary>
    function  BeginDraw: Boolean; overload; virtual; abstract;
    /// <summary>그리기 종료. 미해제 클립은 구현이 방어적으로 정리한다.</summary>
    procedure EndDraw; virtual; abstract;
    /// <summary>전체 표면을 지정 색으로 채운다.</summary>
    procedure Clear(const AColor: TColorArgb); overload; virtual; abstract;

    /// <summary>단색 사각형 채우기.</summary>
    procedure FillRect(const ARect: TRectF; const AColor: TColorArgb); overload; virtual; abstract;
    /// <summary>사각형 테두리만 그리기(채움 없음).</summary>
    procedure StrokeRect(const ARect: TRectF; const AColor: TColorArgb; AWidth: Single); virtual; abstract;
    /// <summary>직선 세그먼트.</summary>
    procedure DrawLine(AX1, AY1, AX2, AY2: Single; const AColor: TColorArgb; AWidth: Single); overload; virtual; abstract;
    /// <summary>단색 원 채우기.</summary>
    procedure FillCircle(ACX, ACY, AR: Single; const AColor: TColorArgb); overload; virtual; abstract;

    /// <summary>사각형을 2색 선형 그라디언트로 채운다.</summary>
    procedure FillRectGradient(const ARect: TRectF; const AColor1, AColor2: TColorArgb;
      AVertical: Boolean = True); virtual; abstract;
    /// <summary>현재 경로를 2색 선형 그라디언트로 채운다.</summary>
    /// <param name="ABounds">그라디언트 축을 정하는 기준 사각형.</param>
    procedure FillPathGradient(const AColor1, AColor2: TColorArgb; const ABounds: TRectF;
      AVertical: Boolean = True); virtual; abstract;

    /// <summary>새 경로 시작(이전 경로 버퍼를 비운다).</summary>
    procedure BeginPath; virtual; abstract;
    /// <summary>새 서브패스의 시작점으로 이동.</summary>
    procedure MoveTo(AX, AY: Single); virtual; abstract;
    /// <summary>현재 점에서 직선 연결.</summary>
    procedure LineTo(AX, AY: Single); virtual; abstract;
    /// <summary>3차 베지어 곡선 연결.</summary>
    procedure BezierTo(ACX1, ACY1, ACX2, ACY2, AX, AY: Single); virtual; abstract;
    /// <summary>경로에 원호 세그먼트 추가(각도는 라디안).</summary>
    procedure PathArc(ACx, ACy, AR: Single; AStartRad, ASweepRad: Single); virtual; abstract;
    /// <summary>현재 서브패스를 닫는다.</summary>
    procedure ClosePath; virtual; abstract;
    /// <summary>현재 경로를 단색으로 채운다.</summary>
    procedure FillPath(const AColor: TColorArgb); virtual; abstract;
    /// <summary>현재 경로를 단색으로 스트로크한다.</summary>
    procedure StrokePath(const AColor: TColorArgb; AWidth: Single); virtual; abstract;
    /// <summary>현재 경로를 2색 선형 그라디언트로 스트로크한다.</summary>
    procedure StrokePathGradient(const AColor1, AColor2: TColorArgb; const ABounds: TRectF;
      AVertical: Boolean; AWidth: Single); virtual; abstract;
    /// <summary>현재 경로를 파선/점선으로 스트로크한다.</summary>
    /// <param name="ADotted">True 면 점선, False 면 파선.</param>
    procedure StrokePathDashed(const AColor: TColorArgb; AWidth: Single; ADotted: Boolean); virtual; abstract;

    { ---- 경로 조합 (위의 원시 기능으로 만든 구상 메서드 — 백엔드마다 구현하지 않는다) ---- }

    /// <summary>
    ///   점들을 현재 경로에 잇는다. <paramref name="ASmooth"/> 면 곡선으로 잇는다.
    /// </summary>
    /// <param name="APts">이을 점들. 비어 있으면 아무것도 하지 않는다.</param>
    /// <param name="ASmooth">
    ///   True 면 Catmull-Rom 을 <b>3차 베지어로 변환</b>해 잇는다. 점이 3개 미만이면 무시된다.
    /// </param>
    /// <remarks>
    ///   <para><c>BeginPath</c> 는 호출자가 부른다 — 다른 경로 조각과 이어 붙일 수 있어야 하기
    ///   때문이다.</para>
    ///   <para>주의: 곡선을 잘게 샘플링해 직선으로 잇지 않는다. 샘플 간격이 몇 픽셀인 작은 그래프에서는
    ///   그 직선들이 그대로 각져 보인다. 베지어로 넘기면 백엔드가 해상도에 맞춰 곡선을 만든다.
    ///   Catmull-Rom 구간 p1→p2 의 제어점은 c1 = p1+(p2-p0)/6, c2 = p2-(p3-p1)/6.</para>
    /// </remarks>
    procedure PathPolyline(const APts: TArray<TPointF>; ASmooth: Boolean = False);

    /// <summary>
    ///   가운데가 빈 부채꼴 띠(도넛 조각)를 현재 경로에 넣고 닫는다.
    /// </summary>
    /// <param name="ACx">중심 X.</param>
    /// <param name="ACy">중심 Y.</param>
    /// <param name="AOuter">바깥 반지름.</param>
    /// <param name="AInner">안쪽 반지름. <b>0 이면 부채꼴</b>(파이 조각)이 된다.</param>
    /// <param name="AStartRad">시작 각(라디안). 3시 방향이 0, 시계 방향이 양수.</param>
    /// <param name="ASweepRad">도는 각(라디안).</param>
    /// <remarks>
    ///   <c>BeginPath</c> 는 호출자가 부른다. 파이·도넛 조각, 게이지 구간 띠, 진행률 링이
    ///   모두 이 하나로 그려진다.
    /// </remarks>
    procedure PathArcBand(ACx, ACy, AOuter, AInner, AStartRad, ASweepRad: Single);

    /// <summary>이후 <c>DrawText</c>/<c>MeasureText</c> 에 쓸 글꼴 지정. <c>ASize</c> 는 pt 단위.</summary>
    /// <remarks><c>AItalic</c> 은 <c>ICPCanvas</c> 원본에 없던 파라미터다 — 기존 SC 구상 캔버스의
    ///   <c>SetFont</c> 가 이미 4개 파라미터를 받고 있어, 베이스를 3개로 두면 두 시그니처가
    ///   기본값 때문에 서로 모호해진다(<c>SetFont(F, 10, True)</c> 가 양쪽에 매치). 백엔드 구현
    ///   비용이 사실상 0 이라 베이스에 흡수하는 쪽이 낫다.</remarks>
    procedure SetFont(const AFamily: string; ASize: Single; ABold: Boolean = False;
      AItalic: Boolean = False); virtual; abstract;
    /// <summary>현재 글꼴 기준 텍스트 크기(px).</summary>
    function  MeasureText(const AText: string): TSizeF; virtual; abstract;
    /// <summary>텍스트를 그린다. <c>AY</c> 는 <b>상단(top) 기준</b>이며 베이스라인이 아니다.</summary>
    /// <param name="AAngle">회전각(도). 0 이면 회전 없음.</param>
    procedure DrawText(const AText: string; AX, AY: Single; const AColor: TColorArgb;
      AAlign: TAlignment = taLeftJustify; AAngle: Single = 0); overload; virtual; abstract;

    /// <summary>사각형 클립을 스택에 push.</summary>
    procedure PushClip(const ARect: TRectF); overload; virtual; abstract;

    /// <summary>
    ///   <b>현재 경로 버퍼</b>를 클립 모양으로 스택에 push 한다 — 사각형이 아닌 클립.
    /// </summary>
    /// <remarks>
    ///   <para><c>BeginPath</c>…<c>ClosePath</c> 로 만든 모양을 그대로 클립으로 쓴다.
    ///   타원·삼각형·마름모처럼 경계 사각형이 곧 클립이 아닌 도형에 필요하다 —
    ///   사각형으로 클립하면 도형 밖 모서리에 내용이 <b>비어져 나온다</b>.</para>
    ///
    ///   <para>주의: <c>PushClip</c> 과 <b>같은 LIFO 스택</b>이다. 어느 쪽으로 push 했든
    ///   <see cref="PopClip"/> 하나로 닫는다.</para>
    ///
    ///   <para>주의: <b>실패해도 스택에는 반드시 쌓는다.</b> 경로가 비었거나 백엔드가
    ///   지원하지 않아도 push 한 것으로 세지 않으면 뒤따르는 <c>PopClip</c> 이 남의
    ///   클립을 벗겨, <b>엉뚱한 자리가 잘리거나 새어 나온다</b>.</para>
    ///
    ///   <para>주의: 경로 버퍼는 이 호출로 <b>소모되지 않는다</b> — push 한 뒤 같은 경로를
    ///   그대로 <c>FillPath</c> 로 칠할 수 있다.</para>
    /// </remarks>
    procedure PushClipPath; virtual; abstract;

    /// <summary>이후 그리는 것에 전체 투명도를 먹인다. <see cref="PopClip"/> 으로 닫는다.</summary>
    /// <param name="AOpacity">0(완전 투명) ~ 1(불투명).</param>
    /// <remarks>
    ///   <para>주의: <c>PushClip</c> 과 <b>같은 LIFO 스택</b>이다 — 닫는 것은 <c>PopClip</c> 하나다.</para>
    ///
    ///   <para>주의: 기반 구현은 <b>아무것도 하지 않되 스택에는 쌓는다</b>. 레이어가 없는 백엔드에서
    ///   내용이 불투명하게 나오는 것은 받아들이지만, push 를 세지 않으면 뒤따르는 <c>PopClip</c>
    ///   이 남의 클립을 벗겨 <b>엉뚱한 자리가 잘린다</b> — 그쪽이 훨씬 나쁜 결말이다.</para>
    /// </remarks>
    procedure PushOpacity(AOpacity: Single); virtual;

    /// <summary>모서리가 둥근 사각형으로 클립을 push 한다. <see cref="PopClip"/> 으로 닫는다.</summary>
    /// <param name="ARect">클립 영역.</param>
    /// <param name="ARadius">모서리 반경(px). 0 이면 <see cref="PushClip"/> 과 같다.</param>
    /// <remarks>
    ///   주의: <b>이 호출 뒤 경로 버퍼의 내용은 정해져 있지 않다</b> — 기반 구현은 버퍼에
    ///   둥근 사각형을 그려 쓰고, D2D 는 네이티브 레이어라 버퍼를 건드리지 않는다.
    ///   호출 전에 만든 경로를 호출 뒤에 쓰면 <b>백엔드마다 다른 그림</b>이 된다.
    ///   경로가 필요하면 이 호출 <b>뒤에</b> 다시 만들 것.
    /// </remarks>
    procedure PushClipRoundRect(const ARect: TRectF; ARadius: Single); virtual;

    /// <summary>가장 최근 <c>PushClip</c>/<c>PushClipPath</c> 를 pop.</summary>
    procedure PopClip; virtual; abstract;

    /// <summary>현재 변환에 <c>AMatrix</c> 를 <b>곱해</b> push 한다(덮어쓰지 않는다).</summary>
    /// <remarks>
    ///   <para>주의: <b>클립과 변환은 제대로 중첩해야 한다.</b> D2D 는 둘을 별도 스택으로
    ///   들지만 문서 백엔드(PDF·SVG)는 <b>한 스택</b>이다 — PDF 의 <c>q</c>/<c>Q</c> 가
    ///   클립과 좌표계를 함께 저장·복원하기 때문이다. 그래서 교차(<c>PushClip</c> →
    ///   <c>PushTransform</c> → <c>PopClip</c> → <c>PopTransform</c>)하면 <b>PDF·SVG 에서만</b>
    ///   좌표계가 어긋난다. 연 순서의 역순으로 닫을 것.</para>
    ///
    ///   <para>주의: 실패해도 스택에는 쌓는다 — <see cref="PushClipPath"/> 와 같은 이유.</para>
    /// </remarks>
    procedure PushTransform(const AMatrix: TMatrix); overload; virtual; abstract;
    /// <summary>가장 최근 <c>PushTransform</c> 을 되돌린다.</summary>
    procedure PopTransform; virtual; abstract;

    /// <summary>(ACX, ACY) 를 중심으로 <c>ADegrees</c> 만큼(시계방향) 회전시켜 push.</summary>
    procedure RotateAround(ACX, ACY, ADegrees: Single); overload; virtual;
    /// <summary>평행이동을 push.</summary>
    procedure TranslateBy(ADX, ADY: Single); virtual;
    /// <summary>원점(0,0) 기준 확대·축소를 push.</summary>
    procedure ScaleBy(ASX, ASY: Single); virtual;

    /// <summary>픽셀 그리드를 그린다(heatmap 용).</summary>
    /// <param name="ARgba">좌상단부터 행 우선으로 채운 <c>AGridW * AGridH</c> 개 색. 반투명한 색은 RGB 에 알파를
    ///   미리 곱해 넘긴다(premultiplied).</param>
    /// <param name="ASmooth">True 면 보간 확대, False 면 최근접(픽셀 경계 유지).</param>
    /// <remarks>
    ///   주의: <b>그림에는 쓰지 말 것</b> — 부를 때마다 화소 전체를 넘기므로, 문서 백엔드는
    ///   같은 그림을 <b>그릴 때마다 새로 싣는다</b>. 그림은
    ///   <see cref="CreateImage"/>/<see cref="DrawImage"/> 로 <b>한 번 등록해 여러 번</b> 그린다.
    ///   셀 하나가 곧 색인 격자(열지도·범례)에는 이쪽이 맞다 — SVG 백엔드는 보이는 칸이 적으면
    ///   셀마다 사각형을, 많으면 그림 한 장을 낸다.
    /// </remarks>
    procedure DrawPixels(const ARect: TRectF; const ARgba: TArray<TColorArgb>;
      AGridW, AGridH: Integer; ASmooth: Boolean); virtual; abstract;

    /// <summary>
    ///   화소로 그림을 등록하고 <b>손잡이</b>를 받는다.
    /// </summary>
    /// <param name="AWidth">가로 화소 수.</param>
    /// <param name="AHeight">세로 화소 수.</param>
    /// <param name="APixels">첫 행의 첫 화소를 가리키는 포인터.</param>
    /// <param name="AStride">
    ///   한 행의 바이트 수. <b>음수면 아래에서 위로</b> 쌓인 것이다(윈도 DIB 가 그렇다) —
    ///   그때 <c>APixels</c> 는 <b>마지막 행</b>을 가리킨다.
    /// </param>
    /// <param name="AFormat">화소가 메모리에 놓인 방식.</param>
    /// <returns>이 캔버스에서만 뜻이 있는 손잡이. 실패하면 0.</returns>
    /// <remarks>
    ///   <para>주의: <b>왜 손잡이인가</b> — 문서 백엔드(PDF·SVG)는 그림을 파일에 <b>싣는다</b>.
    ///   그릴 때마다 화소를 넘기면 같은 그림이 <b>여러 벌</b> 실려 파일이 몇 배가 된다.
    ///   한 번 등록해 여러 번 그리는 것이 이 계약의 존재 이유다.</para>
    ///
    ///   <para>주의: <b>수명은 캔버스가 맡는다.</b> 캔버스가 사라지면 등록한 그림도 사라진다.
    ///   화면 캔버스처럼 오래 사는 것에서 그림을 계속 만들면 쌓이므로
    ///   <see cref="ReleaseImage"/> 로 놓는다.</para>
    /// </remarks>
    function  CreateImage(AWidth, AHeight: Integer; APixels: PByte; AStride: Integer;
      AFormat: TCanvasPixelFormat): TCanvasImage; virtual; abstract;

    /// <summary>등록한 그림을 사각형에 맞춰 그린다.</summary>
    /// <param name="AImage"><see cref="CreateImage"/> 가 준 손잡이. 0 이면 아무것도 하지 않는다.</param>
    /// <param name="ARect">놓을 자리. 비율은 <b>맞추지 않는다</b> — 부르는 쪽이 정한다.</param>
    /// <param name="AOpacity">불투명도 0.0~1.0.</param>
    /// <param name="ASmooth">True 면 보간 확대, False 면 최근접.</param>
    procedure DrawImage(AImage: TCanvasImage; const ARect: TRectF;
      AOpacity: Single = 1.0; ASmooth: Boolean = True); virtual; abstract;

    /// <summary>등록한 그림을 놓는다.</summary>
    /// <remarks>
    ///   주의: <b>이미 문서에 실린 백엔드(PDF)는 아무것도 하지 않는다</b> — 실은 것을 되돌릴
    ///   방법이 없다. 그래서 기본 구현이 비어 있고, 부르는 쪽은 언제나 불러도 된다.
    /// </remarks>
    procedure ReleaseImage(AImage: TCanvasImage); virtual;

    { ---- VCL 식 편의 계층 ----

      주의: <b>왜 이식 가능한 계약에 VCL 색·좌표가 섞여 있나</b> — 리포트 엔진의 그리기
      코드가 <c>TD2DCanvas</c> 의 이 형태를 <b>211곳</b>에서 부른다. 그 계약을
      <c>TCanvasBase</c> 로 넓히려면 둘 중 하나다: 호출부 211곳을 <c>TColorArgb</c>·
      <c>TRectF</c> 로 손수 옮기거나, 이 계층을 여기 두거나.
      앞쪽은 그리기 코드에서 색·좌표를 211번 바꾸는 일이라 <b>그럴듯하지만 다른 그림</b>이
      나올 자리가 211개 생긴다 — 그것을 기계로 잡을 방법이 없다.

      주의: <b>구현은 한 곳뿐</b>이다. 여기서 원시 명령으로 풀어 두면 D2D·PDF·SVG 가 모두
      같은 결과를 낸다. D2D 는 네이티브 구현을 <c>override</c> 로 유지해 품질을 잃지 않는다.

      주의: <b>D2D 타입을 노출하는 것은 여기 올리지 않는다</b>(<c>DrawBitmap(ID2D1Bitmap)</c>·
      <c>CreateBitmapFrom…</c>·<c>PushLayerGeometry</c>). 그것들을 쓰는 자리는
      <see cref="CreateImage"/>/<see cref="DrawImage"/> 로 옮겨야 한다 — 이식할 수 없다. }

    /// <summary><see cref="Pen"/> 으로만 두른다(채우지 않는다).</summary>
    /// <remarks>색 인자가 없는 판은 <b>상주 상태</b>를 읽는다 — 색·굵기·대시를 <c>Pen</c> 에서 가져온다.</remarks>
    /// <param name="ARect">대상 사각형.</param>
    procedure DrawRect(const ARect: TRect); overload;
    /// <summary>사각형 테두리(VCL 색).</summary>
    procedure DrawRect(const ARect: TRect; AColor: TColor; AAlpha: Single = 1.0;
      AWidth: Single = 1.0); overload; virtual;
    /// <summary>사각형 테두리 — 실수 좌표판.</summary>
    /// <remarks>좌표를 <b>주어진 그대로</b> 쓴다. 정수판처럼 획 폭의 절반을 안으로 들이지 않으므로,
    /// 1px 선을 픽셀에 맞추려면 부르는 쪽이 x.5 좌표를 준다.</remarks>
    /// <param name="ARect">획의 중심선이 지나는 사각형.</param>
    /// <param name="AColor">선 색(알파 포함).</param>
    /// <param name="AWidth">선 굵기(디바이스 독립 픽셀).</param>
    procedure DrawRect(const ARect: TRectF; const AColor: TColorArgb; AWidth: Single = 1.0); overload; virtual;
    /// <summary>가로선.</summary>
    procedure DrawHLine(AX1, AX2, AY: Integer; AColor: TColor; AAlpha: Single = 1.0;
      AWidth: Single = 1.0); virtual;
    /// <summary>세로선.</summary>
    procedure DrawVLine(AX, AY1, AY2: Integer; AColor: TColor; AAlpha: Single = 1.0;
      AWidth: Single = 1.0); virtual;
    /// <summary>모서리가 둥근 사각형 채우기.</summary>
    procedure FillRoundRect(const ARect: TRect; ARadius: Integer; AColor: TColor;
      AAlpha: Single = 1.0); overload; virtual;
    /// <summary>모서리가 둥근 사각형 테두리.</summary>
    procedure DrawRoundRectOutline(const ARect: TRect; ARadius: Integer; AColor: TColor;
      AAlpha: Single = 1.0; AWidth: Single = 1.0); overload; virtual;
    /// <summary>타원 채우기.</summary>
    procedure FillEllipse(const ARect: TRect; AColor: TColor; AAlpha: Single = 1.0);
      overload; virtual;
    /// <summary>모서리가 둥근 사각형 채우기 — 실수 좌표판.</summary>
    /// <remarks>정수판은 좌표를 픽셀 경계로 반올림하므로, 크기가 연속으로 변하는 것(진행 막대·
    /// 슬라이더 트랙)을 그리면 한 픽셀씩 계단처럼 움직인다. 이 판은 부분 픽셀을 안티에일리어싱으로 그린다.</remarks>
    /// <param name="ARect">채울 사각형.</param>
    /// <param name="ARadius">모서리 반지름. 높이의 절반이면 알약 모양이 된다.</param>
    /// <param name="AColor">채울 색(알파 포함).</param>
    procedure FillRoundRect(const ARect: TRectF; ARadius: Single; const AColor: TColorArgb); overload; virtual;
    /// <summary>모서리가 둥근 사각형 테두리 — 실수 좌표판.</summary>
    /// <remarks>좌표를 <b>주어진 그대로</b> 쓴다(정수판의 반 획 인셋이 없다).</remarks>
    /// <param name="ARect">획의 중심선이 지나는 사각형.</param>
    /// <param name="ARadius">모서리 반지름.</param>
    /// <param name="AColor">선 색(알파 포함).</param>
    /// <param name="AWidth">선 굵기.</param>
    procedure DrawRoundRectOutline(const ARect: TRectF; ARadius: Single; const AColor: TColorArgb;
      AWidth: Single = 1.0); overload; virtual;
    /// <summary>타원 채우기 — 실수 좌표판.</summary>
    /// <param name="ARect">타원에 외접하는 사각형.</param>
    /// <param name="AColor">채울 색(알파 포함).</param>
    procedure FillEllipse(const ARect: TRectF; const AColor: TColorArgb); overload; virtual;
    /// <summary>두 색 사이의 선형 그라디언트로 사각형 채우기.</summary>
    procedure FillGradientRect(const ARect: TRect; AFrom, ATo: TColor;
      AVertical: Boolean = True; AAlpha: Single = 1.0); overload; virtual;
    /// <summary>다각형 채우기.</summary>
    procedure FillPolygon(const APoints: array of TPoint; AColor: TColor;
      AAlpha: Single = 1.0); overload; virtual;
    /// <summary>다각형 테두리.</summary>
    procedure DrawPolygon(const APoints: array of TPoint; AColor: TColor;
      AAlpha: Single = 1.0; AWidth: Single = 1.0); overload; virtual;
    /// <summary>호(도 단위, 화면 좌표계 시계 방향).</summary>
    procedure DrawArc(ACX, ACY: Single; AR: Single; AStartDeg, ASweepDeg: Single;
      AColor: TColor; AAlpha: Single = 1.0; AWidth: Single = 1.0); overload; virtual;
    /// <summary>체크 표시.</summary>
    procedure DrawCheckmark(ACX, ACY, ASize: Integer; AColor: TColor;
      AAlpha: Single = 1.0; AStrokeWidth: Single = 1.5); virtual;
    /// <summary>점선 초점 사각형.</summary>
    procedure DrawFocusRect(const ARect: TRect; AColor: TColor;
      AAlpha: Single = 0.5); overload; virtual;

    /// <summary>VCL <c>TBitmap</c> 을 대상 사각형에 맞춰 <b>불투명하게</b> 그린다.</summary>
    /// <param name="ABitmap">그릴 비트맵. <c>nil</c> 이거나 크기가 0 이면 아무 일도 하지 않는다.</param>
    /// <param name="ADest">놓을 자리. 비율은 맞추지 않는다.</param>
    /// <param name="ASmooth">확대·축소 시 보간할지.</param>
    /// <remarks>
    ///   <para>주의: <b>알파를 강제로 채운다.</b> <c>pf32bit</c> 비트맵이라도 VCL/GDI 가 그린 픽셀의
    ///   네 번째 바이트는 <c>0</c> 으로 남는 일이 흔하다. 그대로 넘기면 백엔드가 "완전 투명"으로
    ///   읽어 <b>그림이 통째로 사라지는데 예외는 나지 않는다</b>. 알파가 실제로 실린 비트맵은
    ///   <see cref="DrawBitmapAlpha"/> 를 쓴다.</para>
    ///
    ///   <para>주의: <b>구현이 <see cref="DrawPixels"/> 가 아니라 <see cref="CreateImage"/> 인 이유</b> —
    ///   <c>DrawPixels</c> 는 색인 격자용이라 SVG 백엔드가 작은 그림을 <b>셀마다 사각형</b>으로 내고,
    ///   큰 그림도 그릴 때마다 새로 싣는다. D2D 의 같은 이름 메서드는 <c>DrawPixels</c> 로
    ///   푸는데(그쪽에선 그냥 비트맵 업로드다) <b>그 구현을 여기로 옮겨오면 안 된다</b>.</para>
    ///
    ///   <para>주의: 한 번 그리고 <see cref="ReleaseImage"/> 로 놓는다 — 매 프레임 부르면 화소를
    ///   매번 복사한다. 반복해 그릴 그림은 호출측이 손잡이를 캐시할 것.</para>
    /// </remarks>
    procedure DrawBitmap(ABitmap: TBitmap; const ADest: TRect;
      ASmooth: Boolean = True); overload; virtual;
    /// <summary>VCL <c>TBitmap</c> 을 <b>알파 채널을 보존해</b> 그린다.</summary>
    /// <remarks>주의: GDI 로 그린 픽셀은 알파가 0 인 채 남는 일이 흔하다 — 그런 비트맵을 여기로
    ///   보내면 <b>전부 투명해져 아무것도 안 나온다</b>. 불확실하면
    ///   <see cref="DrawBitmap"/>(불투명 강제)을 쓸 것.</remarks>
    procedure DrawBitmapAlpha(ABitmap: TBitmap; const ADest: TRect;
      ASmooth: Boolean = True); virtual;

    /// <summary>정지점 여럿으로 <b>축을 직접 지정한</b> 선형 그라디언트로 사각형을 채운다.</summary>
    /// <param name="AStops">색 정지점(최소 2개). <c>Offset</c> 은 축 위 0.0~1.0.</param>
    /// <param name="AStart">축의 시작점.</param>
    /// <param name="AEnd">축의 끝점.</param>
    /// <remarks>
    ///   주의: <b>기반 구현은 <u>가운데 정지점을 버린다</u></b> — 계약에 두 색짜리 그라디언트만
    ///   있어서 처음과 끝만 쓴다. 정지점을 다 살려야 하는 백엔드는 <c>override</c> 한다
    ///   (D2D 는 네이티브). CSS 의 여러 색 그라디언트가 <b>두 색으로 보이면</b> 여기다.
    /// </remarks>
    procedure FillGradientRectPoints(const ARect: TRect;
      const AStops: TArray<TGradientStop>; const AStart, AEnd: TPoint); virtual;

    /// <summary>정지점 여럿의 방사형 그라디언트로 사각형을 채운다.</summary>
    /// <remarks>주의: 기반 구현은 <b>세로 두 색 선형</b>으로 근사한다 — 계약에 방사형이 없다.
    ///   모양이 중요한 백엔드는 <c>override</c> 한다.</remarks>
    procedure FillRadialGradientEx(const ARect: TRect;
      const AStops: TArray<TGradientStop>; const ACenter: TPoint;
      ARadiusX, ARadiusY: Single); virtual;

    /// <summary>등록한 그림을 <b>타일로 반복</b>해 사각형을 채운다.</summary>
    /// <param name="ATile">한 장이 차지할 자리. 이 크기로 <c>ARect</c> 를 덮을 때까지 반복한다.</param>
    /// <param name="AExtendX">가로로 넘칠 때 — 반복할지 가장자리를 늘일지.</param>
    /// <param name="AExtendY">세로로 넘칠 때.</param>
    /// <remarks>
    ///   주의: 기반 구현은 <b>클립 안에서 DrawImage 를 되풀이</b>한다 — 어느 백엔드에서나
    ///   정확하지만 타일 수만큼 그리기가 늘어난다. 브러시로 한 번에 칠할 수 있는
    ///   백엔드는 <c>override</c> 한다.
    ///   주의: <b>타일 크기가 0 이면 무한 루프</b>가 된다 — 여기서 막는다.
    /// </remarks>
    procedure FillRectImageTiled(const ARect: TRect; AImage: TCanvasImage;
      const ATile: TRect; AExtendX: TBitmapExtend = beWrap;
      AExtendY: TBitmapExtend = beWrap; AAlpha: Single = 1.0); virtual;

    /// <summary>현재 글꼴의 수직 메트릭(px).</summary>
    /// <remarks>주의: 기반 구현은 <see cref="MeasureText"/> 로 <b>어림한다</b> — 글꼴이 스스로
    ///   알려주는 값이 아니라 글자를 재어 나눈 값이다. 밑줄·취소선 위치가 미묘하게 다르다.
    ///   정확한 값이 있는 백엔드는 <c>override</c> 한다(D2D 는 DirectWrite 에서 받는다).</remarks>
    function  GetFontMetrics: TFontMetrics; virtual;
    /// <summary><c>DrawText</c> 가 첫 줄의 기준선을 <c>Ascent</c> 보다 얼마나 아래에 놓는가(px).</summary>
    /// <remarks>글꼴의 줄 사이 여백(LineGap)과, 줄에 섞인 대체 글꼴이 줄을 키우는 만큼이다. 둘 다 없으면 0.</remarks>
    /// <param name="AText">그릴 글자.</param>
    function  LeadingAbove(const AText: string): Single; virtual;

    /// <summary>마지막 <see cref="SetFont"/> 의 글꼴 가족. 세운 적 없으면 빈 문자열.</summary>
    function  FontFamily: string; virtual;
    /// <summary>마지막 <see cref="SetFont"/> 의 크기(pt). 세운 적 없으면 0.</summary>
    function  FontSize: Single; virtual;
    /// <summary>마지막 <see cref="SetFont"/> 의 굵게 여부. 세운 적 없으면 False.</summary>
    /// <remarks>주의: <see cref="FontFamily"/>·<see cref="FontSize"/> 와 함께 <b>글꼴 상태를 온전히
    ///   되돌리기 위해</b> 있다. 셋 중 하나라도 빠지면 저장·복원이 반쪽이 되어, 앞 요소의 굵기가
    ///   다음 요소로 새어 나간다.</remarks>
    function  FontBold: Boolean; virtual;
    /// <summary>마지막 <see cref="SetFont"/> 의 기울임 여부. 세운 적 없으면 False.</summary>
    function  FontItalic: Boolean; virtual;

    /// <summary>현재 경로를 대시·캡·조인을 지정해 그린다.</summary>
    /// <param name="AStroke"><see cref="SolidStroke"/>/<see cref="DashStroke"/> 로 만든 스타일.
    ///   <c>DashPattern</c> 은 <b>선 굵기의 배수</b>다(px 가 아니다).</param>
    /// <remarks>
    ///   주의: <b>기반 구현은 근사다</b> — 대시가 있으면 <see cref="StrokePathDashed"/> 로만 넘기므로
    ///   패턴 길이·캡·조인이 반영되지 않는다. 정확히 그려야 하는 백엔드는 <c>override</c> 한다
    ///   (D2D·PDF·SVG 는 모두 그렇게 했다). 근사로 두는 자리가 생기면 <b>그 백엔드에서만</b>
    ///   선 모양이 달라지므로, 새 백엔드를 붙일 때 반드시 확인할 것.
    /// </remarks>
    procedure StrokePathEx(const AColor: TColorArgb; AWidth: Single;
      const AStroke: TStrokeStyle); virtual;

    /// <summary>선(VCL 색·정수 좌표).</summary>
    /// <remarks>주의: <b>0.5px 픽셀 중심 오프셋을 준다</b> — 정수 좌표 그대로 그리면 1px 선이
    ///   두 행에 반씩 걸쳐 흐려진다. <see cref="DrawLineEx"/> 와 같은 좌표 규약이다.</remarks>
    procedure DrawLine(AX1, AY1, AX2, AY2: Integer; AColor: TColor; AAlpha: Single = 1.0;
      AWidth: Single = 1.0); overload; virtual;
    /// <summary>대시/캡/조인을 지정해 선을 그린다.</summary>
    procedure DrawLineEx(AX1, AY1, AX2, AY2: Integer; AColor: TColor;
      const AStroke: TStrokeStyle; AAlpha: Single = 1.0; AWidth: Single = 1.0); virtual;
    /// <summary>대시/캡/조인을 지정해 사각형 외곽선을 그린다.</summary>
    procedure DrawRectEx(const ARect: TRect; AColor: TColor;
      const AStroke: TStrokeStyle; AAlpha: Single = 1.0; AWidth: Single = 1.0); virtual;
    /// <summary>대시/캡/조인을 지정해 둥근 사각형 외곽선을 그린다.</summary>
    procedure DrawRoundRectOutlineEx(const ARect: TRect; ARadius: Integer; AColor: TColor;
      const AStroke: TStrokeStyle; AAlpha: Single = 1.0; AWidth: Single = 1.0); virtual;
    /// <summary>타원 외곽선.</summary>
    procedure DrawEllipse(const ARect: TRect; AColor: TColor; AAlpha: Single = 1.0;
      AWidth: Single = 1.0); overload; virtual;
    /// <summary>타원 외곽선 — 실수 좌표판.</summary>
    /// <remarks>좌표를 <b>주어진 그대로</b> 쓴다. 정수판은 획이 사각형 밖으로 나가 잘리지 않게
    /// 반지름을 획 폭의 절반만큼 줄이지만, 이 판은 줄이지 않는다.</remarks>
    /// <param name="ARect">획의 중심선이 지나는 타원의 외접 사각형.</param>
    /// <param name="AColor">선 색(알파 포함).</param>
    /// <param name="AWidth">선 굵기.</param>
    procedure DrawEllipse(const ARect: TRectF; const AColor: TColorArgb; AWidth: Single = 1.0); overload; virtual;
    /// <summary><see cref="Brush"/> 로만 채운다(두르지 않는다).</summary>
    /// <remarks>색 인자가 없는 판은 <b>상주 상태</b>를 읽는다. <c>Brush.Visible</c> 이 False 면 아무것도 하지 않는다.</remarks>
    /// <param name="ARect">대상 사각형.</param>
    procedure FillRect(const ARect: TRect); overload;
    /// <summary>사각형 채우기(VCL 색).</summary>
    procedure FillRect(const ARect: TRect; AColor: TColor; AAlpha: Single = 1.0);
      overload; virtual;
    /// <summary>원 채우기(VCL 색).</summary>
    procedure FillCircle(ACX, ACY, ARadius: Integer; AColor: TColor;
      AAlpha: Single = 1.0); overload; virtual;
    /// <summary>글자를 왼쪽 상단 기준으로 그린다(VCL 색).</summary>
    /// <remarks>주의: 기반은 <c>&amp;</c> 를 <b>가속키로 해석하지 않는다</b> — 글자 하나에만
    ///   밑줄을 긋는 수단이 계약에 없다. D2D 는 해석하도록 <c>override</c> 한다.</remarks>
    procedure DrawText(const AText: string; AX, AY: Integer; AColor: TColor;
      AAlpha: Single = 1.0); overload; virtual;

    /// <summary>사각형 안에 글자를 그린다. 세로는 <b>항상 가운데</b>, 가로는 <c>AAlignment</c>.</summary>
    /// <param name="APadding">좌우 <b>양쪽</b>에 들어가는 안쪽 여백. 글자가 들어갈 폭은
    ///   <c>ARect.Width - 2 * APadding</c> 이다.</param>
    /// <param name="ATrimming">True 면 한 줄로 두고 넘치면 <c>…</c> 로 줄인다.
    ///   False 면 낱말 단위로 줄바꿈한다.</param>
    /// <param name="AUnderline">글자 전체에 밑줄.</param>
    /// <param name="AStrikeOut">글자 전체에 취소선.</param>
    /// <remarks>
    ///   <para>주의: <c>&amp;</c> 는 <b>지우기만</b> 한다 — 기반에는 글자 하나에만 밑줄을 긋는
    ///   수단이 없다. 액셀러레이터 밑줄이 필요한 백엔드는 <c>override</c> 한다(D2D 가 그렇다).</para>
    ///
    ///   <para>주의: 기반의 밑줄·취소선 위치는 <b>근사</b>다 — 글꼴 메트릭(underlinePosition 등)이
    ///   계약에 없어 글자 높이의 비율로 놓는다.</para>
    /// </remarks>
    procedure DrawTextRect(const ARect: TRect; const AText: string; AAlignment: TAlignment;
      AColor: TColor; AAlpha: Single = 1.0; APadding: Integer = 4; ATrimming: Boolean = True;
      AUnderline: Boolean = False; AStrikeOut: Boolean = False); virtual;

    /// <summary>글자를 그리고, 그 모양을 따라 번지는 빛(네온)을 뒤에 깐다. 흐림은 글꼴 높이에 맞춘다.</summary>
    /// <param name="AColor">글자색.</param>
    /// <param name="AGlowColor">빛의 색. <c>clNone</c> 이면 글자만 그린다.</param>
    procedure DrawGlowText(const ARect: TRect; const AText: string; AAlignment: TAlignment;
      AColor, AGlowColor: TColor); overload;
    /// <summary>글자를 그리고, 그 모양을 따라 번지는 빛(네온)을 뒤에 깐다.</summary>
    /// <param name="ARect">글자가 놓일 자리. 글자는 <see cref="DrawTextRect"/> 와 똑같은 자리에 나오고,
    ///   빛은 이 밖으로도 번진다(가두려면 <c>PushClip</c>).</param>
    /// <param name="AColor">글자색.</param>
    /// <param name="AGlowColor">빛의 색. <c>clNone</c> 이면 글자만 그린다.</param>
    /// <param name="ABlur">가우시안 표준편차(캔버스 단위, <c>DrawShadow</c> 와 같다). 빛은 이것의 세 배까지 번진다.
    ///   0 이하이거나 수가 아니면 글자만 그리고, <c>GLOW_BLUR_MAX</c> 를 넘으면 그 값으로 본다.</param>
    /// <param name="AIntensity">빛의 세기. 1 은 흐린 그대로, 2 는 두 겹이다. 0 이하이거나 수가 아니면 글자만
    ///   그리고, <c>GLOW_INTENSITY_MAX</c> 를 넘으면 그 값으로 본다.</param>
    /// <param name="AAlpha">글자와 빛 모두의 불투명도.</param>
    /// <remarks>
    ///   D2D 캔버스(화면·비트맵·인쇄)는 흐린 모양을 기억한다: 같은 글자·글꼴·크기면 색·세기·자리를 바꿔도
    ///   다시 흐리지 않는다. SVG 는 <c>filter</c> 로 적는다. 그 밖의 면은 글자만 그린다.
    /// </remarks>
    procedure DrawGlowText(const ARect: TRect; const AText: string; AAlignment: TAlignment;
      AColor, AGlowColor: TColor; ABlur: Single; AIntensity: Single = 1.0; AAlpha: Single = 1.0;
      APadding: Integer = 4; ATrimming: Boolean = True; AUnderline: Boolean = False;
      AStrikeOut: Boolean = False); overload;

    /// <summary>글자 폭(정수, 올림).</summary>
    /// <remarks>주의: <see cref="MeasureText"/> 로 재고 올린다 — 내림하면 마지막 글자가 잘린다.</remarks>
    function  TextWidth(const AText: string): Integer; virtual;
    /// <summary>글자 높이(정수, 올림).</summary>
    function  TextHeight(const AText: string): Integer; virtual;

    /// <summary>주어진 폭 안에서 낱말 단위로 접었을 때의 전체 높이(px).</summary>
    /// <param name="AText">잴 문자열.</param>
    /// <param name="AMaxWidth">접을 폭(px).</param>
    /// <returns>접힌 줄 수 × 줄 높이.</returns>
    /// <remarks>주의: 기반 구현은 <see cref="DrawTextRect"/> 와 <b>같은 방식</b>으로 접는다 —
    ///   둘이 갈라지면 잰 높이와 실제로 그려진 높이가 달라져 상자 밖으로 글자가 삐져나온다.
    ///   DirectWrite 처럼 레이아웃 엔진이 있는 백엔드는 <c>override</c> 한다.</remarks>
    function  TextHeightForWidth(const AText: string; AMaxWidth: Integer): Integer; virtual;

    /// <summary>
    ///   글자마다의 <b>누적</b> 폭을 잰다. 결과 <c>[i]</c> 는 문자열 처음부터 <c>i+1</c> 번째
    ///   글자까지의 폭(px)이며, 마지막 원소는 <see cref="MeasureText"/> 의 폭과 같다.
    /// </summary>
    /// <param name="AText">잴 문자열. 비었으면 빈 배열.</param>
    /// <returns>길이가 <c>Length(AText)</c> 인 누적 폭 배열.</returns>
    /// <remarks>
    ///   주의: <b>한 글자씩 재어 더하면 틀린다.</b> 커닝과 자간 때문에 부분 합이 전체와 같지
    ///   않다(GDI 시절 <c>GetTextExtentExPoint</c> 주석이 «일부 장치에서 문자가 압축된다»고
    ///   적어 둔 것이 이 이야기다). 줄바꿈 위치·캐럿 좌표·양쪽정렬이 전부 이 배열에 걸려
    ///   있으므로 백엔드가 <b>한 번에</b> 재야 한다.
    ///
    ///   <para>기반 구현은 앞에서부터 잘라 가며 <c>MeasureText</c> 를 부른다 — 어느
    ///   백엔드에서도 맞지만 글자 수의 제곱에 비례한다. 글자 단위 메트릭을 가진 백엔드는
    ///   <c>override</c> 한다(D2D 는 DirectWrite 의 클러스터 메트릭을 한 번에 받는다).</para>
    /// </remarks>
    function  MeasureCharWidths(const AText: string): TArray<Single>; virtual;

    /// <summary>주어진 폭에 들어가는 글자 수를 센다.</summary>
    /// <param name="AText">잴 문자열.</param>
    /// <param name="AMaxWidth">허용 폭(px).</param>
    /// <returns>들어가는 글자 수. 한 글자도 못 넣으면 0, 전부 들어가면 <c>Length(AText)</c>.</returns>
    /// <remarks><see cref="MeasureCharWidths"/> 위에서 판정하므로 백엔드가 따로 구현할 필요가 없다.</remarks>
    function  MeasureFitCount(const AText: string; const AMaxWidth: Single): Integer; virtual;
  end;

/// <summary>기본 실선 스트로크(flat cap, miter join).</summary>
function SolidStroke: TStrokeStyle;
/// <summary>대시 스트로크. ADashes 는 선/공백 길이를 선 굵기 배수로 번갈아 지정한다(예: [4, 4]).</summary>
function DashStroke(const ADashes: array of Single): TStrokeStyle;

/// <summary>VCL <c>TColor</c> + 별도 알파를 ARGB 패킹으로 변환한다.
///   <para>두 색 모델의 <b>유일한 경계</b>이므로 여기만 정확하면 된다:</para>
///   <list type="bullet">
///     <item><c>TColor</c> 는 <c>$00BBGGRR</c>, ARGB 는 <c>$AARRGGBB</c> — R/B 를 스왑한다.</item>
///     <item><c>clBtnFace</c> 같은 시스템 색은 상위 바이트가 인덱스이므로
///       <c>ColorToRGB</c> 로 먼저 실제 RGB 로 해석해야 한다.</item>
///   </list></summary>
/// <param name="AColor">VCL 색(시스템 색 포함).</param>
/// <param name="AAlpha">불투명도 0.0~1.0. 범위를 벗어나면 클램프한다.</param>
/// <returns>ARGB 패킹 색.</returns>
function ToArgb(AColor: TColor; AAlpha: Single = 1.0): TColorArgb;

/// <summary>이미 <c>$AARRGGBB</c> 로 패킹된 원시 값을 그대로 감싼다.
///   <b>VCL <c>TColor</c> 를 넘기면 안 된다</b> — 바이트 순서가 달라 색이 뒤집힌다.
///   <c>TColor</c> 에서 만들 때는 반드시 <see cref="ToArgb"/> 를 쓸 것.</summary>
/// <param name="AValue">ARGB 순으로 이미 패킹된 32비트 값.</param>
/// <returns>같은 값을 담은 <c>TColorArgb</c>.</returns>
function Argb(AValue: Cardinal): TColorArgb;

/// <summary>ARGB 패킹 색에서 VCL <c>TColor</c> 와 알파를 되돌린다.
///   손실 방향이므로 <b>캔버스 경계에서는 쓰지 말고</b>, 기존 VCL API 와
///   맞물리는 지점에서만 사용할 것.</summary>
/// <param name="AArgb">ARGB 패킹 색.</param>
/// <param name="AAlpha">추출된 불투명도 0.0~1.0.</param>
/// <returns>알파를 제거한 VCL 색.</returns>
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
