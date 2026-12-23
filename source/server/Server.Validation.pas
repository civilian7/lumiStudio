unit Server.Validation;

{ What a service declares about its input, and the check of a JSON body against it. The rules are attributes of the
  record's fields; the check looks at the JSON before it becomes a record, so a wrong type or a missing field is an
  answer that names the field, not a zero that looks like a value.

    TOrderInput = record
      [VRequired] CustomerId: Int64;
      [VMaxLength(200)] Memo: string;
    end;

  The same check reads a service's settings (there an unknown key is a fault as well). }

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.TypInfo,
  System.Json;
{$ENDREGION}

type
  { the field must be there; a text must hold more than blanks }
  VRequiredAttribute = class(TCustomAttribute);

  VMinAttribute = class(TCustomAttribute)
  strict private
    FLimit: Double;
  public
    constructor Create(const ALimit: Double);
    property Limit: Double read FLimit;
  end;

  VMaxAttribute = class(TCustomAttribute)
  strict private
    FLimit: Double;
  public
    constructor Create(const ALimit: Double);
    property Limit: Double read FLimit;
  end;

  VMinLengthAttribute = class(TCustomAttribute)
  strict private
    FLimit: Integer;
  public
    constructor Create(ALimit: Integer);
    property Limit: Integer read FLimit;
  end;

  VMaxLengthAttribute = class(TCustomAttribute)
  strict private
    FLimit: Integer;
  public
    constructor Create(ALimit: Integer);
    property Limit: Integer read FLimit;
  end;

  { a regular expression the whole or a part of the text matches (anchor it with ^ and $ for the whole) }
  VPatternAttribute = class(TCustomAttribute)
  strict private
    FPattern: string;
  public
    constructor Create(const APattern: string);
    property Pattern: string read FPattern;
  end;

  VEmailAttribute = class(TCustomAttribute);

  { one of these texts, a comma between them }
  VOneOfAttribute = class(TCustomAttribute)
  strict private
    FChoices: string;
  public
    constructor Create(const AChoices: string);
    property Choices: string read FChoices;
  end;

  { the column of a table's row (ARoutes.Table) when it is not the field's name with _ between its words }
  VColumnAttribute = class(TCustomAttribute)
  strict private
    FColumn: string;
  public
    constructor Create(const AColumn: string);
    property Column: string read FColumn;
  end;

  { what is wrong with one field: its path (Lines[2].Quantity), the rule it breaks and a sentence for a person }
  TInputFault = record
    Field, Rule, Text: string;
  end;
  TInputFaults = TArray<TInputFault>;

{ The faults of AJson as the record AType; none: it can be read into the record. AJson is made ready on the way:
  keys that differ from the fields' names in case only take the fields' names, and nulls are taken out (a null is
  a field left at its default). ARefuseUnknown: a key no field has is a fault too. }
function CheckInput(AJson: TJsonObject; AType: PTypeInfo; ARefuseUnknown: Boolean = False): TInputFaults;

{ The values of an address after the ? (name=value) as the JSON of the record AType, for CheckInput to look at: a name no
  field has is left out; a text that is not of its field's type stays one, and is then a fault. The caller's to free. }
function QueryInput(AValues: TStrings; AType: PTypeInfo): TJsonObject;

{ the first field of AType an address cannot carry (a record, an array); '' when it can all }
function UnfitQueryField(AType: PTypeInfo): string;

{ the faults as one text: "Memo: at most 200 characters; Lines[0].Quantity: required" }
function FaultsText(const AFaults: TInputFaults): string;

{ The fields of the record AType, for a form or a document to be made of: name, type (text, integer, number, boolean,
  date, choice, object, array), the rules they have (required, min, max, minLength, maxLength, pattern, email, choices),
  "secret" when the name says so, and what an object ("fields") or an array ("items") holds. }
procedure DescribeFields(AType: PTypeInfo; AFields: TJsonArray);

{ The name of a type for a person and a document. The compiler gives a generic one as a code (TPage$1$MGS6C...): it is
  called by the record it holds, TPage<TOrder> as TOrderPage; an array is TArray<TOrder> }
function TypeTitle(AType: PTypeInfo): string;

{ the path of the first field of AType that JSON cannot carry (a class, a pointer, a method ...); '' when all can }
function UnfitField(AType: PTypeInfo): string;

implementation

{$REGION 'uses'}
uses
  System.Rtti,
  System.DateUtils,
  System.RegularExpressions,
  System.JsonMapper,
  Server.Secrets;
{$ENDREGION}

const
  TextKinds = [tkString, tkUString, tkLString, tkWString];
  NumberTypes = [jdtInt, jdtLong, jdtULong, jdtFloat];
  EmailPattern = '^[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}$';

constructor VMinAttribute.Create(const ALimit: Double);
begin
  inherited Create;
  FLimit := ALimit;
end;

constructor VMaxAttribute.Create(const ALimit: Double);
begin
  inherited Create;
  FLimit := ALimit;
end;

constructor VMinLengthAttribute.Create(ALimit: Integer);
begin
  inherited Create;
  FLimit := ALimit;
end;

constructor VMaxLengthAttribute.Create(ALimit: Integer);
begin
  inherited Create;
  FLimit := ALimit;
end;

constructor VPatternAttribute.Create(const APattern: string);
begin
  inherited Create;
  FPattern := APattern;
end;

constructor VOneOfAttribute.Create(const AChoices: string);
begin
  inherited Create;
  FChoices := AChoices;
end;

constructor VColumnAttribute.Create(const AColumn: string);
begin
  inherited Create;
  FColumn := AColumn;
end;

function IsBooleanType(AType: PTypeInfo): Boolean;
begin
  Result := AType = TypeInfo(Boolean);
end;

function IsDateType(AType: PTypeInfo): Boolean;
begin
  Result := (AType = TypeInfo(TDateTime)) or (AType = TypeInfo(TDate)) or (AType = TypeInfo(TTime));
end;

{ a date or a time without a zone is the server's local one: the mapper would read it as UTC and move it (a plain
  2026-12-23 became nine in the morning in Korea) }
