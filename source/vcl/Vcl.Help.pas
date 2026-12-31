unit Vcl.Help;

{
  Context help ("what is this?"): pressing Ctrl+F1 changes the cursor to a question mark, and
  the help of the control clicked next is shown.

  Warning: reasons for not using the Windows standard (WS_EX_CONTEXTHELP + WM_HELP):
    ① The "?" button on the title bar does not appear at all if there are minimize and maximize buttons.
    ② The entry shortcut is fixed to Shift+F1 and cannot be changed to Ctrl+F1.
    ③ TCustomForm draws its caption itself (DWM custom), so there is no "?" to put in that place.
    So entry, cursor and click interception are done directly.
}

interface

{$REGION 'uses'}
uses
  System.Classes,
  System.Types,
  Winapi.Windows,
  Winapi.Messages,
  Vcl.WinControls,
  Vcl.WinForms,
  Vcl.AppEvnts;
{$ENDREGION}

type
  /// <summary>
  ///   Resolver that returns the help body of one control.
  /// </summary>
  /// <param name="AControl">The control the user pointed at.</param>
  /// <param name="AKeyword">The control's <c>HelpKeyword</c>. May be empty.</param>
  /// <param name="AContext">The control's <c>HelpContext</c>. May be 0.</param>
  /// <returns>Body to show. An empty string means "this control has no help", and the caller goes up one level to
  ///   the parent.</returns>
  /// <remarks>
  ///   The body is Markdown — the basic viewer (<c>THtmlViewer</c>) draws lists, tables, code blocks and quotes too.
  /// </remarks>
  THelpResolveProc = reference to function(AControl: TControl;
    const AKeyword: string; AContext: Integer): string;

  /// <summary>
  ///   Viewer that shows the help body on screen. If not registered, the basic display
  ///   (a popup with a <c>THtmlViewer</c>) is used.
  /// </summary>
  /// <param name="AControl">Target control.</param>
  /// <param name="AText">Body to show.</param>
  /// <param name="AScreenPos">Screen coordinates the user clicked.</param>
  THelpShowProc = reference to procedure(AControl: TControl;
    const AText: string; const AScreenPos: TPoint);

  /// <summary>
  ///   Context help mode. Set the shortcut with <see cref="Install"/> and
  ///   Ctrl+F1 → cursor change → click → help display runs automatically.
  /// </summary>
  /// <remarks>
  ///   <para>Shortest usage: one line at app startup; the body uses each control's <c>Hint</c>.
  ///   <code>
  ///   THelpMode.Install;
  ///   </code></para>
  ///   <para>If help is managed separately, plug in a resolver.
  ///   <code>
  ///   THelpMode.OnResolve :=
  ///     function(AControl: TControl; const AKeyword: string; AContext: Integer): string
  ///     begin
  ///       Result := MyHelpDb.Lookup(AKeyword);
  ///     end;
  ///   </code></para>
  ///   <para>Warning: if the resolver gives an empty string, it goes up one level to the parent and asks again
  ///   (cell → group → page → form). So even with help only on the form, clicking anywhere on the form shows
  ///   something.</para>
  /// </remarks>
  THelpMode = class
  strict private
    class var FActive: Boolean;
    class var FEvents: TApplicationEvents;
    class var FHintWnd: TCustomWinForm;
    { If False, CloseWindow only hides it without freeing it: see AttachWindow. }
    class var FHintWndOwned: Boolean;
    class var FLastTarget: TControl;
    class var FSavedCursor: TCursor;
    class var FShortCut: TShortCut;
    class var FSwallowUntilUp: Boolean;

    class var FOnResolve: THelpResolveProc;
    class var FOnShow: THelpShowProc;

    class constructor Create;
    class destructor Destroy;

    class function  ResolveOne(AControl: TControl): string;
    class procedure ShowHelp(AControl: TControl; const AText: string; const AScreenPos: TPoint);
    class procedure UpdateCursor(const AScreenPos: TPoint);
    class procedure Pick(const AScreenPos: TPoint);
  private
    { Called by the internal adapter (THelpHook): passes the Application events here. }
    class function  HandleShortCut(const AKey: Word): Boolean;
    class function  HandleMessage(var AMsg: TMsg): Boolean;
    class procedure HandleDeactivate;
  public
    /// <summary>Installs the shortcut (default Ctrl+F1) so help mode can be used.</summary>
    /// <remarks>
    ///   Warning: does not overwrite existing handlers — it uses <c>TApplicationEvents</c>, so several subscribers do
    ///   not kill each other. Calling twice is safe.
    /// </remarks>
    class procedure Install;
    /// <summary>Removes the shortcut and turns the mode off. Also closes any help window up.</summary>
    class procedure Uninstall;

    /// <summary>Enters help mode (the cursor changes to a question mark).</summary>
    /// <remarks>Call it to enter from a toolbar button etc. rather than the shortcut.</remarks>
    class procedure Enter;
    /// <summary>Leaves help mode (restores the cursor).</summary>
    class procedure Leave;
    /// <summary>Closes the help window that is up. Does nothing if there is none.</summary>
    class procedure CloseWindow;

    /// <summary>
    ///   Entrusts to the closing machinery a window shown directly by <see cref="OnShow"/>.
    /// </summary>
    /// <param name="AWindow">Window to entrust.</param>
    /// <param name="AOwned">
    ///   <c>True</c> frees it on close, <c>False</c> only hides it.
    /// </param>
    /// <remarks>
    ///   Warning: with a custom viewer, "closes on a click or key press anywhere" does not come along — this
    ///   class holds that logic and its target is an internal field. Entrusting it makes it close just like the basic
    ///   viewer, and clicks and wheel inside the window pass through (links and scrolling work).
    ///   <para>Warning: why <c>AOwned := False</c> is needed: a viewer with WebView2 pays controller
    ///   initialization and first paint time if a new window is made every time it shows. Such a viewer must make the
    ///   window once, keep reusing it, and end closing with hiding. Freeing it would make Ctrl+F1 appear noticeably
    ///   late every time.</para>
    ///   <para>If a window is already entrusted, it is closed first — there is always only one help window.</para>
    /// </remarks>
    class procedure AttachWindow(AWindow: TCustomWinForm; AOwned: Boolean = True);

    /// <summary>Finds the control at the screen coordinates.</summary>
    /// <param name="AScreenPos">Screen coordinates.</param>
    /// <returns>The control found. <c>nil</c> if none.</returns>
    /// <remarks>
    ///   Warning: non-<c>TCustomWinControl</c> controls such as <c>TLabel</c> and <c>TSpeedButton</c> have no window
    ///   handle, so <c>FindVCLWindow</c> cannot catch them and returns the parent panel. So it digs one level
    ///   further (<c>ControlAtPos</c>) to find what was actually pressed — without this, clicking a label would always
    ///   show the panel's help.
    ///   <para>Warning: disabled controls are found too (<c>AllowDisabled</c>). Help is needed most when asking "why
    ///   is this grayed out".</para>
    /// </remarks>
    class function  ResolveControl(const AScreenPos: TPoint): TControl;
    /// <summary>Finds the help body to show for the control (going up to the parent if none).</summary>
    /// <param name="AControl">Starting control.</param>
    /// <returns>Body found. Empty string if there is none to the end of the chain.</returns>
    class function  HelpTextFor(AControl: TControl): string;

    /// <summary>Shows the help of the given control right now (without going through the mode).</summary>
    /// <param name="AControl">Target. Does nothing if <c>nil</c>.</param>
    /// <remarks>
    ///   For paths that do not use the mouse — connect a form's F1 key or a "help on this item" menu with
    ///   <c>THelpMode.ShowFor(Screen.ActiveControl)</c>. Enter and Space in help mode call this too.
    ///   <para>Warning: the balloon is placed at the bottom left of the target control, not the mouse position —
    ///   when invoked by keyboard with the cursor on the other side of the screen, it would appear in the wrong
    ///   place.</para>
    /// </remarks>
    class procedure ShowFor(AControl: TControl);

    /// <summary>Whether it is in help mode now (the cursor is a question mark).</summary>
    class property Active: Boolean read FActive;
    /// <summary>Entry shortcut. The default is Ctrl+F1.</summary>
    /// <remarks>Assign a value such as <c>Vcl.Menus.ShortCut(VK_F1, [ssCtrl])</c>.</remarks>
    class property ShortCut: TShortCut read FShortCut write FShortCut;
    /// <summary>Help body resolver. If not registered, the control's <c>Hint</c> is used.</summary>
    class property OnResolve: THelpResolveProc read FOnResolve write FOnResolve;
    /// <summary>Help viewer. If not registered, the basic balloon shows it.</summary>
    class property OnShow: THelpShowProc read FOnShow write FOnShow;
  end;

