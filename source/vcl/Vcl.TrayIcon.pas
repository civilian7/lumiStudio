/// <summary>
///   Notification area (tray) icon component. Also handles hiding the window to the tray and bringing it back.
/// </summary>
unit Vcl.TrayIcon;

interface

{$REGION 'uses'}
uses
  System.UITypes,
  System.SysUtils,
  System.Classes,
  System.Generics.Collections,
  System.Types,
  Winapi.Windows,
  Winapi.Messages,
  Winapi.ShellAPI,
  Vcl.WinControls,
  Vcl.WinForms,
  Vcl.ExtCtrls,
  Vcl.Bar,
  Vcl.Direct2D,
  Vcl.Svg,
  Vcl.Themes,
  Vcl.Color;
{$ENDREGION}

type
  /// <summary>Icon kind attached to a balloon notification.</summary>
  TBalloonKind = (
    bkNone,
    bkInfo,
    bkWarning,
    bkError
  );

  /// <summary>Event that reports that a balloon notification was clicked or disappeared.</summary>
  TBalloonEvent = procedure(ASender: TObject; AClicked: Boolean) of object;

  /// <summary>State the tray icon represents.</summary>
  TTrayState = (
    /// <summary>Normal.</summary>
    tsNormal,
    /// <summary>Resting or unavailable.</summary>
    tsInactive,
    /// <summary>Working. If there are <see cref="TTrayIcon.BusyFrames"/>, they change in turn.</summary>
    tsBusy
  );

  /// <summary>One picture — SVG and color.</summary>
  /// <remarks>
  ///   Warning: pictures are kept as SVG. Making an <c>.ico</c> per state multiplies files and blurs at every
  ///   scale — SVG is rendered at the size the tray asks for at that moment, so it is sharp at 100%, 150% and 200%.
  ///   Warning: each app can put its own picture — it holds the picture itself rather than a shared registry name,
  ///   so which program it is does not get blurred in the notification area.
  ///   Warning: if <c>Svg</c> is empty, that state is treated as absent and the default picture is used.
  /// </remarks>
  TTrayGlyph = class(TPersistent)
  private
    FColor: TColor;
    FIcon: TSvgIcon;
    FOnChange: TNotifyEvent;
    FSvg: string;
    procedure SetColor(const AValue: TColor);
    procedure SetSvg(const AValue: string);
  protected
    procedure Changed;
  public
    /// <summary>The color starts at <c>clNone</c> (follow the component's <c>IconColor</c>).</summary>
    constructor Create;
    destructor Destroy; override;
    procedure Assign(ASource: TPersistent); override;
    /// <summary>Whether it is empty (nothing to draw).</summary>
    function  IsEmpty: Boolean;
    /// <summary>Icon used for rendering. <c>nil</c> if empty.</summary>
    function  SvgIcon: TSvgIcon;
    /// <summary>Called when <c>Svg</c> or <c>Color</c> changes or on <c>Assign</c>.</summary>
    /// <remarks>
    ///   Warning: the owner (<c>TTrayIcon</c>, <c>TTrayFrame</c>) attaches its own handler when creating it —
    ///   overwriting it means picture changes no longer reach the tray.
    /// </remarks>
    property OnChange: TNotifyEvent read FOnChange write FOnChange;
  published
    /// <summary>Picture. Put a whole SVG document (<c>&lt;svg&gt;…&lt;/svg&gt;</c>) as is.</summary>
    property Svg: string read FSvg write SetSvg;
    /// <summary>Fill color. With <c>clNone</c> it follows the component's <c>IconColor</c>.</summary>
    property Color: TColor read FColor write SetColor default clNone;
  end;

  /// <summary>One frame of the working animation.</summary>
  TTrayFrame = class(TCollectionItem)
  private
    FGlyph: TTrayGlyph;
    procedure GlyphChanged(ASender: TObject);
    procedure SetGlyph(const AValue: TTrayGlyph);
  protected
    function  GetDisplayName: string; override;
  public
    constructor Create(ACollection: TCollection); override;
    destructor Destroy; override;
    procedure Assign(ASource: TPersistent); override;
  published
    /// <summary>Picture of this frame. Assigning copies the content, not the reference (<c>Assign</c>).</summary>
    property Glyph: TTrayGlyph read FGlyph write SetGlyph;
  end;

  /// <summary>Pictures to show in turn while working.</summary>
  /// <remarks>
  ///   Warning: it may be left empty — then the single <see cref="TTrayIcon.BusyIcon"/> shows still. Fill it only
  ///   when you need animation.
  ///   Warning: putting just one is meaningless — use <c>BusyIcon</c> instead.
  /// </remarks>
  TTrayFrames = class(TOwnedCollection)
  private
    function  GetItem(AIndex: Integer): TTrayFrame;
    procedure SetItem(AIndex: Integer; const AValue: TTrayFrame);
  public
    constructor Create(AOwner: TPersistent);
    /// <summary>Appends an empty frame and returns it.</summary>
    function Add: TTrayFrame;
    /// <summary>Frame at that position. Assigning copies the content (<c>Assign</c>).</summary>
    property Items[AIndex: Integer]: TTrayFrame read GetItem write SetItem; default;
  end;

  /// <summary>Event received when the app draws the notification popup itself.</summary>
  /// <param name="AD2D">Canvas to draw on. Coordinates are relative to the popup client area.</param>
  /// <param name="ARect">Place to draw (the whole client area).</param>
  /// <remarks>
  ///   Warning: if not attached, the default look is drawn — bold title, multi-line body.
  ///   There is no need to attach it if there is nothing to change.
  /// </remarks>
  TTrayToastPaintEvent = procedure(ASender: TObject; AD2D: TD2DCanvas;
    const ARect: TRect) of object;

  /// <summary>Event received when the app decides the size of the notification popup.</summary>
  /// <param name="AWidth">Comes in with the default; if changed, that value is used (96 DPI logical px).</param>
  /// <param name="AHeight">The same.</param>
  /// <remarks>Warning: these are logical values — the component multiplies by DPI. Multiplying here would do it
  ///   twice.</remarks>
  TTrayToastMeasureEvent = procedure(ASender: TObject;
    var AWidth, AHeight: Integer) of object;

  /// <summary>
  ///   Notification popup that appears above the tray icon. Does not steal focus.
  /// </summary>
  /// <remarks>
  ///   Warning: do not create it directly — <see cref="TTrayIcon.ShowToast"/> creates it.
  /// </remarks>
  TTrayToastWindow = class(TCustomWinForm)
  private
    FD2D: TD2DCanvas;
    FOwnerIcon: TObject;
    FTitle: string;
    FText: string;
    /// <summary>Cuts the window region to a rounded rectangle so that nothing is left outside the corners.</summary>
    procedure ApplyRoundRegion;
  protected
    procedure Resize; override;
    /// <summary>
    ///   Makes it a window that is not activated.
    /// </summary>
    /// <remarks>
    ///   Warning: <c>WS_EX_NOACTIVATE</c> is the key — without it, the moment the notification appears it steals
    ///   focus from the window the user was typing in. If they were writing, the next character goes somewhere
    ///   else.
    ///   Warning: <c>WS_EX_TOOLWINDOW</c> — makes no item on the taskbar.
    ///   Warning: <c>WS_EX_TOPMOST</c> — it is a notification, so it has to be on top.
    /// </remarks>
    procedure CreateParams(var AParams: TCreateParams); override;
    procedure Paint; override;
  public
    destructor Destroy; override;

    /// <summary>Gives focus only when it can: silently passes if it cannot receive it.</summary>
    /// <remarks>
    ///   Warning: VCL <c>SetFocus</c> throws <c>EInvalidOperation</c> when hidden or disabled.
    ///   Focus is a convenience, so failure has no reason to be an exception.
    /// </remarks>
    procedure SetFocus; override;
  end;

  /// <summary>
  ///   Puts one icon in the notification area (tray), and hides the window there and brings it back.
  /// </summary>
  /// <remarks>
  ///   Warning: it chains the <c>WindowProc</c> of the form received as <c>Owner</c> (or
  ///   <c>Application.MainForm</c>) to intercept minimize and close. The existing handler is kept and called as is,
  ///   and restored in the destructor.
  ///
  ///   Warning: ghosts are one of the problems this component solves —
  ///   see <see cref="UseGuid"/> and <see cref="PurgeGhosts"/>.
  /// </remarks>
  [ComponentPlatforms(pfidWindows)]
  TTrayIcon = class(TComponent)
  private
    FAdded: Boolean;
    { the icon is asked for: FVisible is False too when the notification area did not take it }
    FAsked: Boolean;
    FBalloonTimeout: Integer;
    FCloseToTray: Boolean;
    FGuid: TGUID;
    FHandle: HWND;
    FHint: string;
    FHostForm: TCustomWinForm;
    FHostHooked: Boolean;
    FIcon: HICON;
    FIconColor: TColor;
    FIconName: string;
    FMinimizeToTray: Boolean;
    FPopupMenu: TPopupMenu;
    FOwnMenu: TPopupMenu;
    FToast: TTrayToastWindow;
    FToastDuration: Integer;
    FToastTimer: TTimer;

    FOnToastClick: TNotifyEvent;
    FOnToastMeasure: TTrayToastMeasureEvent;
    FOnToastPaint: TTrayToastPaintEvent;
    FPrevHostProc: TWndMethod;
    FPurgeGhostsOnStart: Boolean;
    FRestoreOnDblClick: Boolean;
    FStarted: Boolean;
    FTaskbarCreated: UINT;
    FAnimateMs: Integer;
    FAnimating: Boolean;
    FAnimateInterval: Cardinal;
    FBusyFrame: Integer;
    FBusyFrames: TTrayFrames;
    FBusyIcon: TTrayGlyph;
    FFrameTimer: TTimer;
    FInactiveIcon: TTrayGlyph;
    FNormalIcon: TTrayGlyph;
    FState: TTrayState;
    FUseGuid: Boolean;
    FVersion4: Boolean;
    FVisible: Boolean;

    FOnBalloon: TBalloonEvent;
    FOnClick: TNotifyEvent;
    FOnDblClick: TNotifyEvent;
    function  BuildIcon: HICON;
    procedure FrameTick(ASender: TObject);
    procedure GlyphChanged(ASender: TObject);
    procedure SetAnimateInterval(const AValue: Cardinal);
    procedure SetBusyFrames(const AValue: TTrayFrames);
    procedure SetBusyIcon(const AValue: TTrayGlyph);
    procedure SetInactiveIcon(const AValue: TTrayGlyph);
    procedure SetNormalIcon(const AValue: TTrayGlyph);
    procedure SetState(const AValue: TTrayState);
    procedure StartFrameTimer;
    procedure StopFrameTimer;
    /// <summary>Picture to draw in the current state. <c>nil</c> if none (falls back to the old way).</summary>
    function  ActiveGlyph: TTrayGlyph;
    procedure EnsureStarted;
    function  FillData(out AData: TNotifyIconDataW; AFlags: UINT): Boolean;
    procedure HookHost;
    procedure HostWndProc(var AMessage: TMessage);
    function  ResolveHostForm: TCustomWinForm;
    procedure SetHint(const AValue: string);
    procedure SetIconColor(const AValue: TColor);
    procedure SetIconName(const AValue: string);
    /// <summary>Menu to show — the one attached from outside if there is one, otherwise its own.</summary>
    function  ActiveMenu: TPopupMenu;
    /// <summary>Creates its own menu when needed.</summary>
    function  OwnMenu: TPopupMenu;
    /// <summary>Where to put the popup — above the tray icon.</summary>
    function  ToastRect(AWidth, AHeight: Integer): TRect;
    procedure ToastMouseUp(ASender: TObject; AButton: TMouseButton;
      AShift: TShiftState; AX, AY: Integer);
    procedure ToastTick(ASender: TObject);
    procedure SetPopupMenu(const AValue: TPopupMenu);
    procedure SetVisible(const AValue: Boolean);
    procedure TrayWndProc(var AMessage: TMessage);
    procedure UnhookHost;
    function  UpdateIcon: Boolean;
    function  IsBusyFramesStored: Boolean;
  protected
    procedure Notification(AComponent: TComponent; AOperation: TOperation); override;
    procedure Loaded; override;
    /// <summary>Left click.</summary>
    procedure DoClick; virtual;
    /// <summary>Left double click.</summary>
    procedure DoDblClick; virtual;
    /// <summary>When a balloon notification is clicked or disappears.</summary>
    procedure DoBalloon(AClicked: Boolean); virtual;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;

    /// <summary>
    ///   Sweeps icons whose owner is dead (ghosts) from the notification area.
    /// </summary>
    /// <remarks>
    ///   Warning: Explorer does not remove ghosts immediately — the user has to move the mouse over one for it to
    ///   check whether the owner window is alive and remove it. So the icon of a killed app stays visible for a long
    ///   time. Here <c>WM_MOUSEMOVE</c> messages are swept into the notification area toolbar to make that check
    ///   happen now.
    ///   Warning: it also removes what other apps left — it sweeps the whole notification area.
    ///   Warning: the hidden area (overflow) is swept too. Ghosts are usually there.
    ///   Warning: Explorer owns these windows, so if they are not found it silently does nothing
    ///   (environments with a replaced shell, the lock screen and so on).
    /// </remarks>
    class procedure PurgeGhosts; static;

    /// <summary>Draws the animation of the window being sucked into the tray.</summary>
    /// <remarks>
    ///   Warning: normally there is no need to call it directly — when the window is hidden this component receives
    ///   <c>WM_SHOWWINDOW</c> and draws it by itself. It is public for diagnosis.
    ///   Warning: if <c>AReverse</c> is true it unfolds the other way (from the tray to the window).
    /// </remarks>
    procedure AnimateToTray(AWnd: HWND; AReverse: Boolean);
    /// <summary>Rectangle this icon occupies in the notification area. <c>False</c> if it cannot be
