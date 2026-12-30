/// <summary>
///   Two kinds of forms that attach to the desktop (shell).
/// </summary>
/// <remarks>
///   Warning: why the unit name is not <c>SCDock.*</c>: the 12 <c>SCDock.*</c> units of this repository are
///   docking inside a window (Visual Studio style panels, tabs, auto hide). What is handled here is docking
///   to the shell, a completely different thing, and with the same name the two could not be told apart.
///
///   The two classes have no common ancestor. <see cref="TAppBarForm"/> takes work area away and
///   <see cref="TDesktopForm"/> does not, and that one thing is the exact opposite, so a common class would make half
///   the properties meaningless on one side. Only monitor and DPI conversion is shared inside the unit.
/// </remarks>
unit Vcl.AppBar;

interface

{$REGION 'uses'}
uses
  System.Classes,
  System.SysUtils,
  System.Types,
  System.Math,
  System.Generics.Collections,
  Winapi.Windows,
  Winapi.Messages,
  Winapi.ShellAPI,
  Vcl.WinControls,
  Vcl.WinForms,
  Vcl.Forms;
{$ENDREGION}

const
  /// <summary>Callback message by which the shell sends AppBar notifications (ABN_*).</summary>
  /// <remarks>
  ///   Warning: an AppBar form descends from <c>TFramelessForm</c>, so the same window receives the platform
  ///   messages (WM_APP+1..15, Vcl.Base.Controls) and <c>WM_STARTUP</c> (WM_APP+41) of <c>Vcl.Forms</c>: keep it from
  ///   overlapping with them (at WM_APP+2 it overlapped with the platform's WM_UI_CALL).
  /// </remarks>
  WM_APPBAR = WM_APP + 42;

  /// <summary>Registers/queries an auto hide bar specifying the monitor.</summary>
  /// <remarks>
  ///   Warning: the RTL (<c>Winapi.ShellAPI</c>) declares only up to <c>ABM_SETAUTOHIDEBAR</c> (=8). That is for
  ///   the primary monitor only, so on multiple monitors it lands on the wrong screen. The EX version that
  ///   specifies the monitor with <c>rc</c> is declared here directly.
  /// </remarks>
  ABM_SETAUTOHIDEBAREX = $0000000B;
  ABM_GETAUTOHIDEBAREX = $0000000C;

  /// <summary>
  ///   Default value of <see cref="TDesktopForm.Opacity"/>: 80% (204/255).
  /// </summary>
  /// <remarks>
  ///   Left opaque it looks not like something laid on the desktop but like one more window floating. Too faint
  ///   and the text is buried in the wallpaper pattern: 80% is in between.
  /// </remarks>
  DESKTOP_OPACITY_DEFAULT = 204;

type
  /// <summary>Screen edge the AppBar attaches to.</summary>
  TAppBarEdge = (
    abeLeft,
    abeTop,
    abeRight,
    abeBottom
  );

  /// <summary>Gets the Korean name of the edge the AppBar attaches to and the shell ABE_* value, and tests whether it
///   is a horizontal bar.</summary>
  TAppBarEdgeHelper = record helper for TAppBarEdge
    /// <summary>Human-readable name.</summary>
    function ToString: string;
    /// <summary>Converts to the shell ABE_* value.</summary>
    function ToABE: UINT;
    /// <summary>True for a horizontal bar (top/bottom). False for a vertical bar (left/right).</summary>
    function IsHorizontal: Boolean;
  end;

  /// <summary>Layer where the desktop form is placed.</summary>
  /// <remarks>
  ///   In one line, it is whether icons cover the form or the form covers icons. But the actual reason to use
  ///   <c>dlBehindIcons</c> is not that but the third item.
  ///
  ///   | | dlBottomMost (default) | dlBehindIcons |
  ///   |---|---|---|
  ///   | Desktop icons | the form **covers** them | icons show **on top** |
  ///   | Window layer | bottom of ordinary windows | **between** wallpaper and icons |
  ///   | "Show desktop" (Win+D) | **disappears** with other windows | **stays**, being part of the desktop |
  ///   | Moving by dragging | works | does not (the parent holds the position) |
  ///   | Explorer restart | no effect | parent disappears, **must re-attach** (handled automatically) |
  ///   | Reliability | official APIs only | **unofficial technique**: fails on some Windows versions |
  ///
  ///   Warning: if it need not survive Win+D, <c>dlBottomMost</c> is enough. Unless it is a widget that must
  ///   always be there, like a clock or system monitor, there is no reason to take a path where the window can
  ///   disappear.
  /// </remarks>
  TDesktopLayer = (
    /// <summary>
    ///   Always the backmost z-order. Uses official APIs only. Covers desktop icons, and hides with other windows on
    ///   "show desktop".
    /// </summary>
    dlBottomMost,
    /// <summary>
    ///   Above the wallpaper, behind icons. Becomes part of the desktop and stays on "show desktop". Warning: it is
    ///   the unofficial WorkerW technique and can fail, in which case it falls back to <c>dlBottomMost</c>.
    /// </summary>
    dlBehindIcons
  );

  /// <summary>Helper showing the layer of the desktop form as a Korean name.</summary>
  TDesktopLayerHelper = record helper for TDesktopLayer
    /// <summary>Returns "항상 맨 뒤" for the backmost layer, "아이콘 뒤" for the behind-icons layer.</summary>
    function ToString: string;
  end;

  /// <summary>When the user moved the bar to another edge.</summary>
  TAppBarEdgeEvent = procedure(ASender: TObject; ANewEdge: TAppBarEdge) of object;
  /// <summary>When a full-screen app appeared (True) or disappeared (False).</summary>
  TAppBarFullScreenEvent = procedure(ASender: TObject; AActive: Boolean) of object;
  /// <summary>When it could not go to the requested layer and fell back. AReason is the reason in Korean.</summary>
  TDesktopFallbackEvent = procedure(ASender: TObject; const AReason: string) of object;

  /// <summary>
  ///   Form that attaches to a screen edge and takes its share of the work area (shell AppBar). Maximizing
  ///   another window does not cover this form: the same class as the taskbar.
  /// </summary>
  /// <remarks>
  ///   Warning: placement is a negotiation, not a notification. Give the desired rectangle with
  ///   <c>ABM_QUERYPOS</c> and the shell returns it adjusted to avoid other AppBars (the taskbar and so on).
  ///   Put the returned rectangle into <c>ABM_SETPOS</c> and move the window with that value. Placing with the
  ///   requested value overlaps the taskbar.
  ///
  ///   Warning: omitting <c>ABM_REMOVE</c> leaves the screen shrunk. It does not come back even if the app is
  ///   killed, and it looks like only a reboot releases it. The destructor alone is not enough: the unit
  ///   <c>finalization</c> cleans up live instances and <c>WM_ENDSESSION</c> is received too.
  ///
  ///   Warning: the rectangles the shell deals with are physical pixels. <see cref="DockSize"/> is a 96 DPI
  ///   logical value and is converted with the target monitor's DPI: converting with the form's own DPI gets
  ///   the thickness wrong when attaching to a monitor of a different DPI.
  /// </remarks>
  /// <example>
  ///   <code>
  ///   LBar := TAppBarForm.Create(Application);
  ///   LBar.Edge := abeLeft;
  ///   LBar.DockSize := 220;      // logical px at 96 DPI
  ///   LBar.Show;                 // registers and negotiates the moment it shows
  ///   </code>
  /// </example>
  TAppBarForm = class(TFramelessForm)
  private
    FAutoHide: Boolean;
    FAutoHideRegistered: Boolean;
    /// <summary>
    ///   Window handle used when registering.
    /// </summary>
    /// <remarks>
    ///   Warning: reading the <c>Handle</c> property when unregistering revives an already gone window (the VCL
    ///   <c>Handle</c> getter creates it if needed). Then on the destruction and <c>finalization</c> paths a window is
    ///   newly attached to a dying form, and <c>ABM_REMOVE</c> goes out with an unregistered handle so the
    ///   work area does not come back. The value at registration time is held.
    /// </remarks>
    FBarHandle: HWND;
    FDockSize: Integer;
    FDragEdge: TAppBarEdge;
    FDragging: Boolean;
    FEdge: TAppBarEdge;
    FInNegotiate: Boolean;
    FMaxDockSize: Integer;
    FMinDockSize: Integer;
    FRegistered: Boolean;
    FResizable: Boolean;
    FDragToEdge: Boolean;
    FTargetMonitor: Integer;

    FOnDockSizeChanged: TNotifyEvent;
    FOnEdgeChanged: TAppBarEdgeEvent;
    FOnFullScreenApp: TAppBarFullScreenEvent;
    FOnAutoHideRejected: TNotifyEvent;

    /// <summary>Screen rectangle of the target monitor (physical pixels). The primary monitor if TargetMonitor is out of
