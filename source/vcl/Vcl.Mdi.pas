/// <summary>
///   Delphi's MDI implemented without windows: <see cref="TMdiClient"/>, which takes the remaining space of the main
///   form (<c>fsMDIForm</c>), and <see cref="TMdiChildFrame"/>, which surrounds one child form (<c>fsMDIChild</c>)
///   with a caption, border and buttons.
/// </summary>
/// <remarks>
///   <para>Win32's MDICLIENT is not used: child forms are drawn inside the main window without their own window, and
///   the stacking order is the control order. The names a form uses (<c>MDIChildren</c>, <c>Cascade</c>,
///   <c>Tile</c> …) are in <c>Vcl.Forms.TCustomForm</c> and forward here.</para>
///   <para>Visible behavior is the same as Windows MDI (which Delphi uses as is): placement rules (cascade, tile,
///   position of a new window), stacking order and next/previous window, maximization following the active window,
///   minimized windows, the window menu list, and the system menu. The reference values were measured by driving a
///   real MDICLIENT with messages (tests\vcl\mdi\MdiReference.pas).</para>
///   <para>Deliberate differences: the Position and size of a child form apply from the start, windows can be hidden,
///   and minimized windows are rearranged following the area size (<see cref="TMdiOption"/>).</para>
/// </remarks>
unit Vcl.Mdi;

interface

{$REGION 'uses'}
uses
  export Vcl.Mdi.Background,
  System.UITypes,
  System.SysUtils,
  System.Classes,
  System.Types,
  System.Generics.Collections,
  Winapi.Windows,
  Vcl.Base.Controls,
  Vcl.WinControls,
  Vcl.WinForms,
  Vcl.Controls,
  Vcl.Direct2D,
  Vcl.Bar,
  Vcl.CaptionButton,
  Vcl.ScrollControl;
{$ENDREGION}

const
  /// <summary>Height of a child window caption (96 DPI).</summary>
  MDI_CAPTION_HEIGHT = 28;
  /// <summary>Border thickness of a child window in the normal state: the place grabbed to resize.</summary>
  MDI_BORDER = 4;
  /// <summary>Width of one caption button.</summary>
  MDI_BUTTON_WIDTH = 34;
  /// <summary>Width of a minimized child window (Windows SM_CXMINIMIZED, 96 DPI). The height is the caption
/// height.</summary>
  MDI_ICON_WIDTH = 160;
  /// <summary>Smallest width it can be dragged down to (Windows SM_CXMINTRACK, 96 DPI).</summary>
  MDI_MIN_WIDTH = 136;

