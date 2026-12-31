unit ClaudeCodeTests;

{ The provider that runs claude -p, over this program as the pretended claude (FakeClaude). The real one is never
  started: it would use the user's plan. }

interface

uses
  System.SysUtils,
  fpcunit,
  testregistry,
  AI.Client,
  AI.ClaudeCode;

type
  TClaudeCodeTests = class(TTestCase)
  strict private
    FProvider: TClaudeCodeProvider;
    FKept: IAiProvider;
    FClient: TAiClient;
    FRecord: string;
    procedure Play(const AScript: string);
    function Recorded: string;
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure Call_ArgumentsInputAndEnvironment;
    procedure Call_WithEarlierTurns;
    procedure Text_AnswerPiecesModelAndUsage;
    procedure Json_IsTheStructuredOutput;
    procedure Failures_ByField;
    procedure Failure_WithoutAResult;
    procedure TooLong_StartsNothing;
    procedure NotInstalled;
    procedure Cancel_EndsTheProgramAndItsChildren;
    procedure CheckKey_TellsNothingOfTheAccount;
  end;

implementation

uses
  System.Classes,
  System.IOUtils,
  {$IFDEF MSWINDOWS}
  Winapi.Windows,
  {$ENDIF}
  System.Json,
  System.Process,
  FakeClaude;

{$IFDEF MSWINDOWS}
{ '': taken away }
procedure SetVariable(const AName, AValue: string);
begin
  SetEnvironmentVariableW(PWideChar(AName), if AValue = '' then nil else PWideChar(AValue));
end;

function ClaudeProgram: string;
begin
  Result := ParamStr(0);
end;
{$ELSE}
function LibChmod(AName: PAnsiChar; AMode: Cardinal): Integer; cdecl; external 'c' name 'chmod';

var
  Variables: string;

{ a program does not change its own environment here: claude is a script that sets the variables and starts this program }
function ClaudeProgram: string;
begin
  Result := ExtractFilePath(ParamStr(0)) + Format('fakeclaude-%d.sh', [GetProcessID]);
end;

{ '': all are taken away }
procedure SetVariable(const AName, AValue: string);
begin
  Variables := if AValue = '' then '' else Variables + 'export ' + AName + '=''' + AValue + ''''#10;
  TFile.WriteAllText(ClaudeProgram, '#!/bin/sh'#10 + Variables + 'exec ''' + ParamStr(0) + ''' "$@"'#10,
    TEncoding.ASCII);
  LibChmod(PAnsiChar(UTF8String(ClaudeProgram)), 448 {0700});
end;
{$ENDIF}

procedure TClaudeCodeTests.SetUp;
begin
  FRecord := TPath.Combine(ExtractFilePath(ParamStr(0)), Format('fakeclaude-%d.txt', [GetProcessID]));
  System.SysUtils.DeleteFile(FRecord);
  SetVariable(RecordVariable, FRecord);
  FProvider := TClaudeCodeProvider.Create;
  FKept := FProvider;
  FProvider.ExecutablePath := ClaudeProgram;
  FClient := TAiClient.Create(FKept);
end;

procedure TClaudeCodeTests.TearDown;
begin
  FreeAndNil(FClient);
  FKept := nil;
  SetVariable(ScriptVariable, '');
  SetVariable(RecordVariable, '');
  System.SysUtils.DeleteFile(FRecord);
  {$IFDEF LINUX}
  System.SysUtils.DeleteFile(ClaudeProgram);
  {$ENDIF}
end;

procedure TClaudeCodeTests.Play(const AScript: string);
begin
  SetVariable(ScriptVariable, AScript);
end;

function TClaudeCodeTests.Recorded: string;
begin
  Result := TFile.ReadAllText(FRecord, TEncoding.UTF8);
end;

procedure TClaudeCodeTests.Call_ArgumentsInputAndEnvironment;
begin
  Play('json');
  { on Linux whoever starts the test sets the three }
  {$IFDEF MSWINDOWS}
  SetVariable('ANTHROPIC_API_KEY', 'sk-other');
  SetVariable('CLAUDECODE', '1');
  SetVariable('CLAUDE_CONFIG_DIR', 'C:\kept');
  {$ENDIF}
  try
    var Jpeg: TBytes := [$FF, $D8, $FF, $E0, 0, 16, $4A, $46, $49, $46, 0, 1, 1];
    FClient.NewRequest.Effort(aeLow).MaxTokens(1234).Instructions('너는 "점원" \'#10'둘째 줄').Picture(Jpeg)
      .Pdf(TEncoding.ANSI.GetBytes('%PDF-1.7 x')).Text('읽어 줘').AnswerSchema('{"type":"object","title":"a \"b\""}').Ask;
  finally
    {$IFDEF MSWINDOWS}
    SetVariable('ANTHROPIC_API_KEY', '');
    SetVariable('CLAUDECODE', '');
    SetVariable('CLAUDE_CONFIG_DIR', '');
    {$ENDIF}
  end;

  var Called := Recorded;
  var Lines := Called.Replace(#13, '').Split([#10]);
  CheckEquals('arg=-p', Lines[0]);
  CheckTrue(Pos('arg=--tools'#13#10'arg='#13#10'arg=--strict-mcp-config', Called) > 0, Called);
  CheckTrue(Pos('arg=--safe-mode', Called) > 0);
  CheckTrue(Pos('arg=--no-session-persistence', Called) > 0);
  CheckTrue(Pos('arg=--model'#13#10'arg=claude-opus-5-6', Called) > 0);
  CheckTrue(Pos('arg=--effort'#13#10'arg=low', Called) > 0);
  CheckTrue(Pos('arg=너는 "점원" \'#10'둘째 줄', Called) > 0, Called);
  CheckTrue(Pos('arg={"type":"object","title":"a \"b\""}', Called) > 0, Called);
  CheckTrue(Pos('--include-partial-messages', Called) = 0);
  CheckTrue(Pos('env ANTHROPIC_API_KEY='#13#10, Called) > 0, Called);
  CheckTrue(Pos('env CLAUDECODE='#13#10, Called) > 0);
  CheckTrue(Pos('env CLAUDE_CONFIG_DIR=' + {$IFDEF MSWINDOWS}'C:\kept'{$ELSE}GetEnvironmentVariable('CLAUDE_CONFIG_DIR'){$ENDIF} + #13#10, Called) > 0);
  CheckTrue(Pos('env CLAUDE_CODE_MAX_OUTPUT_TOKENS=1234', Called) > 0);

  var Input := Copy(Called, Pos('input=', Called) + 6, MaxInt);
  var Message := autofree ParseJsonObject(Input);
  CheckTrue(Message <> nil, Input);
  CheckEquals('user', Message.S['type']);
  var Parts := Message.O['message'].A['content'];
  CheckEquals(3, Parts.Count);
  CheckEquals('/9j/4AAQSkZJRgABAQ==', Parts.O[0].O['source'].S['data']);
  CheckEquals('document', Parts.O[1].S['type']);
  CheckEquals('읽어 줘', Parts.O[2].S['text']);
end;

procedure TClaudeCodeTests.Call_WithEarlierTurns;
begin
  var Earlier: TArray<TAiTurn>;
  SetLength(Earlier, 2);
  Earlier[0].Parts := [TAiPart.OfText('하나')];
  Earlier[1].FromModel := True;
  Earlier[1].Parts := [TAiPart.OfText('둘')];
  Play('json');
  FClient.NewRequest.Earlier(Earlier).Text('셋').Ask;
  var Called := Recorded;
  CheckTrue(Pos('<earlier>"},{"type":"text","text":"<user>"},{"type":"text","text":"하나"},{"type":"text","text":"</user>"},' +
    '{"type":"text","text":"<you>"},{"type":"text","text":"둘"},{"type":"text","text":"</you>"},{"type":"text","text":"</earlier>',
    Called) > 0, Called);
  CheckTrue(Pos('<message>"},{"type":"text","text":"셋"},{"type":"text","text":"</message>"}]', Called) > 0, Called);
end;

procedure TClaudeCodeTests.Text_AnswerPiecesModelAndUsage;
begin
  Play('text');
  var Pieces := '';
  var Answer := FClient.NewRequest.Text('x').OnText(
    procedure(const APiece: string)
    begin
      Pieces := Pieces + '[' + APiece + ']';
    end).Ask;
  CheckTrue(Answer.IsDone, Answer.ProblemText);
  CheckEquals('안녕', Answer.Text);
  CheckEquals('[안][녕]', Pieces);
  CheckEquals('claude-test-1', Answer.Model);
  CheckEquals('req_1', Answer.RequestId);
  CheckEquals(26, Answer.Usage.InputTokens);
  CheckEquals(16, Answer.Usage.OutputTokens);
  CheckEquals(4, Answer.Usage.CacheReadTokens);
  CheckEquals(3, Answer.Usage.CacheWriteTokens);
end;

procedure TClaudeCodeTests.Json_IsTheStructuredOutput;
begin
  Play('json');
  var Answer := FClient.NewRequest.Text('x').AnswerSchema('{"type":"object"}').Ask;
  CheckTrue(Answer.IsDone, Answer.ProblemText);
  CheckEquals(11000, Answer.Json.I['total']);
  CheckTrue(Answer.IsNull('vat'));

  Play('nojson');
  CheckTrue(FClient.NewRequest.Text('x').AnswerSchema('{"type":"object"}').Ask.Outcome = aoSchemaFailed);
end;

procedure TClaudeCodeTests.Failures_ByField;
const
  Scripts: array[0..9] of string = ('badjson', 'max', 'refusal', 'nologin', 'offline', '401', '402', '400', '429', '529');
  Outcomes: array[0..9] of TAiOutcome = (aoSchemaFailed, aoTruncated, aoRefused, aoKeyRejected, aoOffline, aoKeyRejected,
    aoNoCredit, aoInvalid, aoBusy, aoBusy);
begin
  for var I := 0 to High(Scripts) do
  begin
    Play(Scripts[I]);
    var Answer := FClient.NewRequest.Text('x').AnswerSchema('{"type":"object"}').Ask;
    CheckTrue(Answer.Outcome = Outcomes[I], Scripts[I] + ': ' + Answer.ProblemText);
    CheckTrue(Answer.ProblemText <> '', Scripts[I]);
    CheckEquals(1, Answer.Attempts, Scripts[I]);
    CheckEquals(StrToIntDef(Scripts[I], 0), Answer.StatusCode, Scripts[I]);
  end;
end;

procedure TClaudeCodeTests.Failure_WithoutAResult;
begin
  Play('broken');
  var Answer := FClient.NewRequest.Text('x').Ask;
  CheckTrue(Answer.Outcome = aoInvalid);
  CheckTrue(Pos('unknown option', Answer.ProblemText) > 0, Answer.ProblemText);
end;

procedure TClaudeCodeTests.TooLong_StartsNothing;
begin
  Play('text');
  CheckTrue(FClient.NewRequest.Instructions(StringOfChar('x', 33000)).Text('x').Ask.Outcome = aoInvalid);
  CheckTrue(FClient.NewRequest.Text(StringOfChar('x', 10000001)).Ask.Outcome = aoInvalid);
  CheckFalse(FileExists(FRecord));
end;

procedure TClaudeCodeTests.NotInstalled;
begin
  FProvider.ExecutablePath := 'C:\no such folder\claude.exe';
  CheckTrue(FClient.NewRequest.Text('x').Ask.Outcome = aoNotInstalled);
  CheckTrue(FClient.CheckKey.Outcome = aoNotInstalled);
end;

procedure TClaudeCodeTests.Cancel_EndsTheProgramAndItsChildren;
begin
  Play('silent');
  var Call := FClient.NewRequest.Text('x').AskAsync(nil, False);
  var ChildId: Cardinal := 0;
  for var I := 1 to 500 do
  begin
    Sleep(10);
    try
      if FileExists(FRecord) then
        ChildId := StrToIntDef(Trim(Recorded), 0);
    except
      { being written }
      on EStreamError do;
    end;
    if ChildId <> 0 then
      Break;
  end;
  CheckTrue(ChildId <> 0);
  CheckTrue(TProcess.IsRunning(ChildId));

  Call.Cancel;
  CheckTrue(Call.Answer.Outcome = aoCancelled);
  for var I := 1 to 200 do
    if TProcess.IsRunning(ChildId) then
      Sleep(10);
  CheckFalse(TProcess.IsRunning(ChildId));
end;

procedure TClaudeCodeTests.CheckKey_TellsNothingOfTheAccount;
begin
  Play('signedin');
  var Answer := FClient.CheckKey;
  CheckTrue(Answer.IsDone, Answer.ProblemText);
  CheckEquals('', Answer.Text + Answer.ProblemText);
  CheckTrue(Pos('arg=auth'#13#10'arg=status', Recorded) > 0);
  Play('signedout');
  CheckTrue(FClient.CheckKey.Outcome = aoKeyRejected);
end;

initialization
  RegisterTest(TClaudeCodeTests);

end.