implementation

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Math,
  System.UITypes,
  Vcl.Menus,
  Vcl.HtmlViewer,
  Vcl.Themes;
{$ENDREGION}

const
  { 96DPI 기준 논리값 — 쓸 때 대상 모니터 배율로 올린다. }
  HELP_MAX_WIDTH  = 420;   // 팝업 최대 폭
  HELP_MAX_HEIGHT = 320;   // 모니터를 못 찾았을 때만 쓰는 예비 상한(보통은 작업 영역이 상한)
  HELP_BORDER     = 1;     // 폼 배경으로 내는 테두리 두께
  HELP_OFFSET_X   = 16;    // 커서에서 오른쪽으로
  HELP_OFFSET_Y   = 20;    // 커서에서 아래로

  { 재는 동안 창을 놓아 둘 자리. 어느 모니터에도 걸치지 않을 만큼 멀리 둔다 —
    화면 안에서 재면 최종 위치로 옮기기 전 한 프레임이 눈에 보인다. }
  HELP_MEASURE_X  = -32000;
  HELP_MEASURE_Y  = -32000;

type
  { 도움말 본문 팝업 — 목록·표·코드블록·인용까지 나오도록 THtmlViewer(블록 파서)를
    올린다. 주의: 디자이너가 편집할 물건이 아니므로 .dfm 없이 코드로 만든다. }
  THelpPopup = class(TWinForm)
  private
    FViewer: THtmlViewer;
    procedure WMWindowPosChanging(var AMsg: TWMWindowPosChanging); message WM_WINDOWPOSCHANGING;
  protected
    procedure CreateParams(var AParams: TCreateParams); override;
  public
    constructor CreatePopup;
    procedure ShowAt(const AText: string; const AScreenPos: TPoint);
  end;

  { Application 이벤트를 받는 내부 어댑터. TApplicationEvents 는 여러 인스턴스가
    겹쳐도 서로를 죽이지 않으므로(프레임워크가 체인한다) 앱이 이미 쓰고 있어도 안전하다. }
  THelpHook = class(TComponent)
  private
    procedure DoShortCut(var AMsg: TWMKey; var AHandled: Boolean);
    procedure DoMessage(var AMsg: TMsg; var AHandled: Boolean);
    procedure DoDeactivate(ASender: TObject);
  end;

