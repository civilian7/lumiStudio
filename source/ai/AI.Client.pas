unit AI.Client;

{ Asking an AI service: one question - text, pictures, PDF - and its answer, in a shape the application names when it
  wants one. The service is behind IAiProvider, which the application chooses: Claude with an API key (AI.Claude), the
  user's own Claude Code (AI.ClaudeCode), a model on one's own machine (AI.Local), or a pretended one for tests (AI.Testing).

    Client := TAiClient.Create(TClaudeProvider.Create(ReadKey));
    Client.NewRequest.Picture(Photo).Text('...').AnswerSchema(Schema).AskAsync(ShowAnswer);

  A failure is not raised: the answer's Outcome says how it ended. Raised is only what the program did wrong
  (EAiRequest). A callback comes exactly once, after a Cancel too (aoCancelled); once the client is freed none comes
  any more, not even one that was already waiting for the main thread. Free the client on the main thread, and not
  in one of its callbacks. }

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.SyncObjs,
  System.Generics.Collections,
  System.Json;
{$ENDREGION}

type
  { the program asked for something that cannot be: no picture in the bytes, no JSON in the schema, Ask in a callback }
  EAiRequest = class(Exception);

  { how a question ended; only aoDone has an answer to use }
  TAiOutcome = (
    aoDone,
    { cut short at MaxTokens (or the model's own limit): ask again with more }
    aoTruncated,
    { the service declined; the same question again does not help }
    aoRefused,
    { no answer in the asked shape }
    aoSchemaFailed,
    { no key, or one the service does not take }
    aoKeyRejected,
    { the program that does the asking is not on this machine (AI.ClaudeCode) }
    aoNotInstalled,
    { nothing left to pay with, or the monthly limit }
    aoNoCredit,
    { too many questions or the service is overloaded, after the retries }
    aoBusy,
    { no connection, or it broke }
    aoOffline,
    aoTimedOut,
    aoCancelled,
    { the service does not take the question, or its answer cannot be read. A spending limit the user set is here
      too: the service gives it no code of its own }
    aoInvalid);

  { how much the model thinks before it answers: quality against time and tokens }
  TAiEffort = (aeLow, aeMedium, aeHigh, aeXHigh, aeMax);

  TAiUsage = record
    InputTokens: Int64;
    OutputTokens: Int64;
    CacheReadTokens: Int64;
    CacheWriteTokens: Int64;
    procedure Add(const AOther: TAiUsage);
  end;

  IAiAnswer = interface
    ['{5B0E1C52-6E0B-4E0C-9C35-0D6D1B7A2E11}']
    function GetOutcome: TAiOutcome;
    function GetIsDone: Boolean;
    function GetText: string;
    function GetProblemText: string;
    function GetStatusCode: Integer;
    function GetRequestId: string;
    function GetModel: string;
    function GetUsage: TAiUsage;
    function GetAttempts: Integer;
    function GetJson: TJsonObject;

    { True where the field of Json is missing or null: read into a record, null looks like 0 or '' }
    function IsNull(const AField: string): Boolean;

    property Outcome: TAiOutcome read GetOutcome;
    { Outcome = aoDone }
    property IsDone: Boolean read GetIsDone;
    property Text: string read GetText;
    { what went wrong, for a log: the service's own words, never the key. '' when done }
    property ProblemText: string read GetProblemText;
    { the service's HTTP status; 0 when there is none to tell }
    property StatusCode: Integer read GetStatusCode;
    { what the service's support asks for }
    property RequestId: string read GetRequestId;
    { the model that answered }
    property Model: string read GetModel;
    { every attempt the service told the tokens of, together }
    property Usage: TAiUsage read GetUsage;
    property Attempts: Integer read GetAttempts;
    { the answer in the asked shape; the answer owns it. nil without AnswerSchema or unless IsDone }
    property Json: TJsonObject read GetJson;
  end;

  TAiPartKind = (apText, apPicture, apPdf);

  TAiPart = record
    Kind: TAiPartKind;
    Text: string;
    Data: TBytes;
    MediaType: string;
    class function OfText(const AText: string): TAiPart; static;
    { JPEG, PNG, GIF or WebP, told from the bytes; EAiRequest for anything else }
    class function OfPicture(const AData: TBytes): TAiPart; static;
    class function OfPdf(const AData: TBytes): TAiPart; static;
  end;

  { what one side said before the question }
  TAiTurn = record
    { an answer of the model's, in words; else the user's }
    FromModel: Boolean;
    Parts: TArray<TAiPart>;
  end;

  TAiAnswerProc = reference to procedure(const AAnswer: IAiAnswer);
  TAiTextProc = reference to procedure(const APiece: string);

  { a question under way }
  IAiCall = interface
    ['{0C5F6B7E-3C1D-4B5A-8B0B-9A7C5C1E2F22}']
    function GetIsStarted: Boolean;
    function GetIsDone: Boolean;
    function GetAnswer: IAiAnswer;

    { ends it with aoCancelled; nothing when it has ended }
    procedure Cancel;
    function WaitFor(ATimeoutMs: Cardinal = INFINITE): Boolean;

    { False while it waits its turn (MaxParallel) }
    property IsStarted: Boolean read GetIsStarted;
    property IsDone: Boolean read GetIsDone;
    { nil until it ended }
    property Answer: IAiAnswer read GetAnswer;
  end;

  { one question; the parts go in the order they were added. It can be asked again }
  IAiRequest = interface
    ['{8D2B6A14-7F53-4C0E-A6D1-4E3F0B9C7A33}']
    function Model(const AValue: string): IAiRequest;
    function Effort(AValue: TAiEffort): IAiRequest;
    { the longest answer, the model's thinking included }
    function MaxTokens(AValue: Integer): IAiRequest;
    { who the model is and what holds for every answer (the system prompt) }
    function Instructions(const AText: string): IAiRequest;
    function Text(const AText: string): IAiRequest;
    { JPEG, PNG, GIF or WebP, told from the bytes }
    function Picture(const AData: TBytes): IAiRequest;
    function Pdf(const AData: TBytes): IAiRequest;
    { the conversation this question goes on with (AI.Conversation keeps one). The service remembers nothing: all of it
      is sent, and paid for, each time }
    function Earlier(const ATurns: TArray<TAiTurn>): IAiRequest;
    { the answer is a JSON object of this JSON Schema; sent as it is }
    function AnswerSchema(const AJsonSchema: string): IAiRequest;
    { the answer's text as it comes: on the thread of the callback; of Ask, on the asking one }
    function OnText(const AProc: TAiTextProc): IAiRequest;

    function Ask: IAiAnswer;
    { the callback comes on the main thread, or on a thread of the client's (keep it short there) }
    function AskAsync(const ACallback: TAiAnswerProc; AOnMainThread: Boolean = True): IAiCall;
  end;

  {$REGION 'What a provider works with'}

  TAiQuestion = record
    Model: string;
    Effort: TAiEffort;
    MaxTokens: Integer;
    Instructions: string;
    { the conversation before Parts: the user's and the model's turns by turns, beginning with the user's }
    Earlier: TArray<TAiTurn>;
    Parts: TArray<TAiPart>;
    { '' for an answer in words }
    Schema: string;
  end;

  { the end of one sending }
  TAiAttempt = record
    Outcome: TAiOutcome;
    Text: string;
    ProblemText: string;
    StatusCode: Integer;
    RequestId: string;
    Model: string;
    Usage: TAiUsage;
    { the same question again can help }
    MayRetry: Boolean;
    { how long the service wants us to wait; -1 when it does not say }
    RetryAfterMs: Integer;
    class function Failed(AOutcome: TAiOutcome; const AProblemText: string; AMayRetry: Boolean = False): TAiAttempt; static;
  end;

  TAiAttemptProc = reference to procedure(const AAttempt: TAiAttempt);

  IAiSending = interface
    ['{F1D7A0C3-2B64-4E8F-B7A9-6C5D4E3F2A44}']
    procedure Cancel;
  end;

  { an AI service. Neither function waits: AOnDone comes once, on any thread, also during the call itself.
    They must not keep the client or the provider alive in what they leave running }
  IAiProvider = interface
    ['{3A9C8E70-5D12-4F6B-9E84-7B6A5C4D3E55}']
    function Send(const AQuestion: TAiQuestion; const AOnText: TAiTextProc; const AOnDone: TAiAttemptProc): IAiSending;
    { asks nothing and costs nothing: aoDone when the service takes the key }
    function CheckKey(const AOnDone: TAiAttemptProc): IAiSending;
    function DefaultModel: string;
  end;

  {$ENDREGION}

  { asks the questions of a whole program, a few at a time; any thread may use it }
  TAiClient = class
  strict private
    FEngine: IInterface;
    FProvider: IAiProvider;
    function GetDeadlineMs: Integer;
    function GetMaxAttempts: Integer;
    function GetMaxParallel: Integer;
    procedure SetDeadlineMs(AValue: Integer);
    procedure SetMaxAttempts(AValue: Integer);
    procedure SetMaxParallel(AValue: Integer);
  public
    DefaultModel: string;
    DefaultEffort: TAiEffort;
    DefaultMaxTokens: Integer;

    constructor Create(const AProvider: IAiProvider);
    destructor Destroy; override;

    function NewRequest: IAiRequest;
    { does the service take the key? Asks nothing and costs nothing; whether there is money left it does not tell }
    function CheckKey: IAiAnswer;
    function CheckKeyAsync(const ACallback: TAiAnswerProc; AOnMainThread: Boolean = True): IAiCall;
    procedure CancelAll;

    { how often a question is sent at most (3) }
    property MaxAttempts: Integer read GetMaxAttempts write SetMaxAttempts;
    { how many questions are under way together (2); the others wait their turn }
    property MaxParallel: Integer read GetMaxParallel write SetMaxParallel;
    { for one question, from its first sending, every attempt together (600000) }
    property DeadlineMs: Integer read GetDeadlineMs write SetDeadlineMs;
  end;

{ the file kind of a picture's first bytes; '' when it is none the services take }
function PictureMediaType(const AData: TBytes): string;

implementation

{$REGION 'uses'}
uses
  System.Log;
{$ENDREGION}

const
  FirstPauseMs = 500;
  LongestPauseMs = 8000;

threadvar
  { this thread is running one of our callbacks off the main thread }
  GInCallback: Boolean;

type
  TCallState = (csWaiting, csSending, csPausing, csEnded);

  TAiEngine = class;

  TAiAnswer = class(TInterfacedObject, IAiAnswer)
  strict private
    FLast: TAiAttempt;
    FUsage: TAiUsage;
    FAttempts: Integer;
    FJson: TJsonObject;
  public
    constructor Create(const ALast: TAiAttempt; const AUsage: TAiUsage; AAttempts: Integer; AWantsJson: Boolean);
    destructor Destroy; override;
    function GetOutcome: TAiOutcome;
    function GetIsDone: Boolean;
    function GetText: string;
    function GetProblemText: string;
    function GetStatusCode: Integer;
    function GetRequestId: string;
    function GetModel: string;
    function GetUsage: TAiUsage;
    function GetAttempts: Integer;
    function GetJson: TJsonObject;
    function IsNull(const AField: string): Boolean;
  end;

  { the fields are the engine's, under its lock }
  TAiCall = class(TInterfacedObject, IAiCall)
  public
    Engine: TAiEngine;
    EngineRef: IInterface;
    State: TCallState;
    IsKeyCheck: Boolean;
    Question: TAiQuestion;
    TextProc: TAiTextProc;
    AnswerProc: TAiAnswerProc;
    OnMainThread: Boolean;
    { Ask: the asking thread hands the pieces out itself }
    IsAsked: Boolean;
    Pieces: TArray<string>;
    TextGiven: Boolean;
    Started: Boolean;
    Attempts: Integer;
    SchemaFailures: Integer;
    Usage: TAiUsage;
    Deadline: UInt64;
    PauseUntil: UInt64;
    { what the pause is for: the answer when no time is left for another attempt }
    LastAttempt: TAiAttempt;
    Sending: IAiSending;
    Answer: IAiAnswer;
    Ended: TEvent;
    Signal: TEvent;
    constructor Create(AEngine: TAiEngine);
    destructor Destroy; override;
    procedure Cancel;
    function WaitFor(ATimeoutMs: Cardinal = INFINITE): Boolean;
    function GetIsStarted: Boolean;
    function GetIsDone: Boolean;
    function GetAnswer: IAiAnswer;
  end;

  TEngineThread = class(TThread)
  strict private
    FEngine: TAiEngine;
  protected
    procedure Execute; override;
  public
    constructor Create(AEngine: TAiEngine);
  end;

  { What outlives the client while something still runs: every closure holds it, never the client }
  TAiEngine = class(TInterfacedObject)
  strict private
    FLock: TCriticalSection;
    FWake: TEvent;
    FThread: TEngineThread;
    FProvider: IAiProvider;
    { in the order they were asked, until they ended }
    FCalls: TList<TAiCall>;
    { ended, their callbacks still to come }
    FEndings: TQueue<TAiCall>;
    FClosed: Boolean;
    FTextRunning: Integer;
    procedure EndCall(ACall: TAiCall; const ALast: TAiAttempt; out ASending: IAiSending);
    procedure SendCall(ACall: TAiCall);
    procedure AttemptDone(ACall: TAiCall; AAttemptNo: Integer; const AAttempt: TAiAttempt);
    procedure TextCame(ACall: TAiCall; AAttemptNo: Integer; const APiece: string);
    procedure RunAnswerProc(ACall: TAiCall);
    procedure LetGo(ACall: TAiCall);
  public
    MaxAttempts: Integer;
    MaxParallel: Integer;
    DeadlineMs: Integer;
    constructor Create(const AProvider: IAiProvider);
    destructor Destroy; override;
    procedure Close;
    procedure Add(ACall: TAiCall);
    procedure CancelCall(ACall: TAiCall);
    procedure CancelAll;
    procedure WorkLoop;
    function IsClosed: Boolean;
    property Guard: TCriticalSection read FLock;
  end;

  TAiRequest = class(TInterfacedObject, IAiRequest)
  strict private
    FEngine: TAiEngine;
    FEngineRef: IInterface;
    FQuestion: TAiQuestion;
    FTextProc: TAiTextProc;
    function NewCall: TAiCall;
  public
    constructor Create(AEngine: TAiEngine; const AQuestion: TAiQuestion);
    function Model(const AValue: string): IAiRequest;
    function Effort(AValue: TAiEffort): IAiRequest;
    function MaxTokens(AValue: Integer): IAiRequest;
    function Instructions(const AText: string): IAiRequest;
    function Text(const AText: string): IAiRequest;
    function Picture(const AData: TBytes): IAiRequest;
    function Pdf(const AData: TBytes): IAiRequest;
    function Earlier(const ATurns: TArray<TAiTurn>): IAiRequest;
    function AnswerSchema(const AJsonSchema: string): IAiRequest;
    function OnText(const AProc: TAiTextProc): IAiRequest;
    function Ask: IAiAnswer;
    function AskAsync(const ACallback: TAiAnswerProc; AOnMainThread: Boolean = True): IAiCall;
  end;

function PictureMediaType(const AData: TBytes): string;
begin
  Result := '';
  if Length(AData) < 12 then
    Exit;

  if (AData[0] = $FF) and (AData[1] = $D8) and (AData[2] = $FF) then
    Exit('image/jpeg');

  if (AData[0] = $89) and (AData[1] = $50) and (AData[2] = $4E) and (AData[3] = $47) then
    Exit('image/png');

  if (AData[0] = $47) and (AData[1] = $49) and (AData[2] = $46) and (AData[3] = $38) then
    Exit('image/gif');

  if (AData[0] = $52) and (AData[1] = $49) and (AData[2] = $46) and (AData[3] = $46) and
    (AData[8] = $57) and (AData[9] = $45) and (AData[10] = $42) and (AData[11] = $50) then
    Exit('image/webp');
end;

{ waits for a call on the thread that asked, handing out the text on the way }
function WaitForAnswer(const ACall: TAiCall): IAiAnswer;
begin
  repeat
    ACall.Signal.WaitFor(INFINITE);

    var HasEnded: Boolean;
    var Pieces: TArray<string>;
    ACall.Engine.Guard.Enter;
    try
      HasEnded := ACall.State = csEnded;
      Pieces := ACall.Pieces;
      ACall.Pieces := nil;
      Result := ACall.Answer;
    finally
      ACall.Engine.Guard.Leave;
    end;

    for var Piece in Pieces do
      ACall.TextProc(Piece);

    if HasEnded then
      Exit;
  until False;
end;

procedure CheckMayWait;
begin
  if GInCallback then
    raise EAiRequest.Create('Ask waits for the thread this callback runs on: use AskAsync here');
end;

{$REGION 'TAiPart, TAiUsage, TAiAttempt'}

class function TAiPart.OfText(const AText: string): TAiPart;
begin
  Result := Default(TAiPart);
  Result.Kind := apText;
  Result.Text := AText;
end;

class function TAiPart.OfPicture(const AData: TBytes): TAiPart;
begin
  Result := Default(TAiPart);
  Result.Kind := apPicture;
  Result.Data := AData;
  Result.MediaType := PictureMediaType(AData);
  if Result.MediaType = '' then
    raise EAiRequest.Create('The picture is not a JPEG, PNG, GIF or WebP');
end;

class function TAiPart.OfPdf(const AData: TBytes): TAiPart;
begin
  if (Length(AData) < 5) or (AData[0] <> $25) or (AData[1] <> $50) or (AData[2] <> $44) or (AData[3] <> $46) then
    raise EAiRequest.Create('The document is not a PDF');

  Result := Default(TAiPart);
  Result.Kind := apPdf;
  Result.Data := AData;
  Result.MediaType := 'application/pdf';
end;

procedure TAiUsage.Add(const AOther: TAiUsage);
begin
  Inc(InputTokens, AOther.InputTokens);
  Inc(OutputTokens, AOther.OutputTokens);
  Inc(CacheReadTokens, AOther.CacheReadTokens);
  Inc(CacheWriteTokens, AOther.CacheWriteTokens);
end;

class function TAiAttempt.Failed(AOutcome: TAiOutcome; const AProblemText: string; AMayRetry: Boolean): TAiAttempt;
begin
  Result := Default(TAiAttempt);
  Result.Outcome := AOutcome;
  Result.ProblemText := AProblemText;
  Result.MayRetry := AMayRetry;
  Result.RetryAfterMs := -1;
end;

{$ENDREGION}

{$REGION 'TAiAnswer'}

constructor TAiAnswer.Create(const ALast: TAiAttempt; const AUsage: TAiUsage; AAttempts: Integer; AWantsJson: Boolean);
begin
  inherited Create;
  FLast := ALast;
  FUsage := AUsage;
  FAttempts := AAttempts;

  if (FLast.Outcome = aoDone) and AWantsJson then
  begin
    FJson := ParseJsonObject(FLast.Text);
    if FJson = nil then
    begin
      FLast.Outcome := aoInvalid;
      FLast.ProblemText := 'The answer is not a JSON object';
    end;
  end;
end;

destructor TAiAnswer.Destroy;
begin
  FJson.Free;
  inherited;
end;

function TAiAnswer.GetOutcome: TAiOutcome;
begin
  Result := FLast.Outcome;
end;

function TAiAnswer.GetIsDone: Boolean;
begin
  Result := FLast.Outcome = aoDone;
end;

function TAiAnswer.GetText: string;
begin
  Result := FLast.Text;
end;

function TAiAnswer.GetProblemText: string;
begin
  Result := FLast.ProblemText;
end;

function TAiAnswer.GetStatusCode: Integer;
begin
  Result := FLast.StatusCode;
end;

function TAiAnswer.GetRequestId: string;
begin
  Result := FLast.RequestId;
end;

function TAiAnswer.GetModel: string;
begin
  Result := FLast.Model;
end;

function TAiAnswer.GetUsage: TAiUsage;
begin
  Result := FUsage;
end;

function TAiAnswer.GetAttempts: Integer;
begin
  Result := FAttempts;
end;

function TAiAnswer.GetJson: TJsonObject;
begin
  Result := FJson;
end;

function TAiAnswer.IsNull(const AField: string): Boolean;
begin
  Result := (FJson = nil) or not FJson.Contains(AField) or FJson.IsNull(AField);
end;

{$ENDREGION}

{$REGION 'TAiCall'}

constructor TAiCall.Create(AEngine: TAiEngine);
begin
  inherited Create;
  Engine := AEngine;
  EngineRef := AEngine;
  Ended := TEvent.Create(nil, True, False, '');
  Signal := TEvent.Create(nil, False, False, '');
end;

destructor TAiCall.Destroy;
begin
  Signal.Free;
  Ended.Free;
  inherited;
end;

procedure TAiCall.Cancel;
begin
  Engine.CancelCall(Self);
end;

function TAiCall.WaitFor(ATimeoutMs: Cardinal): Boolean;
begin
  if not GetIsDone then
    CheckMayWait;
  Result := Ended.WaitFor(ATimeoutMs) = wrSignaled;
end;

function TAiCall.GetIsStarted: Boolean;
begin
  Engine.Guard.Enter;
  try
    Result := Started;
  finally
    Engine.Guard.Leave;
  end;
end;

function TAiCall.GetIsDone: Boolean;
begin
  Engine.Guard.Enter;
  try
    Result := State = csEnded;
  finally
    Engine.Guard.Leave;
  end;
end;

function TAiCall.GetAnswer: IAiAnswer;
begin
  Engine.Guard.Enter;
  try
    Result := Answer;
  finally
    Engine.Guard.Leave;
  end;
end;

{$ENDREGION}

{$REGION 'TEngineThread'}

constructor TEngineThread.Create(AEngine: TAiEngine);
begin
  FEngine := AEngine;
  inherited Create(False);
end;

procedure TEngineThread.Execute;
begin
  NameThreadForDebugging('AI client');
  FEngine.WorkLoop;
end;

{$ENDREGION}

{$REGION 'TAiEngine'}

constructor TAiEngine.Create(const AProvider: IAiProvider);
begin
  inherited Create;
  FProvider := AProvider;
  MaxAttempts := 3;
  MaxParallel := 2;
  DeadlineMs := 600000;
  FLock := TCriticalSection.Create;
  FWake := TEvent.Create(nil, False, False, '');
  FCalls := TList<TAiCall>.Create;
  FEndings := TQueue<TAiCall>.Create;
end;

destructor TAiEngine.Destroy;
begin
  FEndings.Free;
  FCalls.Free;
  FWake.Free;
  FLock.Free;
  inherited;
end;

function TAiEngine.IsClosed: Boolean;
begin
  FLock.Enter;
  try
    Result := FClosed;
  finally
    FLock.Leave;
  end;
end;

{ under the lock. The list's reference to the call goes over to the queue of endings }
procedure TAiEngine.EndCall(ACall: TAiCall; const ALast: TAiAttempt; out ASending: IAiSending);
begin
  ASending := ACall.Sending;
  ACall.Sending := nil;
  ACall.State := csEnded;
  ACall.Answer := TAiAnswer.Create(ALast, ACall.Usage, ACall.Attempts, ACall.Question.Schema <> '');
  ACall.Question := Default(TAiQuestion);

  FCalls.Remove(ACall);
  FEndings.Enqueue(ACall);

  ACall.Ended.SetEvent;
  ACall.Signal.SetEvent;
  FWake.SetEvent;
end;

procedure TAiEngine.Add(ACall: TAiCall);
begin
  FLock.Enter;
  try
    if FClosed then
      raise EAiRequest.Create('The AI client is gone');

    ACall._AddRef;
    FCalls.Add(ACall);
    if FThread = nil then
      FThread := TEngineThread.Create(Self);
  finally
    FLock.Leave;
  end;
  FWake.SetEvent;
end;

procedure TAiEngine.CancelCall(ACall: TAiCall);
begin
  var Sending: IAiSending := nil;
  FLock.Enter;
  try
    if ACall.State = csEnded then
      Exit;
    EndCall(ACall, TAiAttempt.Failed(aoCancelled, 'Cancelled'), Sending);
  finally
    FLock.Leave;
  end;

  if Sending <> nil then
    Sending.Cancel;
end;

procedure TAiEngine.CancelAll;
begin
  var Calls: TArray<IAiCall> := nil;
  FLock.Enter;
  try
    for var Call in FCalls do
      Calls := Calls + [Call as IAiCall];
  finally
    FLock.Leave;
  end;

  for var Call in Calls do
    Call.Cancel;
end;

procedure TAiEngine.Close;
begin
  FLock.Enter;
  try
    FClosed := True;
  finally
    FLock.Leave;
  end;

  CancelAll;
  FWake.SetEvent;
  if FThread <> nil then
  begin
    FThread.WaitFor;
    FreeAndNil(FThread);
  end;

  { a piece of text being handed out on a thread of the provider's }
  while TInterlocked.CompareExchange(FTextRunning, 0, 0) > 0 do
    Sleep(1);

  while FEndings.Count > 0 do
  begin
    var Ending := FEndings.Dequeue;
    LetGo(Ending);
    Ending._Release;
  end;
  FProvider := nil;
end;

procedure TAiEngine.TextCame(ACall: TAiCall; AAttemptNo: Integer; const APiece: string);
begin
  var TextProc: TAiTextProc := nil;
  FLock.Enter;
  try
    if FClosed or (ACall.State <> csSending) or (ACall.Attempts <> AAttemptNo) or (APiece = '') then
      Exit;

    ACall.TextGiven := True;
    TextProc := ACall.TextProc;
    if ACall.IsAsked then
    begin
      ACall.Pieces := ACall.Pieces + [APiece];
      ACall.Signal.SetEvent;
      Exit;
    end;
    if not ACall.OnMainThread then
      TInterlocked.Increment(FTextRunning);
  finally
    FLock.Leave;
  end;

  if ACall.OnMainThread then
  begin
    var Engine: IInterface := Self;
    var Call: IAiCall := ACall;
    var Piece := APiece;
    TThread.Queue(nil,
      procedure
      begin
        { a cancelled call says nothing more; one that ended by itself still has its last pieces to say }
        if (Engine as TAiEngine).IsClosed then
          Exit;
        var Answer := Call.Answer;
        if (Answer = nil) or (Answer.Outcome <> aoCancelled) then
          TextProc(Piece);
      end);
    Exit;
  end;

  GInCallback := True;
  try
    try
      TextProc(APiece);
    except
      on E: Exception do
        TLog.Instance.Error(Format('AI text callback: %s: %s', [E.ClassName, E.Message]), 'AI');
    end;
  finally
    GInCallback := False;
    TInterlocked.Decrement(FTextRunning);
  end;
end;

procedure TAiEngine.AttemptDone(ACall: TAiCall; AAttemptNo: Integer; const AAttempt: TAiAttempt);
begin
  var Sending: IAiSending := nil;
  FLock.Enter;
  try
    { late: cancelled, out of time }
    if (ACall.State <> csSending) or (ACall.Attempts <> AAttemptNo) then
      Exit;

    ACall.Sending := nil;
    ACall.Usage.Add(AAttempt.Usage);

    var MayRetry := AAttempt.MayRetry;
    if AAttempt.Outcome = aoSchemaFailed then
    begin
      { billed each time: once more, not MaxAttempts times }
      Inc(ACall.SchemaFailures);
      MayRetry := MayRetry and (ACall.SchemaFailures = 1);
    end;
    { text already on the screen would come twice }
    MayRetry := MayRetry and not ACall.TextGiven and (ACall.Attempts < MaxAttempts);

    if MayRetry then
    begin
      var PauseMs := AAttempt.RetryAfterMs;
      if PauseMs < 0 then
      begin
        PauseMs := FirstPauseMs;
        for var I := 2 to ACall.Attempts do
          if PauseMs < LongestPauseMs then
            PauseMs := PauseMs * 2;
        { many clients turned away together must not come back together }
        PauseMs := PauseMs * 3 div 4 + Random(PauseMs div 4 + 1);
      end;

      var PauseUntil: UInt64 := GetTickCount64 + UInt64(PauseMs);
      if PauseUntil < ACall.Deadline then
      begin
        ACall.State := csPausing;
        ACall.PauseUntil := PauseUntil;
        ACall.LastAttempt := AAttempt;
        FWake.SetEvent;
        Exit;
      end;
    end;

    EndCall(ACall, AAttempt, Sending);
  finally
    FLock.Leave;
  end;
end;

procedure TAiEngine.SendCall(ACall: TAiCall);
begin
  var AttemptNo: Integer;
  var IsKeyCheck: Boolean;
  var Question: TAiQuestion;
  var WantsText: Boolean;
  FLock.Enter;
  try
    if ACall.State = csEnded then
      Exit;
    AttemptNo := ACall.Attempts;
    IsKeyCheck := ACall.IsKeyCheck;
    Question := ACall.Question;
    WantsText := Assigned(ACall.TextProc);
  finally
    FLock.Leave;
  end;

  { what runs on holds the engine and the call, not the client }
  var Engine: IInterface := Self;
  var Call: IAiCall := ACall;
  var OnDone: TAiAttemptProc :=
    procedure(const AAttempt: TAiAttempt)
    begin
      (Engine as TAiEngine).AttemptDone(Call as TAiCall, AttemptNo, AAttempt);
    end;
  var OnText: TAiTextProc := nil;
  if WantsText then
    OnText :=
      procedure(const APiece: string)
      begin
        (Engine as TAiEngine).TextCame(Call as TAiCall, AttemptNo, APiece);
      end;

  var Sending: IAiSending := nil;
  try
    if IsKeyCheck then
      Sending := FProvider.CheckKey(OnDone)
    else
      Sending := FProvider.Send(Question, OnText, OnDone);
  except
    on E: Exception do
      OnDone(TAiAttempt.Failed(aoInvalid, Format('%s: %s', [E.ClassName, E.Message])));
  end;

  if Sending = nil then
    Exit;

  FLock.Enter;
  try
    if (ACall.State = csSending) and (ACall.Attempts = AttemptNo) then
    begin
      ACall.Sending := Sending;
      Exit;
    end;
  finally
    FLock.Leave;
  end;
  { ended before it was there to be cancelled (done already: Cancel does nothing) }
  Sending.Cancel;
end;

{ an application's callback often holds the call it belongs to, and the call the callback }
procedure TAiEngine.LetGo(ACall: TAiCall);
begin
  var TextProc: TAiTextProc := nil;
  var AnswerProc: TAiAnswerProc := nil;
  FLock.Enter;
  try
    { asked with Ask: the asking thread may still be handing out the last pieces }
    if ACall.IsAsked then
      Exit;
    TextProc := ACall.TextProc;
    AnswerProc := ACall.AnswerProc;
    ACall.TextProc := nil;
    ACall.AnswerProc := nil;
  finally
    FLock.Leave;
  end;
  { they go here, outside the lock: what they hold may be the application's }
end;

procedure TAiEngine.RunAnswerProc(ACall: TAiCall);
begin

  if ACall.OnMainThread then
  begin
    var Engine: IInterface := Self;
    var Call: IAiCall := ACall;
    TThread.Queue(nil,
      procedure
      begin
        try
          if not (Engine as TAiEngine).IsClosed and Assigned((Call as TAiCall).AnswerProc) then
            (Call as TAiCall).AnswerProc(Call.Answer);
        finally
          (Engine as TAiEngine).LetGo(Call as TAiCall);
        end;
      end);
    Exit;
  end;

  GInCallback := True;
  try
    try
      if Assigned(ACall.AnswerProc) then
        ACall.AnswerProc(ACall.Answer);
    except
      on E: Exception do
        TLog.Instance.Error(Format('AI answer callback: %s: %s', [E.ClassName, E.Message]), 'AI');
    end;
  finally
    GInCallback := False;
    LetGo(ACall);
  end;
end;

{ the client's thread: sends what may be sent, watches the time, runs the callbacks }
procedure TAiEngine.WorkLoop;
begin
  repeat
    var Ending: TAiCall := nil;
    var ToSend: IAiCall := nil;
    var OutOfTime: IAiSending := nil;
    var WaitMs: Cardinal := INFINITE;

    FLock.Enter;
    try
      if FClosed then
        Exit;

      var NowMs: UInt64 := GetTickCount64;
      if FEndings.Count > 0 then
        Ending := FEndings.Dequeue
      else
      begin
        var UnderWay := 0;
        for var Call in FCalls do
          if (Call.State in [csSending, csPausing]) and not Call.IsKeyCheck then
            Inc(UnderWay);

        for var Call in FCalls do
        begin
          var DueAt: UInt64 := 0;
          case Call.State of
            csWaiting:
              if Call.IsKeyCheck or (UnderWay < MaxParallel) then
              begin
                Call.Started := True;
                Call.Deadline := NowMs + UInt64(DeadlineMs);
                ToSend := Call;
              end;
            csPausing:
              if Call.PauseUntil <= NowMs then
                ToSend := Call
              else
                DueAt := Call.PauseUntil;
            csSending:
              if Call.Deadline <= NowMs then
              begin
                EndCall(Call, TAiAttempt.Failed(aoTimedOut, 'No answer in the time given'), OutOfTime);
                WaitMs := 0;
                Break;
              end
              else
                DueAt := Call.Deadline;
          end;

          if ToSend <> nil then
          begin
            Call.State := csSending;
            Inc(Call.Attempts);
            Break;
          end;
          if (DueAt > 0) and (DueAt - NowMs < WaitMs) then
            WaitMs := DueAt - NowMs;
        end;
      end;
    finally
      FLock.Leave;
    end;

    if OutOfTime <> nil then
      OutOfTime.Cancel;

    if Ending <> nil then
    begin
      RunAnswerProc(Ending);
      Ending._Release;
    end
    else if ToSend <> nil then
      SendCall(ToSend as TAiCall)
    else if WaitMs > 0 then
      FWake.WaitFor(WaitMs);
  until False;
end;

{$ENDREGION}

{$REGION 'TAiRequest'}

constructor TAiRequest.Create(AEngine: TAiEngine; const AQuestion: TAiQuestion);
begin
  inherited Create;
  FEngine := AEngine;
  FEngineRef := AEngine;
  FQuestion := AQuestion;
end;

function TAiRequest.Model(const AValue: string): IAiRequest;
begin
  FQuestion.Model := AValue;
  Result := Self;
end;

function TAiRequest.Effort(AValue: TAiEffort): IAiRequest;
begin
  FQuestion.Effort := AValue;
  Result := Self;
end;

function TAiRequest.MaxTokens(AValue: Integer): IAiRequest;
begin
  FQuestion.MaxTokens := AValue;
  Result := Self;
end;

function TAiRequest.Instructions(const AText: string): IAiRequest;
begin
  FQuestion.Instructions := AText;
  Result := Self;
end;

function TAiRequest.Text(const AText: string): IAiRequest;
begin
  FQuestion.Parts := FQuestion.Parts + [TAiPart.OfText(AText)];
  Result := Self;
end;

function TAiRequest.Picture(const AData: TBytes): IAiRequest;
begin
  FQuestion.Parts := FQuestion.Parts + [TAiPart.OfPicture(AData)];
  Result := Self;
end;

function TAiRequest.Pdf(const AData: TBytes): IAiRequest;
begin
  FQuestion.Parts := FQuestion.Parts + [TAiPart.OfPdf(AData)];
  Result := Self;
end;

function TAiRequest.Earlier(const ATurns: TArray<TAiTurn>): IAiRequest;
begin
  if Odd(Length(ATurns)) then
    raise EAiRequest.Create('An earlier question without its answer');
  for var I := 0 to High(ATurns) do
  begin
    if ATurns[I].FromModel <> Odd(I) then
      raise EAiRequest.Create('The earlier turns are the user''s and the model''s by turns, beginning with the user''s');
    if Length(ATurns[I].Parts) = 0 then
      raise EAiRequest.Create('An earlier turn says nothing');
    for var Part in ATurns[I].Parts do
      if (Part.Kind = apText) and (Trim(Part.Text) = '') or (Part.Kind <> apText) and ATurns[I].FromModel then
        raise EAiRequest.Create('An earlier turn holds an empty text, or an answer that is not text');
  end;
  FQuestion.Earlier := ATurns;
  Result := Self;
end;

function TAiRequest.AnswerSchema(const AJsonSchema: string): IAiRequest;
begin
  var Schema := autofree ParseJsonObject(AJsonSchema);
  if Schema = nil then
    raise EAiRequest.Create('The answer''s schema is not a JSON object');

  FQuestion.Schema := Schema.ToJSON;
  Result := Self;
end;

function TAiRequest.OnText(const AProc: TAiTextProc): IAiRequest;
begin
  FTextProc := AProc;
  Result := Self;
end;

function TAiRequest.NewCall: TAiCall;
begin
  if Length(FQuestion.Parts) = 0 then
    raise EAiRequest.Create('There is nothing to ask');

  Result := TAiCall.Create(FEngine);
  Result.Question := FQuestion;
  Result.TextProc := FTextProc;
end;

function TAiRequest.Ask: IAiAnswer;
begin
  CheckMayWait;
  var Call := NewCall;
  var CallRef: IAiCall := Call;
  Call.IsAsked := True;
  FEngine.Add(Call);
  Result := WaitForAnswer(Call);
end;

function TAiRequest.AskAsync(const ACallback: TAiAnswerProc; AOnMainThread: Boolean): IAiCall;
begin
  var Call := NewCall;
  Result := Call;
  Call.AnswerProc := ACallback;
  Call.OnMainThread := AOnMainThread;
  FEngine.Add(Call);
end;

{$ENDREGION}

{$REGION 'TAiClient'}

constructor TAiClient.Create(const AProvider: IAiProvider);
begin
  inherited Create;
  FProvider := AProvider;
  FEngine := TAiEngine.Create(AProvider);
  DefaultModel := AProvider.DefaultModel;
  DefaultEffort := aeMedium;
  DefaultMaxTokens := 16000;
end;

destructor TAiClient.Destroy;
begin
  if FEngine <> nil then
    (FEngine as TAiEngine).Close;
  FEngine := nil;
  { the last reference, unless the application keeps one: its connections close here, not on a thread of theirs }
  FProvider := nil;
  inherited;
end;

function TAiClient.NewRequest: IAiRequest;
begin
  var Question := Default(TAiQuestion);
  Question.Model := DefaultModel;
  Question.Effort := DefaultEffort;
  Question.MaxTokens := DefaultMaxTokens;
  Result := TAiRequest.Create(FEngine as TAiEngine, Question);
end;

function TAiClient.CheckKey: IAiAnswer;
begin
  CheckMayWait;
  var Engine := FEngine as TAiEngine;
  var Call := TAiCall.Create(Engine);
  var CallRef: IAiCall := Call;
  Call.IsKeyCheck := True;
  Call.IsAsked := True;
  Engine.Add(Call);
  Result := WaitForAnswer(Call);
end;

function TAiClient.CheckKeyAsync(const ACallback: TAiAnswerProc; AOnMainThread: Boolean): IAiCall;
begin
  var Engine := FEngine as TAiEngine;
  var Call := TAiCall.Create(Engine);
  Result := Call;
  Call.IsKeyCheck := True;
  Call.AnswerProc := ACallback;
  Call.OnMainThread := AOnMainThread;
  Engine.Add(Call);
end;

procedure TAiClient.CancelAll;
begin
  (FEngine as TAiEngine).CancelAll;
end;

function TAiClient.GetMaxAttempts: Integer;
begin
  Result := (FEngine as TAiEngine).MaxAttempts;
end;

procedure TAiClient.SetMaxAttempts(AValue: Integer);
begin
  (FEngine as TAiEngine).MaxAttempts := AValue;
end;

function TAiClient.GetMaxParallel: Integer;
begin
  Result := (FEngine as TAiEngine).MaxParallel;
end;

procedure TAiClient.SetMaxParallel(AValue: Integer);
begin
  if AValue < 1 then
    raise EAiRequest.Create('MaxParallel is 1 or more');
  (FEngine as TAiEngine).MaxParallel := AValue;
end;

function TAiClient.GetDeadlineMs: Integer;
begin
  Result := (FEngine as TAiEngine).DeadlineMs;
end;

procedure TAiClient.SetDeadlineMs(AValue: Integer);
begin
  (FEngine as TAiEngine).DeadlineMs := AValue;
end;

{$ENDREGION}

end.
