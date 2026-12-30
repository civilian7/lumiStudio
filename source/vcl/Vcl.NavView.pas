/// <summary>
///   Side navigation control. "Current position" based menu navigation meant to replace TTreeView.
///   Renders a declarative item model (<see cref="TNavItem"/>) with D2D, and offers section folding, badges, inline
///   search, Compact, intelligent scroll and its own resizing as option properties.
/// </summary>
unit Vcl.NavView;

interface

{$REGION 'uses'}
uses
  Vcl.ActionTargets,
  System.UITypes,
  System.SysUtils,
  System.Classes,
  System.Generics.Collections,
  System.Types,
  Winapi.Messages,
  Vcl.WinControls,
  Vcl.PropertyTypes,
  Vcl.AnimTypes,
  Vcl.Animate,
  Vcl.AnimEngine,   // TAnimHandle: holds the scroll transition track
  Vcl.Bar,
  Vcl.MenuManager,
  Vcl.Canvas,
  Vcl.Direct2D,
  Vcl.ImgList,
  System.Json,
  Vcl.ScrollBarRenderer,
  Vcl.ScrollControl,
  Vcl.WinXCtrls,
  Vcl.UIAProvider,
  Vcl.Controls,
  Vcl.Color,
  Vcl.Themes;          { TDensity: default value of Density (cdCompact) }
{$ENDREGION}

resourcestring
  SNavViewLoadFromJsonRootNotObject = 'LoadFromJSON: 최상위 JSON 이 객체가 아닙니다.';
  SNavViewLayoutJsonReadFailedFormat = '내비게이션 배치 JSON 을 읽지 못했습니다: %s';
  SNavViewExpandCaption = '확장';
  SNavViewCollapseCaption = '축소';

type
  /// <summary>Domain exception thrown by <see cref="TNavView.LoadFromJSON"/> when the input JSON is invalid (e.g. the
  ///   top level is not an object).</summary>
  ENavViewError = class(Exception);

  /// <summary>Corner shape of the navigation header background.</summary>
  TNavHeaderShape = (
    nhsSquare,     // Square-cornered rectangle
    nhsRoundTop    // Rounds the top left and right with Border.CornerRadius
  );

  /// <summary>Kind of side navigation item.</summary>
  TNavItemKind = (
    nikItem,           // Ordinary item (icon + label + badge, may have children)
    nikGroupHeader,    // Section header (not clickable, collapses/expands)
    nikSeparator       // Separator
  );

  /// <summary>Helper converting between <see cref="TNavItemKind"/> and JSON strings ("item"/"group"/"separator").
  ///   Used by <see cref="TNavView.LoadFromJSON"/>.</summary>
  TNavItemKindHelper = record helper for TNavItemKind
    /// <summary>Converts an item kind to a JSON string ("item"/"group"/"separator").</summary>
    function ToString: string;
    /// <summary>Converts a JSON string to an item kind (case-insensitive). "group" to nikGroupHeader, "separator" to
    ///   nikSeparator; anything else (including empty or unmatched) returns the default nikItem.</summary>
    class function FromString(const AStr: string): TNavItemKind; static;
  end;

  /// <summary>Display mode of the whole side navigation (expanded / icons only / hidden-flyout).</summary>
  TNavDisplayMode = (
    nvmExpanded,
    nvmCompact,
    nvmMinimal
  );

  /// <summary>
  ///   Declarative value record for building <see cref="TNavItem"/> directly as a literal array in code.
  ///   Passed as an array to <see cref="TNavView.SetItems"/>/<see cref="TNavView.SetFooterItems"/>, it is recursively
  ///   converted into a <see cref="TNavItem"/> tree (and one level of children through <see cref="SubItems"/>).
  ///   <c>Warning</c>: there is a trap: zero-initializing the value record (e.g. <c>var LDef: TNavItemDef;</c>) makes
  ///   both <see cref="Enabled"/> and <see cref="Visible"/> False. Rather than filling literals by hand, create it
  ///   through the factory functions <see cref="NavGroup"/>/<see cref="NavItem"/>/<see cref="NavSeparator"/> (they
  ///   guarantee True defaults for both).
  /// </summary>
  TNavItemDef = record
    /// <summary>Item kind (ordinary item / section header / separator).</summary>
    Kind: TNavItemKind;
    /// <summary>Selection and identifier. The value <see cref="TNavView.SelectedKey"/> points to.</summary>
    Key: string;
    /// <summary>Item label text.</summary>
    Caption: string;
    /// <summary>Item icon name.</summary>
    IconName: string;
    /// <summary>Count/status text (e.g. notification count). An empty string shows no badge.</summary>
    Badge: string;
    /// <summary>Shortcut text (e.g. <c>Ctrl+F2</c>). Shown dimmed at the right of the line as in menus: it does not bind
/// the key.</summary>
    Shortcut: string;
    /// <summary>Whether the item is enabled. If False, clicking and selection are disabled.</summary>
    Enabled: Boolean;
    /// <summary>Whether the item is visible.</summary>
    Visible: Boolean;
    /// <summary>Collapsed state (default False = expanded). If <see cref="Kind"/> is nikGroupHeader it means the section
/// is collapsed.</summary>
    Collapsed: Boolean;
    /// <summary>List of child item definitions (one level inline/flyout). <see cref="TNavView.SetItems"/> converts
    ///   them recursively to build <see cref="TNavItem.SubItems"/>.</summary>
    SubItems: TArray<TNavItemDef>;
    /// <summary>User integer data (VCL convention). <see cref="TNavView.DefToItem"/> moves it as is to
    ///   <see cref="TNavItem.Tag"/>.</summary>
    Tag: Integer;
    /// <summary>User JSON data (non-owning reference). When <see cref="TNavView.DefToItem"/> assigns it to
    ///   <see cref="TNavItem.UserData"/>, that setter clones it, so ownership and freeing of the original object held
    ///   here stay with the caller.</summary>
    UserData: TJsonObject;
  end;

  TNavItems = class;

  /// <summary>
  ///   One side navigation item (or section header/separator). Owned by the control
  ///   (<see cref="TNavView.Items"/> / <see cref="TNavView.FooterItems"/>), with a lifetime like a tree node.
  ///   <see cref="SubItems"/> forms a one-level inline/flyout submenu.
  /// </summary>
  TNavItem = class(TCollectionItem)
  private
    FBadge: string;
    FShortcut: string;
    FCaption: string;
    FCollapsed: Boolean;
    FEnabled: Boolean;
    FIconName: string;
    FImageIndex: Integer;
    FKey: string;
    FKind: TNavItemKind;
    FMenuId: string;
    FSubItems: TNavItems;
    FTag: Integer;
    FUserData: TJsonObject;
    FVisible: Boolean;
    procedure SetBadge(const AValue: string);
    procedure SetShortcut(const AValue: string);
    procedure SetCaption(const AValue: string);
    procedure SetCollapsed(AValue: Boolean);
    procedure SetEnabled(AValue: Boolean);
    procedure SetIconName(const AValue: string);
    procedure SetImageIndex(AValue: Integer);
    procedure SetKey(const AValue: string);
    procedure SetKind(AValue: TNavItemKind);
    procedure SetSubItems(AValue: TNavItems);
    procedure SetUserData(const AValue: TJsonObject);
    procedure SetVisible(AValue: Boolean);
  protected
    function  GetDisplayName: string; override;
  public
    /// <summary>Creates the item with defaults (Enabled=True, Visible=True) and initializes the child list.</summary>
    constructor Create(ACollection: TCollection); override;
    /// <summary>Frees the child list (and its items) and the <see cref="UserData"/> clone, then destroys the
    ///   instance.</summary>
    destructor Destroy; override;

    /// <summary>Adds a child item below this item (one level inline/flyout).</summary>
    /// <param name="AKey">Selection and identifier of the child item.</param>
    /// <param name="ACaption">Child item label.</param>
    /// <param name="AIcon">Child item icon name (optional, default empty string).</param>
    /// <returns>The added child item.</returns>
    function AddSub(const AKey, ACaption: string; const AIcon: string = ''): TNavItem;

    /// <summary>User JSON data. <c>Cloned when set, so the item owns it independently</c>, and freed with the item. Do not
    ///   <c>Free</c> the reference read back: ownership is always with this item.</summary>
    /// <remarks>Warning: a JSON object cannot be put in the <c>.dfm</c>, so it is not published.</remarks>
    property UserData: TJsonObject read FUserData write SetUserData;
  published
    /// <summary>Count/status text (e.g. notification count). An empty string shows no badge.</summary>
    property Badge: string read FBadge write SetBadge;
    /// <summary>Shortcut text (e.g. <c>Ctrl+F2</c>). Shown dimmed at the right of the line as in menus: it does not bind
/// the key (the command holds the key).</summary>
    property Shortcut: string read FShortcut write SetShortcut;
    /// <summary>Item label text.</summary>
    property Caption: string read FCaption write SetCaption;
    /// <summary>Collapsed state (default False = expanded). For <see cref="Kind"/> nikGroupHeader, the section is
    ///   collapsed; for a nikItem with children, whether the child list is open or closed.</summary>
    property Collapsed: Boolean read FCollapsed write SetCollapsed default False;
    /// <summary>Whether the item is enabled. If False, clicking and selection are disabled.</summary>
    property Enabled: Boolean read FEnabled write SetEnabled default True;
    /// <summary>Item icon name (SVG registry key). <see cref="ImageIndex"/> takes precedence.</summary>
    property IconName: string read FIconName write SetIconName;
    /// <summary>
    ///   Icon index in <see cref="TNavView.Images"/>. With -1 (default), <see cref="IconName"/> is used.
    /// </summary>
    property ImageIndex: Integer read FImageIndex write SetImageIndex default -1;
    /// <summary>Selection and identifier. The value <see cref="TNavView.SelectedKey"/> points to.</summary>
    property Key: string read FKey write SetKey;
    /// <summary>Item kind (ordinary item / section header / separator).</summary>
    property Kind: TNavItemKind read FKind write SetKind default nikItem;
    /// <summary>
    ///   Menu information identifier. If not empty, when this item is clicked the <c>menu information</c> is passed to
    ///   the handler through <c>TMenuManager.Instance.Click(MenuId, this item)</c>. It is the same value as <c>id</c> in
    ///   the menu JSON (<see cref="Key"/> is used separately as the selection identifier).
    /// </summary>
    property MenuId: string read FMenuId write FMenuId;
    /// <summary>List of child items (one level inline/flyout). The control owns and frees them.</summary>
    property SubItems: TNavItems read FSubItems write SetSubItems;
    /// <summary>User integer data (VCL convention). The control does not interpret it and the caller uses it
/// freely.</summary>
    property Tag: Integer read FTag write FTag default 0;
    /// <summary>Whether the item is visible.</summary>
    property Visible: Boolean read FVisible write SetVisible default True;
  end;

  /// <summary>
  ///   Collection of <see cref="TNavItem"/>. Items can be created and edited in the form designer.
  /// </summary>
  TNavItems = class(TControlOwnedCollection)
  protected
    { Warning: connects the <c>Changed</c> that items call to an actual repaint.
      Without this override, changing an item value in code left the screen as it was, because the default
      implementation of <c>TCollection.Update</c> is empty. }
    procedure Update(AItem: TCollectionItem); override;
  public
    { Warning: the default enumerator of TCollection gives TCollectionItem: to use for-in, an enumerator carrying the type
      is needed. }
    type
      TEnumerator = record
      private
        FCollection: TNavItems;
        FIndex: Integer;
        function  GetCurrent: TNavItem;
      public
        function  MoveNext: Boolean;
        /// <summary>Current item.</summary>
        property Current: TNavItem read GetCurrent;
      end;
  private
    function  GetItem(AIndex: Integer): TNavItem;
    procedure SetItem(AIndex: Integer; AValue: TNavItem);
  public
    constructor Create(AOwner: TPersistent);
    /// <summary>Adds an empty item.</summary>
    function  Add: TNavItem;
    /// <summary>Supports for-in iteration.</summary>
    function  GetEnumerator: TEnumerator;
    /// <summary>Accesses an item by index.</summary>
    property Items[AIndex: Integer]: TNavItem read GetItem write SetItem; default;
  end;

  /// <summary>Common signature of item events (selection, click, group/child toggle).</summary>
  /// <param name="ASender">Control that raised the event (TNavView).</param>
  /// <param name="AItem">Item the event is about.</param>
  TNavItemEvent = procedure(ASender: TObject; AItem: TNavItem) of object;

  /// <summary>
  ///   One flattened display row (item reference + computed position/height). <see cref="TNavView.Rebuild"/>
  ///   creates them and <see cref="TNavView.Paint"/> iterates them as is.
  /// </summary>
  TNavVisualRow = record
    /// <summary>Item this row shows (group header, separator or ordinary item). Owned by the control
/// (Items/FooterItems).</summary>
    Item: TNavItem;
    /// <summary>Row top Y in content coordinates (scroll offset not applied, device px at the current PPI).</summary>
    Y: Integer;
    /// <summary>Row height (device px at the current PPI). Differs for items, group headers and separators.</summary>
    H: Integer;
    /// <summary>Indentation depth (0=top, 1=child item). The animation (<see cref="TNavView.ComputeAnimBlock"/>) and
    ///   UIA (ParentId) depend on this value, so do not change it to adjust render indentation: use
    ///   <see cref="Indent"/> for render indentation.</summary>
    Depth: Integer;
    /// <summary>Render-only indentation level. Group header=0; top items/separators inside a section (from after a group
    ///   header to before the next one)=1 (their children=2); top items outside sections=<see cref="Depth"/> as is
    ///   (their children=1). <see cref="TNavView.PaintItemRow"/> uses this value instead of <see cref="Depth"/> to
    ///   compute the X coordinates of icon, text and toggle.</summary>
    Indent: Integer;
  end;

  /// <summary>
  ///   Group property bundling the style of the navigation header (hamburger button + inline search box)
  ///   (derived from TProperty). Same pattern as Title/Footer/Description of TContentPanel, grouped in the Object
  ///   Inspector as Header.BgColor / Header.Height / ...
  /// </summary>
  TNavHeader = class(TProperty)
  strict private
    FBgColor: TColor;
    FDividerColor: TColor;
    FHeight: Integer;
    FIconColor: TColor;
    FIconName: string;
    FShape: TNavHeaderShape;
    FShowDivider: Boolean;
    FShowHamburger: Boolean;

    procedure SetBgColor(const AValue: TColor);
    procedure SetDividerColor(const AValue: TColor);
    procedure SetHeight(const AValue: Integer);
    procedure SetIconColor(const AValue: TColor);
    procedure SetIconName(const AValue: string);
    procedure SetShape(const AValue: TNavHeaderShape);
    procedure SetShowDivider(const AValue: Boolean);
    procedure SetShowHamburger(const AValue: Boolean);
  public
    constructor Create(AOwner: TPersistent = nil); reintroduce;
    procedure Assign(ASource: TPersistent); override;
  published
    /// <summary>Header background color. With clNone, falls back to Theme('nav.bg').</summary>
    property BgColor: TColor read FBgColor write SetBgColor default clNone;
    /// <summary>Color of the separator at the header bottom. With clNone, falls back to Theme('border.subtle').</summary>
    property DividerColor: TColor read FDividerColor write SetDividerColor default clNone;
    /// <summary>Header height (logical value at 96DPI). 0 uses the default (NAV_HEADER_HEIGHT). Default 0.</summary>
    property Height: Integer read FHeight write SetHeight default 0;
    /// <summary>Hamburger icon color. With clNone, falls back to Theme('nav.item.fg').</summary>
    property IconColor: TColor read FIconColor write SetIconColor default clNone;
    /// <summary>SVG icon name for the hamburger button. An empty string means 'menu'.</summary>
    property IconName: string read FIconName write SetIconName;
    /// <summary>Header background corner shape. With nhsRoundTop the top left and right are filled rounded with
    ///   Border.CornerRadius. Default nhsRoundTop.</summary>
    property Shape: TNavHeaderShape read FShape write SetShape default nhsRoundTop;
    /// <summary>Whether to show the separator at the header bottom. Default True.</summary>
    property ShowDivider: Boolean read FShowDivider write SetShowDivider default True;
    /// <summary>Whether to show the left hamburger (Compact toggle) button. Default True.</summary>
    property ShowHamburger: Boolean read FShowHamburger write SetShowHamburger default True;
  end;

  /// <summary>
  ///   Side navigation control. Inherits TScrollControl and gets the scroll, theme, D2D canvas and UIA skeleton as is.
  ///   Unlike TTreeView's "node selection", it has navigation semantics that keep the "current position"
  ///   (SelectedKey).
  /// </summary>
  [ComponentPlatforms(pfidWindows)]
  TNavView = class(TScrollControl, IAccessibleControl, IViewTarget)
  private
    FActiveFlyoutPopup: TObject;  // The child flyout popup (TPopupControl) open now. nil=closed. Kept as TObject
                                   // because Vcl.PopupControl is only in the implementation uses
                                   // (to keep the interface small); cast at the point of use.
    FAnimateCollapse: Boolean;      // Whether to use the reveal animation when toggling a group/child (default True)
    FImagesLink: TImageListLink;  // Lifetime and notification management of the Images property (same pattern as other SC controls)
    FAnimBlockH: Integer;           // Whole height of the child block being animated (content coordinates, device px)
    FAnimBlockTop: Integer;         // Start Y of the child block being animated (content coordinates, device px)
    FAnimExpandedContentH: Integer; // "Expanded" whole content height at animation start (base of the content height tween)
    FAnimExpanding: Boolean;        // True=expanding (progress 0→1), False=collapsing (progress 1→0)
    FAnimIsGroupHeader: Boolean;    // Whether the animation target is a group header (if True, DoGroupToggle is raised in OnDone)
    FAnimItem: TNavItem;          // Item being animated now (non-owning reference). nil=no animation
    FAnimProgress: Single;          // Child block reveal progress (0=fully collapsed, 1=fully expanded)
    FCompactWidth: Integer;
    FIndent: Integer;
    FItemInset: Integer;
    FItemRadius: Integer;
    FContextMenu: TPopupMenu;  // Right-click context menu (created lazily, freed automatically with Owner=Self)
    FDisplayMode: TNavDisplayMode;
    FFlyoutAliveFlag: PBoolean;   // Stack survival flag to detect destruction of self during the ShowSubFlyout modal loop (nil=outside the loop)
    FFooterHeight: Integer;       // Whole height of the fixed bottom Footer strip (device px, sum of FVisualFooter row heights). Computed by Rebuild
    FFooterHoverIndex: Integer;   // Current hover row index in FVisualFooter (-1=none). Separate from the body's FHoverIndex
    FFooterItems: TNavItems;
    FHeader: TNavHeader;        // Header style group property (background/separator/icon/corner/height)
    FHeaderHeight: Integer;
    FHoverIndex: Integer;
    FItems: TNavItems;
    FMaxWidth: Integer;
    FMinWidth: Integer;
    FResizable: Boolean;
    FResizeStartWidth: Integer;
    FResizeStartX: Integer;
    FResizing: Boolean;
    FSavedWidth: Integer;
    FScrollAnim: TAnimHandle;
    FScrollFrom: Integer;
    FScrollTo: Integer;
    FScrollHoldTimerId: NativeUInt;
    FSearchBox: TSearchBox;      // Header inline search child control (created by DoAfterCreateWnd after the handle is created)
    FSearchMinChars: Integer;
    FSearchText: string;
    FSelectedKey: string;
    FShowAccentBar: Boolean;
    FShowHeader: Boolean;
    FShowScrollDownArrow: Boolean;
    FShowScrollUpArrow: Boolean;
    FShowSearch: Boolean;
    FVisual: TList<TNavVisualRow>;
    FKeyIndex: Integer;   // FVisual row that has keyboard focus (-1 = none)
    FVisualFooter: TList<TNavVisualRow>;  // Rows of the fixed bottom Footer strip (separate from scroll content). Y is strip-local (strip top=0)

    FOnDisplayModeChange: TNotifyEvent;
    FOnGroupToggle: TNavItemEvent;
    FOnItemClick: TNavItemEvent;
    FOnItemSelected: TNavItemEvent;
    FOnWidthChanged: TNotifyEvent;

    /// <summary>Whether the reveal animation can actually play: <see cref="AnimateCollapse"/>=True, the handle
    ///   allocated and not in DFM streaming (csLoading). If False, switches immediately.</summary>
    function  CanAnimateCollapse: Boolean;
    procedure CMCancelMode(var AMsg: TMessage); message CM_CANCELMODE;
    procedure CMMouseLeave(var AMsg: TMessage); message CM_MOUSELEAVE;
    /// <summary>Releases the active search filter (<see cref="FSearchText"/>): called in common when the search UI stops
    ///   being shown (entering Compact in <see cref="SetDisplayMode"/>, <see cref="SetShowSearch"/> to False,
    ///   <see cref="SetShowHeader"/> to False) to prevent a state where the filter stays on while only the means to
    ///   release it (the search box) disappears. If <see cref="FSearchText"/> is already empty, does nothing to avoid
    ///   an unnecessary <see cref="Rebuild"/>.</summary>
    procedure ClearSearchFilter;
    /// <summary>Computes the block height and start Y of the toggle target item (<see cref="FVisual"/>[AIndex]).
    ///   Branches by Kind: for nikGroupHeader, the rows belonging to that section (up to the next nikGroupHeader or
    ///   the end of the list: Footer is no longer mixed into <see cref="FVisual"/>, so no separate boundary handling
    ///   is needed); otherwise (nikItem with children), the run of child rows of greater Depth. The header and its
    ///   section items are all at Depth 0, so Depth comparison alone cannot distinguish a group header block.
    ///   Call it while <see cref="FVisual"/> is already in the (expanded) state including children.</summary>
    /// <param name="AIndex">Row index of the toggle target item in <see cref="FVisual"/>.</param>
    /// <param name="ABlockTop">Block start Y (content coordinates, device px).</param>
    /// <param name="ABlockH">Whole block height (device px). 0 if there are no target rows (all hidden etc.).</param>
    procedure ComputeAnimBlock(AIndex: Integer; out ABlockTop, ABlockH: Integer);
    /// <summary>Makes one <see cref="TNavItemDef"/> (and child items converted recursively from
    ///   <see cref="TNavItemDef.SubItems"/>) into a new <see cref="TNavItem"/> instance. Ownership passes to the
    ///   caller (if the returned instance is not added to a list, the caller must free it).</summary>
    /// <param name="ADef">Item definition to convert.</param>
    /// <returns>Converted item (with children filled). Kind/Key/Caption/IconName/Badge/Enabled/
    ///   Visible/Collapsed are all carried over.</returns>
    function  DefToItem(const ADef: TNavItemDef; ATarget: TNavItems): TNavItem;
    procedure SetFooterItemsColl(AValue: TNavItems);
    function  IsItemsStored: Boolean;
    function  IsFooterItemsStored: Boolean;
    procedure SetItemsColl(AValue: TNavItems);
    /// <summary><c>OnSearchKeyDown</c> callback of the header inline search child (<see cref="FSearchBox"/>): on Enter
    ///   while a filter is active, selects the first matching leaf item (wiring to keep the same user experience as
    ///   VK_RETURN in KeyDown).</summary>
    /// <param name="ASender"><see cref="FSearchBox"/> that raised the event.</param>
    /// <param name="AKey">Virtual key code (cleared to 0 after handling Enter).</param>
    /// <param name="AShift">Shift state pressed together (not used).</param>
    procedure DoSearchBoxKeyDown(ASender: TObject; var AKey: Word; AShift: TShiftState);
    /// <summary><c>OnTextChanged</c> callback of the header inline search child (<see cref="FSearchBox"/>): updates the
    ///   <see cref="FSearchText"/> cache and applies the filter again with <see cref="Rebuild"/>.</summary>
    /// <param name="AText">Debounced search text typed by the user.</param>
    procedure DoSearchTextChanged(const AText: string);
    ///   may be absent, so it is created lazily at the first toggle (after checking
    ///   <see cref="CanAnimateCollapse"/>).</summary>
    /// <summary>Walks the <see cref="FItems"/> tree by Key (recursively including each item's
    ///   <see cref="TNavItem.SubItems"/>) and finds the matching item. Used when the context menu maps the current
    ///   selection node (<see cref="FSelectedKey"/>) back to an item.</summary>
    /// <param name="AList">Item list to walk (the first call <see cref="FItems"/>, recursive calls its
    /// SubItems).</param>
    /// <param name="AKey">Key to find.</param>
    /// <returns>Matching item. nil if <paramref name="AKey"/> is empty or not found.</returns>
    function  FindItemByKey(AList: TNavItems; const AKey: string): TNavItem;
    /// <summary>Maps a UIA element Id (the value assigned by <see cref="UIAElements"/>) back to an item. The Id space is
    ///   0..<see cref="FVisual"/>.Count-1 for the body, followed by <see cref="FVisualFooter"/> order
    ///   (to keep UIA Id continuity after Footer was separated from <see cref="FVisual"/>).</summary>
    /// <param name="AId">UIA element Id.</param>
    /// <returns>Item of that Id. nil if out of range.</returns>
    function  ItemForUIAId(const AId: Integer): TNavItem;
    /// <summary>Recursively converts the JSON array parsed by <see cref="LoadFromJSON"/> (each element an item object)
    ///   into a <see cref="TNavItem"/> list and adds it to <paramref name="ATarget"/>. If an element has an
    ///   <c>items</c> array, fills <see cref="TNavItem.SubItems"/> by recursive call.</summary>
    /// <param name="AArr">JSON array to convert (each element a <c>TJsonObject</c>).</param>
    /// <param name="ATarget">Target list to add converted items to (<see cref="FItems"/>/
    ///   <see cref="FFooterItems"/>, or the parent item's <see cref="TNavItem.SubItems"/> on recursive calls).</param>
    procedure JsonToItems(AArr: TJsonArray; ATarget: TNavItems);
    /// <summary>If the continuous arrow-hover scroll timer is active, stops it and resets the timer ID to 0.</summary>
    procedure KillScrollHoldTimer;
    /// <summary>Updates the visibility and position of the header inline search child (<see cref="FSearchBox"/>) to the
    ///   current header state (<see cref="ShowSearch"/>/<see cref="ShowHeader"/>/<see cref="DisplayMode"/>).
    ///   Must be called at the end of every path affecting header layout (Resize/ChangeScale/SetShowSearch/DisplayMode
    ///   change etc.). Does nothing if <see cref="FSearchBox"/> is not yet created (before the handle).</summary>
    procedure LayoutSearchBox;
    /// <summary>Common logic shared by the <see cref="LoadFromJSON"/> overloads: reads an already parsed top-level JSON
    ///   object and replaces the top list (<see cref="FItems"/>) and bottom list (<see cref="FFooterItems"/>)
    ///   wholesale. Does not manage the lifetime of <paramref name="ADoc"/> (owned by the caller; this method does not
    ///   Free it). Parsing happens into temporary lists; only on success are the existing lists replaced atomically and
    ///   <see cref="Rebuild"/> called: if an exception occurs while parsing, the existing lists stay as they are (no
    ///   partial update).</summary>
    /// <param name="ADoc">Already parsed top-level JSON object. Does nothing if nil.</param>
    procedure LoadFromJsonObject(const ADoc: TJsonObject);
    /// <summary>Walks <paramref name="AList"/> (and each item's <see cref="TNavItem.SubItems"/>) recursively and sets
    ///   <see cref="TNavItem.Collapsed"/> of group headers and items with SubItems to
    ///   <paramref name="ACollapsed"/>. Internal helper shared by <see cref="ExpandAll"/>/<see cref="CollapseAll"/>:
    ///   the caller does Rebuild only once (avoids repeated calls during recursion).</summary>
    /// <param name="AList">Item list to walk.</param>
    /// <param name="ACollapsed">Collapsed state to set.</param>
    procedure SetAllCollapsed(AList: TNavItems; ACollapsed: Boolean);
    procedure SetAnimateCollapse(const AValue: Boolean);
    procedure SetCompactWidth(const AValue: Integer);
    procedure SetIndent(const AValue: Integer);
    procedure SetItemInset(const AValue: Integer);
    procedure SetItemRadius(const AValue: Integer);
    function  ItemFrame(AY, AHeight: Integer): TRect;
    procedure SetDisplayMode(const AValue: TNavDisplayMode);
    procedure SetMaxWidth(const AValue: Integer);
    procedure SetMinWidth(const AValue: Integer);
    procedure SetResizable(const AValue: Boolean);
    procedure SetSearchText(const AValue: string);
    procedure SetSelectedKey(const AValue: string);
    procedure SetShowAccentBar(const AValue: Boolean);
    /// <summary>Header group property change callback: a color change repaints, a height change updates the layout
/// too.</summary>
    procedure HeaderChanged(ASender: TObject);
    procedure SetHeader(const AValue: TNavHeader);
    procedure SetShowHeader(const AValue: Boolean);
    procedure SetShowSearch(const AValue: Boolean);
    /// <summary>Builds the right-click context menu (reuses <see cref="TPopupMenu"/>, held as
    ///   <see cref="FContextMenu"/> and rebuilt) around the current selection node (<see cref="FSelectedKey"/>) and
    ///   shows it at screen coordinates (<paramref name="AX"/>, <paramref name="AY"/> are client coordinates,
    ///   converted internally with <c>ClientToScreen</c>). If the selected node can collapse (a group header or an item
    ///   with SubItems), first adds a "접기"/"펼치기" item matching its state (toggled with
    ///   <see cref="ToggleItemCollapse"/>) + a separator, and always adds "모두 접기"/"모두 펼치기"
    ///   (<see cref="CollapseAll"/>/<see cref="ExpandAll"/>).</summary>
    /// <param name="AX">Right-click client X coordinate.</param>
    /// <param name="AY">Right-click client Y coordinate.</param>
    procedure ShowContextMenu(AX, AY: Integer);
    /// <summary>Starts the reveal animation on the child block (<see cref="FAnimBlockTop"/>/
    ///   <see cref="FAnimBlockH"/>) prepared by <see cref="ToggleItemCollapse"/>. If the child block height is 0
    ///   (all hidden etc.), settles at once without animation. A running animation is safely stopped first (no
    ///   callback) and then a new one starts (accepting the jump).</summary>
    /// <param name="AItem">Animation target item.</param>
    /// <param name="AIndex">Row index of <paramref name="AItem"/> in <see cref="FVisual"/>.</param>
    /// <param name="AExpanding">True=expanding (progress 0→1), False=collapsing (progress 1→0).</param>
    /// <param name="AIsGroupHeader">If True, raises <see cref="DoGroupToggle"/> when collapsing completes.</param>
    procedure StartCollapseAnim(AItem: TNavItem; AIndex: Integer; AExpanding, AIsGroupHeader: Boolean);
    /// <summary>Starts the smooth scroll animation started by a scroll arrow click toward the target position. Stops a
    ///   running continuous hover scroll timer.</summary>
    /// <param name="ATargetTop">Target <see cref="TScrollControl.ScrollTop"/> (clamped if out of range).</param>
    procedure StartScrollAnim(ATargetTop: Integer);
    /// <summary>Starts the continuous arrow-hover scroll timer (ignored if already running in the same
