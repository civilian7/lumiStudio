/// <summary>
///   Status bar control. On the common base TCustomBar it provides panel (chip) rendering, services, size grip,
///   blinking and keyboard state.
/// </summary>
unit Vcl.StatusBar;

interface

{$REGION 'uses'}
uses
  Vcl.ItemAction,
  Vcl.ActnList,
  System.SysUtils,
  System.Classes,
  System.Types,
  System.UITypes,
  System.Generics.Collections,
  Winapi.Windows,
  Winapi.Messages,
  Vcl.WinControls,
  Vcl.ExtCtrls,
  Vcl.Controls,
  Vcl.BarBase,
  Vcl.Blink,
  System.Lang,  { SLangDef: the idle text is a translation target }
  Vcl.Buttons,        { TButton: the '100%' button of spkZoom }
  Vcl.Panel,          { TPanel: the board where spkZoom puts two controls }
  Vcl.RangeControls,  { TSlider and TProgressBar: controls held by spkZoom and spkProgress }
  Vcl.SliderDecor,    { TSliderValuePos: svpDrag (value bubble only while dragging) }
  System.Log,   { TLogEntry/TLogLevels: LogFollow property types }
  System.Async,          { IAliveToken - UAF guard for scheduled callbacks }
  Vcl.Themes,
  Vcl.Direct2D,
  Vcl.UIAProvider,
  Vcl.Svg,
  Vcl.Color;
{$ENDREGION}

type
  TCustomStatusBar = class;

  /// <summary>Delphi's <c>TStatusPanelStyle</c>: <see cref="TStatusPanel.Style"/>.</summary>
  TStatusPanelStyle = (psText, psOwnerDraw);
  /// <summary>Delphi's <c>TStatusPanelBevel</c>: <see cref="TStatusPanel.Bevel"/>.</summary>
  TStatusPanelBevel = (pbNone, pbLowered, pbRaised);

  /// <summary>
  ///   Standard (general) status bar service interface. TStatusBar implements it and it is exposed by a global
  ///   accessor (e.g. SC.Status).
  ///   It defines only standard operations of the message area, name-based panels and blinking indicators.
  ///   It does not include app-specific state such as DB connection, commit mode or recording: an app implements its
  ///   own logic on this standard API in a subclass of TStatusBar.
  /// </summary>
  IStatusService = interface
    ['{E5F6A7B8-C9D0-1234-EFAB-555555555555}']
    /// <summary>Sets text in the message panel ('message'). AForceFlush: forces the UI message pump.</summary>
    procedure SetMessage(const AText: string; AForceFlush: Boolean = False);
    /// <summary>Clears the message panel (including its blinking indicator).</summary>
    procedure ClearMessage(AForceFlush: Boolean = True);

    /// <summary>Finds a panel by name (creating it if absent) and sets the text.</summary>
    procedure SetPanel(const AName, AText: string);
    /// <summary>Sets the text color of a panel. Default color if clNone.</summary>
    procedure SetPanelColor(const AName: string; AColor: TColor);
    /// <summary>Shows or hides a panel.</summary>
    procedure SetPanelVisible(const AName: string; AVisible: Boolean);
    /// <summary>Removes a panel (if present).</summary>
    procedure RemovePanel(const AName: string);

    /// <summary>Turns a panel into a blinking indicator (e.g. recording '● REC'). Also sets the text if AText is
/// given.</summary>
    procedure StartBlink(const AName: string; AColor: TColor; const AText: string = '');
    /// <summary>Turns off the blinking indicator of a panel.</summary>
    procedure StopBlink(const AName: string);
  end;

  /// <summary>Which side a status bar panel is attached to.</summary>
  TStatusPanelAlign = (
    spaLeft,
    spaRight
  );

  /// <summary>
  ///   Kind (type) of status bar panel. Keyboard state kinds (Caps/Num/Scroll/Insert) are updated automatically by
  ///   the status bar with a timer; for spkCustom the consumer updates Text itself.
  /// </summary>
  TStatusPanelKind = (
    spkCustom,
    spkCapsLock,
    spkNumLock,
    spkScrollLock,
    spkInsert,
    /// <summary>
    ///   Panel only for showing messages. <see cref="TStatusBar.ShowMessage"/> finds a panel of this kind, fills
    ///   icon, color and text, and what was shown accumulates in the message history.
    /// </summary>
    spkMessage,
    /// <summary>
    ///   Panel holding a child control. The control set in <see cref="TStatusPanel.Control"/> is placed in the panel
    ///   area, and no text or icon is drawn (progress bar, combo etc.).
    /// </summary>
    spkControl,
    /// <summary>
    ///   Zoom slider panel. With <c>Kind</c> set to this, the panel creates its own <see cref="TSlider"/> and
    ///   holds it (−/+ buttons + percentage), and gives that slider through <see cref="TStatusPanel.Zoom"/>.
    /// </summary>
    /// <remarks>
    ///   Warning: the panel owns its lifetime, unlike a control put in through <c>Control</c>.
    ///   There the creator frees it, but this one was made by the panel so the panel frees it.
    ///   Warning: value changes are reported by <c>Zoom.OnChange</c>: the panel does not make one more event because
    ///   the slider's already does that job (with two channels for the same job, one day only one is hooked). The
    ///   panel does not take that event.
    /// </remarks>
    spkZoom,
    /// <summary>
    ///   Progress bar panel. With <c>Kind</c> set to this, the panel creates and holds its own
    ///   <see cref="TProgressBar"/> and gives it through <see cref="TStatusPanel.Progress"/>.
    /// </summary>
    /// <remarks>Warning: the lifetime follows the same rule as <see cref="spkZoom"/>: made by the panel, so freed by
    /// the panel.</remarks>
    spkProgress
  );
  { Warning: always add new kinds at the end. Inserted in the middle, ordinals shift and the Kind values of
    existing .dfm files are read as other kinds. }

  /// <summary>Nature of the message. Decides icon and color.</summary>
  TStatusMessageKind = (
    smkInfo,
    smkSuccess,
    smkWarning,
    smkError
  );


  /// <summary>One message history entry (time, nature, text).</summary>
  TStatusMessage = record
    Time: TDateTime;
    Kind: TStatusMessageKind;
    Text: string;
  end;

  /// <summary>
  ///   A single panel (chip) of the status bar. Inherits the common TBarItem (Caption/IconName/Width/Name etc.) and
  ///   adds status bar specific properties (Tab/Active/Dimmed/AutoWidth/ShowSeparator etc.).
  ///   The label is handled by the Text property, mapped internally to the inherited Caption.
  /// </summary>
  TStatusPanel = class(TBarItem, IBlinkable)
  private
    FActionLink: TItemActionLink;
    FActive: Boolean;
    FAlignment: TAlignment;
    FAutoSizeToText: Boolean;
    FAutoWidth: Boolean;
    FBlinkHidden: Boolean;
    FContentOffsetY: Integer;
    FControl: TControl;
    FDimmed: Boolean;
    FDropDown: Boolean;
    FFontColor: TColor;
    FHotFontColor: TColor;
    FIconColor: TColor;
    FKind: TStatusPanelKind;
    FMinWidth: Integer;
    /// <summary>Control made for <see cref="Kind"/>: this panel frees it.</summary>
    /// <remarks>Warning: it points to the same thing as <c>FControl</c> but means something different:
    ///   <c>FControl</c> is "what to place" and this is "what to free". Controls put in from outside do not come
    ///   here, so we never delete what someone else made.</remarks>
    FOwnedControl: TControl;
    FProgress: TProgressBar;
    FZoom: TSlider;
    /// <summary>Board held by <c>spkZoom</c>: seats the slider and the '100%' button together.</summary>
    FZoomHost: TPanel;
    FZoomReset: TButton;
    /// <summary>Value the '100%' button returns to. Default 100.</summary>
    FZoomDefault: Integer;
    FPanelAlign: TStatusPanelAlign;
    FShowSeparator: Boolean;
    FStyle: TStatusPanelStyle;
    FBevel: TStatusPanelBevel;
    FTab: Boolean;

    /// <summary>Virtual key sent when a keyboard state panel is pressed (none if 0). Set by
/// <c>SetKeyboardDefaults</c>.</summary>
    FToggleKey: Word;
    FToggleKeyExtended: Boolean;

    FOnClick: TNotifyEvent;
    FOnDblClick: TNotifyEvent;
    FOnRightClick: TNotifyEvent;
    procedure SetDropDown(AValue: Boolean);
    procedure SetFontColor(AValue: TColor);
    procedure SetIconColor(AValue: TColor);
    procedure SetMinWidth(AValue: Integer);
    procedure SetShowSeparator(AValue: Boolean);
    procedure SetStyle(AValue: TStatusPanelStyle);
    procedure SetBevel(AValue: TStatusPanelBevel);
    /// <summary>Whether to draw the boundary line: when <see cref="Bevel"/> is <c>pbLowered</c> and
/// <see cref="ShowSeparator"/> is on.</summary>
    function  DrawsSeparator: Boolean;
    procedure SetContentOffsetY(AValue: Integer);

    function  GetBar: TCustomStatusBar;
    function  GetText: string;
    function  ItemPPI: Integer;
    /// <summary>Picture pointed to by <c>ImageIndex</c> in the bar's <c>Images</c>. nil if none, and IconName is
/// drawn.</summary>
    function  ListIcon: TSvgIcon;
    procedure SetActive(AValue: Boolean);
    procedure SetAutoSizeToText(AValue: Boolean);
    procedure SetAutoWidth(AValue: Boolean);
    procedure SetControl(AValue: TControl);
    procedure SetDimmed(AValue: Boolean);
    procedure SetKeyboardDefaults(const ALabel: string; AVirtKey: Word; AExtended, AInitialDimmed: Boolean);
    procedure SetKind(AValue: TStatusPanelKind);
    /// <summary>Zoom button: returns the zoom ratio to <see cref="ZoomDefault"/>.</summary>
    procedure ZoomResetClick(ASender: TObject);
    /// <summary>Matches the zoom button caption to the current <c>Zoom.Position</c>.</summary>
    procedure UpdateZoomCaption;
    /// <summary>Matches the background of the board held by <c>spkZoom</c> to the status bar background.</summary>
    procedure SyncZoomHostColor;
    /// <summary>Builds the control (slider, progress bar) that <see cref="Kind"/> makes on its own.</summary>
    procedure BuildKindControl;
    function  GetZoomPercent: Integer;
    procedure SetZoomPercent(AValue: Integer);
    procedure SetText(const AValue: string);
    { IBlinkable }
    procedure BlinkTick(AVisible: Boolean);
    function  GetAction: TBasicAction;
    procedure SetAction(AValue: TBasicAction);
    procedure ActionChanged;
    function ActionShownOn: TControl;
  protected
    function  QueryInterface(const IID: TGUID; out Obj): HResult; stdcall;
    function  _AddRef: Integer; stdcall;
    function  _Release: Integer; stdcall;

    /// <summary>Computes the panel width. Returns the explicit Width if present, else MinWidth.</summary>
    function  CalcWidth(AD2D: TD2DCanvas): Integer; override;

    /// <summary>Needed width (device px) with text, icon and padding added.</summary>
    /// <remarks>Warning: used by <c>LayoutPanels</c> for panels with <see cref="AutoSizeToText"/> on.
    ///   If <c>AD2D</c> is nil, only the value without text width (icon + padding) is returned.</remarks>
    function  TextWidthNeeded(AD2D: TD2DCanvas): Integer;

    /// <summary>Renders the panel content (tab/active chip background + icon + text).</summary>
    procedure PaintTo(AD2D: TD2DCanvas); override;
    /// <summary>
    ///   Text to draw: an empty message panel shows the status bar's <see cref="TStatusBar.IdleText"/>.
    /// </summary>
    /// <remarks>
    ///   Warning: a message panel dropped in the designer has no text: putting idle text in <c>Text</c> would put
    ///   screen text into the form file. So it is shown in its place only when drawing.
    /// </remarks>
    /// <returns>Text to draw.</returns>
    function  DisplayText: string;
  public
    /// <summary>Sends the click: the handler if there is a separate one, otherwise executes the linked action.</summary>
    procedure InvokeClick;
    constructor Create(ACollection: TCollection); override;
    destructor Destroy; override;

    /// <summary>Whether currently hidden by blinking (runtime only).</summary>
    property BlinkHidden: Boolean read FBlinkHidden;
    /// <summary>
    ///   Child control to put in this panel (progress bar, combo etc.). Setting it makes <see cref="Kind"/>
    ///   automatically <c>spkControl</c>, and layout places the control in the panel area.
    ///   No text or icon is drawn.
    /// </summary>
    /// <remarks>
    ///   Warning: does not own the lifetime: whoever made the control frees it. The status bar only places
    ///   it.
    ///   Warning: the setter sets Parent to the status bar. By VCL rules Parent must come first to get a handle.
    /// </remarks>
    property Control: TControl read FControl write SetControl;

    /// <summary>Value the '100%' button returns to (default 100). Meaningful only with <c>Kind = spkZoom</c>.</summary>
    property ZoomDefault: Integer read FZoomDefault write FZoomDefault default 100;
    /// <summary>Zoom slider held by this panel when <c>Kind = spkZoom</c>. Otherwise <c>nil</c>.</summary>
    /// <remarks>
    ///   Warning: hook here to learn of value changes: <c>Panel.Zoom.OnChange := MapEvent(...)</c>.
    ///   The panel takes the zoom button caption separately through the slider's <c>DoChange</c>, so <c>OnChange</c>
    ///   belongs to the app.
    ///   Warning: range and format are changed here too (<c>Min</c>, <c>Max</c>, <c>ValueFormat</c>). The panel sets
    ///   only defaults suited to a status bar: 50~300%, −/+ buttons, percentage on the right.
    /// </remarks>
    property Zoom: TSlider read FZoom;

    /// <summary>Progress bar held by this panel when <c>Kind = spkProgress</c>. Otherwise <c>nil</c>.</summary>
    /// <remarks>Warning: give <c>Position</c> and <c>Indeterminate</c> here. The panel sets 0~100 with no text:
    ///   percentage text at status bar height would be unreadable.</remarks>
    property Progress: TProgressBar read FProgress;

    /// <summary>Zoom ratio (%): meaningful only with <c>Kind = spkZoom</c>. Otherwise 100.</summary>
    /// <remarks>Warning: a short name for <c>Zoom.Position</c>. Without a slider, reading gives 100 and writing does
    ///   nothing: forgetting to change the kind shows as a screen that does not move instead of an
    ///   exception.</remarks>
    property ZoomPercent: Integer read GetZoomPercent write SetZoomPercent;

    /// <summary>Text shown in the panel. Mapped to the inherited Caption.</summary>
    property Text: string read GetText write SetText;

    /// <summary>True if at least one click handler is assigned.</summary>
    /// <returns>True if assigned.</returns>
    function  HasClickHandler: Boolean;
  published
    /// <summary>Action to link. Caption, enabled, visible, hint, icon and check follow the action, and pressing executes
///   it.</summary>
    property Action: TBasicAction read GetAction write SetAction;
    /// <summary>Occurs on left click. A form method can be assigned in the designer.</summary>
    /// <remarks>
    ///   To attach a lambda in code use <c>MapEvent</c> with the status bar as owner: a panel is not a component.
    ///   The key toggling of keyboard state panels (<c>spkCaps</c> etc.) runs separately from this event.
    /// </remarks>
    property OnClick: TNotifyEvent read FOnClick write FOnClick;

    /// <summary>Occurs on double click.</summary>
    property OnDblClick: TNotifyEvent read FOnDblClick write FOnDblClick;

    /// <summary>Occurs on right click.</summary>
    property OnRightClick: TNotifyEvent read FOnRightClick write FOnRightClick;

    /// <summary>If True, shown with active (selected) highlight (for chip groups).</summary>
    property Active: Boolean read FActive write SetActive default False;

    /// <summary>Horizontal alignment of the panel content.</summary>
    property Alignment: TAlignment read FAlignment write FAlignment default taLeftJustify;

    /// <summary>If True, uses all the space left after the other panels.</summary>
    property AutoWidth: Boolean read FAutoWidth write SetAutoWidth default False;

    /// <summary>
    ///   If True, the panel width is sized to the text (<see cref="MinWidth"/> is the floor).
    /// </summary>
    /// <remarks>
    ///   Warning: the default is False: unless turned on, <see cref="Width"/> (default 100) decides the width.
    ///   A status bar usually has short cells of fixed width (CAPS, NUM, line:column), and cells jiggling with each
    ///   character is distracting.
    ///   Warning: turn on only for text whose length varies (file path, message). Without it, long text is cut
    ///   inside a 100px box and, like "C:\Users\civili…", the end you need to see disappears.
    ///   Warning: differs from <see cref="AutoWidth"/>: that one eats all the remaining space, this one sizes
    ///   exactly to its own text. If both are on, AutoWidth wins.
    /// </remarks>
    property AutoSizeToText: Boolean read FAutoSizeToText write SetAutoSizeToText default False;

    /// <summary>
    ///   px to shift icon/text vertically (negative = up). Used to lift tab (chip) content slightly to match the tab
    ///   shape. Default 0.
    /// </summary>
    property ContentOffsetY: Integer read FContentOffsetY write SetContentOffsetY default 0;

    /// <summary>If True, shown dimmed (TextDim).</summary>
    property Dimmed: Boolean read FDimmed write SetDimmed default False;
    /// <summary>Draws an expand mark (⌄) after the text: a panel that shows a menu when pressed.</summary>
    property DropDown: Boolean read FDropDown write SetDropDown default False;

    /// <summary>Custom font color. With clNone the default theme color is used.</summary>
    property FontColor: TColor read FFontColor write SetFontColor default clNone;
    /// <summary>Text color while the mouse is over. With <c>clNone</c> (default) the normal color stays: used by link
