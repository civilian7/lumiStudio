/// <summary>
///   Content panel control. A two-region header/body container with title + HTML description + content area
///   (+ optional collapse).
/// </summary>
/// <remarks>
/// The body is an independent container (TContainerSection) that can host child controls.
/// Header: shows Title, Description (HTML) and IconName automatically (rendering is a later task).
/// Based on TCustomContainer: standardizes CornerRadius/ShowBorder/BorderColor, ChangeScale DPI support.
/// This unit provides only the skeleton (types, section structure, properties): rendering and collapse interaction
/// are later tasks.
/// </remarks>
unit Vcl.ContentPanel;

interface

{$REGION 'uses'}
uses
  System.UITypes,
  System.SysUtils,
  System.Classes,
  System.Types,
  Winapi.Windows,
  Winapi.Messages,
  Vcl.WinControls,
  Vcl.PropertyTypes,
  Vcl.AnimTypes,
  Vcl.Animate,
  Vcl.Container,
  Vcl.Glyphs,       { TExpandGlyphKind: kind of glyph of the collapse button }
  Vcl.Direct2D,
  Vcl.Themes,
  Vcl.UIAProvider,
  Vcl.Color;
{$ENDREGION}

type
  /// <summary>
  ///   One icon button at the right of the header. The close button and user buttons stand in the same row.
  /// </summary>
  /// <remarks>
  ///   Warning: it is made by drawing, not as a child control. A child window on the header would cover the title bar
  ///   the panel drew: the same trap where a card's three sections hid the whole look and it disappeared from the
  ///   screen. For the same reason the collapse button is also drawn and hit-tested.
  /// </remarks>
  TContentHeaderButton = record
    IconName: string;
    Hint: string;
    OnClick: TNotifyEvent;
  end;

  /// <summary>Corner shape of the content panel title bar.</summary>
  TContentHeaderShape = (
    chsSquare,     // Square corners (default)
    chsRoundTop    // Rounds the top left and right corners (the radius is Border.CornerRadius)
  );

  /// <summary>Which side of the title row the collapse button stands on.</summary>
  /// <remarks>
  ///   Warning: the default is <c>ctpRight</c>, the existing place. Many screens already use this panel, so moving the
  ///   default would silently change the title row of all of them.
  ///   <para>Warning: <c>ctpLeft</c> is for file tree areas: in the collapsible areas of VS Code and Explorer the
  ///   arrow stands before the title, and that makes "this row governs the content below" readable. The right end is
  ///   the place for command buttons, so the two meanings would mix.</para>
  /// </remarks>
  TContentTogglePos = (
    ctpRight,      // Right end of the title row (default): further right than the header buttons
    ctpLeft        // Left of the title row, before the icon and title
  );

  /// <summary>What to collapse.</summary>
  /// <remarks>
  ///   Warning: the default <c>ccmDescription</c> collapses only the description: the body stays visible.
  ///   If the content below does not disappear when the title is pressed, suspect this mode.
  ///   <para><c>ccmBody</c> hides the body and footer and reduces the panel height itself to the title row (for
  ///   accordions and section stacks). Expanding restores the height from just before collapsing.</para>
  /// </remarks>
  TContentCollapseMode = (
    ccmDescription,   // Collapses only the description (default): the body stays
    ccmBody           // Collapses body + footer and reduces the panel height to the title row
  );

  /// <summary>
  ///   Group property (TProperty descendant) bundling the title text and style of the content panel header.
  ///   Grouped in the Object Inspector as Title.Text/Color/BgColor/Bold/Height/Shape.
  /// </summary>
  TContentTitle = class(TProperty)
  strict private
    FBgColor: TColor;
    FBold: Boolean;
    FColor: TColor;
    FHeight: Integer;
    FShape: TContentHeaderShape;
    FText: string;
    FTransparent: Boolean;
    procedure SetBgColor(const AValue: TColor);
    procedure SetBold(const AValue: Boolean);
    procedure SetColor(const AValue: TColor);
    procedure SetHeight(const AValue: Integer);
    procedure SetShape(const AValue: TContentHeaderShape);
    procedure SetText(const AValue: string);
    procedure SetTransparent(const AValue: Boolean);
  public
    constructor Create(AOwner: TPersistent = nil); reintroduce;
    procedure Assign(ASource: TPersistent); override;
  published
    /// <summary>Title bar background color. If clNone, falls back to Theme('content.title.bg') (title bar color per
/// theme).</summary>
    property BgColor: TColor read FBgColor write SetBgColor default clNone;
    /// <summary>Whether the title is bold. True by default.</summary>
    property Bold: Boolean read FBold write SetBold default True;
    /// <summary>Title text color. If clNone, falls back to Theme('content.title.fg').</summary>
    property Color: TColor read FColor write SetColor default clNone;
    /// <summary>Title bar height (96 DPI logical value). If 0, calculated automatically from font and padding. 0 by
/// default.</summary>
    property Height: Integer read FHeight write SetHeight default 0;
    /// <summary>Title bar corner shape. With chsRoundTop the top left and right are rounded by Border.CornerRadius.
    ///   chsSquare by default.</summary>
    property Shape: TContentHeaderShape read FShape write SetShape default chsSquare;
    /// <summary>Title text. An empty string by default.</summary>
    property Text: string read FText write SetText;
    /// <summary>Does not paint the title bar: the panel background shows as it is. False by default.</summary>
    /// <remarks>
    ///   Warning: the text color fallback changes too. <c>content.title.fg</c> is a color laid on the band (white even
    ///   in a light theme), so with the band removed it sinks into the background and the title disappears. So in this
    ///   case it falls to the body text color (<c>text</c>). If <c>Color</c> is given directly, that wins.
    ///   <para>Warning: it is for section headers of sidebars: with two layers of color bands on a narrow panel, the
    ///   borders catch the eye before the content (the collapsible areas of VS Code and Explorer have no band either).
    ///   </para>
    /// </remarks>
    property Transparent: Boolean read FTransparent write SetTransparent default False;
  end;

  /// <summary>
  ///   Group property (TProperty descendant) bundling the style/text of the bottom footer strip of the content panel.
  ///   If Text is set, the text is drawn; if empty, the child control given in FooterContent fills the footer area.
  ///   Shown only when Visible=True and Height>0.
  /// </summary>
  TContentFooter = class(TProperty)
  strict private
    FAlign: TAlignment;
    FBgColor: TColor;
    FColor: TColor;
    FHeight: Integer;
    FText: string;
    FVisible: Boolean;

    procedure SetAlign(const AValue: TAlignment);
    procedure SetBgColor(const AValue: TColor);
    procedure SetColor(const AValue: TColor);
    procedure SetHeight(const AValue: Integer);
    procedure SetText(const AValue: string);
    procedure SetVisible(const AValue: Boolean);
  public
    constructor Create(AOwner: TPersistent = nil); reintroduce;
    procedure Assign(ASource: TPersistent); override;
  published
    /// <summary>Horizontal alignment of the footer text. taLeftJustify by default.</summary>
    property Align: TAlignment read FAlign write SetAlign default taLeftJustify;
    /// <summary>Footer background color. If clNone, falls back to Theme('bg.secondary').</summary>
    property BgColor: TColor read FBgColor write SetBgColor default clNone;
    /// <summary>Footer text color. If clNone, falls back to Theme('content.desc.fg').</summary>
    property Color: TColor read FColor write SetColor default clNone;
    /// <summary>Footer height (96 DPI logical value). 28 by default.</summary>
    property Height: Integer read FHeight write SetHeight default 28;
    /// <summary>Footer text. If empty, FooterContent (child control) fills the footer.</summary>
    property Text: string read FText write SetText;
    /// <summary>Whether the footer is shown. False by default.</summary>
    property Visible: Boolean read FVisible write SetVisible default False;
  end;

  /// <summary>
  ///   Look settings of the collapse/expand button (circular chevron).
  /// </summary>
  TContentToggle = class(TProperty)
  strict private
    FColor: TColor;
    FKind: TExpandGlyphKind;
    FPosition: TContentTogglePos;
    FSize: Integer;

    procedure SetColor(const AValue: TColor);
    procedure SetKind(const AValue: TExpandGlyphKind);
    procedure SetPosition(const AValue: TContentTogglePos);
    procedure SetSize(const AValue: Integer);
  public
    constructor Create(AOwner: TPersistent = nil); reintroduce;
    procedure Assign(ASource: TPersistent); override;
  published
    /// <summary>Button color. If <c>clNone</c> (default), follows the title bar text color.</summary>
    property Color: TColor read FColor write SetColor default clNone;
    /// <summary>
    ///   Glyph kind. The default <c>egkDefault</c> follows the global <c>TGlyphs.DefaultExpandGlyph</c>.
    /// </summary>
    property Kind: TExpandGlyphKind read FKind write SetKind default egkDefault;
    /// <summary>Which side of the title row the button stands on. <c>ctpRight</c> by default.</summary>
    property Position: TContentTogglePos read FPosition write SetPosition default ctpRight;
    /// <summary>Size of the button's hit/render square (96 DPI logical px, default 24). Minimum 8.</summary>
    property Size: Integer read FSize write SetSize default 24;
  end;

  /// <summary>Bundle of font, color and visibility of the description paragraph attached below the title.</summary>
  TContentDesc = class(TProperty)
  strict private
    FBgColor: TColor;
    FColor: TColor;
    FFontSize: Integer;
    FHeight: Integer;
    FText: string;
    procedure SetBgColor(const AValue: TColor);
    procedure SetColor(const AValue: TColor);
    procedure SetFontSize(const AValue: Integer);
    procedure SetHeight(const AValue: Integer);
    procedure SetText(const AValue: string);
  public
    constructor Create(AOwner: TPersistent = nil); reintroduce;
    procedure Assign(ASource: TPersistent); override;
  published
    /// <summary>Background color of the description area. If clNone, no background (shares the panel background).
/// </summary>
    property BgColor: TColor read FBgColor write SetBgColor default clNone;
    /// <summary>Description text color (HTML default color). If clNone, falls back to Theme('content.desc.fg').
/// </summary>
    property Color: TColor read FColor write SetColor default clNone;
    /// <summary>Description font size (pt). 0 means the default 9pt. 0 by default.</summary>
    property FontSize: Integer read FFontSize write SetFontSize default 0;
    /// <summary>Height of the description area (96 DPI logical value). If 0, automatic to fit the text. If set, the
    ///   text is drawn top-aligned in an area of that height. 0 by default.</summary>
    property Height: Integer read FHeight write SetHeight default 0;
    /// <summary>Description text (HTML). An empty string by default.</summary>
    property Text: string read FText write SetText;
  end;

  /// <summary>
  ///   Content panel control. A two-region container with title + HTML description + content area (+ optional
  ///   collapse).
  ///   Based on TCustomContainer, which standardizes border/radius/DPI.
  /// </summary>
  /// <remarks>
  ///   Warning: the difference from <see cref="TAccordion"/>: this is a single section of one header + one body.
  ///   If several of the same shape must be stacked and collapsed and expanded against each other, use the accordion.
  /// </remarks>
  [ComponentPlatforms(pfidWindows)]
  TContentPanel = class(TCustomContainer)
  private
    FAnimateCollapse: Boolean;
    FAnimProgress: Single;
    FAnimTarget: Single;
    FCalcFooterHeight: Integer;
    FCalcHeaderHeight: Integer;
    FCalcTitleStripHeight: Integer;
    FCollapseMode: TContentCollapseMode;
    FCollapsed: Boolean;
    FCollapsible: Boolean;
    FExpandedHeight: Integer;
    { Place (slot) where the keyboard cursor stands. -1 if not moved yet: FocusSlot decides the default place then. }
    FFocusSlot: Integer;
    FContent: TContainerSection;
    FContentControl: TWinControl;
    FDescription: TContentDesc;
    FToggle: TContentToggle;
    FFooter: TContentFooter;
    FFooterControl: TWinControl;
    FHeaderButtons: TArray<TContentHeaderButton>;
    FHeaderControl: TWinControl;
    FHeaderHeight: Integer;
    FHotHeaderButton: Integer;
    /// <summary>Whether the keyboard has been used on this panel: decides whether to draw the focus border.</summary>
    /// <remarks>Warning: a mouse press lowers it, and Tab or arrows arriving raise it
    ///   (see the description of <see cref="ShowFocusCues"/>).</remarks>
    FKeyboardUsed: Boolean;
    FIconName: string;
    FShowCloseButton: Boolean;
    FShowDivider: Boolean;
    FTitle: TContentTitle;

    FOnCollapsedChange: TNotifyEvent;
    FOnClose: TNotifyEvent;

    /// <summary>Number of header buttons (including the close button).</summary>
    function  HeaderButtonTotal: Integer;
    /// <summary>The AIndex-th header button. When the close button is on, number 0 is close.</summary>
    function  HeaderButtonAt(AIndex: Integer): TContentHeaderButton;
    /// <summary>Rectangle of the AIndex-th header button (from the left of the collapse button, ordered right to
