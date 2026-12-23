unit ConversationTests;

{ A conversation over the pretended service: what goes with each question, failures, cancelling, another provider on the
  way, keeping it. }

interface

uses
  System.SysUtils,
  fpcunit,
  testregistry,
  AI.Client,
  AI.Conversation,
  AI.Testing;

type
  TConversationTests = class(TTestCase)
  strict private
    FProvider: TFakeAiProvider;
    FKept: IAiProvider;
    FTalk: TAiConversation;
    FChanges: string;
    FCancelsOnText: Boolean;
    FNextProvider: IAiProvider;
    procedure TalkChanged(ASender: TObject; AChange: TAiConversationChange);
    procedure WaitForEnd;
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure Ask_SendsWhatWasSaidBefore;
    procedure Ask_NeedsAProviderAQuestionAndItsTurn;
    procedure Text_ComesInPieces;
    procedure Failure_IsLeftOutAndAskedAgain;
    procedure Cancel_KeepsWhatCame;
    procedure Cancel_InTheTextEvent;
    procedure Clear_DropsTheLateAnswer;
    procedure Earlier_OnlyTheLatest;
    procedure Provider_ChangesOnTheWay;
    procedure Provider_ChangesInItsOwnEvent;
    procedure Attachments_ToldFromTheBytes;
    procedure Json_KeepsEverything;
    procedure Json_RefusesOtherTexts;
    procedure Free_WhileAnswering;
  end;

implementation

uses
  AiClientTests;

const
  { the smallest thing that is told to be a JPEG }
  Jpeg: array[0..12] of Byte = ($FF, $D8, $FF, $E0, 0, 16, $4A, $46, $49, $46, 0, 1, 1);

function JpegBytes: TBytes;
begin
  SetLength(Result, Length(Jpeg));
  Move(Jpeg, Result[0], Length(Jpeg));
end;

function TurnsText(const ATurns: TArray<TAiTurn>): string;
begin
  Result := '';
  for var Turn in ATurns do
  begin
    Result := Result + (if Turn.FromModel then 'M:' else 'U:');
    for var Part in Turn.Parts do
      Result := Result + (if Part.Kind = apText then Part.Text else '#') + ';';
  end;
end;

procedure TConversationTests.SetUp;
begin
  FProvider := TFakeAiProvider.Create;
  FKept := FProvider;
  FTalk := TAiConversation.Create(FKept);
  FTalk.OnChange := TalkChanged;
  FChanges := '';
  FCancelsOnText := False;
end;

procedure TConversationTests.TearDown;
begin
  FreeAndNil(FTalk);
  FNextProvider := nil;
  FKept := nil;
end;

procedure TConversationTests.TalkChanged(ASender: TObject; AChange: TAiConversationChange);
const
  Letters: array[TAiConversationChange] of Char = ('a', 't', 'e', 'r');
begin
  FChanges := FChanges + Letters[AChange];
  if (AChange = ccText) and FCancelsOnText then
    FTalk.Cancel;
  if (AChange = ccEnded) and (FNextProvider <> nil) then
  begin
    var Next := FNextProvider;
    FNextProvider := nil;
    FTalk.Provider := Next;
    FTalk.Ask('to the next one');
  end;
end;

procedure TConversationTests.WaitForEnd;
begin
  CheckTrue(PumpUntil(
    function: Boolean
    begin
      Result := not FTalk.IsAnswering;
    end), 'no end');
end;

procedure TConversationTests.Ask_SendsWhatWasSaidBefore;
begin
  FProvider.AddAnswer('Seoul', 30, 3);
  FProvider.AddAnswer('Ten million');
  FTalk.Instructions := 'Be short';
  FTalk.Effort := aeLow;
  FTalk.MaxTokens := 77;
  FTalk.Model := 'some-model';
  FTalk.Ask('Capital?');
  WaitForEnd;
  FTalk.Ask('How many live there?');
  WaitForEnd;

  CheckEquals(4, FTalk.Count);
  CheckEquals('Ten million', FTalk[3].Text);
  CheckTrue(FTalk[3].FromModel and (FTalk[3].Outcome = aoDone));
  CheckEquals(30, FTalk[1].Usage.InputTokens);
  CheckEquals('', TurnsText(FProvider.Question(0).Earlier));
  var Second := FProvider.Question(1);
  CheckEquals('U:Capital?;M:Seoul;', TurnsText(Second.Earlier));
  CheckEquals(1, Length(Second.Parts));
  CheckEquals('How many live there?', Second.Parts[0].Text);
  CheckEquals('Be short', Second.Instructions);
  CheckEquals('some-model', Second.Model);
  CheckEquals(77, Second.MaxTokens);
  CheckTrue(Second.Effort = aeLow);
