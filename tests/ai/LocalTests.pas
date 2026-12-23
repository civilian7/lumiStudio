unit LocalTests;

{ The provider for a server that speaks the OpenAI chat protocol, against the scripted server with what llama-server
  (1.1.1-dev, build 13007) really sent, shortened. }

interface

uses
  System.SysUtils,
  fpcunit,
  testregistry,
  AI.Client,
  AI.Local,
  ScriptedServer;

type
  TLocalTests = class(TTestCase)
  strict private
    FServer: TScriptedServer;
    FProvider: TLocalAiProvider;
    FKept: IAiProvider;
    FClient: TAiClient;
    procedure AddPieces(const AContents: array of string; const AFinishReason: string);
    function AskJson: IAiAnswer;
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure Request_IsWhatTheServerReads;
    procedure Request_NamesModelEffortAndKeyWhenTold;
    procedure Request_WithEarlierTurns;
    procedure Stream_GathersTextWithoutTheThinking;
    procedure Stream_FinishReasons;
    procedure Stream_BreaksOff;
    procedure Json_AnswerInWordsIsSchemaFailed;
    procedure Errors_AsTheServersSayThem;
    procedure Loading_IsWaitedFor;
    procedure Pdf_IsNotSent;
    procedure CheckKey_ServerAndNone;
  end;

implementation

uses
  System.Json;

const
  Role = '{"choices":[{"finish_reason":null,"index":0,"delta":{"role":"assistant","content":null}}],"model":"qwen4"}';
  Thought = '{"choices":[{"finish_reason":null,"index":0,"delta":{"reasoning_content":"The user"}}],"model":"qwen4"}';
  Usage = '{"choices":[],"model":"qwen4","usage":{"completion_tokens":20,"prompt_tokens":36,"total_tokens":56,"prompt_tokens_details":{"cached_tokens":6}}}';

procedure TLocalTests.SetUp;
begin
  FServer := TScriptedServer.Create;
  FProvider := TLocalAiProvider.Create(FServer.Url + '/v1/');
  FKept := FProvider;
  FClient := TAiClient.Create(FKept);
end;

procedure TLocalTests.TearDown;
begin
  FreeAndNil(FClient);
  FKept := nil;
  FreeAndNil(FServer);
end;

procedure TLocalTests.AddPieces(const AContents: array of string; const AFinishReason: string);
begin
  var Lines: TArray<string> := [Role, Thought];
  for var Content in AContents do
    Lines := Lines + ['{"choices":[{"finish_reason":null,"index":0,"delta":{"content":' + JsonValueText(Content) + '}}],"model":"qwen4"}'];
  if AFinishReason <> '' then
    Lines := Lines + ['{"choices":[{"finish_reason":"' + AFinishReason + '","index":0,"delta":{}}],"model":"qwen4"}', Usage, '[DONE]'];
  FServer.AddData(Lines);
end;

function TLocalTests.AskJson: IAiAnswer;
begin
  Result := FClient.NewRequest.Text('x').AnswerSchema('{"type":"object"}').Ask;
end;

procedure TLocalTests.Request_IsWhatTheServerReads;
begin
  AddPieces(['{"total":1}'], 'stop');
  var Jpeg: TBytes := [$FF, $D8, $FF, $E0, 0, 16, $4A, $46, $49, $46, 0, 1, 1];
  FClient.NewRequest.MaxTokens(1234).Instructions('너는 "점원"').Picture(Jpeg).Text('읽어 줘').AnswerSchema('{"type":"object"}').Ask;

  CheckTrue(FServer.Head(0).StartsWith('POST /v1/chat/completions '));
  CheckTrue(Pos('authorization', FServer.Head(0).ToLower) = 0);
  var Body := autofree ParseJsonObject(FServer.Body(0));
  CheckTrue(Body <> nil, FServer.Body(0));
  CheckTrue(Body.B['stream']);
  CheckTrue(Body.O['stream_options'].B['include_usage']);
  CheckEquals(1234, Body.I['max_tokens']);
  CheckFalse(Body.Contains('model'));
  CheckFalse(Body.Contains('reasoning_effort'));
  CheckEquals('object', Body.O['response_format'].O['json_schema'].O['schema'].S['type']);
  CheckEquals('너는 "점원"', Body.A['messages'].O[0].S['content']);
  var Parts := Body.A['messages'].O[1].A['content'];
  CheckEquals('data:image/jpeg;base64,/9j/4AAQSkZJRgABAQ==', Parts.O[0].O['image_url'].S['url']);
  CheckEquals('읽어 줘', Parts.O[1].S['text']);