/// direction).</summary>
    /// <param name="ATimerId">Timer ID indicating the direction (<c>NAV_TIMER_HOLD_UP</c>/<c>NAV_TIMER_HOLD_DOWN</c>).</param>
    procedure StartScrollHold(ATimerId: NativeUInt);
    /// <summary>Toggles the collapsed state of a group header or item with children. With
    ///   <see cref="CanAnimateCollapse"/>, switches with the child block reveal animation
    ///   (<see cref="StartCollapseAnim"/>), otherwise with an immediate Rebuild. Expanding applies
    ///   <see cref="TNavItem.Collapsed"/> False at once (and for a group header raises <see cref="DoGroupToggle"/> at
    ///   once); collapsing sets True when the animation completes (OnDone).</summary>
    /// <param name="AItem">Item to toggle (group header or nikItem with children).</param>
    /// <param name="AIndex">Row index of <paramref name="AItem"/> in <see cref="FVisual"/> (as of the call: rows before
    ///   the toggled item do not change, so it stays valid after the expand Rebuild).</param>
    /// <param name="AIsGroupHeader">If True, raises <see cref="DoGroupToggle"/> when collapsing settles
    ///   (toggling the child list of a nikItem with children does not call this dispatcher).</param>
    procedure ToggleItemCollapse(AItem: TNavItem; AIndex: Integer; AIsGroupHeader: Boolean);
    /// <summary>While animating (<see cref="FAnimItem"/>&lt;&gt;nil), tweens the whole content height with the current
    ///   <see cref="FAnimProgress"/> and applies it with <see cref="TScrollControl.SetContentSize"/>, so that the
    ///   scroll bar/arrows grow only as much as the child block is revealed.</summary>
    procedure UpdateAnimContentSize;
    /// <summary>Draws the item icon: ImageIndex (Images) if present, otherwise IconName.</summary>
    procedure DrawItemIcon(AItem: TNavItem; AD2D: TD2DCanvas;
      AX, AY, ASize: Integer; AColor: TColor);
    function  GetImages: TImageList;
    procedure SetImages(AValue: TImageList);
    procedure WMCaptureChanged(var AMsg: TMessage); message WM_CAPTURECHANGED;
    procedure WMGetDlgCode(var AMsg: TWMGetDlgCode); message WM_GETDLGCODE;
    /// <summary>Moves keyboard focus to a <c>selectable</c> row in the <c>ADelta</c> direction.</summary>
    /// <param name="ADelta">+1 next, -1 previous, 0 re-takes the current place.</param>
    { ADelta 0: only takes the place without selecting (when receiving focus) }
    procedure MoveKeyIndex(ADelta: Integer);
    /// <summary>Whether the row can be selected with the keyboard (excluding separators and disabled).</summary>
    /// <param name="AIndex"><c>FVisual</c> row index.</param>
    /// <returns>True if selectable.</returns>
    function  KeyRowSelectable(AIndex: Integer): Boolean;
    /// <summary>Whether it is a line with nothing to press: separators, and group headers in Compact (drawn as just a line
/// with no name or arrow).</summary>
    /// <param name="AItem">Item to check.</param>
    /// <returns>True if it is not a target of mouse, keyboard or UIA.</returns>
    function  IsRule(AItem: TNavItem): Boolean;
    procedure WMSetCursor(var AMsg: TWMSetCursor); message WM_SETCURSOR;
    procedure WMTimer(var AMsg: TWMTimer); message WM_TIMER;
  protected
    /// <summary>The item at that point while designing.</summary>
    function  DesignItemAt(AX, AY: Integer): TPersistent; override;
    /// <summary>
    ///   Moves between, expands and selects items with the keyboard.
    /// </summary>
    /// <remarks>
    ///   Warning: <c>it must be reachable by keyboard</c>: as long as items appear in the accessibility tree (UIA),
    ///   there must be a way to operate them. Navigation is the app's <c>main means of moving</c>, so if it is blocked
    ///   here a keyboard-only user cannot move between screens.
    ///   <para>The rules follow the tree convention: Up/Down move between visible items, Right/Left expand and
    ///   collapse, Enter/Space select.</para>
    /// </remarks>
    procedure KeyDown(var Key: Word; Shift: TShiftState); override;
    procedure DoEnter; override;
    procedure DoExit; override;

    /// <summary>Walks a single list (Items or FooterItems) and appends display rows to <paramref name="ATarget"/>.
    ///   Items under a collapsed section (nikGroupHeader with <see cref="TNavItem.Collapsed"/>=True) are excluded,
    ///   and children of open (not collapsed) items are appended at depth 1. Footer (called with <paramref
    ///   name="AApplyFilter"/>=False) must always show fully regardless of the search filter and reveal animation, so
    ///   in that case <see cref="FSearchText"/>/<see cref="IsFilterActive"/> are ignored (only section folding by
    ///   Collapsed still applies; Footer has no group headers in practice but behaves consistently if it does).</summary>
    /// <param name="AList">Item list to walk (Items or FooterItems).</param>
    /// <param name="AY">Cumulative Y offset (continues from the value before the call and returns increased by the
    ///   added row heights).</param>
    /// <param name="ATarget">Target list to add rows to: <see cref="FVisual"/> for the body,
    ///   <see cref="FVisualFooter"/> for Footer.</param>
    /// <param name="AApplyFilter">If True, applies the search filter when <see cref="IsFilterActive"/>.
    ///   Footer calls always pass False.</param>
    procedure AppendVisualList(AList: TNavItems; var AY: Integer; ATarget: TList<TNavVisualRow>; AApplyFilter: Boolean); virtual;
    /// <summary>Makes one item into a display row, adds it to <paramref name="ATarget"/> and advances
    ///   <paramref name="AY"/> by the row height.</summary>
    /// <param name="AItem">Item to make into a display row.</param>
    /// <param name="ADepth">Indentation depth (0=top, 1=child item). Animation/UIA contract: see
    /// <see cref="TNavVisualRow.Depth"/>.</param>
    /// <param name="AIndent">Render-only indentation level. See <see cref="TNavVisualRow.Indent"/>.</param>
    /// <param name="AY">Cumulative Y offset (passed by reference, increased by the row height).</param>
    /// <param name="ATarget">Target list to add rows to: <see cref="FVisual"/> for the body,
    ///   <see cref="FVisualFooter"/> for Footer.</param>
    procedure AppendVisualRow(AItem: TNavItem; ADepth, AIndent: Integer; var AY: Integer; ATarget: TList<TNavVisualRow>); virtual;
    /// <summary>On DPI scale change, recalculates its own px metrics (header height, saved width) at the new
/// scale.</summary>
    /// <param name="M">New scale numerator.</param>
    /// <param name="D">New scale denominator.</param>
    /// <param name="isDpiChange">Whether the call is from an actual DPI change (moving monitors etc.).</param>
    procedure ChangeScale(M, D: Integer; isDpiChange: Boolean); override;
    /// <summary>Called right after the handle is created (the time to create child controls that need a window handle).
    ///   Creates the header inline search child (<see cref="FSearchBox"/>) here: sets <c>Parent</c> first right after
    ///   <c>Create</c>, wires the text change and key input callbacks, then sets the initial visibility/position with
    ///   <see cref="LayoutSearchBox"/>.</summary>
    procedure DoAfterCreateWnd; override;
    /// <summary>Called when <see cref="DisplayMode"/> changes. The default implementation raises the
    ///   <see cref="OnDisplayModeChange"/> event.</summary>
    procedure DoDisplayModeChange; virtual;
    /// <summary>Called when the collapsed state of a group header is toggled by a user click. The default implementation
    ///   raises the <see cref="OnGroupToggle"/> event. Toggling the child list of a nikItem with children does not call
    ///   this dispatcher.</summary>
    /// <param name="AItem">Toggled group header item.</param>
    procedure DoGroupToggle(AItem: TNavItem); virtual;
    /// <summary>Called when a leaf item (nikItem without children) is clicked. The default implementation raises the
    ///   <see cref="OnItemClick"/> event.</summary>
    /// <param name="AItem">Clicked leaf item.</param>
    procedure DoItemClick(AItem: TNavItem); virtual;
    /// <summary>Called when a leaf item is selected by a click (even when clicking an already selected item).
    ///   The default implementation raises the <see cref="OnItemSelected"/> event.</summary>
    /// <param name="AItem">Selected leaf item.</param>
    procedure DoItemSelected(AItem: TNavItem); virtual;
    /// <summary>Called when dragging the right resize grip ends (<see cref="MouseUp"/>) and the width is settled.
    ///   The default implementation raises the <see cref="OnWidthChanged"/> event.</summary>
    procedure DoWidthChanged; virtual;
    /// <summary>Actual header height (device px) reflecting whether the header shows. 0 if
/// <see cref="ShowHeader"/>=False.</summary>
    /// <returns>Header height (device px). 0 if the header is hidden.</returns>
    function  EffectiveHeaderHeight: Integer; virtual;
    /// <summary>Called when a child item is clicked in the Compact child flyout popup
    ///   (<see cref="TNavFlyoutContent"/>). Selects it with <see cref="SelectLeafItem"/> and closes the host
    ///   popup.</summary>
    /// <param name="ASender">Flyout content that reported the click (TNavFlyoutContent).</param>
    /// <param name="AItem">Clicked child item.</param>
    procedure FlyoutItemPick(ASender: TObject; AItem: TNavItem);
    /// <summary><see cref="FVisualFooter"/> row index corresponding to a Y coordinate in the
    ///   <see cref="FooterStripRect"/> coordinate system. Symmetrical to the header's <see cref="RowIndexAtY"/> but
    ///   without adding the scroll offset (Footer is always fixed, unrelated to scroll).</summary>
    /// <param name="AY">Client Y coordinate.</param>
    /// <returns><see cref="FVisualFooter"/> index at that coordinate. -1 if outside the strip or no rows.</returns>
    function  FooterRowIndexAtY(AY: Integer): Integer; virtual;
    /// <summary>Fixed bottom Footer strip area (client coordinates). The bottom of <see cref="ScrollViewportRect"/> is
    ///   reduced by this height so it does not overlap scroll content (symmetrical to the header fixing the top). With
    ///   no Footer items (<see cref="FFooterHeight"/>=0), an empty area of height 0.</summary>
    /// <returns>Footer strip area (client coordinates).</returns>
    function  FooterStripRect: TRect; virtual;
    /// <summary>Hit test area of the hamburger button at the left of the header (client coordinates, square). An empty
/// rectangle if the header is hidden.</summary>
    /// <returns>Hamburger button area (client coordinates).</returns>
    function  HeaderHamburgerRect: TRect; virtual;
    /// <summary>Area to place the header inline search child (<see cref="FSearchBox"/>) (client coordinates).
    ///   <see cref="LayoutSearchBox"/> reuses it to compute <c>SetBounds</c> coordinates. Returns an empty rectangle
    ///   when search is not shown (<see cref="ShowSearch"/>=False), the header is hidden or in Compact mode.</summary>
    /// <returns>Search box area (client coordinates). An empty rectangle (all sides 0) if inactive.</returns>
    function  HeaderSearchBoxRect: TRect; virtual;
    /// <summary>Whether the inline search filter applies to the current display list: whether
    ///   <c>Length(Trim(SearchText)) >= SearchMinChars</c>.</summary>
    /// <returns>True if the filter is active.</returns>
    function  IsFilterActive: Boolean; virtual;
    /// <summary>"Visual" expanded state used by chevron/toggle rendering: if <paramref name="AItem"/> is the current
    ///   collapse/expand reveal animation target (<see cref="FAnimItem"/>), reflects at once the same direction as the
    ///   content reveal (<see cref="FAnimExpanding"/>), otherwise <see cref="TNavItem.Collapsed"/> as is.
    ///   <see cref="TNavItem.Collapsed"/> itself stays False until the collapse animation completes (OnDone) (for the
    ///   <see cref="FVisual"/> reveal computation), so using it as is would leave the chevron pointing in the expanded
    ///   direction until the animation ends even after collapsing starts (content and indicator look sequential, not
    ///   parallel): rendering must go through this function.</summary>
    /// <param name="AItem">Item whose expanded state to query (group header or nikItem with children).</param>
    /// <returns>True means an expanded (down) chevron, False a collapsed (right) chevron.</returns>
    function  IsVisuallyExpanded(AItem: TNavItem): Boolean; virtual;
    /// <summary>Returns the item of the display row at a Y coordinate in the viewport coordinate system (before the
    ///   scroll offset: pass client coordinates as is and <see cref="TScrollControl.ScrollTop"/> is added internally to
    ///   convert to content coordinates). A helper for hit test preparation; returns group headers, separators and
    ///   ordinary items alike (the caller branches by <see cref="TNavItem.Kind"/>).</summary>
    /// <param name="AY">Client (viewport) Y coordinate.</param>
    /// <returns>Item at that coordinate. nil for empty space (no row).</returns>
    function  ItemAtY(AY: Integer): TNavItem; virtual;
    /// <summary>Handles clicks in the body item area. A group header toggles <see cref="TNavItem.Collapsed"/> +
    ///   <see cref="Rebuild"/> + <see cref="DoGroupToggle"/>; a nikItem with children toggles its child list open or
    ///   closed + <see cref="Rebuild"/>; a leaf nikItem updates <see cref="SelectedKey"/> +
    ///   <see cref="DoItemSelected"/> + <see cref="DoItemClick"/>. Separators and disabled items are ignored.</summary>
    /// <param name="AButton">Pressed mouse button.</param>
    /// <param name="AShift">Shift state pressed together.</param>
    /// <param name="AX">Client X coordinate.</param>
    /// <param name="AY">Client Y coordinate.</param>
    procedure MouseDown(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer); override;
    /// <summary>Updates hover in the body item area. If the display row index at the coordinates differs from the previous
    ///   hover, updates <see cref="FHoverIndex"/> and repaints. No hover over separators.</summary>
    /// <param name="AShift">Shift state pressed together.</param>
    /// <param name="AX">Client X coordinate.</param>
    /// <param name="AY">Client Y coordinate.</param>
    procedure MouseMove(AShift: TShiftState; AX, AY: Integer); override;
    /// <summary>Ends dragging the right resize grip. If <see cref="MouseDown"/> started a drag on the grip
    ///   (<see cref="FResizing"/>=True), releases capture, updates <see cref="FSavedWidth"/> to the settled width and
    ///   raises <see cref="DoWidthChanged"/>. When not dragging, follows the base
    ///   (<see cref="TScrollControl"/>) behavior.</summary>
    /// <param name="AButton">Released mouse button.</param>
    /// <param name="AShift">Shift state pressed together.</param>
    /// <param name="AX">Client X coordinate.</param>
    /// <param name="AY">Client Y coordinate.</param>
    procedure MouseUp(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer); override;
    function  KeepsFontOffsets: Boolean; override;
    procedure Paint; override;
    /// <summary>Draws an ordinary item row in Compact (<see cref="DisplayMode"/>=nvmCompact) mode.
    ///   Shows only the icon centered and omits the label, badge text and child arrow. A badge, if any, is reduced to a
    ///   small dot at the top right of the icon.</summary>
    /// <param name="AD2D">D2D canvas of the current paint cycle.</param>
    /// <param name="ARow">Display row to draw (item reference + position/height).</param>
    /// <param name="AY">Row top Y in viewport coordinates (scroll offset applied).</param>
    /// <param name="ASelected">Whether this item is currently selected (<see cref="SelectedKey"/>).</param>
    /// <param name="AHoverAlpha">Hover strength (0~1). Passing transition progress fades the background in and
    /// out.</param>
    procedure PaintCompactItemRow(AD2D: TD2DCanvas; const ARow: TNavVisualRow; AY: Integer;
      ASelected: Boolean; AHoverAlpha: Single); virtual;
    /// <summary>Draws the whole fixed bottom Footer strip (<see cref="FooterStripRect"/>): background, top
    ///   separator, and each row of <see cref="FVisualFooter"/> (branches group header/separator/ordinary item by Kind
    ///   and delegates to the existing Paint* methods). Always fully visible regardless of scroll and reveal
    ///   animation.</summary>
    /// <param name="AD2D">D2D canvas of the current paint cycle.</param>
    procedure PaintFooterStrip(AD2D: TD2DCanvas); virtual;
    /// <summary>Draws one section header (nikGroupHeader) row. Handles the left collapse chevron (▸/▾ by the Collapsed
    ///   state) and the small upper-cased label. In Compact mode it is reduced to a thin separator instead of the
    ///   label.</summary>
    /// <param name="AD2D">D2D canvas of the current paint cycle.</param>
    /// <param name="ARow">Display row to draw (item reference + position/height).</param>
    /// <param name="AY">Row top Y in viewport coordinates (scroll offset applied).</param>
    procedure PaintGroupHeaderRow(AD2D: TD2DCanvas; const ARow: TNavVisualRow; AY: Integer); virtual;
    /// <summary>Draws the fixed top header ([left hamburger button][the rest search box]). Always drawn at the very top of
    ///   the control regardless of scroll.</summary>
    /// <param name="AD2D">D2D canvas of the current paint cycle.</param>
    /// <param name="ARect">Whole header area (client coordinates, Top=0).</param>
    procedure PaintHeader(AD2D: TD2DCanvas; const ARect: TRect); virtual;
    /// <summary>Draws one ordinary item (nikItem) row. Handles the selection/hover background, icon, label, accent bar,
    ///   right badge (Badge), and the right child arrow when it has children.</summary>
    /// <param name="AD2D">D2D canvas of the current paint cycle.</param>
    /// <param name="ARow">Display row to draw (item reference + position/height).</param>
    /// <param name="AY">Row top Y in viewport coordinates (scroll offset applied).</param>
    /// <param name="ASelected">Whether this item is currently selected (<see cref="SelectedKey"/>).</param>
    /// <param name="AHoverAlpha">Hover strength (0~1). Passing transition progress fades the background in and
    /// out.</param>
    procedure PaintItemRow(AD2D: TD2DCanvas; const ARow: TNavVisualRow; AY: Integer; ASelected: Boolean; AHoverAlpha: Single); virtual;
    /// <summary>Draws one of the top/bottom intelligent scroll arrows: a gradient fade (opaque at the viewport edge,
    ///   transparent toward the content) with a chevron icon over it.</summary>
    /// <param name="AD2D">D2D canvas of the current paint cycle.</param>
    /// <param name="ARect">Arrow zone area (client coordinates). See <see cref="ScrollArrowUpRect"/>/
    ///   <see cref="ScrollArrowDownRect"/>.</param>
    /// <param name="AUp">True for the top (up arrow), False for the bottom (down arrow).</param>
    procedure PaintScrollArrow(AD2D: TD2DCanvas; const ARect: TRect; AUp: Boolean); virtual;
    /// <summary>Draws one separator (nikSeparator) row: a thin horizontal line with left and right insets.</summary>
    /// <param name="AD2D">D2D canvas of the current paint cycle.</param>
    /// <param name="ARow">Display row to draw (item reference + position/height).</param>
    /// <param name="AY">Row top Y in viewport coordinates (scroll offset applied).</param>
    procedure PaintSeparatorRow(AD2D: TD2DCanvas; const ARow: TNavVisualRow; AY: Integer); virtual;
    /// <summary>Recalculates content geometry and scroll arrow visibility for width and height changes (delegates to
    ///   <see cref="Rebuild"/>). Header height is fixed so width change itself does not affect row layout, but viewport
    ///   height change can change the overflow state, so recalculation is needed.</summary>
    procedure Resize; override;
    /// <summary>Hit test area of the right resize grip (client coordinates, full height). If <see cref="Resizable"/>
    ///   =False or <see cref="DisplayMode"/> is not Expanded (Compact etc.), there is no grip and an empty rectangle is
    ///   returned. It physically overlaps the hit area of the base (<see cref="TScrollControl"/>) vertical scroll bar
    ///   (about 10px on the right), so <see cref="MouseDown"/>/<see cref="WMSetCursor"/> must check this area before
    ///   the base handling and give it priority.</summary>
    /// <returns>Grip area (client coordinates). An empty rectangle (all sides 0) if inactive.</returns>
    function  ResizeGripRect: TRect; virtual;
    /// <summary>Returns the row height per item kind (96DPI base value scaled to the current PPI).</summary>
    /// <param name="AKind">Item kind whose row height to get.</param>
    /// <returns>Row height at the current PPI (device px).</returns>
    function  RowHeightFor(AKind: TNavItemKind): Integer; virtual;
    /// <summary>
    ///   Row height of one item. For nil, returns the ordinary item height.
    /// </summary>
    function  RowHeightForItem(AItem: TNavItem): Integer; virtual;
    /// <summary>Base helper of <see cref="ItemAtY"/>: returns the <see cref="FVisual"/> row index at the coordinate.
    ///   Exposed separately because Task 4 (interaction) needs the row index instead of the item object to distinguish
    ///   group header toggles from leaf selection.</summary>
    /// <param name="AY">Client (viewport) Y coordinate.</param>
    /// <returns><see cref="FVisual"/> index at that coordinate. -1 if none.</returns>
    function  RowIndexAtY(AY: Integer): Integer; virtual;
    /// <summary>Hit test and render area of the bottom intelligent scroll arrow (client coordinates). Sits just above the
    ///   Footer strip (<see cref="FooterStripRect"/>), at the bottom edge of the scroll viewport. Always returns the
    ///   geometric area regardless of visibility (<see cref="FShowScrollDownArrow"/>).</summary>
    /// <returns>Bottom arrow zone area (client coordinates).</returns>
    function  ScrollArrowDownRect: TRect; virtual;
    /// <summary>Hit test and render area of the top intelligent scroll arrow (client coordinates). Sits just below the
    ///   header (top edge of the viewport). Always returns the geometric area regardless of visibility
    ///   (<see cref="FShowScrollUpArrow"/>).</summary>
    /// <returns>Top arrow zone area (client coordinates).</returns>
    function  ScrollArrowUpRect: TRect; virtual;
    /// <summary>Right limit that the scroll fade zone covers horizontally. Excludes the scroll bar strip.</summary>
    function  ScrollArrowZoneRight: Integer;
    /// <summary>Area to draw the vertical scroll bar of the base (<see cref="TScrollControl"/>). Starting from the default
    ///   (<see cref="ScrollViewportRect"/>), if the right resize grip (<see cref="ResizeGripRect"/>) is active, the
    ///   right side is narrowed to its left edge so the scroll bar track does not overlap the grip.</summary>
    /// <returns>Scroll bar track area (client coordinates).</returns>
    function  ScrollBarBoundsRect: TRect; override;
    /// <summary>Called when the scroll offset changes (wheel/drag/arrow/program). Updates arrow visibility to the latest
    ///   scroll position.</summary>
    procedure Scrolled; override;
    /// <summary>Scroll viewport area. While the header shows, the top is reduced by its height (the header is always fixed
    ///   regardless of scroll), and with Footer items the bottom is reduced by <see cref="FFooterHeight"/> (Footer is
    ///   also always fixed regardless of scroll; see <see cref="FooterStripRect"/>).</summary>
    /// <returns>Viewport area (client coordinates).</returns>
    function  ScrollViewportRect: TRect; override;
    /// <summary>Helper to decide whether to show a section header while a filter (<paramref name="AFilterText"/>) is
    ///   applied. Walks <paramref name="AList"/> from <paramref name="AStartIndex"/> up to just before the next
    ///   nikGroupHeader (= that section) and checks whether any item whose label (itself or a child item) matches the
    ///   filter exists.</summary>
    /// <param name="AList">Item list to walk (Items or FooterItems).</param>
    /// <param name="AStartIndex">Index after the section header (check start position).</param>
    /// <param name="AFilterText">Search text for case-insensitive matching (pass an already trimmed value).</param>
    /// <returns>True if there is any matching item in the section.</returns>
    function  SectionHasMatch(AList: TNavItems; AStartIndex: Integer; const AFilterText: string): Boolean; virtual;
    /// <summary>Selects a leaf item (nikItem without children) as the current position: updates
    ///   <see cref="SelectedKey"/> + raises <see cref="DoItemSelected"/> + <see cref="DoItemClick"/>. If inline search
    ///   input is active or a search text remains, ends it too (clears <see cref="SearchText"/> + deactivates search
    ///   input): picking an item from search results leaves the filter and returns to the full list. Shared by the leaf
    ///   click in <see cref="MouseDown"/> and Enter in <see cref="DoSearchBoxKeyDown"/>.</summary>
    /// <param name="AItem">Leaf item to select.</param>
    procedure SelectLeafItem(AItem: TNavItem); virtual;
    /// <summary>
    ///   In Compact (<see cref="DisplayMode"/>=nvmCompact) mode, when the icon of an item with children is clicked,
    ///   opens a child list flyout popup to its right (rail right edge, aligned to the item row Y).
    ///   Hosts content for rendering child items (<see cref="TNavFlyoutContent"/>) in a
    ///   <see cref="TPopupControl"/> (borderless, closes on outside click/Esc) and blocks until its own modal loop
    ///   (ShowAt) ends. If there is not enough room on the right of the screen, clamps to the left. The host form can be
    ///   closed during the modal loop and this control itself destroyed, so it detects that with a stack survival flag
    ///   (<see cref="FFlyoutAliveFlag"/>) and skips later field access if destroyed. The caller passes an already
    ///   computed client Y coordinate for items of either the body (<see cref="FVisual"/>) or Footer
    ///   (<see cref="FVisualFooter"/>), so this method does not distinguish the source.
    /// </summary>
    /// <param name="AItem">Item with children to open the flyout for (nikItem, SubItems.Count&gt;0).</param>
    /// <param name="AItemTopY">Client (viewport) Y coordinate of the item row top (scroll offset applied).</param>
    procedure ShowSubFlyout(AItem: TNavItem; AItemTopY: Integer); virtual;

    // IAccessibleControl: currently a minimal implementation (returns urTree etc.). Full UIA tree exposure of items,
    // sections and selection is filled in by a later UIA task.
    function  UIARole: TUIARole; virtual;
    function  UIAName: string; virtual;
    function  UIAValue: string; virtual;
    function  UIAPatterns: TUIAPatterns; virtual;
    function  UIAEnabled: Boolean; virtual;
    procedure UIAInvoke; virtual;
    function  UIAToggleState: TUIAToggle; virtual;
    procedure UIAToggle; virtual;
    function  UIAReadOnly: Boolean; virtual;
    procedure UIASetValue(const AValue: string); virtual;
    function  UIAElements: TUIAElements; virtual;
    procedure UIAElementInvoke(const AId: Integer); virtual;
    procedure UIAElementSelect(const AId: Integer); virtual;
    procedure UIAElementExpand(const AId: Integer; AExpand: Boolean); virtual;
    function  UIASelected: Boolean; virtual;
    procedure UIASelectSelf; virtual;
    procedure UIAElementToggle(const AId: Integer); virtual;
    function  UIARange: TUIARange; virtual;
    procedure UIARangeSetValue(const AValue: Double); virtual;
    function  UIAExpanded: Boolean; virtual;
    procedure UIAExpandSelf(const AExpand: Boolean); virtual;

    /// <summary>Updates the visibility of the top and bottom intelligent scroll arrows (<see cref="FShowScrollUpArrow"/>/
    ///   <see cref="FShowScrollDownArrow"/>) based on whether content overflows and the current
    ///   <see cref="TScrollControl.ScrollTop"/>. Arrows are candidates only when content is larger than the viewport,
    ///   and the arrow of a direction is hidden at the very top/bottom. Repaints only when visibility actually changes.
    ///   Called by <see cref="Rebuild"/> (which mode change, filter and resize go through) and
    ///   <see cref="Scrolled"/> (after scrolling).</summary>
    procedure UpdateScrollArrows; virtual;
    procedure Notification(AComponent: TComponent; AOperation: TOperation); override;
  public
    /// <summary>False: not a value entry field, so skipped when moving between fields with Enter.</summary>
    function TakesEntry: Boolean; override;
    /// <summary>Creates the top/bottom item lists and sets property defaults (CompactWidth=50, DisplayMode=nvmExpanded
