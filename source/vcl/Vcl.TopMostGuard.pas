/// <summary>
///   Prevents a modal dialog from hiding behind a "stay on top" window so that the app looks frozen.
/// </summary>
/// <remarks>
///   When a modal appears, its owner windows are blocked — if the modal lies under another "stay on top" window of
///   our app, it can neither be clicked nor brought out, and there is no way but to kill the app. VCL lowers "stay
///   on top" windows for a while during <c>ShowModal</c> (<c>NormalizeTopMosts</c>) but misses two cases:
///   <list type="bullet">
///     <item>"Stay on top" windows whose owner is not the main form (or app window) — floating windows owned by
///       another form, or windows without an owner.</item>
///     <item>Modals that are not VCL <c>ShowModal</c> — <c>Winapi.MessageBox</c>, task dialogs, common dialogs.
///       These block only the owner form and do not touch the app window, so VCL's lowering does not run (a message
///       box can end up under an ownerless "stay on top" window).</item>
///   </list>
///   So instead of relying on events it looks at the state: every 300ms it looks among this app's windows for a
///   "visible and enabled window whose owner is blocked" (= a modal), and if another "stay on top" window lies over it,
///   raises that modal to the "stay on top" layer. When it is no longer modal, it is restored. Windows the user set
///   to "stay on top" are not touched. In addition, if a modal is on no monitor (a detached monitor), it is moved
///   to the center of the owner window's monitor.
///   <c>Vcl.Forms</c> uses it, so apps that use platform forms get it without turning it on. To turn it off,
///   <c>TTopMostGuard.Enabled := False</c>.
/// </remarks>
unit Vcl.TopMostGuard;

interface

type
  TTopMostGuard = class
  public
    /// <summary>Looks once now (testing, diagnosis). Normally the timer calls it.</summary>
    class procedure Check; static;
    /// <summary>Turns it on and off. On by default.</summary>
    class procedure SetEnabled(AValue: Boolean); static;
    class function GetEnabled: Boolean; static;
  end;

implementation

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.Generics.Collections,
  Winapi.Windows,
  Winapi.MultiMon,
  Vcl.ExtCtrls;
{$ENDREGION}

const
  CHECK_MS = 300;
  { The owner stays where it is. Without SWP_NOOWNERZORDER Windows moves it along, and when it refuses the topmost
    layer (this program is not the one in front) both go to the same place, the owner last: over its own dialog. }
  LAYER_ONLY = SWP_NOMOVE or SWP_NOSIZE or SWP_NOACTIVATE or SWP_NOOWNERZORDER;

type
  TGuardHost = class
  strict private
    FTimer: TTimer;
    FPromoted: TList<HWND>;
    FMoved: TList<HWND>;
    procedure Tick(Sender: TObject);
  public
    constructor Create;
    destructor Destroy; override;
    procedure Check;
    property Timer: TTimer read FTimer;
  end;

  TWindowScan = record
    Modals: TList<HWND>;
    TopMosts: TList<HWND>;
  end;
  PWindowScan = ^TWindowScan;

var
  GHost: TGuardHost;
  GEnabled: Boolean = True;

function IsOurs(AWnd: HWND): Boolean;
begin
  var LPid: DWORD := 0;
  GetWindowThreadProcessId(AWnd, LPid);
  Result := LPid = GetCurrentProcessId;
end;

function IsTopMost(AWnd: HWND): Boolean;
begin
  Result := GetWindowLong(AWnd, GWL_EXSTYLE) and WS_EX_TOPMOST <> 0;
end;

{ 모달 — 보이고 켜졌고, 주인이 막혀 있다. }
function IsBlockingModal(AWnd: HWND): Boolean;
begin
  if not IsWindowVisible(AWnd) or not IsWindowEnabled(AWnd) then
  begin
    Exit(False);
  end;

  var LOwner := GetWindow(AWnd, GW_OWNER);
  Result := (LOwner <> 0) and not IsWindowEnabled(LOwner);
end;

function ScanProc(AWnd: HWND; AParam: LPARAM): BOOL; stdcall;
begin
  Result := True;
  if not IsOurs(AWnd) or not IsWindowVisible(AWnd) then
  begin
    Exit;
  end;

  var LScan := PWindowScan(AParam);
  if IsBlockingModal(AWnd) then
  begin
    LScan.Modals.Add(AWnd);
  end
  else
  if IsTopMost(AWnd) then
  begin
    LScan.TopMosts.Add(AWnd);
  end;
end;