/// panels that open something when pressed.</summary>
    property HotFontColor: TColor read FHotFontColor write FHotFontColor default clNone;
    /// <summary>Icon color. The status bar's text color if <c>clNone</c>.</summary>
    property IconColor: TColor read FIconColor write SetIconColor default clNone;

    /// <summary>
    ///   Panel kind. With spkCustom (default) the consumer updates Text itself; with a keyboard state kind
    ///   (spkCapsLock/spkNumLock/spkScrollLock/spkInsert), the status bar composes the label and toggle callback
    ///   automatically and updates the state with a timer.
    /// </summary>
    property Kind: TStatusPanelKind read FKind write SetKind default spkCustom;

    /// <summary>Panel minimum width (px). Also the floor for AutoWidth panels.</summary>
    property MinWidth: Integer read FMinWidth write SetMinWidth default 40;

    /// <summary>Panel alignment (left/right). Left ones are placed from LeftPadding, right ones from inside the
/// grip.</summary>
    property PanelAlign: TStatusPanelAlign read FPanelAlign write FPanelAlign default spaLeft;

    /// <summary>
    ///   If False, the separator on the panel's right (left aligned) / left (right aligned) is not drawn.
    ///   Turn off where separators are unneeded, like tab (chip) groups.
    /// </summary>
    property ShowSeparator: Boolean read FShowSeparator write SetShowSeparator default True;
    /// <summary>
    ///   Cell border (Delphi). <c>pbLowered</c> (default) is the existing look (boundary line between cells),
    ///   <c>pbNone</c> no boundary line, <c>pbRaised</c> a thin border around the cell.
    /// </summary>
    property Bevel: TStatusPanelBevel read FBevel write SetBevel default pbLowered;
    /// <summary>
    ///   With <c>psOwnerDraw</c>, the status bar's <c>OnDrawPanel</c> draws on <c>Canvas</c> instead of text and
    ///   icon. Default <c>psText</c>.
    /// </summary>
    property Style: TStatusPanelStyle read FStyle write SetStyle default psText;

    /// <summary>True for a clickable tab (chip). A pale tab background (tab.inactive) is drawn even when inactive to
/// show it is a tab.</summary>
    property Tab: Boolean read FTab write FTab default False;
  end;

  /// <summary>
  ///   TStatusPanel collection. ItemClass=TStatusPanel.
  ///   Provides Add(name)/Find(name) and a typed default Items[].
  /// </summary>
  TStatusPanels = class(TBarItems)
  private
    function GetItem(AIndex: Integer): TStatusPanel;
  public
    constructor Create(AOwner: TCustomStatusBar);

    /// <summary>Adds a new panel and sets its Name.</summary>
    /// <param name="AName">Panel identifying name. Used by Find().</param>
    /// <returns>The added TStatusPanel</returns>
    function Add(const AName: string = ''): TStatusPanel;

    /// <summary>Finds a panel by Name.</summary>
    /// <param name="AName">Name of the panel to find</param>
    /// <returns>Matching TStatusPanel. nil if none.</returns>
    function Find(const AName: string): TStatusPanel;

    /// <summary>Accesses a panel by index.</summary>
    property Items[AIndex: Integer]: TStatusPanel read GetItem; default;
  end;

  /// <summary>Set of colors used by the status bar. Filled from the theme if not specified.</summary>
  TStatusBarColors = record
    Background: TColor;
    Border: TColor;
    Text: TColor;
    TextDim: TColor;
    Separator: TColor;
    ChipBg: TColor;
    ChipBorder: TColor;
    TabChipBg: TColor;
    /// <summary>Background when the cursor is over a tab chip.</summary>
    TabChipHot: TColor;
  end;

  TStatusBar = class;
  /// <summary>Delphi's <c>TDrawPanelEvent</c>: draws one cell that is <c>psOwnerDraw</c>.</summary>
  TDrawPanelEvent = procedure(StatusBar: TStatusBar; Panel: TStatusPanel; const Rect: TRect) of object;

  TStatusBarClickEvent = procedure(Sender: TObject; APanelIndex: Integer) of object;

  /// <summary>
  ///   Status bar control. Provides left/right aligned panels, AutoWidth filling, size grip, blinking, keyboard state
  ///   panels and IStatusService.
  /// </summary>
  TCustomStatusBar = class(TCustomBar, IStatusService, IAccessibleControl)
  private
    const TIMER_KEYBOARD = 100;
  private
    { Warning: code scheduled on the queue may run after this control is destroyed - pass the token along
      (TAsync.PostAlive) so that it then touches nothing. }
    FAlive: IAliveToken;
    FColors: TStatusBarColors;
    FColorsKnown: Boolean;
    FKeyboardState: Boolean;
    FLeftPadding: Integer;
    FLogMessages: Boolean;
    FLogFollow: Boolean;
    { Entries the log follower has not yet put on screen (text + kind in Objects). Written from any thread, so
      protected by FLogPendingLock. }
    FLogPending: TStringList;
    FLogPendingLock: TObject;
    FLogPendingPosted: Integer;   { Whether a screen update is already queued on the main queue (interlocked 0/1) }
    FLogFollowLevels: TLogLevels;
    FMessageHistory: TList<TStatusMessage>;
    FMessageHistoryMax: Integer;
    FMessageTimer: TTimer;
    FSizeGrip: Boolean;

    FOnMessageClick: TNotifyEvent;
    FAutoHint: Boolean;
    FShowFieldKeys: Boolean;
    FIdleText: string;
    FHintHooked: Boolean;
    FSimplePanel: Boolean;
    FSimpleText: string;
    { Long hint shown instead of SimpleText when SimplePanel }
    FSimpleHint: string;
    { Whether the message cell is showing a long hint now: tells whether an empty hint means "remove the hint" or
      "nothing happened". }
    FHintShowing: Boolean;

    FOnPanelClick: TStatusBarClickEvent;
    FOnPanelDblClick: TStatusBarClickEvent;

    procedure DoMessageTimer(ASender: TObject);
    function  FindMessagePanel: TStatusPanel;
    function  GetMessageCount: Integer;
    /// <summary>Makes two default panels right after being dropped in the designer.</summary>
    procedure CreateDefaultPanels;
    function  GetIdleText: string;
    function  IsFontStored: Boolean;
    function  IsIdleTextStored: Boolean;
    /// <summary>Hooks or unhooks the two long hint paths (VCL and platform bars).</summary>
    procedure HookHints(AHook: Boolean);
    /// <summary>Applies the long hint string to the message panel. If empty, returns to IdleText.</summary>
    procedure ApplyLongHint(const AText: string);
    procedure SetAutoHint(AValue: Boolean);
    procedure SetIdleText(const AValue: string);
    procedure SetSimplePanel(AValue: Boolean);
    procedure SetShowFieldKeys(AValue: Boolean);
    /// <summary>Text shown in the message panel when there is no message.</summary>
    function  RestingText: string;
    procedure SetSimpleText(const AValue: string);
    /// <summary>Text <c>SimplePanel</c> shows now.</summary>
    function  ShownSimpleText: string;
    function  SimpleTextRect: TRect;
    function  GetPanels: TStatusPanels;
    function  HasKeyboardPanel: Boolean;
    function  IsInGripArea(AX, AY: Integer): Boolean;
    procedure LayoutPanels;
    procedure LayoutPanelControls;
    /// <summary>TLog subscription handler. May be called from a worker thread.</summary>
    procedure HandleLogEntry(const AEntry: TLogEntry);
    procedure SetLogFollow(AValue: Boolean);
    procedure SetMessageHistoryMax(AValue: Integer);
    procedure RefreshKeyboardTimer;
    procedure SetColors(const AValue: TStatusBarColors);
    procedure SetLeftPadding(AValue: Integer);
    procedure SetSizeGrip(AValue: Boolean);
    procedure SetKeyboardState(AValue: Boolean);
    /// <summary>Panels setter for DFM streaming. Copies the collection with Assign.</summary>
    procedure SetPanels(const AValue: TStatusPanels);
    procedure UpdateKeyboardState;
    /// <summary>Tooltip: hooks the <c>Hint</c> (short part) of the cell under the mouse to that cell's
/// rectangle.</summary>
    /// <remarks>Warning: cells without a hint are not handled and passed on, so that the status bar's own
    ///   <c>Hint</c> appears by the <c>ShowHint</c> rules (same as <c>TCustomTreeView.CMHintShow</c>).</remarks>
    procedure CMHintShow(var AMsg: TCMHintShow); message CM_HINTSHOW;
    procedure WMSetCursor(var AMsg: TWMSetCursor); message WM_SETCURSOR;
    procedure WMTimer(var AMsg: TWMTimer); message WM_TIMER;

    function  EnsurePanel(const AName: string): TStatusPanel;

    { IStatusService (standard general) }
    procedure ClearMessage(AForceFlush: Boolean = True);
    procedure SetMessage(const AText: string; AForceFlush: Boolean = False);
    procedure SetPanel(const AName, AText: string);
    procedure SetPanelColor(const AName: string; AColor: TColor);
    procedure SetPanelVisible(const AName: string; AVisible: Boolean);
    procedure RemovePanel(const AName: string);
    procedure StartBlink(const AName: string; AColor: TColor; const AText: string = '');
    procedure StopBlink(const AName: string);
  protected
    function  FollowsFormFont: Boolean; override;
    { Event dispatcher: calls the method pointer version first, then the anonymous one (Vcl.ControlEvents
  convention). }
    procedure DoMessageClick; virtual;
    // IAccessibleControl: exposes the UIA status bar (urStatusBar + urText panel items).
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

    function  CreateItems: TBarItems; override;
    function  ItemAutoWidth(const AItem: TBarItem): Boolean; override;
    procedure DispatchClick(const AItem: TBarItem); override;
    /// <summary>
    ///   Draws one cell with <c>Style = psOwnerDraw</c> on <c>Canvas</c>. The canvas holds the status bar's font,
    ///   text color and background color, and the cell is filled with the background. <c>TStatusBar</c> calls
    ///   <c>OnDrawPanel</c>.
    /// </summary>
    procedure DrawPanel(Panel: TStatusPanel; const Rect: TRect); dynamic;
    procedure CreateWnd; override;
    procedure DblClick; override;
    procedure DestroyWnd; override;
    procedure MouseDown(Button: TMouseButton; Shift: TShiftState; X, Y: Integer); override;
    procedure ColorApplied; override;
    procedure FontApplied; override;
    procedure UpdateTextColor;
    procedure DoPaintD2D(ACanvas: TD2DCanvas); override;
    procedure Loaded; override;
    function ColorGoesOverStyle: Boolean; override;
    procedure StyleTextChanged; override;
    procedure ThemeChanged; override;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
    /// <summary>Rereads text by the panel's <c>LangKey</c> when the language changes.</summary>
    procedure ApplyLanguage; override;


    /// <summary>
    ///   Shows a message: puts the text with an icon and color suited to its nature into the panel with
    ///   <c>Kind = spkMessage</c> (else the panel named 'message'), and records it in the history.
    /// </summary>
    /// <param name="AText">Text to show.</param>
    /// <param name="AKind">Message nature (decides icon and color). Default <c>smkInfo</c>.</param>
    /// <param name="AAutoHideMs">Clears automatically after the given milliseconds. 0 (default) keeps it.</param>
    /// <remarks>
    ///   Warning: even without a message panel it remains in the history. Losing the record just because there
    ///   is no screen space would leave no way to see "what message appeared then".
    ///   Warning: if <see cref="LogMessages"/> is True, also sent to <c>TLog</c>.
    /// </remarks>
    /// <param name="ABlink">If True, blinks until the message is cleared. Default False.
    ///   <para>Warning: use sparingly. Movement draws the eye but disturbs reading that much, and if every
    ///   message blinks it is as if nothing blinks: use it only for "what you tried did not happen".</para>
    ///   <para>Warning: this method handles stopping: it turns off on auto hide or the next message, so there
    ///   is no need to call <c>StopBlink</c> separately.</para></param>
    procedure ShowMessage(const AText: string; AKind: TStatusMessageKind = smkInfo;
      AAutoHideMs: Integer = 0; ABlink: Boolean = False);

    /// <summary>Returns the message history most recent first (snapshot copy).</summary>
    /// <returns>Array with recent items first.</returns>
    function  MessageHistory: TArray<TStatusMessage>;

    /// <summary>Empties the message history.</summary>
    procedure ClearMessageHistory;

    /// <summary>Number of messages kept.</summary>
    property MessageCount: Integer read GetMessageCount;

  published
    /// <summary>Background color. If not set, it is the theme's and is not written to the form file. <c>clDefault</c> resets it.</summary>
    /// <remarks>The order relative to <c>Style</c> and CSS is in <see cref="TCustomControl.ChosenBackground"/>.</remarks>
    property Color;
    /// <summary>
    ///   Occurs when the message panel is clicked. The place to open a log viewer: just pass
    ///   <see cref="MessageHistory"/> as is.
    /// </summary>
    property OnMessageClick: TNotifyEvent read FOnMessageClick write FOnMessageClick;

    /// <summary>
    ///   Whether the long hints of menus, toolbars and actions are moved to the message panel automatically.
    ///   Default True.
    /// </summary>
    /// <remarks>
    ///   Warning: both paths are caught: <c>Application.OnHint</c> (VCL controls, <c>TAction</c>) and
    ///   <c>BarLongHintNotify</c> (platform menu bar, toolbar, popups). Both chain the previous handler and restore
    ///   it in the destructor.
    ///   Warning: turn it off if the app already handles hints its own way: left on, two places write to the
    ///   same panel and overwrite each other.
    /// </remarks>
    property AutoHint: Boolean read FAutoHint write SetAutoHint default True;
    /// <summary>
    ///   While there is no message or hint, shows the current input cell's keys in the message panel
    ///   (<c>'F2 거래처 찾기   F4 목록'</c>, i.e. F2 find customer, F4 list). Default False.
    /// </summary>
    /// <remarks>The text is from <c>Vcl.Forms.FieldKeyHintText</c>. In a cell with no keys, <see cref="IdleText"/>
    /// is shown.</remarks>
    property ShowFieldKeys: Boolean read FShowFieldKeys write SetShowFieldKeys default False;
    /// <summary>
    ///   Text the message panel returns to when nothing is pointed at. If empty (default), the language's
    ///   <c>statusbar.idle</c>.
    /// </summary>
    /// <remarks>
    ///   Warning: the default text is taken from the language when read: filling it in the constructor would make the
    ///   designer put that screen text into the form file, and the old text left in the form would win even after
    ///   changing the language.
    /// </remarks>
    property IdleText: string read GetIdleText write SetIdleText stored IsIdleTextStored;
    /// <summary>
    ///   If True, shows one <see cref="SimpleText"/> across the whole bar instead of the cells (same as Delphi).
    ///   Default False.
    /// </summary>
    /// <remarks>
    ///   Cells and the controls in them are only hidden and remain, and appear again when set back to False. While
    ///   on, long hints (<see cref="AutoHint"/>) appear here, and when removed it returns to <c>SimpleText</c>.
    ///   Warning: messages of <see cref="ShowMessage"/> are written to a cell, so they are not visible while this is
    ///   on.
    /// </remarks>
    property SimplePanel: Boolean read FSimplePanel write SetSimplePanel default False;
    /// <summary>Text shown when <see cref="SimplePanel"/> is True.</summary>
    property SimpleText: string read FSimpleText write SetSimpleText;
    /// <summary>Occurs when a panel is pressed. The panel index is passed as argument.</summary>
    property OnPanelClick: TStatusBarClickEvent read FOnPanelClick write FOnPanelClick;
    /// <summary>Occurs when a panel is double-clicked. The panel index is passed as argument.</summary>
    property OnPanelDblClick: TStatusBarClickEvent read FOnPanelDblClick write FOnPanelDblClick;

    /// <summary>Attached to the bottom of the form by default.</summary>
    property Align default alBottom;
    /// <summary>Font. <see cref="Colors"/> decides the color, so it is excluded from the save decision.</summary>
    property Font stored IsFontStored;

    /// <summary>Status bar color palette. Theme colors are used if not specified.</summary>
    property Colors: TStatusBarColors read FColors write SetColors;
    /// <summary>Image list supplying panel icons: looked up by the panel's <c>ImageIndex</c>, falling back to