/// left).</summary>
    function  HeaderButtonRect(AIndex: Integer): TRect;
    /// <summary>Index of the header button at (AX, AY). -1 if none.</summary>
    function  HeaderButtonIndexAt(AX, AY: Integer): Integer;
    /// <summary>Number of places the keyboard cursor can stand (header buttons + collapse button).</summary>
    function  FocusSlotCount: Integer;
    /// <summary>Header button index the slot points to. -1 for the collapse button place.</summary>
    function  FocusSlotButton(ASlot: Integer): Integer;
    /// <summary>Slot where the cursor stands now (the default place if not moved). -1 if there is nowhere to stand.
/// </summary>
    function  FocusSlot: Integer;
    /// <summary>Runs the place where the cursor stands (collapse toggle or that header button).</summary>
    procedure ActivateFocusSlot;
    /// <summary>Makes it a tab stop only when there is something to operate.</summary>
    function  IsColorStored: Boolean;
    procedure UpdateTabStop;
    /// <summary>Draws the header buttons (hover background + icon).</summary>
    procedure PaintHeaderButtons(AD2D: TD2DCanvas);
    /// <summary>Returns the leftmost edge the buttons occupy so the title does not run under them.</summary>
    function  HeaderButtonsLeft: Integer;
    procedure SetShowCloseButton(AValue: Boolean);
    /// <summary>When the header close button is pressed.</summary>
    /// <remarks>
    ///   Warning: with no handler it hides itself. Wiring the button's <c>OnClick</c> straight to <c>OnClose</c>
    ///   would mean nothing happens on pressing when no event is attached: a close button that does not close is worse
    ///   than none.
    ///   <para>With an event attached, the handler is fully responsible: free it, or save values and close.</para>
    /// </remarks>
    procedure DoCloseClick(ASender: TObject);

    /// <summary>
    ///   Calculates the header height. If HeaderHeight&gt;0, that value (scaled to the current PPI), otherwise
    ///   TopPad + title line height + (Gap + description height if there is a description and ACollapsed is False)
    ///   + BottomPad.
    /// </summary>
    /// <param name="ACollapsed">If True the collapsed (title only) height is calculated, if False the expanded
    ///   (title + description) height.</param>
    function  CalcHeaderHeight(ACollapsed: Boolean): Integer;
    /// <summary>Calculates the footer strip height (physical px). If Footer.Visible and Height&gt;0, that value
    ///   (scaled to the current PPI), otherwise 0.</summary>
    function  CalcFooterHeight: Integer;
    function  CanAnimateCollapse: Boolean;
    /// <summary>Footer strip rectangle (current PPI, border inset applied). Shared by painting and child placement.
/// </summary>
    function  FooterRect: TRect;
    /// <summary>Draws the bottom footer (background/separator/text) with D2D. If there is a child (FooterControl),
    ///   the text is omitted and only background/separator are drawn.</summary>
    procedure PaintFooter(AD2D: TD2DCanvas);
    /// <summary>Places/shows the footer child control (FFooterControl) at the footer strip position.</summary>
    procedure PositionFooterControl;
    procedure SetFooter(AValue: TContentFooter);
    procedure SetFooterContent(AValue: TWinControl);
    /// <summary>Whether it is collapsed including the body (Collapsed and CollapseMode=ccmBody).</summary>
    function  BodyCollapsed: Boolean;
    /// <summary>Total control height when the body is collapsed (including non-client margins).</summary>
    function  CollapsedTotalHeight: Integer;
    /// <summary>In ccmBody, pushes the height between collapsed and expanded.</summary>
    procedure ApplyBodyCollapse;
    /// <summary>Rectangle of the title row child (HeaderContent). Placed at its own size left of the buttons and
/// toggle.</summary>
    function  HeaderContentRect: TRect;
    /// <summary>Places the title row child control at the HeaderContentRect position.</summary>
    procedure PositionHeaderControl;
    /// <summary>Color painted on the title band (Title.BgColor > ::header style > theme token).</summary>
    function  TitleBarBgColor: TColor;
    /// <summary>Color of the text and icons of the title row (Title.Color > ::header style > theme token).</summary>
    /// <remarks>Warning: the title and header buttons must read the same value: with the same resolution written
    ///   separately in two places, when only one is fixed the <c>⋯</c> button stays white and is invisible on a light
    ///   background.</remarks>
    function  TitleFgColor: TColor;
    /// <summary>Color painted on the footer band (Footer.BgColor > ::footer style > theme token).</summary>
    function  FooterBarBgColor: TColor;
    procedure SetCollapseMode(AValue: TContentCollapseMode);
    procedure SetHeaderContent(AValue: TWinControl);
    /// <summary>
    ///   Whether the collapse button (chevron) is drawn and takes clicks.
    /// </summary>
    /// <remarks>
    ///   Warning: painting, hit testing and UIA must all read this one. With the same expression copied in four
    ///   places, one gets forgotten when modes are added, and it silently goes wrong: for example the button shows but
    ///   pressing does not collapse.
    /// </remarks>
    function  ShowCollapseToggle: Boolean;
    /// <summary>Whether the collapse button stands left of the title (true only when drawn).</summary>
    /// <remarks>
    ///   Warning: there are three places that calculate the right side (header buttons, title row child, title
    ///   width). Moved to the left, all three must not leave room for the toggle, and missing just one leaves an empty
    ///   space with nothing on the right or overlapping buttons; so the decision is gathered into this one.
    /// </remarks>
    function  ToggleOnLeft: Boolean;
    /// <summary>Whether it is time to draw the keyboard cursor (dotted border).</summary>
    /// <remarks>
    ///   Warning: it follows the Windows rule "hide the focus border until the keyboard is used".
    ///   Pressing a header button with the mouse brings focus to this panel, and a dotted border drawn then reads as a
    ///   mark of breakage. After coming in by Tab or arrows it is drawn: it is then the only sign of what will be
    ///   pressed.
    ///   <para>Warning: it cannot be told by <c>TabStop</c>:
    ///   <see cref="UpdateTabStop"/> looks at the button count and reverts it on its own.</para>
    /// </remarks>
    function  ShowFocusCues: Boolean;
    /// <summary>
    ///   Hit rectangle of the collapse button (chevron). Painting and click tests share these coordinates.
    /// </summary>
    function  HeaderToggleRect: TRect;
    /// <summary>
    ///   Draws the header area (icon/title/description/collapse button/separator) with D2D.
    /// </summary>
    procedure PaintHeader(AD2D: TD2DCanvas);
    /// <summary>Change callback of the Title/Description subobjects. If the change kind (LastChange) is pcRepaint,
    ///   only repaints; otherwise (pcRelayout) recalculates the header layout.</summary>
    procedure HeaderChanged(Sender: TObject);
    procedure SetAnimateCollapse(AValue: Boolean);
    procedure SetCollapsed(AValue: Boolean);
    procedure SetCollapsible(AValue: Boolean);
    procedure SetContentControl(AValue: TWinControl);
    procedure SetDescription(AValue: TContentDesc);
    procedure SetToggle(AValue: TContentToggle);
    procedure SetHeaderHeight(AValue: Integer);
    procedure SetIconName(const AValue: string);
    procedure SetShowDivider(AValue: Boolean);
    procedure SetTitle(AValue: TContentTitle);
    /// <summary>
    ///   Starts the collapsed↔expanded header height tween animation (called only when CanAnimateCollapse=True).
    /// </summary>
    procedure StartCollapseAnim;
    /// <summary>
    ///   Puts the CalcHeaderHeight result into FCalcHeaderHeight, recalculates the child (FContent) layout and
    ///   repaints.
    /// </summary>
    procedure UpdateHeaderLayout;
  protected
    procedure AdjustClientRect(var Rect: TRect); override;
    { Warning: it is public in the ancestor (TCustomContainer), so narrowing it to protected here gives H2269.
      Narrowing the visibility does not actually narrow it: referenced through the ancestor type it is still visible.
      Streaming uses this method, so there is no reason to narrow it either. }
  public
    /// <summary>
    ///   Hands the children placed in the body section to streaming as if they were my own children.
    /// </summary>
    /// <remarks>
    ///   Warning: without this, controls placed in the designer silently disappear on saving.
    ///   The body section (<see cref="Content"/>) is owned by the panel, so its Owner is not the form, and then it is
    ///   not written to the <c>.dfm</c>; children of an unwritten parent are left out too. Neither the build nor the
    ///   gates catch it, and it shows only when the form is opened again.
    ///   <para>It pairs with <see cref="GetChildParent"/>: they must be taken out when writing and put back in the
    ///   same place when reading for the round trip to work. Fixing only one side brings children up over the header.
    ///   </para>
    /// </remarks>
    procedure GetChildren(Proc: TGetChildProc; Root: TComponent); override;
  protected
    /// <summary>
    ///   Returns the color actually painted at that place (title band / description / body / footer band).
    /// </summary>
    /// <remarks>
    ///   Warning: it reads the same functions as painting (<c>TitleBarBgColor</c>, <c>FooterBarBgColor</c>): with the
    ///   color decision written twice, the day comes when the theme or style priority is fixed on only one side.
    /// </remarks>
    function  PaintedBgColorAt(const ARect: TRect): TColor; override;
    /// <summary>
    ///   Container that will hold the children read from the <c>.dfm</c>: the body section.
    /// </summary>
    function  GetChildParent: TComponent; override;
    procedure ChangeScale(M, D: Integer; isDpiChange: Boolean); override;
    /// <summary>
    ///   Virtual dispatcher called when the Collapsed state changes. Raises OnCollapsedChange.
    /// </summary>
    procedure DoCollapsedChange; virtual;
    procedure MouseDown(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer); override;
    procedure MouseMove(AShift: TShiftState; AX, AY: Integer); override;
    /// <summary>Enter/Space toggles collapse, ←→ moves the cursor between header buttons.</summary>
    /// <remarks>
    ///   Warning: it takes the same path as the mouse: collapsing is the <c>Collapsed</c> setter, a button is that
    ///   button's <c>OnClick</c>. With a new keyboard-only branch, the day comes when only one side is fixed.
    /// </remarks>
    procedure KeyDown(var AKey: Word; AShift: TShiftState); override;
    /// <summary>Receives the arrow keys itself without losing them to the form (<c>DLGC_WANTALLKEYS</c> would swallow