function WithZone(const AText: string): string;
begin
  Result := AText;
  var TimeStart := Pos('T', AText);
  var HasZone := (TimeStart > 0) and (AText.IndexOfAny(['Z', 'z', '+', '-'], TimeStart) >= 0);
  var FaceValue: TDateTime;
  if (AText <> '') and not HasZone and TryISO8601ToDate(AText, FaceValue, True) then
    Result := DateToISO8601(FaceValue, False);
end;

type
  TInputCheck = class
  strict private
    FContext: TRttiContext;
    FRefuseUnknown: Boolean;
    procedure Add(const AField, ARule, AText: string);
    procedure CheckArray(const APath: string; AType: TRttiType; AItems: TJsonArray);
    procedure CheckRules(const APath: string; AField: TRttiField; const AValue: TJsonDataValueHelper);
    { False: the value is not of the type, its rules are not looked at }
    function CheckType(const APath: string; AType: TRttiType; const AValue: TJsonDataValueHelper): Boolean;
    function CheckInteger(const APath: string; AType: TRttiType; const AValue: TJsonDataValueHelper): Boolean;
    function CheckNumber(const APath: string; AType: TRttiType; const AValue: TJsonDataValueHelper): Boolean;
  public
    Faults: TInputFaults;
    constructor Create(ARefuseUnknown: Boolean);
    destructor Destroy; override;
    procedure CheckObject(const APath: string; AType: PTypeInfo; AJson: TJsonObject);
  end;

