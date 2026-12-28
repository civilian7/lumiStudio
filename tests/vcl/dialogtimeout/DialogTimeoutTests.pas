/// <summary>A dialog with a Timeout: closed by itself with a result of its own, and not under the user's hands
/// (a key, a press, another modal above it, a CloseQuery that says no). Input is posted to the windows, never
/// sent through the devices.</summary>
unit DialogTimeoutTests;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.Types,
  System.Diagnostics,
  System.UITypes,
  Winapi.Windows,
  Winapi.Messages,
  fpcunit,
  testregistry,
  TestChk,
  Vcl.WinControls,
  Vcl.ExtCtrls,
  Vcl.Base.Forms,
  Vcl.WinForms,
  Vcl.Forms,
  Vcl.Labels,
  Vcl.Edit,
  Vcl.ComboBox,
  Vcl.DialogFooter,
  Vcl.PopupControl,
  Vcl.InlineDialog,
  Vcl.FormFile,
  Vcl.Base.Dialogs,
  Vcl.Dialogs,
  Vcl.MessageDialog,
  Vcl.TaskDialog;
{$ENDREGION}

type
  { what a test does while a dialog is modal: each step once, so many milliseconds after the first dialog was seen
    open (making its window takes its time). A dialog still open after four seconds is closed with mrAbort - a test
    fails, it does not hang }
  TScript = class
  private
    FBegan: UInt64;
    FClock: TTimer;
    FTimes: TArray<Integer>;
    FSteps: TArray<TProc>;
    procedure Tick(ASender: TObject);
  public
    constructor Create;
    destructor Destroy; override;
    procedure At(AMilliseconds: Integer; const AStep: TProc);
    { for the next dialog: no steps, the clock not started }
    procedure Restart;
    function Elapsed: Integer;
  end;

  TDialogTimeoutTests = class(TTestCase)
  private
    FReady: Int64;
    procedure ShowBusy(ASender: TObject);
  published
    procedure Task_NoTimeoutStaysOpen;
    procedure Task_TimeUp;
    procedure Task_TimeoutResult;
    procedure Task_AnsweredFirst;
    procedure Task_TimeLeftShown;
    procedure Dialog_NoTimeoutAsBefore;
    procedure Dialog_TimeUp;
    procedure Dialog_CountsFromWhenItIsThere;
    procedure Dialog_NoneResultCloses;
    procedure Dialog_TitleShowsTheTimeLeft;
    procedure Dialog_TitleSetMeanwhileStays;
    procedure Dialog_FooterShowsTheTimeLeft;
    procedure Dialog_FooterWithoutRoom;
    procedure Dialog_LateTicksDoNotAddTime;
    procedure Dialog_InsideAWindow;
    procedure Dialog_FormFileValues;
    procedure Dialog_SetWhileShown;
    procedure Dialog_FreedInAnEvent;
    procedure Dialog_ShownAgain;
    procedure Input_KeyStops;
    procedure Input_HeldKeyDoesNot;
    procedure Input_PressOnADrawnControlStops;
    procedure Input_PressInAChildWindowStops;
    procedure Input_PressOnTheTitleStops;
    procedure Input_CompositionStops;
    procedure Input_DropDownStops;
    procedure Input_ComboListStops;
    procedure Input_PointerPassingDoesNot;
    procedure Input_OfAnotherWindowDoesNot;
    procedure Above_ModalIsNotCounted;
    procedure Above_ModalInputIsNotOurs;
    procedure Above_WindowsBoxIsNotCounted;
    procedure Above_InlineDialogIsNotCounted;
    procedure Above_BothCount;
    procedure CloseQuery_NoEndsTheCounting;
    procedure Unattended_TimeUp;
    procedure Box_ShowMessage;
    procedure Box_MessageDlg;
    procedure Box_OldCallsAsBefore;
    procedure Box_Confirm;
    procedure Box_MessageDialog;
    procedure Native_TimeUp;
    procedure Native_AnsweredFirst;
    procedure Native_KeyStops;
    procedure Native_NoTimeout;
  end;

implementation

const
  GiveUp = 4000;

function OpenDialog: TDialog;
begin
  Result := nil;
  for var I := Screen.CustomFormCount - 1 downto 0 do
    if (Screen.CustomForms[I] is TDialog) and Screen.CustomForms[I].Visible then
      Exit(TDialog(Screen.CustomForms[I]));
end;

{ the message box of Windows on this thread (enabled: the innermost), or 0 }
function FindBox(AWindow: HWND; AData: LPARAM): BOOL; stdcall;
type
  PWindow = ^HWND;
begin
  var Name: array[0..15] of WideChar;
  Result := True;
  if IsWindowVisible(AWindow) and IsWindowEnabled(AWindow) and (GetClassName(AWindow, @Name[0], 16) > 0) and
    (string(UnicodeString(PWideChar(@Name[0]))) = '#32770') then
  begin
    PWindow(AData)^ := AWindow;
    Result := False;
  end;
end;

function NativeBox: HWND;
begin
  Result := 0;
  EnumThreadWindows(GetCurrentThreadId, @FindBox, LPARAM(@Result));
end;

constructor TScript.Create;
begin
  FClock := TTimer.Create(nil);
  FClock.Interval := 15;
  FClock.OnTimer := Tick;
  Restart;
end;