///   range.</summary>
    function  TargetMonitorRect: TRect;
    /// <summary>DPI of the target monitor. In a per-monitor environment it can differ from the form's own DPI.</summary>
    function  TargetMonitorDpi: Integer;
    /// <summary>Converts DockSize (96 DPI logical value) to physical pixels of the target monitor.</summary>
    function  DockSizePx: Integer;
    /// <summary>Rectangle wanted when attached to the edge (physical pixels).</summary>
    function  DesiredRect: TRect;
    /// <summary>Judges from the cursor position which edge the bar is to be put on.</summary>
    function  EdgeAtCursor: TAppBarEdge;

    procedure SetAutoHide(const AValue: Boolean);
    procedure SetDockSize(const AValue: Integer);
    procedure SetDragToEdge(const AValue: Boolean);
    procedure SetEdge(const AValue: TAppBarEdge);
    procedure SetMaxDockSize(const AValue: Integer);
    procedure SetMinDockSize(const AValue: Integer);
    procedure SetResizable(const AValue: Boolean);
    procedure SetTargetMonitor(const AValue: Integer);
    procedure UpdateAutoHide;

    procedure WMAppBar(var AMessage: TMessage); message WM_APPBAR;
    procedure WMDisplayChange(var AMessage: TMessage); message WM_DISPLAYCHANGE;
    procedure WMEndSession(var AMessage: TWMEndSession); message WM_ENDSESSION;
    procedure WMExitSizeMove(var AMessage: TMessage); message WM_EXITSIZEMOVE;
    procedure WMMoving(var AMessage: TMessage); message WM_MOVING;
    procedure WMNCHitTest(var AMessage: TWMNCHitTest); message WM_NCHITTEST;
    procedure WMWindowPosChanged(var AMessage: TWMWindowPosChanged); message WM_WINDOWPOSCHANGED;
  protected
    procedure CreateParams(var Params: TCreateParams); override;
    procedure DoAutoHideRejected; virtual;
    procedure DoDockSizeChanged; virtual;
    procedure DoEdgeChanged(ANewEdge: TAppBarEdge); virtual;
    procedure DoFullScreenApp(AActive: Boolean); virtual;
    procedure DoHide; override;
    procedure DoShow; override;
    /// <summary>
    ///   Defaults and instance registration are done here.
    /// </summary>
    /// <remarks>
    ///   Warning: must not be put in <c>constructor Create</c>. <c>TCustomWinForm.CreateNew</c> does not go
    ///   through <c>Create</c> and calls only <c>TComponent.Create</c> + <c>InitializeNewForm</c>: a bar made in
    ///   code without a DFM would have thickness 0 and be invisible. This is the only place both paths pass.
    /// </remarks>
    procedure InitializeNewForm; override;
  public
    destructor Destroy; override;

    /// <summary>
    ///   Registers with the shell as an AppBar, negotiates the place and positions it. Does nothing if already
    ///   registered. Called automatically when the form is shown, so normally there is no need to call it.
    /// </summary>
    /// <returns>True if registration succeeded.</returns>
    function  RegisterBar: Boolean;

    /// <summary>
    ///   Renegotiates the place with the current <see cref="Edge"/> and <see cref="DockSize"/> and positions
    ///   it. Does nothing if not registered.
    /// </summary>
    /// <remarks>
    ///   It calls itself internally when screen configuration, DPI or other AppBars change.
    /// </remarks>
    procedure Reposition;

    /// <summary>
    ///   Unregisters from the shell and gives back the work area taken. Calling it twice is safe.
    /// </summary>
    /// <remarks>
    ///   Warning: if this is not called, a screen area remains that other windows cannot use.
    /// </remarks>
    procedure UnregisterBar;

    /// <summary>Whether it is currently registered with the shell.</summary>
    property Registered: Boolean read FRegistered;
  published
    /// <summary>
    ///   Stays hidden like the taskbar and appears when the cursor reaches the edge.
    /// </summary>
    /// <remarks>
    ///   Warning: only one per edge. If another bar already holds it, registration fails, and then this value
    ///   goes back to False and <see cref="OnAutoHideRejected"/> fires: it is not left as a setting that
    ///   remains without working.
    /// </remarks>
    property AutoHide: Boolean read FAutoHide write SetAutoHide default False;

    /// <summary>
    ///   Screen edge to attach to. Changing it renegotiates at once.
    /// </summary>
    property Edge: TAppBarEdge read FEdge write SetEdge default abeLeft;

    /// <summary>
    ///   Thickness of the bar: width if vertical (left/right), height if horizontal (top/bottom). A logical value
    ///   at 96 DPI, converted with the target monitor's DPI when used.
    /// </summary>
    property DockSize: Integer read FDockSize write SetDockSize default 200;

    /// <summary>Allows dragging the caption bar to move it to another edge.</summary>
    property DragToEdge: Boolean read FDragToEdge write SetDragToEdge default True;

    /// <summary>Maximum thickness (96 DPI logical value). 0 means half the target monitor.</summary>
    property MaxDockSize: Integer read FMaxDockSize write SetMaxDockSize default 0;

    /// <summary>Minimum thickness (96 DPI logical value).</summary>
    property MinDockSize: Integer read FMinDockSize write SetMinDockSize default 48;

    /// <summary>
    ///   Lets the user change the thickness by dragging.
    /// </summary>
    /// <remarks>
    ///   Warning: only the one side opposite the docked edge can be grabbed (the right side when docked left).
    ///   If the other sides could be grabbed, it could be dragged off screen and the bar would look gone.
    /// </remarks>
    property Resizable: Boolean read FResizable write SetResizable default True;

    /// <summary>Index of the monitor to attach to. -1 is the primary monitor.</summary>
    property TargetMonitor: Integer read FTargetMonitor write SetTargetMonitor default -1;

    /// <summary>Auto hide registration was refused and <see cref="AutoHide"/> went back to False.</summary>
    property OnAutoHideRejected: TNotifyEvent read FOnAutoHideRejected write FOnAutoHideRejected;
    /// <summary>The user changed the thickness.</summary>
    property OnDockSizeChanged: TNotifyEvent read FOnDockSizeChanged write FOnDockSizeChanged;
    /// <summary>The user moved the bar to another edge.</summary>
    property OnEdgeChanged: TAppBarEdgeEvent read FOnEdgeChanged write FOnEdgeChanged;
    /// <summary>A full-screen app appeared or disappeared. It is customary to hide the bar then.</summary>
    property OnFullScreenApp: TAppBarFullScreenEvent read FOnFullScreenApp write FOnFullScreenApp;
  end;

  /// <summary>
  ///   Form attached to the desktop layer. It does not take work area and always lies behind (widgets, clocks,
  ///   monitoring panels and the like).
  /// </summary>
  /// <remarks>
  ///   Warning: the WorkerW technique used when <see cref="DesktopLayer"/> is <c>dlBehindIcons</c> is
  ///   undocumented and behaves differently across Windows versions. On failure it quietly falls back to
  ///   <c>dlBottomMost</c> and reports through <see cref="OnLayerFallback"/>: it does not pass silently when the
  ///   request was not met.
  ///
  ///   Warning: if Explorer restarts, the parent window disappears and this form evaporates with it. This is
  ///   the most common failure shape of this technique. It receives the <c>TaskbarCreated</c> registered message the
  ///   shell broadcasts when it comes back and re-attaches.
  /// </remarks>
  TDesktopForm = class(TFramelessForm)
  private
    FClickThrough: Boolean;
    FDesktopLayer: TDesktopLayer;
    FEffectiveLayer: TDesktopLayer;
    FOpacity: Byte;
    FTargetMonitor: Integer;
    FTaskbarCreatedMsg: UINT;

    FOnLayerFallback: TDesktopFallbackEvent;

    /// <summary>Finds the WorkerW above the wallpaper and behind the icons. 0 if none.</summary>
    function  FindWallpaperWorkerW: HWND;
    /// <summary>Attaches to the requested layer. If dlBehindIcons fails, falls back to dlBottomMost.</summary>
    procedure ApplyLayer;
    /// <summary>Applies the current Opacity to the window.</summary>
    procedure ApplyOpacity;
    /// <summary>
    ///   Detaches from the desktop parent back into a top-level window and puts it at <c>AScreenRect</c>.
    /// </summary>
    procedure DetachFromDesktop(const AScreenRect: TRect);

    procedure SetClickThrough(const AValue: Boolean);
    procedure SetDesktopLayer(const AValue: TDesktopLayer);
    procedure SetOpacity(const AValue: Byte);
    procedure SetTargetMonitor(const AValue: Integer);

    procedure WMDisplayChange(var AMessage: TMessage); message WM_DISPLAYCHANGE;
    procedure WMWindowPosChanging(var AMessage: TWMWindowPosChanging); message WM_WINDOWPOSCHANGING;
  protected
    procedure CreateParams(var Params: TCreateParams); override;
    procedure CreateWnd; override;
    procedure DoLayerFallback(const AReason: string); virtual;
    /// <summary>
    ///   Sets defaults. Warning: for the same reason as <see cref="TAppBarForm.InitializeNewForm"/>, here and not in
    ///   the constructor: <c>CreateNew</c> does not go through the constructor.
    /// </summary>
    procedure InitializeNewForm; override;
    procedure WndProc(var AMessage: TMessage); override;
    function  ShowFlag: UINT;
  public
    /// <summary>Applies the current layer again (after Explorer restart or screen configuration change).</summary>
    procedure Reattach;

    /// <summary>
    ///   Layer actually applied. If the <see cref="DesktopLayer"/> request is refused, this value differs.
    /// </summary>
    property EffectiveLayer: TDesktopLayer read FEffectiveLayer;
  published
    /// <summary>
    ///   If True, the mouse passes through the form to what is behind (the desktop). For view-only widgets.
    /// </summary>
    property ClickThrough: Boolean read FClickThrough write SetClickThrough default False;

    /// <summary>
    ///   Which layer to attach to. The default <c>dlBottomMost</c> uses official APIs only and is safe.
    /// </summary>
    property DesktopLayer: TDesktopLayer read FDesktopLayer write SetDesktopLayer default dlBottomMost;

    /// <summary>
    ///   Opacity of the whole window. 0 is fully transparent, 255 opaque. Default 204 (80%): to look laid on the
    ///   desktop the wallpaper has to show through a little.
    /// </summary>
    /// <remarks>
    ///   Warning: this is the only way to let the desktop show through. Giving alpha to <c>FillRoundRect</c> in
    ///   D2D only mixes over the form's own background and does not mix with the wallpaper: what is behind the
    ///   render target is the window background, not the desktop. It is an easy place to lower only the drawing alpha
    ///   and wonder "why does it not show through".
    ///
    ///   Warning: it is uniform per-window alpha (not per-pixel): background and text fade together. You
    ///   cannot keep text sharp while only the panel shows through (that would need per-pixel alpha passed with
    ///   <c>UpdateLayeredWindow</c>, and the drawing path would change entirely). So draw with alpha 1.0 and
    ///   give transparency only here: applying both fades twice and the text becomes unreadable.
    ///
    ///   Warning: at 0 it is invisible but still receives the mouse: a ghost window that only swallows clicks,
    ///   so to hide it use <c>Visible := False</c>.
    /// </remarks>
    property Opacity: Byte read FOpacity write SetOpacity default DESKTOP_OPACITY_DEFAULT;

    /// <summary>Index of the monitor to put it on. -1 is the primary monitor.</summary>
    property TargetMonitor: Integer read FTargetMonitor write SetTargetMonitor default -1;

    /// <summary>It could not go to the requested layer and fell back.</summary>
    property OnLayerFallback: TDesktopFallbackEvent read FOnLayerFallback write FOnLayerFallback;
  end;