end;

procedure TLocalTests.Request_NamesModelEffortAndKeyWhenTold;
begin
  AddPieces(['x'], 'stop');
  var Provider := TLocalAiProvider.Create(FServer.Url + '/v1', 'qwen3.6',
    function: string
    begin
      Result := 'secret-key';
    end);
  Provider.UsesEffort := True;
  var Client := autofree TAiClient.Create(Provider);
  Client.NewRequest.Effort(aeLow).Text('x').Ask;
  CheckTrue(Pos('Authorization: Bearer secret-key', FServer.Head(0)) > 0);
  var Body := autofree ParseJsonObject(FServer.Body(0));
  CheckEquals('qwen3.6', Body.S['model']);
  CheckEquals('low', Body.S['reasoning_effort']);
  CheckEquals(1, Body.A['messages'].Count);

  FServer.AddDocument(401, '{"error":{"code":401,"message":"Invalid API Key secret-key","type":"authentication_error"}}');
  var Answer := Client.NewRequest.Text('x').Ask;
  CheckTrue(Answer.Outcome = aoKeyRejected);
  CheckTrue(Pos('secret-key', Answer.ProblemText) = 0, Answer.ProblemText);
end;

procedure TLocalTests.Request_WithEarlierTurns;
begin
  var Earlier: TArray<TAiTurn>;
  SetLength(Earlier, 2);
  Earlier[0].Parts := [TAiPart.OfText('하나'), TAiPart.OfPicture(TBytes.Create($FF, $D8, $FF, $E0, 0, 16, $4A, $46, $49, $46, 0, 1, 1))];
  Earlier[1].FromModel := True;
  Earlier[1].Parts := [TAiPart.OfText('둘')];
  AddPieces(['x'], 'stop');
  FClient.NewRequest.Earlier(Earlier).Text('셋').Ask;
  CheckTrue(FServer.Body(0).Contains('"messages":[{"role":"user","content":[{"type":"text","text":"하나"},{"type":"image_url",'),
    FServer.Body(0));
  CheckTrue(FServer.Body(0).EndsWith('},{"role":"assistant","content":"둘"},' +
    '{"role":"user","content":[{"type":"text","text":"셋"}]}]}'), FServer.Body(0));
end;

procedure TLocalTests.Stream_GathersTextWithoutTheThinking;
begin
  AddPieces(['안', '녕'], 'stop');
  var Pieces := '';
  var Answer := FClient.NewRequest.Text('x').OnText(
    procedure(const APiece: string)
    begin
      Pieces := Pieces + '[' + APiece + ']';
    end).Ask;
  CheckTrue(Answer.IsDone, Answer.ProblemText);
  CheckEquals('안녕', Answer.Text);
  CheckEquals('[안][녕]', Pieces);
  CheckEquals('qwen4', Answer.Model);
  CheckEquals(30, Answer.Usage.InputTokens);
  CheckEquals(6, Answer.Usage.CacheReadTokens);
  CheckEquals(20, Answer.Usage.OutputTokens);
end;

