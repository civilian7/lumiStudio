/// <summary>
///   Reusable button components: flat button, icon button, drop-down button, toggle button, badge.
/// </summary>
unit Vcl.Buttons;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.Math,
  System.Types,
  System.UITypes,
  Winapi.Windows,
  Winapi.Messages,
  Vcl.Base.Controls,   { First: so that the TControl and TWinControl here do not hide those of the later units }
  Vcl.Base.Forms,      { Before the other form units, for the same reason }
  Vcl.ActnList,     { TCustomAction: overriding ActionChange }
  Vcl.WinControls,
  Vcl.Graphics,
  Vcl.WinForms,
  Vcl.AnimTypes,      { LerpSingle: mixes the overlay strength in a state transition }
  Vcl.Controls,
  Vcl.Direct2D,
  Vcl.Bar,
  Vcl.Style,
  Vcl.Svg,
  Vcl.Timers,
  Vcl.ImgList,
  Vcl.ButtonTypes,
  Vcl.CommandManager,
  Vcl.UIAProvider;
{$ENDREGION}

type
  /// <summary>
  ///   Delphi <c>Vcl.Buttons.TButtonState</c>: ported code uses it by name. The platform's buttons do not use this
  ///   value (pressed and disabled are read from the control's state).
  /// </summary>
  TButtonState = (bsUp, bsDisabled, bsDown, bsExclusive);
  /// <summary>Delphi <c>Vcl.Buttons.TNumGlyphs</c>: the number of pictures laid side by side in <c>Glyph</c>.</summary>
  TNumGlyphs = 1..4;

const
  /// <summary>Default time (seconds) to wait for a second press: <c>TButton.ConfirmSeconds</c>.</summary>
  CONFIRM_SECONDS_DEFAULT = 10;
  /// <summary>Default of <c>TSpeedButton.Spacing</c> (the same as Delphi).</summary>
  SPEED_SPACING_DEFAULT = 4;

type
  /// <summary>Common base of focusless flat buttons (based on TCustomControl, has an HWND).
  ///   Provides state (Hot/Pressed), mouse and click dispatch. Descendants render with Paint.
  ///   <para>Why it has an HWND: a graphic control (no HWND) cannot receive WM_GETOBJECT, so it did not appear in
  ///   the UI Automation tree at all. It was made windowed and implements <see cref="IAccessibleControl"/> to be
  ///   exposed as a button (urButton + Invoke pattern). TabStop stays False by default, so clicking does not steal
  ///   focus (the focusless behavior is kept).</para></summary>
  TFlatButton = class(TCustomControl, IAccessibleControl)
  public
    /// <summary>False: it is something to press, so Enter field navigation passes over it.</summary>
    function TakesEntry: Boolean; override;
  private
    FFinishesEdit: Boolean;
    FHot: Boolean;
    { Images of the action list. A button with no Images of its own draws with it }
    FActionImages: TImageList;
    FImageIndex: Integer;
    FImages: TImageList;
    FPressed: Boolean;

    FOnClick: TNotifyEvent;

    procedure ActionPictureChanged(ASender: TObject);
    procedure CMMouseEnter(var AMsg: TMessage); message CM_MOUSEENTER;
    procedure CMMouseLeave(var AMsg: TMessage); message CM_MOUSELEAVE;
    procedure FollowActionImages(AImages: TImageList);
    procedure ImagesChanged(ASender: TObject);
    function  IsImageIndexStored: Boolean;
    /// <summary>Whether the picture is the action list's: when it has no Images of its own and no picture of its own is
/// set.</summary>
    function  PictureOfAction: Boolean;
    procedure SetImageIndex(AValue: Integer);
    procedure SetImages(AValue: TImageList);
  protected
    /// <summary>Moves the action's <c>ImageIndex</c>. If the button set its own index, later action changes are not
/// followed (the same as Delphi).</summary>
    procedure ActionChange(Sender: TObject; CheckDefaults: Boolean); override;
    /// <summary>Whether it may draw with the action list's <c>Images</c> when it has no <c>Images</c> of its own. A
/// descendant that set its own picture gives False.</summary>
    function  AcceptsActionPicture: Boolean; virtual;
    /// <summary>Whether this button uses the action list's <c>Images</c>. Toolbar buttons use only the bar's list (the
/// same as Delphi).</summary>
    function  TakesActionImages: Boolean; virtual;
    /// <summary>Reads the action list's current Images again.</summary>
    procedure ActionImagesChanged;
    /// <summary>Whether its own icon name did not come from the action.</summary>
    function  IsOwnIconName(const AIconName: string): Boolean;
    /// <summary>Button caption used as a UIA Name candidate. Descendants with a caption override it (default empty
/// string).</summary>
    function  ButtonCaption: string; virtual;
    function  ButtonState: TControlStyleState;
    function  GetActionLinkClass: TControlActionLinkClass; override;
    procedure DoClick; virtual;
    { If pressed without taking focus, first turns the field being typed into a value
  (Vcl.Base.Controls.FinishEditBefore). False: it cannot become a value, so do not run }
    function  EditFinished(ACommand: TObject): Boolean;
    /// <summary>List the picture is taken from. By default <c>Images</c>, or the action list's if none; toolbar buttons
/// inherit the bar's list.</summary>
    function  ImageSource: TImageList; virtual;
    /// <summary>Index to draw from <see cref="ImageSource"/>. For an action list picture, the action's
/// <c>ImageIndex</c>.</summary>
    function  PictureIndex: Integer;
    /// <summary>The picture to draw (<c>Images</c>, its content, <c>ImageIndex</c>) changed. By default repaints.
/// </summary>
    procedure PictureChanged; virtual;
    procedure SetAction(AValue: TBasicAction); override;
    /// <summary>Whether it must be drawn as "pressed" now. By default only while held down with the mouse.</summary>
    /// <remarks>
    ///   Warning: a toggle button must stay pressed after release; <see cref="TSpeedButton.Down"/> widens this.
    ///   Drawing and state resolution all pass through this getter, so widening one place is enough.
    /// </remarks>
    function  GetPressed: Boolean; virtual;
    procedure KeyDown(var AKey: Word; AShift: TShiftState); override;
    procedure KeyUp(var AKey: Word; AShift: TShiftState); override;
    procedure MouseDown(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer); override;
    procedure MouseUp(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer); override;
    procedure Notification(AComponent: TComponent; Operation: TOperation); override;
    procedure DoPaintD2D(ACanvas: TD2DCanvas); override;
    /// <summary>Draws a dotted rectangle inside when it has focus. Descendants call it at the end of Paint.</summary>
    /// <remarks>
    ///   Warning: the mark must be the same as TButton's: differences between controls look awkward in themselves.
    ///   Descendants override Paint completely, so the base cannot draw it for them; hence a helper.
    /// </remarks>
    procedure DrawFocusIndicator(const ARect: TRect; AFg: TColor);

    property Hot: Boolean read FHot;
    property Pressed: Boolean read GetPressed;
  public
    /// <summary>Whether a button that does not take focus commits the field being typed as a value before
    ///   <c>OnClick</c>. If it cannot become a value, nothing runs.</summary>
    /// <remarks>
    ///   Turn it off for buttons that discard what is being typed (Cancel) and buttons that work on the text being
    ///   typed (bold, paste). An action also looks at its own <c>FinishesEdit</c>.
    ///   For the whole app it is <c>Application.FinishBeforeCommands</c>. It has no meaning for a button that takes
    ///   focus (the field commits when it is left).
    /// </remarks>
    property FinishesEdit: Boolean read FFinishesEdit write FFinishesEdit default True;
    /// <summary>Presses the button as the mouse or the keyboard does (Delphi's TButton.Click): its action, its
    /// command and modal result where it has them, OnClick. Nothing while it is disabled.</summary>
    procedure Click; override;
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;

    // IAccessibleControl: UIA button (Invoke pattern). Virtual so that descendants can widen role and patterns.
    /// <summary>UIA role: button (urButton).</summary>
    function  UIARole: TUIARole; virtual;
    /// <summary>UIA Name: falls back in the order caption → Hint → component Name (for icon-only buttons).</summary>
    function  UIAName: string; virtual;
    function  UIAValue: string;
    /// <summary>UIA pattern: Invoke.</summary>
    function  UIAPatterns: TUIAPatterns; virtual;
    function  UIAEnabled: Boolean;
    /// <summary>UIA Invoke: dispatches the same as the real click path (DoClick).</summary>
    procedure UIAInvoke; virtual;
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
    function  UIAExpanded: Boolean; virtual;
    procedure UIAExpandSelf(const AExpand: Boolean); virtual;

  published
    /// <summary>Standard action to link. It runs when pressed, and caption, enabled state and hint follow the
/// action.</summary>
    property Action;
    { Hot/Pressed are protected read-only state values, so they are not streamed. }
    /// <summary>SVG image list. When set with a valid ImageIndex, it is drawn in preference to IconName.</summary>
    property Images: TImageList read FImages write SetImages;
    /// <summary>Index of the item to draw from Images. -1 means unused.</summary>
    property ImageIndex: Integer read FImageIndex write SetImageIndex stored IsImageIndexStored default -1;
    /// <summary>Occurs when the button is pressed.</summary>
    property OnClick: TNotifyEvent read FOnClick write FOnClick;
  end;

  /// <summary>Common base of focusable buttons (based on TCustomControl, TabStop).
  ///   Provides state, mouse and click dispatch. Descendants render with Paint.</summary>
  TButtonControl = class(TCustomControl)
  private
    FHot: Boolean;
    FPressed: Boolean;
    FApplyingSize: Boolean;
    FSize: TButtonSize;

    FOnClick: TNotifyEvent;

    procedure CMMouseEnter(var AMsg: TMessage); message CM_MOUSEENTER;
    procedure CMMouseLeave(var AMsg: TMessage); message CM_MOUSELEAVE;
    procedure SetSize(AValue: TButtonSize);
  protected
    function  PaintsFormFontColor: Boolean; override;
    function  ButtonState: TControlStyleState;
    procedure ApplySizeMetrics; virtual;
    procedure ChangeScale(M, D: Integer; isDpiChange: Boolean); override;
    procedure DoClick; virtual;
    procedure DoEnter; override;
    procedure DoExit; override;
    procedure KeyDown(var AKey: Word; AShift: TShiftState); override;
    procedure KeyUp(var AKey: Word; AShift: TShiftState); override;
    /// <summary>Whether it is pressed by Enter too: True for push buttons (default button behavior), False for check
/// boxes and radios, which take Space only.</summary>
    function  PressesOnEnter: Boolean; virtual;
    procedure MouseDown(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer); override;
    procedure MouseUp(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer); override;
    procedure WMGetDlgCode(var AMsg: TWMGetDlgCode); message WM_GETDLGCODE;

    property Hot: Boolean read FHot;
    property Pressed: Boolean read FPressed;
  public
    /// <summary>Presses the button as the mouse or the keyboard does (Delphi's TButton.Click): its action, its
    /// command and modal result where it has them, OnClick. Nothing while it is disabled.</summary>
    procedure Click; override;
    constructor Create(AOwner: TComponent); override;

    /// <summary>The proper place for buttons is <c>Caption</c>.</summary>
    function SetDisplayText(const AValue: string): Boolean; override;

    /// <summary>
    ///   Moves the bounds, and if a size preset (<c>Size</c>) is set, puts the height back to that value.
    /// </summary>
    procedure SetBounds(ALeft, ATop, AWidth, AHeight: Integer); override;

  published
    /// <summary>Size preset. bsCustom (default) keeps the size set directly; Small/Medium/Large apply height and font
    ///   metrics.</summary>
    property Size: TButtonSize read FSize write SetSize default bsCustom;

    /// <summary>Occurs when the button is pressed (mouse, Space and Enter all take the same path).</summary>
    /// <remarks>
    ///   Warning: it must be <c>published</c>. If <c>public</c>, it cannot be wired in the designer and is not put in
    ///   the form file, so a form using this button would have to keep its events only in code.
    /// </remarks>
    property OnClick: TNotifyEvent read FOnClick write FOnClick;
  end;

  /// <summary>Common button kinds: setting Kind fills the icon (SvgIcons) and caption (SLang) from shared resources
/// automatically.</summary>
  TButtonKind = (
    bkNone,
    bkOK,
    bkCancel,
    bkYes,
    bkNo,
    bkClose,
    bkSave,
    bkDelete,
    bkAdd,
    bkEdit,
    bkApply,
    bkRefresh,
    bkExport,
    bkSearch,
    bkCopy,
    bkSettings,
    bkHelp
  );

  /// <summary>
  ///   Themed button. D2D rendering based on TCustomControl. No interference from VCL styles.
  /// </summary>
  TCustomButton = class(TButtonControl, IAccessibleControl, IUIAAccessKey)
  public
    /// <summary>True: PageUp and PageDown scroll the scroll box or form the button is on.</summary>
    function PagesLeave: Boolean; override;
  public const
    /// <summary>Time (ms) during which a button reached by Enter discards the Enter that follows right after. A hand
/// cannot press twice faster than this.</summary>
    FOLLOWING_ENTER_MS = 100;
    /// <summary>Time (ms) during which an Enter following text typed at a button is discarded.</summary>
    TYPED_RUN_MS = 1000;
  private
    FHoldsOff: Boolean;
    FHeldOffUntil: Cardinal;
    FCancel: Boolean;
    FCommand: TCommand;
    FConfirm: Boolean;
    FConfirmCaption: string;
    FConfirmLeft: Integer;           // Remaining seconds. 0 means it is not waiting for a second press
    FConfirmSeconds: Integer;
    FConfirmTimer: TTimer;
    FConfirmWidth: Integer;          // Width before widening, while waiting. 0 means it was not widened
    FDefault: Boolean;
    FDescription: string;
    FDisplay: TButtonDisplay;
    FFinishesEdit: Boolean;
    FIconName: string;
    FIconPosition: TIconPosition;
    FImageIndex: Integer;
    FImages: TImageList;
    FKind: TButtonKind;
    FLangKey: string;
    FModalResult: TModalResult;
    FRadius: Integer;
    FValidates: Boolean;
    FVariant: TButtonVariant;
    FWordWrap: Boolean;

    /// <summary>If the caption overflows, widens to <c>PreferredWidth</c> (never narrows).</summary>
    procedure FitCaptionWidth;
    /// <summary><c>PreferredWidth</c> when the text is <c>ACaption</c></summary>
    function  WidthFor(const ACaption: string): Integer;
    procedure ConfirmTick(ASender: TObject);
    function  ConfirmText: string;
    function  GetConfirming: Boolean;
    function  IsConfirmSecondsStored: Boolean;
    procedure StartConfirm;
    procedure SetCommand(AValue: TCommand);
    procedure SetConfirm(AValue: Boolean);
    procedure SetConfirmSeconds(AValue: Integer);
    procedure SetDefault(AValue: Boolean);
    procedure SetDescription(const AValue: string);
    procedure SetDisplay(AValue: TButtonDisplay);
    procedure SetIconName(const AValue: string);
    procedure SetIconPosition(AValue: TIconPosition);
    procedure ImagesChanged(ASender: TObject);
    procedure SetImageIndex(AValue: Integer);
    procedure SetImages(AValue: TImageList);
    procedure SetKind(AValue: TButtonKind);
    procedure SetLangKey(const AValue: string);
    procedure SetRadius(AValue: Integer);
    procedure SetVariant(AValue: TButtonVariant);
    procedure SetWordWrap(AValue: Boolean);
    procedure CMDialogChar(var AMsg: TCMDialogChar); message CM_DIALOGCHAR;
    procedure CMDialogKey(var AMsg: TCMDialogKey); message CM_DIALOGKEY;
    function AcceptsDialogKey: Boolean;
    { Whether it is a cancel button: it does not take focus from the data field being typed, and neither checks nor
  writes that field }
    function GivesUpInput: Boolean;
    { A focus-taking button pressed by code commits only the fields of its own form. An OK button of an MDI main form has
  nothing to do with the fields of a child form }
    function IsAboutField: Boolean;
    procedure RunClick;
    { Whether this button is on a form with KeyEntry turned on }
    function OnEntryForm: Boolean;
    { The Enter or Space arriving now is not meant to press. See HoldOff }
    function HeldOff: Boolean;
    /// <summary>Commits what was being typed in the form as a value. True if the button may be pressed.</summary>
    /// <remarks>
    ///   A default button pressed by key and Alt+letter do not move focus, so OnClick ran without the commit that
    ///   happens when a field is left. A cancel button does not ask. False means what was typed did not become a
    ///   value, so it is not pressed this time.
    /// </remarks>
    function  FinishFormEdit: Boolean;
    /// <summary>Readjusts width and picture when the caption changes.</summary>
    /// <remarks>
    ///   Warning: whoever changes the caption (code, form file, action, <c>AddControl</c>) it all ends up here. So
    ///   "what to do when the caption changed" is written only in this one place.
    /// </remarks>
    procedure CMTextChanged(var AMsg: TMessage); message CM_TEXTCHANGED;
    procedure WMGetDlgCode(var AMsg: TWMGetDlgCode); message WM_GETDLGCODE;
  protected
    /// <summary>Margin (pixels) between the text and the border. The default is the value of <see cref="Size"/>.
/// </summary>
    /// <remarks>A <c>padding</c> in the style sheet takes precedence. Used by both the drawing side and the measuring
    ///   side (<see cref="PreferredWidth"/>).</remarks>
    function  ContentPadding: TRect; virtual;
    /// <summary>
    ///   Moves the linked action's <c>ImageIndex</c> to this button.
    /// </summary>
    /// <param name="Sender">Action supplying the value.</param>
    /// <param name="CheckDefaults">If True, properties that already have a value are not touched.</param>
    /// <remarks>
    ///   Caption, enabled, hint and visibility are already handled by <c>TControl.ActionChange</c>; this button does
    ///   not hide <c>TControl.Caption</c>, so they reach the screen as they are. Only <c>ImageIndex</c>, which the
    ///   action link does not know, is moved here.
    /// </remarks>
    procedure ActionChange(Sender: TObject; CheckDefaults: Boolean); override;
    function  GetActionLinkClass: TControlActionLinkClass; override;
    function  FocusOnClick: Boolean; override;
    procedure DoClick; override;
    procedure DoEnter; override;
    procedure DoExit; override;
    /// <summary>
    ///   Whether pressing Enter presses this button: the button with focus, or the default button if focus is on no
    ///   button. The dotted rectangle is drawn only on this one button.
    /// </summary>
    function  TakesEnter: Boolean;
    function  ValidateBeforeClick: Boolean;
    { If it is a confirming button and input that could not be read remains, sends to that field and returns False }
    function  InputsRead: Boolean;
    { The scope this button looks at: an in-form dialog, or the form if none }
    function  InputRoot(AForm: Vcl.Base.Forms.TForm): TWinControl;
    procedure Loaded; override;
    procedure KeyDown(var AKey: Word; AShift: TShiftState); override;
    procedure KeyPress(var AKey: Char); override;
    procedure MouseDown(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer); override;
    procedure Notification(AComponent: TComponent; Operation: TOperation); override;
    procedure DoPaintD2D(ACanvas: TD2DCanvas); override;
    procedure PaintButtonD2D(ACanvas: TD2DCanvas);
    procedure ThemeChanged; override;
  public
    /// <summary>It is not pressed by Enter or Space arriving within this time (ms). Called by the form when it came to
/// this button with Enter.</summary>
    procedure HoldOff(AMilliseconds: Cardinal);
    /// <summary>Whether it is the default button that the last field's Enter goes to: it can be pressed and take focus
/// now.</summary>
    function IsEnterTarget: Boolean;
    /// <summary>Text baseline (px from the top): used by the platform designer to line up text lines. The caption is a
/// single vertically centered line.</summary>
    function TextBaseline: Single; override;
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;

    /// <summary>Reads the caption again from <c>LangKey</c> when the language changes.</summary>
    procedure ApplyLanguage; override;
    /// <summary>
    ///   Minimum width (px) needed for all the text to show without an ellipsis. Calculated from its own metrics and
    ///   font for icon, spacing and margin.
    /// </summary>
    /// <returns>Minimum width needed. The current <c>Width</c> if there is no canvas yet.</returns>
    /// <remarks>
    ///   Warning: if the caller estimates the width to pass to <c>SetBounds</c> when placing buttons by code, it
    ///   diverges from the button's margin and icon rules and the text is cut off. Ask the button for the width.
    /// </remarks>
    function  PreferredWidth: Integer;

    // IAccessibleControl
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

    // IUIAAccessKey: announced because this is a control where CMDialogChar really listens for Alt+letter.
    function  UIAAccessKey: string;

    /// <summary>Command object linked to the button. TCommand is not derived from TComponent and is not streamed to the
    ///   DFM, so it is kept public (assign it in code).</summary>
    /// <remarks>
    ///   Warning: to bind it in the designer use <see cref="Action"/> instead: put a <c>TCommandAction</c> (only
    ///   <c>CommandName</c> set) on the form and link it.
    /// </remarks>
    property Command: TCommand read FCommand write SetCommand;
  public
    /// <summary>Stops waiting for a second press and returns to the original look (no action is performed).</summary>
    procedure CancelConfirm;
    /// <summary>True if it was pressed once and is waiting for a second press.</summary>
    property Confirming: Boolean read GetConfirming;
  published
    /// <summary>
    ///   When True, one press does not act: the button turns red and shows "한번 더 눌러 진행" (press once more to
    ///   proceed) and the remaining seconds, and only a second press within that time runs <c>OnClick</c> (and
    ///   <c>Command</c> and <c>ModalResult</c>). It is for asking once more, without a confirmation window, before
    ///   something irreversible such as a delete.
    /// </summary>
    /// <remarks>It returns to normal when the time passes or focus goes elsewhere.</remarks>
    property Confirm: Boolean read FConfirm write SetConfirm default False;
    /// <summary>Text shown while waiting. If empty, "한번 더 눌러 진행" (language resource).</summary>
    property ConfirmCaption: string read FConfirmCaption write FConfirmCaption;
    /// <summary>Time to wait for a second press (seconds, default 10).</summary>
    property ConfirmSeconds: Integer read FConfirmSeconds write SetConfirmSeconds stored IsConfirmSecondsStored;
    /// <summary>
    ///   Action to link. <c>Caption</c>, <c>Hint</c>, <c>Enabled</c>, <c>Visible</c> and <c>ImageIndex</c> are taken
    ///   from the action, and clicking runs the action.
    /// </summary>
    /// <remarks>
    ///   Warning: until now platform controls did not publish <c>Action</c>: there was no way in the designer to bind a VCL
    ///   action, a dedicated action of <c>Vcl.StdActns</c> or a <c>TCommandAction</c> to a button.
    /// </remarks>
    property Action;
    /// <summary>
    ///   When True, this button is pressed when <c>ESC</c> is pressed on the form (cancel button).
    /// </summary>
    property Cancel: Boolean read FCancel write FCancel default False;
    /// <summary>
    ///   Text shown on the button. An accelerator can be given with <c>&amp;</c>.
    /// </summary>
    /// <remarks>
    ///   Warning: a button made in code does not get its caption width adjusted automatically; ask with
    ///   <c>PreferredWidth</c> and call <c>SetBounds</c>. For a button loaded from a form file,
    ///   <c>ButtonAutoFitCaption</c> corrects truncation in <c>Loaded</c>.
    /// </remarks>
    property Caption;
    /// <summary>
    ///   When True, this button is pressed when <c>Enter</c> is pressed on the form (default button).
    /// </summary>
    property Default: Boolean read FDefault write SetDefault default False;
    /// <summary>Auxiliary description under the caption (shown with Display=bdIconTextDesc).</summary>
    property Description: string read FDescription write SetDescription;
    /// <summary>Content display form (default bdIconText; text only if there is no icon).</summary>
    property Display: TButtonDisplay read FDisplay write SetDisplay default bdIconText;
    property Enabled;
    /// <summary>
    ///   SVG registry name of the icon. A valid <see cref="ImageIndex"/> takes priority.
    /// </summary>
    property IconName: string read FIconName write SetIconName;
    /// <summary>Icon position (default ipLeft).</summary>
    property IconPosition: TIconPosition read FIconPosition write SetIconPosition default ipLeft;
    /// <summary>SVG image list. When set with a valid ImageIndex, it is drawn in preference to IconName.</summary>
    property Images: TImageList read FImages write SetImages;
    /// <summary>Index of the item to draw from Images. -1 means unused.</summary>
    property ImageIndex: Integer read FImageIndex write SetImageIndex default -1;
    /// <summary>
    ///   Standard button kind (OK, Cancel, Help and so on). Unless <c>bkNone</c> (default), caption, icon and
    ///   <see cref="ModalResult"/> are filled according to the kind.
    /// </summary>
    property Kind: TButtonKind read FKind write SetKind default bkNone;
    /// <summary>
    ///   Localization resource key. When set, the caption is filled with <c>SLang(LangKey)</c> and read again
    ///   automatically when the language changes.
    /// </summary>
    property LangKey: string read FLangKey write SetLangKey;
    /// <summary>
    ///   Value the form returns when this button is pressed on a modal form. If 0 (default), the form is not closed.
    /// </summary>
    property ModalResult: TModalResult read FModalResult write FModalResult default 0;
    /// <summary>
    ///   When True, input validation runs first on press: if it does not pass, <c>Command</c>, <c>ModalResult</c>
    ///   and <c>OnClick</c> do not run. Turn it on for OK and Save buttons.
    /// </summary>
    /// <remarks>
    ///   For a button inside an in-form dialog (<c>TInlineDialog</c>), only that dialog's fields are looked at,
    ///   otherwise the whole form. Put the rules on the fields (<c>Required</c>, <c>Rule</c>…) and on
    ///   <c>Validator.Field</c>.
    /// </remarks>
    property Validates: Boolean read FValidates write FValidates default False;
    /// <summary>Whether, when pressed without taking focus (a button with <c>TabStop</c> off, a shortcut key), the
    ///   field being typed is committed as a value before <c>OnClick</c>. If it cannot become a value, nothing
    ///   runs.</summary>
    /// <remarks>Cancel buttons (<c>Cancel</c>, <c>mrCancel</c>…) never commit.
    ///   See <see cref="TFlatButton.FinishesEdit"/>.</remarks>
    property FinishesEdit: Boolean read FFinishesEdit write FFinishesEdit default True;
    /// <summary>Corner radius (96 DPI logical value). -1 = automatic from the Size metrics.</summary>
    property Radius: Integer read FRadius write SetRadius default -1;
    property TabOrder;
    property TabStop;
    /// <summary>Color variant by meaning (default bvDefault).</summary>
    property Variant: TButtonVariant read FVariant write SetVariant default bvDefault;
    /// <summary>
    ///   When True, the caption wraps when it exceeds the button width (Delphi <c>TButton.WordWrap</c>). The
    ///   default is False.
    /// </summary>
    /// <remarks>
    ///   Warning: when on, the automatic adjustment that widens to fit the caption (<c>ButtonAutoFitCaption</c>) is
    ///   not done: if the width grew, there would be nothing to wrap. The height does not grow by itself, so give
    ///   enough for two lines.
    /// </remarks>
    property WordWrap: Boolean read FWordWrap write SetWordWrap default False;
  end;

  /// <summary>A push button: <c>Caption</c>, <c>OnClick</c>. <c>Default</c> answers Enter, <c>Cancel</c> answers Esc, <c>ModalResult</c> closes a modal form; <c>Validates</c> checks the fields first; <c>Confirm</c> asks for a second press.</summary>
  [ComponentPlatforms(pfidWindows)]
  TButton = class(TCustomButton)
  end;

  /// <summary>
  ///   Flat button that does not take focus. Supports themes, localization and SVG icons.
  /// </summary>
  /// <remarks>
  ///   <para>The same as Delphi: pressing it, or even calling <c>SetFocus</c>, leaves focus in the field being
  ///   typed, and the selection stays. Formatting buttons such as bold and italic rely on this.</para>
  ///   <para>Still, <c>OnClick</c> sees the value shown on screen: the field being typed is committed first, and it
  ///   is not called if the value is not accepted (in Delphi the field keeps the old value). A button that discards
  ///   what is being typed turns <c>FinishesEdit</c> off. The field's <c>OnExit</c> does not occur.</para>
  ///   <para>Warning: it is not reachable by keyboard. If something can be done only with this button, also provide
  ///   an action shortcut or a menu, or set <c>TabStop := True</c>; then it takes focus.</para>
  /// </remarks>
  TCustomSpeedButton = class(TFlatButton)
  private
    FAllowAllUp: Boolean;
    FDown: Boolean;
    FGlyph: TBitmap;
    { Slice for the current state when NumGlyphs is 2 or more. Rebuilt when the slice number or Glyph changes. }
    FGlyphPart: TBitmap;
    FGlyphPartIndex: Integer;
    FNumGlyphs: TNumGlyphs;
    FGroupIndex: Integer;
    FIconName: string;
    FIconPosition: TIconPosition;
    FIconSize: Integer;
    FLangKey: string;
    FMargin: Integer;
    FSpacing: Integer;

    procedure CMTextChanged(var AMsg: TMessage); message CM_TEXTCHANGED;
    procedure SetMargin(AValue: Integer);
    procedure SetSpacing(AValue: Integer);
    procedure SetIconPosition(AValue: TIconPosition);
    procedure SetGlyph(AValue: TBitmap);
    procedure SetNumGlyphs(AValue: TNumGlyphs);
    procedure GlyphChanged(ASender: TObject);
    procedure SetDown(AValue: Boolean);
    procedure SetIconName(const AValue: string);
    procedure SetIconSize(AValue: Integer);
    procedure SetLangKey(const AValue: string);
  protected
    /// <summary>
    ///   Delphi's <c>TSpeedButton.FState</c>: the current look of the button (up, disabled, pressed, staying down).
    /// </summary>
    /// <remarks>
    ///   A value kept for ported descendant controls to read. It is brought in line with <see cref="CurrentState"/>
    ///   on mouse press and release, when <c>Down</c> changes and just before painting. Warning: writing a value
    ///   here does not change the look of the button: the look comes from <c>Enabled</c>, <c>Down</c> and pressing,
    ///   and the next sync overwrites it.
    /// </remarks>
    FState: TButtonState;
    /// <summary>Gives the current look as Delphi's <see cref="TButtonState"/>.</summary>
    function  CurrentState: TButtonState;
    /// <summary>
    ///   Between the edge on the picture side and the picture (or the caption if none) (96 DPI logical px): Delphi
    ///   <c>TSpeedButton.Margin</c>. -1 (default) keeps this button's own margin.
    /// </summary>
    /// <remarks>Warning: Delphi's -1 centers the picture and caption together, but this button lays them out from
    ///   the left.</remarks>
    property Margin: Integer read FMargin write SetMargin default -1;
    /// <summary>
    ///   Between picture and caption (96 DPI logical px, default 4): Delphi <c>TSpeedButton.Spacing</c>. -1 places
    ///   the caption in the middle of the edge opposite the picture.
    /// </summary>
    /// <remarks>Warning: a caption beside a picture has its own margin (4px) in addition, so even with 0 they are
    ///   that far apart.</remarks>
    property Spacing: Integer read FSpacing write SetSpacing default SPEED_SPACING_DEFAULT;
    { Margin and Spacing in the control's pixels: APadding, the class's own, where Margin says nothing }
    function  EdgeMargin(APadding: Integer): Integer;
    function  PictureSpacing: Integer;
    { a caption beside a picture (APicture): Spacing = -1 puts it in the middle of what is left }
    function  CaptionAlignment(APicture: Boolean): TAlignment;
    { what PreferredWidth adds on each side of a caption beside its picture: DrawTextRect keeps it free }
    function  CaptionPadding: Integer; virtual;
    { a picture of APicture pixels at the left (0: none) and the caption beside it, before AEnd with ARight free: where
      they go. A caption with too little room takes the margins and the spacing first, only then it ends in an ellipsis }
    procedure PlaceCaption(APicture, AEnd, ARight: Integer; out APictureLeft: Integer; out AText: TRect; out APadding: Integer);
    function  AcceptsActionPicture: Boolean; override;
    { SetFocus gives it nothing either, unless TabStop is on }
    function  FocusWithoutTabStop: Boolean; override;
    /// <summary>Draws one picture at (AX, AY). AKind: 1 Images, 2 IconName (AIcon), 3 Glyph.</summary>
    procedure DrawSpeedImage(AKind: Integer; AIcon: TSvgIcon; AX, AY, AIconPx: Integer; AFg: TColor);
    /// <summary>The picture to draw: the whole Glyph, or the slice for the current state out of the NumGlyphs
