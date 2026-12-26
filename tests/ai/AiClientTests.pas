unit AiClientTests;

{ The client over the pretended service: what an answer says, turns, retries, cancelling, threads and the end of the
  client. }

interface

uses
  System.SysUtils,
  fpcunit,
  testregistry,
  AI.Client,
  AI.Testing;

type
  TAiClientTests = class(TTestCase)
  strict private
    FProvider: TFakeAiProvider;
    FKept: IAiProvider;
    FClient: TAiClient;
    function Retried(ARetryAfterMs: Integer = 0): TAiAttempt;
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure Ask_GivesTheAnswer;
    procedure Ask_HandsTheTextOutOnTheAskingThread;
    procedure Request_KeepsPartsInOrderAndCanBeAskedAgain;
    procedure Request_RefusesWhatIsNotAPictureOrPdfOrSchema;
    procedure Picture_KindsTheApisTake;
    procedure Json_TellsNullFromZero;
    procedure Json_BrokenAnswerIsInvalid;
    procedure Retry_BusyThenDoneAddsUsage;
    procedure Retry_GivesUpAfterMaxAttempts;
    procedure Retry_SchemaFailureOnlyOnce;
    procedure Retry_NotAfterTextWasGiven;
    procedure Retry_NotBeyondTheDeadline;
    procedure Deadline_EndsASilentQuestion;
    procedure Turns_OthersWaitAndLateAnswersFindTheirQuestion;
    procedure Cancel_BeforeItsTurn;
    procedure Cancel_WhileUnderWayCallsBackOnce;
    procedure Cancel_WhilePausing;
    procedure Callback_OnTheMainThreadInOrder;
    procedure Callback_OffTheMainThreadMayNotWait;
    procedure Free_NoCallbackAfterwards;
    procedure Free_WhileATextCallbackRuns;
    procedure Callback_ThatHoldsItsCallIsLetGo;
    procedure CheckKey_AsksNothing;
    procedure Provider_ThatRaisesIsAnInvalidAnswer;
  end;