/// Tab too).</summary>
    function  WantKeyDlgCode: Word; override;
    /// <summary>Sets the tab stop once after <c>.dfm</c> loading finishes.</summary>
    /// <remarks>
    ///   Warning: decided in the setters, the value would depend on streaming order. <c>TabStop</c> is declared in the
    ///   ancestor (<c>TCustomControl</c>), and <c>Collapsible</c>, <c>Description</c> and <c>ShowCloseButton</c> here,
    ///   so in a <c>.dfm</c> <c>TabStop</c> is usually written first: the setters running afterwards go through
    ///   <c>UpdateHeaderLayout</c> and silently overwrite the value set in the designer. Postponing the calculation
    ///   during loading and doing it once here gives the same result in whatever order properties come in.
    /// </remarks>
    procedure Loaded; override;
    procedure CMMouseLeave(var AMsg: TMessage); message CM_MOUSELEAVE;
    /// <summary>
    ///   When the hosted content control (FContentControl) is freed from outside, drops the reference to guard against
    ///   a dangling pointer (FContentControl := nil on opRemove).
    /// </summary>
    procedure Notification(AComponent: TComponent; Operation: TOperation); override;
    procedure DoPaintD2D(ACanvas: TD2DCanvas); override;
    procedure Resize; override;
    procedure ThemeChanged; override;

    // IAccessibleControl: of the TCustomContainer default implementation (urGroup, Hint/Name), only Name/Value are
    // extended to the actual caption source (Title/Description). Patterns/Expanded/ExpandSelf are extended to expose
    // the collapse state to screen readers.
    function  UIAExpanded: Boolean; override;
    procedure UIAExpandSelf(const AExpand: Boolean); override;
    function  UIAName: string; override;
    function  UIAPatterns: TUIAPatterns; override;
    function  UIARole: TUIARole; override;
    function  UIAValue: string; override;
  public
    constructor Create(AOwner: TComponent); override;
    /// <summary>Cleans up the timer and animator. Safe even with a collapse/expand animation in progress.</summary>
    destructor Destroy; override;

    /// <summary>
    ///   Hosts any control such as a frame or form in the body section (Content, alClient). A previously hosted
    ///   control is only detached from its parent (not freed: the caller owns its lifetime), and AControl gets the
    ///   Content section as Parent first, is then filled with alClient and brought to the top.
    ///   Setting the same control again does nothing, and setting nil releases the current hosting.
    /// </summary>
    /// <param name="AControl">Control to host. nil empties the current content.</param>
    procedure SetContent(AControl: TWinControl);
    /// <summary>
    ///   Adds an icon button at the right of the header. They are placed one after another to the left of the close
    ///   button and collapse button.
    /// </summary>
    /// <param name="AIconName">SVG icon name (for example 'settings'). Nothing is added for an empty string.</param>
    /// <param name="AOnClick">Click handler. If nil, pressing does nothing.</param>
    /// <param name="AHint">Hint shown on mouse over. No hint for an empty string.</param>
    /// <returns>Index of the added button (from 0 among user buttons).</returns>
    function  AddHeaderButton(const AIconName: string; AOnClick: TNotifyEvent;
      const AHint: string = ''): Integer;
    /// <summary>Removes all user buttons (the close button is managed by ShowCloseButton).</summary>
    procedure ClearHeaderButtons;
    /// <summary>Changes the icon and hint of an already made header button.</summary>
    /// <param name="AIndex">Index returned by <see cref="AddHeaderButton"/>.</param>
    /// <param name="AIconName">New icon name.</param>
    /// <param name="AHint">New hint. An empty string erases the hint.</param>
    /// <remarks>
    ///   Warning: buttons that show a state need this (collapse/expand, lock/unlock ...).
    ///   <see cref="AddHeaderButton"/> returns only the index, so without this method the only way would be to delete
    ///   all buttons and make them again, which changes the indexes of other buttons too, so whoever held them would
    ///   point at the wrong button.
    ///   Warning: a nonexistent index is silently passed over: the button layout differs with the screen, and making
    ///   the caller count again each time would throw that calculation off again.
    /// </remarks>
    procedure SetHeaderButton(AIndex: Integer; const AIconName: string;
      const AHint: string = '');

    /// <summary>
    ///   Body section. Child controls can be added.
    /// </summary>
    property Content: TContainerSection read FContent;

    /// <summary>
    ///   Control hosted in the body section (frame, form and so on). Assigning calls SetContent, which unparents the
    ///   previous control and fills the new one with alClient. The caller manages the lifetime of the hosted control
    ///   (this panel does not free it), and if it is freed from outside this becomes nil automatically.
    /// </summary>
    property ContentControl: TWinControl read FContentControl write SetContentControl;

    /// <summary>
    ///   Control hosted in the footer strip (button bar and so on). Assigning reparents it to Self and places it in
    ///   the footer area. This child is visible only when Footer.Text is empty (text takes priority).
    ///   The caller manages the lifetime; automatically nil if freed from outside.
    /// </summary>
    property FooterContent: TWinControl read FFooterControl write SetFooterContent;

    /// <summary>
    ///   Child control laid on the right of the title row (button, panel and so on). Symmetric to
    ///   <c>FooterContent</c>.
    /// </summary>
    /// <remarks>
    ///   <c>AddHeaderButton</c> handles only icons: to put a text button such as "New entry" in the title row, use
    ///   this. The child keeps its own size and is placed vertically centered to the left of the header buttons and
    ///   collapse button (it does not fill as the footer does, because the title row is narrow).
    ///   <para>The caller owns the lifetime: the panel only takes the Parent and does not free it.</para>
    /// </remarks>
    property HeaderContent: TWinControl read FHeaderControl write SetHeaderContent;

  published
    /// <summary>
    ///   Whether collapse/expand transitions with a header height tween animation (True by default).
    ///   If False, or while loading (DFM streaming), or if there is no control handle yet, it switches immediately.
    /// </summary>
    property AnimateCollapse: Boolean read FAnimateCollapse write SetAnimateCollapse default True;
    /// <summary>
    ///   Collapsed state (the header description is hidden and the header height reduced). False by default.
    /// </summary>
    property Collapsed: Boolean read FCollapsed write SetCollapsed default False;
    /// <summary>
    ///   Whether it can be collapsed/expanded (toggled by clicking the header's collapse button). True by default.
    /// </summary>
    property Collapsible: Boolean read FCollapsible write SetCollapsible default True;
    /// <summary>
    ///   Header description group property (Text/Color/BgColor/FontSize). Bundles text and style.
    ///   There must be Text for the header collapse button to show.
    /// </summary>
    property Description: TContentDesc read FDescription write SetDescription;
    /// <summary>
    ///   Look of the collapse/expand button (color, glyph kind, size).
    /// </summary>
    property Toggle: TContentToggle read FToggle write SetToggle;
    /// <summary>
    ///   What <c>Collapsed</c> collapses. The default is <c>ccmDescription</c> (description only).
    /// </summary>
    /// <remarks>
    ///   Warning: the default does not touch the body. To hide the content below with the title row, set
    ///   <c>ccmBody</c> and put it where the parent lays out by height (for example an alTop stack): filling with
    ///   alClient, the parent stretches it again even if the height is reduced.
    /// </remarks>
    property CollapseMode: TContentCollapseMode read FCollapseMode write SetCollapseMode default ccmDescription;
    /// <summary>
    ///   Bottom footer group property (Visible/Height/Text/Color/BgColor/Align). When Visible=True + Height&gt;0 a
    ///   strip is reserved at the bottom. If Text is set the text is shown, if empty the FooterContent child control.
    /// </summary>
    property Footer: TContentFooter read FFooter write SetFooter;
    /// <summary>
    ///   Total header height (logical value at 96 DPI). If 0, calculated automatically from the title/description
    ///   content. The height of the title bar alone is set with Title.Height. 0 (automatic) by default.
    /// </summary>
    property HeaderHeight: Integer read FHeaderHeight write SetHeaderHeight default 0;
    /// <summary>
    ///   Header SVG icon. An empty string by default (no icon).
    /// </summary>
    property IconName: string read FIconName write SetIconName;
    /// <summary>
    ///   Whether to show a close (✕) button at the right end of the header. False by default.
    /// </summary>
    /// <remarks>
    ///   An ✕ on a panel that cannot be closed looks pressable: turn it on only when attaching the actual closing
    ///   action with <see cref="OnClose"/>.
    /// </remarks>
    property ShowCloseButton: Boolean read FShowCloseButton write SetShowCloseButton default False;
    /// <summary>Whether to draw a horizontal separator between title and content (True by default).</summary>
    property ShowDivider: Boolean read FShowDivider write SetShowDivider default True;
    /// <summary>
    ///   Header title group property (Text/Color/BgColor/Bold/Height). Bundles text and style.
    /// </summary>
    property Title: TContentTitle read FTitle write SetTitle;

    /// <summary>
    ///   Occurs when the Collapsed state changes.
    /// </summary>
    property OnCollapsedChange: TNotifyEvent read FOnCollapsedChange write FOnCollapsedChange;
    /// <summary>When the close (✕) button is pressed. Actually hiding the panel is this handler's job.</summary>
    property OnClose: TNotifyEvent read FOnClose write FOnClose;

    property Align;
    /// <summary>Background color. Not written to the <c>.dfm</c> if it is just the color the theme
/// (<c>content.bg</c>) decides.</summary>
    property Color stored IsColorStored;
    property Font;
    property Height;
    /// <summary>
    ///   A value determined by the number of operable buttons (<see cref="UpdateTabStop"/>), so it is not written to
    ///   the <c>.dfm</c>.
    /// </summary>
    property TabStop stored False;
    property Visible;
    property Width;
  end;

implementation

{$REGION 'uses'}
uses
  System.Math,
  Vcl.WinForms,       { Application.CancelHint — 힌트 재표시 }
  Vcl.Controls,          { PANEL_HEADER_HEIGHT — 패널 제목 헤더 공용 표준 }
  Vcl.HtmlText,      { HtmlTextParse — UIA 로 내보낼 평문 추출(렌더가 아니다) }
  System.Lang,
  Vcl.RichText,      { 조각 렌더 계약 — 설명 글을 재고 그린다 }
  Vcl.Style,
  Vcl.Svg;
{$ENDREGION}

{ 96DPI 기준 논리 상수 }
const
  CTopPad      = 12;  // 헤더 상단 패딩
  CBottomPad   = 12;  // 헤더 하단 패딩
  CGap         = 6;   // 제목-설명 사이 간격
  CPadH        = 12;  // 헤더 좌우 패딩
  CIconSize    = 20;  // 헤더 아이콘 크기
  CIconGap     = 6;   // 아이콘-제목 사이 간격
  CToggleSize  = 24;  // 접기 버튼 히트 사각형 크기(DrawExpandToggle ARect)
  CHdrBtnSize  = 20;  // 헤더 아이콘 버튼 히트 사각형 크기
  CHdrBtnIcon  = 12;  // 헤더 아이콘 버튼의 글리프 크기
  CHdrBtnGap   = 4;   // 헤더 버튼 사이 간격
  CDescFontSize = 9;  // 설명 HTML 폰트 크기(pt)

type
  /// <summary>
  ///   콘텐츠 본문 섹션. FallbackBg 오버라이드로 부모 콘텐츠 패널의 배경(content.bg)을 따라
  ///   plain TContainerSection 의 기본 폴백(Theme('bg'))과 달라 생기는 헤더/본문 경계의
  ///   색 seam 을 방지한다.
  /// </summary>
  TContentBodySection = class(TContainerSection)
  protected
    function  FallbackBg: TColor; override;
  end;

{$REGION 'TContentBodySection'}

function TContentBodySection.FallbackBg: TColor;
begin
  { 콘텐츠 패널의 배경을 따른다 — 앱이 패널에 정한 Color, 없으면 content.bg. 테마 변경 시 Paint 마다 다시
    조회되므로 ThemeChanged 재적용 없이 자동으로 반영된다. }
  if not ((Parent is TContentPanel) and TContentPanel(Parent).ChosenColor(Result)) then
  begin
    Result := Theme('content.bg');
  end;
end;

{$ENDREGION}

{$REGION 'TContentTitle'}

constructor TContentTitle.Create(AOwner: TPersistent);
begin
  inherited Create(AOwner);
  FBgColor := clNone;
  FBold := True;
  FColor := clNone;
  FHeight := 0;
  FShape := chsSquare;
  FText := '';
  FTransparent := False;
end;

procedure TContentTitle.Assign(ASource: TPersistent);
begin
  if ASource is TContentTitle then
  begin
    var LSrc := TContentTitle(ASource);
    FBgColor := LSrc.FBgColor;
    FBold := LSrc.FBold;
    FColor := LSrc.FColor;
    FHeight := LSrc.FHeight;
    FShape := LSrc.FShape;
    FText := LSrc.FText;
    FTransparent := LSrc.FTransparent;
    Change(pcRelayout);
  end
  else
  begin
    inherited Assign(ASource);
  end;
end;

procedure TContentTitle.SetShape(const AValue: TContentHeaderShape);
begin
  if FShape <> AValue then
  begin
    FShape := AValue;
    Change(pcRepaint);
  end;
end;

procedure TContentTitle.SetBgColor(const AValue: TColor);
begin
  if FBgColor <> AValue then
  begin
    FBgColor := AValue;
    Change(pcRepaint);
  end;
end;

procedure TContentTitle.SetBold(const AValue: Boolean);
begin
  if FBold <> AValue then
  begin
    FBold := AValue;
    Change(pcRelayout);
  end;
end;

procedure TContentTitle.SetColor(const AValue: TColor);
begin
  if FColor <> AValue then
  begin
    FColor := AValue;
    Change(pcRepaint);
  end;
end;

procedure TContentTitle.SetHeight(const AValue: Integer);
begin
  var LVal := AValue;
  if LVal < 0 then
  begin
    LVal := 0;
  end;

  if FHeight <> LVal then
  begin
    FHeight := LVal;
    Change(pcRelayout);
  end;
end;

procedure TContentTitle.SetText(const AValue: string);
begin
  if FText <> AValue then
  begin
    FText := AValue;
    Change(pcRelayout);
  end;
end;

procedure TContentTitle.SetTransparent(const AValue: Boolean);
begin
  if FTransparent <> AValue then
  begin
    FTransparent := AValue;
    Change(pcRepaint);
  end;
end;

{$ENDREGION}

{$REGION 'TContentDesc'}

constructor TContentDesc.Create(AOwner: TPersistent);
begin
  inherited Create(AOwner);
  FBgColor := clNone;
  FColor := clNone;
  FFontSize := 0;
  FHeight := 0;
  FText := '';
end;

