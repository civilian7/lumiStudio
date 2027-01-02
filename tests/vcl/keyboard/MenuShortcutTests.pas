{ A menu that is open while a shortcut of Windows or of another program is pressed, such as the screen capture's
  (Win+Shift+S): the letter is not an item's access key, and the menu stays to be captured. }
unit MenuShortcutTests;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  Winapi.Windows,
  Winapi.Messages,
  testregistry,
  TestChk,
  KeyTestCase,
  Vcl.WinControls,
  Vcl.Controls,
  Vcl.Bar.Popup,
  Vcl.Menus,
  Vcl.Timers,
  Vcl.Edit;
{$ENDREGION}

type
  TMenuShortcutTests = class(TKeyTestCase)
  private
    FMenu: TPopupMenu;
    FTimer: TTimer;
    FKey, FHeld: Word;
    FBeat, FSaved: Integer;
    FStayed: Boolean;
    procedure Beat(Sender: TObject);
    { opens a menu with an item whose access key is S, presses AKey with AHeld (0: nothing) down, then Esc }
    procedure PressInMenu(AKey, AHeld: Word);
  published
    procedure Letter_ChoosesTheItem;
    procedure LetterWithCtrl_LeavesTheMenu;
    procedure LetterWithWin_LeavesTheMenu;
    procedure ArrowWithWin_LeavesTheMenu;
    procedure CaptureWindow_CoversTheScreen;
  end;

implementation

procedure TMenuShortcutTests.Beat(Sender: TObject);
begin
  Inc(FBeat);
  case FBeat of
    2:
      begin
        if FHeld <> 0 then
          HoldKey(FHeld, True);
        PostMessage(GetFocus, WM_KEYDOWN, FKey, 1);
      end;
    5:
      begin
        FStayed := HasActivePopup and not Assigned(ActivePopupHotItem);
        if FHeld <> 0 then
          HoldKey(FHeld, False);
      end;
    7: CloseAllBarPopups;
  end;
end;

procedure TMenuShortcutTests.PressInMenu(AKey, AHeld: Word);
begin
  var Field := TEdit.Create(Form);
  Place(Field, 0);
  Form.Show;
  { the keys have to reach this thread's queue: the menu leaves the focus where it was }
  Winapi.Windows.SetFocus(Form.Handle);
  Field.SetFocus;
  AssertTrue('the form has the keys', GetFocus <> 0);
  Pump;
  FKey := AKey;
  FHeld := AHeld;
  FMenu := TPopupMenu.Create(Form);
  FMenu.AddItem('Open(&O)', procedure(ASender: TObject) begin end);
  FMenu.AddItem('Save(&S)', procedure(ASender: TObject) begin Inc(FSaved); end);
  FTimer := TTimer.Create(Form);
  FTimer.Interval := 30;
  FTimer.OnTimer := Beat;
  FTimer.Enabled := True;
  FMenu.Popup(50, 50);
  FTimer.Enabled := False;
  Pump;
end;

procedure TMenuShortcutTests.Letter_ChoosesTheItem;
begin
  PressInMenu(Ord('S'), 0);
  Chk.AreEqual(1, FSaved);
  AssertFalse('the menu closed', FStayed);
end;

procedure TMenuShortcutTests.LetterWithCtrl_LeavesTheMenu;
begin
  PressInMenu(Ord('S'), VK_CONTROL);
  Chk.AreEqual(0, FSaved);
  AssertTrue('the menu stays', FStayed);
end;

procedure TMenuShortcutTests.LetterWithWin_LeavesTheMenu;
begin
  PressInMenu(Ord('S'), VK_LWIN);
  Chk.AreEqual(0, FSaved);
  AssertTrue('the menu stays', FStayed);
end;

procedure TMenuShortcutTests.ArrowWithWin_LeavesTheMenu;
begin
  PressInMenu(VK_DOWN, VK_LWIN);
  AssertTrue('nothing is highlighted', FStayed);
end;

procedure TMenuShortcutTests.CaptureWindow_CoversTheScreen;
begin
  { (not shown: its place and style decide) }
  var Wide := GetSystemMetrics(SM_CXSCREEN);
  var High := GetSystemMetrics(SM_CYSCREEN);
  var Cover := CreateWindowEx(WS_EX_TOPMOST or WS_EX_TOOLWINDOW, 'STATIC', nil, WS_POPUP, 0, 0, Wide, High, 0, 0, HInstance, nil);
  var Small := CreateWindowEx(WS_EX_TOPMOST or WS_EX_TOOLWINDOW, 'STATIC', nil, WS_POPUP, 0, 0, Wide div 2, High, 0, 0, HInstance, nil);
  var Plain := CreateWindowEx(0, 'STATIC', nil, WS_POPUP, 0, 0, Wide, High, 0, 0, HInstance, nil);
  try
    AssertTrue('over everything', CoversTheScreen(Cover));
    AssertFalse('half of the screen', CoversTheScreen(Small));
    AssertFalse('a program''s full screen window', CoversTheScreen(Plain));
    AssertFalse('no window', CoversTheScreen(0));
  finally
    DestroyWindow(Cover);
    DestroyWindow(Small);
    DestroyWindow(Plain);
  end;
end;

initialization
  RegisterTest(TMenuShortcutTests);

end.
