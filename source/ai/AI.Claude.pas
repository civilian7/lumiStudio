unit AI.Claude;

{ Claude (Anthropic) behind AI.Client: the Messages API over HTTP, always as a stream - a long answer then does not run
  into a time limit, and cancelling is closing the connection.

  The key is asked for with every sending and goes into the request's header only: never into a text of an answer.
  Thinking and sampling are not sent: the current models refuse the settings; TAiEffort is what steers them. }

interface

{$REGION 'uses'}
uses
  System.SysUtils,

  Net.HttpClient,
  AI.Client;
{$ENDREGION}

type
  { the API key; '' when there is none. Called on a thread of the client's }
  TAiKeyFunc = reference to function: string;

  TClaudeProvider = class(TInterfacedObject, IAiProvider)
  strict private
    FKey: TAiKeyFunc;
    FHttp: IHttpClient;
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
  System.Classes,
  System.SyncObjs,
  System.StrUtils,

  System.Json,
  System.Base64,
  Net.HttpSse,
  Net.HttpRequest;
{$ENDREGION}

const
  ApiVersion = '2026-10-21';
  FallbackBeta = 'server-side-fallback-2026-07-01';
  EffortNames: array[TAiEffort] of string = ('low', 'medium', 'high', 'xhigh', 'max');

type
  { one answer as it comes in }
  TClaudeReading = class(TInterfacedObject, IAiSending)
  strict private
    FLock: TCriticalSection;
    FCall: IHttpCall;
    FFinished: Boolean;
    FCancelled: Boolean;
    FKey: string;
    FWantsJson: Boolean;
    FOnText: TAiTextProc;
    FOnDone: TAiAttemptProc;
    { the text blocks; where each starts in FText }
    FText: TStringBuilder;
    FLastBlockStart: Integer;
    FModel: string;
    FStopReason: string;
    FStopped: Boolean;
    FErrorText: string;
    FUsage: TAiUsage;
    procedure ReadUsage(AUsage: TJsonObject);
    function StoppedAttempt: TAiAttempt;
    function ErrorAttempt(AStatusCode: Integer; const ABody: string): TAiAttempt;
    function WithoutKey(const AText: string): string;
  public
    constructor Create(const AKey: string; AWantsJson: Boolean; const AOnText: TAiTextProc;
      const AOnDone: TAiAttemptProc);
    destructor Destroy; override;
    procedure Attach(const ACall: IHttpCall);
    procedure Feed(const AEvent: TSseEvent);
    procedure Finish(const AReply: IHttpReply);
    procedure FinishKeyCheck(const AReply: IHttpReply);
    procedure Cancel;
  end;

  { the request's bytes, put together without a picture ever being a string }
  TBodyWriter = class
  strict private
    FStream: TMemoryStream;
  public
    constructor Create;
    destructor Destroy; override;
    procedure Add(const AText: string);
    procedure AddData(const AData: TBytes);
    function Bytes: TBytes;
  end;

function Quoted(const AText: string): string;
begin
  Result := JsonValueText(AText);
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

{$REGION 'TBodyWriter'}

constructor TBodyWriter.Create;
begin
  inherited Create;
  FStream := TMemoryStream.Create;
end;

destructor TBodyWriter.Destroy;
begin
  FStream.Free;
  inherited;
end;

procedure TBodyWriter.Add(const AText: string);
begin
  var TextBytes := TEncoding.UTF8.GetBytes(AText);
  if Length(TextBytes) > 0 then
    FStream.WriteBuffer(TextBytes[0], Length(TextBytes));
end;

procedure TBodyWriter.AddData(const AData: TBytes);
begin
  var Encoded := TBase64.EncodeToBytes(AData, False, True);
  if Length(Encoded) > 0 then
    FStream.WriteBuffer(Encoded[0], Length(Encoded));
end;

function TBodyWriter.Bytes: TBytes;
begin
  SetLength(Result, FStream.Size);
  if FStream.Size > 0 then
    Move(FStream.Memory^, Result[0], FStream.Size);
end;

{$ENDREGION}

{$REGION 'TClaudeReading'}

constructor TClaudeReading.Create(const AKey: string; AWantsJson: Boolean; const AOnText: TAiTextProc;
  const AOnDone: TAiAttemptProc);
begin
  inherited Create;
  FLock := TCriticalSection.Create;
  FText := TStringBuilder.Create;
  FKey := AKey;
  FWantsJson := AWantsJson;
  FOnText := AOnText;
  FOnDone := AOnDone;
end;

destructor TClaudeReading.Destroy;
begin
  FText.Free;
  FLock.Free;
  inherited;
end;

{ the call holds our callbacks, and those hold us: kept only while it runs }
procedure TClaudeReading.Attach(const ACall: IHttpCall);
begin
  var IsLate: Boolean;
  FLock.Enter;
  try
    IsLate := FCancelled;
    if not FFinished then
      FCall := ACall;
  finally
    FLock.Leave;
  end;

  if IsLate then
    ACall.Cancel;
end;

procedure TClaudeReading.Cancel;
begin
  var Call: IHttpCall;
  FLock.Enter;
  try
    FCancelled := True;
    Call := FCall;
  finally
    FLock.Leave;
  end;

  if Call <> nil then
    Call.Cancel;
end;

function TClaudeReading.WithoutKey(const AText: string): string;
begin
  Result := if FKey <> '' then StringReplace(AText, FKey, '***', [rfReplaceAll]) else AText;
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
      FLastBlockStart := FText.Length;
      FText.Append(Block.S['text']);
      if Assigned(FOnText) and (Block.S['text'] <> '') then
        FOnText(Block.S['text']);
    end
    else if Block.S['type'] = 'fallback' then
      FModel := Block.O['to'].S['model'];
  end
  else if Kind = 'content_block_delta' then
  begin
    if Event.O['delta'].S['type'] = 'text_delta' then
    begin
      var Piece := Event.O['delta'].S['text'];
      FText.Append(Piece);
      if Assigned(FOnText) then
        FOnText(Piece);
    end;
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
  Result.Text := FText.ToString;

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

procedure TClaudeReading.Finish(const AReply: IHttpReply);
begin
  var Attempt: TAiAttempt;
  if FStopped then
    Attempt := StoppedAttempt
  else if FErrorText <> '' then
    { the stream had begun: 200, then this }
    Attempt := ErrorAttempt(0, FErrorText)
  else if AReply.StatusCode = 0 then
    { the HTTP client's own words: 408 when nothing came for IdleTimeoutMs }
    Attempt := TAiAttempt.Failed(if AReply.Error.StartsWith('408') then aoTimedOut else aoOffline,
      WithoutKey(AReply.Error), True)
  else if AReply.IsSuccess then
  begin
    if SCMediaTypeOf(AReply.ContentType) = 'text/event-stream' then
      Attempt := TAiAttempt.Failed(aoOffline, 'The answer broke off', True)
    else
      Attempt := TAiAttempt.Failed(aoInvalid, 'Not an answer of the service: ' + AReply.ContentType);
  end
  else
    Attempt := ErrorAttempt(AReply.StatusCode, AReply.Body);

  Attempt.StatusCode := AReply.StatusCode;
  Attempt.Usage := FUsage;
  if Attempt.Model = '' then
    Attempt.Model := FModel;

  if AReply.StatusCode <> 0 then
  begin
    if AReply.GetHeader('request-id') <> '' then
      Attempt.RequestId := AReply.GetHeader('request-id');

    { the service knows better than the status whether it helps to come back, but for a limit reached }
    var ShouldRetry := AReply.GetHeader('x-should-retry');
    if (Attempt.Outcome in [aoBusy, aoInvalid, aoKeyRejected]) and not AReply.IsSuccess then
      if SameText(ShouldRetry, 'true') then
        Attempt.MayRetry := True
      else if SameText(ShouldRetry, 'false') then
        Attempt.MayRetry := False;

    var Seconds := StrToIntDef(AReply.GetHeader('retry-after'), -1);
    if (Seconds >= 0) and (Seconds <= 86400) then
      Attempt.RetryAfterMs := Seconds * 1000;
  end;

  FLock.Enter;
  try
    FFinished := True;
    FCall := nil;
  finally
    FLock.Leave;
  end;
  FOnDone(Attempt);
end;

procedure TClaudeReading.FinishKeyCheck(const AReply: IHttpReply);
begin
  if AReply.IsSuccess then
  begin
    FStopped := True;
    FStopReason := 'end_turn';
  end;
  Finish(AReply);
end;

{$ENDREGION}

{$REGION 'TClaudeProvider'}

constructor TClaudeProvider.Create(const AKey: TAiKeyFunc);
begin
  inherited Create;
  FKey := AKey;
  FBaseUrl := 'https://api.anthropic.com';
  { its own: the key must not follow a redirection to another host. How many go together is the client's to say }
  FHttp := THttpClient.Create(1, 64);
  FHttp.FollowRedirects := False;
  FHttp.UseCookies := False;
  FHttp.TimeoutMs := 120000;
end;

function TClaudeProvider.DefaultModel: string;
begin
  Result := StandardModel;
end;

function TClaudeProvider.GetIdleTimeoutMs: Integer;
begin
  Result := FHttp.TimeoutMs;
end;

procedure TClaudeProvider.SetIdleTimeoutMs(AValue: Integer);
begin
  FHttp.TimeoutMs := AValue;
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
  Result := AKey <> '';

  { it goes into a header line }
  for var KeyChar in AKey do
    if (KeyChar <= ' ') or (KeyChar > '~') then
      Exit(False);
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

  var Body := autofree TBodyWriter.Create;
  Body.Add('{"model":' + Quoted(AQuestion.Model) + ',"max_tokens":' + IntToStr(AQuestion.MaxTokens) + ',"stream":true');
  if AQuestion.Instructions <> '' then
    Body.Add(',"system":' + Quoted(AQuestion.Instructions));
  Body.Add(',"output_config":{"effort":"' + EffortNames[AQuestion.Effort] + '"');
  if AQuestion.Schema <> '' then
    Body.Add(',"format":{"type":"json_schema","schema":' + AQuestion.Schema + '}');
  Body.Add('}');
  if FUsesFallback then
    Body.Add(',"fallbacks":"default"');

  Body.Add(',"messages":[{"role":"user","content":[');
  for var I := 0 to High(AQuestion.Parts) do
  begin
    if I > 0 then
      Body.Add(',');
    if AQuestion.Parts[I].Kind = apText then
      Body.Add('{"type":"text","text":' + Quoted(AQuestion.Parts[I].Text) + '}')
    else
    begin
      Body.Add('{"type":"' + (if AQuestion.Parts[I].Kind = apPdf then 'document' else 'image') +
        '","source":{"type":"base64","media_type":"' + AQuestion.Parts[I].MediaType + '","data":"');
      Body.AddData(AQuestion.Parts[I].Data);
      Body.Add('"}}');
    end;
  end;
  Body.Add(']}]}');

  var Request := THttpRequest.New('POST', FBaseUrl + '/v1/messages', FHttp)
    .Header('x-api-key', Key)
    .Header('anthropic-version', ApiVersion)
    .ContentType('application/json')
    .BodyBytes(Body.Bytes);
  if FUsesFallback then
    Request.Header('anthropic-beta', FallbackBeta);

  var Reading := TClaudeReading.Create(Key, AQuestion.Schema <> '', AOnText, AOnDone);
  Result := Reading;
  var Kept: IAiSending := Reading;
  Reading.Attach(Request.SendEvents(
    procedure(const AEvent: TSseEvent)
    begin
      (Kept as TClaudeReading).Feed(AEvent);
    end,
    procedure(const AReply: IHttpReply)
    begin
      (Kept as TClaudeReading).Finish(AReply);
    end));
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
  var Kept: IAiSending := Reading;
  Reading.Attach(THttpRequest.New('GET', FBaseUrl + '/v1/models?limit=1', FHttp)
    .Header('x-api-key', Key)
    .Header('anthropic-version', ApiVersion)
    .SendLines(nil,
      procedure(const AReply: IHttpReply)
      begin
        (Kept as TClaudeReading).FinishKeyCheck(AReply);
      end));
end;

{$ENDREGION}

end.