var
  GHook: THelpHook = nil;

{$REGION 'THelpPopup'}

constructor THelpPopup.CreatePopup;
begin
  inherited CreateNew(nil);

  { 주의: 배율은 여기서 맞추지 않는다 — 대상 모니터를 알기 전(생성자 시점)에 맞추면 주
    모니터 배율이 입혀지고, 실제로 다른 모니터로 옮겨질 때 WM_DPICHANGED 가 또 한
    번 배율을 입혀 1.5 × 1.5 가 된다(이 저장소의 기록된 함정). ShowAt 이 대상
    모니터를 안 뒤에 ScaleForPPI 를 딱 한 번 부른다. }

  BorderStyle := bsNone;
  FormStyle := fsStayOnTop;
  Position := poDesigned;

  { 주의: dmDesktop 이 아니면 좌표를 빼앗긴다 — TCustomWinForm.SetVisible 은 Visible := True 에서
    무조건 SetWindowToMonitor 를 부르고, 기본값 dmActiveForm 은 팝업을 <b>활성 폼의 모니터</b>로
    상대 오프셋만큼 옮긴다. 아래 ShowAt 이 커서 좌표로 애써 계산한 자리가 통째로 무효가 된다
    (폼이 두 모니터에 걸쳐 있을 때 실제로 터진다). 옛 TCustomHintWindow 경로에는 없던 위험이다. }
  DefaultMonitor := dmDesktop;

  { 뷰어만 놓으면 흰 배경 위에서 팝업 경계가 안 보인다 — 폼 배경을 테두리색으로
    두고 뷰어를 마진만큼 안쪽에 앉혀 가는 테두리 한 줄을 낸다(Margins 는 ShowAt 이
    대상 DPI 를 안 뒤에 재는 것). }
  FViewer := THtmlViewer.Create(Self);
  FViewer.Parent := Self;   // 주의: Parent 를 가장 먼저 — 그 전에 SetBounds 등을 건드리면 EInvalidOperation
  FViewer.Align := alClient;
  FViewer.AlignWithMargins := True;