/// split.</summary>
    function  GlyphPicture: TBitmap;
    /// <summary>Whether Glyph is drawn: when there is neither an Images picture nor an IconName.</summary>
    function  ShowsGlyph: Boolean;
    procedure MouseDown(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer); override;
    procedure MouseUp(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer); override;
    /// <summary>Moves the action's icon (ImageName) to IconName. Caption, enabled, hint and visibility are handled by
/// TControl.ActionChange.</summary>
    procedure ActionChange(Sender: TObject; CheckDefaults: Boolean); override;
    function  ButtonCaption: string; override;
    procedure DoClick; override;
    function  GetPressed: Boolean; override;
    procedure DoPaintD2D(ACanvas: TD2DCanvas); override;
    procedure PaintSpeedButtonD2D(ACanvas: TD2DCanvas);
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;

    /// <summary>Reads the caption again from <c>LangKey</c> when the language changes.</summary>
    procedure ApplyLanguage; override;

    /// <summary>Puts the text passed by <c>AddControl&lt;T&gt;</c> into the caption.</summary>
    /// <param name="AValue">Text to show.</param>
    /// <returns>Always True.</returns>
    /// <remarks>
    ///   Warning: the ancestor <c>TFlatButton</c> answers that it takes no text; without the override,
    ///   <c>AddControl</c> raises <c>EControlError</c> saying it does not take text.
    /// </remarks>
    function  SetDisplayText(const AValue: string): Boolean; override;
    /// <summary>
    ///   Localization resource key. When set, the caption is filled with <c>SLang(LangKey)</c> and read again
    ///   automatically when the language changes.
    /// </summary>
    property LangKey: string read FLangKey write SetLangKey;
  published
    /// <summary>
    ///   Bitmap glyph (matches VCL <c>TSpeedButton.Glyph</c>). When set, drawn to the left of the caption.
    /// </summary>
    /// <remarks>
    ///   <para>Warning: do not use it in new code: <see cref="IconName"/> (SVG registry) is the proper path that
    ///   follows DPI and theme. This exists to move old forms that carry <c>Glyph.Data</c> in the form file as
    ///   they are.</para>
    ///   <para>Warning: if there is <c>IconName</c> or <c>Images</c>, those win. A bitmap shows jagged edges when
    ///   enlarged and cannot follow theme colors.</para>
    /// </remarks>
    property Glyph: TBitmap read FGlyph write SetGlyph;
    /// <summary>
    ///   Number of pictures laid side by side in <c>Glyph</c> (Delphi <c>NumGlyphs</c>). The order is up, disabled,
    ///   pressed, staying down.
    /// </summary>
    /// <remarks>
    ///   With 2 or more, <c>Glyph</c> is split horizontally into that many and only the slice for the current state
    ///   is drawn. If there is no slice for that state (for example pressed with 2 slices), the first slice is used.
    ///   If the width of <c>Glyph</c> is not divisible by this number, it is not split and is drawn whole.
    /// </remarks>
    property NumGlyphs: TNumGlyphs read FNumGlyphs write SetNumGlyphs default 1;
    // Domain properties turned published: exposed so that gallery case frames stream them to the form file.
    // The default matches the constructor (FIconSize:=16) one to one.
    /// <summary>
    ///   Action to link. Caption, hint, enabled and visibility are taken from the action, and clicking runs the
    ///   action.
    /// </summary>
    property Action;
    /// <summary>
    ///   Whether to allow the state where the whole group is released. If <c>False</c>, pressing the pressed button
    ///   again does not release it.
    /// </summary>
    /// <remarks>Warning: it has no meaning when <see cref="GroupIndex"/> is 0.</remarks>
    property AllowAllUp: Boolean read FAllowAllUp write FAllowAllUp default False;
    property FinishesEdit;
    /// <summary>Text shown on the button. For icon-only use leave it empty and fill <c>Hint</c>.</summary>
    property Caption;
    /// <summary>
    ///   Pressed state. When set to <c>True</c> it stays looking pressed after release.
    /// </summary>
    /// <remarks>
    ///   Warning: if <see cref="GroupIndex"/> is not 0, the moment it is set, all siblings with the same GroupIndex
    ///   in the same Parent are released (radio behavior). With group 0 this property can only be set by code and
    ///   does not change on click, the same rule as the standard <c>TSpeedButton</c>.
    /// </remarks>
    property Down: Boolean read FDown write SetDown default False;

    /// <summary>
    ///   Minimum width (px) needed for caption and icon to show without an ellipsis.
    /// </summary>
    /// <returns>Minimum width needed. If there is no canvas, a measuring canvas is created to measure anyway.
    ///   </returns>
    /// <remarks>
    ///   Warning: what existed only on <c>TButton</c> is also put on this sibling button: where a caller places
    ///   buttons by code, such as a toolbar, estimating the width diverges from the button's margin and icon rules
    ///   and Korean captions get cut off. Ask the button for the width.
    /// </remarks>
    function  PreferredWidth: Integer;
    property Enabled;
    /// <summary>
    ///   Toggle group number. 0 means an ordinary button, not a toggle.
    /// </summary>
    /// <remarks>
    ///   Exclusion applies only within the same Parent, the same as the standard VCL and the same rule as
    ///   <see cref="Vcl.CheckControls.TRadioButton"/>.
    /// </remarks>
    property GroupIndex: Integer read FGroupIndex write FGroupIndex default 0;
    /// <summary>SVG registry name of the icon.</summary>
    property IconName: string read FIconName write SetIconName;
    /// <summary>
    ///   Place of the picture relative to the caption (default <c>ipLeft</c>): matches <c>blGlyphLeft</c>,
    ///   <c>blGlyphRight</c> and <c>blGlyphTop</c> of Delphi <c>TSpeedButton.Layout</c>.
    /// </summary>
    /// <remarks>
    ///   <c>ipRight</c> draws right after the caption and <c>ipTop</c> centered above the caption. With no caption,
    ///   whatever the value, the picture is in the middle of the button.
    /// </remarks>
    property IconPosition: TIconPosition read FIconPosition write SetIconPosition default ipLeft;
    /// <summary>Size of one side of the icon (logical px at 96 DPI, default 16). Scaled by DPI.</summary>
    property IconSize: Integer read FIconSize write SetIconSize default 16;
  end;

  /// <summary>A flat button that does not take focus, with an icon (<c>IconName</c>) or a glyph; <c>GroupIndex</c> and <c>Down</c> make it stay pressed.</summary>
  [ComponentPlatforms(pfidWindows)]
  TSpeedButton = class(TCustomSpeedButton)
  published
    property Margin;
    property Spacing;
  end;

  /// <summary>
  ///   Button with an SVG icon only. Reachable by Tab (<c>TabStop</c> True by default). Centered icon, optional
  ///   caption.
  /// </summary>
  [ComponentPlatforms(pfidWindows)]
  TImageButton = class(TSpeedButton)
  protected
    procedure DoPaintD2D(ACanvas: TD2DCanvas); override;
  public
    constructor Create(AOwner: TComponent); override;
  published
    /// <summary>An image button keeps its icon enlarged to 20.</summary>
    property IconSize default 20;
  end;

  /// <summary>
  ///   Menu button. Reachable by Tab (<c>TabStop</c> True by default). Shows a popup menu on click.
  /// </summary>
  /// <remarks>
  ///   The former name was TDropDownButton, but it was renamed because it collided with TDropDownButton of the
  ///   Vcl.DropDownButton unit (the same identifier differing only in case) and the alias of the same name in
  ///   Vcl.Bar. Delphi identifiers are case-insensitive, so the three were treated as one name and resolved to
  ///   different classes depending on the uses order.
  /// </remarks>
  [ComponentPlatforms(pfidWindows)]
  TMenuButton = class(TSpeedButton)
  private
    FDropdownMenu: TPopupMenu;
    /// <summary>True while the drop-down is up. <see cref="UIAExpanded"/> answers with this.</summary>
    FDropdownOpen: Boolean;
    procedure SetDropdownMenu(AValue: TPopupMenu);
    /// <summary>Shows the drop-down and marks and announces the open period (all paths come here).</summary>
    procedure ShowDropdown;
  protected
    procedure DoClick; override;
    procedure Notification(AComponent: TComponent; Operation: TOperation); override;
    procedure DoPaintD2D(ACanvas: TD2DCanvas); override;
  public
    constructor Create(AOwner: TComponent); override;

    // IAccessibleControl: a button that opens a menu, so it exposes both Invoke and ExpandCollapse.
    /// <summary>UIA patterns: Invoke + ExpandCollapse (drop-down menu).</summary>
    function  UIAPatterns: TUIAPatterns; override;
    /// <summary>Whether the drop-down is up now.</summary>
    /// <remarks>Warning: without the override the ancestor's (<c>TFlatButton</c>) always False answers:
    ///   ExpandCollapse would be advertised while answering "collapsed" even when open.</remarks>
    function  UIAExpanded: Boolean; override;
    /// <summary>UIA ExpandCollapse: expanding shows the drop-down menu (collapsing is a no-op; the menu closes by
/// itself).</summary>
    procedure UIAExpandSelf(const AExpand: Boolean); override;
  published
    /// <summary>
    ///   Standard action to link. The ancestor (<see cref="TSpeedButton"/>) takes caption, enabled and checked
    ///   from it.
    /// </summary>
    /// <remarks>
    ///   Warning: without re-publishing, even though the ancestor published it, it does not appear in the Object
    ///   Inspector (only assignable by code). So each descendant writes a line for it.
    /// </remarks>
    property Action;
    /// <summary>
    ///   Popup menu to open on press. If not set, only the arrow is drawn and nothing happens.
    /// </summary>
    property DropdownMenu: TPopupMenu read FDropdownMenu write SetDropdownMenu;
  end;

  /// <summary>
  ///   Toggle button (On/Off switch). Themed.
  /// </summary>
  [ComponentPlatforms(pfidWindows)]
  TToggleButton = class(TButtonControl, IAccessibleControl)
  public
    /// <summary>True: it is an on/off value (Space).</summary>
    function TakesEntry: Boolean; override;
  private
    FChecked: Boolean;
    FLangKeyOff: string;
    FLangKeyOn: string;
    FTextOff: string;
    FTextOn: string;

    FOnChange: TNotifyEvent;

    procedure SetChecked(AValue: Boolean);
    procedure SetTextOff(const AValue: string);
    procedure SetTextOn(const AValue: string);
  protected
    /// <summary>
    ///   Warning: <c>TControl.ActionChange</c> fills only <c>Caption</c>, but this control draws with
    ///   <c>TextOn</c>/<c>TextOff</c>: it is overridden to take <c>Checked</c> too.
    /// </summary>
    /// <param name="Sender">Changed action.</param>
    /// <param name="CheckDefaults">Whether to overwrite only when at the default.</param>
    procedure ActionChange(Sender: TObject; CheckDefaults: Boolean); override;
    /// <summary>Reads the caption again from <c>LangKey</c> when the language changes.</summary>
    procedure ApplyLanguage; override;
    procedure DoClick; override;
    procedure DoPaintD2D(ACanvas: TD2DCanvas); override;
  public
    constructor Create(AOwner: TComponent); override;

    /// <summary>Does not accept text to show.</summary>
    /// <param name="AValue">Not used.</param>
    /// <returns>Always False: <c>AddControl</c> reports it with <c>EControlError</c>.</returns>
    /// <remarks>
    ///   Warning: this control draws <c>TextOn</c>/<c>TextOff</c>. The ancestor
    ///   <c>TButtonControl.SetDisplayText</c>, however, writes to <c>Caption</c> and returns True, so without the
    ///   override the text passed by <c>AddControl</c> would be reported as a success while drawn nowhere.
    ///   Give text with <c>TextOn</c>/<c>TextOff</c>; pass <c>''</c> to <c>AddControl</c>.
    /// </remarks>
    function  SetDisplayText(const AValue: string): Boolean; override;
    // IAccessibleControl: toggle switch (exposes the Checked state through the UIA Toggle pattern).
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

    /// <summary>
    ///   Localization key of the Off state
    /// </summary>
    property LangKeyOff: string read FLangKeyOff write FLangKeyOff;
    /// <summary>
    ///   Localization key of the On state
    /// </summary>
    property LangKeyOn: string read FLangKeyOn write FLangKeyOn;
  published
    /// <summary>Standard action to link. It runs when pressed and <c>Checked</c> follows the action.</summary>
    property Action;
    // Domain properties turned published: exposed so that gallery case frames stream them to the form file.
    // The default of Checked matches the constructor (FChecked:=False) one to one.
    /// <summary>
    ///   Toggle state
    /// </summary>
    property Checked: Boolean read FChecked write SetChecked default False;
    /// <summary>
    ///   Off state text (if an empty string, only the switch is shown, without text)
    /// </summary>
    property TextOff: string read FTextOff write SetTextOff;
    /// <summary>
    ///   On state text
    /// </summary>
    property TextOn: string read FTextOn write SetTextOn;

    /// <summary>
    ///   Toggle state change event
    /// </summary>
    property OnChange: TNotifyEvent read FOnChange write FOnChange;
  end;

  /// <summary>
  ///   Split button. Left: main action; right: drop-down arrow (secondary menu).
  /// </summary>
  [ComponentPlatforms(pfidWindows)]
  TSplitButton = class(TSpeedButton)
  private
    FDropdownMenu: TPopupMenu;
    /// <summary>True while the drop-down is up. <see cref="UIAExpanded"/> answers with this.</summary>
    FDropdownOpen: Boolean;
    FHotZone: Integer;  { 0=none, 1=main, 2=dropdown }

    function DropdownLeft: Integer;
    procedure SetDropdownMenu(AValue: TPopupMenu);
    /// <summary>Shows the drop-down and marks and announces the open period (all paths come here).</summary>
    procedure ShowDropdown;
  protected
    procedure DoClick; override;
    procedure MouseMove(AShift: TShiftState; AX, AY: Integer); override;
    procedure Notification(AComponent: TComponent; Operation: TOperation); override;
    procedure DoPaintD2D(ACanvas: TD2DCanvas); override;
  public
    constructor Create(AOwner: TComponent); override;

    // IAccessibleControl: main action (Invoke) + drop-down (ExpandCollapse).
    /// <summary>UIA patterns: Invoke + ExpandCollapse (secondary menu).</summary>
    function  UIAPatterns: TUIAPatterns; override;
    /// <summary>Whether the drop-down is up now.</summary>
    /// <remarks>Warning: without the override the ancestor's (<c>TFlatButton</c>) always False answers:
    ///   ExpandCollapse would be advertised while answering "collapsed" even when open.</remarks>
    function  UIAExpanded: Boolean; override;
    /// <summary>UIA Invoke: runs the main action (a click that is not on the drop-down area).</summary>
    procedure UIAInvoke; override;
    /// <summary>UIA ExpandCollapse: expanding shows the secondary menu (collapsing is a no-op).</summary>
    procedure UIAExpandSelf(const AExpand: Boolean); override;
  published
    /// <summary>
    ///   Standard action to link. The ancestor (<see cref="TSpeedButton"/>) takes caption, enabled and checked
    ///   from it.
    /// </summary>
    /// <remarks>
    ///   Warning: without re-publishing, even though the ancestor published it, it does not appear in the Object
    ///   Inspector (only assignable by code). So each descendant writes a line for it.
    /// </remarks>
    property Action;
    /// <summary>
    ///   Secondary menu opened when the right arrow area is pressed. Pressing the left body raises <c>OnClick</c>
    ///   instead.
    /// </summary>
    property DropdownMenu: TPopupMenu read FDropdownMenu write SetDropdownMenu;
  end;

  /// <summary>
  ///   Button combining icon and text. Fluent UI style. D2D rendering.
  /// </summary>
  [ComponentPlatforms(pfidWindows)]
  TIconButton = class(TFlatButton)
  private
    FDescription: string;
    FIconName: string;
    FIconSize: Integer;
    FLangKey: string;
    procedure SetIconSize(AValue: Integer);

    procedure CMTextChanged(var AMsg: TMessage); message CM_TEXTCHANGED;
    procedure SetDescription(const AValue: string);
    procedure SetIconName(const AValue: string);
  protected
    /// <summary>Moves the action's icon (ImageName) to IconName. Caption, enabled, hint and visibility are handled by
/// TControl.ActionChange.</summary>
    procedure ActionChange(Sender: TObject; CheckDefaults: Boolean); override;
    function  AcceptsActionPicture: Boolean; override;
    function  ButtonCaption: string; override;
    procedure DoClick; override;
    procedure DoPaintD2D(ACanvas: TD2DCanvas); override;
    procedure PaintIconButtonD2D(ACanvas: TD2DCanvas);
  public
    constructor Create(AOwner: TComponent); override;

    /// <summary>Reads the caption again from <c>LangKey</c> when the language changes.</summary>
    procedure ApplyLanguage; override;

    /// <summary>Puts the text passed by <c>AddControl&lt;T&gt;</c> into the caption.</summary>
    /// <param name="AValue">Text to show.</param>
    /// <returns>Always True.</returns>
    /// <remarks>
    ///   Warning: the ancestor <c>TFlatButton</c> answers that it takes no text; without the override,
    ///   <c>AddControl</c> raises <c>EControlError</c> saying it does not take text.
    /// </remarks>
    function  SetDisplayText(const AValue: string): Boolean; override;
    /// <summary>
    ///   Localization resource key. When set, the caption is filled with <c>SLang(LangKey)</c> and read again
    ///   automatically when the language changes.
    /// </summary>
    property LangKey: string read FLangKey write FLangKey;
  published
    // Domain properties turned published: exposed so that gallery case frames stream them to the form file.
    // The default matches the constructor (FIconSize:=24) one to one.
    /// <summary>
    ///   Action to link. Caption, hint, enabled and visibility are taken from the action, and clicking runs the
    ///   action.
    /// </summary>
    property Action;
    /// <summary>Text shown under (or beside) the icon.</summary>
    property Caption;
    /// <summary>
    ///   Auxiliary description under the caption (dim, small font)
    /// </summary>
    property Description: string read FDescription write SetDescription;
    property Enabled;
    property FinishesEdit;
    /// <summary>SVG registry name of the icon.</summary>
    property IconName: string read FIconName write SetIconName;
    /// <summary>Size of one side of the icon (logical px at 96 DPI, default 24). Scaled by DPI.</summary>
    property IconSize: Integer read FIconSize write SetIconSize default 24;
  end;

  TSegmentedButton = class;

  /// <summary>
  ///   Segmented button item
  /// </summary>
  TSegmentItem = class(TCollectionItem)
  private
    FCaption: string;
    FEnabled: Boolean;
    FIconName: string;
    FImageIndex: Integer;
    FTag: NativeInt;
    FWidth: Integer;

    procedure SetCaption(const AValue: string);
    procedure SetEnabled(AValue: Boolean);
    procedure SetIconName(const AValue: string);
    procedure SetImageIndex(AValue: Integer);
    procedure SetWidth(AValue: Integer);
  public
    constructor Create(ACollection: TCollection); override;
  published
    /// <summary>Text shown on the segment.</summary>
    property Caption: string read FCaption write SetCaption;
    /// <summary>When False it is drawn gray and cannot be chosen.</summary>
    property Enabled: Boolean read FEnabled write SetEnabled default True;
    /// <summary>SVG registry name of the segment icon.</summary>
    property IconName: string read FIconName write SetIconName;
    /// <summary>
    ///   Icon index in <see cref="TSegmentedButton.Images"/>. When −1 (default),
    ///   <see cref="IconName"/> is used.
    /// </summary>
    property ImageIndex: Integer read FImageIndex write SetImageIndex default -1;
    /// <summary>User data the caller uses freely. The component does not interpret it.</summary>
    property Tag: NativeInt read FTag write FTag default 0;
    /// <summary>
    ///   0 means automatic equal distribution; a positive value is a fixed width
    /// </summary>
    property Width: Integer read FWidth write SetWidth default 0;
  end;

  /// <summary>
  ///   Collection of segmented button items
  /// </summary>
  TSegmentItems = class(TControlOwnedCollection)
  private
    function GetItem(AIndex: Integer): TSegmentItem;
  protected
    { Warning: connects the <c>Changed</c> that items call to an actual repaint.
      Without this override, changing an item value in code left the screen as it was, because the default
      implementation of <c>TCollection.Update</c> is empty. }
    procedure Update(AItem: TCollectionItem); override;
  public
    /// <summary>Adds a segment with a caption and icon.</summary>
    /// <param name="ACaption">Display text.</param>
    /// <param name="AIconName">SVG icon name (optional).</param>
    /// <returns>The added segment.</returns>
    function Add(const ACaption: string; const AIconName: string = ''): TSegmentItem;

    /// <summary>Accesses a segment by index.</summary>
    property Items[AIndex: Integer]: TSegmentItem read GetItem; default;
  end;

  /// <summary>
  ///   Segmented button group. Selects one of several items.
  /// </summary>
  /// <remarks>
  ///   Warning: the difference from <see cref="TButtonGroup"/> (structure review R1): this control is for single
  ///   selection only, and the items are joined in one row and look like one lump (iOS segmented style).
  ///   If multiple toggles, a mode without toggles or per-item events are needed, use <see cref="TButtonGroup"/>;
  ///   it is recommended for new code (its modes are a superset).
  /// </remarks>
  [ComponentPlatforms(pfidWindows)]
  TSegmentedButton = class(TCustomControl, IAccessibleControl)
  private
    FApplyingSize: Boolean;
    FImages: TImageList;
    FItems: TSegmentItems;
    FHoverIndex: Integer;
    FPressedIndex: Integer;
    FSelectedIndex: Integer;
    FSize: TButtonSize;

    FOnChange: TNotifyEvent;

    function ItemRect(AIndex: Integer): TRect;
    procedure CMMouseLeave(var AMsg: TMessage); message CM_MOUSELEAVE;
    procedure FillSegment(AIndex: Integer; const ARect: TRect; AColor: TColor; AAlpha: Single;
      ARadius: Integer);
    procedure SetImages(AValue: TImageList);
    procedure SetItems(AValue: TSegmentItems);
    procedure SetSelectedIndex(AValue: Integer);
    procedure SetSize(AValue: TButtonSize);
    function  IsItemsStored: Boolean;
  protected
    function  PaintsFormFontColor: Boolean; override;
    procedure ApplySizeMetrics;
    procedure ChangeScale(M, D: Integer; isDpiChange: Boolean); override;
    /// <summary>Arrows move between items, and Home/End go to the ends.</summary>
    /// <remarks>
    ///   Warning: the items are owner-drawn and there are no child controls: if there is no way to choose an item
    ///   after tabbing into the control, a keyboard-only user cannot operate it. UIA advertises upSelection, so it
    ///   must be selectable by keyboard too.
    /// </remarks>
    procedure KeyDown(var AKey: Word; AShift: TShiftState); override;
    function  WantKeyDlgCode: Word; override;
    procedure MouseDown(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer); override;
    procedure MouseMove(AShift: TShiftState; AX, AY: Integer); override;
    procedure MouseUp(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer); override;
    procedure DoPaintD2D(ACanvas: TD2DCanvas); override;

    // IAccessibleControl: UIA tab exposure (segments = a set of mutually exclusive tabs).
    function  UIARole: TUIARole;
    function  UIAName: string;
    function  UIAValue: string;
    function  UIASelectionKey: NativeInt; override;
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

    /// <summary>Moves the bounds and divides the segment widths again.</summary>
    procedure SetBounds(ALeft, ATop, AWidth, AHeight: Integer); override;

  published
    /// <summary>Segment items. Edit them with the designer's collection editor.</summary>
    property Items: TSegmentItems read FItems write SetItems stored IsItemsStored;
    /// <summary>Index of the selected item (default 0, the first). −1 if none.</summary>
    property SelectedIndex: Integer read FSelectedIndex write SetSelectedIndex default 0;
    /// <summary>
    ///   SVG image list from which item icons are taken by <c>ImageIndex</c>.
    ///   If not set, the item's <c>IconName</c> (global registry) is used.
    /// </summary>
    property Images: TImageList read FImages write SetImages;
    /// <summary>Size preset (default bsCustom). Small/Medium/Large apply height and font.</summary>
    property Size: TButtonSize read FSize write SetSize default bsCustom;

    /// <summary>
    ///   Occurs when the selection changes. <see cref="SelectedIndex"/> already has the new value.
    /// </summary>
    property OnChange: TNotifyEvent read FOnChange write FOnChange;
  end;

  /// <summary>Corner to attach the badge to.</summary>
  TBadgeCorner = (
    bacTopRight,
    bacTopLeft,
    bacBottomRight,
    bacBottomLeft
  );

  /// <summary>
  ///   Badge: a small circle/pill component showing a notification count or a short status. Follows the theme.
  /// </summary>
  /// <remarks>
  ///   When attached to another control with <see cref="TBadge.AttachTo"/>, it is placed automatically overlapping
  ///   that corner (it must have the same <c>Parent</c> as the target).
  /// </remarks>
  [ComponentPlatforms(pfidWindows)]
  TBadge = class(TCustomControl, IAccessibleControl)
  private
    FApplyingSize: Boolean;
    FAttachCorner: TBadgeCorner;
    FAttachOffsetX: Integer;
    FAttachOffsetY: Integer;
    FAttachTo: TControl;
    FBadgeColor: TColor;
    FLangKey: string;
    FSize: TButtonSize;
    FUseAccentColor: Boolean;

    procedure CMTextChanged(var AMsg: TMessage); message CM_TEXTCHANGED;
    procedure SetAttachCorner(AValue: TBadgeCorner);
    procedure SetAttachOffsetX(AValue: Integer);
    procedure SetAttachOffsetY(AValue: Integer);
    procedure SetAttachTo(AValue: TControl);
    procedure SetBadgeColor(AValue: TColor);
    procedure SetLangKey(const AValue: string);
    procedure SetSize(AValue: TButtonSize);
    procedure SetUseAccentColor(AValue: Boolean);
  protected
    procedure ApplyLanguage; override;
    procedure ApplySizeMetrics;
    procedure ChangeScale(M, D: Integer; isDpiChange: Boolean); override;
    procedure DoPaintD2D(ACanvas: TD2DCanvas); override;
    /// <summary>Sizes the badge again when the font changes.</summary>
    /// <remarks>
    ///   Warning: the badge width and height come from the text (<c>AutoSize</c>: the height is the font height and
    ///   the width is the measured caption). The default implementation of the ancestor only repaints, so without
    ///   this hook the badge stays at the old size when the font grows and the digits overflow.
    /// </remarks>
    procedure MetricsChanged; override;
    procedure Notification(AComponent: TComponent; AOperation: TOperation); override;
  public
    /// <summary>Puts the text passed by <c>AddControl&lt;T&gt;</c> into the caption.</summary>
    /// <param name="AValue">Text to show.</param>
    /// <returns>Always True.</returns>
    /// <remarks>
    ///   Warning: the ancestor <c>TCustomControl</c> answers that it takes no text; without the override,
    ///   <c>AddControl</c> raises <c>EControlError</c> saying it does not take text.
    /// </remarks>
    function  SetDisplayText(const AValue: string): Boolean; override;
    /// <summary>
    ///   Places the badge again according to the current position of the <see cref="AttachTo"/> target.
    ///   Call it after moving the target by code.
    /// </summary>
    procedure UpdateAttachPosition;
    constructor Create(AOwner: TComponent); override;

    /// <summary>
    ///   Automatic sizing. Updates Width to fit the caption.
    /// </summary>
    procedure AutoSize;
    /// <summary>Moves the bounds, and if it has an attached target, fits it to that corner again.</summary>
    procedure SetBounds(ALeft, ATop, AWidth, AHeight: Integer); override;

    // IAccessibleControl: UIA text (exposes the caption as Name/Value).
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
  published
    /// <summary>
    ///   Target control this badge is attached to (button, label and so on). When set, it is placed automatically
    ///   overlapping a corner of that control.
    /// </summary>
    /// <remarks>
    ///   Warning: it must be in the same parent as the target (they overlap as siblings). If the target has a
    ///   parent, the badge is moved to the same parent.
    ///   If the target moves at runtime, the badge does not follow automatically: anchors are set to the target
    ///   corner so it follows a parent resize, but if the target itself was moved by code, call
    ///   <see cref="UpdateAttachPosition"/>.
    /// </remarks>
    property AttachTo: TControl read FAttachTo write SetAttachTo;
    /// <summary>Corner to attach to. Top right by default.</summary>
    property AttachCorner: TBadgeCorner read FAttachCorner write SetAttachCorner default bacTopRight;
    /// <summary>Horizontal offset from the corner (px). Positive is outward.</summary>
    property AttachOffsetX: Integer read FAttachOffsetX write SetAttachOffsetX default 0;
    /// <summary>Vertical offset from the corner (px). Positive is outward.</summary>
    property AttachOffsetY: Integer read FAttachOffsetY write SetAttachOffsetY default 0;
    /// <summary>
    ///   Badge background color. Used when UseAccentColor is False.
    /// </summary>
    property BadgeColor: TColor read FBadgeColor write SetBadgeColor default $0000FF;
    /// <summary>
    ///   Badge text (a number or short text)
    /// </summary>
    property Caption;
    /// <summary>
    ///   Localization key
    /// </summary>
    property LangKey: string read FLangKey write SetLangKey;
    /// <summary>
    ///   If True, Theme.Accent is used as the background color.
    /// </summary>
    property UseAccentColor: Boolean read FUseAccentColor write SetUseAccentColor default True;
    /// <summary>Size preset (default bsCustom). Small/Medium/Large apply the font size.</summary>
    property Size: TButtonSize read FSize write SetSize default bsCustom;
  end;