/// etc.).</summary>
    /// <param name="AOwner">Owner component.</param>
    constructor Create(AOwner: TComponent); override;
    /// <summary>Frees the top/bottom item lists (and their items), then destroys the instance.</summary>
    destructor Destroy; override;

    /// <summary>Adds a section header (not clickable, can collapse/expand) to the end of the top list
    ///   (<see cref="Items"/>). Refresh the display with a separate <see cref="Rebuild"/> call (so that adding several
    ///   items at once does not repaint every time).</summary>
    /// <param name="ACaption">Section header label.</param>
    /// <returns>Added item (Kind=nikGroupHeader).</returns>
    function AddGroup(const ACaption: string): TNavItem;
    /// <summary>Adds an ordinary item to the end of the top list (<see cref="Items"/>). Refresh the display with a
    ///   separate <see cref="Rebuild"/> call.</summary>
    /// <param name="AKey">Selection and identifier.</param>
    /// <param name="ACaption">Item label.</param>
    /// <param name="AIcon">Icon name (optional, default empty string).</param>
    /// <param name="ABadge">Count/status badge text (optional, default empty string). No badge if empty.</param>
    /// <returns>Added item (Kind=nikItem).</returns>
    function AddItem(const AKey, ACaption: string; const AIcon: string = ''; const ABadge: string = ''): TNavItem;
    /// <summary>Adds a separator to the end of the top list (<see cref="Items"/>). Refresh the display with a separate
    ///   <see cref="Rebuild"/> call.</summary>
    /// <returns>Added item (Kind=nikSeparator).</returns>
    function AddSeparator: TNavItem;
    /// <summary>
    ///   Filters the display list again with the current <see cref="SearchText"/>. If the trimmed search text length is
    ///   <see cref="SearchMinChars"/> or more, shows only leaf items whose label (case-insensitive) contains the search
    ///   text, and shows parents/section headers that have matching leaves too, forced open.
    ///   If shorter (or empty), shows all items with their <see cref="TNavItem.Collapsed"/> state as is.
    ///   Calls <see cref="Rebuild"/> internally, so it repaints.
    /// </summary>
    procedure ApplyFilter;
    /// <summary>
    ///   Immediately (without animation) collapses all group headers and items with SubItems in the
    ///   <see cref="Items"/> tree (recursively including each item's <see cref="TNavItem.SubItems"/>): unlike the
    ///   reveal animation of individual toggle (<see cref="ToggleItemCollapse"/>), applies at once with
    ///   <see cref="Rebuild"/> so animations do not tangle when applied to many nodes.
    /// </summary>
    procedure CollapseAll;
    /// <summary>
    ///   Immediately (without animation) expands all group headers and items with SubItems in the
    ///   <see cref="Items"/> tree (recursively including each item's <see cref="TNavItem.SubItems"/>). See
    ///   <see cref="CollapseAll"/>.
    /// </summary>
    procedure ExpandAll;
    /// <summary>Whether the view command can be done (IViewTarget).</summary>
    function  CanView(ACommand: TViewCommand): Boolean;
    /// <summary>Performs the view command (IViewTarget).</summary>
    procedure ExecuteView(ACommand: TViewCommand);
    /// <summary>
    ///   Parses a JSON string (<c>"items": [...], "footer": [...]</c> in an object) and replaces the top list
    ///   (<see cref="Items"/>) and bottom list (<see cref="FooterItems"/>) wholesale. As with <see cref="SetItems"/>/
    ///   <see cref="SetFooterItems"/>, the existing lists are emptied (freed automatically because OwnsObjects=True),
    ///   and <see cref="Rebuild"/> is called at the end to repaint. Reads each item object's
    ///   <c>kind</c> ("item"/"group"/"separator")/<c>key</c>/<c>caption</c>/<c>icon</c>/<c>badge</c>/
    ///   <c>enabled</c>/<c>visible</c>/<c>collapsed</c>/<c>tag</c>/<c>userData</c>/<c>items</c> (children,
    ///   recursive). <c>enabled</c>/<c>visible</c> default to True if the key is missing, <c>collapsed</c>/
    ///   <c>tag</c> to False/0, and if <c>userData</c> is missing or null <see cref="TNavItem.UserData"/> is not set
    ///   (stays nil). Parsing happens into temporary lists; only on success are the existing
    ///   <see cref="Items"/>/<see cref="FooterItems"/> replaced atomically and <see cref="Rebuild"/> called: if an
    ///   exception occurs while parsing, the existing lists stay as they are (no partial update).
    /// </summary>
    /// <param name="AJson">JSON string to parse.</param>
    /// <exception cref="ENavViewError">Raised if the top-level JSON is not an object.</exception>
    /// <exception cref="Exception">If JSON parsing fails, the exception thrown by System.Json propagates as
    /// is.</exception>
    procedure LoadFromJSON(const AJson: string); overload;
    /// <summary>Reads JSON from a stream and handles it the same as <see cref="LoadFromJSON"/>(string) (UTF-8, BOM
    ///   presence detected automatically). Atomic replacement, <see cref="Rebuild"/>, error handling etc. are the same
    ///   as the string overload.</summary>
    /// <param name="AStream">Stream to read JSON from. The caller manages the stream's lifetime.</param>
    /// <exception cref="ENavViewError">Raised if the top-level JSON is not an object.</exception>
    /// <exception cref="Exception">If JSON parsing fails, the exception thrown by System.Json propagates as
    /// is.</exception>
    procedure LoadFromJSON(const AStream: TStream); overload;
    /// <summary>Uses an already parsed <see cref="TJsonObject"/> as is and handles it the same as
    ///   <see cref="LoadFromJSON"/>(string). The caller manages the lifetime of the passed object (this method does not
    ///   Free it), and item <c>userData</c> etc. are kept as clones, so freeing the object after the call is
    ///   safe.</summary>
    /// <param name="AJsonObject">Already parsed top-level JSON object. Does nothing if nil.</param>
    procedure LoadFromJSON(const AJsonObject: TJsonObject); overload;
    /// <summary>Reads UTF-8 text from a file and calls <see cref="LoadFromJSON"/>.</summary>
    /// <param name="AFileName">Path of the JSON file to read.</param>
    /// <exception cref="Exception">If the file cannot be read or JSON parsing fails, the exception propagates as
    /// is.</exception>
    procedure LoadFromJSONFile(const AFileName: string);
    /// <summary>
    ///   Walks <see cref="Items"/> (+<see cref="FooterItems"/>) and flattens them into the flat display list.
    ///   Items under a collapsed section (Kind=nikGroupHeader and Collapsed=True) are excluded, and children
    ///   (<see cref="TNavItem.SubItems"/>) of items that are not collapsed are appended at depth 1. Applies the computed
    ///   total content height to the base scroll range. After adding/expanding/collapsing items or changing
    ///   DisplayMode, this method must be called to refresh the screen.
    /// </summary>
    procedure Rebuild;
    /// <summary>
    ///   Replaces the fixed bottom list (<see cref="FooterItems"/>) wholesale with <paramref name="ADefs"/>.
    ///   Empties the existing <see cref="FooterItems"/> (freed automatically because OwnsObjects=True, no leaks or
    ///   double frees). Each <see cref="TNavItemDef"/> has its <see cref="TNavItemDef.SubItems"/> converted
    ///   recursively to build child items. <see cref="SelectedKey"/> is kept as is (the value is not touched even if
    ///   the Key is not in the new list), and <see cref="Rebuild"/> is called at the end to repaint.
    /// </summary>
    /// <param name="ADefs">Array of item definitions forming the bottom list (added in declaration order).</param>
    procedure SetFooterItems(const ADefs: array of TNavItemDef);
    /// <summary>
    ///   Replaces the top list (<see cref="Items"/>) wholesale with <paramref name="ADefs"/>. Empties the existing
    ///   <see cref="Items"/> (freed automatically because OwnsObjects=True, no leaks or double frees). Each
    ///   <see cref="TNavItemDef"/> has its <see cref="TNavItemDef.SubItems"/> converted recursively to build child
    ///   items (the same result as building one by one with <see cref="AddSub"/>).
    ///   <see cref="SelectedKey"/> is kept as is (the value is not touched even if the Key is not in the new list), and
    ///   <see cref="Rebuild"/> is called at the end to repaint. Can be freely mixed with code-style building
    ///   (<see cref="AddGroup"/>/<see cref="AddItem"/>/<see cref="AddSeparator"/>): this method only fully replaces
    ///   <see cref="Items"/> as of the call.
    /// </summary>
    /// <param name="ADefs">Array of item definitions forming the top list (added in declaration order).</param>
    procedure SetItems(const ADefs: array of TNavItemDef);
    /// <summary>Toggles the whole display mode between Expanded and Compact (nvmMinimal is out of v1 scope and not a
    ///   target). On entering Compact the current width is saved and restored when returning to Expanded.
    ///   Changes <see cref="DisplayMode"/> internally, so <see cref="OnDisplayModeChange"/> fires.</summary>
    procedure ToggleCompact;

    /// <summary>Inline search input text. Setting it calls <see cref="ApplyFilter"/> to filter the display list again and
    ///   repaint. Default empty string. Runtime input state, so not streamed.</summary>
    property SearchText: string read FSearchText write SetSearchText;
    /// <summary>Current navigation position (Key of the selected item). Default empty string. Repaints only when the value
    ///   actually changes. Runtime selection state, so not streamed.</summary>
    property SelectedKey: string read FSelectedKey write SetSelectedKey;

    /// <summary>
    ///   Returns collapsed state, selected item and display mode in one JSON chunk.
    /// </summary>
    /// <returns>JSON that can be given back to <see cref="LoadLayout"/> as is. For keeping in a settings file.</returns>
    /// <remarks>
    ///   Warning: items are <c>not identified by caption</c>: translation would break the match and state would
    ///   silently disappear. The identifier is <see cref="TNavItem.Key"/>, and <c>items with an empty Key are left out
    ///   of the save</c>. Child items are stored with their own Key too (a flat list, not a nested structure, so the
    ///   collapsed state follows even if an item moves to another group).
    /// </remarks>
    function  SaveLayout: string;
    /// <summary>
    ///   Reads JSON made by <see cref="SaveLayout"/> and restores collapsed state, selected item and display mode.
    /// </summary>
    /// <param name="AJson">Saved JSON. Does nothing if empty or in the wrong format.</param>
    /// <remarks>Warning: the save holds <c>only collapsed items</c>: on restore, items not in the list become
    ///   <c>expanded</c>. That way an "all expanded" state also comes back as is (keeping only collapsed and leaving
    ///   the rest alone would leave expanded ones collapsed). Items added after saving are also expanded.</remarks>
    procedure LoadLayout(const AJson: string);
  published
    /// <summary>
    ///   SVG image list to get item icons from through <see cref="TNavItem.ImageIndex"/>.
    ///   If not set, items use <see cref="TNavItem.IconName"/> (global SVG registry).
    /// </summary>
    property Images: TImageList read GetImages write SetImages;
    /// <summary>
    ///   Top item list: build it with the item editor in the form designer (kept in the DFM) or in code with
    ///   <see cref="AddGroup"/>/<see cref="AddItem"/>/<see cref="AddSeparator"/>. The control owns and frees it.
    /// </summary>
    /// <remarks>It is published, so items can be built and picked at design time.</remarks>
    property Items: TNavItems read FItems write SetItemsColl stored IsItemsStored;
    /// <summary>Fixed bottom item list. Shares the same selection model as Items. The control owns and frees it.</summary>
    property FooterItems: TNavItems read FFooterItems write SetFooterItemsColl stored IsFooterItemsStored;
    /// <summary>Dense up to the header search box: the default density set by the constructor.</summary>
    property Density default cdCompact;
    /// <summary>A tab stop by default because items are moved by keyboard.</summary>
    property TabStop default True;
    /// <summary>Whether to use the child block height reveal animation for expanding/collapsing group headers and items
    ///   with children. Default True. If False, switches immediately (Rebuild only).</summary>
    property AnimateCollapse: Boolean read FAnimateCollapse write SetAnimateCollapse default True;
    /// <summary>Fixed width of Compact mode (logical value at 96DPI). Default 50.</summary>
    property CompactWidth: Integer read FCompactWidth write SetCompactWidth default 50;
    /// <summary>One level of indentation width (logical value at 96DPI): used for items under sections and child items.
/// Default 10.</summary>
    property Indent: Integer read FIndent write SetIndent default 10;
    /// <summary>Margin that lifts the selection and hover background off the menu edge (logical value at 96DPI). Default
/// 0: the background reaches both ends.</summary>
    /// <remarks>
    ///   <para>Text and icons move in by the same amount, and gaps appear between items and above and below the list.
    ///   The clickable place is still the whole row.</para>
    ///   <para>To show the whole menu as a card, use <c>AlignWithMargins</c> and <c>Margins</c> for the outer margin,
    ///     together with <c>Border</c> (<c>Visible</c>, <c>Shape = bscRounded</c>, <c>CornerRadius</c>) for border and
    ///     rounded corners.</para>
    /// </remarks>
    property ItemInset: Integer read FItemInset write SetItemInset default 0;
    /// <summary>Corner radius of the selection and hover background (logical value at 96DPI). Default 0.</summary>
    property ItemRadius: Integer read FItemRadius write SetItemRadius default 0;
    /// <summary>Leaves <c>Margins</c> empty outside when aligning: the parent's background shows there.</summary>
    property AlignWithMargins;
    /// <summary>Outer margins (when <c>AlignWithMargins</c>).</summary>
    property Margins;
    /// <summary>Control border (visibility/color/thickness/shape/corner radius). Visible defaults to False.
    ///   Provided because TScrollControl inherits TBorderedControl.</summary>
    property Border;
    /// <summary>Style group of the header (hamburger + search box) area: background/separator/icon/corner/height.
    ///   Same group property pattern as Title/Footer of TContentPanel.</summary>
    property Header: TNavHeader read FHeader write SetHeader;
    /// <summary>Whole expanded/compact display mode. Initial setting + runtime read/write. Default nvmExpanded. Writing
    ///   a value auto adjusts the width when switching between Compact and Expanded (see <see cref="ToggleCompact"/>)
    ///   and repaints.</summary>
    property DisplayMode: TNavDisplayMode read FDisplayMode write SetDisplayMode default nvmExpanded;
    /// <summary>Maximum resize width (logical value at 96DPI). Default 380.</summary>
    property MaxWidth: Integer read FMaxWidth write SetMaxWidth default 380;
    /// <summary>Minimum resize width (logical value at 96DPI). Default 170.</summary>
    property MinWidth: Integer read FMinWidth write SetMinWidth default 170;
    /// <summary>Whether to use the control's own resize grip at the right edge. Default True.</summary>
    property Resizable: Boolean read FResizable write SetResizable default True;
    /// <summary>Minimum number of characters at which the search filter starts. Default 2.</summary>
    property SearchMinChars: Integer read FSearchMinChars write FSearchMinChars default 2;
    /// <summary>Whether to show the accent bar at the left of the selected item. When off, the current position is shown by
/// background only. Default False.</summary>
    property ShowAccentBar: Boolean read FShowAccentBar write SetShowAccentBar default False;
    /// <summary>Whether to show the header ([leftmost hamburger button][the rest search box]) area. Logo and app name belong
    ///   to the caption bar and are not put in the header. If False the whole header disappears. Default True.</summary>
    property ShowHeader: Boolean read FShowHeader write SetShowHeader default True;
    /// <summary>Whether to show the inline search box in the header (item filter). Default False.</summary>
    property ShowSearch: Boolean read FShowSearch write SetShowSearch default False;

    /// <summary>Fires when <see cref="DisplayMode"/> changes (including by <see cref="ToggleCompact"/>).</summary>
    property OnDisplayModeChange: TNotifyEvent read FOnDisplayModeChange write FOnDisplayModeChange;
    /// <summary>Fires when a group header is collapsed/expanded by a click. Toggling the child list of an item with
    ///   children does not raise this event.</summary>
    property OnGroupToggle: TNavItemEvent read FOnGroupToggle write FOnGroupToggle;
    /// <summary>Fires when a leaf item is clicked (every click, whether or not the selection changes).</summary>
    property OnItemClick: TNavItemEvent read FOnItemClick write FOnItemClick;
    /// <summary>Fires when a leaf item is selected by a click. Also fires when an already selected item is clicked again
    ///   (<see cref="SelectedKey"/> unchanged).</summary>
    property OnItemSelected: TNavItemEvent read FOnItemSelected write FOnItemSelected;
    /// <summary>Fires when dragging the right resize grip ends (<see cref="MouseUp"/>) and the width is settled.</summary>
    property OnWidthChanged: TNotifyEvent read FOnWidthChanged write FOnWidthChanged;
  end;

  /// <summary>Makes a section header definition (Kind=nikGroupHeader). Guarantees <see cref="TNavItemDef.Enabled"/>/
  ///   <see cref="TNavItemDef.Visible"/> True (avoids the zero-initialized value record trap).</summary>
  /// <param name="ACaption">Section header label.</param>
  /// <returns>The built item definition.</returns>
  function NavGroup(const ACaption: string): TNavItemDef;
  /// <summary>Makes an ordinary item definition (Kind=nikItem). Guarantees <see cref="TNavItemDef.Enabled"/>/
  ///   <see cref="TNavItemDef.Visible"/> True (avoids the zero-initialized value record trap).
  ///   Fill child items by assigning an array directly to <see cref="TNavItemDef.SubItems"/> of the return
  ///   value.</summary>
  /// <param name="AKey">Selection and identifier.</param>
  /// <param name="ACaption">Item label.</param>
  /// <param name="AIcon">Icon name (optional, default empty string).</param>
  /// <param name="ABadge">Count/status badge text (optional, default empty string).</param>
  /// <returns>The built item definition.</returns>
  function NavItem(const AKey, ACaption: string; const AIcon: string = ''; const ABadge: string = ''): TNavItemDef;
  /// <summary>Makes a separator definition (Kind=nikSeparator).</summary>
  /// <returns>The built item definition.</returns>
  function NavSeparator: TNavItemDef;

implementation

{$REGION 'uses'}
uses
  System.IOUtils,
  System.Math,
  System.StrUtils,
  Winapi.Windows,
  Vcl.WinForms,
  Vcl.Container,
  Vcl.Glyphs,
  System.Log,            { LoadLayout — 손상된 배치 JSON 을 삼키지 않고 남긴다 }
  Vcl.PopupControl,
  Vcl.Style,
  Vcl.Svg,
  Vcl.UIAutomation,   { UIA_SelectionItem_ElementSelectedEventId }
  System.Lang,
  Vcl.ControlEvents;
{$ENDREGION}

const
  NAV_ITEM_HEIGHT = 30;          // 항목 행 높이 (96DPI 기준 px)
  NAV_GROUP_HEADER_HEIGHT = 28;  // 섹션 헤더 행 높이 (96DPI 기준 px)
  NAV_SEPARATOR_HEIGHT = 9;      // 구분선 행 높이 (96DPI 기준 px)
  NAV_ICON_SIZE = 16;            // 항목 아이콘 크기 (96DPI 기준 px)
  NAV_TEXT_LEFT = 12;            // 항목 좌측 여백(아이콘/라벨 시작) (96DPI 기준 px)
  NAV_ICON_TEXT_GAP = 8;         // 아이콘-라벨 간격 (96DPI 기준 px)
  NAV_RIGHT_PAD = 8;             // 항목 우측 여백 (96DPI 기준 px)
  NAV_ACCENT_WIDTH = 3;          // 선택 accent bar 두께 (96DPI 기준 px)
  { 아래 다섯 상수는 접힌 메뉴의 하위 항목 팝업이 쓴다. 본체는 ItemInset·ItemRadius(기본 0, 같은 모양)를 쓴다.
    주의: <b>선택 배경은 <u>행 전체</u>를 채운다</b>. 좌우를 비워 알약 모양으로 그리면 사이드바가
    좁을 때 그 여백이 <b>덜 칠해진 것</b>처럼 보인다.
    주의: 인셋을 0 으로 두면 모서리 반지름도 0 이라야 한다 — 폭을 꽉 채운 막대의 끝만 둥글면
    가장자리에서 배경이 비쳐 오히려 어설프다(VS Code·탐색기의 사이드바가 각진 막대다). }
  NAV_SEL_RADIUS = 0;            // 선택/호버 배경 모서리 반지름 (96DPI 기준 px)
  NAV_SEL_LEFT_INSET = 0;        // 선택/호버 배경 좌측 인셋 (96DPI 기준 px)
  NAV_SEL_RIGHT_INSET = 0;       // 선택/호버 배경 우측 인셋 (96DPI 기준 px)
  NAV_SEL_TOP_INSET = 0;         // 선택/호버 배경 상단 인셋 (96DPI 기준 px)
  NAV_SEL_BTM_INSET = 0;         // 선택/호버 배경 하단 인셋 (96DPI 기준 px)
  NAV_CHEV_SIZE = 16;            // 펼치기/접기 인디케이터(DrawExpandToggle) 원 지름 (96DPI 기준 px)
  NAV_CHEV_GAP = 4;              // chevron 과 인접 요소(라벨/배지) 간 간격 (96DPI 기준 px)
  NAV_BADGE_HEIGHT = 16;         // 배지(pill) 높이 (96DPI 기준 px)
  NAV_BADGE_PAD_H = 6;           // 배지 좌우 내부 패딩 (96DPI 기준 px)
  NAV_BADGE_GAP = 6;             // 배지와 라벨/서브 화살표 간 간격 (96DPI 기준 px)
  NAV_MIN_FONT_SIZE = 7;         // 그룹 헤더/배지 축소 폰트의 최소 크기 (pt)
  NAV_SEP_INSET = 12;            // 구분선 좌우 인셋 (96DPI 기준 px)
  NAV_HEADER_HEIGHT = PANEL_HEADER_HEIGHT;   // 상단 헤더 높이 — 패널 제목 헤더 공용 표준(Vcl.Controls)
  NAV_HEADER_BTN_ICON_SIZE = 18; // 헤더 햄버거 버튼 아이콘 크기 (96DPI 기준 px)
  NAV_SEARCH_MARGIN = 6;         // 헤더 내 검색창(자식 TSearchBox) 여백(햄버거·헤더 우측과의 간격) (96DPI 기준 px)
  NAV_SEARCH_HEIGHT = 28;        // 헤더 내 검색창(자식 TSearchBox) 높이 (96DPI 기준 px)
  NAV_BADGE_DOT_SIZE = 8;        // Compact 모드 배지 점(dot) 지름 (96DPI 기준 px)
  NAV_RESIZE_GRIP_WIDTH = 6;     // 우측 리사이즈 그립 히트 폭 (96DPI 기준 px)
  NAV_RESIZE_BAR_WIDTH = 3;      // 리사이즈 드래그 중 강조 막대 두께 (96DPI 기준 px)
  NAV_SCROLL_ARROW_HEIGHT = 28;    // 스크롤 화살표 존(그라디언트+chevron) 높이 (96DPI 기준 px)
  NAV_SCROLL_ARROW_CHEV_SIZE = 12; // 스크롤 화살표 chevron 아이콘 크기 (96DPI 기준 px)
  NAV_SCROLL_ARROW_BAND = 0.5;     // 존에서 화살표가 놓이는 띠의 몫 — 가장자리 쪽 절반은 배경으로 덮는다
  NAV_SCROLL_JUMP = 140;           // 화살표 클릭 시 한 번에 스크롤할 거리 (96DPI 기준 px)
  NAV_SCROLL_HOLD_STEP = 14;       // 화살표 호버 유지 연속 스크롤 1틱당 이동 거리 (96DPI 기준 px)
  NAV_SCROLL_HOLD_INTERVAL = 50;   // 화살표 호버 유지 연속 스크롤 타이머 간격 (ms, DPI 무관)
  NAV_SCROLL_ANIM_MS = 160;        // 클릭 점프 스무스 스크롤 애니메이션 총 시간 (ms, DPI 무관)
  { hover 전환용 부분 ID 인코딩 — 본문 항목과 푸터 항목이 서로 다른 축이라 한 공간에 접는다.
    주의: 마우스는 하나라 본문과 푸터에 동시에 올라가지 않으므로 합쳐도 안전하다. }
  NAV_FOOTER_PART_BASE = 1000000;

  NAV_TIMER_HOLD_UP = 1;           // WM_TIMER ID — 화살표 호버 유지 연속 스크롤(위)
  NAV_TIMER_HOLD_DOWN = 2;         // WM_TIMER ID — 화살표 호버 유지 연속 스크롤(아래)

function NavGroup(const ACaption: string): TNavItemDef;
begin
  Result := Default(TNavItemDef);
  Result.Kind := nikGroupHeader;
  Result.Caption := ACaption;
  Result.Enabled := True;
  Result.Visible := True;
end;

function NavItem(const AKey, ACaption: string; const AIcon: string; const ABadge: string): TNavItemDef;
begin
  Result := Default(TNavItemDef);
  Result.Kind := nikItem;
  Result.Key := AKey;
  Result.Caption := ACaption;
  Result.IconName := AIcon;
  Result.Badge := ABadge;
  Result.Enabled := True;
  Result.Visible := True;
end;

function NavSeparator: TNavItemDef;
begin
  Result := Default(TNavItemDef);
  Result.Kind := nikSeparator;
  Result.Enabled := True;
  Result.Visible := True;
end;

function TNavItemKindHelper.ToString: string;
begin
  case Self of
    nikGroupHeader:
      begin
        Result := 'group';
      end;
    nikSeparator:
      begin
        Result := 'separator';
      end;
  else
    begin
      Result := 'item';
    end;
  end;
end;

class function TNavItemKindHelper.FromString(const AStr: string): TNavItemKind;
begin
  if SameText(AStr, 'group') then
  begin
    Result := nikGroupHeader;
  end
  else
  if SameText(AStr, 'separator') then
  begin
    Result := nikSeparator;
  end
  else
  begin
    Result := nikItem;
  end;
end;

/// <summary>푸터 항목 인덱스를 부분 ID 로 옮긴다. 본문 항목 ID 와 겹치지 않게 한다.</summary>
function FooterPartId(AIndex: Integer): Integer;
begin
  if AIndex < 0 then
  begin
    Exit(NO_PART);
  end;

  Result := NAV_FOOTER_PART_BASE + AIndex;
end;

{$REGION 'TNavItem'}
constructor TNavItem.Create(ACollection: TCollection);
begin
  inherited;

  FSubItems := TNavItems.Create(Self);
  FEnabled := True;
  FVisible := True;
  FImageIndex := -1;   // -1 = 이미지 리스트 미사용(IconName 경로)
end;

destructor TNavItem.Destroy;
begin
  FreeAndNil(FSubItems);
  FreeAndNil(FUserData);

  inherited;
end;

function TNavItem.AddSub(const AKey, ACaption: string; const AIcon: string): TNavItem;
begin
  Result := FSubItems.Add;
  Result.Key := AKey;
  Result.Caption := ACaption;
  Result.IconName := AIcon;
  Result.Kind := nikItem;
end;

function TNavItem.GetDisplayName: string;
begin
  if FCaption <> '' then
  begin
    Result := FCaption;
  end
  else
  if FKey <> '' then
  begin
    Result := FKey;
  end
  else
  begin
    Result := inherited GetDisplayName;
  end;
end;

procedure TNavItem.SetShortcut(const AValue: string);
begin
  if FShortcut <> AValue then
  begin
    FShortcut := AValue;
    Changed(False);
  end;
end;

procedure TNavItem.SetBadge(const AValue: string);
begin
  if FBadge <> AValue then
  begin
    FBadge := AValue;
    Changed(False);
  end;
end;

procedure TNavItem.SetCaption(const AValue: string);
begin
  if FCaption <> AValue then
  begin
    FCaption := AValue;
    Changed(False);
  end;
end;

procedure TNavItem.SetCollapsed(AValue: Boolean);
begin
  if FCollapsed <> AValue then
  begin
    FCollapsed := AValue;
    Changed(False);
  end;
end;

procedure TNavItem.SetEnabled(AValue: Boolean);
begin
  if FEnabled <> AValue then
  begin
    FEnabled := AValue;
    Changed(False);
  end;
end;

procedure TNavItem.SetIconName(const AValue: string);
begin
  if FIconName <> AValue then
  begin
    FIconName := AValue;
    Changed(False);
  end;
end;

procedure TNavItem.SetImageIndex(AValue: Integer);
begin
  if FImageIndex <> AValue then
  begin
    FImageIndex := AValue;
    Changed(False);
  end;
end;

procedure TNavItem.SetKey(const AValue: string);
begin
  if FKey <> AValue then
  begin
    FKey := AValue;
    Changed(False);
  end;
end;

procedure TNavItem.SetKind(AValue: TNavItemKind);
begin
  if FKind <> AValue then
  begin
    FKind := AValue;
    Changed(False);
  end;
end;

procedure TNavItem.SetSubItems(AValue: TNavItems);
begin
  FSubItems.Assign(AValue);
end;

procedure TNavItem.SetVisible(AValue: Boolean);
begin
  if FVisible <> AValue then
  begin
    FVisible := AValue;
    Changed(False);
  end;
end;

{$REGION 'TNavItems'}

function TNavItems.TEnumerator.GetCurrent: TNavItem;
begin
  Result := FCollection[FIndex];
end;

function TNavItems.TEnumerator.MoveNext: Boolean;
begin
  Inc(FIndex);
  Result := FIndex < FCollection.Count;
end;

constructor TNavItems.Create(AOwner: TPersistent);
begin
  inherited Create(AOwner, TNavItem);
end;

function TNavItems.Add: TNavItem;
begin
  Result := TNavItem(inherited Add);
end;

function TNavItems.GetEnumerator: TEnumerator;
begin
  Result.FCollection := Self;
  Result.FIndex := -1;
end;

procedure TNavItems.Update(AItem: TCollectionItem);
begin
  inherited Update(AItem);

  { 캡션·배지가 바뀌면 행 폭·높이가 달라질 수 있어 표시 목록부터 다시 만든다. }
  var LOwner := GetOwner;
  if LOwner is TNavView then
  begin
    TNavView(LOwner).Rebuild;
  end
  else
  if LOwner is TControl then
  begin
    TControl(LOwner).Invalidate;
  end;
end;

function TNavItems.GetItem(AIndex: Integer): TNavItem;
begin
  Result := TNavItem(inherited Items[AIndex]);
end;

procedure TNavItems.SetItem(AIndex: Integer; AValue: TNavItem);
begin
  inherited SetItem(AIndex, AValue);
end;

{$ENDREGION}

procedure TNavItem.SetUserData(const AValue: TJsonObject);
begin
  if AValue = FUserData then
  begin
    Exit;
  end;

  FreeAndNil(FUserData);

  if Assigned(AValue) then
  begin
    FUserData := AValue.Clone;
  end;
end;
{$ENDREGION}

