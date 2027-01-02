/// <summary>The chat control: its keys, its buttons, what it shows, over AI.Testing's provider. The user's clipboard is left
/// alone: what would be copied is asked of the control.</summary>
unit AiChatTests;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.Types,
  System.UITypes,
  Winapi.Windows,
  Winapi.Messages,
  fpcunit,
  OwnDesktop,
  testregistry,
  TestChk,
  Vcl.WinControls,
  Vcl.WinForms,
  Vcl.Controls,
  Vcl.Forms,
  Vcl.UIAProvider,
  Vcl.AiChat,
  AI.Client,
  AI.Conversation,
  AI.Testing;
{$ENDREGION}

type
  TAiChatTests = class(TTestCase)
  strict private
    FHost: TForm;
    FChat: TAiChat;
    FFake: TFakeAiProvider;
    FProvider: IAiProvider;
    FAnswers: Integer;
    FLink: string;
    procedure AnswerOver(ASender: TObject; AAnswer: TAiMessage);
    procedure ChangeQuestion(ASender: TObject; var AText: string; var AAllow: Boolean);
    procedure ForbidQuestion(ASender: TObject; var AText: string; var AAllow: Boolean);
    procedure KeepLink(ASender: TObject; const AHref: string; var ADone: Boolean);
    procedure Pump(AMs: Integer = 50);
    procedure WaitForAnswer;
    function ButtonNamed(const AName: string): Integer;
    function ButtonCount: Integer;
    function Shown: string;
  protected
    procedure SetUp; override;
    procedure RunBare; override;
    procedure TearDown; override;
  published
    procedure Enter_SendsAndEmptiesTheInput;
    procedure Enter_WhileAnsweringKeepsTheText;
    procedure Enter_WithoutProviderKeepsTheText;
    procedure OnSend_ChangesOrForbids;
    procedure Files_GoWithTheQuestion;
    procedure Files_ForbiddenAreDropped;
    procedure SelectAll_IsTheWholeConversation;
    procedure Failure_IsToldAndAskedAgain;
    procedure CutWithoutText_SaysSo;
    procedure Coming_StaysAtTheEndUnlessScrolledUp;
    procedure Load_ShowsWhatWasSaved;
    procedure Link_IsAskedFirst;
    procedure Provider_ChangesInTheMiddle;
    procedure Free_WhileAnswering;
  end;

implementation

{ Enter with a key held down is another key }
procedure TAiChatTests.RunBare;
const
  INPUT_TESTS =
    'Enter_SendsAndEmptiesTheInput,' +
    'Enter_WhileAnsweringKeepsTheText,' +
    'Enter_WithoutProviderKeepsTheText,' +
    'OnSend_ChangesOrForbids,' +
    'Files_GoWithTheQuestion';
begin
  if not RanOnOwnDesktop(Self, INPUT_TESTS) then
    inherited RunBare;
end;

procedure TAiChatTests.SetUp;
begin
  FAnswers := 0;
  FLink := '';
  FFake := TFakeAiProvider.Create;
  FProvider := FFake;
  FHost := TForm.CreateNew(nil);
  FHost.SetBounds(0, 0, 500, 400);
  FChat := TAiChat.Create(FHost);
  FChat.Parent := FHost;
  FChat.Align := alClient;
  FChat.Provider := FProvider;
  FChat.OnAnswer := AnswerOver;
  FHost.Show;
  Pump;
end;

procedure TAiChatTests.TearDown;
begin
  FreeAndNil(FHost);
  FProvider := nil;
end;

procedure TAiChatTests.AnswerOver(ASender: TObject; AAnswer: TAiMessage);
begin
  Inc(FAnswers);
end;

procedure TAiChatTests.ChangeQuestion(ASender: TObject; var AText: string; var AAllow: Boolean);
begin
  AText := AText + '!';
end;

procedure TAiChatTests.ForbidQuestion(ASender: TObject; var AText: string; var AAllow: Boolean);
begin
  AAllow := False;
end;

procedure TAiChatTests.KeepLink(ASender: TObject; const AHref: string; var ADone: Boolean);
begin
  FLink := AHref;
  ADone := True;
end;

procedure TAiChatTests.Pump(AMs: Integer);
begin
  var Till := GetTickCount64 + UInt64(AMs);
  repeat
    Application.ProcessMessages;
    Sleep(2);
  until GetTickCount64 >= Till;
end;

procedure TAiChatTests.WaitForAnswer;
begin
  var Till := GetTickCount64 + 5000;
  while FChat.Conversation.IsAnswering and (GetTickCount64 < Till) do
    Pump(5);
  Chk.IsFalse(FChat.Conversation.IsAnswering, 'the answer came');
  Pump;
end;

function TAiChatTests.Shown: string;
begin
  Result := '';
  for var Element in FChat.View.UIAElements do
    if Element.Role = urListItem then
      Result := Result + Element.Name + '|';
end;

function TAiChatTests.ButtonCount: Integer;
begin
  Result := 0;
  for var Element in FChat.View.UIAElements do
    if Element.Role = urButton then
      Inc(Result);