procedure TContentDesc.Assign(ASource: TPersistent);
begin
  if ASource is TContentDesc then
  begin
    var LSrc := TContentDesc(ASource);
    FBgColor := LSrc.FBgColor;
    FColor := LSrc.FColor;
    FFontSize := LSrc.FFontSize;
    FHeight := LSrc.FHeight;
    FText := LSrc.FText;
    Change(pcRelayout);
  end
  else
  begin
    inherited Assign(ASource);
  end;
end;

procedure TContentDesc.SetBgColor(const AValue: TColor);
begin
  if FBgColor <> AValue then
  begin
    FBgColor := AValue;
    Change(pcRepaint);
  end;
end;

procedure TContentDesc.SetColor(const AValue: TColor);
begin
  if FColor <> AValue then
  begin
    FColor := AValue;
    Change(pcRepaint);
  end;
end;

procedure TContentDesc.SetFontSize(const AValue: Integer);
begin
  var LVal := AValue;
  if LVal < 0 then
  begin
    LVal := 0;
  end;

  if FFontSize <> LVal then
  begin
    FFontSize := LVal;
    Change(pcRelayout);
  end;
end;

procedure TContentDesc.SetHeight(const AValue: Integer);
begin
  var LVal := AValue;
  if LVal < 0 then
  begin
    LVal := 0;
  end;

  if FHeight <> LVal then
  begin
    FHeight := LVal;
    Change(pcRelayout);
  end;
end;

procedure TContentDesc.SetText(const AValue: string);
begin
  if FText <> AValue then
  begin
    FText := AValue;
    Change(pcRelayout);
  end;
end;

{$ENDREGION}

{$REGION 'TContentFooter'}

constructor TContentFooter.Create(AOwner: TPersistent);
begin
  inherited Create(AOwner);
  FAlign := taLeftJustify;
  FBgColor := clNone;
  FColor := clNone;
  FHeight := 28;
  FText := '';
  FVisible := False;
end;

procedure TContentFooter.Assign(ASource: TPersistent);
begin
  if ASource is TContentFooter then
  begin
    var LSrc := TContentFooter(ASource);
    FAlign := LSrc.FAlign;
    FBgColor := LSrc.FBgColor;
    FColor := LSrc.FColor;
    FHeight := LSrc.FHeight;
    FText := LSrc.FText;
    FVisible := LSrc.FVisible;
    Change(pcRelayout);
  end
  else
  begin
    inherited Assign(ASource);
  end;
end;

procedure TContentFooter.SetAlign(const AValue: TAlignment);
begin
  if FAlign <> AValue then
  begin
    FAlign := AValue;
    Change(pcRepaint);
  end;
end;

procedure TContentFooter.SetBgColor(const AValue: TColor);
begin
  if FBgColor <> AValue then
  begin
    FBgColor := AValue;
    Change(pcRepaint);
  end;
end;

procedure TContentFooter.SetColor(const AValue: TColor);
begin
  if FColor <> AValue then
  begin
    FColor := AValue;
    Change(pcRepaint);
  end;
end;

procedure TContentFooter.SetHeight(const AValue: Integer);
begin
  var LVal := AValue;
  if LVal < 0 then
  begin
    LVal := 0;
  end;

  if FHeight <> LVal then
  begin
    FHeight := LVal;
    Change(pcRelayout);
  end;
end;

procedure TContentFooter.SetText(const AValue: string);
begin
  if FText <> AValue then
  begin
    FText := AValue;
    Change(pcRepaint);
  end;
end;

procedure TContentFooter.SetVisible(const AValue: Boolean);
begin
  if FVisible <> AValue then
  begin
    FVisible := AValue;
    Change(pcRelayout);
  end;
end;

{$ENDREGION}

{$REGION 'TContentPanel'}

constructor TContentPanel.Create(AOwner: TComponent);
begin
  inherited;

  ControlStyle := ControlStyle + [csOpaque];

  GiveColor(Theme('content.bg'));

  FAnimateCollapse := True;
  FAnimProgress := 1;   { 초기 상태는 펼침(FCollapsed=False) }
  FCollapsed := False;
  FCollapseMode := ccmDescription;
  FCollapsible := True;
  FFocusSlot := -1;
  FHeaderHeight := 0;
  FHotHeaderButton := -1;
  FIconName := '';
  FShowCloseButton := False;
  FShowDivider := True;

  { 제목/설명/푸터 그룹 프로퍼티 — 소유자를 넘겨 OI 그룹핑, 변경 콜백으로 헤더/레이아웃 갱신. }
  FTitle := TContentTitle.Create(Self);
  FTitle.OnChanged := HeaderChanged;
  FDescription := TContentDesc.Create(Self);
  FDescription.OnChanged := HeaderChanged;
  FFooter := TContentFooter.Create(Self);
  FFooter.OnChanged := HeaderChanged;
  FToggle := TContentToggle.Create(Self);
  FToggle.OnChanged := HeaderChanged;   { Size 가 바뀌면 히트 사각도 달라져 레이아웃 재계산 }

  { 본문 섹션만 windowed 자식으로 생성한다. 헤더는 windowed 자식을 두지 않고
    TContentPanel.Paint→PaintHeader 가 직접 그린다(Vcl.Accordion.Paint 와 동일한 패턴) —
    TCustomControl.CreateParams(Vcl.Controls.pas)가 모든 SC 컨트롤에 WS_CLIPCHILDREN 을 부여하므로,
    헤더 스트립에 windowed 자식이 있으면 부모가 그 영역에 그리는 내용이 클리핑되어 보이지 않는다.
    AdjustClientRect 로 헤더 높이만큼 상단을 예약해 FContent(alClient)가 그 아래를 채우게 한다. }
  FContent := TContentBodySection.Create(Self);
  FContent.Parent := Self;
  FContent.Align := alClient;

  { 제목/설명 실측 기반 자동 헤더 높이 산출 — AdjustClientRect 예약 영역에 반영 }
  UpdateHeaderLayout;

  { 팔레트에서 끌지 않고 눌러 놓으면 생성자의 크기가 그대로 쓰인다 — 0×0 이면 폼에서 보이지 않는다. }
  Width := 320;
  Height := 200;
end;

destructor TContentPanel.Destroy;
begin
  { 진행 중인 애니메이션을 끊는다(엔진이 대상 파괴도 감시하지만 명시적으로). }
  TAnimate.Stop(Self);
  FreeAndNil(FTitle);
  FreeAndNil(FDescription);
  FreeAndNil(FToggle);
  FreeAndNil(FFooter);

  inherited;
end;

procedure TContentPanel.HeaderChanged(Sender: TObject);
begin
  { 색·표시 변경(pcRepaint)은 재도색만, 텍스트·높이·폰트 변경(pcRelayout)은 헤더 재계산. }
  if (Sender is TProperty) and (TProperty(Sender).LastChange = pcRepaint) then
  begin
    Invalidate;
  end
  else
  begin
    UpdateHeaderLayout;
  end;
end;

procedure TContentPanel.AdjustClientRect(var Rect: TRect);
begin
  inherited AdjustClientRect(Rect);   // 베이스(TBorderedControl.AdjustClientRect, Vcl.Controls:1435)의 보더 인셋

  Inc(Rect.Top, FCalcHeaderHeight);    // 헤더 스트립 예약 → 아래 영역만 자식(FContent)에 배분

  if FCalcFooterHeight > 0 then
  begin
    Dec(Rect.Bottom, FCalcFooterHeight);   // 푸터 스트립 예약 → 헤더/푸터 사이만 자식에 배분
  end;
end;

function TContentPanel.CalcHeaderHeight(ACollapsed: Boolean): Integer;
begin
  if FHeaderHeight > 0 then
  begin
    Result := MulDiv(FHeaderHeight, CurrentPPI, 96);
    Exit;
  end;

  var LTopPad := MulDiv(CTopPad, CurrentPPI, 96);
  var LBottomPad := MulDiv(CBottomPad, CurrentPPI, 96);
  var LGap := MulDiv(CGap, CurrentPPI, 96);

  { 렌더(PaintHeader)와 동일한 D2D(DirectWrite) 엔진으로 측정 — 핸들/BeginDraw 없이도
    가능한 독립 측정 캔버스.

    주의: <b>캔버스를 새로 만들지 않는다 — 하나에 70ms 다</b>.
      이 함수는 <c>UpdateHeaderLayout</c> 이 <b>한 번에 두 번</b> 부르고, 그것을 제목·
      Collapsible·Bold 같은 <b>세터마다</b> 부른다 — 매번 만들면 패널 하나를 꾸미는 데
      <b>600ms</b> 가 든다. <c>SetFont</c> 0.0ms · <c>TextHeight</c> 0.1ms 라 값은 전부
      <b>만들기</b>에 있다.
    주의: <c>PPI</c> 는 <c>MeasureBegin</c> 이 먹인다 — 재는 배율과 그리는 배율을 맞춘다
      (갈리면 상자가 글자보다 작게 잡혀 글자가 잘린다). }
  var LMeasure := MeasureBegin(CurrentPPI);
  try
    LMeasure.SetFont(Font.Name, Font.Size, FTitle.Bold);
    var LTitleLineH := LMeasure.TextHeight('Ag');

    { 제목 바 높이: Title.Height>0 이면 그 값(스케일), 아니면 패널 제목 헤더 공용 표준.

      주의: 공용 표준을 <b>하한</b>으로만 쓴다. 다른 헤더(NavView·Card·SplitPanel …)와 밑선을 맞추려면
      기본값이 같아야 하지만, 폰트를 키우면 글자가 잘리므로 실측 높이가 더 크면 그쪽을 따른다. }
    var LTitleBandH := System.Math.Max(LTopPad + LTitleLineH + LBottomPad,
      MulDiv(PANEL_HEADER_HEIGHT, CurrentPPI, 96));
    if FTitle.Height > 0 then
    begin
      LTitleBandH := MulDiv(FTitle.Height, CurrentPPI, 96);
    end;

    Result := LTitleBandH;

    { ACollapsed 면 설명 높이 0(제목만 → 헤더 축소). Description.Text='' 도 0.
      애니메이션 경계값(접힘/펼침) 계산을 위해 현재 FCollapsed 대신 인자로 받는다. }
    if (FDescription.Text <> '') and (not ACollapsed) then
    begin
      { 설명 영역 높이: Description.Height>0 이면 그 값(스케일), 아니면 내용 실측 높이. }
      var LDescH: Integer;
      if FDescription.Height > 0 then
      begin
        LDescH := MulDiv(FDescription.Height, CurrentPPI, 96);
      end
      else
      begin
        var LDescPt := FDescription.FontSize;
        if LDescPt <= 0 then
        begin
          LDescPt := CDescFontSize;
        end;

        var LDescSize := RichTextSize(FDescription.Text, 0,
          RichTextStyle(Theme('content.desc.fg'), SLang('system.font'), LDescPt,
            SLang('system.font.mono')), CurrentPPI);
        LDescH := LDescSize.cy;
      end;

      { 제목 바(LTitleBandH) 아래로 Gap + 설명영역 + 하단 패딩 — 설명이 바에 겹쳐 잘리지 않게 한다. }
      Result := Result + LGap + LDescH + LBottomPad;
    end;
  finally
    MeasureEnd;
  end;
end;

function TContentPanel.CalcFooterHeight: Integer;
begin
  { 본문을 접으면 푸터도 함께 사라진다 — 제목 줄만 남는 것이 ccmBody 의 정의다. }
  if BodyCollapsed then
  begin
    Result := 0;
    Exit;
  end;

  if FFooter.Visible and (FFooter.Height > 0) then
  begin
    Result := MulDiv(FFooter.Height, CurrentPPI, 96);
  end
  else
  begin
    Result := 0;
  end;
end;

function TContentPanel.FooterRect: TRect;
begin
  { 보더 두께만큼 인셋한 하단 스트립. AdjustClientRect 가 예약한 영역과 동일 위치. }
  var LBT := BorderThickness;
  Result := Rect(LBT, ClientHeight - LBT - FCalcFooterHeight, ClientWidth - LBT, ClientHeight - LBT);
end;

function TContentPanel.CanAnimateCollapse: Boolean;
begin
  { AnimateCollapse=False, 로딩 중(DFM 스트리밍), 핸들 미할당(아직 화면에 붙지 않은 동적 컨트롤)
    이면 애니메이션 없이 즉시 전환한다. }
  Result := FAnimateCollapse and HandleAllocated and not (csLoading in ComponentState);
end;

procedure TContentPanel.ChangeScale(M, D: Integer; isDpiChange: Boolean);
begin
  { FCalcHeaderHeight 는 CalcHeaderHeight 가 반환하는 물리 px 캐시 — 새 PPI 로 재측정해야
    한다(HeaderHeight 는 96DPI 논리값 보관이라 그 자체는 재계산 불필요). inherited 로 base
    DPI 스케일(테두리/폰트 등)이 먼저 반영된 뒤 UpdateHeaderLayout 으로 재측정한다. }
  inherited;

  UpdateHeaderLayout;
