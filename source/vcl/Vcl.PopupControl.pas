/// <summary>
///   A general popup container. Hosts a child control in a borderless floating window.
/// </summary>
unit Vcl.PopupControl;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.Types,
  Winapi.Windows,
  Winapi.Messages,
  Vcl.WinControls,
  Vcl.WinForms,
  Vcl.Controls,   // SCFadeInPopup*: the whole library uses the same rule for the appearing fade
  Vcl.Themes,
  Vcl.UIAProvider;
{$ENDREGION}

type
  /// <summary>
  ///   A general popup window. Hosts a child control and closes itself on an outside click.
  /// </summary>
  TPopupControl = class(TCustomWinForm, IAccessibleControl)
  strict private
    // UIA root provider: TPopupControl derives directly from TCustomWinForm, not from
    // TCustomControl, so it lacks the automatic TCustomControl.WMGetObject infrastructure. It replicates the
    // WM_GETOBJECT handling and lifetime pattern of Vcl.Controls.TCustomControl / Vcl.Bar.Popup(TPopupWindow).
    // The hosted content control (with its own HWND) appears in the UIA tree automatically as a child window,
    // so this root only exposes the popup window itself as a urPane (the content covers the child elements).
    // Hosting of the UIA root provider (creation, lifetime, release) is handled entirely by TUIAHost.
    FUIAHost: TUIAHost;
    procedure WMGetObject(var AMessage: TMessage); message WM_GETOBJECT;
  private
    FClosing: Boolean;
    FAnchorHeight: Integer;
    FContent: TWinControl;
    FOpener: TControl;
    FFocusStays: Boolean;
    FOnTake: TProc;
    FClosedByEsc: Boolean;
    { The window shown as an overlay, and the control that had the focus in that window before it appeared }
    FHost: Vcl.Base.Controls.TWinControl;
    FFocusBefore: Vcl.Base.Controls.TControl;
    { The opening control was on the screen when the popup appeared (without one: its window was) }
    FOpenedFromShown: Boolean;
    /// <summary>Returns the focus to the opening control if the focus is inside this popup or nowhere.</summary>
    procedure GiveFocusBack;
    /// <summary>Whether the focus of the opening window went somewhere other than the popup or the opening control;
/// if so, the popup closes and leaves the focus there.</summary>
    function  FocusWentOn: Boolean;
    /// <summary>Whether the opening control, or its window, is freed, hidden or closed since the popup appeared: nothing
    /// is left that what is picked could go to, so the popup closes.</summary>
    function  OpenerIsGone: Boolean;
    function  OpenerIsShown: Boolean;
    procedure SetOpener(AValue: TControl);
    /// <summary>Records where the focus is in the opening window. Lets go when that control goes away.</summary>
    procedure KeepFocusBefore(AHost: Vcl.Base.Controls.TWinControl);
    /// <summary>Shows the popup as an overlay inside the opening control's window (if it fits). Returns False if it
/// cannot; then it is shown in its own window.</summary>
    function ShowInsideOpener(AX, AY: Integer): Boolean;
    /// <summary>The loop while shown as an overlay, until closed. Focus uses the opening window's and is returned
/// on close.</summary>
    procedure RunInside;
    /// <summary>If the next message is Alt+F4, closes all open popups (without taking the selection) and gives the
/// key back to the opening window, so that window closes.</summary>
    function ClosesForWindow: Boolean;

    procedure CMDialogKey(var AMsg: TCMDialogKey); message CM_DIALOGKEY;
    procedure WMActivate(var AMsg: TWMActivate); message WM_ACTIVATE;
    procedure WMMouseActivate(var AMsg: TWMMouseActivate); message WM_MOUSEACTIVATE;
    procedure WMSysChar(var AMsg: TWMKey); message WM_SYSCHAR;
  protected
    procedure CreateParams(var AParams: TCreateParams); override;
    procedure Notification(AComponent: TComponent; AOperation: TOperation); override;
    /// <summary>Returns activation to the window that was in the foreground before the popup opened.</summary>
    /// <param name="APrevWnd">Handle of the window to return to. Does nothing if 0 or already gone.</param>
    procedure RestoreForeground(APrevWnd: HWND);

    // IAccessibleControl: popup host root (urPane). Content elements are exposed by the child control.
    function  UIARole: TUIARole;
    function  UIAName: string;
    function  UIAValue: string;
    function  UIAPatterns: TUIAPatterns;
    function  UIAEnabled: Boolean;
    procedure UIAInvoke;
    function  UIAToggleState: TUIAToggle;
    procedure UIAToggle;
    function  UIAReadOnly: Boolean;
    procedure UIASetValue(const AValue: string);
    function  UIAElements: TUIAElements;
    procedure UIAElementInvoke(const AId: Integer);
    procedure UIAElementSelect(const AId: Integer);
    procedure UIAElementExpand(const AId: Integer; AExpand: Boolean);
    function  UIASelected: Boolean;
    procedure UIASelectSelf;
    procedure UIAElementToggle(const AId: Integer);
    function  UIARange: TUIARange;
    procedure UIARangeSetValue(const AValue: Double);
    function  UIAExpanded: Boolean;
    procedure UIAExpandSelf(const AExpand: Boolean);
  public
    /// <summary>
    ///   Creates a borderless top-level popup holding <paramref name="AContent"/>. Its size follows the content, and
    ///   the content becomes a child of this window (<c>alClient</c>). <see cref="ShowAt"/> shows it.
    /// </summary>
    /// <param name="AContent">The control to hold. <c>nil</c> gives an empty popup.</param>
    /// <remarks>
    ///   Warning: the content becomes a child of this window, so freeing the popup also frees the content
    ///   (VCL child destruction). To reuse the content, restore its <c>Parent</c> before freeing.
    /// </remarks>
    constructor CreatePopup(AContent: TWinControl);
    destructor Destroy; override;

    /// <summary>
    ///   Closes the popup.
    /// </summary>
    procedure ClosePopup;
    /// <summary>Closes and hides at once. If the focus was inside, it returns to the opening control.</summary>
    procedure CloseAtOnce;
    /// <summary>If there are more fields inside, Tab cycles among them; at the end it closes the popup and goes to