end;

procedure THelpPopup.CreateParams(var AParams: TCreateParams);
begin
  inherited;

  { 주의: 활성화하지 않는다 — 편집칸에 커서를 둔 채 Ctrl+F1 으로 열어도 그 칸이 포커스를
    잃으면 안 된다. 옛 TCustomHintWindow.ActivateHint 도 SWP_NOACTIVATE 였다(Vcl.HintWindow.pas).
    알트탭·작업표시줄에도 나타나지 않는다 — 클릭 한 번에 나타났다 사라지는 보조 창이다. }
  AParams.ExStyle := AParams.ExStyle or WS_EX_TOOLWINDOW or WS_EX_NOACTIVATE;
end;

procedure THelpPopup.WMWindowPosChanging(var AMsg: TWMWindowPosChanging);
begin
  { 주의: WS_EX_NOACTIVATE 는 <b>클릭</b>으로 활성화되는 것만 막는다 — Show 는 ShowWindow(SW_SHOWNORMAL)·BringToFront 를
    거쳐 창을 활성화해, 편집칸이 포커스를 잃고(OnExit) 키가 풍선으로 갔다. 창 위치 바꾸기마다 활성화를 뺀다. }
  AMsg.WindowPos.flags := AMsg.WindowPos.flags or SWP_NOACTIVATE;

  inherited;
end;

