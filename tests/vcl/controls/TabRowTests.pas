{ The tab row of a TTabControl as an application's document tabs: moving, shrinking, scrolling, closing from the menu,
  the add button - and the row in the window's title bar. }
unit TabRowTests;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.Types,
  Winapi.Windows,
  Winapi.Messages,
  fpcunit,
  OwnDesktop,
  testregistry,
  Vcl.Base.Forms,
  Vcl.Bar,
  Vcl.Bar.Popup,
  Vcl.Buttons,
  Vcl.Controls,
  Vcl.Edit,
  Vcl.ExtCtrls,
  Vcl.Labels,
  Vcl.StdCtrls,
  Vcl.TabStyleRenderer,
  Vcl.TabControl,
  Vcl.UIAProvider,
  Vcl.Forms;
{$ENDREGION}

type
  TTabRowTests = class(TTestCase)
  private
    FHost: TForm;
    FTabs: TTabControl;
    FLog: string;
    { the captions of the tabs that may not close }
    FRefused: string;
    FKeepsTabs: Boolean;
    FFreesControl: Boolean;
    FMenuItem: Integer;
    FMenuState: string;
    procedure Added(Sender: TObject);
    procedure Asked(Sender: TObject; ATabIndex: Integer; var AAllow: Boolean);
    procedure Closing(Sender: TObject; AIndex: Integer);
    procedure Moved(Sender: TObject; AFromIndex, AToIndex: Integer);
    procedure UseTheMenu(Sender: TObject);
    procedure Say(AGood: Boolean; const AText: string);
    procedure Same(const AExpected, AActual: string);
    procedure Fill(ACount: Integer);
    { the captions, the selected one in brackets }
    function Shown: string;
    function Element(AId: Integer): TUIAElement;
    function AddPlace: TPoint;
    { the middle of a tab, and a point in its close glyph }
    function Middle(AIndex: Integer): TPoint;
    function Glyph(AIndex: Integer): TPoint;
    procedure Mouse(AMessage: Cardinal; const AAt: TPoint; AKeys: WPARAM = 0);
    procedure Click(const AAt: TPoint);
    procedure Drag(AFrom, ATo: TPoint);
    procedure Wheel(ADelta: Integer);
    { opens the tab menu at a point of the row ((-1, -1): the menu key), and chooses the item }
    procedure ChooseFromMenu(const AAt: TPoint; AItem: Integer);
    procedure Pump(AMilliseconds: Integer);
  protected
    procedure SetUp; override;
    procedure RunBare; override;
    procedure TearDown; override;
  published
    procedure Off_IsAsBefore;
    procedure Off_MouseDoesNothingNew;
    procedure Move_SelectionFollows;
    procedure Move_TagStays;
    procedure Drag_Moves;
    procedure Drag_PassesHiddenTabs;
    procedure Drag_SmallMoveSelects;
    procedure Drag_AtEveryEdge;
    procedure Widths_ShrinkThenScroll;
    procedure Widths_MaximumCuts;
    procedure Widths_FollowTheZoom;
    procedure Scroll_SelectedIsShown;
    procedure Scroll_FollowsTheKeys;
    procedure Scroll_ButtonsAndWheel;
    procedure Scroll_HeldAtTheEndOfADrag;
    procedure Add_Button;
    procedure Close_EveryWayAsks;
    procedure Close_OthersRightAll;
    procedure Close_HandlerKeepsTabs;
    procedure Close_HandlerFreesTheControl;
    procedure Menu_States;
    procedure Menu_Key;
    procedure Automation;
    procedure Title_TakesTheRoom;
    procedure Title_EmptyPartIsCaption;
    procedure Title_NoCaptionUnderThem;
    procedure Title_OtherChildrenAsBefore;
  end;

implementation

type
  TTabAccess = class(TTabControl);

const
  MenuClose = 0;
  MenuOthers = 1;
  MenuRight = 2;
  MenuAll = 4;

{ a menu closes when another program's window comes to the front, and a key held down changes a click }
procedure TTabRowTests.RunBare;
const
  INPUT_TESTS =
    'Off_MouseDoesNothingNew,' +
    'Drag_Moves,' +
    'Drag_PassesHiddenTabs,' +
    'Drag_SmallMoveSelects,' +
    'Drag_AtEveryEdge,' +
    'Scroll_SelectedIsShown,' +
    'Scroll_FollowsTheKeys,' +
    'Scroll_ButtonsAndWheel,' +
    'Scroll_HeldAtTheEndOfADrag,' +
    'Add_Button,' +
    'Close_EveryWayAsks,' +
    'Close_OthersRightAll,' +
    'Close_HandlerKeepsTabs,' +
    'Close_HandlerFreesTheControl,' +
    'Menu_States,' +
    'Menu_Key';
begin
  if not RanOnOwnDesktop(Self, INPUT_TESTS) then
    inherited RunBare;
end;

procedure TTabRowTests.SetUp;
begin
  FHost := TForm.CreateNew(nil);
  FHost.SetBounds(0, 0, 700, 240);
  FTabs := TTabControl.Create(FHost);
  FTabs.Parent := FHost;
  FTabs.SetBounds(0, 0, 400, 100);
  FTabs.OnCloseTab := Closing;
  FTabs.OnBeforeTabClose := Asked;
  FTabs.OnTabMoved := Moved;
  FTabs.OnAddTabClick := Added;
  Fill(4);
  FTabs.TabIndex := 1;
  FLog := '';
  FHost.Show;
end;

procedure TTabRowTests.TearDown;
begin
  ReleaseCapture;
  FreeAndNil(FHost);
end;

procedure TTabRowTests.Added(Sender: TObject);
begin
  FLog := FLog + 'add ';
end;

procedure TTabRowTests.Asked(Sender: TObject; ATabIndex: Integer; var AAllow: Boolean);
begin
  FLog := FLog + 'ask ' + FTabs.Tabs[ATabIndex].Caption + ' ';
  AAllow := Pos(FTabs.Tabs[ATabIndex].Caption, FRefused) = 0;
end;

procedure TTabRowTests.Closing(Sender: TObject; AIndex: Integer);
begin
  FLog := FLog + 'close ' + FTabs.Tabs[AIndex].Caption + ' ';
  if FFreesControl then
    FreeAndNil(FTabs)
  else if not FKeepsTabs then
    FTabs.Tabs.Delete(AIndex);
end;

procedure TTabRowTests.Moved(Sender: TObject; AFromIndex, AToIndex: Integer);
begin
  FLog := FLog + Format('%d>%d ', [AFromIndex, AToIndex]);
end;

procedure TTabRowTests.UseTheMenu(Sender: TObject);
begin
  if not HasActivePopup then
    Exit;
  TTimer(Sender).Enabled := False;
  FMenuState := IntToStr(FTabs.ContextTabIndex) + ' ';
  for var I := 0 to FTabs.TabMenu.Items.Count - 1 do
    if FTabs.TabMenu.Items[I].Caption <> '-' then
      FMenuState := FMenuState + (if FTabs.TabMenu.Items[I].Enabled then '+' else '-');
  if FMenuItem >= 0 then
    FTabs.TabMenu.Items[FMenuItem].Click;
  CloseAllBarPopups;
end;

procedure TTabRowTests.Say(AGood: Boolean; const AText: string);
begin
  AssertTrue(AText, AGood);
end;

procedure TTabRowTests.Same(const AExpected, AActual: string);
begin
  AssertEquals(AExpected, AActual);
end;

procedure TTabRowTests.Fill(ACount: Integer);
begin
  FTabs.Tabs.Clear;
  for var I := 0 to ACount - 1 do
    FTabs.Tabs.Add('tab' + Chr(Ord('A') + I));
end;

function TTabRowTests.Shown: string;
begin
  Result := '';
  for var I := 0 to FTabs.Tabs.Count - 1 do
  begin
    var Name := Copy(FTabs.Tabs[I].Caption, 4, 1);
    Result := Result + (if I = FTabs.TabIndex then '[' + Name + ']' else Name);
  end;
end;

function TTabRowTests.Element(AId: Integer): TUIAElement;
begin
  for var One in TTabAccess(FTabs).UIAElements do
    if One.Id = AId then
      Exit(One);
  Result := Default(TUIAElement);
  Result.Id := -1;
end;

function TTabRowTests.AddPlace: TPoint;
begin
  Result := Point(-1, -1);
  for var One in TTabAccess(FTabs).UIAElements do
    if One.Role = urButton then
      Result := FTabs.ScreenToClient(One.Bounds.CenterPoint);
end;

function TTabRowTests.Middle(AIndex: Integer): TPoint;
begin
  Result := FTabs.TabRect(AIndex).CenterPoint;
end;

function TTabRowTests.Glyph(AIndex: Integer): TPoint;
begin
  var Place := FTabs.TabRect(AIndex);
  Result := Point(Place.Right - 13, Place.CenterPoint.Y);
end;

procedure TTabRowTests.Mouse(AMessage: Cardinal; const AAt: TPoint; AKeys: WPARAM);
begin
  { the form's window takes the messages of its controls }
  var At := FTabs.ClientToScreen(AAt);
  Winapi.Windows.ScreenToClient(FHost.Handle, At);
  SendMessage(FHost.Handle, AMessage, AKeys, MakeLParam(Word(At.X), Word(At.Y)));
end;

procedure TTabRowTests.Click(const AAt: TPoint);
begin
  Mouse(WM_LBUTTONDOWN, AAt, MK_LBUTTON);
  if Assigned(FTabs) then
    Mouse(WM_LBUTTONUP, AAt);
end;

procedure TTabRowTests.Drag(AFrom, ATo: TPoint);
begin
  Mouse(WM_LBUTTONDOWN, AFrom, MK_LBUTTON);
  for var Step := 1 to 20 do
    Mouse(WM_MOUSEMOVE, Point(AFrom.X + (ATo.X - AFrom.X) * Step div 20, AFrom.Y + (ATo.Y - AFrom.Y) * Step div 20),
      MK_LBUTTON);
  Mouse(WM_LBUTTONUP, ATo);
end;

procedure TTabRowTests.Wheel(ADelta: Integer);
begin
  SendMessage(FHost.Handle, WM_MOUSEWHEEL, WPARAM(Cardinal(Word(SmallInt(ADelta))) shl 16), 0);
end;

procedure TTabRowTests.ChooseFromMenu(const AAt: TPoint; AItem: Integer);
begin
  FMenuItem := AItem;
  FMenuState := 'none';
  var Timer := TTimer.Create(nil);
  try
    Timer.Interval := 50;
    Timer.OnTimer := UseTheMenu;
    Timer.Enabled := True;
    if AAt.X < 0 then
    begin
      FTabs.SetFocus;
      SendMessage(FHost.Handle, WM_CONTEXTMENU, FHost.Handle, LPARAM(-1));
    end
    else
    begin
      var At := FTabs.ClientToScreen(AAt);
      SendMessage(FHost.Handle, WM_CONTEXTMENU, FHost.Handle, MakeLParam(Word(At.X), Word(At.Y)));
    end;
  finally
    Timer.Free;
  end;
  Application.ProcessMessages;
end;

procedure TTabRowTests.Pump(AMilliseconds: Integer);
begin
  var Until_ := GetTickCount64 + UInt64(AMilliseconds);
  while GetTickCount64 < Until_ do
  begin
    { not the mouse: a move that Windows makes up has no button down, which ends what is held here }
    var Message: TMsg;
    while PeekMessage(Message, 0, 0, 0, PM_REMOVE) do
      if (Message.message < WM_MOUSEFIRST) or (Message.message > WM_MOUSELAST) then
        DispatchMessage(Message);
    Sleep(5);
  end;
end;

procedure TTabRowTests.Off_IsAsBefore;
begin
  var Plain := TTabControl.Create(FHost);
  Say(not (Plain.AllowTabDrag or Plain.AllowTabScroll or Plain.ShowAddButton or Plain.ShowContextMenu or
    Plain.CloseOnMiddleClick) and (Plain.TabMinWidth = 0) and (Plain.TabMaxWidth = 0), 'all off');
  Say(Plain.AddButtonEnabled and Plain.ScrollAutoRepeat and (Plain.ScrollButtonMode = tsbAuto), 'as TPageControl');

  { tabs beyond the control keep their width and place }
  FTabs.Width := 100;
  var X := 0;
  for var I := 0 to 3 do
  begin
    var Place := FTabs.TabRect(I);
    Say((Place.Left = X) and (Place.Top = 0) and (Place.Height = 28), 'place ' + IntToStr(I));
    X := Place.Right + 2;
  end;
  FTabs.TabIndex := 3;
  Say(FTabs.TabRect(0).Left = 0, 'not scrolled');
  AssertEquals(4, Length(TTabAccess(FTabs).UIAElements));
end;

procedure TTabRowTests.Off_MouseDoesNothingNew;
begin
  FTabs.ShowCloseButton := True;
  Drag(Middle(0), Middle(3));
  Same('[A]BCD', Shown);
  Mouse(WM_MBUTTONDOWN, Middle(2));
  Mouse(WM_MBUTTONUP, Middle(2));
  FTabs.Width := 100;
  Mouse(WM_MOUSEMOVE, Middle(0));
  Wheel(-120);
  Say(FTabs.TabRect(0).Left = 0, 'the wheel');
  ChooseFromMenu(Middle(0), -1);
  Same('none', FMenuState);
  Same('', FLog);
end;

procedure TTabRowTests.Move_SelectionFollows;
begin
  FTabs.MoveTab(1, 3);
  Same('ACD[B]', Shown);
  FTabs.MoveTab(0, 2);
  Same('CDA[B]', Shown);
  FTabs.MoveTab(3, 0);
  Same('[B]CDA', Shown);
  FTabs.MoveTab(3, 0);
  Same('A[B]CD', Shown);
  FTabs.MoveTab(1, 9);
  FTabs.MoveTab(-1, 0);
  FTabs.MoveTab(2, 2);
  Same('1>3 0>2 3>0 3>0 ', FLog);
end;

procedure TTabRowTests.Move_TagStays;
begin
  FTabs.Tabs[0].Tag := NativeInt(FHost);
  FTabs.MoveTab(0, 2);
  Say(TObject(FTabs.Tabs[2].Tag) = FHost, 'the object went along');
  Say(FTabs.Tabs[0].Tag = 0, 'alone');
end;

procedure TTabRowTests.Drag_Moves;
begin
  FTabs.AllowTabDrag := True;
  Drag(Middle(0), Point(Middle(2).X + 10, Middle(2).Y));
  Same('BC[A]D', Shown);
  Same('0>1 1>2 ', FLog);
  FLog := '';
  { far out of the row, at the left }
  Drag(Middle(3), Point(-40, 60));
  Same('[D]BCA', Shown);
  Same('3>2 2>1 1>0 ', FLog);
end;

procedure TTabRowTests.Drag_PassesHiddenTabs;
begin
  FTabs.AllowTabDrag := True;
  FTabs.Tabs[1].Visible := False;
  Drag(Middle(0), Point(Middle(2).X + 10, Middle(2).Y));
  Same('BC[A]D', Shown);
  Same('0>2 ', FLog);
end;

procedure TTabRowTests.Drag_SmallMoveSelects;
begin
  FTabs.AllowTabDrag := True;
  var At := Middle(2);
  Drag(At, Point(At.X + 4, At.Y));
  Same('AB[C]D', Shown);
  Same('', FLog);
end;

procedure TTabRowTests.Drag_AtEveryEdge;
begin
  FTabs.AllowTabDrag := True;
  FTabs.ShowAddButton := True;
  FTabs.SetBounds(0, 0, 200, 220);
  for var Edge in [tpTop, tpBottom, tpLeft, tpRight] do
  begin
    FTabs.TabPosition := Edge;
    Fill(3);
    FTabs.TabIndex := 0;
    FLog := '';
    var Goal := Middle(1);
    if Edge in [tpLeft, tpRight] then
      Inc(Goal.Y, 12)
    else
      Inc(Goal.X, 12);
    Drag(Middle(0), Goal);
    Same('B[A]C', Shown);
    Click(AddPlace);
    Same('0>1 add ', FLog);
  end;
end;

procedure TTabRowTests.Widths_ShrinkThenScroll;
begin
  FTabs.TabMinWidth := 60;
  FTabs.TabWidth := 120;
  Fill(3);
  Say(FTabs.TabRect(2).Width = 120, 'room for all');
  Fill(5);
  Say((FTabs.TabRect(0).Left = 0) and (FTabs.TabRect(4).Right = 400), 'the whole room, to the pixel');
  Say(Abs(FTabs.TabRect(0).Width - FTabs.TabRect(4).Width) <= 1, 'evenly');
  FTabs.AllowTabScroll := True;
  Fill(20);
  Say(FTabs.TabRect(7).Width = 60, 'the least');
  Say(FTabs.CanScrollRight and not FTabs.CanScrollLeft, 'then it scrolls');

  { by their captions: the widest gives first }
  FTabs.TabWidth := 0;
  FTabs.TabMinWidth := 30;
  Fill(3);
  var Short := FTabs.TabRect(0).Width;
  FTabs.Tabs[1].Caption := 'a very long name of a document that takes more room than the row has at all';
  Say((FTabs.TabRect(0).Width = Short) and (FTabs.TabRect(2).Right = 400), 'only the long one');
end;

procedure TTabRowTests.Widths_MaximumCuts;
begin
  FTabs.Tabs[1].Caption := 'a very long name of a document';
  FTabs.TabMaxWidth := 90;
  AssertEquals(90, FTabs.TabRect(1).Width);
  Say(FTabs.TabRect(0).Width < 90, 'a short one is not widened');
  FTabs.TabMinWidth := 80;
  AssertEquals(80, FTabs.TabRect(0).Width);
end;

procedure TTabRowTests.Widths_FollowTheZoom;
begin
  FTabs.TabMaxWidth := 80;
  FTabs.Tabs[0].Caption := 'a very long name of a document';
  FTabs.ShowAddButton := True;
  { an application zoom of 125, 150 and 200 % (Windows' own scale does not reach a control: it counts in DIPs) }
  for var Percent in [125, 150, 200] do
  begin
    TTabAccess(FTabs).ChangeScale(Percent, Round(100 * TTabAccess(FTabs).ZoomFactor), False);
    AssertEquals(80 * Percent div 100, FTabs.TabRect(0).Width);
    Click(AddPlace);
  end;
  Same('add add add ', FLog);
end;

procedure TTabRowTests.Scroll_SelectedIsShown;
begin
  FTabs.AllowTabScroll := True;
  Fill(26);
  for var Index in [25, 0, 13, 5, 20] do
  begin
    FTabs.TabIndex := Index;
    var Place := FTabs.TabRect(Index);
    Say((Place.Left >= 0) and (Place.Right <= 400), 'in view: ' + IntToStr(Index));
    AssertEquals(Index, FTabs.TabAtPos(Place.CenterPoint.X, 5));
  end;
  { narrower, and then wide enough for all }
  FTabs.Width := 200;
  Say((FTabs.TabRect(20).Left >= 0) and (FTabs.TabRect(20).Right <= 200), 'narrower');
  FTabs.Width := 5000;
  Say(FTabs.TabRect(0).Left = 0, 'no empty room at the left');
  Say(FTabs.TabAtPos(4990, 5) = -1, 'beside them');
end;

procedure TTabRowTests.Scroll_FollowsTheKeys;

  procedure Press(AKey: Word; AExpected: Integer);
  begin
    TTabAccess(FTabs).KeyDown(AKey, []);
    AssertEquals(AExpected, FTabs.TabIndex);
    Say((FTabs.TabRect(AExpected).Left >= 0) and (FTabs.TabRect(AExpected).Right <= 400), 'in view');
  end;

begin
  FTabs.AllowTabScroll := True;
  Fill(26);
  FTabs.Tabs[24].Visible := False;
  FTabs.TabIndex := 0;
  Press(VK_END, 25);
  Press(VK_LEFT, 23);
  Press(VK_HOME, 0);
  for var I := 1 to 12 do
    Press(VK_RIGHT, I);
end;

procedure TTabRowTests.Scroll_ButtonsAndWheel;
begin
  FTabs.AllowTabScroll := True;
  Fill(26);
  FTabs.TabIndex := 0;
  Say(not FTabs.CanScrollLeft and FTabs.CanScrollRight, 'at the start');
  var Next := Point(400 - 13, 14);
  var Back := Point(400 - 39, 14);
  AssertEquals(-1, FTabs.TabAtPos(Next.X, Next.Y));
  Click(Next);
  Say(FTabs.TabRect(0).Left < 0, 'on');
  AssertEquals(0, FTabs.TabIndex);
  Click(Back);
  AssertEquals(0, FTabs.TabRect(0).Left);

  { held down }
  Mouse(WM_LBUTTONDOWN, Next, MK_LBUTTON);
  var After := FTabs.TabRect(0).Left;
  Pump(700);
  Say(FTabs.TabRect(0).Left < After - 100, 'goes on: ' + IntToStr(FTabs.TabRect(0).Left));
  Mouse(WM_LBUTTONUP, Next);
  After := FTabs.TabRect(0).Left;
  Pump(200);
  AssertEquals(After, FTabs.TabRect(0).Left);

  { the wheel, over the row only }
  Mouse(WM_MOUSEMOVE, Point(50, 14));
  for var I := 1 to 60 do
    Wheel(-120);
  Say(not FTabs.CanScrollRight and FTabs.CanScrollLeft, 'the end');
  for var I := 1 to 60 do
    Wheel(120);
  AssertEquals(0, FTabs.TabRect(0).Left);
  Mouse(WM_MOUSEMOVE, Point(50, 70));
  Wheel(-120);
  AssertEquals(0, FTabs.TabRect(0).Left);

  FTabs.ScrollButtonMode := tsbNever;
  Say(FTabs.TabAtPos(Next.X, Next.Y) >= 0, 'no buttons: tabs up to the end');
  Mouse(WM_MOUSEMOVE, Point(50, 14));
  Wheel(-120);
  Say(FTabs.CanScrollLeft, 'the wheel without them');
end;

procedure TTabRowTests.Scroll_HeldAtTheEndOfADrag;
begin
  FTabs.AllowTabScroll := True;
  FTabs.AllowTabDrag := True;
  Fill(26);
  FTabs.TabIndex := 0;
  Mouse(WM_LBUTTONDOWN, Middle(0), MK_LBUTTON);
  Mouse(WM_MOUSEMOVE, Point(200, 14), MK_LBUTTON);
  Mouse(WM_MOUSEMOVE, Point(399, 14), MK_LBUTTON);
  var Reached := FTabs.TabIndex;
  Say(Reached < 15, 'not to the end at once: ' + IntToStr(Reached));
  Pump(800);
  Say(FTabs.TabIndex > Reached, 'on with the timer');
  Mouse(WM_LBUTTONUP, Point(399, 14));
  Same('tabA', FTabs.Tabs[FTabs.TabIndex].Caption);
  var Place := FTabs.TabRect(FTabs.TabIndex);
  Say((Place.Left >= 0) and (Place.Right <= 400), 'in view');
end;

procedure TTabRowTests.Add_Button;
begin
  FTabs.ShowAddButton := True;
  var Place := AddPlace;
  AssertEquals(FTabs.TabRect(3).Right + 4 + 10, Place.X);
  Click(Place);
  Same('add ', FLog);
  AssertEquals(1, FTabs.TabIndex);
  FTabs.AddButtonEnabled := False;
  Click(Place);
  Same('add ', FLog);
  FTabs.AddButtonEnabled := True;
  Fill(0);
  Say(AddPlace.X < 30, 'no tabs');
  Click(AddPlace);
  Same('add add ', FLog);
  { more tabs than room: at the end of the row }
  FTabs.AllowTabScroll := True;
  Fill(26);
  Place := AddPlace;
  Say((Place.X > 300) and (Place.X < 350), 'before the scroll buttons: ' + IntToStr(Place.X));
  AssertEquals(-1, FTabs.TabAtPos(Place.X, Place.Y));
end;

procedure TTabRowTests.Close_EveryWayAsks;
begin
  FTabs.ShowCloseButton := True;
  FTabs.CloseOnMiddleClick := True;
  FTabs.ShowContextMenu := True;
  FRefused := 'tabB';
  Click(Glyph(1));
  Mouse(WM_MBUTTONDOWN, Middle(1));
  ChooseFromMenu(Middle(1), MenuClose);
  FTabs.CloseTab(1);
  Same('A[B]CD', Shown);
  Same('ask tabB ask tabB ask tabB ask tabB ', FLog);
  FLog := '';
  FRefused := '';
  Click(Glyph(3));
  Mouse(WM_MBUTTONDOWN, Middle(2));
  ChooseFromMenu(Middle(1), MenuClose);
  Same('ask tabD close tabD ask tabC close tabC ask tabB close tabB ', FLog);
  Same('[A]', Shown);
  FTabs.Tabs[0].CanClose := False;
  Mouse(WM_MBUTTONDOWN, Middle(0));
  FTabs.CloseTab(0);
  Same('[A]', Shown);
end;

procedure TTabRowTests.Close_OthersRightAll;
begin
  Fill(6);
  FTabs.TabIndex := 1;
  FTabs.ShowContextMenu := True;
  FRefused := 'tabE';
  ChooseFromMenu(Middle(2), MenuRight);
  Same('A[B]CE', Shown);
  ChooseFromMenu(Middle(1), MenuOthers);
  Same('B[E]', Shown);
  FRefused := '';
  FLog := '';
  ChooseFromMenu(Middle(0), MenuAll);
  Same('', Shown);
  Same('ask tabE close tabE ask tabB close tabB ', FLog);
end;

procedure TTabRowTests.Close_HandlerKeepsTabs;
begin
  FKeepsTabs := True;
  FTabs.CloseOtherTabs(1);
  Same('ask tabD close tabD ask tabC close tabC ask tabA close tabA ', FLog);
  Same('A[B]CD', Shown);
end;

procedure TTabRowTests.Close_HandlerFreesTheControl;
begin
  FFreesControl := True;
  FTabs.CloseAllTabs;
  Say(FTabs = nil, 'freed');
  Same('ask tabD close tabD ', FLog);
end;

procedure TTabRowTests.Menu_States;
begin
  FTabs.ShowContextMenu := True;
  ChooseFromMenu(Middle(3), -1);
  Same('3 ++-+', FMenuState);
  FTabs.Tabs[0].CanClose := False;
  ChooseFromMenu(Middle(0), -1);
  Same('0 -+++', FMenuState);
  ChooseFromMenu(Point(390, 14), -1);
  Same('none', FMenuState);
  Same('A[B]CD', Shown);
end;

procedure TTabRowTests.Menu_Key;
begin
  FTabs.ShowContextMenu := True;
  FTabs.AllowTabScroll := True;
  Fill(26);
  FTabs.TabIndex := 20;
  for var I := 1 to 60 do
    FTabs.ScrollTabsLeft;
  Say(FTabs.TabRect(20).Left > 400, 'scrolled away');
  ChooseFromMenu(Point(-1, -1), -1);
  Same('20 ++++', FMenuState);
  Say(FTabs.TabRect(20).Right <= 400, 'brought into view');
end;

procedure TTabRowTests.Automation;
begin
  FTabs.AllowTabScroll := True;
  FTabs.ShowAddButton := True;
  Fill(26);
  FTabs.Tabs[2].Visible := False;
  FTabs.TabIndex := 0;
  Say(Element(2).Id = -1, 'a hidden tab');
  var Far := Element(25);
  Say((Far.Name = 'tabZ') and Far.Bounds.IsEmpty and not Far.Selected, 'one scrolled away');
  TTabAccess(FTabs).UIAElementSelect(25);
  Far := Element(25);
  Say(Far.Selected and not Far.Bounds.IsEmpty, 'selected, and in view');
  for var One in TTabAccess(FTabs).UIAElements do
    if One.Role = urButton then
    begin
      Say((One.Name <> '') and One.Enabled, 'the add button');
      TTabAccess(FTabs).UIAElementInvoke(One.Id);
    end;
  Same('add ', FLog);
end;

procedure TTabRowTests.Title_TakesTheRoom;
begin
  var Bar := TTitleBar.Create(FHost);
  Bar.Parent := FHost;
  Bar.Height := 40;
  FTabs.Align := alClient;
  FTabs.Parent := Bar;
  var First := if Bar.IconRect.Right > 0 then Bar.IconRect.Right + 8 else 0;
  Say(Abs(FTabs.Left - First) < 1, 'after the icon');
  AssertEquals(Round(Bar.Button(cbMinimize).Left), FTabs.Left + FTabs.Width);
  AssertEquals(40, FTabs.Height);

  { the application's controls at the right keep theirs }
  var Side := TButton.Create(FHost);
  Side.SetBounds(0, 0, 50, 26);
  Bar.AddSideControl(Side);
  AssertEquals(Side.Left, FTabs.Left + FTabs.Width);
  AssertEquals(Round(Bar.Button(cbMinimize).Left) - 6, Side.Left + Side.Width);
  FHost.Width := 500;
  AssertEquals(Side.Left, FTabs.Left + FTabs.Width);
  Side.Visible := False;
  Bar.SideControlChanged;
  AssertEquals(Round(Bar.Button(cbMinimize).Left), FTabs.Left + FTabs.Width);
  Bar.ShowIcon := False;
  AssertEquals(0, FTabs.Left);
end;

procedure TTabRowTests.Title_EmptyPartIsCaption;

  function At(const APoint: TPoint): LRESULT;
  begin
    { asked as Windows does: a screen point to the form's window }
    var Place := FTabs.ClientToScreen(APoint);
    Result := SendMessage(FHost.Handle, WM_NCHITTEST, 0, MakeLParam(Word(Place.X), Word(Place.Y)));
  end;

begin
  var Bar := TTitleBar.Create(FHost);
  Bar.Parent := FHost;
  Bar.Height := 40;
  FTabs.TabHeight := 40;
  FTabs.Align := alClient;
  FTabs.Parent := Bar;
  FTabs.ShowAddButton := True;
  Application.ProcessMessages;
  AssertEquals(HTCLIENT, At(Point(Middle(0).X, 25)));
  AssertEquals(HTCLIENT, At(AddPlace));
  AssertEquals(HTCAPTION, At(Point(FTabs.TabRect(3).Right + 60, 25)));
  AssertEquals(HTCAPTION, At(Point(FTabs.Width - 5, 25)));
  AssertEquals(HTTOP, At(Point(Middle(0).X, 0)));
  AssertEquals(HTMAXBUTTON, At(Point(FTabs.Width + Round(Bar.Button(cbMinimize).Width * 1.5), 25)));
  AssertEquals(HTCLOSE, At(Point(FTabs.Width + Round(Bar.Button(cbMinimize).Width * 2.5), 25)));
  FTabs.AllowTabScroll := True;
  Fill(26);
  FTabs.TabIndex := 20;
  AssertEquals(HTCLIENT, At(Point(FTabs.Width - 13, 25)));
  AssertEquals(HTCLIENT, At(Middle(FTabs.TabIndex)));
  FTabs.Enabled := False;
  AssertEquals(HTCAPTION, At(Middle(FTabs.TabIndex)));

  { a double click there maximizes, and the tabs take the new room }
  FTabs.Enabled := True;
  Fill(2);
  var Before := FTabs.Width;
  var Empty := FTabs.ClientToScreen(Point(FTabs.Width - 5, 25));
  SendMessage(FHost.Handle, WM_NCLBUTTONDBLCLK, HTCAPTION, MakeLParam(Word(Empty.X), Word(Empty.Y)));
  Application.ProcessMessages;
  Say(IsZoomed(FHost.Handle), 'maximized');
  Say(FTabs.Width > Before, 'wider');
  AssertEquals(HTCLIENT, At(Point(Middle(0).X, 1)));
end;

procedure TTabRowTests.Title_NoCaptionUnderThem;

  { the title bar drawn with two captions: the pixels that differ }
  function Differences: Integer;
  begin
    FHost.Caption := 'MMMMMMMMMMMMMMMMMMMMMMMM';
    var One := FHost.GetFormImage;
    FHost.Caption := 'iiii';
    var Other := FHost.GetFormImage;
    try
      Result := 0;
      for var Y := 0 to 31 do
        for var X := 0 to 399 do
          if One.Canvas.Pixels[X, Y] <> Other.Canvas.Pixels[X, Y] then
            Inc(Result);
    finally
      Other.Free;
      One.Free;
    end;
  end;

begin
  var Bar := TTitleBar.Create(FHost);
  Bar.Parent := FHost;
  Say(Differences > 50, 'the caption is drawn');
  { the margin above the tabs is the bar's own }
  FTabs.AlignWithMargins := True;
  FTabs.Margins.SetBounds(0, 20, 0, 0);
  FTabs.Align := alClient;
  FTabs.Parent := Bar;
  AssertEquals(0, Differences);
  var Name: array[0..63] of Char;
  GetWindowText(FHost.Handle, Name, Length(Name));
  Same('iiii', Name);
  FTabs.Align := alLeft;
  FTabs.Width := 100;
  Say(Differences > 50, 'the caption beside them');
end;

procedure TTabRowTests.Title_OtherChildrenAsBefore;
begin
  var Bar := TTitleBar.Create(FHost);
  Bar.Parent := FHost;
  Bar.Height := 40;
  var Text := TLabel.Create(FHost);
  Text.Parent := Bar;
  Text.SetBounds(100, 5, 50, 30);
  var Box := TEdit.Create(FHost);
  Box.Parent := Bar;
  Box.SetBounds(200, 5, 50, 30);
  AssertEquals(HTCAPTION, Bar.HitTest(110, 20));
  AssertEquals(HTCLIENT, Bar.HitTest(210, 20));
  AssertEquals(HTCAPTION, Bar.HitTest(300, 20));
  Say((Text.Left = 100) and (Box.Left = 200) and (Box.Width = 50), 'where they were put');
  Box.Enabled := False;
  AssertEquals(HTCAPTION, Bar.HitTest(210, 20));
end;

initialization
  RegisterTest(TTabRowTests);

end.