{ runs the main thread's queue until ACheck holds }
function PumpUntil(const ACheck: TFunc<Boolean>; ATimeoutMs: Cardinal = 5000): Boolean;

implementation

uses
  System.Classes,
  System.SyncObjs;

type
  { tells when the last reference to it goes }
  TMarker = class(TInterfacedObject)
  strict private
    FOnGone: TProc;
  public
    constructor Create(const AOnGone: TProc);
    destructor Destroy; override;
  end;

  TRaisingProvider = class(TInterfacedObject, IAiProvider)
    function Send(const AQuestion: TAiQuestion; const AOnText: TAiTextProc; const AOnDone: TAiAttemptProc): IAiSending;
    function CheckKey(const AOnDone: TAiAttemptProc): IAiSending;
    function DefaultModel: string;
  end;

constructor TMarker.Create(const AOnGone: TProc);
begin
  inherited Create;
  FOnGone := AOnGone;
end;

destructor TMarker.Destroy;
begin
  FOnGone();
  inherited;
end;

function TRaisingProvider.Send(const AQuestion: TAiQuestion; const AOnText: TAiTextProc;
  const AOnDone: TAiAttemptProc): IAiSending;
begin
  raise EConvertError.Create('broken');
end;

function TRaisingProvider.CheckKey(const AOnDone: TAiAttemptProc): IAiSending;
begin
  raise EConvertError.Create('broken');
end;

function TRaisingProvider.DefaultModel: string;
begin
  Result := 'none';
end;

function PumpUntil(const ACheck: TFunc<Boolean>; ATimeoutMs: Cardinal): Boolean;
begin
  var GiveUpAt: UInt64 := GetTickCount64 + ATimeoutMs;
  repeat
    CheckSynchronize(1);
    Result := ACheck();
  until Result or (GetTickCount64 > GiveUpAt);
end;

procedure TAiClientTests.SetUp;
begin
  FProvider := TFakeAiProvider.Create;
  FKept := FProvider;
  FClient := TAiClient.Create(FKept);
end;

procedure TAiClientTests.TearDown;
begin
  FreeAndNil(FClient);
  FKept := nil;
end;

function TAiClientTests.Retried(ARetryAfterMs: Integer): TAiAttempt;
begin
  Result := TAiAttempt.Failed(aoBusy, 'busy', True);
  Result.RetryAfterMs := ARetryAfterMs;
end;

procedure TAiClientTests.Ask_GivesTheAnswer;
begin
  FProvider.AddAnswer('안녕', 7, 3);
  var Answer := FClient.NewRequest.Text('hello').Ask;
  CheckTrue(Answer.IsDone);
  CheckEquals('안녕', Answer.Text);
  CheckEquals('fake', Answer.Model);
  CheckEquals(7, Answer.Usage.InputTokens);
  CheckEquals(3, Answer.Usage.OutputTokens);
  CheckEquals(1, Answer.Attempts);
  CheckTrue(Answer.Json = nil);

  FProvider.AddFailure(aoRefused);
  CheckTrue(FClient.NewRequest.Text('hello').Ask.Outcome = aoRefused);
end;

procedure TAiClientTests.Ask_HandsTheTextOutOnTheAskingThread;
begin
  FProvider.AddAnswer('one');
  var Text := '';
  var Thread: TThreadID := 0;
  FClient.NewRequest.Text('x').OnText(
    procedure(const APiece: string)
    begin
      Text := Text + APiece;
      Thread := TThread.CurrentThread.ThreadID;
    end).Ask;
  CheckEquals('one', Text);
  CheckTrue(Thread = TThread.CurrentThread.ThreadID);
end;

procedure TAiClientTests.Request_KeepsPartsInOrderAndCanBeAskedAgain;
begin
  FProvider.AddAnswer('a');
  FProvider.AddAnswer('b');
  var Png: TBytes := [$89, $50, $4E, $47, 13, 10, 26, 10, 0, 0, 0, 0];
  var Request := FClient.NewRequest.Model('m').Effort(aeLow).MaxTokens(50).Instructions('i').Picture(Png).Text('t');
  Request.Ask;
  Request.Text('more').Ask;

  var First := FProvider.Question(0);
  CheckEquals('m', First.Model);
  CheckTrue(First.Effort = aeLow);
  CheckEquals(50, First.MaxTokens);
  CheckEquals('i', First.Instructions);
  CheckEquals(2, Length(First.Parts));
  CheckTrue(First.Parts[0].Kind = apPicture);
  CheckEquals('image/png', First.Parts[0].MediaType);
  CheckEquals('t', First.Parts[1].Text);
  CheckEquals(3, Length(FProvider.Question(1).Parts));
end;

{ other pictures are known too, but the APIs do not take them }
procedure TAiClientTests.Picture_KindsTheApisTake;
begin
  CheckEquals('image/jpeg', PictureMediaType([$FF, $D8, $FF, $E0]));
  CheckEquals('image/png', PictureMediaType([$89, $50, $4E, $47, 13, 10, 26, 10]));
  CheckEquals('image/gif', PictureMediaType(TEncoding.ASCII.GetBytes('GIF89a')));
  CheckEquals('image/webp', PictureMediaType(TEncoding.ASCII.GetBytes('RIFF....WEBPVP8 ')));
  CheckEquals('', PictureMediaType([$49, $49, 42, 0, 8, 0, 0, 0, 0, 0, 0, 0]), 'TIFF');
  CheckEquals('', PictureMediaType([0, 0, 0, 16, $66, $74, $79, $70, $68, $65, $69, $63, 0, 0, 0, 0]), 'HEIC');
  CheckEquals('', PictureMediaType(TEncoding.ASCII.GetBytes('GIF8 and more text')), 'a text');
  CheckEquals('', PictureMediaType(nil), 'nothing');
end;

procedure TAiClientTests.Request_RefusesWhatIsNotAPictureOrPdfOrSchema;
begin
  var Refused := 0;
  for var I := 0 to 3 do
    try
      case I of
        0: FClient.NewRequest.Picture([1, 2, 3]);
        1: FClient.NewRequest.Pdf([1, 2, 3, 4, 5, 6]);
        2: FClient.NewRequest.AnswerSchema('{"type":');
        3: FClient.NewRequest.Ask;
      end;
    except
      on EAiRequest do
        Inc(Refused);
    end;
  CheckEquals(4, Refused);
end;

procedure TAiClientTests.Json_TellsNullFromZero;
begin
  FProvider.AddAnswer('{"total":0,"vat":null}');
  var Answer := FClient.NewRequest.Text('x').AnswerSchema('{"type":"object"}').Ask;
  CheckTrue(Answer.IsDone);
  CheckEquals(0, Answer.Json.I['total']);
  CheckFalse(Answer.IsNull('total'));
  CheckTrue(Answer.IsNull('vat'));
  CheckTrue(Answer.IsNull('shop'));
end;

procedure TAiClientTests.Json_BrokenAnswerIsInvalid;
begin
  FProvider.AddAnswer('{"total":');
  var Answer := FClient.NewRequest.Text('x').AnswerSchema('{"type":"object"}').Ask;
  CheckTrue(Answer.Outcome = aoInvalid);
  CheckTrue(Answer.Json = nil);
  CheckTrue(Answer.IsNull('total'));
end;

procedure TAiClientTests.Retry_BusyThenDoneAddsUsage;
begin
  var Busy := Retried;
  Busy.Usage.InputTokens := 5;
  FProvider.AddAttempt(Busy);
  FProvider.AddAnswer('ok', 5, 2);
  var Answer := FClient.NewRequest.Text('x').Ask;
  CheckTrue(Answer.IsDone);
  CheckEquals(2, Answer.Attempts);
  CheckEquals(10, Answer.Usage.InputTokens);
end;

procedure TAiClientTests.Retry_GivesUpAfterMaxAttempts;
begin
  for var I := 1 to 5 do
    FProvider.AddAttempt(Retried);
  var Answer := FClient.NewRequest.Text('x').Ask;
  CheckTrue(Answer.Outcome = aoBusy);
  CheckEquals(3, Answer.Attempts);
  CheckEquals(3, FProvider.QuestionCount);
end;

procedure TAiClientTests.Retry_SchemaFailureOnlyOnce;
begin
  for var I := 1 to 3 do
  begin
    var Failure := TAiAttempt.Failed(aoSchemaFailed, 'no', True);
    Failure.RetryAfterMs := 0;
    FProvider.AddAttempt(Failure);
  end;
  var Answer := FClient.NewRequest.Text('x').Ask;
  CheckTrue(Answer.Outcome = aoSchemaFailed);
  CheckEquals(2, Answer.Attempts);
end;

procedure TAiClientTests.Retry_NotAfterTextWasGiven;
begin
  var Broken := Retried;
  Broken.Text := 'half';
  FProvider.AddAttempt(Broken);
  FProvider.AddAnswer('whole');
  var Text := '';
  var Answer := FClient.NewRequest.Text('x').OnText(
    procedure(const APiece: string)
    begin
      Text := Text + APiece;
    end).Ask;
  CheckTrue(Answer.Outcome = aoBusy);
  CheckEquals('half', Text);
  CheckEquals(1, Answer.Attempts);
end;

procedure TAiClientTests.Retry_NotBeyondTheDeadline;
begin
  FProvider.AddAttempt(Retried(3600000));
  var Started := GetTickCount64;
  CheckTrue(FClient.NewRequest.Text('x').Ask.Outcome = aoBusy);
  CheckTrue(GetTickCount64 - Started < 2000);
end;

procedure TAiClientTests.Deadline_EndsASilentQuestion;
begin
  FProvider.HoldsBack := True;
  FClient.DeadlineMs := 100;
  CheckTrue(FClient.NewRequest.Text('x').Ask.Outcome = aoTimedOut);
  CheckTrue(PumpUntil(
    function: Boolean
    begin
      Result := FProvider.IsCancelled(0);
    end));
end;

procedure TAiClientTests.Turns_OthersWaitAndLateAnswersFindTheirQuestion;
begin
  FProvider.HoldsBack := True;
  FProvider.AddAnswer('for the second');
  FProvider.AddAnswer('for the first');
  FProvider.AddAnswer('for the third');
  var First := FClient.NewRequest.Text('1').AskAsync(nil, False);
  var Second := FClient.NewRequest.Text('2').AskAsync(nil, False);
  var Third := FClient.NewRequest.Text('3').AskAsync(nil, False);
  CheckTrue(FProvider.WaitForQuestions(2));
  Sleep(30);
  CheckEquals(2, FProvider.QuestionCount);
  CheckTrue(First.IsStarted and Second.IsStarted);
  CheckFalse(Third.IsStarted);

  FProvider.Release(1);
  CheckTrue(Second.WaitFor(5000));
  CheckFalse(First.IsDone);
  CheckTrue(FProvider.WaitForQuestions(3));
  CheckTrue(Third.IsStarted);
  FProvider.Release(0);
  FProvider.Release(2);
  CheckTrue(First.WaitFor(5000) and Third.WaitFor(5000));
  CheckEquals('for the first', First.Answer.Text);
  CheckEquals('for the second', Second.Answer.Text);
  CheckEquals('for the third', Third.Answer.Text);
end;

procedure TAiClientTests.Cancel_BeforeItsTurn;
begin
  FProvider.HoldsBack := True;
  FClient.MaxParallel := 1;
  FProvider.AddAnswer('a');
  var First := FClient.NewRequest.Text('1').AskAsync(nil, False);
  var Second := FClient.NewRequest.Text('2').AskAsync(nil, False);
  CheckTrue(FProvider.WaitForQuestions(1));
  Second.Cancel;
  CheckTrue(Second.IsDone);
  CheckTrue(Second.Answer.Outcome = aoCancelled);
  CheckEquals(0, Second.Answer.Attempts);
  FProvider.Release(0);
  CheckTrue(First.WaitFor(5000));
  Sleep(30);
  CheckEquals(1, FProvider.QuestionCount);
end;

procedure TAiClientTests.Cancel_WhileUnderWayCallsBackOnce;
begin
  FProvider.HoldsBack := True;
  FProvider.AddAnswer('late');
  var Count := 0;
  var Text := '';
  var Outcome := aoDone;
  var Call := FClient.NewRequest.Text('1').OnText(
    procedure(const APiece: string)
    begin
      Text := Text + APiece;
    end).AskAsync(
    procedure(const AAnswer: IAiAnswer)
    begin
      Inc(Count);
      Outcome := AAnswer.Outcome;
    end);
  CheckTrue(FProvider.WaitForQuestions(1));
  { from another thread, and without running the main thread's queue: the piece waits there when Cancel comes }
  var IsSent := False;
  TThread.CreateAnonymousThread(
    procedure
    begin
      FProvider.SendText(0, 'half');
      IsSent := True;
    end).Start;
  while not IsSent do
    Sleep(1);
  Call.Cancel;
  Call.Cancel;
  FProvider.SendText(0, 'more');
  FProvider.Release(0);
  PumpUntil(
    function: Boolean
    begin
      Result := Count > 0;
    end);
  PumpUntil(
    function: Boolean
    begin
      Result := False;
    end, 50);
  CheckEquals(1, Count);
  CheckTrue(Outcome = aoCancelled);
  CheckEquals('', Text);
  CheckTrue(FProvider.IsCancelled(0));
end;

procedure TAiClientTests.Cancel_WhilePausing;
begin
  FProvider.AddAttempt(Retried(60000));
  FProvider.AddAnswer('never');
  var Call := FClient.NewRequest.Text('1').AskAsync(nil, False);
  CheckTrue(FProvider.WaitForQuestions(1));
  Sleep(30);
  CheckFalse(Call.IsDone);
  Call.Cancel;
  CheckTrue(Call.WaitFor(1000));
  CheckTrue(Call.Answer.Outcome = aoCancelled);
  CheckEquals(1, FProvider.QuestionCount);
end;

procedure TAiClientTests.Callback_OnTheMainThreadInOrder;
begin
  FProvider.HoldsBack := True;
  FProvider.AddAnswer('ab');
  var Log := '';
  var IsMain := True;
  FClient.NewRequest.Text('1').OnText(
    procedure(const APiece: string)
    begin
      Log := Log + APiece;
      IsMain := IsMain and (TThread.CurrentThread.ThreadID = MainThreadID);
    end).AskAsync(
    procedure(const AAnswer: IAiAnswer)
    begin
      Log := Log + '.';
      IsMain := IsMain and (TThread.CurrentThread.ThreadID = MainThreadID);
    end);
  CheckTrue(FProvider.WaitForQuestions(1));
  TThread.CreateAnonymousThread(
    procedure
    begin
      FProvider.SendText(0, 'a');
      FProvider.SendText(0, 'b');
      FProvider.Release(0);
    end).Start;
  CheckTrue(PumpUntil(
    function: Boolean
    begin
      Result := Log.EndsWith('.');
    end));
  CheckEquals('ab.', Log);
  CheckTrue(IsMain);
end;

procedure TAiClientTests.Callback_OffTheMainThreadMayNotWait;
begin
  FProvider.AddAnswer('a');
  var Said := '';
  var Done := TEvent.Create(nil, True, False, '');
  try
    FClient.NewRequest.Text('1').AskAsync(
      procedure(const AAnswer: IAiAnswer)
      begin
        try
          FClient.NewRequest.Text('2').Ask;
        except
          on E: EAiRequest do
            Said := E.Message;
        end;
        Done.SetEvent;
      end, False);
    CheckTrue(Done.WaitFor(5000) = wrSignaled);
  finally
    Done.Free;
  end;
  CheckTrue(Said <> '');
end;

procedure TAiClientTests.Free_NoCallbackAfterwards;
begin
  FProvider.AddAnswer('a');
  var Count := 0;
  var Call := FClient.NewRequest.Text('1').AskAsync(
    procedure(const AAnswer: IAiAnswer)
    begin
      Inc(Count);
    end);
  CheckTrue(Call.WaitFor(5000));
  { its callback is in the main thread's queue by now }
  Sleep(50);
  FProvider.HoldsBack := True;
  var UnderWay := FClient.NewRequest.Text('2').AskAsync(
    procedure(const AAnswer: IAiAnswer)
    begin
      Inc(Count);
    end);
  CheckTrue(FProvider.WaitForQuestions(2));
  FreeAndNil(FClient);
  CheckTrue(UnderWay.IsDone);
  CheckTrue(UnderWay.Answer.Outcome = aoCancelled);
  PumpUntil(
    function: Boolean
    begin
      Result := False;
    end, 50);
  CheckEquals(0, Count);
end;

procedure TAiClientTests.Free_WhileATextCallbackRuns;
begin
  FProvider.HoldsBack := True;
  var Entered := TEvent.Create(nil, True, False, '');
  var Left := False;
  try
    FClient.NewRequest.Text('1').OnText(
      procedure(const APiece: string)
      begin
        Entered.SetEvent;
        Sleep(100);
        Left := True;
      end).AskAsync(nil, False);
    CheckTrue(FProvider.WaitForQuestions(1));
    TThread.CreateAnonymousThread(
      procedure
      begin
        FProvider.SendText(0, 'a');
      end).Start;
    CheckTrue(Entered.WaitFor(5000) = wrSignaled);
    FreeAndNil(FClient);
    CheckTrue(Left);
  finally
    Entered.Free;
  end;
end;

procedure TAiClientTests.Callback_ThatHoldsItsCallIsLetGo;
begin
  { the callback holds Call and Call the callback; what it also holds tells whether both are gone }
  FProvider.AddAnswer('a');
  var Gone := False;
  var Ask: TProc<TMarker> :=
    procedure(AMarker: TMarker)
    begin
      var Marker: IInterface := AMarker;
      var Call: IAiCall := nil;
      Call := FClient.NewRequest.Text('1').AskAsync(
        procedure(const AAnswer: IAiAnswer)
        begin
          if (Call <> nil) and (Marker <> nil) then
            AAnswer.Text;
        end);
    end;
  Ask(TMarker.Create(
    procedure
    begin
      Gone := True;
    end));
  CheckTrue(PumpUntil(
    function: Boolean
    begin
      Result := Gone;
    end, 2000));
end;

procedure TAiClientTests.CheckKey_AsksNothing;
begin
  CheckTrue(FClient.CheckKey.IsDone);
  FProvider.KeyOutcome := aoKeyRejected;
  CheckTrue(FClient.CheckKey.Outcome = aoKeyRejected);

  { not behind the questions that wait }
  FProvider.HoldsBack := True;
  FClient.MaxParallel := 1;
  FClient.NewRequest.Text('1').AskAsync(nil, False);
  CheckTrue(FProvider.WaitForQuestions(1));
  var Call := FClient.CheckKeyAsync(nil, False);
  CheckTrue(Call.WaitFor(5000));
  CheckEquals(1, FProvider.QuestionCount);
end;

procedure TAiClientTests.Provider_ThatRaisesIsAnInvalidAnswer;
begin
  var Client := autofree TAiClient.Create(TRaisingProvider.Create);
  var Answer := Client.NewRequest.Text('1').Ask;
  CheckTrue(Answer.Outcome = aoInvalid);
  CheckTrue(Pos('broken', Answer.ProblemText) > 0);
end;

initialization
  RegisterTest(TAiClientTests);

end.
