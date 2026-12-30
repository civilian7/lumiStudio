{ A scroll box measures its content again when a child is moved, sized, shown, hidden, added or taken out, and the print
  preview, whose page is such a child, scrolls when it is magnified, by the wheel and by the keys, and turns the page at
  the ends of the paper. }
unit ScrollBoxTests;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.Math,
  System.Types,
  System.UITypes,
  Winapi.Windows,
  Winapi.Messages,
  fpcunit,
  testregistry,
  TestChk,
  OwnDesktop,
  Vcl.WinControls,
  Vcl.Canvas,
  Vcl.Controls,
  Vcl.Forms,
  Vcl.Panel,
  Vcl.Printers,
  Vcl.PrintPreview,
  Vcl.ScrollContent,
  Vcl.ScrollControl,
  Vcl.ScrollController,
  Vcl.ScrollBox;
{$ENDREGION}

type
  { counts how often the content is measured from all children }
  TCountedBox = class(TScrollBox)
  private
    FFrom: Integer;
    function  Counted: Integer;
    procedure CountFrom(AValue: Integer);
  public
    property Measures: Integer read Counted write CountFrom;
  end;

  TScrollBoxTests = class(TTestCase)
  private
    FHost: TForm;
    FBox: TCountedBox;
    function  AddChild(ALeft, ATop, AWidth, AHeight: Integer): TPanel;
    { the box's paints until nothing is left to do, and those of the next second }
    function  PaintsAtRest: Integer;
  protected
    procedure SetUp; override;
    procedure RunBare; override;
    procedure TearDown; override;
  published
    procedure Moved_ContentFollows;
    procedure Hidden_IsNoContent;
    procedure AddedAndTakenOut_ContentFollows;
    procedure Shrunk_PullsThePositionIn;
    procedure TwoBars_TheEndIsBesideThem;
    procedure Aligned_NoBarForItsWidth;
    procedure Scrolled_ChildSizedWhileScrolled;
    procedure ManyChildren_MeasuredSeldom;
    procedure AtRest_PaintsNoMore;
  end;

  TPreviewScrollTests = class(TTestCase)
  private
    FPreview: TPrintPreviewForm;
    FBox: TScrollBox;
    FPage: TPreviewSheet;
    procedure Key(AKey: Word);
    procedure Wheel(ADelta: Integer; AKeys: Word = 0);
    procedure Click(const AIcon: string);
    { the place of the page (0 to 1) in the middle of the view }
    function  Middle: TPointF;
    function  MostTop: Integer;
    function  MostLeft: Integer;
    procedure CheckScrolledTo(ATop: Integer; const AWhat: string);
  protected
    procedure SetUp; override;
    procedure RunBare; override;
    procedure TearDown; override;
  published
    procedure Magnified_Scrolls;
    procedure Magnified_KeepsTheMiddle;
    procedure Reduced_IsCentred;
    procedure Keys_MoveOnThePaper_AndTurnThePage;
    procedure Wheel_MovesOnThePaper_AndTurnsThePage;
    procedure WholePage_TurnsAtOnce;
    procedure PageWidth_LeavesTheBarItsPlace;
    procedure Buttons_ShowTheTopOfThePage;
    procedure Thumbnails_FollowThePage;
    procedure Slider_KeepsItsKeys;
    procedure Magnified_AtRestPaintsNoMore;
  end;

implementation

type
  TBoxAccess = class(TScrollBox);

  TFivePages = class(TInterfacedObject, IPrintable)
  public
    function  PreparePrint(const APage: TPrintPageInfo): Integer;
    procedure PrintPage(ACanvas: TCanvasBase; const APage: TPrintPageInfo);
  end;

function TFivePages.PreparePrint(const APage: TPrintPageInfo): Integer;
begin
  Result := 5;
end;

procedure TFivePages.PrintPage(ACanvas: TCanvasBase; const APage: TPrintPageInfo);
begin
end;

{ the paints asked for while the messages of so many milliseconds are handled }
function PaintsIn(AMilliseconds: Cardinal): Integer;
begin
  Result := 0;
  var EndsAt := GetTickCount64 + AMilliseconds;
  var Message := Default(TMsg);
  while GetTickCount64 < EndsAt do
    if PeekMessage(Message, 0, 0, 0, PM_REMOVE) then
    begin
      { WM_UI_PAINT }
      if Message.message = WM_APP + 1 then
        Inc(Result);
      TranslateMessage(Message);
      DispatchMessage(Message);
    end
    else
      Sleep(1);
end;

{$REGION 'TScrollBoxTests'}
function TCountedBox.Counted: Integer;
begin
  Result := TScrollContent(ContentScroll).Measures - FFrom;
end;

procedure TCountedBox.CountFrom(AValue: Integer);
begin
  FFrom := TScrollContent(ContentScroll).Measures - AValue;
end;

procedure TScrollBoxTests.RunBare;
const
  INPUT_TESTS =
    'Moved_ContentFollows,Hidden_IsNoContent,AddedAndTakenOut_ContentFollows,Shrunk_PullsThePositionIn,' +
    'TwoBars_TheEndIsBesideThem,Aligned_NoBarForItsWidth,Scrolled_ChildSizedWhileScrolled,ManyChildren_MeasuredSeldom,AtRest_PaintsNoMore';
begin
  if not RanOnOwnDesktop(Self, INPUT_TESTS) then
    inherited RunBare;
end;

procedure TScrollBoxTests.SetUp;
begin
  Application.Unattended := True;
  FHost := TForm.CreateNew(nil);
  FHost.SetBounds(0, 0, 400, 300);
  FBox := TCountedBox.Create(FHost);
  FBox.ScrollBarVisible := sbvBoth;
  FBox.Parent := FHost;
  FBox.SetBounds(10, 10, 200, 120);
  FHost.Show;
  Application.ProcessMessages;
end;

procedure TScrollBoxTests.TearDown;
begin
  FreeAndNil(FHost);
end;

function TScrollBoxTests.AddChild(ALeft, ATop, AWidth, AHeight: Integer): TPanel;
begin
  Result := TPanel.Create(FHost);
  Result.Parent := FBox;
  Result.SetBounds(ALeft, ATop, AWidth, AHeight);
end;

function TScrollBoxTests.PaintsAtRest: Integer;
begin
  PaintsIn(700);
  Result := PaintsIn(1000);
end;

procedure TScrollBoxTests.Moved_ContentFollows;
begin
  var Child := AddChild(0, 0, 100, 50);
  Chk.AreEqual(0, FBox.MaxScrollTop, 'all of it fits');

  Child.Height := 900;
  Chk.AreEqual(900, FBox.ContentHeight, 'grown');
  Chk.AreEqual(900 - FBox.ClientHeight, FBox.MaxScrollTop, 'and there is somewhere to go');
  Child.Top := 100;
  Chk.AreEqual(1000, FBox.ContentHeight, 'moved down');
  Child.Width := 700;
  Child.Left := 50;
  Chk.AreEqual(750, FBox.ContentWidth, 'to the right');

  Child.SetBounds(0, 0, 60, 40);
  Chk.AreEqual(FBox.ClientHeight, FBox.ContentHeight, 'small again');
  Chk.AreEqual(0, FBox.MaxScrollTop);
  Chk.AreEqual(0, FBox.MaxScrollLeft);

  { the one that reached farthest goes back: the next one counts }
  AddChild(0, 300, 20, 20);
  Child.Top := 800;
  Chk.AreEqual(840, FBox.ContentHeight);
  Child.Top := 0;
  Chk.AreEqual(320, FBox.ContentHeight, 'the other child is the lowest now');

  FBox.ContentMargin := 12;
  Child.Top := 400;
  Chk.AreEqual(452, FBox.ContentHeight, 'with the margin');
end;

procedure TScrollBoxTests.Hidden_IsNoContent;
begin
  AddChild(0, 0, 100, 300);
  var Low := AddChild(0, 700, 100, 100);
  Chk.AreEqual(800, FBox.ContentHeight);
  Low.Visible := False;
  Chk.AreEqual(300, FBox.ContentHeight, 'a hidden child asks for no room');
  Low.Top := 900;
  Chk.AreEqual(300, FBox.ContentHeight, 'nor when it is moved');
  Low.Visible := True;
  Chk.AreEqual(1000, FBox.ContentHeight, 'shown again');
end;

procedure TScrollBoxTests.AddedAndTakenOut_ContentFollows;
begin
  AddChild(0, 0, 100, 300);
  var Low := AddChild(0, 700, 100, 100);
  Chk.AreEqual(800, FBox.ContentHeight);
  Low.Parent := nil;
  Chk.AreEqual(300, FBox.ContentHeight, 'taken out');
  Low.Parent := FBox;
  Chk.AreEqual(800, FBox.ContentHeight, 'put back');
  FBox.ScrollTop := FBox.MaxScrollTop;
  Low.Free;
  Chk.AreEqual(300, FBox.ContentHeight, 'freed while scrolled to it');
  Chk.AreEqual(300 - FBox.ClientHeight, FBox.ScrollTop);
end;

procedure TScrollBoxTests.Shrunk_PullsThePositionIn;
begin
  var Child := AddChild(0, 0, 600, 1000);
  FBox.ScrollTop := 800;
  FBox.ScrollLeft := 300;
  Chk.AreEqual(-800, Child.Top, 'scrolled');

  Child.Height := 400;
  Chk.AreEqual(400 - FBox.ClientHeight + FBox.ScrollBars.Controller.EffectiveScrollBarWidth, FBox.ScrollTop,
    'pulled in to the end of what is left, above the other bar');
  Chk.AreEqual(-FBox.ScrollTop, Child.Top, 'and the child with it');
  Chk.AreEqual(300, FBox.ScrollLeft, 'the other way is as it was');

  Child.SetBounds(Child.Left, Child.Top, 50, 50);
  Chk.AreEqual(0, FBox.ScrollTop, 'all of it fits');
  Chk.AreEqual(0, FBox.ScrollLeft);
  Chk.AreEqual(FBox.ClientHeight, FBox.ContentHeight);
end;

procedure TScrollBoxTests.TwoBars_TheEndIsBesideThem;
begin
  var Bar := FBox.ScrollBars.Controller.EffectiveScrollBarWidth;
  var Child := AddChild(0, 0, 600, 1000);
  FBox.ScrollTop := 5000;
  FBox.ScrollLeft := 5000;
  Chk.AreEqual(FBox.ClientHeight - Bar, Round(Child.Top + Child.Height), 'its lower end');
  Chk.AreEqual(FBox.ClientWidth - Bar, Round(Child.Left + Child.Width), 'its right end');

  { one bar takes the room the other way needs }
  FBox.ScrollTop := 0;
  FBox.ScrollLeft := 0;
  Child.SetBounds(0, 0, FBox.ClientWidth, 1000);
  FBox.ScrollLeft := 5000;
  Chk.AreEqual(Bar, FBox.ScrollLeft, 'as wide as the box');
  Child.Width := FBox.ClientWidth - Bar;
  Chk.AreEqual(0, FBox.MaxScrollLeft, 'beside the bar');
  Chk.AreEqual(1000 - FBox.ClientHeight, FBox.MaxScrollTop);
end;

procedure TScrollBoxTests.Aligned_NoBarForItsWidth;
begin
  for var I := 1 to 6 do
  begin
    var Row := AddChild(0, I * 50, 50, 50);
    Row.Align := alTop;
  end;
  Application.ProcessMessages;
  Chk.IsTrue(FBox.MaxScrollTop > 0);
  Chk.AreEqual(0, FBox.MaxScrollLeft, 'the rows are as wide as what is left');
end;

procedure TScrollBoxTests.Scrolled_ChildSizedWhileScrolled;
begin
  var Upper := AddChild(0, 0, 100, 500);
  var Lower := AddChild(0, 500, 100, 500);
  FBox.ScrollTop := 200;
  Lower.Height := 700;
  Chk.AreEqual(1200, FBox.ContentHeight, 'the size does not count the scrolling twice');
  Chk.AreEqual(200, FBox.ScrollTop, 'and the place stays');
  Chk.AreEqual(-200, Upper.Top);
  Chk.AreEqual(300, Lower.Top);

  { a taller box pulls the position in too; the next measure starts from where the children are }
  FBox.ScrollTop := FBox.MaxScrollTop;
  FBox.Height := 600;
  Chk.AreEqual(600, FBox.ScrollTop);
  Chk.AreEqual(-600, Upper.Top);
  Lower.Height := 701;
  Chk.AreEqual(1201, FBox.ContentHeight);
end;

procedure TScrollBoxTests.ManyChildren_MeasuredSeldom;
const
  Many = 600;
begin
  var Children: TArray<TPanel>;
  SetLength(Children, Many);
  for var I := 0 to Many - 1 do
    Children[I] := AddChild(0, I * 20, 100, 20);
  Chk.AreEqual(Many * 20, FBox.ContentHeight);

  { moved down one by one: each is told, the children are not gone through for each }
  FBox.Measures := 0;
  for var I := 0 to Many - 1 do
    Children[I].Top := I * 25;
  Chk.AreEqual(Many * 25 - 5, FBox.ContentHeight, 'moved apart');
  Chk.IsTrue(FBox.Measures <= 2, Format('moved apart: measured %d times', [FBox.Measures]));

  FBox.Measures := 0;
  for var I := 0 to Many - 1 do
    Children[I].Top := I * 20;
  Chk.AreEqual(Many * 20, FBox.ContentHeight, 'moved together');
  Chk.IsTrue(FBox.Measures <= 2, Format('moved together: measured %d times', [FBox.Measures]));

  { with the layout held: once, at its end }
  FBox.Measures := 0;
  FBox.DisableAlign;
  for var I := Many - 1 downto 0 do
    Children[I].Top := I * 10;
  Chk.AreEqual(0, FBox.Measures, 'not while the layout is held');
  FBox.EnableAlign;
  Chk.AreEqual(1, FBox.Measures, 'once at its end');
  Chk.AreEqual((Many - 1) * 10 + 20, FBox.ContentHeight);

  { scrolling moves them all }
  FBox.Measures := 0;
  FBox.ScrollTop := 1000;
  Chk.IsTrue(FBox.Measures <= 1, Format('scrolled: measured %d times', [FBox.Measures]));
  Chk.AreEqual(-1000, Children[0].Top);
  Chk.AreEqual((Many - 1) * 10 + 20, FBox.ContentHeight);
end;

procedure TScrollBoxTests.AtRest_PaintsNoMore;
begin
  var Child := AddChild(0, 0, 100, 50);
  PaintsIn(300);
  Child.SetBounds(0, 0, 600, 900);
  var Paints := PaintsAtRest;
  Chk.AreEqual(3, FBox.ControlCount, 'the content and both bars: it was painted');
  Chk.IsTrue(Paints <= 5, Format('%d paints in a second with both bars', [Paints]));

  FBox.ScrollTop := FBox.MaxScrollTop;
  FBox.ScrollLeft := FBox.MaxScrollLeft;
  Child.Height := 500;
  Paints := PaintsAtRest;
  Chk.IsTrue(Paints <= 5, Format('%d paints in a second scrolled to the end', [Paints]));

  { as large as the view, where a bar comes and goes }
  Child.SetBounds(0, 0, FBox.ClientWidth, FBox.ClientHeight + 1);
  Paints := PaintsAtRest;
  Chk.IsTrue(Paints <= 5, Format('%d paints in a second at the edge', [Paints]));
  Child.SetBounds(0, 0, 10, 10);
  Paints := PaintsAtRest;
  Chk.IsTrue(Paints <= 5, Format('%d paints in a second without bars', [Paints]));
end;
{$ENDREGION}

{$REGION 'TPreviewScrollTests'}
procedure TPreviewScrollTests.RunBare;
const
  INPUT_TESTS =
    'Magnified_Scrolls,Magnified_KeepsTheMiddle,Reduced_IsCentred,Keys_MoveOnThePaper_AndTurnThePage,' +
    'Wheel_MovesOnThePaper_AndTurnsThePage,WholePage_TurnsAtOnce,PageWidth_LeavesTheBarItsPlace,' +
    'Buttons_ShowTheTopOfThePage,Thumbnails_FollowThePage,Slider_KeepsItsKeys,Magnified_AtRestPaintsNoMore';
begin
  if not RanOnOwnDesktop(Self, INPUT_TESTS) then
    inherited RunBare;
end;

procedure TPreviewScrollTests.SetUp;
begin
  Application.Unattended := True;
  FPreview := TPrintPreviewForm.CreateFor(TFivePages.Create, TPrintOptions.Default, TPrintPreviewPlacement.Default);
  FPreview.SetBounds(0, 0, 800, 600);
  FPreview.ReloadDoc;
  FPreview.Show;
  Application.ProcessMessages;

  for var I := 0 to FPreview.ControlCount - 1 do
    if (FPreview.Controls[I] is TScrollBox) and (FPreview.Controls[I].Align = alClient) then
      FBox := TScrollBox(FPreview.Controls[I]);
  for var I := 0 to FBox.ControlCount - 1 do
    if FBox.Controls[I] is TPreviewSheet then
      FPage := TPreviewSheet(FBox.Controls[I]);
end;

procedure TPreviewScrollTests.TearDown;
begin
  FreeAndNil(FPreview);
end;

procedure TPreviewScrollTests.Key(AKey: Word);
begin
  SendMessage(FPreview.Handle, WM_KEYDOWN, AKey, 1);
end;

{ as Windows sends it: the pointer over the page, then the wheel }
procedure TPreviewScrollTests.Wheel(ADelta: Integer; AKeys: Word);
begin
  var Screen_ := FBox.ClientToScreen(Point(FBox.ClientWidth div 2, FBox.ClientHeight div 2));
  var Inside := Screen_;
  Winapi.Windows.ScreenToClient(FPreview.Handle, Inside);
  SendMessage(FPreview.Handle, WM_MOUSEMOVE, 0, MakeLParam(Word(Inside.X), Word(Inside.Y)));
  SendMessage(FPreview.Handle, WM_MOUSEWHEEL, WPARAM(MakeLong(AKeys, Word(SmallInt(ADelta)))),
    LPARAM(MakeLong(Word(Screen_.X), Word(Screen_.Y))));
end;

procedure TPreviewScrollTests.Click(const AIcon: string);
begin
  for var I := 0 to FPreview.ToolBar.Items.Count - 1 do
    if FPreview.ToolBar.Items[I].IconName = AIcon then
    begin
      FPreview.ToolBar.Items[I].OnExecute();
      Exit;
    end;
  Fail('no button ' + AIcon);
end;

function TPreviewScrollTests.Middle: TPointF;
begin
  Result.X := (FBox.ClientWidth / 2 - FPage.Left) / FPage.Width;
  Result.Y := (FBox.ClientHeight / 2 - FPage.Top) / FPage.Height;
end;

function TPreviewScrollTests.MostTop: Integer;
begin
  Result := FBox.MaxScrollTop;
end;

function TPreviewScrollTests.MostLeft: Integer;
begin
  Result := FBox.MaxScrollLeft;
end;

procedure TPreviewScrollTests.CheckScrolledTo(ATop: Integer; const AWhat: string);
begin
  Chk.AreEqual(ATop, FBox.ScrollTop, AWhat);
end;

procedure TPreviewScrollTests.Magnified_Scrolls;
begin
  Chk.AreEqual(0, MostTop, 'the whole page fits');
  Chk.AreEqual(0, MostLeft);
  for var I := 1 to 8 do
    Click('zoom-in');
  Chk.IsTrue(FPage.Height > FBox.ClientHeight, 'larger than the view');
  Chk.IsTrue(MostTop > 0, 'down');
  Chk.IsTrue(MostLeft > 0, 'and sideways');
  Chk.IsTrue(TBoxAccess(FBox).HasVScroll and TBoxAccess(FBox).HasHScroll, 'with both bars');

  { the page and the room around it, no more: to the end, its edge is as far from the bar as at the top from the view's }
  FBox.ScrollTop := 0;
  FBox.ScrollLeft := 0;
  var Room := FPage.Top;
  Chk.IsTrue(Room > 0, 'room above the page');
  FBox.ScrollTop := MostTop;
  FBox.ScrollLeft := MostLeft;
  var Bar := TBoxAccess(FBox).ScrollBars.Controller.EffectiveScrollBarWidth;
  Chk.AreEqual(Room, FBox.ClientHeight - Bar - (FPage.Top + FPage.Height), 'the same between it and the bar below');
  Chk.AreEqual(Room, FBox.ClientWidth - Bar - (FPage.Left + FPage.Width), 'and at the right');
end;

procedure TPreviewScrollTests.Magnified_KeepsTheMiddle;
begin
  for var I := 1 to 8 do
    Click('zoom-in');
  FBox.ScrollTop := MostTop div 3;
  FBox.ScrollLeft := MostLeft div 4;
  var Before := Middle;
  Click('zoom-in');
  Chk.IsTrue(SameValue(Before.X, Middle.X, 0.01) and SameValue(Before.Y, Middle.Y, 0.01),
    Format('in: %.3f %.3f, was %.3f %.3f', [Middle.X, Middle.Y, Before.X, Before.Y]));
  Click('zoom-out');
  Click('zoom-out');
  Chk.IsTrue(SameValue(Before.X, Middle.X, 0.01) and SameValue(Before.Y, Middle.Y, 0.01),
    Format('out: %.3f %.3f, was %.3f %.3f', [Middle.X, Middle.Y, Before.X, Before.Y]));

  { Ctrl+wheel is the same }
  var Size := FPage.Height;
  Wheel(WHEEL_DELTA, MK_CONTROL);
  Chk.IsTrue(FPage.Height > Size, 'Ctrl+wheel over the page magnifies');
  Chk.IsTrue(SameValue(Before.X, Middle.X, 0.01) and SameValue(Before.Y, Middle.Y, 0.01), 'about the middle');
  Wheel(-WHEEL_DELTA, MK_CONTROL);
  Chk.IsTrue(Abs(FPage.Height - Size) <= 1, 'and back');
end;

procedure TPreviewScrollTests.Reduced_IsCentred;
begin
  for var I := 1 to 8 do
    Click('zoom-in');
  FBox.ScrollTop := MostTop;
  FBox.ScrollLeft := MostLeft;
  for var I := 1 to 12 do
    Click('zoom-out');
  Chk.AreEqual(0, FBox.ScrollTop);
  Chk.AreEqual(0, FBox.ScrollLeft);
  Chk.IsTrue(Abs((FBox.ClientWidth - FPage.Width) div 2 - FPage.Left) <= 1, 'in the middle, across');
  Chk.IsTrue(Abs((FBox.ClientHeight - FPage.Height) div 2 - FPage.Top) <= 1, 'and down');
end;

procedure TPreviewScrollTests.Keys_MoveOnThePaper_AndTurnThePage;
begin
  for var I := 1 to 6 do
    Click('zoom-in');
  FBox.ScrollTop := 0;
  Chk.IsTrue(FPreview.ActiveControl = FBox, 'the paper has the focus from the start');
  Key(VK_DOWN);
  Chk.IsTrue(FBox.ScrollTop > 0, 'Down');
  var Step := FBox.ScrollTop;
  Key(VK_UP);
  CheckScrolledTo(0, 'Up');
  Key(VK_NEXT);
  Chk.IsTrue((FBox.ScrollTop > Step) and (FBox.ScrollTop <= FBox.ClientHeight), 'PgDn: a view, no more');
  Chk.AreEqual(1, FPreview.PageNo, 'still on the paper');
  Key(VK_PRIOR);
  CheckScrolledTo(0, 'PgUp');

  { to its end first, then the next page from its top }
  var Turns := 0;
  while (FBox.ScrollTop < MostTop) and (Turns < 50) do
  begin
    Key(VK_NEXT);
    Inc(Turns);
  end;
  Chk.AreEqual(1, FPreview.PageNo, 'at the end of the paper');
  Key(VK_NEXT);
  Chk.AreEqual(2, FPreview.PageNo, 'the next page');
  CheckScrolledTo(0, 'from its top');
  Key(VK_PRIOR);
  Chk.AreEqual(1, FPreview.PageNo, 'the page before');
  CheckScrolledTo(MostTop, 'at its end');
  Key(VK_DOWN);
  Chk.AreEqual(2, FPreview.PageNo, 'Down at the end');
  Key(VK_UP);
  Chk.AreEqual(1, FPreview.PageNo, 'Up at the top');

  { a button that was clicked leaves the focus in the toolbar }
  FPreview.ToolBar.SetFocus;
  Key(VK_END);
  Chk.AreEqual(5, FPreview.PageNo, 'End');
  CheckScrolledTo(MostTop, 'the end of the last page');
  Key(VK_NEXT);
  Chk.AreEqual(5, FPreview.PageNo, 'nowhere to go');
  CheckScrolledTo(MostTop, 'and it stays');
  Key(VK_HOME);
  Chk.AreEqual(1, FPreview.PageNo, 'Home');
  CheckScrolledTo(0, 'the top of the first page');
  Key(VK_PRIOR);
  Chk.AreEqual(1, FPreview.PageNo);
  CheckScrolledTo(0, 'nowhere to go');

  Click('zoom-in');
  Click('zoom-in');
  FBox.ScrollLeft := 0;
  Key(VK_RIGHT);
  Chk.AreEqual(0, FBox.ScrollLeft, 'Right is the toolbar''s while it has the focus');
  FBox.SetFocus;
  Key(VK_RIGHT);
  Chk.IsTrue(FBox.ScrollLeft > 0, 'Right');
  Key(VK_LEFT);
  Chk.AreEqual(0, FBox.ScrollLeft, 'Left');
end;

procedure TPreviewScrollTests.Wheel_MovesOnThePaper_AndTurnsThePage;
begin
  for var I := 1 to 8 do
    Click('zoom-in');
  FBox.ScrollTop := 0;
  FBox.ScrollLeft := 0;
  Wheel(-WHEEL_DELTA);
  Chk.AreEqual(120, FBox.ScrollTop, 'a notch, as far as anywhere in the window');
  Wheel(-WHEEL_DELTA, MK_SHIFT);
  Chk.AreEqual(120, FBox.ScrollLeft, 'Shift+wheel goes sideways');
  Chk.AreEqual(120, FBox.ScrollTop);
  Wheel(WHEEL_DELTA, MK_SHIFT);
  Chk.AreEqual(0, FBox.ScrollLeft);

  FBox.ScrollTop := MostTop - 10;
  Wheel(-WHEEL_DELTA);
  Chk.AreEqual(1, FPreview.PageNo, 'to the end of the paper first');
  CheckScrolledTo(MostTop, 'the end');
  { a fine wheel: the page turns when a whole notch has come }
  Wheel(-WHEEL_DELTA div 2);
  Chk.AreEqual(1, FPreview.PageNo, 'half a notch');
  Wheel(-WHEEL_DELTA div 2);
  Chk.AreEqual(2, FPreview.PageNo, 'the other half');
  CheckScrolledTo(0, 'from its top');
  Wheel(WHEEL_DELTA);
  Chk.AreEqual(1, FPreview.PageNo, 'back');
  CheckScrolledTo(MostTop, 'to its end');
  Wheel(-WHEEL_DELTA, MK_SHIFT);
  Chk.AreEqual(1, FPreview.PageNo, 'sideways turns no page');
end;

procedure TPreviewScrollTests.WholePage_TurnsAtOnce;
begin
  Wheel(-WHEEL_DELTA);
  Chk.AreEqual(2, FPreview.PageNo, 'the wheel');
  Key(VK_NEXT);
  Chk.AreEqual(3, FPreview.PageNo, 'PgDn');
  Key(VK_PRIOR);
  Wheel(WHEEL_DELTA);
  Chk.AreEqual(1, FPreview.PageNo, 'back');
end;

procedure TPreviewScrollTests.PageWidth_LeavesTheBarItsPlace;
begin
  Click('same-width');
  Chk.IsTrue(MostTop > 0, 'longer than the view');
  Chk.AreEqual(0, MostLeft, 'and no wider');
  Chk.IsTrue(FPage.Left + FPage.Width <= FBox.ClientWidth - TBoxAccess(FBox).EffectiveScrollBarWidth,
    'the bar is beside the page, not on it');
  { it stays at the top when the window changes }
  FBox.ScrollTop := 0;
  FPreview.Width := 700;
  Application.ProcessMessages;
  CheckScrolledTo(0, 'still at the top');
  Chk.AreEqual(0, MostLeft);
end;

procedure TPreviewScrollTests.Buttons_ShowTheTopOfThePage;
begin
  for var I := 1 to 6 do
    Click('zoom-in');
  FBox.ScrollTop := MostTop;
  Click('next');
  Chk.AreEqual(2, FPreview.PageNo);
  CheckScrolledTo(0, 'next');
  FBox.ScrollTop := MostTop;
  Click('prev');
  Chk.AreEqual(1, FPreview.PageNo);
  CheckScrolledTo(0, 'and back: a button asks for the page, not for its end');
  FBox.ScrollTop := MostTop;
  FPreview.PageNo := 4;
  CheckScrolledTo(0, 'by its number');
  FBox.ScrollTop := MostTop div 2;
  var Place := FBox.ScrollTop;
  FPreview.ReloadDoc;
  CheckScrolledTo(Place, 'the same page again: where it was');
end;

procedure TPreviewScrollTests.Thumbnails_FollowThePage;
begin
  Click('sidebar');
  Application.ProcessMessages;
  var Strip: TScrollBox := nil;
  for var I := 0 to FPreview.ControlCount - 1 do
    if (FPreview.Controls[I] is TScrollBox) and (FPreview.Controls[I] <> FBox) then
      Strip := TScrollBox(FPreview.Controls[I]);
  Chk.IsTrue(Strip.MaxScrollTop > 0, 'five thumbnails are longer than the window');
  var Tall := Strip.ContentHeight;
  FPreview.PageNo := 5;
  Chk.AreEqual(Tall, Strip.ContentHeight, 'as long as before');
  Chk.IsTrue(Strip.ScrollTop > 0, 'the fifth is in sight');
  FPreview.PageNo := 4;
  Chk.AreEqual(Tall, Strip.ContentHeight, 'and while it is scrolled');
  FPreview.PageNo := 1;
  Chk.IsTrue(Strip.ScrollTop < Strip.ClientHeight div 2, 'the first again');
end;

procedure TPreviewScrollTests.Slider_KeepsItsKeys;
begin
  for var I := 1 to 6 do
    Click('zoom-in');
  FBox.ScrollTop := 0;
  var Slider := FPreview.StatusBar.Panels.Find('zoom').Zoom;
  Slider.SetFocus;
  Key(VK_END);
  Chk.AreEqual(1, FPreview.PageNo, 'End is the slider''s while it has the focus');
end;

procedure TPreviewScrollTests.Magnified_AtRestPaintsNoMore;
begin
  for var I := 1 to 8 do
    Click('zoom-in');
  PaintsIn(1000);
  var Paints := PaintsIn(1000);
  Chk.IsTrue(Paints <= 5, Format('%d paints in a second, magnified', [Paints]));
  FBox.ScrollTop := MostTop;
  FBox.ScrollLeft := MostLeft;
  PaintsIn(700);
  Paints := PaintsIn(1000);
  Chk.IsTrue(Paints <= 5, Format('%d paints in a second, at the end', [Paints]));
  Click('same-width');
  PaintsIn(1000);
  Paints := PaintsIn(1000);
  Chk.IsTrue(Paints <= 5, Format('%d paints in a second, as wide as the window', [Paints]));
end;
{$ENDREGION}

initialization
  RegisterTest(TScrollBoxTests);
  RegisterTest(TPreviewScrollTests);

end.