type
  /// <summary>
  ///   Compact 모드 서브메뉴 flyout 팝업의 콘텐츠. <see cref="TNavView.ShowSubFlyout"/> 가
  ///   <see cref="TPopupControl"/> 에 호스팅해 사용한다. 부모 항목(<see cref="ParentItem"/>)의
  ///   <see cref="TNavItem.SubItems"/> 를 세로 목록(아이콘+라벨, 선택/호버 강조)으로 그리고,
  ///   서브 항목 클릭 시 <see cref="OnItemPick"/> 을 발생시킨 뒤 스스로 호스트 팝업을 닫는다.
  ///   서브의 서브(2단 중첩)는 지원하지 않는다(spec 상 1단 서브만).
  /// </summary>
  TNavFlyoutContent = class(TCustomControl)
  private
    FHoverIndex: Integer;
    FImages: TImageList;      // 소유 NavView 의 Images(비소유 참조) — 아이콘 해석에만 쓴다
    FParentItem: TNavItem;
    FSelectedKey: string;

    FOnItemPick: TNavItemEvent;
    /// <summary>헤더(부모 캡션) 행 높이(device px). 부모 캡션이 없으면 0.</summary>
    function  HeaderHeightPx: Integer;
    /// <summary>뷰포트 Y 좌표에 해당하는 <see cref="ParentItem"/>.SubItems 상의(가시 항목만 카운트한)
    ///   인덱스. 헤더 영역이거나 항목이 없는 위치면 -1.</summary>
    function  IndexAt(AY: Integer): Integer;
    /// <summary>뷰포트 Y 좌표에 해당하는 서브 항목. 없으면 nil.</summary>
    function  ItemAt(AY: Integer): TNavItem;
    /// <summary>서브 항목 행 높이(device px). Vcl.NavView 의 일반 항목 행과 동일 메트릭을 쓴다.</summary>
    function  RowHeightPx: Integer;
    /// <summary><see cref="ParentItem"/>.SubItems 중 Visible=True 인 항목 수.</summary>
    function  VisibleSubCount: Integer;
    procedure CMMouseLeave(var AMsg: TMessage); message CM_MOUSELEAVE;
  protected
    procedure MouseMove(AShift: TShiftState; AX, AY: Integer); override;
    procedure MouseUp(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer); override;
    procedure DoPaintD2D(ACanvas: TD2DCanvas); override;
  public
    constructor Create(AOwner: TComponent); override;

    /// <summary>콘텐츠 권장 크기 — 서브 항목 라벨 길이 근사치로 폭을, 헤더+행 수로 높이를
    ///   산정한다(96DPI 논리값을 <see cref="TControl.CurrentPPI"/> 로 스케일).</summary>
    /// <returns>권장 크기(device px).</returns>
    function PreferredSize: TSize;

    /// <summary>아이콘 해석에 쓸 이미지 리스트(소유 NavView 것을 그대로 받는다).</summary>
    property Images: TImageList read FImages write FImages;
    property ParentItem: TNavItem read FParentItem write FParentItem;
    /// <summary>선택 강조 표시에 쓸 SelectedKey 스냅샷(호스트 <see cref="TNavView.SelectedKey"/> 값 복사).</summary>
    property SelectedKey: string read FSelectedKey write FSelectedKey;
    /// <summary>서브 항목이 클릭됐을 때 발생. 발생 직후 이 콘텐츠가 스스로 호스트 팝업을 닫는다.</summary>
    property OnItemPick: TNavItemEvent read FOnItemPick write FOnItemPick;
  end;

{$REGION 'TNavFlyoutContent'}
constructor TNavFlyoutContent.Create(AOwner: TComponent);
begin
  inherited;

  FHoverIndex := -1;
end;

function TNavFlyoutContent.HeaderHeightPx: Integer;
begin
  Result := 0;

  if (FParentItem <> nil) and (FParentItem.Caption <> '') then
  begin
    Result := MulDiv(NAV_GROUP_HEADER_HEIGHT, CurrentPPI, 96);
  end;
end;

function TNavFlyoutContent.RowHeightPx: Integer;
begin
  Result := MulDiv(NAV_ITEM_HEIGHT, CurrentPPI, 96);
end;

function TNavFlyoutContent.VisibleSubCount: Integer;
begin
  Result := 0;

  if FParentItem = nil then
  begin
    Exit;
  end;

  for var LSub in FParentItem.SubItems do
  begin
    if LSub.Visible then
    begin
      Inc(Result);
    end;
  end;
end;

function TNavFlyoutContent.IndexAt(AY: Integer): Integer;
begin
  Result := -1;

  var LHeaderH := HeaderHeightPx;
  if AY < LHeaderH then
  begin
    Exit;
  end;

  var LRowH := RowHeightPx;
  if LRowH <= 0 then
  begin
    Exit;
  end;

  var LIndex := (AY - LHeaderH) div LRowH;
  if (LIndex < 0) or (LIndex >= VisibleSubCount) then
  begin
    Exit;
  end;

  Result := LIndex;
end;

function TNavFlyoutContent.ItemAt(AY: Integer): TNavItem;
begin
  Result := nil;

  var LIndex := IndexAt(AY);
  if LIndex < 0 then
  begin
    Exit;
  end;

  var LCurrent := 0;
  for var LSub in FParentItem.SubItems do
  begin
    if not LSub.Visible then
    begin
      Continue;
    end;

    if LCurrent = LIndex then
    begin
      Result := LSub;
      Exit;
    end;

    Inc(LCurrent);
  end;
end;

function TNavFlyoutContent.PreferredSize: TSize;
begin
  var LTextLeft := MulDiv(NAV_TEXT_LEFT, CurrentPPI, 96);
  var LIconSize := MulDiv(NAV_ICON_SIZE, CurrentPPI, 96);
  var LIconGap := MulDiv(NAV_ICON_TEXT_GAP, CurrentPPI, 96);
  var LRightPad := MulDiv(NAV_RIGHT_PAD, CurrentPPI, 96);
  var LApproxCharW := MulDiv(7, CurrentPPI, 96);
  var LMinW := MulDiv(140, CurrentPPI, 96);
  var LMaxW := MulDiv(280, CurrentPPI, 96);

  var LMaxChars := 0;
  if FParentItem <> nil then
  begin
    for var LSub in FParentItem.SubItems do
    begin
      if LSub.Visible and (Length(LSub.Caption) > LMaxChars) then
      begin
        LMaxChars := Length(LSub.Caption);
      end;
    end;
  end;

  Result.cx := LTextLeft + LIconSize + LIconGap + LMaxChars * LApproxCharW + LRightPad;
  if Result.cx < LMinW then
  begin
    Result.cx := LMinW;
  end;
  if Result.cx > LMaxW then
  begin
    Result.cx := LMaxW;
  end;

  Result.cy := HeaderHeightPx + VisibleSubCount * RowHeightPx + MulDiv(2, CurrentPPI, 96);
end;

procedure TNavFlyoutContent.CMMouseLeave(var AMsg: TMessage);
begin
  inherited;

  if FHoverIndex >= 0 then
  begin
    FHoverIndex := -1;
    Invalidate;
  end;
end;

procedure TNavFlyoutContent.MouseMove(AShift: TShiftState; AX, AY: Integer);
begin
  inherited;

  var LIndex := IndexAt(AY);
  if LIndex <> FHoverIndex then
  begin
    FHoverIndex := LIndex;
    ChangeHotPart(LIndex);   { 항목 인덱스가 곧 부분 ID — "없음"인 -1 이 NO_PART 와 맞는다 }
    Invalidate;
  end;
end;

procedure TNavFlyoutContent.MouseUp(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer);
begin
  inherited;

  if AButton <> mbLeft then
  begin
    Exit;
  end;

  var LItem := ItemAt(AY);
  if (LItem = nil) or not LItem.Enabled then
  begin
    Exit;
  end;

  if Assigned(FOnItemPick) then
  begin
    FOnItemPick(Self, LItem);
  end;

  // TDropDownContent.CloseDropDown 과 동일한 패턴 — 콘텐츠가 스스로 호스트 팝업을 닫는다.
  if (Parent <> nil) and (Parent is TPopupControl) then
  begin
    TPopupControl(Parent).ClosePopup;
  end;
end;

procedure TNavFlyoutContent.DoPaintD2D(ACanvas: TD2DCanvas);
begin
  var LBodyStyle := ResolvedStyle(ssNormal);
  var LBg: TColor;
  ResolveStyleColor(LBodyStyle.Bg, Theme('menu.bg'), LBg);
  D2D.Clear(LBg);

  var LTextLeft := MulDiv(NAV_TEXT_LEFT, CurrentPPI, 96);
  var LRightPad := MulDiv(NAV_RIGHT_PAD, CurrentPPI, 96);
  var LHeaderH := HeaderHeightPx;

  if LHeaderH > 0 then
  begin
    var LHeaderFontSize := Font.Size - 1;
    if LHeaderFontSize < NAV_MIN_FONT_SIZE then
    begin
      LHeaderFontSize := NAV_MIN_FONT_SIZE;
    end;

    var LGroupFg: TColor;
    ResolveStyleColor(ResolvedPartStyle('group', ssNormal).Fg, Theme('nav.group.fg'), LGroupFg);

    D2D.SetFont(Font.Name, LHeaderFontSize);
    D2D.DrawTextRect(Rect(LTextLeft, 0, Width - LRightPad, LHeaderH), UpperCase(FParentItem.Caption),
      taLeftJustify, LGroupFg, 1.0, 0, True);
    D2D.SetFont(Font.Name, Font.Size);

    var LSepColor: TColor;
    ResolveStyleColor(ResolvedPartStyle('separator', ssNormal).BorderColor, Theme('border.subtle'), LSepColor);
    D2D.DrawHLine(0, Width, LHeaderH - 1, LSepColor);
  end;

  var LRowH := RowHeightPx;
  var LIconSize := MulDiv(NAV_ICON_SIZE, CurrentPPI, 96);
  var LIconGap := MulDiv(NAV_ICON_TEXT_GAP, CurrentPPI, 96);
  var LSelRadius := MulDiv(NAV_SEL_RADIUS, CurrentPPI, 96);
  var LSelLeftInset := MulDiv(NAV_SEL_LEFT_INSET, CurrentPPI, 96);
  var LSelRightInset := MulDiv(NAV_SEL_RIGHT_INSET, CurrentPPI, 96);
  var LSelTopInset := MulDiv(NAV_SEL_TOP_INSET, CurrentPPI, 96);
  var LSelBtmInset := MulDiv(NAV_SEL_BTM_INSET, CurrentPPI, 96);

  { ::item 부분 — 서브 항목 루프 밖에서 상태별 1회만 해석(핫패스 원칙). }
  var LItemSelStyle := ResolvedPartStyle('item', ssSelected);
  var LItemHoverStyle := ResolvedPartStyle('item', ssHover);
  var LItemNormStyle := ResolvedPartStyle('item', ssNormal);
  var LItemDisabledStyle := ResolvedPartStyle('item', ssDisabled);

  var LY := LHeaderH;
  var LIndex := 0;

  if FParentItem <> nil then
  begin
    for var LSub in FParentItem.SubItems do
    begin
      if not LSub.Visible then
      begin
        Continue;
      end;

      var LSelRect := Rect(LSelLeftInset, LY + LSelTopInset, Width - LSelRightInset, LY + LRowH - LSelBtmInset);
      var LSelected := (LSub.Key <> '') and (LSub.Key = FSelectedKey);
      var LFg: TColor;

      if not LSub.Enabled then
      begin
        ResolveStyleColor(LItemDisabledStyle.Fg, Theme('menu.item.disabled.fg'), LFg);
      end
      else
      if LSelected then
      begin
        var LSelBg: TColor;
        ResolveStyleColor(LItemSelStyle.Bg, Theme('nav.item.selected.bg'), LSelBg);
        D2D.FillRoundRect(LSelRect, LSelRadius, LSelBg);
        ResolveStyleColor(LItemSelStyle.Fg, Theme('nav.item.selected.fg'), LFg);
      end
      else
      begin
        { hover 배경은 진행률만큼 차오르고 빠진다 — "지금 hover 인가"로 보면 마우스가
          이미 빠져나간 항목을 그릴 수 없어 빠지는 전환이 사라진다. }
        var LHoverT: Single := 0;
        if LSub.Enabled then
        begin
          LHoverT := PartHoverAlpha(LIndex);
        end;

        if LHoverT > 0.001 then
        begin
          var LHoverBg: TColor;
          ResolveStyleColor(LItemHoverStyle.Bg, Theme('nav.item.hover.bg'), LHoverBg);
          D2D.FillRoundRect(LSelRect, LSelRadius, LHoverBg, LHoverT);
        end;

        ResolveStyleColor(LItemNormStyle.Fg, Theme('nav.item.fg'), LFg);
      end;

      var LX := LTextLeft;
      if LSub.IconName <> '' then
      begin
        { NavView 본체의 DrawItemIcon 과 같은 규칙(ImageIndex → IconName)을 따른다. }
        var LSubIcon := ItemIcon(FImages, LSub.ImageIndex, LSub.IconName);
        if Assigned(LSubIcon) then
        begin
          LSubIcon.DrawState(D2D, LX, LY + (LRowH - LIconSize) div 2, LIconSize, LFg, LSub.Enabled);
        end
        else
        begin
          SvgIcons.DrawState(LSub.IconName, D2D, LX, LY + (LRowH - LIconSize) div 2, LIconSize, LFg, LSub.Enabled);
        end;
        Inc(LX, LIconSize + LIconGap);
      end;

      D2D.DrawTextRect(Rect(LX, LY, Width - LRightPad, LY + LRowH), LSub.Caption, taLeftJustify, LFg, 1.0, 0, True);

      Inc(LY, LRowH);
      Inc(LIndex);
    end;
  end;

  // Windows 네이티브 룩 — 각진 모서리 + 얇은 테두리.
  var LOuterBorder: TColor;
  ResolveStyleColor(LBodyStyle.BorderColor, Theme('border'), LOuterBorder);
  D2D.DrawRect(ClientRect, LOuterBorder, 1.0, 1.0);
end;
{$ENDREGION}

{$REGION 'TNavHeader'}
constructor TNavHeader.Create(AOwner: TPersistent);
begin
  inherited Create(AOwner);

  FBgColor := clNone;
  FDividerColor := clNone;
  FHeight := 0;
  FIconColor := clNone;
  FIconName := '';
  FShape := nhsRoundTop;
  FShowDivider := True;
  FShowHamburger := True;
end;

procedure TNavHeader.Assign(ASource: TPersistent);
begin
  if ASource is TNavHeader then
  begin
    var LSrc := TNavHeader(ASource);
    FBgColor := LSrc.BgColor;
    FDividerColor := LSrc.DividerColor;
    FHeight := LSrc.Height;
    FIconColor := LSrc.IconColor;
    FIconName := LSrc.IconName;
    FShape := LSrc.Shape;
    FShowDivider := LSrc.ShowDivider;
    FShowHamburger := LSrc.ShowHamburger;
    Change(pcRelayout);

    Exit;
  end;

  inherited Assign(ASource);
end;

procedure TNavHeader.SetBgColor(const AValue: TColor);
begin
  if FBgColor <> AValue then
  begin
    FBgColor := AValue;
    Change(pcRepaint);
  end;
end;

procedure TNavHeader.SetDividerColor(const AValue: TColor);
begin
  if FDividerColor <> AValue then
  begin
    FDividerColor := AValue;
    Change(pcRepaint);
  end;
end;

procedure TNavHeader.SetHeight(const AValue: Integer);
begin
  var LValue := AValue;
  if LValue < 0 then
  begin
    LValue := 0;
  end;

  if FHeight <> LValue then
  begin
    FHeight := LValue;
    Change(pcRelayout);   // 헤더 높이는 뷰포트/스크롤에 영향 → 재배치
  end;
end;

procedure TNavHeader.SetIconColor(const AValue: TColor);
begin
  if FIconColor <> AValue then
  begin
    FIconColor := AValue;
    Change(pcRepaint);
  end;
end;

procedure TNavHeader.SetIconName(const AValue: string);
begin
  if FIconName <> AValue then
  begin
    FIconName := AValue;
    Change(pcRepaint);
  end;
end;

procedure TNavHeader.SetShape(const AValue: TNavHeaderShape);
begin
  if FShape <> AValue then
  begin
    FShape := AValue;
    Change(pcRepaint);
  end;
end;

procedure TNavHeader.SetShowDivider(const AValue: Boolean);
begin
  if FShowDivider <> AValue then
  begin
    FShowDivider := AValue;
    Change(pcRepaint);
  end;
end;

procedure TNavHeader.SetShowHamburger(const AValue: Boolean);
begin
  if FShowHamburger <> AValue then
  begin
    FShowHamburger := AValue;
    Change(pcRepaint);
  end;
end;
{$ENDREGION}

{$REGION 'TNavView'}
procedure TNavView.DrawItemIcon(AItem: TNavItem; AD2D: TD2DCanvas;
  AX, AY, ASize: Integer; AColor: TColor);
begin
  { ItemIcon 이 ImageIndex → IconName 순으로 해석한다(다른 SC 컨트롤과 동일 규칙). }
  var LIcon := ItemIcon(FImagesLink.Images, AItem.ImageIndex, AItem.IconName);
  if Assigned(LIcon) then
  begin
    LIcon.Draw(AD2D, AX, AY, ASize, AColor);
    Exit;
  end;

  SvgIcons.Draw(AItem.IconName, AD2D, AX, AY, ASize, AColor);
end;

function TNavView.GetImages: TImageList;
begin
  Result := FImagesLink.Images;
end;

procedure TNavView.SetImages(AValue: TImageList);
begin
  FImagesLink.Images := AValue;
end;

procedure TNavView.Notification(AComponent: TComponent; AOperation: TOperation);
begin
  inherited;

  { 이미지 리스트가 먼저 파괴되면 링크가 참조를 끊어 준다(dangling 방지). }
  if Assigned(FImagesLink) then
  begin
    FImagesLink.HandleNotification(AComponent, AOperation);
  end;

end;

function TNavView.TakesEntry: Boolean;
begin
  Result := False;
end;

constructor TNavView.Create(AOwner: TComponent);
begin
  inherited;

  FImagesLink := TImageListLink.Create(Self);
  FItems := TNavItems.Create(Self);
  FFooterItems := TNavItems.Create(Self);
  FVisual := TList<TNavVisualRow>.Create;
  FVisualFooter := TList<TNavVisualRow>.Create;
  FKeyIndex := -1;

  { 주의: 탐색 창을 <b>탭 순서에 넣는다</b>(베이스 기본은 False). 내비게이션은 앱의 주
    이동 수단이라 키보드로 닿을 수 있어야 한다.
    주의: 기존 폼의 <b>탭 순서가 한 자리 늘어난다</b>. 탐색 창 전체가 <b>탭 스톱 하나</b>이고
    항목 사이는 화살표로 옮긴다(WAI-ARIA navigation 패턴). }
  TabStop := True;

  { 주의: 탐색 창은 <b>크롬</b>이지 입력 폼이 아니다 — compact 밀도 범위로 선언한다
    (IDensityScope). 헤더의 검색 상자는 입력 컨트롤이라 기본 밀도에서는 본문
    크기(14px=10pt)를 쓰는데, 항목·메뉴는 caption(12px=9pt)이라 검색 글자만
    한 단계 커 보였다. 항목 높이는 이 컨트롤이 직접 재므로 영향받지 않는다. }
  Density := cdCompact;

  FAnimateCollapse := True;
  FAnimItem := nil;
  FCompactWidth := 50;
  FIndent := 10;
  FDisplayMode := nvmExpanded;
  FFooterHeight := 0;
  FFooterHoverIndex := -1;
  FHeader := TNavHeader.Create(Self);
  FHeader.OnChanged := HeaderChanged;
  FHeaderHeight := MulDiv(NAV_HEADER_HEIGHT, CurrentPPI, 96);
  FHoverIndex := -1;
  FMaxWidth := 380;
  FMinWidth := 170;
  FResizable := True;
  FResizeStartWidth := 0;
  FResizeStartX := 0;
  FResizing := False;
  FSavedWidth := 0;
  FScrollFrom := 0;
  FScrollTo := 0;
  FScrollHoldTimerId := 0;
  FSearchMinChars := 2;
  FSearchText := '';
  FSelectedKey := '';
  FShowAccentBar := False;
  FShowHeader := True;
  FShowScrollDownArrow := False;
  FShowScrollUpArrow := False;
  FShowSearch := False;

  // 세로 스크롤만 사용한다 — 콘텐츠 폭은 Rebuild 에서 항상 클라이언트 폭으로 맞추므로 가로
  // 스크롤은 원래도 발생하지 않지만, 베이스 기본값을 명시적으로 고정해 의도를 분명히 한다.
  ScrollBarVisible := sbvVertical;

  { 팔레트에서 끌지 않고 눌러 놓으면 생성자의 크기가 그대로 쓰인다 — 0×0 이면 폼에서 보이지 않는다. }
  Width := 240;
  Height := 400;
end;

destructor TNavView.Destroy;
begin
  // ShowSubFlyout 모달 루프(ShowAt) 도중 호스트 폼이 닫혀 이 컨트롤이 파괴되는 경우를 대비한
  // 생존 플래그 — 루프 복귀 후 이미 해제된 Self 필드를 만지지 않도록 여기서 끈다
  // (TCustomDropDownButton.Destroy 와 동일한 방어 패턴).
  if FFlyoutAliveFlag <> nil then
  begin
    FFlyoutAliveFlag^ := False;
  end;

  // 열려 있는 flyout 을 실제로 닫는다 — 생존 플래그만으로는 크래시만 막을 뿐, 소유자 없는 팝업
  // 창이 화면에 남아 계속 메시지를 펌프한다. SetDisplayMode(Compact 이탈) 와 동일한 정리.
  if FActiveFlyoutPopup <> nil then
  begin
    TPopupControl(FActiveFlyoutPopup).ClosePopup;
  end;

  // 핸들이 아직 유효할 때 타이머를 정리한다(컨트롤 파괴/폼 종료 시 안전).
  if HandleAllocated then
  begin
    KillScrollHoldTimer;
    TAnimEngine.Cancel(FScrollAnim);
  end;

  // 진행 중인 reveal 애니를 먼저 해제한다(TValueAnimator.Destroy 가 내부 생존 플래그로
  // 콜백 재진입까지 방어하므로 순서 자체는 중요하지 않지만, FAnimItem 을 더 이상 참조하지
  // 않는 상태로 명시적으로 정리한다).
  { 진행 중인 애니메이션을 끊는다(엔진이 대상 파괴도 감시하지만 명시적으로). }
  TAnimate.Stop(Self);
  FAnimItem := nil;

  { 주의: 컨트롤 행에 올린 자식을 <b>먼저</b> 놓아 준다. 두 가지를 동시에 막는다:
    ① inherited(TWinControl.Destroy)는 자식 컨트롤을 소유와 무관하게 파괴한다 — 놓아 주지
       않으면 앱이 소유한 콤보가 우리와 함께 사라진다.
    ② 그때 오는 opRemove 알림이 이미 해제된 FItems 를 훑어 종료 시 AV 가 났다. }

  FreeAndNil(FVisualFooter);
  FreeAndNil(FVisual);
  FreeAndNil(FFooterItems);
  FreeAndNil(FItems);
  FreeAndNil(FHeader);
  FreeAndNil(FImagesLink);

  // 참조만 nil — inherited(TComponent.Destroy)가 Owner=Self 인 자식 컨트롤(FSearchBox)을 파괴한다.
  FSearchBox := nil;
  inherited;
end;

procedure TNavView.DoAfterCreateWnd;
begin
  inherited;

  // 헤더 인라인 검색 자식 — 윈도우 핸들이 필요한 속성(SetFocus 등)을 다루므로 핸들 생성 후인
  // 여기서 만든다. Parent 를 Create 직후 가장 먼저 지정한다(동적 컨트롤 생성 규칙).
  FSearchBox := TSearchBox.Create(Self);
  FSearchBox.Parent := Self;
  FSearchBox.OnTextChanged := MapEvent(FSearchBox,
    procedure(ASender: TObject; const AText: string)
    begin
      DoSearchTextChanged(AText);
    end);
  FSearchBox.OnSearchKeyDown := DoSearchBoxKeyDown;
  // Placeholder/PlaceholderKey 는 지정하지 않는다 — TSearchBox 생성자 기본값(PlaceholderKey=
  // 'nav.filter_hint')이 이미 Vcl.TreeView 의 동일 목적 검색창과 같은 문구·언어 전환을 제공한다.

  LayoutSearchBox;
end;

function TNavView.AddGroup(const ACaption: string): TNavItem;
begin
  Result := FItems.Add;
  Result.Caption := ACaption;
  Result.Kind := nikGroupHeader;
end;

function TNavView.AddItem(const AKey, ACaption: string; const AIcon: string;
  const ABadge: string): TNavItem;
begin
  Result := FItems.Add;
  Result.Key := AKey;
  Result.Caption := ACaption;
  Result.IconName := AIcon;
  Result.Badge := ABadge;
  Result.Kind := nikItem;
end;

function TNavView.AddSeparator: TNavItem;
begin
  Result := FItems.Add;
  Result.Kind := nikSeparator;
end;

procedure TNavView.AppendVisualList(AList: TNavItems; var AY: Integer;
  ATarget: TList<TNavVisualRow>; AApplyFilter: Boolean);
begin
  var LFilterActive := AApplyFilter and IsFilterActive;
  var LFilterText := Trim(FSearchText);
  var LSectionCollapsed := False;
  var LSectionVisible := True;
  // 그룹 헤더를 만난 뒤(다음 그룹 헤더 전까지)인지 — 렌더 들여쓰기 계산 전용. 이 목록(AList) 안에서
  // 한 번이라도 헤더를 지나면 계속 True(같은 목록에 헤더가 여러 개면 각 섹션 전부 들여쓰기 대상).
  var LInSection := False;

  for var I := 0 to AList.Count - 1 do
  begin
    var LItem := AList[I];

    if not LItem.Visible then
    begin
      Continue;
    end;

    if LItem.Kind = nikGroupHeader then
    begin
      // 그룹 헤더 자신은 들여쓰지 않는다(Indent=0) — 이후 섹션 항목만 한 단계 들여쓴다.
      LInSection := True;

      if LFilterActive then
      begin
        // 필터 중엔 Collapsed 를 무시 — 이 섹션(다음 헤더 전까지)에 매칭 항목이 있을 때만 헤더를 표시한다.
        LSectionVisible := SectionHasMatch(AList, I + 1, LFilterText);
        if LSectionVisible then
        begin
          AppendVisualRow(LItem, 0, 0, AY, ATarget);
        end;
      end
      else
      begin
        // 이 헤더 자신은 항상 표시 — 이후 항목들의 표시 여부만 갱신한다.
        // 주의: Compact 에서는 접힘을 무시한다 — 헤더가 선으로만 보여, 접힌 섹션은 아이콘이 사라진 채 다시 펼칠
        //   표시가 없다. Collapsed 는 그대로 두므로 Expanded 로 돌아오면 접힌 채로 보인다.
        LSectionCollapsed := LItem.Collapsed and (FDisplayMode <> nvmCompact);
        AppendVisualRow(LItem, 0, 0, AY, ATarget);
      end;

      Continue;
    end;

    // 섹션 안(그룹 헤더 다음)이면 한 단계, 밖(최상위 목록에 헤더가 없는 경우)이면 Depth 그대로.
    var LSectionIndentBump := Ord(LInSection);

    if LItem.Kind = nikSeparator then
    begin
      // 구분선은 필터 중엔 숨긴다(프리뷰 기준).
      if LFilterActive or LSectionCollapsed then
      begin
        Continue;
      end;

      AppendVisualRow(LItem, 0, LSectionIndentBump, AY, ATarget);
      Continue;
    end;

    // nikItem
    if LFilterActive then
    begin
      if not LSectionVisible then
      begin
        Continue;
      end;

      var LSelfMatch := System.StrUtils.ContainsText(LItem.Caption, LFilterText);
      var LHasSubMatch := False;

      for var LSub in LItem.SubItems do
      begin
        if LSub.Visible and System.StrUtils.ContainsText(LSub.Caption, LFilterText) then
        begin
          LHasSubMatch := True;
          Break;
        end;
      end;

      if not (LSelfMatch or LHasSubMatch) then
      begin
        Continue;
      end;

      AppendVisualRow(LItem, 0, LSectionIndentBump, AY, ATarget);

      // 매칭 서브만 강제로 펼쳐 보인다(부모의 영구 Collapsed 상태는 건드리지 않는다).
      // Compact 에선 레일에 최상위 아이콘만 두고 서브는 flyout 팝업(ShowSubFlyout)으로 옮긴다 —
      // 인라인으로 이어 붙이지 않는다.
      if FDisplayMode <> nvmCompact then
      begin
        for var LSub in LItem.SubItems do
        begin
          if LSub.Visible and System.StrUtils.ContainsText(LSub.Caption, LFilterText) then
          begin
            AppendVisualRow(LSub, 1, 1 + LSectionIndentBump, AY, ATarget);
          end;
        end;
      end;
    end
    else
    begin
      if LSectionCollapsed then
      begin
        Continue;
      end;

      AppendVisualRow(LItem, 0, LSectionIndentBump, AY, ATarget);

      // 서브 항목은 부모(LItem)가 열린(Collapsed=False) 상태일 때만 깊이 1로 이어 붙인다.
      // Compact 에선 레일에 최상위 아이콘만 두고 서브는 flyout 팝업(ShowSubFlyout)으로 옮긴다.
      if (FDisplayMode <> nvmCompact) and not LItem.Collapsed and (LItem.SubItems.Count > 0) then
      begin
        for var LSub in LItem.SubItems do
        begin
          if LSub.Visible then
          begin
            AppendVisualRow(LSub, 1, 1 + LSectionIndentBump, AY, ATarget);
          end;
        end;
      end;
    end;
  end;
end;

function TNavView.SectionHasMatch(AList: TNavItems; AStartIndex: Integer;
  const AFilterText: string): Boolean;
begin
  Result := False;

  for var I := AStartIndex to AList.Count - 1 do
  begin
    var LItem := AList[I];

    if LItem.Kind = nikGroupHeader then
    begin
      Break;
    end;

    if not LItem.Visible or (LItem.Kind = nikSeparator) then
    begin
      Continue;
    end;

    if System.StrUtils.ContainsText(LItem.Caption, AFilterText) then
    begin
      Result := True;
      Break;
    end;

    for var LSub in LItem.SubItems do
    begin
      if LSub.Visible and System.StrUtils.ContainsText(LSub.Caption, AFilterText) then
      begin
        Result := True;
        Break;
      end;
    end;

    if Result then
    begin
      Break;
    end;
  end;
end;

procedure TNavView.AppendVisualRow(AItem: TNavItem; ADepth, AIndent: Integer; var AY: Integer;
  ATarget: TList<TNavVisualRow>);
begin
  var LRow: TNavVisualRow;
  LRow.Item := AItem;
  LRow.Depth := ADepth;
  LRow.Indent := AIndent;
  LRow.Y := AY;
  LRow.H := RowHeightForItem(AItem);

  ATarget.Add(LRow);
  Inc(AY, LRow.H);
end;

function TNavView.DesignItemAt(AX, AY: Integer): TPersistent;
begin
  Result := ItemAtY(AY);
end;

function TNavView.ItemAtY(AY: Integer): TNavItem;
begin
  Result := nil;

  var LIndex := RowIndexAtY(AY);
  if LIndex >= 0 then
  begin
    Result := FVisual[LIndex].Item;
  end;
end;

function TNavView.RowIndexAtY(AY: Integer): Integer;
begin
  Result := -1;

  // 헤더 영역(스크롤 무관 고정)은 항목 행이 아니다 — 별도 히트테스트(HeaderHamburgerRect 등)로 처리.
  if AY < EffectiveHeaderHeight then
  begin
    Exit;
  end;

  var LContentY := AY - EffectiveHeaderHeight + ScrollTop;
  for var I := 0 to FVisual.Count - 1 do
  begin
    var LRow := FVisual[I];
    if (LContentY >= LRow.Y) and (LContentY < LRow.Y + LRow.H) then
    begin
      Result := I;
      Break;
    end;
  end;