/// obtained.</summary>
    /// <remarks>
    ///   Warning: it cannot be obtained if the icon is in the hidden area or right after Explorer has just
    ///   started. If the animation does not show, check here first.
    /// </remarks>
    function  GetIconRect(out ARect: TRect): Boolean;
    /// <summary>Hides the window and leaves it only in the tray.</summary>
    /// <param name="AAnimate">
    ///   Whether to draw the picture of disappearing toward the tray. The default is to draw it.
    ///   Warning: turn it off for hiding that the user did not ask for, such as auto-hiding during startup — there
    ///   is no reason to spend time on a picture nobody sees.
    /// </param>
    /// <remarks>
    ///   <c>Visible</c> is turned on first. Without an icon (no task bar, or it did not take it) the window is not
    ///   hidden: nothing would bring it back. <c>Visible</c> is False then.
    /// </remarks>
    procedure HideApp(AAnimate: Boolean = True);
    /// <summary>Shows the hidden window again.</summary>
    /// <param name="AAnimate">Whether to draw the picture of unfolding from the tray.</param>
    procedure RestoreApp(AAnimate: Boolean = True);
    /// <summary>Shows a notification that we draw above the tray icon.</summary>
    /// <param name="ATitle">First line, in bold. If empty, only the body appears.</param>
    /// <param name="AText">Body. Wrapped to the width.</param>
    /// <returns><c>True</c> if shown.</returns>
    /// <remarks>
    ///   Warning: it differs from <see cref="ShowBalloon"/>. That is a balloon drawn by the system, which is
    ///   silently discarded if notifications are off or in Focus Assist — the user sees nothing. This is our own
    ///   window, so it is always seen.
    ///   <para>Warning: it does not steal focus (<c>WS_EX_NOACTIVATE</c>) — even if it appears while typing, the
    ///   next character does not go somewhere else.</para>
    ///   <para>Warning: the app decides the size and content with <see cref="OnToastMeasure"/> and
    ///   <see cref="OnToastPaint"/>. Without them the default look is drawn.</para>
    ///   <para>Warning: it disappears by itself after <see cref="ToastDuration"/>. Clicking closes it on the spot
    ///   and raises <see cref="OnToastClick"/>.</para>
    /// </remarks>
    function  ShowToast(const ATitle, AText: string): Boolean;

    /// <summary>Closes the notification popup on screen now.</summary>
    procedure HideToast;

    /// <summary>Shows a balloon notification.</summary>
    /// <param name="ATitle">Bold title line. If empty, only the body appears without a title.</param>
    /// <param name="AText">Body. Does nothing if an empty string.</param>
    /// <param name="AKind">Icon kind attached on the left.</param>
    /// <remarks>
    ///   Warning: it may not appear. If the user turned notifications off or is in Focus Assist mode, the system
    ///   silently discards it — do not trust a return value for success.
    /// </remarks>
    procedure ShowBalloon(const ATitle, AText: string; AKind: TBalloonKind = bkInfo);

    /// <summary>GUID identifying this icon. Used when <see cref="UseGuid"/> is true.</summary>
    /// <remarks>
    ///   Warning: if left empty, a value made from the executable path + component name is used — it has to be the
    ///   same on the next run so that the icon left by the previous run can be removed.
    /// </remarks>
    property Guid: TGUID read FGuid write FGuid;

    /// <summary>
    ///   Whether the shell reports with the version 4 convention. True only when <c>NIM_SETVERSION</c> took.
    /// </summary>
    /// <remarks>
    ///   Warning: if false, <c>wParam</c> carries the icon ID, not coordinates — using it as coordinates makes the
    ///   menu appear in the top left corner of the screen (<c>TrayWndProc</c> prevents this by falling back to the
    ///   cursor position). It is the first value to look at when diagnosing "the menu appears in the wrong place",
    ///   so it is exposed for the app to read and log.
    /// </remarks>
    property Version4: Boolean read FVersion4;
  published
    /// <summary>Suggested display time (ms) when showing a balloon notification. The system clips it to its lower and
/// upper limits.</summary>
    property BalloonTimeout: Integer read FBalloonTimeout write FBalloonTimeout default 10000;
    /// <summary>Whether closing the window hides it to the tray instead of exiting. Without an icon there the window
    /// closes.</summary>
    /// <remarks>
    ///   Warning: always leave a way to exit — without "Exit" in the tray menu the user has no way to end the app.
    ///   Turning on only this switch without making a menu is the most common mistake.
    /// </remarks>
    property CloseToTray: Boolean read FCloseToTray write FCloseToTray default False;
    /// <summary>Text shown on mouse hover. Truncated at 127 characters.</summary>
    property Hint: string read FHint write SetHint;
    /// <summary>Color to draw the icon in. With <c>clNone</c> it follows the theme <c>text</c> color.</summary>
    property IconColor: TColor read FIconColor write SetIconColor default clNone;
    /// <summary>
    ///   Icon name in the <c>SvgIcons</c> registry. If empty, <c>Application.Icon</c> is used.
    /// </summary>
    /// <remarks>
    ///   Warning: being SVG, it is drawn each time at the size the tray asks for — no blur from stretching a 16px
    ///   bitmap at high scales.
    /// </remarks>
    property IconName: string read FIconName write SetIconName;
    /// <summary>Whether to intercept minimizing and hide the window to the tray.</summary>
    property MinimizeToTray: Boolean read FMinimizeToTray write FMinimizeToTray default False;
    /// <summary>Time until the notification popup disappears by itself (ms). <c>0</c> means it does not
/// disappear.</summary>
    property ToastDuration: Integer read FToastDuration write FToastDuration default 4000;
    /// <summary>When the notification popup is clicked. The popup closes before that.</summary>
    property OnToastClick: TNotifyEvent read FOnToastClick write FOnToastClick;
    /// <summary>When deciding the size of the notification popup. Values are logical (96 DPI).</summary>
    property OnToastMeasure: TTrayToastMeasureEvent read FOnToastMeasure write FOnToastMeasure;
    /// <summary>When drawing the content of the notification popup yourself. The default look if not
/// attached.</summary>
    property OnToastPaint: TTrayToastPaintEvent read FOnToastPaint write FOnToastPaint;
    /// <summary>Its own menu shown on right click. Created when asked for.</summary>
    /// <remarks>
    ///   Warning: there is no need to make a separate <c>TPopupMenu</c>. Put items here and the tray makes and shows
    ///   the menu inside itself — keeping the tray's menu as a separate component adds a name to the form, and if
    ///   you forget the line connecting the two, right click silently does nothing.
    ///   <para>Warning: no new item type was made — it is <c>TMenuItem</c> as is.
    ///   Icons, shortcuts, submenus, <c>Action</c> and <c>OnUpdate</c> all come along.</para>
    ///   <para>Warning: if <c>PopupMenu</c> is set, it wins — code that used an already made menu works as
    ///   before.</para>
    ///   <para>Warning: in code, attach with <c>Menu.AddItem('설정…', proc)</c>.
    ///   Anonymous methods are not stored in the form file, so make such items in code.</para>
    /// </remarks>
    property Menu: TPopupMenu read OwnMenu;
    /// <summary>Menu to show on right click. If set, this is shown instead of <see cref="MenuItems"/>.</summary>
    property PopupMenu: TPopupMenu read FPopupMenu write SetPopupMenu;
    /// <summary>Whether to sweep the notification area ghosts once at startup.</summary>
    /// <remarks>Warning: calls <see cref="PurgeGhosts"/> — the cost is a few messages.</remarks>
    property PurgeGhostsOnStart: Boolean read FPurgeGhostsOnStart write FPurgeGhostsOnStart default True;
    /// <summary>Whether double clicking the tray icon brings the window back.</summary>
    property RestoreOnDblClick: Boolean read FRestoreOnDblClick write FRestoreOnDblClick default True;
    /// <summary>Current state. Changing it changes the icon.</summary>
    /// <remarks>
    ///   Warning: in <c>tsBusy</c>, if there are two or more <see cref="BusyFrames"/>, they are cycled at
    ///   <see cref="AnimateInterval"/> intervals. If empty, the single <see cref="BusyIcon"/> shows still.
    ///   Warning: if the picture of that state is empty, it falls back to <c>IconName</c> and
    ///   <c>Application.Icon</c> — the function does not stop.
    /// </remarks>
    property State: TTrayState read FState write SetState default tsNormal;
    /// <summary>Normal picture.</summary>
    property NormalIcon: TTrayGlyph read FNormalIcon write SetNormalIcon;
    /// <summary>Picture when resting or unavailable.</summary>
    property InactiveIcon: TTrayGlyph read FInactiveIcon write SetInactiveIcon;
    /// <summary>Picture while working. Used when <see cref="BusyFrames"/> is empty.</summary>
    property BusyIcon: TTrayGlyph read FBusyIcon write SetBusyIcon;
    /// <summary>Pictures to show in turn while working.</summary>
    property BusyFrames: TTrayFrames read FBusyFrames write SetBusyFrames stored IsBusyFramesStored;
    /// <summary>Length of one animation frame (milliseconds).</summary>
    /// <remarks>
    ///   Warning: fast blinking in the notification area means "look at me" and reads as an error.
    ///   Working is normal operation, so keep it slow.
    /// </remarks>
    property AnimateInterval: Cardinal read FAnimateInterval write SetAnimateInterval default 400;
    /// <summary>Length of the picture of disappearing into the tray (milliseconds). <c>0</c> draws none.</summary>
    /// <remarks>
    ///   Warning: if short it is not seen. At 180, <c>AnimateWindow</c> returns <c>True</c> and actually spends
    ///   that time, yet to the eye it looks as if nothing happened.
    ///   Warning: if too long it feels like the time closing takes — the default is in between.
    /// </remarks>
    property AnimateMs: Integer read FAnimateMs write FAnimateMs default 600;
    /// <summary>
    ///   Whether to identify the icon by GUID. When on, it removes the ghost left by the previous run at startup.
    /// </summary>
    /// <remarks>
    ///   Warning: the real reason ghosts remain is that a dead process could not call <c>NIM_DELETE</c>, and when
    ///   identified by (window handle, ID) it cannot be removed after the window is gone — the handle no longer
    ///   exists. Identified by GUID, the next run calls <c>NIM_DELETE</c> with the same GUID and removes it for
    ///   sure.
    ///   Warning: it is bound to the executable path — Windows remembers the GUID together with the exe path, so
    ///   moving the exe makes <c>NIM_ADD</c> fail. Then it falls back automatically to the (window handle, ID) way
    ///   (this path is often taken when rebuilding during development).
    /// </remarks>
    property UseGuid: Boolean read FUseGuid write FUseGuid default True;
    /// <summary>Whether the icon is in the tray. Unlike Delphi: False after setting True when the notification area did
    /// not take it (no task bar yet, at sign-in); it is put there by itself when the task bar comes.</summary>
    property Visible: Boolean read FVisible write SetVisible default False;

    /// <summary>When a balloon notification was clicked (<c>True</c>) or just disappeared (<c>False</c>).</summary>
    property OnBalloon: TBalloonEvent read FOnBalloon write FOnBalloon;
    /// <summary>When the tray icon is left clicked.</summary>
    property OnClick: TNotifyEvent read FOnClick write FOnClick;
    /// <summary>When the tray icon is left double clicked.</summary>
    property OnDblClick: TNotifyEvent read FOnDblClick write FOnDblClick;
  end;