procedure THelpPopup.ShowAt(const AText: string; const AScreenPos: TPoint);
begin
  { 테두리 색 — 띄울 때마다 지금 테마의 것 }
  Color := Theme('border');

  var LMon := Screen.MonitorFromPoint(AScreenPos);

  var LPPI := 96;
  if Assigned(LMon) then
  begin
    LPPI := LMon.PixelsPerInch;
  end;

  ScaleForPPI(LPPI);

  var LBorder := MulDiv(HELP_BORDER, LPPI, 96);
  if LBorder < 1 then
  begin
    LBorder := 1;
  end;
  FViewer.Margins.SetBounds(LBorder, LBorder, LBorder, LBorder);

  var LWidth := MulDiv(HELP_MAX_WIDTH, LPPI, 96);

  { 주의: 상한은 작업 영역이다. 옛 풍선(CalcHintRect)은 상한이 <b>아예 없어</b> 본문 전체를 보여 줬다.
    고정 상한을 두면 긴 도움말이 잘리는데, 팝업 안의 클릭·휠은 전부 「닫기」로 소비되므로
    스크롤로 나머지를 볼 방법이 없다 — 잘린 뒷부분은 영영 못 읽는다.
    모니터를 못 찾았을 때만 예비 상한을 쓴다. }
  var LMaxHeight := MulDiv(HELP_MAX_HEIGHT, LPPI, 96);
  if Assigned(LMon) then
  begin
    LMaxHeight := LMon.WorkareaRect.Height - 2 * MulDiv(HELP_OFFSET_Y, LPPI, 96);
  end;

  { 주의: 화면 밖에서 한 번 띄워 실제 높이를 잰다.
    ContentHeight 는 오직 Paint 에서 채워지는데, 창을 띄우기 전에는 뷰어에 <b>핸들이 없어</b>
    Paint 가 일어나지 않는다 — HandleNeeded 는 자기와 <b>부모</b> 핸들만 만들고(자식용은
    ChildHandlesNeeded 로 갈려 있다), Update 는 HandleAllocated 가 거짓이면 통째로 무동작이다.
    그래서 폭만 확정해 화면 밖에 띄우고, 그 상태에서 Update 로 한 번 그린 뒤 높이를 읽는다.
    주의: 폭을 먼저 정해야 워드랩이 정해지고, 그래야 잰 높이가 최종 높이와 같다. }
  SetBounds(HELP_MEASURE_X, HELP_MEASURE_Y, LWidth, LMaxHeight);
  FViewer.Markdown := AText;
  Show;
  FViewer.Update;

  var LHeight := LMaxHeight;
  if FViewer.ContentHeight > 0 then
  begin
    LHeight := System.Math.Min(FViewer.ContentHeight + 2 * LBorder, LMaxHeight);
  end;

  var LRect := Rect(0, 0, LWidth, LHeight);
  OffsetRect(LRect, AScreenPos.X + MulDiv(HELP_OFFSET_X, LPPI, 96),
    AScreenPos.Y + MulDiv(HELP_OFFSET_Y, LPPI, 96));

  { 주의: 작업 영역 밖으로 나가면 되접는다 — 기존 풍선과 같은 규칙. 오른쪽 끝 칸을 클릭하면
    절반이 화면 밖에 걸리는데, 정작 그 자리에서 도움말을 가장 많이 누른다. }
  if Assigned(LMon) then
  begin
    var LWork := LMon.WorkareaRect;

    if LRect.Right > LWork.Right then
    begin
      OffsetRect(LRect, LWork.Right - LRect.Right, 0);
    end;

    if LRect.Left < LWork.Left then
    begin
      OffsetRect(LRect, LWork.Left - LRect.Left, 0);
    end;

    { 아래로 넘치면 커서 위쪽으로 뒤집어 단다 — 커서를 덮지 않게. }
    if LRect.Bottom > LWork.Bottom then
    begin
      OffsetRect(LRect, 0, -(LRect.Height + MulDiv(HELP_OFFSET_Y * 2, LPPI, 96)));
    end;

    if LRect.Top < LWork.Top then
    begin
      OffsetRect(LRect, 0, LWork.Top - LRect.Top);
    end;
  end;

  { 다 재고 나서 제자리로 옮긴다 — 여기까지 창은 화면 밖에 있었다. }
  BoundsRect := LRect;
end;

{$ENDREGION}

{$REGION 'THelpHook'}

procedure THelpHook.DoShortCut(var AMsg: TWMKey; var AHandled: Boolean);
begin
  if THelpMode.HandleShortCut(AMsg.CharCode) then
  begin
    AHandled := True;
  end;
end;

procedure THelpHook.DoMessage(var AMsg: TMsg; var AHandled: Boolean);
begin
  if THelpMode.HandleMessage(AMsg) then
  begin
    AHandled := True;
  end;
end;

procedure THelpHook.DoDeactivate(ASender: TObject);
begin
  THelpMode.HandleDeactivate;
end;

{$ENDREGION}

{$REGION 'THelpMode'}

class constructor THelpMode.Create;
begin
  FShortCut := Vcl.Menus.ShortCut(VK_F1, [ssCtrl]);
end;

class destructor THelpMode.Destroy;
begin
  Uninstall;
end;

class procedure THelpMode.Install;
begin
  if Assigned(FEvents) then
  begin
    Exit;
  end;

  GHook := THelpHook.Create(nil);

  FEvents := TApplicationEvents.Create(nil);
  FEvents.OnShortCut := GHook.DoShortCut;
  FEvents.OnMessage := GHook.DoMessage;
  FEvents.OnDeactivate := GHook.DoDeactivate;
