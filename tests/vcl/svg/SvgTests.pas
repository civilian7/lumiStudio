unit SvgTests;

{ The drawings are 100 x 100 unless a test says so. Each writes bench.txt's lines beside the program where it measures. }

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.IOUtils,
  System.Diagnostics,
  System.Math,
  System.Types,
  System.Svg,
  Winapi.Windows,
  Winapi.ActiveX,
  Vcl.Color,
  Vcl.Direct2D,
  Vcl.Svg,
  fpcunit,
  testregistry,
  TestChk;
{$ENDREGION}

type
  TSvgTests = class(TTestCase)
  private
    FDots: TArray<Cardinal>;
    FWidth: Integer;
    procedure Draw(const AContent: string; const AAttributes: string = 'viewBox="0 0 100 100"'; AWidth: Integer = 100;
      AHeight: Integer = 100);
    procedure DrawText(const ASvg: string; AWidth, AHeight: Integer);
    { AColor: 'ff0000', or '' for nothing there }
    procedure Dot(AX, AY: Integer; const AColor: string; const AWhat: string = '');
    procedure NotDrawn(const AExpected, AContent: string);
    function Covered(ALeft, ATop, ARight, ABottom: Integer): Integer;
  protected
    procedure SetUp; override;
  published
    procedure Style_Class;
    procedure Style_TagIdAndList;
    procedure Style_DescendantAndChild;
    procedure Style_SpecificityAndOrder;
    procedure Style_AttributeRuleStyleImportant;
    procedure Style_CDataCommentsAndSeveral;
    procedure Style_UnknownIsSkipped;
    procedure Style_InvalidValueIsSkipped;
    procedure Style_OtherTypeIsNotRead;
    procedure Style_Geometry;
    procedure Style_Variables;
    procedure Style_InSymbolUsesItsOwnPlace;
    procedure Color_Forms;
    procedure Color_CurrentColor;
    procedure Color_AlphaGoesToThoseInside;
    procedure Units;
    procedure Link_Forms;
    procedure Link_Gradient;
    procedure Image_InTheDocument;
    procedure Image_OutsideIsNotLoaded;
    procedure Symbol_ViewBox;
    procedure Symbol_AspectRatio;
    procedure Symbol_CutsOffUnlessVisible;
    procedure Symbol_InheritsFromUse;
    procedure Use_CyclesEnd;
    procedure Use_ExplosionEnds;
    procedure Use_InClipPath;
    procedure Switch_FirstThatCanBeDrawn;
    procedure Text_IsDrawn;
    procedure Text_Anchor;
    procedure Text_SpansAndPlaces;
    procedure Text_FontOfTheStyle;
    procedure Text_FillAndLetterSpacing;
    procedure Text_Baseline;
    procedure Text_WhiteSpace;
    procedure Text_HangulOfAnotherFont;
    procedure Text_InClipPath;
    procedure Pattern_Tiles;
    procedure Pattern_ShareOfTheShape;
    procedure Pattern_TooMany;
    procedure Marker_Ends;
    procedure Mask_HardEdges;
    procedure Mask_OthersAreTold;
    procedure Doctype_EntitiesInside;
    procedure Icons_KeepTheirHoles;
    procedure Doctype_ExplosionEnds;
    procedure Doctype_FilesAreNotRead;
    procedure Transform_Css;
    procedure Plain_StaysAsItIs;
    procedure Plain_NotForWhatNeedsWork;
    procedure NotDrawn_Names;
    procedure Broken_IsRefused;
    procedure NaturalSize_Units;
    procedure Png_HalfTransparent;
    procedure Speed;
  end;

implementation

const
  Namespaces = 'xmlns="http://www.w3.org/2000/svg" xmlns:xlink="http://www.w3.org/1999/xlink"';
  { 2 x 1: red, blue }
  TwoDots = 'data:image/png;base64,iVBORw0KGgoAAAANSUhEUgAAAAIAAAABCAIAAAB7QOjdAAAAD0lEQVR4nGP4z8DAwPAfAAcAAf9+CLHQAAAAAElFTkSuQmCC';

{$REGION 'TSvgTests: helpers'}
procedure TSvgTests.SetUp;
begin
  CoInitializeEx(nil, COINIT_APARTMENTTHREADED);
end;

procedure TSvgTests.DrawText(const ASvg: string; AWidth, AHeight: Integer);
begin
  FWidth := AWidth;
  FDots := nil;
  Chk.IsTrue(RenderSvgToBuffer(UTF8Encode(ASvg), AWidth, AHeight, FDots), 'read');
end;

procedure TSvgTests.Draw(const AContent, AAttributes: string; AWidth, AHeight: Integer);
begin
  DrawText('<svg ' + Namespaces + ' ' + AAttributes + '>' + AContent + '</svg>', AWidth, AHeight);
end;

procedure TSvgTests.Dot(AX, AY: Integer; const AColor, AWhat: string);
begin
  var Found := FDots[AY * FWidth + AX];
  var Text := if Found shr 24 = 0 then '' else IntToHex(Found and $FFFFFF, 6).ToLower;
  if (Text <> '') and (AColor <> '') then
  begin
    var Wanted := StrToInt('$' + AColor);
    var Off := 0;
    for var I := 0 to 2 do
      Off := Off + Abs(Integer((Found shr (I * 8)) and 255) - ((Wanted shr (I * 8)) and 255));
    if Off <= 4 then
      Exit;
  end;
  Chk.AreEqual(AColor, Text, Format('%s (%d, %d)', [AWhat, AX, AY]));
end;

procedure TSvgTests.NotDrawn(const AExpected, AContent: string);
begin
  Chk.AreEqual(AExpected, string.Join(', ', SvgNotDrawn('<svg ' + Namespaces + '>' + AContent + '</svg>')), AContent);
end;

{ the dots of a part that are not empty }
function TSvgTests.Covered(ALeft, ATop, ARight, ABottom: Integer): Integer;
begin
  Result := 0;
  for var I := ATop to ABottom - 1 do
    for var J := ALeft to ARight - 1 do
      if FDots[I * FWidth + J] shr 24 > 127 then
        Inc(Result);
end;
{$ENDREGION}

{$REGION 'TSvgTests: style'}
procedure TSvgTests.Style_Class;
begin
  Draw('<style>.a{fill:red}</style><rect class="a" width="50" height="50"/><rect class="b a" x="50" width="50" height="50"/>');
  Dot(20, 20, 'ff0000');
  Dot(70, 20, 'ff0000');
  Dot(20, 70, '');
end;

procedure TSvgTests.Style_TagIdAndList;
begin
  Draw('<style>rect{fill:#010203}#i{fill:lime}circle.c,rect.d{fill:blue}.x.y{fill:red}*{stroke:none}</style>' +
    '<rect width="20" height="20"/><rect id="i" x="20" width="20" height="20"/><rect class="d" x="40" width="20" height="20"/>' +
    '<circle class="c" cx="70" cy="10" r="10"/><rect class="y x" x="80" width="20" height="20"/>' +
    '<rect class="x" y="20" width="20" height="20"/>');
  Dot(10, 10, '010203');
  Dot(30, 10, '00ff00');
  Dot(50, 10, '0000ff');
  Dot(70, 10, '0000ff');
  Dot(90, 10, 'ff0000');
  Dot(10, 30, '010203');
end;

procedure TSvgTests.Style_DescendantAndChild;
begin
  Draw('<style>.o rect{fill:red}.p > rect{fill:blue}.o>g>.q{fill:lime}</style>' +
    '<g class="o"><g><rect width="20" height="20"/><rect class="q" x="20" width="20" height="20"/></g></g>' +
    '<g class="p"><rect x="40" width="20" height="20"/><g><rect x="60" width="20" height="20"/></g></g>');
  Dot(10, 10, 'ff0000');
  Dot(30, 10, '00ff00');
  Dot(50, 10, '0000ff');
  Dot(70, 10, '000000', 'not a child');
end;

procedure TSvgTests.Style_SpecificityAndOrder;
begin
  Draw('<style>#i{fill:lime}rect.a{fill:blue}.a{fill:red}.b{fill:red}.b{fill:yellow}</style>' +
    '<rect id="i" class="a" width="20" height="20"/><rect class="a" x="20" width="20" height="20"/>' +
    '<rect class="b" x="40" width="20" height="20"/>');
  Dot(10, 10, '00ff00', 'an id is stronger than a class');
  Dot(30, 10, '0000ff', 'a tag and a class than a class');
  Dot(50, 10, 'ffff00', 'the later one');
end;

procedure TSvgTests.Style_AttributeRuleStyleImportant;
begin
  Draw('<style>*{fill:red}.w{fill:lime!important}</style>' +
    '<rect fill="blue" width="20" height="20"/><rect style="fill:blue" x="20" width="20" height="20"/>' +
    '<rect class="w" style="fill:blue" x="40" width="20" height="20"/>' +
    '<rect class="w" style="fill:blue ! important" x="60" width="20" height="20"/>');
  Dot(10, 10, 'ff0000', 'any rule is stronger than an attribute');
  Dot(30, 10, '0000ff', 'style="" than a rule');
  Dot(50, 10, '00ff00', '!important than style=""');
  Dot(70, 10, '0000ff', '!important in style=""');
end;

procedure TSvgTests.Style_CDataCommentsAndSeveral;
begin
  Draw('<style type="text/css"><![CDATA[ /* .a{fill:lime} */ .a{ fill : red ; } ]]></style>' +
    '<rect class="a" width="20" height="20"/><rect class="b" x="20" width="20" height="20"/>' +
    '<defs><style type="text/css">.b{fill:/* ; } */blue}</style></defs>');
  Dot(10, 10, 'ff0000');
  Dot(30, 10, '0000ff');
end;

procedure TSvgTests.Style_UnknownIsSkipped;
begin
  Draw('<style>@charset "x"; @import url(http://localhost/x.css); @media print { .a{fill:lime} .b{fill:lime} }' +
    '@font-face{font-family:x;src:url(data:font/woff;base64,AA;BB)} .a{fill:red;unknown:1;-x-y:z} .a:hover{fill:lime}' +
    'rect + rect{fill:lime} .b{fill:blue</style><rect class="a" width="20" height="20"/><rect class="b" x="20" width="20" height="20"/>');
  Dot(10, 10, 'ff0000');
  Dot(30, 10, '0000ff', 'the last block is not closed');
end;

procedure TSvgTests.Style_InvalidValueIsSkipped;
begin
  Draw('<style>.a{fill:red;fill:nocolor;opacity:x}</style><rect class="a" width="20" height="20"/>');
  Dot(10, 10, 'ff0000');
end;

procedure TSvgTests.Style_OtherTypeIsNotRead;
begin
  Draw('<style type="text/x">rect{fill:red}</style><style media="print">rect{fill:red}</style><rect width="20" height="20"/>');
  Dot(10, 10, '000000');
end;

procedure TSvgTests.Style_Geometry;
begin
  Draw('<style>rect{x:20px;width:30px;height:10mm}circle{r:10px;fill:red}</style><rect y="0"/><circle cx="80" cy="50"/>');
  Dot(10, 10, '');
  Dot(30, 30, '000000');
  Dot(30, 45, '');
  Dot(80, 42, 'ff0000');
end;

procedure TSvgTests.Style_Variables;
begin
  Draw('<style>:root{--main:red;--again:var(--main);--loop:var(--loop)}.a{fill:var(--again)}.b{fill:var(--none, blue)}' +
    '.c{fill:var(--loop)}</style><rect class="a" width="20" height="20"/><rect class="b" x="20" width="20" height="20"/>' +
    '<g style="--main:lime"><rect fill="var(--main)" x="40" width="20" height="20"/></g>' +
    '<rect class="c" x="60" width="20" height="20"/>');
  Dot(10, 10, 'ff0000');
  Dot(30, 10, '0000ff');
  Dot(50, 10, '00ff00');
  Dot(70, 10, '000000');
end;

procedure TSvgTests.Style_InSymbolUsesItsOwnPlace;
begin
  Draw('<style>#s rect{fill:red}.u rect{fill:blue}</style><symbol id="s"><rect width="20" height="20"/></symbol>' +
    '<use class="u" href="#s"/>');
  Dot(10, 10, 'ff0000');
end;
{$ENDREGION}

{$REGION 'TSvgTests: colours and units'}
procedure TSvgTests.Color_Forms;
begin
  Draw('<rect fill="hsl(120, 100%, 50%)" width="20" height="20"/><rect fill="rebeccapurple" x="20" width="20" height="20"/>' +
    '<rect fill="rgb(10 20 30)" x="40" width="20" height="20"/><rect fill="#f00f" x="60" width="20" height="20"/>' +
    '<rect fill="transparent" x="80" width="20" height="20"/><rect fill="rgba(255,0,0,0.5)" y="20" width="20" height="20"/>' +
    '<rect fill="#0000ff80" x="20" y="20" width="20" height="20"/>' +
    '<rect fill="url(''#none'') lime" x="40" y="20" width="20" height="20"/>');
  Dot(10, 10, '00ff00');
  Dot(30, 10, '663399');
  Dot(50, 10, '0a141e');
  Dot(70, 10, 'ff0000');
  Dot(90, 10, '');
  { the colours are multiplied by their alpha }
  Dot(10, 30, '800000');
  Dot(30, 30, '000080');
  Dot(50, 30, '00ff00');
end;

procedure TSvgTests.Color_CurrentColor;
begin
  Draw('<style>.i path{fill:currentColor}.j{fill:currentcolor}</style><g class="i" color="red"><path d="M0 0h20v20h-20z"/></g>' +
    '<g class="j"><rect style="color:blue" x="20" width="20" height="20"/></g>');
  Dot(10, 10, 'ff0000');
  Dot(30, 10, '0000ff', 'the colour of the one that is drawn');
end;

procedure TSvgTests.Color_AlphaGoesToThoseInside;
begin
  Draw('<g fill="rgba(255,0,0,.5)"><rect fill-opacity=".5" width="20" height="20"/><rect fill="blue" x="20" width="20" height="20"/></g>');
  Dot(10, 10, '400000');
  Dot(30, 10, '0000ff');
end;

procedure TSvgTests.Units;
begin
  Draw('<style>.e{font-size:10px}</style><rect class="e" x="1em" y="2em" width="50%" height="7.5pt"/>');
  Dot(9, 25, '');
  Dot(11, 25, '000000');
  Dot(59, 29, '000000');
  Dot(61, 25, '');
  Dot(30, 31, '');
end;
{$ENDREGION}

{$REGION 'TSvgTests: href, image, symbol, use'}
procedure TSvgTests.Link_Forms;
const
  Shape = '<defs><rect id="r" width="50" height="50" fill="red"/></defs>';
begin
  DrawText('<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 100 100">' + Shape + '<use href="#r"/></svg>', 100, 100);
  Dot(20, 20, 'ff0000', 'href');
  DrawText('<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 100 100">' + Shape + '<use xlink:href="#r"/></svg>', 100, 100);
  Dot(20, 20, 'ff0000', 'xlink not declared');
  DrawText('<svg xmlns="http://www.w3.org/2000/svg" xmlns:l="http://www.w3.org/1999/xlink" viewBox="0 0 100 100">' + Shape +
    '<use l:href="#r"/></svg>', 100, 100);
  Dot(20, 20, 'ff0000', 'another prefix');
  DrawText('<s:svg xmlns:s="http://www.w3.org/2000/svg" viewBox="0 0 100 100"><s:style>.a{fill:red}</s:style>' +
    '<s:rect class="a" width="50" height="50"/></s:svg>', 100, 100);
  Dot(20, 20, 'ff0000', 'the elements with a prefix');
end;

procedure TSvgTests.Link_Gradient;
begin
  Draw('<linearGradient id="a"><stop offset="0.5" stop-color="red"/><stop offset="0.5" stop-color="blue"/></linearGradient>' +
    '<linearGradient id="b" href="#a" x2="0" y2="1"/><rect width="100" height="100" fill="url(#b)"/>');
  Dot(90, 10, 'ff0000');
  Dot(10, 90, '0000ff');
end;

procedure TSvgTests.Image_InTheDocument;
begin
  Draw('<image href="' + TwoDots + '" width="100" height="100" preserveAspectRatio="none"/>');
  Dot(10, 50, 'ff0000');
  Dot(90, 50, '0000ff');
  { without a height: the picture's own shape, 2 x 1 }
  Draw('<image href="' + TwoDots + '" width="40"/>');
  Dot(5, 10, 'ff0000');
  Dot(5, 25, '');
end;

procedure TSvgTests.Image_OutsideIsNotLoaded;
begin
  var FileName := TPath.GetFullPath(TPath.Combine(ExtractFilePath(ParamStr(0)), 'outside.png'));
  var Bytes: TBytes;
  Chk.IsTrue(LoadImageSource(TwoDots, Bytes), 'the picture');
  TFile.WriteAllBytes(FileName, Bytes);
  for var Name in [FileName, 'file:///' + FileName.Replace('\', '/'), 'outside.png', 'http://localhost:1/a.png'] do
  begin
    Draw('<image xlink:href="' + Name + '" width="100" height="100"/><use href="' + Name + '#a"/>');
    Chk.AreEqual(0, Covered(0, 0, 100, 100), Name);
    NotDrawn('image', '<image xlink:href="' + Name + '" width="100" height="100"/>');
  end;
end;

procedure TSvgTests.Symbol_ViewBox;
begin
  Draw('<symbol id="s" viewBox="10 10 10 10"><rect x="10" y="10" width="5" height="5" fill="red"/></symbol>' +
    '<use xlink:href="#s" x="20" y="40" width="40" height="40"/>');
  Dot(22, 42, 'ff0000');
  Dot(38, 58, 'ff0000');
  Dot(42, 42, '');
  Dot(18, 42, '');
  Dot(22, 38, '');
end;

procedure TSvgTests.Symbol_AspectRatio;
const
  Shape = '<rect width="10" height="10" fill="red"/></symbol><use href="#s" width="100" height="50"/>';
begin
  Draw('<symbol id="s" viewBox="0 0 10 10">' + Shape);
  Dot(20, 25, '');
  Dot(50, 25, 'ff0000');
  Draw('<symbol id="s" viewBox="0 0 10 10" preserveAspectRatio="xMinYMin meet">' + Shape);
  Dot(20, 25, 'ff0000');
  Dot(60, 25, '');
  Draw('<symbol id="s" viewBox="0 0 10 10" preserveAspectRatio="none">' + Shape);
  Dot(5, 25, 'ff0000');
  Dot(95, 25, 'ff0000');
end;

procedure TSvgTests.Symbol_CutsOffUnlessVisible;
const
  Shape = '><rect width="20" height="20"/></symbol><use href="#s" width="50" height="50"/>';
begin
  Draw('<symbol id="s" viewBox="0 0 10 10"' + Shape);
  Dot(45, 45, '000000');
  Dot(60, 20, '');
  Draw('<symbol id="s" viewBox="0 0 10 10" style="overflow:visible"' + Shape);
  Dot(60, 20, '000000');
end;

procedure TSvgTests.Symbol_InheritsFromUse;
begin
  Draw('<symbol id="s"><rect width="20" height="20"/><rect y="20" width="20" height="20" fill="blue"/></symbol>' +
    '<use href="#s" fill="red" transform="translate(50)"/>');
  Dot(60, 10, 'ff0000');
  Dot(60, 30, '0000ff');
  Dot(10, 10, '', 'the symbol itself');
end;

procedure TSvgTests.Use_CyclesEnd;
begin
  Draw('<g id="a"><rect width="20" height="20" fill="red"/><use href="#a" x="30"/></g>' +
    '<symbol id="s"><use href="#t"/></symbol><symbol id="t"><use href="#s"/></symbol><use href="#s"/>');
  Dot(10, 10, 'ff0000');
  Dot(40, 10, '');
end;

procedure TSvgTests.Use_ExplosionEnds;
begin
  var Content := '<g id="g0"><rect width="50" height="50" fill="red"/></g>';
  for var I := 1 to 12 do
  begin
    Content := Content + Format('<g id="g%d">', [I]);
    for var J := 1 to 10 do
      Content := Content + Format('<use xlink:href="#g%d"/>', [I - 1]);
    Content := Content + '</g>';
  end;
  var Watch := TStopwatch.StartNew;
  Draw('<defs>' + Content + '</defs><use xlink:href="#g12"/>');
  Dot(10, 10, 'ff0000');
  Chk.IsTrue(Watch.ElapsedMilliseconds < 10000, 'took ' + Watch.ElapsedMilliseconds.ToString);
  NotDrawn('use', '<defs>' + Content + '</defs><use xlink:href="#g12"/>');
end;

procedure TSvgTests.Use_InClipPath;
begin
  Draw('<defs><rect id="r" width="20" height="20"/><symbol id="s"><clipPath id="c"><use href="#r" x="10" transform="translate(0 10)"/>' +
    '</clipPath></symbol></defs><rect width="100" height="100" fill="red" clip-path="url(#c)"/>');
  Dot(20, 20, 'ff0000');
  Dot(5, 20, '');
  Dot(20, 5, '');
end;

procedure TSvgTests.Switch_FirstThatCanBeDrawn;
begin
  Draw('<switch><foreignObject width="100" height="100"/><g><rect width="20" height="20" fill="red"/></g>' +
    '<rect width="100" height="100"/></switch><a xlink:href="http://localhost/"><rect x="50" width="20" height="20" fill="blue"/></a>');
  Dot(10, 10, 'ff0000');
  Dot(30, 30, '');
  Dot(60, 10, '0000ff');
end;
{$ENDREGION}

{$REGION 'TSvgTests: text'}
procedure TSvgTests.Text_IsDrawn;
begin
  Draw('<text x="10" y="50" font-family="Arial" font-size="40" fill="red">I</text>');
  { the stem of the I, on the base line and 72 hundredths of the size high }
  Dot(15, 40, 'ff0000');
  Dot(15, 48, 'ff0000');
  Dot(15, 53, '');
  Dot(15, 18, '');
  Dot(30, 40, '');
end;

procedure TSvgTests.Text_Anchor;
begin
  for var I := 0 to 2 do
  begin
    Draw('<text x="50" y="50" font-size="20" font-family="Arial" text-anchor="' + (case I of 0: 'start'; 1: 'middle'; else 'end') +
      '">HHHH</text>');
    var Left := Covered(0, 0, 50, 100);
    var Right := Covered(50, 0, 100, 100);
    case I of
      0: Chk.IsTrue((Left = 0) and (Right > 100), 'start');
      1: Chk.IsTrue((Left > 50) and (Abs(Left - Right) < 60), Format('middle: %d, %d', [Left, Right]));
    else
      Chk.IsTrue((Left > 100) and (Right = 0), 'end');
    end;
  end;
end;

procedure TSvgTests.Text_SpansAndPlaces;
begin
  Draw('<text font-family="Arial" font-size="20" y="20">' +
    '<tspan x="10" fill="red">I</tspan><tspan x="10" dy="1em" fill="blue">I</tspan><tspan x="60 80" y="80">II</tspan></text>');
  Dot(12, 15, 'ff0000');
  Dot(12, 35, '0000ff');
  Dot(62, 75, '000000');
  Dot(82, 75, '000000');
  Chk.AreEqual(0, Covered(66, 60, 80, 90), 'each letter at its own place');
end;

procedure TSvgTests.Text_FontOfTheStyle;
begin
  Draw('<style>.t{font:bold 40px "No Such Font",Arial}</style><text class="t" x="10" y="50">I</text>');
  var Bold := Covered(0, 0, 100, 100);
  Draw('<text x="10" y="50" style="font-family:Arial;font-size:40px">I</text>');
  var Usual := Covered(0, 0, 100, 100);
  Chk.IsTrue((Usual > 50) and (Bold > Usual * 1.2), Format('bold %d, usual %d', [Bold, Usual]));
end;

procedure TSvgTests.Text_FillAndLetterSpacing;
begin
  Draw('<text x="5" y="50" font-family="Arial" font-size="20" letter-spacing="30">II</text>');
  Dot(7, 45, '000000');
  Dot(43, 45, '000000');
  Draw('<text x="5" y="50" font-family="Arial" font-size="60" font-weight="bold" fill="none" stroke="red">I</text>');
  Dot(14, 30, '', 'only its edge');
  Chk.IsTrue(Covered(0, 0, 100, 100) > 60, 'the edge');
end;

procedure TSvgTests.Text_Baseline;
begin
  Draw('<text x="5" y="50" font-family="Arial" font-size="40" dominant-baseline="central">I</text>');
  var Above := Covered(0, 0, 100, 50);
  var Below := Covered(0, 50, 100, 100);
  Chk.IsTrue((Above > 20) and (Below > 20) and (Abs(Above - Below) < 25), Format('%d above, %d below', [Above, Below]));
end;

procedure TSvgTests.Text_WhiteSpace;
begin
  Draw('<text x="0" y="50" font-family="Arial" font-size="20">'#10'  I'#9'  I  '#10'</text>');
  Dot(2, 45, '000000');
  Chk.AreEqual(0, Covered(20, 0, 100, 100), 'one blank between them');
  Draw('<text x="0" y="50" font-family="Arial" font-size="20" xml:space="preserve">    I</text>');
  Chk.AreEqual(0, Covered(0, 0, 20, 100), 'four blanks before it');
  Chk.IsTrue(Covered(20, 0, 40, 100) > 0, 'and the letter');
end;

procedure TSvgTests.Text_HangulOfAnotherFont;
begin
  Draw('<text x="5" y="60" font-family="Arial" font-size="50">'#$D55C'</text>');
  { more than the frame of a missing letter: a circle with a stroke above it, and a vowel }
  Chk.IsTrue(Covered(0, 0, 100, 100) > 250, Covered(0, 0, 100, 100).ToString);
end;

procedure TSvgTests.Text_InClipPath;
begin
  Draw('<clipPath id="c"><text x="10" y="50" font-family="Arial" font-size="40">I</text></clipPath>' +
    '<rect width="100" height="100" fill="red" clip-path="url(#c)"/>');
  Dot(15, 40, 'ff0000');
  Dot(30, 40, '');
end;
{$ENDREGION}

{$REGION 'TSvgTests: patterns, markers, masks'}
procedure TSvgTests.Pattern_Tiles;
begin
  Draw('<pattern id="p" width="20" height="20" patternUnits="userSpaceOnUse"><rect width="10" height="10" fill="red"/>' +
    '<rect x="10" y="10" width="40" height="10" fill="blue"/></pattern><g stroke-width="9">' +
    '<path d="M0 0h60v60h-60z" fill="url(#p)"/></g>');
  Dot(5, 5, 'ff0000');
  Dot(45, 25, 'ff0000');
  Dot(15, 5, '');
  Dot(35, 35, '0000ff');
  Dot(5, 15, '', 'cut off at its tile');
  Dot(65, 5, '', 'and at the shape');
  NotDrawn('', '<pattern id="p" width="1" height="1"><rect/></pattern><rect width="9" height="9" fill="url(#p)"/>');
end;

procedure TSvgTests.Pattern_ShareOfTheShape;
begin
  { as Figma writes a picture that fills a shape }
  Draw('<defs><pattern id="p" patternContentUnits="objectBoundingBox" width="1" height="1"><use href="#i" transform="scale(.5 1)"/>' +
    '</pattern><image id="i" width="2" height="1" preserveAspectRatio="none" href="' + TwoDots + '"/></defs>' +
    '<rect x="20" y="20" width="60" height="60" fill="url(#p)"/>');
  Dot(25, 50, 'ff0000');
  Dot(75, 50, '0000ff');
  Dot(10, 50, '');
end;

procedure TSvgTests.Pattern_TooMany;
const
  Tiny = '<pattern id="p" width=".01" height=".01" patternUnits="userSpaceOnUse"><rect width="1" height="1"/></pattern>' +
    '<rect width="100" height="100" fill="url(#p)"/>';
begin
  Draw(Tiny);
  NotDrawn('pattern', Tiny);
end;

procedure TSvgTests.Marker_Ends;
begin
  Draw('<marker id="m" markerWidth="4" markerHeight="4" refX="2" refY="2" orient="auto"><rect width="4" height="2" fill="red"/></marker>' +
    '<path d="M20 20H60V80" fill="none" stroke="blue" stroke-width="5" marker-start="url(#m)" marker-end="url(#m)"/>');
  { 20 x 10 above the line at its beginning, turned to its right at its end }
  Dot(14, 13, 'ff0000');
  Dot(14, 25, '');
  Dot(66, 74, 'ff0000');
  Dot(53, 74, '');
  Dot(40, 20, '0000ff');
end;

procedure TSvgTests.Mask_HardEdges;
begin
  Draw('<mask id="m" style="mask-type:alpha"><g><rect x="20" y="20" width="20" height="20" fill="#d9d9d9"/></g></mask>' +
    '<g mask="url(#m)"><rect width="100" height="100" fill="red"/></g>' +
    '<mask id="w" fill="white"><path fill-rule="evenodd" d="M50 50h50v50h-50zM60 60h30v30h-30z"/></mask>' +
    '<rect x="50" y="50" width="50" height="50" fill="blue" mask="url(#w)"/>');
  Dot(30, 30, 'ff0000');
  Dot(10, 10, '');
  Dot(55, 55, '0000ff');
  Dot(75, 75, '');
end;

procedure TSvgTests.Mask_OthersAreTold;
begin
  NotDrawn('mask', '<mask id="m"><rect width="9" height="9" fill="gray"/></mask><rect mask="url(#m)"/>');
  NotDrawn('', '<mask id="m"><rect width="9" height="9" fill="gray"/></mask><rect/>');
  NotDrawn('', '<mask id="m"><rect width="9" height="9" fill="white"/></mask><rect mask="url(#m)"/>');
end;
{$ENDREGION}

{$REGION 'TSvgTests: the document'}
procedure TSvgTests.Doctype_EntitiesInside;
begin
  DrawText('<?xml version="1.0"?><!DOCTYPE svg PUBLIC "-//W3C//DTD SVG 1.1//EN" "http://localhost/svg11.dtd" [' +
    '<!-- ]> --><!ENTITY ns "http://localhost/"><!ENTITY st ''fill:red''>]><svg xmlns="http://www.w3.org/2000/svg" ' +
    'xmlns:x="&ns;" viewBox="0 0 100 100"><rect width="50" height="50" style="&st;"/></svg>', 100, 100);
  Dot(20, 20, 'ff0000');
end;

procedure TSvgTests.Doctype_ExplosionEnds;
begin
  var Entities := '<!ENTITY e0 "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa">';
  for var I := 1 to 20 do
    Entities := Entities + Format('<!ENTITY e%d "&e%d;&e%d;&e%d;&e%d;&e%d;&e%d;&e%d;&e%d;">', [I, I - 1, I - 1, I - 1, I - 1,
      I - 1, I - 1, I - 1, I - 1]);
  var Watch := TStopwatch.StartNew;
  DrawText('<!DOCTYPE svg [' + Entities + ']><svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 100 100"><desc>&e7;&e20;</desc>' +
    '<rect width="50" height="50" fill="red"/></svg>', 100, 100);
  Dot(20, 20, 'ff0000');
  Chk.IsTrue(Watch.ElapsedMilliseconds < 3000, 'took ' + Watch.ElapsedMilliseconds.ToString);
end;

procedure TSvgTests.Doctype_FilesAreNotRead;
begin
  var FileName := TPath.Combine(ExtractFilePath(ParamStr(0)), 'outside.txt');
  TFile.WriteAllText(FileName, 'fill:red');
  DrawText('<!DOCTYPE svg [<!ENTITY st SYSTEM "file:///' + FileName.Replace('\', '/') + '">]>' +
    '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 100 100"><rect width="50" height="50" style="&st;"/></svg>', 100, 100);
  Dot(20, 20, '000000');
end;

procedure TSvgTests.Transform_Css;
begin
  Draw('<rect width="20" height="20" style="transform:translate(50px,10%)"/>' +
    '<rect y="50" width="20" height="10" fill="red" style="transform:rotate(90deg);transform-origin:20px 50px"/>');
  Dot(60, 20, '000000');
  Dot(10, 5, '');
  Dot(15, 35, 'ff0000');
end;

procedure TSvgTests.Plain_StaysAsItIs;
const
  Icon = '<?xml version="1.0"?><!-- <style> --><svg xmlns="http://www.w3.org/2000/svg" xmlns:xlink="http://www.w3.org/1999/xlink"' +
    ' width="24" height="24" viewBox="0 0 24 24" fill="none" stroke="currentColor" class="a" style="enable-background:new 0 0 24 24;">' +
    '<path d="M1 1e2l3-4z" style="fill:#ff0000; stroke-width:1.5px" transform="rotate(4)"/><circle cx="1" cy="2" r="3" ' +
    'fill="rgb(1, 2, 3)" opacity=".5"/><linearGradient id="g"><stop offset="10%" stop-color="#fff"/></linearGradient>' +
    '<rect width="100%" height="50%" fill="url(#g)"/></svg>';
begin
  Chk.IsTrue(SvgIsPlain(Icon), 'plain');
  Chk.AreEqual(Icon, SvgToPlain(Icon), 'the same');
  Chk.AreEqual(0, Length(SvgNotDrawn(Icon)), 'all of it');
end;

procedure TSvgTests.Plain_NotForWhatNeedsWork;
begin
  for var Part in ['<style/>', '<use xlink:href="#a"/>', '<linearGradient href="#a"/>', '<image/>', '<text/>', '<symbol/>',
    '<a/>', '<switch/>', '<s:mask/>', '<rect width="2em"/>', '<rect fill="hsl(1,2%,3%)"/>', '<rect fill="#1234"/>',
    '<rect fill="transparent"/>', '<rect style="fill:red!important"/>', '<rect style="fill:red; transform:scale(2)"/>',
    '<rect style="--a:1"/>', '<rect opacity="50%"/>', '<rect style=''fill-opacity: 50%''/>', '<rect mask="url(#a)"/>',
    '<rect fill="url(''#a'')"/>', '<rect style="width:5px"/>', '<path marker-end="url(#a)"/>', '<rect fill="var(--a)"/>'] do
    Chk.IsFalse(SvgIsPlain('<svg>' + Part + '</svg>'), Part);
end;

procedure TSvgTests.NotDrawn_Names;
begin
  NotDrawn('', '<style>.a{fill:red}</style><rect class="a"/><metadata/><title>text</title>');
  NotDrawn('filter', '<filter id="f"><feGaussianBlur/></filter><rect filter="url(#f)"/><rect filter="url(#f)"/>');
  NotDrawn('', '<filter id="f"><feGaussianBlur/></filter><rect/>');
  NotDrawn('foreignObject', '<foreignObject width="9" height="9"/>');
  NotDrawn('style', '<style>rect + rect{fill:red}</style><rect/>');
  NotDrawn('', '<text>a</text><text x="1"><tspan>b</tspan></text>');
  NotDrawn('textPath', '<path id="p" d="M0 0h9"/><text><textPath href="#p">a</textPath></text>');
  NotDrawn('mix-blend-mode', '<rect style="mix-blend-mode:multiply"/>');
end;

procedure TSvgTests.Broken_IsRefused;
begin
  var Dots: TArray<Cardinal>;
  for var Text in ['x', '<svg', '<svg><style>.a{fill:red}</svg>', '<html/>', '<svg xmlns="http://www.w3.org/2000/svg"><use></svg>'] do
  begin
    Chk.IsFalse(RenderSvgToBuffer(UTF8Encode(Text), 10, 10, Dots), Text);
    Chk.AreEqual(0, Length(SvgNotDrawn(Text)), Text);
  end;
end;

procedure TSvgTests.NaturalSize_Units;

  procedure Size(const AAttributes: string; AWidth, AHeight: Integer);
  begin
    var Width, Height: Integer;
    SvgNaturalSize('<svg ' + AAttributes + '>', Width, Height);
    Chk.AreEqual(AWidth, Width, AAttributes);
    Chk.AreEqual(AHeight, Height, AAttributes);
  end;

begin
  Size('width="30" height="20px"', 30, 20);
  Size('width="210mm" height="297mm" viewBox="0 0 210 297"', 794, 1123);
  Size('width="72pt" height="1in"', 96, 96);
  Size('width="100%" height="100%" viewBox="0 0 40 30"', 40, 30);
  Size('width="20" viewBox="0 0 40 30"', 20, 15);
end;

procedure TSvgTests.Png_HalfTransparent;
begin
  Draw('<rect width="100" height="100" fill="#ff8000" opacity=".5"/>');
  var Dots: TArray<Cardinal>;
  var Width, Height: Integer;
  Chk.IsTrue(DecodeImageToBuffer(EncodeBufferToPng(FDots, 100, 100, True), Width, Height, Dots), 'the PNG');
  { read back multiplied }
  for var I := 0 to 2 do
    Chk.IsTrue(Abs(Integer((Dots[50] shr (I * 8)) and 255) - Integer((FDots[50] shr (I * 8)) and 255)) <= 1,
      Format('%.8x, was %.8x', [Dots[50], FDots[50]]));
end;

procedure TSvgTests.Speed;
const
  Icon = '<svg xmlns="http://www.w3.org/2000/svg" width="24" height="24" viewBox="0 0 24 24" fill="none" stroke="currentColor" ' +
    'stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M10 13a5 5 0 0 0 7.54.54l3-3a5 5 0 0 0-7.07-7.07l-1.72 ' +
    '1.71"/><path d="M14 11a5 5 0 0 0-7.54-.54l-3 3a5 5 0 0 0 7.07 7.07l1.71-1.71"/></svg>';
  Styled = '<svg xmlns="http://www.w3.org/2000/svg" width="24" height="24" viewBox="0 0 24 24"><style>.a{fill:none;stroke:#333;' +
    'stroke-width:2;stroke-linecap:round;stroke-linejoin:round}</style><path class="a" d="M10 13a5 5 0 0 0 7.54.54l3-3a5 5 0 0 ' +
    '0-7.07-7.07l-1.72 1.71"/><path class="a" d="M14 11a5 5 0 0 0-7.54-.54l-3 3a5 5 0 0 0 7.07 7.07l1.71-1.71"/></svg>';
  Rounds = 20000;

  { microseconds for one }
  function Each(ARounds: Integer; const AWork: TProc): Double;
  begin
    AWork();
    var Watch := TStopwatch.StartNew;
    for var I := 1 to ARounds do
      AWork();
    Result := Watch.Elapsed.TotalMilliseconds * 1000 / ARounds;
  end;

begin
  var Lines := autofree TStringList.Create;
  var Look := Each(Rounds, procedure begin SvgIsPlain(Icon); end);
  Lines.Add(Format('a plain icon looked through: %.2f us', [Look]));
  Lines.Add(Format('an icon with a style sheet rewritten: %.2f us', [Each(Rounds, procedure begin SvgToPlain(Styled); end)]));
  var Drawn := Each(500, procedure begin DrawText(Icon, 24, 24); end);
  Lines.Add(Format('a plain icon drawn: %.1f us', [Drawn]));
  Lines.Add(Format('ten words of text rewritten: %.1f us', [Each(500, procedure begin SvgToPlain('<svg><text>one two three four five six seven eight nine ten</text></svg>'); end)]));
  Lines.Add(Format('an icon with a style sheet drawn: %.1f us', [Each(500, procedure begin DrawText(Styled, 24, 24); end)]));

  var Large := autofree TStringBuilder.Create;
  Large.Append('<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 1000 1000"><style>');
  for var I := 0 to 199 do
    Large.Append(Format('.c%d{fill:#%.6x;stroke:none}', [I, I * 1000]));
  Large.Append('</style>');
  for var I := 0 to 9999 do
    Large.Append(Format('<path class="c%d" d="M%d %dl10 0 0 10 -10 0z"/>', [I mod 200, I mod 100 * 10, I div 100 * 10]));
  Large.Append('</svg>');
  Lines.Add(Format('10000 shapes with 200 classes rewritten: %.1f ms', [Each(5, procedure begin SvgToPlain(Large.ToString); end) / 1000]));
  TFile.WriteAllText(ExtractFilePath(ParamStr(0)) + 'bench.txt', Lines.Text);
  Chk.IsTrue(Look < Drawn / 10, 'looking costs next to nothing: ' + Lines.Text);
end;
{$ENDREGION}

{ a path that is filled: an inner figure that turns the way of the outer one is no hole, and the icon is a black box }
procedure TSvgTests.Icons_KeepTheirHoles;
const
  Side = 96;
  { drawn full on purpose: more than 6 tenths of the box they fill }
  Full: array of string = ['bookmark', 'bookmark-0', 'bookmark-1', 'bookmark-2', 'bookmark-3', 'bookmark-4', 'bookmark-5',
    'bookmark-6', 'bookmark-7', 'bookmark-8', 'bookmark-9', 'border-outer', 'bug', 'database', 'datachat', 'field-password',
    'file-xlsx', 'folder', 'format-bold', 'heart', 'lightbulb', 'minimap', 'msg-confirm', 'msg-error', 'msg-info', 'mssql',
    'plugin', 'record', 'terminal', 'window-minimize'];
  { figures that lie over one another on purpose }
  Overlapping: array of string = ['border-top', 'border-right', 'border-left', 'border-bottom', 'border-all', 'border-none',
    'center-vertical', 'center-horizontal', 'intersect'];

  { the painted part of the box around the picture }
  function InkOf(AIcon: TSvgIcon): Double;
  begin
    var Points: TArray<Cardinal>;
    if not AIcon.RenderBuffer(Side, clBlack, Points) then
      Exit(0);

    var Box := TRect.Create(Side, Side, -1, -1);
    var Ink := 0;
    for var Y := 0 to Side - 1 do
      for var X := 0 to Side - 1 do
      begin
        var Alpha := Integer(Points[Y * Side + X] shr 24);
        Inc(Ink, Alpha);
        if Alpha > 40 then
          Box := TRect.Create(Min(Box.Left, X), Min(Box.Top, Y), Max(Box.Right, X + 1), Max(Box.Bottom, Y + 1));
      end;
    Result := if Box.Right <= Box.Left then 0 else Ink / 255 / (Box.Width * Box.Height);
  end;

  function IsIn(const AName: string; const ANames: array of string): Boolean;
  begin
    Result := False;
    for var Known in ANames do
      Result := Result or (Known = AName);
  end;

begin
  var Found := '';
  var Count := 0;
  for var IconName in TSvgIconRegistry.Names do
  begin
    var Icon := TSvgIconRegistry.Get(IconName);
    if (Icon.PathData = '') or (Icon.StrokeWidth > 0) or IconName.StartsWith('segoe:') then
      Continue;

    Inc(Count);
    var Ink := InkOf(Icon);
    if (Ink > 0.6) and not IsIn(IconName, Full) then
      Found := Found + Format('%s fills %.0f%% of its box; ', [IconName, Ink * 100]);

    { the same with every inner figure a hole }
    var Pierced := autofree TSvgIcon.CreateFromSvg(Format('<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 %d %d">' +
      '<path fill-rule="evenodd" d="%s"/></svg>', [Round(Icon.ViewBoxW), Round(Icon.ViewBoxH), Icon.PathData]));
    if (Ink - InkOf(Pierced) > 0.04) and not IsIn(IconName, Overlapping) then
      Found := Found + IconName + ' has an inner figure that is no hole; ';
  end;
  Chk.IsTrue(Count > 100, 'the icons are there');
  Chk.AreEqual('', Found);
end;

initialization
  RegisterTest(TSvgTests);

end.
