unit AI.Testing;

{ An AI service for an application's own tests: no network, no key, no cost. The answers are given beforehand in the
  order the questions will come, or held back until the test lets them go - in any order, so that a late answer, answers
  that overtake each other and a cancel in the middle can be tried.

    Provider := TFakeAiProvider.Create;
    ProviderRef := Provider;                        // the client keeps one too
    Provider.AddAnswer('Hello');
    Provider.AddFailure(aoNoCredit);
    Client := TAiClient.Create(Provider);

  Held back: Provider.HoldsBack := True; ask; Provider.WaitForQuestions(2); Provider.Release(1); Provider.Release(0). }

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.SyncObjs,

  AI.Client;
{$ENDREGION}

type
  EFakeAi = class(Exception);

  TFakeAiProvider = class(TInterfacedObject, IAiProvider)
  strict private
    type
      TSent = record
        Question: TAiQuestion;
        OnText: TAiTextProc;
        OnDone: TAiAttemptProc;
        IsOver: Boolean;
        IsCancelled: Boolean;
      end;
    var
      FLock: TCriticalSection;
      FAnswers: TArray<TAiAttempt>;
      FNextAnswer: Integer;
      FSent: TArray<TSent>;
      FKeyOutcome: TAiOutcome;
      FHoldsBack: Boolean;
    procedure SetHoldsBack(AValue: Boolean);
    procedure SetKeyOutcome(AValue: TAiOutcome);
    procedure MarkCancelled(AQuestionNo: Integer);
  public
    constructor Create;
    destructor Destroy; override;

    function Send(const AQuestion: TAiQuestion; const AOnText: TAiTextProc; const AOnDone: TAiAttemptProc): IAiSending;
    function CheckKey(const AOnDone: TAiAttemptProc): IAiSending;
    function DefaultModel: string;

    { the answers to come, first to first; a question beyond them ends with aoInvalid }
    procedure AddAnswer(const AText: string; AInputTokens: Int64 = 100; AOutputTokens: Int64 = 10);
    { a failure as the application sees it: nothing is sent again after it }
    procedure AddFailure(AOutcome: TAiOutcome);
    { any end at all, one that is sent again too (MayRetry, RetryAfterMs) }
    procedure AddAttempt(const AAttempt: TAiAttempt);

    { the questions that came, in order, each attempt; from 0 }
    function QuestionCount: Integer;
    function Question(AQuestionNo: Integer): TAiQuestion;
    function IsCancelled(AQuestionNo: Integer): Boolean;
    function WaitForQuestions(ACount: Integer; ATimeoutMs: Cardinal = 5000): Boolean;

    { of a question held back: a piece of the text, and the end (the next of the answers added) }
    procedure SendText(AQuestionNo: Integer; const APiece: string);
    procedure Release(AQuestionNo: Integer);

    { a question gets no answer before Release }
    property HoldsBack: Boolean read FHoldsBack write SetHoldsBack;
    { what CheckKey finds (aoDone) }
    property KeyOutcome: TAiOutcome read FKeyOutcome write SetKeyOutcome;
  end;

implementation

{$REGION 'uses'}
uses
  System.Classes;
{$ENDREGION}

type
  TFakeSending = class(TInterfacedObject, IAiSending)
  strict private
    FOnCancel: TProc;
  public
    constructor Create(const AOnCancel: TProc);
    procedure Cancel;
  end;

constructor TFakeSending.Create(const AOnCancel: TProc);
begin
  inherited Create;
  FOnCancel := AOnCancel;
end;

procedure TFakeSending.Cancel;
begin
  FOnCancel();
end;

constructor TFakeAiProvider.Create;
begin
  inherited Create;
  FLock := TCriticalSection.Create;
  FKeyOutcome := aoDone;
end;

destructor TFakeAiProvider.Destroy;
begin
  FLock.Free;
  inherited;
end;

function TFakeAiProvider.DefaultModel: string;
begin
  Result := 'fake';
end;

procedure TFakeAiProvider.SetHoldsBack(AValue: Boolean);
begin
  FLock.Enter;
  try
    FHoldsBack := AValue;
  finally
    FLock.Leave;
  end;
end;

procedure TFakeAiProvider.SetKeyOutcome(AValue: TAiOutcome);
begin
  FLock.Enter;
  try
    FKeyOutcome := AValue;
  finally
    FLock.Leave;
  end;
end;

procedure TFakeAiProvider.AddAttempt(const AAttempt: TAiAttempt);
begin
  FLock.Enter;
  try
    FAnswers := FAnswers + [AAttempt];
  finally
    FLock.Leave;
  end;
end;

procedure TFakeAiProvider.AddAnswer(const AText: string; AInputTokens, AOutputTokens: Int64);
begin
  var Attempt := TAiAttempt.Failed(aoDone, '');
  Attempt.Text := AText;
  Attempt.StatusCode := 200;
  Attempt.Usage.InputTokens := AInputTokens;
  Attempt.Usage.OutputTokens := AOutputTokens;
  AddAttempt(Attempt);
end;

