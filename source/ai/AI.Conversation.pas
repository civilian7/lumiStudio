unit AI.Conversation;

{ A conversation with an AI service: the messages of both sides, each question asked together with what was said before.
  The service is whichever provider is given, and may change on the way.

    Conversation := TAiConversation.Create(TLocalAiProvider.Create(LlamaServerUrl));
    Conversation.OnChange := ConversationChanged;
    Conversation.Ask('...');

  On the main thread only, where OnChange comes too. A screen for it is Vcl.AiChat's TAiChat. }

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.Generics.Collections,

  AI.Client;
{$ENDREGION}

type
  { a file or picture that goes with a question }
  TAiAttachment = record
    Name: string;
    Part: TAiPart;
    { told from the bytes: a picture, a PDF, or a text (UTF-8, else the machine's code page), which goes as text under
      its name. EAiRequest for anything else }
    class function OfBytes(const AName: string; const AData: TBytes): TAiAttachment; static;
    class function OfFile(const AFileName: string): TAiAttachment; static;
  end;

  TAiMessage = class
  strict private
    FFromModel: Boolean;
  public
    { of an answer: as much as has come }
    Text: string;
    { of a question }
    Attachments: TArray<TAiAttachment>;
    { an answer still to come or coming; Outcome tells nothing before it is over }
    IsAnswering: Boolean;
    Outcome: TAiOutcome;
    { what went wrong, the service's own words }
    ProblemText: string;
    { the model that answered }
    Model: string;
    Usage: TAiUsage;
    constructor Create(AFromModel: Boolean);
    property FromModel: Boolean read FFromModel;
  end;

  TAiConversationChange = (
    { a message more, the last }
    ccAdded,
    { more of the last message's text came }
    ccText,
    { the answer is over, well or not: its Outcome }
    ccEnded,
    { messages went, or a whole conversation came (Clear, AskAgain, LoadFromJson) }
    ccReplaced);

  TAiConversationEvent = procedure(ASender: TObject; AChange: TAiConversationChange) of object;

  TAiConversation = class
  strict private
    FProvider: IAiProvider;
    FClient: TAiClient;
    { clients no longer asked, that may be running one of their callbacks right now }
    FRetired: TObjectList<TAiClient>;
    FMessages: TObjectList<TAiMessage>;
    FCall: IAiCall;
    { counts the questions: what still comes of an earlier one is not this one's }
    FAskNo: Integer;
    FInCallback: Integer;
    FOnChange: TAiConversationEvent;
    procedure AnswerEnded(const AAnswer: IAiAnswer);
    procedure AskLast;
    procedure Changed(AChange: TAiConversationChange);
    procedure FreeRetired;
    function GetCount: Integer;
    function GetIsAnswering: Boolean;
    function GetMessage(AMessageNo: Integer): TAiMessage;
    function PartsOf(AQuestion: TAiMessage): TArray<TAiPart>;
    procedure SetProvider(const AValue: IAiProvider);
    procedure StopAsking;
  public
    { who the model is and what holds for every answer (the system prompt) }
    Instructions: string;
    { '' for the provider's own }
    Model: string;
    Effort: TAiEffort;
    { the longest answer, the model's thinking included }
    MaxTokens: Integer;
    { how many earlier questions go with a new one, each with its answer, the latest ones; 0 for all. All are sent, and
      paid for, every time, and a local model holds only so much }
    MaxEarlierQuestions: Integer;

    constructor Create(const AProvider: IAiProvider = nil);
    destructor Destroy; override;

    { EAiRequest without a provider, while an answer is coming, and with nothing to ask }
    procedure Ask(const AText: string; const AAttachments: TArray<TAiAttachment> = nil);
    { the last question once more, in place of its answer }
    procedure AskAgain;
    function CanAskAgain: Boolean;
    { what has come of the answer stays }
    procedure Cancel;
    procedure Clear;

    { what a next question would send with it: a question that got nothing back is left out }
    function EarlierTurns: TArray<TAiTurn>;

    { the messages, their attachments with them; not the settings }
    function ToJson: string;
    { EAiRequest when it is none; the conversation stays as it was }
    procedure LoadFromJson(const AJson: string);

    property Provider: IAiProvider read FProvider write SetProvider;
    property IsAnswering: Boolean read GetIsAnswering;
    property Count: Integer read GetCount;
    property Messages[AMessageNo: Integer]: TAiMessage read GetMessage; default;
    property OnChange: TAiConversationEvent read FOnChange write FOnChange;
  end;

implementation

{$REGION 'uses'}
uses
  System.IOUtils,
  System.TypInfo,
  System.Base64,
  System.Json;
{$ENDREGION}

const
  { a text beyond this is no attachment to a question but a document to search }
  LargestText = 1024 * 1024;
  FormatVersion = 1;

{$REGION 'TAiAttachment, TAiMessage'}

function TextOfBytes(const AData: TBytes; out AText: string): Boolean;
begin
  AText := '';
  if Length(AData) > LargestText then
    Exit(False);
  for var Value in AData do
    if Value = 0 then
      Exit(False);

  AText := TEncoding.UTF8.GetString(AData);
  if AText.Contains(#$FFFD) then
    AText := TEncoding.ANSI.GetString(AData);
  if AText.StartsWith(#$FEFF) then
    Delete(AText, 1, 1);
  Result := Trim(AText) <> '';
end;

class function TAiAttachment.OfBytes(const AName: string; const AData: TBytes): TAiAttachment;
begin
  Result.Name := AName;
  if PictureMediaType(AData) <> '' then
    Result.Part := TAiPart.OfPicture(AData)
  else if (Length(AData) > 4) and (AData[0] = $25) and (AData[1] = $50) and (AData[2] = $44) and (AData[3] = $46) then
    Result.Part := TAiPart.OfPdf(AData)
  else
  begin
    var Text: string;
    if not TextOfBytes(AData, Text) then
      raise EAiRequest.CreateFmt('%s is neither a picture, a PDF nor a text of at most 1 MB', [AName]);
    Result.Part := TAiPart.OfText(Text);
  end;
end;

class function TAiAttachment.OfFile(const AFileName: string): TAiAttachment;
begin
  Result := OfBytes(ExtractFileName(AFileName), TFile.ReadAllBytes(AFileName));
end;

constructor TAiMessage.Create(AFromModel: Boolean);
begin
  inherited Create;
  FFromModel := AFromModel;
end;

{$ENDREGION}

{$REGION 'TAiConversation'}

constructor TAiConversation.Create(const AProvider: IAiProvider);
begin
  inherited Create;
  FMessages := TObjectList<TAiMessage>.Create;
  FRetired := TObjectList<TAiClient>.Create;
  Effort := aeMedium;
  MaxTokens := 16000;
  SetProvider(AProvider);
end;

destructor TAiConversation.Destroy;
begin
  FOnChange := nil;
  { no callback comes once its client is gone }
  FCall := nil;
  FreeAndNil(FClient);
  FreeAndNil(FRetired);
  FMessages.Free;
  inherited;
end;

procedure TAiConversation.Changed(AChange: TAiConversationChange);
begin
  if Assigned(FOnChange) then
    FOnChange(Self, AChange);
end;

procedure TAiConversation.FreeRetired;
begin
  if FInCallback = 0 then
    FRetired.Clear;
end;

procedure TAiConversation.SetProvider(const AValue: IAiProvider);
begin
  if AValue = FProvider then
    Exit;

  Cancel;
  if FClient <> nil then
    FRetired.Add(FClient);
  FClient := nil;
  FProvider := AValue;
  if FProvider <> nil then
    FClient := TAiClient.Create(FProvider);
  FreeRetired;
end;

function TAiConversation.GetCount: Integer;
begin
  Result := FMessages.Count;
end;

function TAiConversation.GetMessage(AMessageNo: Integer): TAiMessage;
begin
  Result := FMessages[AMessageNo];
end;

function TAiConversation.GetIsAnswering: Boolean;
begin
  Result := (FMessages.Count > 0) and FMessages.Last.IsAnswering;
end;

function TAiConversation.PartsOf(AQuestion: TAiMessage): TArray<TAiPart>;
begin
  Result := nil;
  for var Attachment in AQuestion.Attachments do
    if Attachment.Part.Kind = apText then
      Result := Result + [TAiPart.OfText(Attachment.Name + ':' + #10 + Attachment.Part.Text)]
    else
      Result := Result + [Attachment.Part];
  if Trim(AQuestion.Text) <> '' then
    Result := Result + [TAiPart.OfText(AQuestion.Text)];
end;

function TAiConversation.EarlierTurns: TArray<TAiTurn>;
begin
  Result := nil;
  for var I := 0 to FMessages.Count - 2 do
  begin
    var Question := FMessages[I];
    var Answer := FMessages[I + 1];
    if Question.FromModel or not Answer.FromModel or Answer.IsAnswering or (Trim(Answer.Text) = '') then
      Continue;

    var Asked: TAiTurn;
    Asked.FromModel := False;
    Asked.Parts := PartsOf(Question);
    var Answered: TAiTurn;
    Answered.FromModel := True;
    Answered.Parts := [TAiPart.OfText(Answer.Text)];
    Result := Result + [Asked, Answered];
  end;

  if (MaxEarlierQuestions > 0) and (Length(Result) > MaxEarlierQuestions * 2) then
    Result := Copy(Result, Length(Result) - MaxEarlierQuestions * 2, MaxEarlierQuestions * 2);
end;

procedure TAiConversation.Ask(const AText: string; const AAttachments: TArray<TAiAttachment>);
begin
  if FClient = nil then
    raise EAiRequest.Create('The conversation has no provider');
  if IsAnswering then
    raise EAiRequest.Create('The last question is still being answered');
  if (Trim(AText) = '') and (AAttachments = nil) then
    raise EAiRequest.Create('There is nothing to ask');

  var Question := TAiMessage.Create(False);
  Question.Text := AText;
  Question.Attachments := AAttachments;
  FMessages.Add(Question);
  Changed(ccAdded);
  AskLast;
end;

function TAiConversation.CanAskAgain: Boolean;
begin
  Result := (FClient <> nil) and (FMessages.Count > 1) and not IsAnswering and FMessages.Last.FromModel and
    not FMessages[FMessages.Count - 2].FromModel;
end;

procedure TAiConversation.AskAgain;
begin
  if not CanAskAgain then
    raise EAiRequest.Create('There is no answered question to ask again');

  FMessages.Delete(FMessages.Count - 1);
  Changed(ccReplaced);
  AskLast;
end;

{ the last message is the question }
procedure TAiConversation.AskLast;
begin
  FreeRetired;
  var Request := FClient.NewRequest.Effort(Effort).MaxTokens(MaxTokens).Earlier(EarlierTurns);
  if Model <> '' then
    Request.Model(Model);
  if Instructions <> '' then
    Request.Instructions(Instructions);
  for var Part in PartsOf(FMessages.Last) do
    case Part.Kind of
      apText: Request.Text(Part.Text);
      apPicture: Request.Picture(Part.Data);
      apPdf: Request.Pdf(Part.Data);
    end;

  var Answer := TAiMessage.Create(True);
  Answer.IsAnswering := True;
  FMessages.Add(Answer);
  Inc(FAskNo);
  var AskNo := FAskNo;
  Changed(ccAdded);
  { the event may have cancelled or cleared }
  if (AskNo <> FAskNo) or not IsAnswering then
    Exit;

  Request.OnText(
    procedure(const APiece: string)
    begin
      if AskNo <> FAskNo then
        Exit;

      Inc(FInCallback);
      try
        FMessages.Last.Text := FMessages.Last.Text + APiece;
        Changed(ccText);
      finally
        Dec(FInCallback);
      end;
    end);
  FCall := Request.AskAsync(
    procedure(const AAnswer: IAiAnswer)
    begin
      if AskNo <> FAskNo then
        Exit;

      Inc(FInCallback);
      try
        AnswerEnded(AAnswer);
      finally
        Dec(FInCallback);
      end;
    end);
end;

procedure TAiConversation.AnswerEnded(const AAnswer: IAiAnswer);
begin
  { over: a second end, or a piece after it, is of no question }
  Inc(FAskNo);
  FCall := nil;

  var Answer := FMessages.Last;
  Answer.IsAnswering := False;
  Answer.Outcome := AAnswer.Outcome;
  Answer.ProblemText := AAnswer.ProblemText;
  Answer.Model := AAnswer.Model;
  Answer.Usage := AAnswer.Usage;
  if AAnswer.Text <> '' then
    Answer.Text := AAnswer.Text;
  Changed(ccEnded);
end;

{ the question under way is nobody's any more }
procedure TAiConversation.StopAsking;
begin
  Inc(FAskNo);
  var Call := FCall;
  FCall := nil;
  if Call <> nil then
    Call.Cancel;
end;

procedure TAiConversation.Cancel;
begin
  if not IsAnswering then
    Exit;

  { at once, not when the service has let go }
  StopAsking;
  FMessages.Last.IsAnswering := False;
  FMessages.Last.Outcome := aoCancelled;
  Changed(ccEnded);
end;

procedure TAiConversation.Clear;
begin
  StopAsking;
  FMessages.Clear;
  Changed(ccReplaced);
end;

function TAiConversation.ToJson: string;
const
  KindNames: array[TAiPartKind] of string = ('text', 'picture', 'pdf');
begin
  var Root := autofree TJsonObject.Create;
  Root.I['version'] := FormatVersion;
  var List := Root.A['messages'];
  for var Item in FMessages do
  begin
    var Node := List.AddObject;
    Node.S['from'] := if Item.FromModel then 'model' else 'user';
    Node.S['text'] := Item.Text;
    if Item.FromModel then
    begin
      { an answer still coming is as good as cancelled to whoever reads this }
      var Outcome := if Item.IsAnswering then aoCancelled else Item.Outcome;
      Node.S['outcome'] := GetEnumName(TypeInfo(TAiOutcome), Ord(Outcome));
      if Item.ProblemText <> '' then
        Node.S['problem'] := Item.ProblemText;
      Node.S['model'] := Item.Model;
      Node.L['inputTokens'] := Item.Usage.InputTokens;
      Node.L['outputTokens'] := Item.Usage.OutputTokens;
    end;
    for var Attachment in Item.Attachments do
    begin
      var FileNode := Node.A['attachments'].AddObject;
      FileNode.S['name'] := Attachment.Name;
      FileNode.S['kind'] := KindNames[Attachment.Part.Kind];
      if Attachment.Part.Kind = apText then
        FileNode.S['text'] := Attachment.Part.Text
      else
        FileNode.S['data'] := TEncoding.ASCII.GetString(TBase64.EncodeToBytes(Attachment.Part.Data, False, True));
    end;
  end;
  Result := Root.ToJSON;
end;

procedure TAiConversation.LoadFromJson(const AJson: string);
begin
  var Root := autofree ParseJsonObject(AJson);
  if (Root = nil) or (Root.I['version'] <> FormatVersion) then
    raise EAiRequest.Create('This is not a saved conversation');

  var Loaded := TObjectList<TAiMessage>.Create;
  try
    var List := Root.A['messages'];
    for var I := 0 to List.Count - 1 do
    begin
      var Node := List.O[I];
      var Item := TAiMessage.Create(Node.S['from'] = 'model');
      Loaded.Add(Item);
      Item.Text := Node.S['text'];
      if Item.FromModel then
      begin
        var Outcome := GetEnumValue(TypeInfo(TAiOutcome), Node.S['outcome']);
        if Outcome < 0 then
          raise EAiRequest.Create('The saved conversation has an outcome this version does not know');
        Item.Outcome := TAiOutcome(Outcome);
        Item.ProblemText := Node.S['problem'];
        Item.Model := Node.S['model'];
        Item.Usage.InputTokens := Node.L['inputTokens'];
        Item.Usage.OutputTokens := Node.L['outputTokens'];
      end;

      if not Node.Contains('attachments') then
        Continue;
      var Files := Node.A['attachments'];
      for var J := 0 to Files.Count - 1 do
      begin
        var Attachment: TAiAttachment;
        Attachment.Name := Files.O[J].S['name'];
        var Kind := Files.O[J].S['kind'];
        if Kind = 'text' then
          Attachment.Part := TAiPart.OfText(Files.O[J].S['text'])
        else if Kind = 'picture' then
          Attachment.Part := TAiPart.OfPicture(TBase64.Decode(Files.O[J].S['data']))
        else
          Attachment.Part := TAiPart.OfPdf(TBase64.Decode(Files.O[J].S['data']));
        Item.Attachments := Item.Attachments + [Attachment];
      end;
    end;
  except
    Loaded.Free;
    raise;
  end;

  StopAsking;
  FMessages.Free;
  FMessages := Loaded;
  Changed(ccReplaced);
end;

{$ENDREGION}

end.