end;

class procedure THelpMode.Uninstall;
begin
  Leave;
  CloseWindow;

  FreeAndNil(FEvents);
  FreeAndNil(GHook);
end;

class procedure THelpMode.Enter;
begin
  if FActive then
  begin
    Exit;
  end;

  CloseWindow;

  FActive := True;
  FLastTarget := nil;
  FSavedCursor := Screen.Cursor;
  Screen.Cursor := crHelp;
end;

class procedure THelpMode.Leave;
begin
  if not FActive then
  begin
    Exit;
  end;

  FActive := False;
  FLastTarget := nil;
  Screen.Cursor := FSavedCursor;
end;

class procedure THelpMode.CloseWindow;
begin
  if not Assigned(FHintWnd) then
  begin
    Exit;
  end;

  if FHintWndOwned then
  begin
    FreeAndNil(FHintWnd);
    Exit;
  end;

  { 남의 창이다 — 숨기기만 한다(WebView2 표시기가 재사용하려고 살려 둔 것). }
  var LWnd := FHintWnd;
  FHintWnd := nil;
  LWnd.Hide;
end;

class procedure THelpMode.AttachWindow(AWindow: TCustomWinForm; AOwned: Boolean);
begin
  if FHintWnd = AWindow then
  begin
    Exit;
  end;

  { 도움말 창은 언제나 하나다 — 앞의 것을 먼저 닫는다. }
  CloseWindow;

  FHintWnd := AWindow;
  FHintWndOwned := AOwned;
end;

class procedure THelpMode.HandleDeactivate;
begin
  { 다른 앱으로 넘어가면 모드를 물고 있지 않는다 — 돌아왔을 때 커서가 물음표로 남아
    있으면 앱이 멈춘 것처럼 보인다. }
  Leave;
  CloseWindow;
end;

class function THelpMode.HandleShortCut(const AKey: Word): Boolean;
begin
  Result := False;

  if FShortCut = 0 then
  begin
    Exit;
  end;

  if Vcl.Menus.ShortCut(AKey, KeyboardStateToShiftState) <> FShortCut then
  begin
    Exit;
  end;

  Enter;
  Result := True;
end;