end;

{ the last button of the name, -1 for none }
function TAiChatTests.ButtonNamed(const AName: string): Integer;
begin
  Result := -1;
  for var Element in FChat.View.UIAElements do
    if (Element.Role = urButton) and (Element.Name = AName) then
      Result := Element.Id;
end;

procedure TAiChatTests.Enter_SendsAndEmptiesTheInput;
begin
  FFake.AddAnswer('**Yes**');
  FChat.Input.Text := '  a question ';
  FChat.Input.SetFocus;
  SendMessage(FChat.Input.Handle, WM_KEYDOWN, VK_RETURN, 1);
  WaitForAnswer;
  Chk.AreEqual('', FChat.Input.Text, 'the input is empty');
  Chk.AreEqual(1, FFake.QuestionCount, 'one question');
  Chk.AreEqual(2, FChat.Conversation.Count, 'and its answer');
  Chk.AreEqual('a question', FChat.Conversation[0].Text, 'trimmed');
  Chk.AreEqual(1, FAnswers, 'OnAnswer once');
end;

procedure TAiChatTests.Enter_WhileAnsweringKeepsTheText;
begin
  FFake.HoldsBack := True;
  FFake.AddAnswer('one');
  FChat.Send('first');
  Chk.IsTrue(FFake.WaitForQuestions(1), 'asked');
  FChat.Input.Text := 'second';
  SendMessage(FChat.Input.Handle, WM_KEYDOWN, VK_RETURN, 1);
  Pump;
  Chk.AreEqual('second', FChat.Input.Text.Trim, 'still there');
  Chk.AreEqual(1, FFake.QuestionCount, 'not asked');
  FFake.Release(0);
  WaitForAnswer;
end;

procedure TAiChatTests.Enter_WithoutProviderKeepsTheText;
begin
  FChat.Provider := nil;
  FChat.Input.Text := 'hello';
  SendMessage(FChat.Input.Handle, WM_KEYDOWN, VK_RETURN, 1);
  Pump;
  Chk.AreEqual('hello', FChat.Input.Text.Trim, 'nobody to ask');
  Chk.AreEqual(0, FChat.Conversation.Count, 'nothing in the conversation');
end;

procedure TAiChatTests.OnSend_ChangesOrForbids;
begin
  FFake.AddAnswer('ok');
  FChat.OnSend := ChangeQuestion;
  FChat.Send('go');
  WaitForAnswer;
  Chk.AreEqual('go!', FChat.Conversation[0].Text, 'changed');

  FChat.OnSend := ForbidQuestion;
  FChat.Input.Text := 'secret';
  SendMessage(FChat.Input.Handle, WM_KEYDOWN, VK_RETURN, 1);
  Pump;
  Chk.AreEqual(1, FFake.QuestionCount, 'not sent');
  Chk.AreEqual('secret', FChat.Input.Text.Trim, 'and not lost');
end;

procedure TAiChatTests.Files_GoWithTheQuestion;
begin
  FFake.AddAnswer('read');
  FChat.Attach(TAiAttachment.OfBytes('note.txt', TEncoding.UTF8.GetBytes('in the file')));
  Chk.AreEqual(1, Length(FChat.Files), 'waits');
  { no text is needed with a file }
  SendMessage(FChat.Input.Handle, WM_KEYDOWN, VK_RETURN, 1);
  WaitForAnswer;
  Chk.AreEqual(0, Length(FChat.Files), 'gone with the question');
  Chk.AreEqual(1, Length(FChat.Conversation[0].Attachments), 'in the conversation');
  Chk.IsTrue(Shown.Contains('note.txt'), 'and shown');
end;

procedure TAiChatTests.Files_ForbiddenAreDropped;
begin
  FChat.Attach(TAiAttachment.OfBytes('note.txt', TEncoding.UTF8.GetBytes('x')));
  FChat.AllowsFiles := False;
  Chk.AreEqual(0, Length(FChat.Files), 'none waits');
end;

