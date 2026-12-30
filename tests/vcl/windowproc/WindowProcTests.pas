/// <summary>A form's WindowProc set by another (2026-12-28: it was taken without a word and never called, so
/// TTrayIcon.CloseToTray closed the program).</summary>
unit WindowProcTests;

interface

{$REGION 'uses'}
uses
  Winapi.Windows,
  Winapi.Messages,
  System.SysUtils,
  System.Classes,
  fpcunit,
  testregistry,
  TestChk,
  Vcl.Controls,
  Vcl.WinControls,
  Vcl.WinForms,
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
    procedure Hook(var AMessage: TMessage);
    procedure CloseQueried(ASender: TObject; var ACanClose: Boolean);
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure Hook_SeesTheWindowsMessages;
    procedure Hook_KeepsAMessageFromTheForm;
    procedure Hook_SetThroughAControl;
    procedure Hook_TakenOutAgain;
    procedure Tray_CloseHidesTheForm;
    procedure Tray_MinimizeHidesTheForm;
    procedure Tray_FreedGivesTheFormBack;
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

initialization
  RegisterTest(TWindowProcTests);

end.