implementation

{$REGION 'uses'}
uses
  System.Log;
{$ENDREGION}

const
  LOG_TAG = 'AppBar';

  /// <summary>바탕화면 아이콘 목록(SHELLDLL_DefView)을 품은 창의 클래스 이름.</summary>
  CLS_DEFVIEW = 'SHELLDLL_DefView';
  CLS_WORKERW = 'WorkerW';
  CLS_PROGMAN = 'Progman';

  /// <summary>
  ///   Progman 에 보내면 벽지 뒤에 WorkerW 를 하나 만들어 준다. 문서화되지 않은 메시지다.
  /// </summary>
  WM_SPAWN_WORKERW = $052C;

  /// <summary>끌어서 가장자리에 붙일지 판정하는 띠의 두께(96DPI 논리 px).</summary>
  EDGE_SNAP_BAND = 40;

var
  /// <summary>
  ///   살아 있는 AppBar 인스턴스. finalization 이 마지막으로 등록을 걷는 안전망이다.
  /// </summary>
  GLiveBars: TList<TAppBarForm> = nil;

/// <summary>
///   메인 폼의 소유 창에서 떼어 낸다. <c>CreateParams</c> 에서 <c>inherited</c> 뒤에 부른다.
/// </summary>
/// <remarks>
///   주의: VCL 은 기본값(<c>MainFormOnTaskBar</c> + <c>pmNone</c>)에서 폼의
///   <c>WndParent</c> 를 <b>메인 폼 핸들</b>로 둔다. 두 가지가 함께 따라온다:
///
///   1. Windows 는 <b>소유 창을 언제나 소유자 위에</b> 둔다 — 아무리 <c>HWND_BOTTOM</c>
///      으로 밀어도 <b>메인 창이 이 위로 올라오지 못한다</b>. 바탕화면 폼에서 바로 드러난다.
///      AppBar 는 메인 폼을 최소화할 때 함께 숨으면서 작업영역만 물고 있게 된다.
///   2. <c>inherited</c> 가 자신을 <c>MainForm.PopupChildren</c> 에 넣는데, 메인 폼의
///      핸들이 다시 만들어지면 그 목록의 창들도 <b>핸들이 부서졌다 다시 생긴다</b>.
///      AppBar 는 등록해 둔 핸들이 죽어 <c>ABM_REMOVE</c> 가 헛돌고 작업영역이 갇힌다.
///
///   그래서 <c>WndParent</c> 를 끊는 것만으로는 모자라고 목록에서도 빼야 한다.
/// </remarks>
type
  /// <summary>
  ///   <c>PopupChildren</c> 이 protected 라 남의 인스턴스에서는 못 읽는다. 이 유닛에서
  ///   파생을 선언해 두면 그 타입으로 캐스트해 닿을 수 있다.
  /// </summary>
  TFormCracker = class(TCustomWinForm);