end;

function TNavView.RowHeightForItem(AItem: TNavItem): Integer;
begin
  if AItem = nil then
  begin
    Result := RowHeightFor(nikItem);
    Exit;
  end;

  Result := RowHeightFor(AItem.Kind);
end;

function TNavView.RowHeightFor(AKind: TNavItemKind): Integer;
begin
  case AKind of
    nikGroupHeader:
    begin
      Result := MulDiv(NAV_GROUP_HEADER_HEIGHT, CurrentPPI, 96);
    end;

    nikSeparator:
    begin
      Result := MulDiv(NAV_SEPARATOR_HEIGHT, CurrentPPI, 96);
    end;
  else
    Result := MulDiv(NAV_ITEM_HEIGHT, CurrentPPI, 96);
  end;
end;

function TNavView.EffectiveHeaderHeight: Integer;
begin
  Result := 0;
  if not FShowHeader then
  begin
    Exit;
  end;

  { Header.Height(96DPI 논리값)가 지정되면 그 값을 우선한다. 0 이면 기본 높이. }
  if Assigned(FHeader) and (FHeader.Height > 0) then
  begin
    Result := MulDiv(FHeader.Height, CurrentPPI, 96);
  end
  else
  begin
    Result := FHeaderHeight;
  end;
end;

procedure TNavView.HeaderChanged(ASender: TObject);
begin
  { 색·아이콘 변경(pcRepaint)은 재도색만, 높이 변경(pcRelayout)은 뷰포트·검색창 재배치까지. }
  if (ASender is TProperty) and (TProperty(ASender).LastChange = pcRepaint) then
  begin
    Invalidate;

    Exit;
  end;

  LayoutSearchBox;
  Rebuild;
  Invalidate;
end;

procedure TNavView.SetHeader(const AValue: TNavHeader);
begin
  FHeader.Assign(AValue);
end;

procedure TNavView.FlyoutItemPick(ASender: TObject; AItem: TNavItem);
begin
  SelectLeafItem(AItem);
end;

function TNavView.FooterRowIndexAtY(AY: Integer): Integer;
begin
  Result := -1;

  var LStripRect := FooterStripRect;
  if (LStripRect.Height <= 0) or (AY < LStripRect.Top) or (AY >= LStripRect.Bottom) then
  begin
    Exit;
  end;

  var LFooterY := AY - LStripRect.Top;
  for var I := 0 to FVisualFooter.Count - 1 do
  begin
    var LRow := FVisualFooter[I];
    if (LFooterY >= LRow.Y) and (LFooterY < LRow.Y + LRow.H) then
    begin
      Result := I;
      Break;
    end;
  end;
end;

function TNavView.FooterStripRect: TRect;
begin
  Result := ContentRect;
  Result.Top := Result.Bottom - FFooterHeight;
end;

function TNavView.HeaderHamburgerRect: TRect;
begin
  var LSize := EffectiveHeaderHeight;

  Result := Rect(0, 0, LSize, LSize);
end;

function TNavView.HeaderSearchBoxRect: TRect;
begin
  Result := Rect(0, 0, 0, 0);

  if not (FShowSearch and FShowHeader and (FDisplayMode <> nvmCompact)) then
  begin
    Exit;
  end;

  var LMargin := MulDiv(NAV_SEARCH_MARGIN, CurrentPPI, 96);
  var LSearchHeight := MulDiv(NAV_SEARCH_HEIGHT, CurrentPPI, 96);
  // 햄버거를 숨기면 그 자리까지 검색창이 차지한다.
  var LLeft := LMargin;
  if FHeader.ShowHamburger then
  begin
    LLeft := HeaderHamburgerRect.Right + LMargin;
  end;
  var LTop := (FHeaderHeight - LSearchHeight) div 2;

  if Width - LMargin <= LLeft then
  begin
    Exit;
  end;

  Result := Rect(LLeft, LTop, Width - LMargin, LTop + LSearchHeight);
end;

procedure TNavView.LayoutSearchBox;
begin
  if not Assigned(FSearchBox) then
  begin
    Exit;
  end;

  var LRect := HeaderSearchBoxRect;
  if LRect.Right > LRect.Left then
  begin
    FSearchBox.Visible := True;
    FSearchBox.SetBounds(LRect.Left, LRect.Top, LRect.Width, LRect.Height);
    // 입력칸 모양(입력 배경 + 얇은 테두리, 돋보기는 오른쪽) — 포커스가 있든 없든 같다.
    FSearchBox.FillOnFocusOnly := False;
    FSearchBox.BackColor := Theme('input.bg');
    FSearchBox.IconAtRight := True;
  end
  else
  begin
    FSearchBox.Visible := False;
  end;
end;

function TNavView.IsFilterActive: Boolean;
begin
  Result := Length(Trim(FSearchText)) >= FSearchMinChars;
end;

function TNavView.IsVisuallyExpanded(AItem: TNavItem): Boolean;
begin
  if FAnimItem = AItem then
  begin
    // reveal 애니 진행 중 — 콘텐츠 reveal 방향(FAnimExpanding)을 즉시 반영해 chevron 이 애니
    // 시작 순간부터 콘텐츠와 같은 방향을 가리키게 한다(접힘 완료까지 기다리지 않음).
    Result := FAnimExpanding;
  end
  else
  begin
    Result := not AItem.Collapsed;
  end;
end;

function TNavView.ScrollViewportRect: TRect;
begin
  Result := ContentRect;
  Result.Top := EffectiveHeaderHeight;
  Result.Bottom := Result.Bottom - FFooterHeight;
end;

function TNavView.ScrollArrowUpRect: TRect;
begin
  var LArrowHeight := MulDiv(NAV_SCROLL_ARROW_HEIGHT, CurrentPPI, 96);
  var LTop := EffectiveHeaderHeight;

  Result := Rect(0, LTop, ScrollArrowZoneRight, LTop + LArrowHeight);
end;

function TNavView.ScrollArrowDownRect: TRect;
begin
  var LArrowHeight := MulDiv(NAV_SCROLL_ARROW_HEIGHT, CurrentPPI, 96);
  var LBottom := Height - FFooterHeight;

  Result := Rect(0, LBottom - LArrowHeight, ScrollArrowZoneRight, LBottom);
end;

function TNavView.ScrollArrowZoneRight: Integer;
begin
  { 스크롤 페이드 존의 우측 한계 — 스크롤바 띠는 침범하지 않는다.
    페이드는 스크롤바보다 나중에 그려지므로 Width 까지 덮으면 스크롤바 상·하단
    (화살표·썸 끝)이 nav.bg 로 덧칠돼 흐려진다. }
  Result := Width;

  if not HasVScroll then
  begin
    Exit;
  end;

  // 확장 폭으로 비켜 둔다 — 호버하면 띠가 안쪽으로 넓어지므로 얇은 폭만 비키면 넓어진
  // 띠의 화살표를 다시 덧칠한다.
  Result := ScrollBarBoundsRect.Right - TScrollBarRenderer.ExpandedThickness(CurrentPPI);
  if Result < 0 then
  begin
    Result := 0;
  end;
end;

function TNavView.ScrollBarBoundsRect: TRect;
begin
  Result := ScrollViewportRect;

  // 우측 리사이즈 그립이 활성 상태(Resizable + Expanded)면 스크롤바 트랙 우측을 그립 시작
  // 위치까지 좁혀 두 히트/렌더 영역이 겹치지 않게 한다(그립이 스크롤바 바깥쪽에 위치).
  var LGripRect := ResizeGripRect;
  if LGripRect.Right > LGripRect.Left then
  begin
    Result.Right := LGripRect.Left;
  end;
end;

procedure TNavView.Scrolled;
begin
  inherited;

  UpdateScrollArrows;
end;

procedure TNavView.UpdateScrollArrows;
begin
  if not HandleAllocated then
  begin
    Exit;
  end;

  var LViewportHeight := ScrollViewportRect.Height;
  var LHasOverflow := ContentHeight > LViewportHeight;
  var LMaxScrollTop := Max(0, ContentHeight - LViewportHeight);

  var LShowUp := LHasOverflow and (ScrollTop > 0);
  var LShowDown := LHasOverflow and (ScrollTop < LMaxScrollTop);

  if (LShowUp <> FShowScrollUpArrow) or (LShowDown <> FShowScrollDownArrow) then
  begin
    FShowScrollUpArrow := LShowUp;
    FShowScrollDownArrow := LShowDown;
    Invalidate;
  end;

  // 화살표가 사라진 방향으로 호버 연속 스크롤 중이었다면(예: 스크롤 끝에 도달) 타이머를 정리한다.
  if FScrollHoldTimerId = NAV_TIMER_HOLD_UP then
  begin
    if not FShowScrollUpArrow then
    begin
      KillScrollHoldTimer;
    end;
  end
  else
  if FScrollHoldTimerId = NAV_TIMER_HOLD_DOWN then
  begin
    if not FShowScrollDownArrow then
    begin
      KillScrollHoldTimer;
    end;
  end;
end;

procedure TNavView.Rebuild;
begin
  // 외부 트리거(SetItems/ApplyFilter/DisplayMode 변경/DPI 변경 등)로 진행 중이던 reveal 애니가
  // 무효화될 수 있다(FAnimItem 이 가리키던 항목이 해제되거나 FAnimBlockH/Top 이 옛 배치를 가리킴).
  // 안전하게 정지(콜백 없음)하고 애니 없이 이 Rebuild 결과로 확정한다.
  if FAnimItem <> nil then
  begin
    TAnimate.Stop(Self);

    FAnimItem := nil;
  end;

  { 보이는 행이 달라진다 — 키보드 자리는 번호가 아니라 항목을 따라간다. 번호로 두면 숨긴 항목의 표시가 그 자리로 올라온
    다른 항목에 남는다. 항목은 이미 해제됐을 수 있어 같은 것인지만 견준다. }
  var LKeyItem: TNavItem := nil;
  if (FKeyIndex >= 0) and (FKeyIndex < FVisual.Count) then
  begin
    LKeyItem := FVisual[FKeyIndex].Item;
  end;

  FKeyIndex := -1;
  FVisual.Clear;
  FVisualFooter.Clear;

  // Footer 는 스크롤 콘텐츠에서 분리된 하단 고정 스트립이다 — 검색 필터를 적용하지 않고
  // (AApplyFilter=False) 항상 전체를 표시하며, 높이(FFooterHeight)를 먼저 확정해야 이어지는
  // SetContentSize/UpdateScrollArrows 가 참조하는 ScrollViewportRect(하단이 이 높이만큼 줄어듦)가
  // 올바르게 계산된다.
  // 항목을 가장자리에서 띄웠으면(ItemInset) 목록의 위아래도 같은 만큼 띄운다.
  var LRoom := MulDiv(FItemInset, CurrentPPI, 96);
  var LFooterY := LRoom;
  AppendVisualList(FFooterItems, LFooterY, FVisualFooter, False);
  FFooterHeight := if FVisualFooter.Count > 0 then LFooterY + LRoom else 0;

  var LY := LRoom;
  AppendVisualList(FItems, LY, FVisual, True);
  if Assigned(LKeyItem) then
  begin
    for var I := 0 to FVisual.Count - 1 do
    begin
      if (FVisual[I].Item = LKeyItem) and KeyRowSelectable(I) then
      begin
        FKeyIndex := I;
        Break;
      end;
    end;
  end;

  Inc(LY, LRoom);

  SetContentSize(Width, LY);
  UpdateScrollArrows;
  Invalidate;
end;

procedure TNavView.ApplyFilter;
begin
  // 필터 상태(FSearchText/SearchMinChars)는 AppendVisualList 가 직접 참조하므로,
  // 여기서는 표시 목록을 다시 만드는 것으로 충분하다.
  Rebuild;
end;

{ 항목 트리를 평평하게 훑는다(자기 자신 → 서브 항목). Key 가 빈 항목은 건너뛴다. }
procedure NavCollectCollapsed(AItems: TNavItems; AList: TJsonArray);
begin
  if not Assigned(AItems) then
  begin
    Exit;
  end;

  for var I := 0 to AItems.Count - 1 do
  begin
    var LItem := AItems[I];
    if (LItem.Key <> '') and LItem.Collapsed then
    begin
      AList.Add(LItem.Key);
    end;

    NavCollectCollapsed(LItem.SubItems, AList);
  end;
end;

{ 저장된 접힘 키 집합을 적용한다. 목록에 없으면 펼침 — 저장이 접힘만 담기 때문이다. }
procedure NavApplyCollapsed(AItems: TNavItems; AKeys: TStringList);
begin
  if not Assigned(AItems) then
  begin
    Exit;
  end;

  for var I := 0 to AItems.Count - 1 do
  begin
    var LItem := AItems[I];
    if LItem.Key <> '' then
    begin
      LItem.Collapsed := AKeys.IndexOf(LItem.Key) >= 0;
    end;

    NavApplyCollapsed(LItem.SubItems, AKeys);
  end;
end;

function TNavView.SaveLayout: string;
begin
  { 주의: JSON 은 이 유닛이 이미 쓰는 System.Json 으로 다룬다 — System.JSON 을 함께 uses 하면
    TJsonObject 라는 <b>같은 이름</b>이 둘이 되어 나중에 적은 쪽이 앞의 것을 가린다. }
  var LRoot := TJsonObject.Create;
  try
    LRoot.I['v'] := 1;
    LRoot.S['selected'] := FSelectedKey;
    LRoot.I['mode'] := Ord(FDisplayMode);

    { 접힌 것만 담는다 — 펼침이 기본이라 목록이 짧아지고, 새로 생긴 항목은 자연히 펼침이 된다. }
    var LCollapsed := LRoot.A['collapsed'];
    NavCollectCollapsed(FItems, LCollapsed);
    NavCollectCollapsed(FFooterItems, LCollapsed);

    Result := LRoot.ToJSON;
  finally
    LRoot.Free;
  end;
end;

procedure TNavView.LoadLayout(const AJson: string);
begin
  if Trim(AJson) = '' then
  begin
    Exit;
  end;

  var LBase: TJsonBaseObject;
  try
    LBase := TJsonBaseObject.Parse(AJson);
  except
    on E: EJsonException do
    begin
      { 설정 파일이 손상됐을 뿐이다 — 배치만 못 되돌리고 나머지는 그대로 쓴다. }
      TLog.Instance.Warn(SRes(@SNavViewLayoutJsonReadFailedFormat, [E.Message]), 'UI');

      Exit;
    end;
  end;

  if not (LBase is TJsonObject) then
  begin
    LBase.Free;

    Exit;
  end;

  var LRoot := TJsonObject(LBase);
  try
    if LRoot.Contains('collapsed') then
    begin
      var LKeys := TStringList.Create;
      try
        LKeys.CaseSensitive := False;

        var LArr := LRoot.A['collapsed'];
        for var I := 0 to LArr.Count - 1 do
        begin
          var LKey := LArr.S[I];
          if LKey <> '' then
          begin
            LKeys.Add(LKey);
          end;
        end;

        NavApplyCollapsed(FItems, LKeys);
        NavApplyCollapsed(FFooterItems, LKeys);
      finally
        LKeys.Free;
      end;
    end;

    if LRoot.Contains('mode') then
    begin
      var LMode := LRoot.I['mode'];
      if (LMode >= Ord(Low(TNavDisplayMode))) and (LMode <= Ord(High(TNavDisplayMode))) then
      begin
        DisplayMode := TNavDisplayMode(LMode);
      end;
    end;

    if LRoot.Contains('selected') then
    begin
      SelectedKey := LRoot.S['selected'];
    end;
  finally
    LRoot.Free;
  end;

  Rebuild;
end;

procedure TNavView.ToggleCompact;
begin
  if FDisplayMode = nvmCompact then
  begin
    SetDisplayMode(nvmExpanded);
  end
  else
  begin
    SetDisplayMode(nvmCompact);
  end;
end;

procedure TNavView.SetFooterItemsColl(AValue: TNavItems);
begin
  FFooterItems.Assign(AValue);
  Rebuild;
end;

function TNavView.IsItemsStored: Boolean;
begin
  Result := FItems.Count > 0;
end;

function TNavView.IsFooterItemsStored: Boolean;
begin
  Result := FFooterItems.Count > 0;
end;

procedure TNavView.SetItemsColl(AValue: TNavItems);
begin
  FItems.Assign(AValue);
  Rebuild;
end;

function TNavView.DefToItem(const ADef: TNavItemDef; ATarget: TNavItems): TNavItem;
begin
  Result := ATarget.Add;
  Result.Kind := ADef.Kind;
  Result.Key := ADef.Key;
  Result.Caption := ADef.Caption;
  Result.IconName := ADef.IconName;
  Result.Badge := ADef.Badge;
  Result.Shortcut := ADef.Shortcut;
  Result.Enabled := ADef.Enabled;
  Result.Visible := ADef.Visible;
  Result.Collapsed := ADef.Collapsed;
  Result.Tag := ADef.Tag;
  Result.UserData := ADef.UserData;

  for var LSubDef in ADef.SubItems do
  begin
    DefToItem(LSubDef, Result.SubItems);
  end;
end;

procedure TNavView.SetFooterItems(const ADefs: array of TNavItemDef);
begin
  FFooterItems.Clear;

  for var LDef in ADefs do
  begin
    DefToItem(LDef, FFooterItems);
  end;

  Rebuild;
end;

procedure TNavView.SetItems(const ADefs: array of TNavItemDef);
begin
  FItems.Clear;

  for var LDef in ADefs do
  begin
    DefToItem(LDef, FItems);
  end;

  Rebuild;
end;

procedure TNavView.JsonToItems(AArr: TJsonArray; ATarget: TNavItems);
begin
  if not Assigned(AArr) then
  begin
    Exit;
  end;

  for var I := 0 to AArr.Count - 1 do
  begin
    var LObj := AArr.O[I];

    if not Assigned(LObj) then
    begin
      Continue;
    end;

    var LItem := ATarget.Add;
    try
      LItem.Kind := TNavItemKind.FromString(LObj.S['kind']);
      LItem.Key := LObj.S['key'];
      LItem.Caption := LObj.S['caption'];
      LItem.IconName := LObj.S['icon'];
      LItem.Badge := LObj.S['badge'];
      LItem.MenuId := LObj.S['menuId'];
      LItem.Tag := LObj.I['tag'];

      if LObj.Contains('enabled') then
      begin
        LItem.Enabled := LObj.B['enabled'];
      end
      else
      begin
        LItem.Enabled := True;
      end;

      if LObj.Contains('visible') then
      begin
        LItem.Visible := LObj.B['visible'];
      end
      else
      begin
        LItem.Visible := True;
      end;

      LItem.Collapsed := LObj.B['collapsed'];

      if LObj.Contains('userData') and Assigned(LObj.O['userData']) then
      begin
        LItem.UserData := LObj.O['userData'];
      end;

      if LObj.Contains('items') then
      begin
        JsonToItems(LObj.A['items'], LItem.SubItems);
      end;
    except
      { 주의: TCollectionItem 은 태어날 때부터 컬렉션 소유다 — 실패하면 <b>지운다</b>
        ("성공한 뒤에 옮기는" 방식은 성립하지 않는다). }
      LItem.Free;
      raise;
    end;
  end;
end;

procedure TNavView.LoadFromJsonObject(const ADoc: TJsonObject);
begin
  if not Assigned(ADoc) then
  begin
    Exit;
  end;

  { 파싱이 실패해도 화면 목록이 반쯤 바뀌어 있으면 안 된다 — 임시 컬렉션에 다 채운 뒤
    한 번에 옮긴다. 주인 없는(owner=nil) 컬렉션이라 폼 디자이너와 무관하다. }
  var LNewItems := TNavItems.Create(nil);
  var LNewFooter := TNavItems.Create(nil);
  try
    if ADoc.Contains('items') then
    begin
      JsonToItems(ADoc.A['items'], LNewItems);
    end;

    if ADoc.Contains('footer') then
    begin
      JsonToItems(ADoc.A['footer'], LNewFooter);
    end;
  except
    LNewItems.Free;
    LNewFooter.Free;
    raise;
  end;

  // 여기부터는 실패하지 않음 — 기존 목록을 새 목록으로 원자적 교체
  try
    FItems.Assign(LNewItems);
    FFooterItems.Assign(LNewFooter);
  finally
    LNewItems.Free;
    LNewFooter.Free;
  end;

  Rebuild;
end;

procedure TNavView.LoadFromJSON(const AJson: string);
begin
  var LBase := TJsonObject.Parse(AJson);
  try
    if not (LBase is TJsonObject) then
    begin
      raise ENavViewError.Create(SRes(@SNavViewLoadFromJsonRootNotObject));
    end;

    LoadFromJsonObject(TJsonObject(LBase));
  finally
    LBase.Free;
  end;
end;

procedure TNavView.LoadFromJSON(const AStream: TStream);
begin
  var LBase := TJsonObject.ParseFromStream(AStream);
  try
    if not (LBase is TJsonObject) then
    begin
      raise ENavViewError.Create(SRes(@SNavViewLoadFromJsonRootNotObject));
    end;

    LoadFromJsonObject(TJsonObject(LBase));
  finally
    LBase.Free;
  end;
end;

procedure TNavView.LoadFromJSON(const AJsonObject: TJsonObject);
begin
  if not Assigned(AJsonObject) then
  begin
    Exit;
  end;

  LoadFromJsonObject(AJsonObject);   // 호출측 소유 — Free 하지 않는다
end;

procedure TNavView.LoadFromJSONFile(const AFileName: string);
begin
  LoadFromJSON(TFile.ReadAllText(AFileName, TEncoding.UTF8));
end;

procedure TNavView.ChangeScale(M, D: Integer; isDpiChange: Boolean);
begin
  // 물리 픽셀로 보관하는 자체 메트릭을 새 배율로 재계산(CompactWidth/MinWidth/MaxWidth 는
  // 96DPI 논리값으로 보관되어 사용 시점에 MulDiv 하므로 여기서 재계산하지 않는다).
  FHeaderHeight := MulDiv(FHeaderHeight, M, D);
  if FSavedWidth > 0 then
  begin
    FSavedWidth := MulDiv(FSavedWidth, M, D);
  end;

  inherited;

  // FVisual 의 행 Y/H 와 ContentHeight 는 Rebuild 시점의 PPI 로 고정된 값이라, DPI 변경 후
  // 다음 Rebuild 트리거 전까지 새 배율과 어긋난다. 여기서 즉시 재구성해 본문 지오메트리를 맞춘다.
  Rebuild;

  // 헤더 검색 자식의 위치·크기도 96DPI 논리값 기반이라 새 배율로 다시 맞춰야 한다.
  LayoutSearchBox;
end;

procedure TNavView.Resize;
begin
  inherited;

  // 행 지오메트리는 컨트롤 크기와 무관하므로(행 높이=Kind·PPI, 라벨 말줄임은 Paint 가 계산)
  // Resize 에서 Rebuild 는 불필요하다. 뷰포트 높이 변화에 따른 오버플로/화살표 표시만 갱신한다.
  // (DPI 변경 시 행 높이 재계산은 ChangeScale 의 Rebuild 가 담당.)
  UpdateScrollArrows;

  // 헤더 검색 자식의 폭이 Width 에 의존하므로(HeaderSearchBoxRect) 폭 변경 시 다시 배치한다.
  LayoutSearchBox;
  Invalidate;
end;

function TNavView.ResizeGripRect: TRect;
begin
  Result := Rect(0, 0, 0, 0);

  if not (FResizable and (FDisplayMode = nvmExpanded)) then
  begin
    Exit;
  end;

  var LGripWidth := MulDiv(NAV_RESIZE_GRIP_WIDTH, CurrentPPI, 96);

  Result := Rect(Width - LGripWidth, 0, Width, Height);
end;

function TNavView.KeepsFontOffsets: Boolean;
begin
  { 보조 글자(Font.Size - 1 등)가 있다 — 스타일의 크기가 와도 본문과 같아지지 않게 차이를 지킨다 }
  Result := True;
end;

procedure TNavView.Paint;
begin
  if csDestroying in ComponentState then
  begin
    Exit;
  end;

  InitD2D;
  if (D2D <> nil) and D2D.BeginDraw(Canvas, ClientRect) then
  begin
    try
      { 주의: 배율까지 함께 세운다 — BeginD2DPaint 를 거치지 않아 글꼴만 세우면 캔버스 PPI 가
        만든 순간의 값에 굳는다(Vcl.TreeView.Paint 의 같은 줄). }
      PrepareCanvasFont;

      // 배경 — 라운드 테두리를 쓰면 배경도 라운드로 채운다. 사각으로 채우면 반지름
      // 바깥 모서리까지 nav.bg 가 덮어 둥근 테두리가 지워진 것처럼 보인다
      // (TCustomContainer.DrawContainerFrame 과 동일한 처리).
      var LNavBT := BorderThickness;
      var LNavRadius := 0;
      if Border.Visible and (Border.Shape = bscRounded) then
      begin
        LNavRadius := MulDiv(Border.CornerRadius, CurrentPPI, 96);
      end;

      { 본체 배경(nav.bg) — 이 Paint 안의 다른 지점(모서리 재도장·풋터 스트립)도 같은
        값을 쓰므로 1회만 해석해 재사용한다. }
      var LNavBg: TColor;
      ResolveStyleColor(ResolvedStyle(ssNormal).Bg, Theme('nav.bg'), LNavBg);

      if LNavRadius > 0 then
      begin
        D2D.Clear(ParentBgColor);
        D2D.FillRoundRect(ClientRect, LNavRadius, LNavBg);
      end
      else
      begin
        D2D.Clear(LNavBg);
      end;

      { 주의: 모서리 정리에 PushLayer 를 쓰면 안 된다 — D2D 레이어는 알파를 가진 중간 표면이라
        그 안에 그려지는 ClearType 텍스트가 깨져 항목 글자가 통째로 바래 보인다
        (Vcl.Direct2D 의 TTextAntialias 주석 참조). 대신 콘텐츠를 다 그린 뒤
        모서리 사각만 다시 칠하는 방식을 쓴다(아래 RepaintRoundCorners). }

      var LEffHdr := EffectiveHeaderHeight;

      if FShowHeader then
      begin
        // 헤더 영역은 테두리 안쪽으로 인셋한다. Rect(0,0,Width,..) 로 그리면
        // 헤더 배경이 테두리 위를 덮는다. 높이도 EffectiveHeaderHeight(Header.Height 반영)를
        // 써야 Header.Height 지정 시 배경과 행 시작 위치가 어긋나지 않는다.
        PaintHeader(D2D, Rect(LNavBT, LNavBT, Width - LNavBT, LEffHdr));
      end;

      if FVisual.Count > 0 then
      begin
        D2D.PushClip(ScrollViewportRect);

        // reveal 애니 진행 중이면(FAnimItem<>nil) 자식 블록 영역·아직 가려진 높이를 미리 계산해
        // 둔다 — 블록 내부 행은 [블록 상단, 블록 상단+드러난 높이] 로 클립하고, 블록 아래 행은
        // 가려진 높이만큼 위로 당겨 그린다(SetContentSize 트윈은 UpdateAnimContentSize 가 담당).
        var LAnimActive := FAnimItem <> nil;
        var LAnimBlockTop := 0;
        var LAnimBlockBottom := 0;
        var LAnimHiddenPx := 0;
        var LAnimClipBottom := 0;

        if LAnimActive then
        begin
          LAnimBlockTop := FAnimBlockTop;
          LAnimBlockBottom := FAnimBlockTop + FAnimBlockH;
          LAnimHiddenPx := FAnimBlockH - Round(FAnimProgress * FAnimBlockH);
          LAnimClipBottom := LAnimBlockTop - ScrollTop + LEffHdr + (FAnimBlockH - LAnimHiddenPx);
        end;

        for var I := 0 to FVisual.Count - 1 do
        begin
          var LRow := FVisual[I];
          var LRowY := LRow.Y - ScrollTop + LEffHdr;
          var LClipReveal := False;

          if LAnimActive then
          begin
            if (LRow.Y >= LAnimBlockTop) and (LRow.Y < LAnimBlockBottom) then
            begin
              // 블록 내부 행 — 아직 전혀 드러나지 않았으면 건너뛰고, 아니면 클립해 그린다.
              if LAnimClipBottom <= LRowY then
              begin
                Continue;
              end;

              LClipReveal := True;
            end
            else
            if LRow.Y >= LAnimBlockBottom then
            begin
              // 블록 아래 행 — 아직 덜 펼쳐진 만큼 위로 당겨 그린다.
              LRowY := LRowY - LAnimHiddenPx;
            end;
          end;

          if LRowY + LRow.H < LEffHdr then
          begin
            Continue;
          end;
          if LRowY > Height then
          begin
            Break;
          end;

          if LClipReveal then
          begin
            D2D.PushClip(Rect(0, LRowY, Width, Min(LRowY + LRow.H, LAnimClipBottom)));
          end;

          { 주의: 키보드 포커스 표시 — 마우스 호버와 <b>구분되어야 한다</b>. 호버는
            "가리키는 중", 포커스는 "Enter 를 누르면 이것이 실행된다" 로 뜻이 다르다.
            포커스가 어디 있는지 보이지 않으면 화살표를 눌러도 무엇이 움직이는지 알 수 없다.
            주의: <b>테두리를 그리지 않는다</b> — 점선 사각형은 선택 배경 위에
            겹쳐 그려져 <b>항목이 두 겹으로</b> 보인다. 대신 <b>선택 배경을 옅게</b> 깐다:
            호버(더 옅다)보다 진하고 선택(불투명)보다 옅어 셋이 눈으로 갈린다.
            주의: 이미 선택된 행이면 덧그리지 않는다 — 선택 배경이 이미 그 자리를 말하고 있고,
            겹쳐 칠하면 그 행만 색이 짙어져 <b>다른 상태처럼</b> 보인다.
            주의: 행보다 먼저 그린다 — 뒤에 덮으면 글자까지 흐려진다. }
          if (I = FKeyIndex) and Focused and
            ((LRow.Item.Key = '') or (LRow.Item.Key <> FSelectedKey)) then
          begin
            var LFocusBg: TColor;
            ResolveStyleColor(ResolvedPartStyle('item', ssSelected).Bg,
              Theme('nav.item.selected.bg'), LFocusBg);
            D2D.FillRoundRect(ItemFrame(LRowY, LRow.H), MulDiv(FItemRadius, CurrentPPI, 96), LFocusBg, 0.45);
          end;

          case LRow.Item.Kind of
            nikGroupHeader:
            begin
              PaintGroupHeaderRow(D2D, LRow, LRowY);
            end;

            nikSeparator:
            begin
              PaintSeparatorRow(D2D, LRow, LRowY);
            end;

          else
            begin
              var LSelected := (LRow.Item.Key <> '') and (LRow.Item.Key = FSelectedKey);

              PaintItemRow(D2D, LRow, LRowY, LSelected, PartHoverAlpha(I));
            end;
          end;

          if LClipReveal then
          begin
            D2D.PopClip;
          end;
        end;

        D2D.PopClip;
      end;

      // 세로 스크롤바(베이스 TScrollControl 오버레이, 오버플로 시에만·hover 시에만 표시)를 먼저
      // 그리고, 상·하 인텔리전트 화살표는 그 위에 겹쳐 그린다 — 화살표 존(상·하 가장자리 폭 전체)과
      // 스크롤바 트랙(우측 세로)이 겹치는 구간에서는 화살표가 우선해 보조 인디케이터로 남는다.
      // 휠/드래그/키 스크롤 로직은 베이스 그대로이며 SetContentSize/MouseDown/MouseMove/
      // DoMouseWheel 경유로 뷰포트가 계속 동기화된다.
      PaintScrollBars(D2D);

      if FShowScrollUpArrow then
      begin
        PaintScrollArrow(D2D, ScrollArrowUpRect, True);
      end;

      if FShowScrollDownArrow then
      begin
        PaintScrollArrow(D2D, ScrollArrowDownRect, False);
      end;

      // 하단 고정 Footer 스트립 — 헤더와 대칭으로 스크롤·화살표와 무관하게 항상 최상단에 그린다.
      if FVisualFooter.Count > 0 then
      begin
        PaintFooterStrip(D2D);
      end;

      // 우측 리사이즈 드래그 중 시각 피드백 — 그립 가장자리에 세로 전체 강조 막대(맨 마지막에 그려
      // 다른 모든 레이어 위에 겹친다). MouseMove 의 드래그 중 Width 변경이 매 프레임 재도장을
      // 유발하므로 별도 무효화가 필요 없고, MouseUp/WMCaptureChanged/CMCancelMode 로 FResizing 이
      // False 가 되는 즉시(다음 Paint 에서) 자동으로 사라진다.
      if FResizing then
      begin
        var LBarWidth := MulDiv(NAV_RESIZE_BAR_WIDTH, CurrentPPI, 96);
        D2D.FillRect(Rect(Width - LBarWidth, 0, Width, Height), Theme('nav.resize.bar'));
      end;

      { 라운드 모서리 복원 — 행 배경·스크롤바·푸터가 사각으로 채워지며 반지름 바깥
        모서리를 덮었을 수 있다. 해당 모서리 사각 안에서만 부모색으로 지우고 본체
        라운드 배경을 다시 칠해 곡선을 되살린다(클립은 축정렬 사각이라 텍스트 품질에
        영향이 없다).
        상단 두 모서리는 헤더가 자기 라운드로 이미 처리하므로 헤더가 없을 때만 손댄다.
        주의: 배경색은 위에서 이미 해석한 LNavBg 를 그대로 재사용(값이 같아야 이음매가 안 생긴다). }
      if LNavRadius > 0 then
      begin
        var LCorners: TArray<TRect>;
        if FShowHeader then
        begin
          SetLength(LCorners, 2);
        end
        else
        begin
          SetLength(LCorners, 4);
          LCorners[2] := Rect(0, 0, LNavRadius, LNavRadius);
          LCorners[3] := Rect(Width - LNavRadius, 0, Width, LNavRadius);
        end;

        LCorners[0] := Rect(0, Height - LNavRadius, LNavRadius, Height);
        LCorners[1] := Rect(Width - LNavRadius, Height - LNavRadius, Width, Height);

        for var LCorner in LCorners do
        begin
          D2D.PushClip(LCorner);
          D2D.FillRect(LCorner, ParentBgColor);
          D2D.FillRoundRect(ClientRect, LNavRadius, LNavBg);
          D2D.PopClip;
        end;
      end;

      // 테두리 — 모든 레이어 위에 마지막으로 그린다(행/스크롤바가 덮지 않도록).
      // Border.Visible 기본값이 False 라 켜지 않으면 기존과 동일하다.
      // (기본 인자 ssNormal — Vcl.Style 을 interface uses 에 끌어들이지 않기 위해 인자 생략)
      DrawBorder;
      // 한 변만 긋는 선(BorderEdges) — 사이드바는 보통 본문 쪽 한 변만 쓴다. 접힌 상태(nvmCompact)도 이 길을 지난다.
      DrawBorderEdges;
    finally
      D2D.EndDraw;
    end;
  end;

