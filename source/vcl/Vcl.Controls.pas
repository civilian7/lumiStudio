unit Vcl.Controls;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Math,
  System.Types,
  System.UITypes,
  System.Classes,
  System.Generics.Collections,
  Winapi.Windows,
  Winapi.Messages,
  Win32.Graphics.Direct2D.Common,
  Win32.Graphics.Direct2D,
  Win32.Graphics.Dxgi.Common,
  export Vcl.WinControls,
  Vcl.Graphics,
  Vcl.WinForms,
  Vcl.AnimEngine,   // TAnimHandle: holds on to the transition track in progress
  Vcl.PropertyTypes,
  Vcl.Canvas,
  Vcl.Direct2D,
  Vcl.ControlEvents,
  Vcl.Style,
  Vcl.Themes,
  Vcl.UIAProvider;
{$ENDREGION}

type
  /// <summary>When handling a control in code and a contract is violated.</summary>
  EControlError = class(Exception);

  /// <summary>
  ///   Common base of item collections owned by platform controls.
  /// </summary>
  /// <remarks>
  ///   Warning: when items come and go, the owner control is told of the structure change. UIA clients cache the
  ///   child list, so without the notice they hold a stale list: screen readers read items that are not there and
  ///   agents try to operate elements that are gone.
  ///   <para>Warning: it is obtained just by inheriting this instead of <c>TOwnedCollection</c>: there are over 40
  ///   kinds of collections, and adding a notice at every changing place would surely miss some.</para>
  ///   <para>If the owner is not a platform control (non-visual components such as menus and image lists) it does
  ///   nothing.</para>
  /// </remarks>
  TControlOwnedCollection = class(TOwnedCollection)
  protected
    procedure Notify(AItem: TCollectionItem; AAction: TCollectionNotification); override;
  end;

  /// <summary>Kind of UIA notification.</summary>
  TUIANotifyKind = (
    nkFocus,
    nkProperty,
    nkEvent,
    nkStructure
  );

  /// <summary>Whether the notification actually went out, and if not, why.</summary>
  TUIANotifyState = (
    nsSent,
    nsSameValue,
    nsNoProvider,
    nsNoListener
  );

  /// <summary>Shape of the instrumentation hook that intercepts and records UIA notifications.</summary>
  /// <param name="AControl">Control that raised the notification.</param>
  /// <param name="AKind">Whether it is focus, property or event.</param>
  /// <param name="AId">UIA_*PropertyId or UIA_*EventId.</param>
  /// <param name="AOld">Previous value (meaningful only for properties).</param>
  /// <param name="ANew">New value (meaningful only for properties).</param>
  /// <param name="AState">Whether it actually went out, or where it was stopped.</param>
  TUIANotifyLogProc = reference to procedure(AControl: TControl;
    AKind: TUIANotifyKind; AId: Cardinal; const AOld, ANew: OleVariant;
    AState: TUIANotifyState);

var
  /// <summary>UIA notification instrumentation hook. If set, the notifications of all platform controls pass through here
/// first.</summary>
  /// <remarks>
  ///   Warning: for development and verification only. Do not leave it on in product code: every notification adds a
  ///   closure call.
  ///   <para>Warning: this hook is called before the guard. Only then can "tried to send but skipped because nobody
  ///   listens" be told apart from "the gate itself was not wired, so nothing was attempted": this distinction is
  ///   needed to check without assistive technology that the gate is properly wired.</para>
  ///   <para>It may be called from any thread. If it touches the UI, hand off with <c>TThread.Queue</c>.</para>
  /// </remarks>
  UIANotifyLog: TUIANotifyLogProc;

type
  /// <summary>
  ///   Multi-language support interface. All platform components implement it.
  /// </summary>
  ILanguage = interface
    ['{A3F7B2C1-8D4E-4F6A-9E2B-1C5D7F8A0E3B}']
    /// <summary>
    ///   Updates the text to match the current language setting.
    /// </summary>
    procedure ApplyLanguage;
  end;

  /// <summary>
  ///   Theme support interface. All platform components implement it.
  /// </summary>
  IThemeable = interface
    ['{B4F8C3D2-9E5F-4A7B-AE3C-2D6E8F9B1F4C}']
    /// <summary>
    ///   Updates colors/styles to match the current theme.
    /// </summary>
    procedure ApplyTheme;
  end;

  /// <summary>A control showing several lines (memo, list, table) reports its own height for a number of lines.
/// </summary>
  /// <remarks><c>TFieldBox.LineCount</c> uses it: forms write the number of lines, not pixels.</remarks>
  ILineSized = interface
    ['{9C41B7E6-0D58-4F2B-A3C9-7E1D6B24F085}']
    /// <summary>Height at which <paramref name="ACount"/> lines all show (including header, footer and inner padding,
/// logical px).</summary>
    function HeightForLines(ACount: Integer): Integer;
    /// <summary>Number of lines when the line count is not set.</summary>
    function UsualLines: Integer;
  end;

  /// <summary>
  ///   Interface telling that an input control can show an error state.
  /// </summary>
  /// <remarks>
  ///   Warning: it replaces the validator (<c>TValidator</c>) deciding by class which control can carry a reason.
  ///   Branching on <c>if AControl is TCustomEdit</c> would leave controls outside that lineage, such as memo and tag
  ///   input, showing nothing even when they fail validation: once the balloon pops up and goes away, which field was
  ///   the problem cannot be known.
  ///   A new input control only needs to implement this interface for the validator to recognize it automatically.
  /// </remarks>
  IErrorState = interface
    ['{4E8B1C57-2A93-4D06-8F71-6B0C9E3A5D28}']
    /// <summary>Sets the error reason (string) or clears it (empty string).</summary>
    /// <param name="AValue">Reason shown to the user. An empty string returns to the normal state.</param>
    procedure SetErrorText(const AValue: string);
    /// <summary>Error reason currently set. An empty string if none.</summary>
    function  GetErrorText: string;
  end;

  /// <summary>
  ///   Interface telling that an input control can validate itself by its own rules.
  ///   <c>TCustomForm.ValidateInputs</c> gathers them in tab order and calls them.
  /// </summary>
  /// <remarks>
  ///   Rules (<c>Required</c>, <c>MinLength</c>, <c>Pattern</c>, <c>OnValidate</c>) are declared on the control, and
  ///   at save time the form gathers them at once: code that listed the fields for every save button becomes one line.
  ///   Warning: here only the judgment is made. Showing the error (<see cref="IErrorState"/>), focus and balloon are
  ///   for the validator: mixing them would make "judge only" calls (enabling a save button) impossible.
  /// </remarks>
  IValidatable = interface
    ['{9C4D2E71-6B5A-4F38-A2D0-3E7C1B8F5A64}']
    /// <summary>Evaluates its own rules.</summary>
    /// <param name="AError">If failed, the reason shown to the user (a complete sentence with the item name in
    ///   front).</param>
    /// <returns>True if passed.</returns>
    function  ValidateInput(out AError: string): Boolean;
  end;

  /// <summary>Event that validates the value by app rules. Filling <c>AError</c> means failure.</summary>
  TValidateInputEvent = procedure(Sender: TObject; var AError: string) of object;

  /// <summary>
  ///   Place keeping the app's original hint while the error reason overwrites the hint. Pairs with
  ///   <see cref="ApplyErrorHint"/>.
  /// </summary>
  TSavedHint = record
    Hint: string;
    ParentShowHint: Boolean;
    ShowHint: Boolean;
    Saved: Boolean;
  end;

/// <summary>
///   Shows the error reason as the control's hint, and when clearing restores the app's original hint.
///   Implementations of <c>IErrorState.SetErrorText</c> call it.
/// </summary>
/// <remarks>
///   Warning: without restoring, a field that once failed validation shows the old reason on mouse over even after
///   being fixed. The original is saved only once, when the error is first set.
/// </remarks>
/// <param name="AControl">Control whose hint is changed.</param>
/// <param name="AError">Reason to set. An empty string restores.</param>
/// <param name="ASaved">Store for the original hint (the control holds it as a field).</param>
procedure ApplyErrorHint(AControl: TControl; const AError: string; var ASaved: TSavedHint);

type
  /// <summary>
  ///   A container that can reveal a child on screen: a page control opens the tab holding the child, and a scroll
  ///   box scrolls to where the child is visible.
  /// </summary>
  /// <remarks>
  ///   The validator opens ancestors with this before giving focus to a failed field. Knowing concrete classes would
  ///   create a dependency on lower packages (the page control is in the Widgets package), so it asks through an
  ///   interface.
  /// </remarks>
  IRevealHost = interface
    ['{2F7A9D41-8C3E-4B65-9E12-7D0B5A6C3F88}']
    /// <summary>Changes its own state so that <paramref name="AChild"/> (direct or descendant) is visible.</summary>
    /// <param name="AChild">Child to reveal.</param>
    procedure RevealChild(AChild: TControl);
  end;

  /// <summary>
  ///   Resizable edge
  /// </summary>
  TResizeEdge = (
    reLeft,
    reTop,
    reRight,
    reBottom
  );

  /// <summary>
  ///   Set of resizable edges
  /// </summary>
  TResizeEdges = set of TResizeEdge;

  /// <summary>Border shape.</summary>
  TBorderShape = (
    bscRectangle,
    bscRounded
  );

  { TBorderEdge, TBorderEdges: Vcl.WinControls (the bevel edges of a ported control are the same type) }

  /// <summary>
  ///   Border render style (mode). Combines orthogonally with Shape (rectangle/round), Width, Color and CornerRadius.
  ///   For example Style=blsDashed + Shape=bscRounded → rounded dashes. blsUnderline/blsAccentBar ignore Shape.
  /// </summary>
  TBorderLineStyle = (
    blsNone,         // No border
    blsSolid,        // Solid (default)
    blsDashed,       // Dashed
    blsDotted,       // Dotted
    blsDouble,       // Double
    blsGroove,       // Groove (sunken 3D: light/dark edge pair)
    blsInset,        // Inset sunken
    blsUnderline,    // Bottom underline only
    blsFocusAccent,  // Accent color and bold when focused/active, otherwise plain solid
    blsShadow,       // Drop shadow + border
    blsAccentBar     // Vertical accent bar on the left (card style)
  );

  /// <summary>Helper converting TBorderLineStyle ↔ string.</summary>
  TBorderStyleHelper = record helper for TBorderLineStyle
    /// <summary>Converts the enum value to a lowercase identifier string (for example blsDashed → 'dashed').</summary>
    function ToString: string;
    /// <summary>Parses a string into the enum value. Returns blsSolid if nothing matches.</summary>
    /// <param name="AStr">String to parse (case-insensitive).</param>
    class function FromString(const AStr: string): TBorderLineStyle; static;
  end;

  /// <summary>
  ///   Control border descriptor (TPersistent subproperty). Specifies visibility, shape, thickness, color and
  ///   corners.
  ///   If Color=clNone, at render time it falls back to Theme('border') and the style sheet cascade applies.
  ///   TBorderedControl / TBorderedGraphicControl own it, and on change update the owner control through OnChange.
  /// </summary>
  TBorder = class(TProperty)
  strict private
    FColor: TColor;
    FCornerRadius: Integer;
    FDefColor: TColor;
    FDefCornerRadius: Integer;
    FDefShape: TBorderShape;
    FDefStyle: TBorderLineStyle;
    FDefVisible: Boolean;
    FDefWidth: Integer;
    FShape: TBorderShape;
    FStyle: TBorderLineStyle;
    FVisible: Boolean;
    FWidth: Integer;

    FOnChange: TNotifyEvent;

    function  IsColorStored: Boolean;
    function  IsCornerRadiusStored: Boolean;
    function  IsShapeStored: Boolean;
    function  IsStyleStored: Boolean;
    function  IsVisibleStored: Boolean;
    function  IsWidthStored: Boolean;
    procedure SetColor(const AValue: TColor);
    procedure SetCornerRadius(const AValue: Integer);
    procedure SetShape(const AValue: TBorderShape);
    procedure SetStyle(const AValue: TBorderLineStyle);
    procedure SetVisible(const AValue: Boolean);
    procedure SetWidth(const AValue: Integer);
  protected
    procedure Changed; override;
  public
    constructor Create(AOwner: TPersistent = nil); reintroduce;
    procedure Assign(ASource: TPersistent); override;
    /// <summary>
    ///   Only for the owner control's constructor: sets the current values and the per-owner defaults (FDef*) together
    ///   so that the dfm stored judgment matches the owner's initial values (prevents losing designer settings).
    ///   OnChange is not raised, and Width/LineStyle are kept.
    /// </summary>
    /// <param name="AVisible">Default border visibility</param>
    /// <param name="AShape">Default shape</param>
    /// <param name="AColor">Default color</param>
    /// <param name="ACornerRadius">Default corner radius (96 DPI logical value)</param>
    procedure InitDefaults(AVisible: Boolean; AShape: TBorderShape; AColor: TColor; ACornerRadius: Integer);

    /// <summary>Change notification (the owner control does Invalidate/Realign).</summary>
    property OnChange: TNotifyEvent read FOnChange write FOnChange;
  published
    /// <summary>Whether the border is shown (the owner control sets the default with InitDefaults).</summary>
    property Visible: Boolean read FVisible write SetVisible stored IsVisibleStored;
    /// <summary>Shape (rectangle/round).</summary>
    property Shape: TBorderShape read FShape write SetShape stored IsShapeStored;
    /// <summary>
    ///   Border render style. Combines orthogonally with Shape/Width/Color/CornerRadius (blsSolid by default).
    ///   blsSolid is pixel-identical to the existing solid render. The setter raises OnChange.
    /// </summary>
    property Style: TBorderLineStyle read FStyle write SetStyle stored IsStyleStored;
    /// <summary>Thickness (96 DPI logical value, default 1).</summary>
    property Width: Integer read FWidth write SetWidth stored IsWidthStored;
    /// <summary>Color (falls back to Theme('border') if clNone).</summary>
    property Color: TColor read FColor write SetColor stored IsColorStored;
    /// <summary>Corner radius (96 DPI logical value, used when Shape=Rounded).</summary>
    property CornerRadius: Integer read FCornerRadius write SetCornerRadius stored IsCornerRadiusStored;
  end;

  /// <summary>
  ///   A menu that can be attached to the <c>PopupMenu</c> of a platform control. <c>TPopupMenu</c> implements it.
  /// </summary>
  /// <remarks>
  ///   Only this small contract is kept so that <c>Vcl.Controls</c> does not pull in the menu unit.
  /// </remarks>
  IControlContextMenu = interface
    ['{7B2E4C1A-93D5-4F0E-A8C6-2D1B5E9F4A73}']
    /// <summary>Shows it at screen coordinates <paramref name="AScreenPt"/> as the menu of control
