/// <summary>The mouse in menus, step by step as Windows' own menus do it: what is lit, what is open and when. What is
///   expected here was measured on a Windows menu (TrackPopupMenu) with the same items.</summary>
unit MenuMouseTests;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  Winapi.Windows,
  Winapi.Messages,
  fpcunit,
  OwnDesktop,
  testregistry,
  Vcl.Forms,
  Vcl.ExtCtrls,
  Vcl.BarBase,
  Vcl.Bar,
  Vcl.Bar.Popup,
  Vcl.Menus;
{$ENDREGION}

type
  TMenuMouseTests = class(TTestCase)
  private
    FForm: TForm;
    FBar: TMenuBar;
    FSteps: TArray<string>;
    FStep: Integer;
    FWaitUntil: UInt64;
    FSeen, FClicked: string;
    FDelay: Cardinal;
    FMoveAsItOpens: string;
    procedure ItemClick(Sender: TObject);
    procedure FileOpens(Sender: TObject);
    procedure NextStep(Sender: TObject);
    function Menus: string;
    { where an item is on the screen: of an open menu, or of the bar }
    function PlaceOf(const ACaption: string; out APlace: TPoint; out AWindow: HWND): Boolean;
    procedure Mouse(AMessage: UINT; const ACaption: string);
    { Runs the steps with File open. '+A' moves to item A, '*A' presses it, '^A' lets go there, '~n' waits n percent of
      Windows' menu delay, '?' notes what is open and lit. }
    function Run(const ASteps: array of string): string;
  protected
    procedure SetUp; override;
    procedure RunBare; override;
    procedure TearDown; override;
  published
    procedure Submenu_OpensAfterTheDelay;
    procedure OpenSubmenu_StaysForTheDelayThenTheNextOpens;
    procedure OpenSubmenu_ClosesAfterTheDelayOnAPlainItem;
    procedure WayToTheSubmenu_PassesOtherItems;
    procedure OffTheMenu_ChoosesNothing;
    procedure Press_OpensAtOnce;
    procedure Press_OfAnotherWhileOneIsOpen;
    procedure Bar_TheNextMenuOpensAtOnce;
    procedure Bar_FromAnOpenSubmenu;
    procedure Bar_MoveMadeWhileTheMenuOpened;
    procedure Bar_PastAnItemWithoutAMenu;
    procedure PressOutside_ClosesAll;
  end;

implementation

{ a menu closes when another program's window comes to the front }
procedure TMenuMouseTests.RunBare;
const
  INPUT_TESTS =
    'Submenu_OpensAfterTheDelay,' +
    'OpenSubmenu_StaysForTheDelayThenTheNextOpens,' +
    'OpenSubmenu_ClosesAfterTheDelayOnAPlainItem,' +
    'WayToTheSubmenu_PassesOtherItems,' +
    'OffTheMenu_ChoosesNothing,' +
    'Press_OpensAtOnce,' +
    'Press_OfAnotherWhileOneIsOpen,' +
    'Bar_TheNextMenuOpensAtOnce,' +
    'Bar_FromAnOpenSubmenu,' +
    'Bar_MoveMadeWhileTheMenuOpened,' +
    'Bar_PastAnItemWithoutAMenu,' +
    'PressOutside_ClosesAll';
begin
  if not RanOnOwnDesktop(Self, INPUT_TESTS) then
    inherited RunBare;
end;

procedure TMenuMouseTests.SetUp;
begin
  if not SystemParametersInfo(SPI_GETMENUSHOWDELAY, 0, @FDelay, 0) then
    FDelay := 400;
  FForm := TForm.CreateNew(nil);
  FForm.SetBounds(0, 0, 500, 400);
  FBar := TMenuBar.Create(FForm);
  FBar.Parent := FForm;
  for var LName in ['File', 'Edit'] do
  begin
    var LTop := FBar.Items.Add as TMenuItem;
    LTop.Caption := LName;
    LTop.AddItem(LName + '1', ItemClick);
    for var LSub in ['A', 'B'] do
    begin
      var LItem := LTop.AddSubmenu(LName[1] + LSub);
      LItem.AddItem(LName[1] + LSub + '1', ItemClick);
      LItem.AddItem(LName[1] + LSub + '2', ItemClick);
    end;
    LTop.AddItem(LName + '4', ItemClick);
  end;
  var LPlain := FBar.Items.Add as TMenuItem;
  LPlain.Caption := 'Plain';
  LPlain.OnClick := ItemClick;
  FForm.Show;
  { away from the real cursor: Windows sends a move there to the window under it, among the steps' posted ones }
  var LCursor: TPoint;
  var LRect: TRect;
  GetCursorPos(LCursor);
  GetWindowRect(FForm.Handle, LRect);
  if LCursor.X < GetSystemMetrics(SM_CXSCREEN) div 2 then
    SetWindowPos(FForm.Handle, 0, GetSystemMetrics(SM_CXSCREEN) - LRect.Width, 0, 0, 0, SWP_NOSIZE or SWP_NOZORDER or SWP_NOACTIVATE)
  else
    SetWindowPos(FForm.Handle, 0, 0, 0, 0, 0, SWP_NOSIZE or SWP_NOZORDER or SWP_NOACTIVATE);
  Application.ProcessMessages;
end;

procedure TMenuMouseTests.TearDown;
begin
  FreeAndNil(FForm);
end;

procedure TMenuMouseTests.ItemClick(Sender: TObject);
begin
  FClicked := FClicked + TMenuItem(Sender).Caption.Replace('&', '');
end;

procedure TMenuMouseTests.FileOpens(Sender: TObject);
begin
  Mouse(WM_MOUSEMOVE, FMoveAsItOpens);
end;

function TMenuMouseTests.Menus: string;
begin
  Result := '';
  var LLevel := 0;
  while OpenPopupItems(LLevel) <> nil do
  begin
    var LItems := OpenPopupItems(LLevel) as TMenuItems;
    { its picture is as the mouse left it }
    UpdateWindow(OpenPopupWindow(LLevel));
    var LHot := '-';
    for var I := 0 to LItems.Count - 1 do
      if bisHot in LItems[I].State then
        LHot := LItems[I].Caption;
    Result := Result + (if LLevel > 0 then '>' else '') + LItems[0].Caption + ':' + LHot;
    Inc(LLevel);
  end;
  { a menu gives its items access keys }
  Result := if Result = '' then 'none' else Result.Replace('&', '');
end;

function TMenuMouseTests.PlaceOf(const ACaption: string; out APlace: TPoint; out AWindow: HWND): Boolean;
begin
  var LLevel := 0;
  while OpenPopupItems(LLevel) <> nil do
  begin
    var LItems := OpenPopupItems(LLevel) as TMenuItems;
    for var I := 0 to LItems.Count - 1 do
      if LItems[I].Caption.Replace('&', '') = ACaption then
      begin
        { the items' places are in the window's units }
        AWindow := OpenPopupWindow(LLevel);
        var LScale := GetDpiForWindow(AWindow) / 96;
        APlace := Point(Round(LItems[I].Bounds.CenterPoint.X * LScale), Round(LItems[I].Bounds.CenterPoint.Y * LScale));
        Exit(True);
      end;
    Inc(LLevel);
  end;
  for var I := 0 to FBar.Items.Count - 1 do
    if FBar.Items[I].Caption.Replace('&', '') = ACaption then
    begin
      AWindow := FForm.Handle;
      APlace := FBar.ClientToScreen(FBar.Items[I].Bounds.CenterPoint);
      Exit(Winapi.Windows.ScreenToClient(AWindow, APlace));
    end;
  { the form below the menus }
  AWindow := FForm.Handle;
  APlace := Point(480, 380);
  Result := ACaption = 'form';
end;

procedure TMenuMouseTests.Mouse(AMessage: UINT; const ACaption: string);
begin
  var LPlace: TPoint;
  var LWindow: HWND;
  if PlaceOf(ACaption, LPlace, LWindow) then
    PostMessage(LWindow, AMessage, if AMessage = WM_LBUTTONDOWN then MK_LBUTTON else 0, MakeLong(Word(LPlace.X), Word(LPlace.Y)))
  else
    FSeen := FSeen + ' no ' + ACaption;
end;

procedure TMenuMouseTests.NextStep(Sender: TObject);
begin
  if not HasActivePopup and (FStep = 0) then
    Exit;
  while (GetTickCount64 >= FWaitUntil) and (FStep <= High(FSteps)) do
  begin
    var LStep := FSteps[FStep];
    Inc(FStep);
    case LStep[1] of
      '+': Mouse(WM_MOUSEMOVE, Copy(LStep, 2));
      '*': Mouse(WM_LBUTTONDOWN, Copy(LStep, 2));
      '^': Mouse(WM_LBUTTONUP, Copy(LStep, 2));
      '~': FWaitUntil := GetTickCount64 + FDelay * Cardinal(StrToInt(Copy(LStep, 2))) div 100;
      '?': FSeen := Trim(FSeen + ' ' + Menus);
    end;
    { what it posted is handled before the next step }
    Exit;
  end;
  if (FStep > High(FSteps)) and (GetTickCount64 >= FWaitUntil) then
  begin
    CloseAllBarPopups;
    { the bar's keyboard mode, if the steps ended in it }
    if FBar.KeyboardMode then
      PostMessage(FForm.Handle, WM_KEYDOWN, VK_ESCAPE, 1);
  end;
end;

function TMenuMouseTests.Run(const ASteps: array of string): string;
begin
  FSteps := nil;
  for var LStep in ASteps do
    FSteps := FSteps + [LStep];
  FStep := 0;
  FSeen := '';
  FClicked := '';
  FWaitUntil := 0;
  var LTimer := TTimer.Create(nil);
  try
    LTimer.Interval := 15;
    LTimer.OnTimer := NextStep;
    LTimer.Enabled := True;
    FBar.DropDown(0);
  finally
    LTimer.Free;
  end;
  { closed by a step: nothing is left to look at }
  if FStep <= High(FSteps) then
    FSeen := Trim(FSeen + ' ' + Menus);
  Result := FSeen;
end;

procedure TMenuMouseTests.Submenu_OpensAfterTheDelay;
begin
  AssertEquals('File1:FA File1:FA>FA1:-', Run(['+FA', '~60', '?', '~70', '?']));
end;

procedure TMenuMouseTests.OpenSubmenu_StaysForTheDelayThenTheNextOpens;
begin
  AssertEquals('File1:FA>FA1:- File1:FB>FA1:- File1:FB>FB1:- File1:FA>FB1:- File1:FA>FA1:-',
    Run(['+FA', '~130', '?', '+FB', '~60', '?', '~70', '?', '+FA', '~60', '?', '~70', '?']));
end;

procedure TMenuMouseTests.OpenSubmenu_ClosesAfterTheDelayOnAPlainItem;
begin
  AssertEquals('File1:File4>FA1:- File1:File4', Run(['+FA', '~130', '+File4', '~60', '?', '~70', '?']));
end;

procedure TMenuMouseTests.WayToTheSubmenu_PassesOtherItems;
begin
  AssertEquals('File1:FB>FA1:- File1:FA>FA1:FA2 File1:FA>FA1:FA2',
    Run(['+FA', '~130', '+FB', '~25', '?', '+FA2', '~25', '?', '~200', '?']));
end;

procedure TMenuMouseTests.OffTheMenu_ChoosesNothing;
begin
  { before the submenu opens: it does not open; on an open one: that stays, without a chosen item }
  AssertEquals('File1:- File1:-', Run(['+FA', '~30', '+form', '~10', '?', '~150', '?']));
  AssertEquals('File1:FA>FA1:FA1 File1:FA>FA1:- File1:FA>FA1:-',
    Run(['+FA', '~130', '+FA1', '~10', '?', '+form', '~10', '?', '~150', '?']));
end;

procedure TMenuMouseTests.Press_OpensAtOnce;
begin
  AssertEquals('File1:FA>FA1:- File1:FA>FA1:-', Run(['+FA', '*FA', '~20', '?', '^FA', '~20', '?']));
end;

procedure TMenuMouseTests.Press_OfAnotherWhileOneIsOpen;
begin
  AssertEquals('File1:FB>FB1:-', Run(['+FA', '~130', '+FB', '*FB', '^FB', '~20', '?']));
  AssertEquals('none', Run(['+FA', '~130', '+FA2', '*FA2', '^FA2', '~20', '?']));
  AssertEquals('FA2', FClicked);
end;

procedure TMenuMouseTests.Bar_TheNextMenuOpensAtOnce;
begin
  AssertEquals('Edit1:- File1:- Edit1:-', Run(['+Edit', '~20', '?', '+File', '~20', '?', '+Edit', '~20', '?']));
end;

procedure TMenuMouseTests.Bar_FromAnOpenSubmenu;
begin
  AssertEquals('File1:FA>FA1:- Edit1:- Edit1:EA>EA1:-',
    Run(['+FA', '~130', '?', '+Edit', '~20', '?', '+EA', '~130', '?']));
end;

procedure TMenuMouseTests.Bar_MoveMadeWhileTheMenuOpened;
begin
  { the mouse is on Edit before File is on the screen, and rests there }
  FMoveAsItOpens := 'Edit';
  FBar.Items[0].OnPopup := FileOpens;
  AssertEquals('Edit1:-', Run(['~50', '?']));
end;

procedure TMenuMouseTests.Bar_PastAnItemWithoutAMenu;
begin
  AssertEquals('none Edit1:-', Run(['+Plain', '~20', '?', '+Edit', '~20', '?']));
  AssertEquals('', FClicked);
end;

procedure TMenuMouseTests.PressOutside_ClosesAll;
begin
  AssertEquals('none', Run(['+FA', '~130', '*form', '^form', '~20', '?']));
end;

initialization
  RegisterTest(TMenuMouseTests);
end.
