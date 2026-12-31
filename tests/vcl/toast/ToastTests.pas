/// <summary>TToast from its showing to its going (2026-12-22: no toast ever appeared, its window was never made):
/// a window of its own over the others that takes no focus, round, one over the other, closed when its time is up.</summary>
unit ToastTests;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Types,
  Winapi.Windows,
  Winapi.Messages,
  fpcunit,
  testregistry,
  TestChk,
  Vcl.Toast,
  Vcl.Toast.Native;
{$ENDREGION}

type
  TToastTests = class(TTestCase)
  private
    { the toasts' windows on the screen }
    function Shown: TArray<HWND>;
    procedure Pump(AMilliseconds: Integer);
    { until so many are shown, or the time is up }
    function WaitShown(ACount, AMilliseconds: Integer): Boolean;
  protected
    procedure TearDown; override;
  published
    procedure Show_WindowOverTheOthers;
    procedure Show_TakesNoFocus;
    procedure Show_RoundCorners;
    procedure Show_TwoDoNotOverlap;
    procedure Show_GoesWhenItsTimeIsUp;
    procedure ClearAll_NoneLeft;
    procedure Native_NotRegisteredShowsTheOwn;
    procedure Native_WithoutTheOwn;
    procedure Native_UnknownIdIsNotShown;
  end;

implementation

function CollectToast(AWindow: HWND; AData: LPARAM): BOOL; stdcall;
type
  PWindows = ^TArray<HWND>;
begin
  Result := True;
  var Process: DWORD := 0;
  GetWindowThreadProcessId(AWindow, Process);
  if (Process = GetCurrentProcessId) and IsWindowVisible(AWindow) and
    (GetWindowLong(AWindow, GWL_EXSTYLE) and WS_EX_NOACTIVATE <> 0) then
    PWindows(AData)^ := PWindows(AData)^ + [AWindow];
end;

function TToastTests.Shown: TArray<HWND>;
begin
  Result := nil;
  EnumWindows(@CollectToast, LPARAM(@Result));
end;

procedure TToastTests.Pump(AMilliseconds: Integer);
begin
  var Until_ := GetTickCount64 + UInt64(AMilliseconds);
  repeat
    var Message: TMsg;
    while PeekMessage(Message, 0, 0, 0, PM_REMOVE) do
    begin
      TranslateMessage(Message);
      DispatchMessage(Message);
    end;
    Sleep(5);
  until GetTickCount64 >= Until_;
end;

function TToastTests.WaitShown(ACount, AMilliseconds: Integer): Boolean;
begin
  var Until_ := GetTickCount64 + UInt64(AMilliseconds);
  while (Length(Shown) <> ACount) and (GetTickCount64 < Until_) do
    Pump(20);
  Result := Length(Shown) = ACount;
end;

procedure TToastTests.TearDown;
begin
  TToast.ClearAll;
  Pump(50);
end;

procedure TToastTests.Native_NotRegisteredShowsTheOwn;
begin
  Chk.IsTrue(TSystemToast.Show('Done', 'Saved') = strNotRegistered, 'no id was given');
  Chk.IsTrue(WaitShown(1, 2000), 'the toast of the application instead');
end;

procedure TToastTests.Native_WithoutTheOwn;
begin
  TSystemToast.FallbackToAppToast := False;
  try
    Chk.IsTrue(TSystemToast.Show('Done', 'Saved') = strNotRegistered, 'it says so');
    Pump(300);
    Chk.AreEqual(0, Length(Shown), 'and shows nothing');
  finally
    TSystemToast.FallbackToAppToast := True;
  end;
end;

{ asked only: a real one would go to the user's notifications }
procedure TToastTests.Native_UnknownIdIsNotShown;
begin
  TSystemToast.Register('Lumi.Tests.NoSuchApplication');
  try
    var Answer := TSystemToast.CanShow;
    Chk.IsTrue(Answer = strNotRegistered, Format('an id Windows does not know (%d)', [Ord(Answer)]));
  finally
    TSystemToast.Register('');
  end;
end;

procedure TToastTests.Show_WindowOverTheOthers;
begin
  TToast.ShowSuccess('Saved', 5000);
  Pump(600);
  Chk.AreEqual(1, Length(Shown), 'one window');
  var Window := Shown[0];
  Chk.IsTrue(GetWindowLong(Window, GWL_EXSTYLE) and WS_EX_TOPMOST <> 0, 'over the others');
  Chk.IsTrue(GetWindowLong(Window, GWL_EXSTYLE) and WS_EX_TOOLWINDOW <> 0, 'not on the taskbar');
  var Alpha: Byte := 0;
  var Key: COLORREF := 0;
  var Flags: DWORD := 0;
  Chk.IsTrue(GetLayeredWindowAttributes(Window, @Key, @Alpha, @Flags) and (Alpha > 200), Format('faded in (%d)', [Alpha]));
  var Bounds, Area: TRect;
  GetWindowRect(Window, Bounds);
  SystemParametersInfo(SPI_GETWORKAREA, 0, @Area, 0);
  Chk.IsTrue((Bounds.Width > 100) and (Bounds.Height > 20) and (Bounds.Left >= Area.Left) and (Bounds.Top >= Area.Top) and
    (Bounds.Right <= Area.Right) and (Bounds.Bottom <= Area.Bottom), Format('on the screen (%d, %d, %d, %d)',
    [Bounds.Left, Bounds.Top, Bounds.Right, Bounds.Bottom]));
end;

procedure TToastTests.Show_TakesNoFocus;
begin
  var Before := GetForegroundWindow;
  TToast.ShowInfo('Quiet', 5000);
  Pump(300);
  Chk.AreEqual(1, Length(Shown), 'one window');
  Chk.IsTrue((GetForegroundWindow = Before) or (GetForegroundWindow <> Shown[0]), 'the window in front stays');
end;

procedure TToastTests.Show_RoundCorners;
begin
  TToast.ShowInfo('Round', 5000);
  Pump(100);
  Chk.AreEqual(1, Length(Shown), 'one window');
  var Region := CreateRectRgn(0, 0, 0, 0);
  try
    var Kind := GetWindowRgn(Shown[0], Region);
    Chk.IsTrue((Kind = COMPLEXREGION) and not PtInRegion(Region, 0, 0), Format('its corner is cut (%d)', [Kind]));
  finally
    DeleteObject(Region);
  end;
end;

procedure TToastTests.Show_TwoDoNotOverlap;
begin
  TToast.ShowInfo('First', 5000);
  TToast.ShowWarn('Second, with a text long enough to take more than the one line a short one takes in it', 5000);
  Pump(600);
  Chk.AreEqual(2, Length(Shown), 'two windows');
  var First, Second, Common: TRect;
  GetWindowRect(Shown[0], First);
  GetWindowRect(Shown[1], Second);
  Chk.IsFalse(IntersectRect(Common, First, Second), 'one over the other');
end;

procedure TToastTests.Show_GoesWhenItsTimeIsUp;
begin
  TToast.ShowInfo('Short', 200);
  Chk.IsTrue(WaitShown(1, 1000), 'shown');
  Chk.IsTrue(WaitShown(0, 5000), 'gone by itself');
end;

procedure TToastTests.ClearAll_NoneLeft;
begin
  TToast.ShowInfo('One', 5000);
  TToast.ShowInfo('Two', 5000);
  Chk.IsTrue(WaitShown(2, 1000), 'shown');
  TToast.ClearAll;
  Chk.IsTrue(WaitShown(0, 3000), 'none left');
end;

initialization
  RegisterTest(TToastTests);

end.