end;

procedure TContentPanel.DoCollapsedChange;
begin
  if Assigned(FOnCollapsedChange) then
  begin
    FOnCollapsedChange(Self);
  end;
end;

function TContentPanel.AddHeaderButton(const AIconName: string; AOnClick: TNotifyEvent;
  const AHint: string): Integer;
begin
  Result := -1;
  if AIconName = '' then
  begin
    Exit;
  end;

  var LBtn: TContentHeaderButton;
  LBtn.IconName := AIconName;
  LBtn.Hint := AHint;
  LBtn.OnClick := AOnClick;

  FHeaderButtons := FHeaderButtons + [LBtn];
  Result := High(FHeaderButtons);
  UpdateTabStop;
  Invalidate;
end;

procedure TContentPanel.SetHeaderButton(AIndex: Integer; const AIconName: string;
  const AHint: string);
begin
  if (AIndex < 0) or (AIndex > High(FHeaderButtons)) then
  begin
    Exit;
  end;

  if (FHeaderButtons[AIndex].IconName = AIconName)
    and (FHeaderButtons[AIndex].Hint = AHint) then
  begin
    Exit;
  end;

  FHeaderButtons[AIndex].IconName := AIconName;
  FHeaderButtons[AIndex].Hint := AHint;
  Invalidate;
end;

procedure TContentPanel.ClearHeaderButtons;
begin
  if Length(FHeaderButtons) = 0 then
  begin
    Exit;
  end;

  FHeaderButtons := nil;
  FHotHeaderButton := -1;
  UpdateTabStop;
  Invalidate;
end;

function TContentPanel.HeaderButtonTotal: Integer;
begin
  Result := Length(FHeaderButtons);
  if FShowCloseButton then
  begin
    Inc(Result);
  end;
end;

function TContentPanel.HeaderButtonAt(AIndex: Integer): TContentHeaderButton;
begin
  { 닫기 버튼은 목록에 담지 않고 0 번 자리를 빌려 쓴다 — 켜고 끄는 것이 프로퍼티 하나라
    목록에 넣었다 뺐다 하면 사용자 버튼 인덱스가 따라 흔들린다. }
  if FShowCloseButton then
  begin
    if AIndex = 0 then
    begin
      Result.IconName := 'close';
      Result.Hint := '';
      Result.OnClick := DoCloseClick;
      Exit;
    end;

    Dec(AIndex);
  end;

  Result := FHeaderButtons[AIndex];
end;

function TContentPanel.HeaderButtonRect(AIndex: Integer): TRect;
begin
  var LPadH := MulDiv(CPadH, CurrentPPI, 96);
  var LSize := MulDiv(CHdrBtnSize, CurrentPPI, 96);
  var LGap := MulDiv(CHdrBtnGap, CurrentPPI, 96);

  { 오른쪽 끝에서 시작해 접기 버튼 자리를 먼저 비운다 — 왼쪽에 선 토글은 비울 것이 없다. }
  var LRight := ClientWidth - LPadH;
  if ShowCollapseToggle and not ToggleOnLeft then
  begin
    Dec(LRight, MulDiv(FToggle.Size, CurrentPPI, 96) + LGap);
  end;

  Dec(LRight, AIndex * (LSize + LGap));

  var LTop := (FCalcTitleStripHeight - LSize) div 2;
  if LTop < 0 then
  begin
    LTop := 0;
  end;

  Result := Rect(LRight - LSize, LTop, LRight, LTop + LSize);
end;

function TContentPanel.HeaderButtonsLeft: Integer;
begin
  var LCount := HeaderButtonTotal;
  if LCount = 0 then
  begin
    Result := ClientWidth;
    Exit;
  end;

  Result := HeaderButtonRect(LCount - 1).Left;
end;

function TContentPanel.HeaderButtonIndexAt(AX, AY: Integer): Integer;
begin
  for var I := 0 to HeaderButtonTotal - 1 do
  begin
    if PtInRect(HeaderButtonRect(I), Point(AX, AY)) then
    begin
      Result := I;
      Exit;
    end;
  end;

  Result := -1;
end;

function TContentPanel.FocusSlotCount: Integer;
begin
  { 시각 순서(왼→오)는 「헤더 버튼 역순 → 접기 버튼」이다 — 버튼이 오른쪽 끝에서 0번부터
    왼쪽으로 붙기 때문이다(HeaderButtonRect). 화살표가 화면과 같은 방향으로 움직이게 하려면
    이 순서를 슬롯으로 삼아야 한다. }
  Result := HeaderButtonTotal;
  if ShowCollapseToggle then
  begin
    Inc(Result);
  end;
end;

function TContentPanel.FocusSlotButton(ASlot: Integer): Integer;
begin
  var LTotal := HeaderButtonTotal;
  if ASlot >= LTotal then
  begin
    Result := -1;   { 맨 오른쪽 슬롯 = 접기 버튼 }
    Exit;
  end;

  Result := LTotal - 1 - ASlot;
end;

function TContentPanel.FocusSlot: Integer;
begin
  Result := FFocusSlot;
  if Result >= 0 then
  begin
    Exit;
  end;

  { 아직 화살표를 누르지 않았으면 접기 버튼이 기본 자리다 — Enter 의 기본 동작이 접기이므로
    표시도 거기 있어야 한다. 접을 것이 없으면 기본 자리를 두지 않는다(-1). }
  if ShowCollapseToggle then
  begin
    Result := FocusSlotCount - 1;
  end;
end;

procedure TContentPanel.ActivateFocusSlot;
begin
  var LSlot := FocusSlot;
  if (LSlot < 0) or (LSlot >= FocusSlotCount) then
  begin
    Exit;
  end;

  var LBtn := FocusSlotButton(LSlot);
  if LBtn < 0 then
  begin
    Collapsed := not FCollapsed;

    Exit;
  end;

  var LInfo := HeaderButtonAt(LBtn);
  if Assigned(LInfo.OnClick) then
  begin
    LInfo.OnClick(Self);
  end;
end;

procedure TContentPanel.UpdateTabStop;
begin
  var LCount := FocusSlotCount;

  { 버튼이 줄어 커서가 범위 밖이 되면 기본 자리로 되돌린다. }
  if FFocusSlot >= LCount then
  begin
    FFocusSlot := -1;
  end;

  { 로드 중에는 미룬다 — Loaded 가 마지막에 한 번 정한다(그쪽 주석 참조). }
  if csLoading in ComponentState then
  begin
    Exit;
  end;

  { 주의: 조작할 것이 하나도 없으면(접기 불가 + 헤더 버튼 없음) 탭 스톱이 되지 않는다 —
    아무 일도 못 하는 자리에 Tab 이 한 번 서는 것은 도움이 아니라 방해다. }
  TabStop := LCount > 0;
end;

procedure TContentPanel.Loaded;
begin
  inherited;

  UpdateTabStop;
end;

function TContentPanel.WantKeyDlgCode: Word;
begin
  Result := inherited WantKeyDlgCode or DLGC_WANTARROWS;
end;

procedure TContentPanel.KeyDown(var AKey: Word; AShift: TShiftState);
begin
  inherited;

  var LCount := FocusSlotCount;
  if not Enabled or (LCount = 0) then
  begin
    Exit;
  end;

  { 주의: 키를 썼으니 이제부터 커서를 보여 준다 — 그러지 않으면 탭으로 들어와도 <b>어디에 서
    있는지</b> 알 길이 없다(ShowFocusCues 참조). }
  if not FKeyboardUsed then
  begin
    FKeyboardUsed := True;
    Invalidate;
  end;

  case AKey of
    VK_LEFT, VK_RIGHT:
      begin
        var LDelta := 1;
        if AKey = VK_LEFT then
        begin
          LDelta := -1;
        end;

        var LSlot := FocusSlot;
        if LSlot < 0 then
        begin
          LSlot := LCount - 1;   { 기본 자리가 없으면 오른쪽 끝에서 출발한다 }
        end
        else
        begin
          LSlot := (LSlot + LDelta + LCount) mod LCount;
        end;

        FFocusSlot := LSlot;
        Invalidate;
        AKey := 0;
      end;

    VK_RETURN, VK_SPACE:
      begin
        ActivateFocusSlot;
        AKey := 0;
      end;
  end;
end;

procedure TContentPanel.PaintHeaderButtons(AD2D: TD2DCanvas);
begin
  var LCount := HeaderButtonTotal;
  if LCount = 0 then
  begin
    Exit;
  end;

  var LIconSize := MulDiv(CHdrBtnIcon, CurrentPPI, 96);

  { 키보드 커서가 선 헤더 버튼(접기 버튼 자리면 -1). 포커스가 없으면 그리지 않는다. }
  var LFocusBtn := -1;
  if ShowFocusCues then
  begin
    var LSlot := FocusSlot;
    if LSlot >= 0 then
    begin
      LFocusBtn := FocusSlotButton(LSlot);
    end;
  end;

  var LFg := TitleFgColor;

  for var I := 0 to LCount - 1 do
  begin
    var LRect := HeaderButtonRect(I);

    { 주의: <b>호버 바탕은 <u>글자색을 옅게 깔아</u> 만든다</b>. <c>Theme('control.hover')</c> 는
      밝은 테마에서 제목 줄의 바탕(<c>panel.bg</c>)과 <b>같은 #F3F3F3</b> 이라 칠해도 아무
      변화가 없다.
      주의: 글자색에서 뽑으면 <b>어느 테마에서든</b> 바탕과 갈린다 — 글자가 보이는 색이면
      그 색을 옅게 깐 것도 보인다. }
    if I = FHotHeaderButton then
    begin
      AD2D.FillRoundRect(LRect, MulDiv(4, CurrentPPI, 96), LFg, 0.12);
    end;

    var LBtn := HeaderButtonAt(I);
    SvgIcons.Draw(LBtn.IconName, AD2D,
      LRect.Left + (LRect.Width - LIconSize) div 2,
      LRect.Top + (LRect.Height - LIconSize) div 2,
      LIconSize, LFg);

    { 키보드 커서 — 마우스 호버(위 둥근 배경)와 뜻이 다르다. 호버는 "가리키는 중",
      커서는 "Enter 를 누르면 이것이 실행된다". }
    if I = LFocusBtn then
    begin
      AD2D.DrawFocusRect(LRect, LFg, 0.55);
    end;
  end;
end;

procedure TContentPanel.DoCloseClick(ASender: TObject);
begin
  if Assigned(FOnClose) then
  begin
    FOnClose(Self);
    Exit;
  end;

  { 핸들러가 없으면 스스로 숨는다 — 「닫기」라고 그려 놓고 안 닫히는 것보다 낫다. }
  Visible := False;
end;

procedure TContentPanel.SetShowCloseButton(AValue: Boolean);
begin
  if FShowCloseButton = AValue then
  begin
    Exit;
  end;

  FShowCloseButton := AValue;
  FHotHeaderButton := -1;
  UpdateTabStop;
  Invalidate;
end;

procedure TContentPanel.MouseMove(AShift: TShiftState; AX, AY: Integer);
begin
  inherited;

  var LHot := HeaderButtonIndexAt(AX, AY);
  if LHot = FHotHeaderButton then
  begin
    Exit;
  end;

  FHotHeaderButton := LHot;

  { 힌트는 올라간 버튼의 것으로 갈아 끼운다 — 없으면 비워 뜨지 않게 한다 }
  var LNewHint := '';
  if LHot >= 0 then
  begin
    LNewHint := HeaderButtonAt(LHot).Hint;
  end;

  { 주의: 버튼 밖으로 나가면 <b>비운다</b> — 주석은 그렇게 적혀 있었지만 코드가 그러지 않아
    직전 버튼의 힌트가 남았다. }
  if Hint <> LNewHint then
  begin
    Hint := LNewHint;
    ShowHint := LNewHint <> '';

    { 주의: 떠 있던(또는 뜨기를 기다리던) 힌트를 접는다. Hint 만 갈아 끼우면 VCL 은 같은
      컨트롤 위라 보아 새 문구로 다시 띄우지 않는다 — 옆 버튼으로 옮겨도 힌트가 안 뜨거나
      한참 뒤에 뜨던 원인이다(Vcl.Scheduler 에서 고친 것과 같은 결함). }
    Application.CancelHint;
  end;

  Invalidate;
end;

procedure TContentPanel.CMMouseLeave(var AMsg: TMessage);
begin
  inherited;

  if FHotHeaderButton >= 0 then
  begin
    FHotHeaderButton := -1;
    Invalidate;
  end;
