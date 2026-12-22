unit Vcl.CommandServer;

(* Other programs run an application's commands (Vcl.Commands): JSON-RPC 2.0,
  one message a line (UTF-8), over

  - a named pipe, \\.\pipe\<name> (StartCommandPipe): a running IDE, for AI
    agents, scripts, `lumi ide call`. Local clients only (remote ones are
    refused); the pipe's default security lets only this user, the
    administrators and the system write to it.
  - standard input and output (StartCommandStdio): a program started by
    the one that talks to it.
  - local HTTP, 127.0.0.1 only (StartCommandHttp): POST /rpc with one
    message as the body and "Authorization: Bearer <token>", the token of
    the instance file. Without it 401; from a web page (Origin) 403.

  Methods:
    ide/commands                       -> the commands (Vcl.Commands.CommandsJson)
    ide/call {command, args}           -> what the command gives
    ide/events {since, events, timeout} -> the events (Vcl.Events) after the number since that match the
                                          patterns events ('module.*,build.finished'; all when none), waiting
                                          up to timeout ms (at most 30000) for one: any transport, HTTP's way
    ide/subscribe {events}             -> pipe and standard I/O: the matching events come on the same
                                          connection as notifications {"method":"ide/event","params":{seq,
                                          name, data}}; again: the patterns replaced
    ide/unsubscribe                    -> no more of them
    ide/jobs                           -> the long jobs (Vcl.Jobs): running and the last finished
    ide/job/wait {job, timeout}        -> the job once it has finished (or as it is when timeout ms, at most
                                          30000, run out: state "running")
    ide/job/cancel {job}               -> {"cancelled": true} when the job was asked to stop

  and MCP's (the Model Context Protocol - an agent such as the claude CLI
  through `lumi mcp`): initialize, ping, tools/list, tools/call. The tools:
  the commands RegisterMcpTool named, one each ('.' as '_'), and two that
  reach every command - commands (find them) and call (run one). A
  notification (no id) gets no answer.
  Errors: -32700 not JSON, -32600 not a request, -32601 no such method,
  -32000 the command failed (its message).

  A command runs on the UI thread (TThread.Synchronize): a request waits for
  it. RegisterCommandInstance writes %LOCALAPPDATA%\Lumi\<kind>\<pid>.json
  (pid, pipe, http port and its token) so a client finds a running instance; it goes when
  the servers stop. *)

interface

uses
  SysUtils, Classes;

{ One request in, its response out (on any thread; the command runs on the UI thread). }
function HandleCommandRequest(const ARequest: string): string;