/// the field after the opening control.</summary>
    function KeepsTab: Boolean; override;
    function TabPastEnd(ABackwards: Boolean): Boolean; override;
    /// <summary>Puts in the selection (<see cref="OnTake"/>) and closes. A popup that does not know its opening
/// control leaves things as they are.</summary>
    function LeaveByKey: Boolean; override;
    /// <summary>
    ///   Shows the popup at screen coordinates. Runs as a modal loop.
    /// </summary>
    procedure ShowAt(AX, AY: Integer);
    /// <summary>Height in pixels of the anchor control the popup is attached to, including the gap. When flipping
/// upward, the popup is raised by that much so it does not cover the control.</summary>
    property AnchorHeight: Integer read FAnchorHeight write FAnchorHeight;
    /// <summary>
    ///   The opening control (combo, date field, color button). If set, the popup is shown as an overlay inside that
    ///   control's window (without a window, as GPUI does), so activation does not move. Otherwise inside the
    ///   foreground form. If it does not fit in the window, it uses its own window as before.
    /// </summary>
    property Opener: TControl read FOpener write SetOpener;
    /// <summary>
    ///   A popup where the keyboard stays with the opening control (a combo's list, a number field's calculator).
    ///   Even as its own window it does not take activation; if it did, further typing would go to the popup
    ///   instead of the field.
    /// </summary>
    property FocusStays: Boolean read FFocusStays write FFocusStays;
    /// <summary>The inner control that gets the focus when shown. It is the one given to <see cref="CreatePopup"/>;
/// if added later, set it here.</summary>
    property Content: TWinControl read FContent write FContent;
    /// <summary>Called when leaving with Tab or Alt+letter: if something was picked inside with the keys, it is put
/// in as with Enter.</summary>
    property OnTake: TProc read FOnTake write FOnTake;
    /// <summary>Closed by Esc.</summary>
    property ClosedByEsc: Boolean read FClosedByEsc;
    /// <summary>True while closing has been decided but <c>ShowAt</c> has not returned yet.</summary>
    property Closing: Boolean read FClosing;
    /// <summary>While shown as an overlay, a press outside closes it (that press does not reach the control
/// below).</summary>
    function OverlayOutsidePress: Boolean; override;

    /// <summary>Gives focus only when it can: silently passes if it cannot receive it.</summary>
    /// <remarks>
    ///   Warning: VCL <c>SetFocus</c> throws <c>EInvalidOperation</c> when hidden or disabled.
    ///   Focus is a convenience, so failure has no reason to be an exception.
    /// </remarks>
    procedure SetFocus; override;
  end;

/// <summary>
///   Returns whether a TPopupControl is active.
/// </summary>
function HasActivePopupControl: Boolean;

/// <summary>Whether all open drop-downs are shown as overlays inside the opening window. False if none is
/// open.</summary>
function PopupControlsShownInside: Boolean;
/// <summary>Position and size of the open drop-downs (text for tests and diagnostics).</summary>
function PopupControlsPlaces: string;

/// <summary>
///   Immediately closes every open popup that does not contain <paramref name="AFrom"/>.
/// </summary>
/// <remarks>
///   Warning: only one drop-down is open at a time.
///   A popup that is deactivated only sets <c>FClosing</c> and goes away when its own message loop ends; if the
///   new popup's loop runs inside it, the previous popup's loop cannot finish and it stays on screen. So the
///   previous one is hidden before opening the new popup.
///   <para>Warning: a popup that contains <paramref name="AFrom"/> (e.g. a combo inside a drop-down panel) is
///   kept, since it is the parent.</para>
/// </remarks>
/// <param name="AFrom">The control opening the new popup.</param>
procedure CloseUnrelatedPopups(AFrom: TControl);

