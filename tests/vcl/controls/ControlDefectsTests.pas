/// <summary>
///   Defects of the controls found in the Delphi edition of these units (SC) that were here as well, and what came
///   over with them: the odd or even pages of a print job, a workbench panel stacked below another.
/// </summary>
unit ControlDefectsTests;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.Types,
  System.UITypes,
  System.Math,
  Winapi.Windows,
  Winapi.Messages,
  fpcunit,
  testregistry,
  TestChk,
  OwnDesktop,
  Vcl.Graphics,
  Vcl.Base.Controls,
  Vcl.WinControls,
  Vcl.WinForms,
  Vcl.Controls,
  Vcl.Forms,
  Vcl.Printers,
  Vcl.Panel,
  Vcl.Edit,
  Vcl.Memo,
  Vcl.TextEditor,
  Vcl.TextEditor.Lines,
  Vcl.Buttons,
  Vcl.DialogFooter,
  Vcl.InlineDialog,
  Vcl.AnimTypes,
  Vcl.AnimEngine,
  Vcl.Menus,
  Vcl.Timers,
  Vcl.Bar,
  Vcl.Bar.Popup,
  Vcl.Styles,
  Vcl.Themes,
  Vcl.Workbench;
{$ENDREGION}

type
  TControlDefectsTests = class(TTestCase)
  private
    FCanRun: Boolean;
    FClicks: Integer;
    FAsks, FTurns: Integer;
    FOpened: TCustomForm;
    FPopupsSeen: Integer;
    FPopupPreviewsKeys: Boolean;
    FSearch: TEdit;
    FSearchStep: Integer;
    FSearchSeen: string;
    procedure SearchInThePopup(ASender: TObject);
    procedure RunMenuWithSearch(AFirstStep: Integer);
  protected
    procedure RunBare; override;
  private
    procedure RunUpdate(ASender: TObject);
    procedure Clicked(ASender: TObject);
    procedure AskedToClose(ASender: TObject; var ACanClose: Boolean);
    procedure CloseTheForm(ASender: TObject);
    procedure FooterCloses(AButton: TDialogButton);
    procedure FooterFrees(AButton: TDialogButton);
    function  NewWorkbench(AHost: TForm): TWorkbench;
    procedure LookAtThePopup(ASender: TObject);
    procedure CheckBackdrop(AOverAPanel: Boolean);
  published
    procedure Footer_CaptionWidenedKeepsTheMarginAndOneWidth;
    procedure Footer_CloseEndsAWindowShown;
    procedure Footer_HandlerThatCloses_AsksOnce;
    procedure Footer_HandlerThatFreesTheForm;
    procedure Styles_NoSheetGivesTheCornersBack;
    procedure MenuPopup_ClosesWithItsForm;
    procedure InlineDialog_MadeInCodeStartsHiddenWithoutItsName;
    procedure InlineDialog_BackdropIsTheDimmedHost;
    procedure InlineDialog_LeavesTheCaptionBar;
    procedure InlineDialog_EnterIsItsOwn;
    procedure Button_DisabledTakesNoEnter;
    procedure Footer_TheButtonNamedDefaultTakesEnter;
    procedure Shortcut_ReachesASubmenuLeftAllDisabled;
    procedure Shortcut_WhenAnotherHookCutsOursOff;
    procedure MenuPopup_LeavesTheKeysOfAHostedInput;
    procedure MenuPopup_TypingInAHostedInput;
    procedure MenuPopup_InputMethodKeysOfAHostedInput;
    procedure MenuPopup_KeysAreTheMenusUntilTheInputIsPressed;
    procedure Memo_TheLastWordStaysOnItsRow;
    procedure EditorLines_ABareListLoadsAStream;
    procedure Editor_WithoutARuleSetHasNoBlackBox;
    procedure Animation_FinishWhileACallbackCancels;
    procedure Animation_ProgressThatIsNoNumber;
    procedure Print_OddOrEvenPages;
    procedure Workbench_StackedPanelBelowNotAsATab;
    procedure Workbench_StackedPanelTheSavedLayoutDoesNotKnow;
  end;

implementation

{ LUMI_CONTROLS_SHOTS: a folder for pictures of what the tests put on the screen }
procedure Shoot(AForm: TForm; const AName: string);
begin
  var Folder := GetEnvironmentVariable('LUMI_CONTROLS_SHOTS');
  if Folder <> '' then
    AForm.SaveScreenshot(IncludeTrailingPathDelimiter(Folder) + AName + '.bmp');
end;

procedure Pump;
begin
  for var I := 1 to 5 do
  begin
    Application.ProcessMessages;
    Sleep(5);
  end;
