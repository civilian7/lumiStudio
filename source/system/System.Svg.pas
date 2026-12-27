unit System.Svg;

{ An SVG in the words Direct2D knows. Direct2D draws shapes, gradients, clip paths, nested <svg>s and <use xlink:href>,
  and reads style="" attributes; it does not know what most programs export: <style> with classes, href without xlink:,
  <symbol>, <text>, <pattern>, <marker>, <mask>, CSS variables, hsl() and rgba(). A document that has any of these is read
  as XML and written anew: the rules become attributes, each <use> what it points at, the letters outlines, a pattern
  its tiles, and a mask with hard edges a clip path. One that has none stays as it is, after one pass over its text.

    Plain := SvgToPlain(Text, Width, Height);
    Missing := SvgNotDrawn(Text);           // ['filter'] - what is left out of the picture

  Nothing is loaded from outside: an <image> is drawn when its picture is in the document (data:), and the external
  entities of a DTD are not read. The documents may come from anywhere: a <use> that points at itself or at more and
  more of others ends at a limit, and is told as 'use'. }

interface

{$REGION 'uses'}
uses
  System.SysUtils;
{$ENDREGION}

type
  TSvgFont = record
    { as in CSS: 'Arial, "Malgun Gothic", sans-serif' }
    Family: string;
    { in the units of the drawing }
    Size: Double;
    { 100..900 }
    Weight: Integer;
    Italic: Boolean;
    Underline: Boolean;
    Strikeout: Boolean;
    { between two letters, besides the font's own }
    LetterSpacing: Double;
  end;

  TSvgTextShape = record
    { the data of a <path>: from (0, 0) on the base line to the right }
    Path: string;
    { to where the next text begins }
    Width: Double;
    { of the font, above and below the base line }
    Ascent, Descent: Double;
    { of a small x }
    XHeight: Double;
  end;

  TSvgTextOutline = function(const AText: string; const AFont: TSvgFont; out AShape: TSvgTextShape): Boolean;

var
  { whoever has the fonts of the system sets it (Vcl.Direct2D); nil: <text> is not drawn }
  SvgTextOutline: TSvgTextOutline = nil;

{ True: Direct2D draws the document as it is }
function SvgIsPlain(const ASvg: string): Boolean;

{ AWidth, AHeight: what it is drawn into, for the percentages of a document without a size of its own.
  ASvg itself when it is plain, or when it cannot be read as XML }
function SvgToPlain(const ASvg: string; AWidth: Double = 0; AHeight: Double = 0): string;

{ The same, whether SvgIsPlain finds something or not. ANotDrawn as in SvgNotDrawn. False: it cannot be read }
function SvgRewrite(const ASvg: string; AWidth, AHeight: Double; out APlain: string; out ANotDrawn: TArray<string>): Boolean;

{ What is in the document but not in its picture, each once: 'filter', 'mask', 'image' (one that is not in the document
  itself), 'style' (a selector that is not known). nil: all is drawn, or it cannot be read }
function SvgNotDrawn(const ASvg: string): TArray<string>;

implementation

{$REGION 'uses'}
uses
  System.Classes,
  System.Math,
  System.StrUtils,
  System.Generics.Collections,
  System.ImageFiles,
  System.Lang,
  System.NetEncoding,
  System.Xml.Dom;
{$ENDREGION}

const
  SvgNamespace = 'http://www.w3.org/2000/svg';
  LinkNamespace = 'http://www.w3.org/1999/xlink';

  { elements written for <use>, and the length of what is written: a document can ask for any number }
  MaxCopies = 50000;
  MaxLength = 32 * 1024 * 1024;
  { of elements in each other: the recursion's end }
  MaxDepth = 200;
  { of a <pattern> under one shape }
  MaxTiles = 4000;
  { of <use>s that lead to one another }
  MaxUses = 32;
  { characters the entities of a DTD may add }
  MaxEntityText = 1024 * 1024;

  Blanks = [' ', #9, #10, #13];

  ColorNames: string = 'aliceblue=f0f8ff antiquewhite=faebd7 aqua=00ffff aquamarine=7fffd4 azure=f0ffff beige=f5f5dc '
    + 'bisque=ffe4c4 black=000000 blanchedalmond=ffebcd blue=0000ff blueviolet=8a2be2 brown=a52a2a '
    + 'burlywood=deb887 cadetblue=5f9ea0 chartreuse=7fff00 chocolate=d2691e coral=ff7f50 '
    + 'cornflowerblue=6495ed cornsilk=fff8dc crimson=dc143c cyan=00ffff darkblue=00008b darkcyan=008b8b '
    + 'darkgoldenrod=b8860b darkgray=a9a9a9 darkgreen=006400 darkgrey=a9a9a9 darkkhaki=bdb76b '
    + 'darkmagenta=8b008b darkolivegreen=556b2f darkorange=ff8c00 darkorchid=9932cc darkred=8b0000 '
    + 'darksalmon=e9967a darkseagreen=8fbc8f darkslateblue=483d8b darkslategray=2f4f4f darkslategrey=2f4f4f '
    + 'darkturquoise=00ced1 darkviolet=9400d3 deeppink=ff1493 deepskyblue=00bfff dimgray=696969 '
    + 'dimgrey=696969 dodgerblue=1e90ff firebrick=b22222 floralwhite=fffaf0 forestgreen=228b22 '
    + 'fuchsia=ff00ff gainsboro=dcdcdc ghostwhite=f8f8ff gold=ffd700 goldenrod=daa520 gray=808080 '
    + 'green=008000 greenyellow=adff2f grey=808080 honeydew=f0fff0 hotpink=ff69b4 indianred=cd5c5c '
    + 'indigo=4b0082 ivory=fffff0 khaki=f0e68c lavender=e6e6fa lavenderblush=fff0f5 lawngreen=7cfc00 '
    + 'lemonchiffon=fffacd lightblue=add8e6 lightcoral=f08080 lightcyan=e0ffff lightgoldenrodyellow=fafad2 '
    + 'lightgray=d3d3d3 lightgreen=90ee90 lightgrey=d3d3d3 lightpink=ffb6c1 lightsalmon=ffa07a '
    + 'lightseagreen=20b2aa lightskyblue=87cefa lightslategray=778899 lightslategrey=778899 '
    + 'lightsteelblue=b0c4de lightyellow=ffffe0 lime=00ff00 limegreen=32cd32 linen=faf0e6 magenta=ff00ff '
    + 'maroon=800000 mediumaquamarine=66cdaa mediumblue=0000cd mediumorchid=ba55d3 mediumpurple=9370db '
    + 'mediumseagreen=3cb371 mediumslateblue=7b68ee mediumspringgreen=00fa9a mediumturquoise=48d1cc '
    + 'mediumvioletred=c71585 midnightblue=191970 mintcream=f5fffa mistyrose=ffe4e1 moccasin=ffe4b5 '
    + 'navajowhite=ffdead navy=000080 oldlace=fdf5e6 olive=808000 olivedrab=6b8e23 orange=ffa500 '
    + 'orangered=ff4500 orchid=da70d6 palegoldenrod=eee8aa palegreen=98fb98 paleturquoise=afeeee '
    + 'palevioletred=db7093 papayawhip=ffefd5 peachpuff=ffdab9 peru=cd853f pink=ffc0cb plum=dda0dd '
    + 'powderblue=b0e0e6 purple=800080 rebeccapurple=663399 red=ff0000 rosybrown=bc8f8f royalblue=4169e1 '
    + 'saddlebrown=8b4513 salmon=fa8072 sandybrown=f4a460 seagreen=2e8b57 seashell=fff5ee sienna=a0522d '
    + 'silver=c0c0c0 skyblue=87ceeb slateblue=6a5acd slategray=708090 slategrey=708090 snow=fffafa '
    + 'springgreen=00ff7f steelblue=4682b4 tan=d2b48c teal=008080 thistle=d8bfd8 tomato=ff6347 '
    + 'turquoise=40e0d0 violet=ee82ee wheat=f5deb3 white=ffffff whitesmoke=f5f5f5 yellow=ffff00 '
    + 'yellowgreen=9acd32 ';

type
  TSvgProperty = (spNone, spColor, spFill, spFillOpacity, spFillRule, spStroke, spStrokeOpacity, spStrokeWidth,
    spStrokeCap, spStrokeJoin, spStrokeMiter, spStrokeDashes, spStrokeDashOffset, spOpacity, spStopColor, spStopOpacity,
    spClipPath, spClipRule, spDisplay, spVisibility, spOverflow, spMask, spFilter, spBlend, spMarker, spMarkerStart,
    spMarkerMid, spMarkerEnd, spTransform, spTransformOrigin, spX, spY, spWidth, spHeight, spCX, spCY, spR, spRX, spRY,
    spPath, spMaskType, spFont, spFontFamily, spFontSize, spFontWeight, spFontStyle, spLetterSpacing, spTextAnchor,
    spDecoration, spDecorationLine, spBaseline, spBaselineAlt, spBaselineShift, spWhiteSpace);

const
  PropertyNames: array[TSvgProperty] of string = ('', 'color', 'fill', 'fill-opacity', 'fill-rule', 'stroke',
    'stroke-opacity', 'stroke-width', 'stroke-linecap', 'stroke-linejoin', 'stroke-miterlimit', 'stroke-dasharray',
    'stroke-dashoffset', 'opacity', 'stop-color', 'stop-opacity', 'clip-path', 'clip-rule', 'display', 'visibility',
    'overflow', 'mask', 'filter', 'mix-blend-mode', 'marker', 'marker-start', 'marker-mid', 'marker-end', 'transform',
    'transform-origin', 'x', 'y', 'width', 'height', 'cx', 'cy', 'r', 'rx', 'ry', 'd', 'mask-type', 'font',
    'font-family', 'font-size', 'font-weight', 'font-style', 'letter-spacing', 'text-anchor', 'text-decoration',
    'text-decoration-line', 'dominant-baseline', 'alignment-baseline', 'baseline-shift', 'white-space');
  ColorProperties = [spColor, spStopColor];
  PaintProperties = [spFill, spStroke];
  LengthProperties = [spStrokeWidth, spStrokeDashOffset, spX, spY, spWidth, spHeight, spCX, spCY, spR, spRX, spRY];
  FractionProperties = [spFillOpacity, spStrokeOpacity, spOpacity, spStopOpacity];

type
  TSvgAxis = (saWidth, saHeight, saBoth);

  TSvgMatrix = record
    A, B, C, D, E, F: Double;
    class function Identity: TSvgMatrix; static;
    class function Move(AX, AY: Double): TSvgMatrix; static;
    { AInner first, then this one: as in transform="this inner" }
    function Times(const AInner: TSvgMatrix): TSvgMatrix;
    function IsIdentity: Boolean;
    function Text: string;
  end;

  TSvgVariable = record
    Name, Value: string;
  end;

  { What an element has from its own attributes and rules; '' : nothing }
  TSvgDeclared = array[TSvgProperty] of string;

  { What it hands on to those inside it }
  TSvgStyle = record
    { '#rrggbb' }
    Color: string;
    ColorAlpha: Double;
    { 'none', 'currentColor', '#rrggbb', 'url(#id)' of a gradient or a pattern }
    Fill, Stroke: string;
    FillAlpha, StrokeAlpha: Double;
    FillOpacity, StrokeOpacity: Double;
    { as they have been written: those inside have them already }
    WrittenFill, WrittenStroke: string;
    WrittenFillOpacity, WrittenStrokeOpacity: Double;
    ClipRule, FillRule: string;
    Hidden: Boolean;
    MarkerStart, MarkerMid, MarkerEnd: string;
    Font: TSvgFont;
    Anchor: string;
    KeepsSpace: Boolean;
    StrokeWidth: Double;
    { of the letters: 'middle', and how far above the line }
    Baseline: string;
    Raised: Double;
    Variables: TArray<TSvgVariable>;
    { of the nearest <svg>, what a percentage is of }
    Width, Height: Double;
  end;

  TSvgBounds = record
    Left, Top, Right, Bottom: Double;
    procedure Clear;
    function IsEmpty: Boolean;
    procedure Add(AX, AY: Double);
    function Moved(const AMatrix: TSvgMatrix): TSvgBounds;
  end;

  { a part of a path as a curve, a line too }
  TSvgCurve = record
    { a new figure begins at X0, Y0 }
    Begins: Boolean;
    X0, Y0, X1, Y1, X2, Y2, X3, Y3: Double;
  end;

  { one letter of a <text> }
  TSvgLetter = record
    Letter: Char;
    Run: Integer;
    HasX, HasY, HasDX, HasDY: Boolean;
    X, Y, DX, DY: Double;
  end;

  { the text of one <tspan> }
  TSvgTextRun = record
    Declared: TSvgDeclared;
    Style: TSvgStyle;
  end;

  TSvgAttributeTest = record
    Name, Value: string;
    { '=', '~' (a word of it), '^', '$', '*', or #0 (it is there) }
    Kind: Char;
  end;

  { rect.a#b[c] }
  TSvgCompound = record
    Tag, Id: string;
    Classes: TArray<string>;
    Tests: TArray<TSvgAttributeTest>;
    IsRoot: Boolean;
    { to the one before it: ' ' or '>' }
    Combinator: Char;
  end;

  TSvgDeclaration = record
    Prop: TSvgProperty;
    { a variable's name: Prop is spNone }
    Name: string;
    Value: string;
    Important: Boolean;
  end;

  TSvgRule = class
  public
    Parts: TArray<TSvgCompound>;
    Specificity: Integer;
    Order: Integer;
    Declarations: TArray<TSvgDeclaration>;
  end;

  TSvgRewriter = class
  private
    FAttributeNames: TDictionary<string, TSvgProperty>;
    FColors: TDictionary<string, string>;
    FCopies: Integer;
    FDepth: Integer;
    FDocument: TXmlDomDocument;
    FFillIsClip: Boolean;
    FIds: TDictionary<string, TXmlDomNode>;
    FIndex: TObjectDictionary<string, TList<TSvgRule>>;
    { what a <mask> is written as }
    FMaskClips: TDictionary<TXmlDomNode, string>;
    FMissing: TList<string>;
    { the names made up here }
    FNamed: Integer;
    FNamespaces: TDictionary<string, string>;
    FOut: TStringBuilder;
    FRootFontSize: Double;
    FRules: TObjectList<TSvgRule>;
    FUses: TList<TXmlDomNode>;
    { the root's, in its own units }
    FViewHeight: Double;
    FViewWidth: Double;
    procedure Missing(const AName: string);
    function Full: Boolean;

    { the document }
    function KindOf(ANode: TXmlDomNode): string;
    function LinkOf(ANode: TXmlDomNode): string;
    function TargetOf(const ALink: string): TXmlDomNode;
    procedure Collect(ANode: TXmlDomNode; ASheet: TStringBuilder);
    procedure WriteResources(ANode: TXmlDomNode);
    function StyleAt(ANode: TXmlDomNode): TSvgStyle;

    { CSS }
    procedure ReadSheet(const AText: string);
    function ReadDeclarations(const AText: string): TArray<TSvgDeclaration>;
    procedure AddRule(const ASelector: string; const ADeclarations: TArray<TSvgDeclaration>);
    function Matches(ANode: TXmlDomNode; ARule: TSvgRule; APart: Integer): Boolean;
    function RulesFor(ANode: TXmlDomNode): TArray<TSvgRule>;
    function Substitute(const AValue: string; const AVariables: TArray<TSvgVariable>; ADepth: Integer;
      out AResult: string): Boolean;

    { values }
    function ReadColor(const AValue: string; out AColor: string; out AAlpha: Double): Boolean;
    function ReadPaint(const AValue: string; out APaint: string; out AAlpha: Double): Boolean;
    function LengthOf(const AValue: string; const AStyle: TSvgStyle; AAxis: TSvgAxis; ADefault: Double): Double;
    function IsValid(AProperty: TSvgProperty; const AValue: string): Boolean;
    procedure Take(var ADeclared: TSvgDeclared; AProperty: TSvgProperty; const AValue: string);

    function Compute(ANode: TXmlDomNode; const AOuter: TSvgStyle; out ADeclared: TSvgDeclared): TSvgStyle;
    procedure ReadFont(var AStyle: TSvgStyle; const AOuter: TSvgStyle; var ADeclared: TSvgDeclared);
    function PatternOf(const APaint: string): TXmlDomNode;
    function PaintText(const APaint: string; AAlpha, AOpacity: Double; const AStyle: TSvgStyle; out AColor: string): Double;
    function TransformOf(const ADeclared: TSvgDeclared; const AStyle: TSvgStyle): TSvgMatrix;

    { writing }
    procedure Attribute(const AName, AValue: string); overload;
    procedure Attribute(const AName: string; AValue: Double); overload;
    procedure WriteStyle(const ADeclared: TSvgDeclared; var AStyle: TSvgStyle; const AMatrix: TSvgMatrix);
    procedure WriteGeometry(const AKind: string; ANode: TXmlDomNode; const ADeclared: TSvgDeclared; const AStyle: TSvgStyle);
    procedure WriteShape(const AKind: string; ANode: TXmlDomNode; const ADeclared: TSvgDeclared; var AStyle: TSvgStyle;
      const AMatrix: TSvgMatrix);
    procedure WriteFresh(const AMatrix: TSvgMatrix; const AExtra: string);
    function NewName: string;
    function CurvesOf(const AKind: string; ANode: TXmlDomNode; const ADeclared: TSvgDeclared;
      const AStyle: TSvgStyle): TArray<TSvgCurve>;
    function BoundsOf(const AKind: string; ANode: TXmlDomNode; const ADeclared: TSvgDeclared;
      const AStyle: TSvgStyle): TSvgBounds;
    function StaysIn(ANode: TXmlDomNode; const AStyle: TSvgStyle; const AMatrix: TSvgMatrix; AWidth, AHeight: Double): Boolean;
    function WritePattern(APattern: TXmlDomNode; const AKind: string; ANode: TXmlDomNode; const ADeclared: TSvgDeclared;
      const AStyle: TSvgStyle): Boolean;
    procedure WriteMarker(const AMarker: string; AX, AY, AAngle: Double; AStart: Boolean; const AStyle: TSvgStyle);
    procedure WriteMarkers(const AKind: string; ANode: TXmlDomNode; const ADeclared: TSvgDeclared; const AStyle: TSvgStyle);
    procedure CollectText(ANode: TXmlDomNode; const ADeclared: TSvgDeclared; const AStyle: TSvgStyle;
      var ALetters: TArray<TSvgLetter>; var ACount: Integer; var ARuns: TArray<TSvgTextRun>);
    procedure WriteText(ANode: TXmlDomNode; const ADeclared: TSvgDeclared; const AStyle: TSvgStyle;
      const AMatrix: TSvgMatrix; AClip: Boolean);
    function MaskIsClip(ANode: TXmlDomNode; const AOuter: TSvgStyle; AAlpha: Boolean; ADepth: Integer): Boolean;
    procedure WriteMask(ANode: TXmlDomNode);
    procedure WriteChildren(ANode: TXmlDomNode; const AStyle: TSvgStyle);
    procedure WriteElement(ANode: TXmlDomNode; const AOuter: TSvgStyle);
    procedure WriteUse(ANode: TXmlDomNode; const ADeclared: TSvgDeclared; var AStyle: TSvgStyle);
    procedure WriteViewport(ANode: TXmlDomNode; const ADeclared: TSvgDeclared; var AStyle: TSvgStyle;
      AX, AY, AWidth, AHeight: Double);
    procedure WriteSwitch(ANode: TXmlDomNode; const AStyle: TSvgStyle);
    procedure WriteImage(ANode: TXmlDomNode; const ADeclared: TSvgDeclared; var AStyle: TSvgStyle);
    procedure WriteGradient(ANode: TXmlDomNode; const AKind: string);
    procedure WriteClip(ANode: TXmlDomNode);
    procedure WriteClipPart(ANode: TXmlDomNode; const AOuter: TSvgStyle; const AMatrix: TSvgMatrix; AGroups: Boolean);
  public
    constructor Create;
    destructor Destroy; override;
    function Rewrite(const AText: string; AWidth, AHeight: Double): Boolean;
    property Output: TStringBuilder read FOut;
    property NotDrawn: TList<string> read FMissing;
  end;

{$REGION 'plain or not'}
function NameIs(AStart: PChar; ALength: Integer; const AName: string): Boolean;
begin
  Result := (ALength = Length(AName)) and CompareMem(AStart, Pointer(AName), ALength * SizeOf(Char));
end;

function NameIsOneOf(AStart: PChar; ALength: Integer; const ANames: array of string): Boolean;
begin
  for var I := 0 to High(ANames) do
    if NameIs(AStart, ALength, ANames[I]) then
      Exit(True);
  Result := False;
end;

function ElementIsPlain(AStart: PChar; ALength: Integer): Boolean;
begin
  Result := False;
  case ALength of
    1: Result := AStart^ <> 'a';
    3: Result := not NameIs(AStart, ALength, 'use');
    4: Result := not NameIsOneOf(AStart, ALength, ['text', 'mask']);
    5: Result := not NameIsOneOf(AStart, ALength, ['style', 'image']);
    6: Result := not NameIsOneOf(AStart, ALength, ['symbol', 'switch', 'filter', 'marker']);
    7: Result := not NameIs(AStart, ALength, 'pattern');
    13: Result := not NameIs(AStart, ALength, 'foreignObject');
  else
    Result := True;
  end;
end;

{ a property in style="" that Direct2D passes over }
function PropertyIsPlain(AStart: PChar; ALength: Integer): Boolean;
begin
  if ALength <= 0 then
    Exit(True);
  case AStart^ of
    '-': Result := (ALength < 2) or (AStart[1] <> '-');
    'c': Result := not NameIsOneOf(AStart, ALength, ['cx', 'cy']);
    'd': Result := ALength > 1;
    'f': Result := not NameIs(AStart, ALength, 'filter');
    'h': Result := not NameIs(AStart, ALength, 'height');
    'm': Result := (ALength < 4) or not (NameIs(AStart, 4, 'mask') or NameIs(AStart, 4, 'mark') or NameIs(AStart, 4, 'mix-'));
    'r': Result := not NameIsOneOf(AStart, ALength, ['r', 'rx', 'ry']);
    't': Result := (ALength < 9) or not NameIs(AStart, 9, 'transform');
    'w': Result := not NameIs(AStart, ALength, 'width');
    'x', 'y': Result := ALength > 1;
  else
    Result := True;
  end;
end;

{ AStyle: the value is declarations }
function ValueIsPlain(AStart, AEnd: PChar; AStyle, AFraction: Boolean): Boolean;
begin
  Result := False;
  var Place := AStart;
  var Name := AStart;
  while Place < AEnd do
  begin
    case Place^ of
      ':':
        if AStyle then
        begin
          while (Name < Place) and CharInSet(Name^, Blanks) do
            Inc(Name);
          var After := Place;
          while (After > Name) and CharInSet(After[-1], Blanks) do
            Dec(After);
          if not PropertyIsPlain(Name, After - Name) then
            Exit;
          AFraction := (After - Name >= 7) and NameIs(After - 7, 7, 'opacity');
        end;
      ';':
        begin
          Name := Place + 1;
          AFraction := False;
        end;
      '(':
        if (Place - AStart >= 3) and NameIs(Place - 3, 3, 'url') then
        begin
          if (Place + 1 < AEnd) and (Place[1] <> '#') then
            Exit;
          while (Place < AEnd) and (Place^ <> ')') do
            Inc(Place);
        end
        else if (Place - AStart >= 3) and NameIs(Place - 3, 3, 'rgb') then
        begin
          var Commas := 0;
          while (Place < AEnd) and (Place^ <> ')') do
          begin
            if Place^ = ',' then
              Inc(Commas)
            else if Place^ = '/' then
              Exit;
            Inc(Place);
          end;
          if Commas <> 2 then
            Exit;
        end
        else
          Exit;
      '!', '/', '&':
        Exit;
      '%':
        if AFraction then
          Exit;
      '#':
        begin
          var Digits := 0;
          while (Place + 1 < AEnd) and CharInSet(Place[1], ['0'..'9', 'a'..'f', 'A'..'F']) do
          begin
            Inc(Place);
            Inc(Digits);
          end;
          if (Digits <> 3) and (Digits <> 6) then
            Exit;
        end;
      '0'..'9', '.':
        { 1em, 1ex, 1rem, 1ch, 1vw: units that need the font or the page }
        if (Place + 2 < AEnd) and (CharInSet(Place[1], ['r', 'v', 'E']) or ((Place[1] = 'c') and (Place[2] = 'h')) or
          ((Place[1] = 'e') and CharInSet(Place[2], ['m', 'x']))) then
          Exit;
      't', 'T':
        if (AEnd - Place >= 11) and SameText(Copy(string(Place), 1, 11), 'transparent') then
          Exit;
      'r', 'R':
        if (AEnd - Place >= 13) and SameText(Copy(string(Place), 1, 13), 'rebeccapurple') then
          Exit;
    end;
    Inc(Place);
  end;
  Result := True;
end;

function AttributeIsPlain(AName: PChar; ALength: Integer; AValue, AEnd: PChar): Boolean;
begin
  Result := False;
  var Local := AName;
  for var I := 0 to ALength - 1 do
    if AName[I] = ':' then
      Local := AName + I + 1;
  var LocalLength: Integer := ALength - (Local - AName);
  if NameIs(Local, LocalLength, 'href') then
    Exit(NameIs(AName, ALength, 'xlink:href'));
  { of another program, or the declaration of a namespace }
  if Local <> AName then
    Exit(True);

  case LocalLength of
    1: Exit((AName^ = 'd') or ValueIsPlain(AValue, AEnd, False, False));
    2: if NameIs(AName, 2, 'id') then
         Exit(True);
    4: if NameIs(AName, 4, 'mask') then
         Exit;
    5: if NameIs(AName, 5, 'class') then
         Exit(True)
       else if NameIs(AName, 5, 'style') then
         Exit(ValueIsPlain(AValue, AEnd, True, False))
       else if NameIs(AName, 5, 'xmlns') then
         Exit(True);
    6: if NameIs(AName, 6, 'points') then
         Exit(True)
       else if NameIsOneOf(AName, 6, ['filter', 'marker']) then
         Exit;
    7: if NameIsOneOf(AName, 7, ['viewBox', 'version']) then
         Exit(True);
    9: if NameIs(AName, 9, 'transform') then
         Exit(True);
    16: if NameIs(AName, 16, 'transform-origin') then
          Exit;
    17: if NameIs(AName, 17, 'gradientTransform') then
          Exit(True);
  end;
  case AName^ of
    { fill, stroke, stop, opacity, offset, color, font-size, clip-path; and the places }
    'f', 's', 'o', 'c', 'w', 'h', 'r', 'x', 'y':
      Result := ValueIsPlain(AValue, AEnd, False, (LocalLength >= 7) and NameIs(AName + LocalLength - 7, 7, 'opacity'));
    'm': Result := (LocalLength < 7) or not (NameIs(AName, 7, 'marker-') or NameIs(AName, 7, 'mix-ble'));
  else
    Result := True;
  end;
end;

function SvgIsPlain(const ASvg: string): Boolean;
begin
  Result := False;
  var Place := PChar(ASvg);
  var Finish := Place + Length(ASvg);
  while Place < Finish do
  begin
    if Place^ <> '<' then
    begin
      Inc(Place);
      Continue;
    end;
    Inc(Place);
    if Place^ = '!' then
    begin
      { a DTD, CDATA }
      if (Place[1] <> '-') or (Place[2] <> '-') then
        Exit;
      Inc(Place, 3);
      while (Place < Finish) and not ((Place^ = '-') and (Place[1] = '-') and (Place[2] = '>')) do
        Inc(Place);
      Continue;
    end;
    if (Place^ = '?') or (Place^ = '/') then
    begin
      while (Place < Finish) and (Place^ <> '>') do
        Inc(Place);
      Continue;
    end;

    var Name := Place;
    while (Place < Finish) and not CharInSet(Place^, Blanks + ['/', '>']) do
    begin
      if Place^ = ':' then
        Name := Place + 1;
      Inc(Place);
    end;
    if not ElementIsPlain(Name, Place - Name) then
      Exit;

    while (Place < Finish) and (Place^ <> '>') do
    begin
      if CharInSet(Place^, Blanks + ['/']) then
      begin
        Inc(Place);
        Continue;
      end;
      Name := Place;
      while (Place < Finish) and not CharInSet(Place^, Blanks + ['=', '>']) do
        Inc(Place);
      var NameLength: Integer := Place - Name;
      while (Place < Finish) and not CharInSet(Place^, ['"', '''', '>']) do
        Inc(Place);
      if (Place >= Finish) or (Place^ = '>') then
        Break;
      var Quote := Place^;
      Inc(Place);
      var Value := Place;
      while (Place < Finish) and (Place^ <> Quote) do
        Inc(Place);
      if not AttributeIsPlain(Name, NameLength, Value, Place) then
        Exit;
      Inc(Place);
    end;
  end;
  Result := True;
end;
{$ENDREGION}

{$REGION 'numbers'}
function NumberText(AValue: Double): string;
begin
  if IsNan(AValue) or IsInfinite(AValue) then
    Exit('0');
  Result := Format('%.9g', [AValue], TFormatSettings.Invariant);
end;

{ one number at APlace, which moves behind it; the 'e' of '1em' is no exponent }
function ReadNumber(const AText: string; var APlace: Integer; out AValue: Double): Boolean;
begin
  AValue := 0;
  var Place := APlace;
  var Count := Length(AText);
  if (Place <= Count) and CharInSet(AText[Place], ['+', '-']) then
    Inc(Place);
  var Digits := 0;
  while (Place <= Count) and CharInSet(AText[Place], ['0'..'9']) do
  begin
    Inc(Place);
    Inc(Digits);
  end;
  if (Place <= Count) and (AText[Place] = '.') then
  begin
    Inc(Place);
    while (Place <= Count) and CharInSet(AText[Place], ['0'..'9']) do
    begin
      Inc(Place);
      Inc(Digits);
    end;
  end;
  if Digits = 0 then
    Exit(False);
  if (Place < Count) and CharInSet(AText[Place], ['e', 'E']) then
  begin
    var Power := Place + 1;
    if CharInSet(AText[Power], ['+', '-']) then
      Inc(Power);
    if (Power <= Count) and CharInSet(AText[Power], ['0'..'9']) then
    begin
      while (Power <= Count) and CharInSet(AText[Power], ['0'..'9']) do
        Inc(Power);
      Place := Power;
    end;
  end;
  var Digit := Copy(AText, APlace, Place - APlace);
  if Digit.StartsWith('+') then
    Delete(Digit, 1, 1);
  Result := TryStrToFloat(Digit, AValue, TFormatSettings.Invariant) and not IsNan(AValue) and not IsInfinite(AValue);
  if Result then
    APlace := Place;
end;

procedure SkipBlanks(const AText: string; var APlace: Integer; ACommas: Boolean = False);
begin
  while (APlace <= Length(AText)) and (CharInSet(AText[APlace], Blanks) or (ACommas and (AText[APlace] = ','))) do
    Inc(APlace);
end;

{ all the numbers of a list; a unit or anything else between them: nil }
function NumbersOf(const AText: string): TArray<Double>;
begin
  Result := nil;
  var Place := 1;
  SkipBlanks(AText, Place, True);
  while Place <= Length(AText) do
  begin
    var Value: Double;
    if not ReadNumber(AText, Place, Value) then
      Exit(nil);
    Result := Result + [Value];
    SkipBlanks(AText, Place, True);
  end;
end;

{ '.5' or '50%' }
function FractionOf(const AText: string; ADefault: Double): Double;
begin
  var Place := 1;
  var Value: Double;
  var Text := Trim(AText);
  if not ReadNumber(Text, Place, Value) then
    Exit(ADefault);
  if Copy(Text, Place, MaxInt) = '%' then
    Value := Value / 100
  else if Place <= Length(Text) then
    Exit(ADefault);
  Result := EnsureRange(Value, 0.0, 1.0);
end;
{$ENDREGION}

{$REGION 'TSvgMatrix'}
class function TSvgMatrix.Identity: TSvgMatrix;
begin
  Result := Move(0, 0);
end;

class function TSvgMatrix.Move(AX, AY: Double): TSvgMatrix;
begin
  Result.A := 1;
  Result.B := 0;
  Result.C := 0;
  Result.D := 1;
  Result.E := AX;
  Result.F := AY;
end;

function TSvgMatrix.Times(const AInner: TSvgMatrix): TSvgMatrix;
begin
  Result.A := A * AInner.A + C * AInner.B;
  Result.B := B * AInner.A + D * AInner.B;
  Result.C := A * AInner.C + C * AInner.D;
  Result.D := B * AInner.C + D * AInner.D;
  Result.E := A * AInner.E + C * AInner.F + E;
  Result.F := B * AInner.E + D * AInner.F + F;
end;

function TSvgMatrix.IsIdentity: Boolean;
begin
  Result := (A = 1) and (B = 0) and (C = 0) and (D = 1) and (E = 0) and (F = 0);
end;

function TSvgMatrix.Text: string;
begin
  Result := 'matrix(' + NumberText(A) + ' ' + NumberText(B) + ' ' + NumberText(C) + ' ' + NumberText(D) + ' ' +
    NumberText(E) + ' ' + NumberText(F) + ')';
end;

function Scaling(AX, AY: Double): TSvgMatrix;
begin
  Result := TSvgMatrix.Identity;
  Result.A := AX;
  Result.D := AY;
end;

{ of the attribute and of CSS (translate(4px, 10%) rotate(.5turn)). False: not known, and then none of it counts }
function ReadTransform(const AText: string; AWidth, AHeight: Double; out AMatrix: TSvgMatrix): Boolean;
begin
  AMatrix := TSvgMatrix.Identity;
  Result := False;
  var Place := 1;
  SkipBlanks(AText, Place, True);
  while Place <= Length(AText) do
  begin
    var Open := Pos('(', AText, Place);
    var Close := Pos(')', AText, Place);
    if (Open = 0) or (Close < Open) then
      Exit;
    var Name := LowerCase(Trim(Copy(AText, Place, Open - Place)));
    Place := Open + 1;
    var Values: array[0..5] of Double;
    var Count := 0;
    SkipBlanks(AText, Place, True);
    while Place < Close do
    begin
      if (Count > High(Values)) or not ReadNumber(AText, Place, Values[Count]) then
        Exit;
      var Units := '';
      while (Place < Close) and CharInSet(AText[Place], ['a'..'z', 'A'..'Z', '%']) do
      begin
        Units := Units + AText[Place];
        Inc(Place);
      end;
      case IndexText(Units, ['', 'px', 'deg', 'rad', 'grad', 'turn', '%', 'pt', 'mm', 'cm', 'in']) of
        0..2: ;
        3: Values[Count] := RadToDeg(Values[Count]);
        4: Values[Count] := Values[Count] * 0.9;
        5: Values[Count] := Values[Count] * 360;
        6: Values[Count] := Values[Count] / 100 * (if (Count = 0) and (Name <> 'translatey') then AWidth else AHeight);
        7: Values[Count] := Values[Count] * 96 / 72;
        8: Values[Count] := Values[Count] * 96 / 25.4;
        9: Values[Count] := Values[Count] * 96 / 2.54;
        10: Values[Count] := Values[Count] * 96;
      else
        Exit;
      end;
      Inc(Count);
      SkipBlanks(AText, Place, True);
    end;
    Place := Close + 1;
    SkipBlanks(AText, Place, True);

    var Step := TSvgMatrix.Identity;
    if (Name = 'matrix') and (Count = 6) then
    begin
      Step.A := Values[0];
      Step.B := Values[1];
      Step.C := Values[2];
      Step.D := Values[3];
      Step.E := Values[4];
      Step.F := Values[5];
    end
    else if (Name = 'translate') and (Count in [1, 2]) then
      Step := TSvgMatrix.Move(Values[0], if Count = 2 then Values[1] else 0)
    else if (Name = 'translatex') and (Count = 1) then
      Step := TSvgMatrix.Move(Values[0], 0)
    else if (Name = 'translatey') and (Count = 1) then
      Step := TSvgMatrix.Move(0, Values[0])
    else if (Name = 'scale') and (Count in [1, 2]) then
      Step := Scaling(Values[0], if Count = 2 then Values[1] else Values[0])
    else if (Name = 'scalex') and (Count = 1) then
      Step := Scaling(Values[0], 1)
    else if (Name = 'scaley') and (Count = 1) then
      Step := Scaling(1, Values[0])
    else if (Name = 'rotate') and (Count in [1, 3]) then
    begin
      Step.A := Cos(DegToRad(Values[0]));
      Step.B := Sin(DegToRad(Values[0]));
      Step.C := -Step.B;
      Step.D := Step.A;
      if Count = 3 then
        Step := TSvgMatrix.Move(Values[1], Values[2]).Times(Step).Times(TSvgMatrix.Move(-Values[1], -Values[2]));
    end
    else if ((Name = 'skewx') or (Name = 'skewy') or (Name = 'skew')) and (Count in [1, 2]) then
    begin
      if Name = 'skewy' then
        Step.B := Tan(DegToRad(Values[0]))
      else
        Step.C := Tan(DegToRad(Values[0]));
      if Count = 2 then
        Step.B := Tan(DegToRad(Values[1]));
    end
    else
      Exit;
    AMatrix := AMatrix.Times(Step);
  end;
  Result := True;
end;

{ the viewBox ABox laid into AWidth x AHeight as AKeeps (preserveAspectRatio) says }
function BoxMatrix(const ABox: TArray<Double>; AWidth, AHeight: Double; const AKeeps: string): TSvgMatrix;
begin
  var ScaleX := AWidth / ABox[2];
  var ScaleY := AHeight / ABox[3];
  var Keeps := AKeeps.ToLower.Trim;
  var MoveX: Double := 0;
  var MoveY: Double := 0;
  if not Keeps.StartsWith('none') then
  begin
    var Scale := if Keeps.EndsWith('slice') then Max(ScaleX, ScaleY) else Min(ScaleX, ScaleY);
    var ShareX := if Keeps.Contains('xmin') then 0.0 else if Keeps.Contains('xmax') then 1.0 else 0.5;
    var ShareY := if Keeps.Contains('ymin') then 0.0 else if Keeps.Contains('ymax') then 1.0 else 0.5;
    MoveX := (AWidth - ABox[2] * Scale) * ShareX;
    MoveY := (AHeight - ABox[3] * Scale) * ShareY;
    ScaleX := Scale;
    ScaleY := Scale;
  end;
  Result := TSvgMatrix.Move(MoveX, MoveY).Times(Scaling(ScaleX, ScaleY)).Times(TSvgMatrix.Move(-ABox[0], -ABox[1]));
end;

{ four numbers, the last two above zero; nil: none }
function BoxOf(ANode: TXmlDomNode): TArray<Double>;
begin
  Result := NumbersOf(ANode.GetAttr('viewBox'));
  if (Length(Result) <> 4) or (Result[2] <= 0) or (Result[3] <= 0) then
    Result := nil;
end;
{$ENDREGION}

{$REGION 'paths'}
procedure TSvgBounds.Clear;
begin
  Left := MaxDouble;
  Top := MaxDouble;
  Right := -MaxDouble;
  Bottom := -MaxDouble;
end;

function TSvgBounds.IsEmpty: Boolean;
begin
  Result := (Right < Left) or (Bottom < Top);
end;

procedure TSvgBounds.Add(AX, AY: Double);
begin
  Left := Min(Left, AX);
  Top := Min(Top, AY);
  Right := Max(Right, AX);
  Bottom := Max(Bottom, AY);
end;

function TSvgBounds.Moved(const AMatrix: TSvgMatrix): TSvgBounds;
begin
  Result.Clear;
  for var I := 0 to 3 do
  begin
    var X := if Odd(I) then Right else Left;
    var Y := if I >= 2 then Bottom else Top;
    Result.Add(AMatrix.A * X + AMatrix.C * Y + AMatrix.E, AMatrix.B * X + AMatrix.D * Y + AMatrix.F);
  end;
end;

type
  { the d of a path as curves }
  TSvgPathReader = record
    Curves: TArray<TSvgCurve>;
    Count: Integer;
    X, Y: Double;
    StartX, StartY: Double;
    Begins: Boolean;
    procedure Curve(AX1, AY1, AX2, AY2, AX3, AY3: Double);
    procedure Line(AX, AY: Double);
    procedure Arc(ARX, ARY, ATurn: Double; ALarge, ASweep: Boolean; AX, AY: Double);
    procedure Read(const AData: string);
  end;

procedure TSvgPathReader.Curve(AX1, AY1, AX2, AY2, AX3, AY3: Double);
begin
  if Count = Length(Curves) then
    SetLength(Curves, Max(16, Count * 2));
  Curves[Count].Begins := Begins;
  Curves[Count].X0 := X;
  Curves[Count].Y0 := Y;
  Curves[Count].X1 := AX1;
  Curves[Count].Y1 := AY1;
  Curves[Count].X2 := AX2;
  Curves[Count].Y2 := AY2;
  Curves[Count].X3 := AX3;
  Curves[Count].Y3 := AY3;
  Inc(Count);
  Begins := False;
  X := AX3;
  Y := AY3;
end;

procedure TSvgPathReader.Line(AX, AY: Double);
begin
  Curve(X + (AX - X) / 3, Y + (AY - Y) / 3, X + (AX - X) * 2 / 3, Y + (AY - Y) * 2 / 3, AX, AY);
end;

{ SVG 1.1, F.6: from the ends of an arc to its middle, and a curve for each quarter }
procedure TSvgPathReader.Arc(ARX, ARY, ATurn: Double; ALarge, ASweep: Boolean; AX, AY: Double);
begin
  var RX := Abs(ARX);
  var RY := Abs(ARY);
  if (RX = 0) or (RY = 0) or ((AX = X) and (AY = Y)) then
  begin
    Line(AX, AY);
    Exit;
  end;
  var CosTurn := Cos(DegToRad(ATurn));
  var SinTurn := Sin(DegToRad(ATurn));
  var HalfX := (X - AX) / 2;
  var HalfY := (Y - AY) / 2;
  var FromX := CosTurn * HalfX + SinTurn * HalfY;
  var FromY := CosTurn * HalfY - SinTurn * HalfX;
  var Excess := Sqr(FromX / RX) + Sqr(FromY / RY);
  if Excess > 1 then
  begin
    RX := RX * Sqrt(Excess);
    RY := RY * Sqrt(Excess);
  end;
  var Part := Sqr(RX * FromY) + Sqr(RY * FromX);
  var Factor := Sqrt(Max((Sqr(RX * RY) - Part) / Part, 0)) * (if ALarge = ASweep then -1 else 1);
  var MiddleX := Factor * RX * FromY / RY;
  var MiddleY := -Factor * RY * FromX / RX;
  var CenterX := CosTurn * MiddleX - SinTurn * MiddleY + (X + AX) / 2;
  var CenterY := SinTurn * MiddleX + CosTurn * MiddleY + (Y + AY) / 2;
  var Angle := ArcTan2((FromY - MiddleY) / RY, (FromX - MiddleX) / RX);
  var Sweep := ArcTan2((-FromY - MiddleY) / RY, (-FromX - MiddleX) / RX) - Angle;
  if ASweep and (Sweep < 0) then
    Sweep := Sweep + 2 * Pi
  else if not ASweep and (Sweep > 0) then
    Sweep := Sweep - 2 * Pi;

  var Steps := Max(Ceil(Abs(Sweep) / (Pi / 2) - 0.001), 1);
  var Step := Sweep / Steps;
  var Reach := 4 / 3 * Tan(Step / 4);
  for var I := 1 to Steps do
  begin
    var Next := Angle + Step;
    var Points: array[0..2, 0..1] of Double;
    Points[0, 0] := RX * (Cos(Angle) - Reach * Sin(Angle));
    Points[0, 1] := RY * (Sin(Angle) + Reach * Cos(Angle));
    Points[1, 0] := RX * (Cos(Next) + Reach * Sin(Next));
    Points[1, 1] := RY * (Sin(Next) - Reach * Cos(Next));
    Points[2, 0] := RX * Cos(Next);
    Points[2, 1] := RY * Sin(Next);
    for var J := 0 to 2 do
    begin
      var PointX := Points[J, 0];
      Points[J, 0] := CosTurn * PointX - SinTurn * Points[J, 1] + CenterX;
      Points[J, 1] := SinTurn * PointX + CosTurn * Points[J, 1] + CenterY;
    end;
    Curve(Points[0, 0], Points[0, 1], Points[1, 0], Points[1, 1], Points[2, 0], Points[2, 1]);
    Angle := Next;
  end;
end;

{ up to the first thing that is not right, as every reader of SVG }
procedure TSvgPathReader.Read(const AData: string);
const
  Letters = 'MLHVCSQTAZ';
  Needs: array[1..10] of Integer = (2, 2, 1, 1, 6, 4, 4, 2, 7, 0);
begin
  var Place := 1;
  var Command: Char := #0;
  { the last control point, for S and T }
  var LastX: Double := 0;
  var LastY: Double := 0;
  var Before: Char := #0;
  while True do
  begin
    SkipBlanks(AData, Place, True);
    if Place > Length(AData) then
      Exit;
    if CharInSet(AData[Place], ['a'..'z', 'A'..'Z']) then
    begin
      Command := AData[Place];
      Inc(Place);
    end
    else if CharInSet(Command, [#0, 'z', 'Z']) then
      Exit;
    var Upper := UpCase(Command);
    var Which := Pos(Upper, Letters);
    if Which = 0 then
      Exit;
    var Values: array[0..6] of Double;
    for var I := 0 to Needs[Which] - 1 do
    begin
      SkipBlanks(AData, Place, True);
      { the flags of an arc may stand together: 'a1 1 0 0110 10' }
      if (Upper = 'A') and (I in [3, 4]) and (Place <= Length(AData)) and CharInSet(AData[Place], ['0', '1']) then
      begin
        Values[I] := Ord(AData[Place]) - Ord('0');
        Inc(Place);
      end
      else if not ReadNumber(AData, Place, Values[I]) then
        Exit;
    end;
    if (Command <> Upper) and (Upper <> 'Z') then
      case Upper of
        'H': Values[0] := Values[0] + X;
        'V': Values[0] := Values[0] + Y;
        'A':
          begin
            Values[5] := Values[5] + X;
            Values[6] := Values[6] + Y;
          end;
      else
        for var I := 0 to Needs[Which] - 1 do
          Values[I] := Values[I] + (if Odd(I) then Y else X);
      end;

    var MirrorX := X;
    var MirrorY := Y;
    if ((Upper = 'S') and CharInSet(Before, ['C', 'S'])) or ((Upper = 'T') and CharInSet(Before, ['Q', 'T'])) then
    begin
      MirrorX := 2 * X - LastX;
      MirrorY := 2 * Y - LastY;
    end;
    case Upper of
      'M':
        begin
          X := Values[0];
          Y := Values[1];
          StartX := X;
          StartY := Y;
          Begins := True;
          Command := if Command = 'm' then 'l' else 'L';
        end;
      'L': Line(Values[0], Values[1]);
      'H': Line(Values[0], Y);
      'V': Line(X, Values[0]);
      'C':
        begin
          LastX := Values[2];
          LastY := Values[3];
          Curve(Values[0], Values[1], Values[2], Values[3], Values[4], Values[5]);
        end;
      'S':
        begin
          LastX := Values[0];
          LastY := Values[1];
          Curve(MirrorX, MirrorY, Values[0], Values[1], Values[2], Values[3]);
        end;
      'Q', 'T':
        begin
          LastX := if Upper = 'Q' then Values[0] else MirrorX;
          LastY := if Upper = 'Q' then Values[1] else MirrorY;
          var EndX := if Upper = 'Q' then Values[2] else Values[0];
          var EndY := if Upper = 'Q' then Values[3] else Values[1];
          Curve(X + (LastX - X) * 2 / 3, Y + (LastY - Y) * 2 / 3, EndX + (LastX - EndX) * 2 / 3, EndY + (LastY - EndY) * 2 / 3,
            EndX, EndY);
        end;
      'A': Arc(Values[0], Values[1], Values[2], Values[3] <> 0, Values[4] <> 0, Values[5], Values[6]);
      'Z':
        begin
          if (X <> StartX) or (Y <> StartY) then
            Line(StartX, StartY);
          Begins := True;
        end;
    end;
    Before := Upper;
  end;
end;
{$ENDREGION}

{$REGION 'the DTD'}
{ ARoom: what may still be added. An entity made of others, each of others again, would otherwise have no end }
procedure AppendExpanded(ATarget: TStringBuilder; const AText: string; AEntities: TDictionary<string, string>;
  ADepth: Integer; var ARoom: Integer);
begin
  var From := 1;
  while True do
  begin
    var Mark := Pos('&', AText, From);
    if Mark = 0 then
      Break;
    var Close := Mark + 1;
    while (Close <= Length(AText)) and not CharInSet(AText[Close], [';', '<', '&', ' ']) do
      Inc(Close);
    var Value: string;
    if (Close <= Length(AText)) and (AText[Close] = ';') and
      AEntities.TryGetValue(Copy(AText, Mark + 1, Close - Mark - 1), Value) then
    begin
      ATarget.Append(AText, From - 1, Mark - From);
      Dec(ARoom, Length(Value) + 1);
      if (ADepth < 8) and (ARoom > 0) then
        AppendExpanded(ATarget, Value, AEntities, ADepth + 1, ARoom);
      From := Close + 1;
    end
    else
    begin
      ATarget.Append(AText, From - 1, Mark - From + 1);
      From := Mark + 1;
    end;
  end;
  ATarget.Append(AText, From - 1, Length(AText) - From + 1);
end;

{ The text without its <!DOCTYPE>, the entities it defines (<!ENTITY name "value">) in place of their references.
  An entity that lives in a file (SYSTEM, PUBLIC) is not read. }
function WithoutDoctype(const AText: string): string;
begin
  Result := AText;
  var Start := AText.IndexOf('<!DOCTYPE');
  if Start < 0 then
    Exit;

  var Entities := autofree TDictionary<string, string>.Create;
  var Finish := Start + 9;
  var Inside := False;
  while (Finish < AText.Length) and (Inside or (AText.Chars[Finish] <> '>')) do
  begin
    var Letter := AText.Chars[Finish];
    if Letter = '[' then
      Inside := True
    else if Letter = ']' then
      Inside := False
    else if CharInSet(Letter, ['"', '''']) then
    begin
      Finish := AText.IndexOf(Letter, Finish + 1);
      if Finish < 0 then
        Exit;
    end
    else if Inside and (string.Compare(AText, Finish, '<!--', 0, 4) = 0) then
    begin
      Finish := AText.IndexOf('-->', Finish + 4);
      if Finish < 0 then
        Exit;
      Inc(Finish, 2);
    end
    else if Inside and (string.Compare(AText, Finish, '<!ENTITY', 0, 8) = 0) then
    begin
      var Place: Integer := Finish + 9;
      SkipBlanks(AText, Place);
      var NameAt := Place;
      while (Place <= Length(AText)) and not CharInSet(AText[Place], Blanks + ['>', '"', '''']) do
        Inc(Place);
      var Name := Copy(AText, NameAt, Place - NameAt);
      SkipBlanks(AText, Place);
      if (Place <= Length(AText)) and CharInSet(AText[Place], ['"', '''']) then
      begin
        var Close := Pos(AText[Place], AText, Place + 1);
        if Close = 0 then
          Exit;
        if not Entities.ContainsKey(Name) then
          Entities.Add(Name, Copy(AText, Place + 1, Close - Place - 1));
        Place := Close + 1;
      end;
      { Place counts from 1, Finish from 0: on the character after }
      Finish := Place - 2;
    end;
    Inc(Finish);
  end;

  var Rest := AText.Remove(Start, Min(Finish + 1, AText.Length) - Start);
  if Entities.Count = 0 then
    Exit(Rest);
  var Room := MaxEntityText;
  var Target := autofree TStringBuilder.Create;
  AppendExpanded(Target, Rest, Entities, 0, Room);
  Result := Target.ToString;
end;
{$ENDREGION}

{$REGION 'CSS text'}
{ behind what begins at APlace: a quoted text, or brackets and all in them }
function BehindGroup(const AText: string; APlace: Integer): Integer;
begin
  Result := APlace + 1;
  var First := AText[APlace];
  if CharInSet(First, ['"', '''']) then
  begin
    while (Result <= Length(AText)) and (AText[Result] <> First) do
      Inc(Result, if AText[Result] = '\' then 2 else 1);
    Inc(Result);
    Exit;
  end;

  { a url( without quotes may hold any letter }
  if (First = '(') and SameText(Copy(AText, APlace - 3, 3), 'url') then
  begin
    SkipBlanks(AText, Result);
    if (Result <= Length(AText)) and not CharInSet(AText[Result], ['"', '''']) then
    begin
      while (Result <= Length(AText)) and (AText[Result] <> ')') do
        Inc(Result);
      Inc(Result);
      Exit;
    end;
  end;

  var Open := 1;
  while (Result <= Length(AText)) and (Open > 0) do
    case AText[Result] of
      '"', '''': Result := BehindGroup(AText, Result);
      '(', '[', '{':
        begin
          Inc(Open);
          Inc(Result);
        end;
      ')', ']', '}':
        begin
          Dec(Open);
          Inc(Result);
        end;
    else
      Inc(Result);
    end;
end;

{ up to one of AMarks that is not quoted or in brackets, or the text's end }
function FindMark(const AText: string; APlace: Integer; const AMarks: TSysCharSet): Integer;
begin
  Result := APlace;
  while (Result <= Length(AText)) and not CharInSet(AText[Result], AMarks) do
    if CharInSet(AText[Result], ['"', '''', '(', '[', '{']) then
      Result := BehindGroup(AText, Result)
    else
      Inc(Result);
  Result := Min(Result, Length(AText) + 1);
end;

function WithoutComments(const AText: string): string;
begin
  if (Pos('/*', AText) = 0) and (Pos('<!--', AText) = 0) and (Pos('-->', AText) = 0) then
    Exit(AText);
  var Target := autofree TStringBuilder.Create;
  var Place := 1;
  while Place <= Length(AText) do
    if CharInSet(AText[Place], ['"', '''']) then
    begin
      var After := BehindGroup(AText, Place);
      Target.Append(Copy(AText, Place, After - Place));
      Place := After;
    end
    else if (AText[Place] = '/') and (Copy(AText, Place, 2) = '/*') then
    begin
      var Close := Pos('*/', AText, Place + 2);
      if Close = 0 then
        Break;
      Target.Append(' ');
      Place := Close + 2;
    end
    else if (AText[Place] = '<') and (Copy(AText, Place, 4) = '<!--') then
      Inc(Place, 4)
    else if (AText[Place] = '-') and (Copy(AText, Place, 3) = '-->') then
      Inc(Place, 3)
    else
    begin
      Target.Append(AText[Place]);
      Inc(Place);
    end;
  Result := Target.ToString;
end;

{ a name at APlace, its escapes (\31 0) resolved }
function ReadName(const AText: string; var APlace: Integer): string;
begin
  Result := '';
  while APlace <= Length(AText) do
    if CharInSet(AText[APlace], ['a'..'z', 'A'..'Z', '0'..'9', '-', '_']) or (AText[APlace] >= #$80) then
    begin
      Result := Result + AText[APlace];
      Inc(APlace);
    end
    else if (AText[APlace] = '\') and (APlace < Length(AText)) then
    begin
      Inc(APlace);
      var Digits := '';
      while (APlace <= Length(AText)) and (Length(Digits) < 6) and
        CharInSet(AText[APlace], ['0'..'9', 'a'..'f', 'A'..'F']) do
      begin
        Digits := Digits + AText[APlace];
        Inc(APlace);
      end;
      if Digits = '' then
      begin
        Result := Result + AText[APlace];
        Inc(APlace);
      end
      else
      begin
        var Code := StrToInt('$' + Digits);
        if (Code > 0) and (Code < $D800) then
          Result := Result + Char(Code);
        if (APlace <= Length(AText)) and CharInSet(AText[APlace], Blanks) then
          Inc(APlace);
      end;
    end
    else
      Exit;
end;

{ AWord in the blank separated AText }
function HasWord(const AText, AWord: string): Boolean;
begin
  var Place := Pos(AWord, AText);
  while Place > 0 do
  begin
    var After := Place + Length(AWord);
    if ((Place = 1) or CharInSet(AText[Place - 1], Blanks)) and ((After > Length(AText)) or CharInSet(AText[After], Blanks)) then
      Exit(True);
    Place := Pos(AWord, AText, Place + 1);
  end;
  Result := False;
end;

{ 'url(#a) green' - the name in it and what follows; '' : not of this document }
function LinkIn(const AValue: string; out ARest: string): string;
begin
  Result := '';
  ARest := '';
  if not AValue.StartsWith('url(', True) then
    Exit;
  var After := BehindGroup(AValue, 4);
  ARest := Trim(Copy(AValue, After, MaxInt));
  var Inner := Trim(Copy(AValue, 5, After - 6));
  if (Length(Inner) >= 2) and CharInSet(Inner[1], ['"', '''']) then
    Inner := Trim(Copy(Inner, 2, Length(Inner) - 2));
  if Inner.StartsWith('#') then
    Result := Copy(Inner, 2, MaxInt);
end;
{$ENDREGION}

{$REGION 'TSvgRewriter: the document'}
constructor TSvgRewriter.Create;
begin
  inherited Create;
  FDocument := TXmlDomDocument.Create;
  FOut := TStringBuilder.Create;
  FIds := TDictionary<string, TXmlDomNode>.Create;
  FNamespaces := TDictionary<string, string>.Create;
  FRules := TObjectList<TSvgRule>.Create;
  FIndex := TObjectDictionary<string, TList<TSvgRule>>.Create([doOwnsValues]);
  FMissing := TList<string>.Create;
  FMaskClips := TDictionary<TXmlDomNode, string>.Create;
  FUses := TList<TXmlDomNode>.Create;
  FAttributeNames := TDictionary<string, TSvgProperty>.Create;
  for var Prop := Succ(spNone) to High(TSvgProperty) do
    FAttributeNames.Add(PropertyNames[Prop], Prop);
  FRootFontSize := 16;
end;

destructor TSvgRewriter.Destroy;
begin
  FColors.Free;
  FAttributeNames.Free;
  FUses.Free;
  FMaskClips.Free;
  FMissing.Free;
  FIndex.Free;
  FRules.Free;
  FNamespaces.Free;
  FIds.Free;
  FOut.Free;
  FDocument.Free;
  inherited;
end;

procedure TSvgRewriter.Missing(const AName: string);
begin
  if not FMissing.Contains(AName) then
    FMissing.Add(AName);
end;

{ no more copies are made }
function TSvgRewriter.Full: Boolean;
begin
  Result := (FCopies > MaxCopies) or (FOut.Length > MaxLength);
end;

{ 'rect'; '' : not an element, or of another program }
function TSvgRewriter.KindOf(ANode: TXmlDomNode): string;
begin
  if ANode.Kind <> dkElement then
    Exit('');
  Result := ANode.Name;
  var Colon := Pos(':', Result);
  if Colon = 0 then
    Exit;
  var Prefix := Copy(Result, 1, Colon - 1);
  Result := Copy(Result, Colon + 1, MaxInt);
  var Uri: string;
  if FNamespaces.TryGetValue(Prefix, Uri) then
  begin
    if Uri <> SvgNamespace then
      Result := '';
  end
  else if Prefix <> 'svg' then
    Result := '';
end;

{ href, or xlink:href whatever its prefix is and whether it is declared }
function TSvgRewriter.LinkOf(ANode: TXmlDomNode): string;
begin
  Result := '';
  for var I := 0 to ANode.AttrCount - 1 do
  begin
    var Name := ANode.AttrNames[I];
    if Name = 'href' then
      Exit(Trim(ANode.AttrValues[I]));
    if Name.EndsWith(':href') then
    begin
      var Uri: string;
      if not FNamespaces.TryGetValue(Copy(Name, 1, Length(Name) - 5), Uri) or (Uri = LinkNamespace) then
        Result := Trim(ANode.AttrValues[I]);
    end;
  end;
end;

function TSvgRewriter.TargetOf(const ALink: string): TXmlDomNode;
begin
  if not ALink.StartsWith('#') or not FIds.TryGetValue(Copy(ALink, 2, MaxInt), Result) then
    Result := nil;
end;

{ the ids, the namespaces and the style sheets }
procedure TSvgRewriter.Collect(ANode: TXmlDomNode; ASheet: TStringBuilder);
begin
  { in the order of the document, without recursion: nothing has bounded its depth yet }
  var Node := ANode;
  while Node <> nil do
  begin
    if Node.Kind = dkElement then
    begin
      for var I := 0 to Node.AttrCount - 1 do
      begin
        var Name := Node.AttrNames[I];
        if (Name = 'id') and not FIds.ContainsKey(Node.AttrValues[I]) then
          FIds.Add(Node.AttrValues[I], Node)
        else if Name.StartsWith('xmlns:') and not FNamespaces.ContainsKey(Copy(Name, 7, MaxInt)) then
          FNamespaces.Add(Copy(Name, 7, MaxInt), Trim(Node.AttrValues[I]));
      end;

      if KindOf(Node) = 'style' then
      begin
        var Kind := Trim(Node.GetAttr('type')).ToLower;
        var Media := Trim(Node.GetAttr('media')).ToLower;
        if ((Kind = '') or (Kind = 'text/css')) and ((Media = '') or (Media = 'all') or (Media = 'screen')) then
          ASheet.Append(XmlStringValue(Node)).Append(#10);
      end;
    end;

    if Node.FirstChild <> nil then
      Node := Node.FirstChild
    else
    begin
      while (Node <> ANode) and (Node.Next = nil) do
        Node := Node.Parent;
      if Node = ANode then
        Break;
      Node := Node.Next;
    end;
  end;
end;

{ the style of the element around ANode }
function TSvgRewriter.StyleAt(ANode: TXmlDomNode): TSvgStyle;
begin
  var Chain: TArray<TXmlDomNode> := nil;
  var Node := ANode.Parent;
  while (Node <> nil) and (Node.Kind = dkElement) do
  begin
    Chain := Chain + [Node];
    Node := Node.Parent;
  end;

  Result := Default(TSvgStyle);
  Result.Color := '#000000';
  Result.ColorAlpha := 1;
  Result.Fill := '#000000';
  Result.Stroke := 'none';
  Result.FillAlpha := 1;
  Result.StrokeAlpha := 1;
  Result.FillOpacity := 1;
  Result.StrokeOpacity := 1;
  Result.Font.Size := 16;
  Result.Font.Weight := 400;
  Result.StrokeWidth := 1;
  Result.Width := FViewWidth;
  Result.Height := FViewHeight;
  for var I := High(Chain) downto 0 do
  begin
    var Declared: TSvgDeclared;
    Result := Compute(Chain[I], Result, Declared);
  end;
  { it stands alone: nothing around it has been written }
  Result.WrittenFill := '#000000';
  Result.WrittenStroke := 'none';
  Result.WrittenFillOpacity := 1;
  Result.WrittenStrokeOpacity := 1;
end;

{ the gradients and clip paths of the whole document, wherever they are: a <symbol>'s are not in a place that is drawn }
procedure TSvgRewriter.WriteResources(ANode: TXmlDomNode);
begin
  var Node := ANode;
  while Node <> nil do
  begin
    var Kind := KindOf(Node);
    if (Kind = 'linearGradient') or (Kind = 'radialGradient') then
      WriteGradient(Node, Kind)
    else if Kind = 'clipPath' then
      WriteClip(Node)
    else if Kind = 'mask' then
      WriteMask(Node);

    if Node.FirstChild <> nil then
      Node := Node.FirstChild
    else
    begin
      while (Node <> ANode) and (Node.Next = nil) do
        Node := Node.Parent;
      if Node = ANode then
        Break;
      Node := Node.Next;
    end;
  end;
end;

function TSvgRewriter.Rewrite(const AText: string; AWidth, AHeight: Double): Boolean;
begin
  if not FDocument.Parse(WithoutDoctype(AText)) then
    Exit(False);
  var Root := FDocument.DocumentElement;
  if Root = nil then
    Exit(False);

  var Sheet := autofree TStringBuilder.Create;
  Collect(Root, Sheet);
  if KindOf(Root) <> 'svg' then
    Exit(False);
  if Sheet.Length > 0 then
    ReadSheet(WithoutComments(Sheet.ToString));

  var Outer := StyleAt(Root);
  var Declared: TSvgDeclared;
  var Style := Compute(Root, Outer, Declared);
  FRootFontSize := Style.Font.Size;
  var Box := BoxOf(Root);
  { its own size; a percentage is of what it is drawn into, and that is not a size }
  Outer.Width := 0;
  Outer.Height := 0;
  Outer.Font.Size := Style.Font.Size;
  var Width := LengthOf(Declared[spWidth], Outer, saWidth, 0);
  var Height := LengthOf(Declared[spHeight], Outer, saHeight, 0);
  if Box <> nil then
  begin
    Style.Width := Box[2];
    Style.Height := Box[3];
  end
  else
  begin
    Style.Width := if Width > 0 then Width else AWidth;
    Style.Height := if Height > 0 then Height else AHeight;
  end;
  FViewWidth := Style.Width;
  FViewHeight := Style.Height;

  FOut.Append('<svg xmlns="').Append(SvgNamespace).Append('" xmlns:xlink="').Append(LinkNamespace).Append('"');
  if Width > 0 then
    Attribute('width', Width);
  if Height > 0 then
    Attribute('height', Height);
  if Box <> nil then
    Attribute('viewBox', NumberText(Box[0]) + ' ' + NumberText(Box[1]) + ' ' + NumberText(Box[2]) + ' ' + NumberText(Box[3]));
  if Root.AttrIndex('preserveAspectRatio') >= 0 then
    Attribute('preserveAspectRatio', Root.GetAttr('preserveAspectRatio'));
  WriteStyle(Declared, Style, TransformOf(Declared, Style));
  FOut.Append('><defs>');
  WriteResources(Root);
  FOut.Append('</defs>');
  if Trim(Declared[spDisplay]) <> 'none' then
    WriteChildren(Root, Style);
  FOut.Append('</svg>');
  Result := True;
end;
{$ENDREGION}

{$REGION 'TSvgRewriter: CSS'}
procedure TSvgRewriter.ReadSheet(const AText: string);
begin
  var Place := 1;
  while True do
  begin
    SkipBlanks(AText, Place);
    if Place > Length(AText) then
      Break;
    if AText[Place] = '@' then
    begin
      { @media, @font-face, @import: up to its block's end or its ';' }
      while (Place <= Length(AText)) and not CharInSet(AText[Place], [';', '{']) do
        Place := if CharInSet(AText[Place], ['"', '''', '(']) then BehindGroup(AText, Place) else Place + 1;
      if Place > Length(AText) then
        Break;
      Place := if AText[Place] = '{' then BehindGroup(AText, Place) else Place + 1;
      Continue;
    end;

    var Open := Place;
    while (Open <= Length(AText)) and (AText[Open] <> '{') do
      Open := if CharInSet(AText[Open], ['"', '''', '(', '[']) then BehindGroup(AText, Open) else Open + 1;
    if Open > Length(AText) then
      Break;
    var After := BehindGroup(AText, Open);
    var BodyLength := After - Open - 2;
    if (After > Length(AText) + 1) or (AText[After - 1] <> '}') then
      BodyLength := MaxInt;
    var Declarations := ReadDeclarations(Copy(AText, Open + 1, BodyLength));
    if Declarations <> nil then
    begin
      var Selectors := Copy(AText, Place, Open - Place);
      var From := 1;
      while From <= Length(Selectors) do
      begin
        var Comma := FindMark(Selectors, From, [',']);
        AddRule(Trim(Copy(Selectors, From, Comma - From)), Declarations);
        From := Comma + 1;
      end;
    end;
    Place := After;
  end;
end;

{ AText: 'fill: red; stroke: none !important', without comments }
function TSvgRewriter.ReadDeclarations(const AText: string): TArray<TSvgDeclaration>;
begin
  Result := nil;
  var Place := 1;
  while Place <= Length(AText) do
  begin
    var Finish := FindMark(AText, Place, [';']);
    var Part := Copy(AText, Place, Finish - Place);
    Place := Finish + 1;
    var Colon := Pos(':', Part);
    if Colon = 0 then
      Continue;

    var Declaration := Default(TSvgDeclaration);
    var Name := Trim(Copy(Part, 1, Colon - 1));
    Declaration.Value := Trim(Copy(Part, Colon + 1, MaxInt));
    var Mark := Declaration.Value.LastIndexOf('!');
    if (Mark >= 0) and SameText(Trim(Declaration.Value.Substring(Mark + 1)), 'important') then
    begin
      Declaration.Important := True;
      Declaration.Value := Trim(Declaration.Value.Substring(0, Mark));
    end;
    if Declaration.Value = '' then
      Continue;
    if Name.StartsWith('--') then
      Declaration.Name := Name
    else if not FAttributeNames.TryGetValue(LowerCase(Name), Declaration.Prop) then
      Continue;
    Result := Result + [Declaration];
  end;
end;

procedure TSvgRewriter.AddRule(const ASelector: string; const ADeclarations: TArray<TSvgDeclaration>);

  { :hover and its like: nothing is under a pointer in a picture }
  function NeverTrue(const AName: string): Boolean;
  begin
    Result := MatchText(AName, ['hover', 'active', 'focus', 'focus-visible', 'focus-within', 'visited', 'target', 'link',
      'before', 'after', 'selection']);
  end;

begin
  var Parts: TArray<TSvgCompound> := nil;
  var Specificity := 0;
  var Place := 1;
  var Combinator: Char := ' ';
  while Place <= Length(ASelector) do
  begin
    var Part := Default(TSvgCompound);
    Part.Combinator := Combinator;
    var Start := Place;
    while (Place <= Length(ASelector)) and not CharInSet(ASelector[Place], Blanks + ['>']) do
    begin
      var Before := Place;
      case ASelector[Place] of
        '*': Inc(Place);
        '.':
          begin
            Inc(Place);
            Part.Classes := Part.Classes + [ReadName(ASelector, Place)];
            if Part.Classes[High(Part.Classes)] = '' then
              Place := Before;
            Inc(Specificity, 1000);
          end;
        '#':
          begin
            Inc(Place);
            Part.Id := ReadName(ASelector, Place);
            Inc(Specificity, 1000000);
          end;
        '[':
          begin
            var After := BehindGroup(ASelector, Place);
            var Inner := Trim(Copy(ASelector, Place + 1, After - Place - 2));
            var Test := Default(TSvgAttributeTest);
            var Equals := Pos('=', Inner);
            if Equals = 0 then
              Test.Name := Inner
            else
            begin
              Test.Kind := '=';
              Test.Name := Trim(Copy(Inner, 1, Equals - 1));
              if (Test.Name <> '') and CharInSet(Test.Name[Length(Test.Name)], ['~', '^', '$', '*']) then
              begin
                Test.Kind := Test.Name[Length(Test.Name)];
                Test.Name := Trim(Copy(Test.Name, 1, Length(Test.Name) - 1));
              end;
              Test.Value := Trim(Copy(Inner, Equals + 1, MaxInt)).DeQuotedString('"').DeQuotedString('''');
            end;
            Part.Tests := Part.Tests + [Test];
            Place := After;
            Inc(Specificity, 1000);
          end;
        ':':
          begin
            while (Place <= Length(ASelector)) and (ASelector[Place] = ':') do
              Inc(Place);
            var Name := LowerCase(ReadName(ASelector, Place));
            if NeverTrue(Name) then
              Exit;
            if (Name <> 'root') or ((Place <= Length(ASelector)) and (ASelector[Place] = '(')) then
            begin
              Missing('style');
              Exit;
            end;
            Part.IsRoot := True;
            Inc(Specificity, 1000);
          end;
      else
        Part.Tag := ReadName(ASelector, Place);
        Inc(Specificity);
      end;
      { '+', '~', and whatever else is not known }
      if Place = Before then
      begin
        Missing('style');
        Exit;
      end;
    end;
    if Place = Start then
    begin
      Missing('style');
      Exit;
    end;
    Parts := Parts + [Part];

    Combinator := ' ';
    SkipBlanks(ASelector, Place);
    if (Place <= Length(ASelector)) and (ASelector[Place] = '>') then
    begin
      Combinator := '>';
      Inc(Place);
      SkipBlanks(ASelector, Place);
      if Place > Length(ASelector) then
        Exit;
    end;
  end;
  if Parts = nil then
    Exit;

  var Rule := TSvgRule.Create;
  Rule.Parts := Parts;
  Rule.Specificity := Specificity;
  Rule.Order := FRules.Count;
  Rule.Declarations := ADeclarations;
  FRules.Add(Rule);

  { under what its last part has: an element looks at a few rules, not at all }
  var Last := Parts[High(Parts)];
  var Key := if Last.Id <> '' then '#' + Last.Id else if Last.Classes <> nil then '.' + Last.Classes[0] else
    if Last.Tag <> '' then Last.Tag else '*';
  var Rules: TList<TSvgRule>;
  if not FIndex.TryGetValue(Key, Rules) then
  begin
    Rules := TList<TSvgRule>.Create;
    FIndex.Add(Key, Rules);
  end;
  Rules.Add(Rule);
end;

function TSvgRewriter.Matches(ANode: TXmlDomNode; ARule: TSvgRule; APart: Integer): Boolean;
begin
  Result := False;
  var Part := ARule.Parts[APart];
  if (Part.Tag <> '') and (KindOf(ANode) <> Part.Tag) then
    Exit;
  if (Part.Id <> '') and (ANode.GetAttr('id') <> Part.Id) then
    Exit;
  if Part.IsRoot and (ANode.Parent <> nil) and (ANode.Parent.Kind = dkElement) then
    Exit;
  if Part.Classes <> nil then
  begin
    var Words := ANode.GetAttr('class');
    for var Name in Part.Classes do
      if not HasWord(Words, Name) then
        Exit;
  end;
  for var Test in Part.Tests do
  begin
    if ANode.AttrIndex(Test.Name) < 0 then
      Exit;
    var Value := ANode.GetAttr(Test.Name);
    var Fits := case Test.Kind of
      '=': Value = Test.Value;
      '~': HasWord(Value, Test.Value);
      '^': Value.StartsWith(Test.Value);
      '$': Value.EndsWith(Test.Value);
      '*': Value.Contains(Test.Value);
    else
      True;
    if not Fits then
      Exit;
  end;
  if APart = 0 then
    Exit(True);

  var Outer := ANode.Parent;
  while (Outer <> nil) and (Outer.Kind = dkElement) do
  begin
    if Matches(Outer, ARule, APart - 1) then
      Exit(True);
    if Part.Combinator = '>' then
      Exit;
    Outer := Outer.Parent;
  end;
end;

{ the weakest first }
function TSvgRewriter.RulesFor(ANode: TXmlDomNode): TArray<TSvgRule>;
var
  Found: TArray<TSvgRule>;

  procedure Look(const AKey: string);
  begin
    var Rules: TList<TSvgRule>;
    if FIndex.TryGetValue(AKey, Rules) then
      for var Rule in Rules do
        if Matches(ANode, Rule, High(Rule.Parts)) then
        begin
          var Place := Length(Found);
          while (Place > 0) and ((Found[Place - 1].Specificity > Rule.Specificity) or
            ((Found[Place - 1].Specificity = Rule.Specificity) and (Found[Place - 1].Order > Rule.Order))) do
            Dec(Place);
          { a class written twice is looked at twice }
          if (Place = 0) or (Found[Place - 1] <> Rule) then
            Insert(Rule, Found, Place);
        end;
  end;

begin
  Found := nil;
  if FRules.Count > 0 then
  begin
    Look('*');
    Look(KindOf(ANode));
    var Id := ANode.GetAttr('id');
    if Id <> '' then
      Look('#' + Id);
    for var Name in ANode.GetAttr('class').Split([' ', #9, #10, #13], TStringSplitOptions.ExcludeEmpty) do
      Look('.' + Name);
  end;
  Result := Found;
end;

{ var(--name, otherwise) with the variables of the element. False: the declaration does not count }
function TSvgRewriter.Substitute(const AValue: string; const AVariables: TArray<TSvgVariable>; ADepth: Integer;
  out AResult: string): Boolean;
begin
  AResult := AValue;
  Result := True;
  var Place := AResult.ToLower.IndexOf('var(') + 1;
  while Place > 0 do
  begin
    if (ADepth > 8) or (Length(AResult) > 4096) then
      Exit(False);
    var After := BehindGroup(AResult, Place + 3);
    var Inner := Copy(AResult, Place + 4, After - Place - 5);
    var Comma := Pos(',', Inner);
    var Name := Trim(if Comma > 0 then Copy(Inner, 1, Comma - 1) else Inner);

    var Value := '';
    Result := False;
    for var Variable in AVariables do
      if Variable.Name = Name then
        Result := Substitute(Variable.Value, AVariables, ADepth + 1, Value);
    if not Result and (Comma > 0) then
      Result := Substitute(Trim(Copy(Inner, Comma + 1, MaxInt)), AVariables, ADepth + 1, Value);
    if not Result then
      Exit;
    AResult := Copy(AResult, 1, Place - 1) + Value + Copy(AResult, After, MaxInt);
    Place := AResult.ToLower.IndexOf('var(', Place - 1 + Length(Value)) + 1;
  end;
end;
{$ENDREGION}

{$REGION 'TSvgRewriter: values'}
{ '#rrggbb', or 'currentColor' }
function TSvgRewriter.ReadColor(const AValue: string; out AColor: string; out AAlpha: Double): Boolean;

  function Hex(AShare: Double): string;
  begin
    Result := IntToHex(Round(EnsureRange(AShare, 0.0, 1.0) * 255), 2).ToLower;
  end;

  { the numbers of rgb() and hsl(), a percentage as its share of AWhole }
  function Parts(const AText: string; out AValues: array of Double; out APercent: array of Boolean): Integer;
  begin
    Result := 0;
    var Place := 1;
    while True do
    begin
      while (Place <= Length(AText)) and CharInSet(AText[Place], Blanks + [',', '/']) do
        Inc(Place);
      if Place > Length(AText) then
        Exit;
      if (Result > High(AValues)) or not ReadNumber(AText, Place, AValues[Result]) then
        Exit(0);
      APercent[Result] := (Place <= Length(AText)) and (AText[Place] = '%');
      if APercent[Result] then
        Inc(Place)
      else if SameText(Copy(AText, Place, 3), 'deg') then
        Inc(Place, 3)
      else if SameText(Copy(AText, Place, 4), 'turn') then
      begin
        AValues[Result] := AValues[Result] * 360;
        Inc(Place, 4);
      end;
      Inc(Result);
    end;
  end;

begin
  AColor := '';
  AAlpha := 1;
  Result := False;
  var Text := LowerCase(Trim(AValue));
  if Text = '' then
    Exit;

  if Text[1] = '#' then
  begin
    Delete(Text, 1, 1);
    for var I := 1 to Length(Text) do
      if not CharInSet(Text[I], ['0'..'9', 'a'..'f']) then
        Exit;
    if Length(Text) in [3, 4] then
    begin
      var Doubled := '';
      for var I := 1 to Length(Text) do
        Doubled := Doubled + Text[I] + Text[I];
      Text := Doubled;
    end;
    if (Length(Text) <> 6) and (Length(Text) <> 8) then
      Exit;
    AColor := '#' + Copy(Text, 1, 6);
    if Length(Text) = 8 then
      AAlpha := StrToInt('$' + Copy(Text, 7, 2)) / 255;
    Exit(True);
  end;

  if Text = 'currentcolor' then
  begin
    AColor := 'currentColor';
    Exit(True);
  end;
  if Text = 'transparent' then
  begin
    AColor := '#000000';
    AAlpha := 0;
    Exit(True);
  end;

  var Open := Pos('(', Text);
  if Open > 0 then
  begin
    if Text[Length(Text)] <> ')' then
      Exit;
    var Name := Trim(Copy(Text, 1, Open - 1));
    var Values: array[0..3] of Double;
    var Percents: array[0..3] of Boolean;
    var Count := Parts(Copy(Text, Open + 1, Length(Text) - Open - 1), Values, Percents);
    if (Count <> 3) and (Count <> 4) then
      Exit;
    if Count = 4 then
      AAlpha := EnsureRange(if Percents[3] then Values[3] / 100 else Values[3], 0.0, 1.0);
    if (Name = 'rgb') or (Name = 'rgba') then
    begin
      AColor := '#';
      for var I := 0 to 2 do
        AColor := AColor + Hex(Values[I] / (if Percents[I] then 100 else 255));
      Exit(True);
    end;
    if (Name = 'hsl') or (Name = 'hsla') then
    begin
      var Hue := Values[0] / 360 - Floor(Values[0] / 360);
      var Saturation := EnsureRange(Values[1] / 100, 0.0, 1.0);
      var Light := EnsureRange(Values[2] / 100, 0.0, 1.0);
      AColor := '#';
      for var I := 0 to 2 do
      begin
        var Step := Frac(Hue + (case I of 0: 0.0; 1: 8 / 12; else 4 / 12)) * 12;
        AColor := AColor + Hex(Light - Saturation * Min(Light, 1 - Light) * EnsureRange(Min(Step - 3, 9 - Step), -1.0, 1.0));
      end;
      Exit(True);
    end;
    Exit;
  end;

  if FColors = nil then
  begin
    FColors := TDictionary<string, string>.Create;
    for var Pair in ColorNames.Split([' '], TStringSplitOptions.ExcludeEmpty) do
      FColors.Add(Copy(Pair, 1, Pos('=', Pair) - 1), '#' + Copy(Pair, Pos('=', Pair) + 1, 6));
  end;
  Result := FColors.TryGetValue(Text, AColor);
end;

{ 'none', 'url(#id) red', or a colour }
function TSvgRewriter.ReadPaint(const AValue: string; out APaint: string; out AAlpha: Double): Boolean;
begin
  AAlpha := 1;
  var Value := Trim(AValue);
  if SameText(Value, 'none') or SameText(Value, 'context-fill') or SameText(Value, 'context-stroke') then
  begin
    APaint := 'none';
    Exit(True);
  end;
  if not Value.StartsWith('url(', True) then
    Exit(ReadColor(Value, APaint, AAlpha));

  var Rest: string;
  var Target := TargetOf('#' + LinkIn(Value, Rest));
  if (Target <> nil) and MatchStr(KindOf(Target), ['linearGradient', 'radialGradient', 'pattern']) then
  begin
    APaint := 'url(#' + Target.GetAttr('id') + ')';
    Exit(True);
  end;
  { nothing it points at: the colour behind it, or no paint }
  if (Rest = '') or not ReadPaint(Rest, APaint, AAlpha) then
    APaint := 'none';
  Result := True;
end;

{ in the units of the drawing }
function TSvgRewriter.LengthOf(const AValue: string; const AStyle: TSvgStyle; AAxis: TSvgAxis; ADefault: Double): Double;
begin
  var Text := Trim(AValue);
  var Place := 1;
  if not ReadNumber(Text, Place, Result) then
    Exit(ADefault);
  if Place > Length(Text) then
    Exit;
  var Whole := case AAxis of
    saWidth: AStyle.Width;
    saHeight: AStyle.Height;
  else
    Sqrt((Sqr(AStyle.Width) + Sqr(AStyle.Height)) / 2);
  var Unity: Double := case IndexText(Copy(Text, Place, MaxInt), ['px', 'pt', 'pc', 'mm', 'cm', 'in', 'q', 'em', 'rem', 'ex', 'ch',
    '%', 'vw', 'vh']) of
    0: 1;
    1: 96 / 72;
    2: 16;
    3: 96 / 25.4;
    4: 96 / 2.54;
    5: 96;
    6: 96 / 101.6;
    7: AStyle.Font.Size;
    8: FRootFontSize;
    9, 10: AStyle.Font.Size / 2;
    11: Whole / 100;
    12: FViewWidth / 100;
    13: FViewHeight / 100;
  else
    NaN;
  if IsNan(Unity) then
    Result := ADefault
  else
    Result := Result * Unity;
end;

{ one that is not valid does not count: what is weaker stays }
function TSvgRewriter.IsValid(AProperty: TSvgProperty; const AValue: string): Boolean;
begin
  var Color: string;
  var Alpha: Double;
  if AProperty in ColorProperties then
    Exit(ReadColor(AValue, Color, Alpha));
  if AProperty in PaintProperties then
    Exit(ReadPaint(AValue, Color, Alpha));
  if AProperty in FractionProperties then
    Exit(not IsNan(FractionOf(AValue, NaN)));
  if AProperty in LengthProperties then
  begin
    var Probe := Default(TSvgStyle);
    Exit(not IsNan(LengthOf(AValue, Probe, saBoth, NaN)) or (SameText(Trim(AValue), 'auto')));
  end;
  Result := True;
end;

procedure TSvgRewriter.Take(var ADeclared: TSvgDeclared; AProperty: TSvgProperty; const AValue: string);
const
  { of those that are handed on: what 'initial' means }
  Initials: array[spColor..spStrokeDashOffset] of string = ('black', 'black', '1', 'nonzero', 'none', '1', '1', 'butt',
    'miter', '4', 'none', '0');
begin
  var Value := Trim(AValue);
  if AProperty = spMarker then
  begin
    Take(ADeclared, spMarkerStart, Value);
    Take(ADeclared, spMarkerMid, Value);
    Take(ADeclared, spMarkerEnd, Value);
    Exit;
  end;
  case IndexText(Value, ['inherit', 'unset', 'revert', 'initial']) of
    0..2: ADeclared[AProperty] := '';
    3: ADeclared[AProperty] := if AProperty in [Low(Initials)..High(Initials)] then Initials[AProperty] else '';
  else
    if IsValid(AProperty, Value) then
      ADeclared[AProperty] := Value;
  end;
end;

function TSvgRewriter.Compute(ANode: TXmlDomNode; const AOuter: TSvgStyle; out ADeclared: TSvgDeclared): TSvgStyle;
var
  All: TArray<TSvgDeclaration>;

  procedure Gather(AImportant: Boolean; const AFrom: TArray<TSvgDeclaration>);
  begin
    for var Declaration in AFrom do
      if Declaration.Important = AImportant then
        All := All + [Declaration];
  end;

begin
  Result := AOuter;
  ADeclared := Default(TSvgDeclared);

  { attributes < rules < style="" < !important in rules < !important in style="" }
  All := nil;
  var InStyle: TArray<TSvgDeclaration> := nil;
  for var I := 0 to ANode.AttrCount - 1 do
  begin
    var Name := ANode.AttrNames[I];
    var Declaration := Default(TSvgDeclaration);
    if Name = 'style' then
      InStyle := ReadDeclarations(WithoutComments(ANode.AttrValues[I]))
    else if FAttributeNames.TryGetValue(Name, Declaration.Prop) and not (Declaration.Prop in [spFont, spMarker]) then
    begin
      Declaration.Value := ANode.AttrValues[I];
      All := All + [Declaration];
    end
    else if Name = 'xml:space' then
      Result.KeepsSpace := Trim(ANode.AttrValues[I]) = 'preserve';
  end;
  var Rules := RulesFor(ANode);
  for var Rule in Rules do
    Gather(False, Rule.Declarations);
  Gather(False, InStyle);
  for var Rule in Rules do
    Gather(True, Rule.Declarations);
  Gather(True, InStyle);

  { the variables first: a rule may use one that a stronger rule sets }
  var Own := False;
  for var Declaration in All do
    if Declaration.Name <> '' then
    begin
      if not Own then
        Result.Variables := Copy(Result.Variables);
      Own := True;
      var Place := High(Result.Variables);
      while (Place >= 0) and (Result.Variables[Place].Name <> Declaration.Name) do
        Dec(Place);
      if Place < 0 then
      begin
        SetLength(Result.Variables, Length(Result.Variables) + 1);
        Place := High(Result.Variables);
        Result.Variables[Place].Name := Declaration.Name;
      end;
      Result.Variables[Place].Value := Declaration.Value;
    end;
  for var Declaration in All do
    if Declaration.Prop <> spNone then
    begin
      var Value := Declaration.Value;
      if (Pos('(', Value) > 0) and not Substitute(Declaration.Value, Result.Variables, 0, Value) then
        ADeclared[Declaration.Prop] := ''
      else if Declaration.Prop = spFont then
      begin
        Take(ADeclared, spFont, Value);
        { the shorthand sets them all: those before it are gone }
        for var Prop := spFontFamily to spFontStyle do
          ADeclared[Prop] := '';
      end
      else
        Take(ADeclared, Declaration.Prop, Value);
    end;

  ReadFont(Result, AOuter, ADeclared);
  var Color: string;
  var Alpha: Double;
  if (ADeclared[spColor] <> '') and ReadColor(ADeclared[spColor], Color, Alpha) and (Color <> 'currentColor') then
  begin
    Result.Color := Color;
    Result.ColorAlpha := Alpha;
  end;
  if ADeclared[spFill] <> '' then
    ReadPaint(ADeclared[spFill], Result.Fill, Result.FillAlpha);
  if ADeclared[spStroke] <> '' then
    ReadPaint(ADeclared[spStroke], Result.Stroke, Result.StrokeAlpha);
  Result.FillOpacity := FractionOf(ADeclared[spFillOpacity], Result.FillOpacity);
  Result.StrokeOpacity := FractionOf(ADeclared[spStrokeOpacity], Result.StrokeOpacity);
  if ADeclared[spStrokeWidth] <> '' then
    Result.StrokeWidth := Max(LengthOf(ADeclared[spStrokeWidth], Result, saBoth, 1), 0);
  if ADeclared[spClipRule] <> '' then
    Result.ClipRule := ADeclared[spClipRule];
  if ADeclared[spFillRule] <> '' then
    Result.FillRule := ADeclared[spFillRule];
  if ADeclared[spVisibility] <> '' then
    Result.Hidden := not SameText(ADeclared[spVisibility], 'visible');
  if ADeclared[spMarkerStart] <> '' then
    Result.MarkerStart := ADeclared[spMarkerStart];
  if ADeclared[spMarkerMid] <> '' then
    Result.MarkerMid := ADeclared[spMarkerMid];
  if ADeclared[spMarkerEnd] <> '' then
    Result.MarkerEnd := ADeclared[spMarkerEnd];
end;

procedure TSvgRewriter.ReadFont(var AStyle: TSvgStyle; const AOuter: TSvgStyle; var ADeclared: TSvgDeclared);
begin
  { font: italic bold 12px/1.5 Arial, sans-serif - a size, then the names }
  if ADeclared[spFont] <> '' then
  begin
    var Text := ADeclared[spFont];
    var Place := 1;
    while True do
    begin
      SkipBlanks(Text, Place);
      if Place > Length(Text) then
        Break;
      var Start := Place;
      while (Place <= Length(Text)) and not CharInSet(Text[Place], Blanks) do
        Inc(Place);
      var Word := Copy(Text, Start, Place - Start);
      if MatchText(Word, ['italic', 'oblique']) then
        ADeclared[spFontStyle] := if ADeclared[spFontStyle] = '' then Word else ADeclared[spFontStyle]
      else if MatchText(Word, ['bold', 'bolder', 'lighter', '100', '200', '300', '400', '500', '600', '700', '800', '900']) then
        ADeclared[spFontWeight] := if ADeclared[spFontWeight] = '' then Word else ADeclared[spFontWeight]
      else if not MatchText(Word, ['normal', 'small-caps']) then
      begin
        if ADeclared[spFontSize] = '' then
          ADeclared[spFontSize] := Word.Split(['/'])[0];
        if ADeclared[spFontFamily] = '' then
          ADeclared[spFontFamily] := Trim(Copy(Text, Place, MaxInt));
        Break;
      end;
    end;
    if ADeclared[spFontStyle] = '' then
      ADeclared[spFontStyle] := 'normal';
    if ADeclared[spFontWeight] = '' then
      ADeclared[spFontWeight] := 'normal';
  end;

  if ADeclared[spFontFamily] <> '' then
    AStyle.Font.Family := ADeclared[spFontFamily];
  if ADeclared[spFontSize] <> '' then
  begin
    var Named := IndexText(Trim(ADeclared[spFontSize]), ['xx-small', 'x-small', 'small', 'medium', 'large', 'x-large',
      'xx-large', 'smaller', 'larger']);
    var Size: Double := case Named of
      0: 9;
      1: 10;
      2: 13;
      3: 16;
      4: 18;
      5: 24;
      6: 32;
      7: AOuter.Font.Size / 1.2;
      8: AOuter.Font.Size * 1.2;
    else
      0;
    if Named < 0 then
    begin
      Size := LengthOf(ADeclared[spFontSize], AOuter, saBoth, AOuter.Font.Size);
      if Trim(ADeclared[spFontSize]).EndsWith('%') then
        Size := AOuter.Font.Size * LengthOf(ADeclared[spFontSize].Replace('%', ''), AOuter, saBoth, 100) / 100;
    end;
    AStyle.Font.Size := Max(Size, 0);
  end;
  if ADeclared[spFontWeight] <> '' then
    case IndexText(Trim(ADeclared[spFontWeight]), ['normal', 'bold', 'bolder', 'lighter']) of
      0: AStyle.Font.Weight := 400;
      1: AStyle.Font.Weight := 700;
      2: AStyle.Font.Weight := if AOuter.Font.Weight < 350 then 400 else if AOuter.Font.Weight < 550 then 700 else 900;
      3: AStyle.Font.Weight := if AOuter.Font.Weight < 550 then 100 else if AOuter.Font.Weight < 750 then 400 else 700;
    else
      AStyle.Font.Weight := EnsureRange(StrToIntDef(Trim(ADeclared[spFontWeight]), AStyle.Font.Weight), 1, 999);
    end;
  if ADeclared[spFontStyle] <> '' then
    AStyle.Font.Italic := not SameText(Trim(ADeclared[spFontStyle]), 'normal');
  if ADeclared[spLetterSpacing] <> '' then
    AStyle.Font.LetterSpacing := LengthOf(ADeclared[spLetterSpacing], AStyle, saBoth, 0);
  if ADeclared[spTextAnchor] <> '' then
    AStyle.Anchor := LowerCase(Trim(ADeclared[spTextAnchor]));
  if ADeclared[spWhiteSpace] <> '' then
    AStyle.KeepsSpace := SameText(Copy(Trim(ADeclared[spWhiteSpace]), 1, 3), 'pre');
  if ADeclared[spBaseline] <> '' then
    AStyle.Baseline := LowerCase(Trim(ADeclared[spBaseline]));
  if ADeclared[spBaselineAlt] <> '' then
    AStyle.Baseline := LowerCase(Trim(ADeclared[spBaselineAlt]));
  if ADeclared[spBaselineShift] <> '' then
    case IndexText(Trim(ADeclared[spBaselineShift]), ['baseline', 'super', 'sub']) of
      0: ;
      1: AStyle.Raised := AStyle.Raised + AOuter.Font.Size * 0.33;
      2: AStyle.Raised := AStyle.Raised - AOuter.Font.Size * 0.2;
    else
      if ADeclared[spBaselineShift].EndsWith('%') then
        AStyle.Raised := AStyle.Raised + AStyle.Font.Size * FractionOf(ADeclared[spBaselineShift].Replace('-', ''), 0) *
          (if ADeclared[spBaselineShift].StartsWith('-') then -1 else 1)
      else
        AStyle.Raised := AStyle.Raised + LengthOf(ADeclared[spBaselineShift], AStyle, saBoth, 0);
    end;
  { a line under a <g> goes on under all in it, 'none' or not }
  var Lines := LowerCase(ADeclared[spDecoration] + ' ' + ADeclared[spDecorationLine]);
  if Lines.Contains('underline') then
    AStyle.Font.Underline := True;
  if Lines.Contains('line-through') then
    AStyle.Font.Strikeout := True;
end;

function TSvgRewriter.PatternOf(const APaint: string): TXmlDomNode;
begin
  Result := nil;
  if not APaint.StartsWith('url(#') then
    Exit;
  Result := TargetOf(Copy(APaint, 5, Length(APaint) - 5));
  if (Result <> nil) and (KindOf(Result) <> 'pattern') then
    Result := nil;
end;

{ the opacity it is written with: the colour's own is in it }
function TSvgRewriter.PaintText(const APaint: string; AAlpha, AOpacity: Double; const AStyle: TSvgStyle;
  out AColor: string): Double;
begin
  if APaint = 'currentColor' then
  begin
    AColor := AStyle.Color;
    Exit(AStyle.ColorAlpha * AOpacity);
  end;
  { Direct2D has no patterns: whoever writes the shape paints it }
  AColor := if PatternOf(APaint) <> nil then 'none' else APaint;
  Result := AAlpha * AOpacity;
end;

function TSvgRewriter.TransformOf(const ADeclared: TSvgDeclared; const AStyle: TSvgStyle): TSvgMatrix;
begin
  Result := TSvgMatrix.Identity;
  var Text := Trim(ADeclared[spTransform]);
  if (Text = '') or SameText(Text, 'none') or not ReadTransform(Text, AStyle.Width, AStyle.Height, Result) then
    Exit(TSvgMatrix.Identity);

  var Origin := LowerCase(Trim(ADeclared[spTransformOrigin])).Replace('left', '0%').Replace('top', '0%')
    .Replace('center', '50%').Replace('right', '100%').Replace('bottom', '100%')
    .Split([' ', ','], TStringSplitOptions.ExcludeEmpty);
  if Origin = nil then
    Exit;
  var MoveX := LengthOf(Origin[0], AStyle, saWidth, 0);
  var MoveY := if Length(Origin) > 1 then LengthOf(Origin[1], AStyle, saHeight, 0) else AStyle.Height / 2;
  Result := TSvgMatrix.Move(MoveX, MoveY).Times(Result).Times(TSvgMatrix.Move(-MoveX, -MoveY));
end;
{$ENDREGION}

{$REGION 'TSvgRewriter: writing'}
procedure TSvgRewriter.Attribute(const AName, AValue: string);
begin
  FOut.Append(' ').Append(AName).Append('="');
  var From := 1;
  for var I := 1 to Length(AValue) do
    if (AValue[I] < ' ') or CharInSet(AValue[I], ['"', '&', '<']) then
    begin
      FOut.Append(AValue, From - 1, I - From);
      From := I + 1;
      case AValue[I] of
        '"': FOut.Append('&quot;');
        '&': FOut.Append('&amp;');
        '<': FOut.Append('&lt;');
      else
        FOut.Append(' ');
      end;
    end;
  FOut.Append(AValue, From - 1, Length(AValue) - From + 1).Append('"');
end;

procedure TSvgRewriter.Attribute(const AName: string; AValue: Double);
begin
  FOut.Append(' ').Append(AName).Append('="').Append(NumberText(AValue)).Append('"');
end;

{ the attributes every element may have }
procedure TSvgRewriter.WriteStyle(const ADeclared: TSvgDeclared; var AStyle: TSvgStyle; const AMatrix: TSvgMatrix);

  procedure Copied(AProperty: TSvgProperty);
  begin
    if ADeclared[AProperty] <> '' then
      Attribute(PropertyNames[AProperty], LowerCase(ADeclared[AProperty]));
  end;

begin
  if not AMatrix.IsIdentity then
    Attribute('transform', AMatrix.Text);

  var Color: string;
  var Opacity := PaintText(AStyle.Fill, AStyle.FillAlpha, AStyle.FillOpacity, AStyle, Color);
  if Color <> AStyle.WrittenFill then
    Attribute('fill', Color);
  AStyle.WrittenFill := Color;
  if Opacity <> AStyle.WrittenFillOpacity then
    Attribute('fill-opacity', Opacity);
  AStyle.WrittenFillOpacity := Opacity;

  Opacity := PaintText(AStyle.Stroke, AStyle.StrokeAlpha, AStyle.StrokeOpacity, AStyle, Color);
  if Color <> AStyle.WrittenStroke then
    Attribute('stroke', Color);
  AStyle.WrittenStroke := Color;
  if Opacity <> AStyle.WrittenStrokeOpacity then
    Attribute('stroke-opacity', Opacity);
  AStyle.WrittenStrokeOpacity := Opacity;

  Copied(spFillRule);
  Copied(spClipRule);
  Copied(spStrokeCap);
  Copied(spStrokeJoin);
  Copied(spStrokeMiter);
  Copied(spVisibility);
  if ADeclared[spStrokeWidth] <> '' then
    Attribute('stroke-width', Max(LengthOf(ADeclared[spStrokeWidth], AStyle, saBoth, 1), 0));
  if ADeclared[spStrokeDashOffset] <> '' then
    Attribute('stroke-dashoffset', LengthOf(ADeclared[spStrokeDashOffset], AStyle, saBoth, 0));
  if ADeclared[spStrokeDashes] <> '' then
  begin
    var Dashes := '';
    var Total: Double := 0;
    for var Part in ADeclared[spStrokeDashes].Replace(',', ' ').Split([' ', #9, #10, #13], TStringSplitOptions.ExcludeEmpty) do
    begin
      var Dash := LengthOf(Part, AStyle, saBoth, -1);
      if Dash < 0 then
      begin
        Total := 0;
        Break;
      end;
      Total := Total + Dash;
      Dashes := Dashes + (if Dashes = '' then '' else ' ') + NumberText(Dash);
    end;
    Attribute('stroke-dasharray', if Total > 0 then Dashes else 'none');
  end;

  if ADeclared[spOpacity] <> '' then
  begin
    var Share := FractionOf(ADeclared[spOpacity], 1);
    if Share < 1 then
      Attribute('opacity', Share);
  end;

  var Rest: string;
  var Target: TXmlDomNode;
  if (ADeclared[spClipPath] <> '') and not SameText(ADeclared[spClipPath], 'none') then
  begin
    var Id := LinkIn(ADeclared[spClipPath], Rest);
    if (Id <> '') and FIds.TryGetValue(Id, Target) and (KindOf(Target) = 'clipPath') then
      Attribute('clip-path', 'url(#' + Id + ')')
    else if (Id = '') and not ADeclared[spClipPath].StartsWith('url(', True) then
      Missing('clip-path');
  end;
  if FIds.TryGetValue(LinkIn(ADeclared[spMask], Rest), Target) and (KindOf(Target) = 'mask') then
    Missing('mask');
  if FIds.TryGetValue(LinkIn(ADeclared[spFilter], Rest), Target) and (KindOf(Target) = 'filter') or
    ((Rest = '') and (Pos('(', ADeclared[spFilter]) > 0) and not ADeclared[spFilter].StartsWith('url(', True)) then
    Missing('filter');
  if (ADeclared[spBlend] <> '') and not SameText(ADeclared[spBlend], 'normal') then
    Missing('mix-blend-mode');
end;

procedure TSvgRewriter.WriteChildren(ANode: TXmlDomNode; const AStyle: TSvgStyle);
begin
  var Child := ANode.FirstChild;
  while Child <> nil do
  begin
    if Child.Kind = dkElement then
      WriteElement(Child, AStyle);
    Child := Child.Next;
  end;
end;

procedure TSvgRewriter.WriteElement(ANode: TXmlDomNode; const AOuter: TSvgStyle);
begin
  var Kind := KindOf(ANode);
  var What := IndexStr(Kind, ['g', 'a', 'svg', 'switch', 'use', 'path', 'rect', 'circle', 'ellipse', 'line', 'polyline',
    'polygon', 'image', 'text', 'foreignObject']);
  if What < 0 then
    Exit;
  if FUses.Count > 0 then
  begin
    Inc(FCopies);
    if Full then
    begin
      Missing('use');
      Exit;
    end;
  end;
  if FDepth >= MaxDepth then
  begin
    Missing(Kind);
    Exit;
  end;

  Inc(FDepth);
  try
    var Declared: TSvgDeclared;
    var Style := Compute(ANode, AOuter, Declared);
    if SameText(Trim(Declared[spDisplay]), 'none') then
      Exit;
    var Rest, MaskName: string;
    var Mask := TargetOf('#' + LinkIn(Declared[spMask], Rest));
    var Masked := (Mask <> nil) and FMaskClips.TryGetValue(Mask, MaskName);
    if Masked then
    begin
      { an element has one clip-path, and this one may have its own }
      FOut.Append('<g');
      var Matrix := TransformOf(Declared, Style);
      if not Matrix.IsIdentity then
        Attribute('transform', Matrix.Text);
      Attribute('clip-path', 'url(#' + MaskName + ')');
      FOut.Append('>');
      Declared[spTransform] := '';
      Declared[spMask] := '';
    end;
    case What of
      0, 1, 3:
        begin
          FOut.Append('<g');
          WriteStyle(Declared, Style, TransformOf(Declared, Style));
          FOut.Append('>');
          if What = 3 then
            WriteSwitch(ANode, Style)
          else
            WriteChildren(ANode, Style);
          FOut.Append('</g>');
        end;
      2:
        WriteViewport(ANode, Declared, Style, LengthOf(Declared[spX], Style, saWidth, 0),
          LengthOf(Declared[spY], Style, saHeight, 0), LengthOf(Declared[spWidth], Style, saWidth, Style.Width),
          LengthOf(Declared[spHeight], Style, saHeight, Style.Height));
      4:
        WriteUse(ANode, Declared, Style);
      5..11:
        WriteShape(Kind, ANode, Declared, Style, TransformOf(Declared, Style));
      12:
        WriteImage(ANode, Declared, Style);
      13:
        begin
          FOut.Append('<g');
          WriteStyle(Declared, Style, TransformOf(Declared, Style));
          FOut.Append('>');
          WriteText(ANode, Declared, Style, TSvgMatrix.Identity, False);
          FOut.Append('</g>');
        end;
    else
      Missing(Kind);
    end;
    if Masked then
      FOut.Append('</g>');
  finally
    Dec(FDepth);
  end;
end;

{ where the shape is and how large }
procedure TSvgRewriter.WriteGeometry(const AKind: string; ANode: TXmlDomNode; const ADeclared: TSvgDeclared;
  const AStyle: TSvgStyle);

  procedure Place(AProperty: TSvgProperty; AAxis: TSvgAxis);
  begin
    if (ADeclared[AProperty] <> '') and not SameText(ADeclared[AProperty], 'auto') then
      Attribute(PropertyNames[AProperty], LengthOf(ADeclared[AProperty], AStyle, AAxis, 0));
  end;

  procedure PlaceOf(const AName: string; AAxis: TSvgAxis);
  begin
    if ANode.AttrIndex(AName) >= 0 then
      Attribute(AName, LengthOf(ANode.GetAttr(AName), AStyle, AAxis, 0));
  end;

begin
  case IndexStr(AKind, ['path', 'rect', 'circle', 'ellipse', 'line']) of
    0:
      begin
        var Data := ADeclared[spPath];
        if Data.StartsWith('path(', True) then
          Data := Trim(Copy(Data, 6, Length(Data) - 6)).DeQuotedString('"').DeQuotedString('''');
        Attribute('d', Data);
      end;
    1:
      begin
        Place(spX, saWidth);
        Place(spY, saHeight);
        Place(spWidth, saWidth);
        Place(spHeight, saHeight);
        Place(spRX, saWidth);
        Place(spRY, saHeight);
      end;
    2:
      begin
        Place(spCX, saWidth);
        Place(spCY, saHeight);
        Place(spR, saBoth);
      end;
    3:
      begin
        Place(spCX, saWidth);
        Place(spCY, saHeight);
        Place(spRX, saWidth);
        Place(spRY, saHeight);
      end;
    4:
      begin
        PlaceOf('x1', saWidth);
        PlaceOf('y1', saHeight);
        PlaceOf('x2', saWidth);
        PlaceOf('y2', saHeight);
      end;
  else
    Attribute('points', ANode.GetAttr('points'));
  end;
  FOut.Append('/>');
end;

procedure TSvgRewriter.WriteShape(const AKind: string; ANode: TXmlDomNode; const ADeclared: TSvgDeclared;
  var AStyle: TSvgStyle; const AMatrix: TSvgMatrix);
begin
  var Pattern := PatternOf(AStyle.Fill);
  if PatternOf(AStyle.Stroke) <> nil then
    Missing('pattern');
  var Marked := (AStyle.MarkerStart + AStyle.MarkerMid + AStyle.MarkerEnd <> '') and
    (IndexStr(AKind, ['rect', 'circle', 'ellipse']) < 0);
  if (Pattern = nil) and not Marked then
  begin
    FOut.Append('<').Append(AKind);
    WriteStyle(ADeclared, AStyle, AMatrix);
    WriteGeometry(AKind, ANode, ADeclared, AStyle);
    Exit;
  end;

  FOut.Append('<g');
  WriteStyle(ADeclared, AStyle, AMatrix);
  FOut.Append('>');
  if (Pattern <> nil) and not AStyle.Hidden and not WritePattern(Pattern, AKind, ANode, ADeclared, AStyle) then
    Missing('pattern');
  FOut.Append('<').Append(AKind);
  WriteGeometry(AKind, ANode, ADeclared, AStyle);
  if Marked and not AStyle.Hidden then
    WriteMarkers(AKind, ANode, ADeclared, AStyle);
  FOut.Append('</g>');
end;

procedure TSvgRewriter.WriteUse(ANode: TXmlDomNode; const ADeclared: TSvgDeclared; var AStyle: TSvgStyle);
begin
  var Link := LinkOf(ANode);
  var Target := TargetOf(Link);
  if Target = nil then
  begin
    { of another file; one that points at nothing draws nothing anywhere }
    if (Link <> '') and not Link.StartsWith('#') then
      Missing('use');
    Exit;
  end;
  { it leads to itself, or to what it is in: not drawn anywhere }
  if FUses.Contains(Target) then
    Exit;
  var Outer := ANode.Parent;
  while Outer <> nil do
  begin
    if Outer = Target then
      Exit;
    Outer := Outer.Parent;
  end;
  if (FUses.Count >= MaxUses) or Full then
  begin
    Missing('use');
    Exit;
  end;

  FOut.Append('<g');
  WriteStyle(ADeclared, AStyle, TransformOf(ADeclared, AStyle).Times(TSvgMatrix.Move(
    LengthOf(ADeclared[spX], AStyle, saWidth, 0), LengthOf(ADeclared[spY], AStyle, saHeight, 0))));
  FOut.Append('>');
  FUses.Add(Target);
  try
    var Kind := KindOf(Target);
    if (Kind = 'symbol') or (Kind = 'svg') then
    begin
      Inc(FDepth);
      try
        var Declared: TSvgDeclared;
        var Style := Compute(Target, AStyle, Declared);
        if not SameText(Trim(Declared[spDisplay]), 'none') then
        begin
          { its own size, unless the <use> has one }
          var Width := LengthOf(Declared[spWidth], Style, saWidth, Style.Width);
          var Height := LengthOf(Declared[spHeight], Style, saHeight, Style.Height);
          WriteViewport(Target, Declared, Style, LengthOf(Declared[spX], Style, saWidth, 0),
            LengthOf(Declared[spY], Style, saHeight, 0), LengthOf(ADeclared[spWidth], AStyle, saWidth, Width),
            LengthOf(ADeclared[spHeight], AStyle, saHeight, Height));
        end;
      finally
        Dec(FDepth);
      end;
    end
    else
      WriteElement(Target, AStyle);
  finally
    FUses.Delete(FUses.Count - 1);
  end;
  FOut.Append('</g>');
end;

{ an <svg> in the document, or a <symbol>: a window with its own measure }
procedure TSvgRewriter.WriteViewport(ANode: TXmlDomNode; const ADeclared: TSvgDeclared; var AStyle: TSvgStyle;
  AX, AY, AWidth, AHeight: Double);
begin
  if (AWidth <= 0) or (AHeight <= 0) then
    Exit;
  var Box := BoxOf(ANode);
  var Inner := TSvgMatrix.Identity;
  if Box <> nil then
    Inner := BoxMatrix(Box, AWidth, AHeight, ANode.GetAttr('preserveAspectRatio'));
  var Open := MatchText(Trim(ADeclared[spOverflow]), ['visible', 'auto']);

  var Matrix := TransformOf(ADeclared, AStyle).Times(TSvgMatrix.Move(AX, AY));
  if Open then
    Matrix := Matrix.Times(Inner);
  FOut.Append('<g');
  WriteStyle(ADeclared, AStyle, Matrix);
  FOut.Append('>');
  if not Open then
  begin
    { what cuts it off }
    FOut.Append('<svg');
    Attribute('width', AWidth);
    Attribute('height', AHeight);
    if Box <> nil then
    begin
      Attribute('viewBox', NumberText(Box[0]) + ' ' + NumberText(Box[1]) + ' ' + NumberText(Box[2]) + ' ' +
        NumberText(Box[3]));
      if ANode.AttrIndex('preserveAspectRatio') >= 0 then
        Attribute('preserveAspectRatio', ANode.GetAttr('preserveAspectRatio'));
    end;
    FOut.Append('>');
  end;
  var Style := AStyle;
  Style.Width := if Box <> nil then Box[2] else AWidth;
  Style.Height := if Box <> nil then Box[3] else AHeight;
  WriteChildren(ANode, Style);
  if not Open then
    FOut.Append('</svg>');
  FOut.Append('</g>');
end;

{ 'ko, en-US' }
function IsUserLanguage(const ALanguages: string): Boolean;
begin
  for var Name in ALanguages.Split([',', ' '], TStringSplitOptions.ExcludeEmpty) do
    if SameText(Name.Split(['-'])[0], CurrentLangCode.Split(['-'])[0]) then
      Exit(True);
  Result := False;
end;

{ the first that can be drawn: Illustrator, draw.io and others put a <foreignObject> before it }
procedure TSvgRewriter.WriteSwitch(ANode: TXmlDomNode; const AStyle: TSvgStyle);
begin
  var Foreign := False;
  var Child := ANode.FirstChild;
  while Child <> nil do
  begin
    var Kind := KindOf(Child);
    if Kind = 'foreignObject' then
      Foreign := True
    else if (Kind <> '') and (Trim(Child.GetAttr('requiredExtensions')) = '') and
      ((Child.AttrIndex('systemLanguage') < 0) or IsUserLanguage(Child.GetAttr('systemLanguage'))) and
      { an empty one that asks for what everyone has }
      ((Child.AttrIndex('requiredFeatures') < 0) or (Child.FirstChild <> nil)) then
    begin
      WriteElement(Child, AStyle);
      Exit;
    end;
    Child := Child.Next;
  end;
  if Foreign then
    Missing('foreignObject');
end;

{ the dots of a PNG, GIF or JPEG }
function PictureSize(const AData: string; out AWidth, AHeight: Integer): Boolean;
begin
  AWidth := 0;
  AHeight := 0;
  var Bytes: TBytes;
  try
    Bytes := TNetEncoding.Base64.DecodeStringToBytes(AData);
  except
    on Exception do
      Exit(False);
  end;
  if Length(Bytes) < 26 then
    Exit(False);
  case ImageFileKindOf(Bytes) of
    ikPng:
      begin
        AWidth := (Bytes[16] and $7F) shl 24 or Bytes[17] shl 16 or Bytes[18] shl 8 or Bytes[19];
        AHeight := (Bytes[20] and $7F) shl 24 or Bytes[21] shl 16 or Bytes[22] shl 8 or Bytes[23];
      end;
    ikGif:
      begin
        AWidth := Bytes[7] shl 8 or Bytes[6];
        AHeight := Bytes[9] shl 8 or Bytes[8];
      end;
    ikJpeg:
      begin
        var Place := 2;
        while (Place + 8 < Length(Bytes)) and (Bytes[Place] = $FF) do
        begin
          { a frame's head; C4, C8 and CC are tables }
          if (Bytes[Place + 1] in [$C0..$CF]) and not (Bytes[Place + 1] in [$C4, $C8, $CC]) then
          begin
            AHeight := Bytes[Place + 5] shl 8 or Bytes[Place + 6];
            AWidth := Bytes[Place + 7] shl 8 or Bytes[Place + 8];
            Break;
          end;
          Inc(Place, 2 + (Bytes[Place + 2] shl 8 or Bytes[Place + 3]));
        end;
      end;
  else
    Exit(False);
  end;
  Result := (AWidth > 0) and (AHeight > 0);
end;

{ only a picture that is in the document: nothing is loaded }
procedure TSvgRewriter.WriteImage(ANode: TXmlDomNode; const ADeclared: TSvgDeclared; var AStyle: TSvgStyle);
begin
  var Link := LinkOf(ANode);
  if Link = '' then
    Exit;
  var Comma := Pos(',', Link);
  var Head := LowerCase(Copy(Link, 1, Comma - 1)).Replace(' ', '');
  if not Head.StartsWith('data:') or not Head.EndsWith(';base64') or Head.Contains('svg') then
  begin
    Missing('image');
    Exit;
  end;

  FOut.Append('<image');
  WriteStyle(ADeclared, AStyle, TransformOf(ADeclared, AStyle));
  if ADeclared[spX] <> '' then
    Attribute('x', LengthOf(ADeclared[spX], AStyle, saWidth, 0));
  if ADeclared[spY] <> '' then
    Attribute('y', LengthOf(ADeclared[spY], AStyle, saHeight, 0));
  { without one of them it keeps its shape, without both its size }
  var Data := Copy(Link, Comma + 1, MaxInt).Replace(' ', '');
  var Width := LengthOf(ADeclared[spWidth], AStyle, saWidth, -1);
  var Height := LengthOf(ADeclared[spHeight], AStyle, saHeight, -1);
  var OwnWidth, OwnHeight: Integer;
  if ((Width < 0) or (Height < 0)) and PictureSize(Data, OwnWidth, OwnHeight) then
  begin
    if (Width < 0) and (Height < 0) then
      Width := OwnWidth;
    if Width < 0 then
      Width := Height * OwnWidth / OwnHeight
    else if Height < 0 then
      Height := Width * OwnHeight / OwnWidth;
  end;
  Attribute('width', Max(Width, 0));
  Attribute('height', Max(Height, 0));
  if ANode.AttrIndex('preserveAspectRatio') >= 0 then
    Attribute('preserveAspectRatio', ANode.GetAttr('preserveAspectRatio'));
  Attribute('xlink:href', Head + ',' + Data);
  FOut.Append('/>');
end;

procedure TSvgRewriter.WriteGradient(ANode: TXmlDomNode; const AKind: string);
begin
  var Id := ANode.GetAttr('id');
  var First: TXmlDomNode;
  if (Id = '') or not FIds.TryGetValue(Id, First) or (First <> ANode) then
    Exit;
  var Declared: TSvgDeclared;
  var Style := Compute(ANode, StyleAt(ANode), Declared);

  FOut.Append('<').Append(AKind);
  Attribute('id', Id);
  for var Name in ['x1', 'y1', 'x2', 'y2', 'cx', 'cy', 'r', 'fx', 'fy', 'gradientUnits', 'spreadMethod'] do
    if ANode.AttrIndex(Name) >= 0 then
    begin
      var Value := Trim(ANode.GetAttr(Name));
      if (Length(Name) = 2) or (Name = 'r') then
        { a percentage means one thing or another by the gradientUnits, which may come from another gradient }
        if not Value.EndsWith('%') then
          Value := NumberText(LengthOf(Value, Style, saBoth, 0));
      Attribute(Name, Value);
    end;
  if ANode.AttrIndex('gradientTransform') >= 0 then
  begin
    var Matrix: TSvgMatrix;
    if ReadTransform(ANode.GetAttr('gradientTransform'), Style.Width, Style.Height, Matrix) then
      Attribute('gradientTransform', Matrix.Text);
  end;
  var Link := LinkOf(ANode);
  var Target := TargetOf(Link);
  if (Target <> nil) and (Target <> ANode) and MatchStr(KindOf(Target), ['linearGradient', 'radialGradient']) then
    Attribute('xlink:href', Link);
  FOut.Append('>');

  var Child := ANode.FirstChild;
  while Child <> nil do
  begin
    if KindOf(Child) = 'stop' then
    begin
      var StopStyle := Compute(Child, Style, Declared);
      var Color := '#000000';
      var Alpha: Double := 1;
      if Declared[spStopColor] <> '' then
        ReadColor(Declared[spStopColor], Color, Alpha);
      var Written: string;
      var Opacity := PaintText(Color, Alpha, FractionOf(Declared[spStopOpacity], 1), StopStyle, Written);
      FOut.Append('<stop');
      Attribute('offset', FractionOf(Child.GetAttr('offset'), 0));
      Attribute('stop-color', Written);
      if Opacity < 1 then
        Attribute('stop-opacity', Opacity);
      FOut.Append('/>');
    end;
    Child := Child.Next;
  end;
  FOut.Append('</').Append(AKind).Append('>');
end;

procedure TSvgRewriter.WriteClip(ANode: TXmlDomNode);
begin
  var Id := ANode.GetAttr('id');
  var First: TXmlDomNode;
  if (Id = '') or not FIds.TryGetValue(Id, First) or (First <> ANode) then
    Exit;
  var Declared: TSvgDeclared;
  var Style := Compute(ANode, StyleAt(ANode), Declared);
  FOut.Append('<clipPath');
  Attribute('id', Id);
  if ANode.AttrIndex('clipPathUnits') >= 0 then
    Attribute('clipPathUnits', ANode.GetAttr('clipPathUnits'));
  if SameText(Trim(ANode.GetAttr('clipPathUnits')), 'objectBoundingBox') then
  begin
    Style.Width := 1;
    Style.Height := 1;
  end;
  for var Prop := spFill to High(TSvgProperty) do
    if not (Prop in [spClipPath, spClipRule, spTransform, spTransformOrigin]) then
      Declared[Prop] := '';
  Style.Fill := Style.WrittenFill;
  Style.FillAlpha := 1;
  Style.FillOpacity := 1;
  Style.Stroke := 'none';
  Style.StrokeAlpha := 1;
  Style.StrokeOpacity := 1;
  WriteStyle(Declared, Style, TransformOf(Declared, Style));
  FOut.Append('>');
  var Child := ANode.FirstChild;
  while Child <> nil do
  begin
    if Child.Kind = dkElement then
      WriteClipPart(Child, Style, TSvgMatrix.Identity, False);
    Child := Child.Next;
  end;
  FOut.Append('</clipPath>');
end;

{ a clip path holds shapes only: a <use> is its shape, moved }
procedure TSvgRewriter.WriteClipPart(ANode: TXmlDomNode; const AOuter: TSvgStyle; const AMatrix: TSvgMatrix;
  AGroups: Boolean);
begin
  var Kind := KindOf(ANode);
  var Declared: TSvgDeclared;
  var Style := Compute(ANode, AOuter, Declared);
  if SameText(Trim(Declared[spDisplay]), 'none') then
    Exit;
  var Matrix := AMatrix.Times(TransformOf(Declared, Style));
  if MatchStr(Kind, ['path', 'rect', 'circle', 'ellipse', 'line', 'polyline', 'polygon']) then
  begin
    if Style.Hidden then
      Exit;
    { only its outline counts }
    Style.Fill := Style.WrittenFill;
    Style.FillAlpha := 1;
    Style.FillOpacity := 1;
    Style.Stroke := 'none';
    Style.StrokeAlpha := 1;
    Style.StrokeOpacity := 1;
    Style.MarkerStart := '';
    Style.MarkerMid := '';
    Style.MarkerEnd := '';
    for var Prop := spFill to spOpacity do
      Declared[Prop] := '';
    Declared[spClipRule] := if FFillIsClip then Style.FillRule else Style.ClipRule;
    WriteShape(Kind, ANode, Declared, Style, Matrix);
  end
  else if Kind = 'use' then
  begin
    var Target := TargetOf(LinkOf(ANode));
    if (Target = nil) or FUses.Contains(Target) or (FUses.Count >= MaxUses) or Full then
      Exit;
    Inc(FCopies);
    FUses.Add(Target);
    try
      WriteClipPart(Target, Style, Matrix.Times(TSvgMatrix.Move(LengthOf(Declared[spX], Style, saWidth, 0),
        LengthOf(Declared[spY], Style, saHeight, 0))), AGroups);
    finally
      FUses.Delete(FUses.Count - 1);
    end;
  end
  else if Kind = 'text' then
    WriteText(ANode, Declared, Style, Matrix, True)
  { not in a clip path as it is written, but in a mask that has become one }
  else if (Kind = 'g') and AGroups and (FDepth < MaxDepth) then
  begin
    Inc(FDepth);
    var Child := ANode.FirstChild;
    while Child <> nil do
    begin
      WriteClipPart(Child, Style, Matrix, True);
      Child := Child.Next;
    end;
    Dec(FDepth);
  end;
end;

{ only white in it (or, by its alpha, only what is not transparent), with hard edges: that is a clip path, which
  Direct2D has. Figma writes most of its masks so }
function TSvgRewriter.MaskIsClip(ANode: TXmlDomNode; const AOuter: TSvgStyle; AAlpha: Boolean; ADepth: Integer): Boolean;
begin
  Result := False;
  if ADepth > MaxUses then
    Exit;
  var Child := ANode.FirstChild;
  while Child <> nil do
  begin
    var Kind := KindOf(Child);
    if MatchStr(Kind, ['g', 'use', 'path', 'rect', 'circle', 'ellipse', 'polygon', 'polyline', 'text', 'image', 'svg', 'a',
      'line', 'switch', 'foreignObject']) then
    begin
      var Declared: TSvgDeclared;
      var Style := Compute(Child, AOuter, Declared);
      if not SameText(Trim(Declared[spDisplay]), 'none') then
      begin
        if (Declared[spClipPath] + Declared[spMask] + Declared[spFilter] <> '') or (FractionOf(Declared[spOpacity], 1) < 1) then
          Exit;
        if Kind = 'g' then
        begin
          if not MaskIsClip(Child, Style, AAlpha, ADepth + 1) then
            Exit;
        end
        else if MatchStr(Kind, ['path', 'rect', 'circle', 'ellipse', 'polygon', 'polyline']) then
        begin
          var Color: string;
          if (PaintText(Style.Fill, Style.FillAlpha, Style.FillOpacity, Style, Color) < 1) or not Color.StartsWith('#') or
            (Style.Stroke <> 'none') or (not AAlpha and (Color <> '#ffffff')) then
            Exit;
        end
        else
          Exit;
      end;
    end;
    Child := Child.Next;
  end;
  Result := True;
end;

procedure TSvgRewriter.WriteMask(ANode: TXmlDomNode);
begin
  var Declared: TSvgDeclared;
  var Style := Compute(ANode, StyleAt(ANode), Declared);
  if not MaskIsClip(ANode, Style, SameText(Trim(Declared[spMaskType]), 'alpha'), 0) then
    Exit;
  var Name := NewName;
  FMaskClips.Add(ANode, Name);
  FOut.Append('<clipPath');
  Attribute('id', Name);
  if SameText(Trim(ANode.GetAttr('maskContentUnits')), 'objectBoundingBox') then
    Attribute('clipPathUnits', 'objectBoundingBox');
  FOut.Append('>');
  { the fill rule is what a clip path calls its clip rule }
  FFillIsClip := True;
  var Child := ANode.FirstChild;
  while Child <> nil do
  begin
    WriteClipPart(Child, Style, TSvgMatrix.Identity, True);
    Child := Child.Next;
  end;
  FFillIsClip := False;
  FOut.Append('</clipPath>');
end;
{$ENDREGION}

{$REGION 'TSvgRewriter: patterns and markers'}
function TSvgRewriter.NewName: string;
begin
  repeat
    Inc(FNamed);
    Result := 'lumi-' + FNamed.ToString;
  until not FIds.ContainsKey(Result);
end;

{ a group that takes nothing over from the one it is drawn for: a pattern and a marker have the style of where they are }
procedure TSvgRewriter.WriteFresh(const AMatrix: TSvgMatrix; const AExtra: string);
begin
  FOut.Append('<g').Append(AExtra);
  if not AMatrix.IsIdentity then
    Attribute('transform', AMatrix.Text);
  FOut.Append(' fill="#000000" fill-opacity="1" fill-rule="nonzero" stroke="none" stroke-opacity="1" stroke-width="1"')
    .Append(' stroke-linecap="butt" stroke-linejoin="miter" stroke-miterlimit="4" stroke-dasharray="none"')
    .Append(' stroke-dashoffset="0" visibility="visible" clip-rule="nonzero">');
end;

function TSvgRewriter.CurvesOf(const AKind: string; ANode: TXmlDomNode; const ADeclared: TSvgDeclared;
  const AStyle: TSvgStyle): TArray<TSvgCurve>;
begin
  var Reader := Default(TSvgPathReader);
  Reader.Begins := True;
  if AKind = 'path' then
    Reader.Read(ADeclared[spPath])
  else if AKind = 'line' then
  begin
    Reader.X := LengthOf(ANode.GetAttr('x1'), AStyle, saWidth, 0);
    Reader.Y := LengthOf(ANode.GetAttr('y1'), AStyle, saHeight, 0);
    Reader.Line(LengthOf(ANode.GetAttr('x2'), AStyle, saWidth, 0), LengthOf(ANode.GetAttr('y2'), AStyle, saHeight, 0));
  end
  else
  begin
    var Points := NumbersOf(ANode.GetAttr('points'));
    if Length(Points) >= 4 then
    begin
      Reader.X := Points[0];
      Reader.Y := Points[1];
      for var I := 1 to Length(Points) div 2 - 1 do
        Reader.Line(Points[I * 2], Points[I * 2 + 1]);
      if AKind = 'polygon' then
        Reader.Line(Points[0], Points[1]);
    end;
  end;
  Result := Copy(Reader.Curves, 0, Reader.Count);
end;

{ without its stroke }
function TSvgRewriter.BoundsOf(const AKind: string; ANode: TXmlDomNode; const ADeclared: TSvgDeclared;
  const AStyle: TSvgStyle): TSvgBounds;
const
  Steps = 16;
begin
  Result.Clear;
  if AKind = 'rect' then
  begin
    var X := LengthOf(ADeclared[spX], AStyle, saWidth, 0);
    var Y := LengthOf(ADeclared[spY], AStyle, saHeight, 0);
    Result.Add(X, Y);
    Result.Add(X + LengthOf(ADeclared[spWidth], AStyle, saWidth, 0), Y + LengthOf(ADeclared[spHeight], AStyle, saHeight, 0));
  end
  else if (AKind = 'circle') or (AKind = 'ellipse') then
  begin
    var X := LengthOf(ADeclared[spCX], AStyle, saWidth, 0);
    var Y := LengthOf(ADeclared[spCY], AStyle, saHeight, 0);
    var RX := if AKind = 'circle' then LengthOf(ADeclared[spR], AStyle, saBoth, 0) else LengthOf(ADeclared[spRX], AStyle, saWidth, 0);
    var RY := if AKind = 'circle' then RX else LengthOf(ADeclared[spRY], AStyle, saHeight, 0);
    Result.Add(X - RX, Y - RY);
    Result.Add(X + RX, Y + RY);
  end
  else
    for var Curve in CurvesOf(AKind, ANode, ADeclared, AStyle) do
      for var I := 0 to Steps do
      begin
        var Along := I / Steps;
        var Left := 1 - Along;
        Result.Add(Left * Left * Left * Curve.X0 + 3 * Left * Left * Along * Curve.X1 + 3 * Left * Along * Along * Curve.X2 +
          Along * Along * Along * Curve.X3, Left * Left * Left * Curve.Y0 + 3 * Left * Left * Along * Curve.Y1 +
          3 * Left * Along * Along * Curve.Y2 + Along * Along * Along * Curve.Y3);
      end;
end;

{ nothing in ANode goes over (0, 0)..(AWidth, AHeight): it needs no edge, which would show between two tiles }
function TSvgRewriter.StaysIn(ANode: TXmlDomNode; const AStyle: TSvgStyle; const AMatrix: TSvgMatrix;
  AWidth, AHeight: Double): Boolean;
begin
  Result := False;
  var Child := ANode.FirstChild;
  while Child <> nil do
  begin
    var Kind := KindOf(Child);
    if MatchStr(Kind, ['g', 'use', 'image', 'text', 'svg', 'a', 'switch']) then
      Exit;
    if MatchStr(Kind, ['path', 'rect', 'circle', 'ellipse', 'line', 'polyline', 'polygon']) then
    begin
      var Declared: TSvgDeclared;
      var Style := Compute(Child, AStyle, Declared);
      var Bounds := BoundsOf(Kind, Child, Declared, Style);
      if not Bounds.IsEmpty then
      begin
        var Half := if Style.Stroke = 'none' then 0.0 else Style.StrokeWidth;
        Bounds.Left := Bounds.Left - Half;
        Bounds.Top := Bounds.Top - Half;
        Bounds.Right := Bounds.Right + Half;
        Bounds.Bottom := Bounds.Bottom + Half;
        Bounds := Bounds.Moved(AMatrix.Times(TransformOf(Declared, Style)));
        if (Bounds.Left < -0.001) or (Bounds.Top < -0.001) or (Bounds.Right > AWidth + 0.001) or
          (Bounds.Bottom > AHeight + 0.001) then
          Exit;
      end;
    end;
    Child := Child.Next;
  end;
  Result := True;
end;

{ the tiles under the shape, cut off by it. False: too many, or a pattern that is in itself }
function TSvgRewriter.WritePattern(APattern: TXmlDomNode; const AKind: string; ANode: TXmlDomNode;
  const ADeclared: TSvgDeclared; const AStyle: TSvgStyle): Boolean;
begin
  Result := True;
  { a pattern takes what it does not say from the one it points at }
  var Chain: TArray<TXmlDomNode> := nil;
  var Content: TXmlDomNode := nil;
  var Link := APattern;
  while (Link <> nil) and (KindOf(Link) = 'pattern') and (Length(Chain) < MaxUses) do
  begin
    Chain := Chain + [Link];
    if Content = nil then
    begin
      var Child := Link.FirstChild;
      while (Child <> nil) and (Child.Kind <> dkElement) do
        Child := Child.Next;
      if Child <> nil then
        Content := Link;
    end;
    Link := TargetOf(LinkOf(Link));
  end;
  if Content = nil then
    Exit;
  if FUses.Contains(Content) or (FUses.Count >= MaxUses) then
    Exit(False);
  var Said: TFunc<string, string> := function(AName: string): string
    begin
      Result := '';
      for var Node in Chain do
        if Node.AttrIndex(AName) >= 0 then
          Exit(Trim(Node.GetAttr(AName)));
    end;

  var Bounds := BoundsOf(AKind, ANode, ADeclared, AStyle);
  if Bounds.IsEmpty or (Bounds.Right = Bounds.Left) or (Bounds.Bottom = Bounds.Top) then
    Exit;
  var Outer := StyleAt(Content);
  var Declared: TSvgDeclared;
  var Style := Compute(Content, Outer, Declared);
  var X, Y, Width, Height: Double;
  if Said('patternUnits') = 'userSpaceOnUse' then
  begin
    X := LengthOf(Said('x'), AStyle, saWidth, 0);
    Y := LengthOf(Said('y'), AStyle, saHeight, 0);
    Width := LengthOf(Said('width'), AStyle, saWidth, 0);
    Height := LengthOf(Said('height'), AStyle, saHeight, 0);
  end
  else
  begin
    { shares of the shape }
    var Shares: array[0..3] of Double;
    for var I := 0 to 3 do
    begin
      var Text := Said(case I of 0: 'x'; 1: 'y'; 2: 'width'; else 'height');
      var Place := 1;
      if not ReadNumber(Text, Place, Shares[I]) then
        Shares[I] := 0;
      if Text.EndsWith('%') then
        Shares[I] := Shares[I] / 100;
    end;
    X := Bounds.Left + Shares[0] * (Bounds.Right - Bounds.Left);
    Y := Bounds.Top + Shares[1] * (Bounds.Bottom - Bounds.Top);
    Width := Shares[2] * (Bounds.Right - Bounds.Left);
    Height := Shares[3] * (Bounds.Bottom - Bounds.Top);
  end;
  if (Width <= 0) or (Height <= 0) then
    Exit;

  var Inner := TSvgMatrix.Identity;
  var Box := NumbersOf(Said('viewBox'));
  if (Length(Box) = 4) and (Box[2] > 0) and (Box[3] > 0) then
    Inner := BoxMatrix(Box, Width, Height, Said('preserveAspectRatio'))
  else if Said('patternContentUnits') = 'objectBoundingBox' then
    Inner := Scaling(Bounds.Right - Bounds.Left, Bounds.Bottom - Bounds.Top);

  var Turn: TSvgMatrix;
  if not ReadTransform(Said('patternTransform'), AStyle.Width, AStyle.Height, Turn) then
    Turn := TSvgMatrix.Identity;
  var Area := Turn.A * Turn.D - Turn.B * Turn.C;
  if Abs(Area) < 1E-12 then
    Exit;
  var Back: TSvgMatrix;
  Back.A := Turn.D / Area;
  Back.B := -Turn.B / Area;
  Back.C := -Turn.C / Area;
  Back.D := Turn.A / Area;
  Back.E := (Turn.C * Turn.F - Turn.D * Turn.E) / Area;
  Back.F := (Turn.B * Turn.E - Turn.A * Turn.F) / Area;
  var Seen := Bounds.Moved(Back);
  var Columns := (Seen.Right - Seen.Left) / Width;
  var Rows := (Seen.Bottom - Seen.Top) / Height;
  if (Columns > MaxTiles) or (Rows > MaxTiles) or ((Columns + 2) * (Rows + 2) > MaxTiles) or Full then
    Exit(False);
  { the edges a thousandth in: a tile that only touches the shape is not in it }
  var FirstColumn := Floor((Seen.Left - X) / Width + 0.001);
  var LastColumn := Ceil((Seen.Right - X) / Width - 0.001) - 1;
  var FirstRow := Floor((Seen.Top - Y) / Height + 0.001);
  var LastRow := Ceil((Seen.Bottom - Y) / Height - 0.001) - 1;
  Inc(FCopies, (LastColumn - FirstColumn + 1) * (LastRow - FirstRow + 1));

  var Edge := NewName;
  FOut.Append('<clipPath');
  Attribute('id', Edge);
  FOut.Append('><').Append(AKind);
  if AStyle.FillRule <> '' then
    Attribute('clip-rule', AStyle.FillRule);
  WriteGeometry(AKind, ANode, ADeclared, AStyle);
  FOut.Append('</clipPath><g');
  Attribute('clip-path', 'url(#' + Edge + ')');
  if AStyle.FillOpacity < 1 then
    Attribute('opacity', AStyle.FillOpacity);
  FOut.Append('>');

  var Tile := NewName;
  FOut.Append('<defs>');
  WriteFresh(TSvgMatrix.Identity, ' id="' + Tile + '"');
  FUses.Add(Content);
  try
    var Cut := not StaysIn(Content, Style, Inner, Width, Height);
    if Cut then
    begin
      FOut.Append('<svg');
      Attribute('width', Width);
      Attribute('height', Height);
      FOut.Append('>');
    end;
    FOut.Append('<g');
    WriteStyle(Declared, Style, Inner);
    FOut.Append('>');
    if Length(Box) = 4 then
    begin
      Style.Width := Box[2];
      Style.Height := Box[3];
    end;
    WriteChildren(Content, Style);
    FOut.Append('</g>');
    if Cut then
      FOut.Append('</svg>');
  finally
    FUses.Delete(FUses.Count - 1);
  end;
  FOut.Append('</g></defs><g');
  if not Turn.IsIdentity then
    Attribute('transform', Turn.Text);
  FOut.Append('>');
  for var I := FirstRow to LastRow do
    for var J := FirstColumn to LastColumn do
    begin
      FOut.Append('<use');
      Attribute('xlink:href', '#' + Tile);
      Attribute('x', X + J * Width);
      Attribute('y', Y + I * Height);
      FOut.Append('/>');
    end;
  FOut.Append('</g></g>');
end;

{ AAngle: of the line there, in degrees }
procedure TSvgRewriter.WriteMarker(const AMarker: string; AX, AY, AAngle: Double; AStart: Boolean; const AStyle: TSvgStyle);
begin
  var Rest: string;
  var Marker := TargetOf('#' + LinkIn(AMarker, Rest));
  if (Marker = nil) or (KindOf(Marker) <> 'marker') or FUses.Contains(Marker) then
    Exit;
  if (FUses.Count >= MaxUses) or Full then
  begin
    Missing('marker');
    Exit;
  end;
  Inc(FCopies);

  var Declared: TSvgDeclared;
  var Style := Compute(Marker, StyleAt(Marker), Declared);
  var Width := LengthOf(Marker.GetAttr('markerWidth'), Style, saWidth, 3);
  var Height := LengthOf(Marker.GetAttr('markerHeight'), Style, saHeight, 3);
  if (Width <= 0) or (Height <= 0) then
    Exit;
  var Box := BoxOf(Marker);
  var Inner := TSvgMatrix.Identity;
  if Box <> nil then
    Inner := BoxMatrix(Box, Width, Height, Marker.GetAttr('preserveAspectRatio'));

  var Orient := Trim(Marker.GetAttr('orient'));
  var Angle := AAngle;
  if Orient = 'auto-start-reverse' then
    Angle := AAngle + (if AStart then 180 else 0)
  else if Orient <> 'auto' then
  begin
    var Place := 1;
    if not ReadNumber(Orient, Place, Angle) then
      Angle := 0;
  end;
  var Matrix := TSvgMatrix.Move(AX, AY);
  var Turned: TSvgMatrix;
  if ReadTransform('rotate(' + NumberText(Angle) + ')', 0, 0, Turned) then
    Matrix := Matrix.Times(Turned);
  if not SameText(Trim(Marker.GetAttr('markerUnits')), 'userSpaceOnUse') then
    Matrix := Matrix.Times(Scaling(AStyle.StrokeWidth, AStyle.StrokeWidth));
  var RefX := LengthOf(Marker.GetAttr('refX'), Style, saWidth, 0);
  var RefY := LengthOf(Marker.GetAttr('refY'), Style, saHeight, 0);
  Matrix := Matrix.Times(TSvgMatrix.Move(-(Inner.A * RefX + Inner.E), -(Inner.D * RefY + Inner.F)));

  WriteFresh(Matrix, '');
  FUses.Add(Marker);
  try
    for var Prop in [spX, spY, spWidth, spHeight, spTransform] do
      Declared[Prop] := '';
    WriteViewport(Marker, Declared, Style, 0, 0, Width, Height);
  finally
    FUses.Delete(FUses.Count - 1);
  end;
  FOut.Append('</g>');
end;

procedure TSvgRewriter.WriteMarkers(const AKind: string; ANode: TXmlDomNode; const ADeclared: TSvgDeclared;
  const AStyle: TSvgStyle);

  { the way a curve goes at its beginning, or at its end }
  procedure Way(const ACurve: TSvgCurve; AAtEnd: Boolean; out AX, AY: Double);
  begin
    if AAtEnd then
    begin
      AX := ACurve.X3 - ACurve.X2;
      AY := ACurve.Y3 - ACurve.Y2;
    end
    else
    begin
      AX := ACurve.X1 - ACurve.X0;
      AY := ACurve.Y1 - ACurve.Y0;
    end;
    if (Abs(AX) < 1E-9) and (Abs(AY) < 1E-9) then
    begin
      AX := ACurve.X3 - ACurve.X0;
      AY := ACurve.Y3 - ACurve.Y0;
    end;
    var Long := Hypot(AX, AY);
    if Long > 0 then
    begin
      AX := AX / Long;
      AY := AY / Long;
    end;
  end;

begin
  var Curves := CurvesOf(AKind, ANode, ADeclared, AStyle);
  if Curves = nil then
    Exit;
  var InX, InY, OutX, OutY: Double;
  Way(Curves[0], False, OutX, OutY);
  if AStyle.MarkerStart <> '' then
    WriteMarker(AStyle.MarkerStart, Curves[0].X0, Curves[0].Y0, RadToDeg(ArcTan2(OutY, OutX)), True, AStyle);
  if AStyle.MarkerMid <> '' then
    for var I := 1 to High(Curves) do
    begin
      { half way between the one that comes and the one that goes }
      Way(Curves[I - 1], True, InX, InY);
      Way(Curves[I], False, OutX, OutY);
      WriteMarker(AStyle.MarkerMid, Curves[I].X0, Curves[I].Y0, RadToDeg(ArcTan2(InY + OutY, InX + OutX)), False, AStyle);
    end;
  Way(Curves[High(Curves)], True, InX, InY);
  if AStyle.MarkerEnd <> '' then
    WriteMarker(AStyle.MarkerEnd, Curves[High(Curves)].X3, Curves[High(Curves)].Y3, RadToDeg(ArcTan2(InY, InX)), False, AStyle);
end;
{$ENDREGION}

{$REGION 'TSvgRewriter: text'}
{ the letters of ANode, those of its <tspan>s among them; a place is told by the innermost that names it }
procedure TSvgRewriter.CollectText(ANode: TXmlDomNode; const ADeclared: TSvgDeclared; const AStyle: TSvgStyle;
  var ALetters: TArray<TSvgLetter>; var ACount: Integer; var ARuns: TArray<TSvgTextRun>);

  { 'x', the list of ANode }
  function Places(const AName: string; AAxis: TSvgAxis): TArray<Double>;
  begin
    Result := nil;
    for var Part in ANode.GetAttr(AName).Replace(',', ' ').Split([' '], TStringSplitOptions.ExcludeEmpty) do
      Result := Result + [LengthOf(Part, AStyle, AAxis, 0)];
  end;

begin
  var First := ACount;
  var OwnRun := -1;
  var Child := ANode.FirstChild;
  while Child <> nil do
  begin
    if Child.Kind in [dkPCData, dkCData] then
    begin
      if OwnRun < 0 then
      begin
        OwnRun := Length(ARuns);
        SetLength(ARuns, OwnRun + 1);
        ARuns[OwnRun].Declared := ADeclared;
        ARuns[OwnRun].Style := AStyle;
      end;
      for var Letter in Child.Value do
      begin
        var Blank := Letter <= ' ';
        if Blank and not AStyle.KeepsSpace and ((ACount = 0) or (ALetters[ACount - 1].Letter = ' ')) then
          Continue;
        if ACount = Length(ALetters) then
          SetLength(ALetters, Max(32, ACount * 2));
        ALetters[ACount] := Default(TSvgLetter);
        ALetters[ACount].Letter := if Blank then ' ' else Letter;
        ALetters[ACount].Run := OwnRun;
        Inc(ACount);
      end;
    end
    else if Child.Kind = dkElement then
    begin
      var Kind := KindOf(Child);
      if Kind = 'textPath' then
        Missing(Kind)
      else if ((Kind = 'tspan') or (Kind = 'a')) and (FDepth < MaxDepth) then
      begin
        var Declared: TSvgDeclared;
        var Style := Compute(Child, AStyle, Declared);
        if not SameText(Trim(Declared[spDisplay]), 'none') then
        begin
          { the letters are not written inside of this one }
          for var Prop := spFillRule to spOpacity do
            if Declared[Prop] = '' then
              Declared[Prop] := ADeclared[Prop];
          if Declared[spVisibility] = '' then
            Declared[spVisibility] := ADeclared[spVisibility];
          for var Prop in [spClipPath, spMask, spFilter, spBlend, spTransform] do
            Declared[Prop] := '';
          Inc(FDepth);
          CollectText(Child, Declared, Style, ALetters, ACount, ARuns);
          Dec(FDepth);
        end;
      end;
    end;
    Child := Child.Next;
  end;

  var Values := Places('x', saWidth);
  for var I := 0 to Min(High(Values), ACount - First - 1) do
    if not ALetters[First + I].HasX then
    begin
      ALetters[First + I].HasX := True;
      ALetters[First + I].X := Values[I];
    end;
  Values := Places('y', saHeight);
  for var I := 0 to Min(High(Values), ACount - First - 1) do
    if not ALetters[First + I].HasY then
    begin
      ALetters[First + I].HasY := True;
      ALetters[First + I].Y := Values[I];
    end;
  Values := Places('dx', saWidth);
  for var I := 0 to Min(High(Values), ACount - First - 1) do
    if not ALetters[First + I].HasDX then
    begin
      ALetters[First + I].HasDX := True;
      ALetters[First + I].DX := Values[I];
    end;
  Values := Places('dy', saHeight);
  for var I := 0 to Min(High(Values), ACount - First - 1) do
    if not ALetters[First + I].HasDY then
    begin
      ALetters[First + I].HasDY := True;
      ALetters[First + I].DY := Values[I];
    end;
end;

{ the letters as paths. AClip: in a clip path, that holds no groups }
procedure TSvgRewriter.WriteText(ANode: TXmlDomNode; const ADeclared: TSvgDeclared; const AStyle: TSvgStyle;
  const AMatrix: TSvgMatrix; AClip: Boolean);
begin
  if not Assigned(SvgTextOutline) then
  begin
    Missing('text');
    Exit;
  end;
  var Letters: TArray<TSvgLetter> := nil;
  var Runs: TArray<TSvgTextRun> := nil;
  var Count := 0;
  { what the group around them says is not said again }
  CollectText(ANode, Default(TSvgDeclared), AStyle, Letters, Count, Runs);
  if (Count > 0) and (Letters[Count - 1].Letter = ' ') and not Runs[Letters[Count - 1].Run].Style.KeepsSpace then
    Dec(Count);

  var X: Double := 0;
  var Y: Double := 0;
  var First := 0;
  while First < Count do
  begin
    { up to the next that has a place of its own: these are set at their start, middle or end }
    var After := First + 1;
    while (After < Count) and not Letters[After].HasX and not Letters[After].HasY do
      Inc(After);
    if Letters[First].HasX then
      X := Letters[First].X;
    if Letters[First].HasY then
      Y := Letters[First].Y;

    var Shapes: TArray<TSvgTextShape> := nil;
    var Starts: TArray<Integer> := nil;
    var Total: Double := 0;
    var Place := First;
    while Place < After do
    begin
      var Finish := Place + 1;
      while (Finish < After) and (Letters[Finish].Run = Letters[Place].Run) and not Letters[Finish].HasDX and
        not Letters[Finish].HasDY do
        Inc(Finish);
      var Text := '';
      SetLength(Text, Finish - Place);
      for var I := Place to Finish - 1 do
        Text[I - Place + 1] := Letters[I].Letter;
      var Shape := Default(TSvgTextShape);
      var Run := Letters[Place].Run;
      if (Runs[Run].Style.Font.Size > 0) and not SvgTextOutline(Text, Runs[Run].Style.Font, Shape) then
        Missing('text');
      Shapes := Shapes + [Shape];
      Starts := Starts + [Place];
      Total := Total + Shape.Width + Letters[Place].DX;
      Place := Finish;
    end;
    var Anchor := Runs[Letters[First].Run].Style.Anchor;
    if Anchor = 'middle' then
      X := X - Total / 2
    else if Anchor = 'end' then
      X := X - Total;

    for var I := 0 to High(Shapes) do
    begin
      X := X + Letters[Starts[I]].DX;
      Y := Y + Letters[Starts[I]].DY;
      var Run := Runs[Letters[Starts[I]].Run];
      if (Shapes[I].Path <> '') and not (AClip and Run.Style.Hidden) then
      begin
        var Lower: Double := case IndexStr(Run.Style.Baseline, ['middle', 'central', 'hanging', 'text-before-edge', 'text-top',
          'before-edge', 'text-after-edge', 'text-bottom', 'after-edge', 'ideographic']) of
          0: Shapes[I].XHeight / 2;
          1: (Shapes[I].Ascent - Shapes[I].Descent) / 2;
          2: Shapes[I].Ascent * 0.8;
          3..5: Shapes[I].Ascent;
          6..9: -Shapes[I].Descent;
        else
          0;
        if not AClip and ((PatternOf(Run.Style.Fill) <> nil) or (PatternOf(Run.Style.Stroke) <> nil)) then
          Missing('pattern');
        FOut.Append('<path');
        var Matrix := AMatrix.Times(TSvgMatrix.Move(X, Y + Lower - Run.Style.Raised));
        if AClip then
          Attribute('transform', Matrix.Text)
        else
          WriteStyle(Run.Declared, Run.Style, Matrix);
        Attribute('d', Shapes[I].Path);
        FOut.Append('/>');
      end;
      X := X + Shapes[I].Width;
    end;
    First := After;
  end;
end;
{$ENDREGION}

{$REGION 'functions'}
function SvgRewrite(const ASvg: string; AWidth, AHeight: Double; out APlain: string; out ANotDrawn: TArray<string>): Boolean;
begin
  APlain := '';
  ANotDrawn := nil;
  var Rewriter := autofree TSvgRewriter.Create;
  Result := Rewriter.Rewrite(ASvg, AWidth, AHeight);
  if not Result then
    Exit;
  APlain := Rewriter.Output.ToString;
  ANotDrawn := Rewriter.NotDrawn.ToArray;
end;

function SvgToPlain(const ASvg: string; AWidth, AHeight: Double): string;
begin
  var Ignored: TArray<string>;
  if SvgIsPlain(ASvg) or not SvgRewrite(ASvg, AWidth, AHeight, Result, Ignored) then
    Result := ASvg;
end;

function SvgNotDrawn(const ASvg: string): TArray<string>;
begin
  Result := nil;
  var Ignored: string;
  if not SvgIsPlain(ASvg) then
    SvgRewrite(ASvg, 0, 0, Ignored, Result);
end;
{$ENDREGION}

end.
