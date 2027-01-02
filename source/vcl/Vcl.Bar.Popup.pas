/// <summary>
///   Vcl.Bar popup menu window
/// </summary>
unit Vcl.Bar.Popup;

interface

{$REGION 'uses'}
uses
  System.UITypes,
  System.SysUtils,
  System.Classes,
  System.Math,
  System.Types,
  System.Generics.Collections,
  Winapi.Windows,
  Winapi.Messages,
  Vcl.WinControls,
  Vcl.WinForms,
  Vcl.Themes,
  Vcl.Color;        // IDensityScope: passes density on to controls placed on the menu
{$ENDREGION}

/// <summary>
///   Shows a popup menu at screen coordinates.
/// </summary>
/// <param name="AMenu">
///   Menu to show (TPopupMenu)
/// </param>
/// <param name="AX">
///   Screen X coordinate
/// </param>
/// <param name="AY">
///   Screen Y coordinate
/// </param>
procedure ShowBarPopup(AMenu: TObject; AX, AY: Integer; AZoom: Single = 1);

/// <summary>
///   Shows an item list as a popup menu.
/// </summary>
/// <param name="AItems">
///   Menu item list to show
/// </param>
/// <param name="AX">
///   Screen X coordinate
/// </param>
/// <param name="AY">
///   Screen Y coordinate
/// </param>
procedure ShowBarPopupItems(AItems: TObject; AX, AY: Integer; AZoom: Single = 1);

/// <summary>
///   Closes all open popups.
/// </summary>
procedure CloseAllBarPopups;

