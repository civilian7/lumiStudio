{ Parts of the library that no control and no program of the platform uses: the animations for a form, the block of text
  with tags, the pages of forms, the ripple under a click. What an application gets when it starts with them. }
unit UnusedPartsTests;

interface

uses
  System.SysUtils, System.Classes, System.Types, System.UITypes, Winapi.Windows, fpcunit, testregistry, TestChk,
  Vcl.Controls, Vcl.WinForms, Vcl.Forms, Vcl.Panel, Vcl.Graphics, Vcl.PageControl, Vcl.Animation, Vcl.TextBlock,
  Vcl.ClickEffect, Vcl.FormContainer;

type
  TUnusedPartsTests = class(TTestCase)
  private
    FForm: TForm;
    FPanel: TPanel;
    FFinished: Integer;
    procedure Finished(ASender: TObject);
    procedure FinishedAgain(ASender: TObject);
    procedure Pump(AMilliseconds: Integer);
    function WaitFinished(ACount: Integer): Boolean;
    function Animation(AClass: TComponentClass; const AProperty: string): TCustomAnimation;
    function Pages: TFormPageControl;
    function Ripple: HWND;
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure Animation_ReachesItsValue;
    procedure Animation_OfAColorAndAByte;
    procedure Animation_StopKeepsWhereItIs;
    procedure Animation_LoopGoesOnUntilStopped;
    procedure Animation_TargetFreed;
    procedure Animation_StartedAgainWhenFinished;
    procedure Animation_WithoutTargetOrDisabled;
    procedure TextBlock_Tags;
    procedure TextBlock_NotATag;
    procedure TextBlock_WrapsAndSplits;
    procedure TextBlock_LineBreaks;
    procedure TextBlock_Empty;
    procedure TextBlock_BreaksALongWord;
    procedure Pages_FormFillsItsPage;
    procedure Pages_FrameAndForm;
    procedure Pages_OpenByNameOnce;
    procedure Pages_UnknownClass;
    procedure Pages_FailedFormLeavesNoPage;
    procedure Pages_ClosedPageFreesItsForm;
    procedure Click_RippleGoes;
  end;

implementation

type
  TPageForm = class(TForm)
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
  end;

  TFailingForm = class(TForm)
  public
    constructor Create(AOwner: TComponent); override;
  end;

  TPageFrame = class(TWinFrame)
  public
    constructor Create(AOwner: TComponent); override;
  end;

  TCounted = class(TPanel)
  private
    FLevel: Byte;
    FTint: TColor;
  published
    property Level: Byte read FLevel write FLevel;
    property Tint: TColor read FTint write FTint;
  end;

var
  FormsAlive: Integer = 0;

constructor TPageForm.Create(AOwner: TComponent);
begin
  CreateNew(AOwner);
  Caption := 'Orders';
  Inc(FormsAlive);
end;

destructor TPageForm.Destroy;
begin
  Dec(FormsAlive);
  inherited;
end;

constructor TFailingForm.Create(AOwner: TComponent);
begin
  CreateNew(AOwner);
  raise EInvalidOperation.Create('no connection');
end;

constructor TPageFrame.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
end;

procedure TUnusedPartsTests.SetUp;
begin
  FFinished := 0;
  FForm := TForm.CreateNew(nil);
  FForm.SetBounds(-4000, 100, 600, 400);
  FPanel := TCounted.Create(FForm);
  FPanel.Parent := FForm;
  FPanel.SetBounds(10, 10, 100, 50);
  FForm.Show;
end;

procedure TUnusedPartsTests.TearDown;
begin
  FreeAndNil(FForm);
end;

procedure TUnusedPartsTests.Finished(ASender: TObject);
begin
  Inc(FFinished);
end;

procedure TUnusedPartsTests.FinishedAgain(ASender: TObject);
begin
  Inc(FFinished);
  if FFinished = 1 then
  begin
    TIntAnimation(ASender).StopValue := 40;
    TIntAnimation(ASender).Start;
  end;
end;

procedure TUnusedPartsTests.Pump(AMilliseconds: Integer);
begin
  var Until_ := GetTickCount64 + UInt64(AMilliseconds);
  repeat
    Application.ProcessMessages;
    Sleep(5);
  until GetTickCount64 >= Until_;
end;

function TUnusedPartsTests.WaitFinished(ACount: Integer): Boolean;
begin
  var Until_ := GetTickCount64 + 5000;
  while (FFinished < ACount) and (GetTickCount64 < Until_) do
    Pump(10);
  Result := FFinished = ACount;
end;

