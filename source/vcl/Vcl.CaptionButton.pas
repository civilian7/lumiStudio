/// <summary>
///   Custom button control for caption bars. Used for minimize/maximize/close/theme and more.
/// </summary>
unit Vcl.CaptionButton;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.Types,
  System.UITypes,
  System.Async,
  Vcl.WinControls,
  Vcl.WinForms,
  Winapi.D2D1,      // ID2D1Bitmap: app icon cache
  Winapi.Messages,
  Winapi.Windows,
  Vcl.AnimTypes,
  Vcl.Controls,
  Vcl.Direct2D,
  System.Lang,
  Vcl.Themes,
  Vcl.Svg,
  Vcl.UIAProvider,
  Vcl.Color;
{$ENDREGION}

type
  /// <summary>
  ///   Caption button kind
  /// </summary>
  TCaptionBarButtonKind = (
    cbkMinimize,   /// Minimize
    cbkMaximize,   /// Maximize/restore
    cbkClose,      /// Close
    cbkTheme,      /// Theme toggle
    cbkMenu,       /// Hamburger menu
    cbkAppIcon,    /// Program icon (SVG)
    cbkCustom      /// User defined
  );

  /// <summary>
  ///   Step that shows the system menu and receives the chosen command. By default <c>TrackPopupMenu</c> (it does not
  ///   return until the menu closes).
  /// </summary>
  /// <param name="AWindow">Owner window of the menu.</param>
  /// <param name="AMenu">System menu of the window. Items are already enabled or disabled per window state.</param>
  /// <param name="AScreenPos">Top left of the menu, in screen coordinates.</param>
  /// <returns>Chosen command (<c>SC_CLOSE</c> and so on). 0 if none was chosen.</returns>
  TSystemMenuPopupFunc = reference to function(AWindow: HWND; AMenu: HMENU; const AScreenPos: TPoint): Cardinal;

  /// <summary>
  ///   Caption bar button. Supports SVG icons or custom drawing.
  /// </summary>
  /// <remarks>
  ///   The app icon button (<c>cbkAppIcon</c>) behaves like the Windows window icon: pressing it (UIA Invoke too)
  ///   opens the window's system menu below the button, and pressing twice closes the window
  ///   (<c>WM_SYSCOMMAND SC_CLOSE</c>; <c>OnCloseQuery</c> runs).
  ///   Closing happens on the second press, as in Windows (not on release). That press does not open a menu; if the
  ///   menu of the first press has not appeared yet it is discarded, and if it is up it is closed.
  ///   If <c>OnAction</c> or <c>OnClick</c> is given, that replaces it.
  /// </remarks>
  TCaptionBarButton = class(TCustomControl, IAccessibleControl)
  private
    { The system menu is shown deferred, after the press. If the button is freed in the meantime, it is skipped. }
    FAlive: IAliveToken;
    { App icon: time and place of the previous press (double press detection) }
    FLastDownTick: Cardinal;
    FLastDownPos: TPoint;
    { App icon: when the system menu closed. If it is the very press that closed the menu, it is not shown again. }
    FMenuClosedTick: Cardinal;
    { App icon: this press does not show the menu (second press, press that closed the menu). MouseDown decides it for
  each press. }
    FSwallowClick: Boolean;
    { App icon: the Click of the press being released now does not show the menu. It is set only inside MouseButtonUp.
      Warning: Click comes after MouseUp has finished (MouseButtonUp). If FSwallowClick were lowered in MouseUp,
      Click would always see it off: the second press and the press that closed the menu showed the menu again. }
    FClickSwallowed: Boolean;
    { App icon: sequence number of the deferred menu showing. If there is a later press that went to closing or a newer
  request, the old one is skipped. }
    FMenuRequest: Cardinal;
    { App icon: the system menu is up (inside the menu's modal loop). }
    FMenuShowing: Boolean;
    { App icon: close the window when the open menu closes (a second press that came while the menu was up). }
    FCloseAfterMenu: Boolean;
    FAppIconBmp: ID2D1Bitmap;
    FAppIconHandle: HICON;
    FAppIconSize: Integer;
    FDragging: Boolean;
    FDropdown: Boolean;
    FHover: Boolean;
    FInactive: Boolean;
    FKind: TCaptionBarButtonKind;
    { Hint given by the kind (the last value SyncKindHint put). If Hint differs from it, the app changed it and it is not
  touched. }
    FKindHint: string;
    FLastDeviceGen: Cardinal;
    FMouseDownPos: TPoint;
    FPressed: Boolean;
    FSvgIcon: string;

    FOnAction: TProc;
    procedure CMTextChanged(var AMsg: TMessage); message CM_TEXTCHANGED;

    /// <summary>Draws the form/application icon. False if there is no icon or conversion fails.</summary>
    function  DrawAppIcon: Boolean;
    function  FindParentForm: TWinForm;
    function  GetCloseHoverColor: TColor;
    function  GetEffectiveIcon: string;
    function  GetHoverColor: TColor;
    function  GetIconColor: TColor;
    /// <summary>Name decided by the kind (Minimize, Close and so on) in the current language. An empty string if the
/// kind decides no name (<c>cbkCustom</c>).</summary>
    function  KindName: string;
    /// <summary>Whether the app icon button handles the window's system menu: when the app gave no
/// <c>OnAction</c> or <c>OnClick</c>.</summary>
    function  OpensSystemMenu: Boolean;
    /// <summary>
    ///   On a double press of the app icon: asks the form to close (<c>WM_SYSCOMMAND SC_CLOSE</c>). A deferred menu
    ///   is discarded, and an open menu is closed before asking. A form without a system menu (no
    ///   <c>biSystemMenu</c>) is not asked.
    /// </summary>
    procedure RequestFormClose;
    /// <summary>Shows the window's system menu below the button at the left. It appears after the current mouse or UIA
/// call is done.</summary>
    procedure PostSystemMenu;
    procedure SetKind(AValue: TCaptionBarButtonKind);
    /// <summary>Fits the hint given by the kind to the current state (Maximize ↔ Restore) and language. A hint the app
/// changed is left alone.</summary>
    procedure SyncKindHint;
    procedure SetSvgIcon(const AValue: string);
  protected
    procedure CMMouseEnter(var AMessage: TMessage); message CM_MOUSEENTER;
    procedure CMMouseLeave(var AMessage: TMessage); message CM_MOUSELEAVE;
    procedure Click; override;
    function  TakesDoubleClick: Boolean; override;
    procedure MouseButtonUp(AButton: TMouseButton; X, Y: Single; AShift: TShiftState); override;
    procedure MouseDown(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer); override;
    procedure MouseMove(AShift: TShiftState; AX, AY: Integer); override;
    procedure MouseUp(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer); override;
    procedure DoPaintD2D(ACanvas: TD2DCanvas); override;

    // IAccessibleControl: exposes form caption buttons (minimize/maximize/close/custom) as UIA Button + Invoke.
    // The name is the per-kind hint (Minimize/Maximize/Close and so on) or the caption. Each button is a control with
    // its own HWND, so it is exposed automatically as a separate element in the caption bar tree.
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
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;

    /// <summary>
    ///   Where the icon (glyphs such as minimize, maximize and close) is drawn, in coordinates inside the button. It
    ///   is placed at the center of the button.
    /// </summary>
    /// <remarks>
    ///   Warning: its size does not grow with the button height: it is fixed at the size for the default caption bar
    ///   height (34) (17 at 96 DPI, growing with the display scale), and raising the caption bar
    ///   (<c>CaptionBarHeight = 48</c>) enlarges only the button area. When the button is lower than the default
    ///   (the caption of an MDI child window), it shrinks to half the height.
    /// </remarks>
    function GlyphRect: TRect;

    /// <summary>
    ///   Button caption. When set, the text is rendered.
    /// </summary>
    property Caption;
    /// <summary>
    ///   If True, shows a drop-down arrow on the right.
    /// </summary>
    property Dropdown: Boolean read FDropdown write FDropdown;
    /// <summary>
    ///   Inactive state. If True the icon is shown faded.
    /// </summary>
    property Inactive: Boolean read FInactive write FInactive;
    /// <summary>
    ///   Button kind. The built-in icon and hover color are decided automatically.
    /// </summary>
    property Kind: TCaptionBarButtonKind read FKind write SetKind;
    /// <summary>
    ///   SVG icon registry name. If empty, built-in drawing is used.
    /// </summary>
    property SvgIcon: string read FSvgIcon write SetSvgIcon;

    /// <summary>
    ///   Closure-based click handler. It takes precedence over OnClick.
    /// </summary>
    property OnAction: TProc read FOnAction write FOnAction;
    property OnClick;
  end;

/// <summary>
///   Shows the form's system menu (restore, move, size, minimize, maximize, close) at a place on screen and sends the
///   chosen command to the form's window as <c>WM_SYSCOMMAND</c>. Used by the caption bar app icon and by right
///   clicking the caption bar.
/// </summary>
/// <remarks>
///   Items are fitted to window state and style before showing: a maximized window has only restore, a normal window
///   only maximize, and minimize/maximize not in <c>BorderIcons</c> and size on a non-resizable window are disabled.
///   Close stays disabled if the app disabled it.
///   Nothing happens for a form without <c>biSystemMenu</c> in <c>BorderIcons</c>, a form with no window yet, an
///   invisible (closed) form or a form being freed.
///   Warning: it does not return until the menu closes.
/// </remarks>
/// <param name="AForm">Form.</param>
/// <param name="AScreenPos">Top left of the menu, in screen coordinates.</param>
procedure PopupFormSystemMenu(AForm: TCustomWinForm; const AScreenPos: TPoint);

var
  /// <summary>
  ///   Replaces the step in which <see cref="PopupFormSystemMenu"/> shows the menu. When empty (default),
  ///   <c>TrackPopupMenu</c>. Tests use it to check item states and choose a command without being trapped in the
  ///   menu's modal loop.
  /// </summary>
  SystemMenuPopupHook: TSystemMenuPopupFunc;

implementation

uses
  System.Math,
  Vcl.ButtonRender,   { DrawDropChevronAt — 드롭다운 꺾쇠 공용 글리프 }
  Vcl.Style;

const
  CLR_CLOSE_HOVER      = $2311E8;
  CLR_CLOSE_HOVER_TEXT = $FFFFFF;
  CLR_BTN_HOVER_DARK   = $3E3E3E;
  CLR_BTN_HOVER_LIGHT  = $D8D8D8;

  { 글리프 크기의 기준 — 기본 캡션바 높이(96 DPI, Vcl.Forms 의 CAPTION_BAR_H_DEFAULT 와 같다). 글리프는 그 절반이고
    캡션바를 높여도 이보다 커지지 않는다. }
  GLYPH_BAR_H_96 = 34;
  GLYPH_SIZE_MIN = 10;

  { 메뉴 밖을 눌러 메뉴가 닫히면 그 누름은 곧바로 아래 창에 다시 온다 — 이 시간 안에 온 누름은 메뉴를 닫은 누름이다. }
  MENU_DISMISS_MS = 200;

{ 주의: 창 스타일의 WS_SYSMENU 로 보지 않는다 — frameless 폼과 대화상자는 BorderIcons 와 무관하게 그 스타일을 붙인다
  (Vcl.Forms 의 CreateParams). 폼이 정한 값을 본다. }
function FormHasSystemMenu(AForm: TCustomWinForm): Boolean;
begin
  Result := (AForm <> nil) and AForm.HandleAllocated and (biSystemMenu in AForm.BorderIcons);
end;

procedure PopupFormSystemMenu(AForm: TCustomWinForm; const AScreenPos: TPoint);
begin
  if not FormHasSystemMenu(AForm) then
  begin
    Exit;
  end;

  var LWindow := AForm.Handle;

  { 주의: 메뉴는 미뤄서 뜬다(PostAlive) — 그 사이에 폼이 닫혔을 수 있다. 주 폼은 닫히면 숨고 WM_QUIT 를 보내는데,
    숨은 창에 메뉴를 띄우면 창 없이 메뉴만 남고 메뉴의 모달 루프가 프로그램 종료를 붙잡는다. }
  if (csDestroying in AForm.ComponentState) or not IsWindowVisible(LWindow) then
  begin
    Exit;
  end;

  var LStyle := NativeUInt(GetWindowLongPtr(LWindow, GWL_STYLE));

  var LMenu := GetSystemMenu(LWindow, False);
  if LMenu = 0 then
  begin
    Exit;
  end;

  var LZoomed := IsZoomed(LWindow);
  var LIconic := IsIconic(LWindow);

  var LEnable :=
    procedure(ACommand: Cardinal; AEnabled: Boolean)
    begin
      if AEnabled then
      begin
        EnableMenuItem(LMenu, ACommand, MF_BYCOMMAND or MF_ENABLED);
      end
      else
      begin
        EnableMenuItem(LMenu, ACommand, MF_BYCOMMAND or MF_GRAYED);
      end;
    end;

  { 주의: 창의 제 캡션에서 뜰 때는 Windows 가 맞춰 주지만(WM_INITMENU 의 기본 처리), 직접 띄우는 메뉴는 마지막에 맞춘
    상태 그대로다 — 최대화한 창에서 「최대화」가 켜져 있고 「복원」이 꺼져 있었다. }
  LEnable(SC_RESTORE, LZoomed or LIconic);
  LEnable(SC_MOVE, not LZoomed);
  LEnable(SC_SIZE, (LStyle and WS_THICKFRAME <> 0) and not LZoomed and not LIconic);
  LEnable(SC_MINIMIZE, (LStyle and WS_MINIMIZEBOX <> 0) and not LIconic);
  LEnable(SC_MAXIMIZE, (LStyle and WS_MAXIMIZEBOX <> 0) and not LZoomed);
  SetMenuDefaultItem(LMenu, SC_CLOSE, 0);

  var LCommand: Cardinal;
  if Assigned(SystemMenuPopupHook) then
  begin
    LCommand := SystemMenuPopupHook(LWindow, LMenu, AScreenPos);
  end
  else
  begin
    { 주인 창이 앞에 있어야 메뉴 밖을 눌렀을 때 닫힌다(다른 프로그램의 UIA Invoke 로 띄운 때). }
    SetForegroundWindow(LWindow);
    LCommand := Cardinal(TrackPopupMenu(LMenu, TPM_RETURNCMD or TPM_RIGHTBUTTON, AScreenPos.X, AScreenPos.Y, 0,
      LWindow, nil));
  end;

  if LCommand <> 0 then
  begin
    PostMessage(LWindow, WM_SYSCOMMAND, LCommand, 0);
  end;
end;

{$REGION 'TCaptionBarButton'}

procedure TCaptionBarButton.CMTextChanged(var AMsg: TMessage);
begin
  inherited;

  { 글자가 곧 폭이다 — 다시 그린다. }
  Invalidate;
end;

constructor TCaptionBarButton.Create(AOwner: TComponent);
begin
  inherited;

  FKind := cbkCustom;
  FHover := False;
  FPressed := False;
  FSvgIcon := '';
  GiveColor(Theme('caption.bg'));
  ShowHint := True;
  Width := 46;
  Height := 30;
  FAlive := TAsync.NewAliveToken;
end;

destructor TCaptionBarButton.Destroy;
begin
  FAlive.Alive := False;

  inherited;
end;

procedure TCaptionBarButton.Click;
begin
  if Assigned(FOnAction) then
    FOnAction
  else
  if OpensSystemMenu then
  begin
    { 두 번 누르기의 두 번째 누름과 떠 있던 메뉴를 닫은 누름은 메뉴를 다시 띄우지 않는다(MouseDown·MouseButtonUp).
      마우스가 아닌 Click(UIA Invoke)은 늘 띄운다. }
    if not FClickSwallowed then
    begin
      PostSystemMenu;
    end;
  end
  else
    inherited;
end;

function TCaptionBarButton.OpensSystemMenu: Boolean;
begin
  Result := (FKind = cbkAppIcon) and not Assigned(FOnAction) and not Assigned(OnClick);
end;

procedure TCaptionBarButton.PostSystemMenu;
begin
  { 주의: Click 은 MouseUp(또는 UIA Invoke) 처리 중에 온다 — 여기서 바로 띄우면 메뉴의 모달 루프가 그 처리를 붙잡는다
    (UIA 클라이언트는 메뉴가 닫힐 때까지 Invoke 에서 돌아오지 못한다). 처리가 끝난 뒤로 미룬다. }
  Inc(FMenuRequest);
  var LRequest := FMenuRequest;
  var LAlive := FAlive;

  TAsync.PostAlive(FAlive,
    procedure
    begin
      { 미뤄 둔 사이에 사정이 바뀌었다 — 두 번째 누름이 닫기로 갔거나(RequestFormClose) 더 새 요청이 있다.
        떠 있는 메뉴 위에 또 띄우지도 않는다. }
      if (LRequest <> FMenuRequest) or FMenuShowing then
      begin
        Exit;
      end;

      var LForm := FindParentForm;
      if LForm = nil then
      begin
        Exit;
      end;

      var LBelow := ClientToScreen(Point(0, Height));

      FMenuShowing := True;
      try
        PopupFormSystemMenu(LForm, LBelow);
      finally
        { 주의: 메뉴가 떠 있는 동안 버튼이 해제될 수 있다(고른 명령·다른 메시지가 폼을 없앤 때) — 그 뒤로는 제 필드를
          만지지 않는다. }
        if LAlive.Alive then
        begin
          FMenuShowing := False;
        end;
      end;

      if not LAlive.Alive then
      begin
        Exit;
      end;

      { 0 은 「닫힌 적 없음」이다 }
      FMenuClosedTick := GetTickCount;
      if FMenuClosedTick = 0 then
      begin
        FMenuClosedTick := 1;
      end;

      { 메뉴가 떠 있는 동안 온 두 번째 누름 — 메뉴가 닫힌 지금 닫기를 청한다. }
      if FCloseAfterMenu then
      begin
        FCloseAfterMenu := False;
        RequestFormClose;
      end;
    end);
end;

procedure TCaptionBarButton.RequestFormClose;
begin
  { 첫 누름이 미뤄 둔 메뉴는 버린다 — 닫기 뒤에 뜨면 닫히는 창에 메뉴가 남는다. }
  Inc(FMenuRequest);

  var LForm := FindParentForm;
  if not FormHasSystemMenu(LForm) then
  begin
    Exit;
  end;

  { 주의: 누르는 동안에는 폼의 창이 마우스를 잡고 있고(WM_LBUTTONDOWN 의 SetCapture), 마우스를 잡은 창의
    WM_SYSCOMMAND 는 DefWindowProc 가 버린다 — 누른 채로는 닫기가 가지 않았다(실제 마우스는 메시지가 처리될 때까지
    누르고 있다). 닫기는 누를 때 가므로 먼저 놓는다. }
  MouseCapture := False;

  { 메뉴의 모달 루프 안이다(창 메시지로 온 누름) — 메뉴도 마우스를 잡고 있다. 메뉴를 닫고, 닫힌 뒤에 청한다(PostSystemMenu). }
  if FMenuShowing then
  begin
    FCloseAfterMenu := True;
    SendMessage(LForm.Handle, WM_CANCELMODE, 0, 0);
    Exit;
  end;

  { 주의: 폼의 Close 를 직접 부르지 않고 시스템 명령으로 보낸다 — Alt+F4·닫기 단추와 같은 길(OnCloseQuery)이다. }
  PostMessage(LForm.Handle, WM_SYSCOMMAND, SC_CLOSE, 0);
end;

function TCaptionBarButton.TakesDoubleClick: Boolean;
begin
  Result := OpensSystemMenu;
end;

procedure TCaptionBarButton.MouseButtonUp(AButton: TMouseButton; X, Y: Single; AShift: TShiftState);
begin
  { 주의: 이번에 떼는 누름에만 건다 — 밖에서 떼어 Click 없이 끝난 누름의 표시가 다음 Click(UIA Invoke)을 삼키지 않게. }
  FClickSwallowed := FSwallowClick and (AButton = mbLeft);
  FSwallowClick := False;
  try
    inherited;
  finally
    FClickSwallowed := False;
  end;
end;

procedure TCaptionBarButton.CMMouseEnter(var AMessage: TMessage);
begin
  inherited;

  FHover := True;
  ChangeVisualState(ssHover);
  Invalidate;
end;

procedure TCaptionBarButton.CMMouseLeave(var AMessage: TMessage);
begin
  inherited;

  FHover := False;
  FPressed := False;
  ChangeVisualState(ssNormal);
  Invalidate;
end;

function TCaptionBarButton.FindParentForm: TWinForm;
begin
  var LCtrl := Self.Parent;
  while LCtrl <> nil do
  begin
    if LCtrl is TWinForm then
      Exit(TWinForm(LCtrl));
    LCtrl := LCtrl.Parent;
  end;

  Result := nil;
end;

function TCaptionBarButton.GetCloseHoverColor: TColor;
begin
  Result := CLR_CLOSE_HOVER;
end;

function TCaptionBarButton.GetEffectiveIcon: string;
var
  LForm: TWinForm;
begin
  if FSvgIcon <> '' then
    Exit(FSvgIcon);

  case FKind of
  cbkMinimize:
    Result := 'window-minimize';
  cbkClose:
    Result := 'window-close';
  cbkMenu:
    Result := 'menu';
  cbkAppIcon:
    Result := 'database';
  cbkMaximize:
    begin
      LForm := FindParentForm;
      if (LForm <> nil) and LForm.HandleAllocated and IsZoomed(LForm.Handle) then
      begin
        Result := 'window-restore';
      end
      else
      begin
        Result := 'window-maximize';
      end;
    end;
  cbkTheme:
    begin
      if IsDarkTheme then
        Result := 'theme-light'
      else
        Result := 'theme-dark';
    end;
  else
    Result := '';
  end;
end;

function TCaptionBarButton.GetHoverColor: TColor;
begin
  if FKind = cbkClose then
    Result := GetCloseHoverColor
  else
  if IsDarkTheme then
    Result := CLR_BTN_HOVER_DARK
  else
    Result := CLR_BTN_HOVER_LIGHT;
end;

function TCaptionBarButton.GetIconColor: TColor;
begin
  if FHover and (FKind = cbkClose) then
    Result := CLR_CLOSE_HOVER_TEXT
  else
  if FHover then
  begin
    if IsDarkTheme then
      Result := $FFFFFF
    else
      Result := $000000;
  end
  else
  if FInactive then
    Result := Theme('text.disabled')
  else
    Result := Theme('text');
end;

procedure TCaptionBarButton.MouseDown(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer);
begin
  inherited;

  if AButton = mbLeft then
  begin
    FPressed := True;
    FDragging := False;
    FMouseDownPos := Point(AX, AY);
    Invalidate;

    if OpensSystemMenu then
    begin
      { Windows 의 창 아이콘: 한 번 누르면 시스템 메뉴, 두 번 누르면 닫기.
        주의: 첫 누름이 띄운 메뉴가 두 번째 누름에 닫히고, 그 누름이 이리로 다시 온다 — 시간과 거리로 직접 판정한다
        (TCaptionBar.MouseDown 과 같은 방식). 두 번째 누름의 Click 은 메뉴를 다시 띄우지 않는다. }
      var LTick := GetTickCount;
      var LIsDouble := (ssDouble in AShift) or (FLastDownTick <> 0) and (LTick - FLastDownTick <= GetDoubleClickTime)
        and (Abs(AX - FLastDownPos.X) <= GetSystemMetrics(SM_CXDOUBLECLK))
        and (Abs(AY - FLastDownPos.Y) <= GetSystemMetrics(SM_CYDOUBLECLK));

      if LIsDouble then
      begin
        FLastDownTick := 0;
        FMenuClosedTick := 0;
        FSwallowClick := True;

        { 마우스를 놓으므로 떼기가 이 버튼에 오지 않을 수 있다 — 눌린 모양을 남기지 않는다. }
        FPressed := False;

        { Windows 처럼 누를 때 닫는다(창 아이콘은 두 번째 누름인 WM_NCLBUTTONDBLCLK 에서 닫힌다). }
        RequestFormClose;
      end
      else
      begin
        FLastDownTick := LTick;
        if FLastDownTick = 0 then
        begin
          FLastDownTick := 1;
        end;

        FLastDownPos := Point(AX, AY);

        { 떠 있던 메뉴를 닫은 누름이다 — 다시 띄우면 아이콘을 눌러 메뉴를 닫을 수 없다. }
        FSwallowClick := (FMenuClosedTick <> 0) and (LTick - FMenuClosedTick <= MENU_DISMISS_MS);

        { 메뉴가 아직 떠 있는데 온 누름(창 메시지로 보낸 누름 — 실제 마우스는 메뉴가 먼저 닫힌다)도 메뉴를 닫을 뿐이다. }
        if FMenuShowing then
        begin
          FSwallowClick := True;

          var LForm := FindParentForm;
          if (LForm <> nil) and LForm.HandleAllocated then
          begin
            SendMessage(LForm.Handle, WM_CANCELMODE, 0, 0);
          end;
        end;
      end;
    end;
  end;
end;

procedure TCaptionBarButton.MouseMove(AShift: TShiftState; AX, AY: Integer);
const
  DRAG_THRESHOLD = 4;
begin
  inherited;

  if FPressed and (FKind = cbkMenu) and not FDragging then
  begin
    if (Abs(AX - FMouseDownPos.X) > Sc(DRAG_THRESHOLD)) or
       (Abs(AY - FMouseDownPos.Y) > Sc(DRAG_THRESHOLD)) then
    begin
      FDragging := True;
      FPressed := False;
      Invalidate;
      var LForm := FindParentForm;
      if LForm <> nil then
      begin
        ReleaseCapture;
        LForm.Perform(WM_NCLBUTTONDOWN, HTCAPTION, 0);
      end;
    end;
  end;
end;

procedure TCaptionBarButton.MouseUp(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer);
begin
  if (AButton = mbLeft) and FPressed then
  begin
    FPressed := False;
    FDragging := False;
    Invalidate;
  end;

  inherited;
end;

procedure TCaptionBarButton.DoPaintD2D(ACanvas: TD2DCanvas);
var
  LIconX, LIconY: Integer;
  LIconName: string;
begin
  { 상태 산정 — 호버 > 일반 }
  var LState := ssNormal;
  if FHover and (FKind <> cbkAppIcon) then
  begin
    LState := ssHover;
  end;

  var LStyle := ResolvedStyle(LState);

  { 그림이 바뀌는 때(최대화 ↔ 복원, 언어 전환 뒤 다시 그리기)에 풍선 도움말도 맞춘다. }
  SyncKindHint;

  { 배경 box — 미지정 시 기존 Color 폴백 = 회귀 0 }
  var LBgCol: TColor;
  if ResolveStyleColor(LStyle.Bg, PlainColor, LBgCol) then
  begin
    D2D.Clear(LBgCol);
  end;

  { hover 오버레이 — 주의: 세기를 전환 진행률로 흐르게 한다. 값을 단계로 두면 뚝 나타났다
    사라져 전환이 반쯤만 된 느낌이 난다. }
  var LHoverAlpha: Single := 0;
  if FHover and (FKind <> cbkAppIcon) then
  begin
    LHoverAlpha := 0.5;
  end;

  if StateBlend < 1 then
  begin
    var LPrevAlpha: Single := 0;
    if (PrevVisualState = ssHover) and (FKind <> cbkAppIcon) then
    begin
      LPrevAlpha := 0.5;
    end;

    LHoverAlpha := LerpSingle(LPrevAlpha, LHoverAlpha, StateBlend);
  end;

  if LHoverAlpha > 0.01 then
  begin
    D2D.FillRect(ClientRect, GetHoverColor, LHoverAlpha);
  end;

  if Caption <> '' then
  begin
    D2D.SetFont(Font.Name, 9);
    var LTextW := D2D.TextWidth(Caption);
    var LTotalW := LTextW;
    if FDropdown then
      Inc(LTotalW, MulDiv(12, CurrentPPI, 96));   { 아래 꺾쇠 자리(5+7)와 같은 배율 }
    LIconX := (Width - LTotalW) div 2;
    LIconY := (Height - D2D.TextHeight(Caption)) div 2;
    D2D.DrawText(Caption, LIconX, LIconY, GetIconColor);

    if FDropdown then
    begin
      { 드롭다운 표시 — 공용 꺾쇠 글리프(DPI 스케일된다). }
      var LArrX := LIconX + LTextW + MulDiv(5, CurrentPPI, 96) + MulDiv(7, CurrentPPI, 96);
      DrawDropChevronAt(D2D, LArrX, Height div 2, GetIconColor, CurrentPPI);
    end;
  end
  else
  if (FKind = cbkAppIcon) and (FSvgIcon = '') and DrawAppIcon then
  begin
    { 실제 앱/폼 아이콘을 그렸다 — SVG 폴백으로 내려가지 않는다. }
  end
  else
  begin
    LIconName := GetEffectiveIcon;
    if (LIconName <> '') and SvgIcons.Contains(LIconName) then
    begin
      var LGlyph := GlyphRect;
      SvgIcons.Draw(LIconName, D2D, LGlyph.Left, LGlyph.Top, LGlyph.Width, GetIconColor);
    end;
  end;
end;

function TCaptionBarButton.DrawAppIcon: Boolean;
begin
  Result := False;

  { 폼 아이콘 → 없으면 애플리케이션 아이콘 순으로 고른다.
    (리뷰 263 — 캡션의 첫 버튼이 늘 햄버거였고, cbkAppIcon 조차 'database' SVG 를 그렸다) }
  var LIcon: HICON := 0;

  var LForm := FindParentForm;
  if Assigned(LForm) and not LForm.Icon.Empty then
  begin
    LIcon := LForm.Icon.Handle;
  end;

  if (LIcon = 0) and Assigned(Application) and not Application.Icon.Empty then
  begin
    LIcon := Application.Icon.Handle;
  end;

  if LIcon = 0 then
  begin
    Exit;
  end;

  { 주의: 크기는 <b>작은 아이콘 표준(SM_CXSMICON)</b>을 따른다. 버튼 높이의 절반(15px) 같은
    임의 크기로 줄이면, Windows 는 ICO 안에서 16px 엔트리를 골라 <b>원본 그대로</b> 그리는
    작업표시줄/바탕화면 아이콘과 모양이 미묘하게 달라 보인다. }
  { 주의: GetSystemMetrics 는 DPI 인식 프로세스에서 <b>이미 시스템 배율로 올린</b> 값을 준다 —
    거기에 CurrentPPI 를 또 곱하면 주 모니터가 150% 일 때 아이콘이 두 번 커진다. }
  var LSize := GetSystemMetricsForDpi(SM_CXSMICON, CurrentPPI);
  if LSize > Height - 2 then
  begin
    LSize := Height - 2;
  end;

  if LSize < 8 then
  begin
    Exit;
  end;

  { HICON → D2D 비트맵은 WIC 변환이 필요해 비싸다. 원본 핸들·목표 크기가 그대로면 재사용한다.
    주의: 디바이스 로스로 렌더타깃이 재생성되면(DeviceGeneration 변화) 이전 타깃이 만든 비트맵은
      무효다 — 핸들·크기가 그대로여도 다시 만들어야 한다. 이 조건이 없으면 GPU 리셋·드라이버
      갱신·원격 데스크톱 전환 뒤에 죽은 비트맵을 계속 그린다.
      RenderTarget 은 in-place 재생성되어 D2D 포인터는 불변이므로 DeviceGeneration 으로 감지한다. }
  if (FAppIconBmp = nil) or (FAppIconHandle <> LIcon) or (FAppIconSize <> LSize) or
     (D2D.DeviceGeneration <> FLastDeviceGen) then
  begin
    { 주의: CopyImage + LR_COPYFROMRESOURCE — 원본 리소스에서 <b>목표 크기에 가장 맞는 엔트리</b>를
      고르게 한다. 이것 없이 그냥 축소하면 32px 도안을 늘려 줄인 흐릿한 그림이 된다. }
    var LSized := CopyImage(LIcon, IMAGE_ICON, LSize, LSize, LR_COPYFROMRESOURCE);
    if LSized = 0 then
    begin
      LSized := CopyImage(LIcon, IMAGE_ICON, LSize, LSize, 0);
    end;

    try
      if LSized <> 0 then
      begin
        FAppIconBmp := D2D.CreateBitmapFromHIcon(LSized);
      end
      else
      begin
        FAppIconBmp := D2D.CreateBitmapFromHIcon(LIcon);
      end;
    finally
      if LSized <> 0 then
      begin
        DestroyIcon(LSized);
      end;
    end;

    FAppIconHandle := LIcon;
    FAppIconSize := LSize;
    FLastDeviceGen := D2D.DeviceGeneration;
  end;

  if FAppIconBmp = nil then
  begin
    Exit;
  end;

  var LX := (Width - LSize) div 2;
  var LY := (Height - LSize) div 2;
  D2D.DrawBitmap(FAppIconBmp, Rect(LX, LY, LX + LSize, LY + LSize));

  Result := True;
end;

function TCaptionBarButton.GlyphRect: TRect;
begin
  { 주의: 버튼 높이의 절반으로 잡으면 캡션바를 높일 때(48) 글리프가 함께 커진다(24) — 오피스처럼 버튼 자리만 커져야 한다.
    기본 높이에서의 크기를 넘지 않게 묶는다. 기본보다 낮은 버튼(MDI 자식 창 28)은 종전대로 높이의 절반이다.
    Sc 는 화면 배율과 앱 줌을 함께 곱한다 — 캡션바 높이가 커지는 것과 같은 셈이다.
    주의: 배율을 곱한 뒤에 반으로 나눈다 — 기본 높이의 버튼이 종전에 그리던 크기(Height div 2)와 한 픽셀도 다르지 않게. }
  var LSize := System.Math.Min(Sc(GLYPH_BAR_H_96) div 2, Height div 2);
  if LSize < GLYPH_SIZE_MIN then
  begin
    LSize := GLYPH_SIZE_MIN;
  end;

  Result := Bounds((Width - LSize) div 2, (Height - LSize) div 2, LSize, LSize);
end;

function TCaptionBarButton.KindName: string;
begin
  { 주의: 부를 때마다 지금 언어로 푼다 — 만들 때 한 번 받아 둔 글자는 언어를 바꾼 뒤에도 옛 언어로 남는다. }
  case FKind of
    cbkMinimize:
      Result := SLangDef('caption.minimize', '최소화');
    cbkMaximize:
      begin
        var LForm := FindParentForm;
        if (LForm <> nil) and LForm.HandleAllocated and IsZoomed(LForm.Handle) then
        begin
          Result := SLangDef('caption.restore', '이전 크기로 복원');
        end
        else
        begin
          Result := SLangDef('caption.maximize', '최대화');
        end;
      end;
    cbkClose:
      Result := SLangDef('caption.close', '닫기');
    cbkTheme:
      Result := SLangDef('caption.theme', '테마 변경');
    cbkMenu:
      Result := SLangDef('caption.menu', '메뉴');
    cbkAppIcon:
      Result := SLangDef('caption.sysmenu', '시스템 메뉴');
  else
    Result := '';
  end;
end;

procedure TCaptionBarButton.SetKind(AValue: TCaptionBarButtonKind);
begin
  if FKind <> AValue then
  begin
    FKind := AValue;
    FSvgIcon := '';

    { 주의: 앱 아이콘·사용자 정의 버튼에는 풍선 도움말이 없다 — 이름(UIAName)은 힌트와 따로 KindName 이 준다.
      힌트가 비었다고 이름까지 비면 화면 리더가 「단추」라고만 읽는다. }
    if FKind in [cbkAppIcon, cbkCustom] then
    begin
      Hint := '';
      FKindHint := '';
      ShowHint := False;
    end
    else
    begin
      FKindHint := KindName;
      Hint := FKindHint;
    end;

    Invalidate;
  end;
end;

procedure TCaptionBarButton.SyncKindHint;
begin
  if (FKind in [cbkAppIcon, cbkCustom]) or (Hint <> FKindHint) then
  begin
    Exit;
  end;

  var LHint := KindName;
  if LHint <> FKindHint then
  begin
    FKindHint := LHint;
    Hint := LHint;
  end;
end;

procedure TCaptionBarButton.SetSvgIcon(const AValue: string);
begin
  if FSvgIcon <> AValue then
  begin
    FSvgIcon := AValue;
    Invalidate;
  end;
end;

function TCaptionBarButton.UIARole: TUIARole;
begin
  Result := urButton;
end;

function TCaptionBarButton.UIAName: string;
begin
  { 캡션 → 종류의 이름(최소화·최대화·이전 크기로 복원·닫기·테마 변경·메뉴·시스템 메뉴) → 힌트 → 아이콘 이름 → 컴포넌트 이름.
    주의: 종류의 이름을 힌트에서 받지 않는다 — 앱 아이콘 버튼은 힌트가 없어 이름이 비었고, 힌트는 만든 때의 언어로 남는다.
    주의: 아이콘만 있는 사용자 정의 버튼(캡션·힌트 없음)은 아이콘 이름이라도 준다 — 호스트 버튼(TCaptionBar.UIAElements)과
    같은 순서다. 컴포넌트 이름은 UIA 쪽에서 「이름 없음」으로 걸러진다(TUIAProvider.RootName). }
  Result := UIACaptionName(Caption);
  if Result = '' then
  begin
    Result := KindName;
  end;

  if Result = '' then
  begin
    Result := Hint;
  end;

  if Result = '' then
  begin
    Result := FSvgIcon;
  end;

  if Result = '' then
  begin
    Result := Name;
  end;
end;

function TCaptionBarButton.UIAValue: string;
begin
  Result := '';
end;

function TCaptionBarButton.UIAPatterns: TUIAPatterns;
begin
  Result := [upInvoke];
end;

function TCaptionBarButton.UIAEnabled: Boolean;
begin
  Result := Enabled;
end;

procedure TCaptionBarButton.UIAInvoke;
begin
  // 실제 클릭 동작 실행(OnAction 우선, 없으면 OnClick).
  Click;
end;

function TCaptionBarButton.UIAToggleState: TUIAToggle;
begin
  Result := utOff;
end;

procedure TCaptionBarButton.UIAToggle;
begin
  // Toggle 패턴 미지원 — 무동작.
end;

function TCaptionBarButton.UIAReadOnly: Boolean;
begin
  Result := True;
end;

procedure TCaptionBarButton.UIASetValue(const AValue: string);
begin
  // Value 패턴 미지원 — 무동작.
end;

function TCaptionBarButton.UIAElements: TUIAElements;
begin
  Result := nil;
end;

procedure TCaptionBarButton.UIAElementInvoke(const AId: Integer);
begin
  // 내부 요소 없음(no-op).
end;

procedure TCaptionBarButton.UIAElementSelect(const AId: Integer);
begin
  // 내부 요소 없음(no-op).
end;

procedure TCaptionBarButton.UIAElementExpand(const AId: Integer; AExpand: Boolean);
begin
  // 확장/축소 개념 없음(no-op).
end;

function TCaptionBarButton.UIASelected: Boolean;
begin
  Result := False;
end;

procedure TCaptionBarButton.UIASelectSelf;
begin
  // 선택 항목형 컨트롤 아님(no-op).
end;

procedure TCaptionBarButton.UIAElementToggle(const AId: Integer);
begin
  // 토글 가능한 내부 요소 없음(no-op).
end;

function TCaptionBarButton.UIARange: TUIARange;
begin
  Result := Default(TUIARange);
end;

procedure TCaptionBarButton.UIARangeSetValue(const AValue: Double);
begin
  // RangeValue 패턴 미지원 — 무동작.
end;

function TCaptionBarButton.UIAExpanded: Boolean;
begin
  Result := False;
end;

procedure TCaptionBarButton.UIAExpandSelf(const AExpand: Boolean);
begin
  // ExpandCollapse 패턴 미지원 — 무동작.
end;

{$ENDREGION}

end.