{ the highlighted item (a Vcl.Bar TMenuItem) of the innermost open popup; nil: no popup open or nothing highlighted -
  for tests that drive the menus with the real keyboard (the open API's menu.hot) }
function ActivePopupHotItem: TObject;

/// <summary>
///   Checks whether a popup is open.
/// </summary>
function HasActivePopup: Boolean;

var
  /// <summary>Whether to show as an overlay inside the window that opened the menu (default False: its own window). The
///   overlay path was kept.</summary>
  GMenusInsideWindow: Boolean = False;

  /// <summary>
  ///   Mark that the next popup to show was opened by keyboard. The popup looks at it when shown, highlights the first
  ///   item and then clears it (same as Windows menus: opened by keyboard, the first item; by mouse, no highlight).
  /// </summary>
  /// <remarks>
  ///   Warning: set it where opening by keyboard, clear it where opening by mouse. If no popup shows after setting it,
  ///   it remains and is cleared at the next mouse open.
  /// </remarks>
  GMenuOpenedByKey: Boolean;

/// <summary>
///   Marks menu keys now held as "already handled" and released keys as "not pressed".
/// </summary>
/// <remarks>
///   Warning: call when starting a new menu loop. If the key that opened the menu (↓ after F10, the Esc that closed
///   it) is still held, a key-polling loop sees it as just pressed and handles it once more. It also sets the
///   auto-repeat time.
/// </remarks>
procedure MenuSyncKeyEdges;

/// <summary>
///   Whether all open popups are shown as overlays inside the window that opened them (without their own window).
///   False if none is open.
/// </summary>
function ActivePopupsShownInside: Boolean;

/// <summary>Screen rectangle of the topmost (first opened) popup. An empty rectangle if none is open (for tests and
///   diagnosis).</summary>
function ActivePopupScreenRect: TRect;

/// <summary>Number of open top-level popups: expanded submenus are not counted (for tests and diagnosis).</summary>
function ActivePopupCount: Integer;

/// <summary>The items (TMenuItems) of the open popup at a level: 0 the first opened, 1 its submenu, and so on. nil when
///   none is open there (for tests and diagnosis).</summary>
function OpenPopupItems(ALevel: Integer): TObject;

/// <summary>The window of the open popup at a level (OpenPopupItems); 0 when none is open there (for tests and
///   diagnosis).</summary>
function OpenPopupWindow(ALevel: Integer): HWND;

/// <summary>Whether a window of another program lies over the whole screen, as a screen capture tool's does while the
///   user picks the area. An open menu stays open under it: it may be what the user captures.</summary>
function CoversTheScreen(AWindow: HWND): Boolean;

/// <summary>Whether the window is the popup window of a menu or dropdown menu.</summary>
function IsBarPopup(AForm: TObject): Boolean;

var
  /// <summary>
  ///   Menu bar tracking callback. Returning True closes the popup.
  /// </summary>
  GPopupTrackFunc: function: Boolean;

  /// <summary>The place (screen pixels) of the last mouse message a menu handled. Windows sends a move to a popup that
  /// opens under a resting mouse: one at this place is none.</summary>
  /// <remarks>Of the messages, not of the cursor now: while a menu opened, a fast mouse was already on the next item,
  /// that item's move then looked like none, and its menu did not open.</remarks>
  GMenuMouseAnchor: TPoint;

  /// <summary>Whether the mouse moved after the menu opened or a key chose in it: only then it chooses.</summary>
  GMenuByMouse: Boolean;

/// <summary>Starts a menu: the mouse is where the message being handled had it, and has not moved.</summary>
procedure MenuMouseStart;

/// <summary>Whether that place of the screen is on an open popup.</summary>
function IsOnActivePopup(const APoint: TPoint): Boolean;

implementation

{$REGION 'uses'}
uses
  Vcl.Bar,
  Vcl.BarBase,
  Vcl.Controls,
  Vcl.Direct2D,
  System.Lang,
  Vcl.PopupControl,   // HasActivePopupControl — 호스팅한 컨트롤이 연 드롭다운을 알아본다
  Vcl.Style,
  Vcl.Svg,
  Vcl.UIAProvider,
  System.Utils;
{$ENDREGION}

const
  /// <summary>
  ///   UIA Invoke 의 비동기 서브메뉴 오픈 트리거 메시지. OpenSubmenu 는 자체 중첩 모달
  ///   메시지 루프(ShowAt)로 서브메뉴가 닫힐 때까지 반환하지 않으므로, UIA 패턴 메서드
  ///   (RunMain → TThread.Synchronize)에서 직접 호출하면 UIA 클라이언트 스레드가 hang
  ///   된다. PostMessage 로 메인 스레드에 위임하고 즉시 반환한다. WParam = 대상 항목 인덱스.
  ///   Vcl.Bar.pas 의 CM_SCUIA_EXPAND(WM_APP+219)와 동일 목적이나 다른 클래스 소속이라
  ///   혼동 방지를 위해 별도 오프셋을 사용한다.
  /// </summary>
  CM_SCUIA_EXPAND = WM_APP + 220;

type
  /// <summary>메뉴의 한 열 — <c>TMenuItem.Break</c> 가 없으면 하나뿐이다.</summary>
  TMenuColumn = record
    First: Integer;           // 이 열의 첫 항목
    Left, Width: Integer;
    ShortcutWidth: Integer;
    Line: Boolean;            // 앞 열과의 사이에 세로줄(mbBarBreak)
  end;

  /// <summary>
  ///   팝업 메뉴 윈도우 (borderless form)
  /// </summary>
  TPopupWindow = class(TCustomWinForm, IAccessibleControl, IDensityScope)
  private
    FZoom: Single;   { 여는 쪽의 앱 줌 배율 — CreatePopup 이 받는다 }
    /// <summary>96DPI 논리값을 이 팝업의 배율(DPI + 앱 줌)로 올린다.</summary>
    function Sc(AValue: Integer): Integer;
  strict private
    // UIA 루트 프로바이더 — TPopupWindow 는 TCustomControl 이 아닌 TCustomWinForm 직접
    // 상속이라 TCustomControl.WMGetObject 자동 인프라가 없다. Vcl.Controls.TCustomControl /
    // Vcl.Terminal 과 동일한 WM_GETOBJECT 처리 + 수명관리 패턴을 이 유닛에 직접 복제한다.
    // UIA 루트 프로바이더 호스팅(생성·수명·해제) — TUIAHost 가 전담한다.
    FUIAHost: TUIAHost;
    procedure WMGetObject(var AMessage: TMessage); message WM_GETOBJECT;
  private
    FD2D: TD2DCanvas;
    FItems: TMenuItems;
    { 항목 목록의 주인 컴포넌트와, 주인이 먼저 해제됐을 때 대신 가리키는 빈 목록(Notification 참조). }
    FItemsOwner: TComponent;
    FOrphanItems: TMenuItems;
    FItemsDetached: Boolean;    // 닫히면서 앱의 항목과 인연을 끊었다 — 그 뒤로 FItems 를 읽지 않는다
    FToolItems: TMenuItems;   // 위쪽 툴바 줄(없으면 nil 또는 빈 목록)
    FToolHotIndex: Integer;
    FOwnsItems: Boolean;
    FHotIndex: Integer;
    FOpeningSubmenu: Boolean;
    { a submenu: the left edge of the item that opened it (screen). It opens to the left of there when the monitor has no
      room at the right, as Windows' menus do }
    FBeside: Boolean;
    FBesideLeft: Integer;
    FSubWindow: TPopupWindow;
    FSubIndex: Integer;       // the item FSubWindow is of
    { when the submenu of FPendingSubmenuIndex takes the open one's place (GetTickCount64); 0: nothing waits. Not a
      WM_TIMER: Windows makes those last, and a faster timer of another window kept it from ever coming. The loop looks. }
    FSubmenuDue: UInt64;
    FPendingSubmenuIndex: Integer;
    FClosing: Boolean;
    FFocusBefore: HWND;   // 얹은 컨트롤이 키보드를 가져오기 전의 포커스 창 — 닫힐 때 돌려준다
    FScrollOffset: Integer;
    FScrollTimer: NativeUInt;
    { 고해상도 휠에서 아직 한 칸을 못 채운 델타. <c>WheelNotches</c> 가 쓴다. }
    FWheelRem: Integer;
    FTotalHeight: Integer;
    FMaxHeight: Integer;
    FColumns: TArray<TMenuColumn>;
    FNeedScroll: Boolean;

    procedure DoLayout;
    /// <summary>컨트롤 자리 한 줄의 높이(물리 px).</summary>
    function  ControlRowHeight(AItem: TMenuItem): Integer;
    /// <summary>항목 한 줄의 높이 — 구분선·컨트롤 자리·두 줄 항목을 <b>한 곳에서</b> 가른다.</summary>
    /// <remarks>
    ///   주의: 높이를 재는 <c>CalcMenuHeight</c> 와 자리를 잡는 <c>DoLayout</c> 이 반드시 이것을
    ///   거쳐야 한다 — 분기가 두 벌이면 한쪽만 고쳤을 때 창 높이와 항목 자리가 어긋난다.
    /// </remarks>
    function  MenuRowHeight(AItem: TMenuItem): Integer;
    /// <summary>이 메뉴가 그릴 때의 높이 — 앱이 그리는 항목(OnMeasureItem)에는 처음 값으로 준다.</summary>
    function  StandardRowHeight(AItem: TMenuItem): Integer;
    function  HasCaptionItems: Boolean;
    procedure GetControlInsets(out ALeft, ARight: Integer);
    /// <summary>
    ///   컨트롤 자리 항목의 컨트롤을 이 창의 자식으로 붙인다. 붙는 순간 밀도 스코프가
    ///   적용되므로 <b>치수를 재기 전에</b> 불러야 한다.
    /// </summary>
    procedure AdoptHostedControls;
    /// <summary>자식으로 잡아 둔 앱 컨트롤의 Parent 를 놓아 준다(팝업 파괴 전 필수).</summary>
    procedure ReleaseHostedControls;
    /// <summary>창 없는 얹은 컨트롤이 키보드를 쥐고 있는가 — 창의 포커스(<c>AFocus</c>)와 그 안의 포커스를 함께 본다.</summary>
    function  HostedInputHasFocus(AFocus: HWND): Boolean;
  protected
    /// <summary>얹은 컨트롤이 포커스를 얻으면 키보드도 이 창으로 가져온다.</summary>
    procedure FocusedInside(ATarget: Vcl.Base.Controls.TControl); override;
    procedure Notification(AComponent: TComponent; AOperation: TOperation); override;
    procedure DoScroll(ADelta: Integer);
    procedure DrawToolbarStrip;
    /// <summary>
    ///   IDensityScope — 메뉴에 얹힌 컨트롤은 <b>항상 compact</b>. 메뉴 항목은 9pt
    ///   촘촘한 목록인데 컨트롤만 기본 밀도(10pt·32px)로 앉으면 글자가 혼자 커 보인다.
    /// </summary>
    /// <returns>언제나 <c>cdCompact</c>.</returns>
    function  ScopeDensity: TDensity;
  public
    /// <summary>
    ///   위쪽 툴바 줄 항목을 지정하고 창 치수를 다시 계산합니다. <c>ShowAt</c> 전에 부릅니다.
    /// </summary>
    procedure SetToolbarItems(AItems: TMenuItems);
  private
    /// <summary>
    ///   강조 항목을 바꾼다. 마우스뿐 아니라 <b>키보드 탐색·니모닉 검색</b>으로도 옮겨지므로,
    ///   대입 지점이 흩어지지 않도록 여기로 모은다(전환 시작도 여기서 한 번만 한다).
    /// </summary>
    procedure SetHotIndex(AValue: Integer);
  procedure NotifyLongHint(AIndex: Integer);
    function  FindItemAt(AX, AY: Integer): Integer;
    function  FindToolItemAt(AX, AY: Integer): Integer;
    function  ToolbarHasCaptions: Boolean;
    function  ToolbarHeight: Integer;
    { the columns of the menu (TMenuItem.Break), measured into FColumns: one, the whole menu, when no item breaks }
    function  CalcMenuWidth: Integer;
    { the width of the items AFirst..ALast, by the widest of each part }
    function  ItemsWidth(AFirst, ALast: Integer; out AShortcutWidth: Integer): Integer;
    function  ColumnOf(AIndex: Integer): Integer;
    { the item beside AIndex in the next (1) or previous (-1) column, the nearest that can be chosen; -1 none }
    function  ItemBeside(AIndex, ADelta: Integer): Integer;
    function  CalcMenuHeight: Integer;
    function  IsVisibleItem(AIndex: Integer): Boolean;
    procedure OpenSubmenu(AIndex: Integer);
    function IsSubmenu: Boolean;
    procedure CloseSubmenu;
    function HasOpenSubmenu: Boolean;
    { the chosen item changed: after ADelay its submenu opens and the open one closes, as in Windows' menus }
    procedure AskSubmenu(AIndex: Integer; ADelay: Cardinal);
    { the mouse is in a submenu: the menus it came from choose the items that opened them, and nothing waits in them }
    procedure KeepTheWayHere;
    { closes what a menu above has waited long enough to close - this one too, then }
    procedure CloseWhenDueAbove;
    { the mouse is on no menu: the last one chooses nothing }
    procedure MouseIsGone;
    procedure WMMouseLeave(var AMsg: TMessage); message WM_MOUSELEAVE;
    procedure WMTimer(var AMsg: TWMTimer); message WM_TIMER;
    /// <summary>연 폼 안에 오버레이로 띄운다(들어가면). 못 띄우면 False — 제 창으로 띄운다.</summary>
    function ShowInsideOpener(AX, AY: Integer): Boolean;
    /// <summary>하위 메뉴를 열 때가 됐으면 연다(메뉴 루프가 돌 때마다).</summary>
    procedure OpenSubmenuWhenDue;
    /// <summary>화면 좌표의 팝업 사각형 — 제 창이든 폼 안 오버레이든.</summary>
    function ScreenRect: TRect;
  public
    /// <summary>폼 안 오버레이로 뜰 때 그림자를 그리지 않는다(사용자: 메뉴는 그림자 없이).</summary>
    function OverlayShadow: Boolean; override;
  private
    procedure WMActivate(var AMsg: TWMActivate); message WM_ACTIVATE;
    procedure WMMouseActivate(var AMsg: TWMMouseActivate); message WM_MOUSEACTIVATE;
    procedure WMDpiChanged(var AMsg: TWMDpi); message WM_DPICHANGED;
    procedure CMSCUIAExpand(var AMsg: TMessage); message CM_SCUIA_EXPAND;
  protected
    // IAccessibleControl — UIA 메뉴(urMenu 루트 + 항목 urMenuItem 프래그먼트) 노출.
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

    procedure CreateParams(var AParams: TCreateParams); override;
    function  DoMouseWheel(AShift: TShiftState; AWheelDelta: Integer; AMousePos: TPoint): Boolean; override;
    procedure Paint; override;
    procedure MouseMove(AShift: TShiftState; AX, AY: Integer); override;
    procedure MouseDown(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer); override;
    procedure MouseUp(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer); override;
    procedure KeyDown(var AKey: Word; AShift: TShiftState); override;
  public
    /// <summary>항목 목록으로 팝업 창을 만든다.</summary>
    /// <param name="AItems">표시할 메뉴 항목.</param>
    /// <param name="AZoom">
    ///   여는 쪽의 앱 줌 배율(1.0=없음).
    ///   주의: <b>팝업은 별도 창이라 폼의 <c>ScaleBy</c>(줌)가 닿지 않는다</b> — 여는 쪽이
    ///   자기 배율을 넘겨 줘야 글자와 줄 높이가 본체와 같은 크기로 나온다.
    /// </param>
    constructor CreatePopup(AItems: TMenuItems; AZoom: Single = 1);
    destructor Destroy; override;

    procedure ClosePopup;
    procedure ShowAt(AX, AY: Integer);

    /// <summary>포커스를 줄 수 있을 때만 준다 — 받을 수 없는 상태면 조용히 넘어갑니다.</summary>
    /// <remarks>
    ///   주의: VCL <c>SetFocus</c> 는 숨김·비활성 상태에서 <c>EInvalidOperation</c> 을 던진다.
    ///   포커스는 편의 동작이라 실패가 예외일 이유가 없다.
    /// </remarks>
    procedure SetFocus; override;
  end;

var
  GActivePopups: TList<TPopupWindow>;
  { 메뉴 네비 키 엣지 추적(전역) — 팝업이 전환(닫고 새로 열림)돼도 유지되어야
    키를 누르고 있는 동안 새 팝업에서 재발동(연타)되지 않는다. 키를 떼면
    GetAsyncKeyState 가 0 이 되어 해제된다. }
  GMenuPolledKeyDown: array[Byte] of Boolean;

  { 화살표 키 자동반복 다음 발동 시각(GetTickCount, ms). 팝업 전환에도 박자가
    이어지도록 전역으로 둔다(GMenuPolledKeyDown 과 동일 수명). }
  GMenuKeyNextRepeat: array[Byte] of Cardinal;

var
  { the mouse message being handled is a real move }
  GMenuMoved: Boolean;
  { and of the hand's mouse: a posted one (a test, automation) leaves the cursor elsewhere, which Windows would tell as
    the mouse having left }
  GMenuMovedByHand: Boolean;

procedure MenuMouseStart;
begin
  var LPos := GetMessagePos;
  GMenuMouseAnchor := Point(SmallInt(LPos and $FFFF), SmallInt(LPos shr 16));
  GMenuByMouse := False;
  GMenuMoved := False;
end;

function IsOnActivePopup(const APoint: TPoint): Boolean;
begin
  if GActivePopups <> nil then
    for var LPopup in GActivePopups do
      if PtInRect(LPopup.ScreenRect, APoint) then
        Exit(True);
  Result := False;
end;

{ where a mouse message happened (screen pixels); False for another message }
function MouseMessagePlace(const AMsg: TMsg; out APlace: TPoint): Boolean;
begin
  APlace := Point(SmallInt(AMsg.lParam and $FFFF), SmallInt((AMsg.lParam shr 16) and $FFFF));
  case AMsg.message of
    WM_MOUSEMOVE, WM_LBUTTONDOWN, WM_RBUTTONDOWN, WM_MBUTTONDOWN:
      Result := Winapi.Windows.ClientToScreen(AMsg.hwnd, APlace);
    WM_NCMOUSEMOVE, WM_NCLBUTTONDOWN, WM_NCRBUTTONDOWN, WM_NCMBUTTONDOWN:
      Result := True;
  else
    Result := False;
  end;
end;

procedure ShowBarPopup(AMenu: TObject; AX, AY: Integer; AZoom: Single);
var
  LMenu: TPopupMenu;
begin
  if AMenu = nil then
    Exit;

  LMenu := TPopupMenu(AMenu);
  if LMenu.Items.Count = 0 then
    Exit;

  { 팝업은 한 번에 하나 — 새 맨 위 팝업이 뜨면 열려 있던 것은 닫는다. 주의: 메뉴 루프는 클릭을 그대로 보내므로,
    떠 있는 동안 다른 곳을 오른쪽 클릭하면 그 문맥 메뉴가 <b>안쪽 루프로</b> 열려 둘이 겹쳐 남았다(프로젝트
    관리자, 2026-12-10). 닫힌 바깥 팝업의 루프는 안쪽 것이 끝나면 FClosing 을 보고 빠진다. }
  CloseAllBarPopups;
  if GActiveMenuBar = nil then
    MenuMouseStart;

  var LWnd := TPopupWindow.CreatePopup(LMenu.Items, AZoom);
  try
    { 툴바 줄은 치수 계산 전에 넘겨야 한다 — CreatePopup 이 이미 Width/Height 를 잡았으므로
      여기서 다시 계산한다. }
    LWnd.SetToolbarItems(LMenu.ToolbarItems);

    if LMenu.Alignment <> paLeft then
    begin
      { 자리는 화면 픽셀이고 폭은 96DPI 단위다 }
      var LWidth := LWnd.Width;
      var LMonitor := Screen.MonitorFromPoint(Point(AX, AY));
      if Assigned(LMonitor) and (LMonitor.PixelsPerInch > 0) then
      begin
        LWidth := MulDiv(LWidth, LMonitor.PixelsPerInch, 96);
      end;
      AX := AX - (if LMenu.Alignment = paRight then LWidth else LWidth div 2);
    end;

    LWnd.ShowAt(AX, AY);
  finally
    LWnd.Free;
  end;
end;

procedure ShowBarPopupItems(AItems: TObject; AX, AY: Integer; AZoom: Single);
var
  LItems: TMenuItems;
begin
  if AItems = nil then
    Exit;

  LItems := TMenuItems(AItems);
  if LItems.Count = 0 then
    Exit;

  { 팝업은 한 번에 하나 — 새 맨 위 팝업이 뜨면 열려 있던 것은 닫는다. 주의: 메뉴 루프는 클릭을 그대로 보내므로,
    떠 있는 동안 다른 곳을 오른쪽 클릭하면 그 문맥 메뉴가 <b>안쪽 루프로</b> 열려 둘이 겹쳐 남았다(프로젝트
    관리자, 2026-12-10). 닫힌 바깥 팝업의 루프는 안쪽 것이 끝나면 FClosing 을 보고 빠진다. }
  CloseAllBarPopups;
  if GActiveMenuBar = nil then
    MenuMouseStart;

  var LWnd := TPopupWindow.CreatePopup(LItems, AZoom);
  try
    LWnd.ShowAt(AX, AY);
  finally
    LWnd.Free;
  end;
end;

function ActivePopupScreenRect: TRect;
begin
  Result := Default(TRect);
  if (GActivePopups <> nil) and (GActivePopups.Count > 0) then
    Result := GActivePopups[0].ScreenRect;
end;

function ActivePopupCount: Integer;
begin
  Result := 0;
  if GActivePopups <> nil then
    for var LPopup in GActivePopups do
    begin
      { a submenu is the one some open popup opened (IsSubmenu only looks at the order) }
      var LOpened := False;
      for var LOpener in GActivePopups do
        LOpened := LOpened or (LOpener.FSubWindow = LPopup);
      if not LOpened then
        Inc(Result);
    end;
end;

function OpenPopupItems(ALevel: Integer): TObject;
begin
  Result := if (GActivePopups <> nil) and (ALevel >= 0) and (ALevel < GActivePopups.Count) then
    TObject(GActivePopups[ALevel].FItems) else nil;
end;

function OpenPopupWindow(ALevel: Integer): HWND;
begin
  Result := if (GActivePopups <> nil) and (ALevel >= 0) and (ALevel < GActivePopups.Count) and
    not GActivePopups[ALevel].ShownInside then GActivePopups[ALevel].Handle else 0;
end;

function ActivePopupsShownInside: Boolean;
begin
  Result := (GActivePopups <> nil) and (GActivePopups.Count > 0);
  if Result then
    for var LPopup in GActivePopups do
      if not LPopup.ShownInside then
        Exit(False);
end;

function HasActivePopup: Boolean;
begin
  Result := (GActivePopups <> nil) and (GActivePopups.Count > 0);
end;

{ 메뉴 루프가 보는 키 — 화살표·Enter·Home·End·Esc·F10·Alt·글자·숫자. }
function IsMenuKey(AVK: Integer): Boolean;
begin
  case AVK of
    VK_LEFT, VK_RIGHT, VK_UP, VK_DOWN, VK_RETURN, VK_HOME, VK_END, VK_ESCAPE, VK_F10, VK_MENU,
    Ord('A')..Ord('Z'), Ord('0')..Ord('9'):
      Result := True;
  else
    Result := False;
  end;
end;

procedure MenuSyncKeyEdges;
begin
  for var LVk := 0 to 255 do
    if IsMenuKey(LVk) then
    begin
      if GetAsyncKeyState(LVk) >= 0 then
        GMenuPolledKeyDown[LVk] := False
      else if not GMenuPolledKeyDown[LVk] then
      begin
        { 주의: 자동반복 시각도 정한다 — 남은 옛 시각이 지나 있으면 아직 누르고 있는 화살표를 곧바로 「반복」으로 한 번
          더 처리한다(F10 → ↓ 로 연 팝업이 둘째 항목에 가 있었다, SC) }
        GMenuPolledKeyDown[LVk] := True;
        GMenuKeyNextRepeat[LVk] := GetTickCount + 400;
      end;
    end;
end;

function ActivePopupHotItem: TObject;
begin
  Result := nil;
  if (GActivePopups = nil) or (GActivePopups.Count = 0) then
    Exit;

  var LPopup := GActivePopups.Last;
  if (LPopup.FHotIndex >= 0) and (LPopup.FHotIndex < LPopup.FItems.Count) then
    Result := LPopup.FItems[LPopup.FHotIndex];
end;

function IsBarPopup(AForm: TObject): Boolean;
begin
  Result := AForm is TPopupWindow;
end;

procedure CloseAllBarPopups;
begin
  if GActivePopups = nil then
  begin
    Exit;
  end;

  { 주의: <b>스냅샷을 떠서 돈다.</b> <c>while Count > 0</c> 로 돌면 안 된다 —
    <c>ClosePopup</c> 은 이미 닫는 중인 창(<c>FClosing</c>)에서 <b>즉시 나가</b>
    목록에서 빠지지 않는다 — 그런 창이 Last 에 남으면 <b>영원히 돈다</b>(앱이 얼어붙는다).
    주의: 재현 경로를 확정하지는 못했다(지금은 CloseSubmenu 가 메시지를 펌프하지 않아
    재진입이 어렵다). 다만 걸리면 증상이 정지이고 방어 비용은 0 이라 막아 둔다.
    <para>안쪽부터 닫는다 — 자식 팝업이 먼저 사라져야 부모의 정리가 맞는다.</para> }
  var LSnapshot := GActivePopups.ToArray;
  for var I := High(LSnapshot) downto 0 do
  begin
    LSnapshot[I].ClosePopup;
  end;
end;

{$REGION 'TPopupWindow'}
const
  CScrollArrowH = 16;

  { 팝업 위쪽 툴바 줄 — 96DPI 논리값 }
  CBarPopupToolH   = 34;
  CBarPopupToolBtn = 28;
  CBarPopupToolPad = 6;

  { 캡션이 붙은 줄 — 아이콘 위, 글자 아래. 아이콘만 있는 줄보다 크게 잡는다.
    주의: 16px 아이콘은 글자와 같이 놓이면 눈에 띄지 않아 무엇인지 읽히지 않는다. }
  CBarPopupToolIcon      = 16;
  CBarPopupToolIconLarge = 22;
  CBarPopupToolHCaption  = 54;
  CBarPopupToolBtnMinW   = 40;
  CBarPopupToolTextPad   = 10;
  CBarPopupToolSepW      = 9;

function TPopupWindow.Sc(AValue: Integer): Integer;
begin
  Result := Round(AValue * CurrentPPI / 96 * FZoom);
end;

constructor TPopupWindow.CreatePopup(AItems: TMenuItems; AZoom: Single);
begin
  inherited CreateNew(nil);

  { 주의: <b>VCL 의 <c>CreateNew</c> 는 DPI 를 맞춰 주지 않는다.</b>
    <c>ScaleForCurrentDPI</c> 를 부르는 것은 <c>CreateScaledNew</c> 뿐이라,
    이대로 두면 <c>CurrentPPI</c> 가 <b>96 에 머문 채</b> 글꼴과 치수가 잡힌다.
    그 뒤 창이 뜨면 Windows 가 DPI 를 알려 주어 <b>그리기만</b> 배율을 따라가는데,
    <b>창 높이는 96 기준 그대로</b>라 항목이 잘려 나간다(150% 에서 6항목 중 3개만 보인다). }
  ScaleForCurrentDPI;

  FItems := AItems;
  FToolItems := nil;
  FToolHotIndex := -1;
  FOwnsItems := False;

  { 항목 목록의 주인(팝업 메뉴·메뉴 줄·바)을 찾아 해제 통지를 청한다. 하위 메뉴의 목록은 부모 항목이 들고 있어
    컴포넌트에 닿을 때까지 거슬러 올라간다. }
  if AItems <> nil then
  begin
    var LOwner: TPersistent := AItems.Owner;
    while (LOwner <> nil) and not (LOwner is TComponent) do
    begin
      if (LOwner is TCollectionItem) and (TCollectionItem(LOwner).Collection <> nil) then
      begin
        LOwner := TCollectionItem(LOwner).Collection.Owner;
      end
      else
      begin
        LOwner := nil;
      end;
    end;

    if LOwner <> nil then
    begin
      FItemsOwner := TComponent(LOwner);
      FItemsOwner.FreeNotification(Self);
    end;
  end;
  FHotIndex := -1;
  FSubWindow := nil;
  FClosing := False;
  FScrollOffset := 0;
  FScrollTimer := 0;
  FNeedScroll := False;

  { 항목별 상태 갱신 훅 — 팝업 표시 직전, 치수 계산 전에 호출해 OnUpdate 가 바꾼
    Enabled/Checked/Caption/Visible 이 이번 표시에 그대로 반영되게 한다.
    주의: 하위까지 내려간다(DoUpdateTree). 이 레벨만 갱신하면 <b>서브메뉴 부모</b>가 틀린다 —
      부모의 Enabled 는 자식을 집계하는데(TMenuItem.GetEnabled) 자식은 아직 만들 때의
      값이라, 처음 연 메뉴에서 비활성이어야 할 것이 활성으로 보이고 마우스로 서브메뉴를
      한 번 열어 봐야 고쳐졌다. }
  for var I := 0 to FItems.Count - 1 do
  begin
    FItems[I].DoUpdateTree;
  end;

  { 전역 정책: 액셀러레이터가 없는 항목에 자동 부여(OnUpdate 로 캡션이 바뀐 뒤 수행).
    모든 팝업/드롭다운/서브메뉴 항목이 기본적으로 액셀러레이터를 갖게 된다. }
  AssignMenuAccelerators(FItems);

  BorderStyle := bsNone;
  FormStyle := fsStayOnTop;
  DoubleBuffered := True;
  { 주의: KeyPreview 를 켜지 않는다. 메뉴 키는 ShowAt 루프가 키 상태를 읽어 KeyDown 을 직접 부르므로 필요 없고,
    켜면 메뉴에 얹은 입력 칸에 친 키가 칸보다 먼저 KeyDown 으로 가 니모닉·화살표로 처리된다(글자가 항목을 실행하고,
    ← 가 메뉴를 옮긴다). Esc 는 칸에 포커스가 있어도 루프가 닫는다. }
  KeyPreview := False;
  { 주의: 줌은 별도 창에 상속되지 않는다 — 여는 쪽이 넘겨 준 배율을 글꼴과 치수에 함께 먹인다. }
  FZoom := AZoom;
  if FZoom <= 0 then
  begin
    FZoom := 1;
  end;

  Font.Name := SLang('system.font');
  Font.Size := Round(9 * FZoom);

  { 주의: 치수를 재기 <b>전에</b> 컨트롤을 이 창의 자식으로 붙인다 — 붙는 순간 밀도 스코프
    (ScopeDensity=cdCompact)가 적용돼 높이·글자 크기가 확정된다. 재고 나서 붙이면
    줄 높이는 기본 밀도(32px) 기준으로 잡히고 컨트롤만 24 로 앉아 빈 띠가 남는다. }
  AdoptHostedControls;

  Width := CalcMenuWidth;
  FTotalHeight := CalcMenuHeight;
  Height := FTotalHeight;
end;

procedure TPopupWindow.SetHotIndex(AValue: Integer);
begin
  if FHotIndex = AValue then
  begin
    Exit;
  end;

  FHotIndex := AValue;

  { 주의: <b>키보드 이동</b>을 위한 통지다 — 방향키에는 MouseMove 같은 짝이 없어 여기서
    쏘지 않으면 키로 옮길 때 설명이 따라오지 않는다. 대신 이 값은 <b>걸러진</b>
    인덱스(비활성이면 -1)라, 마우스 경로는 이 호출 <b>뒤에</b> 제 값으로 다시 쏜다. }
  NotifyLongHint(AValue);
end;

{ 가리키는 항목의 롱힌트를 알린다.

  주의: <b>강조 대상과 설명 대상은 다르다.</b> 비활성 항목은 <b>강조하지 않는</b>다(누를 수
    있다고 약속하는 셈이라) — 그래서 MouseMove 가 그런 줄을
    FHotIndex 에서 걸러 -1 로 만든다. 그런데 <b>설명은 그때야말로 필요하다</b>:
    「왜 눌리지 않는지」를 상태 표시줄이 말해 줄 수 있어야 한다.
    그래서 이 통지는 <b>FHotIndex 가 아니라 커서 아래 실제 줄</b>을 받는다.
    (그러지 않으면 비활성 항목이 많은 메뉴에서 설명이 거의 뜨지 않아 배선이 죽은 것으로
     오인하기 쉽다.)
  주의: 구분선·컨트롤 줄은 설명할 것이 없으므로 비운다. }
procedure TPopupWindow.NotifyLongHint(AIndex: Integer);
begin
  if not Assigned(BarLongHintNotify) then
  begin
    Exit;
  end;

  if Assigned(FItems) and (AIndex >= 0) and (AIndex < FItems.Count)
    and not FItems[AIndex].IsSeparator and not FItems[AIndex].IsControl then
    BarLongHintNotify(LongHintText(FItems[AIndex].Hint))
  else
    BarLongHintNotify('');
end;

destructor TPopupWindow.Destroy;
begin
  { 주의: 닫히면 설명도 사라져야 한다 — 안 그러면 없어진 메뉴의 설명이 상태 표시줄에 남는다. }
  if Assigned(BarLongHintNotify) then
  begin
    BarLongHintNotify('');
  end;

  // UIA 프로바이더 정리 — 무효화·연결 해제·SendMessage 컨텍스트 예외 처리까지
  // TUIAHost.Release 안에 있다.
  FUIAHost.Release;

  { 자식으로 잡아 둔 앱 컨트롤을 먼저 놓아 준다 — inherited 가 자식을 해제하기 전에. }
  ReleaseHostedControls;

  FD2D.Free;
  CloseSubmenu;
  FreeAndNil(FOrphanItems);

  inherited;
end;

procedure TPopupWindow.WMGetObject(var AMessage: TMessage);
begin
  // 소멸 중 가드·루트 판별·프로바이더 생성은 전부 TUIAHost 안에 있다.
  if not FUIAHost.HandleGetObject(Self, AMessage) then
  begin
    inherited;
  end;
end;

procedure TPopupWindow.CreateParams(var AParams: TCreateParams);
begin
  inherited;

  { 주의: Style 을 통째로 대입(다른 borderless 팝업 창들의 관용구)하면 inherited 가 계산해 둔
    WS_CLIPCHILDREN 이 사라진다. 이 창은 AddControl 로 실제 windowed 자식(콤보 등)을 호스팅
    하므로 반드시 WS_CLIPCHILDREN 이 있어야 한다 — 없으면 항목을 옮겨 갈 때의 다시 그리기(
    Invalidate)이 창 전체를 다시 그릴 때마다 자식 영역까지 덮어 그려, 자식이 뒤늦게 스스로
    다시 그릴 때까지 깜빡인다. }
  AParams.Style := WS_POPUP or WS_CLIPCHILDREN;
  { 주의: <b>활성화되지 않는 창</b>이다(윈도우 메뉴와 같다) — 메뉴가 떠 있는 동안에도 연 폼이 활성 창으로 남고,
    포커스도 원래 컨트롤에 그대로 있다. 키는 루프가 스레드의 키 메시지로 읽으므로 포커스가 필요 없다. 얹은 컨트롤을
    누를 때만 활성화를 허용한다(WMMouseActivate). }
  AParams.ExStyle := WS_EX_TOPMOST or WS_EX_TOOLWINDOW or WS_EX_NOACTIVATE;
  AParams.WindowClass.Style := AParams.WindowClass.Style or CS_DROPSHADOW;
end;

function TPopupWindow.CalcMenuWidth: Integer;
begin
  var First := Default(TMenuColumn);
  FColumns := [First];
  var Started := False;
  for var I := 0 to FItems.Count - 1 do
  begin
    if not IsVisibleItem(I) then
      Continue;
    { the first item begins the first column whether it breaks or not }
    if Started and (FItems[I].Break <> mbNone) then
    begin
      var Column := Default(TMenuColumn);
      Column.First := I;
      Column.Line := FItems[I].Break = mbBarBreak;
      FColumns := FColumns + [Column];
    end;
    Started := True;
  end;

  Result := 0;
  for var I := 0 to High(FColumns) do
  begin
    if FColumns[I].Line then
      Result := Result + Sc(CBarPopupSepH);
    var Last := if I < High(FColumns) then FColumns[I + 1].First - 1 else FItems.Count - 1;
    FColumns[I].Left := Result;
    FColumns[I].Width := ItemsWidth(FColumns[I].First, Last, FColumns[I].ShortcutWidth);
    Result := Result + FColumns[I].Width;
  end;

  if Result < Sc(MenuMetrics.MinWidth) then
    Result := Sc(MenuMetrics.MinWidth);
end;

function TPopupWindow.ColumnOf(AIndex: Integer): Integer;
begin
  Result := High(FColumns);
  while (Result > 0) and (FColumns[Result].First > AIndex) do
    Dec(Result);
end;

function TPopupWindow.ItemBeside(AIndex, ADelta: Integer): Integer;
begin
  Result := -1;
  if AIndex < 0 then
    Exit;
  var Target := ColumnOf(AIndex) + ADelta;
  if (Target < 0) or (Target > High(FColumns)) then
    Exit;
  var Middle := FItems[AIndex].Bounds.CenterPoint.Y;
  var Nearest := MaxInt;
  for var I := FColumns[Target].First to FItems.Count - 1 do
  begin
    if ColumnOf(I) <> Target then
      Break;
    if FItems[I].IsSeparator or not FItems[I].Visible or not FItems[I].Enabled then
      Continue;
    var Distance := Abs(FItems[I].Bounds.CenterPoint.Y - Middle);
    if Distance < Nearest then
    begin
      Nearest := Distance;
      Result := I;
    end;
  end;
end;

function TPopupWindow.ItemsWidth(AFirst, ALast: Integer; out AShortcutWidth: Integer): Integer;
begin
  var LMaxCaption := Sc(60);
  var LMaxShortcut := 0;

  { 주의: <b>컨트롤 줄의 폭도 잰다.</b> 캡션만 재면 컨트롤만 든 팝업이 최소값
    120px 로 잡히고 <c>Relayout</c> 이 그 폭에 맞춰 <b>컨트롤을 눌러 버린다</b>(여러 열짜리
    고르기 판이 첫 열만 보인다). 높이를 <c>ControlRowHeight</c> 가 컨트롤에게 묻듯 폭도 묻는다. }
  var LMaxControl := 0;
  var LMaxOwn := 0;

  for var I := AFirst to ALast do
  begin
    if FItems[I].OwnerDrawn then
    begin
      if IsVisibleItem(I) then
      begin
        { 이 메뉴가 그렸을 때의 크기를 주고 묻는다 }
        var LWidth := Sc(CBarMenuGutterWidth) + Sc(6) + Sc(24) + Sc(16) + Sc(MenuMetrics.ExtraPadding) * 2 +
          D2DMeasureTextWidth(Font, FItems[I].Caption, CurrentPPI, FItems[I].Default);
        if FItems[I].Shortcut <> '' then
        begin
          LWidth := LWidth + MeasureKbdShortcut(Font, FItems[I].Shortcut, CurrentPPI, FZoom);
        end;
        FItems[I].MeasureOwn(Font, LWidth, StandardRowHeight(FItems[I]));
        { 항목은 창의 양 끝에서 1 씩 안에 놓인다 }
        LMaxOwn := Max(LMaxOwn, LWidth + 2);
      end;

      Continue;
    end;

    if FItems[I].IsSeparator then
      Continue;

    if FItems[I].IsControl then
    begin
      if Assigned(FItems[I].Control) and (FItems[I].Control.Width > LMaxControl) then
      begin
        LMaxControl := FItems[I].Control.Width;
      end;

      Continue;
    end;

    { 주의: 기본 항목은 굵게 그려지므로 굵은 폭으로 재야 한다 — 보통 폭으로 재면 그만큼
      오른쪽이 잘려 캡션 끝이 말줄임표가 된다. }
    var LW := D2DMeasureTextWidth(Font, FItems[I].Caption, CurrentPPI, FItems[I].Default);
    if LW > LMaxCaption then
      LMaxCaption := LW;

    if FItems[I].Shortcut <> '' then
    begin
      { kbd 스타일 키 캡 너비로 측정 — 평문 텍스트보다 padding+border 만큼 넓음 }
      LW := MeasureKbdShortcut(Font, FItems[I].Shortcut, CurrentPPI, FZoom);
      if LW > LMaxShortcut then
        LMaxShortcut := LW;
    end;
  end;

  AShortcutWidth := LMaxShortcut;

  { 주의: 여백은 TBarRenderer.DrawMenuItem 이 캔버스 배율(ScaledPx)로 올려 쓰는 값과 같아야 한다 —
    한쪽만 올리면 고배율에서 캡션이 말줄임되거나 키 캡이 캡션과 겹친다. }
  Result := Sc(CBarMenuGutterWidth) + Sc(6) + LMaxCaption;
  if LMaxShortcut > 0 then
    Result := Result + Sc(24) + LMaxShortcut
  else
    Result := Result + Sc(24); { 단축키 없어도 오른쪽 여백 확보 }

  Result := Max(Result + Sc(16) + Sc(MenuMetrics.ExtraPadding) * 2, LMaxOwn);

  { 컨트롤 줄은 거터 안쪽에 앉고 오른쪽에 6px 을 남긴다(<c>Relayout</c> 의 배치식과
    같은 값이어야 한다) — 그 폭이 캡션으로 잡은 폭보다 넓으면 그쪽을 따른다. }
  if LMaxControl > 0 then
  begin
    var LInset, LRight: Integer;
    GetControlInsets(LInset, LRight);

    var LNeeded := LInset + LMaxControl + LRight + 2;
    if LNeeded > Result then
    begin
      Result := LNeeded;
    end;
  end;
end;

{ 컨트롤 줄의 좌우 자리 — 폭을 재는 곳(CalcMenuWidth)과 앉히는 곳(DoLayout)이 함께 쓴다. }
procedure TPopupWindow.GetControlInsets(out ALeft, ARight: Integer);
begin
  ALeft := MulDiv(6, CurrentPPI, 96);
  ARight := ALeft;

  if HasCaptionItems then
  begin
    ALeft := Sc(CBarMenuGutterWidth) + Sc(MenuMetrics.ExtraPadding);
    ARight := ARight + Sc(MenuMetrics.ExtraPadding);
  end;
end;

{ 이 팝업에 <b>글자를 내는 항목</b>이 하나라도 있는가 — 거터(아이콘·체크 자리)를 비워 둘지
  정한다. 컨트롤 줄만 있으면 맞출 상대가 없으므로 들여쓰지 않는다. }
function TPopupWindow.HasCaptionItems: Boolean;
begin
  Result := False;

  for var I := 0 to FItems.Count - 1 do
  begin
    if FItems[I].IsSeparator or FItems[I].IsControl then
    begin
      Continue;
    end;

    if IsVisibleItem(I) then
    begin
      Exit(True);
    end;
  end;
end;

function TPopupWindow.IsVisibleItem(AIndex: Integer): Boolean;
begin
  if not FItems[AIndex].Visible then
    Exit(False);

  { trailing separator 제거: 이 항목 이후에 visible 비구분선이 없으면 숨김 }
  if FItems[AIndex].IsSeparator then
  begin
    for var J := AIndex + 1 to FItems.Count - 1 do
    begin
      if FItems[J].Visible and not FItems[J].IsSeparator then
        Exit(True);
    end;

    Exit(False);
  end;

  Result := True;
end;

{ 툴바 줄에 캡션이 붙은 항목이 하나라도 있는가 — 있으면 줄 전체가 "아이콘 위 · 글자 아래"
  형태가 된다(한 줄 안에서 어떤 버튼은 크고 어떤 버튼은 작으면 줄이 어그러진다). }
function TPopupWindow.ToolbarHasCaptions: Boolean;
begin
  Result := False;

  if not Assigned(FToolItems) then
  begin
    Exit;
  end;

  for var T := 0 to FToolItems.Count - 1 do
  begin
    if not FToolItems[T].IsSeparator and (FToolItems[T].Caption <> '') then
    begin
      Exit(True);
    end;
  end;
end;

{ 툴바 줄 높이 — 항목이 없으면 0(줄 자체가 없다). }
function TPopupWindow.ToolbarHeight: Integer;
begin
  if not (Assigned(FToolItems) and (FToolItems.Count > 0)) then
  begin
    Exit(0);
  end;

  if ToolbarHasCaptions then
  begin
    Result := Sc(CBarPopupToolHCaption);
  end
  else
  begin
    Result := Sc(CBarPopupToolH);
  end;
end;

function TPopupWindow.CalcMenuHeight: Integer;
begin
  { 주의: 위아래 여백은 DoLayout 과 <b>같은 상수</b>를 써야 한다.
    값이 다르면 창이 콘텐츠보다 커져 마지막 항목 아래에 빈 띠가 남는다. }
  var LRows := 0;     { the tallest column }
  var LColumnRows := 0;
  var LColumn := 0;

  for var I := 0 to FItems.Count - 1 do
  begin
    if not IsVisibleItem(I) then
      Continue;

    if ColumnOf(I) <> LColumn then
    begin
      LColumn := ColumnOf(I);
      LColumnRows := 0;
    end;

    LColumnRows := LColumnRows + MenuRowHeight(FItems[I]);
    LRows := Max(LRows, LColumnRows);
  end;

  Result := Sc(CBarPopupPadV) + ToolbarHeight + LRows + Sc(CBarPopupPadV);
end;

procedure TPopupWindow.DoLayout;
var
  LY, LH, LTop: Integer;
  LItem: TMenuItem;
begin
  LTop := Sc(CBarPopupPadV) + ToolbarHeight;   { CalcMenuHeight 와 같은 여백 }

  { 툴바 버튼 배치 — 왼쪽부터 늘어놓는다. 메뉴 항목과 좌표계가 겹치지 않도록 Bounds 를
    각자 목록에 따로 담는다. 캡션이 있으면 글자 폭에 맞춰 칸을 넓히고(잘리면 무엇인지
    읽히지 않는다), 구분선은 좁은 자리만 차지한다. }
  if ToolbarHeight > 0 then
  begin
    var LHasCaption := ToolbarHasCaptions;
    var LTX := Sc(CBarPopupToolPad);

    for var T := 0 to FToolItems.Count - 1 do
    begin
      var LItemW := Sc(CBarPopupToolBtn);
      var LItemH := Sc(CBarPopupToolBtn);

      if FToolItems[T].IsSeparator then
      begin
        LItemW := Sc(CBarPopupToolSepW);
        LItemH := ToolbarHeight - Sc(CBarPopupToolPad) * 2;
      end
      else
      if LHasCaption then
      begin
        LItemW := Max(Sc(CBarPopupToolBtnMinW),
          D2DMeasureTextWidth(Font, FToolItems[T].Caption, CurrentPPI) + Sc(CBarPopupToolTextPad));
        LItemH := ToolbarHeight - Sc(CBarPopupToolPad);
      end;

      var LTY := (ToolbarHeight - LItemH) div 2;
      FToolItems[T].Bounds := Rect(LTX, LTY, LTX + LItemW, LTY + LItemH);
      LTX := LTX + LItemW + Sc(2);
    end;
  end;

  if FNeedScroll and (FScrollOffset > 0) then
    LTop := LTop + Sc(CScrollArrowH);

  LY := LTop - FScrollOffset;
  var LColumn := 0;
  for var I := 0 to FItems.Count - 1 do
  begin
    LItem := FItems[I];
    if not IsVisibleItem(I) then
      Continue;

    LH := MenuRowHeight(LItem);

    if ColumnOf(I) <> LColumn then
    begin
      LColumn := ColumnOf(I);
      LY := LTop - FScrollOffset;
    end;

    { the last column takes what is left of a window made wider (the tool bar line, the least width) }
    LItem.Bounds := Rect(FColumns[LColumn].Left + 1, LY,
      (if LColumn < High(FColumns) then FColumns[LColumn].Left + FColumns[LColumn].Width else ClientWidth) - 1, LY + LH);

    { 컨트롤 자리 — 팝업 창을 부모로 잡고 그 줄 안에 앉힌다. 좌우는 메뉴 텍스트가
      시작하는 거터 안쪽에 맞춘다(아이콘 자리를 침범하지 않는다). }
    if LItem.IsControl then
    begin
      var LCtrl := LItem.Control;
      if LCtrl.Parent <> Self then
      begin
        LCtrl.FreeNotification(Self);
        LCtrl.Parent := Self;
      end;

      { 메뉴는 촘촘한 목록이다 — 컨트롤 줄만 여백이 넓으면 리듬이 깨진다. 위아래 1px 만
        띄우고 나머지를 컨트롤에 준다(96DPI 논리값). }
      var LMargin := MulDiv(1, CurrentPPI, 96);

      { 주의: <b>거터는 <u>이웃이 있을 때만</u> 비운다.</b> 왼쪽의 그 자리는 메뉴 항목의
        아이콘·체크 자리라, 컨트롤을 그 안쪽으로 들여 놓아야 항목들과 글자가 나란히 선다.
        그런데 <b>컨트롤만 든 팝업</b>에는 나란히 설 항목이 없다 — 그때 거터는 뜻 없는
        빈 띠가 되어 창 왼쪽이 통째로 빈다.
        맞출 상대가 없으면 맞추지 않는다. }
      var LInset, LRight: Integer;
      GetControlInsets(LInset, LRight);

      LCtrl.SetBounds(LItem.Bounds.Left + LInset, LItem.Bounds.Top + LMargin,
        Max(1, LItem.Bounds.Width - LInset - LRight),
        Max(1, LH - LMargin * 2));
      LCtrl.Visible := True;
    end;

    LY := LY + LH;
  end;
end;

function TPopupWindow.MenuRowHeight(AItem: TMenuItem): Integer;
begin
  Result := if AItem.OwnerDrawn then AItem.OwnSize.cy else StandardRowHeight(AItem);
end;

function TPopupWindow.StandardRowHeight(AItem: TMenuItem): Integer;
begin
  if AItem.IsSeparator then
  begin
    Result := Sc(CBarPopupSepH);
    Exit;
  end;

  if AItem.IsControl then
  begin
    Result := ControlRowHeight(AItem);
    Exit;
  end;

  Result := Sc(MenuMetrics.ItemHeight);
  if AItem.SubCaption <> '' then
  begin
    Inc(Result, Sc(CBarMenuSubCaptionH));
  end;
end;

function TPopupWindow.ControlRowHeight(AItem: TMenuItem): Integer;
begin
  if AItem.ControlHeight > 0 then
  begin
    Result := MulDiv(AItem.ControlHeight, CurrentPPI, 96);
    Exit;
  end;

  if Assigned(AItem.Control) and (AItem.Control.Height > 0) then
  begin
    { 위아래 1px 씩 — Relayout 의 LMargin 과 같은 값이어야 컨트롤이 제 높이로 앉는다. }
    Result := AItem.Control.Height + MulDiv(2, CurrentPPI, 96);
    Exit;
  end;

  Result := Sc(MenuMetrics.ItemHeight);
end;

function TPopupWindow.ScopeDensity: TDensity;
begin
  { 주의: 밀도 해석은 부모 체인을 타고 올라온다(ResolveDensity) — 컨트롤이 이 창을 부모로
    잡는 순간(SetParent → UpdateDensity) 여기 값이 적용돼 높이 24 · 글자 9pt 가 된다. }
  Result := cdCompact;
end;

procedure TPopupWindow.Notification(AComponent: TComponent; AOperation: TOperation);
begin
  inherited;

  { 주의: 메뉴가 열려 있는 동안 <b>주인이 해제되면</b>(폼이 닫히거나 동적 팝업을 타이머가 해제) 항목 목록도 함께
    사라진다. 추적 루프와 그리기가 죽은 목록을 읽지 않도록 빈 목록으로 바꿔 끼우고 닫는다.
    주의: <b>FClosing 만 세우면 안 된다</b> — 창은 떠 있고 열린 목록에도 남는데, ClosePopup 은 FClosing 을 보고
    곧바로 나가 아무도 닫지 못했다. 프로젝트 관리자의 메뉴는 열 때마다 앞 것을 해제하고 다시 만들므로, 메뉴가 떠
    있는 채 다른 곳을 오른쪽 클릭하면 앞 메뉴가 그대로 남아 둘이 겹쳤다(2026-12-10). 실제로 닫는다. }
  if (AOperation = opRemove) and (AComponent = FItemsOwner) then
  begin
    FItemsOwner := nil;

    if not FOwnsItems then
    begin
      if FOrphanItems = nil then
      begin
        FOrphanItems := TMenuItems.Create(nil);
      end;

      FItems := FOrphanItems;
      FToolItems := nil;
      FHotIndex := -1;
      FToolHotIndex := -1;
      FItemsDetached := True;
      ClosePopup;
    end;

    Exit;
  end;

  { 메뉴가 열려 있는 동안 앱이 그 컨트롤을 해제하면 항목이 죽은 참조를 들고 남는다. }
  if (AOperation = opRemove) and (FItems <> nil) and (AComponent is TControl) then
  begin
    for var I := 0 to FItems.Count - 1 do
    begin
      if FItems[I].Control = AComponent then
      begin
        FItems[I].Control := nil;
      end;
    end;
  end;
end;

procedure TPopupWindow.AdoptHostedControls;
begin
  if FItems = nil then
  begin
    Exit;
  end;

  for var I := 0 to FItems.Count - 1 do
  begin
    var LItem := FItems[I];
    if LItem.IsControl and Assigned(LItem.Control) and (LItem.Control.Parent <> Self) then
    begin
      LItem.Control.FreeNotification(Self);
      LItem.Control.Parent := Self;
    end;
  end;
end;

procedure TPopupWindow.ReleaseHostedControls;
begin
  { 주의: 팝업 창은 열 때마다 만들고 닫을 때 파괴된다. VCL 은 파괴되는 부모가 자식 컨트롤을
    <b>소유와 무관하게</b> 함께 해제하므로, 놓아 주지 않으면 앱의 콤보가 통째로 사라진다. }
  if (FItems = nil) or FItemsDetached then
  begin
    Exit;
  end;

  for var I := 0 to FItems.Count - 1 do
  begin
    var LItem := FItems[I];
    if LItem.IsControl and (LItem.Control.Parent = Self) then
    begin
      LItem.Control.Visible := False;
      LItem.Control.Parent := nil;
    end;
  end;
end;

function TPopupWindow.HostedInputHasFocus(AFocus: HWND): Boolean;
begin
  Result := False;
  var LWindow := WindowControl;
  if (AFocus = 0) or not Assigned(LWindow) or (LWindow.Handle <> AFocus) then
    Exit;

  { 폼 안 오버레이로 떴으면 포커스는 그 폼의 창이 적어 둔다 — GetActiveControl 이 이 팝업 안의 것만 돌려준다 }
  var LFocused := GetActiveControl;
  Result := Assigned(LFocused) and (LFocused <> Self);
end;

procedure TPopupWindow.FocusedInside(ATarget: Vcl.Base.Controls.TControl);
begin
  inherited;

  { 팝업은 활성화하지 않고 뜨므로 키보드는 연 폼에 있다. 얹은 컨트롤은 창이 없어 포커스가 이 창의 기록으로만
    남는다 — 창의 포커스도 가져와야 글자와 입력기(조합은 포커스 창에만 온다)가 그 컨트롤로 온다.
    닫힐 때 돌려준다(ClosePopup). }
  if (ATarget <> Self) and not FClosing and not ShownInside and HandleAllocated and IsWindowVisible(Handle) and
    (Winapi.Windows.GetFocus <> Handle) then
  begin
    FFocusBefore := Winapi.Windows.GetFocus;
    Winapi.Windows.SetFocus(Handle);
  end;
end;

procedure TPopupWindow.DoScroll(ADelta: Integer);
var
  LMaxScroll: Integer;
begin
  LMaxScroll := FTotalHeight - Height;
  if LMaxScroll < 0 then
    LMaxScroll := 0;

  FScrollOffset := FScrollOffset + ADelta;
  if FScrollOffset < 0 then
    FScrollOffset := 0;

  if FScrollOffset > LMaxScroll then
    FScrollOffset := LMaxScroll;

  DoLayout;
  Invalidate;
end;

{ 위쪽 툴바 줄 — 아이콘 버튼 + 아래 구분선.
  주의: 타입 단위 캐스케이드 조회(TStyleManager.Resolve(AClass, ...))는 인스턴스 캐시가 없다
    (TCustomControl 의 CachedResolvedStyle 과 달리). 항목 루프 안에서 매번 부르면 딕셔너리
    조회가 항목 수만큼 쌓이므로, 상태별로 루프 밖에서 1회씩만 해석해 재사용한다. }
procedure TPopupWindow.DrawToolbarStrip;
begin
  var LH := ToolbarHeight;
  if LH = 0 then
  begin
    Exit;
  end;

  var LNormalStyle := TStyleManager.Instance.Resolve(TPopupWindow, '', ssNormal, nil, 0, 'button');
  var LDisabledStyle := TStyleManager.Instance.Resolve(TPopupWindow, '', ssDisabled, nil, 0, 'button');

  var LHasCaption := ToolbarHasCaptions;

  var LDividerStyle := TStyleManager.Instance.Resolve(TPopupWindow, '', ssNormal, nil, 0, 'separator');
  var LDividerColor: TColor;
  ResolveStyleColor(LDividerStyle.BorderColor, Theme('border'), LDividerColor);

  for var T := 0 to FToolItems.Count - 1 do
  begin
    var LItem := FToolItems[T];
    var LR := LItem.Bounds;

    // 세로 구분선 — 무리를 갈라 준다(성별 셋 | 사망처럼). 클릭 대상이 아니다.
    if LItem.IsSeparator then
    begin
      FD2D.DrawVLine(LR.Left + LR.Width div 2, LR.Top, LR.Bottom, LDividerColor);
      Continue;
    end;

    // 주의: 호버 배경은 메뉴 항목 줄과 **같은 색·같은 세기**로 그린다(TBarRenderer 한 곳에
    // 값이 있다). 스타일 매니저에서 따로 풀어 쓰면 팔레트에 따라 팝업 배경과
    // 거의 같은 색이 나와 호버가 켜져도 아무 일도 안 일어나는 것처럼 보인다.
    if T = FToolHotIndex then
    begin
      FD2D.FillRoundRect(LR, Sc(4), TBarRenderer.MenuHoverColor, 0.8);
    end;

    var LColor: TColor;
    if not LItem.Enabled then
    begin
      ResolveStyleColor(LDisabledStyle.Fg, Theme('text.secondary'), LColor);
    end
    else
    begin
      ResolveStyleColor(LNormalStyle.Fg, Theme('text'), LColor);
    end;

    if LItem.IconName <> '' then
    begin
      var LSize := Sc(CBarPopupToolIcon);
      var LIconY := LR.Top + (LR.Height - LSize) div 2;

      // 캡션이 있으면 아이콘을 키워 위쪽에 놓고 글자는 그 아래에 둔다.
      if LHasCaption then
      begin
        LSize := Sc(CBarPopupToolIconLarge);
        LIconY := LR.Top + Sc(CBarPopupToolPad) div 2;
      end;

      TSvgIconRegistry.DrawState(LItem.IconName, FD2D,
        LR.Left + (LR.Width - LSize) div 2, LIconY, LSize, LColor, LItem.Enabled);
    end;

    if LHasCaption and (LItem.Caption <> '') then
    begin
      var LTextTop := LR.Top + Sc(CBarPopupToolPad) div 2 + Sc(CBarPopupToolIconLarge);
      FD2D.DrawTextRect(Rect(LR.Left, LTextTop, LR.Right, LR.Bottom),
        LItem.Caption, taCenter, LColor, 1.0, 0);
    end;

  end;

  FD2D.DrawHLine(1, ClientWidth - 1, LH - 1, LDividerColor);
end;

procedure TPopupWindow.SetToolbarItems(AItems: TMenuItems);
begin
  FToolItems := AItems;

  { 툴바 줄이 메뉴 본문보다 넓을 수 있다 — 좁으면 마지막 버튼이 잘린다. 주의: 칸 너비는
    캡션 유무·글자 길이마다 다르므로 상수로 어림하지 않고 실제 배치와 같은 규칙으로 잰다. }
  var LNeeded := 0;
  if ToolbarHeight > 0 then
  begin
    var LHasCaption := ToolbarHasCaptions;
    LNeeded := Sc(CBarPopupToolPad) * 2;

    for var T := 0 to FToolItems.Count - 1 do
    begin
      if FToolItems[T].IsSeparator then
      begin
        LNeeded := LNeeded + Sc(CBarPopupToolSepW) + Sc(2);
        Continue;
      end;

      if LHasCaption then
      begin
        LNeeded := LNeeded + Max(Sc(CBarPopupToolBtnMinW),
          D2DMeasureTextWidth(Font, FToolItems[T].Caption, CurrentPPI) + Sc(CBarPopupToolTextPad)) + Sc(2);
      end
      else
      begin
        LNeeded := LNeeded + Sc(CBarPopupToolBtn) + Sc(2);
      end;
    end;
  end;

  if LNeeded > Width then
  begin
    Width := LNeeded;
  end;

  FTotalHeight := CalcMenuHeight;
  Height := FTotalHeight;
end;

function TPopupWindow.FindToolItemAt(AX, AY: Integer): Integer;
begin
  Result := -1;
  if ToolbarHeight = 0 then
  begin
    Exit;
  end;

  for var T := 0 to FToolItems.Count - 1 do
  begin
    // 주의: 구분선은 클릭 대상이 아니다 — 잡히면 호버가 켜지고 클릭이 아무 일도 안 해
    // "눌리는데 안 되는 버튼" 이 된다.
    if FToolItems[T].IsSeparator then
    begin
      Continue;
    end;

    if PtInRect(FToolItems[T].Bounds, Point(AX, AY)) then
    begin
      Exit(T);
    end;
  end;
end;

function TPopupWindow.FindItemAt(AX, AY: Integer): Integer;
begin
  { 주의: 툴바 줄 안이면 메뉴 항목이 아니다. 스크롤로 항목 Bounds 가 위로 올라오면
    툴바 아래에 가려진 항목이 히트될 수 있다. }
  if AY < ToolbarHeight then
  begin
    Exit(-1);
  end;

  for var I := 0 to FItems.Count - 1 do
  begin
    if not FItems[I].Visible then
      Continue;

    if PtInRect(FItems[I].Bounds, Point(AX, AY)) then
      Exit(I);
  end;

  Result := -1;
end;

function CoversTheScreen(AWindow: HWND): Boolean;
begin
  var Style := GetWindowLong(AWindow, GWL_STYLE);
  if (GetWindowLong(AWindow, GWL_EXSTYLE) and WS_EX_TOPMOST = 0) or (Style and WS_CAPTION = WS_CAPTION) then
    Exit(False);
  var Covered: TRect;
  var Info: TMonitorInfo;
  Info.cbSize := SizeOf(Info);
  Result := GetWindowRect(AWindow, Covered) and
    GetMonitorInfo(MonitorFromWindow(AWindow, MONITOR_DEFAULTTONEAREST), @Info) and
    (Covered.Left <= Info.rcMonitor.Left) and (Covered.Top <= Info.rcMonitor.Top) and
    (Covered.Right >= Info.rcMonitor.Right) and (Covered.Bottom >= Info.rcMonitor.Bottom);
end;

{ Whether the key, pressed now, is for the menu. With Win it is Windows' or another program's shortcut (Win+Shift+S
  captures the screen), and a letter or digit with Ctrl is a shortcut too, not an item's access key. }
function IsMenuKeyPress(AVk: Word): Boolean;
begin
  if (GetKeyState(VK_LWIN) < 0) or (GetKeyState(VK_RWIN) < 0) or (GetAsyncKeyState(VK_LWIN) < 0) or
    (GetAsyncKeyState(VK_RWIN) < 0) then
    Exit(False);
  var Letter := (AVk >= Ord('0')) and (AVk <= Ord('9')) or (AVk >= Ord('A')) and (AVk <= Ord('Z'));
  Result := not Letter or (GetKeyState(VK_CONTROL) >= 0) and (GetAsyncKeyState(VK_CONTROL) >= 0);
end;

{ 키보드가 이 프로그램의 것인가 — 포그라운드 창이 이 프로세스의 것 }
function MenuKeysAreOurs: Boolean;
begin
  var LProcess: DWORD := 0;
  var LForeground := GetForegroundWindow;
  if LForeground = 0 then
    Exit(False);
  GetWindowThreadProcessId(LForeground, LProcess);
  Result := LProcess = GetCurrentProcessId;
end;

procedure TPopupWindow.ShowAt(AX, AY: Integer);
const
  { how long another program may be in front before the menu closes }
  AWAY_MILLISECONDS = 400;
var
  LMonitor: TMonitor;

  { 메뉴 네비/문자 키를 GetAsyncKeyState 엣지로 폴링한다 — 포커스/캡처와 무관
    (마우스로 연 NOACTIVATE 팝업은 키보드 포커스가 없어 WM_KEYDOWN 이 생성되지
    않으므로, ESC 와 동일하게 하드웨어 키 상태를 직접 읽는다). 막 눌린 순간
    (이전 안 눌림 → 현재 눌림)에 1회 KeyDown 을 발생시키고, AAllowRepeat 면 키를
    누르고 있는 동안 초기 지연 후 일정 간격으로 자동반복한다(화살표 전용 — 항목/
    메뉴를 연속 이동). 엣지·반복시각 플래그는 전역(GMenuPolledKeyDown/
    GMenuKeyNextRepeat) — 키 처리로 팝업이 전환(닫고 새로 열림)돼도 유지되어,
    키를 떼기 전까지 새 팝업에서 엣지가 재발동(연타)되지 않고 반복 박자도 이어진다. }
  procedure PollMenuKey(AVK: Word; AAllowRepeat: Boolean = False);
  const
    CRepeatDelay = 400;   // 첫 자동반복까지 초기 지연(ms)
    CRepeatRate = 40;     // 이후 반복 간격(ms)
  begin
    { 주의: GetAsyncKeyState 는 <b>전역</b> 키 상태다 — 다른 프로그램에 친 키도 보인다. 이 프로그램이 앞에 있을 때만
      본다(메뉴가 열린 채 다른 창에 글을 치면 그 글자가 니모닉으로 항목을 실행했다: 「다른 이름으로 저장」). }
    if not MenuKeysAreOurs then
      Exit;
    if GetAsyncKeyState(AVK) < 0 then
    begin
      if not GMenuPolledKeyDown[AVK] then
      begin
        { 막 눌림 — 즉시 1회 + 초기 지연 예약 }
        GMenuPolledKeyDown[AVK] := True;
        GMenuKeyNextRepeat[AVK] := GetTickCount + CRepeatDelay;
        { (marked as down above: it does not count as pressed when Ctrl or Win is let go first) }
        if not IsMenuKeyPress(AVK) then
          Exit;
        var LK: Word := AVK;
        KeyDown(LK, []);
      end
      else
      if AAllowRepeat and (GetTickCount >= GMenuKeyNextRepeat[AVK]) and IsMenuKeyPress(AVK) then
      begin
        { 자동반복 — 다음 박자 예약 후 발동 }
        GMenuKeyNextRepeat[AVK] := GetTickCount + CRepeatRate;
        var LK: Word := AVK;
        KeyDown(LK, []);
      end;
    end
    else
    begin
      GMenuPolledKeyDown[AVK] := False;
    end;
  end;

  { a key message of a control on the menu that has the focus and no window of its own: all but Esc and Tab, which stay
    the menu's, and Alt with a key. What an input method took (VK_PROCESSKEY) is always its own - Esc then ends the
    composition, not the menu }
  function IsHostedInputKey(const AMsg: TMsg): Boolean;
  begin
    case AMsg.message of
      WM_KEYDOWN, WM_KEYUP:
        Result := (AMsg.wParam <> VK_ESCAPE) and (AMsg.wParam <> VK_TAB);
      WM_SYSKEYDOWN:
        Result := AMsg.wParam = VK_PROCESSKEY;
      WM_CHAR, WM_DEADCHAR:
        Result := True;
    else
      Result := False;
    end;
  end;

  { a key message for the menu (LKeysAsMessages): the same keys PollMenuKey reads - arrows also while held (the
    message's repeat), the rest once per press; Esc closes one level. True: the popup closed (leave the loop).
    The edge flags follow, so a key still held when the loop changes to polling does not fire again }
  function MenuKeyMessage(const AMsg: TMsg): Boolean;
  begin
    Result := False;
    var LVk := Word(AMsg.wParam);
    if (AMsg.message = WM_KEYUP) or (AMsg.message = WM_SYSKEYUP) then
    begin
      if LVk < Length(GMenuPolledKeyDown) then
        GMenuPolledKeyDown[LVk] := False;
      Exit;
    end;
    if (AMsg.message <> WM_KEYDOWN) and (AMsg.message <> WM_SYSKEYDOWN) then
      Exit;

    { an IME on: a letter comes as VK_PROCESSKEY - the key itself from its scan code }
    if LVk = VK_PROCESSKEY then
      LVk := Word(MapVirtualKeyW(Cardinal((AMsg.lParam shr 16) and $FF), MAPVK_VSC_TO_VK));
    var LRepeat := (AMsg.lParam and (1 shl 30)) <> 0;
    var LArrow := (LVk = VK_LEFT) or (LVk = VK_RIGHT) or (LVk = VK_UP) or (LVk = VK_DOWN);
    if LRepeat and not LArrow then
      Exit;
    if LVk < Length(GMenuPolledKeyDown) then
      GMenuPolledKeyDown[LVk] := True;
    if not IsMenuKeyPress(LVk) then
      Exit;

    if LVk = VK_ESCAPE then
    begin
      if IsSubmenu then
        ClosePopup
      else
      begin
        { 맨 위 팝업: 메뉴바 강조로 돌아간다 — 한 번 더 Esc 를 눌러야 메뉴를 나간다(윈도우 메뉴와 같다) }
        if GActiveMenuBar <> nil then
          GActiveMenuBar.ReturnToBar;
        CloseAllBarPopups;
      end;
      Exit(True);
    end;

    if LArrow or (LVk = VK_RETURN) or (LVk = VK_HOME) or (LVk = VK_END) or ((LVk >= Ord('A')) and (LVk <= Ord('Z'))) or
      ((LVk >= Ord('0')) and (LVk <= Ord('9'))) then
    begin
      KeyDown(LVk, []);
      Result := not Visible or FClosing;
    end;
  end;

begin
  { 폼 안에 띄울 때는 모니터가 아니라 그 폼에 맞춘다 — 아래 모니터 보정 전의 자리를 둔다 }
  var LRequestedX := AX;
  var LRequestedY := AY;
  { 주의: <b>뜰 모니터의 DPI 로 먼저 맞춘다.</b> 배율이 다른 모니터가 섞인 환경에서는
    창을 만든 시점의 DPI 와 실제로 뜨는 자리의 DPI 가 <b>다를 수 있다</b> — 그때
    치수를 다시 재지 않으면 항목이 잘리거나 빈 띠가 남는다.
    주의: <c>DoLayout</c> <b>보다 먼저</b> 해야 한다. 항목 자리를 그 배율로 잡아야 하기 때문이다.
    주의: <b><c>CurrentPPI</c> 와 견주지 않는다</b>. 핸들이 있으면 그것은 VCL 이 쥔 배율이
    아니라 <b>창의 실제 DPI</b>(<c>GetDpiForWindow</c>)라, 창이 이미 그 모니터에 있으면 둘이 같아
    보여 맞추기를 건너뛰고, 항목이 잘리거나 빈 칸이 남는다. <c>ScaleForPPI</c> 는 VCL 이 쥔 값과 같으면 스스로 아무것도 하지 않는다. 치수 다시
    재기는 싸므로 늘 한다. }
  var LTarget := Screen.MonitorFromPoint(Point(AX, AY));
  if (LTarget <> nil) and (LTarget.PixelsPerInch > 0) then
  begin
    ScaleForPPI(LTarget.PixelsPerInch);

    Width := CalcMenuWidth;
    FTotalHeight := CalcMenuHeight;
    Height := FTotalHeight;
  end;

  DoLayout;

  LMonitor := LTarget;   { 위에서 이미 찾았다 }
  if LMonitor <> nil then
  begin
    FMaxHeight := LMonitor.WorkareaRect.Height - Sc(8);

    { 높이가 화면을 초과하면 스크롤 모드 }
    if FTotalHeight > FMaxHeight then
    begin
      Height := FMaxHeight;
      FNeedScroll := True;
    end;

    if AX + Width > LMonitor.WorkareaRect.Right then
      AX := if FBeside and (FBesideLeft - Width >= LMonitor.WorkareaRect.Left) then FBesideLeft - Width
        else LMonitor.WorkareaRect.Right - Width;

    if AY + Height > LMonitor.WorkareaRect.Bottom then
      AY := LMonitor.WorkareaRect.Bottom - Height;

    if AX < LMonitor.WorkareaRect.Left then
      AX := LMonitor.WorkareaRect.Left;

    if AY < LMonitor.WorkareaRect.Top then
      AY := LMonitor.WorkareaRect.Top;
  end;

  Left := AX;
  Top := AY;

  if GActivePopups = nil then
    GActivePopups := TList<TPopupWindow>.Create;

  GActivePopups.Add(Self);

  { 키보드로 열었으면 첫 항목을 강조한다(윈도우 메뉴와 같다) }
  var LOpenedByKey := GMenuOpenedByKey;
  GMenuOpenedByKey := False;
  if LOpenedByKey then
    for var LFirst := 0 to FItems.Count - 1 do
      if FItems[LFirst].Visible and FItems[LFirst].Enabled and not FItems[LFirst].IsSeparator and
        not FItems[LFirst].IsControl then
      begin
        SetHotIndex(LFirst);
        Break;
      end;

  { 이 팝업을 연 키를 아직 누르고 있으면 루프가 그것을 새로 눌린 키로 보지 않게 한다 }
  MenuSyncKeyEdges;

  { VCL Show 대신 Win32 직접 표시 — "Cannot change Visible" 재진입 방지.
    주의: <b>활성화하지 않고</b> 띄운다(SW_SHOWNOACTIVATE) — 윈도우 메뉴처럼 연 폼이 활성 창으로 남고 포커스도
    그대로다. 예전에는 SW_SHOW + SetForegroundWindow + SetFocus 로 팝업이 포커스를 가져가, 메뉴를 열 때마다 폼
    캡션이 비활성으로 바뀌고 편집기 커서가 사라졌다. 키는 아래 루프가 스레드의 키 메시지로 읽고(포커스가 연 폼에
    있으므로 이 스레드로 온다) 꺼내 버리므로 폼의 칸에 글자가 들어가지 않는다.
    주의: 창은 제 창으로 띄울 때만 만든다(아래) — 먼저 만들면 폼 안 오버레이로 띄울 수 없다. }
  { 마우스로 메뉴바를 클릭해 연 경우 메뉴바에 마우스 캡처가 걸려 있다 — 살아 있으면 팝업 위 클릭이 메뉴바로 간다.
    해제한다. F10/Alt 경로엔 캡처가 없으므로 무해. }
  ReleaseCapture;

  { 연 창(포그라운드 폼) 안에 들어가면 그 폼의 오버레이로 띄운다 — GPUI 처럼 창 없이. 활성화가 옮겨 가지
    않으므로 메뉴 사이를 오갈 때 메인 폼이 깜빡이지 않고, 키는 아래 폴링이 받는다. 넘치면(폼 가장자리·
    작은 창) 전처럼 제 창으로 띄운다. }
  if not ShowInsideOpener(LRequestedX, LRequestedY) then
  begin
    HandleNeeded;
    // 소유자를 연 창으로 — 메인 폼 소유로 두면 독립 창에서 연 메뉴가 메인 폼을 끌어올린다(AttachPopupOwner).
    AttachPopupOwner(Self, GetForegroundWindow);

    { at once, without FadeInPopupRun: going along the menu bar opens a menu at every step, and each was faint at first }
    ShowWindow(Handle, SW_SHOWNOACTIVATE);
    Visible := True;
    { its picture with the window, not a blank one first }
    UpdateWindow(Handle);
  end;

  { the window the menu belongs to: closed or hidden by the program (a timer, a background job), it takes the menu with it }
  var LOwnerForm := Vcl.Base.Forms.FormOfWindow(GetForegroundWindow);
  var LOwnerWindow: HWND := if ShownInside then WindowControl.Handle
    else if Assigned(LOwnerForm) then LOwnerForm.Handle
    else GetActiveWindow;
  if not IsWindowVisible(LOwnerWindow) then
    LOwnerWindow := 0;

  var LMouseReleased := False;
  { 우리가 앞일 때만 '다른 프로그램이 앞으로 왔다'를 본다 — 처음부터 뒤인 프로세스(무인 실행·API 로 연 메뉴)는
    열자마자 닫혔다 }
  var LWasForeground := MenuKeysAreOurs;
  { when another program's window came to the front; 0 while ours is there }
  var LAwaySince: UInt64 := 0;
  try
    while Visible and not FClosing do
    begin
      { 주의: <b>메뉴에 얹은 컨트롤(검색 칸 등)이 포커스를 쥐고 있으면 키는 그 컨트롤의 것이다.</b>
        그때도 글자·화살표를 메뉴 탐색으로 가져가면 칸에 아무것도 칠 수 없다 — 폴링을 쉬고
        키 메시지를 그대로 보낸다. ESC 는 아래에서 여전히 메뉴를 닫는다.
        제 창이 있는 컨트롤은 IsChild 로 알지만, 창 없는 컨트롤은 포커스 창이 이 팝업 자신이다(HostedInputHasFocus). }
      var LFocus := Winapi.Windows.GetFocus;
      var LHostedHasFocus := (LFocus <> 0) and (LFocus <> Handle) and IsChild(Handle, LFocus);
      var LHostedInput := not LHostedHasFocus and HostedInputHasFocus(LFocus);
      { 주의: <b>키보드가 이 스레드에 있으면(포커스가 우리 창) 키는 메시지로 읽는다.</b> 폴링은 「지금 눌려 있는가」만
        보므로 루프가 바쁜 사이(그리기, 다른 스레드의 Synchronize) 눌렀다 뗀 키를 <b>잃었다</b> — 빠르게 친 ↓·Enter
        가 사라져 엉뚱한 항목이 남거나 메뉴가 그대로 떠 있었다(2026-12-08, 실제 입력 메뉴 점검). 메시지는 쌓이므로
        잃지 않는다. 포커스가 이 스레드에 없을 때(다른 프로그램이 앞에서 키를 쥔 경우 등)만 예전대로 폴링한다. }
      var LKeysAsMessages := (LFocus <> 0) and not LHostedHasFocus;

      if not LHostedHasFocus and not LKeysAsMessages then
      begin
        { 키보드: GetAsyncKeyState 폴링 — 포커스/캡처 무관(마우스로 연 메뉴도 동작).
          KeyDown 이 팝업을 닫을 수 있으므로 호출 사이/직후 Visible 을 확인한다. }
        PollMenuKey(VK_LEFT, True);
        PollMenuKey(VK_RIGHT, True);
        PollMenuKey(VK_UP, True);
        PollMenuKey(VK_DOWN, True);
        PollMenuKey(VK_RETURN);
        PollMenuKey(VK_HOME);
        PollMenuKey(VK_END);
        for var LMnemonic := Ord('A') to Ord('Z') do
          PollMenuKey(LMnemonic);

        for var LMnemonic := Ord('0') to Ord('9') do
          PollMenuKey(LMnemonic);
      end;

      if not Visible or FClosing then
      begin
        Break;
      end;

      { 키 외 메시지(마우스/페인트 등) 비블로킹 펌프. 큐가 비면 짧게 Sleep —
        WaitMessage 는 포커스 없는 팝업에 키 메시지가 안 오면 깨어나지 못해 폴링이
        멈추므로, 주기적으로 깨어나 키를 폴링하도록 Sleep 을 쓴다. }
      var LMsg: TMsg;
      if PeekMessage(LMsg, 0, 0, 0, PM_REMOVE) then
      begin
        if LMsg.message = WM_QUIT then
        begin
          PostQuitMessage(Integer(LMsg.wParam));
          Break;
        end;

        Vcl.Base.Forms.NoticeUserInput(LMsg);

        { a move and a press are judged where the message has them, as Windows' menu loop does, not by the cursor and the
          buttons now: a fast mouse is further on, and a short click already over }
        var LPlace: TPoint;
        var LPressed := False;
        GMenuMoved := False;
        if MouseMessagePlace(LMsg, LPlace) then
        begin
          if (LMsg.message <> WM_MOUSEMOVE) and (LMsg.message <> WM_NCMOUSEMOVE) then
            LPressed := not IsOnActivePopup(LPlace)
          else if (LPlace.X <> GMenuMouseAnchor.X) or (LPlace.Y <> GMenuMouseAnchor.Y) then
          begin
            GMenuMoved := True;
            GMenuMovedByHand := (LMsg.pt.x = LPlace.X) and (LMsg.pt.y = LPlace.Y);
            GMenuByMouse := True;
            if not IsOnActivePopup(LPlace) then
              MouseIsGone;
          end;
          GMenuMouseAnchor := LPlace;
        end;

        { 키 메시지(WM_KEYFIRST~WM_KEYLAST)는 위 PollMenuKey 폴링과 ESC 폴링이
          전담한다. SW_SHOW 로 팝업이 포커스를 가지면 WM_KEYDOWN 도 생성되는데,
          이를 DispatchMessage 하면 폴링과 합쳐 KeyDown 이 한 번 입력에 두 번
          호출돼 ←/→ 가 두 칸 가거나 전환이 꼬인다(엉뚱한 동작). 키는 버린다.
          얹은 컨트롤이 포커스를 쥔 동안은 폴링을 쉬므로 겹칠 일이 없다 — 그 키는 보낸다. }
        if LHostedHasFocus or (LMsg.message < WM_KEYFIRST) or (LMsg.message > WM_KEYLAST) or
          (LHostedInput and IsHostedInputKey(LMsg)) then
        begin
          TranslateMessage(LMsg);
          DispatchMessage(LMsg);
          if LPressed then
          begin
            CloseAllBarPopups;
            Break;
          end;
        end
        else
        if LKeysAsMessages and MenuKeyMessage(LMsg) then
        begin
          Break;
        end;
      end
      else
      begin
        { not Sleep: it rests a whole timer tick (about 15 ms) with the mouse already waiting. Woken by any input,
          and after 10 ms at the latest, for the key polling above }
        var LNone: THandle := 0;
        MsgWaitForMultipleObjects(0, @LNone, False, 10, QS_ALLINPUT);
        { other threads' Synchronize calls (background jobs, the open API's command server) wait for the main
          thread - this loop is the main thread's while a menu is up, so it lets them run when it has nothing
          else to do (before: a build's progress and every API call stood still while a menu was open) }
        CheckSynchronize;
        if not Visible or FClosing then
          Break;
      end;

      if Application.Terminated then
        Break;

      if (LOwnerWindow <> 0) and not IsWindowVisible(LOwnerWindow) then
      begin
        CloseAllBarPopups;
        Break;
      end;

      { 다른 프로그램이 앞으로 오면 닫는다(윈도우 메뉴와 같다). 주의: 팝업이 활성 창이 아니므로 WA_INACTIVE 로는
        알 수 없다 — 전경 창의 프로세스를 본다. 같은 프로세스의 창(얹은 컨트롤의 드롭다운 등)은 둔다. }
      { Not at once: a screen capture tool first has a window of its own in front and only then covers the screen. Under
        that cover the menu stays, and the mouse there picks an area: no press outside the menu. }
      var LCovered := False;
      if MenuKeysAreOurs then
      begin
        LWasForeground := True;
        LAwaySince := 0;
      end
      else if LWasForeground and (GetForegroundWindow <> 0) then
      begin
        LCovered := CoversTheScreen(GetForegroundWindow);
        if LCovered or (LAwaySince = 0) then
          LAwaySince := GetTickCount64
        else if GetTickCount64 - LAwaySince > AWAY_MILLISECONDS then
        begin
          CloseAllBarPopups;
          Break;
        end;
      end;
      if LCovered then
        LMouseReleased := False;

      { 하위 메뉴 지연 — 위 FSubmenuDue 의 주의 }
      CloseWhenDueAbove;
      OpenSubmenuWhenDue;
      if not Visible or FClosing then
        Break;

      if Assigned(GPopupTrackFunc) and GPopupTrackFunc then
      begin
        ClosePopup;
        Break;
      end;

      { ESC 는 <b>한 단계만</b> 닫는다(윈도우 표준) — 하위 메뉴면 그 창만, 맨 위 팝업이면 전부.
        주의: 같은 한 번의 누름을 상위 팝업의 루프가 다시 보지 않도록 전역 엣지(GMenuPolledKeyDown)에
        처리했다고 표시하고, 키를 뗄 때 푼다. }
      if not LKeysAsMessages and MenuKeysAreOurs and (GetAsyncKeyState(VK_ESCAPE) < 0) then
      begin
        if not GMenuPolledKeyDown[VK_ESCAPE] then
        begin
          GMenuPolledKeyDown[VK_ESCAPE] := True;
          if IsSubmenu then
            ClosePopup
          else
          begin
            { 맨 위 팝업: 메뉴바 강조로 돌아간다(위 MenuKeyMessage 와 같다) }
            if GActiveMenuBar <> nil then
              GActiveMenuBar.ReturnToBar;
            CloseAllBarPopups;
          end;
          Break;
        end;
      end
      else
        GMenuPolledKeyDown[VK_ESCAPE] := False;

      { 마우스 버튼 릴리스 감지 후부터 밖 클릭 체크 — 왼쪽·오른쪽 모두(윈도우 메뉴처럼 밖을 오른쪽 클릭해도 닫힌다) }
      if LCovered then
        { the press is the other program's }
      else
      if not LMouseReleased then
      begin
        if (GetAsyncKeyState(VK_LBUTTON) >= 0) and (GetAsyncKeyState(VK_RBUTTON) >= 0) then
          LMouseReleased := True;
      end
      else
      if HiWord(GetQueueStatus(QS_MOUSEBUTTON)) <> 0 then
        { a press of ours that waits in the queue: read there }
      else
      if (GetAsyncKeyState(VK_LBUTTON) < 0) or (GetAsyncKeyState(VK_RBUTTON) < 0) then
      begin
        var LPt: TPoint;
        GetCursorPos(LPt);
        var LOutside := True;
        if GActivePopups <> nil then
          for var I := 0 to GActivePopups.Count - 1 do
          begin
            var LR := GActivePopups[I].ScreenRect;
            if PtInRect(LR, LPt) then
            begin
              LOutside := False;
              Break;
            end;
          end;
        if LOutside then
        begin
          CloseAllBarPopups;
          Break;
        end;
      end;
    end;
  finally
    if GActivePopups <> nil then
    begin
      GActivePopups.Remove(Self);
      if GActivePopups.Count = 0 then
        FreeAndNil(GActivePopups);
    end;
  end;
end;

procedure TPopupWindow.SetFocus;
begin
  if not CanTakeFocus(Self) then
  begin
    Exit;
  end;

  inherited SetFocus;
end;

procedure TPopupWindow.ClosePopup;
begin
  { 재진입 방지 — CloseAllBarPopups 루프 + CloseSubmenu 연쇄에서
    동일 인스턴스가 두 번 진입할 수 있음 }
  if FClosing then
    Exit;

  FClosing := True;

  FSubmenuDue := 0;
  if FScrollTimer <> 0 then
  begin
    KillTimer(MessageHandle, FScrollTimer);
    FScrollTimer := 0;
  end;

  CloseSubmenu;

  if GActivePopups <> nil then
    GActivePopups.Remove(Self);

  { 얹은 컨트롤이 가져온 키보드를 돌려준다. 주의: 숨기기 전에 한다 — 숨기면 Windows 가 다음 활성 창을 고르는데 연 폼이
    아닐 수 있다(이 창의 소유자는 뜰 때의 전경 창이다). 다른 창이 이미 가져갔으면 건드리지 않는다. }
  if (FFocusBefore <> 0) and HandleAllocated and (Winapi.Windows.GetFocus = Handle) and IsWindow(FFocusBefore) then
    Winapi.Windows.SetFocus(FFocusBefore);
  FFocusBefore := 0;

  { VCL Hide 대신 Win32 직접 숨김 — "Cannot change Visible" 재진입 방지. 폼 안 오버레이면 거기서 내린다. }
  if ShownInside then
    Hide
  else if HandleAllocated then
    ShowWindow(Handle, SW_HIDE);

  Visible := False;

  { 주의: 여기서 앱의 항목과 인연을 끊는다. 이 창은 앱의 메뉴 항목 목록을 그대로 가리키는데, 닫힌 직후에 도는
    클릭 처리기가 그 목록을 다시 짜면(최근 파일, 언어 전환, 동적 팝업 해제) 창이 해제될 때 이미 없는 목록을 읽는다.
    잡아 둔 컨트롤을 지금 놓아 주고, 그 뒤로는 목록을 건드리지 않는다. }
  ReleaseHostedControls;
  FItemsDetached := True;
end;

{ 이 팝업이 다른 팝업에서 열린 하위 메뉴인가 — 열린 팝업 목록의 첫 번째(맨 위 팝업)가 아니면 하위 메뉴다. }
function TPopupWindow.IsSubmenu: Boolean;
begin
  Result := (GActivePopups <> nil) and (GActivePopups.IndexOf(Self) > 0);
end;

procedure TPopupWindow.OpenSubmenu(AIndex: Integer);
var
  LItem: TMenuItem;
  LPt: TPoint;
  LSub: TPopupWindow;
begin
  { 재진입 차단 — 자식 ShowAt 의 중첩 메시지 루프 중에 부모의 submenu 타이머가
    다시 OpenSubmenu 를 호출하면, CloseSubmenu 가 콜 스택에 살아있는 자식을
    Free 해버려 AV 가 발생. FOpeningSubmenu 가 true 인 동안에는 새 호출 무시. }
  if FOpeningSubmenu or FClosing then
    Exit;

  if (AIndex < 0) or (AIndex >= FItems.Count) then
    Exit;

  LItem := FItems[AIndex];
  if not LItem.HasChildren then
    Exit;

  LSub := nil;
  FOpeningSubmenu := True;
  try
    CloseSubmenu;

    { 펼치기 직전 콜백(OnPopup): 동적으로 채우는 하위 메뉴(다시 열기·즐겨찾기 열기)는 여기서 만들어진다.
      최상위 메뉴는 메뉴바가 부르지만 중첩 하위 메뉴는 이 경로뿐이다. }
    LItem.DoPopup;
    if LItem.Items.Count = 0 then
      Exit;

    LSub := TPopupWindow.CreatePopup(LItem.Items, FZoom);
    FSubWindow := LSub;
    FSubIndex := AIndex;
    { 서브메뉴를 아이템 상단보다 약간 위에 배치 — 마우스가 대각선으로
      이동할 때 서브메뉴 영역 밖으로 벗어나는 것을 방지 }
    LPt := ClientToScreen(Point(LItem.Bounds.Right, LItem.Bounds.Top - 6));
    LSub.FBeside := True;
    LSub.FBesideLeft := ClientToScreen(Point(LItem.Bounds.Left, 0)).X;
    LSub.ShowAt(LPt.X, LPt.Y);
  finally
    FOpeningSubmenu := False;
    { ShowAt 종료 후 정리 — 다른 경로(CloseSubmenu/CloseAllBarPopups)가
      이미 자식을 해제했을 수 있으므로 FSubWindow 와 LSub 를 비교해
      이중 해제를 방지. FSubWindow == LSub 일 때만 우리가 해제 책임. }
    if (FSubWindow <> nil) and (FSubWindow = LSub) then
    begin
      FSubWindow := nil;
      LSub.Free;
    end;
  end;
end;

function TPopupWindow.HasOpenSubmenu: Boolean;
begin
  Result := (FSubWindow <> nil) and not FSubWindow.FClosing;
end;

procedure TPopupWindow.AskSubmenu(AIndex: Integer; ADelay: Cardinal);
begin
  FSubmenuDue := 0;
  var LHasOne := (AIndex >= 0) and FItems[AIndex].HasChildren and FItems[AIndex].Enabled;
  if HasOpenSubmenu and (AIndex = FSubIndex) or not (HasOpenSubmenu or LHasOne) then
    Exit;
  FPendingSubmenuIndex := if LHasOne then AIndex else -1;
  FSubmenuDue := GetTickCount64 + ADelay;
end;

procedure TPopupWindow.KeepTheWayHere;
begin
  if GActivePopups <> nil then
    for var I := 0 to GActivePopups.IndexOf(Self) - 1 do
    begin
      var LAbove := GActivePopups[I];
      LAbove.FSubmenuDue := 0;
      if LAbove.HasOpenSubmenu and (LAbove.FHotIndex <> LAbove.FSubIndex) then
      begin
        LAbove.SetHotIndex(LAbove.FSubIndex);
        LAbove.Invalidate;
      end;
    end;
end;

procedure TPopupWindow.CloseWhenDueAbove;
begin
  if GActivePopups = nil then
    Exit;
  for var I := 0 to GActivePopups.IndexOf(Self) - 1 do
  begin
    var LAbove := GActivePopups[I];
    if (LAbove.FSubmenuDue <> 0) and (GetTickCount64 >= LAbove.FSubmenuDue) then
    begin
      { its own loop, next, opens what waits }
      LAbove.CloseSubmenu;
      Exit;
    end;
  end;
end;

procedure TPopupWindow.MouseIsGone;
begin
  if (FHotIndex < 0) and (FSubmenuDue = 0) then
    Exit;
  SetHotIndex(-1);
  AskSubmenu(-1, 0);
  Invalidate;
end;

procedure TPopupWindow.CloseSubmenu;
begin
  var LSub := FSubWindow;
  if LSub = nil then
    Exit;

  if FOpeningSubmenu then
  begin
    { OpenSubmenu 가 ShowAt 의 중첩 메시지 루프 중. 자식의 ShowAt 가
      콜 스택에 살아있으므로 즉시 Free 하면 dangling Self 로 다음 iteration 에서
      AV. 신호만 보내고 OpenSubmenu 의 finally 가 LSub.Free 를 처리. }
    try
      LSub.ClosePopup;
    except
      { ClosePopup 예외도 무시 — 어차피 finally 에서 Free }
    end;
    Exit;
  end;

  { OpenSubmenu 진행 중이 아닐 때만 즉시 Free (예: Destroy / CloseAllBarPopups). }
  FSubWindow := nil;
  try
    LSub.ClosePopup;
  except
    { ClosePopup 에서 예외가 나도 인스턴스는 해제 필요 }
  end;

  LSub.Free;
end;

procedure TPopupWindow.Paint;
var
  LItem: TMenuItem;
begin

  if FD2D = nil then
    FD2D := TD2DCanvas.Create;
    { 주의: 재는 배율과 그리는 배율을 맞춘다 — 갈리면 상자가 글자보다 작게 잡힌다.
      줌은 치수에만 준다(글꼴은 Font.Size 를 이미 줌만큼 키워 두었다). }
    FD2D.PPI := CurrentPPI;
    FD2D.Zoom := FZoom;

  if (FD2D <> nil) and FD2D.BeginDraw(Canvas, ClientRect) then
  begin
    try
      FD2D.SetFont(Font.Name, Font.Size);

      TBarRenderer.DrawMenuBg(FD2D, ClientRect);

      DrawToolbarStrip;

      { 스크롤 영역 클리핑 — 주의: 툴바 줄 아래부터다. 2 로 두면 스크롤된 항목이 툴바를 덮는다. }
      var LClipTop := 2 + ToolbarHeight;
      var LClipBottom := ClientHeight - 2;
      if FNeedScroll and (FScrollOffset > 0) then
        LClipTop := LClipTop + Sc(CScrollArrowH);

      if FNeedScroll and (FScrollOffset < FTotalHeight - Height) then
        LClipBottom := ClientHeight - 2 - Sc(CScrollArrowH);

      FD2D.PushClip(Rect(0, LClipTop, ClientWidth, LClipBottom));

      { 항목 아이콘색 — 상태별로 루프 밖에서 1회씩만 해석해 재사용(DrawToolbarStrip 과 동일 이유). }
      var LItemNormalStyle := TStyleManager.Instance.Resolve(TPopupWindow, '', ssNormal, nil, 0, 'item');
      var LItemDisabledStyle := TStyleManager.Instance.Resolve(TPopupWindow, '', ssDisabled, nil, 0, 'item');

      for var I := 0 to FItems.Count - 1 do
      begin
        LItem := FItems[I];
        if not LItem.Visible then
          Continue;

        { 뷰포트 밖이면 스킵 }
        if (LItem.Bounds.Bottom <= LClipTop) or (LItem.Bounds.Top >= LClipBottom) then
          Continue;

        if not LItem.Enabled then
          LItem.State := [bisDisabled]
        else
        if I = FHotIndex then
          LItem.State := [bisHot]
        else
          LItem.State := [];

        if LItem.Default then
        begin
          LItem.State := LItem.State + [bisDefault];
        end;

        if LItem.Checked then
        begin
          LItem.State := LItem.State + [bisChecked];

          { GroupIndex 가 있으면 라디오 표기(가운데 점) — 윈도우 메뉴의 통상 동작. }
          if LItem.GroupIndex > 0 then
          begin
            LItem.State := LItem.State + [bisRadio];
          end;
        end;

        if LItem.OwnerDrawn then
        begin
          LItem.DrawOwn(FD2D, Font, Rect(0, LClipTop, ClientWidth, LClipBottom), Theme('tab.bar'), I = FHotIndex);
          if LItem.HasChildren then
          begin
            FD2D.DrawArrow(LItem.Bounds.Right - Sc(10), LItem.Bounds.CenterPoint.Y, adRight, Theme('text.secondary'), Sc(5));
          end;
          Continue;
        end;

        if LItem.IsControl then
        begin
          { 자식 컨트롤이 스스로 그린다 — 캡션·단축키·거터를 그리면 그 위에 겹친다. }
          Continue;
        end;

        TBarRenderer.DrawMenuItem(FD2D, LItem.Bounds, LItem.State,
          LItem.Caption, LItem.Shortcut,
          LItem.HasChildren, LItem.IsSeparator, FColumns[ColumnOf(I)].ShortcutWidth, CurrentPPI,
          { the item under the mouse is lit at once, as in Windows' menus: a transition began again at every item, so
            none was fully lit while the mouse moved }
          if I = FHotIndex then 1 else 0, LItem.SubCaption);

        { SVG 아이콘 / 색 견본 (D2D 세션 내부)
          주의: 체크된 항목은 그리지 않는다 — 같은 거터에 체크마크/라디오 점이 이미
            그려져 겹친다. 리뷰 "토글은 아이콘 대신 체크마크"가 이 지점이다. }
        var LHasPicture := not LItem.IsSeparator and not LItem.Checked and LItem.HasPicture;
        if not LItem.IsSeparator and not LItem.Checked and
          (LHasPicture or (LItem.Color <> clNone)) then
        begin
          var LIconSize := Sc(14);
          var LIconX := LItem.Bounds.Left + Sc(MenuMetrics.ExtraPadding) + (Sc(CBarMenuGutterWidth) - LIconSize) div 2;
          var LIconY := LItem.Bounds.Top + (LItem.Bounds.Height - LIconSize) div 2;
          var LIconColor: TColor;
          var LIconAlpha: Single := 1.0;
          if bisDisabled in LItem.State then
          begin
            ResolveStyleColor(LItemDisabledStyle.Fg, Theme('text.secondary'), LIconColor);
            LIconAlpha := SVG_DISABLED_ALPHA;
          end
          else
            ResolveStyleColor(LItemNormalStyle.Fg, Theme('text'), LIconColor);

          { 항목 색이 지정돼 있으면 테마 색 대신 그것으로 그린다. }
          if LItem.Color <> clNone then
          begin
            LIconColor := LItem.Color;
          end;

          if LHasPicture then
          begin
            { ImageIndex(메뉴의 Images) → IconName → Bitmap 순 }
            LItem.DrawPicture(FD2D, LIconX, LIconY, LIconSize, LIconColor, LIconAlpha);
          end
          else
          begin
            { 아이콘 없이 색만 있으면 아이콘 자리를 색 견본으로 채운다. 주의: 테두리를 함께 둘러
              배경과 같은 색(흰색·검정)이어도 견본이 사라지지 않게 한다. }
            var LSwatch := Rect(LIconX, LIconY, LIconX + LIconSize, LIconY + LIconSize);
            FD2D.FillRoundRect(LSwatch, Sc(2), LIconColor, LIconAlpha);
            FD2D.DrawRect(LSwatch, Theme('border'), LIconAlpha);
          end;
        end;
      end;

      for var LColumn in FColumns do
        if LColumn.Line then
          FD2D.DrawVLine(LColumn.Left - Sc(CBarPopupSepH) div 2 - 1, LClipTop + Sc(CBarPopupPadV),
            LClipBottom - Sc(CBarPopupPadV), Theme('border'));

      FD2D.PopClip;

      { 스크롤 화살표 — 위/아래 최대 2회만 그려지므로 루프가 아니다. 1회 해석 후 재사용. }
      if FNeedScroll then
      begin
        var LArrCX := ClientWidth div 2;
        var LScrollStyle := TStyleManager.Instance.Resolve(TPopupWindow, '', ssNormal, nil, 0, 'scrollbar');
        var LScrollBg: TColor;
        ResolveStyleColor(LScrollStyle.Bg, Theme('bg'), LScrollBg);
        var LScrollFg: TColor;
        ResolveStyleColor(LScrollStyle.Fg, Theme('text.secondary'), LScrollFg);

        if FScrollOffset > 0 then
        begin
          FD2D.FillRect(Rect(0, 0, ClientWidth, 2 + Sc(CScrollArrowH)), LScrollBg);
          FD2D.DrawArrow(LArrCX, 2 + Sc(CScrollArrowH) div 2, adUp,
            LScrollFg, MulDiv(5, CurrentPPI, 96));
        end;

        if FScrollOffset < FTotalHeight - Height then
        begin
          FD2D.FillRect(Rect(0, ClientHeight - 2 - Sc(CScrollArrowH), ClientWidth, ClientHeight), LScrollBg);
          FD2D.DrawArrow(LArrCX, ClientHeight - 2 - Sc(CScrollArrowH) div 2, adDown,
            LScrollFg, MulDiv(5, CurrentPPI, 96));
        end;
      end;
    finally
      FD2D.EndDraw;
    end;
  end;
end;

{ How long the mouse is on an item before its submenu opens and the open one closes: Windows' own time, for its menus }
function SubmenuDelay: Cardinal;
const
  USUAL_MILLISECONDS = 400;
begin
  var LSystem: DWORD := 0;
  Result := if SystemParametersInfo(SPI_GETMENUSHOWDELAY, 0, @LSystem, 0) then LSystem else USUAL_MILLISECONDS;
end;

procedure TPopupWindow.MouseMove(AShift: TShiftState; AX, AY: Integer);
var
  LNewHot: Integer;
begin
  inherited;

  { only a mouse that really moved chooses: GMenuMouseAnchor }
  if not GMenuMoved then
    Exit;

  KeepTheWayHere;

  { to hear when it leaves (MouseIsGone) }
  if GMenuMovedByHand and not ShownInside then
  begin
    var LLeave: TTrackMouseEvent;
    LLeave.cbSize := SizeOf(LLeave);
    LLeave.dwFlags := TME_LEAVE;
    LLeave.hwndTrack := Handle;
    LLeave.dwHoverTime := 0;
    TrackMouseEvent(LLeave);
  end;

  { 툴바 줄 호버 — 메뉴 항목 hover 와 배타적이다. 둘 다 켜지면 두 곳이 동시에 밝아진다. }
  var LNewToolHot := FindToolItemAt(AX, AY);
  if LNewToolHot <> FToolHotIndex then
  begin
    FToolHotIndex := LNewToolHot;
    Invalidate;

    { 주의: WM_MOUSELEAVE 는 요청해야 온다 — 요청하지 않으면 마우스가 창을 벗어나도 메시지가
      없어 마지막 버튼이 밝은 채로 남는다. 호버가 켜지는 순간에만 건다. }
    if LNewToolHot >= 0 then
    begin
      var LTrack: TTrackMouseEvent;
      LTrack.cbSize := SizeOf(LTrack);
      LTrack.dwFlags := TME_LEAVE;
      LTrack.hwndTrack := Handle;
      LTrack.dwHoverTime := 0;
      TrackMouseEvent(LTrack);
    end;
  end;

  if LNewToolHot >= 0 then
  begin
    if FHotIndex <> -1 then
    begin
      SetHotIndex(-1);
      AskSubmenu(-1, SubmenuDelay);
      Invalidate;
    end;

    Exit;
  end;

  { 스크롤 화살표 영역 호버 → 자동 스크롤 타이머 }
  if FNeedScroll then
  begin
    if (AY < 2 + Sc(CScrollArrowH)) and (FScrollOffset > 0) then
    begin
      if FScrollTimer <> 2 then
      begin
        if FScrollTimer <> 0 then
          KillTimer(MessageHandle, FScrollTimer);

        FScrollTimer := SetTimer(MessageHandle, 2, 50, nil);
      end;
      Exit;
    end
    else
    if (AY > ClientHeight - 2 - Sc(CScrollArrowH)) and (FScrollOffset < FTotalHeight - Height) then
    begin
      if FScrollTimer <> 3 then
      begin
        if FScrollTimer <> 0 then
          KillTimer(MessageHandle, FScrollTimer);

        FScrollTimer := SetTimer(MessageHandle, 3, 50, nil);
      end;
      Exit;
    end
    else
    if FScrollTimer <> 0 then
    begin
      KillTimer(MessageHandle, FScrollTimer);
      FScrollTimer := 0;
    end;
  end;

  LNewHot := FindItemAt(AX, AY);

  { 주의: 설명은 걸러내기 <b>전</b>의 줄에서 뽑는다 — 아래에서 비활성·구분선을 -1 로 만드는 것은
    <b>강조</b> 규칙이지 설명 규칙이 아니다. 알리는 것은 <b>맨 끝</b>이다(아래 참조). }
  var LHintIndex := LNewHot;

  { 주의: <b>비활성 항목도 호버 대상이 아니다.</b> 눌러도 아무 일이 없는 줄에 하이라이트가
    깔리면 <b>누를 수 있다고 약속하는 셈</b>이다 — 메뉴 맨 위의 <b>제목 줄</b>(비활성
    항목으로 만드는 관용구)에서 특히 어색하다.
    주의: <c>State</c> 계산은 이미 비활성을 <c>bisDisabled</c> 로만 두지만 <b>여기서 걸러야</b>
    <c>FHotIndex</c> 를 보는 다른 로직(키보드 이동·서브메뉴 지연 열기)까지 함께 맞는다. }
  if (LNewHot >= 0) and (FItems[LNewHot].IsSeparator or FItems[LNewHot].IsControl or
     (not FItems[LNewHot].Enabled)) then
    LNewHot := -1;

  if LNewHot <> FHotIndex then
  begin
    SetHotIndex(LNewHot);
    Invalidate;
    { the open submenu stays until the delay is over: on the way to it the mouse passes other items }
    AskSubmenu(LNewHot, SubmenuDelay);
  end;

  { 주의: <b>SetHotIndex 뒤에 알린다.</b> 그것도 롱힌트를 쏘는데(키보드 이동을 위해)
    <b>걸러진</b> 인덱스를 쓴다 — 앞에서 알리면 활성 항목을 지나 비활성 항목으로
    들어가는 순간 그 -1 이 <b>덮어써서 설명이 사라진다</b>. 위에서 걸러내기 전 줄을
    LHintIndex 에 떠 두고 여기서 쏘면 두 경로가 다투지 않는다. }
  NotifyLongHint(LHintIndex);
end;

procedure TPopupWindow.MouseDown(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer);
begin
  inherited;
  if (AButton <> mbLeft) or (FindToolItemAt(AX, AY) >= 0) then
    Exit;
  { pressed, a submenu opens without the delay }
  var LIndex := FindItemAt(AX, AY);
  if (LIndex >= 0) and FItems[LIndex].HasChildren and FItems[LIndex].Enabled then
  begin
    KeepTheWayHere;
    SetHotIndex(LIndex);
    Invalidate;
    AskSubmenu(LIndex, 0);
  end;
end;

procedure TPopupWindow.MouseUp(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer);
var
  LIndex: Integer;
  LItem: TMenuItem;
  LOnClick: TMenuClickEvent;
begin
  inherited;
  if AButton = mbLeft then
  begin
    { 툴바 버튼이 먼저 — 메뉴 항목과 좌표계가 다르므로 아래 FindItemAt 으로는 잡히지 않는다. }
    var LTool := FindToolItemAt(AX, AY);
    if LTool >= 0 then
    begin
      var LToolItem := FToolItems[LTool];
      if not LToolItem.Enabled then
      begin
        Exit;
      end;

      { 메뉴 항목과 같은 규칙 — 팝업을 먼저 닫고 실행한다(모달 다이얼로그 데드락 방지). }
      var LToolClick := LToolItem.ClickHandler();

      if GActivePopups <> nil then
      begin
        CloseAllBarPopups;
      end;

      if Assigned(LToolClick) then
      begin
        LToolClick(LToolItem);
      end;

      Exit;
    end;

    LIndex := FindItemAt(AX, AY);
    if LIndex < 0 then
      Exit;

    LItem := FItems[LIndex];
    if not LItem.Enabled then
      Exit;
    if LItem.IsSeparator or LItem.IsControl then
      Exit;   { 컨트롤 자리는 자식 컨트롤이 직접 입력을 받는다 }

    if LItem.HasChildren then
    begin
      SetHotIndex(LIndex);
      AskSubmenu(LIndex, 0);
      Exit;
    end;

    { 팝업을 먼저 닫고 OnClick 실행 (모달 다이얼로그 데드락 방지) }
    LOnClick := LItem.ClickHandler();

    { 주의: <b>열어 둔 채로 실행하는 항목</b>(<c>CloseOnClick = False</c>) — 「툴바 보이기」처럼
      <b>여러 개를 연속으로 켜는</b> 체크 목록을 위한 것이다. 하나 누를 때마다 닫히면
      「보기 ▸ 툴바 ▸ 항목」을 매번 다시 열어야 한다.
      주의: <b>모달을 띄우는 항목에는 주지 말 것</b> — 팝업이 열린 채로 모달이 뜨면 이 유닛의
      추적 루프와 엉켜 교착한다. 그래서 기본은 닫는 쪽이다.
      주의: 누른 자리를 <b>다시 그린다</b> — 체크 표시가 그 자리에서 바뀌어야 먹은 줄 안다. }
    if not LItem.CloseOnClick then
    begin
      if Assigned(LOnClick) then
      begin
        LOnClick(LItem);
      end;

      Invalidate;

      Exit;
    end;

    if GActivePopups <> nil then
    begin
      CloseAllBarPopups;
    end;

    if Assigned(LOnClick) then
      LOnClick(LItem);
  end;
end;

procedure TPopupWindow.KeyDown(var AKey: Word; AShift: TShiftState);
var
  I: Integer;
  LItem: TMenuItem;
begin
  inherited;

  { the key chooses from here, until the mouse really moves }
  GMenuByMouse := False;
  FSubmenuDue := 0;

  case AKey of
  VK_ESCAPE:
    ClosePopup;
  VK_UP:
    begin
      if FHotIndex < 0 then
      begin
        // 선택 없음 → 마지막 항목으로 순환
        I := FItems.Count - 1;
        while (I >= 0) and (FItems[I].IsSeparator or not FItems[I].Visible or not FItems[I].Enabled) do
          Dec(I);
      end
      else
      begin
        I := FHotIndex - 1;
        while (I >= 0) and (FItems[I].IsSeparator or not FItems[I].Visible or not FItems[I].Enabled) do
          Dec(I);

        // 첫 항목 위로 넘어가면 마지막으로 순환
        if I < 0 then
        begin
          I := FItems.Count - 1;
          while (I >= 0) and (FItems[I].IsSeparator or not FItems[I].Visible or not FItems[I].Enabled) do
            Dec(I);
        end;
      end;

      if I >= 0 then
      begin
        SetHotIndex(I);
        if FNeedScroll and (FItems[I].Bounds.Top < Sc(CScrollArrowH)) then
          DoScroll(FItems[I].Bounds.Top - Sc(CScrollArrowH) - 2);

        Invalidate;
      end;
    end;
  VK_DOWN:
    begin
      if FHotIndex < 0 then
      begin
        // 선택 없음 → 첫 항목으로
        I := 0;
        while (I < FItems.Count) and (FItems[I].IsSeparator or not FItems[I].Visible or not FItems[I].Enabled) do
          Inc(I);
      end
      else
      begin
        I := FHotIndex + 1;
        while (I < FItems.Count) and (FItems[I].IsSeparator or not FItems[I].Visible or not FItems[I].Enabled) do
          Inc(I);

        // 마지막 항목 아래로 넘어가면 처음으로 순환
        if I >= FItems.Count then
        begin
          I := 0;
          while (I < FItems.Count) and (FItems[I].IsSeparator or not FItems[I].Visible or not FItems[I].Enabled) do
            Inc(I);
        end;
      end;

      if I < FItems.Count then
      begin
        SetHotIndex(I);
        if FNeedScroll and (FItems[I].Bounds.Bottom > ClientHeight - Sc(CScrollArrowH)) then
          DoScroll(FItems[I].Bounds.Bottom - ClientHeight + Sc(CScrollArrowH) + 2);
        Invalidate;
      end;
    end;
  VK_HOME:
    begin
      var LFirst := -1;
      for var K := 0 to FItems.Count - 1 do
      begin
        if FItems[K].Visible and FItems[K].Enabled and not FItems[K].IsSeparator then
        begin
          LFirst := K;
          Break;
        end;
      end;

      if LFirst >= 0 then
      begin
        SetHotIndex(LFirst);
        Invalidate;
      end;

      AKey := 0;
    end;
  VK_END:
    begin
      var LLast := -1;
      for var K := FItems.Count - 1 downto 0 do
      begin
        if FItems[K].Visible and FItems[K].Enabled and not FItems[K].IsSeparator then
        begin
          LLast := K;
          Break;
        end;
      end;

      if LLast >= 0 then
      begin
        SetHotIndex(LLast);
        Invalidate;
      end;

      AKey := 0;
    end;
  VK_RETURN:
    begin
      if (FHotIndex >= 0) and (FHotIndex < FItems.Count) then
      begin
        LItem := FItems[FHotIndex];
        if LItem.Enabled and not LItem.IsSeparator then
        begin
          if LItem.HasChildren then
          begin
            GMenuOpenedByKey := True;
            OpenSubmenu(FHotIndex);
          end
          else
          begin
            { 팝업을 먼저 닫고 OnClick 실행 (모달 다이얼로그 데드락 방지) }
            var LOnClick := LItem.ClickHandler();

            { 주의: <c>CloseOnClick = False</c> 는 <b>키보드로도 같아야 한다</b> — 마우스에만
              넣으면 Enter 로 켤 때만 메뉴가 닫혀, 같은 항목이 입력 방법에 따라 다르게
              동작한다(그 어긋남은 재현 조건을 물어야 알 수 있어 신고가 어렵다). }
            if not LItem.CloseOnClick then
            begin
              if Assigned(LOnClick) then
              begin
                LOnClick(LItem);
              end;

              Invalidate;
              AKey := 0;

              Exit;
            end;

            if GActivePopups <> nil then
            begin
              CloseAllBarPopups;
            end;

            if Assigned(LOnClick) then
              LOnClick(LItem);
          end;
        end;
      end;
    end;
  VK_RIGHT:
    begin
      GMenuOpenedByKey := True;
      if (FHotIndex >= 0) and FItems[FHotIndex].HasChildren then
      begin
        // 현재 항목이 서브메뉴면 깊이 진입
        OpenSubmenu(FHotIndex);
      end
      else
      if ItemBeside(FHotIndex, 1) >= 0 then
      begin
        { 여러 열로 나뉜 메뉴 — 옆 열로 }
        GMenuOpenedByKey := False;
        SetHotIndex(ItemBeside(FHotIndex, 1));
        Invalidate;
      end
      else
      if GActiveMenuBar <> nil then
      begin
        { leaf 항목: 서브/루트 어느 레벨이든 오른쪽 인접 탑 메뉴로 전환.
          마우스로 열어 서브(차일드)가 떠 있어도 ←/→ 로 탑 전환되도록 모든
          팝업을 닫고(OpenMenu 의 while 이 FNextOpenIndex 로 다음 탑을 연다). }
        GActiveMenuBar.OpenAdjacent(1);
        CloseAllBarPopups;
      end;
    end;
  VK_LEFT:
    begin
      if ItemBeside(FHotIndex, -1) >= 0 then
      begin
        SetHotIndex(ItemBeside(FHotIndex, -1));
        Invalidate;
      end
      else
      { 윈도우 표준: 하위 메뉴에서 ← 는 그 하위 메뉴를 닫고 상위 항목으로 돌아간다 — 왼쪽 탑 메뉴로
        넘어가는 것은 맨 위 팝업에서만이다. }
      if IsSubmenu then
      begin
        ClosePopup;
      end
      else
      if GActiveMenuBar <> nil then
      begin
        { 맨 위 팝업: 왼쪽 인접 탑 메뉴로 전환. }
        GMenuOpenedByKey := True;
        GActiveMenuBar.OpenAdjacent(-1);
        CloseAllBarPopups;
      end
      else
      begin
        ClosePopup;
      end;
    end;
  else
    begin
      { A–Z / 0–9: mnemonic 매칭 — 중복이면 순환, 단일이면 즉시 실행/열기 }
      var LCh := Char(UpCase(Char(AKey)));
      if CharInSet(LCh, ['A'..'Z', '0'..'9']) then
      begin
        { 1) 매칭 항목 수 집계 }
        var LMatchCount := 0;
        for var J := 0 to FItems.Count - 1 do
        begin
          if FItems[J].IsSeparator or not FItems[J].Visible or not FItems[J].Enabled then
            Continue;

          if GetCaptionAccelerator(FItems[J].Caption) = LCh then
            Inc(LMatchCount);
        end;

        if LMatchCount = 0 then
        begin
          { 아무 것도 없으면 무시 }
        end
        else
        if LMatchCount = 1 then
        begin
          { 단일 매칭 — 기존처럼 즉시 실행/열기 }
          for var J := 0 to FItems.Count - 1 do
          begin
            if FItems[J].IsSeparator or not FItems[J].Visible or not FItems[J].Enabled then
              Continue;

            if GetCaptionAccelerator(FItems[J].Caption) = LCh then
            begin
              AKey := 0;
              LItem := FItems[J];

              if LItem.HasChildren then
              begin
                SetHotIndex(J);
                Invalidate;
                GMenuOpenedByKey := True;
                OpenSubmenu(J);
              end
              else
              begin
                var LOnClick := LItem.ClickHandler();

                if GActivePopups <> nil then
                begin
                  CloseAllBarPopups;
                end;

                if Assigned(LOnClick) then
                  LOnClick(LItem);
              end;

              Break;
            end;
          end;
        end
        else
        begin
          { 2개 이상 — FHotIndex 다음부터 순환하며 다음 매칭으로 이동 }
          var LStart := FHotIndex + 1;
          var LFound := -1;

          { FHotIndex+1 ~ 끝 }
          for var J := LStart to FItems.Count - 1 do
          begin
            if FItems[J].IsSeparator or not FItems[J].Visible or not FItems[J].Enabled then
              Continue;

            if GetCaptionAccelerator(FItems[J].Caption) = LCh then
            begin
              LFound := J;
              Break;
            end;
          end;

          { 없으면 처음부터 FHotIndex 까지 순환 }
          if LFound < 0 then
          begin
            for var J := 0 to FItems.Count - 1 do
            begin
              if FItems[J].IsSeparator or not FItems[J].Visible or not FItems[J].Enabled then
                Continue;
              if GetCaptionAccelerator(FItems[J].Caption) = LCh then
              begin
                LFound := J;
                Break;
              end;
            end;
          end;

          if LFound >= 0 then
          begin
            SetHotIndex(LFound);
            Invalidate;
            AKey := 0;
          end;
        end;
      end;
    end;
  end;
end;

function TPopupWindow.DoMouseWheel(AShift: TShiftState; AWheelDelta: Integer;  AMousePos: TPoint): Boolean;
begin
  Result := True;

  if FNeedScroll then
  begin
    { 주의: <b>휠 델타를 <u>누적</u>해서 칸을 센다.</b> 작은 델타마다 한 칸씩
      움직이면 정밀 터치패드에서 <b>너무 빨리 굴러간다</b> — 손가락을 조금 움직였을
      뿐인데 메뉴가 훌쩍 지나간다. 다른 컨트롤과 같은 셈법을 쓴다. }
    DoScroll(-WheelNotches(FWheelRem, AWheelDelta) * Sc(MenuMetrics.ItemHeight));
  end;
end;

{ 주의: 마우스가 창 밖으로 나가면 툴바 호버를 끈다 — 호버는 MouseMove 에서만 갱신되므로,
  창을 벗어나면 마지막으로 지나간 버튼이 계속 밝은 채로 남는다(그 자리를 누르면 뭔가
  될 것처럼 보인다). }
procedure TPopupWindow.WMMouseLeave(var AMsg: TMessage);
begin
  inherited;

  if FToolHotIndex <> -1 then
  begin
    FToolHotIndex := -1;
    Invalidate;
  end;

  { on another menu, or on the submenu just opened over the mouse, this is not the last one any more }
  if GMenuByMouse and (GActivePopups <> nil) and (GActivePopups.Count > 0) and (GActivePopups.Last = Self) then
    MouseIsGone;
end;

function TPopupWindow.ShowInsideOpener(AX, AY: Integer): Boolean;
begin
  Result := False;
  { 메뉴는 제 창으로 뜬다(GMenusInsideWindow = False) — Windows 메뉴와 같은 동작(호버·하위 메뉴 지연 펼침·
    키보드·화면 가장자리)을 SC 가 창으로 맞춰 왔고, 오버레이로는 그것을 다시 만들어야 했다(사용자 보고:
    하위 메뉴가 저절로 안 펼쳐짐). 깜빡임은 폼의 WM_NCACTIVATE 가드가 막는다. }
  if not GMenusInsideWindow then
    Exit;
  if HandleAllocated then
    Exit;
  { 연 쪽의 창: 하위 메뉴면 부모 팝업이 그려지는 창, 메뉴 막대에서 열었으면 그 막대의 창, 그 밖(문맥 메뉴)엔
    포그라운드 폼. 주의: 포그라운드로만 고르면 무인 실행(창이 포그라운드를 돌려준다)에서 늘 제 창으로 뜬다. }
  var LOpener: Vcl.Base.Controls.TWinControl := nil;
  var LIndex := if GActivePopups <> nil then GActivePopups.IndexOf(Self) else -1;
  if LIndex > 0 then
    LOpener := GActivePopups[LIndex - 1].WindowControl
  else if GActiveMenuBar <> nil then
    LOpener := GActiveMenuBar.WindowControl
  else
    LOpener := Vcl.Base.Forms.FormOfWindow(GetForegroundWindow);
  if (LOpener = nil) or (LOpener = Self) or (LOpener.Handle = 0) then
    Exit;
  var LHost := LOpener;
  { 폼의 클라이언트 영역(화면 px) 안에 통째로 들어가야 한다 }
  var LClient: TRect;
  if not Winapi.Windows.GetClientRect(LHost.Handle, LClient) then
    Exit;
  var LOrigin := Point(0, 0);
  Winapi.Windows.ClientToScreen(LHost.Handle, LOrigin);
  LClient.Offset(LOrigin.X, LOrigin.Y);
  { 주의: 자리는 받은 값으로 본다 — 창이 없을 때 Left/Top 은 아직 그 값이 아니다.
    폼 가장자리에서 넘치면 폼 안으로 민다(모니터 보정과 같은 방식). 폼보다 크면 제 창으로. }
  if (Width > LClient.Width) or (Height > LClient.Height) then
    Exit;
  if AX + Width > LClient.Right then
    AX := LClient.Right - Width;
  if AY + Height > LClient.Bottom then
    AY := LClient.Bottom - Height;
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

function TPopupWindow.OverlayShadow: Boolean;
begin
  Result := False;
end;

function TPopupWindow.ScreenRect: TRect;
begin
  if ShownInside then
  begin
    Result.TopLeft := ClientToScreen(Point(0, 0));
    Result.BottomRight := ClientToScreen(Point(Width, Height));
  end
  else
    Winapi.Windows.GetWindowRect(Handle, Result);
end;

procedure TPopupWindow.OpenSubmenuWhenDue;
begin
  if (FSubmenuDue = 0) or (GetTickCount64 < FSubmenuDue) or FClosing then
    Exit;
  FSubmenuDue := 0;
  if (FPendingSubmenuIndex >= 0) and (FPendingSubmenuIndex = FHotIndex) then
  begin
    GMenuOpenedByKey := False;
    OpenSubmenu(FPendingSubmenuIndex);
  end;
end;

procedure TPopupWindow.WMTimer(var AMsg: TWMTimer);
begin
  if AMsg.TimerID = 2 then
  begin
    { 위로 스크롤 }
    DoScroll(-Sc(MenuMetrics.ItemHeight));
    if FScrollOffset = 0 then
    begin
      KillTimer(MessageHandle, FScrollTimer);
      FScrollTimer := 0;
    end;
  end
  else
  if AMsg.TimerID = 3 then
  begin
    { 아래로 스크롤 }
    DoScroll(Sc(MenuMetrics.ItemHeight));
    if FScrollOffset >= FTotalHeight - Height then
    begin
      KillTimer(MessageHandle, FScrollTimer);
      FScrollTimer := 0;
    end;
  end;
end;

procedure TPopupWindow.WMDpiChanged(var AMsg: TWMDpi);
begin
  inherited;

  { 주의: <b>배율이 바뀌면 치수를 <u>다시 잰다</u>.</b> VCL 은 창을 비례로 늘릴 뿐이라, 단축키 캡처럼
    배율에 비례하지 않는 폭(고정 pt 글꼴·반올림)은 옛 배율의 값으로 남는다. 창이 한 배율에서
    만들어져 다른 배율의 모니터로 옮겨지면 캡션이 단축키 캡을 덮는다(100%→125% 에서 단축키 칸이
    114px 이어야 할 자리에 92px). }
  if FClosing or (FItems = nil) then
  begin
    Exit;
  end;

  Width := CalcMenuWidth;
  FTotalHeight := CalcMenuHeight;

  var LMonitor := Screen.MonitorFromWindow(Handle);
  if Assigned(LMonitor) then
  begin
    FMaxHeight := LMonitor.WorkareaRect.Height - Sc(8);
    FNeedScroll := FTotalHeight > FMaxHeight;
    Height := System.Math.Min(FTotalHeight, FMaxHeight);

    { 넓어진 만큼 화면 밖으로 나가면 안쪽으로 되민다. }
    if Left + Width > LMonitor.WorkareaRect.Right then
    begin
      Left := System.Math.Max(LMonitor.WorkareaRect.Left, LMonitor.WorkareaRect.Right - Width);
    end;

    if Top + Height > LMonitor.WorkareaRect.Bottom then
    begin
      Top := System.Math.Max(LMonitor.WorkareaRect.Top, LMonitor.WorkareaRect.Bottom - Height);
    end;
  end
  else
  begin
    Height := FTotalHeight;
  end;

  DoLayout;
  Invalidate;
end;

procedure TPopupWindow.WMMouseActivate(var AMsg: TWMMouseActivate);
begin
  { 메뉴 항목을 눌러도 활성화하지 않는다 — 연 폼이 활성 창으로 남는다.
    주의: 얹은 컨트롤(검색 칸·콤보)을 누를 때만 활성화한다 — 글자를 받으려면 실제 포커스가 필요하다. }
  var LPt: TPoint;
  GetCursorPos(LPt);
  var LHit := WindowFromPoint(LPt);
  if (LHit <> 0) and (LHit <> Handle) and IsChild(Handle, LHit) then
    AMsg.Result := MA_ACTIVATE
  else
    AMsg.Result := MA_NOACTIVATE;
end;

procedure TPopupWindow.WMActivate(var AMsg: TWMActivate);
begin
  inherited;

  { 얹은 컨트롤을 눌러 이 창이 활성화되면 연 폼의 캡션이 비활성으로 바뀐다 — 다시 활성으로 그리게 한다
    (드롭다운이 열린 동안 주인 캡션을 유지하는 관용구) }
  if (AMsg.Active <> WA_INACTIVE) and (GetWindow(Handle, GW_OWNER) <> 0) then
    SendMessage(GetAncestor(GetWindow(Handle, GW_OWNER), GA_ROOTOWNER), WM_NCACTIVATE, 1, 0);

  if AMsg.Active = WA_INACTIVE then
  begin
    { 팝업 체인 중 어느 것이라도 서브메뉴를 여는 중이면 무시 }
    if FOpeningSubmenu then
      Exit;

    { 주의: AddControl 로 얹은 컨트롤이 자기 드롭다운(콤보 목록·달력·색 팔레트)을 여는 중이면
      무시한다. 그 창은 TPopupControl 로 뜨면서 포그라운드를 가져가고, 그러면 이 창에
      WA_INACTIVE 가 온다 — 여기서 닫아 버리면 메뉴가 사라지고 드롭다운만 남는다.
      드롭다운이 닫힐 때 TPopupControl 이 포그라운드를 이 창으로 돌려준다. }
    if HasActivePopupControl then
      Exit;

    if GActivePopups <> nil then
    begin
      for var I := 0 to GActivePopups.Count - 1 do
        if GActivePopups[I].FOpeningSubmenu then
          Exit;
    end;

    { 전체 팝업 체인 닫기 }
    CloseAllBarPopups;
  end;
end;

procedure TPopupWindow.CMSCUIAExpand(var AMsg: TMessage);
begin
  // UIAElementInvoke 가 PostMessage 로 위임한 지연 서브메뉴 오픈(메인 스레드에서 실행).
  // OpenSubmenu 의 중첩 모달 루프는 메인 스레드 소유이므로 UIA 호출 스레드와 무관하다.
  if FClosing then
  begin
    Exit;
  end;

  var LId := Integer(AMsg.WParam);
  if (LId < 0) or (LId >= FItems.Count) then
  begin
    Exit;
  end;

  { the loop opens it, in the place of another one }
  SetHotIndex(LId);
  Invalidate;
  AskSubmenu(LId, 0);
end;

{ ---- IAccessibleControl — 팝업 메뉴(urMenu). 항목은 urMenuItem 으로 노출하고 Invoke 로
  실행한다(서브메뉴는 열릴 때 그 자체가 별도 TPopupWindow=별도 Menu 로 접근 가능해지므로,
  이번 범위에서는 서브메뉴 보유 항목에 별도 ExpandCollapse 패턴을 달지 않는다). }

function TPopupWindow.UIARole: TUIARole;
begin
  Result := urMenu;
end;

function TPopupWindow.UIAName: string;
begin
  Result := Hint;
  if Result = '' then
  begin
    Result := Name;
  end;
end;

function TPopupWindow.UIAValue: string;
begin
  Result := '';
end;

function TPopupWindow.UIAPatterns: TUIAPatterns;
begin
  // 메뉴 루트 자체는 선택형 컨테이너가 아니다(항목이 Invoke 로 실행됨) — 패턴 없음.
  Result := [];
end;

function TPopupWindow.UIAEnabled: Boolean;
begin
  Result := Enabled;
end;

procedure TPopupWindow.UIAInvoke;
begin
  // 메뉴 루트는 Invoke 대상 아님(no-op).
end;

function TPopupWindow.UIAToggleState: TUIAToggle;
begin
  Result := utOff;
end;

procedure TPopupWindow.UIAToggle;
begin
  // no-op.
end;

function TPopupWindow.UIAReadOnly: Boolean;
begin
  Result := True;
end;

procedure TPopupWindow.UIASetValue(const AValue: string);
begin
  // no-op.
end;

function TPopupWindow.UIAElements: TUIAElements;
var
  LList: TList<TUIAElement>;
begin
  // 프로바이더가 메인 스레드에서 호출한다(VCL 접근 안전). 값복사 스냅샷을 반환한다.
  Result := nil;
  if FItems.Count = 0 then
  begin
    Exit;
  end;

  LList := TList<TUIAElement>.Create;
  try
    for var I := 0 to FItems.Count - 1 do
    begin
      // 구분선 및(트레일링 구분선 등으로) 숨겨진 항목은 노출하지 않는다.
      if not IsVisibleItem(I) or FItems[I].IsSeparator then
      begin
        Continue;
      end;

      var LTopLeft := ClientToScreen(FItems[I].Bounds.TopLeft);
      var LBotRight := ClientToScreen(FItems[I].Bounds.BottomRight);

      var LElement := Default(TUIAElement);
      LElement.Id := I;
      LElement.Role := urMenuItem;
      LElement.Name := UIACaptionName(FItems[I].Caption);
      LElement.Value := '';
      LElement.Bounds := TRect.Create(LTopLeft.X, LTopLeft.Y, LBotRight.X, LBotRight.Y);
      LElement.Patterns := [upInvoke];
      LElement.Row := -1;
      LElement.Col := -1;
      LElement.Selected := (I = FHotIndex);
      LElement.Enabled := FItems[I].Enabled;
      LElement.Level := -1;
      LElement.ParentId := -1;

      LList.Add(LElement);
    end;

    Result := LList.ToArray;
  finally
    LList.Free;
  end;
end;

procedure TPopupWindow.UIAElementInvoke(const AId: Integer);
begin
  if (AId < 0) or (AId >= FItems.Count) then
  begin
    Exit;
  end;

  var LItem := FItems[AId];
  if LItem.IsSeparator or not LItem.Enabled then
  begin
    Exit;
  end;

  if LItem.HasChildren then
  begin
    // 서브메뉴 보유 항목 — 마우스 클릭/Enter 와 동일하게 서브메뉴를 연다.
    // OpenSubmenu 는 ShowAt 의 중첩 모달 루프로 블로킹하므로, UIA 호출 스레드를 막지
    // 않도록 PostMessage 로 메인 스레드에 지연 위임한다(Vcl.Bar 툴바/메뉴바와 동일 패턴).
    SetHotIndex(AId);
    Invalidate;
    if HandleAllocated then
    begin
      PostMessage(Handle, CM_SCUIA_EXPAND, WPARAM(AId), 0);
    end;
    Exit;
  end;

  { 팝업을 먼저 닫고 OnClick 실행 (모달 다이얼로그 데드락 방지) — MouseUp/VK_RETURN 과 동일 경로 }
  var LOnClick := LItem.ClickHandler();

  if GActivePopups <> nil then
  begin
    CloseAllBarPopups;
  end;

  if Assigned(LOnClick) then
  begin
    LOnClick(LItem);
  end;
end;

procedure TPopupWindow.UIAElementSelect(const AId: Integer);
begin
  if (AId < 0) or (AId >= FItems.Count) then
  begin
    Exit;
  end;

  if FItems[AId].IsSeparator or not FItems[AId].Enabled then
  begin
    Exit;
  end;

  SetHotIndex(AId);
  Invalidate;
end;

procedure TPopupWindow.UIAElementExpand(const AId: Integer; AExpand: Boolean);
begin
  // ExpandCollapse 패턴 미광고(이번 범위 밖) — no-op.
end;

function TPopupWindow.UIASelected: Boolean;
begin
  Result := False;
end;

procedure TPopupWindow.UIASelectSelf;
begin
  // 선택 항목형 컨트롤 아님(no-op).
end;

procedure TPopupWindow.UIAElementToggle(const AId: Integer);
begin
  // 토글 가능한 항목 없음(no-op).
end;

function TPopupWindow.UIARange: TUIARange;
begin
  Result := Default(TUIARange);
end;

procedure TPopupWindow.UIARangeSetValue(const AValue: Double);
begin
  // RangeValue 패턴 미지원(no-op).
end;

function TPopupWindow.UIAExpanded: Boolean;
begin
  Result := False;
end;

procedure TPopupWindow.UIAExpandSelf(const AExpand: Boolean);
begin
  // no-op.
end;

{$ENDREGION}

function MenuOrDropDownOpen: Boolean;
begin
  Result := HasActivePopup or HasActivePopupControl;
end;

initialization
  GActivePopups := nil;
  GPopupTrackFunc := nil;
  { 플랫폼 폼(Vcl.Base.Forms)도 메뉴·드롭다운이 열린 동안 활성 모양을 유지(TForm 의 WMNCActivate 와 같은 가드) }
  RegisterPopupOpenQuery(MenuOrDropDownOpen);

finalization
  FreeAndNil(GActivePopups);

end.