function TUnusedPartsTests.Animation(AClass: TComponentClass; const AProperty: string): TCustomAnimation;
begin
  Result := TCustomAnimation(AClass.Create(FForm));
  Result.Target := FPanel;
  Result.PropertyName := AProperty;
  Result.Duration := 100;
  Result.OnFinish := Finished;
end;

procedure TUnusedPartsTests.Animation_ReachesItsValue;
begin
  var Moving := TIntAnimation(Animation(TIntAnimation, 'Left'));
  Moving.StopValue := 200;
  Moving.Start;
  Chk.IsTrue(WaitFinished(1), 'it ends once');
  Chk.AreEqual(200, FPanel.Left, 'where it was to go');
  Chk.IsFalse(Moving.IsRunning, 'and is over');
end;

procedure TUnusedPartsTests.Animation_OfAColorAndAByte;
begin
  var Tint := TColorAnimation(Animation(TColorAnimation, 'Tint'));
  Tint.StopValue := clRed;
  Tint.Start;
  var Level := TByteAnimation(Animation(TByteAnimation, 'Level'));
  Level.StopValue := 200;
  Level.Start;
  Chk.IsTrue(WaitFinished(2), 'both end');
  Chk.AreEqual(Integer(clRed), Integer(TCounted(FPanel).Tint), 'the color');
  Chk.AreEqual(200, Integer(TCounted(FPanel).Level), 'the byte');
end;

procedure TUnusedPartsTests.Animation_StopKeepsWhereItIs;
begin
  var Moving := TIntAnimation(Animation(TIntAnimation, 'Left'));
  Moving.Duration := 3000;
  Moving.StopValue := 500;
  Moving.Start;
  { Windows may be set to show no animations: it is there at once }
  if not Moving.IsRunning then
    Exit;
  Pump(100);
  Moving.Stop;
  var At := FPanel.Left;
  Pump(100);
  Chk.AreEqual(At, FPanel.Left, 'it stays');
  Chk.IsFalse(Moving.IsRunning, 'not running');
  Chk.AreEqual(0, FFinished, 'stopped is not finished');
end;

procedure TUnusedPartsTests.Animation_LoopGoesOnUntilStopped;
begin
  var Moving := TIntAnimation(Animation(TIntAnimation, 'Left'));
  Moving.StopValue := 60;
  Moving.Loop := True;
  Moving.AutoReverse := True;
  Moving.Start;
  if not Moving.IsRunning then
    Exit;
  Pump(400);
  Chk.IsTrue(Moving.IsRunning, 'after some rounds');
  Moving.Free;
  var At := FPanel.Left;
  Pump(100);
  Chk.AreEqual(At, FPanel.Left, 'freed, it moves nothing');
end;

procedure TUnusedPartsTests.Animation_TargetFreed;
begin
  var Moving := TIntAnimation(Animation(TIntAnimation, 'Left'));
  Moving.Duration := 1000;
  Moving.StopValue := 300;
  Moving.Start;
  FreeAndNil(FPanel);
  Chk.IsTrue(Moving.Target = nil, 'the target is forgotten');
  Pump(100);
  Moving.Start;
  Chk.IsFalse(Moving.IsRunning, 'nothing to move');
end;

procedure TUnusedPartsTests.Animation_StartedAgainWhenFinished;
begin
  var Moving := TIntAnimation(Animation(TIntAnimation, 'Left'));
  Moving.StopValue := 150;
  Moving.OnFinish := FinishedAgain;
  Moving.Start;
  Chk.IsTrue(WaitFinished(2), 'the second ends too');
  Chk.AreEqual(40, FPanel.Left, 'at the second value');
end;

procedure TUnusedPartsTests.Animation_WithoutTargetOrDisabled;
begin
  var Moving := TIntAnimation(Animation(TIntAnimation, 'Left'));
  Moving.StopValue := 90;
  Moving.Enabled := False;
  Moving.Start;
  Moving.Enabled := True;
  Moving.Target := nil;
  Moving.Start;
  Pump(200);
  Chk.AreEqual(10, FPanel.Left, 'not moved');
  Chk.AreEqual(0, FFinished, 'nothing ended');
end;

procedure TUnusedPartsTests.TextBlock_Tags;
begin
  var Plain: string;
  var Runs := TTextBlock.ParseTags('a<b>bc</b><font color="#FF0000" size=12>de<i>f</i></font>g', Plain);
  Chk.AreEqual('abcdefg', Plain);
  Chk.AreEqual(3, Length(Runs), 'runs');
  Chk.IsTrue(Runs[0].Bold and (Runs[0].Start = 1) and (Runs[0].Length = 2), 'bold');
  Chk.IsTrue(Runs[1].HasColor and (Runs[1].Color = clRed) and (Runs[1].SizePt = 12) and not Runs[1].Italic, 'font');
  Chk.IsTrue(Runs[2].Italic and Runs[2].HasColor and (Runs[2].Start = 5) and (Runs[2].Length = 1), 'italic in it');