/// <c>IconName</c> (SVG) if none.</summary>
    property Images;

    /// <summary>Maximum number of messages kept (default 100). Corrected to 1 if less than 1.</summary>
    property MessageHistoryMax: Integer read FMessageHistoryMax write SetMessageHistoryMax default 100;


    /// <summary>
    ///   If True, <see cref="ShowMessage"/> also records to <c>TLog</c> (tag 'Status').
    ///   The Info/Warn/Error level is chosen by the nature. Default False.
    /// </summary>
    property LogMessages: Boolean read FLogMessages write FLogMessages default False;

    /// <summary>
    ///   If True, subscribes to <c>TLog</c> and shows incoming logs in the message panel.
    ///   Default False.
    /// </summary>
    /// <remarks>
    ///   The direction is opposite to <see cref="LogMessages"/>: that is status bar → log, this is log → status bar.
    ///   With both on, the status bar writes its own messages to the log and they come back, so do not turn both
    ///   on (tag 'Status' is filtered out).
    ///   Warning: logs arrive from any thread. So display is handed to the main thread with <c>TThread.Queue</c>
    ///   (VCL is not thread safe).
    /// </remarks>
    property LogFollow: Boolean read FLogFollow write SetLogFollow default False;
    /// <summary>
    ///   Levels <see cref="LogFollow"/> shows. Default is warnings and above
    ///   (<c>[llWarning, llError, llFatal]</c>): letting Debug flow too would change the status bar constantly.
    /// </summary>
    property LogFollowLevels: TLogLevels read FLogFollowLevels write FLogFollowLevels
      default [llWarning, llError, llFatal];

    /// <summary>Creates CAPS/NUM/SCRL/INS panels automatically and updates them with a timer.</summary>
    property KeyboardState: Boolean read FKeyboardState write SetKeyboardState default False;

    /// <summary>
    ///   Starting X margin (px) of left aligned panels. Used to draw the first chip away from the form's rounded
    ///   corner. Default 0.
    /// </summary>
    property LeftPadding: Integer read FLeftPadding write SetLeftPadding default 0;

    /// <summary>Shows a resize grip at the bottom right.</summary>
    property SizeGrip: Boolean read FSizeGrip write SetSizeGrip default True;

    /// <summary>
    ///   Status bar panel collection. Supports design-time DFM streaming and the collection editor.
    /// </summary>
    property Panels: TStatusPanels read GetPanels write SetPanels;
  end;

  /// <summary>The line at the bottom of a form: <c>Panels</c>, or <c>SimplePanel</c> with <c>SimpleText</c> for one text.</summary>
  [ComponentPlatforms(pfidWindows)]
  TStatusBar = class(TCustomStatusBar)
  private
    FOnDrawPanel: TDrawPanelEvent;
  protected
    procedure DrawPanel(Panel: TStatusPanel; const Rect: TRect); override;
  published
    /// <summary>Draws a cell with <c>Style = psOwnerDraw</c>: inside <c>Rect</c> of
/// <c>StatusBar.Canvas</c>.</summary>
    property OnDrawPanel: TDrawPanelEvent read FOnDrawPanel write FOnDrawPanel;
  end;

resourcestring
  SStatusBarZoomResetToFormat = '확대 비율을 %d%% 로 되돌립니다';
  SStatusBarZoomResetTo100 = '확대 비율을 100% 로 되돌립니다';

implementation

{$REGION 'uses'}
uses
  Vcl.Forms,
  System.Math,
  Vcl.WinForms,
  Vcl.OwnerDraw,
  Vcl.ButtonTypes,
  Vcl.ButtonRender,
  Vcl.Style;
{$ENDREGION}

type
  { 상태바 배율 패널의 슬라이더 — 값이 바뀌면 패널의 배율 단추 캡션을 고쳐 쓴다. OnChange 는 앱 몫이다. }
  TStatusZoomSlider = class(TSlider)
  private
    FPanel: TStatusPanel;
  protected
    procedure DoChange; override;
  end;

procedure TStatusZoomSlider.DoChange;
begin
  if Assigned(FPanel) then
  begin
    FPanel.UpdateZoomCaption;
  end;

  inherited;
end;

const
  // 96DPI 기준 논리 메트릭
  ICON_SIZE = 14;          { 아이콘 크기(96DPI 논리 px) }
  TEXT_PAD  = 6;           { 패널 좌우 텍스트 패딩 }
  CHEVRON_SIZE = 10;       { 펼침 표시 크기 }
  ICON_TEXT_GAP = 6;       { 아이콘 ↔ 텍스트 간격 }
  ICON_VALIGN_NUDGE = 1;   { 아이콘 수직 미세보정(텍스트 광학중심 정렬, +면 아래로) }
  GRIP_W = 18;             { 사이즈 그립 예약 폭 — 우측 정렬 패널이 그립과 겹치지 않게 }
  GRIP_HIT = 16;           { 사이즈 그립 히트 영역(우하단) }

  { 값 칸이 없으므로(svpDrag) 이 폭은 −/+ 단추와 <b>트랙</b>에 그대로 쓰인다. }
  { spkZoom 의 기본 범위(%) — 워드·브라우저가 쓰는 폭과 같다. 앱이 Zoom.Min/Max 로 바꾼다. }
  ZOOM_MIN_DEFAULT = 50;
  ZOOM_MAX_DEFAULT = 300;

  { 스스로 컨트롤을 담는 패널의 기본 폭(96DPI 논리 px). 주의: −/+ 단추와 백분율 칸까지 들어갈
    만큼은 되어야 한다 — 좁으면 트랙이 사라지고 단추만 남는다.
    주의: <b>상태 표시줄은 <u>보조 정보</u> 자리다</b> — 넓게 잡지 않는다.
    확대 비율은 눈금을 읽는 것이 아니라 <b>대충 끌어 맞추는</b> 것이라 그만큼 필요 없다. }
  ZOOM_WIDTH_DEFAULT = 168;

  { 배율 단추의 폭(96DPI 논리값) — 「100%」·「300%」 네 글자가 들어갈 만큼만.
    주의: <b>이 단추는 두 가지 일을 한다</b>: 평소에는 <b>현재 배율</b>을
    적어 두고, 누르면 <see cref="TStatusPanel.ZoomDefault"/> 로 <b>되돌린다</b>.
    주의: 그래서 <c>bvGhost</c> 다 — 평소에는 테두리가 없어 <b>표시</b>로 읽히고, 마우스가 닿으면
    상자가 떠올라 <b>단추</b>임이 드러난다. 옆의 −/+ 도 같은 규칙으로 그린다.
    주의: 포커스는 받지 않는다(<c>TabStop := False</c>) — 탭으로 상태 표시줄에 들어가 스페이스로
    배율이 되돌아가는 사고를 막는다. }
  ZOOM_RESET_W = 34;
  PROGRESS_WIDTH_DEFAULT = 140;

{$REGION 'TStatusPanel'}
procedure TStatusPanel.SetDropDown(AValue: Boolean);
begin
  if FDropDown <> AValue then
  begin
    FDropDown := AValue;
    Changed(True);
  end;
end;

procedure TStatusPanel.SetIconColor(AValue: TColor);
begin
  if FIconColor <> AValue then
  begin
    FIconColor := AValue;
    Changed(True);
  end;
end;

procedure TStatusPanel.SetFontColor(AValue: TColor);
begin
  if FFontColor <> AValue then
  begin
    FFontColor := AValue;
    Changed(True);   { 컬렉션의 Update 가 소유 컨트롤을 다시 그린다 }
  end;
end;

procedure TStatusPanel.SetMinWidth(AValue: Integer);
begin
  if FMinWidth <> AValue then
  begin
    FMinWidth := AValue;
    Changed(True);   { 컬렉션의 Update 가 소유 컨트롤을 다시 그린다 }
  end;
end;

procedure TStatusPanel.SetStyle(AValue: TStatusPanelStyle);
begin
  if FStyle <> AValue then
  begin
    FStyle := AValue;
    Changed(False);
  end;
end;

procedure TStatusPanel.SetBevel(AValue: TStatusPanelBevel);
begin
  if FBevel <> AValue then
  begin
    FBevel := AValue;
    Changed(False);
  end;
end;

function TStatusPanel.DrawsSeparator: Boolean;
begin
  Result := FShowSeparator and (FBevel = pbLowered);
end;

function TCustomStatusBar.FollowsFormFont: Boolean;
begin
  { Windows 의 글꼴이다 — 폼의 Font 를 따르지 않는다(델파이도) }
  Result := False;
end;

procedure TCustomStatusBar.DrawPanel(Panel: TStatusPanel; const Rect: TRect);
begin
end;

procedure TStatusBar.DrawPanel(Panel: TStatusPanel; const Rect: TRect);
begin
  if Assigned(FOnDrawPanel) then
  begin
    FOnDrawPanel(Self, Panel, Rect);
  end;
end;

procedure TStatusPanel.SetShowSeparator(AValue: Boolean);
begin
  if FShowSeparator <> AValue then
  begin
    FShowSeparator := AValue;
    Changed(True);   { 컬렉션의 Update 가 소유 컨트롤을 다시 그린다 }
  end;
end;

procedure TStatusPanel.SetContentOffsetY(AValue: Integer);
begin
  if FContentOffsetY <> AValue then
  begin
    FContentOffsetY := AValue;
    Changed(True);   { 컬렉션의 Update 가 소유 컨트롤을 다시 그린다 }
  end;
end;

constructor TStatusPanel.Create(ACollection: TCollection);
begin
  inherited Create(ACollection);

  FActive := False;
  FAlignment := taLeftJustify;
  FAutoWidth := False;
  FContentOffsetY := 0;
  FFontColor := clNone;
  FHotFontColor := clNone;
  FIconColor := clNone;
  FMinWidth := 40;
  FPanelAlign := spaLeft;
  FZoomDefault := 100;
  FShowSeparator := True;
  FBevel := pbLowered;
  FStyle := psText;

  // 상속 Width 기본값은 0 이므로 상태바 패널 기본 폭(100)으로 초기화
  Width := 100;
end;

destructor TStatusPanel.Destroy;
begin
  FreeAndNil(FActionLink);
  // RemovePanel 외 해제 경로(Panels.Clear/DFM 재스트리밍/항목 Free)에서도 블링크 매니저 등록을
  // 반드시 해제한다 — 안 하면 500ms 틱이 해제된 패널을 접근해 AV. 유닛 finalization 이후에는
  // Instance 가 nil 일 수 있으므로 가드한다
  if (TBlinkManager.Instance <> nil) and TBlinkManager.Instance.IsRegistered(Self) then
  begin
    TBlinkManager.Instance.Unregister(Self);
  end;

  { 주의: <b>우리가 만든 것만 해제한다</b> — <c>Control</c> 로 밖에서 넣은 컨트롤은 만든 쪽이
    해제한다(그 프로퍼티의 설명). 둘을 가르지 않으면 남의 컨트롤을 지우거나 우리 것을 샌다. }
  if Assigned(FOwnedControl) then
  begin
    var LOwned := FOwnedControl;

    FOwnedControl := nil;
    FProgress := nil;
    FZoom := nil;
    FZoomHost := nil;
    FZoomReset := nil;
    FControl := nil;

    LOwned.Free;
  end;

  inherited;
end;

function TStatusPanel.GetBar: TCustomStatusBar;
begin
  if (Collection <> nil) and (Collection.Owner is TCustomStatusBar) then
  begin
    Result := TCustomStatusBar(Collection.Owner);
  end
  else
  begin
    Result := nil;
  end;
end;

function TStatusPanel.GetText: string;
begin
  Result := Caption;
end;

function TStatusPanel.ItemPPI: Integer;
begin
  var LBar := GetBar;

  if LBar <> nil then
  begin
    Result := LBar.CurrentPPI;
  end
  else
  begin
    Result := 96;
  end;
end;

procedure TStatusPanel.SetActive(AValue: Boolean);
begin
  if FActive <> AValue then
  begin
    FActive := AValue;
    Changed(False);
  end;
end;

procedure TStatusPanel.SetAutoSizeToText(AValue: Boolean);
begin
  if FAutoSizeToText <> AValue then
  begin
    FAutoSizeToText := AValue;
    Changed(False);
  end;
end;

procedure TStatusPanel.SetAutoWidth(AValue: Boolean);
begin
  if FAutoWidth <> AValue then
  begin
    FAutoWidth := AValue;
    Changed(False);
  end;
end;

procedure TStatusPanel.SetControl(AValue: TControl);
begin
  if FControl = AValue then
  begin
    Exit;
  end;

  // 떼어 낼 때는 부모만 끊는다 — 수명은 만든 쪽 몫이라 해제하지 않는다.
  if Assigned(FControl) then
  begin
    FControl.Parent := nil;
  end;

  FControl := AValue;

  if Assigned(FControl) then
  begin
    var LBar := GetBar;
    if Assigned(LBar) then
    begin
      // 주의: Parent 를 가장 먼저 지정한다. 윈도우 핸들이 필요한 속성·메서드를 Parent 설정 전에
      //   부르면 "Control has no parent window" 가 난다(프로젝트 공통 함정).
      FControl.Parent := LBar;
    end;

    FKind := spkControl;   // 컨트롤을 담으면 텍스트·아이콘은 그리지 않는다
  end;

  Changed(True);
end;

procedure TStatusPanel.SetDimmed(AValue: Boolean);
begin
  if FDimmed <> AValue then
  begin
    FDimmed := AValue;
    Changed(False);
  end;
end;

{ 키보드 상태 종류로 지정된 패널의 기본 라벨·정렬·토글 콜백을 자동 구성한다.
  라벨은 아직 비어 있을 때만 설정하여 소비자 지정 라벨을 덮어쓰지 않는다. }
procedure TStatusPanel.SetKeyboardDefaults(const ALabel: string; AVirtKey: Word; AExtended, AInitialDimmed: Boolean);
begin
  if GetText = '' then
  begin
    Text := ALabel;
  end;

  // 키보드 상태 배지는 짧은 라벨(CAPS/NUM/INS)이므로 스너그한 고정폭으로 강제한다.
  // (패널 기본 Width 는 100 이라 그대로 두면 너무 넓다. LayoutPanels 는 Width 를 사용.)
  // 텍스트 렌더 패딩을 감안해 4자 라벨(CAPS)이 잘리지 않는 최소 폭으로 설정한다.
  // 더 넓게 원하면 Kind 지정 후 Width 를 다시 설정하면 된다.
  Width := 50;
  FMinWidth := 50;

  FAlignment := taCenter;
  FDimmed := AInitialDimmed;

  // 누르면 그 키를 한 번 보내 상태를 뒤집는다(TStatusBar.DispatchClick).
  FToggleKey := AVirtKey;
  FToggleKeyExtended := AExtended;
end;

procedure TStatusPanel.ZoomResetClick(ASender: TObject);
begin
  if Assigned(FZoom) then
  begin
    { 값을 세우면 슬라이더가 <c>OnChange</c> 로 알린다 — 여기서 따로 알리지 않는다
      (같은 일을 하는 통로가 둘이면 언젠가 한쪽만 걸린다). }
    FZoom.Position := FZoomDefault;
  end;
end;

procedure TStatusPanel.SyncZoomHostColor;
begin
  if not Assigned(FZoomHost) then
  begin
    Exit;
  end;

  var LBar := GetBar;
  if not Assigned(LBar) then
  begin
    Exit;
  end;

  { 주의: <b>판의 배경은 상태바를 따라간다</b> — TPanel 의 기본은 UseThemeColor=True 라
    Theme('bg')(창 <b>본문</b> 배경)를 칠하는데, 상태바는 Theme('statusbar.bg') 로 칠한다.
    두 토큰은 대개 다른 색이라, 그대로 두면 이 판만 밝게 떠 보인다.
    주의: <c>ParentColor</c> 로는 안 된다 — 상태바는 자기 <c>Color</c> 프로퍼티를 갱신하지 않고
    <c>FColors.Background</c> 로 직접 그리므로, 부모의 Color 를 따라가 봐야 엉뚱한 값이다. }
  FZoomHost.UseThemeColor := False;
  FZoomHost.Color := LBar.Colors.Background;
end;

procedure TStatusPanel.UpdateZoomCaption;
begin
  if not Assigned(FZoomReset) or not Assigned(FZoom) then
  begin
    Exit;
  end;

  { 주의: 서식은 슬라이더의 것을 쓴다 — 말풍선과 단추가 <b>다른 모양</b>으로 같은 값을 적으면
    둘이 다른 값처럼 보인다. 앱이 <c>ValueFormat</c> 을 바꾸면 여기도 따라간다. }
  var LFormat := FZoom.ValueFormat;

  if LFormat = '' then
  begin
    LFormat := '%d%%';
  end;

  FZoomReset.Caption := Format(LFormat, [FZoom.Position]);

  { 캡션이 배율을 따라가므로 「무엇이 일어나는가」는 힌트만 말한다. }
  FZoomReset.Hint := SRes(@SStatusBarZoomResetToFormat, [FZoomDefault]);
end;