end;

procedure TConversationTests.Ask_NeedsAProviderAQuestionAndItsTurn;

  function Refuses(const AText: string): Boolean;
  begin
    Result := False;
    try
      FTalk.Ask(AText);
    except
      on EAiRequest do
        Result := True;
    end;
  end;

begin
  CheckTrue(Refuses('  '), 'nothing to ask');
  FProvider.HoldsBack := True;
  FTalk.Ask('x');
  CheckTrue(Refuses('y'), 'while answering');
  FTalk.Provider := nil;
  CheckFalse(FTalk.IsAnswering);
  CheckTrue(Refuses('z'), 'no provider');
  CheckEquals(2, FTalk.Count);
end;

procedure TConversationTests.Text_ComesInPieces;
begin
  FProvider.HoldsBack := True;
  FProvider.AddAnswer('Hello');
  FTalk.Ask('x');
  CheckTrue(FProvider.WaitForQuestions(1));
  FProvider.SendText(0, 'Hel');
  CheckTrue(PumpUntil(
    function: Boolean
    begin
      Result := FTalk[1].Text = 'Hel';
    end));
  CheckTrue(FTalk.IsAnswering);
  FProvider.SendText(0, 'lo');
  FProvider.Release(0);
  WaitForEnd;
  CheckEquals('Hello', FTalk[1].Text);
  CheckEquals('aatte', FChanges);
end;

procedure TConversationTests.Failure_IsLeftOutAndAskedAgain;
begin
  FProvider.AddFailure(aoNoCredit);
  FProvider.AddFailure(aoRefused);
  FProvider.AddAnswer('Now');
  FTalk.Ask('first');
  WaitForEnd;
  CheckTrue(FTalk[1].Outcome = aoNoCredit);
  FTalk.Ask('second');
  WaitForEnd;
  CheckEquals('', TurnsText(FProvider.Question(1).Earlier), 'a question without an answer is not sent again');

  CheckTrue(FTalk.CanAskAgain);
  FTalk.AskAgain;
  WaitForEnd;
  CheckEquals(4, FTalk.Count);
  CheckEquals('second', FProvider.Question(2).Parts[0].Text);
  CheckEquals('Now', FTalk[3].Text);
end;

procedure TConversationTests.Cancel_KeepsWhatCame;
begin
  FProvider.HoldsBack := True;
  FTalk.Ask('long');
  CheckTrue(FProvider.WaitForQuestions(1));
  FProvider.SendText(0, 'Once upon');
  PumpUntil(
    function: Boolean
    begin
      Result := FTalk[1].Text <> '';
    end);
  FTalk.Cancel;
  CheckFalse(FTalk.IsAnswering);
  CheckTrue(FTalk[1].Outcome = aoCancelled);
  CheckTrue(PumpUntil(
    function: Boolean
    begin
      Result := FProvider.IsCancelled(0);
    end), 'the service was told');
  PumpUntil(
    function: Boolean
    begin
      Result := False;
    end, 100);
  CheckEquals('aate', FChanges, 'one end only');
  CheckEquals('U:long;M:Once upon;', TurnsText(FTalk.EarlierTurns));
end;

procedure TConversationTests.Cancel_InTheTextEvent;
begin
  FProvider.HoldsBack := True;
  FCancelsOnText := True;
  FTalk.Ask('x');
  CheckTrue(FProvider.WaitForQuestions(1));
  FProvider.SendText(0, 'a');
  FProvider.SendText(0, 'b');
  WaitForEnd;
  CheckEquals('a', FTalk[1].Text);
  CheckEquals('aate', FChanges);
end;

procedure TConversationTests.Clear_DropsTheLateAnswer;
begin
  FProvider.HoldsBack := True;
  FProvider.AddAnswer('late');
  FProvider.AddAnswer('new');
  FTalk.Ask('old');
  CheckTrue(FProvider.WaitForQuestions(1));
  FTalk.Clear;
  CheckEquals(0, FTalk.Count);
  FTalk.Ask('again');
  CheckTrue(FProvider.WaitForQuestions(2));
  FProvider.SendText(0, 'late');
  FProvider.HoldsBack := False;
  FProvider.Release(1);
  WaitForEnd;
  CheckEquals(2, FTalk.Count);
  CheckEquals('late', FTalk[1].Text, 'the first of the answers given, to the second question');
  CheckEquals('', TurnsText(FProvider.Question(1).Earlier));
end;

procedure TConversationTests.Earlier_OnlyTheLatest;
begin
  FTalk.MaxEarlierQuestions := 2;
  for var I := 1 to 4 do
  begin
    FProvider.AddAnswer('a' + IntToStr(I));
    FTalk.Ask('q' + IntToStr(I));
    WaitForEnd;
  end;
  CheckEquals('U:q2;M:a2;U:q3;M:a3;', TurnsText(FProvider.Question(3).Earlier));
