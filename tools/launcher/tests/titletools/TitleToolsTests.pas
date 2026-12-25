/// <summary>The parts applications put into the title bar and the status bar of their main window: where they
/// stand, that they take no focus, what their menus do, and that a click opens the page it was given.</summary>
unit TitleToolsTests;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.Types,
  System.UITypes,
  System.Lang,
  Winapi.Windows,
  Winapi.Messages,
  fpcunit,
  testregistry,
  TestChk,
  Vcl.Styles,
  Vcl.Graphics,
  Vcl.Base.Controls,
  Vcl.Base.Forms,
  Vcl.Controls,
  Vcl.Forms,
  Vcl.Edit,
  Vcl.Bar,
  Vcl.StatusBar,
  Vcl.TitleBarCtrls,
  Launcher.Chip,
  Launcher.Sponsor,
  Launcher.TitleTools;
{$ENDREGION}

type
  TTitleToolsTests = class(TTestCase)
  private
    FHost: TForm;
    FBar: TTitleBar;
    FTools: TTitleTools;
    { the pages asked for: none is opened }
    FOpened: TArray<string>;
    FChosen: TArray<string>;
    FThemes: Integer;
    FSchemeBefore: TColorScheme;
    procedure LanguageChosen(Sender: TObject; const ACode: string);
    procedure ThemeChosen(Sender: TObject);
    function NewTools: TTitleTools;
    procedure ClickOn(AControl: TControl);
    function HitAt(AControl: TControl; ADX: Integer): LRESULT;
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure TitleBar_ButtonsStandBeforeMinimize;
    procedure TitleBar_OnlyWhatIsAskedFor;
    procedure TitleBar_CaptionEndsBeforeThem;
    procedure TitleBar_TooNarrow_TheyLeaveAndComeBack;
    procedure TitleBar_ChipAtTheLeft;
    procedure CaptionBar_ChipBeforeTools_WhicheverIsFirst;
    procedure Buttons_TakeNoFocus;
    procedure Buttons_TakeTheMouse_TheRestMovesTheWindow;
    procedure Language_MenuAndChoice;
    procedure Language_WindowsItem;
    procedure Theme_ChoiceSetsTheScheme;
    procedure Texts_FollowTheLanguage;
    procedure SponsorButton_OpensThePage;
    procedure SponsorPanel_AtTheRightEnd;
    procedure SponsorPanel_ClickOpensThePage;
    procedure SponsorPanel_OneOnly_KeepsItsPlace;
    procedure Sponsor_NoPageNoBrowser;
  end;

implementation

const
  Page = 'https://example.invalid/sponsors/someone';

procedure Pump(AMilliseconds: Cardinal = 150);
begin
  var Until_ := GetTickCount64 + AMilliseconds;
  var Message := Default(TMsg);
  while GetTickCount64 < Until_ do
    if PeekMessage(Message, 0, 0, 0, PM_REMOVE) then
    begin
      TranslateMessage(Message);
      DispatchMessage(Message);
    end
    else
      Sleep(1);
end;

procedure TTitleToolsTests.SetUp;
begin
  Application.Unattended := True;
  FSchemeBefore := Application.ColorScheme;
  ChangeLanguage('ko');
  FOpened := nil;
  FChosen := nil;
  FThemes := 0;
  OpenUrlProc :=
    procedure(const AUrl: string)
    begin
      FOpened := FOpened + [AUrl];
    end;
  FHost := TForm.CreateNew(nil);
  FHost.SetBounds(0, 0, 900, 300);
  FHost.Caption := 'A window whose caption is long enough to reach the buttons of the bar and go on under them';
  FBar := TTitleBar.Create(FHost);
  FBar.Parent := FHost;
  FTools := NewTools;
end;

procedure TTitleToolsTests.TearDown;
begin
  FreeAndNil(FHost);
  OpenUrlProc := nil;
  Application.ColorScheme := FSchemeBefore;
  ChangeLanguage('ko');
end;

function TTitleToolsTests.NewTools: TTitleTools;
begin
  Result := TTitleTools.Create(FHost);
  Result.AddLanguage('ko', '한국어');
  Result.AddLanguage('en', 'English');
  Result.SponsorUrl := Page;
  Result.OnLanguageChange := LanguageChosen;
  Result.OnThemeChange := ThemeChosen;
end;

procedure TTitleToolsTests.LanguageChosen(Sender: TObject; const ACode: string);
begin
  FChosen := FChosen + [ACode];