implementation

{$REGION 'uses'}
uses
  System.Hash,
  System.Math,
  System.Win.Registry,
  Vcl.UIAProvider;
{$ENDREGION}

type
  /// <summary>최상위 예외 필터. RTL 의 <c>TFNTopLevelExceptionFilter</c> 는 <c>TFarProc</c>
  ///   (형 없는 포인터)라 호출하려면 이렇게 형을 붙여야 한다.</summary>
  TTopLevelFilter = function(AInfo: Pointer): LongInt; stdcall;

var
  { 주의: 살아 있는 인스턴스 목록. 무너지는 순간 이 목록을 훑어 아이콘을 걷어낸다.
    유닛 변수인 이유: 아래 TrayLastResort 가 <b>평범한 함수</b>여야 하는데
    (SetUnhandledExceptionFilter 가 stdcall 함수 포인터를 받는다) strict private
    class var 는 같은 유닛에서도 보이지 않는다. }
  GTrayInstances: TList<TTrayIcon> = nil;
  { 주의: <c>TTopLevelFilter</c> 가 아니라 <b>Pointer</b> 다 — 프로시저형 변수는
    형변환 문맥에서 "호출" 로 파싱돼(E2035) 넘길 수가 없다. 부를 때만 형을 씌운다. }
  GPrevFilter: Pointer = nil;
  GFilterInstalled: Boolean = False;

/// <summary>마지막 방어선 필터를 건다(한 번만). 첫 인스턴스가 부른다.</summary>
procedure InstallTrayLastResort; forward;

const
  { Winapi.Windows 에 없다(SDK 매크로다) }
  CONTINUE_SEARCH = LongInt(0);

  { 트레이 아이콘이 우리 메시지 창으로 보내는 콜백 메시지 }
  WM_SC_TRAY = WM_APP + $137;
  { 아이콘이 하나뿐이라 ID 는 고정이면 된다(GUID 를 못 쓸 때만 의미가 있다) }
  TRAY_UID = 1;
  MAX_TIP = 127;
  MAX_INFO = 255;
  { 기본 알림 창의 모서리 반지름(96DPI 논리값). 그리기와 창 영역이 <같은 값>을 써야
    모서리가 어긋나지 않는다. }
  TOAST_CORNER_RADIUS = 8;
  MAX_INFO_TITLE = 63;

{ 주의: <b>앱 테마가 아니라 <u>작업표시줄</u> 테마를 본다.</b> 둘은 따로 논다 — 앱을 밝은
  테마로 쓰면서 윈도 작업표시줄은 어둡게 두는 조합이 흔하다. 앱 테마의 <c>text</c> 색을
  그대로 쓰면 그때 <b>어두운 글리프가 어두운 작업표시줄에 얹혀 보이지 않는다</b>.
  주의: 값이 없으면(구형 OS 등) 어두운 작업표시줄로 본다 — 윈도 기본값이 그쪽이다. }
function SystemUsesLightTaskbar: Boolean;
begin
  Result := False;

  var LReg := TRegistry.Create(KEY_READ);
  try
    try
      LReg.RootKey := HKEY_CURRENT_USER;
      if LReg.OpenKeyReadOnly('Software\Microsoft\Windows\CurrentVersion\Themes\Personalize') then
      begin
        try
          if LReg.ValueExists('SystemUsesLightTheme') then
          begin
            Result := LReg.ReadInteger('SystemUsesLightTheme') <> 0;
          end;
        finally
          LReg.CloseKey;
        end;
      end;
    except
      { 레지스트리를 못 읽어도 아이콘은 떠야 한다 — 기본값(어두운 작업표시줄)으로 간다. }
    end;
  finally
    LReg.Free;
  end;
end;

function DefaultIconColor: TColor;
begin
  if SystemUsesLightTaskbar then
  begin
    Result := TColor($00202020);
  end
  else
  begin
    Result := TColor($00F0F0F0);
  end;
end;

{$REGION 'ghost / 고스트 청소'}

{ 주의: <b>죽은 프로세스는 자기 아이콘을 지울 수 없다.</b> 그래서 청소는 두 갈래다 —
  ① 우리 것: GUID 로 식별해 다음 실행에서 NIM_DELETE (TTrayIcon.FillData 참고)
  ② 남의 것 포함 전부: 알림 영역을 마우스로 훑어 탐색기가 스스로 걷어내게 한다(아래)

  ③ 세 번째 갈래는 <b>지금 죽는 중</b>인 우리다 — 처리되지 않은 예외로 프로세스가
  무너질 때 마지막 필터에서 아이콘을 지운다. TerminateProcess(작업관리자 "작업 끝내기")
  는 <b>어떤 코드도 실행되지 않으므로</b> 여기서 막을 수 없다 — 그건 ①이 다음 실행에서 푼다. }

var
  { 주의: <b>지연 조회다</b>(<c>external</c> 가 아니라). 없는 판에서 <b>프로세스가 아예 뜨지
    못하는</b> 일을 막는다 — 이 저장소가 <c>lumiuia</c> 에서 겪은 그 함정이다. }
  Shell_NotifyIconGetRect: function(const AIdentifier: TNotifyIconIdentifier;
    out AIconLocation: TRect): HRESULT; stdcall = nil;

  { 주의: <c>GetSystemMetrics</c> 는 <b>시스템 DPI</b>만 안다 — PerMonitorV2 앱에서도
    그렇다. 그것으로 재면 150%·200% 화면에서 <b>16px 아이콘</b>을 만들어 트레이에 주고,
    셸이 그것을 늘려 <b>작고 흐리게</b> 보인다. 그래서 DPI 를 받는 쪽을 쓴다.
    주의: <c>GetSystemMetricsForDpi</c> 는 Windows 10 1607+ 다. 없으면 옛 방식으로 돌아간다. }
  GetSystemMetricsForDpi: function(AIndex: Integer; ADpi: UINT): Integer;
    stdcall = nil;
  GetDpiForWindow: function(AWnd: HWND): UINT; stdcall = nil;

{ 트레이가 실제로 요구하는 아이콘 크기.

  주의: <b>작업표시줄의 DPI 로 묻는다</b> — 트레이는 거기 살고, 여러 모니터의 배율이
    다르면 <b>우리 창의 DPI 와 다를 수 있다</b>.
  주의: 못 물으면 <c>GetSystemMetrics</c> 로 돌아간다(옛 판·API 없음). }
function TraySmallIconSize: Integer;
begin
  Result := 0;

  if Assigned(GetSystemMetricsForDpi) and Assigned(GetDpiForWindow) then
  begin
    var LTray := FindWindow('Shell_TrayWnd', nil);

    if LTray <> 0 then
    begin
      var LDpi := GetDpiForWindow(LTray);

      if LDpi > 0 then
      begin
        Result := GetSystemMetricsForDpi(SM_CXSMICON, LDpi);
      end;
    end;
  end;

  if Result <= 0 then
  begin
    Result := GetSystemMetrics(SM_CXSMICON);
  end;

  if Result <= 0 then
  begin
    Result := 16;
  end;
end;

procedure SweepNotifyToolbar(AToolbar: HWND);
begin
  if AToolbar = 0 then
  begin
    Exit;
  end;

  var LRect: TRect;
  if not GetClientRect(AToolbar, LRect) then
  begin
    Exit;
  end;

  { 아이콘 한 칸보다 촘촘히 훑는다 — 칸을 건너뛰면 그 아이콘은 확인되지 않는다. }
  var LStep := 8;
  var LY := LRect.Top + 2;
  while LY < LRect.Bottom do
  begin
    var LX := LRect.Left + 2;
    while LX < LRect.Right do
    begin
      SendMessage(AToolbar, WM_MOUSEMOVE, 0, MakeLParam(LX, LY));
      Inc(LX, LStep);
    end;

    Inc(LY, LStep);
  end;
end;

function FindNotifyToolbar(const ATopClass, AMidClass: string): HWND;
begin
  Result := 0;
  var LTop := FindWindow(PChar(ATopClass), nil);
  if LTop = 0 then
  begin
    Exit;
  end;

  var LWnd := LTop;
  if AMidClass <> '' then
  begin
    for var LPart in AMidClass.Split([';']) do
    begin
      LWnd := FindWindowEx(LWnd, 0, PChar(LPart), nil);
      if LWnd = 0 then
      begin
        Exit;
      end;
    end;
  end;

  Result := FindWindowEx(LWnd, 0, 'ToolbarWindow32', nil);
end;

{$ENDREGION}

{$REGION 'TTrayGlyph'}

constructor TTrayGlyph.Create;
begin
  inherited Create;

  FColor := clNone;
end;

destructor TTrayGlyph.Destroy;
begin
  FreeAndNil(FIcon);

  inherited Destroy;
end;

procedure TTrayGlyph.Assign(ASource: TPersistent);
begin
  if ASource is TTrayGlyph then
  begin
    FSvg := TTrayGlyph(ASource).FSvg;
    FColor := TTrayGlyph(ASource).FColor;
    FreeAndNil(FIcon);
    Changed;

    Exit;
  end;

  inherited Assign(ASource);
end;

procedure TTrayGlyph.Changed;
begin
  if Assigned(FOnChange) then
  begin
    FOnChange(Self);
  end;
end;

function TTrayGlyph.IsEmpty: Boolean;
begin
  Result := Trim(FSvg) = '';
end;

{ 주의: <b>한 번 만들어 두고 다시 쓴다</b> — 아이콘은 배율이 바뀔 때마다 <b>다시 렌더</b>
  하지만 SVG 파싱까지 되풀이할 이유는 없다. <c>Svg</c> 가 바뀌면 버린다. }
function TTrayGlyph.SvgIcon: TSvgIcon;
begin
  Result := nil;

  if IsEmpty then
  begin
    Exit;
  end;

  if not Assigned(FIcon) then
  begin
    try
      FIcon := TSvgIcon.CreateFromSvg(FSvg);
    except
      { 주의: <b>못 읽어도 멎지 않는다</b> — 그 상태만 기본 그림으로 떨어진다. }
      FreeAndNil(FIcon);
    end;
  end;

  Result := FIcon;
end;

procedure TTrayGlyph.SetColor(const AValue: TColor);
begin
  if FColor = AValue then
  begin
    Exit;
  end;

  FColor := AValue;
  Changed;
end;

procedure TTrayGlyph.SetSvg(const AValue: string);
begin
  if FSvg = AValue then
  begin
    Exit;
  end;

  FSvg := AValue;
  FreeAndNil(FIcon);
  Changed;
end;
{$ENDREGION}

{$REGION 'TTrayFrame'}

