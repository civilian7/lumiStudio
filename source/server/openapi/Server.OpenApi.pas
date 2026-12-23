unit Server.OpenApi;

{ The OpenAPI 3.1 document of the routes. All of it comes from what the routes were registered with: the records give
  the schemas and the rules of their fields the limits, the roles say who may call, Describe says what for.

  A route has no name of its own, so an operation is called by its method and its address: GET /orders/:id is
  GetOrdersById. The value of a :name in an address has the type of the field of that name in the route's records, in its
  answer first; a text when there is none. x-lumi-type keeps what JSON does not tell apart (Currency, TDate). }

interface

{$REGION 'uses'}
uses
  System.Json,
  Server.Pipeline;
{$ENDREGION}

type
  TOpenApi = class
  public
    { the caller's to free }
    class function Document(APipeline: TServicePipeline; const ATitle, AVersion: string): TJsonObject; static;
    { as text, for TServicePipeline to serve }
    class function Text(APipeline: TServicePipeline; const ATitle, AVersion: string): string; static;
  end;

implementation

{$REGION 'uses'}
uses
  System.SysUtils,
  System.TypInfo,
  System.Rtti,
  System.Generics.Collections,
  System.JsonMapper,
  Server.Contract,
  Server.Validation;
{$ENDREGION}

const
  ProblemSchema = 'Problem';
  SchemaPlace = '#/components/schemas/';

type
  TOpenApiWriter = class
  strict private
    FContext: TRttiContext;
    { the names the types have in the document }
    FNames: TDictionary<PTypeInfo, string>;
    FOperations: TDictionary<string, Boolean>;
    FSchemas: TJsonObject;
    FService: string;
    procedure AddProblem;
    procedure WriteAnswer(ARoute: TPipelineRoute; AAnswers: TJsonObject);
    procedure WriteOperation(ARoute: TPipelineRoute; AOperation: TJsonObject);
    procedure WriteParameters(ARoute: TPipelineRoute; AParameters: TJsonArray);
    procedure WriteRules(AField: TRttiField; ASchema: TJsonObject; out ARequired: Boolean);
    procedure WriteType(AType: PTypeInfo; ASchema: TJsonObject);
    { the name of the record's schema, which is made at the first use }
    function SchemaOf(AType: PTypeInfo): string;
    procedure WriteRecord(AType: PTypeInfo; ASchema: TJsonObject);
    { the field of the record (or of an array's) with this name in JSON; nil: none }
    function FindField(AType: PTypeInfo; const AName: string): TRttiField;
  public
    constructor Create;
    destructor Destroy; override;
    procedure Write(APipeline: TServicePipeline; ADocument: TJsonObject);
  end;

function JsonKey(AField: TRttiField; out AKey: string): Boolean;
begin
  AKey := AField.Name;
  Result := True;
  for var Attribute in AField.GetAttributes do
    if Attribute is JsonNameAttribute then
      AKey := JsonNameAttribute(Attribute).Name
    else if Attribute is JsonIgnoreAttribute then
      Result := False;
end;

{ orders-archive, row_id -> OrdersArchive, RowId }
function PascalWords(const AText: string): string;
begin
  Result := '';
  var StartsWord := True;
  for var Character in AText do
    if CharInSet(Character, ['a'..'z', 'A'..'Z', '0'..'9']) or (Ord(Character) > 127) then
    begin
      Result := Result + (if StartsWord then UpperCase(Character) else string(Character));
      StartsWord := False;
    end
    else
      StartsWord := True;
end;

function OperationName(ARoute: TPipelineRoute): string;
begin
  var Method := LowerCase(ARoute.Route.Method);
  Result := UpperCase(Method.Substring(0, 1)) + Method.Substring(1);
  for var Segment in ARoute.Segments do
    if Segment.StartsWith(':') then
      Result := Result + 'By' + PascalWords(Segment.Substring(1))
    else
      Result := Result + PascalWords(Segment);
end;

constructor TOpenApiWriter.Create;
begin
  inherited Create;
  FContext := TRttiContext.Create;
  FNames := TDictionary<PTypeInfo, string>.Create;
  FOperations := TDictionary<string, Boolean>.Create;
end;

destructor TOpenApiWriter.Destroy;
begin
  FNames.Free;
  FOperations.Free;
  FContext.Free;
  inherited Destroy;
end;

procedure TOpenApiWriter.WriteType(AType: PTypeInfo; ASchema: TJsonObject);
begin
  if (AType = TypeInfo(TDateTime)) or (AType = TypeInfo(TDate)) or (AType = TypeInfo(TTime)) then
  begin
    { the mapper writes all three whole }
    ASchema.S['type'] := 'string';
    ASchema.S['format'] := 'date-time';
    ASchema.S['x-lumi-type'] := string(AType^.Name);
    Exit;
  end;

  case AType^.Kind of
    tkInteger:
      begin
        ASchema.S['type'] := 'integer';
        ASchema.S['format'] := 'int32';
        if not SameText(string(AType^.Name), 'Integer') and not SameText(string(AType^.Name), 'LongInt') then
          case GetTypeData(AType)^.OrdType of
            otUByte, otUWord, otULong:
              ASchema.I['minimum'] := 0;
          else
            { any size below 32 bits }
          end;
        if GetTypeData(AType)^.OrdType = otULong then
          ASchema.S['format'] := 'int64';
      end;
    tkInt64:
      begin
        ASchema.S['type'] := 'integer';
        ASchema.S['format'] := 'int64';
      end;
    tkFloat:
      begin
        ASchema.S['type'] := 'number';
        if AType = TypeInfo(Currency) then
          ASchema.S['x-lumi-type'] := 'Currency'
        else
          ASchema.S['format'] := 'double';
      end;
    tkBool:
      ASchema.S['type'] := 'boolean';
    tkEnumeration:
      if AType = TypeInfo(Boolean) then
        ASchema.S['type'] := 'boolean'
      else
      begin
        ASchema.S['type'] := 'string';
        for var I := 0 to GetEnumNameCount(AType) - 1 do
          ASchema.A['enum'].Add(GetEnumName(AType, I));
        ASchema.S['x-lumi-type'] := string(AType^.Name);
      end;
    tkRecord:
      ASchema.S['$ref'] := SchemaPlace + SchemaOf(AType);
    tkDynArray:
      begin
        ASchema.S['type'] := 'array';
        WriteType(GetTypeData(AType)^.ElType2, ASchema.O['items']);
      end;
  else
    ASchema.S['type'] := 'string';
  end;
end;

{ 1, not 1.0, for a limit that is whole }
procedure WriteLimit(ASchema: TJsonObject; const AName: string; const ALimit: Double);
begin
  if Frac(ALimit) = 0 then
    ASchema.L[AName] := Round(ALimit)
  else
    ASchema.F[AName] := ALimit;
end;

procedure TOpenApiWriter.WriteRules(AField: TRttiField; ASchema: TJsonObject; out ARequired: Boolean);
begin
  ARequired := False;
  for var Attribute in AField.GetAttributes do
    if (Attribute is VRequiredAttribute) or (Attribute is JsonRequiredAttribute) then
      ARequired := True
    else if Attribute is VMinAttribute then
      WriteLimit(ASchema, 'minimum', VMinAttribute(Attribute).Limit)
    else if Attribute is VMaxAttribute then
      WriteLimit(ASchema, 'maximum', VMaxAttribute(Attribute).Limit)
    else if Attribute is VMinLengthAttribute then
      ASchema.I['minLength'] := VMinLengthAttribute(Attribute).Limit
    else if Attribute is VMaxLengthAttribute then
      ASchema.I['maxLength'] := VMaxLengthAttribute(Attribute).Limit
    else if Attribute is VPatternAttribute then
      ASchema.S['pattern'] := VPatternAttribute(Attribute).Pattern
    else if Attribute is VEmailAttribute then
      ASchema.S['format'] := 'email'
    else if Attribute is VOneOfAttribute then
      for var Choice in VOneOfAttribute(Attribute).Choices.Split([',']) do
        ASchema.A['enum'].Add(Trim(Choice));

  { a rule a text left empty does not have to meet: '' is one of the choices }
  if not ARequired and ASchema.Contains('enum') and not ASchema.Contains('x-lumi-type') then
    ASchema.A['enum'].Add('');
end;

procedure TOpenApiWriter.WriteRecord(AType: PTypeInfo; ASchema: TJsonObject);
begin
  ASchema.S['type'] := 'object';
  var Properties := ASchema.O['properties'];
  for var Field in FContext.GetType(AType).GetFields do
  begin
    var Key: string;
    if not JsonKey(Field, Key) then
      Continue;
    var Schema := Properties.O[Key];
    WriteType(Field.FieldType.Handle, Schema);
    var IsRequired: Boolean;
    WriteRules(Field, Schema, IsRequired);
    if IsRequired then
      ASchema.A['required'].Add(Key);
  end;
end;

function TOpenApiWriter.SchemaOf(AType: PTypeInfo): string;
begin
  if FNames.TryGetValue(AType, Result) then
    Exit;

  Result := TypeTitle(AType);
  if FSchemas.Contains(Result) then
  begin
    { the same record compiled into two units is one schema; another of the same name takes its service's as well }
    var Same := autofree TJsonObject.Create;
    FNames.Add(AType, Result);
    WriteRecord(AType, Same);
    if Same.ToJSON = FSchemas.O[Result].ToJSON then
      Exit;
    FNames.Remove(AType);
    Result := Result + PascalWords(FService);
    var Base := Result;
    var Number := 2;
    while FSchemas.Contains(Result) do
    begin
      Result := Base + IntToStr(Number);
      Inc(Number);
    end;
  end;

  { named before its fields are looked at: a record may hold an array of itself }
  FNames.Add(AType, Result);
  WriteRecord(AType, FSchemas.O[Result]);
end;

function TOpenApiWriter.FindField(AType: PTypeInfo; const AName: string): TRttiField;
begin
  Result := nil;
  var Row := AType;
  if (Row <> nil) and (Row^.Kind = tkDynArray) then
    Row := GetTypeData(Row)^.ElType2;
  if (Row = nil) or (Row^.Kind <> tkRecord) then
    Exit;
  for var Field in FContext.GetType(Row).GetFields do
  begin
    var Key: string;
    if JsonKey(Field, Key) and SameText(Key, AName) and not (Field.FieldType.TypeKind in [tkRecord, tkDynArray]) then
      Exit(Field);
  end;
end;

procedure TOpenApiWriter.WriteParameters(ARoute: TPipelineRoute; AParameters: TJsonArray);
begin
  for var Segment in ARoute.Segments do
    if Segment.StartsWith(':') then
    begin
      var Parameter := AParameters.AddObject;
      Parameter.S['name'] := Segment.Substring(1);
      Parameter.S['in'] := 'path';
      Parameter.B['required'] := True;
      Parameter.O['schema'].S['type'] := 'string';
    end;

  if ARoute.Route.Query = nil then
    Exit;
  for var Field in FContext.GetType(ARoute.Route.Query).GetFields do
  begin
    var Key: string;
    if not JsonKey(Field, Key) then
      Continue;
    var Parameter := AParameters.AddObject;
    Parameter.S['name'] := Key;
    Parameter.S['in'] := 'query';
    WriteType(Field.FieldType.Handle, Parameter.O['schema']);
    var IsRequired: Boolean;
    WriteRules(Field, Parameter.O['schema'], IsRequired);
    if IsRequired then
      Parameter.B['required'] := True;
  end;
end;

procedure TOpenApiWriter.WriteAnswer(ARoute: TPipelineRoute; AAnswers: TJsonObject);
begin
  var Answer := AAnswers.O[IntToStr(ARoute.Route.Status)];
  Answer.S['description'] := if ARoute.Route.Answer = nil then 'done' else 'the answer';
  if ARoute.Route.Answer <> nil then
    WriteType(ARoute.Route.Answer, Answer.O['content'].O['application/json'].O['schema']);

  var Problem := AAnswers.O['default'];
  Problem.S['description'] := 'what went wrong';
  Problem.O['content'].O['application/problem+json'].O['schema'].S['$ref'] := SchemaPlace + ProblemSchema;
end;

procedure TOpenApiWriter.WriteOperation(ARoute: TPipelineRoute; AOperation: TJsonObject);
begin
  FService := ARoute.ServiceName;
  var Name := OperationName(ARoute);
  var Unique := Name;
  var Number := 2;
  while not FOperations.TryAdd(LowerCase(Unique), True) do
  begin
    Unique := Name + IntToStr(Number);
    Inc(Number);
  end;
  AOperation.S['operationId'] := Unique;
  AOperation.A['tags'].Add(ARoute.ServiceName);
  if ARoute.Route.Description <> '' then
    AOperation.S['summary'] := ARoute.Route.Description;

  if ARoute.Route.Anonymous then
    { none asked for, where the document asks for a token }
    AOperation.A['security'] := TJsonArray.Create
  else if Length(ARoute.Roles) > 0 then
  begin
    { sales|manager: any of them; every entry must be met }
    var Text := '';
    for var Role in ARoute.Roles do
    begin
      AOperation.A['x-lumi-roles'].Add(Role);
      Text := Text + (if Text = '' then '' else ' and ') + Role.Replace('|', ' or ');
    end;
    AOperation.S['description'] := 'Needs the role ' + Text + '.';
  end;

  var Parameters := autofree TJsonArray.Create;
  WriteParameters(ARoute, Parameters);
  if Parameters.Count > 0 then
    AOperation.A['parameters'].Assign(Parameters);

  if ARoute.Route.Input <> nil then
  begin
    var Body := AOperation.O['requestBody'];
    Body.B['required'] := True;
    WriteType(ARoute.Route.Input, Body.O['content'].O['application/json'].O['schema']);
  end;
  WriteAnswer(ARoute, AOperation.O['responses']);
end;

{ RFC 9457, as TServerAnswer.SetProblem writes it }
procedure TOpenApiWriter.AddProblem;
begin
  var Schema := FSchemas.O[ProblemSchema];
  Schema.S['type'] := 'object';
  var Properties := Schema.O['properties'];
  for var Name in ['type', 'title', 'detail', 'requestId'] do
    Properties.O[Name].S['type'] := 'string';
  Properties.O['status'].S['type'] := 'integer';
  var Fault := Properties.O['errors'];
  Fault.S['type'] := 'array';
  Fault.O['items'].S['type'] := 'object';
  for var Name in ['field', 'rule', 'text'] do
    Fault.O['items'].O['properties'].O[Name].S['type'] := 'string';
end;

procedure TOpenApiWriter.Write(APipeline: TServicePipeline; ADocument: TJsonObject);
begin
  var Paths := ADocument.O['paths'];
  var Components := ADocument.O['components'];
  FSchemas := Components.O['schemas'];
  AddProblem;
  var Scheme := Components.O['securitySchemes'].O['bearer'];
  Scheme.S['type'] := 'http';
  Scheme.S['scheme'] := 'bearer';
  Scheme.S['bearerFormat'] := 'JWT';
  ADocument.A['security'].AddObject.A['bearer'] := TJsonArray.Create;

  { the types of the values in the addresses, found at any route of the address: DELETE /orders/:id has no record }
  var Known := autofree TDictionary<string, TRttiField>.Create;
  for var Route in APipeline.Routes do
    for var Segment in Route.Segments do
      if Segment.StartsWith(':') then
      begin
        var Field := FindField(Route.Route.Answer, Segment.Substring(1));
        if Field = nil then
          Field := FindField(Route.Route.Input, Segment.Substring(1));
        if Field <> nil then
          Known.TryAdd(Route.Shape + ' ' + LowerCase(Segment), Field);
      end;

  for var Route in APipeline.Routes do
  begin
    var Address := '';
    for var Segment in Route.Segments do
      Address := Address + '/' + (if Segment.StartsWith(':') then '{' + Segment.Substring(1) + '}' else Segment);
    var Operation := Paths.O[Address].O[LowerCase(Route.Route.Method)];
    WriteOperation(Route, Operation);

    if Operation.Contains('parameters') then
      for var I := 0 to Operation.A['parameters'].Count - 1 do
      begin
        var Parameter := Operation.A['parameters'].O[I];
        var Field: TRttiField;
        if (Parameter.S['in'] = 'path') and
          Known.TryGetValue(Route.Shape + ' :' + LowerCase(Parameter.S['name']), Field) then
        begin
          Parameter.O['schema'].Clear;
          WriteType(Field.FieldType.Handle, Parameter.O['schema']);
        end;
      end;
  end;
end;

class function TOpenApi.Document(APipeline: TServicePipeline; const ATitle, AVersion: string): TJsonObject;
begin
  Result := TJsonObject.Create;
  try
    Result.S['openapi'] := '3.1.0';
    Result.O['info'].S['title'] := if ATitle = '' then 'lumiserver' else ATitle;
    Result.O['info'].S['version'] := if AVersion = '' then '1.0.0' else AVersion;
    var Writer := autofree TOpenApiWriter.Create;
    Writer.Write(APipeline, Result);
  except
    Result.Free;
    raise;
  end;
end;

class function TOpenApi.Text(APipeline: TServicePipeline; const ATitle, AVersion: string): string;
begin
  var Written := autofree Document(APipeline, ATitle, AVersion);
  Result := Written.ToJSON;
end;

end.
