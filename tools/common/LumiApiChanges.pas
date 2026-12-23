unit LumiApiChanges;

{ What a new OpenAPI document of a service breaks for those who call it by the old one: an address that is gone, a type
  that changed, a field that must be given now, a limit that is narrower, a role that is asked for now. What is only
  added breaks nobody and is not told. }

interface

uses
  System.Json;

type
  TApiChange = record
    { GET /orders/:id and where in it }
    Place, Text: string;
  end;

function BreakingChanges(AOld, ANew: TJsonObject): TArray<TApiChange>;

implementation

uses
  SysUtils;

const
  Methods: array of string = ('get', 'post', 'put', 'patch', 'delete');
  JsonType = 'application/json';

type
  TDirection = (dirIn, dirOut);

  TComparison = class
  strict private
    FNew, FOld: TJsonObject;
    { the schemas on the way down, old, new and direction: a record may hold an array of itself }
    FOpen: TArray<string>;
    procedure Add(const APlace, AText: string);
    procedure CompareAccess(const APlace: string; AOld, ANew: TJsonObject);
    procedure CompareFields(const APlace: string; AOld, ANew: TJsonObject; ADirection: TDirection);
    procedure CompareLimits(const APlace: string; AOld, ANew: TJsonObject);
    procedure CompareOperation(const APlace: string; AOld, ANew: TJsonObject);
    procedure CompareParameters(const APlace: string; AOld, ANew: TJsonObject);
    procedure CompareSchema(const APlace: string; AOld, ANew: TJsonObject; ADirection: TDirection);
  public
    Changes: TArray<TApiChange>;
    constructor Create(AOld, ANew: TJsonObject);
    procedure Compare;
  end;

{ the object AName of AParent; nil when there is none (O[] would make one) }
function Child(AParent: TJsonObject; const AName: string): TJsonObject;
begin
  Result := nil;
  if (AParent <> nil) and (AParent.Types[AName] = jdtObject) then
    Result := AParent.O[AName];
end;

function Items(AParent: TJsonObject; const AName: string): TJsonArray;
begin
  Result := nil;
  if (AParent <> nil) and (AParent.Types[AName] = jdtArray) then
    Result := AParent.A[AName];
end;

function HasText(AItems: TJsonArray; const AText: string): Boolean;
begin
  Result := False;
  if AItems <> nil then
    for var I := 0 to AItems.Count - 1 do
      if AItems.S[I] = AText then
        Exit(True);
end;

