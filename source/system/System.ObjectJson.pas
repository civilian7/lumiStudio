unit System.ObjectJson;

{ An object's published properties as JSON and back: the one place that knows how a property becomes a JSON value
  (settings, a control's options handed to a script or an AI tool, a saved layout).

    var Json := TObjectJson.Save(Chart);                 the values that differ from a new TChart's
    var Problems := TObjectJson.Apply(Chart, Json);      only the keys the JSON has; what failed is returned
    var Schema := TObjectJson.Schema(Chart);             the keys, their kinds and values

  The key is the property's name ([Persistent('key')] gives another); reading ignores case.

    integer, Int64                 number
    Single, Double, Currency       number (the shortest text that reads back as the same value)
    Boolean                        true / false
    string, Char                   string
    enumeration                    "sckCandle"; "candle" is read too (the prefix left out)
    set                            ["fsBold","fsItalic"]; the string "[fsBold,fsItalic]" is read too
    TDateTime, TDate, TTime        "2026-12-25T09:30:00", "2026-12-25", "09:30:00" (ISO 8601, local time)
    a nested object                an object
    TStrings                       ["line", "line"]; one string is read as its Text. A list whose lines have more
                                   than their text (IJsonLines: a combo box's values) takes an array of objects too
    TCollection                    an array of objects: the array replaces every item (the class is the
                                   collection's ItemClass, never a name from the JSON)
    a component                    its Name, looked for under the same Owner; null is nil
    a registered type              what its converter writes (RegisterType: Vcl.ObjectJsonTypes gives TColor)
    events                         left out
    records, arrays, variants, interfaces   left out ("kind": "other" in the schema)

  Attributes: [Transient] is never written or read, [Secret] only with ojIncludeSecrets. A key that begins with "$"
  is reserved ("$version") and passed over.

  Apply goes on after a failure and returns what went wrong; nothing is taken back. When the other keys are in, a
  property that could not be set, or that no longer has the value (its setter cut it to a Max that came later, or
  a later key's setter changed it), is set once more. ojCheckOnly sets nothing and reports the same problems
  except those only a setter can raise.

  An object with keys of its own that are not published properties implements IJsonExtras.

  The state (the cache of each class's properties, the registered types, aliases and update scopes) is made on
  first use, not in an initialization section: a package loaded later may use this unit before the program does.
  What a package registered it takes back before it is unloaded (Unregister, UnregisterType). }

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.TypInfo,
  System.Json;
{$ENDREGION}

const
  { TJsonProblem.Code }
  jpUnknownKey = 'unknownKey';
  jpBadValue = 'badValue';
  jpReadOnly = 'readOnly';
  jpSetterError = 'setterError';
  jpNoComponent = 'noComponent';
  jpTooDeep = 'tooDeep';

  { objects inside objects, counted from the one given }
  ObjectJsonMaxDepth = 32;

type
  { [Persistent('name')] on a published property: its key (default: the property's name). On a class:
    System.Settings reads the file's name and the settings' version from it. }
  PersistentAttribute = class(TCustomAttribute)
  private
    FName: string;
    FVersion: Integer;
  public
    constructor Create(const AName: string; AVersion: Integer = 1);
    property Name: string read FName;
    property Version: Integer read FVersion;
  end;

  { [Transient]: a published property that is never written or read }
  TransientAttribute = class(TCustomAttribute);

  { [Secret]: a property that is not written to JSON (System.Settings keeps it in the Credential Manager) }
  SecretAttribute = class(TCustomAttribute);

  { What Apply could not do. }
  TJsonProblem = record
    { "Axes[1].Min" }
    Path: string;
    { jpUnknownKey, jpBadValue, jpReadOnly, jpSetterError, jpNoComponent, jpTooDeep }
    Code: string;
    { a sentence for a person or a log }
    Text: string;
    { what would have been taken ("one of sckCandle, sckBar", "a number"); for an unknown key the nearest key }
    Expected: string;
  end;
  TJsonProblems = TArray<TJsonProblem>;

  TObjectJsonOption = (
    { Save: leave out what a new object of the class has (and what "stored" and "default" say need not be kept) }
    ojSkipDefaults,
    { Save: leave out a component's place (Left, Top, Width, Height, Align, Anchors, TabOrder, Margins ...) }
    ojSkipLayout,
    { Apply: set nothing, only report }
    ojCheckOnly,
    { Save and Apply: [Secret] properties too }
    ojIncludeSecrets);
  TObjectJsonOptions = set of TObjectJsonOption;

  { The keys of an object that are not published properties. Save calls SaveJsonExtras after the properties; Apply
    calls ApplyJsonExtras after them, and the keys it returns in AHandledKeys are not reported as unknown. With
    ojCheckOnly in AOptions ApplyJsonExtras only reports. The paths of its problems are relative to the object. }
  IJsonExtras = interface
    ['{6E0B5C7A-4F1D-4B8E-9C52-1D7A3E9F4B60}']
    procedure SaveJsonExtras(AJson: TJsonObject; AOptions: TObjectJsonOptions);
    procedure ApplyJsonExtras(AJson: TJsonObject; AOptions: TObjectJsonOptions; var AProblems: TJsonProblems;
      var AHandledKeys: TArray<string>);
  end;

  { A TStrings whose lines have more than their text (a combo box's values and icons) implements it: its lines are
    then read from an array of objects as well as from one of strings. }
  IJsonLines = interface
    ['{0C6D1B0E-5B1F-4E0B-9A67-3F0C2C1F7D52}']
    { the lines as objects put into ALines; False, with nothing put, when their text says it all }
    function SaveJsonLines(ALines: TJsonArray): Boolean;
    { an empty collection whose items' published properties are what a line may have; the caller frees it }
    function CreateJsonLines: TCollection;
    { ALines in place of the lines there are }
    procedure AssignJsonLines(ALines: TCollection);
  end;

  { A type this unit does not know (a color, a cursor, a picture) as JSON. Registered by its type information;
    whoever registers it owns it and takes it back (UnregisterType) before freeing it. }
  TJsonTypeConverter = class
  public
    { the kind's name in a schema ("color") }
    function SchemaKind: string; virtual; abstract;
    { what a value looks like, for a problem's Expected ("a color") }
    function Expected: string; virtual; abstract;
    { the property's value put into AJson under AKey }
    procedure Save(AObject: TObject; AProp: PPropInfo; AJson: TJsonObject; const AKey: string); virtual; abstract;
    { AValue set into the property; False when it is not a value of this type. ACheckOnly: only say whether it is
      one (AObject may then be nil). }
    function Apply(AObject: TObject; AProp: PPropInfo; AValue: PJsonDataValue; ACheckOnly: Boolean): Boolean;
      virtual; abstract;
  end;

  TJsonPropertyKind = (jpkInteger, jpkFloat, jpkBoolean, jpkString, jpkChar, jpkEnum, jpkSet, jpkDateTime, jpkDate,
    jpkTime, jpkObject, jpkStrings, jpkCollection, jpkComponent, jpkEvent, jpkCustom, jpkOther);

  { One published property of a class, as the cache keeps it. }
  TJsonPropertyInfo = record
    Info: PPropInfo;
    PropName: string;
    { [Persistent('key')] or PropName }
    Key: string;
    { by the declared type; an object property is looked at again when its value is known }
    Kind: TJsonPropertyKind;
    { the declared class of an object property }
    PropClass: TClass;
    ReadOnly: Boolean;
    Transient: Boolean;
    Secret: Boolean;
    { one of the layout names (RegisterLayoutProperty); left out by ojSkipLayout when the object is a component }
    Layout: Boolean;
  end;

  { BeginUpdate / EndUpdate of a class, for RegisterUpdateScope }
  TObjectJsonScopeProc = procedure(AObject: TObject);

  TObjectJson = class
  public
    { The object as JSON; the caller frees it. }
    class function Save(AObject: TObject; AOptions: TObjectJsonOptions = [ojSkipDefaults]): TJsonObject; static;
    { The keys of AJson set into the object, in their order. What could not be set is returned; the rest is set. }
    class function Apply(AObject: TObject; AJson: TJsonObject; AOptions: TObjectJsonOptions = []): TJsonProblems; static;
    { The keys a class takes: "class", and "properties" with a member for each key - its "kind", and where they
      apply "readOnly", "values" (an enumeration's or a set's), "default", "class" and "properties" (a nested
      object), "itemClass" and "item" (a collection, a combo box's lines), "aliases", "layout", "secret"; "extras" when the object has
      keys of its own. From an object the nested objects and the collections' items are those it has; from a
      class, the declared ones (a collection's item class is not known). }
    class function Schema(AClass: TClass): TJsonObject; overload; static;
    class function Schema(AObject: TObject): TJsonObject; overload; static;

    { A type's converter (TypeInfo(TColor)). Registering a type again replaces its converter. }
    class procedure RegisterType(AType: PTypeInfo; AConverter: TJsonTypeConverter); static;
    class procedure UnregisterType(AType: PTypeInfo); static;
    { A key a class (and its descendants) used to have: read as AProperty, never written. }
    class procedure RegisterAlias(AClass: TClass; const AOldKey, AProperty: string); static;
    { Called around Apply for an object of AClass (or a descendant): once before the first key, once after the
      last, whatever failed in between. The nearest registered ancestor is used. }
    class procedure RegisterUpdateScope(AClass: TClass; ABegin, AEnd: TObjectJsonScopeProc); static;
    { Everything registered for AClass and its descendants (aliases, update scopes), and their cached properties:
      a package calls it for its classes before it is unloaded. }
    class procedure Unregister(AClass: TClass); static;
    { A property name ojSkipLayout leaves out of a component. }
    class procedure RegisterLayoutProperty(const APropName: string); static;
    class procedure UnregisterLayoutProperty(const APropName: string); static;
    { Forget every class's cached properties (they are read again on next use). What is registered stays. }
    class procedure ClearCache; static;
    { how many classes are cached (tests) }
    class function CachedClassCount: Integer; static;

    { The published properties of a class, in their order, from the cache. }
    class function Properties(AClass: TClass): TArray<TJsonPropertyInfo>; static;
    { The property a key means (the key or an alias, any case; [Transient] ones are not found). }
    class function FindProperty(AClass: TClass; const AKey: string; out AProperty: TJsonPropertyInfo): Boolean; static;
    { One property's value put into AJson under AKey, whatever its value; False when there is nothing to write (an
      event, a kind that is left out, a nil object). AOptions are for the objects in it. }
    class function SaveProperty(AObject: TObject; AProp: PPropInfo; AJson: TJsonObject; const AKey: string;
      AOptions: TObjectJsonOptions = [ojIncludeSecrets]): Boolean; static;
    { One JSON value set into a property; False with AProblem when it could not be. }
    class function ApplyProperty(AObject: TObject; AProp: PPropInfo; AValue: PJsonDataValue; out AProblem: TJsonProblem;
      AOptions: TObjectJsonOptions = []): Boolean; static;
  end;

{ a JSON value as compact text, shortened when long: what a problem's Text quotes }
function JsonValueSummary(AValue: PJsonDataValue): string;

implementation

{$REGION 'uses'}
uses
  System.Math,
  System.SyncObjs,
  System.Generics.Collections,
  System.TypInfoExt;
{$ENDREGION}

const
  { a component's place: what ojSkipLayout leaves out unless the list is changed }
  DefaultLayoutNames: array[0..9] of string = ('Left', 'Top', 'Width', 'Height', 'Align', 'AlignWithMargins',
    'Anchors', 'Margins', 'Constraints', 'TabOrder');

  NoDefaultValue = Longint($80000000);

  { the first Double that does not round to a Single: the largest Single and half a step }
  SingleLimit = 3.4028235677973366e38;

type
  TClassMeta = class;

  IClassMeta = interface
    function Meta: TClassMeta;
  end;

  { What is known of a class, built once. Never changed after it is built: a thread that holds one keeps it while
    the cache is cleared. }
  TClassMeta = class(TInterfacedObject, IClassMeta)
  public
    ClassRef: TClass;
    Props: TArray<TJsonPropertyInfo>;
    { beside Props: the registered converter of a jpkCustom property }
    Converters: TArray<TJsonTypeConverter>;
    { beside Props: the old keys read as the property }
    Aliases: TArray<TArray<string>>;
    { lower case key or alias -> position in Props }
    Keys: TDictionary<string, Integer>;
    ScopeBegin, ScopeEnd: TObjectJsonScopeProc;
    HasExtras: Boolean;
    destructor Destroy; override;
    function Meta: TClassMeta;
    function Find(const AKey: string): Integer;
    function PositionOf(AProp: PPropInfo): Integer;
  end;

  TAliasEntry = record
    ClassRef: TClass;
    OldKey, PropName: string;
  end;

  TScopeEntry = record
    ClassRef: TClass;
    BeginProc, EndProc: TObjectJsonScopeProc;
  end;

  TObjectJsonState = class
  public
    Guard: TCriticalSection;
    Metas: TDictionary<Pointer, IClassMeta>;
    Converters: TDictionary<Pointer, TJsonTypeConverter>;
    Aliases: TArray<TAliasEntry>;
    Scopes: TArray<TScopeEntry>;
    Layout: TStringList;
    Invariant: TFormatSettings;
    constructor Create;
    destructor Destroy; override;
  end;

  TPersistentAccess = class(TPersistent);

var
  GState: TObjectJsonState;

{ ---- the state ---- }

constructor TObjectJsonState.Create;
begin
  inherited Create;
  Guard := TCriticalSection.Create;
  Metas := TDictionary<Pointer, IClassMeta>.Create;
  Converters := TDictionary<Pointer, TJsonTypeConverter>.Create;
  Layout := TStringList.Create;
  Layout.CaseSensitive := False;
  for var I := Low(DefaultLayoutNames) to High(DefaultLayoutNames) do
    Layout.Add(DefaultLayoutNames[I]);
  Invariant := DefaultFormatSettings;
  Invariant.DecimalSeparator := '.';
  Invariant.ThousandSeparator := #0;
end;

destructor TObjectJsonState.Destroy;
begin
  Layout.Free;
  Converters.Free;
  Metas.Free;
  Guard.Free;
  inherited Destroy;
end;

{ made on first use (two threads asking at once: one is kept) }
function State: TObjectJsonState;
begin
  if GState = nil then
  begin
    var Made := TObjectJsonState.Create;
    if InterlockedCompareExchange(Pointer(GState), Pointer(Made), nil) <> nil then
      Made.Free;
  end;
  Result := GState;
end;

{ ---- attributes ---- }

constructor PersistentAttribute.Create(const AName: string; AVersion: Integer);
begin
  inherited Create;
  FName := AName;
  FVersion := AVersion;
end;

{ ---- values ---- }

function JsonValueSummary(AValue: PJsonDataValue): string;
begin
  if (AValue = nil) or AValue^.IsNull then
    Exit('null');
  case AValue^.Typ of
    jdtString: Result := JsonValueText(AValue^.Value);
    jdtBool: Result := if AValue^.BoolValue then 'true' else 'false';
    jdtArray: Result := AValue^.ArrayValue.ToJSON(True);
    jdtObject: Result := AValue^.ObjectValue.ToJSON(True);
  else
    Result := AValue^.Value;
  end;
  if Length(Result) > 80 then
    Result := Copy(Result, 1, 77) + '...';
end;

function MakeProblem(const APath, ACode, AText, AExpected: string): TJsonProblem;
begin
  Result.Path := APath;
  Result.Code := ACode;
  Result.Text := AText;
  Result.Expected := AExpected;
end;

function JoinPath(const APath, AKey: string): string;
begin
  Result := if APath = '' then AKey else APath + '.' + AKey;
end;

function IsNumber(AValue: PJsonDataValue): Boolean;
begin
  Result := AValue^.Typ in [jdtInt, jdtLong, jdtULong, jdtFloat];
end;

function NumberOf(AValue: PJsonDataValue): Double;
begin
  case AValue^.Typ of
    jdtInt: Result := AValue^.IntValue;
    jdtLong: Result := AValue^.LongValue;
    jdtULong: Result := AValue^.ULongValue;
  else
    Result := AValue^.FloatValue;
  end;
end;

{ a whole number that fits Int64 }
function TryInteger(AValue: PJsonDataValue; out AInteger: Int64): Boolean;
begin
  AInteger := 0;
  Result := True;
  case AValue^.Typ of
    jdtInt: AInteger := AValue^.IntValue;
    jdtLong: AInteger := AValue^.LongValue;
    jdtULong:
      begin
        var Unsigned := AValue^.ULongValue;
        Result := Unsigned <= UInt64(High(Int64));
        if Result then
          AInteger := Int64(Unsigned);
      end;
    jdtFloat:
      begin
        { 1e3 and 5.0 are whole numbers: JSON has one kind of number }
        var Float := AValue^.FloatValue;
        Result := (Frac(Float) = 0) and (Float >= -9223372036854775808.0) and (Float < 9223372036854775808.0);
        if Result then
          AInteger := Trunc(Float);
      end;
  else
    Result := False;
  end;
end;

{ the shortest decimal that reads back as the same Single, as the Double a JSON number holds }
function SingleAsDouble(AValue: Single): Double;
begin
  Result := AValue;
  if IsNan(Result) or IsInfinite(Result) then
    Exit;
  for var Digits := 6 to 9 do
  begin
    var Text := FloatToStrF(Result, ffGeneral, Digits, 0, State.Invariant);
    var Back: Double;
    if TryStrToFloat(Text, Back, State.Invariant) and (Single(Back) = AValue) then
      Exit(Back);
  end;
end;

type
  TDateKind = (dkDateTime, dkDate, dkTime);

function DateText(AValue: TDateTime; AKind: TDateKind): string;
var
  Year, Month, Day, Hour, Minute, Second, Milli: Word;
begin
  DecodeDate(AValue, Year, Month, Day);
  DecodeTime(AValue, Hour, Minute, Second, Milli);
  var DatePart := Format('%.4d-%.2d-%.2d', [Year, Month, Day]);
  var TimePart := Format('%.2d:%.2d:%.2d', [Hour, Minute, Second]);
  if Milli <> 0 then
    TimePart := TimePart + Format('.%.3d', [Milli]);
  Result := case AKind of
    dkDate: DatePart;
    dkTime: TimePart;
  else
    DatePart + 'T' + TimePart;
end;

{ "2026-12-25", "2026-12-25T09:30", "2026-12-25 09:30:00.250", "...Z", "...+09:00"; for a time "09:30[:00[.250]]" }
function TryDateText(const AText: string; AKind: TDateKind; out AValue: TDateTime): Boolean;
var
  Source: string;
  Position: Integer;

  function Digits(ACount: Integer; out ANumber: Integer): Boolean;
  begin
    ANumber := 0;
    if Position + ACount - 1 > Length(Source) then
      Exit(False);
    for var I := 0 to ACount - 1 do
    begin
      var Symbol := Source[Position + I];
      if (Symbol < '0') or (Symbol > '9') then
        Exit(False);
      ANumber := ANumber * 10 + Ord(Symbol) - Ord('0');
    end;
    Position += ACount;
    Result := True;
  end;

  function Symbol(AWanted: Char): Boolean;
  begin
    Result := (Position <= Length(Source)) and (Source[Position] = AWanted);
    if Result then
      Position += 1;
  end;

  function TimePart(out ATime: TDateTime): Boolean;
  var
    Hour, Minute, Second, Milli: Integer;
  begin
    Second := 0;
    Milli := 0;
    if not (Digits(2, Hour) and Symbol(':') and Digits(2, Minute)) then
      Exit(False);
    if Symbol(':') then
    begin
      if not Digits(2, Second) then
        Exit(False);
      if Symbol('.') or Symbol(',') then
      begin
        { any number of fraction digits; the first three are the milliseconds }
        var Scale := 100;
        var Any := False;
        while (Position <= Length(Source)) and (Source[Position] >= '0') and (Source[Position] <= '9') do
        begin
          Milli += (Ord(Source[Position]) - Ord('0')) * Scale;
          Scale := Scale div 10;
          Position += 1;
          Any := True;
        end;
        if not Any then
          Exit(False);
      end;
    end;
    Result := (Hour < 24) and (Minute < 60) and (Second < 60) and
      TryEncodeTime(Word(Hour), Word(Minute), Word(Second), Word(Milli), ATime);
  end;

var
  Year, Month, Day: Integer;
  DatePart, Time: TDateTime;
begin
  AValue := 0;
  Source := Trim(AText);
  Position := 1;
  if AKind = dkTime then
  begin
    Result := TimePart(AValue) and (Position > Length(Source));
    Exit;
  end;
  if not (Digits(4, Year) and Symbol('-') and Digits(2, Month) and Symbol('-') and Digits(2, Day)) then
    Exit(False);
  if not TryEncodeDate(Word(Year), Word(Month), Word(Day), DatePart) then
    Exit(False);
  Time := 0;
  var Universal := False;
  var OffsetMinutes := 0;
  if Position <= Length(Source) then
  begin
    if not (Symbol('T') or Symbol('t') or Symbol(' ')) then
      Exit(False);
    if not TimePart(Time) then
      Exit(False);
    if Symbol('Z') or Symbol('z') then
      Universal := True
    else if (Position <= Length(Source)) and ((Source[Position] = '+') or (Source[Position] = '-')) then
    begin
      var Negative := Source[Position] = '-';
      Position += 1;
      var OffsetHour, OffsetMinute: Integer;
      OffsetMinute := 0;
      if not Digits(2, OffsetHour) then
        Exit(False);
      if Symbol(':') or (Position <= Length(Source)) then
        if not Digits(2, OffsetMinute) then
          Exit(False);
      OffsetMinutes := OffsetHour * 60 + OffsetMinute;
      if Negative then
        OffsetMinutes := -OffsetMinutes;
      Universal := True;
    end;
    if Position <= Length(Source) then
      Exit(False);
  end;
  { a date before 1899-12-30 counts its time backwards }
  AValue := if DatePart < 0 then DatePart - Time else DatePart + Time;
  if Universal then
    AValue := UniversalTimeToLocal(AValue - OffsetMinutes / MinsPerDay);
  if AKind = dkDate then
    AValue := Int(AValue);
  Result := True;
end;

{ the leading lower case letters of an enumeration's name are its prefix: "sckCandle" is also "candle" }
function TryEnumOrdinal(AType: PTypeInfo; const AText: string; out AOrdinal: Integer): Boolean;
begin
  AOrdinal := -1;
  if AText = '' then
    Exit(False);
  var Data := GetTypeData(AType);
  for var I := Data^.MinValue to Data^.MaxValue do
    if SameText(GetEnumName(AType, I), AText) then
    begin
      AOrdinal := I;
      Exit(True);
    end;
  for var I := Data^.MinValue to Data^.MaxValue do
  begin
    var EnumName := GetEnumName(AType, I);
    var Start := 1;
    while (Start <= Length(EnumName)) and (EnumName[Start] >= 'a') and (EnumName[Start] <= 'z') do
      Start += 1;
    if (Start > 1) and (Start <= Length(EnumName)) and SameText(Copy(EnumName, Start, MaxInt), AText) then
    begin
      AOrdinal := I;
      Exit(True);
    end;
  end;
  Result := False;
end;

function EnumList(AType: PTypeInfo): string;
begin
  Result := string.Join(', ', EnumNames(AType));
end;

function DateKindOf(AType: PTypeInfo; out AKind: TDateKind): Boolean;
begin
  var TypeName := string(AType^.Name);
  Result := True;
  if SameText(TypeName, 'TDateTime') then
    AKind := dkDateTime
  else if SameText(TypeName, 'TDate') then
    AKind := dkDate
  else if SameText(TypeName, 'TTime') then
    AKind := dkTime
  else
    Result := False;
end;

function KindOfType(AType: PTypeInfo; out AClass: TClass): TJsonPropertyKind;
begin
  AClass := nil;
  case AType^.Kind of
    tkInteger, tkInt64, tkQWord: Result := jpkInteger;
    tkChar, tkWChar, tkUChar: Result := jpkChar;
    tkBool: Result := jpkBoolean;
    tkEnumeration: Result := jpkEnum;
    tkSet: Result := jpkSet;
    tkFloat:
      begin
        var DateKind: TDateKind;
        if not DateKindOf(AType, DateKind) then
          Result := jpkFloat
        else if DateKind = dkDate then
          Result := jpkDate
        else if DateKind = dkTime then
          Result := jpkTime
        else
          Result := jpkDateTime;
      end;
    tkSString, tkLString, tkAString, tkWString, tkUString: Result := jpkString;
    tkMethod: Result := jpkEvent;
    tkClass:
      begin
        AClass := GetTypeData(AType)^.ClassType;
        if AClass = nil then
          Result := jpkOther
        else if AClass.InheritsFrom(TComponent) then
          Result := jpkComponent
        else if AClass.InheritsFrom(TStrings) then
          Result := jpkStrings
        else if AClass.InheritsFrom(TCollection) then
          Result := jpkCollection
        else
          Result := jpkObject;
      end;
  else
    Result := jpkOther;
  end;
end;

{ an object property's kind once its value is known: a component a control owns as a part of itself is an object,
  any other component a reference }
function KindOfValue(ADeclared: TJsonPropertyKind; AValue: TObject): TJsonPropertyKind;
begin
  if AValue = nil then
    Result := ADeclared
  else if AValue is TComponent then
    Result := if csSubComponent in TComponent(AValue).ComponentStyle then jpkObject else jpkComponent
  else if AValue is TStrings then
    Result := jpkStrings
  else if AValue is TCollection then
    Result := jpkCollection
  else
    Result := jpkObject;
end;

{ the component an object belongs to: itself, or what owns it (a collection's item, a nested object) }
function ComponentOf(AObject: TObject): TComponent;
begin
  var Current := AObject;
  for var I := 0 to ObjectJsonMaxDepth do
  begin
    if Current is TComponent then
      Exit(TComponent(Current));
    if not (Current is TPersistent) then
      Break;
    Current := TPersistentAccess(Current).GetOwner;
  end;
  Result := nil;
end;

{ where a component's references are looked for: its owner, and what it owns itself (a form's own controls) }
function ReferenceRoot(AScope: TComponent): TComponent;
begin
  Result := AScope;
  while Assigned(Result) and (csSubComponent in Result.ComponentStyle) and Assigned(Result.Owner) do
    Result := Result.Owner;
end;

function FindReference(AScope: TComponent; const AComponentName: string): TComponent;
begin
  Result := nil;
  var Root := ReferenceRoot(AScope);
  if Root = nil then
    Exit;
  if Assigned(Root.Owner) then
  begin
    if SameText(Root.Owner.Name, AComponentName) then
      Exit(Root.Owner);
    Result := Root.Owner.FindComponent(AComponentName);
  end;
  if Result = nil then
    Result := Root.FindComponent(AComponentName);
end;

{ a reference can be written when Apply would find it again }
function ReferenceName(AScope, ATarget: TComponent): string;
begin
  Result := '';
  if (ATarget = nil) or (ATarget.Name = '') then
    Exit;
  if FindReference(AScope, ATarget.Name) = ATarget then
    Result := ATarget.Name;
end;

function EditDistance(const AFirst, ASecond: string): Integer;
var
  Previous, Current: TArray<Integer>;
begin
  SetLength(Previous, Length(ASecond) + 1);
  SetLength(Current, Length(ASecond) + 1);
  for var J := 0 to Length(ASecond) do
    Previous[J] := J;
  for var I := 1 to Length(AFirst) do
  begin
    Current[0] := I;
    for var J := 1 to Length(ASecond) do
    begin
      var Cost := if AFirst[I] = ASecond[J] then 0 else 1;
      Current[J] := Min(Min(Previous[J] + 1, Current[J - 1] + 1), Previous[J - 1] + Cost);
    end;
    var Swap := Previous;
    Previous := Current;
    Current := Swap;
  end;
  Result := Previous[Length(ASecond)];
end;

{ ---- the cache ---- }

destructor TClassMeta.Destroy;
begin
  Keys.Free;
  inherited Destroy;
end;

function TClassMeta.Meta: TClassMeta;
begin
  Result := Self;
end;

function TClassMeta.Find(const AKey: string): Integer;
begin
  if not Keys.TryGetValue(LowerCase(AKey), Result) then
    Result := -1;
end;

function TClassMeta.PositionOf(AProp: PPropInfo): Integer;
begin
  for var I := 0 to High(Props) do
    if Props[I].Info = AProp then
      Exit(I);
  { the same property through another class's table }
  for var I := 0 to High(Props) do
    if SameText(Props[I].PropName, string(AProp^.Name)) then
      Exit(I);
  Result := -1;
end;

{ under the state's lock }
function BuildMeta(AState: TObjectJsonState; AClass: TClass): TClassMeta;
var
  PropList: PPropList;
begin
  Result := TClassMeta.Create;
  Result.ClassRef := AClass;
  Result.Keys := TDictionary<string, Integer>.Create;
  Result.HasExtras := AClass.GetInterfaceEntry(IJsonExtras) <> nil;
  var PropCount := 0;
  PropList := nil;
  if AClass.ClassInfo <> nil then
    PropCount := GetPropList(AClass, PropList);
  try
    SetLength(Result.Props, PropCount);
    SetLength(Result.Converters, PropCount);
    SetLength(Result.Aliases, PropCount);
    for var I := 0 to PropCount - 1 do
    begin
      var Info := PropList^[I];
      var Entry := Default(TJsonPropertyInfo);
      Entry.Info := Info;
      Entry.PropName := string(Info^.Name);
      Entry.Key := Entry.PropName;
      var KeyAttribute := FindAttribute(Info^.AttributeTable, PersistentAttribute);
      if Assigned(KeyAttribute) then
      begin
        if PersistentAttribute(KeyAttribute).Name <> '' then
          Entry.Key := PersistentAttribute(KeyAttribute).Name;
        KeyAttribute.Free;
      end;
      { the strings are this unit's own: the class's package may be unloaded while the entry is still held }
      UniqueString(Entry.PropName);
      UniqueString(Entry.Key);
      Entry.Kind := KindOfType(Info^.PropType, Entry.PropClass);
      var Converter: TJsonTypeConverter;
      if AState.Converters.TryGetValue(Info^.PropType, Converter) then
      begin
        Result.Converters[I] := Converter;
        Entry.Kind := jpkCustom;
      end;
      Entry.ReadOnly := Info^.SetProc = nil;
      Entry.Transient := HasAttribute(Info^.AttributeTable, TransientAttribute);
      Entry.Secret := HasAttribute(Info^.AttributeTable, SecretAttribute);
      Entry.Layout := AState.Layout.IndexOf(Entry.PropName) >= 0;
      Result.Props[I] := Entry;
      if not Entry.Transient then
      begin
        var LowerKey := LowerCase(Entry.Key);
        if not Result.Keys.ContainsKey(LowerKey) then
          Result.Keys.Add(LowerKey, I);
      end;
    end;
  finally
    if PropList <> nil then
      FreeMem(PropList);
  end;
  { old keys: never in the way of a real one }
  for var I := 0 to High(AState.Aliases) do
  begin
    var Alias := AState.Aliases[I];
    if not AClass.InheritsFrom(Alias.ClassRef) then
      Continue;
    var LowerKey := LowerCase(Alias.OldKey);
    if Result.Keys.ContainsKey(LowerKey) then
      Continue;
    for var J := 0 to High(Result.Props) do
      if SameText(Result.Props[J].PropName, Alias.PropName) and not Result.Props[J].Transient then
      begin
        Result.Keys.Add(LowerKey, J);
        Result.Aliases[J] := Result.Aliases[J] + [Alias.OldKey];
        Break;
      end;
  end;
  { the nearest registered ancestor's update scope }
  var Nearest: TClass := nil;
  for var I := 0 to High(AState.Scopes) do
  begin
    var Scope := AState.Scopes[I];
    if AClass.InheritsFrom(Scope.ClassRef) and ((Nearest = nil) or Scope.ClassRef.InheritsFrom(Nearest)) then
    begin
      Nearest := Scope.ClassRef;
      Result.ScopeBegin := Scope.BeginProc;
      Result.ScopeEnd := Scope.EndProc;
    end;
  end;
end;

function MetaOf(AClass: TClass): IClassMeta;
begin
  var Current := State;
  Current.Guard.Enter;
  try
    if not Current.Metas.TryGetValue(Pointer(AClass), Result) then
    begin
      Result := BuildMeta(Current, AClass);
      Current.Metas.Add(Pointer(AClass), Result);
    end;
  finally
    Current.Guard.Leave;
  end;
end;

{ ---- a property's value ---- }

function IntegerRange(AType: PTypeInfo; out ALow, AHigh: Int64): Boolean;
begin
  Result := AType^.Kind = tkInteger;
  if not Result then
    Exit;
  var Data := GetTypeData(AType);
  if Data^.OrdType = otULong then
  begin
    ALow := Cardinal(Data^.MinValue);
    AHigh := Cardinal(Data^.MaxValue);
  end
  else
  begin
    ALow := Data^.MinValue;
    AHigh := Data^.MaxValue;
  end;
end;

function IsCurrency(AType: PTypeInfo): Boolean;
begin
  Result := (AType^.Kind = tkFloat) and (GetTypeData(AType)^.FloatType = ftCurr);
end;

function IsSingle(AType: PTypeInfo): Boolean;
begin
  Result := (AType^.Kind = tkFloat) and (GetTypeData(AType)^.FloatType = ftSingle);
end;

{ the names of a set property's members ("fsBold", or a number when the set is not of an enumeration) }
function SetMembers(AObject: TObject; AProp: PPropInfo): TArray<string>;
begin
  Result := nil;
  var Joined := GetSetProp(AObject, AProp, False);
  if Trim(Joined) = '' then
    Exit;
  for var Member in Joined.Split([',']) do
    if Trim(Member) <> '' then
      Result := Result + [Trim(Member)];
end;

function StringsArray(AStrings: TStrings): TJsonArray;
begin
  Result := TJsonArray.Create;
  var Lines: Pointer := nil;
  if AStrings.GetInterfaceWeak(IJsonLines, Lines) and IJsonLines(Lines).SaveJsonLines(Result) then
    Exit;
  for var I := 0 to AStrings.Count - 1 do
    Result.Add(AStrings[I]);
end;

{ the same lines, and nothing beside their text in either }
function SameLines(ALeft, ARight: TStrings): Boolean;
begin
  if ALeft.Text <> ARight.Text then
    Exit(False);
  var Lines: Pointer := nil;
  if not ALeft.GetInterfaceWeak(IJsonLines, Lines) and not ARight.GetInterfaceWeak(IJsonLines, Lines) then
    Exit(True);
  var LeftJson := autofree StringsArray(ALeft);
  var RightJson := autofree StringsArray(ARight);
  Result := LeftJson.ToJSON(True) = RightJson.ToJSON(True);
end;

type
  { one Save }
  TSaveRun = class
  public
    Options: TObjectJsonOptions;
    function SkipDefaults: Boolean;
    { a scalar property's value into AJson; False for a kind that is not a value }
    function WriteValue(AObject: TObject; const AEntry: TJsonPropertyInfo; AConverter: TJsonTypeConverter;
      AJson: TJsonObject; const AKey: string): Boolean;
    function SameValue(AObject, APrototype: TObject; const AEntry: TJsonPropertyInfo; AConverter: TJsonTypeConverter): Boolean;
    function HasDeclaredDefault(AObject: TObject; const AEntry: TJsonPropertyInfo): Boolean;
    function CollectionArray(ACollection: TCollection; ADepth: Integer; AScope: TComponent): TJsonArray;
    procedure SaveObject(AObject, APrototype: TObject; AJson: TJsonObject; ADepth: Integer; AScope: TComponent);
  end;

  { arRetry: the setter raised; arVerify: set, to be looked at again when the other keys are in }
  TApplyResult = (arDone, arRetry, arVerify);
  { asFirst: in the keys' order; asVerify: after the others, set again if the value did not stay; asFinal: the
    last try, a setter's refusal is a problem }
  TApplyStage = (asFirst, asVerify, asFinal);

  { a key Apply comes back to after the others }
  TPendingKey = record
    JsonIndex, Position: Integer;
    Failed: Boolean;
    { a registered type: what it wrote right after it was set }
    Snapshot: string;
  end;

  { one Apply }
  TApplyRun = class
  public
    Options: TObjectJsonOptions;
    Problems: TJsonProblems;
    function CheckOnly: Boolean;
    procedure Add(const APath, ACode, AText, AExpected: string);
    procedure BadValue(const APath, AExpected: string; AValue: PJsonDataValue);
    function ApplyValue(AObject: TObject; const AEntry: TJsonPropertyInfo; AConverter: TJsonTypeConverter;
      AValue: PJsonDataValue; const APath: string; AStage: TApplyStage): TApplyResult;
    function CustomText(AObject: TObject; const AEntry: TJsonPropertyInfo; AConverter: TJsonTypeConverter): string;
    procedure ApplyStrings(AStrings: TStrings; AValue: PJsonDataValue; const APath: string; ADepth: Integer;
      AScope: TComponent);
    procedure ApplyCollection(ACollection: TCollection; AValue: PJsonDataValue; const APath: string; ADepth: Integer;
      AScope: TComponent);
    procedure ApplyReference(AObject: TObject; const AEntry: TJsonPropertyInfo; AValue: PJsonDataValue;
      const APath: string; AScope: TComponent);
    function ApplyProp(AObject: TObject; AMeta: TClassMeta; APosition: Integer; AValue: PJsonDataValue;
      const APath: string; ADepth: Integer; AScope: TComponent; AStage: TApplyStage): TApplyResult;
    procedure ApplyObject(AObject: TObject; AClass: TClass; AJson: TJsonObject; const APath: string; ADepth: Integer;
      AScope: TComponent);
  end;

{ a new object of the class to compare with, when one can be made without arguments; nil when not (or when making
  it failed). The caller frees it. }
function MakePrototype(AObject: TObject): TObject;
begin
  Result := nil;
  try
    if AObject is TComponent then
      Result := TComponentClass(AObject.ClassType).Create(nil)
    else if AObject is TCollectionItem then
      Result := TCollectionItemClass(AObject.ClassType).Create(nil);
  except
    Result := nil;
  end;
end;

procedure FreePrototype(var APrototype: TObject);
begin
  try
    FreeAndNil(APrototype);
  except
    APrototype := nil;
  end;
end;

{ ---- TSaveRun ---- }

function TSaveRun.SkipDefaults: Boolean;
begin
  Result := ojSkipDefaults in Options;
end;

function TSaveRun.WriteValue(AObject: TObject; const AEntry: TJsonPropertyInfo; AConverter: TJsonTypeConverter;
  AJson: TJsonObject; const AKey: string): Boolean;
begin
  Result := True;
  var Info := AEntry.Info;
  var PropType := Info^.PropType;
  case AEntry.Kind of
    jpkCustom:
      AConverter.Save(AObject, Info, AJson, AKey);
    jpkInteger:
      if PropType^.Kind = tkQWord then
        AJson.U[AKey] := UInt64(GetInt64Prop(AObject, Info))
      else if PropType^.Kind = tkInt64 then
        AJson.L[AKey] := GetInt64Prop(AObject, Info)
      else
        AJson.L[AKey] := GetOrdProp(AObject, Info);
    jpkBoolean:
      AJson.B[AKey] := GetOrdProp(AObject, Info) <> 0;
    jpkChar:
      begin
        var Code := GetOrdProp(AObject, Info);
        AJson.S[AKey] := if Code = 0 then '' else string(WideChar(Word(Code)));
      end;
    jpkEnum:
      AJson.S[AKey] := GetEnumName(PropType, Integer(GetOrdProp(AObject, Info)));
    jpkSet:
      begin
        var Members := AJson.A[AKey];
        Members.Clear;
        for var Member in SetMembers(AObject, Info) do
          Members.Add(Member);
      end;
    jpkFloat:
      if IsCurrency(PropType) then
      begin
        var Money := GetCurrencyProp(AObject, Info);
        var Float := CurrToFloat(Money);
        var Back: Currency;
        { a number while a Double holds every digit of it, else its text }
        if TryFloatToCurr(Float, Back) and (Back = Money) then
          AJson.F[AKey] := Float
        else
          AJson.S[AKey] := CurrToStr(Money, State.Invariant);
      end
      else
      begin
        var Float: Double := GetFloatProp(AObject, Info);
        if IsNan(Float) then
          AJson.S[AKey] := 'NaN'
        else if IsInfinite(Float) then
          AJson.S[AKey] := if Float > 0 then 'Infinity' else '-Infinity'
        else if IsSingle(PropType) then
          AJson.F[AKey] := SingleAsDouble(Float)
        else
          AJson.F[AKey] := Float;
      end;
    jpkDateTime: AJson.S[AKey] := DateText(GetFloatProp(AObject, Info), dkDateTime);
    jpkDate: AJson.S[AKey] := DateText(GetFloatProp(AObject, Info), dkDate);
    jpkTime: AJson.S[AKey] := DateText(GetFloatProp(AObject, Info), dkTime);
    jpkString:
      AJson.S[AKey] := GetTextProp(AObject, Info);
  else
    Result := False;
  end;
end;

function TSaveRun.SameValue(AObject, APrototype: TObject; const AEntry: TJsonPropertyInfo;
  AConverter: TJsonTypeConverter): Boolean;
begin
  var Info := AEntry.Info;
  case AEntry.Kind of
    jpkInteger, jpkBoolean, jpkChar, jpkEnum:
      if Info^.PropType^.Kind in [tkInt64, tkQWord] then
        Result := GetInt64Prop(AObject, Info) = GetInt64Prop(APrototype, Info)
      else
        Result := GetOrdProp(AObject, Info) = GetOrdProp(APrototype, Info);
    jpkSet:
      Result := GetSetProp(AObject, Info, False) = GetSetProp(APrototype, Info, False);
    jpkFloat, jpkDateTime, jpkDate, jpkTime:
      if IsCurrency(Info^.PropType) then
        Result := GetCurrencyProp(AObject, Info) = GetCurrencyProp(APrototype, Info)
      else
      begin
        var Mine: Double := GetFloatProp(AObject, Info);
        var Theirs: Double := GetFloatProp(APrototype, Info);
        Result := (Mine = Theirs) or (IsNan(Mine) and IsNan(Theirs));
      end;
    jpkString:
      Result := GetTextProp(AObject, Info) = GetTextProp(APrototype, Info);
  else
    begin
      { what it writes is what it is }
      var Mine := autofree TJsonObject.Create;
      var Theirs := autofree TJsonObject.Create;
      Result := WriteValue(AObject, AEntry, AConverter, Mine, 'v') and
        WriteValue(APrototype, AEntry, AConverter, Theirs, 'v') and (Mine.ToJSON(True) = Theirs.ToJSON(True));
    end;
  end;
end;

{ without an object to compare with: the property's "default" }
function TSaveRun.HasDeclaredDefault(AObject: TObject; const AEntry: TJsonPropertyInfo): Boolean;
begin
  var Info := AEntry.Info;
  Result := (AEntry.Kind in [jpkInteger, jpkBoolean, jpkChar, jpkEnum, jpkSet, jpkCustom]) and
    (Info^.PropType^.Kind in [tkInteger, tkChar, tkWChar, tkBool, tkEnumeration, tkSet]) and
    (Info^.Default <> NoDefaultValue);
  if not Result then
    Exit;
  if (Info^.PropType^.Kind = tkSet) and (GetTypeData(Info^.PropType)^.SetSize > SizeOf(Longint)) then
    Exit(False);
  var Value := GetOrdProp(AObject, Info);
  Result := (Value = Info^.Default) or (Value = Cardinal(Info^.Default));
end;

function TSaveRun.CollectionArray(ACollection: TCollection; ADepth: Integer; AScope: TComponent): TJsonArray;
begin
  Result := TJsonArray.Create;
  try
    { one new item to compare every item with }
    var Prototype: TObject := nil;
    if SkipDefaults and (ACollection.Count > 0) then
      Prototype := MakePrototype(ACollection.Items[0]);
    try
      for var I := 0 to ACollection.Count - 1 do
      begin
        var Item := ACollection.Items[I];
        var ItemJson := Result.AddObject;
        if ADepth < ObjectJsonMaxDepth then
          SaveObject(Item, if Assigned(Prototype) and (Prototype.ClassType = Item.ClassType) then Prototype else nil,
            ItemJson, ADepth + 1, AScope);
      end;
    finally
      FreePrototype(Prototype);
    end;
  except
    Result.Free;
    raise;
  end;
end;

procedure TSaveRun.SaveObject(AObject, APrototype: TObject; AJson: TJsonObject; ADepth: Integer; AScope: TComponent);
begin
  var Holder := MetaOf(AObject.ClassType);
  var Meta := Holder.Meta;
  if Assigned(APrototype) and (APrototype.ClassType <> AObject.ClassType) then
    APrototype := nil;
  var IsComponent := AObject is TComponent;
  if IsComponent then
    AScope := TComponent(AObject);
  for var I := 0 to High(Meta.Props) do
  begin
    var Entry := Meta.Props[I];
    var Info := Entry.Info;
    if Entry.Transient or (Entry.Kind in [jpkEvent, jpkOther]) or (Info^.GetProc = nil) then
      Continue;
    if Entry.Secret and not (ojIncludeSecrets in Options) then
      Continue;
    if IsComponent then
    begin
      { a component's name is its place among the others, not a value of it }
      if SameText(Entry.PropName, 'Name') then
        Continue;
      if (ojSkipLayout in Options) and Entry.Layout then
        Continue;
    end;
    if SkipDefaults and not IsStoredProp(AObject, Info) then
      Continue;
    if not (Entry.Kind in [jpkObject, jpkStrings, jpkCollection, jpkComponent]) then
    begin
      { a value }
      if Entry.ReadOnly then
        Continue;
      if SkipDefaults then
        if Assigned(APrototype) then
        begin
          if SameValue(AObject, APrototype, Entry, Meta.Converters[I]) then
            Continue;
        end
        else if HasDeclaredDefault(AObject, Entry) then
          Continue;
      WriteValue(AObject, Entry, Meta.Converters[I], AJson, Entry.Key);
      Continue;
    end;
    var Value := GetObjectProp(AObject, Info);
    var Theirs: TObject := nil;
    if Assigned(APrototype) then
      Theirs := GetObjectProp(APrototype, Info);
    case KindOfValue(Entry.Kind, Value) of
      jpkComponent:
        begin
          if Entry.ReadOnly then
            Continue;
          var Target := ReferenceName(AScope, TComponent(Value));
          if Assigned(Value) and (Target = '') then
            Continue;  { nothing Apply could find again }
          if SkipDefaults then
            if Assigned(APrototype) then
            begin
              var TheirName := if Theirs is TComponent then TComponent(Theirs).Name else '';
              if ((Value = nil) and (Theirs = nil)) or (Assigned(Value) and SameText(Target, TheirName)) then
                Continue;
            end
            else if Value = nil then
              Continue;
          if Value = nil then
            AJson.O[Entry.Key] := nil
          else
            AJson.S[Entry.Key] := Target;
        end;
      jpkStrings:
        begin
          if SkipDefaults then
            if Theirs is TStrings then
            begin
              if SameLines(TStrings(Theirs), TStrings(Value)) then
                Continue;
            end
            else if TStrings(Value).Count = 0 then
              Continue;
          AJson.A[Entry.Key] := StringsArray(TStrings(Value));
        end;
      jpkCollection:
        begin
          var Items := CollectionArray(TCollection(Value), ADepth, AScope);
          if SkipDefaults then
          begin
            var Same := False;
            if Theirs is TCollection then
            begin
              var TheirItems := autofree CollectionArray(TCollection(Theirs), ADepth, AScope);
              Same := TheirItems.ToJSON(True) = Items.ToJSON(True);
            end
            else
              Same := Items.Count = 0;
            if Same then
            begin
              Items.Free;
              Continue;
            end;
          end;
          AJson.A[Entry.Key] := Items;
        end;
      jpkObject:
        begin
          if (Value = nil) or (ADepth >= ObjectJsonMaxDepth) then
            Continue;
          var Child := TJsonObject.Create;
          try
            SaveObject(Value, if KindOfValue(Entry.Kind, Theirs) = jpkObject then Theirs else nil, Child, ADepth + 1,
              AScope);
          except
            Child.Free;
            raise;
          end;
          { an object with nothing to say is not written }
          if SkipDefaults and (Child.Count = 0) then
            Child.Free
          else
            AJson.O[Entry.Key] := Child;
        end;
    end;
  end;
  var Extras: Pointer := nil;
  if AObject.GetInterfaceWeak(IJsonExtras, Extras) then
    IJsonExtras(Extras).SaveJsonExtras(AJson, Options);
end;

{ ---- TApplyRun ---- }

function TApplyRun.CheckOnly: Boolean;
begin
  Result := ojCheckOnly in Options;
end;

procedure TApplyRun.Add(const APath, ACode, AText, AExpected: string);
begin
  Problems := Problems + [MakeProblem(APath, ACode, AText, AExpected)];
end;

procedure TApplyRun.BadValue(const APath, AExpected: string; AValue: PJsonDataValue);
begin
  Add(APath, jpBadValue, AExpected + ' was expected, not ' + JsonValueSummary(AValue), AExpected);
end;

{ a registered type's value as its converter writes it ('' when it cannot be read) }
function TApplyRun.CustomText(AObject: TObject; const AEntry: TJsonPropertyInfo; AConverter: TJsonTypeConverter): string;
begin
  Result := '';
  if AEntry.Info^.GetProc = nil then
    Exit;
  try
    var Holder := autofree TJsonObject.Create;
    AConverter.Save(AObject, AEntry.Info, Holder, 'v');
    Result := Holder.ToJSON(True);
  except
    Result := '';
  end;
end;

function TApplyRun.ApplyValue(AObject: TObject; const AEntry: TJsonPropertyInfo; AConverter: TJsonTypeConverter;
  AValue: PJsonDataValue; const APath: string; AStage: TApplyStage): TApplyResult;
var
  Info: PPropInfo;
  PropType: PTypeInfo;
  Whole: Int64;
  Float: Double;
  Money: Currency;
  Text: string;
  UseMoney: Boolean;

  { the value as the property takes it; False when the JSON value is of another kind (the problem is added) }
  function Convert: Boolean;
  begin
    Result := False;
    var IsNull := AValue^.IsNull;
    var IsText := not IsNull and (AValue^.Typ = jdtString);
    case AEntry.Kind of
      jpkInteger:
        begin
          var LowBound, HighBound: Int64;
          if PropType^.Kind = tkQWord then
          begin
            { above Int64 only as an unsigned number }
            if not IsNull and (AValue^.Typ = jdtULong) then
            begin
              Whole := Int64(AValue^.ULongValue);
              Exit(True);
            end;
            if IsNull or not TryInteger(AValue, Whole) or (Whole < 0) then
            begin
              BadValue(APath, 'an integer from 0', AValue);
              Exit;
            end;
          end
          else if IsNull or not TryInteger(AValue, Whole) then
          begin
            BadValue(APath, 'an integer', AValue);
            Exit;
          end
          else if IntegerRange(PropType, LowBound, HighBound) and ((Whole < LowBound) or (Whole > HighBound)) then
          begin
            BadValue(APath, Format('an integer from %d to %d', [LowBound, HighBound]), AValue);
            Exit;
          end;
        end;
      jpkBoolean:
        begin
          if IsNull or (AValue^.Typ <> jdtBool) then
          begin
            BadValue(APath, 'true or false', AValue);
            Exit;
          end;
          Whole := Ord(AValue^.BoolValue);
        end;
      jpkChar:
        begin
          var Limit: Int64 := if PropType^.Kind = tkChar then 255 else 65535;
          if IsText and (Length(AValue^.Value) <= 1) then
          begin
            Text := AValue^.Value;
            Whole := if Text = '' then 0 else Ord(Text[1]);
          end
          else if IsNull or not TryInteger(AValue, Whole) then
            Whole := -1;
          if (Whole < 0) or (Whole > Limit) then
          begin
            BadValue(APath, 'one character', AValue);
            Exit;
          end;
        end;
      jpkEnum:
        begin
          var Ordinal := -1;
          if not IsText or not TryEnumOrdinal(PropType, AValue^.Value, Ordinal) then
          begin
            BadValue(APath, 'one of ' + EnumList(PropType), AValue);
            Exit;
          end;
          Whole := Ordinal;
        end;
      jpkSet:
        begin
          var Wanted: TArray<string> := nil;
          var Valid := True;
          if IsText then
          begin
            { the older form: "[a,b]" }
            var Inner := Trim(AValue^.Value);
            if (Inner <> '') and (Inner[1] = '[') then
              Inner := Copy(Inner, 2, MaxInt);
            if (Inner <> '') and (Inner[Length(Inner)] = ']') then
              Inner := Copy(Inner, 1, Length(Inner) - 1);
            for var Member in Inner.Split([',']) do
              if Trim(Member) <> '' then
                Wanted := Wanted + [Trim(Member)];
          end
          else if not IsNull and (AValue^.Typ = jdtArray) then
          begin
            var Members := AValue^.ArrayValue;
            for var I := 0 to Members.Count - 1 do
              if Members.Types[I] in [jdtString, jdtInt, jdtLong] then
                Wanted := Wanted + [Members.S[I]]
              else
                Valid := False;
          end
          else
            Valid := False;
          var ElementType := GetTypeData(PropType)^.CompType;
          var IsEnumSet := Assigned(ElementType) and (ElementType^.Kind = tkEnumeration);
          var Chosen: set of Byte := [];
          if Valid then
            for var I := 0 to High(Wanted) do
            begin
              var Ordinal := -1;
              if IsEnumSet then
                Valid := TryEnumOrdinal(ElementType, Wanted[I], Ordinal)
              else
                Valid := TryStrToInt(Wanted[I], Ordinal);
              Valid := Valid and (Ordinal >= 0) and (Ordinal <= 255);
              if not Valid then
                Break;
              Include(Chosen, Byte(Ordinal));
            end;
          { in the members' own order, as the property gives them back }
          Text := '';
          if Valid then
            for var I := 0 to 255 do
              if Byte(I) in Chosen then
              begin
                var Member := if IsEnumSet then GetEnumName(ElementType, I) else IntToStr(I);
                Text := if Text = '' then Member else Text + ',' + Member;
              end;
          if not Valid then
          begin
            BadValue(APath, if IsEnumSet then 'an array of ' + EnumList(ElementType) else 'an array of numbers', AValue);
            Exit;
          end;
        end;
      jpkFloat:
        begin
          var Known := not IsNull and IsNumber(AValue);
          if Known and UseMoney then
          begin
            { the digits of the text, not of a Double }
            try
              Money := AValue^.CurrencyValue;
            except
              on EConvertError do
              begin
                BadValue(APath, 'a number a Currency holds', AValue);
                Exit;
              end;
            end;
            Exit(True);
          end
          else if Known then
            Float := NumberOf(AValue)
          else if IsText then
          begin
            { what Save writes for a value JSON has no number for }
            Text := AValue^.Value;
            Known := True;
            if SameText(Text, 'NaN') and not UseMoney then
              Float := NaN
            else if SameText(Text, 'Infinity') and not UseMoney then
              Float := Infinity
            else if SameText(Text, '-Infinity') and not UseMoney then
              Float := NegInfinity
            else if UseMoney and TryStrToCurr(Text, Money, State.Invariant) then
              Exit(True)
            else
              Known := False;
          end;
          if not Known then
          begin
            BadValue(APath, 'a number', AValue);
            Exit;
          end;
          if IsSingle(PropType) and not IsNan(Float) and not IsInfinite(Float) and (Abs(Float) >= SingleLimit) then
          begin
            BadValue(APath, 'a number a Single holds', AValue);
            Exit;
          end;
        end;
      jpkDateTime, jpkDate, jpkTime:
        begin
          var DateKind := dkDateTime;
          var Wanted := 'a date and time "2026-12-25T09:30:00"';
          if AEntry.Kind = jpkDate then
          begin
            DateKind := dkDate;
            Wanted := 'a date "2026-12-25"';
          end
          else if AEntry.Kind = jpkTime then
          begin
            DateKind := dkTime;
            Wanted := 'a time "09:30:00"';
          end;
          var Moment: TDateTime := 0;
          var Known := False;
          if IsText then
            Known := TryDateText(AValue^.Value, DateKind, Moment)
          else if not IsNull and IsNumber(AValue) then
          begin
            Moment := NumberOf(AValue);
            Known := True;
          end
          else if not IsNull and (AValue^.Typ in [jdtDateTime, jdtUtcDateTime]) then
          begin
            Moment := AValue^.DateTimeValue;
            Known := True;
          end;
          if not Known then
          begin
            BadValue(APath, Wanted, AValue);
            Exit;
          end;
          Float := Moment;
        end;
      jpkString:
        begin
          if not IsText then
          begin
            BadValue(APath, 'a string', AValue);
            Exit;
          end;
          Text := AValue^.Value;
        end;
    else
      begin
        Add(APath, jpBadValue, 'this kind of property cannot be set from JSON', '');
        Exit;
      end;
    end;
    Result := True;
  end;

  procedure Assign;
  begin
    case AEntry.Kind of
      jpkInteger:
        if PropType^.Kind in [tkInt64, tkQWord] then
          SetInt64Prop(AObject, Info, Whole)
        else
          SetOrdProp(AObject, Info, Whole);
      jpkBoolean, jpkChar, jpkEnum:
        SetOrdProp(AObject, Info, Whole);
      jpkSet:
        SetSetProp(AObject, Info, Text);
      jpkFloat, jpkDateTime, jpkDate, jpkTime:
        if UseMoney then
          SetCurrencyProp(AObject, Info, Money)
        else
          SetFloatProp(AObject, Info, Float);
      jpkString:
        SetTextProp(AObject, Info, Text);
    end;
  end;

  { the property has the value: not when its setter cut it to fit (a position above a Max that came later), nor
    when a later key's setter changed it (a width before the caption that sizes the button) }
  function Kept: Boolean;
  begin
    Result := True;
    if Info^.GetProc = nil then
      Exit;
    case AEntry.Kind of
      jpkInteger:
        if PropType^.Kind in [tkInt64, tkQWord] then
          Result := GetInt64Prop(AObject, Info) = Whole
        else
          Result := GetOrdProp(AObject, Info) = Whole;
      jpkBoolean, jpkEnum, jpkChar:
        Result := GetOrdProp(AObject, Info) = Whole;
      jpkSet:
        Result := StringReplace(GetSetProp(AObject, Info, False), ' ', '', [rfReplaceAll]) = Text;
      jpkString:
        Result := GetTextProp(AObject, Info) = Text;
      jpkFloat, jpkDateTime, jpkDate, jpkTime:
        if UseMoney then
          Result := GetCurrencyProp(AObject, Info) = Money
        else if IsNan(Float) then
          Result := True
        else if IsSingle(PropType) then
          Result := Single(GetFloatProp(AObject, Info)) = Single(Float)
        else
          Result := Double(GetFloatProp(AObject, Info)) = Float;
    end;
  end;

begin
  Result := arDone;
  Info := AEntry.Info;
  PropType := Info^.PropType;
  if AEntry.ReadOnly then
  begin
    Add(APath, jpReadOnly, 'the property is read-only', '');
    Exit;
  end;
  if AEntry.Kind = jpkCustom then
  begin
    try
      if not AConverter.Apply(AObject, Info, AValue, CheckOnly or (AObject = nil)) then
        BadValue(APath, AConverter.Expected, AValue)
      else if (AStage = asFirst) and not CheckOnly and Assigned(AObject) then
        Result := arVerify;
    except
      on E: Exception do
        if AStage = asFirst then
          Result := arRetry
        else
          Add(APath, jpSetterError, E.Message + ', not ' + JsonValueSummary(AValue), '');
    end;
    Exit;
  end;
  Whole := 0;
  Float := 0;
  Money := 0;
  Text := '';
  UseMoney := IsCurrency(PropType);
  if not Convert then
    Exit;
  if CheckOnly or (AObject = nil) then
    Exit;
  if AStage = asVerify then
  begin
    var Same := True;
    try
      Same := Kept;
    except
      { a getter that raises says nothing about the setter }
      Same := True;
    end;
    if Same then
      Exit;
  end;
  try
    Assign;
  except
    on E: Exception do
    begin
      if AStage = asFirst then
        Result := arRetry
      else
        Add(APath, jpSetterError, E.Message + ', not ' + JsonValueSummary(AValue), '');
      Exit;
    end;
  end;
  if AStage = asFirst then
    Result := arVerify;
end;

procedure TApplyRun.ApplyStrings(AStrings: TStrings; AValue: PJsonDataValue; const APath: string; ADepth: Integer;
  AScope: TComponent);
begin
  if not AValue^.IsNull and (AValue^.Typ = jdtString) then
  begin
    if Assigned(AStrings) and not CheckOnly then
      AStrings.Text := AValue^.Value;
    Exit;
  end;
  if AValue^.IsNull or (AValue^.Typ <> jdtArray) then
  begin
    BadValue(APath, 'an array of strings', AValue);
    Exit;
  end;
  var Lines := AValue^.ArrayValue;
  var Detailed: Pointer := nil;
  if (Lines.Count > 0) and not Lines.IsNull(0) and (Lines.Types[0] = jdtObject) and Assigned(AStrings) and
    AStrings.GetInterfaceWeak(IJsonLines, Detailed) then
  begin
    var Collected := autofree IJsonLines(Detailed).CreateJsonLines;
    ApplyCollection(Collected, AValue, APath, ADepth, AScope);
    if not CheckOnly then
      IJsonLines(Detailed).AssignJsonLines(Collected);
    Exit;
  end;
  for var I := 0 to Lines.Count - 1 do
    if Lines.Types[I] <> jdtString then
    begin
      BadValue(Format('%s[%d]', [APath, I]), 'a string', Lines.Items[I]);
      Exit;
    end;
  if (AStrings = nil) or CheckOnly then
    Exit;
  AStrings.BeginUpdate;
  try
    AStrings.Clear;
    for var I := 0 to Lines.Count - 1 do
      AStrings.Add(Lines.S[I]);
  finally
    AStrings.EndUpdate;
  end;
end;

procedure TApplyRun.ApplyCollection(ACollection: TCollection; AValue: PJsonDataValue; const APath: string;
  ADepth: Integer; AScope: TComponent);
begin
  if AValue^.IsNull or (AValue^.Typ <> jdtArray) then
  begin
    BadValue(APath, 'an array of objects', AValue);
    Exit;
  end;
  var Elements := AValue^.ArrayValue;
  var Changing := Assigned(ACollection) and not CheckOnly;
  if Changing then
  begin
    ACollection.BeginUpdate;
    ACollection.Clear;
  end;
  try
    for var I := 0 to Elements.Count - 1 do
    begin
      var ItemPath := Format('%s[%d]', [APath, I]);
      if Elements.IsNull(I) or (Elements.Types[I] <> jdtObject) then
      begin
        BadValue(ItemPath, 'an object', Elements.Items[I]);
        Continue;
      end;
      if ADepth >= ObjectJsonMaxDepth then
      begin
        Add(ItemPath, jpTooDeep, Format('objects are nested deeper than %d', [ObjectJsonMaxDepth]), '');
        Continue;
      end;
      if Changing then
      begin
        var Item := ACollection.Add;
        ApplyObject(Item, Item.ClassType, Elements.O[I], ItemPath, ADepth + 1, AScope);
      end
      else if Assigned(ACollection) then
        ApplyObject(nil, ACollection.ItemClass, Elements.O[I], ItemPath, ADepth + 1, AScope);
    end;
  finally
    if Changing then
      ACollection.EndUpdate;
  end;
end;

procedure TApplyRun.ApplyReference(AObject: TObject; const AEntry: TJsonPropertyInfo; AValue: PJsonDataValue;
  const APath: string; AScope: TComponent);
begin
  if AEntry.ReadOnly then
  begin
    Add(APath, jpReadOnly, 'the property is read-only', '');
    Exit;
  end;
  var Target: TComponent := nil;
  if not AValue^.IsNull then
  begin
    if AValue^.Typ <> jdtString then
    begin
      BadValue(APath, 'a component''s name or null', AValue);
      Exit;
    end;
    var Wanted := AValue^.Value;
    if Wanted <> '' then
    begin
      { without an object there is nowhere to look: the name is taken as it is }
      if AObject = nil then
        Exit;
      Target := FindReference(AScope, Wanted);
      if Target = nil then
      begin
        Add(APath, jpNoComponent, Format('there is no component named %s under the same owner', [Wanted]), '');
        Exit;
      end;
      if Assigned(AEntry.PropClass) and not Target.InheritsFrom(AEntry.PropClass) then
      begin
        BadValue(APath, 'a ' + AEntry.PropClass.ClassName, AValue);
        Exit;
      end;
    end;
  end;
  if CheckOnly or (AObject = nil) then
    Exit;
  try
    SetObjectProp(AObject, AEntry.Info, Target);
  except
    on E: Exception do
      Add(APath, jpSetterError, E.Message + ', not ' + JsonValueSummary(AValue), '');
  end;
end;

function TApplyRun.ApplyProp(AObject: TObject; AMeta: TClassMeta; APosition: Integer; AValue: PJsonDataValue;
  const APath: string; ADepth: Integer; AScope: TComponent; AStage: TApplyStage): TApplyResult;
begin
  Result := arDone;
  var Entry := AMeta.Props[APosition];
  if Entry.Kind in [jpkEvent, jpkOther] then
  begin
    Add(APath, jpBadValue, 'this kind of property cannot be set from JSON', '');
    Exit;
  end;
  if not (Entry.Kind in [jpkObject, jpkStrings, jpkCollection, jpkComponent]) then
    Exit(ApplyValue(AObject, Entry, AMeta.Converters[APosition], AValue, APath, AStage));
  var Current: TObject := nil;
  if Assigned(AObject) and (Entry.Info^.GetProc <> nil) then
    Current := GetObjectProp(AObject, Entry.Info);
  { a component given as an object is one the control holds as a part, though it has none yet }
  var Kind := KindOfValue(Entry.Kind, Current);
  case Kind of
    jpkComponent: ApplyReference(AObject, Entry, AValue, APath, AScope);
    jpkStrings: ApplyStrings(TStrings(Current), AValue, APath, ADepth, AScope);
    jpkCollection: ApplyCollection(TCollection(Current), AValue, APath, ADepth, AScope);
  else
    begin
      if AValue^.IsNull or (AValue^.Typ <> jdtObject) then
      begin
        BadValue(APath, 'an object', AValue);
        Exit;
      end;
      if Assigned(AObject) and (Current = nil) then
      begin
        Add(APath, jpBadValue, 'the property has no object to set', 'an object');
        Exit;
      end;
      if ADepth >= ObjectJsonMaxDepth then
      begin
        Add(APath, jpTooDeep, Format('objects are nested deeper than %d', [ObjectJsonMaxDepth]), '');
        Exit;
      end;
      ApplyObject(Current, if Assigned(Current) then Current.ClassType else Entry.PropClass, AValue^.ObjectValue,
        APath, ADepth + 1, AScope);
    end;
  end;
end;

procedure TApplyRun.ApplyObject(AObject: TObject; AClass: TClass; AJson: TJsonObject; const APath: string;
  ADepth: Integer; AScope: TComponent);
var
  Pending: TArray<TPendingKey>;
  PendingCount: Integer;
  Unknown: TArray<Integer>;
  Handled: TArray<string>;
begin
  var Holder := MetaOf(AClass);
  var Meta := Holder.Meta;
  if AObject is TComponent then
    AScope := TComponent(AObject);
  Pending := nil;
  PendingCount := 0;
  Unknown := nil;
  Handled := nil;
  var Scoped := Assigned(AObject) and not CheckOnly and Assigned(Meta.ScopeBegin);
  if Scoped then
    Meta.ScopeBegin(AObject);
  try
    for var I := 0 to AJson.Count - 1 do
    begin
      var Key := AJson.Names[I];
      { reserved: "$version" }
      if (Key <> '') and (Key[1] = '$') then
        Continue;
      var Position := Meta.Find(Key);
      if (Position >= 0) and Meta.Props[Position].Secret and not (ojIncludeSecrets in Options) then
        Position := -1;
      if Position < 0 then
      begin
        Unknown := Unknown + [I];
        Continue;
      end;
      var Outcome := ApplyProp(AObject, Meta, Position, AJson.Items[I], JoinPath(APath, Meta.Props[Position].Key),
        ADepth, AScope, asFirst);
      if Outcome = arDone then
        Continue;
      if Pending = nil then
        SetLength(Pending, AJson.Count);
      Pending[PendingCount].JsonIndex := I;
      Pending[PendingCount].Position := Position;
      Pending[PendingCount].Failed := Outcome = arRetry;
      if (Outcome = arVerify) and (Meta.Props[Position].Kind = jpkCustom) then
        Pending[PendingCount].Snapshot := CustomText(AObject, Meta.Props[Position], Meta.Converters[Position]);
      PendingCount += 1;
    end;
    { once more, for what depended on another key: a value its setter refused or cut to fit (a position before its
      Max), and a value a later key's setter changed }
    for var I := 0 to PendingCount - 1 do
    begin
      var Position := Pending[I].Position;
      var Stage := asVerify;
      if Pending[I].Failed then
        Stage := asFinal
      else if Meta.Props[Position].Kind = jpkCustom then
      begin
        if CustomText(AObject, Meta.Props[Position], Meta.Converters[Position]) = Pending[I].Snapshot then
          Continue;
        Stage := asFinal;
      end;
      ApplyProp(AObject, Meta, Position, AJson.Items[Pending[I].JsonIndex], JoinPath(APath, Meta.Props[Position].Key),
        ADepth, AScope, Stage);
    end;
    var Extras: Pointer := nil;
    var HasExtras := Assigned(AObject) and AObject.GetInterfaceWeak(IJsonExtras, Extras);
    if HasExtras then
    begin
      var Theirs: TJsonProblems := nil;
      try
        IJsonExtras(Extras).ApplyJsonExtras(AJson, Options, Theirs, Handled);
      except
        on E: Exception do
          Add(APath, jpSetterError, E.Message, '');
      end;
      for var I := 0 to High(Theirs) do
        Add(JoinPath(APath, Theirs[I].Path), Theirs[I].Code, Theirs[I].Text, Theirs[I].Expected);
    end
    else if (AObject = nil) and Meta.HasExtras then
      { its own keys cannot be told from unknown ones without the object }
      Unknown := nil;
    for var I := 0 to High(Unknown) do
    begin
      var Key := AJson.Names[Unknown[I]];
      var Taken := False;
      for var J := 0 to High(Handled) do
        if SameText(Handled[J], Key) then
          Taken := True;
      if Taken then
        Continue;
      { the nearest key, when one is near }
      var Nearest := '';
      var NearestDistance := Max(2, Length(Key) div 3) + 1;
      var LowerKey := LowerCase(Key);
      for var J := 0 to High(Meta.Props) do
      begin
        var Entry := Meta.Props[J];
        if Entry.Transient or (Entry.Kind in [jpkEvent, jpkOther]) or
          (Entry.Secret and not (ojIncludeSecrets in Options)) then
          Continue;
        var Distance := EditDistance(LowerKey, LowerCase(Entry.Key));
        if Distance < NearestDistance then
        begin
          NearestDistance := Distance;
          Nearest := Entry.Key;
        end;
      end;
      Add(JoinPath(APath, Key), jpUnknownKey,
        if Nearest <> '' then Format('unknown key (did you mean %s?)', [Nearest]) else 'unknown key', Nearest);
    end;
  finally
    if Scoped then
      Meta.ScopeEnd(AObject);
  end;
end;

{ ---- TObjectJson ---- }

class function TObjectJson.Save(AObject: TObject; AOptions: TObjectJsonOptions): TJsonObject;
begin
  Result := TJsonObject.Create;
  if AObject = nil then
    Exit;
  try
    var Run := autofree TSaveRun.Create;
    Run.Options := AOptions;
    var Prototype: TObject := nil;
    if ojSkipDefaults in AOptions then
      Prototype := MakePrototype(AObject);
    try
      Run.SaveObject(AObject, Prototype, Result, 0, ComponentOf(AObject));
    finally
      FreePrototype(Prototype);
    end;
  except
    Result.Free;
    raise;
  end;
end;

class function TObjectJson.Apply(AObject: TObject; AJson: TJsonObject; AOptions: TObjectJsonOptions): TJsonProblems;
begin
  Result := nil;
  if (AObject = nil) or (AJson = nil) then
    Exit;
  var Run := autofree TApplyRun.Create;
  Run.Options := AOptions;
  Run.ApplyObject(AObject, AObject.ClassType, AJson, '', 0, ComponentOf(AObject));
  Result := Run.Problems;
end;

const
  KindNames: array[TJsonPropertyKind] of string = ('integer', 'number', 'boolean', 'string', 'char', 'enum', 'set',
    'dateTime', 'date', 'time', 'object', 'strings', 'collection', 'component', 'event', 'custom', 'other');

procedure WriteSchema(AClass: TClass; AObject: TObject; AJson: TJsonObject; ADepth: Integer);
begin
  var Holder := MetaOf(AClass);
  var Meta := Holder.Meta;
  AJson.S['class'] := AClass.ClassName;
  var Keys := AJson.O['properties'];
  for var I := 0 to High(Meta.Props) do
  begin
    var Entry := Meta.Props[I];
    var Info := Entry.Info;
    if Entry.Transient or (Entry.Kind = jpkEvent) then
      Continue;
    var Value: TObject := nil;
    if (Info^.PropType^.Kind = tkClass) and Assigned(AObject) and (Info^.GetProc <> nil) then
      Value := GetObjectProp(AObject, Info);
    var Kind := if Entry.Kind = jpkCustom then jpkCustom else KindOfValue(Entry.Kind, Value);
    var Item := Keys.O[Entry.Key];
    Item.S['kind'] := if Kind = jpkCustom then Meta.Converters[I].SchemaKind else KindNames[Kind];
    if Entry.ReadOnly and not (Kind in [jpkObject, jpkStrings, jpkCollection]) then
      Item.B['readOnly'] := True;
    if Entry.Secret then
      Item.B['secret'] := True;
    if Entry.Layout and AClass.InheritsFrom(TComponent) then
      Item.B['layout'] := True;
    if Length(Meta.Aliases[I]) > 0 then
    begin
      var Aliases := Item.A['aliases'];
      for var J := 0 to High(Meta.Aliases[I]) do
        Aliases.Add(Meta.Aliases[I][J]);
    end;
    var PropType := Info^.PropType;
    var HasDefault := (PropType^.Kind in [tkInteger, tkChar, tkWChar, tkBool, tkEnumeration, tkSet]) and
      (Info^.Default <> NoDefaultValue);
    case Kind of
      jpkEnum:
        begin
          var Values := Item.A['values'];
          for var EnumName in EnumNames(PropType) do
            Values.Add(EnumName);
          if HasDefault then
            Item.S['default'] := GetEnumName(PropType, Info^.Default);
        end;
      jpkSet:
        begin
          var ElementType := GetTypeData(PropType)^.CompType;
          if Assigned(ElementType) and (ElementType^.Kind = tkEnumeration) then
          begin
            var Values := Item.A['values'];
            for var EnumName in EnumNames(ElementType) do
              Values.Add(EnumName);
            if HasDefault and (GetTypeData(PropType)^.SetSize <= SizeOf(Longint)) then
            begin
              var Members := Item.A['default'];
              var ElementData := GetTypeData(ElementType);
              for var J := ElementData^.MinValue to ElementData^.MaxValue do
                if (J < 32) and ((Cardinal(Info^.Default) shr J) and 1 = 1) then
                  Members.Add(GetEnumName(ElementType, J));
            end;
          end;
        end;
      jpkInteger:
        if HasDefault then
          Item.L['default'] := Info^.Default;
      jpkBoolean:
        if HasDefault then
          Item.B['default'] := Info^.Default <> 0;
      jpkObject, jpkCollection, jpkStrings, jpkComponent:
        begin
          var ValueClass := if Assigned(Value) then Value.ClassType else Entry.PropClass;
          if Assigned(ValueClass) then
            Item.S['class'] := ValueClass.ClassName;
          if (Kind = jpkObject) and Assigned(ValueClass) and (ADepth < ObjectJsonMaxDepth) and
            (Assigned(Value) or (ADepth < 4)) then
          begin
            { without an object a class may hold itself: a few levels say enough }
            var Inner := autofree TJsonObject.Create;
            WriteSchema(ValueClass, Value, Inner, ADepth + 1);
            Item.O['properties'] := Inner.ExtractObject('properties');
            if Inner.Contains('extras') then
              Item.B['extras'] := True;
          end
          else if (Kind = jpkCollection) and Assigned(Value) and (ADepth < ObjectJsonMaxDepth) then
          begin
            var ItemClass := TCollection(Value).ItemClass;
            Item.S['itemClass'] := ItemClass.ClassName;
            var First: TObject := nil;
            if TCollection(Value).Count > 0 then
              First := TCollection(Value).Items[0];
            WriteSchema(if Assigned(First) then First.ClassType else ItemClass, First, Item.O['item'], ADepth + 1);
          end
          else if (Kind = jpkStrings) and Assigned(Value) then
          begin
            { what an object in place of a string may have }
            var Lines: Pointer := nil;
            if TStrings(Value).GetInterfaceWeak(IJsonLines, Lines) then
            begin
              var LineItems := autofree IJsonLines(Lines).CreateJsonLines;
              Item.S['itemClass'] := LineItems.ItemClass.ClassName;
              WriteSchema(LineItems.ItemClass, nil, Item.O['item'], ADepth + 1);
            end;
          end;
        end;
    end;
  end;
  if Meta.HasExtras then
    AJson.B['extras'] := True;
end;

class function TObjectJson.Schema(AClass: TClass): TJsonObject;
begin
  Result := TJsonObject.Create;
  if AClass = nil then
    Exit;
  try
    WriteSchema(AClass, nil, Result, 0);
  except
    Result.Free;
    raise;
  end;
end;

class function TObjectJson.Schema(AObject: TObject): TJsonObject;
begin
  Result := TJsonObject.Create;
  if AObject = nil then
    Exit;
  try
    WriteSchema(AObject.ClassType, AObject, Result, 0);
  except
    Result.Free;
    raise;
  end;
end;

{ under the lock: what was built with the old registrations is built again }
procedure ForgetMetas(AState: TObjectJsonState);
begin
  AState.Metas.Clear;
end;

class procedure TObjectJson.RegisterType(AType: PTypeInfo; AConverter: TJsonTypeConverter);
begin
  if (AType = nil) or (AConverter = nil) then
    Exit;
  var Current := State;
  Current.Guard.Enter;
  try
    Current.Converters.AddOrSetValue(AType, AConverter);
    ForgetMetas(Current);
  finally
    Current.Guard.Leave;
  end;
end;

class procedure TObjectJson.UnregisterType(AType: PTypeInfo);
begin
  var Current := State;
  Current.Guard.Enter;
  try
    Current.Converters.Remove(AType);
    ForgetMetas(Current);
  finally
    Current.Guard.Leave;
  end;
end;

class procedure TObjectJson.RegisterAlias(AClass: TClass; const AOldKey, AProperty: string);
var
  Entry: TAliasEntry;
begin
  if (AClass = nil) or (AOldKey = '') or (AProperty = '') then
    Exit;
  Entry.ClassRef := AClass;
  Entry.OldKey := AOldKey;
  Entry.PropName := AProperty;
  { the caller's literals live in its package }
  UniqueString(Entry.OldKey);
  UniqueString(Entry.PropName);
  var Current := State;
  Current.Guard.Enter;
  try
    for var I := 0 to High(Current.Aliases) do
      if (Current.Aliases[I].ClassRef = AClass) and SameText(Current.Aliases[I].OldKey, AOldKey) then
      begin
        Current.Aliases[I] := Entry;
        ForgetMetas(Current);
        Exit;
      end;
    Current.Aliases := Current.Aliases + [Entry];
    ForgetMetas(Current);
  finally
    Current.Guard.Leave;
  end;
end;

class procedure TObjectJson.RegisterUpdateScope(AClass: TClass; ABegin, AEnd: TObjectJsonScopeProc);
var
  Entry: TScopeEntry;
begin
  if (AClass = nil) or not Assigned(ABegin) or not Assigned(AEnd) then
    Exit;
  Entry.ClassRef := AClass;
  Entry.BeginProc := ABegin;
  Entry.EndProc := AEnd;
  var Current := State;
  Current.Guard.Enter;
  try
    for var I := 0 to High(Current.Scopes) do
      if Current.Scopes[I].ClassRef = AClass then
      begin
        Current.Scopes[I] := Entry;
        ForgetMetas(Current);
        Exit;
      end;
    Current.Scopes := Current.Scopes + [Entry];
    ForgetMetas(Current);
  finally
    Current.Guard.Leave;
  end;
end;

class procedure TObjectJson.Unregister(AClass: TClass);
begin
  if AClass = nil then
    Exit;
  var Current := State;
  Current.Guard.Enter;
  try
    var KeptAliases: TArray<TAliasEntry> := nil;
    for var I := 0 to High(Current.Aliases) do
      if not Current.Aliases[I].ClassRef.InheritsFrom(AClass) then
        KeptAliases := KeptAliases + [Current.Aliases[I]];
    Current.Aliases := KeptAliases;
    var KeptScopes: TArray<TScopeEntry> := nil;
    for var I := 0 to High(Current.Scopes) do
      if not Current.Scopes[I].ClassRef.InheritsFrom(AClass) then
        KeptScopes := KeptScopes + [Current.Scopes[I]];
    Current.Scopes := KeptScopes;
    { every class: another one may hold a property of this class }
    ForgetMetas(Current);
  finally
    Current.Guard.Leave;
  end;
end;

class procedure TObjectJson.RegisterLayoutProperty(const APropName: string);
begin
  if APropName = '' then
    Exit;
  var Current := State;
  Current.Guard.Enter;
  try
    if Current.Layout.IndexOf(APropName) < 0 then
    begin
      var Copied := APropName;
      UniqueString(Copied);
      Current.Layout.Add(Copied);
      ForgetMetas(Current);
    end;
  finally
    Current.Guard.Leave;
  end;
end;

class procedure TObjectJson.UnregisterLayoutProperty(const APropName: string);
begin
  var Current := State;
  Current.Guard.Enter;
  try
    var Position := Current.Layout.IndexOf(APropName);
    if Position >= 0 then
    begin
      Current.Layout.Delete(Position);
      ForgetMetas(Current);
    end;
  finally
    Current.Guard.Leave;
  end;
end;

class procedure TObjectJson.ClearCache;
begin
  var Current := State;
  Current.Guard.Enter;
  try
    ForgetMetas(Current);
  finally
    Current.Guard.Leave;
  end;
end;

class function TObjectJson.CachedClassCount: Integer;
begin
  var Current := State;
  Current.Guard.Enter;
  try
    Result := Current.Metas.Count;
  finally
    Current.Guard.Leave;
  end;
end;

class function TObjectJson.Properties(AClass: TClass): TArray<TJsonPropertyInfo>;
begin
  Result := nil;
  if AClass = nil then
    Exit;
  var Holder := MetaOf(AClass);
  Result := Holder.Meta.Props;
end;

class function TObjectJson.FindProperty(AClass: TClass; const AKey: string; out AProperty: TJsonPropertyInfo): Boolean;
begin
  AProperty := Default(TJsonPropertyInfo);
  if AClass = nil then
    Exit(False);
  var Holder := MetaOf(AClass);
  var Position := Holder.Meta.Find(AKey);
  Result := Position >= 0;
  if Result then
    AProperty := Holder.Meta.Props[Position];
end;

class function TObjectJson.SaveProperty(AObject: TObject; AProp: PPropInfo; AJson: TJsonObject; const AKey: string;
  AOptions: TObjectJsonOptions): Boolean;
begin
  Result := False;
  if (AObject = nil) or (AProp = nil) or (AProp^.GetProc = nil) then
    Exit;
  var Holder := MetaOf(AObject.ClassType);
  var Meta := Holder.Meta;
  var Position := Meta.PositionOf(AProp);
  if Position < 0 then
    Exit;
  var Entry := Meta.Props[Position];
  var Run := autofree TSaveRun.Create;
  Run.Options := AOptions;
  if not (Entry.Kind in [jpkObject, jpkStrings, jpkCollection, jpkComponent]) then
    Exit(Run.WriteValue(AObject, Entry, Meta.Converters[Position], AJson, AKey));
  var Value := GetObjectProp(AObject, Entry.Info);
  var Scope := ComponentOf(AObject);
  case KindOfValue(Entry.Kind, Value) of
    jpkComponent:
      begin
        var Target := ReferenceName(Scope, TComponent(Value));
        if Value = nil then
          AJson.O[AKey] := nil
        else if Target <> '' then
          AJson.S[AKey] := Target
        else
          Exit;
      end;
    jpkStrings: AJson.A[AKey] := StringsArray(TStrings(Value));
    jpkCollection: AJson.A[AKey] := Run.CollectionArray(TCollection(Value), 0, Scope);
  else
    begin
      if Value = nil then
        Exit;
      var Child := TJsonObject.Create;
      try
        Run.SaveObject(Value, nil, Child, 1, Scope);
      except
        Child.Free;
        raise;
      end;
      AJson.O[AKey] := Child;
    end;
  end;
  Result := True;
end;

class function TObjectJson.ApplyProperty(AObject: TObject; AProp: PPropInfo; AValue: PJsonDataValue;
  out AProblem: TJsonProblem; AOptions: TObjectJsonOptions): Boolean;
begin
  AProblem := Default(TJsonProblem);
  if (AObject = nil) or (AProp = nil) or (AValue = nil) then
    Exit(False);
  var Holder := MetaOf(AObject.ClassType);
  var Meta := Holder.Meta;
  var Position := Meta.PositionOf(AProp);
  if Position < 0 then
  begin
    AProblem := MakeProblem(string(AProp^.Name), jpUnknownKey, 'unknown key', '');
    Exit(False);
  end;
  var Run := autofree TApplyRun.Create;
  Run.Options := AOptions;
  Run.ApplyProp(AObject, Meta, Position, AValue, Meta.Props[Position].Key, 0, ComponentOf(AObject), asFinal);
  Result := Length(Run.Problems) = 0;
  if not Result then
    AProblem := Run.Problems[0];
end;

finalization
  FreeAndNil(GState);

end.