end;

{ the texts are set after the footer was made: a widened button went over the right margin, and each had its own width }
{ keys, menus and focus: whoever sits at the keyboard would have a hand in them }
procedure TControlDefectsTests.RunBare;
const
  INPUT_TESTS =
    'MenuPopup_ClosesWithItsForm,' +
    'MenuPopup_TypingInAHostedInput,' +
    'MenuPopup_KeysAreTheMenusUntilTheInputIsPressed,' +
    'MenuPopup_InputMethodKeysOfAHostedInput,' +
    'MenuPopup_LeavesTheKeysOfAHostedInput,' +
    'Shortcut_WhenAnotherHookCutsOursOff,' +
    'InlineDialog_EnterIsItsOwn,' +
    'Footer_TheButtonNamedDefaultTakesEnter,' +
    'Button_DisabledTakesNoEnter';
begin
  if not RanOnOwnDesktop(Self, INPUT_TESTS) then
    inherited RunBare;
end;

procedure TControlDefectsTests.Footer_CaptionWidenedKeepsTheMarginAndOneWidth;
begin
  var Host := TForm.CreateNew(nil);
  try
    Host.SetBounds(-4000, 100, 540, 200);
    var Footer := TDialogFooter.Create(Host, [dbOK, dbClose]);
    Footer.SideMargin := 16;
    Host.Show;
    Pump;
    Footer.BtnOK.Caption := '계속 실행';
    Footer.BtnClose.Caption := '프로그램을 종료하고 이 창을 모두 닫기';
    Pump;
    Chk.IsTrue(Footer.BtnClose.Width > 180, Format('it did widen (%d)', [Footer.BtnClose.Width]));
    Chk.AreEqual(MulDiv(16, Footer.CurrentPPI, 96), Footer.ClientWidth - Footer.BtnClose.BoundsRect.Right, 'the right margin');
    Chk.AreEqual(Footer.BtnClose.Width, Footer.BtnOK.Width, 'one width');
    Chk.IsTrue(Footer.BtnOK.BoundsRect.Right < Footer.BtnClose.Left, 'side by side');
  finally
    Host.Free;
  end;
end;

{ a dialog opened by Show (find and replace): its Close button and Esc did nothing }
procedure TControlDefectsTests.Footer_CloseEndsAWindowShown;
begin
  var Host := TDialog.CreateNew(nil);
  try
    Host.SetBounds(-4000, 100, 540, 200);
    var Footer := TDialogFooter.Create(Host, [dbClose]);
    Host.Show;
    Pump;
    Footer.BtnClose.Click;
    Pump;
    Chk.IsFalse(Host.Visible, 'the button');
    Host.Show;
    Pump;
    Host.DialogKey(VK_ESCAPE);
    Pump;
    Chk.IsFalse(Host.Visible, 'Esc');
  finally
    Host.Free;
  end;
end;

procedure TControlDefectsTests.AskedToClose(ASender: TObject; var ACanClose: Boolean);
begin
  Inc(FAsks);
  ACanClose := FCanRun;
end;

{ OnClick closes the window itself, as programs did before the footer learned to: whether OnCloseQuery refuses, or
  OnClose frees the form a little later, it is asked once }
procedure TControlDefectsTests.Footer_HandlerThatCloses_AsksOnce;
begin
  for FCanRun in [False, True] do
  begin
    FAsks := 0;
    var Host := TDialog.CreateNew(nil);
    Host.SetBounds(-4000, 100, 540, 200);
    Host.OnCloseQuery := AskedToClose;
    var Footer := TDialogFooter.Create(Host, [dbOK, dbCancel]);
    FOpened := Host;
    Footer.OnClick := FooterCloses;
    Host.Show;
    Pump;
    Footer.BtnCancel.Click;
    Pump;
    Chk.AreEqual(1, FAsks, if FCanRun then 'it closes' else 'it is refused');
    if not FCanRun then
    begin
      Host.DialogKey(VK_ESCAPE);
      Pump;
      Chk.AreEqual(2, FAsks, 'Esc, asked again');
    end;
    Host.Free;
  end;
end;

procedure TControlDefectsTests.Footer_HandlerThatFreesTheForm;
begin
  var Host := TDialog.CreateNew(nil);
  Host.SetBounds(-4000, 100, 540, 200);
  var Footer := TDialogFooter.Create(Host, [dbCancel]);
  FOpened := Host;
  Footer.OnClick := FooterFrees;
  Host.Show;
  Pump;
  Host.DialogKey(VK_ESCAPE);
  Pump;
  Chk.IsNull(FOpened, 'the handler ran');