{ the key AJson holds the field under: AKey itself, or one that differs in case only, given AKey's name }
procedure TakeKeyName(AJson: TJsonObject; const AKey: string);
begin
  if AJson.Contains(AKey) then
    Exit;

  for var I := 0 to AJson.Count - 1 do
  begin
    var Found := AJson.Names[I];
    if not SameText(Found, AKey) then
      Continue;

    case AJson.Types[Found] of
      jdtArray:
        AJson.A[AKey] := AJson.ExtractArray(Found);
      jdtObject:
        if AJson.IsNull(Found) then
          AJson.Remove(Found)
        else
          AJson.O[AKey] := AJson.ExtractObject(Found);
    else
      AJson.Values[AKey] := AJson.Values[Found];
      AJson.Remove(Found);
    end;
    Exit;
  end;
end;

constructor TInputCheck.Create(ARefuseUnknown: Boolean);
begin
  inherited Create;
  FRefuseUnknown := ARefuseUnknown;
  FContext := TRttiContext.Create;
end;

destructor TInputCheck.Destroy;
begin
  FContext.Free;
  inherited Destroy;
end;

procedure TInputCheck.Add(const AField, ARule, AText: string);
begin
  var Fault: TInputFault;
  Fault.Field := AField;
  Fault.Rule := ARule;
  Fault.Text := AText;
  Faults := Faults + [Fault];
end;

procedure TInputCheck.CheckObject(const APath: string; AType: PTypeInfo; AJson: TJsonObject);
begin
  var Prefix := if APath = '' then '' else APath + '.';
  var Known: TArray<string> := nil;

  for var Field in FContext.GetType(AType).GetFields do
  begin
    var Key := Field.Name;
    var Required := False;
    var Ignored := False;
    for var Attribute in Field.GetAttributes do
      if Attribute is JsonNameAttribute then
        Key := JsonNameAttribute(Attribute).Name
      else if (Attribute is VRequiredAttribute) or (Attribute is JsonRequiredAttribute) then
        Required := True
      else if Attribute is JsonIgnoreAttribute then
        Ignored := True;
    if Ignored then
      Continue;

    Known := Known + [Key];
    TakeKeyName(AJson, Key);
    if AJson.Contains(Key) and AJson.IsNull(Key) then
      AJson.Remove(Key);

    if not AJson.Contains(Key) then
    begin
      if Required then
        Add(Prefix + Key, 'required', 'required');
      Continue;
    end;

    if IsDateType(Field.FieldType.Handle) and (AJson.Types[Key] = jdtString) then
      AJson.S[Key] := WithZone(AJson.S[Key]);
    var Value := AJson.Values[Key];
    if not CheckType(Prefix + Key, Field.FieldType, Value) then
      Continue;

    if Required and (Field.FieldType.TypeKind in TextKinds) and (Trim(Value.Value) = '') then
      Add(Prefix + Key, 'required', 'required')
    else
      CheckRules(Prefix + Key, Field, Value);
  end;

  if not FRefuseUnknown then
    Exit;

  for var I := 0 to AJson.Count - 1 do
  begin
    var IsKnown := False;
    for var Key in Known do
      IsKnown := IsKnown or (Key = AJson.Names[I]);
    if not IsKnown then
      Add(Prefix + AJson.Names[I], 'unknown', 'unknown key');
  end;
end;

procedure TInputCheck.CheckArray(const APath: string; AType: TRttiType; AItems: TJsonArray);
begin
  var ItemType := FContext.GetType(GetTypeData(AType.Handle)^.ElType2);
  for var I := 0 to AItems.Count - 1 do
  begin
    if IsDateType(ItemType.Handle) and (AItems.Types[I] = jdtString) then
      AItems.S[I] := WithZone(AItems.S[I]);
    CheckType($'{APath}[{I}]', ItemType, AItems.Values[I]);
  end;
end;

function TInputCheck.CheckInteger(const APath: string; AType: TRttiType; const AValue: TJsonDataValueHelper): Boolean;
begin
  Result := False;
  if not (AValue.Typ in NumberTypes) or ((AValue.Typ = jdtFloat) and (Frac(AValue.FloatValue) <> 0)) then
  begin
    Add(APath, 'type', 'must be a whole number');
    Exit;
  end;

  { a whole number written 1e3 or beyond 64 bits comes as a float }
  var Fits := (AValue.Typ in [jdtInt, jdtLong]) or
    ((AValue.Typ = jdtFloat) and (Abs(AValue.FloatValue) < 9.0e18));
  if Fits and (AType.TypeKind = tkInteger) then
  begin
    var Number := AValue.LongValue;
    case (AType as TRttiOrdinalType).OrdType of
      otSByte: Fits := (Number >= Low(ShortInt)) and (Number <= High(ShortInt));
      otUByte: Fits := (Number >= 0) and (Number <= High(Byte));
      otSWord: Fits := (Number >= Low(SmallInt)) and (Number <= High(SmallInt));
      otUWord: Fits := (Number >= 0) and (Number <= High(Word));
      otULong: Fits := (Number >= 0) and (Number <= High(Cardinal));
    else
      Fits := (Number >= Low(Integer)) and (Number <= High(Integer));
    end;
  end;

  if not Fits then
    Add(APath, 'range', 'is out of range');
  Result := Fits;
end;

function TInputCheck.CheckNumber(const APath: string; AType: TRttiType; const AValue: TJsonDataValueHelper): Boolean;
begin
  if IsDateType(AType.Handle) then
  begin
    var Moment: TDateTime;
    Result := (AValue.Typ = jdtString) and ((AValue.Value = '') or TryISO8601ToDate(AValue.Value, Moment, False));
    if not Result then
      Add(APath, 'type', 'must be an ISO 8601 date (2026-12-31 or 2026-12-31T09:00:00)');
    Exit;
  end;

  Result := AValue.Typ in NumberTypes;
  if not Result then
    Add(APath, 'type', 'must be a number');
end;

function TInputCheck.CheckType(const APath: string; AType: TRttiType; const AValue: TJsonDataValueHelper): Boolean;
begin
  Result := False;
  case AType.TypeKind of
    tkInteger, tkInt64:
      Result := CheckInteger(APath, AType, AValue);
    tkFloat:
      Result := CheckNumber(APath, AType, AValue);
    tkEnumeration, tkBool:
      if IsBooleanType(AType.Handle) then
      begin
        Result := AValue.Typ = jdtBool;
        if not Result then
          Add(APath, 'type', 'must be true or false');
      end
      else
      begin
        Result := (AValue.Typ = jdtString) and (GetEnumValue(AType.Handle, AValue.Value) >= 0);
        if not Result then
        begin
          var Names := '';
          for var I := 0 to GetEnumNameCount(AType.Handle) - 1 do
            Names := Names + (if Names = '' then '' else ', ') + GetEnumName(AType.Handle, I);
          Add(APath, 'type', 'must be one of ' + Names);
        end;
      end;
    tkRecord:
      begin
        Result := (AValue.Typ = jdtObject) and not AValue.IsNull;
        if Result then
          CheckObject(APath, AType.Handle, AValue.ObjectValue)
        else
          Add(APath, 'type', 'must be an object');
      end;
    tkDynArray:
      begin
        Result := AValue.Typ = jdtArray;
        if Result then
          CheckArray(APath, AType, AValue.ArrayValue)
        else
          Add(APath, 'type', 'must be an array');
      end;
  else
    Result := AValue.Typ = jdtString;
    if not Result then
      Add(APath, 'type', 'must be a text');
  end;
end;

procedure TInputCheck.CheckRules(const APath: string; AField: TRttiField; const AValue: TJsonDataValueHelper);
begin
  var IsText := AField.FieldType.TypeKind in TextKinds;
  var IsNumber := AValue.Typ in NumberTypes;
  var Text := if IsText then AValue.Value else '';

  for var Attribute in AField.GetAttributes do
    if (Attribute is VMinAttribute) and IsNumber then
    begin
      if AValue.FloatValue < VMinAttribute(Attribute).Limit then
        Add(APath, 'min', Format('at least %g', [VMinAttribute(Attribute).Limit], TFormatSettings.Invariant));
    end
    else if (Attribute is VMaxAttribute) and IsNumber then
    begin
      if AValue.FloatValue > VMaxAttribute(Attribute).Limit then
        Add(APath, 'max', Format('at most %g', [VMaxAttribute(Attribute).Limit], TFormatSettings.Invariant));
    end
    else if (Attribute is VMinLengthAttribute) and IsText then
    begin
      if Length(Text) < VMinLengthAttribute(Attribute).Limit then
        Add(APath, 'minLength', Format('at least %d characters', [VMinLengthAttribute(Attribute).Limit]));
    end
    else if (Attribute is VMaxLengthAttribute) and IsText then
    begin
      if Length(Text) > VMaxLengthAttribute(Attribute).Limit then
        Add(APath, 'maxLength', Format('at most %d characters', [VMaxLengthAttribute(Attribute).Limit]));
    end
    else if (Attribute is VPatternAttribute) and (Text <> '') then
    begin
      if not TRegEx.IsMatch(Text, VPatternAttribute(Attribute).Pattern) then
        Add(APath, 'pattern', 'has the wrong form');
    end
    else if (Attribute is VEmailAttribute) and (Text <> '') then
    begin
      if not TRegEx.IsMatch(Text, EmailPattern) then
        Add(APath, 'email', 'must be an e-mail address');
    end
    else if (Attribute is VOneOfAttribute) and (Text <> '') then
    begin
      var IsChoice := False;
      for var Choice in VOneOfAttribute(Attribute).Choices.Split([',']) do
        IsChoice := IsChoice or (Trim(Choice) = Text);
      if not IsChoice then
        Add(APath, 'oneOf', 'must be one of ' + VOneOfAttribute(Attribute).Choices);
    end;
end;

function CheckInput(AJson: TJsonObject; AType: PTypeInfo; ARefuseUnknown: Boolean): TInputFaults;
begin
  var Check := autofree TInputCheck.Create(ARefuseUnknown);
  Check.CheckObject('', AType, AJson);
  Result := Check.Faults;
end;

{ False: JSON leaves the field out }
function FindKey(AField: TRttiField; out AKey: string): Boolean;
begin
  AKey := AField.Name;
  Result := True;
  for var Attribute in AField.GetAttributes do
    if Attribute is JsonNameAttribute then
      AKey := JsonNameAttribute(Attribute).Name
    else if Attribute is JsonIgnoreAttribute then
      Result := False;
end;

function QueryInput(AValues: TStrings; AType: PTypeInfo): TJsonObject;
begin
  Result := TJsonObject.Create;
  var Context := TRttiContext.Create;
  for var Field in Context.GetType(AType).GetFields do
  begin
    var Key: string;
    if not FindKey(Field, Key) then
      Continue;
    var Place := AValues.IndexOfName(Key);
    if Place < 0 then
      Continue;

    var Text := AValues.ValueFromIndex[Place];
    var Kind := Field.FieldType.TypeKind;
    { ?from= says nothing of a number or a date }
    if (Text = '') and not (Kind in TextKinds) then
      Continue;
    var Whole: Int64;
    var Number: Double;
    if (Kind in [tkInteger, tkInt64]) and TryStrToInt64(Text, Whole) then
      Result.L[Key] := Whole
    else if (Kind = tkFloat) and not IsDateType(Field.FieldType.Handle) and
      TryStrToFloat(Text, Number, TFormatSettings.Invariant) then
      Result.F[Key] := Number
    else if IsBooleanType(Field.FieldType.Handle) and (SameText(Text, 'true') or SameText(Text, 'false')) then
      Result.B[Key] := SameText(Text, 'true')
    else
      Result.S[Key] := Text;
  end;
end;

function UnfitQueryField(AType: PTypeInfo): string;
begin
  Result := UnfitField(AType);
  if Result <> '' then
    Exit;
  var Context := TRttiContext.Create;
  for var Field in Context.GetType(AType).GetFields do
  begin
    var Key: string;
    if FindKey(Field, Key) and (Field.FieldType.TypeKind in [tkRecord, tkDynArray]) then
      Exit(Field.Name);
  end;
end;

function FaultsText(const AFaults: TInputFaults): string;
begin
  Result := '';
  for var Fault in AFaults do
    Result := Result + (if Result = '' then '' else '; ') + Fault.Field + ': ' + Fault.Text;
end;

type
  TShapeWriter = class
  strict private
    FContext: TRttiContext;
    { the records on the way down: a record may hold an array of itself }
    FOpen: TArray<PTypeInfo>;
    procedure WriteRules(AField: TRttiField; AEntry: TJsonObject);
    procedure WriteType(AType: PTypeInfo; AEntry: TJsonObject);
  public
    constructor Create;
    destructor Destroy; override;
    procedure WriteFields(AType: PTypeInfo; AFields: TJsonArray);
  end;

constructor TShapeWriter.Create;
begin
  inherited Create;
  FContext := TRttiContext.Create;
end;

destructor TShapeWriter.Destroy;
begin
  FContext.Free;
  inherited Destroy;
end;

procedure TShapeWriter.WriteType(AType: PTypeInfo; AEntry: TJsonObject);
begin
  if IsDateType(AType) then
    AEntry.S['type'] := 'date'
  else if IsBooleanType(AType) then
    AEntry.S['type'] := 'boolean'
  else
    case AType^.Kind of
      tkInteger, tkInt64:
        AEntry.S['type'] := 'integer';
      tkFloat:
        AEntry.S['type'] := 'number';
      tkEnumeration:
        begin
          AEntry.S['type'] := 'choice';
          for var I := 0 to GetEnumNameCount(AType) - 1 do
            AEntry.A['choices'].Add(GetEnumName(AType, I));
        end;
      tkRecord:
        begin
          AEntry.S['type'] := 'object';
          WriteFields(AType, AEntry.A['fields']);
        end;
      tkDynArray:
        begin
          AEntry.S['type'] := 'array';
          WriteType(GetTypeData(AType)^.ElType2, AEntry.O['items']);
        end;
    else
      AEntry.S['type'] := 'text';
    end;
end;

procedure TShapeWriter.WriteRules(AField: TRttiField; AEntry: TJsonObject);
begin
  for var Attribute in AField.GetAttributes do
    if (Attribute is VRequiredAttribute) or (Attribute is JsonRequiredAttribute) then
      AEntry.B['required'] := True
    else if Attribute is VMinAttribute then
      AEntry.F['min'] := VMinAttribute(Attribute).Limit
    else if Attribute is VMaxAttribute then
      AEntry.F['max'] := VMaxAttribute(Attribute).Limit
    else if Attribute is VMinLengthAttribute then
      AEntry.I['minLength'] := VMinLengthAttribute(Attribute).Limit
    else if Attribute is VMaxLengthAttribute then
      AEntry.I['maxLength'] := VMaxLengthAttribute(Attribute).Limit
    else if Attribute is VPatternAttribute then
      AEntry.S['pattern'] := VPatternAttribute(Attribute).Pattern
    else if Attribute is VEmailAttribute then
      AEntry.B['email'] := True
    else if Attribute is VOneOfAttribute then
      for var Choice in VOneOfAttribute(Attribute).Choices.Split([',']) do
        AEntry.A['choices'].Add(Trim(Choice));
end;

procedure TShapeWriter.WriteFields(AType: PTypeInfo; AFields: TJsonArray);
begin
  for var Outer in FOpen do
    if Outer = AType then
      Exit;

  FOpen := FOpen + [AType];
  for var Field in FContext.GetType(AType).GetFields do
  begin
    var Key := Field.Name;
    var Ignored := False;
    for var Attribute in Field.GetAttributes do
      if Attribute is JsonNameAttribute then
        Key := JsonNameAttribute(Attribute).Name
      else if Attribute is JsonIgnoreAttribute then
        Ignored := True;
    if Ignored then
      Continue;

    var Entry := AFields.AddObject;
    Entry.S['name'] := Key;
    WriteType(Field.FieldType.Handle, Entry);
    WriteRules(Field, Entry);
    if (Entry.S['type'] = 'text') and IsSecretName(Key) then
      Entry.B['secret'] := True;
  end;
  SetLength(FOpen, Length(FOpen) - 1);
end;

procedure DescribeFields(AType: PTypeInfo; AFields: TJsonArray);
begin
  var Writer := autofree TShapeWriter.Create;
  Writer.WriteFields(AType, AFields);
end;

function TypeTitle(AType: PTypeInfo): string;
begin
  if AType^.Kind = tkDynArray then
    Exit('TArray<' + TypeTitle(GetTypeData(AType)^.ElType2) + '>');
  Result := string(AType^.Name);
  var Code := Result.IndexOfAny(['$', '<']);
  if Code < 0 then
    Exit;

  Result := Result.Substring(0, Code);
  if AType^.Kind <> tkRecord then
    Exit;
  var Context := TRttiContext.Create;
  for var Field in Context.GetType(AType).GetFields do
  begin
    var Held := Field.FieldType.Handle;
    if Held^.Kind = tkDynArray then
      Held := GetTypeData(Held)^.ElType2;
    if Held^.Kind = tkRecord then
      Exit(TypeTitle(Held) + (if Result.StartsWith('T') then Result.Substring(1) else Result));
  end;
end;

function UnfitField(AType: PTypeInfo): string;
var
  Context: TRttiContext;
  { the records on the way down: a record may hold an array of itself }
  Seen: TArray<PTypeInfo>;

  function FindIn(ACurrent: PTypeInfo; const APath: string): string;
  begin
    Result := '';
    case ACurrent^.Kind of
      tkInteger, tkInt64, tkFloat, tkEnumeration, tkBool, tkString, tkUString, tkLString, tkWString:
        ;
      tkDynArray:
        begin
          var ItemType := GetTypeData(ACurrent)^.ElType2;
          { the mapper leaves an array in an array out }
          Result := if ItemType^.Kind = tkDynArray then APath + '[]' else FindIn(ItemType, APath + '[]');
        end;
      tkRecord:
        begin
          for var Known in Seen do
            if Known = ACurrent then
              Exit;
          Seen := Seen + [ACurrent];

          for var Field in Context.GetType(ACurrent).GetFields do
          begin
            var Ignored := False;
            for var Attribute in Field.GetAttributes do
              Ignored := Ignored or (Attribute is JsonIgnoreAttribute);
            if Ignored then
              Continue;

            Result := FindIn(Field.FieldType.Handle, if APath = '' then Field.Name else APath + '.' + Field.Name);
            if Result <> '' then
              Exit;
          end;
        end;
    else
      Result := if APath = '' then string(ACurrent^.Name) else APath;
    end;
  end;

begin
  Seen := nil;
  Context := TRttiContext.Create;
  try
    Result := FindIn(AType, '');
  finally
    Context.Free;
  end;
end;

end.