/// <paramref name="AControl"/>.</summary>
    /// <returns>False: the menu does not open by itself (<c>AutoPopup</c> is off). Nothing was shown.</returns>
    function  PopupContext(AControl: TControl; const AScreenPt: TPoint): Boolean;
  end;

  /// <summary>Enter of one field. See <see cref="TCustomControl.EnterAction"/>.</summary>
  TEnterAction = (eaForm, eaNext, eaButton);

  /// <summary>
  ///   Base class of all platform custom controls
  /// </summary>
  TCustomControl = class(TCustomWinControl, ILanguage, IThemeable, IThemeObserver,
    IUIAAutomationId, IDensityScope)
  strict private
    FEnterAction: TEnterAction;
    FZoomFactor: Single;   { Accumulated app zoom factor (1.0=none): Sc reflects it too }
    { Internal element pressed with the left button while designing: the mouse is captured until release. See
  <see cref="DesignItemAt"/>. }
    FDesignDownItem: TPersistent;
    FDesignDownPt: TPoint;
    FDesignDragging: Boolean;
    { Element last pressed and picked while designing: pressing the right button over it brings up the element menu
  (move forward, back, delete, editor). }
    FDesignLastItem: TPersistent;
    { Drop place mark while dragging: a dotted (XOR) line drawn on that element's rectangle and erased. }
    FDesignDropTarget: TPersistent;
    FDesignDropRect: TRect;
    FDesignMarkShown: Boolean;
    // UIA root provider hosting (creation, lifetime, release): TUIAHost handles it entirely.
    FUIAHost: TUIAHost;
    { Warning: <c>CM_ENABLEDCHANGED</c> comes even when the parent is disabled: then this control's <c>Enabled</c> is
      unchanged. The previous value must be kept to send only when it actually changed. }
    FUIAEnabledLast: Boolean;
    { Previous key of UIA selection sync and the "seen once" mark. See <see cref="UIASelectionKey"/>. }
    FUIASelLast: NativeInt;
    FUIASelSeen: Boolean;
    procedure LogUIANotify(AKind: TUIANotifyKind; AId: Cardinal; const AOld, ANew: OleVariant);
    procedure SyncUIASelection;
    procedure WMGetObject(var AMessage: TMessage); message WM_GETOBJECT;
    procedure WMNCHitTest(var AMessage: TWMNCHitTest); message WM_NCHITTEST;
    procedure CMEnabledChanged(var AMsg: TMessage); message CM_ENABLEDCHANGED;
    /// <summary>Whether this control takes that point while designing: the left button over an internal element, or
/// after pressing until release.</summary>
    /// <remarks>Warning: the right button is not taken: the IDE right-click menu would disappear.</remarks>
    procedure CMDesignHitTest(var AMsg: TCMDesignHitTest); message CM_DESIGNHITTEST;
    /// <summary>Mouse while designing: picking, double-click, drag to reorder. True if handled (the control's own
/// handling is skipped).</summary>
    function  DesignMouse(var AMessage: TMessage): Boolean;
    /// <summary>Element menu: move forward, back, delete (collection item), editor. Shown at screen coordinates.
/// </summary>
    procedure DesignItemMenu(AItem: TPersistent; const AScreenPt: TPoint);
    /// <summary>Turns the drop place mark on and off (XOR: drawing the same rectangle twice erases it).</summary>
    procedure DesignDropMark(AShow: Boolean);
  private
    FAfterCreateWndDone: Boolean;
    FAnimateStateChanges: Boolean;
    { Whether a windowless child (TCustomWinControl) has ever come in: then the window render target is not used
  (CMControlListChange). }
    FHasGraphicChild: Boolean;
    FAutomationId: string;
    FBaseFontSize: Integer;
    FD2DCanvas: TD2DCanvas;
    { DC canvas borrowed on frames where the received DC is not this window's, and the window canvas set aside meanwhile
  (see BeginD2DPaint). }
    FForeignCanvas: TD2DCanvas;
    FParkedCanvas: TD2DCanvas;
    /// <summary>Business name. If empty it is not a target of automatic filling: see AgentField.</summary>
    FAgentField: string;
    /// <summary>Supplementary note given only to whoever fills it. Does not fall back to Hint: see AgentHint.</summary>
    FAgentHint: string;
    FDensity: TDensity;
    FUseTheme: Boolean;
    FDensityApplied: Boolean;
    FDensityExplicit: Boolean;
    { Value right after the constructor ends (AfterConstruction): this value is not written to the form file. }
    FDefaultFontSize: Integer;
    FDefaultParentShowHint: Boolean;
    FDefaultShowHint: Boolean;
    FDefaultTabStop: Boolean;
    FMinHeight: Integer;
    FMinWidth: Integer;
    FPartTrans: TPartTransition;   { Hover transition progress per part (item, tab) }
    FResizeDragEdge: TResizeEdge;
    FResizeDragging: Boolean;
    FResizeDragOriginal: Integer;
    FResizeDragStart: Integer;
    FResizeEdges: TResizeEdges;
    FResolvedDensity: TDensity;
    FStateAnim: TAnimHandle;
    FStateBlend: Single;
    FStyleClass: string;
    FPrevVisualState: TControlStyleState;
    FVisualState: TControlStyleState;

    { Cache of ResolvedStyle/ResolvedPartStyle results: key = 'state|part'.
      TStyleManager.Resolve builds a string key and looks up a dictionary on every call, and calling it several times
      from Paint repeats that cost. Invalidation is judged by comparing stamps (theme generation, app sheet
      generation, form scope sheet, scope generation, StyleClass): see CachedResolvedStyle. }
    FStyleCache: TDictionary<string, TResolvedStyle>;
    { Vcl.StyleBridge.AuthoredStyleGeneration of the cached styles: the application's CSS goes over them }
    FStyleCacheCssGen: Integer;
    FStyleCacheThemeGen: Integer;
    FStyleCacheSheetGen: Integer;
    FStyleCacheScopeSheet: TStyleSheet;
    FStyleCacheScopeGen: Integer;
    FStyleCacheStyleClass: string;

    FKeyBindings: TKeyBindings;   { Lazy creation: not made if there are no registrations }
    FOpacity: Byte;                 { Opacity of the whole control (255=opaque) }
    FTransparent: Boolean;          { Paints the background with the parent color: see Transparent below }
    FFontColorChosen: Boolean;      { The app set Font.Color: see ChosenTextColor }
    FGivingFontColor: Boolean;
    FLastFontColor: TColor;
    FColorChosen: Boolean;          { The app set Color: see ChosenColor below }
    FColorGiven: Boolean;           { There is a color given by the library (GiveColor): reading gives that value }
    FGivingColor: Boolean;          { Inside GiveColor: a color the library gives is not one that was set }
    FUpdateCount: Integer;          { >0 means update lock: Invalidate is deferred }
    FUpdatePending: Boolean;        { Whether an Invalidate was requested during the lock }
    FInPaintWindow: Boolean;        { Inside PaintWindow: OnAfterPaint may be run in this frame }
    FAfterPaintDone: Boolean;       { OnAfterPaint ran in the same frame in this PaintWindow }

    FOnBeforePaint: TPaintEvent;
    FOnAfterPaint: TPaintEvent;

    function  CachedResolvedStyle(const APart: string; AState: TControlStyleState): TResolvedStyle;
    function  EnsureStyleCacheFresh(out AScopeSheet: TStyleSheet; out AScopeGen: Integer): Boolean;
    function  GetHotPart: Integer;
    function  GetKeyBindings: TKeyBindings;
    procedure SetDensity(const AValue: TDensity);
    procedure SetUseTheme(const AValue: Boolean);
    procedure SetOpacity(AValue: Byte);
    procedure SetTransparent(const AValue: Boolean);

    function  HitTestEdge(AX, AY: Integer): TResizeEdge;
    function  IsOnEdge(AX, AY: Integer): Boolean;
    procedure CancelResizeDrag;
    procedure SetStyleClass(const AValue: string);
    procedure WMSetCursor(var AMsg: TWMSetCursor); message WM_SETCURSOR;
    /// <summary>This control takes the mouse wheel itself.</summary>
    /// <remarks>
    ///   Warning: the VCL <c>TWinControl</c> has no <c>WM_MOUSEWHEEL</c> handler. The wheel is received by
    ///   <c>TCustomWinForm.MouseWheelHandler</c> and passed only to the <c>ActiveControl</c>, so a control without
    ///   focus does not move at all even with the cursor on it: even when the message comes straight to the window
    ///   (HWND), there is nothing to handle it and it just flows past, so the scroll bar looks fine while only the
    ///   wheel is dead.
    ///   Warning: it does not wait for someone else to deliver it. Routing through a form or <c>Application</c> hook
    ///     is possible, but then it is fixed only while that form is used, and dies again the moment it is put on a
    ///     standard <c>TWinForm</c>. The wheel is input this control should take, so it takes it here.
    ///   Warning: why it is in the ancestor: scrolling platform controls are not only <c>TScrollControl</c> descendants:
    ///     grid, text viewer, log viewer, chart and map handle their own scroll (zoom). Put once in the ancestor,
    ///     every control that implements <c>DoMouseWheel</c> comes alive.
    ///   Warning: controls that do not use it are unaffected: <c>DoMouseWheel</c> is <c>False</c> by default, so it
    ///     flows on to <c>inherited</c>.
    ///   Warning: controls whose value changes (spin, stepper, combo) look at <c>Focused</c> inside
    ///     <c>DoMouseWheel</c> and block it themselves: a number changing just because the cursor is over it is an
    ///     accident.
    /// </remarks>
    procedure WMMouseWheel(var AMessage: TWMMouseWheel); message WM_MOUSEWHEEL;
    procedure WMGetDlgCode(var AMsg: TWMGetDlgCode); message WM_GETDLGCODE;
    procedure WMCaptureChanged(var AMsg: TMessage); message WM_CAPTURECHANGED;
    procedure CMCancelMode(var AMsg: TCMCancelMode); message CM_CANCELMODE;
    procedure WMEraseBkgnd(var AMsg: TWMEraseBkgnd); message WM_ERASEBKGND;
  protected
    /// <summary>Sees the mouse first while designing: see <see cref="DesignItemAt"/>.</summary>
    procedure WndProc(var AMessage: TMessage); override;
    /// <summary>Right click, Shift+F10, application key: shows <c>PopupMenu</c> if <c>OnContextPopup</c> did not handle
/// it.</summary>
    procedure DoContextPopup(AMousePos: TPoint; var AHandled: Boolean); override;
    /// <summary>
    ///   Writes the font to the form file only when it differs from the platform screen font the constructor set. The size
    ///   is compared with the size at the end of the constructor chain (<see cref="AfterConstruction"/>).
    /// </summary>
    /// <remarks>
    ///   Warning: with the size fixed at 9pt, controls whose constructor sets another size (edit 10pt, badge 8pt)
    ///   would write the font on every save even untouched, and that font would fix even the screen font name of the
    ///   language, so it would appear in that font in other languages too.
    ///   Warning: it is not compared with <see cref="BaseFontSize"/>: scale changes (<c>ChangeScale</c>) reseed that
    ///   value with the current size, so after a changed font is read back it would be mistaken for the default.
    /// </remarks>
    function IsSCFontStored: Boolean;
    /// <summary>Written only when <c>TabStop</c> differs from the value the constructor set.</summary>
    function IsSCTabStopStored: Boolean;
    /// <summary>Whether to write <c>ShowHint</c>: when it does not follow the parent and differs from the constructor
/// value.</summary>
    function IsSCShowHintStored: Boolean;
    /// <summary>Written only when <c>ParentShowHint</c> differs from the value the constructor set.</summary>
    function IsSCParentShowHintStored: Boolean;
    /// <summary>
    ///   Whether the density was specified (own or an ancestor's <c>Density</c>) in the last density resolution. If
    ///   False, the global default was used.
    /// </summary>
    /// <remarks>
    ///   Warning: a font changed by the global default when placed in the designer is not reproduced when read again
    ///   from the form file, because the global default is not applied to streamed controls
    ///   (<see cref="UpdateDensity"/>).
    ///   So an <c>ApplyDensity</c> that changes the font leaves the font at the constructor value while designing when
    ///   this value is False.
    /// </remarks>
    property DensityExplicit: Boolean read FDensityExplicit;
    /// <summary>
    ///   Internal element at that point while designing (column, tab, button, panel ...). <c>nil</c> if none: the
    ///   designer handles that place.
    /// </summary>
    /// <param name="AX">Client x.</param>
    /// <param name="AY">Client y.</param>
    /// <remarks>
    ///   If one is returned, pressing that place with the left button brings the element up in the Object Inspector
    ///   (<see cref="DesignHooks"/>), dragging it onto another element of the same collection reorders
    ///   (<see cref="DesignMoveItem"/>), and double-click opens the component editor.
    /// </remarks>
    function  DesignItemAt(AX, AY: Integer): TPersistent; virtual;
    /// <summary>
    ///   Whether the control itself handles the mouse over internal elements while designing (False by default).
    /// </summary>
    /// <remarks>
    ///   If False, the control's runtime mouse handling (click events, opening menus ...) is skipped and the base
    ///   does picking and dragging.
    ///   Warning: the IDE can die if events are called while designing: True only for controls that handle it
    ///   themselves (dragging grid columns).
    /// </remarks>
    function  DesignOwnsMouse: Boolean; virtual;
    /// <summary>An internal element was pressed while designing (after picking): for example a tab switches to that
/// page.</summary>
    /// <param name="AItem">Element pressed.</param>
    procedure DesignItemClick(AItem: TPersistent); virtual;
    /// <summary>While designing an element was dragged onto another element: by default, if in the same collection, it
/// moves to that place.</summary>
    /// <param name="AItem">Element dragged.</param>
    /// <param name="ATarget">Element at the drop place (nil if none).</param>
    procedure DesignMoveItem(AItem, ATarget: TPersistent); virtual;
    /// <summary>While designing an element was dragged and dropped at that point: by default it changes order with the
/// element at that point (<see cref="DesignMoveItem"/>).</summary>
    /// <param name="AItem">Element dragged.</param>
    /// <param name="AX">Client x of the drop.</param>
    /// <param name="AY">Client y of the drop.</param>
    /// <remarks>Controls that can drop onto empty places too, such as cell layouts (grid panel), override it.
    /// </remarks>
    procedure DesignDropItem(AItem: TPersistent; AX, AY: Integer); virtual;
    /// <summary>
    ///   Rectangle of an element (client coordinates): shows the drop place while dragging. By default obtained by
    ///   scanning with <see cref="DesignItemAt"/> (not slow: called only when the target changes). Controls that know
    ///   the rectangle directly override it.
    /// </summary>
    function  DesignItemRect(AItem: TPersistent): TRect; virtual;
    /// <summary>Effective PPI passed when turning a token (96 DPI px) into actual pixels: DPI × app zoom.</summary>
    /// <remarks>
    ///   Warning: passing <c>CurrentPPI</c> as it is to token functions such as <c>ControlHeightFor</c> or
    ///   <c>TypeScaleSize</c> misses the app zoom. Worse, they are called from <c>ApplyDensity</c>, which puts fonts
    ///   and heights enlarged by zoom back to the token values: labels get bigger while only edits stay at the
    ///   original size, because propagating density again after attaching a frame made the edit restore its own font.
    ///   <para>Warning: this is not used for font pt: the canvas does pt→px with <c>PPI</c>, so multiplying DPI again
    ///   here would double it. For pt multiply only <c>ZoomFactor</c>.</para>
    /// </remarks>
    function  ControlPPI: Integer;
    /// <summary>Accumulated factor of app zoom (<c>ZoomPercent</c>). 1.0 = no zoom.</summary>
    /// <remarks>
    ///   Warning: app zoom does not change <c>CurrentPPI</c>. The VCL's <c>TControl.ChangeScale</c> does
    ///   <c>if isDpiChange then FCurrentPPI := M</c>, so with zoom coming through <c>ScaleBy</c> only sizes and fonts
    ///   grow and <c>CurrentPPI</c> stays. So a control using only <c>Sc()</c> misses the zoom entirely: only the text
    ///   grows, row heights and padding stay at 100% and get cut off.
    ///   <para>The zoom is accumulated here so that <c>Sc()</c> reflects both DPI and zoom. Then controls already
    ///   using <c>Sc()</c> follow the zoom without changes.</para>
    /// </remarks>
    property ZoomFactor: Single read FZoomFactor;
    /// <summary>Tells that the font or scale changed and the layout calculated from text is invalid.</summary>
    /// <remarks>
    ///   Warning: a control that fixes its size by text width must override this.
    ///   A control that measures item widths once and caches them, such as menu bar and toolbar, keeps the cached
    ///   width when the font grows later, and the text is cut with an ellipsis (…) ("도움말(H)" (Help) → "도움말(…").
    ///   Short captions are absorbed by the padding and look fine, so it shows only on long items, and the cause is
    ///   then sought somewhere other than layout.
    ///   <para>The default implementation only repaints. A control that caches layout also invalidates it.</para>
    /// </remarks>
    procedure MetricsChanged; virtual;
    procedure FontApplied; override;
    procedure ChangeScale(M, D: Integer; isDpiChange: Boolean); override;
    /// <summary>Sets the canvas to this control's scale and font (shared by measuring and drawing).</summary>
    /// <remarks>
    ///   Warning: the measuring path and the drawing path must go through the same preparation. If only drawing sets
    ///   the scale and measuring omits it, the drawn text is wider than the measured width and items are cut with an
    ///   ellipsis (…) ("파일" (File) → "파…"). At 96 DPI both happen to be equal, so it does not show.
    ///   <para>So the preparation is kept in this one place and <c>BeginD2DPaint</c>, <c>InitD2D</c> and
    ///   <c>MeasureTextWidth</c> all call it, so that fixing only one side cannot happen.</para>
    /// </remarks>
    procedure PrepareCanvasFont;
    /// <summary>Decides whether the style sheet (<c>font-family</c>, <c>font-size</c>, <c>font-weight</c>,
    ///   <c>font-style</c>, the font of <c>:root</c>) overrides all text of this control. Yes by default.</summary>
    /// <remarks>
    ///   Warning: the override applies to every <c>SetFont</c> of the canvas. If a control that sets size and font of
    ///   title, ticks and labels separately per text, such as chart and gauge, has it on, they are all flattened to
    ///   the same size and font: such controls return no.
    /// </remarks>
    function  UsesStyleFont: Boolean; virtual;
    /// <summary>Whether the text this control draws is data: if true, <c>&amp;</c> is not seen as an accelerator.
    /// False by default.</summary>
    function  DrawsLiteralText: Boolean; virtual;
    /// <summary>Decides whether text whose size differs from the control font (auxiliary text of <c>Font.Size - 1</c>
    ///   and so on) keeps that difference when it receives the style font size. No by default: all text becomes the
    ///   style's size.</summary>
    function  KeepsFontOffsets: Boolean; virtual;
    /// <summary>Raises a 96 DPI logical value to this control's current scale.</summary>
    /// <remarks>
    ///   Warning: drawing, layout and hit testing must all go through this. Scaling only one place puts the visible
    ///   place and the place that takes clicks out of step, and since development is at 96 DPI it does not show: a
    ///   defect only at high scale.
    ///   Keep size constants at 96 DPI, name them with <c>_96</c> to pin "raise when used", and pass them through
    ///   this function where used.
    ///   Warning: not used for font size (pt): the VCL scales fonts separately, so multiplying here again grows it
    ///   twice.
    /// </remarks>
    /// <param name="AValue">Value at 96 DPI.</param>
    /// <returns>Pixel value at the current DPI.</returns>
    function  Sc(AValue: Integer): Integer; overload;
    /// <summary>Raises a 96 DPI logical value to the current scale (real number: for line thickness and radius).
/// </summary>
    /// <param name="AValue">Value at 96 DPI.</param>
    /// <returns>Pixel value at the current DPI.</returns>
    function  Sc(AValue: Single): Single; overload;
    /// <summary>Repaints when focus is gained.</summary>
    /// <remarks>
    ///   Warning: almost every platform control shows the focus state by drawing (border, accent ring).
    ///   The VCL does not repaint when focus moves, so each control had to do it, and if omitted the old look remains
    ///   until something next repaints: it looks as if it changes late, when the mouse moves or a value changes. The
    ///   policy is kept in this one place.
    /// </remarks>
    procedure DoEnter; override;
    /// <summary>Repaints when focus is lost. See <see cref="DoEnter"/>.</summary>
    procedure DoExit; override;

    /// <summary>
    ///   Tells assistive technology that a property changed (value, toggle state and so on).
    /// </summary>
    /// <param name="APropertyId"><c>UIA_*PropertyId</c> (<c>Vcl.UIAutomation</c>).</param>
    /// <param name="AOld">Previous value.</param>
    /// <param name="ANew">New value.</param>
    /// <remarks>
    ///   Warning: focus movement is already automatic (<see cref="DoEnter"/>): this method is for places where only
    ///   the value changes while focus stays. Turning a check box on with Space or moving a slider with arrows does
    ///   not move focus, so without calling this a screen reader thinks nothing happened.
    ///   <para>If nobody listens or there is no provider yet, it returns at once inside (no cost). The same value is
    ///   not sent.</para>
    /// </remarks>
    procedure NotifyUIAProperty(APropertyId: Cardinal; const AOld, ANew: OleVariant);
    /// <summary>Raises a UIA automation event to assistive technology (an occurrence that is not a property change).
/// </summary>
    /// <param name="AEventId">UIA_*EventId. For a selection change,
    ///   <c>UIA_SelectionItem_ElementSelectedEventId</c>.</param>
    /// <remarks>
    ///   Warning: a selection change is an event, not a property: it cannot be sent with
    ///   <see cref="NotifyUIAProperty"/>. If the choice in a list, tree or tab changes and this is not raised, the
    ///   screen reader still reads the previous item.
    ///   <para>Warning: by the specification it is correct to raise it from the selected item fragment, but here it is
    ///   raised from the control (root). Making and holding a fragment per item is costly, and screen readers ask for
    ///   the selection again on this event, so it is enough in practice.</para>
    ///   <para>If nobody listens or there is no provider yet, it returns at once inside (no cost).</para>
    /// </remarks>
    procedure NotifyUIAEvent(AEventId: Integer);
    /// <summary>Value representing the current selection. The default is <c>Low(NativeInt)</c>: no selection sync.
/// </summary>
    /// <returns>A value that differs when changed, such as selection index, key or object pointer. With no selection
    ///   any value such as -1 is fine.</returns>
    /// <remarks>
    ///   Warning: the places assigning the field holding the selection state are scattered in more than ten spots per
    ///   control (<c>TListBox</c> 11, <c>TCustomTreeView</c> 12). Adding a notice at each spot would surely miss some,
    ///   so instead only this function is overridden: the base compares the value at every
    ///   <see cref="Invalidate"/> and raises the event only when it differs.
    ///   <para>Warning: it relies on the premise that a selection change always repaints. A path that does not repaint
    ///   leaves the screen unchanged too, which is itself a defect, and it is caught at the next <c>Invalidate</c>, so
    ///   it is not lost (only late).</para>
    ///   <para>Warning: called from places where the selection does not actually change, such as <c>Clear</c> and
    ///   <c>SetVirtualCount</c>, nothing is sent if the value is the same.</para>
    /// </remarks>
    function  UIASelectionKey: NativeInt; virtual;
    procedure KeyDown(var Key: Word; Shift: TShiftState); override;
    /// <summary>Intercepts to raise <see cref="OnAfterPaint"/> after the default render ends.</summary>
    procedure PaintWindow(DC: HDC); override;
    /// <summary>
    ///   DLGC_* flags this control wants to receive itself (default 0 = standard behavior).
    ///   Keyboard controls (menu bar, list and so on) that do not want to lose arrow/Enter/character keys to the
    ///   form's focus navigation override it and return DLGC_WANTARROWS and the like.
    /// </summary>
    function WantKeyDlgCode: Word; virtual;
  public
    /// <summary>Enter does not go to push buttons (<c>DLGC_BUTTON</c>). Tab does.</summary>
    function TakesEntry: Boolean; override;
    /// <summary>
    ///   Uses Enter differently only in this field. <c>eaForm</c> (default) follows the form's <c>KeyEntry</c>,
    ///   <c>eaNext</c> goes to the next field even in a form with it off, and <c>eaButton</c> presses the default
    ///   button even in a form with it on (a field where you type one code and search at once).
    /// </summary>
    property EnterAction: TEnterAction read FEnterAction write FEnterAction default eaForm;
  protected
    /// <summary>
    ///   Called on language change. Update the text in subclasses.
    /// </summary>
    procedure ApplyLanguage; virtual;
    /// <summary>
    ///   Starts D2D painting. Handles the csDestroying check + InitD2D + BeginDraw together.
    ///   On failure it fills the background with GDI and returns False.
    /// </summary>
    function  BeginD2DPaint: Boolean;
    /// <summary>
    ///   What to draw: the base opens and closes the frame. A new control overrides this instead of <c>Paint</c>.
    /// </summary>
    /// <param name="ACanvas">The already opened D2D canvas (the same as <see cref="D2D"/>).</param>
    /// <remarks>
    ///   Warning: the reason: overriding <c>Paint</c> directly means pairing <c>BeginD2DPaint</c> and
    ///   <c>D2D.EndDraw</c> by hand, and omitting <c>EndDraw</c> leaves only a blank screen with no compile error,
    ///   error or log. Overriding this, the base <see cref="Paint"/> does open → this → <c>finally EndDraw</c>.
    ///   <para>Warning: leaving early with <c>Exit</c> is fine: the base <c>finally</c> closes.</para>
    ///   <para>Warning: why the name differs from <c>TGraphicControl.DoPaint</c>: that one promises to open and close
    ///   by itself. Putting a different promise on the same name leads to mistakes when copying over.</para>
    /// </remarks>
    procedure DoPaintD2D(ACanvas: TD2DCanvas); virtual;
    /// <summary>Gives Opacity to what is drawn with Canvas too.</summary>
    function CanvasOpacity: Single; override;
    /// <summary>If cursor is in the style sheet and the Cursor property is not set, that shape (pointer, text, ...).
/// </summary>
    function CursorAt(X, Y: Single): TCursor; override;
    /// <summary>Mouse capture was lost: drop what was being dragged (item, handle, boundary).</summary>
    /// <remarks>
    ///   Warning: if drag state is released only on button release, then with Alt+Tab during a drag or a handler
    ///   showing a modal window the release never comes and the state remains: after returning, the drag continues
    ///   just by moving the mouse with no button, and the next click becomes a wrong drop.
    ///   A control holding drag state overrides this and drops all of it.
    /// </remarks>
    procedure CancelPointerTracking; virtual;
    /// <summary>
    ///   For a control that overrode <see cref="DoPaintD2D"/>, opens the frame, calls it and always closes it.
    /// </summary>
    /// <remarks>
    ///   Warning: it does nothing in controls that did not override it (passes to the VCL <c>Paint</c>).
    ///   Among existing controls that override <c>Paint</c> directly there may be ones calling <c>inherited</c> at
    ///   the very front; opening and closing an empty frame here would then flash a blank screen once and flicker.
    /// </remarks>
    procedure Paint; override;

    /// <summary>
    ///   Temporarily changes the canvas <see cref="D2D"/> points to. Returns the previous canvas, so the caller must
    ///   restore it with <c>try..finally</c>.
    /// </summary>
    /// <param name="ACanvas">New canvas to use. <c>nil</c> restores the original.</param>
    /// <returns>The canvas before the change (pass it back as is when restoring).</returns>
    /// <remarks>
    ///   Warning: it is for printing: to send the <c>PaintXxx</c> code that draws on screen to paper (an offscreen D2D
    ///   canvas) without changing a single line. Without this the same drawing code would have to be written once
    ///   more for printing, and two copies are bound to diverge.
    ///
    ///   <para>Warning: do not use it during a screen paint. This class owns the canvas, so if <c>Invalidate</c> runs
    ///   while it is swapped, it draws on the wrong surface. Use it only outside painting and restore at once in
    ///   <c>finally</c>.</para>
    /// </remarks>
    function SubstituteCanvas(ACanvas: TD2DCanvas): TD2DCanvas;
    procedure CreateParams(var Params: TCreateParams); override;
    procedure CreateWnd; override;
    /// <summary>Destroys the window: the window render target canvas is tied to the old window and is discarded too.
/// </summary>
    procedure DestroyWnd; override;
    /// <summary>
    ///   Called right after the window handle is created. Overriding this method when a subclass needs to create
    ///   TWinControl children prevents 'has no parent window'.
    /// </summary>
    procedure DoAfterCreateWnd; virtual;
    /// <summary>
    ///   Initializes the D2D canvas. Call it to use D2D in a subclass.
    /// </summary>
    procedure InitD2D;
    /// <summary>Whether to draw this control with a window render target (HWND).</summary>
    /// <remarks>
    ///   Even with the global <see cref="UseHwndRenderTarget"/> on, a container holding windowless children (labels
    ///   and so on) stays on the DC render target: graphic children are drawn separately on the parent DC, and if the
    ///   parent draws directly on its window they flicker on every hover (the DC side is covered by VCL double
    ///   buffering).
    /// </remarks>
    function  WantsHwndCanvas: Boolean;
    procedure HandleFrameLost;
    procedure RestoreParkedCanvas;
    procedure MouseDown(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer); override;
    procedure MouseMove(AShift: TShiftState; AX, AY: Integer); override;
    procedure MouseUp(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer); override;
    /// <summary>
    ///   Returns the style resolved by StyleClass + state for an internal "part" rather than the control itself, for
    ///   example grid lines or a caption strip. Reuses the `TResolvedStyle` record as is, without adding new fields
    ///   per part. Specified in the sheet with a `TypeName::APart` selector (for example 'TGrid::line').
    /// </summary>
    /// <param name="APart">Part name (for example 'line', 'header', 'bar'). Corresponds to the part name in the CSS
    ///   `::part` notation.</param>
    /// <param name="AState">Control state to look up (Normal/Hover/Focus/Pressed/Disabled).</param>
    /// <returns>Cascade-merged TResolvedStyle. If no rule matches, a style filled with unset sentinels.</returns>
    function  ResolvedPartStyle(const APart: string; AState: TControlStyleState): TResolvedStyle;

    /// <summary>
    ///   Tells that the visual state changed: starts a transition so colors change gradually.
    /// </summary>
    /// <param name="ANewState">New state (Hover/Pressed/Normal and so on).</param>
    /// <remarks>
    ///   <para>Call this method when the mouse enters and leaves, and on press and release. Calling it again with the
    ///   same state does nothing.</para>
    ///
    ///   <para>Warning: drawing is the descendant class's job: this method only rolls the progress.
    ///   Using <see cref="BlendedPartStyle"/> in <c>Paint</c> makes the transition appear on screen.</para>
    ///
    ///   <para>Warning: at design time and with <see cref="AnimateStateChanges"/>=False it goes to the new state at
    ///   once without a transition.</para>
    /// </remarks>
    procedure ChangeVisualState(ANewState: TControlStyleState);

    /// <summary>
    ///   Returns the part style with the transition applied (only colors are blended).
    /// </summary>
    /// <param name="APart">Part name. The same as <see cref="ResolvedPartStyle"/>.</param>
    /// <returns>
    ///   During a transition, a style blending the colors of the previous and current states; otherwise the current
    ///   state as is.
    /// </returns>
    /// <remarks>
    ///   Warning: unset (clNone) is not blended: clNone is not a color but "not specified", and blending would drift
    ///   to black. If either side is unset, the current value is used as is.
    /// </remarks>
    function  BlendedPartStyle(const APart: string): TResolvedStyle;

    /// <summary>
    ///   Returns the body style with the transition applied (only colors are blended).
    /// </summary>
    /// <param name="AState">State about to be drawn. Usually pass the value Paint computed.</param>
    /// <returns>
    ///   If a transition is in progress and AState is its target state, a style blended with the previous state's
    ///   colors; otherwise <see cref="ResolvedStyle"/> as is.
    /// </returns>
    /// <remarks>
    ///   Warning: it blends only when AState is the target state: if a state on another axis than hover, such as
    ///   focus, is being drawn, blending with the previous hover color gives a wrong color. So pass the state Paint
    ///   picked and it decides.
    /// </remarks>
    function  BlendedStyle(AState: TControlStyleState): TResolvedStyle;

    /// <summary>Blends two colors applying the transition (for Paint that handles colors directly).</summary>
    /// <param name="AFrom">Color of the previous state.</param>
    /// <param name="ATo">Color of the current state.</param>
    function  BlendStateColor(AFrom, ATo: TColor): TColor;

    /// <summary>Visual state currently targeted.</summary>
    property VisualState: TControlStyleState read FVisualState;
    /// <summary>State before the transition. Meaningless once the transition ends.</summary>
    property PrevVisualState: TControlStyleState read FPrevVisualState;
    /// <summary>Transition progress (0..1). 1 means the transition has ended.</summary>
    property StateBlend: Single read FStateBlend;

    /// <summary>
    ///   Cuts off the state and part transitions in progress and settles them at the end state.
    /// </summary>
    /// <remarks>
    ///   When the theme or DPI changes, the previous values being blended no longer fit: blended with old theme colors
    ///   or old scale dimensions it looks wrong briefly. In that case it goes straight to the new values.
    ///   Warning: if a descendant class rolls its own transitions (scroll position and so on), override and cut them
    ///   too.
    /// </remarks>
    procedure SettleTransitions; virtual;

    /// <summary>Hover strength of the whole control (0..1): use it as is for overlay alpha or accent blending.
/// </summary>
    /// <returns>A rising value while entering hover, a falling one while leaving, otherwise 0.</returns>
    /// <remarks>
    ///   <see cref="BlendedStyle"/> is convenient when colors come from the style sheet; for drawing that mixes colors
    ///   or adjusts alpha directly, this one is convenient.
    /// </remarks>
    function  HoverAlpha: Single;

    /// <summary>
    ///   Returns the time (milliseconds) for the transition of this state pair. 0 or less changes at once without a
    ///   transition.
    /// </summary>
    /// <param name="AFrom">Previous state.</param>
    /// <param name="ATo">New state.</param>
    /// <remarks>
    ///   <para>The default implementation distinguishes only the "way out" (<c>ATo = ssNormal</c>) and uses
    ///   <see cref="StateFadeOutMs"/>, and <see cref="StateFadeMs"/> for the rest.</para>
    ///
    ///   <para>A control can override to give a different time per state pair: the same place as WPF's
    ///   <c>VisualTransition</c> having times per state pair.
    ///   Warning: part (item, tab) transitions go through this function too (called mapped to the hover axis).</para>
    /// </remarks>
    function  StateTransitionMs(AFrom, ATo: TControlStyleState): Integer; virtual;

    procedure ChangeHotPart(APart: Integer);

    /// <summary>Returns the hover strength (0..1) of the part: use it as is for overlay alpha.</summary>
    /// <param name="APart">ID of the part to ask about.</param>
    /// <returns>
    ///   The rising progress for the currently hot part, the falling progress for the previously hot part,
    ///   otherwise 0.
    /// </returns>
    function  PartHoverAlpha(APart: Integer): Single;

    /// <summary>Blends two colors with any progress (for per-part transitions).</summary>
    /// <param name="AFrom">Color at progress 0.</param>
    /// <param name="ATo">Color at progress 1.</param>
    /// <param name="AT">Progress (0..1). Usually pass the result of <see cref="PartHoverAlpha"/>.</param>
    /// <remarks>
    ///   Warning: unlike <see cref="BlendStateColor"/> it uses the passed progress, not the whole control's transition
    ///   progress. The rule for unset (clNone) is the same: if either side is clNone, no blending.
    /// </remarks>
    function  BlendPartColor(AFrom, ATo: TColor; AT: Single): TColor;

    /// <summary>
    ///   Returns the style of a part that is listed several times, such as items and tabs, blended by that part's
    ///   hover progress.
    /// </summary>
    /// <param name="APart">Part name (style sheet selector). For example 'tab', 'item'.</param>
    /// <param name="APartId">Part ID. Usually pass the item or tab index as is.</param>
    /// <param name="ASelected">Whether it is the selected part. If True, the selected style is used regardless of
    ///   hover.</param>
    /// <remarks>
    ///   A selected part must not have its color shaken by hover, so it is left out of the transition. The rest move
    ///   between normal and hover by <see cref="PartHoverAlpha"/>: the incoming side rises and the outgoing falls, so
    ///   when sweeping a list the items passed cool down behind.
    /// </remarks>
    function  HotPartStyle(const APart: string; APartId: Integer; ASelected: Boolean): TResolvedStyle;

    /// <summary>ID of the currently hot part. <see cref="NO_PART"/> if nothing is hot.</summary>
    property HotPart: Integer read GetHotPart;

    /// <summary>
    ///   Returns whether the ResolvedStyle/ResolvedPartStyle cache was invalidated in this call (any of theme
    ///   generation, app sheet generation, form scope sheet/generation, StyleClass stamp changed).
    ///   Subclasses that cache resolved results in their own fields (FColors and so on), such as
    ///   <see cref="TCustomGrid.InitThemeColors"/> and <see cref="TStatusBar.ThemeChanged"/>, use it to decide at each
    ///   Paint whether to refill that cache. It reuses exactly the same judgment as <see cref="CachedResolvedStyle"/>
    ///   without new comparison logic, and is safe because every call updates the internal stamps.
    /// </summary>
    /// <returns>True if the stamps changed and the cache was emptied, False if the same as before.</returns>
    function  StyleCacheStampChanged: Boolean;
    /// <summary>
    ///   Applies the style font (name/size/Bold/Italic) to the D2D canvas.
    ///   Does nothing if the style specifies no font at all (keeps the existing font).
    /// </summary>
    /// <param name="AStyle">Style the caller resolved once with ResolvedStyle and passed.</param>
    procedure StyleApplyFont(const AStyle: TResolvedStyle);
    /// <summary>
    ///   Draws the style border (color/thickness/corners). Not drawn if the color is transparent.
    ///   Unset color/thickness/corners fall back to ADef*, staying the same as the existing Theme render.
    /// </summary>
    /// <param name="ARect">Border rectangle.</param>
    /// <param name="AStyle">Resolved style.</param>
    /// <param name="ADefColor">Default border color when the style is unset.</param>
    /// <param name="ADefWidth">Default thickness when the style is unset.</param>
    /// <param name="ADefRadius">Default corner radius when the style is unset.</param>
    procedure StyleDrawBorder(const ARect: TRect; const AStyle: TResolvedStyle; ADefColor: TColor; ADefWidth: Single = 1.0; ADefRadius: Integer = 0; ABorderStyle: TBorderLineStyle = blsSolid);
    /// <summary>
    ///   Fills a box with the style background (color/corners). Not filled if the color is transparent.
    ///   Unset color/corners fall back to ADef*, staying the same as the existing Theme render.
    /// </summary>
    /// <param name="ARect">Rectangle to fill.</param>
    /// <param name="AStyle">Resolved style.</param>
    /// <param name="ADefBg">Default background color when the style is unset.</param>
    /// <param name="ADefRadius">Default corner radius when the style is unset.</param>
    procedure StyleFillBox(const ARect: TRect; const AStyle: TResolvedStyle; ADefBg: TColor; ADefRadius: Integer = 0);
    /// <summary>
    ///   Background color this control actually paints. Children look it up with <see cref="ParentBgColor"/>.
    /// </summary>
    /// <remarks>
    ///   Warning: the default implementation is <c>Color</c>. But some containers paint the theme color directly while
    ///   leaving <c>Color</c> alone (for example <c>TScrollBox</c> painted <c>Theme('bg')</c> while <c>Color</c>
    ///   stayed at the VCL default). Putting a rounded control on such a parent fills only the corner triangles with
    ///   the wrong color, so the corners look angular and rough. A container that paints directly overrides this.
    /// </remarks>
    /// <returns>Background color used in the actual render.</returns>
    function PaintedBgColor: TColor; virtual;
    procedure ColorAssigned(AValue: TColor); override;
    procedure FontColorSetAgain; override;
    function ColorGoesOverStyle: Boolean; override;
    function CountsAsColor(AValue: TColor): Boolean; override;
    function HasColor: Boolean; override;
    function BornWindowColored: Boolean; override;
    procedure SetParentColor(AValue: Boolean); override;
    /// <summary>
    ///   If True, the <c>Color</c> the app set becomes the background of this control: <see cref="ResolvedStyle"/>
    ///   puts it in the theme color's place. False by default (controls that resolve the background separately).
    /// </summary>
    function PaintsChosenColor: Boolean; virtual;
    /// <summary>Putting this value is the same as not setting <c>Color</c>. The default is <c>clNone</c> /
/// <c>clDefault</c>.</summary>
    function IsDefaultColor(AValue: TColor): Boolean; virtual;
    /// <summary>
    ///   The <c>Color</c> the app set. System colors are replaced by the theme's (<c>clWindow</c> is the content
    ///   background). False if not set.
    /// </summary>
    /// <remarks>
    ///   Giving <c>ParentColor := True</c> directly to a control with its own background, such as an input field or
    ///   list, makes the parent's color that.
    /// </remarks>
    function ChosenColor(out AColor: TColor): Boolean; virtual;
    /// <summary>
    ///   <see cref="ChosenColor"/> to paint as background. False if not set or <c>UseTheme</c> is False.
    /// </summary>
    /// <remarks>
    ///   The order of color is the control's own <c>Style</c> and <c>Color</c> > the app's CSS > the theme. Between
    ///   <c>Style</c> and <c>Color</c> the later one set wins, and if both are in the form file it is <c>Style</c>.
    ///   CSS rules that report state (<c>:disabled</c>, <c>:focus</c>, <c>:checked</c> and so on) stay above
    ///   <c>Color</c>.
    /// </remarks>
    function ChosenBackground(AState: TControlStyleState; out AColor: TColor; const APart: string = ''): Boolean;
    /// <summary>
    ///   Whether the <c>Font.Color</c> the app set becomes the text color. False if disabled or <c>ParentFont</c>. The
    ///   order is the same as <see cref="ChosenBackground"/>.
    /// </summary>
    /// <remarks>
    ///   <para>The font's initial color (<c>clWindowText</c>) and the theme's text color at that time count as not
    ///   set.</para>
    ///   <para>When asked about a part (<paramref name="APart"/>, a list item), if there is no set font color, the
    ///   <c>color</c> the app's CSS gave the control itself also answers (CSS inheritance). A color given separately
    ///   to the part comes first.</para>
    /// </remarks>
    function ChosenTextColor(AState: TControlStyleState; out AColor: TColor; const APart: string = ''): Boolean;
    /// <summary>
    ///   If True (default), the <c>Font.Color</c> the app set is put in the text color place of
    ///   <see cref="ResolvedStyle"/>.
    /// </summary>
    function PaintsChosenText: Boolean; virtual;
    /// <summary>
    ///   Whether the app set this control's <c>Font.Color</c>. The order with <c>Style</c> and CSS is not asked.
    /// </summary>
    function HasFontColor: Boolean;
    /// <summary>Whether it takes the form's (frame's) <c>Font.Color</c> and draws text in that color. Yes by default:
/// a button has its own color as in Delphi.</summary>
    function PaintsFormFontColor: Boolean; virtual;
    procedure ParentFontChanged; override;
    /// <summary>Whether the app changed the name, size or style of <c>Font</c>: False if it is as the library put it.
/// Color is not looked at.</summary>
    function FontIsChosen: Boolean;
    /// <summary>The library fills <c>Color</c>: it does not count as set by the app.</summary>
    procedure GiveColor(AColor: TColor);
    /// <summary>The library fills <c>Font.Color</c>: it does not count as set by the app.</summary>
    procedure GiveFontColor(AColor: TColor);
    function ColorForChildren: System.UITypes.TColor; override;
    /// <summary>
    ///   Background color actually painted at that child's place. Children look it up with
    ///   <see cref="ParentBgColor"/>.
    /// </summary>
    /// <remarks>
    ///   Warning: some containers cannot answer with one color. In a grid with a different background per cell
    ///   (<c>TGridPanel</c>), the color of the cell a child sits in is the color behind that child.
    ///   Without knowing that, the corner triangles of a rounded control are filled with the panel background color,
    ///   and only the four corners of a button on a dark cell show bright.
    ///   <para>The default implementation is just <see cref="PaintedBgColor"/>: containers that do not distinguish
    ///   places have nothing to override.</para>
    /// </remarks>
    /// <param name="AChild">Child control asking.</param>
    /// <returns>Background color of that place.</returns>
    function PaintedBgColorFor(AChild: TControl): TColor; virtual;
    /// <summary>
    ///   Background color this control actually painted at that rectangle.
    /// </summary>
    /// <remarks>
    ///   Warning: most containers cannot answer with one color. If different colors are painted per area, such as
    ///   title band, footer band and grid cells, and children are told the single panel color, the corner triangles of
    ///   a rounded child are filled with the wrong color and only the four corners seem to float.
    ///   <para>Not who the child is but where it sits decides the answer, so the basis is coordinates. A container
    ///   that overrides just this gives the right color to a button on the title row, a panel on the footer, or
    ///   whatever someone later attaches anywhere.
    ///   <see cref="PaintedBgColorFor"/> only passes the child's <c>BoundsRect</c> to this function.</para>
    ///   <para>The default implementation is just <see cref="PaintedBgColor"/>: containers painting one color have
    ///   nothing to override.</para>
    /// </remarks>
    /// <param name="ARect">Place asked about (client coordinates of this control).</param>
    /// <returns>Background color of that place.</returns>
    function PaintedBgColorAt(const ARect: TRect): TColor; virtual;
    /// <summary>
    ///   Resolves the text color. If the color is transparent, ADraw=False (do not draw).
    ///   Falls back to ADefColor if unset.
    /// </summary>
    /// <param name="AStyle">Resolved style.</param>
    /// <param name="ADefColor">Default text color when the style is unset.</param>
    /// <param name="ADraw">True if it must be drawn, False if transparent.</param>
    /// <returns>Text color to use (meaningless if ADraw=False).</returns>
    function  StyleTextColor(const AStyle: TResolvedStyle; ADefColor: TColor; out ADraw: Boolean): TColor;
    /// <summary>
    ///   Called on theme change. Update colors in subclasses.
    /// </summary>
    procedure ThemeChanged; virtual;

    /// <summary>
    ///   D2D canvas. Usable after calling InitD2D.
    /// </summary>
    property D2D: TD2DCanvas read FD2DCanvas;

    /// <summary>
    ///   Font size (pt) the library last set. If the current <c>Font.Size</c> equals this value, it means "nobody has
    ///   touched it yet", and only then does density change the text.
    /// </summary>
    /// <remarks>
    ///   Warning: <c>ParentFont</c> cannot be used to judge: the moment the constructor assigns the font, the VCL
    ///   <c>TControl.FontChanged</c> turns <c>ParentFont</c> off.
    ///   If a descendant constructor assigns the font again, this value must be reseeded right after.
    /// </remarks>
    property BaseFontSize: Integer read FBaseFontSize write FBaseFontSize;
    /// <summary>
    ///   Applies the resolved density to its own size. The default implementation does nothing: only input controls
    ///   override it. Panels and containers only pass density down to children and do not change their own size.
    /// </summary>
    /// <param name="ADensity">Density to apply. <c>cdDefault</c> does not arrive.</param>
    procedure ApplyDensity(ADensity: TDensity); virtual;
    /// <summary>
    ///   VCL scale change hook. With <c>isDpiChange=True</c> (actual monitor DPI change), <c>TFont.ScaleForDPI</c>
    ///   changes <c>Height</c> and <c>PixelsPerInch</c> together so <c>Font.Size</c> is preserved, and
    ///   <see cref="BaseFontSize"/> stays valid. <c>ScaleBy</c> (for example a form's <c>ZoomPercent</c>), however,
    ///   changes only <c>Font.Height</c> so <c>Size</c> differs, and left alone every later <c>ApplyDensity</c> would
    ///   mistake it as "the developer touched the font" and never touch the font size again.
    ///   So the reference value is reseeded only when it is not a DPI change.
    /// </summary>
    procedure Loaded; override;
    /// <summary>
    ///   <c>Loaded</c> is not called for controls created at runtime. The moment the parent is actually attached is
    ///   when the parent chain comes to exist, so density is resolved again here.
    ///   Warning: a <c>CM_PARENTCHANGED</c> message does not exist in the VCL, so the virtual method <c>SetParent</c>
    ///   is overridden instead: during streaming (<c>csLoading</c>) <c>Loaded</c> handles it, so it is skipped.
    ///   Warning: it is called with <c>UpdateDensity(True)</c>: runtime-created controls get a parent chain only
    ///   through this path, so this is the only point to apply the global <c>ControlDensity</c> default (safe because
    ///   they are controls with no .dfm height).
    /// </summary>
    procedure SetParent(AParent: TWinControl); override;
    /// <summary>
    ///   Resolved density (cache). Stored so that <c>Paint</c> does not walk the parent chain every time.
    ///   <c>cdNormal</c> if nothing is specified.
    /// </summary>
    property ResolvedDensity: TDensity read FResolvedDensity;
    /// <summary>
    ///   Parent (container) background color. Used to fill the corner triangles of rounded controls with the parent
    ///   color, preventing the D2D artifact of white dots showing through. Theme('bg') if none.
    /// </summary>
    function  ParentBgColor: TColor;
    /// <summary>
    ///   Color this control paints as background. If <c>Transparent</c>, returns the parent color.
    /// </summary>
    /// <param name="ADefault">Color to use when not transparent (usually the value resolved from style/theme).
    ///   </param>
    /// <returns>Color to paint the background with.</returns>
    /// <remarks>
    ///   Warning: controls that paint a background go through this. If each checked <c>Transparent</c> itself, only
    ///   the control that omitted the check would silently not respond, which is the hardest defect to notice: "some
    ///   work and some do not".
    /// </remarks>
    function  BackgroundColor(const ADefault: TColor): TColor;
    /// <summary>
    ///   Style resolved by StyleClass + state (the caller falls back to Theme for unset fields).
    /// </summary>
    /// <param name="AState">Control state to look up (Normal/Hover/Focus/Pressed/Disabled).</param>
    /// <returns>Cascade-merged TResolvedStyle. If no rule matches, a style filled with unset sentinels.</returns>
    function  ResolvedStyle(AState: TControlStyleState): TResolvedStyle;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
    /// <summary>Records the font size, <c>TabStop</c>, <c>ShowHint</c> and <c>ParentShowHint</c> after the constructor
/// chain ends as the defaults.</summary>
    /// <remarks>
    ///   Warning: descendant constructors change these values (an edit does <c>TabStop := True</c>), so they cannot be
    ///   known in the ancestor constructor.
    ///   Values equal to these are not written to the form file: the same constructor sets the same value on
    ///   reading, so the meaning is the same.
    /// </remarks>
    procedure AfterConstruction; override;

    /// <summary>Creates a child control and puts it on this container.</summary>
    /// <param name="AName">
    ///   Control name. It is used as the UIA AutomationId, so automation and accessibility can address this control.
    ///   Left unnamed for an empty string.
    /// </param>
    /// <param name="AText">Text to show. Not touched for an empty string.</param>
    /// <param name="AX">Left. Logical value at 96 DPI.</param>
    /// <param name="AY">Top. Logical value at 96 DPI.</param>
    /// <param name="AW">Width. Logical value at 96 DPI.</param>
    /// <param name="AH">Height. Logical value at 96 DPI.</param>
    /// <returns>The created control.</returns>
    /// <exception cref="EControlError">
    ///   When <c>AText</c> is passed but the control does not take text.
    /// </exception>
    /// <exception cref="EComponentError">
    ///   When the same name already exists under the same Owner, or the name is not a valid identifier.
    /// </exception>
    /// <remarks>
    ///   Warning: three things this method takes care of: creation, the order of setting <c>Parent</c> before
    ///   <c>SetBounds</c>, and <see cref="Sc"/> scaling. When written by hand, the places where these three get
    ///   missed are predictable, and all three show only on screen after compiling fine.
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

    /// <summary>Puts the text to show into its proper place in this control.</summary>
    /// <param name="AValue">Text to put.</param>
    /// <returns>True if this control takes text. False if not overridden.</returns>
    /// <remarks>
    ///   Warning: the control decides the proper place: <c>Caption</c> for labels and buttons, <c>Text</c> for input
    ///   fields. The caller does not need to know which property.
    ///   Used where text must be put without knowing the kind of control, such as
    ///   <see cref="Vcl.Forms.TCustomForm.AddControl"/>.
    ///
    ///   Warning: the default implementation does nothing and returns False. So the caller can tell "a control that
    ///   does not take text" apart without silently passing over it: discarding the return value loses that
    ///   mechanism, so do not discard it.
    /// </remarks>
    function SetDisplayText(const AValue: string): Boolean; virtual;

    /// <summary>
    ///   Values that can be chosen in this field. An empty array if it is not a choosing field.
    /// </summary>
    /// <returns>List of choices. The order is as seen on screen.</returns>
    /// <remarks>
    ///   Warning: it goes into the tool schema extracted with <see cref="AgentField"/>: without it a model invents
    ///   items that do not exist (such as putting "unknown" into "gender").
    ///
    ///   Warning: it is kept separately because <c>UIAElements</c> cannot replace it. That one is not "values that can
    ///   be chosen" but all internal logical elements of the control: a date field gives segments (year, month,
    ///   day), a combo gives the drop-down button. Moreover, for accessibility a combo deliberately does not give its
    ///   items (the popup's list handles them when open), and a list with many items gives only what is on screen.
    ///   Neither can be used as schema choices.
    ///
    ///   Warning: it gives names people read, not values: that is what a model answers with, and when filling, items
    ///   are found by that name too.
    /// </remarks>
    function AgentOptions: TArray<string>; virtual;

    /// <summary>Tells assistive technology that the child list changed (items added, deleted, sorted, filtered).
/// </summary>
    /// <remarks>
    ///   Warning: UIA clients cache children: without the notice they hold a stale list and screen readers read items
    ///   that are not there. Especially serious in controls with filters.
    ///   <para>It is a structure change, not a value change (<see cref="NotifyUIAProperty"/>): if only the caption of
    ///   the same item changed, do not call this.</para>
    ///   <para>Warning: unlike other notifications it is public: collections holding items (<c>TItems</c>) call it
    ///   from outside, and apps managing their own list must be able to use it too.</para>
    /// </remarks>
    procedure NotifyUIAStructureChanged;

    /// <summary>
    ///   Registers an anonymous method handler for a key combination. Returns itself for chaining.
    /// </summary>
    /// <param name="AKey">Virtual key code (VK_*).</param>
    /// <param name="AProc">Handler to run. Setting <c>AHandled := True</c> blocks default handling.</param>
    /// <param name="AShift">Required modifier combination. None by default (matches only when pressed without
    ///   modifiers).</param>
    /// <returns>Itself, for chaining.</returns>
    /// <remarks>
    ///   No need to make a descendant class or grow a case statement in <c>OnKeyDown</c> to handle keys.
    ///   <code>
    ///   LList
    ///     .AddKeyEvent(VK_HOME, procedure(ASender: TObject; AShift: TShiftState; var AHandled: Boolean)
    ///       begin
    ///         GoFirst;
    ///         AHandled := True;
    ///       end)
    ///     .AddKeyEvent(VK_END, procedure(ASender: TObject; AShift: TShiftState; var AHandled: Boolean)
    ///       begin
    ///         GoLast;
    ///         AHandled := True;
    ///       end);
    ///   </code>
    ///   Registered handlers are checked in <c>KeyDown</c> before default handling.
    /// </remarks>
    function AddKeyEvent(AKey: Word; AProc: TKeyProc;
      AShift: TShiftState = []): TCustomControl;
    /// <summary>Removes all registered key handlers.</summary>
    procedure ClearKeyEvents;

    /// <summary>
    ///   Locks screen updates. While locked, <c>Invalidate</c> is deferred, and the matching <see cref="EndUpdate"/>
    ///   repaints only once.
    /// </summary>
    /// <remarks>
    ///   Repainting on every change, such as adding many items to a collection, flickers.
    ///   Being in <c>TCustomControl</c>, every platform control gets it without its own implementation.
    ///   Nested calls are possible, and it actually repaints only when the count reaches 0.
    ///   <code>
    ///   LList.BeginUpdate;
    ///   try
    ///     for var I := 1 to 1000 do
    ///       LList.Items.Add(...);
    ///   finally
    ///     LList.EndUpdate;   // paints only once here
    ///   end;
    ///   </code>
    /// </remarks>
    procedure BeginUpdate;
    /// <summary>
    ///   Releases the <see cref="BeginUpdate"/> lock. On the last pair, repaints if an update was deferred.
    ///   Unmatched calls are ignored (the count does not go negative).
    /// </summary>
    procedure EndUpdate;
    /// <summary>Whether updates are currently locked.</summary>
    function  UpdateLocked: Boolean;

    /// <summary>Requests a screen update. If locked, deferred and handled in EndUpdate.</summary>
    procedure Invalidate; override;

    /// <summary>
    ///   Called before the control draws itself. Setting <c>ADefaultDraw := False</c> skips the control's default
    ///   render, giving full owner-draw.
    /// </summary>
    /// <remarks>
    ///   All platform controls call <c>BeginD2DPaint</c> on the first line of Paint, so hooking that point gives owner-draw
    ///   to every control without modifying the controls.
    /// </remarks>
    property OnBeforePaint: TPaintEvent read FOnBeforePaint write FOnBeforePaint;
    /// <summary>
    ///   Called after the control finishes drawing. Used to draw on top of the default render.
    ///   The <c>ADefaultDraw</c> argument is meaningless here.
    /// </summary>
    property OnAfterPaint: TPaintEvent read FOnAfterPaint write FOnAfterPaint;

    /// <summary>
    ///   IThemeable implementation. Calls ThemeChanged.
    /// </summary>
    procedure ApplyTheme; virtual;

    /// <summary>
    ///   Measures the D2D pixel width of text in the current control font.
    ///   Can be called without BeginDraw, so it is safe at layout (CalcWidth) time. Removes the difference where GDI
    ///   TextExtent measured the Hangul ClearType width too narrow.
    /// </summary>
    function MeasureTextWidth(const AText: string): Integer;

    /// <summary>
    ///   Measures the D2D pixel height of text in the current control font.
    ///   Pairs with <see cref="MeasureTextWidth"/> and likewise can be called without BeginDraw.
    /// </summary>
    /// <remarks>
    ///   Warning: it works without a window (handle). <c>Canvas.TextHeight</c> has <c>TControlCanvas</c> read
    ///   <c>Handle</c> to get a DC and so creates the window, and called before there is a Parent (constructor,
    ///   CM_FONTCHANGED) it dies with <c>EInvalidOperation: Control has no parent window</c>. Controls that use line
    ///   height in layout calculation should use this instead.
    /// </remarks>
    function MeasureTextHeight(const AText: string): Integer;

    /// <summary>Minimum height: resize limit. A logical value at 96 DPI.</summary>
    /// <remarks>
    ///   Warning: do not put physical pixels. The current scale is applied with <see cref="Sc"/> where used, so an
    ///   already scaled value here is multiplied twice at high scale.
    /// </remarks>
    property MinHeight: Integer read FMinHeight write FMinHeight;
    /// <summary>Minimum width: resize limit. A logical value at 96 DPI.</summary>
    /// <remarks>Warning: do not put physical pixels: see <see cref="MinHeight"/>.</remarks>
    property MinWidth: Integer read FMinWidth write FMinWidth;
    /// <summary>
    ///   Resizable edges. An empty set disables resizing.
    /// </summary>
    property ResizeEdges: TResizeEdges read FResizeEdges write FResizeEdges;
    /// <summary>
    ///   IUIAAutomationId implementation: the UIA provider reads it as the AutomationId property value.
    ///   If an empty string is returned, the provider falls back to the component <c>Name</c>.
    /// </summary>
    /// <returns>Value of the <see cref="AutomationId"/> property (an empty string if not specified).</returns>
    function UIAAutomationId: string;

    /// <summary>
    ///   Propagates density re-resolution to the child tree. It stops at a child that states its own density: that
    ///   child is responsible below it.
    /// </summary>
    /// <remarks>
    ///   Warning: call only from <c>SetDensity</c> (and <c>TCustomForm.UpdateDensity</c>). The load path already
    ///   sweeps via each control's <c>Loaded</c>/<c>SetParent</c>, so recursing here would be O(n²). It is
    ///   <c>public</c>, not <c>protected</c>: <c>TCustomForm</c> (another unit, not a descendant of
    ///   <c>TCustomControl</c>) calls it when recursively updating children.
    /// </remarks>
    procedure PropagateDensity;
    /// <summary>IDensityScope: the density this control specified.</summary>
    function  ScopeDensity: TDensity;

    /// <summary>
    ///   Gives focus. If it is in a state that cannot take focus, silently passes over: unlike the VCL it does not
    ///   raise <c>EInvalidOperation</c>.
    /// </summary>
    /// <remarks>
    ///   Trying to give focus to a control on a hidden tab page, a form not yet shown, or a disabled control makes the
    ///   VCL raise an exception. Focus is a convenience action, so there is no reason for failure to be an exception:
    ///   if it cannot be given, do not give it.
    ///   <para>If success must be known, use <see cref="TrySetFocus"/>.</para>
    /// </remarks>
    procedure SetFocus; override;
    /// <summary>Tries focus and returns whether it was actually received.</summary>
    /// <returns>True if focus was given, False if skipped because it could not take it.</returns>
    function  TrySetFocus: Boolean;
    /// <summary>
    ///   Records the current <c>Font.Size</c> again as the library reference value.
    ///   Call it right after an outer control assigns the font of a child instance.
    /// </summary>
    /// <remarks>
    ///   Warning: if not called, the child is mistaken for "a control whose font the developer set" and density never
    ///   touches its font size again.
    /// </remarks>
    procedure SyncBaseFontSize;
    /// <summary>
    ///   Takes the current font size as "the default the library set": if density set the size, it is not a font the
    ///   developer chose, so it is not written to the <c>.form</c>. Density handling that reseeds
    ///   <see cref="BaseFontSize"/> calls it too.
    /// </summary>
    procedure AdoptFontSizeAsDefault;
    /// <summary>
    ///   Resolves density in three levels and, if one is specified, calls <see cref="ApplyDensity"/>.
    ///   If none is specified, the size is not touched, so existing forms do not regress.
    /// </summary>
    /// <param name="AAllowGlobal">
    ///   Warning: only <c>SetParent</c> passes <c>True</c>. Whether the global <c>ControlDensity</c> default may be
    ///   applied to the size: allowed only for runtime-created controls (with no <c>.dfm</c> height). The
    ///   <c>Loaded</c>, <c>SetDensity</c> and <see cref="PropagateDensity"/> paths call without this argument
    ///   (default <c>False</c>), so that the form file height of controls placed in the designer is not overwritten
    ///   by the global value.
    /// </param>
    /// <remarks>Warning: it is <c>public</c>, not <c>protected</c>: <c>TCustomForm</c> in another unit calls it when
    ///   updating children.</remarks>
    procedure UpdateDensity(AAllowGlobal: Boolean = False);
  published
    /// <summary>
    ///   Stable identifier by which UI Automation (UIA) addresses this control. Exposed as is as the UIA AutomationId
    ///   property, the target of the <c>find({ automationId: '...' })</c> selector.
    ///   Left empty, the component <c>Name</c> (for example <c>btnSave</c>) is used automatically, so most forms have
    ///   stable selectors without specifying anything. It does not waver when caption or language changes, so in
    ///   automated tests this value is recommended over Name (caption).
    ///   Specify it only when an identifier different from the component name is wanted.
    /// </summary>
    property AutomationId: string read FAutomationId write FAutomationId;

    /// <summary>
    ///   CSS style classes (several separated by spaces). Repaints on change. It is published so that the form file
    ///   (.form) can read it: if public, <c>StyleClass = "..."</c> in the file is silently ignored.
    /// </summary>
    property StyleClass: string read FStyleClass write SetStyleClass;

    /// <summary>
    ///   The business name of the value this field holds (e.g. <c>'이름'</c>, <c>'생년월일'</c>).
    ///   When left empty (default) this control is not a target of auto-fill.
    /// </summary>
    /// <remarks>
    ///   Warning: this is different from <c>AutomationId</c> (= the component <c>Name</c>, e.g. <c>edtName</c>).
    ///   That one is the identifier a program points at; this one is the name a person says.
    ///   Matching a value that came from speech or natural language to a field must use the latter — the user says
    ///   "이름", not <c>edtName</c>.
    ///
    ///   Warning: it also differs from <c>DataField</c> (DB binding). It is not named <c>FieldName</c>
    ///   because that word already means a DB field name in this repository
    ///   (<c>SCMemoryDataSet</c>, <c>SCPivotTypes</c>, <c>SCReport.Classes</c>). Using the same name with
    ///   another meaning would make a reader of the form take it as the place to write a DB column.
    ///
    ///   Warning: nothing is filled when it is empty (opt-in). If every field on a form were a target automatically,
    ///   password and internal fields would be overwritten with values from outside — name the places to fill
    ///   explicitly.
    ///
    ///   <para>The name written here becomes the argument name in the AI tool schema as is, so adding a field to the
    ///   form grows the schema by itself. A hand-written schema drifts from the form, and the drift shows up
    ///   silently as wrong values.</para>
    /// </remarks>
    property AgentField: string read FAgentField write FAgentField;

    /// <summary>
    ///   Extra note for whoever fills this field (optional). When left empty, nothing is sent.
    /// </summary>
    /// <remarks>
    ///   Warning: it does not fall back to <c>Hint</c>. Phrases such as "원 단위 정수로", "YYYY-MM-DD" or
    ///   "우편번호 제외한 도로명만" are addressed to the machine, not text to show the user —
    ///   written in <c>Hint</c> they appear in the tooltip as is.
    ///   <para>Moreover, in edit controls <c>Hint</c> is already <c>UIAName</c> (= the field's name), so sending it
    ///   as a description too would put the same words in twice, as name and description. It only adds
    ///   length.</para>
    ///
    ///   <para>Warning: do not write it for a field whose name is already clear. Adding a note to "이름" or
    ///   "전화번호" only adds length. It pays off in fixed cases — two fields with the same name
    ///   (home/work address), an ambiguous unit (amount, period), a rule (age counted in full years), or a fussy format
    ///   (one example is better than ten lines of description).</para>
    /// </remarks>
    property AgentHint: string read FAgentHint write FAgentHint;

    { Warning: VCL drag and drop is republished once, here.
      It is protected in TControl, so each standard VCL control reopens it as published in every concrete
      class. Without this, compilation breaks at the very moment a standard control is swapped for an SC one,
      and the app has to work around it with an empty derived class that only raises visibility.
      Putting it on the base opens it for every descendant — it is not repeated per control. }
    property DragCursor;
    property DragKind;
    property DragMode;
    property OnDragDrop;
    property OnDragOver;
    property OnEndDrag;
    property OnStartDrag;

    /// <summary>
    ///   Whether colors change gradually when the state changes (mouse hover, press and so on).
    /// </summary>
    /// <remarks>
    ///   <para>The default follows the global <see cref="AnimateStateChangesDefault"/> — the whole app can be turned
    ///   off with one line. Where Windows "Animation effects" is off, transitions are skipped regardless of this
    ///   value (the engine decides).</para>
    ///
    ///   <para>Warning: it is visible only when the derived class calls <c>ChangeVisualState</c> and paints with
    ///   <c>BlendedPartStyle</c>. This switch alone does nothing.</para>
    /// </remarks>
    property AnimateStateChanges: Boolean read FAnimateStateChanges
      write FAnimateStateChanges default True;

    /// <summary>
    ///   Opacity of this whole control (0 = transparent to 255 = opaque).
    ///   Applied uniformly to every element this control draws.
    /// </summary>
    /// <remarks>
    ///   Warning: giving alpha with <c>PushLayer</c> creates an intermediate surface that breaks ClearType text
    ///   inside it. So it is implemented with <c>TD2DCanvas.GlobalAlpha</c> (multiplied into brush alpha), not a
    ///   layer.
    ///   <para>This is a windowed control, so the parent does not show through — it is opacity over the control's own
    ///   background. To blend with the parent background, the control paints its background with
    ///   <c>ParentBgColor</c>.</para>
    ///   <para>Warning: it is published, not public — for property animation that looks it up through RTTI
    ///   (<c>TAnimate.Byte_(Ctrl, 'Opacity', ...)</c>) and for designer exposure.
    ///   The default is 255, so it is not written to the form file unless changed.</para>
    /// </remarks>
    property Opacity: Byte read FOpacity write SetOpacity default 255;

    /// <summary>
    ///   Paints the background with the color the parent painted at that spot instead of its own theme color.
    /// </summary>
    /// <remarks>
    ///   Warning: this is not real transparency. It is a windowed control, so the parent's pixels do not actually
    ///   show through — it only asks <c>ParentBgColor</c> and paints the same color.
    ///   On a solid background it cannot be told apart, so in practice it equals transparency; on a gradient or
    ///   picture background a seam shows (then make the parent solid or use a graphic control).
    ///
    ///   Warning: why it is needed: sliders and checkboxes paint their background with <c>Theme('bg')</c>, and if the
    ///   form or panel paints with another token, a box of a different color remains where the control is.
    ///
    ///   Warning: <c>csOpaque</c> is not removed (unlike in graphic controls). We paint the whole background, so
    ///   there is no reason to remove it, and removing it brings back the white flicker on resize.
    /// </remarks>
    property Transparent: Boolean read FTransparent write SetTransparent default False;

    /// <summary>
    ///   Density of this control (and its children). <c>cdDefault</c> follows the parent scope or the global one.
    ///   Set it on a panel or form and every input control inside follows.
    /// </summary>
    property Density: TDensity read FDensity write SetDensity default cdDefault;

    /// <summary>
    ///   Whether this control follows theme colors. Default True.
    /// </summary>
    /// <remarks>
    ///   <para>When False, the background uses the <c>Color</c> you set and text uses the <c>Font.Color</c> you set —
    ///   this control keeps its colors when the theme changes. Use it where the color must not depend on the theme,
    ///   such as a banner with a brand color or an indicator whose meaning is tied to color (red = danger).</para>
    ///
    ///   <para>Warning: a color set by a stylesheet still wins — this switch turns the places that would fall back to
    ///   the theme when nobody specified a color into the control's own values.
    ///   If only <c>Color</c> is set, the text is a color readable on it (white or dark gray); if neither is set, it
    ///   is the same as leaving the switch on.</para>
    ///
    ///   <para>Warning: places with no matching property on the control, such as borders and accent colors, still
    ///   follow the theme. To fix those too, set them in a stylesheet.</para>
    /// </remarks>
    property UseTheme: Boolean read FUseTheme write SetUseTheme default True;

    // IDE form designer exposure — common VCL properties/events (inherited by descendant platform controls).

    property Align;
    { As in Delphi, every control can write these to the form file (margins default to 3, used only when AlignWithMargins is on) }

    property AlignWithMargins;
    property Margins;
    property Anchors;
    property Constraints;
    property Enabled;
    /// <summary>
    ///   Font. The default is the platform screen font (the language's <c>system.font</c>) and the size the control's
    ///   constructor set — left as is, it is not written to the form file.
    /// </summary>
    /// <remarks>
    ///   Warning: since it is not written, running in another language follows that language's screen font.
    ///   Once you change the font, the value is saved.
    /// </remarks>
    property Font stored IsSCFontStored;
    property Hint;
    /// <summary>Whether to follow the parent font. Default False — platform controls are born with the platform screen font (so False is not saved).</summary>
    property ParentFont default False;
    /// <summary>Whether to follow the parent's <c>ShowHint</c>. Not written to the form file if it is the value the constructor set.</summary>
    property ParentShowHint stored IsSCParentShowHintStored nodefault;
    /// <summary>
    ///   Menu shown on right-click, Shift+F10 or the app key (a component implementing
    ///   <see cref="IControlContextMenu"/>, usually <c>TPopupMenu</c>).
    /// </summary>
    /// <remarks>
    ///   <para>It is not shown if <c>OnContextPopup</c> ends with Handled.</para>
    ///   <para>Warning: do not attach it to controls that show their own right-click menu (<c>TNavView</c> items,
    ///   <c>TPageControl</c> tabs) — it appears on top of that menu. <c>TRibbon</c> does not show its own menu when
    ///   this menu is attached.</para>
    ///   <para>Warning: the <c>Shortcut</c> of items in this menu fires from the keyboard only when focus is on this
    ///   control (or a descendant).</para>
    /// </remarks>
    property PopupMenu;
    /// <summary>Whether to show hints. Not written to the form file if it follows the parent or is the constructor's value.</summary>
    property ShowHint stored IsSCShowHintStored;
    property TabOrder;
    /// <summary>Whether Tab stops here. Not written to the form file if it is the value the constructor set.</summary>
    /// <remarks>
    ///   Warning: it is <c>nodefault</c> — with VCL's <c>default False</c>, in a control whose constructor sets True,
    ///   a value turned off to False equals the default and is not written, so it comes back on when read again.
    /// </remarks>
    property TabStop stored IsSCTabStopStored nodefault;
    property Visible;

    property OnClick;
    property OnContextPopup;
    property OnDblClick;
    property OnEnter;
    property OnExit;
    property OnKeyDown;
    property OnKeyPress;
    property OnKeyUp;
    property OnMouseDown;
    property OnMouseMove;
    property OnMouseUp;
    property OnResize;
  end;

  /// <summary>
  ///   Platform graphic control base (no HWND, lightweight). Labels, images, separators and so on.
  ///   Renders with D2D into the HDC of the parent Canvas.
  /// </summary>
  TGraphicControl = class(TCustomWinControl, ILanguage, IThemeable, IThemeObserver,
    IUIAAutomationId)
  private
    FZoomFactor: Single;   { Accumulated app zoom factor (1.0=none): Sc reflects it too }
    FAutomationId: string;
    FD2DCanvas: TD2DCanvas;
    FStyleClass: string;
    FTransparent: Boolean;
    FUseTheme: Boolean;

    { ResolvedStyle result cache — key = state. Same reason and same invalidation rule as
      TCustomControl.FStyleCache (see CachedResolvedStyle). This class has no ResolvedPartStyle, so
      no part compartment is needed. }
    FStyleCache: TDictionary<TControlStyleState, TResolvedStyle>;
    { Vcl.StyleBridge.AuthoredStyleGeneration of the cached styles: the application's CSS goes over them }
    FStyleCacheCssGen: Integer;
    FStyleCacheThemeGen: Integer;
    FStyleCacheSheetGen: Integer;
    FStyleCacheScopeSheet: TStyleSheet;
    FStyleCacheScopeGen: Integer;
    FStyleCacheStyleClass: string;

    function  CachedResolvedStyle(AState: TControlStyleState): TResolvedStyle;
    procedure SetStyleClass(const AValue: string);
    procedure SetTransparent(const AValue: Boolean);
    { If UseTheme is off, use the colors the app set }
    procedure NoThemeInto(var AStyle: TResolvedStyle);
    procedure SetUseTheme(const AValue: Boolean);
  protected
    { It is only a picture, so it does not take focus (same as VCL). Only those with TabStop on take it. }
    function FocusWithoutTabStop: Boolean; override;
    /// <summary>Right click, Shift+F10, application key: shows <c>PopupMenu</c> if <c>OnContextPopup</c> did not handle
/// it.</summary>
    procedure DoContextPopup(AMousePos: TPoint; var AHandled: Boolean); override;
    /// <summary>Written to the form file only when the font differs from the platform screen font the constructor set.</summary>
    function IsSCFontStored: Boolean;
    /// <summary>Effective PPI passed when turning a token (96 DPI px) into actual pixels: DPI × app zoom.</summary>
    /// <remarks>
    ///   Warning: passing <c>CurrentPPI</c> as it is to token functions such as <c>ControlHeightFor</c> or
    ///   <c>TypeScaleSize</c> misses the app zoom. Worse, they are called from <c>ApplyDensity</c>, which puts fonts
    ///   and heights enlarged by zoom back to the token values: labels get bigger while only edits stay at the
    ///   original size, because propagating density again after attaching a frame made the edit restore its own font.
    ///   <para>Warning: this is not used for font pt: the canvas does pt→px with <c>PPI</c>, so multiplying DPI again
    ///   here would double it. For pt multiply only <c>ZoomFactor</c>.</para>
    /// </remarks>
    function  ControlPPI: Integer;
    /// <summary>Accumulated factor of app zoom (<c>ZoomPercent</c>). 1.0 = no zoom.</summary>
    /// <remarks>
    ///   Warning: app zoom does not change <c>CurrentPPI</c>. The VCL's <c>TControl.ChangeScale</c> does
    ///   <c>if isDpiChange then FCurrentPPI := M</c>, so with zoom coming through <c>ScaleBy</c> only sizes and fonts
    ///   grow and <c>CurrentPPI</c> stays. So a control using only <c>Sc()</c> misses the zoom entirely: only the text
    ///   grows, row heights and padding stay at 100% and get cut off.
    ///   <para>The zoom is accumulated here so that <c>Sc()</c> reflects both DPI and zoom. Then controls already
    ///   using <c>Sc()</c> follow the zoom without changes.</para>
    /// </remarks>
    property ZoomFactor: Single read FZoomFactor;
    /// <summary>Tells that the font or scale changed and the layout calculated from text is invalid.</summary>
    /// <remarks>
    ///   Warning: a control that fixes its size by text width must override this.
    ///   A control that measures item widths once and caches them, such as menu bar and toolbar, keeps the cached
    ///   width when the font grows later, and the text is cut with an ellipsis (…) ("도움말(H)" (Help) → "도움말(…").
    ///   Short captions are absorbed by the padding and look fine, so it shows only on long items, and the cause is
    ///   then sought somewhere other than layout.
    ///   <para>The default implementation only repaints. A control that caches layout also invalidates it.</para>
    /// </remarks>
    procedure MetricsChanged; virtual;
    procedure FontApplied; override;
    procedure ChangeScale(M, D: Integer; isDpiChange: Boolean); override;
    /// <summary>Sets the canvas to this control's scale and font (shared by measuring and drawing).</summary>
    /// <remarks>
    ///   Warning: the measuring path and the drawing path must go through the same preparation. If only drawing sets
    ///   the scale and measuring omits it, the drawn text is wider than the measured width and items are cut with an
    ///   ellipsis (…) ("파일" (File) → "파…"). At 96 DPI both happen to be equal, so it does not show.
    ///   <para>So the preparation is kept in this one place and <c>BeginD2DPaint</c>, <c>InitD2D</c> and
    ///   <c>MeasureTextWidth</c> all call it, so that fixing only one side cannot happen.</para>
    /// </remarks>
    procedure PrepareCanvasFont;
    /// <summary>Raises a 96 DPI logical value to this control's current scale.</summary>
    /// <remarks>
    ///   Warning: drawing, layout and hit testing must all go through this. Scaling only one place puts the visible
    ///   place and the place that takes clicks out of step, and since development is at 96 DPI it does not show: a
    ///   defect only at high scale.
    ///   Keep size constants at 96 DPI, name them with <c>_96</c> to pin "raise when used", and pass them through
    ///   this function where used.
    ///   Warning: not used for font size (pt): the VCL scales fonts separately, so multiplying here again grows it
    ///   twice.
    /// </remarks>
    /// <param name="AValue">Value at 96 DPI.</param>
    /// <returns>Pixel value at the current DPI.</returns>
    function  Sc(AValue: Integer): Integer; overload;
    /// <summary>Raises a 96 DPI logical value to the current scale (real number: for line thickness and radius).
/// </summary>
    /// <param name="AValue">Value at 96 DPI.</param>
    /// <returns>Pixel value at the current DPI.</returns>
    function  Sc(AValue: Single): Single; overload;
    procedure ApplyLanguage; virtual;
    /// <summary>
    ///   Starts D2D painting.
    /// </summary>
    function BeginD2DPaint: Boolean;
    /// <summary>
    ///   Draws with D2D. Override in subclasses.
    /// </summary>
    /// <remarks>Warning: it must open (<c>BeginD2DPaint</c>) and close (<c>D2D.EndDraw</c>) the frame itself.
    ///   New controls use <see cref="DoPaintD2D"/>, where the base opens and closes it.</remarks>
    procedure DoPaint; virtual;
    /// <summary>
    ///   What to draw — the base opens and closes the frame. Same contract as <see cref="TCustomControl.DoPaintD2D"/>.
    /// </summary>
    /// <param name="ACanvas">The already opened D2D canvas (same as <see cref="D2D"/>).</param>
    /// <remarks>Warning: leaving early with <c>Exit</c> is fine — the base's <c>finally</c> does the closing.</remarks>
    procedure DoPaintD2D(ACanvas: TD2DCanvas); virtual;
    /// <summary>When the parent repaints, anything drawn on Canvas outside <c>Paint</c> is erased too (same as Delphi).</summary>
    procedure ParentInvalidated; override;
    /// <summary>
    ///   If <see cref="DoPaintD2D"/> is overridden, opens the frame, calls it and always closes it. Otherwise
    ///   <see cref="DoPaint"/>.
    /// </summary>
    procedure Paint; override;
    /// <summary>
    ///   Style resolved from StyleClass + state (callers fall back to Theme for unset fields).
    /// </summary>
    /// <param name="AState">Control state to query.</param>
    /// <returns>The cascade-merged TResolvedStyle.</returns>
    function  ResolvedStyle(AState: TControlStyleState): TResolvedStyle;
    /// <summary>
    ///   Applies the style font (name/size/Bold/Italic) to the D2D canvas.
    ///   Does nothing if the style specifies no font at all (keeps the existing font).
    /// </summary>
    /// <param name="AStyle">Style the caller resolved once with ResolvedStyle and passed.</param>
    procedure StyleApplyFont(const AStyle: TResolvedStyle);
    /// <summary>
    ///   Draws the style border (color/thickness/corners). Not drawn if the color is transparent.
    ///   Unset color/thickness/corners fall back to ADef*, staying the same as the existing Theme render.
    /// </summary>
    /// <param name="ARect">Border rectangle.</param>
    /// <param name="AStyle">Resolved style.</param>
    /// <param name="ADefColor">Default border color when the style is unset.</param>
    /// <param name="ADefWidth">Default thickness when the style is unset.</param>
    /// <param name="ADefRadius">Default corner radius when the style is unset.</param>
    procedure StyleDrawBorder(const ARect: TRect; const AStyle: TResolvedStyle; ADefColor: TColor; ADefWidth: Single = 1.0; ADefRadius: Integer = 0; ABorderStyle: TBorderLineStyle = blsSolid);
    /// <summary>
    ///   Fills a box with the style background (color/corners). Not filled if the color is transparent.
    ///   Unset color/corners fall back to ADef*, staying the same as the existing Theme render.
    /// </summary>
    /// <param name="ARect">Rectangle to fill.</param>
    /// <param name="AStyle">Resolved style.</param>
    /// <param name="ADefBg">Default background color when the style is unset.</param>
    /// <param name="ADefRadius">Default corner radius when the style is unset.</param>
    procedure StyleFillBox(const ARect: TRect; const AStyle: TResolvedStyle; ADefBg: TColor; ADefRadius: Integer = 0);
    /// <summary>
    ///   Background color this control actually paints. Children look it up with <see cref="ParentBgColor"/>.
    /// </summary>
    /// <remarks>
    ///   Warning: the default implementation is <c>Color</c>. But some containers paint the theme color directly while
    ///   leaving <c>Color</c> alone (for example <c>TScrollBox</c> painted <c>Theme('bg')</c> while <c>Color</c>
    ///   stayed at the VCL default). Putting a rounded control on such a parent fills only the corner triangles with
    ///   the wrong color, so the corners look angular and rough. A container that paints directly overrides this.
    /// </remarks>
    /// <returns>Background color used in the actual render.</returns>
    function PaintedBgColor: TColor; virtual;
    /// <summary>
    ///   Parent (container) background color. Used to fill the corner triangles of rounded controls with the parent
    ///   color, preventing the D2D artifact of white dots showing through. Theme('bg') if none.
    /// </summary>
    function ParentBgColor: TColor;
    /// <summary>
    ///   Resolves the text color. If the color is transparent, ADraw=False (do not draw).
    ///   Falls back to ADefColor if unset.
    /// </summary>
    /// <param name="AStyle">Resolved style.</param>
    /// <param name="ADefColor">Default text color when the style is unset.</param>
    /// <param name="ADraw">True if it must be drawn, False if transparent.</param>
    /// <returns>Text color to use (meaningless if ADraw=False).</returns>
    function  StyleTextColor(const AStyle: TResolvedStyle; ADefColor: TColor; out ADraw: Boolean): TColor;
    procedure ThemeChanged; virtual;

    /// <summary>
    ///   D2D canvas. Use after BeginD2DPaint.
    /// </summary>
    property D2D: TD2DCanvas read FD2DCanvas;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;

    /// <summary>Calls <see cref="ThemeChanged"/> so that it repaints with the current theme.</summary>
    procedure ApplyTheme; virtual;
    /// <summary>Measures the D2D pixel width of text with the current font and DPI.</summary>
    /// <returns>Width in pixels. 0 if the string is empty or the control is being destroyed.</returns>
    function  MeasureTextWidth(const AText: string): Integer;

    /// <summary>Puts the text to display into this control's proper place.</summary>
    /// <param name="AValue">The text to put.</param>
    /// <returns>True if this control takes the text. False if not overridden.</returns>
    /// <remarks>
    ///   Warning: same contract as <see cref="Vcl.Controls.TCustomControl.SetDisplayText"/>. There are two because
    ///   there are two roots — this side is the <c>TCustomWinControl</c> family (labels and so on), the other is the
    ///   <c>TCustomWinControl</c> family, so their only common ancestor is <c>TControl</c>.
    /// </remarks>
    function SetDisplayText(const AValue: string): Boolean; virtual;

    /// <summary>
    ///   IUIAAutomationId implementation: the UIA provider reads it as the AutomationId property value.
    ///   If an empty string is returned, the provider falls back to the component <c>Name</c>.
    /// </summary>
    /// <returns>Value of the <see cref="AutomationId"/> property (an empty string if not specified).</returns>
    function UIAAutomationId: string;
  published
    // IDE form designer exposure — common to graphic controls (no HWND → TabOrder/Key events excluded).
    /// <summary>
    ///   Stable identifier for pointing at this control in UI Automation (UIA). When empty, the component
    ///   <c>Name</c> is used automatically (same rule as windowed controls —
    ///   <see cref="TCustomControl.AutomationId"/>).
    ///   However, a graphic control has no HWND, so the OS cannot discover it by itself — it appears in the UIA
    ///   tree as a fragment only when the parent is a platform control (which has a provider). A label placed directly
    ///   on a form is not exposed, so if it is an automation target put it inside a container such as a platform panel
    ///   or card.
    /// </summary>
    property AutomationId: string read FAutomationId write FAutomationId;

    /// <summary>
    ///   CSS style classes (several separated by spaces). Repaints on change. It is published so that the form file
    ///   (.form) can read it: if public, <c>StyleClass = "..."</c> in the file is silently ignored.
    /// </summary>
    property StyleClass: string read FStyleClass write SetStyleClass;

    /// <summary>True removes csOpaque so the parent shows through (TLabel style). Subclasses check it when filling the background.</summary>
    property Transparent: Boolean read FTransparent write SetTransparent default False;

    /// <summary>
    ///   Whether this control follows theme colors. Default True.
    ///   See <see cref="TCustomControl.UseTheme"/> for the full contract.
    /// </summary>
    property UseTheme: Boolean read FUseTheme write SetUseTheme default True;
    property Align;
    { As in Delphi, every control can write these to the form file (margins default to 3, used only when AlignWithMargins is on) }

    property AlignWithMargins;
    property Margins;
    property Anchors;
    property Constraints;
    property Enabled;
    /// <summary>
    ///   Font. The default is the platform screen font (the language's <c>system.font</c>, 9pt) — left as is, it is not
    ///   written to the form file.
    /// </summary>
    /// <remarks>
    ///   Warning: since it is not written, running in another language follows that language's screen font.
    ///   Once you change the font, the value is saved.
    /// </remarks>
    property Font stored IsSCFontStored;
    property Hint;
    /// <summary>Whether to follow the parent font. Default False — platform controls are born with the platform screen font (so False is not saved).</summary>
    property ParentFont default False;
    property ParentShowHint;
    /// <summary>
    ///   Menu shown on right-click, Shift+F10 or the app key (a component implementing
    ///   <see cref="IControlContextMenu"/>, usually <c>TPopupMenu</c>).
    /// </summary>
    /// <remarks>
    ///   <para>It is not shown if <c>OnContextPopup</c> ends with Handled.</para>
    ///   <para>Warning: do not attach it to controls that show their own right-click menu (<c>TNavView</c> items,
    ///   <c>TPageControl</c> tabs) — it appears on top of that menu. <c>TRibbon</c> does not show its own menu when
    ///   this menu is attached.</para>
    ///   <para>Warning: the <c>Shortcut</c> of items in this menu fires from the keyboard only when focus is on this
    ///   control (or a descendant).</para>
    /// </remarks>
    property PopupMenu;
    property ShowHint;
    property Visible;

    property OnClick;
    property OnDblClick;
    property OnMouseDown;
    property OnMouseMove;
    property OnMouseUp;
  end;

  /// <summary>
  ///   Platform windowed control base with a border. TBorder (tied to theme and stylesheet) + DrawBorder + child inset.
  ///   Controls that need a border (containers, cards, buttons) inherit it. Each control calls DrawBorder inside
  ///   the BeginDraw context in its Paint (not rendered automatically — platform controls fully override Paint).
  /// </summary>
  TBorderedControl = class(TCustomControl)
  strict private
    FBorder: TBorder;
    FBorderEdges: TBorderEdges;
    FRoundRgnApplied: Boolean;
    FChildRgnHandles: TArray<HWND>;
    procedure BorderChanged(ASender: TObject);
    procedure SetBorder(const AValue: TBorder);
    procedure SetBorderEdges(const AValue: TBorderEdges);
    /// <summary>
    ///   With a rounded border, cuts the window region to a rounded rectangle, clipping the children too.
    ///   Going back to a square border releases only the region we set.
    /// </summary>
    /// <remarks>
    ///   Warning: a child inset cannot solve this. alClient/alTop children cover the corner curves, and with
    ///   WS_CLIPCHILDREN the parent cannot repaint over them. Yet insetting the children by the radius leaves a
    ///   band of parent background on all four sides, looking like an extra line inside the border.
    ///   Cutting with a region keeps children in place and removes only the corners — the same way Vcl.Toast and
    ///   Vcl.HintWindow do it.
    /// </remarks>
    procedure UpdateRoundRegion;
    /// <summary>
    ///   With a rounded border, cuts each child window to the inner round (the rounded rectangle shrunk by the
    ///   border width), so children cannot cover the curved stroke at the corners.
    /// </summary>
    /// <remarks>
    ///   Warning: this differs from insetting the child rectangle. A rectangular inset also pulls in the straight
    ///   edges and creates a band inside, while region clipping cuts only at the corners — along the edges the
    ///   child still reaches just inside the border.
    /// </remarks>
    procedure UpdateChildRegions;
  strict protected
    procedure AdjustClientRect(var Rect: TRect); override;
    procedure AlignControls(AControl: TControl; var Rect: TRect); override;
    procedure CreateWnd; override;
    procedure Resize; override;
    /// <summary>
    ///   Whether rounded corners are also cut with a window region (<c>SetWindowRgn</c>).
    /// </summary>
    /// <remarks>
    ///   Warning: a window region is not antialiased — it is a 1-bit mask, so corners become stair steps. Even if
    ///   D2D draws them smoothly, they are cut jagged on top, which is usually why rounded corners look rough.
    ///   <para>Warning: still, the default is True. Turning the region off leaves the control's own background color
    ///   in the corner triangles outside the radius — only controls that first clear with the parent color may turn
    ///   it off (<c>TCustomContainer.DrawContainerFrame</c> does so with <c>Clear(ParentBgColor)</c>). Turned off in
    ///   a control without that preparation, a wrong color remains in the corners.</para>
    ///   <para>Warning: child window clipping (<c>UpdateChildRegions</c>) is separate from this. If a child is a
    ///   window the parent cannot draw over it, so a region is the only way.</para>
    /// </remarks>
    function  UseRoundRegion: Boolean; virtual;
    /// <summary>Effective border width (px, DPI-scaled). For the child inset (AdjustClientRect).</summary>
    function  BorderThickness: Integer; virtual;
    /// <summary>Draws Border in ClientRect. Stylesheet + theme cascade (reuses StyleDrawBorder). Descendants may override.</summary>
    procedure DrawBorder(AState: TControlStyleState = ssNormal); virtual;
    /// <summary>
    ///   Draws only the edges listed in <see cref="BorderEdges"/> as straight lines (corner radius ignored).
    ///   Color and width are received already resolved — descendants that need the stylesheet cascade (containers)
    ///   pass their own result, and controls that do not use <see cref="DrawBorderEdges"/>.
    /// </summary>
    /// <param name="AColor">Fully resolved line color.</param>
    /// <param name="AWidth">Fully resolved line width (px).</param>
    procedure DrawBorderEdgeLines(const AColor: TColor; AWidth: Single);
    /// <summary>
    ///   Draws <see cref="BorderEdges"/> with <c>Border.Color</c> (<c>Theme('border')</c> if clNone) and
    ///   <c>Border.Width</c>. Convenience method for controls that need no stylesheet cascade.
    /// </summary>
    procedure DrawBorderEdges;
    /// <summary>Whether this control has a border that is visible now.</summary>
    /// <remarks>
    ///   True if <see cref="Border"/> is on and not <c>blsNone</c>, or <see cref="BorderEdges"/> draws at least one
    ///   side.
    ///   <para>Warning: this is what <see cref="DrawFocusBorder"/> decides by. Override it if a descendant has to
    ///    decide differently for its own reasons.</para>
    /// </remarks>
    function  HasVisibleBorder: Boolean; virtual;
    /// <summary>
    ///   Draws a dotted focus line around the control — does nothing if there is no border.
    /// </summary>
    /// <param name="ARect">Rectangle to draw the dotted line in (usually <c>ClientRect</c> slightly inset).</param>
    /// <param name="AColor">Dotted line color.</param>
    /// <param name="AAlpha">Opacity.</param>
    /// <remarks>
    ///   Warning: without a border, no focus border is drawn either.
    ///    The dotted focus line follows the control's outline, so on a control that normally has no border it reads
    ///    as a box that suddenly appeared (like one more border around a table).
    ///   <para>Warning: know the cost: a control with its border off shows no change when tabbed into. If a keyboard
    ///    indication is essential, use an inner indication (item highlight, cursor) instead of the outline — lists
    ///    and tables already do that.</para>
    ///   <para>Warning: a focus indication around a single item, cell or button is not subject to this rule. It is
    ///    not the control's outline but points at "this one now", so it calls <c>D2D.DrawFocusRect</c>
    ///    directly.</para>
    /// </remarks>
    procedure DrawFocusBorder(const ARect: TRect; AColor: TColor; AAlpha: Single = 0.55);
  protected
    function  GetBorderStyle: TBorderStyle;
    procedure SetBorderStyle(AValue: TBorderStyle);
    /// <summary>
    ///   Delphi's <c>BorderStyle</c> (<c>bsNone</c>, <c>bsSingle</c>) — another face of <c>Border.Visible</c>.
    ///   Controls that have this property in Delphi, such as panels, lists and list views, republish it for ported
    ///   code (<c>property BorderStyle;</c>).
    /// </summary>
    /// <remarks>The value belongs to <c>Border.Visible</c>, so only that is written to the form file.</remarks>
    property BorderStyle: TBorderStyle read GetBorderStyle write SetBorderStyle stored False;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
  published
    /// <summary>Border settings (visibility/shape/width/color/corners). Tied to theme and stylesheet.</summary>
    property Border: TBorder read FBorder write SetBorder;
    /// <summary>
    ///   Set of edges to turn on individually (default empty = not used). It is orthogonal to the full border of
    ///   <see cref="Border"/> — e.g. for a line only under a toolbar, set <c>Border.Visible := False</c> and
    ///   <c>BorderEdges := [beBottom]</c>. The corner radius is not applied (single straight edge).
    /// </summary>
    property BorderEdges: TBorderEdges read FBorderEdges write SetBorderEdges default [];
  end;

  /// <summary>
  ///   Platform graphic control base with a border (no HWND). TBorder + DrawBorder.
  ///   It holds no children, so there is no ClientRect inset. Parent show-through via Transparent (TGraphicControl).
  /// </summary>
  TBorderedGraphicControl = class(TGraphicControl)
  strict private
    FBorder: TBorder;
    procedure BorderChanged(ASender: TObject);
    procedure SetBorder(const AValue: TBorder);
  strict protected
    /// <summary>Draws Border in ClientRect. Stylesheet + theme cascade. Descendants may override.</summary>
    procedure DrawBorder(AState: TControlStyleState = ssNormal); virtual;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
  published
    /// <summary>Border settings (visibility/shape/width/color/corners). Tied to theme and stylesheet.</summary>
    property Border: TBorder read FBorder write SetBorder;
  end;

const
  /// <summary>
  ///   Size of the edge hit-test area (pixels)
  /// </summary>
  CResizeHitZone = 4;

  /// <summary>
  ///   Standard height of column headers (96 DPI logical px). Only for the column header strip above data rows.
  /// </summary>
  /// <remarks>
  ///   Used by: <c>TGrid</c> (and <c>TTreeList</c>), <c>TListView</c>, <c>TListBox</c>.
  ///
  ///   Warning: keep the value in this one place. If each control has its own constant, they are off by 2px when
  ///   placed side by side.
  ///
  ///   Warning: panel title headers use <see cref="PANEL_HEADER_HEIGHT"/>, not this — a column header strip must
  ///   have the same density as rows, while a title header has to hold icons and a search box.
  ///
  ///   Warning: deliberately not matched: <c>TCustomTreeView</c> 30 (a strip holding a search box, so it depends on
  ///   the input control height), <c>TLogViewer</c> (depends on line height).
  /// </remarks>
  HEADER_HEIGHT = 26;

  /// <summary>
  ///   Standard height of panel title headers (96 DPI logical px). The common default for the caption strip at the
  ///   top of a control holding title, icon and search box. Header bottom lines align even when different controls
  ///   are side by side.
  /// </summary>
  /// <remarks>
  ///   Used by: <c>TNavView</c>, <c>TContentPanel</c> (title bar), <c>TAccordion</c>, <c>TSplitPanel</c>,
  ///   <c>TDockPanel</c> captions.
  ///
  ///   Warning: why 40 — the search box (28px) in the <c>TNavView</c> header fits exactly with 6px margins above and
  ///   below, and it is nearly the same as the height <c>TContentPanel</c> computed from the font
  ///   (12 + text height + 12 ≈ 39), so existing screens change the least.
  /// </remarks>
  PANEL_HEADER_HEIGHT = 40;

  /// <summary>
  ///   Lower and upper bound of the width of the inline spin/drop-down button on the right of input controls
  ///   (96 DPI logical px). The width is based on half the control height, clamped to this range.
  /// </summary>
  /// <remarks>
  ///   Used by: <c>TSpinEdit</c>, <c>TDateTimePicker</c>.
  ///
  ///   Warning: why a lower bound — at the common height (26) half is 13px, leaving the arrows cramped with no side
  ///   margin.
  ///   Warning: why an upper bound — in tall controls only the button becomes excessively wide.
  ///   Warning: keep the value in this one place. If each control has its own, button widths differ when placed
  ///   side by side.
  /// </remarks>
  SPIN_BUTTON_MIN_W = 16;
  SPIN_BUTTON_MAX_W = 22;

/// <summary>
///   D2D render helper per border style. Draws a border in the given rectangle (ARect) according to ABorderStyle.
///   Shared by TCustomControl/TGraphicControl and also by controls that draw their own frames.
/// </summary>
/// <param name="AD2D">Target D2D canvas. Does nothing if nil.</param>
/// <param name="ARect">Rectangle to draw the border in.</param>
/// <param name="ABorderStyle">Border render style (blsNone draws nothing).</param>
/// <param name="AColor">Border color, already resolved with fallbacks.</param>
/// <param name="AWidth">Border width (px, already DPI-scaled).</param>
/// <param name="ARadius">Corner radius (px, already DPI-scaled). 0 means square corners.</param>
/// <param name="APPI">Current DPI. Used to scale logical metrics (dash spacing, double-line spacing, accent bar width etc.).</param>
/// <param name="AFocused">Whether focused/active. Used to decide blsFocusAccent.</param>
/// <param name="AAlpha">Alpha of the border outline (0.0~1.0). Default 1.0. The default card look draws with 0.5.</param>
procedure RenderBorderStyle(AD2D: TD2DCanvas; const ARect: TRect; ABorderStyle: TBorderLineStyle;
  AColor: TColor; AWidth: Single; ARadius: Integer; APPI: Integer; AFocused: Boolean; AAlpha: Single = 1.0);

/// <summary>
///   Draws a shortcut string (<c>'Ctrl+Shift+S'</c>) as key caps. Returns the drawn width.
/// </summary>
/// <remarks>
///   Warning: every place that shows a shortcut uses this — if menus, hotkey edit boxes and settings combos each
///   draw their own, users cannot read them as the same thing. The cap itself is drawn in one place,
///   <c>TD2DCanvas.DrawKbdCap</c>, and this function decides only the colors — the canvas does not know the theme,
///   so that decision had nowhere else to go.
///   <para>Warning: the caller gives the base color (<paramref name="ABaseColor"/>) — the surface under the cap
///   differs by place (popup background for menus, input color for edit boxes). Brightness must be shifted from
///   that surface for the cap to stand out in any theme.</para>
/// </remarks>
/// <param name="AD2D">Target D2D canvas.</param>
/// <param name="AX">Left coordinate (px).</param>
/// <param name="AY">Top coordinate (px). To center vertically, subtract using <c>AD2D.KbdCapHeight</c>.</param>
/// <param name="AShortcut">Shortcut string. Split at <c>'+'</c> and drawn one cap each. Nothing is drawn if empty.</param>
/// <param name="ABaseColor">Color of the surface under the cap — the cap background is derived from it.</param>
/// <param name="ATextColor">Text color. <c>clNone</c> (default) means <c>Theme('text')</c>.</param>
/// <param name="AHeight">Cap height (px). 0 (default) means the standard height (<c>AD2D.KbdCapHeight</c>).
///   Warning: give a value only where it must fit the line height (bookmark markers in the editor gutter) — the
///   reason is in the description of the same parameter of <see cref="TD2DCanvas.DrawKbdCap"/>.</param>
/// <returns>Total drawn width (px). 0 for an empty string.</returns>
function DrawShortcutText(AD2D: TD2DCanvas; AX, AY: Integer; const AShortcut: string;
  ABaseColor: TColor; ATextColor: TColor = clNone; AHeight: Integer = 0): Integer;

/// <summary>
///   Applies the theme to all child controls of AParent.
/// </summary>
/// <param name="AParent">
///   Target parent control
/// </param>
procedure ApplyThemeTo(AParent: TWinControl);

/// <summary>
///   Applies the language to all child controls of AParent.
/// </summary>
/// <param name="AParent">
///   Target parent control
/// </param>
procedure ApplyLanguageTo(AParent: TWinControl);

/// <summary>
///   Gives focus to a control. Silently skips if it is not in a state to take focus.
/// </summary>
/// <param name="AControl">Target control. Does nothing if <c>nil</c>.</param>
/// <returns>True if focus was actually given.</returns>
/// <remarks>
///   Warning: VCL <c>TWinControl.SetFocus</c> raises
///   <c>EInvalidOperation('Cannot focus a disabled or invisible window')</c> when hidden, disabled, without a
///   parent form and so on. Focus is a convenience, so failure is no reason for an exception — if it cannot be
///   given, don't.
///   <para>Platform controls' <c>SetFocus</c> is already silent, so they do not need this function. Use it for standard
///   VCL controls or <c>TWinControl</c> references of unknown type.</para>
///   <code>
///   if not FocusIfPossible(FEdit) then
///     TLog.Instance.Debug('편집기가 아직 보이지 않아 포커스를 건너뛴다', 'UI');
///   </code>
/// </remarks>
function FocusIfPossible(AControl: TWinControl): Boolean;

/// <summary>Fits a path or URL into the given width by eliding the middle.</summary>
/// <param name="AD2D">Canvas to measure text width with. Must have the same font as when drawing.</param>
/// <param name="AText">String to shorten.</param>
/// <param name="AMaxWidth">Allowed width (px).</param>
/// <returns>
///   The shortened string (like <c>C:\a…\note.txt</c>). An empty string if eliding the middle makes no sense —
///   the caller then falls back to the usual trailing ellipsis.
/// </returns>
/// <remarks>
///   Warning: this is for strings whose end matters. An ordinary ellipsis that cuts the end erases the very file
///   name you need — if a path is shortened because it is long and the result is "<c>C:\Users\long\pa…</c>", it
///   shows nothing.
///   <para>Returns an empty string if there is no separator (<c>\</c> <c>/</c>) or even the last segment does not
///   fit — there is no basis for cutting the middle then.</para>
/// </remarks>
function ShortenPathText(AD2D: TD2DCanvas; const AText: string;
  AMaxWidth: Integer): string;

/// <summary>Puts display text into a control without knowing its kind.</summary>
/// <param name="AControl">Control to receive the text.</param>
/// <param name="AText">Text to put. Does nothing if empty.</param>
/// <exception cref="EControlError">
///   Text was passed but the control does not override <c>SetDisplayText</c>.
/// </exception>
/// <remarks>
///   Warning: forwards to <see cref="TCustomControl.SetDisplayText"/>. The two roots (<c>TCustomControl</c>,
///   <c>TGraphicControl</c>) are told apart only here — so that callers need not write <c>is</c> checks.
///
///   Warning: if the text cannot be put, it raises an exception instead of skipping silently. "Text was passed but
///   the screen is empty" is caught by neither compiler nor gates, and shows only by opening the form and looking.
/// </remarks>
procedure ApplyDisplayText(AControl: TControl; const AText: string);

/// <summary>
///   Swaps left alignment and right alignment. Center alignment is unchanged (Delphi's name and behavior).
/// </summary>
/// <remarks>Controls that read right to left (<c>UseRightToLeftAlignment</c>) call it before drawing text.</remarks>
/// <param name="Alignment">Alignment to change.</param>
procedure ChangeBiDiModeAlignment(var Alignment: TAlignment);
{ What ADraw paints with GDI on ACanvas, put onto a Direct2D frame: ARect of the control, in the control's coordinates
  and at the frame's own resolution. ATransparent False: ADraw covers all of ARect. True: GDI knows no transparency, so
  ADraw runs twice, on black and on white - where the two are the same it covered, where they are black and white it drew
  nothing, and between them are the smoothed edges of the letters. }
procedure DrawGdiOnFrame(const ATarget: ID2D1RenderTarget; ACanvas: Vcl.Graphics.TCanvas; const ARect: TRect;
  ATransparent: Boolean; const ADraw: TProc);
{ the function ACode leads to, past the jump stubs of another package: to see whether a class overrides a method }
function RealCodeAddress(ACode: Pointer): Pointer;

/// <summary>Scales a 96 DPI logical value up to the given scale (PPI).</summary>
/// <remarks>
///   Warning: this is for places without an ancestor to help. Code that inherits <see cref="TCustomControl.Sc"/> or
///   <c>TCustomForm.Sc</c> uses those — they know the scale themselves. Windows that do not derive from a platform base,
///   such as <c>TWinForm</c> descendants, or utility functions that receive PPI as an argument use this.
///   <para>Warning: it exists to stop the same expression from being copied around — do not recreate it per unit
///   under names like <c>Px</c>.</para>
/// </remarks>
/// <param name="AValue">96 DPI logical value.</param>
/// <param name="APPI">Target scale. Usually the control's <c>CurrentPPI</c>.</param>
/// <returns>Pixel value at that scale.</returns>
function ScaleToPPI(AValue: Integer; APPI: Integer): Integer; overload;
/// <summary>Scales a 96 DPI logical value up to the given scale (floating point — for line widths and radii).</summary>
/// <remarks>Warning: same rule as the integer version of <see cref="ScaleToPPI"/>.</remarks>
/// <param name="AValue">96 DPI logical value.</param>
/// <param name="APPI">Target scale.</param>
/// <returns>Pixel value at that scale.</returns>
function ScaleToPPI(AValue: Single; APPI: Integer): Single; overload;

var
  /// <summary>
  ///   Default of <c>AnimateStateChanges</c> for newly created controls.
  /// </summary>
  /// <remarks>
  ///   To turn state transitions off across the app, set it to False before creating forms.
  ///   Warning: controls already created are not affected (read once at creation).
  /// </remarks>
  AnimateStateChangesDefault: Boolean = True;

  /// <summary>
  ///   Whether platform controls draw to a window render target (HWND). Default <c>True</c> (False in
  ///   <c>USE_COMPOSITED</c> builds).
  /// </summary>
  /// <remarks>
  ///   A DC render target pays a fixed cost for BeginDraw and EndDraw on every paint — a window render target has
  ///   almost none of it.
  ///   <para>A container holding windowless children (labels and so on) stays with the DC render target + double
  ///   buffer even when this is on (<see cref="TCustomControl.WantsHwndCanvas"/>). The designer also uses DC.</para>
  ///   <para>Warning: when turning it off is right: code that captures controls to a bitmap with VCL <c>PaintTo</c>
  ///   or <c>WM_PRINTCLIENT</c> (the picture comes out empty — draw with <c>TD2DBitmapCanvas</c>), and builds with
  ///   <c>USE_COMPOSITED</c> (the form's <c>WS_EX_COMPOSITED</c>).
  ///   <c>PrintWindow(PW_RENDERFULLCONTENT)</c> capture works normally.</para>
  ///   <para>Decide before creating forms. Controls already painted switch over at their next paint.</para>
  /// </remarks>
  UseHwndRenderTarget: Boolean = {$IFDEF USE_COMPOSITED}False{$ELSE}True{$ENDIF};

  /// <summary>Time used for state transitions (milliseconds).</summary>
  /// <remarks>It should be short — a long one feels sluggish. 120~180ms is fine.</remarks>
  StateFadeMs: Integer = 140;

  /// <summary>
  ///   Time used when leaving a state (milliseconds). Negative (default) means the same as
  ///   <see cref="StateFadeMs"/>.
  /// </summary>
  /// <remarks>
  ///   It is natural for entering to be immediate and leaving to linger — hovering must react at once, but the spot
  ///   you passed may cool down slowly without being annoying.
  ///   Warning: to split more finely per state pair, override <c>TCustomControl.StateTransitionMs</c>.
  /// </remarks>
  StateFadeOutMs: Integer = -1;

  /// <summary>Fade time when popups and drop-downs appear (milliseconds). 0 shows them immediately.</summary>
  /// <remarks>
  ///   Warning: it must be even shorter than state transitions — if a list opens and its content shows late, it
  ///   feels sluggish. There is no fade on disappearing: popups are usually "pick and close", and a window still
  ///   there after picking overlaps the next screen update and looks messy.
  /// </remarks>
  PopupFadeMs: Integer = 110;

/// <summary>
///   Brings up a popup window from transparent to opaque. Call just before <c>Show</c>.
/// </summary>
/// <param name="AForm">Window to show.</param>
/// <remarks>
///   <para>It only lowers alpha to 0 — <see cref="FadeInPopupRun"/> actually raises it, and <c>Show</c> is called
///   in between. It is split in two because the window must be transparent before it becomes visible so the first
///   frame does not flash.</para>
///
///   <para>Does nothing if <see cref="PopupFadeMs"/> is 0 or animation is off.</para>
/// </remarks>
procedure FadeInPopupPrepare(AForm: TCustomWinForm);

/// <summary>Starts the fade of the prepared popup window. Call right after <c>Show</c>.</summary>
/// <param name="AForm">The shown window.</param>
procedure FadeInPopupRun(AForm: TCustomWinForm);

/// <summary>
///   Changes the owner of a popup window to the window of the same process that was in front when it was opened.
///   Call just before <c>Show</c>.
/// </summary>
/// <param name="AForm">Popup window to show.</param>
/// <param name="AForeground">Foreground window just before opening (<c>GetForegroundWindow</c>). Nothing is done if it belongs to another process or is 0.</param>
/// <remarks>
///   Warning: VCL makes a form without an explicit owner owned by the main form (MainFormOnTaskbar). When a popup is
///   shown and activated with <c>SetForegroundWindow</c>, Windows also brings the owning main form forward, so
///   opening a combo or menu in a window that does not belong to the main form (an independent top-level window)
///   makes the main form cover that window.
///   With the opening window as owner, it appears only above that window. For a submenu inside a menu, the previous
///   popup becomes the owner.
/// </remarks>
procedure AttachPopupOwner(AForm: TCustomWinForm; AForeground: HWND);

type
  /// <summary>
  ///   Hook returning the width (px) of the band on a window border that receives mouse resizing.
  /// </summary>
  /// <param name="AForm">Form to check.</param>
  /// <returns>Band width (px). 0 means this form is not a target (maximized, ordinary form and so on).</returns>
  TFramelessBandFunc = function(AForm: TCustomWinForm): Integer;

/// <summary>
///   Registers a hook by which frameless forms report the width of their resize band.
/// </summary>
/// <param name="AFunc">Band width function. <c>nil</c> turns the feature off.</param>
/// <remarks>
///   <para>Warning: <c>Vcl.Controls</c> cannot know <c>Vcl.Forms</c> (the dependency goes the other way), so it is
///   inverted with a hook. Same method as <c>UIASetPlainTextFunc</c>; the <c>initialization</c> of
///   <c>Vcl.Forms</c> registers it.</para>
///
///   <para>Why it is needed — frameless forms remove the non-client frame with <c>WM_NCCALCSIZE</c>, and the caption
///   bar and content panel cover every pixel of the window. When the mouse is over a child HWND, that child handles
///   the hit test, so the form's <c>WM_NCHITTEST</c> is never called and the resize code is not reached. The child
///   must step aside at the edges.</para>
/// </remarks>
procedure SetFramelessBandFunc(const AFunc: TFramelessBandFunc);

/// <summary>
///   Resize band width (px) of the given form. 0 if there is no hook or the form is not a target.
/// </summary>
/// <param name="AForm">Form to check. 0 if <c>nil</c>.</param>
/// <returns>Band width (px). 0 means no edge pass-through handling.</returns>
function GetFramelessBand(AForm: TCustomWinForm): Integer;

/// <summary>
///   Position after moving the caret one character left in a string. Skips emoji (surrogate pairs) and combining
///   characters as a whole.
/// </summary>
/// <param name="AText">Target string.</param>
/// <param name="APos">Current position (0-based — the number of UTF-16 code units before it).</param>
/// <returns>New position. 0 if already at the start.</returns>
/// <remarks>
///   Warning: stepping back one UTF-16 code unit with <c>Dec(Pos)</c> puts the caret in the middle of an emoji.
///   Deleting there removes only half and leaves a broken character. Any editor should use this.
/// </remarks>
function PrevTextPos(const AText: string; APos: Integer): Integer;

/// <summary>
///   Where Backspace deletes from: one combining mark (a Vietnamese tone, a Thai vowel) by itself, leaving its letter,
///   as in Windows' own edit boxes. Anything else whole, as <see cref="PrevTextPos"/>.
/// </summary>
function BackspaceTextPos(const AText: string; APos: Integer): Integer;

/// <summary>Position after moving the caret one character right (the opposite of <see cref="PrevTextPos"/>).</summary>
/// <param name="AText">Target string.</param>
/// <param name="APos">Current position (0-based).</param>
/// <returns>New position. The string length if already at the end.</returns>
function NextTextPos(const AText: string; APos: Integer): Integer;

{ Character class: 0 space, 1 word character, 2 other symbols — shared by word movement and double-click selection }
function WordCharClass(AChar: Char): Integer;

/// <summary>Where Ctrl+← goes: the start of the word before the caret (same as the Windows edit box).</summary>
/// <param name="AText">Target string.</param>
/// <param name="APos">Current position (0-based).</param>
/// <returns>New position. Skips the spaces before, then goes to the start of the run of characters of the same class (word characters or symbols). 0 if already at the start.</returns>
function PrevWordStart(const AText: string; APos: Integer): Integer;

/// <summary>Where Ctrl+→ goes: the start of the next word (same as the Windows edit box).</summary>
/// <param name="AText">Target string.</param>
/// <param name="APos">Current position (0-based).</param>
/// <returns>New position. Past the current word and the following spaces. The string length if already at the end.</returns>
function NextWordStart(const AText: string; APos: Integer): Integer;

const
  /// <summary>Part ID meaning "no part is hot". See <see cref="TCustomControl.ChangeHotPart"/>.</summary>
  /// <remarks>
  ///   Warning: it uses the value set by <c>TPartTransition</c>, which actually drives the progress — writing -1
  ///   separately in two places would silently drift if only one changed.
  /// </remarks>
  NO_PART = TPartTransition.NoPart;

/// <summary>
///   Shows <paramref name="AMenu"/> as the context menu of <paramref name="AControl"/>. True if shown.
/// </summary>
/// <param name="AMousePos">Control client coordinates. (-1,-1) if it came from the keyboard (Shift+F10, app key) — then it is shown at the center of the control.</param>
function PopupContextMenu(AControl: TControl; AMenu: TComponent; const AMousePos: TPoint): Boolean;

/// <summary>Whether the font differs from the screen font the platform control constructor sets (the language's <c>system.font</c>, <paramref name="ABaseSize"/>pt) — the test for saving to the form file.</summary>
/// <param name="ABaseSize">Size (pt) the constructor sets. Default 9 — <c>TCustomControl</c> passes the size at the end of the constructor chain.</param>
function FontNeedsStoring(AFont: TFont; AParentFont: Boolean; ABaseSize: Integer = 9): Boolean;

/// <summary>
///   <c>stored</c> test of a property whose default the constructor set — not written if it is the default.
/// </summary>
/// <param name="AComponent">Owner of the property.</param>
/// <param name="AIsDefault">Whether the current value equals the one the constructor set.</param>
/// <returns>True if it should be written.</returns>
/// <remarks>
///   Warning: components brought in by an ancestor in an inherited form or frame (<c>csAncestor</c>) always give
///   True — so that streaming compares with the ancestor's value. Returning False here would lose a descendant's
///   reset of an ancestor's change back to the default, and the ancestor's value would show up.
/// </remarks>
function StoredUnlessDefault(AComponent: TComponent; AIsDefault: Boolean): Boolean;

type
  /// <summary>Where a button's <c>ModalResult</c> goes instead of the form — implemented by in-form dialogs (<c>TInlineDialog</c>).</summary>
  /// <remarks>Warning: without it, "확인" of an in-form dialog sets the form's <c>ModalResult</c>, and if the form is a modal dialog, that window closes.</remarks>
  IModalScope = interface
    ['{6F1E2B7A-4C3D-4E8F-9A1B-2C3D4E5F6A7B}']
    procedure SetScopeModalResult(AValue: TModalResult);
  end;

/// <summary>Walks up the parents to find the nearest <see cref="IModalScope"/> (stops at the form). nil if none.</summary>
function FindModalScope(AControl: TControl): IModalScope;

type
  /// <summary>
  ///   Silent <c>SetFocus</c> — does nothing if focus cannot be taken (hidden, blocked, form not yet visible).
  ///   No exception.
  /// </summary>
  /// <remarks>
  ///   Where this unit (Vcl.Controls) is in uses, <c>Edit1.SetFocus</c> goes here — no need to check <c>CanFocus</c>
  ///   every time.
  ///   Platform controls' own <c>SetFocus</c> is already silent (<c>TrySetFocus</c>).
  ///   Warning: for classes whose static type redeclares <c>SetFocus</c> (<c>TCustomWinForm</c>, platform controls), that
  ///     declaration wins — the form's own <c>SetFocus</c> stays as it is.
  ///   Warning: Delphi uses only one helper per type — a separate <c>TWinControl</c> helper would hide this one.
  /// </remarks>
  TWinControlFocusHelper = class helper for TWinControl
  public
    /// <summary>Gives focus if it can be taken. Silently skips if not.</summary>
    procedure SetFocus;
  end;

resourcestring
  SBaseDesign_Front = '앞으로';
  SBaseDesign_Back = '뒤로';
  SBaseDesign_Delete = '삭제';
  SBaseDesign_Edit = '편집기...';
  SBaseDisplayTextNotAcceptedFormat = '%s 는 표시할 글자를 받지 않습니다 — SetDisplayText 를 재정의하지 않았습니다.';

type
  /// <summary>
  ///   Designer hooks — filled by the design package. Runtime packages cannot see <c>DesignIntf</c>.
  /// </summary>
  TDesignHooks = record
    /// <summary>Shows an inner element (column, tab, button ...) in the Object Inspector.</summary>
    Select: procedure(AControl: TControl; AItem: TPersistent);
    /// <summary>Default action of the component editor (same as double-clicking the component).</summary>
    Edit: procedure(AControl: TControl);
  end;

var
  /// <summary>Designer hooks. Empty when there is no design package (does nothing).</summary>
  DesignHooks: TDesignHooks;
  /// <summary>Hook that shows the default context menu of a control without a menu (<c>Vcl.ControlCommands</c>). True if shown.</summary>
  DefaultMenuHook: function(AControl: TControl; const AMousePos: TPoint): Boolean;

/// <summary>Shows an inner element in the Object Inspector (at design time, only when the hook exists).</summary>
/// <param name="AControl">Control that has the element.</param>
/// <param name="AItem">Element to show.</param>
procedure DesignSelect(AControl: TControl; AItem: TPersistent);
/// <summary>Calls the default action of the component editor (at design time, only when the hook exists).</summary>
/// <param name="AControl">Control.</param>
procedure DesignEdit(AControl: TControl);
/// <summary>Tells the designer it changed — so that it stays in the DFM.</summary>
/// <param name="AControl">Changed control.</param>
procedure DesignModified(AControl: TControl);

/// <summary>Dispatches a click by the VCL rules — runs the linked action if there is one, otherwise calls the handler.</summary>
/// <remarks>
///   Warning: a control that redeclares OnClick with its own field must send clicks through this. VCL runs the
///   action inside <c>TControl.Click</c>, and a control calling its own field does not take that path — then even
///   with an Action linked, only the caption and enabled state follow and pressing does not run it.
///   The rule is the same as <c>TControl.Click</c>: if there is a handler and it differs from the action's
///   OnExecute, the handler wins; otherwise the action runs.
/// </remarks>
/// <param name="AControl">Clicked control.</param>
/// <param name="AHandler">OnClick handler held by the control. May be empty.</param>
procedure DispatchControlClick(AControl: TControl; const AHandler: TNotifyEvent);

/// <summary>Overlays the part style's font (family, size, bold, italic) on the canvas. Restore with <c>PopPartStyleFont</c> afterwards.</summary>
/// <param name="ACanvas">Canvas being drawn on.</param>
/// <param name="APart">Part style (result of <c>ResolvedPartStyle</c>). Items that set no font follow the control font.</param>
/// <param name="AFontName">Control font name (used when restoring).</param>
/// <param name="AFontSize">Control font size (pt).</param>
procedure PushPartStyleFont(ACanvas: TD2DCanvas; const APart: TResolvedStyle; const AFontName: string; AFontSize: Integer);

/// <summary>Removes the font overlaid by PushPartStyleFont and restores the control font.</summary>
procedure PopPartStyleFont(ACanvas: TD2DCanvas; const AFontName: string; AFontSize: Integer);

/// <summary>If nobody set the text color, so it is the theme's text color, but it cannot be read on AGround (the color
/// the text sits on), puts a readable color into AStyle. For places where the app set only the background color
/// (a form's Color, a yellow input box).</summary>
procedure KeepTextReadable(var AStyle: TResolvedStyle; AGround: TColor);

implementation

{$REGION 'uses'}
uses
  System.Character,   { 서로게이트 페어·결합 문자 판정 — PrevTextPos/NextTextPos }
  System.TypInfo,     { GetTypeData(TypeInfo(T)) — AddControl<T> 가 T 의 클래스를 얻는다 }
  System.Variants,    { VarSameValue — UIA 계측이 옛 값과 새 값을 견준다 }
  Vcl.AnimTypes,
  Winapi.D2D1,   { TD2D1Matrix3x2F — 공유 프레임의 원점 변환 }
  Vcl.Color,      { TColorHelper.AdjustBrightness — DrawShortcutText 이 캡 배경을 뽑는다 }
  System.CrashReport,    { TD2DHwndCanvas — UseHwndRenderTarget 가 켜지면 창 렌더타깃 }
  System.AppInfo,
  Vcl.StyleBridge,   { OverlayAuthoredStyle — 앱 CSS 를 SC 해석 위에 }
  Vcl.HtmlText,   { HtmlTextToPlain — 아래 initialization 이 UIA 태그 제거기로 등록한다 }
  System.Lang,
  System.ObjectJson,   { RegisterUpdateScope — JSON 적용을 BeginUpdate/EndUpdate 로 묶는다(아래 initialization) }
  Vcl.UIAutomation;   { UIA_*PropertyId — 변경 통지에 쓰는 속성 Id }
{$ENDREGION}

{ TObjectJson.RegisterUpdateScope 에 넘기는 짝 — 대상은 언제나 TCustomControl 이나 그 후손이다. }
procedure JsonUpdateBegin(AObject: TObject);
begin
  TCustomControl(AObject).BeginUpdate;
end;

procedure JsonUpdateEnd(AObject: TObject);
begin
  TCustomControl(AObject).EndUpdate;
end;

{$embedstr ControlsLangKorean 'lang\ui\ko.lang'}
{$embedstr ControlsLangEnglish 'lang\ui\en.lang'}

type
  { <c>TControl.Caption</c> 은 <c>protected</c> 라 밖에서 읽고 쓸 수 없다 — 파생 선언으로
    가시성을 연다(VCL 에서 오래 쓰는 수법). <see cref="ApplyDisplayText"/> 가 쓴다. }
  TCaptionAccess = class(TControl);

  { the device context as it is, Font, Brush and Pen not put on it }
  TDrawnCanvas = class(Vcl.Graphics.TCanvas);

{$REGION '휠 배달'}

{ 주의: <b>휠 메시지는 커서 아래 컨트롤에 오지 않는다.</b> 윈도는 <c>WM_MOUSEWHEEL</c> 을
  <b>포커스 창</b>에 보내고, VCL 폼은 그것을 <c>ActiveControl</c> 에게만 넘긴다. 그래서
  <b>한 번도 클릭한 적 없는</b> 목록·뷰어는 커서를 올려 두고 굴려도 한 칸도 안 움직인다.

  <b>뷰어 창에 직접 보내면 스크롤되고, 폼에 보내면 아무 일도 없다</b>. 즉 컨트롤은
  멀쩡한데 <b>메시지가 거기까지 오지 않는 것</b>이 원인이다.

  주의: <b>부모→자식 전달(<c>Perform</c> 체인)이 아니다.</b> 커서 아래 컨트롤의 <b>창으로</b>
    같은 메시지를 그대로 보낸다 — 받는 쪽은 제 <c>WM_MOUSEWHEEL</c> 핸들러로 처리하므로
    남의 폼(표준 <c>TWinForm</c>)에 얹혀도 똑같이 동작한다.
  주의: <b>처리했을 때만 삼킨다</b>(<c>SendMessage</c> 결과가 0 이 아닐 때) — 스크롤할 것이
    없으면 그대로 흘러가 VCL 기본 경로가 받는다.
  주의: <b>기존 핸들러를 반드시 체인</b>한다 — 앱이 이미 <c>Application.OnMessage</c> 를
    쓰고 있을 수 있다. }
{ 플랫폼: 폼이 휠을 커서 아래 컨트롤로 보낸다(Vcl.Base.Controls) — 배달 훅이 필요 없다. 부르는 자리는 그대로 둔다. }
type
  TWheelDelivery = class
  public
    procedure Attach;
    procedure Detach;
    procedure Ensure;
  end;

var
  GWheelDelivery: TWheelDelivery = nil;

procedure TWheelDelivery.Attach;
begin
end;

procedure TWheelDelivery.Detach;
begin
end;

procedure TWheelDelivery.Ensure;
begin
end;

{$ENDREGION}


type
  THintAccess = class(TCustomWinControl);

procedure ApplyErrorHint(AControl: TControl; const AError: string; var ASaved: TSavedHint);
begin
  if not Assigned(AControl) then
  begin
    Exit;
  end;

  if AError <> '' then
  begin
    if not ASaved.Saved then
    begin
      ASaved.Hint := AControl.Hint;
      ASaved.ShowHint := AControl.ShowHint;
      ASaved.ParentShowHint := (AControl is TCustomWinControl) and THintAccess(AControl).ParentShowHint;
      ASaved.Saved := True;
    end;

    AControl.Hint := AError;
    AControl.ShowHint := True;
  end
  else
  if ASaved.Saved then
  begin
    AControl.Hint := ASaved.Hint;
    AControl.ShowHint := ASaved.ShowHint;
    if ASaved.ParentShowHint then
    begin
      THintAccess(AControl).ParentShowHint := True;
    end;

    ASaved.Saved := False;
  end;
end;

{ 이 문자가 앞 글자에 얹히는 결합 문자인가(베트남어 성조·태국어 모음, 풀어 쓴 한글의 가운뎃소리·끝소리).
  맥에서 만든 파일 이름은 한글이 첫·가운뎃·끝소리 자모로 풀려 온다. }
function IsCombiningMark(AChar: Char): Boolean;
begin
  { TCharacter 는 deprecated 다 — 같은 일을 하는 TCharHelper 로 부른다(W1000). }
  Result := AChar.GetUnicodeCategory in
    [TUnicodeCategory.ucNonSpacingMark, TUnicodeCategory.ucCombiningMark,
     TUnicodeCategory.ucEnclosingMark];
  if not Result then
  begin
    Result := ((AChar >= #$1160) and (AChar <= #$11FF)) or ((AChar >= #$D7B0) and (AChar <= #$D7FB));
  end;
end;

function PrevTextPos(const AText: string; APos: Integer): Integer;
begin
  Result := APos - 1;
  if Result <= 0 then
  begin
    Result := 0;

    Exit;
  end;

  { AText 는 1-based — Result 위치의 캐럿에서 <b>왼쪽</b> 글자는 AText[Result],
    <b>오른쪽</b> 글자는 AText[Result + 1] 이다. 서로게이트 페어 한가운데면 하나 더 물러선다. }
  { 결합 문자 앞이면 그 묶음의 시작까지 물러선다. }
  while (Result > 0) and (Result < Length(AText)) and IsCombiningMark(AText[Result + 1]) do
  begin
    Dec(Result);
  end;

  { after the marks: an emoji followed by a variation selector is a pair under a mark }
  if (Result > 0) and (Result < Length(AText)) and AText[Result].IsHighSurrogate and
    AText[Result + 1].IsLowSurrogate then
  begin
    Dec(Result);
  end;

  if Result < 0 then
  begin
    Result := 0;
  end;
end;

function BackspaceTextPos(const AText: string; APos: Integer): Integer;
begin
  { a variation selector and a keycap are no marks a person typed; the vowels of Hangul in parts are letters to Unicode }
  if (APos > 1) and (APos <= Length(AText)) and not ((AText[APos] >= #$FE00) and (AText[APos] <= #$FE0F)) and
    (AText[APos].GetUnicodeCategory in [TUnicodeCategory.ucNonSpacingMark, TUnicodeCategory.ucCombiningMark]) then
    Exit(APos - 1);
  Result := PrevTextPos(AText, APos);
end;

{ 글자의 종류: 0 공백, 1 낱말 글자(글자·숫자·밑줄, 한글 같은 비ASCII 글자), 2 그 밖의 기호 }
function WordCharClass(AChar: Char): Integer;
begin
  if CharInSet(AChar, [' ', #9, #160]) or (AChar = #$3000) then
  begin
    Result := 0;
  end
  else
  if CharInSet(AChar, ['0'..'9', 'A'..'Z', 'a'..'z', '_']) or (Ord(AChar) > 127) then
  begin
    Result := 1;
  end
  else
  begin
    Result := 2;
  end;
end;

function PrevWordStart(const AText: string; APos: Integer): Integer;
begin
  Result := Min(APos, Length(AText));
  while (Result > 0) and (WordCharClass(AText[Result]) = 0) do
  begin
    Dec(Result);
  end;

  if Result > 0 then
  begin
    var LKind := WordCharClass(AText[Result]);
    while (Result > 0) and (WordCharClass(AText[Result]) = LKind) do
    begin
      Dec(Result);
    end;
  end;
end;

function NextWordStart(const AText: string; APos: Integer): Integer;
begin
  var LLength := Length(AText);
  if APos >= LLength then
  begin
    Exit(LLength);
  end;

  var LIndex := Max(APos, 0) + 1;
  var LKind := WordCharClass(AText[LIndex]);
  if LKind <> 0 then
  begin
    while (LIndex <= LLength) and (WordCharClass(AText[LIndex]) = LKind) do
    begin
      Inc(LIndex);
    end;
  end;

  while (LIndex <= LLength) and (WordCharClass(AText[LIndex]) = 0) do
  begin
    Inc(LIndex);
  end;

  Result := LIndex - 1;
end;

function NextTextPos(const AText: string; APos: Integer): Integer;
begin
  Result := APos + 1;
  if Result >= Length(AText) then
  begin
    Result := Length(AText);

    Exit;
  end;

  if AText[Result].IsHighSurrogate and AText[Result + 1].IsLowSurrogate then
  begin
    Inc(Result);
  end;

  while (Result < Length(AText)) and IsCombiningMark(AText[Result + 1]) do
  begin
    Inc(Result);
  end;
end;

{$REGION '팝업 등장 페이드'}

type
  { 주의: AlphaBlend/AlphaBlendValue 는 TCustomWinForm 에서 protected 이고 TWinForm 에서만 published 된다.
    팝업 창들은 TWinForm 이 아니라 TCustomWinForm 을 직접 상속하므로(디자이너 폼이 아니다)
    같은 유닛의 파생 선언을 거쳐 접근한다 — 널리 쓰이는 관용구다. }
  TFormAlphaAccess = class(TCustomWinForm);

/// <summary>이 창을 페이드로 띄울지 — 애니메이션이 꺼져 있거나 시간이 0 이면 하지 않는다.</summary>
function CanFadePopup(AForm: TCustomWinForm): Boolean;
begin
  Result := Assigned(AForm) and (PopupFadeMs > 0) and
    TAnimEngine.GetEnabled and not TAnimEngine.ReducedMotion;
end;

procedure AttachPopupOwner(AForm: TCustomWinForm; AForeground: HWND);
begin
  if not Assigned(AForm) or (AForeground = 0) or not IsWindow(AForeground) then
  begin
    Exit;
  end;

  var LPid: DWORD := 0;
  GetWindowThreadProcessId(AForeground, LPid);
  if (LPid <> GetCurrentProcessId) or (AForeground = AForm.Handle) then
  begin
    Exit;
  end;

  SetWindowLongPtr(AForm.Handle, GWLP_HWNDPARENT, LONG_PTR(AForeground));
end;

procedure FadeInPopupPrepare(AForm: TCustomWinForm);
begin
  if not CanFadePopup(AForm) then
  begin
    Exit;
  end;

  TFormAlphaAccess(AForm).AlphaBlend := True;
  TFormAlphaAccess(AForm).AlphaBlendValue := 0;
end;

procedure FadeInPopupRun(AForm: TCustomWinForm);
var
  LForm: TCustomWinForm;
begin
  if not CanFadePopup(AForm) then
  begin
    Exit;
  end;

  LForm := AForm;

  { 주의: 다시 그릴 필요가 없다 — 창 알파만 바뀌므로 무효화를 끈다(AInvalidateTarget=False).
    켜 두면 페이드 내내 팝업 내용 전체가 매 프레임 다시 그려진다. }
  TAnimEngine.Start(AForm, PopupFadeMs, ekOutQuad,
    procedure(AProgress: Single)
    begin
      TFormAlphaAccess(LForm).AlphaBlendValue := Round(255 * AProgress);
    end,
    nil, 0, False);
end;

{$ENDREGION}

{$REGION '프레임리스 리사이즈 밴드'}

var
  { 프레임리스 폼의 리사이즈 밴드 폭 공급자. Vcl.Forms 의 initialization 이 등록한다 —
    이 유닛은 Vcl.Forms 을 알지 않는다(SetFramelessBandFunc 의 remarks 참조). }
  GFramelessBandFunc: TFramelessBandFunc = nil;

procedure SetFramelessBandFunc(const AFunc: TFramelessBandFunc);
begin
  GFramelessBandFunc := AFunc;
end;

function GetFramelessBand(AForm: TCustomWinForm): Integer;
begin
  if (not Assigned(GFramelessBandFunc)) or (not Assigned(AForm)) then
  begin
    Exit(0);
  end;

  Result := GFramelessBandFunc(AForm);
end;

{$ENDREGION}

{$REGION 'TBorderStyleHelper'}
function TBorderStyleHelper.ToString: string;
begin
  case Self of
    blsNone:
      Result := 'none';
    blsSolid:
      Result := 'solid';
    blsDashed:
      Result := 'dashed';
    blsDotted:
      Result := 'dotted';
    blsDouble:
      Result := 'double';
    blsGroove:
      Result := 'groove';
    blsInset:
      Result := 'inset';
    blsUnderline:
      Result := 'underline';
    blsFocusAccent:
      Result := 'focusaccent';
    blsShadow:
      Result := 'shadow';
    blsAccentBar:
      Result := 'accentbar';
  else
    Result := 'solid';
  end;
end;

class function TBorderStyleHelper.FromString(const AStr: string): TBorderLineStyle;
begin
  var LKey := LowerCase(Trim(AStr));

  if LKey = 'none' then
  begin
    Result := blsNone;
  end
  else
  if LKey = 'dashed' then
  begin
    Result := blsDashed;
  end
  else
  if LKey = 'dotted' then
  begin
    Result := blsDotted;
  end
  else
  if LKey = 'double' then
  begin
    Result := blsDouble;
  end
  else
  if LKey = 'groove' then
  begin
    Result := blsGroove;
  end
  else
  if LKey = 'inset' then
  begin
    Result := blsInset;
  end
  else
  if LKey = 'underline' then
  begin
    Result := blsUnderline;
  end
  else
  if LKey = 'focusaccent' then
  begin
    Result := blsFocusAccent;
  end
  else
  if LKey = 'shadow' then
  begin
    Result := blsShadow;
  end
  else
  if LKey = 'accentbar' then
  begin
    Result := blsAccentBar;
  end
  else
  begin
    Result := blsSolid;   // 미매칭 → 기본 실선
  end;
end;
{$ENDREGION}

{ 보더 스타일별 D2D 렌더 — TCustomControl/TGraphicControl 의 두 StyleDrawBorder 가 공유한다.
  AColor/AWidth/ARadius 는 이미 해석·DPI 스케일된 값이며, 논리 메트릭(dash 간격·이중선 간격·
  악센트바 폭·섀도 오프셋 등)만 여기서 APPI 로 스케일한다. AFocused 는 blsFocusAccent 판정용. }
procedure RenderBorderStyle(AD2D: TD2DCanvas; const ARect: TRect; ABorderStyle: TBorderLineStyle;
  AColor: TColor; AWidth: Single; ARadius: Integer; APPI: Integer; AFocused: Boolean; AAlpha: Single = 1.0);

  function LScale(AValue: Integer): Integer;
  begin
    Result := MulDiv(AValue, APPI, 96);
  end;

  // 색 밝기 가감(양수=밝게, 음수=어둡게) — groove/inset 2톤 엣지용.
  function LShade(ABase: TColor; ADelta: Integer): TColor;
  begin
    var LRgb := ColorToRGB(ABase);
    var LR := Max(0, Min(255, Integer(GetRValue(LRgb)) + ADelta));
    var LG := Max(0, Min(255, Integer(GetGValue(LRgb)) + ADelta));
    var LB := Max(0, Min(255, Integer(GetBValue(LRgb)) + ADelta));
    Result := TColor(RGB(LR, LG, LB));
  end;

begin
  if not Assigned(AD2D) then
  begin
    Exit;
  end;

  case ABorderStyle of
    blsNone:
      begin
        // 그리지 않음
      end;

    blsSolid:
      begin
        if ARadius > 0 then
        begin
          AD2D.DrawRoundRectOutline(ARect, ARadius, AColor, AAlpha, AWidth);
        end
        else
        begin
          AD2D.DrawRect(ARect, AColor, AAlpha, AWidth);
        end;
      end;

    blsDashed:
      begin
        var LStroke := DashStroke([3, 3]);
        if ARadius > 0 then
        begin
          AD2D.DrawRoundRectOutlineEx(ARect, ARadius, AColor, LStroke, AAlpha, AWidth);
        end
        else
        begin
          AD2D.DrawRectEx(ARect, AColor, LStroke, AAlpha, AWidth);
        end;
      end;

    blsDotted:
      begin
        var LStroke := DashStroke([1, 2]);
        LStroke.StartCap := csRound;   // 둥근 캡 → 점 느낌
        LStroke.EndCap := csRound;
        if ARadius > 0 then
        begin
          AD2D.DrawRoundRectOutlineEx(ARect, ARadius, AColor, LStroke, AAlpha, AWidth);
        end
        else
        begin
          AD2D.DrawRectEx(ARect, AColor, LStroke, AAlpha, AWidth);
        end;
      end;

    blsDouble:
      begin
        var LGap := LScale(2);
        if LGap < 1 then
        begin
          LGap := 1;
        end;

        var LInset := Round(AWidth) + LGap;
        var LInner := ARect;
        InflateRect(LInner, -LInset, -LInset);
        // 작은 컨트롤에서 안쪽 사각형이 뒤집히면(폭/높이 음수) 안쪽 선은 생략하고 바깥 선만 그린다.
        var LInnerValid := (LInner.Right > LInner.Left) and (LInner.Bottom > LInner.Top);

        if ARadius > 0 then
        begin
          var LInnerRadius := ARadius - LInset;
          if LInnerRadius < 0 then
          begin
            LInnerRadius := 0;
          end;

          AD2D.DrawRoundRectOutline(ARect, ARadius, AColor, AAlpha, AWidth);
          if LInnerValid then
          begin
            AD2D.DrawRoundRectOutline(LInner, LInnerRadius, AColor, AAlpha, AWidth);
          end;
        end
        else
        begin
          AD2D.DrawRect(ARect, AColor, AAlpha, AWidth);
          if LInnerValid then
          begin
            AD2D.DrawRect(LInner, AColor, AAlpha, AWidth);
          end;
        end;
      end;

    blsGroove:
      begin
        { 융기(ridge) 느낌 — 상/좌 밝게, 하/우 어둡게. Shape/Radius 는 무시하고 4변으로.
          주의: Bottom·Right 는 <b>배타 경계</b>다. 그 좌표에 선을 그으면 클라이언트 밖이라
            잘려서 <b>위·왼쪽만 보인다</b>(그래서 홈이 아니라 반쪽 테두리로 보였다). }
        var LLight := LShade(AColor, 40);
        var LDark := LShade(AColor, -40);
        var LB := ARect.Bottom - 1;
        var LR := ARect.Right - 1;
        AD2D.DrawLine(ARect.Left, ARect.Top, LR, ARect.Top, LLight, AAlpha, AWidth);
        AD2D.DrawLine(ARect.Left, ARect.Top, ARect.Left, LB, LLight, AAlpha, AWidth);
        AD2D.DrawLine(ARect.Left, LB, LR, LB, LDark, AAlpha, AWidth);
        AD2D.DrawLine(LR, ARect.Top, LR, LB, LDark, AAlpha, AWidth);
      end;

    blsInset:
      begin
        // 눌린(sunken) 느낌 — 상/좌 어둡게, 하/우 밝게(groove 반전). Shape/Radius 무시.
        var LLight := LShade(AColor, 40);
        var LDark := LShade(AColor, -40);
        var LB := ARect.Bottom - 1;
        var LR := ARect.Right - 1;
        AD2D.DrawLine(ARect.Left, ARect.Top, LR, ARect.Top, LDark, AAlpha, AWidth);
        AD2D.DrawLine(ARect.Left, ARect.Top, ARect.Left, LB, LDark, AAlpha, AWidth);
        AD2D.DrawLine(ARect.Left, LB, LR, LB, LLight, AAlpha, AWidth);
        AD2D.DrawLine(LR, ARect.Top, LR, LB, LLight, AAlpha, AWidth);
      end;

    blsUnderline:
      begin
        { 하단 밑줄만 — Shape/CornerRadius 무시.
          주의: Bottom 이 아니라 Bottom-1 이다. 배타 경계에 그으면 보이지 않는다. }
        AD2D.DrawLine(ARect.Left, ARect.Bottom - 1, ARect.Right - 1, ARect.Bottom - 1,
          AColor, AAlpha, AWidth);
      end;

    blsFocusAccent:
      begin
        var LColor := AColor;
        var LWidth := AWidth;
        if AFocused then
        begin
          LColor := Theme('accent');
          LWidth := AWidth * 1.5;
        end;

        if ARadius > 0 then
        begin
          AD2D.DrawRoundRectOutline(ARect, ARadius, LColor, AAlpha, LWidth);
        end
        else
        begin
          AD2D.DrawRect(ARect, LColor, AAlpha, LWidth);
        end;
      end;

    blsShadow:
      begin
        var LShadowOff := LScale(2);
        var LBlur := LShadowOff * 1.5;

        { 주의: 그림자를 <b>안쪽으로 물려</b> 그린다. 컨트롤은 자기 사각형 밖에 그릴 수 없으므로
          ARect 그대로 넘기면 흐릿한 어두운 덩어리가 <b>면 전체를 덮는다</b> — 패널이
          통째로 회색으로 보이던 원인이다. 가장자리 안쪽에 띠로 남겨 두면 떠 있는 느낌만
          남고 내용은 가려지지 않는다. }
        var LShadowRect := ARect;
        InflateRect(LShadowRect, -Round(LBlur), -Round(LBlur));
        if (LShadowRect.Right > LShadowRect.Left) and (LShadowRect.Bottom > LShadowRect.Top) then
        begin
          AD2D.DrawShadow(LShadowRect, ARadius, LBlur, LShadowOff, LShadowOff,
            Theme('shadow'), 0.25);
        end;

        if ARadius > 0 then
        begin
          AD2D.DrawRoundRectOutline(ARect, ARadius, AColor, AAlpha, AWidth);
        end
        else
        begin
          AD2D.DrawRect(ARect, AColor, AAlpha, AWidth);
        end;
      end;

    blsAccentBar:
      begin
        // 좌측 세로 강조 막대 — Shape 무시. 나머지 테두리는 얇게.
        var LBarW := LScale(3);
        if LBarW < 1 then
        begin
          LBarW := 1;
        end;

        AD2D.DrawRect(ARect, AColor, 0.3 * AAlpha, AWidth);
        AD2D.FillRoundRect(Rect(ARect.Left, ARect.Top, ARect.Left + LBarW, ARect.Bottom),
          LBarW div 2, Theme('accent'));
      end;
  end;
end;

function DrawShortcutText(AD2D: TD2DCanvas; AX, AY: Integer; const AShortcut: string;
  ABaseColor: TColor; ATextColor: TColor = clNone; AHeight: Integer = 0): Integer;
const
  { 바닥에서 틀 밝기 — 96DPI 와 무관한 색 값이다. 밝은 테마는 어둡게, 어두운 테마는
    밝게 틀어야 캡이 <b>얹혀 있는 것</b>으로 보인다. }
  CKbdShift = 22;
begin
  Result := 0;
  if (AD2D = nil) or (AShortcut = '') then
  begin
    Exit;
  end;

  var LBg := ABaseColor.AdjustBrightness(-CKbdShift);
  if IsDarkTheme then
  begin
    LBg := ABaseColor.AdjustBrightness(CKbdShift);
  end;

  var LText := ATextColor;
  if LText = clNone then
  begin
    LText := Theme('text');
  end;

  Result := AD2D.DrawKbdCap(AX, AY, AShortcut, LText, LBg, Theme('border'), AHeight);
end;

procedure ApplyThemeTo(AParent: TWinControl);
var
  LThemeable: IThemeable;
begin
  for var I := 0 to AParent.ControlCount - 1 do
  begin
    var LCtrl := AParent.Controls[I];

    if Supports(LCtrl, IThemeable, LThemeable) then
      LThemeable.ApplyTheme;

    if LCtrl is TWinControl then
      ApplyThemeTo(TWinControl(LCtrl));
  end;
end;

procedure ApplyLanguageTo(AParent: TWinControl);
var
  LLang: ILanguage;
begin
  for var I := 0 to AParent.ControlCount - 1 do
  begin
    var LCtrl := AParent.Controls[I];

    if Supports(LCtrl, ILanguage, LLang) then
      LLang.ApplyLanguage;

    if LCtrl is TWinControl then
      ApplyLanguageTo(TWinControl(LCtrl));
  end;
end;

{ CanTakeFocus 는 FBUIA(Vcl.UIAProvider)로 올라갔다 — FBControls 를 쓰지 않는 패키지의
  컨트롤도 같은 판정으로 SetFocus 를 방어하기 위해서다. }

function ScaleToPPI(AValue: Integer; APPI: Integer): Integer;
begin
  Result := MulDiv(AValue, APPI, 96);
end;

function ScaleToPPI(AValue: Single; APPI: Integer): Single;
begin
  Result := AValue * APPI / 96;
end;

function ShortenPathText(AD2D: TD2DCanvas; const AText: string;
  AMaxWidth: Integer): string;
const
  CEllipsis = '…';
begin
  Result := '';

  if (AText = '') or (AMaxWidth <= 0) or (AD2D = nil) then
  begin
    Exit;
  end;

  { 다 들어가면 손대지 않는다. }
  if AD2D.TextWidth(AText) <= AMaxWidth then
  begin
    Result := AText;
    Exit;
  end;

  { 마지막 구분자 뒤 조각(파일명·마지막 세그먼트)을 통째로 남긴다. 구분자가 없으면
    가운데를 자를 근거가 없으므로 빈 문자열로 물러나 뒤쪽 말줄임에 맡긴다. }
  var LCut := 0;
  for var I := Length(AText) downto 1 do
  begin
    if CharInSet(AText[I], ['\', '/']) then
    begin
      LCut := I;
      Break;
    end;
  end;

  if (LCut = 0) or (LCut = Length(AText)) then
  begin
    Exit;
  end;

  var LTail := Copy(AText, LCut, Length(AText) - LCut + 1);

  { 마지막 조각조차 못 들어가면 가운데 생략은 의미가 없다 — 역시 뒤쪽 말줄임에 맡긴다. }
  if AD2D.TextWidth(CEllipsis + LTail) > AMaxWidth then
  begin
    Exit;
  end;

  { 앞머리를 최대 몇 글자까지 붙일 수 있는지 이분 탐색한다. 자주 다시 그려지는 자리라
    한 글자씩 재면 긴 경로에서 측정 호출이 그대로 비용이 된다. }
  var LLow := 0;
  var LHigh := LCut - 1;
  var LBest := 0;
  while LLow <= LHigh do
  begin
    var LMid := (LLow + LHigh) div 2;
    if AD2D.TextWidth(Copy(AText, 1, LMid) + CEllipsis + LTail) <= AMaxWidth then
    begin
      LBest := LMid;
      LLow := LMid + 1;
    end
    else
    begin
      LHigh := LMid - 1;
    end;
  end;

  Result := Copy(AText, 1, LBest) + CEllipsis + LTail;
end;

procedure ChangeBiDiModeAlignment(var Alignment: TAlignment);
begin
  case Alignment of
    taLeftJustify:
      Alignment := taRightJustify;
    taRightJustify:
      Alignment := taLeftJustify;
  end;
end;

procedure ApplyDisplayText(AControl: TControl; const AText: string);
begin
  if not Assigned(AControl) then
  begin
    Exit;
  end;

  if AText = '' then
  begin
    { 주의: <b>VCL 이 <u>이름을 캡션에 베껴</u> 넣는다.</b> <c>TControl.SetName</c> 은
      <c>csSetCaption</c> 컨트롤(패널·라벨·단추 …)의 캡션이 비어 있으면 <b>거기에 이름을
      적는다</b> — 디자이너에서 떨군 패널에 <c>Panel1</c> 이 찍히는 그 동작이다.
      <c>AddControl</c> 은 이름을 먼저 걸므로, 글자를 <b>빈 문자열로</b> 넘긴 컨트롤은
      그대로 두면 화면에 <c>pnlDirection</c> 같은 내부 이름이 그려진다.
      주의: 패널이 제 이름을 그리면 그 위에 놓인 라벨과 <b>겹쳐 보인다</b>. 컴파일도
        게이트도 잡지 못한다.
      주의: <b>이름과 같을 때만</b> 지운다 — 부르는 쪽이 그 전에 일부러 넣어 둔 캡션은 남긴다. }
    if (csSetCaption in AControl.ControlStyle) and (AControl.Name <> '') and
      SameText(TCaptionAccess(AControl).Caption, AControl.Name) then
    begin
      TCaptionAccess(AControl).Caption := '';
    end;

    Exit;
  end;

  var LTaken := False;
  if AControl is TCustomControl then
  begin
    LTaken := TCustomControl(AControl).SetDisplayText(AText);
  end
  else
  if AControl is TGraphicControl then
  begin
    LTaken := TGraphicControl(AControl).SetDisplayText(AText);
  end;

  if not LTaken then
  begin
    raise EControlError.CreateFmt(
      SRes(@SBaseDisplayTextNotAcceptedFormat),
      [AControl.ClassName]);
  end;
end;

function FocusIfPossible(AControl: TWinControl): Boolean;
begin
  Result := False;

  if not Assigned(AControl) then
    Exit;

  { SC 컨트롤은 SetFocus 가 이미 조용하고 성공 여부까지 돌려준다. }
  if AControl is TCustomControl then
  begin
    Result := TCustomControl(AControl).TrySetFocus;
    Exit;
  end;

  if not CanTakeFocus(AControl) then
    Exit;

  AControl.SetFocus;
  Result := True;
end;

{$REGION 'TCustomControl'}

function TCustomControl.ColorGoesOverStyle: Boolean;
begin
  Result := PaintsChosenColor;
end;

procedure TCustomControl.FontApplied;
begin
  inherited;

  if Font.Color <> FLastFontColor then
  begin
    FLastFontColor := Font.Color;
    FFontColorChosen := not FGivingFontColor and (FLastFontColor <> clNone) and (FLastFontColor <> clDefault) and
      (FLastFontColor <> clWindowText) and (FLastFontColor <> Theme('text'));
    { 부모에게서 받은 색은 이 컨트롤에 정한 것이 아니다 }
    ColorSetByProgram(Vcl.Styles.spColor, FFontColorChosen and not FontIsTaken);
  end;

  { 부모의 글꼴을 받은 것은 앱이 정한 크기다 — 밀도가 제 크기로 되돌리지 않게 한다 }
  if FontIsTaken then
  begin
    FBaseFontSize := 0;
  end;

  MetricsChanged;
end;

procedure TCustomControl.MetricsChanged;
begin
  Invalidate;
end;

procedure TCustomControl.PrepareCanvasFont;
begin
  if FD2DCanvas = nil then
  begin
    Exit;
  end;

  FD2DCanvas.LiteralText := DrawsLiteralText;
  FD2DCanvas.PPI := CurrentPPI;

  { 줌은 치수에만 준다 — 글꼴은 Font.Size 가 이미 커져 있어 또 곱하면 두 배가 된다. }
  FD2DCanvas.Zoom := FZoomFactor;
  if not UsesStyleFont then
  begin
    FD2DCanvas.SetStyleFont('', -1, -1, -1);
    FD2DCanvas.SetFont(Font.Name, Font.Size);
    Exit;
  end;

  { 스타일시트의 글꼴을 캔버스에 건다 — 이후 모든 SetFont 가 그것을 앞세운다 }
  var LStyle := ResolvedStyle(FVisualState);
  var LBold := -1;
  var LItalic := -1;
  if LStyle.FontStyleSet then
  begin
    LBold := Ord(fsBold in LStyle.FontStyle);
    LItalic := Ord(fsItalic in LStyle.FontStyle);
  end;
  { :root 의 글꼴 — 스타일이 정하지 않았고 컨트롤도 글꼴을 직접 건드리지 않았을 때만 }
  var LFamily := LStyle.FontName;
  var LSize := LStyle.FontSize;
  if (LFamily = '') and (SheetRootFontName <> '') and SameText(Font.Name, SLang('system.font')) then
    LFamily := SheetRootFontName;
  if (LSize < 0) and (SheetRootFontSize > 0) and (Font.Size = FDefaultFontSize) then
    LSize := SheetRootFontSize;
  var LBase := Single(-1);
  if KeepsFontOffsets then
    LBase := Font.Size;
  FD2DCanvas.SetStyleFont(LFamily, LSize, LBold, LItalic, LBase);
  FD2DCanvas.SetFont(Font.Name, Font.Size);
end;

function TCustomControl.UsesStyleFont: Boolean;
begin
  Result := True;
end;

function TCustomControl.DrawsLiteralText: Boolean;
begin
  Result := False;
end;

function TCustomControl.KeepsFontOffsets: Boolean;
begin
  Result := False;
end;

function TCustomControl.ControlPPI: Integer;
begin
  Result := Round(CurrentPPI * FZoomFactor);
end;

function TCustomControl.Sc(AValue: Integer): Integer;
begin
  { DPI 와 앱 줌을 함께 반영한다 — ZoomFactor 주석 참조. }
  Result := Round(AValue * CurrentPPI / 96 * FZoomFactor);
end;

function TCustomControl.Sc(AValue: Single): Single;
begin
  Result := AValue * CurrentPPI / 96 * FZoomFactor;
end;

procedure TCustomControl.SetOpacity(AValue: Byte);
begin
  if FOpacity = AValue then
  begin
    Exit;
  end;

  FOpacity := AValue;
  Invalidate;
end;

procedure TCustomControl.SetTransparent(const AValue: Boolean);
begin
  if FTransparent = AValue then
  begin
    Exit;
  end;

  FTransparent := AValue;

  { 주의: csOpaque 를 벗기지 않는다 — 배경을 우리가 온전히 칠하므로 벗길 이유가 없고,
    벗기면 리사이즈 때 흰 깜빡임(WMEraseBkgnd 주석 참조)이 돌아온다. }
  Invalidate;
end;

function TCustomControl.AgentOptions: TArray<string>;
begin
  { 대부분의 칸은 고르는 칸이 아니다 — 목록을 가진 컨트롤만 재정의한다. }
  Result := nil;
end;

function TCustomControl.BackgroundColor(const ADefault: TColor): TColor;
begin
  if FTransparent then
  begin
    { 체크 상자는 투명으로 태어난다 — 앱이 정한 Color 가 그 기본값에 묻히면 대입이 조용히 사라진다. }
    var LChosen: TColor;
    if (not PaintsChosenColor or not ChosenColor(LChosen)) and
       not (FUseTheme and CachedResolvedStyle('', ssNormal).BgOverChosen) then
    begin
      Exit(ParentBgColor);
    end;
  end;

  Result := ADefault;
end;

procedure TCustomControl.BeginUpdate;
begin
  Inc(FUpdateCount);
end;

procedure TCustomControl.EndUpdate;
begin
  if FUpdateCount <= 0 then
  begin
    Exit;   // 짝이 맞지 않는 호출 — 개수를 음수로 내리지 않는다
  end;

  Dec(FUpdateCount);

  if (FUpdateCount = 0) and FUpdatePending then
  begin
    FUpdatePending := False;
    inherited Invalidate;
  end;
end;

procedure TCustomControl.SetFocus;
begin
  TrySetFocus;
end;

function TCustomControl.TrySetFocus: Boolean;
begin
  Result := CanTakeFocus(Self);

  if not Result then
  begin
    Exit;   // 숨김·비활성·부모 폼 없음 — VCL 이라면 예외였을 자리를 조용히 넘긴다
  end;

  inherited SetFocus;
end;

function TCustomControl.UpdateLocked: Boolean;
begin
  Result := FUpdateCount > 0;
end;

procedure TCustomControl.Invalidate;
begin
  { 잠금 중에는 요청만 기록하고 실제 무효화는 EndUpdate 로 미룬다 —
    컬렉션에 N 개를 넣을 때 N 번 다시 그리는 깜빡임을 없앤다(리뷰 22-23). }
  if FUpdateCount > 0 then
  begin
    FUpdatePending := True;
    Exit;
  end;

  { 주의: 선택이 바뀐 것을 여기서 알아챈다 — 선택 필드에 대입하는 자리가 컨트롤마다
    열 곳 넘게 흩어져 있어 자리마다 얹으면 빠뜨린다. 재정의하지 않은 컨트롤은
    UIASelectionKey 가 센티널을 돌려주어 곧바로 빠진다(비교 한 번).
    주의: 파괴 중에는 파생 필드가 이미 해제됐을 수 있어 키를 읽지 않는다. }
  if not (csDestroying in ComponentState) then
  begin
    SyncUIASelection;
  end;

  inherited;
end;

procedure TCustomControl.PaintWindow(DC: HDC);
begin
  { 주의: <b>덧그리기는 같은 프레임에 싣는다.</b> Paint 가 EndDraw 로 한 번 내보낸 <b>뒤에</b>
    새 프레임을 열어 덧그리면 — 창 렌더타깃은 그때마다 화면에 내보내므로 <b>덧그림 없는 화면이
    한 번 비쳐</b> 깜빡인다. 그래서 BeginD2DPaint 가
    캔버스의 <c>BeforeEndDraw</c> 에 걸어 두고, Paint 끝의 EndDraw 가 커밋 직전에 부른다. }
  FInPaintWindow := True;
  FAfterPaintDone := False;
  { a form designer's surface draws its controls in the look of the application it designs: its theme over the IDE's }
  var LThemeOwner: IThemeScope := nil;
  if ThemeScopesInUse > 0 then
  begin
    var LStyleOwner := OwningStyleForm(Self);
    if (LStyleOwner <> nil) and not Supports(LStyleOwner, IThemeScope, LThemeOwner) then
    begin
      LThemeOwner := nil;
    end;
  end;

  if LThemeOwner <> nil then
  begin
    PushThemeScope(LThemeOwner.ThemeScope);
  end;

  try
    inherited;
  finally
    if LThemeOwner <> nil then
    begin
      PopThemeScope;
    end;

    FInPaintWindow := False;

    { 걸어 둔 것이 불리지 않았으면 다음 프레임(측정용 BeginD2DPaint 따위)에 새지 않게 걷는다. }
    if Assigned(FD2DCanvas) and (FD2DCanvas is TD2DCanvas) then
    begin
      TD2DCanvas(FD2DCanvas).BeforeEndDraw := nil;
    end;
  end;

  if not Assigned(FOnAfterPaint) or FAfterPaintDone then
  begin
    Exit;
  end;

  { 주의: 안전망 — Paint 가 EndDraw 에 닿지 않고 물러난 경우(그릴 것이 없다며 일찍 나간 컨트롤)만
    새 프레임을 열어 덧그린다. }
  if not BeginD2DPaint then
  begin
    Exit;
  end;

  // 처리기가 예외를 내도 프레임은 닫는다 — 닫지 않으면 다음 프레임이 열리지 않는다.
  var LDefault := True;
  try
    FOnAfterPaint(Self, FD2DCanvas, LDefault);
  finally
    FD2DCanvas.EndDraw;
  end;
end;

function TCustomControl.GetKeyBindings: TKeyBindings;
begin
  if not Assigned(FKeyBindings) then
  begin
    FKeyBindings := TKeyBindings.Create;
  end;

  Result := FKeyBindings;
end;

function TCustomControl.AddKeyEvent(AKey: Word; AProc: TKeyProc;
  AShift: TShiftState): TCustomControl;
begin
  GetKeyBindings.Add(AKey, AProc, AShift);
  Result := Self;
end;

procedure TCustomControl.ClearKeyEvents;
begin
  if Assigned(FKeyBindings) then
  begin
    FKeyBindings.Clear;
  end;
end;

procedure TCustomControl.KeyDown(var Key: Word; Shift: TShiftState);
begin
  { 등록된 핸들러를 <b>기본 처리보다 먼저</b> 검사한다 — 그래야 사용자가 컨트롤의 기본
    키 동작을 덮어쓸 수 있다. 처리했다고 표시하면 Key 를 0 으로 지워 상속 처리를 막는다. }
  if Assigned(FKeyBindings) and FKeyBindings.HandleKey(Self, Key, Shift) then
  begin
    Key := 0;
    Exit;
  end;

  inherited;
end;

procedure TCustomControl.DoEnter;
begin
  inherited;

  { 주의: <b>보조기술에 포커스 이동을 알린다.</b> 프로바이더는 <b>물었을 때</b> 답할 뿐이라,
    이것을 보내지 않으면 NVDA·내레이터·센스리더는 <b>화면이 그대로인 줄 안다</b> —
    자동화·시험에서는 멀쩡해 보이므로 <b>없다는 사실 자체가 안 드러난다</b>.
    주의: 여기 한 곳에 두어 파생 117종이 저절로 얻는다. 듣는 쪽이 없거나 프로바이더가 아직
    없으면 NotifyFocus 안에서 곧바로 빠진다(비용 없음). }
  { 안의 컨트롤이 받았으면 알리는 것은 그 컨트롤이다. }
  if Focused then
  begin
    FUIAHost.EnsureProvider(Self);
    LogUIANotify(nkFocus, UIA_AutomationFocusChangedEventId, Null, Null);
    FUIAHost.NotifyFocus;
  end;

  Invalidate;
end;

function TCustomControl.TakesEntry: Boolean;
begin
  Result := Perform(WM_GETDLGCODE, 0, 0) and
    (DLGC_BUTTON or DLGC_DEFPUSHBUTTON or DLGC_UNDEFPUSHBUTTON) = 0;
end;

procedure TCustomControl.DoExit;
begin
  inherited;

  Invalidate;
end;

procedure TCustomControl.LogUIANotify(AKind: TUIANotifyKind; AId: Cardinal;
  const AOld, ANew: OleVariant);
begin
  var LProc := UIANotifyLog;
  if not Assigned(LProc) then
  begin
    Exit;
  end;

  { 호스트가 어디서 걸러 낼지를 여기서 미리 가늠한다 — 판정 순서를 호스트와 맞춰
    두어야 로그와 실제가 어긋나지 않는다. }
  var LState := nsSent;
  if not FUIAHost.HasProvider then
  begin
    LState := nsNoProvider;
  end
  else
  if not UiaClientsAreListening then
  begin
    LState := nsNoListener;
  end
  else
  if AKind = nkProperty then
  begin
    { 타입이 다르면 비교가 예외를 낼 수 있다 — 계측 때문에 앱이 죽으면 안 된다. }
    try
      if VarSameValue(AOld, ANew) then
      begin
        LState := nsSameValue;
      end;
    except
      // 비교할 수 없으면 "다른 값"으로 본다(호스트도 그렇게 다룬다).
    end;
  end;

  LProc(Self, AKind, AId, AOld, ANew, LState);
end;

procedure TCustomControl.NotifyUIAProperty(APropertyId: Cardinal; const AOld, ANew: OleVariant);
begin
  { 주의: 프로바이더를 <b>먼저</b> 확보한다 — WM_GETOBJECT 가 통지보다 늦게 오면
    이 컨트롤의 첫 통지가 통째로 버려진다. }
  FUIAHost.EnsureProvider(Self);
  LogUIANotify(nkProperty, APropertyId, AOld, ANew);
  FUIAHost.NotifyPropertyChanged(APropertyId, AOld, ANew);
end;

procedure TCustomControl.NotifyUIAEvent(AEventId: Integer);
begin
  FUIAHost.EnsureProvider(Self);
  LogUIANotify(nkEvent, AEventId, Null, Null);
  FUIAHost.NotifyEvent(AEventId);
end;

procedure TCustomControl.NotifyUIAStructureChanged;
begin
  FUIAHost.EnsureProvider(Self);
  LogUIANotify(nkStructure, 0, Null, Null);
  FUIAHost.NotifyStructureChanged;
end;

procedure TControlOwnedCollection.Notify(AItem: TCollectionItem;
  AAction: TCollectionNotification);
begin
  inherited;

  { 주의: 항목이 <b>드나든 때만</b> 구조 변경이다. 프로퍼티 하나가 바뀌는 것은
    Update 로 오므로 여기 걸리지 않는다 — 거기서 보내면 값 변경까지
    구조 변경으로 알리게 된다. }
  if not (AAction in [cnAdded, cnExtracted, cnDeleting]) then
  begin
    Exit;
  end;

  var LOwner := GetOwner;
  if LOwner is TCustomControl then
  begin
    TCustomControl(LOwner).NotifyUIAStructureChanged;
  end;
end;

function TCustomControl.UIASelectionKey: NativeInt;
begin
  { 센티널 — 재정의하지 않은 컨트롤은 선택 동기화 자체를 하지 않는다. }
  Result := Low(NativeInt);
end;

procedure TCustomControl.SyncUIASelection;
begin
  var LKey := UIASelectionKey;
  if LKey = Low(NativeInt) then
  begin
    Exit;
  end;

  { 주의: 첫 회는 기록만 한다 — 기준선이 없으면 기동하자마자 한 번 쏜다. }
  if not FUIASelSeen then
  begin
    FUIASelSeen := True;
    FUIASelLast := LKey;
    Exit;
  end;

  if FUIASelLast = LKey then
  begin
    Exit;
  end;

  FUIASelLast := LKey;
  NotifyUIAEvent(UIA_SelectionItem_ElementSelectedEventId);
end;

procedure TCustomControl.CMEnabledChanged(var AMsg: TMessage);
begin
  inherited;

  { 주의: <b>활성/비활성이 바뀐 것을 보조기술에 알린다.</b> 프로바이더는 물었을 때만
    답하므로, 이것을 보내지 않으면 스크린리더는 <b>여전히 누를 수 있는 줄 안다</b>.
    에이전트도 마찬가지로 이미 꺼진 단추를 계속 후보로 둔다.
    주의: <see cref="NotifyUIAProperty"/> 를 여기 한 곳에 두어 파생 전체가 저절로 얻는다.

    주의: <c>CM_ENABLEDCHANGED</c> 는 <b>부모가 꺼져도</b> 온다 — 그때 이 컨트롤의
    <c>Enabled</c> 는 바뀌지 않았으므로 그대로 보내면 <b>거짓 통지</b>가 된다.
    직전 값과 견주어 실제로 달라진 때만 보낸다.
    주의: 기준을 <c>Enabled</c> 자기 값으로 잡은 것은 프로바이더의 폴백
    (<c>UIA_IsEnabledPropertyId</c> → <c>FControl.Enabled</c>)과 <b>같은 값을 보기 위해서</b>다.
    한쪽만 부모까지 따지면 보고와 통지가 어긋난다. }
  if FUIAEnabledLast <> Enabled then
  begin
    NotifyUIAProperty(UIA_IsEnabledPropertyId, FUIAEnabledLast, Enabled);
    FUIAEnabledLast := Enabled;
  end;

  { 주의: <b>다시 그린다.</b> VCL 은 <c>Enabled</c> 가 바뀌어도 창을 무효화하지 않는다 —
    표준 컨트롤은 OS 가 제 모습을 다시 그리지만 <b>우리는 직접 그리므로</b> 아무도 시키지
    않으면 <b>옛 모습이 그대로 남는다</b>. 증상은 「눌러도 안 되는데 켜져 보이다가, 마우스를
    올리면 그제야 회색이 된다」로 나타난다 — 호버가 무효화를 일으켜 우연히 갱신되는 것이다.
    주의: <see cref="Invalidate"/> 는 그릴 것이 없으면 값이 싸다 — 조건 없이 부른다. }
  Invalidate;
end;

constructor TCustomControl.Create(AOwner: TComponent);
begin
  inherited;

  { 주의: 첫 SC 컨트롤이 만들어질 때 한 번만 건다(참조 셈). SC 컨트롤이 없는 앱은 지불하지 않는다. }
  if not Assigned(GWheelDelivery) then
  begin
    GWheelDelivery := TWheelDelivery.Create;
  end;

  GWheelDelivery.Attach;

  FZoomFactor := 1;
  { 통지 기준선 — 생성 직후의 상태를 담아 둔다(기본 True). }
  FUIAEnabledLast := Enabled;

  FOpacity := 255;
  FUseTheme := True;
  FLastFontColor := Font.Color;

  { 상태 전환은 전역 기본값을 따른다. 이미 만들어진 컨트롤에는 영향이 없도록
    생성 시점에 한 번만 읽는다. }
  FAnimateStateChanges := AnimateStateChangesDefault;
  FVisualState := ssNormal;
  FPrevVisualState := ssNormal;
  FStateBlend := 1;
  FPartTrans := TPartTransition.Create(Self);

  ControlStyle := ControlStyle + [csOpaque];
  { DoubleBuffered 불필요 — D2D DC 렌더타겟이 자체 버퍼링.
    csOpaque + WMEraseBkgnd 처리(아래)로 리사이즈 시 흰 플리커 방지.
    주의: <b>부모의 더블 버퍼를 물려받지도 않는다.</b> TForm 이 DoubleBuffered 를 켜므로 그대로
      두면 VCL 이 그릴 때마다 메모리 DC·비트맵을 새로 만들고 한 번 더 복사한다 — D2D 버퍼 위에
      겹치는 헛일이다. GDI 로 직접 그리는 파생은 DoubleBuffered := True 를 스스로 켠다.
    주의: 창 없는 자식(라벨)이 들어오면 CMControlListChange 가 다시 켠다 — 없으면 호버마다 깜빡인다. }
  ParentDoubleBuffered := False;
  { 주의: <b>글꼴의 기준 DPI 를 <c>FCurrentPPI</c> 와 맞춘다 — 안 맞추면 두 번 스케일된다.</b>
    <c>TFont.Create</c> 는 <c>FPixelsPerInch := ScreenLogPixels</c>(시스템 DPI)로 태어나는데
    <c>TControl</c> 의 <c>FCurrentPPI</c> 는 <b>96</b> 으로 태어난다. 200% 화면에서
    <c>Size := 9</c> 는 그래서 <c>Height = -24</c> (이미 확대된 값)가 되는데, 이 컨트롤을
    <c>Parent</c> 에 붙이는 순간 VCL <c>TControl.SetParent</c> 가 <c>ScaleForPPI(192)</c> 를
    불러 <c>ChangeScale(192, 96)</c> 로 <b>한 번 더</b> 곱한다 — <c>Height = -48</c>,
    <c>Size = 18</c>. SC 컨트롤은 <c>D2D.SetFont(Font.Name, Font.Size)</c> 로 <b>pt</b> 를
    넘겨 그리므로 그대로 <b>글자만 두 배</b>가 된다.
    주의: <c>.dfm</c> 으로 스트리밍된 컨트롤은 <c>csLoading</c> 이라 <c>ScalingFlags</c> 를 쓰고,
      <c>Font</c> 가 <c>.dfm</c> 에 없으면 <c>sfFont</c> 가 빠져 <b>우연히</b> 맞는다 —
      그래서 <b>코드로 만든 컨트롤에서만</b> 드러난다.
    주의: <b><c>Size</c> 보다 먼저</b> 세워야 한다 — <c>Size</c> 세터가 이 값으로 <c>Height</c> 를 낸다. }
  Font.PixelsPerInch := 96;
  GiveFont(SLang('system.font'), 9);
  FBaseFontSize := Font.Size;
  { 주의: 96DPI <b>논리값</b>이다 — 쓰는 자리에서 <c>Sc()</c> 로 올린다.
    여기서 <c>Screen.PixelsPerInch</c> 로 올려 두면 두 가지가 틀린다:
    ①per-monitor 에서 그것은 <b>주 모니터</b> 값이라 다른 배율의 모니터에서 어긋나고,
    ②<c>ChangeScale</c> 이 이 필드를 재계산하지 않아 <b>DPI 가 바뀌어도 그대로</b>다. }
  FMinWidth := 80;
  FMinHeight := 40;
  FStyleCache := TDictionary<string, TResolvedStyle>.Create;
  RegisterThemeObserver(Self);
end;

destructor TCustomControl.Destroy;
begin
  if Assigned(GWheelDelivery) then
  begin
    GWheelDelivery.Detach;
  end;

  if TAppInfo.ShuttingDown then
    TCrashReport.Breadcrumb(ClassName + '.Destroy begin');

  FStyleCache.Free;

  { 진행 중인 부분 전환을 끊고 상태를 해제한다. }
  FreeAndNil(FPartTrans);

  { 키 바인딩은 지연 생성이라 nil 일 수 있다. }
  FreeAndNil(FKeyBindings);

  // UIA 프로바이더 정리: 내부 참조 무효화(FControl=nil) 후 UIA 프레임워크와 연결 해제.
  // 클라이언트의 잔여 참조가 이후 메서드를 호출해도 nil 가드로 UIA_E_ELEMENTNOTAVAILABLE 반환(dangling 차단).
  // SendMessage 컨텍스트 예외(RPC_E_CANTCALLOUT) 처리까지 TUIAHost.Release 안에 있다.
  FUIAHost.Release;

  UnregisterThemeObserver(Self);
  RestoreParkedCanvas;
  FreeAndNil(FForeignCanvas);
  FreeAndNil(FD2DCanvas);

  inherited;
end;

procedure TCustomControl.ApplyLanguage;
begin
  { 서브클래스에서 오버라이드 }
end;

function TCustomControl.UIAAutomationId: string;
begin
  // 미지정이면 빈 문자열 — 프로바이더(TUIAProvider.RootAutomationId)가 컴포넌트 Name 으로 폴백한다.
  Result := FAutomationId;
end;

procedure TCustomControl.ApplyTheme;
begin
  ThemeChanged;
end;

procedure TCustomControl.RestoreParkedCanvas;
begin
  if FParkedCanvas <> nil then
  begin
    FD2DCanvas := FParkedCanvas;
    FParkedCanvas := nil;
  end;
end;

procedure TCustomControl.HandleFrameLost;
begin
  if HandleAllocated and not (csDestroying in ComponentState) then
  begin
    Invalidate;
  end;
end;

function TCustomControl.SubstituteCanvas(ACanvas: TD2DCanvas): TD2DCanvas;
begin
  Result := FD2DCanvas;
  FD2DCanvas := ACanvas;
end;

function TCustomControl.BeginD2DPaint: Boolean;
begin
  Result := False;
  if csDestroying in ComponentState then
    Exit;

  if (ClientWidth <= 0) or (ClientHeight <= 0) then
    Exit;

  { 창 없는 플랫폼: 폼이 연 프레임(PaintTarget, Paint 안에서만 있다)에 얹혀 그린다 — 창 렌더타깃·
    DC 캔버스 전환과 갱신 영역 클립이 없다(플랫폼 프레임은 통째로 그려진다). }
  var LTarget := PaintTarget;
  if LTarget = nil then
    Exit;

  if FD2DCanvas = nil then
  begin
    FD2DCanvas := TD2DCanvas.Create;
  end;

  var LBase: TD2D1Matrix3x2F;
  LTarget.GetTransform(LBase);
  FD2DCanvas.AttachSharedFrame(LTarget, LBase);
  if not FD2DCanvas.BeginDraw then
    Exit;

  FD2DCanvas.OnFrameLost := HandleFrameLost;
  PrepareCanvasFont;
  FD2DCanvas.GlobalAlpha := FOpacity / 255;
  if FOpacity < 255 then
  begin
    FD2DCanvas.FadeBaseColor := ParentBgColor;
  end
  else
  begin
    FD2DCanvas.FadeBaseColor := clNone;
  end;
  Result := True;
end;

function TCustomControl.CanvasOpacity: Single;
begin
  Result := FOpacity / 255;
end;

procedure TCustomControl.DoPaintD2D(ACanvas: TD2DCanvas);
begin
  { 재정의한 컨트롤만 그린다 — 베이스는 그릴 것이 없다. }
end;

type
  TD2DPaintHook = procedure(ACanvas: TD2DCanvas) of object;

{ 코드 주소를 점프 스텁 너머의 실제 함수로 — 다른 패키지(.fpl)의 클래스 VMT 에는 가져온 메서드가
  <b>가져오기 스텁</b>(jmp [rip+disp32])의 주소로 들어 있다. 이 패키지 안의 <c>@TGraphicControl.DoPaintD2D</c>
  는 실제 함수 주소라, 그대로 비교하면 「재정의하지 않았음」을 못 알아본다(vclx 의 TDivider·TLine·TRuler 가
  DoPaint 대신 빈 DoPaintD2D 로 가서 아무것도 그리지 않던 원인). }
function RealCodeAddress(ACode: Pointer): Pointer;
begin
  Result := ACode;
  for var I := 1 to 4 do
  begin
    if Result = nil then
      Exit;
    var LBytes := PByte(Result);
    if (LBytes[0] = $FF) and (LBytes[1] = $25) then
      { jmp qword ptr [rip + disp32]: the address in the slot after the instruction }
      Result := PPointer(LBytes + 6 + PInteger(LBytes + 2)^)^
    else if LBytes[0] = $E9 then
      { jmp rel32 }
      Result := LBytes + 5 + PInteger(LBytes + 1)^
    else
      Exit;
  end;
end;

procedure DrawGdiOnFrame(const ATarget: ID2D1RenderTarget; ACanvas: Vcl.Graphics.TCanvas; const ARect: TRect;
  ATransparent: Boolean; const ADraw: TProc);
begin
  if ARect.IsEmpty or (ATarget = nil) then
    Exit;

  { pixels of the frame for one of the control's units }
  var DpiX, DpiY: Single;
  ATarget.GetDpi(DpiX, DpiY);
  var Scale := EnsureRange(DpiX / 96, 0.25, 8);
  var PaintWidth := Ceil(ARect.Width * Scale);
  var PaintHeight := Ceil(ARect.Height * Scale);

  var Info := Default(TBitmapInfo);
  Info.bmiHeader.biSize := SizeOf(Info.bmiHeader);
  Info.bmiHeader.biWidth := PaintWidth;
  Info.bmiHeader.biHeight := -PaintHeight;
  Info.bmiHeader.biPlanes := 1;
  Info.bmiHeader.biBitCount := 32;
  Info.bmiHeader.biCompression := BI_RGB;

  var Bits: array[Boolean] of PCardinal := [nil, nil];
  var Pictures: array[Boolean] of HBITMAP := [0, 0];
  try
    for var OnWhite := False to ATransparent do
    begin
      var Pixels: Pointer := nil;
      Pictures[OnWhite] := CreateDIBSection(0, Info, DIB_RGB_COLORS, Pixels, 0, 0);
      if Pictures[OnWhite] = 0 then
        Exit;
      Bits[OnWhite] := Pixels;
      var MemoryDC := CreateCompatibleDC(0);
      var Before := SelectObject(MemoryDC, Pictures[OnWhite]);
      if OnWhite then
        PatBlt(MemoryDC, 0, 0, PaintWidth, PaintHeight, WHITENESS);
      SetGraphicsMode(MemoryDC, GM_ADVANCED);
      var Transform := Default(XFORM);
      Transform.eM11 := Scale;
      Transform.eM22 := Scale;
      Transform.eDx := -ARect.Left * Scale;
      Transform.eDy := -ARect.Top * Scale;
      SetWorldTransform(MemoryDC, Transform);

      var ContextBefore := TDrawnCanvas(ACanvas).BeginContext(MemoryDC);
      try
        ADraw();
      finally
        TDrawnCanvas(ACanvas).EndContext(ContextBefore);
        GdiFlush;
        SelectObject(MemoryDC, Before);
        DeleteDC(MemoryDC);
      end;
    end;

    if ATransparent then
    begin
      { premultiplied: the picture on black, with the alpha the two tell }
      var OnBlack := Bits[False];
      var White := Bits[True];
      for var I := 1 to PaintWidth * PaintHeight do
      begin
        var Dark := OnBlack^;
        var Light := White^;
        var Clear := (Integer(Light and $FF) - Integer(Dark and $FF) +
          Integer((Light shr 8) and $FF) - Integer((Dark shr 8) and $FF) +
          Integer((Light shr 16) and $FF) - Integer((Dark shr 16) and $FF)) div 3;
        var Alpha := Cardinal(255 - EnsureRange(Clear, 0, 255));
        OnBlack^ := (Alpha shl 24) or (Min((Dark shr 16) and $FF, Alpha) shl 16) or
          (Min((Dark shr 8) and $FF, Alpha) shl 8) or Min(Dark and $FF, Alpha);
        Inc(OnBlack);
        Inc(White);
      end;
    end;

    var Properties := Default(D2D1_BITMAP_PROPERTIES);
    Properties.pixelFormat.format := DXGI_FORMAT_B8G8R8A8_UNORM;
    Properties.pixelFormat.alphaMode := if ATransparent then D2D1_ALPHA_MODE_PREMULTIPLIED else D2D1_ALPHA_MODE_IGNORE;
    Properties.dpiX := 96;
    Properties.dpiY := 96;
    var Size := Default(D2D_SIZE_U);
    Size.width := PaintWidth;
    Size.height := PaintHeight;
    var Picture: ID2D1Bitmap := nil;
    if Succeeded(ATarget.CreateBitmap(Size, Bits[False], PaintWidth * 4, Properties, Picture)) then
    begin
      var Destination := Default(D2D_RECT_F);
      Destination.left := ARect.Left;
      Destination.top := ARect.Top;
      Destination.right := ARect.Left + PaintWidth / Scale;
      Destination.bottom := ARect.Top + PaintHeight / Scale;
      ATarget.DrawBitmap(Picture, @Destination);
    end;
  finally
    for var OnWhite := False to True do
      if Pictures[OnWhite] <> 0 then
        DeleteObject(Pictures[OnWhite]);
  end;
end;

procedure TCustomControl.Paint;
begin
  { 주의: <b>DoPaintD2D 를 재정의한 컨트롤에서만</b> 프레임을 연다. 안 그러면 Paint 를 직접 재정의하고
    맨 앞에서 inherited 를 부르는 기존 컨트롤이 빈 프레임을 한 번 내보내 깜빡인다. }
  var LHook: TD2DPaintHook := DoPaintD2D;

  if RealCodeAddress(TMethod(LHook).Code) = RealCodeAddress(@TCustomControl.DoPaintD2D) then
  begin
    inherited;

    Exit;
  end;

  if not BeginD2DPaint then
  begin
    Exit;
  end;

  { 주의: BeginD2DPaint 로 연 프레임은 반드시 EndDraw 로 닫는다 — 안 닫으면 아무것도 화면에 나오지 않는다. }
  try
    { opacity: 스타일시트가 정하면 컨트롤 전체를 그 투명도의 레이어에 그린다 }
    var LStyleOpacity := ResolvedStyle(FVisualState).Opacity;
    if (LStyleOpacity >= 0) and (LStyleOpacity < 1) then
    begin
      D2D.PushLayer(ClientRect, 0, LStyleOpacity);
      try
        DoPaintD2D(D2D);
      finally
        D2D.PopClip;
      end;
    end
    else
    begin
      DoPaintD2D(D2D);
    end;
  finally
    D2D.EndDraw;
  end;
end;

{ CSS 의 cursor 이름을 커서로 }
function CssCursor(const AName: string; out ACursor: TCursor): Boolean;
begin
  Result := True;
  if (AName = 'pointer') or (AName = 'grab') then ACursor := crHandPoint
  else if AName = 'text' then ACursor := crIBeam
  else if (AName = 'default') or (AName = 'auto') then ACursor := crArrow
  else if (AName = 'wait') or (AName = 'progress') then ACursor := crHourGlass
  else if AName = 'not-allowed' then ACursor := crNo
  else if (AName = 'move') or (AName = 'all-scroll') then ACursor := crSizeAll
  else if (AName = 'ew-resize') or (AName = 'col-resize') then ACursor := crSizeWE
  else if (AName = 'ns-resize') or (AName = 'row-resize') then ACursor := crSizeNS
  else if AName = 'nesw-resize' then ACursor := crSizeNESW
  else if AName = 'nwse-resize' then ACursor := crSizeNWSE
  else if AName = 'crosshair' then ACursor := crCross
  else if AName = 'help' then ACursor := crHelp
  else Result := False;
end;

function TCustomControl.CursorAt(X, Y: Single): TCursor;
begin
  Result := inherited CursorAt(X, Y);
  if Result <> crDefault then
    Exit;
  var LName := ResolvedStyle(FVisualState).CursorName;
  var LCursor: TCursor;
  if (LName <> '') and CssCursor(LName, LCursor) then
    Result := LCursor;
end;

procedure TCustomControl.CreateParams(var Params: TCreateParams);
begin
  inherited;

  { 자식 컨트롤을 받는 컨테이너는 Tab 키가 내부를 탐색할 수 있도록 설정 }
  if csAcceptsControls in ControlStyle then
    Params.ExStyle := Params.ExStyle or WS_EX_CONTROLPARENT;

  { 자식 컨트롤 영역을 부모 paint 에서 제외 — 자식 위에 덮어 그리며 생기는 깜빡임 방지
    (예: 툴바 호버 상태 변경 → 전체 invalidate → 자식 SpinEdit 영역 재도색) }
  Params.Style := Params.Style or WS_CLIPCHILDREN;
end;

procedure TCustomControl.CreateWnd;
begin
  inherited;

  if not FAfterCreateWndDone then
  begin
    FAfterCreateWndDone := True;
    DoAfterCreateWnd;
  end;
end;

procedure TCustomControl.DestroyWnd;
begin
  { 주의: 창이 다시 만들어지면(RecreateWnd) 핸들이 바뀐다 — 옛 창에 묶인 렌더타깃에 그리면
    아무것도 보이지 않는다. 다음 그리기의 InitD2D 가 새 창으로 다시 만든다. }
  RestoreParkedCanvas;
  if FD2DCanvas is TD2DHwndCanvas then
  begin
    FreeAndNil(FD2DCanvas);
  end;

  inherited;
end;

procedure TCustomControl.DoAfterCreateWnd;
begin
  { 서브클래스에서 오버라이드 — TWinControl 자식 생성 등 }
end;

function TCustomControl.HitTestEdge(AX, AY: Integer): TResizeEdge;
begin
  { 주의: 히트 폭은 96DPI 논리값이다 — IsOnEdge 와 같은 Sc() 로 올린다. }
  var LZone := Sc(CResizeHitZone);

  { 우선순위: Left → Right → Top → Bottom }
  if (reLeft in FResizeEdges) and (AX < LZone) then
    Result := reLeft
  else
  if (reRight in FResizeEdges) and (AX >= ClientWidth - LZone) then
    Result := reRight
  else
  if (reTop in FResizeEdges) and (AY < LZone) then
    Result := reTop
  else
  if (reBottom in FResizeEdges) and (AY >= ClientHeight - LZone) then
    Result := reBottom
  else
    Result := reLeft; { fallback — IsOnEdge로 먼저 체크하므로 도달하지 않음 }
end;

function TCustomControl.WantsHwndCanvas: Boolean;
begin
  Result := False;   { 창 없는 플랫폼: 컨트롤마다 창 렌더타깃이 없다 }
  Exit;
  Result := UseHwndRenderTarget and not FHasGraphicChild and not (csDesigning in ComponentState);

  { 주의: 창 렌더타깃은 창 전체 크기의 텍스처를 잡는다. 한 변이 장치의 최대 텍스처(16384)를 넘는 컨트롤 —
    스크롤 상자 안에 통째로 펼친 긴 컨트롤 — 은 타깃을 만들지 못해 영영 그려지지 않는다. 그런 컨트롤은
    그릴 영역만 잡는 DC 캔버스로 그린다. }
  if Result and HandleAllocated and ((ClientWidth > 16384) or (ClientHeight > 16384)) then
  begin
    Result := False;
  end;
end;

procedure TCustomControl.InitD2D;
begin
  if (FD2DCanvas <> nil) or (csDestroying in ComponentState) then
    Exit;

  { 창이 아직 없으면(재기만 하는 경로) DC 캔버스로 시작한다 — BeginD2DPaint 가 첫 그리기에서
    창 캔버스로 바꾼다. }
  if WantsHwndCanvas and HandleAllocated then
  begin
    FD2DCanvas := TD2DHwndCanvas.Create(Handle);
  end
  else
  begin
    FD2DCanvas := TD2DCanvas.Create;
  end;

  PrepareCanvasFont;
end;

function TCustomControl.IsOnEdge(AX, AY: Integer): Boolean;
begin
  Result := False;
  if FResizeEdges = [] then
    Exit;

  var LZone := Sc(CResizeHitZone);

  if (reLeft in FResizeEdges) and (AX < LZone) then
    Exit(True);

  if (reRight in FResizeEdges) and (AX >= ClientWidth - LZone) then
    Exit(True);

  if (reTop in FResizeEdges) and (AY < LZone) then
    Exit(True);

  if (reBottom in FResizeEdges) and (AY >= ClientHeight - LZone) then
    Exit(True);
end;

function TCustomControl.MeasureTextHeight(const AText: string): Integer;
begin
  if AText = '' then
    Exit(0);

  { 주의: <b>재려고 캔버스를 만들지 않는다.</b> <c>TD2DCanvas</c> 하나가 <b>70ms</b> 다
    (D2D DC 렌더타깃을 만든다). 아직 한 번도 그리지 않은 컨트롤이
    글자를 재려고 그 값을 치르면, 화면에 나오기도 <b>전에</b> 기동이 그만큼 늦어진다.
    그리기용 캔버스가 이미 있으면 그것으로 재고(같은 준비를 거쳐야 잰 값과 그린 값이 맞는다),
    없으면 <b>공용 측정 캔버스</b>를 빌려 쓴다 — 그리기용은 정말 그릴 때 만들어진다. }  if FD2DCanvas <> nil then
  begin
    { 주의: 재기와 그리기가 같은 준비를 거쳐야 한다 — MeasureTextWidth 의 주석 참조. }
    PrepareCanvasFont;

    Exit(FD2DCanvas.TextHeight(AText));
  end;

  var LMeasure := MeasureBegin(CurrentPPI);
  try
    LMeasure.Zoom := FZoomFactor;
    LMeasure.SetFont(Font.Name, Font.Size);

    Result := LMeasure.TextHeight(AText);
  finally
    MeasureEnd;
  end;
end;

function TCustomControl.AddControl<T>(const AName, AText: string;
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

function TCustomControl.AddControl<T>(const AName, AText: string;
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

function TCustomControl.SetDisplayText(const AValue: string): Boolean;
begin
  { 글자를 받는 컨트롤만 재정의한다 — 여기서는 받지 않았다고 알린다. }
  Result := False;
end;

function TCustomControl.MeasureTextWidth(const AText: string): Integer;
begin
  if AText = '' then
    Exit(0);

  { 주의: <b>재려고 캔버스를 만들지 않는다.</b> <c>TD2DCanvas</c> 하나가 <b>70ms</b> 다
    (D2D DC 렌더타깃을 만든다). 아직 한 번도 그리지 않은 컨트롤이
    글자를 재려고 그 값을 치르면, 화면에 나오기도 <b>전에</b> 기동이 그만큼 늦어진다.
    그리기용 캔버스가 이미 있으면 그것으로 재고(같은 준비를 거쳐야 잰 값과 그린 값이 맞는다),
    없으면 <b>공용 측정 캔버스</b>를 빌려 쓴다 — 그리기용은 정말 그릴 때 만들어진다. }  if FD2DCanvas <> nil then
  begin
    { 주의: 그리기와 <b>같은</b> 준비 — 배율을 빠뜨리면 잰 폭보다 그린 글자가 넓어진다. }
    PrepareCanvasFont;

    Exit(FD2DCanvas.TextWidth(AText));
  end;

  var LMeasure := MeasureBegin(CurrentPPI);
  try
    LMeasure.Zoom := FZoomFactor;
    LMeasure.SetFont(Font.Name, Font.Size);
    { 그릴 때와 같은 규칙: '&' 를 글자로 그리는 컨트롤은 글자로 잰다 }
    LMeasure.LiteralText := DrawsLiteralText;

    Result := LMeasure.TextWidth(AText);
  finally
    LMeasure.LiteralText := False;
    MeasureEnd;
  end;
end;

procedure TCustomControl.MouseDown(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer);
begin
  if (AButton = mbLeft) and (FResizeEdges <> []) and IsOnEdge(AX, AY) then
  begin
    FResizeDragging := True;
    FResizeDragEdge := HitTestEdge(AX, AY);

    case FResizeDragEdge of
    reLeft:
      begin
        FResizeDragStart := ClientToScreen(Point(AX, 0)).X;
        FResizeDragOriginal := Width;
      end;
    reRight:
      begin
        FResizeDragStart := ClientToScreen(Point(AX, 0)).X;
        FResizeDragOriginal := Width;
      end;
    reTop:
      begin
        FResizeDragStart := ClientToScreen(Point(0, AY)).Y;
        FResizeDragOriginal := Height;
      end;
    reBottom:
      begin
        FResizeDragStart := ClientToScreen(Point(0, AY)).Y;
        FResizeDragOriginal := Height;
      end;
    end;

    MouseCapture := True;
    Exit;
  end;

  { 좌클릭 시 포커스 이동 — TabStop(=포커스 대상으로 의도된) 컨트롤만 대상.
    툴바 플랫버튼·팝업 콘텐츠(TabStop=False)는 제외돼 포커스를 빼앗지 않는다.
    이로써 클릭/Tab 어느 경로로든 포커스 진입점이 일관된다. }
  if (AButton = mbLeft) and TabStop and FocusOnClick and not Focused and CanFocus then
    SetFocus;

  inherited;
end;

procedure TCustomControl.MouseMove(AShift: TShiftState; AX, AY: Integer);
begin
  if FResizeDragging then
  begin
    case FResizeDragEdge of
    reLeft:
      begin
        var LScreenPos := ClientToScreen(Point(AX, 0)).X;
        var LDelta := FResizeDragStart - LScreenPos;
        var LNewSize := Max(Sc(FMinWidth), FResizeDragOriginal + LDelta);

        if Align in [alNone] then
          Left := Left - (LNewSize - Width);

        Width := LNewSize;
      end;
    reRight:
      begin
        var LScreenPos := ClientToScreen(Point(AX, 0)).X;
        var LDelta := LScreenPos - FResizeDragStart;
        Width := Max(Sc(FMinWidth), FResizeDragOriginal + LDelta);
      end;
    reTop:
      begin
        var LScreenPos := ClientToScreen(Point(0, AY)).Y;
        var LDelta := FResizeDragStart - LScreenPos;
        var LNewSize := Max(Sc(FMinHeight), FResizeDragOriginal + LDelta);

        if Align in [alNone] then
          Top := Top - (LNewSize - Height);

        Height := LNewSize;
      end;
    reBottom:
      begin
        var LScreenPos := ClientToScreen(Point(0, AY)).Y;
        var LDelta := LScreenPos - FResizeDragStart;
        Height := Max(Sc(FMinHeight), FResizeDragOriginal + LDelta);
      end;
    end;

    Exit;
  end;

  inherited;
end;

procedure DesignSelect(AControl: TControl; AItem: TPersistent);
begin
  if Assigned(DesignHooks.Select) and Assigned(AItem) then
  begin
    DesignHooks.Select(AControl, AItem);
  end;
end;

procedure DesignEdit(AControl: TControl);
begin
  if Assigned(DesignHooks.Edit) then
  begin
    DesignHooks.Edit(AControl);
  end;
end;

procedure DesignModified(AControl: TControl);
begin
  var LForm := Vcl.WinForms.GetParentForm(AControl);
  if Assigned(LForm) and Assigned(LForm.Designer) then
  begin
    LForm.Designer.Modified;
  end;
end;

type
  { ActionLink(protected)를 읽는 접근자. }
  TClickControlAccess = class(TControl);

procedure DispatchControlClick(AControl: TControl; const AHandler: TNotifyEvent);
begin
  var LLink := TClickControlAccess(AControl).ActionLink;
  var LAction := AControl.Action;

  { 처리기가 따로 달려 있으면(액션의 OnExecute 가 아닌 것) 그것이 이긴다 — TControl.Click 과 같은 규칙. }
  if Assigned(AHandler) and Assigned(LAction) and
     ((TMethod(AHandler).Code <> TMethod(LAction.OnExecute).Code) or
      (TMethod(AHandler).Data <> TMethod(LAction.OnExecute).Data)) then
  begin
    AHandler(AControl);
    Exit;
  end;

  if not (csDesigning in AControl.ComponentState) and Assigned(LLink) then
  begin
    LLink.Execute(AControl);
    Exit;
  end;

  if Assigned(AHandler) then
  begin
    AHandler(AControl);
  end;
end;

function TCustomControl.DesignItemAt(AX, AY: Integer): TPersistent;
begin
  Result := nil;
end;

function TCustomControl.DesignOwnsMouse: Boolean;
begin
  Result := False;
end;

procedure TCustomControl.DesignItemClick(AItem: TPersistent);
begin
end;

procedure TCustomControl.DesignMoveItem(AItem, ATarget: TPersistent);
begin
  if not (AItem is TCollectionItem) or not (ATarget is TCollectionItem) or (AItem = ATarget) then
  begin
    Exit;
  end;

  var LFrom := TCollectionItem(AItem);
  var LTo := TCollectionItem(ATarget);
  if LFrom.Collection <> LTo.Collection then
  begin
    Exit;
  end;

  LFrom.Index := LTo.Index;
  Invalidate;
  DesignModified(Self);
  DesignSelect(Self, LFrom);
end;

function TCustomControl.DesignItemRect(AItem: TPersistent): TRect;
const
  STEP = 4;
begin
  Result := TRect.Empty;
  var LFound := False;
  var Y := 0;
  while Y < ClientHeight do
  begin
    var X := 0;
    while X < ClientWidth do
    begin
      if DesignItemAt(X, Y) = AItem then
      begin
        if not LFound then
        begin
          Result := Rect(X, Y, X + STEP, Y + STEP);
          LFound := True;
        end
        else
        begin
          Result.Union(Rect(X, Y, X + STEP, Y + STEP));
        end;
      end;

      Inc(X, STEP);
    end;

    Inc(Y, STEP);
  end;
end;

procedure TCustomControl.DesignDropMark(AShow: Boolean);
begin
  if (AShow = FDesignMarkShown) or FDesignDropRect.IsEmpty or not HandleAllocated then
  begin
    Exit;
  end;

  var DC := GetDC(Handle);
  try
    var R := FDesignDropRect;
    DrawFocusRect(DC, R);
    InflateRect(R, -1, -1);
    DrawFocusRect(DC, R);
  finally
    ReleaseDC(Handle, DC);
  end;

  FDesignMarkShown := AShow;
end;

procedure TCustomControl.DesignDropItem(AItem: TPersistent; AX, AY: Integer);
begin
  DesignMoveItem(AItem, DesignItemAt(AX, AY));
end;

procedure TCustomControl.CMDesignHitTest(var AMsg: TCMDesignHitTest);
begin
  AMsg.Result := 0;

  if Assigned(FDesignDownItem) then
  begin
    AMsg.Result := 1;
    Exit;
  end;

  if (AMsg.Keys and MK_LBUTTON) = 0 then
  begin
    Exit;
  end;

  if Assigned(DesignItemAt(AMsg.XPos, AMsg.YPos)) then
  begin
    AMsg.Result := 1;
  end;
end;

function TCustomControl.DesignMouse(var AMessage: TMessage): Boolean;
begin
  Result := False;

  var LPt := Point(SmallInt(LoWord(Cardinal(AMessage.LParam))), SmallInt(HiWord(Cardinal(AMessage.LParam))));
  var LOwn := DesignOwnsMouse;

  case AMessage.Msg of
    WM_LBUTTONDOWN:
      begin
        var LItem := DesignItemAt(LPt.X, LPt.Y);
        if not Assigned(LItem) then
        begin
          Exit;
        end;

        FDesignDownItem := LItem;
        FDesignDownPt := LPt;
        FDesignDragging := False;
        FDesignLastItem := LItem;

        { 스스로 처리하는 컨트롤은 놓은 뒤에 고른다(WndProc) — 디자이너가 마우스를 넘겨줄 때 컨트롤 자신을
          고르므로 먼저 골라 두면 덮이고, 누르는 중에 고르면 디자이너가 마우스를 끊어 컨트롤의 끌기가 취소된다. }
        if LOwn then
        begin
          Exit;
        end;

        DesignSelect(Self, LItem);
        MouseCapture := True;
        DesignItemClick(LItem);
        Result := True;
      end;

    WM_LBUTTONDBLCLK:
      begin
        if not Assigned(DesignItemAt(LPt.X, LPt.Y)) then
        begin
          Exit;
        end;

        { 컴포넌트 편집기를 연다 — 컴포넌트를 더블클릭한 것과 같다(열 디자이너·항목 편집기). }
        DesignEdit(Self);
        Result := True;
      end;

    WM_MOUSEMOVE:
      begin
        if not Assigned(FDesignDownItem) or LOwn then
        begin
          Exit;
        end;

        if not FDesignDragging and
           ((Abs(LPt.X - FDesignDownPt.X) > 4) or (Abs(LPt.Y - FDesignDownPt.Y) > 4)) then
        begin
          FDesignDragging := True;
        end;

        if FDesignDragging then
        begin
          Winapi.Windows.SetCursor(Screen.Cursors[crDrag]);

          { 놓일 자리 — 대상이 바뀔 때만 다시 구한다. }
          var LTarget := DesignItemAt(LPt.X, LPt.Y);
          if LTarget <> FDesignDropTarget then
          begin
            DesignDropMark(False);
            FDesignDropTarget := LTarget;
            FDesignDropRect := TRect.Empty;
            if Assigned(LTarget) and (LTarget <> FDesignDownItem) then
            begin
              FDesignDropRect := DesignItemRect(LTarget);
            end;

            DesignDropMark(True);
          end;
        end;

        Result := True;
      end;

    WM_LBUTTONUP:
      begin
        if not Assigned(FDesignDownItem) then
        begin
          Exit;
        end;

        { 주의: 스스로 처리하는 컨트롤은 놓기까지 받아야 한다 — 받을지는 상위 WndProc 안의 판정(CM_DESIGNHITTEST)이
          정하므로 지우는 것은 WndProc 가 그 뒤에 한다. }
        if LOwn then
        begin
          Exit;
        end;

        var LItem := FDesignDownItem;
        var LDragged := FDesignDragging;
        FDesignDownItem := nil;
        FDesignDragging := False;
        DesignDropMark(False);
        FDesignDropTarget := nil;
        FDesignDropRect := TRect.Empty;

        MouseCapture := False;
        if LDragged then
        begin
          DesignDropItem(LItem, LPt.X, LPt.Y);
        end;

        Result := True;
      end;

    WM_RBUTTONDOWN, WM_RBUTTONUP:
      begin
        { 방금 고른 요소 위에서만 요소 메뉴 — 다른 자리는 IDE 메뉴(컴포넌트)를 그대로 둔다. }
        var LItem := DesignItemAt(LPt.X, LPt.Y);
        if not Assigned(LItem) or (LItem <> FDesignLastItem) then
        begin
          Exit;
        end;

        if AMessage.Msg = WM_RBUTTONUP then
        begin
          DesignItemMenu(LItem, ClientToScreen(LPt));
        end;

        Result := True;
      end;

    WM_CAPTURECHANGED:
      begin
        { 다른 창이 마우스를 가져갔다(Esc·대화상자) — 끌기를 버린다. }
        if Assigned(FDesignDownItem) and not LOwn and (HWND(AMessage.LParam) <> Handle) then
        begin
          FDesignDownItem := nil;
          FDesignDragging := False;
          DesignDropMark(False);
          FDesignDropTarget := nil;
          FDesignDropRect := TRect.Empty;
        end;
      end;
  end;
end;

procedure TCustomControl.DesignItemMenu(AItem: TPersistent; const AScreenPt: TPoint);
const
  CMD_FRONT = 1;
  CMD_BACK = 2;
  CMD_DELETE = 3;
  CMD_EDIT = 4;

  function Flag(AEnabled: Boolean): UINT;
  begin
    Result := MF_STRING;
    if not AEnabled then
    begin
      Result := Result or MF_GRAYED;
    end;
  end;

begin
  { 주의: 네이티브 메뉴를 TPM_RETURNCMD 로 — 고른 명령을 그 자리에서 받는다(VCL TPopupMenu 는 나중에 WM_COMMAND 로 와서
    메뉴를 바로 풀 수 없다). }
  var LMenu := CreatePopupMenu;
  try
    if AItem is TCollectionItem then
    begin
      var LItem := TCollectionItem(AItem);
      AppendMenu(LMenu, Flag(LItem.Index > 0), CMD_FRONT, PChar(SRes(@SBaseDesign_Front)));
      AppendMenu(LMenu, Flag(LItem.Index < LItem.Collection.Count - 1), CMD_BACK, PChar(SRes(@SBaseDesign_Back)));
      AppendMenu(LMenu, MF_STRING, CMD_DELETE, PChar(SRes(@SBaseDesign_Delete)));
      AppendMenu(LMenu, MF_SEPARATOR, 0, nil);
    end;

    AppendMenu(LMenu, MF_STRING, CMD_EDIT, PChar(SRes(@SBaseDesign_Edit)));

    var LCmd := Integer(TrackPopupMenu(LMenu, TPM_RETURNCMD or TPM_RIGHTBUTTON, AScreenPt.X, AScreenPt.Y, 0,
      Handle, nil));
    case LCmd of
      CMD_FRONT, CMD_BACK:
        begin
          var LItem := TCollectionItem(AItem);
          if LCmd = CMD_FRONT then
          begin
            LItem.Index := LItem.Index - 1;
          end
          else
          begin
            LItem.Index := LItem.Index + 1;
          end;

          Invalidate;
          DesignModified(Self);
          DesignSelect(Self, LItem);
        end;

      CMD_DELETE:
        begin
          { 먼저 컨트롤을 고른다 — Object Inspector 가 지워질 항목을 들고 있으면 안 된다. }
          DesignSelect(Self, Self);
          FDesignLastItem := nil;
          AItem.Free;
          Invalidate;
          DesignModified(Self);
        end;

      CMD_EDIT:
        begin
          DesignEdit(Self);
        end;
    end;
  finally
    DestroyMenu(LMenu);
  end;
end;

function PopupContextMenu(AControl: TControl; AMenu: TComponent; const AMousePos: TPoint): Boolean;
var
  LMenu: IControlContextMenu;
  LPt: TPoint;
begin
  Result := False;
  if (AControl = nil) or not Supports(AMenu, IControlContextMenu, LMenu) then
  begin
    Exit;
  end;

  if (AMousePos.X = -1) and (AMousePos.Y = -1) then
  begin
    LPt := AControl.ClientToScreen(CenterPoint(AControl.ClientRect));
  end
  else
  begin
    LPt := AControl.ClientToScreen(AMousePos);
  end;

  Result := LMenu.PopupContext(AControl, LPt);
end;

function FontNeedsStoring(AFont: TFont; AParentFont: Boolean; ABaseSize: Integer): Boolean;
begin
  if AParentFont then
  begin
    Exit(False);
  end;

  { 주의: 비교 기준은 생성자가 세우는 값과 같아야 한다(TCustomControl·TGraphicControl.Create) —
    어긋나면 손대지 않은 컨트롤도 매번 글꼴을 쓰고, 반대로 바꾼 글꼴을 잃는다. }
  Result := not (SameText(AFont.Name, SLang('system.font')) and (AFont.Size = ABaseSize) and (AFont.Style = [])
    and (AFont.Color = clWindowText) and (AFont.Charset = DEFAULT_CHARSET) and (AFont.Pitch = fpDefault)
    and (AFont.Orientation = 0) and (AFont.Quality = fqDefault));
end;

procedure TCustomControl.DoContextPopup(AMousePos: TPoint; var AHandled: Boolean);
begin
  inherited DoContextPopup(AMousePos, AHandled);

  if FreedInEvent then
  begin
    Exit;
  end;

  { 델파이처럼 PopupMenu 에 건 메뉴를 띄운다. }
  if not AHandled and not (csDesigning in ComponentState) then
  begin
    if (PopupMenu = nil) and Assigned(DefaultMenuHook) then
      AHandled := DefaultMenuHook(Self, AMousePos)
    else
      AHandled := PopupContextMenu(Self, PopupMenu, AMousePos);
  end;
end;

function StoredUnlessDefault(AComponent: TComponent; AIsDefault: Boolean): Boolean;
begin
  Result := (csAncestor in AComponent.ComponentState) or not AIsDefault;
end;

procedure TWinControlFocusHelper.SetFocus;
begin
  if CanTakeFocus(Self) then
  begin
    inherited SetFocus;
  end;
end;

function FindModalScope(AControl: TControl): IModalScope;
begin
  Result := nil;
  if not Assigned(AControl) then
  begin
    Exit;
  end;

  var LParent := AControl.Parent;
  while Assigned(LParent) and not (LParent is TCustomWinForm) do
  begin
    if Supports(LParent, IModalScope, Result) then
    begin
      Exit;
    end;

    LParent := LParent.Parent;
  end;
end;

function TCustomControl.IsSCFontStored: Boolean;
begin
  Result := KeepsOwnFont or (not FontIsTaken and FontNeedsStoring(Font, ParentFont, FDefaultFontSize));
end;

procedure TCustomControl.AfterConstruction;
begin
  inherited;

  FDefaultFontSize := Font.Size;
  FDefaultTabStop := TabStop;
  FDefaultShowHint := ShowHint;
  FDefaultParentShowHint := ParentShowHint;
end;

function TCustomControl.IsSCTabStopStored: Boolean;
begin
  Result := StoredUnlessDefault(Self, TabStop = FDefaultTabStop);
end;

function TCustomControl.IsSCParentShowHintStored: Boolean;
begin
  Result := StoredUnlessDefault(Self, ParentShowHint = FDefaultParentShowHint);
end;

function TCustomControl.IsSCShowHintStored: Boolean;
begin
  { 부모를 따르면 값은 부모에서 온다(VCL 규칙). 생성자가 이미 부모를 끊어 둔 컨트롤만 값을 비교한다 —
    부모를 따르는 것이 기본인 컨트롤은 VCL 처럼 끊긴 순간부터 쓴다. }
  if ParentShowHint then
  begin
    Exit(False);
  end;

  Result := StoredUnlessDefault(Self, (not FDefaultParentShowHint) and (ShowHint = FDefaultShowHint));
end;

procedure TCustomControl.WndProc(var AMessage: TMessage);
begin
  if (csDesigning in ComponentState) and DesignMouse(AMessage) then
  begin
    Exit;
  end;

  { 버튼이 하나도 눌리지 않은 채 마우스가 움직인다 — 끌기는 이미 끝났다. 버튼 떼기를 받지 못하고 남은 끌기 상태
    (끄는 도중 다른 창으로 넘어갔다 온 경우)를 여기서 내린다. }
  if (AMessage.Msg = WM_MOUSEMOVE) and
     ((AMessage.WParam and (MK_LBUTTON or MK_RBUTTON or MK_MBUTTON)) = 0) then
  begin
    CancelPointerTracking;
  end;

  // 마우스가 들어올 때 휠 배달이 아직 걸려 있는지 본다(TWheelDelivery.Ensure 참조).
  if (AMessage.Msg = CM_MOUSEENTER) and Assigned(GWheelDelivery) then
  begin
    GWheelDelivery.Ensure;
  end;

  { 주의: 처리기가 이 컨트롤을 해제했을 수 있다 — 디자인 중이 아니면 돌아온 뒤 자신을 읽지 않는다. }
  var LDesigning := csDesigning in ComponentState;
  inherited WndProc(AMessage);

  if not LDesigning or not Assigned(FDesignDownItem) then
  begin
    Exit;
  end;

  if AMessage.Msg = WM_LBUTTONUP then
  begin
    { 스스로 처리하는 컨트롤(그리드) — 놓기까지 끝난 뒤에 요소를 고른다. }
    var LItem := FDesignDownItem;
    FDesignDownItem := nil;
    FDesignDragging := False;
    DesignSelect(Self, LItem);
  end;
end;

procedure TCustomControl.MouseUp(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer);
begin
  if (AButton = mbLeft) and FResizeDragging then
  begin
    FResizeDragging := False;
    MouseCapture := False;
    Exit;
  end;

  inherited;
end;

procedure TCustomControl.CancelResizeDrag;
begin
  if not FResizeDragging then
  begin
    Exit;
  end;

  FResizeDragging := False;

  // 능동 취소 경로(CM_CANCELMODE)에서 아직 캡처를 쥐고 있으면 해제한다.
  // WM_CAPTURECHANGED 는 이미 캡처가 넘어간 뒤이므로 GetCapture 체크로 재해제를 피한다.
  if HandleAllocated and (GetCapture = Handle) then
  begin
    MouseCapture := False;   // VCL CaptureControl 상태까지 동기화(MouseUp 과 대칭; raw ReleaseCapture 대신)
  end;
end;

procedure TCustomControl.WMCaptureChanged(var AMsg: TMessage);
begin
  // 다른 창이 마우스 캡처를 가져가면 리사이즈 드래그를 취소해 FResizeDragging 고착을 막는다.
  CancelResizeDrag;

  { 캡처를 <b>다른 창이 가져갔다</b> — 끌고 있던 것을 내린다.
    주의: 받는 창이 없는 경우(LParam = 0)는 여기서 내리지 않는다. VCL 은 캡처를 옮길 때 놓았다가 다시 잡으므로
    끌기를 막 시작한 순간에도 그 통지가 온다 — 그때 내리면 끌기가 시작하자마자 꺼진다. 그 경우(Alt+Tab 등)는
    버튼 없이 마우스가 움직일 때 WndProc 가 내린다. }
  if (AMsg.LParam <> 0) and (HWND(AMsg.LParam) <> WindowHandle) then
  begin
    CancelPointerTracking;
  end;

  inherited;
end;

procedure TCustomControl.CancelPointerTracking;
begin
  // 기반은 끌기 상태를 따로 들지 않는다.
end;

procedure TCustomControl.CMCancelMode(var AMsg: TCMCancelMode);
begin
  // 팝업/모달 등으로 VCL 이 모드 취소를 알리면 진행 중 리사이즈 드래그를 정리한다.
  CancelResizeDrag;

  if AMsg.Sender <> Self then
  begin
    CancelPointerTracking;
  end;

  inherited;
end;

function TCustomControl.EnsureStyleCacheFresh(out AScopeSheet: TStyleSheet; out AScopeGen: Integer): Boolean;
begin
  // 부모 폼이 IStyleScope 면 폼-로컬 시트를 전역 위에 캐스케이드(폼 우선)
  var LScope := OwningStyleForm(Self);
  AScopeSheet := nil;
  AScopeGen := 0;

  if LScope <> nil then
  begin
    AScopeSheet := LScope.ScopeStyleSheet;
    AScopeGen := LScope.ScopeStyleGen;
  end;

  var LThemeGen := ThemeGeneration;
  var LSheetGen := TStyleManager.Instance.SheetGeneration;

  { 무효화 판정 — 스탬프(테마 세대·앱 시트 세대·폼 스코프 시트·스코프 세대·StyleClass)가
    마지막 캐시 시점과 하나라도 다르면 전체를 비우고 다시 채운다. 이 다섯 값의 조합이
    ResolvedStyle 이 바뀔 수 있는 원인 전부다 — 테마 변경(ThemeChanged), 앱 시트
    재로드(TStyleManager.LoadFromText → SheetGeneration 증가), StyleClass 변경.
    주의: 스코프 시트/세대도 넣었다 — 폼-로컬 CSS 가 다시 로드되거나(ScopeStyleGen 증가) 컨트롤이
    다른 폼으로 재부모(reparent)되면(ScopeStyleSheet 포인터가 바뀜) 위 세 트리거만으로는
    잡히지 않는다. 여기서 값 비교가 아니라 "스탬프 전체 비교"로 처리하므로 ThemeChanged 를
    override 하고 inherited 를 안 부르는 서브클래스(실제로 존재 — TButton/TTabControl 등)가
    있어도 안전하다: 캐시 클리어를 가상 메서드 체인에 맡기지 않고, 조회 시점마다 직접 비교한다.
    주의: StyleCacheStampChanged(FColors 캐시를 스스로 들고 있는 TGrid/TStatusBar 등이 재사용)도
    바로 이 판정을 그대로 타므로, 무효화 조건이 두 곳에서 따로 정의되지 않는다. }
  Result := (FStyleCacheThemeGen <> LThemeGen) or (FStyleCacheSheetGen <> LSheetGen) or
     (FStyleCacheScopeSheet <> AScopeSheet) or (FStyleCacheScopeGen <> AScopeGen) or
     (FStyleCacheStyleClass <> FStyleClass);

  if Result then
  begin
    FStyleCache.Clear;
    FStyleCacheThemeGen := LThemeGen;
    FStyleCacheSheetGen := LSheetGen;
    FStyleCacheScopeSheet := AScopeSheet;
    FStyleCacheScopeGen := AScopeGen;
    FStyleCacheStyleClass := FStyleClass;
  end;
end;

procedure KeepTextReadable(var AStyle: TResolvedStyle; AGround: TColor);
begin
  if AStyle.FgOverChosen then
  begin
    Exit;
  end;

  var LThemeText := Theme('text');
  if (AStyle.Fg <> clNone) and (AStyle.Fg <> LThemeText) then
  begin
    Exit;
  end;

  var LReadable := ReadableTextColor(LThemeText, AGround);
  if LReadable <> LThemeText then
  begin
    AStyle.Fg := LReadable;
  end;
end;

{ 테마를 따르지 않기로 한 컨트롤 — 앱이 <b>정한</b> Color·Font.Color 를 테마색 대신 쓴다. 컨트롤마다 손대지 않고 한 곳에서
  끝난다.
  주의: 바탕과 글자는 늘 같은 쪽에서 나온다. 둘 다 정하지 않았으면 둘 다 테마이고(속성의 처음 값인 Windows 색을 바탕에만 쓰면
  어두운 테마에서 밝은 바탕에 밝은 글자가 된다), 바탕만 정했으면 글자는 그 바탕에서 읽히는 색이다.
  주의: 캐시에 넣기 전이 아니라 <b>돌려주기 직전</b>에 메운다 — Color/Font.Color 는 실행 중에
  바뀔 수 있는데, 캐시에 구워 두면 그 변경이 반영되지 않는다.
  AWhole: 컨트롤 자신의 바탕이고 정한 색을 그대로 칠하는 컨트롤이다(부분은 시트가 비워 둔 자리만 메운다). }
procedure ApplyNoTheme(var AStyle: TResolvedStyle; AColorChosen, AFontChosen, AWhole: Boolean; ABg, AFg: TColor);
begin
  var LOnChosen := AColorChosen and not AStyle.BgOverChosen and (AWhole or (AStyle.Bg = clNone));
  if LOnChosen then
  begin
    AStyle.Bg := ABg;
  end;

  if AStyle.FgOverChosen then
  begin
    Exit;
  end;

  if AFontChosen then
  begin
    if AStyle.Fg = clNone then
    begin
      AStyle.Fg := AFg;
    end;
  end
  else
  if LOnChosen and ((AStyle.Fg = clNone) or (AStyle.Fg = Theme('text'))) then
  begin
    AStyle.Fg := TextColorOn(ABg);
  end;
end;

function TCustomControl.CachedResolvedStyle(const APart: string; AState: TControlStyleState): TResolvedStyle;
begin
  // 디자인 시점이면 전역 디자인 스타일시트를 1회 로드(디자이너 WYSIWYG).
  // 런타임에는 호출되지 않아 회귀가 없다.
  if csDesigning in ComponentState then
  begin
    TStyleManager.Instance.EnsureDesignLoaded;
  end;

  var LScopeSheet: TStyleSheet;
  var LScopeGen: Integer;

  EnsureStyleCacheFresh(LScopeSheet, LScopeGen);
  if FStyleCacheCssGen <> AuthoredStyleGeneration then
  begin
    FStyleCache.Clear;
    FStyleCacheCssGen := AuthoredStyleGeneration;
  end;

  var LKey := IntToStr(Ord(AState)) + '|' + APart;

  if FStyleCache.TryGetValue(LKey, Result) then
  begin
    if not FUseTheme then
    begin
      ApplyNoTheme(Result, FColorChosen, HasFontColor, (APart = '') and PaintsChosenColor, PlainColor, Font.Color);
    end;
    Exit;
  end;

  if LScopeSheet <> nil then
  begin
    Result := TStyleManager.Instance.Resolve(ClassType, FStyleClass, AState,
      LScopeSheet, LScopeGen, APart);
  end
  else
  begin
    Result := TStyleManager.Instance.Resolve(ClassType, FStyleClass, AState, nil, 0, APart);
  end;
  { what the application's CSS says of this control (#name, its form's sheet, its own Style) goes over the theme }
  OverlayAuthoredStyle(Self, APart, AState, Result);

  FStyleCache.Add(LKey, Result);
  if not FUseTheme then
  begin
    ApplyNoTheme(Result, FColorChosen, HasFontColor, (APart = '') and PaintsChosenColor, PlainColor, Font.Color);
  end;
end;

procedure TCustomControl.SetUseTheme(const AValue: Boolean);
begin
  if FUseTheme = AValue then
  begin
    Exit;
  end;

  FUseTheme := AValue;
  Invalidate;
end;

function TCustomControl.ResolvedStyle(AState: TControlStyleState): TResolvedStyle;
begin
  Result := CachedResolvedStyle('', AState);

  { 앱이 정한 Color — 캐시에 굽지 않는다(실행 중에 바뀐다) }
  if PaintsChosenColor then
  begin
    var LChosen: TColor;
    if ChosenBackground(AState, LChosen) then
    begin
      Result.Bg := LChosen;
    end;
  end;

  if FFontColorChosen and PaintsChosenText then
  begin
    var LText: TColor;
    if ChosenTextColor(AState, LText) then
    begin
      Result.Fg := LText;
      Exit;
    end;
  end;

  if Enabled and (AState <> ssDisabled) then
  begin
    if FColorChosen and PaintsChosenColor then
    begin
      KeepTextReadable(Result, Result.Bg);
    end
    else
    if FTransparent and (Parent <> nil) then
    begin
      KeepTextReadable(Result, ParentBgColor);
    end;
  end;
end;

function TCustomControl.ResolvedPartStyle(const APart: string; AState: TControlStyleState): TResolvedStyle;
begin
  Result := CachedResolvedStyle(APart, AState);
end;

procedure TCustomControl.ChangeVisualState(ANewState: TControlStyleState);
begin
  if ANewState = FVisualState then
  begin
    Exit;
  end;

  FPrevVisualState := FVisualState;
  FVisualState := ANewState;

  { 디자이너에서는 즉시 바뀌어야 한다 — 폼을 편집하는데 색이 흐르면 방해만 된다. }
  if not FAnimateStateChanges or (csDesigning in ComponentState) then
  begin
    FStateBlend := 1;
    Invalidate;

    Exit;
  end;

  FStateBlend := 0;

  { 주의: 직전 전환이 아직 돌고 있으면 끊는다 — 두 트랙이 같은 FStateBlend 를 쓰면 값이 튄다.
    (전환 시간 안에 hover 를 여러 번 넘나들면 실제로 일어난다.) 핸들로 이 트랙만
    골라 끊어야 한다 — CancelFor(Self) 는 접기·전환 같은 다른 목적의 트랙까지 죽인다. }
  TAnimEngine.Cancel(FStateAnim);

  { 주의: 엔진이 대상 파괴를 감시하므로 여기서 수명을 따로 챙기지 않아도 된다.
    "동작 줄이기" 환경에서는 엔진이 트랙을 만들지 않고 진행률 1 을 즉시 준다. }
  var LSelf := Self;
  FStateAnim := TAnimEngine.Start(Self, StateTransitionMs(FPrevVisualState, FVisualState), ekOutCubic,
    procedure(AProgress: Single)
    begin
      LSelf.FStateBlend := AProgress;
    end);
end;

function TCustomControl.StateTransitionMs(AFrom, ATo: TControlStyleState): Integer;
begin
  { 빠져나오는 길만 따로 둘 수 있다 — 들어올 때는 즉각, 나갈 때는 여운. }
  if (ATo = ssNormal) and (StateFadeOutMs >= 0) then
  begin
    Exit(StateFadeOutMs);
  end;

  Result := StateFadeMs;
end;

procedure TCustomControl.ChangeHotPart(APart: Integer);
begin
  { being destroyed (the transition is freed before the control leaves its window): nothing to show }
  if FPartTrans = nil then
  begin
    Exit;
  end;

  if APart = FPartTrans.HotPart then
  begin
    Exit;
  end;

  { 디자이너에서는 즉시 바뀌어야 한다 — 폼을 편집하는데 색이 흐르면 방해만 된다.
    주의: 진행률을 굴리는 일은 TPartTransition 이 한다 — 컨트롤 전체 전환과 별개의
      트랙이라, 마우스가 닫기 버튼에 올라가 둘이 동시에 시작돼도 서로 끊지 않는다. }
  if not FAnimateStateChanges or (csDesigning in ComponentState) then
  begin
    FPartTrans.ChangeTo(APart, 0);
    Invalidate;

    Exit;
  end;

  { 부분 전환도 hover 축이다 — 들어오는 길/나가는 길로 매핑해 같은 규칙을 태운다. }
  if APart = NO_PART then
  begin
    FPartTrans.ChangeTo(APart, StateTransitionMs(ssHover, ssNormal));
  end
  else
  begin
    FPartTrans.ChangeTo(APart, StateTransitionMs(ssNormal, ssHover));
  end;
end;

function TCustomControl.BlendPartColor(AFrom, ATo: TColor; AT: Single): TColor;
begin
  { 주의: clNone 은 색이 아니라 "지정하지 않음"이다 — 섞으면 검정으로 흘러간다. }
  if (AT >= 1) or (AFrom = clNone) or (ATo = clNone) or (AFrom = ATo) then
  begin
    Exit(ATo);
  end;

  if AT <= 0 then
  begin
    Exit(AFrom);
  end;

  Result := LerpColor(AFrom, ATo, AT);
end;

function TCustomControl.PartHoverAlpha(APart: Integer): Single;
begin
  { 들어오는 부분은 차오르고, 나가는 부분은 같은 진행률만큼 빠진다. }
  Result := FPartTrans.AlphaOf(APart);
end;

function TCustomControl.GetHotPart: Integer;
begin
  Result := FPartTrans.HotPart;
end;

function TCustomControl.BlendStateColor(AFrom, ATo: TColor): TColor;
begin
  { 주의: clNone 과 STYLE_TRANSPARENT 는 색이 아니라 <b>"색 없음"을 뜻하는 표식</b>이다 —
    RGB 로 알고 섞으면 검정으로 흘러간다.
    주의: clNone 만 걸러 두었더니 STYLE_TRANSPARENT($FE000001)가 그대로 섞여, subtle 버튼에서
      마우스가 빠져나가는 동안(hover→normal 전이) 버튼이 <b>까맣게</b> 됐다. 표식은 하나만
      빼먹어도 증상이 똑같이 난다 — 둘 다 건다. }
  if (FStateBlend >= 1) or (AFrom = clNone) or (ATo = clNone)
    or (AFrom = STYLE_TRANSPARENT) or (ATo = STYLE_TRANSPARENT) or (AFrom = ATo) then
  begin
    Exit(ATo);
  end;

  Result := LerpColor(AFrom, ATo, FStateBlend);
end;

function TCustomControl.BlendedPartStyle(const APart: string): TResolvedStyle;
begin
  Result := ResolvedPartStyle(APart, FVisualState);

  if (FStateBlend >= 1) or (FPrevVisualState = FVisualState) then
  begin
    Exit;
  end;

  var LPrev := ResolvedPartStyle(APart, FPrevVisualState);

  Result.Bg := BlendStateColor(LPrev.Bg, Result.Bg);
  Result.Fg := BlendStateColor(LPrev.Fg, Result.Fg);
  Result.BorderColor := BlendStateColor(LPrev.BorderColor, Result.BorderColor);
end;

function TCustomControl.HotPartStyle(const APart: string; APartId: Integer;
  ASelected: Boolean): TResolvedStyle;
begin
  if ASelected then
  begin
    Exit(ResolvedPartStyle(APart, ssSelected));
  end;

  Result := ResolvedPartStyle(APart, ssNormal);

  var LT := PartHoverAlpha(APartId);
  if LT <= 0 then
  begin
    Exit;
  end;

  var LHover := ResolvedPartStyle(APart, ssHover);

  Result.Bg := BlendPartColor(Result.Bg, LHover.Bg, LT);
  Result.Fg := BlendPartColor(Result.Fg, LHover.Fg, LT);
  Result.BorderColor := BlendPartColor(Result.BorderColor, LHover.BorderColor, LT);
end;

procedure TCustomControl.SettleTransitions;
begin
  TAnimEngine.Cancel(FStateAnim);
  FStateAnim := 0;
  FPrevVisualState := FVisualState;
  FStateBlend := 1;

  FPartTrans.Settle;
end;

function TCustomControl.HoverAlpha: Single;
begin
  if FVisualState = ssHover then
  begin
    Exit(FStateBlend);
  end;

  if FPrevVisualState = ssHover then
  begin
    Exit(1 - FStateBlend);
  end;

  Result := 0;
end;

function TCustomControl.BlendedStyle(AState: TControlStyleState): TResolvedStyle;
begin
  Result := ResolvedStyle(AState);

  if (FStateBlend >= 1) or (FPrevVisualState = FVisualState) or (AState <> FVisualState) then
  begin
    Exit;
  end;

  var LPrev := ResolvedStyle(FPrevVisualState);

  Result.Bg := BlendStateColor(LPrev.Bg, Result.Bg);
  Result.Fg := BlendStateColor(LPrev.Fg, Result.Fg);
  Result.BorderColor := BlendStateColor(LPrev.BorderColor, Result.BorderColor);
end;

function TCustomControl.StyleCacheStampChanged: Boolean;
begin
  var LScopeSheet: TStyleSheet;
  var LScopeGen: Integer;

  Result := EnsureStyleCacheFresh(LScopeSheet, LScopeGen);
end;

procedure TCustomControl.StyleApplyFont(const AStyle: TResolvedStyle);
begin
  if (AStyle.FontName = '') and (AStyle.FontSize < 0) and (not AStyle.FontStyleSet) then
  begin
    Exit;
  end;

  var LFontStyle := Font.Style;

  if AStyle.FontStyleSet then
  begin
    LFontStyle := AStyle.FontStyle;
  end;

  D2D.SetFont(
    PickStr(AStyle.FontName, Font.Name),
    PickInt(AStyle.FontSize, Font.Size),
    fsBold in LFontStyle,
    fsItalic in LFontStyle);
end;

procedure PushPartStyleFont(ACanvas: TD2DCanvas; const APart: TResolvedStyle; const AFontName: string; AFontSize: Integer);
begin
  var LBold := -1;
  var LItalic := -1;
  if APart.FontStyleSet then
  begin
    LBold := Ord(fsBold in APart.FontStyle);
    LItalic := Ord(fsItalic in APart.FontStyle);
  end;

  var LSize := -1;
  if APart.FontSize > 0 then
  begin
    LSize := APart.FontSize;
  end;

  ACanvas.PushStyleFont(APart.FontName, LSize, LBold, LItalic);
  ACanvas.SetFont(AFontName, AFontSize);
end;

procedure PopPartStyleFont(ACanvas: TD2DCanvas; const AFontName: string; AFontSize: Integer);
begin
  ACanvas.PopStyleFont;
  ACanvas.SetFont(AFontName, AFontSize);
end;

procedure TCustomControl.StyleDrawBorder(const ARect: TRect; const AStyle: TResolvedStyle; ADefColor: TColor; ADefWidth: Single; ADefRadius: Integer; ABorderStyle: TBorderLineStyle);
begin
  var LColor: TColor;

  if not ResolveStyleColor(AStyle.BorderColor, ADefColor, LColor) then
  begin
    Exit;
  end;

  var LWidth := PickFloat(AStyle.BorderWidth, ADefWidth);
  var LRadius := PickInt(AStyle.Radius, ADefRadius);

  { 기본 실선은 기존 경로를 그대로 태워 픽셀 동일성을 보장한다(회귀 방지). }
  if ABorderStyle = blsSolid then
  begin
    if LRadius > 0 then
    begin
      D2D.DrawRoundRectOutline(ARect, LRadius, LColor, 1.0, LWidth);
    end
    else
    begin
      D2D.DrawRect(ARect, LColor, 1.0, LWidth);
    end;

    Exit;
  end;

  RenderBorderStyle(D2D, ARect, ABorderStyle, LColor, LWidth, LRadius, CurrentPPI, Focused);
end;

function TCustomControl.PaintedBgColor: TColor;
begin
  Result := PlainColor;
end;

procedure TCustomControl.ColorAssigned(AValue: TColor);
begin
  inherited;
  var LChosen := CountsAsColor(AValue);
  { 테마 색을 그대로 넣은 것은 정한 것으로 치지 않지만(쪽 컨트롤) 읽으면 그 값이다 }
  FColorGiven := FGivingColor or (not LChosen and (Integer(AValue) >= 0) and (AValue <> clNone) and (AValue <> clDefault));
  if LChosen <> FColorChosen then
  begin
    { 값이 그대로면 조상은 다시 그리지 않는다 }
    FColorChosen := LChosen;
    Invalidate;
  end;
end;

procedure TCustomControl.SetParentColor(AValue: Boolean);
begin
  if AValue then
  begin
    FColorGiven := False;
  end;
  FColorChosen := FColorChosen and not AValue;
  Invalidate;
  inherited;
end;

procedure TCustomControl.FontColorSetAgain;
begin
  if FFontColorChosen and not FontIsTaken then
  begin
    ColorSetByProgram(Vcl.Styles.spColor, True);
  end;
end;

function TCustomControl.CountsAsColor(AValue: TColor): Boolean;
begin
  Result := not FGivingColor and not IsDefaultColor(AValue);
end;

function TCustomControl.HasColor: Boolean;
begin
  Result := FColorChosen or FColorGiven;
end;

function TCustomControl.BornWindowColored: Boolean;
begin
  Result := IsDefaultColor(clWindow);
end;

function TCustomControl.PaintsChosenColor: Boolean;
begin
  Result := False;
end;

function TCustomControl.IsDefaultColor(AValue: TColor): Boolean;
begin
  Result := (AValue = clNone) or (AValue = clDefault);
end;

function TCustomControl.ChosenColor(out AColor: TColor): Boolean;
begin
  Result := FColorChosen;
  AColor := if Result then ThemedColor(PlainColor) else clNone;

  { ParentColor := True 를 직접 주었다. 태어날 때의 True 는 세지 않는다 — 그때는 테마의 바탕이다 }
  if not Result and FollowsParentColor and BornWindowColored then
  begin
    AColor := ThemedColor(Parent.ColorForChildren);
    Result := AColor <> clNone;
  end;
end;

function TCustomControl.ChosenBackground(AState: TControlStyleState; out AColor: TColor; const APart: string): Boolean;
begin
  if not FUseTheme then
  begin
    AColor := clNone;
    Exit(False);
  end;
  if not ChosenColor(AColor) then
  begin
    Exit(False);
  end;

  Result := not CachedResolvedStyle(APart, AState).BgOverChosen;
end;

function TCustomControl.HasFontColor: Boolean;
begin
  Result := FFontColorChosen and FontColorCounts and (PaintsFormFontColor or not FontIsTaken);
end;

function TCustomControl.PaintsChosenText: Boolean;
begin
  Result := True;
end;

function TCustomControl.ChosenTextColor(AState: TControlStyleState; out AColor: TColor; const APart: string): Boolean;
begin
  AColor := Font.Color;
  if APart <> '' then
  begin
    if CachedResolvedStyle(APart, AState).FgOverChosen then
    begin
      Exit(False);
    end;

    { 부분(항목·머리글)의 글자도 컨트롤 자신의 Style 이 정한 글자색을 따른다 }
    var LOwn := CachedResolvedStyle('', AState);
    if Enabled and LOwn.FgOverChosen then
    begin
      Exit(ResolveStyleColor(LOwn.Fg, clNone, AColor));
    end;

    if Enabled and LOwn.FgAuthored and not HasFontColor and not CachedResolvedStyle(APart, AState).FgAuthored then
    begin
      Exit(ResolveStyleColor(LOwn.Fg, clNone, AColor));
    end;
  end;

  Result := Enabled and HasFontColor and not CachedResolvedStyle('', AState).FgOverChosen;
end;

function TCustomControl.PaintsFormFontColor: Boolean;
begin
  Result := True;
end;

procedure TCustomControl.ParentFontChanged;
begin
  var LTook := FontIsTaken;
  inherited;
  { 폼의 글꼴이 도로 비었다 — 크기를 다시 밀도가 정한다 }
  if LTook and not FontIsTaken then
  begin
    FBaseFontSize := Font.Size;
  end;
end;

function TCustomControl.FontIsChosen: Boolean;
begin
  Result := not SameText(Font.Name, SLang('system.font')) or (Font.Size <> BaseFontSize) or (Font.Style <> []);
end;

procedure TCustomControl.GiveColor(AColor: TColor);
begin
  FGivingColor := True;
  try
    Color := AColor;
  finally
    FGivingColor := False;
  end;
end;

procedure TCustomControl.GiveFontColor(AColor: TColor);
begin
  FGivingFontColor := True;
  try
    inherited GiveFontColor(AColor);
  finally
    FGivingFontColor := False;
  end;
end;

function TCustomControl.ColorForChildren: System.UITypes.TColor;
begin
  { 자식이 앉은 자리에 보이는 색이다: 컨트롤 자신의 Style > 정한 Color > 라이브러리가 준 색 > 스스로 칠하는 바탕 > 부모의 것 }
  var LStyle := ResolvedStyle(ssNormal);
  if LStyle.BgOverChosen and ResolveStyleColor(LStyle.Bg, clNone, Result) then
  begin
    Exit;
  end;

  if PaintsChosenColor and ChosenColor(Result) then
  begin
    Exit;
  end;

  if FColorChosen then
  begin
    Exit(PlainColor);
  end;

  if FColorGiven then
  begin
    ResolveStyleColor(LStyle.Bg, PlainColor, Result);
    if Result <> clNone then
    begin
      Exit;
    end;
  end;

  Result := PaintedBgColor;
  if Result = PlainColor then
  begin
    { 칠하는 바탕을 따로 말하지 않는 컨트롤이다 }
    Result := inherited ColorForChildren;
  end;
end;

function TCustomControl.PaintedBgColorFor(AChild: TControl): TColor;
begin
  { 자식이 앉은 자리로 묻는다 — 구역마다 색이 다른 컨테이너는 PaintedBgColorAt 하나만
    재정의하면 되고, 자식 종류를 열거하지 않아도 된다. }
  if Assigned(AChild) then
  begin
    Result := PaintedBgColorAt(AChild.BoundsRect);
    Exit;
  end;

  Result := PaintedBgColor;
end;

function TCustomControl.PaintedBgColorAt(const ARect: TRect): TColor;
begin
  Result := PaintedBgColor;
end;

function TCustomControl.ParentBgColor: TColor;
begin
  Result := clNone;

  if Parent <> nil then
  begin
    { 주의: 부모가 SC 컨트롤이면 <b>실제로 칠하는 색</b>을 묻는다. Color 프로퍼티만 읽으면,
      Color 를 놔둔 채 테마색을 칠하는 컨테이너(TScrollBox 등) 위에서 모서리가 어긋난다. }
    if Parent is TCustomControl then
    begin
      Result := TCustomControl(Parent).PaintedBgColorFor(Self);
    end
    else
    begin
      Result := Parent.ColorForChildren;
    end;
  end;

  if Result = clNone then
  begin
    Result := Theme('bg');
  end;
end;

procedure TCustomControl.StyleFillBox(const ARect: TRect; const AStyle: TResolvedStyle; ADefBg: TColor; ADefRadius: Integer);
begin
  var LBg: TColor;

  if not ResolveStyleColor(AStyle.Bg, ADefBg, LBg) then
  begin
    Exit;   // 투명 → 미채움
  end;

  var LRadius := PickInt(AStyle.Radius, ADefRadius);

  if LRadius > 0 then
  begin
    { 둥근모서리 바깥 코너 삼각형을 부모색으로 먼저 메움 — 흰 점 아티팩트 방지 }
    D2D.FillRect(ARect, ParentBgColor);
    D2D.FillRoundRect(ARect, LRadius, LBg);
  end
  else
  begin
    D2D.FillRect(ARect, LBg);
  end;
end;

function TCustomControl.StyleTextColor(const AStyle: TResolvedStyle; ADefColor: TColor; out ADraw: Boolean): TColor;
begin
  ADraw := ResolveStyleColor(AStyle.Fg, ADefColor, Result);
end;

procedure TCustomControl.SetStyleClass(const AValue: string);
begin
  if FStyleClass <> AValue then
  begin
    FStyleClass := AValue;
    StyleTextChanged;
    Invalidate;
  end;
end;

procedure TCustomControl.ThemeChanged;
begin
  { 주의: 섞고 있던 <b>이전 상태 색이 옛 테마 색</b>이라 그대로 두면 잠깐 엉뚱한 색이 된다.
    테마 토글은 화면의 모든 컨트롤이 한꺼번에 겪으므로 눈에 잘 띈다 — 끊고 새 색으로 간다. }
  SettleTransitions;

  Invalidate;
end;

procedure TCustomControl.WMSetCursor(var AMsg: TWMSetCursor);
begin
  if (FResizeEdges <> []) and (AMsg.HitTest = HTCLIENT) then
  begin
    var LPt := ScreenToClient(Mouse.CursorPos);
    if IsOnEdge(LPt.X, LPt.Y) then
    begin
      case HitTestEdge(LPt.X, LPt.Y) of
        reLeft, reRight:
          Winapi.Windows.SetCursor(Screen.Cursors[crSizeWE]);
        reTop, reBottom:
          Winapi.Windows.SetCursor(Screen.Cursors[crSizeNS]);
      end;
      AMsg.Result := 1;
      Exit;
    end;
  end;

  inherited;
end;

function TCustomControl.WantKeyDlgCode: Word;
begin
  Result := 0;
end;

{ 휠을 스스로 받는다 — 선언부 주석 참조. }
procedure TCustomControl.WMMouseWheel(var AMessage: TWMMouseWheel);
begin
  { 플랫폼의 휠 배달(MouseWheel)에게 알린다 — 여기서 이미 물었으니 처리하지 않았어도 다시 묻지 않는다. }
  FWheelAsked := True;

  if DoMouseWheel(KeysToShiftState(AMessage.Keys), AMessage.WheelDelta,
    SmallPointToPoint(AMessage.Pos)) then
  begin
    AMessage.Result := 1;

    Exit;
  end;

  { 주의: <b>내가 못 하면 <u>부모</u>에게 넘긴다.</b> <c>WM_MOUSEWHEEL</c> 은
    <c>CM_MOUSEWHEEL</c> 과 달리 <b>부모로 전파되지 않는다</b> — 커서가 그리드 안의
    편집칸이나 스크롤 스트립처럼 <b>스스로 스크롤하지 않는 자식</b> 위에 있으면
    거기서 끊겨 <b>정작 굴려야 할 바깥 컨테이너가 못 받는다</b>.
    주의: <c>Parent</c> 를 타고 올라가다 폼에 닿으면 VCL 의 기본 경로로 넘어간다. }
  if Assigned(Parent) and Parent.HandleAllocated then
  begin
    AMessage.Result := SendMessage(Parent.Handle, WM_MOUSEWHEEL,
      TMessage(AMessage).WParam, TMessage(AMessage).LParam);
    if AMessage.Result <> 0 then
    begin
      Exit;
    end;
  end;

  inherited;
end;

procedure TCustomControl.WMGetDlgCode(var AMsg: TWMGetDlgCode);
begin
  inherited;

  AMsg.Result := AMsg.Result or WantKeyDlgCode;
end;

procedure TCustomControl.WMEraseBkgnd(var AMsg: TWMEraseBkgnd);
begin
  // csOpaque 자체 D2D 페인트가 전체 클라이언트를 덮으므로 배경 erase 를 생략해 흰 플래시(리사이즈
  // 깜빡임)를 막는다. 혹시 파생이 csOpaque 를 벗겨 부모가 비쳐야 하는 경우엔 표준 erase 를 수행한다.
  if csOpaque in ControlStyle then
  begin
    AMsg.Result := 1;
  end
  else
  begin
    inherited;
  end;
end;

procedure TCustomControl.WMGetObject(var AMessage: TMessage);
begin
  // 소멸 중 가드·루트 판별·프로바이더 생성은 전부 TUIAHost 안에 있다.
  if not FUIAHost.HandleGetObject(Self, AMessage) then
  begin
    inherited;
  end;
end;

{ 주의: 프레임리스 폼의 창 가장자리에서는 히트 테스트를 폼에게 넘긴다.

  프레임리스 폼은 WM_NCCALCSIZE 로 비클라이언트 프레임을 없애고, 캡션바(alTop)와 콘텐츠
  패널(alClient)이 창의 <b>모든 픽셀</b>을 덮는다. 마우스가 자식 HWND 위에 있으면 히트
  테스트를 그 자식이 처리하므로 <b>폼의 WM_NCHITTEST 가 아예 호출되지 않고</b>, 폼에
  작성돼 있는 HTLEFT/HTRIGHT/HTTOP/HTBOTTOM 코드가 도달하지 못한다 — 마우스로 창 크기를
  바꿀 수 없었던 원인이 이것이다(캡션 드래그·최대화는 캡션바가 자체 구현해 살아 있었다).

  HTTRANSPARENT 를 돌려주면 시스템이 z-order 아래로 계속 찾아 내려간다. 손자 컨트롤도
  전부 TCustomControl 자손이므로 같은 판단을 이어받아 결국 폼에 닿는다 — 한 곳에
  두는 이유다. 가장자리에 <b>비-SC</b> 컨트롤을 놓으면 여전히 막힌다. }
procedure TCustomControl.WMNCHitTest(var AMessage: TWMNCHitTest);
begin
  inherited;

  { 컨트롤이 이미 특별한 값을 냈으면 존중한다(스크롤바 등). }
  if AMessage.Result <> HTCLIENT then
  begin
    Exit;
  end;

  if csDesigning in ComponentState then
  begin
    Exit;
  end;

  var LForm := Vcl.WinForms.GetParentForm(Self);
  var LBand := GetFramelessBand(LForm);
  if LBand <= 0 then
  begin
    Exit;
  end;

  var LWinRect: TRect;
  if not GetWindowRect(LForm.Handle, LWinRect) then
  begin
    Exit;
  end;

  var LX := AMessage.XPos - LWinRect.Left;
  var LY := AMessage.YPos - LWinRect.Top;

  if (LX < LBand) or (LY < LBand) or
     (LX >= LWinRect.Width - LBand) or (LY >= LWinRect.Height - LBand) then
  begin
    AMessage.Result := HTTRANSPARENT;
  end;
end;

procedure TCustomControl.ApplyDensity(ADensity: TDensity);
begin
  // 기본은 무시. 입력 컨트롤이 override 한다.
end;

procedure TCustomControl.ChangeScale(M, D: Integer; isDpiChange: Boolean);
begin
  inherited;

  { 주의: 배율이 바뀌면 섞고 있던 이전 값이 옛 배율 기준이라 맞지 않는다 — 특히 픽셀을
    보간하는 전환(스크롤 위치 등)은 목표 지점이 어긋난다. 끊고 새 값으로 보낸다. }
  SettleTransitions;

  { 주의: DPI 변경이면 TFont.ScaleForDPI 가 Height 와 PixelsPerInch 를 함께 바꿔 Size 가
    보존되므로 기준값도 그대로 유효하다. 반면 ScaleBy(ZoomPercent 등)는 Height 만 바꿔
    Size 가 달라지므로, 그대로 두면 "개발자가 폰트를 정했다"로 오인된다. }
  if not isDpiChange and not ParentFont then
  begin
    FBaseFontSize := Font.Size;
  end;

  { 주의: 앱 줌은 CurrentPPI 를 바꾸지 않으므로 여기서 누적해 둔다 — 안 하면 Sc() 가
    줌을 통째로 놓친다(ZoomFactor 주석 참조). DPI 변경은 CurrentPPI 가 받으므로 제외. }
  if not isDpiChange and (D > 0) then
  begin
    FZoomFactor := FZoomFactor * M / D;
  end;

  { 주의: <b>캔버스의 배율도 여기서 함께 옮긴다.</b> 캔버스 PPI 는 <c>InitD2D</c> 가 만들 때 한 번만
    세우고, 그 뒤로는 <c>BeginD2DPaint</c> 를 거치는 그리기에서만 고친다. 여기서 옮기지 않으면
    <b>재기만 하는</b> 길(내용 폭·줄 높이·자동 크기)과 <c>D2D.BeginDraw</c> 를 직접 여는 Paint 는
    모니터를 옮긴 뒤에도 옛 배율로 잰다.
    <c>CurrentPPI</c> 가 바뀌는 길은 이것 하나뿐이라 여기서 맞추면 전부가 맞는다.
    주의: <c>MetricsChanged</c> <b>보다 먼저</b> — 다시 재는 쪽이 새 배율의 캔버스를 봐야 한다. }
  PrepareCanvasFont;

  { 주의: 배율이 바뀌면 글자 폭에서 계산해 둔 배치가 전부 옛 값이다. }
  MetricsChanged;
end;

procedure TCustomControl.Loaded;
begin
  inherited;

  UpdateDensity;
end;

procedure TCustomControl.PropagateDensity;
begin
  for var I := 0 to ControlCount - 1 do
  begin
    if not (Controls[I] is TCustomControl) then
    begin
      Continue;
    end;

    var LChild := TCustomControl(Controls[I]);
    if LChild.Density <> cdDefault then
    begin
      { 자기 밀도를 명시한 자식 — 그 아래는 그 자식의 스코프다. 건드리지 않는다. }
      Continue;
    end;

    LChild.UpdateDensity;
    LChild.PropagateDensity;
  end;
end;

function TCustomControl.ScopeDensity: TDensity;
begin
  Result := FDensity;
end;

procedure TCustomControl.SetDensity(const AValue: TDensity);
begin
  if FDensity = AValue then
  begin
    Exit;
  end;

  FDensity := AValue;
  UpdateDensity;

  { 주의: 자식 트리 전체(손자 이하 포함)에 재귀 전파한다. 자기 밀도를 명시한 자식을 만나면
    그 아래는 건드리지 않는다 — PropagateDensity 내부에서 판단한다. }
  PropagateDensity;

  Invalidate;
end;

procedure TCustomControl.SetParent(AParent: TWinControl);
begin
  inherited;

  { 스트리밍 중(csLoading)에는 Loaded 에서 처리하므로 건너뛴다. 런타임 생성 컨트롤은
    Loaded 가 호출되지 않으므로, 부모가 실제로 붙는 이 시점에 한 번 해석해야 한다.
    주의: AAllowGlobal=True — 이 경로로 오는 컨트롤은 .dfm 높이가 없는 런타임 생성 컨트롤뿐이라
    전역 ControlDensity 기본값을 크기에 적용해도 안전하다. }
  if not (csLoading in ComponentState) then
  begin
    UpdateDensity(True);
  end;
end;

procedure TCustomControl.AdoptFontSizeAsDefault;
begin
  FBaseFontSize := Font.Size;
  FDefaultFontSize := Font.Size;
end;

procedure TCustomControl.SyncBaseFontSize;
begin
  FBaseFontSize := Font.Size;
end;

procedure TCustomControl.UpdateDensity(AAllowGlobal: Boolean);
begin
  if csDestroying in ComponentState then
  begin
    Exit;
  end;

  var LExplicit := False;
  var LDensity := ResolveDensity(Self, LExplicit);

  { 주의: 캐시는 조기 Exit 보다 <b>먼저</b> 저장한다. 여백은 지정 여부와 무관하게
    해석된 밀도를 따라야 하고, Exit 뒤에 두면 영영 cdDefault 로 남는다. }
  FResolvedDensity := LDensity;
  FDensityExplicit := LExplicit;

  { 아무도 지정하지 않았고(LExplicit=False), 전역값 적용도 허용되지 않았고(AAllowGlobal=False),
    지금까지 한 번도 적용한 적이 없으면(FDensityApplied=False) 크기를 건드리지 않는다 —
    .dfm 에 저장된 높이를 지키기 위해서다.
    주의: 한 번이라도 적용했다면(FDensityApplied=True) 지정이 사라져도 되돌려야 한다. 안 그러면
    높이는 compact 인데 여백만 해석된 밀도로 돌아가 어긋난 채 남는다(F2). }
  if not LExplicit and not AAllowGlobal and not FDensityApplied then
  begin
    Exit;
  end;

  { 주의: ApplyDensity 보다 먼저 갱신한다. 되돌리는 호출(LExplicit=False, AAllowGlobal=False)에서는
    False 가 되어, 그다음부터는 다시 건드리지 않는다(무회귀 규칙으로 복귀). }
  FDensityApplied := LExplicit or AAllowGlobal;
  ApplyDensity(LDensity);
end;

{$ENDREGION}

{$REGION 'TGraphicControl'}

procedure TGraphicControl.DoContextPopup(AMousePos: TPoint; var AHandled: Boolean);
begin
  inherited DoContextPopup(AMousePos, AHandled);

  if FreedInEvent then
  begin
    Exit;
  end;

  { 델파이처럼 PopupMenu 에 건 메뉴를 띄운다. }
  if not AHandled and not (csDesigning in ComponentState) then
  begin
    AHandled := PopupContextMenu(Self, PopupMenu, AMousePos);
  end;
end;

function TGraphicControl.IsSCFontStored: Boolean;
begin
  Result := KeepsOwnFont or (not FontIsTaken and FontNeedsStoring(Font, ParentFont));
end;


procedure TGraphicControl.ChangeScale(M, D: Integer; isDpiChange: Boolean);
begin
  inherited;

  { 주의: 앱 줌은 CurrentPPI 를 바꾸지 않으므로 여기서 누적한다(ZoomFactor 주석 참조). }
  if not isDpiChange and (D > 0) then
  begin
    FZoomFactor := FZoomFactor * M / D;
  end;

  MetricsChanged;
end;

procedure TGraphicControl.FontApplied;
begin
  inherited;

  MetricsChanged;
end;

procedure TGraphicControl.MetricsChanged;
begin
  Invalidate;
end;

procedure TGraphicControl.PrepareCanvasFont;
begin
  if FD2DCanvas = nil then
  begin
    Exit;
  end;

  FD2DCanvas.PPI := CurrentPPI;

  { 줌은 치수에만 준다 — 글꼴은 Font.Size 가 이미 커져 있어 또 곱하면 두 배가 된다. }
  FD2DCanvas.Zoom := FZoomFactor;
  { 스타일시트의 글꼴을 캔버스에 건다 — 이후 모든 SetFont 가 그것을 앞세운다 }
  var LStyle := ResolvedStyle(ssNormal);
  var LBold := -1;
  var LItalic := -1;
  if LStyle.FontStyleSet then
  begin
    LBold := Ord(fsBold in LStyle.FontStyle);
    LItalic := Ord(fsItalic in LStyle.FontStyle);
  end;
  { :root 의 글꼴 — 스타일이 정하지 않았고 컨트롤도 글꼴을 직접 건드리지 않았을 때만 }
  var LFamily := LStyle.FontName;
  var LSize := LStyle.FontSize;
  if (LFamily = '') and (SheetRootFontName <> '') and SameText(Font.Name, SLang('system.font')) then
    LFamily := SheetRootFontName;
  if (LSize < 0) and (SheetRootFontSize > 0) and (Font.Size = 9) then
    LSize := SheetRootFontSize;
  FD2DCanvas.SetStyleFont(LFamily, LSize, LBold, LItalic);
  FD2DCanvas.SetFont(Font.Name, Font.Size);
end;

function TGraphicControl.ControlPPI: Integer;
begin
  Result := Round(CurrentPPI * FZoomFactor);
end;

function TGraphicControl.Sc(AValue: Integer): Integer;
begin
  { DPI 와 앱 줌을 함께 반영한다 — ZoomFactor 주석 참조. }
  Result := Round(AValue * CurrentPPI / 96 * FZoomFactor);
end;

function TGraphicControl.Sc(AValue: Single): Single;
begin
  Result := AValue * CurrentPPI / 96 * FZoomFactor;
end;

constructor TGraphicControl.Create(AOwner: TComponent);
begin
  inherited;

  FZoomFactor := 1;

  ControlStyle := ControlStyle + [csOpaque];
  { 주의: <b>글꼴의 기준 DPI 를 <c>FCurrentPPI</c> 와 맞춘다 — 안 맞추면 두 번 스케일된다.</b>
    <c>TFont.Create</c> 는 <c>FPixelsPerInch := ScreenLogPixels</c>(시스템 DPI)로 태어나는데
    <c>TControl</c> 의 <c>FCurrentPPI</c> 는 <b>96</b> 으로 태어난다. 200% 화면에서
    <c>Size := 9</c> 는 그래서 <c>Height = -24</c> (이미 확대된 값)가 되는데, 이 컨트롤을
    <c>Parent</c> 에 붙이는 순간 VCL <c>TControl.SetParent</c> 가 <c>ScaleForPPI(192)</c> 를
    불러 <c>ChangeScale(192, 96)</c> 로 <b>한 번 더</b> 곱한다 — <c>Height = -48</c>,
    <c>Size = 18</c>. SC 컨트롤은 <c>D2D.SetFont(Font.Name, Font.Size)</c> 로 <b>pt</b> 를
    넘겨 그리므로 그대로 <b>글자만 두 배</b>가 된다.
    주의: <c>.dfm</c> 으로 스트리밍된 컨트롤은 <c>csLoading</c> 이라 <c>ScalingFlags</c> 를 쓰고,
      <c>Font</c> 가 <c>.dfm</c> 에 없으면 <c>sfFont</c> 가 빠져 <b>우연히</b> 맞는다 —
      그래서 <b>코드로 만든 컨트롤에서만</b> 드러난다.
    주의: <b><c>Size</c> 보다 먼저</b> 세워야 한다 — <c>Size</c> 세터가 이 값으로 <c>Height</c> 를 낸다. }
  Font.PixelsPerInch := 96;
  GiveFont(SLang('system.font'), 9);
  FUseTheme := True;
  FStyleCache := TDictionary<TControlStyleState, TResolvedStyle>.Create;
  RegisterThemeObserver(Self);
end;

destructor TGraphicControl.Destroy;
begin
  UnregisterThemeObserver(Self);
  FreeAndNil(FD2DCanvas);
  FStyleCache.Free;

  inherited;
end;

procedure TGraphicControl.ApplyLanguage;
begin
  { 서브클래스에서 오버라이드 }
end;

procedure TGraphicControl.ApplyTheme;
begin
  ThemeChanged;
end;

function TGraphicControl.UIAAutomationId: string;
begin
  Result := FAutomationId;
end;

function TGraphicControl.CachedResolvedStyle(AState: TControlStyleState): TResolvedStyle;
begin
  // 디자인 시점이면 전역 디자인 스타일시트를 1회 로드(디자이너 WYSIWYG).
  // 런타임에는 호출되지 않아 회귀가 없다.
  if csDesigning in ComponentState then
  begin
    TStyleManager.Instance.EnsureDesignLoaded;
  end;

  // 부모 폼이 IStyleScope 면 폼-로컬 시트를 전역 위에 캐스케이드(폼 우선)
  var LScope := OwningStyleForm(Self);
  var LScopeSheet: TStyleSheet := nil;
  var LScopeGen := 0;

  if LScope <> nil then
  begin
    LScopeSheet := LScope.ScopeStyleSheet;
    LScopeGen := LScope.ScopeStyleGen;
  end;

  var LThemeGen := ThemeGeneration;
  var LSheetGen := TStyleManager.Instance.SheetGeneration;

  // 무효화 판정 — TCustomControl.CachedResolvedStyle 과 동일한 스탬프 비교(그쪽 주석 참조).
  if (FStyleCacheThemeGen <> LThemeGen) or (FStyleCacheSheetGen <> LSheetGen) or
     (FStyleCacheScopeSheet <> LScopeSheet) or (FStyleCacheScopeGen <> LScopeGen) or
     (FStyleCacheStyleClass <> FStyleClass) or (FStyleCacheCssGen <> AuthoredStyleGeneration) then
  begin
    FStyleCache.Clear;
    FStyleCacheThemeGen := LThemeGen;
    FStyleCacheSheetGen := LSheetGen;
    FStyleCacheScopeSheet := LScopeSheet;
    FStyleCacheScopeGen := LScopeGen;
    FStyleCacheStyleClass := FStyleClass;
    FStyleCacheCssGen := AuthoredStyleGeneration;
  end;

  if FStyleCache.TryGetValue(AState, Result) then
  begin
    NoThemeInto(Result);
    Exit;
  end;

  if LScope <> nil then
  begin
    Result := TStyleManager.Instance.Resolve(ClassType, FStyleClass, AState, LScopeSheet, LScopeGen);
  end
  else
  begin
    Result := TStyleManager.Instance.Resolve(ClassType, FStyleClass, AState);
  end;
  { what the application's CSS says of this control (#name, its form's sheet, its own Style) goes over the theme }
  OverlayAuthoredStyle(Self, '', AState, Result);

  FStyleCache.Add(AState, Result);
  NoThemeInto(Result);
end;

procedure TGraphicControl.NoThemeInto(var AStyle: TResolvedStyle);
begin
  if FUseTheme then
  begin
    Exit;
  end;

  var LColor := PlainColor;
  var LColorChosen := not ParentColor and (LColor <> clNone) and (LColor <> clDefault) and (LColor <> clWindow) and
    (LColor <> clBtnFace);
  var LText := Font.Color;
  var LFontChosen := not ParentFont and (LText <> clNone) and (LText <> clDefault) and (LText <> clWindowText) and
    (LText <> Theme('text'));
  ApplyNoTheme(AStyle, LColorChosen, LFontChosen, False, LColor, LText);
end;

procedure TGraphicControl.SetUseTheme(const AValue: Boolean);
begin
  if FUseTheme = AValue then
  begin
    Exit;
  end;

  FUseTheme := AValue;
  Invalidate;
end;

function TGraphicControl.ResolvedStyle(AState: TControlStyleState): TResolvedStyle;
begin
  Result := CachedResolvedStyle(AState);
end;

procedure TGraphicControl.StyleApplyFont(const AStyle: TResolvedStyle);
begin
  if (AStyle.FontName = '') and (AStyle.FontSize < 0) and (not AStyle.FontStyleSet) then
  begin
    Exit;
  end;

  var LFontStyle := Font.Style;

  if AStyle.FontStyleSet then
  begin
    LFontStyle := AStyle.FontStyle;
  end;

  D2D.SetFont(
    PickStr(AStyle.FontName, Font.Name),
    PickInt(AStyle.FontSize, Font.Size),
    fsBold in LFontStyle,
    fsItalic in LFontStyle);
end;

procedure TGraphicControl.StyleDrawBorder(const ARect: TRect; const AStyle: TResolvedStyle; ADefColor: TColor; ADefWidth: Single; ADefRadius: Integer; ABorderStyle: TBorderLineStyle);
begin
  var LColor: TColor;

  if not ResolveStyleColor(AStyle.BorderColor, ADefColor, LColor) then
  begin
    Exit;
  end;

  var LWidth := PickFloat(AStyle.BorderWidth, ADefWidth);
  var LRadius := PickInt(AStyle.Radius, ADefRadius);

  { 기본 실선은 기존 경로를 그대로 태워 픽셀 동일성을 보장한다(회귀 방지). }
  if ABorderStyle = blsSolid then
  begin
    if LRadius > 0 then
    begin
      D2D.DrawRoundRectOutline(ARect, LRadius, LColor, 1.0, LWidth);
    end
    else
    begin
      D2D.DrawRect(ARect, LColor, 1.0, LWidth);
    end;

    Exit;
  end;

  { TCustomWinControl 은 포커스를 가질 수 없으므로 AFocused=False. }
  RenderBorderStyle(D2D, ARect, ABorderStyle, LColor, LWidth, LRadius, CurrentPPI, False);
end;

function TGraphicControl.PaintedBgColor: TColor;
begin
  Result := PlainColor;
end;

function TGraphicControl.ParentBgColor: TColor;
begin
  Result := clNone;

  if Parent <> nil then
  begin
    { 주의: 부모가 SC 컨트롤이면 <b>실제로 칠하는 색</b>을 묻는다. Color 프로퍼티만 읽으면,
      Color 를 놔둔 채 테마색을 칠하는 컨테이너(TScrollBox 등) 위에서 모서리가 어긋난다. }
    { 부모는 항상 windowed 컨트롤이므로 TCustomControl 로 본다(그래픽 컨트롤은 부모가 못 된다). }
    if Parent is TCustomControl then
    begin
      Result := TCustomControl(Parent).PaintedBgColorFor(Self);
    end
    else
    begin
      Result := Parent.ColorForChildren;
    end;
  end;

  if Result = clNone then
  begin
    Result := Theme('bg');
  end;
end;

procedure TGraphicControl.StyleFillBox(const ARect: TRect; const AStyle: TResolvedStyle; ADefBg: TColor; ADefRadius: Integer);
begin
  var LBg: TColor;

  if not ResolveStyleColor(AStyle.Bg, ADefBg, LBg) then
  begin
    Exit;   // 투명 → 미채움
  end;

  var LRadius := PickInt(AStyle.Radius, ADefRadius);

  if LRadius > 0 then
  begin
    { 코너 삼각형을 부모색으로 메움 — 흰 점 아티팩트 방지 }
    D2D.FillRect(ARect, ParentBgColor);
    D2D.FillRoundRect(ARect, LRadius, LBg);
  end
  else
  begin
    D2D.FillRect(ARect, LBg);
  end;
end;

function TGraphicControl.StyleTextColor(const AStyle: TResolvedStyle; ADefColor: TColor; out ADraw: Boolean): TColor;
begin
  ADraw := ResolveStyleColor(AStyle.Fg, ADefColor, Result);
end;

function TGraphicControl.FocusWithoutTabStop: Boolean;
begin
  Result := False;
end;

procedure TGraphicControl.SetStyleClass(const AValue: string);
begin
  if FStyleClass <> AValue then
  begin
    FStyleClass := AValue;
    StyleTextChanged;
    Invalidate;
  end;
end;

function TGraphicControl.BeginD2DPaint: Boolean;
begin
  Result := False;

  if csDestroying in ComponentState then
    Exit;

  if (ClientWidth <= 0) or (ClientHeight <= 0) then
    Exit;

  { 창 없는 플랫폼: 폼이 연 프레임(PaintTarget)에 얹혀 그린다 — TCustomControl.BeginD2DPaint 참조. }
  var LTarget := PaintTarget;
  if LTarget = nil then
    Exit;
  if FD2DCanvas = nil then
    FD2DCanvas := TD2DCanvas.Create;
  var LBase: TD2D1Matrix3x2F;
  LTarget.GetTransform(LBase);
  FD2DCanvas.AttachSharedFrame(LTarget, LBase);
  PrepareCanvasFont;
  Result := FD2DCanvas.BeginDraw;
  Exit;

  { Parent handle이 유효할 때만 Canvas.Handle이 안전 }
  if (Parent = nil) or not Parent.HandleAllocated then
    Exit;

  if FD2DCanvas = nil then
    FD2DCanvas := TD2DCanvas.Create;

  { 배율 + 글꼴 — 재는 경로와 같은 준비를 쓴다(PrepareCanvasFont 주석 참조). }
  PrepareCanvasFont;

end;

procedure TGraphicControl.DoPaint;
begin
  { 서브클래스에서 오버라이드 }
end;

function TGraphicControl.SetDisplayText(const AValue: string): Boolean;
begin
  { 글자를 받는 컨트롤만 재정의한다 — 여기서는 받지 않았다고 알린다. }
  Result := False;
end;

function TGraphicControl.MeasureTextWidth(const AText: string): Integer;
begin
  if AText = '' then
    Exit(0);

  if csDestroying in ComponentState then
    Exit(0);

  { 주의: 재려고 캔버스를 만들지 않는다 — 하나에 70ms 다(TCustomControl.MeasureTextWidth 의 설명). }
  if FD2DCanvas <> nil then
  begin
    { 주의: 그리기와 <b>같은</b> 준비 — 배율을 빠뜨리면 잰 폭보다 그린 글자가 넓어진다. }
    PrepareCanvasFont;

    Exit(FD2DCanvas.TextWidth(AText));
  end;

  var LMeasure := MeasureBegin(CurrentPPI);
  try
    LMeasure.SetFont(Font.Name, Font.Size);

    Result := LMeasure.TextWidth(AText);
  finally
    MeasureEnd;
  end;
end;

procedure TGraphicControl.ParentInvalidated;
begin
  Invalidate;
end;

procedure TGraphicControl.DoPaintD2D(ACanvas: TD2DCanvas);
begin
  { 재정의한 컨트롤만 그린다 — 베이스는 그릴 것이 없다. }
end;

procedure TGraphicControl.Paint;
begin
  { 주의: DoPaintD2D 를 재정의하지 않은 컨트롤은 DoPaint(스스로 열고 닫는 약속)로 간다. }
  var LHook: TD2DPaintHook := DoPaintD2D;

  if RealCodeAddress(TMethod(LHook).Code) = RealCodeAddress(@TGraphicControl.DoPaintD2D) then
  begin
    DoPaint;

    Exit;
  end;

  if not BeginD2DPaint then
  begin
    Exit;
  end;

  { 주의: BeginD2DPaint 로 연 프레임은 반드시 EndDraw 로 닫는다 — 안 닫으면 아무것도 화면에 나오지 않는다. }
  try
    DoPaintD2D(D2D);
  finally
    D2D.EndDraw;
  end;
end;

procedure TGraphicControl.ThemeChanged;
begin
  Invalidate;
end;

procedure TGraphicControl.SetTransparent(const AValue: Boolean);
begin
  if FTransparent = AValue then
  begin
    Exit;
  end;

  FTransparent := AValue;
  if AValue then
    ControlStyle := ControlStyle - [csOpaque]
  else
    ControlStyle := ControlStyle + [csOpaque];

  Invalidate;
end;

{$ENDREGION}

{$REGION 'TBorder'}
constructor TBorder.Create(AOwner: TPersistent);
begin
  inherited Create(AOwner);
  { 현재값과 기본값(FDef*)을 함께 초기화 — stored 판정은 F <> FDef 비교 }
  FColor := clNone;
  FDefColor := clNone;
  FCornerRadius := 0;
  FDefCornerRadius := 0;
  FShape := bscRectangle;
  FDefShape := bscRectangle;
  FStyle := blsSolid;
  FDefStyle := blsSolid;
  FVisible := False;
  FDefVisible := False;
  FWidth := 1;
  FDefWidth := 1;
end;

procedure TBorder.Changed;
begin
  if Assigned(FOnChange) then
  begin
    FOnChange(Self);
  end;
end;

procedure TBorder.Assign(ASource: TPersistent);
begin
  if ASource is TBorder then
  begin
    { FDef* 는 복사하지 않는다 — 소유 컨트롤별 기본값(stored 판정 기준)을 유지 }
    var LSrc := TBorder(ASource);
    FColor := LSrc.FColor;
    FCornerRadius := LSrc.FCornerRadius;
    FShape := LSrc.FShape;
    FStyle := LSrc.FStyle;
    FVisible := LSrc.FVisible;
    FWidth := LSrc.FWidth;
    Changed;
  end
  else
  begin
    inherited Assign(ASource);
  end;
end;

procedure TBorder.InitDefaults(AVisible: Boolean; AShape: TBorderShape; AColor: TColor; ACornerRadius: Integer);
begin
  { 소유 컨트롤 생성자 전용 — 현재값과 기본값을 함께 설정해 dfm stored 판정 기준을 맞춘다.
    OnChange 는 발화하지 않는다(생성 중 Realign/Invalidate 불필요). Width/LineStyle 은 유지. }
  FVisible := AVisible;
  FDefVisible := AVisible;
  FShape := AShape;
  FDefShape := AShape;
  FColor := AColor;
  FDefColor := AColor;
  FCornerRadius := ACornerRadius;
  FDefCornerRadius := ACornerRadius;
end;

function TBorder.IsColorStored: Boolean;
begin
  Result := FColor <> FDefColor;
end;

function TBorder.IsCornerRadiusStored: Boolean;
begin
  Result := FCornerRadius <> FDefCornerRadius;
end;

function TBorder.IsShapeStored: Boolean;
begin
  Result := FShape <> FDefShape;
end;

function TBorder.IsStyleStored: Boolean;
begin
  Result := FStyle <> FDefStyle;
end;

function TBorder.IsVisibleStored: Boolean;
begin
  Result := FVisible <> FDefVisible;
end;

function TBorder.IsWidthStored: Boolean;
begin
  Result := FWidth <> FDefWidth;
end;

procedure TBorder.SetColor(const AValue: TColor);
begin
  if FColor <> AValue then
  begin
    FColor := AValue;
    Changed;
  end;
end;

procedure TBorder.SetCornerRadius(const AValue: Integer);
begin
  var LVal := AValue;
  if LVal < 0 then
  begin
    LVal := 0;
  end;

  if FCornerRadius <> LVal then
  begin
    FCornerRadius := LVal;
    Changed;
  end;
end;

procedure TBorder.SetShape(const AValue: TBorderShape);
begin
  if FShape <> AValue then
  begin
    FShape := AValue;
    Changed;
  end;
end;

procedure TBorder.SetStyle(const AValue: TBorderLineStyle);
begin
  if FStyle <> AValue then
  begin
    FStyle := AValue;
    Changed;
  end;
end;

procedure TBorder.SetVisible(const AValue: Boolean);
begin
  if FVisible <> AValue then
  begin
    FVisible := AValue;
    Changed;
  end;
end;

procedure TBorder.SetWidth(const AValue: Integer);
begin
  var LVal := AValue;
  if LVal < 0 then
  begin
    LVal := 0;
  end;

  if FWidth <> LVal then
  begin
    FWidth := LVal;
    Changed;
  end;
end;
{$ENDREGION}

{$REGION 'TBorderedControl'}
constructor TBorderedControl.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  FBorder := TBorder.Create(Self);
  FBorder.OnChange := BorderChanged;
end;

destructor TBorderedControl.Destroy;
begin
  inherited;

  { inherited 소멸 중(자식 파괴 → AdjustClientRect/BorderThickness 호출 가능)에도
    FBorder 가 살아 있도록 inherited 이후에 해제한다 }
  FreeAndNil(FBorder);
end;

procedure TBorderedControl.SetBorder(const AValue: TBorder);
begin
  FBorder.Assign(AValue);
end;

procedure TBorderedControl.BorderChanged(ASender: TObject);
begin
  { 두께/표시 변경이 AdjustClientRect 에 반영되도록 자식 재배치 후 다시 그림 }
  Realign;

  { 모양·반지름이 바뀌면 창 영역도 따라가야 한다 }
  UpdateRoundRegion;
  UpdateChildRegions;
  Invalidate;
end;

function TBorderedControl.BorderThickness: Integer;
begin
  Result := 0;

  { 소멸 경로에서 FBorder 해제 후 호출될 수 있으므로 가드 }
  if not Assigned(FBorder) then
  begin
    Exit;
  end;

  if FBorder.Visible then
  begin
    Result := MulDiv(FBorder.Width, CurrentPPI, 96);
  end;
end;

procedure TBorderedControl.AdjustClientRect(var Rect: TRect);
begin
  inherited AdjustClientRect(Rect);

  var LT := BorderThickness;
  if LT > 0 then
  begin
    InflateRect(Rect, -LT, -LT);
  end;

  { 둥근 모서리는 여기서 손대지 않는다 — 자식은 제자리에 두고 UpdateRoundRegion 이
    창 영역으로 잘라낸다. 반지름만큼 물리면 네 변에 배경 띠가 생긴다. }
end;

procedure TBorderedControl.CreateWnd;
begin
  inherited;
  UpdateRoundRegion;

  { 주의: 자식 영역도 <b>여기서</b> 다시 건다. 자식 정렬(AlignControls)은 부모 핸들이 생기기
    전에 끝나 있어서, 거기서만 걸면 HandleAllocated 가드에 걸려 조용히 통과한다 —
    클리핑이 한 번도 적용되지 않아 모서리가 계속 자식 밑에 깔려 있었다. }
  UpdateChildRegions;
end;

procedure TBorderedControl.Resize;
begin
  inherited;
  UpdateRoundRegion;
  UpdateChildRegions;
end;

procedure TBorderedControl.AlignControls(AControl: TControl; var Rect: TRect);
begin
  inherited;

  { 자식이 재배치된 뒤라야 자를 위치를 안다 }
  UpdateChildRegions;
end;

procedure TBorderedControl.UpdateChildRegions;
begin
  if not HandleAllocated then
  begin
    Exit;
  end;

  var LRounded := Assigned(FBorder) and FBorder.Visible and (FBorder.Shape = bscRounded)
    and (FBorder.CornerRadius > 0);

  if not LRounded then
  begin
    { 주의: 우리가 걸었던 자식만 해제한다 — 그 외 자식의 자체 영역은 건드리지 않는다 }
    for var LWnd in FChildRgnHandles do
    begin
      if Winapi.Windows.IsWindow(LWnd) then
      begin
        Winapi.Windows.SetWindowRgn(LWnd, 0, True);
      end;
    end;

    FChildRgnHandles := nil;
    Exit;
  end;

  var LW := BorderThickness;
  var LRadius := Max(0, MulDiv(FBorder.CornerRadius, CurrentPPI, 96) - LW);

  var LApplied: TArray<HWND> := nil;
  for var I := 0 to ControlCount - 1 do
  begin
    if not (Controls[I] is TWinControl) then
    begin
      Continue;
    end;

    var LChild := TWinControl(Controls[I]);

    { 보이지 않는 자식은 건너뛴다. 보이는데 아직 핸들이 없으면 Handle 접근으로 만든다 —
      부모 핸들이 이미 있으므로 안전하고, 이때 걸지 않으면 다음 재배치까지 클리핑이 빈다. }
    if not LChild.Visible then
    begin
      Continue;
    end;

    { 부모의 안쪽 라운드를 자식 좌표계로 옮겨 자른다. +1 은 우/하 경계가 배타적이기 때문 }
    var LRgn := Winapi.Windows.CreateRoundRectRgn(
      LW - LChild.Left,
      LW - LChild.Top,
      Width - LW - LChild.Left + 1,
      Height - LW - LChild.Top + 1,
      LRadius * 2,
      LRadius * 2);

    { 영역 소유권은 OS 로 넘어간다 — DeleteObject 금지 }
    Winapi.Windows.SetWindowRgn(LChild.Handle, LRgn, True);

    LApplied := LApplied + [LChild.Handle];
  end;

  FChildRgnHandles := LApplied;
end;

function TBorderedControl.UseRoundRegion: Boolean;
begin
  Result := True;
end;

procedure TBorderedControl.UpdateRoundRegion;
begin
  if not HandleAllocated then
  begin
    Exit;
  end;

  var LRounded := Assigned(FBorder) and FBorder.Visible and (FBorder.Shape = bscRounded)
    and (FBorder.CornerRadius > 0) and UseRoundRegion;

  if not LRounded then
  begin
    { 주의: 우리가 건 영역만 해제한다. 무조건 지우면 자기 영역을 따로 설정하는 하위
      (Vcl.PageControl 등)의 모양을 말없이 망가뜨린다. }
    if FRoundRgnApplied then
    begin
      FRoundRgnApplied := False;
      Winapi.Windows.SetWindowRgn(Handle, 0, True);
    end;

    Exit;
  end;

  var LRadius := MulDiv(FBorder.CornerRadius, CurrentPPI, 96);

  { +1 은 CreateRoundRectRgn 이 우/하 경계를 배타적으로 보기 때문 }
  var LRgn := Winapi.Windows.CreateRoundRectRgn(0, 0, Width + 1, Height + 1,
    LRadius * 2, LRadius * 2);

  { 영역 소유권은 OS 로 넘어간다 — DeleteObject 금지 }
  Winapi.Windows.SetWindowRgn(Handle, LRgn, True);
  FRoundRgnApplied := True;
end;

procedure TBorderedControl.DrawBorder(AState: TControlStyleState);
begin
  { 소멸 경로에서 FBorder 해제 후 호출될 수 있으므로 가드 }
  if not Assigned(FBorder) then
  begin
    Exit;
  end;

  if not FBorder.Visible then
  begin
    Exit;
  end;

  { 색: Border.Color 우선, clNone 이면 테마. 스타일시트가 다시 override(StyleDrawBorder 내부). }
  var LDef := FBorder.Color;
  if LDef = clNone then
  begin
    LDef := Theme('border');
  end;

  var LRadius := 0;
  if FBorder.Shape = bscRounded then
  begin
    LRadius := MulDiv(FBorder.CornerRadius, CurrentPPI, 96);
  end;

  { 스트로크는 경계 중심에 그려지므로 두께 절반만큼 인셋 — 바깥 절반 클리핑 방지 }
  var LW := MulDiv(FBorder.Width, CurrentPPI, 96);
  var LHalf := Round(LW / 2);
  var LRect := ClientRect;
  InflateRect(LRect, -LHalf, -LHalf);

  StyleDrawBorder(LRect, ResolvedStyle(AState), LDef, LW, LRadius, FBorder.Style);
end;

function TBorderedControl.GetBorderStyle: TBorderStyle;
begin
  Result := if FBorder.Visible then bsSingle else bsNone;
end;

procedure TBorderedControl.SetBorderStyle(AValue: TBorderStyle);
begin
  FBorder.Visible := AValue = bsSingle;
end;

procedure TBorderedControl.SetBorderEdges(const AValue: TBorderEdges);
begin
  if FBorderEdges = AValue then
  begin
    Exit;
  end;

  FBorderEdges := AValue;
  Invalidate;
end;

procedure TBorderedControl.DrawBorderEdgeLines(const AColor: TColor; AWidth: Single);
begin
  if FBorderEdges = [] then
  begin
    Exit;
  end;

  if not Assigned(D2D) then
  begin
    Exit;
  end;

  { 주의: 둥근 모서리면 <b>곡선 구간을 비켜서</b> 그린다.
    가장자리 선은 곧은 직선이라 모서리까지 밀고 나가면, 안으로 휘어 들어간 외곽선
    바깥으로 토막이 삐져나온다 — 외곽선과 무관한 <b>막대 하나</b>가 붙어 보인다.
    반지름만큼 물러나면 직선 구간에만 겹쳐 외곽선과 하나로 이어진다. }
  var LR := 0;
  if Assigned(FBorder) and (FBorder.Shape = bscRounded) then
  begin
    LR := MulDiv(FBorder.CornerRadius, CurrentPPI, 96);
  end;

  if beTop in FBorderEdges then
  begin
    D2D.DrawHLine(LR, ClientWidth - LR, 0, AColor, 1.0, AWidth);
  end;

  if beBottom in FBorderEdges then
  begin
    D2D.DrawHLine(LR, ClientWidth - LR, ClientHeight - 1, AColor, 1.0, AWidth);
  end;

  if beLeft in FBorderEdges then
  begin
    D2D.DrawVLine(0, LR, ClientHeight - LR, AColor, 1.0, AWidth);
  end;

  if beRight in FBorderEdges then
  begin
    D2D.DrawVLine(ClientWidth - 1, LR, ClientHeight - LR, AColor, 1.0, AWidth);
  end;
end;

procedure TBorderedControl.DrawBorderEdges;
begin
  if (FBorderEdges = []) or (not Assigned(FBorder)) then
  begin
    Exit;
  end;

  var LColor := FBorder.Color;
  if LColor = clNone then
  begin
    LColor := Theme('border');
  end;

  DrawBorderEdgeLines(LColor, MulDiv(FBorder.Width, CurrentPPI, 96));
end;

function TBorderedControl.HasVisibleBorder: Boolean;
begin
  if FBorderEdges <> [] then
  begin
    Exit(True);
  end;

  Result := Assigned(FBorder) and FBorder.Visible and (FBorder.Style <> blsNone);
end;

procedure TBorderedControl.DrawFocusBorder(const ARect: TRect; AColor: TColor; AAlpha: Single);
begin
  { 주의: 테두리가 없는 컨트롤에는 그리지 않는다 — 선언부의 설명 참조. }
  if not HasVisibleBorder then
  begin
    Exit;
  end;

  if not Assigned(D2D) then
  begin
    Exit;
  end;

  D2D.DrawFocusRect(ARect, AColor, AAlpha);
end;
{$ENDREGION}

{$REGION 'TBorderedGraphicControl'}
constructor TBorderedGraphicControl.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  FBorder := TBorder.Create(Self);
  FBorder.OnChange := BorderChanged;
end;

destructor TBorderedGraphicControl.Destroy;
begin
  inherited;

  { inherited 소멸 중 FBorder 접근 가능성에 대비해 inherited 이후에 해제한다 }
  FreeAndNil(FBorder);
end;

procedure TBorderedGraphicControl.SetBorder(const AValue: TBorder);
begin
  FBorder.Assign(AValue);
end;

procedure TBorderedGraphicControl.BorderChanged(ASender: TObject);
begin
  Invalidate;
end;

procedure TBorderedGraphicControl.DrawBorder(AState: TControlStyleState);
begin
  { 소멸 경로에서 FBorder 해제 후 호출될 수 있으므로 가드 }
  if not Assigned(FBorder) then
  begin
    Exit;
  end;

  if not FBorder.Visible then
  begin
    Exit;
  end;

  var LDef := FBorder.Color;
  if LDef = clNone then
  begin
    LDef := Theme('border');
  end;

  var LRadius := 0;
  if FBorder.Shape = bscRounded then
  begin
    LRadius := MulDiv(FBorder.CornerRadius, CurrentPPI, 96);
  end;

  { 스트로크는 경계 중심에 그려지므로 두께 절반만큼 인셋 — 바깥 절반 클리핑 방지 }
  var LW := MulDiv(FBorder.Width, CurrentPPI, 96);
  var LHalf := Round(LW / 2);
  var LRect := ClientRect;
  InflateRect(LRect, -LHalf, -LHalf);

  StyleDrawBorder(LRect, ResolvedStyle(AState), LDef, LW, LRadius, FBorder.Style);
end;
{$ENDREGION}

var
  ControlsResStrings: array[0..4] of TResStringItem;

initialization
  ControlsResStrings[0].Res := @SBaseDesign_Front; ControlsResStrings[0].Name := 'SBaseDesign_Front';
  ControlsResStrings[1].Res := @SBaseDesign_Back; ControlsResStrings[1].Name := 'SBaseDesign_Back';
  ControlsResStrings[2].Res := @SBaseDesign_Delete; ControlsResStrings[2].Name := 'SBaseDesign_Delete';
  ControlsResStrings[3].Res := @SBaseDesign_Edit; ControlsResStrings[3].Name := 'SBaseDesign_Edit';
  ControlsResStrings[4].Res := @SBaseDisplayTextNotAcceptedFormat; ControlsResStrings[4].Name := 'SBaseDisplayTextNotAcceptedFormat';
  RegisterLangStrings('Vcl.Controls', ControlsResStrings);
  { 컨트롤들의 문구 — 언어 파일이 없는 앱에서도 나오게 코드에 든다 }
  RegisterLangText('ko', ControlsLangKorean);
  RegisterLangText('en', ControlsLangEnglish);
  { 주의: Vcl.AnimEngine(core, FBCore)은 vcl370 을 non-delay 로 끌고 들어오지 않으려고 TControl 을
    직접 참조하지 않는다 — 프레임 끝 무효화는 GAnimInvalidateProc 훅을 통해서만 일어난다.
    이 유닛(Vcl.Controls)이 그 기본 구현을 등록한다. 등록 위치로 Vcl.Controls 를 고른 근거:
    Vcl.Animate·Vcl.Animation·Vcl.Bar.Popup·Vcl.Labels·Vcl.NavView·Vcl.RangeControls·Vcl.ScrollText 는
    전부 FBControls.dpk 안에서 Vcl.Controls 와 함께 패키지화되며(런타임 패키지는 로드 시 자신이
    포함한 모든 유닛의 initialization 을 링크 순서대로 실행한다), Vcl.Direct2D 는 오히려
    Vcl.Controls 가 uses 하는 쪽이라 Vcl.Controls 보다 먼저 링크된다. 즉 "SC 컨트롤을 쓰면" FBControls
    가 로드되고, 이 초기화 절이 앱의 첫 애니메이션보다 항상 먼저 돈다. }
  GAnimInvalidateProc :=
    procedure(const AComponent: TComponent)
    begin
      if AComponent is TControl then
      begin
        TControl(AComponent).Invalidate;
      end;
    end;

  { 주의: 같은 이유의 두 번째 훅 — Vcl.UIAProvider(FBUIA)는 Vcl.HtmlText 를 알지 않는다.
    FBUIA 가 FBControls 아래에 있어야 멀티미디어·시리얼처럼 컨트롤 라이브러리를 쓰지
    않는 패키지도 UIA 를 얹을 수 있기 때문이다. 태그 제거기는 여기서 꽂는다 —
    위 GAnimInvalidateProc 와 같은 근거로 Vcl.Controls 가 등록 위치다. }
  UIASetPlainTextFunc(HtmlTextToPlain);

  { TObjectJson.Apply 가 컨트롤의 속성 여러 개를 바꾸는 동안 다시 그리기를 한 번으로 묶는다. }
  TObjectJson.RegisterUpdateScope(TCustomControl, JsonUpdateBegin, JsonUpdateEnd);

finalization
  { 주의: 이 패키지의 코드 주소를 rtl 의 등록 표에 남긴 채 내려가지 않는다. }
  TObjectJson.Unregister(TCustomControl);
  { 주의: 훅을 건 채로 끝나지 않게 한다 — 남기면 이미 사라진 객체의 메서드가
    Application.OnMessage 에 걸린 채로 남는다. }
  FreeAndNil(GWheelDelivery);
  UnregisterLangStrings(ControlsResStrings);

end.
