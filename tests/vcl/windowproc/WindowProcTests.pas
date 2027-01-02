/// <summary>A form's WindowProc set by another (2026-12-28: it was taken without a word and never called, so
/// TTrayIcon.CloseToTray closed the program).</summary>
unit WindowProcTests;

interface

{$REGION 'uses'}
uses
  Winapi.Windows,
  Winapi.Messages,
  Winapi.ShellAPI,
  System.SysUtils,
  System.Classes,
  fpcunit,
  testregistry,
  TestChk,
  OwnDesktop,
  Vcl.Controls,
  Vcl.WinControls,
  Vcl.WinForms,
  Vcl.Base.Forms,
  Vcl.Bar,
  Vcl.Bar.Popup,
  Vcl.TrayIcon;
{$ENDREGION}

type
  TWindowProcTests = class(TTestCase)
  private
    FForm: TCustomWinForm;
    FBefore: Vcl.WinControls.TWndMethod;
    FSeen: Integer;
    FKeeps: Boolean;
    FCloseAsked: Integer;
    FTrayClicks: Integer;
    FTrayMenu: TPopupMenu;
    FFilled: Integer;
    FMostItems: Integer;
    FClickWhileFilling: Boolean;
    procedure Hook(var AMessage: TMessage);
    procedure CloseQueried(ASender: TObject; var ACanClose: Boolean);
    procedure TrayClicked(ASender: TObject);
    procedure TrayMenuFilled(ASender: TObject);
  protected
    procedure SetUp; override;
    procedure TearDown; override;
    procedure RunBare; override;
  published
    procedure Hook_SeesTheWindowsMessages;
    procedure Hook_KeepsAMessageFromTheForm;
    procedure Hook_SetThroughAControl;
    procedure Hook_TakenOutAgain;
    procedure Tray_CloseHidesTheForm;
    procedure Tray_MinimizeHidesTheForm;
    procedure Tray_FreedGivesTheFormBack;
    procedure Tray_AClickCountsOnce;
    procedure Tray_MenuOpensOnce;
    procedure Tray_MenuIsNotFilledTwice;
    { without a task bar (its own desktop has none) the window would be gone for good }
    procedure Tray_WithoutAnIcon_TheFormIsNotHidden;
  end;

implementation

type
  TTestForm = class(TWinForm);

procedure TWindowProcTests.Hook(var AMessage: TMessage);
begin
  if (AMessage.Msg = WM_CLOSE) or (AMessage.Msg = WM_GETTEXTLENGTH) then
  begin
    Inc(FSeen);
    if FKeeps then
    begin
      AMessage.Result := 77;
      Exit;
    end;
  end;
  FBefore(AMessage);
end;

procedure TWindowProcTests.CloseQueried(ASender: TObject; var ACanClose: Boolean);
begin
  Inc(FCloseAsked);
  ACanClose := False;
end;

procedure TWindowProcTests.RunBare;
begin
  if not RanOnOwnDesktop(Self, 'Tray_WithoutAnIcon_TheFormIsNotHidden') then
    inherited RunBare;
end;

procedure TWindowProcTests.SetUp;
begin
  FSeen := 0;
  FCloseAsked := 0;
  FKeeps := False;
  FForm := TTestForm.CreateNew(nil);
  FForm.Caption := 'hooked';
  TTestForm(FForm).OnCloseQuery := CloseQueried;
  FForm.Show;
end;

procedure TWindowProcTests.TearDown;
begin
  FreeAndNil(FForm);
end;

procedure TWindowProcTests.Hook_SeesTheWindowsMessages;
begin
  FBefore := FForm.WindowProc;
  FForm.WindowProc := Hook;
  Chk.AreEqual(6, Integer(SendMessage(FForm.Handle, WM_GETTEXTLENGTH, 0, 0)), 'Windows still answers what the form does not');
  SendMessage(FForm.Handle, WM_CLOSE, 0, 0);
  Chk.AreEqual(2, FSeen, 'both seen');
  Chk.AreEqual(1, FCloseAsked, 'and passed on');
end;

procedure TWindowProcTests.Hook_KeepsAMessageFromTheForm;
begin
  FBefore := FForm.WindowProc;
  FForm.WindowProc := Hook;
  FKeeps := True;
  Chk.AreEqual(77, Integer(SendMessage(FForm.Handle, WM_CLOSE, 0, 0)), 'the hook''s answer');
  Chk.AreEqual(0, FCloseAsked, 'the form was not asked');
end;

procedure TWindowProcTests.Hook_SetThroughAControl;
begin
  var Control: TControl := FForm;
  FBefore := Control.WindowProc;
  Chk.IsTrue(Assigned(FBefore), 'a form has one');
  Control.WindowProc := Hook;
  SendMessage(FForm.Handle, WM_CLOSE, 0, 0);
  Chk.AreEqual(1, FSeen, 'seen');
end;

procedure TWindowProcTests.Hook_TakenOutAgain;
begin
  FBefore := FForm.WindowProc;
  FForm.WindowProc := Hook;
  FForm.WindowProc := FBefore;
  SendMessage(FForm.Handle, WM_CLOSE, 0, 0);
  Chk.AreEqual(0, FSeen, 'not seen');
  Chk.AreEqual(1, FCloseAsked, 'the form was');
end;

