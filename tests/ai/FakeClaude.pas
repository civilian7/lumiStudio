unit FakeClaude;

{ This test program as a pretended claude.exe: started again by the provider, it writes down how it was called and says
  what the real one said (Claude Code 2.1.356 against a server of our own, shortened). }

interface

const
  { what to say; set, the program is claude }
  ScriptVariable = 'LUMI_FAKE_CLAUDE';
  { where to write the arguments, the environment and the input }
  RecordVariable = 'LUMI_FAKE_CLAUDE_RECORD';

{ True when it was: the program ends }
function RanAsClaude: Boolean;

implementation

uses
  System.SysUtils,
  System.Classes,
  System.IOUtils,
  {$IFDEF MSWINDOWS}
  Winapi.Windows;
  {$ELSE}
  System.Process;
  {$ENDIF}

{$IFDEF MSWINDOWS}
type
  TArguments = array[0..255] of PWideChar;
  PArguments = ^TArguments;

function CommandLineToArgvW(ACommandLine: PWideChar; var ACount: Integer): PArguments; stdcall; external 'shell32.dll';
{$ENDIF}

procedure Say(const ALine: string);
begin
  var Bytes := TEncoding.UTF8.GetBytes(ALine + #10);
  FileWrite(StdOutputHandle, Bytes[0], Length(Bytes));
end;

procedure SayError(const AFields, AResultFields: string);
begin
  Say('{"type":"assistant","message":{"model":"<synthetic>","content":[{"type":"text","text":"words"}]},' + AFields + '}');
  Say('{"type":"result","subtype":"success","is_error":true,"modelUsage":{},"result":"words",' + AResultFields + '}');
  ExitCode := 1;
end;

function RanAsClaude: Boolean;
const
  Used = '"modelUsage":{"claude-test-1":{"inputTokens":25,"outputTokens":15,"cacheReadInputTokens":4,"cacheCreationInputTokens":3},' +
    '"claude-test-0":{"inputTokens":1,"outputTokens":1,"cacheReadInputTokens":0,"cacheCreationInputTokens":0}}';
  Spoke = '{"type":"assistant","message":{"model":"claude-test-1","content":[{"type":"text","text":"Hello"}]},"request_id":"req_1"}';
begin
  var Script := GetEnvironmentVariable(ScriptVariable);
  Result := Script <> '';
  if not Result then
    Exit;

  { the child of a cancelled run: stays until it is ended }
  if Script = 'child' then
  begin
    Sleep(20000);
    Exit;
  end;

  var Input := autofree TMemoryStream.Create;
  var Buffer: TBytes;
  SetLength(Buffer, 65536);
  repeat
    var Count := FileRead(StdInputHandle, Buffer[0], Length(Buffer));
    if Count <= 0 then
      Break;
    Input.WriteBuffer(Buffer[0], Count);
  until False;

  var Called := autofree TStringList.Create;
  Called.LineBreak := #13#10;
  {$IFDEF MSWINDOWS}
  { by the C runtime's rules, as claude.exe reads them; ParamStr does not know \" }
  var ArgumentCount: Integer := 0;
  var Arguments := CommandLineToArgvW(GetCommandLineW, ArgumentCount);
  for var I := 1 to ArgumentCount - 1 do
    Called.Add('arg=' + string(Arguments[I]));
  {$ELSE}
  for var I := 1 to ParamCount do
    Called.Add('arg=' + ParamStr(I));
  {$ENDIF}
  for var Name in ['ANTHROPIC_API_KEY', 'ANTHROPIC_AUTH_TOKEN', 'CLAUDECODE', 'CLAUDE_CONFIG_DIR',
    'CLAUDE_CODE_MAX_OUTPUT_TOKENS'] do
    Called.Add('env ' + Name + '=' + GetEnvironmentVariable(Name));
  Called.Add('dir=' + GetCurrentDir);
  var Text: TBytes;
  SetLength(Text, Input.Size);
  if Input.Size > 0 then
    Move(Input.Memory^, Text[0], Input.Size);
  Called.Add('input=' + TEncoding.UTF8.GetString(Text));
  if GetEnvironmentVariable(RecordVariable) <> '' then
    TFile.WriteAllText(GetEnvironmentVariable(RecordVariable), Called.Text, TEncoding.UTF8);

  if Script = 'signedin' then
    Say('{'#10'  "loggedIn": true,'#10'  "authMethod": "claude.ai",'#10'  "email": "someone@example.test"'#10'}')
  else if Script = 'signedout' then
  begin
    Say('{'#10'  "loggedIn": false,'#10'  "authMethod": "none"'#10'}');
    ExitCode := 1;
  end
  else if Script = 'silent' then
  begin
    {$IFDEF MSWINDOWS}
    SetEnvironmentVariableW(ScriptVariable, 'child');
    var Startup := Default(TStartupInfoW);
    Startup.cb := SizeOf(Startup);
    var Child: TProcessInformation;
    var CommandLine := '"' + ParamStr(0) + '"';
    UniqueString(CommandLine);
    CreateProcessW(nil, PWideChar(CommandLine), nil, nil, False, 0, nil, nil, Startup, Child);
    var ChildId := Child.dwProcessId;
    {$ELSE}
    var Options := TProcOptions.Create;
    Options.PutEnv(ScriptVariable, 'child');
    var Child := autofree TProcess.Create(ParamStr(0), [], Options);
    Child.Start;
    var ChildId := Child.Pid;
    {$ENDIF}
    { the test reads the same file over and over: no writing while it is open there }
    for var I := 1 to 200 do
      try
        TFile.WriteAllText(GetEnvironmentVariable(RecordVariable), IntToStr(ChildId));
        Break;
      except
        on EStreamError do
          Sleep(10);
      end;
    Sleep(20000);
  end
  else if Script = 'broken' then
  begin
    Say('not JSON');
    WriteLn(ErrOutput, 'error: unknown option');
    ExitCode := 1;
  end
  else
  begin
    Say('{"type":"system","subtype":"init","tools":[],"mcp_servers":[]}');
    if Script = 'text' then
    begin
      Say('{"type":"stream_event","event":{"type":"content_block_delta","index":0,"delta":{"type":"text_delta","text":"안"}}}');
      Say('{"type":"stream_event","event":{"type":"content_block_delta","index":0,"delta":{"type":"text_delta","text":"녕"}}}');
      Say(Spoke);
      Say('{"type":"result","subtype":"success","is_error":false,"api_error_status":null,"stop_reason":"end_turn","result":"안녕",' + Used + '}');
    end
    else if Script = 'json' then
    begin
      Say(Spoke);
      Say('{"type":"result","subtype":"success","is_error":false,"stop_reason":"tool_use","result":"x","structured_output":{"total":11000,"vat":null},' + Used + '}');
    end
    else if Script = 'nojson' then
      Say('{"type":"result","subtype":"success","is_error":false,"stop_reason":"end_turn","result":"Hello",' + Used + '}')
    else if Script = 'badjson' then
    begin
      Say('{"type":"result","subtype":"error_max_structured_output_retries","is_error":true,"stop_reason":"tool_use","errors":["Failed after 5 attempts"],' + Used + '}');
      ExitCode := 1;
    end
    else if Script = 'max' then
      SayError('"error":"max_output_tokens"', '"stop_reason":"stop_sequence","api_error_status":null,"api_error":"max_output_tokens"')
    else if Script = 'refusal' then
      SayError('"error":"invalid_request"', '"stop_reason":"refusal","api_error_status":null')
    else if Script = 'nologin' then
      SayError('"error":"authentication_failed"', '"stop_reason":"stop_sequence","api_error_status":null,"api_error":"no_credential"')
    else if Script = 'offline' then
      SayError('"error":"server_error"', '"stop_reason":"stop_sequence","api_error_status":null,"api_error":"connection_failed"')
    else if Script = '401' then
      SayError('"error":"authentication_failed","api_error_type":"authentication_error"', '"stop_reason":"stop_sequence","api_error_status":401')
    else if Script = '402' then
      SayError('"error":"unknown","api_error_type":"billing_error"', '"stop_reason":"stop_sequence","api_error_status":402')
    else if Script = '400' then
      SayError('"error":"unknown","api_error_type":"invalid_request_error"', '"stop_reason":"stop_sequence","api_error_status":400')
    else if Script = '429' then
      SayError('"error":"rate_limit","api_error_type":"rate_limit_error"', '"stop_reason":"stop_sequence","api_error_status":429')
    else if Script = '529' then
      SayError('"error":"server_error","api_error_type":"overloaded_error"', '"stop_reason":"stop_sequence","api_error_status":529');
  end;
end;

end.