procedure DetachOwnerWindow(AForm: TCustomWinForm; var AParams: TCreateParams);
begin
  AParams.WndParent := 0;

  if Assigned(Application.MainForm) then
  begin
    TFormCracker(Application.MainForm).PopupChildren.Remove(AForm);
  end;
end;

{$REGION 'TAppBarEdgeHelper'}
function TAppBarEdgeHelper.IsHorizontal: Boolean;
begin
  Result := Self in [abeTop, abeBottom];
end;

function TAppBarEdgeHelper.ToABE: UINT;
begin
  case Self of
    abeLeft:
      Result := ABE_LEFT;
    abeTop:
      Result := ABE_TOP;
    abeRight:
      Result := ABE_RIGHT;
  else
    Result := ABE_BOTTOM;
  end;
end;

function TAppBarEdgeHelper.ToString: string;
begin
  case Self of
    abeLeft:
      Result := '왼쪽';
    abeTop:
      Result := '위쪽';
    abeRight:
      Result := '오른쪽';
  else
    Result := '아래쪽';
  end;
end;
{$ENDREGION}

{$REGION 'TDesktopLayerHelper'}
function TDesktopLayerHelper.ToString: string;
begin
  case Self of
    dlBottomMost:
      Result := '항상 맨 뒤';
  else
    Result := '아이콘 뒤';
  end;
end;
{$ENDREGION}

{$REGION 'TAppBarForm'}
destructor TAppBarForm.Destroy;
begin
  // 주의: 등록을 먼저 걷는다. inherited 가 핸들을 없앤 뒤에는 셸에 넘길 hWnd 가 사라져
  //   ABM_REMOVE 가 실패하고, 가져간 작업영역이 그대로 남는다.
  UnregisterBar;

  if Assigned(GLiveBars) then
  begin
    GLiveBars.Remove(Self);
  end;

  inherited;
end;

procedure TAppBarForm.CreateParams(var Params: TCreateParams);
begin
  inherited;
  // 작업표시줄에 항목을 만들지 않는다 — 막대는 창 목록에 낄 물건이 아니다.
  Params.ExStyle := Params.ExStyle or WS_EX_TOOLWINDOW;

  // 막대는 앱의 창이 아니라 셸에 등록된 독립 창이어야 한다 — 까닭은 DetachOwnerWindow 참조.
  DetachOwnerWindow(Self, Params);
end;

function TAppBarForm.DesiredRect: TRect;
begin
  Result := TargetMonitorRect;

  var LSize := DockSizePx;
  case FEdge of
    abeLeft:
      Result.Right := Result.Left + LSize;
    abeTop:
      Result.Bottom := Result.Top + LSize;
    abeRight:
      Result.Left := Result.Right - LSize;
  else
    Result.Top := Result.Bottom - LSize;
  end;
end;

procedure TAppBarForm.DoAutoHideRejected;
begin
  if Assigned(FOnAutoHideRejected) then
  begin
    FOnAutoHideRejected(Self);
  end;
end;

procedure TAppBarForm.DoDockSizeChanged;
begin
  if Assigned(FOnDockSizeChanged) then
  begin
    FOnDockSizeChanged(Self);
  end;
end;

procedure TAppBarForm.DoEdgeChanged(ANewEdge: TAppBarEdge);
begin
  if Assigned(FOnEdgeChanged) then
  begin
    FOnEdgeChanged(Self, ANewEdge);
  end;
end;

procedure TAppBarForm.DoFullScreenApp(AActive: Boolean);
begin
  if Assigned(FOnFullScreenApp) then
  begin
    FOnFullScreenApp(Self, AActive);
  end;
end;

function TAppBarForm.DockSizePx: Integer;
begin
  var LMon := TargetMonitorRect;
  var LMax := FMaxDockSize;
  if LMax <= 0 then
  begin
    // 상한을 안 정했으면 모니터의 절반까지. 그 이상은 「가장자리 막대」가 아니다.
    if FEdge.IsHorizontal then
    begin
      LMax := MulDiv(LMon.Height div 2, 96, TargetMonitorDpi);
    end
    else
    begin
      LMax := MulDiv(LMon.Width div 2, 96, TargetMonitorDpi);
    end;
  end;

  var LLogical := EnsureRange(FDockSize, FMinDockSize, System.Math.Max(FMinDockSize, LMax));
  Result := MulDiv(LLogical, TargetMonitorDpi, 96);
end;

