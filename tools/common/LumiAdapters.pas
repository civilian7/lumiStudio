unit LumiAdapters;

{ lumi migrate, the adapters: classes that stand in for the components of a library that did not come along (no source,
  or a source bound to Delphi's own controls). An adapter has the component's name, comes from the nearest class of the
  platform and has the properties and events the project's forms set, with types read from the values - so the forms
  load and the project builds, and what a component did is filled in where it matters.

  What a value shows is all that is known: an enumeration has the names that were used, an event the parameters of the
  handlers in the forms' units. }

interface

{$REGION 'uses'}
uses
  System.SysUtils, System.Classes, System.Generics.Collections, LumiDfm;
{$ENDREGION}

type
  TShapeKind = (skNumber, skFraction, skText, skBoolean, skColor, skCursor, skName, skSet, skLines, skItems, skPicture,
    skFont, skEvent, skReference, skOpenArray, skFontStyles, skVariant);
  TShapeKinds = set of TShapeKind;

  { what a property's values were like }
  TAdapterShape = class
  public
    Name: string;
    Kinds: TShapeKinds;
    { of an enumeration or a set, in the order they were met }
    Values: TStringList;
    { an event's parameters as its handler declares them; '': no handler seen }
    Parameters: string;
    { the properties of an object, or of a collection's items }
    Members: TObjectList<TAdapterShape>;
    { from the code: no form sets it }
    InCode: Boolean;
    constructor Create(const AName: string);
    destructor Destroy; override;
    { the member of that name, made when it is not there }
    function Member(const AName: string): TAdapterShape;
  end;

  { a method the code calls, or a property with an index }
  TAdapterMethod = class
  public
    Name: string;
    Parameters: TArray<TShapeKind>;
    IsArray: Boolean;
    { it was used for a value }
    Gives: Boolean;
    Kind: TShapeKind;
  end;

  TAdapterClass = class(TAdapterShape)
  public
    Base: string;
    { by name; one name may be there with other counts of parameters }
    Methods: TObjectList<TAdapterMethod>;
    { methods the project's classes on it override: 'procedure Init(A: Integer);' }
    Virtuals: TStringList;
    constructor Create(const AName: string);
    destructor Destroy; override;
    { AIsArray: Cells[A, B]. AGives: it is used for a value, of that kind }
    procedure AddMethod(const AMethod: string; const AParameters: TArray<TShapeKind>; AIsArray, AGives: Boolean; AKind: TShapeKind);
    { AEnum: the name of a value, when AKind is skName }
    procedure AddProperty(const AProperty: string; AKind: TShapeKind; const AEnum: string);
    function Has(const AMember: string): Boolean;
    { one thing for a name: what the forms set, then X[..], then X(..), then X }
    procedure Settle;
  end;

  { the platform's unit that declares a type; '' none }
  TUnitOfType = reference to function(const AType: string): string;

  TAdapters = class
  private
    FClasses: TObjectList<TAdapterClass>;
    { values the platform's own enumerations have }
    FTaken: TStringList;
    procedure Learn(AShape: TAdapterShape; AValue: TDfmValue; AComponents: TStrings; const AUnitText: string);
  public
    { the platform's enumerations: the type, its values in small letters with commas about them }
    PlatformEnums: TStringList;
    { Delphi's types that are not here: the declarations by the type, one in a line; those the units want }
    DelphiTypes: TDictionary<string, string>;
    Wanted: TStringList;
    { ATaken: the names of the platform's enumerations, in small letters, sorted (the caller's) }
    constructor Create(ATaken: TStringList);
    destructor Destroy; override;
    function Find(const AName, ABase: string): TAdapterClass;
    { a property (Frame.Kind) of AClass had this value on a form with these components and this unit }
    procedure Add(AClass: TAdapterClass; const APath: string; AValue: TDfmValue; AComponents: TStrings; const AUnitText: string);
    { the unit; AOpen: the types in it a person has to look up }
    function UnitText(const AUnitName: string; const AUnitOf: TUnitOfType; AOpen: TStrings): string;
    property Classes: TObjectList<TAdapterClass> read FClasses;
  end;

{ an event the platform's class has, but with other parameters than this handler's, as far as its name can tell }
function IsOtherEvent(const AEvent, AHandler, AUnitText: string): Boolean;
{ the parameters of the method AName in a unit's text, without comments and with single blanks; '' none, or no such method }
function ParametersOf(const AUnitText, AName: string; out AFound: Boolean): string;

implementation

const
  Reserved: array of string = ['and', 'array', 'as', 'asm', 'begin', 'case', 'class', 'const', 'constructor', 'destructor',
    'dispinterface', 'div', 'do', 'downto', 'else', 'end', 'except', 'exports', 'file', 'finalization', 'finally', 'for',
    'function', 'goto', 'if', 'implementation', 'in', 'inherited', 'initialization', 'inline', 'interface', 'is', 'label',
    'library', 'mod', 'nil', 'not', 'object', 'of', 'or', 'packed', 'procedure', 'program', 'property', 'raise', 'record',
    'repeat', 'resourcestring', 'set', 'shl', 'shr', 'string', 'then', 'threadvar', 'to', 'try', 'type', 'unit', 'until',
    'uses', 'var', 'while', 'with', 'xor'];
  { the compiler's own }
  BuiltIn: array of string = ['integer', 'cardinal', 'string', 'boolean', 'char', 'byte', 'word', 'smallint', 'shortint',
    'longint', 'longword', 'int64', 'uint64', 'nativeint', 'nativeuint', 'single', 'double', 'extended', 'currency', 'real',
    'variant', 'olevariant', 'pointer', 'pchar', 'ansistring', 'widestring', 'unicodestring', 'ansichar', 'widechar',
    'array', 'const', 'of', 'tobject'];

function Within(const AText: string; const AList: array of string): Boolean;
begin
  for var Item in AList do
    if Item = LowerCase(AText) then
      Exit(True);
  Result := False;
end;

function Safe(const AName: string): string;
begin
  Result := if Within(AName, Reserved) then '&' + AName else AName;
end;

function ParametersOf(const AUnitText, AName: string; out AFound: Boolean): string;
begin
  Result := '';
  AFound := False;
  var Lower := LowerCase(AUnitText);
  var Wanted := LowerCase(AName);
  var At := Pos(Wanted, Lower);
  while At > 0 do
  begin
    var Next := At + Length(Wanted);
    { "procedure Name" in the class, "procedure TForm.Name" further down }
    var Before := At - 1;
    while (Before > 0) and CharInSet(Lower[Before], ['a'..'z', '0'..'9', '_', '.']) do
      Dec(Before);
    var Whole := (Before = At - 1) or (Lower[At - 1] = '.');
    while (Before > 0) and (Lower[Before] <= ' ') do
      Dec(Before);
    while (Next <= Length(Lower)) and (Lower[Next] <= ' ') do
      Inc(Next);
    if Whole and (Before >= 9) and (Copy(Lower, Before - 8, 9) = 'procedure') and (Next <= Length(Lower)) and CharInSet(Lower[Next], ['(', ';']) then
    begin
      AFound := True;
      if Lower[Next] = ';' then
        Exit;
      var Last := Next;
      while (Last <= Length(Lower)) and (Lower[Last] <> ')') do
        Inc(Last);
      var Text := Copy(AUnitText, Next + 1, Last - Next - 1);
      var Blank := True;
      for var Letter in Text do
        if Letter > ' ' then
        begin
          Result := Result + Letter;
          Blank := False;
        end
        else if not Blank then
        begin
          Result := Result + ' ';
          Blank := True;
        end;
      Result := Trim(Result);
      Exit;
    end;
    At := Pos(Wanted, Lower, At + 1);
  end;
end;

function IsOtherEvent(const AEvent, AHandler, AUnitText: string): Boolean;
begin
  var Found: Boolean;
  var Parameters := ParametersOf(AUnitText, AHandler, Found).Replace(' ', '');
  Result := Found and (Parameters <> '') and not SameText(Parameters, 'Sender:TObject') and
    { Delphi's own, the platform has them with the same parameters }
    not Within(AEvent, ['onkeydown', 'onkeyup', 'onkeypress', 'onmousedown', 'onmouseup', 'onmousemove', 'onmousewheel',
      'onmousewheeldown', 'onmousewheelup', 'oncontextpopup', 'ondragdrop', 'ondragover', 'onstartdrag', 'onenddrag',
      'oncanresize', 'onconstrainedresize', 'ondrawitem', 'onmeasureitem', 'ondrawcell', 'onselectcell', 'ondatachange']);
end;

{ ---- what the values show ---- }

constructor TAdapterShape.Create(const AName: string);
begin
  inherited Create;
  Name := AName;
  Values := TStringList.Create;
  Members := TObjectList<TAdapterShape>.Create(True);
end;

destructor TAdapterShape.Destroy;
begin
  Values.Free;
  Members.Free;
  inherited;
end;

function TAdapterShape.Member(const AName: string): TAdapterShape;
begin
  for var Item in Members do
    if SameText(Item.Name, AName) then
      Exit(Item);
  Result := TAdapterShape.Create(AName);
  Members.Add(Result);
end;

constructor TAdapterClass.Create(const AName: string);
begin
  inherited;
  Methods := TObjectList<TAdapterMethod>.Create(True);
  Virtuals := TStringList.Create;
end;

destructor TAdapterClass.Destroy;
begin
  Methods.Free;
  Virtuals.Free;
  inherited;
end;

function TAdapterClass.Has(const AMember: string): Boolean;
begin
  for var Item in Members do
    if SameText(Item.Name, AMember) then
      Exit(True);
  Result := False;
end;

procedure TAdapterClass.Settle;
begin
  for var I := Methods.Count - 1 downto 0 do
  begin
    var Drop := False;
    for var Item in Members do
      Drop := Drop or (not Item.InCode and SameText(Item.Name, Methods[I].Name));
    if not Methods[I].IsArray then
      for var Other in Methods do
        Drop := Drop or (Other.IsArray and SameText(Other.Name, Methods[I].Name));
    if Drop then
      Methods.Delete(I);
  end;
  for var I := Members.Count - 1 downto 0 do
    if Members[I].InCode then
      for var Item in Methods do
        if SameText(Item.Name, Members[I].Name) then
        begin
          { its value was read without brackets }
          if not Item.IsArray then
            Item.Gives := True;
          Members.Delete(I);
          Break;
        end;
end;

{ two uses of one thing: the kind that takes both }
function Joined(ALeft, ARight: TShapeKind): TShapeKind;
begin
  if ALeft = ARight then
    Exit(ALeft);
  if (ALeft in [skNumber, skFraction]) and (ARight in [skNumber, skFraction]) then
    Exit(skFraction);
  { an unknown thing says nothing against an object: a Variant takes none }
  if ([ALeft, ARight] - [skOpenArray, skFontStyles] = []) then
    Exit(skFontStyles);
  if (ALeft = skOpenArray) or (ARight = skOpenArray) then
    Exit(skOpenArray);
  Result := if (ALeft = skReference) or (ARight = skReference) then skReference else skVariant;
end;

procedure TAdapterClass.AddMethod(const AMethod: string; const AParameters: TArray<TShapeKind>; AIsArray, AGives: Boolean; AKind: TShapeKind);
begin
  { a value of an enumeration nobody declares: a Variant would not take it either, but it says so }
  var Kinds: TArray<TShapeKind> := nil;
  for var Kind in AParameters do
    Kinds := Kinds + [if Kind = skName then skVariant else Kind];
  { nothing gives an open array }
  var Kind := if AKind in [skName, skOpenArray] then skVariant else AKind;
  for var Item in Methods do
    if SameText(Item.Name, AMethod) and (Item.IsArray = AIsArray) then
    begin
      { a value is wanted once: every form of it gives one }
      if AGives and Item.Gives and (Item.Kind <> Kind) then
        Kind := if Item.Kind = skVariant then Kind else if Kind = skVariant then Item.Kind else Joined(Item.Kind, Kind);
      if Length(Item.Parameters) = Length(Kinds) then
      begin
        for var I := 0 to High(Kinds) do
          Item.Parameters[I] := Joined(Item.Parameters[I], Kinds[I]);
        Item.Gives := Item.Gives or AGives;
        if AGives then
          Item.Kind := Kind;
        Exit;
      end;
    end;
  var Added := TAdapterMethod.Create;
  Added.Name := AMethod;
  Added.Parameters := Kinds;
  Added.IsArray := AIsArray;
  Added.Gives := AGives;
  Added.Kind := Kind;
  Methods.Add(Added);
end;

procedure TAdapterClass.AddProperty(const AProperty: string; AKind: TShapeKind; const AEnum: string);
begin
  var IsNew := not Has(AProperty);
  var Shape := Member(AProperty);
  if IsNew then
    Shape.InCode := True;
  { what the forms showed is surer than what a line of code lets guess }
  if not Shape.InCode and not ((AKind = skName) and (Shape.Kinds * [skName, skSet] <> [])) then
    Exit;
  { nil and a component's name say less than a number }
  if Shape.InCode and (AKind = skReference) and (Shape.Kinds - [skReference, skVariant] <> []) then
    Exit;
  Include(Shape.Kinds, AKind);
  if AKind in [skNumber, skFraction, skText, skBoolean, skName] then
    Exclude(Shape.Kinds, skReference);
  if (AKind = skName) and (Shape.Values.IndexOf(AEnum) < 0) then
    Shape.Values.Add(AEnum);
end;

constructor TAdapters.Create(ATaken: TStringList);
begin
  inherited Create;
  FTaken := ATaken;
  FClasses := TObjectList<TAdapterClass>.Create(True);
  PlatformEnums := TStringList.Create;
  DelphiTypes := TDictionary<string, string>.Create;
  Wanted := TStringList.Create;
  { one no component has as a property }
  PlatformEnums.Add('TMouseButton=,mbleft,mbright,mbmiddle,');
end;

destructor TAdapters.Destroy;
begin
  FClasses.Free;
  PlatformEnums.Free;
  DelphiTypes.Free;
  Wanted.Free;
  inherited;
end;

function TAdapters.Find(const AName, ABase: string): TAdapterClass;
begin
  for var Item in FClasses do
    if SameText(Item.Name, AName) then
      Exit(Item);
  Result := TAdapterClass.Create(AName);
  Result.Base := ABase;
  FClasses.Add(Result);
end;

procedure TAdapters.Learn(AShape: TAdapterShape; AValue: TDfmValue; AComponents: TStrings; const AUnitText: string);
begin
  case AValue.Kind of
    dvText: Include(AShape.Kinds, skText);
    dvNumber: Include(AShape.Kinds, if Pos('.', AValue.Text) + Pos('E', UpperCase(AValue.Text)) > 0 then skFraction else skNumber);
    dvList: Include(AShape.Kinds, skLines);
    dvBinary: Include(AShape.Kinds, skPicture);
    dvSet:
      begin
        Include(AShape.Kinds, skSet);
        for var Name in AValue.Names do
          if AShape.Values.IndexOf(Name) < 0 then
            AShape.Values.Add(Name);
      end;
    dvCollection:
      begin
        Include(AShape.Kinds, skItems);
        for var Item in AValue.Items do
          for var Inner in Item.Properties do
            if Inner.Value.Kind <> dvBinary then
            begin
              var Target := AShape;
              for var Part in Inner.Name.Split(['.']) do
                if not (SameText(Part, 'Strings') and (Inner.Value.Kind = dvList)) then
                  Target := Target.Member(Part);
              Learn(Target, Inner.Value, AComponents, AUnitText);
            end;
      end;
    dvName:
      begin
        var Value := AValue.Text;
        var Found := False;
        if SameText(Value, 'True') or SameText(Value, 'False') then
          Include(AShape.Kinds, skBoolean)
        else if SameText(Value, 'nil') then
          Include(AShape.Kinds, skReference)
        else if (Pos('.', Value) > 0) or (AComponents.IndexOf(Value) >= 0) then
          Include(AShape.Kinds, skReference)
        else if Value.StartsWith('cl') and (Length(Value) > 2) and (UpCase(Value[3]) = Value[3]) then
          Include(AShape.Kinds, skColor)
        else if Value.StartsWith('cr') and (Length(Value) > 2) and (UpCase(Value[3]) = Value[3]) then
          Include(AShape.Kinds, skCursor)
        else
        begin
          var Parameters := ParametersOf(AUnitText, Value, Found);
          if Found or (AShape.Name.StartsWith('On') and (Length(AShape.Name) > 2) and (UpCase(AShape.Name[3]) = AShape.Name[3])) then
          begin
            Include(AShape.Kinds, skEvent);
            if AShape.Parameters = '' then
              AShape.Parameters := Parameters;
          end
          else
          begin
            Include(AShape.Kinds, skName);
            if AShape.Values.IndexOf(Value) < 0 then
              AShape.Values.Add(Value);
          end;
        end;
      end;
  end;
end;

procedure TAdapters.Add(AClass: TAdapterClass; const APath: string; AValue: TDfmValue; AComponents: TStrings; const AUnitText: string);
begin
  var Target: TAdapterShape := AClass;
  for var Part in APath.Split(['.']) do
    Target := Target.Member(Part);
  Learn(Target, AValue, AComponents, AUnitText);
end;

{ ---- the unit ---- }

type
  TAdapterWriter = class
  private
    FTaken: TStringList;
    FUnitOf: TUnitOfType;
    FOpen: TStrings;
    FUnits: TStringList;
    { enumerations: a type's name and its values; the types of the shapes }
    FEnums: TObjectDictionary<string, TStringList>;
    FEnumOrder: TStringList;
    FTypeOf: TDictionary<TAdapterShape, string>;
    FEvents: TStringList;
    { the names of types this unit declares }
    FNames: TStringList;
    FLines: TStringList;
    { set by who makes it }
    FPlatformEnums: TStringList;
    FDelphiTypes: TDictionary<string, string>;
    FWanted: TStringList;
    procedure UseTypesIn(const ADeclaration: string);
    function PlatformEnumOf(AValues: TStringList): string;
    procedure UseType(const AType: string);
    function NewName(const AWish: string): string;
    procedure GatherEnums(const APrefix: string; AShape: TAdapterShape);
    procedure GatherEvents(const APrefix: string; AShape: TAdapterShape);
    function IsObject(AShape: TAdapterShape): Boolean;
    function IsFont(AShape: TAdapterShape): Boolean;
    { the members the code uses: AMade, the class has a constructor and a destructor }
    procedure WriteMethods(const AName: string; AShape: TAdapterShape; AMade: Boolean; ABody: TStringList);
    procedure WriteTypes(const AName, ABase: string; AShape: TAdapterShape; ABody: TStringList);
  public
    constructor Create(ATaken: TStringList; const AUnitOf: TUnitOfType; AOpen: TStrings);
    destructor Destroy; override;
    function Write(const AUnitName: string; AClasses: TObjectList<TAdapterClass>): string;
  end;

constructor TAdapterWriter.Create(ATaken: TStringList; const AUnitOf: TUnitOfType; AOpen: TStrings);
begin
  inherited Create;
  FTaken := ATaken;
  FUnitOf := AUnitOf;
  FOpen := AOpen;
  FUnits := TStringList.Create;
  FEnums := TObjectDictionary<string, TStringList>.Create([doOwnsValues]);
  FEnumOrder := TStringList.Create;
  FTypeOf := TDictionary<TAdapterShape, string>.Create;
  FEvents := TStringList.Create;
  FNames := TStringList.Create;
  FLines := TStringList.Create;
end;

destructor TAdapterWriter.Destroy;
begin
  FUnits.Free;
  FEnums.Free;
  FEnumOrder.Free;
  FTypeOf.Free;
  FEvents.Free;
  FNames.Free;
  FLines.Free;
  inherited;
end;

procedure TAdapterWriter.UseType(const AType: string);
begin
  var Name := FUnitOf(AType);
  if (Name <> '') and (FUnits.IndexOf(Name) < 0) then
    FUnits.Add(Name);
end;

{ the types after the colons of a declaration: their units, or that nobody knows them }
procedure TAdapterWriter.UseTypesIn(const ADeclaration: string);
begin
  var Parts := ADeclaration.Split([':']);
  for var I := 1 to High(Parts) do
  begin
    var Kind := '';
    for var Word in Trim(Parts[I]).Split([' ', ';', '=', ')']) do
      if (Kind = '') and not Within(Word, ['array', 'of']) then
        Kind := Word;
    Kind := Kind.Split(['.'])[High(Kind.Split(['.']))];
    if (Kind = '') or Within(Kind, BuiltIn) then
      Continue;
    if FUnitOf(Kind) <> '' then
      UseType(Kind)
    else if (FNames.IndexOf(Kind) < 0) and (FOpen.IndexOf(Kind) < 0) then
      FOpen.Add(Kind);
  end;
end;

{ the platform's enumeration that has all of the values; '' none, or its unit is not known }
function TAdapterWriter.PlatformEnumOf(AValues: TStringList): string;
begin
  for var I := 0 to FPlatformEnums.Count - 1 do
  begin
    var All := True;
    for var Value in AValues do
      All := All and (Pos(',' + LowerCase(Value) + ',', FPlatformEnums.ValueFromIndex[I]) > 0);
    if All and (FUnitOf(FPlatformEnums.Names[I]) <> '') then
      Exit(FPlatformEnums.Names[I]);
  end;
  Result := '';
end;

function TAdapterWriter.NewName(const AWish: string): string;
begin
  Result := AWish;
  var Number := 1;
  while FNames.IndexOf(Result) >= 0 do
  begin
    Inc(Number);
    Result := AWish + IntToStr(Number);
  end;
  FNames.Add(Result);
end;

function TAdapterWriter.IsFont(AShape: TAdapterShape): Boolean;
begin
  Result := (skFont in AShape.Kinds) or ((AShape.Members.Count > 0) and not (skItems in AShape.Kinds) and AShape.Name.EndsWith('Font'));
  if Result then
    for var Item in AShape.Members do
      Result := Result and Within(Item.Name, ['charset', 'color', 'height', 'name', 'orientation', 'pitch', 'quality', 'size', 'style']);
end;

function TAdapterWriter.IsObject(AShape: TAdapterShape): Boolean;
begin
  Result := (AShape.Members.Count > 0) and not (skItems in AShape.Kinds) and not IsFont(AShape);
end;

{ the small letters before a value's name: bsNone and bsSingle are of one type, by Delphi's custom }
function PrefixOf(const AValue: string): string;
begin
  var Count := 0;
  while (Count < Length(AValue)) and CharInSet(AValue[Count + 1], ['a'..'z']) do
    Inc(Count);
  Result := if (Count >= 2) and (Count < Length(AValue)) then Copy(AValue, 1, Count) else '';
end;

function SameEnum(ALeft, ARight: TStringList): Boolean;
begin
  for var Value in ALeft do
    for var Other in ARight do
      if SameText(Value, Other) or ((PrefixOf(Value) <> '') and (PrefixOf(Value) = PrefixOf(Other))) then
        Exit(True);
  Result := False;
end;

{ shapes that share a value, or the beginning of one, have one type }
procedure TAdapterWriter.GatherEnums(const APrefix: string; AShape: TAdapterShape);
begin
  for var Item in AShape.Members do
  begin
    if IsFont(Item) then
      Continue;
    var Name := APrefix + Item.Name;
    if (Item.Kinds * [skName, skSet] <> []) and (Item.Members.Count = 0) then
    begin
      if Item.Values.Count = 0 then
        { a set that was always empty }
        Item.Values.Add('af' + Copy(Name, 2, MaxInt));
      var Owner := '';
      for var I := FEnumOrder.Count - 1 downto 0 do
      begin
        var Values := FEnums[FEnumOrder[I]];
        if not SameEnum(Item.Values, Values) then
          Continue;
        if Owner = '' then
          Owner := FEnumOrder[I]
        else
        begin
          { this shape shows that two are one }
          for var Value in FEnums[Owner] do
            if Values.IndexOf(Value) < 0 then
              Values.Add(Value);
          for var Shape in FTypeOf.Keys.ToArray do
            if FTypeOf[Shape] = Owner then
              FTypeOf[Shape] := FEnumOrder[I];
          FEnums.Remove(Owner);
          FEnumOrder.Delete(FEnumOrder.IndexOf(Owner));
          Owner := FEnumOrder[I];
        end;
      end;
      if Owner = '' then
      begin
        Owner := NewName(Name + (if skSet in Item.Kinds then 'Value' else if Name.EndsWith('Kind') or Name.EndsWith('Style') then '' else 'Kind'));
        FEnums.Add(Owner, TStringList.Create);
        FEnumOrder.Add(Owner);
      end;
      for var Value in Item.Values do
        if FEnums[Owner].IndexOf(Value) < 0 then
          FEnums[Owner].Add(Value);
      FTypeOf.AddOrSetValue(Item, Owner);
    end;
    GatherEnums(Name, Item);
  end;
end;

procedure TAdapterWriter.GatherEvents(const APrefix: string; AShape: TAdapterShape);
begin
  for var Item in AShape.Members do
  begin
    if skEvent in Item.Kinds then
    begin
      var Shown := Item.Parameters.Replace(' :', ':');
      if (Shown = '') or SameText(Shown.Replace(' ', ''), 'Sender:TObject') then
      begin
        FTypeOf.AddOrSetValue(Item, 'TNotifyEvent');
        Continue;
      end;
      var Known := FEvents.IndexOfName(LowerCase(Shown).Replace('=', '~'));
      if Known >= 0 then
        FTypeOf.AddOrSetValue(Item, FEvents.ValueFromIndex[Known])
      else
      begin
        var Name := NewName(APrefix + (if Item.Name.StartsWith('On') then Copy(Item.Name, 3, MaxInt) else Item.Name) + 'Event');
        FEvents.Add(LowerCase(Shown).Replace('=', '~') + '=' + Name);
        FTypeOf.AddOrSetValue(Item, Name);
        FLines.Add('  ' + Name + ' = procedure(' + Shown + ') of object;');
        UseTypesIn(Shown);
      end;
    end;
    if not IsFont(Item) then
      GatherEvents(APrefix + Item.Name, Item);
  end;
end;

function TypeOfKind(AKind: TShapeKind): string;
begin
  Result := case AKind of
    skNumber: 'Integer';
    skFraction: 'Double';
    skText: 'string';
    skBoolean: 'Boolean';
    skColor: 'TColor';
    skCursor: 'TCursor';
    skReference: 'TObject';
    skOpenArray: 'array of const';
    skFontStyles: 'TFontStyles';
  else
    'Variant';
end;

procedure TAdapterWriter.WriteMethods(const AName: string; AShape: TAdapterShape; AMade: Boolean; ABody: TStringList);
begin
  if not (AShape is TAdapterClass) then
    Exit;
  if TAdapterClass(AShape).Virtuals.Count > 0 then
  begin
    FLines.Add('  public');
    for var Text in TAdapterClass(AShape).Virtuals do
    begin
      UseTypesIn(Text);
      FLines.Add('    ' + Text + ' virtual;');
      { "procedure Init;" is "procedure TBase.Init;" below }
      var Space := Pos(' ', Text);
      ABody.Add(Copy(Text, 1, Space) + AName + '.' + Copy(Text, Space + 1, MaxInt));
      ABody.Add('begin');
      if Text.StartsWith('function', True) then
      begin
        var Kind := Trim(Copy(Text, Text.LastIndexOf(':') + 2, MaxInt)).TrimRight([';']);
        ABody.Add('  Result := Default(' + Kind + ');');
      end;
      ABody.Add('end;');
      ABody.Add('');
    end;
  end;
  if TAdapterClass(AShape).Methods.Count = 0 then
    Exit;
  var Methods := TAdapterClass(AShape).Methods;
  var HasArrays := False;
  { a method whose value was wanted anywhere is a function everywhere }
  for var Item in Methods do
  begin
    HasArrays := HasArrays or Item.IsArray;
    for var Other in Methods do
      if (Other.IsArray = Item.IsArray) and SameText(Other.Name, Item.Name) and Other.Gives and not Item.Gives then
      begin
        Item.Gives := True;
        Item.Kind := Other.Kind;
      end;
  end;
  if HasArrays then
  begin
    { the values by "name:1,2": what is put in comes out again }
    FLines.Add('  private');
    FLines.Add('    FHeld: TDictionary<string, Variant>;');
    FLines.Add('    function Held(const AKey: string; const AEmpty: Variant): Variant;');
    FLines.Add('    procedure Hold(const AKey: string; const AValue: Variant);');
    if FUnits.IndexOf('System.Generics.Collections') < 0 then
      FUnits.Add('System.Generics.Collections');
    if FUnits.IndexOf('System.SysUtils') < 0 then
      FUnits.Add('System.SysUtils');
    if FUnits.IndexOf('System.Variants') < 0 then
      FUnits.Add('System.Variants');
    ABody.Add('function ' + AName + '.Held(const AKey: string; const AEmpty: Variant): Variant;');
    ABody.Add('begin');
    ABody.Add('  if not Assigned(FHeld) or not FHeld.TryGetValue(AKey, Result) then');
    ABody.Add('    Result := AEmpty;');
    ABody.Add('end;');
    ABody.Add('');
    ABody.Add('procedure ' + AName + '.Hold(const AKey: string; const AValue: Variant);');
    ABody.Add('begin');
    ABody.Add('  if FHeld = nil then');
    ABody.Add('    FHeld := TDictionary<string, Variant>.Create;');
    ABody.Add('  FHeld.AddOrSetValue(AKey, AValue);');
    ABody.Add('end;');
    ABody.Add('');
    if not AMade then
    begin
      ABody.Add('destructor ' + AName + '.Destroy;');
      ABody.Add('begin');
      ABody.Add('  FHeld.Free;');
      ABody.Add('  inherited;');
      ABody.Add('end;');
      ABody.Add('');
    end;
  end;
  var Accessors := autofree TStringList.Create;
  var Publics := autofree TStringList.Create;
  if HasArrays and not AMade then
    Publics.Add('    destructor Destroy; override;');
  var ArrayNames := autofree TStringList.Create;
  for var Item in Methods do
  begin
    for var Kind in Item.Parameters + [Item.Kind] do
      if Kind in [skColor, skCursor, skFontStyles] then
        UseType(TypeOfKind(Kind));
    var Parameters := '';
    for var I := 0 to High(Item.Parameters) do
      Parameters := Parameters + (if I > 0 then '; ' else '') + (if TypeOfKind(Item.Parameters[I]) = 'Variant' then 'const ' else if Within(TypeOfKind(Item.Parameters[I]), ['string', 'array of const']) then 'const ' else '') +
        'A' + IntToStr(I + 1) + ': ' + TypeOfKind(Item.Parameters[I]);
    if Item.IsArray then
    begin
      { one count of indexes for a name }
      if ArrayNames.IndexOf(Item.Name) >= 0 then
        Continue;
      ArrayNames.Add(Item.Name);
      { a set and an object do not go into a Variant: a set as its bits }
      var Kind := if Item.Kind = skReference then 'Variant' else TypeOfKind(Item.Kind);
      var Key := '''' + Item.Name + ':''';
      for var I := 0 to High(Item.Parameters) do
        Key := Key + (if I > 0 then ' + '',''' else '') + ' + VarToStr(A' + IntToStr(I + 1) + ')';
      var Empty := if Kind = 'string' then '''''' else if Kind = 'Boolean' then 'False' else if Kind = 'Variant' then 'Unassigned' else '0';
      Accessors.Add('    function Get' + Item.Name + '(' + Parameters + '): ' + Kind + ';');
      Accessors.Add('    procedure Set' + Item.Name + '(' + Parameters + '; const AValue: ' + Kind + ');');
      Publics.Add('    property ' + Safe(Item.Name) + '[' + Parameters + ']: ' + Kind + ' read Get' + Item.Name + ' write Set' + Item.Name + ';');
      ABody.Add('function ' + AName + '.Get' + Item.Name + '(' + Parameters + '): ' + Kind + ';');
      ABody.Add('begin');
      if Item.Kind = skFontStyles then
        ABody.Add('  Result := TFontStyles(Byte(Integer(Held(' + Key + ', 0))));')
      else
        ABody.Add('  Result := Held(' + Key + ', ' + Empty + ');');
      ABody.Add('end;');
      ABody.Add('');
      ABody.Add('procedure ' + AName + '.Set' + Item.Name + '(' + Parameters + '; const AValue: ' + Kind + ');');
      ABody.Add('begin');
      ABody.Add('  Hold(' + Key + ', ' + (if Item.Kind = skFontStyles then 'Integer(Byte(AValue))' else 'AValue') + ');');
      ABody.Add('end;');
      ABody.Add('');
      Continue;
    end;
    { a property of that name in the forms, or two counts of parameters }
    var Count := 0;
    for var Other in Methods do
      if not Other.IsArray and SameText(Other.Name, Item.Name) then
        Inc(Count);
    if TAdapterClass(AShape).Has(Item.Name) then
      Continue;
    var Head := (if Item.Gives then 'function ' else 'procedure ');
    var Tail := (if Parameters <> '' then '(' + Parameters + ')' else '') + (if Item.Gives then ': ' + TypeOfKind(Item.Kind) else '') + ';';
    Publics.Add('    ' + Head + Safe(Item.Name) + Tail + (if Count > 1 then ' overload;' else ''));
    ABody.Add(Head + AName + '.' + Safe(Item.Name) + Tail);
    ABody.Add('begin');
    if Item.Gives then
      ABody.Add('  Result := Default(' + TypeOfKind(Item.Kind) + ');');
    ABody.Add('end;');
    ABody.Add('');
  end;
  if Accessors.Count > 0 then
  begin
    FLines.Add('  private');
    FLines.AddStrings(Accessors);
  end;
  FLines.Add('  public');
  FLines.AddStrings(Publics);
end;

{ AName with its properties; the classes it needs go before it. ABody: the implementation }
procedure TAdapterWriter.WriteTypes(const AName, ABase: string; AShape: TAdapterShape; ABody: TStringList);
begin
  var IsItem := ABase = 'TCollectionItem';
  var IsPlain := ABase = 'TPersistent';
  var Types: TArray<string> := nil;
  var Made: TArray<string> := nil;
  for var Item in AShape.Members do
  begin
    var Kind: string;
    var Make := '';
    if IsObject(Item) then
    begin
      Kind := NewName(AName + Item.Name);
      WriteTypes(Kind, 'TPersistent', Item, ABody);
      Make := Kind + '.Create';
    end
    else if skItems in Item.Kinds then
    begin
      Kind := NewName(AName + Item.Name);
      var Inner := NewName(Kind + 'Item');
      WriteTypes(Inner, 'TCollectionItem', Item, ABody);
      FLines.Add('  ' + Kind + ' = class(TOwnedCollection)');
      FLines.Add('  private');
      FLines.Add('    function GetItem(AIndex: Integer): ' + Inner + ';');
      FLines.Add('  public');
      FLines.Add('    function Add: ' + Inner + ';');
      FLines.Add('    property Items[AIndex: Integer]: ' + Inner + ' read GetItem; default;');
      FLines.Add('  end;');
      FLines.Add('');
      ABody.Add('function ' + Kind + '.GetItem(AIndex: Integer): ' + Inner + ';');
      ABody.Add('begin');
      ABody.Add('  Result := ' + Inner + '(inherited Items[AIndex]);');
      ABody.Add('end;');
      ABody.Add('');
      ABody.Add('function ' + Kind + '.Add: ' + Inner + ';');
      ABody.Add('begin');
      ABody.Add('  Result := ' + Inner + '(inherited Add);');
      ABody.Add('end;');
      ABody.Add('');
      Make := Kind + '.Create(Self, ' + Inner + ')';
    end
    else if IsFont(Item) then
    begin
      Kind := 'TFont';
      Make := 'TFont.Create';
      UseType('TFont');
    end
    else if skLines in Item.Kinds then
    begin
      Kind := 'TStrings';
      Make := 'TStringList.Create';
    end
    else if skPicture in Item.Kinds then
    begin
      Kind := 'TPicture';
      Make := 'TPicture.Create';
      UseType('TPicture');
    end
    else if skEvent in Item.Kinds then
      Kind := FTypeOf[Item]
    else if skFontStyles in Item.Kinds then
    begin
      Kind := 'TFontStyles';
      UseType('TFontStyles');
    end
    else if Item.InCode and (Item.Kinds * [skName, skReference] = []) and ((Item.Kinds - [skVariant] = []) or
      ((skText in Item.Kinds) and (Item.Kinds * [skNumber, skFraction, skBoolean] <> []))) then
      Kind := 'Variant'
    else if skText in Item.Kinds then
      Kind := 'string'
    else if skReference in Item.Kinds then
      Kind := 'TComponent'
    else if skSet in Item.Kinds then
      Kind := 'set of ' + FTypeOf[Item]
    else if skName in Item.Kinds then
      Kind := FTypeOf[Item]
    else if skBoolean in Item.Kinds then
      Kind := 'Boolean'
    else if skColor in Item.Kinds then
    begin
      Kind := 'TColor';
      UseType('TColor');
    end
    else if skCursor in Item.Kinds then
    begin
      Kind := 'TCursor';
      UseType('TCursor');
    end
    else if skFraction in Item.Kinds then
      Kind := 'Double'
    else
      Kind := 'Integer';
    if Kind.StartsWith('set of ') then
    begin
      var SetName := NewName(AName + Item.Name);
      FLines.Add('  ' + SetName + ' = ' + Kind + ';');
      FLines.Add('');
      Kind := SetName;
    end;
    Types := Types + [Kind];
    Made := Made + [Make];
  end;

  FLines.Add('  ' + AName + ' = class(' + ABase + ')');
  if AShape.Members.Count > 0 then
    FLines.Add('  private');
  var AnyMade := False;
  var Settable: TArray<Boolean> := nil;
  for var I := 0 to AShape.Members.Count - 1 do
  begin
    FLines.Add('    F' + AShape.Members[I].Name + ': ' + Types[I] + ';');
    AnyMade := AnyMade or (Made[I] <> '');
    { the platform's own classes can be assigned; ours here have only what is in them }
    Settable := Settable + [(Made[I] <> '') and Within(Types[I], ['tfont', 'tstrings', 'tpicture'])];
  end;
  for var I := 0 to AShape.Members.Count - 1 do
    if Settable[I] then
    begin
      FLines.Add('    procedure Set' + AShape.Members[I].Name + '(AValue: ' + Types[I] + ');');
      ABody.Add('procedure ' + AName + '.Set' + AShape.Members[I].Name + '(AValue: ' + Types[I] + ');');
      ABody.Add('begin');
      ABody.Add('  F' + AShape.Members[I].Name + '.Assign(AValue);');
      ABody.Add('end;');
      ABody.Add('');
    end;
  { made in code without an owner: a library's own constructor mostly takes none }
  var IsLoose := (AShape is TAdapterClass) and (ABase = 'TComponent');
  if AnyMade then
  begin
    var Head := if IsPlain then 'Create' else if IsItem then 'Create(ACollection: TCollection)' else 'Create(AOwner: TComponent)';
    FLines.Add('  public');
    FLines.Add('    constructor ' + (if IsLoose then Head.Replace('TComponent)', 'TComponent = nil)') else Head) + ';' + (if IsPlain then '' else ' override;'));
    FLines.Add('    destructor Destroy; override;');
    ABody.Add('constructor ' + AName + '.' + Head + ';');
    ABody.Add('begin');
    ABody.Add('  inherited' + (if IsPlain then ' Create' else '') + ';');
    for var I := 0 to High(Made) do
      if Made[I] <> '' then
        ABody.Add('  F' + AShape.Members[I].Name + ' := ' + Made[I] + ';');
    ABody.Add('end;');
    ABody.Add('');
    ABody.Add('destructor ' + AName + '.Destroy;');
    ABody.Add('begin');
    for var I := 0 to High(Made) do
      if Made[I] <> '' then
        ABody.Add('  F' + AShape.Members[I].Name + '.Free;');
    if AShape is TAdapterClass then
      for var Item in TAdapterClass(AShape).Methods do
        if Item.IsArray then
        begin
          ABody.Add('  FHeld.Free;');
          Break;
        end;
    ABody.Add('  inherited;');
    ABody.Add('end;');
    ABody.Add('');
  end;
  if IsLoose and not AnyMade then
  begin
    FLines.Add('  public');
    FLines.Add('    constructor Create(AOwner: TComponent = nil); override;');
    ABody.Add('constructor ' + AName + '.Create(AOwner: TComponent);');
    ABody.Add('begin');
    ABody.Add('  inherited;');
    ABody.Add('end;');
    ABody.Add('');
  end;
  WriteMethods(AName, AShape, AnyMade, ABody);
  for var InCode in [True, False] do
  begin
    var Any := False;
    for var I := 0 to AShape.Members.Count - 1 do
    begin
      if AShape.Members[I].InCode <> InCode then
        Continue;
      if not Any then
        FLines.Add(if InCode then '  public' else '  published');
      Any := True;
      var Name := AShape.Members[I].Name;
      FLines.Add('    property ' + Safe(Name) + ': ' + Types[I] + ' read F' + Name +
        (if Settable[I] then ' write Set' + Name else if Made[I] = '' then ' write F' + Name else '') + ';');
    end;
  end;
  FLines.Add('  end;');
  FLines.Add('');
end;

{ AWord in ALine as a whole word, in any case }
function HasWord(const ALine, AWord: string): Boolean;

  function IsNamePart(AAt: Integer): Boolean;
  begin
    Result := (AAt >= 1) and (AAt <= Length(ALine)) and CharInSet(ALine[AAt], ['A'..'Z', 'a'..'z', '0'..'9', '_']);
  end;

begin
  var Lower := LowerCase(ALine);
  var Wanted := LowerCase(AWord);
  var At := Pos(Wanted, Lower);
  while At > 0 do
  begin
    if not IsNamePart(At - 1) and not IsNamePart(At + Length(Wanted)) then
      Exit(True);
    At := Pos(Wanted, Lower, At + 1);
  end;
  Result := False;
end;

function TAdapterWriter.Write(const AUnitName: string; AClasses: TObjectList<TAdapterClass>): string;
begin
  for var Item in AClasses do
    Item.Settle;
  { by name: the same text from run to run }
  var Order := autofree TStringList.Create;
  for var Item in AClasses do
  begin
    Order.AddObject(Item.Name, Item);
    FNames.Add(Item.Name);
    UseType(Item.Base);
  end;
  Order.Sort;
  for var I := 0 to Order.Count - 1 do
    GatherEnums(Order[I], TAdapterClass(Order.Objects[I]));
  for var I := FEnumOrder.Count - 1 downto 0 do
  begin
    var Theirs := PlatformEnumOf(FEnums[FEnumOrder[I]]);
    if Theirs = '' then
      Continue;
    UseType(Theirs);
    for var Shape in FTypeOf.Keys.ToArray do
      if FTypeOf[Shape] = FEnumOrder[I] then
        FTypeOf[Shape] := Theirs;
    FEnums.Remove(FEnumOrder[I]);
    FEnumOrder.Delete(I);
  end;
  for var I := 0 to Order.Count - 1 do
    GatherEvents(Order[I], TAdapterClass(Order.Objects[I]));
  var Events := FLines.ToStringArray;
  FLines.Clear;
  for var Item in FOpen do
    FNames.Add(Item);

  var Body := autofree TStringList.Create;
  for var I := 0 to Order.Count - 1 do
  begin
    var Item := TAdapterClass(Order.Objects[I]);
    WriteTypes(Item.Name, Item.Base, Item, Body);
  end;

  var Text := autofree TStringList.Create;
  Text.Add('unit ' + AUnitName + ';');
  Text.Add('');
  Text.Add('{ made by lumi migrate: classes that stand in for components of a library that did not come along. Each has the');
  Text.Add('  properties and events the forms set and the members the code uses; they hold their values and do nothing yet, and');
  Text.Add('  a type no form shows is a guess from the code (Variant: no guess). The names of an enumeration are');
  Text.Add('  those that were used, not all there were. This unit is the project''s: fill in what is needed. }');
  Text.Add('');
  Text.Add('interface');
  Text.Add('');
  { those of the parameters that Delphi has }
  for var I := FOpen.Count - 1 downto 0 do
    if FDelphiTypes.ContainsKey(LowerCase(FOpen[I])) then
    begin
      if FWanted.IndexOf(LowerCase(FOpen[I])) < 0 then
        FWanted.Add(LowerCase(FOpen[I]));
      FOpen.Delete(I);
    end;
  { a message's record has the types of the Windows API }
  for var Name in FWanted do
    if (Pos('HWND', FDelphiTypes[Name]) > 0) and (FUnits.IndexOf('Winapi.Windows') < 0) then
      FUnits.Insert(0, 'Winapi.Windows');
  Text.Add('uses');
  var Units := 'System.Classes';
  for var Name in FUnits do
    if not SameText(Name, 'System.Classes') then
      Units := Units + ', ' + Name;
  Text.Add('  ' + Units + ';');
  Text.Add('');
  Text.Add('type');
  if FWanted.Count > 0 then
  begin
    FWanted.Sort;
    Text.Add('  { Delphi''s, as they are there }');
    for var Name in FWanted do
      for var Declaration in FDelphiTypes[Name].Split([#10]) do
        Text.Add('  ' + Declaration + ';');
    Text.Add('');
  end;
  if FOpen.Count > 0 then
  begin
    Text.Add('  { from the handlers'' parameters: what they were is not to be seen in the forms }');
    for var Name in FOpen do
      Text.Add('  ' + Name + ' = type Integer;');
    Text.Add('');
  end;
  for var Pass := 0 to 1 do
  begin
    var Any := False;
    for var Name in FEnumOrder do
    begin
      var Scoped := False;
      for var Value in FEnums[Name] do
        Scoped := Scoped or (FTaken.IndexOf(LowerCase(Value)) >= 0);
      if Scoped <> (Pass = 1) then
        Continue;
      if Scoped and not Any then
      begin
        Text.Add('  { the platform has values of these names: here with the type''s name before them }');
        Text.Add('  {$SCOPEDENUMS ON}');
      end;
      Any := True;
      var Values := '';
      for var Value in FEnums[Name] do
        Values := Values + (if Values <> '' then ', ' else '') + Safe(Value);
      Text.Add('  ' + Name + ' = (' + Values + ');');
    end;
    if Any and (Pass = 1) then
      Text.Add('  {$SCOPEDENUMS OFF}');
    if Any then
      Text.Add('');
  end;
  { an event's parameter may be one of the classes below (TService): said before the events }
  for var Name in Order do
  begin
    var Used := False;
    for var Line in Events do
      Used := Used or HasWord(Line, Name);
    if Used then
      Text.Add('  ' + Name + ' = class;');
  end;
  for var Line in Events do
    Text.Add(Line);
  if Length(Events) > 0 then
    Text.Add('');
  Text.AddStrings(FLines);
  Text.Add('implementation');
  Text.Add('');
  Text.AddStrings(Body);
  Text.Add('initialization');
  Text.Add('  RegisterClasses([' + string.Join(', ', Order.ToStringArray) + ']);');
  Text.Add('');
  Text.Add('end.');
  Result := '';
  for var Line in Text do
    Result := Result + Line + #10;
end;

function TAdapters.UnitText(const AUnitName: string; const AUnitOf: TUnitOfType; AOpen: TStrings): string;
begin
  var Writer := autofree TAdapterWriter.Create(FTaken, AUnitOf, AOpen);
  Writer.FPlatformEnums := PlatformEnums;
  Writer.FDelphiTypes := DelphiTypes;
  Writer.FWanted := Wanted;
  Result := Writer.Write(AUnitName, FClasses);
end;

end.