/// <summary>
///   When a mouse press reaches window <paramref name="AHit"/>: if it is outside the open popup windows, closes
///   them all and returns True (the press ends there). This is the mouse hook's decision that lets an outside
///   press close a popup even when the popup could not become the active window (did not come to the front).
/// </summary>
function ClosePopupsOnPress(AHit: HWND): Boolean;

/// <summary>
///   When a form passes activation to window <paramref name="ATo"/>, closes the popups that were shown without
///   activation (<see cref="TPopupControl.FocusStays"/>). Returns True if any was closed.
/// </summary>
function ClosePopupsOnDeactivate(ATo: HWND): Boolean;

var
  /// <summary>
  ///   For tests: when set, <c>ShowAt</c> calls this instead of showing a window. The test works on the content of
  ///   the popup it receives (list, buttons) by clicking directly, or calls <c>ClosePopup</c>. When it returns, the
  ///   popup is considered closed.
  /// </summary>
  /// <remarks>
  ///   Warning: not for application code. It skips the modal loop and taking the foreground, so a test process does
  ///   not take over the user's screen and input, and does not get stuck in an endless loop.
  /// </remarks>
  PopupDriver: TProc<TPopupControl>;

implementation

{$REGION 'Standalone'}

var
  GPopupControlCount: Integer = 0;
  GPopupPressSeen: Integer = 0;
  GPopupPressClosed: Integer = 0;
  { a press outside every popup window closes them (a thread's mouse hook, kept while one is open): a popup does not
    always become the active window (the foreground refused), so its deactivation alone does not close it }
  GPopupPressHook: HHOOK = 0;
  { 지금 ShowAt 루프를 돌고 있는 팝업들 — 연 차례대로. }
  GOpenPopups: TArray<TPopupControl>;

function PopupControlsPlaces: string;
begin
  Result := Format('hook=%d seen=%d closed=%d ', [Ord(GPopupPressHook <> 0), GPopupPressSeen, GPopupPressClosed]);
  for var LPopup in GOpenPopups do
    Result := Result + Format('%d,%d %dx%d ', [LPopup.Left, LPopup.Top, LPopup.Width, LPopup.Height]);
end;

function PopupControlsShownInside: Boolean;
begin
  Result := Length(GOpenPopups) > 0;
  for var LPopup in GOpenPopups do
    if not LPopup.ShownInside then
      Exit(False);
end;

function HasActivePopupControl: Boolean;
begin
  Result := GPopupControlCount > 0;
end;

procedure CloseUnrelatedPopups(AFrom: TControl);
begin
  for var LPopup in GOpenPopups do
  begin
    if Assigned(AFrom) and LPopup.ContainsControl(AFrom) then
    begin
      Continue;
    end;

    { 주의: 곧바로 숨긴다 — FClosing 만 세우면 루프가 끝날 때까지(= 새 팝업이 닫힐 때까지) 화면에 남는다. }
    LPopup.CloseAtOnce;
  end;
end;

function ClosePopupsOnDeactivate(ATo: HWND): Boolean;
begin
  Result := False;
  for var LPopup in GOpenPopups do
    if LPopup.FocusStays and not LPopup.ShownInside and not LPopup.Closing and
      not (LPopup.HandleAllocated and (LPopup.Handle = ATo)) then
    begin
      LPopup.CloseAtOnce;
      { 활성화 메시지는 보낸 것이라 기다리는 루프를 깨우지 않을 수 있다 }
      PostMessage(LPopup.Handle, WM_NULL, 0, 0);
      Result := True;
    end;
end;

function ClosePopupsOnPress(AHit: HWND): Boolean;
begin
  Result := False;
  var Windows := 0;
  var Inside := False;
  for var LPopup in GOpenPopups do
    if not LPopup.ShownInside and LPopup.HandleAllocated then
    begin
      Inc(Windows);
      if (AHit = LPopup.Handle) or IsChild(LPopup.Handle, AHit) then
        Inside := True;
    end;
  if (Windows > 0) and not Inside then
  begin
    Inc(GPopupPressClosed);
    CloseUnrelatedPopups(nil);
    Result := True;
  end;
end;

function PopupPressHookProc(ACode: Integer; AWParam: WPARAM; ALParam: LPARAM): LRESULT; stdcall;
begin
  if (ACode >= 0) and not Assigned(PopupDriver) then
    case AWParam of
      WM_LBUTTONDOWN, WM_RBUTTONDOWN, WM_MBUTTONDOWN, WM_NCLBUTTONDOWN, WM_NCRBUTTONDOWN, WM_NCMBUTTONDOWN:
        begin
          Inc(GPopupPressSeen);
          { a press only closes them: the control under it does not get it }
          if ClosePopupsOnPress(PMOUSEHOOKSTRUCT(ALParam)^.hwnd) then
            Exit(1);
        end;
    end;
  Result := CallNextHookEx(GPopupPressHook, ACode, AWParam, ALParam);
end;

procedure RegisterOpenPopup(APopup: TPopupControl; AWindowed: Boolean);
begin
  GOpenPopups := GOpenPopups + [APopup];
  { only a popup of its own window needs the hook: one inside the window is closed by the window's press handling }
  if AWindowed and (GPopupPressHook = 0) and not Assigned(PopupDriver) then
    GPopupPressHook := SetWindowsHookEx(WH_MOUSE, @PopupPressHookProc, 0, GetCurrentThreadId);
end;

procedure UnregisterOpenPopup(APopup: TPopupControl);
begin
  for var I := High(GOpenPopups) downto 0 do
  begin
    if GOpenPopups[I] = APopup then
    begin
      Delete(GOpenPopups, I, 1);
    end;
  end;
  if (Length(GOpenPopups) = 0) and (GPopupPressHook <> 0) then
  begin
    UnhookWindowsHookEx(GPopupPressHook);
    GPopupPressHook := 0;
  end;
end;

{$ENDREGION}

{$REGION 'TPopupControl'}

constructor TPopupControl.CreatePopup(AContent: TWinControl);
begin
  inherited CreateNew(nil);

  { 주의: <b>콘텐츠와 같은 배율로 먼저 맞춘다.</b> VCL 의 <c>CreateNew</c> 는 DPI 를
    맞춰 주지 않아 이 창의 <c>CurrentPPI</c> 는 96 인데, 넘겨받은 콘텐츠는 150% 화면의
    폼에서 만들어져 144 다. 그대로 <c>Parent</c> 를 바꾸면 <b>VCL 이 자식을 새 부모의
    배율로 다시 재어</b> 콘텐츠가 그 자리에서 3분의 2로 줄어든다.
    주의: 붙이기 <b>전에</b> 해야 한다 — 붙은 뒤에는 이미 줄어든 뒤다. }
  if (AContent <> nil) and (AContent.CurrentPPI > 0) then
  begin
    ScaleForPPI(AContent.CurrentPPI);
  end
  else
  begin
    ScaleForCurrentDPI;
  end;

  FContent := AContent;
  FClosing := False;
  FClosedByEsc := False;

  BorderStyle := bsNone;
  FormStyle := fsStayOnTop;
  Position := poDesigned;

  if FContent <> nil then
  begin
    Width := FContent.Width;
    Height := FContent.Height;
    FContent.Parent := Self;
    FContent.Align := alClient;
  end;
end;

destructor TPopupControl.Destroy;
begin
  { 주의: 루프 도중 파괴돼도 목록에 죽은 참조가 남지 않게. }
  UnregisterOpenPopup(Self);

  // UIA 프로바이더 정리 — 무효화·연결 해제·SendMessage 컨텍스트 예외 처리까지
  // TUIAHost.Release 안에 있다.
  FUIAHost.Release;

  inherited;
end;

procedure TPopupControl.WMGetObject(var AMessage: TMessage);
begin
  { 안의 컨트롤은 창이 없어 이 창이 대신 알려야 한다 — 플랫폼의 답(컨트롤 나무 전체)이 먼저다. TUIAHost 의 것은 창 하나만
    알려, 제 창으로 뜬 달력이나 계산기의 단추를 화면 낭독기와 시험이 찾지 못했다. }
  if Assigned(AutomationGetObject) then
  begin
    inherited;
  end
  else
  // 소멸 중 가드·루트 판별·프로바이더 생성은 전부 TUIAHost 안에 있다.
  if not FUIAHost.HandleGetObject(Self, AMessage) then
  begin
    inherited;
  end;
end;

procedure TPopupControl.ClosePopup;
begin
  FClosing := True;
end;

procedure TPopupControl.CloseAtOnce;
begin
  ClosePopup;

  { VCL 의 Visible 은 건드리지 않는다: 루프는 FClosing 을 보고 나가고, 정리는 ShowAt 의 finally 가 한다. }
  if ShownInside then
  begin
    GiveFocusBack;
    Hide;
  end
  else
  if HandleAllocated then
  begin
    ShowWindow(Handle, SW_HIDE);
  end;
end;

procedure TPopupControl.KeepFocusBefore(AHost: Vcl.Base.Controls.TWinControl);
begin
  FHost := AHost;
  if Assigned(FHost) then
  begin
    FHost.FreeNotification(Self);
  end;

  FFocusBefore := if Assigned(AHost) then AHost.FocusedControl else nil;
  if Assigned(FFocusBefore) then
  begin
    FFocusBefore.FreeNotification(Self);
  end;

  FOpenedFromShown := OpenerIsShown;
end;

function TPopupControl.OpenerIsShown: Boolean;
begin
  Result := if Assigned(FOpener) then FOpener.Showing
    else Assigned(FHost) and (FHost.Handle <> 0) and IsWindowVisible(FHost.Handle);
end;

function TPopupControl.OpenerIsGone: Boolean;
begin
  Result := FOpenedFromShown and not OpenerIsShown;
end;

procedure TPopupControl.Notification(AComponent: TComponent; AOperation: TOperation);
begin
  inherited;

  if AOperation = opRemove then
  begin
    if AComponent = FFocusBefore then
    begin
      FFocusBefore := nil;
    end;

    if AComponent = FHost then
    begin
      FHost := nil;
    end;

    if AComponent = FOpener then
    begin
      FOpener := nil;
      ClosePopup;
    end;
  end;
end;

procedure TPopupControl.SetOpener(AValue: TControl);
begin
  FOpener := AValue;
  if Assigned(FOpener) then
  begin
    FOpener.FreeNotification(Self);
  end;
end;

procedure TPopupControl.GiveFocusBack;
begin
  if not Assigned(FHost) or not Assigned(FFocusBefore) then
  begin
    Exit;
  end;

  var LFocused := FHost.FocusedControl;
  if (not Assigned(LFocused) or HoldsControl(LFocused)) and
    not (csDestroying in FFocusBefore.ComponentState) and FFocusBefore.CanFocus then
  begin
    FFocusBefore.SetFocus;
  end;
end;

function TPopupControl.FocusWentOn: Boolean;
begin
  Result := False;
  if not Assigned(FHost) or not Assigned(FFocusBefore) then
  begin
    Exit;
  end;

  var LFocused := FHost.FocusedControl;
  Result := Assigned(LFocused) and (LFocused <> FFocusBefore) and not HoldsControl(LFocused) and
    not (Assigned(FOpener) and FOpener.HoldsControl(LFocused));

  { 이 팝업 안의 콤보가 연 목록처럼, 위에 뜬 다른 팝업에 있는 것은 떠난 것이 아니다 }
  if Result then
    for var LPopup in GOpenPopups do
      if (LPopup <> Self) and LPopup.HoldsControl(LFocused) then
        Exit(False);
end;

function TPopupControl.KeepsTab: Boolean;
begin
  Result := True;
end;

function TPopupControl.LeaveByKey: Boolean;
begin
  Result := True;
  if FClosing or not Assigned(FOpener) then
  begin
    Exit;
  end;

  if Assigned(FOnTake) then
  begin
    FOnTake();
  end;

  CloseAtOnce;
end;

function TPopupControl.TabPastEnd(ABackwards: Boolean): Boolean;
begin
  Result := False;
  if not Assigned(FOpener) then
  begin
    Exit;
  end;

  { 연 컨트롤에게 그 Tab 을 다시 준다 — 다음 칸이 어디인지는 그것이 안다(그리드의 편집기는 옆 셀로 간다).
    주의: 보내지 않고 부친다. 이 팝업의 루프가 끝난 뒤에 와야 연 컨트롤이 닫힌 상태에서 받는다. }
  var LWindow := FOpener.WindowControl;
  LeaveByKey;
  if Assigned(LWindow) and (LWindow.Handle <> 0) then
  begin
    PostMessage(LWindow.Handle, WM_KEYDOWN, VK_TAB, 1);
  end;
  Result := True;
end;

procedure TPopupControl.WMSysChar(var AMsg: TWMKey);
begin
  { 제 창으로 뜬 팝업의 Alt+글자는 연 폼의 라벨·단추 글쇠다 }
  if not ShownInside and Assigned(FOpener) and (AMsg.CharCode > Ord(' ')) then
  begin
    var LWindow := FOpener.WindowControl;
    if Assigned(LWindow) and (LWindow <> Self) and (LWindow.Handle <> 0) then
    begin
      LeaveByKey;
      PostMessage(LWindow.Handle, WM_SYSCHAR, AMsg.CharCode, AMsg.KeyData);
      AMsg.Result := 0;

      Exit;
    end;
  end;

  inherited;
end;

procedure TPopupControl.WMMouseActivate(var AMsg: TWMMouseActivate);
begin
  if FFocusStays then
  begin
    AMsg.Result := MA_NOACTIVATE;

    Exit;
  end;

  inherited;
end;

procedure TPopupControl.CreateParams(var AParams: TCreateParams);
begin
  inherited;
  AParams.Style := WS_POPUP;
  AParams.ExStyle := WS_EX_TOOLWINDOW or WS_EX_TOPMOST;
  if FFocusStays then
  begin
    AParams.ExStyle := AParams.ExStyle or WS_EX_NOACTIVATE;
  end;
end;

procedure TPopupControl.ShowAt(AX, AY: Integer);
begin
  { 키보드가 연 컨트롤에 남는 팝업인데 포커스가 다른 데 있으면(코드가 목록을 열었거나, 고른 뒤 편집기로 옮겨 간 콤보를
    다시 열었을 때) 연 컨트롤에 포커스를 준다 — 그러지 않으면 화살표와 Esc 가 열린 목록이 아니라 거기로 간다. }
  if FFocusStays and not Assigned(PopupDriver) and Assigned(FOpener) then
  begin
    var LWindow := FOpener.WindowControl;
    if Assigned(LWindow) and FOpener.CanFocus and not FOpener.HoldsControl(LWindow.FocusedControl) then
    begin
      FOpener.SetFocus;
      { 떠난 칸의 OnExit 이 연 컨트롤을 없앴다 }
      if not Assigned(FOpener) then
      begin
        Exit;
      end;
    end;
  end;

  var LMonitor := Screen.MonitorFromPoint(Point(AX, AY));

  // 주의: 부모 없이 만든 콘텐츠(Create(nil))는 CurrentPPI 가 96 에 머물러, CreatePopup 이 그 배율을
  //   따르면 150% 화면에서 팝업이 통째로 96DPI 크기로 뜬다. 뜰 모니터의 DPI 로 맞춘다 —
  //   경계 계산보다 먼저여야 크기가 맞는다.
  // 주의: <b><c>CurrentPPI</c> 와 견주지 않는다</b>. 핸들이 있으면 그것은 VCL 이 쥔 배율이
  //   아니라 <b>창의 실제 DPI</b>(<c>GetDpiForWindow</c>)라, 창이 이미 그 모니터에 있으면 둘이 같아
  //   보여 <b>맞추기를 건너뛰고</b> VCL 의 배율은 96 에 남는다 — 줄은 크게 그리는데 창은 96 크기라
  //   목록이 모자란다. <c>ScaleForPPI</c> 는 VCL 이 쥔 값과 같으면 스스로 아무것도 하지 않는다.
  if Assigned(LMonitor) and (LMonitor.PixelsPerInch > 0) then
  begin
    ScaleForPPI(LMonitor.PixelsPerInch);
  end;

  { 연 창 안에 들어가면 그 창의 오버레이로(모니터 보정 전의 자리로 판단한다 — 창 안에선 창에 맞춘다).
    주의: 자동화 드라이버(PopupDriver)가 있으면 그것이 창을 다루므로 전처럼 제 창으로. }
  if not Assigned(PopupDriver) and ShowInsideOpener(AX, AY) then
  begin
    RunInside;
    Exit;
  end;

  if LMonitor <> nil then
  begin
    if AX + Width > LMonitor.WorkareaRect.Right then
      AX := LMonitor.WorkareaRect.Right - Width;
    { 주의: 아래에 자리가 없어 위로 뒤집을 때는 <b>기준 컨트롤의 높이만큼 더</b> 올린다. 넘어온 Y 는 컨트롤의
      아래 끝이라, 팝업 높이만 빼면 팝업이 컨트롤을 덮어 친 글자가 보이지 않는다. }
    if AY + Height > LMonitor.WorkareaRect.Bottom then
      AY := AY - Height - FAnchorHeight;
    if AX < LMonitor.WorkareaRect.Left then
      AX := LMonitor.WorkareaRect.Left;
    if AY < LMonitor.WorkareaRect.Top then
      AY := LMonitor.WorkareaRect.Top;
  end;

  Left := AX;
  Top := AY;

  Inc(GPopupControlCount);
  RegisterOpenPopup(Self, True);

  if Assigned(PopupDriver) then
  begin
    try
      HandleNeeded;
      PopupDriver(Self);
    finally
      Dec(GPopupControlCount);
      UnregisterOpenPopup(Self);
    end;

    Exit;
  end;

  { 주의: 열기 직전의 포그라운드 창을 기억한다 — 닫을 때 돌려주기 위해서다. 팝업 메뉴가
    호스팅한 콤보의 드롭다운처럼, 이 창을 띄운 쪽이 활성화를 잃으면 스스로 닫히는
    창일 수 있다. 돌려주지 않으면 드롭다운을 고른 뒤 메뉴가 죽은 채로 남는다. }
  var LPrevForeground := GetForegroundWindow;
  AttachPopupOwner(Self, LPrevForeground);
  KeepFocusBefore(if Assigned(FOpener) then FOpener.WindowControl else nil);
  ShowActivated := not FFocusStays;

  { 등장 페이드 — 툭 튀어나오지 않게. 보이기 전에 투명하게 만들어 두어야 첫 프레임이
    번쩍이지 않는다. }
  FadeInPopupPrepare(Self);
  Show;
  FadeInPopupRun(Self);

  if not FFocusStays then
  begin
    SetForegroundWindow(Handle);
  end;

  { 콘텐츠 컨트롤에 키보드 포커스 전달 }
  if FFocusStays then
    { 키보드는 연 컨트롤에 남는다 }
  else
  if (FContent <> nil) and FContent.TabStop and FContent.CanFocus then
    FContent.SetFocus
  else
  begin
    for var I := 0 to ControlCount - 1 do
    begin
      if (Controls[I] is TWinControl) and TWinControl(Controls[I]).TabStop and TWinControl(Controls[I]).CanFocus then
      begin
        TWinControl(Controls[I]).SetFocus;
        Break;
      end;
    end;
  end;

  try
    while Visible and not FClosing do
    begin
      if ClosesForWindow then
        Break;
      Application.HandleMessage;
      if Application.Terminated or FocusWentOn or OpenerIsGone then
        Break;
    end;
  finally
    Dec(GPopupControlCount);
    UnregisterOpenPopup(Self);
    { HandleMessage 루프 도중 팝업이 파괴됐을 수 있다 — 핸들이 사라진 폼에
      Hide 를 호출하면 폴트한다. csDestroying 일 때는 건너뛴다. }
    if not (csDestroying in ComponentState) then
      Hide;

    { 활성화를 가져온 적이 없으면 돌려줄 것도 없다 }
    if not FFocusStays then
      RestoreForeground(LPrevForeground);
  end;
end;

function TPopupControl.ClosesForWindow: Boolean;
begin
  var LKey: MSG;
  Result := PeekMessage(LKey, 0, 0, 0, PM_NOREMOVE) and (LKey.message = WM_SYSKEYDOWN) and (LKey.wParam = VK_F4) and
    PeekMessage(LKey, 0, WM_SYSKEYDOWN, WM_SYSKEYDOWN, PM_REMOVE);
  if not Result then
  begin
    Exit;
  end;

  { 팝업 안에서 연 팝업이면 맨 처음 것을 연 창 }
  var LFirst := GOpenPopups[0];
  var LWindow := if Assigned(LFirst.FOpener) then LFirst.FOpener.WindowControl else LFirst.FHost;
  var LHandle := if Assigned(LWindow) then LWindow.Handle else 0;
  CloseUnrelatedPopups(nil);

  { Windows 는 Alt+F4 로 활성 창을 닫는다. 키는 부친다 — 루프가 모두 끝난 뒤에 받는다 }
  if LHandle <> 0 then
  begin
    SetActiveWindow(GetAncestor(LHandle, GA_ROOT));
    PostMessage(LHandle, LKey.message, LKey.wParam, LKey.lParam);
  end;
end;

function TPopupControl.ShowInsideOpener(AX, AY: Integer): Boolean;
begin
  Result := False;
  if HandleAllocated then
    Exit;
  var LHost: Vcl.Base.Controls.TWinControl := nil;
  if Assigned(FOpener) then
    LHost := FOpener.WindowControl
  else
    LHost := Vcl.Base.Forms.FormOfWindow(GetForegroundWindow);
  if (LHost = nil) or (LHost = Self) or (LHost.Handle = 0) then
    Exit;
  var LClient: TRect;
  if not Winapi.Windows.GetClientRect(LHost.Handle, LClient) then
    Exit;
  var LOrigin := Point(0, 0);
  Winapi.Windows.ClientToScreen(LHost.Handle, LOrigin);
  LClient.Offset(LOrigin.X, LOrigin.Y);
  if (Width > LClient.Width) or (Height > LClient.Height) then
    Exit;
  { 아래에 자리가 없으면 연 컨트롤 위로(모니터 보정과 같은 규칙), 옆은 창 안으로 민다 }
  if AY + Height > LClient.Bottom then
    AY := AY - Height - FAnchorHeight;
  if AX + Width > LClient.Right then
    AX := LClient.Right - Width;
  if AX < LClient.Left then
    AX := LClient.Left;
  if AY < LClient.Top then
    AY := LClient.Top;
  { 그 자리에 자식 창(IDE 의 디자이너)이 있으면 그 아래에 가린다 — 제 창으로 }
  if Vcl.Base.Forms.ChildWindowOver(LHost, Rect(AX, AY, AX + Width, AY + Height)) then
    Exit;
  var LScale := LHost.Scale;
  Result := ShowInside(LHost, (AX - LOrigin.X) / LScale, (AY - LOrigin.Y) / LScale);
  if Result then
    Visible := True;
end;

procedure TPopupControl.RunInside;
begin
  KeepFocusBefore(WindowControl);
  Inc(GPopupControlCount);
  RegisterOpenPopup(Self, False);
  try
    { 콘텐츠 컨트롤에 키보드 포커스 — 연 창의 포커스 체계 안에서 }
    if (FContent <> nil) and FContent.TabStop and FContent.CanFocus then
      FContent.SetFocus;
    while ShownInside and not FClosing do
    begin
      if ClosesForWindow then
        Break;
      Application.HandleMessage;
      if Application.Terminated or FocusWentOn or OpenerIsGone then
        Break;
    end;
  finally
    Dec(GPopupControlCount);
    UnregisterOpenPopup(Self);
    { 포커스가 아직 여기 있으면 연 컨트롤에 돌려준다. 이미 다른 칸으로 갔으면(Tab) 그대로 둔다 }
    GiveFocusBack;
    if not (csDestroying in ComponentState) then
      Hide;
  end;
end;

function TPopupControl.OverlayOutsidePress: Boolean;
begin
  ClosePopup;
  Result := True;
end;

procedure TPopupControl.SetFocus;
begin
  if not CanTakeFocus(Self) then
  begin
    Exit;
  end;

  inherited SetFocus;
end;

{ 열기 전 포그라운드였던 창에 활성화를 돌려준다.

  주의: 단, 지금 포그라운드가 <b>다른 프로세스</b>면 돌려주지 않는다 — 사용자가 다른 앱을
  클릭해서 이 팝업이 닫힌 경우이고, 거기서 활성화를 빼앗아 오면 남의 창을 가로채는
  꼴이 된다. }
procedure TPopupControl.RestoreForeground(APrevWnd: HWND);
begin
  { closed while the popup was open: a hidden window is not activated }
  if (APrevWnd = 0) or not IsWindowVisible(APrevWnd) then
  begin
    Exit;
  end;

  var LFore := GetForegroundWindow;
  if LFore = APrevWnd then
  begin
    Exit;
  end;

  var LPid: DWORD := 0;
  if LFore <> 0 then
  begin
    GetWindowThreadProcessId(LFore, LPid);
  end;

  if LPid <> GetCurrentProcessId then
  begin
    Exit;
  end;

  SetForegroundWindow(APrevWnd);
end;

procedure TPopupControl.CMDialogKey(var AMsg: TCMDialogKey);
begin
  // ESC 키 → 팝업 닫기. 모든 팝업 종류(달력·콤보 등)에 공통 적용
  if AMsg.CharCode = VK_ESCAPE then
  begin
    FClosedByEsc := not FClosing;
    ClosePopup;
    AMsg.Result := 1;
    Exit;
  end;

  inherited;
end;

procedure TPopupControl.WMActivate(var AMsg: TWMActivate);
begin
  inherited;

  if AMsg.Active = WA_INACTIVE then
    ClosePopup;
end;

{ ---- IAccessibleControl — 팝업 호스트 루트(urPane). 호스팅하는 콘텐츠 컨트롤이 자체 HWND 로
  UIA 트리에 자식으로 자동 노출되므로, 루트는 팝업 창 자체만 최소 노출한다(내부 요소 없음). }

function TPopupControl.UIARole: TUIARole;
begin
  Result := urPane;
end;

function TPopupControl.UIAName: string;
begin
  Result := Hint;
  if Result = '' then
  begin
    Result := Name;
  end;
end;

function TPopupControl.UIAValue: string;
begin
  Result := '';
end;

function TPopupControl.UIAPatterns: TUIAPatterns;
begin
  // 팝업 호스트 루트는 패턴 없음(콘텐츠 컨트롤이 자체 패턴을 노출).
  Result := [];
end;

function TPopupControl.UIAEnabled: Boolean;
begin
  Result := Enabled;
end;

procedure TPopupControl.UIAInvoke;
begin
  // no-op.
end;

function TPopupControl.UIAToggleState: TUIAToggle;
begin
  Result := utOff;
end;

procedure TPopupControl.UIAToggle;
begin
  // no-op.
end;

function TPopupControl.UIAReadOnly: Boolean;
begin
  Result := True;
end;

procedure TPopupControl.UIASetValue(const AValue: string);
begin
  // no-op.
end;

function TPopupControl.UIAElements: TUIAElements;
begin
  // 콘텐츠는 자식 컨트롤(자체 HWND)이 노출 — 루트는 내부 요소 없음.
  Result := nil;
end;

procedure TPopupControl.UIAElementInvoke(const AId: Integer);
begin
  // 내부 요소 없음(no-op).
end;

procedure TPopupControl.UIAElementSelect(const AId: Integer);
begin
  // 내부 요소 없음(no-op).
end;

procedure TPopupControl.UIAElementExpand(const AId: Integer; AExpand: Boolean);
begin
  // no-op.
end;

function TPopupControl.UIASelected: Boolean;
begin
  Result := False;
end;

procedure TPopupControl.UIASelectSelf;
begin
  // no-op.
end;

procedure TPopupControl.UIAElementToggle(const AId: Integer);
begin
  // no-op.
end;

function TPopupControl.UIARange: TUIARange;
begin
  Result := Default(TUIARange);
end;

procedure TPopupControl.UIARangeSetValue(const AValue: Double);
begin
  // RangeValue 패턴 미지원(no-op).
end;

function TPopupControl.UIAExpanded: Boolean;
begin
  Result := False;
end;

procedure TPopupControl.UIAExpandSelf(const AExpand: Boolean);
begin
  // no-op.
end;

{$ENDREGION}

end.