procedure TStatusPanel.BuildKindControl;
begin
  { 종류를 바꿔 가며 세우면 앞의 것이 남는다 — 새로 짓기 전에 우리 것을 걷는다. }
  if Assigned(FOwnedControl) then
  begin
    var LOld := FOwnedControl;

    FOwnedControl := nil;
    FProgress := nil;
    FZoom := nil;
    FControl := nil;

    LOld.Free;
  end;

  { 주의: <b>폭은 <c>Width</c> 에 준다 — <c>MinWidth</c> 가 아니다.</b> <c>CalcWidth</c> 는
    <c>Width > 0</c> 이면 그 값을, 아니면 <c>MinWidth</c> 를 쓴다.
    주의: <b>「비어 있을 때만 채운다」로 두면 한 번도 걸리지 않는다</b> — 패널은 만들어질 때
    이미 <b>0 이 아닌 폭</b>을 갖고, 그 폭에서는 슬라이더가 −/+ 와 단추에 눌려 트랙이 26px 로
    준다. 그래서 <b>무조건</b> 세운다.
    주의: <b>앱이 다른 폭을 원하면 <c>Kind</c> 를 준 <u>뒤에</u> 적는다</b> — 그 순서가 자연스럽고
    (종류를 정하고 크기를 정한다), 여기서 뒤늦게 덮을 일도 없다. }
  if FKind = spkZoom then
  begin
    Width := ZOOM_WIDTH_DEFAULT;
  end
  else
  begin
    Width := PROGRESS_WIDTH_DEFAULT;
  end;

  var LBar := GetBar;

  { 주의: <b>상태바가 아직 없으면 짓지 않는다</b> — 컨트롤은 Parent 가 있어야 핸들을 얻는다.
    .dfm 스트리밍에서는 Kind 가 컬렉션이 상태바에 붙기 <b>전에</b> 들어올 수 있다. }
  if not Assigned(LBar) then
  begin
    Exit;
  end;

  case FKind of
    spkZoom:
    begin
      { 주의: <b>담는 판을 하나 둔다</b> — 이 종류는 컨트롤을 <b>둘</b> 담는다(슬라이더 + 「100%」).
        상태바의 배치는 패널당 컨트롤 <b>하나</b>만 앉히므로, 둘을 나란히 두려면 그 하나가
        판이어야 한다. }
      FZoomHost := TPanel.Create(LBar);
      FZoomHost.Parent := LBar;
      FZoomHost.Border.Visible := False;
      SyncZoomHostColor;

      { 주의: <b>기본값으로 되돌리는 단추</b>. 슬라이더를 끌어 100% 를
        정확히 맞추는 것은 어렵고, 「원래대로」는 확대/축소에서 가장 자주 하는 일이다.
        주의: <c>alRight</c> 라 슬라이더가 남은 자리를 다 쓴다 — 판이 넓어지면 트랙이 넓어진다. }
      FZoomReset := TButton.Create(FZoomHost);
      FZoomReset.Parent := FZoomHost;
      FZoomReset.Align := alRight;
      FZoomReset.Width := MulDiv(ZOOM_RESET_W, ItemPPI, 96);
      FZoomReset.Caption := '100%';
      FZoomReset.Hint := SRes(@SStatusBarZoomResetTo100);

      { 주의: <b>평소엔 표시, 호버엔 단추</b> — 근거는 ZOOM_RESET_W 주석에 있다. }
      FZoomReset.Variant := bvGhost;
      FZoomReset.TabStop := False;
      FZoomReset.Radius := 3;
      FZoomReset.OnClick := ZoomResetClick;

      FZoom := TStatusZoomSlider.Create(FZoomHost);
      TStatusZoomSlider(FZoom).FPanel := Self;
      FZoom.Parent := FZoomHost;
      FZoom.Align := alClient;

      { 주의: <c>Transparent</c> 는 슬라이더의 <b>기본값</b>이라 여기서 켜지 않는다 — 담는 판
        (<see cref="SyncZoomHostColor"/>)이 상태바 색을 쓰고, 슬라이더가 그 색을 따라간다.
        슬라이더가 <c>Theme('bg')</c> 를 덮어 칠하면 상태바 위에 <b>흰 네모</b>가 뜬다. }

      { 상태바 높이에 맞춘 낮은 키 — 트랙·썸이 줄에 눌리지 않는다. }
      FZoom.CompactMode := True;
      FZoom.Min := ZOOM_MIN_DEFAULT;
      FZoom.Max := ZOOM_MAX_DEFAULT;
      FZoom.Position := 100;

      { −/+ 는 슬라이더가 낸다 — 상태바가 단추 둘을 따로 얹으면 그 배치·DPI 를 또 관리해야 한다. }
      FZoom.ShowSpinButtons := True;

      { 주의: <b>숫자는 <u>끄는 동안에만</u> 띄운다</b>(<c>svpDrag</c>).
        기본값 <c>svpRight</c> 은 트랙 오른쪽에 <b>고정 칸</b>을 떼어 가는데, 상태줄처럼 폭이
        아쉬운 자리에서는 그 칸이 트랙을 거의 다 먹어 <b>끌 자리가 남지 않는다</b>.
        평소에는 한 줄도 쓰지 않고, 정확한 숫자는 정작 필요한 순간(끄는 동안)에만 뜬다.
        주의: <c>ShowValue</c> 는 켜 둔다 — 말풍선도 그 스위치를 함께 본다. }
      FZoom.ShowValue := True;
      FZoom.ValuePos := svpDrag;
      FZoom.ValueFormat := '%d%%';
      FZoom.ShowTicks := False;

      { 주의: <b>단추가 현재 배율을 적는다</b> — 슬라이더를 끌든 단축키로 <c>ZoomPercent</c> 를 쓰든
        <c>SetPosition</c> 을 지나므로 슬라이더의 DoChange(TStatusZoomSlider) 한 곳이면 된다.
        주의: <c>OnChange</c> 에 걸지 않는다 — 앱이 값 변화를 받는 자리가 그것이라, 패널이 차지하면
        앱이 거는 순간 캡션이 조용히 멈춘다. }
      UpdateZoomCaption;

      FOwnedControl := FZoomHost;
    end;

    spkProgress:
    begin
      FProgress := TProgressBar.Create(LBar);
      FProgress.Parent := LBar;
      FProgress.Min := 0;
      FProgress.Max := 100;

      { 주의: 상태바 높이에 백분율 글자를 넣으면 읽히지 않는다 — 숫자가 필요하면 옆 패널에 적는다. }
      FProgress.ShowText := False;

      FOwnedControl := FProgress;
    end;
  end;

  FControl := FOwnedControl;
end;

function TStatusPanel.GetZoomPercent: Integer;
begin
  if Assigned(FZoom) then
  begin
    Exit(Round(FZoom.Position));
  end;

  Result := 100;
end;

procedure TStatusPanel.SetZoomPercent(AValue: Integer);
begin
  if Assigned(FZoom) then
  begin
    FZoom.Position := AValue;
  end;
end;

procedure TStatusPanel.SetKind(AValue: TStatusPanelKind);
begin
  if FKind = AValue then
  begin
    Exit;
  end;

  FKind := AValue;

  case FKind of
    spkCapsLock:
    begin
      SetKeyboardDefaults('CAPS', VK_CAPITAL, False, True);
    end;
    spkNumLock:
    begin
      SetKeyboardDefaults('NUM', VK_NUMLOCK, True, True);
    end;
    spkScrollLock:
    begin
      SetKeyboardDefaults('SCRL', VK_SCROLL, False, True);
    end;
    spkInsert:
    begin
      SetKeyboardDefaults('INS', VK_INSERT, False, False);
    end;
    spkZoom, spkProgress:
    begin
      BuildKindControl;
    end;
  end;

  var LBar := GetBar;
  if Assigned(LBar) then
  begin
    LBar.RefreshKeyboardTimer;
  end;

  Changed(False);
end;

procedure TStatusPanel.SetText(const AValue: string);
begin
  // 상속 Caption 에 매핑 — Caption setter 가 Changed(False) 를 호출한다
  Caption := AValue;
end;

procedure TStatusPanel.BlinkTick(AVisible: Boolean);
begin
  FBlinkHidden := not AVisible;
  Changed(False);
end;

function TStatusPanel.QueryInterface(const IID: TGUID; out Obj): HResult;
begin
  if GetInterface(IID, Obj) then
  begin
    Result := S_OK;
  end
  else
  begin
    Result := E_NOINTERFACE;
  end;
end;

function TStatusPanel._AddRef: Integer;
begin
  Result := -1;
end;

function TStatusPanel._Release: Integer;
begin
  Result := -1;
end;

function TStatusPanel.CalcWidth(AD2D: TD2DCanvas): Integer;
begin
  // 명시 Width(96DPI 논리) 우선 — 베이스 레이아웃은 미사용(상태바가 자체 LayoutPanels 수행)
  if Width > 0 then
  begin
    Result := MulDiv(Width, ItemPPI, 96);
  end
  else
  begin
    Result := MulDiv(FMinWidth, ItemPPI, 96);
  end;
end;

function TStatusPanel.DisplayText: string;
begin
  Result := Text;
  if FKind = spkMessage then
  begin
    { 걷힌 힌트는 대기 문구를 남긴다(ApplyLongHint) — 그것도 비어 있는 것이다 }
    var LBar := GetBar;
    if (LBar <> nil) and ((Result = '') or (Result = LBar.IdleText)) then
    begin
      Result := LBar.RestingText;
    end;
  end;
end;

function TStatusPanel.HasClickHandler: Boolean;
begin
  Result := Assigned(FOnClick) or (FToggleKey <> 0) or (GetAction <> nil);
end;

function TStatusPanel.ListIcon: TSvgIcon;
begin
  var LBar := GetBar;
  Result := if (LBar <> nil) and (LBar.Images <> nil) then LBar.Images.GetIcon(ImageIndex) else nil;
end;

function TStatusPanel.TextWidthNeeded(AD2D: TD2DCanvas): Integer;
begin
  { 아이콘 슬롯 + 좌우 패딩 + 글자 — <c>PaintTo</c> 와 <b>같은 상수</b>를 쓴다. 갈리면 상자가
    글자보다 작아져 결국 잘린다. }
  Result := MulDiv(TEXT_PAD, ItemPPI, 96) * 2;

  if (IconName <> '') or (ListIcon <> nil) then
  begin
    Inc(Result, MulDiv(ICON_SIZE + ICON_TEXT_GAP, ItemPPI, 96));
  end;

  if FDropDown then
  begin
    Inc(Result, MulDiv(CHEVRON_SIZE + ICON_TEXT_GAP, ItemPPI, 96));
  end;

  var LText := DisplayText;
  if (LText <> '') and Assigned(AD2D) then
  begin
    Inc(Result, AD2D.TextWidth(LText));
  end;
end;

procedure TStatusPanel.PaintTo(AD2D: TD2DCanvas);
var
  LBar: TCustomStatusBar;
  LBaseColor: TColor;
  LTextColor: TColor;
  LRect: TRect;
  LPPI: Integer;
  LIconSize: Integer;
  LTextPad: Integer;
  LIconGap: Integer;
  LTextW: Integer;
  LIconW: Integer;
  LIconY: Integer;
  LStart: Integer;
  LText: string;
begin
  LBar := GetBar;

  if LBar = nil then
  begin
    Exit;
  end;

  if FBlinkHidden then
  begin
    Exit;
  end;

  LText := DisplayText;

  // 컨트롤을 담은 패널은 자식 컨트롤이 스스로 그린다 — 텍스트·아이콘을 겹쳐 그리면
  // 컨트롤 뒤로 글자가 비쳐 지저분해진다.
  if Assigned(FControl) then
  begin
    Exit;
  end;

  LRect := Bounds;
  LPPI := ItemPPI;

  if FBevel = pbRaised then
  begin
    AD2D.DrawRect(Rect(LRect.Left + 1, LRect.Top + 2, LRect.Right - 1, LRect.Bottom - 1), LBar.Colors.Separator);
  end;

  { 디자이너에서는 글로 보인다: 그려 줄 코드가 없다 }
  if (FStyle = psOwnerDraw) and not (csDesigning in LBar.ComponentState) then
  begin
    var LInside := Rect(LRect.Left + 2, LRect.Top + 3, LRect.Right - 2, LRect.Bottom - 2);
    var LLook := Default(TOwnerItemLook);
    LLook.Font := LBar.Font;
    LLook.TextColor := if FFontColor <> clNone then FFontColor else LBar.Colors.Text;
    LLook.BackColor := LBar.Colors.Background;
    var LSelf := Self;
    PaintOwnerDrawn(AD2D, LBar.Canvas, LInside, LBar.ClientRect, [], LLook,
      procedure
      begin
        LBar.DrawPanel(LSelf, LInside);
      end);
    Exit;
  end;

  LIconSize := MulDiv(ICON_SIZE, LPPI, 96);
  LTextPad := MulDiv(TEXT_PAD, LPPI, 96);
  LIconGap := MulDiv(ICON_TEXT_GAP, LPPI, 96);

  // 기본 텍스트 색 — Active/Dimmed 에 따라 결정
  if FActive then
  begin
    LBaseColor := LBar.Colors.Text;
  end
  else
  if FDimmed then
  begin
    LBaseColor := LBar.Colors.TextDim;
  end
  else
  begin
    LBaseColor := LBar.Colors.Text;
  end;

  { 활성 칩 — 워크스페이스 탭과 동일한 둥근 모서리. 상태바는 폼 최하단이므로
    탭이 아래쪽인 형태: 위 모서리는 컨텐츠로 클리핑(Top-8), 아래 모서리만 둥글게. }
  if FActive then
  begin
    { LBar.Colors 는 ThemeChanged 에서 이미 캐스케이드로 해석해 둔 캐시 — TStatusPanel
      은 TCustomControl 이 아니라 ResolvedPartStyle 을 직접 부를 수 없다(protected, 이
      유닛 소속도 아님). Vcl.TabStyleRenderer 와 같은 이유로 소유 컨트롤이 미리 해석해 둔
      값을 읽는다. }
    var LChip := Rect(LRect.Left + MulDiv(2, LPPI, 96), LRect.Top - MulDiv(8, LPPI, 96),
      LRect.Right - MulDiv(2, LPPI, 96), LRect.Bottom - MulDiv(2, LPPI, 96));
    AD2D.FillRoundRect(LChip, MulDiv(8, LPPI, 96), LBar.Colors.ChipBg);
    AD2D.DrawRoundRectOutline(LChip, MulDiv(8, LPPI, 96), LBar.Colors.ChipBorder, 0.5, 2);
  end
  else
  if FTab then
  begin
    { 비활성 탭 — 클릭 가능한 탭임을 옅은 배경(tab.inactive)으로 표시(활성 시 'bg' 보다 옅음). }
    var LChip := Rect(LRect.Left + MulDiv(2, LPPI, 96), LRect.Top - MulDiv(8, LPPI, 96),
      LRect.Right - MulDiv(2, LPPI, 96), LRect.Bottom - MulDiv(2, LPPI, 96));

    { 주의: <b>호버·눌림을 그린다.</b> 상태(bisHot/bisPressed)는 베이스 바가 이미 추적하고
      있었는데 여기서 <b>읽지 않아</b>, 누를 수 있는 칩이 아무 반응도 하지 않았다 —
      사용자에게는 "죽은 버튼" 으로 보인다(미리보기 상태표시줄의 −/+).
      주의: 칩 자체는 이미 그리고 있었으므로 새로 만들 것은 <b>색 선택</b>뿐이다. }
    var LChipBg := LBar.Colors.TabChipBg;
    if bisPressed in State then
    begin
      LChipBg := LBar.Colors.ChipBg;
    end
    else
    if bisHot in State then
    begin
      LChipBg := LBar.Colors.TabChipHot;
    end;

    AD2D.FillRoundRect(LChip, MulDiv(8, LPPI, 96), LChipBg);

    { 눌린 동안에는 테두리도 준다 — 색만 바꾸면 옅은 테마에서 차이가 보이지 않는다. }
    if bisPressed in State then
    begin
      AD2D.DrawRoundRectOutline(LChip, MulDiv(8, LPPI, 96),
        LBar.Colors.ChipBorder, 0.5, 2);
    end;
  end;

  { 누를 수 있는 칸 — 마우스 아래에서만 바탕이 생긴다 }
  if not FActive and not FTab and HasClickHandler and ([bisHot, bisPressed] * State <> []) then
  begin
    var LInset := MulDiv(3, LPPI, 96);
    AD2D.FillRoundRect(Rect(LRect.Left + MulDiv(1, LPPI, 96), LRect.Top + LInset, LRect.Right - MulDiv(1, LPPI, 96),
      LRect.Bottom - LInset), MulDiv(4, LPPI, 96),
      if bisPressed in State then LBar.Colors.ChipBorder else LBar.Colors.TabChipHot);
  end;

  { 펼침 표시는 오른쪽 끝 — 글자와 아이콘은 그 앞까지 }
  if FDropDown then
  begin
    var LChevron := MulDiv(CHEVRON_SIZE, LPPI, 96);
    var LChevronX := LRect.Right - LTextPad - LChevron;
    var LChevronY := LRect.Top + (LRect.Height - LChevron) div 2 + MulDiv(ICON_VALIGN_NUDGE, LPPI, 96);
    DrawSegmentContent(AD2D, Rect(LChevronX, LChevronY, LChevronX + LChevron, LChevronY + LChevron),
      '', 'chevron-down', bdIcon, CHEVRON_SIZE, LBar.Colors.TextDim, LPPI, taLeftJustify);
    LRect.Right := LChevronX;
  end;

  LTextColor := LBaseColor;

  if FFontColor <> clNone then
  begin
    LTextColor := FFontColor;
  end;

  if (FHotFontColor <> clNone) and (bisHot in State) then
  begin
    LTextColor := FHotFontColor;
  end;

  var LIconColor := if FIconColor <> clNone then FIconColor else LBaseColor;

  { 아이콘 + 텍스트 배치. ContentOffsetY 로 수직 이동. }
  LTextW := 0;

  if LText <> '' then
  begin
    LTextW := AD2D.TextWidth(LText);
  end;

  LIconW := 0;

  var LListIcon := ListIcon;
  var LHasIcon := (IconName <> '') or (LListIcon <> nil);
  if LHasIcon then
  begin
    LIconW := LIconSize + LIconGap;   { 아이콘 슬롯 = 아이콘 + 간격 }
  end;

  { 아이콘 수직 중앙 + 텍스트 광학 중심 보정(NUDGE). 텍스트는 line-box 중앙정렬이라
    글리프가 약간 위로 보여 아이콘이 상대적으로 높아 보임 → 1px 내려 맞춘다. }
  LIconY := LRect.Top + (LRect.Height - LIconSize) div 2 + FContentOffsetY +
    MulDiv(ICON_VALIGN_NUDGE, LPPI, 96);

  { 우측 정렬 — 텍스트를 전체 폭에서 우측 정렬(측정 오차에 무관·잘림 없음),
    아이콘은 텍스트 왼쪽에 배치. }
  if FAlignment = taRightJustify then
  begin
    if LText <> '' then
    begin
      // APadding=0 — 이미 LTextPad 로 좌우 여백을 확보했으므로 DrawTextRect 내부 패딩(기본 4)을
      // 이중 적용하지 않는다(좁은 패널에서 라벨 잘림 방지).
      AD2D.DrawTextRect(Rect(LRect.Left + LTextPad, LRect.Top + FContentOffsetY,
        LRect.Right - LTextPad, LRect.Bottom + FContentOffsetY),
        LText, taRightJustify, LTextColor, 1.0, 0);
    end;

    if LHasIcon then
    begin
      var LIconX := LRect.Right - LTextPad - LTextW - LIconW;

      if LIconX < LRect.Left + LTextPad then
      begin
        LIconX := LRect.Left + LTextPad;
      end;

      DrawSegmentContent(AD2D, Rect(LIconX, LIconY, LIconX + LIconSize, LIconY + LIconSize),
        '', IconName, bdIcon, ICON_SIZE, LIconColor, LPPI, taLeftJustify, True, LListIcon);
    end;

    Exit;
  end;

  { 좌/중앙 — 아이콘+텍스트 묶음 시작점 계산 후 좌측 기준 렌더. }
  if FAlignment = taCenter then
  begin
    LStart := LRect.Left + (LRect.Width - LIconW - LTextW) div 2;
  end
  else
  begin
    LStart := LRect.Left + LTextPad;
  end;

  if LStart < LRect.Left + LTextPad then
  begin
    LStart := LRect.Left + LTextPad;
  end;

  if LHasIcon then
  begin
    DrawSegmentContent(AD2D, Rect(LStart, LIconY, LStart + LIconSize, LIconY + LIconSize),
      '', IconName, bdIcon, ICON_SIZE, LIconColor, LPPI, taLeftJustify, True, LListIcon);
    Inc(LStart, LIconSize + LIconGap);
  end;

  if LText <> '' then
  begin
    // 우변을 여유있게(패널 우측까지) + APadding=0 — 중앙 정렬된 짧은 라벨이 내부 패딩으로
    // 잘리지 않도록 한다. LStart 가 이미 중앙/좌측 여백을 반영한다.
    AD2D.DrawTextRect(Rect(LStart, LRect.Top + FContentOffsetY,
      LRect.Right, LRect.Bottom + FContentOffsetY),
      LText, taLeftJustify, LTextColor, 1.0, 0);
  end;
