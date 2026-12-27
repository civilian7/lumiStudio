unit AI.Claude;

{ Claude (Anthropic) behind AI.Client: the Messages API over HTTP, always as a stream - a long answer then does not run
  into a time limit, and cancelling is closing the connection.

  The key is asked for with every sending and goes into the request's header only: never into a text of an answer.
  Thinking and sampling are not sent: the current models refuse the settings; TAiEffort is what steers them. }

interface

{$REGION 'uses'}
uses
  System.SysUtils,

  Net.Http.Client,
  AI.Client;
{$ENDREGION}

type
  { the API key; '' when there is none. Called on a thread of the client's }
  TAiKeyFunc = reference to function: string;

  TClaudeProvider = class(TInterfacedObject, IAiProvider)
  strict private
    FKey: TAiKeyFunc;
    FHttp: THttpClient;
    FBaseUrl: string;
    FUsesFallback: Boolean;
    function GetIdleTimeoutMs: Integer;
    procedure SetBaseUrl(const AValue: string);
    procedure SetIdleTimeoutMs(AValue: Integer);
    function ReadKey(out AKey: string): Boolean;
  public
    const
      { the model asked when the application names none }
      StandardModel = 'claude-opus-5-6';

    constructor Create(const AKey: TAiKeyFunc);
    destructor Destroy; override;
    function Send(const AQuestion: TAiQuestion; const AOnText: TAiTextProc; const AOnDone: TAiAttemptProc): IAiSending;
    function CheckKey(const AOnDone: TAiAttemptProc): IAiSending;
    function DefaultModel: string;

    { https, or this machine alone: the key goes there }
    property BaseUrl: string read FBaseUrl write SetBaseUrl;
    { how long the connection may stay silent (120000); the service sends a sign of life about every 30 seconds }
    property IdleTimeoutMs: Integer read GetIdleTimeoutMs write SetIdleTimeoutMs;
    { a declined question goes on to another model, which the service picks and bills (its beta; Haiku does not take
      it). Off: the application names its model. IAiAnswer.Model tells who answered }
    property UsesFallback: Boolean read FUsesFallback write FUsesFallback;
  end;

{ the outcome of an error of the service by its status (0: none), type and code; AMayRetry: sending again can help }
function ClaudeOutcome(AStatusCode: Integer; const AType, ACode: string; out AMayRetry: Boolean): TAiOutcome;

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
  ApiVersion = '2026-10-21';
  FallbackBeta = 'server-side-fallback-2026-07-01';
  EffortNames: array[TAiEffort] of string = ('low', 'medium', 'high', 'xhigh', 'max');

type
  { one answer as it comes in }
  TClaudeReading = class(TAiHttpReading)
  strict private
    FWantsJson: Boolean;
    { where the last text block starts in Text }
    FLastBlockStart: Integer;
    FModel: string;
    FStopReason: string;
    FStopped: Boolean;
    FErrorText: string;
    FUsage: TAiUsage;
    procedure ReadUsage(AUsage: TJsonObject);
    function StoppedAttempt: TAiAttempt;
    function ErrorAttempt(AStatusCode: Integer; const ABody: string): TAiAttempt;
  protected
    function HasEnded: Boolean; override;
    procedure Feed(const AEvent: TSseEvent); override;
    function AttemptOf(const AReply: IHttpReply): TAiAttempt; override;
  public
    constructor Create(const AKey: string; AWantsJson: Boolean; const AOnText: TAiTextProc;
      const AOnDone: TAiAttemptProc);
  end;

function ClaudeOutcome(AStatusCode: Integer; const AType, ACode: string; out AMayRetry: Boolean): TAiOutcome;
begin
  AMayRetry := False;
  if (AStatusCode = 402) or (AType = 'billing_error') or (ACode = 'enforced_spend_limit_reached') then
    Exit(aoNoCredit);

  if (AStatusCode = 401) or (AStatusCode = 403) or (AType = 'authentication_error') or (AType = 'permission_error') then
    Exit(aoKeyRejected);

  if (AStatusCode = 429) or (AStatusCode >= 500) or (AType = 'rate_limit_error') or (AType = 'overloaded_error') or
    (AType = 'api_error') or (AType = 'timeout_error') then
  begin
    AMayRetry := True;
    Exit(aoBusy);
  end;

  AMayRetry := (AStatusCode = 408) or (AStatusCode = 409);
  Result := aoInvalid;
end;

{$REGION 'TClaudeReading'}

constructor TClaudeReading.Create(const AKey: string; AWantsJson: Boolean; const AOnText: TAiTextProc;
  const AOnDone: TAiAttemptProc);
begin
  inherited Create(AKey, AOnText, AOnDone);
  FWantsJson := AWantsJson;
end;

{ the numbers of a later event are totals, and it may leave some out }
procedure TClaudeReading.ReadUsage(AUsage: TJsonObject);
begin
  if AUsage.Contains('input_tokens') and not AUsage.IsNull('input_tokens') then
    FUsage.InputTokens := AUsage.L['input_tokens'];
  if AUsage.Contains('output_tokens') and not AUsage.IsNull('output_tokens') then
    FUsage.OutputTokens := AUsage.L['output_tokens'];
  if AUsage.Contains('cache_read_input_tokens') and not AUsage.IsNull('cache_read_input_tokens') then
    FUsage.CacheReadTokens := AUsage.L['cache_read_input_tokens'];
  if AUsage.Contains('cache_creation_input_tokens') and not AUsage.IsNull('cache_creation_input_tokens') then
    FUsage.CacheWriteTokens := AUsage.L['cache_creation_input_tokens'];
end;

{ on the connection's thread. An event or a field it does not know is passed over: the service adds some }
procedure TClaudeReading.Feed(const AEvent: TSseEvent);
begin
  var Event := autofree ParseJsonObject(AEvent.Data);
  if Event = nil then
    Exit;

  var Kind := Event.S['type'];
  if Kind = 'message_start' then
  begin
    FModel := Event.O['message'].S['model'];
    if Event.O['message'].Contains('usage') then
      ReadUsage(Event.O['message'].O['usage']);
  end
  else if Kind = 'content_block_start' then
  begin
    var Block := Event.O['content_block'];
    if Block.S['type'] = 'text' then
    begin
      FLastBlockStart := Text.Length;
      AddText(Block.S['text']);
    end
    else if Block.S['type'] = 'fallback' then
      FModel := Block.O['to'].S['model'];
  end
  else if Kind = 'content_block_delta' then
  begin
    if Event.O['delta'].S['type'] = 'text_delta' then
      AddText(Event.O['delta'].S['text']);
  end
  else if Kind = 'message_delta' then
  begin
    if not Event.O['delta'].IsNull('stop_reason') then
      FStopReason := Event.O['delta'].S['stop_reason'];
    if Event.Contains('usage') then
      ReadUsage(Event.O['usage']);
  end
  else if Kind = 'message_stop' then
    FStopped := True
  else if Kind = 'error' then
    FErrorText := AEvent.Data;
end;

{ the whole message came: how it ended }
function TClaudeReading.StoppedAttempt: TAiAttempt;
begin
  Result := TAiAttempt.Failed(aoDone, '');
  Result.Text := Text.ToString;

  if (FStopReason = 'end_turn') or (FStopReason = 'stop_sequence') then
  begin
    { the asked shape is in the last block }
    if FWantsJson then
      Result.Text := Copy(Result.Text, FLastBlockStart + 1, MaxInt);
    Exit;
  end;

  Result.ProblemText := 'The answer stopped: ' + FStopReason;
  if (FStopReason = 'max_tokens') or (FStopReason = 'model_context_window_exceeded') then
    Result.Outcome := aoTruncated
  else if FStopReason = 'refusal' then
    Result.Outcome := aoRefused
  else if FStopReason = 'schema_enforcement_failed' then
  begin
    Result.Outcome := aoSchemaFailed;
    Result.MayRetry := True;
  end
  else
    Result.Outcome := aoInvalid;
end;

{ the service's error document; told apart by status, type and code: its words may change }
function TClaudeReading.ErrorAttempt(AStatusCode: Integer; const ABody: string): TAiAttempt;
begin
  var ErrorType := '';
  var ErrorCode := '';
  var ErrorWords := '';
  var Body := autofree ParseJsonObject(ABody);
  if (Body <> nil) and (Body.Types['error'] = jdtObject) then
  begin
    var Error := Body.O['error'];
    ErrorType := Error.S['type'];
    ErrorWords := Error.S['message'];
    if Error.Types['details'] = jdtObject then
      ErrorCode := Error.O['details'].S['error_code'];
  end;

  var MayRetry: Boolean;
  var Outcome := ClaudeOutcome(AStatusCode, ErrorType, ErrorCode, MayRetry);
  var Problem := Trim(Format('%d %s %s', [AStatusCode, ErrorType, ErrorCode]));
  if ErrorWords <> '' then
    Problem := Problem + ': ' + ErrorWords;
  Result := TAiAttempt.Failed(Outcome, WithoutKey(Problem), MayRetry);
  if (Body <> nil) and (Body.Types['request_id'] = jdtString) then
    Result.RequestId := Body.S['request_id'];
end;

function TClaudeReading.HasEnded: Boolean;
begin
  Result := FStopped or (FErrorText <> '');
end;

function TClaudeReading.AttemptOf(const AReply: IHttpReply): TAiAttempt;
begin
  if FStopped then
    Result := StoppedAttempt
  else if FErrorText <> '' then
    { the stream had begun: 200, then this }
    Result := ErrorAttempt(0, FErrorText)
  else if AReply.IsSuccess then
    Result := UnfinishedAttempt(AReply)
  else
    Result := ErrorAttempt(AReply.StatusCode, AReply.Body);

  Result.Usage := FUsage;
  if Result.Model = '' then
    Result.Model := FModel;
end;

{$ENDREGION}

{$REGION 'TClaudeProvider'}

constructor TClaudeProvider.Create(const AKey: TAiKeyFunc);
begin
  inherited Create;
  FKey := AKey;
  FBaseUrl := 'https://api.anthropic.com';
  FHttp := NewAiHttpClient(120000);
end;

destructor TClaudeProvider.Destroy;
begin
  { the last question may let go of us in its own callback; what still runs is cancelled }
  if FHttp <> nil then
    FHttp.FreeLater;
  inherited;
end;

function TClaudeProvider.DefaultModel: string;
begin
  Result := StandardModel;
end;

function TClaudeProvider.GetIdleTimeoutMs: Integer;
begin
  Result := FHttp.QuietMs;
end;

procedure TClaudeProvider.SetIdleTimeoutMs(AValue: Integer);
begin
  SetIdleTimeout(FHttp, AValue);
end;

procedure TClaudeProvider.SetBaseUrl(const AValue: string);
begin
  var Url := AValue.TrimRight(['/']);
  var IsLocal := False;
  for var Host in ['http://127.0.0.1', 'http://localhost'] do
    if SameText(Url, Host) or StartsText(Host + ':', Url) or StartsText(Host + '/', Url) then
      { "http://localhost:x@elsewhere" names another host }
      IsLocal := Pos('@', Url) = 0;

  if not IsLocal and not StartsText('https://', Url) then
    raise EAiRequest.Create('The service''s address begins with https://');
  FBaseUrl := Url;
end;

function TClaudeProvider.ReadKey(out AKey: string): Boolean;
begin
  AKey := '';
  if Assigned(FKey) then
    AKey := Trim(FKey());
  Result := (AKey <> '') and FitsHeader(AKey);
end;

procedure AddMessage(ABody: TAiBodyWriter; const ARole: string; const AParts: TArray<TAiPart>);
begin
  ABody.Add('{"role":"' + ARole + '","content":[');
  for var I := 0 to High(AParts) do
  begin
    if I > 0 then
      ABody.Add(',');
    if AParts[I].Kind = apText then
      ABody.Add('{"type":"text","text":' + JsonValueText(AParts[I].Text) + '}')
    else
    begin
      ABody.Add('{"type":"' + (if AParts[I].Kind = apPdf then 'document' else 'image') +
        '","source":{"type":"base64","media_type":"' + AParts[I].MediaType + '","data":"');
      ABody.AddData(AParts[I].Data);
      ABody.Add('"}}');
    end;
  end;
  ABody.Add(']}');
end;

function TClaudeProvider.Send(const AQuestion: TAiQuestion; const AOnText: TAiTextProc;
  const AOnDone: TAiAttemptProc): IAiSending;
begin
  Result := nil;
  var Key: string;
  if not ReadKey(Key) then
  begin
    AOnDone(TAiAttempt.Failed(aoKeyRejected, 'There is no API key'));
    Exit;
  end;

  var Body := autofree TAiBodyWriter.Create;
  Body.Add('{"model":' + JsonValueText(AQuestion.Model) + ',"max_tokens":' + IntToStr(AQuestion.MaxTokens) + ',"stream":true');
  if AQuestion.Instructions <> '' then
    Body.Add(',"system":' + JsonValueText(AQuestion.Instructions));
  Body.Add(',"output_config":{"effort":"' + EffortNames[AQuestion.Effort] + '"');
  if AQuestion.Schema <> '' then
    Body.Add(',"format":{"type":"json_schema","schema":' + AQuestion.Schema + '}');
  Body.Add('}');
  if FUsesFallback then
    Body.Add(',"fallbacks":"default"');

  { a conversation is sent whole each time: what the service has read before costs a fraction from its cache }
  if AQuestion.Earlier <> nil then
    Body.Add(',"cache_control":{"type":"ephemeral"}');

  Body.Add(',"messages":[');
  for var Turn in AQuestion.Earlier do
  begin
    AddMessage(Body, if Turn.FromModel then 'assistant' else 'user', Turn.Parts);
    Body.Add(',');
  end;
  AddMessage(Body, 'user', AQuestion.Parts);
  Body.Add(']}');

  var Request := THttpRequest.New('POST', FBaseUrl + '/v1/messages', FHttp)
    .Header('x-api-key', Key)
    .Header('anthropic-version', ApiVersion)
    .ContentType('application/json')
    .BodyBytes(Body.Bytes);
  if FUsesFallback then
    Request.Header('anthropic-beta', FallbackBeta);

  var Reading := TClaudeReading.Create(Key, AQuestion.Schema <> '', AOnText, AOnDone);
  Result := Reading;
  Reading.Start(Request);
end;

function TClaudeProvider.CheckKey(const AOnDone: TAiAttemptProc): IAiSending;
begin
  Result := nil;
  var Key: string;
  if not ReadKey(Key) then
  begin
    AOnDone(TAiAttempt.Failed(aoKeyRejected, 'There is no API key'));
    Exit;
  end;

  var Reading := TClaudeReading.Create(Key, False, nil, AOnDone);
  Result := Reading;
  Reading.StartCheck(THttpRequest.New('GET', FBaseUrl + '/v1/models?limit=1', FHttp)
    .Header('x-api-key', Key)
    .Header('anthropic-version', ApiVersion));
end;

{$ENDREGION}

end.