procedure TFakeAiProvider.AddFailure(AOutcome: TAiOutcome);
begin
  AddAttempt(TAiAttempt.Failed(AOutcome, 'A failure of the test''s'));
end;

function TFakeAiProvider.Send(const AQuestion: TAiQuestion; const AOnText: TAiTextProc;
  const AOnDone: TAiAttemptProc): IAiSending;
begin
  var QuestionNo: Integer;
  var IsHeld: Boolean;
  FLock.Enter;
  try
    var Sent := Default(TSent);
    Sent.Question := AQuestion;
    Sent.OnText := AOnText;
    Sent.OnDone := AOnDone;
    QuestionNo := Length(FSent);
    FSent := FSent + [Sent];
    IsHeld := FHoldsBack;
  finally
    FLock.Leave;
  end;

  if not IsHeld then
  begin
    Release(QuestionNo);
    Exit(nil);
  end;

  var Provider: IAiProvider := Self;
  Result := TFakeSending.Create(
    procedure
    begin
      (Provider as TFakeAiProvider).MarkCancelled(QuestionNo);
    end);
end;

function TFakeAiProvider.CheckKey(const AOnDone: TAiAttemptProc): IAiSending;
begin
  Result := nil;
  var Outcome := KeyOutcome;
  AOnDone(TAiAttempt.Failed(Outcome, if Outcome = aoDone then '' else 'A failure of the test''s'));
end;

function TFakeAiProvider.QuestionCount: Integer;
begin
  FLock.Enter;
  try
    Result := Length(FSent);
  finally
    FLock.Leave;
  end;
end;

function TFakeAiProvider.Question(AQuestionNo: Integer): TAiQuestion;
begin
  FLock.Enter;
  try
    if (AQuestionNo < 0) or (AQuestionNo > High(FSent)) then
      raise EFakeAi.CreateFmt('No question %d came', [AQuestionNo]);
    Result := FSent[AQuestionNo].Question;
  finally
    FLock.Leave;
  end;
end;

function TFakeAiProvider.IsCancelled(AQuestionNo: Integer): Boolean;
begin
  FLock.Enter;
  try
    Result := (AQuestionNo >= 0) and (AQuestionNo <= High(FSent)) and FSent[AQuestionNo].IsCancelled;
  finally
    FLock.Leave;
  end;
end;

procedure TFakeAiProvider.MarkCancelled(AQuestionNo: Integer);
begin
  FLock.Enter;
  try
    FSent[AQuestionNo].IsCancelled := True;
    { they hold the call }
    FSent[AQuestionNo].IsOver := True;
    FSent[AQuestionNo].OnText := nil;
    FSent[AQuestionNo].OnDone := nil;
  finally
    FLock.Leave;
  end;
end;

function TFakeAiProvider.WaitForQuestions(ACount: Integer; ATimeoutMs: Cardinal): Boolean;
begin
  var GiveUpAt: UInt64 := GetTickCount64 + ATimeoutMs;
  while (QuestionCount < ACount) and (GetTickCount64 < GiveUpAt) do
    Sleep(1);
  Result := QuestionCount >= ACount;
end;

procedure TFakeAiProvider.SendText(AQuestionNo: Integer; const APiece: string);
begin
  var OnText: TAiTextProc := nil;
  FLock.Enter;
  try
    if (AQuestionNo < 0) or (AQuestionNo > High(FSent)) then
      raise EFakeAi.CreateFmt('No question %d came', [AQuestionNo]);
    OnText := FSent[AQuestionNo].OnText;
  finally
    FLock.Leave;
  end;

  if Assigned(OnText) then
    OnText(APiece);
end;

{ a question already cancelled takes no answer: the next is for another }
procedure TFakeAiProvider.Release(AQuestionNo: Integer);
begin
  var OnDone: TAiAttemptProc := nil;
  var OnText: TAiTextProc := nil;
  var WasHeld: Boolean;
  var Attempt := TAiAttempt.Failed(aoInvalid, 'The test gave no answer for this question');
  FLock.Enter;
  try
    if (AQuestionNo < 0) or (AQuestionNo > High(FSent)) then
      raise EFakeAi.CreateFmt('No question %d came', [AQuestionNo]);
    if FSent[AQuestionNo].IsOver then
      Exit;

    if FNextAnswer <= High(FAnswers) then
    begin
      Attempt := FAnswers[FNextAnswer];
      Inc(FNextAnswer);
    end;
    if Attempt.Model = '' then
      Attempt.Model := FSent[AQuestionNo].Question.Model;

    WasHeld := FHoldsBack;
    OnDone := FSent[AQuestionNo].OnDone;
    OnText := FSent[AQuestionNo].OnText;
    FSent[AQuestionNo].IsOver := True;
    FSent[AQuestionNo].OnDone := nil;
    FSent[AQuestionNo].OnText := nil;
  finally
    FLock.Leave;
  end;

  { held back, the test sends the pieces itself }
  if not WasHeld and Assigned(OnText) and (Attempt.Text <> '') then
    OnText(Attempt.Text);
  OnDone(Attempt);
end;

end.