end;

function TContentPanel.HeaderToggleRect: TRect;
begin
  var LPadH := MulDiv(CPadH, CurrentPPI, 96);
  var LToggleSize := MulDiv(FToggle.Size, CurrentPPI, 96);
  var LToggleTop := (FCalcTitleStripHeight - LToggleSize) div 2;

  if FToggle.Position = ctpLeft then
  begin
    Result := Rect(LPadH, LToggleTop, LPadH + LToggleSize, LToggleTop + LToggleSize);

    Exit;
  end;

  Result := Rect(
    ClientWidth - LPadH - LToggleSize,
    LToggleTop,
    ClientWidth - LPadH,
    LToggleTop + LToggleSize);
end;

procedure TContentPanel.MouseDown(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer);
begin
  inherited;

  { 주의: 마우스로 짚었다 — 포커스가 와도 점선 테두리는 그리지 않는다(ShowFocusCues 참조). }
  if FKeyboardUsed then
  begin
    FKeyboardUsed := False;
    Invalidate;
  end;

  { 접기 버튼 히트 사각형 안을 클릭했을 때만 토글 — 헤더의 다른 영역 클릭은 무시한다.
    버튼은 PaintHeader 의 LShowToggle(FCollapsible and (FDescription <> '')) 조건에서만 그려지므로
    히트 판정도 동일 게이트를 적용해, 버튼이 없는 제목 전용 패널에서 조용히 토글되는 것을 막는다. }
  if AButton <> mbLeft then
  begin
    Exit;
  end;

  { 헤더 버튼이 먼저다 — 접기 버튼과 자리가 겹치지 않지만, 순서를 정해 두어야 나중에
    간격이 바뀌어도 두 판정이 동시에 성립하는 일이 없다. }
  var LBtn := HeaderButtonIndexAt(AX, AY);
  if LBtn >= 0 then
  begin
    { 마우스로 만진 자리가 곧 키보드 커서가 된다 — 이어서 화살표를 눌렀을 때 엉뚱한 데서
      출발하지 않게(Vcl.ButtonGroup 과 같은 규칙). }
    FFocusSlot := HeaderButtonTotal - 1 - LBtn;

    var LInfo := HeaderButtonAt(LBtn);
    if Assigned(LInfo.OnClick) then
    begin
      LInfo.OnClick(Self);
    end;

    Exit;
  end;

  if not ShowCollapseToggle then
  begin
    Exit;
  end;

  { 주의: <b>화살표가 제목 앞에 서면 제목 줄 <u>전체</u>가 토글이다.</b> 그 배치는 「구역 머리」의
    모양이고(파일 트리·VS Code 의 접이식 구역), 그 관례에서 사람은 <b>이름을 누른다</b> —
    9px 짜리 화살표를 정확히 겨누게 하면 줄이 죽은 것으로 읽힌다. 오른쪽에 선 토글은
    그대로 둔다: 그 자리는 명령 단추들과 한 줄이라 제목까지 누름 판정에 넣으면
    「제목을 눌렀는데 접혔다」가 된다. }
  if ToggleOnLeft and (AY < FCalcTitleStripHeight) then
  begin
    FFocusSlot := FocusSlotCount - 1;
    Collapsed := not FCollapsed;

    Exit;
  end;

  if PtInRect(HeaderToggleRect, Point(AX, AY)) then
  begin
    FFocusSlot := FocusSlotCount - 1;
    Collapsed := not FCollapsed;
  end;
end;

procedure TContentPanel.Notification(AComponent: TComponent; Operation: TOperation);
begin
  inherited;

  { 호스팅 중인 콘텐츠/푸터 컨트롤이 외부에서 해제되면 dangling 참조를 끊는다(수명은 호출측 소유). }
  if Operation = opRemove then
  begin
    if AComponent = FContentControl then
    begin
      FContentControl := nil;
    end;

    if AComponent = FFooterControl then
    begin
      FFooterControl := nil;
    end;

    if AComponent = FHeaderControl then
    begin
      FHeaderControl := nil;
    end;
  end;
end;

procedure TContentPanel.DoPaintD2D(ACanvas: TD2DCanvas);
begin
  { TCustomContainer.Paint(배경/테두리) 와 헤더/푸터 렌더를 같은 BeginDraw/EndDraw 구간에
    이어 그려야 하므로 inherited 대신 동일 로직을 직접 수행한다. }

  DrawContainerFrame(D2D);
  PaintHeader(D2D);
  PaintFooter(D2D);
end;

procedure TContentPanel.PaintHeader(AD2D: TD2DCanvas);
begin
  var LPadH := MulDiv(CPadH, CurrentPPI, 96);
  var LBottomPad := MulDiv(CBottomPad, CurrentPPI, 96);
  var LGap := MulDiv(CGap, CurrentPPI, 96);
  var LIconSize := MulDiv(CIconSize, CurrentPPI, 96);
  var LIconGap := MulDiv(CIconGap, CurrentPPI, 96);

  { 색 해석 — FTitle.Color/BgColor(프로퍼티, B 축) 우선. clNone 이면 ::header 오버레이
    (스타일시트 미지정 시 기존 content.title.fg/bg 폴백 그대로 = 회귀 0).
    주의: 해석은 TitleFgColor·TitleBarBgColor 안에 있다 — 헤더 단추가 같은 값을 읽어야 한다. }
  var LTitleFg := TitleFgColor;
  var LTitleBg := TitleBarBgColor;

  { 제목 폰트로 라인 높이 산출 — 아이콘/제목 세로 배치 기준 }
  AD2D.SetFont(Font.Name, Font.Size, FTitle.Bold);
  var LTitleLineH := AD2D.TextHeight('Ag');

  { 제목 바 세로 위치 — 제목 밴드(FCalcTitleStripHeight) 내 중앙 정렬. Title.Height 미설정 시
    (밴드=TopPad+제목줄+BottomPad) 중앙정렬 결과가 기존 TopPad 배치와 동일하다. }
  var LTitleBandH := FCalcTitleStripHeight;
  var LTitleY := (LTitleBandH - LTitleLineH) div 2;
  if LTitleY < 0 then
  begin
    LTitleY := 0;
  end;

  { 테두리/모서리를 침범하지 않도록 두께만큼 인셋해 배경을 채운다. }
  var LBT := BorderThickness;

  { 제목 바 배경(clNone→테마 토큰). 접힘 시 헤더 전체가 제목 밴드라 바가 헤더를 채운다.
    Shape=chsRoundTop 이면 상단 좌우를 Border.CornerRadius 로 둥글게 — 라운드 사각으로 채운 뒤
    아래쪽 radius 구간을 같은 색 사각으로 덮어 하단 모서리만 각지게 만든다. }
  var LBarRect := Rect(LBT, LBT, ClientWidth - LBT, LTitleBandH);
  var LTitleRadius := 0;
  if FTitle.Shape = chsRoundTop then
  begin
    LTitleRadius := MulDiv(Border.CornerRadius, CurrentPPI, 96);
  end;

  { 주의: <c>Transparent</c> 면 띠를 칠하지 않는다 — 컨테이너 배경이 그대로 보인다. }
  if not FTitle.Transparent then
  begin
    if LTitleRadius > 0 then
    begin
      AD2D.FillRoundRect(LBarRect, LTitleRadius, LTitleBg);
      if LBarRect.Bottom - LTitleRadius > LBarRect.Top then
      begin
        AD2D.FillRect(Rect(LBarRect.Left, LBarRect.Bottom - LTitleRadius, LBarRect.Right, LBarRect.Bottom), LTitleBg);
      end;
    end
    else
    begin
      AD2D.FillRect(LBarRect, LTitleBg);
    end;
  end;

  { 설명 영역 배경(옵션, clNone 이면 미채움) — 제목 바 아래~헤더 하단, 설명이 펼쳐질 때만. }
  if (FDescription.BgColor <> clNone) and (FDescription.Text <> '') and (FAnimProgress > 0) then
  begin
    AD2D.FillRect(Rect(LBT, LTitleBandH, ClientWidth - LBT, FCalcHeaderHeight - LBT), FDescription.BgColor);
  end;

  { 아이콘 — 좌측, 제목 라인 세로 중앙 정렬 }
  var LContentLeft := LPadH;

  { 주의: 접기 화살표가 왼쪽에 서면 <b>아이콘보다 앞</b>이다 — 화살표·아이콘·제목 차례로 읽힌다. }
  if ToggleOnLeft then
  begin
    LContentLeft := HeaderToggleRect.Right + MulDiv(CHdrBtnGap, CurrentPPI, 96);
  end;

  if FIconName <> '' then
  begin
    var LIconY := LTitleY + (LTitleLineH - LIconSize) div 2;
    SvgIcons.Draw(FIconName, AD2D, LContentLeft, LIconY, LIconSize, LTitleFg);
    Inc(LContentLeft, LIconSize + LIconGap);
  end;

  { 접기 버튼 — Collapsible 이고 설명이 있을 때만 표시(제목 폭 계산에 반영).
    왼쪽에 선 토글은 위에서 이미 LContentLeft 를 밀었으므로 오른쪽에서 뺄 것이 없다. }
  var LShowToggle := ShowCollapseToggle;
  var LContentRight := ClientWidth - LPadH;
  if LShowToggle and not ToggleOnLeft then
  begin
    LContentRight := HeaderToggleRect.Left - LPadH;
  end;

  { 헤더 버튼이 있으면 제목은 그 왼쪽에서 끊는다 — 아니면 말줄임이 버튼 밑으로 파고든다 }
  if HeaderButtonTotal > 0 then
  begin
    LContentRight := HeaderButtonsLeft - LPadH;
  end;

  { 제목 줄 자식(HeaderContent)도 같다 — 배치와 같은 사각형을 읽어 제목을 그 왼쪽에서 끊는다. }
  if Assigned(FHeaderControl) and FHeaderControl.Visible then
  begin
    LContentRight := HeaderContentRect.Left - LPadH;
  end;

  { 제목 — 아이콘 우측~접기버튼 좌측 폭에서 1줄 말줄임 }
  if FTitle.Text <> '' then
  begin
    var LTitleRect := Rect(LContentLeft, LTitleY, LContentRight, LTitleY + LTitleLineH);
    AD2D.DrawTextRect(LTitleRect, FTitle.Text, taLeftJustify, LTitleFg, 1.0, 0, True);
  end;

  AD2D.SetFont(Font.Name, Font.Size);

  { 접기 버튼 인디케이터 — 원형 chevron 공유 헬퍼(DrawExpandToggle). 제목 바 위라 제목색으로 그린다. }
  if LShowToggle then
  begin
    { 색은 Toggle.Color 우선(clNone 이면 제목 글자색), 글리프 종류는 Toggle.Kind.
      주의: DrawExpandToggle 은 egkDefault 를 전역 기본으로 해석하므로 그대로 넘기면 된다. }
    var LToggleCol := FToggle.Color;
    if LToggleCol = clNone then
    begin
      LToggleCol := LTitleFg;
    end;

    TGlyphs.DrawExpand(AD2D, HeaderToggleRect, not FCollapsed, False,
      CurrentPPI, FToggle.Kind, LToggleCol);

    { 키보드 커서가 접기 버튼에 서 있을 때(FocusSlotButton 이 -1) 그린다. }
    if ShowFocusCues and (FocusSlot >= 0) and (FocusSlotButton(FocusSlot) < 0) then
    begin
      AD2D.DrawFocusRect(HeaderToggleRect, LToggleCol, 0.55);
    end;
  end;

  { 헤더 버튼(닫기 + 사용자) — 접기 버튼 왼쪽에 이어 붙는다 }
  PaintHeaderButtons(AD2D);

  { 설명(HTML) — FAnimProgress>0(펼침 방향으로 진행 중이거나 완전 펼침)일 때만 그린다.
    트윈 도중에는 FCalcHeaderHeight 가 이미 보간된 값이므로 자연스럽게 부분 노출된다. }
  if (FDescription.Text <> '') and (FAnimProgress > 0) then
  begin
    var LDescFg := FDescription.Color;
    if LDescFg = clNone then
    begin
      ResolveStyleColor(ResolvedPartStyle('description', ssNormal).Fg, Theme('content.desc.fg'), LDescFg);
    end;

    var LDescPt := FDescription.FontSize;
    if LDescPt <= 0 then
    begin
      LDescPt := CDescFontSize;
    end;

    { 설명 영역은 제목 바(LTitleBandH) 아래로 Gap 만큼 띄운 위치에서 시작(바에 겹쳐 잘리지 않게).
      DrawHtmlSpans 는 단일 행이면 rect 안에서 세로 중앙정렬하므로, Description.Height 로 넓게
      예약된 영역에 그대로 넘기면 가운데로 뜬다 → 실측 높이만큼의 rect(상단 descTop 고정)를 넘겨
      상단 정렬시킨다. 하단은 예약 영역(헤더-BottomPad)으로 클램프한다. }
    var LDescTop := LTitleBandH + LGap;
    var LReservedBottom := FCalcHeaderHeight - LBottomPad;

    { 접힘 트윈 후반에는 FCalcHeaderHeight 가 제목 바 높이까지 줄어들어
      LReservedBottom 이 LDescTop 보다 작아진다. 그대로 두면 rect 가 뒤집혀
      설명 텍스트가 제목 아래에 겹쳐 보인다. 남는 높이가
      없으면 아예 그리지 않는다. }
    if LReservedBottom > LDescTop then
    begin
      var LDescStyle := RichTextStyle(LDescFg, SLang('system.font'), LDescPt,
        SLang('system.font.mono'));
      var LDescSize := RichTextSize(FDescription.Text, 0, LDescStyle, CurrentPPI);
      var LDescBottom := LDescTop + LDescSize.cy;
      if LDescBottom > LReservedBottom then
      begin
        LDescBottom := LReservedBottom;
      end;

      var LDescRect := Rect(LPadH, LDescTop, ClientWidth - LPadH, LDescBottom);

      var LRich := RichTextRenderer;
      if LRich <> nil then
      begin
        LRich.Draw(AD2D, FDescription.Text, LDescRect, LDescStyle);
      end;
    end;
  end;

  { 구분선 — 헤더 하단 }
  if FShowDivider then
  begin
    var LDividerColor: TColor;
    ResolveStyleColor(ResolvedPartStyle('separator', ssNormal).BorderColor, Theme('content.divider'), LDividerColor);
    AD2D.DrawHLine(0, ClientWidth, FCalcHeaderHeight - 1, LDividerColor);
  end;