constructor TTrayFrame.Create(ACollection: TCollection);
begin
  inherited Create(ACollection);

  FGlyph := TTrayGlyph.Create;
  FGlyph.OnChange := GlyphChanged;
end;

destructor TTrayFrame.Destroy;
begin
  FreeAndNil(FGlyph);

  inherited Destroy;
end;

procedure TTrayFrame.Assign(ASource: TPersistent);
begin
  if ASource is TTrayFrame then
  begin
    FGlyph.Assign(TTrayFrame(ASource).FGlyph);

    Exit;
  end;

  inherited Assign(ASource);
end;

function TTrayFrame.GetDisplayName: string;
begin
  Result := Format('%d', [Index]);
end;

procedure TTrayFrame.GlyphChanged(ASender: TObject);
begin
  Changed(False);
end;

procedure TTrayFrame.SetGlyph(const AValue: TTrayGlyph);
begin
  FGlyph.Assign(AValue);
end;
{$ENDREGION}

{$REGION 'TTrayFrames'}

constructor TTrayFrames.Create(AOwner: TPersistent);
begin
  inherited Create(AOwner, TTrayFrame);
end;

function TTrayFrames.Add: TTrayFrame;
begin
  Result := TTrayFrame(inherited Add);
end;

function TTrayFrames.GetItem(AIndex: Integer): TTrayFrame;
begin
  Result := TTrayFrame(inherited Items[AIndex]);
end;

procedure TTrayFrames.SetItem(AIndex: Integer; const AValue: TTrayFrame);
begin
  inherited Items[AIndex] := AValue;
end;
{$ENDREGION}

{$REGION 'TTrayToastWindow'}

destructor TTrayToastWindow.Destroy;
begin
  FreeAndNil(FD2D);

  inherited Destroy;
end;

procedure TTrayToastWindow.SetFocus;
begin
  if not CanTakeFocus(Self) then
  begin
    Exit;
  end;

  inherited SetFocus;
end;

{ 주의: <b>최상위 창은 <u>그리기로</u> 모서리를 둥글게 만들 수 없다.</b> 배경을 둥글게 칠해도
  모서리 밖 네 삼각형은 창이 여전히 차지하고 있어 바탕이 그대로 보인다 — 창 영역 자체를
  잘라야 한다. 자식 컨트롤에는 이 수단이 없어 부모색으로 덮지만(ParentBgColor), 최상위는
  이쪽이 맞다(TToastWindow 가 같은 길을 쓴다).
  주의: <c>+1</c> 은 <c>CreateRoundRectRgn</c> 이 우/하 경계를 배타적으로 보기 때문이다. }
procedure TTrayToastWindow.ApplyRoundRegion;
begin
  if not HandleAllocated then
  begin
    Exit;
  end;

  var LRadius := MulDiv(TOAST_CORNER_RADIUS, CurrentPPI, 96);
  if (LRadius <= 0) or (Width <= 0) or (Height <= 0) then
  begin
    SetWindowRgn(Handle, 0, True);
    Exit;
  end;

  { 영역 소유권은 OS 로 넘어간다 — DeleteObject 금지. }
  SetWindowRgn(Handle,
    CreateRoundRectRgn(0, 0, Width + 1, Height + 1, LRadius * 2, LRadius * 2), True);
end;

procedure TTrayToastWindow.Resize;
begin
  inherited Resize;
  ApplyRoundRegion;
end;

procedure TTrayToastWindow.CreateParams(var AParams: TCreateParams);
begin
  inherited CreateParams(AParams);

  { 주의: <c>WS_EX_NOACTIVATE</c> 가 이 창의 존재 이유다 — 알림이 뜨면서 사용자가
    치고 있던 창의 포커스를 빼앗으면 <b>그다음 글자가 엉뚱한 데로 간다</b>.
    주의: <c>WS_EX_TOOLWINDOW</c> 는 작업 표시줄 항목을 만들지 않게 한다(알림이 목록에
      끼면 Alt+Tab 이 지저분해진다).
    주의: <c>WS_POPUP</c> — 테두리도 캡션도 없다. }
  AParams.Style := WS_POPUP;
  AParams.ExStyle := AParams.ExStyle or WS_EX_NOACTIVATE or WS_EX_TOOLWINDOW or
    WS_EX_TOPMOST;
end;

{ 기본 모양 — 배경 + 제목(굵게) + 본문(접힘).

  주의: <c>OnToastPaint</c> 가 걸려 있으면 <b>그쪽에 통째로 맡긴다</b>. 배경까지 앱이
    그린다 — 반만 맡기면 「내가 그린 것 뒤에 뭐가 깔리지」를 앱이 알아야 한다. }
procedure TTrayToastWindow.Paint;
begin
  if not Assigned(FD2D) then
  begin
    FD2D := TD2DCanvas.Create;
    FD2D.PPI := CurrentPPI;
  end;

  if not FD2D.BeginDraw(Canvas, ClientRect) then
  begin
    Exit;
  end;

  try
    var LIcon := TTrayIcon(FOwnerIcon);

    if Assigned(LIcon) and Assigned(LIcon.OnToastPaint) then
    begin
      LIcon.OnToastPaint(LIcon, FD2D, ClientRect);

      Exit;
    end;

    var LPad := MulDiv(12, CurrentPPI, 96);
    { 주의: 창 영역(ApplyRoundRegion)과 <b>같은 상수</b>를 써야 한다 — 갈리면 잘린 자리와
      칠한 자리가 어긋나 모서리에 실선이 남는다. }
    var LRadius := MulDiv(TOAST_CORNER_RADIUS, CurrentPPI, 96);

    FD2D.FillRoundRect(ClientRect, LRadius, Theme('bg.elevated'));
    FD2D.DrawRoundRectOutline(ClientRect, LRadius, Theme('border'), 1.0, 1.0);

    var LY := LPad;

    if FTitle <> '' then
    begin
      FD2D.SetFont(Font.Name, Font.Size, True);
      FD2D.DrawText(FTitle, LPad, LY, Theme('text'));
      LY := LY + FD2D.TextHeight('Ag') + MulDiv(6, CurrentPPI, 96);
    end;

    if FText <> '' then
    begin
      FD2D.SetFont(Font.Name, Font.Size);
      { 주의: <c>ATrimming = False</c> 라야 낱말 단위로 접힌다 — True 면 한 줄로 두고
        넘치는 것을 <c>…</c> 로 줄인다. }
      FD2D.DrawTextRect(Rect(LPad, LY, ClientWidth - LPad, ClientHeight - LPad),
        FText, taLeftJustify, Theme('text.secondary'), 1.0, 0, False);
    end;
  finally
    FD2D.EndDraw;
  end;
end;
{$ENDREGION}

{$REGION 'TTrayIcon'}

function TTrayIcon.IsBusyFramesStored: Boolean;
begin
  Result := BusyFrames.Count > 0;
end;

constructor TTrayIcon.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);

  FBalloonTimeout := 10000;
  FToastDuration := 4000;
  FIconColor := clNone;
  FPurgeGhostsOnStart := True;
  FRestoreOnDblClick := True;
  FAnimateMs := 600;
  FAnimateInterval := 400;
  FBusyFrame := 0;
  FBusyFrames := TTrayFrames.Create(Self);
  FBusyIcon := TTrayGlyph.Create;
  FBusyIcon.OnChange := GlyphChanged;
  FInactiveIcon := TTrayGlyph.Create;
  FInactiveIcon.OnChange := GlyphChanged;
  FNormalIcon := TTrayGlyph.Create;
  FNormalIcon.OnChange := GlyphChanged;
  FUseGuid := True;

  FTaskbarCreated := RegisterWindowMessage('TaskbarCreated');
  FHandle := AllocateHWnd(TrayWndProc);

  GTrayInstances.Add(Self);

  // 디자이너(IDE 프로세스)에는 걸지 않는다 — 그 필터는 IDE 의 것이다.
  if not (csDesigning in ComponentState) then
  begin
    InstallTrayLastResort;
  end;
end;

destructor TTrayIcon.Destroy;
begin
  { 주의: 프레임 타이머는 주인 없이 만든 것이라 여기서 지우지 않으면 남는다 — 「작업 중」 애니메이션이 도는 채로
    해제되면 다음 틱이 해제된 Self 를 쓴다. 맨 먼저 지운다. }
  FreeAndNil(FFrameTimer);

  UnhookHost;
  Visible := False;

  { 주의: 알림 팝업은 폼 리스트에 없는 창이라 아무도 대신 지워 주지 않는다. }
  HideToast;
  FreeAndNil(FToastTimer);

  if FIcon <> 0 then
  begin
    DestroyIcon(FIcon);
    FIcon := 0;
  end;

  if FHandle <> 0 then
  begin
    DeallocateHWnd(FHandle);
    FHandle := 0;
  end;

  if Assigned(GTrayInstances) then
  begin
    GTrayInstances.Remove(Self);
  end;

  FreeAndNil(FBusyFrames);
  FreeAndNil(FBusyIcon);
  FreeAndNil(FInactiveIcon);
  FreeAndNil(FNormalIcon);

  inherited;
end;

{ ARGB 버퍼를 트레이가 받는 <c>HICON</c> 으로.

  주의: <b>마스크는 전부 0(=불투명)으로 둔다</b> — 32비트 아이콘의 투명도는 알파 채널이
    정하고 마스크는 쓰이지 않는다. 그래도 <b>없으면 CreateIconIndirect 가 실패</b>한다.
  주의: 실패하면 <c>0</c> 이다 — 부르는 쪽이 다음 방법으로 떨어진다. }
function BufferToIcon(const ABuffer: TArray<Cardinal>; ASize: Integer): HICON;
begin
  Result := 0;

  if (ASize <= 0) or (Length(ABuffer) < ASize * ASize) then
  begin
    Exit;
  end;

  var LInfo: TBitmapInfo;
  FillChar(LInfo, SizeOf(LInfo), 0);
  LInfo.bmiHeader.biSize := SizeOf(TBitmapInfoHeader);
  LInfo.bmiHeader.biWidth := ASize;
  LInfo.bmiHeader.biHeight := -ASize;   { RenderBuffer 는 top-down }
  LInfo.bmiHeader.biPlanes := 1;
  LInfo.bmiHeader.biBitCount := 32;
  LInfo.bmiHeader.biCompression := BI_RGB;

  var LDC := CreateCompatibleDC(0);
  if LDC = 0 then
  begin
    Exit;
  end;

  try
    var LBits: Pointer;
    var LColorBmp := CreateDIBSection(LDC, LInfo, DIB_RGB_COLORS, LBits, 0, 0);

    if (LColorBmp = 0) or (LBits = nil) then
    begin
      Exit;
    end;

    try
      Move(ABuffer[0], LBits^, ASize * ASize * SizeOf(Cardinal));

      var LMaskBmp := CreateBitmap(ASize, ASize, 1, 1, nil);
      if LMaskBmp = 0 then
      begin
        Exit;
      end;

      try
        var LIconInfo: TIconInfo;
        FillChar(LIconInfo, SizeOf(LIconInfo), 0);
        LIconInfo.fIcon := True;
        LIconInfo.hbmColor := LColorBmp;
        LIconInfo.hbmMask := LMaskBmp;
        Result := CreateIconIndirect(LIconInfo);
      finally
        DeleteObject(LMaskBmp);
      end;
    finally
      DeleteObject(LColorBmp);
    end;
  finally
    DeleteDC(LDC);
  end;
end;