procedure TWindowProcTests.Tray_CloseHidesTheForm;
begin
  var Tray := TTrayIcon.Create(FForm);
  Tray.CloseToTray := True;
  Tray.Visible := True;
  SendMessage(FForm.Handle, WM_CLOSE, 0, 0);
  Chk.AreEqual(0, FCloseAsked, 'not closed');
  Chk.IsFalse(IsWindowVisible(FForm.Handle), 'hidden');
  Tray.RestoreApp;
  Chk.IsTrue(IsWindowVisible(FForm.Handle), 'shown again');
  SendMessage(FForm.Handle, WM_SYSCOMMAND, SC_CLOSE, 0);
  Chk.AreEqual(0, FCloseAsked, 'the window menu''s Close neither');
  Chk.IsFalse(IsWindowVisible(FForm.Handle), 'hidden by it too');
end;

procedure TWindowProcTests.Tray_MinimizeHidesTheForm;
begin
  var Tray := TTrayIcon.Create(FForm);
  Tray.MinimizeToTray := True;
  Tray.Visible := True;
  SendMessage(FForm.Handle, WM_SYSCOMMAND, SC_MINIMIZE, 0);
  Chk.IsFalse(IsWindowVisible(FForm.Handle), 'hidden');
  Chk.IsFalse(IsIconic(FForm.Handle), 'not on the task bar');
end;

procedure TWindowProcTests.Tray_FreedGivesTheFormBack;
begin
  var Tray := TTrayIcon.Create(FForm);
  Tray.CloseToTray := True;
  Tray.Visible := True;
  Tray.Free;
  SendMessage(FForm.Handle, WM_CLOSE, 0, 0);
  Chk.AreEqual(1, FCloseAsked, 'the form''s own again');
end;

const
  TrayMessage = WM_APP + $137;

function SendTrayEvent(AWindow: HWND; AEvent: LPARAM): BOOL; stdcall;
begin
  SendMessage(AWindow, TrayMessage, 0, AEvent);
  Result := True;
end;

{ the icon's window is its own: every window of the thread gets the event, the others do not know it }
procedure TrayEvent(AEvent: LPARAM);
begin
  EnumThreadWindows(GetCurrentThreadId, @SendTrayEvent, AEvent);
end;

procedure TWindowProcTests.TrayClicked(ASender: TObject);
begin
  Inc(FTrayClicks);
end;

procedure TWindowProcTests.TrayMenuFilled(ASender: TObject);
begin
  Inc(FFilled);
  FTrayMenu.Items.Clear;
  for var I := 1 to 3 do
  begin
    FTrayMenu.AddItem(IntToStr(I), nil);
    if FClickWhileFilling and (I = 2) and (FFilled = 1) then
      TrayEvent(WM_CONTEXTMENU);
  end;
  FMostItems := FTrayMenu.Items.Count;
  { closed as soon as it is up }
  Vcl.Base.Forms.Queue(procedure begin CloseAllBarPopups; end);
end;

procedure TWindowProcTests.Tray_AClickCountsOnce;
begin
  var Tray := TTrayIcon.Create(FForm);
  Tray.OnClick := TrayClicked;
  Tray.Visible := True;
  TrayEvent(WM_LBUTTONUP);
  TrayEvent(NIN_SELECT);
  { without version 4 the test sends an event more than Windows does }
  Chk.AreEqual(if Tray.Version4 then 1 else 2, FTrayClicks, 'clicks');
end;

procedure TWindowProcTests.Tray_MenuOpensOnce;
begin
  var Tray := TTrayIcon.Create(FForm);
  FTrayMenu := TPopupMenu.Create(FForm);
  FTrayMenu.OnPopup := TrayMenuFilled;
  Tray.PopupMenu := FTrayMenu;
  Tray.Visible := True;
  TrayEvent(WM_RBUTTONUP);
  TrayEvent(WM_CONTEXTMENU);
  Chk.AreEqual(if Tray.Version4 then 1 else 2, FFilled, 'opened');
end;

procedure TWindowProcTests.Tray_MenuIsNotFilledTwice;
begin
  FClickWhileFilling := True;
  var Tray := TTrayIcon.Create(FForm);
  FTrayMenu := TPopupMenu.Create(FForm);
  FTrayMenu.OnPopup := TrayMenuFilled;
  Tray.PopupMenu := FTrayMenu;
  Tray.Visible := True;
  TrayEvent(WM_CONTEXTMENU);
  Chk.AreEqual(1, FFilled, 'a click inside OnPopup');
  Chk.AreEqual(3, FMostItems, 'items');
end;

procedure TWindowProcTests.Tray_WithoutAnIcon_TheFormIsNotHidden;
begin
  var Tray := TTrayIcon.Create(FForm);
  Tray.Visible := True;
  Chk.IsFalse(Tray.Visible, 'no icon there');
  Tray.HideApp;
  Chk.IsTrue(IsWindowVisible(FForm.Handle), 'HideApp');
  Tray.CloseToTray := True;
  SendMessage(FForm.Handle, WM_CLOSE, 0, 0);
  Chk.AreEqual(1, FCloseAsked, 'closes as without CloseToTray');
  Chk.IsTrue(IsWindowVisible(FForm.Handle), 'the form refused to close');
  Tray.MinimizeToTray := True;
  SendMessage(FForm.Handle, WM_SYSCOMMAND, SC_MINIMIZE, 0);
  Chk.IsTrue(IsIconic(FForm.Handle), 'minimized');
  Chk.IsTrue(IsWindowVisible(FForm.Handle), 'not hidden');
end;

initialization
  RegisterTest(TWindowProcTests);

end.