class function THelpMode.HandleMessage(var AMsg: TMsg): Boolean;
begin
  Result := False;

  { ①대상을 고른 직후 — 짝이 되는 버튼-업까지 삼킨다.
    주의: 삼키지 않으면 「누른 적 없는」 컨트롤이 뗌만 받아 반응하는 수가 있다. }
  if FSwallowUntilUp then
  begin
    case AMsg.message of
      WM_LBUTTONUP, WM_NCLBUTTONUP, WM_RBUTTONUP, WM_NCRBUTTONUP, WM_MBUTTONUP:
        begin
          FSwallowUntilUp := False;
          Result := True;
          Exit;
        end;
    end;
  end;

  { ②도움말 창이 떠 있는 동안 — 아무 클릭·키에나 닫고 <b>그 입력은 소비한다</b>.
    읽고 나서 누른 첫 클릭이 엉뚱한 단추를 누르면 안 된다.
    주의: 팝업 <b>안</b>으로 간 입력까지 닫힘으로 삼키면 링크가 링크처럼 보이는데 눌리지
    않고 본문이 길어도 휠이 안 먹는다. 아래에서
    AMsg.hwnd 가 팝업이거나 그 자손이면(IsChild) 통과시킨다.
    주의: FSwallowUntilUp 갈래(위 ①)는 그대로 둔다 — 마우스로 닫는 경로와 키로 닫는
    경로가 일부러 갈라져 있고, 합치면 키로 닫았을 때 오지 않을 버튼-업을 기다리다가
    다음 클릭의 버튼-업을 삼킨다(전에 실제로 그랬던 결함). }
  if Assigned(FHintWnd) and not FActive then
  begin
    { 주의: 팝업 <b>안</b>으로 간 입력은 닫지 않고 통과시킨다 — 위 TODO 를 여기서 갚는다.
      링크가 링크처럼 보이는데 누르면 창만 닫히던 것, 본문이 길어도 휠이 삼켜져
      뒷부분을 영영 못 읽던 것이 같은 원인이었다.
      주의: ESC 는 예외다 — 팝업 안에 포커스가 있어도 ESC 로는 닫혀야 한다. }
    var LInsidePopup := FHintWnd.HandleAllocated and (AMsg.hwnd <> 0) and
      ((AMsg.hwnd = FHintWnd.Handle) or Winapi.Windows.IsChild(FHintWnd.Handle, AMsg.hwnd));

    if LInsidePopup and not ((AMsg.message = WM_KEYDOWN) and (AMsg.wParam = VK_ESCAPE)) then
    begin
      Exit;
    end;

    case AMsg.message of
      WM_LBUTTONDOWN, WM_RBUTTONDOWN, WM_MBUTTONDOWN,
      WM_NCLBUTTONDOWN, WM_NCRBUTTONDOWN:
        begin
          CloseWindow;
          { 주의: 마우스로 닫을 때만 「뗌」을 예약한다. 키로 닫고서 이것을 세우면 버튼-업이
            영영 오지 않아 플래그가 남고, <b>그 다음 클릭의 뗌</b>을 엉뚱하게 삼킨다. }
          FSwallowUntilUp := True;
          Result := True;
          Exit;
        end;

      WM_KEYDOWN, WM_SYSKEYDOWN, WM_MOUSEWHEEL:
        begin
          CloseWindow;
          Result := True;
          Exit;
        end;
    end;
  end;

  if not FActive then
  begin
    Exit;
  end;

  { ③도움말 모드 중 — 입력을 전부 우리가 가진다. }
  case AMsg.message of
    WM_MOUSEMOVE, WM_NCMOUSEMOVE:
      begin
        UpdateCursor(AMsg.pt);
        Result := True;   // 소비 — 모드 중에 호버 강조가 따라 도는 것이 더 혼란스럽다
      end;

    WM_LBUTTONDOWN, WM_NCLBUTTONDOWN:
      begin
        FSwallowUntilUp := True;
        Pick(AMsg.pt);
        Result := True;
      end;

    WM_LBUTTONDBLCLK, WM_NCLBUTTONDBLCLK, WM_RBUTTONDBLCLK:
      begin
        Result := True;   // 잔여 더블클릭도 새어 나가지 않게
      end;

    WM_RBUTTONDOWN, WM_MBUTTONDOWN, WM_NCRBUTTONDOWN:
      begin
        Leave;            // 오른쪽·가운데 클릭은 취소
        FSwallowUntilUp := True;
        Result := True;
      end;

    WM_KEYDOWN, WM_SYSKEYDOWN:
      begin
        Leave;

        { 주의: Enter·Space 는 취소가 아니라 「지금 포커스된 칸」의 도움말이다 — 이게 없으면
          이 기능은 마우스를 쓰는 사람 전용이 된다. 그 밖의 키는 전부 취소로 본다:
          모드에 들어온 줄 모르고 타자를 시작했을 때 그 글자가 편집칸에 들어가는 것보다
          아무 일도 안 일어나는 편이 낫다. }
        if (AMsg.wParam = VK_RETURN) or (AMsg.wParam = VK_SPACE) then
        begin
          ShowFor(Screen.ActiveControl);
        end;

        Result := True;
      end;
  end;
end;

class function THelpMode.ResolveControl(const AScreenPos: TPoint): TControl;
begin
  Result := FindVCLWindow(AScreenPos);
  if not Assigned(Result) then
  begin
    Exit;
  end;

  var LWin := TWinControl(Result);
  var LChild := LWin.ControlAtPos(LWin.ScreenToClient(AScreenPos), True, True, True);
  if Assigned(LChild) then
  begin
    Result := LChild;
  end;
end;