end;
{$ENDREGION}

{$REGION 'TStatusPanels'}
constructor TStatusPanels.Create(AOwner: TCustomStatusBar);
begin
  inherited Create(AOwner, TStatusPanel);
end;

function TStatusPanels.Add(const AName: string): TStatusPanel;
begin
  Result := TStatusPanel(inherited Add);
  Result.Name := AName;
end;

function TStatusPanels.Find(const AName: string): TStatusPanel;
begin
  Result := TStatusPanel(inherited Find(AName));
end;

function TStatusPanels.GetItem(AIndex: Integer): TStatusPanel;
begin
  Result := TStatusPanel(inherited Items[AIndex]);
end;
{$ENDREGION}

{$REGION 'TStatusBar'}
const
  // 화면에 올리기를 기다리는 로그의 상한 — 메시지 이력의 기본 길이와 같다.
  LOG_PENDING_MAX = 100;

function TCustomStatusBar.ColorGoesOverStyle: Boolean;
begin
  Result := True;
end;

procedure TCustomStatusBar.HandleLogEntry(const AEntry: TLogEntry);
begin
  if not (AEntry.Level in FLogFollowLevels) then
  begin
    Exit;
  end;

  { 상태바가 스스로 쓴 로그(LogMessages)를 되받지 않는다 — 되받으면 무한 반향이 된다. }
  if SameText(AEntry.Tag, 'Status') then
  begin
    Exit;
  end;

  { 주의: 어느 스레드에서든 들어온다. VCL 접근은 메인 스레드에서만.
    값을 지역으로 복사한 뒤 캡처한다 — 레코드 파라미터를 그대로 캡처하면 호출자가
    스택을 회수한 뒤 읽게 된다. }
  var LText := AEntry.Text;
  var LKind := smkInfo;
  case AEntry.Level of
    llWarning:
      LKind := smkWarning;
    llError, llFatal:
      LKind := smkError;
  end;

  { 주의: <b>건마다 메인 큐에 넣지 않는다.</b> 워커가 로그를 쏟아내면 건수만큼 쌓인 갱신이 메인 스레드를
    붙잡는다. 건은 여기 모아 두고, 갱신은 아직 넣어 둔 것이 없을 때 <b>하나만</b> 넣어 모인 것을 한 번에 올린다.
    주의: 모아 두는 건수에 상한을 둔다 — 메인 스레드가 멈춰 있는 동안에도 끝없이 자라지 않게. 넘치면 오래된
      것부터 버린다(이력도 최근 것만 남기므로 잃는 것이 같다). }
  System.TMonitor.Enter(FLogPendingLock);
  try
    if FLogPending.Count >= LOG_PENDING_MAX then
    begin
      FLogPending.Delete(0);
    end;

    FLogPending.AddObject(LText, TObject(NativeInt(Ord(LKind))));
  finally
    System.TMonitor.Exit(FLogPendingLock);
  end;

  if AtomicExchange(FLogPendingPosted, 1) <> 0 then
  begin
    Exit;
  end;

  { 주의: TThread.Queue 로 넘기고 그 안에서 <b>FLogFollow 를 다시 확인</b>하는 것으로는 막지
    못한다 — 상태바가 사라졌으면 <b>그 필드를 읽는 것 자체가 해제된 객체 접근</b>이다.
    표식은 참조 카운트로 살아 있으므로 안전하게 물어볼 수 있다. }
  TAsync.PostAlive(FAlive,
    procedure
    begin
      // 표시부터 내린다 — 이 뒤에 들어온 건은 새 갱신을 넣는다.
      AtomicExchange(FLogPendingPosted, 0);

      var LBatch := TStringList.Create;
      try
        System.TMonitor.Enter(FLogPendingLock);
        try
          LBatch.Assign(FLogPending);
          FLogPending.Clear;
        finally
          System.TMonitor.Exit(FLogPendingLock);
        end;

        if FLogFollow then
        begin
          for var I := 0 to LBatch.Count - 1 do
          begin
            ShowMessage(LBatch[I], TStatusMessageKind(NativeInt(LBatch.Objects[I])));
          end;
        end;
      finally
        LBatch.Free;
      end;
    end);
end;

procedure TCustomStatusBar.SetLogFollow(AValue: Boolean);
begin
  if FLogFollow = AValue then
  begin
    Exit;
  end;

  FLogFollow := AValue;

  { 주의: 디자인 타임에는 값만 둔다 — 폼 디자이너 안에서 구독하면 IDE·확장의 로그가 상태 표시줄에 흐른다(TLogViewer 와
    같다). 실행할 때 DFM 을 읽으며 다시 이 세터를 지나 구독한다. }
  if csDesigning in ComponentState then
  begin
    Exit;
  end;

  if FLogFollow then
  begin
    TLog.Instance.Subscribe(HandleLogEntry);
  end
  else
  begin
    TLog.Instance.Unsubscribe(HandleLogEntry);
  end;
end;

constructor TCustomStatusBar.Create(AOwner: TComponent);
begin
  FAlive := TAsync.NewAliveToken;
  FLogPendingLock := TObject.Create;
  FLogPending := TStringList.Create;
  inherited Create(AOwner);
  KeepsPlace := True;

  Height := 32;
  Align := alBottom;
  FSizeGrip := True;

  FMessageHistory := TList<TStatusMessage>.Create;
  FMessageHistoryMax := 100;
  FLogMessages := False;
  FLogFollow := False;
  FLogFollowLevels := [llWarning, llError, llFatal];   { Debug 까지 흘리면 상태바가 쉴 새 없이 바뀐다 }

  FAutoHint := True;

  { 주의: <b>디자이너에 <u>떨어뜨릴 때만</u></b> 기본 패널을 만든다. 판별은 「디자인 중이고
    소유 폼이 로드 중이 아니다」 — 폼을 여는 동안에는 자식이 만들어질 때 폼에 csLoading
    이 서 있다. 이 구분이 없으면 <b>패널이 하나도 없던 기존 폼</b>을 열 때마다 패널 둘이
    새로 생겨 저장되고, 앱이 코드로 패널을 만드는 화면은 개수가 두 개씩 늘어난다.
    (빈 컬렉션은 .dfm 에 아예 쓰이지 않으므로 로드가 지워 주지도 못한다.) }
  if (csDesigning in ComponentState) and Assigned(AOwner) and
     not (csLoading in AOwner.ComponentState) then
  begin
    CreateDefaultPanels;
  end;

  ThemeChanged;
end;

procedure TCustomStatusBar.CreateDefaultPanels;
begin
  var LPanels := GetPanels;
  if LPanels.Count > 0 then
  begin
    Exit;
  end;

  { 1번 — 메시지. AutoWidth 가 「나머지를 다 먹는다」이므로 폼 너비에서 다른 패널을
    뺀 만큼 차지한다. 이름 'message' 는 IStatusService 가 찾는 이름이다. }
  { 주의: 글자는 넣지 않는다 — 빈 메시지 패널은 IdleText 를 그려 보이고(DisplayText), 문구를
    넣으면 그 화면 문구가 .dfm 에 실린다. }
  var LMsg := LPanels.Add('message');
  LMsg.Kind := spkMessage;
  LMsg.AutoWidth := True;

  { 2번 — 앱 이름. 디자인 중에는 Application.Title 이 IDE 의 것이므로 비워 두고, 실행할 때
    Loaded 가 비어 있으면 앱 제목으로 채운다. }
  var LApp := LPanels.Add('app');
  LApp.PanelAlign := spaRight;
end;

function TCustomStatusBar.GetIdleText: string;
begin
  Result := FIdleText;
  if Result = '' then
  begin
    Result := SLangDef('statusbar.idle', '준비...');
  end;
end;

function TCustomStatusBar.IsIdleTextStored: Boolean;
begin
  Result := FIdleText <> '';
end;

function TCustomStatusBar.IsFontStored: Boolean;
begin
  if ParentFont then
  begin
    Exit(False);
  end;

  { FontNeedsStoring 와 같은 기준이되 색은 뺀다 — ThemeChanged 가 Colors.Text 로 덮는다. }
  Result := not (SameText(Font.Name, SLang('system.font')) and (Font.Size = 9) and (Font.Style = [])
    and (Font.Charset = DEFAULT_CHARSET) and (Font.Pitch = TFontPitch.fpDefault));
end;

procedure TCustomStatusBar.Loaded;
begin
  inherited;

  if csDesigning in ComponentState then
  begin
    Exit;
  end;

  var LApp := GetPanels.Find('app');
  if (LApp <> nil) and (LApp.Text = '') and (LApp.Control = nil) then
  begin
    LApp.Text := Application.Title;
  end;
end;

{ 롱힌트 길잡이 — Application.OnHint 와 BarLongHintNotify 를 한 번만 잡고, 잡고 있는 상태 표시줄 모두에 나눠 준다.
  주의: 표시줄마다 「앞 처리기를 기억해 두고 내 것을 건다」 사슬로 하지 않는다 — 표시줄은 만들어지고 풀리는 차례가
  뒤섞인다(떠 있는 창마다 표시줄이 있다). 그러면 풀린 표시줄을 가리키는 처리기가 되살아나 AV 가 나거나,
  A→B→A 처럼 서로를 가리키는 고리가 생겨 힌트 하나에 스택이 넘친다. 목록은 차례와 상관이 없다. }
type
  THintRouter = class
  public
    procedure AppHint(ASender: TObject);
  end;

var
  GHintBars: TList<TCustomStatusBar> = nil;
  GHintRouter: THintRouter = nil;
  GOrigAppHint: TNotifyEvent = nil;
  GOrigBarHint: TBarLongHintNotify = nil;
  GBarHook: TBarLongHintNotify = nil;

procedure RouteLongHint(const AText: string);
begin
  if not Assigned(GHintBars) then
  begin
    Exit;
  end;

  for var LBar in GHintBars.ToArray do
  begin
    LBar.ApplyLongHint(AText);
  end;
end;

procedure THintRouter.AppHint(ASender: TObject);
begin
  if Assigned(GOrigAppHint) then
  begin
    GOrigAppHint(ASender);
  end;

  RouteLongHint(LongHintText(Application.Hint));
end;

procedure InstallHintRouter;
begin
  if not Assigned(GHintRouter) then
  begin
    GHintRouter := THintRouter.Create;
  end;

  // 주의: 원래 처리기를 보관하고 건다 — 덮어쓰면 앱이나 다른 컴포넌트가 걸어 둔 힌트 처리가 조용히 끊긴다.
  GOrigAppHint := Application.OnHint;
  Application.OnHint := GHintRouter.AppHint;

  GOrigBarHint := BarLongHintNotify;
  GBarHook :=
    procedure(const AText: string)
    begin
      if Assigned(GOrigBarHint) then
      begin
        GOrigBarHint(AText);
      end;

      RouteLongHint(AText);
    end;
  BarLongHintNotify := GBarHook;
end;

procedure UninstallHintRouter;
begin
  // 되돌린다. 주의: 우리 것이 아직 걸려 있을 때만 — 그 사이 누가 다시 걸었다면 그쪽이 최신이므로 건드리지 않는다.
  if Assigned(GHintRouter) and Assigned(Application) then
  begin
    var LMine: TNotifyEvent := GHintRouter.AppHint;
    var LCur := TMethod(Application.OnHint);
    if (LCur.Code = TMethod(LMine).Code) and (LCur.Data = TMethod(LMine).Data) then
    begin
      Application.OnHint := GOrigAppHint;
    end;
  end;

  if Assigned(GBarHook) and (PPointer(@BarLongHintNotify)^ = PPointer(@GBarHook)^) then
  begin
    BarLongHintNotify := GOrigBarHint;
  end;

  GBarHook := nil;
  GOrigBarHint := nil;
  GOrigAppHint := nil;
end;

procedure TCustomStatusBar.HookHints(AHook: Boolean);
begin
  if AHook = FHintHooked then
  begin
    Exit;
  end;

  if AHook then
  begin
    if not Assigned(GHintBars) then
    begin
      GHintBars := TList<TCustomStatusBar>.Create;
    end;

    if GHintBars.Count = 0 then
    begin
      InstallHintRouter;
    end;

    GHintBars.Add(Self);
  end
  else
  if Assigned(GHintBars) then
  begin
    GHintBars.Remove(Self);
    if GHintBars.Count = 0 then
    begin
      UninstallHintRouter;
    end;
  end;

  FHintHooked := AHook;
end;

