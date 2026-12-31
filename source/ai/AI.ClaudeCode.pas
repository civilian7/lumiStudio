unit AI.ClaudeCode;

{ Claude behind AI.Client through the Claude Code on this machine (claude -p): the question goes to the program the user
  installed and signed in to themselves, with their account. No key is asked for, and the sign-in is neither read nor
  kept here.

  For one's own machine and tools. Before an application that others use builds on it, read what Anthropic allows:
  https://code.claude.com/docs/en/legal-and-compliance (an application of a third party may not send requests through
  its users' plans on their behalf; AI.Claude with an API key is the way meant for it).

  What differs from AI.Claude:
  - The program is started for every question (a second or so), and adds a few lines about this machine - folder,
    Windows version - to it.
  - It tries again by itself, so an answer's Attempts is 1. An answer cut at MaxTokens it has continued up to three
    times, each time billed.
  - With AnswerSchema, OnText gets nothing: the answer comes in one piece.
  - The question's pictures and documents together may take 10 MB as base64; the instructions and the schema go on the
    command line, about 32,000 characters. Beyond that: aoInvalid, and nothing is started.
  - A plan's used-up limit cannot be told from a busy service: aoBusy. }

interface

{$REGION 'uses'}
uses
  System.SysUtils,

  AI.Client;
{$ENDREGION}

type
  TClaudeCodeProvider = class(TInterfacedObject, IAiProvider)
  strict private
    FExecutablePath: string;
    { the runs under way; they hold it, not the provider }
    FRuns: IInterface;
    function Start(const AArguments: TArray<string>; const AInput: string; AMaxTokens: Integer; AIsKeyCheck,
      AWantsJson: Boolean; const AOnText: TAiTextProc; const AOnDone: TAiAttemptProc): IAiSending;
  public
    const
      StandardModel = 'claude-opus-5-6';

    constructor Create;
    destructor Destroy; override;
    function Send(const AQuestion: TAiQuestion; const AOnText: TAiTextProc; const AOnDone: TAiAttemptProc): IAiSending;
    { is the user signed in? Nothing is asked of the service }
    function CheckKey(const AOnDone: TAiAttemptProc): IAiSending;
    function DefaultModel: string;

    { claude.exe (on Linux claude) on PATH, or where its installer puts it; '' when there is none }
    class function FindExecutable: string; static;

    { '' (the default): FindExecutable, with every question }
    property ExecutablePath: string read FExecutablePath write FExecutablePath;
  end;

implementation

{$REGION 'uses'}
uses
  System.Classes,
  System.SyncObjs,
  System.IOUtils,

  {$IFDEF MSWINDOWS}
  Winapi.Windows,
  {$ENDIF}

  System.Json,
  System.Base64,
  System.Process,
  AI.Claude;
{$ENDREGION}

const
  { the program's own limit is 10 MB }
  LargestInput = 10000000;
  { Windows' is 32,767, with the end }
  LongestCommandLine = 32000;
  EffortNames: array[TAiEffort] of string = ('low', 'medium', 'high', 'xhigh', 'max');
  { a key left in the environment would be billed in place of the user's sign-in; the others tell a claude started
    from another one that it is part of that session }
  LeftOutVariables: array[0..5] of string = ('ANTHROPIC_API_KEY', 'ANTHROPIC_AUTH_TOKEN', 'CLAUDECODE',
    'CLAUDE_CODE_CHILD_SESSION', 'CLAUDE_CODE_SESSION_ID', 'CLAUDE_CODE_ENTRYPOINT');

type
  IRunCount = interface
    ['{6E1B7C52-90A4-4C0B-8E0C-3E5B0D9C2F66}']
    procedure Enter;
    procedure Leave;
    procedure WaitForNone;
  end;

  TRunCount = class(TInterfacedObject, IRunCount)
  strict private
    FCount: Integer;
  public
    procedure Enter;
    procedure Leave;
    procedure WaitForNone;
  end;

  { one run of the program, on its own thread }
  TClaudeRun = class(TInterfacedObject, IAiSending)
  strict private
    FLock: TCriticalSection;
    FProcess: TProcess;
    FCancelled: Boolean;
    FOnText: TAiTextProc;
    FWantsJson: Boolean;
    FHasEnded: Boolean;
    FModel: string;
    FRequestId: string;
    { of the last message, when that is an error }
    FErrorKind: string;
    FErrorType: string;
    FAttempt: TAiAttempt;
    procedure ReadLine(const ALine: string);
    procedure ReadResult(AResult: TJsonObject);
    function FailedAttempt(AResult: TJsonObject): TAiAttempt;
  public
    constructor Create(AWantsJson: Boolean; const AOnText: TAiTextProc);
    destructor Destroy; override;
    function Run(const AExecutable: string; const AArguments: TArray<string>; const AInput: string;
      AMaxTokens: Integer; AIsKeyCheck: Boolean): TAiAttempt;
    procedure Cancel;
  end;

{ this program's environment without the variables left out }
function EnvironmentForClaude: TArray<string>;
begin
  Result := nil;
  {$IFDEF MSWINDOWS}
  var Block := GetEnvironmentStringsW;
  if Block = nil then
    Exit;

  try
    var Entry := Block;
    while Entry^ <> #0 do
    begin
      var Line: string := Entry;
      Inc(Entry, Length(Line) + 1);

      { "=C:=C:\..." are cmd's own }
      var IsLeftOut := Line.StartsWith('=');
      for var Name in LeftOutVariables do
        IsLeftOut := IsLeftOut or Line.StartsWith(Name + '=', True);
      if not IsLeftOut then
        Result := Result + [Line];
    end;
  finally
    FreeEnvironmentStringsW(Block);
  end;
  {$ELSE}
  for var I := 1 to GetEnvironmentVariableCount do
  begin
    var Line := GetEnvironmentString(I);
    var IsLeftOut := Line = '';
    for var Name in LeftOutVariables do
      IsLeftOut := IsLeftOut or Line.StartsWith(Name + '=');
    if not IsLeftOut then
      Result := Result + [Line];
  end;
  {$ENDIF}
end;

{ an empty folder to run in: the program tells the model of the folder it is in }
function WorkFolder: string;
begin
  Result := TPath.Combine(TPath.GetTempPath, 'lumi-claude');
  ForceDirectories(Result);
end;

function StringOf(AObject: TJsonObject; const AName: string): string;
begin
  Result := if AObject.Types[AName] = jdtString then AObject.S[AName] else '';
end;

{$REGION 'TRunCount'}

procedure TRunCount.Enter;
begin
  TInterlocked.Increment(FCount);
end;

procedure TRunCount.Leave;
begin
  TInterlocked.Decrement(FCount);
end;

procedure TRunCount.WaitForNone;
begin
  var GiveUpAt: UInt64 := GetTickCount64 + 5000;
  while (TInterlocked.CompareExchange(FCount, 0, 0) > 0) and (GetTickCount64 < GiveUpAt) do
    Sleep(1);
end;

{$ENDREGION}

{$REGION 'TClaudeRun'}

constructor TClaudeRun.Create(AWantsJson: Boolean; const AOnText: TAiTextProc);
begin
  inherited Create;
  FLock := TCriticalSection.Create;
  FWantsJson := AWantsJson;
  FOnText := AOnText;
end;

destructor TClaudeRun.Destroy;
begin
  FLock.Free;
  inherited;
end;

procedure TClaudeRun.Cancel;
begin
  FLock.Enter;
  try
    FCancelled := True;
    { the whole tree: what it started goes with it }
    if FProcess <> nil then
      FProcess.Terminate;
  finally
    FLock.Leave;
  end;
end;

{ told apart by the fields, never by the words: they change }
function TClaudeRun.FailedAttempt(AResult: TJsonObject): TAiAttempt;
begin
  var StatusCode := if AResult.Types['api_error_status'] in [jdtInt, jdtLong] then AResult.I['api_error_status'] else 0;
  var ErrorName := StringOf(AResult, 'api_error');
  var MayRetry: Boolean;
  var Outcome: TAiOutcome;

  if StringOf(AResult, 'stop_reason') = 'refusal' then
    Outcome := aoRefused
  else if (ErrorName = 'max_output_tokens') or (FErrorKind = 'max_output_tokens') then
    Outcome := aoTruncated
  else if StringOf(AResult, 'subtype') = 'error_max_structured_output_retries' then
    Outcome := aoSchemaFailed
  else if (ErrorName = 'no_credential') or (FErrorKind = 'authentication_failed') or
    (FErrorKind = 'oauth_org_not_allowed') or (FErrorKind = 'account_on_hold') then
    Outcome := aoKeyRejected
  else if FErrorKind = 'billing_error' then
    Outcome := aoNoCredit
  else if ErrorName = 'connection_failed' then
    Outcome := aoOffline
  else if StatusCode <> 0 then
    Outcome := ClaudeOutcome(StatusCode, FErrorType, '', MayRetry)
  else if (FErrorKind = 'rate_limit') or (FErrorKind = 'overloaded') or (FErrorKind = 'server_error') then
    Outcome := aoBusy
  else
    Outcome := aoInvalid;

  var Words := StringOf(AResult, 'result');
  if (Words = '') and (AResult.Types['errors'] = jdtArray) and (AResult.A['errors'].Count > 0) then
    Words := AResult.A['errors'].S[0];
  { the program has tried again already }
  Result := TAiAttempt.Failed(Outcome, Words);
  Result.StatusCode := StatusCode;
end;

procedure TClaudeRun.ReadResult(AResult: TJsonObject);
begin
  FHasEnded := True;

  { "subtype" is "success" for an error of the service too }
  if AResult.B['is_error'] or (StringOf(AResult, 'stop_reason') = 'refusal') then
    FAttempt := FailedAttempt(AResult)
  else if not FWantsJson then
  begin
    FAttempt := TAiAttempt.Failed(aoDone, '');
    FAttempt.Text := StringOf(AResult, 'result');
  end
  else if AResult.Types['structured_output'] = jdtObject then
  begin
    FAttempt := TAiAttempt.Failed(aoDone, '');
    FAttempt.Text := AResult.O['structured_output'].ToJSON;
  end
  else
    FAttempt := TAiAttempt.Failed(aoSchemaFailed, 'The answer is not in the asked shape');

  { "usage" leaves out some of the turns when it fails; this has them all }
  if AResult.Types['modelUsage'] = jdtObject then
  begin
    var Models := AResult.O['modelUsage'];
    for var I := 0 to Models.Count - 1 do
    begin
      var Used := Models.O[Models.Names[I]];
      Inc(FAttempt.Usage.InputTokens, Used.L['inputTokens']);
      Inc(FAttempt.Usage.OutputTokens, Used.L['outputTokens']);
      Inc(FAttempt.Usage.CacheReadTokens, Used.L['cacheReadInputTokens']);
      Inc(FAttempt.Usage.CacheWriteTokens, Used.L['cacheCreationInputTokens']);
    end;
  end;
end;

{ one line, one event; those it does not know are passed over }
procedure TClaudeRun.ReadLine(const ALine: string);
begin
  var Event := autofree ParseJsonObject(ALine);
  if Event = nil then
    Exit;

  var Kind := StringOf(Event, 'type');
  if Kind = 'result' then
    ReadResult(Event)
  else if Kind = 'assistant' then
  begin
    FErrorKind := StringOf(Event, 'error');
    FErrorType := StringOf(Event, 'api_error_type');
    if StringOf(Event, 'request_id') <> '' then
      FRequestId := StringOf(Event, 'request_id');
    { the program's own messages have no model }
    var ModelName := StringOf(Event.O['message'], 'model');
    if (ModelName <> '') and not ModelName.StartsWith('<') then
      FModel := ModelName;
  end
  else if (Kind = 'stream_event') and Assigned(FOnText) and (Event.Types['event'] = jdtObject) then
  begin
    var Part := Event.O['event'];
    if (StringOf(Part, 'type') = 'content_block_delta') and (StringOf(Part.O['delta'], 'type') = 'text_delta') then
      FOnText(StringOf(Part.O['delta'], 'text'));
  end;
end;

function TClaudeRun.Run(const AExecutable: string; const AArguments: TArray<string>; const AInput: string;
  AMaxTokens: Integer; AIsKeyCheck: Boolean): TAiAttempt;
begin
  var Options := TProcOptions.Create;
  Options.Encoding := peUtf8;
  Options.Env := EnvironmentForClaude;
  Options.ReplaceEnv := True;
  Options.WorkDir := WorkFolder;
  if not AIsKeyCheck then
  begin
    Options.PutEnv('CLAUDE_CODE_MAX_OUTPUT_TOKENS', IntToStr(AMaxTokens));
    { three times in all, as the client does where it sends itself }
    Options.PutEnv('CLAUDE_CODE_MAX_RETRIES', '2');
  end;

  var Process := autofree TProcess.Create(AExecutable, AArguments, Options);
  FLock.Enter;
  try
    if FCancelled then
      Exit(TAiAttempt.Failed(aoCancelled, 'Cancelled'));
    try
      Process.Start;
    except
      on E: Exception do
        Exit(TAiAttempt.Failed(aoNotInstalled, E.Message));
    end;
    FProcess := Process;
  finally
    FLock.Leave;
  end;

  var Output := '';
  try
    try
      if AInput <> '' then
        Process.WriteLine(AInput);
    except
      { it ended before it read all: what it says tells why }
      on EProcessError do;
    end;
    Process.CloseInput;

    var Line: string;
    while Process.ReadLine(Line, INFINITE) do
      if AIsKeyCheck then
        Output := Output + Line + #10
      else
        ReadLine(Line);
    Process.WaitFor(5000);
  finally
    FLock.Enter;
    try
      FProcess := nil;
    finally
      FLock.Leave;
    end;
  end;

  if AIsKeyCheck then
  begin
    { the user's address is in there: nothing of it goes on }
    var Status := autofree ParseJsonObject(Output);
    if Status = nil then
      Exit(TAiAttempt.Failed(aoInvalid, 'claude auth status gave no answer that can be read'));
    if not Status.B['loggedIn'] then
      Exit(TAiAttempt.Failed(aoKeyRejected, 'Claude Code is not signed in'));
    Exit(TAiAttempt.Failed(aoDone, ''));
  end;

  if not FHasEnded then
    FAttempt := TAiAttempt.Failed(aoInvalid, Trim(Format('claude ended with %d and no result. %s',
      [Process.ExitCode, Copy(Trim(Process.StdErrText), 1, 500)])));
  FAttempt.Model := FModel;
  FAttempt.RequestId := FRequestId;
  Result := FAttempt;
end;

{$ENDREGION}

{$REGION 'TClaudeCodeProvider'}

constructor TClaudeCodeProvider.Create;
begin
  inherited Create;
  FRuns := TRunCount.Create;
end;

{ the client has cancelled them; their threads are to be gone before the application is }
destructor TClaudeCodeProvider.Destroy;
begin
  if FRuns <> nil then
    (FRuns as IRunCount).WaitForNone;
  inherited;
end;

function TClaudeCodeProvider.DefaultModel: string;
begin
  Result := StandardModel;
end;

{ the folders of PATH only, not the current one: a claude.exe lying beside a document is not the user's. A claude.cmd
  is not taken: cmd reads the arguments its own way }
class function TClaudeCodeProvider.FindExecutable: string;
const
  ProgramName = {$IFDEF MSWINDOWS}'claude.exe'{$ELSE}'claude'{$ENDIF};
begin
  for var Folder in GetEnvironmentVariable('PATH').Split([TPath.PathSeparator]) do
  begin
    var Name := Trim(Folder).Trim(['"']);
    if (Name <> '') and not TPath.IsRelativePath(Name) and FileExists(TPath.Combine(Name, ProgramName)) then
      Exit(TPath.Combine(Name, ProgramName));
  end;

  Result := TPath.Combine(GetEnvironmentVariable({$IFDEF MSWINDOWS}'USERPROFILE'{$ELSE}'HOME'{$ENDIF}),
    TPath.Combine('.local', TPath.Combine('bin', ProgramName)));
  if not FileExists(Result) then
    Result := '';
end;

function TClaudeCodeProvider.Start(const AArguments: TArray<string>; const AInput: string; AMaxTokens: Integer;
  AIsKeyCheck, AWantsJson: Boolean; const AOnText: TAiTextProc; const AOnDone: TAiAttemptProc): IAiSending;
begin
  Result := nil;
  var Executable := if FExecutablePath <> '' then FExecutablePath else FindExecutable;
  if (Executable = '') or not FileExists(Executable) then
  begin
    AOnDone(TAiAttempt.Failed(aoNotInstalled, 'Claude Code is not on this machine'));
    Exit;
  end;

  if Length(BuildCmdLine(Executable, AArguments)) > LongestCommandLine then
  begin
    AOnDone(TAiAttempt.Failed(aoInvalid, 'The instructions and the schema are too long for a command line'));
    Exit;
  end;

  var OnDone := AOnDone;
  var Arguments := AArguments;
  var Input := AInput;
  var Runs := FRuns as IRunCount;
  var Run := TClaudeRun.Create(AWantsJson, AOnText);
  Result := Run;
  var Kept: IAiSending := Run;
  Runs.Enter;
  TThread.CreateAnonymousThread(
    procedure
    begin
      try
        var Attempt: TAiAttempt;
        try
          Attempt := (Kept as TClaudeRun).Run(Executable, Arguments, Input, AMaxTokens, AIsKeyCheck);
        except
          on E: Exception do
            Attempt := TAiAttempt.Failed(aoInvalid, Format('%s: %s', [E.ClassName, E.Message]));
        end;
        OnDone(Attempt);
      finally
        Runs.Leave;
      end;
    end).Start;
end;

{ Claude Code takes one user's message and would keep a conversation only on disk, in a session of its own: what was said
  before goes in front of the question, told apart by tags }
function PartsWithEarlier(const AQuestion: TAiQuestion): TArray<TAiPart>;
begin
  if AQuestion.Earlier = nil then
    Exit(AQuestion.Parts);

  Result := [TAiPart.OfText('This conversation goes on. <earlier> holds what was said so far, the oldest first; ' +
    'answer <message> only, without the tags.' + #10#10 + '<earlier>')];
  for var Turn in AQuestion.Earlier do
  begin
    var Tag := if Turn.FromModel then 'you' else 'user';
    Result := Result + [TAiPart.OfText('<' + Tag + '>')] + Turn.Parts + [TAiPart.OfText('</' + Tag + '>')];
  end;
  Result := Result + [TAiPart.OfText('</earlier>' + #10#10 + '<message>')] + AQuestion.Parts + [TAiPart.OfText('</message>')];
end;

function TClaudeCodeProvider.Send(const AQuestion: TAiQuestion; const AOnText: TAiTextProc;
  const AOnDone: TAiAttemptProc): IAiSending;
begin
  var Input := autofree TStringBuilder.Create;
  Input.Append('{"type":"user","message":{"role":"user","content":[');
  var Parts := PartsWithEarlier(AQuestion);
  for var I := 0 to High(Parts) do
  begin
    if I > 0 then
      Input.Append(',');
    if Parts[I].Kind = apText then
      Input.Append('{"type":"text","text":' + JsonValueText(Parts[I].Text) + '}')
    else
    begin
      Input.Append('{"type":"' + (if Parts[I].Kind = apPdf then 'document' else 'image') +
        '","source":{"type":"base64","media_type":"' + Parts[I].MediaType + '","data":"');
      Input.Append(TEncoding.ASCII.GetString(TBase64.EncodeToBytes(Parts[I].Data, False, True)));
      Input.Append('"}}');
    end;
  end;
  Input.Append(']}}');

  var InputText := Input.ToString;
  if TEncoding.UTF8.GetByteCount(InputText) > LargestInput then
  begin
    AOnDone(TAiAttempt.Failed(aoInvalid, 'The question is larger than Claude Code takes (10 MB)'));
    Exit(nil);
  end;

  { no tools, no servers, nothing of the user's own settings for coding, nothing kept on disk }
  var Arguments: TArray<string> := ['-p', '--safe-mode', '--tools', '', '--strict-mcp-config', '--no-session-persistence',
    '--input-format', 'stream-json', '--output-format', 'stream-json', '--verbose',
    '--model', AQuestion.Model, '--effort', EffortNames[AQuestion.Effort],
    { always: without it the model is told it is a coding assistant }
    '--system-prompt', if AQuestion.Instructions <> '' then AQuestion.Instructions else 'Answer the user''s question.'];
  if AQuestion.Schema <> '' then
    Arguments := Arguments + ['--json-schema', AQuestion.Schema];

  var OnText: TAiTextProc := nil;
  if Assigned(AOnText) and (AQuestion.Schema = '') then
  begin
    OnText := AOnText;
    Arguments := Arguments + ['--include-partial-messages'];
  end;
  Result := Start(Arguments, InputText, AQuestion.MaxTokens, False, AQuestion.Schema <> '', OnText, AOnDone);
end;

function TClaudeCodeProvider.CheckKey(const AOnDone: TAiAttemptProc): IAiSending;
begin
  Result := Start(['auth', 'status', '--json'], '', 0, True, False, nil, AOnDone);
end;

{$ENDREGION}

end.