class function THelpMode.ResolveOne(AControl: TControl): string;
begin
  Result := '';

  if Assigned(FOnResolve) then
  begin
    Result := FOnResolve(AControl, AControl.HelpKeyword, AControl.HelpContext);
  end;

  { 주의: 조회기가 없거나 못 찾았을 때 HelpKeyword 를 그대로 보여주지 않는다 — 그것은
    사람이 읽을 글이 아니라 찾기용 키다. 대신 이미 달려 있는 힌트를 쓴다. }
  if Result = '' then
  begin
    Result := GetLongHint(AControl.Hint);
  end;
end;

class function THelpMode.HelpTextFor(AControl: TControl): string;
begin
  Result := '';

  var LCtrl := AControl;
  while Assigned(LCtrl) do
  begin
    Result := ResolveOne(LCtrl);
    if Result <> '' then
    begin
      Exit;
    end;

    LCtrl := LCtrl.Parent;
  end;
end;

class procedure THelpMode.UpdateCursor(const AScreenPos: TPoint);
begin
  var LCtrl := ResolveControl(AScreenPos);
  if LCtrl = FLastTarget then
  begin
    Exit;   // 같은 대상 위에서 움직이는 동안은 다시 재지 않는다(깜빡임 방지)
  end;

  FLastTarget := LCtrl;

  { 주의: 도움말이 있는 곳과 없는 곳을 <b>누르기 전에</b> 구분해 준다. 윈도 표준은 어디서나
    물음표를 유지해 헛클릭을 유도하는데, 그 한 끗이 체감을 가른다. }
  if (LCtrl <> nil) and (HelpTextFor(LCtrl) <> '') then
  begin
    Screen.Cursor := crHelp;
  end
  else
  begin
    Screen.Cursor := crNo;
  end;
end;

class procedure THelpMode.Pick(const AScreenPos: TPoint);
begin
  var LCtrl := ResolveControl(AScreenPos);

  var LText := '';
  if Assigned(LCtrl) then
  begin
    LText := HelpTextFor(LCtrl);
  end;

  { 커서를 먼저 되돌린다 — 창이 뜨는 동안 물음표가 남아 있으면 아직 고르는 줄 안다. }
  Leave;

  if LText <> '' then
  begin
    ShowHelp(LCtrl, LText, AScreenPos);
  end;
end;

class procedure THelpMode.ShowFor(AControl: TControl);
begin
  if not Assigned(AControl) then
  begin
    Exit;
  end;

  var LText := HelpTextFor(AControl);
  if LText = '' then
  begin
    Exit;
  end;

  { 대상의 왼쪽 아래를 기준점으로 삼는다. 창 핸들이 있으면 그쪽이 정확하고,
    없으면(그래픽 컨트롤) 부모 좌표로 환산한다. 둘 다 안 되면 커서 자리로 물러선다. }
  var LPos := Mouse.CursorPos;

  if (AControl is TWinControl) and TWinControl(AControl).HandleAllocated then
  begin
    LPos := TWinControl(AControl).ClientToScreen(Point(0, AControl.Height));
  end
  else
  if Assigned(AControl.Parent) then
  begin
    LPos := AControl.Parent.ClientToScreen(
      Point(AControl.Left, AControl.Top + AControl.Height));
  end;

  ShowHelp(AControl, LText, LPos);
end;

class procedure THelpMode.ShowHelp(AControl: TControl; const AText: string; const AScreenPos: TPoint);
begin
  if Assigned(FOnShow) then
  begin
    FOnShow(AControl, AText, AScreenPos);
    Exit;
  end;

  CloseWindow;

  var LPopup := THelpPopup.CreatePopup;
  { 주의: ShowAt 앞에 대입한다 — ShowAt 은 첫 페인트(마크다운 파싱·D2D 렌더)를 유발해
    예외 가능성이 0 이 아니다. 뒤에 대입하면 예외 시 LPopup 을 아무도 참조하지
    않는 채 그대로 버려져 CloseWindow 가 회수하지 못한다. }
  FHintWnd := LPopup;
  FHintWndOwned := True;   { 기본 표시기가 만든 것이므로 닫을 때 해제한다 }
  LPopup.ShowAt(AText, AScreenPos);
end;

{$ENDREGION}

end.
