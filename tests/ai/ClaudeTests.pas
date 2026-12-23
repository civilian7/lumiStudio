unit ClaudeTests;

{ Claude's provider against the scripted server: the request it writes, the stream it reads, how each end of it is
  told apart, and that the key is in no text. }

interface

uses
  fpcunit,
  testregistry,
  AI.Client,
  AI.Claude,
  ScriptedServer;

type
  TClaudeTests = class(TTestCase)
  strict private
    FServer: TScriptedServer;
    FProvider: TClaudeProvider;
    FKept: IAiProvider;
    FClient: TAiClient;
    FKey: string;
    procedure AddStopped(const AStopReason, AText: string);
    function Ask: IAiAnswer;
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure Request_IsWhatTheServiceReads;
    procedure Request_WithoutExtrasNamesNone;
    procedure Request_WithEarlierTurns;
    procedure Request_BigPicture;
    procedure Stream_GathersTextModelAndUsage;
    procedure Stream_KoreanCutInsideALetter;
    procedure Stream_JsonIsTheLastBlock;
    procedure Stream_StopReasons;
    procedure Stream_ErrorInsideIsSentAgain;
    procedure Stream_BreaksOffIsSentAgain;
    procedure Stream_SilentTimesOut;
    procedure Stream_CancelClosesIt;
    procedure Errors_ByStatusAndCode;
    procedure Errors_ShouldRetryGoesFirst;
    procedure Errors_RetryAfterIsKept;
    procedure Errors_NotTheService;
    procedure Offline_IsAnOutcome;
    procedure Key_MissingOrBrokenSendsNothing;
    procedure Key_IsInNoText;
    procedure Key_DoesNotFollowARedirection;
    procedure Key_Check;
    procedure Address_IsHttpsOrThisMachine;
    procedure Fallback_TellsWhoAnswered;
  end;

implementation

uses
  System.SysUtils,
  System.Classes,
  System.Json;

const
  TestKey = 'sk-test-SECRET-0123456789';
  MessageStart = '{"type":"message_start","message":{"id":"msg_1","model":"claude-test-1","content":[],"stop_reason":null,' +
    '"usage":{"input_tokens":25,"output_tokens":1,"cache_read_input_tokens":4,"cache_creation_input_tokens":null}}}';
  MessageStop = '{"type":"message_stop"}';

function BlockStart(AIndex: Integer): string;
begin
  Result := Format('{"type":"content_block_start","index":%d,"content_block":{"type":"text","text":""}}', [AIndex]);
end;

function Delta(AIndex: Integer; const AText: string): string;
begin
  Result := Format('{"type":"content_block_delta","index":%d,"delta":{"type":"text_delta","text":%s}}',
    [AIndex, JsonValueText(AText)]);
end;

function MessageDelta(const AStopReason: string): string;
begin
  Result := '{"type":"message_delta","delta":{"stop_reason":"' + AStopReason +
    '","stop_sequence":null},"usage":{"output_tokens":15}}';
end;

function ErrorDocument(const AType: string; const ACode: string = ''): string;
begin
  Result := '{"type":"error","error":{"type":"' + AType + '","message":"words"' +
    (if ACode <> '' then ',"details":{"error_code":"' + ACode + '"}' else '') + '},"request_id":"req_body"}';
end;

procedure TClaudeTests.SetUp;
begin
  FKey := TestKey;
  FServer := TScriptedServer.Create;
  FProvider := TClaudeProvider.Create(
    function: string
    begin
      Result := FKey;
    end);
  FKept := FProvider;
  FProvider.BaseUrl := FServer.Url;
  FClient := TAiClient.Create(FKept);
end;

procedure TClaudeTests.TearDown;
begin
  FreeAndNil(FClient);
  FKept := nil;
  FreeAndNil(FServer);
end;

procedure TClaudeTests.AddStopped(const AStopReason, AText: string);
begin
  FServer.AddEvents([MessageStart, BlockStart(0), Delta(0, AText), '{"type":"content_block_stop","index":0}',
    MessageDelta(AStopReason), MessageStop]);
end;

function TClaudeTests.Ask: IAiAnswer;
begin
  Result := FClient.NewRequest.Text('hello').Ask;
end;