end;

procedure TTitleToolsTests.ThemeChosen(Sender: TObject);
begin
  Inc(FThemes);
end;

{ the mouse's messages to the window, as it gets them: no input of the user's }
procedure TTitleToolsTests.ClickOn(AControl: TControl);
begin
  var Spot := AControl.ClientToScreen(Point(Round(AControl.Width) div 2, Round(AControl.Height) div 2));
  ScreenToClient(FHost.Handle, Spot);
  var Place := LPARAM(Word(Spot.X)) or (LPARAM(Word(Spot.Y)) shl 16);
  SendMessage(FHost.Handle, WM_MOUSEMOVE, 0, Place);
  SendMessage(FHost.Handle, WM_LBUTTONDOWN, MK_LBUTTON, Place);
  SendMessage(FHost.Handle, WM_LBUTTONUP, 0, Place);
  Pump(50);
end;

{ what the window answers at the middle of a control's height, ADX from its left }
function TTitleToolsTests.HitAt(AControl: TControl; ADX: Integer): LRESULT;
begin
  var Spot := AControl.ClientToScreen(Point(ADX, Round(AControl.Height) div 2));
  Result := SendMessage(FHost.Handle, WM_NCHITTEST, 0, LPARAM(Word(Spot.X)) or (LPARAM(Word(Spot.Y)) shl 16));
end;

function RightOf(AControl: TControl): Single;
begin
  Result := AControl.Left + AControl.Width;
end;

procedure TTitleToolsTests.TitleBar_ButtonsStandBeforeMinimize;
begin
  FTools.PlaceOn(FBar);
  FHost.Show;
  Pump;
  Chk.IsTrue(FTools.Parent = FBar, 'on the bar');
  Chk.IsTrue(FTools.Width > 0, 'as wide as its buttons');
  Chk.IsTrue(RightOf(FTools) <= FBar.Button(cbMinimize).Left, Format('before the minimize button: %d, %d',
    [Round(RightOf(FTools)), Round(FBar.Button(cbMinimize).Left)]));
  Chk.IsTrue(FBar.Button(cbMinimize).Left - RightOf(FTools) < 16, 'and next to it');
  Chk.IsTrue((FTools.Top >= 0) and (FTools.Top + FTools.Height <= FBar.Height), 'inside the bar''s height');
  { the sponsors' link, the language, the theme }
  Chk.IsTrue(FTools.SponsorButton.Visible and FTools.LanguageButton.Visible and FTools.ThemeButton.Visible, 'all three');
  Chk.IsTrue(RightOf(FTools.SponsorButton) <= FTools.LanguageButton.Left, 'the link before the language');
  Chk.IsTrue(RightOf(FTools.LanguageButton) <= FTools.ThemeButton.Left, 'the language before the theme');
  Chk.IsTrue(Abs(RightOf(FTools.ThemeButton) - FTools.Width) < 1, 'the theme at the end');

  { the bar keeps them there }
  FHost.SetBounds(0, 0, 700, 300);
  Pump;
  Chk.IsTrue(Abs(FBar.Button(cbMinimize).Left - RightOf(FTools) - 6) < 1, 'follows the bar''s width');
end;

procedure TTitleToolsTests.TitleBar_OnlyWhatIsAskedFor;
begin
  var Tools := TTitleTools.Create(FHost);
  Tools.PlaceOn(FBar);
  Chk.IsFalse(Tools.LanguageButton.Visible, 'no language without languages');
  Chk.IsFalse(Tools.SponsorButton.Visible, 'no link without a page');
  Chk.IsTrue(Tools.ThemeButton.Visible, 'the theme');
  Chk.IsTrue(Abs(Tools.Width - Tools.ThemeButton.Width) < 1, 'as wide as the one button');
  var One := Tools.Width;

  Tools.AddLanguage('ko', '한국어');
  Chk.IsTrue(Tools.LanguageButton.Visible and (Tools.Width > One), 'the language once there is one');
  Tools.ShowTheme := False;
  Chk.IsTrue(Abs(Tools.Width - Tools.LanguageButton.Width) < 1, 'without the theme');
  Tools.ClearLanguages;
  Chk.IsTrue(Tools.Width < 1, 'nothing left');
  Tools.SponsorUrl := Page;
  Chk.IsTrue(Tools.SponsorButton.Visible and (Tools.Width > 20), 'the link alone');
  Chk.IsTrue(Abs(FBar.Button(cbMinimize).Left - RightOf(Tools) - 6) < 1, 'placed anew by the bar');
end;

procedure TTitleToolsTests.TitleBar_CaptionEndsBeforeThem;
begin
  Chk.IsTrue(Abs(FBar.ContentRight - FBar.Button(cbMinimize).Left) < 1, 'without them: before the window''s buttons');
  FTools.PlaceOn(FBar);
  Chk.IsTrue(FBar.ContentRight <= FTools.Left, Format('the caption ends before them: %d, %d', [Round(FBar.ContentRight),
    Round(FTools.Left)]));
  Chk.IsTrue(FTools.Left - FBar.ContentRight < 1, 'and not earlier');

  { one that is not shown takes no room }
  FTools.Visible := False;
  Chk.IsTrue(Abs(FBar.ContentRight - FBar.Button(cbMinimize).Left) < 1, 'hidden: the room is the caption''s again');
  FTools.Visible := True;
  Chk.IsTrue(FBar.ContentRight <= FTools.Left, 'shown again');

  { a dialog's bar has the close button alone }
  FBar.Button(cbMinimize).Visible := False;
  FBar.Button(cbMaximize).Visible := False;
  Chk.IsTrue(RightOf(FTools) <= FBar.Button(cbClose).Left, 'before the button that is there');
end;

procedure TTitleToolsTests.TitleBar_TooNarrow_TheyLeaveAndComeBack;
begin
  FTools.PlaceOn(FBar);
  var Wide := FTools.Width;
  FHost.SetBounds(0, 0, 220, 300);
  Pump;
  Chk.IsTrue(FBar.Width < 300, Format('a narrow bar: %d', [Round(FBar.Width)]));
  Chk.IsTrue(RightOf(FTools) < 0, Format('outside a bar of %d', [Round(FBar.Width)]));
  Chk.IsTrue(Abs(FBar.ContentRight - FBar.Button(cbMinimize).Left) < 1, 'the caption has the room');
  FHost.SetBounds(0, 0, 900, 300);
  Pump;
  Chk.IsTrue(FTools.Left > 0, 'back');
  Chk.IsTrue(Abs(FTools.Width - Wide) < 1, 'at its size');
end;

procedure TTitleToolsTests.TitleBar_ChipAtTheLeft;
begin
  var Chip := TProgramChip.Create(FHost);
  FTools.PlaceOn(FBar);
  Chip.PlaceOn(FBar);
  Chip.ShowText('Test v1.2.3');
  Chk.IsTrue(RightOf(Chip) < FTools.Left, Format('the chip at the left, the buttons at the right: %d, %d',
    [Round(RightOf(Chip)), Round(FTools.Left)]));
  Chk.IsTrue(Chip.Left < 60, 'at the start of the bar');
  Chk.IsTrue(RightOf(FTools) <= FBar.Button(cbMinimize).Left, 'the buttons before minimize');
end;

procedure TTitleToolsTests.CaptionBar_ChipBeforeTools_WhicheverIsFirst;
begin
  for var ChipFirst in [False, True] do
  begin
    var Host := TForm.CreateNew(nil);
    try
      Host.SetBounds(0, 0, 900, 300);
      var Bar := TCaptionBar.Create(Host);
      Bar.Parent := Host;
      Bar.Align := alTop;
      Bar.Height := 32;
      var Chip := TProgramChip.Create(Host);
      var Tools := TTitleTools.Create(Host);
      Tools.AddLanguage('ko', '한국어');
      Tools.SponsorUrl := Page;
      if ChipFirst then
        Chip.PlaceOn(Bar);
      Tools.PlaceOn(Bar);
      if not ChipFirst then
        Chip.PlaceOn(Bar);
      Chip.ShowText('Test v1.2.3');
      Host.Show;
      Pump;
      var Order := if ChipFirst then 'chip first' else 'tools first';
      Chk.IsTrue((Chip.Parent = Bar) and (Tools.Parent = Bar), Order + ': both on the bar');
      Chk.IsTrue(Chip.Left > 0, Order + ': the chip is on the bar');
      Chk.IsTrue(RightOf(Chip) <= Tools.Left, Format('%s: the chip before the buttons: %d, %d', [Order, Round(RightOf(Chip)),
        Round(Tools.Left)]));
      Chk.IsTrue(RightOf(Tools) <= Bar.ContentRight + Tools.Width + Chip.Width + 40, Order + ': at the right group');
      Chk.IsTrue(Bar.ContentRight <= Chip.Left, Order + ': the title and the menu end before both');
      Chk.IsTrue(RightOf(Tools) <= Bar.BtnMinimize.Left, Order + ': before the minimize button');
    finally
      Host.Free;
    end;
  end;
end;

procedure TTitleToolsTests.Buttons_TakeNoFocus;
begin
  var Edit := TEdit.Create(FHost);
  Edit.Parent := FHost;
  Edit.SetBounds(20, 80, 200, 28);
  FTools.PlaceOn(FBar);
  FHost.Show;
  Pump;
  Edit.SetFocus;
  Pump(50);
  Chk.IsFalse(FTools.TabStop, 'the part');
  Chk.IsFalse(FTools.SponsorButton.TabStop, 'the link');
  Chk.IsFalse(FTools.LanguageButton.TabStop, 'the language');
  Chk.IsFalse(FTools.ThemeButton.TabStop, 'the theme');

  var Before := FHost.FocusedControl;
  ClickOn(FTools.SponsorButton);
  Chk.AreEqual(1, Length(FOpened), 'the click arrived');
  Chk.IsTrue(FHost.FocusedControl = Before, 'the focus is where it was');
  Chk.IsFalse(FTools.SponsorButton.Focused or FTools.LanguageButton.Focused or FTools.ThemeButton.Focused or
    FTools.Focused, 'none of them has it');
end;

procedure TTitleToolsTests.Buttons_TakeTheMouse_TheRestMovesTheWindow;
begin
  FTools.PlaceOn(FBar);
  FHost.Show;
  { the part asks the window when it is painted }
  Pump(400);
  Chk.AreEqual(HTCLIENT, Integer(HitAt(FTools.SponsorButton, 5)), 'the link');
  Chk.AreEqual(HTCLIENT, Integer(HitAt(FTools.LanguageButton, 5)), 'the language');
  Chk.AreEqual(HTCLIENT, Integer(HitAt(FTools.ThemeButton, 5)), 'the theme');
  Chk.AreEqual(HTCAPTION, Integer(HitAt(FTools, -20)), 'before them the bar moves the window');
  Chk.AreEqual(HTCAPTION, Integer(HitAt(FTools, Round(FTools.Width) + 2)), 'and after them');
  Chk.AreEqual(HTMINBUTTON, Integer(HitAt(FTools, Round(FTools.Width) + 20)), 'the minimize button is the window''s');

  FTools.Visible := False;
  Chk.AreEqual(HTCAPTION, Integer(HitAt(FTools.ThemeButton, 5)), 'hidden: the bar');
end;

procedure TTitleToolsTests.Language_MenuAndChoice;
begin
  FTools.Language := 'ko';
  Chk.AreEqual(0, Length(FChosen), 'setting it is no choice');
  var Menu := FTools.LanguageMenu;
  Chk.AreEqual(4, Menu.Items.Count, 'Windows, a line, two languages');
  Chk.AreEqual('Windows 설정에 따름', Menu.Items[0].Caption, 'the first');
  Chk.IsTrue(Menu.Items[1].IsSeparator, 'a line');
  Chk.AreEqual('한국어', Menu.Items[2].Caption, 'each in itself');
  Chk.AreEqual('English', Menu.Items[3].Caption, 'each in itself');
  Chk.IsTrue(Menu.Items[2].Checked and not Menu.Items[0].Checked and not Menu.Items[3].Checked, 'the one of now');

  Menu.Items[3].ClickHandler()(Menu.Items[3]);
  Chk.AreEqual(1, Length(FChosen), 'one event');
  Chk.AreEqual('en', FChosen[0], 'with its code');
  Chk.AreEqual('en', FTools.Language, 'kept');
  Menu := FTools.LanguageMenu;
  Chk.IsTrue(Menu.Items[3].Checked and not Menu.Items[2].Checked, 'checked the next time');

  { each item its own code }
  Menu.Items[2].ClickHandler()(Menu.Items[2]);
  Chk.AreEqual('ko', FChosen[1], 'the other');
end;

procedure TTitleToolsTests.Language_WindowsItem;
begin
  FTools.Language := '';
  var Menu := FTools.LanguageMenu;
  Chk.IsTrue(Menu.Items[0].Checked and not Menu.Items[2].Checked and not Menu.Items[3].Checked, 'that of Windows');

  FTools.Language := 'en';
  Menu := FTools.LanguageMenu;
  Menu.Items[0].ClickHandler()(Menu.Items[0]);
  Chk.AreEqual(1, Length(FChosen), 'one event');
  Chk.AreEqual('', FChosen[0], 'an empty code: the application asks Windows');
  Chk.AreEqual('', FTools.Language, 'kept');
  Chk.IsTrue(FTools.LanguageMenu.Items[0].Checked, 'checked the next time');
end;

procedure TTitleToolsTests.Theme_ChoiceSetsTheScheme;
begin
  Application.ColorScheme := csLight;
  var Menu := FTools.ThemeMenu;
  Chk.AreEqual(4, Menu.Items.Count, 'Windows, a line, light, dark');
  Chk.AreEqual('Windows 설정에 따름', Menu.Items[0].Caption, 'the first');
  Chk.AreEqual('밝게', Menu.Items[2].Caption);
  Chk.AreEqual('어둡게', Menu.Items[3].Caption);
  Chk.IsTrue(Menu.Items[2].Checked and not Menu.Items[3].Checked and not Menu.Items[0].Checked, 'light now');

  Menu.Items[3].ClickHandler()(Menu.Items[3]);
  Chk.IsTrue(Application.ColorScheme = csDark, 'the application''s scheme');
  Chk.AreEqual(1, FThemes, 'one event, after it');
  Chk.AreEqual('theme-dark', FTools.ThemeButton.IconName, 'the button shows it');
  Chk.IsTrue(FTools.ThemeMenu.Items[3].Checked, 'checked the next time');

  FTools.ChooseTheme(csLight);
  Chk.IsTrue(Application.ColorScheme = csLight, 'light again');
  Chk.AreEqual('theme-light', FTools.ThemeButton.IconName);
  Chk.AreEqual(2, FThemes);

  Menu := FTools.ThemeMenu;
  Menu.Items[0].ClickHandler()(Menu.Items[0]);
  Chk.IsTrue(Application.ColorScheme = csSystem, 'as Windows has it');
  Chk.AreEqual(if DarkScheme then 'theme-dark' else 'theme-light', FTools.ThemeButton.IconName, 'what the window has');

  { chosen elsewhere (the application's options) }
  FTools.PlaceOn(FBar);
  FHost.Show;
  Pump;
  Application.ColorScheme := csDark;
  Pump;
  Chk.AreEqual('theme-dark', FTools.ThemeButton.IconName, 'follows the application');
  Chk.AreEqual(3, FThemes, 'that is no choice of the menu');
end;

procedure TTitleToolsTests.Texts_FollowTheLanguage;
begin
  FTools.PlaceOn(FBar);
  Chk.AreEqual('언어', FTools.LanguageButton.Hint);
  Chk.AreEqual('테마', FTools.ThemeButton.Hint);
  Chk.AreEqual('후원', FTools.SponsorButton.Caption);
  Chk.Contains(FTools.SponsorButton.Hint, 'GitHub Sponsors 를 엽니다');
  var Korean := FTools.Width;

  ChangeLanguage('en');
  Chk.AreEqual('Language', FTools.LanguageButton.Hint);
  Chk.AreEqual('Theme', FTools.ThemeButton.Hint);
  Chk.AreEqual('Sponsor', FTools.SponsorButton.Caption);
  Chk.Contains(FTools.SponsorButton.Hint, 'opens GitHub Sponsors');
  Chk.IsTrue(FTools.Width > Korean, 'as wide as the longer word');
  Chk.IsTrue(Abs(FBar.Button(cbMinimize).Left - RightOf(FTools) - 6) < 1, 'and placed anew');
  Chk.AreEqual('As in Windows', FTools.LanguageMenu.Items[0].Caption);
  Chk.AreEqual('Dark', FTools.ThemeMenu.Items[3].Caption);
  { the languages are not translated }
  Chk.AreEqual('한국어', FTools.LanguageMenu.Items[2].Caption);
end;

procedure TTitleToolsTests.SponsorButton_OpensThePage;
begin
  FTools.PlaceOn(FBar);
  FHost.Show;
  Pump;
  ClickOn(FTools.SponsorButton);
  Chk.AreEqual(1, Length(FOpened), 'one page');
  Chk.AreEqual(Page, FOpened[0], 'the application''s');
  Chk.AreEqual(Page, FTools.SponsorUrl);
end;

procedure TTitleToolsTests.SponsorPanel_AtTheRightEnd;
begin
  var Status := TStatusBar.Create(FHost);
  Status.Parent := FHost;
  Status.Align := alBottom;
  Status.Panels.Add('message').AutoWidth := True;
  var Count := Status.Panels.Add('count');
  Count.PanelAlign := spaRight;
  Count.Text := '12';

  var Panel := AddSponsorPanel(Status, Page);
  Chk.AreEqual(3, Status.Panels.Count, 'one more');
  Chk.IsTrue(Panel = Status.Panels[2], 'the last');
  Chk.AreEqual('sponsor', Panel.Name);
  Chk.IsTrue(Panel.PanelAlign = spaRight, 'at the right');
  Chk.AreEqual('heart', Panel.IconName);
  Chk.IsTrue(Panel.IconColor = TColor($00A261DB), 'the heart #db61a2');
  Chk.IsTrue(Panel.FontColor = clNone, 'the word in the colour of the bar');
  Chk.IsTrue(Panel.HotFontColor = TColor($00A261DB), 'and in the heart''s under the mouse');
  Chk.AreEqual('후원', Panel.Text);
  Chk.AreEqual('이 프로그램이 도움이 되었다면 후원으로 응원해 주세요 — GitHub Sponsors 를 엽니다', Panel.Hint);

  ChangeLanguage('en');
  Chk.AreEqual('Sponsor', Panel.Text);
  Chk.AreEqual('If this program helps you, consider sponsoring it — opens GitHub Sponsors', Panel.Hint);
end;

procedure TTitleToolsTests.SponsorPanel_ClickOpensThePage;
begin
  var Status := TStatusBar.Create(FHost);
  Status.Parent := FHost;
  Status.Align := alBottom;
  var Panel := AddSponsorPanel(Status, Page);
  Panel.InvokeClick;
  Chk.AreEqual(1, Length(FOpened), 'one page');
  Chk.AreEqual(Page, FOpened[0], 'the application''s');

  { in the window, by the mouse's messages }
  FHost.Show;
  Pump(300);
  var Spot := Status.ClientToScreen(Point(Round(Status.Width) - 40, Round(Status.Height) div 2));
  ScreenToClient(FHost.Handle, Spot);
  var Place := LPARAM(Word(Spot.X)) or (LPARAM(Word(Spot.Y)) shl 16);
  SendMessage(FHost.Handle, WM_MOUSEMOVE, 0, Place);
  SendMessage(FHost.Handle, WM_LBUTTONDOWN, MK_LBUTTON, Place);
  SendMessage(FHost.Handle, WM_LBUTTONUP, 0, Place);
  Pump(50);
  Chk.AreEqual(2, Length(FOpened), 'the click on the panel');
  Chk.AreEqual(Page, FOpened[1]);
end;

procedure TTitleToolsTests.SponsorPanel_OneOnly_KeepsItsPlace;
begin
  var Status := TStatusBar.Create(FHost);
  Status.Parent := FHost;
  Status.Align := alBottom;
  { the form has it where the application wants it }
  var Own := Status.Panels.Add('sponsor');
  Own.PanelAlign := spaRight;
  Status.Panels.Add('home').PanelAlign := spaRight;

  var Panel := AddSponsorPanel(Status, Page);
  Chk.IsTrue(Panel = Own, 'the one that is there');
  Chk.AreEqual(2, Status.Panels.Count, 'no second one');
  Chk.AreEqual(0, Panel.Index, 'where it was');
  Chk.AreEqual('후원', Panel.Text);

  Panel := AddSponsorPanel(Status, Page + '/other');
  Chk.AreEqual(2, Status.Panels.Count, 'asked twice: still one');
  Panel.InvokeClick;
  Chk.AreEqual(1, Length(FOpened), 'one page a click');
  Chk.AreEqual(Page + '/other', FOpened[0], 'the last address given');

  { taken away by the application: the language changes without it }
  Status.Panels.Delete(Panel.Index);
  ChangeLanguage('en');
  Chk.AreEqual(1, Status.Panels.Count);
end;

procedure TTitleToolsTests.Sponsor_NoPageNoBrowser;
begin
  OpenUrl('');
  Chk.AreEqual(0, Length(FOpened), 'nothing to open');
  var Button := TSponsorButton.Create(FHost);
  Button.Parent := FHost;
  Button.Click;
  Chk.AreEqual(0, Length(FOpened), 'a link without a page');
  Button.Url := Page;
  Button.Click;
  Chk.AreEqual(1, Length(FOpened), 'with one');
end;

initialization
  RegisterTest(TTitleToolsTests);

end.