end;

procedure TNavView.PaintCompactItemRow(AD2D: TD2DCanvas; const ARow: TNavVisualRow; AY: Integer;
  ASelected: Boolean; AHoverAlpha: Single);
begin
  var LIconSize := MulDiv(NAV_ICON_SIZE, CurrentPPI, 96);
  var LSelRadius := MulDiv(FItemRadius, CurrentPPI, 96);
  var LSelRect := ItemFrame(AY, ARow.H);

  { ::item 부분 — 기본(ssNormal) fg 는 selected/hover 분기에서도 같은 값을 쓰므로
    항상 1회 해석해 공유하고, selected/hover 는 필요할 때만 추가 해석한다. }
  var LItemNormStyle := ResolvedPartStyle('item', ssNormal);

  var LIconColor: TColor;
  if ASelected then
  begin
    var LSelBg: TColor;
    ResolveStyleColor(ResolvedPartStyle('item', ssSelected).Bg, Theme('nav.item.selected.bg'), LSelBg);
    AD2D.FillRoundRect(LSelRect, LSelRadius, LSelBg);
    ResolveStyleColor(ResolvedPartStyle('item', ssSelected).Fg, Theme('nav.item.selected.fg'), LIconColor);
  end
  else
  begin
    { hover 배경은 진행률만큼 차오르고 빠진다 — "지금 hover 인가"로 보면 마우스가 이미
      빠져나간 행을 그릴 수 없어 빠지는 전환이 사라진다. }
    if AHoverAlpha > 0.001 then
    begin
      var LHoverBg: TColor;
      ResolveStyleColor(ResolvedPartStyle('item', ssHover).Bg, Theme('nav.item.hover.bg'), LHoverBg);
      AD2D.FillRoundRect(LSelRect, LSelRadius, LHoverBg, AHoverAlpha);
    end;

    ResolveStyleColor(LItemNormStyle.Fg, Theme('nav.item.fg'), LIconColor);
  end;

  if ARow.Item.IconName = '' then
  begin
    Exit;
  end;

  // Compact 폭 전체 기준으로 아이콘을 가운데 정렬한다(서브 항목 depth 는 무시 — 좁은 아이콘
  // 레일에서는 들여쓰기가 의미를 갖지 못한다).
  var LIconX := (Width - LIconSize) div 2;
  var LIconY := AY + (ARow.H - LIconSize) div 2;

  DrawItemIcon(ARow.Item, AD2D, LIconX, LIconY, LIconSize, LIconColor);

  // 배지는 텍스트 대신 아이콘 우상단의 작은 점(dot)으로 축약한다. ::chip 부분 재사용
  // (전체 배지와 같은 개념 — 우측 배지 관용구).
  if ARow.Item.Badge <> '' then
  begin
    var LDotSize := MulDiv(NAV_BADGE_DOT_SIZE, CurrentPPI, 96);
    var LDotRect := Rect(LIconX + LIconSize - LDotSize div 2, LIconY - LDotSize div 2,
      LIconX + LIconSize + LDotSize div 2, LIconY + LDotSize div 2);

    var LBadgeBg: TColor;
    ResolveStyleColor(ResolvedPartStyle('chip', ssNormal).Bg, Theme('nav.badge.bg'), LBadgeBg);
    AD2D.FillRoundRect(LDotRect, LDotSize div 2, LBadgeBg);
  end;
end;

procedure TNavView.PaintFooterStrip(AD2D: TD2DCanvas);
begin
  var LRect := FooterStripRect;
  if LRect.Height <= 0 then
  begin
    Exit;
  end;

  var LFooterBg: TColor;
  ResolveStyleColor(ResolvedStyle(ssNormal).Bg, Theme('nav.bg'), LFooterBg);
  AD2D.FillRect(LRect, LFooterBg);

  var LFooterDivider: TColor;
  ResolveStyleColor(ResolvedPartStyle('separator', ssNormal).BorderColor, Theme('border.subtle'), LFooterDivider);
  AD2D.DrawHLine(LRect.Left, LRect.Right, LRect.Top, LFooterDivider);

  for var I := 0 to FVisualFooter.Count - 1 do
  begin
    var LRow := FVisualFooter[I];
    var LRowY := LRect.Top + LRow.Y;

    case LRow.Item.Kind of
      nikGroupHeader:
      begin
        PaintGroupHeaderRow(AD2D, LRow, LRowY);
      end;

      nikSeparator:
      begin
        PaintSeparatorRow(AD2D, LRow, LRowY);
      end;

    else
      begin
        var LSelected := (LRow.Item.Key <> '') and (LRow.Item.Key = FSelectedKey);

        PaintItemRow(AD2D, LRow, LRowY, LSelected, PartHoverAlpha(FooterPartId(I)));
      end;
    end;
  end;
end;

procedure TNavView.PaintItemRow(AD2D: TD2DCanvas; const ARow: TNavVisualRow; AY: Integer;
  ASelected: Boolean; AHoverAlpha: Single);
begin
  // 방어적 가드 — Paint 는 Kind 별로 PaintGroupHeaderRow/PaintSeparatorRow/PaintItemRow 를
  // 분기 호출하므로 정상 경로에서는 도달하지 않는다.
  if ARow.Item.Kind <> nikItem then
  begin
    Exit;
  end;

  // Compact 모드는 아이콘만 표시(라벨·배지 텍스트·서브 화살표 숨김) — 별도 렌더러로 위임.
  if FDisplayMode = nvmCompact then
  begin
    PaintCompactItemRow(AD2D, ARow, AY, ASelected, AHoverAlpha);
    Exit;
  end;

  var LIconSize := MulDiv(NAV_ICON_SIZE, CurrentPPI, 96);
  var LTextLeft := MulDiv(NAV_TEXT_LEFT + FItemInset, CurrentPPI, 96);
  var LIndent := MulDiv(FIndent, CurrentPPI, 96);
  var LIconTextGap := MulDiv(NAV_ICON_TEXT_GAP, CurrentPPI, 96);
  var LRightPad := MulDiv(NAV_RIGHT_PAD + FItemInset, CurrentPPI, 96);
  var LAccentWidth := MulDiv(NAV_ACCENT_WIDTH, CurrentPPI, 96);
  var LSelRadius := MulDiv(FItemRadius, CurrentPPI, 96);
  var LSelRect := ItemFrame(AY, ARow.H);

  { ::item 부분 — 기본(ssNormal) fg 는 selected/hover 분기에서도 같은 값을 쓰므로
    항상 1회 해석해 공유하고, selected/hover 는 필요할 때만 추가 해석한다(행마다 최대 2회). }
  var LItemNormStyle := ResolvedPartStyle('item', ssNormal);

  var LTextColor: TColor;
  if ASelected then
  begin
    var LSelBg: TColor;
    ResolveStyleColor(ResolvedPartStyle('item', ssSelected).Bg, Theme('nav.item.selected.bg'), LSelBg);
    AD2D.FillRoundRect(LSelRect, LSelRadius, LSelBg);
    ResolveStyleColor(ResolvedPartStyle('item', ssSelected).Fg, Theme('nav.item.selected.fg'), LTextColor);
  end
  else
  begin
    { hover 배경은 진행률만큼 차오르고 빠진다(위 컴팩트 행과 같은 규칙). }
    if AHoverAlpha > 0.001 then
    begin
      var LHoverBg: TColor;
      ResolveStyleColor(ResolvedPartStyle('item', ssHover).Bg, Theme('nav.item.hover.bg'), LHoverBg);
      AD2D.FillRoundRect(LSelRect, LSelRadius, LHoverBg, AHoverAlpha);
    end;

    ResolveStyleColor(LItemNormStyle.Fg, Theme('nav.item.fg'), LTextColor);
  end;

  if ASelected and FShowAccentBar then
  begin
    var LBarLeft := if FItemInset > 0 then LSelRect.Left else 0;
    AD2D.FillRect(Rect(LBarLeft, AY + LSelRadius, LBarLeft + LAccentWidth, AY + ARow.H - LSelRadius), Theme('nav.accent'));
  end;

  var LX := LTextLeft + ARow.Indent * LIndent;

  // 아이콘이 없어도 아이콘 자리를 비운다 — 아이콘 있는 항목과 글자 시작이 맞는다.
  if ARow.Item.IconName <> '' then
  begin
    DrawItemIcon(ARow.Item, AD2D, LX, AY + (ARow.H - LIconSize) div 2, LIconSize, LTextColor);
  end;

  Inc(LX, LIconSize + LIconTextGap);

  // 우측 끝부터 역순으로 배치: 서브 화살표 → 배지 → 라벨. 라벨 말줄임 폭은 이 둘이 차지한
  // 만큼 줄어든다(서로 겹치지 않게).
  var LTextRight := Width - LRightPad;

  if ARow.Item.SubItems.Count > 0 then
  begin
    var LChevSize := MulDiv(NAV_CHEV_SIZE, CurrentPPI, 96);
    var LChevX := LTextRight - LChevSize;
    var LChevY := AY + (ARow.H - LChevSize) div 2;

    // 둘레 없는 꺾쇠를 글자색으로 — 원 테두리형은 메뉴 줄에서 흐려 잘 안 보인다.
    TGlyphs.DrawExpand(AD2D, Rect(LChevX, LChevY, LChevX + LChevSize, LChevY + LChevSize),
      IsVisuallyExpanded(ARow.Item), False, CurrentPPI, egkChevron, LTextColor);

    LTextRight := LChevX - MulDiv(NAV_CHEV_GAP, CurrentPPI, 96);
  end;

  if ARow.Item.Badge <> '' then
  begin
    var LBadgeH := MulDiv(NAV_BADGE_HEIGHT, CurrentPPI, 96);
    var LBadgePadH := MulDiv(NAV_BADGE_PAD_H, CurrentPPI, 96);
    var LBadgeFontSize := Font.Size - 2;
    if LBadgeFontSize < NAV_MIN_FONT_SIZE then
    begin
      LBadgeFontSize := NAV_MIN_FONT_SIZE;
    end;

    AD2D.SetFont(Font.Name, LBadgeFontSize);
    var LBadgeW := AD2D.TextWidth(ARow.Item.Badge) + LBadgePadH * 2;
    if LBadgeW < LBadgeH then
    begin
      LBadgeW := LBadgeH;
    end;

    var LBadgeTop := AY + (ARow.H - LBadgeH) div 2;
    var LBadgeRect := Rect(LTextRight - LBadgeW, LBadgeTop, LTextRight, LBadgeTop + LBadgeH);

    { ::chip 부분 재사용 — 우측 배지 관용구. }
    var LChipStyle := ResolvedPartStyle('chip', ssNormal);
    var LChipBg: TColor;
    ResolveStyleColor(LChipStyle.Bg, Theme('nav.badge.bg'), LChipBg);
    var LChipFg: TColor;
    ResolveStyleColor(LChipStyle.Fg, Theme('nav.badge.fg'), LChipFg);

    AD2D.FillRoundRect(LBadgeRect, LBadgeH div 2, LChipBg);
    AD2D.DrawTextRect(LBadgeRect, ARow.Item.Badge, taCenter, LChipFg, 1.0, 0);
    AD2D.SetFont(Font.Name, Font.Size);

    LTextRight := LBadgeRect.Left - MulDiv(NAV_BADGE_GAP, CurrentPPI, 96);
  end;

  // 단축키는 메뉴·툴팁과 같은 키 캡으로. 폭이 모자라면 라벨보다 먼저 뺀다 — 라벨이 잘리는 일은 단축키 때문에 생기지 않는다.
  if ARow.Item.Shortcut <> '' then
  begin
    var LKeyW := AD2D.MeasureKbdCap(ARow.Item.Shortcut);
    var LKeyGap := MulDiv(NAV_BADGE_GAP * 2, CurrentPPI, 96);
    AD2D.SetFont(Font.Name, Font.Size);
    if LTextRight - LKeyW - LKeyGap - LX >= AD2D.TextWidth(ARow.Item.Caption) then
    begin
      var LKeyBase: TColor;
      ResolveStyleColor(ResolvedPartStyle('item', ssNormal).Bg, Theme('nav.bg'), LKeyBase);
      DrawShortcutText(AD2D, LTextRight - LKeyW, AY + (ARow.H - AD2D.KbdCapHeight) div 2, ARow.Item.Shortcut, LKeyBase);
      AD2D.SetFont(Font.Name, Font.Size);
      LTextRight := LTextRight - LKeyW - LKeyGap;
    end;
  end;

  if LTextRight > LX then
  begin
    var LFilterText := Trim(FSearchText);

    if IsFilterActive and System.StrUtils.ContainsText(ARow.Item.Caption, LFilterText) then
    begin
      // 필터 매칭 라벨은 [앞부분 기본색][매칭 nav.search.match(빨강)][뒷부분 기본색] 구간분할로 그린다.
      var LLabelRect := Rect(LX, AY, LTextRight, AY + ARow.H);
      var LTextH := AD2D.TextHeight('Ag');
      var LTextY := AY + (ARow.H - LTextH) div 2;

      AD2D.PushClip(LLabelRect);
      AD2D.DrawHighlightedText(ARow.Item.Caption, LFilterText, LX, LTextY, LTextColor, Theme('nav.search.match'));
      AD2D.PopClip;
    end
    else
    begin
      AD2D.DrawTextRect(Rect(LX, AY, LTextRight, AY + ARow.H), ARow.Item.Caption, taLeftJustify,
        LTextColor, 1.0, 0, True);
    end;
  end;
end;

procedure TNavView.PaintGroupHeaderRow(AD2D: TD2DCanvas; const ARow: TNavVisualRow; AY: Integer);
begin
  // Compact 모드는 라벨을 그릴 폭이 없으므로 얇은 구분선으로 축약한다(구분선 렌더와 동일 규칙).
  if FDisplayMode = nvmCompact then
  begin
    var LInset := MulDiv(NAV_SEP_INSET, CurrentPPI, 96);
    var LLineY := AY + ARow.H div 2;

    var LSepColor: TColor;
    ResolveStyleColor(ResolvedPartStyle('separator', ssNormal).BorderColor, Theme('border.subtle'), LSepColor);
    AD2D.DrawHLine(LInset, Width - LInset, LLineY, LSepColor);
    Exit;
  end;

  var LChevSize := MulDiv(NAV_CHEV_SIZE, CurrentPPI, 96);
  var LTextLeft := MulDiv(NAV_TEXT_LEFT + FItemInset, CurrentPPI, 96);
  var LChevGap := MulDiv(NAV_CHEV_GAP, CurrentPPI, 96);
  var LRightPad := MulDiv(NAV_RIGHT_PAD + FItemInset, CurrentPPI, 96);
  var LGroupColor: TColor;
  ResolveStyleColor(ResolvedPartStyle('group', ssNormal).Fg, Theme('nav.group.fg'), LGroupColor);

  // 접기 단추는 항목 글자색으로 — 흐린 그룹 글자색이면 단추가 있는 줄 모른다.
  var LToggleColor: TColor;
  ResolveStyleColor(ResolvedPartStyle('item', ssNormal).Fg, Theme('nav.item.fg'), LToggleColor);
  var LChevY := AY + (ARow.H - LChevSize) div 2;
  TGlyphs.DrawExpand(AD2D, Rect(LTextLeft, LChevY, LTextLeft + LChevSize, LChevY + LChevSize),
    IsVisuallyExpanded(ARow.Item), False, CurrentPPI, egkChevron, LToggleColor);

  var LTextLeftX := LTextLeft + LChevSize + LChevGap;
  var LTextRight := Width - LRightPad;
  if LTextRight > LTextLeftX then
  begin
    // 섹션 헤더는 항목보다 작은 글자로 구분한다(letter-spacing 은 D2D 텍스트 API 가 지원하지
    // 않아 대문자 변환 + 축소 폰트로 대체).
    var LGroupFontSize := Font.Size - 1;
    if LGroupFontSize < NAV_MIN_FONT_SIZE then
    begin
      LGroupFontSize := NAV_MIN_FONT_SIZE;
    end;

    AD2D.SetFont(Font.Name, LGroupFontSize);
    AD2D.DrawTextRect(Rect(LTextLeftX, AY, LTextRight, AY + ARow.H), UpperCase(ARow.Item.Caption),
      taLeftJustify, LGroupColor, 1.0, 0, True);
    AD2D.SetFont(Font.Name, Font.Size);
  end;
end;

procedure TNavView.PaintHeader(AD2D: TD2DCanvas; const ARect: TRect);
begin
  if ARect.Height <= 0 then
  begin
    Exit;
  end;

  // 배경 — Header.BgColor(프로퍼티, B 축) 우선. clNone 이면 ::header 오버레이(기존 nav.bg
  // 폴백 그대로). Header.Shape=nhsRoundTop 이면 상단 좌우를 Border.CornerRadius 로 둥글게
  // 채운다(라운드 사각 채운 뒤 아래쪽 radius 구간을 사각으로 덮음).
  var LHeaderStyle := ResolvedPartStyle('header', ssNormal);

  var LBg := FHeader.BgColor;
  if LBg = clNone then
  begin
    ResolveStyleColor(LHeaderStyle.Bg, Theme('nav.bg'), LBg);
  end;

  { 헤더는 테두리 안쪽에 그려지므로 반지름도 두께만큼 줄여야 테두리와 동심이 된다
    (같은 반지름을 쓰면 헤더 모서리가 테두리 곡선 밖으로 삐져나온다). }
  var LRadius := 0;
  if (FHeader.Shape = nhsRoundTop) and Border.Visible and (Border.Shape = bscRounded) then
  begin
    LRadius := MulDiv(Border.CornerRadius, CurrentPPI, 96) - BorderThickness;
    if LRadius < 0 then
    begin
      LRadius := 0;
    end;
  end;

  if LRadius > 0 then
  begin
    AD2D.FillRoundRect(ARect, LRadius, LBg);
    if ARect.Bottom - LRadius > ARect.Top then
    begin
      AD2D.FillRect(Rect(ARect.Left, ARect.Bottom - LRadius, ARect.Right, ARect.Bottom), LBg);
    end;
  end
  else
  begin
    AD2D.FillRect(ARect, LBg);
  end;

  // 하단 구분선 — Header.DividerColor(프로퍼티) 우선, clNone 이면 ::separator 오버레이.
  if FHeader.ShowDivider then
  begin
    var LDiv := FHeader.DividerColor;
    if LDiv = clNone then
    begin
      ResolveStyleColor(ResolvedPartStyle('separator', ssNormal).BorderColor, Theme('border.subtle'), LDiv);
    end;

    AD2D.DrawHLine(ARect.Left, ARect.Right, ARect.Bottom - 1, LDiv);
  end;

  // 가장 왼쪽 정사각 햄버거 버튼(3줄 아이콘) — Expanded/Compact 전환.
  // Header.IconColor(프로퍼티) 우선, clNone 이면 ::header 오버레이.
  if FHeader.ShowHamburger then
  begin
    var LBtnRect := HeaderHamburgerRect;
    var LBtnIconSize := MulDiv(NAV_HEADER_BTN_ICON_SIZE, CurrentPPI, 96);
    var LBtnIconX := LBtnRect.Left + (LBtnRect.Width - LBtnIconSize) div 2;
    var LBtnIconY := LBtnRect.Top + (LBtnRect.Height - LBtnIconSize) div 2;

    var LIconName := FHeader.IconName;
    if LIconName = '' then
    begin
      LIconName := 'menu';
    end;

    var LIconCol := FHeader.IconColor;
    if LIconCol = clNone then
    begin
      ResolveStyleColor(LHeaderStyle.Fg, Theme('nav.item.fg'), LIconCol);
    end;

    SvgIcons.Draw(LIconName, AD2D, LBtnIconX, LBtnIconY, LBtnIconSize, LIconCol);
  end;

  // 검색창은 더 이상 여기서 그리지 않는다 — FSearchBox(TSearchBox 자식 컨트롤)가 자체적으로
  // 그리고(캐럿·클리어 버튼 포함) LayoutSearchBox 가 위치/표시를 관리한다.
end;

procedure TNavView.PaintSeparatorRow(AD2D: TD2DCanvas; const ARow: TNavVisualRow; AY: Integer);
begin
  var LInset := MulDiv(NAV_SEP_INSET, CurrentPPI, 96);
  var LLineY := AY + ARow.H div 2;

  var LSepColor: TColor;
  ResolveStyleColor(ResolvedPartStyle('separator', ssNormal).BorderColor, Theme('border.subtle'), LSepColor);
  AD2D.DrawHLine(LInset, Width - LInset, LLineY, LSepColor);
end;

procedure TNavView.PaintScrollArrow(AD2D: TD2DCanvas; const ARect: TRect; AUp: Boolean);
begin
  var LBg: TColor;
  ResolveStyleColor(ResolvedStyle(ssNormal).Bg, Theme('nav.bg'), LBg);

  { 화살표가 놓이는 가장자리 띠는 배경으로 완전히 덮고, 나머지 앞쪽에서만 옅어진다. 띠까지 비치게 두면 화살표가 그 밑
    항목의 글자와 겹쳐 둘 다 읽히지 않는다. 존 전체를 덮지 않는 것은 걸친 항목 두 줄이 바랜 듯 보이기 때문이다. }
  var LStops: TArray<TGradientStop>;
  SetLength(LStops, 3);
  for var I := 0 to 2 do
  begin
    LStops[I].Color := LBg;
    LStops[I].Alpha := 1.0;
  end;

  LStops[0].Offset := 0.0;
  LStops[2].Offset := 1.0;
  if AUp then
  begin
    LStops[1].Offset := NAV_SCROLL_ARROW_BAND;
    LStops[2].Alpha := 0.0;
  end
  else
  begin
    LStops[0].Alpha := 0.0;
    LStops[1].Offset := 1.0 - NAV_SCROLL_ARROW_BAND;
  end;

  AD2D.FillGradientRectEx(ARect, LStops, 90);   // 90=위→아래 축

  var LChevSize := MulDiv(NAV_SCROLL_ARROW_CHEV_SIZE, CurrentPPI, 96);
  var LChevX := ARect.Left + (ARect.Width - LChevSize) div 2;
  var LBand := Round(ARect.Height * NAV_SCROLL_ARROW_BAND);
  var LChevY := (if AUp then ARect.Top else ARect.Bottom - LBand) + (LBand - LChevSize) div 2;

  var LChevColor: TColor;
  ResolveStyleColor(ResolvedPartStyle('item', ssNormal).Fg, Theme('nav.item.fg'), LChevColor);

  if AUp then
  begin
    SvgIcons.Draw('chevron-up', AD2D, LChevX, LChevY, LChevSize, LChevColor);
  end
  else
  begin
    SvgIcons.Draw('chevron-down', AD2D, LChevX, LChevY, LChevSize, LChevColor);
  end;
end;

procedure TNavView.SetAnimateCollapse(const AValue: Boolean);
begin
  FAnimateCollapse := AValue;
end;

{ 선택·호버·키보드 자리의 배경이 채우는 사각 — 테두리 안쪽에서 ItemInset 만큼 띄운다 }
function TNavView.ItemFrame(AY, AHeight: Integer): TRect;
begin
  var LSide := BorderThickness + MulDiv(FItemInset, CurrentPPI, 96);
  var LGap := if FItemInset > 0 then MulDiv(1, CurrentPPI, 96) else 0;
  var LRight := Width - LSide;
  { 띄운 배경은 스크롤 막대 앞에서 끝난다 — 막대가 둥근 오른쪽 모서리를 덮는다 }
  if (FItemInset > 0) and HasVScroll then
  begin
    LRight := Min(LRight, ScrollBarBoundsRect.Right - EffectiveScrollBarWidth - MulDiv(2, CurrentPPI, 96));
  end;

  Result := Rect(LSide, AY + LGap, LRight, AY + AHeight - LGap);
end;

procedure TNavView.SetItemInset(const AValue: Integer);
begin
  var LInset := Max(0, AValue);
  if FItemInset <> LInset then
  begin
    FItemInset := LInset;
    Rebuild;
  end;
end;

procedure TNavView.SetItemRadius(const AValue: Integer);
begin
  var LRadius := Max(0, AValue);
  if FItemRadius <> LRadius then
  begin
    FItemRadius := LRadius;
    Invalidate;
  end;
end;

procedure TNavView.SetIndent(const AValue: Integer);
begin
  if FIndent = AValue then
  begin
    Exit;
  end;

  FIndent := AValue;
  Invalidate;
end;

procedure TNavView.SetCompactWidth(const AValue: Integer);
begin
  if FCompactWidth = AValue then
  begin
    Exit;
  end;

  FCompactWidth := AValue;
  Invalidate;
end;

procedure TNavView.ClearSearchFilter;
begin
  // 이미 필터가 비어 있으면 불필요한 Rebuild 를 피한다 — Compact/ShowSearch/ShowHeader 세 경로가
  // 모두 이 가드에 기대어 무조건 호출해도 안전하다.
  if FSearchText = '' then
  begin
    Exit;
  end;

  FSearchText := '';

  // FSearchBox.Clear 가 텍스트 비우기 + 편집 종료(캐럿·포커스 해제)를 함께 처리한다.
  if Assigned(FSearchBox) then
  begin
    FSearchBox.Clear;
  end;

  Rebuild;
end;