function TAppBarForm.EdgeAtCursor: TAppBarEdge;
begin
  Result := FEdge;

  var LPt: TPoint;
  if not GetCursorPos(LPt) then
  begin
    Exit;
  end;

  var LMon := Screen.MonitorFromPoint(LPt);
  if LMon = nil then
  begin
    Exit;
  end;

  var LRect := LMon.BoundsRect;
  var LBand := MulDiv(EDGE_SNAP_BAND, TargetMonitorDpi, 96);

  // 가장 가까운 변을 고른다 — 모서리에서는 더 가까운 쪽이 이긴다.
  var LBest := MaxInt;
  var LDist := LPt.X - LRect.Left;
  if LDist < LBest then
  begin
    LBest := LDist;
    Result := abeLeft;
  end;

  LDist := LRect.Right - LPt.X;
  if LDist < LBest then
  begin
    LBest := LDist;
    Result := abeRight;
  end;

  LDist := LPt.Y - LRect.Top;
  if LDist < LBest then
  begin
    LBest := LDist;
    Result := abeTop;
  end;

  LDist := LRect.Bottom - LPt.Y;
  if LDist < LBest then
  begin
    LBest := LDist;
    Result := abeBottom;
  end;

  // 어느 변에도 충분히 가깝지 않으면 지금 자리를 지킨다.
  if LBest > LBand then
  begin
    Result := FEdge;
  end;
end;

procedure TAppBarForm.InitializeNewForm;
begin
  FDockSize := 200;
  FDragToEdge := True;
  FEdge := abeLeft;
  FMinDockSize := 48;
  FResizable := True;
  FTargetMonitor := -1;

  inherited;

  if Assigned(GLiveBars) then
  begin
    GLiveBars.Add(Self);
  end;

  // 조상이 poScreenCenter 로 두고 최대화 버튼을 붙이지만, 막대는 자기 자리를 셸과
  // 협상해 정하므로 둘 다 뜻이 없다.
  Position := poDesigned;
  BorderIcons := [];
  if CaptionBar <> nil then
  begin
    { 시스템 메뉴는 없지만 캡션바를 보이는 막대는 닫고 줄일 수 있다 }
    CaptionBar.ShowWindowButtons(True, True, False);
  end;
end;

function TAppBarForm.RegisterBar: Boolean;
begin
  Result := FRegistered;
  if FRegistered then
  begin
    Exit;
  end;

  if not HandleAllocated then
  begin
    Exit;
  end;

  var LData := Default(TAppBarData);
  LData.cbSize := SizeOf(LData);
  LData.hWnd := Handle;
  LData.uCallbackMessage := WM_APPBAR;

  Result := SHAppBarMessage(ABM_NEW, LData) <> 0;
  FRegistered := Result;
  if Result then
  begin
    FBarHandle := LData.hWnd;
  end;

  if Result then
  begin
    Reposition;
    UpdateAutoHide;
  end
  else
  begin
    TLog.Instance.Warn('AppBar 등록에 실패했습니다(ABM_NEW). 막대가 작업영역을 확보하지 못합니다.', LOG_TAG);
  end;
end;

procedure TAppBarForm.Reposition;
begin
  if (not FRegistered) or (not HandleAllocated) then
  begin
    Exit;
  end;

  // 재진입 방지 — SetWindowPos 가 WM_WINDOWPOSCHANGED 를 부르고 그것이 다시 여기로 온다.
  if FInNegotiate then
  begin
    Exit;
  end;

  FInNegotiate := True;
  try
    var LData := Default(TAppBarData);
    LData.cbSize := SizeOf(LData);
    LData.hWnd := Handle;
    LData.uEdge := FEdge.ToABE;
    LData.rc := DesiredRect;

    // 주의: 셸이 rc 를 고쳐서 돌려준다. 돌려받은 값을 그대로 SETPOS 에 넘기고, 창도 그 값으로
    //   옮긴다. 요청한 값으로 옮기면 작업표시줄과 겹친다.
    SHAppBarMessage(ABM_QUERYPOS, LData);

    // QUERYPOS 는 「붙는 변」만 밀어 준다. 두께는 우리가 다시 세운다.
    var LSize := DockSizePx;
    case FEdge of
      abeLeft:
        LData.rc.Right := LData.rc.Left + LSize;
      abeTop:
        LData.rc.Bottom := LData.rc.Top + LSize;
      abeRight:
        LData.rc.Left := LData.rc.Right - LSize;
    else
      LData.rc.Top := LData.rc.Bottom - LSize;
    end;

    SHAppBarMessage(ABM_SETPOS, LData);

    SetWindowPos(Handle, 0, LData.rc.Left, LData.rc.Top,
      LData.rc.Width, LData.rc.Height, SWP_NOZORDER or SWP_NOACTIVATE);
  finally
    FInNegotiate := False;
  end;
end;

procedure TAppBarForm.WMAppBar(var AMessage: TMessage);
begin
  case AMessage.WParam of
    ABN_POSCHANGED:
      begin
        // 다른 AppBar(작업표시줄 등)의 자리가 바뀌었다 — 남은 자리를 다시 협상한다.
        Reposition;
      end;

    ABN_FULLSCREENAPP:
      begin
        DoFullScreenApp(AMessage.LParam <> 0);
      end;

    ABN_STATECHANGE:
      begin
        Reposition;
      end;
  end;

  AMessage.Result := 0;
end;

procedure TAppBarForm.SetAutoHide(const AValue: Boolean);
begin
  if FAutoHide = AValue then
  begin
    Exit;
  end;

  FAutoHide := AValue;
  UpdateAutoHide;
end;

procedure TAppBarForm.SetDockSize(const AValue: Integer);
begin
  var LValue := System.Math.Max(1, AValue);
  if FDockSize = LValue then
  begin
    Exit;
  end;

  FDockSize := LValue;
  Reposition;
end;

procedure TAppBarForm.SetDragToEdge(const AValue: Boolean);
begin
  FDragToEdge := AValue;
end;

procedure TAppBarForm.SetEdge(const AValue: TAppBarEdge);
begin
  if FEdge = AValue then
  begin
    Exit;
  end;

  // 자동 숨김은 가장자리마다 따로 등록된다 — 옮기기 전에 옛 가장자리에서 뺀다.
  var LWasAutoHide := FAutoHideRegistered;
  if LWasAutoHide then
  begin
    FAutoHide := False;
    UpdateAutoHide;
    FAutoHide := True;
  end;

  FEdge := AValue;
  Reposition;

  if LWasAutoHide then
  begin
    UpdateAutoHide;
  end;
end;

procedure TAppBarForm.SetMaxDockSize(const AValue: Integer);
begin
  if FMaxDockSize = AValue then
  begin
    Exit;
  end;

  FMaxDockSize := AValue;
  Reposition;
end;

procedure TAppBarForm.SetMinDockSize(const AValue: Integer);
begin
  var LValue := System.Math.Max(1, AValue);
  if FMinDockSize = LValue then
  begin
    Exit;
  end;

  FMinDockSize := LValue;
  Reposition;
end;

procedure TAppBarForm.SetResizable(const AValue: Boolean);
begin
  FResizable := AValue;
end;

procedure TAppBarForm.SetTargetMonitor(const AValue: Integer);
begin
  if FTargetMonitor = AValue then
  begin
    Exit;
  end;

  FTargetMonitor := AValue;
  Reposition;
end;