var
  /// <summary>
  ///   Whether a button widens by itself enough to hold its caption. The default is True.
  /// </summary>
  /// <remarks>
  ///   Warning: for buttons made in code the caller ends up estimating the width, and if the estimate is short the
  ///   text is silently cut to '…' (a defect repeated in this repository). Every time the caption is set, it is
  ///   measured with <c>PreferredWidth</c> and widened only when short; it is never narrowed, so screens that
  ///   already display well are unchanged.
  ///   <para>It is not touched while reading from a form file (<c>csLoading</c>): the width set by the designer comes
  ///   first. After reading (<c>Loaded</c>) it is measured once more and widened only when a longer translation
  ///   gets cut off.</para>
  ///   <para>Set this to False on screens where the width must be fixed exactly.</para>
  /// </remarks>
  ButtonAutoFitCaption: Boolean = True;

/// <summary>Returns a common width (px) that fits several buttons to the widest one.</summary>
/// <param name="AButtons">Buttons standing in the same row or screen.</param>
/// <param name="AMinWidth">Lower limit (px). Keeps a two-character caption from becoming too narrow.</param>
/// <returns>The width to give all of them.</returns>
/// <remarks>
///   Warning: different widths per caption break the consistency of the screen: with "Add" and "Delete" side by
///   side, the buttons are uneven by the number of characters. Fitting to the widest is a common convention, and
///   it follows automatically when translation changes the number of characters.
///   Warning: it only returns the width and does not move anything. Some layouts, such as right alignment, can
///   compute x only after the width is known, so setting <c>Width</c> here would disagree with the caller's
///   calculation.
/// </remarks>
function UniformButtonWidth(const AButtons: array of TButton;
  AMinWidth: Integer = 0): Integer;

resourcestring
  { Warning: match the values of the shared keys 'btn.ok'/'btn.cancel' in lang\ui\ko.lang (which come from the
    Vcl.SettingsForm defaults). The compiled defaults here are a fallback used only when the key is absent, so if
    they differ, the shortcut marking of the caption varies with whether the lang file exists. }
  SButtonKindOkDefault = '확인(&O)';
  SButtonKindCancelDefault = '취소(&C)';
  SButtonKindYesDefault = '예';
  SButtonKindNoDefault = '아니요';
  SButtonKindCloseDefault = '닫기';
  SButtonKindSaveDefault = '저장';
  SButtonKindDeleteDefault = '삭제';
  SButtonKindAddDefault = '추가';
  SButtonKindEditDefault = '편집';
  SButtonKindApplyDefault = '적용';
  SButtonKindRefreshDefault = '새로고침';
  SButtonKindExportDefault = '내보내기';
  SButtonKindSearchDefault = '검색';
  SButtonKindCopyDefault = '복사';
  SButtonKindSettingsDefault = '설정';
  SButtonKindHelpDefault = '도움말';
  SButtonConfirmAgain = '한번 더 눌러 진행';

implementation

{$REGION 'uses'}
uses
  System.Generics.Collections,
  Vcl.ButtonRender,
  Vcl.Color,
  Vcl.Themes,
  Vcl.UIAutomation,   { UIA_*PropertyId · ExpandCollapseState_* }
  System.Lang,
  Vcl.Forms,
  Vcl.Validator;
{$ENDREGION}

type
  { 단추의 ImageIndex 가 액션의 것과 같은 동안만 액션을 따른다(델파이의 TToolButtonActionLink·TSpeedButtonActionLink) }
  TFlatActionLink = class(TControlActionLink)
  protected
    procedure ImagesChanged; override;
    function  IsImageIndexLinked: Boolean; override;
    procedure SetImageIndex(Value: Integer); override;
  end;

  TPushActionLink = class(TControlActionLink)
  protected
    function  IsImageIndexLinked: Boolean; override;
    procedure SetImageIndex(Value: Integer); override;
  end;

procedure TFlatActionLink.ImagesChanged;
begin
  TFlatButton(FClient).ActionImagesChanged;
end;

function TFlatActionLink.IsImageIndexLinked: Boolean;
begin
  Result := inherited and (Action is TCustomAction) and
    (TFlatButton(FClient).ImageIndex = TCustomAction(Action).ImageIndex);
end;

procedure TFlatActionLink.SetImageIndex(Value: Integer);
begin
  if IsImageIndexLinked then
    TFlatButton(FClient).ImageIndex := Value;
end;

function TPushActionLink.IsImageIndexLinked: Boolean;
begin
  Result := inherited and (Action is TCustomAction) and
    (TCustomButton(FClient).ImageIndex = TCustomAction(Action).ImageIndex);
end;

procedure TPushActionLink.SetImageIndex(Value: Integer);
begin
  if IsImageIndexLinked then
    TCustomButton(FClient).ImageIndex := Value;
end;


var
  { SC 폼이 아닌 폼의 단추가 쓰는 검증기 — 말풍선을 쥐고 있어 바로 풀면 말풍선이 함께 사라진다. }
  GButtonValidator: TValidator;

function UniformButtonWidth(const AButtons: array of TButton;
  AMinWidth: Integer): Integer;
begin
  Result := AMinWidth;

  for var I := Low(AButtons) to High(AButtons) do
  begin
    if not Assigned(AButtons[I]) then
    begin
      Continue;
    end;

    var LWanted := AButtons[I].PreferredWidth;
    if LWanted > Result then
    begin
      Result := LWanted;
    end;
  end;
end;

const
  CPadH = 6;
  CDropdownArrowW = 12;
  { what DrawDropChevron takes at the right: the chevron and its margin }
  CDropdownChevronW = 20;

{ ---- Helpers ---- }

/// <summary>상태 하나에 해당하는 버튼 배경색(전환 애니메이션이 이전 상태 색을 얻을 때 쓴다).</summary>
function BtnBgColorForState(AState: TControlStyleState): TColor; forward;

/// <summary>상태별 눌림/호버 오버레이 세기(0=없음). 전환 중에는 이 값을 보간한다.</summary>
/// <remarks>
///   주의: <b>색뿐 아니라 이 세기도 함께 흘러야</b> 부드럽다. 색만 섞으면 오버레이가 뚝 나타났다
///   사라져 전환이 반쯤만 되는 느낌이 된다.
/// </remarks>
function BtnOverlayAlpha(AState: TControlStyleState): Single;
begin
  case AState of
    ssPressed:
      begin
        Result := 0.8;
      end;
    ssHover:
      begin
        Result := 0.5;
      end;
  else
    Result := 0;
  end;
end;

function ResolveButtonState(AEnabled, APressed, AHot: Boolean): TControlStyleState;
begin
  if not AEnabled then
  begin
    Result := ssDisabled;
  end
  else
  if APressed then
  begin
    Result := ssPressed;
  end
  else
  if AHot then
  begin
    Result := ssHover;
  end
  else
  begin
    Result := ssNormal;
  end;
end;

function BtnBgColor(AHot, APressed, AEnabled: Boolean): TColor;
var
  LDelta: Integer;
begin
  LDelta := IfThen(IsDarkTheme, 1, -1);

  if not AEnabled then
    Result := Theme('bg')
  else
  if APressed then
    Result := Theme('button.pressed')
  else
  if AHot then
    Result := Theme('button.bg').AdjustBrightness(18 * LDelta)
  else
    Result := Theme('bg');
end;

function BtnFgColor(AEnabled: Boolean): TColor;
begin
  if not AEnabled then
    Result := Theme('text.secondary')
  else
    Result := Theme('text');
end;

function BtnBgColorForState(AState: TControlStyleState): TColor;
begin
  Result := BtnBgColor(AState = ssHover, AState = ssPressed, AState <> ssDisabled);
end;

{$REGION 'TSpeedButton'}

constructor TCustomSpeedButton.Create(AOwner: TComponent);
begin
  inherited;

  FGlyph := TBitmap.Create;
  FGlyph.OnChange := GlyphChanged;
  FNumGlyphs := 1;
  FGlyphPartIndex := -1;
  FMargin := -1;
  FSpacing := SPEED_SPACING_DEFAULT;

  ControlStyle := ControlStyle + [csOpaque];
  { 델파이처럼: 눌러도 치던 칸의 포커스와 선택이 그대로다 }
  TabStop := False;
  FIconSize := 16;
  Width := 28;
  Height := 24;
end;

destructor TCustomSpeedButton.Destroy;
begin
  FreeAndNil(FGlyph);
  FreeAndNil(FGlyphPart);

  inherited;
end;

function TCustomSpeedButton.CurrentState: TButtonState;
begin
  if not Enabled then
    Result := bsDisabled
  else if FDown then
    Result := bsExclusive
  else if Pressed then
    Result := bsDown
  else
    Result := bsUp;
end;

procedure TCustomSpeedButton.MouseDown(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer);
begin
  inherited;

  FState := CurrentState;
end;

procedure TCustomSpeedButton.MouseUp(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer);
begin
  inherited;

  FState := CurrentState;
end;

procedure TCustomSpeedButton.SetNumGlyphs(AValue: TNumGlyphs);
begin
  if FNumGlyphs <> AValue then
  begin
    FNumGlyphs := AValue;
    FGlyphPartIndex := -1;
    PictureChanged;
  end;
end;

function TCustomSpeedButton.FocusWithoutTabStop: Boolean;
begin
  Result := False;
end;

function TCustomSpeedButton.AcceptsActionPicture: Boolean;
begin
  Result := not IsOwnIconName(FIconName) and Assigned(FGlyph) and FGlyph.Empty;
end;

function TCustomSpeedButton.ShowsGlyph: Boolean;
begin
  Result := (FIconName = '') and Assigned(FGlyph) and not FGlyph.Empty and
    ((ImageSource = nil) or not ImageSource.IsValidIndex(PictureIndex));
end;

function TCustomSpeedButton.GlyphPicture: TBitmap;
begin
  Result := FGlyph;
  if (FNumGlyphs = 1) or FGlyph.Empty or (FGlyph.Width mod FNumGlyphs <> 0) then
  begin
    Exit;
  end;

  var LPart := Ord(CurrentState);
  if LPart >= FNumGlyphs then
  begin
    LPart := 0;
  end;

  if not Assigned(FGlyphPart) or (FGlyphPartIndex <> LPart) then
  begin
    if not Assigned(FGlyphPart) then
    begin
      FGlyphPart := TBitmap.Create;
    end;

    var LPartWidth := FGlyph.Width div FNumGlyphs;
    var LHeight := FGlyph.Height;
    if FGlyph.PixelFormat = pf32bit then
    begin
      { 알파가 실렸을 수 있다 — 화소를 그대로 옮긴다(GDI 로 옮기면 알파가 0 으로 남는다). }
      FGlyphPart.PixelFormat := pf32bit;
      FGlyphPart.SetSize(LPartWidth, LHeight);
      FGlyphPart.AlphaFormat := FGlyph.AlphaFormat;
      for var I := 0 to LHeight - 1 do
      begin
        Move((PCardinal(FGlyph.ScanLine[I]) + LPart * LPartWidth)^, FGlyphPart.ScanLine[I]^,
          LPartWidth * SizeOf(Cardinal));
      end;
    end
    else
    begin
      FGlyphPart.PixelFormat := pf24bit;
      FGlyphPart.SetSize(LPartWidth, LHeight);
      FGlyphPart.Canvas.CopyRect(Rect(0, 0, LPartWidth, LHeight), FGlyph.Canvas,
        Rect(LPart * LPartWidth, 0, (LPart + 1) * LPartWidth, LHeight));
    end;
    FGlyphPartIndex := LPart;
  end;

  Result := FGlyphPart;
end;

procedure TCustomSpeedButton.ApplyLanguage;
begin
  if FLangKey <> '' then
  begin
    Caption := SLang(FLangKey);
  end;
end;

function TCustomSpeedButton.ButtonCaption: string;
begin
  Result := Caption;
end;

const
  { what DrawTextRect keeps free on each side of a caption beside its picture (its own pixels, no zoom) }
  SPEED_TEXT_PADDING = 4;

function TCustomSpeedButton.CaptionPadding: Integer;
begin
  Result := SPEED_TEXT_PADDING;
end;

function TCustomSpeedButton.EdgeMargin(APadding: Integer): Integer;
begin
  Result := Sc(if FMargin < 0 then APadding else FMargin);
end;

function TCustomSpeedButton.PictureSpacing: Integer;
begin
  Result := Sc(if FSpacing < 0 then SPEED_SPACING_DEFAULT else FSpacing);
end;

procedure TCustomSpeedButton.PlaceCaption(APicture, AEnd, ARight: Integer; out APictureLeft: Integer; out AText: TRect;
  out APadding: Integer);
begin
  var LLeft := EdgeMargin(CPadH);
  var LGap := if APicture > 0 then PictureSpacing else 0;
  var LRight := ARight;
  APadding := SPEED_TEXT_PADDING;

  var LExcess := LLeft + APicture + LGap + D2D.TextWidth(Caption) + 2 * SPEED_TEXT_PADDING + LRight - AEnd;
  if LExcess > 0 then
  begin
    APadding := 0;
    Inc(LGap, SPEED_TEXT_PADDING);
    Inc(LRight, SPEED_TEXT_PADDING);
    { a Margin that was set stays }
    var LSet := 0;
    if FMargin >= 0 then
      GiveUpPadding(LExcess, LSet, LGap, LRight)
    else
      GiveUpPadding(LExcess, LLeft, LGap, LRight);
  end;

  APictureLeft := LLeft;
  AText := Rect(LLeft + APicture + LGap, 0, AEnd - LRight, Height);
end;

function TCustomSpeedButton.CaptionAlignment(APicture: Boolean): TAlignment;
begin
  Result := if APicture and (FSpacing < 0) then taCenter else taLeftJustify;
end;

procedure TCustomSpeedButton.SetMargin(AValue: Integer);
begin
  AValue := Max(-1, AValue);
  if FMargin <> AValue then
  begin
    FMargin := AValue;
    PictureChanged;
  end;
end;

procedure TCustomSpeedButton.SetSpacing(AValue: Integer);
begin
  AValue := Max(-1, AValue);
  if FSpacing <> AValue then
  begin
    FSpacing := AValue;
    PictureChanged;
  end;
end;

function TCustomSpeedButton.PreferredWidth: Integer;
const
  CPadH = 6;      { Paint 와 같은 값 — 여기서 어긋나면 잰 폭이 그리는 폭과 달라진다 }
begin
  { 주의: 자기 D2D 는 화면에 붙기 전에는 없다. 그때 현재 Width 를 돌려주면 "폭을 물었는데 지금
    폭을 돌려주는" 셈이라 아무것도 고쳐지지 않는다 — 배치는 보통 표시 전에 하므로 재기
    전용 캔버스를 만들어서라도 잰다(TButton.PreferredWidth 와 같은 처방).
    주의: 그래서 "캔버스가 없으면 현재 Width" 로 물러나는 경로가 <b>없다</b> — 처음에 Width 를
    넣어 두면 어느 경로로도 쓰이지 않는 죽은 대입이 된다(H2077). }
  var LCanvas := D2D;
  var LTemp: TD2DCanvas := nil;
  try
    if LCanvas = nil then
    begin
      LTemp := TD2DCanvas.Create;
      LTemp.PPI := CurrentPPI;   { 주의: 재는 배율과 그리는 배율을 맞춘다 — 갈리면 상자가 글자보다 작게 잡힌다 }
      LCanvas := LTemp;
    end;

    { 주의: Paint 와 같은 Sc() 로 올린다 — MulDiv 는 앱 줌을 모르므로 줌에서 잰 폭과 그린 폭이 갈린다. }
    var LPads := Sc(CPadH) + (if FIconPosition = ipTop then Sc(CPadH) else EdgeMargin(CPadH));
    var LGap := PictureSpacing;
    var LWidth := LPads;

    { 아이콘이 있으면 그 폭과 간격을 더한다 — Paint 의 셋(Images·IconName·Glyph) 중
      하나라도 있으면 자리를 차지한다. }
    if (ImageSource <> nil) and ImageSource.IsValidIndex(PictureIndex) then
    begin
      Inc(LWidth, Sc(FIconSize) + LGap);
    end
    else
    if FIconName <> '' then
    begin
      Inc(LWidth, Sc(FIconSize) + LGap);
    end
    else
    if Assigned(FGlyph) and not FGlyph.Empty then
    begin
      Inc(LWidth, GlyphPicture.Width + LGap);
    end;

    var LCaption := ButtonCaption;
    if LCaption <> '' then
    begin
      LCanvas.SetFont(Font.Name, Font.Size);

      { 그림이 캡션 위에 있으면 둘 중 넓은 쪽이 폭이다 }
      if FIconPosition = ipTop then
      begin
        LWidth := LPads + Max(LWidth - LPads - LGap, LCanvas.TextWidth(LCaption));
      end
      else
      begin
        Inc(LWidth, LCanvas.TextWidth(LCaption) + 2 * CaptionPadding);
      end;
    end;

    Result := LWidth;
  finally
    LTemp.Free;
  end;
end;

procedure TCustomSpeedButton.DoPaintD2D(ACanvas: TD2DCanvas);
begin
  // a flat look keeps its corners square, except where this button's own radius (the property, or a style sheet's
  // border-radius) asks for round ones
  var LSquare := BeginStyledCorners(ResolvedStyle(ssNormal).Radius);
  try
    FState := CurrentState;
    PaintSpeedButtonD2D(ACanvas);
  finally
    EndStyledCorners(LSquare);
  end;
end;

procedure TCustomSpeedButton.PaintSpeedButtonD2D(ACanvas: TD2DCanvas);
var
  LBg, LFg: TColor;
  LX: Integer;
begin
  LBg := BtnBgColor(Hot, Pressed, Enabled);
  LFg := BtnFgColor(Enabled);

  { 주의: 상태 전환 중이면 이전 상태 색과 섞는다 — 마우스를 올리고 내릴 때 색이 흐른다. }
  if StateBlend < 1 then
  begin
    LBg := BlendStateColor(BtnBgColorForState(PrevVisualState), LBg);
  end;

  var LStyle := ResolvedStyle(ButtonState);

  { 기본 box 배경(미지정 시 BtnBgColor 평소색 = 회귀 0) }
  var LBaseBg: TColor;
  if ResolveStyleColor(LStyle.Bg, BtnBgColor(False, False, True), LBaseBg) then
  begin
    D2D.Clear(LBaseBg);
  end;

  { 눌림/호버 오버레이 — 본체 배경(LStyle.Bg)과는 다른 두 번째 배경이라 전용 파트(::box)로
    분리(TSwitch 선례와 동일 판단 — Vcl.StyleDefaults.pas 46-50줄이 문서화한 함정).
    본체에 bg 규칙을 걸면 오버레이까지 같은 색으로 덮여 호버·눌림 피드백이 사라진다.
    스타일 미지정 시 기존 LBg 그대로(회귀 0). }
  var LOverlayStyle := ResolvedPartStyle('box', ButtonState);
  var LOverlay: TColor;
  if ResolveStyleColor(LOverlayStyle.Bg, LBg, LOverlay) then
  begin
    { radius 는 전역 노브(테마 radius.md)를 따른다 — 숫자를 박으면 테마를 바꿔도 안 따라온다 }
    var LOvRadius := ControlRadius(LStyle.Radius, FCurrentPPI);

    { 주의: 세기도 함께 흐르게 한다 — 색만 섞고 이 값을 단계로 두면 오버레이가 뚝 나타났다
      사라져 전환이 반쯤만 된 느낌이 난다. }
    var LOvAlpha := BtnOverlayAlpha(ButtonState);
    if StateBlend < 1 then
    begin
      LOvAlpha := LerpSingle(BtnOverlayAlpha(PrevVisualState), LOvAlpha, StateBlend);
    end;

    if LOvAlpha > 0.01 then
    begin
      D2D.FillRoundRect(Rect(1, 1, Width - 1, Height - 1), LOvRadius, LOverlay, LOvAlpha);
    end;

    { 주의: 토글로 켜진 단추(Down)는 마우스가 떠난 뒤에도 켜진 줄 알아야 한다 — 눌린 바탕색만으로는
      바탕과 거의 같은 테마가 있어(밝은 테마의 옅은 회색) 테두리를 함께 그린다. }
    if FDown and Enabled then
    begin
      D2D.DrawRoundRectOutline(Rect(1, 1, Width - 1, Height - 1), LOvRadius, Theme('border.strong'), 1.0, 1.0);
    end;
  end;

  { 주의: CPadH·IconSize·간격은 96DPI 논리값이다 — PreferredWidth 와 같은 Sc() 로 올려야 잰 폭과 그린 폭이 맞는다. }
  LX := EdgeMargin(CPadH);
  var LIconPx := Sc(FIconSize);

  { 그림 하나 — Images/ImageIndex 우선, 미지정 시 IconName(레지스트리), 그것도 없으면 Glyph.
    Glyph 는 옛 폼 호환 경로다 — 원본 크기 그대로(늘리면 계단이 진다). }
  var LImageKind := 0;
  var LIcon: TSvgIcon := nil;
  var LImageWidth := 0;
  var LImageHeight := 0;

  if Assigned(ImageSource) and ImageSource.IsValidIndex(PictureIndex) then
  begin
    LImageKind := 1;
    LImageWidth := LIconPx;
    LImageHeight := LIconPx;
  end
  else
  if FIconName <> '' then
  begin
    LIcon := SvgIcons.Get(FIconName);
    if LIcon <> nil then
    begin
      LImageKind := 2;
      LImageWidth := LIconPx;
      LImageHeight := LIconPx;
    end;
  end
  else
  if (FGlyph <> nil) and (FGlyph.Width > 0) and (FGlyph.Height > 0) then
  begin
    LImageKind := 3;
    LImageWidth := GlyphPicture.Width;
    LImageHeight := FGlyph.Height;
  end;

  var LGap := if LImageKind <> 0 then PictureSpacing else 0;

  if Caption = '' then
  begin
    { 캡션이 없으면 그림을 가로 가운데에(델파이의 그림만 있는 단추) — 왼쪽에 붙으면 넓은 단추에서 치우쳐 보인다.
      Margin 을 정했으면 그림이 있는 쪽 가장자리에서 그만큼 }
    if LImageKind <> 0 then
    begin
      var LLeft := (Width - LImageWidth) div 2;
      var LTop := (Height - LImageHeight) div 2;
      if FMargin >= 0 then
        case FIconPosition of
          ipRight: LLeft := Width - LX - LImageWidth;
          ipTop: LTop := LX;
        else
          LLeft := LX;
        end;
      DrawSpeedImage(LImageKind, LIcon, LLeft, LTop, LIconPx, LFg);
    end;
  end
  else
  begin
    { 캡션 — 폰트/색 스타일 적용(미지정 시 기존 유지) }
    D2D.SetFont(Font.Name, Font.Size);
    StyleApplyFont(LStyle);

    var LTextDraw: Boolean;
    var LTextCol := StyleTextColor(LStyle, LFg, LTextDraw);
    var LTextRect: TRect;
    var LTextAlign := CaptionAlignment(LImageKind <> 0);
    { 옆으로 놓인 캡션은 기본 안쪽 여백(4px) 그대로다. 위아래로 놓일 때와 자리가 모자랄 때만 여백 없이 }
    var LTextPadding := SPEED_TEXT_PADDING;

    case FIconPosition of
      ipRight:
        begin
          { 캡션 바로 뒤에 그림 — 캡션이 넘치면 그림은 오른쪽 끝에 두고 캡션을 줄인다 }
          var LPad := Sc(CPadH);
          { 모자라면 여백과 사이부터 줄인다(정한 Margin 은 그대로) }
          var LExcess := LPad + D2D.TextWidth(Caption) + 2 * SPEED_TEXT_PADDING + LGap + LImageWidth + LX - Width;
          if LExcess > 0 then
          begin
            LTextPadding := 0;
            Inc(LPad, SPEED_TEXT_PADDING);
            var LSet := 0;
            { without a picture what is right of the caption is the margin }
            Inc(LGap, SPEED_TEXT_PADDING);
            if FMargin >= 0 then
              GiveUpPadding(LExcess, LPad, LGap, LSet)
            else
              GiveUpPadding(LExcess, LPad, LGap, LX);
          end;
          var LImageX := Width - LX - LImageWidth;
          if (FMargin < 0) and (FSpacing >= 0) and (LExcess <= 0) then
            LImageX := Min(LPad + D2D.TextWidth(Caption) + 2 * SPEED_TEXT_PADDING + LGap, LImageX);
          LImageX := Max(LImageX, LPad);
          LTextRect := Rect(LPad, 0, if LImageKind <> 0 then LImageX - LGap else Width - LX - (if LExcess > 0 then LGap else 0),
            Height);
          { Margin holds the picture (without one the caption) at the right edge: the caption goes with it }
          if (FMargin >= 0) and (LTextAlign = taLeftJustify) then
            LTextAlign := taRightJustify;

          if LImageKind <> 0 then
          begin
            DrawSpeedImage(LImageKind, LIcon, LImageX, (Height - LImageHeight) div 2, LIconPx, LFg);
          end;
        end;

      ipTop:
        begin
          { 그림 위·캡션 아래, 둘을 한 덩어리로 세로 가운데 }
          var LTextHeight := D2D.TextHeight(Caption);
          var LGroupTop := if FMargin >= 0 then LX else Max(0, (Height - (LImageHeight + LGap + LTextHeight)) div 2);
          { Spacing = -1: the caption in the middle of what is under the picture }
          if (LImageKind <> 0) and (FSpacing < 0) then
          begin
            LTextHeight := Max(LTextHeight, Height - LGroupTop - LImageHeight);
            LGap := 0;
          end;

          if LImageKind <> 0 then
          begin
            DrawSpeedImage(LImageKind, LIcon, (Width - LImageWidth) div 2, LGroupTop, LIconPx, LFg);
          end;

          LTextRect := Rect(0, LGroupTop + LImageHeight + LGap, Width, LGroupTop + LImageHeight + LGap + LTextHeight);
          LTextAlign := taCenter;
          LTextPadding := 0;
        end;
    else
      begin
        PlaceCaption(LImageWidth, Width, Sc(CPadH), LX, LTextRect, LTextPadding);
        if LImageKind <> 0 then
        begin
          DrawSpeedImage(LImageKind, LIcon, LX, (Height - LImageHeight) div 2, LIconPx, LFg);
        end;
      end;
    end;

    if LTextDraw then
    begin
      D2D.DrawTextRect(LTextRect, Caption, LTextAlign, LTextCol, 1.0, LTextPadding);
    end;
  end;

  DrawFocusIndicator(ClientRect, LFg);