procedure TScript.Restart;
begin
  FBegan := 0;
  FTimes := nil;
  FSteps := nil;
  At(GiveUp, procedure
    begin
      if Assigned(OpenDialog) then
        OpenDialog.ModalResult := mrAbort
      else if NativeBox <> 0 then
        EndDialog(NativeBox, IDABORT);
    end);
end;

destructor TScript.Destroy;
begin
  FClock.Free;
  inherited;
end;

procedure TScript.At(AMilliseconds: Integer; const AStep: TProc);
begin
  FTimes := FTimes + [AMilliseconds];
  FSteps := FSteps + [AStep];
end;

function TScript.Elapsed: Integer;
begin
  Result := if FBegan = 0 then 0 else Integer(GetTickCount64 - FBegan);
end;

procedure TScript.Tick(ASender: TObject);
begin
  if (FBegan = 0) and (Assigned(OpenDialog) or (NativeBox <> 0)) then
    FBegan := GetTickCount64;
  if FBegan = 0 then
    Exit;
  for var I := 0 to High(FSteps) do
    if Assigned(FSteps[I]) and (Elapsed >= FTimes[I]) then
    begin
      var Step := FSteps[I];
      FSteps[I] := nil;
      Step();
    end;
end;

{ milliseconds, finer than GetTickCount64's steps }
function Now1: Int64;
begin
  Result := TStopwatch.GetTimeStamp * 1000 div TStopwatch.Frequency;
end;

function NewTask(ATimeout: Integer): TTaskDialog;
begin
  Result := TTaskDialog.CreateNew(Application);
  Result.SetTitle('Title');
  Result.Content := 'Text';
  Result.Buttons := [tdbYes, tdbNo];
  Result.DefaultButton := tdbYes;
  Result.Timeout := ATimeout;
end;

procedure TDialogTimeoutTests.Task_NoTimeoutStaysOpen;
begin
  var Dialog := autofree NewTask(0);
  var Script := autofree TScript.Create;
  Script.At(900, procedure
    begin
      Dialog.ModalResult := mrRetry;
    end);
  Chk.AreEqual(Integer(mrRetry), Dialog.Execute, 'nothing closed it');
  Chk.AreEqual('Title', Dialog.Caption);
end;

procedure TDialogTimeoutTests.Task_TimeUp;
begin
  var Dialog := autofree NewTask(400);
  var Script := autofree TScript.Create;
  var Began := Now1;
  Chk.AreEqual(TD_TIMEOUT, Dialog.Execute);
  { from before it opened: the script's own clock begins when its timer first finds the dialog, late on a busy machine }
  var Shown := Now1 - Began;
  Chk.IsTrue((Shown >= 400) and (Script.Elapsed < 2000), Format('after %d ms', [Shown]));
end;

procedure TDialogTimeoutTests.Task_TimeoutResult;
begin
  var Dialog := autofree NewTask(200);
  var Script := autofree TScript.Create;
  Dialog.TimeoutResult := mrCancel;
  Chk.AreEqual(Integer(mrCancel), Dialog.Execute);
end;

procedure TDialogTimeoutTests.Task_AnsweredFirst;
begin
  var Dialog := autofree NewTask(1500);
  var Script := autofree TScript.Create;
  Script.At(300, procedure
    begin
      PostMessage(Dialog.Handle, WM_KEYDOWN, VK_RETURN, 1);
    end);
  Chk.AreEqual(Integer(mrYes), Dialog.Execute);
end;


{ ---- TTaskDialog's own place, TDialog ---- }

function LabelWith(AParent: Vcl.WinControls.TWinControl; const APart: string): TLabel;
begin
  Result := nil;
  for var I := 0 to AParent.ControlCount - 1 do
  begin
    if (AParent.Controls[I] is TLabel) and AParent.Controls[I].Visible and
      (Pos(APart, TLabel(AParent.Controls[I]).Caption) > 0) then
      Exit(TLabel(AParent.Controls[I]));
    if AParent.Controls[I] is Vcl.WinControls.TWinControl then
      Result := LabelWith(Vcl.WinControls.TWinControl(AParent.Controls[I]), APart);
    if Assigned(Result) then
      Exit;
  end;
end;

const
  { the time left, in either language }
  LeftKo = '초 후 닫힘';
  LeftEn = 'Closing in';

function ShowsTimeLeft(const AText: string): Boolean;
begin
  Result := AText.Contains(LeftKo) or AText.Contains(LeftEn);
end;

function TimeLeftLabel(ADialog: TDialog): TLabel;
begin
  Result := LabelWith(ADialog, LeftKo);
  if not Assigned(Result) then
    Result := LabelWith(ADialog, LeftEn);
end;

function NewDialog(ATimeout: Integer): TDialog;
begin
  Result := TDialog.CreateNew(Application);
  Result.SetTitle('Title');
  Result.ClientWidth := 420;
  Result.ClientHeight := 200;
  Result.Timeout := ATimeout;
end;

procedure TDialogTimeoutTests.Task_TimeLeftShown;
begin
  var Dialog := autofree NewTask(1200);
  var Script := autofree TScript.Create;
  var First, Later, Title: string;
  Script.At(80, procedure
    begin
      if Assigned(TimeLeftLabel(Dialog)) then
        First := TimeLeftLabel(Dialog).Caption;
      Title := Dialog.Caption;
    end);
  Script.At(800, procedure
    begin
      if Assigned(TimeLeftLabel(Dialog)) then
        Later := TimeLeftLabel(Dialog).Caption;
    end);
  Chk.AreEqual(TD_TIMEOUT, Dialog.Execute);
  Chk.IsTrue(First.Contains('2'), 'rounded up: ' + First);
  Chk.IsTrue(Later.Contains('1'), 'counted down: ' + Later);
  Chk.AreEqual('Title', Title, 'not in the title too');
end;

procedure TDialogTimeoutTests.Dialog_NoTimeoutAsBefore;
begin
  var Dialog := autofree NewDialog(0);
  var Footer := TDialogFooter.Create(Dialog, [dbOK, dbCancel]);
  var Children := Footer.ControlCount;
  var Script := autofree TScript.Create;
  var Title := '';
  Script.At(700, procedure
    begin
      Title := Dialog.Caption;
      Dialog.ModalResult := mrOk;
    end);
  Chk.AreEqual(Integer(mrOk), Dialog.ShowModal);
  Chk.AreEqual('Title', Title);
  Chk.AreEqual(Children, Footer.ControlCount, 'nothing added to the footer');
end;

procedure TDialogTimeoutTests.Dialog_TimeUp;
begin
  var Dialog := autofree NewDialog(400);
  var Script := autofree TScript.Create;
  var Began := Now1;
  Chk.AreEqual(TD_TIMEOUT, Dialog.ShowModal);
  var Shown := Now1 - Began;
  Chk.IsTrue((Shown >= 400) and (Script.Elapsed < 2000), Format('after %d ms', [Shown]));
end;

procedure TDialogTimeoutTests.ShowBusy(ASender: TObject);
begin
  TThread.ForceQueue(nil, procedure
    begin
      Sleep(300);
      FReady := Now1;
    end);
end;

{ A machine that is busy just when the dialog opens: the messages before its first timer take 300 ms. The time it says
  is what the user has from then on. }
procedure TDialogTimeoutTests.Dialog_CountsFromWhenItIsThere;
begin
  var Dialog := autofree NewDialog(400);
  var Script := autofree TScript.Create;
  FReady := 0;
  Dialog.OnShow := ShowBusy;
  Chk.AreEqual(TD_TIMEOUT, Dialog.ShowModal);
  var Shown := Now1 - FReady;
  Chk.IsTrue((FReady > 0) and (Shown >= 395) and (Shown < 2000), Format('%d ms after it was there', [Shown]));
end;

procedure TDialogTimeoutTests.Dialog_NoneResultCloses;
begin
  var Dialog := autofree NewDialog(150);
  var Script := autofree TScript.Create;
  Dialog.TimeoutResult := mrNone;
  Chk.AreEqual(TD_TIMEOUT, Dialog.ShowModal);
end;

procedure TDialogTimeoutTests.Dialog_TitleShowsTheTimeLeft;
begin
  var Dialog := autofree NewDialog(500);
  var Script := autofree TScript.Create;
  var Title := '';
  Script.At(100, procedure
    begin
      Title := Dialog.Caption;
    end);
  Chk.AreEqual(TD_TIMEOUT, Dialog.ShowModal);
  Chk.IsTrue(Title.StartsWith('Title - ') and ShowsTimeLeft(Title), Title);
  Chk.AreEqual('Title', Dialog.Caption, 'as it was');
end;

procedure TDialogTimeoutTests.Dialog_TitleSetMeanwhileStays;
begin
  var Dialog := autofree NewDialog(1400);
  var Script := autofree TScript.Create;
  var Title := '';
  Script.At(100, procedure
    begin
      Dialog.Caption := 'Other';
    end);
  Script.At(1000, procedure
    begin
      Title := Dialog.Caption;
    end);
  Chk.AreEqual(TD_TIMEOUT, Dialog.ShowModal);
  Chk.IsTrue(Title.StartsWith('Other - ') and ShowsTimeLeft(Title), Title);
  Chk.AreEqual('Other', Dialog.Caption);
end;

procedure TDialogTimeoutTests.Dialog_FooterShowsTheTimeLeft;
begin
  var Dialog := autofree NewDialog(500);
  Dialog.ClientWidth := 600;
  var Footer := TDialogFooter.Create(Dialog, [dbOK, dbCancel, dbTest]);
  var Script := autofree TScript.Create;
  var Title := '';
  var Clear := False;
  Script.At(100, procedure
    begin
      Title := Dialog.Caption;
      var Left := TimeLeftLabel(Dialog);
      Clear := Assigned(Left) and (Left.Parent = Footer) and (Left.Left >= Footer.BtnTest.Left + Footer.BtnTest.Width) and
        (Left.Left + Left.Width <= Footer.BtnOK.Left);
    end);
  Chk.AreEqual(TD_TIMEOUT, Dialog.ShowModal);
  Chk.IsTrue(Clear, 'between the buttons');
  Chk.AreEqual('Title', Title, 'the title is left alone');
  Chk.IsTrue(TimeLeftLabel(Dialog) = nil, 'gone afterwards');
end;

procedure TDialogTimeoutTests.Dialog_FooterWithoutRoom;
begin
  var Dialog := autofree NewDialog(500);
  var Footer := TDialogFooter.Create(Dialog, [dbOK, dbCancel]);
  { a text the dialog put there itself }
  var Mine := TLabel.Create(Dialog);
  Mine.AutoSize := False;
  Mine.Parent := Footer;
  Mine.Caption := '12 rows';
  Mine.SetBounds(12, 10, 150, 20);
  var Script := autofree TScript.Create;
  var Title := '';
  var Covered := True;
  Script.At(100, procedure
    begin
      Title := Dialog.Caption;
      Covered := Assigned(TimeLeftLabel(Dialog));
    end);
  Chk.AreEqual(TD_TIMEOUT, Dialog.ShowModal);
  Chk.IsFalse(Covered, 'not over the text');
  Chk.IsTrue(ShowsTimeLeft(Title), 'in the title then: ' + Title);
  Chk.AreEqual('Title', Dialog.Caption);
end;

procedure TDialogTimeoutTests.Dialog_LateTicksDoNotAddTime;
begin
  var Dialog := autofree NewDialog(700);
  var Script := autofree TScript.Create;
  { the thread is busy: no tick comes for most of the time }
  Script.At(100, procedure
    begin
      Sleep(650);
    end);
  Chk.AreEqual(TD_TIMEOUT, Dialog.ShowModal);
  Chk.IsTrue((Script.Elapsed >= 630) and (Script.Elapsed < 1150), Format('after %d ms', [Script.Elapsed]));
end;

{ the dialog with 400 ms, AInput at 150 ms: whether it was still open at 1000 ms, and its title then }
procedure CheckStops(ADialog: TDialog; const AInput: TProc; AStops: Boolean = True);
begin
  var Script := autofree TScript.Create;
  var Title := '';
  ADialog.Timeout := 400;
  Script.At(150, AInput);
  Script.At(1000, procedure
    begin
      Title := ADialog.Caption;
      ADialog.ModalResult := mrRetry;
    end);
  if AStops then
  begin
    Chk.AreEqual(Integer(mrRetry), ADialog.ShowModal, 'it stays');
    Chk.AreEqual('Title', Title, 'the time left is gone');
  end
  else
    Chk.AreEqual(TD_TIMEOUT, ADialog.ShowModal, 'still counting');
end;

procedure TDialogTimeoutTests.Dialog_InsideAWindow;
begin
  var Host := autofree TForm.CreateNew(nil);
  Host.SetBounds(100, 100, 900, 700);
  Host.Show;
  Host.SetFocus;
  Application.ProcessMessages;
  var Dialog := autofree TDialog.CreateNew(Application);
  Dialog.SetTitle('Title');
  Dialog.ModalInside := miInside;
  Dialog.SetBounds(0, 0, 300, 150);
  Dialog.Timeout := 500;
  var Script := autofree TScript.Create;
  var Title := '';
  var Inside := False;
  Script.At(150, procedure
    begin
      Title := Dialog.Caption;
      Inside := Assigned(Dialog.Parent);
    end);
  Chk.AreEqual(TD_TIMEOUT, Dialog.ShowModal);
  Chk.IsTrue(Inside, 'no window of its own');
  Chk.IsTrue(ShowsTimeLeft(Title), Title);
  Chk.AreEqual('Title', Dialog.Caption);
  { its input comes to the window it is in }
  CheckStops(Dialog, procedure
    begin
      PostMessage(Host.Handle, WM_KEYDOWN, VK_SHIFT, 1);
    end);
end;

type
  TStoredDialog = class(TDialog)
  end;

procedure TDialogTimeoutTests.Dialog_FormFileValues;
begin
  var Dialog := autofree NewDialog(0);
  Chk.AreEqual(TD_TIMEOUT, Dialog.TimeoutResult, 'the default');
  RegisterFormText(TStoredDialog, 'format 1'#10'form Stored: TStoredDialog {'#10'  Timeout = 250'#10 +
    '  TimeoutResult = 7'#10'}', 'Stored.form');
  var Stored := autofree TStoredDialog.Create(nil);
  Chk.AreEqual(250, Stored.Timeout);
  Chk.AreEqual(7, Stored.TimeoutResult);
  { made as a component of a form, not in code }
  var Task := autofree TTaskDialog.Create(nil);
  Chk.AreEqual(0, Task.Timeout);
  Chk.AreEqual(TD_TIMEOUT, Task.TimeoutResult);
end;

procedure TDialogTimeoutTests.Dialog_SetWhileShown;
begin
  var Dialog := autofree NewDialog(0);
  var Script := autofree TScript.Create;
  Script.At(200, procedure
    begin
      Dialog.Timeout := 300;
    end);
  Chk.AreEqual(TD_TIMEOUT, Dialog.ShowModal);
  Chk.IsTrue(Script.Elapsed >= 480, Format('counted from then on: %d ms', [Script.Elapsed]));
end;

type
  THideFrees = class
    Freed: Boolean;
    procedure Close(ASender: TObject; var AAction: TCloseAction);
    procedure Gone(ASender: TObject);
  end;

procedure THideFrees.Close(ASender: TObject; var AAction: TCloseAction);
begin
  AAction := caFree;
end;

procedure THideFrees.Gone(ASender: TObject);
begin
  Freed := True;
end;

procedure TDialogTimeoutTests.Dialog_FreedInAnEvent;
begin
  var Events := autofree THideFrees.Create;
  var Dialog := NewDialog(600);
  Dialog.OnClose := Events.Close;
  Dialog.OnDestroy := Events.Gone;
  var Script := autofree TScript.Create;
  Script.At(150, procedure
    begin
      Dialog.Close;
    end);
  Chk.AreEqual(Integer(mrCancel), Dialog.ShowModal);
  { the time passes with the dialog gone: no timer calls it }
  for var I := 1 to 80 do
  begin
    Application.ProcessMessages;
    Sleep(10);
  end;
  Chk.IsTrue(Events.Freed, 'freed');
end;

procedure TDialogTimeoutTests.Dialog_ShownAgain;
begin
  var Dialog := autofree NewDialog(250);
  for var I := 1 to 2 do
  begin
    var Script := autofree TScript.Create;
    { not the script's clock: that begins with its first tick, late on a busy PC }
    var Began := GetTickCount64;
    Chk.AreEqual(TD_TIMEOUT, Dialog.ShowModal, 'time ' + I.ToString);
    var Shown := Integer(GetTickCount64 - Began);
    Chk.IsTrue(Shown >= 230, Format('time %d: from the start, not after %d ms', [I, Shown]));
  end;
end;

{ ---- the user at work ---- }

procedure TDialogTimeoutTests.Input_KeyStops;
begin
  var Dialog := autofree NewDialog(0);
  CheckStops(Dialog, procedure
    begin
      PostMessage(Dialog.Handle, WM_KEYDOWN, VK_SHIFT, 1);
    end);
end;

procedure TDialogTimeoutTests.Input_HeldKeyDoesNot;
begin
  var Dialog := autofree NewDialog(0);
  CheckStops(Dialog, procedure
    begin
      { the key that opened the dialog repeats, then goes up }
      PostMessage(Dialog.Handle, WM_KEYDOWN, VK_SHIFT, LPARAM($40000001));
      PostMessage(Dialog.Handle, WM_KEYUP, VK_SHIFT, LPARAM($C0000001));
    end, False);
end;

function AtPoint(X, Y: Integer): LPARAM;
begin
  Result := LPARAM(X or (Y shl 16));
end;

procedure TDialogTimeoutTests.Input_PressOnADrawnControlStops;
begin
  var Dialog := autofree NewDialog(0);
  var Edit := TEdit.Create(Dialog);
  Edit.Parent := Dialog.ContentPanel;
  Edit.SetBounds(20, 20, 200, 26);
  CheckStops(Dialog, procedure
    begin
      var Spot := Dialog.ScreenToClient(Edit.ClientToScreen(Point(5, 5)));
      PostMessage(Dialog.Handle, WM_LBUTTONDOWN, MK_LBUTTON, AtPoint(Spot.X, Spot.Y));
      PostMessage(Dialog.Handle, WM_LBUTTONUP, 0, AtPoint(Spot.X, Spot.Y));
    end);
end;

procedure TDialogTimeoutTests.Input_PressInAChildWindowStops;
begin
  var Dialog := autofree NewDialog(0);
  CheckStops(Dialog, procedure
    begin
      { a window that is not the platform's (an OLE control's, another library's) }
      var Child := CreateWindowEx(0, 'EDIT', nil, WS_CHILD or WS_VISIBLE, 10, 60, 100, 24, Dialog.Handle, 0, HInstance, nil);
      Chk.IsTrue(Child <> 0);
      PostMessage(Child, WM_LBUTTONDOWN, MK_LBUTTON, AtPoint(3, 3));
      PostMessage(Child, WM_LBUTTONUP, 0, AtPoint(3, 3));
    end);
end;

procedure TDialogTimeoutTests.Input_PressOnTheTitleStops;
begin
  var Dialog := autofree NewDialog(0);
  CheckStops(Dialog, procedure
    begin
      PostMessage(Dialog.Handle, WM_NCRBUTTONDOWN, HTBORDER, 0);
    end);
end;

procedure TDialogTimeoutTests.Input_CompositionStops;
begin
  var Dialog := autofree NewDialog(0);
  CheckStops(Dialog, procedure
    begin
      PostMessage(Dialog.Handle, WM_KEYDOWN, VK_PROCESSKEY, 1);
    end);
  { without a key: a touch keyboard, dictation }
  var Other := autofree NewDialog(0);
  CheckStops(Other, procedure
    begin
      SendMessage(Other.Handle, WM_IME_STARTCOMPOSITION, 0, 0);
      SendMessage(Other.Handle, WM_IME_ENDCOMPOSITION, 0, 0);
    end);
end;

procedure TDialogTimeoutTests.Input_DropDownStops;
begin
  var Dialog := autofree NewDialog(0);
  var Script := autofree TScript.Create;
  var Seen := 0;
  { closed by something else than the step below (a click of the person at the machine): the list is freed then }
  var IsOpen := False;
  var ClosedAfter := 0;
  { a list in a window of its own, opened by code; the press goes to that window }
  Dialog.Timeout := 500;
  Script.At(150, procedure
    begin
      var List := autofree TPopupControl.CreatePopup(nil);
      List.Width := 2000;
      List.Height := 1500;
      Script.At(300, procedure
        begin
          if not IsOpen then
            Exit;
          Inc(Seen);
          PostMessage(List.Handle, WM_LBUTTONDOWN, MK_LBUTTON, AtPoint(9, 9));
          PostMessage(List.Handle, WM_LBUTTONUP, 0, AtPoint(9, 9));
        end);
      Script.At(1000, procedure
        begin
          if not IsOpen then
            Exit;
          Inc(Seen);
          List.ClosePopup;
        end);
      IsOpen := True;
      List.ShowAt(200, 200);
      IsOpen := False;
      ClosedAfter := Script.Elapsed;
    end);
  Script.At(1300, procedure
    begin
      Dialog.ModalResult := mrRetry;
    end);
  var Answer := Dialog.ShowModal;
  Chk.AreEqual(2, Seen, 'the list was closed too early, after ' + IntToStr(ClosedAfter) + ' ms');
  Chk.AreEqual(Integer(mrRetry), Answer, 'it stays');
end;

{ the open list's window }
function FindList(AWindow: HWND; AData: LPARAM): BOOL; stdcall;
type
  PWindow = ^HWND;
begin
  Result := not (IsWindowVisible(AWindow) and (Vcl.Base.Forms.FormOfWindow(AWindow) is TPopupControl));
  if not Result then
    PWindow(AData)^ := AWindow;
end;

{ a press in the open list of a combo box, which is drawn in the dialog's window or, without room there, in its own }
procedure CheckComboList(ADialogHeight: Integer; AOwnWindow: Boolean);
begin
  var Dialog := autofree NewDialog(500);
  Dialog.ClientHeight := ADialogHeight;
  var Combo := TComboBox.Create(Dialog);
  Combo.Parent := Dialog.ContentPanel;
  Combo.SetBounds(20, 10, 200, 26);
  for var I := 1 to 5 do
    Combo.Items.Add('Item ' + I.ToString);
  var Script := autofree TScript.Create;
  var List: HWND := 0;
  var Open := False;
  Script.At(150, procedure
    begin
      Combo.ShowDropdown;
    end);
  Script.At(300, procedure
    begin
      Open := HasActivePopupControl;
      EnumThreadWindows(GetCurrentThreadId, @FindList, LPARAM(@List));
      var Target := if List <> 0 then List else Dialog.Handle;
      var Spot := if List <> 0 then Point(9, 9) else
        Dialog.ScreenToClient(Combo.ClientToScreen(Point(9, Combo.Height + 9)));
      PostMessage(Target, WM_LBUTTONDOWN, MK_LBUTTON, AtPoint(Spot.X, Spot.Y));
      PostMessage(Target, WM_LBUTTONUP, 0, AtPoint(Spot.X, Spot.Y));
    end);
  Script.At(1200, procedure
    begin
      Dialog.ModalResult := mrRetry;
    end);
  Chk.AreEqual(Integer(mrRetry), Dialog.ShowModal, 'it stays');
  Chk.IsTrue(Open, 'the list was open');
  Chk.IsTrue((List <> 0) = AOwnWindow, 'where the list was');
end;

procedure TDialogTimeoutTests.Input_ComboListStops;
begin
  CheckComboList(400, False);
  CheckComboList(60, True);
end;

procedure TDialogTimeoutTests.Input_PointerPassingDoesNot;
begin
  var Dialog := autofree NewDialog(0);
  CheckStops(Dialog, procedure
    begin
      PostMessage(Dialog.Handle, WM_MOUSEMOVE, 0, AtPoint(40, 40));
      PostMessage(Dialog.Handle, WM_NCMOUSEMOVE, HTCAPTION, 0);
      PostMessage(Dialog.Handle, WM_MOUSEMOVE, 0, AtPoint(60, 60));
    end, False);
end;

procedure TDialogTimeoutTests.Input_OfAnotherWindowDoesNot;
begin
  var Other := autofree TForm.CreateNew(nil);
  Other.SetBounds(0, 0, 200, 150);
  var Dialog := autofree NewDialog(0);
  CheckStops(Dialog, procedure
    begin
      Other.Show;
      PostMessage(Other.Handle, WM_KEYDOWN, VK_SHIFT, 1);
    end, False);
end;

{ ---- something modal above ---- }

procedure TDialogTimeoutTests.Above_ModalIsNotCounted;
begin
  var Dialog := autofree NewDialog(600);
  var Script := autofree TScript.Create;
  var Inner := Integer(mrNone);
  var OpenBelow := False;
  Script.At(150, procedure
    begin
      var Above := autofree NewDialog(0);
      Script.At(1100, procedure
        begin
          OpenBelow := Dialog.Visible and (Dialog.ModalResult = mrNone);
          Above.ModalResult := mrOk;
        end);
      Inner := Above.ShowModal;
    end);
  Chk.AreEqual(TD_TIMEOUT, Dialog.ShowModal);
  Chk.AreEqual(Integer(mrOk), Inner);
  Chk.IsTrue(OpenBelow, 'not closed under the other one');
  Chk.IsTrue((Script.Elapsed >= 1450) and (Script.Elapsed < 2600), Format('its rest afterwards: %d ms', [Script.Elapsed]));
end;

procedure TDialogTimeoutTests.Above_ModalInputIsNotOurs;
begin
  var Dialog := autofree NewDialog(500);
  var Script := autofree TScript.Create;
  Script.At(150, procedure
    begin
      var Above := autofree NewDialog(0);
      Script.At(300, procedure
        begin
          PostMessage(Above.Handle, WM_KEYDOWN, VK_SHIFT, 1);
        end);
      Script.At(500, procedure
        begin
          Above.ModalResult := mrOk;
        end);
      Above.ShowModal;
    end);
  Chk.AreEqual(TD_TIMEOUT, Dialog.ShowModal, 'a key in the other dialog');
end;

procedure TDialogTimeoutTests.Above_WindowsBoxIsNotCounted;
begin
  var Dialog := autofree NewDialog(500);
  var Script := autofree TScript.Create;
  var OpenBelow := False;
  Script.At(150, procedure
    begin
      Script.At(1000, procedure
        begin
          OpenBelow := Dialog.ModalResult = mrNone;
          EndDialog(NativeBox, IDOK);
        end);
      MessageBox(Dialog.Handle, 'Text', 'Box', MB_OK);
    end);
  Chk.AreEqual(TD_TIMEOUT, Dialog.ShowModal);
  Chk.IsTrue(OpenBelow);
  Chk.IsTrue(Script.Elapsed >= 1250, Format('its rest afterwards: %d ms', [Script.Elapsed]));
end;

procedure TDialogTimeoutTests.Above_InlineDialogIsNotCounted;
begin
  var Dialog := autofree NewDialog(500);
  var Inner := TInlineDialog.Create(Dialog);
  Inner.Parent := Dialog.ContentPanel;
  Inner.SetBounds(10, 10, 200, 100);
  var Script := autofree TScript.Create;
  var OpenBelow := False;
  Script.At(150, procedure
    begin
      Script.At(1000, procedure
        begin
          OpenBelow := Dialog.ModalResult = mrNone;
          Inner.Close(mrOk);
        end);
      Inner.ShowModal;
    end);
  Chk.AreEqual(TD_TIMEOUT, Dialog.ShowModal);
  Chk.IsTrue(OpenBelow);
end;

procedure TDialogTimeoutTests.Above_BothCount;
begin
  var Dialog := autofree NewDialog(500);
  var Script := autofree TScript.Create;
  var Inner := 0;
  Script.At(150, procedure
    begin
      var Above := autofree NewDialog(400);
      Inner := Above.ShowModal;
    end);
  Chk.AreEqual(TD_TIMEOUT, Dialog.ShowModal);
  Chk.AreEqual(TD_TIMEOUT, Inner);
  Chk.IsTrue(Script.Elapsed >= 850, Format('one after the other: %d ms', [Script.Elapsed]));
end;

type
  TRefusal = class
    Asked: Integer;
    procedure Query(ASender: TObject; var ACanClose: Boolean);
  end;

procedure TRefusal.Query(ASender: TObject; var ACanClose: Boolean);
begin
  Inc(Asked);
  ACanClose := Asked > 1;
end;

procedure TDialogTimeoutTests.CloseQuery_NoEndsTheCounting;
begin
  var Refusal := autofree TRefusal.Create;
  var Dialog := autofree NewDialog(250);
  Dialog.OnCloseQuery := Refusal.Query;
  var Script := autofree TScript.Create;
  var Title := '';
  var Asked := 0;
  Script.At(1000, procedure
    begin
      Title := Dialog.Caption;
      Asked := Refusal.Asked;
      Dialog.ModalResult := mrOk;
    end);
  Chk.AreEqual(Integer(mrOk), Dialog.ShowModal);
  Chk.AreEqual(1, Asked, 'asked once, not at every tick');
  Chk.AreEqual('Title', Title);
end;

procedure TDialogTimeoutTests.Unattended_TimeUp;
begin
  var Before := Application.Unattended;
  Application.Unattended := True;
  try
    var Dialog := autofree NewTask(300);
    var Script := autofree TScript.Create;
    Chk.AreEqual(TD_TIMEOUT, Dialog.Execute);
  finally
    Application.Unattended := Before;
  end;
end;

{ ---- the message boxes ---- }

procedure PressIn(AScript: TScript; AAt: Integer; AKey: Word);
begin
  AScript.At(AAt, procedure
    begin
      if Assigned(OpenDialog) then
        PostMessage(OpenDialog.Handle, WM_KEYDOWN, AKey, 1);
    end);
end;

procedure TDialogTimeoutTests.Box_ShowMessage;
begin
  var Script := autofree TScript.Create;
  Chk.AreEqual(TD_TIMEOUT, ShowMessage('Saved', 200));
  Script.Restart;
  PressIn(Script, 150, VK_RETURN);
  Chk.AreEqual(Integer(mrOk), ShowMessage('Saved', 1500));
end;

procedure TDialogTimeoutTests.Box_MessageDlg;
begin
  var Script := autofree TScript.Create;
  Chk.AreEqual(TD_TIMEOUT, MessageDlg('Go on?', mtConfirmation, [mbYes, mbNo], 0, 200), 'no button of them');
  Chk.AreEqual(TD_TIMEOUT, MessageDlg('Go on?', mtConfirmation, [mbYes, mbNo], 0, mbYes, 200), 'not the default one');
  Chk.AreEqual(TD_TIMEOUT, ShowMessageBox('Go on?', Vcl.Base.Dialogs.mkConfirmation, [mbnYes, mbnNo, mbnCancel], 'Box', [mbnYes], 200));
  Script.Restart;
  PressIn(Script, 150, VK_RETURN);
  Chk.AreEqual(Integer(mrNo), MessageDlg('Go on?', mtConfirmation, [mbYes, mbNo], 0, mbNo, 1500));
end;

procedure TDialogTimeoutTests.Box_OldCallsAsBefore;
begin
  { each compiles to the one it was, and stays }
  var Calls: TArray<TProc> := [
    procedure begin ShowMessage('Text') end,
    procedure begin ShowMessageBox('Text') end,
    procedure begin ShowMessageBox('Text', Vcl.Base.Dialogs.mkWarning, [mbnOk], 'Box', [mbnOk]) end,
    procedure begin MessageDlg('Text', mtInformation, [mbOK], 0) end,
    procedure begin MessageDlg('Text', mtInformation, [mbOK], 0, mbOK) end,
    procedure begin TMessageDialog.Show('Text') end,
    procedure begin TMessageDialog.Show('Text', mkInfo, [mbOK]) end,
    procedure begin TMessageDialog.Show('Title', 'Text', mkInfo, [mbOK]) end,
    procedure begin TMessageDialog.Info('Text') end];
  for var I := 0 to High(Calls) do
  begin
    var Script := autofree TScript.Create;
    var Shown := False;
    Script.At(250, procedure
      begin
        Shown := Assigned(OpenDialog) and (OpenDialog.Timeout = 0) and (TimeLeftLabel(OpenDialog) = nil);
      end);
    PressIn(Script, 300, VK_RETURN);
    Calls[I]();
    Chk.IsTrue(Shown and (Script.Elapsed < 2000), 'call ' + I.ToString);
  end;
  { as a procedure variable }
  var Tell: procedure(const AText: string) := @ShowMessage;
  Chk.IsTrue(Assigned(Tell));
end;

procedure TDialogTimeoutTests.Box_Confirm;
begin
  var Script := autofree TScript.Create;
  Chk.IsFalse(TMessageDialog.Confirm('Delete?', 200), 'nobody said yes');
  Script.Restart;
  PressIn(Script, 150, VK_RETURN);
  Chk.IsTrue(TMessageDialog.Confirm('Delete?', 1500), 'somebody did');
end;

procedure TDialogTimeoutTests.Box_MessageDialog;
begin
  var Script := autofree TScript.Create;
  Chk.AreEqual(TD_TIMEOUT, TMessageDialog.Show('Text', mkConfirm, [mbYes, mbNo], 150));
  Chk.AreEqual(TD_TIMEOUT, TMessageDialog.Show('Title', 'Text', mkConfirm, [mbYes, mbNo], 150));
  Chk.AreEqual(TD_TIMEOUT, TMessageDialog.YesNoCancel('Text', 150));
  Chk.AreEqual(TD_TIMEOUT, TMessageDialog.Info('Text', 150));
  Chk.AreEqual(TD_TIMEOUT, TMessageDialog.Warning('Text', 150));
  Chk.AreEqual(TD_TIMEOUT, TMessageDialog.Error('Text', 150));
end;

{ ---- Windows' own box: Abort and Ignore, a thread that is not the main one, a program without the task dialog ---- }

const
  ThreeOfThem = [mbnAbort, mbnRetry, mbnIgnore];

procedure TDialogTimeoutTests.Native_TimeUp;
begin
  var Script := autofree TScript.Create;
  var Title: array[0..99] of WideChar;
  Title[0] := #0;
  Script.At(200, procedure
    begin
      GetWindowText(NativeBox, @Title[0], 100);
    end);
  var Began := Now1;
  Chk.AreEqual(TD_TIMEOUT, ShowMessageBox('Text', Vcl.Base.Dialogs.mkError, ThreeOfThem, 'Box', [], 500));
  var Lasted := Now1 - Began;
  Chk.IsTrue((Lasted >= 500) and (Script.Elapsed < 2000), Format('after %d ms', [Lasted]));
  var Shown := string(UnicodeString(PWideChar(@Title[0])));
  Chk.IsTrue(Shown.StartsWith('Box - ') and ShowsTimeLeft(Shown), Shown);

  { the simplest box: Windows answers OK for every way out of it but this one }
  var Handler := MessageBoxHandler;
  MessageBoxHandler := nil;
  try
    Chk.AreEqual(TD_TIMEOUT, ShowMessageBox('Text', Vcl.Base.Dialogs.mkNone, [mbnOk], 'Box', [], 200));
    Chk.AreEqual(TD_TIMEOUT, ShowMessageBox('Text', Vcl.Base.Dialogs.mkNone, [mbnYes, mbnNo], 'Box', [], 200));
  finally
    MessageBoxHandler := Handler;
  end;
end;

procedure TDialogTimeoutTests.Native_AnsweredFirst;
begin
  var Script := autofree TScript.Create;
  Script.At(200, procedure
    begin
      PostMessage(NativeBox, WM_COMMAND, IDRETRY, 0);
    end);
  Chk.AreEqual(Integer(IDRETRY), ShowMessageBox('Text', Vcl.Base.Dialogs.mkError, ThreeOfThem, 'Box', [], 1500));
end;

procedure TDialogTimeoutTests.Native_KeyStops;
begin
  var Script := autofree TScript.Create;
  var Title: array[0..99] of WideChar;
  Script.At(200, procedure
    begin
      PostMessage(NativeBox, WM_KEYDOWN, VK_SHIFT, 1);
    end);
  Script.At(1000, procedure
    begin
      GetWindowText(NativeBox, @Title[0], 100);
      PostMessage(NativeBox, WM_COMMAND, IDIGNORE, 0);
    end);
  Chk.AreEqual(Integer(IDIGNORE), ShowMessageBox('Text', Vcl.Base.Dialogs.mkError, ThreeOfThem, 'Box', [], 500), 'it stays');
  Chk.AreEqual('Box', string(UnicodeString(PWideChar(@Title[0]))));
end;

procedure TDialogTimeoutTests.Native_NoTimeout;
begin
  var Script := autofree TScript.Create;
  Script.At(700, procedure
    begin
      PostMessage(NativeBox, WM_COMMAND, IDABORT, 0);
    end);
  Chk.AreEqual(Integer(IDABORT), ShowMessageBox('Text', Vcl.Base.Dialogs.mkError, ThreeOfThem, 'Box'));
end;

initialization
  RegisterTest(TDialogTimeoutTests);

end.