function TAppBarForm.TargetMonitorDpi: Integer;
begin
  Result := 96;

  var LIndex := FTargetMonitor;
  if (LIndex < 0) or (LIndex >= Screen.MonitorCount) then
  begin
    if Screen.PrimaryMonitor <> nil then
    begin
      Result := Screen.PrimaryMonitor.PixelsPerInch;
    end;

    Exit;
  end;

  Result := Screen.Monitors[LIndex].PixelsPerInch;
end;

function TAppBarForm.TargetMonitorRect: TRect;
begin
  var LIndex := FTargetMonitor;
  if (LIndex < 0) or (LIndex >= Screen.MonitorCount) then
  begin
    if Screen.PrimaryMonitor <> nil then
    begin
      Result := Screen.PrimaryMonitor.BoundsRect;
    end
    else
    begin
      Result := Rect(0, 0, GetSystemMetrics(SM_CXSCREEN), GetSystemMetrics(SM_CYSCREEN));
    end;

    Exit;
  end;

  Result := Screen.Monitors[LIndex].BoundsRect;
end;

procedure TAppBarForm.UnregisterBar;
begin
  if not FRegistered then
  begin
    Exit;
  end;

  { 시스템에서는 자동 숨김을 풀되, 사용자의 설정(FAutoHide)은 남긴다 — 그것까지 지우면 숨겼다 다시 보일 때(DoShow →
    RegisterBar) 일반 막대로 돌아와 작업영역을 차지하고 AutoHide 가 False 로 읽힌다. }
  if FAutoHideRegistered then
  begin
    var LWanted := FAutoHide;
    FAutoHide := False;
    UpdateAutoHide;
    FAutoHide := LWanted;
  end;

  var LData := Default(TAppBarData);
  LData.cbSize := SizeOf(LData);
  LData.hWnd := FBarHandle;
  SHAppBarMessage(ABM_REMOVE, LData);

  FRegistered := False;
  FBarHandle := 0;
end;

procedure TAppBarForm.UpdateAutoHide;
begin
  // 등록 시점의 핸들을 쓴다 — 이유는 FBarHandle 참조. 아직 등록 전이면 할 일이 없다.
  if FBarHandle = 0 then
  begin
    Exit;
  end;

  var LData := Default(TAppBarData);
  LData.cbSize := SizeOf(LData);
  LData.hWnd := FBarHandle;
  LData.uEdge := FEdge.ToABE;
  // 주의: EX 판은 rc 로 모니터를 지정한다. 비워 두면 주 모니터로 간다.
  LData.rc := TargetMonitorRect;
  LData.lParam := LPARAM(Ord(FAutoHide));

  var LOk := SHAppBarMessage(ABM_SETAUTOHIDEBAREX, LData) <> 0;

  if FAutoHide and (not LOk) then
  begin
    // 주의: 가장자리당 하나뿐이라 이미 점유돼 있으면 실패한다. 설정만 남고 동작하지 않는
    //   상태로 두지 않는다 — 되돌리고 알린다.
    FAutoHide := False;
    FAutoHideRegistered := False;
    TLog.Instance.Warn(Format('자동 숨김 등록이 거부되었습니다(%s 가장자리는 이미 사용 중).',
      [FEdge.ToString]), LOG_TAG);
    DoAutoHideRejected;
    Exit;
  end;

  FAutoHideRegistered := FAutoHide and LOk;
end;

procedure TAppBarForm.DoHide;
begin
  // 숨긴 막대가 작업영역을 계속 쥐고 있으면 안 된다.
  UnregisterBar;
  inherited;
end;

procedure TAppBarForm.DoShow;
begin
  inherited;

  // 주의: <c>VisibleChanging</c> 이 아니라 여기다. 그쪽은 <b>핸들이 만들어지기 전에</b> 불려
  //   ABM_NEW 에 넘길 hWnd 가 없다 — 첫 Show 에서 등록이 조용히 건너뛰어진다.
  RegisterBar;
end;

procedure TAppBarForm.WMDisplayChange(var AMessage: TMessage);
begin
  inherited;
  Reposition;
end;

procedure TAppBarForm.WMEndSession(var AMessage: TWMEndSession);
begin
  // 주의: 로그오프·종료 경로. 여기서 안 걷으면 다음 세션의 작업영역이 줄어든 채로 시작한다.
  if AMessage.EndSession then
  begin
    UnregisterBar;
  end;

  inherited;
end;

procedure TAppBarForm.WMExitSizeMove(var AMessage: TMessage);
begin
  inherited;

  if FDragging then
  begin
    FDragging := False;
    if FDragEdge <> FEdge then
    begin
      var LNew := FDragEdge;
      SetEdge(LNew);
      DoEdgeChanged(LNew);
      Exit;
    end;
  end;

  // 두께를 끌어 바꾼 경우 그 값을 논리값으로 되돌려 저장하고 다시 협상한다.
  if FResizable then
  begin
    var LPx: Integer;
    if FEdge.IsHorizontal then
    begin
      LPx := Height;
    end
    else
    begin
      LPx := Width;
    end;

    var LLogical := MulDiv(LPx, 96, TargetMonitorDpi);
    if LLogical <> FDockSize then
    begin
      FDockSize := LLogical;
      DoDockSizeChanged;
    end;
  end;

  Reposition;
end;

procedure TAppBarForm.WMMoving(var AMessage: TMessage);
begin
  inherited;

  if not FDragToEdge then
  begin
    Exit;
  end;

  FDragging := True;
  FDragEdge := EdgeAtCursor;
end;

procedure TAppBarForm.WMNCHitTest(var AMessage: TWMNCHitTest);
begin
  inherited;

  var LHit := AMessage.Result;
  if (LHit < HTLEFT) or (LHit > HTBOTTOMRIGHT) then
  begin
    Exit;
  end;

  if not FResizable then
  begin
    AMessage.Result := HTCLIENT;
    Exit;
  end;

  // 주의: 도킹한 가장자리의 <b>반대쪽 변 하나만</b> 남긴다. 모서리·나머지 변까지 잡히면
  //   막대를 화면 밖으로 끌어 사라지게 만들 수 있다.
  var LAllowed: LRESULT;
  case FEdge of
    abeLeft:
      LAllowed := HTRIGHT;
    abeTop:
      LAllowed := HTBOTTOM;
    abeRight:
      LAllowed := HTLEFT;
  else
    LAllowed := HTTOP;
  end;

  if LHit <> LAllowed then
  begin
    AMessage.Result := HTCLIENT;
  end;
end;

procedure TAppBarForm.WMWindowPosChanged(var AMessage: TWMWindowPosChanged);
begin
  inherited;

  if FRegistered and (not FInNegotiate) then
  begin
    var LData := Default(TAppBarData);
    LData.cbSize := SizeOf(LData);
    LData.hWnd := FBarHandle;
    SHAppBarMessage(ABM_WINDOWPOSCHANGED, LData);
  end;
end;
{$ENDREGION}

