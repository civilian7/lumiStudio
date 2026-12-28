unit AI.Local;

{ A model that runs on this machine, or on another of one's own, behind AI.Client: any server that speaks the OpenAI chat
  protocol - llama.cpp's llama-server, Ollama, LM Studio, vLLM. Nothing leaves for a service, and nothing is billed.

    Client := TAiClient.Create(TLocalAiProvider.Create(TLocalAiProvider.OllamaUrl, 'qwen3.6'));

  The server is the user's to install and start; without one the outcome is aoOffline. What to know:
  - The model decides what works: pictures need one that sees, and the server its picture part (llama-server: --mmproj).
    Without, the server refuses: aoInvalid. PDF these servers do not read at all: aoInvalid, before anything is sent.
  - AnswerSchema is held to by the server, for the shape; whether what is in it is right is another matter with a small
    model. A server that does not know schemas answers in words: aoSchemaFailed.
  - MaxTokens counts the model's thinking too: too few, and the answer is aoTruncated with nothing in it.
  - Effort goes along only with UsesEffort: some servers refuse it for a model that does not think.
  - The first question may wait for the model to be loaded.
  - http:// is taken for any address: on a network the question, and the key, can be read by others. }

interface

{$REGION 'uses'}
uses
  System.SysUtils,

  Net.Http.Client,
  AI.Client,
  AI.Claude;
{$ENDREGION}

type
  TLocalAiProvider = class(TInterfacedObject, IAiProvider)
  strict private
    FBaseUrl: string;
    FModel: string;
    FKey: TAiKeyFunc;
    FHttp: THttpClient;
    FUsesEffort: Boolean;
    function GetIdleTimeoutMs: Integer;
    procedure SetIdleTimeoutMs(AValue: Integer);
    function ReadKey(out AKey: string): Boolean;
  public
    const
      { where they listen unless told otherwise }
      LlamaServerUrl = 'http://127.0.0.1:8080/v1';
      OllamaUrl = 'http://127.0.0.1:11434/v1';
      LmStudioUrl = 'http://127.0.0.1:1234/v1';

    { ABaseUrl: up to and with /v1. AModel: its name on the server; '' for a server that has only one (llama-server).
      AKey: for a server that wants one }
    constructor Create(const ABaseUrl: string; const AModel: string = ''; const AKey: TAiKeyFunc = nil);
    destructor Destroy; override;
    function Send(const AQuestion: TAiQuestion; const AOnText: TAiTextProc; const AOnDone: TAiAttemptProc): IAiSending;
    { does the server answer? A wrong key not every server minds here }
    function CheckKey(const AOnDone: TAiAttemptProc): IAiSending;
    function DefaultModel: string;

    property BaseUrl: string read FBaseUrl;
    { how long the server may stay silent (600000): it says nothing while it loads the model and reads the question }
    property IdleTimeoutMs: Integer read GetIdleTimeoutMs write SetIdleTimeoutMs;
    { send the question's Effort (reasoning_effort). Off: the model thinks as the server has it }
    property UsesEffort: Boolean read FUsesEffort write FUsesEffort;
  end;

implementation

{$REGION 'uses'}
uses
  System.StrUtils,

  System.Json,
  Net.HttpSse,
  Net.HttpRequest,
  AI.Http;
{$ENDREGION}

const
  EffortNames: array[TAiEffort] of string = ('low', 'medium', 'high', 'xhigh', 'max');

type
  TLocalReading = class(TAiHttpReading)
  strict private
    FWantsJson: Boolean;
    FModel: string;
    FFinishReason: string;
    FErrorText: string;
    FUsage: TAiUsage;
    function ErrorAttempt(AStatusCode: Integer; const ABody: string): TAiAttempt;
    function FinishedAttempt: TAiAttempt;
  protected
    procedure Feed(const AEvent: TSseEvent); override;
    function HasEnded: Boolean; override;
    function AttemptOf(const AReply: IHttpReply): TAiAttempt; override;
  public
    constructor Create(const AKey: string; AWantsJson: Boolean; const AOnText: TAiTextProc;
      const AOnDone: TAiAttemptProc);
  end;

{$REGION 'TLocalReading'}

constructor TLocalReading.Create(const AKey: string; AWantsJson: Boolean; const AOnText: TAiTextProc;
  const AOnDone: TAiAttemptProc);
begin
  inherited Create(AKey, AOnText, AOnDone);
  FWantsJson := AWantsJson;
end;

{ one piece an event, "[DONE]" at the end; the model's thinking comes in a field of its own and is passed over }
procedure TLocalReading.Feed(const AEvent: TSseEvent);
begin
  var Piece := autofree ParseJsonObject(AEvent.Data);
  if Piece = nil then
    Exit;

  if Piece.Types['error'] in [jdtObject, jdtString] then
  begin
    FErrorText := AEvent.Data;
    Exit;
  end;

  if Piece.Types['model'] = jdtString then
    FModel := Piece.S['model'];

  { with the last piece, which has no choices }
  if Piece.Types['usage'] = jdtObject then
  begin
    var Used := Piece.O['usage'];
    FUsage.InputTokens := Used.L['prompt_tokens'];
    FUsage.OutputTokens := Used.L['completion_tokens'];
    if Used.Types['prompt_tokens_details'] = jdtObject then
    begin
      FUsage.CacheReadTokens := Used.O['prompt_tokens_details'].L['cached_tokens'];
      Dec(FUsage.InputTokens, FUsage.CacheReadTokens);
    end;
  end;

  if (Piece.Types['choices'] <> jdtArray) or (Piece.A['choices'].Count = 0) then
    Exit;
  var Choice := Piece.A['choices'].O[0];
  if (Choice.Types['delta'] = jdtObject) and (Choice.O['delta'].Types['content'] = jdtString) then
    AddText(Choice.O['delta'].S['content']);
  if Choice.Types['finish_reason'] = jdtString then
    FFinishReason := Choice.S['finish_reason'];
end;

function TLocalReading.HasEnded: Boolean;
begin
  Result := (FFinishReason <> '') or (FErrorText <> '');
end;

function TLocalReading.FinishedAttempt: TAiAttempt;
begin
  Result := TAiAttempt.Failed(aoDone, '');
  Result.Text := Text.ToString;

  if FFinishReason = 'length' then
    Result.Outcome := aoTruncated
  else if FFinishReason = 'content_filter' then
    Result.Outcome := aoRefused
  else if FFinishReason <> 'stop' then
    Result.Outcome := aoInvalid
  else if FWantsJson then
  begin
    var Answer := autofree ParseJsonObject(Result.Text);
    if Answer = nil then
    begin
      Result.Outcome := aoSchemaFailed;
      Result.ProblemText := 'The answer is not in the asked shape';
      Result.MayRetry := True;
    end;
    Exit;
  end;

  if Result.Outcome <> aoDone then
    Result.ProblemText := 'The answer stopped: ' + FFinishReason;
end;

{ the servers agree on the status, less on what is in the document }
function TLocalReading.ErrorAttempt(AStatusCode: Integer; const ABody: string): TAiAttempt;
begin
  var StatusCode := AStatusCode;
  var ErrorType := '';
  var ErrorWords := '';
  var Body := autofree ParseJsonObject(ABody);
  if Body <> nil then
    if Body.Types['error'] = jdtString then
      ErrorWords := Body.S['error']
    else if Body.Types['error'] = jdtObject then
    begin
      var Error := Body.O['error'];
      if Error.Types['type'] = jdtString then
        ErrorType := Error.S['type'];
      if Error.Types['message'] = jdtString then
        ErrorWords := Error.S['message'];
      if (StatusCode = 0) and (Error.Types['code'] in [jdtInt, jdtLong]) then
        StatusCode := Error.I['code'];
    end;

  var Problem := Trim(Format('%d %s', [StatusCode, ErrorType]));
  if ErrorWords <> '' then
    Problem := Problem + ': ' + ErrorWords;

  { 503 is a model still being loaded }
  if (StatusCode = 401) or (StatusCode = 403) then
    Result := TAiAttempt.Failed(aoKeyRejected, WithoutKey(Problem))
  else if (StatusCode = 429) or (StatusCode >= 500) or ((StatusCode = 0) and (ErrorType = 'server_error')) then
    Result := TAiAttempt.Failed(aoBusy, WithoutKey(Problem), True)
  else
    Result := TAiAttempt.Failed(aoInvalid, WithoutKey(Problem), StatusCode = 408);
end;

function TLocalReading.AttemptOf(const AReply: IHttpReply): TAiAttempt;
begin
  if FErrorText <> '' then
    Result := ErrorAttempt(0, FErrorText)
  else if FFinishReason <> '' then
    Result := FinishedAttempt
  else if AReply.IsSuccess then
    Result := UnfinishedAttempt(AReply)
  else
    Result := ErrorAttempt(AReply.StatusCode, AReply.Body);

  Result.Usage := FUsage;
  Result.Model := FModel;
end;

{$ENDREGION}

{$REGION 'TLocalAiProvider'}

constructor TLocalAiProvider.Create(const ABaseUrl, AModel: string; const AKey: TAiKeyFunc);
begin
  inherited Create;
  FBaseUrl := ABaseUrl.TrimRight(['/']);
  if not StartsText('http://', FBaseUrl) and not StartsText('https://', FBaseUrl) then
    raise EAiRequest.Create('The server''s address begins with http:// or https://');

  FModel := AModel;
  FKey := AKey;
  FHttp := NewAiHttpClient(600000);
end;

destructor TLocalAiProvider.Destroy;
begin
  { the last question may let go of us in its own callback; what still runs is cancelled }
  if FHttp <> nil then
    FHttp.FreeLater;
  inherited;
end;

function TLocalAiProvider.DefaultModel: string;
begin
  Result := FModel;
end;

function TLocalAiProvider.GetIdleTimeoutMs: Integer;
begin
  Result := FHttp.QuietMs;
end;

procedure TLocalAiProvider.SetIdleTimeoutMs(AValue: Integer);
begin
  SetIdleTimeout(FHttp, AValue);
end;

{ False when there is one that cannot be sent }
function TLocalAiProvider.ReadKey(out AKey: string): Boolean;
begin
  AKey := if Assigned(FKey) then Trim(FKey()) else '';
  Result := FitsHeader(AKey);
end;

function HoldsPdf(const AParts: TArray<TAiPart>): Boolean;
begin
  for var Part in AParts do
    if Part.Kind = apPdf then
      Exit(True);
  Result := False;
end;

function TextOf(const AParts: TArray<TAiPart>): string;
begin
  Result := '';
  for var Part in AParts do
    Result := Result + Part.Text;
end;

procedure AddUserMessage(ABody: TAiBodyWriter; const AParts: TArray<TAiPart>);
begin
  ABody.Add('{"role":"user","content":[');
  for var I := 0 to High(AParts) do
  begin
    if I > 0 then
      ABody.Add(',');
    if AParts[I].Kind = apText then
      ABody.Add('{"type":"text","text":' + JsonValueText(AParts[I].Text) + '}')
    else
    begin
      ABody.Add('{"type":"image_url","image_url":{"url":"data:' + AParts[I].MediaType + ';base64,');
      ABody.AddData(AParts[I].Data);
      ABody.Add('"}}');
    end;
  end;
  ABody.Add(']}');
end;

function TLocalAiProvider.Send(const AQuestion: TAiQuestion; const AOnText: TAiTextProc;
  const AOnDone: TAiAttemptProc): IAiSending;
begin
  Result := nil;
  var Key: string;
  if not ReadKey(Key) then
  begin
    AOnDone(TAiAttempt.Failed(aoKeyRejected, 'The key has characters no key has'));
    Exit;
  end;
  var HasPdf := HoldsPdf(AQuestion.Parts);
  for var Turn in AQuestion.Earlier do
    HasPdf := HasPdf or HoldsPdf(Turn.Parts);
  if HasPdf then
  begin
    AOnDone(TAiAttempt.Failed(aoInvalid, 'A local server does not read PDF: send its pages as pictures'));
    Exit;
  end;

  var Body := autofree TAiBodyWriter.Create;
  Body.Add('{"stream":true,"stream_options":{"include_usage":true},"max_tokens":' + IntToStr(AQuestion.MaxTokens));
  if AQuestion.Model <> '' then
    Body.Add(',"model":' + JsonValueText(AQuestion.Model));
  if FUsesEffort then
    Body.Add(',"reasoning_effort":"' + EffortNames[AQuestion.Effort] + '"');
  if AQuestion.Schema <> '' then
    Body.Add(',"response_format":{"type":"json_schema","json_schema":{"name":"answer","strict":true,"schema":' +
      AQuestion.Schema + '}}');

  Body.Add(',"messages":[');
  if AQuestion.Instructions <> '' then
    Body.Add('{"role":"system","content":' + JsonValueText(AQuestion.Instructions) + '},');
  for var Turn in AQuestion.Earlier do
  begin
    { an answer as plain text: not every server reads a list of parts there }
    if Turn.FromModel then
      Body.Add('{"role":"assistant","content":' + JsonValueText(TextOf(Turn.Parts)) + '}')
    else
      AddUserMessage(Body, Turn.Parts);
    Body.Add(',');
  end;
  AddUserMessage(Body, AQuestion.Parts);
  Body.Add(']}');

  var Request := THttpRequest.New('POST', FBaseUrl + '/chat/completions', FHttp)
    .ContentType('application/json')
    .BodyBytes(Body.Bytes);
  if Key <> '' then
    Request.Header('Authorization', 'Bearer ' + Key);

  var Reading := TLocalReading.Create(Key, AQuestion.Schema <> '', AOnText, AOnDone);
  Result := Reading;
  Reading.Start(Request);
end;

function TLocalAiProvider.CheckKey(const AOnDone: TAiAttemptProc): IAiSending;
begin
  Result := nil;
  var Key: string;
  if not ReadKey(Key) then
  begin
    AOnDone(TAiAttempt.Failed(aoKeyRejected, 'The key has characters no key has'));
    Exit;
  end;

  var Request := THttpRequest.New('GET', FBaseUrl + '/models', FHttp);
  if Key <> '' then
    Request.Header('Authorization', 'Bearer ' + Key);
  var Reading := TLocalReading.Create(Key, False, nil, AOnDone);
  Result := Reading;
  Reading.StartCheck(Request);
end;

{$ENDREGION}

end.