{ #/components/schemas/TOrder to its schema; the others as they are }
function Resolve(ADocument, ASchema: TJsonObject): TJsonObject;
begin
  Result := ASchema;
  if (ASchema <> nil) and ASchema.Contains('$ref') then
    Result := Child(Child(Child(ADocument, 'components'), 'schemas'),
      ASchema.S['$ref'].Substring(ASchema.S['$ref'].LastIndexOf('/') + 1));
end;

{ TOrder, int64, date-time ... }
function TypeText(ASchema: TJsonObject): string;
begin
  if ASchema = nil then
    Exit('nothing');
  if ASchema.S['type'] = 'object' then
    Exit('object');
  Result := ASchema.S['type'];
  { an e-mail address is a rule of a text, not another type }
  if ASchema.Contains('format') and (ASchema.S['format'] <> 'email') then
    Result := Result + ' ' + ASchema.S['format'];
  if ASchema.S['x-lumi-type'] = 'Currency' then
    Result := Result + ' currency';
end;

constructor TComparison.Create(AOld, ANew: TJsonObject);
begin
  inherited Create;
  FOld := AOld;
  FNew := ANew;
end;

procedure TComparison.Add(const APlace, AText: string);
begin
  var Change: TApiChange;
  Change.Place := APlace;
  Change.Text := AText;
  Changes := Changes + [Change];
end;

procedure TComparison.CompareLimits(const APlace: string; AOld, ANew: TJsonObject);

  procedure CompareLimit(const AName: string; AIsUpper: Boolean);
  begin
    if not ANew.Contains(AName) then
      Exit;
    var IsNarrower := not AOld.Contains(AName) or
      (if AIsUpper then ANew.F[AName] < AOld.F[AName] else ANew.F[AName] > AOld.F[AName]);
    if IsNarrower then
      Add(APlace, Format('%s is %s now, was %s', [AName, ANew.S[AName],
        if AOld.Contains(AName) then AOld.S[AName] else 'without a limit']));
  end;

begin
  CompareLimit('minimum', False);
  CompareLimit('maximum', True);
  CompareLimit('minLength', False);
  CompareLimit('maxLength', True);
  if ANew.Contains('pattern') and (ANew.S['pattern'] <> AOld.S['pattern']) then
    Add(APlace, 'must match ' + ANew.S['pattern'] + ' now');
  if (ANew.S['format'] = 'email') and (AOld.S['format'] <> 'email') then
    Add(APlace, 'must be an e-mail address now');

  var NewChoices := Items(ANew, 'enum');
  var OldChoices := Items(AOld, 'enum');
  if (NewChoices <> nil) and (OldChoices = nil) then
    Add(APlace, 'takes only certain texts now')
  else if NewChoices <> nil then
    for var I := 0 to OldChoices.Count - 1 do
      if not HasText(NewChoices, OldChoices.S[I]) then
        Add(APlace, Format('does not take "%s" any more', [OldChoices.S[I]]));
end;

procedure TComparison.CompareFields(const APlace: string; AOld, ANew: TJsonObject; ADirection: TDirection);
begin
  var OldFields := Child(AOld, 'properties');
  var NewFields := Child(ANew, 'properties');
  if OldFields <> nil then
    for var I := 0 to OldFields.Count - 1 do
    begin
      var Name := OldFields.Names[I];
      var Place := APlace + '.' + Name;
      if Child(NewFields, Name) = nil then
        Add(Place, if ADirection = dirIn then 'is not taken any more' else 'is not answered any more')
      else
        CompareSchema(Place, OldFields.O[Name], NewFields.O[Name], ADirection);
    end;

  if ADirection = dirIn then
  begin
    var Needed := Items(ANew, 'required');
    if Needed <> nil then
      for var I := 0 to Needed.Count - 1 do
        if not HasText(Items(AOld, 'required'), Needed.S[I]) then
          Add(APlace + '.' + Needed.S[I], 'must be given now');
  end;
end;

procedure TComparison.CompareSchema(const APlace: string; AOld, ANew: TJsonObject; ADirection: TDirection);
begin
  var Key := '';
  if (AOld <> nil) and (ANew <> nil) and AOld.Contains('$ref') then
  begin
    Key := AOld.S['$ref'] + ' ' + ANew.S['$ref'] + ' ' + IntToStr(Ord(ADirection));
    for var Outer in FOpen do
      if Outer = Key then
        Exit;
    FOpen := FOpen + [Key];
  end;

  var OldType := Resolve(FOld, AOld);
  var NewType := Resolve(FNew, ANew);
  if TypeText(OldType) <> TypeText(NewType) then
    Add(APlace, Format('is %s now, was %s', [TypeText(NewType), TypeText(OldType)]))
  else if OldType <> nil then
    if OldType.S['type'] = 'object' then
      CompareFields(APlace, OldType, NewType, ADirection)
    else if OldType.S['type'] = 'array' then
      CompareSchema(APlace + '[]', Child(OldType, 'items'), Child(NewType, 'items'), ADirection)
    else if ADirection = dirIn then
      CompareLimits(APlace, OldType, NewType);

  if Key <> '' then
    SetLength(FOpen, Length(FOpen) - 1);
end;

function FindParameter(AOperation: TJsonObject; const AName, AKind: string): TJsonObject;
begin
  Result := nil;
  var All := Items(AOperation, 'parameters');
  if All <> nil then
    for var I := 0 to All.Count - 1 do
      if SameText(All.O[I].S['name'], AName) and (All.O[I].S['in'] = AKind) then
        Exit(All.O[I]);
end;

procedure TComparison.CompareParameters(const APlace: string; AOld, ANew: TJsonObject);
begin
  var Before := Items(AOld, 'parameters');
  if Before <> nil then
    for var I := 0 to Before.Count - 1 do
    begin
      { those of the path are the address: compared with it }
      var Parameter := Before.O[I];
      if Parameter.S['in'] <> 'query' then
        Continue;
      var Place := APlace + ' ?' + Parameter.S['name'];
      var Now := FindParameter(ANew, Parameter.S['name'], 'query');
      if Now = nil then
        Add(Place, 'is not taken any more')
      else
        CompareSchema(Place, Child(Parameter, 'schema'), Child(Now, 'schema'), dirIn);
    end;

  var After := Items(ANew, 'parameters');
  if After <> nil then
    for var I := 0 to After.Count - 1 do
      if (After.O[I].S['in'] = 'query') and After.O[I].B['required'] then
      begin
        var Old := FindParameter(AOld, After.O[I].S['name'], 'query');
        if (Old = nil) or not Old.B['required'] then
          Add(APlace + ' ?' + After.O[I].S['name'], 'must be given now');
      end;
end;

function IsOpen(AOperation: TJsonObject): Boolean;
begin
  var Security := Items(AOperation, 'security');
  Result := (Security <> nil) and (Security.Count = 0);
end;

{ AAsked (sales|manager) lets in everyone AKnown let in }
function IsWithin(const AKnown, AAsked: string): Boolean;
begin
  Result := True;
  for var Role in AKnown.Split(['|']) do
    Result := Result and ('|' + AAsked + '|').Contains('|' + Role + '|');
end;

procedure TComparison.CompareAccess(const APlace: string; AOld, ANew: TJsonObject);
begin
  if IsOpen(AOld) and not IsOpen(ANew) then
    Add(APlace, 'needs a token now');
  var Asked := Items(ANew, 'x-lumi-roles');
  if Asked = nil then
    Exit;
  var Known := Items(AOld, 'x-lumi-roles');
  for var I := 0 to Asked.Count - 1 do
  begin
    var WasAsked := False;
    if Known <> nil then
      for var J := 0 to Known.Count - 1 do
        WasAsked := WasAsked or IsWithin(Known.S[J], Asked.S[I]);
    if not WasAsked then
      Add(APlace, 'needs the role ' + Asked.S[I].Replace('|', ' or ') + ' now');
  end;
end;

{ the answer that is not an error: its status and what it holds; nil: no body }
function AnswerOf(AOperation: TJsonObject; out AStatus: string): TJsonObject;
begin
  AStatus := '';
  Result := nil;
  var Answers := Child(AOperation, 'responses');
  if Answers <> nil then
    for var I := 0 to Answers.Count - 1 do
      if Answers.Names[I].StartsWith('2') then
      begin
        AStatus := Answers.Names[I];
        Exit(Child(Child(Child(Answers.O[AStatus], 'content'), JsonType), 'schema'));
      end;
end;

procedure TComparison.CompareOperation(const APlace: string; AOld, ANew: TJsonObject);
begin
  CompareAccess(APlace, AOld, ANew);
  CompareParameters(APlace, AOld, ANew);

  var OldBody := Child(Child(Child(Child(AOld, 'requestBody'), 'content'), JsonType), 'schema');
  var NewBody := Child(Child(Child(Child(ANew, 'requestBody'), 'content'), JsonType), 'schema');
  if (OldBody <> nil) or (NewBody <> nil) then
    CompareSchema(APlace + ' input', OldBody, NewBody, dirIn);

  var OldStatus, NewStatus: string;
  var OldAnswer := AnswerOf(AOld, OldStatus);
  var NewAnswer := AnswerOf(ANew, NewStatus);
  if OldStatus <> NewStatus then
    Add(APlace, Format('answers %s now, was %s', [NewStatus, OldStatus]));
  if OldAnswer <> nil then
    CompareSchema(APlace + ' answer', OldAnswer, NewAnswer, dirOut);
end;

{ the address without the names of its values: /orders/:id and /orders/:orderId are the same to a caller }
function ShapeOf(const AAddress: string): string;
begin
  Result := '';
  for var Part in AAddress.Split(['/']) do
    Result := Result + '/' + (if Part.StartsWith('{') then '{}' else Part);
end;

procedure TComparison.Compare;
begin
  var OldPaths := Child(FOld, 'paths');
  var NewPaths := Child(FNew, 'paths');
  if OldPaths = nil then
    Exit;
  for var I := 0 to OldPaths.Count - 1 do
  begin
    var Address := OldPaths.Names[I];
    var Now: TJsonObject := nil;
    if NewPaths <> nil then
      for var J := 0 to NewPaths.Count - 1 do
        if ShapeOf(NewPaths.Names[J]) = ShapeOf(Address) then
          Now := NewPaths.O[NewPaths.Names[J]];

    for var Method in Methods do
    begin
      var Before := Child(OldPaths.O[Address], Method);
      if Before = nil then
        Continue;
      var Place := UpperCase(Method) + ' ' + Address;
      var After := Child(Now, Method);
      if After = nil then
        Add(Place, 'is gone')
      else
        CompareOperation(Place, Before, After);
    end;
  end;
end;

function BreakingChanges(AOld, ANew: TJsonObject): TArray<TApiChange>;
begin
  var Comparison := TComparison.Create(AOld, ANew);
  try
    Comparison.Compare;
    Result := Comparison.Changes;
  finally
    Comparison.Free;
  end;
end;

end.