{$REGION 'TDesktopForm'}
procedure TDesktopForm.ApplyLayer;
begin
  if not HandleAllocated then
  begin
    Exit;
  end;

  if FDesktopLayer = dlBehindIcons then
  begin
    // 붙이기 전의 화면 좌표를 기억한다 — 부모가 생기면 좌표가 <b>부모 클라이언트 기준</b>
    // 으로 바뀌므로, 그대로 두면 창이 엉뚱한 데로 간다.
    var LScreenRect: TRect;
    GetWindowRect(Handle, LScreenRect);

    var LWorker := FindWallpaperWorkerW;
    if LWorker <> 0 then
    begin
      // 주의: <b>SetParent 만으로는 모자란다.</b> MSDN 이 못 박아 둔 대로, 최상위 창을
      //   자식으로 넘길 때는 <c>WS_POPUP</c> 을 지우고 <c>WS_CHILD</c> 를 세워야 한다.
      //   안 그러면 부모 안에서 제대로 그려지지 않는다.
      var LStyle := GetWindowLong(Handle, GWL_STYLE);
      { 주의: 스타일 상수는 부호 없는 값이고 GetWindowLong 은 <b>부호 있는</b> 값을 준다 —
        그대로 섞으면 W1024 로 양쪽이 넓혀진다(Win32 에서만 드러난다). 맞춰서 캐스트한다. }
      SetWindowLong(Handle, GWL_STYLE, (LStyle and not Longint(WS_POPUP)) or Longint(WS_CHILD));

      Winapi.Windows.SetParent(Handle, LWorker);

      // 화면 좌표를 부모 클라이언트 좌표로 옮긴다.
      var LPt := LScreenRect.TopLeft;
      Winapi.Windows.ScreenToClient(LWorker, LPt);
      SetWindowPos(Handle, HWND_BOTTOM, LPt.X, LPt.Y,
        LScreenRect.Width, LScreenRect.Height, SWP_NOACTIVATE or ShowFlag);

      // 주의: <b>붙였다고 보이는 것은 아니다.</b> 여기까지 와서 창이 안 보이면 사용자에게는
      //   「고르니까 사라졌다」로만 보인다 — 확인하고, 아니면 되돌린다.
      if IsWindowVisible(Handle) then
      begin
        FEffectiveLayer := dlBehindIcons;
        Exit;
      end;

      TLog.Instance.Warn('아이콘 뒤로 붙였으나 창이 보이지 않아 되돌립니다.', LOG_TAG);
      DetachFromDesktop(LScreenRect);
      DoLayerFallback('아이콘 뒤에 붙였지만 창이 보이지 않았습니다.');
      Exit;
    end;

    // 주의: 비공식 기법이라 Windows 판에 따라 벽지용 WorkerW 가 아예 없다. 조용히 넘어가지 않는다.
    DetachFromDesktop(LScreenRect);
    TLog.Instance.Warn('바탕화면 WorkerW 를 찾지 못해 「항상 맨 뒤」로 되돌립니다.', LOG_TAG);
    DoLayerFallback('바탕화면 WorkerW 를 찾지 못했습니다(Windows 버전에 따라 없을 수 있습니다).');
    Exit;
  end;

  // GetWindowRect 는 자식 창이어도 <b>언제나 화면 좌표</b>를 준다 — 부모가 있든 없든 그대로 쓴다.
  var LRect: TRect;
  GetWindowRect(Handle, LRect);
  DetachFromDesktop(LRect);
end;

function TDesktopForm.ShowFlag: UINT;
begin
  { 주의: 숨겨 둔 폼을 자리만 옮기며 보이게 하지 않는다 — 핸들이 생기거나 화면 구성이 바뀔 때마다 SWP_SHOWWINDOW 를 주면
    Visible 이 False 인 채 화면에 뜨고, 그 뒤의 Hide 는 값이 같다며 아무 일도 하지 않는다. }
  if Visible then
  begin
    Result := SWP_SHOWWINDOW;
  end
  else
  begin
    Result := 0;
  end;
end;

procedure TDesktopForm.DetachFromDesktop(const AScreenRect: TRect);
begin
  // 자식으로 만들며 지웠던 스타일을 되돌린다 — 안 되돌리면 최상위로 나와도 그려지지 않는다.
  var LStyle := GetWindowLong(Handle, GWL_STYLE);
  { 부호 섞임을 막는다 — 붙일 때(ApplyLayer)와 같은 이유다. }
  SetWindowLong(Handle, GWL_STYLE, (LStyle and not Longint(WS_CHILD)) or Longint(WS_POPUP));

  Winapi.Windows.SetParent(Handle, 0);
  FEffectiveLayer := dlBottomMost;

  SetWindowPos(Handle, HWND_BOTTOM, AScreenRect.Left, AScreenRect.Top,
    AScreenRect.Width, AScreenRect.Height, SWP_NOACTIVATE or ShowFlag);
end;

procedure TDesktopForm.CreateParams(var Params: TCreateParams);
begin
  inherited;

  // 눌러도 활성화되지 않고 작업표시줄·Alt+Tab 에 끼지 않는다 — 바탕화면 장식이지 창이 아니다.
  // 주의: WS_EX_LAYERED 는 여기서 붙여도 CreateWindowHandle 이 떼어낸다(ApplyOpacity 참조).
  Params.ExStyle := Params.ExStyle or WS_EX_NOACTIVATE or WS_EX_TOOLWINDOW;
  if FClickThrough then
  begin
    // 주의: WS_EX_TRANSPARENT 는 <b>WS_EX_LAYERED 와 함께여야</b> 마우스를 통과시킨다.
    //   레이어드는 AlphaBlend 가 세워 주므로, 통과를 켜면 불투명도도 함께 걸어 둔다.
    Params.ExStyle := Params.ExStyle or WS_EX_TRANSPARENT;
  end;

  // 바탕화면에 깔리는 창은 누구의 소유물도 아니어야 한다 — 까닭은 DetachOwnerWindow 참조.
  // 주의: 이것이 「바탕화면 폼을 띄우면 메인 창이 위로 못 올라온다」의 원인이었다.
  DetachOwnerWindow(Self, Params);
end;

procedure TDesktopForm.ApplyOpacity;
begin
  // 주의: <b>WS_EX_LAYERED 를 직접 달 수 없다.</b> <c>TCustomWinForm.CreateWindowHandle</c> 가
  //   창을 만들기 직전에 <c>ExStyle and not WS_EX_LAYERED</c> 로 <b>떼어낸다</b>
  //   (Vcl.WinForms.pas:8009). CreateParams 에서 붙여도 그대로 버려지고, 그 뒤에 부른
  //   <c>SetLayeredWindowAttributes</c> 는 레이어드가 아닌 창이라 <b>조용히 실패한다</b> —
  //   오류도 없고 그림도 그대로라 「투명도가 안 먹는다」로만 보인다.
  //
  //   VCL 은 <c>AlphaBlend</c> 가 켜졌을 때만 <c>SetLayeredAttribs</c> 로 스타일을 다시
  //   달아 준다(:10279). 그러니 <b>VCL 의 길로 간다</b> — 핸들 재생성 뒤에도 VCL 이
  //   알아서 되살려 주는 것은 덤이다.
  //   주의: <c>ClickThrough</c> 일 때도 켠다 — WS_EX_TRANSPARENT 는 레이어드가 아니면
  //   마우스를 통과시키지 못한다. 불투명도가 255 라도 스타일은 있어야 한다.
  AlphaBlend := (FOpacity < 255) or FClickThrough;
  AlphaBlendValue := FOpacity;
