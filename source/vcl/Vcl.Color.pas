/// <summary>
///   색의 단일 출처. <c>Vcl.Graphics</c> 없이 <c>TColor</c> 를 다루는 데 필요한 것을 모은다 —
///   <c>clXxx</c> 상수, <c>ColorToRGB</c>, 웹 표기 변환, 혼합, <c>TColor</c> 헬퍼.
/// </summary>
/// <remarks>
///   주의: <b>색 관련 신규 유틸은 여기에 추가한다.</b> 다른 유닛에 <c>TColor</c> 의 record helper 를
///   또 선언하면, 둘을 함께 <c>uses</c> 하는 코드가 깨진다(helper 는 한 타입에 스코프상 하나).
///   <para>폰트·펜·브러시 타입은 <c>Vcl.UITypes</c>, D2D 캔버스의 색 타입은 <c>Vcl.Canvas</c> 의
///   <c>TColorArgb</c> 다.</para>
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
// Vcl.Graphics 의 clXxx 를 대신한다. 값은 전부 System.UITypes 의 TColorRec 에서 오므로
// 여기에 하드코딩한 색은 하나도 없다 — RTL 이 값을 바꾸면 여기도 따라 바뀐다.
const
  // 시스템 색 — 실제 RGB 는 ColorToRGB 로 풀어야 한다(GetSysColor).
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

  // 기본 색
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

  // 웹 색(CSS 이름)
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
  /// <summary>RTL 의 <c>TColor</c> 를 여기서 다시 엽니다.</summary>
  /// <remarks>
  ///   Delphi 의 uses 는 전이되지 않아, 이것이 없으면 소비자가 <c>Vcl.Color</c> 와
  ///   <c>System.UITypes</c> 를 둘 다 적어야 한다. 별칭이라 RTL 타입과 완전히 같다.
  /// </remarks>
  TColor = System.UITypes.TColor;

  /// <summary>
  ///   <c>TColor</c> 확장 헬퍼. TColor 관련 모든 신규 유틸은 여기에 추가합니다.
  /// </summary>
  TColorHelper = record helper for TColor
  public
    /// <summary>
    ///   밝기 조정(R/G/B 채널에 ADelta 가감, 클램프 [0,255]).
    ///     ADelta &gt; 0 밝게, &lt; 0 어둡게.
    /// </summary>
    function AdjustBrightness(ADelta: Integer): TColor;

    /// <summary>이 색에서 <paramref name="ATo"/> 쪽으로 <paramref name="AT"/> 만큼 옮긴 색.</summary>
    /// <param name="ATo">섞을 상대 색.</param>
    /// <param name="AT">0 이면 자기 자신, 1 이면 상대 색. 범위를 벗어나면 끝값으로 잘린다.</param>
    /// <returns>선형 보간한 색.</returns>
    function Blend(ATo: TColor; AT: Single): TColor;

    /// <summary>
    ///   배경 위에 얹는 작은 면(키 캡·코드 배경)의 바탕색. 밝은 배경이면 어둡게,
    ///   어두운 배경이면 밝게 ADelta 만큼 옮깁니다.
    /// </summary>
    /// <param name="ADelta">옮길 밝기 폭. 기본 22.</param>
    /// <returns>배경과 살짝 구분되는 색.</returns>
    /// <remarks>
    ///   주의: <b>어느 쪽으로 옮길지는 배경이 정한다.</b> 고정 색을 쓰면 라이트에서만 보이거나
    ///   다크에서만 보인다 — 테마를 바꾸면 그 면이 배경에 묻혀 <b>사라진 것처럼</b> 된다.
    /// </remarks>
    function SubtleContrast(ADelta: Integer = 22): TColor;

    /// <summary>웹 표기 <c>#rrggbb</c> 로 변환합니다. 시스템 색은 실제 RGB 로 풀어서 냅니다.</summary>
    /// <returns><c>#</c> 로 시작하는 7글자 16진 문자열.</returns>
    function ToWebHex: string;
  end;

  /// <summary>
  ///   Grey 팔레트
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
/// <summary>시스템 색을 실제 RGB 로 풉니다. 양수 색은 그대로 돌려줍니다.</summary>
/// <param name="AColor">VCL 색. 음수면 시스템 색입니다.</param>
/// <returns>$00BBGGRR 형태의 실제 RGB 값.</returns>
/// <remarks>
///   주의: <b>색을 바이트로 뜯기 전에 반드시 이것을 거친다.</b> <c>clWindow</c> 같은 시스템 색은
///   음수이고 하위 바이트가 <c>GetSysColor</c> 인덱스라, 그대로 R/G/B 로 쪼개면 조용히
///   엉뚱한 색이 나온다 — 컴파일도 통과하고 화면에서만 드러난다.
/// </remarks>
function ColorToRGB(AColor: TColor): Longint;

/// <summary><c>TColor</c> 를 이름(<c>'clRed'</c>) 또는 16진 문자열로 바꿉니다.</summary>
/// <param name="AColor">변환할 색.</param>
/// <returns>이름이 있으면 이름, 없으면 16진 문자열.</returns>
/// <remarks>구현은 RTL(<c>System.UIConsts</c>)입니다. 색을 한 곳에서 다루려고 여기서 다시 엽니다.</remarks>
function ColorToString(AColor: TColor): string;

/// <summary>두 색을 선형 보간합니다.</summary>
/// <param name="AFrom">시작 색.</param>
/// <param name="ATo">끝 색.</param>
/// <param name="AT">0 이면 <paramref name="AFrom"/>, 1 이면 <paramref name="ATo"/>.</param>
/// <returns>섞인 색.</returns>
function BlendColor(AFrom, ATo: TColor; AT: Single): TColor;

/// <summary>색 이름 또는 16진 문자열을 <c>TColor</c> 로 바꿉니다.</summary>
/// <param name="AName"><c>'clRed'</c> 같은 이름이나 16진 문자열.</param>
/// <returns>변환한 색. 해석하지 못하면 <c>clBlack</c>.</returns>
function StringToColor(const AName: string): TColor;

/// <summary><c>TColor</c> 를 웹 표기 <c>#rrggbb</c> 로 바꿉니다.</summary>
/// <param name="AColor">변환할 색. 시스템 색도 받습니다.</param>
/// <returns><c>#</c> 로 시작하는 7글자 문자열.</returns>
function TColorToWebHex(AColor: TColor): string;

/// <summary>색 이름 해석을 시도합니다. 실패해도 예외를 내지 않습니다.</summary>
/// <param name="AName">해석할 문자열.</param>
/// <param name="AColor">성공했을 때만 채워집니다.</param>
/// <returns>해석에 성공하면 True.</returns>
function TryStringToColor(const AName: string; var AColor: TColor): Boolean;

/// <summary>웹 표기 <c>#rrggbb</c> 를 <c>TColor</c> 로 바꿉니다.</summary>
/// <param name="AHex"><c>#</c> 는 있어도 없어도 됩니다. 6자리가 아니면 실패로 봅니다.</param>
/// <returns>변환한 색. 형식이 틀리면 눈에 띄도록 <c>clFuchsia</c> 를 돌려줍니다.</returns>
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
