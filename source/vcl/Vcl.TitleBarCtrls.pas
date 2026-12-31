/// <summary>
///   Caption bar control. System buttons (minimize/maximize/close) + dynamic custom buttons.
/// </summary>
unit Vcl.TitleBarCtrls;

interface

{$REGION 'uses'}
uses
  Vcl.ItemAction,
  System.SysUtils,
  System.Classes,
  System.Generics.Collections,
  System.Types,
  Vcl.WinControls,
  Vcl.WinForms,
  Vcl.Graphics,
  Winapi.Messages,
  Winapi.Windows,
  Vcl.Bar,
  Vcl.Controls,
  Vcl.CaptionButton,
  Vcl.Direct2D,
  Vcl.ImgList,
  System.Async,          { IAliveToken - UAF guard for scheduled callbacks }
  Vcl.WinXCtrls,
  Vcl.Themes,
  Vcl.UIAProvider;
{$ENDREGION}

type

  /// <summary>Visual style of a custom caption button.</summary>
  TCaptionButtonStyle = (
    cbsButton,    // Icon/caption, simple click
    cbsDropdown,  // Arrow on the right (with a DropdownMenu)
    cbsToggle,    // Keeps the pressed state on/off
    cbsAvatar     // Color circle + initials (account) + caption + ▾ — kept at the end (so that streamed values do not shift)
  );

  /// <summary>Action preset of a custom caption button.</summary>
  TCaptionButtonAction = (
    caCustom,     // Fires OnClick
    caDropdown,   // DropdownMenu popup
    caSettings,   // Fires the form's OnCaptionSettings
    caStayOnTop   // Toggles the form's FormStyle
  );

  /// <summary>Alignment area of a custom caption button.</summary>
  TCaptionButtonAlign = (
    cbaLeft,      // Right of the menu button
    cbaRight      // Left of the system buttons
  );

  /// <summary>Item of the caption bar custom button collection.</summary>
  TCaptionButtonItem = class(TCollectionItem)
  private
    FActionLink: TItemActionLink;
    FAction: TCaptionButtonAction;
    FAlign: TCaptionButtonAlign;
    FCaption: string;
    FDropdownMenu: TPopupMenu;
    FAccessibleName: string;
    FAvatarText: string;
    FBadge: string;
    FEnabled: Boolean;
    FHint: string;
    FIconName: string;
    FImageIndex: Integer;
    FStyle: TCaptionButtonStyle;
    FStyleAssigned: Boolean;
    FVisible: Boolean;

    FOnClick: TNotifyEvent;
    procedure SetAction(AValue: TCaptionButtonAction);
    procedure SetAlign(AValue: TCaptionButtonAlign);
    procedure SetAvatarText(const AValue: string);
    procedure SetBadge(const AValue: string);
    procedure SetCaption(const AValue: string);
    procedure SetDropdownMenu(AValue: TPopupMenu);
    procedure SetEnabled(AValue: Boolean);
    procedure SetIconName(const AValue: string);
    procedure SetImageIndex(AValue: Integer);
    procedure SetStyle(AValue: TCaptionButtonStyle);
    procedure SetVisible(AValue: Boolean);
    function  GetLinkedAction: TBasicAction;
    procedure SetLinkedAction(AValue: TBasicAction);
    procedure ActionChanged;
    function ActionShownOn: TControl;
  public
    FRect: TRect;        // Runtime layout cache (computed by LayoutButtons)
    FHovered: Boolean;   // Runtime hover state
    FPressed: Boolean;   // Runtime pressed/toggle on state
    constructor Create(ACollection: TCollection); override;
    destructor Destroy; override;
    /// <summary>When a caCustom button is clicked — runs the handler if there is one, otherwise the connected
/// action.</summary>
    procedure InvokeClick;
    /// <summary>
    ///   Drop-down popup menu. When connected, the button works as a drop-down (popup on click + ▾ arrow)
    ///   automatically regardless of Action. Assigned at run time only.
    ///   TPopupMenu is not a component (TObject), so there is no automatic nil-on-free (Notification); when you
    ///   Free the popup menu, the caller is responsible for setting this property to nil (to prevent dangling).
    /// </summary>
    property DropdownMenu: TPopupMenu read FDropdownMenu write SetDropdownMenu;
    /// <summary>
    ///   Small badge text put on the button (empty string: none) — such as the key tips (1, 2, 3) when ribbon quick
    ///   access buttons are in the title bar. It is a run time indication, so it is not saved to the form file.
    ///   Colors are the theme tokens <c>keytip.bg</c>, <c>keytip.border</c>, <c>keytip.fg</c> (the help balloon
    ///   colors if absent).
    /// </summary>
    property Badge: string read FBadge write SetBadge;
  published
    /// <summary>VCL action to connect (for caCustom buttons). Caption, enabled, visible, hint and icon follow the
/// action, and clicking runs it.</summary>
    /// <remarks>Warning: why the name is not <c>Action</c> — that name is already used by the button kind
    /// (<c>TCaptionButtonAction</c>) and is stored in the form file files, so it cannot be changed.</remarks>
    property LinkedAction: TBasicAction read GetLinkedAction write SetLinkedAction;
    /// <summary>
    ///   Accessibility name (UIA Name) that is not drawn on screen. It must be plain text.
    /// </summary>
    /// <remarks>
    ///   Warning: without it, an icon-only button (a button with an empty <c>Caption</c>, like the ribbon QAT)
    ///   appears to screen readers and automation as an unnamed button.
    ///   <para>Warning: why it does not double as <c>Hint</c> — the hint can be rendered as HTML by
    ///   <c>THintWindow</c>, so it may contain tags such as <c>&lt;b&gt;</c> and <c>&lt;br&gt;</c>.
    ///   The string that is drawn and the name that is read differ in value.</para>
    ///   <para>Warning: why it is not <c>Name</c> — in the collection items of this library, <c>Name</c> is the
    ///   identifier for <c>Find()</c> (<c>TBarItem</c>, <c>TMenuItem</c>).
    ///   So that one word does not have two meanings, accessibility names use this name throughout.</para>
    ///   If empty, <c>Caption</c>, then <c>Hint</c> (tags removed), then <c>IconName</c> are used instead.
    /// </remarks>
    property AccessibleName: string read FAccessibleName write FAccessibleName;
    /// <summary>Button action preset. Default caCustom.</summary>
    property Action: TCaptionButtonAction read FAction write SetAction default caCustom;
    /// <summary>Placement area. Default cbaRight (left of the system buttons).</summary>
    property Align: TCaptionButtonAlign read FAlign write SetAlign default cbaRight;
    /// <summary>
    ///   Initials (1 or 2 characters) drawn in the circle when <c>Style = cbsAvatar</c>. If empty, the
    ///   <c>'user'</c> icon is drawn in the circle.
    /// </summary>
    /// <remarks>Warning: the circle color is <see cref="AvatarColor"/> (from Caption, then AccessibleName, then this
    ///   value) — the same person always gets the same color.
    ///   Warning: with an empty <c>Caption</c> only the circle stands (just the avatar in place of the sign-in
    ///   button).</remarks>
    property AvatarText: string read FAvatarText write SetAvatarText;
    /// <summary>Button caption text.</summary>
    property Caption: string read FCaption write SetCaption;
    /// <summary>Whether it is enabled. Default True.</summary>
    property Enabled: Boolean read FEnabled write SetEnabled default True;
    /// <summary>
    ///   Tooltip shown when the mouse is over it. HTML tags can be used
    ///   (<c>THintWindow</c> renders them — <c>&lt;b&gt;</c>, <c>&lt;kbd&gt;</c>, <c>&lt;br&gt;</c> and so on).
    /// </summary>
    /// <remarks>
    ///   It is a different value from <see cref="Name"/>, which is used as the accessibility name. Tags may be in
    ///   here, so using this value as is where a name is needed would make a screen reader read the tags too. Only
    ///   when <c>Name</c> is empty is it used instead, after <c>HtmlTextToPlain</c>.
    /// </remarks>
    property Hint: string read FHint write FHint;
    /// <summary>SVG icon name.</summary>
    property IconName: string read FIconName write SetIconName;
    /// <summary>Icon index in TCaptionBar.Images. With -1 (default) IconName is used.</summary>
    property ImageIndex: Integer read FImageIndex write SetImageIndex default -1;
    /// <summary>Visual style. Default cbsButton.</summary>
    property Style: TCaptionButtonStyle read FStyle write SetStyle default cbsButton;
    /// <summary>Whether it is shown. Default True.</summary>
    property Visible: Boolean read FVisible write SetVisible default True;
    /// <summary>Click event fired when the action is caCustom.</summary>
    property OnClick: TNotifyEvent read FOnClick write FOnClick;
  end;

  /// <summary>Collection of caption bar custom buttons.</summary>
  TCaptionButtonItems = class(TControlOwnedCollection)
  private
    FOnChange: TNotifyEvent;
    function  GetItem(AIndex: Integer): TCaptionButtonItem;
  protected
    procedure Update(AItem: TCollectionItem); override;
  public
    constructor Create(AOwner: TPersistent);
    /// <summary>Adds a new button item and returns it.</summary>
    function Add: TCaptionButtonItem; overload;
    /// <summary>Adds a button item with the given caption, icon and action (for building in code).</summary>
    /// <param name="ACaption">Display text (an empty string if only the icon is used).</param>
    /// <param name="AIconName">SVG icon name.</param>
    /// <param name="AAction">Action on click (default <c>caCustom</c> = delegated to OnClick).</param>
    /// <returns>The added button item.</returns>
    function Add(const ACaption: string; const AIconName: string = '';
      AAction: TCaptionButtonAction = caCustom): TCaptionButtonItem; overload;
    /// <summary>Accesses an item by index.</summary>
    property Items[AIndex: Integer]: TCaptionButtonItem read GetItem; default;
    /// <summary>Occurs when items are added, changed or removed. The caption bar uses it to lay out again.</summary>
    property OnChange: TNotifyEvent read FOnChange write FOnChange;
  end;

  /// <summary>Stateless measuring, layout, hit and rendering logic of host caption buttons.
  /// Shared by TCaptionBar (control) and TForm (direct NC rendering).</summary>
  TCaptionButtonRenderer = class
  public
    /// <summary>Returns the visible host button at the coordinates. nil if none.</summary>
    class function HitTest(AItems: TCaptionButtonItems; AX, AY: Integer): TCaptionButtonItem; static;
    /// <summary>Measures the button width (padding + icon + caption + drop-down arrow).</summary>
    /// <param name="AScale">Factor to multiply 96 DPI logical values by (the calling control's
    ///   <c>Sc(1.0)</c>).</param>
    /// <param name="APPI">Scale at which to measure text — must match the drawing canvas (the calling control's
    ///   <c>Sc(96)</c>).</param>
    class function MeasureItem(const AFont: TFont; AItem: TCaptionButtonItem; AScale: Single = 1.0;
      APPI: Integer = 96): Integer; static;
    /// <summary>Places the FRect of the host buttons in the left and right areas.</summary>
    class procedure LayoutHostButtons(AItems: TCaptionButtonItems; const AFont: TFont; ALeftStart, ARightStart, AHeight: Integer;
      AScale: Single = 1.0; APPI: Integer = 96); static;
    /// <summary>
    ///   Renders the host buttons on the D2D canvas (state background + icon + caption + drop-down arrow).
    ///   If <paramref name="AEnabledFg"/>/<paramref name="ADisabledFg"/> are <c>clDefault</c>, the literals
    ///   <c>Theme('text')</c>/<c>Theme('text.disabled')</c> are used as before — this is a static method without an
    ///   instance, so the caller must resolve the cascade and pass it (same structure as Vcl.TabStyleRenderer).
    /// </summary>
    class procedure DrawHostButtons(const AD2D: TD2DCanvas; AItems: TCaptionButtonItems; AImages: TImageList = nil;
      AEnabledFg: TColor = clDefault; ADisabledFg: TColor = clDefault); static;
    /// <summary>Draws the badge text at the bottom center inside the button rectangle