end;

procedure TDesktopForm.CreateWnd;
begin
  inherited;
  ApplyOpacity;
  ApplyLayer;
end;

procedure TDesktopForm.DoLayerFallback(const AReason: string);
begin
  if Assigned(FOnLayerFallback) then
  begin
    FOnLayerFallback(Self, AReason);
  end;
end;

function TDesktopForm.FindWallpaperWorkerW: HWND;
begin
  Result := 0;

  var LProgman := FindWindow(CLS_PROGMAN, nil);
  if LProgman = 0 then
  begin
    Exit;
  end;

  // Progman 을 깨워 WorkerW 를 만들게 한다. 이미 있으면 아무 일도 일어나지 않는다.
  var LDummy: DWORD_PTR := 0;
  SendMessageTimeout(LProgman, WM_SPAWN_WORKERW, 0, 0, SMTO_NORMAL, 1000, @LDummy);

  // 주의: <b>「DefView 자식이 없는 WorkerW」를 아무거나 고르면 안 된다.</b> 그런 WorkerW 는
  //   여러 개이고 대부분 <b>크기 0 이거나 숨어 있다</b> — 거기에 붙이면 폼이 그대로
  //   사라진다.
  //
  //   올바른 순서는 이렇다: 먼저 <b>아이콘(SHELLDLL_DefView)을 품은 창</b>을 찾고,
  //   그 <b>바로 다음 WorkerW 형제</b>가 벽지를 그리는 창이다. 아이콘을 품은 창은
  //   Progman 일 수도 있고 WorkerW 일 수도 있다(Windows 판·벽지 설정에 따라 갈린다).
  var LHolder: HWND := 0;
  if FindWindowEx(LProgman, 0, CLS_DEFVIEW, nil) <> 0 then
  begin
    LHolder := LProgman;
  end
  else
  begin
    var LW: HWND := 0;
    repeat
      LW := FindWindowEx(0, LW, CLS_WORKERW, nil);
      if LW = 0 then
      begin
        Break;
      end;

      if FindWindowEx(LW, 0, CLS_DEFVIEW, nil) <> 0 then
      begin
        LHolder := LW;
        Break;
      end;
    until False;
  end;

  if LHolder = 0 then
  begin
    Exit;
  end;

  var LCandidate := FindWindowEx(0, LHolder, CLS_WORKERW, nil);
  if LCandidate = 0 then
  begin
    Exit;
  end;

  // 주의: 쓸 수 있는 창인지 <b>확인하고</b> 돌려준다. 보이지 않거나 크기가 없는 창에 붙이면
  //   폼이 사라지는데, 그때는 실패를 알릴 길이 없어 「그냥 없어졌다」가 된다.
  if not IsWindowVisible(LCandidate) then
  begin
    Exit;
  end;

  var LRect: TRect;
  if not GetWindowRect(LCandidate, LRect) then
  begin
    Exit;
  end;

  if (LRect.Width <= 0) or (LRect.Height <= 0) then
  begin
    Exit;
  end;

  Result := LCandidate;
end;

procedure TDesktopForm.InitializeNewForm;
begin
  FDesktopLayer := dlBottomMost;
  FEffectiveLayer := dlBottomMost;
  FOpacity := DESKTOP_OPACITY_DEFAULT;
  FTargetMonitor := -1;

  // 셸이 되살아날 때 뿌리는 메시지. 등록하지 않으면 아이콘 뒤에 붙인 창이 탐색기
  // 재시작과 함께 증발한 뒤 돌아오지 않는다.
  FTaskbarCreatedMsg := RegisterWindowMessage('TaskbarCreated');

  inherited;

  Position := poDesigned;
  BorderIcons := [];
  if CaptionBar <> nil then
  begin
    CaptionBar.Visible := False;
  end;
end;

procedure TDesktopForm.Reattach;
begin
  ApplyLayer;
end;

procedure TDesktopForm.SetClickThrough(const AValue: Boolean);
begin
  if FClickThrough = AValue then
  begin
    Exit;
  end;

  FClickThrough := AValue;
  if HandleAllocated then
  begin
    RecreateWnd;
  end;
end;

procedure TDesktopForm.SetDesktopLayer(const AValue: TDesktopLayer);
begin
  if FDesktopLayer = AValue then
  begin
    Exit;
  end;

  FDesktopLayer := AValue;
  ApplyLayer;
end;

procedure TDesktopForm.SetOpacity(const AValue: Byte);
begin
  if FOpacity = AValue then
  begin
    Exit;
  end;

  FOpacity := AValue;
  // WS_EX_LAYERED 를 늘 달아 두므로 창을 다시 만들 필요가 없다.
  ApplyOpacity;
end;

procedure TDesktopForm.SetTargetMonitor(const AValue: Integer);
begin
  if FTargetMonitor = AValue then
  begin
    Exit;
  end;

  FTargetMonitor := AValue;
  if (AValue >= 0) and (AValue < Screen.MonitorCount) then
  begin
    var LRect := Screen.Monitors[AValue].BoundsRect;
    SetBounds(LRect.Left, LRect.Top, Width, Height);
  end;
end;

procedure TDesktopForm.WMDisplayChange(var AMessage: TMessage);
begin
  inherited;
  ApplyLayer;
end;

procedure TDesktopForm.WMWindowPosChanging(var AMessage: TWMWindowPosChanging);
begin
  inherited;

  // 아이콘 뒤에 있을 때는 부모가 z-order 를 정하므로 건드리지 않는다.
  if FEffectiveLayer = dlBottomMost then
  begin
    AMessage.WindowPos^.hwndInsertAfter := HWND_BOTTOM;
    AMessage.WindowPos^.flags := AMessage.WindowPos^.flags and (not SWP_NOZORDER);
  end;
end;

procedure TDesktopForm.WndProc(var AMessage: TMessage);
begin
  // 주의: 탐색기가 재시작되면 부모 WorkerW 가 사라져 이 창도 함께 없어진다. 셸이 되살아났다는
  //   신호를 받아 다시 붙인다 — 이것이 이 기법의 가장 흔한 실패 모양이다.
  if (FTaskbarCreatedMsg <> 0) and (AMessage.Msg = FTaskbarCreatedMsg) then
  begin
    ApplyLayer;
  end;

  inherited;
end;
{$ENDREGION}

initialization
  GLiveBars := TList<TAppBarForm>.Create;

finalization
  // 주의: 마지막 안전망 — 예외로 소멸자를 못 탄 막대가 남아 있으면 여기서 걷는다.
  //   빠뜨리면 앱이 끝난 뒤에도 작업영역이 줄어든 채로 남는다.
  if Assigned(GLiveBars) then
  begin
    for var I := GLiveBars.Count - 1 downto 0 do
    begin
      GLiveBars[I].UnregisterBar;
    end;

    FreeAndNil(GLiveBars);
  end;

end.