procedure TNavView.SetDisplayMode(const AValue: TNavDisplayMode);
begin
  if FDisplayMode = AValue then
  begin
    Exit;
  end;

  // Compact 를 벗어나면 열려 있던 서브 flyout 팝업을 닫는다 — Expanded 는 flyout 을 쓰지 않는다.
  // (일반적으로는 hamburger 클릭 자체가 팝업을 비활성화시켜 먼저 닫히지만, 프로그램적으로
  // DisplayMode 를 바꾸는 경로까지 방어한다.)
  if (FDisplayMode = nvmCompact) and (FActiveFlyoutPopup <> nil) then
  begin
    TPopupControl(FActiveFlyoutPopup).ClosePopup;
  end;

  // Compact 진입 시 현재 폭을 보관 — Expanded 복귀 시 이 폭으로 되돌린다.
  if AValue = nvmCompact then
  begin
    FSavedWidth := Width;

    // Compact 모드는 검색창 자체가 숨겨지므로 검색어(필터)도 함께 해제한다 — 그렇지 않으면 검색창이
    // 사라진 채 필터만 남아 해제 수단 없이 잠긴 상태가 되고, Expanded 로 복귀해도 잔존한다.
    ClearSearchFilter;
  end;

  FDisplayMode := AValue;

  if AValue = nvmCompact then
  begin
    Width := MulDiv(FCompactWidth, CurrentPPI, 96);
  end
  else
  if AValue = nvmExpanded then
  begin
    if FSavedWidth > 0 then
    begin
      Width := FSavedWidth;
    end
    else
    begin
      Width := MulDiv(FMinWidth, CurrentPPI, 96);
    end;
  end;

  // 헤더(검색창 표시 여부)·항목 렌더(아이콘/라벨 축약)가 모두 DisplayMode 에 의존하므로 재구성.
  Rebuild;

  // 검색 자식의 표시 여부가 DisplayMode(Compact 진입/이탈)에 직접 의존한다.
  LayoutSearchBox;
  DoDisplayModeChange;
end;

procedure TNavView.SetMaxWidth(const AValue: Integer);
begin
  if FMaxWidth = AValue then
  begin
    Exit;
  end;

  FMaxWidth := AValue;
  Invalidate;
end;

procedure TNavView.SetMinWidth(const AValue: Integer);
begin
  if FMinWidth = AValue then
  begin
    Exit;
  end;

  FMinWidth := AValue;
  Invalidate;
end;

procedure TNavView.SetResizable(const AValue: Boolean);
begin
  if FResizable = AValue then
  begin
    Exit;
  end;

  FResizable := AValue;
  Invalidate;
end;

procedure TNavView.DoSearchBoxKeyDown(ASender: TObject; var AKey: Word; AShift: TShiftState);
begin
  if AKey <> VK_RETURN then
  begin
    Exit;
  end;

  // 필터가 실제로 걸려 있을 때만 필터된 첫 번째 리프를 선택 처리한다(기존 pseudo-input KeyDown 의
  // VK_RETURN 동작과 동일). SearchMinChars 미만 입력에서는 아무 동작도 하지 않는다.
  if IsFilterActive then
  begin
    for var I := 0 to FVisual.Count - 1 do
    begin
      var LItem := FVisual[I].Item;
      if (LItem.Kind = nikItem) and (LItem.SubItems.Count = 0) and LItem.Enabled then
      begin
        SelectLeafItem(LItem);

        // SelectLeafItem 은 SearchText:='' 로 텍스트만 지운다(SetSearchText→FSearchBox.SetText 는
        // 편집 모드를 종료하지 않는 계약). Enter 로 선택했으면 검색창의 편집 모드까지 마저 종료해
        // placeholder 상태로 복귀시킨다 — 마우스 클릭 경로는 MouseDown 의 SetFocus 가 FEdit 를
        // blur 시켜 DoEditExit→SetEditing(False) 로 우연히 정상화되지만, 키보드 Enter 경로는 이
        // 호출 없이는 캐럿이 빈 채로 남는다.
        if Assigned(FSearchBox) then
        begin
          FSearchBox.Clear;
        end;

        Break;
      end;
    end;
  end;

  AKey := 0;
end;

procedure TNavView.DoSearchTextChanged(const AText: string);
begin
  FSearchText := AText;
  ApplyFilter;
end;

procedure TNavView.SetSearchText(const AValue: string);
begin
  if FSearchText = AValue then
  begin
    Exit;
  end;

  FSearchText := AValue;

  // 프로그램적 설정 — FSearchBox.SetText 는 OnTextChanged 를 억제하므로 DoSearchTextChanged 를 통한
  // 재귀 호출(무한루프) 없이 자식의 표시 텍스트만 갱신한다.
  if Assigned(FSearchBox) then
  begin
    FSearchBox.SetText(AValue);
  end;

  ApplyFilter;
  Invalidate;
end;

procedure TNavView.SetSelectedKey(const AValue: string);
begin
  if FSelectedKey = AValue then
  begin
    Exit;
  end;

  FSelectedKey := AValue;

  {
    주의: <b>키보드 포커스 자리를 함께 옮긴다.</b> 안 옮기면 마우스로 다른 항목을 고른 뒤에도
      포커스 테두리가 <b>처음 자리에 남아</b>, 화면에 고른 것이 둘로 보인다.
    주의: 그리고 그 상태에서 ↓ 를 누르면 <b>보고 있는 항목이 아니라 테두리가 있던 자리에서</b>
     한 칸 내려가, 선택이 엉뚱한 데로 튄다. 보이는 어긋남보다 이쪽이 더 나쁘다.
    주의: 포커스가 없을 때(<c>FKeyIndex</c> = -1)는 그대로 둔다 — 포커스를 받을 때
     <c>DoEnter</c> 가 선택된 항목에서 출발시킨다.
  }
  if (FKeyIndex >= 0) and Assigned(FVisual) then
  begin
    for var I := 0 to FVisual.Count - 1 do
    begin
      if KeyRowSelectable(I) and (FVisual[I].Item.Key <> '') and
         (FVisual[I].Item.Key = AValue) then
      begin
        FKeyIndex := I;

        Break;
      end;
    end;
  end;

  Invalidate;
end;

procedure TNavView.SetShowAccentBar(const AValue: Boolean);
begin
  if FShowAccentBar = AValue then
  begin
    Exit;
  end;

  FShowAccentBar := AValue;
  Invalidate;
end;

procedure TNavView.SetShowHeader(const AValue: Boolean);
begin
  if FShowHeader = AValue then
  begin
    Exit;
  end;

  FShowHeader := AValue;

  // 헤더가 숨겨지면 검색 자식(HeaderSearchBoxRect 가 FShowHeader 를 검사)도 함께 숨겨진다 — 필터가
  // 걸린 채 해제 수단(검색창)만 사라지지 않도록 함께 해제한다. True 로 복귀할 때는 필터를 건드리지
  // 않는다(사용자가 다시 입력).
  if not AValue then
  begin
    ClearSearchFilter;
  end;

  // 헤더 표시 여부가 EffectiveHeaderHeight 를 통해 뷰포트 높이에 영향을 준다 — 콘텐츠/스크롤
  // 화살표 상태를 재동기화해야 한다(Rebuild 내부에서 SetContentSize→UpdateScrollArrows 및
  // Invalidate 까지 처리한다).
  Rebuild;

  // 헤더가 숨겨지면 검색 자식도 함께 숨겨야 한다(HeaderSearchBoxRect 가 FShowHeader 를 검사).
  LayoutSearchBox;
end;

procedure TNavView.SetShowSearch(const AValue: Boolean);
begin
  if FShowSearch = AValue then
  begin
    Exit;
  end;

  FShowSearch := AValue;

  // 검색창이 숨겨지면 필터가 걸린 채 해제 수단만 사라지지 않도록 함께 해제한다. True 로 다시 켜질
  // 때는 필터를 건드리지 않는다(사용자가 다시 입력).
  if not AValue then
  begin
    ClearSearchFilter;
  end;

  LayoutSearchBox;
  Invalidate;
end;

procedure TNavView.DoDisplayModeChange;
begin
  if Assigned(FOnDisplayModeChange) then
  begin
    FOnDisplayModeChange(Self);
  end;
end;

procedure TNavView.DoGroupToggle(AItem: TNavItem);
begin
  if Assigned(FOnGroupToggle) then
  begin
    FOnGroupToggle(Self, AItem);
  end;
end;

procedure TNavView.DoItemClick(AItem: TNavItem);
begin
  if Assigned(FOnItemClick) then
  begin
    FOnItemClick(Self, AItem);
  end;

  { 맨 끝 — 메뉴 정의를 다시 읽는 처리기가 이 항목을 해제할 수 있다. }
  if AItem.MenuId <> '' then
  begin
    var LId := AItem.MenuId;
    TMenuManager.Instance.Click(LId, AItem);
  end;
end;

procedure TNavView.DoItemSelected(AItem: TNavItem);
begin
  { 주의: 선택이 바뀐 것을 보조기술에 알린다 — 올리지 않으면 이전 항목을 계속 읽는다. }
  NotifyUIAEvent(UIA_SelectionItem_ElementSelectedEventId);

  if Assigned(FOnItemSelected) then
  begin
    FOnItemSelected(Self, AItem);
  end;
end;

procedure TNavView.DoWidthChanged;
begin
  if Assigned(FOnWidthChanged) then
  begin
    FOnWidthChanged(Self);
  end;
end;

function TNavView.CanAnimateCollapse: Boolean;
begin
  // AnimateCollapse=False, 로딩 중(DFM 스트리밍), 핸들 미할당(아직 화면에 붙지 않은 동적 컨트롤)
  // 이면 애니메이션 없이 즉시 전환한다.
  Result := FAnimateCollapse and HandleAllocated and not (csLoading in ComponentState);
end;

function TNavView.ItemForUIAId(const AId: Integer): TNavItem;
begin
  Result := nil;

  if (AId >= 0) and (AId < FVisual.Count) then
  begin
    Result := FVisual[AId].Item;
  end
  else
  if (AId >= FVisual.Count) and (AId < FVisual.Count + FVisualFooter.Count) then
  begin
    Result := FVisualFooter[AId - FVisual.Count].Item;
  end;
end;

function TNavView.FindItemByKey(AList: TNavItems; const AKey: string): TNavItem;
begin
  Result := nil;

  if AKey = '' then
  begin
    Exit;
  end;

  for var LItem in AList do
  begin
    if LItem.Key = AKey then
    begin
      Result := LItem;
      Exit;
    end;

    if LItem.SubItems.Count > 0 then
    begin
      Result := FindItemByKey(LItem.SubItems, AKey);
      if Result <> nil then
      begin
        Exit;
      end;
    end;
  end;
end;

procedure TNavView.ComputeAnimBlock(AIndex: Integer; out ABlockTop, ABlockH: Integer);
begin
  // 토글 대상의 Kind 에 따라 블록 경계가 다르다 — 그룹 헤더(nikGroupHeader)와 그 섹션에 속한
  // 행들은 모두 Depth 0 이라(섹션 소속은 Depth 가 아니라 AppendVisualList 의 LSectionCollapsed 로
  // 관리) Depth 비교만으로는 경계를 구분할 수 없다.
  ABlockTop := FVisual[AIndex].Y + FVisual[AIndex].H;
  ABlockH := 0;

  if FVisual[AIndex].Item.Kind = nikGroupHeader then
  begin
    // 그룹 헤더 — 블록 = 이 섹션에 속한 행들 = AIndex 다음 행부터 다음 nikGroupHeader(또는
    // FVisual 끝) 전까지. Footer 는 더 이상 FVisual 에 섞이지 않으므로(하단 고정 스트립으로 분리)
    // 별도 경계 클램프가 필요 없다. 이 범위는 AppendVisualList 의 LSectionCollapsed 로직(다음
    // 그룹 헤더를 만날 때까지 숨김)이 숨기는 행과 정확히 같아야 한다.
    var LEnd := FVisual.Count;

    for var I := AIndex + 1 to LEnd - 1 do
    begin
      if FVisual[I].Item.Kind = nikGroupHeader then
      begin
        Break;
      end;

      Inc(ABlockH, FVisual[I].H);
    end;

    Exit;
  end;

  // nikItem(서브 보유) — 기존대로 더 깊은 Depth 자식 행들의 연속 구간.
  var LDepth := FVisual[AIndex].Depth;

  for var I := AIndex + 1 to FVisual.Count - 1 do
  begin
    if FVisual[I].Depth <= LDepth then
    begin
      Break;
    end;

    Inc(ABlockH, FVisual[I].H);
  end;
end;

procedure TNavView.ToggleItemCollapse(AItem: TNavItem; AIndex: Integer; AIsGroupHeader: Boolean);
begin
  var LExpanding := AItem.Collapsed;

  if not CanAnimateCollapse then
  begin
    AItem.Collapsed := not AItem.Collapsed;
    Rebuild;

    if AIsGroupHeader then
    begin
      DoGroupToggle(AItem);
    end;

    Exit;
  end;

  if LExpanding then
  begin
    // 펼침 — Collapsed 를 즉시 반영하고 Rebuild 해 FVisual 이 자식을 포함한 확장 상태가 되게
    // 한다. AIndex 이전 행은 이 Rebuild 로 바뀌지 않으므로 그대로 유효하다.
    AItem.Collapsed := False;
    Rebuild;

    if AIsGroupHeader then
    begin
      DoGroupToggle(AItem);
    end;
  end;
  // 접힘 — 여기서는 Collapsed/Rebuild 를 건드리지 않는다(현재 FVisual 은 이미 확장 상태이므로
  // 그대로 자식 블록 계산에 쓴다). 최종 확정은 StartCollapseAnim 의 OnDone 이 담당한다.

  StartCollapseAnim(AItem, AIndex, LExpanding, AIsGroupHeader);
end;

procedure TNavView.SetAllCollapsed(AList: TNavItems; ACollapsed: Boolean);
begin
  for var LItem in AList do
  begin
    if (LItem.Kind = nikGroupHeader) or (LItem.SubItems.Count > 0) then
    begin
      LItem.Collapsed := ACollapsed;
    end;

    if LItem.SubItems.Count > 0 then
    begin
      SetAllCollapsed(LItem.SubItems, ACollapsed);
    end;
  end;
end;

procedure TNavView.CollapseAll;
begin
  SetAllCollapsed(FItems, True);
  Rebuild;
end;

procedure TNavView.ExpandAll;
begin
  SetAllCollapsed(FItems, False);
  Rebuild;
end;

procedure TNavView.StartCollapseAnim(AItem: TNavItem; AIndex: Integer; AExpanding, AIsGroupHeader: Boolean);
begin
  // 진행 중이던 애니를 안전하게 정지(콜백 없음)한 뒤 새로 시작한다(점프는 감수 — MouseDown 이
  // 애니 진행 중 본문 클릭을 무시하므로 사용자 재토글로는 사실상 발생하지 않지만, 방어적으로 유지).
  TAnimate.Stop(Self);

  FAnimItem := nil;

  var LBlockTop: Integer;
  var LBlockH: Integer;
  ComputeAnimBlock(AIndex, LBlockTop, LBlockH);

  if LBlockH <= 0 then
  begin
    // 자식 행이 없다(전부 비표시 등) — 애니메이션 없이 즉시 확정한다.
    if not AExpanding then
    begin
      AItem.Collapsed := True;
      Rebuild;

      if AIsGroupHeader then
      begin
        DoGroupToggle(AItem);
      end;
    end;

    Exit;
  end;

  FAnimItem := AItem;
  FAnimIsGroupHeader := AIsGroupHeader;
  FAnimBlockTop := LBlockTop;
  FAnimBlockH := LBlockH;
  FAnimExpanding := AExpanding;
  FAnimExpandedContentH := ContentHeight;

  if AExpanding then
  begin
    FAnimProgress := 0;
  end
  else
  begin
    FAnimProgress := 1;
  end;

  // 첫 타이머 틱을 기다리지 않고 progress=0(펼침)/1(접힘) 상태의 콘텐츠 높이를 즉시 반영한다.
  UpdateAnimContentSize;
  Invalidate;

  { 전역 엔진이 굴린다 — 컨트롤마다 타이머를 두지 않는다. }
  TAnimate.Run(Self, 200, ekOutCubic,
    procedure(AEased: Single)
    begin
      if FAnimExpanding then
      begin
        FAnimProgress := AEased;
      end
      else
      begin
        FAnimProgress := 1 - AEased;
      end;

      UpdateAnimContentSize;
      Invalidate;
    end,
    procedure
    begin
      var LItem := FAnimItem;
      var LIsGroupHeader := FAnimIsGroupHeader;
      var LWasCollapsing := not FAnimExpanding;

      FAnimItem := nil;

      if LWasCollapsing then
      begin
        LItem.Collapsed := True;
      end;

      // 최종 상태 확정 — 정확한 FVisual/콘텐츠 높이/스크롤 화살표.
      Rebuild;
      UpdateScrollArrows;
      Invalidate;

      if LIsGroupHeader and LWasCollapsing then
      begin
        DoGroupToggle(LItem);
      end;
    end);
end;

procedure TNavView.UpdateAnimContentSize;
begin
  var LHiddenPx := FAnimBlockH - Round(FAnimProgress * FAnimBlockH);

  SetContentSize(Width, FAnimExpandedContentH - LHiddenPx);

  // SetContentSize 는 DoScroll 을 트리거하지 않아 화살표 표시가 갱신되지 않는다 — 애니 중
  // 콘텐츠 높이가 오버플로 임계를 넘나들 때 화살표가 매 프레임 즉시 반영되도록 명시적으로 호출.
  UpdateScrollArrows;
end;

procedure TNavView.MouseDown(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer);
begin
  // 우측 리사이즈 그립 — 베이스(TScrollControl)의 세로 스크롤바 히트 영역(우측 약 10px)과 같은
  // 가장자리를 공유한다. inherited 호출(그 안에서 FScroll.MouseDown 이 스크롤바 트랙 처리로 새어
  // 나갈 수 있다)보다 먼저 그립 판정을 끝내고, 그립이면 여기서 종료한다(inherited 호출 전 Exit).
  if (AButton = mbLeft) and ResizeGripRect.Contains(Point(AX, AY)) then
  begin
    FResizing := True;
    FResizeStartX := AX;
    FResizeStartWidth := Width;
    MouseCapture := True;
    // 드래그로 폭이 바뀌기 전, 마우스를 누른 순간 즉시 리사이즈 막대가 보이도록 재페인트한다.
    Invalidate;
    Exit;
  end;

  // 인텔리전트 스크롤 화살표 — 세로 스크롤바 트랙(우측)과 상/하단 코너에서 겹친다. 스크롤바 트랙
  // 처리(inherited 의 FScroll.MouseDown 페이지 점프)보다 먼저 화살표 존을 판정해, 화면상 위에 그려진
  // 화살표를 눌렀을 때 실제로 화살표의 스무스 점프가 실행되도록(시각=입력) 한다. inherited 호출 전 Exit.
  if (AButton = mbLeft) and not IsScrollDragging then
  begin
    if FShowScrollUpArrow and ScrollArrowUpRect.Contains(Point(AX, AY)) then
    begin
      StartScrollAnim(ScrollTop - MulDiv(NAV_SCROLL_JUMP, CurrentPPI, 96));
      Exit;
    end;

    if FShowScrollDownArrow and ScrollArrowDownRect.Contains(Point(AX, AY)) then
    begin
      StartScrollAnim(ScrollTop + MulDiv(NAV_SCROLL_JUMP, CurrentPPI, 96));
      Exit;
    end;
  end;

  inherited;

  // 우클릭 컨텍스트 메뉴 — 헤더(햄버거/검색)·하단 고정 Footer 스트립·리사이즈 그립은 제외하고
  // 본문 항목 영역에서만 반응한다. 좌클릭 선택/토글 흐름과 완전히 분리된 별도 경로이므로 여기서
  // 처리를 끝낸다(이후의 좌클릭 전용 로직으로 흘러가지 않는다).
  if AButton = mbRight then
  begin
    if (AY >= EffectiveHeaderHeight) and not ResizeGripRect.Contains(Point(AX, AY))
      and not ((FFooterHeight > 0) and (AY >= FooterStripRect.Top)) then
    begin
      ShowContextMenu(AX, AY);
    end;

    Exit;
  end;

  if AButton <> mbLeft then
  begin
    Exit;
  end;

  if IsScrollDragging or IsScrollBarHit(AX, AY) then
  begin
    Exit;
  end;

  if CanFocus and not Focused then
  begin
    SetFocus;
  end;

  // 헤더 영역(햄버거 버튼·검색창)은 본문 항목 히트테스트(RowIndexAtY)로 흘러가지 않도록 먼저 분리 처리.
  // 검색창 자체는 이제 자식 컨트롤(FSearchBox)이라 클릭이 이 MouseDown 으로 넘어오지 않고 자식이
  // 직접 받는다 — 여기서는 햄버거 버튼만 히트테스트한다.
  if AY < EffectiveHeaderHeight then
  begin
    if FHeader.ShowHamburger and HeaderHamburgerRect.Contains(Point(AX, AY)) then
    begin
      ToggleCompact;
      Exit;
    end;

    Exit;
  end;

  // 하단 고정 Footer 스트립 — 헤더와 대칭으로 스크롤·reveal 애니와 무관하게 항상 히트 가능하다
  // (Footer 는 FVisual 이 아니라 FVisualFooter 에 있으므로 아래 본문 히트테스트로 흘러가지 않게
  // 먼저 분리 처리한다). Footer 는 그룹 헤더/서브를 두더라도 애니 없이 즉시 토글한다(항상 고정
  // 표시라는 전제와 애니 대상은 FVisual 인덱스 기준인 ToggleItemCollapse/ComputeAnimBlock 을
  // Footer 까지 확장하지 않기 위함 — 실무상 Footer 는 평면 리프 항목뿐이다).
  var LFooterIndex := FooterRowIndexAtY(AY);
  if LFooterIndex >= 0 then
  begin
    var LFooterItem := FVisualFooter[LFooterIndex].Item;

    if not IsRule(LFooterItem) and LFooterItem.Enabled then
    begin
      if LFooterItem.Kind = nikGroupHeader then
      begin
        LFooterItem.Collapsed := not LFooterItem.Collapsed;
        Rebuild;
        DoGroupToggle(LFooterItem);
      end
      else
      if LFooterItem.SubItems.Count > 0 then
      begin
        if FDisplayMode = nvmCompact then
        begin
          ShowSubFlyout(LFooterItem, FooterStripRect.Top + FVisualFooter[LFooterIndex].Y);
        end
        else
        begin
          LFooterItem.Collapsed := not LFooterItem.Collapsed;
          Rebuild;
        end;
      end
      else
      begin
        SelectLeafItem(LFooterItem);
      end;
    end;

    Exit;
  end;

  // (인텔리전트 스크롤 화살표 히트는 inherited 앞에서 이미 처리했다 — 스크롤바 트랙과의 코너 겹침에서
  //  화살표가 입력 우선하도록.)

  // reveal 애니 진행 중엔 본문 히트를 무시한다 — FVisual 이 최종(펼침) 배치를 기준으로 하는 반면
  // 화면상 행 위치는 클립/오프셋으로 임시 표시 중이라 좌표가 어긋난다. 애니는 짧게(200ms) 끝난다.
  if FAnimItem <> nil then
  begin
    Exit;
  end;

  var LIndex := RowIndexAtY(AY);
  if LIndex < 0 then
  begin
    Exit;
  end;

  var LItem := FVisual[LIndex].Item;

  // 구분선·비활성 항목은 클릭을 무시한다.
  if IsRule(LItem) or not LItem.Enabled then
  begin
    Exit;
  end;

  if LItem.Kind = nikGroupHeader then
  begin
    // 필터 활성 중에는 매칭으로 강제 표시된 헤더일 뿐이므로 토글을 무시한다
    // (Collapsed 를 건드리면 검색 해제 후 사용자가 설정해둔 접힘 상태가 뒤바뀐다).
    if not IsFilterActive then
    begin
      ToggleItemCollapse(LItem, LIndex, True);
    end;

    Exit;
  end;

  // 서브 항목을 가진 nikItem.
  if LItem.SubItems.Count > 0 then
  begin
    // Compact 에선 인라인 토글이 아니라 아이콘 우측에 서브 목록 flyout 팝업을 띄운다
    // (레일에는 최상위 아이콘만 — AppendVisualList 참조).
    if FDisplayMode = nvmCompact then
    begin
      ShowSubFlyout(LItem, FVisual[LIndex].Y - ScrollTop + EffectiveHeaderHeight);
      Exit;
    end;

    // Expanded — 기존 그대로 클릭은 선택이 아니라 서브 열림/닫힘 토글.
    // 필터 활성 중에는 매칭으로 강제 표시된 부모일 뿐이므로 토글을 무시한다(위와 동일 이유).
    if not IsFilterActive then
    begin
      ToggleItemCollapse(LItem, LIndex, False);
    end;

    Exit;
  end;

  // 리프(서브 없는 nikItem, 최상위든 서브든 동일) — 현재 위치로 선택.
  SelectLeafItem(LItem);
end;

procedure TNavView.ShowContextMenu(AX, AY: Integer);
var
  LNode: TNavItem;
  LIsGroupHeader: Boolean;
begin
  // TPopupMenu 인스턴스는 첫 우클릭에서 지연 생성해 Owner=Self 로 소유시킨다 — 컨트롤 소멸 시
  // TComponent 소유권으로 자동 해제되므로 별도 FreeAndNil 이 필요 없다. 이후 우클릭마다 Clear 로
  // 항목을 비우고 다시 구성한다(누수·이중 해제 없음).
  if not Assigned(FContextMenu) then
  begin
    FContextMenu := TPopupMenu.Create(Self);
  end;

  FContextMenu.Clear;

  // 현재 선택 노드(FSelectedKey) 기준으로 메뉴를 구성한다 — 우클릭 위치의 항목이 아니라 항상
  // 현재 선택된 노드 기준(브리프 요구사항).
  LNode := FindItemByKey(FItems, FSelectedKey);

  if Assigned(LNode) and ((LNode.Kind = nikGroupHeader) or (LNode.SubItems.Count > 0)) then
  begin
    LIsGroupHeader := (LNode.Kind = nikGroupHeader);

    var LCaption: string;
    if LNode.Collapsed then
    begin
      LCaption := SRes(@SNavViewExpandCaption);
    end
    else
    begin
      LCaption := SRes(@SNavViewCollapseCaption);
    end;

    FContextMenu.AddItem(LCaption,
      procedure(Sender: TObject)
      begin
        var LVisualIndex := -1;
        for var I := 0 to FVisual.Count - 1 do
        begin
          if FVisual[I].Item = LNode then
          begin
            LVisualIndex := I;
            Break;
          end;
        end;

        if LVisualIndex >= 0 then
        begin
          // 개별 토글은 기존 ToggleItemCollapse 를 그대로 재사용해 reveal 애니메이션을 유지한다.
          ToggleItemCollapse(LNode, LVisualIndex, LIsGroupHeader);
        end
        else
        begin
          // 현재 화면에 표시되지 않는 노드(상위 섹션이 접혀 있는 등)라 애니 대상 FVisual 인덱스를
          // 구할 수 없다 — 애니메이션 없이 상태만 반영한다.
          LNode.Collapsed := not LNode.Collapsed;
          Rebuild;
        end;
      end);

    FContextMenu.AddSeparator;
  end;

  FContextMenu.AddItem(SLang('navview.menu.collapse.all'),
    procedure(Sender: TObject)
    begin
      CollapseAll;
    end);

  FContextMenu.AddItem(SLang('navview.menu.expand.all'),
    procedure(Sender: TObject)
    begin
      ExpandAll;
    end);

  var LScreenPt := ClientToScreen(Point(AX, AY));
  FContextMenu.Popup(LScreenPt.X, LScreenPt.Y);
end;

procedure TNavView.MouseMove(AShift: TShiftState; AX, AY: Integer);
begin
  // 리사이즈 드래그 중이면 그립 로직만 처리한다 — 베이스/화살표 호버/항목 호버 갱신은 건드리지 않는다.
  if FResizing then
  begin
    var LMinWidth := MulDiv(FMinWidth, CurrentPPI, 96);
    var LMaxWidth := MulDiv(FMaxWidth, CurrentPPI, 96);
    var LNewWidth := FResizeStartWidth + (AX - FResizeStartX);

    if LNewWidth < LMinWidth then
    begin
      LNewWidth := LMinWidth;
    end;
    if LNewWidth > LMaxWidth then
    begin
      LNewWidth := LMaxWidth;
    end;

    Width := LNewWidth;
    Exit;
  end;

  inherited;

  if IsScrollDragging then
  begin
    Exit;
  end;

  // 화살표 존 호버 유지 → 연속 스크롤 타이머(벗어나면 정지).
  if FShowScrollUpArrow and ScrollArrowUpRect.Contains(Point(AX, AY)) then
  begin
    StartScrollHold(NAV_TIMER_HOLD_UP);
  end
  else
  if FShowScrollDownArrow and ScrollArrowDownRect.Contains(Point(AX, AY)) then
  begin
    StartScrollHold(NAV_TIMER_HOLD_DOWN);
  end
  else
  begin
    KillScrollHoldTimer;
  end;

  // 하단 고정 Footer 스트립 호버 — 헤더와 대칭으로 스크롤·reveal 애니와 무관하게 항상 갱신한다.
  // 구분선 위에서는 호버를 걸지 않는다(본문과 동일 규칙).
  var LFooterIndex := FooterRowIndexAtY(AY);
  if (LFooterIndex >= 0) and IsRule(FVisualFooter[LFooterIndex].Item) then
  begin
    LFooterIndex := -1;
  end;

  if LFooterIndex <> FFooterHoverIndex then
  begin
    FFooterHoverIndex := LFooterIndex;
    ChangeHotPart(FooterPartId(LFooterIndex));
    Invalidate;
  end;

  if LFooterIndex >= 0 then
  begin
    // 마우스가 Footer 위에 있으면 본문 호버는 해제한다(동시에 두 영역이 호버되지 않게).
    if FHoverIndex >= 0 then
    begin
      FHoverIndex := -1;
      Invalidate;
    end;

    Exit;
  end;

  // reveal 애니 진행 중엔 본문 호버 갱신을 멈춘다(MouseDown 과 동일 이유 — 좌표가 임시로 어긋난다).
  if FAnimItem <> nil then
  begin
    Exit;
  end;

  var LIndex := RowIndexAtY(AY);

  // 구분선 위에서는 호버를 걸지 않는다. 컨트롤 행은 ActivateOnClick 이고 아직 플레이스홀더
  // 상태(비활성)일 때만 일반 항목처럼 호버를 건다 — 이미 활성화됐거나 ActivateOnClick 이
  // 아니면(자식이 항상 표시) 자식 창이 마우스를 직접 받으므로 여기 호버는 의미가 없다.
  if LIndex >= 0 then
  begin
    var LHoverItem := FVisual[LIndex].Item;
    if IsRule(LHoverItem) then
    begin
      LIndex := -1;
    end;
  end;

  if LIndex <> FHoverIndex then
  begin
    FHoverIndex := LIndex;
    ChangeHotPart(LIndex);   { 항목 인덱스가 곧 부분 ID — "없음"인 -1 이 NO_PART 와 맞는다 }
    Invalidate;
  end;