/// (TCaptionButtonItem.Badge).</summary>
    class procedure DrawBadge(const AD2D: TD2DCanvas; const ARect: TRect; const AText: string); static;
  end;

/// <summary>Picks the avatar circle color from characters such as a name or ID — the same characters always give
/// the same color.</summary>
/// <param name="AKey">Characters that decide the color. If empty, the first color of the palette.</param>
/// <returns>One of 8 fixed palette colors. Only dark colors on which white text reads are included.</returns>
function AvatarColor(const AKey: string): TColor;

type
  /// <summary>Callback type of the host custom button click event.</summary>
  TCaptionButtonClickEvent = procedure(Sender: TObject; AItem: TCaptionButtonItem) of object;

  /// <summary>
  ///   Caption bar. Menu button + dynamic custom buttons + system buttons (minimize/maximize/close).
  /// </summary>
  [ComponentPlatforms(pfidWindows)]
  TCaptionBar = class(TCustomControl, IAccessibleControl)
  private
    { Warning: code scheduled on the queue may run after this control is destroyed - pass the token along
      (TAsync.PostAlive) so that it then touches nothing. }
    FAlive: IAliveToken;
    FActive: Boolean;
    FBtnClose: TCaptionBarButton;
    FBtnMaximize: TCaptionBarButton;
    FBtnMenu: TCaptionBarButton;
    FBtnMinimize: TCaptionBarButton;
    FCustomButtons: TList<TCaptionBarButton>;
    FHostButtons: TCaptionButtonItems;
    FImagesLink: TImageListLink;
    FLastClickPos: TPoint;
    FLastClickTick: Cardinal;
    FMenuPopup: TPopupMenu;
    FSearchBox: TSearchBox;
    FSearchWidth: Integer;
    FShowTitle: Boolean;
    FSideControls: TList<TControl>;
    { Order values at the same positions as FSideControls (AOrder of AddSideControl) }
    FSideOrders: TList<Integer>;
    FTitle: string;
    FTitleAlignment: TAlignment;

    FOnHostButtonClick: TCaptionButtonClickEvent;
    procedure SetSearchWidth(AValue: Integer);

    function  ActiveBgColor: TColor;
    function  ActiveFgColor: TColor;
    procedure ApplyChildColors;
    function  CustomButtonsWidth: Integer;
    function  GetImages: TImageList;
    function  HostButtonsWidthLeft: Integer;
    function  HostButtonsWidthRight: Integer;
    procedure HostButtonsChanged(Sender: TObject);
    function  MeasureItemWidth(AItem: TCaptionButtonItem): Integer;
    function  RightGroupLeft: Integer;
    function  SideControlsWidth: Integer;
    procedure SetActive(AValue: Boolean);
    procedure SetHostButtons(AValue: TCaptionButtonItems);
    procedure SetImages(AValue: TImageList);
    procedure SetMenuPopup(AValue: TPopupMenu);
    procedure SetShowTitle(AValue: Boolean);
    procedure SetTitle(const AValue: string);
    procedure SetTitleAlignment(AValue: TAlignment);
    function  IsColorStored: Boolean;
  protected
    function  FollowsFormFont: Boolean; override;
    { Attaches to the edge of the window — the form's BorderWidth applies below the caption }
    function  AlignMargins: TRectF; override;
    procedure CMMouseLeave(var AMessage: TMessage); message CM_MOUSELEAVE;
    /// <summary>Tooltip — puts the <see cref="TCaptionButtonItem.Hint"/> of the host button under the mouse on that
/// button's rectangle.</summary>
    procedure CMHintShow(var AMessage: TCMHintShow); message CM_HINTSHOW;
    procedure MouseDown(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer); override;
    procedure MouseMove(AShift: TShiftState; AX, AY: Integer); override;
    procedure MouseUp(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer); override;
    procedure Notification(AComponent: TComponent; AOperation: TOperation); override;
    function PaintedBgColorFor(AChild: TControl): TColor; override;
    procedure DoPaintD2D(ACanvas: TD2DCanvas); override;
    procedure Resize; override;
    procedure ThemeChanged; override;

    // IAccessibleControl — exposes the caption bar (container of system/custom buttons) as a UIA TitleBar.
    // The system/custom buttons (FBtnMenu/FBtnMinimize/... and FCustomButtons) are TCaptionBarButton controls with
    // their own HWND, so they are exposed automatically as individual UIA elements. UIA exposure of the directly
    // rendered host button (FHostButtons) items is in the backlog.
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

    /// <summary>SVG image list from which icons are drawn by custom button ImageIndex.</summary>
    property Images: TImageList read GetImages write SetImages;

    /// <summary>
    ///   Adds a custom button. It is placed to the left of the system buttons.
    /// </summary>
    /// <param name="AKind">
    ///   Button kind
    /// </param>
    /// <param name="AWidth">
    ///   Button width
    /// </param>
    /// <returns>
    ///   The created button
    /// </returns>
    function AddButton(AKind: TCaptionBarButtonKind; AWidth: Integer = 36): TCaptionBarButton;
    /// <summary>
    ///   Stands an app control (program name, version chip and so on) in front of the right button group. The width
    ///   and height of the control are kept, and it is placed at the vertical center.
    /// </summary>
    /// <remarks>
    ///   The title and menu bar move aside by that much (<see cref="ContentRight"/>) — when the window gets narrow,
    ///   the title shrinks first and the control stays. An invisible control takes no space.
    ///   Warning: if the width left on the left (menu) gets too narrow, all the standing controls are moved out of
    ///   the caption bar — better than overlapping the menu. The controls' <c>Visible</c> is not touched, and they
    ///   come back when the window gets wider.
    ///   Warning: after changing a control's width or <c>Visible</c>, call <see cref="SideControlChanged"/> — the
    ///   caption bar does not listen for size changes of its children.
    /// </remarks>
    /// <param name="AControl">Control to stand. Does nothing if already standing.</param>
    /// <param name="AOrder">Order when there are several — a larger value is closer to the window buttons (right).
    ///   Equal values keep the order of adding. Used by parts that want a position regardless of the order of adding
    ///   (program chip 0, language/theme buttons 100).</param>
    procedure AddSideControl(AControl: TControl; AOrder: Integer = 0);
    /// <summary>The width or visibility of a control stood with <see cref="AddSideControl"/> changed — lays out again
/// and also tells the host (menu bar).</summary>
    procedure SideControlChanged;
    /// <summary>
    ///   Returns the host custom button item at the coordinates. nil if none.
    /// </summary>
    /// <param name="AX">X in caption bar client coordinates</param>
    /// <param name="AY">Y in caption bar client coordinates</param>
    function ItemAtPos(AX, AY: Integer): TCaptionButtonItem;
    /// <summary>
    ///   X where the right button group (host buttons, search box, user buttons, system buttons) starts — the
    ///   boundary the left content must not cross.
    /// </summary>
    /// <remarks>Warning: the same calculation as <c>LayoutButtons</c> — when you add a button there, fix this too.
    ///   It is counted every time rather than stored, so that the value is right even before <c>LayoutButtons</c>
    ///   finishes (inside the caption bar's <c>OnResize</c>).</remarks>
    function ContentRight: Integer;
    /// <summary>Where the title is drawn — from the end of the control on the left (menu bar) to the front of the right
/// group. An overflowing title gets an ellipsis at the end.</summary>
    function TitleRect: TRect;
    /// <summary>Updates the positions and sizes of the buttons and search box to the caption bar size and
/// scale.</summary>
    procedure LayoutButtons;
    /// <summary>Shows or hides the three window buttons and lays out the rest again.</summary>
    procedure ShowWindowButtons(AClose, AMinimize, AMaximize: Boolean);

    /// <summary>
    ///   Form active state.
    /// </summary>
    property Active: Boolean read FActive write SetActive;
    /// <summary>Button at the right end that closes the form.</summary>
    property BtnClose: TCaptionBarButton read FBtnClose;
    /// <summary>Button that maximizes the form or restores the previous size.</summary>
    property BtnMaximize: TCaptionBarButton read FBtnMaximize;
    /// <summary>App icon button at the left end. When a menu is connected it shows a hamburger icon and opens the popup
/// on click.</summary>
    property BtnMenu: TCaptionBarButton read FBtnMenu;
    /// <summary>Button that minimizes the form.</summary>
    property BtnMinimize: TCaptionBarButton read FBtnMinimize;
    /// <summary>
    ///   Reference to the form-owned host custom button collection. FRect is computed in LayoutButtons.
    /// </summary>
    property HostButtons: TCaptionButtonItems read FHostButtons write SetHostButtons;
    /// <summary>
    ///   Connects a drop-down menu to the hamburger (menu) button — a popup below the button on click. Assigned at
    ///   run time.
    /// </summary>
    property MenuPopup: TPopupMenu read FMenuPopup write SetMenuPopup;
    /// <summary>
    ///   Search box. For the command palette.
    /// </summary>
    property SearchBox: TSearchBox read FSearchBox;
    /// <summary>
    ///   Search box width (logical value at 96 DPI, default 220). On screen it grows by the current scale.
    /// </summary>
    property SearchWidth: Integer read FSearchWidth write SetSearchWidth;
    /// <summary>
    ///   Whether to draw the title on the caption bar. Default True.
    /// </summary>
    /// <remarks>
    ///   Warning: this differs from erasing the window title (<c>TCustomWinForm.Caption</c>). That value is read by
    ///   the taskbar, Alt+Tab and window lists, so emptying it leaves an unnamed window there. This value turns off
    ///   only the drawing on the caption bar — it is for apps that get cramped with both a menu on the caption bar
    ///   and a title.
    ///   <para>Warning: emptying <see cref="Title"/> as a workaround gives the same result, but then it has to be
    ///   emptied again every time the host moves the title over, and that code appears in every app.</para>
    /// </remarks>
    property ShowTitle: Boolean read FShowTitle write SetShowTitle default True;
    /// <summary>
    ///   Title text.
    /// </summary>
    property Title: string read FTitle write SetTitle;
    /// <summary>
    ///   Title text alignment. taLeftJustify (default), taCenter, taRightJustify.
    /// </summary>
    property TitleAlignment: TAlignment read FTitleAlignment write SetTitleAlignment default taLeftJustify;
    /// <summary>
    ///   Fired when a host custom button is clicked.
    /// </summary>
    property OnHostButtonClick: TCaptionButtonClickEvent read FOnHostButtonClick write FOnHostButtonClick;

  published
    { Re-exposes inherited properties: they must be published, not public, to show in the Object Inspector and be saved
      in the .dfm. }
    property Align;
    property AlignWithMargins;
    /// <summary>Background color. If it is the color set by the theme (<c>caption.bg</c>), it is not written to the
/// form file.</summary>
    property Color stored IsColorStored;
    property Height;
    property Margins;
    property Visible;
    property Width;
  end;

implementation

{$REGION 'uses'}
uses
  System.Math,
  System.UITypes,
  Vcl.HtmlText,   { HtmlTextToPlain — 힌트 태그를 걷어 접근성 이름으로 }
  System.Lang,
  Vcl.Svg,
  Vcl.Style;
{$ENDREGION}

type
  TGivenColorAccess = class(TCustomControl);
  TControlAccess = class(TControl);

const
  { 96DPI 기준 논리값 — Sc 로 올려 쓴다. }
  WIN_BTN_W_96  = 46;
  MENU_BTN_W_96 = 40;
  GAP_W_96      = 20;
  { AddSideControl 로 세운 컨트롤과 그 오른쪽 이웃 사이 }
  SIDE_GAP_W_96 = 8;
  { 그 컨트롤들이 서려면 왼쪽(아이콘 단추 뒤)에 남아야 하는 폭 — 메뉴 두엇과 「»」 }
  SIDE_MIN_LEFT_W_96 = 160;
  { 이보다 좁으면 제목을 그리지 않는다 }
  TITLE_MIN_W_96 = 24;

const
  { 주의: 흰 글자를 얹으므로 밝은 색은 두지 않는다. BGR(TColor) 값이다. }
  AVATAR_PALETTE: array[0..7] of TColor = (
    $00C0602A, $002E7D32, $00A23C8E, $00B06A00,
    $003949AB, $00007C8B, $006D4C41, $00AD1457
  );

// 주의: 해시 곱셈은 넘치는 것이 정상이다 — 패키지는 OVERFLOWCHECKS ON 이라 이 함수에서만 끈다.
{$IFOPT Q+}{$DEFINE AVATAR_Q}{$Q-}{$ENDIF}
function AvatarColor(const AKey: string): TColor;
begin
  var LHash: Cardinal := 0;

  for var LCh in AKey do
  begin
    LHash := LHash * 31 + Ord(LCh);
  end;

  Result := AVATAR_PALETTE[LHash mod Cardinal(Length(AVATAR_PALETTE))];
end;
{$IFDEF AVATAR_Q}{$Q+}{$UNDEF AVATAR_Q}{$ENDIF}

{$REGION 'TCaptionButtonItem'}

constructor TCaptionButtonItem.Create(ACollection: TCollection);
begin
  inherited;
  FAction := caCustom;
  FAlign := cbaRight;
  FEnabled := True;
  FImageIndex := -1;
  FStyle := cbsButton;
  FVisible := True;
end;

procedure TCaptionButtonItem.SetAction(AValue: TCaptionButtonAction);
begin
  if FAction <> AValue then
  begin
    FAction := AValue;

    { Style 미지정 시 Action 에 맞춰 자동 보정 (명시되면 유지) }
    if not FStyleAssigned then
    begin
      case AValue of
        caDropdown:
          FStyle := cbsDropdown;
        caStayOnTop:
          FStyle := cbsToggle;
      else
        FStyle := cbsButton;
      end;
    end;

    Changed(False);
  end;
end;

procedure TCaptionButtonItem.SetStyle(AValue: TCaptionButtonStyle);
begin
  FStyleAssigned := True;
  if FStyle <> AValue then
  begin
    FStyle := AValue;
    Changed(False);
  end;
end;

procedure TCaptionButtonItem.SetAlign(AValue: TCaptionButtonAlign);
begin
  if FAlign <> AValue then
  begin
    FAlign := AValue;
    Changed(False);
  end;
end;

procedure TCaptionButtonItem.SetAvatarText(const AValue: string);
begin
  if FAvatarText <> AValue then
  begin
    FAvatarText := AValue;
    Changed(False);
  end;
end;

procedure TCaptionButtonItem.SetBadge(const AValue: string);
begin
  if FBadge <> AValue then
  begin
    FBadge := AValue;
    Changed(False);
  end;
end;

procedure TCaptionButtonItem.SetCaption(const AValue: string);
begin
  if FCaption <> AValue then
  begin
    FCaption := AValue;
    Changed(False);
  end;
end;

procedure TCaptionButtonItem.SetDropdownMenu(AValue: TPopupMenu);
begin
  if FDropdownMenu <> AValue then
  begin
    FDropdownMenu := AValue;
    Changed(False);
  end;
end;

procedure TCaptionButtonItem.SetEnabled(AValue: Boolean);
begin
  if FEnabled <> AValue then
  begin
    FEnabled := AValue;
    Changed(False);
  end;
end;

procedure TCaptionButtonItem.SetIconName(const AValue: string);
begin
  if FIconName <> AValue then
  begin
    FIconName := AValue;
    Changed(False);
  end;
end;

procedure TCaptionButtonItem.SetImageIndex(AValue: Integer);
begin
  if FImageIndex <> AValue then
  begin
    FImageIndex := AValue;
    Changed(False);
  end;
end;

procedure TCaptionButtonItem.SetVisible(AValue: Boolean);
begin
  if FVisible <> AValue then
  begin
    FVisible := AValue;
    Changed(False);
  end;
end;

{$ENDREGION}

{$REGION 'TCaptionButtonItems'}

{$REGION 'TCaptionButtonItem (LinkedAction)'}
destructor TCaptionButtonItem.Destroy;
begin
  FreeAndNil(FActionLink);

  inherited;
end;

function TCaptionButtonItem.GetLinkedAction: TBasicAction;
begin
  Result := ItemGetAction(FActionLink);
end;

procedure TCaptionButtonItem.SetLinkedAction(AValue: TBasicAction);
begin
  SetItemAction(FActionLink, Self, AValue, ActionChanged, ActionShownOn);
end;

{ 유휴 갱신이 묻는 자리 — 보이지 않으면 nil }
function TCaptionButtonItem.ActionShownOn: TControl;
begin
  Result := if (Collection <> nil) and (Collection.Owner is TControl) then TControl(Collection.Owner) else nil;
end;

procedure TCaptionButtonItem.ActionChanged;
begin
  if FActionLink = nil then
  begin
    Exit;
  end;

  { 주의: 액션이 아니라 링크에서 읽는다. 바뀐 값만 옮긴다 — 항목이 따로 정한 캡션이 액션이 꺼질 때 되돌아가지 않게. }
  var LAct := FActionLink;
  if icCaption in LAct.Changes then
    Caption := LAct.Caption;
  if icEnabled in LAct.Changes then
    Enabled := LAct.Enabled;
  if icVisible in LAct.Changes then
    Visible := LAct.Visible;
  if icHint in LAct.Changes then
    Hint := LAct.Hint;
  if (icImage in LAct.Changes) and (LAct.ImageName <> '') then
  begin
    IconName := LAct.ImageName;
  end;
end;

procedure TCaptionButtonItem.InvokeClick;
begin
  DispatchItemClick(FActionLink, Self, FOnClick);
end;
{$ENDREGION}

constructor TCaptionButtonItems.Create(AOwner: TPersistent);
begin
  inherited Create(AOwner, TCaptionButtonItem);
end;

function TCaptionButtonItems.Add: TCaptionButtonItem;
begin
  Result := TCaptionButtonItem(inherited Add);
end;

function TCaptionButtonItems.Add(const ACaption, AIconName: string;
  AAction: TCaptionButtonAction): TCaptionButtonItem;
begin
  Result := Add;
  Result.Caption := ACaption;
  Result.IconName := AIconName;
  Result.Action := AAction;
end;

function TCaptionButtonItems.GetItem(AIndex: Integer): TCaptionButtonItem;
begin
  Result := TCaptionButtonItem(inherited Items[AIndex]);
end;

procedure TCaptionButtonItems.Update(AItem: TCollectionItem);
begin
  inherited;

  // 항목 추가/변경/삭제 → 호스트 캡션바가 재레이아웃하도록 통지
  if Assigned(FOnChange) then
  begin
    FOnChange(Self);
  end;
end;

{$ENDREGION}

{$REGION 'TCaptionBar'}

function TCaptionBar.FollowsFormFont: Boolean;
begin
  { Windows 의 글꼴이다 — 폼의 Font 를 따르지 않는다(델파이도) }
  Result := False;
end;

function TCaptionBar.IsColorStored: Boolean;
begin
  Result := StoredUnlessDefault(Self, PlainColor = Theme('caption.bg'));
end;

procedure TCaptionBar.SetSearchWidth(AValue: Integer);
begin
  if FSearchWidth <> AValue then
  begin
    FSearchWidth := AValue;

    { 검색 상자 폭이 바뀌면 오른쪽 단추들의 자리가 함께 밀린다. }
    LayoutButtons;
    Invalidate;
  end;
end;

constructor TCaptionBar.Create(AOwner: TComponent);
begin
  FAlive := TAsync.NewAliveToken;
  inherited;
  KeepsPlace := True;

  FActive := True;
  FShowTitle := True;
  FTitleAlignment := taLeftJustify;
  ControlStyle := ControlStyle + [csAcceptsControls, csCaptureMouse, csOpaque];
  GiveColor(Theme('caption.bg'));
  Height := 30;
  { 팔레트에서 끌지 않고 눌러 놓으면 생성자의 크기가 그대로 쓰인다 — 폭이 0 이면 폼에서 보이지 않는다. }
  Width := 300;

  FImagesLink := TImageListLink.Create(Self);
  FCustomButtons := TList<TCaptionBarButton>.Create;
  FSideControls := TList<TControl>.Create;
  FSideOrders := TList<Integer>.Create;

  { 왼쪽 고정 버튼 — 기본은 <b>앱 아이콘</b>이다. 메뉴가 붙어 있지도 않은 폼에 누를 것이
    없는 햄버거가 뜨면 안 된다. MenuPopup 을 지정하면 그때 햄버거로 바뀐다(SetMenuPopup). }
  FBtnMenu := TCaptionBarButton.Create(Self);
  FBtnMenu.Parent := Self;
  FBtnMenu.SetBounds(0, 0, Sc(MENU_BTN_W_96), Height);
  FBtnMenu.Kind := cbkAppIcon;

  { 시스템 버튼 (오른쪽, 수동 배치) }
  FBtnMinimize := TCaptionBarButton.Create(Self);
  FBtnMinimize.Parent := Self;
  FBtnMinimize.Kind := cbkMinimize;

  FBtnMaximize := TCaptionBarButton.Create(Self);
  FBtnMaximize.Parent := Self;
  FBtnMaximize.Kind := cbkMaximize;

  FBtnClose := TCaptionBarButton.Create(Self);
  FBtnClose.Parent := Self;
  FBtnClose.Kind := cbkClose;

  { 검색 박스 (커맨드 팔레트) }
  FSearchWidth := 220;
  FSearchBox := TSearchBox.Create(Self);
  FSearchBox.Parent := Self;
  FSearchBox.PlaceholderKey := 'cmd.command_palette';
  FSearchBox.Placeholder := SLangDef('cmd.command_palette', '명령 팔레트 (F11)');
  FSearchBox.Visible := False;
end;

function TCaptionBar.AlignMargins: TRectF;
begin
  Result := inherited AlignMargins;

  if Parent is Vcl.Base.Forms.TForm then
  begin
    Result := Vcl.Base.Forms.TForm(Parent).BarMargins(Result);
  end;
end;

destructor TCaptionBar.Destroy;
begin
  FAlive.Alive := False;

  { 주의: <b>남에게 걸어 둔 콜백을 끊는다.</b> FHostButtons 는 내가 만든 것이 아니라
    호스트(폼)의 컬렉션이라 <b>나보다 오래 산다</b> — 여기서 떼지 않으면 그 컬렉션이
    다음에 바뀔 때 <b>해제된 나</b>의 메서드를 부른다.
    주의: SetHostButtons 는 교체할 때 이전 값에서 떼어 준다. 그 짝이 소멸자에 없었다 —
    "바꿀 때는 챙기고 없앨 때는 잊는" 전형이다. }
  if Assigned(FHostButtons) then
  begin
    FHostButtons.OnChange := nil;
  end;

  FCustomButtons.Free;
  FreeAndNil(FSideControls);
  FreeAndNil(FSideOrders);
  FreeAndNil(FImagesLink);

  inherited;
end;

function TCaptionBar.GetImages: TImageList;
begin
  Result := FImagesLink.Images;
end;

procedure TCaptionBar.SetImages(AValue: TImageList);
begin
  FImagesLink.Images := AValue;
end;

procedure TCaptionBar.Notification(AComponent: TComponent; AOperation: TOperation);
begin
  inherited;
  { 빌려 쓰는 메뉴가 해제되면 놓는다 }
  if (AOperation = opRemove) and (AComponent = FMenuPopup) then
  begin
    FMenuPopup := nil;
  end;
  { 주의: 앱이 세운 컨트롤은 대개 폼이 주인이라 나보다 먼저 해제될 수 있다 — 목록에 남으면 다음 배치가 해제된 것을 만진다. }
  if (AOperation = opRemove) and Assigned(FSideControls) and (AComponent is TControl) then
  begin
    var LPlace := FSideControls.IndexOf(TControl(AComponent));
    if LPlace >= 0 then
    begin
      FSideControls.Delete(LPlace);
      FSideOrders.Delete(LPlace);
    end;
  end;
  if Assigned(FImagesLink) then
  begin
    FImagesLink.HandleNotification(AComponent, AOperation);
  end;
end;

function TCaptionBar.ActiveBgColor: TColor;
begin
  { 주의: Windows 표준처럼 <b>포커스를 잃은 창은 캡션 색이 다르다</b> — 여러 창 가운데 어느 것이
    입력을 받는지 캡션만 보고 알 수 있어야 한다. }
  if FActive then
  begin
    Result := Theme('caption.bg');
  end
  else
  begin
    Result := Theme('caption.bg.inactive');
  end;
end;

function TCaptionBar.ActiveFgColor: TColor;
begin
  { Windows 표준: 포커스를 잃은 창은 제목과 단추의 글자가 흐려진다 }
  if FActive then
    Result := Theme('text')
  else
    Result := ThemeColorOr('caption.fg.inactive', Theme('text.disabled'));
end;

function TCaptionBar.PaintedBgColorFor(AChild: TControl): TColor;
begin
  { 주의: 자식(메뉴바·앱의 칩 등)이 ParentBgColor 로 물으면 <b>지금 칠한 색</b>(활성/비활성)을 준다. }
  Result := ActiveBgColor;
end;

procedure TCaptionBar.ApplyChildColors;
begin
  { 주의: 자식의 Color 를 지금 바탕색으로 — 캡션 단추·메뉴바는 Color 로 바탕을 칠한다. }
  var LBg := ActiveBgColor;
  GiveColor(LBg);

  for var I := 0 to ControlCount - 1 do
  begin
    { 라이브러리가 주는 색이다 — 앱이 정한 Color 로 바탕을 칠하는 컨트롤(목록·진행 막대)까지 덮어 칠하지 않는다 }
    if (Controls[I] is TCustomControl) and TGivenColorAccess(Controls[I]).PaintsChosenColor then
    begin
      TGivenColorAccess(Controls[I]).GiveColor(LBg);
    end
    else
    begin
      TControlAccess(Controls[I]).Color := LBg;
    end;
  end;
end;

function TCaptionBar.AddButton(AKind: TCaptionBarButtonKind; AWidth: Integer): TCaptionBarButton;
begin
  Result := TCaptionBarButton.Create(Self);
  Result.Parent := Self;
  Result.Kind := AKind;
  Result.Width := AWidth;
  FCustomButtons.Add(Result);
  LayoutButtons;
end;

procedure TCaptionBar.AddSideControl(AControl: TControl; AOrder: Integer);
begin
  if (AControl = nil) or FSideControls.Contains(AControl) then
  begin
    Exit;
  end;

  AControl.FreeNotification(Self);
  AControl.Parent := Self;

  { 순서 값이 더 큰 첫 컨트롤 앞에 — 같은 값끼리는 더한 순서가 남는다. 목록의 뒤쪽이 창 단추에 가깝다(LayoutButtons). }
  var LPlace := FSideControls.Count;
  for var I := 0 to FSideOrders.Count - 1 do
  begin
    if FSideOrders[I] > AOrder then
    begin
      LPlace := I;
      Break;
    end;
  end;

  FSideControls.Insert(LPlace, AControl);
  FSideOrders.Insert(LPlace, AOrder);
  SideControlChanged;
end;

procedure TCaptionBar.SideControlChanged;
begin
  LayoutButtons;
  Invalidate;
  { 주의: 메뉴바의 폭 한도는 호스트가 캡션바의 OnResize 에서 ContentRight 로 다시 센다(TMainForm.CenterMenuBar) —
    오른쪽 무리의 폭이 바뀐 것은 크기가 바뀐 것과 같은 일이라 같은 통로로 알린다. }
  if Assigned(OnResize) then
  begin
    OnResize(Self);
  end;
end;

function TCaptionBar.SideControlsWidth: Integer;
begin
  Result := 0;
  if FSideControls = nil then
  begin
    Exit;
  end;

  for var I := 0 to FSideControls.Count - 1 do
  begin
    if FSideControls[I].Visible then
    begin
      Inc(Result, Round(FSideControls[I].Width) + Sc(SIDE_GAP_W_96));
    end;
  end;

  { 주의: 자리가 없으면 0 — 이때 LayoutButtons 는 이 컨트롤들을 밖으로 치운다. 한도보다 좁은 폭을 메뉴바에 주면
    메뉴바가 줄지 못하고 컨트롤 밑으로 들어간다. }
  if RightGroupLeft - Result < Sc(MENU_BTN_W_96) + Sc(SIDE_MIN_LEFT_W_96) then
  begin
    Result := 0;
  end;
end;

function TCaptionBar.CustomButtonsWidth: Integer;
begin
  Result := 0;

  for var I := 0 to FCustomButtons.Count - 1 do
  begin
    if FCustomButtons[I].Visible then
      Inc(Result, FCustomButtons[I].Width);
  end;
end;

function TCaptionBar.HostButtonsWidthLeft: Integer;
begin
  { 주의: 왼쪽 호스트 버튼이 차지하는 폭. 제목은 이만큼 밀려나야 한다 —
    안 그러면 버튼이 제목 글자 위에 겹쳐 그려진다(리본 QAT 를 캡션에 올렸을 때 드러났다). }
  Result := 0;
  if FHostButtons = nil then
  begin
    Exit;
  end;

  for var I := 0 to FHostButtons.Count - 1 do
  begin
    var LItem := FHostButtons[I];
    if LItem.Visible and (LItem.FAlign = cbaLeft) and
       ((LItem.FCaption <> '') or (LItem.FIconName <> '')) then
    begin
      Inc(Result, MeasureItemWidth(LItem));
    end;
  end;
end;

function TCaptionBar.HostButtonsWidthRight: Integer;
begin
  Result := 0;
  if FHostButtons = nil then
  begin
    Exit;
  end;

  for var I := 0 to FHostButtons.Count - 1 do
  begin
    var LItem := FHostButtons[I];
    if LItem.Visible and (LItem.FAlign = cbaRight) and
       ((LItem.FCaption <> '') or (LItem.FIconName <> '')) then
    begin
      Inc(Result, MeasureItemWidth(LItem));
    end;
  end;
end;

function TCaptionBar.ContentRight: Integer;
begin
  Result := RightGroupLeft - SideControlsWidth;
end;

function TCaptionBar.RightGroupLeft: Integer;
begin
  Result := ClientWidth;

  if FBtnClose.Visible then
  begin
    Dec(Result, Sc(WIN_BTN_W_96));
  end;

  if FBtnMaximize.Visible then
  begin
    Dec(Result, Sc(WIN_BTN_W_96));
  end;

  if FBtnMinimize.Visible then
  begin
    Dec(Result, Sc(WIN_BTN_W_96));
  end;

  if FCustomButtons.Count > 0 then
  begin
    Dec(Result, Sc(GAP_W_96) + CustomButtonsWidth);
  end;

  if (FSearchBox <> nil) and FSearchBox.Visible then
  begin
    Dec(Result, Sc(GAP_W_96) + Sc(FSearchWidth));
  end;

  Dec(Result, HostButtonsWidthRight);
end;

procedure TCaptionBar.ShowWindowButtons(AClose, AMinimize, AMaximize: Boolean);
begin
  FBtnClose.Visible := AClose;
  FBtnMinimize.Visible := AMinimize;
  FBtnMaximize.Visible := AMaximize;
  LayoutButtons;
  Invalidate;
end;

procedure TCaptionBar.LayoutButtons;
begin
  var LH := ClientHeight;
  var LRight := ClientWidth;

  { 메뉴 버튼 (항상 0,0 고정) — <b>정사각</b>으로 잡는다.
    주의: <b>캡션 높이보다 넓으면 아이콘 오른쪽에 빈 띠가 남는다.</b> 그 자체로는 눈에 띄지
    않지만, 바로 옆에 메뉴바가 붙는 폼(TMainForm)에서는 그 띠와 메뉴바 자신의 여백이
    더해져 <b>아이콘과 첫 메뉴 사이가 뜬다</b>(캡션 높이 34에 버튼 폭 40 이면, 메뉴바
    가장자리 4 + 항목 여백 8 이 더해져 아이콘 끝에서 첫 메뉴까지 24px).
    높이에 맞추면 그 띠가 없어지고, 히트 영역도 정사각이라 어느 배율에서든 일정하다.
    주의: <c>System.Math.</c> 로 한정한다 — 컨트롤 멤버가 RTL 의 <c>Min</c> 을 가려 E2066 이 난다. }
  FBtnMenu.SetBounds(0, 0, System.Math.Min(Sc(MENU_BTN_W_96), LH), LH);

  { 시스템 버튼: 닫기 → 최대 → 최소 }
  if FBtnClose.Visible then
  begin
    Dec(LRight, Sc(WIN_BTN_W_96));
    FBtnClose.SetBounds(LRight, 0, Sc(WIN_BTN_W_96), LH);
  end;

  if FBtnMaximize.Visible then
  begin
    Dec(LRight, Sc(WIN_BTN_W_96));
    FBtnMaximize.SetBounds(LRight, 0, Sc(WIN_BTN_W_96), LH);
  end;

  if FBtnMinimize.Visible then
  begin
    Dec(LRight, Sc(WIN_BTN_W_96));
    FBtnMinimize.SetBounds(LRight, 0, Sc(WIN_BTN_W_96), LH);
  end;

  { 여백 (커스텀 버튼이 있을 때만) }
  if FCustomButtons.Count > 0 then
    Dec(LRight, Sc(GAP_W_96));

  { 커스텀 버튼: 역순 배치 (마지막 추가 = 시스템 버튼에 가까움) }
  for var I := FCustomButtons.Count - 1 downto 0 do
  begin
    if FCustomButtons[I].Visible then
    begin
      Dec(LRight, FCustomButtons[I].Width);
      FCustomButtons[I].SetBounds(LRight, 0, FCustomButtons[I].Width, LH);
    end;
  end;

  { 검색 박스: 커스텀 버튼 왼쪽 (언어 선택 왼쪽) }
  if (FSearchBox <> nil) and FSearchBox.Visible then
  begin
    Dec(LRight, Sc(GAP_W_96));
    { 주의: SearchWidth 는 96DPI 논리값이다 — 제목 영역 계산(Paint)과 같은 Sc 로 올린다. }
    var LBoxH := LH - Sc(8);
    var LBoxTop := (LH - LBoxH) div 2;
    Dec(LRight, Sc(FSearchWidth));
    FSearchBox.SetBounds(LRight, LBoxTop, Sc(FSearchWidth), LBoxH);
  end;

  { 호스트 커스텀 버튼 (직접 렌더) — 좌/우 영역 분리 배치 }
  TCaptionButtonRenderer.LayoutHostButtons(FHostButtons, Font, Sc(MENU_BTN_W_96) + Sc(GAP_W_96), LRight, LH, Sc(1.0),
    Sc(96));

  { 앱이 세운 컨트롤: 오른쪽 무리의 맨 앞(호스트 단추 왼쪽). 역순 — 나중에 더한 것이 단추에 가깝다.
    주의: ContentRight·SideControlsWidth 와 같은 셈이다. }
  if FSideControls <> nil then
  begin
    var LFits := SideControlsWidth > 0;
    LRight := RightGroupLeft;
    for var I := FSideControls.Count - 1 downto 0 do
    begin
      var LSide := FSideControls[I];
      if not LSide.Visible then
      begin
        Continue;
      end;

      if LFits then
      begin
        Dec(LRight, Round(LSide.Width) + Sc(SIDE_GAP_W_96));
        LSide.SetBounds(LRight, (LH - Round(LSide.Height)) div 2, LSide.Width, LSide.Height);
      end
      else
      begin
        { 자리가 없다 — 왼쪽 밖으로. 크기는 그대로 둔다(돌아올 때 쓴다). }
        LSide.SetBounds(-Round(LSide.Width) - 1, (LH - Round(LSide.Height)) div 2, LSide.Width, LSide.Height);
      end;
    end;
  end;
end;

class function TCaptionButtonRenderer.HitTest(AItems: TCaptionButtonItems; AX, AY: Integer): TCaptionButtonItem;
begin
  Result := nil;
  if AItems = nil then
  begin
    Exit;
  end;

  for var I := 0 to AItems.Count - 1 do
  begin
    var LItem := AItems[I];
    if LItem.Visible and (not LItem.FRect.IsEmpty) and LItem.FRect.Contains(Point(AX, AY)) then
    begin
      Exit(LItem);
    end;
  end;
end;

class function TCaptionButtonRenderer.MeasureItem(const AFont: TFont; AItem: TCaptionButtonItem; AScale: Single;
  APPI: Integer): Integer;
const
  CPadH    = 10;
  CIconW   = 16;
  CAvatarW = 20;
  CArrowW  = 12;
  CGap     = 4;
begin
  { 주의: 상수는 96DPI 논리값이다 — DrawHostButtons 가 캔버스 배율(ScaledPx)로 같은 값을 올려 그리므로
    여기서도 올려야 잰 폭 안에 아이콘·글자·화살표가 들어간다. }
  Result := Round(CPadH * AScale) * 2;

  var LIsAvatar := AItem.FStyle = cbsAvatar;
  var LHasIcon := LIsAvatar or (AItem.FIconName <> '') or (AItem.FImageIndex >= 0);

  if LIsAvatar then
  begin
    Inc(Result, Round(CAvatarW * AScale));
  end
  else
  if LHasIcon then
  begin
    Inc(Result, Round(CIconW * AScale));
  end;

  if AItem.FCaption <> '' then
  begin
    { 주의: <b>그리는 배율로 잰다</b>(안 그러면 125% 에서 「로그인」 이 「로…」로 잘린다).
      배율 없이 재면 <b>글꼴이 기억하는 배율</b>(Font.PixelsPerInch)을 쓰는데, 그 값은 VCL 이 배율을
      맞추기 전에는 96 에 남는다 — 그리는 캔버스는 창의 실제 DPI(120)라 칸이 글자보다 좁게 잡힌다.
      부르는 컨트롤이 그리는 배율(Sc(96) — 창의 실제 DPI)을 APPI 로 넘기고, 글자는 그 값으로 잰다. }
    Inc(Result, D2DMeasureTextWidth(AFont, AItem.FCaption, APPI));

    if LHasIcon then
    begin
      Inc(Result, Round(CGap * AScale));
    end;
  end;

  if (AItem.FStyle = cbsDropdown) or Assigned(AItem.FDropdownMenu) then
  begin
    Inc(Result, Round(CArrowW * AScale));
  end;
end;

class procedure TCaptionButtonRenderer.LayoutHostButtons(AItems: TCaptionButtonItems; const AFont: TFont; ALeftStart, ARightStart, AHeight: Integer;
  AScale: Single; APPI: Integer);
begin
  if AItems = nil then
  begin
    Exit;
  end;

  var LLeftX := ALeftStart;
  var LRight := ARightStart;
  for var I := 0 to AItems.Count - 1 do
  begin
    var LItem := AItems[I];
    if (not LItem.Visible) or ((LItem.FStyle <> cbsAvatar) and (LItem.FCaption = '') and
      (LItem.FIconName = '') and (LItem.FImageIndex < 0)) then
    begin
      LItem.FRect := TRect.Empty;
      Continue;
    end;

    var LW := MeasureItem(AFont, LItem, AScale, APPI);
    if LItem.FAlign = cbaRight then
    begin
      if LRight - LW < LLeftX then
      begin
        LItem.FRect := TRect.Empty;
        Continue;
      end;

      Dec(LRight, LW);
      LItem.FRect := Rect(LRight, 0, LRight + LW, AHeight);
    end
    else
    begin
      if LLeftX + LW > LRight then
      begin
        LItem.FRect := TRect.Empty;
        Continue;
      end;

      LItem.FRect := Rect(LLeftX, 0, LLeftX + LW, AHeight);
      Inc(LLeftX, LW);
    end;
  end;
end;

class procedure TCaptionButtonRenderer.DrawHostButtons(const AD2D: TD2DCanvas; AItems: TCaptionButtonItems; AImages: TImageList;
  AEnabledFg: TColor; ADisabledFg: TColor);
begin
  if AItems = nil then
  begin
    Exit;
  end;

  if AEnabledFg = clDefault then
  begin
    AEnabledFg := Theme('text');
  end;

  if ADisabledFg = clDefault then
  begin
    ADisabledFg := Theme('text.disabled');
  end;

  for var I := 0 to AItems.Count - 1 do
  begin
    var LItem := AItems[I];
    if (not LItem.Visible) or LItem.FRect.IsEmpty then
    begin
      Continue;
    end;

    { 상태 배경: 토글 on / 눌림 / 호버. caption.button.hover 토큰 미정의이므로 IsDarkTheme 기반 fallback 사용 }
    if LItem.FPressed or LItem.FHovered then
    begin
      var LHoverColor: TColor;
      if IsDarkTheme then
        LHoverColor := $3E3E3E
      else
        LHoverColor := $D8D8D8;

      AD2D.FillRect(LItem.FRect, LHoverColor);
    end;

    { 아이콘 렌더 — 중앙 수직 정렬. Images/ImageIndex 우선, 미지정 시 IconName(레지스트리) }
    var LIconRight := LItem.FRect.Left + AD2D.ScaledPx(10);

    if LItem.FStyle = cbsAvatar then
    begin
      { 색 원 + 머리글자 — 색은 이름에서 정해 같은 사람은 늘 같은 색이다. }
      var LSize := AD2D.ScaledPx(20);
      var LTop := LItem.FRect.Top + (LItem.FRect.Height - LSize) div 2;
      var LCircle := Rect(LIconRight, LTop, LIconRight + LSize, LTop + LSize);
      { 주의: 색의 열쇠는 이름이다 — 캡션을 비운 아바타(원 하나)는 접근성 이름(「계정: 이름」)으로 가른다.
        머리글자로 가르면 첫 글자가 같은 사람이 모두 같은 색이 된다. }
      var LKey := LItem.FCaption;

      if LKey = '' then
      begin
        LKey := LItem.FAccessibleName;
      end;

      if LKey = '' then
      begin
        LKey := LItem.FAvatarText;
      end;

      AD2D.FillEllipse(LCircle, AvatarColor(LKey));

      if LItem.FAvatarText <> '' then
      begin
        { 주의: 패딩 0·트리밍 끔 — 원이 좁아 기본값이면 머리글자가 「…」로 잘린다. }
        AD2D.DrawTextRect(LCircle, LItem.FAvatarText, taCenter, clWhite, 1.0, 0, False);
      end
      else
      begin
        var LGlyph := AD2D.ScaledPx(14);
        SvgIcons.Draw('user', AD2D, LCircle.Left + (LSize - LGlyph) div 2,
          LCircle.Top + (LSize - LGlyph) div 2, LGlyph, clWhite);
      end;

      Inc(LIconRight, LSize + AD2D.ScaledPx(4));
    end
    else
    begin
      var LCapIcon := ItemIcon(AImages, LItem.FImageIndex, LItem.FIconName);
      if LCapIcon <> nil then
      begin
        var LIconSize := AD2D.ScaledPx(16);
        var LIconX := LIconRight;
        var LIconY := LItem.FRect.Top + (LItem.FRect.Height - LIconSize) div 2;
        var LIconColor: TColor;
        if LItem.FEnabled then
          LIconColor := AEnabledFg
        else
          LIconColor := ADisabledFg;

        { 주의: 색 아이콘(풀 SVG)은 비활성 색을 받아도 제 색이라 선명하다 — DrawState 가 옅게 그린다. }
        LCapIcon.DrawState(AD2D, LIconX, LIconY, LIconSize, LIconColor, LItem.FEnabled);
        Inc(LIconRight, LIconSize + AD2D.ScaledPx(4));
      end;
    end;

    { 캡션 텍스트 렌더 }
    if LItem.FCaption <> '' then
    begin
      var LTxtRight := LItem.FRect.Right - AD2D.ScaledPx(10);
      if (LItem.FStyle = cbsDropdown) or Assigned(LItem.FDropdownMenu) then
        Dec(LTxtRight, AD2D.ScaledPx(14));

      var LTxtRect := Rect(LIconRight, LItem.FRect.Top, LTxtRight, LItem.FRect.Bottom);
      var LTextColor: TColor;
      if LItem.FEnabled then
        LTextColor := AEnabledFg
      else
        LTextColor := ADisabledFg;

      { 주의: <b>패딩을 두 번 세고 있었다.</b> MeasureItem 이 좌우 <c>CPadH</c> 를 잡아 폭을
    정하고, 그리는 쪽이 그 폭에서 같은 값을 다시 빼 <c>LTxtRect</c> 를 만든다 — 그러면
    사각형의 폭이 <b>정확히 글자 폭</b>이다. 그런데 <c>DrawTextRect</c> 의 <c>APadding</c>
    기본값이 4 이고 <b>좌우 양쪽</b>에 들어가므로, 쓸 수 있는 폭이 글자 폭보다 8 작아진다.
    그러면 <c>ATrimming</c>(기본 True)이 「…」로 잘라 버린다.
    주의: 영문은 한 글자쯤 잘려 눈에 잘 안 띄지만, 한글은 글자가 넓어 두 글자 캡션에서
    한 글자가 통째로 사라진다(「등록」→「등…」) — 한글에서 <b>먼저 보였을 뿐</b>
    한글 측정 문제가 아니었다.
    레이아웃이 이미 여백을 잡았으니 그릴 때는 <b>0</b> 이다. }
  AD2D.DrawTextRect(LTxtRect, LItem.FCaption, taLeftJustify, LTextColor, 1.0, 0);
    end;

    { 드롭다운 화살표 ▾ — Style=cbsDropdown 이거나 DropdownMenu 가 연결된 경우.
      주의: 아바타에는 달지 않는다 — 로그인 단추처럼 원 하나로 선다. }
    if (LItem.FStyle = cbsDropdown) or Assigned(LItem.FDropdownMenu) then
    begin
      var LArrowName := 'chevron-down';
      var LArrowSize := AD2D.ScaledPx(10);
      var LArrowX := LItem.FRect.Right - AD2D.ScaledPx(14);
      var LArrowY := LItem.FRect.Top + (LItem.FRect.Height - LArrowSize) div 2;
      var LArrowColor: TColor;
      if LItem.FEnabled then
        LArrowColor := AEnabledFg
      else
        LArrowColor := ADisabledFg;

      SvgIcons.Draw(LArrowName, AD2D, LArrowX, LArrowY, LArrowSize, LArrowColor);
    end;
  end;

  { 배지 — 단추들을 다 그린 뒤에 얹는다(옆 단추의 바탕에 덮이지 않게) }
  for var J := 0 to AItems.Count - 1 do
  begin
    var LBadgeItem := AItems[J];

    if LBadgeItem.FVisible and (LBadgeItem.FBadge <> '') and not LBadgeItem.FRect.IsEmpty then
    begin
      DrawBadge(AD2D, LBadgeItem.FRect, LBadgeItem.FBadge);
    end;
  end;
end;

class procedure TCaptionButtonRenderer.DrawBadge(const AD2D: TD2DCanvas; const ARect: TRect; const AText: string);

  function BadgeColor(const AKey, AFallback: string): TColor;
  begin
    Result := ThemeColorOr(AKey, Theme(AFallback));
  end;

begin
  var LFamily := AD2D.FontFamily;
  var LSize := AD2D.FontSize;
  var LBold := AD2D.FontBold;
  var LItalic := AD2D.FontItalic;

  { 리본의 키팁과 같은 모양: 한 단계 작은 굵은 글꼴, 대상 사각형 안 아래쪽 가운데 }
  AD2D.SetFont(LFamily, LSize - 1, True);
  try
    var LTextSize := AD2D.MeasureText(AText);
    var LPad := AD2D.ScaledPx(3);
    var LWidth := Round(LTextSize.cx) + LPad * 2;
    var LHeight := Round(LTextSize.cy) + LPad;
    var LLeft := ARect.Left + (ARect.Width - LWidth) div 2;
    var LTop := Max(ARect.Top, ARect.Bottom - LHeight - AD2D.ScaledPx(1));
    var LBox := Rect(LLeft, LTop, LLeft + LWidth, LTop + LHeight);

    AD2D.FillRoundRect(LBox, AD2D.ScaledPx(2), BadgeColor('keytip.bg', 'tooltip.bg'));
    AD2D.DrawRoundRectOutline(LBox, AD2D.ScaledPx(2), BadgeColor('keytip.border', 'tooltip.border'));
    AD2D.DrawText(AText, LBox.Left + LPad, LBox.Top + LPad div 2, BadgeColor('keytip.fg', 'tooltip.fg'));
  finally
    AD2D.SetFont(LFamily, LSize, LBold, LItalic);
  end;
end;

function TCaptionBar.ItemAtPos(AX, AY: Integer): TCaptionButtonItem;
begin
  Result := TCaptionButtonRenderer.HitTest(FHostButtons, AX, AY);
end;

function TCaptionBar.MeasureItemWidth(AItem: TCaptionButtonItem): Integer;
begin
  Result := TCaptionButtonRenderer.MeasureItem(Font, AItem, Sc(1.0), Sc(96));
end;

procedure TCaptionBar.SetHostButtons(AValue: TCaptionButtonItems);
begin
  if FHostButtons <> nil then
  begin
    FHostButtons.OnChange := nil;
  end;

  FHostButtons := AValue;

  if AValue <> nil then
  begin
    AValue.OnChange := HostButtonsChanged;
  end;

  LayoutButtons;
  Invalidate;
end;

procedure TCaptionBar.HostButtonsChanged(Sender: TObject);
begin
  LayoutButtons;
  Invalidate;
end;

procedure TCaptionBar.SetMenuPopup(AValue: TPopupMenu);
begin
  if Assigned(FMenuPopup) and (FMenuPopup <> AValue) then
  begin
    FMenuPopup.RemoveFreeNotification(Self);
  end;

  FMenuPopup := AValue;
  if Assigned(FMenuPopup) then
  begin
    FMenuPopup.FreeNotification(Self);
  end;

  { 메뉴가 붙으면 햄버거, 떼면 앱 아이콘으로 되돌린다. }
  if AValue <> nil then
  begin
    FBtnMenu.Kind := cbkMenu;
  end
  else
  begin
    FBtnMenu.Kind := cbkAppIcon;
  end;

  if AValue <> nil then
  begin
    FBtnMenu.OnAction :=
      procedure
      begin
        // 버튼 Click 은 MouseUp 처리 중 발생한다. 여기서 즉시 Popup 하면 직후
        // 버튼/폼 이벤트 마무리로 팝업이 곧장 비활성화(WMActivate WA_INACTIVE)되어
        // 닫혀버린다. 이벤트 종료 후로 지연 실행해 팝업이 포커스를 유지하게 한다.
        { 주의: FMenuPopup 을 읽는 것도 이 바가 살아 있을 때만 뜻이 있다 — 표식을 함께 넘긴다. }
        TAsync.PostAlive(FAlive,
          procedure
          begin
            if FMenuPopup <> nil then
            begin
              var LPt := ClientToScreen(Point(FBtnMenu.Left, FBtnMenu.Top + FBtnMenu.Height));
              FMenuPopup.Popup(LPt.X, LPt.Y);
            end;
          end);
      end;
  end
  else
  begin
    FBtnMenu.OnAction := nil;
  end;
end;

procedure TCaptionBar.CMMouseLeave(var AMessage: TMessage);
begin
  inherited;

  if FHostButtons <> nil then
  begin
    var LChanged := False;
    for var I := 0 to FHostButtons.Count - 1 do
    begin
      if FHostButtons[I].FHovered then
      begin
        FHostButtons[I].FHovered := False;
        LChanged := True;
      end;
    end;

    if LChanged then
    begin
      Invalidate;
    end;
  end;
end;

procedure TCaptionBar.CMHintShow(var AMessage: TCMHintShow);
begin
  var LItem := ItemAtPos(AMessage.HintInfo.CursorPos.X, AMessage.HintInfo.CursorPos.Y);

  var LHint := '';
  if Assigned(LItem) then
  begin
    LHint := GetShortHint(LItem.Hint);
  end;

  if LHint = '' then
  begin
    inherited;

    Exit;
  end;

  AnswerPartHint(AMessage, LHint, LItem.FRect);
end;

procedure TCaptionBar.MouseMove(AShift: TShiftState; AX, AY: Integer);
begin
  inherited;

  if FHostButtons = nil then
  begin
    Exit;
  end;

  var LHit := ItemAtPos(AX, AY);
  var LChanged := False;
  for var I := 0 to FHostButtons.Count - 1 do
  begin
    var LWant := FHostButtons[I] = LHit;
    if FHostButtons[I].FHovered <> LWant then
    begin
      FHostButtons[I].FHovered := LWant;
      LChanged := True;
    end;
  end;

  if LChanged then
  begin
    Invalidate;
  end;
end;

procedure TCaptionBar.MouseUp(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer);
begin
  inherited;

  { Windows: 캡션을 오른쪽 버튼으로 누르면 창의 시스템 메뉴(앱 아이콘을 누른 것과 같은 메뉴).
    주의: 캡션바 띠는 클라이언트 영역이라(TFramelessForm.WMNCHitTest) Windows 가 대신 띄워 주지 않는다.
    단추 위(호스트 버튼)와 앱이 제 메뉴(PopupMenu)를 단 캡션바는 건드리지 않는다. }
  if (AButton = mbRight) and (ItemAtPos(AX, AY) = nil) and (PopupMenu = nil) then
  begin
    var LAt := ClientToScreen(Point(AX, AY));
    TAsync.PostAlive(FAlive,
      procedure
      begin
        PopupFormSystemMenu(GetParentForm(Self), LAt);
      end);
  end;

  if AButton <> mbLeft then
  begin
    Exit;
  end;

  var LHit := ItemAtPos(AX, AY);

  if FHostButtons <> nil then
  begin
    var LChanged := False;
    for var I := 0 to FHostButtons.Count - 1 do
    begin
      if FHostButtons[I].FPressed then
      begin
        FHostButtons[I].FPressed := False;
        LChanged := True;
      end;
    end;

    if (LHit <> nil) and LHit.FEnabled and Assigned(FOnHostButtonClick) then
    begin
      FOnHostButtonClick(Self, LHit);
    end;

    if LChanged then
    begin
      Invalidate;
    end;
  end;
end;

procedure TCaptionBar.MouseDown(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer);
begin
  inherited;

  if AButton <> mbLeft then
  begin
    Exit;
  end;

  { 호스트 커스텀 버튼 히트 — 활성 버튼만 가로채 드래그/더블클릭 전파 차단 }
  var LHit := ItemAtPos(AX, AY);
  if (LHit <> nil) and LHit.FEnabled then
  begin
    LHit.FPressed := True;
    Invalidate;
    Exit;
  end;

  var LForm := GetParentForm(Self);
  if LForm = nil then
  begin
    Exit;
  end;

  { 더블클릭 직접 판정 — 아래 WM_NCLBUTTONDOWN(HTCAPTION) 이동 루프가 OS 의 표준
    더블클릭(WM_NCLBUTTONDBLCLK) 생성을 가로채므로, 시간·거리로 직접 감지한다. }
  var LTick := GetTickCount;
  var LIsDouble := (LTick - FLastClickTick <= GetDoubleClickTime)
    and (Abs(AX - FLastClickPos.X) <= GetSystemMetrics(SM_CXDOUBLECLK))
    and (Abs(AY - FLastClickPos.Y) <= GetSystemMetrics(SM_CYDOUBLECLK));
  FLastClickTick := LTick;
  FLastClickPos := Point(AX, AY);

  { 캡션 더블클릭 → 최대화/복원 토글. 단 최대화 버튼이 보이는(=최대화를 지원하는)
    창에서만 — 표준 Windows 캡션 동작과 동일. 대화상자 등은 토글하지 않는다. }
  if LIsDouble and FBtnMaximize.Visible then
  begin
    if LForm.WindowState = wsMaximized then
    begin
      LForm.WindowState := wsNormal;
    end
    else
    begin
      LForm.WindowState := wsMaximized;
    end;

    FBtnMaximize.Invalidate;
    FLastClickTick := 0;  // 트리플클릭이 재토글하지 않도록 리셋

    Exit;
  end;

  ReleaseCapture;
  LForm.Perform(WM_NCLBUTTONDOWN, HTCAPTION, 0);
end;

function TCaptionBar.TitleRect: TRect;
begin
  var LLeft := Sc(8);
  if FBtnMenu.Visible then
  begin
    LLeft := Sc(MENU_BTN_W_96 + 4);
  end;

  { 주의: 왼쪽 호스트 버튼 뒤로 제목을 민다 — LayoutHostButtons 가 이 버튼들을
    MENU_BTN_W + GAP_W 부터 깔기 때문에, 빼 주지 않으면 제목과 겹친다. }
  var LLeftBtns := HostButtonsWidthLeft;
  if LLeftBtns > 0 then
  begin
    LLeft := Sc(MENU_BTN_W_96) + Sc(GAP_W_96) + LLeftBtns + Sc(GAP_W_96);
  end;

  { 오른쪽 경계: 창 단추·검색 상자·호스트 단추·앱이 세운 컨트롤의 왼쪽 }
  var LRight := ContentRight - Sc(GAP_W_96);

  { 앱이 왼쪽에 얹은 컨트롤(TMainForm 의 메뉴바)의 뒤에서 시작한다.
    주의: 빼 주지 않으면 제목이 그 밑에서부터 그려져 앞부분이 말줄임표도 없이 가려진다. }
  for var I := 0 to ControlCount - 1 do
  begin
    var LChild := Controls[I];
    if LChild.Visible and (LChild <> FBtnMenu) and (LChild.Width > 0) and (LChild.Left >= 0) and (LChild.Left < LRight) and
      not FSideControls.Contains(LChild) then
    begin
      LLeft := System.Math.Max(LLeft, Round(LChild.Left + LChild.Width) + Sc(SIDE_GAP_W_96));
    end;
  end;

  Result := Rect(LLeft, 0, System.Math.Max(LLeft, LRight), ClientHeight);
end;

procedure TCaptionBar.DoPaintD2D(ACanvas: TD2DCanvas);
begin
  { CSS 스타일 해석 — StyleClass 미지정이면 전 필드 미설정이라 기존 렌더와 동일.
    배경은 background 우선, 아니면 ActiveBgColor(=Theme('caption.bg')). transparent 면 미클리어. }
  var LStyle := ResolvedStyle(ssNormal);

  var LBg: TColor;
  if ResolveStyleColor(LStyle.Bg, ActiveBgColor, LBg) then
  begin
    D2D.Clear(LBg);
  end;

  { 말줄임표만 남을 자리면 그리지 않는다. }
  var LTextRect := TitleRect;
  if FShowTitle and (FTitle <> '') and (LTextRect.Width >= Sc(TITLE_MIN_W_96)) then
  begin
    { 폰트 오버라이드 — 스타일에서 폰트가 지정된 경우에만 D2D.SetFont 호출.
      미지정이면 D2D 의 기본 폰트(기존 동작) 유지. }
    if (LStyle.FontName <> '') or (LStyle.FontSize >= 0) or LStyle.FontStyleSet then
    begin
      var LFontStyle := Font.Style;
      if LStyle.FontStyleSet then
      begin
        LFontStyle := LStyle.FontStyle;
      end;

      D2D.SetFont(
        PickStr(LStyle.FontName, Font.Name),
        PickInt(LStyle.FontSize, Font.Size),
        fsBold in LFontStyle,
        fsItalic in LFontStyle);
    end;

    { 텍스트색 — color 우선, 아니면 Theme('text'). transparent 면 텍스트 미출력. }
    var LTextColor: TColor;
    if ResolveStyleColor(LStyle.Fg, ActiveFgColor, LTextColor) then
    begin
      D2D.DrawTextRect(LTextRect, FTitle, FTitleAlignment, LTextColor);
    end;
  end;

  { 호스트 커스텀 버튼 직접 렌더 — enabled/disabled 아이콘·텍스트·화살표 색은 ::button
    으로 오버라이드 가능하게 1회 해석해 넘긴다(정적 메서드라 직접 캐스케이드 접근 불가). }
  var LBtnEnabledFg: TColor;
  var LBtnDisabledFg: TColor;
  ResolveStyleColor(ResolvedPartStyle('button', ssNormal).Fg, ActiveFgColor, LBtnEnabledFg);
  ResolveStyleColor(ResolvedPartStyle('button', ssDisabled).Fg, Theme('text.disabled'), LBtnDisabledFg);
  TCaptionButtonRenderer.DrawHostButtons(D2D, FHostButtons, FImagesLink.Images, LBtnEnabledFg, LBtnDisabledFg);
end;

procedure TCaptionBar.Resize;
begin
  inherited;

  LayoutButtons;
end;

procedure TCaptionBar.SetActive(AValue: Boolean);
begin
  if FActive <> AValue then
  begin
    FActive := AValue;
    ApplyChildColors;

    for var I := 0 to ControlCount - 1 do
    begin
      if Controls[I] is TCaptionBarButton then
        TCaptionBarButton(Controls[I]).Inactive := not AValue;
      Controls[I].Invalidate;
    end;

    Invalidate;
  end;
end;

procedure TCaptionBar.SetShowTitle(AValue: Boolean);
begin
  if FShowTitle <> AValue then
  begin
    FShowTitle := AValue;
    Invalidate;
  end;
end;

procedure TCaptionBar.SetTitle(const AValue: string);
begin
  if FTitle <> AValue then
  begin
    FTitle := AValue;
    Invalidate;
  end;
end;

procedure TCaptionBar.SetTitleAlignment(AValue: TAlignment);
begin
  if FTitleAlignment <> AValue then
  begin
    FTitleAlignment := AValue;
    Invalidate;
  end;
end;

procedure TCaptionBar.ThemeChanged;
begin
  ApplyChildColors;

  inherited;

  { 주의: 한 번 더 — inherited 가 자식(메뉴바)에 테마를 돌리면 자식이 제 Color 를 'caption.bg' 로 되돌린다.
    비활성인 채 테마가 바뀌면 메뉴바만 활성 색으로 남는다. }
  ApplyChildColors;
end;

function TCaptionBar.UIARole: TUIARole;
begin
  Result := urTitleBar;
end;

function TCaptionBar.UIAName: string;
begin
  Result := FTitle;
  if Result = '' then
  begin
    Result := Hint;
  end;

  if Result = '' then
  begin
    Result := Name;
  end;
end;

function TCaptionBar.UIAValue: string;
begin
  Result := FTitle;
end;

function TCaptionBar.UIAPatterns: TUIAPatterns;
begin
  Result := [];
end;

function TCaptionBar.UIAEnabled: Boolean;
begin
  Result := Enabled;
end;

procedure TCaptionBar.UIAInvoke;
begin
  // Invoke 패턴 미지원 — 무동작.
end;

function TCaptionBar.UIAToggleState: TUIAToggle;
begin
  Result := utOff;
end;

procedure TCaptionBar.UIAToggle;
begin
  // Toggle 패턴 미지원 — 무동작.
end;

function TCaptionBar.UIAReadOnly: Boolean;
begin
  Result := True;
end;

procedure TCaptionBar.UIASetValue(const AValue: string);
begin
  // Value 패턴 미지원 — 무동작.
end;

function TCaptionBar.UIAElements: TUIAElements;
var
  LList: TList<TUIAElement>;
begin
  { 주의: 호스트 버튼은 캡션바가 <b>직접 그리는</b> 것이라 자체 HWND 가 없다 — 여기서
    내보내지 않으면 화면 리더·자동화에 아예 존재하지 않는다.
    (시스템/커스텀 버튼은 각자 HWND 를 가져 자동으로 노출된다.) }
  Result := nil;

  if (FHostButtons = nil) or (FHostButtons.Count = 0) then
  begin
    Exit;
  end;

  LList := TList<TUIAElement>.Create;
  try
    for var I := 0 to FHostButtons.Count - 1 do
    begin
      var LItem := FHostButtons[I];

      if not LItem.Visible or LItem.FRect.IsEmpty then
      begin
        Continue;
      end;

      { 주의: 이름은 AccessibleName → Caption → Hint → IconName 순.
        아이콘만 있는 버튼(리본 QAT)은 Caption 이 비어 있어 AccessibleName 이 유일한 이름이다.
        주의: Hint 로 떨어질 때는 반드시 태그를 걷는다 — 힌트는 HTML 일 수 있어(THintWindow)
        그대로 넘기면 화면 리더가 '<b>' 까지 읽는다.
        넷 다 없으면 순번이라도 준다 — '이름 없는 단추' 는 자동화에서 가리킬 방법이 없다. }
      var LName := LItem.AccessibleName;

      if LName = '' then
      begin
        LName := LItem.Caption;
      end;

      if LName = '' then
      begin
        LName := HtmlTextToPlain(LItem.Hint);
      end;

      if LName = '' then
      begin
        LName := LItem.IconName;
      end;

      if LName = '' then
      begin
        LName := Format('caption.button.%d', [I]);
      end;

      var LTopLeft := ClientToScreen(LItem.FRect.TopLeft);
      var LBotRight := ClientToScreen(LItem.FRect.BottomRight);

      var LE := Default(TUIAElement);
      LE.Id := I;
      LE.Role := urButton;
      LE.Name := LName;
      LE.Bounds := TRect.Create(LTopLeft.X, LTopLeft.Y, LBotRight.X, LBotRight.Y);
      LE.Patterns := [upInvoke];
      LE.Row := -1;
      LE.Col := -1;
      LE.Level := -1;
      LE.ParentId := -1;
      LE.Enabled := LItem.Enabled;

      { 툴팁은 HelpText 로 — 이름과 다른 슬롯이다. 태그는 프래그먼트가 걷는다. }
      LE.HelpText := LItem.Hint;

      { 드롭다운형은 펼침도 알린다 — 여는 동작은 Invoke 와 같은 경로다. }
      if (LItem.Style in [cbsDropdown, cbsAvatar]) or Assigned(LItem.DropdownMenu) then
      begin
        Include(LE.Patterns, upExpandCollapse);
        LE.Expandable := True;
        LE.Expanded := False;
      end;

      LList.Add(LE);
    end;

    Result := LList.ToArray;
  finally
    LList.Free;
  end;
end;

procedure TCaptionBar.UIAElementInvoke(const AId: Integer);
begin
  if (FHostButtons = nil) or (AId < 0) or (AId >= FHostButtons.Count) then
  begin
    Exit;
  end;

  var LItem := FHostButtons[AId];

  { 주의: 실제 클릭과 <b>같은 경로</b>로 보낸다(MouseUp 이 하는 것과 동일) — 호스트 폼의
    DispatchCaptionButton 이 Action·OnClick·드롭다운을 모두 처리한다. }
  if LItem.Enabled and Assigned(FOnHostButtonClick) then
  begin
    FOnHostButtonClick(Self, LItem);
  end;
end;

procedure TCaptionBar.UIAElementSelect(const AId: Integer);
begin
  // 내부 요소 미노출(no-op).
end;

procedure TCaptionBar.UIAElementExpand(const AId: Integer; AExpand: Boolean);
begin
  // 확장/축소 개념 없음(no-op).
end;

function TCaptionBar.UIASelected: Boolean;
begin
  Result := False;
end;

procedure TCaptionBar.UIASelectSelf;
begin
  // 선택 항목형 컨트롤 아님(no-op).
end;

procedure TCaptionBar.UIAElementToggle(const AId: Integer);
begin
  // 토글 가능한 내부 요소 없음(no-op).
end;

function TCaptionBar.UIARange: TUIARange;
begin
  Result := Default(TUIARange);
end;

procedure TCaptionBar.UIARangeSetValue(const AValue: Double);
begin
  // RangeValue 패턴 미지원 — 무동작.
end;

function TCaptionBar.UIAExpanded: Boolean;
begin
  Result := False;
end;

procedure TCaptionBar.UIAExpandSelf(const AExpand: Boolean);
begin
  // ExpandCollapse 패턴 미지원 — 무동작.
end;

{$ENDREGION}

end.
