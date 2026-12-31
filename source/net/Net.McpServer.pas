unit Net.McpServer;

(* A program as a server of the Model Context Protocol (MCP): an AI agent starts it (claude mcp add <name> -- app.exe mcp)
  and calls its tools over standard input and output, one JSON-RPC message a line, UTF-8. No window is needed.

    var Server := TMcpServer.Create('lumiChart', '1.0.0');
    try
      Server.AddTool('chart_render', 'Draws a chart file as a PNG',
        '{"type":"object","properties":{"file":{"type":"string"}},"required":["file"]}',
        procedure(AArguments: TJsonObject; AResult: TMcpResult)
        begin
          AResult.AddPng(RenderChart(AArguments.S['file']));
        end, [mhReadOnly]);
      Server.RunStdio;
    finally
      Server.Free;
    end;

  RunStdio returns when the client closes the input. It works in a program without a console ($APPTYPE GUI) started with
  pipes too, and gives the protocol the standard output for itself: what the program writes with WriteLn goes to standard
  error. A tool runs on the thread that called RunStdio, one call at a time. What a tool raises is its result with isError:
  the agent reads the message and can try again.

  HandleMessage answers one message for a transport of the program's own (Vcl.CommandServer: the pipe of a running program). *)

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.Generics.Collections,
  System.Json;
{$ENDREGION}

type
  EMcpError = class(Exception);

  { what the client may tell its user about a tool, or go by before it calls it. Not a guard: the client decides }
  TMcpHint = (
    { changes nothing }
    mhReadOnly,
    { what it changes is not easily undone }
    mhDestructive,
    { again with the same arguments: nothing more happens }
    mhIdempotent,
    { reaches beyond this machine (the web) }
    mhOpenWorld,
    { the user says yes to every call, also in a client set to allow the server's tools (Claude Code:
      _meta "anthropic/requiresUserInteraction"; other clients pass it over) }
    mhUserInteraction
  );
  TMcpHints = set of TMcpHint;

  { what one call gives back }
  TMcpResult = class
  private
    FContent: TJsonArray;
    FIsError: Boolean;
    FStructured: TJsonObject;
    procedure SetStructured(AValue: TJsonObject);
    function ToJson: string;
  public
    constructor Create;
    destructor Destroy; override;
    procedure AddText(const AText: string);
    procedure AddImage(const ABytes: TBytes; const AMimeType: string);
    procedure AddPng(const ABytes: TBytes);
    { structuredContent: the result as data, owned by this object. Without any AddText its JSON is the text as well, for the
      clients that read only that }
    property Structured: TJsonObject read FStructured write SetStructured;
    { the text says what went wrong; an exception of the tool sets it }
    property IsError: Boolean read FIsError write FIsError;
  end;

  { AArguments: never nil (none given: an empty object), freed after the call }
  TMcpToolProc = reference to procedure(AArguments: TJsonObject; AResult: TMcpResult);

  TMcpTool = class
  private
    FDescription: string;
    FHints: TMcpHints;
    FInputSchema: string;
    FName: string;
    FOnCall: TMcpToolProc;
    FOutputSchema: string;
    FTitle: string;
    procedure SetOutputSchema(const AValue: string);
    function ToJson: TJsonObject;
  public
    property Name: string read FName;
    { a name for people ('' none) }
    property Title: string read FTitle write FTitle;
    { what the agent chooses the tool by }
    property Description: string read FDescription;
    { the arguments' JSON schema: an object's }
    property InputSchema: string read FInputSchema;
    { the JSON schema of TMcpResult.Structured ('' none) }
    property OutputSchema: string read FOutputSchema write SetOutputSchema;
    property Hints: TMcpHints read FHints;
  end;

  TMcpServer = class
  private
    FInstructions: string;
    FName: string;
    FTools: TObjectList<TMcpTool>;
    FVersion: string;
    function CallTool(AParams: TJsonObject): string;
    function Initialize(AParams: TJsonObject): string;
    function ListTools: string;
  public
    { AName, AVersion: what the server calls itself (serverInfo) }
    constructor Create(const AName, AVersion: string);
    destructor Destroy; override;

    { a tool; AName: letters, digits, '_', '-' and '.'. AInputSchema '': no arguments. A bad name or schema raises EMcpError }
    function AddTool(const AName, ADescription, AInputSchema: string; const AOnCall: TMcpToolProc; AHints: TMcpHints = []): TMcpTool;
    function FindTool(const AName: string): TMcpTool;

    { the answer to one message, on one line; '' when it wants none (a notification) }
    function HandleMessage(const AMessage: string): string;
    { the same of a message read already; it stays the caller's }
    function HandleRequest(ARequest: TJsonObject): string;
    { standard input and output, until the input ends }
    procedure RunStdio;

    { how the tools are meant to be used together: the client may give it to the model }
    property Instructions: string read FInstructions write FInstructions;
    property Name: string read FName;
    property Version: string read FVersion;
  end;

{ JSON-RPC 2.0's answers (AId: the request's id as JSON) }
function JsonRpcResult(const AId, AResultJson: string): string;
function JsonRpcError(const AId: string; ACode: Integer; const AMessage: string): string;
{ the request's id as JSON; 'null' without one }
function JsonRpcId(ARequest: TJsonObject): string;

implementation

{$REGION 'uses'}
uses
  {$IFDEF MSWINDOWS}
  Win32.Foundation,
  Win32.Storage.FileSystem,
  Win32.System.Console,
  {$ELSE}
  BaseUnix,
  System.Internal.LinuxIo,
  {$ENDIF}
  System.Base64;
{$ENDREGION}

const
  { the versions that say the same for what is here, the newest first }
  PROTOCOL_VERSIONS: array[0..3] of string = ('2025-11-25', '2025-06-18', '2025-03-26', '2024-11-05');

  RPC_PARSE_ERROR = -32700;
  RPC_INVALID_REQUEST = -32600;
  RPC_NO_METHOD = -32601;
  RPC_INVALID_PARAMS = -32602;

type
  EMcpParams = class(EMcpError);

{$REGION 'JSON-RPC'}
function JsonRpcResult(const AId, AResultJson: string): string;
begin
  Result := '{"jsonrpc":"2.0","id":' + AId + ',"result":' + AResultJson + '}';
end;

function JsonRpcError(const AId: string; ACode: Integer; const AMessage: string): string;
begin
  Result := '{"jsonrpc":"2.0","id":' + AId + ',"error":{"code":' + IntToStr(ACode) + ',"message":' + JsonValueText(AMessage) + '}}';
end;

function JsonRpcId(ARequest: TJsonObject): string;
begin
  { as it came: a number or a string }
  if not ARequest.Contains('id') then
    Result := 'null'
  else if ARequest.Types['id'] = jdtString then
    Result := JsonValueText(ARequest.S['id'])
  else if ARequest.Types['id'] in [jdtInt, jdtLong, jdtULong, jdtFloat] then
    Result := ARequest.S['id']
  else
    Result := 'null';
end;

function ObjectIn(AOwner: TJsonObject; const AName: string): TJsonObject;
begin
  Result := if Assigned(AOwner) and AOwner.Contains(AName) and (AOwner.Types[AName] = jdtObject) then AOwner.O[AName] else nil;
end;

{ the object's JSON on one line; the object freed }
function JsonAndFree(AObject: TJsonObject): string;
begin
  try
    Result := AObject.ToJSON(True);
  finally
    AObject.Free;
  end;
end;

procedure CheckSchema(const ATool, ASchema: string);
begin
  var Schema := ParseJsonObject(ASchema);
  if Schema = nil then
    raise EMcpError.CreateFmt('the schema of the tool "%s" is not a JSON object', [ATool]);
  try
    if Schema.S['type'] <> 'object' then
      raise EMcpError.CreateFmt('the schema of the tool "%s" is not an object''s ("type": "object")', [ATool]);
  finally
    Schema.Free;
  end;
end;
{$ENDREGION}

{$REGION 'TMcpResult'}
constructor TMcpResult.Create;
begin
  inherited Create;
  FContent := TJsonArray.Create;
end;

destructor TMcpResult.Destroy;
begin
  FStructured.Free;
  FContent.Free;
  inherited;
end;

procedure TMcpResult.AddText(const AText: string);
begin
  FContent.Add(JsonObjectOf(['type', 'text', 'text', AText]));
end;

procedure TMcpResult.AddImage(const ABytes: TBytes; const AMimeType: string);
begin
  FContent.Add(JsonObjectOf(['type', 'image', 'data', TBase64.Encode(ABytes), 'mimeType', AMimeType]));
end;

procedure TMcpResult.AddPng(const ABytes: TBytes);
begin
  AddImage(ABytes, 'image/png');
end;

procedure TMcpResult.SetStructured(AValue: TJsonObject);
begin
  if AValue = FStructured then
    Exit;
  FStructured.Free;
  FStructured := AValue;
end;

function TMcpResult.ToJson: string;
begin
  var HasText := False;
  for var I := 0 to FContent.Count - 1 do
    if FContent.O[I].S['type'] = 'text' then
      HasText := True;
  if Assigned(FStructured) and not HasText then
    AddText(FStructured.ToJSON(True));

  Result := '{"content":' + FContent.ToJSON(True);
  if Assigned(FStructured) then
    Result := Result + ',"structuredContent":' + FStructured.ToJSON(True);
  Result := Result + ',"isError":' + (if FIsError then 'true' else 'false') + '}';
end;
{$ENDREGION}

{$REGION 'TMcpTool'}
procedure TMcpTool.SetOutputSchema(const AValue: string);
begin
  if AValue <> '' then
    CheckSchema(FName, AValue);
  FOutputSchema := AValue;
end;

function TMcpTool.ToJson: TJsonObject;
begin
  Result := JsonObjectOf(['name', FName]);
  if FTitle <> '' then
    Result.S['title'] := FTitle;
  Result.S['description'] := FDescription;
  Result.O['inputSchema'] := ParseJsonObject(FInputSchema);
  if FOutputSchema <> '' then
    Result.O['outputSchema'] := ParseJsonObject(FOutputSchema);
  { each one said: a client takes a tool that says nothing for a destructive one }
  Result.O['annotations'] := JsonObjectOf(['readOnlyHint', mhReadOnly in FHints, 'destructiveHint', mhDestructive in FHints,
    'idempotentHint', mhIdempotent in FHints, 'openWorldHint', mhOpenWorld in FHints]);
  if mhUserInteraction in FHints then
    Result.O['_meta'] := JsonObjectOf(['anthropic/requiresUserInteraction', True]);
end;
{$ENDREGION}

{$REGION 'TMcpServer'}
constructor TMcpServer.Create(const AName, AVersion: string);
begin
  inherited Create;
  FName := AName;
  FVersion := AVersion;
  FTools := TObjectList<TMcpTool>.Create;
end;

destructor TMcpServer.Destroy;
begin
  FTools.Free;
  inherited;
end;

function TMcpServer.AddTool(const AName, ADescription, AInputSchema: string; const AOnCall: TMcpToolProc;
  AHints: TMcpHints): TMcpTool;
begin
  var NameOk := (AName <> '') and (Length(AName) <= 128);
  for var Letter in AName do
    if not CharInSet(Letter, ['A'..'Z', 'a'..'z', '0'..'9', '_', '-', '.']) then
      NameOk := False;
  if not NameOk then
    raise EMcpError.CreateFmt('"%s" is no name for a tool: letters, digits, "_", "-" and "."', [AName]);
  if Assigned(FindTool(AName)) then
    raise EMcpError.CreateFmt('the tool "%s" is there already', [AName]);
  if not Assigned(AOnCall) then
    raise EMcpError.CreateFmt('the tool "%s" does nothing', [AName]);
  var Schema := if AInputSchema <> '' then AInputSchema else '{"type":"object"}';
  CheckSchema(AName, Schema);

  Result := TMcpTool.Create;
  Result.FName := AName;
  Result.FDescription := ADescription;
  Result.FInputSchema := Schema;
  Result.FOnCall := AOnCall;
  Result.FHints := AHints;
  FTools.Add(Result);
end;

function TMcpServer.FindTool(const AName: string): TMcpTool;
begin
  for var Tool in FTools do
    if Tool.Name = AName then
      Exit(Tool);
  Result := nil;
end;

function TMcpServer.Initialize(AParams: TJsonObject): string;
begin
  { the client's version when it is known here, else the newest: the client says whether it can }
  var Agreed := PROTOCOL_VERSIONS[0];
  if Assigned(AParams) then
    for var Known in PROTOCOL_VERSIONS do
      if AParams.S['protocolVersion'] = Known then
        Agreed := Known;

  var Answer := JsonObjectOf(['protocolVersion', Agreed, 'capabilities', JsonObjectOf(['tools', JsonObjectOf([])]),
    'serverInfo', JsonObjectOf(['name', FName, 'version', FVersion])]);
  if FInstructions <> '' then
    Answer.S['instructions'] := FInstructions;
  Result := JsonAndFree(Answer);
end;

function TMcpServer.ListTools: string;
begin
  var Tools := TJsonArray.Create;
  try
    for var Tool in FTools do
      Tools.Add(Tool.ToJson);
    Result := '{"tools":' + Tools.ToJSON(True) + '}';
  finally
    Tools.Free;
  end;
end;

function TMcpServer.CallTool(AParams: TJsonObject): string;
begin
  var ToolName := if Assigned(AParams) then AParams.S['name'] else '';
  var Tool := FindTool(ToolName);
  if Tool = nil then
    raise EMcpParams.CreateFmt('no tool "%s"', [ToolName]);

  var NoArguments: TJsonObject := nil;
  var Arguments := ObjectIn(AParams, 'arguments');
  if Arguments = nil then
  begin
    NoArguments := TJsonObject.Create;
    Arguments := NoArguments;
  end;
  var Answer := TMcpResult.Create;
  try
    try
      Tool.FOnCall(Arguments, Answer);
    except
      on E: Exception do
      begin
        { what it had before it failed is no result }
        FreeAndNil(Answer);
        Answer := TMcpResult.Create;
        Answer.AddText(E.Message);
        Answer.IsError := True;
      end;
    end;
    Result := Answer.ToJson;
  finally
    Answer.Free;
    NoArguments.Free;
  end;
end;

function TMcpServer.HandleRequest(ARequest: TJsonObject): string;
begin
  var Id := JsonRpcId(ARequest);
  var Method := ARequest.S['method'];
  if Method = '' then
  begin
    { an answer to a request of ours (none is made), or no request at all }
    if ARequest.Contains('result') or ARequest.Contains('error') then
      Exit('');
    Exit(JsonRpcError(Id, RPC_INVALID_REQUEST, 'no method'));
  end;
  { a notification (notifications/initialized, notifications/cancelled): no answer }
  if not ARequest.Contains('id') then
    Exit('');

  var Params := ObjectIn(ARequest, 'params');
  try
    if Method = 'initialize' then
      Result := JsonRpcResult(Id, Initialize(Params))
    else if Method = 'ping' then
      Result := JsonRpcResult(Id, '{}')
    else if Method = 'tools/list' then
      Result := JsonRpcResult(Id, ListTools)
    else if Method = 'tools/call' then
      Result := JsonRpcResult(Id, CallTool(Params))
    else
      Result := JsonRpcError(Id, RPC_NO_METHOD, 'no method "' + Method + '"');
  except
    on E: EMcpParams do
      Result := JsonRpcError(Id, RPC_INVALID_PARAMS, E.Message);
  end;
end;

function TMcpServer.HandleMessage(const AMessage: string): string;
begin
  var Request := ParseJsonObject(AMessage);
  if Request = nil then
    Exit(JsonRpcError('null', RPC_PARSE_ERROR, 'not a JSON object'));
  try
    Result := HandleRequest(Request);
  finally
    Request.Free;
  end;
end;

{$IFDEF LINUX}
{$I Net.McpServer.Linux.inc}
{$ENDIF}

{ all of ABytes; False when the other end is gone }
function WriteAll(AOutput: THandle; const ABytes: TBytes): Boolean;
begin
  var Done := 0;
  while Done < Length(ABytes) do
  begin
    var Written: DWORD := 0;
    if not WriteFile(AOutput, @ABytes[Done], DWORD(Length(ABytes) - Done), @Written, nil) or (Written = 0) then
      Exit(False);
    Inc(Done, Integer(Written));
  end;
  Result := True;
end;

procedure TMcpServer.RunStdio;
const
  READ_SIZE = 65536;
begin
  var InputHandle := GetStdHandle(STD_INPUT_HANDLE);
  var OutputHandle := GetStdHandle(STD_OUTPUT_HANDLE);
  if {$IFDEF MSWINDOWS}(InputHandle = 0) or (OutputHandle = 0) or{$ENDIF}
    (InputHandle = INVALID_HANDLE_VALUE) or (OutputHandle = INVALID_HANDLE_VALUE) then
    raise EMcpError.Create('no standard input and output: an MCP client starts this program with pipes');

  { only the protocol in the output: what the program (or one it starts) writes goes to standard error }
{$IFDEF LINUX}
  { the number 1 itself is standard error from here, for the programs started too; the protocol has a number of its own }
  var Aside := AsideOutput;
  OutputHandle := Aside;
{$ELSE}
  var Nowhere := INVALID_HANDLE_VALUE;
  var Errors := GetStdHandle(STD_ERROR_HANDLE);
  if (Errors = 0) or (Errors = INVALID_HANDLE_VALUE) then
  begin
    Nowhere := CreateFileW('NUL', GENERIC_WRITE, FILE_SHARE_READ or FILE_SHARE_WRITE, nil, OPEN_EXISTING, 0, 0);
    Errors := Nowhere;
  end;
  SetStdHandle(STD_OUTPUT_HANDLE, Errors);
{$ENDIF}
  { a program without a console has no Output: WriteLn would raise "File not open" }
  var Opened := TTextRec(Output).Mode <> fmOutput;
  if Opened then
  begin
    AssignFile(Output, '');
    Rewrite(Output);
  end;
{$IFDEF MSWINDOWS}
  var OldTextHandle := TTextRec(Output).Handle;
  TTextRec(Output).Handle := Errors;
{$ENDIF}
  try
    var Pending: TBytes := nil;
    var Used := 0;
    var Searched := 0;
    while True do
    begin
      if Length(Pending) - Used < READ_SIZE then
        SetLength(Pending, Used + READ_SIZE + Used div 2);
      var Count: DWORD := 0;
      if not ReadFile(InputHandle, @Pending[Used], READ_SIZE, @Count, nil) or (Count = 0) then
        Break;
      Inc(Used, Integer(Count));

      { each whole line answered; the rest waits for more }
      var LineStart := 0;
      for var I := Searched to Used - 1 do
        if Pending[I] = 10 then
        begin
          var Line := TEncoding.UTF8.GetString(Pending, LineStart, I - LineStart).Trim([#13, ' ', #9, #$FEFF]);
          LineStart := I + 1;
          if Line = '' then
            Continue;
          var Answer := HandleMessage(Line);
          if (Answer <> '') and not WriteAll(OutputHandle, TEncoding.UTF8.GetBytes(Answer + #10)) then
            Exit;
        end;
      if (LineStart > 0) and (Used > LineStart) then
        Move(Pending[LineStart], Pending[0], Used - LineStart);
      Dec(Used, LineStart);
      Searched := Used;
    end;
  finally
    Flush(Output);
{$IFDEF MSWINDOWS}
    TTextRec(Output).Handle := OldTextHandle;
{$ENDIF}
    if Opened then
      TTextRec(Output).Mode := fmClosed;
{$IFDEF MSWINDOWS}
    SetStdHandle(STD_OUTPUT_HANDLE, OutputHandle);
    if Nowhere <> INVALID_HANDLE_VALUE then
      CloseHandle(Nowhere);
{$ELSE}
    RestoreOutput(Aside);
{$ENDIF}
  end;
end;
{$ENDREGION}

end.