{ 어느 모니터에도 없으면 주인의 모니터 작업 영역 가운데로. }
procedure BringOnScreen(AWnd: HWND);
begin
  if MonitorFromWindow(AWnd, MONITOR_DEFAULTTONULL) <> 0 then
  begin
    Exit;
  end;

  var LOwner := GetWindow(AWnd, GW_OWNER);
  var LMon := MonitorFromWindow(LOwner, MONITOR_DEFAULTTONEAREST);
  var LInfo: TMonitorInfo;
  LInfo.cbSize := SizeOf(LInfo);
  var R: TRect;
  if not GetMonitorInfo(LMon, @LInfo) or not GetWindowRect(AWnd, R) then
  begin
    Exit;
  end;

  var W := R.Width;
  var H := R.Height;
  var LWork := LInfo.rcWork;
  SetWindowPos(AWnd, 0, LWork.Left + (LWork.Width - W) div 2, LWork.Top + (LWork.Height - H) div 2, 0, 0,
    SWP_NOSIZE or SWP_NOZORDER or SWP_NOACTIVATE);
end;

function IsCovered(AWnd: HWND; ATopMosts: TList<HWND>): Boolean;
begin
  var LMine, LOther, LBoth: TRect;
  if GetWindowRect(AWnd, LMine) then
  begin
    for var W in ATopMosts do
    begin
      if GetWindowRect(W, LOther) and IntersectRect(LBoth, LMine, LOther) then
      begin
        Exit(True);
      end;
    end;
  end;
  Result := False;
end;

{$REGION 'TGuardHost'}
constructor TGuardHost.Create;
begin
  inherited;
  FPromoted := TList<HWND>.Create;
  FMoved := TList<HWND>.Create;
  FTimer := TTimer.Create(nil);
  FTimer.Interval := CHECK_MS;
  FTimer.OnTimer := Tick;
  FTimer.Enabled := GEnabled;
end;

destructor TGuardHost.Destroy;
begin
  FTimer.Free;
  FMoved.Free;
  FPromoted.Free;
  inherited;
end;

procedure TGuardHost.Tick(Sender: TObject);
begin
  try
    Check;
  except
    { 지키는 쪽이 앱을 넘어뜨리면 안 된다. }
  end;
end;

procedure TGuardHost.Check;
begin
  var LScan: TWindowScan;
  LScan.Modals := TList<HWND>.Create;
  LScan.TopMosts := TList<HWND>.Create;
  try
    EnumWindows(@ScanProc, LPARAM(@LScan));

    { 모달이 아니게 된 창은 우리가 올린 「항상 위」를 되돌린다. }
    for var I := FPromoted.Count - 1 downto 0 do
    begin
      var W := FPromoted[I];
      if not IsWindow(W) then
      begin
        FPromoted.Delete(I);
      end
      else
      if not LScan.Modals.Contains(W) then
      begin
        SetWindowPos(W, HWND_NOTOPMOST, 0, 0, 0, 0, LAYER_ONLY);
        FPromoted.Delete(I);
      end;
    end;

    for var I := FMoved.Count - 1 downto 0 do
    begin
      if not LScan.Modals.Contains(FMoved[I]) then
      begin
        FMoved.Delete(I);
      end;
    end;

    for var M in LScan.Modals do
    begin
      if not FMoved.Contains(M) then
      begin
        BringOnScreen(M);
        FMoved.Add(M);
      end;

      { only when a "stay on top" window lies over it: others, such as the input indicator Windows adds to the
        program, cannot hide it }
      if not IsTopMost(M) and IsCovered(M, LScan.TopMosts) then
      begin
        SetWindowPos(M, HWND_TOPMOST, 0, 0, 0, 0, LAYER_ONLY);
        if IsTopMost(M) then
        begin
          FPromoted.Add(M);
        end;
      end;
    end;
  finally
    LScan.TopMosts.Free;
    LScan.Modals.Free;
  end;
end;
{$ENDREGION}

{$REGION 'TTopMostGuard'}
class procedure TTopMostGuard.Check;
begin
  if Assigned(GHost) then
  begin
    GHost.Check;
  end;
end;

class procedure TTopMostGuard.SetEnabled(AValue: Boolean);
begin
  GEnabled := AValue;
  if Assigned(GHost) then
  begin
    GHost.Timer.Enabled := AValue;
  end;
end;

class function TTopMostGuard.GetEnabled: Boolean;
begin
  Result := GEnabled;
end;
{$ENDREGION}

initialization
  { 주의: 메인 스레드의 initialization — 타이머는 메시지 루프(모달 루프 포함)가 돌린다. 메시지 상자의 루프 안에서도 돈다. }
  { 주의: IDE(디자인 패키지가 이 유닛을 싣는다) 안에서는 돌리지 않는다 — IDE 의 창은 IDE 가 다룬다. }
  if (MainThreadID = GetCurrentThreadId) and not SameText(ExtractFileName(ParamStr(0)), 'bds.exe') then
  begin
    GHost := TGuardHost.Create;
  end;

finalization
  FreeAndNil(GHost);

end.