procedure TCustomStatusBar.ApplyLongHint(const AText: string);
begin
  if not FAutoHint or (csDestroying in ComponentState) then
  begin
    Exit;
  end;

  { 주의: SimpleText 는 건드리지 않는다 — 앱이 넣은 글이 힌트에 덮여 사라지면 안 된다. }
  if FSimplePanel then
  begin
    if FSimpleHint <> AText then
    begin
      FSimpleHint := AText;
      Invalidate;
    end;

    Exit;
  end;

  var LPanel := GetPanels.Find('message');
  if LPanel = nil then
  begin
    Exit;
  end;

  { 주의: 빈 힌트는 <b>보이던 힌트를 걷으라</b>는 뜻이지 메시지를 지우라는 뜻이 아니다. 메뉴 명령은
    팝업을 숨긴 뒤 실행되고 팝업 창은 <b>그 뒤에</b> 해제되며 빈 힌트를 쏜다 — 그것으로 메시지를
    지우면 명령이 방금 쓴 안내가 대기 문구에 덮여 한 번도 보이지 않는다. 메시지가 힌트를 밀어냈으면(ShowMessage 가 표식을 내린다) 그대로 둔다.
    빈 칸(ClearMessage 뒤)은 대기 문구로 채운다. }
  if (AText = '') and not FHintShowing and (LPanel.Text <> '') then
  begin
    Exit;
  end;

  FHintShowing := AText <> '';

  { 가리키는 것이 없으면 대기 문구로 돌아간다 — 마지막 힌트가 남아 있으면 지금 무엇을
    가리키는지 잘못 알린다. }
  { 주의: 힌트를 쓰는 순간 앞선 <b>메시지의 표식</b>을 걷는다 — 남겨 두면 「✓ 준비...」처럼
    지금 글과 무관한 아이콘·색이 따라다닌다(ClearMessage 의 같은 설명 참조). }
  LPanel.IconName := '';
  LPanel.FontColor := clNone;

  if AText = '' then
  begin
    LPanel.Text := GetIdleText;
  end
  else
  begin
    LPanel.Text := AText;
  end;
end;

procedure TCustomStatusBar.SetAutoHint(AValue: Boolean);
begin
  if FAutoHint = AValue then
  begin
    Exit;
  end;

  FAutoHint := AValue;
  if not (csDesigning in ComponentState) then
  begin
    HookHints(FAutoHint);
  end;
end;

function TCustomStatusBar.RestingText: string;
begin
  Result := '';
  if FShowFieldKeys and not (csDesigning in ComponentState) then
  begin
    var LWindow := WindowControl;
    if Assigned(LWindow) then
    begin
      Result := Vcl.Forms.FieldKeyHintText(LWindow.FocusedControl);
    end;
  end;

  if Result = '' then
  begin
    Result := GetIdleText;
  end;
end;

procedure TCustomStatusBar.SetShowFieldKeys(AValue: Boolean);
begin
  if FShowFieldKeys = AValue then
  begin
    Exit;
  end;

  FShowFieldKeys := AValue;
  Vcl.Forms.RepaintOnFocusMove(Self, AValue);
  Invalidate;
end;

procedure TCustomStatusBar.SetSimplePanel(AValue: Boolean);
begin
  if FSimplePanel = AValue then
  begin
    Exit;
  end;

  FSimplePanel := AValue;
  FSimpleHint := '';
  LayoutPanels;
  Invalidate;
end;

procedure TCustomStatusBar.SetSimpleText(const AValue: string);
begin
  if FSimpleText = AValue then
  begin
    Exit;
  end;

  FSimpleText := AValue;
  if FSimplePanel then
  begin
    Invalidate;
  end;
end;

function TCustomStatusBar.ShownSimpleText: string;
begin
  Result := if FSimpleHint <> '' then FSimpleHint else FSimpleText;
end;

function TCustomStatusBar.SimpleTextRect: TRect;
begin
  Result := Rect(MulDiv(FLeftPadding, CurrentPPI, 96), 1, ClientWidth, ClientHeight);
  if FSizeGrip then
  begin
    Dec(Result.Right, MulDiv(GRIP_W, CurrentPPI, 96));
  end;
end;

procedure TCustomStatusBar.SetIdleText(const AValue: string);
begin
  if FIdleText = AValue then
  begin
    Exit;
  end;

  var LWasIdle := False;
  var LPanel := GetPanels.Find('message');
  if LPanel <> nil then
  begin
    LWasIdle := LPanel.Text = GetIdleText;
  end;

  FIdleText := AValue;

  { 지금 대기 문구를 보이고 있었으면 그 자리에서 바꿔 준다. }
  if LWasIdle and (LPanel <> nil) then
  begin
    LPanel.Text := GetIdleText;
  end;
end;

destructor TCustomStatusBar.Destroy;
begin
  { 주의: 가장 먼저 표식을 내린다 — 워커가 방금 예약한 표시 작업이 이 뒤에 실행되더라도
    PostAlive 가 걸러 준다.
    주의: <c>TThread.RemoveQueuedEvents(nil)</c> 은 <b>아무것도 지우지 않는다</b> — RTL 판정이
    <c>nil</c> 에서 항상 거짓이라 no-op 이다(1인자 판은 조건이 <c>AThread &lt;&gt; nil</c>,
    메서드 판은 <c>(nil, nil)</c> 로 넘어간다. Delphi 13 실측). 게다가 <c>Queue(nil, 익명)</c> 로
    넣은 항목은 지울 열쇠 자체가 없다. 그래서 부르지 않는다 — 실제 보호는 위의 생존 표식이다. }
  FAlive.Alive := False;

  { 주의: 가로챈 힌트를 되돌린다 — 이것이 남아 있으면 상태바가 사라진 뒤 Application 이
    해제된 객체의 메서드를 부른다(AV). }
  HookHints(False);

  { 로그 구독을 끊는다 — 새 항목이 더 들어오지 않게. }
  if FLogFollow then
  begin
    FLogFollow := False;
    TLog.Instance.Unsubscribe(HandleLogEntry);
  end;

  // 파괴 전 블링크 매니저에 등록된 패널을 해제한다 — 안 하면 500ms 블링크 틱이 이미 해제된
  // 패널을 접근해 AV. (inherited 가 FItems→패널을 해제하기 전에 수행)
  // finalization 이후(Vcl.WinForms 가 나중에 폼을 파괴하는 시점)에는 Instance 가 nil 이므로 가드
  if TBlinkManager.Instance <> nil then
  begin
    for var I := 0 to GetPanels.Count - 1 do
    begin
      var LPanel := GetPanels[I] as TStatusPanel;
      if TBlinkManager.Instance.IsRegistered(LPanel) then
      begin
        TBlinkManager.Instance.Unregister(LPanel);
      end;
    end;
  end;

  // 자동 숨김 타이머는 가장 먼저 멈춘다 — 도는 중에 상태바가 사라지면 콜백이 죽은 객체를 만진다.
  if Assigned(FMessageTimer) then
  begin
    FMessageTimer.Enabled := False;
  end;

  FreeAndNil(FMessageHistory);

  { 로그 구독은 위에서 끊었고(진행 중이던 전달이 끝난 뒤에 돌아온다), 넣어 둔 갱신은 생존 표식이 걸러 낸다. }
  FreeAndNil(FLogPending);
  FreeAndNil(FLogPendingLock);

  inherited;
end;

function TCustomStatusBar.CreateItems: TBarItems;
begin
  Result := TStatusPanels.Create(Self);
end;

function TCustomStatusBar.GetPanels: TStatusPanels;
begin
  // 베이스 FItems 는 CreateItems 가 TStatusPanels 를 생성하므로 안전한 다운캐스트
  Result := TStatusPanels(inherited Items);
end;

procedure TCustomStatusBar.SetPanels(const AValue: TStatusPanels);
begin
  // DFM 스트리밍 시 IDE가 세터를 통해 컬렉션을 복사합니다
  GetPanels.Assign(AValue);
end;

function TCustomStatusBar.ItemAutoWidth(const AItem: TBarItem): Boolean;
begin
  Result := (AItem is TStatusPanel) and TStatusPanel(AItem).AutoWidth;
end;

procedure TCustomStatusBar.LayoutPanels;
{ 좌/우 정렬 패널 + AutoWidth 잔여 채움 + 그립 예약을 반영해 각 패널 Bounds 를 계산.
  베이스 DoItemLayout 은 LeftPadding/그립/PanelAlign 을 모르므로 상태바가 자체 수행한다. }
var
  LPanels: TStatusPanels;
  LGripReserve: Integer;
  LAutoIdx: Integer;
  LFixedTotal: Integer;
  LAutoW: Integer;
  LLeftPad: Integer;
  LX: Integer;
  LRightX: Integer;

  { 패널 하나의 폭. 주의: <c>AutoSizeToText</c> 를 켠 패널만 글자를 재고, 나머지는
    <c>Width</c> 를 쓴다 — 상태줄 대부분은 폭이 고정인 짧은 칸이라 글자마다 들썩이면 산만하다.
    주의: 재는 캔버스가 없을 수도 있다(그리기 밖에서 부르는 경로가 여럿이다) — 그때는
    <c>Width</c> 로 물러난다. 다음 그리기에서 제 폭으로 잡힌다. }
  function PanelWidth(APanel: TStatusPanel): Integer;
  begin
    Result := MulDiv(APanel.Width, CurrentPPI, 96);

    if not APanel.AutoSizeToText then
    begin
      Exit;
    end;

    if not Assigned(D2D) then
    begin
      Exit;
    end;

    var LNeeded := APanel.TextWidthNeeded(D2D);
    var LFloor := MulDiv(APanel.MinWidth, CurrentPPI, 96);

    if LNeeded < LFloor then
    begin
      LNeeded := LFloor;
    end;

    Result := LNeeded;
  end;

begin
  LPanels := GetPanels;

  { 칸은 자리가 없다 — 눌림·툴팁이 감춰진 칸을 가리키지 않게 사각을 비운다. }
  if FSimplePanel then
  begin
    for var I := 0 to LPanels.Count - 1 do
    begin
      LPanels[I].Bounds := Rect(0, 0, 0, 0);
      if Assigned(LPanels[I].Control) then
      begin
        LPanels[I].Control.Visible := False;
      end;
    end;

    Exit;
  end;

  LLeftPad := MulDiv(FLeftPadding, CurrentPPI, 96);

  LGripReserve := 0;

  if FSizeGrip then
  begin
    LGripReserve := MulDiv(GRIP_W, CurrentPPI, 96);
  end;

  { AutoWidth 패널 검색 + 고정 너비 합산(DPI 스케일) }
  LAutoIdx := -1;
  LFixedTotal := 0;

  for var I := 0 to LPanels.Count - 1 do
  begin
    { 주의: 감춘 패널(Visible=False)은 자리를 차지하지 않는다 — 배치·그리기가 둘 다 이것을 봐야
      <c>SetPanelVisible(False)</c> 뒤에 칸이 남지 않는다. }
    if not LPanels[I].Visible then
    begin
      Continue;
    end;

    if LPanels[I].AutoWidth then
    begin
      LAutoIdx := I;
    end
    else
    begin
      Inc(LFixedTotal, PanelWidth(LPanels[I]));
    end;
  end;

  LAutoW := ClientWidth - LFixedTotal - LLeftPad - LGripReserve;

  { AutoWidth 패널의 MinWidth 를 바닥값으로 — 좁은 창에서 연결정보가 잘리지 않게 }
  if (LAutoIdx >= 0) and (LAutoW < MulDiv(LPanels[LAutoIdx].MinWidth, CurrentPPI, 96)) then
  begin
    LAutoW := MulDiv(LPanels[LAutoIdx].MinWidth, CurrentPPI, 96);
  end
  else
  if LAutoW < MulDiv(40, CurrentPPI, 96) then
  begin
    LAutoW := MulDiv(40, CurrentPPI, 96);
  end;

  { Left-aligned panels — LeftPadding 부터 }
  LX := LLeftPad;

  for var I := 0 to LPanels.Count - 1 do
  begin
    var LPanel := LPanels[I];

    if not LPanel.Visible then
    begin
      { 자리가 없다 — 옛 사각이 남아 눌림·UIA 가 엉뚱한 곳을 가리키지 않게 비운다. }
      LPanel.Bounds := Rect(0, 0, 0, 0);

      Continue;
    end;

    if LPanel.PanelAlign <> spaLeft then
    begin
      Continue;
    end;

    var LW: Integer;

    if I = LAutoIdx then
    begin
      LW := LAutoW;
    end
    else
    begin
      LW := PanelWidth(LPanel);
    end;

    LPanel.Bounds := Rect(LX, 1, LX + LW, ClientHeight);
    LX := LX + LW;
  end;

  { Right-aligned panels — 그립 폭만큼 안쪽에서 시작 }
  LRightX := ClientWidth - LGripReserve;

  for var I := LPanels.Count - 1 downto 0 do
  begin
    var LPanel := LPanels[I];

    if not LPanel.Visible then
    begin
      LPanel.Bounds := Rect(0, 0, 0, 0);

      Continue;
    end;

    if LPanel.PanelAlign <> spaRight then
    begin
      Continue;
    end;

    var LW: Integer;

    if I = LAutoIdx then
    begin
      LW := LAutoW;
    end
    else
    begin
      LW := PanelWidth(LPanel);
    end;

    Dec(LRightX, LW);
    LPanel.Bounds := Rect(LRightX, 1, LRightX + LW, ClientHeight);
  end;

  LayoutPanelControls;
end;

/// <summary>
///   <c>Control</c> 이 지정된 패널의 자식 컨트롤을 패널 영역에 배치한다.
///   주의: 패널 사각이 정해진 <b>뒤에</b> 불러야 한다 — 그래서 LayoutPanels 끝에 있다.
/// </summary>
procedure TCustomStatusBar.LayoutPanelControls;
begin
  var LPanels := GetPanels;
  var LPad := MulDiv(4, CurrentPPI, 96);

  for var I := 0 to LPanels.Count - 1 do
  begin
    var LPanel := LPanels[I];
    if not Assigned(LPanel.Control) then
    begin
      Continue;
    end;

    { 주의: 감춘 패널의 사각은 비어 있다 — 여기에 맞추면 폭이 음수가 되고, 컨트롤은 그것을 0 으로 고쳐 두므로 그릴 때마다
      크기가 바뀐 것이 되어 다시 그리기가 끝나지 않는다. }
    if not LPanel.Visible then
    begin
      LPanel.Control.Visible := False;
      Continue;
    end;

    var LRect := LPanel.Bounds;
    var LHeight := LPanel.Control.Height;

    // 컨트롤이 패널보다 크면 패널 높이에 맞춘다(넘치면 상태바 밖으로 삐져나온다).
    if LHeight > LRect.Height - LPad then
    begin
      LHeight := LRect.Height - LPad;
    end;

    if LHeight < 1 then
    begin
      LHeight := 1;
    end;

    LPanel.Control.SetBounds(LRect.Left + LPad, LRect.Top + (LRect.Height - LHeight) div 2,
      if LRect.Width > LPad * 2 then LRect.Width - LPad * 2 else 0, LHeight);
    LPanel.Control.Visible := True;
  end;
end;


procedure TCustomStatusBar.CreateWnd;
begin
  inherited;

  { 주의: 디자이너에서는 걸지 않는다 — IDE 의 힌트가 디자인 중인 폼의 상태바에 흘러든다.
    HookHints 는 두 번 불려도 안전하므로 핸들이 다시 만들어져도 문제없다. }
  if not (csDesigning in ComponentState) then
  begin
    HookHints(FAutoHint);
  end;

  RefreshKeyboardTimer;
end;

procedure TCustomStatusBar.DestroyWnd;
begin
  if HandleAllocated then
  begin
    KillTimer(Handle, TIMER_KEYBOARD);
  end;

  inherited;
end;

procedure TCustomStatusBar.SetColors(const AValue: TStatusBarColors);
begin
  FColors := AValue;
  Invalidate;
end;

procedure TCustomStatusBar.ApplyLanguage;
begin
  inherited;
  // 표준 베이스는 앱 패널 텍스트를 알지 못한다 — 하위 클래스가 override 하여 자체 패널을 지역화한다.
  Invalidate;
end;

procedure TCustomStatusBar.ColorApplied;
begin
  inherited;
  ThemeChanged;
end;

procedure TCustomStatusBar.StyleTextChanged;
begin
  inherited;
  if ComponentState * [csLoading, csDestroying] = [] then
  begin
    ThemeChanged;
  end;
end;

{ 앱이 Font.Color 를 바꿨을 때도 부른다. 글꼴에는 보이는 색을 되돌려 넣는다 — 라벨 크기 재기와 앱의 그리기가 읽는다 }
procedure TCustomStatusBar.UpdateTextColor;
begin
  if not ChosenTextColor(ssNormal, FColors.Text, 'bar') then
  begin
    ResolveStyleColor(ResolvedPartStyle('bar', ssNormal).Fg, Theme('statusbar.fg'), FColors.Text);
  end;

  { 앱이 정한 글자색을 테마의 것으로 덮지 않는다 }
  if not HasFontColor then
  begin
    GiveFontColor(FColors.Text);
  end;
end;

procedure TCustomStatusBar.FontApplied;
begin
  inherited;

  { 처음 색을 정한 뒤부터 }
  if FColorsKnown and not (csDestroying in ComponentState) then
  begin
    UpdateTextColor;
  end;
end;