type
  TMdiClient = class;

  /// <summary>Things that can be done differently from Windows MDI.</summary>
  /// <remarks>
  ///   <para><c>mdoKeepMaximized</c>: when there is a maximized window, a newly opened window also opens maximized.
  ///   If off, as in Windows, maximization is removed and the new window opens at its own size.</para>
  ///   <para><c>mdoIconsFollowResize</c>: when the area size changes, minimized windows are rearranged along the
  ///   bottom edge. Windows leaves them, so when the area shrinks they are covered without even a scroll bar.</para>
  /// </remarks>
  TMdiOption = (mdoKeepMaximized, mdoIconsFollowResize);
  TMdiOptions = set of TMdiOption;

  /// <summary>System menu commands of a child window (Windows SC_*), in the order placed in the menu.</summary>
  TMdiCommand = (mcRestore, mcMove, mcSize, mcMinimize, mcMaximize, mcClose, mcNext);

  /// <summary>The side grabbed on a child window border.</summary>
  TMdiEdge = (meLeft, meTop, meRight, meBottom);
  TMdiEdges = set of TMdiEdge;

  /// <summary>Frame around one MDI child form: caption, border, and minimize, maximize and close buttons.</summary>
  TMdiChildFrame = class(TCustomControl)
  private
    FClient: TMdiClient;
    FForm: TCustomWinForm;
    FState: TWindowState;
    { The state to take when first shown: the WindowState set in advance by the form file or code }
    FAsked: TWindowState;
    { State before maximizing and before minimizing: where to return when maximization moves to another window, or an
  icon is restored }
    FBeforeZoom: TWindowState;
    FBeforeIcon: TWindowState;
    { Move and size of the system menu: moving with the arrow keys in progress }
    FKeyCommand: TMdiCommand;
    FKeyActive: Boolean;
    FKeyStart: TRect;
    { Position in the normal state: where to return from maximized or minimized }
    FRestoreBounds: TRect;
    { The control that last had focus inside this window }
    FLastFocus: Vcl.Base.Controls.TControl;
    { The form's menu bar, hidden inside a child window (merged into the main menu) }
    FHiddenBar: TMenuBar;
    FBtnMinimize: TCaptionBarButton;
    FBtnMaximize: TCaptionBarButton;
    FBtnClose: TCaptionBarButton;
    FPlacingForm: Boolean;
    FMoving: Boolean;
    FSizing: TMdiEdges;
    FGrabX: Integer;
    FGrabY: Integer;
    function  BorderSize: Integer;
    function  CaptionSize: Integer;
    function  NormalBorder: Integer;
    function  NormalCaption: Integer;
    function  IsSizable: Boolean;
    procedure EndKeyCommand(AKeep: Boolean);
    procedure Constrain(var AWidth, AHeight: Integer);
    function  EdgesAt(AX, AY: Integer): TMdiEdges;
    function  Buttons: TArray<TCaptionBarButton>;
    function  IsActiveFrame: Boolean;
    procedure Layout;
    procedure SetState(AValue: TWindowState);
    procedure ToggleMaximized;
    procedure UpdateChrome;
  protected
    procedure DoPaintD2D(ACanvas: TD2DCanvas); override;
    procedure Resize; override;
    function  CursorAt(X, Y: Single): TCursor; override;
    procedure MouseDown(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer); override;
    procedure MouseMove(AShift: TShiftState; AX, AY: Integer); override;
    procedure MouseUp(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer); override;
    procedure DblClick; override;
    procedure KeyDown(var Key: Word; Shift: TShiftState); override;
    procedure Notification(AComponent: TComponent; AOperation: TOperation); override;
    procedure ThemeChanged; override;
    function  FocusOnClick: Boolean; override;
    function  KeepsTab: Boolean; override;
    procedure PressedInside(ATarget: Vcl.Base.Controls.TControl); override;
    procedure FocusedInside(ATarget: Vcl.Base.Controls.TControl); override;
  public
    constructor CreateFor(AClient: TMdiClient; AForm: TCustomWinForm);
    destructor Destroy; override;

    /// <summary>The form's <c>Close</c>: asks <c>OnCloseQuery</c> and follows the Action of <c>OnClose</c>.</summary>
    /// <remarks>As in Delphi, the default Action of an MDI child is <c>caMinimize</c> (<c>caNone</c> without a
    /// minimize button).</remarks>
    procedure CloseChild;
    /// <summary>Performs a system menu command. Nothing happens for a command that cannot be done now.</summary>
    procedure Command(ACommand: TMdiCommand);
    /// <summary>Whether the command can be done now: items not grayed in the system menu.</summary>
    function  CommandEnabled(ACommand: TMdiCommand): Boolean;
    /// <summary>The user restores (SC_RESTORE): a window that was maximized and then minimized returns to
/// maximized.</summary>
    procedure RestoreChild;
    /// <summary>The form asked to change size: the frame grows or shrinks by that much.</summary>
    procedure FormSizeAsked(AWidth, AHeight: Integer);
    /// <summary>The form asked to change position and size together: the position is that of the frame.</summary>
    procedure FormBoundsAsked(ALeft, ATop, AWidth, AHeight: Integer);
    /// <summary>The form's caption, BorderIcons or BorderStyle changed.</summary>
    procedure FormChanged;
    /// <summary>Sends focus to a control inside this window: the one that had it before, otherwise the first control in
/// tab order.</summary>
    procedure FocusInside;

    property Client: TMdiClient read FClient;
    property Form: TCustomWinForm read FForm;
    /// <summary>The frame is setting the form position: distinguishes this so that the form's SetBounds does not come back
/// to the frame.</summary>
    property PlacingForm: Boolean read FPlacingForm;
    property State: TWindowState read FState write SetState;
  end;

  /// <summary>Client area of an MDI main form. Holds the child windows and handles placement, activation and
/// scrolling.</summary>
  TMdiClient = class(TScrollControl)
  private
    { Order of activation: [0] is the active window. It is Delphi's MDIChildren order }
    FOrder: TList<TMdiChildFrame>;
    { Stacking order: [0] is the topmost. Next/previous window and the active window after closing follow this order
  (Windows) }
    FStack: TList<TMdiChildFrame>;
    FOptions: TMdiOptions;
    { Belongs to the form: not freed here }
    FBackground: TMdiBackground;
    { The menu bar on which the maximized window's buttons and system menu go up, and its items }
    FMenuBar: TMenuBar;
    FBarSystem: TMenuItem;
    FBarMinimize: TMenuItem;
    FBarRestore: TMenuItem;
    FBarClose: TMenuItem;
    FSystemMenu: TPopupMenu;
    FOnMoreWindows: TNotifyEvent;
    FMoreItem: TMenuItem;
    { The window that opened the system menu: only until an item is clicked }
    FSystemTarget: TMdiChildFrame;
    { Creation order: window menu list, icon arrangement }
    FCreated: TList<TMdiChildFrame>;
    FActive: TMdiChildFrame;
    FArranging: Integer;
    FInExtents: Boolean;
    FLastScrollLeft: Integer;
    FLastScrollTop: Integer;
    { Number that determines the default position of a new window }
    FPlaced: Integer;
    FWindowMenu: TMenuItem;
    FWindowMenuItems: TList<TMenuItem>;
    { The active child's menu bar, the items moved from it to the main menu, and the main items hidden because of it }
    FMergedFrom: TMenuBar;
    FMergedItems: TList<TMenuItem>;
    FMergedHidden: TList<TMenuItem>;
    FOnActiveChanged: TNotifyEvent;
    function  GetChild(AIndex: Integer): TMdiChildFrame;
    function  GetChildCount: Integer;
    function  HasMinimized: Boolean;
    function  IconHeight: Integer;
    function  MaximizedFrame: TMdiChildFrame;
    function  WindowMenuProc(APosition: Integer): TMenuClickEvent;
    procedure SystemItemClick(ASender: TObject);
    procedure MoreItemClick(ASender: TObject);
    procedure SyncSystemItems(AItems: TMenuItems; AFrame: TMdiChildFrame);
    function  FindMenuBar: TMenuBar;
    function  GetStacked(AIndex: Integer): TMdiChildFrame;
    function  ListedFrames: TArray<TMdiChildFrame>;
    function  TopVisible(AExcept: TMdiChildFrame): TMdiChildFrame;
    procedure Changed;
    procedure ToBottom(AFrame: TMdiChildFrame);
    procedure UpdateBarChrome;
    function  ChildMenuBar(AFrame: TMdiChildFrame): TMenuBar;
    procedure MergeMenu;
    procedure UnmergeMenu;
    procedure Unzoom;
    procedure ApplyState(AFrame: TMdiChildFrame; AState: TWindowState);
    procedure CascadeMetrics(out ASpacing, ASteps, AWidth, AHeight: Integer);
    procedure FrameGone(AFrame: TMdiChildFrame);
    procedure FrameStateAsked(AFrame: TMdiChildFrame; AState: TWindowState);
    procedure PlaceIcon(AFrame: TMdiChildFrame);
    procedure PlaceNew(AFrame: TMdiChildFrame);
    procedure SetWindowMenu(AValue: TMenuItem);
    procedure StripsToFront;
    function  BackgroundCovered: Boolean;
    procedure SetBackground(AValue: TMdiBackground);
    function  Arrangeable: TArray<TMdiChildFrame>;
  protected
    procedure DoPaintD2D(ACanvas: TD2DCanvas); override;
    procedure Resize; override;
    procedure Scrolled; override;
    procedure ChildBoundsChanged(AChild: Vcl.Base.Controls.TControl); override;
    procedure Notification(AComponent: TComponent; AOperation: TOperation); override;
    function  FocusOnClick: Boolean; override;
    function  KeepsTab: Boolean; override;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;

    /// <summary>Surrounds the form with a frame and puts it in the client area (does not make it active yet). If already
/// there, returns that frame.</summary>
    function  Adopt(AForm: TCustomWinForm): TMdiChildFrame;
    /// <summary>Shows the child window and makes it active: for a window shown for the first time, per the WindowState the
/// form requested.</summary>
    procedure ShowChild(AFrame: TMdiChildFrame);
    /// <summary>Hides the child window (the frame stays).</summary>
    procedure HideChild(AFrame: TMdiChildFrame);
    /// <summary>The frame of this form. nil if none.</summary>
    function  FrameOf(AForm: TCustomWinForm): TMdiChildFrame;

    /// <summary>Brings the child window to the front and makes it active.</summary>
    /// <param name="AFocus">If True, also sends focus into that window.</param>
    procedure Activate(AFrame: TMdiChildFrame; AFocus: Boolean = True);
    procedure ActivateNext(AFrom: TMdiChildFrame = nil);
    procedure ActivatePrevious;
    procedure Cascade;
    procedure Tile(AMode: TTileMode);
    procedure ArrangeIcons;

    /// <summary>Opens the system menu of a child window at that place on screen (Alt+-, right-clicking the
/// caption).</summary>
    procedure PopupSystemMenu(AFrame: TMdiChildFrame; const AScreenPoint: TPoint);
    /// <summary>Fills the system menu items according to the current state of the window.</summary>
    procedure FillSystemMenu(AItems: TMenuItems; AFrame: TMdiChildFrame);
    /// <summary>The maximized window. nil if none. As in Windows, only the active window is maximized.</summary>
    function  ZoomedFrame: TMdiChildFrame;
    /// <summary>Whether the maximized window's caption goes up to the main window title and menu bar: when there is a menu
/// bar.</summary>
    function  HostsChrome: Boolean;
    /// <summary>The windows shown in the window menu, in creation order (hidden windows are left out).</summary>
    function  Listed: TArray<TMdiChildFrame>;

    /// <summary>Fits the scroll range to the space the child windows occupy.</summary>
    procedure UpdateExtents;
    /// <summary>Rebuilds the window list below the window menu with the current state.</summary>
    procedure RefreshWindowMenu;

    property ActiveFrame: TMdiChildFrame read FActive;
    /// <summary>Number of visible child windows.</summary>
    property ChildCount: Integer read GetChildCount;
    /// <summary>Visible child window. [0] is the active window, followed by stacking order.</summary>
    property Children[AIndex: Integer]: TMdiChildFrame read GetChild;
    /// <summary>Visible child window in stacking order. [0] is the topmost.</summary>
    property Stacked[AIndex: Integer]: TMdiChildFrame read GetStacked;
    /// <summary>Menu bar on which the maximized window's buttons go. If not set, the bar with the window menu, otherwise
/// the first bar of the form.</summary>
    property MenuBar: TMenuBar read FMenuBar write FMenuBar;
    property Options: TMdiOptions read FOptions write FOptions;
    /// <summary>Background picture. Points to the main form's (this control does not own it). nil if not used.</summary>
    property Background: TMdiBackground read FBackground write SetBackground;
    /// <summary>The "기타 창" item of the window menu was clicked.</summary>
    property OnMoreWindows: TNotifyEvent read FOnMoreWindows write FOnMoreWindows;
    /// <summary>Appends the list of open windows below this item.</summary>
    property WindowMenu: TMenuItem read FWindowMenu write SetWindowMenu;
    /// <summary>The active window or its state or caption changed: the main window title follows.</summary>
    property OnActiveChanged: TNotifyEvent read FOnActiveChanged write FOnActiveChanged;
  end;

implementation

{$REGION 'uses'}
uses
  System.Math,
  System.Lang,
  Vcl.Base.Forms,
  Vcl.Themes;
{$ENDREGION}

type
  { 폼의 protected 가상 메서드를 부르려고 }
  TFormAccess = class(TCustomWinForm);

{$REGION 'TMdiChildFrame'}

constructor TMdiChildFrame.CreateFor(AClient: TMdiClient; AForm: TCustomWinForm);

  function MakeButton(const AIcon: string): TCaptionBarButton;
  begin
    Result := TCaptionBarButton.Create(Self);
    Result.Kind := cbkCustom;
    Result.SvgIcon := AIcon;
    Result.TabStop := False;
    Result.Parent := Self;
  end;

begin
  inherited Create(AClient);

  FClient := AClient;
  FForm := AForm;
  FState := wsNormal;
  { 탭 순서에는 들지 않는다(KeepsTab) — 안에 포커스 받을 컨트롤이 없거나 최소화했을 때 틀이 포커스를 쥔다 }
  TabStop := True;

  FBtnMinimize := MakeButton('window-minimize');
  FBtnMaximize := MakeButton('window-maximize');
  FBtnClose := MakeButton('window-close');

  FBtnMinimize.OnAction :=
    procedure
    begin
      if FState = wsMinimized then
        RestoreChild
      else
        State := wsMinimized;
    end;

  FBtnMaximize.OnAction :=
    procedure
    begin
      ToggleMaximized;
    end;

  FBtnClose.OnAction :=
    procedure
    begin
      CloseChild;
    end;

  FForm.FreeNotification(Self);
end;

destructor TMdiChildFrame.Destroy;
begin
  if Assigned(FClient) then
    FClient.FrameGone(Self);

  { 폼은 틀의 것이 아니다 — 틀이 먼저 가면 폼을 내려놓는다 }
  if Assigned(FForm) and (FForm.Parent = Self) and not (csDestroying in FForm.ComponentState) then
  begin
    { 제 창이 되면 메뉴도 제 창에 보인다 }
    if Assigned(FHiddenBar) then
      FHiddenBar.Visible := True;

    FPlacingForm := True;
    FForm.Parent := nil;
  end;

  inherited;
end;

function TMdiChildFrame.NormalBorder: Integer;
begin
  { bsNone: 테두리도 캡션도 없다 }
  if Assigned(FForm) and (FForm.BorderStyle = bsNone) then
    Result := 0
  else
    Result := MDI_BORDER;
end;

function TMdiChildFrame.NormalCaption: Integer;
begin
  if Assigned(FForm) and (FForm.BorderStyle = bsNone) then
    Result := 0
  else
    Result := MDI_CAPTION_HEIGHT;
end;

function TMdiChildFrame.BorderSize: Integer;
begin
  if FState = wsNormal then
    Result := NormalBorder
  else
    Result := 0;
end;

function TMdiChildFrame.CaptionSize: Integer;
begin
  case FState of
    { 아이콘은 캡션 한 줄이다 }
    wsMinimized: Result := MDI_CAPTION_HEIGHT;
    { Windows: 최대화한 창의 캡션은 메인 창의 제목과 메뉴 막대로 올라간다 }
    wsMaximized:
      if Assigned(FClient) and FClient.HostsChrome then
        Result := 0
      else
        Result := NormalCaption;
  else
    Result := NormalCaption;
  end;
end;

procedure TMdiChildFrame.Constrain(var AWidth, AHeight: Integer);
begin
  var ChromeWidth := 2 * NormalBorder;
  var ChromeHeight := 2 * NormalBorder + NormalCaption;

  AWidth := Max(AWidth, MDI_MIN_WIDTH);
  AHeight := Max(AHeight, ChromeHeight);

  if not Assigned(FForm) then
    Exit;

  { 폼의 Constraints 와 OnConstrainedResize 는 폼 안쪽의 크기다 }
  var MinWidth := FForm.Constraints.MinWidth;
  var MinHeight := FForm.Constraints.MinHeight;
  var MaxWidth := FForm.Constraints.MaxWidth;
  var MaxHeight := FForm.Constraints.MaxHeight;
  TFormAccess(FForm).ConstrainedResize(MinWidth, MinHeight, MaxWidth, MaxHeight);
  if MaxWidth > 0 then
    AWidth := Min(AWidth, MaxWidth + ChromeWidth);
  if MaxHeight > 0 then
    AHeight := Min(AHeight, MaxHeight + ChromeHeight);
  if MinWidth > 0 then
    AWidth := Max(AWidth, MinWidth + ChromeWidth);
  if MinHeight > 0 then
    AHeight := Max(AHeight, MinHeight + ChromeHeight);

  { 폼에게 묻는다(OnCanResize): 지금의(최대화·최소화 중이면 돌아올) 크기에서 바뀔 때만 }
  var NowWidth := Round(FForm.Width) + ChromeWidth;
  var NowHeight := Round(FForm.Height) + ChromeHeight;
  if FState <> wsNormal then
  begin
    NowWidth := FRestoreBounds.Width;
    NowHeight := FRestoreBounds.Height;
  end;
  if (AWidth = NowWidth) and (AHeight = NowHeight) then
    Exit;

  var NewWidth := AWidth - ChromeWidth;
  var NewHeight := AHeight - ChromeHeight;
  if TFormAccess(FForm).CanResize(NewWidth, NewHeight) then
  begin
    AWidth := NewWidth + ChromeWidth;
    AHeight := NewHeight + ChromeHeight;
  end
  else
  begin
    AWidth := NowWidth;
    AHeight := NowHeight;
  end;
end;

function TMdiChildFrame.Buttons: TArray<TCaptionBarButton>;
begin
  { 오른쪽 끝부터 }
  Result := [FBtnClose, FBtnMaximize, FBtnMinimize];
end;

function TMdiChildFrame.IsSizable: Boolean;
begin
  Result := (FState = wsNormal) and Assigned(FForm) and (FForm.BorderStyle in [bsSizeable, bsSizeToolWin]);
end;

function TMdiChildFrame.IsActiveFrame: Boolean;
begin
  Result := Assigned(FClient) and (FClient.ActiveFrame = Self);
end;

function TMdiChildFrame.FocusOnClick: Boolean;
begin
  Result := False;
end;

function TMdiChildFrame.KeepsTab: Boolean;
begin
  Result := True;
end;

procedure TMdiChildFrame.Notification(AComponent: TComponent; AOperation: TOperation);
begin
  inherited;

  if AOperation <> opRemove then
    Exit;

  if AComponent = FLastFocus then
    FLastFocus := nil;
  if AComponent = FHiddenBar then
    FHiddenBar := nil;

  { 폼이 풀린다 — 틀도 같이 간다 }
  if AComponent = FForm then
  begin
    FForm := nil;
    if not (csDestroying in ComponentState) then
      Free;
  end;
end;

procedure TMdiChildFrame.PressedInside(ATarget: Vcl.Base.Controls.TControl);
begin
  if Assigned(FClient) and Assigned(FForm) then
    { 눌린 컨트롤이 포커스를 받을 것이면 그리로 가게 둔다 }
    FClient.Activate(Self, (ATarget = Self) or not FForm.HoldsControl(ATarget) or
      not (ATarget.TabStop and ATarget.CanFocus));
end;

procedure TMdiChildFrame.FocusedInside(ATarget: Vcl.Base.Controls.TControl);
begin
  if not Assigned(FForm) or not Assigned(FClient) then
    Exit;

  if (ATarget <> FForm) and FForm.HoldsControl(ATarget) and (ATarget <> FLastFocus) then
  begin
    if Assigned(FLastFocus) then
      FLastFocus.RemoveFreeNotification(Self);
    FLastFocus := ATarget;
    FLastFocus.FreeNotification(Self);
  end;

  if FClient.ActiveFrame <> Self then
    FClient.Activate(Self, False);
end;

procedure TMdiChildFrame.FocusInside;
begin
  if not Assigned(FForm) then
    Exit;

  var Window := WindowControl;
  if not Assigned(Window) then
    Exit;

  if FState <> wsMinimized then
  begin
    if Assigned(FLastFocus) and FLastFocus.CanFocus then
      FLastFocus.SetFocus
    else
      FForm.SelectFirst;
  end;

  { 안에 받을 컨트롤이 없다 — 다른 창의 컨트롤에 남겨 두지 않는다 }
  var Focused := Window.FocusedControl;
  if (FState = wsMinimized) or not Assigned(Focused) or not HoldsControl(Focused) then
    SetFocus;
end;

procedure TMdiChildFrame.Layout;
begin
  if not Assigned(FForm) then
    Exit;

  var Border := BorderSize;
  var Caption := CaptionSize;
  var ButtonLeft := Width - Border;

  for var Button in Buttons do
    if Button.Visible then
    begin
      Dec(ButtonLeft, MDI_BUTTON_WIDTH);
      Button.SetBounds(ButtonLeft, Border, MDI_BUTTON_WIDTH, Caption);
    end;

  FPlacingForm := True;
  try
    { 최소화: 폼은 제 크기 그대로 틀 밖(아래)에 놓여 잘린다 }
    if FState = wsMinimized then
      FForm.SetBounds(Border, Border + Caption, FForm.Width, FForm.Height)
    else
      FForm.SetBounds(Border, Border + Caption, Max(0, Width - 2 * Border), Max(0, Height - 2 * Border - Caption));
  finally
    FPlacingForm := False;
  end;
end;

procedure TMdiChildFrame.Resize;
begin
  inherited;
  Layout;
end;

procedure TMdiChildFrame.UpdateChrome;
begin
  if not Assigned(FForm) then
    Exit;

  { 델파이의 MDI 영역은 MDIS_ALLCHILDSTYLES 라 BorderStyle·BorderIcons 가 보통 폼처럼 먹는다:
    대화상자·도구 창 테두리에는 닫기 버튼뿐이다 }
  var Icons := FForm.BorderIcons;
  var CloseOnly := FForm.BorderStyle in [bsDialog, bsToolWindow, bsSizeToolWin];
  FBtnClose.Visible := (CaptionSize > 0) and (biSystemMenu in Icons);
  FBtnMinimize.Visible := FBtnClose.Visible and not CloseOnly and (biMinimize in Icons);
  FBtnMaximize.Visible := FBtnClose.Visible and not CloseOnly and (biMaximize in Icons);

  FBtnMinimize.SvgIcon := if FState = wsMinimized then 'window-restore' else 'window-minimize';
  FBtnMaximize.SvgIcon := if FState = wsMaximized then 'window-restore' else 'window-maximize';

  FBtnMinimize.Hint := if FState = wsMinimized then SLangDef('caption.restore', '이전 크기로 복원')
    else SLangDef('caption.minimize', '최소화');
  FBtnMaximize.Hint := if FState = wsMaximized then SLangDef('caption.restore', '이전 크기로 복원')
    else SLangDef('caption.maximize', '최대화');
  FBtnClose.Hint := SLangDef('caption.close', '닫기');

  var IsActive := IsActiveFrame;
  var Background := Theme(if IsActive then 'caption.bg' else 'caption.bg.inactive');
  for var Button in Buttons do
  begin
    Button.Color := Background;
    Button.Inactive := not IsActive;
    Button.Invalidate;
  end;

  Layout;
  Invalidate;
end;

procedure TMdiChildFrame.ThemeChanged;
begin
  inherited;
  UpdateChrome;
end;

procedure TMdiChildFrame.FormChanged;
begin
  UpdateChrome;
  if Assigned(FClient) then
  begin
    FClient.RefreshWindowMenu;
    FClient.UpdateBarChrome;
    FClient.Changed;
  end;
end;

procedure TMdiChildFrame.DoPaintD2D(ACanvas: TD2DCanvas);
begin
  var IsActive := IsActiveFrame;
  var Border := BorderSize;

  D2D.Clear(Theme(if IsActive then 'caption.bg' else 'caption.bg.inactive'));

  if Assigned(FForm) then
  begin
    { 폼의 바탕: 제 창이 없는 폼은 스스로 바탕을 칠하지 않는다 }
    var Caption := CaptionSize;
    if FState <> wsMinimized then
      D2D.FillRect(Rect(Border, Border + Caption, Width - Border, Height - Border), FForm.ColorForChildren);

    var TextRight := Width - Border;
    for var Button in Buttons do
      if Button.Visible then
        Dec(TextRight, MDI_BUTTON_WIDTH);

    var TextRect := Rect(Border + 6, Border, TextRight, Border + Caption);
    if (Caption > 0) and (TextRect.Right > TextRect.Left) then
      { 활성이 아닌 창은 제목이 흐려진다(TCaptionBar 와 같은 색) }
      D2D.DrawTextRect(TextRect, FForm.Caption, taLeftJustify,
        if IsActive then Theme('text') else ThemeColorOr('caption.fg.inactive', Theme('text.disabled')));
  end;

  if (FState <> wsMaximized) and (Assigned(FForm) and (FForm.BorderStyle <> bsNone) or (FState = wsMinimized)) then
    D2D.DrawRect(Rect(0, 0, Width - 1, Height - 1), Theme(if IsActive then 'accent' else 'window.border'));
end;

function TMdiChildFrame.EdgesAt(AX, AY: Integer): TMdiEdges;
const
  CORNER = 14;
begin
  Result := [];
  if not IsSizable then
    Exit;

  var Border := BorderSize;
  var OnBand := (AX < Border) or (AX >= Width - Border) or (AY < Border) or (AY >= Height - Border);
  if not OnBand then
    Exit;

  if AX < CORNER then
    Include(Result, meLeft)
  else if AX >= Width - CORNER then
    Include(Result, meRight);

  if AY < CORNER then
    Include(Result, meTop)
  else if AY >= Height - CORNER then
    Include(Result, meBottom);

  { 모서리가 아닌 변: 닿은 변 하나만 }
  if (AX >= Border) and (AX < Width - Border) then
    Result := Result - [meLeft, meRight];
  if (AY >= Border) and (AY < Height - Border) then
    Result := Result - [meTop, meBottom];

  if ((AX < Border) or (AX >= Width - Border)) and ((AY < Border) or (AY >= Height - Border)) then
    Exit;

  { 변 위에서 모서리 가까이: 대각선으로 잡힌다 }
  if (AX < Border) or (AX >= Width - Border) then
  begin
    if AY < CORNER then
      Include(Result, meTop)
    else if AY >= Height - CORNER then
      Include(Result, meBottom);
  end
  else
  begin
    if AX < CORNER then
      Include(Result, meLeft)
    else if AX >= Width - CORNER then
      Include(Result, meRight);
  end;
end;

function TMdiChildFrame.CursorAt(X, Y: Single): TCursor;
begin
  var Edges := if FSizing <> [] then FSizing else EdgesAt(Round(X), Round(Y));

  if (Edges = [meLeft, meTop]) or (Edges = [meRight, meBottom]) then
    Result := crSizeNWSE
  else if (Edges = [meRight, meTop]) or (Edges = [meLeft, meBottom]) then
    Result := crSizeNESW
  else if (Edges = [meLeft]) or (Edges = [meRight]) then
    Result := crSizeWE
  else if (Edges = [meTop]) or (Edges = [meBottom]) then
    Result := crSizeNS
  else
    Result := inherited CursorAt(X, Y);
end;

procedure TMdiChildFrame.MouseDown(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer);
begin
  inherited;

  if FKeyActive then
    EndKeyCommand(True);

  if AButton <> mbLeft then
    Exit;

  FGrabX := AX;
  FGrabY := AY;
  FSizing := EdgesAt(AX, AY);

  { 오른쪽·아래 변은 그 변까지의 거리를 지킨다 }
  if meRight in FSizing then
    FGrabX := Width - AX;
  if meBottom in FSizing then
    FGrabY := Height - AY;

  FMoving := (FSizing = []) and (FState <> wsMaximized) and (AY < BorderSize + CaptionSize);
end;

procedure TMdiChildFrame.MouseMove(AShift: TShiftState; AX, AY: Integer);
begin
  inherited;

  if FMoving then
  begin
    if (AX <> FGrabX) or (AY <> FGrabY) then
      SetBounds(Left + AX - FGrabX, Top + AY - FGrabY, Width, Height);
    Exit;
  end;

  if FSizing = [] then
    Exit;

  var NewWidth := Width;
  var NewHeight := Height;

  if meRight in FSizing then
    NewWidth := AX + FGrabX
  else if meLeft in FSizing then
    NewWidth := Width - (AX - FGrabX);

  if meBottom in FSizing then
    NewHeight := AY + FGrabY
  else if meTop in FSizing then
    NewHeight := Height - (AY - FGrabY);

  { 가장 작은 크기와 폼의 Constraints }
  Constrain(NewWidth, NewHeight);

  { 왼쪽·위 변을 잡았으면 맞은편 변이 제자리에 남는다 }
  var NewLeft := Left;
  var NewTop := Top;
  if meLeft in FSizing then
    NewLeft := Left + Width - NewWidth;
  if meTop in FSizing then
    NewTop := Top + Height - NewHeight;

  SetBounds(NewLeft, NewTop, NewWidth, NewHeight);
end;

procedure TMdiChildFrame.MouseUp(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer);
begin
  FMoving := False;
  FSizing := [];

  inherited;

  { Windows: 캡션을 오른쪽 버튼으로 누르면 시스템 메뉴 }
  if (AButton = mbRight) and (AY < BorderSize + CaptionSize) and Assigned(FClient) and Assigned(FForm) and
    (biSystemMenu in FForm.BorderIcons) then
    FClient.PopupSystemMenu(Self, ClientToScreen(Point(AX, AY)));
end;

procedure TMdiChildFrame.DblClick;
begin
  inherited;

  FMoving := False;
  FSizing := [];

  if FState = wsMinimized then
    RestoreChild
  else if Assigned(FForm) and (biMaximize in FForm.BorderIcons) then
    ToggleMaximized;
end;

procedure TMdiChildFrame.KeyDown(var Key: Word; Shift: TShiftState);
begin
  inherited;

  { 시스템 메뉴의 이동·크기 조정: 화살표로 옮기고 Enter 로 마친다, Esc 는 처음 자리로 }
  if FKeyActive then
  begin
    var Step := if ssCtrl in Shift then 1 else 8;
    var DeltaX := 0;
    var DeltaY := 0;

    case Key of
      VK_LEFT: DeltaX := -Step;
      VK_RIGHT: DeltaX := Step;
      VK_UP: DeltaY := -Step;
      VK_DOWN: DeltaY := Step;
      VK_RETURN:
        begin
          EndKeyCommand(True);
          FocusInside;
        end;
      VK_ESCAPE:
        begin
          EndKeyCommand(False);
          FocusInside;
        end;
    end;

    if (DeltaX <> 0) or (DeltaY <> 0) then
    begin
      if FKeyCommand = mcMove then
        SetBounds(Left + DeltaX, Top + DeltaY, Width, Height)
      else
      begin
        var NewWidth := Width + DeltaX;
        var NewHeight := Height + DeltaY;
        Constrain(NewWidth, NewHeight);
        SetBounds(Left, Top, NewWidth, NewHeight);
      end;
    end;

    Key := 0;
    Exit;
  end;

  { 최소화한 창이 포커스를 쥐고 있을 때 Enter: 되돌린다 }
  if (Key = VK_RETURN) and (FState = wsMinimized) then
  begin
    Key := 0;
    RestoreChild;
  end;
end;

procedure TMdiChildFrame.EndKeyCommand(AKeep: Boolean);
begin
  if not FKeyActive then
    Exit;

  FKeyActive := False;
  if not AKeep then
    BoundsRect := FKeyStart;
end;

function TMdiChildFrame.CommandEnabled(ACommand: TMdiCommand): Boolean;
begin
  Result := False;
  if not Assigned(FForm) then
    Exit;

  { 대화상자·도구 창 테두리에는 최소화·최대화가 없다(UpdateChrome 의 버튼과 같은 규칙) }
  var Icons := FForm.BorderIcons;
  if FForm.BorderStyle in [bsDialog, bsToolWindow, bsSizeToolWin] then
    Icons := Icons - [biMinimize, biMaximize];

  case ACommand of
    mcRestore: Result := FState <> wsNormal;
    mcMove: Result := FState <> wsMaximized;
    mcSize: Result := IsSizable;
    mcMinimize: Result := (biMinimize in Icons) and (FState <> wsMinimized);
    mcMaximize: Result := (biMaximize in Icons) and (FState <> wsMaximized);
    mcClose, mcNext: Result := True;
  end;
end;

procedure TMdiChildFrame.Command(ACommand: TMdiCommand);
begin
  if not Assigned(FClient) or not CommandEnabled(ACommand) then
    Exit;

  case ACommand of
    mcRestore: RestoreChild;
    mcMove, mcSize:
      begin
        FClient.Activate(Self, False);
        FKeyCommand := ACommand;
        FKeyStart := BoundsRect;
        FKeyActive := True;
        { 화살표 글쇠를 틀이 받는다 }
        SetFocus;
      end;
    mcMinimize: State := wsMinimized;
    mcMaximize: State := wsMaximized;
    mcClose: CloseChild;
    mcNext: FClient.ActivateNext(Self);
  end;
end;

procedure TMdiChildFrame.RestoreChild;
begin
  { Windows 의 SC_RESTORE: 최대화했다가 최소화한 창은 최대화로 돌아간다 }
  if (FState = wsMinimized) and (FBeforeIcon = wsMaximized) and CommandEnabled(mcMaximize) then
    State := wsMaximized
  else
    State := wsNormal;
end;

procedure TMdiChildFrame.ToggleMaximized;
begin
  if FState = wsMaximized then
    State := wsNormal
  else
    State := wsMaximized;
end;

procedure TMdiChildFrame.SetState(AValue: TWindowState);
begin
  if (FState = AValue) or not Assigned(FClient) then
    Exit;

  FClient.FrameStateAsked(Self, AValue);
end;

procedure TMdiChildFrame.FormSizeAsked(AWidth, AHeight: Integer);
begin
  var NewWidth := AWidth + 2 * NormalBorder;
  var NewHeight := AHeight + 2 * NormalBorder + NormalCaption;
  Constrain(NewWidth, NewHeight);

  if FState = wsNormal then
  begin
    SetBounds(Left, Top, NewWidth, NewHeight);
    Exit;
  end;

  { 최대화·최소화 중: 돌아올 크기가 바뀐다 }
  FRestoreBounds.Right := FRestoreBounds.Left + NewWidth;
  FRestoreBounds.Bottom := FRestoreBounds.Top + NewHeight;
end;

procedure TMdiChildFrame.FormBoundsAsked(ALeft, ATop, AWidth, AHeight: Integer);
begin
  var NewWidth := AWidth + 2 * NormalBorder;
  var NewHeight := AHeight + 2 * NormalBorder + NormalCaption;
  Constrain(NewWidth, NewHeight);
  var Asked := Bounds(ALeft, ATop, NewWidth, NewHeight);

  { 최대화·최소화 중: 돌아올 자리가 바뀐다 }
  if FState = wsNormal then
    BoundsRect := Asked
  else
    FRestoreBounds := Asked;
end;

procedure TMdiChildFrame.CloseChild;
begin
  if not Assigned(FForm) then
    Exit;

  var CloseAction := if biMinimize in FForm.BorderIcons then caMinimize else caNone;
  var Allowed := False;
  { 닫기는 치던 데이터 칸을 확인하지도 쓰지도 않는다. 닫지 않으면 칸이 그대로 남는다 }
  var GivingUp := Vcl.Base.Controls.BeginGiveUp(WindowControl);
  try
    Allowed := FForm.CloseQuery;
    if Allowed then
    begin
      TFormAccess(FForm).DoClose(CloseAction);
    end;
  finally
    Vcl.Base.Controls.EndGiveUp(GivingUp);
  end;

  if not Allowed then
    Exit;

  { OnClose 가 폼을 풀었을 수 있다 }
  if not Assigned(FForm) then
    Exit;

  case CloseAction of
    caFree:
      begin
        FForm.DropAllTyped;
        FForm.Release;
      end;
    caMinimize: State := wsMinimized;
    caHide:
      begin
        FForm.DropAllTyped;
        FForm.Hide;
      end;
  end;
end;

{$ENDREGION}

{$REGION 'TMdiClient'}

constructor TMdiClient.Create(AOwner: TComponent);
begin
  inherited;

  FOrder := TList<TMdiChildFrame>.Create;
  FStack := TList<TMdiChildFrame>.Create;
  FCreated := TList<TMdiChildFrame>.Create;
  FOptions := [mdoIconsFollowResize];
  FWindowMenuItems := TList<TMenuItem>.Create;
  FMergedItems := TList<TMenuItem>.Create;
  FMergedHidden := TList<TMenuItem>.Create;

  ControlStyle := ControlStyle + [csAcceptsControls];
  { 자식 창이 막대 자리를 덮지 않게 막대를 따로 올린다 }
  ScrollBarWindowed := True;
  ScrollBarVisible := sbvBoth;
  { 넘친 창이 있다는 것이 늘 보여야 한다 }
  ScrollBarAutoHide := False;
  TabStop := True;
  Align := alClient;
end;

destructor TMdiClient.Destroy;
begin
  { 틀들은 이 컨트롤의 것이라 뒤따라 풀린다 — 그때 이 목록들을 찾지 않게 먼저 끊는다 }
  for var Frame in FCreated do
    Frame.FClient := nil;

  { 합쳐 둔 자식의 메뉴는 제 막대로 돌려보낸다 }
  UnmergeMenu;
  FreeAndNil(FMergedItems);
  FreeAndNil(FMergedHidden);
  FreeAndNil(FWindowMenuItems);
  FreeAndNil(FCreated);
  FreeAndNil(FStack);
  FreeAndNil(FOrder);

  inherited;
end;

function TMdiClient.FocusOnClick: Boolean;
begin
  Result := False;
end;

function TMdiClient.KeepsTab: Boolean;
begin
  Result := True;
end;

function TMdiClient.GetChildCount: Integer;
begin
  Result := 0;
  for var Frame in FOrder do
    if Frame.Visible then
      Inc(Result);
end;

function TMdiClient.GetChild(AIndex: Integer): TMdiChildFrame;
begin
  var Remaining := AIndex;
  for var Frame in FOrder do
    if Frame.Visible then
    begin
      if Remaining = 0 then
        Exit(Frame);
      Dec(Remaining);
    end;

  raise EListError.CreateFmt('List index out of bounds (%d)', [AIndex]);
end;

function TMdiClient.GetStacked(AIndex: Integer): TMdiChildFrame;
begin
  var Remaining := AIndex;
  for var Frame in FStack do
    if Frame.Visible then
    begin
      if Remaining = 0 then
        Exit(Frame);
      Dec(Remaining);
    end;

  raise EListError.CreateFmt('List index out of bounds (%d)', [AIndex]);
end;

function TMdiClient.TopVisible(AExcept: TMdiChildFrame): TMdiChildFrame;
begin
  for var Frame in FStack do
    if Frame.Visible and (Frame <> AExcept) then
      Exit(Frame);

  Result := nil;
end;

procedure TMdiClient.ToBottom(AFrame: TMdiChildFrame);
begin
  FStack.Remove(AFrame);
  FStack.Add(AFrame);
  AFrame.SendToBack;
end;

procedure TMdiClient.Changed;
begin
  if Assigned(FOnActiveChanged) and not (csDestroying in ComponentState) then
    FOnActiveChanged(Self);
end;

function TMdiClient.ZoomedFrame: TMdiChildFrame;
begin
  Result := MaximizedFrame;
end;

procedure TMdiClient.Unzoom;
begin
  var Zoomed := MaximizedFrame;
  if Assigned(Zoomed) then
    ApplyState(Zoomed, Zoomed.FBeforeZoom);
end;

procedure TMdiClient.Notification(AComponent: TComponent; AOperation: TOperation);
begin
  inherited;

  { 메뉴를 합쳐 둔 자식의 막대가 먼저 간다 — 돌려보낼 곳이 없으니 옮겨 온 항목을 푼다 }
  if (AOperation = opRemove) and (AComponent = FMergedFrom) then
  begin
    FMergedFrom := nil;
    UnmergeMenu;
  end;

  if (AOperation = opRemove) and (AComponent = FMenuBar) then
  begin
    { 옮겨 온 항목은 막대와 함께 풀린다 }
    if Assigned(FMergedItems) then
    begin
      FMergedItems.Clear;
      FMergedHidden.Clear;
    end;
    FMenuBar := nil;
    FBarSystem := nil;
    FBarMinimize := nil;
    FBarRestore := nil;
    FBarClose := nil;
  end;
end;

function TMdiClient.FrameOf(AForm: TCustomWinForm): TMdiChildFrame;
begin
  for var Frame in FCreated do
    if Frame.Form = AForm then
      Exit(Frame);

  Result := nil;
end;

function TMdiClient.MaximizedFrame: TMdiChildFrame;
begin
  for var Frame in FOrder do
    if Frame.Visible and (Frame.State = wsMaximized) then
      Exit(Frame);

  Result := nil;
end;

function TMdiClient.HasMinimized: Boolean;
begin
  for var Frame in FOrder do
    if Frame.Visible and (Frame.State = wsMinimized) then
      Exit(True);

  Result := False;
end;

function TMdiClient.IconHeight: Integer;
begin
  Result := MDI_CAPTION_HEIGHT;
end;

procedure TMdiClient.StripsToFront;
begin
  for var I := ControlCount - 1 downto 0 do
    if Controls[I] is TScrollStrip then
      Controls[I].BringToFront;
end;

procedure TMdiClient.DoPaintD2D(ACanvas: TD2DCanvas);
begin
  D2D.FillRect(ClientRect, Theme('bg.tertiary'));

  if Assigned(FBackground) and not FBackground.Picture.Empty and not BackgroundCovered then
    FBackground.Paint(ACanvas.CurrentTarget, ACanvas.DeviceGeneration, TRectF.Create(ClientRect));
end;

function TMdiClient.BackgroundCovered: Boolean;
begin
  var Zoomed := MaximizedFrame;
  Result := Assigned(Zoomed) and (Zoomed.Left <= 0) and (Zoomed.Top <= 0) and
    (Zoomed.Left + Zoomed.Width >= ClientWidth) and (Zoomed.Top + Zoomed.Height >= ClientHeight);
end;

procedure TMdiClient.SetBackground(AValue: TMdiBackground);
begin
  FBackground := AValue;
  Invalidate;
end;

function TMdiClient.Adopt(AForm: TCustomWinForm): TMdiChildFrame;
begin
  Result := FrameOf(AForm);
  if Assigned(Result) then
    Exit;

  { 틀 안의 폼 크기 = 폼이 정한 크기 }
  var FormWidth: Integer := Round(AForm.Width);
  var FormHeight: Integer := Round(AForm.Height);
  var FormLeft: Integer := Round(AForm.Left);
  var FormTop: Integer := Round(AForm.Top);

  Inc(FArranging);
  try
    Result := TMdiChildFrame.CreateFor(Self, AForm);
    Result.FAsked := AForm.WindowState;
    Result.Visible := False;

    var FrameWidth := FormWidth + 2 * Result.NormalBorder;
    var FrameHeight := FormHeight + 2 * Result.NormalBorder + Result.NormalCaption;
    Result.Constrain(FrameWidth, FrameHeight);
    Result.SetBounds(FormLeft, FormTop, FrameWidth, FrameHeight);
    Result.Parent := Self;
    FCreated.Add(Result);
    FOrder.Add(Result);
    FStack.Add(Result);

    Result.FPlacingForm := True;
    try
      AForm.Parent := Result;
      AForm.Visible := True;
    finally
      Result.FPlacingForm := False;
    end;

    { 델파이: 자식 폼의 메뉴는 자식 창 안에 보이지 않는다 — 활성일 때 메인 메뉴에 합쳐진다.
      메인 폼에 메뉴 막대가 없으면 합칠 곳이 없으니 그대로 둔다 }
    var OwnBar := ChildMenuBar(Result);
    if Assigned(OwnBar) and OwnBar.Visible and HostsChrome then
    begin
      OwnBar.Visible := False;
      Result.FHiddenBar := OwnBar;
      OwnBar.FreeNotification(Result);
    end;

    { 보이기 전에 자리와 크기가 정해진다 — 기본 크기로 떴다가 바뀌는 일이 없다 }
    PlaceNew(Result);
    Inc(FPlaced);

    Result.FRestoreBounds := Result.BoundsRect;
    Result.UpdateChrome;
  finally
    Dec(FArranging);
  end;
end;

procedure TMdiClient.ShowChild(AFrame: TMdiChildFrame);
begin
  if AFrame.Visible then
  begin
    Activate(AFrame);
    Exit;
  end;

  var Asked := AFrame.FAsked;
  AFrame.FAsked := wsNormal;

  { Windows: 새 창이 뜨면 최대화가 풀린다. mdoKeepMaximized 면 새 창이 최대화를 이어받는다 —
    어느 쪽이든 보이기 전에 정해져, 풀렸다가 다시 커지는 모습이 없다 }
  if (Asked = wsNormal) and (mdoKeepMaximized in FOptions) and Assigned(MaximizedFrame) and
    AFrame.CommandEnabled(mcMaximize) then
    Asked := wsMaximized;

  Unzoom;
  if Asked = wsMaximized then
    ApplyState(AFrame, wsMaximized);

  AFrame.Visible := True;
  if Assigned(AFrame.Form) then
    TFormAccess(AFrame.Form).DoShow;

  Activate(AFrame);

  if Asked = wsMinimized then
    FrameStateAsked(AFrame, wsMinimized);

  UpdateExtents;
  RefreshWindowMenu;
  UpdateBarChrome;
  Changed;
end;

procedure TMdiClient.HideChild(AFrame: TMdiChildFrame);
begin
  if not AFrame.Visible then
    Exit;

  var WasActive := FActive = AFrame;
  var WasMaximized := AFrame.State = wsMaximized;

  if AFrame.FKeyActive then
    AFrame.EndKeyCommand(True);
  if WasMaximized then
    ApplyState(AFrame, wsNormal);
  AFrame.Visible := False;

  if WasActive then
  begin
    FActive := nil;
    if Assigned(AFrame.Form) then
      TFormAccess(AFrame.Form).Deactivate;

    { 바로 뒤에 있던 창이 활성이 된다 }
    var Following := TopVisible(AFrame);

    if Assigned(Following) then
    begin
      if WasMaximized and Following.CommandEnabled(mcMaximize) then
        ApplyState(Following, wsMaximized);
      Activate(Following);
    end
    else
    begin
      { 남은 창이 없다 — 숨은 컨트롤에 포커스를 두지 않는다 }
      var Window := WindowControl;
      if Assigned(Window) and Assigned(Window.FocusedControl) and AFrame.HoldsControl(Window.FocusedControl) then
        SetFocus;
    end;
  end;

  UpdateExtents;
  RefreshWindowMenu;
  UpdateBarChrome;
  Changed;
  if Assigned(AFrame.Form) then
    TFormAccess(AFrame.Form).DoHide;
  if WasActive and not Assigned(FActive) then
    Screen.ActiveFormChanged(GetParentForm(Self));
end;

procedure TMdiClient.FrameGone(AFrame: TMdiChildFrame);
begin
  if not Assigned(FOrder) then
    Exit;

  var WasActive := FActive = AFrame;
  var WasMaximized := AFrame.Visible and (AFrame.State = wsMaximized);

  FOrder.Remove(AFrame);
  FStack.Remove(AFrame);
  FCreated.Remove(AFrame);
  if FSystemTarget = AFrame then
    FSystemTarget := nil;

  if csDestroying in ComponentState then
    Exit;

  if WasActive then
  begin
    FActive := nil;

    { 바로 뒤에 있던 창이 활성이 된다. 닫힌 창이 최대화였으면 그 창이 최대화를 이어받는다 }
    var Following := TopVisible(AFrame);

    if Assigned(Following) then
    begin
      if WasMaximized and Following.CommandEnabled(mcMaximize) then
        ApplyState(Following, wsMaximized);
      Activate(Following);
    end
    else
    begin
      var Window := WindowControl;
      if Assigned(Window) and Assigned(Window.FocusedControl) and AFrame.HoldsControl(Window.FocusedControl) then
        SetFocus;
    end;
  end;

  UpdateExtents;
  RefreshWindowMenu;
  UpdateBarChrome;
  Changed;
  Invalidate;
  if WasActive and not Assigned(FActive) then
    Screen.ActiveFormChanged(GetParentForm(Self));
end;

procedure TMdiClient.Activate(AFrame: TMdiChildFrame; AFocus: Boolean);
begin
  if not Assigned(AFrame) or not AFrame.Visible then
    Exit;

  var Old := FActive;

  if Old <> AFrame then
  begin
    FActive := AFrame;
    FOrder.Remove(AFrame);
    FOrder.Insert(0, AFrame);

    { Windows(실측): 창 메뉴에 보이는 것은 앞의 아홉뿐이라, 그 뒤의 창이 활성이 되면 아홉째 창과 자리를 바꾼다 —
      한 번 바뀐 자리는 그대로 남는다 }
    var Listed := ListedFrames;
    if Length(Listed) > 9 then
    begin
      var Position := FCreated.IndexOf(AFrame);
      var Ninth := FCreated.IndexOf(Listed[8]);
      if Position > Ninth then
        FCreated.Exchange(Position, Ninth);
    end;

    if Assigned(Old) and Old.FKeyActive then
      Old.EndKeyCommand(True);

    { 최대화는 활성 창을 따라간다(Windows 의 MDI): 앞의 창은 최대화하기 전 상태로 돌아가고 — 최소화했던 창이면
      다시 아이콘이 된다 — 새 창이 최대화된다. 최대화할 수 없는 창이면 풀리기만 한다 }
    if Assigned(Old) and Old.Visible and (Old.State = wsMaximized) then
    begin
      ApplyState(Old, Old.FBeforeZoom);
      if AFrame.CommandEnabled(mcMaximize) then
        ApplyState(AFrame, wsMaximized);
    end;
  end;

  FStack.Remove(AFrame);
  FStack.Insert(0, AFrame);
  AFrame.BringToFront;
  StripsToFront;

  if Old <> AFrame then
  begin
    if Assigned(Old) then
    begin
      Old.UpdateChrome;
      if Assigned(Old.Form) then
        TFormAccess(Old.Form).Deactivate;
    end;
    AFrame.UpdateChrome;
  end;

  if AFocus then
    AFrame.FocusInside;

  if Old <> AFrame then
  begin
    if Assigned(AFrame.Form) then
      TFormAccess(AFrame.Form).Activate;
    RefreshWindowMenu;
    UpdateBarChrome;
    Changed;
    if Assigned(AFrame.Form) then
      Screen.ActiveFormChanged(AFrame.Form);
  end;
end;

procedure TMdiClient.ActivateNext(AFrom: TMdiChildFrame);
begin
  { Windows 의 WM_MDINEXT: 겹침 순서에서 기준 창 — 보통 활성 창, 시스템 메뉴의 「다음」이면 그 메뉴의 창 —
    바로 뒤의 창이 올라오고, 기준 창은 맨 뒤로 간다 }
  var Front := AFrom;
  if not Assigned(Front) then
    Front := FActive;
  if not Assigned(Front) or not Front.Visible then
  begin
    Activate(TopVisible(nil));
    Exit;
  end;

  var Following: TMdiChildFrame := nil;
  var Passed := False;
  for var Frame in FStack do
    if Frame.Visible then
    begin
      if Passed then
      begin
        Following := Frame;
        Break;
      end;
      Passed := Frame = Front;
    end;

  { 활성 창이 맨 뒤에 있으면(최소화한 창) 맨 위 창으로 돈다 }
  if not Assigned(Following) then
    Following := TopVisible(Front);
  if not Assigned(Following) then
    Exit;

  Activate(Following);
  ToBottom(Front);
end;

procedure TMdiClient.ActivatePrevious;
begin
  { 겹침 순서에서 활성 창 바로 앞의 창 — 활성 창이 맨 위면 맨 뒤의 창이 맨 앞으로 온다 }
  var Front := FActive;
  if not Assigned(Front) or not Front.Visible then
  begin
    Activate(TopVisible(nil));
    Exit;
  end;

  var Before: TMdiChildFrame := nil;
  var Last: TMdiChildFrame := nil;
  var Passed := False;
  for var Frame in FStack do
    if Frame.Visible then
    begin
      if Frame = Front then
        Passed := True
      else if not Passed then
        Before := Frame;
      if Frame <> Front then
        Last := Frame;
    end;

  if not Assigned(Before) then
    Before := Last;
  if Assigned(Before) then
    Activate(Before);
end;

procedure TMdiClient.ApplyState(AFrame: TMdiChildFrame; AState: TWindowState);
begin
  if AFrame.FState = AState then
    Exit;

  Inc(FArranging);
  try
    if AFrame.FState = wsNormal then
      AFrame.FRestoreBounds := AFrame.BoundsRect;

    case AState of
      wsMaximized: AFrame.FBeforeZoom := AFrame.FState;
      wsMinimized: AFrame.FBeforeIcon := AFrame.FState;
    end;

    AFrame.FState := AState;

    case AState of
      wsNormal:
        AFrame.BoundsRect := AFrame.FRestoreBounds;
      wsMaximized:
        AFrame.SetBounds(0, 0, ClientWidth, ClientHeight);
      wsMinimized:
        PlaceIcon(AFrame);
    end;

    AFrame.UpdateChrome;
  finally
    Dec(FArranging);
  end;
end;

procedure TMdiClient.FrameStateAsked(AFrame: TMdiChildFrame; AState: TWindowState);
begin
  { 이미 그 상태면 아무 일도 없다 — 활성 창도 겹침 순서도 그대로다(Windows 실측) }
  if AFrame.FState = AState then
    Exit;

  var WasActive := FActive = AFrame;

  if AFrame.FKeyActive then
    AFrame.EndKeyCommand(True);

  case AState of
    wsMaximized:
      begin
        { 최대화한 창은 하나뿐이다 }
        var Zoomed := MaximizedFrame;
        if Assigned(Zoomed) and (Zoomed <> AFrame) then
          ApplyState(Zoomed, Zoomed.FBeforeZoom);
        ApplyState(AFrame, wsMaximized);
        if AFrame.Visible then
          Activate(AFrame);
      end;
    wsNormal:
      begin
        ApplyState(AFrame, wsNormal);
        { 되돌린 창이 활성 창이 된다 }
        if AFrame.Visible then
          Activate(AFrame);
      end;
    wsMinimized:
      begin
        { Windows(실측): 최소화한 창은 겹침 순서의 맨 뒤로 가고, 활성 창이었으면 맨 위에 남은 창이 활성이 된다 —
          모두 최소화되어 있어도 그렇다(그 창은 아이콘인 채 활성이다) }
        ApplyState(AFrame, wsMinimized);
        ToBottom(AFrame);
        if WasActive and AFrame.Visible then
        begin
          var Following := TopVisible(nil);
          if Assigned(Following) and (Following <> AFrame) then
            Activate(Following)
          else
            AFrame.FocusInside;
        end;
      end;
  end;

  UpdateExtents;
  RefreshWindowMenu;
  UpdateBarChrome;
  Changed;
  Invalidate;
end;

procedure TMdiClient.PlaceIcon(AFrame: TMdiChildFrame);
begin
  { 아래 왼쪽부터 오른쪽으로, 다 차면 윗줄로 — 다른 아이콘과 겹치지 않는 첫 자리 }
  var PerRow := Max(1, ClientWidth div MDI_ICON_WIDTH);
  var Slot := 0;

  while True do
  begin
    var Place := Bounds((Slot mod PerRow) * MDI_ICON_WIDTH, ClientHeight - (Slot div PerRow + 1) * IconHeight,
      MDI_ICON_WIDTH, IconHeight);
    var Taken := False;

    for var Frame in FCreated do
      if (Frame <> AFrame) and Frame.Visible and (Frame.State = wsMinimized) and
        (Frame.Left < Place.Right) and (Frame.Left + Frame.Width > Place.Left) and
        (Frame.Top < Place.Bottom) and (Frame.Top + Frame.Height > Place.Top) then
      begin
        Taken := True;
        Break;
      end;

    if not Taken then
    begin
      AFrame.BoundsRect := Place;
      Exit;
    end;

    Inc(Slot);
  end;
end;

procedure TMdiClient.CascadeMetrics(out ASpacing, ASteps, AWidth, AHeight: Integer);
begin
  { Windows 의 셈(실측): 한 계단 = 캡션 + 테두리 - 1, 계단 수 = 높이 / (계단 × 3), 창의 크기 = 영역 - 계단 수 × 계단.
    최소화한 창이 있으면 아이콘 한 줄만큼 높이를 뺀다 }
  ASpacing := MDI_CAPTION_HEIGHT + MDI_BORDER - 1;

  var AreaHeight := ClientHeight;
  if HasMinimized and (AreaHeight - IconHeight >= ASpacing) then
    Dec(AreaHeight, IconHeight);

  ASteps := Max(0, AreaHeight div (3 * ASpacing));
  AWidth := Max(MDI_MIN_WIDTH, ClientWidth - ASteps * ASpacing);
  AHeight := Max(2 * MDI_BORDER + MDI_CAPTION_HEIGHT, AreaHeight - ASteps * ASpacing);
end;

procedure TMdiClient.PlaceNew(AFrame: TMdiChildFrame);
var
  Spacing, Steps, CascadeWidth, CascadeHeight: Integer;
begin
  CascadeMetrics(Spacing, Steps, CascadeWidth, CascadeHeight);

  var Offset := Spacing * (FPlaced mod (Steps + 1));
  var Place := AFrame.BoundsRect;
  var Position := if Assigned(AFrame.Form) then AFrame.Form.Position else poDefaultPosOnly;

  { 폼 파일의 StartPosition 이 먼저다: 디자인한 자리(DesignedLeft·DesignedTop), 가운데 }
  if Assigned(AFrame.Form) then
    case AFrame.Form.StartPosition of
      spDesigned:
        begin
          Position := poDesigned;
          if (AFrame.Form.DesignedLeft <> 0) or (AFrame.Form.DesignedTop <> 0) then
            Place := Bounds(AFrame.Form.DesignedLeft, AFrame.Form.DesignedTop, Place.Width, Place.Height);
        end;
      spScreenCenter:
        Position := poMainFormCenter;
    end;

  case Position of
    { 디자인한 자리와 크기 그대로 }
    poDesigned: ;
    { Windows 가 주는 자리(계단식)와 크기 }
    poDefault: Place := Bounds(Offset, Offset, CascadeWidth, CascadeHeight);
    poDefaultPosOnly: Place := Bounds(Offset, Offset, Place.Width, Place.Height);
    poDefaultSizeOnly: Place := Bounds(Place.Left, Place.Top, CascadeWidth, CascadeHeight);
  else
    { 가운데류: 화면이나 메인 창이 아니라 MDI 영역의 가운데(델파이도 메인 폼의 안쪽 기준이다) }
    Place := Bounds((ClientWidth - Place.Width) div 2, (ClientHeight - Place.Height) div 2, Place.Width, Place.Height);
  end;

  AFrame.BoundsRect := Place;
end;

function TMdiClient.Arrangeable: TArray<TMdiChildFrame>;
begin
  { 보이고 최소화하지 않은 창, 겹친 순서로 앞에서 뒤로 }
  Result := nil;
  for var Frame in FStack do
    if Frame.Visible and (Frame.State <> wsMinimized) then
      Result := Result + [Frame];
end;

procedure TMdiClient.Cascade;
var
  Spacing, Steps, CascadeWidth, CascadeHeight: Integer;
begin
  var Frames := Arrangeable;

  Inc(FArranging);
  try
    for var Frame in Frames do
      ApplyState(Frame, wsNormal);

    CascadeMetrics(Spacing, Steps, CascadeWidth, CascadeHeight);

    { 맨 뒤 창이 왼쪽 위, 활성 창이 가장 안쪽 계단 }
    for var I := 0 to High(Frames) do
    begin
      var Frame := Frames[High(Frames) - I];
      var Offset := Spacing * (I mod (Steps + 1));
      Frame.SetBounds(Offset, Offset, CascadeWidth, CascadeHeight);
    end;
  finally
    Dec(FArranging);
  end;

  ArrangeIcons;
  UpdateBarChrome;
  Changed;
end;

procedure TMdiClient.Tile(AMode: TTileMode);
begin
  var Frames := Arrangeable;
  var Total := Length(Frames);

  Inc(FArranging);
  try
    for var Frame in Frames do
      ApplyState(Frame, wsNormal);

    if Total > 0 then
    begin
      { Windows(MDITile)의 셈: 줄 수 = √개수, 칸 수 = 개수 / 줄 수, 마지막 칸이 나머지를 받는다.
        tbHorizontal 은 줄과 칸을 바꾼다 — 창이 가로로 길게 위아래로 쌓인다. }
      var Rows := Trunc(Sqrt(Total));
      var Columns := Total div Rows;
      if AMode = tbHorizontal then
      begin
        var Swap := Rows;
        Rows := Columns;
        Columns := Swap;
      end;

      var AreaHeight := ClientHeight;
      if HasMinimized and (AreaHeight > IconHeight) then
        Dec(AreaHeight, IconHeight);

      var CellWidth := ClientWidth div Columns;
      var CellHeight := AreaHeight div Rows;
      var Done := 0;
      var X := 0;

      for var I := 1 to Columns do
      begin
        if I = Columns then
        begin
          Rows := Total - Done;
          CellHeight := AreaHeight div Rows;
        end;

        var Y := 0;
        for var J := 1 to Rows do
        begin
          if Done >= Total then
            Break;
          Frames[Done].SetBounds(X, Y, CellWidth, CellHeight);
          Inc(Y, CellHeight);
          Inc(Done);
        end;

        Inc(X, CellWidth);
      end;
    end;
  finally
    Dec(FArranging);
  end;

  ArrangeIcons;
  UpdateBarChrome;
  Changed;
end;

procedure TMdiClient.ArrangeIcons;
begin
  var PerRow := Max(1, ClientWidth div MDI_ICON_WIDTH);
  var Slot := 0;

  Inc(FArranging);
  try
    for var Frame in FCreated do
      if Frame.Visible and (Frame.State = wsMinimized) then
      begin
        Frame.SetBounds((Slot mod PerRow) * MDI_ICON_WIDTH, ClientHeight - (Slot div PerRow + 1) * IconHeight,
          MDI_ICON_WIDTH, IconHeight);
        Inc(Slot);
      end;
  finally
    Dec(FArranging);
  end;

  UpdateExtents;
  Invalidate;
end;

procedure TMdiClient.ChildBoundsChanged(AChild: Vcl.Base.Controls.TControl);
begin
  inherited;

  if AChild is TMdiChildFrame then
    UpdateExtents;
end;

procedure TMdiClient.Resize;
begin
  inherited;

  if not Assigned(FOrder) then
    Exit;

  Inc(FArranging);
  try
    for var Frame in FOrder do
      if Frame.Visible and (Frame.State = wsMaximized) then
        Frame.SetBounds(0, 0, ClientWidth, ClientHeight);
  finally
    Dec(FArranging);
  end;

  { 아이콘은 아래 가장자리를 따라간다(Windows 는 그대로 둔다 — mdoIconsFollowResize) }
  if HasMinimized and (mdoIconsFollowResize in FOptions) then
    ArrangeIcons
  else
    UpdateExtents;
end;

procedure TMdiClient.UpdateExtents;
begin
  if (FArranging > 0) or FInExtents or not Assigned(FOrder) or (csDestroying in ComponentState) then
    Exit;

  FInExtents := True;
  try
    { 자식 창의 자리는 늘 보이는 영역 기준이다: 왼쪽·위로 넘친 만큼이 곧 스크롤 위치다 }
    var Area := Rect(0, 0, ClientWidth, ClientHeight);

    if not Assigned(MaximizedFrame) then
      for var Frame in FOrder do
        if Frame.Visible then
        begin
          Area.Left := Min(Area.Left, Frame.Left);
          Area.Top := Min(Area.Top, Frame.Top);
          Area.Right := Max(Area.Right, Frame.Left + Frame.Width);
          Area.Bottom := Max(Area.Bottom, Frame.Top + Frame.Height);
        end;

    SetContentSize(Area.Width, Area.Height);
    ScrollLeft := -Area.Left;
    ScrollTop := -Area.Top;
    FLastScrollLeft := ScrollLeft;
    FLastScrollTop := ScrollTop;
    UpdateScrollStrips;
    StripsToFront;
  finally
    FInExtents := False;
  end;
end;

procedure TMdiClient.Scrolled;
begin
  inherited;

  if FInExtents or not Assigned(FOrder) then
    Exit;

  var DeltaX := FLastScrollLeft - ScrollLeft;
  var DeltaY := FLastScrollTop - ScrollTop;
  FLastScrollLeft := ScrollLeft;
  FLastScrollTop := ScrollTop;

  if (DeltaX = 0) and (DeltaY = 0) then
    Exit;

  Inc(FArranging);
  try
    for var Frame in FOrder do
      if Frame.Visible then
        Frame.SetBounds(Frame.Left + DeltaX, Frame.Top + DeltaY, Frame.Width, Frame.Height);
  finally
    Dec(FArranging);
  end;

  { 막대를 끄는 동안에는 범위를 다시 재지 않는다 — 끌던 손잡이의 기준이 바뀐다 }
  if not IsScrollDragging then
    UpdateExtents;
end;

function TMdiClient.ListedFrames: TArray<TMdiChildFrame>;
begin
  Result := nil;
  for var Frame in FCreated do
    if Frame.Visible then
      Result := Result + [Frame];
end;

function TMdiClient.Listed: TArray<TMdiChildFrame>;
begin
  Result := ListedFrames;
end;

function TMdiClient.WindowMenuProc(APosition: Integer): TMenuClickEvent;
begin
  { 주의: 반복문 안에서 만들면 모든 항목이 마지막 번호를 본다 — 번호를 인자로 받는 여기서 만든다 }
  Result :=
    procedure(ASender: TObject)
    begin
      var Frames := ListedFrames;
      if APosition > High(Frames) then
        Exit;

      Activate(Frames[APosition]);
    end;
end;

procedure TMdiClient.MoreItemClick(ASender: TObject);
begin
  if Assigned(FOnMoreWindows) then
    FOnMoreWindows(Self);
end;

procedure TMdiClient.SetWindowMenu(AValue: TMenuItem);
begin
  if FWindowMenu = AValue then
    Exit;

  { 옛 항목 아래에 붙인 목록을 걷는다 }
  if Assigned(FWindowMenu) then
  begin
    for var Item in FWindowMenuItems do
      Item.Free;
    FWindowMenuItems.Clear;
    FMoreItem := nil;
  end;

  FWindowMenu := AValue;
  RefreshWindowMenu;
end;

procedure TMdiClient.RefreshWindowMenu;
begin
  if not Assigned(FWindowMenu) or not Assigned(FCreated) or (csDestroying in ComponentState) then
    Exit;

  var Frames := ListedFrames;
  if (Length(Frames) = 0) and (FWindowMenuItems.Count = 0) then
    Exit;

  { Windows 가 창 메뉴 끝에 붙이는 것: 구분선, 「&1 제목」 … 「&9 제목」, 아홉을 넘으면 「기타 창」.
    항목은 한 번 만들어 두고 보이기만 바꾼다 — 목록의 항목을 누르는 중에 그 항목을 풀지 않는다 }
  if FWindowMenuItems.Count = 0 then
  begin
    FWindowMenuItems.Add(FWindowMenu.AddSeparator);
    for var I := 0 to 8 do
      FWindowMenuItems.Add(FWindowMenu.AddItem(' ', WindowMenuProc(I)));
    FMoreItem := FWindowMenu.AddItem(SLangDef('mdi.more_windows', '기타 창(&M)...'));
    FMoreItem.OnClick := MoreItemClick;
    FWindowMenuItems.Add(FMoreItem);
  end;

  FWindowMenuItems[0].Visible := Length(Frames) > 0;
  FMoreItem.Visible := Length(Frames) > 9;

  { 목록은 만든 순서다. 아홉을 넘으면 활성 창이 늘 앞의 아홉 안에 있다(Activate 가 아홉째와 자리를 바꾼다) }
  for var I := 0 to 8 do
  begin
    var Item := FWindowMenuItems[I + 1];
    Item.Visible := I <= High(Frames);
    if not Item.Visible then
      Continue;

    var Frame := Frames[I];
    var Title := if Assigned(Frame.Form) then Frame.Form.Caption else '';
    Item.Caption := Format('&%d %s', [I + 1, Title]);
    Item.Checked := Frame = FActive;
  end;
end;

{ ---- 시스템 메뉴와, 최대화한 창이 메뉴 막대에 올리는 것 ---- }

function TMdiClient.FindMenuBar: TMenuBar;
begin
  Result := nil;

  { 창 메뉴가 있는 막대가 메인 메뉴다 }
  if Assigned(FWindowMenu) then
  begin
    var Item := FWindowMenu;
    while Assigned(Item.Parent) and not Item.Parent.IsRoot do
      Item := Item.Parent;

    if Item.Collection is TMenuItems then
    begin
      var Holder := TMenuItems(Item.Collection).OwnerComponent;
      if Holder is TMenuBar then
        Exit(TMenuBar(Holder));
    end;
  end;

  { 아니면 메인 폼의 첫 메뉴 막대 }
  if Assigned(Owner) then
    for var I := 0 to Owner.ComponentCount - 1 do
      if (Owner.Components[I] is TMenuBar) and TMenuBar(Owner.Components[I]).Visible then
        Exit(TMenuBar(Owner.Components[I]));
end;

function TMdiClient.HostsChrome: Boolean;
begin
  if not Assigned(FMenuBar) and not (csDestroying in ComponentState) then
  begin
    FMenuBar := FindMenuBar;
    if Assigned(FMenuBar) then
      FMenuBar.FreeNotification(Self);
  end;

  Result := Assigned(FMenuBar);
end;

procedure TMdiClient.SyncSystemItems(AItems: TMenuItems; AFrame: TMdiChildFrame);
const
  KEYS: array[TMdiCommand] of string = ('mdi.restore', 'mdi.move', 'mdi.size', 'mdi.minimize', 'mdi.maximize',
    'mdi.close', 'mdi.next');
  DEFAULTS: array[TMdiCommand] of string = ('이전 크기로(&R)', '이동(&M)', '크기 조정(&S)', '최소화(&N)', '최대화(&X)',
    '닫기(&C)', '다음(&T)');
  KEYS_SHOWN: array[TMdiCommand] of string = ('', '', '', '', '', 'Ctrl+F4', 'Ctrl+F6');
begin
  { Windows 의 MDI 자식 시스템 메뉴: 이전 크기로·이동·크기 조정·최소화·최대화 | 닫기 Ctrl+F4 | 다음 Ctrl+F6.
    항목은 한 번만 만든다 — 누르는 중에 풀리지 않게 }
  if AItems.Count = 0 then
    for var Command := Low(TMdiCommand) to High(TMdiCommand) do
    begin
      if Command in [mcClose, mcNext] then
        AItems.Add.Caption := '-';

      var Item := AItems.Add;
      Item.Caption := SLangDef(KEYS[Command], DEFAULTS[Command]);
      { 글쇠는 폼이 받는다(WM_KEYDOWN) — 여기는 보여 주기만 한다 }
      Item.Shortcut := KEYS_SHOWN[Command];
      Item.Tag := Ord(Command) + 1;
      Item.OnClick := SystemItemClick;
      Item.FinishesEdit := False;
    end;

  for var Item in AItems do
    if Item.Tag > 0 then
      Item.Enabled := Assigned(AFrame) and AFrame.CommandEnabled(TMdiCommand(Item.Tag - 1));
end;

procedure TMdiClient.FillSystemMenu(AItems: TMenuItems; AFrame: TMdiChildFrame);
begin
  SyncSystemItems(AItems, AFrame);
end;

procedure TMdiClient.SystemItemClick(ASender: TObject);
begin
  var Target := FSystemTarget;
  FSystemTarget := nil;

  { 메뉴 막대에 올라간 것은 활성(최대화한) 창의 것이다 }
  if not Assigned(Target) or not FCreated.Contains(Target) then
    Target := FActive;

  if Assigned(Target) and (ASender is TMenuItem) and (TMenuItem(ASender).Tag > 0) then
    Target.Command(TMdiCommand(TMenuItem(ASender).Tag - 1));
end;

procedure TMdiClient.PopupSystemMenu(AFrame: TMdiChildFrame; const AScreenPoint: TPoint);
begin
  if not Assigned(AFrame) then
    Exit;

  if not Assigned(FSystemMenu) then
    FSystemMenu := TPopupMenu.Create(Self);

  SyncSystemItems(FSystemMenu.Items, AFrame);
  FSystemTarget := AFrame;
  FSystemMenu.Popup(AScreenPoint.X, AScreenPoint.Y);
end;

procedure TMdiClient.UpdateBarChrome;
const
  { 메뉴 막대의 항목은 글자다: 창 그림, 최소화, 이전 크기로, 닫기 }
  GLYPH_SYSTEM = #$25A3;
  GLYPH_MINIMIZE = #$2013;
  GLYPH_RESTORE = #$2750;
  GLYPH_CLOSE = #$2715;

  function MakeButton(const AGlyph: string; ACommand: TMdiCommand; AAtRight: Boolean): TMenuItem;
  begin
    Result := FMenuBar.Items.Add;
    Result.Caption := AGlyph;
    Result.Tag := Ord(ACommand) + 1;
    Result.OnClick := SystemItemClick;
    Result.FinishesEdit := False;
    Result.RightAligned := AAtRight;
  end;

begin
  if (FArranging > 0) or not Assigned(FCreated) or (csDestroying in ComponentState) then
    Exit;

  MergeMenu;

  var Zoomed := MaximizedFrame;
  if not Assigned(Zoomed) and not Assigned(FBarSystem) then
    Exit;
  if not HostsChrome then
    Exit;

  { Windows: 최대화한 자식의 시스템 메뉴가 메뉴 막대의 맨 앞에, 최소화·이전 크기로·닫기 버튼이 맨 끝에 놓인다.
    항목은 한 번 만들어 두고 보이기만 바꾼다 }
  if not Assigned(FBarSystem) then
  begin
    { 폭이 내용에 맞는 막대에서는 오른쪽 끝이 따로 없다 — 메뉴 뒤에 이어 놓는다 }
    var Stretched := FMenuBar.Align in [alTop, alBottom, alClient];

    FBarSystem := FMenuBar.Items.Insert(0);
    FBarSystem.Caption := GLYPH_SYSTEM;
    FBarMinimize := MakeButton(GLYPH_MINIMIZE, mcMinimize, Stretched);
    FBarRestore := MakeButton(GLYPH_RESTORE, mcRestore, Stretched);
    FBarClose := MakeButton(GLYPH_CLOSE, mcClose, Stretched);
  end;

  var Shown := Assigned(Zoomed);
  var Icons: TBorderIcons := [];
  if Shown and Assigned(Zoomed.Form) then
    Icons := Zoomed.Form.BorderIcons;

  if Shown then
    SyncSystemItems(FBarSystem.Items, Zoomed);

  FBarSystem.Visible := Shown and (biSystemMenu in Icons);
  FBarMinimize.Visible := Shown and (biSystemMenu in Icons) and (biMinimize in Icons);
  FBarRestore.Visible := Shown and (biSystemMenu in Icons);
  FBarClose.Visible := Shown and (biSystemMenu in Icons);
  FBarMinimize.Hint := SLangDef('caption.minimize', '최소화');
  FBarRestore.Hint := SLangDef('caption.restore', '이전 크기로 복원');
  FBarClose.Hint := SLangDef('caption.close', '닫기');
  FMenuBar.Invalidate;
end;

{ ---- 활성 자식의 메뉴를 메인 메뉴에 합치기(델파이의 GroupIndex 규칙) ---- }

function TMdiClient.ChildMenuBar(AFrame: TMdiChildFrame): TMenuBar;
begin
  Result := nil;
  if not Assigned(AFrame) or not Assigned(AFrame.Form) or (csDestroying in AFrame.Form.ComponentState) then
    Exit;

  { 폼 바로 위에 놓인 첫 메뉴 막대가 그 폼의 메인 메뉴다 }
  var Form := AFrame.Form;
  for var I := 0 to Form.ComponentCount - 1 do
    if (Form.Components[I] is TMenuBar) and (TMenuBar(Form.Components[I]).Parent = Form) then
      Exit(TMenuBar(Form.Components[I]));
end;

procedure TMdiClient.UnmergeMenu;
begin
  if not Assigned(FMergedItems) then
    Exit;

  { 옮겨 온 차례대로 돌려보내면 원래 차례다. 돌아갈 막대가 없으면 푼다 }
  for var Item in FMergedItems do
    if Assigned(FMergedFrom) then
      Item.Collection := FMergedFrom.Items
    else
      Item.Free;
  FMergedItems.Clear;

  for var Item in FMergedHidden do
    Item.Visible := True;
  FMergedHidden.Clear;

  if Assigned(FMergedFrom) then
  begin
    FMergedFrom.RemoveFreeNotification(Self);
    FMergedFrom := nil;
  end;
end;

procedure TMdiClient.MergeMenu;
begin
  var Wanted: TMenuBar := nil;
  if Assigned(FActive) and FActive.Visible then
    Wanted := ChildMenuBar(FActive);
  if Wanted = FMergedFrom then
    Exit;

  UnmergeMenu;
  if not Assigned(Wanted) or not HostsChrome or (Wanted = FMenuBar) then
    Exit;

  FMergedFrom := Wanted;
  Wanted.FreeNotification(Self);

  var Sources: TArray<TMenuItem> := nil;
  for var I := 0 to Wanted.Items.Count - 1 do
    Sources := Sources + [Wanted.Items[I]];

  { 델파이: 같은 GroupIndex 의 메인 항목은 자식 것으로 바뀌고, 사이의 번호는 그 자리에 끼어든다 }
  for var Source in Sources do
  begin
    var Group := Source.GroupIndex;
    var Position := FMenuBar.Items.Count;

    for var I := 0 to FMenuBar.Items.Count - 1 do
    begin
      var Item := FMenuBar.Items[I];
      if Item = FBarSystem then
        Continue;

      { 오른쪽 끝의 버튼들 앞, 번호가 더 큰 항목 앞 }
      if (Item = FBarMinimize) or (Item = FBarRestore) or (Item = FBarClose) or (Item.GroupIndex > Group) then
      begin
        Position := I;
        Break;
      end;

      if (Item.GroupIndex = Group) and Item.Visible and not FMergedItems.Contains(Item) then
      begin
        Item.Visible := False;
        FMergedHidden.Add(Item);
      end;
    end;

    Source.Collection := FMenuBar.Items;
    Source.Index := Position;
    FMergedItems.Add(Source);
  end;

  FMenuBar.Invalidate;
end;

{$ENDREGION}

end.
