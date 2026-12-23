unit Insight.JsonTypes;

{ Pascal record types from a JSON sample, for System.JsonMapper (TJsonMapper.FromJson<TOrder>, ToJsonString). One
  record for each JSON object, the inner ones first; the objects of an array make one record with the fields of all of
  them. A field whose name is not exactly its key has the key in [JsonName]. The records of inner objects start with
  the name of the outermost one ("image" in TOrder: TOrderImage, never TImage - the VCL's name).

  A date and time with its zone (Z, +09:00) is a TDateTime; one without, and a date alone, stay a string: the mapper
  would read the first as UTC and write the second with a time. What the sample does not tell is a comment: null, []
  (a string, an array of strings) and values of different kinds (no field). }

interface

uses
  System.SysUtils;

type
  EJsonTypes = class(Exception);

  TJsonTypes = record
    { the records' declarations, two spaces in, without the word type }
    Text: string;
    { their names in the text's order; the last is the root }
    Names: TArray<string>;
    { the JSON is an array of the root's objects }
    RootIsArray: Boolean;
    { [JsonName] is used: the unit needs System.JsonMapper }
    HasAttributes: Boolean;
  end;

{ the types of AJson, the outermost called ARootName; EJsonTypes when it has no object to make a type of, the parser's
  exception (with the place) when it is no JSON }
function JsonToTypes(const AJson, ARootName: string): TJsonTypes;

{ does a type's declaration on line ALine (1-based) of AText need no word type before it (a type section goes on
  there)? }
function InTypeSection(const AText: string; ALine: Integer): Boolean;

implementation

uses
  System.Generics.Collections, System.Json, Insight.Lexer, Insight.Format;

type
  { skEmptyText: only "" so far - a date or a string, by the others }
  TShapeKind = (skUnknown, skEmptyText, skDateTime, skBoolean, skInteger, skInt64, skFloat, skString, skObject, skArray,
    skMixed);

  { what the values at one place of the JSON have in common }
  TShape = class
  public
    Kind: TShapeKind;
    { an object's: the keys as they first come and their shapes }
    Keys: TArray<string>;
    Fields: TObjectList<TShape>;
    { an array's elements }
    Item: TShape;
    constructor Create;
    destructor Destroy; override;
    function FieldOf(const AKey: string): TShape;
    procedure Observe(const AValue: TJsonDataValueHelper);
    procedure ObserveObject(AObject: TJsonObject);
    procedure ObserveArray(AArray: TJsonArray);
  end;

  TTypeWriter = class
  public
    { the records so far: name and body }
    Names, Bodies: TArray<string>;
    RootBase: string;
    HasAttributes: Boolean;
    { the record of an object: its name, AWanted when that is free (or stands for the same fields), else AOther }
    function WriteRecord(AShape: TShape; const AWanted, AOther: string): string;
    { the type of a field; '' when there is none }
    function TypeOf(AShape: TShape; const AOwnerBase, AKeyName: string; out ANote: string): string;
  end;

const
  { directives (not the ones that are everyday names: Name, Message) and the names the generated text itself uses:
    not a field's name }
  TakenNames = '|index|read|write|default|stored|private|protected|public|published|strict|static|virtual|' +
    'dynamic|abstract|override|overload|reintroduce|external|forward|inline|platform|deprecated|experimental|absolute|' +
    'automated|cdecl|stdcall|register|pascal|safecall|export|nodefault|readonly|writeonly|' +
    'implements|requires|contains|package|helper|sealed|final|operator|reference|varargs|delayed|out|match|' +
    'autofree|string|integer|int64|double|boolean|tdatetime|tarray|jsonname|';

constructor TShape.Create;
begin
  inherited Create;
  Fields := TObjectList<TShape>.Create(True);
end;

destructor TShape.Destroy;
begin
  Item.Free;
  Fields.Free;
  inherited Destroy;
end;

function TShape.FieldOf(const AKey: string): TShape;
begin
  for var I := 0 to High(Keys) do
    if Keys[I] = AKey then
      Exit(Fields[I]);
  Result := TShape.Create;
  Keys := Keys + [AKey];
  Fields.Add(Result);
end;

procedure TShape.ObserveObject(AObject: TJsonObject);
begin
  for var I := 0 to AObject.Count - 1 do
    FieldOf(AObject.Names[I]).Observe(AObject.Values[AObject.Names[I]]);
end;

procedure TShape.ObserveArray(AArray: TJsonArray);
begin
  if Item = nil then
    Item := TShape.Create;
  for var I := 0 to AArray.Count - 1 do
    Item.Observe(AArray.Values[I]);
end;

{ 2026-12-23T10:20:30Z, .123+09:00: a date, a time and a zone }
function IsZonedDateTime(const AText: string): Boolean;
const
  Pattern = '0000-00-00T00:00';
begin
  if Length(AText) < Length(Pattern) + 1 then
    Exit(False);
  for var I := 1 to Length(Pattern) do
    if (if Pattern[I] = '0' then not CharInSet(AText[I], ['0'..'9']) else AText[I] <> Pattern[I]) then
      Exit(False);

  var Rest := Copy(AText, Length(Pattern) + 1, MaxInt);
  var At := 1;
  while (At <= Length(Rest)) and CharInSet(Rest[At], ['0'..'9', ':', '.']) do
    Inc(At);
  var Zone := Copy(Rest, At, MaxInt);
  if Zone = 'Z' then
    Exit(True);
  Result := (Length(Zone) in [5, 6]) and CharInSet(Zone[1], ['+', '-']);
  for var I := 2 to Length(Zone) do
    Result := Result and CharInSet(Zone[I], ['0'..'9', ':']);
end;

function Merged(AOne, AOther: TShapeKind): TShapeKind;
begin
  if AOne > AOther then
    Exit(Merged(AOther, AOne));
  if (AOne = AOther) or (AOne = skUnknown) then
    Exit(AOther);
  if AOther >= skObject then
    Exit(skMixed);
  { numbers: the wider one; "" beside a date: a date }
  if (AOne in [skInteger, skInt64]) and (AOther in [skInt64, skFloat]) then
    Exit(AOther);
  if (AOne = skEmptyText) and (AOther = skDateTime) then
    Exit(AOther);
  { the mapper reads any single value into a string }
  Result := skString;
end;

procedure TShape.Observe(const AValue: TJsonDataValueHelper);
begin
  if AValue.IsNull then
    Exit;

  var Seen := skString;
  case AValue.Typ of
    jdtString:
      Seen := if AValue.Value = '' then skEmptyText else if IsZonedDateTime(AValue.Value) then skDateTime else skString;
    jdtInt: Seen := skInteger;
    jdtLong: Seen := skInt64;
    { above Int64: the mapper has no wider whole number }
    jdtULong, jdtFloat: Seen := skFloat;
    jdtDateTime, jdtUtcDateTime: Seen := skDateTime;
    jdtBool: Seen := skBoolean;
    jdtArray: Seen := skArray;
    jdtObject: Seen := skObject;
  end;

  Kind := Merged(Kind, Seen);
  if (Kind = skObject) then
    ObserveObject(AValue.ObjectValue)
  else
  if Kind = skArray then
    ObserveArray(AValue.ArrayValue);
end;

{ a key as a part of a Pascal name: customer_name, customerName: CustomerName ('' when it has letters a name cannot
  have) }
function PascalName(const AKey: string): string;
begin
  Result := '';
  var StartsWord := True;
  for var Ch in AKey do
    if CharInSet(Ch, ['A'..'Z', 'a'..'z', '0'..'9']) then
    begin
      Result := Result + (if StartsWord then UpCase(Ch) else Ch);
      StartsWord := False;
    end
    else
    if Ord(Ch) > 127 then
      Exit('')
    else
      StartsWord := True;
end;

{ one of them: Orders: Order, Categories: Category, Addresses: Address; Status, News stay }
function Singular(const AName: string): string;
begin
  var Lower := LowerCase(AName);
  if Lower.EndsWith('ies') and (Length(AName) > 4) then
    Exit(Copy(AName, 1, Length(AName) - 3) + 'y');
  if Lower.EndsWith('sses') or Lower.EndsWith('xes') or Lower.EndsWith('ches') or Lower.EndsWith('shes') then
    Exit(Copy(AName, 1, Length(AName) - 2));
  if Lower.EndsWith('s') and (Length(AName) > 2) and not Lower.EndsWith('ss') and not Lower.EndsWith('us') and
    not Lower.EndsWith('is') and not Lower.EndsWith('news') then
    Exit(Copy(AName, 1, Length(AName) - 1));
  Result := AName;
end;

function BaseOf(const ATypeName: string): string;
begin
  Result := if (Length(ATypeName) > 1) and (ATypeName[1] = 'T') and CharInSet(ATypeName[2], ['A'..'Z']) then
    Copy(ATypeName, 2, MaxInt) else ATypeName;
end;

function TTypeWriter.TypeOf(AShape: TShape; const AOwnerBase, AKeyName: string; out ANote: string): string;
begin
  ANote := '';
  case AShape.Kind of
    skUnknown:
      begin
        Result := 'string';
        ANote := 'null';
      end;
    skEmptyText, skString: Result := 'string';
    skDateTime: Result := 'TDateTime';
    skBoolean: Result := 'Boolean';
    skInteger: Result := 'Integer';
    skInt64: Result := 'Int64';
    skFloat: Result := 'Double';
    skObject: Result := WriteRecord(AShape, 'T' + RootBase + AKeyName, 'T' + AOwnerBase + AKeyName);
    skArray:
      begin
        var Element := TypeOf(AShape.Item, AOwnerBase, Singular(AKeyName), ANote);
        if AShape.Item.Kind = skUnknown then
          ANote := '[]';
        Result := if Element = '' then '' else 'TArray<' + Element + '>';
      end;
  else
    Result := '';
    ANote := 'mixed';
  end;
end;

function TTypeWriter.WriteRecord(AShape: TShape; const AWanted, AOther: string): string;
begin
  var OwnerBase := BaseOf(AWanted);
  var Body := '';
  var Used := '|';

  for var I := 0 to High(AShape.Keys) do
  begin
    var Key := AShape.Keys[I];
    var Quoted := '''' + Key.Replace('''', '''''') + '''';
    var KeyName := PascalName(Key);
    if KeyName = '' then
      KeyName := 'Field' + IntToStr(I + 1);

    var Note := '';
    var FieldType := TypeOf(AShape.Fields[I], OwnerBase, KeyName, Note);
    if FieldType = '' then
    begin
      Body := Body + '    // ' + Quoted + ': ' + Note + sLineBreak;
      Continue;
    end;

    var FieldName := KeyName;
    if CharInSet(FieldName[1], ['0'..'9']) or IsReservedWord(FieldName) or
      TakenNames.Contains('|' + LowerCase(FieldName) + '|') then
      FieldName := OwnerBase + KeyName;
    var Free := FieldName;
    var Number := 2;
    while Used.Contains('|' + LowerCase(Free) + '|') do
    begin
      Free := FieldName + IntToStr(Number);
      Inc(Number);
    end;
    FieldName := Free;
    Used := Used + LowerCase(FieldName) + '|';

    var Attribute := '';
    if FieldName <> Key then
    begin
      Attribute := '[JsonName(' + Quoted + ')] ';
      HasAttributes := True;
    end;
    Body := Body + '    ' + Attribute + FieldName + ': ' + FieldType + ';' + (if Note = '' then '' else ' // ' + Note) +
      sLineBreak;
  end;

  { its name: taken by other fields - the owner's and the key's, then with a number }
  var Candidate := AWanted;
  var Number := 1;
  while True do
  begin
    var Found := -1;
    for var I := 0 to High(Names) do
      if SameText(Names[I], Candidate) then
        Found := I;
    if (Found < 0) and not SameText(Candidate, 'T' + RootBase) then
      Break;
    if (Found >= 0) and (Bodies[Found] = Body) then
      Exit(Names[Found]);
    { the root itself }
    if (Found < 0) and (AOther = '') then
      Break;
    Candidate := if Number = 1 then AOther else AOther + IntToStr(Number);
    Inc(Number);
  end;

  Names := Names + [Candidate];
  Bodies := Bodies + [Body];
  Result := Candidate;
end;

function JsonToTypes(const AJson, ARootName: string): TJsonTypes;
begin
  Result := Default(TJsonTypes);
  if not IsValidIdent(ARootName) or IsReservedWord(ARootName) then
    raise EJsonTypes.CreateFmt('not a type name: %s', [ARootName]);

  var Root := autofree TShape.Create;
  var Document := autofree TJsonBaseObject.Parse(AJson);
  var Objects := Root;
  if Document is TJsonObject then
  begin
    Root.Kind := skObject;
    Root.ObserveObject(TJsonObject(Document));
  end
  else
  if Document is TJsonArray then
  begin
    Result.RootIsArray := True;
    Root.Kind := skArray;
    Root.ObserveArray(TJsonArray(Document));
    Objects := Root.Item;
  end;
  if (Objects.Kind <> skObject) or (Length(Objects.Keys) = 0) then
    raise EJsonTypes.Create('the JSON has no object with fields');

  var Writer := autofree TTypeWriter.Create;
  Writer.RootBase := BaseOf(ARootName);
  Writer.WriteRecord(Objects, ARootName, '');
  Result.Names := Writer.Names;
  Result.HasAttributes := Writer.HasAttributes;
  for var I := 0 to High(Writer.Names) do
    Result.Text := Result.Text + (if I = 0 then '' else sLineBreak) + '  ' + Writer.Names[I] + ' = record' + sLineBreak +
      Writer.Bodies[I] + '  end;' + sLineBreak;
end;

function InTypeSection(const AText: string; ALine: Integer): Boolean;
begin
  Result := False;
  var Tokens := Tokenize(AText);
  { inside a record or class: its end closes it }
  var Depth := 0;
  for var I := 0 to High(Tokens) do
  begin
    if (Tokens[I].Kind = tkEnd) or (Tokens[I].Line >= ALine) then
      Break;
    if Tokens[I].Kind <> tkIdentifier then
      Continue;

    var Word := Tokens[I].Lower;
    var AfterEqual := (I > 0) and (Tokens[I - 1].IsWord('=') or Tokens[I - 1].IsWord('packed'));
    if (Word = 'record') or (AfterEqual and ((Word = 'class') or (Word = 'interface') or (Word = 'object')) and
      not Tokens[I + 1].IsWord(';') and not Tokens[I + 1].IsWord('of')) then
      Inc(Depth)
    else
    if Word = 'end' then
      Depth := if Depth > 0 then Depth - 1 else 0
    else
    if Depth = 0 then
      if (Word = 'type') and not AfterEqual then
        Result := True
      else
      if (Word = 'const') or (Word = 'var') or (Word = 'threadvar') or (Word = 'resourcestring') or (Word = 'uses') or
        (Word = 'interface') or (Word = 'implementation') or (Word = 'initialization') or (Word = 'begin') or
        (((Word = 'procedure') or (Word = 'function') or (Word = 'constructor') or (Word = 'destructor')) and
          not AfterEqual and not ((I > 0) and Tokens[I - 1].IsWord('to'))) then
        Result := False;
  end;
  { inside a type: not a place for another beside it }
  Result := Result and (Depth = 0);
end;

end.