procedure TAiChatTests.SelectAll_IsTheWholeConversation;
begin
  FFake.AddAnswer('# Title'#10#10'one **two**, three'#10#10'```'#10'  code'#10'```');
  FChat.Send('a  b'#10'c');
  WaitForAnswer;
  Chk.IsFalse(FChat.View.CanCopy, 'nothing chosen yet');
  FChat.View.EditSelectAll;
  Chk.AreEqual('a b|c||Title|one two, three|  code', FChat.View.SelectedText.Replace(#13#10, '|'), 'as it reads');
  FChat.View.SelectNone;
  Chk.IsFalse(FChat.View.CanCopy, 'none');
end;

procedure TAiChatTests.Failure_IsToldAndAskedAgain;
begin
  FFake.AddFailure(aoOffline);
  FFake.AddAnswer('here');
  FChat.Send('hello');
  WaitForAnswer;
  var Failed := Shown;
  Chk.IsTrue(Failed.Contains('hello') and (Failed.Length > 20), 'the failure is in words: ' + Failed);
  Chk.AreEqual(1, ButtonCount, 'nothing to copy: only to ask again');
  for var Element in FChat.View.UIAElements do
    if Element.Role = urButton then
      FChat.View.UIAElementInvoke(Element.Id);
  WaitForAnswer;
  Chk.AreEqual(2, FChat.Conversation.Count, 'in the place of the failed one');
  Chk.AreEqual('here', FChat.Conversation[1].Text, 'the answer');
  Chk.AreEqual(2, FFake.QuestionCount, 'asked twice');
end;

{ a model that thought until its room was used up: there is no answer to call too long }
procedure TAiChatTests.CutWithoutText_SaysSo;
begin
  FFake.AddFailure(aoTruncated);
  FFake.HoldsBack := True;
  FFake.AddFailure(aoTruncated);
  FChat.Send('x');
  Chk.IsTrue(FFake.WaitForQuestions(1), 'asked');
  FFake.Release(0);
  WaitForAnswer;
  var Empty := FChat.View.UIAElements[1].Name;
  FChat.Send('x');
  Chk.IsTrue(FFake.WaitForQuestions(2), 'asked again');
  FFake.SendText(1, 'half');
  FFake.Release(1);
  WaitForAnswer;
  var Half := '';
  for var Element in FChat.View.UIAElements do
    if Element.Role = urListItem then
      Half := Element.Name;
  Chk.IsTrue(Half.Contains('half'), Half);
  Chk.AreNotEqual(Empty, Half.Replace('half', ''), 'told apart');
end;

procedure TAiChatTests.Coming_StaysAtTheEndUnlessScrolledUp;
begin
  FFake.HoldsBack := True;
  FFake.AddAnswer('end');
  FChat.Send('long');
  Chk.IsTrue(FFake.WaitForQuestions(1), 'asked');
  for var I := 1 to 60 do
    FFake.SendText(0, 'line ' + IntToStr(I) + #10#10);
  Pump(400);
  Chk.IsTrue(FChat.View.MaxScrollTop > 200, 'more than fits');
  Chk.AreEqual(FChat.View.MaxScrollTop, FChat.View.ScrollTop, 'the end is in sight');

  FChat.View.ScrollTop := 100;
  Pump;
  for var I := 1 to 20 do
    FFake.SendText(0, 'more'#10#10);
  Pump(400);
  Chk.AreEqual(100, FChat.View.ScrollTop, 'a reader is left where they are');
  FFake.Release(0);
  WaitForAnswer;
end;

procedure TAiChatTests.Load_ShowsWhatWasSaved;
begin
  FFake.AddAnswer('kept');
  FChat.Send('to keep');
  WaitForAnswer;
  var Saved := FChat.Conversation.ToJson;
  FChat.Conversation.Clear;
  Pump;
  Chk.AreEqual('', Shown, 'empty');
  FChat.Conversation.LoadFromJson(Saved);
  Pump;
  Chk.IsTrue(Shown.Contains('to keep') and Shown.Contains('kept'), Shown);
end;

procedure TAiChatTests.Link_IsAskedFirst;
begin
  FFake.AddAnswer('[open](https://example.com/)');
  FChat.OnLinkClick := KeepLink;
  FChat.Send('x');
  WaitForAnswer;
  { the link is the answer's only word: at its left, a line under its top }
  for var Element in FChat.View.UIAElements do
    if (Element.Role = urListItem) and (Element.Row = 1) then
    begin
      var Place := FChat.View.ClientToScreen(Point(24, Element.Bounds.Top + 8));
      Winapi.Windows.ScreenToClient(FHost.Handle, Place);
      SendMessage(FHost.Handle, WM_LBUTTONDOWN, MK_LBUTTON, MakeLong(Place.X, Place.Y));
      SendMessage(FHost.Handle, WM_LBUTTONUP, 0, MakeLong(Place.X, Place.Y));
    end;
  Chk.AreEqual('https://example.com/', FLink, 'the program is asked');
end;

procedure TAiChatTests.Provider_ChangesInTheMiddle;
begin
  FFake.AddAnswer('from the first');
  FChat.Send('one');
  WaitForAnswer;
  var Other := TFakeAiProvider.Create;
  var OtherProvider: IAiProvider := Other;
  Other.AddAnswer('from the second');
  FChat.Provider := OtherProvider;
  FChat.Send('two');
  WaitForAnswer;
  Chk.AreEqual(2, Length(Other.Question(0).Earlier), 'it is told what was said');
  Chk.AreEqual('from the second', FChat.Conversation[3].Text, 'and answers');
end;

procedure TAiChatTests.Free_WhileAnswering;
begin
  FFake.HoldsBack := True;
  FFake.AddAnswer('late');
  FChat.Send('x');
  Chk.IsTrue(FFake.WaitForQuestions(1), 'asked');
  FreeAndNil(FHost);
  FFake.Release(0);
  Pump;
  Chk.IsTrue(FFake.IsCancelled(0), 'taken back');
  Chk.AreEqual(0, FAnswers, 'nobody is told');
end;

initialization
  RegisterTest(TAiChatTests);

end.