end;

procedure TNavView.MouseUp(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer);
begin
  if FResizing then
  begin
    try
      FSavedWidth := Width;
      DoWidthChanged;
    finally
      FResizing := False;
      // 리사이즈 종료 즉시 수직 막대가 사라지도록 재페인트한다(마우스 이동을 기다리지 않음).
      Invalidate;

      if MouseCapture then
      begin
        MouseCapture := False;
      end;
    end;

    Exit;
  end;

  inherited;
end;

procedure TNavView.CMMouseLeave(var AMsg: TMessage);
begin
  inherited;

  // 마우스가 컨트롤을 벗어나면 화살표 호버 연속 스크롤도 함께 멈춘다.
  KillScrollHoldTimer;

  if FHoverIndex >= 0 then
  begin
    FHoverIndex := -1;
    ChangeHotPart(NO_PART);
    Invalidate;
  end;

  if FFooterHoverIndex >= 0 then
  begin
    FFooterHoverIndex := -1;
    ChangeHotPart(NO_PART);
    Invalidate;
  end;
end;

procedure TNavView.KillScrollHoldTimer;
begin
  if FScrollHoldTimerId = 0 then
  begin
    Exit;
  end;

  if HandleAllocated then
  begin
    Winapi.Windows.KillTimer(Handle, FScrollHoldTimerId);
  end;

  FScrollHoldTimerId := 0;
end;

procedure TNavView.StartScrollHold(ATimerId: NativeUInt);
begin
  if FScrollHoldTimerId = ATimerId then
  begin
    Exit;
  end;

  KillScrollHoldTimer;

  // SetTimer 는 성공 시 요청한 ID 를 그대로 반환하고 실패 시 0 을 반환한다 — 반환값을 그대로
  // 저장하면 실패 상황이 "타이머 없음"(0) 센티널과 자연스럽게 일치한다.
  FScrollHoldTimerId := Winapi.Windows.SetTimer(Handle, ATimerId, NAV_SCROLL_HOLD_INTERVAL, nil);
end;

procedure TNavView.StartScrollAnim(ATargetTop: Integer);
begin
  // 클릭 점프는 호버 연속 스크롤과 동시에 진행하지 않는다.
  KillScrollHoldTimer;

  var LMaxScrollTop := Max(0, ContentHeight - ScrollViewportRect.Height);
  var LTarget := ATargetTop;
  if LTarget < 0 then
  begin
    LTarget := 0;
  end;
  if LTarget > LMaxScrollTop then
  begin
    LTarget := LMaxScrollTop;
  end;

  FScrollFrom := ScrollTop;
  FScrollTo := LTarget;
  if FScrollFrom = FScrollTo then
  begin
    Exit;
  end;

  { 주의: 진행 중이던 <b>스크롤</b>만 끊는다 — 이 컨트롤은 펼침/접힘에도 엔진을 쓰므로
    CancelFor(Self) 로 대상 전체를 멈추면 그쪽까지 죽는다. }
  TAnimEngine.Cancel(FScrollAnim);

  FScrollAnim := TAnimEngine.Start(Self, NAV_SCROLL_ANIM_MS, ekOutQuad,
    procedure(AProgress: Single)
    begin
      { 기존 손계산(1 - Sqr(1 - t))이 곧 ease-out 2차라 ekOutQuad 와 같은 곡선이다. }
      ScrollTop := FScrollFrom + Round((FScrollTo - FScrollFrom) * AProgress);
    end);
end;

procedure TNavView.WMTimer(var AMsg: TWMTimer);
begin
  if csDestroying in ComponentState then
  begin
    Exit;
  end;

  // WPARAM(TimerID) 은 8바이트 순서형이라 case 대신 if/else 체인으로 비교한다(Vcl.Bar.Popup.pas 와 동일 관례).
  if AMsg.TimerID = NAV_TIMER_HOLD_UP then
  begin
    ScrollTop := ScrollTop - MulDiv(NAV_SCROLL_HOLD_STEP, CurrentPPI, 96);

    if ScrollTop <= 0 then
    begin
      KillScrollHoldTimer;
    end;
  end
  else
  if AMsg.TimerID = NAV_TIMER_HOLD_DOWN then
  begin
    ScrollTop := ScrollTop + MulDiv(NAV_SCROLL_HOLD_STEP, CurrentPPI, 96);

    if ScrollTop >= Max(0, ContentHeight - ScrollViewportRect.Height) then
    begin
      KillScrollHoldTimer;
    end;
  end;
end;

procedure TNavView.SelectLeafItem(AItem: TNavItem);
begin
  { 주의: 「선택됨」 처리기가 내비 항목을 다시 짜면(작업 공간·권한 전환) AItem 은 해제된다. 열쇠를 적어 두고
    두 번째 이벤트 전에 그 열쇠로 다시 찾는다. }
  var LKey := AItem.Key;
  { 그 항목이 있던 목록에서 찾는다 — 본문과 하단에 같은 열쇠가 있을 수 있다. }
  var LList := FItems;
  if FindItemByKey(FFooterItems, LKey) = AItem then
  begin
    LList := FFooterItems;
  end;

  SelectedKey := LKey;
  DoItemSelected(AItem);

  var LItem := AItem;
  if LKey <> '' then
  begin
    LItem := FindItemByKey(LList, LKey);
  end;

  if LItem <> nil then
  begin
    DoItemClick(LItem);
  end;

  // 검색 결과에서 리프를 골랐으면 필터를 벗어나 전체 목록으로 복귀시킨다.
  if FSearchText <> '' then
  begin
    SearchText := '';
  end;
end;

procedure TNavView.ShowSubFlyout(AItem: TNavItem; AItemTopY: Integer);
begin
  if (AItem = nil) or (AItem.SubItems.Count = 0) then
  begin
    Exit;
  end;

  var LContent := TNavFlyoutContent.Create(nil);
  var LPopup: TPopupControl := nil;
  try
    LContent.Images := FImagesLink.Images;
    LContent.ParentItem := AItem;
    LContent.SelectedKey := FSelectedKey;
    LContent.OnItemPick := FlyoutItemPick;

    var LSz := LContent.PreferredSize;
    LContent.SetBounds(0, 0, LSz.cx, LSz.cy);

    LPopup := TPopupControl.CreatePopup(LContent);

    // 행 화면(screen) 좌표 — 호출자(MouseDown)가 이미 본문/Footer 구분에 맞게 계산한 클라이언트
    // Y 좌표를 그대로 스크린 변환한다. 레일 우측 가장자리(Width)에 붙이고, 행 상단 Y 에 맞춘다.
    var LRowY := AItemTopY;
    var LPtRight := ClientToScreen(Point(Width, LRowY));
    var LFinalX := LPtRight.X;

    // 화면 경계 클램프 — 레일 우측에 표시할 공간이 부족하면 레일 좌측으로 뒤집는다.
    var LMonitor := Screen.MonitorFromPoint(LPtRight);
    if (LMonitor <> nil) and (LFinalX + LSz.cx > LMonitor.WorkareaRect.Right) then
    begin
      var LPtLeft := ClientToScreen(Point(0, LRowY));
      LFinalX := LPtLeft.X - LSz.cx;
    end;

    { ShowAt 은 자체 모달 루프(Application.HandleMessage)를 돈다. 그 도중 호스트 폼이 닫히면
      본체(Self)가 파괴될 수 있으므로 스택 지역 생존 플래그로 감지한다
      (TCustomDropDownButton.DropDown 과 동일한 방어 패턴). 파괴된 경우 이후 Self 필드(FFlyoutAliveFlag
      복원)는 만지지 않는다. LContent/LPopup(둘 다 Owner=nil)은 지역 참조이므로 Self 생존 여부와
      무관하게 항상 해제해 누수를 막는다. }
    var LPrevFlag := FFlyoutAliveFlag;
    var LAlive := True;
    FFlyoutAliveFlag := @LAlive;
    FActiveFlyoutPopup := LPopup;
    try
      LPopup.ShowAt(LFinalX, LPtRight.Y);
    finally
      if LAlive then
      begin
        FFlyoutAliveFlag := LPrevFlag;
        FActiveFlyoutPopup := nil;
      end;
    end;
  finally
    LContent.Parent := nil;
    LContent.OnItemPick := nil;
    LPopup.Free;
    LContent.Free;
  end;
end;

procedure TNavView.WMGetDlgCode(var AMsg: TWMGetDlgCode);
begin
  inherited;

  { 주의: 화살표를 달라고 하지 않으면 대화상자 처리로 새어 나가 KeyDown 에 오지 않는다.
    Tab 은 달라 하지 않는다 — 내비게이션을 <b>빠져나가는</b> 것이 맞다. }
  AMsg.Result := AMsg.Result or DLGC_WANTCHARS or DLGC_WANTARROWS;
end;

function TNavView.IsRule(AItem: TNavItem): Boolean;
begin
  Result := (AItem.Kind = nikSeparator) or ((AItem.Kind = nikGroupHeader) and (FDisplayMode = nvmCompact));
end;

function TNavView.KeyRowSelectable(AIndex: Integer): Boolean;
begin
  Result := False;

  if (FVisual = nil) or (AIndex < 0) or (AIndex >= FVisual.Count) then
  begin
    Exit;
  end;

  var LItem := FVisual[AIndex].Item;
  Result := Assigned(LItem) and not IsRule(LItem) and LItem.Enabled;
end;

procedure TNavView.MoveKeyIndex(ADelta: Integer);
begin
  if (FVisual = nil) or (FVisual.Count = 0) then
  begin
    FKeyIndex := -1;

    Exit;
  end;

  var LNext := FKeyIndex;

  if ADelta = 0 then
  begin
    if KeyRowSelectable(LNext) then
    begin
      Exit;
    end;

    { 아직 자리가 없으면 <b>지금 선택된 항목</b>에서 출발한다 — 포커스를 받자마자
      엉뚱한 곳으로 튀지 않게. }
    LNext := -1;
    for var I := 0 to FVisual.Count - 1 do
    begin
      if KeyRowSelectable(I) and (FVisual[I].Item.Key <> '') and
         (FVisual[I].Item.Key = FSelectedKey) then
      begin
        LNext := I;

        Break;
      end;
    end;

    if LNext < 0 then
    begin
      for var I := 0 to FVisual.Count - 1 do
      begin
        if KeyRowSelectable(I) then
        begin
          LNext := I;

          Break;
        end;
      end;
    end;
  end
  else
  begin
    if LNext < 0 then
    begin
      if ADelta > 0 then
      begin
        LNext := -1;
      end
      else
      begin
        LNext := FVisual.Count;
      end;
    end;

    var LTried := 0;
    repeat
      LNext := LNext + ADelta;

      { 끝에서 멈춘다 — 목록이 길어 순환하면 어디로 갔는지 알기 어렵다. }
      if (LNext < 0) or (LNext >= FVisual.Count) then
      begin
        Exit;
      end;

      Inc(LTried);
    until KeyRowSelectable(LNext) or (LTried > FVisual.Count);

    if not KeyRowSelectable(LNext) then
    begin
      Exit;
    end;
  end;

  FKeyIndex := LNext;

  { 화면 밖으로 나가면 따라간다 — 옮겼는데 보이지 않으면 옮긴 줄 모른다. }
  if FKeyIndex >= 0 then
  begin
    var LRow := FVisual[FKeyIndex];
    ScrollIntoView(LRow.Y, LRow.Y + LRow.H, True);
  end;

  { 주의: <b>옮기면 <u>그 자리에서</u> 고른다</b>. 화살표가 자리만 옮기고 <c>Enter</c> 를
    눌러야 골라지면 <b>오른쪽 본문이 따라오지 않아</b>
    무엇을 고르는 중인지 보이지 않는다 — 목록을 훑는 목적이 「그 내용을 보는 것」인 자리
    (설정 창·탐색기·메일 폴더)에서는 옮김이 곧 고름이다. 윈도우 설정·아웃룩·비주얼 스튜디오
    옵션이 모두 그렇다.
    주의: <b>펼치고 접는 항목은 고르지 않는다</b> — 그룹 머리에서 고르면 본문이 없다. 그때는
    자리만 옮기고 <c>→</c>·<c>Enter</c> 가 펼친다.
    주의: <b>마우스와 <u>같은 경로</u></b>(<c>SelectLeafItem</c>)라 선택 갱신·이벤트·검색 종료가
    한 번에 맞는다. 이미 고른 것이면 다시 고르지 않는다.
    주의: <b>포커스를 받기만 한 것은 고른 것이 아니다</b>(ADelta = 0) — 창이 활성화될 때 첫 항목이 저절로 골라져
    앱이 화면을 하나 더 열었다. }
  if (ADelta <> 0) and KeyRowSelectable(FKeyIndex) then
  begin
    var LItem := FVisual[FKeyIndex].Item;

    if (LItem.Kind <> nikGroupHeader) and (LItem.SubItems.Count = 0) and
       ((LItem.Key = '') or (LItem.Key <> FSelectedKey)) then
    begin
      SelectLeafItem(LItem);
    end;
  end;

  Invalidate;
end;

procedure TNavView.DoEnter;
begin
  inherited;

  MoveKeyIndex(0);
  Invalidate;
end;

procedure TNavView.DoExit;
begin
  FKeyIndex := -1;
  Invalidate;

  inherited;
end;

procedure TNavView.KeyDown(var Key: Word; Shift: TShiftState);
begin
  case Key of
    VK_DOWN:
      begin
        MoveKeyIndex(1);
        Key := 0;

        Exit;
      end;

    VK_UP:
      begin
        MoveKeyIndex(-1);
        Key := 0;

        Exit;
      end;

    VK_HOME:
      begin
        FKeyIndex := -1;
        MoveKeyIndex(1);
        Key := 0;

        Exit;
      end;

    VK_END:
      begin
        FKeyIndex := FVisual.Count;
        MoveKeyIndex(-1);
        Key := 0;

        Exit;
      end;

    VK_RIGHT, VK_LEFT:
      begin
        { 트리 관례 — → 는 펼치고 ← 는 접는다. 접을 수 없는 항목이면 아무 일도 하지 않는다. }
        if KeyRowSelectable(FKeyIndex) then
        begin
          var LItem := FVisual[FKeyIndex].Item;
          var LCanFold := (LItem.Kind = nikGroupHeader) or (LItem.SubItems.Count > 0);
          if LCanFold and (FDisplayMode = nvmCompact) then
          begin
            if Key = VK_RIGHT then
            begin
              ShowSubFlyout(LItem, FVisual[FKeyIndex].Y - ScrollTop + EffectiveHeaderHeight);
            end;
          end
          else
          if LCanFold and (LItem.Collapsed = (Key = VK_RIGHT)) then
          begin
            ToggleItemCollapse(LItem, FKeyIndex, LItem.Kind = nikGroupHeader);
          end;
        end;

        Key := 0;

        Exit;
      end;

    VK_RETURN, VK_SPACE:
      begin
        if KeyRowSelectable(FKeyIndex) then
        begin
          var LItem := FVisual[FKeyIndex].Item;
          if (FDisplayMode = nvmCompact) and (LItem.SubItems.Count > 0) then
          begin
            { 클릭과 같다 — 서브는 레일에 없으므로 접힘을 뒤집으면 보이는 것이 없다. }
            ShowSubFlyout(LItem, FVisual[FKeyIndex].Y - ScrollTop + EffectiveHeaderHeight);
          end
          else
          if (LItem.Kind = nikGroupHeader) or (LItem.SubItems.Count > 0) then
          begin
            ToggleItemCollapse(LItem, FKeyIndex, LItem.Kind = nikGroupHeader);
          end
          else
          begin
            { 주의: 고르기는 SelectLeafItem 을 쓴다 — 마우스 클릭과 <b>같은 경로</b>라
              선택 갱신·이벤트·검색 종료가 한 번에 맞는다. }
            SelectLeafItem(LItem);
          end;
        end;

        Key := 0;

        Exit;
      end;
  end;

  inherited;
end;

procedure TNavView.CMCancelMode(var AMsg: TMessage);
begin
  inherited;

  // CM_CANCELMODE 는 팝업 메뉴 표시 등 VCL 이 "진행 중인 모드 취소"를 통지하는 경로로, 실제 OS 캡처
  // 변경(WM_CAPTURECHANGED) 없이도 발생한다. 이 경로로만 취소가 통지되는 경우에도 FResizing 이
  // 고착되지 않도록 함께 정리한다(비정상 취소이므로 FSavedWidth/OnWidthChanged 는 발생시키지 않는다).
  var LWasResizing := FResizing;
  FResizing := False;
  // 리사이즈 중 취소되면 수직 막대가 즉시 사라지도록 재페인트한다.
  if LWasResizing then
  begin
    Invalidate;
  end;

  // WMCaptureChanged 와 달리 CM_CANCELMODE 시점엔 캡처가 아직 이 컨트롤에 남아 있을 수 있다 —
  // 방어적으로 해제해 마우스 입력이 고착되지 않게 한다.
  if MouseCapture then
  begin
    MouseCapture := False;
  end;
end;

procedure TNavView.WMCaptureChanged(var AMsg: TMessage);
begin
  inherited;

  // 드래그 도중 다른 창/컨트롤이 마우스 캡처를 가져가면(Alt+Tab, 모달 팝업 등) FResizing 이 True 로
  // 고착되는 것을 막는다 — 캡처는 이미 넘어간 뒤이므로 MouseCapture 해제는 하지 않는다(MouseUp 과
  // 대칭인 정상 종료 경로가 아니라 비정상 취소이므로 FSavedWidth/OnWidthChanged 는 발생시키지 않는다).
  var LWasResizing := FResizing;
  FResizing := False;
  // 리사이즈 중 캡처가 넘어가면 수직 막대가 즉시 사라지도록 재페인트한다.
  if LWasResizing then
  begin
    Invalidate;
  end;
end;

procedure TNavView.WMSetCursor(var AMsg: TWMSetCursor);
begin
  // 드래그 중이면 커서 위치와 무관하게 항상 리사이즈 커서를 유지한다.
  if FResizing or ((AMsg.HitTest = HTCLIENT) and ResizeGripRect.Contains(ScreenToClient(Mouse.CursorPos))) then
  begin
    Winapi.Windows.SetCursor(Screen.Cursors[crSizeWE]);
    AMsg.Result := 1;
    Exit;
  end;

  inherited;
end;

{$REGION 'TNavView (IAccessibleControl)'}
function TNavView.UIARole: TUIARole;
begin
  // TTreeView 대체 목적 — 트리와 동일한 계층 네비게이션 역할로 노출한다.
  Result := urTree;
end;

function TNavView.UIAName: string;
begin
  Result := Hint;
  if Result = '' then
  begin
    Result := Name;
  end;
end;

function TNavView.UIAValue: string;
begin
  // 컨트롤 자체는 단일 Value 를 갖지 않는다(선택 위치는 요소 단위로 보고).
  Result := '';
end;

function TNavView.UIAPatterns: TUIAPatterns;
begin
  // 루트는 선택 컨테이너(Selection) + 스크롤 가능 — 개별 항목이 SelectionItem/ExpandCollapse/
  // Invoke 를 갖는다(TCustomTreeView 관례와 동일). upScroll 은 베이스(TScrollControl) 의
  // IAccessibleScroll 구현이 GetScrollInfo 를 그대로 처리한다.
  Result := [upSelection, upScroll];
end;

function TNavView.UIAEnabled: Boolean;
begin
  Result := Enabled;
end;

procedure TNavView.UIAInvoke;
begin
  // no-op — 컨트롤 자체는 Invoke 대상 아님.
end;

function TNavView.UIAToggleState: TUIAToggle;
begin
  Result := utOff;
end;

procedure TNavView.UIAToggle;
begin
  // no-op.
end;

function TNavView.UIAReadOnly: Boolean;
begin
  Result := True;
end;

procedure TNavView.UIASetValue(const AValue: string);
begin
  // no-op.
end;

function TNavView.UIAElements: TUIAElements;
begin
  // 프로바이더가 메인 스레드에서 호출한다(VCL 접근 안전). 현재 표시 중인(FVisual/FVisualFooter) 행만
  // 값복사 스냅샷으로 반환한다 — 접힌 섹션·서브는 Rebuild 가 애초에 걸러내므로(TCustomTreeView 의
  // "가시 노드만" 관례와 동일) 별도 필터링이 필요 없다. Footer 는 스크롤 콘텐츠에서 분리됐지만 UIA
  // 에는 계속 노출한다 — Id 공간을 이어붙여(0..FVisual.Count-1 본문, 그 다음 Footer) 기존 "Id=인덱스"
  // 관례(TCustomTreeView/TPageControl)를 유지한다(<see cref="ItemForUIAId"/> 참조). 구분선은
  // 요소를 만들지 않지만 인덱스는 밀집 재번호 없이 그대로 두어(건너뛸 뿐) ParentId 참조가 항상
  // 유효하게 한다.
  Result := nil;

  if (FVisual.Count = 0) and (FVisualFooter.Count = 0) then
  begin
    Exit;
  end;

  var LList := TList<TUIAElement>.Create;
  try
    var LLastHeaderId := -1;
    var LLastDepth0Id := -1;

    for var I := 0 to FVisual.Count - 1 do
    begin
      var LRow := FVisual[I];

      if IsRule(LRow.Item) then
      begin
        { 컨트롤 행은 자식 컨트롤 자신이 UIA 요소를 노출한다 — 여기서 또 내면 이중이 된다. }
        Continue;
      end;

      var LElement := Default(TUIAElement);
      LElement.Id := I;
      LElement.Role := urTreeItem;
      LElement.Name := LRow.Item.Caption;
      LElement.Value := LRow.Item.Badge;
      LElement.Level := LRow.Depth;
      LElement.Enabled := LRow.Item.Enabled;

      // 행 화면(screen) 사각형 — Paint 의 LRowY 계산과 동일(헤더 오프셋·스크롤 반영) 후 스크린 변환.
      var LRowY := LRow.Y - ScrollTop + EffectiveHeaderHeight;
      var LTopLeft := ClientToScreen(Point(0, LRowY));
      var LBotRight := ClientToScreen(Point(Width, LRowY + LRow.H));
      LElement.Bounds := TRect.Create(LTopLeft.X, LTopLeft.Y, LBotRight.X, LBotRight.Y);

      if LRow.Item.Kind = nikGroupHeader then
      begin
        // 섹션 헤더 — 다음 헤더 전까지 뒤이은 depth0 항목들의 부모가 된다.
        LElement.ParentId := -1;
        LElement.Expandable := True;
        LElement.Expanded := IsVisuallyExpanded(LRow.Item);
        LElement.Patterns := [upExpandCollapse];

        LLastHeaderId := I;
        LLastDepth0Id := -1;
      end
      else
      begin
        // nikItem(리프 또는 서브 보유) — 선택 상태는 Paint 의 LSelected 계산과 동일 규칙을 따른다.
        LElement.Selected := (LRow.Item.Key <> '') and (LRow.Item.Key = FSelectedKey);

        if LRow.Depth = 0 then
        begin
          LElement.ParentId := LLastHeaderId;
          LLastDepth0Id := I;
        end
        else
        begin
          // 서브 항목(Depth=1) — 직전 depth0 항목(FVisual 상 바로 앞서 나온 부모)이 부모다.
          LElement.ParentId := LLastDepth0Id;
        end;

        if LRow.Item.SubItems.Count > 0 then
        begin
          LElement.Expandable := True;
          LElement.Expanded := IsVisuallyExpanded(LRow.Item);
          LElement.Patterns := [upExpandCollapse];
        end
        else
        begin
          LElement.Patterns := [upSelectionItem, upInvoke];
        end;
      end;

      LList.Add(LElement);
    end;

    // 하단 고정 Footer 스트립 — 스크롤 오프셋 없이 스트립 로컬 Y 를 그대로 쓴다. Id 는 본문 뒤로
    // 이어붙이고(FVisual.Count 오프셋), 부모/헤더 추적은 본문과 독립적으로 새로 시작한다(Footer 는
    // 자기 헤더 없는 독립 목록).
    LLastHeaderId := -1;
    LLastDepth0Id := -1;

    var LFooterTop := FooterStripRect.Top;

    for var I := 0 to FVisualFooter.Count - 1 do
    begin
      var LRow := FVisualFooter[I];

      if IsRule(LRow.Item) then
      begin
        { 컨트롤 행은 자식 컨트롤 자신이 UIA 요소를 노출한다 — 여기서 또 내면 이중이 된다. }
        Continue;
      end;

      var LElement := Default(TUIAElement);
      LElement.Id := FVisual.Count + I;
      LElement.Role := urTreeItem;
      LElement.Name := LRow.Item.Caption;
      LElement.Value := LRow.Item.Badge;
      LElement.Level := LRow.Depth;
      LElement.Enabled := LRow.Item.Enabled;

      var LRowY := LFooterTop + LRow.Y;
      var LTopLeft := ClientToScreen(Point(0, LRowY));
      var LBotRight := ClientToScreen(Point(Width, LRowY + LRow.H));
      LElement.Bounds := TRect.Create(LTopLeft.X, LTopLeft.Y, LBotRight.X, LBotRight.Y);

      if LRow.Item.Kind = nikGroupHeader then
      begin
        LElement.ParentId := -1;
        LElement.Expandable := True;
        LElement.Expanded := IsVisuallyExpanded(LRow.Item);
        LElement.Patterns := [upExpandCollapse];

        LLastHeaderId := LElement.Id;
        LLastDepth0Id := -1;
      end
      else
      begin
        LElement.Selected := (LRow.Item.Key <> '') and (LRow.Item.Key = FSelectedKey);

        if LRow.Depth = 0 then
        begin
          LElement.ParentId := LLastHeaderId;
          LLastDepth0Id := LElement.Id;
        end
        else
        begin
          LElement.ParentId := LLastDepth0Id;
        end;

        if LRow.Item.SubItems.Count > 0 then
        begin
          LElement.Expandable := True;
          LElement.Expanded := IsVisuallyExpanded(LRow.Item);
          LElement.Patterns := [upExpandCollapse];
        end
        else
        begin
          LElement.Patterns := [upSelectionItem, upInvoke];
        end;
      end;

      LList.Add(LElement);
    end;

    Result := LList.ToArray;
  finally
    LList.Free;
  end;
end;

procedure TNavView.UIAElementInvoke(const AId: Integer);
begin
  // 활성화 — 선택/토글로 위임(TCustomTreeView 관례와 동일).
  UIAElementSelect(AId);
end;

procedure TNavView.UIAElementSelect(const AId: Integer);
begin
  var LItem := ItemForUIAId(AId);

  if (LItem = nil) or not LItem.Enabled then
  begin
    Exit;
  end;

  case LItem.Kind of
    nikGroupHeader:
    begin
      // 섹션 헤더는 선택 대상이 아니다 — 펼침/닫힘 토글로 라우팅한다(MouseDown 클릭과 동일 시맨틱).
      UIAElementExpand(AId, LItem.Collapsed);
    end;

    nikItem:
    begin
      if LItem.SubItems.Count > 0 then
      begin
        // 서브 보유 항목 클릭은 선택이 아니라 서브 목록 열림/닫힘 토글(MouseDown 과 동일 시맨틱).
        UIAElementExpand(AId, LItem.Collapsed);
      end
      else
      begin
        SelectLeafItem(LItem);
      end;
    end;
  else
    // 구분선은 선택 대상 아님(no-op).
  end;
end;

procedure TNavView.UIAElementExpand(const AId: Integer; AExpand: Boolean);
begin
  var LItem := ItemForUIAId(AId);

  if (LItem = nil) or not LItem.Enabled then
  begin
    Exit;
  end;

  // 필터 활성 중에는 매칭으로 강제 표시된 헤더/부모일 뿐이므로 토글을 무시한다(MouseDown 과 동일 이유).
  if IsFilterActive then
  begin
    Exit;
  end;

  case LItem.Kind of
    nikGroupHeader:
    begin
      if LItem.Collapsed = AExpand then
      begin
        LItem.Collapsed := not AExpand;
        Rebuild;
        DoGroupToggle(LItem);
      end;
    end;

    nikItem:
    begin
      if (LItem.SubItems.Count > 0) and (LItem.Collapsed = AExpand) then
      begin
        LItem.Collapsed := not AExpand;
        Rebuild;
      end;
    end;
  else
    // nikSeparator 는 확장 개념이 없음(no-op). 서브 없는 리프 nikItem 은 nikItem 분기의 가드에서 무시된다.
  end;
end;

function TNavView.UIASelected: Boolean;
begin
  Result := False;
end;

procedure TNavView.UIASelectSelf;
begin
  // no-op.
end;

procedure TNavView.UIAElementToggle(const AId: Integer);
begin
  // no-op.
end;

function TNavView.UIARange: TUIARange;
begin
  Result := Default(TUIARange);
end;

procedure TNavView.UIARangeSetValue(const AValue: Double);
begin
  // no-op.
end;

function TNavView.UIAExpanded: Boolean;
begin
  Result := False;
end;

procedure TNavView.UIAExpandSelf(const AExpand: Boolean);
begin
  // no-op.
end;
{$ENDREGION}
{$ENDREGION}

{$REGION 'TNavView (IViewTarget)'}
function TNavView.CanView(ACommand: TViewCommand): Boolean;
begin
  Result := ACommand in [vwExpandAll, vwCollapseAll];
end;

procedure TNavView.ExecuteView(ACommand: TViewCommand);
begin
  case ACommand of
    vwExpandAll:
      ExpandAll;
    vwCollapseAll:
      CollapseAll;
  end;
end;
{$ENDREGION}

var
  NavViewResStrings: array[0..3] of TResStringItem;

initialization
  NavViewResStrings[0].Res := @SNavViewLoadFromJsonRootNotObject; NavViewResStrings[0].Name := 'SNavViewLoadFromJsonRootNotObject';
  NavViewResStrings[1].Res := @SNavViewLayoutJsonReadFailedFormat; NavViewResStrings[1].Name := 'SNavViewLayoutJsonReadFailedFormat';
  NavViewResStrings[2].Res := @SNavViewExpandCaption; NavViewResStrings[2].Name := 'SNavViewExpandCaption';
  NavViewResStrings[3].Res := @SNavViewCollapseCaption; NavViewResStrings[3].Name := 'SNavViewCollapseCaption';
  RegisterLangStrings('Vcl.NavView', NavViewResStrings);

finalization
  UnregisterLangStrings(NavViewResStrings);

end.