function TTrayIcon.BuildIcon: HICON;
begin
  Result := 0;

  { 트레이가 요구하는 크기. 배율이 바뀌면 이 값도 바뀌므로 매번 다시 묻는다.
    주의: <c>TraySmallIconSize</c> 주석 참조 — <b>작업표시줄의 DPI</b>로 묻는다. }
  var LSize := TraySmallIconSize;

  { 주의: <b>상태 그림이 있으면 그것이 먼저다</b>.
    비어 있으면 <c>IconName</c> · <c>Application.Icon</c> 으로 떨어진다 —
    상태 그림을 넣지 않은 앱은 그대로 돈다. }
  var LGlyph := ActiveGlyph;

  { 주의: <c>Assigned</c> 는 <b>변수만</b> 받는다 — 함수 결과를 넣으면 <c>E2036</c> 다. }
  var LSvg: TSvgIcon := nil;
  if Assigned(LGlyph) then
  begin
    LSvg := LGlyph.SvgIcon;
  end;

  if Assigned(LSvg) then
  begin
    var LGColor := LGlyph.Color;
    if LGColor = clNone then
    begin
      LGColor := FIconColor;
    end;

    if LGColor = clNone then
    begin
      LGColor := DefaultIconColor;
    end;

    var LGBuf: TArray<Cardinal>;
    if LSvg.RenderBuffer(LSize, LGColor, LGBuf) then
    begin
      Result := BufferToIcon(LGBuf, LSize);

      if Result <> 0 then
      begin
        Exit;
      end;
    end;
  end;

  if FIconName = '' then
  begin
    { SVG 이름이 없으면 앱 아이콘을 그대로 쓴다 — 트레이용으로 줄여서 복사한다. }
    if not Application.Icon.Empty then
    begin
      Result := CopyImage(Application.Icon.Handle, IMAGE_ICON, LSize, LSize, 0);
      if Result = 0 then
      begin
        Result := CopyIcon(Application.Icon.Handle);
      end;
    end;

    Exit;
  end;

  var LIcon := SvgIcons.Get(FIconName);
  if LIcon = nil then
  begin
    Exit;
  end;

  var LColor := FIconColor;
  if LColor = clNone then
  begin
    LColor := DefaultIconColor;
  end;

  var LBuf: TArray<Cardinal>;
  if not LIcon.RenderBuffer(LSize, LColor, LBuf) then
  begin
    Exit;
  end;

  var LInfo: TBitmapInfo;
  FillChar(LInfo, SizeOf(LInfo), 0);
  LInfo.bmiHeader.biSize := SizeOf(TBitmapInfoHeader);
  LInfo.bmiHeader.biWidth := LSize;
  LInfo.bmiHeader.biHeight := -LSize;   { RenderBuffer 는 top-down }
  LInfo.bmiHeader.biPlanes := 1;
  LInfo.bmiHeader.biBitCount := 32;
  LInfo.bmiHeader.biCompression := BI_RGB;

  var LDC := CreateCompatibleDC(0);
  if LDC = 0 then
  begin
    Exit;
  end;

  try
    var LBits: Pointer;
    var LColorBmp := CreateDIBSection(LDC, LInfo, DIB_RGB_COLORS, LBits, 0, 0);
    if LColorBmp = 0 then
    begin
      Exit;
    end;

    try
      Move(LBuf[0], LBits^, LSize * LSize * SizeOf(Cardinal));

      { 주의: 마스크는 전부 0(=불투명)으로 둔다 — 32비트 아이콘의 투명도는 알파 채널이
        정하고 마스크는 쓰이지 않는다. 그래도 <b>없으면 CreateIconIndirect 가 실패</b>한다. }
      var LMaskBmp := CreateBitmap(LSize, LSize, 1, 1, nil);
      if LMaskBmp = 0 then
      begin
        Exit;
      end;

      try
        var LIconInfo: TIconInfo;
        FillChar(LIconInfo, SizeOf(LIconInfo), 0);
        LIconInfo.fIcon := True;
        LIconInfo.hbmColor := LColorBmp;
        LIconInfo.hbmMask := LMaskBmp;
        Result := CreateIconIndirect(LIconInfo);
      finally
        DeleteObject(LMaskBmp);
      end;
    finally
      DeleteObject(LColorBmp);
    end;
  finally
    DeleteDC(LDC);
  end;
end;

procedure TTrayIcon.DoBalloon(AClicked: Boolean);
begin
  if Assigned(FOnBalloon) then
  begin
    FOnBalloon(Self, AClicked);
  end;
end;

procedure TTrayIcon.DoClick;
begin
  if Assigned(FOnClick) then
  begin
    FOnClick(Self);
  end;
end;

{ 주의: <b>이미 떠 있으면 <u>앞으로만</u> 가져오고 이벤트를 쏘지 않는다</b>.
    트레이 아이콘은 <b>여러 길</b>로 같은 창을 부른다(더블클릭 · 메뉴 「설정…」 ·
    둘째 실행이 보낸 신호). 그때마다 앱의 핸들러가 <b>창을 다시 꾸리면</b> 사용자가
    방금 고른 값이 원래대로 돌아간다.
    주의: <b>그 방어를 여기서 한다</b> — 쓰는 쪽이 아무것도 안 해도 중복해서 뜨지 않는다.
    주의: <b>최소화는 「떠 있음」이 아니다</b>. <c>Visible</c> 은 참인데 화면에 없으므로
      되살려야 한다 — <c>IsIconic</c> 으로 가른다. 이 갈래를 빠뜨리면 <b>작업표시줄로
      내린 창을 다시 부를 수 없다</b>.
    주의: 전경 전환은 트레이를 누른 <b>직후</b>라 허용된다(<c>RestoreApp</c> 주석 참조). }
procedure TTrayIcon.DoDblClick;
begin
  var LForm := ResolveHostForm;

  if Assigned(LForm) and LForm.HandleAllocated and LForm.Showing and
     not IsIconic(LForm.Handle) then
  begin
    SetForegroundWindow(LForm.Handle);

    Exit;
  end;

  if Assigned(FOnDblClick) then
  begin
    FOnDblClick(Self);
  end;

  if FRestoreOnDblClick then
  begin
    RestoreApp;
  end;
end;

function TTrayIcon.FillData(out AData: TNotifyIconDataW; AFlags: UINT): Boolean;
begin
  FillChar(AData, SizeOf(AData), 0);
  AData.cbSize := SizeOf(TNotifyIconDataW);
  AData.Wnd := FHandle;
  AData.uID := TRAY_UID;
  AData.uFlags := AFlags;
  AData.uCallbackMessage := WM_SC_TRAY;

  if FUseGuid then
  begin
    if IsEqualGUID(FGuid, TGUID.Empty) then
    begin
      { 주의: 실행 파일 경로 + 컴포넌트 이름으로 만든다 — 다시 실행해도 같은 값이라야
        지난 판이 남긴 아이콘을 지울 수 있다. 앱이 여럿이어도 서로 부딪히지 않는다. }
      var LSeed := LowerCase(ParamStr(0)) + '|' + Name;
      var LDigest := THashMD5.GetHashBytes(LSeed);
      Move(LDigest[0], FGuid, SizeOf(TGUID));
    end;

    AData.guidItem := FGuid;
    AData.uFlags := AData.uFlags or NIF_GUID;
  end;

  Result := True;
end;

{ 주의: <b>알림 영역에서 이 아이콘이 차지한 자리.</b> <c>Shell_NotifyIconGetRect</c> 는
  Windows 7 부터 있고 <b>지연 임포트</b>라 그 아래 판에서도 프로세스가 뜬다.
  주의: <b>GUID 로 등록했으면 GUID 로 물어야 한다</b> — (창 핸들, ID) 로 물으면 못 찾는다.
    등록 방식과 <b>같은 열쇠</b>를 써야 한다(<c>FillData</c> 참조).
  주의: 못 얻는 경우가 흔하다(아이콘이 <b>숨김 영역</b>에 있거나 탐색기가 막 뜬 직후).
    그때는 애니메이션을 <b>생략</b>한다 — 엉뚱한 자리로 빨려 들어가는 것보다 낫다. }
function TTrayIcon.GetIconRect(out ARect: TRect): Boolean;
begin
  Result := False;
  ARect := TRect.Empty;

  if not Assigned(Shell_NotifyIconGetRect) then
  begin
    Exit;
  end;

  var LId: TNotifyIconIdentifier;
  FillChar(LId, SizeOf(LId), 0);
  LId.cbSize := SizeOf(LId);

  if FUseGuid and not IsEqualGUID(FGuid, TGUID.Empty) then
  begin
    LId.guidItem := FGuid;
  end
  else
  begin
    LId.hWnd := FHandle;
    LId.uID := TRAY_UID;
  end;

  try
    Result := Shell_NotifyIconGetRect(LId, ARect) = S_OK;
  except
    { 지연 임포트가 터져도 애니메이션은 없어도 되는 것이다. }
    Result := False;
  end;

  if Result then
  begin
    Result := not ARect.IsEmpty;
  end;
end;

{ 주의: <b>창이 트레이 쪽으로 사라지는 그림.</b>
  주의: <b><c>DrawAnimatedRects</c> 는 쓰지 않는다</b>. 그쪽이
    「창 최소화」에 쓰이는 옛 API 라 자연스러운 선택으로 보이지만, <b>DWM 이 켜진
    Vista 이후에는 사실상 아무것도 그리지 않는다</b> — 그런데 <c>True</c> 를 돌려준다.
    로그에는 「그림=True」가 찍히고 화면에는 아무 일도 없어서, <b>성공했다고 믿고
    다른 데를 뒤지게</b> 된다.
  주의: <c>AnimateWindow</c> 는 <b>감추기까지 함께</b> 한다 — 그래서 이 뒤에 <c>Hide</c> 를
    부르면 두 번 감추는 셈이지만, VCL 의 <c>Visible</c> 상태를 맞춰야 하므로 그대로 둔다.
  주의: 방향은 <b>트레이 쪽</b>으로 잡는다. 알림 영역은 대개 오른쪽 아래지만 작업표시줄을
    위나 왼쪽에 둔 사람이 있어 <b>아이콘 자리를 재서</b> 정한다.
  주의: <b>실패해도 그만이다</b> — 창은 부르는 쪽이 어차피 감춘다. }
procedure TTrayIcon.AnimateToTray(AWnd: HWND; AReverse: Boolean);
begin
  { the animation hides the window itself, which tells the hook again (WM_SHOWWINDOW) }
  if (FAnimateMs <= 0) or FAnimating then
  begin
    Exit;
  end;

  if (AWnd = 0) or not IsWindow(AWnd) then
  begin
    Exit;
  end;

  var LIcon: TRect;
  var LWin: TRect;

  if not GetIconRect(LIcon) or not GetWindowRect(AWnd, LWin) then
  begin
    Exit;
  end;

  { 창 복판에서 아이콘 복판으로 가는 방향. }
  var LFlags: DWORD := AW_SLIDE or AW_BLEND;

  if LIcon.CenterPoint.X > LWin.CenterPoint.X then
  begin
    LFlags := LFlags or AW_HOR_POSITIVE;
  end
  else
  if LIcon.CenterPoint.X < LWin.CenterPoint.X then
  begin
    LFlags := LFlags or AW_HOR_NEGATIVE;
  end;

  if LIcon.CenterPoint.Y > LWin.CenterPoint.Y then
  begin
    LFlags := LFlags or AW_VER_POSITIVE;
  end
  else
  if LIcon.CenterPoint.Y < LWin.CenterPoint.Y then
  begin
    LFlags := LFlags or AW_VER_NEGATIVE;
  end;

  if AReverse then
  begin
    { 주의: 되살릴 때는 반대 방향에서 들어온다 — 같은 축을 뒤집는다. }
    if (LFlags and AW_HOR_POSITIVE) <> 0 then
    begin
      LFlags := (LFlags and not AW_HOR_POSITIVE) or AW_HOR_NEGATIVE;
    end
    else
    if (LFlags and AW_HOR_NEGATIVE) <> 0 then
    begin
      LFlags := (LFlags and not AW_HOR_NEGATIVE) or AW_HOR_POSITIVE;
    end;

    if (LFlags and AW_VER_POSITIVE) <> 0 then
    begin
      LFlags := (LFlags and not AW_VER_POSITIVE) or AW_VER_NEGATIVE;
    end
    else
    if (LFlags and AW_VER_NEGATIVE) <> 0 then
    begin
      LFlags := (LFlags and not AW_VER_NEGATIVE) or AW_VER_POSITIVE;
    end;
  end
  else
  begin
    LFlags := LFlags or AW_HIDE;
  end;

  FAnimating := True;
  try
    AnimateWindow(AWnd, FAnimateMs, LFlags);
  finally
    FAnimating := False;
  end;
