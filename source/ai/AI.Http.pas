unit AI.Http;

{ What the providers that ask over HTTP share: the request's bytes, and one answer read as a stream of events. A provider
  says what the events mean (Feed) and how the end is to be taken (AttemptOf). }

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.SyncObjs,

  Net.HttpSse,
  Net.Http.Client,
  Net.HttpRequest,
  AI.Client;
{$ENDREGION}

type
  { the request's bytes, put together without a picture ever being a string }
  TAiBodyWriter = class
  strict private
    FStream: TMemoryStream;
  public
    constructor Create;
    destructor Destroy; override;
    procedure Add(const AText: string);
    { as base64 }
    procedure AddData(const AData: TBytes);
    function Bytes: TBytes;
  end;

  TAiHttpReading = class(TInterfacedObject, IAiSending)
  strict private
    FLock: TCriticalSection;
    FCall: IHttpCall;
    FFinished: Boolean;
    FCancelled: Boolean;
    FKey: string;
    FOnText: TAiTextProc;
    FOnDone: TAiAttemptProc;
    FText: TStringBuilder;
    procedure Attach(const ACall: IHttpCall);
    procedure Finish(const AReply: IHttpReply; AIsCheck: Boolean);
  protected
    procedure Feed(const AEvent: TSseEvent); virtual; abstract;
    { of a reply that came; what the headers say is added after it }
    function AttemptOf(const AReply: IHttpReply): TAiAttempt; virtual; abstract;
    { the events told the end of the answer, or an error: what the connection does after it does not matter }
    function HasEnded: Boolean; virtual; abstract;
    { a good status, and yet no end of the answer }
    function UnfinishedAttempt(const AReply: IHttpReply): TAiAttempt;
    procedure AddText(const APiece: string);
    function WithoutKey(const AText: string): string;
    property Text: TStringBuilder read FText;
  public
    constructor Create(const AKey: string; const AOnText: TAiTextProc; const AOnDone: TAiAttemptProc);
    destructor Destroy; override;
    procedure Start(const ARequest: IHttpRequestBuilder);
    { a request that asks nothing: a good status is all it wants }
    procedure StartCheck(const ARequest: IHttpRequestBuilder);
    procedure Cancel;
  end;

{ a client of the provider's own: a key must not follow a redirection to another host. How many questions go together
  is TAiClient's to say. The caller frees it }
function NewAiHttpClient(AIdleTimeoutMs: Integer): THttpClient;
{ how long nothing may come, the connecting too }
procedure SetIdleTimeout(AClient: THttpClient; AIdleTimeoutMs: Integer);

{ may AText stand in a header line? }
function FitsHeader(const AText: string): Boolean;

implementation

{$REGION 'uses'}
uses
  System.Base64,
  Net.Http.Client.Tls;
{$ENDREGION}

function NewAiHttpClient(AIdleTimeoutMs: Integer): THttpClient;
begin
  Result := THttpClient.Create;
  Result.TlsFactory := OpenSslTls;
  Result.MaxPerHost := 64;
  Result.FollowRedirects := False;
  SetIdleTimeout(Result, AIdleTimeoutMs);
end;

procedure SetIdleTimeout(AClient: THttpClient; AIdleTimeoutMs: Integer);
begin
  AClient.QuietMs := AIdleTimeoutMs;
  AClient.ConnectMs := AIdleTimeoutMs;
end;

function FitsHeader(const AText: string): Boolean;
begin
  for var TextChar in AText do
    if (TextChar <= ' ') or (TextChar > '~') then
      Exit(False);
  Result := True;
end;

{$REGION 'TAiBodyWriter'}

constructor TAiBodyWriter.Create;
begin
  inherited Create;
  FStream := TMemoryStream.Create;
end;

destructor TAiBodyWriter.Destroy;
begin
  FStream.Free;
  inherited;
end;

procedure TAiBodyWriter.Add(const AText: string);
begin
  var TextBytes := TEncoding.UTF8.GetBytes(AText);
  if Length(TextBytes) > 0 then
    FStream.WriteBuffer(TextBytes[0], Length(TextBytes));
end;

procedure TAiBodyWriter.AddData(const AData: TBytes);
begin
  var Encoded := TBase64.EncodeToBytes(AData, False, True);
  if Length(Encoded) > 0 then
    FStream.WriteBuffer(Encoded[0], Length(Encoded));
end;

function TAiBodyWriter.Bytes: TBytes;
begin
  SetLength(Result, FStream.Size);
  if FStream.Size > 0 then
    Move(FStream.Memory^, Result[0], FStream.Size);
end;

{$ENDREGION}

{$REGION 'TAiHttpReading'}

constructor TAiHttpReading.Create(const AKey: string; const AOnText: TAiTextProc; const AOnDone: TAiAttemptProc);
begin
  inherited Create;
  FLock := TCriticalSection.Create;
  FText := TStringBuilder.Create;
  FKey := AKey;
  FOnText := AOnText;
  FOnDone := AOnDone;
end;

destructor TAiHttpReading.Destroy;
begin
  FText.Free;
  FLock.Free;
  inherited;
end;

procedure TAiHttpReading.Start(const ARequest: IHttpRequestBuilder);
begin
  var Kept: IAiSending := Self;
  Attach(ARequest.SendEvents(
    procedure(const AEvent: TSseEvent)
    begin
      (Kept as TAiHttpReading).Feed(AEvent);
    end,
    procedure(const AReply: IHttpReply)
    begin
      (Kept as TAiHttpReading).Finish(AReply, False);
    end));
end;

procedure TAiHttpReading.StartCheck(const ARequest: IHttpRequestBuilder);
begin
  var Kept: IAiSending := Self;
  Attach(ARequest.SendLines(nil,
    procedure(const AReply: IHttpReply)
    begin
      (Kept as TAiHttpReading).Finish(AReply, True);
    end));
end;

{ the call holds our callbacks, and those hold us: kept only while it runs }
procedure TAiHttpReading.Attach(const ACall: IHttpCall);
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

procedure TAiHttpReading.Cancel;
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

procedure TAiHttpReading.AddText(const APiece: string);
begin
  if APiece = '' then
    Exit;

  FText.Append(APiece);
  if Assigned(FOnText) then
    FOnText(APiece);
end;

function TAiHttpReading.WithoutKey(const AText: string): string;
begin
  Result := if FKey <> '' then StringReplace(AText, FKey, '***', [rfReplaceAll]) else AText;
end;

function TAiHttpReading.UnfinishedAttempt(const AReply: IHttpReply): TAiAttempt;
begin
  if MediaTypeOf(AReply.ContentType) = 'text/event-stream' then
    Result := TAiAttempt.Failed(aoOffline, 'The answer broke off', True)
  else
    Result := TAiAttempt.Failed(aoInvalid, 'Not an answer of the service: ' + AReply.ContentType);
end;

procedure TAiHttpReading.Finish(const AReply: IHttpReply; AIsCheck: Boolean);
begin
  var Attempt: TAiAttempt;
  if (AReply.StatusCode = 0) and HasEnded then
    Attempt := AttemptOf(AReply)
  else if (AReply.StatusCode = 0) and (AReply.Error = 'Cancelled') then
    { not by the caller, whose call has ended by then: the program is ending, and sending again only holds it up }
    Attempt := TAiAttempt.Failed(aoCancelled, 'Cancelled')
  else if AReply.StatusCode = 0 then
    { the HTTP client's own words: 408 when nothing came for the idle time }
    Attempt := TAiAttempt.Failed(if AReply.Error.StartsWith('408') then aoTimedOut else aoOffline,
      WithoutKey(AReply.Error), True)
  else if AIsCheck and AReply.IsSuccess then
    Attempt := TAiAttempt.Failed(aoDone, '')
  else
    Attempt := AttemptOf(AReply);
  Attempt.StatusCode := AReply.StatusCode;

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

{$ENDREGION}

end.
