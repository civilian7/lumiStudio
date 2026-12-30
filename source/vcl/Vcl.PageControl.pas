/// <summary>
///   General-purpose page control. Provides a tab strip and an extensible toolbar.
/// </summary>
unit Vcl.PageControl;

interface

{$REGION 'uses'}
uses
  Vcl.ItemAction,
  Vcl.ActnList,
  Winapi.Messages,
  Winapi.Windows,

  System.SysUtils,
  System.Math,
  System.Classes,
  System.Types,
  System.Generics.Collections,
  System.UITypes,

  Vcl.WinControls,
  Vcl.WinForms,
  Vcl.Graphics,

  Vcl.Controls,
  Vcl.PropertyTypes,
  Vcl.TabMessages,      { TCM_HITTEST }
  Vcl.TabStyleRenderer,
  Vcl.Bar,
  Vcl.Bar.Popup,
  Vcl.Direct2D,
  Vcl.GhostWindow,
  Vcl.ImgList,
  Vcl.Panel,
  Vcl.ScrollController,
  Vcl.TabControl,
  Vcl.TabDocument,
  Vcl.Themes,
  Vcl.UIAProvider;
{$ENDREGION}

const
  { Re-exports enum members: so code using this unit need not use Vcl.TabStyleRenderer. }
  tsFlat      = Vcl.TabStyleRenderer.tsFlat;
  tsUnderline = Vcl.TabStyleRenderer.tsUnderline;
  tsRounded   = Vcl.TabStyleRenderer.tsRounded;
  tsCard      = Vcl.TabStyleRenderer.tsCard;
  tsPill      = Vcl.TabStyleRenderer.tsPill;
  tsButton    = Vcl.TabStyleRenderer.tsButton;
  tsNone      = Vcl.TabStyleRenderer.tsNone;
  tsTrapezoid = Vcl.TabStyleRenderer.tsTrapezoid;
  tsLine      = Vcl.TabStyleRenderer.tsLine;
  tsCompact   = Vcl.TabStyleRenderer.tsCompact;
  tsDock      = Vcl.TabStyleRenderer.tsDock;

  tpTop       = Vcl.TabStyleRenderer.tpTop;
  tpBottom    = Vcl.TabStyleRenderer.tpBottom;
  tpLeft      = Vcl.TabStyleRenderer.tpLeft;
  tpRight     = Vcl.TabStyleRenderer.tpRight;

type
  TPageControl = class;

  /// <summary>
  ///   Page control option
  /// </summary>
  TPageControlOption = (
    pcoAllowTabDrag,   /// Allows reordering tabs by drag and drop
    pcoAllowTabDetach  /// Allows dragging a tab out of the bar to detach it into a separate window (tear-off)
  );

  /// <summary>
  ///   Set of page control options
  /// </summary>
  TPageControlOptions = set of TPageControlOption;

  /// <summary>Which edge the tab bar is on.</summary>
  { Warning: the definition is in Vcl.TabStyleRenderer: TTabControl takes the same values. Only re-exported here
    (the members are in the const block above). }
  TTabPosition = Vcl.TabStyleRenderer.TTabPosition;

  /// <summary>From which side of the bar tabs are filled.</summary>
  TTabAlignment = (
    /// <summary>From the left (default).</summary>
    taTabLeft,
    /// <summary>Attached to the right end.</summary>
    taTabRight
  );

  /// <summary>
  ///   How tab scroll arrow buttons are displayed (dimmed or hidden).
  /// </summary>
  TTabScrollButtonMode = (
    /// <summary>Always takes its place; the direction that cannot scroll is dimmed (existing behavior).</summary>
    tsbAlways,
    /// <summary>Draws only the buttons for directions that can scroll (others are not drawn).</summary>
    tsbAuto,
    /// <summary>Draws no scroll buttons at all.</summary>
    tsbNever
  );

  /// <summary>On which side of the caption the tab icon is drawn.</summary>
  TTabIconPos = (
    tipLeft,
    tipRight
  );

  /// <summary>When the tab close (x) button is shown.</summary>
  TTabCloseStyle = (
    tcsNone,           /// No close button
    tcsAll,            /// Always (shown on all tabs)
    tcsActive,         /// Shown only on the active tab
    tcsActiveOrHover,  /// Shown on the active tab or the mouse-hovered tab
    /// <summary>Shown only on the tab under the mouse (even the active tab hides it before hover).</summary>
    /// <remarks>
    ///   Warning: <c>put it at the very end</c>: inserting it in the middle shifts existing ordinals, and integer values
    ///   in saved settings and the form file are <c>silently read as another style</c>.
    /// </remarks>
    tcsHover
  );

  /// <summary>
  ///   Tab rendering style
  /// </summary>
  { Warning: Vcl.TabStyleRenderer is the single source of the tab shape definitions: shared so that TTabSet and TTabControl
    use the same enum. Only re-exported here for existing code compatibility. }
  TTabStyle = Vcl.TabStyleRenderer.TTabStyle;

  /// <summary>
  ///   Bundles and manages tab-related options.
  /// </summary>
  TTabOptions = class(TProperty)
  private
    FAlignment: TTabAlignment;
    FBarHeight: Integer;
    FBaseLine: Boolean;
    FCloseSize: Integer;
    FCloseStyle: TTabCloseStyle;
    FCornerRadius: Integer;
    FIconPos: TTabIconPos;
    FIconSize: Integer;
    FInset: Integer;
    FMarginStart: Integer;
    FModifiedColor: TColor;
    FMaxWidth: Integer;
    FMinWidth: Integer;
    FOwner: TPageControl;
    FPadding: Integer;
    FPosition: TTabPosition;
    FShoulderWidth: Integer;
    FShowContextMenu: Boolean;
    FShowPreview: Boolean;
    FStyle: TTabStyle;

    procedure SetBarHeight(AValue: Integer);
    procedure SetModifiedColor(AValue: TColor);
    procedure SetBaseLine(AValue: Boolean);
    procedure SetCloseSize(AValue: Integer);
    procedure SetCornerRadius(AValue: Integer);
    procedure SetIconPos(AValue: TTabIconPos);
    procedure SetIconSize(AValue: Integer);
    procedure SetInset(AValue: Integer);
    procedure SetMarginStart(AValue: Integer);
    procedure SetMaxWidth(AValue: Integer);
    procedure SetMinWidth(AValue: Integer);
    procedure SetPadding(AValue: Integer);
    procedure SetPosition(AValue: TTabPosition);
    procedure SetShoulderWidth(AValue: Integer);
    procedure SetStyle(AValue: TTabStyle);
  public
    constructor Create(AOwner: TPageControl); reintroduce;

  published
    { Warning: the sub-object's properties must also be published for <c>nested streaming</c> (TabOptions.Style = ...) to work.
      Raising only TabOptions as published in the parent and leaving these public makes form loading fail with
      "Property Style does not exist": it actually failed like that once. }
    /// <summary>From which side of the bar tabs are filled (default left).</summary>
    property Alignment: TTabAlignment read FAlignment write FAlignment default taTabLeft;
    /// <summary>Tab bar height (px). Minimum 20.</summary>
    property BarHeight: Integer read FBarHeight write SetBarHeight default 30;
    /// <summary>Whether to draw the horizontal line (baseline) next to the tabs. Default True.
    ///   In the Chrome tab family (tsRounded/tsCompact/tsTrapezoid), draws a horizontal line between tab bar and
    ///   content but <c>breaks it at the active tab</c> so the active tab joins the content.
    ///   <para>For tsLine this line is the essence of the style and is always drawn regardless of the option.
    ///   When FShowBorder is on, that content border already includes the baseline, so it is skipped to avoid
    ///   duplication.</para></summary>
    property BaseLine: Boolean read FBaseLine write SetBaseLine default True;
    /// <summary>Close button (x) glyph size (px). Default 16.</summary>
    property CloseSize: Integer read FCloseSize write SetCloseSize default 16;
    /// <summary>When the tab close (x) button is shown.</summary>
    property CloseStyle: TTabCloseStyle read FCloseStyle write FCloseStyle default tcsNone;
    /// <summary>[tsRounded/tsLine/tsCompact] Corner radius of Chrome tabs (px; bottom corners for tpBottom).
    ///   Default 7. Larger is rounder (3~4 recommended for tsCompact tabs used small).</summary>
    property CornerRadius: Integer read FCornerRadius write SetCornerRadius default 7;
    /// <summary>Whether the tab icon is on the <c>left</c> or <c>right</c> of the caption (default left).</summary>
    /// <remarks>
    ///   Warning: <c>the icon does not push the caption.</c> The caption always stands in the middle of the tab and the
    ///   icon is <c>drawn over</c> it: centering icon+caption as one lump is arithmetically right but to the eye the
    ///   <c>caption looks shifted to the other side</c>. What one reads in a tab is the caption and the icon is an
    ///   accompanying mark, so people judge the center by the caption.
    ///   Warning: <c>room is left on both sides</c> (<see cref="TPageControl.GetTabWidth"/>): even with an icon on one
    ///     side only, the same width must be left on the other so the centered caption does not intrude on the icon.
    /// </remarks>
    property IconPos: TTabIconPos read FIconPos write SetIconPos default tipLeft;
    /// <summary>Tab icon size (px). Default 16.</summary>
    property IconSize: Integer read FIconSize write SetIconSize default 16;
    /// <summary>[tsRounded/tsLine] Left/right inset of the tab body (px). Default 0: the body reaches the cell ends and the
    ///   shoulder curves lay over neighbors so tabs look overlapped (Chrome interlock). Increasing it shows the
    ///   background between tabs so they separate into single pieces.</summary>
    property Inset: Integer read FInset write SetInset default 0;
    /// <summary>
    ///   Margin on the side where the first tab starts (96DPI logical px, default 8). Follows the
    ///   <see cref="Alignment"/> direction.
    /// </summary>
    property MarginStart: Integer read FMarginStart write SetMarginStart default 8;
    /// <summary>
    ///   Color of the modified mark dot. With <c>clNone</c> (default) it <c>follows the caption color</c>.
    /// </summary>
    /// <remarks>
    ///   Warning: there is a reason the default is the caption color: when the caption dims in active, inactive and
    ///   hover states, the dot must dim <c>together</c> to read as one lump. With a fixed color, only the dot is sharp
    ///   on an inactive tab and that tab looks selected.
    ///   <para>Still, if the aim is to make "not saved" stand out, specify an orange or red color. Then it is
    ///   <c>deliberately</c> made to stand out, so the concern above becomes the intent.</para>
    /// </remarks>
    property ModifiedColor: TColor read FModifiedColor write SetModifiedColor default clNone;

    /// <summary>Maximum width of one tab (96DPI logical px). 0 (default) means no limit.</summary>
    property MaxWidth: Integer read FMaxWidth write SetMaxWidth default 0;
    /// <summary>Minimum width of one tab (96DPI logical px, default 60).</summary>
    property MinWidth: Integer read FMinWidth write SetMinWidth default 0;
    /// <summary>Left/right padding of the tab label (96DPI logical px, default 24).</summary>
    property Padding: Integer read FPadding write SetPadding default 14;
    /// <summary>Which edge the tab bar is on (default top). Left and right place the tab line rotated as a vertical
/// strip.</summary>
    property Position: TTabPosition read FPosition write SetPosition default tpTop;
    /// <summary>[tsRounded/tsLine] Shoulder curve width (px). [tsTrapezoid] Diagonal bevel width (px). Default 9. Larger
    ///   spreads the corners more.</summary>
    property ShoulderWidth: Integer read FShoulderWidth write SetShoulderWidth default 9;
    /// <summary>Whether to show a context menu on right click in the tab area (pin, close, close others, close tabs to
    ///   the right, close all). Default True. If False, right click does nothing (when you want to offer the same
    ///   functions only in the app's main menu).</summary>
    property ShowContextMenu: Boolean read FShowContextMenu write FShowContextMenu default True;
    /// <summary>
    ///   Whether to show a preview window (title + thumbnail + footer) when the mouse is on a tab. Default False.
    ///   Fill the content in the <see cref="TPageControl.OnTabPreview"/> event.
    /// </summary>
    property ShowPreview: Boolean read FShowPreview write FShowPreview default False;
    /// <summary>Tab rendering style (line, rounded Chrome tab, trapezoid etc.).</summary>
    property Style: TTabStyle read FStyle write SetStyle default tsLine;
  end;

  /// <summary>
  ///   Page tab sheet. The basic container, extended by subclasses.
  ///   Implements ITabDocument by default: extend by overriding virtual methods in derived classes.
  /// </summary>
  TPageTabSheet = class(TCustomControl, ITabDocument)
  private
    FCachedWidth: Integer;
    FColorTag: TColor;
    FTabColor: TColor;
    FGroupKey: string;
    FHint: string;
    FIconName: string;
    FImageIndex: Integer;
    FLastOffsetX: Integer;
    FLastOffsetY: Integer;
    FPageControl: TPageControl;
    FPinned: Boolean;
    FScroll: TScrollController;

    FOnModifiedChanged: TNotifyEvent;
    FOnShow: TNotifyEvent;
    FTabVisible: Boolean;

    procedure SetColorTag(AValue: TColor);
    procedure SetTabColor(AValue: TColor);
    procedure SetIconName(const AValue: string);
    procedure SetImageIndex(AValue: Integer);
    procedure SetModified(AValue: Boolean);
    procedure SetPinned(AValue: Boolean);
    procedure SetTabVisible(AValue: Boolean);
  private
    FHighlighted: Boolean;
    procedure SetHighlighted(AValue: Boolean);
    procedure SetPageControl(AValue: TPageControl);
    function  GetPageIndex: Integer;
    procedure SetPageIndex(AValue: Integer);
  protected
    FFilePath: string;
    FModified: Boolean;
    procedure ColorApplied; override;
    procedure CaptionChanged; override;

    procedure AdjustClientRect(var ARect: TRect); override;
    /// <summary>Warning: this is the color children ask for when filling outside rounded corners. Returns the same rule as
    ///   <c>Paint</c> (style <c>Bg</c> → <c>Color</c>).</summary>
    /// <remarks>Warning: the default implementation (<c>Color</c>) is right only <c>when</c> the style does <c>not</c>
    ///   set <c>Bg</c>. If set, the sheet paints that color while the child hears <c>Color</c> and fills the corners,
    ///   so <c>the round looks squared</c>: the values are the same, so measurement does not catch it
    ///   (the same trap as <see cref="TGroupBox"/>).</remarks>
    function  PaintedBgColor: TColor; override;
    procedure CMMouseEnter(var AMsg: TMessage); message CM_MOUSEENTER;
    procedure CMMouseLeave(var AMsg: TMessage); message CM_MOUSELEAVE;
    procedure CMMouseWheel(var AMsg: TCMMouseWheel); message CM_MOUSEWHEEL;
    procedure DoScrollChanged(Sender: TObject);
    procedure MouseDown(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer); override;
    procedure MouseMove(AShift: TShiftState; AX, AY: Integer); override;
    procedure MouseUp(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer); override;
    function  IsDefaultColor(AValue: TColor): Boolean; override;
    function  ChosenColor(out AColor: TColor): Boolean; override;
    function  PaintsChosenColor: Boolean; override;
    procedure DoPaintD2D(ACanvas: TD2DCanvas); override;
    procedure Resize; override;
    procedure ThemeChanged; override;
    procedure UpdateScrollRange;
    procedure WMSize(var AMsg: TWMSize); message WM_SIZE;

    { Default implementation of ITabDocument: derived classes override only what they need.
      Reference counting is handled by TComponent (uses the inherited _AddRef/_Release/QueryInterface). }
    function GetFilePath: string; virtual;
    function GetModified: Boolean; virtual;
    function GetTitle: string; virtual;
    /// <summary>
    ///   Unique tab ID: default empty string. Derived classes needing an ID (notebook/query) override.
    ///   A stable identifier such as a GUID for tracking workspace handoff.
    /// </summary>
    function GetTabId: string; virtual;
    procedure Save; virtual;
    procedure SaveAs(const APath: string); virtual;
    procedure Reload; virtual;
    function CanClose: Boolean; virtual;
    /// <summary>Whether to draw a pin on a pinned tab and allow unpinning. Tabs that are always pinned (workspace home)
/// return False.</summary>
    function ShowsPin: Boolean; virtual;

    { ── Unified Save protocol ── Responsibility of derived classes:
      - can save synchronously (writes text/JSON/binary at once) → Modified := False inside SaveToPath
      - saves asynchronously (WebView2 → JS round-trip) → only trigger with ExecuteScript; Modified := False on the JS response
      The default implementation is a no-op: only derived classes that explicitly override become targets of SaveAll/cmd.save_all. }
    /// <summary>
    ///   Saves to the given path (or if FilePath is empty, the SaveAs flow: the caller's responsibility).
    ///   If a derived class does not override, IsSavable stays False.
    /// </summary>
    procedure SaveToPath(const APath: string); virtual;
    /// <summary>
    ///   Whether this tab implements SaveToPath. Used by SaveAll etc.
    /// </summary>
    function IsSavable: Boolean; virtual;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;

    /// <summary>
    ///   Writes a UTF-8 text file + sets FilePath + Modified := False.
    ///   Unifies boilerplate that derived classes kept forgetting. Updating Caption is the caller's responsibility.
    /// </summary>
    procedure WriteTextFile(const APath, AText: string);
    /// <summary>
    ///   Reads a UTF-8 text file + sets FilePath + Modified := False.
    ///   Returns an empty string if the file does not exist (the tab is kept as is: save-on-save pattern).
    /// </summary>
    function ReadTextFile(const APath: string): string;

    /// <summary>Background color reported by a control filling the page (alClient). clNone if none.</summary>
    function FilledColor: TColor;
  published
    { Warning: this class had <c>no published section at all</c>: so the form file could not even carry Caption, and the
      title of tabs placed on a form was wholly empty.
      Runtime state (FilePath, Modified, PageControl) stays in public below:
      these are not values to write in the form file. }
    /// <summary>
    ///   Tab title
    /// </summary>
    property Caption;
    /// <summary>
    ///   Color tag (for the bar at the left of the tab; not shown if clNone)
    /// </summary>
    property ColorTag: TColor read FColorTag write SetColorTag;
    /// <summary>
    ///   Tab color when this tab is selected. With clNone (default), the color reported by the control filling the page
    ///   (<c>SurfaceColor</c>), and without that, the style/page background.
    /// </summary>
    /// <remarks>Used to match the tab to the body color on a page filled by a control that cannot report its body color
    /// (web view).</remarks>
    property TabColor: TColor read FTabColor write SetTabColor default clNone;

    /// <summary>
    ///   Tab icon (SVG registry name). No icon if an empty string.
    /// </summary>
    property IconName: string read FIconName write SetIconName;
    /// <summary>Icon index in TPageControl.Images. With -1 (default), IconName is used.</summary>
    property ImageIndex: Integer read FImageIndex write SetImageIndex default -1;


    /// <summary>
    ///   Whether the tab is pinned. Pinned tabs cannot be closed and are aligned to the left.
    /// </summary>
    /// <remarks>
    ///   Warning: this property goes through <see cref="TPageControl.PinTab"/>: changing only the value would not bring
    ///   along <c>left alignment, the close-prohibition update, or the separator</c>.
    /// </remarks>
    property Pinned: Boolean read FPinned write SetPinned;
    /// <summary>
    ///   Group key. Internal identifying string used for tab filtering etc.
    /// </summary>
    property GroupKey: string read FGroupKey write FGroupKey;
    /// <summary>
    ///   Tab tooltip
    /// </summary>
    property TabHint: string read FHint write FHint;
    /// <summary>
    ///   Whether to show this page's tab in the tab bar. If <c>False</c>, only the tab disappears and the page remains.
    /// </summary>
    /// <remarks>
    ///   Warning: it is the same place as the standard <c>TTabSheet.TabVisible</c>: settings dialogs that hide and
    ///   restore tabs by condition lean on it.
    ///   <para>A hidden tab gets <c>width 0</c>, taking no place and receiving no clicks. Hiding the currently open tab
    ///   moves to the nearest visible one: it never stays in a state where nothing is shown.</para>
    /// </remarks>
    property TabVisible: Boolean read FTabVisible write SetTabVisible default True;
    /// <summary>Paints the tab in the accent color to make it stand out (Delphi). Unrelated to whether it is open. Default
/// False.</summary>
    property Highlighted: Boolean read FHighlighted write SetHighlighted default False;
    /// <summary>Fires when this page becomes the active tab and becomes visible.</summary>
    /// <remarks>
    ///   Warning: it is the same place as the standard <c>TTabSheet.OnShow</c>: the common pattern of filling data when
    ///   a page is first opened hangs on it.
    /// </remarks>
    property OnShow: TNotifyEvent read FOnShow write FOnShow;
    /// <summary>
    ///   Fires when Modified changes. For updating enabled/disabled of cmd.save / cmd.save_all.
    ///   Single observer channel: for multiple subscribers use the PageControl's OnTabModifiedChanged.
    /// </summary>
    property OnModifiedChanged: TNotifyEvent read FOnModifiedChanged write FOnModifiedChanged;

    /// <summary>
    ///   Four-side padding applied to child controls in the page.
    ///   Warning: this exposes VCL's <c>TWinControl.Padding</c> as published: the
    ///   <see cref="AdjustClientRect"/> override calls <c>inherited</c>, so it works as is.
    /// </summary>
    property Padding;
  public
    /// <summary>
    ///   Path of the linked file. An empty string means an unsaved tab.
    ///   Derived classes that used the existing FFilePath may reuse this field.
    /// </summary>
    property FilePath: string read FFilePath write FFilePath;
    /// <summary>
    ///   Whether modified (shown in the tab title)
    /// </summary>
    property Modified: Boolean read FModified write SetModified;
    /// <summary>
    ///   Owning page control. Assigning makes it the last page of that control: if it is the first page it opens,
    ///   otherwise the open page is unchanged. <c>nil</c> detaches it (does not free it).
    /// </summary>
    property PageControl: TPageControl read FPageControl write SetPageControl;
    /// <summary>
    ///   Order within the page control (from 0, hidden tabs counted too). -1 without an owner. Assigning moves it, and
    ///   the open page is unchanged.
    /// </summary>
    /// <remarks>
    ///   An out-of-range value raises <c>EListError</c> like Delphi. Pinned tabs (<see cref="Pinned"/>) are always on
    ///   the left, so that boundary is not crossed.
    /// </remarks>
    property PageIndex: Integer read GetPageIndex write SetPageIndex;

  public
    function AutomationKind: TAutomationKind; override;
  end;

  /// <summary>
  ///   Toolbar item kind
  /// </summary>
  TToolbarItemKind = (tikButton, tikSplitButton, tikSeparator, tikText);

  /// <summary>
  ///   Toolbar hit area
  /// </summary>
  TToolbarHitZone = (thzNone, thzMain, thzDropdown);

  TToolbarItems = class;

  /// <summary>
  ///   Toolbar item. Works as a button or split button.
  /// </summary>
  TToolbarItem = class(TCollectionItem)
  private
    FActionLink: TItemActionLink;
    FCaption: string;
    FColor: TColor;
    FDropdownMenu: TPopupMenu;
    FEnabled: Boolean;
    FHint: string;
    FIconText: string;
    FKind: TToolbarItemKind;
    FMinWidth: Integer;
    FVisible: Boolean;

    FOnClick: TNotifyEvent;
    procedure SetColor(AValue: TColor);
    procedure SetMinWidth(AValue: Integer);
    procedure SetCaption(const AValue: string);
    procedure SetEnabled(AValue: Boolean);
    procedure SetIconText(const AValue: string);
    procedure SetKind(AValue: TToolbarItemKind);
    procedure SetVisible(AValue: Boolean);
    procedure SetDropdownMenu(AValue: TPopupMenu);
    function  GetAction: TBasicAction;
    procedure SetAction(AValue: TBasicAction);
    procedure ActionChanged;
    function ActionShownOn: TControl;
  protected
    function  GetDisplayName: string; override;
  public
    destructor Destroy; override;
    /// <summary>Sends the click: the handler if there is a separate one, otherwise executes the linked action.</summary>
    procedure InvokeClick;
    constructor Create(ACollection: TCollection); override;

    /// <summary>Raises the click callbacks (action, <c>OnClick</c>).</summary>
    procedure DoClick;
  published
    /// <summary>Action to link. Caption, enabled, visible, hint, icon and check follow the action, and pressing executes
///   it.</summary>
    property Action: TBasicAction read GetAction write SetAction;
    /// <summary>
    ///   Display text of a tikText item.
    /// </summary>
    property Caption: string read FCaption write SetCaption;
    /// <summary>
    ///   Text color of a tikText item. With clNone, the default Text color.
    /// </summary>
    property Color: TColor read FColor write SetColor default clNone;
    /// <summary>
    ///   Menu to drop down when a <c>tikDropdown</c> item is pressed. If not set, only the arrow is drawn.
    /// </summary>
    property DropdownMenu: TPopupMenu read FDropdownMenu write SetDropdownMenu;
    /// <summary>When False it is drawn gray and cannot be pressed.</summary>
    property Enabled: Boolean read FEnabled write SetEnabled default True;
    /// <summary>
    ///   Tooltip. For icon-only items <c>be sure</c> to fill it: without it a screen reader just reads "button".
    /// </summary>
    property Hint: string read FHint write FHint;
    /// <summary>SVG registry name of the item icon.</summary>
    property IconText: string read FIconText write SetIconText;
    /// <summary>Item kind (button, text, separator, drop-down). Default <c>tikButton</c>.</summary>
    property Kind: TToolbarItemKind read FKind write SetKind default tikButton;
    /// <summary>
    ///   Minimum width of a tikText item.
    /// </summary>
    property MinWidth: Integer read FMinWidth write SetMinWidth default 0;
    /// <summary>If False, not drawn and takes no place.</summary>
    property Visible: Boolean read FVisible write SetVisible default True;

    /// <summary>Fires when the item is pressed. Can be attached in the designer.</summary>
    property OnClick: TNotifyEvent read FOnClick write FOnClick;
  end;

  /// <summary>Collection of tab toolbar items. Can be edited in the form designer.</summary>
  TToolbarItems = class(TControlOwnedCollection)
  private
    function  GetItem(AIndex: Integer): TToolbarItem;
    procedure SetItem(AIndex: Integer; AValue: TToolbarItem);
  protected
    { Warning: connects the <c>Changed</c> that items call <c>to repainting</c>: without this override, nothing
      happens even when an item setter calls <c>Changed</c>
      (the default implementation of <c>TCollection.Update</c> is empty). }
    procedure Update(AItem: TCollectionItem); override;
  public
    constructor Create(AOwner: TPersistent);
    /// <summary>Adds an empty item.</summary>
    function  Add: TToolbarItem;
    /// <summary>Accesses an item by index.</summary>
    property Items[AIndex: Integer]: TToolbarItem read GetItem write SetItem; default;
  end;

  /// <summary>
  ///   Tab change event
  /// </summary>
  TPageTabChangeEvent = procedure(ASender: TObject; ATabIndex: Integer) of object;
  TBeforeTabCloseEvent = procedure(ASender: TObject; ATabIndex: Integer; var AAllow: Boolean) of object;

  /// <summary>
  ///   Tab owner-draw event. Called just before drawing each tab. You can draw directly on the tab area (ARect) with
  ///   AD2D, and setting ADone to True skips the default rendering and applies only the user's drawing.
  /// </summary>
  /// <param name="AD2D">Current drawing canvas (inside a BeginDraw session).</param>
  /// <param name="AIndex">Tab index.</param>
  /// <param name="ARect">Screen rectangle of this tab (bar coordinates).</param>
  /// <param name="AActive">Whether the active tab.</param>
  /// <param name="AHover">Whether mouse hover.</param>
  /// <param name="ADone">If set to True, default rendering is omitted (the user takes over).</param>
  TTabDrawEvent = procedure(ASender: TObject; AD2D: TD2DCanvas; AIndex: Integer;
    const ARect: TRect; AActive, AHover: Boolean; var ADone: Boolean) of object;

  /// <summary>
  ///   Callback providing the tab preview (hover preview) image. Called (after a delay) when TabOptions.ShowPreview is
  ///   on and the mouse is on a tab. The consumer draws the tab content in AImage (only the image is shown, without
  ///   title/footer). The size of AImage (width x height) decides the preview's aspect ratio, and the preview window
  ///   shrinks it to fit the maximum size keeping that ratio.
  /// </summary>
  /// <param name="ATabIndex">Index of the tab to preview.</param>
  /// <param name="AImage">Bitmap to draw the tab content in. The consumer sets the actual content size with SetSize and
  /// draws.</param>
  /// <param name="AShow">Setting it to False shows no preview for this tab.</param>
  TTabPreviewEvent = procedure(ASender: TObject; ATabIndex: Integer;
    AImage: Vcl.Graphics.TBitmap; var AShow: Boolean) of object;

  /// <summary>
  ///   Fires when a tab is dragged out of the bar and dropped (tear-off). Requires the pcoAllowTabDetach option.
  ///   The consumer looks at the drop spot and moves the tab (another page control or a separate window:
  ///   <c>InsertTabSheet</c>).
  /// </summary>
  /// <param name="ATabIndex">Index of the tab to detach.</param>
  /// <param name="AScreenPos">Screen coordinates where the mouse was released (reference for the new window
  /// position).</param>
  /// <param name="AHandled">Leave True if the consumer handled it. Warning: the control does <c>not</c> close the tab by
  ///   this value: closing the tab would free its content (editor, web view) too, so the consumer does the moving with
  ///   <c>InsertTabSheet</c>.</param>
  TTabDetachEvent = procedure(ASender: TObject; ATabIndex: Integer;
    const AScreenPos: TPoint; var AHandled: Boolean) of object;

  /// <summary>
  ///   Fires every time the mouse moves while dragging a tab (after the drag started). Requires the pcoAllowTabDetach
  ///   option.
  /// </summary>
  /// <param name="ATabIndex">Index of the tab being dragged.</param>
  /// <param name="AScreenPos">Screen coordinates of the cursor.</param>
  /// <param name="AInTabBar">Whether the cursor is within this control's tab line: if so the control is
  /// reordering.</param>
  /// <remarks>The consumer uses this to draw the "drop spot" (edge of a neighbor control or window). When the drag
  ///   ends, <see cref="TPageControl.OnTabDragEnd"/> comes.</remarks>
  TTabDragMoveEvent = procedure(ASender: TObject; ATabIndex: Integer;
    const AScreenPos: TPoint; AInTabBar: Boolean) of object;

  /// <summary>Tabbed pages: each child <c>TPageTabSheet</c> is one, its tab text the <c>Caption</c>; <c>ActivePage</c> shows one, <c>OnChange</c> tells of a switch.</summary>
  /// <remarks>
  ///   General-purpose page control. Provides tab management and an extensible toolbar on the right.
  ///
  /// </remarks>
  [ComponentPlatforms(pfidWindows)]
  TPageControl = class(TCustomTabControl, IAccessibleControl, IRevealHost, ITabMessageTarget)
  public
    /// <summary>False: not a value entry field, so skipped when moving between fields with Enter.</summary>
    function TakesEntry: Boolean; override;
  private
    FActiveTabColor: TColor;
    FActiveTabIndex: Integer;
    { Basis on which the tab width cache (FCachedWidth) was measured: if scale or font differ from it, all is discarded and measured again
      (ValidateTabWidthCache). }
    FTabWidthFontName: string;
    FTabWidthFontSize: Integer;
    FTabWidthFontStyle: TFontStyles;
    FTabWidthPPI: Integer;
    FInactiveTabColor: TColor;
    FContextMenu: TPopupMenu;
    FContextTabIndex: Integer;
    FDetachBitmap: TBitmap;    // Source of the detach zone preview: the ghost lays it on with D2D
    FDragDetachMode: Boolean;  // Current detach zone (preview ghost) state
    FDragCurrentX: Integer;    // Tab line coordinate (u): client y for left/right tab lines
    FDragCurrentClient: TPoint; // Client coordinates of the cursor: the detach preview follows the cursor
    FDragGhost: TGhostWindow;
    FDragGhostDetach: Boolean;  // Whether what is baked into the ghost now is the preview (not the tab)
    FDragging: Boolean;
    FDragStartX: Integer;
    FDragTabIndex: Integer;
    FDragTabOffsetX: Integer;
    FHoverAddBtn: Boolean;
    FHoverCloseIndex: Integer;
    FHoverScrollLeft: Boolean;
    FHoverScrollRight: Boolean;
    FHoverTabIndex: Integer;
    FHoverToolIndex: Integer;
    FImagesLink: TImageListLink;
    FPressScrollLeft: Boolean;
    FPressScrollRight: Boolean;
    FScrollAutoRepeat: Boolean;
    FScrollRepeatDir: Integer;     // Continuous scroll direction (-1 left, +1 right, 0 none)
    FScrollRepeatPhase: Integer;   // 0 delay, 1 repeat
    FAddButtonEnabled: Boolean;
    FScrollButtonMode: TTabScrollButtonMode;
    FShowAddButton: Boolean;
    FContentBorderEdges: TBorderEdges;
    FContentPadding: TPadding;
    FShowActiveAccent: Boolean;
    FShowBorder: Boolean;
    FShowFocusRect: Boolean;
    FBorderColor: TColor;
    FOptions: TPageControlOptions;
    FScrollOffset: Integer;
    { Layout key at the last time the active tab was fitted (SyncActiveTabScroll). }
    FScrollLayoutKey: TArray<Integer>;
    FShowNavButtons: Boolean;

    { Tab list drop-down: fixed button on the left. Always in the same place regardless of scroll. }
    FShowTabListButton: Boolean;
    FTabListOnOverflow: Boolean;
    FHoverTabList: Boolean;
    FPressTabList: Boolean;
    FTabListGroupSize: Integer;
    FTabListMenu: TPopupMenu;

    { Control seated in the <c>remaining room</c> of the tab line (the app's search box etc.). See <see cref="HeaderControl"/>. }
    FHeaderControl: TControl;
    FHeaderControlWidth: Integer;

    FMultiLine: Boolean;
    { Multiline layout result: filled by RebuildRowLayout. Not a cache but <c>computed anew every time</c>.
      Warning: a cache that must be invalidated whenever tab width/count, control width or alignment change quietly goes wrong
        in ways like "one row too few is drawn" if even one place is missed. With tabs in the tens, measuring again
        costs little, so invalidation is removed altogether. }
    FRowOfTab: TArray<Integer>;
    FRowLeftOfTab: TArray<Integer>;
    FRowCount: Integer;
    FTabBarText: string;
    FTabOptions: TTabOptions;
    FTabs: TObjectList<TPageTabSheet>;
    /// <summary>Tabs whose freeing is <c>deferred</c>: see the description of <see cref="CloseTab"/>.</summary>
    /// <remarks>Warning: a non-owning list (<c>TList</c>): freeing is done by <c>WMTabFree</c> itself.</remarks>
    FPendingFree: TList<TPageTabSheet>;
    FToolbarItems: TToolbarItems;
    FUpdating: Boolean;
    FCtxClose: TMenuItem;
    FCtxCloseOthers: TMenuItem;
    FCtxCloseRight: TMenuItem;
    FCtxCloseAll: TMenuItem;
    FCtxPin: TMenuItem;

    FPreviewWindow: TCustomWinForm;  // The actual type is TTabPreviewWindow (implementation): cast to use
    FPreviewTabIndex: Integer;    // Tab being previewed now (-1 none)

    FOnAddTabClick: TNotifyEvent;
    FOnBeforeTabClose: TBeforeTabCloseEvent;
    FOnPaintTab: TTabDrawEvent;
    FOnTabChange: TPageTabChangeEvent;
    FOnTabClose: TPageTabChangeEvent;
    FOnTabModifiedChanged: TNotifyEvent;  { Sender = TPageTabSheet }
    FPendingActivePage: TPageTabSheet;  { ActivePage received during streaming: applied in Loaded }
    FOnTabPreview: TTabPreviewEvent;
    FOnTabDetach: TTabDetachEvent;
    FOnTabDragEnd: TNotifyEvent;
    FOnTabDragMove: TTabDragMoveEvent;

    procedure BuildContextMenu;
    procedure ClampScrollOffset;
    procedure ContextCloseAll(ASender: TObject);
    procedure ContextCloseOthers(ASender: TObject);
    procedure ContextCloseRight(ASender: TObject);
    procedure ContextCloseTab(ASender: TObject);
    procedure ContextPinTab(ASender: TObject);
    function PinnedCount: Integer;
    { DrawIconButton removed: replaced by D2D + SVG }
    procedure EnsureTabVisible(AIndex: Integer);
    /// <summary>Logical left and right of the active tab (regardless of scroll, tab line x). False if there is no active
/// tab.</summary>
    function  ActiveTabSpan(out ALeft, ARight: Integer): Boolean;
    /// <summary>Layout key that decides the scroll position: area width, total width, the active tab and its
/// place.</summary>
    function  ScrollLayoutKey: TArray<Integer>;
    /// <summary>If the layout key differs from the last fit, fits the active tab to be fully visible again. True if
/// scrolling moved.</summary>
    function  SyncActiveTabScroll: Boolean;
    /// <summary>If the active tab straddles after moving with ‹ ›, pushes further in the same direction so it is fully
/// visible or fully out.</summary>
    procedure SnapActiveTabAfterScroll(ADir: Integer);
    /// <summary>The width of one tab changed (title, modified mark, icon, color bar): refits so the active tab is not cut
/// and draws.</summary>
    procedure TabWidthChanged;
    function GetLeftAreaWidth: Integer;
    function GetRightAreaWidth: Integer;
    function GetToolbarAreaWidth: Integer;
    function NavAreaWidth: Integer;
    function ToolbarOrigin: Integer;
    function ToolbarItemsLeft: Integer;
    /// <summary>Width <see cref="HeaderControl"/> <c>takes in advance</c> in the tab line (px, scale applied).
    ///   0 if <c>HeaderControlWidth = 0</c> (as much as room remains): then tabs are not pushed.</summary>
    function GetHeaderControlAreaWidth: Integer;
    /// <summary>Seats the control placed on the tab line in the remaining room. Hides it if there is no room.</summary>
    procedure LayoutHeaderControl;
    procedure SetHeaderControl(AValue: TControl);
    procedure SetHeaderControlWidth(AValue: Integer);
    function GetTab(AIndex: Integer): TPageTabSheet;
    function GetTabCount: Integer;
    function GetTabsAreaLeft: Integer;
    function GetTabsAreaRight: Integer;
    function GetTabsAreaWidth: Integer;
    function  GetActivePage: TPageTabSheet;
    procedure SetActivePage(AValue: TPageTabSheet);
    procedure ActivateNearestVisibleTab(AFrom: Integer);
    function GetTabScreenLeft(AIndex: Integer): Integer;
    /// <summary>Tab top y (client coordinates). Varies by row in multiline.</summary>
    function GetTabScreenTop(AIndex: Integer): Integer;
    { Whether the scroll navigation buttons (left/right arrows) are active. tsCompact is a narrow form editor style tab
      with few tabs where scrolling is unnecessary, so in this style they are off even if ShowNavButtons is on. }
    function NavButtonsActive: Boolean;
    procedure InvalidateTabMetrics;
    procedure ShowTabPreview(ATabIndex: Integer);
    procedure HideTabPreview;
    procedure BuildDetachPreview(ATabIndex: Integer);
    function GetToolbarItemWidth(AItem: TToolbarItem): Integer;
    function GetTotalTabsWidth: Integer;
    function HitTestClose(AX, AY: Integer): Integer;
    /// <summary>Click hit radius of the [+] new tab button and left/right nav buttons (tab bar local, logical px).
    ///   We would like to widen it to hit.min(40), but the button center spacing is BTN_DIAM + BTN_GAP, so wider than
    ///   that overlaps the neighbor button's hit and steals each other's clicks. Clamps to the maximum that does not
    ///   overlap.</summary>
    function ButtonHitRadius: Integer;
    /// <summary>Click hit rectangle of the [+] new tab button (tab bar local coordinates). The visual radius
    ///   (BTN_DIAM div 2) stays and only the hit radius is widened with <see cref="ButtonHitRadius"/>. Gathers here the
    ///   center calculation that was duplicated in click (MouseDown) and hover (MouseMove).</summary>
    function AddButtonHitRect: TRect;
    function HitTestScrollLeft(AX, AY: Integer): Boolean;
    function HitTestScrollRight(AX, AY: Integer): Boolean;
    procedure HitTestToolbar(AX, AY: Integer; out AItemIndex: Integer; out AZone: TToolbarHitZone);
    procedure HideDragGhost;
    procedure RenderDragGhost;
    procedure ShowDragGhost;
    procedure UpdateDragGhost;
    function FirstVisibleTabIndex: Integer;
    function TabLeftPos(AIndex: Integer): Integer;
    { PaintToolbarItems removed: inline D2D in Paint }
    procedure SetScrollButtonMode(AValue: TTabScrollButtonMode);
    procedure SetShowAddButton(AValue: Boolean);
    procedure SetShowTabListButton(AValue: Boolean);
    function  HasTabListButton: Boolean;
    function  TabsOverflow: Boolean;
    procedure SetTabListOnOverflow(AValue: Boolean);
    function  TabListButtonRect: TRect;
    function  HitTestTabListButton(AX, AY: Integer): Boolean;
    procedure ShowTabListPopup;
    procedure TabListItemClick(ASender: TObject);
    procedure SetTabOptions(AValue: TTabOptions);
    procedure SetToolbarItems(AValue: TToolbarItems);
    procedure ContentPaddingChanged(ASender: TObject);
    procedure SetContentPadding(const AValue: TPadding);
    /// <summary>Whether this side of the content border is drawn (all four if the set is empty).</summary>
    function  ContentEdgeOn(AEdge: TBorderEdge): Boolean;
    procedure SetContentBorderEdges(const AValue: TBorderEdges);
    procedure SetShowActiveAccent(AValue: Boolean);
    procedure SetShowBorder(AValue: Boolean);
    procedure SetShowFocusRect(AValue: Boolean);
    procedure SetBorderColor(AValue: TColor);
    procedure SetMultiLine(AValue: Boolean);
    /// <summary>In multiline, folds tabs into rows and fills <c>FRowOfTab</c>, <c>FRowLeftOfTab</c> and
/// <c>FRowCount</c>.</summary>
    /// <remarks>
    ///   Warning: also called in single row mode: then all are row 0 and x is the cumulative width, so callers can read
    ///   the same arrays without caring about the mode. With branches at each call site, missing one place would draw
    ///   only that path at old coordinates.
    /// </remarks>
    procedure RebuildRowLayout;
    /// <summary>Height of one tab line (screen px, scale applied). Even in multiline, this is the height of one
/// <c>row</c>.</summary>
    function  GetTabRowHeight: Integer;
    { The ancestor's tab line is not used: it has no height either in child placement or in mouse hit testing }
    function  EffectiveTabHeight: Integer; override;
    /// <summary>Reading of <see cref="TabBarHeight"/>: the set 96DPI logical value as is.</summary>
    function  GetTabBarHeightSetting: Integer;
    /// <summary>Number of rows folded now. 1 for a single row.</summary>
    function  GetTabRowCount: Integer;
    function GetTabAlignment: TTabAlignment;
    function GetTabBarHeight: Integer;
    function GetTabCloseStyle: TTabCloseStyle;
    function GetTabMarginStart: Integer;
    function GetTabMaxWidth: Integer;
    function GetTabMinWidth: Integer;
    function GetTabPadding: Integer;
    function GetTabPosition: TTabPosition;
    function GetTabStyle: TTabStyle;
    function  GetImages: TImageList;
    function  HasAddButton: Boolean;
    /// <summary>Background color the content area is actually painted with. The active tab follows this color.</summary>
    function  PageBackgroundColor: TColor;
    procedure SetActiveTabColor(AValue: TColor);
    procedure SetActiveTabIndex(AValue: Integer);
    function  IsColorStored: Boolean;
    procedure SetAddButtonEnabled(AValue: Boolean);
    procedure SetShowNavButtons(AValue: Boolean);
    procedure SetInactiveTabColor(AValue: TColor);
    procedure SetImages(AValue: TImageList);
    procedure SetTabAlignment(AValue: TTabAlignment);
    procedure SetTabBarHeight(AValue: Integer);
    procedure SetTabBarText(const AValue: string);
    procedure SetTabCloseStyle(AValue: TTabCloseStyle);
    procedure SetTabMarginStart(AValue: Integer);
    procedure SetTabMaxWidth(AValue: Integer);
    procedure SetTabHeight(AValue: Integer);
    function GetFixedTabWidth: Integer;
    procedure SetFixedTabWidth(AValue: Integer);
    procedure SetTabMinWidth(AValue: Integer);
    procedure SetTabPadding(AValue: Integer);
    procedure SetTabPosition(AValue: TTabPosition);
    procedure SetTabStyle(AValue: TTabStyle);
    /// <summary>Draws the whole tab line (tabs, buttons, tool items, baseline, content border) in <c>tab line
/// coordinates</c>.</summary>
    /// <remarks>For a vertical strip, <see cref="DoPaintD2D"/> calls it with a transform applied.</remarks>
    procedure PaintTabBarArea(ACanvas: TD2DCanvas);
    { the tabs the application draws, those that show }
    procedure PaintOwnerTabs(ACanvas: TD2DCanvas);
    procedure PaintTab(AD2D: TD2DCanvas; AIndex, AScreenLeft, ATabW, ATabBarTop: Integer);
    /// <summary>Draws one tab in tab line coordinates. <see cref="PaintTab"/> calls it with the flip of the left strip
/// applied.</summary>
    procedure PaintTabBody(AD2D: TD2DCanvas; AIndex, AScreenLeft, ATabW, ATabBarTop: Integer);
    function ShouldShowCloseButton(ATabIndex: Integer): Boolean;
    /// <summary>Place the close button takes inside the tab rectangle.</summary>
    /// <remarks>
    ///   Warning: <c>drawing, hit testing and UIA computing separately drift apart.</c> In multiline, <c>what is seen
    ///   and what is pressed split</c> from the second row once (see the HitTestClose comment).
    ///   The place is produced here and the three share it.
    ///   <para>Why the tab rectangle is a parameter: the coordinate system differs per caller (drawing uses
    ///   scroll-applied coordinates, UIA client coordinates). As long as the rectangle is right, the inner formula is
    ///   the same.</para>
    /// </remarks>
    /// <param name="ATabRect">Rectangle of one tab.</param>
    /// <returns>Close button rectangle (same coordinate system).</returns>
    { What the close button place adds to the tab width (screen px): gap + button + right padding, minus the right padding it replaces }
    function CloseReserve: Integer;
    function CloseBtnRectIn(const ATabRect: TRect): TRect;
    /// <summary>Place where the close button is <c>pressed</c> in tab line coordinates. Differs from
/// <see cref="CloseBtnRectIn"/> only on a left tab line.</summary>
    /// <remarks>
    ///   Warning: a left tab line <c>transposes</c> the tab line coordinates (u→y), and each tab is flipped again inside
    ///   so it is drawn rotated −90 degrees (<see cref="PaintTab"/>). So the "right end" inside a tab is drawn at the
    ///   left end in tab line coordinates: hit testing must look there too so what is seen and what is pressed match.
    /// </remarks>
    function CloseBtnHitRectIn(const ATabRect: TRect): TRect;
    /// <summary>Whether the tab line is a vertical strip on the left or right.</summary>
    function  IsVerticalTabBar: Boolean;
    /// <summary>Length along the tab line (px): <c>Width</c> for top/bottom, <c>Height</c> for left/right.</summary>
    function  TabBarLength: Integer;
    /// <summary>Control size across the tab line (px): <c>Height</c> for top/bottom, <c>Width</c> for
/// left/right.</summary>
    function  TabBarDepth: Integer;
    /// <summary>Client point (pixels) to tab line coordinates. Top/bottom are unchanged.</summary>
    /// <remarks>
    ///   Tab line coordinates are the coordinate system of the <c>top tab line</c>: x (u) is the direction tabs line up,
    ///   y (v) goes from outside (0) toward the content. Layout, hit testing and drawing of left/right tab lines are all
    ///   done in these coordinates, and only drawing is rotated on with a transform. For top/bottom tab lines these are
    ///   the client coordinates (the bottom's vertical flip is done by the original code).
    /// </remarks>
    function  ClientToTabBar(const APoint: TPoint): TPoint;
    /// <summary>Point in tab line coordinates to client coordinates (for popup anchor points).</summary>
    function  TabBarToClient(const APoint: TPoint): TPoint;
    /// <summary>Rectangle in tab line coordinates to a client rectangle.</summary>
    function  TabBarRectToClient(const ARect: TRect): TRect;
    /// <summary>Edge seen in tab line coordinates (relative to a top tab line) to the actual client edge.</summary>
    function  TabBarEdge(AEdge: TBorderEdge): TBorderEdge;
    /// <summary>
    ///   Flips the span <paramref name="ALeft"/>~<paramref name="ARight"/> (tab line x) once more so that text and icons
    ///   drawn in it are not mirrored on a left tab line. True if flipped: pair with <c>PopTransform</c>.
    /// </summary>
    function  PushUnmirror(AD2D: TD2DCanvas; ALeft, ARight: Integer): Boolean;
    procedure CMDialogKey(var AMessage: TCMDialogKey); message CM_DIALOGKEY;
    procedure CMMouseLeave(var AMessage: TMessage); message CM_MOUSELEAVE;
    procedure WMTabAction(var AMessage: TMessage); message WM_USER + 200;
    /// <summary>Actually frees deferred tabs: see <see cref="CloseTab"/>.</summary>
    procedure WMTabFree(var AMessage: TMessage); message WM_USER + 201;
    procedure WMTimer(var AMessage: TWMTimer); message WM_TIMER;
    function  DoScrollStep(ADir: Integer): Boolean;
    procedure StartScrollRepeat(ADir: Integer);
    procedure StopScrollRepeat;
  protected
    { TCM_HITTEST, when no message method of a derived class took it }
    function StandsFor: TCommonControlKind; override;
    procedure DefaultHandler(var AMessage); override;
    /// <summary>Tab (sheet) at that point during design.</summary>
    function  DesignItemAt(AX, AY: Integer): TPersistent; override;
    /// <summary>Clicking a tab during design switches to it.</summary>
    procedure DesignItemClick(AItem: TPersistent); override;
    /// <summary>Dragging a tab onto another tab during design changes the order.</summary>
    procedure DesignMoveItem(AItem, ATarget: TPersistent); override;
    /// <summary>When the scale changes, discards the tab width cache.</summary>
    /// <param name="M">New scale numerator.</param>
    /// <param name="D">Old scale denominator.</param>
    /// <param name="isDpiChange">True for a DPI change.</param>
    /// <remarks>
    ///   Warning: tab width is <c>measured once from the caption and cached</c>. But this cache was not discarded on
    ///   scale change: moving monitors made only the font bigger while tabs stayed at old pixels and captions were cut
    ///   to "...". This project requires PerMonitorV2.
    /// </remarks>
    procedure ChangeScale(M, D: Integer; isDpiChange: Boolean); override;

    /// <summary>Judges which tab a tab bar local X coordinate is over (-1 if none).</summary>
    /// <remarks>Warning: coordinates are <c>tab line coordinates</c>: on a left/right tab line they differ from client
    ///   coordinates. To ask with client coordinates use <see cref="TabAtPos"/>.</remarks>
    function HitTestTab(AX, AY: Integer): Integer;
    /// <summary>Whether a client point is within the <c>strip</c> of the tab line (full thickness across the line): the
/// along-line direction is not checked.</summary>
    /// <param name="AX">Client x.</param>
    /// <param name="AY">Client y.</param>
    function  InTabBarBand(AX, AY: Integer): Boolean;
    /// <summary>Whether a client point is within the tab line rectangle (strip + along-line range).</summary>
    /// <param name="AX">Client x.</param>
    /// <param name="AY">Client y.</param>
    function  TabBarContains(AX, AY: Integer): Boolean;
    /// <summary>Point within the tab line nearest to a client point (along-line clamped, across at the strip
/// middle).</summary>
    /// <param name="AX">Client x.</param>
    /// <param name="AY">Client y.</param>
    /// <returns>Client point within the tab line.</returns>
    function  TabBarAnchor(AX, AY: Integer): TPoint;
    /// <summary>Next selectable tab from <paramref name="AFrom"/> in direction <paramref name="ADelta"/>. At the end it
    ///   wraps to the other side.</summary>
    /// <param name="AFrom">Start index. If negative, searches from the first tab in the direction of travel.</param>
    /// <param name="ADelta">+1 next, -1 previous.</param>
    /// <returns>Index of a selectable tab. -1 if none.</returns>
    /// <remarks>Warning: hidden (<c>TabVisible</c>=False) and disabled tabs are skipped: stopping there would make an
    ///   invisible page active with no way to move on.</remarks>
    function  NextSelectableTab(AFrom: Integer; ADelta: Integer): Integer;
    // IAccessibleControl: UIA tab list (Selection FragmentRoot + tab sheet item fragments).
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
    /// <summary>Rectangle of the given tab sheet in client coordinates (relative to the tab bar area). An empty rectangle
/// if out of range.</summary>
    function  UIATabScreenRect(AIndex: Integer): TRect;
    /// <summary>Tab line coordinate version of <see cref="UIATabScreenRect"/> (differs from client on a vertical
/// strip).</summary>
    function  UIATabBarRect(AIndex: Integer): TRect;

    /// <summary>Applies content padding to a client rectangle (scaled to the current DPI).</summary>
    procedure ApplyContentPadding(var ARect: TRect);
    procedure AdjustClientRect(var Rect: TRect); override;
    function CreateTabSheet: TPageTabSheet; virtual;
    function  IsDefaultColor(AValue: TColor): Boolean; override;
    procedure ColorApplied; override;
    function  PaintsChosenColor: Boolean; override;
    procedure DoPaintD2D(ACanvas: TD2DCanvas); override;
    procedure KeyDown(var AKey: Word; AShift: TShiftState); override;
    procedure MouseDown(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer); override;
    procedure MouseMove(AShift: TShiftState; AX, AY: Integer); override;
    procedure MouseUp(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer); override;
    /// <summary>
    ///   Registers tab sheets carried by the form file into the tab list.
    /// </summary>
    /// <remarks>
    ///   Warning: streaming only sets the children's <c>Parent</c>: this control holds tabs separately in <c>FTabs</c>,
    ///   so without filling it <c>no designed tab shows at all</c> (the tab bar is empty and pages lie on top of each
    ///   other). It was a hole where only tabs made in code with <c>AddTab</c> worked.
    /// </remarks>
    procedure Loaded; override;
    procedure Notification(AComponent: TComponent; AOperation: TOperation); override;
    procedure CreateWnd; override;
    procedure Resize; override;
    procedure ThemeChanged; override;
    /// <summary>Receives arrow keys directly (Left/Right switch tabs when the control itself has focus).</summary>
    /// <remarks>Warning: <c>DLGC_WANTALLKEYS</c> is not used: it would swallow Tab too and block tab movement to
    /// children in the page.</remarks>
    function  WantKeyDlgCode: Word; override;
  public
    /// <summary>
    ///   Opens the page containing <paramref name="AChild"/> (<c>IRevealHost</c>). Called by the validator before
    ///   focusing a failing box inside a hidden tab.
    /// </summary>
    /// <param name="AChild">Descendant control of this page control.</param>
    procedure RevealChild(AChild: TControl);
    /// <summary>
    ///   Enumerates tab sheets as children <c>when writing</c> to the form file.
    /// </summary>
    /// <remarks>
    ///   Warning: <c>it is the pair of <c>Loaded</c> (reading).</c> The default <c>TWinControl.GetChildren</c> writes
    ///   <c>only children whose owner is the form</c>, and tabs made in code (<c>AddTab</c>) are owned by this control,
    ///   so <c>not a single line is carried</c>: extracting a running form to the form file gives only the page control
    ///   shell and <c>the tabs and the controls in them disappear wholly</c>.
    ///   Warning: same as VCL <c>TPageControl.GetChildren</c> scanning <c>FPages</c> as is: the order must also go out
    ///   <c>in tab order</c> so it stands the same when read back.
    /// </remarks>
    procedure GetChildren(AProc: TGetChildProc; ARoot: TComponent); override;
    /// <summary>
    ///   Returns the width of one tab (px). Counts caption, icon, color tag, modified mark and close button.
    /// </summary>
    /// <param name="AIndex">Tab index.</param>
    /// <returns>Width at the current DPI (px). Cut to MinWidth/MaxWidth of <see cref="TabOptions"/>.</returns>
    /// <remarks>
    ///   The value is cached per tab and discarded when caption, icon or <see cref="TPageTabSheet.Modified"/> change.
    ///   Public because you need the base width when drawing yourself with <c>OnPaintTab</c>/<c>OnDrawTab</c>.
    /// </remarks>
    function GetTabWidth(AIndex: Integer): Integer;
    /// <summary>Checks that the tab width cache was measured with the current scale and font, and discards it all if
/// not.</summary>
    /// <remarks>
    ///   Warning: instead of adding places that clear the cache (ChangeScale etc.), the cache knows itself to be stale:
    ///   there are several paths that change scale, and if even one is missed, a width measured at the old scale remains
    ///   and captions are cut (bound to the 96DPI width on a 125% monitor, cut off with "..."). Font changes too.
    /// </remarks>
    procedure ValidateTabWidthCache;

    /// <summary>Screen rectangle one tab takes (client coordinates).</summary>
    /// <param name="AIndex">Tab index.</param>
    /// <returns>Rectangle of that tab. An empty rectangle if the index is out of range.</returns>
    /// <remarks>
    ///   Warning: with <see cref="MultiLine"/>, <c>y differs</c> per tab: host code computing position from x only
    ///   points at first row places for all in multiline.
    ///   Use this when attaching tooltips and drop-downs to tabs.
    /// </remarks>
    function TabScreenRect(AIndex: Integer): TRect;

    /// <summary>Index of the tab at a given point. -1 if none.</summary>
    /// <param name="AX">Client x.</param>
    /// <param name="AY">Client y. Warning: in multiline it <c>must</c> be the real y.</param>
    function TabAtPos(AX, AY: Integer): Integer; override;
    /// <summary>Same as <see cref="TabScreenRect"/>: Delphi's name.</summary>
    function TabRect(AIndex: Integer): TRect; override;

    /// <summary>Right end of the tab area (client x).</summary>
    property TabsAreaRight: Integer read GetTabsAreaRight;
    /// <summary>
    ///   <c>Whole</c> height the tab bar actually takes (screen px, scale applied). In multiline multiplied by the
    ///   number of rows.
    /// </summary>
    /// <remarks>
    ///   Warning: differs from <see cref="TabBarHeight"/>: that is the <c>96DPI logical value</c> of <c>one row</c> and
    ///   can also be written. Code comparing with screen coordinates, such as content area and hit testing, must look at
    ///   this.
    /// </remarks>
    property TabBarTotalHeight: Integer read GetTabBarHeight;
    /// <summary>Number of rows tabs are folded into now. 1 for a single row.</summary>
    property TabRowCount: Integer read GetTabRowCount;

    /// <summary>
    ///   Moves to the next (or previous) of the visible tabs.
    /// </summary>
    /// <param name="AGoForward">True right, False left.</param>
    /// <remarks>
    ///   Warning: the same place as the standard <c>TPageControl.SelectNextPage</c>. Screens like wizards that turn
    ///   pages with "next/previous" buttons use it.
    ///   <para>Tabs with <see cref="TPageTabSheet.TabVisible"/> off are <c>skipped</c>: hidden pages do not pop up as
    ///   the next one. At the end it does nothing (unlike the standard it does not wrap: in a wizard it would be a
    ///   problem if next on the last were the first).</para>
    /// </remarks>
    procedure SelectNextPage(AGoForward: Boolean);
    /// <summary>Selects a tab as if the user clicked it: <c>OnChanging</c> can block it and <c>OnChange</c> is
/// called.</summary>
    /// <returns>True if that tab is active.</returns>
    function  ChooseTab(AIndex: Integer): Boolean;
    /// <summary>Index of the tab after (before) the active tab. Hidden or disabled tabs are skipped. -1 if none.</summary>
    /// <param name="AWraps">Continues from one end to the other.</param>
    function  NextTabIndex(AGoForward: Boolean; AWraps: Boolean = False): Integer;

    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;

    /// <summary>
    ///   Adds a new tab.
    /// </summary>
    /// <param name="ACaption">
    ///   Tab title
    /// </param>
    /// <returns>
    ///   The created tab sheet
    /// </returns>
    function AddTab(const ACaption: string): TPageTabSheet;

    /// <summary>
    ///   Returns the index of the tab sheet. -1 if none.
    /// </summary>
    function IndexOfTab(ATab: TPageTabSheet): Integer;

    /// <summary>
    ///   Activates a tab sheet (index search + sets ActiveTabIndex).
    /// </summary>
    procedure ActivateTab(ATab: TPageTabSheet);

    /// <summary>
    ///   Finds the first tab for which the predicate returns True. nil if none.
    /// </summary>
    function FindFirstTab(AMatch: TFunc<TPageTabSheet, Boolean>): TPageTabSheet;

    /// <summary>
    ///   Finds the first tab whose tab sheet is ATabClass. nil if none.
    /// </summary>
    function FindTabByClass(ATabClass: TClass): TPageTabSheet;

    /// <summary>
    ///   Finds the first tab whose first child control is AContentClass.
    ///   Used to search for panel-based singleton tabs (notes/library/snippet etc.). nil if none.
    /// </summary>
    function FindTabByContent(AContentClass: TClass): TPageTabSheet;

    /// <summary>
    ///   Finds the first tab whose GetTabId matches AId. nil if none.
    ///   For GUID-based back references such as handoff tracking (query ↔ notebook).
    /// </summary>
    function FindTabById(const AId: string): TPageTabSheet;

    /// <summary>
    ///   Changes tab position (used for programmatic sorting and adjacent placement besides dragging).
    /// </summary>
    procedure MoveTab(AFromIndex, AToIndex: Integer);

    /// <summary>
    ///   Activates the first tab matching the predicate. True if matched.
    /// </summary>
    function ActivateFirstTab(AMatch: TFunc<TPageTabSheet, Boolean>): Boolean;

    /// <summary>Whether the tab bar can be pushed further left (there are tabs hidden on the left).</summary>
    function CanScrollLeft: Boolean;
    /// <summary>Whether the tab bar can be pushed further right (there are tabs hidden on the right).</summary>
    function CanScrollRight: Boolean;
    /// <summary>Scrolls the tab bar one step left. Does nothing if it cannot go further.</summary>
    procedure ScrollTabsLeft;
    /// <summary>Scrolls the tab bar one step right. Does nothing if it cannot go further.</summary>
    procedure ScrollTabsRight;

    /// <summary>
    ///   Registers an already created tab sheet.
    /// </summary>
    /// <param name="ASheet">
    ///   Tab sheet instance to register
    /// </param>
    /// <param name="ACaption">
    ///   Tab title
    /// </param>
    /// <returns>
    ///   The registered tab sheet
    /// </returns>
    function AddTabSheet(ASheet: TPageTabSheet; const ACaption: string): TPageTabSheet;
    /// <summary>
    ///   Removes a tab from this control <c>without freeing it</c>: used when moving it to another page control.
    /// </summary>
    /// <param name="ATab">Tab to remove.</param>
    /// <returns>True if it was a tab of this control. Otherwise does nothing and returns False.</returns>
    /// <remarks>
    ///   Does not go through close judgment (<c>CanClose</c>, <c>OnBeforeTabClose</c>, <c>OnTabClose</c>): it is moving,
    ///   not closing. Makes one of the remaining tabs active and raises <c>OnTabChange</c> (-1 if none remain).
    ///   The removed tab is hidden, its <c>PageControl</c> becomes nil and <c>Parent</c> stays:
    ///   <see cref="InsertTabSheet"/> soon gives a new parent. Warning: changing the parent makes VCL recreate the
    ///   window handle.
    /// </remarks>
    function ExtractTabSheet(ATab: TPageTabSheet): Boolean;
    /// <summary>
    ///   Inserts an already made tab at position <paramref name="AIndex"/>. If it is a tab of another page control, it
    ///   is first removed from there.
    /// </summary>
    /// <param name="ATab">Tab to insert.</param>
    /// <param name="AIndex">Position. If out of range (including -1), the end. Unpinned tabs are pulled behind the
    /// pinned tab section.</param>
    /// <param name="AActivate">If True, makes it active. If this control was empty it becomes active even when
    /// False.</param>
    /// <remarks>
    ///   Unlike <see cref="AddTabSheet"/>, <c>does not touch the title</c>: a moved tab brings its own title.
    ///   For a tab of the same control it is the same as <see cref="MoveTab"/>.
    /// </remarks>
    procedure InsertTabSheet(ATab: TPageTabSheet; AIndex: Integer; AActivate: Boolean);

    /// <summary>
    ///   Adds an item to the right toolbar.
    /// </summary>
    /// <param name="AIconText">
    ///   Icon character (Unicode)
    /// </param>
    /// <param name="AKind">
    ///   Item kind (button / split button)
    /// </param>
    /// <returns>
    ///   The created toolbar item
    /// </returns>
    function AddToolbarItem(const AIconText: string;
      AKind: TToolbarItemKind = tikButton): TToolbarItem;

    /// <summary>
    ///   Applies a theme change.
    /// </summary>
    procedure ApplyTheme; override;

    /// <summary>
    ///   Closes the tab at the given index.
    /// </summary>
    /// <param name="AIndex">
    ///   Tab index
    /// </param>
    procedure CloseTab(AIndex: Integer); virtual;

    /// <summary>Closes <c>all</c> tabs. Only pinned tabs, <c>CanClose=False</c> tabs and tabs refused by
    ///   <c>OnBeforeTabClose</c> remain.
    ///   <para>Entry point shared by the context menu '모두 닫기' and the app's main menu.</para></summary>
    /// <remarks>
    ///   Warning: <c>closes even the last one.</c> Handling an empty tab bar is <c>the caller's job</c>: closing the
    ///   last one with the tab's × leaves it empty anyway, so the caller must already handle that state. If the name is
    ///   "close all" but one remains, users experience it as a defect.
    ///   <para>When empty, <c>OnTabChange(-1)</c> comes: the caller draws an empty screen with it.</para>
    /// </remarks>
    procedure CloseAllTabs; virtual;
    /// <summary>Closes the others, keeping only <c>AKeepIndex</c> (closable ones only).</summary>
    /// <param name="AKeepIndex">Index of the tab to keep.</param>
    procedure CloseOtherTabs(AKeepIndex: Integer); virtual;
    /// <summary>Closes the tabs to the right of <c>AFromIndex</c> (closable ones only).</summary>
    /// <param name="AFromIndex">Reference tab index. This tab itself is not closed.</param>
    procedure CloseTabsToRight(AFromIndex: Integer); virtual;

    /// <summary>
    ///   Toggles pin/unpin of a tab. Pinning moves it to the left.
    /// </summary>
    procedure PinTab(AIndex: Integer; APin: Boolean); virtual;

  published
    { Warning: domain properties are exposed as published: if public, tab style, position and size cannot be touched in
      the designer, and writing them in the .dfm makes form loading fail wholly.
      Non-streamable ones (TabCount read-only, Tabs indexed, ToolbarItems generic list)
      stay in public below. }

    /// <summary>
    ///   Whether to show keyboard focus on the active tab <c>with a dotted line</c>. Default <c>False</c>.
    /// </summary>
    /// <remarks>
    ///   Warning: <c>off by default</c>. The active tab is already clearly distinguished by color and weight, and a
    ///   dotted line on top <c>stays after clicking a tab once with the mouse</c> and looks messy. Most use is with a
    ///   mouse, so off is right.
    ///   <para>Turn it on for keyboard-only screens: it shows where Left and Right start from.</para>
    /// </remarks>
    property ShowFocusRect: Boolean read FShowFocusRect write SetShowFocusRect default False;
    /// <summary>Whether to draw the highlight (accent) of the active tab. Default True.</summary>
    /// <remarks>Lets an app that splits the editing area into several groups turn it off so that only <c>the group
    ///   receiving input now</c> is highlighted. Even off, the active tab's background and font weight stay, so which
    ///   tab is in front within that group remains visible.</remarks>
    property ShowActiveAccent: Boolean read FShowActiveAccent write SetShowActiveAccent default True;

    /// <summary>
    ///   Currently open page. The same place as the standard <c>TPageControl.ActivePage</c>.
    /// </summary>
    /// <remarks>
    ///   Warning: two faces pointing at the same thing as <see cref="ActiveTabIndex"/>: this is a <c>reference</c>, so
    ///   the form file can name a tab, while that is a <c>number</c>, easy to handle in code.
    ///   <para>While reading the form, tabs are not yet in the list, so the value is <c>deferred</c> and applied in
    ///   <c>Loaded</c>: otherwise it would be silently ignored depending on streaming order.</para>
    /// </remarks>
    property ActivePage: TPageTabSheet read GetActivePage write SetActivePage;
    /// <summary>
    ///   Number of the currently open page. Same as <see cref="ActiveTabIndex"/>.
    /// </summary>
    /// <remarks>Warning: the same place as the standard <c>TPageControl.TabIndex</c>: kept for migrated
    /// code.</remarks>
    property TabIndex: Integer read FActiveTabIndex write SetActiveTabIndex stored False;
    /// <summary>Number (from 0) of the currently open page. -1 if there is no page.</summary>
    property ActiveTabIndex: Integer read FActiveTabIndex write SetActiveTabIndex default -1;
    /// <summary>
    ///   Active tab background color. With <c>clNone</c> (default), uses <c>the same color as the page
    ///   background</c>.
    /// </summary>
    /// <remarks>
    ///   Warning: the active tab must be the same color as the body for the two to look joined (the separator below the
    ///   tab bar is already broken at the active tab). That is why the default is "follow the page background": using
    ///   the theme token <c>tab.active</c> as is would split the two when the app changes <c>Color</c>.
    /// </remarks>
    property ActiveTabColor: TColor read FActiveTabColor write SetActiveTabColor default clNone;
    /// <summary>
    ///   Inactive tab background color. With <c>clNone</c> (default), follows the theme (<c>tab.bar</c>).
    /// </summary>
    property InactiveTabColor: TColor read FInactiveTabColor write SetInactiveTabColor default clNone;
    /// <summary>
    ///   Set of options (allow tab dragging etc.)
    /// </summary>
    property Options: TPageControlOptions read FOptions write FOptions default [pcoAllowTabDrag];
    /// <summary>SVG image list for drawing icons by tab ImageIndex.</summary>
    property Images: TImageList read GetImages write SetImages;
    /// <summary>
    ///   Enabled state of the new tab [+] button. If False the button is dimmed and clicks are ignored. Default: True.
    /// </summary>
    property AddButtonEnabled: Boolean read FAddButtonEnabled write SetAddButtonEnabled default True;
    /// <summary>
    ///   Shows a new tab [+] button at the right of the tabs. Default: False.
    ///   <para>In the tsCompact style no [+] button is placed regardless of this option (form editor style fixed
    ///   tabs).</para>
    /// </summary>
    /// <remarks>
    ///   Warning: <c>this one property decides visibility.</c> Even if <see cref="OnAddTabClick"/> is empty the button
    ///   appears, and pressing it does nothing: like standard VCL buttons. Looking at handler presence would give two
    ///   switches, and the side that turned it on could not find the cause.
    ///   Instead the default is False, so it appears only where it was asked for.
    /// </remarks>
    property ShowAddButton: Boolean read FShowAddButton write SetShowAddButton default False;
    /// <summary>
    ///   Drop-down button <c>fixed at the left end</c> of the tab bar. Pressing it opens the list of open tabs, and
    ///   picking moves to that tab. Default <c>False</c>: appears only where it was asked for.
    /// </summary>
    /// <remarks>
    ///   Warning: it is <c>always in the same place regardless of scroll</c>. The button does not move when tabs are
    ///   pushed, so when there are many tabs and the wanted one is off screen, you can find it <c>without
    ///   scrolling</c>.
    ///   <para>The list draws two lines per tab: the title, and below it the file path small. The path comes from
    ///   <c>FilePath</c> of <see cref="Vcl.TabDocument.ITabDocument"/>.
    ///   If the tab sheet does not implement that interface or the path is empty, it shows <c>just the title
    ///   line</c>: so it can be used as is on page controls unrelated to files.</para>
    /// </remarks>
    property ShowTabListButton: Boolean read FShowTabListButton write SetShowTabListButton default False;
    /// <summary>Shows the list button only when tabs overflow (default False: always shown). <see cref="ShowTabListButton"/>
/// must be on.</summary>
    property TabListOnOverflow: Boolean read FTabListOnOverflow write SetTabListOnOverflow default False;
    /// <summary>
    ///   <c>Every how many</c> to put a dotted separator in the tab list. Default 5. <c>0</c> puts none.
    /// </summary>
    /// <remarks>
    ///   Warning: a device so <c>the eye does not lose its place</c> in a long list: with a line every five rows you
    ///   find "seventh from the top" without counting. It works like bar lines in a score.
    ///   <para>Only visible tabs are counted (tabs with <c>TabVisible</c> False are not in the list, so not counted).
    ///   The separator before "close all" at the end of the list is separate from this.</para>
    /// </remarks>
    property TabListGroupSize: Integer read FTabListGroupSize write FTabListGroupSize default 5;
    /// <summary>
    ///   Control to seat in the <c>room left after the tabs</c> in the tab line. Used to put a search box or filter
    ///   combo on the same line as the tabs. Setting it changes <c>Parent</c> to this control.
    /// </summary>
    /// <remarks>
    ///   Warning: <c>vertically it is seated centered <u>within the tab line</u>: the height is kept.</c> If taller
    ///   than the line it is shrunk to the line height, so setting the control height beforehand shows it as is.
    ///   <para>Warning: <c>horizontal size is decided by <see cref="HeaderControlWidth"/></c>: 0 uses all the remaining
    ///   room (narrows as tabs increase, hidden if no room). If larger than 0, <c>that much is taken from the tabs in
    ///   advance</c>, so the width is guaranteed however many tabs. For things that <c>must always be visible</c> like a
    ///   search box, do not use 0.</para>
    ///   <para>Warning: it is <c>to the left of the toolbar items (<see cref="ToolbarItems"/>)</c>: those are drawn
    ///   items and this is a real control, so the room is split so they do not overlap.</para>
    ///   <para>Warning: in multiline (<c>MultiLine</c>) it sits on the <c>first row</c>.</para>
    /// </remarks>
    property HeaderControl: TControl read FHeaderControl write SetHeaderControl;
    /// <summary>
    ///   Width of <see cref="HeaderControl"/> (logical value at 96DPI). <c>0 (default) means all the remaining
    ///   room</c>.
    /// </summary>
    /// <remarks>Warning: if larger than 0 that width is taken from the tabs in advance: the control does not disappear
    ///   even when tabs overflow. 0 means "use it if room remains", so it silently disappears as tabs increase.</remarks>
    property HeaderControlWidth: Integer read FHeaderControlWidth write SetHeaderControlWidth default 0;
    /// <summary>
    ///   How tab scroll arrow buttons (‹ ›) are displayed. Default <c>tsbAuto</c>: drawn only on overflow.
    ///   <c>tsbAlways</c> always takes its place and draws the unavailable direction dimmed at alpha 0.25,
    ///   and <c>tsbNever</c> draws none (scroll by wheel and keyboard only).
    /// </summary>
    /// <remarks>
    ///   Warning: the default is <c>tsbAuto</c>, so they are drawn <c>only when tabs overflow</c>. With <c>tsbAlways</c>
    ///   gray ‹ › would always take room next to a dialog's two or three tabs and look like <c>"buttons that cannot be
    ///   pressed"</c>. Document tabs show them automatically the moment they overflow.
    /// </remarks>
    property ScrollButtonMode: TTabScrollButtonMode read FScrollButtonMode write SetScrollButtonMode default tsbAuto;
    /// <summary>If tabs do not fit on one line, <c>folds them into several lines</c> and shows all.</summary>
    /// <remarks>
    ///   <para>Warning: <c>turning it on removes the left/right scroll buttons (&lt; &gt;).</c> Folded, all are visible
    ///   and there is nothing to scroll: they take no room, so tabs get that much wider.
    ///   Whatever <c>ScrollButtonMode</c> is set to, multiline wins.</para>
    ///
    ///   <para>Warning: tab bar height <c>grows by the number of rows</c>. The content area shrinks by that, so on a
    ///   form with tight height the content is pushed when tab captions get long.</para>
    ///
    ///   <para>Warning: row order is <c>tab order as is</c>. VCL <c>TPageControl</c> pulls the row containing the active
    ///   tab toward the content, so every tab selection moves whole rows and the just pressed tab jumps elsewhere.
    ///   That is not done here.</para>
    /// </remarks>
    property MultiLine: Boolean read FMultiLine write SetMultiLine default False;
    /// <summary>
    ///   Draws a border around the content (page) area. Considering the tab bar, it wraps only the area below the tab
    ///   bar (tpTop), and in the Chrome tab family (tsRounded/tsLine/tsTrapezoid/tsCompact) the side next to the tabs
    ///   is <c>broken at the active tab</c> so the active tab joins the content. The color is
    ///   <see cref="BorderColor"/> (theme 'border' if clNone). Default: False.
    /// </summary>
    /// <remarks>
    ///   Warning: if a horizontal line shows below the tabs <c>unbroken</c>, suspect first the <c>border of the control
    ///   put inside</c>, not this code: the top edge of a list or memo lands exactly there.
    /// </remarks>
    property ShowBorder: Boolean read FShowBorder write SetShowBorder default False;
    /// <summary>
    ///   Inner padding of the <c>child layout area</c> of the active page (96DPI logical px). Default 0 = none.
    /// </summary>
    /// <remarks>
    ///   Warning: differs from <see cref="TabPadding"/>: that is left/right padding of <c>tab labels</c>, and this is
    ///   how far <c>page content</c> is from the border and tab bar. It saves giving Margins every time a child is
    ///   added.
    ///   <para>To give it per side, set only that side like <c>ContentPadding.Left</c> (−1 = follow All).</para>
    /// </remarks>
    property ContentPadding: TPadding read FContentPadding write SetContentPadding;
    /// <summary>
    ///   Sides (set) of the <c>content border</c> to draw. An empty set (default) means all four (previous behavior).
    /// </summary>
    /// <remarks>
    ///   Warning: <c>different</c> from the base's <see cref="BorderEdges"/>. That is the border <c>outside the
    ///   control</c>, and this is the <c>page area</c> border drawn by <see cref="ShowBorder"/>.
    ///   The tab bar takes one side so the two cannot be merged and are kept separate.
    ///   <para>The child layout inset follows too: sides not drawn are not inset either.
    ///   If the two differ, the border is covered by children or a gap appears.</para>
    /// </remarks>
    property ContentBorderEdges: TBorderEdges read FContentBorderEdges write SetContentBorderEdges default [];
    /// <summary>
    ///   Border color of <see cref="ShowBorder"/>. With clNone (default), uses the theme token 'border'.
    /// </summary>
    property BorderColor: TColor read FBorderColor write SetBorderColor default clNone;
    /// <summary>Whether to show left/right scroll arrows when tabs overflow.</summary>
    property ShowNavButtons: Boolean read FShowNavButtons write SetShowNavButtons default True;
    /// <summary>
    ///   Holding a nav scroll button scrolls continuously (auto-repeat). Default: True.
    /// </summary>
    property ScrollAutoRepeat: Boolean read FScrollAutoRepeat write FScrollAutoRepeat default True;
    /// <summary>
    ///   Fires when the new tab [+] button is clicked. This handler must be assigned for the button to show and work.
    /// </summary>
    property OnAddTabClick: TNotifyEvent read FOnAddTabClick write FOnAddTabClick;
    /// <summary>
    ///   Tab-related options (height, style, position, padding, close style etc.)
    /// </summary>
    property TabOptions: TTabOptions read FTabOptions write SetTabOptions;
    /// <summary>
    ///   Height of <c>one row</c> of tabs (logical value at 96DPI). On screen it grows by the current scale.
    /// </summary>
    /// <remarks>
    ///   Warning: this value stays even in multiline: if reading returned the total height, one
    ///   <c>TabBarHeight := TabBarHeight</c> would <c>inflate</c> the height by the number of rows.
    ///   Warning: for the same reason reading is also a <c>logical value</c>: returning screen px would make the same
    ///   assignment grow the height 1.25 times at 125%. The height the bar actually takes on screen (px) is
    ///   <see cref="TabBarTotalHeight"/>.
    /// </remarks>
    property TabBarHeight: Integer read GetTabBarHeightSetting write SetTabBarHeight default 30;
    /// <summary>Height of one tab line: Delphi's name. The same value as <see cref="TabBarHeight"/>, and putting 0 gives
/// the default height.</summary>
    /// <remarks>
    ///   When saved it is written only as <c>TabBarHeight</c>. If the form file has both, <c>TabBarHeight</c>
    ///   (<c>TabOptions.BarHeight</c>) wins regardless of the written order.
    /// </remarks>
    property TabHeight: Integer read GetTabBarHeightSetting write SetTabHeight stored False;
    /// <summary>
    ///   Fixed width of one tab (96DPI logical px): Delphi's name. Sets <see cref="TabMinWidth"/> and
    ///   <see cref="TabMaxWidth"/> to the same value. 0 fits the text.
    /// </summary>
    /// <remarks>
    ///   When saved it is written as <c>TabMinWidth</c> and <c>TabMaxWidth</c>. If the form file also has one of them,
    ///   it wins regardless of the written order, and only the missing side takes this value.
    /// </remarks>
    property TabWidth: Integer read GetFixedTabWidth write SetFixedTabWidth stored False;
    /// <summary>
    ///   Auxiliary text shown at the left of the tab bar (status etc.). Drawn in the empty left area with taTabRight
    ///   alignment.
    /// </summary>
    property TabBarText: string read FTabBarText write SetTabBarText;
    /// <summary>
    ///   Maximum tab width (0 means no limit)
    /// </summary>
    property TabMaxWidth: Integer read GetTabMaxWidth write SetTabMaxWidth default 0;
    /// <summary>
    ///   Minimum tab width
    /// </summary>
    property TabMinWidth: Integer read GetTabMinWidth write SetTabMinWidth default 0;
    /// <summary>
    ///   Left/right tab padding
    /// </summary>
    property TabPadding: Integer read GetTabPadding write SetTabPadding default 14;
    /// <summary>From which side of the bar tabs are filled (default left).</summary>
    property TabAlignment: TTabAlignment read GetTabAlignment write SetTabAlignment default taTabLeft;
    /// <summary>Margin on the side where the first tab starts (px). Default 8.
    ///   <c>Follows the alignment direction</c>: left margin for left alignment (taTabLeft), right margin for right
    ///   alignment (taTabRight). So with right placement the last (rightmost) tab does not stick to the edge.</summary>
    property TabMarginStart: Integer read GetTabMarginStart write SetTabMarginStart default 8;
    /// <summary>
    ///   Tab bar position (tpTop, tpBottom, tpLeft, tpRight)
    /// </summary>
    /// <remarks>
    ///   Warning: left and right draw the <c>top tab line rotated as is</c>: shape, spacing and scroll buttons are the
    ///   same as the top, only the direction differs. A real control placed on the tab line
    ///   (<see cref="HeaderControl"/>) cannot be rotated and is hidden on a vertical strip.
    /// </remarks>
    property TabPosition: TTabPosition read GetTabPosition write SetTabPosition default tpTop;
    /// <summary>
    ///   Tab rendering style
    /// </summary>
    property TabStyle: TTabStyle read GetTabStyle write SetTabStyle default tsLine;
    /// <summary>
    ///   Tab close button display style
    /// </summary>
    property TabCloseStyle: TTabCloseStyle read GetTabCloseStyle write SetTabCloseStyle default tcsNone;
  public
    { Not streamable: runtime only. }
    /// <summary>Page count.</summary>
    property TabCount: Integer read GetTabCount;
    /// <summary>Page count. Same as <see cref="TabCount"/> (the place of the standard
/// <c>TPageControl.PageCount</c>).</summary>
    property PageCount: Integer read GetTabCount;
    /// <summary>
    ///   Tab sheet array access
    /// </summary>
    property Tabs[AIndex: Integer]: TPageTabSheet read GetTab;
    /// <summary>
    ///   Accesses a page by index. Another name for the same thing as <see cref="Tabs"/>.
    /// </summary>
    /// <remarks>
    ///   Warning: the same place as the standard <c>TPageControl.Pages</c>: kept so code written with this name moves as
    ///   is. New code uses <see cref="Tabs"/> (the name shows that the tab strip and pages are the same thing).
    /// </remarks>
    property Pages[AIndex: Integer]: TPageTabSheet read GetTab;

    /// <summary>
    ///   Returns tab order, pinned and visible state and the active tab in one JSON chunk.
    /// </summary>
    /// <returns>JSON that can be given back to <see cref="LoadLayout"/> as is. For keeping in a settings file.</returns>
    /// <remarks>
    ///   Warning: tabs are <c>not identified by caption</c>: translation would break the match and the layout would
    ///   silently disappear. The identifier is <see cref="TPageTabSheet.GetTabId"/> first (when a derived class returns
    ///   a GUID etc.), and if empty the component <c>Name</c>. <c>Tabs with neither are left out of the save</c> (they
    ///   cannot be told apart on restore, so saving would be useless).
    /// </remarks>
    function  SaveLayout: string;
    /// <summary>
    ///   Reads JSON made by <see cref="SaveLayout"/> and restores tab order, pinned, visible and active tab.
    /// </summary>
    /// <param name="AJson">Saved JSON. Does nothing if empty or in the wrong format.</param>
    /// <remarks>
    ///   Tabs in the JSON but not present now are skipped. Conversely <c>tabs not in the JSON are not deleted</c> but
    ///   pushed behind the saved tabs: so tabs added in a new version do not disappear.
    /// </remarks>
    procedure LoadLayout(const AJson: string);

    /// <summary>Sum of all tab widths (px). Gaps between tabs are not included.</summary>
    /// <remarks>
    ///   Warning: together with <c>TabsAreaWidth</c>, a value opened to check from outside "do all tabs fit". Tab width
    ///   is decided by caption, icon, close button and minimum width together and is <c>measured once and cached</c>,
    ///   so changing options <c>after</c> adding tabs is silently not applied: exposed so that mistake can be caught by
    ///   automated checks.
    /// </remarks>
    property TabsTotalWidth: Integer read GetTotalTabsWidth;
    /// <summary>Horizontal width where tabs can be placed (px). Excludes the left/right buttons and toolbar area.</summary>
    property TabsAreaWidth: Integer read GetTabsAreaWidth;
    /// <summary>
    ///   Whether the left/right scroll buttons are on now. <c>False</c> if tabs fit in the area.
    /// </summary>
    /// <remarks>
    ///   Warning: scroll buttons showing on a four-tab dialog is <c>a sign of a wrong width setting</c>.
    ///   Not something for a person to eyeball each time but something to block by a check.
    /// </remarks>
    property NavButtonsVisible: Boolean read NavButtonsActive;
    /// <summary>
    ///   List of toolbar items
    /// </summary>
    property ToolbarItems: TToolbarItems read FToolbarItems write SetToolbarItems;
    /// <summary>Tab right-click menu. The app adds its own items here <c>once</c>.</summary>
    /// <remarks>Warning: set enabled state in the item's <c>OnUpdate</c>: called just before the popup opens.
    ///   The tab the menu points to is <see cref="ContextTabIndex"/>.</remarks>
    property TabMenu: TPopupMenu read FContextMenu;
    /// <summary>Index of the tab the tab right-click menu points to. -1 if none.</summary>
    /// <remarks>Warning: read it inside the handling of a pressed menu item. If the tab was removed meanwhile it may be
    ///   -1 or out of range, so check before use.</remarks>
    property ContextTabIndex: Integer read FContextTabIndex;

  published
    /// <summary>
    ///   Event before closing a tab. Setting <c>AAllow</c> to False cancels closing.
    /// </summary>
    property OnBeforeTabClose: TBeforeTabCloseEvent read FOnBeforeTabClose write FOnBeforeTabClose;
    /// <summary>
    ///   Event to draw tabs directly with Direct2D. Called just before the default rendering of each tab. Setting
    ///   ADone := True omits the default rendering and applies only the user's drawing. See <see cref="TTabDrawEvent"/>.
    /// </summary>
    property OnPaintTab: TTabDrawEvent read FOnPaintTab write FOnPaintTab;
    /// <summary>The app draws tabs with GDI. <see cref="OnDrawTab"/> is called for every visible tab.</summary>
    /// <remarks>Warning: tab text, icon and close button are all the app's job, and if there is a close button its place
    ///   is still pressable. The picture following the cursor while dragging is an ordinary tab.</remarks>
    property OwnerDraw;
    /// <summary><c>Control</c> is this page control: <c>(Control as TPageControl).Pages[TabIndex].Caption</c>.</summary>
    property OnDrawTab;
    /// <summary>
    ///   Tab hover preview content callback. Used when TabOptions.ShowPreview is on.
    ///   Fill title/footer/thumbnail. See <see cref="TTabPreviewEvent"/>.
    /// </summary>
    property OnTabPreview: TTabPreviewEvent read FOnTabPreview write FOnTabPreview;
    /// <summary>
    ///   Fires when a tab is dragged out of the bar to detach it (tear-off). Requires the pcoAllowTabDetach option.
    ///   See <see cref="TTabDetachEvent"/>.
    /// </summary>
    property OnTabDetach: TTabDetachEvent read FOnTabDetach write FOnTabDetach;
    /// <summary>
    ///   Fires every time the mouse moves while dragging a tab. Requires the pcoAllowTabDetach option.
    ///   See <see cref="TTabDragMoveEvent"/>.
    /// </summary>
    property OnTabDragMove: TTabDragMoveEvent read FOnTabDragMove write FOnTabDragMove;
    /// <summary>
    ///   Fires when the tab drag ends (on release): comes <c>before</c> <see cref="OnTabDetach"/>.
    /// </summary>
    /// <remarks>Remove here the "drop spot" indication shown by OnTabDragMove.</remarks>
    property OnTabDragEnd: TNotifyEvent read FOnTabDragEnd write FOnTabDragEnd;
    /// <summary>
    ///   Fires <c>after</c> the active tab changes. <see cref="ActiveTabIndex"/> already has the new value.
    /// </summary>
    /// <remarks>
    ///   To receive with a lambda outside a form (dialog helpers building a window with one function etc.):
    ///   <c>OnTabChange := MapEvent(LPages, procedure(Sender: TObject; AIndex: Integer) ...)</c>.
    /// </remarks>
    property OnTabChange: TPageTabChangeEvent read FOnTabChange write FOnTabChange;
    /// <summary><c>Just before</c> the user moves to another tab (mouse, keyboard, accessibility). Block with
/// <c>AAllowChange := False</c>.</summary>
    /// <remarks>The old tab is still selected: a good place to validate input. Does not fire when moving by code (same as
    /// Delphi).</remarks>
    property OnChanging;
    /// <summary>
    ///   After the <c>user</c> moves to another tab (mouse, keyboard, accessibility): Delphi
    ///   <c>TPageControl.OnChange</c>. Does not fire when moving by code.
    /// </summary>
    /// <remarks>To receive whoever moves, use <see cref="OnTabChange"/>: with both attached, that one comes first
    /// (before the sheet is visible). When this event comes the new sheet is visible.</remarks>
    property OnChange;

    /// <summary>
    ///   Fires when Modified of any tab changes. Sender = TPageTabSheet instance.
    ///   Fires for the active tab and all tabs: filtering for the active tab is the handler's responsibility.
    ///   Use: automatic enabled/disabled update of cmd.save / cmd.save_all.
    /// </summary>
    property OnTabModifiedChanged: TNotifyEvent read FOnTabModifiedChanged write FOnTabModifiedChanged;
    /// <summary>
    ///   Event on closing a tab
    /// </summary>
    property OnTabClose: TPageTabChangeEvent read FOnTabClose write FOnTabClose;

    property Align;
    property AlignWithMargins;
    /// <summary>Body background color. If it is just the theme's color, not written to the form file.</summary>
    property Color stored IsColorStored;
    property Height;
    property Margins;
    /// <summary>A tab stop by default because the tab bar changes tabs by key.</summary>
    property TabStop default True;
    property Visible;
    property Width;
  end;

implementation

{$REGION 'uses'}
uses
  System.IOUtils,
  System.Json,
  System.JsonHelpers,
  Vcl.BitmapRaster,   { FillBitmap32 — GDI 없이 DIB 단색 채우기 }
  Vcl.FormFile,       { IsAlsoSetByFormFile }
  Vcl.ButtonRender,   { DrawDropChevronAt — 드롭다운 꺾쇠 공용 글리프 }
  System.CrashReport,
  System.Lang,
  System.Log,
  Vcl.Style,
  Vcl.Svg,
  System.Utils;
{$ENDREGION}

const
  { 드래그 고스트 — per-pixel alpha 위에 얹는 전체 불투명도. }
  DRAG_GHOST_OPACITY = 220;
  { detach 미리보기 고스트의 최대 크기(96DPI 논리값). 비율은 유지한다. }
  DETACH_PREVIEW_MAXW = 240;
  DETACH_PREVIEW_MAXH = 160;

  TAB_BAR_H       = 30;
  { 주의: 기본값은 <b>다이얼로그(속성 페이지)</b> 기준이다 — 페이지 컨트롤 사용처의 다수가
    설정/편집 대화상자이고, 그쪽은 캡션에 맞는 아담한 탭이 맞다. 문서 탭(셸의 열린
    문서, 지노그램 문서 등)은 넓은 탭·닫기 버튼을 <b>직접 켠다</b>(TabMinWidth·
    TabPadding·TabCloseStyle). 반대로 두면 문서용 기본값(닫기 ×·넓은 폭)이 모든 대화상자
    탭에 상속되어, 대화상자마다 기본값을 되끄게 된다. }
  TAB_H_PADDING   = 14;
  TAB_COLOR_TAG_W = 14;  { 색상 태그 원이 있을 때 왼쪽 추가 여백 }
  TAB_ICON_SIZE   = 16;
  TAB_ICON_GAP    = 5;
  TAB_CLOSE_SIZE  = 16;
  { 닫기 버튼 글리프 우측 여백(탭 오른쪽 가장자리까지).
    주의: ×는 오른쪽에 붙인다. 16 처럼 <b>글리프 반지름(8)만큼</b> 더 밀면 눈에는 ×가 탭
    한가운데쯤에 떠 있는 것처럼 보인다. }
  TAB_CLOSE_MARGIN = 8;
  { 캡션과 닫기 버튼 사이 간격. 닫기 자리가 있는 탭은 오른쪽 여백(Padding) 대신 이 간격 + 버튼 + 오른쪽
    여백(TAB_CLOSE_MARGIN)을 잡는다 — 여백을 따로 더하면 ×의 자리와 여백이 겹으로 붙어 탭이 넓어진다. }
  TAB_CLOSE_GAP = 4;
  TAB_MIN_W      = 0;   { 0 = 캡션+패딩이 폭을 정한다(다이얼로그 기본) }
  { UIA 닫기 버튼 자식 요소의 Id 오프셋. 탭 아이템 Id(0..탭수-1)와 겹치지 않게 큰 값을 쓴다 —
    닫기 버튼 Id = UIA_CLOSE_ID_BASE + 탭인덱스. UIAElementInvoke 가 이 경계로 선택/닫기를 가른다. }
  UIA_CLOSE_ID_BASE = 100000;
  TAB_COMPACT_PAD = 8;    { [tsCompact] 텍스트 좌우 여백 — 좁은 폼 에디터형 탭 }
  TAB_MODIFIED_DOT = 6;   { Modified 표시 점 지름(96DPI 논리값) }
  TAB_MODIFIED_GAP = 5;   { 캡션과 표시 점 사이 간격(96DPI 논리값) }
  { 변경 표시 점의 <b>탭 왼쪽 가장자리</b>로부터의 거리(96DPI 논리값).
    주의: <b>점은 캡션을 따라다니지 않고 왼쪽에 바짝 붙는다</b>.
    캡션은 탭 한가운데 서므로, 점을 캡션 앞에 붙이면 <b>제목 길이에 따라 점의 x 가 탭마다
    달라진다</b> — 여러 탭을 훑으며 「어느 것이 안 저장됐나」를 읽기 어렵다. }
  TAB_MODIFIED_LEFT = 10;
  SCROLL_STEP    = 80;

  { 스크롤 버튼 연속 누르기(auto-repeat) }
  SCROLL_TIMER_ID    = 41;
  SCROLL_REPEAT_DELAY    = 350;   { 첫 반복까지 지연(ms) }
  SCROLL_REPEAT_INTERVAL = 70;    { 반복 간격(ms) }

  { 탭 hover 미리보기 }
  PREVIEW_TIMER_ID = 42;
  PREVIEW_DELAY    = 500;   { hover 후 미리보기 표시까지 지연(ms) }

  { WM_TAB_ACTION wParam }
  TAB_ACT_CLOSE        = 1;
  TAB_ACT_CLOSE_OTHERS = 2;
  TAB_ACT_CLOSE_RIGHT  = 3;
  TAB_ACT_CLOSE_ALL    = 4;
  TAB_ACT_ACTIVATE     = 5;

  BTN_DIAM       = 20;
  BTN_GAP        = 6;
  BTN_MARGIN     = 6;
  DIVIDER_WIDTH  = 12;
  SPLIT_ARROW_W  = 16;
  DRAG_THRESHOLD = 5;

{$REGION 'TTabPreviewWindow'}
{ 탭 hover 미리보기 창 — 비모달·NOACTIVATE 플로팅 창(툴팁류). 헤더(제목)+썸네일+푸터를 GDI 로 렌더. }

type
  TTabPreviewWindow = class(TCustomWinForm)
  private
    FImage: TBitmap;      // 표시할 내용 이미지 사본(소유). 창은 비율 유지해 축소 표시.
  protected
    procedure CreateParams(var AParams: TCreateParams); override;
    procedure Paint; override;
  public
    constructor CreatePreview;
    destructor Destroy; override;
    /// <summary>미리보기를 띄운다. <paramref name="AAnchorRight"/> 면 AScreenX 가 창의 <b>오른쪽</b> 끝이다(오른쪽 탭 띠).</summary>
    procedure ShowImage(AScreenX, AScreenY: Integer; AImage: TBitmap; AAnchorRight: Boolean = False);
    procedure HidePreview;

    /// <summary>포커스를 줄 수 있을 때만 준다 — 받을 수 없는 상태면 조용히 넘어갑니다.</summary>
    /// <remarks>
    ///   주의: VCL <c>SetFocus</c> 는 숨김·비활성 상태에서 <c>EInvalidOperation</c> 을 던진다.
    ///   포커스는 편의 동작이라 실패가 예외일 이유가 없다.
    /// </remarks>
    procedure SetFocus; override;
  end;

constructor TTabPreviewWindow.CreatePreview;
begin
  inherited CreateNew(nil);

  { 주의: VCL 의 <c>CreateNew</c> 는 DPI 를 맞춰 주지 않는다. 아래 <c>Sc()</c> 와
    <c>ShowImage</c> 의 최대 크기가 <c>CurrentPPI</c> 를 쓰므로 여기서 맞춰 둔다. }
  ScaleForCurrentDPI;

  BorderStyle := bsNone;
  FormStyle := fsStayOnTop;
  Position := poDesigned;
  FImage := TBitmap.Create;   // 창이 소유하는 이미지 사본
  FImage.PixelFormat := pf32bit;
end;

destructor TTabPreviewWindow.Destroy;
begin
  FImage.Free;
  inherited;
end;

procedure TTabPreviewWindow.SetFocus;
begin
  if not CanTakeFocus(Self) then
  begin
    Exit;
  end;

  inherited SetFocus;
end;

procedure TTabPreviewWindow.CreateParams(var AParams: TCreateParams);
begin
  inherited;
  AParams.Style := WS_POPUP;
  // NOACTIVATE — 포커스를 뺏지 않아 hover 중에도 부모 창이 활성 유지.
  AParams.ExStyle := WS_EX_TOOLWINDOW or WS_EX_TOPMOST or WS_EX_NOACTIVATE;
  AParams.WindowClass.Style := AParams.WindowClass.Style or CS_DROPSHADOW;
end;

procedure TTabPreviewWindow.ShowImage(AScreenX, AScreenY: Integer; AImage: TBitmap; AAnchorRight: Boolean);
const
  MAXW = 360;   // 미리보기 최대 폭
  MAXH = 260;   // 미리보기 최대 높이
  RADIUS = 12;  // 둥근 모서리 반경
begin
  if (AImage = nil) or (AImage.Width <= 0) or (AImage.Height <= 0) then
  begin
    Exit;
  end;

  FImage.Assign(AImage);   // 사본 보관 → 소비자 임시 비트맵 즉시 해제 가능

  { 주의: 상자 크기는 <b>96DPI 기준 논리값</b>이다. 올려 주지 않으면 고배율 화면에서
    미리보기만 손톱만 하게 나온다. }
  var LMaxW := MulDiv(MAXW, CurrentPPI, 96);
  var LMaxH := MulDiv(MAXH, CurrentPPI, 96);

  // 실제 가로x세로 비율 유지하며 최대 크기에 맞춰 축소(확대는 안 함).
  var LScale := Min(LMaxW / AImage.Width, LMaxH / AImage.Height);
  if LScale > 1.0 then
    LScale := 1.0;

  var LW := Round(AImage.Width * LScale);
  var LH := Round(AImage.Height * LScale);
  if LW < MulDiv(40, CurrentPPI, 96) then
    LW := MulDiv(40, CurrentPPI, 96);
  if LH < MulDiv(30, CurrentPPI, 96) then
    LH := MulDiv(30, CurrentPPI, 96);

  if AAnchorRight then
  begin
    Dec(AScreenX, LW);
  end;

  // 모니터 경계 클램프.
  var LMon := Screen.MonitorFromPoint(Point(AScreenX, AScreenY));
  if LMon <> nil then
  begin
    if AScreenX + LW > LMon.WorkareaRect.Right then
      AScreenX := LMon.WorkareaRect.Right - LW;
    if AScreenY + LH > LMon.WorkareaRect.Bottom then
      AScreenY := LMon.WorkareaRect.Bottom - LH;
    if AScreenX < LMon.WorkareaRect.Left then
      AScreenX := LMon.WorkareaRect.Left;
  end;

  if not HandleAllocated then
    HandleNeeded;

  SetBounds(AScreenX, AScreenY, LW, LH);
  // 둥근 모서리 — 창 리전을 라운드 사각형으로 클리핑(+1 은 우/하 경계 포함).
  { 주의: 모서리 반경도 논리값이다 — 안 올리면 고배율에서 모서리가 각지게 보인다. }
  var LRadius := MulDiv(RADIUS, CurrentPPI, 96);
  SetWindowRgn(Handle, CreateRoundRectRgn(0, 0, LW + 1, LH + 1, LRadius, LRadius), True);

  ShowWindow(Handle, SW_SHOWNOACTIVATE);
  Visible := True;
  Invalidate;
  Repaint;
end;

procedure TTabPreviewWindow.HidePreview;
begin
  if HandleAllocated then
    ShowWindow(Handle, SW_HIDE);
  Visible := False;
end;

procedure TTabPreviewWindow.Paint;
const
  RADIUS = 12;
begin
  { 정식 그리기 경로인 D2D 로 그린다 — 이 창은 TCustomWinForm 파생이라 BeginD2DPaint 가 없어
    창 DC 에 렌더타깃을 직접 붙인다. }
  var LD2D := TD2DCanvas.Create;
  try
    if not LD2D.BeginDraw(Canvas, ClientRect) then
    begin
      Exit;
    end;

    try
      { 내용 이미지를 창 전체에 비율 그대로 채운다(창 크기가 이미 비율 유지). }
      if (FImage <> nil) and (FImage.Width > 0) and (FImage.Height > 0) then
      begin
        { 주의: DrawBitmap 은 픽셀을 한 줄씩 옮기므로 큰 그림에는 비싸다. 여기 이미지는
          ShowImage 가 최대 360x260(96DPI 기준)으로 이미 줄여 둔 것이고, 미리보기 창은
          hover 동안 정적이라 다시 그릴 일이 드물어 그대로 그려도 된다. }
        LD2D.DrawBitmap(FImage, ClientRect);
      end;

      { 둥근 테두리 — GDI RoundRect 는 모서리가 계단진다.
        주의: 인자 순서는 (사각, 반경, 색, 알파, 두께)다. }
      var LRadius := MulDiv(RADIUS, CurrentPPI, 96);
      LD2D.DrawRoundRectOutline(ClientRect, LRadius, Theme('border'));
    finally
      LD2D.EndDraw;
    end;
  finally
    LD2D.Free;
  end;
end;

{$ENDREGION}

{$REGION 'TToolbarItem'}
constructor TToolbarItem.Create(ACollection: TCollection);
begin
  inherited;

  FColor := clNone;
  FEnabled := True;
  FVisible := True;
  FKind := tikButton;
end;

procedure TToolbarItem.DoClick;
begin
  InvokeClick;
end;

function TToolbarItem.GetDisplayName: string;
begin
  if FCaption <> '' then
  begin
    Result := FCaption;
  end
  else
  if FIconText <> '' then
  begin
    Result := FIconText;
  end
  else
  begin
    Result := inherited GetDisplayName;
  end;
end;

procedure TToolbarItem.SetCaption(const AValue: string);
begin
  if FCaption <> AValue then
  begin
    FCaption := AValue;
    Changed(False);
  end;
end;

procedure TToolbarItem.SetEnabled(AValue: Boolean);
begin
  if FEnabled <> AValue then
  begin
    FEnabled := AValue;
    Changed(False);
  end;
end;

procedure TToolbarItem.SetIconText(const AValue: string);
begin
  if FIconText <> AValue then
  begin
    FIconText := AValue;
    Changed(False);
  end;
end;

procedure TToolbarItem.SetKind(AValue: TToolbarItemKind);
begin
  if FKind <> AValue then
  begin
    FKind := AValue;
    Changed(False);
  end;
end;

{ 빌려 쓰는 메뉴: 해제되면 도구모음이 통지를 받아 놓는다(TPageControl.Notification) }
procedure TToolbarItem.SetDropdownMenu(AValue: TPopupMenu);
begin
  FDropdownMenu := AValue;
  if Assigned(AValue) and Assigned(Collection) and (Collection.Owner is TComponent) then
  begin
    AValue.FreeNotification(TComponent(Collection.Owner));
  end;
end;

procedure TToolbarItem.SetVisible(AValue: Boolean);
begin
  if FVisible <> AValue then
  begin
    FVisible := AValue;
    Changed(False);
  end;
end;

{ TToolbarItems }

procedure TToolbarItems.Update(AItem: TCollectionItem);
begin
  inherited Update(AItem);

  var LOwner := GetOwner;
  if LOwner is TControl then
  begin
    TControl(LOwner).Invalidate;
  end;
end;

procedure TToolbarItem.SetColor(AValue: TColor);
begin
  if FColor <> AValue then
  begin
    FColor := AValue;
    Changed(False);   { 컬렉션의 Update 가 소유 컨트롤을 다시 그린다 }
  end;
end;

procedure TToolbarItem.SetMinWidth(AValue: Integer);
begin
  if FMinWidth <> AValue then
  begin
    FMinWidth := AValue;
    Changed(False);   { 컬렉션의 Update 가 소유 컨트롤을 다시 그린다 }
  end;
end;

constructor TToolbarItems.Create(AOwner: TPersistent);
begin
  inherited Create(AOwner, TToolbarItem);
end;

function TToolbarItems.Add: TToolbarItem;
begin
  Result := TToolbarItem(inherited Add);
end;

function TToolbarItems.GetItem(AIndex: Integer): TToolbarItem;
begin
  Result := TToolbarItem(inherited Items[AIndex]);
end;

procedure TToolbarItems.SetItem(AIndex: Integer; AValue: TToolbarItem);
begin
  inherited SetItem(AIndex, AValue);
end;

{ TPageTabSheet }

{$ENDREGION}

{$REGION 'TPageTabSheet'}
resourcestring
  SPageIndexOutOfRangeFormat = 'PageIndex %d 은(는) 0~%d 범위를 벗어났습니다';

constructor TPageTabSheet.Create(AOwner: TComponent);
begin
  inherited;
  ControlStyle := ControlStyle + [csAcceptsControls, csOpaque];
  FColorTag := clNone;
  FTabColor := clNone;
  FImageIndex := -1;
  FModified := False;
  FTabVisible := True;
  Visible := False;

  FScroll := TScrollController.Create(Self);
  FScroll.ScrollBarVisible := sbvBoth;
  FScroll.OnScroll := DoScrollChanged;

  { ThemeChanged 만으로는 부족하다 — 처음부터 어두운 테마면 바뀔 일이 없어 clBtnFace 로 남는다 }
  GiveColor(Theme('bg'));
end;

destructor TPageTabSheet.Destroy;
begin
  FreeAndNil(FScroll);
  inherited;
end;

procedure TPageTabSheet.CaptionChanged;
begin
  inherited;

  FCachedWidth := 0;
  if FPageControl <> nil then
  begin
    FPageControl.TabWidthChanged;
  end;
end;

procedure TPageTabSheet.SetColorTag(AValue: TColor);
begin
  if FColorTag <> AValue then
  begin
    FColorTag := AValue;

    { 주의: 폭 캐시도 버린다 — GetTabWidth 가 색 점 자리를 더하므로, 캡션으로 잰 뒤에 색이 붙으면
      PaintTab 이 그 자리를 빼면서 캡션이 잘린다. }
    FCachedWidth := 0;

    { 탭 왼쪽 색 막대가 이 값으로 그려진다 — 바꾸면 다시 그려야 한다. }
    if FPageControl <> nil then
    begin
      FPageControl.TabWidthChanged;
    end;
  end;
end;

procedure TPageTabSheet.SetTabColor(AValue: TColor);
begin
  if FTabColor <> AValue then
  begin
    FTabColor := AValue;

    if FPageControl <> nil then
    begin
      FPageControl.Invalidate;
    end;
  end;
end;

{ 페이지를 꽉 채운 컨트롤 하나가 알려 주는 바탕색. 없으면 clNone. }
function TPageTabSheet.FilledColor: TColor;
begin
  Result := clNone;

  for var I := 0 to ChildCount - 1 do
  begin
    var LChild := Children[I];

    if LChild.Visible and (LChild.Align = alClient) then
    begin
      Exit(LChild.SurfaceColor);
    end;
  end;
end;

procedure TPageTabSheet.SetPinned(AValue: Boolean);
begin
  if FPinned = AValue then
  begin
    Exit;
  end;

  { 주의: 고정은 <b>재배치를 동반한다</b>(고정 탭은 왼쪽으로 모인다). 필드만 바꾸면
    값과 화면이 어긋나므로 재배치까지 하는 PinTab 을 경유한다.
    주의: PinTab 은 필드(FPinned)를 직접 쓰므로 여기로 되돌아오지 않는다. }
  if FPageControl <> nil then
  begin
    FPageControl.PinTab(FPageControl.FTabs.IndexOf(Self), AValue);
  end
  else
  begin
    FPinned := AValue;
  end;
end;

procedure TPageTabSheet.SetIconName(const AValue: string);
begin
  if FIconName <> AValue then
  begin
    FIconName := AValue;
    FCachedWidth := 0;
    if (FPageControl <> nil) then
      FPageControl.TabWidthChanged;
  end;
end;

procedure TPageTabSheet.SetImageIndex(AValue: Integer);
begin
  if FImageIndex <> AValue then
  begin
    FImageIndex := AValue;
    FCachedWidth := 0;
    if (FPageControl <> nil) then
      FPageControl.TabWidthChanged;
  end;
end;

procedure TPageTabSheet.SetTabVisible(AValue: Boolean);
begin
  if FTabVisible = AValue then
  begin
    Exit;
  end;

  FTabVisible := AValue;
  FCachedWidth := 0;

  if FPageControl = nil then
  begin
    Exit;
  end;

  { 지금 열린 탭을 감추면 보이는 탭으로 옮긴다 — 페이지가 하나도 안 보이는 상태를 만들지 않는다. }
  if not FTabVisible and (FPageControl.ActivePage = Self) then
  begin
    FPageControl.ActivateNearestVisibleTab(FPageControl.FTabs.IndexOf(Self));
  end;

  FPageControl.InvalidateTabMetrics;
end;

procedure TPageTabSheet.SetHighlighted(AValue: Boolean);
begin
  if FHighlighted <> AValue then
  begin
    FHighlighted := AValue;
    if Assigned(FPageControl) then
    begin
      FPageControl.Invalidate;
    end;
  end;
end;

procedure TPageTabSheet.SetPageControl(AValue: TPageControl);
begin
  if FPageControl = AValue then
  begin
    Exit;
  end;

  if Assigned(AValue) then
  begin
    { 다른 컨트롤에 있었으면 InsertTabSheet 가 거기서 떼어 온다 }
    AValue.InsertTabSheet(Self, -1, False);
  end
  else
  begin
    FPageControl.ExtractTabSheet(Self);
    Parent := nil;
  end;
end;

function TPageTabSheet.GetPageIndex: Integer;
begin
  Result := if Assigned(FPageControl) then FPageControl.IndexOfTab(Self) else -1;
end;

procedure TPageTabSheet.SetPageIndex(AValue: Integer);
begin
  if not Assigned(FPageControl) then
  begin
    Exit;
  end;

  if (AValue < 0) or (AValue >= FPageControl.PageCount) then
  begin
    raise EListError.CreateFmt(SPageIndexOutOfRangeFormat, [AValue, FPageControl.PageCount - 1]);
  end;

  FPageControl.MoveTab(PageIndex, AValue);
end;

procedure TPageTabSheet.SetModified(AValue: Boolean);
begin
  if FModified <> AValue then
  begin
    FModified := AValue;
    FCachedWidth := 0;
    if (FPageControl <> nil) then
    begin
      FPageControl.TabWidthChanged;
      if Assigned(FPageControl.FOnTabModifiedChanged) then
        FPageControl.FOnTabModifiedChanged(Self);
    end;
    if Assigned(FOnModifiedChanged) then
      FOnModifiedChanged(Self);
  end;
end;

function TPageTabSheet.PaintedBgColor: TColor;
begin
  { Paint 와 <b>같은 규칙</b> — 미지정이면 기존 Color 폴백. }
  if not ResolveStyleColor(ResolvedStyle(ssNormal).Bg, PlainColor, Result) then
  begin
    Result := ParentBgColor;
  end;
end;

function TPageTabSheet.IsDefaultColor(AValue: TColor): Boolean;
begin
  { 테마 바탕을 넣는 것은 새 시트가 가진 값 그대로다 — 테마를 계속 따른다 }
  Result := inherited IsDefaultColor(AValue) or (AValue = Theme('bg'));
end;

function TPageTabSheet.ChosenColor(out AColor: TColor): Boolean;
begin
  Result := inherited ChosenColor(AColor) or (Assigned(FPageControl) and FPageControl.ChosenColor(AColor));
end;

procedure TPageTabSheet.ColorApplied;
begin
  inherited;

  { 돌려놓는 값이다 — 이 컨트롤은 정하지 않았을 때 Color 가 곧 칠하는 테마 바탕이다 }
  if (PlainColor = clNone) or (PlainColor = clDefault) then
  begin
    GiveColor(Theme('bg'));
  end;
end;

function TPageTabSheet.PaintsChosenColor: Boolean;
begin
  Result := True;
end;

procedure TPageTabSheet.DoPaintD2D(ACanvas: TD2DCanvas);
begin
  { 시트 콘텐츠 배경 box — 미지정 시 기존 Color 폴백 = 회귀 0 }
  var LStyle := ResolvedStyle(ssNormal);
  var LBgCol: TColor;
  if ResolveStyleColor(LStyle.Bg, PlainColor, LBgCol) then
  begin
    D2D.Clear(LBgCol);
  end;

  { D2D 스크롤바 오버레이 — EndDraw 전에 D2D 세션 안에서 그린다.
    SetViewport/SetContentSize 는 Paint 에서 호출 금지(무한루프) — Resize/WMSize 경유. }
  if Assigned(FScroll) then
  begin
    FScroll.Paint(D2D);
  end;
end;

procedure TPageTabSheet.ThemeChanged;
begin
  var LChosen: TColor;
  if not inherited ChosenColor(LChosen) then
  begin
    GiveColor(Theme('bg'));
  end;
  inherited;
end;

procedure TPageTabSheet.AdjustClientRect(var ARect: TRect);
begin
  inherited;

  // 예약 폭은 컨트롤러가 그리는 띠 폭과 같아야 한다 — 따로 박은 상수(10)는 그려지는 띠와 어긋났다.
  if Assigned(FScroll) and FScroll.HasV then
  begin
    Dec(ARect.Right, FScroll.EffectiveScrollBarWidth);
  end;

  if Assigned(FScroll) and FScroll.HasH then
  begin
    Dec(ARect.Bottom, FScroll.EffectiveScrollBarWidth);
  end;
end;

procedure TPageTabSheet.CMMouseEnter(var AMsg: TMessage);
begin
  inherited;

  if Assigned(FScroll) then
  begin
    FScroll.MouseEnter;
  end;
end;

procedure TPageTabSheet.CMMouseLeave(var AMsg: TMessage);
begin
  inherited;

  if Assigned(FScroll) then
  begin
    FScroll.MouseLeave;
  end;
end;

procedure TPageTabSheet.CMMouseWheel(var AMsg: TCMMouseWheel);
begin
  if Assigned(FScroll) and FScroll.MouseWheel(AMsg.ShiftState, AMsg.WheelDelta) then
  begin
    AMsg.Result := 1;
  end
  else
  begin
    inherited;
  end;
end;

procedure TPageTabSheet.DoScrollChanged(Sender: TObject);
var
  LDX: Integer;
  LDY: Integer;
begin
  if not Assigned(FScroll) then
  begin
    Exit;
  end;

  LDX := FLastOffsetX - FScroll.OffsetX;
  LDY := FLastOffsetY - FScroll.OffsetY;
  FLastOffsetX := FScroll.OffsetX;
  FLastOffsetY := FScroll.OffsetY;

  if (LDX <> 0) or (LDY <> 0) then
  begin
    ScrollBy(LDX, LDY);
  end;
end;

procedure TPageTabSheet.MouseDown(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer);
begin
  if Assigned(FScroll) and FScroll.MouseDown(AButton, AShift, AX, AY) then
  begin
    Exit;
  end;

  inherited MouseDown(AButton, AShift, AX, AY);
end;

procedure TPageTabSheet.MouseMove(AShift: TShiftState; AX, AY: Integer);
begin
  if Assigned(FScroll) and FScroll.MouseMove(AShift, AX, AY) then
  begin
    Exit;
  end;

  inherited MouseMove(AShift, AX, AY);
end;

procedure TPageTabSheet.MouseUp(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer);
begin
  if Assigned(FScroll) and FScroll.MouseUp(AButton, AShift, AX, AY) then
  begin
    Exit;
  end;

  inherited MouseUp(AButton, AShift, AX, AY);
end;

procedure TPageTabSheet.Resize;
begin
  inherited;
  UpdateScrollRange;
end;

procedure TPageTabSheet.UpdateScrollRange;
var
  LContentW: Integer;
  LContentH: Integer;
begin
  if not HandleAllocated then
  begin
    Exit;
  end;

  if not Assigned(FScroll) then
  begin
    Exit;
  end;

  LContentW := 0;
  LContentH := 0;

  if ControlCount > 0 then
  begin
    for var I := 0 to ControlCount - 1 do
    begin
      var LCtrl := Controls[I];

      { 주의: <b>보이지 않는 자식은 세지 않는다.</b> 숨겨 둔 컨트롤이 클라이언트 밖에 서 있으면
        (열 때 자리를 잡으려고 <c>Top</c> 을 미리 크게 준 패널 같은 것) 그것만으로 내용이
        커졌다고 판단해 <b>시트가 제 스크롤바를 하나 더 그린다</b> — 화면에는 아무것도 없는데
        스크롤바만 둘이 된다.
        정렬(<c>AlignControls</c>)도 보이지 않는 컨트롤은 건너뛰므로, 그 자리는 <b>배치에
        참여하지 않는 좌표</b>다 — 범위 계산에 넣을 근거가 없다. }
      if not LCtrl.Visible then
      begin
        Continue;
      end;

      { 주의: <b>정렬된 자식도 세지 않는다</b> — 정렬은 늘 클라이언트 안에 맞추므로 넘칠 수 없다.
        세면 창을 <b>줄이는</b> 순간 아직 옛 폭인 alClient 자식을 「넘친다」로 읽어 스크롤바 자리(10px)를
        잡고, 자식이 줄어든 뒤에는 다시 재지 않아 그 자리가 <b>아무도 칠하지 않는 띠</b>로 남는다.
        내용 크기를
        정하는 것은 제 자리를 스스로 잡은 자식(alNone·alCustom)뿐이다. }
      if LCtrl.Align in [alTop, alBottom, alLeft, alRight, alClient] then
      begin
        Continue;
      end;

      var LRight := LCtrl.Left + LCtrl.Width;
      var LBottom := LCtrl.Top + LCtrl.Height;

      if LRight > LContentW then
      begin
        LContentW := LRight;
      end;

      if LBottom > LContentH then
      begin
        LContentH := LBottom;
      end;
    end;

    Inc(LContentW, FScroll.OffsetX);
    Inc(LContentH, FScroll.OffsetY);
  end;

  if LContentW < ClientWidth then
  begin
    LContentW := ClientWidth;
  end;

  if LContentH < ClientHeight then
  begin
    LContentH := ClientHeight;
  end;

  FScroll.SetViewport(ClientRect);
  FScroll.SetContentSize(LContentW, LContentH);
  Invalidate;
end;

procedure TPageTabSheet.WMSize(var AMsg: TWMSize);
begin
  inherited;
  UpdateScrollRange;
end;

procedure TPageTabSheet.WriteTextFile(const APath, AText: string);
begin
  TFile.WriteAllText(APath, AText, TEncoding.UTF8);
  FFilePath := APath;
  Modified := False;
end;

function TPageTabSheet.ReadTextFile(const APath: string): string;
begin
  if TFile.Exists(APath) then
    Result := TFile.ReadAllText(APath, TEncoding.UTF8)
  else
    Result := '';
  FFilePath := APath;
  Modified := False;
end;

{ ITabDocument — reference counting 은 TComponent 기본 사용 }

function TPageTabSheet.GetFilePath: string;
begin
  Result := FFilePath;
end;

function TPageTabSheet.GetModified: Boolean;
begin
  Result := FModified;
end;

function TPageTabSheet.GetTitle: string;
begin
  Result := Caption;
end;

function TPageTabSheet.GetTabId: string;
begin
  { 기본: ID 없음. 파생(노트북/쿼리)이 GUID 를 반환하도록 override. }
  Result := '';
end;

procedure TPageTabSheet.Save;
begin
  { 기본: no-op. 파생 클래스에서 실제 저장 로직 구현. }
end;

procedure TPageTabSheet.SaveAs(const APath: string);
begin
  { 기본: 경로만 설정. 파생에서 Save 조합으로 처리. }
  FFilePath := APath;
  Save;
end;

procedure TPageTabSheet.SaveToPath(const APath: string);
begin
  { 기본: no-op. 파생 클래스가 override 하면 IsSavable 함께 override. }
end;

function TPageTabSheet.IsSavable: Boolean;
begin
  Result := False;
end;

procedure TPageTabSheet.Reload;
begin
  { 기본: no-op }
end;

function TPageTabSheet.ShowsPin: Boolean;
begin
  Result := True;
end;

function TPageTabSheet.CanClose: Boolean;
begin
  Result := True;
end;

{ TTabOptions }

{$ENDREGION}

{$REGION 'TTabOptions'}
constructor TTabOptions.Create(AOwner: TPageControl);
begin
  inherited Create(AOwner);
  FOwner := AOwner;
  FAlignment := taTabLeft;
  FBarHeight := TAB_BAR_H;
  FBaseLine := True;
  FCloseSize := 16;
  FCloseStyle := tcsNone;   { 다이얼로그 기본 — 문서 탭 사용처가 직접 켠다 }
  FCornerRadius := 7;
  FIconPos := tipLeft;
  FIconSize := 16;
  FInset := 0;   // 탭이 겹쳐 보이게 — property Inset 설명
  FMarginStart := 8;
  FModifiedColor := clNone;
  FMaxWidth := 0;
  FMinWidth := TAB_MIN_W;
  FPadding := TAB_H_PADDING;
  FPosition := tpTop;
  FShoulderWidth := 9;
  FShowContextMenu := True;
  FShowPreview := False;
  FStyle := tsLine;
end;

procedure TTabOptions.SetModifiedColor(AValue: TColor);
begin
  if FModifiedColor <> AValue then
  begin
    FModifiedColor := AValue;
    if FOwner <> nil then
    begin
      { 폭은 그대로다 — 다시 그리기만 하면 된다. }
      FOwner.Invalidate;
    end;
  end;
end;

procedure TTabOptions.SetBarHeight(AValue: Integer);
begin
  if AValue < 20 then
    AValue := 20;

  if FBarHeight <> AValue then
  begin
    FBarHeight := AValue;
    if FOwner <> nil then
    begin
      FOwner.Realign;
      FOwner.Invalidate;
    end;
  end;
end;

procedure TTabOptions.SetBaseLine(AValue: Boolean);
begin
  if FBaseLine <> AValue then
  begin
    FBaseLine := AValue;
    { 레이아웃은 그대로 — 가로선은 장식이라 다시 그리기만 하면 된다. }
    if FOwner <> nil then
    begin
      FOwner.Invalidate;
    end;
  end;
end;

procedure TTabOptions.SetMarginStart(AValue: Integer);
begin
  if FMarginStart <> AValue then
  begin
    FMarginStart := AValue;
    // 첫 탭의 시작 위치가 바뀐다 — 배치를 다시 잡는다.
    if FOwner <> nil then
    begin
      FOwner.InvalidateTabMetrics;
    end;
  end;
end;

procedure TTabOptions.SetMaxWidth(AValue: Integer);
begin
  if FMaxWidth <> AValue then
  begin
    FMaxWidth := AValue;
    // 주의: 폭 캐시가 옛 상·하한으로 잰 값이다 — 버리지 않으면 바꿔도 탭이 그대로다.
    if FOwner <> nil then
    begin
      FOwner.InvalidateTabMetrics;
    end;
  end;
end;

procedure TTabOptions.SetMinWidth(AValue: Integer);
begin
  if FMinWidth <> AValue then
  begin
    FMinWidth := AValue;
    if FOwner <> nil then
    begin
      FOwner.InvalidateTabMetrics;
    end;
  end;
end;

procedure TTabOptions.SetPadding(AValue: Integer);
begin
  if FPadding <> AValue then
  begin
    FPadding := AValue;
    if FOwner <> nil then
    begin
      FOwner.InvalidateTabMetrics;
    end;
  end;
end;
procedure TTabOptions.SetCloseSize(AValue: Integer);
begin
  if AValue < 6 then
    AValue := 6;

  if FCloseSize <> AValue then
  begin
    FCloseSize := AValue;
    // 닫기 버튼은 탭 폭에 반영되므로 폭 캐시까지 무효화.
    if FOwner <> nil then
    begin
      FOwner.InvalidateTabMetrics;
    end;
  end;
end;

procedure TTabOptions.SetCornerRadius(AValue: Integer);
begin
  if AValue < 0 then
    AValue := 0;

  if FCornerRadius <> AValue then
  begin
    FCornerRadius := AValue;
    if FOwner <> nil then
      FOwner.Invalidate;
  end;
end;

procedure TTabOptions.SetIconPos(AValue: TTabIconPos);
begin
  if FIconPos <> AValue then
  begin
    FIconPos := AValue;
    { 폭은 그대로다 — 자리를 양쪽에 비워 두므로 어느 쪽으로 옮겨도 탭 크기가 안 바뀐다. }
    if FOwner <> nil then
    begin
      FOwner.Invalidate;
    end;
  end;
end;

procedure TTabOptions.SetIconSize(AValue: Integer);
begin
  if AValue < 8 then
    AValue := 8;

  if FIconSize <> AValue then
  begin
    FIconSize := AValue;
    // 아이콘 크기는 탭 폭에 반영되므로 폭 캐시까지 무효화.
    if FOwner <> nil then
    begin
      FOwner.InvalidateTabMetrics;
    end;
  end;
end;

procedure TTabOptions.SetInset(AValue: Integer);
begin
  if AValue < 0 then
    AValue := 0;

  if FInset <> AValue then
  begin
    FInset := AValue;
    if FOwner <> nil then
      FOwner.Invalidate;
  end;
end;

procedure TTabOptions.SetShoulderWidth(AValue: Integer);
begin
  if AValue < 0 then
    AValue := 0;

  if FShoulderWidth <> AValue then
  begin
    FShoulderWidth := AValue;
    if FOwner <> nil then
      FOwner.Invalidate;
  end;
end;

procedure TTabOptions.SetPosition(AValue: TTabPosition);
begin
  if FPosition <> AValue then
  begin
    var LWasVertical := FPosition in [tpLeft, tpRight];
    FPosition := AValue;
    if FOwner <> nil then
    begin
      FOwner.Realign;

      { 가로↔세로로 바뀌면 탭 줄 길이가 폭↔높이로 바뀐다 — 스크롤 위치와 얹은 컨트롤을 새 길이에 맞춘다. }
      if LWasVertical <> (AValue in [tpLeft, tpRight]) then
      begin
        FOwner.EnsureTabVisible(FOwner.FActiveTabIndex);
        FOwner.LayoutHeaderControl;
      end;

      FOwner.Invalidate;
    end;
  end;
end;

procedure TTabOptions.SetStyle(AValue: TTabStyle);
begin
  if FStyle <> AValue then
  begin
    FStyle := AValue;
    if FOwner <> nil then
    begin
      FOwner.Realign;
      FOwner.Invalidate;
    end;
  end;
end;

{ TPageControl }

{$ENDREGION}

{$REGION 'TPageControl'}
function TPageControl.TakesEntry: Boolean;
begin
  Result := False;
end;

constructor TPageControl.Create(AOwner: TComponent);
begin
  inherited;
  ControlStyle := ControlStyle + [csAcceptsControls, csOpaque];

  { 표준 TPageControl 과 같이 탭바 자체가 포커스를 받는다 — 켜지 않으면 페이지 안 자식은
    Tab 으로 닿는데 정작 <b>탭을 전환할 키가 없다</b>(Vcl.Controls 는 TabStop 일 때만 클릭으로
    포커스를 준다). ←→ 로 전환하는 자리가 여기서 열린다. }
  TabStop := True;
  FActiveTabIndex := -1;
  FActiveTabColor := clNone;     { 페이지 배경을 따라간다 }
  FInactiveTabColor := clNone;   { 테마 tab.bar }
  FAddButtonEnabled := True;
  FShowAddButton := False;  { [+] 새 탭 버튼은 켜 달라고 한 곳에만 — HasAddButton 주석 참조 }
  FShowTabListButton := False;   { 좌측 ▾ 목록 버튼도 켜 달라고 한 곳에만 }
  FTabListGroupSize := 5;        { 목록에서 다섯 줄마다 점선 — TabListGroupSize 주석 참조 }
  FScrollButtonMode := tsbAuto;   { 기존 동작 유지 — 항상 표시, 불가 방향은 흐리게 }
  FContentPadding := TPadding.Create(Self);
  FContentPadding.OnChange := ContentPaddingChanged;
  FShowActiveAccent := True;
  FShowBorder := False;
  FBorderColor := clNone;
  FContextTabIndex := -1;
  FImagesLink := TImageListLink.Create(Self);
  FDragging := False;
  FDragTabIndex := -1;
  FHoverCloseIndex := -1;
  FHoverTabIndex := -1;
  FHoverToolIndex := -1;
  FPreviewTabIndex := -1;
  FOptions := [pcoAllowTabDrag];
  FScrollOffset := 0;
  FScrollAutoRepeat := True;
  FScrollRepeatDir := 0;
  FShowNavButtons := True;
  FTabOptions := TTabOptions.Create(Self);
  FUpdating := False;
  FTabs := TObjectList<TPageTabSheet>.Create(True);
  FPendingFree := TList<TPageTabSheet>.Create;
  FToolbarItems := TToolbarItems.Create(Self);

  // ThemeChanged 이전에도 콘텐츠 배경이 흰색이 아니도록 테마 배경으로 초기화.
  GiveColor(Theme('bg'));

  { 컨텍스트 메뉴 }
  BuildContextMenu;

  { 팔레트에서 끌지 않고 눌러 놓으면 생성자의 크기가 그대로 쓰인다 — 0×0 이면 폼에서 보이지 않는다. }
  Width := 400;
  Height := 300;
end;

destructor TPageControl.Destroy;
begin
  TCrashReport.Breadcrumb('PageControl.Destroy begin tabs=' + IntToStr(FTabs.Count));
  { 주의: 알림을 먼저 끊는다 — 해제 중 Changed 가 돌면 사라지는 컨트롤을 Realign 하려 든다. }
  FContentPadding.OnChange := nil;
  FreeAndNil(FContentPadding);
  StopScrollRepeat;
  HideDragGhost;
  if HandleAllocated then
    KillTimer(Handle, PREVIEW_TIMER_ID);
  FreeAndNil(FPreviewWindow);
  FreeAndNil(FDetachBitmap);
  FContextMenu.Free;
  FTabListMenu.Free;
  FTabOptions.Free;
  { nil 로: 뒤따르는 자식 해제 통지(Notification)가 이 목록을 본다 }
  FreeAndNil(FToolbarItems);
  { TabSheet 들은 VCL Owner=Self 가 inherited 단계에서 free 한다. 이중 free 방지를
    위해 OwnsObjects=False 로 전환.
    FTabs 해제는 반드시 inherited 이후에 — inherited 의 자식 컨트롤 파괴가
    TabSheet 마다 Notification(opRemove) 를 발생시키고, TPageControl.Notification
    이 FTabs.IndexOf 로 목록을 정리한다. FTabs 를 inherited 전에 Free 하면
    Notification 이 해제된 FTabs 를 접근해 AV — Free 는 필드를 nil 로 만들지
    않아 Notification 의 FTabs<>nil 가드도 무력. FreeAndNil 로 해제해 혹시
    모를 후속 Notification 의 가드가 작동하도록 한다. }
  FTabs.OwnsObjects := False;

  { 주의: 미뤄 둔 해제를 여기서 마무리한다 — 부쳐 둔 메시지가 오기 전에 컨트롤이 사라지면
    그 탭들은 영영 해제되지 않는다.
    주의: <b>inherited 보다 앞이다</b>. 미뤄 둔 탭도 아직
      이 컨트롤이 <b>소유</b>할 수 있다(InsertTabSheet 가 소유를 옮겨 온 탭). inherited 가 소유 컴포넌트를 먼저 해제하면
      여기서 같은 탭을 한 번 더 Free 한다(EInvalidPointer) — 마지막 탭을 닫아 그 컨트롤을 곧바로 지우는 길이다.
      먼저 해제하면 탭이 소유자 목록에서 스스로 빠지므로 inherited 가 다시 건드리지 않는다. }
  if Assigned(FPendingFree) then
  begin
    { 주의: 목록을 먼저 떼어 낸다 — 탭을 해제하면 Notification 이 이 목록에서 그 탭을 빼려 하므로,
      돌고 있는 목록이 그 자리에서 바뀐다. }
    var LPendingList := FPendingFree;
    FPendingFree := nil;
    try
      for var LPending in LPendingList do
      begin
        LPending.Free;
      end;
    finally
      LPendingList.Free;
    end;
  end;

  TCrashReport.Breadcrumb('PageControl.Destroy calling inherited');
  inherited;

  FreeAndNil(FTabs);
  FreeAndNil(FImagesLink);   // Notification 이 inherited 중 접근하므로 그 이후 해제
end;

function TPageControl.GetImages: TImageList;
begin
  Result := FImagesLink.Images;
end;

procedure TPageControl.SetImages(AValue: TImageList);
begin
  FImagesLink.Images := AValue;
end;

procedure TPageControl.BuildContextMenu;
begin
  FContextMenu := TPopupMenu.Create(nil);
  FCtxPin := FContextMenu.AddItem('', ContextPinTab, '', 'pin');
  FContextMenu.AddSeparator;
  FCtxClose := FContextMenu.AddItem(SLangDef('tab.close', '닫기'), ContextCloseTab, '', 'close');
  FCtxCloseOthers := FContextMenu.AddItem(SLangDef('tab.close_others', '다른 탭 닫기'),
    ContextCloseOthers, '', 'tab-close-others');
  FCtxCloseRight := FContextMenu.AddItem(SLangDef('tab.close_right', '오른쪽 탭 닫기'),
    ContextCloseRight, '', 'tab-close-right');
  FContextMenu.AddSeparator;
  FCtxCloseAll := FContextMenu.AddItem(SLangDef('tab.close_all', '모두 닫기'), ContextCloseAll, '', 'close-all');
end;


{ ---- Context menu actions (PostMessage 방식) ---- }

procedure TPageControl.SetShowAddButton(AValue: Boolean);
begin
  if FShowAddButton = AValue then
  begin
    Exit;
  end;

  FShowAddButton := AValue;
  { ScrollButtonMode 와 같다 — 버튼이 생기고 사라지면 탭이 쓸 수 있는 가로 폭이 달라진다. }
  Realign;
  Invalidate;
end;

procedure TPageControl.SetScrollButtonMode(AValue: TTabScrollButtonMode);
begin
  if FScrollButtonMode = AValue then
  begin
    Exit;
  end;

  FScrollButtonMode := AValue;
  { 버튼이 사라지거나 나타나면 탭이 쓸 수 있는 가로 폭이 달라진다 — 레이아웃부터 다시. }
  Realign;
  Invalidate;
end;

{ DFM 스트리밍용 TabOptions 세터 — Assign 으로 하위 객체 내용을 복사한다.
  주의: 세터가 없으면 TWriter 가 tkClass 프로퍼티를 읽기 전용으로 보고 건너뛴다 —
    디자이너에서 바꾼 값이 .dfm 에 <b>기록되지 않는다</b>. }
procedure TPageControl.SetToolbarItems(AValue: TToolbarItems);
begin
  FToolbarItems.Assign(AValue);
  Invalidate;
end;

procedure TPageControl.SetTabOptions(AValue: TTabOptions);
begin
  FTabOptions.Assign(AValue);
end;

procedure TPageControl.SetShowBorder(AValue: Boolean);
begin
  if FShowBorder <> AValue then
  begin
    FShowBorder := AValue;
    // 테두리는 자식 인셋(AdjustClientRect)에 영향 → 재정렬 후 다시 그린다.
    Realign;
    Invalidate;
  end;
end;

procedure TPageControl.SetShowActiveAccent(AValue: Boolean);
begin
  if FShowActiveAccent = AValue then
  begin
    Exit;
  end;

  FShowActiveAccent := AValue;
  Invalidate;
end;

procedure TPageControl.SetShowFocusRect(AValue: Boolean);
begin
  if FShowFocusRect <> AValue then
  begin
    FShowFocusRect := AValue;
    Invalidate;
  end;
end;

procedure TPageControl.SetBorderColor(AValue: TColor);
begin
  if FBorderColor <> AValue then
  begin
    FBorderColor := AValue;
    Invalidate;
  end;
end;

function TPageControl.ContentEdgeOn(AEdge: TBorderEdge): Boolean;
begin
  { 빈 집합 = 사방 모두(베이스 BorderEdges 와 같은 의미). }
  Result := (FContentBorderEdges = []) or (AEdge in FContentBorderEdges);
end;

procedure TPageControl.SetContentBorderEdges(const AValue: TBorderEdges);
begin
  if FContentBorderEdges <> AValue then
  begin
    FContentBorderEdges := AValue;
    Realign;      { 인셋이 바뀐다 }
    Invalidate;
  end;
end;

procedure TPageControl.ContentPaddingChanged(ASender: TObject);
begin
  Realign;      { 자식 배치 영역이 바뀐다 }
  Invalidate;
end;

procedure TPageControl.SetContentPadding(const AValue: TPadding);
begin
  FContentPadding.Assign(AValue);
end;

procedure TPageControl.AdjustClientRect(var Rect: TRect);
begin
  inherited;

  { 조상의 생성자가 크기를 정하는 중 }
  if FTabOptions = nil then
    Exit;

  { 콘텐츠 테두리(옵션) 두께만큼 자식을 안쪽으로 인셋 — 그래야 테두리가 자식에 가리지 않는다.
    탭 인접 변은 탭 바 높이 인셋이 대신하므로 나머지 3변(좌·우·탭 반대편)만 1px 인셋. }
  if FShowBorder then
  begin
    { 주의: 그리는 변만 인셋한다 — 어긋나면 테두리가 자식에 가리거나 빈 틈이 생긴다.
      탭 줄과 맞닿은 변은 탭 줄 인셋이 대신하므로 나머지 세 변만 1px 인셋. }
    if IsVerticalTabBar then
    begin
      if ContentEdgeOn(beTop) then
        Inc(Rect.Top);
      if ContentEdgeOn(beBottom) then
        Dec(Rect.Bottom);

      if FTabOptions.FPosition = tpLeft then
      begin
        if ContentEdgeOn(beRight) then
          Dec(Rect.Right);
      end
      else
      if ContentEdgeOn(beLeft) then
      begin
        Inc(Rect.Left);
      end;
    end
    else
    begin
      if ContentEdgeOn(beLeft) then
        Inc(Rect.Left);
      if ContentEdgeOn(beRight) then
        Dec(Rect.Right);

      if FTabOptions.FPosition = tpBottom then
      begin
        if ContentEdgeOn(beTop) then
          Inc(Rect.Top);
      end
      else
      if ContentEdgeOn(beBottom) then
      begin
        Dec(Rect.Bottom);
      end;
    end;
  end;

  if FTabOptions.FStyle = tsNone then
    Exit;

  { 주의: 한 행의 높이가 아니라 <b>바 전체 높이</b>를 뺀다 — 멀티라인에서 행 수만큼 늘어난다.
    FBarHeight 를 그대로 쓰면 페이지가 탭 밑으로 파고든다.
    세로 띠는 그 두께가 가로 폭이다. }
  case FTabOptions.FPosition of
    tpBottom:
      begin
        Dec(Rect.Bottom, GetTabBarHeight);
      end;

    tpLeft:
      begin
        Inc(Rect.Left, GetTabBarHeight);
      end;

    tpRight:
      begin
        Dec(Rect.Right, GetTabBarHeight);
      end;
  else
    begin
      Inc(Rect.Top, GetTabBarHeight);
    end;
  end;

  ApplyContentPadding(Rect);
end;

procedure TPageControl.ApplyContentPadding(var ARect: TRect);
begin
  { 테두리·탭바 인셋을 모두 마친 <b>가장 안쪽</b>에서 적용한다 — 그래야 여백이
    "콘텐츠가 테두리에서 떨어지는 거리"라는 뜻이 된다.
    값은 96DPI 논리라 현재 배율로 스케일한다. }
  Inc(ARect.Left, Sc(FContentPadding.Left));
  Inc(ARect.Top, Sc(FContentPadding.Top));
  Dec(ARect.Right, Sc(FContentPadding.Right));
  Dec(ARect.Bottom, Sc(FContentPadding.Bottom));
end;

{ 주의: 탭 줄 좌표 ↔ 클라이언트 변환과 얹는 변환은 TTabStyleRenderer 가 단일 출처다 — TTabControl 도
  같은 것을 쓴다. 왼쪽 띠를 순수 −90도 회전이 아니라 전치로 얹는 까닭(첫 탭이 위에 서야 한다)도 거기 있다.
  자동 숨김 띠(Vcl.Dock.AutoHide)는 탭 위치를 거꾸로 세어 같은 결과를 얻는데, 여기서는 스크롤·끌기·멀티라인까지
  탭 줄 좌표를 그대로 써야 해서 위치를 뒤집지 않고 변환 쪽에서 맞춘다. }
function TPageControl.IsVerticalTabBar: Boolean;
begin
  Result := FTabOptions.FPosition in [tpLeft, tpRight];
end;

function TPageControl.TabBarLength: Integer;
begin
  if IsVerticalTabBar then
  begin
    Result := Height;
  end
  else
  begin
    Result := Width;
  end;
end;

function TPageControl.TabBarDepth: Integer;
begin
  if IsVerticalTabBar then
  begin
    Result := Width;
  end
  else
  begin
    Result := Height;
  end;
end;

function TPageControl.ClientToTabBar(const APoint: TPoint): TPoint;
begin
  Result := TTabStyleRenderer.ClientToBar(FTabOptions.FPosition, Width, APoint);
end;

function TPageControl.TabBarToClient(const APoint: TPoint): TPoint;
begin
  Result := TTabStyleRenderer.BarToClient(FTabOptions.FPosition, Width, APoint);
end;

function TPageControl.TabBarRectToClient(const ARect: TRect): TRect;
begin
  Result := TTabStyleRenderer.BarRectToClient(FTabOptions.FPosition, Width, ARect);
end;

function TPageControl.TabBarEdge(AEdge: TBorderEdge): TBorderEdge;
begin
  { 탭 줄 좌표의 왼쪽·오른쪽(u 의 두 끝)은 세로 띠에서 위·아래다. 위(탭 줄 쪽)·아래(내용 끝)는
    왼쪽 띠면 왼쪽·오른쪽, 오른쪽 띠면 오른쪽·왼쪽이다. }
  Result := AEdge;
  if not IsVerticalTabBar then
  begin
    Exit;
  end;

  case AEdge of
    beLeft:
      begin
        Result := beTop;
      end;

    beRight:
      begin
        Result := beBottom;
      end;

    beTop:
      begin
        if FTabOptions.FPosition = tpLeft then
        begin
          Result := beLeft;
        end
        else
        begin
          Result := beRight;
        end;
      end;

    beBottom:
      begin
        if FTabOptions.FPosition = tpLeft then
        begin
          Result := beRight;
        end
        else
        begin
          Result := beLeft;
        end;
      end;
  end;
end;

function TPageControl.PushUnmirror(AD2D: TD2DCanvas; ALeft, ARight: Integer): Boolean;
begin
  Result := FTabOptions.FPosition = tpLeft;
  if not Result then
  begin
    Exit;
  end;

  AD2D.PushTransform(TTabStyleRenderer.UnmirrorMatrix(ALeft, ARight));
end;

function TPageControl.CloseBtnHitRectIn(const ATabRect: TRect): TRect;
begin
  Result := CloseBtnRectIn(ATabRect);
  if FTabOptions.FPosition = tpLeft then
  begin
    var LSum := ATabRect.Left + ATabRect.Right;
    Result := Rect(LSum - Result.Right, Result.Top, LSum - Result.Left, Result.Bottom);
  end;
end;

function TPageControl.InTabBarBand(AX, AY: Integer): Boolean;
begin
  var LBar := ClientToTabBar(TPoint.Create(AX, AY));
  var LTop := 0;
  if FTabOptions.FPosition = tpBottom then
  begin
    LTop := Height - GetTabBarHeight;
  end;

  Result := (LBar.Y >= LTop) and (LBar.Y < LTop + GetTabBarHeight);
end;

function TPageControl.TabBarContains(AX, AY: Integer): Boolean;
begin
  var LBar := ClientToTabBar(TPoint.Create(AX, AY));
  Result := InTabBarBand(AX, AY) and (LBar.X >= 0) and (LBar.X < TabBarLength);
end;

function TPageControl.TabBarAnchor(AX, AY: Integer): TPoint;
begin
  var LBar := ClientToTabBar(TPoint.Create(AX, AY));
  LBar.X := System.Math.EnsureRange(LBar.X, 0, TabBarLength - 1);

  if FTabOptions.FPosition = tpBottom then
  begin
    LBar.Y := Height - GetTabBarHeight div 2;
  end
  else
  begin
    LBar.Y := GetTabBarHeight div 2;
  end;

  { 픽셀 역변환(ClientToTabBar)의 짝 — 오른쪽 띠의 v 칸은 x = Width−1−v 다. }
  case FTabOptions.FPosition of
    tpLeft:
      begin
        Result := TPoint.Create(LBar.Y, LBar.X);
      end;

    tpRight:
      begin
        Result := TPoint.Create(Width - 1 - LBar.Y, LBar.X);
      end;
  else
    begin
      Result := LBar;
    end;
  end;
end;

procedure TPageControl.ContextCloseTab(ASender: TObject);
begin
  if FContextTabIndex >= 0 then
    PostMessage(Handle, WM_USER + 200, TAB_ACT_CLOSE, FContextTabIndex);
end;

procedure TPageControl.ContextCloseOthers(ASender: TObject);
begin
  if (FContextTabIndex >= 0) and (FContextTabIndex < FTabs.Count) then
    PostMessage(Handle, WM_USER + 200, TAB_ACT_CLOSE_OTHERS, FContextTabIndex);
end;

procedure TPageControl.ContextCloseRight(ASender: TObject);
begin
  if (FContextTabIndex >= 0) and (FContextTabIndex < FTabs.Count) then
    PostMessage(Handle, WM_USER + 200, TAB_ACT_CLOSE_RIGHT, FContextTabIndex);
end;

procedure TPageControl.ContextCloseAll(ASender: TObject);
begin
  PostMessage(Handle, WM_USER + 200, TAB_ACT_CLOSE_ALL, 0);
end;

procedure TPageControl.ContextPinTab(ASender: TObject);
begin
  if (FContextTabIndex >= 0) and (FContextTabIndex < FTabs.Count) then
    PinTab(FContextTabIndex, not FTabs[FContextTabIndex].Pinned);
end;

function TPageControl.PinnedCount: Integer;
begin
  Result := 0;
  for var I := 0 to FTabs.Count - 1 do
  begin
    if FTabs[I].Pinned then
      Inc(Result);
  end;
end;

procedure TPageControl.PinTab(AIndex: Integer; APin: Boolean);
var
  LTab: TPageTabSheet;
  LNewIndex: Integer;
begin
  if (AIndex < 0) or (AIndex >= FTabs.Count) then
    Exit;

  LTab := FTabs[AIndex];
  if LTab.FPinned = APin then
    Exit;

  // 재배치 전에 이 탭이 현재 활성인지 기록 — 비활성 탭을 핀하며 활성으로 승격할 때는
  // 시트 Visible 토글·OnTabChange 를 위해 SetActiveTabIndex 를 경유해야 한다.
  var LWasActive := (FActiveTabIndex = AIndex);

  LTab.FPinned := APin;

  { 고정 탭은 왼쪽, 비고정 탭은 오른쪽으로 이동 }
  if APin then
    LNewIndex := PinnedCount - 1
  else
    LNewIndex := PinnedCount;

  if AIndex <> LNewIndex then
  begin
    FTabs.Extract(LTab);
    FTabs.Insert(LNewIndex, LTab);
  end;

  { 핀/언핀한 탭을 활성으로 유지 }
  var LTargetIdx := FTabs.IndexOf(LTab);
  if LWasActive then
  begin
    // 이미 활성인 탭을 재배치만 함 — 시트/OnTabChange 변화 없이 인덱스만 갱신
    FActiveTabIndex := LTargetIdx;
    EnsureTabVisible(FActiveTabIndex);
    Invalidate;
  end
  else
  begin
    // 비활성 탭이 활성으로 승격 — 시트 Visible 토글 + OnTabChange 를 위해 정식 활성화 경로 사용
    FActiveTabIndex := -1;   // SetActiveTabIndex 조기 종료 방지
    SetActiveTabIndex(LTargetIdx);
  end;
end;

procedure TPageControl.CloseAllTabs;
begin
  // 아래로 순회하며 닫는다. 고정/CanClose=False/OnBeforeTabClose 거부로 닫히지 않는 탭은
  // 건너뛴다(Dec I). 매 반복마다 I 가 줄거나 Count 가 줄어 반드시 종료 — 무한루프 방지.
  var I := FTabs.Count - 1;
  while (I >= 0) and (FTabs.Count > 0) do
  begin
    var LBefore := FTabs.Count;
    CloseTab(I);
    if FTabs.Count = LBefore then
    begin
      Dec(I);   // 이 탭은 닫히지 않음 — 다음(아래) 탭 시도
    end
    else
    if I > FTabs.Count - 1 then
    begin
      I := FTabs.Count - 1;   // 닫혀서 인덱스가 범위를 벗어남 — 새 최상단으로 보정
    end;
  end;
end;

procedure TPageControl.CloseOtherTabs(AKeepIndex: Integer);
var
  I: Integer;
begin
  if (AKeepIndex < 0) or (AKeepIndex >= FTabs.Count) then
    Exit;

  for I := FTabs.Count - 1 downto 0 do
  begin
    if I <> AKeepIndex then
      CloseTab(I);
  end;
end;

procedure TPageControl.CloseTabsToRight(AFromIndex: Integer);
var
  I: Integer;
begin
  if (AFromIndex < 0) or (AFromIndex >= FTabs.Count) then
    Exit;

  for I := FTabs.Count - 1 downto AFromIndex + 1 do
    CloseTab(I);
end;

procedure TPageControl.WMTabAction(var AMessage: TMessage);
begin
  { 컨텍스트 메뉴가 PostMessage 로 넘긴 액션 — 공개 메소드로 귀결시켜 메인메뉴와 로직을 공유한다. }
  case AMessage.WParam of
    TAB_ACT_CLOSE:
      CloseTab(AMessage.LParam);
    TAB_ACT_CLOSE_OTHERS:
      CloseOtherTabs(AMessage.LParam);
    TAB_ACT_CLOSE_RIGHT:
      CloseTabsToRight(AMessage.LParam);
    TAB_ACT_CLOSE_ALL:
      CloseAllTabs;
    TAB_ACT_ACTIVATE:
      if (AMessage.LParam >= 0) and (AMessage.LParam < FTabs.Count) then
      begin
        ChooseTab(AMessage.LParam);
      end;
  end;
end;

{ ---- Toolbar items ---- }

function TPageControl.AddToolbarItem(const AIconText: string;
  AKind: TToolbarItemKind): TToolbarItem;
begin
  Result := FToolbarItems.Add;
  Result.IconText := AIconText;
  Result.Kind := AKind;
  Invalidate;
end;

function TPageControl.GetToolbarItemWidth(AItem: TToolbarItem): Integer;
begin
  case AItem.Kind of
    tikSplitButton: Result := Sc(BTN_DIAM) + 1 + Sc(SPLIT_ARROW_W);
    tikSeparator:   Result := Sc(BTN_GAP) + 1 + Sc(BTN_GAP);
    tikText:
    begin
      Result := MeasureTextWidth(AItem.Caption) + Sc(8);
      if Result < Sc(AItem.MinWidth) then
        Result := Sc(AItem.MinWidth);
    end;
  else
    Result := Sc(BTN_DIAM);
  end;
end;

{ ---- Tab management ---- }

function TPageControl.CreateTabSheet: TPageTabSheet;
begin
  Result := TPageTabSheet.Create(Self);
end;

function TPageControl.GetActivePage: TPageTabSheet;
begin
  if (FActiveTabIndex >= 0) and (FActiveTabIndex < FTabs.Count) then
  begin
    Result := FTabs[FActiveTabIndex];
  end
  else
  begin
    Result := nil;
  end;
end;

procedure TPageControl.RevealChild(AChild: TControl);
begin
  { 자식에서 위로 올라가 이 컨트롤 바로 아래의 시트를 찾는다. }
  var LCur := AChild;
  while Assigned(LCur) and (LCur.Parent <> Self) do
  begin
    LCur := LCur.Parent;
  end;

  if (LCur is TPageTabSheet) and (ActivePage <> LCur) then
  begin
    ActivePage := TPageTabSheet(LCur);
  end;
end;

procedure TPageControl.SetActivePage(AValue: TPageTabSheet);
begin
  { 주의: 폼을 읽는 중이면 탭이 아직 FTabs 에 없다 — 지금 인덱스를 찾으면 -1 이 나와
    조용히 무시된다. 미뤄 두었다가 Loaded 에서 적용한다. }
  if csLoading in ComponentState then
  begin
    FPendingActivePage := AValue;

    Exit;
  end;

  if AValue = nil then
  begin
    Exit;
  end;

  var LIdx := FTabs.IndexOf(AValue);
  if LIdx >= 0 then
  begin
    ActiveTabIndex := LIdx;
  end;
end;

procedure TPageControl.GetChildren(AProc: TGetChildProc; ARoot: TComponent);
begin
  { 주의: <c>inherited</c> 를 부르지 않는다 — 그쪽은 <c>Controls</c> 순서로 훑어 탭이
    <b>화면에 놓인 순서</b>로 나가고, 소유자가 폼이 아닌 탭은 아예 건너뛴다.
    여기서는 <c>FTabs</c> 를 <b>탭 순서대로</b> 내보낸다. }
  for var I := 0 to FTabs.Count - 1 do
  begin
    AProc(FTabs[I]);
  end;
end;

function TPageControl.DesignItemAt(AX, AY: Integer): TPersistent;
begin
  Result := nil;

  if FTabOptions.FStyle = tsNone then
  begin
    Exit;
  end;

  var LIdx := TabAtPos(AX, AY);
  if (LIdx >= 0) and (LIdx < FTabs.Count) then
  begin
    Result := FTabs[LIdx];
  end;
end;

procedure TPageControl.DesignItemClick(AItem: TPersistent);
begin
  var LIdx := FTabs.IndexOf(TPageTabSheet(AItem));
  if (LIdx >= 0) and (LIdx <> FActiveTabIndex) then
  begin
    SetActiveTabIndex(LIdx);
    DesignModified(Self);
  end;
end;

procedure TPageControl.DesignMoveItem(AItem, ATarget: TPersistent);
begin
  { 시트는 컬렉션 항목이 아니라 컴포넌트다 — 탭 목록에서 옮긴다(GetChildren 이 이 순서로 저장한다). }
  if not (AItem is TPageTabSheet) or not (ATarget is TPageTabSheet) or (AItem = ATarget) then
  begin
    Exit;
  end;

  var LFrom := FTabs.IndexOf(TPageTabSheet(AItem));
  var LTo := FTabs.IndexOf(TPageTabSheet(ATarget));
  if (LFrom < 0) or (LTo < 0) then
  begin
    Exit;
  end;

  MoveTab(LFrom, LTo);
  DesignModified(Self);
end;

procedure TPageControl.Loaded;
begin
  inherited;

  { 스트리밍으로 붙은 탭 시트를 목록에 편입한다. 코드로 만든 탭(AddTab)은 이미
    FTabs 에 있으므로 건너뛴다 — 둘을 섞어 써도 순서가 유지된다. }
  for var I := 0 to ControlCount - 1 do
  begin
    if not (Controls[I] is TPageTabSheet) then
    begin
      Continue;
    end;

    var LSheet := TPageTabSheet(Controls[I]);
    if FTabs.IndexOf(LSheet) >= 0 then
    begin
      Continue;
    end;

    LSheet.FPageControl := Self;
    LSheet.Align := alClient;
    FTabs.Add(LSheet);
  end;

  if FTabs.Count > 0 then
  begin
    { 활성 탭을 다시 적용해 나머지를 숨긴다 — 스트리밍 직후에는 모든 페이지가
      Visible 이라 마지막 것만 보이는 것처럼 겹쳐 있다. }
    var LActive := FActiveTabIndex;

    { 폼 파일이 지목한 페이지가 있으면 그것이 이긴다. }
    if Assigned(FPendingActivePage) then
    begin
      var LPend := FTabs.IndexOf(FPendingActivePage);
      if LPend >= 0 then
      begin
        LActive := LPend;
      end;

      FPendingActivePage := nil;
    end;

    if (LActive < 0) or (LActive >= FTabs.Count) then
    begin
      LActive := 0;
    end;

    FActiveTabIndex := -1;   // 세터가 같은 값이면 건너뛰므로 강제로 다르게 둔다
    SetActiveTabIndex(LActive);
  end;
end;

procedure TPageControl.Notification(AComponent: TComponent;
  AOperation: TOperation);
var
  LIdx: Integer;
begin
  inherited;
  if Assigned(FImagesLink) then
  begin
    FImagesLink.HandleNotification(AComponent, AOperation);
  end;

  if (AOperation = opRemove) and Assigned(FToolbarItems) then
  begin
    for var I := 0 to FToolbarItems.Count - 1 do
    begin
      if FToolbarItems[I].FDropdownMenu = AComponent then
      begin
        FToolbarItems[I].FDropdownMenu := nil;
      end;
    end;
  end;

  { 주의: 탭 줄에 얹은 컨트롤이 밖에서 해제되면 <b>참조를 놓는다</b> — 안 놓으면 다음 배치에서
    해제된 객체에 SetBounds 를 건다(UAF). 소유가 아니라 <b>빌려 쓰는</b> 참조다. }
  if (AOperation = opRemove) and (AComponent = FHeaderControl) then
  begin
    FHeaderControl := nil;
  end;

  { 해제를 미뤄 둔 탭이 밖에서 먼저 해제되면 목록에서 뺀다 — 안 빼면 나중에 한 번 더 해제한다. }
  if (AOperation = opRemove) and Assigned(FPendingFree) and (AComponent is TPageTabSheet) then
  begin
    FPendingFree.Remove(TPageTabSheet(AComponent));
  end;

  { TabSheet 가 외부에서 destroy 되면 FTabs 에서 제거 — dangling 방지.
    OwnsObjects=True 이지만 opRemove 통지는 이미 destroy 진행 중이라 제거만 수행. }
  if (AOperation = opRemove) and (FTabs <> nil) and
     (AComponent is TPageTabSheet) then
  begin
    LIdx := FTabs.IndexOf(TPageTabSheet(AComponent));
    if LIdx >= 0 then
    begin
      FTabs.OwnsObjects := False;
      try
        FTabs.Delete(LIdx);
      finally
        FTabs.OwnsObjects := True;
      end;

      { 활성 인덱스 보정: 제거된 탭이 활성 탭보다 앞이면 활성 탭이 한 칸 당겨진다. }
      if LIdx < FActiveTabIndex then
        Dec(FActiveTabIndex);
      if FActiveTabIndex >= FTabs.Count then
        FActiveTabIndex := FTabs.Count - 1;
      if FActiveTabIndex < 0 then
        FActiveTabIndex := 0;

      { 새 활성 시트를 표시한다 — 안 하면 활성 탭이 제거/이동됐을 때 빈 화면이 된다.
        destroy 진행 중이므로 재진입 위험이 있는 OnTabChange/Realign 은 생략하고 Visible 토글만. }
      if (FActiveTabIndex >= 0) and (FActiveTabIndex < FTabs.Count) then
      begin
        for var I := 0 to FTabs.Count - 1 do
          FTabs[I].Visible := (I = FActiveTabIndex);
      end;

      Invalidate;
    end;
  end;
end;

function TPageControl.GetTab(AIndex: Integer): TPageTabSheet;
begin
  Result := FTabs[AIndex];
end;

function TPageControl.GetTabCount: Integer;
begin
  Result := FTabs.Count;
end;

function TPageControl.GetTotalTabsWidth: Integer;
var
  I: Integer;
begin
  Result := 0;
  for I := 0 to FTabs.Count - 1 do
  begin
    Result := Result + GetTabWidth(I);
    { 고정/비고정 경계 여백 }
    if (I < FTabs.Count - 1) and FTabs[I].Pinned and not FTabs[I + 1].Pinned then
      Inc(Result, Sc(8));
  end;
end;

function TPageControl.NavAreaWidth: Integer;
begin
  Result := 0;
  if NavButtonsActive and (FTabs.Count > 1) then
    Result := 2 * (Sc(BTN_DIAM) + Sc(BTN_GAP));
end;

function TPageControl.ToolbarOrigin: Integer;
begin
  if FTabOptions.FAlignment = taTabRight then
    Exit(0);
  Result := GetTabsAreaRight;
  if HasAddButton then
    Inc(Result, Sc(BTN_DIAM + 4));
end;

function TPageControl.ToolbarItemsLeft: Integer;
begin
  Result := ToolbarOrigin + NavAreaWidth + GetHeaderControlAreaWidth + Sc(DIVIDER_WIDTH) + Sc(BTN_MARGIN);
end;

function TPageControl.GetToolbarAreaWidth: Integer;
var
  I, LCount: Integer;
begin
  Result := NavAreaWidth + Sc(DIVIDER_WIDTH);

  { 주의: 탭 줄에 얹은 컨트롤도 <b>이 폭에 포함</b>한다 — 탭이 차지할 수 있는 자리를 정하는 것이
    이 함수 하나이므로, 여기 넣지 않으면 탭이 컨트롤 밑으로 들어간다. }
  Result := Result + GetHeaderControlAreaWidth;

  LCount := 0;
  for I := 0 to FToolbarItems.Count - 1 do
  begin
    if not FToolbarItems[I].Visible then
      Continue;

    if LCount = 0 then
      Result := Result + Sc(BTN_MARGIN)
    else
      Result := Result + Sc(BTN_GAP);

    Result := Result + GetToolbarItemWidth(FToolbarItems[I]);
    Inc(LCount);
  end;

  if LCount > 0 then
    Result := Result + Sc(BTN_MARGIN);
end;

function TPageControl.GetHeaderControlAreaWidth: Integer;
begin
  Result := 0;

  { 주의: 폭을 지정하지 않았으면(0) <b>자리를 떼지 않는다</b> — 그 모드는 「남으면 쓴다」이고,
    자리를 떼는 순간 「탭이 줄어드는데 컨트롤은 비어 있는」 상태가 된다. }
  if not Assigned(FHeaderControl) or not FHeaderControl.Visible or (FHeaderControlWidth <= 0) then
  begin
    Exit;
  end;

  { 세로 띠에서는 컨트롤을 감추므로(LayoutHeaderControl) 자리도 떼지 않는다. }
  if IsVerticalTabBar then
  begin
    Exit;
  end;

  Result := Sc(FHeaderControlWidth) + Sc(BTN_GAP) * 2;
end;

procedure TPageControl.TabListItemClick(ASender: TObject);
begin
  if not (ASender is TMenuItem) then
  begin
    Exit;
  end;

  { Tag 에 담아 둔 탭 인덱스로 옮겨 간다 — 캡션으로 되짚지 않는다. 번역되거나 같은 제목이
    둘이면 캡션 비교는 엉뚱한 탭을 고른다.
    주의: <b>여기서 바로 옮기지 않고 미룬다.</b> 지금은 팝업의 추적 루프 안이고, 이 항목은
      FTabListMenu 가 소유한다 — OnTabChange 를 받은 앱이 탭을 닫거나 목록을 다시 열면
      <b>실행 중인 항목이 해제</b>된다. 컨텍스트 메뉴의 닫기 계열도 같은 이유로 미룬다. }
  PostMessage(Handle, WM_USER + 200, TAB_ACT_ACTIVATE, TMenuItem(ASender).Tag);
end;

procedure TPageControl.ShowTabListPopup;
begin
  if FTabListMenu = nil then
  begin
    FTabListMenu := TPopupMenu.Create(nil);
  end;

  { 주의: 목록은 펼칠 때마다 다시 짓는다 — 탭은 열리고 닫히고 이름이 바뀐다.
    주의: 여기서 Clear 하는 것은 안전하다(팝업이 아직 떠 있지 않다). 항목 <b>클릭 핸들러</b>
      안에서 지우면 추적 루프가 아직 그 항목을 붙잡고 있어 해제된 객체를 읽는다.
    주의: 탭이 아주 많을 때를 위해 묶어서 고친다 — TCollection 은 항목마다 Update 를 부르므로
      감싸지 않으면 개수의 제곱으로 늘어난다. (뜬 뒤의 비용은 팝업이 이미 감당한다:
      높이는 모니터 작업영역에서 잘려 스크롤되고, 그리기는 뷰포트 밖 항목을 건너뛴다.) }
  FTabListMenu.Items.BeginUpdate;
  try
    FTabListMenu.Items.Clear;

    { 실제로 <b>담은</b> 개수다 — 숨은 탭은 목록에 없으므로 세지 않는다. FTabs 의 인덱스로
      세면 숨은 탭이 섞였을 때 구분선 간격이 들쭉날쭉해진다. }
    var LShown := 0;

    for var I := 0 to FTabs.Count - 1 do
    begin
      var LTab := FTabs[I];
      if not LTab.TabVisible then
      begin
        Continue;
      end;

      { 몇 개마다 점선 — 긴 목록에서 눈이 자리를 잃지 않게 한다(악보의 마디줄). }
      if (FTabListGroupSize > 0) and (LShown > 0) and
         (LShown mod FTabListGroupSize = 0) then
      begin
        FTabListMenu.AddSeparator;
      end;

      var LTitle := LTab.Caption;
      var LPath := '';

      { 제목·경로는 문서 인터페이스에서 온다. 구현하지 않은 탭은 캡션 한 줄로 나온다 —
        파일과 무관한 페이지 컨트롤에도 그대로 쓸 수 있어야 한다. }
      var LDoc: ITabDocument;
      if Supports(LTab, ITabDocument, LDoc) then
      begin
        if LDoc.Title <> '' then
        begin
          LTitle := LDoc.Title;
        end;

        LPath := LDoc.FilePath;
        if LDoc.Modified then
        begin
          LTitle := LTitle + ' *';
        end;
      end;

      var LItem := FTabListMenu.AddItem(LTitle, TabListItemClick);
      LItem.SubCaption := LPath;
      LItem.Tag := I;

      { 주의: 활성 탭은 체크마크가 아니라 <b>라디오 점</b>으로 표시한다 — 탭은 여럿 중 하나만
        열려 있으므로 「켜짐/꺼짐」이 아니라 「그중 이것」이다. 점을 그리게 하는 것은
        GroupIndex 다(0 이면 체크마크가 나온다). }
      LItem.GroupIndex := 1;
      LItem.Checked := (I = FActiveTabIndex);

      Inc(LShown);
    end;

    { 목록 끝에 전체 동작 — 구분선으로 갈라 탭 하나를 고르는 것과 섞이지 않게 한다.
      핸들러는 컨텍스트 메뉴와 공유한다(PostMessage 로 미루는 것까지 같다). }
    if LShown > 0 then
    begin
      FTabListMenu.AddSeparator;
      FTabListMenu.AddItem(SLangDef('tab.close_all', '모두 닫기'), ContextCloseAll, '', 'close-all');
    end;
  finally
    FTabListMenu.Items.EndUpdate;
  end;

  { 세로 띠에서는 단추의 내용 쪽 모서리에서 펼친다 — 왼쪽 띠면 오른쪽 옆, 오른쪽 띠면 아래. }
  var LRect := TabBarRectToClient(TabListButtonRect);
  var LPt: TPoint;
  if FTabOptions.FPosition = tpLeft then
  begin
    LPt := ClientToScreen(Point(LRect.Right + Sc(2), LRect.Top));
  end
  else
  begin
    LPt := ClientToScreen(Point(LRect.Left, LRect.Bottom + Sc(2)));
  end;

  FTabListMenu.Popup(LPt.X, LPt.Y);
end;

function TPageControl.HasTabListButton: Boolean;
begin
  { 탭이 없으면 보여 줄 목록도 없다 — 빈 자리만 차지한다. }
  Result := FShowTabListButton and (FTabs.Count > 0) and (not FTabListOnOverflow or TabsOverflow);
end;

{ 탭이 다 보이지 않는가. 주의: 목록 버튼이 없을 때의 자리로 잰다 — 버튼 몫을 빼고 재면 버튼이 나온 탓에 넘쳐
  버튼이 나왔다 들어갔다 한다. }
function TPageControl.TabsOverflow: Boolean;
begin
  if FTabOptions.FPosition in [tpLeft, tpRight] then
    Exit(False);
  var LRoom := TabBarLength - GetToolbarAreaWidth - Sc(FTabOptions.FMarginStart);
  if HasAddButton then
    Dec(LRoom, Sc(BTN_DIAM + 4));
  Result := GetTotalTabsWidth > LRoom;
end;

procedure TPageControl.SetTabListOnOverflow(AValue: Boolean);
begin
  if FTabListOnOverflow <> AValue then
  begin
    FTabListOnOverflow := AValue;
    Realign;
    Invalidate;
  end;
end;

function TPageControl.TabListButtonRect: TRect;
begin
  { 주의: 탭 영역이 아니라 <b>클라이언트 좌측</b> 기준이다. 그래서 FScrollOffset 이 아무리
    움직여도 이 자리는 변하지 않는다 — 요구사항의 '항상 좌측 고정'이 여기서 나온다.
    주의: 크기는 그리기·히트 판정과 <b>같은 Sc() 경로</b>를 탄다 — 한쪽만 스케일하면 보이는 곳과
    눌리는 곳이 갈린다. }
  var LTop := 0;
  if FTabOptions.FPosition = tpBottom then
  begin
    LTop := Height - GetTabRowHeight;
  end;

  var LCY := LTop + GetTabRowHeight div 2;
  var LR := Sc(BTN_DIAM) div 2;
  Result := Rect(Sc(BTN_MARGIN), LCY - LR, Sc(BTN_MARGIN) + Sc(BTN_DIAM), LCY + LR);
end;

function TPageControl.HitTestTabListButton(AX, AY: Integer): Boolean;
begin
  Result := HasTabListButton and PtInRect(TabListButtonRect, Point(AX, AY));
end;

procedure TPageControl.SetShowTabListButton(AValue: Boolean);
begin
  if FShowTabListButton <> AValue then
  begin
    FShowTabListButton := AValue;
    { ShowAddButton 과 같다 — 버튼이 생기고 사라지면 탭이 쓸 수 있는 가로 폭이 달라진다. }
    Realign;
    Invalidate;
  end;
end;

function TPageControl.GetLeftAreaWidth: Integer;
begin
  Result := 0;

  { 좌측 고정 버튼이 쓰는 폭만큼 탭이 오른쪽에서 시작한다. 이 한 줄이 배치를 정하므로
    버튼을 따로 '피해서' 그릴 필요가 없다.
    주의: 버튼 앞 여백(BTN_MARGIN)도 <b>버튼이 있을 때만</b> 둔다 — 늘 두면 MarginStart 와 겹쳐 첫 탭
      앞이 넓게 빈다. 첫 탭 어깨가 들어갈 자리는 MarginStart 가 맡는다. }
  if HasTabListButton then
  begin
    Inc(Result, Sc(BTN_MARGIN) + Sc(BTN_DIAM) + Sc(BTN_GAP));
  end;

  if FTabOptions.FAlignment = taTabRight then
    Inc(Result, GetToolbarAreaWidth);
end;

function TPageControl.GetRightAreaWidth: Integer;
begin
  if FTabOptions.FAlignment = taTabRight then
    Result := 0
  else
    Result := GetToolbarAreaWidth;
end;

function TPageControl.GetTabsAreaLeft: Integer;
begin
  { MarginStart 는 '첫 탭이 시작하는 쪽'의 여백이다 — 좌측 정렬이면 왼쪽에 준다.
    우측 정렬이면 탭이 오른쪽에 몰리므로 이 여백은 GetTabsAreaRight 가 오른쪽에 준다. }
  Result := GetLeftAreaWidth;
  if FTabOptions.FAlignment = taTabLeft then
    Inc(Result, Sc(FTabOptions.FMarginStart));
end;

function TPageControl.GetTabsAreaRight: Integer;
begin
  Result := TabBarLength - GetRightAreaWidth;
  if HasAddButton then
    Dec(Result, Sc(BTN_DIAM + 4));
  { 우측 정렬이면 첫 탭(=오른쪽 끝 탭)이 오른쪽에서 MarginStart 만큼 떨어지게 한다. }
  if FTabOptions.FAlignment = taTabRight then
    Dec(Result, Sc(FTabOptions.FMarginStart));
  if Result < GetTabsAreaLeft then
    Result := GetTabsAreaLeft;
end;

function TPageControl.HasAddButton: Boolean;
begin
  // 주의: <b>핸들러 유무를 보지 않는다.</b> <c>Assigned(FOnAddTabClick)</c> 도 함께
  // 보면 켜는 스위치가 둘이라 <c>ShowAddButton := True</c> 를 쓴 쪽이 "왜 안
  // 나오지" 를 하게 된다. 표준 VCL 도
  // <c>OnClick</c> 없는 버튼을 그대로 보여 준다 — 보이기를 정하는 것은 표시 프로퍼티다.
  // 대신 기본값을 <c>False</c> 로 두어, 켜 달라고 하지 않은 컨트롤에는 생기지 않는다.
  // 주의: tsCompact 는 폼 에디터형 고정 탭이라 [+] 버튼을 두지 않는다(닫기·스크롤과 동일 방침).
  Result := FShowAddButton and (FTabOptions.FStyle <> tsCompact);
end;

function TPageControl.GetTabsAreaWidth: Integer;
begin
  Result := GetTabsAreaRight - GetTabsAreaLeft;
  if Result < 0 then
    Result := 0;
end;

procedure TPageControl.HideDragGhost;
begin
  FreeAndNil(FDragGhost);
  FDragGhostDetach := False;
end;

{ 주의: 고스트 픽셀을 굽는다. 위치는 UpdateDragGhost 가 따로 옮기므로 여기서는 내용만 본다 —
  드래그 중 마우스가 움직일 때마다 다시 구우면 안 된다. }
procedure TPageControl.RenderDragGhost;
var
  LBarBg: TColor;          { 주의: 클로저가 캡처한다 — 인라인 변수로 두면 컴파일되지 않는다 }
  LDetach: Boolean;
  LH: Integer;
  LPosition: TTabPosition;
  LPpi: Integer;
  LTabIndex: Integer;
  LW: Integer;
begin
  if not Assigned(FDragGhost) then
  begin
    Exit;
  end;

  LDetach := FDragDetachMode and Assigned(FDetachBitmap)
    and (FDetachBitmap.Width > 0) and (FDetachBitmap.Height > 0);
  LPpi := CurrentPPI;

  if LDetach then
  begin
    { 비율을 지켜 줄인다 — 원본은 OnTabPreview 가 준 그대로 들고 있다. }
    var LScale := Min(Sc(DETACH_PREVIEW_MAXW) / FDetachBitmap.Width,
      Sc(DETACH_PREVIEW_MAXH) / FDetachBitmap.Height);
    if LScale > 1.0 then
    begin
      LScale := 1.0;
    end;

    LW := Max(Sc(40), Round(FDetachBitmap.Width * LScale));
    LH := Max(Sc(30), Round(FDetachBitmap.Height * LScale));

    FDragGhost.Render(LW, LH,
      procedure(AD2D: TD2DCanvas)
      begin
        { 주의: D2D 는 선형 보간이다 — GDI StretchDraw 의 기본 COLORONCOLOR 는 축소할 때
          픽셀을 버려 글자가 계단으로 깨졌다. }
        AD2D.DrawBitmap(FDetachBitmap, Rect(0, 0, LW, LH));
      end);
  end
  else
  begin
    LTabIndex := FDragTabIndex;
    if (LTabIndex < 0) or (LTabIndex >= FTabs.Count) then
    begin
      Exit;
    end;

    LW := GetTabWidth(LTabIndex);
    LH := GetTabRowHeight;
    { 탭 바 배경(::bar 부분) — 실제 탭 바와 같은 오버레이 지점을 공유한다. }
    ResolveStyleColor(ResolvedPartStyle('bar', ssNormal).Bg, Theme('tab.bar'), LBarBg);

    if IsVerticalTabBar then
    begin
      { 세로 띠의 고스트는 탭 줄과 같은 변환으로 돌려 굽는다 — 표면은 가로·세로가 바뀐다. }
      LPosition := FTabOptions.FPosition;
      FDragGhost.Render(LH, LW,
        procedure(AD2D: TD2DCanvas)
        begin
          AD2D.PPI := LPpi;
          AD2D.FillRect(Rect(0, 0, LH, LW), LBarBg);
          AD2D.SetFont(Font.Name, Font.Size);
          AD2D.PushTransform(TTabStyleRenderer.BarMatrix(LPosition, LH));
          try
            PaintTab(AD2D, LTabIndex, 0, LW, 0);
          finally
            AD2D.PopTransform;
          end;
        end);
    end
    else
    begin
      FDragGhost.Render(LW, LH,
        procedure(AD2D: TD2DCanvas)
        begin
          { 주의: 재는 배율과 그리는 배율을 맞춘다 — 갈리면 상자가 글자보다 작게 잡힌다.
            PPI 는 글꼴 pt→px 환산에만 쓰이므로 좌표는 그대로 픽셀이다. }
          AD2D.PPI := LPpi;
          AD2D.FillRect(Rect(0, 0, LW, LH), LBarBg);
          AD2D.SetFont(Font.Name, Font.Size);
          PaintTab(AD2D, LTabIndex, 0, LW, 0);
        end);
    end;
  end;

  FDragGhostDetach := LDetach;
end;

procedure TPageControl.ShowDragGhost;
begin
  HideDragGhost;

  if (FDragTabIndex < 0) or (FDragTabIndex >= FTabs.Count) then
  begin
    Exit;
  end;

  FDragGhost := TGhostWindow.Create(Handle);
  FDragGhost.Opacity := DRAG_GHOST_OPACITY;

  RenderDragGhost;
  UpdateDragGhost;
  FDragGhost.Show;
end;

procedure TPageControl.UpdateDragGhost;
var
  LX: Integer;
  LY: Integer;
begin
  if not Assigned(FDragGhost) then
  begin
    Exit;
  end;

  var LDetach := FDragDetachMode and Assigned(FDetachBitmap)
    and (FDetachBitmap.Width > 0) and (FDetachBitmap.Height > 0);

  { 보여 줄 내용이 바뀐 때만 다시 굽는다(탭 고스트 ↔ 내용 미리보기). }
  if LDetach <> FDragGhostDetach then
  begin
    RenderDragGhost;
  end;

  if FDragGhost.Width <= 0 then
  begin
    Exit;
  end;

  { detach 모드면 미리보기를 커서 중앙에, 아니면 탭 고스트를 탭 바 위치에 놓는다. }
  if LDetach then
  begin
    LX := FDragCurrentClient.X - FDragGhost.Width div 2;
    LY := FDragCurrentClient.Y - Sc(8);
  end
  else
  begin
    LX := FDragCurrentX - FDragTabOffsetX;
    if FTabOptions.FPosition = tpBottom then
    begin
      LY := Height - GetTabRowHeight;
    end
    else
    begin
      LY := 0;
    end;

    { 세로 띠는 탭 줄 좌표의 탭 칸을 클라이언트로 옮긴 그 모서리에 둔다. }
    if IsVerticalTabBar then
    begin
      var LCell := TabBarRectToClient(Rect(LX, LY, LX + GetTabWidth(FDragTabIndex), LY + GetTabRowHeight));
      LX := LCell.Left;
      LY := LCell.Top;
    end;
  end;

  FDragGhost.MoveTo(ClientToScreen(Point(LX, LY)));
end;

{ 탭을 되돌릴 때 쓸 안정 식별자. 없으면 빈 문자열(저장 대상에서 빠진다). }
function PageTabKey(ATab: TPageTabSheet): string;
begin
  Result := ATab.GetTabId;
  if Result = '' then
  begin
    Result := ATab.Name;
  end;
end;

function TPageControl.SaveLayout: string;
begin
  var LRoot := TJsonObject.Create;
  try
    LRoot.I['v'] := 1;

    var LActive := '';
    var LTabs := LRoot.A['tabs'];
    for var I := 0 to FTabs.Count - 1 do
    begin
      var LKey := PageTabKey(FTabs[I]);
      if LKey = '' then
      begin
        Continue;                     { 식별할 수 없는 탭은 담지 않는다 }
      end;

      var LItem := LTabs.AddObject;
      LItem.S['k'] := LKey;
      LItem.B['pinned'] := FTabs[I].Pinned;
      LItem.B['visible'] := FTabs[I].TabVisible;

      if I = FActiveTabIndex then
      begin
        LActive := LKey;
      end;
    end;

    LRoot.S['active'] := LActive;

    Result := LRoot.ToJSON;
  finally
    LRoot.Free;
  end;
end;

procedure TPageControl.LoadLayout(const AJson: string);
begin
  if AJson = '' then
  begin
    Exit;
  end;

  var LRoot := TJsonHelper.TryParseObj(AJson);
  if LRoot = nil then
  begin
    Exit;
  end;

  try
    var LTabs := LRoot.PathArr('tabs');
    if not Assigned(LTabs) then
    begin
      Exit;
    end;

    { 저장된 순서대로 앞에서부터 끌어다 놓는다. 저장에 없는 탭은 건드리지 않으므로
      자연히 뒤로 밀린다 — 새 버전에서 늘어난 탭이 사라지지 않게 하는 쪽을 택했다. }
    var LTarget := 0;
    for var I := 0 to LTabs.Count - 1 do
    begin
      if (LTabs.Types[I] <> jdtObject) then
      begin
        Continue;
      end;

      var LItem := LTabs.O[I];

      var LKey := LItem.Str('k');
      if LKey = '' then
      begin
        Continue;
      end;

      var LFound := -1;
      for var J := 0 to FTabs.Count - 1 do
      begin
        if SameText(PageTabKey(FTabs[J]), LKey) then
        begin
          LFound := J;
          Break;
        end;
      end;

      if LFound < 0 then
      begin
        Continue;                     { 지금은 없는 탭 — 건너뛴다 }
      end;

      if LFound <> LTarget then
      begin
        MoveTab(LFound, LTarget);
      end;

      FTabs[LTarget].Pinned := LItem.Bool('pinned', False);
      FTabs[LTarget].TabVisible := LItem.Bool('visible', True);

      Inc(LTarget);
    end;

    var LActive := LRoot.Str('active');
    if LActive <> '' then
    begin
      var LTab := FindTabById(LActive);
      if not Assigned(LTab) then
      begin
        for var J := 0 to FTabs.Count - 1 do
        begin
          if SameText(PageTabKey(FTabs[J]), LActive) then
          begin
            LTab := FTabs[J];
            Break;
          end;
        end;
      end;

      if Assigned(LTab) then
      begin
        ActivePage := LTab;
      end;
    end;
  finally
    LRoot.Free;
  end;

  Invalidate;
end;

procedure TPageControl.MoveTab(AFromIndex, AToIndex: Integer);
begin
  if (AFromIndex < 0) or (AFromIndex >= FTabs.Count) or
     (AToIndex < 0) or (AToIndex >= FTabs.Count) then
    Exit;

  { 고정 탭은 왼쪽 — 드래그(스왑)와 같은 규칙: 비고정 탭은 고정 탭 앞으로, 고정 탭은 비고정 탭 뒤로 못 간다 }
  var LPinnedCount := PinnedCount;
  if FTabs[AFromIndex].Pinned then
  begin
    if AToIndex > LPinnedCount - 1 then
      AToIndex := LPinnedCount - 1;
  end
  else
  if AToIndex < LPinnedCount then
    AToIndex := LPinnedCount;

  if AFromIndex = AToIndex then
    Exit;

  FTabs.OwnsObjects := False;
  try
    var LTab := FTabs[AFromIndex];
    FTabs.Delete(AFromIndex);
    FTabs.Insert(AToIndex, LTab);
  finally
    FTabs.OwnsObjects := True;
  end;

  { 활성 탭 인덱스 추적 }
  if FActiveTabIndex = AFromIndex then
    FActiveTabIndex := AToIndex
  else
  if (AFromIndex < FActiveTabIndex) and (AToIndex >= FActiveTabIndex) then
    Dec(FActiveTabIndex)
  else
  if (AFromIndex > FActiveTabIndex) and (AToIndex <= FActiveTabIndex) then
    Inc(FActiveTabIndex);

  Invalidate;
end;

procedure TPageControl.ClampScrollOffset;
begin
  { 유효 범위 [0, 총탭폭 - 영역폭] 로만 제한한다. 과거엔 초과 시 TabLeftPos(FirstVisibleTabIndex)
    로 되돌려(under-scroll) EnsureTabVisible 가 맞춰둔 마지막 탭 스크롤을 무효화 → 마지막 탭이
    잘렸다. 최대값(LTotal-LArea)으로 클램프하면 마지막 탭이 항상 완전히 보인다. }
  var LTotal := GetTotalTabsWidth;
  var LArea := GetTabsAreaWidth;
  var LMax := LTotal - LArea;
  if LMax < 0 then
    LMax := 0;

  if FScrollOffset > LMax then
    FScrollOffset := LMax;
  if FScrollOffset < 0 then
    FScrollOffset := 0;
end;

function TPageControl.CanScrollLeft: Boolean;
begin
  Result := FScrollOffset > 0;
end;

function TPageControl.CanScrollRight: Boolean;
var
  LMax: Integer;
begin
  LMax := GetTotalTabsWidth - GetTabsAreaWidth;
  if LMax < 0 then
  begin
    LMax := 0;
  end;

  Result := FScrollOffset < LMax;
end;

function TPageControl.FirstVisibleTabIndex: Integer;
var
  LAccum, I: Integer;
begin
  Result := 0;
  LAccum := 0;
  for I := 0 to FTabs.Count - 1 do
  begin
    Inc(LAccum, GetTabWidth(I));
    if LAccum > FScrollOffset then
    begin
      Result := I;
      Exit;
    end;
  end;
end;

function TPageControl.TabLeftPos(AIndex: Integer): Integer;
var
  I: Integer;
begin
  Result := 0;
  for I := 0 to AIndex - 1 do
  begin
    Inc(Result, GetTabWidth(I));
    { 고정/비고정 경계에 여백 삽입 }
    if (I < FTabs.Count - 1) and FTabs[I].Pinned and not FTabs[I + 1].Pinned then
      Inc(Result, Sc(8));
  end;
end;

procedure TPageControl.ScrollTabsLeft;
var
  LIdx: Integer;
begin
  LIdx := FirstVisibleTabIndex;
  if LIdx > 0 then
    FScrollOffset := TabLeftPos(LIdx - 1)
  else
    FScrollOffset := 0;
  ClampScrollOffset;
  SnapActiveTabAfterScroll(-1);
  Invalidate;
end;

procedure TPageControl.ScrollTabsRight;
var
  LIdx: Integer;
begin
  LIdx := FirstVisibleTabIndex;
  if LIdx < FTabs.Count - 1 then
    FScrollOffset := TabLeftPos(LIdx + 1);
  ClampScrollOffset;
  SnapActiveTabAfterScroll(1);
  Invalidate;
end;

procedure TPageControl.TabWidthChanged;
begin
  { 주의: <b>폭이 바뀌면 활성 탭을 다시 맞춘다</b>. 빈 제목으로 등록돼 곧바로 활성이 된 탭에
    나중에 제목이 붙으면, 활성화 때 잰 폭은 좁은 값이라 넓어진 탭의 오른쪽이 [+] 밑으로 잘린다. 다시 활성화해도
    「이미 활성」이라 SetActiveTabIndex 가 맞추지 않는다. 크기 변경(Resize)과 같은 보정을 폭 변경에도 건다. }
  EnsureTabVisible(FActiveTabIndex);
  Invalidate;
end;

function TPageControl.ActiveTabSpan(out ALeft, ARight: Integer): Boolean;
begin
  ALeft := 0;
  ARight := 0;
  Result := (FActiveTabIndex >= 0) and (FActiveTabIndex < FTabs.Count);
  if not Result then
  begin
    Exit;
  end;

  { EnsureTabVisible·그리기와 같은 누적이다(고정 경계 여백은 그리기에도 없다). }
  for var I := 0 to FActiveTabIndex - 1 do
  begin
    Inc(ALeft, GetTabWidth(I));
  end;

  ARight := ALeft + GetTabWidth(FActiveTabIndex);
end;

function TPageControl.ScrollLayoutKey: TArray<Integer>;
begin
  var LLeft: Integer;
  var LRight: Integer;
  ActiveTabSpan(LLeft, LRight);
  Result := [GetTabsAreaWidth, GetTotalTabsWidth, FActiveTabIndex, LLeft, LRight];
end;

function TPageControl.SyncActiveTabScroll: Boolean;
begin
  Result := False;
  { 주의: <b>탭 영역이나 탭 폭이 바뀐 뒤에는 활성 탭을 다시 다 보이게 맞춘다</b>(안 하면 넘친 탭 줄에서
    활성 탭이 + 단추 옆에 반만 그려진다). 맞추는 호출(EnsureTabVisible)을 폭이 바뀌는 길마다
    다는 방식은 새기 쉽다 — + 단추·목록 단추·도구 항목·글꼴·옵션(여백·최소폭·닫기 단추)·다른 탭
    끼우기는 Realign·Invalidate 로만 이어진다. 그래서 길을 세지 않고
    <b>배치 열쇠</b>(영역 폭·전체 폭·활성 탭과 그 자리)가 마지막으로 맞춘 때와 달라졌는지를 그리기·판정 직전에
    본다. 스크롤 위치는 열쇠에 넣지 않는다 — 사용자가 ‹ › 로 넘긴 것은 되돌리지 않는다. }
  var LKey := ScrollLayoutKey;
  if (Length(LKey) = Length(FScrollLayoutKey)) and CompareMem(@LKey[0], @FScrollLayoutKey[0], Length(LKey) * SizeOf(Integer)) then
  begin
    Exit;
  end;

  var LOld := FScrollOffset;
  EnsureTabVisible(FActiveTabIndex);
  Result := FScrollOffset <> LOld;
end;

procedure TPageControl.EnsureTabVisible(AIndex: Integer);
var
  LTabLeft, LTabRight: Integer;
  LAreaWidth, LTotal: Integer;
  I: Integer;
begin
  { 지금 배치에 맞췄다는 표시 — SyncActiveTabScroll 은 이것이 달라졌을 때만 다시 맞춘다. }
  FScrollLayoutKey := ScrollLayoutKey;

  if (AIndex < 0) or (AIndex >= FTabs.Count) then
    Exit;

  LAreaWidth := GetTabsAreaWidth;
  LTotal := GetTotalTabsWidth;

  { 전부 들어오면 스크롤 불필요. }
  if LTotal <= LAreaWidth then
  begin
    FScrollOffset := 0;
    Exit;
  end;

  { 대상 탭의 논리 좌/우 좌표(스크롤 무관). }
  LTabLeft := 0;
  for I := 0 to AIndex - 1 do
    LTabLeft := LTabLeft + GetTabWidth(I);
  LTabRight := LTabLeft + GetTabWidth(AIndex);

  { 좌측으로 벗어나면 좌측 정렬, 우측으로 벗어나면 우측 끝을 영역 오른쪽에 맞춘다.
    (GetTabsAreaWidth 는 이미 [+]·네비 버튼 영역을 제외하므로 별도 여백을 더하지 않는다 —
    과거 +BTN_DIAM 여백은 과다 스크롤을 유발해 ClampScrollOffset 이 되돌리며 마지막 탭이 잘렸다.) }
  if LTabLeft < FScrollOffset then
    FScrollOffset := LTabLeft
  else
  if LTabRight > FScrollOffset + LAreaWidth then
    FScrollOffset := LTabRight - LAreaWidth;

  { 유효 범위로 클램프. }
  if FScrollOffset > LTotal - LAreaWidth then
    FScrollOffset := LTotal - LAreaWidth;
  if FScrollOffset < 0 then
    FScrollOffset := 0;
end;

function TPageControl.IndexOfTab(ATab: TPageTabSheet): Integer;
begin
  if ATab = nil then
  begin
    Exit(-1);
  end;

  for var I := 0 to FTabs.Count - 1 do
    if FTabs[I] = ATab then
    begin
      Exit(I);
    end;

  Result := -1;
end;

procedure TPageControl.ActivateTab(ATab: TPageTabSheet);
var
  LIdx: Integer;
begin
  LIdx := IndexOfTab(ATab);
  if LIdx >= 0 then
    ActiveTabIndex := LIdx;
end;

function TPageControl.FindFirstTab(
  AMatch: TFunc<TPageTabSheet, Boolean>): TPageTabSheet;
begin
  if not Assigned(AMatch) then
  begin
    Exit(nil);
  end;

  for var I := 0 to FTabs.Count - 1 do
    if AMatch(FTabs[I]) then
    begin
      Exit(FTabs[I]);
    end;

  Result := nil;
end;

function TPageControl.FindTabByClass(ATabClass: TClass): TPageTabSheet;
begin
  if ATabClass = nil then
  begin
    Exit(nil);
  end;

  for var I := 0 to FTabs.Count - 1 do
    if FTabs[I].InheritsFrom(ATabClass) then
    begin
      Exit(FTabs[I]);
    end;

  Result := nil;
end;

function TPageControl.FindTabByContent(AContentClass: TClass): TPageTabSheet;
begin
  if AContentClass = nil then
  begin
    Exit(nil);
  end;

  for var I := 0 to FTabs.Count - 1 do
  begin
    if FTabs[I].ControlCount = 0 then
    begin
      Continue;
    end;

    if FTabs[I].Controls[0].InheritsFrom(AContentClass) then
    begin
      Exit(FTabs[I]);
    end;

  end;
  Result := nil;
end;

function TPageControl.FindTabById(const AId: string): TPageTabSheet;
begin
  Result := nil;
  if AId = '' then
  begin
    Exit;  { 빈 ID 는 매칭 안 함 (기본값 충돌 방지) }
  end;

  for var I := 0 to FTabs.Count - 1 do
    if SameText(FTabs[I].GetTabId, AId) then
      Exit(FTabs[I]);
end;

function TPageControl.ActivateFirstTab(
  AMatch: TFunc<TPageTabSheet, Boolean>): Boolean;
var
  LTab: TPageTabSheet;
begin
  LTab := FindFirstTab(AMatch);
  Result := LTab <> nil;
  if Result then
    ActivateTab(LTab);
end;

function TPageControl.AddTab(const ACaption: string): TPageTabSheet;
var
  LLocked: Boolean;
begin
  LLocked := False;
  if HandleAllocated then
  begin
    SendMessage(Handle, WM_SETREDRAW, 0, 0);
    LLocked := True;
  end;

  FUpdating := True;
  try
    Result := CreateTabSheet;
    Result.FPageControl := Self;
    Result.Parent := Self;
    Result.Align := alClient;
    Result.Caption := ACaption;
    Result.Color := Theme('bg');
    FTabs.Add(Result);

    SetActiveTabIndex(FTabs.Count - 1);
  finally
    FUpdating := False;

    if LLocked then
    begin
      SendMessage(Handle, WM_SETREDRAW, 1, 0);
      RedrawWindow(Handle, nil, 0, RDW_INVALIDATE or RDW_ALLCHILDREN);
    end;
  end;
end;

function TPageControl.AddTabSheet(ASheet: TPageTabSheet;
  const ACaption: string): TPageTabSheet;
var
  LLocked: Boolean;
begin
  LLocked := False;
  if HandleAllocated then
  begin
    SendMessage(Handle, WM_SETREDRAW, 0, 0);
    LLocked := True;
  end;

  FUpdating := True;
  try
    Result := ASheet;
    Result.FPageControl := Self;
    Result.Parent := Self;
    Result.Align := alClient;
    Result.Caption := ACaption;
    Result.Color := Theme('bg');
    FTabs.Add(Result);

    SetActiveTabIndex(FTabs.Count - 1);
  finally
    FUpdating := False;

    if LLocked then
    begin
      SendMessage(Handle, WM_SETREDRAW, 1, 0);
      RedrawWindow(Handle, nil, 0, RDW_INVALIDATE or RDW_ALLCHILDREN);
    end;
  end;
end;

function TPageControl.ExtractTabSheet(ATab: TPageTabSheet): Boolean;
begin
  var LIndex := FTabs.IndexOf(ATab);

  if LIndex < 0 then
  begin
    Exit(False);
  end;

  // 활성 보정은 CloseTab 과 같은 규칙이다 — 두 길이 다른 탭을 앞에 세우면 사용자는 차이를 버그로 읽는다.
  var LNewActive := FActiveTabIndex;

  if LIndex <= FActiveTabIndex then
  begin
    Dec(LNewActive);

    if LNewActive < 0 then
    begin
      LNewActive := 0;
    end;
  end;

  // 주의: 호버·메뉴 대상 인덱스는 목록이 줄면 엉뚱한 탭을 가리킨다.
  FHoverTabIndex := -1;
  FHoverCloseIndex := -1;
  FContextTabIndex := -1;

  FActiveTabIndex := -1;
  FTabs.Extract(ATab);
  ATab.Visible := False;
  ATab.FPageControl := nil;

  if FTabs.Count = 0 then
  begin
    Invalidate;

    if Assigned(FOnTabChange) then
    begin
      FOnTabChange(Self, -1);
    end;
  end
  else
  begin
    ClampScrollOffset;
    SetActiveTabIndex(LNewActive);
    Invalidate;
  end;

  Result := True;
end;

procedure TPageControl.InsertTabSheet(ATab: TPageTabSheet; AIndex: Integer; AActivate: Boolean);
begin
  if not Assigned(ATab) then
  begin
    Exit;
  end;

  var LOwnIndex := FTabs.IndexOf(ATab);

  if LOwnIndex >= 0 then
  begin
    if (AIndex < 0) or (AIndex >= FTabs.Count) then
    begin
      AIndex := FTabs.Count - 1;
    end;

    MoveTab(LOwnIndex, AIndex);

    if AActivate then
    begin
      ActivateTab(ATab);
    end;

    Exit;
  end;

  if Assigned(ATab.PageControl) then
  begin
    ATab.PageControl.ExtractTabSheet(ATab);
  end;

  // 주의: 옛 컨트롤이 소유자면 소유도 옮긴다. 소유자만 해제 통지(Notification)를 받으므로, 그대로 두면
  //   옛 컨트롤이 해제될 때 이 탭을 함께 해제하고도 이 컨트롤의 FTabs 에는 죽은 포인터가 남는다.
  if (ATab.Owner is TPageControl) and (ATab.Owner <> Self) then
  begin
    ATab.Owner.RemoveComponent(ATab);
    InsertComponent(ATab);
  end;

  if (AIndex < 0) or (AIndex > FTabs.Count) then
  begin
    AIndex := FTabs.Count;
  end;

  // 주의: 비고정 탭이 고정 탭 앞에 서면 「고정 탭은 왼쪽」이 깨진다 — PinTab 과 같은 규칙.
  if not ATab.Pinned then
  begin
    var LPinnedCount := PinnedCount;

    if AIndex < LPinnedCount then
    begin
      AIndex := LPinnedCount;
    end;
  end;

  var LActivate := AActivate or (FTabs.Count = 0);
  var LLocked := False;

  if HandleAllocated then
  begin
    SendMessage(Handle, WM_SETREDRAW, 0, 0);
    LLocked := True;
  end;

  FUpdating := True;
  try
    ATab.FPageControl := Self;
    ATab.Parent := Self;
    ATab.Align := alClient;
    FTabs.Insert(AIndex, ATab);

    if (FActiveTabIndex >= 0) and (FActiveTabIndex >= AIndex) then
    begin
      Inc(FActiveTabIndex);
    end;

    if LActivate then
    begin
      SetActiveTabIndex(AIndex);
    end
    else
    begin
      ATab.Visible := False;
    end;
  finally
    FUpdating := False;

    if LLocked then
    begin
      SendMessage(Handle, WM_SETREDRAW, 1, 0);
      RedrawWindow(Handle, nil, 0, RDW_INVALIDATE or RDW_ALLCHILDREN);
    end;
  end;

  Invalidate;
end;

procedure TPageControl.SetAddButtonEnabled(AValue: Boolean);
begin
  if FAddButtonEnabled <> AValue then
  begin
    FAddButtonEnabled := AValue;

    { 더하기 단추의 활성 여부가 그리기와 히트테스트 양쪽에 쓰인다. }
    Invalidate;
  end;
end;

procedure TPageControl.SetShowNavButtons(AValue: Boolean);
begin
  if FShowNavButtons <> AValue then
  begin
    FShowNavButtons := AValue;

    { 이동 단추가 자리를 차지하므로 탭 배치가 달라진다. }
    Invalidate;
  end;
end;

procedure TPageControl.CloseTab(AIndex: Integer);
var
  LNewActive: Integer;
  LAllow: Boolean;
begin
  if (AIndex < 0) or (AIndex >= FTabs.Count) then
    Exit;

  { 고정 탭은 닫기 불가 }
  if FTabs[AIndex].Pinned then
    Exit;

  { 탭이 닫기를 일시 거부 (예: 쿼리 실행 중 — 닫으면 펌프 후 dangling 접근). }
  if not FTabs[AIndex].CanClose then
    Exit;

  // 콜백(FOnBeforeTabClose/FOnTabClose)이 탭 목록을 변경할 수 있으므로 대상 탭을 객체로 캡처한다.
  // 인덱스만으로 재확인하면 콜백 후 AIndex 가 엉뚱한 탭을 가리켜 잘못된 탭을 Free 할 수 있다.
  var LTargetTab := FTabs[AIndex];

  { 닫기 전 확인 (미저장 변경 등) }
  if Assigned(FOnBeforeTabClose) then
  begin
    LAllow := True;
    FOnBeforeTabClose(Self, AIndex, LAllow);
    if not LAllow then
      Exit;
  end;

  TLog.Instance.Info('Tab closed, index=' + IntToStr(AIndex), 'TAB');
  if Assigned(FOnTabClose) then
    FOnTabClose(Self, AIndex);

  { 재진입 방어: 콜백에서 대상 탭이 제거됐거나 목록 순서가 바뀌었을 수 있으므로 identity 로 재확인 }
  AIndex := FTabs.IndexOf(LTargetTab);
  if AIndex < 0 then
    Exit;   // 콜백이 이미 이 탭을 제거함

  LNewActive := FActiveTabIndex;
  if AIndex <= FActiveTabIndex then
  begin
    Dec(LNewActive);
    if LNewActive < 0 then
      LNewActive := 0;
  end;

  FActiveTabIndex := -1;
  var LTab := FTabs.Extract(LTargetTab);

  if FTabs.Count = 0 then
  begin
    Invalidate;
    if Assigned(FOnTabChange) then
      FOnTabChange(Self, -1);
  end
  else
  begin
    ClampScrollOffset;
    SetActiveTabIndex(LNewActive);
    Invalidate;
  end;

  { 마지막 탭이었으면 WebView2 보호 플래그 설정 (TWorkspaceQueryTab에서 사용) }
  if FTabs.Count = 0 then
    LTab.Tag := 1;

  { 주의: <b>여기서 해제하지 않는다 — 메시지 처리 한가운데일 수 있다.</b>
    <c>Ctrl+W</c> 로 닫으면 키 메시지는 <b>포커스를 가진 편집기</b>의 <c>WndProc</c> 을 타고
    폼의 단축키 처리로 간다. 그 안에서 이 함수가 불려 탭을 <b>동기적으로</b> 해제하면,
    돌아왔을 때 편집기의 <c>inherited WndProc</c> 이 <b>이미 해제된 <c>Self</c></b> 위에서
    계속 돌아 곧바로 죽는다(스택: <c>TObject.InheritsFrom</c> ← <c>TCustomTextEditor.WndProc</c>
    의 <c>inherited</c>).
    탭의 닫기 단추도 같다 — 그쪽은 이 컨트롤의 마우스 처리 한가운데다.
    주의: 그래서 <b>화면에서만 즉시 걷어내고</b> 해제는 메시지가 풀린 뒤로 미룬다. 이 유닛이
      컨텍스트 메뉴 동작을 <c>PostMessage</c> 로 미루는 것과 같은 까닭이다.
    주의: <b>핸들이 없으면 미룰 수 없다</b> — 부칠 곳이 없다. 그때는 그냥 해제한다(핸들이 없다는
      것은 화면에 없다는 뜻이라 메시지 처리 한가운데일 수도 없다). }
  LTab.Visible := False;

  if not HandleAllocated then
  begin
    LTab.Free;

    Exit;
  end;

  { 주의: 미뤄 둔 탭을 <b>다른 누가 먼저 해제할 수 있다</b> — 탭의 소유자가 폼이면, 메시지가 오기 전에 폼이
    닫힐 때 폼이 그 탭을 해제한다. 그 통지를 받아 목록에서 빼지 않으면 같은 탭을 한 번 더 해제한다.
    소유자가 서로 다르면 통지가 저절로 오지 않으므로 직접 청한다. }
  LTab.FreeNotification(Self);
  FPendingFree.Add(LTab);
  PostMessage(Handle, WM_USER + 201, 0, 0);
end;

procedure TPageControl.CreateWnd;
begin
  inherited;

  { 주의: 미뤄 둔 탭 해제는 창에 부친 메시지로 온다. 그 사이에 창이 다시 만들어지면(RecreateWnd) 메시지가 옛 창과
    함께 사라져, 그 탭이 다음 닫기나 컨트롤 소멸 때까지 숨은 채 남는다. 새 창에 다시 부친다. }
  if (FPendingFree <> nil) and (FPendingFree.Count > 0) then
  begin
    PostMessage(Handle, WM_USER + 201, 0, 0);
  end;
end;

procedure TPageControl.WMTabFree(var AMessage: TMessage);
begin
  { 주의: 뒤에서부터 비운다 — 해제 도중에 또 닫히는 일이 있어도 목록이 어긋나지 않는다. }
  while FPendingFree.Count > 0 do
  begin
    var LTab := FPendingFree[FPendingFree.Count - 1];
    FPendingFree.Delete(FPendingFree.Count - 1);

    LTab.Free;
  end;
end;

function TPageControl.CloseReserve: Integer;
begin
  Result := Max(0, Sc(TAB_CLOSE_GAP) + Sc(FTabOptions.FCloseSize) + Sc(TAB_CLOSE_MARGIN) - Sc(FTabOptions.FPadding));
end;

function TPageControl.CloseBtnRectIn(const ATabRect: TRect): TRect;
begin
  var LSize := Sc(FTabOptions.FCloseSize);
  var LCX := ATabRect.Right - Sc(TAB_CLOSE_MARGIN) - LSize div 2;
  var LCY := (ATabRect.Top + ATabRect.Bottom) div 2;
  Result := Rect(LCX - LSize div 2, LCY - LSize div 2,
    LCX + LSize div 2, LCY + LSize div 2);
end;

function TPageControl.ShouldShowCloseButton(ATabIndex: Integer): Boolean;
begin
  { tsCompact 는 닫기 버튼을 두지 않는다 — 폼 에디터형 고정 탭(Code/Design/History). }
  if FTabOptions.FStyle = tsCompact then
    Exit(False);

  { 고정 탭은 닫기 버튼 없음 }
  if (ATabIndex >= 0) and (ATabIndex < FTabs.Count) and FTabs[ATabIndex].Pinned then
    Exit(False);

  case FTabOptions.FCloseStyle of
    tcsNone:
      Result := False;
    tcsAll:
      Result := True;
    tcsActive:
      Result := (ATabIndex = FActiveTabIndex);
    tcsActiveOrHover:
      Result := (ATabIndex = FActiveTabIndex) or (ATabIndex = FHoverTabIndex);
    tcsHover:
      Result := (ATabIndex = FHoverTabIndex);
  else
    Result := True;
  end;
end;

function TPageControl.PageBackgroundColor: TColor;
begin
  { Paint 가 콘텐츠 영역을 지울 때 쓰는 것과 <b>같은 해석</b>이다 — 한쪽만 고치면
    탭과 본문 색이 다시 갈라진다. }
  if not ResolveStyleColor(ResolvedStyle(ssNormal).Bg, PlainColor, Result) then
  begin
    Result := Theme('bg');
  end;
end;

procedure TPageControl.SetActiveTabColor(AValue: TColor);
begin
  if FActiveTabColor <> AValue then
  begin
    FActiveTabColor := AValue;
    Invalidate;
  end;
end;

procedure TPageControl.SetInactiveTabColor(AValue: TColor);
begin
  if FInactiveTabColor <> AValue then
  begin
    FInactiveTabColor := AValue;
    Invalidate;
  end;
end;

{ the user's own change of tab: OnChanging may refuse it }
function TPageControl.NextTabIndex(AGoForward, AWraps: Boolean): Integer;
begin
  Result := NextSelectableTab(FActiveTabIndex, if AGoForward then 1 else -1);
  if (Result = FActiveTabIndex) or (not AWraps and (Result >= 0) and (FActiveTabIndex >= 0) and
    ((Result > FActiveTabIndex) <> AGoForward)) then
    Result := -1;
end;

function TPageControl.ChooseTab(AIndex: Integer): Boolean;
begin
  if AIndex = FActiveTabIndex then
    Exit(True);

  Result := (AIndex >= 0) and (AIndex < FTabs.Count);
  if Result then
    Result := CanChange;
  if Result then
  begin
    ActiveTabIndex := AIndex;
    Change;
  end;
end;

procedure TPageControl.SetActiveTabIndex(AValue: Integer);
var
  I: Integer;
  LRedrawSuspended: Boolean;
begin
  if (AValue < 0) or (AValue >= FTabs.Count) then
    Exit;

  if FActiveTabIndex = AValue then
    Exit;

  { 델파이와 같다: 포커스가 앞 페이지 안에 있었으면 새 페이지의 첫 컨트롤로 간다 }
  var LWindow := WindowControl;
  var LFocusInPage := Assigned(LWindow) and (FActiveTabIndex >= 0) and (FActiveTabIndex < FTabs.Count) and
    FTabs[FActiveTabIndex].HoldsControl(LWindow.FocusedControl);

  FActiveTabIndex := AValue;

  { 탭 전환 중 N개 탭 Visible 토글 + Reparent 콜백을 단일 commit 으로 묶음 —
    WebView2/Monaco 자식이 Visible False→True 시 잠깐 검은 frame 노출 방지. }
  LRedrawSuspended := HandleAllocated;
  if LRedrawSuspended then
    SendMessage(Handle, WM_SETREDRAW, 0, 0);
  try
    { 콜백 먼저 호출 — ActivateEditor(Reparent)를 탭 표시 전에 완료 }
    if Assigned(FOnTabChange) then
      FOnTabChange(Self, FActiveTabIndex);

    for I := 0 to FTabs.Count - 1 do
      FTabs[I].Visible := (I = FActiveTabIndex);

    { 새로 보이게 된 페이지에 알린다 — 표준 TTabSheet.OnShow 와 같은 시점(자식이 이미
      Visible 이라 그 안에서 크기·포커스를 만져도 된다). }
    if (FActiveTabIndex >= 0) and (FActiveTabIndex < FTabs.Count) then
    begin
      var LSheet := FTabs[FActiveTabIndex];
      if Assigned(LSheet.FOnShow) then
      begin
        LSheet.FOnShow(LSheet);
      end;

      { 처리기가 포커스를 이미 옮겼으면 그대로 둔다 }
      if LFocusInPage and ((LWindow.FocusedControl = nil) or (LWindow.FocusedControl = Self)) then
      begin
        LSheet.SelectFirst;
      end;
    end;

    EnsureTabVisible(FActiveTabIndex);

    { 활성 시트와 그 자식(grid 등)을 현재 클라이언트 크기에 맞춰 재정렬 —
      숨김 상태로 생성/리사이즈된 alClient 자식이 표시 시점에 시트를 꽉 채우도록
      보장(우측/하단 검은 여백 방지). }
    if HandleAllocated and (FActiveTabIndex >= 0) and (FActiveTabIndex < FTabs.Count) then
    begin
      Realign;                          // 시트(alClient)를 조정된 클라이언트에 맞춤
      FTabs[FActiveTabIndex].Realign;   // 시트 자식 재정렬
    end;
  finally
    if LRedrawSuspended then
    begin
      SendMessage(Handle, WM_SETREDRAW, 1, 0);
      RedrawWindow(Handle, nil, 0,
        RDW_INVALIDATE or RDW_ALLCHILDREN or RDW_UPDATENOW);
    end
    else
      Invalidate;
  end;
end;

procedure TPageControl.PaintTab(AD2D: TD2DCanvas; AIndex, AScreenLeft, ATabW, ATabBarTop: Integer);
begin
  { 주의: 왼쪽 띠는 탭 줄을 거울상으로 얹으므로(TTabStyleRenderer.BarMatrix) 탭 하나를 제자리에서 다시 뒤집어 −90도 회전으로
    되돌린다 — 글자·아이콘만이 아니라 <b>탭 전체</b>다. 그래야 닫기 단추가 글자 끝(위쪽)에 와서 읽는 순서와
    맞는다. 그 대신 눌리는 자리는 CloseBtnHitRectIn 이 같은 뒤집기로 낸다. }
  var LUnmirror := PushUnmirror(AD2D, AScreenLeft, AScreenLeft + ATabW);
  try
    PaintTabBody(AD2D, AIndex, AScreenLeft, ATabW, ATabBarTop);
  finally
    if LUnmirror then
    begin
      AD2D.PopTransform;
    end;
  end;
end;

procedure TPageControl.PaintTabBody(AD2D: TD2DCanvas; AIndex, AScreenLeft, ATabW, ATabBarTop: Integer);
var
  LText: string;
  LTextColor: TColor;
  LIsActive, LIsHover: Boolean;
  LTabRect: TRect;
  LTextX, LTextY: Integer;
begin
  LIsActive := AIndex = FActiveTabIndex;
  LIsHover := AIndex = FHoverTabIndex;
  LTabRect := Rect(AScreenLeft, ATabBarTop, AScreenLeft + ATabW, ATabBarTop + GetTabRowHeight);

  { OwnerDraw 훅 — ADone := True 로 설정하면 기본 렌더를 건너뛰고 사용자 그림만 적용한다. }
  if Assigned(FOnPaintTab) then
  begin
    var LDone := False;
    FOnPaintTab(Self, AD2D, AIndex, LTabRect, LIsActive, LIsHover, LDone);
    if LDone then
    begin
      Exit;
    end;
  end;

  { 주의: 스타일별 배경은 Vcl.TabStyleRenderer 가 단일 출처다 — TTabSet·TTabControl 이 같은
    모양을 쓸 수 있도록 공통화했다(리뷰 225·233·236·454).
    텍스트·아이콘·닫기 버튼·고정 표시는 이 컨트롤에만 있는 요소라 아래에서 계속 그린다. }
  { 주의: 모양 수치는 96DPI 논리값 그대로 넘기고 배율만 함께 준다 — 올리는 것은 렌더러 몫이다. }
  var LShape := TTabStyleRenderer.DefaultParams(FTabOptions.FStyle, tbpTop, Sc(1.0));
  LShape.CornerRadius := FTabOptions.FCornerRadius;
  LShape.Inset := FTabOptions.FInset;
  LShape.ShoulderWidth := FTabOptions.FShoulderWidth;

  if FTabOptions.FPosition = tpBottom then
  begin
    LShape.Position := tbpBottom;
  end
  else
  begin
    LShape.Position := tbpTop;
  end;

  { hover 전환 — 들어오는 탭은 차오르고 나가는 탭은 빠진다. 활성 탭은 선택 상태라 무관하다.
    주의: 모양(LIsHover)은 즉시 바뀌고 색만 흐른다 — 탭 모양이 반쯤 그려지는 중간 상태는 없다. }
  var LTabOverlay := HotPartStyle('tab', AIndex, LIsActive);

  { 프로퍼티가 지정돼 있으면 시트/테마보다 우선한다(프로퍼티 > 시트 > 테마).
    활성 탭의 기본값은 <b>페이지 배경</b>이다 — 토큰을 그대로 쓰면 앱이 Color 를 바꿨을 때
    탭과 본문이 갈라져 '이어진 느낌' 이 사라진다. }
  if LIsActive and (FTabOptions.FStyle = tsPill) then
  begin
    { 알약은 본문과 이어지지 않는다. 강조색 위에 떠 있고, 색을 정한 때만 그 색이다. }
    LTabOverlay.Bg := if FActiveTabColor <> clNone then FActiveTabColor else FTabs[AIndex].TabColor;
  end
  else
  if LIsActive then
  begin
    { 본문이 탭까지 이어져 보이게: 탭에 정한 색, 없으면 페이지를 채운 컨트롤의 바탕색(차트는 흰색이 아니다) }
    var LSheetColor := FTabs[AIndex].TabColor;

    if LSheetColor = clNone then
    begin
      LSheetColor := FTabs[AIndex].FilledColor;
    end;

    { 주의: 채운 컨트롤이 없으면 시트가 실제로 칠하는 색이다 — 스타일의 탭 색(tab.active)이나 이 컨트롤의
      바탕색을 쓰면, 부모 바탕을 따르는 시트(회색 대화상자) 위에서 탭만 흰 상자로 떠 보인다. }
    if LSheetColor = clNone then
    begin
      LSheetColor := FTabs[AIndex].PaintedBgColor;
    end;

    if FActiveTabColor <> clNone then
    begin
      LTabOverlay.Bg := FActiveTabColor;
    end
    else
    if LSheetColor <> clNone then
    begin
      LTabOverlay.Bg := LSheetColor;
    end
    else
    if LTabOverlay.Bg = clNone then
    begin
      LTabOverlay.Bg := PageBackgroundColor;
    end;
  end
  else
  if (FInactiveTabColor <> clNone) and (PartHoverAlpha(AIndex) <= 0) then
  begin
    { 주의: "지금 hover 인가"가 아니라 세기로 판정한다 — LIsHover 로 보면 마우스가 막 빠져나간
      탭이 곧바로 비활성색으로 덮여 빠지는 전환이 사라진다. }
    LTabOverlay.Bg := FInactiveTabColor;
  end;

  if FTabs[AIndex].Highlighted then
  begin
    LTabOverlay.Bg := Theme('accent');
  end;

  if FTabs[AIndex].Highlighted and (FTabOptions.FStyle in [tsFlat, tsUnderline, tsCard, tsPill]) then
  begin
    { 비활성 탭의 바탕을 옅게 칠하거나 칠하지 않는 모양들 — 강조는 그대로 칠한다 }
    AD2D.FillRoundRect(Rect(LTabRect.Left + Sc(2), LTabRect.Top + Sc(3), LTabRect.Right - Sc(2), LTabRect.Bottom - Sc(3)),
      Sc(4), LTabOverlay.Bg);
  end
  else
  begin
    { 강조한 탭은 닫혀 있어도 채운다 }
    TTabStyleRenderer.PaintBackground(AD2D, LTabRect, FTabOptions.FStyle,
      LIsActive, LIsHover or FTabs[AIndex].Highlighted, LShape, LTabOverlay);
  end;

  { 텍스트 색상 }
  if LIsActive then
  begin
    if FTabOptions.FStyle = tsPill then
      LTextColor := TextColorOn(if LTabOverlay.Bg <> clNone then LTabOverlay.Bg else Theme('accent'))
    else
      ResolveStyleColor(LTabOverlay.Fg, Theme('text'), LTextColor);
  end
  else
  if LIsHover then
  begin
    ResolveStyleColor(LTabOverlay.Fg, Theme('text'), LTextColor);
  end
  else
  begin
    ResolveStyleColor(LTabOverlay.Fg, Theme('text.secondary'), LTextColor);
  end;

  if FTabs[AIndex].Highlighted then
  begin
    LTextColor := if TColorArgb.FromColor(ColorToRGB(LTabOverlay.Bg)).IsDark then clWhite else clBlack;
  end;

  { 탭 텍스트 }
  LText := FTabs[AIndex].Caption;

  { 텍스트 — 시각적 탭 영역 기준 수직 가운데 }
  var LTextW := AD2D.TextWidth(LText);
  var LTextH := AD2D.TextHeight('A');
  var LVisTop := ATabBarTop;
  var LVisBot := ATabBarTop + GetTabRowHeight;
  if FTabOptions.FStyle in [tsRounded, tsLine, tsTrapezoid, tsCompact] then
  begin
    if FTabOptions.FPosition = tpBottom then
      Dec(LVisBot, Sc(4))
    else
      Inc(LVisTop, Sc(4));
  end;
  LTextY := LVisTop + (LVisBot - LVisTop - LTextH) div 2;

  { 주의: <b>가용 텍스트 폭은 <c>GetTabWidth</c> 가 더한 것을 그대로 뺀다.</b> 어림한 상수를
    빼면 여백 2배 + 닫기 크기 + 닫기 여백, 아이콘·변경 점·색 태그를 다 담지 못한다.
    주의: <b>MaxWidth 로 잘린 탭에서 드러난다.</b> 잘리지 않은 탭은 폭이 곧 텍스트 폭이라
    남는 자리가 있어 겹침이 보이지 않지만, 캡션이 길어 MaxWidth 에 걸리면 텍스트가
    <b>닫기 버튼 아래로 파고든다</b>.
    주의: 두 계산이 <b>같은 항을 보게</b> 두는 것이 요점이다 — 어림값은 언젠가 반드시 어긋난다.
    주의: 닫기 버튼이 호버에만 보이더라도 자리는 <b>늘</b> 비운다. 보일 때만 비우면 마우스가
    올라갈 때마다 글자가 움찔한다. }
  var LMaxTextW: Integer;
  if FTabOptions.FStyle = tsCompact then
    LMaxTextW := ATabW - Sc(TAB_COMPACT_PAD)
  else
  begin
    LMaxTextW := ATabW - Sc(FTabOptions.FPadding) * 2;

    if FTabs[AIndex].ColorTag <> clNone then
      LMaxTextW := LMaxTextW - Sc(TAB_COLOR_TAG_W);

    if FTabs[AIndex].Modified then
      LMaxTextW := LMaxTextW - Sc(TAB_MODIFIED_DOT + TAB_MODIFIED_GAP);

    if Assigned(ItemIcon(FImagesLink.Images, FTabs[AIndex].ImageIndex,
      FTabs[AIndex].IconName)) then
      LMaxTextW := LMaxTextW - (Sc(FTabOptions.FIconSize) + Sc(TAB_ICON_GAP)) * 2;

    if FTabOptions.FCloseStyle <> tcsNone then
      LMaxTextW := LMaxTextW - CloseReserve;
  end;
  if LMaxTextW < Sc(20) then
  begin
    LMaxTextW := Sc(20);
  end;

  { 말줄임 처리 }
  if LTextW > LMaxTextW then
  begin
    var LEllW := AD2D.TextWidth('...');
    while (LTextW + LEllW > LMaxTextW) and (Length(LText) > 1) do
    begin
      LText := Copy(LText, 1, Length(LText) - 1);
      LTextW := AD2D.TextWidth(LText);
    end;
    LText := LText + '...';
    LTextW := AD2D.TextWidth(LText);
  end;

  { 주의: <b>캡션은 탭 한가운데, 아이콘은 그 위에 겹쳐 그린다</b>(Images/ImageIndex 우선,
    미지정 시 IconName). 아이콘을 캡션과 한 덩이로 묶어 가운데 놓으면 산술적으로는
    맞는데 눈에는 <b>캡션이 치우쳐</b> 보인다 — 탭에서 읽는 것은 캡션이다.
    주의: 겹쳐도 글자를 가리지 않는다 — GetTabWidth 가 아이콘 자리를 <b>양쪽</b>에 비워 둔다. }
  var LIconSize := Sc(FTabOptions.FIconSize);
  var LCloseSize := Sc(FTabOptions.FCloseSize);
  var LTabIcon := ItemIcon(FImagesLink.Images, FTabs[AIndex].ImageIndex, FTabs[AIndex].IconName);
  var LHasIcon := LTabIcon <> nil;
  var LBlockW := LTextW;

  { 주의: <b>변경 표시 점은 탭의 왼쪽 가장자리에 고정한다</b> — 캡션 블록의 일부가 아니다.
    그래서 폭(<c>LBlockW</c>)에도 넣지 않고, 가운데 정렬도 건드리지 않는다.
    주의: <c>GetTabWidth</c> 는 여전히 점 몫만큼 탭을 넓힌다 — 캡션이 점과 겹칠 자리를
    미리 벌어 두는 것이라 그대로 둔다. }
  var LDotD := Sc(TAB_MODIFIED_DOT);
  var LDotGap := Sc(TAB_MODIFIED_GAP);
  var LShowDot := FTabs[AIndex].Modified;

  { 색 태그가 있으면 그 원 뒤에 선다 — 겹치면 어느 쪽이 무슨 뜻인지 알 수 없게 된다. }
  var LDotLeft := AScreenLeft + Sc(TAB_MODIFIED_LEFT);
  if FTabs[AIndex].ColorTag <> clNone then
  begin
    LDotLeft := LDotLeft + Sc(TAB_COLOR_TAG_W);
  end;

  { 닫기 자리가 있으면 그것을 뺀 나머지의 가운데 — 여백이 양쪽에 같다(GetTabWidth 의 CloseReserve) }
  var LCenterW := ATabW;
  if (FTabOptions.FCloseStyle <> tcsNone) and (FTabOptions.FStyle <> tsCompact) then
    LCenterW := LCenterW - CloseReserve;
  var LBlockX := AScreenLeft + (LCenterW - LBlockW) div 2;

  { 주의: 가운데로 세운 캡션이 점 위로 올라오면 오른쪽으로 민다 — 좁은 탭에서만 걸린다. }
  if LShowDot and (LBlockX < LDotLeft + LDotD + LDotGap) then
  begin
    LBlockX := LDotLeft + LDotD + LDotGap;
  end;

  LTextX := LBlockX;

  if LHasIcon then
  begin
    var LIconY := LVisTop + (LVisBot - LVisTop - LIconSize) div 2;
    var LIconPad := Sc(FTabOptions.FPadding);
    if FTabOptions.FStyle = tsCompact then
    begin
      LIconPad := Sc(TAB_COMPACT_PAD);
    end;

    var LIconX: Integer;
    if FTabOptions.FIconPos = tipLeft then
    begin
      LIconX := AScreenLeft + LIconPad;
    end
    else
    begin
      LIconX := AScreenLeft + ATabW - LIconPad - LIconSize;

      { 닫기 버튼이 그 자리에 앉는다 — 겹치면 둘 다 못 알아본다. }
      if (FTabOptions.FCloseStyle <> tcsNone) and (FTabOptions.FStyle <> tsCompact) then
      begin
        LIconX := LIconX - (LCloseSize + Sc(TAB_CLOSE_MARGIN));
      end;
    end;

    LTabIcon.Draw(AD2D, LIconX, LIconY, LIconSize, LTextColor);
  end;
  if LText <> '' then
    AD2D.DrawText(LText, LTextX, LTextY, LTextColor);

  { 변경 표시 — 저장하지 않은 내용이 있다는 점. <b>탭 왼쪽 가장자리에 고정</b>이다.
    색은 기본이 캡션 색이라, 활성/비활성/호버에서 캡션이 흐려질 때 점도 함께 흐려져
    한 덩어리로 읽힌다. TabOptions.ModifiedColor 로 못 박을 수 있다. }
  if LShowDot then
  begin
    var LDotColor := FTabOptions.FModifiedColor;
    if LDotColor = clNone then
    begin
      LDotColor := LTextColor;
    end;

    var LDotCX := LDotLeft + LDotD div 2;
    var LDotCY := LVisTop + (LVisBot - LVisTop) div 2;
    AD2D.FillCircle(LDotCX, LDotCY, LDotD div 2, LDotColor, 1.0);
  end;

  { 닫기 버튼 / 핀 아이콘 — 자리는 CloseBtnRectIn 하나에서 낸다(맞히기·UIA 와 공유). }
  var LCloseRect := CloseBtnRectIn(Rect(AScreenLeft, LVisTop, AScreenLeft + ATabW, LVisBot));
  var LCloseCX := (LCloseRect.Left + LCloseRect.Right) div 2;
  var LCloseCY := (LCloseRect.Top + LCloseRect.Bottom) div 2;

  if FTabs[AIndex].Pinned then
  begin
    { 고정 탭: 닫기 버튼 자리에 압정을 그린다.
      주의: <b>색을 박지 않는다</b> — 박으면 어떤 테마에서도 그 색이다. 고정은 <b>경고가 아니라 상태</b>이므로 글자색 계열로
        은은히 두고, 강조는 활성·호버일 때 진해지는 것으로 낸다. }
    var LPinAlpha: Single := 0.55;

    if LIsActive or LIsHover then
    begin
      LPinAlpha := 1.0;
    end;

    if FTabs[AIndex].ShowsPin then
      AD2D.DrawPin(LCloseCX, LCloseCY, LTextColor, LPinAlpha, Sc(11));
  end
  else
  if ShouldShowCloseButton(AIndex) then
  begin
    AD2D.DrawCloseButton(LCloseCX, LCloseCY, LCloseSize, Sc(6), AIndex = FHoverCloseIndex, Theme('text.secondary'));
  end;

  { 활성 탭 액센트 표시 — 모양은 Vcl.TabStyleRenderer 가 단일 출처다.
    주의: 여기서 스타일별로 따로 그리지 않는다 — 그러면 tpBottom 의 상하 반전 같은 규칙이
      스타일마다 어긋난다. }
  if LIsActive and FShowActiveAccent then
  begin
    var LAccentRect := Rect(AScreenLeft, ATabBarTop,
      AScreenLeft + ATabW, ATabBarTop + GetTabRowHeight);

    { 위치는 배경 렌더에 쓴 LShape 를 그대로 쓴다 — 배경과 액센트가 갈라질 수 없다. }
    TTabStyleRenderer.PaintAccent(AD2D, LAccentRect, FTabOptions.FStyle,
      LShape, Theme('accent'), Sc(FTabOptions.FPadding));
  end;

  { 색상 태그 원 — 왼쪽 12px, 시각적 가운데 }
  if FTabs[AIndex].ColorTag <> clNone then
    AD2D.FillCircle(AScreenLeft + Sc(12 + 3),
      LVisTop + (LVisBot - LVisTop) div 2, Sc(3), FTabs[AIndex].ColorTag);

  { 키보드 커서 — 마우스 호버("가리키는 중")와 뜻이 다르다. 여기는 "←→ 가 여기서
    출발한다" 이므로 컨트롤이 Focused 일 때만, 활성 탭에만 그린다.
    주의: <b>기본은 <u>안 그린다</u></b>(<c>ShowFocusRect</c> 기본 False).
      활성 탭은 이미 색·굵기로 또렷하게 구분되는데 그 위에 점선까지 얹으면
      <b>탭을 한 번 누른 뒤로 계속 남아</b> 지저분해 보인다. 키보드로만 쓰는 자리에서는
      켤 수 있게 프로퍼티로 남겨 두었다. }
  if LIsActive and Focused and Enabled and FShowFocusRect then
  begin
    var LFocusPad := Sc(3);
    AD2D.DrawFocusRect(Rect(AScreenLeft + LFocusPad, LVisTop + LFocusPad,
      AScreenLeft + ATabW - LFocusPad, LVisBot - LFocusPad), LTextColor, 0.55);
  end;
end;

function TPageControl.GetTabAlignment: TTabAlignment;
begin
  Result := FTabOptions.FAlignment;
end;

procedure TPageControl.SetMultiLine(AValue: Boolean);
begin
  if FMultiLine = AValue then
  begin
    Exit;
  end;

  FMultiLine := AValue;
  { 멀티라인에서는 넘길 것이 없다 — 남아 있던 스크롤 위치를 그대로 두면 단일 행으로
    되돌렸을 때 엉뚱한 데서 시작한다. }
  FScrollOffset := 0;

  { 탭 바 높이가 달라지므로 자식 페이지 영역을 다시 잡아야 한다. }
  Realign;
  Invalidate;
end;

function TPageControl.GetTabRowHeight: Integer;
begin
  { 주의: <c>FBarHeight</c> 는 96DPI 논리값이다 — 화면 좌표에 쓰는 자리는 전부 이 함수를 거친다.
    필드를 그대로 쓰면 125% 에서 글자만 커지고 탭 줄은 30px 에 머문다. }
  Result := Sc(FTabOptions.FBarHeight);
end;

function TPageControl.GetTabBarHeightSetting: Integer;
begin
  Result := FTabOptions.FBarHeight;
end;

procedure TPageControl.RebuildRowLayout;
begin
  SetLength(FRowOfTab, FTabs.Count);
  SetLength(FRowLeftOfTab, FTabs.Count);
  FRowCount := 1;

  if FTabs.Count = 0 then
  begin
    Exit;
  end;

  var LAreaW := GetTabsAreaWidth;

  if not FMultiLine then
  begin
    { 단일 행 — 누적 폭이 곧 x 다. 호출부가 모드를 따지지 않게 여기서도 채운다. }
    var LX := 0;
    for var I := 0 to FTabs.Count - 1 do
    begin
      FRowOfTab[I] := 0;
      FRowLeftOfTab[I] := LX;
      Inc(LX, GetTabWidth(I));
    end;

    Exit;
  end;

  var LRow := 0;
  var LX := 0;
  for var I := 0 to FTabs.Count - 1 do
  begin
    var LW := GetTabWidth(I);

    { 주의: 폭 0(감춘 탭)은 줄을 바꾸지 않는다 — 바꾸면 안 보이는 탭 때문에 빈 행이 생긴다. }
    if (LW > 0) and (LX > 0) and (LX + LW > LAreaW) then
    begin
      Inc(LRow);
      LX := 0;
    end;

    FRowOfTab[I] := LRow;
    FRowLeftOfTab[I] := LX;
    Inc(LX, LW);
  end;

  FRowCount := LRow + 1;
end;

function TPageControl.GetTabRowCount: Integer;
begin
  RebuildRowLayout;
  Result := FRowCount;
end;

function TPageControl.TabScreenRect(AIndex: Integer): TRect;
begin
  Result := TRect.Empty;
  if (AIndex < 0) or (AIndex >= FTabs.Count) then
  begin
    Exit;
  end;

  var LLeft := GetTabScreenLeft(AIndex);
  var LTop := GetTabScreenTop(AIndex);
  Result := TabBarRectToClient(Rect(LLeft, LTop, LLeft + GetTabWidth(AIndex), LTop + GetTabRowHeight));
end;

function TPageControl.StandsFor: TCommonControlKind;
begin
  Result := cckTab;
end;

procedure TPageControl.DefaultHandler(var AMessage);
begin
  if not HandleTabMessage(Self, TMessage(AMessage)) then
    inherited DefaultHandler(AMessage);
end;

function TPageControl.TabAtPos(AX, AY: Integer): Integer;
begin
  { HitTestTab 은 한 줄일 때 x 만 본다 — 띠 밖(페이지 안)의 점이 그 위의 탭이 된다 }
  if not InTabBarBand(AX, AY) then
  begin
    Exit(-1);
  end;

  var LBar := ClientToTabBar(TPoint.Create(AX, AY));
  Result := HitTestTab(LBar.X, LBar.Y);
end;

function TPageControl.TabRect(AIndex: Integer): TRect;
begin
  Result := TabScreenRect(AIndex);
end;

function TPageControl.GetTabBarHeight: Integer;
begin
  Result := GetTabRowHeight;
  if FMultiLine then
  begin
    RebuildRowLayout;
    Result := Result * FRowCount;
  end;
end;

function TPageControl.GetTabCloseStyle: TTabCloseStyle;
begin
  Result := FTabOptions.FCloseStyle;
end;

function TPageControl.GetTabMarginStart: Integer;
begin
  Result := FTabOptions.FMarginStart;
end;

function TPageControl.GetTabMaxWidth: Integer;
begin
  Result := FTabOptions.FMaxWidth;
end;

function TPageControl.GetTabMinWidth: Integer;
begin
  Result := FTabOptions.FMinWidth;
end;

function TPageControl.GetTabPadding: Integer;
begin
  Result := FTabOptions.FPadding;
end;

function TPageControl.GetTabPosition: TTabPosition;
begin
  Result := FTabOptions.FPosition;
end;

function TPageControl.GetTabStyle: TTabStyle;
begin
  Result := FTabOptions.FStyle;
end;

procedure TPageControl.SetTabAlignment(AValue: TTabAlignment);
begin
  FTabOptions.FAlignment := AValue;
end;

procedure TPageControl.SetTabBarHeight(AValue: Integer);
begin
  FTabOptions.SetBarHeight(AValue);
end;

function TPageControl.EffectiveTabHeight: Integer;
begin
  Result := 0;
end;

procedure TPageControl.SetTabHeight(AValue: Integer);
begin
  if IsAlsoSetByFormFile(Self, 'TabBarHeight') or IsAlsoSetByFormFile(Self, 'TabOptions.BarHeight') then
  begin
    Exit;
  end;

  TabBarHeight := if AValue > 0 then AValue else TAB_BAR_H;
end;

function TPageControl.GetFixedTabWidth: Integer;
begin
  Result := if TabMinWidth = TabMaxWidth then TabMinWidth else 0;
end;

procedure TPageControl.SetFixedTabWidth(AValue: Integer);
begin
  if not (IsAlsoSetByFormFile(Self, 'TabMinWidth') or IsAlsoSetByFormFile(Self, 'TabOptions.MinWidth')) then
  begin
    TabMinWidth := Max(0, AValue);
  end;

  if not (IsAlsoSetByFormFile(Self, 'TabMaxWidth') or IsAlsoSetByFormFile(Self, 'TabOptions.MaxWidth')) then
  begin
    TabMaxWidth := Max(0, AValue);
  end;
end;

procedure TPageControl.SetTabBarText(const AValue: string);
begin
  if FTabBarText <> AValue then
  begin
    FTabBarText := AValue;
    Invalidate;
  end;
end;

procedure TPageControl.SetTabCloseStyle(AValue: TTabCloseStyle);
begin
  FTabOptions.FCloseStyle := AValue;
end;

procedure TPageControl.SetTabMarginStart(AValue: Integer);
begin
  FTabOptions.MarginStart := AValue;
end;

procedure TPageControl.SetTabMaxWidth(AValue: Integer);
begin
  FTabOptions.MaxWidth := AValue;
end;

procedure TPageControl.SetTabMinWidth(AValue: Integer);
begin
  FTabOptions.MinWidth := AValue;
end;

procedure TPageControl.SetTabPadding(AValue: Integer);
begin
  FTabOptions.Padding := AValue;
end;

procedure TPageControl.SetTabPosition(AValue: TTabPosition);
begin
  FTabOptions.SetPosition(AValue);
end;

procedure TPageControl.SetTabStyle(AValue: TTabStyle);
begin
  FTabOptions.SetStyle(AValue);
end;

function TPageControl.NavButtonsActive: Boolean;
begin
  { 주의: tsbNever 면 자리도 잡지 않는다. 그리기(PaintTabBar)만 이 모드를 보고
    <b>영역 계산이 보지 않으면</b>, 버튼을 안 그리면서 폭은 그대로 뺏는다. 클릭 판정도 같은 함수를 쓰므로
    여기서 한 번에 맞춘다(안 그러면 아무것도 없는 자리가 클릭을 먹는다). }
  { 주의: 멀티라인이면 넘길 것이 없으므로 스크롤 버튼은 <b>존재하지 않는다</b> —
    그리기·폭 확보·클릭 판정이 모두 이 함수를 지나므로 여기 한 곳에서 끊는다.
    ScrollButtonMode 를 tsbAlways 로 두어도 멀티라인이 이긴다. }
  Result := FShowNavButtons and (FTabOptions.FStyle <> tsCompact)
    and (FScrollButtonMode <> tsbNever) and not FMultiLine;
end;

function TPageControl.GetTabScreenLeft(AIndex: Integer): Integer;
var
  I: Integer;
begin
  if FMultiLine then
  begin
    { 멀티라인은 접어서 다 보이므로 스크롤도 우측 몰아넣기도 없다 — 행 안에서의 x 뿐이다. }
    RebuildRowLayout;
    Result := GetTabsAreaLeft;
    if (AIndex >= 0) and (AIndex < Length(FRowLeftOfTab)) then
    begin
      Inc(Result, FRowLeftOfTab[AIndex]);
    end;

    Exit;
  end;

  Result := GetTabsAreaLeft;
  if FTabOptions.FAlignment = taTabRight then
  begin
    var LTotalW := GetTotalTabsWidth;
    var LAreaW := GetTabsAreaRight - GetTabsAreaLeft;
    if LTotalW < LAreaW then
      Inc(Result, LAreaW - LTotalW);
  end;
  for I := 0 to AIndex - 1 do
    Result := Result + GetTabWidth(I);
  Result := Result - FScrollOffset;
end;

function TPageControl.GetTabScreenTop(AIndex: Integer): Integer;
begin
  { 탭 바의 시작 y — 아래쪽 탭이면 바 전체 높이만큼 올라간 자리다. }
  if FTabOptions.FPosition = tpBottom then
  begin
    Result := Height - GetTabBarHeight;
  end
  else
  begin
    Result := 0;
  end;

  if not FMultiLine then
  begin
    Exit;
  end;

  RebuildRowLayout;
  if (AIndex >= 0) and (AIndex < Length(FRowOfTab)) then
  begin
    Inc(Result, FRowOfTab[AIndex] * GetTabRowHeight);
  end;
end;

function TPageControl.GetTabWidth(AIndex: Integer): Integer;
var
  LText: string;
begin
  { 주의: 감춘 탭은 폭이 0 이다 — 위치 누적(GetTabScreenLeft)·히트테스트가 모두 이 값을
    쓰므로 여기 한 곳만 막으면 자리도 안 차지하고 클릭도 받지 않는다. }
  if not FTabs[AIndex].TabVisible then
  begin
    Exit(0);
  end;

  ValidateTabWidthCache;
  if FTabs[AIndex].FCachedWidth > 0 then
    Exit(FTabs[AIndex].FCachedWidth);

  LText := FTabs[AIndex].Caption;

  { tsCompact 는 좁은 좌우 여백을 쓰고, 닫기 버튼·MinWidth 를 무시해 텍스트에 딱 맞는
    좁은 탭을 만든다(폼 에디터 하단 탭처럼). 그 외 스타일은 기존 계산 그대로. }
  var LCompact := FTabOptions.FStyle = tsCompact;
  if LCompact then
    Result := MeasureTextWidth(LText) + Sc(TAB_COMPACT_PAD) * 2
  else
    Result := MeasureTextWidth(LText) + Sc(FTabOptions.FPadding) * 2;

  { 색상 태그 원 영역 }
  if FTabs[AIndex].ColorTag <> clNone then
    Result := Result + Sc(TAB_COLOR_TAG_W);

  { 변경 표시 점 — 캡션 뒤에 붙으므로 폭을 늘려야 텍스트가 밀려 말줄임되지 않는다.
    주의: SetModified 가 FCachedWidth 를 버리는 것이 이 때문이다. }
  if FTabs[AIndex].Modified then
    Result := Result + Sc(TAB_MODIFIED_DOT + TAB_MODIFIED_GAP);

  { 주의: <b>아이콘 자리는 <u>양쪽</u>에 비운다</b> — 아이콘은 한쪽에만 그리는데도 그렇다.
    캡션은 탭 한가운데 서므로(PaintTab), 한쪽만 비우면 가운데가 아이콘 쪽으로 밀려
    <b>글자가 아이콘을 침범한다</b>. 양쪽을 같이 비워야 가운데가 실제 가운데가 된다.
    주의: PaintTab 의 가용 폭 계산도 <b>같은 항</b>을 뺀다 — 어긋나면 말줄임이 빗나간다. }
  if Assigned(ItemIcon(FImagesLink.Images, FTabs[AIndex].ImageIndex, FTabs[AIndex].IconName)) then
    Result := Result + (Sc(FTabOptions.FIconSize) + Sc(TAB_ICON_GAP)) * 2;

  { 닫기 자리는 오른쪽 여백을 대신한다(TAB_CLOSE_GAP) }
  if (FTabOptions.FCloseStyle <> tcsNone) and not LCompact then
    Result := Result + CloseReserve;

  if (Result < Sc(FTabOptions.FMinWidth)) and not LCompact then
    Result := Sc(FTabOptions.FMinWidth);
  if (Sc(FTabOptions.FMaxWidth) > 0) and (Result > Sc(FTabOptions.FMaxWidth)) then
    Result := Sc(FTabOptions.FMaxWidth);

  FTabs[AIndex].FCachedWidth := Result;
end;

procedure TPageControl.ChangeScale(M, D: Integer; isDpiChange: Boolean);
begin
  inherited;

  { 주의: 폭 캐시는 옛 배율로 잰 값이다. 버리지 않으면 글꼴만 커지고 탭은 그대로라
    캡션이 잘린다(모니터 이동에서 실제로 그렇게 된다). }
  InvalidateTabMetrics;

  { 주의: 탭 줄 높이가 배율을 따르므로 페이지 영역도 다시 잡는다. VCL 은 inherited 안의
    EnableAlign 에서 정렬하는데, 앱 줌(ZoomFactor)은 조상이 그 <b>뒤에</b> 누적하므로
    그때의 정렬은 옛 탭 높이로 끝난다. }
  if not (csLoading in ComponentState) then
  begin
    Realign;
  end;

  Invalidate;
end;

function TPageControl.NextSelectableTab(AFrom: Integer; ADelta: Integer): Integer;
begin
  Result := -1;
  if FTabs.Count = 0 then
  begin
    Exit;
  end;

  var LIdx := AFrom;
  if LIdx < 0 then
  begin
    LIdx := -ADelta;
  end;

  for var I := 1 to FTabs.Count do
  begin
    LIdx := (LIdx + ADelta + FTabs.Count) mod FTabs.Count;
    if FTabs[LIdx].TabVisible and FTabs[LIdx].Enabled then
    begin
      Exit(LIdx);
    end;
  end;
end;

procedure TPageControl.SelectNextPage(AGoForward: Boolean);
begin
  if AGoForward then
  begin
    for var I := FActiveTabIndex + 1 to FTabs.Count - 1 do
    begin
      if FTabs[I].TabVisible then
      begin
        ChooseTab(I);

        Exit;
      end;
    end;
  end
  else
  begin
    for var I := FActiveTabIndex - 1 downto 0 do
    begin
      if FTabs[I].TabVisible then
      begin
        ChooseTab(I);

        Exit;
      end;
    end;
  end;
end;

procedure TPageControl.ActivateNearestVisibleTab(AFrom: Integer);
begin
  { 오른쪽부터 찾고 없으면 왼쪽 — 탭을 닫을 때 눈이 따라가는 방향과 같다. }
  for var I := AFrom + 1 to FTabs.Count - 1 do
  begin
    if FTabs[I].TabVisible then
    begin
      ActiveTabIndex := I;

      Exit;
    end;
  end;

  for var I := AFrom - 1 downto 0 do
  begin
    if FTabs[I].TabVisible then
    begin
      ActiveTabIndex := I;

      Exit;
    end;
  end;
end;

procedure TPageControl.ValidateTabWidthCache;
begin
  if (FTabWidthPPI = CurrentPPI) and (FTabWidthFontSize = Font.Size) and
    (FTabWidthFontStyle = Font.Style) and (FTabWidthFontName = Font.Name) then
  begin
    Exit;
  end;

  for var I := 0 to FTabs.Count - 1 do
  begin
    FTabs[I].FCachedWidth := 0;
  end;

  FTabWidthPPI := CurrentPPI;
  FTabWidthFontSize := Font.Size;
  FTabWidthFontStyle := Font.Style;
  FTabWidthFontName := Font.Name;
end;

procedure TPageControl.InvalidateTabMetrics;
begin
  // 아이콘·닫기 버튼 등 폭에 영향을 주는 옵션 변경 시: 모든 탭 폭 캐시를 비우고 재정렬·재그림.
  for var I := 0 to FTabs.Count - 1 do
    FTabs[I].FCachedWidth := 0;

  Realign;
  EnsureTabVisible(FActiveTabIndex);
  Invalidate;
end;

procedure TPageControl.ShowTabPreview(ATabIndex: Integer);
begin
  if not FTabOptions.FShowPreview then
    Exit;

  if (ATabIndex < 0) or (ATabIndex >= FTabs.Count) then
    Exit;

  // 액티브 탭은 이미 내용이 보이므로 미리보기 제외.
  if ATabIndex = FActiveTabIndex then
    Exit;

  // 이미지 제공 이벤트가 없으면 표시할 내용이 없으므로 미리보기 안 함.
  if not Assigned(FOnTabPreview) then
    Exit;

  // 소비자가 탭 내용을 그릴 비트맵(크기·비율은 소비자가 결정).
  var LImage := TBitmap.Create;
  try
    LImage.PixelFormat := pf32bit;
    var LShow := True;
    FOnTabPreview(Self, ATabIndex, LImage, LShow);

    if not LShow then
    begin
      HideTabPreview;
      Exit;
    end;

    if (LImage.Width <= 0) or (LImage.Height <= 0) then
      Exit;

    if FPreviewWindow = nil then
      FPreviewWindow := TTabPreviewWindow.CreatePreview;

    // 위치 — 탭 바로 아래.
    var LTabLeft := GetTabScreenLeft(ATabIndex);
    { 미리보기는 <b>그 탭이 있는 행</b> 바로 아래에 띄운다 — 바 상단 기준으로 두면
      멀티라인 둘째 행 탭에서 창이 탭을 덮는다. }
    var LPt := ClientToScreen(Point(LTabLeft,
      GetTabScreenTop(ATabIndex) + GetTabRowHeight + Sc(2)));
    var LAnchorRight := False;

    { 세로 띠는 탭의 내용 쪽 옆에 띄운다 — 오른쪽 띠는 창의 <b>오른쪽 끝</b>을 탭 왼쪽에 맞춘다. }
    if IsVerticalTabBar then
    begin
      var LCell := TabScreenRect(ATabIndex);
      if FTabOptions.FPosition = tpLeft then
      begin
        LPt := ClientToScreen(Point(LCell.Right + Sc(2), LCell.Top));
      end
      else
      begin
        LPt := ClientToScreen(Point(LCell.Left - Sc(2), LCell.Top));
        LAnchorRight := True;
      end;
    end;

    TTabPreviewWindow(FPreviewWindow).ShowImage(LPt.X, LPt.Y, LImage, LAnchorRight);
    FPreviewTabIndex := ATabIndex;
  finally
    LImage.Free;   // 창이 Assign 으로 사본 보관 → 원본은 즉시 해제
  end;
end;

procedure TPageControl.HideTabPreview;
begin
  if HandleAllocated then
    KillTimer(Handle, PREVIEW_TIMER_ID);
  FPreviewTabIndex := -1;
  if FPreviewWindow <> nil then
    TTabPreviewWindow(FPreviewWindow).HidePreview;
end;

{ 주의: <b>원본을 그대로 들고 있는다</b> — 줄이는 것은 고스트가 그릴 때 D2D 가 한다
  (RenderDragGhost). 여기서 미리 축소본을 구우면 굽는 자리가 둘이 되고
  고스트의 표면 크기와 이 비트맵의 크기가 어긋날 여지가 생긴다. }
procedure TPageControl.BuildDetachPreview(ATabIndex: Integer);
begin
  // detach 고스트에 쓸 탭 내용 미리보기(OnTabPreview) 이미지를 받아 둔다.
  FreeAndNil(FDetachBitmap);
  if (ATabIndex < 0) or (ATabIndex >= FTabs.Count) or not Assigned(FOnTabPreview) then
  begin
    Exit;
  end;

  var LImg := TBitmap.Create;
  var LKeep := False;
  try
    LImg.PixelFormat := pf32bit;
    var LShow := True;
    FOnTabPreview(Self, ATabIndex, LImg, LShow);
    LKeep := LShow and (LImg.Width > 0) and (LImg.Height > 0);
  finally
    if LKeep then
    begin
      FDetachBitmap := LImg;
    end
    else
    begin
      LImg.Free;
    end;
  end;
end;

{ ---- Icon button drawing ---- }

{ ---- Hit testing ---- }

function TPageControl.ButtonHitRadius: Integer;
begin
  { hit.min(40)까지 넓히고 싶지만 네비 버튼의 중심 간격이 BTN_DIAM + BTN_GAP 이라 그 이상
    넓히면 옆 버튼과 판정이 겹쳐 서로의 클릭을 훔친다. 겹치지 않는 최대치로 클램프하고,
    세로는 탭바 높이를 넘지 않게 한 번 더 클램프한다(넘치면 탭바 밖까지 판정이 번진다).
    주의: 세 값 모두 96DPI 논리값을 Sc() 로 올려 화면 px 로 비교한다 — hit.min 은 HitMin 이
    아니라 ThemeMetric 을 Sc() 로 올린다(HitMin 은 앱 줌을 모른다). }
  Result := System.Math.Min(Sc(ThemeMetric('hit.min', 40)), Sc(BTN_DIAM) + Sc(BTN_GAP)) div 2;
  Result := System.Math.Min(Result, GetTabRowHeight div 2);
end;

function TPageControl.AddButtonHitRect: TRect;
begin
  { [+] 버튼의 클릭 판정 사각형(탭바 로컬 좌표). 시각 반경(BTN_DIAM div 2)은 그대로 두고
    판정 반경만 ButtonHitRadius 로 넓힌다. 중심 계산은 MouseDown(클릭)·MouseMove(호버) 가
    각자 복제하던 것을 여기 하나로 모은 것이다. }
  var LAddScrolled := GetTabsAreaLeft + GetTotalTabsWidth - FScrollOffset + Sc(4);
  var LAddFixed := GetTabsAreaRight + Sc(2);
  var LAddX := System.Math.Min(LAddScrolled, LAddFixed);

  var LCX := LAddX + Sc(BTN_DIAM) div 2;
  var LCY := GetTabRowHeight div 2;
  var LR := ButtonHitRadius;

  Result := Rect(LCX - LR, LCY - LR, LCX + LR, LCY + LR);
end;

function TPageControl.HitTestScrollLeft(AX, AY: Integer): Boolean;
var
  LNavX, LBtnCY, LR, LBase: Integer;
begin
  LBase := ToolbarOrigin;

  { ‹ 를 그리지 않았으면 그 자리는 › 의 것이다(HitTestScrollRight). }
  if (FScrollButtonMode = tsbAuto) and not CanScrollLeft then
  begin
    Exit(False);
  end;

  LNavX := LBase + Sc(BTN_GAP) + Sc(BTN_DIAM) div 2;

  // › 를 그리지 않으면 ‹ 는 오른쪽 자리에 그려진다(PaintTabBar) — 판정도 그 자리를 본다.
  if (FScrollButtonMode = tsbAuto) and not CanScrollRight then
  begin
    Inc(LNavX, Sc(BTN_DIAM) + Sc(BTN_GAP));
  end;

  LBtnCY := GetTabRowHeight div 2;
  LR := ButtonHitRadius;
  Result := (AX >= LNavX - LR) and (AX <= LNavX + LR) and
            (AY >= LBtnCY - LR) and (AY <= LBtnCY + LR);
end;

function TPageControl.HitTestScrollRight(AX, AY: Integer): Boolean;
var
  LNavX, LBtnCY, LR, LBase: Integer;
begin
  LBase := ToolbarOrigin;

  LNavX := LBase + Sc(BTN_GAP) + Sc(BTN_DIAM) + Sc(BTN_GAP) + Sc(BTN_DIAM) div 2;

  { 주의: <b>그리는 자리와 같아야 한다</b> — 다르면 보이는 › 가 눌리지 않는다.
    tsbAuto 는 왼쪽으로 넘길 것이 없으면 ‹ 를 그리지 않고 › 를 <b>그 자리로 당겨</b> 그린다(PaintTabBar).
    판정이 늘 두 번째 자리를 보면 보이는 › 가 빈자리가 된다. }
  if (FScrollButtonMode = tsbAuto) and not CanScrollLeft then
  begin
    Dec(LNavX, Sc(BTN_DIAM) + Sc(BTN_GAP));
  end;

  LBtnCY := GetTabRowHeight div 2;
  LR := ButtonHitRadius;
  Result := (AX >= LNavX - LR) and (AX <= LNavX + LR) and
            (AY >= LBtnCY - LR) and (AY <= LBtnCY + LR);
end;

function TPageControl.HitTestTab(AX, AY: Integer): Integer;
var
  LAbsX: Integer;
  LLeft, I, LW: Integer;
  LAreaLeft, LAreaRight: Integer;
begin
  Result := -1;
  LAreaLeft := GetTabsAreaLeft;
  LAreaRight := GetTabsAreaRight;

  if (AX < LAreaLeft) or (AX >= LAreaRight) then
    Exit;

  { 주의: 멀티라인은 x 만으로 판별할 수 없다 — 같은 x 에 행 수만큼 탭이 겹쳐 있다.
    y 를 안 보면 어느 행을 눌러도 <b>첫 행의 탭</b>이 선택된다. }
  if FMultiLine then
  begin
    RebuildRowLayout;

    var LBarTop := 0;
    if FTabOptions.FPosition = tpBottom then
    begin
      LBarTop := Height - GetTabBarHeight;
    end;

    var LRowH := GetTabRowHeight;
    if LRowH <= 0 then
    begin
      Exit;
    end;

    var LRow := (AY - LBarTop) div LRowH;
    if (AY < LBarTop) or (LRow < 0) or (LRow >= FRowCount) then
    begin
      Exit;
    end;

    for I := 0 to FTabs.Count - 1 do
    begin
      LW := GetTabWidth(I);
      if (LW > 0) and (FRowOfTab[I] = LRow) then
      begin
        var LX := LAreaLeft + FRowLeftOfTab[I];
        if (AX >= LX) and (AX < LX + LW) then
        begin
          Exit(I);
        end;
      end;
    end;

    Exit;
  end;

  LAbsX := (AX - LAreaLeft) + FScrollOffset;

  LLeft := 0;
  if FTabOptions.FAlignment = taTabRight then
  begin
    var LTotalW := GetTotalTabsWidth;
    var LAreaW := LAreaRight - LAreaLeft;
    if LTotalW < LAreaW then
      LLeft := LAreaW - LTotalW;
  end;
  for I := 0 to FTabs.Count - 1 do
  begin
    LW := GetTabWidth(I);
    if (LAbsX >= LLeft) and (LAbsX < LLeft + LW) then
      Exit(I);
    LLeft := LLeft + LW;
  end;
end;

function TPageControl.HitTestClose(AX, AY: Integer): Integer;
var
  LAbsTabLeft: Integer;
  LTabW: Integer;
  LCloseScreenX, LCloseY: Integer;
  LScreenTabLeft: Integer;
  LAreaLeft, LAreaRight: Integer;
  I: Integer;
begin
  Result := -1;
  LAreaLeft := GetTabsAreaLeft;
  LAreaRight := GetTabsAreaRight;

  LAbsTabLeft := 0;
  if FTabOptions.FAlignment = taTabRight then
  begin
    var LTotalW := GetTotalTabsWidth;
    var LAreaW := LAreaRight - LAreaLeft;
    if LTotalW < LAreaW then
      LAbsTabLeft := LAreaW - LTotalW;
  end;
  for I := 0 to FTabs.Count - 1 do
  begin
    LTabW := GetTabWidth(I);
    LScreenTabLeft := LAreaLeft + LAbsTabLeft - FScrollOffset;

    var LCloseSize := Sc(FTabOptions.FCloseSize);

    { 주의: 멀티라인이면 탭의 실제 자리를 물어야 한다 — 누적 x 와 바 상단으로 계산하면
      둘째 행부터 닫기 버튼 판정이 첫 행 자리에 남아, 보이는 곳과 눌리는 곳이 갈린다. }
    if FMultiLine then
    begin
      LScreenTabLeft := GetTabScreenLeft(I);
    end;

    var LBtn := CloseBtnHitRectIn(Rect(LScreenTabLeft, GetTabScreenTop(I),
      LScreenTabLeft + LTabW, GetTabScreenTop(I) + GetTabRowHeight));
    LCloseScreenX := LBtn.Left;
    LCloseY := LBtn.Top;

    if ShouldShowCloseButton(I) and
       (AX >= LCloseScreenX) and (AX <= LCloseScreenX + LCloseSize) and
       (AY >= LCloseY) and (AY <= LCloseY + LCloseSize) and
       (LCloseScreenX >= LAreaLeft) and (LCloseScreenX + LCloseSize <= LAreaRight) then
      Exit(I);

    LAbsTabLeft := LAbsTabLeft + LTabW;
  end;
end;

procedure TPageControl.HitTestToolbar(AX, AY: Integer;
  out AItemIndex: Integer; out AZone: TToolbarHitZone);
var
  LX, I, LW: Integer;
  LItem: TToolbarItem;
  LBtnCY, LR: Integer;
begin
  AItemIndex := -1;
  AZone := thzNone;

  LBtnCY := GetTabRowHeight div 2;
  LR := GetTabRowHeight div 2;

  if (AY < LBtnCY - LR) or (AY > LBtnCY + LR) then
    Exit;

  LX := ToolbarItemsLeft;

  for I := 0 to FToolbarItems.Count - 1 do
  begin
    LItem := FToolbarItems[I];
    if not LItem.Visible then
      Continue;

    LW := GetToolbarItemWidth(LItem);

    if (AX >= LX) and (AX < LX + LW) then
    begin
      AItemIndex := I;

      if LItem.Kind = tikSplitButton then
      begin
        if AX < LX + Sc(BTN_DIAM) then
          AZone := thzMain
        else
          AZone := thzDropdown;
      end
      else
        AZone := thzMain;

      Exit;
    end;

    LX := LX + LW + Sc(BTN_GAP);
  end;
end;

{ ---- Mouse ---- }

procedure TPageControl.MouseDown(AButton: TMouseButton; AShift: TShiftState;
  AX, AY: Integer);
var
  LTabBarTop: Integer;
  LCloseIdx, LTabIdx: Integer;
  LItemIdx: Integer;
  LZone: TToolbarHitZone;
  LItem: TToolbarItem;
  LPt: TPoint;
  LLocalX, LLocalY: Integer;
begin
  { 주의: 디자인타임 — 탭을 고르기만 한다. 닫기 단추·도구 모음은 누르지 않는다: 닫기는 디자이너 모르게 컴포넌트를
    지운다(DFM 과 어긋남). 페이지 추가·삭제는 우클릭 명령(디자인 패키지)으로. }
  if csDesigning in ComponentState then
  begin
    var LDesignIdx := TabAtPos(AX, AY);
    if (AButton = mbLeft) and (LDesignIdx >= 0) and (LDesignIdx <> FActiveTabIndex) then
    begin
      SetActiveTabIndex(LDesignIdx);
      var LForm := GetParentForm(Self);
      if Assigned(LForm) and Assigned(LForm.Designer) then
      begin
        LForm.Designer.Modified;
      end;
    end;

    Exit;
  end;

  { tsNone: 탭바 없음 — 탭바 히트테스트 건너뜀 }
  if FTabOptions.FStyle = tsNone then
  begin
    inherited;
    Exit;
  end;

  { 판정도 그리기와 같은 스크롤 위치를 보게 먼저 맞춘다(PaintTabBarArea 와 같은 호출). }
  if SyncActiveTabScroll then
  begin
    Invalidate;
  end;

  { 탭바 영역 판정 }
  if FTabOptions.FPosition = tpBottom then
    LTabBarTop := Height - GetTabRowHeight
  else
    LTabBarTop := 0;

  { 주의: 판정은 탭 줄 좌표로 한다 — 세로 띠도 그리기와 같은 좌표라 보이는 곳과 눌리는 곳이 갈리지 않는다.
    위·아래 탭 줄은 이 좌표가 클라이언트 좌표 그대로다. }
  var LBar := ClientToTabBar(Point(AX, AY));

  if (LBar.Y < LTabBarTop) or (LBar.Y >= LTabBarTop + GetTabRowHeight) then
  begin
    inherited;
    Exit;
  end;

  { 탭바 로컬 좌표 }
  LLocalX := LBar.X;
  LLocalY := LBar.Y - LTabBarTop;

  { [platform] 가운데 단추: 그 탭을 닫는다(브라우저·VS·델파이처럼). 닫기 단추와 같은 길(CloseTab) — 고정 탭·
    OnBeforeTabClose 판정을 그대로 거친다. 닫기 단추가 없는 탭은 닫지 않는다. }
  if AButton = mbMiddle then
  begin
    LTabIdx := HitTestTab(LLocalX, LLocalY);
    if (LTabIdx >= 0) and ShouldShowCloseButton(LTabIdx) then
    begin
      CloseTab(LTabIdx);
    end;
    Exit;
  end;

  { 우클릭 컨텍스트 메뉴 }
  if AButton = mbRight then
  begin
    { 옵션이 꺼져 있으면 우클릭에 반응하지 않는다(메뉴를 앱 메인메뉴로만 제공하려는 경우). }
    if not FTabOptions.FShowContextMenu then
    begin
      Exit;
    end;

    LTabIdx := HitTestTab(LLocalX, LLocalY);
    if LTabIdx >= 0 then
    begin
      FContextTabIndex := LTabIdx;

      { 고정/해제 캡션 토글 }
      if FTabs[LTabIdx].Pinned then
        FCtxPin.Caption := SLangDef('tab.unpin', '고정 해제')
      else
        FCtxPin.Caption := SLangDef('tab.pin', '고정');
      FCtxPin.Enabled := FTabs[LTabIdx].ShowsPin;

      { 고정 탭은 닫기 불가 }
      FCtxClose.Enabled := not FTabs[LTabIdx].Pinned and FTabs[LTabIdx].CanClose;
      FCtxCloseOthers.Enabled := False;
      FCtxCloseRight.Enabled := False;
      for var Index := 0 to FTabs.Count - 1 do
        if (Index <> LTabIdx) and not FTabs[Index].Pinned and FTabs[Index].CanClose then
        begin
          FCtxCloseOthers.Enabled := True;
          if Index > LTabIdx then
            FCtxCloseRight.Enabled := True;
        end;
      FCtxCloseAll.Enabled := FCtxClose.Enabled or FCtxCloseOthers.Enabled;

      LPt := ClientToScreen(Point(AX, AY));
      FContextMenu.Popup(LPt.X, LPt.Y);
    end;

    Exit;
  end;

  if AButton <> mbLeft then
    Exit;

  { [+] 새 탭 버튼 — 클릭·호버가 각자 중심을 계산하던 것을 AddButtonHitRect 하나로 모았다 }
  if HasAddButton and FAddButtonEnabled then
  begin
    if AddButtonHitRect.Contains(Point(LLocalX, LLocalY)) then
    begin
      // 주의: 핸들러 없이도 버튼은 보인다(HasAddButton 참조) — 그러니 여기서 확인한다.
      if Assigned(FOnAddTabClick) then
      begin
        FOnAddTabClick(Self);
      end;

      Exit;
    end;
  end;

  { ▾ 탭 목록 — 좌측 고정 버튼 }
  if HitTestTabListButton(LLocalX, LLocalY) then
  begin
    FPressTabList := True;
    Invalidate;
    ShowTabListPopup;
    FPressTabList := False;
    Invalidate;
    Exit;
  end;

  { ← 스크롤 왼쪽 }
  if (NavAreaWidth > 0) and HitTestScrollLeft(LLocalX, LLocalY) then
  begin
    if not CanScrollLeft then
      Exit;
    FPressScrollLeft := True;
    DoScrollStep(-1);
    if FScrollAutoRepeat then
      StartScrollRepeat(-1);
    Exit;
  end;

  { → 스크롤 오른쪽 }
  if (NavAreaWidth > 0) and HitTestScrollRight(LLocalX, LLocalY) then
  begin
    if not CanScrollRight then
      Exit;
    FPressScrollRight := True;
    DoScrollStep(1);
    if FScrollAutoRepeat then
      StartScrollRepeat(1);
    Exit;
  end;

  { 도구모음 아이템 }
  HitTestToolbar(LLocalX, LLocalY, LItemIdx, LZone);
  if LItemIdx >= 0 then
  begin
    LItem := FToolbarItems[LItemIdx];
    ODS('[Tab] Item=%d Enabled=%s Icon=%s',
      [LItemIdx, BoolToStr(LItem.Enabled, True), LItem.IconText]);
    if not LItem.Enabled then
      Exit;

    if LZone = thzMain then
    begin
      LItem.DoClick;
    end
    else
    if LZone = thzDropdown then
    begin
      if (LItem.DropdownMenu <> nil) and (LItem.DropdownMenu.Items.Count > 0) then
      begin
        LPt := ClientToScreen(TabBarToClient(Point(LLocalX, LTabBarTop + GetTabRowHeight)));
        LItem.DropdownMenu.Popup(LPt.X, LPt.Y);
      end;
    end;

    Exit;
  end;

  { 닫기 버튼 클릭 }
  LCloseIdx := HitTestClose(LLocalX, LLocalY);
  if LCloseIdx >= 0 then
  begin
    CloseTab(LCloseIdx);
    Exit;
  end;

  { 탭 클릭 }
  LTabIdx := HitTestTab(LLocalX, LLocalY);
  if LTabIdx >= 0 then
  begin
    { 주의: 여기서는 inherited 를 부르지 않으므로 Vcl.Controls 의 포커스 진입이 돌지 않는다 —
      같은 조건을 직접 맞춘다. 안 그러면 탭을 눌러 놓고 ←→ 를 눌러도 반응이 없다. }
    if TabStop and not Focused and CanFocus then
    begin
      SetFocus;
    end;

    if not ChooseTab(LTabIdx) then
      Exit;

    { 드래그 준비 }
    if pcoAllowTabDrag in FOptions then
    begin
      FDragTabIndex := LTabIdx;
      FDragStartX := LLocalX;
      FDragCurrentX := LLocalX;
      FDragCurrentClient := Point(AX, AY);
      FDragTabOffsetX := LLocalX - GetTabScreenLeft(LTabIdx);
    end;
  end;
end;

procedure TPageControl.CMMouseLeave(var AMessage: TMessage);
begin
  inherited;

  { 마우스가 떠나면 연속 스크롤 중지 }
  StopScrollRepeat;

  { 탭을 벗어나면 미리보기 숨김 }
  HideTabPreview;

  if (FHoverTabIndex >= 0) or (FHoverCloseIndex >= 0) or (FHoverToolIndex >= 0) or
     FHoverScrollLeft or FHoverScrollRight or FPressScrollLeft or FPressScrollRight or
     FHoverTabList then
  begin
    FHoverTabIndex := -1;
    FHoverCloseIndex := -1;
    FHoverToolIndex := -1;
    FHoverScrollLeft := False;
    FHoverScrollRight := False;
    FPressScrollLeft := False;
    FPressScrollRight := False;
    FHoverTabList := False;
    ChangeHotPart(NO_PART);
    Invalidate;
  end;
  Hint := '';
  ShowHint := False;
  Application.CancelHint;
end;

procedure TPageControl.MouseMove(AShift: TShiftState; AX, AY: Integer);
var
  LTabBarTop: Integer;
  LLocalX, LLocalY: Integer;
  LDragTabW, LDragTabCenter: Integer;
  LTargetCenter: Integer;
  LNewHover: Integer;
  LInTabBar: Boolean;
begin
  { tsNone: 탭바 없음 — 탭바 히트테스트/호버 건너뜀 }
  if FTabOptions.FStyle = tsNone then
  begin
    inherited;
    Exit;
  end;

  { 탭바 영역 판정 }
  if FTabOptions.FPosition = tpBottom then
    LTabBarTop := Height - GetTabRowHeight
  else
    LTabBarTop := 0;

  if not FDragging and SyncActiveTabScroll then
  begin
    Invalidate;
  end;

  { 탭 줄 좌표로 판정한다(MouseDown 과 같다). }
  var LBar := ClientToTabBar(Point(AX, AY));
  LLocalX := LBar.X;
  // 주의: 가로도 본다 — 옆 컨트롤의 탭 줄은 높이가 같아, 세로만 보면 거기 놓은 것을 제 바 안으로 잘못 친다.
  LInTabBar := (LBar.Y >= LTabBarTop) and (LBar.Y < LTabBarTop + GetTabRowHeight) and
    (LBar.X >= 0) and (LBar.X < TabBarLength);
  LLocalY := LBar.Y - LTabBarTop;

  { 호버 탭 추적 (드래그 중이 아닐 때) }
  if not FDragging then
  begin
    if LInTabBar then
      LNewHover := HitTestTab(LLocalX, LLocalY)
    else
      LNewHover := -1;

    var LNewCloseHover := HitTestClose(LLocalX, LLocalY);
    { [+] 새 탭 버튼 호버 — 클릭(MouseDown)과 같은 AddButtonHitRect 를 쓴다.
      주의: 기존 코드는 여기서만 LAddCY 에 LTabBarTop 을 더해 절대좌표와 비교하고 있었는데
      LLocalY 는 상대좌표(AY - LTabBarTop)라 tpBottom 일 때 어긋났다 — 공용 함수로
      모으며 클릭 경로와 같은 상대좌표 기준으로 통일했다. }
    var LNewAddHover := HasAddButton and AddButtonHitRect.Contains(Point(LLocalX, LLocalY));
    { 스크롤 네비 버튼 호버 }
    var LNewScrollL := False;
    var LNewScrollR := False;
    if (NavAreaWidth > 0) and LInTabBar then
    begin
      LNewScrollL := HitTestScrollLeft(LLocalX, LLocalY);
      LNewScrollR := HitTestScrollRight(LLocalX, LLocalY);
    end;

    { 탭 hover 미리보기 — 호버 탭이 바뀌면 지연 타이머 재시작(같은 탭 유지 시 표시).
      액티브 탭은 이미 내용이 보이므로 제외(미리보기 없음). }
    if FTabOptions.FShowPreview and (LNewHover <> FHoverTabIndex) then
    begin
      KillTimer(Handle, PREVIEW_TIMER_ID);
      if (LNewHover >= 0) and (LNewHover <> FActiveTabIndex) then
        SetTimer(Handle, PREVIEW_TIMER_ID, PREVIEW_DELAY, nil)
      else
        HideTabPreview;
    end;

    var LNewTabList := HitTestTabListButton(LBar.X, LBar.Y);

    if (LNewHover <> FHoverTabIndex) or (LNewCloseHover <> FHoverCloseIndex) or
       (LNewAddHover <> FHoverAddBtn) or (LNewScrollL <> FHoverScrollLeft) or
       (LNewScrollR <> FHoverScrollRight) or (LNewTabList <> FHoverTabList) then
    begin
      FHoverTabIndex := LNewHover;
      FHoverCloseIndex := LNewCloseHover;
      FHoverAddBtn := LNewAddHover;
      FHoverScrollLeft := LNewScrollL;
      FHoverScrollRight := LNewScrollR;
      FHoverTabList := LNewTabList;

      { 탭 인덱스가 곧 부분 ID 다 — "없음"인 -1 이 NO_PART 와 그대로 맞는다. }
      ChangeHotPart(FHoverTabIndex);

      Invalidate;
    end;

    { 도구모음 호버 }
    var LToolIdx: Integer;
    var LToolZone: TToolbarHitZone;
    HitTestToolbar(LLocalX, LLocalY, LToolIdx, LToolZone);

    if LToolIdx <> FHoverToolIndex then
    begin
      FHoverToolIndex := LToolIdx;
      Invalidate;
    end;

    { 힌트 — 도구모음 버튼만 (탭 힌트 비활성) }
    var LNewHint := '';
    if (LToolIdx >= 0) and (LToolIdx < FToolbarItems.Count) and
       (FToolbarItems[LToolIdx].Hint <> '') then
      LNewHint := FToolbarItems[LToolIdx].Hint;

    if LNewHint <> Hint then
    begin
      Hint := LNewHint;
      ShowHint := LNewHint <> '';

      { 즉시 힌트 전환 — HintPause 무시 }
      var LSavedPause := Application.HintPause;
      try
        Application.HintPause := 0;
        Application.CancelHint;
        if LNewHint <> '' then
          Application.ActivateHint(Mouse.CursorPos);
      finally
        Application.HintPause := LSavedPause;
      end;
    end
    else
    if (LNewHint = '') and (Hint <> '') then
    begin
      Hint := '';
      ShowHint := False;
      Application.CancelHint;
    end;
  end;

  { 주의: 탭을 누른 채 바 밖으로 나간 경우도 받는다 — 빠르게 끌면 임계값을 넘기 전에 첫 이동이
    이미 바 밖이라, 바 안에서만 판정하던 시절에는 드래그가 아예 시작되지 않았다. }
  var LPressedTab := (ssLeft in AShift) and (FDragTabIndex >= 0);
  if not (LInTabBar or FDragging or LPressedTab) then
  begin
    inherited;
    Exit;
  end;

  if not LPressedTab then
    Exit;

  { 드래그 시작 임계값 — 바를 벗어났으면 그것으로 넘긴 것으로 친다 }
  if not FDragging then
  begin
    if (not LInTabBar) or (Abs(LLocalX - FDragStartX) >= Sc(DRAG_THRESHOLD)) then
    begin
      FDragging := True;
      Cursor := crDrag;
      ShowDragGhost;
    end
    else
      Exit;
  end;

  FDragCurrentX := LLocalX;
  FDragCurrentClient := Point(AX, AY);

  { detach 존 = 바 밖(pcoAllowTabDetach 허용 시). 바 밖에서는 재정렬 스왑을 하지 않고
    고스트만 커서를 따라가며 분리(tear-off)를 대기한다. }
  var LDetachZone := (pcoAllowTabDetach in FOptions) and not LInTabBar;

  if LDetachZone then
  begin
    Cursor := crSizeAll;   // 분리 피드백
    { detach 존 진입 시 내용 미리보기 고스트를 준비(1회). }
    if not FDragDetachMode then
    begin
      FDragDetachMode := True;
      BuildDetachPreview(FDragTabIndex);
    end;
  end
  else
  begin
    Cursor := crDrag;
    FDragDetachMode := False;   // 바로 복귀 → 탭 고스트

    { 드래그 중인 탭의 시각적 중심점 }
    LDragTabW := GetTabWidth(FDragTabIndex);
    LDragTabCenter := (LLocalX - FDragTabOffsetX) + LDragTabW div 2;

    { 왼쪽 탭과 스왑 — 고정/비고정 경계를 넘지 않음 }
    if (FDragTabIndex > 0) then
    begin
      var LCanSwapLeft := FTabs[FDragTabIndex].Pinned = FTabs[FDragTabIndex - 1].Pinned;
      if LCanSwapLeft then
      begin
        LTargetCenter := GetTabScreenLeft(FDragTabIndex - 1) + GetTabWidth(FDragTabIndex - 1) div 2;
        if LDragTabCenter < LTargetCenter then
        begin
          MoveTab(FDragTabIndex, FDragTabIndex - 1);
          FDragTabIndex := FDragTabIndex - 1;
        end;
      end;
    end;

    { 오른쪽 탭과 스왑 — 고정/비고정 경계를 넘지 않음 }
    if (FDragTabIndex < FTabs.Count - 1) then
    begin
      var LCanSwapRight := FTabs[FDragTabIndex].Pinned = FTabs[FDragTabIndex + 1].Pinned;
      if LCanSwapRight then
      begin
        LTargetCenter := GetTabScreenLeft(FDragTabIndex + 1) + GetTabWidth(FDragTabIndex + 1) div 2;
        if LDragTabCenter > LTargetCenter then
        begin
          MoveTab(FDragTabIndex, FDragTabIndex + 1);
          FDragTabIndex := FDragTabIndex + 1;
        end;
      end;
    end;
  end;

  // 주의: 바 밖에서만 알리지 않는다 — 바 안으로 돌아온 것도 알려야 소비자가 놓일 자리 표시를 걷는다.
  if (pcoAllowTabDetach in FOptions) and Assigned(FOnTabDragMove) and (FDragTabIndex >= 0) then
  begin
    FOnTabDragMove(Self, FDragTabIndex, ClientToScreen(Point(AX, AY)), LInTabBar);
  end;

  UpdateDragGhost;
  Invalidate;
end;

procedure TPageControl.MouseUp(AButton: TMouseButton; AShift: TShiftState;
  AX, AY: Integer);
begin
  if AButton = mbLeft then
  begin
    { 스크롤 버튼 눌림 해제 + 연속 스크롤 중지 }
    if FPressScrollLeft or FPressScrollRight or (FScrollRepeatDir <> 0) then
    begin
      StopScrollRepeat;
      FPressScrollLeft := False;
      FPressScrollRight := False;
      Invalidate;
    end;

    if FDragging then
    begin
      Cursor := crDefault;
      HideDragGhost;
      FDragDetachMode := False;
      FreeAndNil(FDetachBitmap);

      if Assigned(FOnTabDragEnd) then
      begin
        FOnTabDragEnd(Self);
      end;

      { 바 밖에 놓았고 detach 허용 + 핸들러가 있으면 tear-off 이벤트 발생. }
      var LBarTop: Integer;
      if FTabOptions.FPosition = tpBottom then
        LBarTop := Height - GetTabRowHeight
      else
        LBarTop := 0;

      var LBar := ClientToTabBar(Point(AX, AY));
      var LInBar := (LBar.Y >= LBarTop) and (LBar.Y < LBarTop + GetTabRowHeight) and
        (LBar.X >= 0) and (LBar.X < TabBarLength);

      if (not LInBar) and (pcoAllowTabDetach in FOptions) and Assigned(FOnTabDetach) and
         (FDragTabIndex >= 0) and (FDragTabIndex < FTabs.Count) then
      begin
        var LIdx := FDragTabIndex;
        var LScreen := ClientToScreen(Point(AX, AY));
        var LHandled := False;

        // 재진입 방지 — 이벤트 전에 드래그 상태 해제.
        FDragging := False;
        FDragTabIndex := -1;

        FOnTabDetach(Self, LIdx, LScreen, LHandled);
        Invalidate;
        inherited;
        Exit;
      end;

      { 주의: <b>옮긴 탭을 보이게 맞춘다</b> — 탭이 넘쳐 스크롤된 줄에서 맨 앞으로 끌어 놓으면 그 탭이
        스크롤 밖 왼쪽으로 밀려 <b>잘린 채</b> 남는다. }
      if (FDragTabIndex >= 0) and (FDragTabIndex < FTabs.Count) then
      begin
        EnsureTabVisible(FDragTabIndex);
      end;
    end;

    FDragging := False;
    FDragTabIndex := -1;
    Invalidate;
  end;

  inherited;
end;

{ ---- 스크롤 네비 버튼: 한 스텝/연속 스크롤 ---- }

function TPageControl.DoScrollStep(ADir: Integer): Boolean;
begin
  var LOld := FScrollOffset;
  FScrollOffset := FScrollOffset + ADir * Sc(SCROLL_STEP);
  ClampScrollOffset;
  SnapActiveTabAfterScroll(ADir);
  Result := FScrollOffset <> LOld;
  if Result then
    Invalidate;
end;

procedure TPageControl.SnapActiveTabAfterScroll(ADir: Integer);
begin
  { 주의: 사용자가 ‹ › 로 넘겨 활성 탭이 화면 밖으로 나가는 것은 둔다. 다만 <b>반만 걸친 채</b>로는 두지 않는다 —
    들어오는 중이면 다 보이게, 나가는 중이면 다 나가게 같은 방향으로 마저 민다. 넘김 폭(SCROLL_STEP)은 그대로라
    다른 탭은 걸칠 수 있다(활성 탭만 본다 — 넘김 손맛은 바꾸지 않는다). }
  var LLeft: Integer;
  var LRight: Integer;
  if FMultiLine or not ActiveTabSpan(LLeft, LRight) then
  begin
    Exit;
  end;

  var LArea := GetTabsAreaWidth;
  var LViewL := FScrollOffset;
  var LViewR := FScrollOffset + LArea;
  var LCutLeft := (LLeft < LViewL) and (LRight > LViewL);
  var LCutRight := (LLeft < LViewR) and (LRight > LViewR);
  if not (LCutLeft or LCutRight) then
  begin
    Exit;
  end;

  if ADir > 0 then
  begin
    { 탭들이 왼쪽으로 간다 — 왼쪽 끝에 걸치면 나가는 중, 오른쪽 끝이면 들어오는 중. }
    if LCutLeft then
    begin
      FScrollOffset := LRight;
    end
    else
    begin
      FScrollOffset := LRight - LArea;
    end;
  end
  else
  begin
    if LCutRight then
    begin
      FScrollOffset := LLeft - LArea;
    end
    else
    begin
      FScrollOffset := LLeft;
    end;
  end;

  ClampScrollOffset;

  { 범위 끝에 막혀 아직 걸쳐 있으면 다 보이게 한다. }
  if ((LLeft < FScrollOffset) and (LRight > FScrollOffset)) or
     ((LLeft < FScrollOffset + LArea) and (LRight > FScrollOffset + LArea)) then
  begin
    EnsureTabVisible(FActiveTabIndex);
  end;
end;

procedure TPageControl.StartScrollRepeat(ADir: Integer);
begin
  FScrollRepeatDir := ADir;
  FScrollRepeatPhase := 0;   { 첫 반복까지 지연 }
  SetTimer(Handle, SCROLL_TIMER_ID, SCROLL_REPEAT_DELAY, nil);
end;

procedure TPageControl.StopScrollRepeat;
begin
  if FScrollRepeatDir <> 0 then
  begin
    KillTimer(Handle, SCROLL_TIMER_ID);
    FScrollRepeatDir := 0;
    FScrollRepeatPhase := 0;
  end;
end;

procedure TPageControl.WMTimer(var AMessage: TWMTimer);
begin
  if AMessage.TimerID = PREVIEW_TIMER_ID then
  begin
    KillTimer(Handle, PREVIEW_TIMER_ID);
    // 지연 후에도 같은 탭에 여전히 호버 중이면 미리보기 표시.
    if FHoverTabIndex >= 0 then
      ShowTabPreview(FHoverTabIndex);

    Exit;
  end;

  if AMessage.TimerID <> SCROLL_TIMER_ID then
  begin
    inherited;
    Exit;
  end;

  { 지연 단계 → 반복 단계로 전환(간격 단축) }
  if FScrollRepeatPhase = 0 then
  begin
    FScrollRepeatPhase := 1;
    KillTimer(Handle, SCROLL_TIMER_ID);
    SetTimer(Handle, SCROLL_TIMER_ID, SCROLL_REPEAT_INTERVAL, nil);
  end;

  { 더 스크롤할 수 없으면 자동 중지 }
  if not DoScrollStep(FScrollRepeatDir) then
    StopScrollRepeat;
end;

{ ---- Keyboard ---- }

procedure TPageControl.CMDialogKey(var AMessage: TCMDialogKey);
var
  LNewIndex: Integer;
begin
  if FTabs.Count > 1 then
  begin
    { Ctrl+Tab / Ctrl+PageDown → 다음 탭 }
    if (GetKeyState(VK_CONTROL) < 0) and (GetKeyState(VK_SHIFT) >= 0) and
       ((AMessage.CharCode = VK_TAB) or (AMessage.CharCode = VK_NEXT)) then
    begin
      { 주의: 인덱스를 그냥 +1 하면 숨김·비활성 탭에 그대로 내려앉는다 — 보이지 않는 페이지가
        활성이 되고, 다시 눌러도 같은 자리에 머문다. }
      LNewIndex := NextSelectableTab(FActiveTabIndex, 1);
      if LNewIndex >= 0 then
      begin
        ChooseTab(LNewIndex);
      end;

      AMessage.Result := 1;
      Exit;
    end;

    { Ctrl+Shift+Tab / Ctrl+PageUp → 이전 탭 }
    if (GetKeyState(VK_CONTROL) < 0) and
       (((AMessage.CharCode = VK_TAB) and (GetKeyState(VK_SHIFT) < 0)) or
        (AMessage.CharCode = VK_PRIOR)) then
    begin
      LNewIndex := NextSelectableTab(FActiveTabIndex, -1);
      if LNewIndex >= 0 then
      begin
        ChooseTab(LNewIndex);
      end;

      AMessage.Result := 1;
      Exit;
    end;
  end;

  inherited;
end;

function TPageControl.WantKeyDlgCode: Word;
begin
  Result := inherited WantKeyDlgCode or DLGC_WANTARROWS;
end;

procedure TPageControl.KeyDown(var AKey: Word; AShift: TShiftState);
begin
  inherited;

  if FreedInEvent then
  begin
    Exit;
  end;

  { 탭바가 없으면 전환할 대상이 화면에 없다 — 화살표를 삼키지 않고 넘긴다. }
  if not Enabled or (FTabOptions.FStyle = tsNone) or (FTabs.Count < 2) then
  begin
    Exit;
  end;

  { Ctrl 조합은 CMDialogKey 가 폼 단위로 처리한다 — 여기서 겹쳐 잡으면 두 번 넘어간다. }
  if ssCtrl in AShift then
  begin
    Exit;
  end;

  { Home/End: 첫/마지막으로 고를 수 있는 탭 }
  if (AKey = VK_HOME) or (AKey = VK_END) then
  begin
    var LEdge := NextSelectableTab(0, -1);
    if AKey = VK_HOME then
    begin
      LEdge := NextSelectableTab(FTabs.Count - 1, 1);
    end;

    if LEdge >= 0 then
    begin
      ChooseTab(LEdge);
    end;

    AKey := 0;

    Exit;
  end;

  var LDelta: Integer;
  if AKey = VK_LEFT then
  begin
    LDelta := -1;
  end
  else
  if AKey = VK_RIGHT then
  begin
    LDelta := 1;
  end
  else
  if (AKey = VK_UP) and IsVerticalTabBar then
  begin
    { 세로 띠는 탭이 위에서 아래로 늘어서므로 ↑↓ 가 자연스러운 방향이다. ←→ 도 그대로 둔다. }
    LDelta := -1;
  end
  else
  if (AKey = VK_DOWN) and IsVerticalTabBar then
  begin
    LDelta := 1;
  end
  else
  begin
    Exit;
  end;

  var LNext := NextSelectableTab(FActiveTabIndex, LDelta);
  if LNext >= 0 then
  begin
    ChooseTab(LNext);
  end;

  AKey := 0;
end;

{ ---- Painting ---- }

procedure TPageControl.ApplyTheme;
begin
  ThemeChanged;
end;

function TPageControl.IsDefaultColor(AValue: TColor): Boolean;
begin
  Result := inherited IsDefaultColor(AValue) or (AValue = Theme('bg'));
end;

procedure TPageControl.ColorApplied;
begin
  inherited;

  { 돌려놓는 값이다 — 이 컨트롤은 정하지 않았을 때 Color 가 곧 칠하는 테마 바탕이다 }
  if (PlainColor = clNone) or (PlainColor = clDefault) then
  begin
    GiveColor(Theme('bg'));
  end;
end;

function TPageControl.PaintsChosenColor: Boolean;
begin
  Result := True;
end;

procedure TPageControl.DoPaintD2D(ACanvas: TD2DCanvas);
begin
  { 배경 (탭 시트 영역) — 컨테이너 box(미지정 시 기존 Color 폴백 = 회귀 0).
    탭 바/개별 탭 장식은 글리프 레벨로 기존 유지(box-only 정책). }
  var LStyle := ResolvedStyle(ssNormal);
  var LBgCol: TColor;
  { 스타일/Color 미해결(투명 센티넬)이면 테마 배경으로 폴백 — 탭이 없을 때 콘텐츠 영역이
    D2D 타깃 초기값(흰색)으로 남는 것을 방지한다. 항상 Clear 한다. }
  if not ResolveStyleColor(LStyle.Bg, PlainColor, LBgCol) then
    LBgCol := Theme('bg');
  ACanvas.Clear(LBgCol);

  { tsNone: 탭바 없이 컨텐츠만 }
  if FTabOptions.FStyle = tsNone then
  begin
    Exit;
  end;

  { 주의: 세로 띠는 <b>위쪽 탭 줄을 그대로 그리고 변환으로 돌려 얹는다</b>(자동 숨김 띠 Vcl.Dock.AutoHide 와
    같은 방식). 탭 모양·어깨·반 픽셀 보정·스크롤 단추·도구 항목·기준선·콘텐츠 테두리까지 위쪽과 한 벌의
    코드다 — 세로용으로 따로 그리면 위쪽을 고칠 때마다 세로만 어긋난다. 배치·판정도 같은 탭 줄 좌표를
    쓰므로(ClientToTabBar) 보이는 곳과 눌리는 곳이 갈리지 않는다.
    주의: 바깥 테두리(DrawBorder)는 클라이언트 좌표 그대로라 변환 밖에서 그린다. }
  var LRotated := IsVerticalTabBar;
  if LRotated then
  begin
    ACanvas.PushTransform(TTabStyleRenderer.BarMatrix(FTabOptions.FPosition, Width));
  end;

  try
    PaintTabBarArea(ACanvas);
  finally
    if LRotated then
    begin
      ACanvas.PopTransform;
    end;
  end;

  if OwnerDraw then
    PaintOwnerTabs(ACanvas);

  { 전체 테두리 + 개별 가장자리(A1 공통 규격). Border.Visible 기본 False 이고
    BorderEdges 기본 [] 라 설정하지 않으면 렌더 결과가 종전과 같다(회귀 0). }
  DrawBorder;
  DrawBorderEdges;
end;

procedure TPageControl.PaintOwnerTabs(ACanvas: TD2DCanvas);
begin
  var Top := if FTabOptions.FPosition = tpBottom then Height - GetTabBarHeight else 0;
  ACanvas.PushClip(TabBarRectToClient(Rect(GetTabsAreaLeft, Top, GetTabsAreaRight, Top + GetTabBarHeight)));
  try
    for var I := 0 to FTabs.Count - 1 do
      if FTabs[I].TabVisible and not (FDragging and (I = FDragTabIndex)) then
        DrawOwnerTab(I, TabScreenRect(I), I = FActiveTabIndex, FTabs[I].Enabled);
  finally
    ACanvas.PopClip;
  end;
end;

procedure TPageControl.PaintTabBarArea(ACanvas: TD2DCanvas);
var
  LD: TD2DCanvas;
  LTabBarRect: TRect;
  LTabBarTop: Integer;
  LAreaLeft, LAreaRight: Integer;
  LAbsTabLeft, LScreenLeft, LTabW: Integer;
  LBtnCY: Integer;
  LMaxScroll: Integer;
  LCanScrollLeft, LCanScrollRight: Boolean;
  LIsDragTab: Boolean;
  I: Integer;
begin
  LD := ACanvas;

  { 영역·탭 폭이 바뀌었으면 활성 탭이 반만 그려지지 않게 먼저 스크롤을 맞춘다(끄는 동안은 끌기가 자리를 정한다). }
  { 주의: 여기서는 Invalidate 하지 않는다 — 그리는 중이고, 아래가 바뀐 위치로 그린다. }
  if not FDragging then
  begin
    SyncActiveTabScroll;
  end;

  { 탭 줄 좌표의 가로 길이 — 위·아래면 Width, 세로 띠면 Height(돌려 얹으므로). }
  var LBarLen := TabBarLength;

  { 탭바 위치 계산 — 멀티라인이면 행 수만큼 높다. }
  var LBarH := GetTabBarHeight;
  if FTabOptions.FPosition = tpBottom then
    LTabBarTop := Height - LBarH
  else
    LTabBarTop := 0;

  LTabBarRect := Rect(0, LTabBarTop, LBarLen, LTabBarTop + LBarH);

  { 탭바·도구 영역·내비 버튼이 공유하는 부분 스타일 — 루프 밖에서 각 1회만 해석해
    아래 여러 지점에서 재사용한다(핫패스 원칙). }
  var LBarStyle := ResolvedPartStyle('bar', ssNormal);
  var LButtonNormal := ResolvedPartStyle('button', ssNormal);
  var LButtonHover := ResolvedPartStyle('button', ssHover);
  var LButtonDisabled := ResolvedPartStyle('button', ssDisabled);
  var LSepStyle := ResolvedPartStyle('separator', ssNormal);

  var LBarBg: TColor;
  ResolveStyleColor(LBarStyle.Bg, Theme('tab.bar'), LBarBg);

  { 탭바 배경 }
  LD.FillRect(LTabBarRect, LBarBg);

  { ▾ 탭 목록 버튼 — 좌측 고정. 주의: 탭보다 <b>먼저</b> 그린다. 자리는 GetLeftAreaWidth 가
    이미 비워 두었으므로 탭과 겹치지 않는다(스크롤해도 이 자리는 움직이지 않는다). }
  if HasTabListButton then
  begin
    var LBtnRect := TabListButtonRect;

    if FPressTabList or FHoverTabList then
    begin
      var LTlHoverBg: TColor;
      ResolveStyleColor(LButtonHover.Bg, Theme('accent'), LTlHoverBg);
      LD.FillCircle(LBtnRect.CenterPoint.X, LBtnRect.CenterPoint.Y,
        Sc(BTN_DIAM) div 2, LTlHoverBg, 0.18);
    end;

    var LTlFg: TColor;
    ResolveStyleColor(LButtonNormal.Fg, Theme('text'), LTlFg);
    LD.DrawArrow(LBtnRect.CenterPoint.X, LBtnRect.CenterPoint.Y, adDown, LTlFg,
      Sc(4));
  end;

  { 탭바 좌측 보조 텍스트(상태). taTabRight 로 우측에 몰린 탭의 빈 좌측을 활용. }
  if FTabBarText <> '' then
  begin
    var LTbTextH := LD.TextHeight('A');
    var LTbTextY := LTabBarTop + (GetTabRowHeight - LTbTextH) div 2;
    var LBarFg: TColor;
    ResolveStyleColor(LBarStyle.Fg, Theme('text.secondary'), LBarFg);

    { 목록 버튼이 있으면 그 뒤에서 시작한다 — 둘 다 좌측이라 그냥 두면 겹친다. }
    var LTbTextX := LTabBarRect.Left + Sc(10);
    if HasTabListButton then
    begin
      LTbTextX := TabListButtonRect.Right + Sc(BTN_GAP);
    end;

    var LTbUnmirror := PushUnmirror(LD, LTbTextX, LTbTextX + LD.TextWidth(FTabBarText));
    LD.DrawText(FTabBarText, LTbTextX, LTbTextY, LBarFg);
    if LTbUnmirror then
    begin
      LD.PopTransform;
    end;
  end;

  LAreaLeft := GetTabsAreaLeft;
  LAreaRight := GetTabsAreaRight;
  LBtnCY := LTabBarTop + GetTabRowHeight div 2;

  LMaxScroll := GetTotalTabsWidth - GetTabsAreaWidth;
  if LMaxScroll < 0 then
    LMaxScroll := 0;
  LCanScrollLeft := FScrollOffset > 0;
  LCanScrollRight := FScrollOffset < LMaxScroll;

  { 주의: 탭 줄에 얹은 컨트롤은 <b>여기서</b> 다시 앉힌다 — 탭이 늘고 주는 것을 통지받을 자리가
    마땅치 않다(탭 추가·삭제·이름 변경·스크롤이 전부 Invalidate 로만 이어진다). 값이
    달라졌을 때만 옮기므로 그리기가 되풀이되지 않는다(LayoutHeaderControl 의 설명 참조). }
  LayoutHeaderControl;

  { 주의: 첫 탭의 어깨는 탭 칸보다 왼쪽으로 나간다 — 클립을 칸 왼쪽 끝(LAreaLeft)에 두면 첫 탭의
    왼쪽 곡선·테두리가 잘린다. 스크롤하지
    않았을 때만 어깨만큼 넓힌다 — 스크롤 중에 넓히면 왼쪽으로 밀려난 탭이 그 틈에 비친다.
    주의: ▾ 단추는 침범하지 않는다. }
  var LClipLeft := LAreaLeft;
  if (FScrollOffset = 0) and (FTabOptions.FAlignment = taTabLeft) and
     (FTabOptions.FStyle in [tsRounded, tsLine, tsCompact]) then
  begin
    LClipLeft := LAreaLeft - System.Math.Max(0, Sc(FTabOptions.FShoulderWidth) - Sc(FTabOptions.FInset));

    if HasTabListButton then
    begin
      LClipLeft := System.Math.Max(LClipLeft, TabListButtonRect.Right);
    end
    else
    begin
      LClipLeft := System.Math.Max(LClipLeft, 0);
    end;
  end;

  { 주의: 오른쪽도 같다 — 마지막 탭의 오른쪽 어깨가 칸 오른쪽 끝을 넘는다. 오른쪽으로 더 넘길 탭이
    없을 때만(끝까지 스크롤했거나 다 들어올 때) 어깨만큼 넓힌다 — 아직 넘길 탭이 남았으면 그 틈에
    다음 탭이 비친다. 도구 영역 바탕도
    이 자리 뒤부터 칠한다(아래 LToolBgLeft). }
  var LClipRight := LAreaRight;
  if (FScrollOffset >= LMaxScroll) and (FTabOptions.FAlignment = taTabLeft) and not FMultiLine and
     (FTabOptions.FStyle in [tsRounded, tsLine, tsCompact]) then
  begin
    LClipRight := System.Math.Min(LBarLen,
      LAreaRight + System.Math.Max(0, Sc(FTabOptions.FShoulderWidth) - Sc(FTabOptions.FInset)));
  end;

  { ---- 탭 영역 (D2D 클리핑) ---- }
  LD.PushClip(Rect(LClipLeft, LTabBarTop, LClipRight, LTabBarTop + LBarH));

  LAbsTabLeft := 0;
  if FTabOptions.FAlignment = taTabRight then
  begin
    var LTotalW := GetTotalTabsWidth;
    var LAreaW := LAreaRight - LAreaLeft;
    if LTotalW < LAreaW then
      LAbsTabLeft := LAreaW - LTotalW;
  end;
  { 겹치는 어깨(LFLARE > LINSET)에서 활성 탭이 이웃에 가리지 않도록 활성 탭은 마지막에 그린다. }
  var LActiveScreenLeft := 0;
  var LActiveTabW := 0;
  var LPaintActiveLast := False;
  var LHoverScreenLeft := 0;
  var LHoverTabW := 0;
  var LHoverTop := 0;
  var LPaintHoverLate := False;

  { 멀티라인이면 행 배치를 미리 잡는다. 단일 행에서도 채워지므로 아래 루프는 한 가지
    경로만 탄다 — 모드마다 루프를 따로 두면 한쪽만 고쳐지는 일이 생긴다. }
  RebuildRowLayout;

  var LRowH := GetTabRowHeight;
  var LActiveTop := LTabBarTop;

  for I := 0 to FTabs.Count - 1 do
  begin
    { 주의: <b>감춘 탭은 그리지 않는다.</b> <c>GetTabWidth</c> 는 이미 0 을 주지만, 폭이 0 이어도
      이 루프는 <c>PaintTab</c> 을 부르고 거기서 말줄임 하한(20px)이 걸려 <b>캡션 몇 글자가
      다음 탭 자리에 겹쳐 찍힌다</b>("기본 | 생애 질… 배우자 항…").
      주의: 자리 누적(<c>LAbsTabLeft</c>)은 건드리지 않는다 — 폭이 0 이라 더할 것이 없다.
      주의: <b>활성 판정보다 앞에 둔다</b> — 감춘 탭이 활성이면 <c>LPaintActiveLast</c> 로 넘어가
      루프 뒤에서 다시 폭 0 으로 그려진다. }
    if not FTabs[I].TabVisible then
    begin
      Continue;
    end;

    LTabW := GetTabWidth(I);
    LIsDragTab := FDragging and (I = FDragTabIndex);

    var LTabTop := LTabBarTop;
    if FMultiLine then
    begin
      LScreenLeft := LAreaLeft + FRowLeftOfTab[I];
      Inc(LTabTop, FRowOfTab[I] * LRowH);
    end
    else
    begin
      LScreenLeft := LAreaLeft + LAbsTabLeft - FScrollOffset;

      { 가로로 벗어난 탭 건너뛰기 — 멀티라인에는 스크롤이 없어 이 판정이 필요 없다.
        주의: 그대로 두면 둘째 행부터 x 가 작아 첫 탭이 "왼쪽으로 나갔다"고 잘린다. }
      if LScreenLeft + LTabW <= LAreaLeft then
      begin
        LAbsTabLeft := LAbsTabLeft + LTabW;
        Continue;
      end;

      if LScreenLeft >= LAreaRight then
        Break;
    end;

    { 드래그 중인 탭은 플레이스홀더 }
    if LIsDragTab then
    begin
      LD.DrawRect(Rect(LScreenLeft + Sc(2), LTabTop + Sc(4),
        LScreenLeft + LTabW - Sc(2), LTabTop + LRowH - Sc(4)),
        Theme('border'), 0.4);
      LAbsTabLeft := LAbsTabLeft + LTabW;
      Continue;
    end;

    { PaintOwnerTabs 가 돌림 변환 밖에서 그린다 }
    if OwnerDraw then
    begin
      LAbsTabLeft := LAbsTabLeft + LTabW;
      Continue;
    end;

    if I = FActiveTabIndex then
    begin
      LActiveScreenLeft := LScreenLeft;
      LActiveTabW := LTabW;
      LActiveTop := LTabTop;
      LPaintActiveLast := True;
    end
    else
    if I = FHoverTabIndex then
    begin
      // 주의: 마우스 올린 탭도 이웃 뒤에 그린다 — 칠해진 어깨가 오른쪽 이웃의 배경에 덮이지 않게.
      LHoverScreenLeft := LScreenLeft;
      LHoverTabW := LTabW;
      LHoverTop := LTabTop;
      LPaintHoverLate := True;
    end
    else
      PaintTab(LD, I, LScreenLeft, LTabW, LTabTop);

    LAbsTabLeft := LAbsTabLeft + LTabW;
  end;

  if LPaintHoverLate then
  begin
    PaintTab(LD, FHoverTabIndex, LHoverScreenLeft, LHoverTabW, LHoverTop);
  end;

  { 활성 탭을 맨 위에 — 겹치는 어깨가 이웃 탭 위로 올라온다. }
  if LPaintActiveLast then
    PaintTab(LD, FActiveTabIndex, LActiveScreenLeft, LActiveTabW, LActiveTop);

  { 고정/비고정 경계 — 구분선 없이 여백으로 구분 (TabLeftPos에서 처리) }

  LD.PopClip;

  { ---- 도구 영역 배경 ---- }
  var LToolStart := ToolbarOrigin;

  if FTabOptions.FAlignment = taTabRight then
    LD.FillRect(Rect(0, LTabBarTop, LAreaLeft, LTabBarTop + LBarH), LBarBg)
  else
  begin
    // 넓힌 클립에 그린 마지막 탭의 어깨를 덮지 않는다.
    var LToolBgLeft := System.Math.Max(LToolStart, LClipRight);
    LD.FillRect(Rect(LToolBgLeft, LTabBarTop, LBarLen, LTabBarTop + LBarH), LBarBg);
  end;

  { [+] 새 탭 버튼 — 도구 영역 배경 뒤에 그려서 덮이지 않음. 아이콘·호버 배경은 ::button
    부분(에디터의 인라인 버튼과 같은 관용구) 오버레이. }
  if HasAddButton then
  begin
    var LAddScrolled := LAreaLeft + LAbsTabLeft - FScrollOffset + Sc(4);
    var LAddFixed := LAreaRight + Sc(2);
    var LAddX := Min(LAddScrolled, LAddFixed);
    var LAddCX := LAddX + Sc(BTN_DIAM) div 2;
    var LAddCY := LTabBarTop + GetTabRowHeight div 2;
    if not FAddButtonEnabled then
    begin
      var LDisabledFg: TColor;
      ResolveStyleColor(LButtonDisabled.Fg, Theme('text.secondary'), LDisabledFg);
      LD.DrawPlus(LAddCX, LAddCY, Sc(10), LDisabledFg, 0.2, 1.5);
    end
    else
    if FHoverAddBtn then
    begin
      var LHoverBg: TColor;
      ResolveStyleColor(LButtonHover.Bg, Theme('accent'), LHoverBg);
      LD.FillCircle(LAddCX, LAddCY, Sc(BTN_DIAM) div 2, LHoverBg, 0.25);

      var LHoverFg: TColor;
      ResolveStyleColor(LButtonHover.Fg, Theme('text'), LHoverFg);
      LD.DrawPlus(LAddCX, LAddCY, Sc(10), LHoverFg, 1.0, 1.5);
    end
    else
    begin
      var LNormalFg: TColor;
      ResolveStyleColor(LButtonNormal.Fg, Theme('text.secondary'), LNormalFg);
      LD.DrawPlus(LAddCX, LAddCY, Sc(10), LNormalFg, 0.6, 1.5);
    end;
  end;
  if (FToolbarItems.Count > 0) and (FTabOptions.FAlignment <> taTabRight) then
  begin
    var LDividerColor: TColor;
    ResolveStyleColor(LBarStyle.BorderColor, Theme('border'), LDividerColor);
    LD.DrawVLine(ToolbarItemsLeft - Sc(BTN_MARGIN) - Sc(DIVIDER_WIDTH) div 2,
      LTabBarTop + Sc(8), LTabBarTop + GetTabRowHeight - Sc(8), LDividerColor, 0.3);
  end;

  { 네비 버튼 (D2D) — 탭 영역 오른쪽.
    ScrollButtonMode 로 표시 방식을 고른다(B 축) — tsbNever 면 아예 그리지 않고,
    tsbAuto 면 스크롤 가능한 방향만 그린다. tsbAlways(기본)는 기존 동작. }
  if NavAreaWidth > 0 then
  begin
    var LNavY := LTabBarTop + GetTabRowHeight div 2;
    var LNavSize := Sc(16);
    var LNavX := LToolStart + Sc(BTN_GAP);
    var LNavAlpha: Single;

    { 왼쪽 화살표 — 호버/눌림 시 원형 배경 강조(활성일 때만).
      tsbAuto 에서는 스크롤 불가면 자리도 잡지 않고 건너뛴다. }
    var LNavHoverBg: TColor;
    ResolveStyleColor(LButtonHover.Bg, Theme('accent'), LNavHoverBg);
    var LNavFg: TColor;
    ResolveStyleColor(LButtonNormal.Fg, Theme('text'), LNavFg);

    var LDrawLeft := (FScrollButtonMode = tsbAlways) or LCanScrollLeft;

    { 주의: tsbAuto 에서 › 를 그리지 않으면 ‹ 를 <b>오른쪽 자리</b>로 붙인다 — 그대로 두면 › 자리가 비어
      단추 오른쪽이 넓게 남는다. ‹ 가 없을 때 › 를 당기는 것과 대칭이다.
      판정(HitTestScrollLeft)도 같은 규칙을 따른다. }
    if LDrawLeft and (FScrollButtonMode = tsbAuto) and not LCanScrollRight then
    begin
      LNavX := LNavX + Sc(BTN_DIAM) + Sc(BTN_GAP);
    end;

    if LDrawLeft and LCanScrollLeft and (FPressScrollLeft or FHoverScrollLeft) then
    begin
      var LBgA: Single;
      if FPressScrollLeft then
        LBgA := 0.40
      else
        LBgA := 0.22;
      LD.FillCircle(LNavX + Sc(BTN_DIAM) div 2, LNavY, Sc(BTN_DIAM) div 2, LNavHoverBg, LBgA);
    end;

    if LDrawLeft then
    begin
      if LCanScrollLeft then
      begin
        LNavAlpha := 0.9;
      end
      else
      begin
        LNavAlpha := 0.25;
      end;

      SvgIcons.Draw('chevron-left', LD,
        LNavX + (Sc(BTN_DIAM) - LNavSize) div 2,
        LNavY - LNavSize div 2, LNavSize, LNavFg, LNavAlpha);

      LNavX := LNavX + Sc(BTN_DIAM) + Sc(BTN_GAP);
    end;

    { 오른쪽 화살표 }
    var LDrawRight := (FScrollButtonMode = tsbAlways) or LCanScrollRight;
    if LDrawRight and LCanScrollRight and (FPressScrollRight or FHoverScrollRight) then
    begin
      var LBgA: Single;
      if FPressScrollRight then
        LBgA := 0.40
      else
        LBgA := 0.22;
      LD.FillCircle(LNavX + Sc(BTN_DIAM) div 2, LNavY, Sc(BTN_DIAM) div 2, LNavHoverBg, LBgA);
    end;

    if LDrawRight then
    begin
      if LCanScrollRight then
      begin
        LNavAlpha := 0.9;
      end
      else
      begin
        LNavAlpha := 0.25;
      end;

      SvgIcons.Draw('chevron-right', LD,
        LNavX + (Sc(BTN_DIAM) - LNavSize) div 2,
        LNavY - LNavSize div 2, LNavSize, LNavFg, LNavAlpha);
    end;
  end;

  { 도구모음 아이템 (D2D) }
  if FToolbarItems.Count > 0 then
  begin
    var LToolX := ToolbarItemsLeft;
    var LToolY := LTabBarTop + GetTabRowHeight div 2;
    var LToolIconSize := Sc(14);
    for var TI := 0 to FToolbarItems.Count - 1 do
    begin
      var LItem := FToolbarItems[TI];
      if not LItem.Visible then
        Continue;

      var LW := GetToolbarItemWidth(LItem);

      if LItem.Kind = tikSeparator then
      begin
        var LToolSepColor: TColor;
        ResolveStyleColor(LSepStyle.BorderColor, Theme('text.secondary'), LToolSepColor);
        LD.DrawVLine(LToolX + LW div 2, LToolY - Sc(6), LToolY + Sc(6), LToolSepColor, 0.5);
        LToolX := LToolX + LW + Sc(BTN_MARGIN);
        Continue;
      end;

      if LItem.Kind = tikText then
      begin
        var LTextColor: TColor;
        if LItem.Color <> clNone then
          LTextColor := LItem.Color
        else
          LTextColor := Theme('text');
        LD.SetFont(Font.Name, 9);
        var LTextUnmirror := PushUnmirror(LD, LToolX, LToolX + LW);
        LD.DrawTextRect(Rect(LToolX, LTabBarTop, LToolX + LW,
          LTabBarTop + GetTabRowHeight), LItem.Caption,
          taRightJustify, LTextColor, 1.0, Sc(4));
        if LTextUnmirror then
        begin
          LD.PopTransform;
        end;

        LD.SetFont(Font.Name, Font.Size);
        LToolX := LToolX + LW + Sc(BTN_GAP);
        Continue;
      end;

      var LColor: TColor;
      if LItem.Enabled then
      begin
        ResolveStyleColor(LButtonNormal.Fg, Theme('text'), LColor);
      end
      else
      begin
        ResolveStyleColor(LButtonDisabled.Fg, Theme('border'), LColor);
      end;

      { 호버 배경 }
      if (TI = FHoverToolIndex) and LItem.Enabled then
      begin
        var LToolHoverBg: TColor;
        ResolveStyleColor(LButtonHover.Bg, Theme('border'), LToolHoverBg);
        LD.FillRoundRect(Rect(LToolX, LToolY - Sc(BTN_DIAM) div 2,
          LToolX + LW, LToolY + Sc(BTN_DIAM) div 2), Sc(4), LToolHoverBg, 0.5);
      end;

      if LItem.Kind = tikSplitButton then
      begin
        { 메인 아이콘 }
        var LIcon := SvgIcons.Get(LItem.IconText);
        var LCX := LToolX + Sc(BTN_DIAM) div 2;
        var LIconUnmirror := PushUnmirror(LD, LCX, LCX);
        if LIcon <> nil then
          SvgIcons.DrawState(LItem.IconText, LD,
            LCX - LToolIconSize div 2, LToolY - LToolIconSize div 2,
            LToolIconSize, LColor, LItem.Enabled)
        else
          LD.DrawText(LItem.IconText, LCX - Sc(4), LToolY - Sc(8), LColor);

        if LIconUnmirror then
        begin
          LD.PopTransform;
        end;

        { 구분 }
        var LSplitSepColor: TColor;
        ResolveStyleColor(LSepStyle.BorderColor, Theme('border'), LSplitSepColor);
        LD.DrawVLine(LToolX + Sc(BTN_DIAM), LToolY - Sc(6), LToolY + Sc(6), LSplitSepColor, 0.3);

        { 드롭다운 표시 — 공용 꺾쇠 글리프 }
        var LArrowCX := LToolX + Sc(BTN_DIAM) + 1 + Sc(SPLIT_ARROW_W) div 2;
        DrawDropChevronAt(LD, LArrowCX, LToolY, LColor, FCurrentPPI);
      end
      else
      begin
        var LIcon := SvgIcons.Get(LItem.IconText);
        var LCX := LToolX + Sc(BTN_DIAM) div 2;
        var LIconUnmirror := PushUnmirror(LD, LCX, LCX);
        if LIcon <> nil then
          SvgIcons.DrawState(LItem.IconText, LD,
            LCX - LToolIconSize div 2, LToolY - LToolIconSize div 2,
            LToolIconSize, LColor, LItem.Enabled)
        else
          LD.DrawText(LItem.IconText, LCX - Sc(4), LToolY - Sc(8), LColor);

        if LIconUnmirror then
        begin
          LD.PopTransform;
        end;
      end;

      LToolX := LToolX + LW + Sc(BTN_GAP);
    end;
  end;

  { 경계선 — tsRounded/tsLine/tsTrapezoid 는 활성 탭의 열린 외곽선이 콘텐츠와의 구분을
    대신하므로 하단 가로선을 그리지 않는다(가로선 제거 + 탭 좌우 끊김 해소). 다른 스타일은
    구분선이 필요하므로 유지. }
  if not (FTabOptions.FStyle in [tsRounded, tsLine, tsTrapezoid, tsCompact]) and not FShowBorder then
  begin
    var LBorderY: Integer;
    if FTabOptions.FPosition = tpBottom then
      LBorderY := LTabBarTop
    else
      LBorderY := LTabBarTop + GetTabRowHeight - 1;

    var LBottomBorderColor: TColor;
    ResolveStyleColor(LBarStyle.BorderColor, Theme('border'), LBottomBorderColor);
    LD.DrawHLine(0, LBarLen, LBorderY, LBottomBorderColor);
  end;

  { 탭 인접 baseline(가로선) — 활성 탭 구간은 끊어 활성 탭이 콘텐츠와 이어지게 한다
    ("가로선 + 활성 탭 외곽선" 모양). 콘텐츠를 감싸는 박스(좌우 수직선·반대편 수평선)는
    그리지 않는다 — 그건 FShowBorder 옵션이다. FShowBorder=True 면 아래 블록이 같은 baseline 을
    박스와 함께 그리므로 여기선 건너뛴다.
    주의: 언제 그리나: tsLine 은 이 선이 스타일의 본질이라 항상. 다른 크롬 탭 계열
    (tsRounded/tsCompact/tsTrapezoid)은 TabOptions.BaseLine 옵션이 켜졌을 때. }
  if ((FTabOptions.FStyle = tsLine)
      or ((FTabOptions.FStyle in [tsRounded, tsCompact, tsTrapezoid]) and FTabOptions.FBaseLine))
     and not FShowBorder then
  begin
    var LClr := FBorderColor;
    if LClr = clNone then
      LClr := Theme('border');

    var LBaseY: Integer;
    if FTabOptions.FPosition = tpBottom then
      LBaseY := LTabBarTop
    else
      LBaseY := LTabBarTop + GetTabRowHeight - 1;

    if (FActiveTabIndex >= 0) and (FActiveTabIndex < FTabs.Count) then
    begin
      var LActiveLeft := GetTabScreenLeft(FActiveTabIndex);
      var LActiveRight := LActiveLeft + GetTabWidth(FActiveTabIndex);

      { 주의: 크롬 탭은 <b>어깨 끝까지</b> 끊는다.
        외곽선의 어깨 곡선은 본체(칸 - 인셋)에서 어깨 폭만큼 바깥으로 나가 그 끝에서 가로선과 만난다 —
        칸 폭만큼만 끊으면 그 구간에서 직선이 곡선 밑을 지나 탭 안으로 파고든 것처럼 보인다. }
      if FTabOptions.FStyle in [tsRounded, tsLine, tsCompact] then
      begin
        var LFlare := Sc(FTabOptions.FShoulderWidth) - Sc(FTabOptions.FInset);
        Dec(LActiveLeft, LFlare);
        Inc(LActiveRight, LFlare);
      end;

      { 클리핑: 탭 영역(LAreaLeft~LAreaRight) 안으로 제한 — 스크롤로 탭이 잘려도
        baseline 이 잘린 지점에서 끊기게 한다. }
      if LActiveLeft < LClipLeft then
        LActiveLeft := LClipLeft;
      if LActiveRight > LAreaRight then
        LActiveRight := LAreaRight;

      if LActiveLeft > 0 then
        LD.DrawHLine(0, LActiveLeft, LBaseY, LClr);
      if LActiveRight < LBarLen then
        LD.DrawHLine(LActiveRight, LBarLen, LBaseY, LClr);
    end
    else
      LD.DrawHLine(0, LBarLen, LBaseY, LClr);
  end;

  { 경량 콘텐츠 테두리(옵션) — 탭 바를 고려해 페이지 영역만 감싼다. 탭 인접 상단선은
    tsRounded/tsLine 에서 활성 탭 구간을 끊어 활성 탭이 콘텐츠와 이어지게 한다.

    주의: <b>이 모양이 맞다.</b> 「탭 아래 가로선이 보인다」면 이 코드가 아니라 탭 안에 넣은
      컨트롤(예: <c>Border.Visible</c> 을 무시하고 제 테두리를 그리는 컨트롤)의 <b>윗변</b>을
      먼저 의심한다. 활성 탭 구간을 끊는 계산은 여기서 제대로 돈다.
    주의: <b>낡은 <c>.dcu</c> 를 의심한다</b> — <c>Vcl.ListBox</c> 는 <c>FBControls</c> 에 있으므로
      <c>FBControls.Widgets</c> 만 다시 지으면 고친 코드가 <b>빌드에 들어가지 않는다</b>.
      「고쳤는데 그대로」면 산출물 시각부터 본다. }
  if FShowBorder then
  begin
    var LClr := FBorderColor;
    if LClr = clNone then
      LClr := Theme('border');

    { 콘텐츠 영역 상/하 y (탭 위치에 따라). LNearY = 탭 바 인접 수평 edge. }
    var LTopY: Integer;
    var LBotY: Integer;
    var LNearY: Integer;
    if FTabOptions.FPosition = tpBottom then
    begin
      LTopY := 0;
      LBotY := LTabBarTop;
      LNearY := LBotY;
    end
    else
    begin
      LTopY := LTabBarTop + GetTabRowHeight - 1;
      LBotY := TabBarDepth - 1;
      LNearY := LTopY;
    end;

    { 좌·우 수직선 + 탭 반대편 수평선(전체).
      주의: 변은 탭 줄 좌표의 이름이다 — 세로 띠에서는 TabBarEdge 가 실제 변으로 바꾼다(AdjustClientRect 의
      인셋과 같은 변을 봐야 테두리가 자식에 가리지 않는다). }
    if ContentEdgeOn(TabBarEdge(beLeft)) then
      LD.DrawVLine(0, LTopY, LBotY + 1, LClr);
    if ContentEdgeOn(TabBarEdge(beRight)) then
      LD.DrawVLine(LBarLen - 1, LTopY, LBotY + 1, LClr);

    { 탭 반대편 수평선 — 탭이 아래면 위쪽 변, 탭이 위면 아래쪽 변이다. }
    if FTabOptions.FPosition = tpBottom then
    begin
      if ContentEdgeOn(beTop) then
        LD.DrawHLine(0, LBarLen, LTopY, LClr);
    end
    else
    if ContentEdgeOn(TabBarEdge(beBottom)) then
    begin
      LD.DrawHLine(0, LBarLen, LBotY, LClr);
    end;

    { 탭 인접 수평선 — tsRounded/tsLine/tsTrapezoid 는 활성 탭 구간을 끊어 연결, 그 외는 전체.
      이 변은 탭이 위면 beTop, 아래면 beBottom 이다. }
    var LNearEdge: TBorderEdge;
    if FTabOptions.FPosition = tpBottom then
      LNearEdge := beBottom
    else
      LNearEdge := beTop;

    if not ContentEdgeOn(TabBarEdge(LNearEdge)) then
    begin
      { 이 변은 그리지 않는다 }
    end
    else
    if (FTabOptions.FStyle in [tsRounded, tsLine, tsTrapezoid, tsCompact]) and (FActiveTabIndex >= 0) and (FActiveTabIndex < FTabs.Count) then
    begin
      var LActiveLeft := GetTabScreenLeft(FActiveTabIndex);
      var LActiveRight := LActiveLeft + GetTabWidth(FActiveTabIndex);

      // 크롬 탭은 어깨 끝까지 끊는다(위 baseline 블록과 같은 까닭).
      if FTabOptions.FStyle in [tsRounded, tsLine, tsCompact] then
      begin
        var LFlare := Sc(FTabOptions.FShoulderWidth) - Sc(FTabOptions.FInset);
        Dec(LActiveLeft, LFlare);
        Inc(LActiveRight, LFlare);
      end;

      { 클리핑: 탭 영역(LAreaLeft~LAreaRight) 안으로 제한 }
      if LActiveLeft < LClipLeft then
        LActiveLeft := LClipLeft;
      if LActiveRight > LAreaRight then
        LActiveRight := LAreaRight;

      if LActiveLeft > 0 then
        LD.DrawHLine(0, LActiveLeft, LNearY, LClr);
      if LActiveRight < LBarLen then
        LD.DrawHLine(LActiveRight, LBarLen, LNearY, LClr);
    end
    else
      LD.DrawHLine(0, LBarLen, LNearY, LClr);
  end;
end;

procedure TPageControl.SetHeaderControl(AValue: TControl);
begin
  if FHeaderControl = AValue then
  begin
    Exit;
  end;

  { 주의: 놓고 가는 컨트롤을 <b>감추지 않는다</b> — 쓰는 쪽이 다른 자리로 옮겨 쓸 수 있다.
    자리만 우리 손에서 놓는다. }
  FHeaderControl := AValue;

  if Assigned(FHeaderControl) then
  begin
    { 주의: <b>Parent 를 먼저</b> — 창 핸들이 있어야 SetBounds 가 뜻을 갖는다. }
    FHeaderControl.Parent := Self;
    { 주의: 정렬은 우리가 좌표로 앉히므로 풀어 둔다. alClient 로 들어온 컨트롤이 탭 시트 자리를
      통째로 먹는 사고를 막는다. }
    FHeaderControl.Align := alNone;
  end;

  LayoutHeaderControl;
  Invalidate;
end;

procedure TPageControl.SetHeaderControlWidth(AValue: Integer);
begin
  if AValue < 0 then
  begin
    AValue := 0;
  end;

  if FHeaderControlWidth = AValue then
  begin
    Exit;
  end;

  FHeaderControlWidth := AValue;

  LayoutHeaderControl;
  Invalidate;
end;

procedure TPageControl.LayoutHeaderControl;
begin
  if not Assigned(FHeaderControl) or (csDestroying in ComponentState) then
  begin
    Exit;
  end;

  { 탭 줄이 없으면 앉힐 자리도 없다.
    주의: 세로 띠에서도 감춘다 — 탭 줄은 그림이라 돌려 그리지만 실제 컨트롤은 돌릴 수 없다. 띠 두께
      (한 행 높이)만 한 폭에 세워 앉히면 검색 상자 따위는 쓸 수 없는 모양이 된다. }
  if (FTabOptions.FStyle = tsNone) or IsVerticalTabBar then
  begin
    FHeaderControl.Visible := False;

    Exit;
  end;

  { 주의: <b>탭이 끝나는 곳</b>부터가 남은 자리다 — [+] 단추까지 지나서 잡는다. }
  var LLeft := GetTabsAreaRight;

  if HasAddButton then
  begin
    Inc(LLeft, Sc(BTN_DIAM + 4));
  end;

  Inc(LLeft, Sc(BTN_GAP));

  { 오른쪽 끝은 도구모음 아이템이 시작하기 <b>전</b>이다. 우리가 미리 뗀 몫
    (GetHeaderControlAreaWidth)은 그 안에 들어 있으므로 도로 더해 준다. }
  var LRight := Width - GetToolbarAreaWidth + GetHeaderControlAreaWidth - Sc(BTN_GAP);

  var LAvail := LRight - LLeft;

  if LAvail <= 0 then
  begin
    { 자리가 없다 — 감춘다. 주의: 0 폭으로 두면 <b>보이지 않는 컨트롤이 포커스를 먹어</b>
      Tab 키가 허공으로 간다. }
    FHeaderControl.Visible := False;

    Exit;
  end;

  var LW := LAvail;

  if FHeaderControlWidth > 0 then
  begin
    LW := System.Math.Min(LAvail, Sc(FHeaderControlWidth));
  end;

  { 한 행 높이 안에 세로 가운데. 주의: 멀티라인이면 <b>첫 행</b>이다 — 아래 행은 탭이 계속
    늘어나는 자리라 컨트롤을 두면 자리가 오락가락한다. }
  var LRowH := GetTabRowHeight;
  var LH := System.Math.Min(FHeaderControl.Height, LRowH);

  if LH <= 0 then
  begin
    LH := LRowH;
  end;

  var LTop := 0;

  if FTabOptions.FPosition = tpBottom then
  begin
    LTop := Height - GetTabBarHeight;
  end;

  Inc(LTop, (LRowH - LH) div 2);

  var LBounds := Rect(LRight - LW, LTop, LRight, LTop + LH);

  { 주의: <b>달라졌을 때만 앉힌다</b> — 이 함수는 <c>Paint</c> 에서도 불린다(탭이 늘고 주는 것을
    통지받을 자리가 마땅치 않다). 매번 <c>SetBounds</c> 를 걸면 그것이 다시 <c>Invalidate</c>
    를 불러 <b>그리기가 끝나지 않는다</b>. }
  if not FHeaderControl.Visible then
  begin
    FHeaderControl.Visible := True;
  end;

  if FHeaderControl.BoundsRect <> LBounds then
  begin
    FHeaderControl.BoundsRect := LBounds;
  end;
end;

procedure TPageControl.Resize;
begin
  inherited;

  { 조상의 생성자가 크기를 정하는 중 }
  if FTabs = nil then
    Exit;

  // 크기 변경(최초 표시 포함) 시 활성 탭이 잘리지 않도록 스크롤을 다시 맞춘다.
  EnsureTabVisible(FActiveTabIndex);
  LayoutHeaderControl;
  Invalidate;
end;

function TPageControl.IsColorStored: Boolean;
begin
  var LChosen: TColor;
  Result := ChosenColor(LChosen);
end;

procedure TPageControl.ThemeChanged;
var
  I: Integer;
begin
  var LChosen: TColor;
  if not ChosenColor(LChosen) then
  begin
    GiveColor(Theme('bg'));
  end;

  for I := 0 to FTabs.Count - 1 do
    FTabs[I].ThemeChanged;

  Invalidate;
  inherited;
end;

function TPageControl.UIATabBarRect(AIndex: Integer): TRect;
begin
  Result := TRect.Empty;
  if (AIndex < 0) or (AIndex >= FTabs.Count) then
  begin
    Exit;
  end;

  var LLeft := GetTabScreenLeft(AIndex);
  var LWidth := GetTabWidth(AIndex);
  var LBarHeight := GetTabBarHeight;
  var LTop := 0;
  if GetTabPosition = tpBottom then
  begin
    LTop := Height - LBarHeight;
  end;

  Result := Rect(LLeft, LTop, LLeft + LWidth, LTop + LBarHeight);
end;

function TPageControl.UIATabScreenRect(AIndex: Integer): TRect;
begin
  Result := TabBarRectToClient(UIATabBarRect(AIndex));
end;

function TPageControl.UIARole: TUIARole;
begin
  Result := urTab;
end;

function TPageControl.UIAName: string;
begin
  Result := Hint;
  if Result = '' then
  begin
    Result := Name;
  end;
end;

function TPageControl.UIAValue: string;
begin
  // 활성 탭시트 캡션(선택 항목 프래그먼트의 Name 과 동일 텍스트).
  if (FActiveTabIndex >= 0) and (FActiveTabIndex < FTabs.Count) then
  begin
    Result := FTabs[FActiveTabIndex].Caption;
  end
  else
  begin
    Result := '';
  end;
end;

function TPageControl.UIASelectionKey: NativeInt;
begin
  Result := FActiveTabIndex;
end;

function TPageControl.UIAPatterns: TUIAPatterns;
begin
  Result := [upSelection];
end;

function TPageControl.UIAEnabled: Boolean;
begin
  Result := Enabled;
end;

procedure TPageControl.UIAInvoke;
begin
  // 페이지 컨트롤 루트는 Invoke 대상 아님(no-op).
end;

function TPageControl.UIAToggleState: TUIAToggle;
begin
  Result := utOff;
end;

procedure TPageControl.UIAToggle;
begin
  // no-op.
end;

function TPageControl.UIAReadOnly: Boolean;
begin
  Result := True;
end;

procedure TPageControl.UIASetValue(const AValue: string);
begin
  // no-op.
end;

function TPageControl.UIAElements: TUIAElements;
var
  LList: TList<TUIAElement>;
begin
  Result := nil;
  if FTabs.Count = 0 then
  begin
    Exit;
  end;

  LList := TList<TUIAElement>.Create;
  try
    for var I := 0 to FTabs.Count - 1 do
    begin
      var LBarRect := UIATabBarRect(I);
      var LClientRect := TabBarRectToClient(LBarRect);
      var LTopLeft := ClientToScreen(LClientRect.TopLeft);
      var LBotRight := ClientToScreen(LClientRect.BottomRight);

      var LElement := Default(TUIAElement);
      LElement.Id := I;
      LElement.Role := urTabItem;
      LElement.Name := FTabs[I].Caption;
      LElement.Value := '';
      LElement.Bounds := TRect.Create(LTopLeft.X, LTopLeft.Y, LBotRight.X, LBotRight.Y);
      LElement.Patterns := [upSelectionItem, upInvoke];
      LElement.Row := -1;
      LElement.Col := -1;
      LElement.Selected := (I = FActiveTabIndex);
      LElement.Enabled := FTabs[I].Enabled;
      LElement.Level := -1;
      LElement.ParentId := -1;

      LList.Add(LElement);

      { 닫기 버튼이 화면에 보이는 탭에는 UIA 자식 버튼도 노출한다 — 자동화/스크린리더가
        탭을 닫을 수 있게 한다(UIA 표준에 탭 닫기 패턴이 없어 닫기 버튼 자식으로 표현).
        닫기 버튼이 없는 스타일(tsCompact 등)은 자식도 없어 화면과 일치한다. }
      if ShouldShowCloseButton(I) then
      begin
        { 렌더·맞히기와 같은 산식(CloseBtnRectIn) — 화면 리더가 짚는 자리와 실제로
          눌리는 자리가 갈리지 않게 한다. }
        var LBtnClient := TabBarRectToClient(CloseBtnHitRectIn(LBarRect));
        var LBtnTL := ClientToScreen(LBtnClient.TopLeft);
        var LBtnBR := ClientToScreen(LBtnClient.BottomRight);

        var LCloseBtn := Default(TUIAElement);
        LCloseBtn.Id := UIA_CLOSE_ID_BASE + I;
        LCloseBtn.Role := urButton;
        LCloseBtn.Name := SLangDef('tab.close', '닫기');
        LCloseBtn.Value := '';
        LCloseBtn.Bounds := TRect.Create(LBtnTL.X, LBtnTL.Y, LBtnBR.X, LBtnBR.Y);
        LCloseBtn.Patterns := [upInvoke];
        LCloseBtn.Row := -1;
        LCloseBtn.Col := -1;
        LCloseBtn.Selected := False;
        LCloseBtn.Enabled := True;
        LCloseBtn.Level := -1;
        LCloseBtn.ParentId := I;   // 탭 아이템의 자식

        LList.Add(LCloseBtn);
      end;
    end;

    Result := LList.ToArray;
  finally
    LList.Free;
  end;
end;

procedure TPageControl.UIAElementInvoke(const AId: Integer);
begin
  { 닫기 버튼 자식 요소면 해당 탭을 닫는다. 그 외에는 탭 아이템 → 활성화. }
  if AId >= UIA_CLOSE_ID_BASE then
  begin
    CloseTab(AId - UIA_CLOSE_ID_BASE);
    Exit;
  end;

  // 탭시트 활성화: ActiveTabIndex 설정과 동일(탭은 클릭 즉시 전환).
  ChooseTab(AId);
end;

procedure TPageControl.UIAElementSelect(const AId: Integer);
begin
  ChooseTab(AId);
end;

procedure TPageControl.UIAElementExpand(const AId: Integer; AExpand: Boolean);
begin
  // 탭시트 항목은 확장/축소 개념 없음(no-op).
end;

function TPageControl.UIASelected: Boolean;
begin
  // 페이지 컨트롤 루트는 선택 항목형 컨트롤 아님(Selection 컨테이너).
  Result := False;
end;

procedure TPageControl.UIASelectSelf;
begin
  // no-op.
end;

procedure TPageControl.UIAElementToggle(const AId: Integer);
begin
  // 탭시트 항목은 체크 토글 개념 없음(no-op).
end;

function TPageControl.UIARange: TUIARange;
begin
  // 페이지 컨트롤은 RangeValue 패턴 미지원(Selection 패턴 사용) — 기본값(전부 0) 반환.
  Result := Default(TUIARange);
end;

procedure TPageControl.UIARangeSetValue(const AValue: Double);
begin
  // no-op.
end;

function TPageControl.UIAExpanded: Boolean;
begin
  // ExpandCollapse 패턴 미지원(no-op).
  Result := False;
end;

procedure TPageControl.UIAExpandSelf(const AExpand: Boolean);
begin
  // no-op.
end;

{$ENDREGION}

{$REGION 'TToolbarItem (Action)'}
function TToolbarItem.GetAction: TBasicAction;
begin
  Result := ItemGetAction(FActionLink);
end;

procedure TToolbarItem.SetAction(AValue: TBasicAction);
begin
  SetItemAction(FActionLink, Self, AValue, ActionChanged, ActionShownOn);
end;

{ 유휴 갱신이 묻는 자리 — 보이지 않으면 nil }
function TToolbarItem.ActionShownOn: TControl;
begin
  Result := if (Collection <> nil) and (Collection.Owner is TControl) then TControl(Collection.Owner) else nil;
end;

procedure TToolbarItem.ActionChanged;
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
end;

procedure TToolbarItem.InvokeClick;
begin
  DispatchItemClick(FActionLink, Self, FOnClick);
end;

destructor TToolbarItem.Destroy;
begin
  FreeAndNil(FActionLink);

  inherited;
end;
{$ENDREGION}

function TPageTabSheet.AutomationKind: TAutomationKind;
begin
  Result := akPane;
end;

initialization
  { 폼 파일에서 클래스 이름으로 찾도록(GetClass) 등록한다 - Vcl.Labels 의 주석 참고. }
  RegisterClasses([TPageControl, TPageTabSheet]);

end.