end;

procedure TCustomSpeedButton.DrawSpeedImage(AKind: Integer; AIcon: TSvgIcon; AX, AY, AIconPx: Integer; AFg: TColor);
begin
  case AKind of
    1:
      ImageSource.DrawState(D2D, PictureIndex, AX, AY, AIconPx, AFg, Enabled);
    2:
      AIcon.DrawState(D2D, AX, AY, AIconPx, AFg, Enabled);
    3:
      { 알파를 실은 그림(폼의 file("a.bmp") 로 읽은 32비트)은 알파대로 }
      begin
        var LPicture := GlyphPicture;
        if (LPicture.PixelFormat = pf32bit) and (LPicture.AlphaFormat <> afIgnored) then
          D2D.DrawBitmapAlpha(LPicture, Rect(AX, AY, AX + LPicture.Width, AY + LPicture.Height))
        else
          D2D.DrawBitmap(LPicture, Rect(AX, AY, AX + LPicture.Width, AY + LPicture.Height));
      end;
  end;
end;

procedure TToggleButton.ActionChange(Sender: TObject; CheckDefaults: Boolean);
begin
  inherited;

  if not (Sender is TCustomAction) then
  begin
    Exit;
  end;

  { 캡션은 건드리지 않는다 — 이 컨트롤은 TextOn/TextOff 로 그리므로 액션 캡션을 얹으면
    켬/끔 문구가 사라진다. 액션과 묶을 값은 체크 상태다. }
  Checked := TCustomAction(Sender).Checked;
end;

procedure TCustomSpeedButton.ActionChange(Sender: TObject; CheckDefaults: Boolean);
begin
  inherited;

  if not (Sender is TCustomAction) then
  begin
    Exit;
  end;

  var LAct := TCustomAction(Sender);
  { 새 액션의 그림이 옛 Glyph 를 대신한다(델파이와 같다). 폼을 읽는 동안에는 폼의 Glyph 가 남는다 }
  if not CheckDefaults and not FollowingAction and (FImages = nil) and not FGlyph.Empty and Assigned(FActionImages) and
    FActionImages.IsValidIndex(LAct.ImageIndex) and TakesActionImages then
  begin
    Glyph := nil;
  end;

  if (LAct.ImageName <> '') and (not CheckDefaults or (IconName = '')) then
  begin
    IconName := LAct.ImageName;
  end;

  { 토글 그룹 버튼은 액션의 체크를 눌림 상태로 따른다. }
  if GroupIndex <> 0 then
  begin
    Down := LAct.Checked;
  end;
end;

procedure TCustomSpeedButton.DoClick;
begin
  if not EditFinished(Action) then
  begin
    Exit;
  end;

  { 토글 그룹이면 누를 때마다 상태를 뒤집는다 — 표준 TSpeedButton 과 같은 규칙:
    안 눌려 있으면 누르고, 눌려 있으면 AllowAllUp 일 때만 푼다. }
  if FGroupIndex <> 0 then
  begin
    if not FDown then
    begin
      SetDown(True);
    end
    else
    if FAllowAllUp then
    begin
      SetDown(False);
    end;
  end;

  inherited;
end;

function TCustomSpeedButton.GetPressed: Boolean;
begin
  { 토글로 눌린 상태도 "눌린 모습"이다 — 손을 떼도 유지된다. }
  Result := inherited or FDown;
end;

procedure TCustomSpeedButton.SetDown(AValue: Boolean);
begin
  if FDown = AValue then
  begin
    Exit;
  end;

  FDown := AValue;
  FState := CurrentState;

  { 세우는 방향에서만 형제를 푼다 — 푸는 방향까지 훑으면 서로를 끄며 되돌아온다.
    범위는 같은 Parent + 같은 GroupIndex (표준 VCL·TRadioButton 과 같은 규칙). }
  if FDown and (FGroupIndex <> 0) and (Parent <> nil) then
  begin
    for var I := 0 to Parent.ControlCount - 1 do
    begin
      var LCtrl := Parent.Controls[I];
      if (LCtrl <> Self) and (LCtrl is TCustomSpeedButton) then
      begin
        var LBtn := TCustomSpeedButton(LCtrl);
        if LBtn.FGroupIndex = FGroupIndex then
        begin
          { 주의: 필드에 직접 대입 — 세터를 타면 서로를 풀며 재귀한다. }
          LBtn.FDown := False;
          LBtn.Invalidate;
        end;
      end;
    end;
  end;

  Invalidate;
end;

procedure TCustomSpeedButton.CMTextChanged(var AMsg: TMessage);
begin
  inherited;

  Invalidate;
end;

function TCustomSpeedButton.SetDisplayText(const AValue: string): Boolean;
begin
  Caption := AValue;
  Result := True;
end;

{ Glyph 의 내용이 바뀌었다(Glyph.Assign·LoadFromFile 처럼 속성 객체에 바로 넣은 것도) }
procedure TCustomSpeedButton.GlyphChanged(ASender: TObject);
begin
  FGlyphPartIndex := -1;
  PictureChanged;
end;

procedure TCustomSpeedButton.SetGlyph(AValue: TBitmap);
begin
  { 값을 복사해 보관한다 — .dfm 스트리머가 넘겨 준 비트맵의 수명은 여기 있지 않다. }
  FGlyph.Assign(AValue);
  FGlyphPartIndex := -1;
  PictureChanged;
end;

procedure TCustomSpeedButton.SetIconName(const AValue: string);
begin
  if FIconName <> AValue then
  begin
    FIconName := AValue;
    Invalidate;
  end;
end;

procedure TCustomSpeedButton.SetIconPosition(AValue: TIconPosition);
begin
  if FIconPosition <> AValue then
  begin
    FIconPosition := AValue;
    Invalidate;
  end;
end;

procedure TCustomSpeedButton.SetIconSize(AValue: Integer);
begin
  if AValue < 8 then
    AValue := 8;

  if FIconSize <> AValue then
  begin
    FIconSize := AValue;
    Invalidate;
  end;
end;

procedure TCustomSpeedButton.SetLangKey(const AValue: string);
begin
  FLangKey := AValue;
  ApplyLanguage;
end;

{$ENDREGION}

{$REGION 'TImageButton'}

constructor TImageButton.Create(AOwner: TComponent);
begin
  inherited;

  { 델파이의 TSpeedButton 에는 없는 단추 — 키보드로 닿게 둔다 }
  TabStop := True;
  FIconSize := 20;
  Width := 32;
  Height := 32;
end;

procedure TImageButton.DoPaintD2D(ACanvas: TD2DCanvas);
var
  LBg, LFg: TColor;
  LIconX, LIconY: Integer;
begin
  LBg := BtnBgColor(Hot, Pressed, Enabled);
  LFg := BtnFgColor(Enabled);

  { StyleClass Bg/Fg 지정 시 그 색(미지정이면 기존 BtnBgColor/BtnFgColor = 회귀 0) }
  var LStyle := ResolvedStyle(ButtonState);
  var LBoxBg: TColor;
  ResolveStyleColor(LStyle.Bg, LBg, LBoxBg);
  LBg := LBoxBg;
  var LFgOut: TColor;
  ResolveStyleColor(LStyle.Fg, LFg, LFgOut);
  LFg := LFgOut;

  D2D.Clear(LBg);

  { SVG 아이콘 (캡션 없으면 중앙, 있으면 왼쪽) — Images/ImageIndex 우선, 미지정 시 IconName(레지스트리) }
  var LIcon := ItemIcon(ImageSource, PictureIndex, FIconName);
  var LHasPicture := (LIcon <> nil) or (FIconName <> '');
  var LTextRect: TRect;
  var LTextPadding := 0;
  LIconX := if FMargin < 0 then (Width - Sc(FIconSize)) div 2 else EdgeMargin(CPadH);
  if Caption <> '' then
  begin
    D2D.SetFont(Font.Name, Font.Size);
    PlaceCaption(if LHasPicture then Sc(FIconSize) else 0, Width, Sc(CPadH), LIconX, LTextRect, LTextPadding);
  end;

  if LIcon <> nil then
  begin
    LIconY := (Height - Sc(FIconSize)) div 2;
    LIcon.DrawState(D2D, LIconX, LIconY, Sc(FIconSize), LFg, Enabled);
  end;

  { 캡션 (아이콘 오른쪽에 표시) }
  if Caption <> '' then
  begin
    D2D.DrawTextRect(LTextRect, Caption, CaptionAlignment(LHasPicture), LFg, 1.0, LTextPadding);
  end;

  DrawFocusIndicator(ClientRect, LFg);
end;

{$ENDREGION}

{$REGION 'TMenuButton'}

constructor TMenuButton.Create(AOwner: TComponent);
begin
  inherited;

  { 델파이의 TSpeedButton 에는 없는 단추 — 키보드로 닿게 둔다 }
  TabStop := True;
  Width := 40;
  Height := 24;
end;

procedure TMenuButton.SetDropdownMenu(AValue: TPopupMenu);
begin
  if FDropdownMenu = AValue then
  begin
    Exit;
  end;

  if Assigned(FDropdownMenu) then
  begin
    FDropdownMenu.RemoveFreeNotification(Self);
  end;

  FDropdownMenu := AValue;

  if Assigned(FDropdownMenu) then
  begin
    FDropdownMenu.FreeNotification(Self);
  end;
end;

procedure TMenuButton.Notification(AComponent: TComponent; Operation: TOperation);
begin
  inherited;

  // 연결된 메뉴가 먼저 해제되면 dangling 참조를 끊는다(DoClick 의 Popup UAF 방지)
  if (Operation = opRemove) and (AComponent = FDropdownMenu) then
  begin
    FDropdownMenu := nil;
  end;
end;

procedure TMenuButton.DoClick;
begin
  { 드롭다운 메뉴가 있으면 팝업, 없으면 기본 OnClick }
  if Assigned(FDropdownMenu) then
  begin
    ShowDropdown;
  end
  else
  begin
    inherited;
  end;
end;

procedure TMenuButton.ShowDropdown;
begin
  if not Assigned(FDropdownMenu) then
  begin
    Exit;
  end;

  { 주의: Popup 은 <b>닫힐 때까지 돌아오지 않는다</b>(ShowAt 이 추적 루프다) — 그래서
    앞뒤로 상태를 표시하면 열려 있는 동안 UIA 가 물어볼 때 제대로 답할 수 있다. }
  FDropdownOpen := True;
  NotifyUIAProperty(UIA_ExpandCollapseExpandCollapseStatePropertyId,
    Ord(ExpandCollapseState_Collapsed), Ord(ExpandCollapseState_Expanded));
  try
    var LPt := ClientToScreen(Point(0, Height));
    FDropdownMenu.Popup(LPt.X, LPt.Y);
  finally
    FDropdownOpen := False;
    NotifyUIAProperty(UIA_ExpandCollapseExpandCollapseStatePropertyId,
      Ord(ExpandCollapseState_Expanded), Ord(ExpandCollapseState_Collapsed));
  end;
end;

function TMenuButton.UIAExpanded: Boolean;
begin
  Result := FDropdownOpen;
end;

function TMenuButton.UIAPatterns: TUIAPatterns;
begin
  Result := [upInvoke, upExpandCollapse];
end;

procedure TMenuButton.UIAExpandSelf(const AExpand: Boolean);
begin
  // 확장 = 드롭다운 열기(클릭과 동일 경로). 축소는 메뉴가 스스로 닫히므로 no-op.
  if AExpand and Enabled then
  begin
    DoClick;
  end;
end;

procedure TMenuButton.DoPaintD2D(ACanvas: TD2DCanvas);
var
  LBg, LFg: TColor;
  LX: Integer;
begin
  LBg := BtnBgColor(Hot, Pressed, Enabled);
  LFg := BtnFgColor(Enabled);

  { StyleClass Bg/Fg 지정 시 그 색(미지정이면 기존 BtnBgColor/BtnFgColor = 회귀 0) }
  var LStyle := ResolvedStyle(ButtonState);
  var LBoxBg: TColor;
  ResolveStyleColor(LStyle.Bg, LBg, LBoxBg);
  LBg := LBoxBg;
  var LFgOut: TColor;
  ResolveStyleColor(LStyle.Fg, LFg, LFgOut);
  LFg := LFgOut;

  D2D.Clear(LBg);

  LX := EdgeMargin(CPadH);
  var LIconPx := Sc(FIconSize);

  { SVG 아이콘 — Images/ImageIndex 우선, 미지정 시 IconName(레지스트리) }
  var LListPicture := Assigned(ImageSource) and ImageSource.IsValidIndex(PictureIndex);
  var LIcon: TSvgIcon := nil;
  if not LListPicture and (FIconName <> '') then
    LIcon := SvgIcons.Get(FIconName);
  var LHasPicture := LListPicture or (LIcon <> nil);

  var LTextRect: TRect;
  var LTextPadding := 0;
  if Caption <> '' then
  begin
    D2D.SetFont(Font.Name, Font.Size);
    { with too little room the caption goes as far as the chevron }
    PlaceCaption(if LHasPicture then LIconPx else 0, Width - Sc(CDropdownChevronW),
      Sc(CDropdownArrowW) + Sc(CPadH) - Sc(CDropdownChevronW), LX, LTextRect, LTextPadding);
  end;

  if LListPicture then
    ImageSource.DrawState(D2D, PictureIndex, LX, (Height - LIconPx) div 2, LIconPx, LFg, Enabled)
  else
  if LIcon <> nil then
    LIcon.DrawState(D2D, LX, (Height - LIconPx) div 2, LIconPx, LFg, Enabled);

  { 캡션 }
  if Caption <> '' then
  begin
    D2D.DrawTextRect(LTextRect, Caption, CaptionAlignment(LHasPicture), LFg, 1.0, LTextPadding);
  end;

  { 드롭다운 화살표 — 캐스케이드 밖(범위 밖, unify 후보) }
  DrawDropChevron(D2D, ClientRect, Theme('text.secondary'), CurrentPPI);

  DrawFocusIndicator(ClientRect, LFg);
end;

{$ENDREGION}

{$REGION 'TToggleButton'}

constructor TToggleButton.Create(AOwner: TComponent);
begin
  inherited;

  ControlStyle := ControlStyle + [csOpaque] - [csAcceptsControls];
  FChecked := False;
  Width := 64;
  Height := 28;
end;

procedure TToggleButton.ApplyLanguage;
begin
  if FLangKeyOn <> '' then
    FTextOn := SLang(FLangKeyOn);

  if FLangKeyOff <> '' then
    FTextOff := SLang(FLangKeyOff);

  Invalidate;
end;

procedure TToggleButton.DoClick;
begin
  var LUIAOld := Ord(UIAToggleState);
  FChecked := not FChecked;
  Invalidate;
  { 주의: DoClick 은 SetChecked 를 지나지 않는다 — 세터에만 걸면 사용자 조작을 놓친다. }
  NotifyUIAProperty(UIA_ToggleToggleStatePropertyId, LUIAOld, Ord(UIAToggleState));

  if Assigned(FOnChange) then
  begin
    FOnChange(Self);
  end;
end;

function TToggleButton.SetDisplayText(const AValue: string): Boolean;
begin
  // 글자는 TextOn/TextOff 가 낸다 — 조상처럼 받은 척하지 않는다.
  Result := False;
end;

procedure TToggleButton.DoPaintD2D(ACanvas: TD2DCanvas);
var
  LBg: TColor;
  LFg: TColor;
  LBorder: TColor;
  LText: string;
  LD: TD2DCanvas;
begin
  LD := ACanvas;

  { 상태 산정 — 비활성 > 체크 > 호버 > 일반.
    진짜 토글 버튼: pill/thumb 대신 캡션 있는 둥근 사각 버튼.
    체크 상태는 accent 로 강조(눌린/활성). }
  var LState := ssNormal;
  if not Enabled then
  begin
    LState := ssDisabled;
  end
  else
  if FChecked then
  begin
    LState := ssChecked;
  end
  else
  if Hot then
  begin
    LState := ssHover;
  end;

  var LStyle := ResolvedStyle(LState);

  { 상태별 토큰 폴백 색 산정 }
  if not Enabled then
  begin
    LBg := Theme('button.bg');
    LFg := Theme('text.disabled');
    LBorder := Theme('border.subtle');
  end
  else
  if FChecked then
  begin
    LBg := Theme('accent');
    LFg := Theme('text.inverse');
    LBorder := Theme('accent');
  end
  else
  if Hot then
  begin
    LBg := Theme('button.hover');
    LFg := Theme('text');
    LBorder := Theme('border');
  end
  else
  begin
    LBg := Theme('button.bg');
    LFg := Theme('text');
    LBorder := Theme('border');
  end;

  { 컨트롤 전체 box 배경 클리어(부모색) — 둥근 모서리 바깥 영역 메우기 }
  LD.Clear(ParentBgColor);

  { 배경 박스 — StyleClass Bg 지정 시 그 색, 미지정이면 토큰 폴백 }
  var LBox := ClientRect;
  StyleFillBox(LBox, LStyle, LBg, 4);

  { 테두리 — StyleClass BorderColor 지정 시 그 색, 미지정이면 토큰 폴백 }
  StyleDrawBorder(LBox, LStyle, LBorder, 1.0, 4);

  { 캡션 — 체크 시 TextOn, 아니면 TextOff (둘 중 하나만 비어 있으면 비는 쪽은 공란) }
  if FChecked then
  begin
    LText := FTextOn;
  end
  else
  begin
    LText := FTextOff;
  end;

  if LText <> '' then
  begin
    LD.SetFont(Font.Name, Font.Size);
    StyleApplyFont(LStyle);

    var LTextDraw: Boolean;
    var LTextCol := StyleTextColor(LStyle, LFg, LTextDraw);
    if LTextDraw then
    begin
      LD.DrawTextRect(LBox, LText, taCenter, LTextCol);
    end;
  end;

  { 포커스 — TButton 과 같은 표시(글자색 점선). 컨트롤마다 다르면 그것부터 어색하다. }
  if Focused and Enabled then
  begin
    var LInset := MulDiv(3, FCurrentPPI, 96);
    LD.DrawFocusRect(
      Rect(LBox.Left + LInset, LBox.Top + LInset,
           LBox.Right - LInset, LBox.Bottom - LInset),
      LFg, 0.55);
  end;
end;

procedure TToggleButton.SetChecked(AValue: Boolean);
begin
  if FChecked <> AValue then
  begin
    var LUIAOld := Ord(UIAToggleState);
    FChecked := AValue;
    Invalidate;
    NotifyUIAProperty(UIA_ToggleToggleStatePropertyId, LUIAOld, Ord(UIAToggleState));
  end;
end;

procedure TToggleButton.SetTextOff(const AValue: string);
begin
  if FTextOff <> AValue then
  begin
    FTextOff := AValue;
    Invalidate;
  end;
end;

procedure TToggleButton.SetTextOn(const AValue: string);
begin
  if FTextOn <> AValue then
  begin
    FTextOn := AValue;
    Invalidate;
  end;
end;

function TToggleButton.UIARole: TUIARole;
begin
  Result := urButton;
end;

function TToggleButton.UIAName: string;
begin
  if FChecked then
  begin
    Result := UIACaptionName(FTextOn);
  end
  else
  begin
    Result := UIACaptionName(FTextOff);
  end;
end;

function TToggleButton.UIAValue: string;
begin
  Result := '';
end;

function TToggleButton.UIAPatterns: TUIAPatterns;
begin
  Result := [upToggle];
end;

function TToggleButton.UIAEnabled: Boolean;
begin
  Result := Enabled;
end;

procedure TToggleButton.UIAInvoke;
begin
  // 토글 스위치는 Invoke 패턴 미지원(Toggle 로 노출) — 무동작.
end;

function TToggleButton.UIAToggleState: TUIAToggle;
begin
  if FChecked then
  begin
    Result := utOn;
  end
  else
  begin
    Result := utOff;
  end;
end;

procedure TToggleButton.UIAToggle;
begin
  // 실제 클릭 경로(TButtonControl.MouseUp/KeyDown → DoClick)와 동일하게 디스패치.
  if Enabled then
  begin
    DoClick;
  end;
end;

function TToggleButton.UIAReadOnly: Boolean;
begin
  Result := True;
end;

procedure TToggleButton.UIASetValue(const AValue: string);
begin
  // Value 패턴 미지원(Toggle 로 노출) — 무동작.
end;

function TToggleButton.UIAElements: TUIAElements;
begin
  Result := nil;
end;

procedure TToggleButton.UIAElementInvoke(const AId: Integer);
begin
  // 단일 요소 — 내부 요소 없음.
end;

procedure TToggleButton.UIAElementSelect(const AId: Integer);
begin
  // 단일 요소 — 내부 요소 없음.
end;

procedure TToggleButton.UIAElementExpand(const AId: Integer; AExpand: Boolean);
begin
  // 단일요소 — 확장/축소 개념 없음(no-op).
end;

function TToggleButton.UIASelected: Boolean;
begin
  Result := False;
end;

procedure TToggleButton.UIASelectSelf;
begin
  // 선택 항목형 컨트롤 아님(no-op).
end;

procedure TToggleButton.UIAElementToggle(const AId: Integer);
begin
  // 토글 가능한 내부 요소 없음(no-op).
end;

function TToggleButton.UIARange: TUIARange;
begin
  Result := Default(TUIARange);
end;

procedure TToggleButton.UIARangeSetValue(const AValue: Double);
begin
  // RangeValue 패턴 미지원 — 무동작.
end;

function TToggleButton.UIAExpanded: Boolean;
begin
  Result := False;
end;

procedure TToggleButton.UIAExpandSelf(const AExpand: Boolean);
begin
  // no-op.
end;

const
  CSplitDropW = 30;  // 드롭다운 영역 — chevron(14)+양쪽 여백 확보(구분선이 chevron 에 붙지 않게)

{$ENDREGION}

{$REGION 'TSplitButton'}

constructor TSplitButton.Create(AOwner: TComponent);
begin
  inherited;

  { 델파이의 TSpeedButton 에는 없는 단추 — 키보드로 닿게 둔다 }
  TabStop := True;
  Width := 80;
  Height := 28;
  FHotZone := 0;
end;

function TSplitButton.DropdownLeft: Integer;
begin
  { 주의: 그리기와 구역 히트 판정이 모두 이 값을 쓴다 — 96DPI 논리값이라 여기서 올려야 chevron 이 영역을 넘지 않는다. }
  Result := Width - Sc(CSplitDropW);
end;

procedure TSplitButton.SetDropdownMenu(AValue: TPopupMenu);
begin
  if FDropdownMenu = AValue then
  begin
    Exit;
  end;

  if Assigned(FDropdownMenu) then
  begin
    FDropdownMenu.RemoveFreeNotification(Self);
  end;

  FDropdownMenu := AValue;

  if Assigned(FDropdownMenu) then
  begin
    FDropdownMenu.FreeNotification(Self);
  end;
end;

procedure TSplitButton.Notification(AComponent: TComponent; Operation: TOperation);
begin
  inherited;

  // 연결된 메뉴가 먼저 해제되면 dangling 참조를 끊는다(DoClick 의 Popup UAF 방지)
  if (Operation = opRemove) and (AComponent = FDropdownMenu) then
  begin
    FDropdownMenu := nil;
  end;
end;

procedure TSplitButton.MouseMove(AShift: TShiftState; AX, AY: Integer);
var
  LZone: Integer;
begin
  inherited;

  if AX >= DropdownLeft then
    LZone := 2
  else
    LZone := 1;

  if LZone <> FHotZone then
  begin
    FHotZone := LZone;
    Invalidate;
  end;
end;

procedure TSplitButton.DoClick;
begin
  { 마지막 MouseMove 로 파악된 HotZone 기준으로 드롭다운/메인 분기 }
  if FHotZone = 2 then
  begin
    { 드롭다운 영역 클릭 }
    if Assigned(FDropdownMenu) then
    begin
      ShowDropdown;
    end;
  end
  else
  begin
    { 메인 버튼 클릭 }
    inherited;
  end;
end;

function TSplitButton.UIAPatterns: TUIAPatterns;
begin
  Result := [upInvoke, upExpandCollapse];
end;

procedure TSplitButton.UIAInvoke;
begin
  // Invoke = 메인 액션. DoClick 은 마우스 호버 존(FHotZone)에 따라 분기하므로
  // 그 상태에 의존하지 않도록 메인 액션 경로(베이스 DoClick = OnClick)를 직접 호출한다.
  if Enabled then
  begin
    inherited DoClick;
  end;
end;