end;

procedure TUnusedPartsTests.TextBlock_NotATag;
begin
  Chk.AreEqual('1 < 2 and <x> stay', TTextBlock.StripTags('1 < 2 and <x> <b>stay</b>'));
  Chk.AreEqual('a < b', TTextBlock.StripTags('a < <i>b</i>'), 'a tag after a lone <');
end;

procedure TUnusedPartsTests.TextBlock_WrapsAndSplits;
begin
  var Block := autofree TTextBlock.Create;
  Block.Text := 'one two three four five six seven eight nine ten';
  Chk.AreEqual(1, Block.LineCount, 'no width, one line');
  var Width := Block.CalcWidth;
  Block.MaxWidth := Width / 3;
  Block.WordWrap := True;
  var Lines := Block.LineCount;
  Chk.IsTrue(Lines >= 3, Format('%d lines', [Lines]));
  Chk.IsTrue(Block.CalcWidth <= Width / 3 + 1, 'within the width');
  Chk.AreEqual(Lines, Length(Block.WrappedText.Split([#13#10])), 'the text as it is wrapped');
  Chk.IsFalse(Block.ForcedWordBreak, 'no word is cut');

  var Height := Block.LineTops[2];
  Chk.AreEqual(2, Block.FitLineCount(Height), 'two lines fit');
  var Head, Tail: string;
  var Inside: Boolean;
  Chk.AreEqual(2, Block.SplitAtHeight(Height, Head, Tail, Inside));
  Chk.IsTrue(Inside, 'in a paragraph');
  Chk.AreEqual(Block.PlainText, Head + Tail, 'nothing is lost');
  Chk.AreEqual(0, Block.SplitAtHeight(1, Head, Tail, Inside), 'no room');
  Chk.AreEqual(Block.PlainText, Tail, 'all is left');
end;

procedure TUnusedPartsTests.TextBlock_LineBreaks;
begin
  var Block := autofree TTextBlock.Create;
  Block.Text := 'first'#13#10'second'#13#10;
  Chk.AreEqual(2, Block.LineCount, 'the break at the end makes no line');
  Chk.AreEqual('first'#13#10'second', Block.WrappedText);
  var Head, Tail: string;
  var Inside: Boolean;
  Block.SplitAtHeight(Block.LineTops[1], Head, Tail, Inside);
  Chk.IsFalse(Inside, 'between two paragraphs');
  Chk.AreEqual('second'#13#10, Tail);
end;

procedure TUnusedPartsTests.TextBlock_Empty;
begin
  var Block := autofree TTextBlock.Create;
  Chk.AreEqual(0, Block.LineCount);
  Chk.IsTrue((Block.CalcHeight = 0) and (Block.CalcWidth = 0), 'no size');
  Chk.IsTrue(Block.DefaultLineHeight > 5, 'a line has its height all the same');
  Chk.AreEqual('', Block.WrappedText);
end;

procedure TUnusedPartsTests.TextBlock_BreaksALongWord;
begin
  var Block := autofree TTextBlock.Create;
  Block.Text := 'Donaudampfschifffahrtsgesellschaft';
  Block.WordWrap := True;
  Block.MaxWidth := 40;
  Chk.IsTrue((Block.LineCount > 1) and Block.ForcedWordBreak, 'cut to fit');
end;

function TUnusedPartsTests.Pages: TFormPageControl;
begin
  Result := TFormPageControl.Create(FForm);
  Result.Parent := FForm;
  Result.Align := alClient;
end;

procedure TUnusedPartsTests.Pages_FormFillsItsPage;
begin
  var Holder := Pages;
  var Form := Holder.AddForm(TPageForm);
  Pump(50);
  Chk.AreEqual(1, Holder.TabCount);
  Chk.AreEqual('Orders', Holder.Tabs[0].Caption, 'the caption of the form');
  Chk.IsTrue((Form.Parent = Holder.Tabs[0]) and Form.Visible, 'on its page');
  { a form in another has no window of its own: it is drawn and gets its input in the window of the outer one }
  Chk.IsTrue(Form.Handle = FForm.Handle, 'in the window of the form around it');
  var At := Form.ClientToScreen(Point(0, 0));
  var Page := Holder.Tabs[0].ClientToScreen(Point(0, 0));
  Chk.IsTrue(At = Page, Format('at the corner of the page (%d, %d; %d, %d)', [At.X, At.Y, Page.X, Page.Y]));
  Chk.AreEqual(Holder.Tabs[0].ClientWidth, Form.Width, 'as wide');
  Chk.AreEqual(Holder.Tabs[0].ClientHeight, Form.Height, 'as high');
  Chk.IsTrue(Holder.Forms[0] = Form, 'Forms');
  Chk.IsTrue(Holder.Forms[5] = nil, 'none there');
end;

procedure TUnusedPartsTests.Pages_FrameAndForm;
begin
  var Holder := Pages;
  var Frame := Holder.AddFrame(TPageFrame, 'Frame');
  var Form := Holder.AddForm(TPageForm, 'Form');
  Chk.AreEqual('Frame', Holder.Tabs[0].Caption);
  Chk.AreEqual('Form', Holder.Tabs[1].Caption);
  Chk.IsTrue((Frame.Parent = Holder.Tabs[0]) and (Holder.Forms[0] = nil), 'a frame is no form');
  Holder.ActiveTabIndex := 1;
  Chk.IsTrue(Holder.ActiveForm = Form, 'the form in front');
end;

procedure TUnusedPartsTests.Pages_OpenByNameOnce;
begin
  RegisterClasses([TPageForm, TPageFrame]);
  var Holder := Pages;
  var Form := Holder.OpenByName('TPageForm');
  Chk.IsTrue(Form is TPageForm, 'the form');
  Chk.IsTrue(Holder.OpenByName('TPageFrame') is TPageFrame, 'the frame');
  Chk.IsTrue(Holder.OpenByName('TPageForm') = Form, 'the same again');
  Chk.AreEqual(2, Holder.TabCount, 'no page more');
  Chk.AreEqual(0, Holder.ActiveTabIndex, 'its page in front');
end;

procedure TUnusedPartsTests.Pages_UnknownClass;
begin
  var Holder := Pages;
  var Text := '';
  try
    Holder.OpenByName('TNobody');
  except
    on E: EFormContainerError do
      Text := E.Message;
  end;
  Chk.IsTrue(Pos('TNobody', Text) > 0, 'it says which: ' + Text);
  Chk.AreEqual(0, Holder.TabCount, 'no page');
end;

procedure TUnusedPartsTests.Pages_FailedFormLeavesNoPage;
begin
  var Holder := Pages;
  var Failed := False;
  try
    Holder.AddForm(TFailingForm);
  except
    on E: EInvalidOperation do
      Failed := True;
  end;
  Chk.IsTrue(Failed, 'the error comes through');
  Chk.AreEqual(0, Holder.TabCount, 'no empty page');
end;

procedure TUnusedPartsTests.Pages_ClosedPageFreesItsForm;
begin
  var Holder := Pages;
  var Before := FormsAlive;
  Holder.AddForm(TPageForm);
  Chk.AreEqual(Before + 1, FormsAlive);
  Holder.Tabs[0].Free;
  Chk.AreEqual(Before, FormsAlive, 'gone with its page');
  Chk.AreEqual(0, Holder.TabCount);
end;

function FindRipple(AWindow: HWND; AData: LPARAM): BOOL; stdcall;
type
  PWindow = ^HWND;
begin
  Result := True;
  var Process: DWORD := 0;
  GetWindowThreadProcessId(AWindow, Process);
  { by its class too: Windows puts such windows into a process itself (the input indicator) }
  var ClassText: array[0..63] of Char;
  GetClassName(AWindow, @ClassText[0], Length(ClassText));
  if (Process = GetCurrentProcessId) and IsWindowVisible(AWindow) and SameText(PChar(@ClassText[0]), 'Static') and
    (GetWindowLong(AWindow, GWL_EXSTYLE) and (WS_EX_TRANSPARENT or WS_EX_LAYERED) = WS_EX_TRANSPARENT or WS_EX_LAYERED) then
    PWindow(AData)^ := AWindow;
end;

function TUnusedPartsTests.Ripple: HWND;
begin
  Result := 0;
  EnumWindows(@FindRipple, LPARAM(@Result));
end;

{ only the picture: a click made by the program goes to whatever is on the user's screen }
procedure TUnusedPartsTests.Click_RippleGoes;
begin
  TClickOverlay.Instance.ShowRipple(300, 300);
  Pump(50);
  var Window := Ripple;
  Chk.IsTrue(Window <> 0, 'shown, and the mouse goes through it');
  var Bounds: TRect;
  GetWindowRect(Window, Bounds);
  Chk.IsTrue(Bounds.Contains(Point(300, 300)), 'around the place');
  Pump(1500);
  Chk.IsTrue(Ripple = 0, 'gone by itself');
  TClickOverlay.ReleaseInstance;
end;

initialization
  RegisterTest(TUnusedPartsTests);

end.