end;

procedure TConversationTests.Provider_ChangesOnTheWay;
begin
  FProvider.AddAnswer('one');
  FTalk.Ask('1');
  WaitForEnd;

  var Other := TFakeAiProvider.Create;
  Other.AddAnswer('two');
  FTalk.Provider := Other;
  FTalk.Ask('2');
  WaitForEnd;
  CheckEquals(1, FProvider.QuestionCount);
  CheckEquals('U:1;M:one;', TurnsText(Other.Question(0).Earlier));
end;

procedure TConversationTests.Provider_ChangesInItsOwnEvent;
begin
  var Other := TFakeAiProvider.Create;
  Other.AddAnswer('two');
  FNextProvider := Other;
  FProvider.AddAnswer('one');
  FTalk.Ask('1');
  CheckTrue(PumpUntil(
    function: Boolean
    begin
      Result := (FTalk.Count = 4) and not FTalk.IsAnswering;
    end));
  CheckEquals('two', FTalk[3].Text);
end;

procedure TConversationTests.Attachments_ToldFromTheBytes;
begin
  CheckTrue(TAiAttachment.OfBytes('a.jpg', JpegBytes).Part.Kind = apPicture);
  CheckTrue(TAiAttachment.OfBytes('a', TEncoding.ANSI.GetBytes('%PDF-1.7 x')).Part.Kind = apPdf);
  var Text := TAiAttachment.OfBytes('메모.txt', TEncoding.UTF8.GetBytes(#$FEFF + '우유 2'));
  CheckTrue(Text.Part.Kind = apText);
  CheckEquals('우유 2', Text.Part.Text);

  var Refused := False;
  try
    TAiAttachment.OfBytes('a.exe', TBytes.Create($4D, $5A, 0, 0));
  except
    on EAiRequest do
      Refused := True;
  end;
  CheckTrue(Refused);

  FProvider.AddAnswer('ok');
  FTalk.Ask('', [TAiAttachment.OfBytes('a.jpg', JpegBytes), Text]);
  WaitForEnd;
  var Parts := FProvider.Question(0).Parts;
  CheckEquals(2, Length(Parts));
  CheckTrue(Parts[0].Kind = apPicture);
  CheckEquals('메모.txt:'#10'우유 2', Parts[1].Text);
end;

procedure TConversationTests.Json_KeepsEverything;
begin
  FProvider.AddAnswer('**답**'#10'"둘째"', 12, 3);
  FProvider.AddFailure(aoBusy);
  FTalk.Ask('영수증', [TAiAttachment.OfBytes('a.jpg', JpegBytes), TAiAttachment.OfBytes('b.txt', TEncoding.UTF8.GetBytes('글'))]);
  WaitForEnd;
  FTalk.Ask('또');
  WaitForEnd;
  var Saved := FTalk.ToJson;
  var Turns := TurnsText(FTalk.EarlierTurns);

  var Other := autofree TAiConversation.Create;
  Other.LoadFromJson(Saved);
  CheckEquals(Saved, Other.ToJson);
  CheckEquals(4, Other.Count);
  CheckEquals(Turns, TurnsText(Other.EarlierTurns));
  CheckEquals('a.jpg', Other[0].Attachments[0].Name);
  CheckEquals(Length(Jpeg), Length(Other[0].Attachments[0].Part.Data));
  CheckTrue(Other[3].Outcome = aoBusy);
end;

procedure TConversationTests.Json_RefusesOtherTexts;
begin
  FProvider.AddAnswer('one');
  FTalk.Ask('1');
  WaitForEnd;
  for var Text in ['', 'x', '{}', '{"version":2,"messages":[]}', '{"version":1,"messages":[{"from":"model","outcome":"aoWhat"}]}'] do
  begin
    var Refused := False;
    try
      FTalk.LoadFromJson(Text);
    except
      on EAiRequest do
        Refused := True;
    end;
    CheckTrue(Refused, Text);
    CheckEquals(2, FTalk.Count);
  end;
end;

procedure TConversationTests.Free_WhileAnswering;
begin
  FProvider.HoldsBack := True;
  FTalk.Ask('x');
  CheckTrue(FProvider.WaitForQuestions(1));
  FProvider.SendText(0, 'piece');
  FreeAndNil(FTalk);
  PumpUntil(
    function: Boolean
    begin
      Result := False;
    end, 100);
  CheckEquals('aat', FChanges, 'nothing after the end');
end;

initialization
  RegisterTest(TConversationTests);

end.