procedure TSplitButton.UIAExpandSelf(const AExpand: Boolean);
begin
  // 확장 = 보조 메뉴 열기. 축소는 메뉴가 스스로 닫히므로 no-op.
  if AExpand and Enabled and Assigned(FDropdownMenu) then
  begin
    ShowDropdown;
  end;
end;

procedure TSplitButton.ShowDropdown;
begin
  if not Assigned(FDropdownMenu) then
  begin
    Exit;
  end;

  { 주의: Popup 은 닫힐 때까지 돌아오지 않는다 — 앞뒤로 상태를 표시해 두면 열려 있는
    동안 UIA 가 물어볼 때 제대로 답한다. }
  FDropdownOpen := True;
  NotifyUIAProperty(UIA_ExpandCollapseExpandCollapseStatePropertyId,
    Ord(ExpandCollapseState_Collapsed), Ord(ExpandCollapseState_Expanded));
  try
    var LPt := ClientToScreen(Point(0, Height));
    FDropdownMenu.Popup(LPt.X, LPt.Y);
  finally
    FDropdownOpen := False;
    NotifyUIAProperty(UIA_ExpandCollapseExpandCollapseStatePropertyId,
      Ord(ExpandCollapseState_Expanded), Ord(ExpandCollapseState_Collapsed));
  end;
end;

function TSplitButton.UIAExpanded: Boolean;
begin
  Result := FDropdownOpen;
end;

procedure TSplitButton.DoPaintD2D(ACanvas: TD2DCanvas);
var
  LFg: TColor;
  LDropLeft, LX: Integer;
begin
  LFg := BtnFgColor(Enabled);
  LDropLeft := DropdownLeft;

  { 기본 박스 배경/구분선/Fg — StyleClass 지정 시 그 색(미지정이면 기존 = 회귀 0).
    구역(zone) 호버/눌림 하이라이트는 BtnBgColor 리터럴 그대로(AdjustBrightness
    런타임 연산이라 flat 토큰으로 못 옮긴다 — 그래서 LStyle.Bg 를 여기서 또
    읽지 않는다, 이중 읽기 오염 방지). }
  var LStyle := ResolvedStyle(ButtonState);
  var LBaseBg: TColor;
  ResolveStyleColor(LStyle.Bg, Theme('bg'), LBaseBg);
  var LFgOut: TColor;
  ResolveStyleColor(LStyle.Fg, LFg, LFgOut);
  LFg := LFgOut;

  D2D.Clear(LBaseBg);

  { radius 는 전역 노브를 따른다 }
  var LZoneRadius := ControlRadius(-1, FCurrentPPI);

  { 메인 영역 배경 }
  if Pressed and (FHotZone = 1) then
    D2D.FillRoundRect(Rect(1, 1, LDropLeft, Height - 1), LZoneRadius, BtnBgColor(True, True, True))
  else
  if Hot and (FHotZone = 1) then
    D2D.FillRoundRect(Rect(1, 1, LDropLeft, Height - 1), LZoneRadius, BtnBgColor(True, False, True));

  { 드롭다운 영역 배경 }
  if Pressed and (FHotZone = 2) then
    D2D.FillRoundRect(Rect(LDropLeft, 1, Width - 1, Height - 1), LZoneRadius, BtnBgColor(True, True, True))
  else
  if Hot and (FHotZone = 2) then
    D2D.FillRoundRect(Rect(LDropLeft, 1, Width - 1, Height - 1), LZoneRadius, BtnBgColor(True, False, True));

  { 구분선 }
  var LBorderCol: TColor;
  ResolveStyleColor(LStyle.BorderColor, Theme('border'), LBorderCol);
  D2D.DrawVLine(LDropLeft, Sc(4), Height - Sc(4), LBorderCol);

  LX := EdgeMargin(CPadH);

  { SVG 아이콘 — Images/ImageIndex 우선, 미지정 시 IconName(레지스트리) }
  var LIcon := ItemIcon(ImageSource, PictureIndex, FIconName);
  var LTextRect: TRect;
  var LTextPadding := 0;
  if Caption <> '' then
  begin
    D2D.SetFont(Font.Name, Font.Size);
    PlaceCaption(if LIcon <> nil then Sc(FIconSize) else 0, LDropLeft, Sc(2), LX, LTextRect, LTextPadding);
  end;

  if LIcon <> nil then
  begin
    LIcon.DrawState(D2D, LX, (Height - Sc(FIconSize)) div 2, Sc(FIconSize), LFg, Enabled);
  end;

  { 캡션 }
  if Caption <> '' then
  begin
    D2D.DrawTextRect(LTextRect, Caption, CaptionAlignment(LIcon <> nil), LFg, 1.0, LTextPadding);
  end;

  { 드롭다운 화살표 }
  DrawDropChevron(D2D, Rect(LDropLeft, 0, Width, Height), Theme('text.secondary'), CurrentPPI);

  DrawFocusIndicator(ClientRect, LFg);
end;

{$ENDREGION}

{$REGION 'TIconButton'}

procedure TIconButton.ActionChange(Sender: TObject; CheckDefaults: Boolean);
begin
  inherited;

  if not (Sender is TCustomAction) then
  begin
    Exit;
  end;

  var LAct := TCustomAction(Sender);
  if (LAct.ImageName <> '') and (not CheckDefaults or (IconName = '')) then
  begin
    IconName := LAct.ImageName;
  end;
end;

function TIconButton.AcceptsActionPicture: Boolean;
begin
  Result := not IsOwnIconName(FIconName);
end;

procedure TIconButton.SetIconSize(AValue: Integer);
begin
  if FIconSize <> AValue then
  begin
    FIconSize := AValue;
    Invalidate;   { 값만 바꾸고 끝내지 않는다 — 코드로 바꿔도 화면이 그대로이던 자리 }
  end;
end;

constructor TIconButton.Create(AOwner: TComponent);
begin
  inherited;

  ControlStyle := ControlStyle + [csOpaque];
  FIconSize := 24;
  Width := 160;
  Height := 48;
end;

procedure TIconButton.DoClick;
begin
  if EditFinished(Action) then
  begin
    inherited;
  end;
end;

procedure TIconButton.ApplyLanguage;
begin
  if FLangKey <> '' then
  begin
    Caption := SLang(FLangKey);
  end;
end;

function TIconButton.ButtonCaption: string;
begin
  Result := Caption;
end;

procedure TIconButton.DoPaintD2D(ACanvas: TD2DCanvas);
begin
  // a flat look keeps its corners square, except where this button's own radius (the property, or a style sheet's
  // border-radius) asks for round ones
  var LSquare := BeginStyledCorners(ResolvedStyle(ssNormal).Radius);
  try
    PaintIconButtonD2D(ACanvas);
  finally
    EndStyledCorners(LSquare);
  end;
end;

procedure TIconButton.PaintIconButtonD2D(ACanvas: TD2DCanvas);
var
  LBg, LFg: TColor;
  LTextLeft, LTextTop: Integer;
begin
  LBg := BtnBgColor(Hot, Pressed, Enabled);
  LFg := BtnFgColor(Enabled);

  { 주의: 상태 전환 중이면 이전 상태 색과 섞는다 — 마우스를 올리고 내릴 때 색이 흐른다. }
  if StateBlend < 1 then
  begin
    LBg := BlendStateColor(BtnBgColorForState(PrevVisualState), LBg);
  end;

  var LStyle := ResolvedStyle(ButtonState);

  { 기본 box 배경(미지정 시 Theme('bg') 폴백 = 회귀 0) }
  var LBaseBg: TColor;
  if ResolveStyleColor(LStyle.Bg, Theme('bg'), LBaseBg) then
  begin
    D2D.Clear(LBaseBg);
  end;

  { 배경 오버레이 — 본체 배경(LStyle.Bg)과는 다른 두 번째 배경이라 전용 파트(::box)로
    분리(TSwitch 선례와 동일 판단 — Vcl.StyleDefaults.pas 46-50줄이 문서화한 함정).
    본체에 bg 규칙을 걸면 오버레이까지 같은 색으로 덮여 호버·눌림 피드백이 사라진다.
    캡션 없으면 테두리 생략. 스타일 미지정 시 기존 LBg 그대로(회귀 0). }
  var LOverlayStyle := ResolvedPartStyle('box', ButtonState);
  var LOverlay: TColor;
  if ResolveStyleColor(LOverlayStyle.Bg, LBg, LOverlay) then
  begin
    var LOvRadius := ControlRadius(LStyle.Radius, FCurrentPPI);
    if Pressed then
      D2D.FillRoundRect(Rect(1, 1, Width - 1, Height - 1), LOvRadius, LOverlay, 0.8)
    else
    if Hot then
      D2D.FillRoundRect(Rect(1, 1, Width - 1, Height - 1), LOvRadius, LOverlay, 0.5);
  end;

  if Caption <> '' then
  begin
    var LBorderCol: TColor;
    if ResolveStyleColor(LStyle.BorderColor, Theme('border'), LBorderCol) then
    begin
      D2D.DrawRoundRectOutline(Rect(1, 1, Width - 1, Height - 1),
        ControlRadius(LStyle.Radius, FCurrentPPI), LBorderCol, 0.4);
    end;
  end;

  LTextLeft := Sc(12);
  var LIconPx := Sc(FIconSize);

  { 아이콘 }
  { SVG 아이콘 — Images/ImageIndex 우선, 미지정 시 IconName(레지스트리) }
  var LUseImages := Assigned(ImageSource) and ImageSource.IsValidIndex(PictureIndex);
  var LNamedIcon: TSvgIcon := nil;
  if not LUseImages and (FIconName <> '') then
  begin
    LNamedIcon := SvgIcons.Get(FIconName);
  end;

  if LUseImages or (LNamedIcon <> nil) then
  begin
    var LIconX: Integer;
    if Caption = '' then
      LIconX := (Width - LIconPx) div 2
    else
      LIconX := Sc(12);

    var LIconY := (Height - LIconPx) div 2;
    if LUseImages then
    begin
      ImageSource.DrawState(D2D, PictureIndex, LIconX, LIconY, LIconPx, LFg, Enabled);
    end
    else
    begin
      LNamedIcon.DrawState(D2D, LIconX, LIconY, LIconPx, LFg, Enabled);
    end;

    LTextLeft := LIconX + LIconPx + Sc(10);
  end;

  D2D.SetFont(Font.Name, Font.Size);

  { 캡션 + 설명 }
  if FDescription <> '' then
  begin
    { 2줄: 캡션 위, 설명 아래 }
    var LCaptionH := D2D.TextHeight('Ag');
    LTextTop := (Height - LCaptionH * 2 - Sc(2)) div 2;

    var LCapDraw: Boolean;
    var LCapCol := StyleTextColor(LStyle, LFg, LCapDraw);

    D2D.SetFont(Font.Name, Font.Size, True);
    if LCapDraw then
    begin
      D2D.DrawText(Caption, LTextLeft, LTextTop, LCapCol);
    end;

    D2D.SetFont(Font.Name, Font.Size - 1);
    { 설명(description) 보조텍스트 — ::description 부분 스타일(미지정 시 기존 = 회귀 0) }
    var LDescStyle := ResolvedPartStyle('description', ButtonState);
    var LDescFg: TColor;
    ResolveStyleColor(LDescStyle.Fg, Theme('text.secondary'), LDescFg);
    D2D.DrawText(FDescription, LTextLeft, LTextTop + LCaptionH + Sc(2), LDescFg);

    D2D.SetFont(Font.Name, Font.Size);
  end
  else
  if Caption <> '' then
  begin
    StyleApplyFont(LStyle);

    var LCapDraw: Boolean;
    var LCapCol := StyleTextColor(LStyle, LFg, LCapDraw);
    if LCapDraw then
    begin
      D2D.DrawTextRect(Rect(LTextLeft, 0, Width - Sc(12), Height), Caption, taLeftJustify, LCapCol);
    end;
  end;

  DrawFocusIndicator(ClientRect, LFg);
end;

procedure TIconButton.CMTextChanged(var AMsg: TMessage);
begin
  inherited;

  Invalidate;
end;

function TIconButton.SetDisplayText(const AValue: string): Boolean;
begin
  Caption := AValue;
  Result := True;
end;

procedure TIconButton.SetDescription(const AValue: string);
begin
  if FDescription <> AValue then
  begin
    FDescription := AValue;
    Invalidate;
  end;
end;

procedure TIconButton.SetIconName(const AValue: string);
begin
  if FIconName <> AValue then
  begin
    FIconName := AValue;
    Invalidate;
  end;
end;

{$ENDREGION}

{$REGION 'TSegmentItem'}

constructor TSegmentItem.Create(ACollection: TCollection);
begin
  inherited;

  FEnabled := True;
  FImageIndex := -1;
end;

procedure TSegmentItem.SetImageIndex(AValue: Integer);
begin
  if FImageIndex <> AValue then
  begin
    FImageIndex := AValue;
    Changed(False);
  end;
end;

procedure TSegmentItem.SetCaption(const AValue: string);
begin
  if FCaption <> AValue then
  begin
    FCaption := AValue;
    Changed(False);
  end;
end;

procedure TSegmentItem.SetEnabled(AValue: Boolean);
begin
  if FEnabled <> AValue then
  begin
    FEnabled := AValue;
    Changed(False);
  end;
end;

procedure TSegmentItem.SetIconName(const AValue: string);
begin
  if FIconName <> AValue then
  begin
    FIconName := AValue;
    Changed(False);
  end;
end;

procedure TSegmentItem.SetWidth(AValue: Integer);
begin
  if AValue < 0 then
    AValue := 0;

  if FWidth <> AValue then
  begin
    FWidth := AValue;
    Changed(False);
  end;
end;

{$ENDREGION}

{$REGION 'TSegmentItems'}

function TSegmentItems.Add(const ACaption: string; const AIconName: string): TSegmentItem;
begin
  Result := TSegmentItem(inherited Add);
  Result.FCaption := ACaption;
  Result.FIconName := AIconName;
end;

procedure TSegmentItems.Update(AItem: TCollectionItem);
begin
  inherited Update(AItem);

  { 세그먼트는 캡션 폭에 따라 자리가 달라진다 — 값만 바뀌어도 다시 그린다. }
  var LOwner := GetOwner;
  if LOwner is TControl then
  begin
    TControl(LOwner).Invalidate;
  end;
end;

function TSegmentItems.GetItem(AIndex: Integer): TSegmentItem;
begin
  Result := TSegmentItem(inherited Items[AIndex]);
end;

{$ENDREGION}

{$REGION 'TSegmentedButton'}

function TSegmentedButton.PaintsFormFontColor: Boolean;
begin
  Result := False;
end;

function TSegmentedButton.IsItemsStored: Boolean;
begin
  Result := Items.Count > 0;
end;

procedure TSegmentedButton.SetImages(AValue: TImageList);
begin
  if FImages = AValue then
  begin
    Exit;
  end;

  FImages := AValue;
  Invalidate;
end;

procedure TSegmentedButton.SetItems(AValue: TSegmentItems);
begin
  FItems.Assign(AValue);
end;

constructor TSegmentedButton.Create(AOwner: TComponent);
begin
  inherited;

  ControlStyle := ControlStyle + [csOpaque] - [csAcceptsControls, csDoubleClicks];
  { 주의: upSelection 을 광고하므로 탭으로 닿아야 한다. }
  TabStop := True;
  FItems := TSegmentItems.Create(Self, TSegmentItem);
  FHoverIndex := -1;
  FPressedIndex := -1;
  FSelectedIndex := 0;
  Width := 200;
  Height := 28;
end;

destructor TSegmentedButton.Destroy;
begin
  { 주의: TOwnedCollection 은 주인이 해제해 주지 않는다 — 여기서 풀지 않으면 인스턴스마다 샌다. }
  FreeAndNil(FItems);
  inherited;
end;

procedure TSegmentedButton.ApplySizeMetrics;
begin
  if FSize = bsCustom then
  begin
    Exit;
  end;

  var LM := ButtonMetrics(FSize);
  FApplyingSize := True;
  try
    Height := MulDiv(LM.Height, FCurrentPPI, 96);
    GiveFontSize(LM.FontSize);
  finally
    FApplyingSize := False;
  end;
end;

procedure TSegmentedButton.ChangeScale(M, D: Integer; isDpiChange: Boolean);
begin
  // DPI 자동 스케일 동안 SetBounds 가드의 Custom 강등 방지
  FApplyingSize := True;
  try
    inherited;
  finally
    FApplyingSize := False;
  end;
end;

function TSegmentedButton.ItemRect(AIndex: Integer): TRect;
var
  LCount, LFixedTotal, LAutoCount, LAutoW, LX: Integer;
begin
  LCount := FItems.Count;
  if (LCount = 0) or (AIndex < 0) or (AIndex >= LCount) then
    Exit(Rect(0, 0, 0, 0));

  { 고정 폭 합산 + 자동 항목 수 }
  LFixedTotal := 0;
  LAutoCount := 0;
  for var I := 0 to LCount - 1 do
  begin
    if FItems[I].Width > 0 then
      Inc(LFixedTotal, Sc(FItems[I].Width))
    else
      Inc(LAutoCount);
  end;

  if LAutoCount > 0 then
    LAutoW := (Width - LFixedTotal) div LAutoCount
  else
    LAutoW := 0;

  { AIndex까지의 X 좌표 계산 }
  LX := 0;
  for var I := 0 to AIndex - 1 do
  begin
    if FItems[I].Width > 0 then
      Inc(LX, Sc(FItems[I].Width))
    else
      Inc(LX, LAutoW);
  end;

  var LW: Integer;
  if FItems[AIndex].Width > 0 then
    LW := Sc(FItems[AIndex].Width)
  else
    LW := LAutoW;

  { 마지막 항목은 잔여 픽셀 포함 }
  if AIndex = LCount - 1 then
    Result := Rect(LX, 0, Width, Height)
  else
    Result := Rect(LX, 0, LX + LW, Height);
end;

procedure TSegmentedButton.FillSegment(AIndex: Integer; const ARect: TRect; AColor: TColor;
  AAlpha: Single; ARadius: Integer);
begin
  { 세그먼트 채움 — 둥근 모서리는 양 끝에만: 첫 세그먼트=왼쪽, 마지막=오른쪽, 중간=각짐.
    한쪽만 둥글게 하기 위해 둥근 사각형을 그린 뒤 반대쪽을 clip 으로 잘라낸다(합성 아티팩트 없음).

    주의: 반지름은 <b>호출자가 컨트롤 테두리와 같은 값</b>으로 넘긴다. 여기서 고정값을 쓰면
      프리셋이 border-radius 를 키울 때 <b>테두리는 둥근데 채움만 각져</b>
      선택 세그먼트가 잎사귀처럼 삐져나온다. }
  var LRadius := ARadius;
  if LRadius < 0 then
  begin
    LRadius := 0;
  end;

  { 반지름이 높이 절반을 넘으면 D2D 라운드 사각형이 뭉개진다 — 캡슐이 한계다. }
  var LMax := ARect.Height div 2;
  if LRadius > LMax then
  begin
    LRadius := LMax;
  end;

  if (LRadius = 0) or (FItems.Count <= 1) then
  begin
    if LRadius = 0 then
    begin
      D2D.FillRect(ARect, AColor, AAlpha);
    end
    else
    begin
      D2D.FillRoundRect(ARect, LRadius, AColor, AAlpha);
    end;

    Exit;
  end;

  { 반대쪽으로 넘길 폭은 반지름에 비례해야 한다 — 고정값이면 큰 반지름에서 곡선이 되살아난다. }
  var LSpill := LRadius + 2;

  if AIndex = 0 then
  begin
    D2D.PushClip(ARect);
    D2D.FillRoundRect(Rect(ARect.Left, ARect.Top, ARect.Right + LSpill, ARect.Bottom),
      LRadius, AColor, AAlpha);
    D2D.PopClip;
    Exit;
  end;

  if AIndex = FItems.Count - 1 then
  begin
    D2D.PushClip(ARect);
    D2D.FillRoundRect(Rect(ARect.Left - LSpill, ARect.Top, ARect.Right, ARect.Bottom),
      LRadius, AColor, AAlpha);
    D2D.PopClip;
    Exit;
  end;

  { 중간 세그먼트 — 각지게 }
  D2D.FillRect(ARect, AColor, AAlpha);
end;

procedure TSegmentedButton.CMMouseLeave(var AMsg: TMessage);
begin
  inherited;

  if FHoverIndex >= 0 then
  begin
    FHoverIndex := -1;
    FPressedIndex := -1;
    Invalidate;
  end;
end;

procedure TSegmentedButton.MouseDown(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer);
begin
  inherited;

  if FreedInEvent then
  begin
    Exit;
  end;

  if (AButton = mbLeft) and (FItems.Count > 0) then
  begin
    for var I := 0 to FItems.Count - 1 do
    begin
      if FItems[I].Enabled and PtInRect(ItemRect(I), Point(AX, AY)) then
      begin
        FPressedIndex := I;
        Invalidate;
        Break;
      end;
    end;
  end;
end;

procedure TSegmentedButton.MouseMove(AShift: TShiftState; AX, AY: Integer);
var
  LNewHover: Integer;
begin
  inherited;

  if FreedInEvent then
  begin
    Exit;
  end;

  LNewHover := -1;
  for var I := 0 to FItems.Count - 1 do
  begin
    if PtInRect(ItemRect(I), Point(AX, AY)) then
    begin
      LNewHover := I;
      Break;
    end;
  end;

  if LNewHover <> FHoverIndex then
  begin
    FHoverIndex := LNewHover;
    Invalidate;
  end;
end;

procedure TSegmentedButton.MouseUp(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer);
begin
  if (AButton = mbLeft) and (FPressedIndex >= 0) then
  begin
    var LIdx := FPressedIndex;
    FPressedIndex := -1;

    if FItems[LIdx].Enabled and PtInRect(ItemRect(LIdx), Point(AX, AY)) and (LIdx <> FSelectedIndex) then
    begin
      FSelectedIndex := LIdx;
      Invalidate;
      if Assigned(FOnChange) then
        FOnChange(Self);
    end
    else
      Invalidate;
  end;

  inherited;
end;

procedure TSegmentedButton.DoPaintD2D(ACanvas: TD2DCanvas);
var
  LR: TRect;
  LFg: TColor;
  LItem: TSegmentItem;
  LIconSize: Integer;
begin
  { 주의: 아이콘·간격·구분선 여백은 96DPI 논리값이다. }
  LIconSize := Sc(14);

  { 컨트롤 box 는 ssNormal, 선택 세그먼트는 ssSelected 로 1회씩 해석(루프 밖 — 핫패스). }
  var LStyleNorm := ResolvedStyle(ssNormal);
  var LStyleSel := ResolvedStyle(ssSelected);

  { 배경 — 컨트롤 전체 box(미지정 시 Theme('bg') 폴백 = 회귀 0) }
  var LBgCol: TColor;
  if ResolveStyleColor(LStyleNorm.Bg, Theme('bg'), LBgCol) then
  begin
    D2D.Clear(LBgCol);
  end;

  D2D.SetFont(Font.Name, Font.Size);
  StyleApplyFont(LStyleNorm);

  { 컨트롤 반지름 — 테두리와 세그먼트 채움이 <b>같은 값</b>을 써야 모양이 맞는다.
    높이 절반을 넘지 않게 잘라 캡슐까지만 허용한다. }
  var LRadius := ControlRadius(LStyleNorm.Radius, FCurrentPPI);
  if LRadius > Height div 2 then
  begin
    LRadius := Height div 2;
  end;

  { 외곽 테두리 }
  var LOuterBorder: TColor;
  if ResolveStyleColor(LStyleNorm.BorderColor, Theme('border'), LOuterBorder) then
  begin
    D2D.DrawRoundRectOutline(Rect(0, 0, Width, Height), LRadius, LOuterBorder, 0.5);
  end;

  for var I := 0 to FItems.Count - 1 do
  begin
    LItem := FItems[I];
    LR := ItemRect(I);

    { 비활성 항목 }
    if not LItem.Enabled then
      LFg := Theme('text.secondary')
    { 선택된 항목 — 채움/텍스트색을 ssSelected 스타일로(미지정이면 기존 accent/흰색) }
    else
    if I = FSelectedIndex then
    begin
      var LSelFill: TColor;
      if ResolveStyleColor(LStyleSel.Bg, ButtonColors(bvPrimary, ssSelected, True).Bg, LSelFill) then
      begin
        { 1px 안쪽으로 채우므로 반지름도 1 줄여야 테두리 곡선과 나란히 간다. }
        FillSegment(I, Rect(LR.Left + 1, LR.Top + 1, LR.Right - 1, LR.Bottom - 1),
          LSelFill, 1.0, LRadius - 1);
      end
      else
        LSelFill := LBgCol;

      { 비치게 칠하지 않는다. 옅어지면 위의 흰 글자가 읽히지 않는다. }
      var LSelFg := TextColorOn(LSelFill);
      var LSelTextDraw: Boolean;
      LFg := StyleTextColor(LStyleSel, LSelFg, LSelTextDraw);
      if not LSelTextDraw then
      begin
        LFg := LSelFg;
      end;
    end
    else
    if I = FPressedIndex then
    begin
      FillSegment(I, LR, Theme('border'), 0.4, LRadius);
      LFg := Theme('text');
    end
    else
    if I = FHoverIndex then
    begin
      FillSegment(I, LR, Theme('border'), 0.2, LRadius);
      LFg := Theme('text');
    end
    else
      LFg := Theme('text');

    { 구분선 (선택 항목 양옆은 제외) }
    if (I > 0) and (I <> FSelectedIndex) and (I - 1 <> FSelectedIndex) then
      D2D.DrawVLine(LR.Left, LR.Top + Sc(4), LR.Bottom - Sc(4), Theme('border'), 0.4);

    { 아이콘 + 텍스트 }
    if (LItem.IconName <> '') or (LItem.ImageIndex >= 0) then
    begin
      { Images/ImageIndex 가 유효하면 그쪽이 우선 — 다른 SC 컨트롤과 같은 관용구. }
      var LIcon := ItemIcon(FImages, LItem.ImageIndex, LItem.IconName);
      if LIcon <> nil then
      begin
        var LContentW := LIconSize;
        if LItem.Caption <> '' then
          Inc(LContentW, Sc(4) + D2D.TextWidth(LItem.Caption));

        var LStartX := LR.Left + (LR.Width - LContentW) div 2;
        LIcon.DrawState(D2D, LStartX, (Height - LIconSize) div 2, LIconSize, LFg, LItem.Enabled);

        if LItem.Caption <> '' then
          D2D.DrawText(LItem.Caption, LStartX + LIconSize + Sc(4), (Height - D2D.TextHeight('A')) div 2, LFg);
      end;
    end
    else
    if LItem.Caption <> '' then
      D2D.DrawTextRect(LR, LItem.Caption, taCenter, LFg);
  end;
end;

procedure TSegmentedButton.SetBounds(ALeft, ATop, AWidth, AHeight: Integer);
begin
  if (not FApplyingSize) and (FSize <> bsCustom) and (AHeight <> Height) then
  begin
    FSize := bsCustom;
  end;

  inherited;
end;

function TSegmentedButton.WantKeyDlgCode: Word;
begin
  Result := inherited WantKeyDlgCode or DLGC_WANTARROWS;
end;

procedure TSegmentedButton.KeyDown(var AKey: Word; AShift: TShiftState);
begin
  inherited;

  if FreedInEvent then
  begin
    Exit;
  end;

  if not Enabled or (FItems.Count = 0) then
  begin
    Exit;
  end;

  { 꺼진 항목은 건너뛴다 — 화살표가 그 자리에서 멈추면 더 못 간다. }
  var LDelta := 0;
  case AKey of
    VK_LEFT, VK_UP:
      begin
        LDelta := -1;
      end;
    VK_RIGHT, VK_DOWN:
      begin
        LDelta := 1;
      end;
    VK_HOME:
      begin
        for var I := 0 to FItems.Count - 1 do
        begin
          if FItems[I].Enabled then
          begin
            SelectedIndex := I;
            AKey := 0;

            Break;
          end;
        end;

        Exit;
      end;
    VK_END:
      begin
        for var I := FItems.Count - 1 downto 0 do
        begin
          if FItems[I].Enabled then
          begin
            SelectedIndex := I;
            AKey := 0;

            Break;
          end;
        end;

        Exit;
      end;
  end;

  if LDelta = 0 then
  begin
    Exit;
  end;

  var LNext := FSelectedIndex;
  for var I := 1 to FItems.Count do
  begin
    LNext := (LNext + LDelta + FItems.Count) mod FItems.Count;
    if FItems[LNext].Enabled then
    begin
      SelectedIndex := LNext;
      AKey := 0;

      Break;
    end;
  end;
