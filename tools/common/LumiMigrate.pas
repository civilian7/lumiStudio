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
    { "check": "text" }       kept and told: it may work differently
    { "report": "text" }      left out and told, unless a value above took it

  "defaults" names what Delphi does not write - a property at its default - where the platform's default is another.

  A property without a rule is kept when the class has it (lumi form schema), else left out and told.

  Colors and fonts go to Style (docs: delphi-migrate); Delphi's defaults and what a control has from its form anyway
  are dropped, so that the platform's look shows. *)

interface

{$REGION 'uses'}
uses
  System.SysUtils, System.Classes, System.Generics.Collections, System.Json, LumiDfm;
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

  TFormMigration = class
  private type
    TFont = record
      Family: string;
      { in px; 0: not set }
      Size: Double;
    end;
  private
    FRules, FSchema: TJsonObject;
    FProjectClasses: TStrings;
    FLines: TStringList;
    FSource, FTarget, FStem: string;
    FPixelsPerInch: Integer;
    FFormFont: TFont;
    FNames: TStringList;
    { the component being written }
    FComponent: string;
    FComponentLine: Integer;
    procedure Note(AGrade: TMigrateGrade; ALine: Integer; const ASubject, AText: string);
    function SchemaOf(const AClass: string; out AName: string): TJsonObject;
    function PropertyOf(ASchema: TJsonObject; const AName: string): TJsonObject;
    function PathOf(ASchema: TJsonObject; const APath: string): TJsonObject;
    function HasRule(const AClass, AName: string): Boolean;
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
    procedure WriteUnknown(AObject: TDfmObject; AIndent: Integer);
  public
    Notes: TArray<TMigrateNote>;
    Files: TArray<TMigrateFile>;
    { properties and components carried over, and those left out without a word }
    Carried, Dropped: Integer;
    { ASchema: lumi form schema's answer; AProjectClasses: the project's own forms and frames }
    constructor Create(ARules, ASchema: TJsonObject; AProjectClasses: TStrings);
    destructor Destroy; override;
    { the form's text. AAncestor: the class its own comes from in the unit ('': not known) }
    function Convert(ARoot: TDfmObject; const ASource, ATarget, AAncestor: string): string;
  end;

{ AInto with AFrom's rules over it: an entry of AFrom replaces the one of the same name }
procedure MergeRules(AInto, AFrom: TJsonObject);

{ the class AClass comes from in the unit's text ('': not declared there) }
function AncestorIn(const AUnitText, AClass: string): string;

{ a color of a .dfm (a name or a number) as CSS; '' none (clNone, clDefault) }
function CssColorOf(const AColor: string): string;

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

  ThemedText = 'kept, but the control paints in its theme''s colors';

  { what a designer wrote for itself }
  DesignerProperties: array[0..5] of string = ('PixelsPerInch', 'TextHeight', 'DesignInfo', 'DesignSize', 'OldCreateOrder', 'IsControl');
  { measured in the pixels of the screen the form was made on }
  ScaledProperties: array[0..13] of string = ('Left', 'Top', 'Width', 'Height', 'ClientWidth', 'ClientHeight', 'ItemHeight', 'BorderWidth',
    'MinWidth', 'MinHeight', 'MaxWidth', 'MaxHeight', 'Right', 'Bottom');
  { the fonts Delphi gives a form by itself }
  DefaultFonts: array[0..8] of string = ('Tahoma', 'MS Sans Serif', 'MS Shell Dlg', 'MS Shell Dlg 2', 'Segoe UI', 'Malgun Gothic',
    '맑은 고딕', '굴림', 'Gulim');
  { a menu item's properties the platform's has by the same name }
  ItemProperties: array[0..10] of string = ('Action', 'Caption', 'Checked', 'Default', 'Enabled', 'GroupIndex', 'Hint', 'RadioItem',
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

function AncestorIn(const AUnitText, AClass: string): string;
begin
  var Tokens := Tokenize(AUnitText);
  for var I := 0 to High(Tokens) - 4 do
    if Tokens[I].IsWord(AClass) and Tokens[I + 1].IsWord('=') and Tokens[I + 2].IsWord('class') and Tokens[I + 3].IsWord('(') then
      Exit(Tokens[I + 4].Text);
  Result := '';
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

{ ---- the form ---- }

constructor TFormMigration.Create(ARules, ASchema: TJsonObject; AProjectClasses: TStrings);
begin
  inherited Create;
  FRules := ARules;
  FSchema := ASchema.O['classes'];
  FProjectClasses := AProjectClasses;
  FLines := TStringList.Create;
  FNames := TStringList.Create;
end;

destructor TFormMigration.Destroy;
begin
  FLines.Free;
  FNames.Free;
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
  Notes := Notes + [Item];
end;

{ the class in the form files' schema whatever its case (TDBEdit is TDbEdit); AName: as it is spelled there }
function TFormMigration.SchemaOf(const AClass: string; out AName: string): TJsonObject;
begin
  AName := AClass;
  for var I := 0 to FSchema.Count - 1 do
    if SameText(FSchema.Names[I], AClass) then
    begin
      AName := FSchema.Names[I];
      Exit(FSchema.O[AName]);
    end;
  Result := nil;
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
    dvList: Result := TextValue(ListText(AValue), AIndent);
    dvCollection:
      begin
        Result := '[' + #10;
        for var Item in AValue.Items do
        begin
          Result := Result + Pad(AIndent + 1) + '{' + #10;
          for var Inner in Item.Properties do
          begin
            var Name := Inner.Name;
            if Name.EndsWith('.Strings') then
              Name := Copy(Name, 1, Length(Name) - Length('.Strings'));
            Result := Result + Pad(AIndent + 2) + Name + ' = ' + PlainValue(AComponent, Inner.Name, Inner.Value, AIndent + 2) + #10;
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
  if Value.Kind = dvBinary then
  begin
    var Extension: string;
    var Picture := PictureIn(Value.Data, Extension);
    if Extension = '' then
    begin
      Refuse('binary data that is no picture');
      Exit;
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
    if IsIn(Item.Name, ItemProperties) then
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
    else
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
    if (Child.Kind = doObject) and IsIn(Child.TypeName, ['TPopupMenu', 'TMainMenu']) then
    begin
      var Items := TDfmValue.Create(dvCollection);
      for var Item in Child.Children do
        Items.Items.Add(MenuItem(Item));
      Child.Children.Clear;
      for var I := Child.Properties.Count - 1 downto 0 do
        if not SameText(Child.Properties[I].Name, 'OnPopup') then
        begin
          FComponent := Child.Name;
          if not IsIn(Child.Properties[I].Name, ['Left', 'Top']) then
            Note(mgTodo, Child.Properties[I].Line, Child.TypeName + '.' + Child.Properties[I].Name, 'a menu has no ' + Child.Properties[I].Name);
          Child.Properties.Delete(I);
        end;
      if SameText(Child.TypeName, 'TMainMenu') then
      begin
        { a menu bar is a control on the form, not a component it names }
        FComponent := Child.Name;
        Child.TypeName := 'TMenuBar';
        Child.Properties.Insert(0, TDfmProperty.Create('Align', TDfmValue.Create(dvName, 'alTop'), Child.Line));
        Note(mgCheck, Child.Line, 'TMainMenu', 'a TMenuBar, a control at the top: the form''s height includes it');
      end;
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
  if FRules.O['defaults'].Types[AObject.TypeName] <> jdtObject then
    Exit;
  var Defaults := FRules.O['defaults'].O[AObject.TypeName];
  for var I := 0 to Defaults.Count - 1 do
  begin
    var Name := Defaults.Names[I];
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
    var Number: Integer;
    AObject.Properties.Add(TDfmProperty.Create(Name,
      TDfmValue.Create(if TryStrToInt(Text, Number) then dvNumber else dvName, Text), AObject.Line));
  end;
end;

procedure TFormMigration.WriteProperties(AObject: TDfmObject; const AClass: string; ASchema: TJsonObject; AIsRoot: Boolean; AIndent: Integer);
begin
  var Style := '';
  var DelphiClass := if AIsRoot and (ASchema = nil) then 'TForm' else AObject.TypeName;
  var StyleEntry := PropertyOf(ASchema, 'Style');
  var HasStyle := (AIsRoot and (ASchema = nil)) or (Assigned(StyleEntry) and (StyleEntry.S['kind'] = 'text'));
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
      (HasStyle and IsIn(Name, ['ParentFont', 'ParentColor'])) then
    begin
      Inc(Dropped);
      Continue;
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
    var RuleClass := '';
    var RuleName := '';
    for var Candidate in [DelphiClass, '*'] do
      for var Key in [Name, First] do
        if (RuleClass = '') and HasRule(Candidate, Key) and
          { "*" is for what the class does not have }
          ((Candidate <> '*') or (PathOf(ASchema, Name) = nil) or (FRules.O['props'].O['*'].Types[Key] = jdtObject)) and
          { a place on a form of a class that has one, a Style of the same kind }
          not ((Candidate = '*') and ((IsIn(Key, ['Left', 'Top']) and (Assigned(PropertyOf(ASchema, Key)) or (ASchema = nil))) or
            (SameText(Key, 'Style') and Assigned(StyleEntry) and not HasStyle))) then
        begin
          RuleClass := Candidate;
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
        Item.Value.Text := Rule.O['values'].S[Plain];
        Item.Value.Kind := dvName;
      end
      else if Rule.S['report'] <> '' then
      begin
        if Told.IndexOf(RuleName) < 0 then
          Note(mgTodo, Item.Line, DelphiClass + '.' + RuleName, Rule.S['report']);
        Told.Add(RuleName);
        Continue;
      end;
      if Rule.S['check'] <> '' then
        Note(mgCheck, Item.Line, DelphiClass + '.' + RuleName, Rule.S['check']);
      if Rule.S['to'] <> '' then
        Written := Rule.S['to'];
    end
    { a control's own color; the usual ones are the platform's look }
    else if SameText(Name, 'Color') and not HasStyle and IsIn(Item.Value.Text, ['clBtnFace', 'clWindow']) then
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

    if SameText(Name, 'Color') and not HasStyle and Assigned(PropertyOf(ASchema, 'Color')) then
      Note(mgCheck, Item.Line, DelphiClass + '.Color', ThemedText);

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
    if Assigned(ASchema) then
    begin
      var Entry := PathOf(ASchema, Written);
      if Entry = nil then
      begin
        if Told.IndexOf(First) < 0 then
          Note(mgTodo, Item.Line, Subject, AClass + ' has no ' + Written);
        Told.Add(First);
        Continue;
      end;
      if not CheckedValue(AObject, Item, Written, Entry, Subject, AIndent, Text) then
        Continue;
    end
    else
    begin
      if AIsRoot then
      begin
        var Known := False;
        for var I := 0 to FRules.A['form'].Count - 1 do
          Known := Known or SameText(FRules.A['form'].S[I], First);
        if not Known then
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
  else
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
    begin
      FLines.Add(Pad(AIndent) + 'Font.Color = ' + FontColor);
      Note(mgCheck, FontLine, DelphiClass + '.Font.Color', ThemedText);
    end;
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
    FLines.Add(Pad(AIndent) + 'Style = ' + Quote(Style));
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

procedure TFormMigration.WriteObject(AObject: TDfmObject; AIndent: Integer);
begin
  var Name := AObject.Name;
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

  var ClassName_ := AObject.TypeName;
  var Classes := FRules.O['classes'];
  var Told := False;
  if Classes.Contains(ClassName_) then
  begin
    if Classes.Types[ClassName_] <> jdtObject then
    begin
      Inc(Dropped);
      Exit;
    end;
    var Rule := Classes.O[ClassName_];
    var Why := if Rule.S['report'] <> '' then Rule.S['report'] else Rule.S['check'];
    if Why <> '' then
      Note(if Rule.S['report'] <> '' then mgTodo else mgCheck, AObject.Line, ClassName_, Why);
    Told := Rule.S['report'] <> '';
    if Rule.S['to'] <> '' then
      ClassName_ := Rule.S['to'];
  end;

  var Canonical: string;
  var Schema := SchemaOf(ClassName_, Canonical);
  if Assigned(Schema) and not Schema.B['component'] then
    Schema := nil;
  var Known := Assigned(Schema) or (FProjectClasses.IndexOf(ClassName_) >= 0);
  for var I := 0 to FRules.A['known'].Count - 1 do
    Known := Known or SameText(FRules.A['known'].S[I], ClassName_);
  if (Told or not Known) and (AObject.Kind <> doInherited) then
  begin
    if not Told then
      Note(mgTodo, AObject.Line, AObject.TypeName, 'an unknown component: name its counterpart in --rules');
    WriteUnknown(AObject, AIndent);
    Exit;
  end;

  if AObject.Kind = doInherited then
    FLines.Add(Pad(AIndent) + 'inherited ' + Name + ' {')
  else
    FLines.Add(Pad(AIndent) + Name + ': ' + Canonical + ' {');
  if AObject.Kind <> doInherited then
    AddDefaults(AObject);
  WriteProperties(AObject, Canonical, Schema, False, AIndent + 1);
  WriteChildren(AObject, AIndent + 1);
  FLines.Add(Pad(AIndent) + '}');
  Inc(Carried);
end;

function TFormMigration.Convert(ARoot: TDfmObject; const ASource, ATarget, AAncestor: string): string;
begin
  FSource := ASource;
  FTarget := ATarget;
  FStem := ChangeFileExt(ExtractFileName(ATarget), '');
  FLines.Clear;
  FNames.Clear;
  FComponent := ARoot.Name;
  FComponentLine := 3;
  FPixelsPerInch := ARoot.Number('PixelsPerInch', 96);
  if FPixelsPerInch <= 0 then
    FPixelsPerInch := 96;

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
  WriteProperties(ARoot, Name, Schema, True, 1);
  WriteChildren(ARoot, 1);
  FLines.Add('}');

  Result := '';
  for var Line in FLines do
    Result := Result + Line + #10;
end;

end.