end;

procedure TTrayIcon.HideApp(AAnimate: Boolean);
begin
  { The icon comes first, before the animation too: that goes to where the icon is. Without one nothing would bring the
    window back. }
  Visible := True;
  if not FVisible then
  begin
    Exit;
  end;

  var LForm := ResolveHostForm;
  if Assigned(LForm) then
  begin
    { 주의: <b>감추기 <u>직전</u></b>에 그린다 — <c>AnimateWindow</c> 는 감추기까지 함께 하지만
      VCL 의 <c>Visible</c> 상태를 맞추려면 <c>Hide</c> 도 불러야 한다. }
    if AAnimate and LForm.Showing then
    begin
      AnimateToTray(LForm.Handle, False);
    end;

    LForm.Hide;
  end;

  { MainFormOnTaskBar 가 꺼진 앱은 작업표시줄 단추가 Application.Handle 에 달려 있어
    폼만 감춰서는 단추가 남는다. }
  if not Application.MainFormOnTaskBar then
  begin
    ShowWindow(Application.Handle, SW_HIDE);
  end;
end;

procedure TTrayIcon.HookHost;
begin
  if FHostHooked or (csDesigning in ComponentState) then
  begin
    Exit;
  end;

  FHostForm := ResolveHostForm;
  if not Assigned(FHostForm) then
  begin
    Exit;
  end;

  { 주의: 기존 핸들러를 보관해 <b>반드시 체인</b>한다. 덮어쓰면 폼·VCL 의 내부 처리가
    조용히 끊긴다. 소멸자에서 되돌린다. }
  FPrevHostProc := FHostForm.WindowProc;
  FHostForm.WindowProc := HostWndProc;
  FHostForm.FreeNotification(Self);
  FHostHooked := True;
end;

procedure TTrayIcon.HostWndProc(var AMessage: TMessage);
begin
  case AMessage.Msg of
    WM_SYSCOMMAND:
      { 주의: 하위 4비트는 시스템이 쓰므로 마스크한다(문서화된 요구사항) —
        안 하면 최대화·이동 같은 다른 명령까지 최소화로 오인한다. }
      if FMinimizeToTray and ((AMessage.WParam and $FFF0) = SC_MINIMIZE) then
      begin
        HideApp;

        if FVisible then
        begin
          AMessage.Result := 0;

          Exit;
        end;
      end;

    WM_CLOSE:
      if FCloseToTray and not Application.Terminated then
      begin
        HideApp;

        if FVisible then
        begin
          AMessage.Result := 0;

          Exit;
        end;
      end;

    WM_SHOWWINDOW:
      { 주의: <b>창이 감춰지는 순간을 <u>여기서</u> 잡는다</b>.
        앱마다 <c>HideApp</c> 을 불러 주기를 기대할 수 없다 — <c>caNone</c> 으로 VCL 의
        종료 분기를 건너뛰려고 <c>DoClose</c> 에서 <c>Hide</c> 를 <b>직접</b> 부르는 앱이 있다.
        주의: <c>WM_SHOWWINDOW</c> 는 <c>ShowWindow</c> 직후에 오며 <b>아직 화면에 남아 있다</b> —
          그래서 시작 사각형을 얻을 수 있다.
        주의: <c>LParam</c> 이 0 이어야 한다 — 부모가 감춰져 따라가는 경우(다른 값)는
          사용자가 트레이로 보낸 것이 아니다.
        주의: <b>아이콘이 보일 때만</b> 그린다 — 트레이로 간다는 뜻이다.
        주의: 종료 중에는 안 그린다 — 끝나는 창이 빨려 들어갈 이유가 없다. }
      if (AMessage.WParam = 0) and (AMessage.LParam = 0) and
         FVisible and not Application.Terminated then
      begin
        var LForm := ResolveHostForm;

        if Assigned(LForm) and LForm.HandleAllocated then
        begin
          AnimateToTray(LForm.Handle, False);
        end;
      end;

    WM_ENDSESSION:
      { 주의: 로그오프·종료에서는 감추지 않는다 — 시스템이 기다려 주지 않아 아이콘이
        고스트로 남는다. 여기서 먼저 걷어낸다. }
      if AMessage.WParam <> 0 then
      begin
        Visible := False;
      end;
  end;

  if Assigned(FPrevHostProc) then
  begin
    FPrevHostProc(AMessage);
  end;
end;

procedure TTrayIcon.Loaded;
begin
  inherited;

  if csDesigning in ComponentState then
  begin
    Exit;
  end;

  EnsureStarted;

  if FVisible then
  begin
    { .dfm 이 Visible=True 로 실었으면 여기서 실제로 올린다 — 세터는 로딩 중에
      아무것도 하지 않는다(핸들·아이콘이 아직 없다). }
    FVisible := False;
    Visible := True;
  end;
end;

procedure TTrayIcon.Notification(AComponent: TComponent; AOperation: TOperation);
begin
  inherited;

  if AOperation <> opRemove then
  begin
    Exit;
  end;

  if AComponent = FPopupMenu then
  begin
    FPopupMenu := nil;
  end;

  { 주의: 폼이 먼저 사라지면 훅을 되돌릴 대상이 없다 — 표시만 지우고 만지지 않는다. }
  if AComponent = FHostForm then
  begin
    FHostForm := nil;
    FHostHooked := False;
    FPrevHostProc := nil;
  end;
end;

class procedure TTrayIcon.PurgeGhosts;
begin
  SweepNotifyToolbar(FindNotifyToolbar('Shell_TrayWnd', 'TrayNotifyWnd;SysPager'));
  SweepNotifyToolbar(FindNotifyToolbar('NotifyIconOverflowWindow', ''));
end;

function TTrayIcon.ResolveHostForm: TCustomWinForm;
begin
  if Assigned(FHostForm) then
  begin
    Exit(FHostForm);
  end;

  var LOwner := Owner;
  while Assigned(LOwner) do
  begin
    if LOwner is TCustomWinForm then
    begin
      Exit(TCustomWinForm(LOwner));
    end;

    LOwner := LOwner.Owner;
  end;

  Result := Application.MainForm;
end;

procedure TTrayIcon.RestoreApp(AAnimate: Boolean);
begin
  var LForm := ResolveHostForm;
  if not Assigned(LForm) then
  begin
    Exit;
  end;

  if not Application.MainFormOnTaskBar then
  begin
    ShowWindow(Application.Handle, SW_SHOW);
  end;

  { 주의: <b>펼쳐지는 그림은 <u>보이기 전</u>에 그린다</b> — 창이 이미 떠 있으면
    애니메이션이 그 위에 겹쳌 깜박거리기만 한다.
    주의: 끝 사각형이 필요해 <c>Handle</c> 을 쓰는데, 감춰져 있어도 크기는 남아 있다. }
  if AAnimate then
  begin
    AnimateToTray(LForm.Handle, True);
  end;

  LForm.Show;
  if LForm.WindowState = wsMinimized then
  begin
    LForm.WindowState := wsNormal;
  end;

  Application.Restore;

  { 주의: 트레이를 누른 <b>직후</b>라 전경 전환이 허용된다 — 다른 계기로 부르면
    윈도가 막아 작업표시줄 단추만 깜빡인다. }
  SetForegroundWindow(LForm.Handle);
end;

procedure TTrayIcon.SetHint(const AValue: string);
begin
  if FHint = AValue then
  begin
    Exit;
  end;

  FHint := AValue;
  UpdateIcon;
end;

procedure TTrayIcon.SetIconColor(const AValue: TColor);
begin
  if FIconColor = AValue then
  begin
    Exit;
  end;

  FIconColor := AValue;
  UpdateIcon;
end;

procedure TTrayIcon.SetIconName(const AValue: string);
begin
  if FIconName = AValue then
  begin
    Exit;
  end;

  FIconName := AValue;
  UpdateIcon;
end;

{ 제 메뉴 — 처음 물을 때 만든다.

  주의: <c>SetSubComponent(True)</c> 가 있어야 <b>폼 스트리밍이 이것을 제 것으로</b> 본다.
    안 하면 <c>.dfm</c> 에 이름 없는 컴포넌트로 따로 나가거나, 이름이 겹쳐 죽는다.
  주의: <c>Owner</c> 는 트레이 자신이다 — 트레이가 사라질 때 함께 사라진다. }
{ 팝업을 놓을 자리 — 트레이 아이콘 <b>위</b>.

  주의: <c>Shell_NotifyIconGetRect</c> 가 아이콘의 화면 사각형을 준다(윈도 7+).
    실패하면(숨김 영역에 있거나 옛 윈도) <b>작업 표시줄이 있는 모니터의 작업
    영역 오른쪽 아래</b>로 물러난다 — 시스템 알림이 뜨는 그 자리다.
  주의: <b>화면 밖으로 나가지 않게</b> 작업 영역 안으로 되돌린다. }
function TTrayIcon.ToastRect(AWidth, AHeight: Integer): TRect;
begin
  var LGap := MulDiv(8, TraySmallIconSize * 96 div 16, 96);
  var LIconRect := TRect.Empty;
  { 주의: 이미 있는 <c>GetIconRect</c> 를 쓴다 — GUID/핸들 열쇠를 가리는 규칙이
    거기 한 군데 있어야 한다(등록 방식과 같은 열쇠로 물어야 찾는다). }
  var LHasIcon := GetIconRect(LIconRect);

  var LMon: TMonitor;
  if LHasIcon then
  begin
    LMon := Screen.MonitorFromPoint(LIconRect.CenterPoint, mdNearest);
  end
  else
  begin
    LMon := Screen.MonitorFromPoint(Mouse.CursorPos, mdNearest);
  end;

  var LWork := LMon.WorkareaRect;

  if LHasIcon then
  begin
    Result := TRect.Create(LIconRect.CenterPoint.X - AWidth div 2,
      LIconRect.Top - LGap - AHeight, 0, 0);
  end
  else
  begin
    { 주의: 아이콘 자리를 모르면(숨김 영역에 있거나 탐색기가 막 뜼 직후)
      <b>작업 영역 오른쪽 아래</b>로 물러난다 — 시스템 알림이 뜼는 그 자리다. }
    Result := TRect.Create(LWork.Right - LGap - AWidth,
      LWork.Bottom - LGap - AHeight, 0, 0);
  end;

  Result.Width := AWidth;
  Result.Height := AHeight;

  { 주의: 작업 영역 안으로 되돌린다 — 아이콘이 화면 가장자리에 있으면 넘친다. }
  if Result.Right > LWork.Right - LGap then
  begin
    Result.Offset(LWork.Right - LGap - Result.Right, 0);
  end;

  if Result.Left < LWork.Left + LGap then
  begin
    Result.Offset(LWork.Left + LGap - Result.Left, 0);
  end;

  if Result.Top < LWork.Top + LGap then
  begin
    Result.Offset(0, LWork.Top + LGap - Result.Top);
  end;
end;

procedure TTrayIcon.ToastMouseUp(ASender: TObject; AButton: TMouseButton;
  AShift: TShiftState; AX, AY: Integer);
begin
  { 주의: <b>먼저 닫고</b> 알린다 — 앱이 그 안에서 창을 띄우면 알림이 그 뒤에 남는다. }
  HideToast;

  if Assigned(FOnToastClick) then
  begin
    FOnToastClick(Self);
  end;
end;