end;

procedure TSegmentedButton.SetSelectedIndex(AValue: Integer);
begin
  if AValue < 0 then
    AValue := 0;

  if (FItems.Count > 0) and (AValue >= FItems.Count) then
    AValue := FItems.Count - 1;

  if FSelectedIndex <> AValue then
  begin
    FSelectedIndex := AValue;
    Invalidate;
  end;
end;

procedure TSegmentedButton.SetSize(AValue: TButtonSize);
begin
  if FSize <> AValue then
  begin
    FSize := AValue;
    ApplySizeMetrics;
    Invalidate;
  end;
end;

function TSegmentedButton.UIARole: TUIARole;
begin
  Result := urTab;
end;

function TSegmentedButton.UIAName: string;
begin
  Result := Hint;
  if Result = '' then
  begin
    Result := Name;
  end;
end;

function TSegmentedButton.UIAValue: string;
begin
  // 세그먼트 그룹 자체는 단일 Value 를 갖지 않는다(선택은 항목 프래그먼트로 노출).
  Result := '';
end;

function TSegmentedButton.UIASelectionKey: NativeInt;
begin
  Result := FSelectedIndex;
end;

function TSegmentedButton.UIAPatterns: TUIAPatterns;
begin
  Result := [upSelection];
end;

function TSegmentedButton.UIAEnabled: Boolean;
begin
  Result := Enabled;
end;

procedure TSegmentedButton.UIAInvoke;
begin
  // 세그먼트 그룹 루트는 Invoke 대상 아님(no-op).
end;

function TSegmentedButton.UIAToggleState: TUIAToggle;
begin
  Result := utOff;
end;

procedure TSegmentedButton.UIAToggle;
begin
  // no-op.
end;

function TSegmentedButton.UIAReadOnly: Boolean;
begin
  Result := True;
end;

procedure TSegmentedButton.UIASetValue(const AValue: string);
begin
  // no-op.
end;

function TSegmentedButton.UIAElements: TUIAElements;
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
      var LClientRect := ItemRect(I);
      var LTopLeft := ClientToScreen(LClientRect.TopLeft);
      var LBotRight := ClientToScreen(LClientRect.BottomRight);

      var LElement := Default(TUIAElement);
      LElement.Id := I;
      LElement.Role := urTabItem;
      LElement.Name := UIACaptionName(FItems[I].Caption);
      LElement.Value := '';
      LElement.Bounds := TRect.Create(LTopLeft.X, LTopLeft.Y, LBotRight.X, LBotRight.Y);
      LElement.Patterns := [upSelectionItem, upInvoke];
      LElement.Row := -1;
      LElement.Col := -1;
      LElement.Selected := (I = FSelectedIndex);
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

procedure TSegmentedButton.UIAElementInvoke(const AId: Integer);
begin
  // 항목 활성화: 선택 후 OnChange 를 발생시킨다(실제 클릭 경로와 동일).
  if (AId < 0) or (AId >= FItems.Count) then
  begin
    Exit;
  end;

  if not FItems[AId].Enabled then
  begin
    Exit;
  end;

  if AId <> FSelectedIndex then
  begin
    FSelectedIndex := AId;
    Invalidate;
    if Assigned(FOnChange) then
    begin
      FOnChange(Self);
    end;
  end;
end;

procedure TSegmentedButton.UIAElementSelect(const AId: Integer);
begin
  // Select() 경로도 Invoke() 와 동일하게 Enabled 가드 + OnChange 통지를 태운다
  // (SetSelectedIndex 직결 시 비활성 세그먼트도 선택되고 OnChange 가 유실되던 결함 수정).
  UIAElementInvoke(AId);
end;

procedure TSegmentedButton.UIAElementExpand(const AId: Integer; AExpand: Boolean);
begin
  // 세그먼트 항목은 확장/축소 개념 없음(no-op).
end;

function TSegmentedButton.UIASelected: Boolean;
begin
  // 세그먼트 그룹 루트는 선택 항목형 컨트롤 아님(Selection 컨테이너).
  Result := False;
end;

procedure TSegmentedButton.UIASelectSelf;
begin
  // 선택 항목형 컨트롤 아님(no-op).
end;

procedure TSegmentedButton.UIAElementToggle(const AId: Integer);
begin
  // 세그먼트 항목은 체크 토글 개념 없음(no-op).
end;

function TSegmentedButton.UIARange: TUIARange;
begin
  // RangeValue 패턴 미지원 — 기본값(전부 0) 반환.
  Result := Default(TUIARange);
end;

procedure TSegmentedButton.UIARangeSetValue(const AValue: Double);
begin
  // RangeValue 패턴 미지원 — 무동작.
end;

function TSegmentedButton.UIAExpanded: Boolean;
begin
  // ExpandCollapse 패턴 미지원(no-op).
  Result := False;
end;

procedure TSegmentedButton.UIAExpandSelf(const AExpand: Boolean);
begin
  // no-op.
end;

{$ENDREGION}

{$REGION 'TBadge'}

const
  CBadgePadH = 6;
  CBadgePadV = 2;    // 96DPI 논리 px — 텍스트 높이에 더해질 상하 여백
  CBadgeMinW = 18;

constructor TBadge.Create(AOwner: TComponent);
begin
  inherited;

  ControlStyle := ControlStyle + [csOpaque] - [csAcceptsControls];
  FBadgeColor := $0000FF;
  FUseAccentColor := True;
  FAttachCorner := bacTopRight;
  FAttachOffsetX := 0;
  FAttachOffsetY := 0;
  Font.Size := 8;
  Width := CBadgeMinW;
  Height := CBadgeMinW;
end;

procedure TBadge.ApplyLanguage;
begin
  if FLangKey <> '' then
  begin
    Caption := SLang(FLangKey);
  end;
end;

procedure TBadge.ApplySizeMetrics;
begin
  if FSize = bsCustom then
  begin
    Exit;
  end;

  var LM := ButtonMetrics(FSize);
  FApplyingSize := True;
  try
    GiveFontSize(LM.FontSize);
  finally
    FApplyingSize := False;
  end;
end;

procedure TBadge.ChangeScale(M, D: Integer; isDpiChange: Boolean);
begin
  // DPI 자동 스케일 동안 SetBounds 가드의 Custom 강등 방지
  FApplyingSize := True;
  try
    inherited;
  finally
    FApplyingSize := False;
  end;

  // 새 DPI 로 폭/높이 재계산
  AutoSize;
end;

procedure TBadge.MetricsChanged;
begin
  // 주의: 크기가 글자에서 나오므로 글꼴이 바뀌면 다시 잡아야 한다.
  AutoSize;

  inherited;
end;

procedure TBadge.AutoSize;
begin
  var LMin := MulDiv(CBadgeMinW, FCurrentPPI, 96);
  var LPadH := MulDiv(CBadgePadH, FCurrentPPI, 96);

  // 높이는 폰트에 따라 커져야 한다. CBadgeMinW(18) 로 고정하면 Size 를 키울 때
  // 글자가 배지를 넘치고, 2자리 숫자에서는 폭만 늘어 찌그러진 타원이 된다.
  var LTextH := MulDiv(Abs(Font.Height), FCurrentPPI, 96);
  if LTextH <= 0 then
  begin
    LTextH := MulDiv(Font.Size, FCurrentPPI, 96);
  end;

  var LH := LTextH + MulDiv(CBadgePadV, FCurrentPPI, 96) * 2;
  if LH < LMin then
  begin
    LH := LMin;
  end;

  // 폭은 (텍스트 + 좌우 패딩), 최소는 높이 — 1자리면 정원, 여러 자리면 알약(pill).
  var LW := MeasureTextWidth(Caption) + LPadH * 2;
  if LW < LH then
  begin
    LW := LH;
  end;

  FApplyingSize := True;
  try
    Width := LW;
    Height := LH;
  finally
    FApplyingSize := False;
  end;
end;

procedure TBadge.DoPaintD2D(ACanvas: TD2DCanvas);
var
  LBg, LFg: TColor;
  LD: TD2DCanvas;
begin
  LD := ACanvas;

  { 둥근 모서리 바깥을 부모색으로 먼저 덮는다 — 안 덮으면 네 귀퉁이에 직전 내용이 남는다.
    주의: <c>Parent.Brush.Color</c> 가 아니라 <c>ParentBgColor</c> 다 — 부모가 <c>Color</c> 를 놔둔 채
    테마색을 칠하면 그 둘이 달라 귀퉁이만 엉뚱한 색이 된다(Vcl.Controls 의 PaintedBgColor 주석). }
  LD.Clear(ParentBgColor);

  { 상태 산정 — 비활성 > 일반 }
  var LState := ssNormal;
  if not Enabled then
  begin
    LState := ssDisabled;
  end;

  var LStyle := ResolvedStyle(LState);

  { 뱃지 배경 }
  if FUseAccentColor then
    LBg := Theme('accent')
  else
    LBg := FBadgeColor;

  LFg := $FFFFFF;

  { 뱃지 pill box — 스타일 Bg/Radius 지정 시 교체(미지정이면 기존 색/Height div 2) }
  var LBadgeBg: TColor;
  if ResolveStyleColor(LStyle.Bg, LBg, LBadgeBg) then
  begin
    LD.FillRoundRect(ClientRect, PickInt(LStyle.Radius, Height div 2), LBadgeBg);
  end;

  { 텍스트 — 폰트/색 스타일 적용(미지정 시 기존 유지) }
  if Caption <> '' then
  begin
    LD.SetFont(Font.Name, Font.Size);
    StyleApplyFont(LStyle);

    var LTextDraw: Boolean;
    var LTextCol := StyleTextColor(LStyle, LFg, LTextDraw);
    if LTextDraw then
    begin
      { 수직 중앙 보정 — DrawTextRect 는 라인박스(디센트 포함) 기준으로 중앙정렬하므로
        디센트가 없는 숫자/대문자는 시각적으로 위로 치우친다.
        Font.Size * 0.2 같은 매직 상수로 밀면 폰트에 따라 과보정되므로, 실제 폰트
        메트릭으로 대문자 잉크 박스를 정확히 중앙에 놓는다.

        잉크 박스 top(=베이스라인 − CapHeight)이 (Height − CapHeight)/2 가 되도록
        rect.top 을 잡는다. DrawTextRect 가 rect 중앙에 라인박스를 놓으므로
        보정량 D 를 rect.top 에 2배로 실어 준다. }
      var LM := LD.GetFontMetrics;
      var LNudge := 0;
      if LM.CapHeight > 0 then
      begin
        // 현재 라인박스 중앙정렬에서의 잉크 top 과, 목표 잉크 top 의 차이
        var LInkTop := (Height - LM.LineHeight) / 2 + (LM.Baseline - LM.CapHeight);
        var LWantTop := (Height - LM.CapHeight) / 2;
        LNudge := Round((LWantTop - LInkTop) * 2);
      end;

      LD.DrawTextRect(Rect(0, LNudge, Width, Height), Caption, taCenter, LTextCol);
    end;
  end;
end;

procedure TBadge.UpdateAttachPosition;
begin
  if (FAttachTo = nil) or (FAttachTo.Parent = nil) then
  begin
    Exit;
  end;

  { 대상과 같은 부모로 옮긴다 — 형제로 겹쳐야 모서리에 얹힌다. }
  if Parent <> FAttachTo.Parent then
  begin
    Parent := FAttachTo.Parent;
  end;

  var LX := FAttachTo.Left;
  var LY := FAttachTo.Top;

  case FAttachCorner of
    bacTopRight:
      begin
        LX := FAttachTo.Left + FAttachTo.Width - Width div 2 + FAttachOffsetX;
        LY := FAttachTo.Top - Height div 2 - FAttachOffsetY;
      end;

    bacTopLeft:
      begin
        LX := FAttachTo.Left - Width div 2 - FAttachOffsetX;
        LY := FAttachTo.Top - Height div 2 - FAttachOffsetY;
      end;

    bacBottomRight:
      begin
        LX := FAttachTo.Left + FAttachTo.Width - Width div 2 + FAttachOffsetX;
        LY := FAttachTo.Top + FAttachTo.Height - Height div 2 + FAttachOffsetY;
      end;

    bacBottomLeft:
      begin
        LX := FAttachTo.Left - Width div 2 - FAttachOffsetX;
        LY := FAttachTo.Top + FAttachTo.Height - Height div 2 + FAttachOffsetY;
      end;
  end;

  SetBounds(LX, LY, Width, Height);

  { 앵커를 대상 모서리에 맞춘다 — 부모가 리사이즈될 때 대상과 같은 방향으로 따라간다.
    (대상 자체를 코드로 옮기는 경우까지는 못 잡는다 — 그때는 이 메서드를 다시 부른다) }
  case FAttachCorner of
    bacTopRight:    Anchors := [akTop, akRight];
    bacTopLeft:     Anchors := [akTop, akLeft];
    bacBottomRight: Anchors := [akBottom, akRight];
    bacBottomLeft:  Anchors := [akBottom, akLeft];
  end;

  BringToFront;   { 대상 위에 얹혀야 보인다 }
end;

procedure TBadge.Notification(AComponent: TComponent; AOperation: TOperation);
begin
  inherited;

  { 대상이 먼저 해제되면 매달린 포인터가 남는다 — VCL 표준 가드. }
  if (AOperation = opRemove) and (AComponent = FAttachTo) then
  begin
    FAttachTo := nil;
  end;
end;

procedure TBadge.SetAttachCorner(AValue: TBadgeCorner);
begin
  if FAttachCorner <> AValue then
  begin
    FAttachCorner := AValue;
    UpdateAttachPosition;
  end;
end;

procedure TBadge.SetAttachOffsetX(AValue: Integer);
begin
  if FAttachOffsetX <> AValue then
  begin
    FAttachOffsetX := AValue;
    UpdateAttachPosition;
  end;
end;

procedure TBadge.SetAttachOffsetY(AValue: Integer);
begin
  if FAttachOffsetY <> AValue then
  begin
    FAttachOffsetY := AValue;
    UpdateAttachPosition;
  end;
end;

procedure TBadge.SetAttachTo(AValue: TControl);
begin
  if FAttachTo = AValue then
  begin
    Exit;
  end;

  { 이전 대상의 소멸 알림 구독을 끊고 새 대상을 구독한다. }
  if FAttachTo <> nil then
  begin
    FAttachTo.RemoveFreeNotification(Self);
  end;

  FAttachTo := AValue;

  if FAttachTo <> nil then
  begin
    FAttachTo.FreeNotification(Self);
    UpdateAttachPosition;
  end;
end;

procedure TBadge.SetBadgeColor(AValue: TColor);
begin
  if FBadgeColor <> AValue then
  begin
    FBadgeColor := AValue;
    if not FUseAccentColor then
      Invalidate;
  end;
end;

procedure TBadge.SetBounds(ALeft, ATop, AWidth, AHeight: Integer);
begin
  // 주의: Badge 크기는 AutoSize 가 폰트 높이 + 여백으로 산출한다(최소 CBadgeMinW).
  // 사용자가 높이를 직접 바꾸면 Size 를 bsCustom 으로 강등해 자동 산출을 멈춘다.
  if (not FApplyingSize) and (FSize <> bsCustom) and (AHeight <> Height) then
  begin
    FSize := bsCustom;
  end;

  inherited;

  { 주의: 디자인 중에는 크기를 글자에서 다시 낸다 — 배지 크기는 늘 글자에서 나오고(AutoSize) .dfm 을 다시
    읽을 때도 그렇게 잡히므로, 디자이너가 끌어 놓은 크기를 남기면 보이는 것과 다시 연 것이 다르다.
    실행 중에는 코드가 잡은 경계를 그대로 둔다. }
  if (not FApplyingSize) and (csDesigning in ComponentState) and not (csLoading in ComponentState) then
  begin
    AutoSize;
  end;
end;

procedure TBadge.CMTextChanged(var AMsg: TMessage);
begin
  inherited;

  AutoSize;
  Invalidate;
end;

function TBadge.SetDisplayText(const AValue: string): Boolean;
begin
  Caption := AValue;
  Result := True;
end;

procedure TBadge.SetLangKey(const AValue: string);
begin
  FLangKey := AValue;
  ApplyLanguage;
end;

procedure TBadge.SetSize(AValue: TButtonSize);
begin
  if FSize <> AValue then
  begin
    FSize := AValue;
    ApplySizeMetrics;
    AutoSize;
    Invalidate;
  end;
end;

procedure TBadge.SetUseAccentColor(AValue: Boolean);
begin
  if FUseAccentColor <> AValue then
  begin
    FUseAccentColor := AValue;
    Invalidate;
  end;
end;

function TBadge.UIARole: TUIARole;
begin
  Result := urText;
end;

function TBadge.UIAName: string;
begin
  Result := UIACaptionName(Caption);
  if Result = '' then
  begin
    Result := Hint;
  end;
  if Result = '' then
  begin
    Result := Name;
  end;
end;

function TBadge.UIAValue: string;
begin
  Result := Caption;
end;

function TBadge.UIAPatterns: TUIAPatterns;
begin
  Result := [];
end;

function TBadge.UIAEnabled: Boolean;
begin
  Result := Enabled;
end;

procedure TBadge.UIAInvoke;
begin
  // 뱃지는 Invoke 패턴 미지원 — 무동작.
end;

function TBadge.UIAToggleState: TUIAToggle;
begin
  Result := utOff;
end;

procedure TBadge.UIAToggle;
begin
  // Toggle 패턴 미지원 — 무동작.
end;

function TBadge.UIAReadOnly: Boolean;
begin
  Result := True;
end;

procedure TBadge.UIASetValue(const AValue: string);
begin
  // Value 패턴 미지원(패턴 미광고) — 무동작.
end;

function TBadge.UIAElements: TUIAElements;
begin
  Result := nil;
end;

procedure TBadge.UIAElementInvoke(const AId: Integer);
begin
  // 내부 요소 없음(no-op).
end;

procedure TBadge.UIAElementSelect(const AId: Integer);
begin
  // 내부 요소 없음(no-op).
end;

procedure TBadge.UIAElementExpand(const AId: Integer; AExpand: Boolean);
begin
  // 확장/축소 개념 없음(no-op).
end;

function TBadge.UIASelected: Boolean;
begin
  Result := False;
end;

procedure TBadge.UIASelectSelf;
begin
  // 선택 항목형 컨트롤 아님(no-op).
end;

procedure TBadge.UIAElementToggle(const AId: Integer);
begin
  // 토글 가능한 내부 요소 없음(no-op).
end;

function TBadge.UIARange: TUIARange;
begin
  Result := Default(TUIARange);
end;

procedure TBadge.UIARangeSetValue(const AValue: Double);
begin
  // RangeValue 패턴 미지원 — 무동작.
end;

function TBadge.UIAExpanded: Boolean;
begin
  Result := False;
end;

procedure TBadge.UIAExpandSelf(const AExpand: Boolean);
begin
  // no-op.
end;

{$ENDREGION}

{$REGION 'TFlatButton'}

function TFlatButton.EditFinished(ACommand: TObject): Boolean;
begin
  Result := Focused or not FFinishesEdit or (csDesigning in ComponentState) or
    Vcl.Base.Controls.FinishEditBefore(ACommand);
end;

