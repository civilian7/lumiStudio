unit LumiMigrate;

(* lumi migrate, the forms: a Delphi form (LumiDfm's tree) as the platform's form file. What has a counterpart is
  changed, what has none is left out and told with its line - nothing is guessed.

  The rules are data, bin\data\migrate\vcl.json, and a project's own over them (--rules). "classes" and "props" (by
  Delphi's class, "*": every class) name what is done:

    "drop"                    left out, not told: it says nothing here
    { "to": "Name" }          another class or property
    { "values": { a: b } }    another value
    { "style": "css-name" }   a color, in the control's Style
    { "css": { a: "x: y" } }  the declaration for a value, in Style
    { "dropIf": [a, b] }      dropped with these values, else on with the rest of the rule
    { "items": "P", "as": "V" }  the lines are a value of each item of the collection P
    { "flags": { a: "P.b" } } a set's names: into another set, "P=x" a property's value, "" nothing; "without": the
                              same for a name that is not in it
    { "text": true }          a name written as a text
    { "check": "text" }       kept and told: it may work differently
    { "report": "text" }      left out and told, unless a value above took it

  "Columns[].Title.Caption" is a property of a collection's items. A class may have "like", another class whose rules it
  has too (its counterpart's always). In "classes" a name may have a *: TFDPhys*. "use" is the class of the library a
  person would take - it is told, not written. { "adapter": "TEdit" }: the component keeps its name, as a class on TEdit
  that is made for the project (LumiAdapters). "palette" lists Delphi's components for the table (--list).

  "defaults" names what Delphi does not write - a property at its default - where the platform's default is another.

  A property without a rule is kept when the class has it (lumi form schema), else left out and told.

  Colors and fonts go to Style (docs: delphi-migrate); Delphi's defaults and what a control has from its form anyway
  are dropped, so that the platform's look shows. *)

interface

{$REGION 'uses'}
uses
  System.SysUtils, System.Classes, System.Generics.Collections, System.Json, LumiDfm, LumiAdapters, LumiTrace;
{$ENDREGION}

type
  TMigrateGrade = (mgCheck, mgTodo);

  { a thing a person looks at }
  TMigrateNote = record
    Grade: TMigrateGrade;
    { the .dfm and the line there (0: a binary form) }
    Source: string;
    Line: Integer;
    { the .form and the line there: the component's }
    Target: string;
    TargetLine: Integer;
    Component: string;
    { 'TClass.Property' or 'TClass': what the summary counts }
    Subject: string;
    Text: string;
  end;

  TMigrateFile = record
    Name: string;
    Data: TBytes;
  end;

  { a class of components as the rules see it }
  TCounterpart = record
    { its rule in "classes"; nil: none }
    Rule: TJsonObject;
    Dropped: Boolean;
    { the class in the form file and its schema; nil: not known }
    Name: string;
    Schema: TJsonObject;
    { the classes whose rules hold, the first the nearest }
    Chain: TArray<string>;
    { one of "known": a component that is not in the schema (TAction) }
    Listed: Boolean;
    { declared by the project, on the class before it in Chain }
    Own: Boolean;
    { the class of Chain an adapter is made for; '' none }
    Adapter: string;
    function Known: Boolean;
    { same, renamed, own (the project's), adapter, by hand (a class of the library a person takes), none, dropped, unknown }
    function State: string;
  end;

  { the components a project has, with what becomes of them }
  TComponentCount = class
  public
    Name: string;
    Count, Forms: Integer;
    { other components are on it }
    Holds: Boolean;
    LastForm: string;
    Properties: TStringList;
    constructor Create;
    destructor Destroy; override;
  end;

  { the rules with the schema: what becomes of a class }
  TMigrateRules = class
  private
    FRules, FClasses: TJsonObject;
    FDeclared: TDictionary<string, string>;
    FKnown: TDictionary<string, TCounterpart>;
    { what Hide took out of FDeclared }
    FHidden: TDictionary<string, string>;
    { what is said once in a run: a class of the project's, a property of it }
    FSaid: TStringList;
    { the names of the platform's enumerations }
    FTaken: TStringList;
    function Find(const AClass: string): TCounterpart;
    function IsOfPalette(const AClass: string): Boolean;
    { a class of the platform has the property, its own or its ancestors' }
    function PropertyIn(const AClass, AName: string): Boolean;
    function ClassRule(const AClass: string): string;
  public
    Adapters: TAdapters;
    { ADeclared: the classes the project's units declare (nil: none) }
    constructor Create(ARules, ASchema: TJsonObject; ADeclared: TDictionary<string, string>);
    destructor Destroy; override;
    function SchemaOf(const AClass: string; out AName: string): TJsonObject;
    function Resolve(const AClass: string): TCounterpart;
    { a class of Delphi's, by its own name: another of that name has to be seen to be meant }
    function IsDelphis(const AClass: string): Boolean;
    { classes the sources declare where the next form does not see them, until ShowAll }
    procedure Hide(const AClasses: TArray<string>);
    procedure ShowAll;
    { False: a class whose source is read, and neither it nor one it comes from there has the property. It is Delphi's }
    function MayHave(const AClass, AProperty: string): Boolean;
    { it, or one it comes from by the sources, declares the property: more than showing its ancestor's }
    function DeclaresItself(const AClass, AProperty: string): Boolean;
    { the type of a property a library's class, or one it comes from by the sources, declares; '' not known }
    function TypeOfProperty(const AClass, AProperty: string): string;
    { the class a library's comes from in the end, by the sources }
    function RootOf(const AClass: string): string;
    { a library's class that a table puts on a platform's class its source does not come from (a label of a maker's own,
      from TGraphicControl): that one's properties are not its own }
    function IsOnlyLike(const AFound: TCounterpart): Boolean;
    { "repeated" of the rules: what a component writes a second time in its own way ("TQR*": Size.Values beside Left and Width) }
    function IsRepeated(const AClass, AProperty: string): Boolean;
    { "lists": the numbers a component writes by itself, and the properties that take them one by one; nil: none }
    function ListRule(const AClass, AProperty: string): TJsonObject;
    { "ownPaint": it draws with its Font and Color, whatever its Style says }
    function PaintsItself(const AClass: string): Boolean;
    { what is to be done with a property of a class with these ancestors; False: no rule. ARule nil and ADropped: left out }
    function RuleOf(const AChain: TArray<string>; const AName: string; out ARule: TJsonObject; out ADropped: Boolean): Boolean;
    { AText has not been said yet; it has now }
    function First(const AText: string): Boolean;
    { a stand-in is made for the class }
    function IsAdapter(const AClass: string): Boolean;
    { AClass is ABase or comes from it }
    function Descends(const AClass, ABase: string): Boolean;
    { a class of ours for one nobody knows, by its name: TcxDBTextEdit; '' none }
    function Suggest(const AClass: string): string;
    { an adapter for each component nobody knows }
    procedure AdaptUnknown(AComponents: TObjectDictionary<string, TComponentCount>; AProjectClasses: TStrings; AHasSource: Boolean;
      const AIsFree: TFunc<string, Boolean>);
  end;

  { what a unit has to know about its form: names in small letters }
  TFormFacts = class
  public
    ClassName: string;
    { the class it comes from }
    Base: string;
    { the components' classes in the form file, '' for one that is not there, and Delphi's }
    Fields, Classes: TDictionary<string, string>;
    { components without a name in the .dfm: 'Name: Class;' with the one the form gives them }
    Added: TStringList;
    { a menu's items by their names, and the menu each is in }
    Items: TDictionary<string, string>;
    { those with a Style }
    Styled: TDictionary<string, Boolean>;
    constructor Create(const AClassName, ABase: string);
    destructor Destroy; override;
  end;

  TFormMigration = class
  private type
    TFont = record
      Family: string;
      { in px; 0: not set }
      Size: Double;
    end;
  private
    FRules: TJsonObject;
    FResolver: TMigrateRules;
    FChain: TArray<string>;
    FIsOnlyLike: Boolean;
    FOwn: Boolean;
    { the adapter whose properties are being written; nil: none }
    FAdapter: TAdapterClass;
    { every component on the form }
    FComponents: TStringList;
    { the class of the project's a form comes from, '' none }
    FRootBase: string;
    FProjectClasses: TStrings;
    FLines: TStringList;
    FSource, FTarget, FStem: string;
    FPixelsPerInch: Integer;
    FFormFont: TFont;
    FNames: TStringList;
    { the component being written }
    FComponent: string;
    FComponentLine: Integer;
    { the shapes made of pictures, and the file each is in }
    FShapes: TStringList;
    FShapeFiles: TArray<string>;
    { the image list with the pictures of the form's buttons: its name, their files }
    FButtonList: string;
    FButtonFiles: TArray<string>;
    { the largest side of a picture in it }
    FButtonSize: Integer;
    { the menu being read has an image list of its own; an item of it has a picture in the form's }
    FMenuHasImages, FMenuHasShapes: Boolean;
    procedure Note(AGrade: TMigrateGrade; ALine: Integer; const ASubject, AText: string);
    function SchemaOf(const AClass: string; out AName: string): TJsonObject;
    function PropertyOf(ASchema: TJsonObject; const AName: string): TJsonObject;
    function PathOf(ASchema: TJsonObject; const APath: string): TJsonObject;
    function HasRule(const AClass, AName: string): Boolean;
    function FindRule(const AName: string; out AClass, AKey: string): Boolean;
    procedure Normalize(AObject: TDfmObject; ASchema: TJsonObject);
    procedure ShareToolBar(ABar: TDfmObject);
    procedure NormalizeItems(AObject: TDfmObject; AProperty: TDfmProperty);
    procedure SplitFlags(AObject: TDfmObject; AIndex: Integer; ARule: TJsonObject);
    function Scaled(const AName: string; AValue: TDfmValue): string;
    function PlainValue(const AComponent, AName: string; AValue: TDfmValue; AIndent: Integer): string;
    function CheckedValue(AObject: TDfmObject; AProperty: TDfmProperty; const AName: string; AKind: TJsonObject;
      const ASubject: string; AIndent: Integer; out AText: string): Boolean;
    procedure ReadMenus(AParent: TDfmObject);
    function MenuItem(AItem: TDfmObject): TDfmValue;
    procedure FormSize(ARoot: TDfmObject);
    procedure AddDefaults(AObject: TDfmObject);
    procedure WriteProperties(AObject: TDfmObject; const AClass: string; ASchema: TJsonObject; AIsRoot: Boolean; AIndent: Integer);
    procedure WriteObject(AObject: TDfmObject; AIndent: Integer);
    procedure WriteChildren(AObject: TDfmObject; AIndent: Integer);
    { a picture as shapes in a file beside the form; '': there is nothing in it }
    function ShapeFile(const APicture: TPointPicture): string;
    function UsesGlyph(const AName: string): Boolean;
    procedure ShapeGlyph(AObject: TDfmObject; ASchema: TJsonObject);
    { the place of a small picture in that image list, put there when it is new; -1: it is none, or too large.
      ASide: its larger side }
    function ShapeIndex(const AData: TBytes; AStates: Integer; out ASide: Integer): Integer;
    function ImagesOf(AObject: TDfmObject): TArray<string>;
    procedure WriteImages(const AFiles: TArray<string>; AIndent: Integer);
    procedure WriteUnknown(AObject: TDfmObject; AIndent: Integer);
  public
    Notes: TList<TMigrateNote>;
    { the form's unit: the parameters of its handlers }
    UnitText: string;
    { filled in when it is given }
    Facts: TFormFacts;
    { the stand-in for the class the form comes from; nil: none }
    BaseAdapter: TAdapterClass;
    Files: TArray<TMigrateFile>;
    { properties of the project's own base form, kept: the design host does not know them }
    RootKept: TArray<string>;
    { properties and components carried over, and those left out without a word }
    Carried, Dropped: Integer;
    { ASchema: lumi form schema's answer; AProjectClasses: the project's own forms and frames }
    constructor Create(ARules: TJsonObject; AResolver: TMigrateRules; AProjectClasses: TStrings);
    destructor Destroy; override;
    { the form's text. AAncestor: the class its own comes from in the unit ('': not known) }
    function Convert(ARoot: TDfmObject; const ASource, ATarget, AAncestor: string): string;
  end;

{ AInto with AFrom's rules over it: an entry of AFrom replaces the one of the same name }
procedure MergeRules(AInto, AFrom: TJsonObject);

{ the class AClass comes from in the unit's text ('': not declared there) }
function AncestorIn(const AUnitText, AClass: string): string;

{ the classes a unit's text declares: the name in small letters, the base }
procedure ReadDeclarations(const AUnitText: string; ADeclared: TDictionary<string, string>);

{ the components of a form, counted by class into AComponents (TComponentCount by name) }
procedure CountComponents(ARoot: TDfmObject; const AForm: string; AComponents: TObjectDictionary<string, TComponentCount>);

{ a project's table: "classes" those nobody decided about yet, for a person to fill in "to"; "components" all of them.
  AOwn: the table as it is (nil: none); what is decided there stays }
function ProjectTable(AComponents: TObjectDictionary<string, TComponentCount>; AResolver: TMigrateRules; AProjectClasses: TStrings; AOwn: TJsonObject): TJsonObject;

{ a color of a .dfm (a name or a number) as CSS; '' none (clNone, clDefault) }
function CssColorOf(const AColor: string): string;
{ the name of an entry whatever its case, as the rules spell it; '' none }
function SpelledAs(AEntries: TJsonObject; const AName: string): string;

implementation

{$REGION 'uses'}
uses
  System.Math, Insight.Lexer;
{$ENDREGION}

type
  TNamedNumber = record
    Name: string;
    Value: Integer;
    Css: string;
  end;

const
  { Windows' colors: the system's by their index, with the CSS system color nearest to it }
  Colors: array[0..52] of TNamedNumber = (
    (Name: 'clScrollBar'; Value: Integer($FF000000); Css: 'ButtonFace'), (Name: 'clBackground'; Value: Integer($FF000001); Css: 'Canvas'),
    (Name: 'clActiveCaption'; Value: Integer($FF000002); Css: 'Highlight'), (Name: 'clInactiveCaption'; Value: Integer($FF000003); Css: 'ButtonFace'),
    (Name: 'clMenu'; Value: Integer($FF000004); Css: 'Canvas'), (Name: 'clWindow'; Value: Integer($FF000005); Css: 'Field'),
    (Name: 'clWindowFrame'; Value: Integer($FF000006); Css: 'ButtonBorder'), (Name: 'clMenuText'; Value: Integer($FF000007); Css: 'CanvasText'),
    (Name: 'clWindowText'; Value: Integer($FF000008); Css: 'CanvasText'), (Name: 'clCaptionText'; Value: Integer($FF000009); Css: 'CanvasText'),
    (Name: 'clActiveBorder'; Value: Integer($FF00000A); Css: 'ButtonBorder'), (Name: 'clInactiveBorder'; Value: Integer($FF00000B); Css: 'ButtonBorder'),
    (Name: 'clAppWorkSpace'; Value: Integer($FF00000C); Css: 'ButtonFace'), (Name: 'clHighlight'; Value: Integer($FF00000D); Css: 'Highlight'),
    (Name: 'clHighlightText'; Value: Integer($FF00000E); Css: 'HighlightText'), (Name: 'clBtnFace'; Value: Integer($FF00000F); Css: 'ButtonFace'),
    (Name: 'clBtnShadow'; Value: Integer($FF000010); Css: 'ButtonBorder'), (Name: 'clGrayText'; Value: Integer($FF000011); Css: 'GrayText'),
    (Name: 'clBtnText'; Value: Integer($FF000012); Css: 'ButtonText'), (Name: 'clInactiveCaptionText'; Value: Integer($FF000013); Css: 'GrayText'),
    (Name: 'clBtnHighlight'; Value: Integer($FF000014); Css: 'Canvas'), (Name: 'cl3DDkShadow'; Value: Integer($FF000015); Css: 'ButtonBorder'),
    (Name: 'cl3DLight'; Value: Integer($FF000016); Css: 'ButtonFace'), (Name: 'clInfoText'; Value: Integer($FF000017); Css: 'CanvasText'),
    (Name: 'clInfoBk'; Value: Integer($FF000018); Css: 'Canvas'), (Name: 'clHotLight'; Value: Integer($FF00001A); Css: 'LinkText'),
    (Name: 'clGradientActiveCaption'; Value: Integer($FF00001B); Css: 'Highlight'), (Name: 'clGradientInactiveCaption'; Value: Integer($FF00001C); Css: 'ButtonFace'),
    (Name: 'clMenuHighlight'; Value: Integer($FF00001D); Css: 'Highlight'), (Name: 'clMenuBar'; Value: Integer($FF00001E); Css: 'ButtonFace'),
    (Name: 'clBlack'; Value: $000000; Css: ''), (Name: 'clMaroon'; Value: $000080; Css: ''), (Name: 'clGreen'; Value: $008000; Css: ''),
    (Name: 'clOlive'; Value: $008080; Css: ''), (Name: 'clNavy'; Value: $800000; Css: ''), (Name: 'clPurple'; Value: $800080; Css: ''),
    (Name: 'clTeal'; Value: $808000; Css: ''), (Name: 'clGray'; Value: $808080; Css: ''), (Name: 'clSilver'; Value: $C0C0C0; Css: ''),
    (Name: 'clRed'; Value: $0000FF; Css: ''), (Name: 'clLime'; Value: $00FF00; Css: ''), (Name: 'clYellow'; Value: $00FFFF; Css: ''),
    (Name: 'clBlue'; Value: $FF0000; Css: ''), (Name: 'clFuchsia'; Value: $FF00FF; Css: ''), (Name: 'clAqua'; Value: $FFFF00; Css: ''),
    (Name: 'clWhite'; Value: $FFFFFF; Css: ''), (Name: 'clMoneyGreen'; Value: $C0DCC0; Css: ''), (Name: 'clSkyBlue'; Value: $F0CAA6; Css: ''),
    (Name: 'clCream'; Value: $F0FBFF; Css: ''), (Name: 'clMedGray'; Value: $A4A0A0; Css: ''), (Name: 'clNone'; Value: $1FFFFFFF; Css: ''),
    (Name: 'clDefault'; Value: $20000000; Css: ''), (Name: 'clBtnFaceText'; Value: Integer($FF000012); Css: 'ButtonText'));

  Cursors: array[0..21] of TNamedNumber = (
    (Name: 'crDefault'; Value: 0), (Name: 'crNone'; Value: -1), (Name: 'crArrow'; Value: -2), (Name: 'crCross'; Value: -3),
    (Name: 'crIBeam'; Value: -4), (Name: 'crSize'; Value: -22), (Name: 'crSizeNESW'; Value: -6), (Name: 'crSizeNS'; Value: -7),
    (Name: 'crSizeNWSE'; Value: -8), (Name: 'crSizeWE'; Value: -9), (Name: 'crUpArrow'; Value: -10), (Name: 'crHourGlass'; Value: -11),
    (Name: 'crDrag'; Value: -12), (Name: 'crNoDrop'; Value: -13), (Name: 'crHSplit'; Value: -14), (Name: 'crVSplit'; Value: -15),
    (Name: 'crMultiDrag'; Value: -16), (Name: 'crSQLWait'; Value: -17), (Name: 'crNo'; Value: -18), (Name: 'crAppStart'; Value: -19),
    (Name: 'crHelp'; Value: -20), (Name: 'crHandPoint'; Value: -21));


  Charsets: array[0..9] of TNamedNumber = (
    (Name: 'ANSI_CHARSET'; Value: 0), (Name: 'DEFAULT_CHARSET'; Value: 1), (Name: 'SYMBOL_CHARSET'; Value: 2),
    (Name: 'SHIFTJIS_CHARSET'; Value: 128), (Name: 'HANGEUL_CHARSET'; Value: 129), (Name: 'JOHAB_CHARSET'; Value: 130),
    (Name: 'GB2312_CHARSET'; Value: 134), (Name: 'CHINESEBIG5_CHARSET'; Value: 136), (Name: 'EASTEUROPE_CHARSET'; Value: 238),
    (Name: 'OEM_CHARSET'; Value: 255));

  { what a designer wrote for itself }
  DesignerProperties: array[0..5] of string = ('PixelsPerInch', 'TextHeight', 'DesignInfo', 'DesignSize', 'OldCreateOrder', 'IsControl');
  { measured in the pixels of the screen the form was made on }
  ScaledProperties: array[0..15] of string = ('DefaultColWidth', 'DefaultRowHeight', 'Left', 'Top', 'Width', 'Height', 'ClientWidth', 'ClientHeight', 'ItemHeight', 'BorderWidth',
    'MinWidth', 'MinHeight', 'MaxWidth', 'MaxHeight', 'Right', 'Bottom');
  { the fonts Delphi gives a form by itself }
  DefaultFonts: array[0..8] of string = ('Tahoma', 'MS Sans Serif', 'MS Shell Dlg', 'MS Shell Dlg 2', 'Segoe UI', 'Malgun Gothic',
    '맑은 고딕', '굴림', 'Gulim');
  { a menu item's properties the platform's has by the same name }
  ItemProperties: array[0..11] of string = ('Action', 'Caption', 'Checked', 'Default', 'Enabled', 'GroupIndex', 'Hint', 'ImageIndex', 'RadioItem',
    'Tag', 'Visible', 'OnClick');

function IsIn(const AText: string; const AList: array of string): Boolean;
begin
  for var Item in AList do
    if SameText(Item, AText) then
      Exit(True);
  Result := False;
end;

function NumberNamed(const AName: string; const AList: array of TNamedNumber; out AValue: Integer): Boolean;
begin
  AValue := 0;
  for var Item in AList do
    if SameText(Item.Name, AName) then
    begin
      AValue := Item.Value;
      Exit(True);
    end;
  Result := False;
end;

function CssColorOf(const AColor: string): string;
begin
  Result := '';
  var Value: Integer;
  if not NumberNamed(AColor, Colors, Value) then
  begin
    var Wide: Int64;
    if not TryStrToInt64(AColor, Wide) then
      Exit;
    Value := Integer(Wide and $FFFFFFFF);
  end;
  if (Value = $1FFFFFFF) or (Value = $20000000) then
    Exit;
  for var Item in Colors do
    if (Item.Value = Value) and (Item.Css <> '') then
      Exit(Item.Css);
  { blue, green, red }
  Result := LowerCase(Format('#%.2x%.2x%.2x', [Value and $FF, (Value shr 8) and $FF, (Value shr 16) and $FF]));
end;

procedure ReadDeclarations(const AUnitText: string; ADeclared: TDictionary<string, string>);
begin
  var Tokens := Tokenize(AUnitText);

  { what the class declares itself, as 'class.member'; AFrom: behind the word class }
  var ReadMembers := procedure(const AClass: string; AFrom: Integer)
    begin
      var At := AFrom;
      if Tokens[At].IsWord('(') then
        while (At < High(Tokens)) and not Tokens[At].IsWord(')') do
          Inc(At);
      if Tokens[At].IsWord(')') and Tokens[Min(At + 1, High(Tokens))].IsWord(';') then
        Exit;

      var Depth := 1;
      while (At < High(Tokens) - 1) and (Depth > 0) do
      begin
        if Tokens[At].IsWord('record') then
          Inc(Depth)
        else if Tokens[At].IsWord('end') then
          Dec(Depth)
        { "property Name;" only shows what the ancestor has: 'class.member^' }
        else if (Depth = 1) and ((Tokens[At].IsWord('property') and not Tokens[At + 2].IsWord(';')) or Tokens[At].IsWord('function') or
          Tokens[At].IsWord('procedure')) and (Tokens[At + 1].Kind = tkIdentifier) then
          { a property with its type }
          ADeclared.AddOrSetValue(LowerCase(AClass + '.' + Tokens[At + 1].Text),
            if Tokens[At].IsWord('property') and Tokens[At + 2].IsWord(':') then Tokens[Min(At + 3, High(Tokens))].Text else '')
        else if (Depth = 1) and Tokens[At].IsWord('property') then
          ADeclared.AddOrSetValue(LowerCase(AClass + '.' + Tokens[At + 1].Text + '^'), '');
        Inc(At);
      end;
    end;

  for var I := 0 to High(Tokens) - 4 do
    if Tokens[I + 2].IsWord('class') and Tokens[I + 1].IsWord('=') and Tokens[I + 3].IsWord('(') and
      not SameText(Tokens[I].Text, Tokens[I + 4].Text) then
    begin
      { Vcl.StdCtrls.TEdit: the last name }
      var Last := I + 4;
      while (Last + 2 <= High(Tokens)) and Tokens[Last + 1].IsWord('.') do
        Inc(Last, 2);
      { the first says it: a later one of the same name is another unit's, for itself }
      if not SameText(Tokens[I].Text, Tokens[Last].Text) and not ADeclared.ContainsKey(LowerCase(Tokens[I].Text)) then
      begin
        ADeclared.Add(LowerCase(Tokens[I].Text), Tokens[Last].Text);
        ReadMembers(Tokens[I].Text, I + 3);
      end;
    end
    { one without an ancestor; not "class;", which only announces it, nor "class of" }
    else if Tokens[I + 2].IsWord('class') and Tokens[I + 1].IsWord('=') and (Tokens[I].Kind = tkIdentifier) and (Tokens[I + 3].Kind = tkIdentifier) and
      not Tokens[I + 3].IsWord('of') and not Tokens[I + 3].IsWord('helper') and not ADeclared.ContainsKey(LowerCase(Tokens[I].Text)) then
    begin
      ADeclared.Add(LowerCase(Tokens[I].Text), 'TObject');
      ReadMembers(Tokens[I].Text, I + 3);
    end;
end;

function AncestorIn(const AUnitText, AClass: string): string;
begin
  var Tokens := Tokenize(AUnitText);
  for var I := 0 to High(Tokens) - 4 do
    if Tokens[I].IsWord(AClass) and Tokens[I + 1].IsWord('=') and Tokens[I + 2].IsWord('class') and Tokens[I + 3].IsWord('(') then
      Exit(Tokens[I + 4].Text);
  Result := '';
end;

{ an entry of a project's table that is not decided yet says nothing }
function Undecided(AEntry: TJsonObject): Boolean;
begin
  Result := (AEntry.S['to'] = '') and (AEntry.S['report'] = '') and (AEntry.S['like'] = '') and (AEntry.S['adapter'] = '');
end;

procedure MergeRules(AInto, AFrom: TJsonObject);
begin
  for var I := 0 to AFrom.Count - 1 do
  begin
    var Name := AFrom.Names[I];
    { "classes", "props" and a class of "props" are joined; an action is whole }
    if (AFrom.Types[Name] = jdtObject) and (AInto.Types[Name] = jdtObject) and IsIn(Name, ['classes', 'props']) then
    begin
      var Into := AInto.O[Name];
      var From := AFrom.O[Name];
      for var J := 0 to From.Count - 1 do
      begin
        var Key := From.Names[J];
        if SameText(Name, 'props') and (Into.Types[Key] = jdtObject) and (From.Types[Key] = jdtObject) then
        begin
          var Properties := From.O[Key];
          for var K := 0 to Properties.Count - 1 do
            if Properties.Types[Properties.Names[K]] = jdtObject then
              Into.O[Key].O[Properties.Names[K]] := Properties.O[Properties.Names[K]].Clone
            else
              Into.O[Key].S[Properties.Names[K]] := Properties.S[Properties.Names[K]];
        end
        else if SameText(Name, 'classes') and (From.Types[Key] = jdtObject) and Undecided(From.O[Key]) then
          Continue
        else if From.Types[Key] = jdtObject then
          Into.O[Key] := From.O[Key].Clone
        else
          Into.S[Key] := From.S[Key];
      end;
    end
    else if (AFrom.Types[Name] = jdtArray) and (AInto.Types[Name] = jdtArray) then
      for var J := 0 to AFrom.A[Name].Count - 1 do
        AInto.A[Name].Add(AFrom.A[Name].S[J])
    else if AFrom.Types[Name] = jdtObject then
      AInto.O[Name] := AFrom.O[Name].Clone;
  end;
end;

{ ---- values ---- }

function Pad(AIndent: Integer): string;
begin
  Result := StringOfChar(' ', AIndent * 2);
end;

function Quote(const AText: string): string;
begin
  Result := '"';
  for var Letter in AText do
    case Letter of
      '"': Result := Result + '\"';
      '\': Result := Result + '\\';
      #9: Result := Result + '\t';
      #10: Result := Result + '\n';
      #13: ;
    else
      if Letter < ' ' then
        Result := Result + '\u{' + IntToHex(Ord(Letter), 4) + '}'
      else
        Result := Result + Letter;
    end;
  Result := Result + '"';
end;

{ a text of one line, or a block (no escapes in it); AIndent the property's }
function TextValue(const AText: string; AIndent: Integer): string;
begin
  if (Pos(#10, AText) = 0) or (Pos('"""', AText) > 0) then
    Exit(Quote(AText));
  var Lines := AText.Replace(#13, '').Split([#10]);
  Result := '"""' + #10;
  for var Line in Lines do
    Result := Result + (if Line <> '' then Pad(AIndent + 1) else '') + Line + #10;
  Result := Result + Pad(AIndent + 1) + '"""';
end;

function ListText(AValue: TDfmValue): string;
begin
  Result := '';
  for var I := 0 to AValue.Items.Count - 1 do
    Result := Result + (if I > 0 then #10 else '') + AValue.Items[I].Text;
end;

function PictureExtension(const AData: TBytes; AAt: Integer): string;

  function Starts(const ASignature: array of Byte): Boolean;
  begin
    if AAt + Length(ASignature) > Length(AData) then
      Exit(False);
    for var I := 0 to High(ASignature) do
      if AData[AAt + I] <> ASignature[I] then
        Exit(False);
    Result := True;
  end;

begin
  Result := if Starts([$89, $50, $4E, $47]) then 'png' else if Starts([$42, $4D]) then 'bmp' else if Starts([$FF, $D8, $FF]) then 'jpg'
    else if Starts([$47, $49, $46, $38]) then 'gif' else if Starts([0, 0, 1, 0]) then 'ico' else '';
end;

{ the picture file in a .dfm's binary data: itself, a TBitmap's (its size before it), a TPicture's (its graphic's
  class before that) }
function PictureIn(const AData: TBytes; out AExtension: string): TBytes;
begin
  Result := nil;
  var Start := 0;
  AExtension := PictureExtension(AData, 0);
  if (AExtension = '') and (Length(AData) > 2) and (AData[0] in [2..63]) and (AData[1] = Ord('T')) then
  begin
    Start := AData[0] + 1;
    AExtension := PictureExtension(AData, Start);
  end;
  if AExtension = '' then
  begin
    Inc(Start, 4);
    AExtension := PictureExtension(AData, Start);
  end;
  if AExtension <> '' then
    Result := Copy(AData, Start, Length(AData) - Start);
end;

{ a bitmap file as the platform reads it: 24 bits a point, or 32 with the points that are seen through. AGlyphs: that
  many pictures side by side (a button's states), of which the first is taken; 0: no glyph. A glyph is seen through where it has the color of its
  lowest left point. nil: a bitmap this does not read (compressed) }
function PointsOf(const AData: TBytes; AGlyphs: Integer; out APicture: TPointPicture): Boolean;

  function Whole(AAt, ACount: Integer): Cardinal;
  begin
    Result := 0;
    for var I := ACount - 1 downto 0 do
      Result := (Result shl 8) or AData[AAt + I];
  end;

  { the value of a mask's bits as 0..255 }
  function Part(AValue, AMask: Cardinal): Byte;
  begin
    if AMask = 0 then
      Exit(0);
    while (AMask and 1) = 0 do
    begin
      AMask := AMask shr 1;
      AValue := AValue shr 1;
    end;
    Result := Byte(UInt64(AValue and AMask) * 255 div AMask);
  end;

begin
  Result := False;
  APicture := Default(TPointPicture);
  if (Length(AData) < 54) or (Whole(14, 4) < 40) then
    Exit;
  var DataAt := Integer(Whole(10, 4));
  var HeaderSize := Integer(Whole(14, 4));
  var FullWidth := Integer(Whole(18, 4));
  var SignedHeight := Integer(Whole(22, 4));
  var RowCount := Abs(SignedHeight);
  var Bits := Integer(Whole(28, 2));
  var Compression := Whole(30, 4);
  if not (Bits in [1, 4, 8, 16, 24, 32]) or not ((Compression = 0) or ((Compression = 3) and (Bits in [16, 32]))) then
    Exit;
  var RowBytes := (Int64(FullWidth) * Bits + 31) div 32 * 4;
  if (FullWidth <= 0) or (RowCount <= 0) or (FullWidth > 32767) or (RowCount > 32767) or (DataAt < 54) or (DataAt + RowBytes * RowCount > Length(AData)) then
    Exit;

  { what stands in 16 bits when nothing says it: 5 bits each }
  var MaskRed: Cardinal := if Bits = 16 then $7C00 else $FF0000;
  var MaskGreen: Cardinal := if Bits = 16 then $03E0 else $FF00;
  var MaskBlue: Cardinal := if Bits = 16 then $001F else $FF;
  if (Compression = 3) and (Length(AData) >= 66) then
  begin
    MaskRed := Whole(54, 4);
    MaskGreen := Whole(58, 4);
    MaskBlue := Whole(62, 4);
  end;

  var Width := if (AGlyphs > 1) and (FullWidth mod AGlyphs = 0) then FullWidth div AGlyphs else FullWidth;
  var Points: TArray<Cardinal> := nil;
  SetLength(Points, Width * RowCount);
  var HasAlpha := False;
  for var Row := 0 to RowCount - 1 do
    for var Column := 0 to Width - 1 do
    begin
      var RowAt := DataAt + Integer(RowBytes) * Row;
      var Point: Cardinal := 0;
      if Bits <= 8 then
      begin
        var Shift := 8 - Bits - (Column * Bits) mod 8;
        var Color := 14 + HeaderSize + 4 * ((AData[RowAt + Column * Bits div 8] shr Shift) and ((1 shl Bits) - 1));
        Point := if Color + 4 <= DataAt then Whole(Color, 3) else 0;
      end
      else if Bits = 24 then
        Point := Whole(RowAt + Column * 3, 3)
      else
      begin
        var Value := Whole(RowAt + Column * (Bits div 8), Bits div 8);
        Point := (Cardinal(Part(Value, MaskRed)) shl 16) or (Cardinal(Part(Value, MaskGreen)) shl 8) or Part(Value, MaskBlue);
        if (Bits = 32) and (Compression = 0) then
          Point := Point or (Value and $FF000000);
      end;
      HasAlpha := HasAlpha or ((Point shr 24) <> 0);
      Points[(if SignedHeight > 0 then RowCount - 1 - Row else Row) * Width + Column] := Point;
    end;

  if (AGlyphs > 0) and not HasAlpha then
  begin
    var Clear := Points[(RowCount - 1) * Width];
    for var I := 0 to High(Points) do
      if Points[I] <> Clear then
        Points[I] := Points[I] or $FF000000;
  end;
  APicture.Width := Width;
  APicture.Height := RowCount;
  APicture.Points := Points;
  Result := True;
end;

{ the points as a bitmap the platform reads: 24 bits, or 32 with how much each is seen when one is }
function PlainBitmap(const APicture: TPointPicture): TBytes;

  procedure Put(AAt: Integer; AValue: Cardinal; ACount: Integer);
  begin
    for var I := 0 to ACount - 1 do
      Result[AAt + I] := Byte(AValue shr (8 * I));
  end;

begin
  Result := nil;
  var HasAlpha := False;
  for var Point in APicture.Points do
    HasAlpha := HasAlpha or ((Point shr 24) <> 0);
  var Width := APicture.Width;
  var RowCount := APicture.Height;

  var Size := if HasAlpha then 4 else 3;
  var OutRow := (Width * Size + 3) div 4 * 4;
  SetLength(Result, 54 + OutRow * RowCount);
  FillChar(Result[0], Length(Result), 0);
  Result[0] := Ord('B');
  Result[1] := Ord('M');
  Put(2, Length(Result), 4);
  Put(10, 54, 4);
  Put(14, 40, 4);
  Put(18, Width, 4);
  Put(22, RowCount, 4);
  Put(26, 1, 2);
  Put(28, Size * 8, 2);
  Put(34, OutRow * RowCount, 4);
  for var Row := 0 to RowCount - 1 do
    for var Column := 0 to Width - 1 do
      { from the lowest row up }
      Put(54 + OutRow * Row + Column * Size, APicture.Points[(RowCount - 1 - Row) * Width + Column], Size);
end;

{ Delphi's TShortCut: a virtual key in the low byte, Shift $2000, Ctrl $4000, Alt $8000 }
function ShortCutText(ACode: Integer): string;
begin
  var Key := ACode and $FF;
  var Name := case Key of
    8: 'BkSp'; 9: 'Tab'; 13: 'Enter'; 27: 'Esc'; 32: 'Space'; 33: 'PgUp'; 34: 'PgDn'; 35: 'End'; 36: 'Home'; 37: 'Left';
    38: 'Up'; 39: 'Right'; 40: 'Down'; 45: 'Ins'; 46: 'Del'; 106: 'Num *'; 107: 'Num +'; 109: 'Num -'; 111: 'Num /';
    187: '+'; 188: ','; 189: '-'; 190: '.'; 191: '/'
    else if (Key in [48..57]) or (Key in [65..90]) then string(Char(Key)) else if Key in [112..135] then 'F' + IntToStr(Key - 111)
      else if Key in [96..105] then 'Num ' + IntToStr(Key - 96) else '';
  if Name = '' then
    Exit('');
  Result := (if (ACode and $2000) <> 0 then 'Shift+' else '') + (if (ACode and $4000) <> 0 then 'Ctrl+' else '') +
    (if (ACode and $8000) <> 0 then 'Alt+' else '') + Name;
end;

{ ---- classes ---- }

function TCounterpart.Known: Boolean;
begin
  Result := Assigned(Schema);
end;

function TCounterpart.State: string;
begin
  if Dropped then
    Exit('dropped');
  if Assigned(Rule) and (Rule.S['report'] <> '') then
    Exit(if Rule.S['use'] <> '' then 'by hand' else 'none');
  if (Schema = nil) and not Listed then
    Exit('unknown');
  if Adapter <> '' then
    Exit('adapter');
  if Own then
    Exit('own');
  Result := if SameText(Name, Chain[0]) then 'same' else 'renamed';
end;

constructor TMigrateRules.Create(ARules, ASchema: TJsonObject; ADeclared: TDictionary<string, string>);
begin
  inherited Create;
  FRules := ARules;
  FClasses := ASchema.O['classes'];
  FDeclared := ADeclared;
  FKnown := TDictionary<string, TCounterpart>.Create;
  FHidden := TDictionary<string, string>.Create;
  FSaid := TStringList.Create;
  FSaid.Sorted := True;
  FTaken := TStringList.Create;
  FTaken.Sorted := True;
  for var I := 0 to FClasses.Count - 1 do
  begin
    var Properties := FClasses.O[FClasses.Names[I]].A['props'];
    for var J := 0 to Properties.Count - 1 do
      if Properties.O[J].Types['values'] = jdtArray then
        for var K := 0 to Properties.O[J].A['values'].Count - 1 do
          FTaken.Add(LowerCase(Properties.O[J].A['values'].S[K]));
  end;
  Adapters := TAdapters.Create(FTaken);
end;

destructor TMigrateRules.Destroy;
begin
  Adapters.Free;
  FTaken.Free;
  FKnown.Free;
  FHidden.Free;
  FSaid.Free;
  inherited;
end;

function TMigrateRules.RuleOf(const AChain: TArray<string>; const AName: string; out ARule: TJsonObject; out ADropped: Boolean): Boolean;
begin
  ARule := nil;
  ADropped := False;
  var Rules := FRules.O['props'];
  var Classes := AChain;
  var Next := 0;
  while Next <= Length(Classes) do
  begin
    { what holds for every class comes last }
    var Name := if Next < Length(Classes) then Classes[Next] else '*';
    if Rules.Types[Name] = jdtObject then
    begin
      var Entries := Rules.O[Name];
      for var I := 0 to Entries.Count - 1 do
        if SameText(Entries.Names[I], AName) and not SameText(AName, 'like') then
        begin
          if Entries.Types[Entries.Names[I]] = jdtObject then
            ARule := Entries.O[Entries.Names[I]]
          else
            ADropped := True;
          Exit(True);
        end;
      if (Entries.Types['like'] = jdtString) and (Length(Classes) < 12) and (Name <> '*') then
        Classes := Classes + [Entries.S['like']];
    end;
    { a class of the project or its library declares it itself: not the member of ours. By the sources, since the chain
      may go on with a class that is only like it }
    if Assigned(FDeclared) then
    begin
      var Ancestor := Name;
      for var Depth := 0 to 20 do
      begin
        if FDeclared.ContainsKey(LowerCase(Ancestor + '.' + AName.Split(['.'])[0])) then
          Exit(False);
        { a variable of its own: an "out" is emptied before the key is read }
        var Above: string;
        if not FDeclared.TryGetValue(LowerCase(Ancestor), Above) then
          Break;
        Ancestor := Above;
      end;
    end;
    Inc(Next);
  end;
  Result := False;
end;

function TMigrateRules.First(const AText: string): Boolean;
begin
  Result := FSaid.IndexOf(AText) < 0;
  if Result then
    FSaid.Add(AText);
end;

function TMigrateRules.IsAdapter(const AClass: string): Boolean;
begin
  for var Item in Adapters.Classes do
    if SameText(Item.Name, AClass) then
      Exit(True);
  Result := False;
end;

function TMigrateRules.Descends(const AClass, ABase: string): Boolean;
begin
  var Current := AClass;
  for var Depth := 0 to 20 do
  begin
    if SameText(Current, ABase) then
      Exit(True);
    var Declared: string;
    if not Assigned(FDeclared) or not FDeclared.TryGetValue(LowerCase(Current), Declared) then
      Exit(False);
    Current := Declared;
  end;
  Result := False;
end;

function TMigrateRules.DeclaresItself(const AClass, AProperty: string): Boolean;
begin
  Result := False;
  if not Assigned(FDeclared) then
    Exit;
  var Name := AClass;
  for var Depth := 0 to 30 do
  begin
    if FDeclared.ContainsKey(LowerCase(Name + '.' + AProperty)) then
      Exit(True);
    var Above: string;
    if not FDeclared.TryGetValue(LowerCase(Name), Above) then
      Break;
    Name := Above;
  end;
end;

function TMigrateRules.TypeOfProperty(const AClass, AProperty: string): string;
begin
  Result := '';
  if not Assigned(FDeclared) then
    Exit;
  var Name := AClass;
  for var Depth := 0 to 30 do
  begin
    if FDeclared.TryGetValue(LowerCase(Name + '.' + AProperty), Result) then
      Exit;
    var Above: string;
    if not FDeclared.TryGetValue(LowerCase(Name), Above) then
      Exit('');
    Name := Above;
  end;
end;

function TMigrateRules.RootOf(const AClass: string): string;
begin
  Result := AClass;
  for var Depth := 0 to 30 do
  begin
    var Above: string;
    if not Assigned(FDeclared) or not FDeclared.TryGetValue(LowerCase(Result), Above) or (Above = '') then
      Break;
    Result := Above;
  end;
end;

{ a name, or one that begins so (TQR*) }
function IsMeant(const APattern, AClass: string): Boolean;
begin
  Result := if APattern.EndsWith('*') then AClass.StartsWith(Copy(APattern, 1, Length(APattern) - 1), True) else SameText(APattern, AClass);
end;

function TMigrateRules.ListRule(const AClass, AProperty: string): TJsonObject;
begin
  Result := nil;
  var Patterns := FRules.O['lists'];
  for var I := 0 to Patterns.Count - 1 do
    if IsMeant(Patterns.Names[I], AClass) then
    begin
      var Name := SpelledAs(Patterns.O[Patterns.Names[I]], AProperty);
      if Name <> '' then
        Exit(Patterns.O[Patterns.Names[I]].O[Name]);
    end;
end;

function TMigrateRules.PaintsItself(const AClass: string): Boolean;
begin
  Result := False;
  for var I := 0 to FRules.A['ownPaint'].Count - 1 do
    Result := Result or IsMeant(FRules.A['ownPaint'].S[I], AClass);
end;

function TMigrateRules.IsRepeated(const AClass, AProperty: string): Boolean;
begin
  Result := False;
  var Patterns := FRules.O['repeated'];
  for var I := 0 to Patterns.Count - 1 do
  begin
    var Pattern := Patterns.Names[I];
    if IsMeant(Pattern, AClass) then
      for var J := 0 to Patterns.A[Pattern].Count - 1 do
        if SameText(Patterns.A[Pattern].S[J], AProperty) then
          Exit(True);
  end;
end;

function TMigrateRules.IsDelphis(const AClass: string): Boolean;
begin
  Result := (SpelledAs(FClasses, AClass) <> '') or (SpelledAs(FRules.O['classes'], AClass) <> '');
end;

procedure TMigrateRules.Hide(const AClasses: TArray<string>);
begin
  if Length(AClasses) = 0 then
    Exit;
  for var Pair in FDeclared do
    for var Name in AClasses do
      if SameText(Pair.Key.Split(['.'])[0], Name) then
        FHidden.AddOrSetValue(Pair.Key, Pair.Value);
  for var Key in FHidden.Keys do
    FDeclared.Remove(Key);
  FKnown.Clear;
end;

procedure TMigrateRules.ShowAll;
begin
  if FHidden.Count = 0 then
    Exit;
  for var Pair in FHidden do
    FDeclared.AddOrSetValue(Pair.Key, Pair.Value);
  FHidden.Clear;
  FKnown.Clear;
end;

function TMigrateRules.IsOnlyLike(const AFound: TCounterpart): Boolean;
begin
  Result := False;
  if not AFound.Own or not Assigned(FDeclared) then
    Exit;
  var Name: string;
  for var I := 0 to High(AFound.Chain) - 1 do
  begin
    var Above: string;
    { a class of Delphi's: a unit may have another of that name for itself }
    if ((I > 0) and Assigned(SchemaOf(AFound.Chain[I], Name))) or not FDeclared.TryGetValue(LowerCase(AFound.Chain[I]), Above) then
      Exit;
    if not SameText(Above, AFound.Chain[I + 1]) then
      Exit(SchemaOf(RootOf(AFound.Chain[I]), Name) = nil);
  end;
end;

function TMigrateRules.MayHave(const AClass, AProperty: string): Boolean;
begin
  if not Assigned(FDeclared) or not FDeclared.ContainsKey(LowerCase(AClass)) then
    Exit(True);
  var Name := AClass;
  for var Depth := 0 to 30 do
  begin
    var Key := LowerCase(Name + '.' + AProperty);
    if FDeclared.ContainsKey(Key) or FDeclared.ContainsKey(Key + '^') then
      Exit(True);
    var Above: string;
    if not FDeclared.TryGetValue(LowerCase(Name), Above) then
      Break;
    Name := Above;
  end;
  Result := False;
end;

function TMigrateRules.Resolve(const AClass: string): TCounterpart;
begin
  if not FKnown.TryGetValue(AClass, Result) then
  begin
    Result := Find(AClass);
    FKnown.Add(AClass, Result);
  end;
end;

{ the class in the form files' schema whatever its case (TDBEdit is TDbEdit); AName: as it is spelled there }
function TMigrateRules.SchemaOf(const AClass: string; out AName: string): TJsonObject;
begin
  AName := AClass;
  for var I := 0 to FClasses.Count - 1 do
    if SameText(FClasses.Names[I], AClass) then
    begin
      AName := FClasses.Names[I];
      Exit(FClasses.O[AName]);
    end;
  Result := nil;
end;

{ Delphi does not tell TTreeview from TTreeView: the entry as the rules spell it; '' none }
function SpelledAs(AEntries: TJsonObject; const AName: string): string;
begin
  if AEntries.Contains(AName) then
    Exit(AName);
  for var I := 0 to AEntries.Count - 1 do
    if SameText(AEntries.Names[I], AName) then
      Exit(AEntries.Names[I]);
  Result := '';
end;

{ the entry of "classes" for AClass: its own, else the longest pattern (one * in it); '' none }
function TMigrateRules.ClassRule(const AClass: string): string;
begin
  var Classes := FRules.O['classes'];
  Result := SpelledAs(Classes, AClass);
  if Result <> '' then
    Exit;
  for var I := 0 to Classes.Count - 1 do
  begin
    var Pattern := Classes.Names[I];
    var Star := Pos('*', Pattern);
    if (Star = 0) or (Length(AClass) < Length(Pattern) - 1) or (Length(Pattern) <= Length(Result)) then
      Continue;
    if AClass.StartsWith(Copy(Pattern, 1, Star - 1), True) and AClass.EndsWith(Copy(Pattern, Star + 1, MaxInt), True) then
      Result := Pattern;
  end;
end;

{ a component of Delphi's palette }
function TMigrateRules.IsOfPalette(const AClass: string): Boolean;
begin
  var Palette := FRules.O['palette'];
  for var I := 0 to Palette.Count - 1 do
    for var J := 0 to Palette.A[Palette.Names[I]].Count - 1 do
      if SameText(Palette.A[Palette.Names[I]].S[J], AClass) then
        Exit(True);
  Result := False;
end;

function TMigrateRules.Find(const AClass: string): TCounterpart;
begin
  Result := Default(TCounterpart);
  Result.Name := AClass;
  { a rule of the base's (a check, a report) is about the base }
  var Current := SpelledAs(FRules.O['props'], AClass);
  if Current = '' then
    Current := AClass;
  Result.Chain := [Current];
  for var Depth := 0 to 20 do
  begin
    var Declared := '';
    if Assigned(FDeclared) and not FDeclared.TryGetValue(LowerCase(Current), Declared) then
      Declared := '';
    var Key := ClassRule(Current);
    { a pattern is a guess by the name: the project's own class is what its unit says }
    if (Declared <> '') and Key.Contains('*') then
      Key := '';
    if Key <> '' then
    begin
      if FRules.O['classes'].Types[Key] <> jdtObject then
      begin
        Result.Dropped := FRules.O['classes'].S[Key] = 'drop';
        Exit;
      end;
      Result.Rule := FRules.O['classes'].O[Key];
      { one with a source is what its descendants are on as well }
      if (Result.Rule.S['adapter'] <> '') and (Result.Adapter = '') and (not Result.Own or Result.Rule.B['source']) then
      begin
        { it is declared by the project from now on, in the unit of the adapters }
        if not Result.Rule.B['source'] then
          Result.Adapter := Current;
        Result.Own := True;
        Current := Result.Rule.S['adapter'];
        Result.Chain := Result.Chain + [Current];
      end
      else if Result.Rule.S['to'] <> '' then
      begin
        Current := Result.Rule.S['to'];
        Result.Chain := Result.Chain + [Current];
      end;
    end;
    var Name: string;
    var Schema := SchemaOf(Current, Name);
    { a library's class that has the name of one here is not that one (TeeChart's TChart), unless it only adds to it. One of
      Delphi's own names, declared again in some unit, is meant there alone }
    var IsOther := (Declared <> '') and (Key = '') and not IsOfPalette(Current) and not SameText(Declared, Current) and not Declared.EndsWith('.' + Current, True);
    if Assigned(Schema) and Schema.B['component'] and not IsOther then
    begin
      Result.Schema := Schema;
      { a class of the project keeps its name: its unit declares it }
      Result.Name := if Result.Own then AClass else Name;
      Exit;
    end;
    for var I := 0 to FRules.A['known'].Count - 1 do
      if SameText(FRules.A['known'].S[I], Current) then
      begin
        Result.Listed := True;
        Exit;
      end;
    if (Key <> '') or (Declared = '') then
    begin
      { its source leads nowhere here (a report component's TCustomControl): what the name says }
      if Result.Own and (Key = '') then
      begin
        Key := ClassRule(AClass);
        if (Key <> '') and (FRules.O['classes'].Types[Key] = jdtObject) and (FRules.O['classes'].O[Key].S['to'] = '') then
          Result.Rule := FRules.O['classes'].O[Key];
      end;
      if Result.Rule <> nil then
        Result.Name := Current;
      Exit;
    end;
    Result.Own := True;
    Current := Declared;
    Result.Chain := Result.Chain + [Current];
  end;
end;

function TMigrateRules.Suggest(const AClass: string): string;
const
  { what other makers call the controls }
  Words: array[0..24] of array[0..1] of string = (('Grid', 'TGrid'), ('RichEdit', 'TMemo'), ('TextEdit', 'TEdit'), ('Memo', 'TMemo'), ('Navigator', 'TDbNavigator'),
    ('LookupCombo', 'TDbLookupCombo'), ('ComboBox', 'TComboBox'), ('Combo', 'TComboBox'), ('DateEdit', 'TDateTimePicker'), ('Date', 'TDateTimePicker'),
    ('SpinEdit', 'TSpinEdit'), ('CurrencyEdit', 'TSpinEdit'), ('CalcEdit', 'TSpinEdit'), ('NumberEdit', 'TSpinEdit'), ('Edit', 'TEdit'),
    ('PageControl', 'TPageControl'), ('TabSheet', 'TPageTabSheet'), ('GroupBox', 'TGroupBox'), ('Button', 'TButton'), ('Btn', 'TButton'), ('Label', 'TLabel'),
    ('Panel', 'TPanel'), ('TreeList', 'TTreeView'), ('Image', 'TImage'), ('Query', 'TQuery'));
begin
  Result := '';
  { the longest name of ours at the end of theirs: TcxCheckBox }
  for var I := 0 to FClasses.Count - 1 do
  begin
    var Name := FClasses.Names[I];
    if FClasses.O[Name].B['component'] and (Length(Name) > 4) and (Length(Name) > Length(Result)) and
      LowerCase(AClass).EndsWith(LowerCase(Copy(Name, 2, MaxInt))) then
      Result := Name;
  end;
  if Result = '' then
    for var I := 0 to High(Words) do
      if (Result = '') and (Pos(LowerCase(Words[I][0]), LowerCase(AClass)) > 0) then
        Result := Words[I][1];
  { a data control: TcxDBTextEdit is a TDbEdit }
  if (Result <> '') and (Pos('DB', AClass) > 0) and not Result.StartsWith('TDb') then
  begin
    var Name: string;
    if Assigned(SchemaOf('TDb' + Copy(Result, 2, MaxInt), Name)) then
      Result := Name;
  end;
end;

function TMigrateRules.PropertyIn(const AClass, AName: string): Boolean;
begin
  var Name: string;
  var Schema := SchemaOf(AClass, Name);
  while Assigned(Schema) do
  begin
    for var I := 0 to Schema.A['props'].Count - 1 do
      if SameText(Schema.A['props'].O[I].S['name'], AName) then
        Exit(True);
    Schema := if Schema.S['parent'] <> '' then SchemaOf(Schema.S['parent'], Name) else nil;
  end;
  Result := False;
end;

procedure TMigrateRules.AdaptUnknown(AComponents: TObjectDictionary<string, TComponentCount>; AProjectClasses: TStrings; AHasSource: Boolean;
      const AIsFree: TFunc<string, Boolean>);
begin
  for var Item in AComponents.Values do
  begin
    var Found := Resolve(Item.Name);
    { those a person would do by hand: they can wait in a stand-in, unless the platform has a class of that name }
    { an item of a menu is the platform's own }
    if SameText(Item.Name, 'TMenuItem') then
      Continue;
    var IsByHand := ((Found.State = 'by hand') or (Found.State = 'none')) and AIsFree(Item.Name);
    if (not IsByHand and (Found.State <> 'unknown')) or (AProjectClasses.IndexOf(Item.Name) >= 0) then
      Continue;
    { a class of the project on one without a source: that one. On Delphi's bare controls it draws itself: the class }
    var Target := Found.Chain[High(Found.Chain)];
    if IsIn(Target, ['TForm', 'TCustomForm', 'TFrame', 'TCustomFrame', 'TDataModule']) then
      Continue;
    if IsIn(Target, ['TCustomControl', 'TGraphicControl', 'TWinControl', 'TControl', 'TPersistent', 'TObject']) then
      Target := Item.Name;
    if FRules.O['classes'].Contains(Target) and (FRules.O['classes'].O[Target].S['adapter'] <> '') then
      Continue;
    var Base := '';
    { the class a person would take }
    if IsByHand and Assigned(Found.Rule) and (Found.Rule.S['use'] <> '') then
    begin
      var Use := Found.Rule.S['use'];
      Base := Copy(Use, Use.LastIndexOf('.') + 2, MaxInt);
      var Spelled: string;
      if SchemaOf(Base, Spelled) = nil then
        Base := '';
    end;
    if Base = '' then
      Base := Suggest(Target);
    if Base = '' then
      Base := Suggest(Item.Name);
    var IsVisual := (Item.Properties.IndexOfName('Width') >= 0) and (Item.Properties.IndexOfName('Height') >= 0);
    { what the name says, unless the forms show another thing }
    if not IsVisual then
      Base := if (Base <> '') and not PropertyIn(Base, 'Width') then Base else 'TComponent'
    else if (Base = '') or not PropertyIn(Base, 'Width') or (Item.Holds and not PropertyIn(Base, 'BevelOuter') and not
      IsIn(Base, ['TPanel', 'TGroupBox', 'TPageTabSheet', 'TPageControl', 'TScrollBox'])) then
      Base := 'TPanel';
    var Rule := JsonObjectOf(['adapter', Base]);
    { its library comes along and declares it }
    if AHasSource and Assigned(FDeclared) and FDeclared.ContainsKey(LowerCase(Target)) then
      Rule.B['source'] := True;
    FRules.O['classes'].O[Target] := Rule;
  end;
  FKnown.Clear;
end;

{ ---- a project's table ---- }

constructor TComponentCount.Create;
begin
  inherited;
  Properties := TStringList.Create;
end;

destructor TComponentCount.Destroy;
begin
  Properties.Free;
  inherited;
end;

procedure CountComponents(ARoot: TDfmObject; const AForm: string; AComponents: TObjectDictionary<string, TComponentCount>);
begin
  for var Child in ARoot.Children do
  begin
    var Count: TComponentCount;
    if not AComponents.TryGetValue(Child.TypeName, Count) then
    begin
      Count := TComponentCount.Create;
      Count.Name := Child.TypeName;
      AComponents.Add(Child.TypeName, Count);
    end;
    Inc(Count.Count);
    Count.Holds := Count.Holds or (Child.Children.Count > 0);
    if Count.LastForm <> AForm then
      Inc(Count.Forms);
    Count.LastForm := AForm;
    for var Item in Child.Properties do
      if not Item.Name.StartsWith('Explicit') then
        Count.Properties.Values[Item.Name] := IntToStr(StrToIntDef(Count.Properties.Values[Item.Name], 0) + 1);
    CountComponents(Child, AForm, AComponents);
  end;
end;

function ProjectTable(AComponents: TObjectDictionary<string, TComponentCount>; AResolver: TMigrateRules; AProjectClasses: TStrings; AOwn: TJsonObject): TJsonObject;
begin
  Result := TJsonObject.Create;
  Result.S['about'] := 'lumi migrate --table: fill in "to" (a class of lumi form schema), or "adapter" (the class a stand-in of the same name is made on), "drop" in place of an entry for one ' +
    'that is not needed, or leave it to be reported; then run the same command again';
  { what a person wrote stays, whole }
  if Assigned(AOwn) then
    for var Name in ['classes', 'props', 'defaults'] do
      if AOwn.Types[Name] = jdtObject then
        Result.O[Name] := AOwn.O[Name].Clone;
  var Order := autofree TStringList.Create;
  for var Item in AComponents.Values do
    Order.AddObject(Format('%.6d %s', [999999 - Item.Count, Item.Name]), Item);
  Order.Sort;
  for var I := 0 to Order.Count - 1 do
  begin
    var Item := TComponentCount(Order.Objects[I]);
    { an item of a menu, a form or a frame of the project }
    if IsIn(Item.Name, ['TMenuItem', 'TAction']) or (AProjectClasses.IndexOf(Item.Name) >= 0) then
      Continue;
    var Found := AResolver.Resolve(Item.Name);
    var State := Found.State;
    Result.A['components'].Add(JsonObjectOf(['class', Item.Name, 'count', Item.Count, 'forms', Item.Forms, 'state', State,
      'from', if Length(Found.Chain) > 1 then string.Join(' < ', Copy(Found.Chain, 1, MaxInt)) else '',
      'to', if Found.Known or Found.Listed then Found.Chain[High(Found.Chain)] else if Assigned(Found.Rule) then Found.Rule.S['use'] else '']));
    if (State = 'adapter') and not Result.O['classes'].Contains(Found.Adapter) then
      Result.O['classes'].O[Found.Adapter] := JsonObjectOf(['adapter', Found.Rule.S['adapter'], 'count', Item.Count, 'forms', Item.Forms]);
    if IsIn(State, ['same', 'renamed', 'own', 'adapter', 'dropped']) or Result.O['classes'].Contains(Item.Name) then
      Continue;
    var Names: TArray<string> := nil;
    for var J := 0 to Item.Properties.Count - 1 do
      if not IsIn(Item.Properties.Names[J], ['Left', 'Top', 'Width', 'Height', 'TabOrder']) and (Length(Names) < 30) then
        Names := Names + [Item.Properties.Names[J]];
    var Entry := JsonObjectOf(['to', '', 'suggest', if Assigned(Found.Rule) and (Found.Rule.S['use'] <> '') then Found.Rule.S['use'] else AResolver.Suggest(Item.Name),
      'note', if Assigned(Found.Rule) then Found.Rule.S['report'] else '', 'count', Item.Count, 'forms', Item.Forms, 'properties', string.Join(', ', Names)]);
    Result.O['classes'].O[Item.Name] := Entry;
  end;
end;

{ ---- the form ---- }

constructor TFormMigration.Create(ARules: TJsonObject; AResolver: TMigrateRules; AProjectClasses: TStrings);
begin
  inherited Create;
  FRules := ARules;
  FResolver := AResolver;
  FProjectClasses := AProjectClasses;
  FLines := TStringList.Create;
  FNames := TStringList.Create;
  FComponents := TStringList.Create;
  FShapes := TStringList.Create;
  FShapes.CaseSensitive := True;
  Notes := TList<TMigrateNote>.Create;
end;

destructor TFormMigration.Destroy;
begin
  FLines.Free;
  FNames.Free;
  FComponents.Free;
  FShapes.Free;
  Notes.Free;
  inherited;
end;

procedure TFormMigration.Note(AGrade: TMigrateGrade; ALine: Integer; const ASubject, AText: string);
begin
  var Item := Default(TMigrateNote);
  Item.Grade := AGrade;
  Item.Source := FSource;
  Item.Line := ALine;
  Item.Target := FTarget;
  Item.TargetLine := FComponentLine;
  Item.Component := FComponent;
  Item.Subject := ASubject;
  Item.Text := AText;
  Notes.Add(Item);
end;

function TFormMigration.SchemaOf(const AClass: string; out AName: string): TJsonObject;
begin
  Result := FResolver.SchemaOf(AClass, AName);
end;

function TFormMigration.PropertyOf(ASchema: TJsonObject; const AName: string): TJsonObject;
begin
  if Assigned(ASchema) then
  begin
    var List := ASchema.A['props'];
    for var I := 0 to List.Count - 1 do
      if SameText(List.O[I].S['name'], AName) then
        Exit(List.O[I]);
  end;
  Result := nil;
end;

{ Constraints.MinWidth: the object's class and its property }
function TFormMigration.PathOf(ASchema: TJsonObject; const APath: string): TJsonObject;
begin
  Result := nil;
  var Schema := ASchema;
  for var Part in APath.Split(['.']) do
  begin
    Result := PropertyOf(Schema, Part);
    if Result = nil then
      Exit;
    var Name: string;
    Schema := if Result.S['class'] <> '' then SchemaOf(Result.S['class'], Name) else nil;
  end;
end;

function TFormMigration.HasRule(const AClass, AName: string): Boolean;
begin
  Result := FRules.O['props'].Contains(AClass) and FRules.O['props'].O[AClass].Contains(AName);
end;

{ the rule for a property of the component being written: its class's, then those it is like; AName whole before its
  first part }
function TFormMigration.FindRule(const AName: string; out AClass, AKey: string): Boolean;
begin
  var Classes := FChain;
  var Next := 0;
  while Next < Length(Classes) do
  begin
    var Rules := FRules.O['props'];
    if Rules.Types[Classes[Next]] = jdtObject then
    begin
      for var Key in [AName, if Pos('[].', AName) > 0 then Copy(AName, 1, Pos('[].', AName) + 2) + Copy(AName, Pos('[].', AName) + 3, MaxInt).Split(['.'])[0]
        else AName.Split(['.'])[0]] do
        { "code": the rule is for a member as code uses it; the form keeps the property }
        if Rules.O[Classes[Next]].Contains(Key) and
          not ((Rules.O[Classes[Next]].Types[Key] = jdtObject) and Rules.O[Classes[Next]].O[Key].B['code']) then
        begin
          AClass := Classes[Next];
          AKey := Key;
          Exit(True);
        end;
      if Rules.O[Classes[Next]].Types['like'] = jdtString then
        if Length(Classes) < 12 then
          Classes := Classes + [Rules.O[Classes[Next]].S['like']];
    end;
    Inc(Next);
  end;
  Result := False;
end;

{ a set of Delphi's that is more than one property here }
procedure TFormMigration.SplitFlags(AObject: TDfmObject; AIndex: Integer; ARule: TJsonObject);

  procedure Put(const ATarget: string);
  begin
    if ATarget = '' then
      Exit;
    if Pos('=', ATarget) > 0 then
    begin
      var Parts := ATarget.Split(['=']);
      AObject.Properties.Add(TDfmProperty.Create(Parts[0], TDfmValue.Create(dvName, Parts[1]), AObject.Properties[AIndex].Line));
      Exit;
    end;
    var Parts := ATarget.Split(['.']);
    var Value: TDfmValue := nil;
    { its place is above what was there: Options itself is among the targets }
    for var I := AIndex + 1 to AObject.Properties.Count - 1 do
      if SameText(AObject.Properties[I].Name, Parts[0]) then
        Value := AObject.Properties[I].Value;
    if Value = nil then
    begin
      Value := TDfmValue.Create(dvSet);
      AObject.Properties.Add(TDfmProperty.Create(Parts[0], Value, AObject.Properties[AIndex].Line));
    end;
    if not IsIn(Parts[1], Value.Names) then
      Value.Names := Value.Names + [Parts[1]];
  end;

begin
  var Item := AObject.Properties[AIndex];
  for var Name in Item.Value.Names do
    if ARule.O['flags'].Contains(Name) then
      Put(ARule.O['flags'].S[Name])
    else
      Note(mgTodo, Item.Line, AObject.TypeName + '.' + Item.Name + ' ' + Name, 'no value ' + Name + ' here');
  if ARule.Types['without'] = jdtObject then
    for var I := 0 to ARule.O['without'].Count - 1 do
      if not IsIn(ARule.O['without'].Names[I], Item.Value.Names) then
        Put(ARule.O['without'].S[ARule.O['without'].Names[I]]);
  AObject.Properties.Delete(AIndex);
end;

{ the properties of a collection's items by their rules }
procedure TFormMigration.NormalizeItems(AObject: TDfmObject; AProperty: TDfmProperty);
begin
  var Told := autofree TStringList.Create;
  for var Item in AProperty.Value.Items do
  begin
    { what Delphi leaves out of an item }
    for var ClassName_ in FChain do
      if FRules.O['defaults'].Types[ClassName_] = jdtObject then
      begin
        var Defaults := FRules.O['defaults'].O[ClassName_];
        for var I := 0 to Defaults.Count - 1 do
          if Defaults.Names[I].StartsWith(AProperty.Name + '[].') then
          begin
            var Name := Copy(Defaults.Names[I], Length(AProperty.Name) + 4, MaxInt);
            var There := False;
            for var Inner in Item.Properties do
              There := There or SameText(Inner.Name, Name);
            if not There then
              Item.Properties.Add(TDfmProperty.Create(Name, TDfmValue.Create(dvNumber, Defaults.S[Defaults.Names[I]]), AProperty.Line));
          end;
      end;
    for var I := Item.Properties.Count - 1 downto 0 do
    begin
      var Inner := Item.Properties[I];
      var RuleClass, Key: string;
      if not FindRule(AProperty.Name + '[].' + Inner.Name, RuleClass, Key) then
        Continue;
      var Subject := AObject.TypeName + '.' + Key;
      var Rules := FRules.O['props'].O[RuleClass];
      var Drop := Rules.Types[Key] <> jdtObject;
      if not Drop then
      begin
        var Rule := Rules.O[Key];
        for var J := 0 to Rule.A['dropIf'].Count - 1 do
          Drop := Drop or Inner.Value.IsWord(Rule.A['dropIf'].S[J]);
        if not Drop then
        begin
          if (Rule.Types['values'] = jdtObject) and Rule.O['values'].Contains(Inner.Value.Text) then
            Inner.Value.Text := Rule.O['values'].S[Inner.Value.Text]
          else if Rule.S['report'] <> '' then
          begin
            Drop := True;
            if Told.IndexOf(Key) < 0 then
              Note(mgTodo, Inner.Line, Subject, Rule.S['report']);
            Told.Add(Key);
          end;
          if Rule.S['to'] <> '' then
            Inner.Name := Rule.S['to'];
          if Rule.B['text'] then
            Inner.Value.Kind := dvText;
        end;
      end;
      if Drop then
      begin
        Item.Properties.Delete(I);
        Inc(Dropped);
      end;
    end;
  end;
end;

{ what is another kind of value here, before the properties are written: lines that are items, a set that is several }
{ what a tool bar of Delphi's says for its buttons, which here have it themselves: the pictures, the size, and no text
  without ShowCaptions }
procedure TFormMigration.ShareToolBar(ABar: TDfmObject);

  function TextOf(AObject: TDfmObject; const AName, ADefault: string): string;
  begin
    var Value := AObject.Find(AName);
    Result := if Assigned(Value) then Value.Text else ADefault;
  end;

begin
  var Images := TextOf(ABar, 'Images', '');
  var Shows := SameText(TextOf(ABar, 'ShowCaptions', 'False'), 'True');
  for var Child in ABar.Children do
  begin
    if not SameText(Child.TypeName, 'TToolButton') or (Child.Kind = doInherited) then
      Continue;
    var Style := TextOf(Child, 'Style', 'tbsButton');
    var IsGap := SameText(Style, 'tbsSeparator') or SameText(Style, 'tbsDivider');
    if not Shows or IsGap then
      for var I := Child.Properties.Count - 1 downto 0 do
        if SameText(Child.Properties[I].Name, 'Caption') or (IsGap and SameText(Child.Properties[I].Name, 'ImageIndex')) then
        begin
          Child.Properties.Delete(I);
          Inc(Dropped);
        end;
    if (Images <> '') and not IsGap and Assigned(Child.Find('ImageIndex')) then
      Child.Properties.Insert(0, TDfmProperty.Create('Images', TDfmValue.Create(dvName, Images), Child.Line));
    if Child.Find('Height') = nil then
      Child.Properties.Insert(0, TDfmProperty.Create('Height', TDfmValue.Create(dvNumber, TextOf(ABar, 'ButtonHeight', '22')), Child.Line));
    { a width the text decides is the button's to find }
    if not Shows and not SameText(TextOf(Child, 'AutoSize', 'False'), 'True') then
    begin
      if Child.Find('Width') = nil then
        Child.Properties.Insert(0, TDfmProperty.Create('Width', TDfmValue.Create(dvNumber, TextOf(ABar, 'ButtonWidth', '23')), Child.Line));
      Child.Properties.Add(TDfmProperty.Create('AutoFit', TDfmValue.Create(dvName, 'False'), Child.Line));
    end;
  end;
end;

procedure TFormMigration.Normalize(AObject: TDfmObject; ASchema: TJsonObject);

  function ItemsOf(const AName: string; ACount: Integer): TDfmValue;
  begin
    Result := nil;
    for var Item in AObject.Properties do
      if SameText(Item.Name, AName) then
        Result := Item.Value;
    if Result = nil then
    begin
      Result := TDfmValue.Create(dvCollection);
      AObject.Properties.Add(TDfmProperty.Create(AName, Result, AObject.Line));
    end;
    while Result.Items.Count < ACount do
      Result.Items.Add(TDfmValue.Create(dvItem));
  end;

begin
  if (AObject.Kind <> doInherited) and not FOwn and SameText(AObject.TypeName, 'TToolBar') then
    ShareToolBar(AObject);
  for var I := AObject.Properties.Count - 1 downto 0 do
  begin
    var Item := AObject.Properties[I];
    if Item.Value.Kind = dvCollection then
    begin
      NormalizeItems(AObject, Item);
      Continue;
    end;
    var RuleClass, Key: string;
    var Rule: TJsonObject := nil;
    if FindRule(Item.Name, RuleClass, Key) and (FRules.O['props'].O[RuleClass].Types[Key] = jdtObject) then
      Rule := FRules.O['props'].O[RuleClass].O[Key];
    if Assigned(Rule) and (Rule.Types['flags'] = jdtObject) and (Item.Value.Kind = dvSet) then
      SplitFlags(AObject, I, Rule);
  end;
  { from the first on: Items before Values }
  for var I := 0 to AObject.Properties.Count - 1 do
  begin
    var Item := AObject.Properties[I];
    if (Item.Value.Kind <> dvList) or not Item.Name.EndsWith('.Strings') then
      Continue;
    var Name := Copy(Item.Name, 1, Length(Item.Name) - Length('.Strings'));
    var RuleClass, Key: string;
    var Part := 'Caption';
    if FindRule(Name, RuleClass, Key) and (FRules.O['props'].O[RuleClass].Types[Key] = jdtObject) then
    begin
      var Rule := FRules.O['props'].O[RuleClass].O[Key];
      if Rule.S['items'] <> '' then
      begin
        Name := Rule.S['items'];
        Part := Rule.S['as'];
      end
      else if Rule.S['to'] <> '' then
        Name := Rule.S['to'];
    end;
    var Entry := PropertyOf(ASchema, Name);
    if (Entry = nil) or (Entry.S['kind'] <> 'collection') then
      Continue;
    var Values: TArray<string> := nil;
    for var Line in Item.Value.Items do
      Values := Values + [Line.Text];
    var Line := Item.Line;
    Item.Name := '';
    var Target := ItemsOf(Name, Length(Values));
    for var J := 0 to High(Values) do
      { a line of a value list: key=value }
      if SameText(Entry.S['class'], 'TValueItems') then
      begin
        var Split := Pos('=', Values[J]);
        Target.Items[J].Properties.Add(TDfmProperty.Create('Key', TDfmValue.Create(dvText, if Split > 0 then Copy(Values[J], 1, Split - 1) else Values[J]), Line));
        if Split > 0 then
          Target.Items[J].Properties.Add(TDfmProperty.Create('Value', TDfmValue.Create(dvText, Copy(Values[J], Split + 1, MaxInt)), Line));
      end
      else
        Target.Items[J].Properties.Add(TDfmProperty.Create(Part, TDfmValue.Create(dvText, Values[J]), Line));
  end;
  for var I := AObject.Properties.Count - 1 downto 0 do
    if AObject.Properties[I].Name = '' then
      AObject.Properties.Delete(I);
end;

function TFormMigration.Scaled(const AName: string; AValue: TDfmValue): string;
begin
  Result := AValue.Text;
  var Number: Integer;
  if (FPixelsPerInch <> 96) and TryStrToInt(AValue.Text, Number) and
    IsIn(Copy(AName, AName.LastIndexOf('.') + 2, MaxInt), ScaledProperties) then
    Result := IntToStr(Round(Number * 96 / FPixelsPerInch));
end;

{ a value as it is, in the form file's way of writing }
function TFormMigration.PlainValue(const AComponent, AName: string; AValue: TDfmValue; AIndent: Integer): string;
begin
  case AValue.Kind of
    dvText: Result := TextValue(AValue.Text, AIndent);
    dvNumber: Result := Scaled(AName, AValue);
    dvName: Result := if SameText(AValue.Text, 'True') then 'true' else if SameText(AValue.Text, 'False') then 'false' else AValue.Text;
    dvSet: Result := '[' + string.Join(', ', AValue.Names) + ']';
    dvList:
      begin
        var Lines := ListText(AValue);
        { a grid's widths: sizes, one a line }
        if IsIn(AName, ['ColWidthsText', 'RowHeightsText']) then
        begin
          var Sizes: TArray<string> := nil;
          for var Item in AValue.Items do
            Sizes := Sizes + [Scaled('Width', Item)];
          Lines := string.Join(' ', Sizes);
        end;
        Result := TextValue(Lines, AIndent);
      end;
    dvCollection:
      begin
        Result := '[' + #10;
        for var Item in AValue.Items do
        begin
          Result := Result + Pad(AIndent + 1) + '{' + #10;
          for var Inner in Item.Properties do
          begin
            if Inner.Value.Kind = dvBinary then
              Continue;
            var Name := Inner.Name;
            if Name.EndsWith('.Strings') then
              Name := Copy(Name, 1, Length(Name) - Length('.Strings'));
            var Number: Integer;
            Result := Result + Pad(AIndent + 2) + Name + ' = ' + (if (Inner.Value.Kind = dvName) and (NumberNamed(Inner.Value.Text, Colors, Number) or
              NumberNamed(Inner.Value.Text, Cursors, Number) or NumberNamed(Inner.Value.Text, Charsets, Number)) then IntToStr(Number) else PlainValue(AComponent, Inner.Name, Inner.Value, AIndent + 2)) + #10;
          end;
          Result := Result + Pad(AIndent + 1) + '}' + #10;
        end;
        Result := Result + Pad(AIndent) + ']';
      end;
  else
    Result := '"(binary)"';
  end;
end;

{ a value the property of the platform takes (AKind: its entry in the schema); False: none, and told }
function TFormMigration.CheckedValue(AObject: TDfmObject; AProperty: TDfmProperty; const AName: string; AKind: TJsonObject;
  const ASubject: string; AIndent: Integer; out AText: string): Boolean;

  procedure Refuse(const AWhy: string);
  begin
    Note(mgTodo, AProperty.Line, ASubject, AWhy);
    Result := False;
  end;

  function Allowed(const AValue: string): string;
  begin
    var Values := AKind.A['values'];
    for var I := 0 to Values.Count - 1 do
      if SameText(Values.S[I], AValue) then
        Exit(Values.S[I]);
    Result := '';
  end;

begin
  Result := True;
  var Value := AProperty.Value;
  var Kind := AKind.S['kind'];
  if (Value.Kind = dvCollection) and (Value.Items.Count = 0) then
    { empty is what it is anyway }
    Exit(False);
  { a Char is its number }
  if (Value.Kind = dvText) and (Kind = 'integer') and (Length(Value.Text) = 1) then
  begin
    AText := IntToStr(Ord(Value.Text[1]));
    Exit;
  end;
  { a class that reads Delphi's own data takes it as hexadecimal numbers }
  if (Value.Kind = dvBinary) and (Kind = 'text') then
  begin
    AText := '"';
    for var Number in Value.Data do
      AText := AText + IntToHex(Number, 2);
    AText := AText + '"';
    Exit;
  end;
  var IsGlyph := (Kind = 'glyph') or ((Kind = 'object') and SameText(AName, 'Glyph'));
  if (Value.Kind = dvBinary) and (Kind <> 'picture') and not IsGlyph then
  begin
    Refuse(if AProperty.Name.StartsWith('Glyph') then 'the picture of a button: IconName, or Images with ImageIndex' else 'binary data');
    Exit;
  end;
  if Value.Kind = dvBinary then
  begin
    var Extension: string;
    var Picture := PictureIn(Value.Data, Extension);
    if Extension = '' then
    begin
      Refuse('binary data that is no picture');
      Exit;
    end;
    { what the platform's bitmaps do not read: a palette, 16 bits }
    if (Extension = 'bmp') and (IsGlyph or (Length(Picture) < 30) or not (Picture[28] in [24, 32]) or (Picture[30] <> 0)) then
    begin
      var Glyphs := AObject.Find('NumGlyphs');
      var Points: TPointPicture;
      var IsRead := PointsOf(Picture, if not IsGlyph then 0 else if Assigned(Glyphs) then StrToIntDef(Glyphs.Text, 1) else 1, Points);
      Picture := PlainBitmap(Points);
      if not IsRead then
      begin
        Refuse('a bitmap in a format that is not read here (compressed)');
        Exit;
      end;
    end;
    var Extracted: TMigrateFile;
    Extracted.Name := FStem + '.' + FComponent + '.' + AName + '.' + Extension;
    Extracted.Data := Picture;
    Files := Files + [Extracted];
    AText := 'file(' + Quote(Extracted.Name) + ')';
    Exit;
  end;

  AText := PlainValue(AObject.Name, AName, Value, AIndent);
  if (Kind = 'integer') and (Value.Kind = dvName) then
  begin
    var Number: Integer;
    if NumberNamed(Value.Text, Colors, Number) or NumberNamed(Value.Text, Cursors, Number) then
      AText := IntToStr(Number)
    else
      Refuse(Value.Text + ' is not a number here');
  end
  else if (Kind = 'enum') and (Value.Kind in [dvName, dvNumber, dvText]) then
  begin
    AText := Allowed(Value.Text);
    if AText = '' then
      Refuse('no value ' + Value.Text + ' here');
  end
  else if (Kind = 'set') and (Value.Kind = dvSet) then
  begin
    var Kept: TArray<string> := nil;
    for var Name in Value.Names do
      if Allowed(Name) <> '' then
        Kept := Kept + [Allowed(Name)]
      else
        Note(mgTodo, AProperty.Line, ASubject + ' ' + Name, 'no value ' + Name + ' here');
    AText := '[' + string.Join(', ', Kept) + ']';
    Result := (Length(Kept) > 0) or (Length(Value.Names) = 0);
  end
  { #0: no character }
  else if (Kind = 'text') and (Value.Kind = dvText) and (Value.Text = #0) then
    Result := False;
end;

{ ---- menus: a TMenuItem is an item of its menu, not a component ---- }

function TFormMigration.MenuItem(AItem: TDfmObject): TDfmValue;
begin
  Result := TDfmValue.Create(dvItem);
  FComponent := AItem.Name;
  for var Item in AItem.Properties do
    { without a list of the menu's the number says nothing }
    if SameText(Item.Name, 'ImageIndex') and not FMenuHasImages then
      Inc(Dropped)
    else if IsIn(Item.Name, ItemProperties) then
    begin
      Result.Properties.Add(TDfmProperty.Create(Item.Name, TDfmValue.Create(Item.Value.Kind, Item.Value.Text), Item.Line));
      Inc(Carried);
    end
    else if SameText(Item.Name, 'ShortCut') and (Item.Value.Kind = dvNumber) then
    begin
      var Text := ShortCutText(StrToIntDef(Item.Value.Text, 0));
      if Text <> '' then
        Result.Properties.Add(TDfmProperty.Create('Shortcut', TDfmValue.Create(dvText, Text), Item.Line))
      else if Item.Value.Text <> '0' then
        Note(mgTodo, Item.Line, 'TMenuItem.ShortCut', 'a key with no name: ' + Item.Value.Text);
    end
    { a picture of its own, in the form's image list as a button's is; an item with a number in the menu's list shows that }
    else if SameText(Item.Name, 'Bitmap.Data') and (Item.Value.Kind = dvBinary) then
    begin
      var Side: Integer;
      if FMenuHasImages and (AItem.Number('ImageIndex', -1) >= 0) then
        Inc(Dropped)
      else
      begin
        var Index := if FMenuHasImages then -1 else ShapeIndex(Item.Value.Data, 1, Side);
        if Index >= 0 then
        begin
          FMenuHasShapes := True;
          Result.Properties.Add(TDfmProperty.Create('ImageIndex', TDfmValue.Create(dvNumber, IntToStr(Index)), Item.Line));
          Inc(Carried);
        end
        else
          Note(mgTodo, Item.Line, 'TMenuItem.Bitmap', 'the picture of an item: IconName, or ImageIndex in the Images of its menu');
      end;
    end
    { letters to press that a menu here never makes up }
    else if not IsIn(Item.Name, ['AutoHotkeys', 'AutoLineReduction']) then
      Note(mgTodo, Item.Line, 'TMenuItem.' + Item.Name, 'a menu item has no ' + Item.Name);
  if AItem.Name <> '' then
  begin
    Result.Properties.Add(TDfmProperty.Create('Name', TDfmValue.Create(dvText, AItem.Name), AItem.Line));
    { a separator is seldom named in code: its field goes without a word }
    var Caption := AItem.Find('Caption');
    if (Caption = nil) or not Caption.IsWord('-') then
      Note(mgCheck, AItem.Line, 'TMenuItem', 'an item of its menu, not a field of the form');
  end;
  if AItem.Children.Count > 0 then
  begin
    var Items := TDfmValue.Create(dvCollection);
    for var Child in AItem.Children do
      Items.Items.Add(MenuItem(Child));
    Result.Properties.Add(TDfmProperty.Create('Items', Items, AItem.Line));
  end;
end;

procedure TFormMigration.ReadMenus(AParent: TDfmObject);
begin
  for var Child in AParent.Children do
    if (Child.Kind = doObject) and (FResolver.Descends(Child.TypeName, 'TPopupMenu') or FResolver.Descends(Child.TypeName, 'TMainMenu') or SameText(Child.TypeName, 'TPopupActionBar')) then
    begin
      var Images := Child.Find('Images');
      FMenuHasImages := Assigned(Images) and (Images.Kind = dvName) and (FComponents.IndexOf(Images.Text) >= 0);
      FMenuHasShapes := False;
      var Items := TDfmValue.Create(dvCollection);
      for var Item in Child.Children do
        Items.Items.Add(MenuItem(Item));
      Child.Children.Clear;
      for var I := Child.Properties.Count - 1 downto 0 do
        if not SameText(Child.Properties[I].Name, 'OnPopup') and not (FMenuHasImages and SameText(Child.Properties[I].Name, 'Images')) then
        begin
          FComponent := Child.Name;
          if not IsIn(Child.Properties[I].Name, ['Left', 'Top', 'AutoHotkeys', 'AutoLineReduction', 'MenuAnimation', 'TrackButton', 'OwnerDraw', 'AutoPopup', 'ParentBiDiMode']) then
            Note(mgTodo, Child.Properties[I].Line, Child.TypeName + '.' + Child.Properties[I].Name, 'a menu has no ' + Child.Properties[I].Name);
          Child.Properties.Delete(I);
        end;
      if FResolver.Descends(Child.TypeName, 'TMainMenu') then
      begin
        { a menu bar is a control on the form, not a component it names }
        FComponent := Child.Name;
        Child.TypeName := 'TMenuBar';
        Child.Properties.Insert(0, TDfmProperty.Create('Align', TDfmValue.Create(dvName, 'alTop'), Child.Line));
        Note(mgCheck, Child.Line, 'TMainMenu', 'a TMenuBar, a control at the top: the form''s height includes it');
      end;
      if FMenuHasShapes then
        Child.Properties.Add(TDfmProperty.Create('Images', TDfmValue.Create(dvName, FButtonList), Child.Line));
      if Items.Items.Count > 0 then
        Child.Properties.Add(TDfmProperty.Create('Items', Items, Child.Line))
      else
        Items.Free;
    end
    else
      ReadMenus(Child);
end;

{ ---- a form's size: Width and Height are its client area here, StartPosition is Position ---- }

procedure TFormMigration.FormSize(ARoot: TDfmObject);
begin
  var Position := ARoot.Find('Position');
  var Centered := Assigned(Position) and IsIn(Position.Text, ['poScreenCenter', 'poDesktopCenter', 'poMainFormCenter', 'poOwnerFormCenter']);
  var Designed := Assigned(Position) and Position.IsWord('poDesigned');
  for var I := ARoot.Properties.Count - 1 downto 0 do
  begin
    var Item := ARoot.Properties[I];
    if SameText(Item.Name, 'Position') then
    begin
      if Centered then
      begin
        if not Item.Value.IsWord('poScreenCenter') then
          Note(mgCheck, Item.Line, 'TForm.Position', Item.Value.Text + ': centered on the screen');
        Item.Name := 'StartPosition';
        Item.Value.Text := 'spScreenCenter';
        Continue;
      end;
    end
    { the menu bar is on the form itself }
    else if not (SameText(Item.Name, 'Menu') or
      { where the designer had the window }
      (IsIn(Item.Name, ['Left', 'Top']) and not (Designed and not Item.Value.IsWord('0'))) or
      { the window with its frame }
      (SameText(Item.Name, 'Width') and Assigned(ARoot.Find('ClientWidth'))) or
      (SameText(Item.Name, 'Height') and Assigned(ARoot.Find('ClientHeight')))) then
      Continue;
    ARoot.Properties.Delete(I);
    Inc(Dropped);
  end;
  for var Item in ARoot.Properties do
    if SameText(Item.Name, 'ClientWidth') then
      Item.Name := 'Width'
    else if SameText(Item.Name, 'ClientHeight') then
      Item.Name := 'Height';
end;

{ ---- writing ---- }

{ the places an Align decides }
function DecidedByAlign(AObject: TDfmObject): TArray<string>;
begin
  var Align := AObject.Find('Align');
  if Align = nil then
    Exit(nil);
  if Align.IsWord('alClient') then
    Result := ['Left', 'Top', 'Width', 'Height']
  else if Align.IsWord('alTop') or Align.IsWord('alBottom') then
    Result := ['Left', 'Top', 'Width']
  else if Align.IsWord('alLeft') or Align.IsWord('alRight') then
    Result := ['Left', 'Top', 'Height']
  else
    Result := nil;
end;

{ what Delphi left out: its default, which is not the platform's }
procedure TFormMigration.AddDefaults(AObject: TDfmObject);
begin
  for var ClassName_ in FChain do
  begin
    if FRules.O['defaults'].Types[ClassName_] <> jdtObject then
      Continue;
    var Defaults := FRules.O['defaults'].O[ClassName_];
    for var I := 0 to Defaults.Count - 1 do
    begin
      var Name := Defaults.Names[I];
      if Pos('[].', Name) > 0 then
        Continue;
      var Text := '';
      if Defaults.Types[Name] = jdtObject then
      begin
        if Assigned(AObject.Find(Defaults.O[Name].S['with'])) then
          Text := Defaults.O[Name].S['value'];
      end
      else
        Text := Defaults.S[Name];
      if (Text = '') or Assigned(AObject.Find(Name)) then
        Continue;
      { a class that is only like this one }
      if FIsOnlyLike and not FResolver.MayHave(AObject.TypeName, Name) then
        Continue;
      var Number: Integer;
      AObject.Properties.Add(TDfmProperty.Create(Name,
        TDfmValue.Create(if TryStrToInt(Text, Number) then dvNumber else dvName, Text), AObject.Line));
    end;
  end;
end;

procedure TFormMigration.WriteProperties(AObject: TDfmObject; const AClass: string; ASchema: TJsonObject; AIsRoot: Boolean; AIndent: Integer);
begin
  var Style := '';
  var DelphiClass := if AIsRoot and (ASchema = nil) then 'TForm' else AObject.TypeName;
  var StyleEntry := PropertyOf(ASchema, 'Style');
  var PaintsItself := not AIsRoot and FResolver.PaintsItself(DelphiClass);
  var HasStyle := not PaintsItself and ((AIsRoot and (ASchema = nil)) or (Assigned(StyleEntry) and (StyleEntry.S['kind'] = 'text')));
  var FontNames: TArray<string> := nil;
  var FontColor := '';
  var Font := Default(TFont);
  var FontLine := 0;
  { told once: Touch.a and Touch.b are one thing }
  var Told := autofree TStringList.Create;

  var Decided := DecidedByAlign(AObject);
  var InBounds := (Decided = nil) and Assigned(AObject.Find('Left')) and Assigned(AObject.Find('Top')) and
    Assigned(AObject.Find('Width')) and Assigned(AObject.Find('Height'));
  var BoundsWritten := False;

  for var Item in AObject.Properties do
  begin
    var Name := Item.Name;
    if IsIn(Name, DesignerProperties) or Name.StartsWith('Explicit') or IsIn(Name, Decided) or
      { a control's Style wins over its form's by itself }
      ((HasStyle or PaintsItself) and IsIn(Name, ['ParentFont', 'ParentColor'])) then
    begin
      Inc(Dropped);
      Continue;
    end;

    { a collection without items is as it is made; a character set comes with the font's letters }
    if ((Item.Value.Kind = dvCollection) and (Item.Value.Items.Count = 0)) or SameText(Name, 'Font.Charset') or Name.EndsWith('Font.Charset') then
    begin
      Inc(Dropped);
      Continue;
    end;

    { a picture under a caption there is not }
    if SameText(Name, 'Layout') and Item.Value.IsWord('blGlyphBottom') and FResolver.Descends(DelphiClass, 'TSpeedButton') and (PropertyOf(ASchema, 'Layout') = nil) and
      ((AObject.Find('Caption') = nil) or (AObject.Find('Caption').Text = '')) then
    begin
      Inc(Dropped);
      Continue;
    end;

    { a list of numbers it reads by itself: the properties they are }
    if FOwn and (Item.Value.Kind = dvList) then
    begin
      var ListRule := FResolver.ListRule(DelphiClass, Name);
      if Assigned(ListRule) and FResolver.MayHave(DelphiClass, Name.Split(['.'])[0]) then
      begin
        var Names := ListRule.A[IntToStr(Item.Value.Items.Count)];
        for var I := 0 to Names.Count - 1 do
        begin
          var Number := StrToFloatDef(Item.Value.Items[I].Text, 0, TFormatSettings.Invariant) * ListRule.D['times'];
          FLines.Add(Pad(AIndent) + Names.S[I] + ' = ' + FormatFloat('0.######', Number, TFormatSettings.Invariant));
        end;
        if Names.Count > 0 then
        begin
          Inc(Carried);
          Continue;
        end;
      end;
    end;

    { the font, whole: below }
    if Name.StartsWith('Font.') and (HasStyle or Assigned(PropertyOf(ASchema, 'Font'))) then
    begin
      if FontLine = 0 then
        FontLine := Item.Line;
      if SameText(Name, 'Font.Name') then
        Font.Family := Item.Value.Text
      else if SameText(Name, 'Font.Height') then
      begin
        var Height := StrToIntDef(Item.Value.Text, 0);
        { a positive height is the line's, about a fifth more than the letters' }
        Font.Size := (if Height < 0 then -Height else Height / 1.2) * 96 / FPixelsPerInch;
      end
      else if SameText(Name, 'Font.Size') then
        Font.Size := StrToIntDef(Item.Value.Text, 0) * 96 / 72
      else if SameText(Name, 'Font.Style') then
        FontNames := Item.Value.Names
      else if SameText(Name, 'Font.Color') and not IsIn(Item.Value.Text, ['clWindowText', 'clBtnText', '-16777208']) then
        FontColor := if HasStyle then CssColorOf(Item.Value.Text) else Item.Value.Text;
      Continue;
    end;

    var First := Name.Split(['.'])[0];
    { a library's class with a source that is only like the platform's: Delphi's base shows nothing by itself but a place }
    var IsOnlyLike := FOwn and not AIsRoot and not Assigned(FAdapter) and FIsOnlyLike;
    if IsOnlyLike and not FResolver.MayHave(DelphiClass, First) and
      not IsIn(First, ['Name', 'Tag', 'Left', 'Top', 'Width', 'Height', 'Cursor', 'Hint', 'ShowHint', 'ParentShowHint', 'HelpContext', 'AlignWithMargins', 'Margins', 'Font', 'Color', 'Style']) then
    begin
      if FResolver.IsRepeated(DelphiClass, Name) then
        Inc(Dropped)
      else if Told.IndexOf(First) < 0 then
        Note(mgTodo, Item.Line, DelphiClass + '.' + First, 'the property is not one ' + DelphiClass + ' has here');
      Told.Add(First);
      Continue;
    end;
    if FResolver.IsRepeated(DelphiClass, Name) then
    begin
      Inc(Dropped);
      Continue;
    end;
    var RuleClass := '';
    var RuleName := '';
    { what such a class declares itself keeps its name and its values }
    if IsOnlyLike and FResolver.DeclaresItself(DelphiClass, First) then
    else if not FindRule(Name, RuleClass, RuleName) then
      { "*" is for what the class does not have }
      for var Key in [Name, First] do
        if (RuleClass = '') and HasRule('*', Key) and ((PathOf(ASchema, Name) = nil) or (FRules.O['props'].O['*'].Types[Key] = jdtObject)) and
          { a place on a form of a class that has one, a Style of the same kind }
          not ((IsIn(Key, ['Left', 'Top']) and (Assigned(PropertyOf(ASchema, Key)) or (ASchema = nil))) or
            (SameText(Key, 'Style') and Assigned(StyleEntry) and not HasStyle)) then
        begin
          RuleClass := '*';
          RuleName := Key;
        end;

    var Written := Name;
    if RuleClass <> '' then
    begin
      if FRules.O['props'].O[RuleClass].Types[RuleName] <> jdtObject then
      begin
        Inc(Dropped);
        Continue;
      end;
      var Rule := FRules.O['props'].O[RuleClass].O[RuleName];
      var Plain := if Item.Value.Kind in [dvText, dvNumber, dvName] then Item.Value.Text else '';
      var Taken := False;
      if (Item.Value.Kind in [dvText, dvNumber, dvName]) and (Rule.Types['dropIf'] = jdtArray) then
        for var I := 0 to Rule.A['dropIf'].Count - 1 do
          Taken := Taken or SameText(Rule.A['dropIf'].S[I], Plain);
      if Taken then
      begin
        Inc(Dropped);
        Continue;
      end;
      if HasStyle and (Rule.Types['css'] = jdtObject) and Rule.O['css'].Contains(Plain) then
      begin
        Style := Style + (if Style <> '' then '; ' else '') + Rule.O['css'].S[Plain];
        Inc(Carried);
        Continue;
      end;
      if HasStyle and (Rule.S['style'] <> '') then
      begin
        var Color := CssColorOf(Plain);
        if Color <> '' then
          Style := Style + (if Style <> '' then '; ' else '') + Rule.S['style'] + ': ' + Color;
        Inc(Carried);
        Continue;
      end;
      if (Rule.Types['values'] = jdtObject) and Rule.O['values'].Contains(Plain) then
      begin
        { "cbsDropDownList;OwnerDraw = true": what else says it here }
        var Says := Rule.O['values'].S[Plain].Split([';']);
        Item.Value.Text := Says[0];
        Item.Value.Kind := dvName;
        for var I := 1 to High(Says) do
          FLines.Add(Pad(AIndent) + Says[I]);
      end
      else if Rule.S['report'] <> '' then
      begin
        if Told.IndexOf(RuleName) < 0 then
          Note(mgTodo, Item.Line, DelphiClass + '.' + RuleName, Rule.S['report']);
        Told.Add(RuleName);
        Continue;
      end;
      { an event that hands over more than Delphi's: with the handler as it is the form would not load }
      if (Rule.I['params'] > 0) and (Item.Value.Kind = dvName) then
      begin
        var Found: Boolean;
        var Parameters := ParametersOf(UnitText, Item.Value.Text, Found);
        var Count := if Trim(Parameters) = '' then 0 else Length(Parameters.Split([';', ',']));
        if Found and (Count <> Rule.I['params']) then
        begin
          Note(mgTodo, Item.Line, DelphiClass + '.' + RuleName, 'left out: ' + Rule.S['to'] + ' takes ' + Item.Value.Text + ' when ' + Rule.S['check']);
          Continue;
        end;
      end;
      if Rule.S['check'] <> '' then
        Note(mgCheck, Item.Line, DelphiClass + '.' + RuleName, Rule.S['check']);
      { "form": the property a form writes it into; the code has it by its own name }
      if Rule.S['form'] <> '' then
        Written := Rule.S['form']
      else if Rule.S['to'] <> '' then
        Written := Rule.S['to'];
      { "text": a name written as a text (WindowMenu = Window1: the menu item's Name) }
      if Rule.B['text'] and (Item.Value.Kind = dvName) then
        Item.Value.Kind := dvText;
    end
    { a control's own color; the usual ones are the platform's look }
    else if SameText(Name, 'Color') and not HasStyle and not PaintsItself and IsIn(Item.Value.Text, ['clBtnFace', 'clWindow']) then
    begin
      Inc(Dropped);
      Continue;
    end
    else if SameText(Name, 'Color') and HasStyle then
    begin
      var Color := if IsIn(Item.Value.Text, ['clBtnFace', 'clWindow']) then '' else CssColorOf(Item.Value.Text);
      if Color = '' then
        Inc(Dropped)
      else
      begin
        Style := Style + (if Style <> '' then '; ' else '') + 'background-color: ' + Color;
        Inc(Carried);
      end;
      Continue;
    end;

    // Lines.Strings = ( .. ) is Lines, Picture.Data = { .. } is Picture
    if (Item.Value.Kind = dvList) and Written.EndsWith('.Strings') then
      Written := Copy(Written, 1, Length(Written) - Length('.Strings'))
    else if (Item.Value.Kind = dvBinary) and Written.EndsWith('.Data') then
      Written := Copy(Written, 1, Length(Written) - Length('.Data'));

    if InBounds and IsIn(Written, ['Left', 'Top', 'Width', 'Height']) then
    begin
      if not BoundsWritten then
        FLines.Add(Pad(AIndent) + 'Bounds = (' + Scaled('Left', AObject.Find('Left')) + ', ' + Scaled('Top', AObject.Find('Top')) + ', ' +
          Scaled('Width', AObject.Find('Width')) + ', ' + Scaled('Height', AObject.Find('Height')) + ')');
      BoundsWritten := True;
      Inc(Carried);
      Continue;
    end;

    var Subject := DelphiClass + '.' + First;
    var Text: string;
    if FOwn and not AIsRoot and (ASchema = nil) and FResolver.First(Subject) then
      Note(mgCheck, Item.Line, Subject, 'a property of the project''s ' + DelphiClass + ', kept: its unit has to have it');
    if Assigned(ASchema) then
    begin
      var Entry := PathOf(ASchema, Written);
      var IsOther := Assigned(FAdapter) and Assigned(Entry) and (Entry.S['kind'] = 'event') and (Item.Value.Kind = dvName) and
        IsOtherEvent(Written, Item.Value.Text, UnitText);
      { a name the platform's class has too, with other values: the library declares it itself }
      if FOwn and Assigned(Entry) and IsIn(Entry.S['kind'], ['enum', 'set']) and FResolver.DeclaresItself(DelphiClass, First) then
        Entry := nil;
      { an event of the component's own under a name the platform's class has too }
      if IsOther then
        Entry := nil;
      if (Entry = nil) and FOwn then
      begin
        { a property the project's class adds: its unit declares it, so the value stays }
        if Assigned(FAdapter) then
        begin
          var Extension: string;
          { an object the platform's class has takes no more than it has }
          if not IsOther and Assigned(PropertyOf(ASchema, First)) then
          begin
            Note(mgTodo, Item.Line, DelphiClass + '.' + Written, AClass + ' has no ' + Written);
            Continue;
          end;
          if (Item.Value.Kind = dvBinary) and (PictureIn(Item.Value.Data, Extension) = nil) then
          begin
            Note(mgTodo, Item.Line, Subject, 'binary data that is no picture');
            Continue;
          end;
          FResolver.Adapters.Add(FAdapter, Written, Item.Value, FComponents, UnitText);
          if (Item.Value.Kind = dvCollection) and (Item.Value.Items.Count = 0) then
            Continue;
        end
        else if not FResolver.MayHave(DelphiClass, First) then
        begin
          if Told.IndexOf(First) < 0 then
            Note(mgTodo, Item.Line, Subject, AClass + ' has no ' + Written + ', and ' + DelphiClass + ' does not declare it');
          Told.Add(First);
          Continue;
        end
        else if FResolver.First(DelphiClass + '.' + First) then
          Note(mgCheck, Item.Line, Subject, 'a property of the project''s ' + DelphiClass + ', kept: its unit has to have it');
        { what a component wrote and read by itself (DefineProperties): no property }
        if (Item.Value.Kind = dvList) and not Assigned(FAdapter) and not Name.EndsWith('.Strings') then
        begin
          Note(mgTodo, Item.Line, DelphiClass + '.' + Name, 'a list the component reads by itself: no property');
          Continue;
        end;
        if (Item.Value.Kind = dvBinary) and Assigned(FAdapter) then
        begin
          var AsPicture := autofree JsonObjectOf(['kind', 'picture']);
          CheckedValue(AObject, Item, Written, AsPicture, Subject, AIndent, Text);
          FLines.Add(Pad(AIndent) + Written + ' = ' + Text);
          Inc(Carried);
          Continue;
        end;
        if Item.Value.Kind = dvBinary then
        begin
          { a picture is a file beside the form, which the form's file names }
          if IsIn(FResolver.TypeOfProperty(DelphiClass, Written), ['TPicture', 'TBitmap']) then
          begin
            var AsFile := autofree JsonObjectOf(['kind', 'picture']);
            if CheckedValue(AObject, Item, Written, AsFile, Subject, AIndent, Text) then
            begin
              FLines.Add(Pad(AIndent) + Written + ' = ' + Text);
              Inc(Carried);
            end;
            Continue;
          end;
          Note(mgTodo, Item.Line, Subject, 'binary data');
          Continue;
        end;
        Text := PlainValue(AObject.Name, Written, Item.Value, AIndent);
        var Number: Integer;
        if (Item.Value.Kind = dvName) and (NumberNamed(Item.Value.Text, Colors, Number) or NumberNamed(Item.Value.Text, Cursors, Number) or
          NumberNamed(Item.Value.Text, Charsets, Number)) then
          Text := IntToStr(Number)
        { a Char is its number }
        else if (Item.Value.Kind = dvText) and Name.EndsWith('PasswordChar') and (Length(Item.Value.Text) = 1) then
          Text := IntToStr(Ord(Item.Value.Text[1]));
      end
      else if Entry = nil then
      begin
        if Told.IndexOf(First) < 0 then
          Note(mgTodo, Item.Line, Subject, AClass + ' has no ' + Written);
        Told.Add(First);
        Continue;
      end;
      if Assigned(Entry) and not CheckedValue(AObject, Item, Written, Entry, Subject, AIndent, Text) then
        Continue;
    end
    else
    begin
      if AIsRoot then
      begin
        var Known := False;
        for var I := 0 to FRules.A['form'].Count - 1 do
          Known := Known or SameText(FRules.A['form'].S[I], First);
        if not Known and FOwn then
        begin
          if Assigned(BaseAdapter) then
          begin
            if Item.Value.Kind <> dvBinary then
              FResolver.Adapters.Add(BaseAdapter, Written, Item.Value, FComponents, UnitText);
            if Item.Value.Kind = dvCollection then
              if Item.Value.Items.Count = 0 then
                Continue;
          end
          else if not FResolver.MayHave(FRootBase, First) then
          begin
            if Told.IndexOf(First) < 0 then
              Note(mgTodo, Item.Line, Subject, 'a form has no ' + Written + ', and ' + FRootBase + ' does not declare it');
            Told.Add(First);
            Continue;
          end
          else if FResolver.First(FRootBase + '.' + First) then
            Note(mgCheck, Item.Line, FRootBase + '.' + First, 'a property of the project''s ' + FRootBase + ', kept: its unit has to have it');
          RootKept := RootKept + [First];
        end
        else if not Known then
        begin
          if Told.IndexOf(First) < 0 then
            Note(mgTodo, Item.Line, Subject, 'a form has no ' + Written);
          Told.Add(First);
          Continue;
        end;
      end;
      var Number: Integer;
      if Item.Value.Kind = dvBinary then
      begin
        Note(mgTodo, Item.Line, Subject, 'binary data');
        Continue;
      end;
      Text := if (Item.Value.Kind = dvName) and NumberNamed(Item.Value.Text, Cursors, Number) then IntToStr(Number)
        else PlainValue(AObject.Name, Written, Item.Value, AIndent);
    end;
    { a block has more than one line: each is a line of the file }
    for var Line in (Pad(AIndent) + Written + ' = ' + Text).Split([#10]) do
      FLines.Add(Line);
    Inc(Carried);
  end;

  { the font: what differs from the form's }
  var FontStyle := '';
  if AIsRoot then
  begin
    FFormFont := Font;
    if IsIn(Font.Family, DefaultFonts) then
    begin
      Font.Family := '';
      { 8 and 9 points: the platform's own size }
      if (Font.Size > 10) and (Font.Size < 13) then
        Font.Size := 0;
    end;
  end
  else if not PaintsItself then
  begin
    if SameText(Font.Family, FFormFont.Family) then
      Font.Family := '';
    if SameValue(Font.Size, FFormFont.Size, 0.5) then
      Font.Size := 0;
  end;
  { its Style is another thing (a combo box): the Font itself }
  if not HasStyle then
  begin
    var Number: Integer;
    if NumberNamed(FontColor, Colors, Number) then
      FontColor := IntToStr(Number);
    if FontColor <> '' then
      FLines.Add(Pad(AIndent) + 'Font.Color = ' + FontColor);
    if Font.Size > 0 then
      FLines.Add(Pad(AIndent) + 'Font.Height = ' + IntToStr(-Round(Font.Size)));
    if Font.Family <> '' then
      FLines.Add(Pad(AIndent) + 'Font.Name = ' + Quote(Font.Family));
    if Length(FontNames) > 0 then
      FLines.Add(Pad(AIndent) + 'Font.Style = [' + string.Join(', ', FontNames) + ']');
    if (FontColor <> '') or (Font.Size > 0) or (Font.Family <> '') or (Length(FontNames) > 0) then
      Inc(Carried)
    else if FontLine > 0 then
      Inc(Dropped);
    Exit;
  end;
  if FontColor <> '' then
    FontStyle := 'color: ' + FontColor;
  if Font.Family <> '' then
    FontStyle := FontStyle + (if FontStyle <> '' then '; ' else '') + 'font-family: ''' + Font.Family + '''';
  if Font.Size > 0 then
    FontStyle := FontStyle + (if FontStyle <> '' then '; ' else '') + 'font-size: ' + IntToStr(Round(Font.Size)) + 'px';
  if (Length(FontNames) = 1) and SameText(FontNames[0], 'fsBold') then
    FontStyle := FontStyle + (if FontStyle <> '' then '; ' else '') + 'font-weight: bold'
  else if Length(FontNames) > 0 then
    { CSS here has no italics and no lines: the control's Font does }
    if Assigned(PropertyOf(ASchema, 'Font')) then
      FLines.Add(Pad(AIndent) + 'Font.Style = [' + string.Join(', ', FontNames) + ']')
    else
      Note(mgTodo, FontLine, DelphiClass + '.Font.Style', 'no ' + string.Join(', ', FontNames) + ' for the whole of it: set it on its controls');
  if FontStyle <> '' then
    Style := Style + (if Style <> '' then '; ' else '') + FontStyle;
  if FontLine > 0 then
    if FontStyle <> '' then Inc(Carried) else Inc(Dropped);
  if Style <> '' then
  begin
    FLines.Add(Pad(AIndent) + 'Style = ' + Quote(Style));
    if Assigned(Facts) then
      Facts.Styled.AddOrSetValue(LowerCase(AObject.Name), True);
  end;
end;

procedure TFormMigration.WriteChildren(AObject: TDfmObject; AIndent: Integer);
begin
  { TabOrder is left out where it is the control's place among the others }
  var Place := 0;
  for var Child in AObject.Children do
  begin
    for var I := Child.Properties.Count - 1 downto 0 do
      if SameText(Child.Properties[I].Name, 'TabOrder') then
      begin
        if Child.Properties[I].Value.IsWord(IntToStr(Place)) then
        begin
          Child.Properties.Delete(I);
          Inc(Dropped);
        end;
        Inc(Place);
      end;
    WriteObject(Child, AIndent);
  end;
end;

{ a class nobody here knows: its lines as a comment, what is on it one step up }
procedure TFormMigration.WriteUnknown(AObject: TDfmObject; AIndent: Integer);
begin
  FLines.Add(Pad(AIndent) + '// ' + AObject.Name + ': ' + AObject.TypeName + ' {');
  for var Item in AObject.Properties do
    if Item.Value.Kind <> dvBinary then
      for var Line in (Item.Name + ' = ' + PlainValue(AObject.Name, Item.Name, Item.Value, 0)).Split([#10]) do
        FLines.Add(Pad(AIndent) + '//   ' + Line);
  FLines.Add(Pad(AIndent) + '// }');
  var ParentLeft := AObject.Number('Left', 0);
  var ParentTop := AObject.Number('Top', 0);
  for var Child in AObject.Children do
    for var Item in Child.Properties do
      if (Item.Value.Kind = dvNumber) and SameText(Item.Name, 'Left') then
        Item.Value.Text := IntToStr(StrToIntDef(Item.Value.Text, 0) + ParentLeft)
      else if (Item.Value.Kind = dvNumber) and SameText(Item.Name, 'Top') then
        Item.Value.Text := IntToStr(StrToIntDef(Item.Value.Text, 0) + ParentTop);
  WriteChildren(AObject, AIndent);
end;

{ ---- small pictures as shapes: they stay sharp at any scale ---- }

function TFormMigration.ShapeFile(const APicture: TPointPicture): string;
begin
  Result := '';
  { as high as it is wide: an image list's are }
  var Side := Max(APicture.Width, APicture.Height);
  var Square := APicture.Part(-((Side - APicture.Width) div 2), -((Side - APicture.Height) div 2), Side, Side);
  var Shape := TraceSvg(Square);
  if Shape = '' then
    Exit;
  var At := FShapes.IndexOf(Shape);
  if At >= 0 then
    Exit(FShapeFiles[At]);
  Result := FStem + '.shape' + IntToStr(FShapes.Count + 1) + '.svg';
  FShapes.Add(Shape);
  FShapeFiles := FShapeFiles + [Result];
  var Extracted: TMigrateFile;
  Extracted.Name := Result;
  Extracted.Data := TEncoding.UTF8.GetBytes(Shape);
  Files := Files + [Extracted];
end;

{ whether the unit may use the picture of this button: it has to stay a Glyph then }
function TFormMigration.UsesGlyph(const AName: string): Boolean;

  function IsLetter(AAt: Integer): Boolean;
  begin
    Result := (AAt >= 1) and (AAt <= Length(UnitText)) and (CharInSet(UnitText[AAt], ['A'..'Z', 'a'..'z', '0'..'9', '_']) or (Ord(UnitText[AAt]) > 127));
  end;

begin
  Result := False;
  var Lower := LowerCase(UnitText);
  var At := Pos('glyph', Lower);
  while At > 0 do
  begin
    if not IsLetter(At - 1) and not IsLetter(At + 5) then
    begin
      var Finish := At - 1;
      while (Finish >= 1) and (UnitText[Finish] <= ' ') do
        Dec(Finish);
      if (Finish < 1) or (UnitText[Finish] <> '.') then
        Exit(True);
      Dec(Finish);
      while (Finish >= 1) and (UnitText[Finish] <= ' ') do
        Dec(Finish);
      var Start := Finish;
      while IsLetter(Start) do
        Dec(Start);
      var Owner := Copy(UnitText, Start + 1, Finish - Start);
      { of another component by its name: not this one's }
      if SameText(Owner, AName) or (FComponents.IndexOf(Owner) < 0) then
        Exit(True);
    end;
    At := Pos('glyph', Lower, At + 5);
  end;
end;

function TFormMigration.ShapeIndex(const AData: TBytes; AStates: Integer; out ASide: Integer): Integer;
const
  { larger than an icon: it stays a picture }
  LargestIcon = 64;
begin
  Result := -1;
  ASide := 0;
  var Extension: string;
  var Data := PictureIn(AData, Extension);
  var Picture: TPointPicture;
  if (Extension <> 'bmp') or not PointsOf(Data, AStates, Picture) or (Max(Picture.Width, Picture.Height) > LargestIcon) then
    Exit;
  var FileName := ShapeFile(Picture);
  if FileName = '' then
    Exit;
  Result := 0;
  while (Result < Length(FButtonFiles)) and (FButtonFiles[Result] <> FileName) do
    Inc(Result);
  if Result = Length(FButtonFiles) then
    FButtonFiles := FButtonFiles + [FileName];
  ASide := Max(Picture.Width, Picture.Height);
  FButtonSize := Max(FButtonSize, ASide);
end;

{ the picture of a button, in the form's image list }
procedure TFormMigration.ShapeGlyph(AObject: TDfmObject; ASchema: TJsonObject);
begin
  var Entry := PropertyOf(ASchema, 'Glyph');
  if FIsOnlyLike or Assigned(FAdapter) or (Entry = nil) or (PropertyOf(ASchema, 'Images') = nil) or (PropertyOf(ASchema, 'ImageIndex') = nil) or
    Assigned(AObject.Find('Images')) then
    Exit;
  var At := -1;
  for var I := 0 to AObject.Properties.Count - 1 do
    if SameText(AObject.Properties[I].Name, 'Glyph.Data') and (AObject.Properties[I].Value.Kind = dvBinary) then
      At := I;
  if (At < 0) or UsesGlyph(AObject.Name) then
    Exit;
  var Glyphs := AObject.Find('NumGlyphs');
  var Side: Integer;
  var Index := ShapeIndex(AObject.Properties[At].Value.Data, if Assigned(Glyphs) then StrToIntDef(Glyphs.Text, 1) else 1, Side);
  if Index < 0 then
    Exit;
  var Line := AObject.Properties[At].Line;
  AObject.Properties.Delete(At);
  AObject.Properties.Insert(At, TDfmProperty.Create('ImageIndex', TDfmValue.Create(dvNumber, IntToStr(Index)), Line));
  AObject.Properties.Insert(At, TDfmProperty.Create('Images', TDfmValue.Create(dvName, FButtonList), Line));
  if (Side <> 16) and Assigned(PropertyOf(ASchema, 'IconSize')) then
    AObject.Properties.Insert(At, TDfmProperty.Create('IconSize', TDfmValue.Create(dvNumber, IntToStr(Side)), Line));
end;

{ the pictures of an image list, which a .dfm has as Windows writes them: a head, a strip of the pictures, a strip of
  what is seen of them. A file for each, '' for one with nothing in it: the next ones keep their number }
function TFormMigration.ImagesOf(AObject: TDfmObject): TArray<string>;
const
  HeadSize = 28;
begin
  Result := nil;
  for var I := AObject.Properties.Count - 1 downto 0 do
  begin
    var Item := AObject.Properties[I];
    if not SameText(Item.Name, 'Bitmap') or (Item.Value.Kind <> dvBinary) then
      Continue;
    var Data := Item.Value.Data;
    if (Length(Data) < HeadSize + 54) or (Data[0] <> Ord('I')) or (Data[1] <> Ord('L')) then
      Exit;
    var Count := Data[4] or (Data[5] shl 8);
    var Width := Data[10] or (Data[11] shl 8);
    var Height := Data[12] or (Data[13] shl 8);
    var Strip, Mask: TPointPicture;
    if (Width = 0) or (Height = 0) or not PointsOf(Copy(Data, HeadSize, MaxInt), 0, Strip) or (Strip.Width < Width) then
      Exit;
    { where the first strip ends the second begins }
    var Bits := Data[HeadSize + 28];
    var Finish := HeadSize + PCardinal(@Data[HeadSize + 10])^ + Int64((Strip.Width * Bits + 31) div 32 * 4) * Strip.Height;
    var HasMask := (Finish < Length(Data)) and PointsOf(Copy(Data, Finish, MaxInt), 0, Mask) and (Mask.Width = Strip.Width) and (Mask.Height = Strip.Height);
    var Across := Strip.Width div Width;
    if ((Count + Across - 1) div Across) * Height > Strip.Height then
      Exit;

    for var J := 0 to Count - 1 do
    begin
      var Left := (J mod Across) * Width;
      var Top := (J div Across) * Height;
      var Picture := Strip.Part(Left, Top, Width, Height);
      var HasAlpha := False;
      for var Point in Picture.Points do
        HasAlpha := HasAlpha or ((Point shr 24) <> 0);
      if not HasAlpha then
        for var K := 0 to High(Picture.Points) do
          if not HasMask or ((Mask.Points[(Top + K div Width) * Mask.Width + Left + K mod Width] and $FFFFFF) = 0) then
            Picture.Points[K] := Picture.Points[K] or $FF000000;
      Result := Result + [ShapeFile(Picture)];
    end;
    Note(mgCheck, Item.Line, 'TImageList.Bitmap', 'the pictures, made into shapes: look at them');
    AObject.Properties.Delete(I);
  end;
end;

procedure TFormMigration.WriteImages(const AFiles: TArray<string>; AIndent: Integer);
begin
  if Length(AFiles) = 0 then
    Exit;
  FLines.Add(Pad(AIndent) + 'Items = [');
  for var FileName in AFiles do
  begin
    FLines.Add(Pad(AIndent + 1) + '{');
    if FileName <> '' then
      FLines.Add(Pad(AIndent + 2) + 'SvgText = file(' + Quote(FileName) + ')');
    FLines.Add(Pad(AIndent + 1) + '}');
  end;
  FLines.Add(Pad(AIndent) + ']');
  Inc(Carried);
end;

procedure TFormMigration.WriteObject(AObject: TDfmObject; AIndent: Integer);
begin
  var Name := AObject.Name;
  var IsNamed := Name <> '';
  if Name = '' then
  begin
    { no name in the .dfm: the form file wants one }
    var Number := 1;
    while FNames.IndexOf(Copy(AObject.TypeName, 2, MaxInt) + '_' + IntToStr(Number)) >= 0 do
      Inc(Number);
    Name := Copy(AObject.TypeName, 2, MaxInt) + '_' + IntToStr(Number);
    AObject.Name := Name;
  end;
  FNames.Add(Name);
  FComponent := Name;
  FComponentLine := FLines.Count + 1;

  var Found := FResolver.Resolve(AObject.TypeName);
  if Found.Dropped then
  begin
    Inc(Dropped);
    Exit;
  end;
  var Why := '';
  if Assigned(Found.Rule) then
    Why := if Found.Rule.S['report'] <> '' then Found.Rule.S['report'] else Found.Rule.S['check'];
  var ByHand := Assigned(Found.Rule) and (Found.Rule.S['report'] <> '');
  if ByHand and (Found.Rule.S['use'] <> '') then
    Why := Why + ' (' + Found.Rule.S['use'] + ')';
  { the base's own check is about code that uses the base }
  if (Why <> '') and (ByHand or not Found.Own) then
    Note(if ByHand then mgTodo else mgCheck, AObject.Line, AObject.TypeName, Why);
  if Found.Adapter <> '' then
  begin
    if Found.Known and FResolver.First(Found.Adapter) then
      Note(mgCheck, AObject.Line, Found.Adapter, 'an adapter on ' + Found.Chain[High(Found.Chain)] + ': it holds its properties, what it did is to be filled in');
  end
  else if Found.Own and (Found.Known or Found.Listed) and FResolver.First(AObject.TypeName) then
    Note(mgCheck, AObject.Line, AObject.TypeName, 'the project''s own, on ' + Found.Chain[High(Found.Chain)] + ': its unit is converted or written anew, on that class');

  var Canonical := Found.Name;
  var Schema := Found.Schema;
  var Known := Found.Known or (FProjectClasses.IndexOf(AObject.TypeName) >= 0);
  Known := Known or Found.Listed;
  if (ByHand or not Known) and (AObject.Kind <> doInherited) then
  begin
    if Why = '' then
      Note(mgTodo, AObject.Line, AObject.TypeName, 'an unknown component: name its counterpart in the project''s table (--table)');
    WriteUnknown(AObject, AIndent);
    Exit;
  end;
  if Assigned(Facts) then
    Facts.Fields.AddOrSetValue(LowerCase(Name), Canonical);
  if Assigned(Facts) and not IsNamed then
    Facts.Added.Add(Name + ': ' + Canonical + ';');
  FChain := Found.Chain;
  FOwn := Found.Own;
  FIsOnlyLike := FResolver.IsOnlyLike(Found);
  FAdapter := nil;
  if (Found.Adapter <> '') and Found.Known then
    FAdapter := FResolver.Adapters.Find(Found.Adapter, Found.Chain[High(Found.Chain)]);

  if AObject.Kind = doInherited then
    FLines.Add(Pad(AIndent) + 'inherited ' + Name + ' {')
  else
    FLines.Add(Pad(AIndent) + Name + ': ' + Canonical + ' {');
  if AObject.Kind <> doInherited then
    AddDefaults(AObject);
  Normalize(AObject, Schema);
  ShapeGlyph(AObject, Schema);
  var Images := if SameText(Canonical, 'TImageList') then ImagesOf(AObject) else nil;
  WriteProperties(AObject, Canonical, Schema, False, AIndent + 1);
  WriteImages(Images, AIndent + 1);
  WriteChildren(AObject, AIndent + 1);
  FLines.Add(Pad(AIndent) + '}');
  Inc(Carried);
end;

constructor TFormFacts.Create(const AClassName, ABase: string);
begin
  inherited Create;
  ClassName := AClassName;
  Base := ABase;
  Fields := TDictionary<string, string>.Create;
  Classes := TDictionary<string, string>.Create;
  Items := TDictionary<string, string>.Create;
  Added := TStringList.Create;
  Styled := TDictionary<string, Boolean>.Create;
end;

destructor TFormFacts.Destroy;
begin
  Fields.Free;
  Classes.Free;
  Items.Free;
  Added.Free;
  Styled.Free;
  inherited;
end;

{ every component is out until it is written }
procedure GatherFacts(AObject: TDfmObject; AFacts: TFormFacts);
begin
  for var Child in AObject.Children do
  begin
    if Child.Name <> '' then
    begin
      if SameText(Child.TypeName, 'TMenuItem') then
      begin
        var Menu: string;
        if not AFacts.Items.TryGetValue(LowerCase(AObject.Name), Menu) then
          Menu := AObject.Name;
        AFacts.Items.AddOrSetValue(LowerCase(Child.Name), Menu);
      end;
      AFacts.Fields.AddOrSetValue(LowerCase(Child.Name), '');
      AFacts.Classes.AddOrSetValue(LowerCase(Child.Name), Child.TypeName);
    end;
    GatherFacts(Child, AFacts);
  end;
end;

procedure GatherNames(AObject: TDfmObject; AInto: TStrings);
begin
  AInto.Add(AObject.Name);
  for var Child in AObject.Children do
    GatherNames(Child, AInto);
end;

function TFormMigration.Convert(ARoot: TDfmObject; const ASource, ATarget, AAncestor: string): string;
begin
  FSource := ASource;
  FTarget := ATarget;
  FStem := ChangeFileExt(ExtractFileName(ATarget), '');
  FLines.Clear;
  FNames.Clear;
  FShapes.Clear;
  FShapeFiles := nil;
  FButtonFiles := nil;
  FButtonSize := 16;
  FComponent := ARoot.Name;
  FComponentLine := 3;
  FPixelsPerInch := ARoot.Number('PixelsPerInch', 96);
  if FPixelsPerInch <= 0 then
    FPixelsPerInch := 96;

  FComponents.Clear;
  GatherNames(ARoot, FComponents);
  if Assigned(Facts) then
    GatherFacts(ARoot, Facts);
  FButtonList := ARoot.Name + 'Glyphs';
  while FComponents.IndexOf(FButtonList) >= 0 do
    FButtonList := FButtonList + '_';
  ReadMenus(ARoot);
  FComponent := ARoot.Name;
  FLines.Add('format 1');
  FLines.Add('');
  var Extends := '';
  if ARoot.Kind = doInherited then
    if AAncestor <> '' then
      Extends := ' extends ' + AAncestor
    else
      Note(mgTodo, ARoot.Line, ARoot.TypeName, 'an inherited form whose unit does not name its base: add "extends TBase"');
  FLines.Add('form ' + ARoot.Name + ': ' + ARoot.TypeName + Extends + ' {');

  var Schema: TJsonObject := nil;
  var Name := '';
  if IsIn(AAncestor, ['TFrame', 'TDataModule']) then
    Schema := SchemaOf(AAncestor, Name);
  FormSize(ARoot);
  FChain := if Assigned(Schema) then [ARoot.TypeName, Name] else ['TForm'];
  { a form class of the project's under this one: its properties stay, as a component's do }
  FOwn := (Schema = nil) and (AAncestor <> '') and not SameText(AAncestor, 'TForm') and (FProjectClasses.IndexOf(AAncestor) < 0);
  FRootBase := if FOwn then AAncestor else '';
  FAdapter := nil;
  WriteProperties(ARoot, Name, Schema, True, 1);
  WriteChildren(ARoot, 1);
  if Length(FButtonFiles) > 0 then
  begin
    FComponent := FButtonList;
    FComponentLine := FLines.Count + 1;
    FLines.Add(Pad(1) + FButtonList + ': TImageList {');
    if FButtonSize <> 16 then
      FLines.Add(Pad(2) + 'Size = ' + IntToStr(FButtonSize));
    WriteImages(FButtonFiles, 2);
    FLines.Add(Pad(1) + '}');
    if Assigned(Facts) then
    begin
      Facts.Fields.AddOrSetValue(LowerCase(FButtonList), 'TImageList');
      Facts.Added.Add(FButtonList + ': TImageList;');
    end;
    Note(mgCheck, ARoot.Line, 'Glyph', 'the pictures of the buttons and menu items, made into shapes: look at them, and at code of another unit that uses a Glyph');
  end;
  FLines.Add('}');

  Result := '';
  for var Line in FLines do
    Result := Result + Line + #10;
end;

end.
