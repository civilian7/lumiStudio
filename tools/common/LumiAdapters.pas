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
    skFont, skEvent, skReference);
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
    constructor Create(const AName: string);
    destructor Destroy; override;
    { the member of that name, made when it is not there }
    function Member(const AName: string): TAdapterShape;
  end;

  TAdapterClass = class(TAdapterShape)
  public
    Base: string;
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

constructor TAdapters.Create(ATaken: TStringList);
begin
  inherited Create;
  FTaken := ATaken;
  FClasses := TObjectList<TAdapterClass>.Create(True);
end;

destructor TAdapters.Destroy;
begin
  FClasses.Free;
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
    procedure UseType(const AType: string);
    function NewName(const AWish: string): string;
    procedure GatherEnums(const APrefix: string; AShape: TAdapterShape);
    procedure GatherEvents(const APrefix: string; AShape: TAdapterShape);
    function IsObject(AShape: TAdapterShape): Boolean;
    function IsFont(AShape: TAdapterShape): Boolean;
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
        { the types after the colons }
        var Parts := Shown.Split([':']);
        for var I := 1 to High(Parts) do
        begin
          var Kind := '';
          for var Word in Trim(Parts[I]).Split([' ', ';', '=']) do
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
    end;
    if not IsFont(Item) then
      GatherEvents(APrefix + Item.Name, Item);
  end;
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
  if AnyMade then
  begin
    var Head := if IsPlain then 'Create' else if IsItem then 'Create(ACollection: TCollection)' else 'Create(AOwner: TComponent)';
    FLines.Add('  public');
    FLines.Add('    constructor ' + Head + ';' + (if IsPlain then '' else ' override;'));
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
    ABody.Add('  inherited;');
    ABody.Add('end;');
    ABody.Add('');
  end;
  if AShape.Members.Count > 0 then
    FLines.Add('  published');
  for var I := 0 to AShape.Members.Count - 1 do
  begin
    var Name := AShape.Members[I].Name;
    FLines.Add('    property ' + Safe(Name) + ': ' + Types[I] + ' read F' + Name +
      (if Settable[I] then ' write Set' + Name else if Made[I] = '' then ' write F' + Name else '') + ';');
  end;
  FLines.Add('  end;');
  FLines.Add('');
end;

function TAdapterWriter.Write(const AUnitName: string; AClasses: TObjectList<TAdapterClass>): string;
begin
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
  Text.Add('  properties and events the forms set; they hold their values and do nothing yet. The names of an enumeration are');
  Text.Add('  those that were used, not all there were. This unit is the project''s: fill in what is needed. }');
  Text.Add('');
  Text.Add('interface');
  Text.Add('');
  Text.Add('uses');
  var Units := 'System.Classes';
  for var Name in FUnits do
    if not SameText(Name, 'System.Classes') then
      Units := Units + ', ' + Name;
  Text.Add('  ' + Units + ';');
  Text.Add('');
  Text.Add('type');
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
  Result := Writer.Write(AUnitName, FClasses);
end;

end.