constructor TFlatButton.Create(AOwner: TComponent);
begin
  inherited;

  FFinishesEdit := True;

  // 자식을 담지 않는 리프 컨트롤 — csAcceptsControls 를 빼 컨테이너 취급(WS_EX_CONTROLPARENT)을 막는다.
  // csOpaque 는 베이스가 이미 설정한다(윈도우드 전환 후 배경은 Paint 가 전담).
  { csClickEvents out: MouseUp and KeyUp click it their own way (DoClick); the surface's click after a mouse up would
    send OnClick a second time - as Delphi's buttons, which click by BN_CLICKED }
  ControlStyle := ControlStyle - [csAcceptsControls, csClickEvents, csDoubleClicks];
  { 주의: <b>TabStop 기본은 True 다</b> — 이 클래스의 파생은 <b>팔레트에 오른 일반 버튼</b>
    (IconButton·ImageButton·MenuButton·SplitButton)이라 False 로 두면 이들이
    통째로 <b>탭 순회에서 빠진다</b>. 게다가 이들은 UIA 로 upInvoke 를 광고하므로, 보조기술은
    <b>조작할 수 있다고 믿는데 키보드로는 닿지 못하게</b> 된다.
    주의: 툴바 장식처럼 <b>정말로</b> 포커스를 받으면 안 되는 자리는 그 자리에서 TabStop := False
    를 세운다 — 기본이 "받는다" 여야 빠뜨렸을 때 접근성이 무너지지 않는다. 델파이에서 포커스를 받지 않는
    TSpeedButton(과 TToolButton)은 제 생성자에서 끈다. }
  TabStop := True;
  FImageIndex := -1;

  { 주의: 디자이너 초기 크기. 베이스(TCustomControl)는 크기를 정하지 않으므로 여기서 주지
    않으면 폼에 떨어뜨렸을 때 0x0 이 되어 <b>보이지도 잡히지도 않는다</b>.
    같은 유닛의 다른 버튼들과 같은 계열로 맞춘다. }
  Width := 80;
  Height := 28;
end;

destructor TFlatButton.Destroy;
begin
  SetImages(nil);   // 리스너 해제 + free-notification 제거
  FollowActionImages(nil);
  inherited;
end;

function TFlatButton.GetActionLinkClass: TControlActionLinkClass;
begin
  Result := TFlatActionLink;
end;

procedure TFlatButton.SetAction(AValue: TBasicAction);
begin
  inherited;
  if AValue = nil then
    ActionImagesChanged;
end;

procedure TFlatButton.ActionChange(Sender: TObject; CheckDefaults: Boolean);
begin
  inherited;

  if not (Sender is TCustomAction) then
    Exit;

  { 이미 이어진 액션이 바뀐 것이면 번호는 링크(TFlatActionLink)가 옮긴다 }
  if not FollowingAction and (not CheckDefaults or (FImageIndex = -1)) then
    ImageIndex := TCustomAction(Sender).ImageIndex;
  ActionImagesChanged;
end;

procedure TFlatButton.ActionImagesChanged;
begin
  if csDestroying in ComponentState then
    Exit;

  var LImages: TImageList := nil;
  if TakesActionImages and (Action is TCustomAction) then
  begin
    var LList := TCustomAction(Action).ActionList;
    if Assigned(LList) and (LList.Images is TImageList) then
      LImages := TImageList(LList.Images);
  end;

  { 액션의 캡션만 바뀌어도 여기로 온다 — 액션 목록의 그림을 쓰지 않는 단추는 할 일이 없다 }
  if (LImages = nil) and (FActionImages = nil) then
    Exit;
  FollowActionImages(LImages);
  PictureChanged;
end;

{ 액션 목록의 Images 는 단추의 Images 와 같은 목록일 수 있다 — 그래서 알림을 제 처리기로 받고, 해제 알림은
  걷지 않는다(둘이 함께 쓴다) }
procedure TFlatButton.FollowActionImages(AImages: TImageList);
begin
  if FActionImages = AImages then
    Exit;
  if Assigned(FActionImages) then
    FActionImages.UnregisterChanges(ActionPictureChanged);
  FActionImages := AImages;
  if Assigned(FActionImages) then
  begin
    FActionImages.FreeNotification(Self);
    FActionImages.RegisterChanges(ActionPictureChanged);
  end;
end;

procedure TFlatButton.ActionPictureChanged(ASender: TObject);
begin
  PictureChanged;
end;

function TFlatButton.TakesActionImages: Boolean;
begin
  Result := True;
end;

function TFlatButton.AcceptsActionPicture: Boolean;
begin
  Result := True;
end;

function TFlatButton.IsOwnIconName(const AIconName: string): Boolean;
begin
  Result := (AIconName <> '') and not ((Action is TCustomAction) and (TCustomAction(Action).ImageName = AIconName));
end;

function TFlatButton.PictureOfAction: Boolean;
begin
  Result := (FImages = nil) and Assigned(FActionImages) and (Action is TCustomAction) and AcceptsActionPicture;
end;

function TFlatButton.PictureIndex: Integer;
begin
  Result := if PictureOfAction then TCustomAction(Action).ImageIndex else FImageIndex;
end;

function TFlatButton.IsImageIndexStored: Boolean;
begin
  Result := not ((Action is TCustomAction) and (TCustomAction(Action).ImageIndex = FImageIndex));
end;

function TFlatButton.ButtonCaption: string;
begin
  // 캡션이 없는 베이스 — 캡션을 갖는 파생(TSpeedButton/TIconButton)이 override 한다.
  Result := '';
end;

function TFlatButton.ButtonState: TControlStyleState;
begin
  Result := ResolveButtonState(Enabled, Pressed, FHot);
end;

function TFlatButton.GetPressed: Boolean;
begin
  Result := FPressed;
end;

procedure TFlatButton.KeyDown(var AKey: Word; AShift: TShiftState);
begin
  inherited;

  { 누르고 있는 키의 반복으로는 눌리지 않는다 — 앞 칸에서부터 누르고 온 키일 수 있다. }
  if Enabled and ((AKey = VK_SPACE) or (AKey = VK_RETURN)) and not Vcl.Base.Controls.KeyIsRepeated then
  begin
    FPressed := True;
    Invalidate;
  end;
end;

procedure TFlatButton.KeyUp(var AKey: Word; AShift: TShiftState);
begin
  { 주의: 누른 상태를 먼저 풀고 나서 DoClick 한다 — 클릭 핸들러가 모달 창을 띄우면 그 뒤에
    오는 KeyUp 을 못 받아 버튼이 눌린 채로 굳는다. }
  if FPressed and ((AKey = VK_SPACE) or (AKey = VK_RETURN)) then
  begin
    FPressed := False;
    ChangeVisualState(ButtonState);
    Invalidate;

    if Enabled then
    begin
      DoClick;
    end;
  end;

  inherited;
end;

procedure TFlatButton.DrawFocusIndicator(const ARect: TRect; AFg: TColor);
begin
  if not (Focused and Enabled) then
  begin
    Exit;
  end;

  var LInset := MulDiv(3, CurrentPPI, 96);
  D2D.DrawFocusRect(Rect(ARect.Left + LInset, ARect.Top + LInset,
    ARect.Right - LInset, ARect.Bottom - LInset), AFg, 0.55);
end;

procedure TFlatButton.DoPaintD2D(ACanvas: TD2DCanvas);
begin
  // 윈도우드 컨트롤은 자기 배경을 스스로 칠해야 한다(csOpaque → VCL 이 배경을 지우지 않음).
  // 파생은 Paint 를 완전 재정의하므로 여기는 파생이 없을 때의 안전 폴백이다.
  D2D.Clear(ParentBgColor);
end;

procedure TFlatButton.ImagesChanged(ASender: TObject);
begin
  PictureChanged;
end;

function TFlatButton.ImageSource: TImageList;
begin
  Result := if PictureOfAction then FActionImages else FImages;
end;

procedure TFlatButton.PictureChanged;
begin
  Invalidate;
end;

procedure TFlatButton.Notification(AComponent: TComponent; Operation: TOperation);
begin
  inherited;
  if (Operation = opRemove) and (AComponent = FImages) then
  begin
    // 파괴가 아닌 소유자 이탈(opRemove)에서도 변경 리스너를 해제한다 — 안 하면 살아있는
    // 리스트에 죽은 컨트롤의 콜백이 남아 지연 UAF 발생
    FImages.UnregisterChanges(ImagesChanged);
    FImages := nil;
    PictureChanged;
  end;
  if Operation = opRemove then
  begin
    if AComponent = FActionImages then
    begin
      FollowActionImages(nil);
      PictureChanged;
    end
    else
    if Assigned(FActionImages) and (Action = nil) then
      ActionImagesChanged;   { 액션이 해제됐다 }
  end;
end;

procedure TFlatButton.SetImages(AValue: TImageList);
begin
  if FImages = AValue then
  begin
    Exit;
  end;

  if Assigned(FImages) then
  begin
    FImages.UnregisterChanges(ImagesChanged);
    if FImages <> FActionImages then
      FImages.RemoveFreeNotification(Self);
  end;

  FImages := AValue;

  if Assigned(FImages) then
  begin
    FImages.FreeNotification(Self);
    FImages.RegisterChanges(ImagesChanged);
  end;

  PictureChanged;
end;

procedure TFlatButton.SetImageIndex(AValue: Integer);
begin
  if FImageIndex <> AValue then
  begin
    FImageIndex := AValue;
    PictureChanged;
  end;
end;

procedure TFlatButton.CMMouseEnter(var AMsg: TMessage);
begin
  inherited;

  FHot := True;
  ChangeVisualState(ButtonState);
  Invalidate;
end;

procedure TFlatButton.CMMouseLeave(var AMsg: TMessage);
begin
  inherited;

  FHot := False;
  FPressed := False;
  ChangeVisualState(ButtonState);
  Invalidate;
end;

procedure TFlatButton.MouseDown(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer);
begin
  if (AButton = mbLeft) and Enabled then
  begin
    FPressed := True;
    ChangeVisualState(ButtonState);
    Invalidate;
  end;

  inherited;
end;

procedure TFlatButton.MouseUp(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer);
begin
  if (AButton = mbLeft) and FPressed then
  begin
    FPressed := False;
    ChangeVisualState(ButtonState);
    Invalidate;

    if Enabled and PtInRect(ClientRect, Point(AX, AY)) then
    begin
      DoClick;
    end;
  end;

  inherited;
end;

procedure TFlatButton.Click;
begin
  if Enabled then
    DoClick;
end;

function TFlatButton.TakesEntry: Boolean;
begin
  Result := False;
end;

function TToggleButton.TakesEntry: Boolean;
begin
  Result := True;
end;

procedure TFlatButton.DoClick;
begin
  { 연결된 액션이 있으면 그것을 실행한다(DispatchControlClick 참조). }
  DispatchControlClick(Self, FOnClick);
end;

function TFlatButton.UIARole: TUIARole;
begin
  Result := urButton;
end;

function TFlatButton.UIAName: string;
begin
  // 아이콘 전용 툴바 버튼은 캡션이 없다 — Hint(툴팁) → 컴포넌트 Name 순으로 폴백해
  // 자동화가 지목할 이름을 항상 갖게 한다.
  Result := UIACaptionName(ButtonCaption);

  if Result = '' then
  begin
    Result := Hint;
  end;

  if Result = '' then
  begin
    Result := Name;
  end;
end;

function TFlatButton.UIAValue: string;
begin
  Result := '';
end;

function TFlatButton.UIAPatterns: TUIAPatterns;
begin
  Result := [upInvoke];
end;

function TFlatButton.UIAEnabled: Boolean;
begin
  Result := Enabled;
end;

procedure TFlatButton.UIAInvoke;
begin
  // 실제 클릭 경로(MouseUp → DoClick)와 동일하게 디스패치.
  if Enabled then
  begin
    DoClick;
  end;
end;

function TFlatButton.UIAToggleState: TUIAToggle;
begin
  Result := utOff;
end;

procedure TFlatButton.UIAToggle;
begin
  // 버튼은 Toggle 패턴 미지원 — 무동작.
end;

function TFlatButton.UIAReadOnly: Boolean;
begin
  Result := True;
end;

procedure TFlatButton.UIASetValue(const AValue: string);
begin
  // 버튼은 Value 패턴 미지원 — 무동작.
end;

function TFlatButton.UIAElements: TUIAElements;
begin
  Result := nil;
end;

procedure TFlatButton.UIAElementInvoke(const AId: Integer);
begin
  // 단일요소 — 내부 요소 없음.
end;

procedure TFlatButton.UIAElementSelect(const AId: Integer);
begin
  // 단일요소 — 내부 요소 없음.
end;

procedure TFlatButton.UIAElementExpand(const AId: Integer; AExpand: Boolean);
begin
  // 단일요소 — 확장/축소 개념 없음(no-op).
end;

function TFlatButton.UIASelected: Boolean;
begin
  Result := False;
end;

procedure TFlatButton.UIASelectSelf;
begin
  // 선택 항목형 컨트롤 아님(no-op).
end;

procedure TFlatButton.UIAElementToggle(const AId: Integer);
begin
  // 토글 가능한 내부 요소 없음(no-op).
end;

function TFlatButton.UIARange: TUIARange;
begin
  Result := Default(TUIARange);
  Result.ReadOnly := True;
end;

procedure TFlatButton.UIARangeSetValue(const AValue: Double);
begin
  // RangeValue 패턴 미지원 — 무동작.
end;

function TFlatButton.UIAExpanded: Boolean;
begin
  Result := False;
end;

procedure TFlatButton.UIAExpandSelf(const AExpand: Boolean);
begin
  // 확장 개념 없음 — 드롭다운/스플릿 버튼이 override 한다.
end;

{$ENDREGION}

{$REGION 'TButtonControl'}

function TButtonControl.PaintsFormFontColor: Boolean;
begin
  { 제 바탕(강조색)이 있다. 델파이의 단추도 글자색은 Windows 의 것이다 }
  Result := False;
end;

function TButtonControl.SetDisplayText(const AValue: string): Boolean;
begin
  Caption := AValue;
  Result := True;
end;

constructor TButtonControl.Create(AOwner: TComponent);
begin
  inherited;

  { csClickEvents out: MouseUp and KeyUp click it their own way (DoClick: a check box toggles there); the surface's
    click after a mouse up would send OnClick a second time - as Delphi's buttons, which click by BN_CLICKED }
  ControlStyle := ControlStyle - [csClickEvents, csDoubleClicks];
  TabStop := True;
end;

procedure TButtonControl.ApplySizeMetrics;
begin
  if FSize = bsCustom then
  begin
    Exit;
  end;

  var LM := ButtonMetrics(FSize);
  FApplyingSize := True;
  try
    Height := MulDiv(LM.Height, FCurrentPPI, 96);
    GiveFontSize(LM.FontSize);
  finally
    FApplyingSize := False;
  end;
end;

procedure TButtonControl.ChangeScale(M, D: Integer; isDpiChange: Boolean);
begin
  // DPI 변경에 따른 VCL 자동 스케일링(자식 SetBounds 호출 포함) 동안에는
  // SetBounds 가드가 사용자 리사이즈로 오인해 Custom 으로 강등하지 않도록 가드한다.
  FApplyingSize := True;
  try
    inherited;
  finally
    FApplyingSize := False;
  end;
end;

function TButtonControl.ButtonState: TControlStyleState;
begin
  Result := ResolveButtonState(Enabled, FPressed, FHot);
end;

procedure TButtonControl.CMMouseEnter(var AMsg: TMessage);
begin
  inherited;

  FHot := True;
  ChangeVisualState(ButtonState);
  Invalidate;
end;

procedure TButtonControl.CMMouseLeave(var AMsg: TMessage);
begin
  inherited;

  FHot := False;
  FPressed := False;
  ChangeVisualState(ButtonState);
  Invalidate;
end;

procedure TButtonControl.Click;
begin
  if Enabled then
    DoClick;
end;

procedure TButtonControl.DoClick;
begin
  { 연결된 액션이 있으면 그것을 실행한다(DispatchControlClick 참조). }
  DispatchControlClick(Self, FOnClick);
end;

procedure TButtonControl.DoEnter;
begin
  inherited;

  Invalidate;
end;

procedure TButtonControl.DoExit;
begin
  inherited;

  Invalidate;
end;

procedure TButtonControl.KeyDown(var AKey: Word; AShift: TShiftState);
begin
  inherited;

  if (AKey = VK_SPACE) or ((AKey = VK_RETURN) and PressesOnEnter) then
  begin
    { 누르고 있는 키의 반복으로는 눌리지 않는다 — 앞 칸에서부터 누르고 온 키일 수 있다. }
    if Enabled and not Vcl.Base.Controls.KeyIsRepeated then
    begin
      FPressed := True;
      Invalidate;
    end;
  end;
end;

function TButtonControl.PressesOnEnter: Boolean;
begin
  Result := True;
end;

procedure TButtonControl.KeyUp(var AKey: Word; AShift: TShiftState);
begin
  if FPressed and ((AKey = VK_SPACE) or ((AKey = VK_RETURN) and PressesOnEnter)) then
  begin
    FPressed := False;
    ChangeVisualState(ButtonState);
    Invalidate;

    if Enabled then
    begin
      DoClick;
    end;
  end;

  inherited;
end;

procedure TButtonControl.MouseDown(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer);
begin
  if (AButton = mbLeft) and Enabled then
  begin
    FPressed := True;
    ChangeVisualState(ButtonState);
    Invalidate;
  end;

  inherited;
end;

procedure TButtonControl.MouseUp(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer);
begin
  if (AButton = mbLeft) and FPressed then
  begin
    FPressed := False;
    ChangeVisualState(ButtonState);
    Invalidate;

    if Enabled and PtInRect(ClientRect, Point(AX, AY)) then
    begin
      DoClick;
    end;
  end;

  inherited;
end;

procedure TButtonControl.SetBounds(ALeft, ATop, AWidth, AHeight: Integer);
begin
  // 프리셋 적용 중이 아닌데 높이가 사용자에 의해 바뀌면 Custom 으로 전환
  if (not FApplyingSize) and (FSize <> bsCustom) and (AHeight <> Height) then
  begin
    FSize := bsCustom;
  end;

  inherited;
end;

procedure TButtonControl.SetSize(AValue: TButtonSize);
begin
  if FSize <> AValue then
  begin
    FSize := AValue;
    ApplySizeMetrics;
    Invalidate;
  end;
end;

procedure TButtonControl.WMGetDlgCode(var AMsg: TWMGetDlgCode);
begin
  { 체크·라디오는 Enter 로 눌리지 않는다 — 단추라고 답하면 EnterMovesFocus 폼이 Enter 를 기본 단추로 보낸다. }
  AMsg.Result := if PressesOnEnter then DLGC_BUTTON else 0;
end;

{$ENDREGION}

{$REGION 'TButton'}
function TCustomButton.TextBaseline: Single;
begin
  if Caption = '' then
  begin
    Exit(inherited TextBaseline);
  end;

  Result := CenteredTextBaseline(Font.Name, Font.Size, fsBold in Font.Style, fsItalic in Font.Style, CurrentPPI, Height);
end;

function TCustomButton.PagesLeave: Boolean;
begin
  Result := True;
end;

constructor TCustomButton.Create(AOwner: TComponent);
begin
  inherited;

  FConfirmSeconds := CONFIRM_SECONDS_DEFAULT;
  FDisplay := bdIconText;
  FFinishesEdit := True;
  FIconPosition := ipLeft;
  FImageIndex := -1;
  FRadius := -1;
  FVariant := bvDefault;
  Width := 80;
  Height := 26;
end;

destructor TCustomButton.Destroy;
begin
  SetImages(nil);   // 리스너 해제 + free-notification 제거
  inherited;
end;

procedure TCustomButton.ImagesChanged(ASender: TObject);
begin
  Invalidate;
end;

procedure TCustomButton.Notification(AComponent: TComponent; Operation: TOperation);
begin
  inherited;
  if (Operation = opRemove) and (AComponent = FImages) then
  begin
    // 파괴가 아닌 소유자 이탈(opRemove)에서도 변경 리스너를 해제한다 — 안 하면 살아있는
    // 리스트에 죽은 컨트롤의 콜백이 남아 지연 UAF 발생
    FImages.UnregisterChanges(ImagesChanged);
    FImages := nil;
    Invalidate;
  end;
end;

procedure TCustomButton.SetImages(AValue: TImageList);
begin
  if FImages = AValue then
  begin
    Exit;
  end;

  if Assigned(FImages) then
  begin
    FImages.UnregisterChanges(ImagesChanged);
    FImages.RemoveFreeNotification(Self);
  end;

  FImages := AValue;

  if Assigned(FImages) then
  begin
    FImages.FreeNotification(Self);
    FImages.RegisterChanges(ImagesChanged);
  end;

  Invalidate;
end;

procedure TCustomButton.SetImageIndex(AValue: Integer);
begin
  if FImageIndex <> AValue then
  begin
    FImageIndex := AValue;
    Invalidate;
  end;
end;

{ 캡션이 넘치면 그만큼만 넓힌다. 줄이지 않는 것이 이 규칙의 핵심 — 줄이면 나란히 놓인
  버튼들의 폭이 캡션 길이에 따라 들쭉날쭉해진다. }
procedure TCustomButton.FitCaptionWidth;
begin
  if not ButtonAutoFitCaption then
  begin
    Exit;
  end;

  { 줄을 바꾸는 단추는 넓히지 않는다 — 넓히면 줄이 바뀌지 않는다 }
  if FWordWrap then
  begin
    Exit;
  end;

  if (csLoading in ComponentState) or (csDestroying in ComponentState) then
  begin
    Exit;
  end;

  var LWanted := PreferredWidth;
  if LWanted > Width then
  begin
    Width := LWanted;
  end;
end;

procedure TCustomButton.Loaded;
begin
  inherited;

  { .dfm 을 다 읽은 뒤 한 번 — 디자인 폭이 번역·글꼴 때문에 모자란 경우만 넓어진다. }
  FitCaptionWidth;
end;

procedure TCustomButton.CMTextChanged(var AMsg: TMessage);
begin
  inherited;

  FitCaptionWidth;
  Invalidate;
end;

{ the form's default buttons drawn again: the dotted frame moves to and from them with the focus }
procedure RepaintDefaultButtons(AFrom: TCustomButton);

  procedure Walk(AControl: Vcl.Base.Controls.TControl);
  begin
    for var I := 0 to AControl.ChildCount - 1 do
    begin
      var Child := AControl.Children[I];
      if (Child is TCustomButton) and TCustomButton(Child).FDefault then
        Child.Invalidate;
      Walk(Child);
    end;
  end;

begin
  var Form := Vcl.Base.Forms.FormAround(AFrom);
  if Assigned(Form) and not (csDestroying in Form.ComponentState) then
    Walk(Form);
end;

procedure TCustomButton.DoEnter;
begin
  inherited;
  RepaintDefaultButtons(Self);
end;

procedure TCustomButton.DoExit;
begin
  inherited;
  FHoldsOff := False;
  { 다른 곳으로 갔으면 "한번 더"는 없던 일 — 돌아와 무심코 누른 것이 두 번째 누름이 되면 안 된다 }
  CancelConfirm;
  RepaintDefaultButtons(Self);
end;

function TCustomButton.GetConfirming: Boolean;
begin
  Result := FConfirmLeft > 0;
end;

function TCustomButton.IsConfirmSecondsStored: Boolean;
begin
  Result := FConfirmSeconds <> CONFIRM_SECONDS_DEFAULT;
end;

procedure TCustomButton.SetConfirm(AValue: Boolean);
begin
  if FConfirm <> AValue then
  begin
    FConfirm := AValue;

    if not AValue then
    begin
      CancelConfirm;
    end;
  end;
end;

procedure TCustomButton.SetConfirmSeconds(AValue: Integer);
begin
  FConfirmSeconds := Max(1, AValue);
end;

function TCustomButton.ConfirmText: string;
begin
  Result := FConfirmCaption;

  if Result = '' then
  begin
    Result := SRes(@SButtonConfirmAgain);
  end;

  Result := Format('%s (%d)', [Result, FConfirmLeft]);
end;

procedure TCustomButton.StartConfirm;
begin
  FConfirmLeft := FConfirmSeconds;

  if FConfirmTimer = nil then
  begin
    FConfirmTimer := TTimer.Create(Self);
    FConfirmTimer.Interval := 1000;
    FConfirmTimer.OnTimer := ConfirmTick;
  end;

  FConfirmTimer.Enabled := True;

  { 안내 글이 단추보다 길면 기다리는 동안만 넓힌다. 오른쪽에 붙은 단추는 왼쪽으로 늘린다. }
  var LNeeded := WidthFor(ConfirmText);

  if LNeeded > Width then
  begin
    FConfirmWidth := Width;

    if (akRight in Anchors) and not (akLeft in Anchors) then
    begin
      SetBounds(Left - (LNeeded - Width), Top, LNeeded, Height);
    end
    else
    begin
      Width := LNeeded;
    end;
  end;

  Invalidate;
end;

procedure TCustomButton.CancelConfirm;
begin
  if FConfirmLeft = 0 then
  begin
    Exit;
  end;

  FConfirmLeft := 0;

  if FConfirmTimer <> nil then
  begin
    FConfirmTimer.Enabled := False;
  end;

  if FConfirmWidth > 0 then
  begin
    var LGrown := Width - FConfirmWidth;

    if (akRight in Anchors) and not (akLeft in Anchors) then
    begin
      SetBounds(Left + LGrown, Top, FConfirmWidth, Height);
    end
    else
    begin
      Width := FConfirmWidth;
    end;

    FConfirmWidth := 0;
  end;

  Invalidate;
end;

procedure TCustomButton.ConfirmTick(ASender: TObject);
begin
  if FConfirmLeft <= 1 then
  begin
    CancelConfirm;
  end
  else
  begin
    Dec(FConfirmLeft);
    Invalidate;
  end;
end;

function TCustomButton.TakesEnter: Boolean;
begin
  if Focused then
    Exit(True);
  if not FDefault or not Enabled then
    Exit(False);
  var Form := Vcl.Base.Forms.FormAround(Self);
  Result := not Assigned(Form) or not (Form.FocusedInForm is TCustomButton);
end;

procedure TCustomButton.SetDefault(AValue: Boolean);
begin
  if FDefault <> AValue then
  begin
    FDefault := AValue;

    { one default button among the buttons side by side, the last one named: with two of them Enter went to the one
      made first, so a dialog that named OK still answered Cancel }
    if AValue and Assigned(Parent) and (ComponentState * [csLoading, csDesigning] = []) then
    begin
      for var I := 0 to Parent.ChildCount - 1 do
      begin
        var Beside := Parent.Children[I];
        if (Beside <> Self) and (Beside is TCustomButton) then
          TCustomButton(Beside).Default := False;
      end;
    end;

    { 주의: <b>여기서 Variant 를 건드리지 않는다.</b> <c>bvPrimary</c> 로 올리면
      「기본 단추」와 「주요 단추」가 같은 그림이 되고 되돌릴 수도 없다(한 번
      바꾼 Variant 는 Default 를 꺼도 남는다). 기본 단추는 색이 아니라 점선으로 표시한다(TakesEnter). }
    Invalidate;
  end;
end;

procedure TCustomButton.SetDescription(const AValue: string);
begin
  if FDescription <> AValue then
  begin
    FDescription := AValue;
    Invalidate;
  end;
end;

procedure TCustomButton.SetDisplay(AValue: TButtonDisplay);
begin
  if FDisplay <> AValue then
  begin
    FDisplay := AValue;
    Invalidate;
  end;
end;

{ 주의: 여기서 <c>&</c> 를 <b>미리 떼면</b> 안 된다.
  그러면 캔버스가 액셀러레이터 표시를 <b>볼 수 없어</b> 밑줄이 영영 그려지지 않는다 —
  Alt+C 는 듣는데(CMDialogChar 는 원문 Caption 을 본다) 밑줄만 없는 상태가 된다.
  '&' 해석은 <see cref="Vcl.Direct2D.TD2DCanvas"/> 의 몫이다(StripAccelerator +
  키보드 큐). 버튼은 원문을 그대로 넘긴다. }

function TCustomButton.GetActionLinkClass: TControlActionLinkClass;
begin
  Result := TPushActionLink;
end;

procedure TCustomButton.ActionChange(Sender: TObject; CheckDefaults: Boolean);
begin
  inherited;

  if not (Sender is TCustomAction) then
  begin
    Exit;
  end;

  var LAct := TCustomAction(Sender);

  { TControl.ActionChange 가 Caption/Enabled/Visible/Hint 를 이미 처리했다.
    액션 링크가 모르는 것만 여기서 옮긴다. }
  if not FollowingAction and (not CheckDefaults or (FImageIndex = -1)) then
  begin
    ImageIndex := LAct.ImageIndex;
  end;

  if (LAct.ImageName <> '') and (not CheckDefaults or (IconName = '')) then
  begin
    IconName := LAct.ImageName;
  end;
end;

procedure TCustomButton.SetCommand(AValue: TCommand);
begin
  FCommand := AValue;
  if FCommand <> nil then
    Caption := FCommand.Caption;

  Invalidate;
end;

procedure TCustomButton.SetLangKey(const AValue: string);
begin
  FLangKey := AValue;
  ApplyLanguage;
end;

type
  TButtonKindInfo = record
    Icon: string;
    LangKey: string;
    Default: PResStringRec;     { 컴포넌트 내장 기본 캡션 — 앱이 LangKey 를 정의하면 그 값으로 오버라이드 }
    DlgResult: TModalResult;
  end;

const
  BUTTON_KIND_INFO: array[TButtonKind] of TButtonKindInfo = (
    (Icon: '';          LangKey: '';             Default: nil;                       DlgResult: mrNone),    // bkNone
    (Icon: 'check';     LangKey: 'btn.ok';       Default: @SButtonKindOkDefault;       DlgResult: mrOk),      // bkOK
    (Icon: 'close';     LangKey: 'btn.cancel';   Default: @SButtonKindCancelDefault;   DlgResult: mrCancel),  // bkCancel
    (Icon: 'check';     LangKey: 'btn.yes';      Default: @SButtonKindYesDefault;      DlgResult: mrYes),     // bkYes
    (Icon: 'close';     LangKey: 'btn.no';       Default: @SButtonKindNoDefault;       DlgResult: mrNo),      // bkNo
    (Icon: 'close';     LangKey: 'btn.close';    Default: @SButtonKindCloseDefault;    DlgResult: mrCancel),  // bkClose
    (Icon: 'file-save'; LangKey: 'btn.save';     Default: @SButtonKindSaveDefault;     DlgResult: mrOk),      // bkSave
    (Icon: 'trash';     LangKey: 'btn.delete';   Default: @SButtonKindDeleteDefault;   DlgResult: mrNone),    // bkDelete
    (Icon: 'add';       LangKey: 'btn.add';      Default: @SButtonKindAddDefault;      DlgResult: mrNone),    // bkAdd
    (Icon: 'edit';      LangKey: 'btn.edit';     Default: @SButtonKindEditDefault;     DlgResult: mrNone),    // bkEdit
    (Icon: 'check';     LangKey: 'btn.apply';    Default: @SButtonKindApplyDefault;    DlgResult: mrNone),    // bkApply
    (Icon: 'refresh';   LangKey: 'btn.refresh';  Default: @SButtonKindRefreshDefault;  DlgResult: mrNone),    // bkRefresh
    (Icon: 'export';    LangKey: 'btn.export';   Default: @SButtonKindExportDefault;   DlgResult: mrNone),    // bkExport
    (Icon: 'search';    LangKey: 'btn.search';   Default: @SButtonKindSearchDefault;   DlgResult: mrNone),    // bkSearch
    (Icon: 'copy';      LangKey: 'btn.copy';     Default: @SButtonKindCopyDefault;     DlgResult: mrNone),    // bkCopy
    (Icon: 'settings';  LangKey: 'btn.settings'; Default: @SButtonKindSettingsDefault; DlgResult: mrNone),    // bkSettings
    (Icon: 'info';      LangKey: 'btn.help';     Default: @SButtonKindHelpDefault;     DlgResult: mrNone)     // bkHelp
  );

procedure TCustomButton.ApplyLanguage;
begin
  { Kind 버튼: 앱이 LangKey 를 정의하면 그 값, 없으면 컴포넌트 내장 기본 캡션(SLangDef).
    이로써 .lang 키가 없는 앱에서도 동작하고, 앱이 키를 주면 오버라이드된다. }
  if FKind <> bkNone then
    Caption := SLangDef(BUTTON_KIND_INFO[FKind].LangKey, SRes(BUTTON_KIND_INFO[FKind].Default))
  else
  if FLangKey <> '' then
    Caption := SLang(FLangKey);
end;

function TCustomButton.ContentPadding: TRect;
begin
  var LM := ButtonMetrics(Size);
  var LPadH := MulDiv(LM.PadH, FCurrentPPI, 96);
  var LPadV := MulDiv(LM.PadV, FCurrentPPI, 96);
  Result := Rect(LPadH, LPadV, LPadH, LPadV);
end;

function TCustomButton.PreferredWidth: Integer;
begin
  Result := WidthFor(Caption);
end;

function TCustomButton.WidthFor(const ACaption: string): Integer;
begin
  var LM := ButtonMetrics(Size);
  var LPad := ContentPadding;

  { 주의: 자기 D2D 는 <b>화면에 붙기 전에는 없다</b>. 그때 현재 Width 로 물러나면 "폭을 물어봤는데
    지금 폭을 그대로 돌려주는" 셈이라 아무것도 고쳐지지 않는다 — 실제로 그렇게 조용히
    no-op 이 됐다(밴드 버튼이 계속 잘렸다). 배치는 보통 표시 전에 하므로, 없으면 재기 전용
    캔버스를 만들어서라도 잰다. }
  var LCanvas := D2D;
  var LTemp: TD2DCanvas := nil;
  try
    if LCanvas = nil then
    begin
      LTemp := TD2DCanvas.Create;
      LTemp.PPI := CurrentPPI;   { 주의: 재는 배율과 그리는 배율을 맞춘다 — 갈리면 상자가 글자보다 작게 잡힌다 }
      LCanvas := LTemp;
    end;

    { 주의: 글꼴도 <b>그리는 쪽과 같은 규칙</b>으로 고른다 — Paint 는 스타일시트 값을 먼저 보고
      없을 때만 Font 를 쓴다. 여기서 Font 만 보면 시트가 더 큰 글꼴을 주는 순간 잰 값이
      작아져, 폭을 넓혔는데도 글자가 잘린다. }
    var LStyle := ResolvedStyle(ssNormal);

    Result := MeasureButtonContentWidth(LCanvas, FDisplay, FIconName, ACaption,
      MulDiv(LM.IconSize, FCurrentPPI, 96),
      MulDiv(LM.Gap, FCurrentPPI, 96),
      Rect(PickInt(MulDiv(LStyle.PadLeft, FCurrentPPI, 96), LPad.Left), 0, PickInt(MulDiv(LStyle.PadRight, FCurrentPPI, 96), LPad.Right), 0),
      PickStr(LStyle.FontName, Font.Name), PickInt(LStyle.FontSize, Font.Size),
      LStyle.FontStyleSet and (fsBold in LStyle.FontStyle));

    { 주의: 여유를 <b>한 글자분</b> 둔다. 딱 맞게 주면 트리밍이 마지막 글자를 먹는데, 실측값이
      실제 렌더 폭보다 좁게 나오는 경우가 있어 1~2px 여유로는 모자란다 — 폰트 이름이
      해석되지 않아(예: system.font 키 없음) DirectWrite 가 대체 글꼴로 그리면 잰 값과
      그린 값이 벌어진다. 버튼은 필요할 때만 넓어지므로 여유를 두는 편이 안전하다. }
    Result := Result + MulDiv(12, FCurrentPPI, 96);
  finally
    LTemp.Free;
  end;
end;

procedure TCustomButton.ThemeChanged;
begin
  if FCommand <> nil then
    Enabled := FCommand.Enabled;

  Invalidate;
end;

function TCustomButton.InputRoot(AForm: Vcl.Base.Forms.TForm): TWinControl;
begin
  Result := AForm;
  var LScope := FindModalScope(Self);
  if Assigned(LScope) and ((LScope as TObject) is TWinControl) then
  begin
    Result := TWinControl(LScope as TObject);
  end;
end;

function TCustomButton.InputsRead: Boolean;
begin
  Result := True;
  if FCancel or (csDesigning in ComponentState) or RefusesInput(FModalResult) or
    not (FDefault or AcceptsInput(FModalResult)) then
  begin
    Exit;
  end;

  var LForm := Vcl.Base.Forms.FormAround(Self);
  if Assigned(LForm) and not ((LForm is TCustomForm) and TCustomForm(LForm).AllowsUnreadInput) then
  begin
    Result := CheckInputsRead(InputRoot(LForm));
  end;
end;

function TCustomButton.ValidateBeforeClick: Boolean;
begin
  var LForm := Vcl.Base.Forms.FormAround(Self);
  if LForm = nil then
  begin
    Exit(True);
  end;

  var LRoot := InputRoot(LForm);
  if LForm is TCustomForm then
  begin
    Exit(ValidateInputsIn(LRoot, TCustomForm(LForm).Validator));
  end;

  if GButtonValidator = nil then
  begin
    GButtonValidator := TValidator.Create;
  end;

  Result := ValidateInputsIn(LRoot, GButtonValidator);
end;

procedure TCustomButton.DoClick;
begin
  var LGivingUp := GivesUpInput and not (csDesigning in ComponentState) and
    Vcl.Base.Controls.BeginGiveUp(WindowControl);
  try
    RunClick;
  finally
    Vcl.Base.Controls.EndGiveUp(LGivingUp);
  end;
end;

procedure TCustomButton.RunClick;
begin
  { 화면에 보이는 것과 다른 값이 저장되지 않게. Enter·단축 글쇠·마우스·코드의 Click 이 모두 여기로 온다 }
  if not InputsRead then
  begin
    Exit;
  end;

  { 한 번 더 눌러야 하는 단추: 첫 누름은 기다리기만 시작한다 }
  if FConfirm and not (csDesigning in ComponentState) then
  begin
    if FConfirmLeft = 0 then
    begin
      StartConfirm;
      Exit;
    end;

    CancelConfirm;
  end;

  { 검증이 먼저 — 실패하면 명령도, 창 닫기도, OnClick 도 없다. }
  { 포커스를 받지 않는 단추(TabStop 을 끈 것)를 마우스로 눌렀다: 치던 칸이 아직 떠나지 않았다 }
  if FFinishesEdit and not Focused and not GivesUpInput and not (csDesigning in ComponentState) and IsAboutField and
    not Vcl.Base.Controls.FinishEditBefore(if Assigned(FCommand) then TObject(FCommand) else Action) then
  begin
    Exit;
  end;

  if FValidates and not (csDesigning in ComponentState) and not ValidateBeforeClick then
  begin
    Exit;
  end;

  if (FCommand <> nil) and FCommand.Enabled then
  begin
    FCommand.Execute;
  end;

  { 주의: <b><c>OnClick</c> 보다 <u>먼저</u> 세운다 — VCL <c>TCustomButton</c> 과 같은 순서다.</b>
    그래야 표준 관용구인 <b>검증 후 거부</b>가 된다:

      <c>procedure TMyForm.OkClick(ASender: TObject);</c>
      <c>begin</c>
      <c>  if not Valid then ModalResult := mrNone;   // 창을 닫지 않는다</c>
      <c>end;</c>

    <c>inherited</c>(=<c>OnClick</c>) <b>뒤에</b> 세우면, 핸들러가 폼의
    <c>ModalResult</c> 를 <c>mrNone</c> 으로 되돌려도 <b>곧바로 덮여</b> 창이 닫힌다
    (<see cref="TDialogFooter"/> 가 확인·취소에 ModalResult 를 기본으로 준다). }
  if FModalResult <> mrNone then
  begin
    { 폼 안 대화상자에 들어 있으면 그 대화상자가 결과를 받는다 — 폼이 아니라. }
    var LScope := FindModalScope(Self);
    if Assigned(LScope) then
    begin
      LScope.SetScopeModalResult(FModalResult);
    end
    else
    begin
      var LForm := Vcl.Base.Forms.FormAround(Self);
      if LForm <> nil then
      begin
        LForm.ModalResult := FModalResult;
      end;
    end;
  end;

  inherited DoClick;
end;

procedure TCustomButton.SetIconName(const AValue: string);
begin
  if FIconName <> AValue then
  begin
    FIconName := AValue;
    Invalidate;
  end;
end;

procedure TCustomButton.SetIconPosition(AValue: TIconPosition);
begin
  if FIconPosition <> AValue then
  begin
    FIconPosition := AValue;
    Invalidate;
  end;
end;

procedure TCustomButton.SetKind(AValue: TButtonKind);
begin
  if FKind = AValue then
  begin
    Exit;
  end;

  FKind := AValue;
  if AValue <> bkNone then
  begin
    SetIconName(BUTTON_KIND_INFO[AValue].Icon);
    SetLangKey(BUTTON_KIND_INFO[AValue].LangKey);
    if BUTTON_KIND_INFO[AValue].DlgResult <> mrNone then
    begin
      FModalResult := BUTTON_KIND_INFO[AValue].DlgResult;
    end;

    { 다이얼로그 키 동작: 확인/저장 = 기본버튼(Enter), 취소/닫기/아니오 = 취소버튼(ESC) }
    if AValue in [bkOK, bkSave] then
    begin
      FDefault := True;
    end;

    if AValue in [bkCancel, bkClose, bkNo] then
    begin
      FCancel := True;
    end;
  end;

  Invalidate;
end;

procedure TCustomButton.SetRadius(AValue: Integer);
begin
  if FRadius <> AValue then
  begin
    FRadius := AValue;
    Invalidate;
  end;
end;

procedure TCustomButton.SetVariant(AValue: TButtonVariant);
begin
  if FVariant <> AValue then
  begin
    FVariant := AValue;
    Invalidate;
  end;
end;

procedure TCustomButton.SetWordWrap(AValue: Boolean);
begin
  if FWordWrap <> AValue then
  begin
    FWordWrap := AValue;
    Invalidate;
  end;
end;

procedure TCustomButton.DoPaintD2D(ACanvas: TD2DCanvas);
begin
  // a flat look keeps its corners square, except where this button's own radius (the property, or a style sheet's
  // border-radius) asks for round ones
  var LSquare := BeginStyledCorners(if FRadius >= 0 then FRadius else ResolvedStyle(ssNormal).Radius);
  try
    PaintButtonD2D(ACanvas);
  finally
    EndStyledCorners(LSquare);
  end;
end;

procedure TCustomButton.PaintButtonD2D(ACanvas: TD2DCanvas);
begin
  { 주의: <b>둥근 모서리 <u>바깥</u>을 먼저 부모색으로 지운다.</b>
    이 컨트롤은 윈도우드 + csOpaque 라 VCL 이 배경을 지워 주지 않고, 부모는
    WS_CLIPCHILDREN 이라 자식 자리를 칠하지 못한다(Vcl.Panel.pas:172). 그래서 아래에서
    FillRoundRect 만 하면 <b>네 모서리 픽셀이 아무도 칠하지 않은 채</b> 남아, 직전
    내용이 비쳐 모서리가 지저분하게 보인다(C++ 갤러리에서 눈에 띄었다).
    형제 격인 TFlatButton.Paint 는 처음부터 이렇게 지우고 있었다 — 여기만 빠져 있었다. }
  D2D.Clear(ParentBgColor);

  var LRect := ClientRect;
  var LState := ButtonState;

  var LVariant := FVariant;
  var LCaption := Caption;

  { 다시 누르기를 기다리는 중: 붉은 단추에 안내 글과 남은 초 }
  if FConfirmLeft > 0 then
  begin
    LVariant := bvDanger;
    LCaption := ConfirmText;
  end;

  { 주의: <b>기본 단추는 주요 단추가 아니다.</b> <c>FDefault</c> 를 <c>bvPrimary</c> 로
    올려 accent 로 칠하면 「확인」·「닫기」 같은 평범한 단추가 <b>테마에서 혼자
    튀는 덩어리</b>가 된다. 기본 단추는 「Enter 를 누르면 이것」이라는
    <u>안내</u>이지 「이걸 누르라」는 <u>권유</u>가 아니다. 색은 다른 단추와 같고, 아래의
    점선 사각형으로만 표시한다(TakesEnter). }
  var LColors := ButtonColors(LVariant, LState, Enabled);

  { 주의: 상태 전환 중이면 이전 상태 색과 섞는다 — 마우스를 올리고 내릴 때 색이 흐른다.
    ButtonColors 가 상태를 인자로 받으므로 이전 상태 색을 그대로 다시 얻을 수 있다. }
  if StateBlend < 1 then
  begin
    var LPrevColors := ButtonColors(LVariant, PrevVisualState, Enabled);

    LColors.Bg := BlendStateColor(LPrevColors.Bg, LColors.Bg);
    LColors.Fg := BlendStateColor(LPrevColors.Fg, LColors.Fg);
    LColors.Border := BlendStateColor(LPrevColors.Border, LColors.Border);
  end;

  var LStyle := ResolvedStyle(LState);

  { variant 자체를 파트 축으로 노출 — StyleClass 축과 별개로 프리셋이
    variant 별로(::primary/::danger 등) 색을 지정할 수 있다. 미지정 시
    ButtonColors 리터럴 그대로 폴백(회귀 0). }
  var LVariantStyle := ResolvedPartStyle(LowerCase(LVariant.ToString), LState);

  { 크기 메트릭 — Size 프리셋(bsCustom 이면 Medium 폴백) + DPI 스케일 }
  var LM := ButtonMetrics(Size);
  var LRadiusLogical: Integer;
  if FRadius >= 0 then
  begin
    LRadiusLogical := FRadius;
  end
  else if LStyle.Radius >= 0 then
  begin
    { 스타일시트의 border-radius (속성으로 정한 Radius 다음) }
    LRadiusLogical := LStyle.Radius;
  end
  else
  begin
    LRadiusLogical := LM.Radius;
  end;
  var LRadius := MulDiv(LRadiusLogical, FCurrentPPI, 96);

  { 배경 — StyleClass Bg 우선, 그다음 variant 파트, 미지정 시 Variant 색 }
  var LBg: TColor;
  if ResolveStyleColor(LStyle.Bg, PickColor(LVariantStyle.Bg, LColors.Bg), LBg) then
  begin
    if LRadius > 0 then
    begin
      D2D.FillRoundRect(LRect, LRadius, LBg);
    end
    else
    begin
      D2D.FillRect(LRect, LBg);
    end;
  end;

  { 테두리 — StyleClass BorderColor 우선, 그다음 variant 파트, 미지정 시 Variant 색 }
  var LBorderWidth := PickFloat(LStyle.BorderWidth, 1.0);
  var LBorderColor: TColor;
  if ResolveStyleColor(LStyle.BorderColor, PickColor(LVariantStyle.BorderColor, LColors.Border), LBorderColor) then
  begin
    if LRadius > 0 then
    begin
      D2D.DrawRoundRectOutline(LRect, LRadius, LBorderColor, 1.0, LBorderWidth);
    end
    else
    begin
      D2D.DrawRect(LRect, LBorderColor, 1.0, LBorderWidth);
    end;
  end;

  { 텍스트 색 — StyleClass Fg 우선, 그다음 variant 파트, 미지정 시 Variant 색 }
  var LFgDraw: Boolean;
  var LFg := StyleTextColor(LStyle, PickColor(LVariantStyle.Fg, LColors.Fg), LFgDraw);

  { 콘텐츠 — 공용 엔진. 메트릭은 DPI 스케일해 전달.
    주의: 캡션은 <b>원문 그대로</b> 넘긴다 — '&' 를 떼고 밑줄을 긋는 것은 캔버스의 몫이다. }
  if LFgDraw then
  begin
    var LIconSz := MulDiv(LM.IconSize, FCurrentPPI, 96);
    var LGap := MulDiv(LM.Gap, FCurrentPPI, 96);
    var LPad := ContentPadding;
    { 스타일시트의 padding(미지정인 쪽은 크기 프리셋의 값) }
    if LStyle.PadLeft >= 0 then LPad.Left := MulDiv(LStyle.PadLeft, FCurrentPPI, 96);
    if LStyle.PadTop >= 0 then LPad.Top := MulDiv(LStyle.PadTop, FCurrentPPI, 96);
    if LStyle.PadRight >= 0 then LPad.Right := MulDiv(LStyle.PadRight, FCurrentPPI, 96);
    if LStyle.PadBottom >= 0 then LPad.Bottom := MulDiv(LStyle.PadBottom, FCurrentPPI, 96);

    { Images/ImageIndex 우선 — 유효하면 해당 아이콘을 DrawButtonContent 에 직접 전달 }
    var LImgIcon: TSvgIcon := nil;
    if Assigned(FImages) and FImages.IsValidIndex(FImageIndex) then
    begin
      LImgIcon := FImages.GetIcon(FImageIndex);
    end;

    { 설명(description) 보조텍스트 — ::description 부분 스타일(미지정 시 기존 = 회귀 0) }
    var LDescStyle := ResolvedPartStyle('description', LState);
    var LDescFg: TColor;
    ResolveStyleColor(LDescStyle.Fg, Theme('text.secondary'), LDescFg);

    DrawButtonContent(D2D, LRect, FDisplay, FIconPosition,
      FIconName, LCaption, FDescription,
      LIconSz, LGap, LPad, LFg, LDescFg,
      PickStr(LStyle.FontName, Font.Name), PickInt(LStyle.FontSize, Font.Size), LImgIcon,
      LStyle.FontStyleSet and (fsBold in LStyle.FontStyle), FWordWrap, Enabled);
  end;

  { Enter 를 받는 단추(포커스가 있는 단추, 없으면 기본 단추) — Windows 관례대로 글자색 점선 사각형.
    주의: 강조색 실선 링을 썼더니 버튼 안에 별개의 상자가 든 것처럼 보였다. 색은 테두리·강조선과
      헷갈리지 않도록 그 버튼의 글자색을 쓰고, 위치는 글자를 감싸도록 안쪽으로 더 들인다. }
  if TakesEnter then
  begin
    { 오피스처럼 가는 실선 고리 — 점선 사각형은 옛 Windows 의 것이고 강조 단추 위에서 지저분했다 }
    { 주의: 고리는 포커스가 실제로 있을 때만 — 입력 칸에 캐럿이 있는데 기본 단추에도 고리가 있으면
      포커스가 두 곳인 것처럼 보인다. 포커스 없이 Enter 만 받는 기본 단추는 테두리를 강조색으로 한다. }
    if Focused then
    begin
      var LInset := MulDiv(2, FCurrentPPI, 96);
      D2D.DrawRoundRectOutline(
        Rect(LRect.Left + LInset, LRect.Top + LInset,
             LRect.Right - LInset, LRect.Bottom - LInset),
        Max(0, LRadius - LInset), LFg, 0.8, 1.0);
    end
    else
    begin
      D2D.DrawRoundRectOutline(LRect, LRadius, Theme('accent'), 1.0, 1.0);
    end;
  end;
end;

procedure TCustomButton.MouseDown(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer);
begin
  { 주의: <b>포커스 이동은 베이스가 이미 한다</b> — <c>TCustomControl.MouseDown</c> 이
    <c>TabStop</c> 인 컨트롤에만 준다("툴바 플랫버튼·팝업 콘텐츠(TabStop=False)는 제외돼
    포커스를 빼앗지 않는다"). 여기서 <b><c>TabStop</c> 을 보지 않고 한 번 더</b> 부르면
    그 규약이 <b>이 클래스에서만 깨진다</b> — <c>TabStop := False</c> 로 세워도 클릭하면
    포커스를 가져간다.
    주의: <c>TabStop</c> 기본값이 True 라 <b>보통 단추의 동작은 그대로</b>다. 달라지는 것은
    「포커스 대상이 아니라고 <b>명시한</b>」 단추뿐이고, 그것이 바로 의도한 바다. }
  inherited;
end;

procedure TCustomButton.WMGetDlgCode(var AMsg: TWMGetDlgCode);
begin
  AMsg.Result := DLGC_BUTTON;

  if FDefault then
    AMsg.Result := AMsg.Result or DLGC_DEFPUSHBUTTON;
end;

function TCustomButton.IsAboutField: Boolean;
begin
  if not TabStop then
  begin
    Exit(True);
  end;

  var LForm := Vcl.Base.Forms.FormAround(Self);
  Result := Assigned(LForm) and (LForm.FocusedInForm <> nil) and
    (Vcl.Base.Forms.FormAround(LForm.FocusedInForm) = LForm);
end;

function TCustomButton.GivesUpInput: Boolean;
begin
  Result := FCancel or (FModalResult in [mrCancel, mrClose, mrAbort]);
end;

function TCustomButton.FocusOnClick: Boolean;
begin
  Result := inherited FocusOnClick;
  if Result and GivesUpInput and not (csDesigning in ComponentState) then
  begin
    { 필드가 받지 않는 값이면 칸을 떠날 수 없어 취소가 눌리지 않는다. 창이 닫히지 않으면 고치던 칸에 그대로 있다 }
    var LWindow := WindowControl;
    Result := not Assigned(LWindow) or not Assigned(LWindow.TypedHolder);
  end;
end;

function TCustomButton.FinishFormEdit: Boolean;
begin
  if GivesUpInput then
  begin
    Exit(True);
  end;

  var LForm := Vcl.Base.Forms.FormAround(Self);
  Result := not Assigned(LForm) or LForm.FinishFocusedEdit;
  { 저장한 뒤의 Esc 가 저장하기 전 값으로 되돌리지 않게 }
  if Result and Assigned(LForm) then
  begin
    LForm.KeepFocusedEdit;
  end;
end;

procedure TCustomButton.CMDialogChar(var AMsg: TCMDialogChar);
begin
  if IsAccel(AMsg.CharCode, Caption) and Enabled and Visible then
  begin
    { 확정하며 부른 OnChange 가 단추를 껐을 수 있다 }
    if FinishFormEdit and Enabled then
    begin
      DoClick;
    end;

    AMsg.Result := 1;
  end
  else
    inherited;
end;

{ 누를 수 있고(조상까지 켜져 있고 보이고), 포커스와 같은 폼 안 대화상자 범위에 있는가. TabStop 은 보지 않는다 — Tab 으로
  가지 않는 기본 단추도 Enter 는 받는다. }
function TCustomButton.AcceptsDialogKey: Boolean;

  function ScopeObject(AControl: TControl): TObject;
  begin
    Result := nil;
    var LScope := FindModalScope(AControl);
    if Assigned(LScope) then
    begin
      Result := LScope as TObject;
    end;
  end;

begin
  if not Enabled or not Visible then
  begin
    Exit(False);
  end;

  var LParent := Parent;
  while Assigned(LParent) do
  begin
    if not LParent.Enabled or not LParent.Visible then
    begin
      Exit(False);
    end;

    LParent := LParent.Parent;
  end;

  var LForm := Vcl.Base.Forms.FormAround(Self);
  if not Assigned(LForm) or not Assigned(LForm.FocusedInForm) then
  begin
    Exit(True);
  end;

  Result := ScopeObject(LForm.FocusedInForm) = ScopeObject(Self);
end;

function TCustomButton.OnEntryForm: Boolean;
begin
  Result := Vcl.Forms.UsesKeyEntry(Self);
end;

procedure TCustomButton.HoldOff(AMilliseconds: Cardinal);
begin
  FHoldsOff := True;
  FHeldOffUntil := Cardinal(GetMessageTime) + AMilliseconds;
end;

function TCustomButton.HeldOff: Boolean;
begin
  { 메시지가 온 때로 잰다 — 앞 일이 오래 걸려 줄에 밀려 있던 키도 그때의 키다 }
  Result := FHoldsOff and (Int32(FHeldOffUntil - Cardinal(GetMessageTime)) > 0);
end;

function TCustomButton.IsEnterTarget: Boolean;
begin
  Result := FDefault and CanFocus and AcceptsDialogKey;
end;

procedure TCustomButton.KeyPress(var AKey: Char);
begin
  inherited;

  if (AKey > ' ') and OnEntryForm then
  begin
    HoldOff(TYPED_RUN_MS);
  end;
end;

procedure TCustomButton.KeyDown(var AKey: Word; AShift: TShiftState);
begin
  { 한글로 쳐도 글자다 }
  if (AKey = VK_PROCESSKEY) and OnEntryForm then
  begin
    HoldOff(TYPED_RUN_MS);
  end;

  if (AKey = VK_SPACE) and HeldOff then
  begin
    HoldOff(TYPED_RUN_MS);
    AKey := 0;
    Exit;
  end;

  inherited;
end;

procedure TCustomButton.CMDialogKey(var AMsg: TCMDialogKey);
begin
  { 글자가 이어진 끝의 Enter(단추에 대고 찍은 스캐너, 칸인 줄 알고 친 손)와, 이 단추로 옮겨 온 Enter 에 바로 붙은 Enter
    (Enter 를 두 번 보내는 스캐너)는 누르지 않는다. }
  if (AMsg.CharCode = VK_RETURN) and Focused and HeldOff then
  begin
    HoldOff(FOLLOWING_ENTER_MS);
    AMsg.Result := 1;
    Exit;
  end;

  { 주의: 폼은 CM_DIALOGKEY 를 자식 전부에 차례로 돌린다(꺼진 판 안까지). 그래서 누를 수 없는 단추와 다른 폼 안
    대화상자(IModalScope) 쪽 단추는 받지 않는다 — 그러지 않으면 대화상자 입력칸의 Enter 가 덮개 뒤 화면의 기본 단추를
    누르고 대화상자는 그대로 남는다. }
  if ((AMsg.CharCode = VK_RETURN) or (AMsg.CharCode = VK_ESCAPE)) and not AcceptsDialogKey then
  begin
    inherited;
    Exit;
  end;

  { Enter → 포커스된 버튼 또는 Default 버튼, Escape → Cancel 버튼 }
  if (AMsg.CharCode = VK_RETURN) and (Focused or FDefault) then
  begin
    { 확정하며 부른 OnChange 가 단추를 껐을 수 있다 }
    { 누르고 있는 Enter 의 반복은 받아서 버린다 — 저장이 거듭되거나, 이 Enter 로 막 열린 대화상자가 바로 닫힌다. }
    if not Vcl.Base.Controls.KeyIsRepeated and FinishFormEdit and AcceptsDialogKey then
    begin
      DoClick;
    end;

    AMsg.Result := 1;
  end
  else
  if (AMsg.CharCode = VK_ESCAPE) and FCancel then
  begin
    DoClick;
    AMsg.Result := 1;
  end
  else
    inherited;
end;

function TCustomButton.UIARole: TUIARole;
begin
  Result := urButton;
end;

function TCustomButton.UIAAccessKey: string;
begin
  Result := UIACaptionAccessKey(Caption);
end;

function TCustomButton.UIAName: string;
begin
  Result := UIACaptionName(Caption);
end;

function TCustomButton.UIAValue: string;
begin
  Result := '';
end;

function TCustomButton.UIAPatterns: TUIAPatterns;
begin
  Result := [upInvoke];
end;

function TCustomButton.UIAEnabled: Boolean;
begin
  Result := Enabled;
end;

procedure TCustomButton.UIAInvoke;
begin
  if Enabled then
  begin
    DoClick;
  end;
end;

function TCustomButton.UIAToggleState: TUIAToggle;
begin
  Result := utOff;
end;

procedure TCustomButton.UIAToggle;
begin
  // 버튼은 Toggle 패턴 미지원 — 무동작.
end;

function TCustomButton.UIAReadOnly: Boolean;
begin
  Result := True;
end;

procedure TCustomButton.UIASetValue(const AValue: string);
begin
  // 버튼은 Value 패턴 미지원 — 무동작.
end;

function TCustomButton.UIAElements: TUIAElements;
begin
  Result := nil;
end;

procedure TCustomButton.UIAElementInvoke(const AId: Integer);
begin
  // 단일 요소 — 내부 요소 없음.
end;

procedure TCustomButton.UIAElementSelect(const AId: Integer);
begin
  // 단일 요소 — 내부 요소 없음.
end;

procedure TCustomButton.UIAElementExpand(const AId: Integer; AExpand: Boolean);
begin
  // 단일요소 — 확장/축소 개념 없음(no-op).
end;

function TCustomButton.UIASelected: Boolean;
begin
  // 버튼은 선택 항목형 컨트롤 아님.
  Result := False;
end;

procedure TCustomButton.UIASelectSelf;
begin
  // 선택 항목형 컨트롤 아님(no-op).
end;

procedure TCustomButton.UIAElementToggle(const AId: Integer);
begin
  // 토글 가능한 내부 요소 없음(no-op).
end;

function TCustomButton.UIARange: TUIARange;
begin
  // 버튼은 RangeValue 패턴 미지원 — 기본값(전부 0) 반환.
  // 주의: 이 클래스에 Boolean 프로퍼티 Default(기본 버튼 여부)가 있어 전역 Default() 컴파일러
  // 내장 함수와 이름이 충돌한다 — 필드별로 직접 대입한다.
  Result.Value := 0;
  Result.Min := 0;
  Result.Max := 0;
  Result.SmallChange := 0;
  Result.LargeChange := 0;
  Result.ReadOnly := True;
end;

procedure TCustomButton.UIARangeSetValue(const AValue: Double);
begin
  // 버튼은 RangeValue 패턴 미지원 — 무동작.
end;

function TCustomButton.UIAExpanded: Boolean;
begin
  // ExpandCollapse 패턴 미지원(no-op).
  Result := False;
end;

procedure TCustomButton.UIAExpandSelf(const AExpand: Boolean);
begin
  // no-op.
end;

{$ENDREGION}

var
  ButtonsResStrings: array[0..16] of TResStringItem;

initialization
  ButtonsResStrings[0].Res := @SButtonKindOkDefault; ButtonsResStrings[0].Name := 'SButtonKindOkDefault';
  ButtonsResStrings[1].Res := @SButtonKindCancelDefault; ButtonsResStrings[1].Name := 'SButtonKindCancelDefault';
  ButtonsResStrings[2].Res := @SButtonKindYesDefault; ButtonsResStrings[2].Name := 'SButtonKindYesDefault';
  ButtonsResStrings[3].Res := @SButtonKindNoDefault; ButtonsResStrings[3].Name := 'SButtonKindNoDefault';
  ButtonsResStrings[4].Res := @SButtonKindCloseDefault; ButtonsResStrings[4].Name := 'SButtonKindCloseDefault';
  ButtonsResStrings[5].Res := @SButtonKindSaveDefault; ButtonsResStrings[5].Name := 'SButtonKindSaveDefault';
  ButtonsResStrings[6].Res := @SButtonKindDeleteDefault; ButtonsResStrings[6].Name := 'SButtonKindDeleteDefault';
  ButtonsResStrings[7].Res := @SButtonKindAddDefault; ButtonsResStrings[7].Name := 'SButtonKindAddDefault';
  ButtonsResStrings[8].Res := @SButtonKindEditDefault; ButtonsResStrings[8].Name := 'SButtonKindEditDefault';
  ButtonsResStrings[9].Res := @SButtonKindApplyDefault; ButtonsResStrings[9].Name := 'SButtonKindApplyDefault';
  ButtonsResStrings[10].Res := @SButtonKindRefreshDefault; ButtonsResStrings[10].Name := 'SButtonKindRefreshDefault';
  ButtonsResStrings[11].Res := @SButtonKindExportDefault; ButtonsResStrings[11].Name := 'SButtonKindExportDefault';
  ButtonsResStrings[12].Res := @SButtonKindSearchDefault; ButtonsResStrings[12].Name := 'SButtonKindSearchDefault';
  ButtonsResStrings[13].Res := @SButtonKindCopyDefault; ButtonsResStrings[13].Name := 'SButtonKindCopyDefault';
  ButtonsResStrings[14].Res := @SButtonKindSettingsDefault; ButtonsResStrings[14].Name := 'SButtonKindSettingsDefault';
  ButtonsResStrings[15].Res := @SButtonKindHelpDefault; ButtonsResStrings[15].Name := 'SButtonKindHelpDefault';
  ButtonsResStrings[16].Res := @SButtonConfirmAgain; ButtonsResStrings[16].Name := 'SButtonConfirmAgain';
  RegisterLangStrings('Vcl.Buttons', ButtonsResStrings);
  { 주의: 필드 없이 <c>.dfm</c> 에만 있는 단추를 되살리려면 등록이 필요하다 —
    <c>TReader</c> 는 폼의 published 필드 타입으로 먼저 찾고, 없으면
    <c>GetClass</c> 로 간다(등록 안 돼 있으면 <c>EClassNotFound</c>).
    자세한 기전은 <c>Vcl.Labels</c> 의 같은 자리 주석 참조.
    필드 없이 <c>.dfm</c> 에만 단추를 놓는 일은 실제로 생긴다.
    주의: <c>RegisterComponents</c>(팔레트)는 <c>RegisterClass</c> 를 부르지 않는다. }
  RegisterClasses([TButton, TSpeedButton, TImageButton, TMenuButton,
    TToggleButton, TSplitButton, TIconButton, TSegmentedButton, TBadge]);

finalization
  FreeAndNil(GButtonValidator);
  UnregisterLangStrings(ButtonsResStrings);

end.
