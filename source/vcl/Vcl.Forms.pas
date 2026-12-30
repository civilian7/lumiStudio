/// <summary>
///   Form class hierarchy.
///   TCustomForm: common base for theme and DWM (no caption bar, neutral).
///   TFramelessForm: frameless caption bar (TCaptionBar) + DWM frameless extension.
///   TForm: main window with the OS standard caption and border (derived directly from TCustomForm,
///            client separated by WMNCCalcSize, designer friendly).
///   TDialog: for modal dialogs (not resizable, modal z-order).
/// </summary>
unit Vcl.Forms;

interface

{$REGION 'uses'}
uses
  { First: the TColor and TCanvas here must not hide those of later units }
  Vcl.Base.Graphics,
  System.UITypes,
  System.Generics.Collections,
  System.SysUtils,
  System.Classes,
  System.Types,
  Vcl.WinControls,
  export Vcl.WinForms,
  Winapi.Messages,
  Winapi.Windows,
  Vcl.Bar,
  Vcl.Controls,
  Vcl.Mdi,
  export Vcl.Mdi.Background,   { The form's users see the values of MDIBackgroundStyle (mdbTile ...) }
  Vcl.TitleBarCtrls,
  System.Embeddable,
  Vcl.CommandManager,
  Vcl.Direct2D,
  System.Lang,
  System.Link,
  Vcl.Panel,
  Vcl.ScrollContent,
  Vcl.ScrollBox,
  Vcl.UIAProvider,
  Vcl.Style,
  Vcl.Themes,
  Vcl.Validator,
  Vcl.Base.Dialogs,  { TCountdown - remaining time of a dialog that closes by itself }
  Vcl.Timers,
  System.Value,
  System.Voice,
  Vcl.FieldKeys,
  Vcl.Color;
{$ENDREGION}

const
  /// <summary>
  ///   Internal message for calling DoStartUp
  /// </summary>
  { not WM_APP + 1 .. 15: the platform's (Vcl.Base.Controls.WM_UI_PAINT) }
  WM_STARTUP = WM_APP + 41;
  /// <summary>
  ///   Internal message that makes the window check again that it is on screen after the monitor layout changed
  ///   (<see cref="TCustomForm.EnsureOnScreen"/>).
  /// </summary>
  WM_ENSUREONSCREEN = WM_APP + 40;
  /// <summary>
  ///   Result value of a dialog closed by itself when <see cref="TDialog.Timeout"/> ran out. Differs from the value
  ///   of any button (<c>mrOk</c>=1 ...).
  /// </summary>
  TD_TIMEOUT = Vcl.Base.Dialogs.TD_TIMEOUT;

type
  /// <summary>Kind of section included in the settings popup.</summary>
  TCaptionSettingsSection = (
    cssThemes,
    cssLanguages,
    cssSettings
  );
  /// <summary>Set of settings popup sections.</summary>
  TCaptionSettingsSections = set of TCaptionSettingsSection;

  /// <summary>Whether it is a screen for entering data by keyboard. See <see cref="TCustomForm.KeyEntry"/>.</summary>
  TKeyEntry = (keApplication, keOff, keOn);

  /// <summary>
  ///   Validation asked right before the form closes by being accepted (OK, Yes) - <see cref="TCustomForm.OnValidate"/>.
  /// </summary>
  /// <param name="Sender">The form about to close.</param>
  /// <param name="AError">Why it is wrong. If filled the form does not close and shows this text.</param>
  /// <param name="AFocus">
  ///   Field to fix. If given, an error border and balloon are set on it and it gets focus. If <c>nil</c>, a warning
  ///   box reports it.
  /// </param>
  TFormValidateEvent = procedure(Sender: TObject; var AError: string; var AFocus: TWinControl) of object;

  /// <summary>Delphi puts it in this unit - the bar of one side of a scroll box and a form (that of
/// <c>Vcl.ScrollBox</c>).</summary>
  TControlScrollBar = Vcl.ScrollBox.TControlScrollBar;

  IDesignerHook = interface;

  /// <summary>Size at which the form is printed (<c>TCustomForm.PrintScale</c>).</summary>
  TPrintScale = (poNone, poProportional, poPrintToFit);

  /// <summary>
  ///   Base of frameless custom forms. Provides DWM integration and the theme.
  ///   The caption bar and frameless infrastructure is handled by TFramelessForm.
  ///   Do not instantiate it directly; use TForm or TDialog.
  /// </summary>
  TCustomForm = class(TWinForm, ILanguage, IThemeObserver, ILinkable, IStyleScope,
    IUIAAutomationId, ICommandScope, IDensityScope, IVoiceTarget)
  strict private
    // UIA provider: held by interface for lifetime (RC) + by object pointer for Invalidate.
    // The form exposes only AutomationId and delegates other properties and patterns to the OS default window provider.
    // UIA root provider hosting (creation, lifetime, release) - handled entirely by TUIAHost.
    FUIAHost: TUIAHost;
    procedure WMGetObject(var AMessage: TMessage); message WM_GETOBJECT;
  private
    { What rolls the content while AutoScroll is on }
    FScrollContent: TFormScrollContent;
    { The form file has been fully read - before that the children's places are not settled yet, so it does not scroll }
    FFormFileDone: Boolean;
    procedure UpdateScrolling;
  protected
    { a window with Windows' own caption and frame (TForm, TLayoutForm) }
    function UsesNativeFrame: Boolean; virtual;
    procedure ResetGlassMargins;
    procedure WMNCActivate(var AMessage: TWMNCActivate); message WM_NCACTIVATE;
    procedure WMNCCalcSize(var AMessage: TWMNCCalcSize); message WM_NCCALCSIZE;
    procedure WMDpiChanged(var AMessage: TWMDpi); message WM_DPICHANGED;
    procedure SetAutoScroll(AValue: Boolean); override;
    procedure FormFileApplied(ASizeFromFile: Boolean); override;
    procedure DoCreate; override;
    function  DoMouseWheel(AShift: TShiftState; AWheelDelta: Integer; AMousePos: TPoint): Boolean; override;
    procedure MouseMove(AShift: TShiftState; AX, AY: Integer); override;
    procedure MouseUp(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer); override;
  private
    { Bars with Delphi names - created when first asked. While AutoScroll is off they only hold values. }
    FHorzScrollBar: TControlScrollBar;
    FVertScrollBar: TControlScrollBar;
    function  GetHorzScrollBar: TControlScrollBar;
    function  GetVertScrollBar: TControlScrollBar;
    procedure SetHorzScrollBar(AValue: TControlScrollBar);
    procedure SetVertScrollBar(AValue: TControlScrollBar);
    function  GetDesignerHook: IDesignerHook;
  private
    /// <summary>Control to give focus right after showing - held only when specified before the window appears.</summary>
    FActiveSCControl: TCustomControl;
    FAutomationId: string;
    FBgBrush: HBRUSH;
    FCommandsCreated: Boolean;
    FControlsCreated: Boolean;
    FBgBrushColor: COLORREF;
    { Cached brush for the border (1 px margin) only - the border is kept even after the erase color was changed to the
      body background. }
    FBorderBrush: HBRUSH;
    FBorderBrushColor: COLORREF;
    { Color of the 1 px around the content panel (window.border). Not the form's Color - that is the background the app
      decides. }
    FEdgeColor: TColor;
    FCaptionBarHeight: Integer;
    FCaptionLanguage: string;
    FCaptionSettingsSections: TCaptionSettingsSections;
    FCaptionThemeNames: TArray<string>;
    FCommands: TCommandManager;
    FZoomPercent: Integer;   { App level zoom (100=default) }
    FDensity: TDensity;
    FDispatcher: TLinkDispatcher;
    FKeyEntry: TKeyEntry;
    FPrintScale: TPrintScale;
    FAllowsUnreadInput: Boolean;
    FFieldKeys: TFieldKeys;
    FErrorCode: Integer;
    FErrorMessage: string;
    FGroupName: string;
    /// <summary>The specified link name. If empty a default taken from the class name is used.</summary>
    FLinkName: string;
    FPanelMain: TPanel;
    FPositionKey: string;
    FRequest: System.Value.IValue;
    FResponse: System.Value.IValue;
    FScopeSheet: TStyleSheet;
    FScopeStyleGen: Integer;
    FStyleClass: string;
    FStyleSheetText: string;
    FUpdateCount: Integer;
    FValidator: TValidator;

    FCaptionButtons: TCaptionButtonItems;

    { MDI - work area of the main form (fsMDIForm), frame around a child form (fsMDIChild) }
    FMdiClient: TMdiClient;
    FMdiFrame: TMdiChildFrame;
    FTileMode: TTileMode;
    FWindowMenu: TMenuItem;
    FWindowMenuName: string;
    FMdiOptions: TMdiOptions;
    FMdiBackground: TMdiBackground;
    FMdiDeferShow: Boolean;

    FOnCaptionLanguage: TProc<string>;
    FOnCaptionSettings: TNotifyEvent;
    FOnValidate: TFormValidateEvent;

    function  GetFieldKeys: TFieldKeys;
    function  GetActiveMDIChild: TCustomForm;
    function  GetMdiClient: TMdiClient;
    function  GetMDIAreaRect: TRect;
    function  GetMDIAreaScreenRect: TRect;
    function  GetMonitor: TMonitor;
    function  GetMDIChildCount: Integer;
    function  GetMDIChildren(AIndex: Integer): TCustomForm;
    function  GetWindowMenu: TMenuItem;
    function  MdiMainForm: TCustomForm;
    procedure SetWindowMenu(AValue: TMenuItem);
    procedure SetWindowMenuName(const AValue: string);
    procedure WMKeyDown(var AMessage: TWMKey); message WM_KEYDOWN;
    procedure WMSysChar(var AMessage: TWMKey); message WM_SYSCHAR;
    function  TellAccelerator(ACharacter: Word): Boolean;
    { The form of the active MDI child, if there is one }
    function  KeyForm: Vcl.Base.Controls.TControl; override;
    procedure MdiChanged(ASender: TObject);
    procedure MdiMoreWindows(ASender: TObject);
    procedure SetMdiOptions(AValue: TMdiOptions);
    function  MdiBackgroundOf: TMdiBackground;
    function  GetMdiBackground: Vcl.Base.Graphics.TPicture;
    function  GetMdiBackgroundOpacity: Integer;
    function  GetMdiBackgroundSaturation: Integer;
    function  GetMdiBackgroundStyle: TMdiBackgroundStyle;
    procedure SetMdiBackground(AValue: Vcl.Base.Graphics.TPicture);
    procedure SetMdiBackgroundOpacity(AValue: Integer);
    procedure SetMdiBackgroundSaturation(AValue: Integer);
    procedure SetMdiBackgroundStyle(AValue: TMdiBackgroundStyle);
    procedure MdiBackgroundChanged(ASender: TObject);
    function  GetMdiAutoShow: Boolean;
    procedure SetMdiAutoShow(AValue: Boolean);
    function  GetActiveSCControl: TCustomControl;
    procedure HostButtonClick(Sender: TObject; AItem: TCaptionButtonItem);
    procedure SetActiveSCControl(AValue: TCustomControl);
    procedure SetCaptionButtons(AValue: TCaptionButtonItems);
    procedure SetDensity(const AValue: TDensity);
    function  GetValidator: TValidator;
    procedure SetStyleClass(const AValue: string);
    procedure SetStyleSheet(const AValue: string);
    function  ScopeStyleSheet: TStyleSheet;
    function  ScopeStyleGen: Integer;
    function  GetGroupName: string;
    function  GetLinkName: string;
    procedure SetGroupName(const AValue: string);
    procedure SetLinkName(const AValue: string);
    procedure SetZoomPercent(AValue: Integer);
    procedure SetEnterMovesFocus(AValue: Boolean);
    /// <summary>Whether this form may use a key of the focused field - it does not belong to a popup open above it, and
/// it is not design time.</summary>
    function  OwnsFocusedKeys: Boolean;
    /// <summary>A field's <c>EnterAction</c>. If the inner field has not set it, that of the containing control.</summary>
    function  FocusedEnterAction: TEnterAction;
    /// <summary>
    ///   Enter and Esc of <see cref="KeyEntry"/>. True means this form used it - staying because it could not move also
    ///   counts as used, so Enter does not flow on to saving.
    /// </summary>
    function  EntryKey(AKey: Word): Boolean;
    function  EnterFromField(AControl: Vcl.Base.Controls.TControl): Boolean;
    /// <summary>The default button that can be pressed and can receive focus now. If this form has none, that of the
/// form containing it, or nil.</summary>
    function  FindDefaultButton: TWinControl;
    procedure CMDialogKey(var AMsg: TCMDialogKey); message CM_DIALOGKEY;
    procedure WMEraseBkgnd(var AMessage: TWMEraseBkgnd); message WM_ERASEBKGND;
    { Color changed: if the content panel covers the form's background, the panel takes that color }
    procedure CMColorChanged(var AMessage: TMessage); message CM_COLORCHANGED;
    procedure ColorContentPanel;
    procedure StyleTextChanged; override;
    /// <summary>
    ///   UI state change Windows sends when Alt is pressed - turns the accelerator underlines on and off.
    /// </summary>
    procedure WMUpdateUIState(var AMessage: TMessage); message WM_UPDATEUISTATE;
    /// <summary>A monitor was attached or removed - calls <see cref="EnsureOnScreen"/> deferred so the window does not
/// stay on a vanished monitor.</summary>
    procedure WMDisplayChange(var AMessage: TMessage); message WM_DISPLAYCHANGE;
    procedure WMEnsureOnScreen(var AMessage: TMessage); message WM_ENSUREONSCREEN;
  protected
    { Focus moved: redraws what shows the keys of the current field (TStatusBar.ShowFieldKeys) }
    procedure FocusedInside(ATarget: Vcl.Base.Controls.TControl); override;
    procedure WMStartUp(var AMessage: TMessage); message WM_STARTUP;
  protected
    { MDI child: shown in the main form's work area without a window of its own }
    function  ShowHosted: Boolean; override;
    function  HideHosted: Boolean; override;
    function  CloseHosted: Boolean; override;
    function  ShortCutForm: Vcl.Base.Forms.TForm; override;
    function  GetWindowState: TWindowState; override;
    procedure SetWindowState(AValue: TWindowState); override;
    procedure SetBorderIcons(AValue: TBorderIcons); override;
    procedure SizeAsked(var AWidth, AHeight: Single); override;
    procedure CaptionChanged; override;
    procedure FormStyleChanged(AOld: TFormStyle); override;
    /// <summary>The text visible as the window title changed (<see cref="DisplayTitle"/>) - forms that draw the caption
/// themselves follow.</summary>
    procedure TitleChanged; virtual;
  protected
    procedure Notification(AComponent: TComponent; AOperation: TOperation); override;
    /// <summary>
    ///   Matches the focus the VCL knows (<c>ActiveControl</c>) with the actual Win32 keyboard focus.
    ///   If <see cref="ActiveSCControl"/> is set, it is made <c>ActiveControl</c> first.
    /// </summary>
    /// <remarks>
    ///   Warning: the VCL does not fix it by itself when the two disagree. If a <c>SetFocus</c> made during showing
    ///   (activation by <c>ShowModal</c>) fails, only <c>ActiveControl</c> stays on that field and <c>GetFocus</c> is
    ///   0. From then on clicking the field does nothing because <c>FocusControl</c> says "already active" (Win32
    ///   focus is re-matched only for MDI children - <c>Vcl.WinForms</c>). A standard edit hides it because its window
    ///   class takes focus by itself on click, but a platform control without that path becomes a field you cannot type
    ///   into.
    ///   Warning: it is done only when the window is active - focusing an inactive window would activate it.
    ///   Warning: if focus is on a child of the target it is left alone (controls that pass it to an inner editor).
    /// </remarks>
    procedure SyncKeyboardFocus;
  protected
    /// <summary>
    ///   Moves focus to the next (previous) field in tab order. Uses the flat list of <c>GetTabOrderList</c> - the
    ///   standard <c>SelectNext</c> skips children (radios, check boxes) of custom containers like <c>TGroupBox</c>
    ///   because of its container filter.
    /// </summary>
    /// <param name="AForward">True for next, False for previous.</param>
    procedure NavigateFocus(AForward: Boolean);
    function  UnusedKey(AKey: Word): Boolean; override;
    procedure ApplyDwmTheme; virtual;
    /// <summary>
    ///   Default color for the DWM window border (DWMWA_BORDER_COLOR). If a border-color is set by StyleClass, that
    ///   wins.
    /// </summary>
    function  DwmBorderColor: TColor; virtual;
    procedure ApplyFormTheme; virtual;
    procedure ApplyLanguage; virtual;
    procedure CaptionButtonsChanged; virtual;
    procedure CreateCommands; virtual;
    procedure CreateParams(var Params: TCreateParams); override;
    procedure CreateWnd; override;
    /// <summary>
    ///   Called through the message queue right after the form is shown.
    ///   Override in subclasses to do deferred initialization.
    /// </summary>
    procedure DoStartUp; virtual;
    procedure DoShow; override;
    /// <summary>Raises <see cref="OnValidate"/>. Descendants with their own rules without the event override it.</summary>
    procedure DoValidate(var AError: string; var AFocus: TWinControl); virtual;
    /// <summary>Whether to call <see cref="ValidateAccept"/> by itself before a modal form closes with OK or Yes.</summary>
    /// <remarks>
    ///   By default only when <see cref="OnValidate"/> is hooked - existing screens that do not hook it close as
    ///   before. A descendant that overrides <see cref="DoValidate"/> overrides this to True as well.
    /// </remarks>
    function  ValidatesOnAccept: Boolean; virtual;
    /// <summary>
    ///   ILinkable.LinkExecute - dispatches received links to the registered command handlers.
    ///   Call inherited when overriding.
    /// </summary>
    procedure LinkExecute(const ALink: ILink); virtual;
    procedure InitializeNewForm; override;
    /// <summary>
    ///   Returns the style resolved from StyleClass + state. For unset fields the caller falls back to the existing
    ///   Theme values with PickColor/PickInt and so on.
    /// </summary>
    function  ResolvedStyle(AState: TControlStyleState = ssNormal): TResolvedStyle;
    /// <summary>
    ///   Resolves the cascade for a sub element (part) inside the form frame, not for the frame itself (for example
    ///   <c>TDialog::caption</c> - the color of the OS native caption bar). Same concept as the control side
    ///   <c>TCustomControl.ResolvedPartStyle</c>; since there are few form instances (not a Paint hot path), it is
    ///   resolved on every call without a separate cache.
    /// </summary>
    /// <param name="APart">Part name (for example 'caption').</param>
    /// <param name="AState">Target state.</param>
    function  ResolvedPartStyle(const APart: string; AState: TControlStyleState = ssNormal): TResolvedStyle;
    procedure ThemeChanged;
    /// <summary>Requests redrawing of the caption bar area. No-op by default.</summary>
    procedure InvalidateCaptionBar; virtual;
    /// <summary>Propagates StyleClass to the caption bar. No-op by default.</summary>
    procedure SetCaptionStyleClass(const AValue: string); virtual;
    /// <summary>Sets the caption bar height. Derived forms that have a caption bar also change its height.</summary>
    procedure SetCaptionBarHeight(AValue: Integer); virtual;

    /// <summary>
    ///   Where to build the screen in code. If a derived form overrides it, the framework calls it once.
    /// </summary>
    /// <remarks>
    ///   Warning: it is called at <c>AfterConstruction</c> - that is, after the derived constructor has completely
    ///    finished. Calling it inside the constructor would build the screen holding <c>nil</c> before the derived
    ///    class has filled its fields, and deferring it to <c>DoShow</c> would mean that in the order "create, put
    ///    values in, show" there is no control to put values into yet.
    ///   Warning: it is called exactly once. There is no need to call it again by hand - calling it twice stacks
    ///    controls on top of each other.
    ///   Warning: the default implementation does nothing. For a form that does not override it, it is as if this
    ///    mechanism did not exist.
    ///   Warning: why it is not named <c>BuildUI</c>: many forms in the repository already use that name, and making
    ///    it virtual would give hiding warnings for all of them. Only forms that want to move over rename to this.
    /// </remarks>
    procedure CreateControls; virtual;
    procedure FormBuilt; override;
  public
    /// <summary>
    ///   Keys the app gave a meaning to while filling the fields of this form (and forms seated in it) - such as code
    ///   help or copy of the previous row. Those used across all forms go in <c>Application.FieldKeys</c>.
    /// </summary>
    property FieldKeys: TFieldKeys read GetFieldKeys;
    /// <summary>Whether <see cref="KeyEntry"/> is on now - including following the app or the outer form.</summary>
    function UsesKeyEntry: Boolean;
    /// <summary>Delphi's <c>TCustomForm.Designer</c> - the designer designing this form. <c>nil</c> if not design
/// time.</summary>
    /// <remarks>
    ///   Component code such as <c>TCustomForm(Owner).Designer.UniqueName('Band')</c> and <c>.Modified</c> works as
    ///   is.
    ///   Warning: it is read only - whoever hooks a designer (the IDE) hooks the platform class <c>TDesigner</c> to
    ///   <c>Vcl.Base.Controls.TWinControl(Form).Designer</c>. What shows here is that designer's Delphi style window.
    ///   Warning: while the form file is being read (<c>csLoading</c>) the IDE has not hooked the designer yet, so
    ///   it is <c>nil</c>.
    /// </remarks>
    property Designer: IDesignerHook read GetDesignerHook;

    constructor Create(AOwner: TComponent); override;

    /// <summary>A picture of the client area (<c>ClientWidth</c> x <c>ClientHeight</c>) as a new bitmap. The caller frees
/// it.</summary>
    /// <remarks>It does not need to be visible on screen or uncovered by other windows.</remarks>
    function GetFormImage: Vcl.Graphics.TBitmap;
    /// <summary>Prints <see cref="GetFormImage"/> on one page. The size is <see cref="PrintScale"/>.</summary>
    /// <remarks>
    ///   If the app uses <c>Vcl.Printers</c> it goes to the printer chosen by <c>Printer</c>, otherwise to the default
    ///   printer. Like Delphi, it prints right away without asking.
    /// </remarks>
    procedure Print;

    /// <summary>Calls <see cref="CreateControls"/> once after construction is finished.</summary>
    procedure AfterConstruction; override;
    /// <summary>Creates the form without a DFM, fits it to the current DPI and then prepares the form's own command
/// manager.</summary>
    constructor CreateNew(AOwner: TComponent; Dummy: Integer = 0); override;
    destructor Destroy; override;

    /// <summary>Gets the screen coordinates at which to show a popup below that caption button.</summary>
    /// <param name="AItem">Button whose place is asked.</param>
    /// <param name="APos">Screen coordinates obtained. <c>(0, 0)</c> on failure.</param>
    /// <returns><c>True</c> if the place was obtained. <c>False</c> for a form that does not draw caption
    /// buttons.</returns>
    /// <remarks>
    ///   Warning: failure is not expressed through coordinates. If it returned <c>(-1, -1)</c> and the caller filtered
    ///   with <c>X &lt; 0</c>, a second monitor placed left of the primary one has negative screen X, so a good place
    ///   would be taken as "no place" and the popup would not open at all. The negative Y of a monitor placed above is
    ///   the same trap.
    ///   Warning: it is public - code that shows its own popup instead of a menu on a caption item (for example the
    ///   avatar card popup of <c>Vcl.ShellLogin.Caption</c>) must use the exact place where the form shows menus, so
    ///   the two do not diverge.
    /// </remarks>
    function  TryCaptionButtonScreenPos(AItem: TCaptionButtonItem; out APos: TPoint): Boolean; virtual;

    /// <summary>Creates a child control and puts it on this form.</summary>
    /// <param name="AName">
    ///   Control name. Used as the UIA AutomationId so automation and accessibility can point to this control. An
    ///   empty string leaves it unnamed.
    /// </param>
    /// <param name="AText">Text to display. An empty string leaves it untouched.</param>
    /// <param name="AX">Left. Logical value at 96 DPI.</param>
    /// <param name="AY">Top. Logical value at 96 DPI.</param>
    /// <param name="AW">Width. Logical value at 96 DPI.</param>
    /// <param name="AH">Height. Logical value at 96 DPI.</param>
    /// <returns>The created control.</returns>
    /// <exception cref="Vcl.Controls.EControlError">
    ///   When <c>AText</c> was passed but the control takes no text.
    /// </exception>
    /// <remarks>
    ///   Warning: three things this method takes care of - creation, the order of setting <c>Parent</c> before
    ///   <c>SetBounds</c>, and the <see cref="Sc"/> scaling. The description of <c>Sc</c> below says why that order
    ///   matters.
    ///   <code>
    ///   FEdit := AddControl&lt;TEdit&gt;('edtSearch', '', 8, 40, 300, 24);
    ///   </code>
    /// </remarks>
    function AddControl<T: TControl>(const AName, AText: string;
      AX, AY, AW, AH: Integer): T; overload;

    /// <summary>Creates a child control and puts it on by alignment.</summary>
    /// <param name="AName">Control name (UIA AutomationId). Unnamed if an empty string.</param>
    /// <param name="AText">Text to show. Not touched for an empty string.</param>
    /// <param name="AAlign">Alignment.</param>
    /// <returns>The created control.</returns>
    function AddControl<T: TControl>(const AName, AText: string;
      AAlign: TAlign): T; overload;

    /// <summary>Scales a 96 DPI logical value to this form's current scale.</summary>
    /// <remarks>
    ///   Warning: always go through it when placing children in code. <c>TControl.SetParent</c> calls
    ///   <c>ScaleForPPI(GetParentCurrentDpi)</c> and updates <c>FCurrentPPI</c> to the parent's DPI
    ///   (Vcl.WinControls.pas). So <c>SetBounds</c> and <c>Width</c> values given after setting <c>Parent</c> are no
    ///   longer subject to scaling and are fixed as physical pixels - at high scale only that control stays at 96 DPI
    ///   size.
    ///   <para>Warning: the global rule "set <c>Parent</c> first" (to get the window handle) is still right.
    ///   Do not solve it by reversing the order; wrap the values with this function.</para>
    ///   <para>Warning: forms read from the form file are not affected - during <c>csLoading</c> <c>SetParent</c> skips
    ///   scaling and the form later scales the children all at once.</para>
    /// </remarks>
    /// <param name="AValue">96 DPI logical value.</param>
    /// <returns>Pixel value at the current DPI.</returns>
    function  Sc(AValue: Integer): Integer; overload;
    /// <summary>Scales a 96 DPI logical value to this form's current scale (real number - for line width and
/// radius).</summary>
    /// <remarks>Warning: same rule as the integer version of <see cref="Sc"/>. Both are provided to match the control
    ///   side (<c>TCustomControl.Sc</c>).</remarks>
    /// <param name="AValue">96 DPI logical value.</param>
    /// <returns>Pixel value at the current DPI.</returns>
    function  Sc(AValue: Single): Single; overload;
    /// <summary>IDensityScope - the density this form specified.</summary>
    function  ScopeDensity: TDensity;

    /// <summary>
    ///   Gives focus to the form. If it cannot receive focus (hidden, disabled) it passes silently - unlike the VCL it
    ///   does not raise <c>EInvalidOperation</c>.
    /// </summary>
    /// <remarks>
    ///   Warning: do not rebuild this guard in derived forms. It is already done here, and it even distinguishes
    ///   designer forms (which have a handle even with <c>Visible</c> False), so it is more accurate than a
    ///   hand-written guard. Writing it again means that form keeps the old check when the ancestor is fixed.
    /// </remarks>
    procedure SetFocus; override;

    { ---- MDI (Delphi's names as they are) ---- }
    /// <summary>For an MDI child, whether it is the active child of the main form; otherwise whether its own window is the
/// active window.</summary>
    function  Active: Boolean; override;
    /// <summary>Asks whether it may close. An MDI main form first asks each child - if even one refuses it does not
/// close.</summary>
    function  CloseQuery: Boolean; override;
    /// <summary>For an MDI child the frame is fitted to that size (the form's size is the size inside the frame). The
/// place belongs to the frame.</summary>
    procedure SetBounds(ALeft, ATop, AWidth, AHeight: Single); overload; override;
    /// <summary>Sets place and size at once. For an MDI child the place is the frame's place and the size is the size
/// inside the form.</summary>
    procedure SetBounds(ALeft, ATop, AWidth, AHeight: Integer); reintroduce; overload;
    /// <summary>Left and Top of an MDI child are the frame's place.</summary>
    function  PlaceControl: Vcl.Base.Controls.TControl; override;
    /// <summary>Arranges the child windows in a cascade.</summary>
    procedure Cascade;
    /// <summary>Arranges the child windows side by side without overlap - the direction is <see cref="TileMode"/>.</summary>
    procedure Tile;
    /// <summary>Lines up minimized child windows along the bottom edge.</summary>
    procedure ArrangeIcons;
    /// <summary>Makes the next child window active (Ctrl+F6).</summary>
    procedure Next;
    /// <summary>Makes the previous child window active (Ctrl+Shift+F6).</summary>
    procedure Previous;
    /// <summary>The active child window. nil if none.</summary>
    property ActiveMDIChild: TCustomForm read GetActiveMDIChild;
    /// <summary>Number of open child windows.</summary>
    property MDIChildCount: Integer read GetMDIChildCount;
    /// <summary>The open child windows. [0] is the active window, followed in stacking order.</summary>
    property MDIChildren[AIndex: Integer]: TCustomForm read GetMDIChildren;
    /// <summary>Direction of <see cref="Tile"/>. tbHorizontal stacks top to bottom, tbVertical side by side.</summary>
    property TileMode: TTileMode read FTileMode write FTileMode default tbHorizontal;
    /// <summary>The list of open child windows is attached below this menu item (check mark on the active window).</summary>
    property WindowMenu: TMenuItem read GetWindowMenu write SetWindowMenu;
    /// <summary>
    ///   Text visible as the window title. When a child window is maximized in an MDI main form, it is
    ///   "Title - [Child title]" as in Windows.
    ///   <c>Caption</c> itself does not change.
    /// </summary>
    function DisplayTitle: string;
    /// <summary>Work area of an MDI main form. nil if not a main form.</summary>
    property MdiClient: TMdiClient read GetMdiClient;
    /// <summary>
    ///   Area of an MDI main form where child windows are placed - form client coordinates, the same unit as the form's
    ///   <c>ClientWidth</c> and <c>Left</c> (96 DPI logical px). An empty rectangle if not an MDI main form.
    /// </summary>
    /// <remarks>
    ///   If scroll bars are showing it is the whole area including them. A child window's <c>Left</c> and <c>Top</c>
    ///   are 0 at the top left of this area.
    ///   The work area has no window handle of its own - use <see cref="MDIAreaScreenRect"/> where Delphi uses
    ///   <c>GetWindowRect(ClientHandle, R)</c>. To have it redrawn, <c>MdiClient.Invalidate</c>.
    /// </remarks>
    property MDIAreaRect: TRect read GetMDIAreaRect;
    /// <summary><see cref="MDIAreaRect"/> in screen coordinates (the monitor's physical pixels). The same unit as
/// <c>GetWindowRect</c>.</summary>
    property MDIAreaScreenRect: TRect read GetMDIAreaScreenRect;
    /// <summary>
    ///   The monitor the form is on (Delphi's). If the window spans two monitors it is the one with more of it, and a
    ///   minimized window is on the monitor of its place before minimizing. Never <c>nil</c>.
    /// </summary>
    /// <remarks>
    ///   A form without its own window (MDI child, a form shown inside another form) is decided by where it is on
    ///   screen. A form that has not created its window yet uses its place if <c>Left</c> and <c>Top</c> were set,
    ///   otherwise the main form's monitor, otherwise the primary monitor. Asking does not create the window. The
    ///   returned object belongs to <c>Screen</c>, so do not free it.
    /// </remarks>
    property Monitor: TMonitor read GetMonitor;
    /// <summary>Scrolls just as much as needed so that <paramref name="AControl"/> (wherever inside) is visible. Does
    ///   nothing if <c>AutoScroll</c> is off.</summary>
    procedure ScrollInView(AControl: Vcl.Base.Controls.TControl);
    /// <summary>Frame around an MDI child form. nil if not shown as a child.</summary>
    property MdiFrame: TMdiChildFrame read FMdiFrame;

    /// <summary>
    ///   Resolves density in three levels and, if one is specified, updates the child controls.
    ///   Does nothing if none is specified.
    /// </summary>
    procedure UpdateDensity;

    /// <summary>
    ///   App level zoom (%). The default is 100, and the form and all controls inside grow or shrink together.
    /// </summary>
    /// <remarks>
    ///   Uses VCL <c>ScaleBy</c> to propagate <c>ChangeScale</c> across the whole form.
    ///   Warning: Platform controls already recompute internal pixel fields with <c>MulDiv(F, M, D)</c> in
    ///   <c>ChangeScale(M, D, isDpiChange)</c> for High DPI and do not look at <c>isDpiChange</c> - so both DPI
    ///   changes and zoom scale correctly through the same path. That means controls need no separate fix for app
    ///   zoom.
    ///   <para>The range is limited to 25 to 400. The form size changes too, so the caller may need to adjust the
    ///   position so it does not go off screen.</para>
    /// </remarks>
    property ZoomPercent: Integer read FZoomPercent write SetZoomPercent default 100;

    /// <summary>
    ///   Loads a form local style sheet from a file. Ignored if the file does not exist.
    ///   On load the form and child controls are redrawn.
    /// </summary>
    /// <param name="APath">Path of a CSS-like style sheet file.</param>
    procedure LoadStyleSheet(const APath: string);

    /// <summary>
    ///   Suspends the layout realignment of ContentPanel.
    ///   Processes several Visible or size changes with one Realign to reduce flicker.
    ///   Can be nested.
    /// </summary>
    procedure BeginUpdate;
    /// <summary>
    ///   Resumes layout realignment.
    /// </summary>
    procedure EndUpdate;
    /// <summary>Switches the app between the light and dark theme and records the applied theme in the <c>app.theme</c>
/// setting.</summary>
    procedure ToggleTheme;

    /// <summary>
    ///   IUIAAutomationId implementation: the UIA provider reads it as the AutomationId property value.
    ///   If an empty string is returned, the provider falls back to the component <c>Name</c>.
    /// </summary>
    /// <returns>Value of the <see cref="AutomationId"/> property (an empty string if not specified).</returns>
    function UIAAutomationId: string;

    /// <summary>
    ///   Loads the window position and size from the <c>PositionKey</c> section of the settings.
    ///   If <c>PositionKey</c> is an empty string nothing happens - the caller opts in.
    /// </summary>
    /// <remarks>
    ///   Warning: saving is automatic but loading is not. On close this class calls <see cref="SaveWindowPosition"/>
    ///   by itself, but the app must call this itself to restore. With only the key set it saves but does not restore,
    ///   and this does not show on screen.
    /// </remarks>
    procedure LoadWindowPosition;
    /// <summary>
    ///   Saves the window position and size to the <c>PositionKey</c> section of the settings.
    /// </summary>
    procedure SaveWindowPosition;
    /// <summary>
    ///   If the window's caption is not visible in any monitor work area, brings it into the nearest monitor.
    /// </summary>
    /// <remarks>
    ///   Warning: prevents a window on an external monitor from staying off screen when the monitor is unplugged from
    ///   a laptop. Called automatically on <c>WM_DISPLAYCHANGE</c>. When maximized or minimized it fixes the place it
    ///   would restore to.
    ///   <para>Warning: forms embedded in another window (with a <c>Parent</c>) and invisible windows are not
    ///   touched.</para>
    /// </remarks>
    procedure EnsureOnScreen;
    /// <summary>
    ///   Validates all input controls of the form in tab order. The rules are declared on the controls
    ///   (<c>Required</c>, <c>MinLength</c>, <c>Pattern</c>, <c>OnValidate</c>).
    /// </summary>
    /// <remarks>
    ///   The validation of a save button becomes one line. It sets error borders on all failed fields, reveals the
    ///   first one (opens hidden tabs, scrolls) and gives it focus and a balloon. The item name in the message comes
    ///   from the caption of the <c>TLabel</c> pointing to that field with <c>FocusControl</c>.
    ///   <para>App rules added to <see cref="Validator"/> beforehand with <c>Add</c> (such as comparing two fields)
    ///   are evaluated after the declared rules. To check just one page, use
    ///   <c>ValidateInputsIn(panel, Validator)</c>.</para>
    ///   <code>
    ///   procedure TfrmEdit.SaveClick(Sender: TObject);
    ///   begin
    ///     if not ValidateInputs then
    ///     begin
    ///       Exit;
    ///     end;
    ///     ...
    ///   </code>
    /// </remarks>
    /// <returns>True if all pass.</returns>
    function  ValidateInputs: Boolean;
    /// <summary>
    ///   Commits the field being typed and checks that no field is left with input that could not be read (1234.5 in
    ///   an integer field). One line before saving.
    /// </summary>
    /// <remarks>
    ///   Default buttons and OK and Yes buttons check this by themselves (<see cref="AllowsUnreadInput"/>). Call it
    ///   when saving from a toolbar, menu or ordinary button. Required and rules are not checked - that is
    ///   <see cref="ValidateInputs"/>.
    ///   To check just one panel use <c>Vcl.Validator.FinishInputsIn(panel)</c>; for MDI call the child form's.
    /// </remarks>
    /// <returns>True if it may be saved. If False, focus and the reason are on that field.</returns>
    function  FinishInputs: Boolean;
    /// <summary>
    ///   All validation before accepting - asks <see cref="ValidateInputs"/> (rules declared on fields) and then
    ///   <see cref="OnValidate"/> (rules of the whole screen).
    /// </summary>
    /// <returns>True if it may close. If False the reason has already been shown and focus is on the field.</returns>
    /// <remarks>
    ///   A form shown modally calls this by itself right before closing with OK or Yes
    ///   (<see cref="ValidatesOnAccept"/>) - no handler needs to be attached to each button. For a button that saves
    ///   without closing (Apply), call it yourself.
    /// </remarks>
    function  ValidateAccept: Boolean; virtual;
    /// <summary>Place asked once before a modal form ends - for OK or Yes, <see cref="ValidateAccept"/> comes
/// first.</summary>
    function  ModalCloseQuery: Boolean; override;

    /// <summary>
    ///   <c>IVoiceTarget</c> - text that describes this screen by voice.
    /// </summary>
    /// <returns>The caption and fillable fields joined into one text.</returns>
    /// <remarks>
    ///   The default implementation is the caption + the names and values of fields that have <c>AgentField</c> -
    ///   most input screens make sense with this.
    ///   Warning: override it for screens that do not make sense when read. Reading a screen where order and grouping
    ///   matter, such as a table or chart, as a list of fields conveys nothing by sound.
    /// </remarks>
    function  VoiceDescribe: string; virtual;

    /// <summary>
    ///   <c>IVoiceTarget</c> - applies dictated text to this screen.
    /// </summary>
    /// <param name="AText">Text from speech.</param>
    /// <returns>True if applied.</returns>
    /// <remarks>
    ///   The default implementation finds the voice handler placed on this form (a child component implementing
    ///   <c>IVoiceTarget</c>, for example <c>TFormAgent</c>) and passes it on. <c>False</c> if none.
    ///   <para>Warning: <c>TFormAgent</c> is not called directly here. It is in the <c>FBAgent</c> package and this
    ///   unit is <c>FBControls</c> - knowing it by name would invert the dependency (every app using the controls
    ///   would drag AI along). It is found only through the interface.</para>
    /// </remarks>
    function  VoiceApply(const AText: string): Boolean; virtual;

    /// <summary>
    ///   Registers a link command handler. Another form or data module can call this form with
    ///   TLinkManager.Send(LinkName, ACommand, ...).
    /// </summary>
    procedure AddCommand(const ACommand: string; const AProc: TLinkProc);
    /// <summary>
    ///   Fills the Request parameters and shows modally. Read Response after it closes.
    /// </summary>
    function ShowModalWithParams(const ARequest: System.Value.IValue): Integer;

    /// <summary>
    ///   Collection of custom buttons on the form's caption bar. Injected into the caption bar automatically after
    ///   BuildFramelessUI.
    /// </summary>
    property CaptionButtons: TCaptionButtonItems read FCaptionButtons write SetCaptionButtons;
    /// <summary>
    ///   Names to list in the theme list of the caSettings popup. If empty (default) all registered themes are listed.
    /// </summary>
    /// <remarks>
    ///   Warning: how many themes to offer is the product's decision. Only <c>Light</c> and <c>Dark</c> are built in,
    ///   but themes registered by the app or extensions appear too - pick only what to show.
    ///   <para>The order follows what you gave, and unregistered names are skipped. Warning: if all are filtered out
    ///   and none remain, all are listed - a "list with nothing to choose" from one typo would be worse than not
    ///   filtering.</para>
    /// </remarks>
    /// <example>
    ///   <code>CaptionThemeNames := ['Light', 'Dark'];</code>
    /// </example>
    property CaptionThemeNames: TArray<string> read FCaptionThemeNames write FCaptionThemeNames;
    /// <summary>Form command manager. Commands are registered in CreateCommands.</summary>
    /// <remarks>
    ///   Both creation paths (<c>Create</c>, <c>CreateNew</c>) make it. Warning: if only one made it, it would be nil
    ///   in forms built in code (<c>CreateNew</c>), and whoever attached a command to such a form would die with an AV.
    /// </remarks>
    property Commands: TCommandManager read FCommands;

    { ICommandScope - exposes the command scope of this form. TCommandAction walks up the Owner chain to find it and
      resolves the form's own commands before the global ones. }
    /// <summary>Returns the form's own command manager so that command actions look up this form's commands before
/// global ones.</summary>
    function CommandScope: TCommandManager;
    /// <summary>Height of the custom caption bar. The area by which the window can be dragged follows this
/// height.</summary>
    /// <remarks>If the caption bar already exists its height changes too. The window size stays, so the content area
    /// shrinks or grows by that much.</remarks>
    property CaptionBarHeight: Integer read FCaptionBarHeight write SetCaptionBarHeight;
    /// <summary>Panel that fills the body area of the form. <c>nil</c> in forms that make no separate body panel.</summary>
    property ContentPanel: TPanel read FPanelMain;
    /// <summary>Processing error code (0=normal).</summary>
    property ErrorCode: Integer read FErrorCode write FErrorCode;
    /// <summary>Processing error message.</summary>
    property ErrorMessage: string read FErrorMessage write FErrorMessage;
    /// <summary>
    ///   Name identifying the target. If empty (default), the class name without the <c>T</c> prefix is used.
    /// </summary>
    /// <remarks>
    ///   Warning: showing several copies of the same form makes the default names collide, and since the registry
    ///   holds several under one name, broadcasts go to all of them. But to point at one specific window with
    ///   <c>TLinkManager.Send</c> the name must differ per instance, so then give each window a different value
    ///   (such as <c>'QuickOrder#2'</c>).
    ///   <para>Changing it updates the registration - removed from the old name and added under the new one.</para>
    /// </remarks>
    property LinkName: string read GetLinkName write SetLinkName;
    /// <summary>
    ///   Section key in windows.json. If an empty string, nothing is saved or loaded (opt-in).
    /// </summary>
    property PositionKey: string read FPositionKey write FPositionKey;
    /// <summary>Request parameter bag of this form (filled by ShowModalWithParams).</summary>
    property Request: System.Value.IValue read FRequest;
    /// <summary>Response parameter bag of this form.</summary>
    property Response: System.Value.IValue read FResponse;
    /// <summary>Form input validator. Created on first access and freed with the form.</summary>
    property Validator: TValidator read GetValidator;

    /// <summary>
    ///   Handles a click on a custom caption button. Branches on the Action value into
    ///   caCustom (OnClick), caDropdown (popup), caSettings (OnCaptionSettings) and caStayOnTop (toggle).
    /// </summary>
    /// <param name="AItem">Clicked button item. Does nothing if nil.</param>
    procedure DispatchCaptionButton(AItem: TCaptionButtonItem);

    /// <summary>The platform control that should receive keyboard focus. May be set before the window appears.</summary>
    /// <remarks>
    ///   Warning: use this instead of <c>ActiveControl</c>. <c>ActiveControl</c> only changes the VCL's record, and if
    ///   the window is not up yet a failed <c>SetFocus</c> leaves no trace - then the field is "active" but no text
    ///   goes in (see <see cref="SyncKeyboardFocus"/>).
    ///   This property actually sets Win32 focus too: immediately if the window is up, otherwise right after it is
    ///   shown (<c>WM_STARTUP</c>).
    ///   <para>Warning: just assign it in <c>CreateControls</c>. Reading returns the target not yet focused, or once
    ///   focused the currently active platform control (otherwise <c>nil</c>).</para>
    ///   <code>
    ///   FEdtName := AddControl&lt;TEdit&gt;('edtName', '', 8, 8, 200, 24);
    ///   ActiveSCControl := FEdtName;
    ///   </code>
    /// </remarks>
    property ActiveSCControl: TCustomControl read GetActiveSCControl write SetActiveSCControl;

    /// <summary>Code to check mark in the language row of the caSettings popup. Empty means the language applied
/// now.</summary>
    /// <remarks>
    ///   Warning: an app that applies it only after restart gives the language saved in the settings (including one
    ///   not yet restarted into).
    /// </remarks>
    property CaptionLanguage: string read FCaptionLanguage write FCaptionLanguage;
    /// <summary>A language was chosen in the caSettings popup - if hooked, it is not changed on the spot and the chosen
/// code is passed.</summary>
    /// <remarks>
    ///   Warning: if not hooked, <c>ChangeLanguage</c> is done right away as before. An app that applies the language
    ///   only after restart saves it to the settings here and asks to restart. Called after the popup closes (showing
    ///   a confirm box is fine).
    /// </remarks>
    property OnCaptionLanguage: TProc<string> read FOnCaptionLanguage write FOnCaptionLanguage;
    /// <summary>Fired when a caSettings action button is clicked.</summary>
    property OnCaptionSettings: TNotifyEvent read FOnCaptionSettings write FOnCaptionSettings;
  published
    /// <summary>
    ///   The form scrolls itself when its content is larger than the form. Default False (same as Delphi).
    /// </summary>
    /// <remarks>
    ///   <para>The caption bar, menu bar, ribbon, status bar and dialog button row stay in place, and only the content
    ///   between them scrolls (the control's <c>KeepsPlace</c>). They are placed at the edges before other aligned
    ///   controls. To keep other bars in place too, give <c>KeepsPlace := True</c>.</para>
    ///   <para>Aligned controls are fitted inside the bars and move with the content. Those anchored right or bottom
    ///   follow the form size and the bars and count into the range only if still outside. When keys or code move
    ///   focus to a hidden field it scrolls to show it; a field pressed with the mouse stays where it is.</para>
    ///   <para>It does not scroll in an MDI main form or in the designer.</para>
    /// </remarks>
    property AutoScroll default False;
    /// <summary>
    ///   Form scroll bar with Delphi's name. Scrolls the form when <c>AutoScroll</c>; when off it only keeps values.
    /// </summary>
    /// <remarks>
    ///   <c>Position</c> is the current position, <c>Range</c> the minimum content size, <c>Margin</c> the margin at
    ///   the end of the content, and turning off <c>Visible</c> removes the bar in that direction (code can still
    ///   scroll).
    /// </remarks>
    property HorzScrollBar: TControlScrollBar read GetHorzScrollBar write SetHorzScrollBar;
    { the vertical scroll bar of the form, for AutoScroll }
    property VertScrollBar: TControlScrollBar read GetVertScrollBar write SetVertScrollBar;
    /// <summary>
    ///   Called right before the form closes with OK or Yes. Filling <c>AError</c> keeps it open, shows the text as a
    ///   balloon on the <c>AFocus</c> field (a warning box if there is no field) and puts focus on that field.
    /// </summary>
    /// <remarks>
    ///   The rules of single fields (<c>Required</c>, <c>Rule</c>, the field's <c>OnValidate</c>) are evaluated first,
    ///   and this is called only when all pass - put rules of the whole screen here, such as comparing two fields or
    ///   trying to save.
    ///   <para>Warning: once hooked, the OK button of <see cref="TDialogFooter"/>, Enter on the default button and
    ///   code's <c>ModalResult := mrOk</c> all go through this validation. Cancel, close (X) and Esc are not
    ///   asked.</para>
    ///   <para>Warning: a non-modal window closing is not "accepting", so it is not asked -
    ///   call <see cref="ValidateAccept"/> directly from the save button.</para>
    /// </remarks>
    property OnValidate: TFormValidateEvent read FOnValidate write FOnValidate;
    /// <summary>
    ///   Refers to <see cref="WindowMenu"/> by name in the form file - a menu item is not a component, so the form
    ///   file cannot record it as a reference. Looks for the item with that <c>Name</c> in this form's menu bars.
    /// </summary>
    property WindowMenuName: string read FWindowMenuName write SetWindowMenuName;
    /// <summary>MDI main form: things to do differently from Windows MDI. Default <c>[mdoIconsFollowResize]</c>.</summary>
    property MDIOptions: TMdiOptions read FMdiOptions write SetMdiOptions default [mdoIconsFollowResize];
    /// <summary>
    ///   MDI main form: background picture of the work area. The original background color shows where the picture
    ///   does not cover and where it is transparent.
    ///   Does nothing if not an MDI main form.
    /// </summary>
    property MDIBackground: Vcl.Base.Graphics.TPicture read GetMdiBackground write SetMdiBackground;
    /// <summary>MDI main form: whether to tile the background picture, stretch it, or center it at its own size.</summary>
    property MDIBackgroundStyle: TMdiBackgroundStyle read GetMdiBackgroundStyle write SetMdiBackgroundStyle default mdbTile;
    /// <summary>
    ///   MDI main form: saturation of the background picture, percent. 0 is grayscale, 100 the original colors. A value
    ///   outside 0 to 100 raises <c>ERangeError</c>.
    /// </summary>
    property MDIBackgroundSaturation: Integer read GetMdiBackgroundSaturation write SetMdiBackgroundSaturation default 100;
    /// <summary>
    ///   MDI main form: opacity of the background picture, percent. Smaller mixes more with the background color and
    ///   fades; 0 is invisible. A value outside 0 to 100 raises <c>ERangeError</c>.
    /// </summary>
    property MDIBackgroundOpacity: Integer read GetMdiBackgroundOpacity write SetMdiBackgroundOpacity default 100;
    /// <summary>
    ///   MDI child form: visible as soon as created (Delphi). If set to False - in the form file or in
    ///   <c>OnCreate</c> - it stays invisible until <c>Show</c> is called: it can be shown after preparation is done.
    /// </summary>
    property MDIAutoShow: Boolean read GetMdiAutoShow write SetMdiAutoShow default True;
    /// <summary>
    ///   Stable identifier for pointing at this window in UI Automation (UIA). Exposed as the UIA AutomationId
    ///   property and targeted by the <c>findWindow({ automationId: '...' })</c> selector.
    ///   If empty, the component <c>Name</c> (for example <c>frmLogin</c>) is used automatically - so most forms have
    ///   a stable selector without setting anything. The window caption (Name) changes with document name and state
    ///   but this value is fixed, so automated tests are advised to use it instead of the caption.
    ///   The window's other properties (caption, ControlType, Window pattern) are provided by the OS default window
    ///   provider.
    /// </summary>
    property AutomationId: string read FAutomationId write FAutomationId;
    { Written to the form file as in Delphi }
    property BorderIcons;
    property KeyPreview;
    property AlphaBlend;
    property AlphaBlendValue;
    property TransparentColor;
    property TransparentColorValue;
    /// <summary>Width (DIP) left empty around aligned children. The caption bar of a form that draws the caption inside
/// stays attached to the edge.</summary>
    /// <remarks>
    ///   Warning: Delphi adds this width outside the client area. Here it is taken from inside the form's
    ///   <c>Width</c> and <c>Height</c>. The place of unaligned (<c>alNone</c>) children does not change.
    /// </remarks>
    property BorderWidth;
    /// <summary>
    ///   Width (DIP) left empty around aligned children, separately per side. Added to <c>BorderWidth</c>, and the
    ///   caption bar of a form that draws the caption inside stays attached to the edge. The place of unaligned
    ///   (<c>alNone</c>) children does not change.
    /// </summary>
    property Padding;
    /// <summary>The term F1 help uses to refer to this form. If empty, the form's name is used.</summary>
    property HelpKeyword;
    /// <summary>Monitor to open on. A form that set its own place (<c>Left</c>, <c>Top</c>, remembered place) is not
/// moved.</summary>
    property DefaultMonitor;
    /// <summary>
    ///   Background of the form. If set, it comes before the style sheet and <c>Style</c> and stays when the theme
    ///   changes. System colors such as <c>clBtnFace</c> and <c>clWindow</c> are the theme's colors with the same
    ///   meaning. A form that has not set it is not written to the form file, and reading gives the color painted now.
    ///   Giving <c>clDefault</c> returns to an unset form.
    /// </summary>
    /// <remarks>The work area of an MDI main form has its own color - only its surroundings are painted.</remarks>
    property Color;
    /// <summary>
    ///   Font of the form. If set, all controls that have not set a font take this one - both what is visible and what
    ///   reading <c>Font</c> gives. Its color comes before the app's CSS, and a control's <c>Style</c> comes before
    ///   it. A form that has not set it is not written to the form file and controls have their own fonts.
    /// </summary>
    /// <remarks>
    ///   The caption bar, menu bar, status bar and ribbon keep the Windows font, and buttons take only the font, not
    ///   the color. Writing the same font as a new form is the same as not setting it.
    /// </remarks>
    property Font stored IsFontOwn;
    /// <summary>Whether to show hints, followed by children with <c>ParentShowHint</c>.</summary>
    property ShowHint default False;
    /// <summary>The state the form is shown in. While designed it is only kept, as in Delphi.</summary>
    property WindowState;

    { The form's own Delphi style events: if not raised, the form file finds the base ones (OnClose is TNotifyEvent,
      mouse has Single coordinates) and does not accept Delphi shaped handlers }
    property OnClose;
    /// <summary>
    ///   Vets a new size: with <c>Resize := False</c> the size stays, and <c>NewWidth</c> and <c>NewHeight</c> can be
    ///   changed. Called when the size is set and while the window edge is dragged - not asked on maximize or minimize.
    /// </summary>
    property OnCanResize;
    /// <summary>Decides the limits of the form size each time. Starts with the <c>Constraints</c> values, and 0 means no
/// limit.</summary>
    property OnConstrainedResize;
    property OnMouseDown;
    property OnMouseUp;
    property OnMouseMove;
    { What KeyPreview calls. The base OnKeyDown only shares the name and does not hear the keys the form sees first }
    property OnKeyDown;
    property OnKeyPress;
    property OnKeyUp;

    /// <summary>
    ///   Sections to offer in the caption bar settings button popup - theme, language, preferences. All three by
    ///   default. A removed one does not appear in the popup.
    /// </summary>
    property CaptionSettingsSections: TCaptionSettingsSections read FCaptionSettingsSections write FCaptionSettingsSections
      default [cssThemes, cssLanguages, cssSettings];

    /// <summary>
    ///   Density of this form (and its children). <c>cdDefault</c> follows the parent scope or the global one.
    ///   Setting it on the form makes all input controls inside follow.
    /// </summary>
    property Density: TDensity read FDensity write SetDensity default cdDefault;

    /// <summary>
    ///   Whether it is a screen for entering data without a mouse. The default <c>keApplication</c> follows
    ///   <c>Application.KeyEntry</c> (inside another form, that form).
    /// </summary>
    /// <remarks>
    ///   When on:
    ///   <para>Enter commits what was typed and goes to the next field (Shift+Enter to the previous). If it cannot
    ///   commit it stays. Buttons, tabs and links are passed over and a radio group counts as one field. On the last
    ///   field only focus goes to the default button, and it must be pressed once more.
    ///   Ctrl+Enter presses the default button from any field.</para>
    ///   <para>Up and down arrows, in single line fields that do not use those keys and in check boxes, go to the field
    ///   right above or below.</para>
    ///   <para>Esc reverts what was edited in this field, and presses the cancel button when nothing was edited.</para>
    ///   <para>Shortcuts, toolbars and menus run after committing the field being typed
    ///   (<c>Application.FinishBeforeCommands</c>).</para>
    ///   Fields that use Enter, arrows or Esc themselves (memo, list, grid) and those of an open popup are left alone.
    ///   To treat one field differently use <see cref="TCustomControl.EnterAction"/>.
    /// </remarks>
    property KeyEntry: TKeyEntry read FKeyEntry write FKeyEntry default keApplication;
    /// <summary>Size for <see cref="Print"/>: the same size as on screen (<c>poProportional</c>), fit to paper
    ///   (<c>poPrintToFit</c>), pixels as they are (<c>poNone</c>).</summary>
    property PrintScale: TPrintScale read FPrintScale write FPrintScale default poProportional;
    /// <summary>
    ///   Whether default, OK and Yes buttons are accepted even with unread input left (1234.5 in an integer field).
    ///   Default False - pressing returns to that field and shows the reason.
    /// </summary>
    /// <remarks>Turn on only when the app handles remaining input itself in the button's <c>OnClick</c>. When on, such
    /// a field's value is the one that was valid before.</remarks>
    property AllowsUnreadInput: Boolean read FAllowsUnreadInput write FAllowsUnreadInput default False;

    /// <summary>Whether <see cref="KeyEntry"/> is on now. Assigning turns it on or off for this form.</summary>
    property EnterMovesFocus: Boolean read UsesKeyEntry write SetEnterMovesFocus stored False;

    /// <summary>Broadcast group name.</summary>
    property GroupName: string read GetGroupName write SetGroupName;
    /// <summary>
    ///   CSS-like style class name. Applied to the form box (background, border, corners) and the caption bar.
    ///   Propagated to the caption bar so that the TCaptionBar.&lt;class&gt; selector controls the caption.
    ///   An empty string gives the same rendering as the existing Theme based one.
    /// </summary>
    property StyleClass: string read FStyleClass write SetStyleClass;
    /// <summary>
    ///   Form local CSS-like style sheet text. When set it is parsed, and Resolve of this form's child controls
    ///   cascades it over the global sheet (form first). An empty string applies the global one only.
    /// </summary>
    property StyleSheet: string read FStyleSheetText write SetStyleSheet;
  end;

  /// <summary>Base of the frameless main window - provides a fake caption bar (TCaptionBar) + content panel +
  ///   DWM frameless extension. Common base of TForm and its descendants (including TMainForm).</summary>
  TFramelessForm = class(TCustomForm)
  private
    FCaptionBar: TCaptionBar;
    FResizeBorder: Integer;
    FWindowInactive: Boolean;

    /// <summary>Whether the window can be resized - only such windows have invisible resize borders on the left, right and
/// bottom (WMNCCalcSize).</summary>
    function  IsSizableFrame: Boolean;
    procedure SetupFrameless; virtual;
    procedure WMActivate(var AMessage: TWMActivate); message WM_ACTIVATE;
    procedure WMNCActivate(var AMessage: TWMNCActivate); message WM_NCACTIVATE;
    procedure WMNCCalcSize(var AMessage: TWMNCCalcSize); message WM_NCCALCSIZE;
  protected
    procedure CaptionChanged; override;
    /// <summary>
    ///   Window border color - differs between a window receiving input and one that is not, as in Windows. Active:
    ///   theme token <c>window.border.active</c> (else <c>border.strong</c>), inactive:
    ///   <c>window.border.inactive</c> (else <c>border.subtle</c>). The caption bar uses <c>caption.bg.inactive</c> and
    ///   <c>caption.fg.inactive</c>.
    /// </summary>
    function DwmBorderColor: TColor; override;
  private
    procedure WMNCHitTest(var AMessage: TWMNCHitTest); message WM_NCHITTEST;
    procedure WMSize(var AMessage: TWMSize); message WM_SIZE;
    { the window buttons of the caption bar, as Windows shows them for BorderIcons and BorderStyle. Only when one of the
      two changes: what the app set on the buttons itself (CaptionBar.BtnMaximize.Visible) stays }
    procedure ShowWindowButtons;
  protected
    procedure SetBorderIcons(AValue: TBorderIcons); override;
    procedure BorderStyleChanged; override;
    { its caption bar is its own (TCaptionBar): no dialog title bar on top of it }
    function WantsDialogTitleBar: Boolean; override;
    procedure BuildFramelessUI(AResizeBorder: Integer);
    procedure ChangeScale(M, D: Integer; isDpiChange: Boolean); override;
    procedure CreateWnd; override;
    /// <summary>Reads the size set by the form file as the content area size - adds the caption bar height to enlarge the
/// window.</summary>
    procedure FormFileApplied(ASizeFromFile: Boolean); override;
    procedure InitializeNewForm; override;
    procedure UpdateFrameMargins; virtual;
    procedure InvalidateCaptionBar; override;
    procedure TitleChanged; override;
    procedure SetCaptionStyleClass(const AValue: string); override;
    procedure SetCaptionBarHeight(AValue: Integer); override;
  public
    /// <summary>Gets the screen coordinates of the bottom left corner of the caption button to show a popup at.</summary>
    /// <param name="AItem">Caption button to show the popup for.</param>
    /// <param name="APos">Screen coordinates obtained. <c>(0, 0)</c> if there is no caption bar.</param>
    /// <returns><c>True</c> if there is a caption bar, <c>False</c> otherwise.</returns>
    function  TryCaptionButtonScreenPos(AItem: TCaptionButtonItem; out APos: TPoint): Boolean; override;
    /// <summary>Control that shows the title, window control buttons and custom buttons at the top of the form.</summary>
    property CaptionBar: TCaptionBar read FCaptionBar;
  published
    { The default must be the same as CAPTION_BAR_H_DEFAULT }
    property CaptionBarHeight default 34;
  end;

  /// <summary>A window, the root of a form file: <c>Caption</c>, <c>ClientSize</c>, <c>OnCreate</c>, <c>OnShow</c>, <c>OnCloseQuery</c>; <c>ShowModal</c> returns the <c>ModalResult</c> of the button pressed. <c>StyleSheet</c> names its CSS.</summary>
  /// <remarks>
  ///   Form that uses the OS standard caption and border. Derived directly from TCustomForm - DWM draws all of the
  ///   caption and system buttons (including dark mode). The client is a pure area separated below the caption by
  ///   WMNCCalcSize, so it is laid out as is in the designer.
  ///
  ///
  ///   Warning: custom caption buttons (CaptionButtons) cannot be shown. Even if the caption is drawn with D2D in the
  ///   NC area, the Win11 DWM immersive caption covers it opaquely and nothing is visible, and making it visible with
  ///   DWMNCRP_DISABLED breaks the whole modern frame (shadow, rounded corners, system buttons) into classic as the
  ///   price. Forms that need caption buttons or caption merging take <see cref="TFramelessForm"/> (caption bar in the
  ///   client area) or TMainForm as their ancestor - TRibbonCaptionForm does so for the same reason.
  ///
  /// </remarks>
  TForm = class(TCustomForm, IEmbeddable)
  private
    /// <summary>Embedded mode - if True, turns off the OS caption and border and becomes pure child content.</summary>
    FEmbedded: Boolean;
    /// <summary>Whether the warning that CaptionButtons are unsupported was already given - reported once per form.</summary>
    FCaptionButtonsWarned: Boolean;

    procedure SetEmbedded(const AValue: Boolean);
    /// <summary>Logical height of the OS caption (DPI scaled). SM_CYCAPTION + frame padding summed.</summary>
    function  CaptionHeightPx: Integer;
    /// <summary>Height of the resize border (top). SM_CYSIZEFRAME + SM_CXPADDEDBORDER.</summary>
    function  ResizeBorderTop: Integer;
  protected
    procedure InitializeNewForm; override;
    function UsesNativeFrame: Boolean; override;
    /// <summary>Gives an unsupported warning if CaptionButtons is filled (there is no path to show them - see
/// remarks).</summary>
    procedure CaptionButtonsChanged; override;
  public
    /// <summary>
    ///   Embedded mode. Setting True turns off the OS standard caption and thick border (WS_CAPTION/WS_THICKFRAME and
    ///   so on) and the caption height reservation (WMNCCalcSize). Use it to reparent as a child window (with Parent)
    ///   and embed it as pure content inside another control. Default False - ordinary top level form behavior is
    ///   unchanged (opt-in). Changing it after the handle is created recreates the window to apply the style again.
    /// </summary>
    property Embedded: Boolean read FEmbedded write SetEmbedded;
  end;

  /// <summary>Class reference type used to pass <c>TForm</c> or a derived class itself when creating a form.</summary>
  TFormClass = class of TForm;

  /// <summary>
  ///   Delphi's <c>IDesignerHook</c> - the channel through which a component talks to the form designer. Given by
  ///   <c>TCustomForm.Designer</c>.
  /// </summary>
  /// <remarks>
  ///   Connects to the designer the IDE hooks (<c>Vcl.Base.Controls.TDesigner</c>, a class) - <c>Modified</c>,
  ///   <c>UniqueName</c>, <c>GetRoot</c>, <c>ValidateRename</c>, <c>UpdateDesigner</c> and <c>DesignPPI</c> answer as
  ///   expected.
  ///   Warning: the designer takes input and grid itself, so <c>IsDesignMsg</c> is always <c>False</c>, and
  ///   <c>PaintGrid</c>, <c>PaintMenu</c>, <c>UpdateCaption</c>, <c>Notification</c> and assigning <c>Form</c> or
  ///   <c>IsControl</c> do nothing.
  ///   Warning: the IDE opens the form on its own design surface, which is not a <c>TCustomForm</c> - then <c>Form</c>
  ///   is <c>nil</c>. Use <c>GetRoot</c> to get the owner.
  /// </remarks>
  IDesignerHook = interface(IDesignerNotify)
    ['{1E431DA5-2BEA-4DE7-A330-CC45FD2FB1EC}']
    function GetCustomForm: TCustomForm;
    procedure SetCustomForm(Value: TCustomForm);
    function GetIsControl: Boolean;
    procedure SetIsControl(Value: Boolean);
    function IsDesignMsg(Sender: TControl; var Message: TMessage): Boolean;
    procedure PaintGrid;
    procedure PaintMenu;
    procedure UpdateCaption(AVisible: Boolean; AUpdateFrame: Boolean);
    procedure ValidateRename(AComponent: TComponent; const CurName, NewName: string);
    procedure UpdateDesigner;
    function UniqueName(const BaseName: string): string;
    function GetRoot: TComponent;
    function DesignPPI(AControl: TWinControl): Integer;
    property IsControl: Boolean read GetIsControl write SetIsControl;
    property Form: TCustomForm read GetCustomForm write SetCustomForm;
  end;

  /// <summary>
  ///   MDI of <c>Application.MainForm</c> - code using this unit calls it by the Delphi name as is, such as
  ///   <c>Application.MainForm.MDIChildCount</c>.
  /// </summary>
  /// <remarks>
  ///   The type of <c>Application.MainForm</c> (<c>TWinForm</c>) is not changed: apps not using this unit use the same
  ///   thing, and a form that knows nothing of MDI can be the main form. If the main form is not a
  ///   <see cref="TCustomForm"/> or not an MDI main form, it answers as a form without children (0, <c>nil</c>, empty
  ///   rectangle) and does nothing.
  /// </remarks>
  TMainFormHelper = class helper(Vcl.WinForms.TFormHelper) for TWinForm
  private
    function  MdiForm: TCustomForm;
    function  GetMainActiveMDIChild: TCustomForm;
    function  GetMainMDIChildCount: Integer;
    function  GetMainMDIChildren(AIndex: Integer): TCustomForm;
    function  GetMainMdiClient: TMdiClient;
    function  GetMainMDIAreaRect: TRect;
    function  GetMainMDIAreaScreenRect: TRect;
    function  GetMainTileMode: TTileMode;
    procedure SetMainTileMode(AValue: TTileMode);
  public
    procedure Cascade;
    procedure Tile;
    procedure ArrangeIcons;
    procedure Next;
    procedure Previous;
    property ActiveMDIChild: TCustomForm read GetMainActiveMDIChild;
    property MDIChildCount: Integer read GetMainMDIChildCount;
    property MDIChildren[AIndex: Integer]: TCustomForm read GetMainMDIChildren;
    property MdiClient: TMdiClient read GetMainMdiClient;
    property MDIAreaRect: TRect read GetMainMDIAreaRect;
    property MDIAreaScreenRect: TRect read GetMainMDIAreaScreenRect;
    property TileMode: TTileMode read GetMainTileMode write SetMainTileMode;
  end;

  /// <summary>
  ///   Gives the form list of <c>Screen</c> in Delphi types - in code using this unit,
  ///   <c>Screen.Forms[I]</c> and <c>Screen.ActiveForm</c> are <c>TForm</c>, <c>Screen.CustomForms[I]</c> and
  ///   <c>Screen.ActiveCustomForm</c> are <c>TCustomForm</c>.
  /// </summary>
  /// <remarks>
  ///   Warning: the lists also hold only forms of that type (same as Delphi) - <c>Forms</c> and <c>FormCount</c> hold
  ///   only <c>TForm</c> (no <c>TDialog</c> or <c>TFramelessForm</c>), <c>CustomForms</c> and <c>CustomFormCount</c>
  ///   only <c>TCustomForm</c> (no windows that inherit <c>TWinForm</c> directly). If the active form is not of that
  ///   type, <c>ActiveForm</c> and <c>ActiveCustomForm</c> are <c>nil</c>.
  ///   To see all forms regardless of class use <c>Screen.WinForms</c>, <c>WinFormCount</c> and <c>ActiveWinForm</c>.
  ///   Warning: unlike Delphi, only forms owned by <c>Application</c> are in the list (the spec of
  ///   <c>Vcl.WinForms.TScreen</c>).
  /// </remarks>
  TScreenHelper = class helper for TScreen
  private
    function  GetDelphiFormCount: Integer;
    function  GetDelphiForm(AIndex: Integer): TForm;
    function  GetDelphiCustomFormCount: Integer;
    function  GetDelphiCustomForm(AIndex: Integer): TCustomForm;
    function  GetDelphiActiveForm: TForm;
    function  GetDelphiActiveCustomForm: TCustomForm;
  public
    property FormCount: Integer read GetDelphiFormCount;
    property Forms[AIndex: Integer]: TForm read GetDelphiForm;
    property CustomFormCount: Integer read GetDelphiCustomFormCount;
    property CustomForms[AIndex: Integer]: TCustomForm read GetDelphiCustomForm;
    property ActiveForm: TForm read GetDelphiActiveForm;
    property ActiveCustomForm: TCustomForm read GetDelphiActiveCustomForm;
  end;

  /// <summary>
  ///   Modal dialog that uses the OS standard caption bar. Not resizable; handles modal z-order.
  /// </summary>
  /// <remarks>
  ///   Warning: assigning <c>BorderStyle</c> is useless - it is a dead line.
  ///   <c>CreateParams</c> always removes <c>WS_THICKFRAME</c>, <c>WS_MINIMIZEBOX</c> and <c>WS_MAXIMIZEBOX</c> and
  ///   adds <c>WS_EX_DLGMODALFRAME</c>. The spec of this class is that it cannot be resized and has only a close
  ///   button, so you cannot make it resizable with <c>bsSizeable</c>, nor do you need to "guarantee" fixed size with
  ///   <c>bsDialog</c>. Either way it compiles and nothing happens, so writing it only misleads the reader.
  ///   <para>Use <see cref="TForm"/> for a window that needs to change size.</para>
  /// </remarks>
  TDialog = class(TCustomForm)
  private
    /// <summary>
    ///   The <c>PopupParent</c> that <c>CreateParams</c> chose by itself. Used only to tell it apart from a value the
    ///   caller specified (comparison only - not dereferenced).
    /// </summary>
    FAutoPopupParent: TCustomWinForm;
    /// <summary>Whether the constructor has finished. Only before that does <c>CreateParams</c> set <c>PopupMode</c> in
/// advance.</summary>
    FContentPadding: Integer;
    FHostForm: TCustomWinForm;

    { Self closing - FCountTimer exists only while counting. }
    FTimeout: Integer;
    FTimeoutResult: TModalResult;
    FCountdown: TCountdown;
    FCountTimer: TTimer;
    /// <summary>Shown modally (from after DoShow until ShowModal ends).</summary>
    FShownModal: Boolean;
    /// <summary>Closing because the time ran out - if CloseQuery blocks it, counting ends there.</summary>
    FTimedOut: Boolean;
    /// <summary>Dialog shown inside a window: if the window's ModalScope is this value, it is the topmost modal.</summary>
    FCountScope: Vcl.Base.Controls.TControl;
    /// <summary>The remaining time text shown last.</summary>
    FCountShown: string;
    /// <summary>The title before the remaining time was appended, and the appended title (empty string if not
/// appended).</summary>
    FTitleBefore: string;
    FTitleShown: string;
    /// <summary>The dialog that started counting before this one on this thread.</summary>
    FOuterCounting: TDialog;

    procedure SetTimeout(AValue: Integer);
    procedure BeginCountdown;
    /// <summary>Ends counting and removes the display (the title returns to the original). Does nothing if not
/// counting.</summary>
    procedure EndCountdown;
    procedure CountdownTick(ASender: TObject);
    /// <summary>Whether another modal (dialog, Windows window, in-form dialog) is on top.</summary>
    function  CountdownBlocked: Boolean;
    /// <summary>Whether input that came to that window belongs to this dialog (including child windows and open
/// lists).</summary>
    function  InputIsHere(AWindow: HWND): Boolean;
    procedure ShowInTitle(const AText: string);

    procedure CMDialogKey(var AMsg: TCMDialogKey); message CM_DIALOGKEY;
    procedure WMEnable(var AMessage: TMessage); message WM_ENABLE;
    procedure SetContentPadding(AValue: Integer);
    procedure SetHostForm(AValue: TCustomWinForm);
    procedure WMSetCursor(var AMessage: TWMSetCursor); message WM_SETCURSOR;
    procedure WMStartUp(var AMessage: TMessage); message WM_STARTUP;
  protected
    procedure Notification(AComponent: TComponent; AOperation: TOperation); override;
    function WantsDialogTitleBar: Boolean; override;
    /// <summary>After the window is shown, pulls the owner window up to directly below it.</summary>
    /// <remarks>
    ///   Warning: <c>PopupParent</c> alone is not enough - it only decides "above whom it stands" and does not stop
    ///   sibling windows from getting in between. In an app that shows several windows and ties them all to the hidden
    ///   application window (<c>MainFormOnTaskbar=False</c>), the whole owner group came up as the dialog appeared and
    ///   the launcher came out in front of the question. Placing the owner directly below us after showing empties the
    ///   space between.
    ///
    ///   Warning: the ancestor <c>TCustomForm</c> is protected - raising it to public here would give H2269 whenever a
    ///   descendant returns it to protected. <c>DoShow</c> is a VCL event dispatcher with no reason to be called from
    ///   outside, so it is left protected like the ancestor.
    /// </remarks>
    procedure DoShow; override;
    /// <summary>
    ///   Picks the window to be this dialog's owner.
    /// </summary>
    /// <returns>Owner window. <c>nil</c> if there is nothing to pick.</returns>
    /// <remarks>
    ///   The order is <see cref="HostForm"/>, the already specified <c>PopupParent</c>, then <see cref="DialogOwner"/>
    ///   (active modal, host window, <c>Application.MainForm</c>). A <c>PopupParent</c> that <c>CreateParams</c> set
    ///   by itself while creating the handle does not count as "specified".
    ///   Warning: in an app with only one window the host window = main form, so it appears centered on the main form.
    ///   With several windows it appears over the window the user was working in - restore the previous behavior with
    ///   <see cref="DialogOwnerFollowsActiveHost"/>.
    /// </remarks>
    function  ResolveHostForm: TCustomWinForm;
    procedure ApplyDwmTheme; override;
    procedure CreateParams(var Params: TCreateParams); override;
    procedure CreateWnd; override;
    procedure InitializeNewForm; override;
    /// <summary>
    ///   Shows the time left until it closes by itself (<see cref="Timeout"/>). In the footer
    ///   (<c>TDialogFooter</c>) if there is room, otherwise after the title.
    /// </summary>
    /// <param name="AText">Text such as '5초 후 닫힘'. Empty removes it.</param>
    procedure ShowCountdown(const AText: string); virtual;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
    /// <summary>The question right before closing. If closing on time out was blocked, ends counting and leaves the
/// window.</summary>
    function ModalCloseQuery: Boolean; override;
    /// <summary>
    ///   Creates the dialog without a DFM.
    /// </summary>
    constructor CreateNew(AOwner: TComponent; Dummy: Integer = 0); override;

    /// <summary>
    ///   Places it at the center of the owner window (<see cref="ResolveHostForm"/>) and brings it back inside the
    ///   work area of the monitor that window is on.
    /// </summary>
    procedure CenterOnHostForm;
    /// <summary>
    ///   Fits the dialog's scale to the scale of the monitor the owner window (<see cref="ResolveHostForm"/>) is on.
    ///   The window size is moved by the same ratio.
    /// </summary>
    /// <remarks>
    ///   Warning: a dialog is created at the primary monitor's scale (before its place is decided). If the owner window
    ///   is on a monitor with another scale, whether the VCL adjusts the scale on moving depends on when the window was
    ///   created, so the same dialog appears at different sizes per monitor. We adjust it before moving to the center.
    ///   <para>Warning: VCL <c>ScaleForPPI</c> skips the window size of forms whose <c>Width</c> was given in code
    ///   (<c>sfWidth</c>) (see the comment in <c>CreateNew</c>), so the client size is moved directly here.</para>
    /// </remarks>
    procedure AlignToHostDpi;


    /// <summary>
    ///   Same as <see cref="CenterOnHostForm"/>.
    /// </summary>
    /// <remarks>
    ///   Warning: only the name is kept so callers do not break (despite the name it centers on the owner window, not
    ///   the main form). New code uses <see cref="CenterOnHostForm"/>.
    /// </remarks>
    procedure CenterOnMainForm; deprecated 'CenterOnHostForm 을 쓰십시오';
    /// <summary>Fits to the owner window's DPI and shows the modal dialog centered on that window.</summary>
    /// <returns>The <c>ModalResult</c> when the dialog closed.</returns>
    /// <remarks>Warning: the owner window chosen when showing stays in <c>PopupParent</c>, so showing again uses the
    /// same window as owner by default.</remarks>
    function ShowModal: Integer; override;
    /// <summary>Sets the string to show in the operating system title bar into <c>Caption</c>.</summary>
    procedure SetTitle(const ATitle: string);

    /// <summary>
    ///   Inner margin of the content area (96 DPI logical value, default 8). The gap between the border and child
    ///   controls. On screen it grows by the current scale.
    /// </summary>
    property ContentPadding: Integer read FContentPadding write SetContentPadding;

    /// <summary>
    ///   Window to be the owner when shown modally. If <c>nil</c> (default), picked in the order active form, then main
    ///   form.
    /// </summary>
    /// <remarks>
    ///   Warning: in an app with several windows, without this the dialog hides behind the window that called it.
    ///   Windows keeps an owned window above its owner only, so a dialog hanging on the main form can go below other
    ///   top level windows that are siblings of the main form. Being modal, input is blocked while the question is
    ///   invisible, which reads as the app being frozen.
    ///   <para>When calling from a frame or panel pass <c>GetParentForm(that control)</c>.</para>
    /// </remarks>
    property HostForm: TCustomWinForm read FHostForm write SetHostForm;
  published
    /// <summary>
    ///   The dialog closes by itself when this time (ms) has passed after it was shown with <c>ShowModal</c>. 0
    ///   (default) means it does not close.
    /// </summary>
    /// <remarks>
    ///   <para>The remaining time is always shown as '<c>5초 후 닫힘</c>' - disappearing without notice makes users
    ///   think they pressed something wrong. In the footer (<c>TDialogFooter</c>) if present, otherwise after the
    ///   title.</para>
    ///   <para>The result is <see cref="TimeoutResult"/> (default <c>TD_TIMEOUT</c>), so it differs from what the user
    ///   pressed.</para>
    ///   <para>If the user presses a key or clicks (including the wheel) in this dialog, counting stops and the display
    ///   is removed - a window being read or edited is not closed. Moving the mouse over does not stop it. Time while
    ///   another modal is on top is not counted.</para>
    ///   <para>Warning: if <c>OnCloseQuery</c> blocks, it does not close and counting ends. Giving a value again while
    ///   shown counts from the start (0 stops).</para>
    ///   <para>Warning: it does not work on a window shown with <c>Show</c> (non-modal).</para>
    ///   <para>Warning: do not use it for destructive actions that must be confirmed.</para>
    /// </remarks>
    property Timeout: Integer read FTimeout write SetTimeout default 0;
    /// <summary>
    ///   Value <c>ShowModal</c> returns when it closed on time out. Default <c>TD_TIMEOUT</c>.
    /// </summary>
    /// <remarks>
    ///   Warning: putting <c>mrOk</c> or <c>mrYes</c> makes nobody answering count as "confirmed". It is safer to keep
    ///   the default and tell them apart in the caller. <c>mrNone</c> (0) cannot close the window, so it closes with
    ///   <c>TD_TIMEOUT</c>.
    /// </remarks>
    property TimeoutResult: TModalResult read FTimeoutResult write FTimeoutResult default TD_TIMEOUT;
  end;

  /// <summary>
  ///   Base of dialogs the library provides (ask for text, font, print ...). Even if the app turns on
  ///   <c>Application.KeyEntry</c>, Enter always presses the OK button - a window asking one field does not make you
  ///   press Enter twice.
  /// </summary>
  TReadyDialog = class(TDialog)
  protected
    procedure InitializeNewForm; override;
  end;

/// <summary>Renumbers the tab order to the order visible on screen (top to bottom, left to right on the same line).
///   Call it once right before showing the form.</summary>
/// <param name="AParent">Container used as the base. Usually the form itself.</param>
/// <param name="ARecursive">Whether to go into child containers (tab pages, panels).</param>
/// <remarks>
///   Warning: hand numbering always goes wrong. Every time a control is deleted or moved a hole appears in the
///   numbers and the designer does not fill it - Tab jumps to the bottom of the screen. The visible place is the
///   order, so deriving it from coordinates means it cannot be forgotten.
///   Warning: controls with <c>TabStop</c> off are skipped - the number of a control that is not a tab stop is
///     meaningless, and inserting it would push the rest by one.
///   Warning: equal places keep the original order - overlapped controls are not shuffled for nothing.
///   Warning: it does not suit two column layouts - for a form where "down the left column, then the right" is
///     natural, do not call it and set by hand. A single column settings form is the place for this function.
/// </remarks>
procedure ApplyVisualTabOrder(AParent: TWinControl; ARecursive: Boolean = True);

/// <summary>Converts work area coordinates (<c>rcNormalPosition</c> of <c>GetWindowPlacement</c>) to screen
/// coordinates.</summary>
/// <param name="ARect">Rectangle in work area coordinates.</param>
/// <param name="AWork">Work area of that monitor (<c>rcWork</c>).</param>
/// <param name="AMonitor">The whole monitor (<c>rcMonitor</c>).</param>
/// <returns>Rectangle in screen coordinates. If the taskbar is at the top or left it is moved by its
/// thickness.</returns>
/// <remarks>
///   Warning: <c>rcNormalPosition</c> is not in screen coordinates - putting it into <c>Left</c> and <c>Top</c> as is
///   shifts the window by the taskbar thickness every time it opens when the taskbar is at the top or left.
/// </remarks>
function WorkspaceToScreen(const ARect, AWork, AMonitor: TRect): TRect;

/// <summary>Returns True while a modal dialog (TDialog) is on top.
///   Used by the guard against NC (border and caption) activation flicker of the main form.</summary>
function HasActiveModalDialog: Boolean;

/// <summary>
///   Shakes the window left and right briefly to say "wrong" (0.4 s, three decreasing times). Ends in place.
/// </summary>
/// <param name="AForm">Window to shake. Does nothing for an invisible or maximized window.</param>
/// <remarks>
///   Returns immediately - input is accepted while shaking. Calling again while shaking starts over, and the window
///   may be freed midway. Does not shake if Windows animation effects are off or <c>ReduceMotion</c> is on.
/// </remarks>
procedure ShakeForm(AForm: TCustomWinForm);

type
  /// <summary>A procedure that picks "the window the user is working in now" to own a dialog. <c>nil</c> if there is
/// nothing to pick.</summary>
  TActiveHostWindowFunc = function: TCustomWinForm;

/// <summary>
///   Default host window - the top level form containing the active form. <c>Application.MainForm</c> for a modal
///   window, popup, hidden window or when there is no active form.
/// </summary>
/// <returns>Host window. <c>nil</c> if there is no main form either.</returns>
/// <remarks>
///   If a form embedded inside another window (a workbench panel, a form in a tab) is active, the window containing it
///   is returned - making the embedded form the owner would show the dialog in the middle of that piece.
/// </remarks>
function DefaultActiveHostWindow: TCustomWinForm;

/// <summary>
///   The one place where windows without a specified owner, such as dialogs and busy overlays, pick a default owner.
/// </summary>
/// <param name="AExclude">Window not to pick (usually the picking dialog itself). Nothing is excluded if nil.</param>
/// <returns>Owner window. <c>nil</c> if there is nothing to pick.</returns>
/// <remarks>
///   Order: the active modal window (a question opened over it is owned by that modal), <see cref="ActiveHostWindow"/>,
///   <c>Application.MainForm</c>.
///   Warning: behavior changed here - in an app with several windows the dialog appears not over the main form but over
///   the window the user was working in and its monitor. To keep the old way (<c>Screen.ActiveWinForm</c> then main
///   form) turn off <see cref="DialogOwnerFollowsActiveHost"/>.
/// </remarks>
function DialogOwner(AExclude: TCustomWinForm = nil): TCustomWinForm;

/// <summary>Gives the form the control is on as a <c>TCustomForm</c>, like Delphi.</summary>
/// <remarks>
///   <c>Vcl.WinForms.GetParentForm</c> gives a <c>TCustomWinForm</c> - code using this unit sees this one so that
///   ported <c>var F: TCustomForm := GetParentForm(Self)</c> works as is.
///   Warning: <c>nil</c> if the form is not a <c>TCustomForm</c> (platform forms, windows inheriting <c>TWinForm</c>
///   directly) - to get those too, call <c>Vcl.WinForms.GetParentForm</c> with the full name.
/// </remarks>
function GetParentForm(AControl: TWinControl; ATopForm: Boolean = True): TCustomForm;

/// <summary>Whether AControl is on a form that turned on <see cref="TCustomForm.KeyEntry"/>.</summary>
function UsesKeyEntry(AControl: Vcl.Base.Controls.TControl): Boolean;
/// <summary>
///   The field the person is filling when <paramref name="AControl"/> has focus - the grid if it is an editor of a
///   grid cell, the outer one if a field made of several controls. <c>nil</c> for things that take no value, such as
///   buttons.
/// </summary>
function EntryFieldOf(AControl: Vcl.Base.Controls.TControl): Vcl.Base.Controls.TControl;
/// <summary>
///   Keys usable in the input field containing that control - <c>FieldKeys</c> of the form and app, buttons in the
///   field, and what F4 opens. In order of usefulness, and for the same key only the one that actually runs appears.
///   Empty if not an input field.
/// </summary>
/// <remarks>To show them in the status bar, turn on <c>TStatusBar.ShowFieldKeys</c>.</remarks>
function FieldKeyHints(AControl: Vcl.Base.Controls.TControl): TArray<TFieldKeyHint>;
/// <summary><see cref="FieldKeyHints"/> on one line: <c>F2 Find customer   F4 List</c>.</summary>
function FieldKeyHintText(AControl: Vcl.Base.Controls.TControl): string;
/// <summary>Repaints <paramref name="AControl"/> whenever focus moves within the form. Removed by itself when
/// freed.</summary>
procedure RepaintOnFocusMove(AControl: Vcl.Base.Controls.TControl; AOn: Boolean);
/// <summary>Like <see cref="GetParentForm"/> but raises an exception if there is no form.</summary>
function ValidParentForm(AControl: TWinControl; ATopForm: Boolean = True): TCustomForm;

var
  /// <summary>
  ///   The procedure that picks the host window. Default <see cref="DefaultActiveHostWindow"/>. A shell with several
  ///   windows swaps in a function that returns its "current window". <c>nil</c> means the main form.
  /// </summary>
  ActiveHostWindow: TActiveHostWindowFunc = DefaultActiveHostWindow;
  /// <summary>
  ///   If True (default), ownerless dialogs follow the host window of <see cref="DialogOwner"/>. If False, as before:
  ///   <c>Screen.ActiveWinForm</c> then <c>Application.MainForm</c>.
  /// </summary>
  /// <remarks>Warning: the default is that dialogs appear over the active window and its monitor - turn it off only in
  /// an app that must always show them over the main form.</remarks>
  DialogOwnerFollowsActiveHost: Boolean = True;

resourcestring
  SFormAccMoreItemsFormat = ' 외 %d개';
  SFormAccValueNo = '아니요';
  SFormAccValueEmpty = '비어 있음';
  SFormCaptionButtonsUnsupportedFormat = 'TForm(%s) 은 OS 캡션이라 CaptionButtons 를 표시할 수 없습니다 — TFramelessForm/TMainForm 을 조상으로 쓰십시오.';

{ Place to print (device pixels): from the size and PPI of the form picture and the size and PPI of the paper }
function FormPrintArea(AScale: TPrintScale; AWidth, AHeight, APPI, APageWidth, APageHeight, APagePPIX, APagePPIY: Integer): TRect;

var
  { Printing of TCustomForm.Print: opens a document and lets one page be drawn on that device. Vcl.Printers hooks it to
      its Printer }
  FormPrintHook: procedure(const ATitle: string; const APage: TProc<HDC>) = nil;

implementation

{$REGION 'uses'}
uses
  Winapi.WinSpool,
  Vcl.ActionList,
  Vcl.Buttons,
  Vcl.Commands,
  Vcl.DialogFooter,
  Vcl.FormFile,
  Vcl.MdiWindows,
  Vcl.ShortCuts,
  Vcl.Styles,
  Vcl.StyleBridge,
  Vcl.TopMostGuard,    { 「항상 위」 창 밑에 모달이 깔려 앱이 멈추는 것을 막는다 — SC 폼을 쓰는 앱이면 따로 켜지 않아도 돈다 }
  Winapi.MultiMon,   { MonitorFromRect·GetMonitorInfo — 모니터를 뺀 뒤 창을 데려온다(EnsureOnScreen) }
  System.IOUtils,
  System.Math,
  System.StrUtils,
  System.TypInfo,   { GetTypeData(TypeInfo(T)) — AddControl<T> 가 T 의 클래스를 얻는다 }
  Vcl.Bar.Popup,
  System.CommonStrings,
  System.Json,
  System.Log,
  Vcl.PopupControl,
  System.Settings,
  System.AppInfo,
  Vcl.ThemeSelector,
  System.Utils,
  Vcl.AnimTypes,
  Vcl.AnimEngine;
{$ENDREGION}

{ Load/SaveWindowPosition 은 settings.yaml 의 'windows' 섹션 아래 평탄화된 키 사용.
  예: windows.main.left, windows.main.top, ...
  PositionKey 는 메인폼에만 세팅한다 — 다른 창은 위치를 저장하지 않는다. }

{ 주의: 캡션을 잡을 수 있으려면 최소한 이만큼은 화면에 보여야 한다(96DPI 논리값). }
const
  ONSCREEN_MIN_GRAB_96 = 120;

type
  { Delphi's interface of the platform's designer }
  TFormDesignerHook = class(TDesignerLink, IDesignerNotify, IDesignerHook)
  public
    { IDesignerNotify }
    procedure Modified;
    procedure Notification(AnObject: TPersistent; Operation: TOperation);
    { IDesignerHook }
    function  GetCustomForm: TCustomForm;
    procedure SetCustomForm(Value: TCustomForm);
    function  GetIsControl: Boolean;
    procedure SetIsControl(Value: Boolean);
    function  IsDesignMsg(Sender: TControl; var Message: TMessage): Boolean;
    procedure PaintGrid;
    procedure PaintMenu;
    procedure UpdateCaption(AVisible: Boolean; AUpdateFrame: Boolean);
    procedure ValidateRename(AComponent: TComponent; const CurName, NewName: string);
    procedure UpdateDesigner;
    function  UniqueName(const BaseName: string): string;
    function  GetRoot: TComponent;
    function  DesignPPI(AControl: TWinControl): Integer;
  end;

procedure TFormDesignerHook.Modified;
begin
  if Assigned(Designer) then
  begin
    Designer.Modified;
  end;
end;

procedure TFormDesignerHook.Notification(AnObject: TPersistent; Operation: TOperation);
begin
  { 디자이너는 컴포넌트가 드나드는 것을 폼에서 직접 본다 }
end;

function TFormDesignerHook.GetCustomForm: TCustomForm;
begin
  var LRoot := GetRoot;
  Result := if LRoot is TCustomForm then TCustomForm(LRoot) else nil;
end;

procedure TFormDesignerHook.SetCustomForm(Value: TCustomForm);
begin
  { 디자이너가 맡은 폼은 바뀌지 않는다 }
end;

function TFormDesignerHook.GetIsControl: Boolean;
begin
  Result := False;
end;

procedure TFormDesignerHook.SetIsControl(Value: Boolean);
begin
end;

function TFormDesignerHook.IsDesignMsg(Sender: TControl; var Message: TMessage): Boolean;
begin
  { 디자이너가 받을 입력은 컨트롤에 오기 전에 이미 걸러졌다 — 여기까지 온 메시지는 컨트롤의 것이다 }
  Result := False;
end;

procedure TFormDesignerHook.PaintGrid;
begin
  { 디자이너가 스스로 그린다(TDesigner.PaintBackground) }
end;

procedure TFormDesignerHook.PaintMenu;
begin
end;

procedure TFormDesignerHook.UpdateCaption(AVisible: Boolean; AUpdateFrame: Boolean);
begin
end;

procedure TFormDesignerHook.ValidateRename(AComponent: TComponent; const CurName, NewName: string);
begin
  var LRoot := GetRoot;
  if not Assigned(LRoot) or (NewName = '') or SameText(CurName, NewName) then
  begin
    Exit;
  end;

  var LTaken := LRoot.FindComponent(NewName);
  if Assigned(LTaken) and (LTaken <> AComponent) then
  begin
    raise EComponentError.CreateFmt('A component named %s already exists', [NewName]);
  end;
end;

procedure TFormDesignerHook.UpdateDesigner;
begin
  var LRoot := GetRoot;
  if LRoot is TControl then
  begin
    TControl(LRoot).Invalidate;
  end;
end;

function TFormDesignerHook.UniqueName(const BaseName: string): string;
begin
  { 디자이너가 사라진 뒤에도 쥐고 있을 수 있다 — 그때는 견줄 이름이 없다 }
  Result := if Assigned(Designer) then Designer.UniqueName(BaseName) else BaseName + '1';
end;

function TFormDesignerHook.GetRoot: TComponent;
begin
  Result := if Assigned(Designer) then Designer.GetRoot else nil;
end;

function TFormDesignerHook.DesignPPI(AControl: TWinControl): Integer;
begin
  Result := if Assigned(AControl) then AControl.CurrentPPI else USER_DEFAULT_SCREEN_DPI;
end;

{ 주의: Self 가 TCustomForm 이 아닐 수 있다 — 컴포넌트는 소유자를 확인 없이 TCustomForm 으로 바꿔 부르고, IDE 의 디자인
  판은 TCustomForm 이 아니다(Vcl.FormFile.Surface.TFormSurface). 두 클래스가 함께 물려받은 Designer 말고는 이 폼의 필드나
  가상 메서드를 건드리지 않는다. }
function TCustomForm.GetDesignerHook: IDesignerHook;
begin
  Result := nil;
  if Assigned(inherited Designer) then
  begin
    Result := TFormDesignerHook(inherited Designer.Link(TFormDesignerHook));
  end;
end;

function WorkspaceToScreen(const ARect, AWork, AMonitor: TRect): TRect;
begin
  Result := ARect;
  Result.Offset(AWork.Left - AMonitor.Left, AWork.Top - AMonitor.Top);
end;

{ 창 사각형의 <b>캡션 띠</b>가 어느 모니터 작업 영역 안에서 잡을 만큼 보이는가.
  주의: Screen.Monitors 가 아니라 API 로 묻는다 — VCL 의 모니터 목록은 모니터를 뺀 직후 낡아 있을 수 있다. }
function CaptionReachable(const ARect: TRect; ACaptionH, AMinGrab: Integer): Boolean;
begin
  var LStrip := Rect(ARect.Left, ARect.Top, ARect.Right, ARect.Top + ACaptionH);
  var LMon := MonitorFromRect(@LStrip, MONITOR_DEFAULTTONULL);

  if LMon = 0 then
  begin
    Exit(False);
  end;

  var LInfo: TMonitorInfo;
  LInfo.cbSize := SizeOf(LInfo);

  if not GetMonitorInfo(LMon, @LInfo) then
  begin
    Exit(True);
  end;

  var LSeen: TRect;

  if not IntersectRect(LSeen, LStrip, LInfo.rcWork) then
  begin
    Exit(False);
  end;

  Result := (LSeen.Width >= System.Math.Min(AMinGrab, ARect.Width)) and (LSeen.Height >= ACaptionH div 2);
end;

{ 캡션이 보이지 않는 사각형을 가장 가까운 모니터 작업 영역 안으로 옮긴다(크기는 넘치면 줄인다).
  어느 모니터와도 겹치지 않으면(그 모니터가 빠졌다) 가운데로, 조금 걸쳐 있으면 가장자리로 당긴다.
  주의: 옮겼으면 True. }
function FitRectToScreen(var ARect: TRect; ACaptionH, AMinGrab: Integer): Boolean;
begin
  if CaptionReachable(ARect, ACaptionH, AMinGrab) then
  begin
    Exit(False);
  end;

  var LLost := MonitorFromRect(@ARect, MONITOR_DEFAULTTONULL) = 0;
  var LMon := MonitorFromRect(@ARect, MONITOR_DEFAULTTONEAREST);
  var LInfo: TMonitorInfo;
  LInfo.cbSize := SizeOf(LInfo);

  if (LMon = 0) or not GetMonitorInfo(LMon, @LInfo) then
  begin
    Exit(False);
  end;

  var LWork := LInfo.rcWork;
  var LW := System.Math.Min(ARect.Width, LWork.Width);
  var LH := System.Math.Min(ARect.Height, LWork.Height);
  var LL: Integer;
  var LT: Integer;

  if LLost then
  begin
    LL := LWork.Left + (LWork.Width - LW) div 2;
    LT := LWork.Top + (LWork.Height - LH) div 2;
  end
  else
  begin
    LL := EnsureRange(ARect.Left, LWork.Left, LWork.Right - LW);
    LT := EnsureRange(ARect.Top, LWork.Top, LWork.Bottom - LH);
  end;

  ARect := Bounds(LL, LT, LW, LH);
  Result := True;
end;

const
  CAPTION_BAR_H_DEFAULT  = 34;
  DIALOG_CAPTION_H       = 30;
  DIALOG_BORDER          = 1;
  DIALOG_RESIZE_HIT      = 6;
  RESIZE_BORDER_DEFAULT  = 5;

  DWMWA_USE_IMMERSIVE_DARK_MODE = 20;
  SM_CXPADDEDBORDERWINDOW       = 92;

var
  { ShowModal 진입/종료 시 증감하는 모달 다이얼로그 활성 카운터 (UI 스레드 전용). }
  GModalDialogCount: Integer = 0;

{ 주의: <b>같은 줄인지를 <c>Top</c> 으로 재지 않는다.</b> 한 줄에 높이가 다른 것들이
  나란히 서면(24px 콤보 옆 22px 버튼) 세로 가운데를 맞추느라 <c>Top</c> 이 1~2px
  어긋나는데, 그것을 「윗줄·아랫줄」로 읽으면 <b>왼→오른쪽 규칙이 그 줄에서만 깨진다</b>.
  주의: <b>세로 중심</b>이 서로의 높이 안에 들면 같은 줄로 본다 — 눈이 한 줄로 읽는 기준과 같다. }
function TabOrderComesAfter(A, B: TWinControl): Boolean;
begin
  var LCA := A.Top + A.Height div 2;
  var LCB := B.Top + B.Height div 2;

  var LTol := A.Height;
  if B.Height < LTol then
  begin
    LTol := B.Height;
  end;

  LTol := LTol div 2;

  if Abs(LCA - LCB) <= LTol then
  begin
    Result := A.Left > B.Left;

    Exit;
  end;

  Result := LCA > LCB;
end;

procedure ApplyVisualTabOrder(AParent: TWinControl; ARecursive: Boolean);
begin
  if not Assigned(AParent) then
  begin
    Exit;
  end;

  var LKids: TArray<TWinControl> := nil;

  for var I := 0 to AParent.ControlCount - 1 do
  begin
    if not (AParent.Controls[I] is TWinControl) then
    begin
      Continue;
    end;

    var LWin := TWinControl(AParent.Controls[I]);

    { 자식 컨테이너 안은 <b>따로 매긴다</b> — 탭 순서는 같은 부모 안 형제끼리의 것이라
      탭 페이지를 넘나들며 한 줄로 세우면 안 된다. }
    if ARecursive then
    begin
      ApplyVisualTabOrder(LWin, True);
    end;

    if not LWin.TabStop then
    begin
      Continue;
    end;

    LKids := LKids + [LWin];
  end;

  if Length(LKids) < 2 then
  begin
    Exit;
  end;

  { 삽입 정렬 — 개수가 폼 하나치라 작고, <b>같은 자리의 원래 순서가 보존</b>된다
    (빠른 정렬 계열은 그 보장이 없어 겹친 컨트롤이 매번 다르게 뒤집힌다). }
  for var I := 1 to High(LKids) do
  begin
    var LCur := LKids[I];
    var J := I - 1;

    while (J >= 0) and TabOrderComesAfter(LKids[J], LCur) do
    begin
      LKids[J + 1] := LKids[J];
      Dec(J);
    end;

    LKids[J + 1] := LCur;
  end;

  for var I := 0 to High(LKids) do
  begin
    LKids[I].TabOrder := I;
  end;
end;

function HasActiveModalDialog: Boolean;
begin
  Result := GModalDialogCount > 0;
end;

function DefaultActiveHostWindow: TCustomWinForm;
begin
  var LForm := Screen.ActiveWinForm;
  // 다른 프로그램이 앞에 있으면 활성 창이 없다 — 사용자가 마지막에 있던 창을 고른다.
  if not Assigned(LForm) then
  begin
    var LLast := FormOfWindow(DialogOwnerWindow);
    LForm := if LLast is TCustomWinForm then TCustomWinForm(LLast) else nil;
  end;

  if Assigned(LForm) then
  begin
    LForm := Vcl.WinForms.GetParentForm(LForm, True);
  end;

  // 팝업(드롭다운·테마 고르기)은 일하는 창이 아니다 — 그 위에 대화상자를 세우면 팝업이 닫히며 주인을 잃는다.
  if Assigned(LForm) and LForm.Visible and not (fsModal in LForm.FormState) and not (LForm is TPopupControl) then
  begin
    Exit(LForm);
  end;

  Result := Application.MainForm;
end;

{$REGION 'TMainFormHelper'}

{ Application.MainForm 은 TCustomWinForm 을 바로 물려받은 폼도 TWinForm 으로 준다 — 실제 클래스를 본다 }
function TMainFormHelper.MdiForm: TCustomForm;
begin
  var LForm: TObject := Self;
  Result := if LForm is TCustomForm then TCustomForm(LForm) else nil;
end;

procedure TMainFormHelper.Cascade;
begin
  var LForm := MdiForm;
  if Assigned(LForm) then
  begin
    LForm.Cascade;
  end;
end;

procedure TMainFormHelper.Tile;
begin
  var LForm := MdiForm;
  if Assigned(LForm) then
  begin
    LForm.Tile;
  end;
end;

procedure TMainFormHelper.ArrangeIcons;
begin
  var LForm := MdiForm;
  if Assigned(LForm) then
  begin
    LForm.ArrangeIcons;
  end;
end;

procedure TMainFormHelper.Next;
begin
  var LForm := MdiForm;
  if Assigned(LForm) then
  begin
    LForm.Next;
  end;
end;

procedure TMainFormHelper.Previous;
begin
  var LForm := MdiForm;
  if Assigned(LForm) then
  begin
    LForm.Previous;
  end;
end;

function TMainFormHelper.GetMainActiveMDIChild: TCustomForm;
begin
  var LForm := MdiForm;
  Result := if Assigned(LForm) then LForm.ActiveMDIChild else nil;
end;

function TMainFormHelper.GetMainMDIChildCount: Integer;
begin
  var LForm := MdiForm;
  Result := if Assigned(LForm) then LForm.MDIChildCount else 0;
end;

function TMainFormHelper.GetMainMDIChildren(AIndex: Integer): TCustomForm;
begin
  var LForm := MdiForm;
  if LForm = nil then
  begin
    raise EListError.CreateFmt('List index out of bounds (%d)', [AIndex]);
  end;

  Result := LForm.MDIChildren[AIndex];
end;

function TMainFormHelper.GetMainMdiClient: TMdiClient;
begin
  var LForm := MdiForm;
  Result := if Assigned(LForm) then LForm.MdiClient else nil;
end;

function TMainFormHelper.GetMainMDIAreaRect: TRect;
begin
  var LForm := MdiForm;
  Result := if Assigned(LForm) then LForm.MDIAreaRect else TRect.Empty;
end;

function TMainFormHelper.GetMainMDIAreaScreenRect: TRect;
begin
  var LForm := MdiForm;
  Result := if Assigned(LForm) then LForm.MDIAreaScreenRect else TRect.Empty;
end;

function TMainFormHelper.GetMainTileMode: TTileMode;
begin
  var LForm := MdiForm;
  Result := if Assigned(LForm) then LForm.TileMode else tbHorizontal;
end;

procedure TMainFormHelper.SetMainTileMode(AValue: TTileMode);
begin
  var LForm := MdiForm;
  if Assigned(LForm) then
  begin
    LForm.TileMode := AValue;
  end;
end;

{$ENDREGION}

{$REGION 'TScreenHelper'}
{ Application 이 소유한 폼 가운데 AClass 인 것의 AIndex 번째. AIndex 가 -1 이면 세기만 한다(ACount). }
function ScreenFormOfClass(AClass: TCustomWinFormClass; AIndex: Integer; out ACount: Integer): TCustomWinForm;
begin
  Result := nil;
  ACount := 0;
  if not Assigned(Application) then
  begin
    Exit;
  end;

  for var I := 0 to Application.ComponentCount - 1 do
  begin
    var LComponent := Application.Components[I];
    if LComponent is AClass then
    begin
      if ACount = AIndex then
      begin
        Exit(TCustomWinForm(LComponent));
      end;

      Inc(ACount);
    end;
  end;
end;

function TScreenHelper.GetDelphiFormCount: Integer;
begin
  ScreenFormOfClass(TForm, -1, Result);
end;

function TScreenHelper.GetDelphiForm(AIndex: Integer): TForm;
begin
  var LCount: Integer;
  Result := TForm(ScreenFormOfClass(TForm, AIndex, LCount));
  if (AIndex < 0) or not Assigned(Result) then
  begin
    raise EListError.CreateFmt('Form index %d out of bounds', [AIndex]);
  end;
end;

function TScreenHelper.GetDelphiCustomFormCount: Integer;
begin
  ScreenFormOfClass(TCustomForm, -1, Result);
end;

function TScreenHelper.GetDelphiCustomForm(AIndex: Integer): TCustomForm;
begin
  var LCount: Integer;
  Result := TCustomForm(ScreenFormOfClass(TCustomForm, AIndex, LCount));
  if (AIndex < 0) or not Assigned(Result) then
  begin
    raise EListError.CreateFmt('Form index %d out of bounds', [AIndex]);
  end;
end;

function TScreenHelper.GetDelphiActiveForm: TForm;
begin
  var LActive := ActiveWinForm;
  Result := if LActive is TForm then TForm(LActive) else nil;
end;

function TScreenHelper.GetDelphiActiveCustomForm: TCustomForm;
begin
  var LActive := ActiveWinForm;
  Result := if LActive is TCustomForm then TCustomForm(LActive) else nil;
end;
{$ENDREGION}

function InnermostForm(AControl: Vcl.Base.Controls.TControl): TCustomForm;
begin
  while Assigned(AControl) and not (AControl is TCustomForm) do
  begin
    AControl := AControl.Parent;
  end;

  Result := TCustomForm(AControl);
end;

function UsesKeyEntry(AControl: Vcl.Base.Controls.TControl): Boolean;
begin
  var LForm := InnermostForm(AControl);
  Result := Assigned(LForm) and LForm.UsesKeyEntry;
end;

function EntryFieldOf(AControl: Vcl.Base.Controls.TControl): Vcl.Base.Controls.TControl;
begin
  Result := if Assigned(AControl) and AControl.TakesEntry then AControl else nil;
  while Assigned(AControl) and not (AControl is Vcl.Base.Controls.TWinControl) do
  begin
    if AControl.TabStop and AControl.CanFocus and AControl.TakesEntry then
    begin
      Result := AControl;
    end;

    AControl := AControl.Parent;
  end;
end;

function FieldKeyHints(AControl: Vcl.Base.Controls.TControl): TArray<TFieldKeyHint>;
begin
  var LHints: TArray<TFieldKeyHint> := nil;
  var LField := EntryFieldOf(AControl);
  if not Assigned(LField) then
  begin
    Exit(nil);
  end;

  var LAdd: Vcl.Base.Controls.TKeyHintProc := procedure(AShortCut: Word; const ACaption: string)
    begin
      { 먼저 나온 것이 키를 갖는다 }
      for var LHint in LHints do
      begin
        if LHint.ShortCut = AShortCut then
        begin
          Exit;
        end;
      end;

      var LNew: TFieldKeyHint;
      LNew.ShortCut := AShortCut;
      LNew.Caption := ACaption;
      LHints := LHints + [LNew];
    end;

  var LForm := InnermostForm(LField);
  while Assigned(LForm) do
  begin
    if Assigned(LForm.FFieldKeys) then
    begin
      LForm.FFieldKeys.Tell(LField, LAdd);
    end;

    LForm := InnermostForm(LForm.Parent);
  end;

  Application.FieldKeys.Tell(LField, LAdd);
  LField.KeyHints(LAdd);

  { 이름 없는 키는 자리만 차지했다 }
  Result := nil;
  for var LHint in LHints do
  begin
    if LHint.Caption <> '' then
    begin
      Result := Result + [LHint];
    end;
  end;
end;

function FieldKeyHintText(AControl: Vcl.Base.Controls.TControl): string;
begin
  Result := '';
  for var LHint in FieldKeyHints(AControl) do
  begin
    if Result <> '' then
    begin
      Result := Result + '   ';
    end;

    Result := Result + ShortCutToText(LHint.ShortCut) + ' ' + LHint.Caption;
  end;
end;

type
  { 포커스가 옮겨지면 다시 그릴 컨트롤들 }
  TFocusWatchers = class(TComponent)
  private
    FItems: TList;
  protected
    procedure Notification(AComponent: TComponent; AOperation: TOperation); override;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
  end;

var
  GFocusWatchers: TFocusWatchers;

constructor TFocusWatchers.Create(AOwner: TComponent);
begin
  inherited;
  FItems := TList.Create;
end;

destructor TFocusWatchers.Destroy;
begin
  FreeAndNil(FItems);
  inherited;
end;

procedure TFocusWatchers.Notification(AComponent: TComponent; AOperation: TOperation);
begin
  inherited;
  if (AOperation = opRemove) and Assigned(FItems) then
  begin
    FItems.Remove(AComponent);
  end;
end;

procedure RepaintOnFocusMove(AControl: Vcl.Base.Controls.TControl; AOn: Boolean);
begin
  if AOn then
  begin
    if not Assigned(GFocusWatchers) then
    begin
      GFocusWatchers := TFocusWatchers.Create(nil);
    end;

    if GFocusWatchers.FItems.IndexOf(AControl) < 0 then
    begin
      GFocusWatchers.FItems.Add(AControl);
      AControl.FreeNotification(GFocusWatchers);
    end;
  end
  else
  if Assigned(GFocusWatchers) and (GFocusWatchers.FItems.Remove(AControl) >= 0) then
  begin
    AControl.RemoveFreeNotification(GFocusWatchers);
  end;
end;

procedure TCustomForm.FocusedInside(ATarget: Vcl.Base.Controls.TControl);
begin
  inherited;

  if Assigned(GFocusWatchers) then
  begin
    for var I := 0 to GFocusWatchers.FItems.Count - 1 do
    begin
      Vcl.Base.Controls.TControl(GFocusWatchers.FItems[I]).Invalidate;
    end;
  end;
end;

{ Vcl.Base.Forms.FieldKeyPresser }
function PressFieldKey(AForm: Vcl.Base.Forms.TForm; AShortCut: TShortCut; ARepeated: Boolean): Boolean;
begin
  Result := False;
  { 열린 목록이나 메뉴의 키는 그것의 것이다 }
  if HasActivePopupControl or HasActivePopup or (csDesigning in AForm.ComponentState) then
  begin
    Exit;
  end;

  var LField := EntryFieldOf(AForm.FocusedControl);
  if not Assigned(LField) then
  begin
    Exit;
  end;

  { 안쪽 폼의 것부터 }
  var LForm := InnermostForm(LField);
  while Assigned(LForm) do
  begin
    var LOuter := InnermostForm(LForm.Parent);
    if Assigned(LForm.FFieldKeys) and LForm.FFieldKeys.Press(LField, AShortCut, ARepeated) then
    begin
      Exit(True);
    end;

    LForm := LOuter;
  end;

  Result := Application.FieldKeys.Press(LField, AShortCut, ARepeated);
end;

var
  GFinishingEdit: Boolean;

{ 명령이 칸 때문에 돌지 않았다. ERefusal: 필드가 낸 예외, 칸이 스스로 막았으면 nil }
procedure CommandRefused(AForm: TCustomForm; ERefusal: Exception);
begin
  var LField := AForm.ActiveControl;
  RefusedField := LField;
  { 없던 일로 하는 예외는 말없이 끝난다. 접근 위반 같은 것은 칸의 값 탓이 아니다 }
  if not Assigned(LField) or (ERefusal is EAbort) or (ERefusal is EExternal) then
  begin
    Exit;
  end;

  var LHint := SLangDef('input.escape', 'Esc 키를 누르면 입력하기 전 값으로 되돌립니다.');
  if Assigned(ERefusal) then
  begin
    SetRefusalHint(ERefusal, LHint);
  end;

  var LAround := LField;
  while Assigned(LAround) and (LAround <> AForm) and not LAround.TellWayBack(LHint) do
  begin
    LAround := LAround.Parent;
  end;
end;

{ Vcl.Base.Controls.FinishEditBefore 가 부른다 }
function FinishEditBeforeCommand(ACommand: TObject): Boolean;
begin
  Result := True;
  { 확정하는 중에 난 이벤트가 단추를 눌렀거나, 타이머가 눌렀다(사람은 아직 치고 있다) }
  if GFinishingEdit or (Vcl.Base.Controls.DispatchedMessage = WM_TIMER) or not Application.FinishBeforeCommands or
    ((ACommand is TContainedAction) and not TContainedAction(ACommand).FinishesEditFirst) or
    ((ACommand is TCommand) and not TCommand(ACommand).FinishesEdit) then
  begin
    Exit;
  end;

  { 제 창으로 뜬 팝업(접은 리본의 목록)에서 눌렀으면 치던 칸은 그것을 연 창에 있다 }
  var LActive := FormOfWindow(GetActiveWindow);
  while Assigned(LActive) and LActive.KeepsTab do
  begin
    LActive := FormOfWindow(GetWindow(LActive.Handle, GW_OWNER));
  end;

  if not Assigned(LActive) then
  begin
    Exit;
  end;

  { MDI: 툴바는 메인 폼에, 치던 칸은 자식 폼에 있다 }
  var LForm := InnermostForm(LActive.FocusedControl);
  if not Assigned(LForm) or (csDesigning in LForm.ComponentState) then
  begin
    Exit;
  end;

  var LField := LForm.ActiveControl;
  var LEntry := LForm.UsesKeyEntry;
  var LFrom, LTo: Cardinal;
  LFrom := 0;
  LTo := 0;
  if not LEntry and Assigned(LField) then
  begin
    LField.Perform(EM_GETSEL, WPARAM(@LFrom), LPARAM(@LTo));
  end;

  GFinishingEdit := True;
  Vcl.Base.Controls.FinishingInPlace := not LEntry;
  RefusedField := nil;
  try
    try
      Result := LForm.FinishFocusedEdit;
    except
      on E: Exception do
      begin
        CommandRefused(LForm, E);

        raise;
      end;
    end;

    if not Result then
    begin
      CommandRefused(LForm, nil);
    end;
  finally
    Vcl.Base.Controls.FinishingInPlace := False;
    GFinishingEdit := False;
  end;

  if not Result then
  begin
    Exit;
  end;

  if LEntry then
  begin
    LForm.KeepFocusedEdit;
    Exit;
  end;

  { 값이 되며 글이 다듬어진 칸(1234 가 1234.00)도 치던 자리에서 이어 친다 }
  if Assigned(LField) and (LForm.ActiveControl = LField) then
  begin
    var LNowFrom, LNowTo: Cardinal;
    LNowFrom := 0;
    LNowTo := 0;
    LField.Perform(EM_GETSEL, WPARAM(@LNowFrom), LPARAM(@LNowTo));
    if (LNowFrom <> LFrom) or (LNowTo <> LTo) then
    begin
      LField.Perform(EM_SETSEL, LFrom, LTo);
    end;
  end;
end;

function GetParentForm(AControl: TWinControl; ATopForm: Boolean): TCustomForm;
begin
  var LForm := Vcl.WinForms.GetParentForm(AControl, ATopForm);
  Result := if LForm is TCustomForm then TCustomForm(LForm) else nil;
end;

function ValidParentForm(AControl: TWinControl; ATopForm: Boolean): TCustomForm;
begin
  Result := GetParentForm(AControl, ATopForm);
  if not Assigned(Result) then
    raise EInvalidOperation.CreateFmt('Control ''%s'' has no parent window', [AControl.Name]);
end;

function DialogOwner(AExclude: TCustomWinForm): TCustomWinForm;
begin
  if not DialogOwnerFollowsActiveHost then
  begin
    if Assigned(Screen.ActiveWinForm) and (Screen.ActiveWinForm <> AExclude) then
    begin
      Exit(Screen.ActiveWinForm);
    end;

    Exit(Application.MainForm);
  end;

  // 주의: 모달 위에서 연 물음은 그 모달이 주인이다 — 호스트 창을 주인으로 삼으면 모달 뒤로 숨어, 입력은 막혔는데
  //   물음이 안 보인다.
  var LActive := Screen.ActiveWinForm;
  if Assigned(LActive) and (LActive <> AExclude) and (fsModal in LActive.FormState) then
  begin
    Exit(LActive);
  end;

  // 활성 창이 없을 때(다른 프로그램이 앞에 있거나 무인 실행)도 떠 있는 모달이 주인이다.
  if not Assigned(LActive) then
  begin
    var LModal := InnermostModalForm;
    if (LModal is TCustomWinForm) and (LModal <> AExclude) then
    begin
      Exit(TCustomWinForm(LModal));
    end;
  end;

  Result := nil;
  if Assigned(ActiveHostWindow) then
  begin
    Result := ActiveHostWindow();
  end;

  if not Assigned(Result) or (Result = AExclude) then
  begin
    Result := Application.MainForm;
  end;
end;

type
  TDwmMargins = record
    LeftWidth, RightWidth, TopHeight, BottomHeight: Integer;
  end;

function DwmSetWindowAttribute(hwnd: HWND; dwAttribute: DWORD; pvAttribute: Pointer; cbAttribute: DWORD): HRESULT; stdcall; external 'dwmapi.dll';
function DwmExtendFrameIntoClientArea(AWnd: HWND; const AMargins: TDwmMargins): HRESULT; stdcall; external 'dwmapi.dll' name 'DwmExtendFrameIntoClientArea';

function RtlGetVersion(var AInfo: TOSVersionInfoW): LongInt; stdcall; external 'ntdll.dll';

var
  { -1 = 아직 모름. 프로세스가 사는 동안 바뀌지 않으므로 한 번만 묻는다. }
  GDwmBorderColorOk: Integer = -1;

/// <summary>DWM 이 <c>DWMWA_BORDER_COLOR</c> 로 창 테두리를 그려 주는가 — <b>Windows 11
///   (빌드 22000) 이상</b>에서만 참.</summary>
/// <remarks>
///   주의: <b>Windows 10 에서는 이 속성이 조용히 무시된다</b> — 오류도 나지 않는다. 그래서
///   「테두리색을 지정했으니 됐다」고 여기면 <b>Win10 에서는 테두리가 아예 없는 창</b>이
///   된다.
///   주의: <c>GetVersionEx</c>·<c>TOSVersion</c> 을 쓰지 않는 까닭: 그쪽은 <b>매니페스트에 선언한
///   호환성</b>에 따라 낮은 버전을 돌려주도록 OS 가 속인다. <c>RtlGetVersion</c> 은 속지 않는다.
/// </remarks>
function DwmBorderColorSupported: Boolean;
begin
  if GDwmBorderColorOk < 0 then
  begin
    var LInfo: TOSVersionInfoW;

    FillChar(LInfo, SizeOf(LInfo), 0);
    LInfo.dwOSVersionInfoSize := SizeOf(LInfo);

    GDwmBorderColorOk := 0;

    if RtlGetVersion(LInfo) = 0 then
    begin
      if LInfo.dwBuildNumber >= 22000 then
      begin
        GDwmBorderColorOk := 1;
      end;
    end;
  end;

  Result := GDwmBorderColorOk = 1;
end;

{$REGION 'ShakeForm'}
type
  { 창 하나의 흔들림 — 창이 주인이라 함께 해제되고, 엔진은 해제된 대상의 애니메이션을 스스로 지운다. }
  TFormShaker = class(TComponent)
  private
    FOffset: Integer;
    procedure MoveTo(AOffset: Integer);
  public
    procedure Shake;
  end;

procedure TFormShaker.MoveTo(AOffset: Integer);
begin
  { 주의: 처음 자리를 외우지 않고 <b>직전에 옮긴 만큼</b>을 되돌린다 — 흔들리는 중에 창을 끌어도 끈 자리에 선다. }
  if AOffset = FOffset then
    Exit;

  var LForm := TCustomWinForm(Owner);
  var LDelta := AOffset - FOffset;
  FOffset := AOffset;
  LForm.Left := LForm.Left + LDelta;
end;

procedure TFormShaker.Shake;
const
  CDurationMs = 400;
  CSwings = 3;
  CAmplitude = 10;   // 96DPI 논리 px
begin
  TAnimEngine.CancelFor(Self);
  MoveTo(0);

  var LSelf := Self;
  var LAmplitude := MulDiv(CAmplitude, TCustomWinForm(Owner).CurrentPPI, 96);
  TAnimEngine.Start(Self, CDurationMs, ekLinear,
    procedure(AProgress: Single)
    begin
      if AProgress >= 1 then
        LSelf.MoveTo(0)
      else
        LSelf.MoveTo(Round(LAmplitude * (1 - AProgress) * Sin(AProgress * 2 * Pi * CSwings)));
    end, nil, 0, False);
end;

procedure ShakeForm(AForm: TCustomWinForm);
begin
  if (AForm = nil) or not AForm.Visible or (AForm.WindowState <> wsNormal) or TAnimEngine.ReducedMotion then
    Exit;

  var LShaker: TFormShaker := nil;
  for var I := 0 to AForm.ComponentCount - 1 do
    if AForm.Components[I] is TFormShaker then
      LShaker := TFormShaker(AForm.Components[I]);
  if LShaker = nil then
    LShaker := TFormShaker.Create(AForm);
  LShaker.Shake;
end;
{$ENDREGION}

{$REGION 'TCustomForm'}
procedure TCustomForm.CreateControls;
begin
  { 기본은 아무 일도 하지 않는다 — 재정의한 폼만 여기에 화면을 짓는다 }
end;

procedure TCustomForm.AfterConstruction;
begin
  inherited;

  {
    주의: <b>여기가 유일하게 옳은 시점이다.</b> Delphi 는 <b>가장 바깥 생성자가 끝난 뒤</b>
     이것을 부른다 — 그래서 파생이 <c>CreateFor(AConfig)</c> 처럼 인자를 받아 필드를
     채운 <b>다음</b>에 화면이 지어진다. 생성자에서 가상 호출을 하면 그 필드가 아직 비어
     있고, <c>DoShow</c> 로 미루면 호출부가 <c>Show</c> 전에 컨트롤을 만질 수 없다.
    주의: <b>깃발로 한 번만</b> 보장한다. 예외로 생성이 끊기면 이 메서드 자체가 불리지 않으므로
     반쯤 지어진 화면이 남지 않는다.
  }
  { CreateNew 로 지은 폼의 CreateCommands 자리 — 파생 생성자(CreateFor)가 필드를 채운 뒤라야 한다.
    Create 경로는 .dfm 을 읽은 직후 이미 불렀다(깃발). }
  if not FCommandsCreated then
  begin
    FCommandsCreated := True;
    CreateCommands;
  end;

  if not FControlsCreated then
  begin
    FControlsCreated := True;
    CreateControls;
  end;

  { 델파이: MDI 자식은 만들어지면 곧 보인다(MDIAutoShow 를 끄면 Show 를 부를 때까지 기다린다).
    MDI 메인 폼이 없으면 그대로 둔다 — Show 가 제 창으로 띄운다. }
  if (FormStyle = fsMDIChild) and not FMdiDeferShow and not (csDesigning in ComponentState) and
     Assigned(MdiMainForm) then
  begin
    Show;
  end;

  FormBuilt;
end;

procedure TCustomForm.FormBuilt;
begin
  { 바탕 클래스의 AfterConstruction 도 부른다 — 그때는 CreateControls 가 아직이라, 위에서 다 지은 뒤에만 띄운다 }
  if FControlsCreated then
    inherited FormBuilt;
end;

function FormPrintArea(AScale: TPrintScale; AWidth, AHeight, APPI, APageWidth, APageHeight, APagePPIX, APagePPIY: Integer): TRect;
begin
  case AScale of
    poPrintToFit:
      begin
        Result := Rect(0, 0, APageWidth, MulDiv(AHeight, APageWidth, AWidth));
        if Result.Bottom > APageHeight then
          Result := Rect(0, 0, MulDiv(AWidth, APageHeight, AHeight), APageHeight);
      end;
    poProportional:
      Result := Rect(0, 0, MulDiv(AWidth, APagePPIX, APPI), MulDiv(AHeight, APagePPIY, APPI));
  else
    Result := Rect(0, 0, AWidth, AHeight);
  end;
end;

{ 앱이 Vcl.Printers 를 쓰지 않는다 — 프린터를 고른 적이 없으니 기본 프린터다 }
procedure PrintOnDefaultPrinter(const ATitle: string; const APage: TProc<HDC>);
begin
  var LName: array[0..511] of WideChar;
  var LLength: Cardinal := Length(LName);
  if not GetDefaultPrinterW(@LName[0], LLength) then
    RaiseLastOSError;
  var LDevice := CreateDCW(nil, @LName[0], nil, nil);
  if LDevice = 0 then
    RaiseLastOSError;
  try
    var LInfo := Default(TDocInfoW);
    LInfo.cbSize := SizeOf(LInfo);
    LInfo.lpszDocName := PWideChar(ATitle);
    if StartDocW(LDevice, @LInfo) <= 0 then
      RaiseLastOSError;
    try
      StartPage(LDevice);
      APage(LDevice);
      EndPage(LDevice);
      EndDoc(LDevice);
    except
      AbortDoc(LDevice);
      raise;
    end;
  finally
    DeleteDC(LDevice);
  end;
end;

function TCustomForm.GetFormImage: Vcl.Graphics.TBitmap;
begin
  HandleNeeded;
  Result := Vcl.Graphics.TBitmap.Create;
  try
    Result.PixelFormat := pf32bit;
    Result.SetSize(ClientWidth, ClientHeight);
    Result.Canvas.Brush.Color := Color;
    Result.Canvas.FillRect(Rect(0, 0, Result.Width, Result.Height));
    if (Result.Width > 0) and (Result.Height > 0) then
      PaintControlTo(Self, Result.Canvas.Handle, 0, 0);
  except
    Result.Free;
    raise;
  end;
end;

procedure TCustomForm.Print;
begin
  var LImage := GetFormImage;
  try
    if (LImage.Width = 0) or (LImage.Height = 0) then
      Exit;

    var LTitle := Caption;
    if LTitle = '' then
      LTitle := Application.Title;
    if LTitle = '' then
      LTitle := Name;

    var LPage: TProc<HDC> := procedure(ADevice: HDC)
      begin
        var LArea := FormPrintArea(PrintScale, LImage.Width, LImage.Height, USER_DEFAULT_SCREEN_DPI,
          GetDeviceCaps(ADevice, HORZRES), GetDeviceCaps(ADevice, VERTRES),
          GetDeviceCaps(ADevice, LOGPIXELSX), GetDeviceCaps(ADevice, LOGPIXELSY));
        var LInfo := Default(TBitmapInfo);
        LInfo.bmiHeader.biSize := SizeOf(LInfo.bmiHeader);
        LInfo.bmiHeader.biWidth := LImage.Width;
        LInfo.bmiHeader.biHeight := LImage.Height;
        LInfo.bmiHeader.biPlanes := 1;
        LInfo.bmiHeader.biBitCount := 32;
        SetStretchBltMode(ADevice, HALFTONE);
        { 비트맵은 아래에서 위로다 — 마지막 줄이 앞이다 }
        if StretchDIBits(ADevice, 0, 0, LArea.Width, LArea.Height, 0, 0, LImage.Width, LImage.Height,
          LImage.ScanLine[LImage.Height - 1], LInfo, DIB_RGB_COLORS, SRCCOPY) <= 0 then
          RaiseLastOSError;
      end;
    if Assigned(FormPrintHook) then
      FormPrintHook(LTitle, LPage)
    else
      PrintOnDefaultPrinter(LTitle, LPage);
  finally
    LImage.Free;
  end;
end;

constructor TCustomForm.Create(AOwner: TComponent);
begin
  inherited;
  // .dfm 을 읽은 뒤라 재정의가 컴포넌트를 만져도 된다. CreateNew 경로는 AfterConstruction 에서 부른다.
  FCommandsCreated := True;
  CreateCommands;
end;

function TCustomForm.GetValidator: TValidator;
begin
  if FValidator = nil then
  begin
    FValidator := TValidator.Create;
  end;

  Result := FValidator;
end;

function TCustomForm.FinishInputs: Boolean;
begin
  Result := FinishInputsIn(Self);
end;

function TCustomForm.ValidateInputs: Boolean;
begin
  Result := ValidateInputsIn(Self, Validator);
end;

procedure TCustomForm.DoValidate(var AError: string; var AFocus: TWinControl);
begin
  if Assigned(FOnValidate) then
  begin
    FOnValidate(Self, AError, AFocus);
  end;
end;

function TCustomForm.ValidatesOnAccept: Boolean;
begin
  Result := Assigned(FOnValidate);
end;

function TCustomForm.ValidateAccept: Boolean;
begin
  if not ValidateInputs then
  begin
    Exit(False);
  end;

  var LError := '';
  var LFocus: TWinControl := nil;
  DoValidate(LError, LFocus);
  if LError = '' then
  begin
    Exit(True);
  end;

  { 칸의 규칙과 같은 길로 보인다 — 오류 테두리·말풍선·포커스가 한 벌이고, 칸이 없으면 경고 상자다. }
  Validator.AddFront(LError, LFocus);
  Result := Validator.Execute(Self);
end;

function TCustomForm.ModalCloseQuery: Boolean;
begin
  { 주의: 받아들이는 결과로 끝날 때만 묻는다 — 취소·닫기(X)·Esc 는 검증에 걸려 창에 갇히면 안 된다.
    주의: 검증이 먼저다 — OnCloseQuery 는 「닫아도 되는가」를 묻는 자리라, 고칠 것이 남은 화면에서 물으면
    (저장할까요?) 답하고 나서 닫히지 않는다. }
  if AcceptsInput(ModalResult) and not FAllowsUnreadInput and not CheckInputsRead(Self) then
  begin
    Exit(False);
  end;

  if (ModalResult in [mrOk, mrYes]) and ValidatesOnAccept and not ValidateAccept then
  begin
    Exit(False);
  end;

  Result := inherited ModalCloseQuery;
end;

constructor TCustomForm.CreateNew(AOwner: TComponent; Dummy: Integer);
begin
  { 주의: 테마 옵저버 등록을 여기서 하지 않는다 — InitializeNewForm 에서 한다.
    Delphi 의 TCustomWinForm.Create 는 <b>CreateNew 를 호출하지 않고</b>
    InitializeNewForm 을 직접 부른다(Vcl.WinForms.pas). CreateNew 는 .dfm 없는 폼을
    코드로만 만들 때 쓰는 경로다. 그래서 여기에 등록을 두면 <b>.dfm 을 가진 모든 폼</b>
    (=사실상 전부)이 테마 변경 통지를 못 받는다. }
  inherited;

  { 주의: <b>여기서 DPI 를 맞춘다.</b> VCL 의 <c>TCustomWinForm.CreateNew</c> 는
    <c>ScaleForCurrentDPI</c> 를 <b>부르지 않는다</b> — 그것을 부르는 것은
    <c>CreateScaledNew</c> 뿐이다. 그래서 코드로 만든 폼은 <c>CurrentPPI</c> 가
    <b>96 에 머문다</b>.

    주의: 그런데 <b>글꼴은 96 이 아니다</b>. <c>Font.PixelsPerInch</c> 는
    화면 DPI(150%면 144)라, <c>MulDiv(AValue, CurrentPPI, 96)</c> 로 잡은 칸은
    <b>1배</b>인데 그 안에 그려지는 글자만 <b>1.5배</b>가 된다 — 글자가 칸을 넘치고
    목록은 아래쪽이 잘린다(150% 에서 6항목 중 3개만 보인다).

    주의: <c>.dfm</c> 을 가진 폼은 이 경로로 오지 않는다(스트리밍이 <c>PixelsPerInch</c>
    로 이미 맞춘다). 여기 두어도 그쪽에는 영향이 없다.

    주의: <b>창 크기도 함께 올라가게 <c>sfWidth</c>/<c>sfHeight</c> 를 뺀다.</b> 코드로 <c>Width</c>·
    <c>Height</c>·<c>Left</c> 를 한 번이라도 대입하면 VCL 이 이 플래그를 세우는데, 그 상태의
    <c>ScaleForPPIRect</c> 는 <b>.dfm 전용 필드 <c>FClientWidth</c>(코드 폼에서는 0)</b> 로 창 크기를
    계산하려다 <b>건너뛴다</b> — 자식만 커지고 창은 96 크기로 남아 오른쪽·아래가 잘린다.
    플래그를 빼면
    VCL 이 <b>지금의 <c>ClientWidth</c>/<c>ClientHeight</c></b> 를 올리는 분기로 간다. }
  ScalingFlags := ScalingFlags - [sfWidth, sfHeight];
  ScaleForCurrentDPI;

  { CreateCommands(가상)는 여기서 부르지 않는다 — 파생 생성자가 필드를 채우기 <앞>이다. AfterConstruction 이 부른다. }
end;

function TCustomForm.UIAAutomationId: string;
begin
  // 미지정이면 빈 문자열 — 프로바이더가 컴포넌트 Name 으로 폴백한다.
  Result := FAutomationId;
end;

/// <summary>
///   UIA 가 창의 루트 프로바이더를 요청하면 <see cref="TUIAFormProvider"/> 를 돌려준다.
///   그 프로바이더는 AutomationId 만 노출하고 나머지 속성·패턴은 OS 기본 창 프로바이더에
///   위임하므로, 캡션·ControlType(Window)·자식 트리는 그대로 유지된다.
/// </summary>
procedure TCustomForm.WMGetObject(var AMessage: TMessage);
begin
  // 소멸 중 가드·루트 판별·프로바이더 생성은 전부 TUIAHost 안에 있다.
  // 폼은 컨트롤 루트가 아니라 TUIAFormProvider 를 쓰므로 클래스를 명시한다.
  { 창 없는 컨트롤을 올린 폼(찾기·바꾸기 같은 대화상자)은 플랫폼의 UIA 트리(Vcl.Automation)가 먼저 답한다 — 이 폼의
    창에는 자식 창이 없어, OS 기본 프로바이더에 맡기면 창 하나만 보인다. }
  var LResult: NativeInt := 0;
  if Assigned(AutomationGetObject) and AutomationGetObject(Self, AMessage.WParam, AMessage.LParam, LResult) then
  begin
    AMessage.Result := LResult;
  end
  else
  if not FUIAHost.HandleGetObject(Self, AMessage, TUIAFormProvider) then
  begin
    inherited;
  end;
end;

destructor TCustomForm.Destroy;
begin
  FreeAndNil(FScrollContent);
  FreeAndNil(FFieldKeys);

  { MDI 자식: 틀이 먼저 간다 — 작업 영역이 다음 창을 활성으로 만든다 }
  if Assigned(FMdiFrame) then
  begin
    var LFrame := FMdiFrame;
    FMdiFrame := nil;
    LFrame.Free;
  end;

  { UIA 프로바이더 무효화 — 폼이 사라진 뒤 UIA 클라이언트가 죽은 폼을 통해 접근하는 것을 막는다.
    프로바이더 객체는 UIA 가 참조를 놓을 때 RC 로 해제된다(여기서 Free 하지 않는다).
    주의: TUIAHost.Release 가 UiaDisconnectProvider(SendMessage 컨텍스트 가드 포함)까지 부른다 —
    다른 유닛들과 같은 길이다. }
  FUIAHost.Release;

  { 링크 레지스트리에서 해제. 디자인 상태인지는 묻지 않는다 — 만든 뒤에 디자인 상태가 된 폼(폼 디자이너의 폼)은
    생성자에서 이미 등록되어 있어, 여기서 빼지 않으면 사라진 폼의 주소가 남는다 }
  TLinkManager.Unregister(Self);

  FreeAndNil(FDispatcher);

  { PositionKey 가 설정돼 있으면 닫힐 때 자동 저장 }
  if FPositionKey <> '' then
  try
    SaveWindowPosition;
  except
    // 창 닫힘 중 위치 저장 실패(레지스트리/설정 접근 오류 등)는 무시 — 닫기를 막지 않는다(비필수).
  end;
  UnregisterThemeObserver(Self);
  if FBgBrush <> 0 then
  begin
    DeleteObject(FBgBrush);
    FBgBrush := 0;
  end;

  if FBorderBrush <> 0 then
  begin
    DeleteObject(FBorderBrush);
    FBorderBrush := 0;
  end;

  { 작업 영역은 컴포넌트와 함께 뒤에 풀린다 — 그때까지 풀린 그림을 가리키지 않게 }
  if Assigned(FMdiClient) then
    FMdiClient.Background := nil;

  inherited;

  FreeAndNil(FMdiBackground);
  FreeAndNil(FCaptionButtons);
  FreeAndNil(FCommands);
  FreeAndNil(FValidator);
  FreeAndNil(FScopeSheet);
  FreeAndNil(FHorzScrollBar);
  FreeAndNil(FVertScrollBar);
end;

procedure TCustomForm.UpdateScrolling;
begin
  { MDI 메인 폼의 내용은 자식 창들의 작업 영역이고, 그것은 스스로 굴러간다 }
  var LScrolls := AutoScroll and FFormFileDone and (FormStyle <> fsMDIForm) and
    (ComponentState * [csDesigning, csDestroying] = []) and not FormDesignActive;

  if LScrolls and not Assigned(FScrollContent) then
  begin
    FScrollContent := TFormScrollContent.Create(Self, FPanelMain);
    FScrollContent.Start(GetHorzScrollBar, GetVertScrollBar);
  end
  else
  if not LScrolls then
  begin
    FreeAndNil(FScrollContent);
  end;
end;

procedure TCustomForm.SetAutoScroll(AValue: Boolean);
begin
  inherited;

  UpdateScrolling;
end;

procedure TCustomForm.FormFileApplied(ASizeFromFile: Boolean);
begin
  inherited;

  FFormFileDone := True;
  UpdateScrolling;
end;

procedure TCustomForm.DoCreate;
begin
  { CreateNew 로 지은 폼에는 읽을 폼 파일이 없다 — 여기서, OnCreate 보다 먼저 스크롤을 시작한다 }
  if not FFormFileDone then
  begin
    FFormFileDone := True;
    UpdateScrolling;
  end;

  inherited;
end;

function TCustomForm.DoMouseWheel(AShift: TShiftState; AWheelDelta: Integer; AMousePos: TPoint): Boolean;
begin
  Result := inherited DoMouseWheel(AShift, AWheelDelta, AMousePos);
  if not Result and Assigned(FScrollContent) then
  begin
    Result := FScrollContent.Wheel(AShift, AWheelDelta);
  end;
end;

procedure TCustomForm.MouseMove(AShift: TShiftState; AX, AY: Integer);
begin
  { 막대를 끄는 동안의 마우스는 폼의 것이 아니다 }
  if not Assigned(FScrollContent) or not FScrollContent.DragMove(AShift, AX, AY) then
  begin
    inherited;
  end;
end;

procedure TCustomForm.MouseUp(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer);
begin
  if not Assigned(FScrollContent) or not FScrollContent.DragEnd(AButton, AShift, AX, AY) then
  begin
    inherited;
  end;
end;

procedure TCustomForm.ScrollInView(AControl: Vcl.Base.Controls.TControl);
begin
  if Assigned(FScrollContent) then
  begin
    FScrollContent.ScrollInView(AControl);
  end;
end;

function TCustomForm.GetHorzScrollBar: TControlScrollBar;
begin
  if not Assigned(FHorzScrollBar) then
  begin
    FHorzScrollBar := TControlScrollBar.Create(nil, False);
  end;

  Result := FHorzScrollBar;
end;

function TCustomForm.GetVertScrollBar: TControlScrollBar;
begin
  if not Assigned(FVertScrollBar) then
  begin
    FVertScrollBar := TControlScrollBar.Create(nil, True);
  end;

  Result := FVertScrollBar;
end;

procedure TCustomForm.SetHorzScrollBar(AValue: TControlScrollBar);
begin
  GetHorzScrollBar.Assign(AValue);
end;

procedure TCustomForm.SetVertScrollBar(AValue: TControlScrollBar);
begin
  GetVertScrollBar.Assign(AValue);
end;

function TCustomForm.AddControl<T>(const AName, AText: string;
  AX, AY, AW, AH: Integer): T;
begin
  var LCtl := TControlClass(GetTypeData(TypeInfo(T))^.ClassType).Create(Self);
  Result := T(LCtl);

  if AName <> '' then
  begin
    { 이름 충돌은 화면에 붙기 전에 드러나는 편이 낫다 — Parent 보다 먼저 건다. }
    LCtl.Name := AName;
  end;

  LCtl.Parent := Self;   { 주의: Parent 를 가장 먼저 — 핸들이 필요한 호출이 그 뒤에 온다 }
  LCtl.SetBounds(Sc(AX), Sc(AY), Sc(AW), Sc(AH));

  ApplyDisplayText(LCtl, AText);
end;

function TCustomForm.AddControl<T>(const AName, AText: string;
  AAlign: TAlign): T;
begin
  var LCtl := TControlClass(GetTypeData(TypeInfo(T))^.ClassType).Create(Self);
  Result := T(LCtl);

  if AName <> '' then
  begin
    LCtl.Name := AName;
  end;

  LCtl.Parent := Self;
  LCtl.Align := AAlign;

  ApplyDisplayText(LCtl, AText);
end;

function TCustomForm.Sc(AValue: Integer): Integer;
begin
  Result := ScaleToPPI(AValue, FCurrentPPI);
end;

function TCustomForm.Sc(AValue: Single): Single;
begin
  Result := ScaleToPPI(AValue, FCurrentPPI);
end;

function TCustomForm.ScopeDensity: TDensity;
begin
  Result := FDensity;
end;

procedure TCustomForm.SetFocus;
begin
  { VCL 은 숨김·비활성 폼에 SetFocus 하면 EInvalidOperation 을 던진다.
    포커스는 편의 동작이라 실패가 예외일 이유가 없다 — 못 주면 안 준다.
    (디자이너 폼은 Visible 이 False 여도 핸들이 있어 VCL 도 예외로 두지 않는다.) }
  if not (Visible and Enabled) and
     not ((csDesigning in ComponentState) and HandleAllocated) then
  begin
    Exit;
  end;

  inherited SetFocus;
end;

procedure TCustomForm.SetDensity(const AValue: TDensity);
begin
  if FDensity = AValue then
  begin
    Exit;
  end;

  FDensity := AValue;
  UpdateDensity;
  Invalidate;
end;

procedure TCustomForm.UpdateDensity;
begin
  if csDestroying in ComponentState then
  begin
    Exit;
  end;

  var LExplicit := False;
  ResolveDensity(Self, LExplicit);

  { 주의: 아무도 지정하지 않았으면 아무것도 하지 않는다. 기존 폼 무회귀의 핵심. }
  if not LExplicit then
  begin
    Exit;
  end;

  { 자식에게 전파 — 자신이 cdDefault 인 자식만 갱신한다. 자기 밀도를 명시한
    자식은 부모가 바뀌어도 그대로 둔다.
    주의: 자식의 Density 를 대입하지 않고 UpdateDensity 를 부른다. 대입하면 자식이
    '스스로 지정한' 상태가 되어 나중에 폼 밀도를 바꿔도 따라오지 않는다.
    주의: 손자 이하까지 닿아야 하므로 PropagateDensity 를 이어서 부른다(F1) — 폼은
    TCustomControl 이 아니라 이 루프 자체를 재귀할 수 없어, 직계 자식부터는
    TCustomControl.PropagateDensity 에 위임한다. }
  for var I := 0 to ControlCount - 1 do
  begin
    if Controls[I] is TCustomControl then
    begin
      var LChild := TCustomControl(Controls[I]);
      if LChild.Density = cdDefault then
      begin
        LChild.UpdateDensity;
        LChild.PropagateDensity;
      end;
    end;
  end;
end;

procedure TCustomForm.LoadWindowPosition;

  { 저장된 자리의 <b>캡션</b>이 지금 모니터 배치에서 잡히는지 확인한다. 아니면 가장 가까운 모니터 안으로 —
    그 모니터가 빠졌으면 가운데로. 주의: 1px 만 걸쳐도 「있다」고 보면 캡션이 화면 밖인 창이 그대로 뜬다. }
  procedure ClampToMonitor(var ALeft, ATop: Integer; AWidth, AHeight: Integer);
  begin
    var LRect := Bounds(ALeft, ATop, AWidth, AHeight);
    FitRectToScreen(LRect, GetSystemMetrics(SM_CYCAPTION), ONSCREEN_MIN_GRAB_96);
    ALeft := LRect.Left;
    ATop := LRect.Top;
  end;

  { 설계한 크기가 이 모니터의 작업 영역보다 크면 줄인다 — 가운데로 놓을 때 캡션이 화면 위로 나간다. }
  procedure ShrinkToWorkArea;
  begin
    var LWindow: TRect;
    GetWindowRect(FHandle, LWindow);
    var LArea := Screen.MonitorFromWindow(FHandle).WorkareaRect;
    if (LWindow.Width <= LArea.Width) and (LWindow.Height <= LArea.Height) or Application.Unattended then
    begin
      Exit;
    end;

    var LWidth := Min(LWindow.Width, LArea.Width);
    var LHeight := Min(LWindow.Height, LArea.Height);
    SetWindowPos(FHandle, 0, EnsureRange(LWindow.Left, LArea.Left, LArea.Right - LWidth),
      EnsureRange(LWindow.Top, LArea.Top, LArea.Bottom - LHeight), LWidth, LHeight, SWP_NOZORDER or SWP_NOACTIVATE);
  end;

var
  LState: TWindowState;
  LL, LT, LW, LH: Integer;
begin
  if FPositionKey = '' then
  begin
    Exit;
  end;

  { 창 자리는 설정 파일이 아니라 창 상태(TAppInfo.Paths.Data\state.json, TForm.RememberState 와 같은 곳)에 둔다. }
  if not ReadWindowState(TAppInfo.Paths, FPositionKey, LState) then
  begin
    { 저장된 것이 없다 — 폼 파일의 크기와 StartPosition 대로 연다. 크기를 한 번도 정하지 않은 폼(코드로만 지은 창)은
      TForm 의 처음 크기라 업무 창으로는 작다. }
    if (Width = 640) and (Height = 420) then
    begin
      SetBounds(Left, Top, 1200, 800);
    end;

    if not Assigned(Parent) then
    begin
      { 창을 만들면 시스템 캡션 높이가 더해진다 — 이 폼은 캡션을 안쪽에 그리므로 정한 크기로 되돌린다. }
      var LFormWidth := Width;
      var LFormHeight := Height;
      HandleNeeded;
      SetBounds(Left, Top, LFormWidth, LFormHeight);
      ShrinkToWorkArea;
    end;

    Exit;
  end;

  LL := LState.Left;
  LT := LState.Top;
  LW := LState.Width;
  LH := LState.Height;
  if LW < 200 then
  begin
    LW := 200;
  end;

  if LH < 150 then
  begin
    LH := 150;
  end;

  ClampToMonitor(LL, LT, LW, LH);
  Position := poDesigned;
  if Assigned(Parent) then
    Exit;

  { 주의: 저장한 폭·높이는 <b>창 전체</b>의 픽셀이고 폼의 Width·Height 는 배율 없는 클라이언트 크기다. 그대로 넣으면 여닫을
    때마다 창이 테두리·캡션만큼 커진다 — 창에 바로 준다. 먼저 옮겨야 배율이 그 모니터의 것이 된다. }
  HandleNeeded;
  SetWindowPos(FHandle, 0, LL, LT, 0, 0, SWP_NOSIZE or SWP_NOZORDER or SWP_NOACTIVATE);
  var LDpi := Integer(GetDpiForWindow(FHandle));
  if (LState.Dpi > 0) and (LDpi > 0) and (LDpi <> LState.Dpi) then
  begin
    LW := MulDiv(LW, LDpi, LState.Dpi);
    LH := MulDiv(LH, LDpi, LState.Dpi);
  end;
  SetWindowPos(FHandle, 0, LL, LT, LW, LH, SWP_NOZORDER or SWP_NOACTIVATE);
  if LState.Maximized then
    WindowState := wsMaximized;
end;

procedure TCustomForm.SaveWindowPosition;
var
  LPlacement: TWindowPlacement;
  LNormalLeft, LNormalTop, LNormalWidth, LNormalHeight: Integer;
begin
  if FPositionKey = '' then
  begin
    Exit;
  end;

  if WindowState = wsMinimized then
  begin
    Exit;
  end;

  LNormalLeft := Left;
  LNormalTop := Top;
  LNormalWidth := Width;
  LNormalHeight := Height;
  if HandleAllocated then
  begin
    LPlacement.length := SizeOf(TWindowPlacement);
    if GetWindowPlacement(Handle, @LPlacement) then
    begin
      { 주의: rcNormalPosition 은 작업 영역 좌표다(도구 창 제외) — 화면 좌표로 바꿔 둬야 읽을 때 Left·Top 에 그대로
        넣을 수 있다(WorkspaceToScreen 참조). }
      if (GetWindowLong(Handle, GWL_EXSTYLE) and WS_EX_TOOLWINDOW) = 0 then
      begin
        var LMonInfo: TMonitorInfo;
        LMonInfo.cbSize := SizeOf(LMonInfo);
        if GetMonitorInfo(MonitorFromWindow(Handle, MONITOR_DEFAULTTONEAREST), @LMonInfo) then
        begin
          LPlacement.rcNormalPosition := WorkspaceToScreen(LPlacement.rcNormalPosition, LMonInfo.rcWork,
            LMonInfo.rcMonitor);
        end;
      end;

      LNormalLeft := LPlacement.rcNormalPosition.Left;
      LNormalTop := LPlacement.rcNormalPosition.Top;
      LNormalWidth := LPlacement.rcNormalPosition.Right - LPlacement.rcNormalPosition.Left;
      LNormalHeight := LPlacement.rcNormalPosition.Bottom - LPlacement.rcNormalPosition.Top;
    end;
  end;

  var LState := Default(TWindowState);
  LState.Left := LNormalLeft;
  LState.Top := LNormalTop;
  LState.Width := LNormalWidth;
  LState.Height := LNormalHeight;
  LState.Dpi := if HandleAllocated then Integer(GetDpiForWindow(Handle)) else 96;
  LState.Maximized := WindowState = wsMaximized;
  WriteWindowState(TAppInfo.Paths, FPositionKey, LState);
end;

procedure TCustomForm.InitializeNewForm;
begin
  inherited;

  { 테마 변경 옵저버 등록 — <b>양쪽 생성 경로가 모두 지나는 유일한 지점</b>이다.
    (Create → InitializeNewForm, CreateNew → inherited → InitializeNewForm) }
  RegisterThemeObserver(Self);

  { 폼 파일을 읽기 전에 있어야 한다. 두 생성 경로가 모두 여기를 지난다 }
  FCommands := TCommandManager.Create(Self);

  FPrintScale := poProportional;
  GiveFont(SLang('system.font'), 9);
  Position := poDesigned;
  { 켜야 스크롤한다. 막대는 스스로 그린다 — 시스템 스크롤바의 번쩍임이 없다(CreateParams 의 WS_SCROLL 제거와 함께). }
  AutoScroll := False;
  FCaptionBarHeight := CAPTION_BAR_H_DEFAULT;
  FMdiOptions := [mdoIconsFollowResize];
  FZoomPercent := 100;

  { 첫 페인트 전에 폼 배경을 현재 테마 색으로 미리 지정 — 흰색 플래시 방지.
    ApplyFormTheme 은 Handle 생성 이후에야 호출된다. }
  DoubleBuffered := True;
  FEdgeColor := Theme('window.border');

  { 설정 팝업 섹션 기본값 — 모두 표시 }
  FCaptionSettingsSections := [cssThemes, cssLanguages, cssSettings];

  { 커스텀 버튼 컬렉션 — frameless BuildFramelessUI 또는 OS NC 렌더가 주입/렌더 }
  if FCaptionButtons = nil then
  begin
    FCaptionButtons := TCaptionButtonItems.Create(Self);
  end;

  { 링크 통신 초기화 — 명령 디스패처/요청·응답 백 + 전역 레지스트리 등록 }
  FDispatcher := TLinkDispatcher.Create;
  FErrorCode := 0;
  FRequest := TValueObject.Create;
  FResponse := TValueObject.Create;

  if not (csDesigning in ComponentState) then
    TLinkManager.Register(Self);
end;

procedure TCustomForm.AddCommand(const ACommand: string; const AProc: TLinkProc);
begin
  FDispatcher.Add(ACommand, AProc);
end;

procedure TCustomForm.DispatchCaptionButton(AItem: TCaptionButtonItem);
begin
  if AItem = nil then
  begin
    Exit;
  end;

  // DropdownMenu 가 연결되면 Action 무관하게 자동으로 드롭다운으로 동작한다.
  if Assigned(AItem.DropdownMenu) then
  begin
    var LPt: TPoint;

    if not TryCaptionButtonScreenPos(AItem, LPt) then
    begin
      Exit;
    end;

    AItem.DropdownMenu.Popup(LPt.X, LPt.Y);
    Exit;
  end;

  case AItem.Action of
    caCustom:
      begin
        AItem.InvokeClick;
      end;

    caSettings:
      begin
        var LPt: TPoint;

        if not TryCaptionButtonScreenPos(AItem, LPt) then
        begin
          Exit;
        end;

        { 절마다 CaptionSettingsSections 를 따른다. cssLanguages 를 빼는 것은 언어를 다시 시작해야
          반영하는 앱에서 그 자리 즉시 전환 행이 흐름과 어긋나지 않게 할 때다.
          cssSettings 는 액션 캡션 표시 여부에 영향.

          주의: <b>핸들러가 없으면 그 줄을 내지 않는다</b>. 이 줄이 하는 일은
          FOnCaptionSettings 를 부르는 것 하나뿐이라, 앱이 그것을 걸지 않았으면 눌러도
          <b>아무 일도 일어나지 않는다</b> — 그런데 화면에는 멀쩡한 명령으로 보인다.
          기본값이 [cssThemes, cssLanguages, cssSettings] 라, 거르지 않으면 캡션에 설정 버튼을 다는
          모든 앱이 자동으로 이 죽은 줄을 얻는다. }
        var LActionCaption := '';
        if (cssSettings in FCaptionSettingsSections) and Assigned(FOnCaptionSettings) then
        begin
          LActionCaption := SLangDef('settings.title', '환경설정') + '...';
        end;

        var LActionClicked: Boolean;
        TThemeSelector.Execute(LPt.X, LPt.Y, LActionClicked, LActionCaption, FCaptionThemeNames,
          cssLanguages in FCaptionSettingsSections, FOnCaptionLanguage, FCaptionLanguage,
          cssThemes in FCaptionSettingsSections);

        if LActionClicked and Assigned(FOnCaptionSettings) then
        begin
          FOnCaptionSettings(Self);
        end;
      end;

    caStayOnTop:
      begin
        if FormStyle = fsStayOnTop then
        begin
          FormStyle := fsNormal;
        end
        else
        begin
          FormStyle := fsStayOnTop;
        end;

        AItem.FPressed := FormStyle = fsStayOnTop;
        InvalidateCaptionBar;
      end;
  end;
end;

function TCustomForm.TryCaptionButtonScreenPos(AItem: TCaptionButtonItem; out APos: TPoint): Boolean;
begin
  { 기본: 캡션 버튼 미지원(파생이 override). }
  APos := Point(0, 0);
  Result := False;
end;

procedure TCustomForm.InvalidateCaptionBar;
begin
  { 기본: no-op(파생이 override). }
end;

procedure TCustomForm.SetCaptionBarHeight(AValue: Integer);
begin
  FCaptionBarHeight := Max(0, AValue);
end;

procedure TCustomForm.SetCaptionStyleClass(const AValue: string);
begin
  { 기본: no-op(파생이 override). }
end;

procedure TCustomForm.LinkExecute(const ALink: ILink);
begin
  FDispatcher.Execute(ALink);
end;

function TCustomForm.GetGroupName: string;
begin
  Result := FGroupName;
end;

function TCustomForm.VoiceDescribe: string;
const
  { 주의: 소리로 들을 수 있는 한계다. 화면에 스무 줄이 보여도 그것을 다 읽으면 사람은
    앞부분을 잊는다 — 몇 개만 읽고 「외 N개」로 맺는 편이 실제로 전달된다. }
  VOICE_MAX_ITEMS = 5;

  { 목록·표·트리에서 <b>지금 눈에 보이는</b> 항목만 모은다. }
  function VisibleItems(const AAcc: IAccessibleControl; ACtl: TControl): string;
  begin
    Result := '';

    { 컨트롤의 화면 사각형 — 항목 Bounds 가 스크린 좌표라 같은 자로 잰다. }
    var LOrigin := ACtl.ClientToScreen(Point(0, 0));
    var LArea := TRect.Create(LOrigin.X, LOrigin.Y,
      LOrigin.X + ACtl.Width, LOrigin.Y + ACtl.Height);

    var LShown := 0;
    var LTotal := 0;

    for var LEl in AAcc.UIAElements do
    begin
      if UIARoleIsDecorative(LEl.Role) or (LEl.Name = '') then
      begin
        Continue;
      end;

      { 주의: <b>보이는 것만</b> 센다. UIAElements 는 항목이 적으면 전부 내놓는데(접근성 쪽에는
        그것이 옳다 — 스크롤 밖 항목도 골라야 하므로), 소리로는 <b>지금 화면에 있는 것</b>만
        말해야 사람이 눈으로 대조할 수 있다. 위치를 못 내는 항목(닫힌 콤보 등)은 뺀다. }
      if LEl.Bounds.IsEmpty or not LArea.IntersectsWith(LEl.Bounds) then
      begin
        Continue;
      end;

      Inc(LTotal);
      if LShown >= VOICE_MAX_ITEMS then
      begin
        Continue;
      end;

      if Result <> '' then
      begin
        Result := Result + ', ';
      end;

      Result := Result + LEl.Name;
      Inc(LShown);
    end;

    if LTotal > LShown then
    begin
      Result := Result + SRes(@SFormAccMoreItemsFormat, [LTotal - LShown]);
    end;
  end;

  { 자식을 훑어 「이름: 값」을 모은다. 컨테이너 안쪽까지 내려간다. }
  procedure Walk(AParent: TWinControl; ABuilder: TStringBuilder);
  var
    LAcc: IAccessibleControl;
  begin
    for var I := 0 to AParent.ControlCount - 1 do
    begin
      var LChild := AParent.Controls[I];

      if LChild is TWinControl then
      begin
        Walk(TWinControl(LChild), ABuilder);
      end;

      if not (LChild is TCustomControl) then
      begin
        Continue;
      end;

      var LCtl := TCustomControl(LChild);
      if not LCtl.Visible then
      begin
        Continue;
      end;

      { 주의: 목록·표·트리는 <b>내용이 곧 화면</b>이다 — 이름만 읽으면 무엇이 들어 있는지
        전해지지 않는다. AgentField 를 지정하지 않았어도 읽는다(지정했으면 아래에서
        「고른 값」으로 읽으므로 그쪽이 우선이다).

        주의: <b>격자(urDataGrid)는 일부러 뺐다.</b> 그쪽 UIAElements 는 <b>셀</b> 단위라
        하나씩 읽으면 「홍길동, 30, 서울, 김철수, 25, 부산…」처럼 <b>어느 값이 어느 열인지
        알 수 없는 나열</b>이 된다. 격자를 소리로 읽으려면 행을 「이름 홍길동, 나이 30」
        처럼 <b>열 이름과 짝지어 조립</b>해야 하고, 그것은 이 자리가 아니라 격자가 할 일이다. }
      if (LCtl.AgentField = '') and Supports(LCtl, IAccessibleControl, LAcc) and
         (LAcc.UIARole in [urList, urTable, urTree]) then
      begin
        var LItems := VisibleItems(LAcc, LCtl);
        if LItems <> '' then
        begin
          var LTitle := LAcc.UIAName;
          if LTitle = '' then
          begin
            LTitle := LCtl.Name;
          end;

          ABuilder.Append(LTitle).Append(': ').Append(LItems).Append('. ');
        end;

        Continue;
      end;

      { 주의: AgentField 가 있는 칸만 읽는다 — 화면의 모든 컨트롤을 읽으면 단추·구분선까지
        나열되어 <b>소리로는 아무것도 전해지지 않는다</b>. }
      if LCtl.AgentField = '' then
      begin
        Continue;
      end;

      var LValue := '';
      if Supports(LCtl, IAccessibleControl, LAcc) then
      begin
        { 주의: UIAValue 를 직접 읽으면 안 된다 — 값(Value) 패턴은 글상자 계열만 쓴다.
          체크상자·목록·라디오는 그것이 <b>언제나 빈 문자열</b>이라 「흡연: 비어 있음」
          으로 읽힌다. 갈래에 맞게 읽는 것은 UIAReadValue 가 안다. }
        LValue := UIAReadValue(LAcc);
      end;

      { 참·거짓은 그대로 읽으면 「true」가 된다 — 소리로 들을 말로 바꾼다. }
      if SameText(LValue, 'true') then
      begin
        LValue := SRes(@SCommonYes);
      end
      else
      if SameText(LValue, 'false') then
      begin
        LValue := SRes(@SFormAccValueNo);
      end;

      if LValue = '' then
      begin
        LValue := SRes(@SFormAccValueEmpty);
      end;

      ABuilder.Append(LCtl.AgentField).Append(': ').Append(LValue).Append('. ');
    end;
  end;

begin
  var LBuilder := TStringBuilder.Create;
  try
    if Caption <> '' then
    begin
      LBuilder.Append(Caption).Append('. ');
    end;

    Walk(Self, LBuilder);
    Result := LBuilder.ToString.Trim;
  finally
    LBuilder.Free;
  end;
end;

function TCustomForm.VoiceApply(const AText: string): Boolean;
var
  LTarget: IVoiceTarget;
begin
  Result := False;

  { 주의: 이름이 아니라 <b>인터페이스로</b> 찾는다. TFormAgent 는 FBAgent 에 있고 이 유닛은
    FBControls 다 — 이름으로 알면 컨트롤을 쓰는 모든 앱이 AI 를 끌고 다니게 된다.

    주의: <b>TFormAgent 는 여기 걸리지 않는다</b>. 이 자리가 받는 것은
    <b>받아쓴 글</b>이고 그쪽이 받는 것은 <b>JSON</b> 이다 — 글을 JSON 으로 바꾸는 것은
    AI 의 일이라 FBAgent 가 하지 않는다(그 계층은 AI 를 모른다).
    폼 채우기 연동인지는 <c>TFormAgent.Find(폼)</c> 으로 판정한다.
    여기서 False 가 나오는 것은 「이 화면은 받아쓴 글을 그대로 다룰 수 없다」는 뜻이고,
    그것이 정직한 답이다 — 부르는 쪽이 사용자에게 되물을 수 있다. }
  for var I := 0 to ComponentCount - 1 do
  begin
    if not Supports(Components[I], IVoiceTarget, LTarget) then
    begin
      Continue;
    end;

    { 자기 자신은 건너뛴다 — 폼도 이 인터페이스를 구현하므로 그냥 두면 무한재귀다. }
    if Components[I] = Self then
    begin
      Continue;
    end;

    if LTarget.VoiceApply(AText) then
    begin
      Exit(True);
    end;
  end;
end;

function TCustomForm.GetLinkName: string;
begin
  { 지정하지 않았으면 클래스 이름에서 'T' 를 뗀 것. 주의: 같은 폼을 여러 벌 띄우면 이름이
    겹치는데, 레지스트리가 이름 하나에 여럿을 담으므로 브로드캐스트는 전부에게 간다.
    <b>특정 창 하나</b>를 Send 로 지목하려면 LinkName 을 창마다 다르게 준다. }
  if FLinkName <> '' then
  begin
    Exit(FLinkName);
  end;

  Result := ClassName.Substring(1);
end;

procedure TCustomForm.SetLinkName(const AValue: string);
begin
  if FLinkName = AValue then
  begin
    Exit;
  end;

  { 주의: <b>옛 이름으로 등록을 먼저 뺀다.</b> 이름을 바꾼 뒤에 빼면 레지스트리가 새 키를 찾아
    엉뚱한 곳을 뒤지고, 옛 키에는 죽은 참조가 남는다. }
  TLinkManager.Unregister(Self);

  FLinkName := AValue;

  { 디자인 중인 폼은 등록하지 않는다(생성자와 같다) }
  if not (csDesigning in ComponentState) then
  begin
    TLinkManager.Register(Self);
  end;
end;

procedure TCustomForm.SetZoomPercent(AValue: Integer);
begin
  { 극단값은 레이아웃이 무너지므로 제한한다. }
  if AValue < 25 then
  begin
    AValue := 25;
  end;

  if AValue > 400 then
  begin
    AValue := 400;
  end;

  if FZoomPercent = AValue then
  begin
    Exit;
  end;

  var LOld := FZoomPercent;
  FZoomPercent := AValue;

  if not HandleAllocated then
  begin
    Exit;   // 핸들 생성 전이면 값만 보관 — 생성 후 첫 스케일은 VCL 이 처리한다
  end;

  { ScaleBy 가 자식 전체에 ChangeScale 을 전파한다. 정수비(신/구)로 넘겨야
    반복 호출에서 오차가 누적되지 않는다. }
  DisableAlign;
  try
    ScaleBy(AValue, LOld);
  finally
    EnableAlign;
  end;

  Invalidate;
end;

procedure TCustomForm.SetGroupName(const AValue: string);
begin
  FGroupName := AValue;
end;

function TCustomForm.ResolvedStyle(AState: TControlStyleState): TResolvedStyle;
begin
  // 디자인 시점이면 전역 디자인 스타일시트를 1회 로드(디자이너 WYSIWYG).
  // 런타임에는 호출되지 않아 회귀가 없다.
  if csDesigning in ComponentState then
  begin
    TStyleManager.Instance.EnsureDesignLoaded;
  end;

  // 폼 자신의 box 도 폼-로컬 시트를 전역 위에 캐스케이드(is-a — 서브 다이얼로그에도 적용)
  Result := TStyleManager.Instance.Resolve(ClassType, FStyleClass, AState,
    FScopeSheet, FScopeStyleGen);
end;

function TCustomForm.ResolvedPartStyle(const APart: string; AState: TControlStyleState): TResolvedStyle;
begin
  // 디자인 시점 1회 로드 — ResolvedStyle 과 동일 이유(위 참조).
  if csDesigning in ComponentState then
  begin
    TStyleManager.Instance.EnsureDesignLoaded;
  end;

  Result := TStyleManager.Instance.Resolve(ClassType, FStyleClass, AState,
    FScopeSheet, FScopeStyleGen, APart);
end;

function TCustomForm.ScopeStyleGen: Integer;
begin
  Result := FScopeStyleGen;
end;

function TCustomForm.ScopeStyleSheet: TStyleSheet;
begin
  Result := FScopeSheet;
end;

procedure TCustomForm.LoadStyleSheet(const APath: string);
begin
  if not TFile.Exists(APath) then
  begin
    Exit;
  end;

  SetStyleSheet(TFile.ReadAllText(APath));
end;

procedure TCustomForm.SetStyleSheet(const AValue: string);
begin
  if FStyleSheetText = AValue then
  begin
    Exit;
  end;

  FStyleSheetText := AValue;

  { 폼-로컬 시트 교체 — 빈 문자열이면 시트 해제 }
  if AValue = '' then
  begin
    FreeAndNil(FScopeSheet);
  end
  else
  begin
    if FScopeSheet = nil then
    begin
      FScopeSheet := TStyleSheet.Create;
    end;

    FScopeSheet.Parse(AValue);
  end;

  { 세대 증가 → Resolve 캐시 키 분리. 전역 시퀀스에서 받아 폼 간 충돌도 방지 }
  FScopeStyleGen := NextScopeStyleGen;

  { 소멸 중에는 재적용/재그리기 생략 — 디자인 시점(핸들 미생성)에도 안전하게 }
  if csDestroying in ComponentState then
  begin
    Exit;
  end;

  { 폼 + 자식 컨트롤 재적용/재그리기 }
  InvalidateCaptionBar;

  if FPanelMain <> nil then
  begin
    ApplyFormTheme;
  end;

  Invalidate;
end;

procedure TCustomForm.SetStyleClass(const AValue: string);
begin
  if FStyleClass = AValue then
  begin
    Exit;
  end;

  FStyleClass := AValue;

  { 캐션바로 전파 → TCaptionBar.<class> 셀렉터로 캐션 제어 }
  SetCaptionStyleClass(AValue);

  { 콘텐츠 패널이 준비된 뒤에만 테마 재적용 — 빌드 전이면 ApplyFormTheme 에서 스킵 }
  if FPanelMain <> nil then
  begin
    ApplyFormTheme;
  end;
end;

function TCustomForm.ShowModalWithParams(const ARequest: System.Value.IValue): Integer;
begin
  if ARequest <> nil then
    FRequest := ARequest;

  Result := ShowModal;
end;

function TCustomForm.UsesNativeFrame: Boolean;
begin
  Result := False;
end;

{ DWM glass 를 클라이언트로 확장하지 않는다 — 확장하면 클라이언트 상단에 캡션 높이의 glass 띠가 비친다. 그림자는
  WS_THICKFRAME 의 DWM 표준 그림자가 준다 }
procedure TCustomForm.ResetGlassMargins;
var
  LMargins: TDwmMargins;
begin
  LMargins.LeftWidth := 0;
  LMargins.RightWidth := 0;
  LMargins.TopHeight := 0;
  LMargins.BottomHeight := 0;
  DwmExtendFrameIntoClientArea(Handle, LMargins);
end;

procedure TCustomForm.WMNCActivate(var AMessage: TWMNCActivate);
begin
  { 소유 팝업/메뉴가 포그라운드를 가져가면 Windows 가 캡션을 흐리게 그려 메뉴 여닫이마다 깜빡인다 — 팝업이 사는 동안
    active 를 유지한다(형제 TFramelessForm 과 같은 가드) }
  if UsesNativeFrame and not AMessage.Active and (HasActivePopup or HasActivePopupControl or HasActiveModalDialog) then
  begin
    AMessage.Active := True;
    AMessage.Result := DefWindowProc(Handle, WM_NCACTIVATE, 1, 0);
    Exit;
  end;

  inherited;
end;

procedure TCustomForm.WMNCCalcSize(var AMessage: TWMNCCalcSize);
begin
  { 제 제목 줄이 있는 창(bsDialog — EnsureDialogTitleBar)은 위쪽이 클라이언트다. OS 캡션까지 예약하면 두 겹이 된다 }
  if UsesNativeFrame and not Assigned(TitleBar) and AMessage.CalcValidRects then
  begin
    { OS 표준 NC 계산. 일반·최대화 모두 더 예약하지 않는다 — DefWindowProc 가 이미 프레임 + 캡션을 잡는다 }
    DefWindowProc(Handle, WM_NCCALCSIZE, WPARAM(AMessage.CalcValidRects), LPARAM(AMessage.CalcSize_Params));
    AMessage.Result := 0;
  end
  else
    inherited;
end;

procedure TCustomForm.WMDpiChanged(var AMessage: TWMDpi);
begin
  { VCL 가 FCurrentPPI 갱신 + 자식 스케일링 처리 }
  inherited;

  if not UsesNativeFrame or not HandleAllocated then
    Exit;

  { 프레임을 다시 짓는 동안 리셋된다; 캡션 높이도 새 DPI 로 다시 잡는다 }
  ResetGlassMargins;
  SetWindowPos(Handle, 0, 0, 0, 0, 0, SWP_FRAMECHANGED or SWP_NOMOVE or SWP_NOSIZE or SWP_NOZORDER or SWP_NOACTIVATE);
end;

procedure TCustomForm.CreateParams(var Params: TCreateParams);
begin
  inherited;
  { 리사이즈 시 자식 영역을 부모가 다시 칠하지 않도록 — 흰색 깜빡임 방지.
    자식 컨트롤이 자기 영역을 책임지고 그리므로 부모(폼)는 가려진 영역 스킵. }
  { 시스템 스크롤바 차단 — AutoScroll 도 막대를 스스로 그린다. WS_HSCROLL/WS_VSCROLL 을 제거해
    리사이즈 중 Realign 이 토글하는 두꺼운 시스템 스크롤바 번쩍임을 원천 제거한다. }
  Params.Style := (Params.Style or WS_CLIPCHILDREN) and not (WS_HSCROLL or WS_VSCROLL);
  {$IFDEF USE_COMPOSITED}
  { 자식 컨트롤 paint 를 메모리에서 합성 후 한 번에 화면 commit —
    다중 자식 영역의 마이크로 플리킹 제거. 입력 지연 가능성 있어 옵트인. }
  Params.ExStyle := Params.ExStyle or WS_EX_COMPOSITED;
  {$ENDIF}

  { a window with Windows' own caption }
  if not UsesNativeFrame or (BorderStyle = bsNone) then
    Exit;
  { 크기 조절과 최소·최대는 폼이 정한 대로(BorderStyle, BorderIcons) 바탕이 준다 }
  Params.Style := Params.Style or WS_CAPTION or WS_SYSMENU;
end;

procedure TCustomForm.WMUpdateUIState(var AMessage: TMessage);
begin
  inherited;

  { wParam 하위 = 동작(UIS_SET/CLEAR/INITIALIZE), 상위 = 대상 플래그.
    UISF_HIDEACCEL 을 <b>지우면</b> 밑줄을 보이라는 뜻이다(Alt 를 누른 순간). }
  if (HiWord(AMessage.WParam) and UISF_HIDEACCEL) = 0 then
  begin
    Exit;
  end;

  var LShow := ShowAccelerators;
  case LoWord(AMessage.WParam) of
    UIS_CLEAR:
      begin
        LShow := True;
      end;

    UIS_SET:
      begin
        LShow := False;
      end;
  end;

  if LShow = ShowAccelerators then
  begin
    Exit;
  end;

  ShowAccelerators := LShow;

  { 우리 컨트롤은 D2D 자체 렌더라 OS 가 대신 다시 그려 주지 않는다 — 자식까지 무효화한다. }
  if HandleAllocated then
  begin
    RedrawWindow(Handle, nil, 0, RDW_INVALIDATE or RDW_ALLCHILDREN);
  end;
end;

procedure TCustomForm.WMEraseBkgnd(var AMessage: TWMEraseBkgnd);
var
  LRect: TRect;
  LRGB: COLORREF;
begin
  { 리사이즈/이동 시 초당 수십~수백 회 호출 → CreateSolidBrush 매 호출은 GDI 핸들 풀 압박.
    색이 바뀐 경우에만 brush 를 재생성하고 캐시. Destroy 에서 정리. }
  if HandleAllocated then
  begin
    LRect := ClientRect;

    { 주의: <b>테두리 색이 아니라 <u>본문 바탕</u>으로 지운다</b>.
      <c>FEdgeColor</c> 는 <c>window.border</c> 다 — 콘텐츠 판 둘레 1px 을 테두리로 보이게 하려고
      쓰는 색이라 <b>라이트 테마에서도 짙은 회색</b>(#6F6F6F)이다. 창을 늘리면 새로 드러난
      자리가 그 색으로 한 번 칠해졌다가 곧 흰 본문이 덮으므로, 테두리 색으로 지우면 크기를 바꾸는 내내
      <b>짙은 띠가 번쩍인다</b>.
      주의: 본문 바탕(#FFFFFF)으로 지우면 그 띠가 <b>보이지 않는다</b> — 어차피 곧 그 색이 온다.
      주의: 1px 테두리는 그대로다: 그것은 콘텐츠 판이 <b>덜 차지한 자리</b>에 폼이 비쳐 보이는
      것인데, <c>Paint</c> 가 그 자리를 다시 그린다. 지우기 색은 <b>덮이기 전 한 순간</b>만
      보이는 값이다. }
    if Assigned(FPanelMain) then
    begin
      LRGB := ColorToRGB(FPanelMain.Color);
    end
    else
    begin
      LRGB := ColorToRGB(ColorForChildren);
    end;

    if (FBgBrush = 0) or (LRGB <> FBgBrushColor) then
    begin
      if FBgBrush <> 0 then
        DeleteObject(FBgBrush);
      FBgBrush := CreateSolidBrush(LRGB);
      FBgBrushColor := LRGB;
    end;
    FillRect(AMessage.DC, LRect, FBgBrush);

    { 주의: 테두리는 <b>다시 그린다</b> — 지우기 색을 본문 바탕으로 바꾼 탓에 1px 마진이 함께
      희어졌다. 프레임리스 폼의 좌·우·하 1px 이 그 자리다(Margins.SetBounds(1,0,1,1)). }
    if Assigned(FPanelMain) and (ColorToRGB(FEdgeColor) <> LRGB) then
    begin
      var LEdge := ColorToRGB(FEdgeColor);

      if (FBorderBrush = 0) or (LEdge <> FBorderBrushColor) then
      begin
        if FBorderBrush <> 0 then
        begin
          DeleteObject(FBorderBrush);
        end;

        FBorderBrush := CreateSolidBrush(LEdge);
        FBorderBrushColor := LEdge;
      end;

      Winapi.Windows.FrameRect(AMessage.DC, LRect, FBorderBrush);
    end;
  end;
  AMessage.Result := 1;  { 처리됨 — VCL 기본 동작 스킵 }
end;

procedure TCustomForm.CreateWnd;
begin
  inherited;

  { 주의: <b>창이 <u>처음부터</u> 배율이 다른 모니터에 만들어지면 <c>WM_DPICHANGED</c> 가 오지 않는다</b>
    (125% 모니터에서 켠 뒤 100% 모니터로 옮겨도 글꼴이 줄지 않는다). 폼은 핸들이 없을 때 주 모니터 배율로 지어지고(<c>CreateNew</c> 의
    <c>ScaleForCurrentDPI</c>), 저장된 창 위치(<c>PositionKey</c>)는 그 뒤 핸들보다 먼저 들어가
    창이 다른 배율의 모니터에 곧바로 생긴다. 그러면 VCL 이 쥔 배율은 옛 값에 남는데 창은 새
    배율이다 — 그 상태로 원래 배율의 모니터로 옮기면 메시지의 값이 VCL 이 아는 값과 같아
    <b>스케일을 통째로 건너뛴다</b>.
    주의: Windows 가 보냈어야 할 통지를 <b>지금 창 사각형 그대로</b> 보낸다 — 창 크기는 건드리지 않고
      배율만 맞춘다. 이미 맞으면 VCL 이 아무것도 하지 않는다.
    주의: <c>CurrentPPI</c> 와 견주어 거르지 않는다 — 핸들이 있으면 그것은 VCL 의 값이 아니라 창의
      실제 DPI(<c>GetDpiForWindow</c>)라 늘 같아 보인다. 그 비교가 바로 이 결함의 모양이다.
    주의: 남의 창에 박힌 폼(<c>Parent</c> 있음)은 부모가 배율을 준다 — 손대지 않는다. }
  if Scaled and not (csDesigning in ComponentState) and not Assigned(Parent) then
  begin
    var LDpi := GetDpiForWindow(Handle);
    var LRect: TRect;

    if (LDpi > 0) and GetWindowRect(Handle, LRect) then
    begin
      Perform(WM_DPICHANGED, MakeWParam(LDpi, LDpi), LPARAM(@LRect));
    end;
  end;

  ApplyDwmTheme;

  if UsesNativeFrame and HandleAllocated then
  begin
    ResetGlassMargins;
    SetWindowPos(Handle, 0, 0, 0, 0, 0, SWP_FRAMECHANGED or SWP_NOMOVE or SWP_NOSIZE or SWP_NOZORDER or SWP_NOACTIVATE);
  end;
end;

procedure TCustomForm.ThemeChanged;
begin
  ODS('[Theme] TCustomForm.ThemeChanged -> ' + ClassName);
  ApplyFormTheme;
end;

function TCustomForm.CommandScope: TCommandManager;
begin
  Result := FCommands;
end;

function TCustomForm.DwmBorderColor: TColor;
begin
  { 은은한 border.subtle 을 쓴다 — 'border'(#3C3C3C)나 'window.border'(#555555)는
    다크 모드에서 창 테두리로 쓰기엔 밝게 도드라져, 옆에 놓인 Windows 표준 창보다 눈에 띈다. }
  Result := Theme('border.subtle');
end;

procedure TCustomForm.ApplyDwmTheme;
var
  LDarkMode: BOOL;
  LBorderColor: COLORREF;
begin
  if not HandleAllocated then
  begin
    Exit;
  end;

  LDarkMode := IsDarkTheme;
  DwmSetWindowAttribute(Handle, DWMWA_USE_IMMERSIVE_DARK_MODE, @LDarkMode, SizeOf(LDarkMode));

  { CSS 스타일 해석 — StyleClass 미지정이면 기존 Theme/기본값으로 폴백. }
  var LStyle := ResolvedStyle;

  { Windows 11: DWM 테두리 색상 — border-color 우선, 아니면 파생이 정한 기본색. }
  LBorderColor := ColorToRGB(PickColor(LStyle.BorderColor, DwmBorderColor));

  DwmSetWindowAttribute(Handle, 34 {DWMWA_BORDER_COLOR}, @LBorderColor, SizeOf(LBorderColor));

  { Windows 11 22000+ : 모서리 둥글게.
    DWMWA_WINDOW_CORNER_PREFERENCE(33): 0=기본, 1=각짐, 2=둥글게, 3=약간 둥글게.
    Windows 10/Server 는 silently ignored → 호환 안전.
    radius: 미설정(<0)=기존 둥글게(2), 0=각짐(1), >0=둥글게(2).
    DWM corner 는 4단계뿐이라 radius 픽셀값은 round/sharp 만 반영. }
  var LRadiusVal := PickInt(LStyle.Radius, -1);
  var LCornerPref: DWORD := 2 {DWMWCP_ROUND};
  if LRadiusVal = 0 then
  begin
    LCornerPref := 1 {DWMWCP_DONOTROUND};
  end;

  DwmSetWindowAttribute(Handle, 33 {DWMWA_WINDOW_CORNER_PREFERENCE},
    @LCornerPref, SizeOf(LCornerPref));

  SetWindowPos(Handle, 0, 0, 0, 0, 0,
    SWP_FRAMECHANGED or SWP_NOMOVE or SWP_NOSIZE or SWP_NOZORDER or SWP_NOACTIVATE);
end;

procedure TCustomForm.ApplyFormTheme;

  procedure ApplyToChildren(AParent: TWinControl);
  var
    I: Integer;
    LThemeable: IThemeable;
  begin
    for I := 0 to AParent.ControlCount - 1 do
    begin
      if Supports(AParent.Controls[I], IThemeable, LThemeable) then
        LThemeable.ApplyTheme;
      if AParent.Controls[I] is TWinControl then
        ApplyToChildren(TWinControl(AParent.Controls[I]));
    end;
  end;

begin
  { CSS 스타일 해석 — StyleClass 미지정이면 전 필드 미설정이라 Theme 값으로 폴백. }
  var LStyle := ResolvedStyle;

  { 주의: <b>콘텐츠 판이 없으면 여기서 나간다.</b> 프레임리스가 아닌 폼(OS 캡션 대화상자)의
    배경은 스타일시트가 칠한다. 앱이 <c>Color</c> 를 정했으면 그 색이고, 테마가 바뀌어도 그대로다. }
  if FPanelMain = nil then
  begin
    { 폼의 배경은 스타일시트가 칠한다 — 시트가 바뀌었으니 ParentColor 를 정한 자식이 새 색을 받는다 }
    TellChildrenColor;
    Exit;
  end;

  { 폼 배경(1px 마진이 테두리로 보임) = border-color 우선, 아니면 window.border.
    폼은 투명 무의미하므로 PickColor 로 단순 폴백. }
  FEdgeColor := PickColor(LStyle.BorderColor, Theme('window.border'));
  if not IsFontOwn then
  begin
    GiveFontColor(Theme('text'));
  end;

  ApplyDwmTheme;

  { 콘텐츠 배경 = background 우선, 아니면 bg. }
  ColorContentPanel;

  { 자식 컨트롤 IThemeable 모두 ApplyTheme 호출 — TEdit 상속 컨트롤 (TEdit 등)은
    자동 옵저버 등록이 안 되어 있어 폼 측에서 일괄 처리 필요. }
  ApplyToChildren(Self);
end;

procedure TCustomForm.ColorContentPanel;
begin
  var LOwn: Vcl.Styles.TStyleColor;
  if OwnBackground(LOwn) then
  begin
    FPanelMain.Color := ColorForChildren;
  end
  else
  begin
    { 앱의 CSS 와 폼 자신의 Style 이 준 바탕이 먼저다 }
    var LStyle := ResolvedStyle;
    OverlayAuthoredStyle(Self, '', ssNormal, LStyle);
    FPanelMain.Color := PickColor(LStyle.Bg, Theme('bg'));
  end;
end;

procedure TCustomForm.StyleTextChanged;
begin
  inherited;
  if Assigned(FPanelMain) and (ComponentState * [csLoading, csDestroying] = []) then
  begin
    ColorContentPanel;
  end;
end;

procedure TCustomForm.CMColorChanged(var AMessage: TMessage);
begin
  inherited;
  if Assigned(FPanelMain) then
  begin
    ColorContentPanel;
  end;
end;

procedure TCustomForm.ApplyLanguage;
begin
  { 서브클래스에서 오버라이드 }
end;

procedure TCustomForm.DoShow;
begin
  inherited;

  { MDI 메인 폼: 자식이 없어도 작업 영역은 보인다 }
  if FormStyle = fsMDIForm then
  begin
    GetMdiClient;
  end;

  { 창 안에 뜬 작은 대화상자(제 창 없음)는 메시지 전용 창으로 받는다 — 첫 포커스(DoStartUp)가 거기서 정해진다 }
  { 주의: <c>HandleAllocated</c>·<c>Handle</c> 로 가르지 않는다 — 창 안에 뜬 폼에는 호환 도우미(TControlHelper)가
    <b>주인 창</b>의 핸들을 돌려주어, 시작 메시지가 주인 창으로 가고 이 폼의 DoStartUp 은 불리지 않았다(구성 관리자에서
    연 이름 물음의 입력칸에 포커스가 없던 원인). MessageHandle 은 제 창이 있으면 그 창, 없으면 제 메시지 전용 창이다. }
  PostMessage(MessageHandle, WM_STARTUP, 0, 0);
end;

procedure TCustomForm.DoStartUp;
begin
  { 서브클래스에서 오버라이드하여 연기된 초기화 수행 }
end;

procedure TCustomForm.WMDisplayChange(var AMessage: TMessage);
begin
  inherited;

  { 주의: 바로 보지 않고 미룬다 — Windows 가 창들을 남은 모니터로 옮기는 일이 이 통지 <b>뒤</b>에 이어진다.
    그것이 끝난 자리를 보고, 그래도 밖에 있을 때만 손댄다. }
  if HandleAllocated then
  begin
    PostMessage(Handle, WM_ENSUREONSCREEN, 0, 0);
  end;
end;

procedure TCustomForm.WMEnsureOnScreen(var AMessage: TMessage);
begin
  EnsureOnScreen;
end;

procedure TCustomForm.EnsureOnScreen;
begin
  if not HandleAllocated or Assigned(Parent) or not IsWindowVisible(Handle) then
  begin
    Exit;
  end;

  var LDpi := GetDpiForWindow(Handle);
  if LDpi = 0 then
  begin
    LDpi := USER_DEFAULT_SCREEN_DPI;
  end;

  var LCaptionH := MulDiv(FCaptionBarHeight, LDpi, USER_DEFAULT_SCREEN_DPI);
  var LMinGrab := MulDiv(ONSCREEN_MIN_GRAB_96, LDpi, USER_DEFAULT_SCREEN_DPI);

  if not IsIconic(Handle) and not IsZoomed(Handle) then
  begin
    var LRect: TRect;

    if GetWindowRect(Handle, LRect) and FitRectToScreen(LRect, LCaptionH, LMinGrab) then
    begin
      TLog.Instance.Info(Format('Moved window back on screen: %s -> %d,%d', [ClassName, LRect.Left, LRect.Top]), 'FORM');
      SetBounds(LRect.Left, LRect.Top, LRect.Width, LRect.Height);
    end;

    Exit;
  end;

  { 주의: 최대화·최소화 — 지금 보이는 사각형이 아니라 <b>복원했을 때의 자리</b>를 고친다. 그대로 두면 최대화를
    풀거나 작업 표시줄에서 되살리는 순간 사라진 모니터로 돌아간다.
    주의: rcNormalPosition 은 작업 영역 좌표다 — 작업 표시줄이 위·왼쪽에 있으면 그만큼 어긋나지만, 판정은 캡션을
    잡을 수 있느냐라 그 오차로 결과가 갈리지 않는다. }
  var LPlace: TWindowPlacement;
  LPlace.length := SizeOf(LPlace);

  if not GetWindowPlacement(Handle, @LPlace) then
  begin
    Exit;
  end;

  var LNormal := LPlace.rcNormalPosition;

  if not FitRectToScreen(LNormal, LCaptionH, LMinGrab) then
  begin
    Exit;
  end;

  LPlace.rcNormalPosition := LNormal;

  { 주의: 최대화 창은 SetWindowPlacement 가 고친 자리의 모니터에서 다시 최대화한다 — 사라진 모니터 크기 그대로 남지 않는다.
    주의: 포커스를 뺏지 않는다. }
  if IsZoomed(Handle) then
  begin
    LPlace.showCmd := SW_SHOWMAXIMIZED;
  end
  else
  begin
    LPlace.showCmd := SW_SHOWMINNOACTIVE;
  end;

  TLog.Instance.Info(Format('Moved restore position back on screen: %s', [ClassName]), 'FORM');
  SetWindowPlacement(Handle, @LPlace);
end;

procedure TCustomForm.WMStartUp(var AMessage: TMessage);
begin
  DoStartUp;

  // 주의: 뜬 <b>뒤</b>라야 SetFocus 가 먹는다 — 표시 도중의 시도는 실패할 수 있다.
  SyncKeyboardFocus;
end;

function TCustomForm.GetActiveSCControl: TCustomControl;
begin
  if Assigned(FActiveSCControl) then
  begin
    Exit(FActiveSCControl);
  end;

  Result := nil;

  if ActiveControl is TCustomControl then
  begin
    Result := TCustomControl(ActiveControl);
  end;
end;

procedure TCustomForm.Notification(AComponent: TComponent; AOperation: TOperation);
begin
  inherited;

  if (AOperation = opRemove) and (AComponent = FActiveSCControl) then
  begin
    FActiveSCControl := nil;
  end;

  if (AOperation = opRemove) and (AComponent = FMdiClient) then
  begin
    FMdiClient := nil;
  end;

  if (AOperation = opRemove) and (AComponent = FMdiFrame) then
  begin
    FMdiFrame := nil;
  end;
end;

{ ---- MDI ---- }

function TCustomForm.MdiMainForm: TCustomForm;
begin
  Result := nil;

  if not Assigned(Application) or not (Application.MainForm is TCustomForm) or (Application.MainForm = Self) then
  begin
    Exit;
  end;

  var LMain := TCustomForm(Application.MainForm);
  if (LMain.FormStyle = fsMDIForm) and not (csDestroying in LMain.ComponentState) then
  begin
    Result := LMain;
  end;
end;

function TCustomForm.GetMdiClient: TMdiClient;
begin
  if (FMdiClient = nil) and (FormStyle = fsMDIForm) and
     (ComponentState * [csDesigning, csDestroying] = []) then
  begin
    FMdiClient := TMdiClient.Create(Self);

    { 본문 패널이 있는 폼(캡션을 직접 그리는 폼)은 그 안이 작업 영역이다 }
    if Assigned(FPanelMain) then
      FMdiClient.Parent := FPanelMain
    else
      FMdiClient.Parent := Self;

    FMdiClient.Options := FMdiOptions;
    FMdiClient.Background := FMdiBackground;
    FMdiClient.OnActiveChanged := MdiChanged;
    FMdiClient.OnMoreWindows := MdiMoreWindows;
    FMdiClient.WindowMenu := GetWindowMenu;
  end;

  Result := FMdiClient;
end;

function TCustomForm.GetMDIAreaRect: TRect;
begin
  Result := TRect.Empty;
  var LArea := GetMdiClient;
  if LArea = nil then
  begin
    Exit;
  end;

  Result := LArea.ClientRect;
  { 본문 패널 안에 있을 수 있다 — 폼까지 거슬러 올라간다 }
  var LAround: Vcl.Base.Controls.TControl := LArea;
  while Assigned(LAround) and (LAround <> Vcl.Base.Controls.TControl(Self)) do
  begin
    Result.Offset(LAround.Left, LAround.Top);
    LAround := LAround.Parent;
  end;
end;

function TCustomForm.GetMDIAreaScreenRect: TRect;
begin
  Result := TRect.Empty;
  var LArea := GetMdiClient;
  if Assigned(LArea) then
  begin
    Result := TRect.Create(LArea.ClientToScreen(Point(0, 0)),
      LArea.ClientToScreen(Point(LArea.Width, LArea.Height)));
  end;
end;

function TCustomForm.GetMonitor: TMonitor;
begin
  if FHandle <> 0 then
  begin
    Exit(Screen.MonitorFromWindow(FHandle));
  end;

  { 다른 창 안에 있는 폼 }
  var LHost := WindowControl;
  if Assigned(LHost) and (LHost <> Self) and (LHost is Vcl.Base.Forms.TForm) then
  begin
    var LWindow := TCustomForm(LHost).FHandle;
    if (LWindow <> 0) and IsIconic(LWindow) then
    begin
      Exit(Screen.MonitorFromWindow(LWindow));
    end;

    if LWindow <> 0 then
    begin
      Exit(Screen.MonitorFromRect(TRect.Create(ClientToScreen(Point(0, 0)), ClientToScreen(Point(Width, Height)))));
    end;
  end
  else if (Left <> 0) or (Top <> 0) then
  begin
    Exit(Screen.MonitorFromRect(Bounds(Left, Top, Width, Height)));
  end;

  var LMain := Application.MainForm;
  if Assigned(LMain) and (LMain <> Self) and LMain.HandleAllocated then
  begin
    Exit(Screen.MonitorFromWindow(LMain.Handle));
  end;

  Result := Screen.PrimaryMonitor;
end;

function TCustomForm.ShowHosted: Boolean;
begin
  Result := False;

  if (FormStyle <> fsMDIChild) or (csDesigning in ComponentState) then
  begin
    Exit;
  end;

  if Assigned(FMdiFrame) then
  begin
    FMdiFrame.Client.ShowChild(FMdiFrame);
    Exit(True);
  end;

  { 이미 제 창으로 떠 있는 폼은 그대로 둔다 }
  if Vcl.Base.Controls.TWinControl(Self).Handle <> 0 then
  begin
    Exit;
  end;

  { 주의: 델파이는 MDI 메인 폼이 없으면 예외를 낸다. 여기서는 제 창으로 띄운다 — 폼 하나만 따로 띄워 보는
    도구(미리 보기·검사)가 MDI 자식 폼에서 멈추지 않게. }
  var LMain := MdiMainForm;
  if LMain = nil then
  begin
    Exit;
  end;

  var LClient := LMain.MdiClient;
  if LClient = nil then
  begin
    Exit;
  end;

  FMdiFrame := LClient.Adopt(Self);
  FMdiFrame.FreeNotification(Self);
  LClient.ShowChild(FMdiFrame);
  Result := True;
end;

function TCustomForm.HideHosted: Boolean;
begin
  Result := Assigned(FMdiFrame);

  if Result then
  begin
    FMdiFrame.Client.HideChild(FMdiFrame);
  end;
end;

function TCustomForm.CloseHosted: Boolean;
begin
  Result := Assigned(FMdiFrame);

  if Result then
  begin
    FMdiFrame.CloseChild;
  end;
end;

function TCustomForm.PlaceControl: Vcl.Base.Controls.TControl;
begin
  { 틀이 폼을 제 안에 놓는 동안에는 폼 자신의 자리다 }
  if Assigned(FMdiFrame) and not FMdiFrame.PlacingForm then
    Result := FMdiFrame
  else
    Result := Self;
end;

function TCustomForm.ShortCutForm: Vcl.Base.Forms.TForm;
begin
  { MDI 메인 폼: 활성 자식의 액션 단축키도 먹는다 }
  Result := GetActiveMDIChild;

  if Result = nil then
  begin
    Result := inherited ShortCutForm;
  end;
end;

function TCustomForm.GetWindowState: System.UITypes.TWindowState;
begin
  if Assigned(FMdiFrame) then
    Result := FMdiFrame.State
  else
    Result := inherited GetWindowState;
end;

procedure TCustomForm.SetWindowState(AValue: System.UITypes.TWindowState);
begin
  if Assigned(FMdiFrame) then
    FMdiFrame.State := AValue
  else
    inherited SetWindowState(AValue);
end;

procedure TCustomForm.CaptionChanged;
begin
  inherited;

  if Assigned(FMdiFrame) then
  begin
    FMdiFrame.FormChanged;
  end;

  { 자식 창을 최대화한 메인 폼: Caption 을 바꿔도 제목에는 자식의 제목이 붙어 있다 }
  if Assigned(FMdiClient) then
  begin
    MdiChanged(Self);
  end;
end;

function TCustomForm.DisplayTitle: string;
begin
  Result := Caption;

  if Assigned(FMdiClient) then
  begin
    var LZoomed := FMdiClient.ZoomedFrame;
    if Assigned(LZoomed) and Assigned(LZoomed.Form) then
    begin
      Result := Format('%s - [%s]', [Caption, LZoomed.Form.Caption]);
    end;
  end;
end;

procedure TCustomForm.TitleChanged;
begin
end;

procedure TCustomForm.MdiChanged(ASender: TObject);
begin
  if csDestroying in ComponentState then
  begin
    Exit;
  end;

  var LWindow := Vcl.Base.Controls.TWinControl(Self).Handle;
  if LWindow <> 0 then
  begin
    SetWindowTextW(LWindow, PWideChar(DisplayTitle));
  end;

  TitleChanged;
end;

procedure TCustomForm.MdiMoreWindows(ASender: TObject);
begin
  if Assigned(FMdiClient) then
  begin
    var LChosen := SelectMdiWindow(FMdiClient);
    if Assigned(LChosen) then
    begin
      FMdiClient.Activate(LChosen);
    end;
  end;
end;

procedure TCustomForm.SetMdiOptions(AValue: TMdiOptions);
begin
  FMdiOptions := AValue;

  if Assigned(FMdiClient) then
  begin
    FMdiClient.Options := AValue;
  end;
end;

function TCustomForm.MdiBackgroundOf: TMdiBackground;
begin
  { 대부분의 폼은 쓰지 않는다 — 처음 찾을 때 만든다 }
  if FMdiBackground = nil then
  begin
    FMdiBackground := TMdiBackground.Create;
    FMdiBackground.OnChange := MdiBackgroundChanged;

    if Assigned(FMdiClient) then
    begin
      FMdiClient.Background := FMdiBackground;
    end;
  end;

  Result := FMdiBackground;
end;

function TCustomForm.GetMdiBackground: Vcl.Base.Graphics.TPicture;
begin
  Result := MdiBackgroundOf.Picture;
end;

procedure TCustomForm.SetMdiBackground(AValue: Vcl.Base.Graphics.TPicture);
begin
  MdiBackgroundOf.Picture := AValue;
end;

function TCustomForm.GetMdiBackgroundStyle: TMdiBackgroundStyle;
begin
  Result := MdiBackgroundOf.Style;
end;

procedure TCustomForm.SetMdiBackgroundStyle(AValue: TMdiBackgroundStyle);
begin
  MdiBackgroundOf.Style := AValue;
end;

function TCustomForm.GetMdiBackgroundSaturation: Integer;
begin
  Result := MdiBackgroundOf.Saturation;
end;

procedure TCustomForm.SetMdiBackgroundSaturation(AValue: Integer);
begin
  MdiBackgroundOf.Saturation := AValue;
end;

function TCustomForm.GetMdiBackgroundOpacity: Integer;
begin
  Result := MdiBackgroundOf.Opacity;
end;

procedure TCustomForm.SetMdiBackgroundOpacity(AValue: Integer);
begin
  MdiBackgroundOf.Opacity := AValue;
end;

procedure TCustomForm.MdiBackgroundChanged(ASender: TObject);
begin
  if Assigned(FMdiClient) then
  begin
    FMdiClient.Invalidate;
  end;
end;

function TCustomForm.GetMdiAutoShow: Boolean;
begin
  Result := not FMdiDeferShow;
end;

procedure TCustomForm.SetMdiAutoShow(AValue: Boolean);
begin
  FMdiDeferShow := not AValue;
end;

procedure TCustomForm.FormStyleChanged(AOld: TFormStyle);
begin
  inherited;
  UpdateScrolling;

  { 델파이는 FormStyle 이 바뀌면 창을 다시 만든다: MDI 자식이던 폼은 영역을 떠나 제 창이 된다 }
  if (AOld = fsMDIChild) and Assigned(FMdiFrame) and (ComponentState * [csDestroying, csLoading] = []) then
  begin
    var LFrame := FMdiFrame;
    var LWasShown := LFrame.Visible;
    FMdiFrame := nil;
    LFrame.Free;

    if LWasShown then
    begin
      Show;
    end;
  end;

  { 폼 파일이 정한 것(csLoading)도 마찬가지다 }
  if (FormStyle = fsMDIChild) and (ComponentState * [csDestroying, csDesigning] = []) then
  begin
    { TForm 은 화면 가운데에 뜨는 것이 기본이다. MDI 자식에게는 그것이 기본일 수 없다 — 여는 창마다 한자리에
      겹친다. 델파이의 기본(poDefaultPosOnly: 자리는 계단식, 크기는 디자인한 대로)으로 돌린다. 가운데에 띄우려면
      FormStyle 다음에 Position 을 정하거나 폼 파일에 StartPosition = spScreenCenter 를 둔다 }
    if Position = poScreenCenter then
    begin
      Position := poDefaultPosOnly;
    end;

    { 델파이: FormStyle 을 fsMDIChild 로 바꾸면 곧 보인다. 생성자 안이면 AfterConstruction 이 띄운다.
      이미 제 창으로 떠 있는 폼은 그대로 둔다 }
    if FControlsCreated and not FMdiDeferShow and Assigned(MdiMainForm) and
       (Vcl.Base.Controls.TWinControl(Self).Handle = 0) then
    begin
      Show;
    end;
  end;
end;

function TCustomForm.Active: Boolean;
begin
  if Assigned(FMdiFrame) then
    Result := FMdiFrame.Client.ActiveFrame = FMdiFrame
  else
    Result := inherited Active;
end;

function TCustomForm.CloseQuery: Boolean;
begin
  { 델파이: MDI 메인 폼은 자식들에게 먼저 묻는다 }
  if Assigned(FMdiClient) then
  begin
    for var I := 0 to FMdiClient.ChildCount - 1 do
    begin
      var LChild := FMdiClient.Children[I].Form;
      if Assigned(LChild) and not LChild.CloseQuery then
      begin
        Exit(False);
      end;
    end;
  end;

  Result := inherited CloseQuery;
end;

procedure TCustomForm.SizeAsked(var AWidth, AHeight: Single);
begin
  { 틀이 폼에게 이미 물었다(TMdiChildFrame.Constrain) — 여기서 또 줄이면 틀과 폼의 크기가 어긋난다 }
  if not Assigned(FMdiFrame) then
    inherited;
end;

procedure TCustomForm.SetBorderIcons(AValue: TBorderIcons);
begin
  inherited;
  if Assigned(FMdiFrame) then
    FMdiFrame.FormChanged;
end;

procedure TCustomForm.SetBounds(ALeft, ATop, AWidth, AHeight: Single);
begin
  if Assigned(FMdiFrame) and not FMdiFrame.PlacingForm and not (csDestroying in ComponentState) then
    { 주의: 여기로 오는 자리는 폼이 틀 안에서 놓인 자리다(Width 만 바꾸는 호출이 들고 온다) — 크기만 본다.
      자리를 바꾸는 길(Left·Top·정수 SetBounds)은 PlaceControl 을 거쳐 틀로 간다. }
    FMdiFrame.FormSizeAsked(Round(AWidth), Round(AHeight))
  else
    inherited SetBounds(ALeft, ATop, AWidth, AHeight);
end;

procedure TCustomForm.SetBounds(ALeft, ATop, AWidth, AHeight: Integer);
begin
  if Assigned(FMdiFrame) and not FMdiFrame.PlacingForm and not (csDestroying in ComponentState) then
    FMdiFrame.FormBoundsAsked(ALeft, ATop, AWidth, AHeight)
  else
    inherited SetBounds(Single(ALeft), Single(ATop), Single(AWidth), Single(AHeight));
end;

procedure TCustomForm.Cascade;
begin
  if Assigned(MdiClient) then
  begin
    FMdiClient.Cascade;
  end;
end;

procedure TCustomForm.Tile;
begin
  if Assigned(MdiClient) then
  begin
    FMdiClient.Tile(FTileMode);
  end;
end;

procedure TCustomForm.ArrangeIcons;
begin
  if Assigned(MdiClient) then
  begin
    FMdiClient.ArrangeIcons;
  end;
end;

procedure TCustomForm.Next;
begin
  if Assigned(MdiClient) then
  begin
    FMdiClient.ActivateNext;
  end;
end;

procedure TCustomForm.Previous;
begin
  if Assigned(MdiClient) then
  begin
    FMdiClient.ActivatePrevious;
  end;
end;

function TCustomForm.GetActiveMDIChild: TCustomForm;
begin
  Result := nil;

  if Assigned(FMdiClient) and Assigned(FMdiClient.ActiveFrame) and
     (FMdiClient.ActiveFrame.Form is TCustomForm) then
  begin
    Result := TCustomForm(FMdiClient.ActiveFrame.Form);
  end;
end;

function TCustomForm.GetMDIChildCount: Integer;
begin
  if Assigned(FMdiClient) then
    Result := FMdiClient.ChildCount
  else
    Result := 0;
end;

function TCustomForm.GetMDIChildren(AIndex: Integer): TCustomForm;
begin
  if not Assigned(FMdiClient) then
  begin
    raise EListError.CreateFmt('List index out of bounds (%d)', [AIndex]);
  end;

  Result := FMdiClient.Children[AIndex].Form as TCustomForm;
end;

function TCustomForm.GetWindowMenu: TMenuItem;
begin
  { 폼 파일이 이름으로 가리킨 항목: 메뉴가 다 읽힌 뒤인 처음 쓸 때 찾는다 }
  if (FWindowMenu = nil) and (FWindowMenuName <> '') then
  begin
    for var I := 0 to ComponentCount - 1 do
    begin
      if Components[I] is TMenuBar then
      begin
        FWindowMenu := TMenuBar(Components[I]).Items.FindByName(FWindowMenuName);
        if Assigned(FWindowMenu) then
        begin
          Break;
        end;
      end;
    end;
  end;

  Result := FWindowMenu;
end;

procedure TCustomForm.SetWindowMenu(AValue: TMenuItem);
begin
  FWindowMenu := AValue;

  if Assigned(FMdiClient) then
  begin
    FMdiClient.WindowMenu := AValue;
  end;
end;

procedure TCustomForm.SetWindowMenuName(const AValue: string);
begin
  if FWindowMenuName = AValue then
  begin
    Exit;
  end;

  FWindowMenuName := AValue;
  FWindowMenu := nil;

  if Assigned(FMdiClient) then
  begin
    FMdiClient.WindowMenu := GetWindowMenu;
  end;
end;

procedure TCustomForm.WMKeyDown(var AMessage: TWMKey);
begin
  { Windows 의 MDI 글쇠: Ctrl+F6·Ctrl+Tab 다음 창, Shift 를 더하면 이전 창, Ctrl+F4 활성 창 닫기 }
  if Assigned(FMdiClient) and (FMdiClient.ChildCount > 0) and not Assigned(ModalScope) and
     (GetKeyState(VK_CONTROL) < 0) and (GetKeyState(VK_MENU) >= 0) then
  begin
    case AMessage.CharCode of
      VK_F6, VK_TAB:
        begin
          if GetKeyState(VK_SHIFT) < 0 then
            Previous
          else
            Next;
          AMessage.Result := 0;
          Exit;
        end;
      VK_F4:
        if Assigned(FMdiClient.ActiveFrame) then
        begin
          FMdiClient.ActiveFrame.CloseChild;
          AMessage.Result := 0;
          Exit;
        end;
    end;
  end;

  inherited;
end;

function TCustomForm.KeyForm: Vcl.Base.Controls.TControl;
begin
  Result := inherited KeyForm;
  if Assigned(FMdiClient) and Assigned(FMdiClient.ActiveFrame) and Assigned(FMdiClient.ActiveFrame.Form) then
  begin
    Result := FMdiClient.ActiveFrame.Form;
  end;
end;

procedure TCustomForm.WMSysChar(var AMessage: TWMKey);
begin
  { Windows 의 MDI 글쇠: Alt+- 는 활성 자식 창의 시스템 메뉴 }
  if (AMessage.CharCode = Ord('-')) and Assigned(FMdiClient) and Assigned(FMdiClient.ActiveFrame) and
     not Assigned(ModalScope) then
  begin
    var LFrame := FMdiClient.ActiveFrame;
    if Assigned(LFrame.Form) and (biSystemMenu in LFrame.Form.BorderIcons) then
    begin
      FMdiClient.PopupSystemMenu(LFrame, LFrame.ClientToScreen(Point(0, MDI_CAPTION_HEIGHT)));
      AMessage.Result := 0;
      Exit;
    end;
  end;

  { 라벨·단추의 글쇠(&S) }
  if (AMessage.CharCode > Ord(' ')) and (not LeaveFocusByKey or TellAccelerator(AMessage.CharCode)) then
  begin
    AMessage.Result := 0;
    Exit;
  end;

  inherited;
end;

{ VCL 처럼 Alt+글자를 보이는 컨트롤들에게 차례로 묻는다(CM_DIALOGCHAR): 처음 받는 것이 갖는다. 숨은 것과 꺼진 것 안은 묻지
  않는다. 폼 안 대화상자가 떠 있으면 그 안에서만. }
function TCustomForm.TellAccelerator(ACharacter: Word): Boolean;

  function Tell(AControl: Vcl.Base.Controls.TControl): Boolean;
  begin
    Result := False;
    for var I := 0 to AControl.ChildCount - 1 do
    begin
      if I >= AControl.ChildCount then
        Exit;
      var LChild := AControl.Children[I];
      if LChild.OwnVisible and LChild.Enabled and
        ((LChild.Perform(CM_DIALOGCHAR, ACharacter, 0) <> 0) or Tell(LChild)) then
        Exit(True);
    end;
  end;

begin
  var LScope: Vcl.Base.Controls.TControl := ModalScope;
  Result := Tell(if Assigned(LScope) then LScope else Self);
end;

{ 빌려 쓰는 창: 해제되면 놓는다 — 놓지 않으면 다음 ShowModal 이 해제된 창을 주인으로 삼는다 }
procedure TDialog.SetHostForm(AValue: TCustomWinForm);
begin
  FHostForm := AValue;
  if Assigned(AValue) then
  begin
    AValue.FreeNotification(Self);
  end;
end;

procedure TDialog.Notification(AComponent: TComponent; AOperation: TOperation);
begin
  inherited;

  if AOperation = opRemove then
  begin
    if AComponent = FHostForm then
    begin
      FHostForm := nil;
    end;

    if AComponent = FAutoPopupParent then
    begin
      FAutoPopupParent := nil;
    end;
  end;
end;

procedure TCustomForm.SetActiveSCControl(AValue: TCustomControl);
begin
  if Assigned(FActiveSCControl) then
  begin
    FActiveSCControl.RemoveFreeNotification(Self);
  end;

  FActiveSCControl := AValue;

  if not Assigned(FActiveSCControl) then
  begin
    Exit;
  end;

  // 주의: 뜨기 전에 지정됐다가 걸기 전에 해제되면 매달린 포인터가 된다.
  FActiveSCControl.FreeNotification(Self);

  if HandleAllocated and Showing then
  begin
    SyncKeyboardFocus;
  end;
end;

procedure TCustomForm.SyncKeyboardFocus;
begin
  if not (HandleAllocated and Showing) then
  begin
    Exit;
  end;

  var LTarget: TWinControl := FActiveSCControl;

  if Assigned(LTarget) then
  begin
    if not LTarget.CanFocus then
    begin
      Exit;
    end;

    FActiveSCControl.RemoveFreeNotification(Self);
    FActiveSCControl := nil;
    ActiveControl := LTarget;
  end
  else
  begin
    LTarget := ActiveControl;
  end;

  // 주의: 비활성 창에 걸면 그 창을 활성화해 버린다 — 사용자가 다른 창을 보고 있을 수 있다.
  if not Active then
  begin
    Exit;
  end;

  if not (Assigned(LTarget) and LTarget.HandleAllocated and LTarget.CanFocus) then
  begin
    Exit;
  end;

  var LFocus := Winapi.Windows.GetFocus;

  // 주의: VCL 은 ActiveControl 이 같으면 다시 걸지 않는다(선언부 설명) — 실제 포커스를 보고 건다.
  if (LFocus <> LTarget.Handle) and not IsChild(LTarget.Handle, LFocus) then
  begin
    Winapi.Windows.SetFocus(LTarget.Handle);
  end;
end;

procedure TCustomForm.BeginUpdate;
begin
  Inc(FUpdateCount);
  if (FUpdateCount = 1) and (FPanelMain <> nil) then
    FPanelMain.DisableAlign;
end;

procedure TCustomForm.EndUpdate;
begin
  if FUpdateCount <= 0 then
  begin
    Exit;
  end;

  Dec(FUpdateCount);
  if (FUpdateCount = 0) and (FPanelMain <> nil) then
    FPanelMain.EnableAlign;
end;

procedure TCustomForm.ToggleTheme;
begin
  ODS('[Theme] ToggleTheme: IsDark=%s', [BoolToStr(IsDarkTheme, True)]);
  if IsDarkTheme then
    SetTheme(ttLight)
  else
    SetTheme(ttDark);
  ODS('[Theme] After SetTheme: IsDark=%s', [BoolToStr(IsDarkTheme, True)]);

  TAppConfig.Default.WriteString('app.theme', System.StrUtils.IfThen(IsDarkTheme, 'dark', 'light'));
end;

procedure TCustomForm.HostButtonClick(Sender: TObject; AItem: TCaptionButtonItem);
begin
  DispatchCaptionButton(AItem);
end;

procedure TCustomForm.CreateCommands;
begin
  { 서브클래스에서 override }
end;

procedure TCustomForm.SetCaptionButtons(AValue: TCaptionButtonItems);
begin
  // Assign 은 기존 아이템을 해제·재생성한다. 그 아이템을 가리키던 파생 클래스의 NC 캐시를
  // 먼저 무효화하도록 훅을 호출한다(안 하면 다음 NC 마우스 이벤트가 freed 아이템 역참조 → UAF).
  CaptionButtonsChanged;
  FCaptionButtons.Assign(AValue);
end;

procedure TCustomForm.CaptionButtonsChanged;
begin
  // 베이스 기본: 무동작. 파생(TForm)이 NC 캐시 리셋을 위해 오버라이드.
end;

{$ENDREGION}

{$REGION 'TFramelessForm'}
procedure TFramelessForm.InitializeNewForm;
begin
  inherited;
  Position := poScreenCenter;
  FResizeBorder := RESIZE_BORDER_DEFAULT;
  BuildFramelessUI(FResizeBorder);

  { 메인 폼 전용 버튼 }
  CaptionBar.BtnMaximize.OnAction :=
    procedure
    begin
      if WindowState = wsMaximized then
        WindowState := wsNormal
      else
        WindowState := wsMaximized;
    end;

  CaptionBar.BtnMinimize.OnAction :=
    procedure
    begin
      Application.Minimize;
    end;
end;

procedure TFramelessForm.SetCaptionBarHeight(AValue: Integer);
begin
  inherited;

  { 폼 파일은 캡션바가 만들어진 뒤에 읽힌다 — 표시 높이를 함께 바꾸지 않으면 드래그 띠(WMNCHitTest)와 어긋난다.
    단추 자리는 캡션바가 Resize 에서 다시 잡는다. }
  if FCaptionBar <> nil then
    FCaptionBar.Height := CaptionBarHeight;
end;

procedure TFramelessForm.FormFileApplied(ASizeFromFile: Boolean);
begin
  inherited;
  { 주의: 디자이너의 폼 표면에는 캡션바가 없다 — 거기서 정한 Height 는 <b>콘텐츠</b>가 쓸 높이다.
    그런데 이 폼의 클라이언트는 창 전체라 캡션바(alTop)가 그 안에서 자리를 차지한다 — 그대로 두면 실행한 화면의
    콘텐츠가 디자인보다 캡션바 높이만큼 작다. 폼 파일이 크기를 정했을 때만 한 번 더한다.
    코드에서 정한 크기(생성자·OnCreate)는 건드리지 않는다 — 그쪽은 이미 ContentPanel 을 기준으로 맞춰 쓴다.
    논리 높이(96 DPI)를 더한다: 첫 창을 만들 때 ChangeScale 이 Height 와 함께 배율을 올린다. }
  if ASizeFromFile and (FCaptionBar <> nil) then
    Height := Height + FCaptionBarHeight;
end;

procedure TFramelessForm.ChangeScale(M, D: Integer; isDpiChange: Boolean);
begin
  { frameless 자체 메트릭(리사이즈 밴드·캡션바 높이 논리값)을 DPI 배율로 재계산한 뒤
    inherited 가 자식 컨트롤(캡션바 Height 포함)을 스케일한다. WMNCHitTest 의 리사이즈/
    드래그(HTCAPTION) 밴드는 FResizeBorder·FCaptionBarHeight 필드를 읽으므로, 함께
    스케일하지 않으면 고DPI 에서 밴드가 실제 캡션바 높이와 어긋난다. 첫 생성 시 비-96DPI
    모니터와 모니터 간 이동(WM_DPICHANGED) 양쪽에서 호출된다. }
  FResizeBorder := MulDiv(FResizeBorder, M, D);
  FCaptionBarHeight := MulDiv(FCaptionBarHeight, M, D);
  inherited;
end;

procedure TFramelessForm.CreateWnd;
begin
  inherited;
  SetupFrameless;
end;

procedure TFramelessForm.SetupFrameless;
var
  LMargins: TDwmMargins;
begin
  if not HandleAllocated then
    Exit;

  { 주의: 확장 폭은 <b>위쪽 1px</b> 만이다. 커스텀 캡션 창의 표준 레시피(MS 샘플)로,
    그림자와 DWM 합성을 그대로 얻으면서 시스템 프레임 렌더는 유지한다.

    -1(=전체 유리, 구형 Aero 방식)을 쓰면 창 전체가 유리가 되어 DWM 이
    <b>DWMWA_BORDER_COLOR 를 무시</b>하고 시스템 기본 테두리를 그린다 — 다크 테마인데
    Windows 가 라이트 모드면 테두리만 밝게(#D6D6D6) 남는다. }
  LMargins.LeftWidth := 0;
  LMargins.RightWidth := 0;
  LMargins.TopHeight := 1;
  LMargins.BottomHeight := 0;
  DwmExtendFrameIntoClientArea(Handle, LMargins);

  SetWindowPos(Handle, 0, 0, 0, 0, 0,
    SWP_FRAMECHANGED or SWP_NOMOVE or SWP_NOSIZE or SWP_NOZORDER or SWP_NOACTIVATE);

  { 주의: DWM 속성을 여기서 <b>다시</b> 건다. CreateWnd 는 inherited(=ApplyDwmTheme) 를 먼저 부르고
    그 다음 이 메서드를 부르는데, DwmExtendFrameIntoClientArea + SWP_FRAMECHANGED 로 프레임을
    다시 만들면 앞서 지정한 테두리색이 시스템 기본값으로 돌아간다. 그래서 Windows 가 라이트
    모드일 때 다크 테마 폼에 <b>흰색 테두리</b>가 남았다(리뷰 463).
    테마를 바꾸면 ThemeChanged → ApplyDwmTheme 로 고쳐졌기 때문에, 시작부터 다크로 뜬
    경우에만 증상이 보여 재현 조건이 헷갈렸다. }
  ApplyDwmTheme;
end;

function TFramelessForm.WantsDialogTitleBar: Boolean;
begin
  Result := False;
end;

function TDialog.WantsDialogTitleBar: Boolean;
begin
  { 언제나 대화상자다 — 테두리 값과 상관없이(창 안에 띄우면 이 길을 타지 않는다) }
  Result := ParentWindow = 0;
end;

procedure TFramelessForm.BuildFramelessUI(AResizeBorder: Integer);
begin
  if FPanelMain <> nil then
    Exit;

  { 캡션바 — 1px 마진으로 폼 배경(=테두리색) 노출 }
  FCaptionBar := TCaptionBar.Create(Self);
  FCaptionBar.Parent := Self;
  FCaptionBar.Align := alTop;
  FCaptionBar.AlignWithMargins := True;
  FCaptionBar.Margins.SetBounds(1, 1, 1, 0);
  FCaptionBar.Height := FCaptionBarHeight;

  FCaptionBar.BtnClose.OnAction :=
    procedure
    begin
      Close;
    end;

  { 커스텀 버튼 컬렉션 주입 }
  FCaptionBar.HostButtons := CaptionButtons;
  FCaptionBar.OnHostButtonClick := HostButtonClick;

  { 초기 Caption 동기 — 디자인/생성 시점에 이미 설정된 Caption 반영 }
  FCaptionBar.Title := DisplayTitle;

  { 콘텐츠 패널 }
  FPanelMain := TPanel.Create(Self);
  FPanelMain.Parent := Self;
  { 폼의 글꼴이 판을 지나 ParentFont 인 자식에게 간다 }
  FPanelMain.ParentFont := True;
  FPanelMain.Align := alClient;
  FPanelMain.AlignWithMargins := True;
  FPanelMain.Margins.SetBounds(1, 0, 1, 1);
end;

procedure TFramelessForm.UpdateFrameMargins;
begin
  if ContentPanel = nil then
    Exit;

  { 주의: 안쪽 1px 여백(=폼 배경색이 비쳐 보이던 테두리)을 두지 않는다.
    창 테두리는 DWM 이 그리는 1px 하나뿐이어야 한다(ApplyDwmTheme 가 테마색으로 지정).

    그 안쪽에 사각형 1px 을 하나 더 그리면,
      - DWM 테두리는 <b>둥근 모서리</b>(DWMWA_WINDOW_CORNER_PREFERENCE)인데
        안쪽 여백은 <b>직각</b>이라 모서리에서 두 테두리가 어긋나 보이고,
      - 두 테두리가 서로 다른 토큰을 써 색까지 다르다.
    Windows 11 표준 창은 테두리가 하나다 — 그쪽에 맞춘다.

    주의: <b>단, 그 하나는 Windows 11 에서만 그려진다.</b> <c>DWMWA_BORDER_COLOR</c> 는
    빌드 22000 미만에서 <b>조용히 무시</b>되므로, Win10 에서는 이 여백까지 없애면
    <b>테두리가 하나도 없는 창</b>이 된다 — 밝은 바탕화면 위에서 창의 경계가 사라진다
    그래서 <b>DWM 이 못 그리는 곳에서만</b> 1px 여백을 둔다.
    주의: 위의 두 가지 반대 이유는 Win10 에 해당하지 않는다: 그쪽 창은 <b>모서리가 직각</b>이라
    어긋날 것이 없고, 그려지는 테두리가 이 하나뿐이라 색이 갈릴 일도 없다. }
  if DwmBorderColorSupported then
  begin
    CaptionBar.Margins.SetBounds(0, 0, 0, 0);
    ContentPanel.Margins.SetBounds(0, 0, 0, 0);

    Exit;
  end;

  { 주의: 크기를 바꿀 수 있는 창은 좌·우·아래가 운영체제 프레임이라(WMNCCalcSize) Win10 에서도 그 세 변의 테두리를
    운영체제가 그린다 — 안쪽 1px 를 또 두면 두 줄이 된다. 프레임이 없는 위쪽만 남긴다. }
  if IsSizableFrame then
  begin
    CaptionBar.Margins.SetBounds(0, 1, 0, 0);
    ContentPanel.Margins.SetBounds(0, 0, 0, 0);

    Exit;
  end;

  CaptionBar.Margins.SetBounds(1, 1, 1, 0);
  ContentPanel.Margins.SetBounds(1, 0, 1, 1);
end;

function TFramelessForm.TryCaptionButtonScreenPos(AItem: TCaptionButtonItem; out APos: TPoint): Boolean;
begin
  APos := Point(0, 0);
  Result := FCaptionBar <> nil;

  if Result then
  begin
    APos := FCaptionBar.ClientToScreen(Point(AItem.FRect.Left, AItem.FRect.Bottom));
  end;
end;

procedure TFramelessForm.SetBorderIcons(AValue: TBorderIcons);
begin
  var Changes := AValue <> BorderIcons;
  inherited;
  if Changes then
    ShowWindowButtons;
end;

procedure TFramelessForm.BorderStyleChanged;
begin
  inherited;
  ShowWindowButtons;
end;

procedure TFramelessForm.ShowWindowButtons;
begin
  if FCaptionBar = nil then
    Exit;

  { 대화상자·도구 창 테두리에는 닫기 단추뿐이고, 시스템 메뉴가 없으면 단추가 하나도 없다 }
  var Any := biSystemMenu in BorderIcons;
  var More := Any and not (BorderStyle in [bsDialog, bsToolWindow, bsSizeToolWin]);
  FCaptionBar.ShowWindowButtons(Any, More and (biMinimize in BorderIcons), More and (biMaximize in BorderIcons));
end;

procedure TFramelessForm.InvalidateCaptionBar;
begin
  if FCaptionBar <> nil then
  begin
    FCaptionBar.Invalidate;
  end;
end;

procedure TFramelessForm.SetCaptionStyleClass(const AValue: string);
begin
  if FCaptionBar <> nil then
  begin
    FCaptionBar.StyleClass := AValue;
  end;
end;

procedure TFramelessForm.WMNCCalcSize(var AMessage: TWMNCCalcSize);
var
  LBorder: Integer;
begin
  if AMessage.CalcValidRects then
  begin
    if IsZoomed(Handle) then
    begin
      // 최대화 창이 넘치는 폭은 그 모니터의 DPI 기준이다 — 시스템 DPI 값을 쓰면 다른 배율 모니터에서 어긋난다.
      LBorder := GetSystemMetricsForDpi(SM_CXFRAME, CurrentPPI) + GetSystemMetricsForDpi(SM_CXPADDEDBORDERWINDOW, CurrentPPI);
      Inc(AMessage.CalcSize_Params.rgrc[0].Left, LBorder);
      Inc(AMessage.CalcSize_Params.rgrc[0].Top, LBorder);
      Dec(AMessage.CalcSize_Params.rgrc[0].Right, LBorder);
      Dec(AMessage.CalcSize_Params.rgrc[0].Bottom, LBorder);
    end
    else
    if IsSizableFrame then
    begin
      { 주의: <b>좌·우·아래는 운영체제 프레임을 그대로 둔다</b> — Windows 10/11 의 그 세 변은
        <b>보이지 않는 크기 조절 테두리</b>라, 창 <b>바깥</b> 몇 픽셀에서 운영체제가 직접 크기 조절을 맡는다.
        위쪽만 클라이언트로 되돌려 캡션바를 앱이 그린다(Windows Terminal 의 커스텀 캡션과 같은 방식).
        클라이언트가 창 전체면 크기 조절 띠가 클라이언트 <b>안쪽</b>에 온다 — SC 컨트롤은 그 띠에서
        판정을 폼에 넘기지만(TCustomControl.WMNCHitTest) WebView2 같은 <b>비-SC 자식 창</b>은 넘기지 않아,
        앱이 가장자리에 빈 여백을 두어야 한다.
        주의: 위쪽 크기 조절은 지금처럼 캡션바 띠(WMNCHitTest)가 맡는다 — 캡션바는 SC 컨트롤이다. }
      var LTop := AMessage.CalcSize_Params.rgrc[0].Top;

      DefWindowProc(Handle, WM_NCCALCSIZE, WPARAM(True), LPARAM(AMessage.CalcSize_Params));
      AMessage.CalcSize_Params.rgrc[0].Top := LTop;
    end;

    AMessage.Result := 0;
  end
  else
    inherited;
end;

function TFramelessForm.IsSizableFrame: Boolean;
begin
  { 고정 크기 창(bsSingle·bsDialog 따위)은 운영체제가 <b>보이는</b> 얇은 테두리를 그릴 수 있어
    클라이언트가 창 전체다 — 보이지 않는 크기 조절 테두리는 크기를 바꿀 수 있는 창에만 뜻이 있다. }
  Result := BorderStyle in [bsSizeable, bsSizeToolWin];
end;

procedure TFramelessForm.CaptionChanged;
begin
  inherited;
  if FCaptionBar <> nil then
  begin
    FCaptionBar.Title := DisplayTitle;
  end;
end;

procedure TFramelessForm.TitleChanged;
begin
  inherited;

  if FCaptionBar <> nil then
  begin
    FCaptionBar.Title := DisplayTitle;
  end;
end;

procedure TFramelessForm.WMActivate(var AMessage: TWMActivate);
begin
  inherited;
  var LPopupOpen := HasActivePopup or HasActivePopupControl or HasActiveModalDialog;
  { 포커스를 이 창에 둔 채 뜬 목록은 활성화가 다른 창으로 가면 닫는다 }
  if (AMessage.Active = WA_INACTIVE) and ClosePopupsOnDeactivate(AMessage.ActiveWindow) then
    LPopupOpen := False;
  if FCaptionBar <> nil then
  begin
    if (AMessage.Active = WA_INACTIVE) and LPopupOpen then
      Exit;
    FCaptionBar.Active := AMessage.Active <> WA_INACTIVE;
  end;

  { 테두리도 따라간다 — 캡션만 바뀌면 캡션이 가려진 창은 어느 쪽이 활성인지 알 수 없다 }
  var LInactive := (AMessage.Active = WA_INACTIVE) and not LPopupOpen;
  if LInactive <> FWindowInactive then
  begin
    FWindowInactive := LInactive;
    ApplyDwmTheme;
  end;
end;

function TFramelessForm.DwmBorderColor: TColor;
begin
  if FWindowInactive then
    Result := ThemeColorOr('window.border.inactive', Theme('border.subtle'))
  else
    Result := ThemeColorOr('window.border.active', Theme('border.strong'));
end;

procedure TFramelessForm.WMNCActivate(var AMessage: TWMNCActivate);
begin
  { 메뉴/팝업이 열린 동안 DWM 이 메인 폼을 inactive 로 다시 그리는 것을 차단.
    팝업이 SetForegroundWindow 로 포커스를 가져갈 때 메인 폼은 WM_NCACTIVATE(FALSE)
    를 받아 그림자/캡션이 dim 처리되어 메뉴 간 이동 시 깜빡임으로 보임. 팝업이
    살아 있는 동안에는 강제로 active 상태로 유지. }
  if (not AMessage.Active) and (HasActivePopup or HasActivePopupControl or HasActiveModalDialog) then
  begin
    AMessage.Active := True;
    AMessage.Result := DefWindowProc(Handle, WM_NCACTIVATE, 1, 0);
    Exit;
  end;
  inherited;
end;

procedure TFramelessForm.WMNCHitTest(var AMessage: TWMNCHitTest);
var
  LDefResult: LRESULT;
  LWinRect: TRect;
  LX, LY, LW, LH: Integer;
begin
  LDefResult := DefWindowProc(Handle, WM_NCHITTEST, 0,
    MakeLParam(Word(AMessage.XPos), Word(AMessage.YPos)));

  if (LDefResult >= HTLEFT) and (LDefResult <= HTBOTTOMRIGHT) then
  begin
    AMessage.Result := LDefResult;
    Exit;
  end;

  if not IsZoomed(Handle) then
  begin
    GetWindowRect(Handle, LWinRect);
    LX := AMessage.XPos - LWinRect.Left;
    LY := AMessage.YPos - LWinRect.Top;
    LW := LWinRect.Right - LWinRect.Left;
    LH := LWinRect.Bottom - LWinRect.Top;

    if LY < FResizeBorder then
    begin
      if LX < FResizeBorder * 2 then AMessage.Result := HTTOPLEFT
      else if LX >= LW - FResizeBorder * 2 then AMessage.Result := HTTOPRIGHT
      else
      begin
        AMessage.Result := HTTOP;
      end;

      Exit;
    end;

    if LY >= LH - FResizeBorder then
    begin
      if LX < FResizeBorder * 2 then AMessage.Result := HTBOTTOMLEFT
      else if LX >= LW - FResizeBorder * 2 then AMessage.Result := HTBOTTOMRIGHT
      else
      begin
        AMessage.Result := HTBOTTOM;
      end;

      Exit;
    end;

    if LX < FResizeBorder then begin AMessage.Result := HTLEFT; Exit; end;
    if LX >= LW - FResizeBorder then begin AMessage.Result := HTRIGHT; Exit; end;
  end;

  if CaptionBar <> nil then
  begin
    GetWindowRect(Handle, LWinRect);
    LY := AMessage.YPos - LWinRect.Top;
    if LY < FResizeBorder + CaptionBarHeight then
    begin
      { 주의: <b>캡션바가 보이면 그 띠는 클라이언트다.</b> 캡션바는 창 없는 컨트롤이라 여기서 HTCAPTION 을 내면
        마우스가 캡션바에 가지 않는다 — 최소화·최대화·닫기와 앱이 더한 단추가 눌리지 않고 어디를 눌러도 창이 끌렸다.
        끌기와 두 번 누르기는 캡션바가 직접 한다(TCaptionBar.MouseDown). 제 창을 가진 컨트롤이던 때에는
        그 창이 판정을 가져가 이 줄에 오지 않았다. }
      if CaptionBar.Visible then
        AMessage.Result := HTCLIENT
      else
        AMessage.Result := HTCAPTION;
      Exit;
    end;
  end;

  AMessage.Result := HTCLIENT;
end;

procedure TFramelessForm.WMSize(var AMessage: TWMSize);
begin
  inherited;
  UpdateFrameMargins;
  if CaptionBar <> nil then
  begin
    { 리사이즈로 넓어진 캡션 영역이 다시 그려지지 않아 뒤가 비치는 것을 막는다 —
      WS_EX_COMPOSITED/DoubleBuffered 는 깜빡임만 줄일 뿐 redraw 누락은 못 메운다.
      캡션바 전체를 무효화해 새 영역을 다시 그린다. }
    CaptionBar.Invalidate;
    CaptionBar.BtnMaximize.Invalidate;   // 최대화/복원 아이콘 상태 갱신
  end;
end;

{$ENDREGION}

{$REGION 'TForm'}
function TForm.CaptionHeightPx: Integer;
begin
  { OS 캡션 논리 높이 — DPI 스케일.
    SM_CYCAPTION 은 비-프레임 캡션 높이. 프레임 두께(SM_CYSIZEFRAME + SM_CXPADDEDBORDER) 포함. }
  // 주의: GetSystemMetrics 는 이미 <b>시스템 DPI</b> 로 올린 값이다 — 거기에 PPI/96 을 또 곱하면 주 모니터가
  //   150% 인 PC 에서 캡션 예약이 2.25배가 된다. 이 창의 DPI 로 직접 묻는다(DefWindowProc 와 같은 기준).
  Result := GetSystemMetricsForDpi(SM_CYCAPTION, FCurrentPPI)
    + GetSystemMetricsForDpi(SM_CYSIZEFRAME, FCurrentPPI) + GetSystemMetricsForDpi(SM_CXPADDEDBORDER, FCurrentPPI);
end;

function TForm.ResizeBorderTop: Integer;
begin
  { 상단 리사이즈 테두리 높이(DPI 스케일) — SM_CYSIZEFRAME + SM_CXPADDEDBORDER }
  Result := GetSystemMetricsForDpi(SM_CYSIZEFRAME, FCurrentPPI) + GetSystemMetricsForDpi(SM_CXPADDEDBORDER, FCurrentPPI);
end;

procedure TForm.SetEmbedded(const AValue: Boolean);
begin
  if FEmbedded = AValue then
  begin
    Exit;
  end;

  FEmbedded := AValue;

  { 스타일이 바뀌었으므로 핸들이 이미 있으면 재생성해 CreateParams 를 다시 적용한다.
    (핸들 생성 전이면 다음 생성 때 반영되므로 아무 동작 없음.) }
  if HandleAllocated then
  begin
    RecreateWnd;
  end;
end;

function TForm.UsesNativeFrame: Boolean;
begin
  { 임베드 모드: OS 캡션·테두리 없는 순수 자식 콘텐츠 }
  Result := not FEmbedded;
end;

procedure TForm.InitializeNewForm;
begin
  inherited;
  Position := poScreenCenter;
  { OS 캡션/테두리 사용 — ContentPanel(FPanelMain)/가짜 캡션바 미생성.
    클라이언트는 WMNCCalcSize 로 캡션 아래로 분리된 순수 영역(디자이너에서 직접 배치). }
end;

procedure TForm.CaptionButtonsChanged;
begin
  { TForm 은 OS 네이티브 캡션이라 커스텀 캡션 버튼을 표시할 경로가 없다(클래스 remarks
    참조). 조용히 사라지게 두면 "버튼을 넣었는데 안 보인다"가 재발한다 — 한 번은 알린다. }
  if (not FCaptionButtonsWarned) and (CaptionButtons <> nil) and (CaptionButtons.Count > 0) then
  begin
    FCaptionButtonsWarned := True;
    TLog.Instance.Warn(SRes(@SFormCaptionButtonsUnsupportedFormat, [Name]), 'Form');
  end;
end;

{$ENDREGION}

{$REGION 'TDialog'}
constructor TDialog.Create(AOwner: TComponent);
begin
  inherited;

  { 주의: <c>CreateNew</c> 는 여기서 <c>ApplyFormTheme</c> 을 부르지만 이쪽(<c>.dfm</c> 경로)에서는
    부르지 않는다 — 이 시점에는 <b>폼이 자기 자식을 아직 만들지 않았다</b>. 자식을 다 만든 뒤에
    파생 클래스가 직접 부른다(그렇게 하지 않으면 배경만 바뀌고 자식은 옛 색을 캐시한 채
    남는다 — 그래픽 라벨이 통째로 안 보일 수 있다). }
end;

constructor TDialog.CreateNew(AOwner: TComponent; Dummy: Integer);
begin
  inherited;

  ApplyFormTheme;
end;

procedure TReadyDialog.InitializeNewForm;
begin
  inherited;
  KeyEntry := keOff;
end;

procedure TDialog.InitializeNewForm;
begin
  inherited;
  { 창을 만들기 전에, 폼 파일을 읽기 전에 — 뒤에 정하면 창을 다시 만들고 폼 파일의 값을 덮는다 }
  PopupMode := pmExplicit;
  Visible := False;
  Position := poDesigned;
  Left := -10000;
  Top := -10000;
  FContentPadding := 8;
  FTimeoutResult := TD_TIMEOUT;

  { 표준 OS 캡션바 사용 — 가짜 캡션바(FCaptionBar)는 생성하지 않는다(nil 유지).
    BuildFramelessUI 대신 콘텐츠 패널(FPanelMain)만 생성. }
  FPanelMain := TPanel.Create(Self);
  FPanelMain.Parent := Self;
  { 폼의 글꼴이 판을 지나 ParentFont 인 자식에게 간다 }
  FPanelMain.ParentFont := True;
  FPanelMain.Align := alClient;

  SetContentPadding(FContentPadding);
end;

procedure TDialog.SetContentPadding(AValue: Integer);
begin
  FContentPadding := AValue;
  if ContentPanel <> nil then
  begin
    { Margins = 1px 테두리만, Padding = 내부 여백 (bg 색 유지) }
    var LB := DIALOG_BORDER;
    ContentPanel.Margins.SetBounds(LB, 0, LB, LB);
    // 주의: ContentPadding 은 96DPI 논리값이다(푸터도 그렇게 읽는다). 이미 배율에 올라간 창에서 바꾸면
    //   그대로 넣은 값이 1배로 남는다. 생성 중에는 CurrentPPI 가 96 이라 뒤따르는 스케일과 겹치지 않는다.
    var LPad := MulDiv(AValue, CurrentPPI, 96);
    ContentPanel.Padding.SetBounds(LPad, LPad, LPad, LPad);
  end;

  { 주의: <b>푸터에게 알려 준다.</b> 단추 줄은 이 값에 맞춰 좌우 여백을 잡는데
    (<c>TDialogFooter.SideMargin</c>), 푸터는 <c>ContentPanel</c> 의 형제라
    <b>패딩이 바뀐 것을 알 길이 없다</b>. 안 알리면 나중에 값을 바꾼 대화상자에서만
    <b>단추가 본문과 어긋난 채로 남는다</b> — 만들 때 정한 것은 맞는데 바꾼 것만
    안 맞으니 원인을 찾기 어렵다. }
  for var I := 0 to ControlCount - 1 do
  begin
    if Controls[I] is TDialogFooter then
    begin
      TDialogFooter(Controls[I]).Relayout;
    end;
  end;
end;

procedure TDialog.SetTitle(const ATitle: string);
begin
  { TDialog 는 OS 표준 캡션바를 사용 — Caption 에 반영. }
  Caption := ATitle;
end;

procedure TDialog.CreateParams(var Params: TCreateParams);
begin
  { 주의: <c>PopupParent</c> 는 <b>핸들이 없을 때</b>, 여기서 세운다. 대개 핸들은 생성 중(
    <c>CreateControls</c> 의 자식 배치)에 이미 만들어지므로, <c>ShowModal</c> 에서 처음 대입하면
    VCL 세터가 <c>RecreateWnd</c> 로 창을 <b>부수고 다시 만든다</b>(띄울 때마다 1회).
    여기는 핸들을 만들기 직전이라 세터가 다시 만들지 않는다.
    부른 쪽이 지정한 값과 구분하려고 <c>FAutoPopupParent</c> 에 적어 둔다 — 생성 뒤 다른 창에서
    띄우면 <c>ResolveHostForm</c> 이 이 값을 건너뛰고 <b>그때의</b> 주인을 고른다. }
  if (not HandleAllocated) and (not (csDesigning in ComponentState)) and (Parent = nil)
    and (ParentWindow = 0) then
  begin
    var LAutoHost := ResolveHostForm;
    if Assigned(LAutoHost) and (LAutoHost <> Self) and LAutoHost.HandleAllocated
      and (PopupParent <> LAutoHost) then
    begin
      PopupParent := LAutoHost;
      FAutoPopupParent := LAutoHost;
    end;
  end;

  inherited;

  { 다이얼로그는 항상 고정 크기 — 최소/최대화 버튼 없이 닫기만 활성. 리사이즈
    스타일(WS_THICKFRAME)과 최소/최대 버튼 스타일(WS_MINIMIZEBOX/WS_MAXIMIZEBOX)을
    제거하고 WS_EX_DLGMODALFRAME 로 표준 다이얼로그 프레임을 부여한다.
    (다이얼로그는 언제나 고정 크기.) }
  Params.Style := (Params.Style or WS_CAPTION or WS_SYSMENU)
    and not (WS_THICKFRAME or WS_MINIMIZEBOX or WS_MAXIMIZEBOX);
  Params.ExStyle := Params.ExStyle or WS_EX_DLGMODALFRAME;

  { 주의: <b>주인 창은 <u>부른 창</u>이다.</b> 여기서 <c>Application.MainForm</c> 으로
    못박으면 어느 창에서 물어도 대화상자의 주인은 메인 폼이 되고, 대화상자가 뜨는
    순간 Windows 가 그 주인을 z-순서 위로 끌어올려 <b>메인 창이 앞으로 튀어나온다</b>.
    주의: <c>ShowModal</c> 에서 <c>PopupParent</c> 를 대입해도 늦다 — 그때는 창이 이미 만들어져
      있어 VCL 이 <c>RecreateWnd</c> 로 <b>부수고 다시 만들고</b>, 그 사이에 z-순서가 또
      흐트러진다. 주인은 <b>여기</b>, 창을 만들 때 정해야 한다. }
  var LHost := ResolveHostForm;
  if Assigned(LHost) and LHost.HandleAllocated then
  begin
    Params.WndParent := LHost.Handle;
  end;

  if not (Assigned(LHost) and LHost.HandleAllocated) and not Assigned(Application.MainForm) then
  begin
    // 주인 창이 없으면(메인 폼 전 로그인) 작업 표시줄에 선다 — 없으면 다른 창 뒤에 가려 찾을 길이 없다.
    Params.ExStyle := Params.ExStyle or WS_EX_APPWINDOW;
  end;
end;

procedure TDialog.CreateWnd;
begin
  inherited;
  { HWND_TOP으로 z-order 보정 (SWP_SHOWWINDOW 사용하지 않음 — 위치 설정 전 표시 방지) }
  if HandleAllocated then
  begin
    SetWindowPos(Handle, HWND_TOP, 0, 0, 0, 0,
      SWP_NOMOVE or SWP_NOSIZE or SWP_NOACTIVATE);
  end;
end;

{ 포커스 가능한 직계 자식을 가진 컨테이너 여부. 복합 컨트롤(TButtonEdit/
  TFileEdit 처럼 내부 FEdit 를 자식으로 두는 컨테이너)은 컨테이너 자신이
  TabStop 이어도 실제 입력은 내부 자식이 받는다. TAB 순회에서 컨테이너 자체에
  멈추면 "보이지 않는 정류장"이 생기므로, 자식이 순회되는 컨테이너는 제외한다. }
function HasFocusableChild(const AParent: TWinControl): Boolean;
begin
  Result := False;
  for var I := 0 to AParent.ControlCount - 1 do
  begin
    if AParent.Controls[I] is TWinControl then
    begin
      var LChild := TWinControl(AParent.Controls[I]);
      if LChild.TabStop and LChild.Visible and LChild.Enabled then
      begin
        Result := True;
        Exit;
      end;
    end;
  end;
end;

procedure TCustomForm.NavigateFocus(AForward: Boolean);
begin
  { Tab/Shift+Tab 이동을 GetTabOrderList(재귀 평탄 리스트) 기반으로 직접 처리.
    표준 SelectNext 는 내부적으로 GetTabControlList 의 컨테이너 필터를 거치는데,
    TGroupBox 같은 커스텀 컨테이너의 자식(라디오/체크박스)이 이 필터에서
    누락되어 TAB 순회에 잡히지 않는다. GetTabOrderList 는 모든 TWinControl
    후손을 평탄하게 모으므로 컨테이너 종류와 무관하게 전부 순회된다.
    주의: LAll 은 TList 로 남는다 — VCL 의 TWinControl.GetTabOrderList(List: TList) 가 받는다. }
  var LAll := TList.Create;
  var LTabs := TList<TWinControl>.Create;
  try
    GetTabOrderList(LAll);
    for var I := 0 to LAll.Count - 1 do
    begin
      var LCtrl := TWinControl(LAll[I]);
      { 포커스 가능한 자식을 가진 컨테이너는 제외 — 자식이 대신 순회된다 }
      if LCtrl.TabStop and LCtrl.CanFocus and not HasFocusableChild(LCtrl) then
      begin
        LTabs.Add(LCtrl);
      end;
    end;

    if LTabs.Count = 0 then
    begin
      Exit;
    end;

    var LIdx := LTabs.IndexOf(ActiveControl);
    if AForward then
    begin
      Inc(LIdx);
    end
    else
    begin
      Dec(LIdx);
    end;

    if LIdx < 0 then
    begin
      LIdx := LTabs.Count - 1;
    end;

    if LIdx >= LTabs.Count then
    begin
      LIdx := 0;
    end;

    LTabs[LIdx].SetFocus;
  finally
    LTabs.Free;
    LAll.Free;
  end;
end;

function TCustomForm.GetFieldKeys: TFieldKeys;
begin
  if not Assigned(FFieldKeys) then
  begin
    FFieldKeys := TFieldKeys.Create;
  end;

  Result := FFieldKeys;
end;

function TCustomForm.UsesKeyEntry: Boolean;
begin
  if FKeyEntry <> keApplication then
  begin
    Exit(FKeyEntry = keOn);
  end;

  var LOuter := InnermostForm(Parent);
  Result := if Assigned(LOuter) then LOuter.UsesKeyEntry else Application.KeyEntry;
end;

procedure TCustomForm.SetEnterMovesFocus(AValue: Boolean);
begin
  FKeyEntry := if AValue then keOn else keOff;
end;

function TCustomForm.OwnsFocusedKeys: Boolean;
begin
  var LAround := ActiveControl;
  Result := Assigned(LAround) and not (csDesigning in ComponentState);
  while Result and (LAround <> Self) do
  begin
    Result := not LAround.KeepsTab;
    LAround := LAround.Parent;
    if not Assigned(LAround) then
    begin
      Exit(False);
    end;
  end;
end;

function TCustomForm.FocusedEnterAction: TEnterAction;
begin
  Result := eaForm;
  var LAround := ActiveControl;
  while Assigned(LAround) and (LAround <> Self) and (Result = eaForm) do
  begin
    if LAround is TCustomControl then
    begin
      Result := TCustomControl(LAround).EnterAction;
    end;

    LAround := LAround.Parent;
  end;
end;

function TCustomForm.FindDefaultButton: TWinControl;

  function Find(AControl: Vcl.Base.Controls.TControl): TCustomButton;
  begin
    Result := nil;
    for var I := 0 to AControl.ChildCount - 1 do
    begin
      var LChild := AControl.Children[I];
      if (LChild is TCustomButton) and TCustomButton(LChild).IsEnterTarget then
      begin
        Exit(TCustomButton(LChild));
      end;

      Result := Find(LChild);
      if Assigned(Result) then
      begin
        Exit;
      end;
    end;
  end;

begin
  Result := Find(Self);
  if Assigned(Result) then
  begin
    Exit;
  end;

  { 폼 안에 앉힌 폼은 바깥 폼의 단추를 쓴다. MDI 자식은 아니다 — Tab 처럼 Enter 도 자식 밖으로 나가지 않는다 }
  var LAround := Parent;
  while Assigned(LAround) and not LAround.KeepsTab do
  begin
    if LAround is TCustomForm then
    begin
      Exit(TCustomForm(LAround).FindDefaultButton);
    end;

    LAround := LAround.Parent;
  end;
end;

function TCustomForm.EnterFromField(AControl: Vcl.Base.Controls.TControl): Boolean;
begin
  var LCode := AControl.Perform(WM_GETDLGCODE, 0, 0);
  if LCode and DLGC_WANTALLKEYS <> 0 then
  begin
    Exit(False);
  end;

  var LBack := GetKeyState(VK_SHIFT) < 0;
  if not LBack and not AControl.TakesEntry and
    (LCode and (DLGC_BUTTON or DLGC_DEFPUSHBUTTON or DLGC_UNDEFPUSHBUTTON) <> 0) then
  begin
    Exit(False);
  end;

  { 누르고 있는 Enter 로 칸들을 휩쓸고 지나가지 않는다 }
  Result := True;
  if Vcl.Base.Controls.KeyIsRepeated or not FinishFocusedEdit then
  begin
    Exit;
  end;

  { 확정하며 부른 OnChange 가 포커스를 옮겼으면 그 자리다 }
  if ActiveControl <> AControl then
  begin
    Exit;
  end;

  if not WindowControl.FocusNextEntry(LBack) and not LBack then
  begin
    { 포커스만 옮긴다 — 저장은 한 번 더 눌러야 한다. 누를 단추가 없으면 그대로 있는다 }
    var LButton := FindDefaultButton;
    if Assigned(LButton) then
    begin
      LButton.SetFocus;
      TCustomButton(LButton).HoldOff(TCustomButton.FOLLOWING_ENTER_MS);
    end;
  end;
end;

function TCustomForm.EntryKey(AKey: Word): Boolean;
begin
  Result := False;
  if ((AKey <> VK_RETURN) and (AKey <> VK_ESCAPE)) or not OwnsFocusedKeys then
  begin
    Exit;
  end;

  if AKey = VK_ESCAPE then
  begin
    { 이 칸이 명령을 막았으면 되돌리는 것이 먼저다. 취소 단추로 가면 화면을 버리지 않고는 빠져나갈 길이 없다 }
    var LAround := ActiveControl;
    var LRefused := Assigned(LAround) and (LAround = RefusedField);
    RefusedField := nil;
    if not UsesKeyEntry and not LRefused then
    begin
      Exit;
    end;

    while Assigned(LAround) and (LAround <> Self) do
    begin
      var LOuter := LAround.Parent;
      { 검색 상자처럼 글칸을 안에 둔 데이터 칸: 안쪽 글만 되돌리면 필드에는 고친 것으로 남아 다시 거절된다 }
      if (not Result or Assigned(LAround.ValueRestorer)) and LAround.TakeBackEdit then
      begin
        Result := True;
      end;

      LAround := LOuter;
    end;

    { 거절되며 셀 편집기가 이미 닫혔으면 되돌릴 글이 없다. 그래도 거절 다음의 첫 Esc 는 화면을 버리지 않는다 }
    Result := Result or LRefused;

    Exit;
  end;

  var LAction := FocusedEnterAction;
  if (LAction = eaButton) or ((LAction = eaForm) and not UsesKeyEntry) then
  begin
    Exit;
  end;

  { Ctrl+Enter 는 기본 단추의 것이다 — 다른 단추에 포커스가 있어도 }
  if GetKeyState(VK_CONTROL) < 0 then
  begin
    var LButton := FindDefaultButton;
    Result := Assigned(LButton);
    if Result then
    begin
      LButton.Perform(CM_DIALOGKEY, VK_RETURN, 0);
    end;

    Exit;
  end;

  Result := EnterFromField(ActiveControl);
end;

function TCustomForm.UnusedKey(AKey: Word): Boolean;
begin
  Result := False;
  if not UsesKeyEntry or not OwnsFocusedKeys or (InnermostForm(ActiveControl) <> Self) then
  begin
    Exit;
  end;

  { 격자의 칸을 고치는 편집기처럼 다른 컨트롤 안에서 일하는 칸은 그 컨트롤의 것이다 }
  var LFrom := ActiveControl;
  var LAround := LFrom.Parent;
  while Assigned(LAround) and (LAround <> Self) do
  begin
    if LAround.TabStop and LAround.CanFocus and not LAround.ArrowsLeave then
    begin
      Exit;
    end;

    LAround := LAround.Parent;
  end;

  { OnKeyDown 이 먼저 보고 쓰지 않은 Enter·Esc — 여느 칸에서 친 것과 같다 }
  if (AKey = VK_RETURN) or (AKey = VK_ESCAPE) then
  begin
    Exit(DialogKey(AKey));
  end;

  if FinishFocusedEdit and (ActiveControl = LFrom) then
  begin
    Result := WindowControl.FocusEntryBeside(AKey = VK_DOWN);
  end;
end;

procedure TCustomForm.CMDialogKey(var AMsg: TCMDialogKey);
begin
  if EntryKey(AMsg.CharCode) then
  begin
    AMsg.Result := 1;
    Exit;
  end;

  inherited;
end;

function HasCancelButton(AControl: Vcl.Base.Controls.TControl): Boolean;
begin
  Result := False;
  for var I := 0 to AControl.ChildCount - 1 do
  begin
    var LChild := AControl.Children[I];
    if ((LChild is TCustomButton) and TCustomButton(LChild).Cancel and LChild.CanFocus) or HasCancelButton(LChild) then
    begin
      Exit(True);
    end;
  end;
end;

procedure TDialog.CMDialogKey(var AMsg: TCMDialogKey);
begin
  if EntryKey(AMsg.CharCode) then
  begin
    AMsg.Result := 1;
  end
  else
  { KeyPreview 면 폼의 OnKeyDown·OnKeyPress 가 먼저 본다 — 아무도 쓰지 않으면 그때 닫힌다(UnusedEscape) }
  { Show 로 띄운 대화상자는 ModalResult 로 끝나지 않는다 — 취소·닫기 단추가 받는다(inherited) }
  if (AMsg.CharCode = VK_ESCAPE) and (fsModal in FormState) and not LooksAtEscape then
  begin
    ModalResult := mrCancel;
    AMsg.Result := 1;
  end
  else
  if AMsg.CharCode = VK_TAB then
  begin
    NavigateFocus(GetKeyState(VK_SHIFT) >= 0);
    AMsg.Result := 1;
  end
  else
  { Show 로 띄웠고 취소 단추도 없다: 띄운 쪽이 결과를 본다 }
  if (AMsg.CharCode = VK_ESCAPE) and not LooksAtEscape and not HasCancelButton(Self) then
  begin
    ModalResult := mrCancel;
    AMsg.Result := 1;
  end
  else
    inherited;
end;

procedure TDialog.WMStartUp(var AMessage: TMessage);
begin
  inherited;  { DoStartUp 실행 }

  { 키보드 우선 — 표시 시 포커스가 지정되지 않았으면 첫 TabStop 컨트롤을 선택.
    DoStartUp/생성자에서 ActiveControl 을 명시한 다이얼로그는 그대로 둔다(무영향). }
  if HandleAllocated and (ActiveControl = nil) then
  begin
    try
      SelectFirst;
    except
      { fail-safe: 포커스 가능한 컨트롤이 없거나 표시 타이밍 경합 — 무시 }
    end;

    // 주의: SelectFirst 도 VCL 기록만 바꾸고 끝날 수 있다 — 실제 포커스를 한 번 더 맞춘다.
    SyncKeyboardFocus;
  end;
end;

function TDialog.ResolveHostForm: TCustomWinForm;
begin
  { 주의: 고르는 차례: 명시된 HostForm → 이미 지정된 PopupParent → DialogOwner(활성 모달 → 호스트 창 → 메인 폼).
    창이 하나뿐인 앱에서는 호스트 창 = 메인 폼이라 메인 폼 가운데에 뜬다. }
  if Assigned(FHostForm) then
  begin
    Exit(FHostForm);
  end;

  // 우리가 CreateParams 에서 스스로 세운 값은 「지정」이 아니다 — 띄우는 시점의 활성 폼을 다시 본다.
  if Assigned(PopupParent) and (PopupParent <> FAutoPopupParent) then
  begin
    Exit(PopupParent);
  end;

  Result := DialogOwner(Self);
end;

function TDialog.ShowModal: Integer;
begin
  { ModalInside = miInside 로 청한 대화상자만 지금 활성 창 <b>안에</b> 띄운다(Vcl.Base.Forms.TForm.ModalHost —
    기본은 제 창). 그때는 제 창이 없으니 주인 창·배율·가운데 맞추기(아래)를 하지 않는다 — 그것들은 창을 먼저
    만들어 버린다. }
  if Assigned(ModalHost) then
  begin
    ReleaseCapture;
    Inc(GModalDialogCount);
    try
      Result := inherited ShowModal;
    finally
      Dec(GModalDialogCount);
      FShownModal := False;
      EndCountdown;
    end;
    Exit;
  end;

  { 주의: <b>PopupParent 를 메인 폼으로 <u>덮어쓰지</u> 않는다.</b> 창을 여럿 띄우고
    각 창을 바탕화면 소속으로 두는 앱(MainFormOnTaskBar=False)에서는, 소유된 창이
    <b>주인 위에만</b> 있으면 되므로 대화상자가 <b>부른 창 뒤로 숨는다</b> — 모달이라
    입력은 막혀 있는데 물음은 안 보여, 사용자에게는 앱이 멈춘 것으로 읽힌다.
    자리도 엉뚱해진다(두 번째 모니터에서 물었는데 답은 첫 모니터에 뜬다). }
  PopupParent := ResolveHostForm;
  // 이제부터는 지정된 값이다 — 다음 ShowModal 은 같은 주인을 쓴다.
  FAutoPopupParent := nil;
  // 제 제목 줄을 먼저 — 가운데 자리는 그것까지 더한 크기로 잰다.
  EnsureDialogTitleBar;
  AlignToHostDpi;
  CenterOnHostForm;

  { ※주인 창은 대개 <c>CreateParams</c> 가 핸들을 만들 때 이미 <c>PopupParent</c> 로 세워 두어
    여기 대입은 같은 값이라 아무 일도 하지 않는다. 주의: 값이 <b>다르면</b>(만든 뒤 다른 창에서
    띄웠거나 <c>HostForm</c> 을 나중에 정했으면) VCL 세터가 <c>RecreateWnd</c> 로 창을 다시
    만든다 — 주인을 바꾸는 길이 그것뿐이라 그때는 감수한다.
    주의: <c>Application.NormalizeTopMosts</c> 를 부르지 않는다 — 그것은 「항상 위」 창을
      <c>HWND_NOTOPMOST</c> 로 내리는데, 그 호출은 창을 <b>일반 창 가운데 맨 앞</b>으로
      끌어올린다. 가리려던 창을 되레 앞으로 내보내는 셈이다. }

  { 모달이 떠 있는 동안 메인 폼 NC 가드(WMActivate/WMNCActivate)가 active 를
    유지하도록 카운터 증가 — 다이얼로그가 닫힐 때 테두리 재도색 깜빡임 방지. }
  { 주의: <b>웹뷰(Chromium) 입력칸에서 글을 치다 뜬 모달은 포인터가 사라진다.</b> 웹뷰는 입력 중 포인터를 감추고
    마우스 캡처를 쥐고 있어, 그대로 모달 창이 뜨면 창 위에서도 포인터가 안 보인다(AI 채팅의 「도구 서버를 켤까요?」
    따위). 대화상자마다 고칠 일이 아니라 <b>모달이 뜨는 길목</b>에서 캡처를 풀고 화살표를 세운다. }
  ReleaseCapture;
  Winapi.Windows.SetCursor(LoadCursor(0, IDC_ARROW));

  Inc(GModalDialogCount);
  try
    Result := inherited ShowModal;
  finally
    Dec(GModalDialogCount);
    FShownModal := False;
    EndCountdown;
  end;
end;

threadvar
  { 이 스레드에서 세고 있는 대화상자 — 나중에 시작한 것부터(FOuterCounting 으로 잇는다) }
  GCounting: TDialog;

{ 사용자가 AWindow 에서 키나 단추를 눌렀다(Vcl.Base.Forms.UserInputHook): 그 대화상자는 더 세지 않는다. }
procedure StopCountdownsAt(AWindow: HWND);
begin
  var LDialog := GCounting;
  while Assigned(LDialog) do
  begin
    var LOuter := LDialog.FOuterCounting;
    if LDialog.InputIsHere(AWindow) then
    begin
      LDialog.EndCountdown;
    end;
    LDialog := LOuter;
  end;
end;

{ AParent 아래의 보이는 컨트롤 가운데 AWanted 가 고른 첫째. }
function FindShown(AParent: Vcl.Base.Controls.TControl;
  const AWanted: TFunc<Vcl.Base.Controls.TControl, Boolean>): Vcl.Base.Controls.TControl;
begin
  for var I := 0 to AParent.ChildCount - 1 do
  begin
    var LChild := AParent.Children[I];
    if not LChild.OwnVisible then
    begin
      Continue;
    end;

    if AWanted(LChild) then
    begin
      Exit(LChild);
    end;

    Result := FindShown(LChild, AWanted);
    if Assigned(Result) then
    begin
      Exit;
    end;
  end;

  Result := nil;
end;

destructor TDialog.Destroy;
begin
  { 이벤트 안에서 해제돼도 타이머와 목록에 이 창이 남지 않는다 }
  EndCountdown;
  inherited;
end;

procedure TDialog.SetTimeout(AValue: Integer);
begin
  FTimeout := AValue;
  if FShownModal then
  begin
    EndCountdown;
    BeginCountdown;
  end;
end;

procedure TDialog.BeginCountdown;
begin
  if (FTimeout <= 0) or (csDesigning in ComponentState) or Assigned(FCountTimer) then
  begin
    Exit;
  end;

  FTimedOut := False;
  var LWindow := WindowControl;
  FCountScope := if Assigned(LWindow) then LWindow.ModalScope else nil;
  FOuterCounting := GCounting;
  GCounting := Self;
  FCountTimer := TTimer.Create(nil);
  FCountTimer.Interval := CountdownFirstInterval;
  FCountTimer.OnTimer := CountdownTick;
  FCountdown.Start(FTimeout);
  FCountShown := FCountdown.Text;
  ShowCountdown(FCountShown);
end;

procedure TDialog.EndCountdown;
begin
  if not Assigned(FCountTimer) then
  begin
    Exit;
  end;

  FreeAndNil(FCountTimer);
  FTimedOut := False;

  if GCounting = Self then
  begin
    GCounting := FOuterCounting;
  end
  else
  begin
    var LInner := GCounting;
    while Assigned(LInner) do
    begin
      if LInner.FOuterCounting = Self then
      begin
        LInner.FOuterCounting := FOuterCounting;
        Break;
      end;
      LInner := LInner.FOuterCounting;
    end;
  end;
  FOuterCounting := nil;

  if not (csDestroying in ComponentState) then
  begin
    ShowCountdown('');
  end;
end;

function TDialog.CountdownBlocked: Boolean;
begin
  var LWindow := WindowControl;
  if not Assigned(LWindow) or (LWindow.Handle = 0) then
  begin
    Exit(True);
  end;

  { 모달 창은 다른 창을 못 쓰게 한다(우리 것도 Windows 의 것도). 창 안에 뜨는 것은 그 창의 ModalScope 를 가져간다. }
  if not IsWindowEnabled(GetAncestor(LWindow.Handle, GA_ROOT)) or (LWindow.ModalScope <> FCountScope) then
  begin
    Exit(True);
  end;

  { 폼 안 대화상자(TInlineDialog) }
  Result := Assigned(FindShown(Self,
    function(AControl: Vcl.Base.Controls.TControl): Boolean
    begin
      Result := Supports(AControl, IModalScope);
    end));
end;

procedure TDialog.CountdownTick(ASender: TObject);
begin
  FCountdown.Poll(CountdownBlocked);

  { 주의: 이미 닫히기로 정해졌으면(사용자가 눌렀다) 손대지 않는다 — 고른 값이 시간 초과 값으로 바뀐다. }
  if FCountdown.Paused or FTimedOut or (ModalResult <> mrNone) then
  begin
    Exit;
  end;

  var LRemaining := FCountdown.Remaining;
  if LRemaining = 0 then
  begin
    FTimedOut := True;
    { 코드가 펼쳐 둔 목록·메뉴는 제 루프로 돈다 — 그것이 끝나야 이 창의 루프가 결과를 본다 }
    CloseUnrelatedPopups(nil);
    CloseAllBarPopups;
    ModalResult := if FTimeoutResult = mrNone then TD_TIMEOUT else FTimeoutResult;
    Exit;
  end;

  FCountTimer.Interval := Min(CountdownInterval, LRemaining);

  var LText := FCountdown.Text;
  if LText <> FCountShown then
  begin
    FCountShown := LText;
    ShowCountdown(LText);
  end;
end;

function TDialog.ModalCloseQuery: Boolean;
begin
  Result := False;
  try
    Result := inherited ModalCloseQuery;
  finally
    if FTimedOut and not Result then
    begin
      EndCountdown;
    end;
  end;
end;

procedure TDialog.WMEnable(var AMessage: TMessage);
begin
  inherited;

  { 모달이 위에 뜨는 때와 닫히는 때를 바로 안다 — 틱 사이에 뜨고 닫혀도 그 시간은 세지 않는다 }
  if not Assigned(FCountTimer) then
  begin
    Exit;
  end;

  if AMessage.WParam = 0 then
  begin
    FCountdown.Pause;
  end
  else
  begin
    FCountdown.Resume;
  end;
end;

function TDialog.InputIsHere(AWindow: HWND): Boolean;
begin
  if CountdownBlocked then
  begin
    Exit(False);
  end;

  { 이 대화상자가 맨 위의 모달이면 열려 있는 목록·메뉴는 여기서 연 것이다(제 창으로 뜨고, 주인 창이 없을 수 있다) }
  var LRoot := GetAncestor(AWindow, GA_ROOT);
  var LForm := Vcl.Base.Forms.FormOfWindow(LRoot);
  if (LForm is TPopupControl) or IsBarPopup(LForm) then
  begin
    Exit(True);
  end;

  var LMine := GetAncestor(WindowControl.Handle, GA_ROOT);
  while LRoot <> 0 do
  begin
    if LRoot = LMine then
    begin
      Exit(True);
    end;
    LRoot := GetWindow(LRoot, GW_OWNER);
  end;

  Result := False;
end;

procedure TDialog.ShowCountdown(const AText: string);
begin
  var LFooter := TDialogFooter(FindShown(Self,
    function(AControl: Vcl.Base.Controls.TControl): Boolean
    begin
      Result := AControl is TDialogFooter;
    end));

  if Assigned(LFooter) and LFooter.ShowCountdown(AText) then
  begin
    ShowInTitle('');
  end
  else
  begin
    ShowInTitle(AText);
  end;
end;

procedure TDialog.ShowInTitle(const AText: string);
begin
  { 그사이 앱이 제목을 바꿨으면 그것이 새 제목이다 }
  if (FTitleShown <> '') and (Caption <> FTitleShown) then
  begin
    FTitleShown := '';
  end;

  if AText = '' then
  begin
    if FTitleShown <> '' then
    begin
      Caption := FTitleBefore;
    end;
    FTitleShown := '';
  end
  else
  begin
    if FTitleShown = '' then
    begin
      FTitleBefore := Caption;
    end;
    FTitleShown := if FTitleBefore = '' then AText else FTitleBefore + ' - ' + AText;
    Caption := FTitleShown;
  end;

  { 창 안에 뜬 대화상자의 제목은 그것을 담은 틀이 그린다 }
  if Assigned(Parent) then
  begin
    Parent.Invalidate;
  end;
end;

procedure TDialog.CenterOnMainForm;
begin
  // 이름만 남긴다 — 부르는 곳이 깨지지 않도록. 동작은 CenterOnHostForm 하나다.
  CenterOnHostForm;
end;

{ 주의: 대화상자 위의 포인터가 <b>숨겨져 있거나 비어 있으면</b> 되살린다 — 웹뷰 입력칸에서 글을 치다 뜬 모달에서는
  포인터가 사라진다. 숨김에는 두 갈래가 있다. ① 타자 중 숨김(Windows 「입력 중 포인터 숨기기」)은
  <b>마우스가 움직여야</b> 풀리는데 모달이 뜬 직후엔 움직임이 이 창으로 안 온다 → 보이는 상태가 아니면 1픽셀 흔들고 되돌려 푼다.
  ② 웹뷰가 남긴 <c>SetCursor(0)</c> → 대화상자 위에서 커서가 비어 있으면 화살표로 채운다(<c>WMSetCursor</c>). }
procedure RestorePointer;
begin
  var LInfo := Default(TCursorInfo);
  LInfo.cbSize := SizeOf(LInfo);

  if (not GetCursorInfo(LInfo)) or ((LInfo.flags and CURSOR_SHOWING) <> 0) then
  begin
    Exit;
  end;

  var LInputs: array[0..1] of TInput;
  FillChar(LInputs, SizeOf(LInputs), 0);
  LInputs[0].Itype := INPUT_MOUSE;
  LInputs[0].mi.dx := 1;
  LInputs[0].mi.dwFlags := MOUSEEVENTF_MOVE;
  LInputs[1].Itype := INPUT_MOUSE;
  LInputs[1].mi.dx := -1;
  LInputs[1].mi.dwFlags := MOUSEEVENTF_MOVE;
  SendInput(2, LInputs[0], SizeOf(TInput));
end;

procedure TDialog.WMSetCursor(var AMessage: TWMSetCursor);
begin
  inherited;

  if (AMessage.HitTest = HTCLIENT) and (Winapi.Windows.GetCursor = 0) then
  begin
    Winapi.Windows.SetCursor(LoadCursor(0, IDC_ARROW));
  end;
end;

procedure TDialog.DoShow;
begin
  inherited;

  RestorePointer;

  var LHost := PopupParent;
  if Assigned(LHost) and LHost.HandleAllocated and HandleAllocated then
  begin
    { 주인 창을 <b>이 창 바로 아래</b>에 놓는다 — 활성은 건드리지 않는다(모달의 것이다). }
    SetWindowPos(LHost.Handle, Handle, 0, 0, 0, 0,
      SWP_NOMOVE or SWP_NOSIZE or SWP_NOACTIVATE);
  end;

  { OnShow 뒤, 창이 그려진 때부터 센다(TCountdown) — 거기서 자료를 읽거나 그리는 시간에 창이 닫히지 않게 }
  if Modal and not FShownModal then
  begin
    FShownModal := True;
    BeginCountdown;
  end;
end;

procedure TDialog.AlignToHostDpi;
begin
  var LHost := ResolveHostForm;
  if not Assigned(LHost) then
  begin
    Exit;
  end;

  var LTargetPPI := LHost.CurrentPPI;
  if LHost.HandleAllocated then
  begin
    var LMon := Screen.MonitorFromWindow(LHost.Handle);
    if Assigned(LMon) and (LMon.PixelsPerInch > 0) then
    begin
      LTargetPPI := LMon.PixelsPerInch;
    end;
  end;

  var LOldPPI := CurrentPPI;
  if (LTargetPPI <= 0) or (LOldPPI <= 0) or (LTargetPPI = LOldPPI) then
  begin
    Exit;
  end;

  var LClientW := ClientWidth;
  var LClientH := ClientHeight;

  ScalingFlags := ScalingFlags - [sfWidth, sfHeight];
  ScaleForPPI(LTargetPPI);

  { VCL 이 창 크기를 옮겼으면 그대로 두고, 건너뛰었으면 우리가 옮긴다. }
  if ClientWidth = LClientW then
  begin
    ClientWidth := MulDiv(LClientW, LTargetPPI, LOldPPI);
  end;

  if ClientHeight = LClientH then
  begin
    ClientHeight := MulDiv(LClientH, LTargetPPI, LOldPPI);
  end;
end;
procedure TDialog.CenterOnHostForm;
begin
  { 창끼리 잰다 - Left/Top 은 화면 픽셀이지만 Width/Height 는 배율 전의 클라이언트 크기라 섞으면 어긋난다. }
  HandleNeeded;
  var LWindow: TRect;
  GetWindowRect(Handle, LWindow);
  var LHost := ResolveHostForm;
  if (not Assigned(LHost)) or (not LHost.HandleAllocated) then
  begin
    { 주의: 주인 창이 없으면(메인 폼 전 로그인 따위) 생성자가 둔 화면 밖 자리(-10000)에 그대로 뜬다 —
      마우스가 있는 모니터의 작업 영역 가운데에 놓는다. }
    var LMon := Screen.MonitorFromPoint(Mouse.CursorPos);
    if not Assigned(LMon) then
    begin
      LMon := Screen.PrimaryMonitor;
    end;

    if Assigned(LMon) then
    begin
      var LWork := LMon.WorkareaRect;
      Left := LWork.Left + System.Math.Max(0, (LWork.Width - LWindow.Width) div 2);
      Top := LWork.Top + System.Math.Max(0, (LWork.Height - LWindow.Height) div 2);
    end;

    Exit;
  end;

  var LHostWindow: TRect;
  GetWindowRect(LHost.Handle, LHostWindow);
  var LLeft := LHostWindow.Left + (LHostWindow.Width - LWindow.Width) div 2;
  var LTop := LHostWindow.Top + (LHostWindow.Height - LWindow.Height) div 2;

  { 주의: 주인 창이 화면 가장자리에 걸쳐 있으면 대화상자가 화면 밖으로 나간다 —
    <b>그 창이 놓인</b> 모니터의 작업 영역 안으로 되돌린다. }
  var LMon := Screen.MonitorFromWindow(LHost.Handle);
  if Assigned(LMon) then
  begin
    var LWork := LMon.WorkareaRect;
    Left := EnsureRange(LLeft, LWork.Left, System.Math.Max(LWork.Left, LWork.Right - LWindow.Width));
    Top := EnsureRange(LTop, LWork.Top, System.Math.Max(LWork.Top, LWork.Bottom - LWindow.Height));
    Exit;
  end;

  Left := LLeft;
  Top := LTop;
end;

procedure TDialog.ApplyDwmTheme;
var
  LDarkMode: BOOL;
  LBorderColor: COLORREF;
begin
  if not HandleAllocated then
  begin
    Exit;
  end;

  LDarkMode := IsDarkTheme;
  DwmSetWindowAttribute(Handle, DWMWA_USE_IMMERSIVE_DARK_MODE, @LDarkMode, SizeOf(LDarkMode));

  { CSS 스타일 해석 — StyleClass 미지정이면 다이얼로그 기존 기본값으로 폴백. }
  var LStyle := ResolvedStyle;

  { 다이얼로그: DWM 테두리 — border-color 우선, 아니면 DialogBorder(border.strong) 통일 }
  LBorderColor := ColorToRGB(PickColor(LStyle.BorderColor, Theme('border.strong')));
  DwmSetWindowAttribute(Handle, 34 {DWMWA_BORDER_COLOR}, @LBorderColor, SizeOf(LBorderColor));

  { Windows 11: 다이얼로그는 살짝만 둥글게 (3=RoundSmall) — 메인 폼과 톤 구분.
    radius: 미설정(<0)=기존 RoundSmall(3), 0=각짐(1), >0=RoundSmall(3) 유지.
    DWM corner 는 4단계뿐이라 radius 픽셀값은 sharp 여부만 반영. }
  var LRadiusVal := PickInt(LStyle.Radius, -1);
  var LCornerPref: DWORD := 3 {DWMWCP_ROUNDSMALL};
  if LRadiusVal = 0 then
  begin
    LCornerPref := 1 {DWMWCP_DONOTROUND};
  end;

  DwmSetWindowAttribute(Handle, 33 {DWMWA_WINDOW_CORNER_PREFERENCE},
    @LCornerPref, SizeOf(LCornerPref));

  { OS 캡션바 색을 테마와 동기화 (Win11 22000+; Win10 미지원 시 실패 무해).
    ::caption 파트 — 폼 프레임 자체가 아니라 OS 네이티브 캡션바라는 하위 요소를 가리킨다.
    미지정 시 기존 리터럴 = 회귀 0. }
  var LCaptionStyle := ResolvedPartStyle('caption');
  var LCapColorVal: TColor;
  ResolveStyleColor(LCaptionStyle.Bg, Theme('caption.bg'), LCapColorVal);
  var LCapColor := ColorToRGB(LCapColorVal);
  DwmSetWindowAttribute(Handle, 35 {DWMWA_CAPTION_COLOR}, @LCapColor, SizeOf(LCapColor));

  var LTxtColorVal: TColor;
  ResolveStyleColor(LCaptionStyle.Fg, Theme('text'), LTxtColorVal);
  var LTxtColor := ColorToRGB(LTxtColorVal);
  DwmSetWindowAttribute(Handle, 36 {DWMWA_TEXT_COLOR}, @LTxtColor, SizeOf(LTxtColor));
end;
{$ENDREGION}

{ 창 가장자리에서 마우스 리사이즈를 받을 밴드 폭. SC 컨트롤이 이 폭 안에서 히트 테스트를
  폼에게 넘긴다(TCustomControl.WMNCHitTest 참조).

  주의: 최대화 상태에서는 0 을 돌려준다 — 리사이즈할 것이 없는데 가장자리를 통과시키면
  최대화된 창의 캡션 버튼·콘텐츠 가장자리가 먹통이 된다. }
function FramelessResizeBand(AForm: TCustomWinForm): Integer;
begin
  Result := 0;

  if not (AForm is TFramelessForm) then
  begin
    Exit;
  end;

  if IsZoomed(AForm.Handle) then
  begin
    Exit;
  end;

  if TFramelessForm(AForm).BorderStyle in [bsNone, bsSingle, bsDialog, bsToolWindow] then
  begin
    Exit;   // 크기를 바꿀 수 없는 창이면 밴드도 없다
  end;

  Result := TFramelessForm(AForm).FResizeBorder;
end;

var
  FormsResStrings: array[0..3] of TResStringItem;

initialization
  FormsResStrings[0].Res := @SFormAccMoreItemsFormat; FormsResStrings[0].Name := 'SFormAccMoreItemsFormat';
  FormsResStrings[1].Res := @SFormAccValueNo; FormsResStrings[1].Name := 'SFormAccValueNo';
  FormsResStrings[2].Res := @SFormAccValueEmpty; FormsResStrings[2].Name := 'SFormAccValueEmpty';
  FormsResStrings[3].Res := @SFormCaptionButtonsUnsupportedFormat; FormsResStrings[3].Name := 'SFormCaptionButtonsUnsupportedFormat';
  RegisterLangStrings('Vcl.Forms', FormsResStrings);
  { 주의: Vcl.Controls 는 Vcl.Forms 을 알 수 없다(반대 방향 의존). 프레임리스 폼 쪽에서 자기 밴드 폭을
    등록해 준다 — UIASetPlainTextFunc 와 같은 방식이다. }
  SetFramelessBandFunc(FramelessResizeBand);
  UserInputHook := StopCountdownsAt;
  EditFinisher := FinishEditBeforeCommand;
  FieldKeyPresser := PressFieldKey;

finalization
  EditFinisher := nil;
  FieldKeyPresser := nil;
  FreeAndNil(GFocusWatchers);
  UserInputHook := nil;
  SetFramelessBandFunc(nil);
  UnregisterLangStrings(FormsResStrings);

end.