procedure TCustomStatusBar.ThemeChanged;
begin
  { 상태바는 폼 최하단 고정 밴드 — 3~4파에서 세운 ::bar 부분(탭바/도구영역 배경)과
    같은 개념이라 재사용. 3파 Vcl.Grid.InitThemeColors 와 같은 관용구(폴백에 기존
    Theme 값을 그대로 남겨 회귀 0). }
  var LBar := ResolvedPartStyle('bar', ssNormal);
  ResolveStyleColor(LBar.Bg, Theme('statusbar.bg'), FColors.Background);
  { 앱이 정한 Color — ::bar 에 바탕을 준 CSS 보다 먼저다 }
  var LChosen: TColor;
  var LOwn := ResolvedStyle(ssNormal);
  if LOwn.BgOverChosen then
  begin
    { 상태바 자신의 Style 이 정한 바탕 }
    ResolveStyleColor(LOwn.Bg, Theme('statusbar.bg'), FColors.Background);
  end
  else
  if ChosenBackground(ssNormal, LChosen) and ChosenBackground(ssNormal, LChosen, 'bar') then
  begin
    FColors.Background := LChosen;
  end
  else
  if LOwn.BgAuthored and not LBar.BgAuthored then
  begin
    { 앱의 CSS 가 StatusBar 에만 바탕을 주었다 }
    ResolveStyleColor(LOwn.Bg, Theme('statusbar.bg'), FColors.Background);
  end;
  ResolveStyleColor(LBar.BorderColor, Theme('statusbar.border'), FColors.Border);
  ResolveStyleColor(ResolvedPartStyle('accessory', ssNormal).Fg, Theme('statusbar.fg.dim'), FColors.TextDim);
  ResolveStyleColor(ResolvedPartStyle('separator', ssNormal).BorderColor, Theme('statusbar.border'), FColors.Separator);
  ResolveStyleColor(ResolvedPartStyle('chip', ssSelected).Bg, Theme('bg'), FColors.ChipBg);
  ResolveStyleColor(ResolvedPartStyle('chip', ssSelected).BorderColor, Theme('border'), FColors.ChipBorder);
  ResolveStyleColor(ResolvedPartStyle('chip', ssNormal).Bg, Theme('tab.inactive'), FColors.TabChipBg);
  { 호버 — 활성 칩(ssHot)의 배경을 쓴다. 없으면 눌림 칩 색으로 떨어진다. }
  ResolveStyleColor(ResolvedPartStyle('chip', ssHover).Bg, Theme('tab.hover'), FColors.TabChipHot);
  UpdateTextColor;
  FColorsKnown := True;

  { 주의: spkZoom 이 담는 판은 <c>UseThemeColor</c> 를 꺼 두었으므로 테마를 스스로 따라가지
    못한다 — 여기서 손수 맞추지 않으면 다크↔라이트를 전환한 뒤에도 옛 배경이 남는다. }
  for var I := 0 to Panels.Count - 1 do
  begin
    Panels[I].SyncZoomHostColor;
  end;

  inherited;
end;

procedure TCustomStatusBar.DispatchClick(const AItem: TBarItem);
begin
  var LPanel := AItem as TStatusPanel;

  // OnClick 이 패널을 제거/해제할 수 있으므로 이후 쓸 Index 를 미리 캡처한다(UAF 방지)
  var LIndex := LPanel.Index;
  var LIsMessage := LPanel.Kind = spkMessage;

  { 주의: 처리기가 패널을 지울 수 있으므로 토글할 키를 먼저 꺼내 둔다. }
  var LToggleKey := LPanel.FToggleKey;
  var LToggleExtended := LPanel.FToggleKeyExtended;
  LPanel.InvokeClick;

  if LToggleKey <> 0 then
  begin
    if LToggleExtended then
    begin
      keybd_event(LToggleKey, 0, KEYEVENTF_EXTENDEDKEY, 0);
      keybd_event(LToggleKey, 0, KEYEVENTF_EXTENDEDKEY or KEYEVENTF_KEYUP, 0);
    end
    else
    begin
      keybd_event(LToggleKey, 0, 0, 0);
      keybd_event(LToggleKey, 0, KEYEVENTF_KEYUP, 0);
    end;
  end;

  // 메시지 패널 클릭 = "무슨 메시지가 있었나 보여 줘" — 로그 뷰어를 여는 자리.
  if LIsMessage then
  begin
    DoMessageClick;
  end;

  if Assigned(FOnPanelClick) then
  begin
    FOnPanelClick(Self, LIndex);
  end;
end;

procedure TCustomStatusBar.MouseDown(Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
begin
  { 사이즈 그립 → 부모 폼 리사이즈. 베이스 MouseDown 의 press 처리보다 우선 가로챈다. }
  if (Button = mbLeft) and IsInGripArea(X, Y) then
  begin
    var LForm := GetParentForm(Self);

    if (LForm <> nil) and (LForm.WindowState = wsNormal) then
    begin
      ReleaseCapture;
      SendMessage(LForm.Handle, WM_SYSCOMMAND, SC_SIZE or 8{WMSZ_BOTTOMRIGHT}, 0);
      Exit;
    end;
  end;

  { 베이스: 좌클릭 시 press 상태 갱신 → MouseUp 에서 DispatchClick(OnClick + OnPanelClick) }
  inherited;

  { 우클릭 — 패널 OnRightClick (베이스는 좌클릭만 처리하므로 여기서 보강) }
  if Button = mbRight then
  begin
    var LItem := FindItemAt(X, Y);

    if LItem is TStatusPanel then
    begin
      var LEvent := TStatusPanel(LItem).OnRightClick;
      if Assigned(LEvent) then
      begin
        LEvent(LItem);
      end;
    end;
  end;
end;

procedure TCustomStatusBar.DblClick;
begin
  inherited;

  var LPt := DblClickPos;
  var LItem := FindItemAt(LPt.X, LPt.Y);

  if LItem is TStatusPanel then
  begin
    var LPanel := TStatusPanel(LItem);
    var LIndex := LPanel.Index;
    var LEvent := LPanel.OnDblClick;

    if Assigned(LEvent) then
    begin
      LEvent(LPanel);
    end;

    if Assigned(FOnPanelDblClick) then
    begin
      FOnPanelDblClick(Self, LIndex);
    end;
  end;
end;

procedure TCustomStatusBar.DoPaintD2D(ACanvas: TD2DCanvas);
var
  LPanels: TStatusPanels;
begin
  { 런타임에 프리셋/스타일시트를 다시 불러오면(LoadFromText·ApplyPreset) 앱 시트 세대가
    올라간다. FColors 는 지금까지 Create/ThemeChanged 에서만 다시 채워져, 테마(다크/라이트)
    전환에는 반응해도 시트 재로드에는 반응하지 않았다 — Vcl.Grid.InitThemeColors 와 같은
    구멍. StyleCacheStampChanged 는 ResolvedStyle 캐시가 이미 매번 비교하는 판정(테마
    세대·시트 세대·폼 스코프·StyleClass)을 그대로 재사용하므로 새 비교 로직을 만들지 않는다. }
  if StyleCacheStampChanged then
  begin
    ThemeChanged;
  end;


  { 상태바 배경 + 상단 보더 (베이스 'tab.bar' Paint 는 호출하지 않는다) }
  D2D.FillRect(ClientRect, FColors.Background);
  D2D.DrawHLine(0, ClientWidth, 0, FColors.Border);

  { 레이아웃 — LeftPadding/그립/AutoWidth/PanelAlign 반영해 각 패널 Bounds 계산 }
  LayoutPanels;

  LPanels := GetPanels;

  if FSimplePanel then
  begin
    D2D.DrawTextRect(SimpleTextRect, ShownSimpleText, taLeftJustify, FColors.Text);
  end;

  { 보이는 마지막 패널 }
  var LastVisiblePanel := -1;
  for var I := 0 to LPanels.Count - 1 do
    if LPanels[I].Visible then
      LastVisiblePanel := I;

  { Left-aligned panels + 구분선 }
  for var I := 0 to LPanels.Count - 1 do
  begin
    var LPanel := LPanels[I];

    if FSimplePanel or not LPanel.Visible or (LPanel.PanelAlign <> spaLeft) then
    begin
      Continue;
    end;

    LPanel.PaintTo(D2D);

    { 구분선 — 패널 우측 경계. 마지막 패널의 오른쪽에는 그리지 않는다(뒤에 이어지는 것이 없다). }
    if LPanel.DrawsSeparator and (LPanel.Bounds.Right < ClientWidth) and (I < LastVisiblePanel) then
    begin
      D2D.DrawVLine(LPanel.Bounds.Right, MulDiv(4, CurrentPPI, 96), ClientHeight - MulDiv(4, CurrentPPI, 96), FColors.Separator, 0.5);
    end;
  end;

  { Right-aligned panels + 구분선 }
  for var I := LPanels.Count - 1 downto 0 do
  begin
    var LPanel := LPanels[I];

    if FSimplePanel or not LPanel.Visible or (LPanel.PanelAlign <> spaRight) then
    begin
      Continue;
    end;

    LPanel.PaintTo(D2D);

    { 구분선 — 패널 좌측 경계 }
    if LPanel.DrawsSeparator and (LPanel.Bounds.Left > 0) then
    begin
      D2D.DrawVLine(LPanel.Bounds.Left, MulDiv(4, CurrentPPI, 96), ClientHeight - MulDiv(4, CurrentPPI, 96), FColors.Separator, 0.5);
    end;
  end;

  { 사이즈 그립 — 오른쪽 하단 삼각형 점 패턴 }
  if FSizeGrip then
  begin
    var LGripColor := FColors.TextDim;
    var LR := ClientWidth - MulDiv(2, CurrentPPI, 96);
    var LB := ClientHeight - MulDiv(2, CurrentPPI, 96);
    var LD := MulDiv(4, CurrentPPI, 96); { 점 간격 }
    var LDot := MulDiv(1, CurrentPPI, 96);

    if LDot < 1 then
    begin
      LDot := 1;
    end;

    { 3행: 1점, 2점, 3점 (오른쪽 하단에서 좌상으로) }
    for var Row := 0 to 2 do
    begin
      for var Col := 0 to Row do
      begin
        var LDotX := LR - (Row - Col) * LD;
        var LDotY := LB - Col * LD;
        D2D.FillRect(Rect(LDotX - LDot, LDotY - LDot, LDotX + LDot, LDotY + LDot), LGripColor);
      end;
    end;
  end;
end;

function TCustomStatusBar.IsInGripArea(AX, AY: Integer): Boolean;
begin
  var LHit := MulDiv(GRIP_HIT, CurrentPPI, 96);
  Result := FSizeGrip and (AX >= ClientWidth - LHit) and (AY >= ClientHeight - LHit);
end;

procedure TCustomStatusBar.WMSetCursor(var AMsg: TWMSetCursor);
begin
  if FSizeGrip then
  begin
    var LPt := ScreenToClient(Mouse.CursorPos);

    if IsInGripArea(LPt.X, LPt.Y) then
    begin
      Winapi.Windows.SetCursor(LoadCursor(0, IDC_SIZENWSE));
      AMsg.Result := 1;
      Exit;
    end;
  end;

  inherited;
end;

procedure TCustomStatusBar.CMHintShow(var AMsg: TCMHintShow);
begin
  var LItem := FindItemAt(AMsg.HintInfo.CursorPos.X, AMsg.HintInfo.CursorPos.Y);

  var LHint := '';
  if Assigned(LItem) then
  begin
    { 주의: '짧은|긴' 가운데 <b>짧은 쪽</b>이 툴팁이다 — 긴 쪽은 메시지 칸에 가는 글이다(AutoHint). }
    LHint := GetShortHint(LItem.Hint);
  end;

  if LHint = '' then
  begin
    inherited;

    Exit;
  end;

  AnswerPartHint(AMsg, LHint, LItem.Bounds);
end;

procedure TCustomStatusBar.DoMessageClick;
begin
  if Assigned(FOnMessageClick) then
  begin
    FOnMessageClick(Self);
  end;
end;

procedure TCustomStatusBar.SetLeftPadding(AValue: Integer);
begin
  if FLeftPadding <> AValue then
  begin
    FLeftPadding := AValue;
    Invalidate;
  end;
end;

procedure TCustomStatusBar.SetSizeGrip(AValue: Boolean);
begin
  if FSizeGrip <> AValue then
  begin
    FSizeGrip := AValue;
    Invalidate;
  end;
end;

procedure TCustomStatusBar.SetKeyboardState(AValue: Boolean);
begin
  if FKeyboardState = AValue then
  begin
    Exit;
  end;

  FKeyboardState := AValue;

  if AValue then
  begin
    var LCaps := GetPanels.Add('caps');
    LCaps.PanelAlign := spaRight;
    LCaps.Kind := spkCapsLock;

    var LNum := GetPanels.Add('num');
    LNum.PanelAlign := spaRight;
    LNum.Kind := spkNumLock;

    var LScrl := GetPanels.Add('scrl');
    LScrl.PanelAlign := spaRight;
    LScrl.Kind := spkScrollLock;

    var LIns := GetPanels.Add('ins');
    LIns.PanelAlign := spaRight;
    LIns.Kind := spkInsert;
  end
  else
  begin
    RemovePanel('caps');
    RemovePanel('num');
    RemovePanel('scrl');
    RemovePanel('ins');
  end;

  RefreshKeyboardTimer;
  LayoutPanels;
  Invalidate;
end;

{ 키보드 상태 종류(Kind)로 지정된 패널들을 훑어 상태를 갱신한다.
  이름이 아닌 Kind 로 판별하므로 소비자가 임의 이름으로 추가한 패널도 자동 처리된다. }
procedure TCustomStatusBar.UpdateKeyboardState;
begin
  var LPanels := GetPanels;
  for var I := 0 to LPanels.Count - 1 do
  begin
    var LPanel := LPanels[I];
    case LPanel.Kind of
      spkCapsLock:
      begin
        LPanel.Dimmed := GetKeyState(VK_CAPITAL) and 1 = 0;
      end;
      spkNumLock:
      begin
        LPanel.Dimmed := GetKeyState(VK_NUMLOCK) and 1 = 0;
      end;
      spkScrollLock:
      begin
        LPanel.Dimmed := GetKeyState(VK_SCROLL) and 1 = 0;
      end;
      spkInsert:
      begin
        if GetKeyState(VK_INSERT) and 1 <> 0 then
        begin
          LPanel.Text := 'OVR';
        end
        else
        begin
          LPanel.Text := 'INS';
        end;
      end;
    end;
  end;
end;

{ 키보드 상태 종류 패널이 하나라도 있는지 검사. }
function TCustomStatusBar.HasKeyboardPanel: Boolean;
begin
  Result := False;
  var LPanels := GetPanels;
  for var I := 0 to LPanels.Count - 1 do
  begin
    if LPanels[I].Kind in [spkCapsLock, spkNumLock, spkScrollLock, spkInsert] then
    begin
      Result := True;
      Exit;
    end;
  end;
end;

{ 키보드 상태 패널 유무에 따라 갱신 타이머를 켜거나 끈다. }
procedure TCustomStatusBar.RefreshKeyboardTimer;
begin
  if not HandleAllocated then
  begin
    Exit;
  end;

  if HasKeyboardPanel then
  begin
    SetTimer(Handle, TIMER_KEYBOARD, 500, nil);
    UpdateKeyboardState;
  end
  else
  begin
    KillTimer(Handle, TIMER_KEYBOARD);
  end;
end;

procedure TCustomStatusBar.WMTimer(var AMsg: TWMTimer);
begin
  if AMsg.TimerID = TIMER_KEYBOARD then
  begin
    UpdateKeyboardState;
  end
  else
  begin
    inherited;
  end;
end;

{ ---- IStatusService ---- }

{ 이름으로 패널을 찾거나(없으면) 생성한다 — 범용 SetPanel/SetMessage 의 공통 헬퍼. }
function TCustomStatusBar.EnsurePanel(const AName: string): TStatusPanel;
begin
  Result := GetPanels.Find(AName);
  if Result = nil then
  begin
    Result := GetPanels.Add(AName);
  end;
end;

procedure TCustomStatusBar.SetPanel(const AName, AText: string);
begin
  // 커서 위치·진행 상황처럼 같은 글자를 자주 다시 넣는 호출자가 많다 — 그때마다 다시 그리면
  // 바 전체 페인트(수 ms)를 헛되이 치른다.
  var LPanel := EnsurePanel(AName);
  if LPanel.Text = AText then
  begin
    Exit;
  end;

  LPanel.Text := AText;
  Invalidate;
end;

procedure TCustomStatusBar.SetPanelColor(const AName: string; AColor: TColor);
begin
  var LPanel := GetPanels.Find(AName);
  if LPanel <> nil then
  begin
    LPanel.FontColor := AColor;
    Invalidate;
  end;
end;

procedure TCustomStatusBar.SetPanelVisible(const AName: string; AVisible: Boolean);
begin
  var LPanel := GetPanels.Find(AName);
  if LPanel <> nil then
  begin
    LPanel.Visible := AVisible;
    LayoutPanels;
    Invalidate;
  end;
end;

procedure TCustomStatusBar.RemovePanel(const AName: string);
begin
  var LPanel := GetPanels.Find(AName);
  if LPanel <> nil then
  begin
    StopBlink(AName);
    LPanel.Free;
    LayoutPanels;
    Invalidate;
  end;
end;

procedure TCustomStatusBar.StartBlink(const AName: string; AColor: TColor; const AText: string);
begin
  var LPanel := EnsurePanel(AName);
  if AText <> '' then
  begin
    LPanel.Text := AText;
  end;

  if AColor <> clNone then
  begin
    LPanel.FontColor := AColor;
  end;

  // finalization 이후에는 Instance 가 nil 일 수 있으므로 가드
  if TBlinkManager.Instance <> nil then
  begin
    TBlinkManager.Instance.Register(LPanel);
  end;

  Invalidate;
end;

procedure TCustomStatusBar.StopBlink(const AName: string);
begin
  var LPanel := GetPanels.Find(AName);
  if LPanel = nil then
  begin
    Exit;
  end;

  // finalization 이후에는 Instance 가 nil 일 수 있으므로 가드
  if (TBlinkManager.Instance <> nil) and TBlinkManager.Instance.IsRegistered(LPanel) then
  begin
    TBlinkManager.Instance.Unregister(LPanel);
  end;

  Invalidate;
end;

procedure TCustomStatusBar.SetMessage(const AText: string; AForceFlush: Boolean);
begin
  var LPanel := FindMessagePanel;

  if LPanel = nil then
  begin
    Exit;
  end;

  LPanel.Text := AText;

  if AForceFlush then
  begin
    // 주의: Application.ProcessMessages 를 쓰지 않는다. 재진입으로 예측 불가 버그를 부르는데,
    //   여기서 필요한 것은 "지금 화면에 반영"뿐이다. Repaint 가 그 일을 정확히 한다
    //   (Invalidate + 즉시 WM_PAINT 처리, 다른 메시지는 건드리지 않음).
    Repaint;
  end
  else
  begin
    Invalidate;
  end;
end;

function TCustomStatusBar.FindMessagePanel: TStatusPanel;
begin
  var LPanels := GetPanels;

  // Kind 가 우선이다. 이름 규약('message')은 다국어·리팩터링에 약해 조용히 무동작이 되기 쉽다.
  // 이름 폴백은 호환을 위해 둔다.
  for var I := 0 to LPanels.Count - 1 do
  begin
    if LPanels[I].Kind = spkMessage then
    begin
      Exit(LPanels[I]);
    end;
  end;

  Result := LPanels.Find('message');
end;

function TCustomStatusBar.GetMessageCount: Integer;
begin
  if not Assigned(FMessageHistory) then
  begin
    Exit(0);
  end;

  Result := FMessageHistory.Count;
end;

procedure TCustomStatusBar.SetMessageHistoryMax(AValue: Integer);
begin
  var LValue := AValue;
  if LValue < 1 then
  begin
    LValue := 1;
  end;

  if FMessageHistoryMax = LValue then
  begin
    Exit;
  end;

  FMessageHistoryMax := LValue;

  if Assigned(FMessageHistory) then
  begin
    while FMessageHistory.Count > FMessageHistoryMax do
    begin
      FMessageHistory.Delete(FMessageHistory.Count - 1);
    end;
  end;
end;

function TCustomStatusBar.MessageHistory: TArray<TStatusMessage>;
begin
  if not Assigned(FMessageHistory) then
  begin
    Exit(nil);
  end;

  Result := FMessageHistory.ToArray;
end;

procedure TCustomStatusBar.ClearMessageHistory;
begin
  if Assigned(FMessageHistory) then
  begin
    FMessageHistory.Clear;
  end;
end;

procedure TCustomStatusBar.DoMessageTimer(ASender: TObject);
begin
  FMessageTimer.Enabled := False;
  ClearMessage(False);
end;

/// <summary>메시지 성격에 대응하는 테마 색을 돌려준다. 정보는 기본 글자색을 쓴다.</summary>
function MessageKindColor(AKind: TStatusMessageKind): TColor;
begin
  case AKind of
    smkSuccess:
      Result := Theme('status.success');
    smkWarning:
      Result := Theme('status.warning');
    smkError:
      Result := Theme('status.danger');
  else
    // 정보 메시지는 색을 입히지 않는다 — 매번 강조하면 경고·오류가 묻힌다.
    Result := clNone;
  end;
end;

procedure TCustomStatusBar.ShowMessage(const AText: string; AKind: TStatusMessageKind;
  AAutoHideMs: Integer; ABlink: Boolean);
const
  { 성격별 아이콘 — 전역 SVG 레지스트리 이름. 메뉴/힌트가 쓰는 것과 같은 세트다. }
  MSG_ICONS: array[TStatusMessageKind] of string = (
    'msg-info', 'check', 'msg-warning', 'msg-error');
begin
  { 1) 히스토리 — 패널이 없어도 반드시 남긴다. }
  if Assigned(FMessageHistory) then
  begin
    var LEntry := Default(TStatusMessage);
    LEntry.Time := Now;
    LEntry.Kind := AKind;
    LEntry.Text := AText;

    FMessageHistory.Insert(0, LEntry);   // 최근이 앞

    while FMessageHistory.Count > FMessageHistoryMax do
    begin
      FMessageHistory.Delete(FMessageHistory.Count - 1);
    end;
  end;

  { 2) 공통 로거 연동 — 성격에 맞는 레벨로. }
  if FLogMessages then
  begin
    case AKind of
      smkWarning:
        TLog.Instance.Warn(AText, 'Status');
      smkError:
        TLog.Instance.Error(AText, 'Status');
    else
      TLog.Instance.Info(AText, 'Status');
    end;
  end;

  { 3) 화면 표시. }
  var LPanel := FindMessagePanel;
  if LPanel <> nil then
  begin
    FHintShowing := False;
    LPanel.IconName := MSG_ICONS[AKind];
    LPanel.FontColor := MessageKindColor(AKind);
    LPanel.Text := AText;

    { 주의: <b>깜빡임은 <c>StartBlink</c> 를 거치지 않는다</b> — 그쪽은 <b>이름</b>으로 패널을
      찾고 없으면 <c>EnsurePanel</c> 로 <b>만들어 버린다</b>. 메시지 패널은 이름이 아니라
      <c>Kind = spkMessage</c> 로 찾은 것이라(이름이 'message' 가 아닐 수 있다) 그 길로 가면
      엉뚱한 패널이 하나 더 생긴다. 찾아 둔 패널을 그대로 등록한다.
      주의: <b>다음 메시지에서 반드시 꺼야 한다</b> — 오류 뒤에 온 안내가 깜빡인 채 남으면
      「무엇이 잘못됐다」는 신호가 거짓이 된다. 그래서 끄는 쪽도 여기서 함께 한다. }
    if TBlinkManager.Instance <> nil then
    begin
      if ABlink then
      begin
        TBlinkManager.Instance.Register(LPanel);
      end
      else
      begin
        TBlinkManager.Instance.Unregister(LPanel);
      end;
    end;

    Invalidate;
  end;

  { 4) 자동 숨김. }
  if AAutoHideMs > 0 then
  begin
    if not Assigned(FMessageTimer) then
    begin
      FMessageTimer := TTimer.Create(Self);
      FMessageTimer.OnTimer := DoMessageTimer;
    end;

    FMessageTimer.Enabled := False;   // 재무장 — 연속 메시지가 앞선 타이머를 갱신한다
    FMessageTimer.Interval := AAutoHideMs;
    FMessageTimer.Enabled := True;
  end
  else
  if Assigned(FMessageTimer) then
  begin
    // 유지형 메시지가 오면 이전 자동 숨김을 취소한다 — 안 그러면 남아 있던 타이머가
    // 방금 띄운 메시지를 지운다.
    FMessageTimer.Enabled := False;
  end;