end;

procedure TContentPanel.PaintFooter(AD2D: TD2DCanvas);
begin
  if FCalcFooterHeight <= 0 then
  begin
    Exit;
  end;

  var LRect := FooterRect;

  { 배경(clNone→::footer 오버레이, 기존 bg.secondary 폴백) + 상단 구분선.
    자식 컨트롤이 있으면 그 위를 자식이 덮는다. }
  var LFooterStyle := ResolvedPartStyle('footer', ssNormal);

  var LBg := FooterBarBgColor;

  { 하단 좌우 모서리를 컨테이너 Border.CornerRadius 로 둥글게 채운다.
    사각으로만 채우면 라운드 테두리 바깥의 모서리 삼각형까지 푸터색이 덮어
    좌하·우하 모서리의 둥근 테두리가 지워져 "모서리가 비어" 보인다.
    헤더의 chsRoundTop 처리와 대칭 — 라운드 사각으로 채운 뒤 위쪽 radius 구간을
    같은 색 사각으로 덮어 상단 모서리만 각지게 만든다. }
  var LRadius := MulDiv(Border.CornerRadius, CurrentPPI, 96);
  if (LRadius > 0) and Border.Visible then
  begin
    AD2D.FillRoundRect(LRect, LRadius, LBg);
    if LRect.Top + LRadius < LRect.Bottom then
    begin
      AD2D.FillRect(Rect(LRect.Left, LRect.Top, LRect.Right, LRect.Top + LRadius), LBg);
    end;
  end
  else
  begin
    AD2D.FillRect(LRect, LBg);
  end;

  var LFooterDivider: TColor;
  ResolveStyleColor(ResolvedPartStyle('separator', ssNormal).BorderColor, Theme('content.divider'), LFooterDivider);
  AD2D.DrawHLine(0, ClientWidth, LRect.Top, LFooterDivider);

  { 텍스트 — 자식(FooterControl)이 없고 Text 가 있을 때만. 좌우 패딩 인셋, 세로 중앙, Align 수평정렬. }
  if (FFooter.Text <> '') and not Assigned(FFooterControl) then
  begin
    var LPadH := MulDiv(CPadH, CurrentPPI, 96);
    var LFg := FFooter.Color;
    if LFg = clNone then
    begin
      ResolveStyleColor(LFooterStyle.Fg, Theme('content.desc.fg'), LFg);
    end;

    AD2D.SetFont(Font.Name, Font.Size);
    var LTextRect := Rect(LRect.Left + LPadH, LRect.Top, LRect.Right - LPadH, LRect.Bottom);
    AD2D.DrawTextRect(LTextRect, FFooter.Text, FFooter.Align, LFg, 1.0, 0, True);
  end;
end;

procedure TContentPanel.GetChildren(Proc: TGetChildProc; Root: TComponent);
begin
  { 패널에 직접 붙은 자식(HeaderContent/FooterContent 등)은 베이스가 넘긴다. }
  inherited GetChildren(Proc, Root);

  if not Assigned(FContent) then
  begin
    Exit;
  end;

  for var I := 0 to FContent.ControlCount - 1 do
  begin
    if FContent.Controls[I].Owner = Root then
    begin
      Proc(FContent.Controls[I]);
    end;
  end;
end;

function TContentPanel.TitleBarBgColor: TColor;
begin
  Result := FTitle.BgColor;
  if Result = clNone then
  begin
    ResolveStyleColor(ResolvedPartStyle('header', ssNormal).Bg, Theme('content.title.bg'), Result);
  end;
end;

function TContentPanel.TitleFgColor: TColor;
begin
  Result := FTitle.Color;
  if Result <> clNone then
  begin
    Exit;
  end;

  { 주의: <b>띠를 걷었으면 <c>::header</c> 오버레이도 <c>content.title.bg</c> 도 쓰지 않는다.</b>
    둘 다 <b>띠 위에 얹는</b> 전제로 고른 색이라 밝은 테마에서도 거의 흰색이다 — 배경 위에
    그러면 제목이 <b>보이지 않는다</b>(회색 위 회색).
    주의: <c>Theme('text')</c> 로 곧장 간다: 이때 제목은 본문과 같은 바탕 위의 글자다. }
  if FTitle.Transparent then
  begin
    Result := Theme('text');

    Exit;
  end;

  ResolveStyleColor(ResolvedPartStyle('header', ssNormal).Fg, Theme('content.title.fg'), Result);
end;

function TContentPanel.FooterBarBgColor: TColor;
begin
  Result := FFooter.BgColor;
  if Result = clNone then
  begin
    ResolveStyleColor(ResolvedPartStyle('footer', ssNormal).Bg, Theme('bg.secondary'), Result);
  end;
end;

function TContentPanel.PaintedBgColorAt(const ARect: TRect): TColor;
begin
  { 세로 가운데로 판정한다 — 제목 띠에 세로 가운데 정렬로 앉는 자식이 대부분이라
    위/아래 끝으로 재면 경계에서 답이 흔들린다. }
  var LY := (ARect.Top + ARect.Bottom) div 2;

  { 푸터 띠 — 아래에서부터 예약된 높이만큼. }
  if (FCalcFooterHeight > 0) and (LY >= ClientHeight - BorderThickness - FCalcFooterHeight) then
  begin
    Result := FooterBarBgColor;
    Exit;
  end;

  { 제목 띠 — 접혀 있으면 헤더 전체가 제목 띠다(FCalcTitleStripHeight 가 그것을 안다). }
  if LY < FCalcTitleStripHeight then
  begin
    Result := TitleBarBgColor;
    Exit;
  end;

  { 설명 영역 — 제목 띠 아래, 헤더 끝까지. 지정색이 없으면 아래 본문과 같은 색이다. }
  if (LY < FCalcHeaderHeight) and (FDescription.BgColor <> clNone) then
  begin
    Result := FDescription.BgColor;
    Exit;
  end;

  Result := PaintedBgColor;
end;

function TContentPanel.GetChildParent: TComponent;
begin
  if Assigned(FContent) then
  begin
    Result := FContent;
  end
  else
  begin
    Result := inherited GetChildParent;
  end;
end;

function TContentPanel.BodyCollapsed: Boolean;
begin
  Result := FCollapsed and (FCollapseMode = ccmBody);
end;

function TContentPanel.CollapsedTotalHeight: Integer;
begin
  { 제목 줄 + 비클라이언트 여백(테두리 등) — ClientHeight 가 0 이 되는 높이를 피한다. }
  Result := CalcHeaderHeight(True) + (Height - ClientHeight);
end;

procedure TContentPanel.ApplyBodyCollapse;
begin
  if csLoading in ComponentState then
  begin
    Exit;
  end;

  if FCollapsed then
  begin
    { 펼침 높이는 접기 <b>직전</b> 값이다 — 두 번 접어도 처음 값을 잃지 않도록 한 번만 적는다. }
    if FExpandedHeight <= 0 then
    begin
      FExpandedHeight := Height;
    end;

    var LTarget := CollapsedTotalHeight;
    if CanAnimateCollapse then
    begin
      var LFrom := Height;
      TAnimate.Run(Self, 160, ekOutCubic,
        procedure(AEased: Single)
        begin
          Height := LFrom + Round(AEased * (LTarget - LFrom));
        end,
        procedure
        begin
          Height := LTarget;
        end);
    end
    else
    begin
      Height := LTarget;
    end;
  end
  else
  begin
    if FExpandedHeight <= 0 then
    begin
      Exit;
    end;

    var LTarget := FExpandedHeight;
    FExpandedHeight := 0;

    if CanAnimateCollapse then
    begin
      var LFrom := Height;
      TAnimate.Run(Self, 160, ekOutCubic,
        procedure(AEased: Single)
        begin
          Height := LFrom + Round(AEased * (LTarget - LFrom));
        end,
        procedure
        begin
          Height := LTarget;
        end);
    end
    else
    begin
      Height := LTarget;
    end;
  end;
end;

function TContentPanel.ShowCollapseToggle: Boolean;
begin
  if not FCollapsible then
  begin
    Exit(False);
  end;

  { 본문을 접는 모드는 설명이 없어도 접을 것이 있다 — 그래서 설명 유무를 묻지 않는다. }
  Result := (FCollapseMode = ccmBody) or (FDescription.Text <> '');
end;

function TContentPanel.ToggleOnLeft: Boolean;
begin
  Result := ShowCollapseToggle and (FToggle.Position = ctpLeft);
end;

function TContentPanel.ShowFocusCues: Boolean;
begin
  Result := Focused and FKeyboardUsed;
end;

function TContentPanel.HeaderContentRect: TRect;
begin
  Result := Rect(0, 0, 0, 0);
  if not Assigned(FHeaderControl) then
  begin
    Exit;
  end;

  var LPadH := MulDiv(CPadH, CurrentPPI, 96);
  var LGap := MulDiv(CHdrBtnGap, CurrentPPI, 96);

  { 오른쪽 끝에서 접기 버튼 → 헤더 버튼 순으로 자리를 비운 다음이 이 자식의 오른쪽 끝이다.
    HeaderButtonRect 가 이미 토글 자리를 비우고 계산하므로 버튼이 있으면 그것만 보면 된다. }
  var LRight := ClientWidth - LPadH;
  if ShowCollapseToggle and not ToggleOnLeft then
  begin
    LRight := HeaderToggleRect.Left - LGap;
  end;

  if HeaderButtonTotal > 0 then
  begin
    LRight := HeaderButtonsLeft - LGap;
  end;

  var LTop := (FCalcTitleStripHeight - FHeaderControl.Height) div 2;
  if LTop < 0 then
  begin
    LTop := 0;
  end;

  Result := Rect(LRight - FHeaderControl.Width, LTop, LRight, LTop + FHeaderControl.Height);
end;

procedure TContentPanel.PositionHeaderControl;
begin
  if not Assigned(FHeaderControl) then
  begin
    Exit;
  end;

  { 제목 줄은 접혀도 남는다 — 자식도 계속 보인다(푸터와 다른 점). }
  var LRect := HeaderContentRect;
  FHeaderControl.SetBounds(LRect.Left, LRect.Top, LRect.Width, LRect.Height);
  FHeaderControl.Visible := True;
end;

procedure TContentPanel.PositionFooterControl;
begin
  if not Assigned(FFooterControl) then
  begin
    Exit;
  end;

  { 푸터가 표시되고 텍스트가 비어 있을 때만 자식을 푸터 스트립에 배치한다(텍스트 우선). }
  if (FCalcFooterHeight > 0) and (FFooter.Text = '') then
  begin
    var LRect := FooterRect;
    FFooterControl.SetBounds(LRect.Left, LRect.Top, LRect.Width, LRect.Height);
    FFooterControl.Visible := True;
  end
  else
  begin
    FFooterControl.Visible := False;
  end;
end;