function TTrayIcon.ShowToast(const ATitle, AText: string): Boolean;
begin
  Result := False;

  if (csDesigning in ComponentState) or (ATitle + AText = '') then
  begin
    Exit;
  end;

  HideToast;

  { 주의: <b>기본 크기</b>는 논리값이다 — 앱이 <c>OnToastMeasure</c> 로 바꿀 수 있고,
    DPI 는 그 <b>뒤에</b> 곱한다(앱이 곱하면 두 번 곱해진다). }
  var LW := 300;
  var LH := 96;

  if Assigned(FOnToastMeasure) then
  begin
    FOnToastMeasure(Self, LW, LH);
  end;

  if (LW <= 0) or (LH <= 0) then
  begin
    Exit;
  end;

  FToast := TTrayToastWindow.CreateNew(nil);
  FToast.FOwnerIcon := Self;
  FToast.FTitle := ATitle;
  FToast.FText := AText;
  FToast.BorderStyle := bsNone;
  FToast.Position := poDesigned;
  FToast.OnMouseUp := ToastMouseUp;

  // 주의: TCustomWinForm.CreateNew 는 DPI 를 맞추지 않아 CurrentPPI 가 96 에 머문다 — 그대로 곱하면
  //   150% 화면에서 알림이 96DPI 크기로 뜬다. ToastRect 와 같은 기준으로 뜰 모니터를 골라 먼저 올린다.
  var LIconRect := TRect.Empty;
  var LMonPt := Mouse.CursorPos;
  if GetIconRect(LIconRect) then
  begin
    LMonPt := LIconRect.CenterPoint;
  end;

  var LMon := Screen.MonitorFromPoint(LMonPt, mdNearest);
  if Assigned(LMon) and (LMon.PixelsPerInch > 0) and (LMon.PixelsPerInch <> FToast.CurrentPPI) then
  begin
    FToast.ScaleForPPI(LMon.PixelsPerInch);
  end;

  var LPPI := FToast.CurrentPPI;
  FToast.BoundsRect := ToastRect(MulDiv(LW, LPPI, 96), MulDiv(LH, LPPI, 96));

  { 주의: <c>SW_SHOWNOACTIVATE</c> — <c>Show</c> 를 쓰면 VCL 이 활성화한다.
    <c>WS_EX_NOACTIVATE</c> 만으로는 모자라다(그쪽은 클릭에 의한 활성화를 막는다). }
  ShowWindow(FToast.Handle, SW_SHOWNOACTIVATE);
  FToast.Visible := True;

  if FToastDuration > 0 then
  begin
    { 주의: <c>TTimer</c> 다 — <c>SetTimer</c> 콜백은 인스턴스를 전역 목록에서
      되짚어야 하고, 이 컴포넌트는 이미 <c>FFrameTimer</c> 를 그렇게 쓴다. }
    if not Assigned(FToastTimer) then
    begin
      FToastTimer := TTimer.Create(nil);
      FToastTimer.OnTimer := ToastTick;
    end;

    FToastTimer.Interval := FToastDuration;
    FToastTimer.Enabled := True;
  end;

  Result := True;
end;

procedure TTrayIcon.ToastTick(ASender: TObject);
begin
  HideToast;
end;

procedure TTrayIcon.HideToast;
begin
  if Assigned(FToastTimer) then
  begin
    FToastTimer.Enabled := False;
  end;

  { 주의: <c>Release</c> 가 아니라 <c>FreeAndNil</c> 이다 — 이 창은 폼 리스트에 없고
    (<c>CreateNew(nil)</c>) 메시지 루프가 <c>Release</c> 를 받아 줄 보장이 없다. }
  FreeAndNil(FToast);
end;

function TTrayIcon.OwnMenu: TPopupMenu;
begin
  if not Assigned(FOwnMenu) then
  begin
    FOwnMenu := TPopupMenu.Create(Self);
    FOwnMenu.SetSubComponent(True);
    FOwnMenu.Name := 'Menu';
  end;

  Result := FOwnMenu;
end;

{ 주의: <b>밖에서 붙인 것이 이긴다</b> — 이미 <c>PopupMenu</c> 로 쓰던 코드가 그대로 돌아야
  한다. 제 메뉴는 <b>항목이 있을 때만</b> 쓴다(빈 메뉴를 띄우면 빈 상자가 뜬다). }
function TTrayIcon.ActiveMenu: TPopupMenu;
begin
  Result := nil;

  if Assigned(FPopupMenu) then
  begin
    Exit(FPopupMenu);
  end;

  if Assigned(FOwnMenu) and (FOwnMenu.Items.Count > 0) then
  begin
    Result := FOwnMenu;
  end;
end;

procedure TTrayIcon.SetPopupMenu(const AValue: TPopupMenu);
begin
  if FPopupMenu = AValue then
  begin
    Exit;
  end;

  FPopupMenu := AValue;
  if Assigned(FPopupMenu) then
  begin
    FPopupMenu.FreeNotification(Self);
  end;
end;

procedure TTrayIcon.EnsureStarted;
begin
  if FStarted or (csDesigning in ComponentState) then
  begin
    Exit;
  end;

  FStarted := True;

  if FPurgeGhostsOnStart then
  begin
    PurgeGhosts;
  end;

  HookHost;
end;

procedure TTrayIcon.SetVisible(const AValue: Boolean);
begin
  FAsked := AValue;

  if FVisible = AValue then
  begin
    Exit;
  end;

  FVisible := AValue;

  if (csDesigning in ComponentState) or (csLoading in ComponentState) then
  begin
    Exit;
  end;

  { 주의: <b><c>Loaded</c> 는 <u>.dfm 으로 스트리밍된</u> 컴포넌트에만 불린다.</b> 코드로
    <c>Create</c> 해서 쓰면 한 번도 안 불려 <c>PurgeGhostsOnStart</c> 와 <c>HookHost</c> 가
    <b>통째로 건너뛰어진다</b> — 트레이 앱은 대개 코드로 만들므로 이쪽이 오히려 흔한 길이다.
    고스트가 걷히지 않으면 알림 영역에 <b>죽은 아이콘이 여러 개</b> 쌓이고,
    그중 하나를 오른쪽 클릭하면 <b>「메뉴가 안 뜬다」</b>로 겪는다. 죽은 아이콘은 주인 프로세스가 없어 아무 반응이 없는데, 살아 있는 아이콘과 <b>똑같이
    보인다</b> — 그래서 앱 쪽을 아무리 뒤져도 원인이 안 나온다.
    주의: <c>Loaded</c> 와 여기 중 <b>먼저 오는 쪽</b>에서 한 번만 한다. }
  EnsureStarted;

  if FVisible then
  begin
    if FIcon = 0 then
    begin
      FIcon := BuildIcon;
    end;

    var LData: TNotifyIconDataW;
    FillData(LData, NIF_ICON or NIF_MESSAGE or NIF_TIP or NIF_SHOWTIP);
    LData.hIcon := FIcon;
    StrLCopy(LData.szTip, PChar(FHint), MAX_TIP);

    if not Shell_NotifyIconW(NIM_ADD, @LData) then
    begin
      { 주의: 지난 실행이 <b>같은 GUID 로</b> 남긴 고스트가 있으면 NIM_ADD 가 실패한다.
        그 고스트를 지우고 한 번 더 시도하는 것이 바로 고스트 자동 회수다. }
      if FUseGuid then
      begin
        Shell_NotifyIconW(NIM_DELETE, @LData);
      end;

      if not Shell_NotifyIconW(NIM_ADD, @LData) then
      begin
        { 주의: exe 를 옮기거나 다시 빌드하면 GUID 등록이 막힌다(윈도가 GUID 를 경로와
          함께 기억한다). 그때는 (창 핸들, ID) 방식으로 물러난다 — 고스트 자동
          회수는 못 하지만 아이콘은 뜬다. }
        FUseGuid := False;
        FillData(LData, NIF_ICON or NIF_MESSAGE or NIF_TIP or NIF_SHOWTIP);
        LData.hIcon := FIcon;
        StrLCopy(LData.szTip, PChar(FHint), MAX_TIP);
        if not Shell_NotifyIconW(NIM_ADD, @LData) then
        begin
          FVisible := False;

          Exit;
        end;
      end;
    end;

    FAdded := True;

    { 버전 4 — 좌표가 실려 오고 WM_CONTEXTMENU 로 메뉴 시점을 정확히 알 수 있다.
      주의: <b>성공 여부를 반드시 기억한다.</b> 실패하면 옆 규약이라 <c>wParam</c> 이
      좌표가 아니라 <b>아이콘 ID</b>다 — 그걸 모르고 좌표로 쓰면 메뉴가 화면
      구석에 뜼고 사용자는 「안 뜨는다」고 느낀다(<c>TrayWndProc</c> 주석 참조). }
    LData.uVersion := NOTIFYICON_VERSION_4;
    FVersion4 := Shell_NotifyIconW(NIM_SETVERSION, @LData);
  end
  else
  begin
    if FAdded then
    begin
      var LData: TNotifyIconDataW;
      FillData(LData, 0);
      Shell_NotifyIconW(NIM_DELETE, @LData);
      FAdded := False;
      FVersion4 := False;
    end;
  end;
end;

procedure TTrayIcon.ShowBalloon(const ATitle, AText: string; AKind: TBalloonKind);
begin
  if (AText = '') or not FAdded then
  begin
    Exit;
  end;

  var LData: TNotifyIconDataW;
  FillData(LData, NIF_INFO);
  StrLCopy(LData.szInfo, PChar(AText), MAX_INFO);
  StrLCopy(LData.szInfoTitle, PChar(ATitle), MAX_INFO_TITLE);
  LData.uTimeout := FBalloonTimeout;

  case AKind of
    bkInfo:
      LData.dwInfoFlags := NIIF_INFO;
    bkWarning:
      LData.dwInfoFlags := NIIF_WARNING;
    bkError:
      LData.dwInfoFlags := NIIF_ERROR;
  else
    LData.dwInfoFlags := NIIF_NONE;
  end;

  Shell_NotifyIconW(NIM_MODIFY, @LData);
end;

var
  { an icon's menu is being filled or is open: another click does not open it once more inside that. Not a field: a
    command of the menu may free the icon }
  TrayMenuOpen: Boolean;