end;

procedure TCustomStatusBar.ClearMessage(AForceFlush: Boolean);
begin
  { 주의: <c>ShowMessage</c> 와 <b>같은 길로</b> 찾는다 — 그쪽은 <c>Kind = spkMessage</c> 로 찾고
    이름은 폴백일 뿐이라, 여기서 이름만 보면 <b>채운 칸과 지우는 칸이 갈린다</b>(이름이
    'message' 가 아닌 메시지 패널을 둔 앱에서 메시지가 영영 안 지워진다). }
  var LPanel := FindMessagePanel;

  if LPanel = nil then
  begin
    Exit;
  end;

  { 주의: <b>아이콘과 색도 함께 지운다.</b> 글자만 지우면 성공 메시지가 사라진 뒤에도
    <b>체크 표시가 남아</b> 대기 문구와 겹쳐 「✓ 준비...」처럼 아무것도 성공하지 않은
    상태에 성공 표식이 붙는다.
    표식은 메시지의 일부이지 패널의 것이 아니다 — 메시지가 가면 함께 가야 한다. }
  LPanel.Text := '';
  LPanel.IconName := '';
  LPanel.FontColor := clNone;

  { 주의: 깜빡임도 함께 멎는다 — 글자가 사라진 자리에서 빈 칸이 깜빡이면 고장으로 읽힌다. }
  if TBlinkManager.Instance <> nil then
  begin
    TBlinkManager.Instance.Unregister(LPanel);
  end;

  Invalidate;

  { 주의: 메시지를 펌프하지 않는다. 이벤트 처리기 안에서 불리면 그 자리에서 클릭·타이머·미뤄 둔 해제가 처리되어
    호출 스택 위의 컨트롤이 해제될 수 있다. 곧바로 다시 그리는 것으로 충분하다(SetMessage 와 같다). }
  if AForceFlush then
  begin
    Repaint;
  end;
end;




{$ENDREGION}

{$REGION 'TStatusBar UIA'}
function TCustomStatusBar.UIARole: TUIARole;
begin
  Result := urStatusBar;
end;

function TCustomStatusBar.UIAName: string;
begin
  Result := Hint;
  if Result = '' then
  begin
    Result := Name;
  end;
end;

function TCustomStatusBar.UIAValue: string;
begin
  // 상태표시줄 자체는 단일 Value 를 갖지 않는다.
  Result := '';
end;

function TCustomStatusBar.UIAPatterns: TUIAPatterns;
begin
  // 패널은 텍스트 표시만 — 상호작용 패턴 없음.
  Result := [];
end;

function TCustomStatusBar.UIAEnabled: Boolean;
begin
  Result := Enabled;
end;

procedure TCustomStatusBar.UIAInvoke;
begin
  // 상태표시줄 루트는 Invoke 대상 아님(no-op).
end;

function TCustomStatusBar.UIAToggleState: TUIAToggle;
begin
  Result := utOff;
end;

procedure TCustomStatusBar.UIAToggle;
begin
  // no-op.
end;

function TCustomStatusBar.UIAReadOnly: Boolean;
begin
  Result := True;
end;

procedure TCustomStatusBar.UIASetValue(const AValue: string);
begin
  // no-op.
end;

function TCustomStatusBar.UIAElements: TUIAElements;
var
  LList: TList<TUIAElement>;
  LPanels: TStatusPanels;
begin
  // 프로바이더가 메인 스레드에서 호출한다(VCL 접근 안전). 각 패널을 urText 항목으로 값복사 스냅샷 반환.
  Result := nil;
  LPanels := GetPanels;

  if FSimplePanel then
  begin
    var LArea := SimpleTextRect;
    var LText := Default(TUIAElement);
    LText.Role := urText;
    LText.Name := ShownSimpleText;
    LText.Bounds := Rect(ClientToScreen(LArea.TopLeft), ClientToScreen(LArea.BottomRight));
    LText.Row := -1;
    LText.Col := -1;
    LText.Enabled := True;
    LText.Level := -1;
    LText.ParentId := -1;
    Exit([LText]);
  end;

  if LPanels.Count = 0 then
  begin
    Exit;
  end;

  // 최신 패널 Bounds 확보(Paint 전 호출 대비) — Bounds 만 재계산하는 부작용 없는 헬퍼.
  LayoutPanels;

  LList := TList<TUIAElement>.Create;
  try
    for var I := 0 to LPanels.Count - 1 do
    begin
      var LPanel := LPanels[I];
      if not LPanel.Visible then
      begin
        Continue;
      end;

      var LTopLeft := ClientToScreen(LPanel.Bounds.TopLeft);
      var LBotRight := ClientToScreen(LPanel.Bounds.BottomRight);

      var LElement := Default(TUIAElement);
      LElement.Id := I;
      LElement.Role := urText;
      LElement.Name := LPanel.Text;
      LElement.Value := '';
      LElement.Bounds := TRect.Create(LTopLeft.X, LTopLeft.Y, LBotRight.X, LBotRight.Y);

      // 클릭에 반응하는 패널은 Invoke 를 광고한다 — 그래야 보조 기술이 "누를 수 있는 것"으로
      // 알리고 실제로 누를 수 있다. 반응이 없는 패널까지 광고하면 죽은 패턴이 된다.
      LElement.Patterns := [];
      if LPanel.HasClickHandler or (LPanel.Kind = spkMessage) or Assigned(FOnPanelClick) then
      begin
        LElement.Patterns := [upInvoke];
      end;

      LElement.Row := -1;
      LElement.Col := -1;
      LElement.Selected := False;
      LElement.Enabled := True;
      LElement.Level := -1;
      LElement.ParentId := -1;

      LList.Add(LElement);
    end;

    Result := LList.ToArray;
  finally
    LList.Free;
  end;
end;

procedure TCustomStatusBar.UIAElementInvoke(const AId: Integer);
begin
  // 마우스 클릭과 <b>같은 경로</b>로 보낸다 — 패널 OnClick·OnPanelClick·OnMessageClick 이
  // 모두 DispatchClick 에서 발생하므로, 따로 부르면 어느 하나가 빠진다.
  var LPanels := GetPanels;
  if FSimplePanel or (AId < 0) or (AId >= LPanels.Count) then
  begin
    Exit;
  end;

  DispatchClick(LPanels[AId]);
end;

procedure TCustomStatusBar.UIAElementSelect(const AId: Integer);
begin
  // 패널은 선택 개념 없음(no-op).
end;

procedure TCustomStatusBar.UIAElementExpand(const AId: Integer; AExpand: Boolean);
begin
  // no-op.
end;

function TCustomStatusBar.UIASelected: Boolean;
begin
  // 상태표시줄 루트는 선택 항목형 컨트롤 아님.
  Result := False;
end;

procedure TCustomStatusBar.UIASelectSelf;
begin
  // no-op.
end;

procedure TCustomStatusBar.UIAElementToggle(const AId: Integer);
begin
  // no-op.
end;

function TCustomStatusBar.UIARange: TUIARange;
begin
  // RangeValue 패턴 미지원 — 기본값 반환.
  Result := Default(TUIARange);
end;

procedure TCustomStatusBar.UIARangeSetValue(const AValue: Double);
begin
  // RangeValue 패턴 미지원 — 무동작.
end;

function TCustomStatusBar.UIAExpanded: Boolean;
begin
  // ExpandCollapse 패턴 미지원.
  Result := False;
end;

procedure TCustomStatusBar.UIAExpandSelf(const AExpand: Boolean);
begin
  // no-op.
end;
{$ENDREGION}

{$REGION 'TStatusPanel (Action)'}
function TStatusPanel.GetAction: TBasicAction;
begin
  Result := ItemGetAction(FActionLink);
end;

procedure TStatusPanel.SetAction(AValue: TBasicAction);
begin
  SetItemAction(FActionLink, Self, AValue, ActionChanged, ActionShownOn);
end;

{ 유휴 갱신이 묻는 자리 — 보이지 않으면 nil }
function TStatusPanel.ActionShownOn: TControl;
begin
  var LBar := GetBar;
  Result := if Assigned(LBar) and not LBar.SimplePanel then LBar else nil;
end;

procedure TStatusPanel.ActionChanged;
begin
  if FActionLink = nil then
  begin
    Exit;
  end;

  { 주의: 액션이 아니라 링크에서 읽는다. 바뀐 값만 옮긴다 — 항목이 따로 정한 캡션이 액션이 꺼질 때 되돌아가지 않게. }
  var LAct := FActionLink;
  if (icCaption in LAct.Changes) and (LAct.Caption <> '') then
  begin
    Text := LAct.Caption;
  end;
end;

procedure TStatusPanel.InvokeClick;
begin
  DispatchItemClick(FActionLink, Self, FOnClick);
end;
{$ENDREGION}

var
  StatusBarResStrings: array[0..1] of TResStringItem;

initialization
  StatusBarResStrings[0].Res := @SStatusBarZoomResetToFormat; StatusBarResStrings[0].Name := 'SStatusBarZoomResetToFormat';
  StatusBarResStrings[1].Res := @SStatusBarZoomResetTo100; StatusBarResStrings[1].Name := 'SStatusBarZoomResetTo100';
  RegisterLangStrings('Vcl.StatusBar', StatusBarResStrings);
  { 폼 파일에서 클래스 이름으로 찾도록(GetClass) 등록한다 - Vcl.Labels 의 주석 참고. }
  RegisterClasses([TStatusBar]);

finalization
  FreeAndNil(GHintBars);
  FreeAndNil(GHintRouter);
  UnregisterLangStrings(StatusBarResStrings);

end.