procedure TContentPanel.Resize;
begin
  inherited;

  { 폭이 바뀌면 설명(HTML) 줄바꿈이 달라져 헤더 높이도 달라질 수 있다 — 재측정 후 다시 그린다. }
  UpdateHeaderLayout;
end;

procedure TContentPanel.SetAnimateCollapse(AValue: Boolean);
begin
  FAnimateCollapse := AValue;
end;

procedure TContentPanel.SetCollapsed(AValue: Boolean);
begin
  if FCollapsed <> AValue then
  begin
    FCollapsed := AValue;

    { ccmBody 는 컨트롤 높이 자체를 바꾼다 — 헤더 트윈과 별개로 먼저 적용한다. }
    if FCollapseMode = ccmBody then
    begin
      ApplyBodyCollapse;
    end;

    if CanAnimateCollapse then
    begin
      StartCollapseAnim;
    end
    else
    begin
      UpdateHeaderLayout;
    end;

    DoCollapsedChange;
  end;
end;

procedure TContentPanel.SetCollapsible(AValue: Boolean);
begin
  if FCollapsible <> AValue then
  begin
    FCollapsible := AValue;
    UpdateHeaderLayout;
  end;
end;

procedure TContentPanel.SetContent(AControl: TWinControl);
begin
  { 같은 컨트롤 재설정은 무동작 — 불필요한 unparent/realign 방지. }
  if AControl = FContentControl then
  begin
    Exit;
  end;

  { 이전 콘텐츠는 부모에서만 떼어낸다(해제하지 않음 — 수명은 호출측 소유). }
  if Assigned(FContentControl) then
  begin
    FContentControl.RemoveFreeNotification(Self);
    FContentControl.Parent := nil;
    FContentControl.Visible := False;
  end;

  FContentControl := AControl;

  if Assigned(AControl) then
  begin
    { Parent 를 먼저 지정해 윈도우 핸들을 확보한 뒤 정렬/표시 속성을 적용한다. }
    AControl.Parent := FContent;
    AControl.Align := alClient;
    AControl.Visible := True;
    AControl.BringToFront;

    { 외부 해제 시 opRemove 통지를 받아 FContentControl 을 nil 로 되돌리기 위한 등록. }
    AControl.FreeNotification(Self);
  end;

  Realign;
  Invalidate;
end;

procedure TContentPanel.SetContentControl(AValue: TWinControl);
begin
  SetContent(AValue);
end;

procedure TContentPanel.SetDescription(AValue: TContentDesc);
begin
  { 서브객체는 Assign 으로 값 복사 — OnChanged(HeaderChanged) 경유로 레이아웃 갱신된다. }
  FDescription.Assign(AValue);
end;

procedure TContentPanel.SetToggle(AValue: TContentToggle);
begin
  FToggle.Assign(AValue);
end;

{$REGION 'TContentToggle'}
constructor TContentToggle.Create(AOwner: TPersistent);
begin
  inherited Create(AOwner);
  FColor := clNone;
  FKind := egkDefault;
  FPosition := ctpRight;
  FSize := 24;   { 기존 CToggleSize 와 같은 값 — 회귀 0 }
end;

procedure TContentToggle.Assign(ASource: TPersistent);
begin
  if ASource is TContentToggle then
  begin
    var LSrc := TContentToggle(ASource);
    FColor := LSrc.FColor;
    FKind := LSrc.FKind;
    FPosition := LSrc.FPosition;
    FSize := LSrc.FSize;
    Changed;
    Exit;
  end;

  inherited Assign(ASource);
end;

procedure TContentToggle.SetColor(const AValue: TColor);
begin
  if FColor <> AValue then
  begin
    FColor := AValue;
    Changed;
  end;
end;

procedure TContentToggle.SetKind(const AValue: TExpandGlyphKind);
begin
  if FKind <> AValue then
  begin
    FKind := AValue;
    Changed;
  end;
end;

procedure TContentToggle.SetPosition(const AValue: TContentTogglePos);
begin
  if FPosition <> AValue then
  begin
    FPosition := AValue;
    Changed;
  end;
end;

procedure TContentToggle.SetSize(const AValue: Integer);
begin
  var LNew := AValue;
  if LNew < 8 then
  begin
    LNew := 8;
  end;

  if FSize <> LNew then
  begin
    FSize := LNew;
    Changed;
  end;
end;
{$ENDREGION}

procedure TContentPanel.SetFooter(AValue: TContentFooter);
begin
  { 서브객체는 Assign 으로 값 복사 — OnChanged(HeaderChanged) 경유로 레이아웃 갱신된다. }
  FFooter.Assign(AValue);
end;

procedure TContentPanel.SetFooterContent(AValue: TWinControl);
begin
  { 같은 컨트롤 재설정은 무동작. }
  if AValue = FFooterControl then
  begin
    Exit;
  end;

  { 이전 푸터 자식은 부모에서만 떼어낸다(해제하지 않음 — 수명은 호출측 소유). }
  if Assigned(FFooterControl) then
  begin
    FFooterControl.RemoveFreeNotification(Self);
    FFooterControl.Parent := nil;
    FFooterControl.Visible := False;
  end;

  FFooterControl := AValue;

  if Assigned(AValue) then
  begin
    { Parent 를 먼저 지정해 윈도우 핸들을 확보한 뒤 위치/표시를 적용한다(푸터 스트립은 alClient
      가 아니라 수동 배치이므로 Align 은 alNone 유지). }
    AValue.Parent := Self;
    AValue.FreeNotification(Self);
  end;

  PositionFooterControl;
  Invalidate;
end;

procedure TContentPanel.SetCollapseMode(AValue: TContentCollapseMode);
begin
  if FCollapseMode <> AValue then
  begin
    FCollapseMode := AValue;

    { 모드를 바꾸면 이미 접혀 있던 상태의 뜻도 바뀐다 — 그 자리에서 새 뜻으로 맞춘다. }
    if FCollapsed then
    begin
      if AValue = ccmBody then
      begin
        ApplyBodyCollapse;
      end
      else
      if FExpandedHeight > 0 then
      begin
        Height := FExpandedHeight;
        FExpandedHeight := 0;
      end;
    end;

    UpdateHeaderLayout;
  end;
end;

procedure TContentPanel.SetHeaderContent(AValue: TWinControl);
begin
  { 같은 컨트롤 재설정은 무동작. }
  if AValue = FHeaderControl then
  begin
    Exit;
  end;

  { 이전 자식은 부모에서만 떼어낸다(해제하지 않음 — 수명은 호출측 소유). }
  if Assigned(FHeaderControl) then
  begin
    FHeaderControl.RemoveFreeNotification(Self);
    FHeaderControl.Parent := nil;
    FHeaderControl.Visible := False;
  end;

  FHeaderControl := AValue;

  if Assigned(AValue) then
  begin
    { Parent 를 먼저 지정해 윈도우 핸들을 확보한 뒤 위치를 적용한다. }
    AValue.Parent := Self;
    AValue.FreeNotification(Self);
  end;

  PositionHeaderControl;
  Invalidate;
end;

procedure TContentPanel.SetHeaderHeight(AValue: Integer);
begin
  if AValue < 0 then
  begin
    AValue := 0;
  end;

  if FHeaderHeight <> AValue then
  begin
    FHeaderHeight := AValue;
    UpdateHeaderLayout;
  end;
end;

procedure TContentPanel.SetIconName(const AValue: string);
begin
  if FIconName <> AValue then
  begin
    FIconName := AValue;
    UpdateHeaderLayout;
  end;
end;

procedure TContentPanel.SetShowDivider(AValue: Boolean);
begin
  if FShowDivider <> AValue then
  begin
    FShowDivider := AValue;
    UpdateHeaderLayout;
  end;
end;

procedure TContentPanel.SetTitle(AValue: TContentTitle);
begin
  { 서브객체는 Assign 으로 값 복사 — OnChanged(HeaderChanged) 경유로 레이아웃 갱신된다. }
  FTitle.Assign(AValue);
end;

function TContentPanel.IsColorStored: Boolean;
begin
  Result := PlainColor <> Theme('content.bg');
end;

procedure TContentPanel.ThemeChanged;
begin
  GiveColor(Theme('content.bg'));

  inherited;
end;

function TContentPanel.UIAExpanded: Boolean;
begin
  { 펼침 = 접히지 않은 상태 }
  Result := not FCollapsed;
end;

procedure TContentPanel.UIAExpandSelf(const AExpand: Boolean);
begin
  { 헤더 접기버튼 클릭(MouseDown)과 동일한 게이트 — 설명이 없으면 접기 버튼 자체가 그려지지 않고
    클릭도 무시되므로 UIA 경유 토글도 동일하게 무동작 처리한다. Collapsed 세터 경유(레이아웃 갱신
    + OnCollapsedChange 발생). }
  if not ShowCollapseToggle then
  begin
    Exit;
  end;

  Collapsed := not AExpand;
end;

function TContentPanel.UIAName: string;
begin
  Result := FTitle.Text;
  if Result = '' then
  begin
    Result := Hint;
  end;
  if Result = '' then
  begin
    Result := Name;
  end;
end;

function TContentPanel.UIAPatterns: TUIAPatterns;
begin
  { 접기 버튼이 실제로 표시·동작할 때만(PaintHeader/MouseDown 의 LShowToggle 게이트와 동일)
    ExpandCollapse 를 광고한다 — 설명이 없으면 접어도 시각적 변화가 없어 버튼 자체가 숨는다. }
  if ShowCollapseToggle then
  begin
    Exit([upExpandCollapse]);
  end;

  Result := [];
end;

function TContentPanel.UIARole: TUIARole;
begin
  Result := urGroup;
end;

function TContentPanel.UIAValue: string;
begin
  { 설명(HTML)에서 태그를 제거한 평문을 UIA Value 로 노출한다 — HtmlTextParse 가 이미
    스팬 단위로 태그를 걷어낸 Text 를 돌려주므로 그대로 이어붙이면 된다. }
  if FDescription.Text = '' then
  begin
    Result := '';
    Exit;
  end;

  var LSpans := HtmlTextParse(FDescription.Text, clNone);
  var LBuilder := TStringBuilder.Create;
  try
    for var LSpan in LSpans do
    begin
      if LSpan.HRule then
      begin
        Continue;
      end;

      if (LBuilder.Length > 0) and LSpan.NewLine then
      begin
        LBuilder.Append(' ');
      end;

      LBuilder.Append(LSpan.Text);
    end;

    Result := LBuilder.ToString.Trim;
  finally
    LBuilder.Free;
  end;
end;

procedure TContentPanel.UpdateHeaderLayout;
begin
  { 애니메이션 여부와 무관하게 진행률을 최종 상태와 동기화 — 이후 애니메이션이 시작될 때
    시작 진행률(LStartProgress)이 항상 실제 시각 상태와 일치하도록 보장한다. }
  if FCollapsed then
    FAnimProgress := 0
  else
    FAnimProgress := 1;

  FCalcHeaderHeight := CalcHeaderHeight(FCollapsed);
  FCalcTitleStripHeight := CalcHeaderHeight(True);   // 제목 줄 높이(접힘 기준) — 토글 버튼 정렬용
  FCalcFooterHeight := CalcFooterHeight;             // 푸터 스트립 예약 높이
  UpdateTabStop;   // Collapsible·CollapseMode·Description.Text 가 바뀌면 조작 가능 여부도 바뀐다
  Realign;      // AdjustClientRect 를 다시 적용해 FContent 위치 갱신
  PositionFooterControl;   // 푸터 자식(있으면)을 새 스트립 위치로 재배치
  PositionHeaderControl;   // 제목 줄 자식(있으면)도 같은 시점에 재배치
  Invalidate;
end;

procedure TContentPanel.StartCollapseAnim;
var
  LStartProgress: Single;
  LCollapsedH: Integer;
  LExpandedH: Integer;
begin
  LStartProgress := FAnimProgress;
  LCollapsedH := CalcHeaderHeight(True);
  LExpandedH := CalcHeaderHeight(False);

  if FCollapsed then
    FAnimTarget := 0
  else
    FAnimTarget := 1;

  { 전역 엔진이 굴린다 — 컨트롤마다 타이머를 두지 않는다. }
  TAnimate.Run(Self, 160, ekOutCubic,
    procedure(AEased: Single)
    begin
      FAnimProgress := LStartProgress + AEased * (FAnimTarget - LStartProgress);
      FCalcHeaderHeight := LCollapsedH + Round(FAnimProgress * (LExpandedH - LCollapsedH));
      Realign;
      Invalidate;
    end,
    procedure
    begin
      { 최종 상태 확정 — 정확한 헤더 높이/레이아웃. }
      UpdateHeaderLayout;
    end);
end;

{$ENDREGION}

end.