end;

procedure TControlDefectsTests.FooterCloses(AButton: TDialogButton);
begin
  FOpened.Close;
end;

procedure TControlDefectsTests.FooterFrees(AButton: TDialogButton);
begin
  FreeAndNil(FOpened);
end;

{ a sheet's --sc-radius-* stayed in the theme after the sheet was gone }
procedure TControlDefectsTests.Styles_NoSheetGivesTheCornersBack;
begin
  var Before := ThemeMetric('radius.md', 0);
  SetAppStyleText(':root { --sc-radius-md: 11px; --sc-radius-lg: 13px; }', 'test.css');
  try
    Chk.AreEqual(11, ThemeMetric('radius.md', 0), 'the sheet''s');
  finally
    SetAppStyleText('', 'test.css');
  end;
  Chk.AreEqual(Before, ThemeMetric('radius.md', 0), 'the theme''s own again');
end;

procedure TControlDefectsTests.CloseTheForm(ASender: TObject);
begin
  Inc(FTurns);
  if FTurns = 2 then
    FOpened.Close
  else if (FTurns = 15) and HasActivePopup then
  begin
    FPopupsSeen := -1;
    CloseAllBarPopups;
  end;
end;

{ a menu stayed on the screen, and its loop went on, when a timer closed the form it belongs to }
procedure TControlDefectsTests.MenuPopup_ClosesWithItsForm;
begin
  FOpened := TForm.CreateNew(nil);
  var Steps := TTimer.Create(nil);
  try
    var Menu := TPopupMenu.Create(FOpened);
    (Menu.Items.Add as TMenuItem).Caption := 'Item';
    FOpened.SetBounds(-4000, 40, 300, 200);
    FOpened.Show;
    SetActiveWindow(FOpened.Handle);
    Pump;
    FPopupsSeen := 0;
    FTurns := 0;
    Steps.Interval := 50;
    Steps.OnTimer := CloseTheForm;
    Steps.Enabled := True;
    Menu.Popup(60, 60);
    Chk.IsFalse(FOpened.Visible, 'the form is closed');
    Chk.AreEqual(0, FPopupsSeen, 'the menu went with it');
  finally
    Steps.Free;
    FreeAndNil(FOpened);
  end;
end;

procedure TControlDefectsTests.InlineDialog_MadeInCodeStartsHiddenWithoutItsName;
begin
  var Host := TForm.CreateNew(nil);
  try
    var Dialog := TInlineDialog.Create(Host);
    Dialog.Name := 'AskDialog';
    Dialog.Parent := Host;
    Chk.IsFalse(Dialog.Visible, 'not seen before it is opened');
    Chk.AreEqual('', Dialog.Caption, 'its name is no title');
  finally
    Host.Free;
  end;
end;

{ what covers the host is its picture, darkened - not an empty plate }
procedure TControlDefectsTests.InlineDialog_BackdropIsTheDimmedHost;
begin
  CheckBackdrop(False);
  CheckBackdrop(True);
end;

procedure TControlDefectsTests.CheckBackdrop(AOverAPanel: Boolean);
begin
  var Host := TForm.CreateNew(nil);
  try
    Host.Position := poDesigned;
    Host.SetBounds(40, 40, 400, 300);
    var Around: TWinControl := Host;
    if AOverAPanel then
    begin
      Around := TPanel.Create(Host);
      Around.Parent := Host;
      Around.SetBounds(20, 20, 340, 220);
    end;

    var Red := TPanel.Create(Host);
    Red.Parent := Around;
    Red.Color := clRed;
    Red.SetBounds(10, 10, 120, 120);
    var Dialog := TInlineDialog.Create(Host);
    Dialog.Parent := Around;
    Dialog.SetBounds(0, 0, 60, 40);
    Host.Show;
    Pump;
    Dialog.Open;
    Pump;

    Shoot(Host, Format('inline-dialog-%d', [Ord(AOverAPanel)]));
    var Shot := TBitmap.Create;
    try
      Shot.PixelFormat := pf32bit;
      Shot.SetSize(Host.ClientWidth, Host.ClientHeight);
      { black until Windows has put the window's first frame together }
      var Seen: TColor := 0;
      for var I := 1 to 40 do
      begin
        PrintWindow(Host.Handle, Shot.Canvas.Handle, 3);
        Seen := ColorToRGB(Shot.Canvas.Pixels[60, 60]);
        if Seen <> 0 then
          Break;
        Application.ProcessMessages;
        Sleep(50);
      end;
      Chk.IsTrue((GetRValue(Seen) > 60) and (GetRValue(Seen) < 230) and (GetGValue(Seen) < 40) and (GetBValue(Seen) < 40),
        Format('panel %d: dark red, not %d,%d,%d', [Ord(AOverAPanel), GetRValue(Seen), GetGValue(Seen), GetBValue(Seen)]));
    finally
      Shot.Free;
    end;

    Dialog.Close;
    Pump;
  finally
    Host.Free;
  end;
end;

{ the caption bar of a borderless form was covered and disabled: the window could not be moved while a dialog was open }
procedure TControlDefectsTests.InlineDialog_LeavesTheCaptionBar;
begin
  var Host := TFramelessForm.CreateNew(nil);
  try
    Host.SetBounds(-4000, 100, 500, 300);
    var Behind := TButton.Create(Host);
    Behind.Parent := Host;
    Behind.SetBounds(10, 100, 80, 28);
    var Dialog := TInlineDialog.Create(Host);
    Dialog.Parent := Host;
    Dialog.SetBounds(0, 0, 100, 60);
    Host.Show;
    Pump;
    Dialog.Open;
    Chk.IsTrue(Host.CaptionBar.Enabled, 'the caption bar');
    Chk.IsFalse(Behind.Enabled, 'what the dialog covers');
    var Bar := Host.CaptionBar.BoundsRect.Bottom;
    Chk.IsTrue(Bar > 10, 'there is one');
    Chk.IsTrue(Abs(Dialog.Top + Dialog.Height div 2 - (Bar + Host.ClientHeight) div 2) <= 1, 'in the middle of the rest');
    Dialog.Close;
    Pump;
    Chk.IsTrue(Behind.Enabled, 'given back');
  finally
    Host.Free;
  end;
end;

{ Enter in the dialog's input pressed the default button of the screen beside it }
procedure TControlDefectsTests.InlineDialog_EnterIsItsOwn;
begin
  var Host := TForm.CreateNew(nil);
  try
    Host.SetBounds(-4000, 100, 600, 400);
    var Outside := TButton.Create(Host);
    Outside.Parent := Host;
    Outside.SetBounds(400, 10, 100, 28);
    Outside.Default := True;
    Outside.OnClick := Clicked;
    var Screen := TPanel.Create(Host);
    Screen.Parent := Host;
    Screen.SetBounds(0, 50, 380, 300);
    var Dialog := TInlineDialog.Create(Host);
    Dialog.Parent := Screen;
    Dialog.SetBounds(0, 0, 240, 140);
    var Input := TEdit.Create(Host);
    Input.Parent := Dialog;
    var OK := TButton.Create(Host);
    OK.Parent := Dialog;
    OK.SetBounds(10, 100, 80, 28);
    OK.Default := True;
    OK.ModalResult := mrOk;
    Host.Show;
    Pump;

    var Answer: TModalResult := mrNone;
    Dialog.Open(
      procedure(AResult: TModalResult)
      begin
        Answer := AResult;
      end);
    Host.ActiveControl := Input;
    SendMessage(Host.Handle, WM_KEYDOWN, VK_RETURN, 0);
    Pump;
    Chk.AreEqual(0, FClicks, 'the default button outside');
    Chk.AreEqual(mrOk, Answer, 'the default button of the dialog');
  finally
    Host.Free;
  end;
end;

{ the footer's default is Cancel until the dialog names another }
procedure TControlDefectsTests.Footer_TheButtonNamedDefaultTakesEnter;
begin
  var Host := TForm.CreateNew(nil);
  try
    Host.SetBounds(-4000, 100, 540, 200);
    var Input := TEdit.Create(Host);
    Input.Parent := Host;
    var Footer := TDialogFooter.Create(Host, [dbOK, dbCancel]);
    Footer.BtnOK.ModalResult := mrNone;
    Footer.BtnOK.OnClick := Clicked;
    Chk.IsTrue(Footer.BtnCancel.Default, 'the safe one at first');
    Footer.BtnOK.Default := True;
    Chk.IsFalse(Footer.BtnCancel.Default, 'one default only');
    Host.Show;
    Host.ActiveControl := Input;
    Pump;
    SendMessage(Host.Handle, WM_KEYDOWN, VK_RETURN, 0);
    Chk.AreEqual(1, FClicks, 'Enter is OK');
  finally
    Host.Free;
  end;
end;

procedure TControlDefectsTests.Button_DisabledTakesNoEnter;
begin
  var Host := TForm.CreateNew(nil);
  try
    Host.SetBounds(-4000, 100, 400, 200);
    var Input := TEdit.Create(Host);
    Input.Parent := Host;
    var Around := TPanel.Create(Host);
    Around.Parent := Host;
    Around.SetBounds(0, 60, 200, 60);
    var OK := TButton.Create(Host);
    OK.Parent := Around;
    OK.Default := True;
    OK.OnClick := Clicked;
    Host.Show;
    Host.ActiveControl := Input;
    Pump;
    SendMessage(Host.Handle, WM_KEYDOWN, VK_RETURN, 0);
    Chk.AreEqual(1, FClicks, 'the default button');
    Around.Enabled := False;
    SendMessage(Host.Handle, WM_KEYDOWN, VK_RETURN, 0);
    Chk.AreEqual(1, FClicks, 'not in a disabled panel');
  finally
    Host.Free;
  end;
end;

procedure TControlDefectsTests.RunUpdate(ASender: TObject);
begin
  (ASender as TMenuItem).Enabled := FCanRun;
end;

procedure TControlDefectsTests.Clicked(ASender: TObject);
begin
  Inc(FClicks);
end;

{ a menu whose items were all disabled when it was last open: F5 did not come to one that can run now }
procedure TControlDefectsTests.Shortcut_ReachesASubmenuLeftAllDisabled;
begin
  var Host := TForm.CreateNew(nil);
  try
    Host.SetBounds(-4000, 100, 400, 200);
    var Bar := TMenuBar.Create(Host);
    Bar.Parent := Host;
    var Top := Bar.Items.Add as TMenuItem;
    var Tools := Top.Items.Add as TMenuItem;
    var Run := Tools.Items.Add as TMenuItem;
    Run.Caption := 'Run';
    Run.OnClick := Clicked;
    Run.Shortcut := 'F5';
    Run.Enabled := False;
    Run.OnUpdate := RunUpdate;
    Host.Show;
    Pump;
    Chk.IsFalse(Tools.Enabled, 'nothing in it can run');

    FCanRun := True;
    Chk.IsTrue(TMenuKeys.FindShortcutItem(Host, Host.Handle, TextToShortCut('F5')) = Run, 'it can now');
    FCanRun := False;
    Chk.IsTrue(TMenuKeys.FindShortcutItem(Host, Host.Handle, TextToShortCut('F5')) = nil, 'now it cannot');
    FCanRun := True;
    Tools.Enabled := False;
    Chk.IsTrue(TMenuKeys.FindShortcutItem(Host, Host.Handle, TextToShortCut('F5')) = nil, 'the menu itself is off');
  finally
    Host.Free;
  end;
end;

{ a hook that does not pass the message on (screen capture overlays have one) }
function SelfishHook(ACode: Integer; AWParam: WPARAM; ALParam: LPARAM): LRESULT; stdcall;
begin
  Result := 0;
end;

procedure TControlDefectsTests.Shortcut_WhenAnotherHookCutsOursOff;
begin
  var Host := TForm.CreateNew(nil);
  try
    Host.SetBounds(-4000, 100, 400, 200);
    var Bar := TMenuBar.Create(Host);
    Bar.Parent := Host;
    var Top := Bar.Items.Add as TMenuItem;
    var Run := Top.Items.Add as TMenuItem;
    Run.OnClick := Clicked;
    Run.Shortcut := 'F5';
    Host.Show;
    SetActiveWindow(Host.Handle);
    Winapi.Windows.SetFocus(Host.Handle);
    Pump;

    PostMessage(Host.Handle, WM_KEYDOWN, VK_F5, 0);
    PostMessage(Host.Handle, WM_KEYUP, VK_F5, 0);
    Pump;
    Chk.AreEqual(1, FClicks, 'by our hook, once');

    var Selfish := SetWindowsHookEx(WH_GETMESSAGE, @SelfishHook, 0, GetCurrentThreadId);
    try
      PostMessage(Host.Handle, WM_KEYDOWN, VK_F5, 0);
      PostMessage(Host.Handle, WM_KEYUP, VK_F5, 0);
      Pump;
    finally
      UnhookWindowsHookEx(Selfish);
    end;
    Chk.AreEqual(2, FClicks, 'without it');

    PostMessage(Host.Handle, WM_KEYDOWN, VK_F5, 0);
    PostMessage(Host.Handle, WM_KEYUP, VK_F5, 0);
    Pump;
    Chk.AreEqual(3, FClicks, 'and by our hook again');
  finally
    Host.Free;
  end;
end;

procedure TControlDefectsTests.LookAtThePopup(ASender: TObject);
begin
  if not HasActivePopup then
    Exit;

  var Window := WindowFromPoint(ActivePopupScreenRect.CenterPoint);
  if FindControl(Window) is TCustomWinForm then
  begin
    Inc(FPopupsSeen);
    FPopupPreviewsKeys := FPopupPreviewsKeys or TCustomWinForm(FindControl(Window)).KeyPreview;
  end;

  CloseAllBarPopups;
end;

{ KeyPreview gave the popup every key of an input on it first: a letter ran the item with that mnemonic }
procedure TControlDefectsTests.MenuPopup_LeavesTheKeysOfAHostedInput;
begin
  var Host := TForm.CreateNew(nil);
  try
    var Menu := TPopupMenu.Create(Host);
    (Menu.Items.Add as TMenuItem).Caption := 'Item';
    Host.SetBounds(-4000, 40, 300, 200);
    Host.Show;
    Pump;
    var Look := TTimer.Create(Host);
    Look.Interval := 100;
    Look.OnTimer := LookAtThePopup;
    Look.Enabled := True;
    Menu.Popup(60, 60);
    Chk.IsTrue(FPopupsSeen > 0, 'the popup was there');
    Chk.IsFalse(FPopupPreviewsKeys);
  finally
    Host.Free;
  end;
end;

{ a key as the keyboard sends it: to the window that has the focus now }
procedure PostKey(AKey: Word; AOnlyItsScanCode: Boolean = False);
begin
  var Scan := LPARAM(MapVirtualKey(AKey, 0)) shl 16 or 1;
  var Sent: Word := if AOnlyItsScanCode then VK_PROCESSKEY else AKey;
  PostMessage(Winapi.Windows.GetFocus, WM_KEYDOWN, Sent, Scan);
  PostMessage(Winapi.Windows.GetFocus, WM_KEYUP, AKey, Scan or LPARAM($C0000000));
end;

{ one step a tick, from within the menu's own message loop; each notes the text and whether the menu is open }
procedure TControlDefectsTests.SearchInThePopup(ASender: TObject);
begin
  if not HasActivePopup then
    Exit;

  FSearchSeen := FSearchSeen + FSearch.Text + '|';
  Inc(FSearchStep);
  case FSearchStep of
    1:
      begin
        { a press in the middle of the input, to the window that draws it }
        var Window := Vcl.Base.Controls.TControl(FSearch).WindowControl;
        var Origin := FSearch.ClientToScreen(Point(FSearch.Width div 2, FSearch.Height div 2));
        Winapi.Windows.ScreenToClient(Window.Handle, Origin);
        PostMessage(Window.Handle, WM_LBUTTONDOWN, MK_LBUTTON, MakeLParam(Word(Origin.X), Word(Origin.Y)));
        PostMessage(Window.Handle, WM_LBUTTONUP, 0, MakeLParam(Word(Origin.X), Word(Origin.Y)));
      end;
    2:
      begin
        PostKey(Ord('R'));
        PostKey(Ord('O'));
      end;
    3:
      begin
        PostKey(VK_HOME);
        PostKey(Ord('O'));
      end;
    4:
      begin
        PostKey(VK_RIGHT);
        PostKey(VK_BACK);
      end;
    5:
      begin
        PostKey(VK_END);
        PostKey(VK_LEFT);
        PostKey(Ord('N'));
      end;
    6:
      PostKey(VK_TAB);
    7:
      PostKey(VK_ESCAPE);
    { without a press: the letter is the menu's }
    31:
      PostKey(Ord('R'));
    { an input method on: the key is its own, the scan code tells which it was }
    41:
      FSearch.SetFocus;
    42:
      begin
        PostKey(Ord('R'), True);
        PostKey(VK_ESCAPE, True);
      end;
    43:
      ;
  else
    begin
      FSearchSeen := FSearchSeen + 'open';
      CloseAllBarPopups;
    end;
  end;
end;

procedure TControlDefectsTests.RunMenuWithSearch(AFirstStep: Integer);
begin
  var Host := TForm.CreateNew(nil);
  try
    FSearch := TEdit.Create(Host);
    FSearch.TextHint := 'find';
    var Menu := TPopupMenu.Create(Host);
    Menu.AddControl(FSearch);
    var Run := Menu.Items.Add as TMenuItem;
    Run.Caption := '&Run';
    Run.OnClick := Clicked;
    var Open := Menu.Items.Add as TMenuItem;
    Open.Caption := '&Open';
    Open.OnClick := Clicked;
    Host.SetBounds(-4000, 40, 300, 200);
    Host.Show;
    SetActiveWindow(Host.Handle);
    Winapi.Windows.SetFocus(Host.Handle);
    Pump;

    FSearchStep := AFirstStep;
    var Steps := TTimer.Create(Host);
    Steps.Interval := 80;
    Steps.OnTimer := SearchInThePopup;
    Steps.Enabled := True;
    Menu.Popup(60, 60);
    Steps.Enabled := False;
    Pump;
    Chk.IsTrue(Winapi.Windows.GetFocus = Host.Handle, 'the keyboard is the opener''s again');
  finally
    Host.Free;
  end;
end;

{ letters typed in a search box on a menu ran the item with that mnemonic, arrows and Home moved the highlight: the
  box has no window of its own, so the menu did not see that it had the focus }
procedure TControlDefectsTests.MenuPopup_TypingInAHostedInput;
begin
  RunMenuWithSearch(0);
  Chk.AreEqual(0, FClicks, 'no item ran: ' + FSearchSeen);
  { before the press, after it, then after each step's keys: typed; Home; Right and Backspace; End and Left; Tab.
    Esc closed the menu, so there is no 'open' }
  Chk.AreEqual('||ro|oro|oo|ono|ono|', FSearchSeen);
end;

procedure TControlDefectsTests.MenuPopup_InputMethodKeysOfAHostedInput;
begin
  RunMenuWithSearch(40);
  Chk.AreEqual(0, FClicks, 'no item ran');
  Chk.AreEqual('||||open', FSearchSeen, 'Esc that ends a composition does not close the menu');
end;

procedure TControlDefectsTests.MenuPopup_KeysAreTheMenusUntilTheInputIsPressed;
begin
  RunMenuWithSearch(30);
  Chk.AreEqual(1, FClicks, 'the item with that letter');
  Chk.AreEqual('|', FSearchSeen);
end;

type
  TMemoRows = class(TMemo);

{ a text that fits in the row was cut at its last space, and its last word went to a row of its own }
procedure TControlDefectsTests.Memo_TheLastWordStaysOnItsRow;
begin
  var Host := TForm.CreateNew(nil);
  try
    Host.SetBounds(-4000, 100, 700, 300);
    var Memo := TMemo.Create(Host);
    Memo.Parent := Host;
    Memo.SetBounds(0, 0, 200, 200);
    Memo.WordWrap := True;
    Memo.Text := 'one two three four five six seven eight nine ten eleven twelve last';
    Host.Show;
    Pump;
    var Rows := TMemoRows(Memo);
    Chk.IsTrue(Rows.RowCount > 1, 'it wraps');
    for var I := 0 to Rows.RowCount - 2 do
      Chk.IsTrue(Rows.RowText(I).EndsWith(' '), 'between words: ' + Rows.RowText(I));
    Chk.IsTrue(Rows.RowText(Rows.RowCount - 1).Contains(' '), 'the last word is not alone: ' + Rows.RowText(Rows.RowCount - 1));
  finally
    Host.Free;
  end;
end;

{ a rule whose colour the theme does not name was given an empty one: black behind the first line's text }
procedure TControlDefectsTests.Editor_WithoutARuleSetHasNoBlackBox;
begin
  var Host := TForm.CreateNew(nil);
  try
    var Editor := Vcl.TextEditor.TTextEditor.Create(Host);
    Editor.Parent := Host;
    Editor.Highlighter.UpdateAttributes;
    Chk.IsFalse(Editor.Highlighter.MainRules.Attribute.Background = clBlack);
  finally
    Host.Free;
  end;
end;

{ the cancelled tracks were freed under the loop that finishes them }
procedure TControlDefectsTests.Animation_FinishWhileACallbackCancels;
begin
  var Reduced := Vcl.Base.Controls.ReduceMotion;
  Vcl.Base.Controls.ReduceMotion := False;
  var Target := TComponent.Create(nil);
  try
    if TAnimEngine.ReducedMotion then
      Exit;
    var Log := '';
    var Second: TAnimHandle := 0;
    TAnimEngine.Start(Target, 5000, ekLinear,
      procedure(AProgress: Single)
      begin
        if AProgress >= 1 then
        begin
          Log := Log + 'end ';
          TAnimEngine.Cancel(Second);
        end;
      end,
      procedure
      begin
        Log := Log + 'done ';
      end);
    Second := TAnimEngine.Start(Target, 5000, ekLinear,
      procedure(AProgress: Single)
      begin
        if AProgress >= 1 then
          Log := Log + 'second ';
      end);
    TAnimEngine.FinishFor(Target);
    Chk.AreEqual('end done ', Log, 'the first to its end, the second was cancelled');
    Chk.IsFalse(TAnimEngine.IsAnimating(Target));
  finally
    Target.Free;
    Vcl.Base.Controls.ReduceMotion := Reduced;
  end;
end;

procedure TControlDefectsTests.Animation_ProgressThatIsNoNumber;
begin
  Chk.AreEqual(10, LerpInt(10, 20, NaN));
  Chk.AreEqual(15, LerpInt(10, 20, 0.5));
  Chk.AreEqual(10, LerpByte(10, 20, NaN));
  Chk.AreEqual(20, LerpByte(10, 20, 1));
end;

function Joined(const APages: TArray<Integer>): string;
begin
  Result := '';
  for var Page in APages do
    Result := Result + IntToStr(Page);
end;

procedure TControlDefectsTests.Print_OddOrEvenPages;
begin
  var Options := TPrintOptions.Default;
  Chk.AreEqual('12345', Joined(TPrintJob.PageSequence(5, Options)), 'all, as before');
  Options.PageSet := psOdd;
  Chk.AreEqual('135', Joined(TPrintJob.PageSequence(5, Options)), 'odd');
  Options.PageSet := psEven;
  Options.FromPage := 2;
  Options.ToPage := 5;
  Chk.AreEqual('24', Joined(TPrintJob.PageSequence(5, Options)), 'the even ones of a range');
  Options.Copies := 2;
  Options.Collate := True;
  Chk.AreEqual('2424', Joined(TPrintJob.PageSequence(5, Options)), 'collated');
  Options.Collate := False;
  Chk.AreEqual('2244', Joined(TPrintJob.PageSequence(5, Options)), 'page by page');
  Options.PageSet := psOdd;
  Options.FromPage := 2;
  Options.ToPage := 2;
  Chk.AreEqual('', Joined(TPrintJob.PageSequence(5, Options)), 'none');
end;

function TControlDefectsTests.NewWorkbench(AHost: TForm): TWorkbench;
begin
  AHost.SetBounds(-4000, 100, 900, 600);
  Result := TWorkbench.Create(AHost);
  Result.Parent := AHost;
  Result.Align := alClient;
  Result.SettingsSection := 'test-control-defects';
  Result.AddPanel('first', 'First', '', waLeft);
  Result.AddPanel('tab', 'Tab', '', waLeft);
end;

procedure TControlDefectsTests.Workbench_StackedPanelBelowNotAsATab;
begin
  var Host := TForm.CreateNew(nil);
  try
    var Bench := NewWorkbench(Host);
    Bench.AddPanel('below', 'Below', '', waLeft).Stacked := True;
    Host.Show;
    Bench.ResetLayout;
    Pump;
    Shoot(Host, 'stacked');
    Chk.IsTrue(Bench.IsPanelShown('first'), 'the first one');
    Chk.IsFalse(Bench.IsPanelShown('tab'), 'a tab is behind it');
    Chk.IsTrue(Bench.IsPanelShown('below'), 'the stacked one is seen with it');
    var Upper := Bench.FindPanel('first').DockPanel.ClientToScreen(Point(0, 0));
    var Lower := Bench.FindPanel('below').DockPanel.ClientToScreen(Point(0, 0));
    Chk.IsTrue(Lower.Y > Upper.Y + 50, Format('below: %d, %d', [Upper.Y, Lower.Y]));
    Chk.AreEqual(Upper.X, Lower.X, 'in the same area');
  finally
    Host.Free;
  end;
end;

procedure TControlDefectsTests.Workbench_StackedPanelTheSavedLayoutDoesNotKnow;
begin
  var Host := TForm.CreateNew(nil);
  try
    var Bench := NewWorkbench(Host);
    Host.Show;
    Bench.ResetLayout;
    Bench.SaveLayout;
    Bench.AddPanel('below', 'Below', '', waLeft).Stacked := True;
    Bench.LoadLayout;
    Pump;
    Chk.IsTrue(Bench.IsPanelShown('first'));
    Chk.IsTrue(Bench.IsPanelShown('below'), 'below here too');
  finally
    Host.Free;
  end;
end;

{ lines made without an editor have the read buffer set too: without one the load never ended }
procedure TControlDefectsTests.EditorLines_ABareListLoadsAStream;
begin
  var Lines := TTextEditorLines.Create(nil);
  var Stream := TStringStream.Create('one'#13#10'two', System.SysUtils.TEncoding.UTF8);
  try
    Chk.IsTrue(Lines.BufferSize > 0, 'a buffer of its own');
    Lines.BufferSize := 0;
    Chk.IsTrue(Lines.BufferSize > 0, 'none given: the default');
    Lines.LoadFromStream(Stream);
    Chk.AreEqual(2, Lines.Count);
    Chk.AreEqual('two', Lines[1]);
  finally
    Stream.Free;
    Lines.Free;
  end;
end;

initialization
  RegisterTest(TControlDefectsTests);

end.
