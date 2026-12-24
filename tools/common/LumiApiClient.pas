unit LumiApiClient;

{ A Pascal unit that calls a service, made from its OpenAPI document (lumi client): the records of its schemas and a
  class with a function for each operation, over Net.RestClient. The unit needs nothing else of ours, so it goes into
  any program built against the platform. Written for the documents Server.OpenApi makes; what those never hold (an
  object without a name, a choice of schemas) is refused with its place. }

interface

uses
  SysUtils, System.Json;

type
  EApiClient = class(Exception);

{ AUnit: Orders.Client. The class is called after the document's title: TOrdersClient }
function ClientUnit(ADocument: TJsonObject; const AUnit: string): string;

{ the title as a part of a Pascal name: orders-archive -> OrdersArchive }
function ApiTitle(ADocument: TJsonObject): string;

implementation

uses
  Classes;

const
  Methods: array of string = ('get', 'post', 'put', 'patch', 'delete');
  ProblemSchema = 'Problem';
  JsonKind = 'application/json';
  FileKind = 'application/octet-stream';
  Reserved: array of string = ('and', 'array', 'as', 'asm', 'begin', 'case', 'class', 'const', 'constructor',
    'destructor', 'dispinterface', 'div', 'do', 'downto', 'else', 'end', 'except', 'exports', 'file', 'finalization',
    'finally', 'for', 'function', 'goto', 'if', 'implementation', 'in', 'inherited', 'initialization', 'inline',
    'interface', 'is', 'label', 'library', 'mod', 'nil', 'not', 'object', 'of', 'on', 'operator', 'or', 'out',
    'packed', 'procedure', 'program', 'property', 'raise', 'record', 'repeat', 'resourcestring', 'set', 'shl', 'shr',
    'string', 'then', 'threadvar', 'to', 'try', 'type', 'unit', 'until', 'uses', 'var', 'while', 'with', 'xor',
    'result', 'self', 'autofree', 'match', 'lock', 'static', 'default');

type
  TClientWriter = class
  strict private
    FClass, FError: string;
    FDeclared: TStringList;
    FDocument: TJsonObject;
    { name=its values, of the enumerations }
    FEnums: TStringList;
    FNeedsList: Boolean;
    FSchemas: TJsonObject;
    FTypes, FHeads, FBodies: TStringList;
    { the Pascal type of a schema; its declaration goes before the one that uses it }
    function TypeOf(const APlace: string; ASchema: TJsonObject): string;
    function EnumOf(ASchema: TJsonObject): string;
    procedure DeclareRecord(const AName: string);
    procedure WriteField(const APlace, AKey: string; ASchema: TJsonObject; ALines: TStringList);
    procedure WriteOperation(const AMethod, AAddress: string; AOperation: TJsonObject);
    { the record of an operation's values after the ?, and the function that writes one into an address }
    function DeclareQuery(const AOperation: string; AParameters: TJsonArray; ABody: TStringList): string;
  public
    constructor Create(ADocument: TJsonObject);
    destructor Destroy; override;
    function Write(const AUnit: string): string;
  end;

function IsNameCharacter(ACharacter: Char): Boolean;
begin
  Result := CharInSet(ACharacter, ['a'..'z', 'A'..'Z', '0'..'9', '_']);
end;

{ a name of the document as one of Pascal }
function PascalName(const AText: string): string;
begin
  Result := '';
  for var Character in AText do
    if IsNameCharacter(Character) then
      Result := Result + Character
    else
      Result := Result + '_';
  if (Result = '') or CharInSet(Result[1], ['0'..'9']) then
    Result := '_' + Result;
  for var Word in Reserved do
    if SameText(Word, Result) then
      Exit(Result + '_');
end;

function ApiTitle(ADocument: TJsonObject): string;
begin
  Result := '';
  var StartsWord := True;
  for var Character in ADocument.O['info'].S['title'] do
    if IsNameCharacter(Character) and (Character <> '_') then
    begin
      Result := Result + (if StartsWord then UpperCase(Character) else string(Character));
      StartsWord := False;
    end
    else
      StartsWord := True;
  if (Result = '') or CharInSet(Result[1], ['0'..'9']) then
    Result := 'Api' + Result;
end;

{ in a comment a brace would end it, a line's end leave it }
function CommentText(const AText: string): string;
begin
  Result := AText.Replace('{', '(').Replace('}', ')').Replace(#13, ' ').Replace(#10, ' ').Trim;
end;

function QuotedText(const AText: string): string;
begin
  Result := '''' + AText.Replace('''', '''''') + '''';
end;

function Child(AParent: TJsonObject; const AName: string): TJsonObject;
begin
  Result := nil;
  if (AParent <> nil) and (AParent.Types[AName] = jdtObject) then
    Result := AParent.O[AName];
end;

constructor TClientWriter.Create(ADocument: TJsonObject);
begin
  inherited Create;
  FDocument := ADocument;
  FClass := 'T' + ApiTitle(ADocument) + 'Client';
  FError := 'E' + ApiTitle(ADocument) + 'Error';
  FDeclared := TStringList.Create;
  FEnums := TStringList.Create;
  FTypes := TStringList.Create;
  FHeads := TStringList.Create;
  FBodies := TStringList.Create;
  FSchemas := Child(Child(ADocument, 'components'), 'schemas');
end;

destructor TClientWriter.Destroy;
begin
  FDeclared.Free;
  FEnums.Free;
  FTypes.Free;
  FHeads.Free;
  FBodies.Free;
  inherited Destroy;
end;

function TClientWriter.EnumOf(ASchema: TJsonObject): string;
begin
  var Values := '';
  for var I := 0 to ASchema.A['enum'].Count - 1 do
    Values := Values + (if I = 0 then '' else ', ') + PascalName(ASchema.A['enum'].S[I]);

  { two of one name in two units of the service: the second takes a number }
  var Base := PascalName(ASchema.S['x-lumi-type']);
  Result := Base;
  var Number := 2;
  while (FEnums.IndexOfName(Result) >= 0) and (FEnums.Values[Result] <> Values) do
  begin
    Result := Base + IntToStr(Number);
    Inc(Number);
  end;
  if FEnums.IndexOfName(Result) >= 0 then
    Exit;
  FEnums.Add(Result + '=' + Values);
  FTypes.Add('  ' + Result + ' = (' + Values + ');');
  FTypes.Add('');
end;

function TClientWriter.TypeOf(const APlace: string; ASchema: TJsonObject): string;
begin
  if ASchema = nil then
    raise EApiClient.Create(APlace + ': has no type');
  if ASchema.Contains('$ref') then
  begin
    var Name := ASchema.S['$ref'].Substring(ASchema.S['$ref'].LastIndexOf('/') + 1);
    DeclareRecord(Name);
    Exit(PascalName(Name));
  end;

  var Kind := ASchema.S['type'];
  var Known := ASchema.S['x-lumi-type'];
  if Kind = 'array' then
    Result := 'TArray<' + TypeOf(APlace + '[]', Child(ASchema, 'items')) + '>'
  else if Kind = 'integer' then
    Result := if ASchema.S['format'] = 'int32' then 'Integer' else 'Int64'
  else if Kind = 'number' then
    Result := if Known = 'Currency' then 'Currency' else 'Double'
  else if Kind = 'boolean' then
    Result := 'Boolean'
  else if (Kind = 'string') and (ASchema.S['format'] = 'date-time') then
    Result := if (Known = 'TDate') or (Known = 'TTime') then Known else 'TDateTime'
  else if (Kind = 'string') and (Known <> '') and ASchema.Contains('enum') then
    Result := EnumOf(ASchema)
  else if Kind = 'string' then
    Result := 'string'
  else
    raise EApiClient.CreateFmt('%s: "%s" has no type in Pascal here', [APlace, if Kind = '' then ASchema.ToJSON else Kind]);
end;

procedure TClientWriter.WriteField(const APlace, AKey: string; ASchema: TJsonObject; ALines: TStringList);
begin
  var Name := PascalName(AKey);
  var FieldType := TypeOf(APlace + '.' + AKey, ASchema);
  if Name <> AKey then
    ALines.Add('    [JsonName(' + QuotedText(AKey) + ')]');
  ALines.Add('    ' + Name + ': ' + FieldType + ';');
end;

procedure TClientWriter.DeclareRecord(const AName: string);
begin
  { put in before its fields are: a record may hold an array of itself }
  if FDeclared.IndexOf(AName) >= 0 then
    Exit;
  FDeclared.Add(AName);
  var Schema := Child(FSchemas, AName);
  if (Schema = nil) or (Schema.S['type'] <> 'object') then
    raise EApiClient.Create(AName + ': is not a record of the document');

  var Lines := TStringList.Create;
  try
    var Fields := Child(Schema, 'properties');
    if Fields <> nil then
      for var I := 0 to Fields.Count - 1 do
        WriteField(AName, Fields.Names[I], Fields.O[Fields.Names[I]], Lines);
    { what its fields needed is there now }
    FTypes.Add('  ' + PascalName(AName) + ' = record');
    FTypes.AddStrings(Lines);
    FTypes.Add('  end;');
    FTypes.Add('');
  finally
    Lines.Free;
  end;
end;

function TClientWriter.DeclareQuery(const AOperation: string; AParameters: TJsonArray; ABody: TStringList): string;
begin
  Result := '';
  if AParameters = nil then
    Exit;
  var Lines := TStringList.Create;
  try
    for var I := 0 to AParameters.Count - 1 do
    begin
      var Parameter := AParameters.O[I];
      if Parameter.S['in'] <> 'query' then
        Continue;
      var Key := Parameter.S['name'];
      WriteField(AOperation, Key, Child(Parameter, 'schema'), Lines);

      var FieldType := TypeOf(AOperation + '.' + Key, Child(Parameter, 'schema'));
      var Value := 'AQuery.' + PascalName(Key);
      var Text: string;
      var Test: string;
      if FieldType = 'string' then
      begin
        Text := Value;
        Test := Value + ' <> ''''';
      end
      else if (FieldType = 'Integer') or (FieldType = 'Int64') then
      begin
        Text := 'IntToStr(' + Value + ')';
        Test := Value + ' <> 0';
      end
      else if (FieldType = 'Double') or (FieldType = 'Currency') then
      begin
        Text := 'FloatToStr(' + Value + ', TFormatSettings.Invariant)';
        Test := Value + ' <> 0';
      end
      else if FieldType = 'Boolean' then
      begin
        Text := '''true''';
        Test := Value;
        { an answer has to be given: False is one }
        if Parameter.B['required'] then
          Text := 'if ' + Value + ' then ''true'' else ''false''';
      end
      else if (FieldType = 'TDateTime') or (FieldType = 'TDate') or (FieldType = 'TTime') then
      begin
        Text := 'DateToISO8601(' + Value + ', False)';
        Test := Value + ' <> 0';
      end
      else
      begin
        Text := 'GetEnumName(TypeInfo(' + FieldType + '), Ord(' + Value + '))';
        Test := 'Ord(' + Value + ') <> 0';
      end;
      if Parameter.B['required'] then
        ABody.Add('  AddQuery(Address, ' + QuotedText(Key) + ', ' + Text + ');')
      else
      begin
        ABody.Add('  if ' + Test + ' then');
        ABody.Add('    AddQuery(Address, ' + QuotedText(Key) + ', ' + Text + ');');
      end;
    end;
    if Lines.Count = 0 then
      Exit;

    Result := 'T' + AOperation + 'Query';
    FTypes.Add('  { a field left at 0, empty or False is not sent: the service reads it as just that }');
    FTypes.Add('  ' + Result + ' = record');
    FTypes.AddStrings(Lines);
    FTypes.Add('  end;');
    FTypes.Add('');
  finally
    Lines.Free;
  end;
end;

{ what the answer of a success may be: by its kind (application/json) }
function AnswerContent(AOperation: TJsonObject): TJsonObject;
begin
  Result := nil;
  var Answers := Child(AOperation, 'responses');
  if Answers <> nil then
    for var I := 0 to Answers.Count - 1 do
      if Answers.Names[I].StartsWith('2') then
        Exit(Child(Answers.O[Answers.Names[I]], 'content'));
end;

procedure TClientWriter.WriteOperation(const AMethod, AAddress: string; AOperation: TJsonObject);
begin
  var Name := PascalName(AOperation.S['operationId']);
  var Place := UpperCase(AMethod) + ' ' + AAddress;
  var Parameters: TJsonArray := nil;
  if AOperation.Types['parameters'] = jdtArray then
    Parameters := AOperation.A['parameters'];
  var Arguments: TArray<string> := nil;

  { '/orders/' + IntToStr(AId) + '/lines' }
  var Address := '';
  var Fixed := '';
  for var Part in AAddress.Substring(1).Split(['/']) do
  begin
    Fixed := Fixed + '/';
    if not Part.StartsWith('{') then
    begin
      Fixed := Fixed + Part;
      Continue;
    end;
    var Key := Part.Substring(1, Length(Part) - 2);
    var Schema: TJsonObject := nil;
    if Parameters <> nil then
      for var I := 0 to Parameters.Count - 1 do
        if (Parameters.O[I].S['in'] = 'path') and (Parameters.O[I].S['name'] = Key) then
          Schema := Child(Parameters.O[I], 'schema');
    var KeyType := TypeOf(Place + ' ' + Part, Schema);
    { any other is written by the caller as the service reads it }
    if (KeyType <> 'Integer') and (KeyType <> 'Int64') then
      KeyType := 'string';
    var Argument := 'A' + UpperCase(Key.Substring(0, 1)) + PascalName(Key).Substring(1);
    Arguments := Arguments + [(if KeyType = 'string' then 'const ' else '') + Argument + ': ' + KeyType];
    Address := Address + (if Address = '' then '' else ' + ') + QuotedText(Fixed) + ' + ' +
      (if KeyType = 'string' then 'EncodePart(' + Argument + ')' else 'IntToStr(' + Argument + ')');
    Fixed := '';
  end;
  if (Fixed <> '') or (Address = '') then
    Address := Address + (if Address = '' then '' else ' + ') + QuotedText(Fixed);

  var QueryLines := TStringList.Create;
  try
    var QueryType := DeclareQuery(Name, Parameters, QueryLines);
    if QueryType <> '' then
      Arguments := Arguments + ['const AQuery: ' + QueryType];

    var Body := '''''';
    var Content := Child(Child(AOperation, 'requestBody'), 'content');
    var Input := Child(Child(Content, JsonKind), 'schema');
    { the body is the file itself }
    var TakesFile := (Input = nil) and (Child(Content, FileKind) <> nil);
    if TakesFile then
      Arguments := Arguments + ['const AContent: TBytes']
    else if Input <> nil then
      if AMethod = 'patch' then
      begin
        { the service tells a field left out from an empty one: a record cannot }
        TypeOf(Place, Input);
        Arguments := Arguments + ['AFields: TJsonObject'];
        Body := 'AFields.ToJSON';
      end
      else
      begin
        var InputType := TypeOf(Place, Input);
        Arguments := Arguments + ['const AInput: ' + InputType];
        Body := 'TJsonMapper.ToJsonString<' + InputType + '>(AInput)';
      end;

    var Answers := AnswerContent(AOperation);
    var Answer := Child(Child(Answers, JsonKind), 'schema');
    var GivesFile := (Answer = nil) and (Child(Answers, FileKind) <> nil);
    var AnswerType := if GivesFile then 'TBytes' else if Answer = nil then '' else TypeOf(Place, Answer);
    var Signature := Name + (if Length(Arguments) = 0 then '' else '(' + string.Join('; ', Arguments) + ')') +
      (if AnswerType = '' then '' else ': ' + AnswerType) + ';';
    var Word := if AnswerType = '' then 'procedure ' else 'function ';

    var Comment := CommentText(AOperation.S['summary']);
    var Access := CommentText(AOperation.S['description']);
    if Access <> '' then
      Comment := Comment + (if Comment = '' then '' else '. ') + Access;
    FHeads.Add('    { ' + CommentText(Place) + (if Comment = '' then '' else ': ' + Comment) + ' }');
    FHeads.Add('    ' + Word + Signature);

    FBodies.Add(Word + FClass + '.' + Signature);
    FBodies.Add('begin');
    if QueryType <> '' then
    begin
      FBodies.Add('  var Address := ' + Address + ';');
      FBodies.AddStrings(QueryLines);
      Address := 'Address';
    end;
    var Sent := QuotedText(UpperCase(AMethod)) + ', ' + Address + ', ';
    if TakesFile then
      Sent := 'Exchange(' + Sent + QuotedText(FileKind) + ', AContent)'
    else if GivesFile and (Input <> nil) then
      Sent := 'Exchange(' + Sent + QuotedText(JsonKind) + ', TEncoding.UTF8.GetBytes(' + Body + '))'
    else if GivesFile then
      Sent := 'Exchange(' + Sent + ''''', nil)'
    else
      Sent := 'Send(' + Sent + Body + ')';
    if TakesFile and not GivesFile and (AnswerType <> '') then
      Sent := Sent + '.Body';
    if GivesFile then
      FBodies.Add('  Result := ' + Sent + '.BodyBytes;')
    else if AnswerType = '' then
      FBodies.Add('  ' + Sent + ';')
    else if AnswerType.StartsWith('TArray<') then
    begin
      { the mapper reads records only }
      FNeedsList := True;
      var Item := AnswerType.Substring(7, Length(AnswerType) - 8);
      FBodies.Add('  Result := TJsonMapper.FromJson<TListOf<' + Item + '>>(''{"Items":'' + ' + Sent + ' + ''}'').Items;');
    end
    else
      FBodies.Add('  Result := TJsonMapper.FromJson<' + AnswerType + '>(' + Sent + ');');
    FBodies.Add('end;');
    FBodies.Add('');
  finally
    QueryLines.Free;
  end;
end;

const
  HeadText =
    '''
    unit $(Unit);

    { Made by "lumi client" from the OpenAPI document of $(Title). Change the service and make it again, not this unit:

        var Client := autofree $(Class).Create('http://127.0.0.1:8080', Token);

      An answer that is an error raises $(Error) with its status. }

    interface

    {$REGION 'uses'}
    uses
      System.SysUtils,
      System.Json,
      System.JsonMapper,
      Net.HttpRequest,
      Net.RestClient;
    {$ENDREGION}

    {$SCOPEDENUMS ON}

    type
      { the service did not answer (Status 0) or answered with an error }
      $(Error) = class(Exception)
      strict private
        FRequestId: string;
        FStatus: Integer;
      public
        constructor Create(AStatus: Integer; const ABody, AFailure: string);
        property Status: Integer read FStatus;
        { finds the request in the server's log }
        property RequestId: string read FRequestId;
      end;


    ''';
  ClassText =
    '''
      $(Class) = class
      strict private
        FRest: IRestClient;
        { AKind: the Content-Type of the body, '' where there is none }
        function Exchange(const AMethod, AAddress, AKind: string; const ABody: TBytes): IHttpReply;
        function Send(const AMethod, AAddress, ABody: string): string;
      public
        { AToken: '' for a service that asks for none }
        constructor Create(const AServer: string; const AToken: string = '');
        { over a client that is set up already (a token that is renewed, retries, time limits) }
        constructor CreateOver(const ARest: IRestClient);

    $(Heads)
        property Rest: IRestClient read FRest;
      end;

    implementation

    {$REGION 'uses'}
    uses
      System.DateUtils,
      System.TypInfo;
    {$ENDREGION}

    $(List)constructor $(Error).Create(AStatus: Integer; const ABody, AFailure: string);
    begin
      FStatus := AStatus;
      var Text := AFailure;
      var Problem := ParseJsonObject(ABody);
      if Problem <> nil then
      try
        FRequestId := Problem.S['requestId'];
        Text := Problem.S['detail'];
        if Text = '' then
          Text := Problem.S['title'];
      finally
        Problem.Free;
      end;
      inherited Create(if Text = '' then 'status ' + IntToStr(AStatus) else Text);
    end;

    { a value within an address: everything but letters, digits and - . _ ~ as %XX }
    function EncodePart(const AText: string): string;
    begin
      Result := '';
      for var Value in TEncoding.UTF8.GetBytes(AText) do
        if CharInSet(Chr(Value), ['a'..'z', 'A'..'Z', '0'..'9', '-', '.', '_', '~']) then
          Result := Result + Chr(Value)
        else
          Result := Result + '%' + IntToHex(Value, 2);
    end;

    $(AddQuery)constructor $(Class).Create(const AServer, AToken: string);
    begin
      inherited Create;
      FRest := TRestClient.New(AServer);
      if AToken <> '' then
        FRest.SetAuth(RestBearer(AToken));
    end;

    constructor $(Class).CreateOver(const ARest: IRestClient);
    begin
      inherited Create;
      FRest := ARest;
    end;

    function $(Class).Exchange(const AMethod, AAddress, AKind: string; const ABody: TBytes): IHttpReply;
    begin
      var Reply := FRest.SendWithRetry(
        function: IHttpRequestBuilder
        begin
          Result := FRest.NewRequest(AAddress).Method(AMethod).Accept('application/json, */*;q=0.5');
          if AKind <> '' then
            Result := Result.ContentType(AKind).BodyBytes(ABody);
        end);
      if not Reply.IsSuccess then
        raise $(Error).Create(Reply.StatusCode, Reply.Body, Reply.Error);
      Result := Reply;
    end;

    function $(Class).Send(const AMethod, AAddress, ABody: string): string;
    begin
      Result := Exchange(AMethod, AAddress, if ABody = '' then '' else 'application/json', TEncoding.UTF8.GetBytes(ABody)).Body;
    end;


    ''';
  ListText =
    '''
    type
      { an answer that is an array, as the mapper reads it }
      TListOf<T> = record
        Items: TArray<T>;
      end;


    ''';
  AddQueryText =
    '''
    procedure AddQuery(var AAddress: string; const AName, AValue: string);
    begin
      AAddress := AAddress + (if AAddress.Contains('?') then string('&') else '?') + EncodePart(AName) + '=' + EncodePart(AValue);
    end;


    ''';

function TClientWriter.Write(const AUnit: string): string;
begin
  var Paths := Child(FDocument, 'paths');
  if (Paths = nil) or (Paths.Count = 0) then
    raise EApiClient.Create('the document has no paths');
  for var I := 0 to Paths.Count - 1 do
    for var Method in Methods do
    begin
      var Operation := Child(Paths.O[Paths.Names[I]], Method);
      if Operation <> nil then
        WriteOperation(Method, Paths.Names[I], Operation);
    end;

  Result := HeadText + FTypes.Text + ClassText + FBodies.Text + 'end.' + sLineBreak;
  Result := Result.Replace('$(List)', if FNeedsList then ListText else '');
  Result := Result.Replace('$(AddQuery)', if FBodies.Text.Contains('AddQuery(') then AddQueryText else '');
  Result := Result.Replace('$(Heads)', FHeads.Text.TrimRight);
  Result := Result.Replace('$(Unit)', AUnit).Replace('$(Class)', FClass).Replace('$(Error)', FError)
    .Replace('$(Title)', CommentText(FDocument.O['info'].S['title']));
  Result := Result.Replace(#13#10, #10).Replace(#10, #13#10);
end;

function ClientUnit(ADocument: TJsonObject; const AUnit: string): string;
begin
  var Writer := TClientWriter.Create(ADocument);
  try
    Result := Writer.Write(AUnit);
  finally
    Writer.Free;
  end;
end;

end.