procedure TTrayIcon.TrayWndProc(var AMessage: TMessage);
begin
  { A new task bar (Explorer started again, or only now at sign-in) has no icons: put it there. Also when an earlier
    try failed because there was no task bar yet. }
  if (FTaskbarCreated <> 0) and (AMessage.Msg = FTaskbarCreated) then
  begin
    if FAsked then
    begin
      FAdded := False;
      FVisible := False;
      Visible := True;
    end;

    Exit;
  end;

  { 주의: <b>여기가 아이콘을 다시 그리는 자리다.</b> 트레이 아이콘의 크기와 색은 <b>앱이 아니라
    시스템</b>이 정한다 — 화면 배율이 바뀌면 요구 크기가(16→20→24) 달라지고, 밝은/어두운
    작업표시줄이 바뀌면 색을 뒤집어야 한다. 둘 다 이 브로드캐스트로 온다.
    주의: <c>AllocateHWnd</c> 가 만든 창은 부모가 없는 <b>최상위 창</b>이라 브로드캐스트가 닿는다
    (메시지 전용 창 HWND_MESSAGE 였다면 오지 않는다). }
  if (AMessage.Msg = WM_SETTINGCHANGE) or (AMessage.Msg = WM_THEMECHANGED) or
     (AMessage.Msg = WM_DPICHANGED) then
  begin
    UpdateIcon;
  end;

  if AMessage.Msg <> WM_SC_TRAY then
  begin
    AMessage.Result := DefWindowProc(FHandle, AMessage.Msg, AMessage.WParam, AMessage.LParam);

    Exit;
  end;

  { 버전 4: wParam = 화면 좌표, LOWORD(lParam) = 사건 }
  var LEvent := LoWord(AMessage.LParam);

  { 주의: <b>좌표가 <c>wParam</c> 에 실리는 것은 버전 4 일 때뿐이다.</b> <c>NIM_SETVERSION</c>
    이 먹지 않으면 옛 규약이라 <c>wParam</c> 은 <b>아이콘 ID</b>다 — 그 값을 좌표로 읽으면
    메뉴가 <b>화면 왼쪽 위 구석</b>(1, 0)에 뜬다. 사용자는 트레이 옆을 보고 있으므로
    <b>「메뉴가 안 뜬다」로 겪는다</b> — 실제로는 떠 있고 엉뚱한 데 있다.
    합성 메시지에 <b>진짜 좌표</b>를 실어 보내는 시험으로는 이 결함이 드러나지 않는다.
    주의: 버전 4 라도 좌표가 <b>어느 모니터에도 없으면</b> 커서 자리로 물러난다 — 모니터를
    떼거나 배율이 바뀌는 사이에 낡은 좌표가 올 수 있다. }
  var LPos := Point(0, 0);
  if FVersion4 then
  begin
    LPos := Point(SmallInt(LoWord(AMessage.WParam)), SmallInt(HiWord(AMessage.WParam)));
  end;

  if (not FVersion4) or (Screen.MonitorFromPoint(LPos, mdNull) = nil) then
  begin
    GetCursorPos(LPos);
  end;

  { From version 4 a click comes twice: as the button's release and as the event it means (NIN_SELECT, WM_CONTEXTMENU).
    Only the second counts there; before version 4 there is only the first. }
  if FVersion4 and ((LEvent = WM_LBUTTONUP) or (LEvent = WM_RBUTTONUP)) then
    Exit;

  case LEvent of
    NIN_SELECT, WM_LBUTTONUP:
      DoClick;

    WM_LBUTTONDBLCLK:
      DoDblClick;

    WM_CONTEXTMENU, WM_RBUTTONUP:
      begin
        var LMenu := ActiveMenu;
        if Assigned(LMenu) and not TrayMenuOpen then
        begin
        { 주의: <b>메뉴를 띄우기 <u>전에</u> 이 창을 전경으로 올린다.</b> VCL <c>TTrayIcon</c>
          과 KB135788 이 하는 그대로다 — 트레이 아이콘을 누른 <b>직후에는</b> 셸이 그 아이콘의
          주인에게 전경 전환 권한을 주므로 이 호출이 <b>성공한다</b>.

          주의: 안 부르면 우리 프로세스가 전경이 아닌 채로 팝업이 뜨고, 팝업이 자기
          <c>ShowAt</c> 안에서 부르는 <c>SetForegroundWindow</c> 가 <b>거부된다</b>.
          거부되면 윈도는 대신 <b>작업 표시줄 단추를 깜빡인다</b> —
          <b>「팝업은 안 뜨고 다른 창이 깜빡거린다」</b>로 보인다.
          <b>깜빡임은 이 거부의 신호다</b>. 팝업 창 자체는 만들어지므로(합성 메시지로
          보내면 정상으로 뜬다) 코드를 읽어서는 찾기 어렵다.

          주의: 뒤의 <c>WM_NULL</c> 도 KB135788 의 것이다 — 메뉴가 뜬 뒤 큐에 아무 메시지도
          없으면 바깥 클릭이 곧바로 처리되지 않아 <b>메뉴가 남아 있는</b> 경우가 있다. }
          SetForegroundWindow(FHandle);
          var LWindow := FHandle;
          TrayMenuOpen := True;
          try
            LMenu.Popup(LPos.X, LPos.Y);
          finally
            TrayMenuOpen := False;
          end;
          PostMessage(LWindow, WM_NULL, 0, 0);
        end;
      end;

    NIN_BALLOONUSERCLICK:
      DoBalloon(True);

    NIN_BALLOONTIMEOUT:
      DoBalloon(False);
  end;
end;

procedure TTrayIcon.UnhookHost;
begin
  if not FHostHooked then
  begin
    Exit;
  end;

  if Assigned(FHostForm) and Assigned(FPrevHostProc) then
  begin
    FHostForm.WindowProc := FPrevHostProc;
  end;

  FPrevHostProc := nil;
  FHostHooked := False;
end;

{ 지금 상태에서 그릴 그림.

  주의: <b>비어 있으면 <c>nil</c></b> — 부르는 쪽이 <c>IconName</c> ·
    <c>Application.Icon</c> 으로 떨어진다. <b>기능이 멎지 않는다</b>.
  주의: <c>tsBusy</c> 는 프레임이 <b>둘 이상</b>일 때만 돌린다 — 한 장은 <c>BusyIcon</c> 과
    다를 바가 없고, 타이머만 헛돈다. }
function TTrayIcon.ActiveGlyph: TTrayGlyph;
begin
  Result := nil;

  case FState of
    tsInactive:
      if not FInactiveIcon.IsEmpty then
      begin
        Result := FInactiveIcon;
      end;

    tsBusy:
      begin
        if FBusyFrames.Count > 1 then
        begin
          var LIdx := FBusyFrame mod FBusyFrames.Count;

          if not FBusyFrames[LIdx].Glyph.IsEmpty then
          begin
            Result := FBusyFrames[LIdx].Glyph;
          end;
        end;

        if (Result = nil) and not FBusyIcon.IsEmpty then
        begin
          Result := FBusyIcon;
        end;
      end;
  end;

  { 주의: <b>어느 상태든 제 그림이 없으면 평소 그림</b>으로 떨어진다 — 상태를 켰는데
    아무것도 안 보이는 것보다 낫다. }
  if (Result = nil) and not FNormalIcon.IsEmpty then
  begin
    Result := FNormalIcon;
  end;
end;

procedure TTrayIcon.GlyphChanged(ASender: TObject);
begin
  UpdateIcon;
end;

{ 주의: <c>TTimer</c> 를 쓴다 — VCL 이 창을 만들어 주므로 메서드를 그대로 연결할 수 있고,
  <c>SetTimer</c> 콜백처럼 <b>인스턴스를 전역 목록에서 되짚을</b> 일이 없다. }
procedure TTrayIcon.FrameTick(ASender: TObject);
begin
  Inc(FBusyFrame);
  UpdateIcon;
end;

procedure TTrayIcon.SetState(const AValue: TTrayState);
begin
  if FState = AValue then
  begin
    Exit;
  end;

  FState := AValue;
  FBusyFrame := 0;

  if FState = tsBusy then
  begin
    StartFrameTimer;
  end
  else
  begin
    StopFrameTimer;
  end;

  UpdateIcon;
end;

procedure TTrayIcon.SetNormalIcon(const AValue: TTrayGlyph);
begin
  FNormalIcon.Assign(AValue);
end;

procedure TTrayIcon.SetInactiveIcon(const AValue: TTrayGlyph);
begin
  FInactiveIcon.Assign(AValue);
end;

procedure TTrayIcon.SetBusyIcon(const AValue: TTrayGlyph);
begin
  FBusyIcon.Assign(AValue);
end;

procedure TTrayIcon.SetBusyFrames(const AValue: TTrayFrames);
begin
  FBusyFrames.Assign(AValue);
end;

procedure TTrayIcon.SetAnimateInterval(const AValue: Cardinal);
begin
  if FAnimateInterval = AValue then
  begin
    Exit;
  end;

  FAnimateInterval := AValue;

  if FState = tsBusy then
  begin
    StartFrameTimer;   { 간격이 바뀌면 다시 건다 }
  end;
end;

procedure TTrayIcon.StartFrameTimer;
begin
  StopFrameTimer;

  if (csDesigning in ComponentState) or (FBusyFrames.Count < 2) or
     (FAnimateInterval = 0) then
  begin
    Exit;
  end;

  if not Assigned(FFrameTimer) then
  begin
    FFrameTimer := TTimer.Create(nil);
    FFrameTimer.OnTimer := FrameTick;
  end;

  FFrameTimer.Interval := FAnimateInterval;
  FFrameTimer.Enabled := True;
end;

procedure TTrayIcon.StopFrameTimer;
begin
  if Assigned(FFrameTimer) then
  begin
    FFrameTimer.Enabled := False;
  end;
end;

function TTrayIcon.UpdateIcon: Boolean;
begin
  Result := False;
  if (csDesigning in ComponentState) or (csLoading in ComponentState) then
  begin
    Exit;
  end;

  var LNew := BuildIcon;
  if LNew = 0 then
  begin
    Exit;
  end;

  var LOld := FIcon;
  FIcon := LNew;

  if FAdded then
  begin
    var LData: TNotifyIconDataW;
    FillData(LData, NIF_ICON or NIF_TIP or NIF_SHOWTIP);
    LData.hIcon := FIcon;
    StrLCopy(LData.szTip, PChar(FHint), MAX_TIP);
    Result := Shell_NotifyIconW(NIM_MODIFY, @LData);
  end
  else
  begin
    Result := True;
  end;

  { 주의: 새 아이콘을 셸에 넘긴 <b>뒤에</b> 옛것을 지운다 — 먼저 지우면 셸이 그리는
    도중 사라진 핸들을 읽는다. }
  if LOld <> 0 then
  begin
    DestroyIcon(LOld);
  end;
end;

{$ENDREGION}

{$REGION '마지막 방어선'}

{ 주의: 처리되지 않은 예외로 프로세스가 무너질 때 아이콘을 걷어낸다. 여기까지 왔으면
  finalization 은 돌지 않는다 — 그래서 이 자리가 필요하다.
  주의: 작업관리자의 "작업 끝내기"(TerminateProcess)는 <b>어떤 코드도 실행하지 않으므로</b>
  여기서도 못 막는다. 그건 다음 실행이 GUID 로 지운다(UseGuid 설명 참고). }
function TrayLastResort(AInfo: Pointer): LongInt; stdcall;
begin
  if Assigned(GTrayInstances) then
  begin
    for var LTray in GTrayInstances do
    begin
      try
        LTray.Visible := False;
      except
        { 무너지는 중이다 — 여기서 난 예외를 다시 던지면 원래 오류가 가려진다. }
      end;
    end;
  end;

  if Assigned(GPrevFilter) then
  begin
    Result := TTopLevelFilter(GPrevFilter)(AInfo);
  end
  else
  begin
    Result := CONTINUE_SEARCH;
  end;
end;

procedure InstallTrayLastResort;
begin
  { 주의: 링크만 한 앱의 전역 예외 필터를 갈아 끼우지 않는다 — initialization 에서 걸면
    트레이 아이콘을 한 번도 만들지 않는 앱(이 유닛을 물고 있기만 한 앱)의 크래시
    보고 필터까지 우리 것이 가로챈다. 걸어야 할 것(보이는 아이콘)이 생길 때 건다. }
  if GFilterInstalled then
  begin
    Exit;
  end;

  GPrevFilter := Pointer(SetUnhandledExceptionFilter(@TrayLastResort));
  GFilterInstalled := True;
end;

{$ENDREGION}

procedure LoadShellNotifyIconGetRect;
begin
  var LDll := GetModuleHandle('shell32.dll');
  if LDll = 0 then
  begin
    LDll := LoadLibrary('shell32.dll');
  end;

  if LDll <> 0 then
  begin
    @Shell_NotifyIconGetRect := GetProcAddress(LDll, 'Shell_NotifyIconGetRect');
  end;

  var LUser := GetModuleHandle('user32.dll');
  if LUser <> 0 then
  begin
    @GetSystemMetricsForDpi := GetProcAddress(LUser, 'GetSystemMetricsForDpi');
    @GetDpiForWindow := GetProcAddress(LUser, 'GetDpiForWindow');
  end;
end;


initialization
  LoadShellNotifyIconGetRect;
  GTrayInstances := TList<TTrayIcon>.Create;

finalization
  if GFilterInstalled then
  begin
    { 주의: 우리 뒤에 누가 필터를 걸었으면 되돌리지 않는다 — 옛 필터로 덮으면 그쪽 필터가 사라진다. }
    var LCurrent := SetUnhandledExceptionFilter(TFNTopLevelExceptionFilter(GPrevFilter));
    if Pointer(LCurrent) <> @TrayLastResort then
    begin
      SetUnhandledExceptionFilter(LCurrent);
    end;
  end;

  FreeAndNil(GTrayInstances);

end.