procedure TClaudeTests.Request_IsWhatTheServiceReads;
begin
  AddStopped('end_turn', '{"total":1}');
  var Jpeg: TBytes := [$FF, $D8, $FF, $E0, 0, 16, $4A, $46, $49, $46, 0, 1, 1];
  FClient.NewRequest
    .Effort(aeLow)
    .MaxTokens(1234)
    .Instructions('너는 "점원"')
    .Picture(Jpeg)
    .Pdf(TEncoding.ANSI.GetBytes('%PDF-1.7 x'))
    .Text('읽어'#10'줘')
    .AnswerSchema('{"type":"object","properties":{"a":{"anyOf":[{"type":"string","enum":["x"]},{"type":"null"}]}},"additionalProperties":false}')
    .Ask;

  var Head := FServer.Head(0).ToLower;
  CheckTrue(Head.StartsWith('post /v1/messages http/1.1'));
  CheckTrue(Pos('x-api-key: ' + TestKey.ToLower, Head) > 0);
  CheckTrue(Pos('anthropic-version: 2026-10-21', Head) > 0);
  CheckTrue(Pos('content-type: application/json', Head) > 0);
  CheckTrue(Pos('anthropic-beta', Head) = 0);

  var Body := autofree ParseJsonObject(FServer.Body(0));
  CheckTrue(Body <> nil);
  CheckEquals('claude-opus-5-6', Body.S['model']);
  CheckEquals(1234, Body.I['max_tokens']);
  CheckTrue(Body.B['stream']);
  CheckEquals('너는 "점원"', Body.S['system']);
  CheckEquals('low', Body.O['output_config'].S['effort']);
  CheckEquals('json_schema', Body.O['output_config'].O['format'].S['type']);
  var Schema := Body.O['output_config'].O['format'].O['schema'];
  CheckEquals('{"type":"object","properties":{"a":{"anyOf":[{"type":"string","enum":["x"]},{"type":"null"}]}},"additionalProperties":false}',
    Schema.ToJSON);
  CheckFalse(Body.Contains('thinking'));
  CheckFalse(Body.Contains('temperature'));
  CheckFalse(Body.Contains('fallbacks'));

  CheckEquals(1, Body.A['messages'].Count);
  var Parts := Body.A['messages'].O[0].A['content'];
  CheckEquals(3, Parts.Count);
  CheckEquals('image', Parts.O[0].S['type']);
  CheckEquals('image/jpeg', Parts.O[0].O['source'].S['media_type']);
  CheckEquals('/9j/4AAQSkZJRgABAQ==', Parts.O[0].O['source'].S['data']);
  CheckEquals('document', Parts.O[1].S['type']);
  CheckEquals('application/pdf', Parts.O[1].O['source'].S['media_type']);
  CheckEquals('읽어'#10'줘', Parts.O[2].S['text']);
end;

procedure TClaudeTests.Request_WithoutExtrasNamesNone;
begin
  AddStopped('end_turn', 'x');
  Ask;
  var Body := autofree ParseJsonObject(FServer.Body(0));
  CheckFalse(Body.Contains('system'));
  CheckFalse(Body.Contains('cache_control'));
  CheckFalse(Body.O['output_config'].Contains('format'));
  CheckEquals('medium', Body.O['output_config'].S['effort']);
end;

procedure TClaudeTests.Request_WithEarlierTurns;
begin
  var Earlier: TArray<TAiTurn>;
  SetLength(Earlier, 2);
  Earlier[0].Parts := [TAiPart.OfText('하나')];
  Earlier[1].FromModel := True;
  Earlier[1].Parts := [TAiPart.OfText('둘')];
  AddStopped('end_turn', 'x');
  FClient.NewRequest.Earlier(Earlier).Text('셋').Ask;
  CheckTrue(FServer.Body(0).EndsWith(',"cache_control":{"type":"ephemeral"},"messages":[' +
    '{"role":"user","content":[{"type":"text","text":"하나"}]},{"role":"assistant","content":[{"type":"text","text":"둘"}]},' +
    '{"role":"user","content":[{"type":"text","text":"셋"}]}]}'), FServer.Body(0));
end;

procedure TClaudeTests.Request_BigPicture;
begin
  AddStopped('end_turn', 'x');
  var Picture: TBytes;
  SetLength(Picture, 3000001);
  Picture[0] := $FF;
  Picture[1] := $D8;
  Picture[2] := $FF;
  CheckTrue(FClient.NewRequest.Picture(Picture).Ask.IsDone);
  var Body := autofree ParseJsonObject(FServer.Body(0));
  var Data := Body.A['messages'].O[0].A['content'].O[0].O['source'].S['data'];
  CheckEquals(4000004, Length(Data));
  CheckTrue(Pos(#10, Data) = 0);
end;

procedure TClaudeTests.Stream_GathersTextModelAndUsage;
begin
  FServer.AddEvents([MessageStart, '{"type":"content_block_start","index":0,"content_block":{"type":"thinking","thinking":""}}',
    '{"type":"content_block_delta","index":0,"delta":{"type":"thinking_delta","thinking":"hidden"}}',
    '{"type":"ping"}', '{"type":"something_new","x":[1]}', BlockStart(1), Delta(1, 'Hel'), Delta(1, 'lo'),
    MessageDelta('end_turn'), MessageStop]);
  var Pieces := '';
  var Answer := FClient.NewRequest.Text('x').OnText(
    procedure(const APiece: string)
    begin
      Pieces := Pieces + '[' + APiece + ']';
    end).Ask;
  CheckTrue(Answer.IsDone);
  CheckEquals('Hello', Answer.Text);
  CheckEquals('[Hel][lo]', Pieces);
  CheckEquals('claude-test-1', Answer.Model);
  CheckEquals('req_test', Answer.RequestId);
  CheckEquals(200, Answer.StatusCode);
  CheckEquals(25, Answer.Usage.InputTokens);
  CheckEquals(15, Answer.Usage.OutputTokens);
  CheckEquals(4, Answer.Usage.CacheReadTokens);
  CheckEquals('', Answer.ProblemText);
end;

procedure TClaudeTests.Stream_KoreanCutInsideALetter;
begin
  var All := TEncoding.UTF8.GetBytes(EventText(MessageStart) + EventText(BlockStart(0)) +
    EventText('{"type":"content_block_delta","index":0,"delta":{"type":"text_delta","text":"별다방 커피"}}') +
    EventText(MessageDelta('end_turn')) + EventText(MessageStop));
  var Answer := Default(TScriptedAnswer);
  Answer.Status := 200;
  Answer.ContentType := 'text/event-stream';
  var Position := 0;
  while Position < Length(All) do
  begin
    Answer.Pieces := Answer.Pieces + [Copy(All, Position, 7)];
    Inc(Position, 7);
  end;
  FServer.Add(Answer);
  CheckEquals('별다방 커피', Ask.Text);
end;

procedure TClaudeTests.Stream_JsonIsTheLastBlock;
begin
  FServer.AddEvents([MessageStart, BlockStart(0), Delta(0, 'Here it is: '), BlockStart(1), Delta(1, '{"total":'),
    Delta(1, '11000}'), MessageDelta('end_turn'), MessageStop]);
  var Answer := FClient.NewRequest.Text('x').AnswerSchema('{"type":"object"}').Ask;
  CheckTrue(Answer.IsDone);
  CheckEquals('{"total":11000}', Answer.Text);
  CheckEquals(11000, Answer.Json.I['total']);
end;

procedure TClaudeTests.Stream_StopReasons;
begin
  AddStopped('max_tokens', 'half');
  var Answer := Ask;
  CheckTrue(Answer.Outcome = aoTruncated);
  CheckEquals('half', Answer.Text);
  CheckEquals(1, Answer.Attempts);

  AddStopped('refusal', '');
  CheckTrue(Ask.Outcome = aoRefused);

  AddStopped('something_new', '');
  CheckTrue(Ask.Outcome = aoInvalid);

  AddStopped('schema_enforcement_failed', '{');
  AddStopped('end_turn', '{}');
  Answer := FClient.NewRequest.Text('x').AnswerSchema('{"type":"object"}').Ask;
  CheckTrue(Answer.IsDone);
  CheckEquals(2, Answer.Attempts);
  CheckEquals(30, Answer.Usage.OutputTokens);
end;

procedure TClaudeTests.Stream_ErrorInsideIsSentAgain;
begin
  FServer.AddEvents([MessageStart, ErrorDocument('overloaded_error')]);
  AddStopped('end_turn', 'ok');
  var Answer := Ask;
  CheckTrue(Answer.IsDone);
  CheckEquals('ok', Answer.Text);
  CheckEquals(2, Answer.Attempts);
end;

procedure TClaudeTests.Stream_BreaksOffIsSentAgain;
begin
  { without the end of the body, and with it but without message_stop }
  FServer.AddEvents([MessageStart, BlockStart(0), Delta(0, 'half')], True);
  FServer.AddEvents([MessageStart, BlockStart(0), Delta(0, 'half')]);
  AddStopped('end_turn', 'whole');
  var Answer := Ask;
  CheckTrue(Answer.IsDone);
  CheckEquals('whole', Answer.Text);
  CheckEquals(3, Answer.Attempts);

  FClient.MaxAttempts := 1;
  FServer.AddEvents([MessageStart], True);
  CheckTrue(Ask.Outcome = aoOffline);
end;

procedure TClaudeTests.Stream_SilentTimesOut;
begin
  FClient.MaxAttempts := 1;
  FProvider.IdleTimeoutMs := 300;
  FServer.Add(Default(TScriptedAnswer));
  var Answer := Ask;
  CheckTrue(Answer.Outcome = aoTimedOut, Answer.ProblemText);
end;

procedure TClaudeTests.Stream_CancelClosesIt;
begin
  var Events: TArray<string> := [MessageStart, BlockStart(0)];
  for var I := 1 to 60 do
    Events := Events + [Delta(0, 'x')];
  FServer.AddEvents(Events, False, 50);
  var Call := FClient.NewRequest.Text('x').AskAsync(nil, False);
  while FServer.RequestCount = 0 do
    Sleep(1);
  Sleep(150);
  var Started := GetTickCount64;
  Call.Cancel;
  CheckTrue(Call.WaitFor(1000));
  CheckTrue(Call.Answer.Outcome = aoCancelled);
  FreeAndNil(FClient);
  CheckTrue(GetTickCount64 - Started < 1000);
end;

procedure TClaudeTests.Errors_ByStatusAndCode;
  procedure Expect(AStatus: Integer; const ABody: string; AOutcome: TAiOutcome; const AWhat: string);
  begin
    FServer.AddDocument(AStatus, ABody);
    var Answer := Ask;
    CheckTrue(Answer.Outcome = AOutcome, AWhat + ': ' + Answer.ProblemText);
    CheckEquals(AStatus, Answer.StatusCode);
    CheckEquals('req_body', Answer.RequestId);
    CheckTrue(Pos('words', Answer.ProblemText) > 0);
  end;
begin
  FClient.MaxAttempts := 1;
  Expect(400, ErrorDocument('invalid_request_error'), aoInvalid, '400');
  Expect(401, ErrorDocument('authentication_error'), aoKeyRejected, '401');
  Expect(402, ErrorDocument('billing_error'), aoNoCredit, '402');
  Expect(403, ErrorDocument('permission_error'), aoKeyRejected, '403');
  Expect(404, ErrorDocument('not_found_error'), aoInvalid, '404');
  Expect(413, ErrorDocument('request_too_large'), aoInvalid, '413');
  Expect(429, ErrorDocument('rate_limit_error'), aoBusy, '429');
  Expect(500, ErrorDocument('api_error'), aoBusy, '500');
  Expect(529, ErrorDocument('overloaded_error'), aoBusy, '529');

  FClient.MaxAttempts := 3;
  Expect(429, ErrorDocument('rate_limit_error', 'enforced_spend_limit_reached'), aoNoCredit, 'spend limit');
  CheckEquals(10, FServer.RequestCount);
end;

procedure TClaudeTests.Errors_ShouldRetryGoesFirst;
begin
  FServer.AddDocument(500, ErrorDocument('api_error'), 'x-should-retry: false'#13#10);
  var Answer := Ask;
  CheckTrue(Answer.Outcome = aoBusy);
  CheckEquals(1, Answer.Attempts);

  FServer.AddDocument(400, ErrorDocument('invalid_request_error'), 'x-should-retry: true'#13#10);
  AddStopped('end_turn', 'ok');
  Answer := Ask;
  CheckTrue(Answer.IsDone);
  CheckEquals(2, Answer.Attempts);

  { a limit reached stays reached }
  FServer.AddDocument(429, ErrorDocument('rate_limit_error', 'enforced_spend_limit_reached'), 'x-should-retry: true'#13#10);
  CheckEquals(1, Ask.Attempts);
end;

procedure TClaudeTests.Errors_RetryAfterIsKept;
begin
  FServer.AddDocument(429, ErrorDocument('rate_limit_error'), 'retry-after: 1'#13#10);
  AddStopped('end_turn', 'ok');
  var Started := GetTickCount64;
  CheckTrue(Ask.IsDone);
  CheckTrue(GetTickCount64 - Started >= 950);
end;

procedure TClaudeTests.Errors_NotTheService;
begin
  FClient.MaxAttempts := 1;
  FServer.AddDocument(200, '{"hello":"login page"}');
  CheckTrue(Ask.Outcome = aoInvalid);

  var Page := Default(TScriptedAnswer);
  Page.Status := 502;
  Page.ContentType := 'text/html';
  Page.Pieces := [TEncoding.UTF8.GetBytes('<html>Bad gateway</html>')];
  FServer.Add(Page);
  CheckTrue(Ask.Outcome = aoBusy);
end;

procedure TClaudeTests.Offline_IsAnOutcome;
begin
  FClient.MaxAttempts := 1;
  FProvider.BaseUrl := 'http://127.0.0.1:1';
  var Answer := Ask;
  CheckTrue(Answer.Outcome = aoOffline, Answer.ProblemText);
  CheckEquals(0, Answer.StatusCode);
end;

procedure TClaudeTests.Key_MissingOrBrokenSendsNothing;
begin
  FKey := '';
  CheckTrue(Ask.Outcome = aoKeyRejected);
  CheckTrue(FClient.CheckKey.Outcome = aoKeyRejected);
  FKey := 'sk-a'#13#10'x-other: 1';
  CheckTrue(Ask.Outcome = aoKeyRejected);
  CheckEquals(0, FServer.RequestCount);
end;

procedure TClaudeTests.Key_IsInNoText;
begin
  FClient.MaxAttempts := 1;
  FServer.AddDocument(401, '{"type":"error","error":{"type":"authentication_error","message":"bad key ' + TestKey + '"}}');
  var Answer := Ask;
  CheckTrue(Answer.Outcome = aoKeyRejected);
  CheckTrue(Pos('SECRET', Answer.ProblemText) = 0, Answer.ProblemText);

  FServer.AddEvents([MessageStart, '{"type":"error","error":{"type":"api_error","message":"' + TestKey + '"}}']);
  CheckTrue(Pos('SECRET', Ask.ProblemText) = 0);
end;

procedure TClaudeTests.Key_DoesNotFollowARedirection;
begin
  var Other := autofree TScriptedServer.Create;
  FServer.AddDocument(307, '', 'Location: ' + Other.Url + '/v1/messages'#13#10);
  CheckTrue(Ask.Outcome = aoInvalid);
  CheckEquals(0, Other.RequestCount);
end;

procedure TClaudeTests.Key_Check;
begin
  FServer.AddDocument(200, '{"data":[{"type":"model","id":"claude-test-1"}],"has_more":true}');
  CheckTrue(FClient.CheckKey.IsDone);
  CheckTrue(FServer.Head(0).StartsWith('GET /v1/models?limit=1 '));
  CheckTrue(Pos('x-api-key: ' + TestKey, FServer.Head(0)) > 0);
  CheckEquals('', FServer.Body(0));

  FServer.AddDocument(401, ErrorDocument('authentication_error'));
  CheckTrue(FClient.CheckKey.Outcome = aoKeyRejected);
end;

procedure TClaudeTests.Address_IsHttpsOrThisMachine;
begin
  FProvider.BaseUrl := 'https://example.test/';
  CheckEquals('https://example.test', FProvider.BaseUrl);
  FProvider.BaseUrl := 'http://localhost:8080';
  var Refused := 0;
  for var Url in ['http://example.test', 'http://localhost.example.test', 'http://localhost:x@example.test', ''] do
    try
      FProvider.BaseUrl := Url;
    except
      on EAiRequest do
        Inc(Refused);
    end;
  CheckEquals(4, Refused);
end;

procedure TClaudeTests.Fallback_TellsWhoAnswered;
begin
  FProvider.UsesFallback := True;
  FServer.AddEvents([MessageStart,
    '{"type":"content_block_start","index":0,"content_block":{"type":"fallback","from":{"model":"claude-test-1"},"to":{"model":"claude-test-2"}}}',
    BlockStart(1), Delta(1, 'ok'), MessageDelta('end_turn'), MessageStop]);
  var Answer := Ask;
  CheckTrue(Answer.IsDone);
  CheckEquals('claude-test-2', Answer.Model);
  CheckTrue(Pos('anthropic-beta: server-side-fallback-2026-07-01', FServer.Head(0)) > 0);
  var Body := autofree ParseJsonObject(FServer.Body(0));
  CheckEquals('default', Body.S['fallbacks']);
end;

initialization
  RegisterTest(TClaudeTests);

end.