{ The pipe's name for this process: '<APrefix>-<pid>'. }
function CommandPipeName(const APrefix: string): string;
procedure StartCommandPipe(const AName: string);
procedure StartCommandStdio;
{ 0: a free port. Returns the port. }
function StartCommandHttp(APort: Word = 0): Word;
procedure StopCommandServers;

{ MCP: a command offered as a tool of its own (the ones an agent uses most; the rest through call). AReadOnly:
  it changes nothing; ADestructive: what it changes is not easily undone }
procedure RegisterMcpTool(const AId: string; AReadOnly: Boolean = False; ADestructive: Boolean = False);
{ MCP: the server's name and version (initialize); the program's name by default }
procedure SetMcpServerInfo(const AName, AVersion: string);

{ Where clients find this instance: %LOCALAPPDATA%\Lumi\<AKind>\<pid>.json. }
procedure RegisterCommandInstance(const AKind: string);
function CommandInstanceFile(const AKind: string): string;

implementation

uses
  Win32.Foundation, Win32.Storage.FileSystem, Win32.System.Threading, Win32.System.Console, Variants, System.Json, Net.HttpServer.Base, Net.HttpServer, Net.HttpMiddleware, Vcl.Commands,
  Vcl.Events, Vcl.Jobs, System.Math;

type
  { a request's params not as the method wants them (-32602) }
  EJsonRpcParams = class(Exception);

const
  PIPE_ACCESS_DUPLEX = $00000003;
  PIPE_TYPE_BYTE = 0;
  PIPE_READMODE_BYTE = 0;
  PIPE_WAIT = 0;
  PIPE_REJECT_REMOTE_CLIENTS = 8;
  PIPE_UNLIMITED_INSTANCES = 255;
  ERROR_PIPE_CONNECTED = 535;

function CreateNamedPipeW(lpName: PWideChar; dwOpenMode, dwPipeMode, nMaxInstances, nOutBufferSize,
  nInBufferSize, nDefaultTimeOut: DWORD; lpSecurityAttributes: Pointer): THandle; stdcall; external 'kernel32.dll';
function ConnectNamedPipe(hNamedPipe: THandle; lpOverlapped: Pointer): BOOL; stdcall; external 'kernel32.dll';
function DisconnectNamedPipe(hNamedPipe: THandle): BOOL; stdcall; external 'kernel32.dll';
function PeekNamedPipe(hNamedPipe: THandle; lpBuffer: Pointer; nBufferSize: DWORD; lpBytesRead, lpTotalBytesAvail,
  lpBytesLeftThisMessage: PDWORD): BOOL; stdcall; external 'kernel32.dll';

type
  { a line connection (pipe, standard I/O): its answers and, once subscribed, its events - all written by the
    connection's own thread (a handle opened without overlapping lets one call at a time: a write from another
    thread would wait for the read). A listener (on the publishing thread, the UI's) only queues and wakes it.
    Counted references: the listener's closure holds one, so a late event never reaches a freed connection. }
  ILineConnection = interface
    procedure Subscribe(const APatterns: string);
    procedure Unsubscribe;
  end;

  TLineConnection = class(TInterfacedObject, ILineConnection)
  public
    Output: THandle;
    Guard: TObject;
    ListenerId: Integer;
    Pending: TArray<string>;
    Wake: HANDLE;
    constructor Create(AOutput: THandle);
    destructor Destroy; override;
    function WriteLine(const AText: string): Boolean;
    { the queued events written: False when the other end is gone }
    function FlushPending: Boolean;
    procedure Queue(const AText: string);
    procedure Subscribe(const APatterns: string);
    procedure Unsubscribe;
  end;

threadvar
  { the connection the request came on (nil: HTTP) }
  GConnection: TLineConnection;

var
  GPipeName, GInstanceFile: string;
  GHttpPort: Word;
  { made anew by each run: only who can read this user's files knows it }
  GHttpToken: string;
  GStopping: Boolean;
  GHttpServer: IHttpServer;

function JsonText(const AValue: Variant): string;
begin
  Result := JsonValueText(AValue);
end;

function ErrorResponse(const AId: string; ACode: Integer; const AMessage: string): string;
begin
  Result := Format('{"jsonrpc":"2.0","id":%s,"error":{"code":%d,"message":%s}}',
    [AId, ACode, JsonText(AMessage)]);
end;

{ the command on the UI thread; its result as JSON }
function RunOnUi(const ACommand, AArgsJson: string): string;
begin
  var Output := '';
  var Failure := '';
  var Work: TThreadProcedure := procedure
    begin
      try
        Output := ExecuteCommand(ACommand, AArgsJson, True);
      except
        on E: Exception do
          Failure := E.Message;
      end;
    end;
  if GetCurrentThreadId = MainThreadID then
    Work()
  else
    TThread.Synchronize(nil, Work);
  if Failure <> '' then
    raise ECommandError.Create(Failure);
  Result := Output;
end;

function CommandsOnUi: string;
begin
  var Output := '';
  var Work: TThreadProcedure := procedure begin Output := CommandsJson; end;
  if GetCurrentThreadId = MainThreadID then
    Work()
  else
    TThread.Synchronize(nil, Work);
  Result := Output;
end;

{ ---- MCP ---- }

type
  TMcpTool = record
    Id: string;
    ReadOnly, Destructive: Boolean;
  end;

var
  GMcpTools: TArray<TMcpTool>;
  GMcpName, GMcpVersion: string;

procedure RegisterMcpTool(const AId: string; AReadOnly: Boolean; ADestructive: Boolean);
begin
  var Tool: TMcpTool;
  Tool.Id := AId;
  Tool.ReadOnly := AReadOnly;
  Tool.Destructive := ADestructive;
  GMcpTools := GMcpTools + [Tool];
end;

procedure SetMcpServerInfo(const AName, AVersion: string);
begin
  GMcpName := AName;
  GMcpVersion := AVersion;
end;

{ a tool's name: letters, digits, '_' and '-' only }
function McpToolName(const AId: string): string;
begin
  Result := AId.Replace('.', '_');
end;

{ a menu's words without the access key's '&' and the '...' }
function PlainTitle(const ATitle: string): string;
begin
  Result := ATitle.Replace('&&', #1).Replace('&', '').Replace(#1, '&');
  if Result.EndsWith('...') then
    SetLength(Result, Length(Result) - 3);
end;

function OnUi(const AWork: TFunc<string>): string;
begin
  var Output := '';
  var Work: TThreadProcedure := procedure begin Output := AWork(); end;
  if GetCurrentThreadId = MainThreadID then
    Work()
  else
    TThread.Synchronize(nil, Work);
  Result := Output;
end;

function McpToolsJson: string;
begin
  var Tools := TJsonArray.Create;
  try
    for var Tool in GMcpTools do
    begin
      var Command := FindCommand(Tool.Id);
      if Command = nil then
        Continue;
      var Schema := ParseJsonObject(Command.Schema);
      if Schema = nil then
        Schema := JsonObjectOf(['type', 'object']);
      var Title := PlainTitle(Command.Caption);
      Tools.Add(JsonObjectOf(['name', McpToolName(Tool.Id), 'title', Title,
        'description', Title + ' (the IDE''s ' + Command.Name + (if Command.Shortcut <> '' then ', ' + Command.Shortcut else '') + ')',
        'inputSchema', Schema,
        'annotations', JsonObjectOf(['readOnlyHint', Tool.ReadOnly, 'destructiveHint', Tool.Destructive])]));
    end;
    Tools.Add(JsonObjectOf(['name', 'commands', 'title', 'Commands',
      'description', 'All the commands: id, title, category, shortcut, enabled now, the arguments'' JSON schema. ' +
        'query: words found in the id or the title (all of them when empty). Run one with call.',
      'inputSchema', JsonObjectOf(['type', 'object', 'properties', JsonObjectOf(['query', JsonObjectOf(['type', 'string'])])]),
      'annotations', JsonObjectOf(['readOnlyHint', True])]));
    Tools.Add(JsonObjectOf(['name', 'call', 'title', 'Call',
      'description', 'Runs a command (an id from commands) with its arguments; what it gives back.',
      'inputSchema', JsonObjectOf(['type', 'object', 'properties', JsonObjectOf(['command', JsonObjectOf(['type', 'string']),
        'args', JsonObjectOf(['type', 'object'])]), 'required', JsonArrayOf(['command'])]),
      'annotations', JsonObjectOf(['destructiveHint', True])]));
    Result := '{"tools":' + Tools.ToJSON(True) + '}';
  finally
    Tools.Free;
  end;
end;

{ the commands whose id or title has every word of AQuery }
function McpCommandsJson(const AQuery: string): string;
begin
  var Words := AQuery.ToLower.Split([' '], TStringSplitOptions.ExcludeEmpty);
  var List := TJsonArray.Create;
  try
    for var Id in CommandIds do
    begin
      var Command := FindCommand(Id);
      var Title := PlainTitle(Command.Caption);
      var Found := True;
      for var Word in Words do
        if not Id.ToLower.Contains(Word) and not Title.ToLower.Contains(Word) then
          Found := False;
      if Found then
        List.Add(JsonObjectOf(['id', Id, 'title', Title, 'category', Command.Category, 'shortcut', Command.Shortcut,
          'enabled', Command.IsEnabled, 'schema', ParseJsonObject(Command.Schema)]));
    end;
    Result := List.ToJSON(True);
  finally
    List.Free;
  end;
end;

{ a tool's result: the command's JSON as text }
function McpResult(const AText: string; AIsError: Boolean): string;
begin
  var Content := JsonObjectOf(['content', JsonArrayOf([JsonObjectOf(['type', 'text', 'text', AText])]), 'isError', AIsError]);
  try
    Result := Content.ToJSON(True);
  finally
    Content.Free;
  end;
end;

function McpRequest(const AMethod: string; ARequest: TJsonObject): string;
begin
  var Params := if ARequest.Contains('params') and (ARequest.Types['params'] = jdtObject) then ARequest.O['params'] else nil;
  if AMethod = 'initialize' then
  begin
    var Version := if Assigned(Params) and (Params.S['protocolVersion'] <> '') then Params.S['protocolVersion'] else '2025-06-18';
    var Name := if GMcpName <> '' then GMcpName else ChangeFileExt(ExtractFileName(ParamStr(0)), '');
    var Answer := JsonObjectOf(['protocolVersion', Version, 'capabilities', JsonObjectOf(['tools', JsonObjectOf([])]),
      'serverInfo', JsonObjectOf(['name', Name, 'version', GMcpVersion])]);
    try
      Result := Answer.ToJSON(True);
    finally
      Answer.Free;
    end;
  end
  else if AMethod = 'ping' then
    Result := '{}'
  else if AMethod = 'tools/list' then
    Result := OnUi(function: string begin Result := McpToolsJson; end)
  else
  begin
    { tools/call }
    var Name := if Assigned(Params) then Params.S['name'] else '';
    var Arguments := if Assigned(Params) and Params.Contains('arguments') and (Params.Types['arguments'] = jdtObject) then
      Params.O['arguments'] else nil;
    var CommandId := '';
    var ArgsJson := '';
    if Name = 'commands' then
    begin
      var Query := if Assigned(Arguments) then Arguments.S['query'] else '';
      Exit(McpResult(OnUi(function: string begin Result := McpCommandsJson(Query); end), False));
    end
    else if Name = 'call' then
    begin
      CommandId := if Assigned(Arguments) then Arguments.S['command'] else '';
      if Assigned(Arguments) and Arguments.Contains('args') and (Arguments.Types['args'] = jdtObject) then
        ArgsJson := Arguments.O['args'].ToJSON(True);
    end
    else
    begin
      for var Tool in GMcpTools do
        if McpToolName(Tool.Id) = Name then
          CommandId := Tool.Id;
      if CommandId = '' then
        raise EJsonRpcParams.Create('no tool "' + Name + '"');
      if Assigned(Arguments) then
        ArgsJson := Arguments.ToJSON(True);
    end;
    try
      Result := McpResult(RunOnUi(CommandId, ArgsJson), False);
    except
      on E: Exception do
        Result := McpResult(E.Message, True);
    end;
  end;
end;

{ params.events: an array of patterns or one comma separated string; '' all }
function PatternsOf(AParams: TJsonObject): string;
begin
  Result := '';
  if not AParams.Contains('events') then
    Exit;
  if AParams.Types['events'] = jdtArray then
  begin
    var Items := AParams.A['events'];
    for var Index := 0 to Items.Count - 1 do
      Result := Result + (if Result = '' then '' else ',') + Items.S[Index];
  end
  else
    Result := AParams.S['events'];
end;

function HandleCommandRequest(const ARequest: string): string;
begin
  var Request := ParseJsonObject(ARequest);
  if Request = nil then
    Exit(ErrorResponse('null', -32700, 'not a JSON object'));
  try
  { the id as it came: a number or a string }
  var Id := 'null';
  if Request.Contains('id') then
    Id := if Request.Types['id'] = jdtString then JsonText(Request.S['id']) else Request.S['id'];
  var Method := Request.S['method'];
  if Method = '' then
    Exit(ErrorResponse(Id, -32600, 'no method'));
  { a notification (MCP's notifications/initialized ...): no answer }
  if not Request.Contains('id') and Method.StartsWith('notifications/') then
    Exit('');
  try
    if (Method = 'initialize') or (Method = 'ping') or (Method = 'tools/list') or (Method = 'tools/call') then
      Result := Format('{"jsonrpc":"2.0","id":%s,"result":%s}', [Id, McpRequest(Method, Request)])
    else if Method = 'ide/events' then
    begin
      var Since: Int64 := 0;
      var Patterns := '';
      var Timeout := 0;
      if Request.Contains('params') and (Request.Types['params'] = jdtObject) then
      begin
        var Params := Request.O['params'];
        if Params.Contains('since') then
          Since := Params.L['since'];
        Patterns := PatternsOf(Params);
        if Params.Contains('timeout') then
          Timeout := EnsureRange(Params.I['timeout'], 0, 30000);
      end;
      Result := Format('{"jsonrpc":"2.0","id":%s,"result":%s}', [Id, EventsSince(Since, Patterns, Timeout)]);
    end
    else if (Method = 'ide/subscribe') or (Method = 'ide/unsubscribe') then
    begin
      if GConnection = nil then
        Exit(ErrorResponse(Id, -32601, Method + ' needs a pipe or standard I/O connection (HTTP: ide/events)'));
      if Method = 'ide/subscribe' then
      begin
        var Patterns := '*';
        if Request.Contains('params') and (Request.Types['params'] = jdtObject) then
          Patterns := PatternsOf(Request.O['params']);
        GConnection.Subscribe(if Patterns = '' then '*' else Patterns);
      end
      else
        GConnection.Unsubscribe;
      Result := Format('{"jsonrpc":"2.0","id":%s,"result":{"last":%d}}', [Id, LastEventSeq]);
    end
    else if Method = 'ide/jobs' then
      Result := Format('{"jsonrpc":"2.0","id":%s,"result":%s}', [Id, JobsJson])
    else if (Method = 'ide/job/wait') or (Method = 'ide/job/cancel') then
    begin
      if not (Request.Contains('params') and (Request.Types['params'] = jdtObject) and Request.O['params'].Contains('job')) then
        Exit(ErrorResponse(Id, -32602, Method + ' needs params.job'));
      var Params := Request.O['params'];
      var Job := Params.I['job'];
      if JobJson(Job) = 'null' then
        Exit(ErrorResponse(Id, -32602, 'no job ' + IntToStr(Job)));
      if Method = 'ide/job/cancel' then
      begin
        var Cancelled := False;
        var Work: TThreadProcedure := procedure begin Cancelled := CancelJob(Job); end;
        if GetCurrentThreadId = MainThreadID then
          Work()
        else
          TThread.Synchronize(nil, Work);
        Exit(Format('{"jsonrpc":"2.0","id":%s,"result":{"cancelled":%s}}', [Id, BoolToStr(Cancelled, 'true', 'false')]));
      end;

      { the end waited for: each job.finished event until it is this one's, or the time is up }
      var Timeout := if Params.Contains('timeout') then EnsureRange(Params.I['timeout'], 0, 30000) else 30000;
      var Deadline := GetTickCount64 + UInt64(Timeout);
      var Seen := LastEventSeq;
      while not JobFinished(Job) and (GetTickCount64 < Deadline) do
      begin
        EventsSince(Seen, 'job.finished', Cardinal(Max(1, Int64(Deadline) - Int64(GetTickCount64))));
        Seen := LastEventSeq;
      end;
      Result := Format('{"jsonrpc":"2.0","id":%s,"result":%s}', [Id, JobJson(Job)]);
    end
    else if Method = 'ide/commands' then
      Result := Format('{"jsonrpc":"2.0","id":%s,"result":%s}', [Id, CommandsOnUi])
    else if Method = 'ide/call' then
    begin
      var CommandId := '';
      var ArgsJson := '';
      if Request.Contains('params') and (Request.Types['params'] = jdtObject) then
      begin
        var Params := Request.O['params'];
        CommandId := Params.S['command'];
        if Params.Contains('args') and (Params.Types['args'] = jdtObject) then
          ArgsJson := Params.O['args'].ToJSON(True);
      end;
      if CommandId = '' then
        Exit(ErrorResponse(Id, -32602, 'ide/call needs params.command'));
      Result := Format('{"jsonrpc":"2.0","id":%s,"result":%s}', [Id, RunOnUi(CommandId, ArgsJson)]);
    end
    else
      Result := ErrorResponse(Id, -32601, 'no method "' + Method + '"');
  except
    on E: EJsonRpcParams do
      Result := ErrorResponse(Id, -32602, E.Message);
    on E: Exception do
      Result := ErrorResponse(Id, -32000, E.Message);
  end;
  finally
    Request.Free;
  end;
end;

{ ---- a line protocol over a handle: read a line, answer a line ---- }

constructor TLineConnection.Create(AOutput: THandle);
begin
  inherited Create;
  Output := AOutput;
  Guard := TObject.Create;
  Wake := CreateEventW(nil, False, False, nil);
end;

destructor TLineConnection.Destroy;
begin
  CloseHandle(Wake);
  Guard.Free;
  inherited;
end;

function TLineConnection.WriteLine(const AText: string): Boolean;
begin
  var Answer := UTF8Encode(AText) + #10;
  var Written: DWORD := 0;
  Result := WriteFile(Output, PByte(PAnsiChar(Answer)), Length(Answer), @Written, nil);
end;

procedure TLineConnection.Queue(const AText: string);
begin
  System.TMonitor.Enter(Guard);
  try
    Pending := Pending + [AText];
  finally
    System.TMonitor.Exit(Guard);
  end;
  SetEvent(Wake);
end;

function TLineConnection.FlushPending: Boolean;
begin
  var Lines: TArray<string>;
  System.TMonitor.Enter(Guard);
  try
    Lines := Pending;
    Pending := nil;
  finally
    System.TMonitor.Exit(Guard);
  end;

  Result := True;
  for var Line in Lines do
    if not WriteLine(Line) then
      Exit(False);
end;

procedure TLineConnection.Subscribe(const APatterns: string);
begin
  Unsubscribe;
  { the closure holds a reference (Keep) and calls the object (Target): an interface is not the object's pointer }
  var Keep: ILineConnection := Self;
  var Target := Self;
  ListenerId := AddEventListener(APatterns, procedure(const AName, ADataJson: string)
    begin
      if Keep <> nil then
        Target.Queue(Format('{"jsonrpc":"2.0","method":"ide/event","params":{"seq":%d,"name":%s,"data":%s}}',
        [LastEventSeq, JsonValueText(AName), ADataJson]));
    end, Self);
end;

procedure TLineConnection.Unsubscribe;
begin
  if ListenerId <> 0 then
    RemoveEventListener(ListenerId);
  ListenerId := 0;
end;

procedure ServeLines(AInput, AOutput: THandle);
begin
  var Connection := TLineConnection.Create(AOutput);
  var Held: ILineConnection := Connection;
  GConnection := Connection;
  try
  var Pending: RawByteString := '';
  var Buffer: array[0..4095] of AnsiChar;
  while not GStopping do
  begin
    { nothing to read yet: the queued events written meanwhile (a pipe; other handles just read) }
    var Available: DWORD := 0;
    if PeekNamedPipe(AInput, nil, 0, nil, @Available, nil) and (Available = 0) then
    begin
      if not Connection.FlushPending then
        Break;
      WaitForSingleObject(Connection.Wake, 50);
      Continue;
    end;

    var Count: DWORD := 0;
    if not ReadFile(AInput, PByte(@Buffer[0]), SizeOf(Buffer), @Count, nil) or (Count = 0) then
      Break;
    var Chunk: RawByteString;
    SetString(Chunk, PAnsiChar(@Buffer[0]), Count);
    Pending := Pending + Chunk;
    var LineEnd := Pos(#10, Pending);
    while LineEnd > 0 do
    begin
      var Line := Copy(Pending, 1, LineEnd - 1);
      System.Delete(Pending, 1, LineEnd);
      if (Line <> '') and (Line[Length(Line)] = #13) then
        SetLength(Line, Length(Line) - 1);
      if Trim(string(Line)) <> '' then
      begin
        var Reply := HandleCommandRequest(UTF8ToString(Line));
        { a notification: nothing back }
        if (Reply <> '') and not Connection.WriteLine(Reply) then
          Exit;
      end;
      LineEnd := Pos(#10, Pending);
    end;
  end;
  finally
    GConnection := nil;
    Connection.Unsubscribe;
    Held := nil;
  end;
end;

{ ---- named pipe: one thread per connection ---- }

procedure ServeConnection(APipe: THandle);
begin
  TThread.CreateAnonymousThread(procedure
    begin
      try
        ServeLines(APipe, APipe);
      finally
        FlushFileBuffers(APipe);
        DisconnectNamedPipe(APipe);
        CloseHandle(APipe);
      end;
    end).Start;
end;

function CommandPipeName(const APrefix: string): string;
begin
  Result := APrefix + '-' + IntToStr(GetCurrentProcessId);
end;

procedure StartCommandPipe(const AName: string);
begin
  GPipeName := AName;
  var FullName := UnicodeString('\\.\pipe\' + AName);
  TThread.CreateAnonymousThread(procedure
    begin
      while not GStopping do
      begin
        var Pipe := CreateNamedPipeW(PWideChar(FullName), PIPE_ACCESS_DUPLEX,
          PIPE_TYPE_BYTE or PIPE_READMODE_BYTE or PIPE_WAIT or PIPE_REJECT_REMOTE_CLIENTS,
          PIPE_UNLIMITED_INSTANCES, 65536, 65536, 0, nil);
        if Pipe = INVALID_HANDLE_VALUE then
          Exit;
        if ConnectNamedPipe(Pipe, nil) or (GetLastError = ERROR_PIPE_CONNECTED) then
        begin
          if GStopping then
          begin
            CloseHandle(Pipe);
            Exit;
          end;
          ServeConnection(Pipe);
        end
        else
          CloseHandle(Pipe);
      end;
    end).Start;
end;

procedure StartCommandStdio;
begin
  var Input := GetStdHandle(STD_INPUT_HANDLE);
  var Output := GetStdHandle(STD_OUTPUT_HANDLE);
  if (Input = 0) or (Input = INVALID_HANDLE_VALUE) or (Output = 0) or (Output = INVALID_HANDLE_VALUE) then
    Exit;
  TThread.CreateAnonymousThread(procedure begin ServeLines(Input, Output); end).Start;
end;

{ ---- local HTTP ---- }

function StartCommandHttp(APort: Word): Word;
begin
  if GHttpToken = '' then
    GHttpToken := (TGUID.NewGuid.ToString + TGUID.NewGuid.ToString).Replace('{', '').Replace('}', '').Replace('-', '');
  { 0: the first free port of 48700..48799 }
  var First := if APort = 0 then 48700 else APort;
  var Last := if APort = 0 then 48799 else APort;
  for var Port := First to Last do
  begin
    var Server: IHttpServer := THttpServer.Create(2, False);
    Server.Post('/rpc', procedure(const ARequest: IHttpRequest; const AResponse: IHttpResponse; var AHandled: Boolean)
      begin
        AHandled := True;
        { a page in a browser can send here too (it cannot read the answer): it has an Origin and no token }
        var Refused := if ARequest.Header['Origin'] <> '' then 403
          else if ARequest.Header['Authorization'] <> 'Bearer ' + GHttpToken then 401 else 0;
        if Refused <> 0 then
        begin
          AResponse.StatusCode := Refused;
          AResponse.Send('');
          Exit;
        end;
        { the body read on the IO thread; the request handled on a thread of its own - a command can wait on the
          screen's thread, and the IO threads carry the other connections }
        var Body := THttpMiddleware.GetBodyString(ARequest);
        TThread.CreateAnonymousThread(procedure
          begin
            var Reply := '';
            try
              Reply := HandleCommandRequest(Body);
            except
              on E: Exception do
                Reply := '';
            end;
            AResponse.StatusCode := if Reply = '' then 202 else 200;
            AResponse.ContentType := 'application/json; charset=utf-8';
            AResponse.Send(Reply);
          end).Start;
      end);
    { (an exclusive bind: a port another program holds is not shared) }
    Server.Listen('127.0.0.1', Port);
    Server.Start;
    if Server.Active then
    begin
      GHttpServer := Server;
      GHttpPort := Port;
      Exit(Port);
    end;
    Server.Stop;
  end;
  raise Exception.CreateFmt('no free port for the command server (%d..%d)', [First, Last]);
end;

{ ---- the instance file ---- }

function CommandInstanceFile(const AKind: string): string;
begin
  Result := IncludeTrailingPathDelimiter(GetEnvironmentVariable('LOCALAPPDATA')) + 'Lumi\' + AKind + '\' +
    IntToStr(GetCurrentProcessId) + '.json';
end;

{ a program that was killed leaves its file, and Windows gives its number to another one: the files of programs that
  run no more go }
procedure RemoveEndedInstances(const AFolder: string);
begin
  var Found: TSearchRec;
  if FindFirst(AFolder + '*.json', faAnyFile, Found) <> 0 then
    Exit;
  try
    repeat
      var ProcessId := StrToIntDef(ChangeFileExt(Found.Name, ''), 0);
      if ProcessId = 0 then
        Continue;
      var Process := OpenProcess(PROCESS_QUERY_LIMITED_INFORMATION, False, ProcessId);
      if Process = 0 then
      begin
        { (another user's: there, but not to be opened) }
        if GetLastError = ERROR_INVALID_PARAMETER then
          SysUtils.DeleteFile(AFolder + Found.Name);
        Continue;
      end;
      var ExitCode: DWORD := 0;
      if GetExitCodeProcess(Process, ExitCode) and (ExitCode <> DWORD(STILL_ACTIVE)) then
        SysUtils.DeleteFile(AFolder + Found.Name);
      CloseHandle(Process);
    until FindNext(Found) <> 0;
  finally
    FindClose(Found);
  end;
end;

procedure RegisterCommandInstance(const AKind: string);
begin
  GInstanceFile := CommandInstanceFile(AKind);
  ForceDirectories(ExtractFilePath(GInstanceFile));
  RemoveEndedInstances(ExtractFilePath(GInstanceFile));
  var Lines := TStringList.Create;
  try
    Lines.Text := Format('{"pid":%d,"pipe":%s,"http":%d,"token":%s,"program":%s}', [GetCurrentProcessId,
      JsonText(if GPipeName <> '' then '\\.\pipe\' + GPipeName else ''), GHttpPort, JsonText(GHttpToken), JsonText(ParamStr(0))]);
    Lines.WriteBOM := False;
    Lines.SaveToFile(GInstanceFile, TEncoding.UTF8);
  finally
    Lines.Free;
  end;
end;

procedure StopCommandServers;
begin
  GStopping := True;
  if GInstanceFile <> '' then
    SysUtils.DeleteFile(GInstanceFile);
  GInstanceFile := '';
  { the waiting pipe thread: a connection of our own lets it see the stop }
  if GPipeName <> '' then
  begin
    var Wake := CreateFileW(PWideChar(UnicodeString('\\.\pipe\' + GPipeName)), GENERIC_READ or GENERIC_WRITE, 0, nil,
      OPEN_EXISTING, 0, 0);
    if Wake <> INVALID_HANDLE_VALUE then
      CloseHandle(Wake);
  end;
  if Assigned(GHttpServer) then
    GHttpServer.Stop;
  GHttpServer := nil;
end;

finalization
  StopCommandServers;

end.