procedure TLocalTests.Stream_FinishReasons;
begin
  AddPieces([], 'length');
  CheckTrue(FClient.NewRequest.Text('x').Ask.Outcome = aoTruncated);
  AddPieces([], 'content_filter');
  CheckTrue(FClient.NewRequest.Text('x').Ask.Outcome = aoRefused);
  AddPieces([], 'something_new');
  CheckTrue(FClient.NewRequest.Text('x').Ask.Outcome = aoInvalid);
end;

procedure TLocalTests.Stream_BreaksOff;
begin
  FClient.MaxAttempts := 1;
  AddPieces(['half'], '');
  CheckTrue(FClient.NewRequest.Text('x').Ask.Outcome = aoOffline);
  FServer.AddData([Role, '{"error":{"code":500,"message":"out of memory","type":"server_error"}}']);
  var Answer := FClient.NewRequest.Text('x').Ask;
  CheckTrue(Answer.Outcome = aoBusy);
  CheckTrue(Pos('out of memory', Answer.ProblemText) > 0);
end;

procedure TLocalTests.Json_AnswerInWordsIsSchemaFailed;
begin
  AddPieces(['{"total":11000}'], 'stop');
  CheckEquals(11000, AskJson.Json.I['total']);

  AddPieces(['The total is 11000.'], 'stop');
  AddPieces(['Still 11000.'], 'stop');
  var Answer := AskJson;
  CheckTrue(Answer.Outcome = aoSchemaFailed);
  CheckEquals(2, Answer.Attempts);
end;

procedure TLocalTests.Errors_AsTheServersSayThem;
  procedure Expect(AStatus: Integer; const ABody: string; AOutcome: TAiOutcome; const AWords: string);
  begin
    FServer.AddDocument(AStatus, ABody);
    var Answer := FClient.NewRequest.Text('x').Ask;
    CheckTrue(Answer.Outcome = AOutcome, Answer.ProblemText);
    CheckTrue(Pos(AWords, Answer.ProblemText) > 0, Answer.ProblemText);
  end;
begin
  FClient.MaxAttempts := 1;
  Expect(400, '{"error":{"code":400,"message":"request (30031 tokens) exceeds the available context size","type":"exceed_context_size_error"}}',
    aoInvalid, 'context size');
  Expect(404, '{"error":{"message":"model not found","type":"not_found_error","param":null,"code":null}}', aoInvalid, 'model not found');
  Expect(400, '{"error":"no such thing"}', aoInvalid, 'no such thing');
  Expect(500, '{"error":{"code":500,"message":"JSON schema error","type":"server_error"}}', aoBusy, 'schema');
  Expect(404, 'nothing here', aoInvalid, '404');
end;

procedure TLocalTests.Loading_IsWaitedFor;
begin
  FServer.AddDocument(503, '{"error":{"code":503,"message":"Loading model","type":"unavailable_error"}}');
  AddPieces(['ok'], 'stop');
  var Answer := FClient.NewRequest.Text('x').Ask;
  CheckTrue(Answer.IsDone, Answer.ProblemText);
  CheckEquals(2, Answer.Attempts);
end;

procedure TLocalTests.Pdf_IsNotSent;
begin
  CheckTrue(FClient.NewRequest.Pdf(TEncoding.ANSI.GetBytes('%PDF-1.7 x')).Ask.Outcome = aoInvalid);
  CheckEquals(0, FServer.RequestCount);
end;

procedure TLocalTests.CheckKey_ServerAndNone;
begin
  FServer.AddDocument(200, '{"object":"list","data":[{"id":"qwen4"}]}');
  CheckTrue(FClient.CheckKey.IsDone);
  CheckTrue(FServer.Head(0).StartsWith('GET /v1/models '));

  var Client := autofree TAiClient.Create(TLocalAiProvider.Create('http://127.0.0.1:1/v1'));
  Client.MaxAttempts := 1;
  CheckTrue(Client.CheckKey.Outcome = aoOffline);
end;

initialization
  RegisterTest(TLocalTests);

end.
