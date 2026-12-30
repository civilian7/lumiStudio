/// <summary>
///   D2D-based list box control. Used in drop-downs and the like.
/// </summary>
unit Vcl.ListBox;

interface

{$REGION 'uses'}
uses
  Vcl.EditTarget,
  System.UITypes,
  System.Math,
  System.SysUtils,
  System.Classes,
  System.Types,
  System.Generics.Collections,
  System.Generics.Defaults,
  System.Json,
  Winapi.Windows,
  Winapi.Messages,
  Vcl.WinControls,
  Vcl.WinForms,
  Vcl.Controls,
  Vcl.StdCtrls,           { TListBoxStyle }
  Vcl.Direct2D,
  Vcl.Canvas,          { TCanvasBase: canvas of IPrintable.PrintPage }
  Vcl.Glyphs,          { TCheckGlyphState: 3-state of the header select-all box }
  Vcl.Printers,           { IPrintable: printing contract }
  Vcl.ImgList,
  Vcl.ScrollControl,
  Vcl.ItemMessages,       { messages of a Win32 list (LB_GETCURSEL …) }
  Vcl.ItemSearch,
  Vcl.ItemsJson,
  Vcl.Svg,
  Vcl.Themes,
  Vcl.UIAProvider,
  Vcl.Color;
{$ENDREGION}

type
  { Delphi's Vcl.StdCtrls.TListBoxStyle, here too: a unit with a list has this unit and not always that one }
  TListBoxStyle = Vcl.StdCtrls.TListBoxStyle;

const
  lbStandard = Vcl.StdCtrls.lbStandard;
  lbOwnerDrawFixed = Vcl.StdCtrls.lbOwnerDrawFixed;
  lbOwnerDrawVariable = Vcl.StdCtrls.lbOwnerDrawVariable;
  lbVirtual = Vcl.StdCtrls.lbVirtual;
  lbVirtualOwnerDraw = Vcl.StdCtrls.lbVirtualOwnerDraw;

type
  /// <summary><c>OnData</c> of a Delphi virtual list: puts the text of line <c>Index</c> into <c>Data</c>.</summary>
  TLBGetDataEvent = procedure(Control: TWinControl; Index: Integer; var Data: string) of object;
  /// <summary><c>OnDataObject</c> of a Delphi virtual list: puts the line object for <c>Strings.Objects[Index]</c>.</summary>
  TLBGetDataObjectEvent = procedure(Control: TWinControl; Index: Integer; var DataObject: TObject) of object;
  /// <summary><c>OnDataFind</c> of a Delphi virtual list: number of the line starting with <c>FindString</c>. -1 if none.</summary>
  TLBFindDataEvent = function(Control: TWinControl; FindString: string): Integer of object;

  /// <summary>
  ///   Event used to draw items yourself. With <c>AHandled := True</c> default rendering is skipped.
  /// </summary>
  /// <param name="ASender">List control.</param>
  /// <param name="AD2D">Canvas.</param>
  /// <param name="AIndex">Item index.</param>
  /// <param name="ARect">Item rectangle (client coordinates).</param>
  /// <param name="ASelected">Selection state.</param>
  /// <param name="AHover">Hover state.</param>
  /// <param name="AHandled">Set True to skip default rendering.</param>
  TListDrawItemEvent = procedure(ASender: TObject; AD2D: TD2DCanvas; AIndex: Integer;
    const ARect: TRect; ASelected, AHover: Boolean; var AHandled: Boolean) of object;

  /// <summary>Event passing an item index.</summary>
  TListBoxItemEvent = procedure(ASender: TObject; AIndex: Integer) of object;

  /// <summary>Cancelable item event (delete confirmation etc.).</summary>
  TListBoxAllowEvent = procedure(ASender: TObject; AIndex: Integer; var AAllow: Boolean) of object;

  /// <summary>When a user button of the header is pressed (index into <see cref="TListBox.HeaderButtons"/>).</summary>
  TListHeaderButtonEvent = procedure(ASender: TObject; AButtonIndex: Integer) of object;

  /// <summary>How thin dividers are put between items.</summary>
  TListSeparatorMode = (
    /// <summary>Not put (default).</summary>
    lsmNone,
    /// <summary>Put after every item.</summary>
    lsmAlways,
    /// <summary>One line every <see cref="TListBox.SeparatorEvery"/> items.</summary>
    lsmEvery
  );

  /// <summary>Shape the check is drawn in when <see cref="TListBox.ShowCheckBoxes"/> is on.</summary>
  TListCheckStyle = (
    /// <summary>Check box at the left of the item (default).</summary>
    lcsCheckBox,
    /// <summary>On/off switch at the right of the item: for lists choosing "is it on", as in settings.</summary>
    lcsSwitch
  );

  TListItems = class;

  /// <summary>
  ///   One item of a list.
  /// </summary>
  /// <remarks>
  ///   Warning: it is a <c>TCollectionItem</c> — so that items can be created and edited in the form designer and
  ///   saved in the form file. A generic container (<c>TObjectList&lt;TListItem&gt;</c>) is not streamable and only
  ///   allows filling in code at run time.
  ///   <see cref="Vcl.ListView.TListColumns"/> in the same unit already has this structure.
  /// </remarks>
  TListItem = class(TCollectionItem)
  private
    FCaption: string;
    FChecked: Boolean;
    FColor: TColor;
    FData: TObject;
    FDescription: string;
    FEnabled: Boolean;
    FFontName: string;
    FHasValue: Boolean;
    FHeight: Integer;
    FHint: string;
    FIconName: string;
    FImageIndex: Integer;
    FIsGroupHeader: Boolean;
    FLocked: Boolean;
    FIsSeparator: Boolean;
    FTag: NativeInt;
    FValue: string;

    FOnSelect: TNotifyEvent;
    FSelected: Boolean;
    procedure SetChecked(AValue: Boolean);
    procedure SetColor(AValue: TColor);
    procedure SetDescription(const AValue: string);
    procedure SetEnabled(AValue: Boolean);
    procedure SetFontName(const AValue: string);
    function  IsEmptyValueGiven: Boolean;
    procedure SetHasValue(AValue: Boolean);
    procedure SetHeight(AValue: Integer);
    procedure SetIconName(const AValue: string);
    procedure SetImageIndex(AValue: Integer);
    procedure SetIsGroupHeader(AValue: Boolean);
    procedure SetIsSeparator(AValue: Boolean);
    procedure SetLocked(AValue: Boolean);
    procedure SetValue(const AValue: string);

    procedure SetCaption(const AValue: string);
    /// <summary>Adds (1) or subtracts (-1) this item's share of the owning collection's checked/checkable counts.</summary>
    procedure AdjustCounts(ADelta: Integer);
  protected
    function  GetDisplayName: string; override;
    procedure SetCollection(AValue: TCollection); override;
  public
    constructor Create(ACollection: TCollection); override;

    /// <summary>The value written to and compared with the field: the given <c>Value</c>, or <c>Caption</c> if none was given.</summary>
    function  StoredValue: string;

    /// <summary>Run-time extra data. Not saved in form files.</summary>
    /// <remarks>Warning: not owned — the one who put it in frees it. It is a <c>TObject</c> reference, so not streamable.</remarks>
    property Data: TObject read FData write FData;
    /// <summary>Takes all published values of another item. Does not take <c>Data</c> or selection.</summary>
    procedure Assign(ASource: TPersistent); override;

    /// <summary>
    ///   Whether this item is selected. When <see cref="TListBox.MultiSelect"/> is <c>True</c>, several items can be
    ///   selected together.
    /// </summary>
    /// <remarks>
    ///   Warning: in single selection <see cref="TListBox.SelectedIndex"/> is the truth — this flag is used only in
    ///   multi-selection. It is a different axis from check (<c>Checked</c>).
    /// </remarks>
    property Selected: Boolean read FSelected write FSelected;
  published
    /// <summary>Text shown on the item.</summary>
    property Caption: string read FCaption write SetCaption;
    /// <summary>
    ///   Check state. Shown on screen only when <see cref="TListBox.ShowCheckBoxes"/> is True.
    /// </summary>
    /// <remarks>
    ///   Warning: a different axis from selection (SelectedIndex) — selection is one item, checks are several.
    ///   Used in flows that pick several and move them at once (e.g. TDualListBox).
    /// </remarks>
    property Checked: Boolean read FChecked write SetChecked;
    /// <summary>
    ///   A description line added under the title. If empty (default), a one-line item.
    /// </summary>
    /// <remarks>
    ///   <para>With a description only that item gets taller — the list asks each item's height separately
    ///   (<c>ItemHeightAt</c>) and accumulates, so mixing is fine.</para>
    ///   <para>Warning: the description is drawn by the HTML renderer — tags such as <c>&lt;b&gt;</c>,
    ///   <c>&lt;span color=&gt;</c>, <c>&lt;kbd&gt;</c> can be used as is. Use <c>&lt;br&gt;</c> to break lines (a raw
    ///   newline becomes a space — as HTML rules say).</para>
    /// </remarks>
    property Description: string read FDescription write SetDescription;
    /// <summary>
    ///   Item identifying color. Not shown if clNone.
    /// </summary>
    property Color: TColor read FColor write SetColor;
    /// <summary>
    ///   Disabled state. If False, grayed + not selectable.
    /// </summary>
    property Enabled: Boolean read FEnabled write SetEnabled;
    /// <summary>Font name to draw this item's text. If empty (default), inherits the list control's font.</summary>
    property FontName: string read FFontName write SetFontName;
    /// <summary>
    ///   Height of this item only (logical px at 96 DPI). <c>0</c> (default) follows the list's value.
    /// </summary>
    /// <remarks>
    ///   <para>The list asks each item's height with <c>ItemHeightAt</c> and accumulates, both when drawing and when
    ///   finding items by coordinate, so items of different heights may be mixed in one list.</para>
    ///   <para>The default height at 0 depends on kind and content — a separator is a thin fixed height, a group header
    ///   is always <c>TListBox.ItemHeight</c>, with a <see cref="Description"/> it is taller by that many lines, and
    ///   otherwise <c>TListBox.ItemHeight</c>.</para>
    ///   <para>Warning: a given value wins over the kind — set on a separator or group header, it is drawn at
    ///   that height. Automatic growth for description lines is not applied either.</para>
    /// </remarks>
    property Height: Integer read FHeight write SetHeight;
    /// <summary>
    ///   Tooltip text shown on hover. Not shown if an empty string.
    /// </summary>
    property Hint: string read FHint write FHint;
    /// <summary>
    ///   SVG icon name (Vcl.Svg registry key). If ImageIndex is valid, it takes precedence.
    /// </summary>
    property IconName: string read FIconName write SetIconName;
    /// <summary>
    ///   Icon index in TListBox.Images. -1 (default) means unused and IconName is used.
    /// </summary>
    property ImageIndex: Integer read FImageIndex write SetImageIndex;
    /// <summary>
    ///   Whether it is a group header. If True, it is excluded from selection and hover and drawn in a
    ///   caption-only style (unlike a separator it has text).
    /// </summary>
    /// <remarks>
    ///   Warning: <see cref="IsSeparator"/> only draws a line. To put a title such as "최근 항목" in the middle of a
    ///   list use this.
    /// </remarks>
    property IsGroupHeader: Boolean read FIsGroupHeader write SetIsGroupHeader;
    /// <summary>
    ///   Whether it is a locked item. If True, it cannot be moved or reordered (selection and display stay).
    /// </summary>
    /// <remarks>
    ///   Used in <c>TDualListBox</c> to mark "this item cannot be passed to the other side", and to fix its place in
    ///   drag reordering.
    /// </remarks>
    property Locked: Boolean read FLocked write SetLocked;
    /// <summary>If True, draws a horizontal divider instead of the item. Cannot be selected.</summary>
    property IsSeparator: Boolean read FIsSeparator write SetIsSeparator;
    /// <summary>User data the caller uses freely. The component does not interpret it.</summary>
    property Tag: NativeInt read FTag write FTag;
    /// <summary>Stored value used by DB binding and so on. If not given, <c>Caption</c> is the stored value (<see cref="StoredValue"/>).</summary>
    property Value: string read FValue write SetValue;
    /// <summary>
    ///   Whether <see cref="Value"/> was given. Assigning anything to <c>Value</c> turns it on — an empty string counts.
    /// </summary>
    /// <remarks>
    ///   Separates items whose stored value is an empty string ("전체", "없음") from items given no stored value.
    ///   Turning it off also empties <c>Value</c>.
    ///   Saved in the form only when <c>Value</c> is empty — a non-empty value tells it by itself.
    /// </remarks>
    property HasValue: Boolean read FHasValue write SetHasValue stored IsEmptyValueGiven default False;
    /// <summary>
    ///   Raised when this item is selected. Can be attached in the designer.
    /// </summary>
    /// <remarks>
    ///   To hook a lambda in code use <c>MapEvent</c>, giving the list control as owner — an item is not a component
    ///   and cannot be an owner.
    /// </remarks>
    property OnSelect: TNotifyEvent read FOnSelect write FOnSelect;
  public
    /// <summary>Raises this item's selection callback (<see cref="OnSelect"/>).</summary>
    procedure DoSelect;
  end;

  /// <summary>
  ///   Event filling the content of one line in virtual mode (<see cref="TListBox.VirtualCount"/>).
  /// </summary>
  /// <param name="ASender">List control.</param>
  /// <param name="AIndex">Index of the line to fill.</param>
  /// <param name="AItem">A temporary item to fill. It is reused, so do not keep it.</param>
  TListBoxGetItemEvent = procedure(ASender: TObject; AIndex: Integer;
    AItem: TListItem) of object;

  /// <summary>List item collection. Items can be created and edited in the form designer.</summary>
  TListItems = class(TControlOwnedCollection)
  private
    { Number of checkable items (excluding separators and group headers) and number checked.
      Warning: Paint asks for the header 3-state and footer count every time — with 20k items four traversals ran on
      every paint. Only item setters (Checked, IsSeparator, IsGroupHeader) and SetCollection (create, free, Clear,
      move) change the values, so maintaining them there is correct even during BeginUpdate. }
    FCheckableCount: Integer;
    FCheckedCount: Integer;
    function  GetItem(AIndex: Integer): TListItem;
    procedure SetItem(AIndex: Integer; AValue: TListItem);
  protected
    { Warning: connects the <c>Changed</c> items call to an actual repaint.
      Without this override <c>TListItem.SetCaption</c> called <c>Changed(False)</c>, with a comment saying "the
      collection notifies the owning control to repaint", but nothing happened — the default
      <c>TCollection.Update</c> implementation is empty. }
    procedure Update(AItem: TCollectionItem); override;
  public
    constructor Create(AOwner: TPersistent);

    /// <summary>Copies another collection. Given a <c>TStrings</c>, each line becomes one item (objects into <c>Data</c>).</summary>
    procedure Assign(ASource: TPersistent); override;

    /// <summary>Adds one item.</summary>
    function  Add: TListItem; overload;
    /// <summary>Adds an item with a caption (and icon name).</summary>
    function  Add(const ACaption: string; const AIconName: string = ''): TListItem; overload;

    /// <summary>Accesses an item by index.</summary>
    property Items[AIndex: Integer]: TListItem read GetItem write SetItem; default;
  end;

  /// <summary>
  ///   D2D-based list box. Supports item selection, scrolling and keyboard navigation.
  ///   The scroll infrastructure (overlay scroll bar + PPI awareness) comes from the TScrollControl base.
  /// </summary>
  TCustomListBox = class;

  /// <summary>
  ///   A window that lets <see cref="TListBox.Items"/> be handled like <c>TStrings</c>.
  /// </summary>
  /// <remarks>
  ///   <para>Warning: not a copy — it reads and writes the collection directly. Changes from either side are
  ///   visible to the other.</para>
  ///   <para>Strings correspond to the item's <c>Caption</c>, <c>Objects[]</c> to the item's <c>Data</c>. platform-specific
  ///   item properties such as <c>Value</c> and <c>IconName</c> are not visible through this window, so new code is
  ///   better off using <see cref="TListBox.Items"/> directly.</para>
  ///   <para>Warning: the place for moving forms that used VCL <c>TListBox.Items</c> as they are.</para>
  /// </remarks>
  TListBoxStrings = class(TStrings)
  private
    FOwner: TCustomListBox;
  protected
    function  Get(AIndex: Integer): string; override;
    function  GetCount: Integer; override;
    function  GetObject(AIndex: Integer): TObject; override;
    procedure Put(AIndex: Integer; const AValue: string); override;
    procedure PutObject(AIndex: Integer; AValue: TObject); override;
    procedure SetUpdateState(AUpdating: Boolean); override;
  public
    constructor Create(AOwner: TCustomListBox);
    /// <summary>Removes all items. Extra information attached to items (icons, separator marks etc.) goes too.</summary>
    procedure Clear; override;
    /// <summary>Removes one item.</summary>
    /// <param name="AIndex">Index of the item to remove.</param>
    procedure Delete(AIndex: Integer); override;
    /// <summary>Adds an item. If the list's <c>Sorted</c> is on, it goes into its place in order.</summary>
    /// <returns>The index actually used.</returns>
    function  Add(const AValue: string): Integer; override;
    /// <summary>Inserts an item at the given place.</summary>
    /// <param name="AIndex">Place to insert. Items after it shift by one.</param>
    /// <param name="AValue">Item text.</param>
    procedure Insert(AIndex: Integer; const AValue: string); override;
  end;

  /// <summary>
  ///   Themed list box. Each item can have an icon, description line and divider, and check boxes and multi-selection
  ///   can be turned on.
  /// </summary>
  /// <remarks>
  ///   Items are handled through <see cref="Items"/> (<c>TStrings</c> contract), and extra information such as icons
  ///   and descriptions is attached with properties accessed by item index.
  ///   <para>Warning: when putting in many items, wrap with <c>Items.BeginUpdate</c>/<c>EndUpdate</c> — re-measuring
  ///   the layout per item becomes O(N²).</para>
  /// </remarks>
  { a row that is followed: it stays with its item when items are added, deleted, moved, exchanged or sorted }
  TFollowedRow = record
    Number: Integer;
    { compared by its address only; nil: a virtual list's row, a number and nothing more }
    Item: TListItem;
  end;

  TCustomListBox = class(TScrollControl, IAccessibleControl, IAccessibleSelectionState, IPrintable, IEditTarget, ILineSized,
    IItemMessageTarget, IListMessageTarget)
  private
    { separator logical height (at 96 DPI): thinner than normal items, to avoid taking a full 24px }
    const CSeparatorHLogical = 9;
    { icon/row height logical defaults (at 96 DPI): converted to physical pixels with CurrentPPI in Create }
    const CIconSizeLogical = 16;
    const CItemHeightLogical = 24;
    { Height taken by a description line (96 DPI logical). Added below the title line (CItemHeightLogical). }
    const CDescHeightLogical = 18;
    { logical left text margin (at 96 DPI) }
    const CTextPadLogical = 8;
    const CIconGapLogical = 6;
    { logical size of the in-row switch (CheckStyle = lcsSwitch) (at 96 DPI) }
    const CSwitchWLogical = 32;
    const CSwitchHLogical = 18;
    function  IsIconSizeStored: Boolean;
    function  IsItemHeightStored: Boolean;
    function  IsItemsStored: Boolean;
  private
    FAllowDragReorder: Boolean;
    FDragIndex: Integer;      // item being dragged (-1 = none)
    FDragStartY: Integer;
    FDropIndex: Integer;      // insertion mark position (-1 = none)
    FFooterCaption: string;
    FHeaderButtons: TStringList;
    FHeaderCaption: string;
    FScrollBarOverlay: Boolean;
    FShowFooter: Boolean;
    FHoverButton: Integer;    // hover of a header user button (-1 = none)
    FHoverHeader: Boolean;    // hover of the header select-all box
    FHoverIndex: Integer;
    FHoverSelects: Boolean;
    FHoverColor: TColor;      // hover background (clNone = Theme('accent') alpha 0.25)
    { Number of countable items in virtual mode (not separators or headers): see CheckableCount. }
    FVirtCheckable: Integer;
    FVirtCheckableValid: Boolean;
    { HasAnyIcon cache: discarded when items or image list change. }
    FHasIconCache: Boolean;
    FHasIconValid: Boolean;
    FIconSize: Integer;
    FShowHeader: Boolean;
    FIsDragging: Boolean;
    FSelectionColor: TColor;  // selection background (clNone = Theme('accent') alpha 0.5)
    FImagesLink: TImageListLink;
    FItemHeight: Integer;
    FColumns: Integer;       // number of visible columns (0 = one column, scrolls vertically)
    FScrollWidth: Integer;   // item width (physical px, 0 = list width)
    FTextPadding: Integer;   // 96 DPI logical px
    { Accumulated top heights of items (content coordinates). [I] = top of item I, [Count] = total height.
      Warning: normal mode only — virtual mode does not use it because OnGetItem can change heights silently. }
    FItemTops: TArray<Integer>;
    FItemTopsHeight: Integer;   // FItemHeight when this cache was built
    FItemTopsPPI: Integer;      // CurrentPPI when this cache was built
    FItemTopsValid: Boolean;
    { Content size not yet told to the scroll side: reported when the accumulated heights are next built (EnsureItemTops) }
    FContentSizeStale: Boolean;
    FPrintRowsPerPage: Integer;   // Values measured by PreparePrint: PrintPage uses them as they are
    FShowCheckBoxes: Boolean;
    FShowCheckMarks: Boolean;
    FCheckStyle: TListCheckStyle;
    FOnCheckClick: TListBoxItemEvent;
    { the first two only store values (see the declaration comments) }
    FExtendedSelect: Boolean;
    FIntegralHeight: Boolean;
    FOnMeasureItem: TMeasureItemEvent;
    FTabWidth: Integer;
    FOnDrawItem: TDrawItemEvent;
    FOnData: TLBGetDataEvent;
    FOnDataFind: TLBFindDataEvent;
    FOnDataObject: TLBGetDataObjectEvent;
    FStyle: TListBoxStyle;
    FMeasuring: Boolean;     // OnMeasureItem is running
    FSeparatorColor: TColor;
    FSeparatorEvery: Integer;
    FSeparatorMode: TListSeparatorMode;
    FItems: TListItems;
    FStrings: TListBoxStrings;
    FMultiSelect: Boolean;
    FSorted: Boolean;
    { Virtual mode: only a count without item objects, and contents are filled by event at each draw.
      Warning: selection and checks must remain regardless of drawing, so the control keeps them in arrays. }
    FVirtualCount: Integer;
    FVirtSelected: TArray<Boolean>;
    FVirtChecked: TArray<Boolean>;
    FScratchItem: TListItem;   // reused object the event fills in virtual mode
    FOnGetItem: TListBoxGetItemEvent;
    { Selected row (in multi-selection, the row with the keyboard). Adjusted to where the item is now when read — there
      are several paths that move items, such as sorting and swapping, so fixing the number per path would point to
      someone else's item on a missed path. }
    FCurrent: TFollowedRow;
    FAnchor: TFollowedRow;     // start row of the Shift range in multi-selection (-1 if none yet)
    FTypeAhead: string;         // prefix being typed to search
    FTypeAheadTick: Cardinal;   // time the last character was typed (ms)
    FOnDblClickItem: TListBoxItemEvent;
    FConfirmDelete: Boolean;
    FConfirmDeleteText: string;
    FShowDeleteButton: Boolean;

    FOnCancel: TNotifyEvent;
    FOnHeaderButton: TListHeaderButtonEvent;
    FOnDeleting: TListBoxAllowEvent;
    FOnItemMoved: TListBoxItemEvent;
    FOnPaintItem: TListDrawItemEvent;
    FOnDrawItemText: TListDrawItemEvent;
    FOnSelect: TListBoxItemEvent;
    { the app gives the line contents: VirtualCount, or Style is a virtual list }
    function  VirtualMode: Boolean;
    { virtual lines have only text (no OnGetItem): no need to ask height, icon or separator per line }
    function  OnlyTexts: Boolean;
    function  OwnerDrawStyle: Boolean;
    function  DataFind(const AText: string): Integer;
    function  ItemObject(AIndex: Integer): TObject;
    { is it an item to draw as the currently selected line }
    function  ShownSelected(AIndex: Integer; AItem: TListItem): Boolean;
    procedure PaintCheck(AIndex: Integer; AItem: TListItem; ATop, AShift: Integer; ATextColor: TColor);
    procedure PaintOwnerItem(AIndex: Integer; const ARect: TRect; AState: TOwnerDrawState; ABack, AFore: TColor);
    procedure SetCount(AValue: Integer);
    procedure SetOnDrawItem(const AValue: TDrawItemEvent);
    procedure SetOnMeasureItem(const AValue: TMeasureItemEvent);
    procedure SetTabWidth(AValue: Integer);
    { draws text split by tabs (#9) aligned to TabWidth cells }
    procedure DrawTabbedText(const ARect: TRect; const AText: string; AColor: TColor; AAlpha: Single; AInset: Integer);
    procedure SetIconSize(AValue: Integer);
    procedure SetItemHeight(AValue: Integer);
    procedure SetTextPadding(AValue: Integer);
    procedure SetHeaderCaption(const AValue: string);
    procedure SetFooterCaption(const AValue: string);
    procedure SetShowDeleteButton(AValue: Boolean);
    { ILineSized }
    function  HeightForLines(ACount: Integer): Integer;
    function  UsualLines: Integer;

    procedure CMMouseLeave(var AMsg: TMessage); message CM_MOUSELEAVE;
    /// <summary>Delete (x) button rectangle of the given item. Empty rectangle if off.</summary>
    function  DeleteButtonRect(AIndex: Integer): TRect;
    function  GetContentHeight: Integer;
    function  GetImages: TImageList;
    function  GetTextLeft: Integer;
    function  HasAnyIcon: Boolean;
    procedure ImagesLinkChanged(ASender: TObject);
    /// <summary>Height the header actually takes (physical px). 0 if off.</summary>
    function  EffectiveHeaderHeight: Integer;
    /// <summary>Height the footer actually takes (physical px). 0 if off.</summary>
    function  EffectiveFooterHeight: Integer;
    /// <summary>Bottom boundary of the item area (client Y): up to above the footer.</summary>
    function  ContentBottom: Integer;
    /// <summary>Number of checkable items (excluding separators and group headers).</summary>
    function  CheckableCount: Integer;
    /// <summary>Count text drawn at the right of the footer (differs by presence of check boxes).</summary>
    function  FooterCountText: string;
    procedure SetSelectedIndex(AValue: Integer);
    procedure SetShowFooter(const AValue: Boolean);
    procedure SetScrollBarOverlay(const AValue: Boolean);
    /// <summary>
    ///   Origin of the item area (client Y): header height minus scroll.
    /// </summary>
    /// <remarks>
    ///   Warning: every place converting between index and screen coordinates uses this one function — if
    ///   drawing, hit testing and UIA bounds each added their own offset, one would be off when the header is on.
    /// </remarks>
    function  ContentTop: Integer;
    /// <summary>Rectangle of the header's AIndex-th user button. Empty rectangle if none.</summary>
    function  HeaderButtonRect(AIndex: Integer): TRect;
    /// <summary>Index of the header button at the coordinate. -1 if none.</summary>
    function  HeaderButtonAt(AX, AY: Integer): Integer;
    /// <summary>3-state (all/some/none) of the header select-all box.</summary>
    function  HeaderCheckState: TCheckGlyphState;
    procedure SetHeaderButtons(AValue: TStringList);
    procedure SetShowHeader(const AValue: Boolean);
    /// <summary>Header click: checks all if any is unchecked, unchecks all if all are.</summary>
    procedure ToggleAllFromHeader;
    procedure SetHoverColor(AValue: TColor);
    procedure SetSeparatorColor(const AValue: TColor);
    procedure SetCheckStyle(const AValue: TListCheckStyle);
    procedure SetShowCheckBoxes(const AValue: Boolean);
    procedure SetShowCheckMarks(const AValue: Boolean);
    /// <summary>Switch rectangle of item AIndex in switch style (client coordinates). Empty rectangle otherwise.</summary>
    function  SwitchRect(AIndex: Integer): TRect;
    /// <summary>Width the switch takes at the right (including gap). 0 if not switch style.</summary>
    function  SwitchReserveWidth: Integer;
    procedure SetSeparatorEvery(const AValue: Integer);
    procedure SetSeparatorMode(const AValue: TListSeparatorMode);
    procedure PlaceSorted(AItem: TListItem);
    procedure SetSorted(AValue: Boolean);
    procedure SortItems;
    procedure SetItems(AValue: TListItems);
    procedure SetImages(AValue: TImageList);
    procedure SetSelectionColor(AValue: TColor);
    /// <summary>
    ///   Height of item i. CSeparatorH (physical px) for separators, FItemHeight otherwise.
    /// </summary>
    function  ItemHeightAt(AIndex: Integer): Integer;
    /// <summary>Width the check box takes (0 = not shown). Single source of coordinate calculation.</summary>
    function  CheckBoxWidth: Integer;
    /// <summary>Whether to draw a divider below item AIndex (SeparatorMode rule).</summary>
    function  NeedsSeparatorAfter(AIndex: Integer): Boolean;
    /// <summary>Number of lines the description takes (count of <c>&lt;br&gt;</c> + 1). 0 for an empty string.</summary>
    function  DescLineCount(const ADesc: string): Integer;
    /// <summary>Makes the accumulated height cache usable. False in virtual mode: the caller goes through the accumulating loop.</summary>
    function  EnsureItemTops: Boolean;
    procedure PushContentSize;
    /// <summary>Item at content Y (binary search of the cache). -1 outside items.</summary>
    function  GetTopIndex: Integer;
    procedure SetTopIndex(AValue: Integer);
    function  ItemIndexAtContentY(AContentY: Integer): Integer;
    procedure ReplaceItems(const AItems: TJsonListItems);
    /// <summary>Reports the content size to the scroll controller: the cache is not invalidated.</summary>
    /// <remarks>
    ///   Warning: frequently running places such as <c>MouseMove</c> and <c>Paint</c> use this. The notice that layout
    ///   changed is <see cref="UpdateContentSize"/> (discards the cache and re-measures).
    /// </remarks>
    procedure SyncContentSize;
    procedure UpdateContentSize;
    { IItemMessageTarget, IListMessageTarget: the messages of Win32's list box (Vcl.ItemMessages) }
    function  MessageItemCount: Integer;
    function  MessageItemText(AIndex: Integer): string;
    function  MessageItemsOwned: Boolean;
    function  AddMessageItem(const AText: string): Integer;
    procedure InsertMessageItem(AIndex: Integer; const AText: string);
    procedure DeleteMessageItem(AIndex: Integer);
    procedure ClearMessageItems;
    function  GetMessageItemData(AIndex: Integer): NativeInt;
    procedure SetMessageItemData(AIndex: Integer; AValue: NativeInt);
    function  GetMessageItemIndex: Integer;
    procedure SetMessageItemIndex(AValue: Integer);
    function  SelectsMany: Boolean;
    function  IsItemChosen(AIndex: Integer): Boolean;
    procedure ChooseItem(AIndex: Integer; AValue: Boolean);
    procedure ChooseAll(AValue: Boolean);
    function  GetSelectionAnchor: Integer;
    procedure SetSelectionAnchor(AValue: Integer);
    function  IsItemShown(AIndex: Integer): Boolean;
    function  NearestItem(AX, AY: Integer; out AInside: Boolean): Integer;
    function  GetLineHeight(AIndex: Integer): Integer;
    procedure SetLineHeight(AValue: Integer);
    function  GetScrollWidth: Integer;
    procedure SetScrollWidth(AValue: Integer);
    procedure SetColumns(AValue: Integer);
    /// <summary>Whether items are placed in several columns. A list whose item heights differ (<c>lbOwnerDrawVariable</c>) is one column.</summary>
    function  InColumns: Boolean;
    /// <summary>Size of the place columns go: excluding header, footer and horizontal bar.</summary>
    function  ColumnArea: TPoint;
    /// <summary>Number of items in one column.</summary>
    function  ColumnRows: Integer;
    function  ColumnWidth: Integer;
    /// <summary>Width of all columns.</summary>
    function  ColumnsExtent: Integer;
    /// <summary>End of what attaches at the right end of an item (delete button, switch).</summary>
    function  RowRight(AIndex: Integer): Integer;
    function  SetVirtualItemCount(AValue: Integer): Boolean;
    { insert and delete items at that place: the selected item stays that item even if numbers shift, and if deleted there is no selection }
    procedure InsertItemAt(AIndex: Integer; const ACaption: string);
    procedure RemoveItemAt(AIndex: Integer);
    /// <summary>Width of the content to scroll horizontally. 0 means no horizontal scrolling.</summary>
    function  ContentExtent: Integer;
    /// <summary>Distance the item content is shifted left (horizontal scroll).</summary>
    function  ContentShift: Integer;
    procedure WMGetDlgCode(var AMsg: TWMGetDlgCode); message WM_GETDLGCODE;
    procedure CMWantSpecialKey(var AMsg: TWMKey); message CM_WANTSPECIALKEY;
  protected
    { ---- names of Delphi TListBox: migrated code republishes them with <c>property X;</c>.
      BorderStyle is that of TBorderedControl (Border.Visible) ---- }
    /// <summary>
    ///   Only stores the value (default True): multi-selection (<c>MultiSelect</c>) always selects ranges and single
    ///   items with Shift and Ctrl. False (toggle on every press) is not supported.
    /// </summary>
    property ExtendedSelect: Boolean read FExtendedSelect write FExtendedSelect default True;
    /// <summary>Only stores the value: the list height is not fitted to a multiple of the line height.</summary>
    property IntegralHeight: Boolean read FIntegralHeight write FIntegralHeight default False;
    procedure SetStyle(AValue: TListBoxStyle); virtual;
    /// <summary>
    ///   Draws one item of <c>lbOwnerDrawFixed</c>, <c>lbOwnerDrawVariable</c> or <c>lbVirtualOwnerDraw</c> on
    ///   <c>Canvas</c> (GDI). By default raises <see cref="OnDrawItem"/>, and with no handler paints the background and
    ///   writes the text.
    /// </summary>
    /// <param name="ARect">
    ///   Place to draw (control coordinates, 96 DPI logical px). The canvas multiplies the screen scale. With a check
    ///   box, its place is excluded and the list draws the box.
    /// </param>
    /// <param name="AState">
    ///   The selected line is <c>odSelected</c>, the line with the keyboard <c>odFocused</c> when the list has focus.
    ///   <c>odDisabled</c> if unusable.
    /// </param>
    /// <remarks>
    ///   Before calling, the canvas font and brush are set to the list's, or to <c>clHighlight</c> and
    ///   <c>clHighlightText</c> if <c>odSelected</c>. If <c>odFocused</c>, the focus dotted line is overlaid after
    ///   drawing.
    /// </remarks>
    procedure DrawItem(AIndex: Integer; ARect: TRect; AState: TOwnerDrawState); virtual;
    /// <summary>Asks the height of one item in <c>lbOwnerDrawVariable</c>. By default raises <see cref="OnMeasureItem"/>.</summary>
    procedure MeasureItem(AIndex: Integer; var AHeight: Integer); virtual;
    /// <summary>
    ///   Called just before <c>OnCheckClick</c> when the user changed a check: Delphi's <c>TCheckListBox.ClickCheck</c>.
    ///   Migrated code overrides it.
    /// </summary>
    procedure ClickCheck; virtual;
    function  DrawsLiteralText: Boolean; override;
    procedure CancelPointerTracking; override;
    function CanDragFrom(X, Y: Integer): Boolean; override;
    { Warning: fields must come before methods (E2169): the selection accessors are placed here. }
    function  GetSelected(AIndex: Integer): Boolean;
    procedure SetVirtualCount(AValue: Integer);
    procedure SetMultiSelect(AValue: Boolean);
    function  RowNow(var ARow: TFollowedRow): Integer;
    procedure Follow(var ARow: TFollowedRow; ANumber: Integer);
    { AItem leaves the list }
    procedure ItemLeaves(AItem: TListItem);
    function  GetCurrentRow: Integer;
    procedure SetCurrentRow(AValue: Integer);
    function  GetAnchorRow: Integer;
    procedure SetAnchorRow(AValue: Integer);
    { moves only the value: scrolling it into view is the SelectedIndex setter }
    property CurrentRow: Integer read GetCurrentRow write SetCurrentRow;
    property AnchorRow: Integer read GetAnchorRow write SetAnchorRow;
    procedure SetSelected(AIndex: Integer; AValue: Boolean);

    { Event dispatcher: calls the method pointer version first, then the anonymous one (Vcl.ControlEvents
  convention). }
    procedure DoCancel; virtual;
    procedure DoDblClickItem(AIndex: Integer); virtual;
    procedure DoSelect(AIndex: Integer); virtual;
    /// <summary>Called after <see cref="LoadFromJson"/> changed the list and selection. No-op by default.</summary>
    procedure ItemsReloaded; virtual;

    // IAccessibleControl: exposes a UIA list (Selection FragmentRoot + item fragments).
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
    { IAccessibleSelectionState: selected items are reported even when scrolled out. }
    function  UIASelectedElements: TUIAElements;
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
    /// <summary>Client coordinate rectangle of the given item (by accumulated height). Empty rectangle if out of range.</summary>
    function  ItemClientRect(AIndex: Integer): TRect;
    /// <summary>Common path of selection/activation: if index valid, not a separator and enabled, selects and fires the callback.</summary>
    procedure SelectItemByUIA(AIndex: Integer);
    /// <summary>
    ///   Common finishing when keyboard movement changes the selection: scrolls into view, repaints and fires
    ///   <c>OnSelect</c>.
    /// </summary>
    /// <remarks>
    ///   Warning: gathers into one place what the four arrow keys did separately, changing only the index without
    ///   notifying. If the selection changes silently, those that enable/disable buttons from it (e.g. a dual list)
    ///   never update.
    /// </remarks>
    procedure SelectByKey(AIndex: Integer);
    { multi-selection: normal = only that row, Ctrl = toggle only that row, Shift = from the anchor row to that row (Windows extended selection) }
    procedure PickMulti(AIndex: Integer; AShift: TShiftState);
    { selection when moving by keyboard: in multi-selection, with only Ctrl the selection stays and only the cursor moves }
    procedure PickByKey(AIndex: Integer; AShift: TShiftState);
    function  IsPickable(AIndex: Integer): Boolean;

    /// <summary>
    ///   Scroll viewport: from below the header to above the footer. The base draws the scroll bar in this rectangle
    ///   and measures the page height here too.
    /// </summary>
    /// <remarks>
    ///   Warning: keeping the scroll bar from invading the two bands and making page movement use the actually visible
    ///   height come from the same one value — kept separately, only one side goes off.
    /// </remarks>
    function  ScrollViewportRect: TRect; override;
    /// <summary>Area to draw the scroll bar in: even if the viewport narrows, the bar stays at the control edge.</summary>
    function  ScrollBarBoundsRect: TRect; override;

    /// <summary>Arrow keys move the selection: they are not used for the ancestor's viewport scrolling.</summary>
    /// <remarks>
    ///   Warning: without overriding this, the up/down handling of <see cref="KeyDown"/> <u>never runs</u> —
    ///    items could not be moved with the arrows.
    ///    <c>KeyDown</c> calls <c>inherited</c> first, and <c>TScrollControl</c> handles arrow keys as scrolling and
    ///    swallows them with <c>Key := 0</c>.
    ///   <para><see cref="TListView"/> and <c>TCustomTreeView</c> override the same branch.</para>
    /// </remarks>
    function  ArrowKeysMoveSelection: Boolean; override;

    procedure ChangeScale(M, D: Integer; isDpiChange: Boolean); override;
    procedure Loaded; override;
    procedure KeyDown(var AKey: Word; AShift: TShiftState); override;
    procedure KeyPress(var AKey: Char); override;
    procedure DblClick; override;
    function  KeepsFontOffsets: Boolean; override;
    function  PaintsChosenColor: Boolean; override;
    function  IsDefaultColor(AValue: TColor): Boolean; override;
    procedure DoPaintD2D(ACanvas: TD2DCanvas); override;
    procedure MouseDown(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer); override;
    function  DoMouseWheel(AShift: TShiftState; AWheelDelta: Integer; AMousePos: TPoint): Boolean; override;
    procedure MouseMove(AShift: TShiftState; AX, AY: Integer); override;
    procedure MouseUp(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer); override;
    procedure Notification(AComponent: TComponent; AOperation: TOperation); override;

    /// <summary>
    ///   Called after all items are drawn and before the scroll bar: draw here what overlaps the list
    ///   (floating buttons, empty list notice, watermark and so on).
    /// </summary>
    /// <remarks>
    ///   Warning: do not override <c>Paint</c> and draw after <c>inherited</c> — the base has already sent a frame with
    ///    <c>EndDraw</c>, so the screen goes out twice and the overlay flickers on every repaint. Here is
    ///    within the same pass.
    ///   Warning: called even when <c>Border.Visible</c> is off.
    /// </remarks>
    procedure DrawOverlay; virtual;
    procedure Resize; override;
    { the messages no one took: a derived class's message method (LB_ADDSTRING ...) comes before the list's answer,
      its inherited leads here }
    procedure DefaultHandler(var AMessage); override;
  public
    /// <summary>Default height of one line (96 DPI logical px).</summary>
    const DefaultItemHeight = CItemHeightLogical;
    /// <summary>Left and right padding of item content (96 DPI logical px, default 8).</summary>
    property TextPadding: Integer read FTextPadding write SetTextPadding default CTextPadLogical;
    /// <summary>Selectable values: captions of all items except separators.</summary>
    /// <remarks>
    ///   Warning: unlike <c>UIAElements</c> it also gives items off screen. That one customarily holds only
    ///   those overlapping the viewport for performance, so using it directly in a tool schema would make the
    ///   choices differ with the scroll position.
    ///   Warning: the ancestor (<c>TBase</c>) is public, so it is public here too — lowering visibility in a descendant
    ///   does not actually hide it and only confuses readers (H2269). The sibling <c>TComboBox</c> is the same.
    /// </remarks>
    function  AgentOptions: TArray<string>; override;
    /// <summary>
    ///   Selection state of one item. If <see cref="MultiSelect"/> is <c>False</c>, means the same as
    ///   <see cref="SelectedIndex"/>.
    /// </summary>
    /// <param name="AIndex">Item index.</param>
    /// <remarks>
    ///   Counterpart of VCL <c>TListBox.Selected[i]</c>.
    ///   Warning: an index property cannot be <c>published</c> (E2188), so it is here.
    /// </remarks>
    property Selected[AIndex: Integer]: Boolean read GetSelected write SetSelected;
    /// <summary>
    ///   Number of items actually shown: <see cref="VirtualCount"/> in virtual mode, otherwise <c>Items.Count</c>.
    /// </summary>
    function  ItemCount: Integer;
    /// <summary>
    ///   Item at that place. In virtual mode, fills and returns the same temporary object each time.
    /// </summary>
    /// <param name="AIndex">Item index.</param>
    /// <returns>Item. Out of range gives an empty temporary object (not nil).</returns>
    /// <remarks>
    ///   Warning: do not keep this reference in virtual mode — the next call overwrites the content.
    ///   Writing values does not keep them in the list (only selection and checks are kept separately, with
    ///   <see cref="SetItemSelected"/> and <see cref="SetItemChecked"/>).
    /// </remarks>
    function  ItemAt(AIndex: Integer): TListItem;
    /// <summary>
    ///   Index of the item at client Y coordinate (counterpart of VCL <c>TListBox.ItemAtPos</c>).
    /// </summary>
    /// <param name="AY">Client Y coordinate.</param>
    /// <returns>Item index. <c>-1</c> if over the header or outside the items.</returns>
    /// <remarks>
    ///   Reflects both header height and scroll offset, so pass the value received by <c>MouseMove</c>/<c>MouseDown</c>
    ///   as is.
    ///   <para>Warning: opened to find the "drop position" in drag and drop — use this instead of drilling in
    ///   with a descendant class hack (<c>class(TListBox)</c>). Convert screen coordinates with <c>ScreenToClient</c>
    ///   first.</para>
    ///   <para>Warning: X is not looked at. With several columns (<see cref="Columns"/>) it is the item of the leftmost
    ///   visible column — use <see cref="ItemAtPoint"/>.</para>
    /// </remarks>
    function  ItemAtY(AY: Integer): Integer;
    /// <summary>Item at that point (client coordinates). With several columns (<see cref="Columns"/>) X is looked at too. -1 if none.</summary>
    function  ItemAtPoint(AX, AY: Integer): Integer;
    /// <summary>
    ///   Item at that point (Delphi). The empty space below items gives -1 if <paramref name="AExisting"/> is True, or
    ///   the item count if False — usable directly as the drop position (<c>Items.Insert</c>). Always -1 outside the
    ///   list.
    /// </summary>
    function  ItemAtPos(const APos: TPoint; AExisting: Boolean): Integer;
    /// <summary>Item starting with <c>AText</c>. Case-insensitive, searches one round starting after <c>AStart</c>. -1 if none (LB_FINDSTRING).</summary>
    function  FindItem(const AText: string; AStart: Integer = -1): Integer;
    /// <summary>Item whose text equals <c>AText</c>. Case-insensitive, searches one round starting after <c>AStart</c>. -1 if none (LB_FINDSTRINGEXACT).</summary>
    function  FindExact(const AText: string; AStart: Integer = -1): Integer;
    /// <summary>Finds and selects the item starting with <c>AText</c>. If none, leaves the selection and returns False (LB_SELECTSTRING).</summary>
    function  SelectString(const AText: string): Boolean;
    /// <summary>Place of an item relative to the control. An invisible item is at a place outside the visible area (LB_GETITEMRECT).</summary>
    function  ItemRect(AIndex: Integer): TRect;
    /// <summary>Selects or deselects from <c>AFrom</c> to <c>ATo</c>. Only when <see cref="MultiSelect"/> (LB_SELITEMRANGE).</summary>
    procedure SelectRange(AFrom, ATo: Integer; AValue: Boolean = True);
    /// <summary>Numbers of the selected items (LB_GETSELITEMS).</summary>
    function  SelectedIndices: TArray<Integer>;
    /// <summary>The item visible at the top. Assigning scrolls so that item comes to the top (LB_GETTOPINDEX, LB_SETTOPINDEX).</summary>
    property TopIndex: Integer read GetTopIndex write SetTopIndex;

    { IPrintable: prints the visible items one line at a time. }
    /// <summary>
    ///   Computes the print layout for the given page and returns the total page count (<c>IPrintable</c>).
    /// </summary>
    /// <param name="APage">Page information.</param>
    /// <returns>Total pages. 0 if there are no items.</returns>
    /// <remarks>Warning: works in virtual mode too — asks and draws one by one with <see cref="ItemAt"/>.</remarks>
    function  PreparePrint(const APage: TPrintPageInfo): Integer;
    /// <summary>Draws one page onto the canvas with the calculated layout (<c>IPrintable</c>).</summary>
    /// <param name="ACanvas">Canvas to draw on.</param>
    /// <param name="APage">Page information to draw.</param>
    procedure PrintPage(ACanvas: TCanvasBase; const APage: TPrintPageInfo);
    /// <summary>Sets the selection state: safe in virtual mode too.</summary>
    procedure SetItemSelected(AIndex: Integer; AValue: Boolean);
    /// <summary>Sets the check state: safe in virtual mode too.</summary>
    procedure SetItemChecked(AIndex: Integer; AValue: Boolean);
    /// <summary>
    ///   Whether items can be deleted or moved. The delete button, drag reordering and
    ///   <see cref="DeleteSelected"/> all look at this one.
    /// </summary>
    /// <remarks>
    ///   Warning: virtual mode (<see cref="VirtualCount"/> &gt; 0 or <see cref="Style"/> a virtual list) has no items
    ///   owned by the control, so there is nothing to delete or move. Without the check the delete button was
    ///   drawn anyway and dragging started — on pressing or dropping, indexing <c>FItems</c> (which is empty in
    ///   virtual mode) blew up with an exception.
    ///   <para>No place is given to what cannot be done (the same rule as the grid's <c>CanGroup</c>).</para>
    /// </remarks>
    /// <returns>True if internal items are owned.</returns>
    function  CanModifyItems: Boolean;
    /// <summary>
    ///   The row the mouse passes over becomes the selected row at once (default <c>False</c>): the Windows behavior of
    ///   a dropped combo list. <c>OnSelect</c> is not raised.
    /// </summary>
    property HoverSelects: Boolean read FHoverSelects write FHoverSelects;
    /// <summary>Another name for <see cref="SelectedIndex"/>: the name Delphi and combo boxes call it.</summary>
    /// <remarks>
    ///   Only <c>SelectedIndex</c> is saved in the form (so this is not published). In multi-selection it is the row
    ///   with the keyboard — which may not be a selected row (LB_GETCURSEL is the same). See selected rows with
    ///   <see cref="Selected"/>.
    /// </remarks>
    property ItemIndex: Integer read GetCurrentRow write SetSelectedIndex;
    /// <summary>
    ///   Selects all items. Does nothing if <see cref="MultiSelect"/> is off.
    /// </summary>
    /// <remarks>Warning: separator items are not selected along — they cannot be selected.</remarks>
    procedure SelectAll;
    /// <summary>Clears all selection. The focus item (<see cref="SelectedIndex"/>) is left as is.</summary>
    procedure ClearSelection;

    /// <summary>
    ///   A window that handles items like <c>TStrings</c> (counterpart of VCL <c>TListBox.Items</c>).
    /// </summary>
    /// <remarks>
    ///   Warning: the same data as <see cref="Items"/> — not a copy.
    ///   New code should use <c>Items</c> directly (<c>Value</c>, <c>IconName</c> etc. are not visible through this
    ///   window).
    /// </remarks>
    function  Strings: TStrings;

    /// <summary>Item count (counterpart of VCL <c>TListBox.Count</c>).</summary>
    /// <remarks>
    ///   Assignment works only in a virtual list (<see cref="Style"/> is <c>lbVirtual</c> or <c>lbVirtualOwnerDraw</c>,
    ///   or <see cref="OnGetItem"/> is set). <c>EInvalidOperation</c> in other lists. Assigning the same number asks
    ///   for the content again.
    /// </remarks>
    property Count: Integer read ItemCount write SetCount;

    /// <summary>Number of selected items (counterpart of VCL <c>SelCount</c>). 0 or 1 in single selection.</summary>
    function  SelectedCount: Integer;

    /// <summary>Deletes all selected items (counterpart of VCL <c>DeleteSelected</c>).</summary>
    /// <returns>Number of items deleted.</returns>
    /// <remarks>Warning: deletes from the back — deleting from the front would shift the indexes of the rest.</remarks>
    function  DeleteSelected: Integer;
    /// <summary>
    ///   Deletes the selected items and selects the next one at that place. The previous one if there is no next. For
    ///   lists deleted by pressing a "delete" button repeatedly.
    /// </summary>
    /// <returns>Number deleted. If nothing was selected, 0 and nothing changes.</returns>
    /// <remarks>
    ///   Unselectable rows (separators, headers, disabled items) are skipped. If several were selected, all are deleted
    ///   and the item following the first place is selected.
    ///   <c>OnSelect</c> is not raised, as when changing <see cref="SelectedIndex"/>.
    /// </remarks>
    function  DeleteAndSelectNext: Integer;
    // IEditTarget: only select all and delete selection (items are not text).
    /// <summary>True if it can be cut.</summary>
    function  CanCut: Boolean;
    /// <summary>True if it can copy.</summary>
    function  CanCopy: Boolean;
    /// <summary>True if it can paste.</summary>
    function  CanPaste: Boolean;
    /// <summary>True if it can delete.</summary>
    function  CanDelete: Boolean;
    /// <summary>True if it can select all.</summary>
    function  CanSelectAll: Boolean;
    /// <summary>Cuts.</summary>
    procedure EditCut;
    /// <summary>Copies.</summary>
    procedure EditCopy;
    /// <summary>Pastes.</summary>
    procedure EditPaste;
    /// <summary>Deletes.</summary>
    procedure EditDelete;
    /// <summary>Selects all.</summary>
    procedure EditSelectAll;

    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;

    /// <summary>
    ///   Adds an item.
    /// </summary>
    function Add(const ACaption: string; const AIconName: string = ''): TListItem;
    /// <summary>
    ///   Adds a separator.
    /// </summary>
    function AddSeparator: TListItem;
    /// <summary>
    ///   Adds a non-selectable group header. Used to divide a list into sections.
    /// </summary>
    /// <param name="ACaption">Header text.</param>
    /// <returns>The added item.</returns>
    function AddGroupHeader(const ACaption: string): TListItem;
    /// <summary>
    ///   Adjusts the height automatically to the item count.
    /// </summary>
    procedure AutoSize;
    /// <summary>
    ///   Removes all items.
    /// </summary>
    procedure Clear;
    /// <summary>
    ///   Scrolls so that the item at the given index is visible. If the item is above the viewport, adjusts so it comes
    ///   to the top; if below, to the bottom. Does not scroll if already visible.
    /// </summary>
    /// <param name="AIndex">Index of the item to show. Does nothing if out of range.</param>
    procedure EnsureItemVisible(AIndex: Integer);
    /// <summary>Tells that item content changed in virtual mode: re-measures heights and repaints.</summary>
    /// <remarks>Warning: if the row count is unchanged, the control cannot know that heights (description lines, dividers) differ. If only text changed, <c>Invalidate</c> is enough.</remarks>
    procedure VirtualItemsChanged;
    /// <summary>Finds an item by stored value. An identical one comes first, then one differing in trailing blanks, then one differing only in case. -1 if none.</summary>
    /// <remarks>Items not given <c>Value</c> are compared by text (<c>TListItem.StoredValue</c>). Separators and headers are skipped.</remarks>
    function IndexOfValue(const AValue: string): Integer;
    /// <summary>The item to show as selected when the field is NULL: the item given an empty string as stored value ("없음"). -1 if none.</summary>
    /// <remarks>Items not given a stored value (<c>HasValue = False</c>) do not qualify even if the text is empty.</remarks>
    function IndexOfNullValue: Integer;
    /// <summary>Header area (client coordinates). Empty rectangle if <c>ShowHeader</c> is False.</summary>
    function HeaderRect: TRect;
    /// <summary>Number of checked items. Counted regardless of <c>ShowCheckBoxes</c>.</summary>
    function CheckedCount: Integer;
    /// <summary>Clears all item checks.</summary>
    procedure ClearChecks;
    /// <summary>
    ///   Checks or unchecks all items except separators and group headers
    ///   (<c>OnCheckClick</c> is not raised — the change was called by code).
    /// </summary>
    procedure CheckAll(AChecked: Boolean);
    /// <summary>Puts in the screen text and code value together.</summary>
    /// <param name="ACaption">Text shown on screen.</param>
    /// <param name="AValue">Code value (<c>Item.Value</c>): the side used for saving and sending.</param>
    /// <param name="AIconName">Icon name (optional).</param>
    /// <returns>The added item: description, check etc. can be set next.</returns>
    function AddItem(const ACaption, AValue: string; const AIconName: string = ''): TListItem;
    /// <summary>Replaces all items with a JSON array: <c>["가","나"]</c> or <c>[{"name":"가","value":"1","icon":"star"}]</c>.</summary>
    /// <param name="AJson">JSON text.</param>
    /// <param name="ANameKey">Key of the name shown on screen.</param>
    /// <param name="AValueKey">Key of the stored value. If other than <c>value</c>, every item must have it.</param>
    /// <param name="AIconKey">Key of the icon name.</param>
    /// <remarks>
    ///   <para>Replaced after everything is read. If the text is bad or the shape differs, <c>EJsonException</c> is
    ///   raised and the list and selection stay as they were. The rules for reading names, values and <c>null</c> are in
    ///   <see cref="Vcl.ItemsJson"/>.</para>
    ///   <para>The selected item, the multi-selected items and checked items are found again by value. Those not
    ///   in the new list are released. Existing group headers and separators disappear. <c>OnSelect</c> and
    ///   <c>OnCheckClick</c> are not raised.</para>
    ///   <para>Warning: an item given only a string has the name in <c>Value</c> too. Virtual mode is the exception.</para>
    /// </remarks>
    procedure LoadFromJson(const AJson: string; const ANameKey: string = DefaultNameKey;
      const AValueKey: string = DefaultValueKey; const AIconKey: string = DefaultIconKey); overload;
    /// <summary>Replaces all items from an already read array. The caller frees the array.</summary>
    procedure LoadFromJson(AItems: TJsonArray; const ANameKey: string = DefaultNameKey;
      const AValueKey: string = DefaultValueKey; const AIconKey: string = DefaultIconKey); overload;
    /// <summary>Code value of the selected item (<c>Item.Value</c>, or the text for items not given one).</summary>
    /// <returns>Empty string if nothing is selected.</returns>
    function GetSelectedValue: string;
    /// <summary>Finds and selects the item whose code value matches.</summary>
    /// <param name="AValue">Code value to find. Case-insensitive.</param>
    /// <remarks>If no item matches, the selection is cleared.</remarks>
    procedure SetSelectedValue(const AValue: string);

  published
    { Warning: VCL drag already exists on TControl — republishing is enough for the designer to attach it and for it to
      stream to the .dfm. Screens that drag a field list onto another list (report cross editor etc.) cannot be moved
      without it. }
    property DragCursor;
    property DragKind;
    property DragMode;
    property OnDragDrop;
    property OnDragOver;
    property OnEndDrag;
    property OnStartDrag;

    /// <summary>
    ///   Hover background color. With <c>clNone</c> (default), <c>Theme('accent')</c> is painted at alpha 0.25
    ///   (existing render). An explicit color is painted opaque.
    /// </summary>
    property HoverColor: TColor read FHoverColor write SetHoverColor default clNone;
    /// <summary>Side of an item icon (logical px at 96 DPI). Scaled by DPI.</summary>
    property IconSize: Integer read FIconSize write SetIconSize stored IsIconSizeStored;
    /// <summary>SVG image list used to draw icons by item ImageIndex.</summary>
    property Images: TImageList read GetImages write SetImages;
    /// <summary>
    ///   Whether several items can be selected with Ctrl and Shift (default <c>False</c>).
    /// </summary>
    /// <remarks>
    ///   Warning: turning it off reduces the selection to one — leaving several on would make the screen and
    ///   <c>SelectedIndex</c> disagree.
    /// </remarks>
    property MultiSelect: Boolean read FMultiSelect write SetMultiSelect default False;
    /// <summary>Whether to keep items in text order (default <c>False</c>). Turning it on sorts existing items, and later additions go into place.</summary>
    /// <remarks>
    ///   Group headers and separators stay in place and the items between them are sorted. A selected item stays
    ///   selected when its place changes. Case-insensitive.
    ///   Warning: editing an existing item's <c>Caption</c> or inserting with <c>Strings.Insert</c> leaves it in place
    ///   (the same as Delphi).
    /// </remarks>
    property Sorted: Boolean read FSorted write SetSorted default False;
    /// <summary>
    ///   Delphi's <c>TListBox.Style</c>. Default <c>lbStandard</c>.
    /// </summary>
    /// <remarks>
    ///   <c>lbOwnerDrawFixed</c> asks <see cref="OnDrawItem"/> per line; <c>lbOwnerDrawVariable</c> additionally asks
    ///   the height with <see cref="OnMeasureItem"/>. <c>lbVirtual</c> and <c>lbVirtualOwnerDraw</c> take the line count
    ///   through <see cref="Count"/> and ask the text with <see cref="OnData"/> — <see cref="Items"/> is not shown.
    ///   <para>Warning: not other controls' <c>Style</c> (CSS declarations). Give a list's CSS with
    ///   <c>StyleClass</c>.</para>
    /// </remarks>
    property Style: TListBoxStyle read FStyle write SetStyle default lbStandard;
    /// <summary>
    ///   Virtual mode: draws this many lines without creating item objects.
    ///   With <c>0</c> (default) it is normal mode (uses <c>Items</c>).
    /// </summary>
    /// <remarks>
    ///   <see cref="OnGetItem"/> fills the content at each draw — memory does not grow with the count even for
    ///   hundreds of thousands of lines.
    ///   <para>Warning: virtual mode does not look at <c>Items</c>. Only selection and check state are kept by the
    ///   control, and the rest (text, icon, whether it is a separator etc.) must be answered by the event each
    ///   time.</para>
    ///   <para>Warning: reducing the count discards the selection and check state past the end.</para>
    /// </remarks>
    property VirtualCount: Integer read FVirtualCount write SetVirtualCount default 0;
    /// <summary>
    ///   Fills the content of one line in virtual mode. Put values into <paramref name="AItem"/>.
    /// </summary>
    /// <remarks>Warning: <paramref name="AItem"/> is a reused temporary object — do not keep it, and fill the
    ///   needed values each time (unfilled values remain from the previous line).</remarks>
    property OnGetItem: TListBoxGetItemEvent read FOnGetItem write FOnGetItem;
    /// <summary>
    ///   Asks the text of one line in a virtual list (same type as Delphi). If there is more than text to give, such as
    ///   icon or description, use <see cref="OnGetItem"/> — with both set, this comes first.
    /// </summary>
    property OnData: TLBGetDataEvent read FOnData write FOnData;
    /// <summary>
    ///   Asks the line when searching by typing in a virtual list and in <see cref="FindItem"/>. If not set, searches
    ///   by asking the text of each line.
    /// </summary>
    property OnDataFind: TLBFindDataEvent read FOnDataFind write FOnDataFind;
    /// <summary>Asks the line object when <c>Strings.Objects[Index]</c> is read in a virtual list.</summary>
    property OnDataObject: TLBGetDataObjectEvent read FOnDataObject write FOnDataObject;
    /// <summary>
    ///   Height of one item line (logical px at 96 DPI). Items with <c>Description</c> are taller than this.
    /// </summary>
    property ItemHeight: Integer read FItemHeight write SetItemHeight stored IsItemHeightStored;

    /// <summary>
    ///   Dividers between items: <c>lsmNone</c> (default), <c>lsmAlways</c> (after each item),
    ///   <c>lsmEvery</c> (every <see cref="SeparatorEvery"/> items).
    /// </summary>
    /// <remarks>
    ///   Warning: differs from the item separators put in with <c>AddSeparator</c> — those are items taking a
    ///   place in the list, whereas this is a line between items and takes no height.
    /// </remarks>
    property SeparatorMode: TListSeparatorMode read FSeparatorMode write SetSeparatorMode default lsmNone;
    /// <summary>For <c>lsmEvery</c>, every how many to draw. Default 5. Not drawn if less than 1.</summary>
    property SeparatorEvery: Integer read FSeparatorEvery write SetSeparatorEvery default 5;
    /// <summary>
    ///   Divider color. With <c>clNone</c> (default), the theme's <c>border</c>.
    /// </summary>
    /// <remarks>
    ///   Applies to both kinds of divider in this list: the line <see cref="SeparatorMode"/> draws between
    ///   items, and the line a <see cref="TListItem.IsSeparator"/> item draws in its own place.
    ///   With the same color as the background, an <c>IsSeparator</c> item becomes blank space without a line
    ///   (it still takes its height, so it can make spacing between groups).
    /// </remarks>
    property SeparatorColor: TColor read FSeparatorColor write SetSeparatorColor default clNone;
    /// <summary>
    ///   Item width (px). If wider than the list, a horizontal scroll bar appears. With 0 (default) items are the list
    ///   width and long text is truncated (Delphi's <c>ScrollWidth</c>, LB_SETHORIZONTALEXTENT).
    /// </summary>
    /// <remarks>
    ///   Warning: it does not measure text width itself — whoever puts items in measures the longest item's width. It
    ///   has no effect if checks are in switch style (<c>lcsSwitch</c>) (the switch sticks to the right end of the
    ///   list).
    /// </remarks>
    property ScrollWidth: Integer read FScrollWidth write SetScrollWidth default 0;
    /// <summary>
    ///   Number of columns visible at once. With 0 (default) it is one column scrolling vertically. With 1 or more,
    ///   items fill to the bottom, then continue in the next column and scroll horizontally (Delphi's <c>Columns</c>,
    ///   LBS_MULTICOLUMN).
    /// </summary>
    /// <remarks>
    ///   Warning: all item heights are <c>ItemHeight</c>. So item descriptions (<c>Description</c>) and own heights are
    ///   not shown, and it has no effect with <c>lbOwnerDrawVariable</c>. <see cref="ScrollWidth"/> is for one column.
    /// </remarks>
    property Columns: Integer read FColumns write SetColumns default 0;

    /// <summary>
    ///   Width of the cells that tabs (#9) in item text align to. In dialog units as in Delphi (1/4 of the average
    ///   character width), so <c>40</c> is about ten characters. With <c>0</c> (default) text is not split by tabs.
    /// </summary>
    /// <remarks>No effect on items drawn by the app (<c>OnDrawItem</c>, <c>OnDrawItemText</c>).</remarks>
    property TabWidth: Integer read FTabWidth write SetTabWidth default 0;

    /// <summary>
    ///   Shows a check box before items. Default False.
    /// </summary>
    /// <remarks>
    ///   Pressing the box changes only that item's <c>Checked</c> and the selection does not move — a selection
    ///   following along while picking several gets in the way. Pressing outside the box selects as usual. Space toggles
    ///   the currently selected item.
    /// </remarks>
    property ShowCheckBoxes: Boolean read FShowCheckBoxes write SetShowCheckBoxes default False;
    /// <summary>
    ///   Shape of checks when <c>ShowCheckBoxes</c> is on. Default <c>lcsCheckBox</c> (box at left).
    /// </summary>
    /// <remarks>
    ///   With <c>lcsSwitch</c>, a switch is drawn at the right end of items and the left place is empty — icon
    ///   and text start at the left edge. The check changes only when the switch is pressed (the rest of the row
    ///   selects), and Space, the header select-all and <c>OnCheckClick</c> behave the same as with boxes.
    ///   Warning: if the delete (x) button is also on, the switch moves to its left.
    /// </remarks>
    property CheckStyle: TListCheckStyle read FCheckStyle write SetCheckStyle default lcsCheckBox;
    /// <summary>
    ///   Draws a check mark on checked items (a ✓ mark, not a box). Used for value-choosing lists — lists where
    ///   only one is on, like radio groups.
    /// </summary>
    /// <remarks>
    ///   Warning: a different axis from <c>ShowCheckBoxes</c>. Boxes are the picture for lists where several are
    ///   turned on and off, and this is a mark telling what the current value is. Putting boxes on a drop-down
    ///   choosing one of several values would mean several can be on and be misread.
    ///   Warning: the place (left margin) is always taken while on — giving it only when there is a checked item
    ///   would move the text left and right each time the list opens.
    /// </remarks>
    property ShowCheckMarks: Boolean read FShowCheckMarks write SetShowCheckMarks default False;

    /// <summary>
    ///   Shows a header band above the list. Default False. The height is the common value <c>HEADER_HEIGHT</c>.
    /// </summary>
    /// <remarks>
    ///   The header does not scroll and always stays at the top. If <c>ShowCheckBoxes</c> is on, a 3-state
    ///   select-all box (all/some/none) appears at the left with <c>selected / total</c>, and pressing the box
    ///   checks or unchecks all.
    ///   <para>Warning: in lists without check boxes, the select-all box and counts are not drawn — they would be
    ///   a button toggling a state not on screen. Then the header is a band holding only the caption and
    ///   <see cref="HeaderButtons"/>.</para>
    /// </remarks>
    property ShowHeader: Boolean read FShowHeader write SetShowHeader default False;

    /// <summary>Header caption. If empty, <c>'전체'</c> is used.</summary>
    property HeaderCaption: string read FHeaderCaption write SetHeaderCaption;

    /// <summary>
    ///   Shows a status band below the list. Default False. The height is <c>HEADER_HEIGHT</c>.
    /// </summary>
    /// <remarks>
    ///   Warning: the selection count is put at the right end here — in the header with caption and user buttons,
    ///   they would fight for width and all three become ellipses. The footer uses the whole width.
    ///   <para>The scroll bar does not invade this band (see <c>ScrollViewportRect</c>).</para>
    /// </remarks>
    property ShowFooter: Boolean read FShowFooter write SetShowFooter default False;

    /// <summary>
    ///   Whether to draw the vertical scroll bar over the items. Default True (overlaid).
    /// </summary>
    /// <remarks>
    ///   With False the bar takes its width and the item area narrows by that — the classic list look where long text
    ///   does not go under the bar. When the content does not overflow and there is no bar it does not narrow, so no
    ///   empty groove remains.
    ///   <para>When it takes space (False) the bar is always visible while content overflows; overlaid (True) it
    ///   shows only when pointed at or focused — changing this value changes <c>ScrollBarAutoHide</c> too (it can be
    ///   changed separately afterwards).</para>
    /// </remarks>
    property ScrollBarOverlay: Boolean read FScrollBarOverlay write SetScrollBarOverlay default True;

    /// <summary>
    ///   Text shown at the left of the footer (not shown if empty).
    /// </summary>
    /// <remarks>
    ///   The count always appears at the right regardless of this — <c>'선택 n / m'</c> with check boxes, otherwise
    ///   <c>'항목 m개'</c>.
    /// </remarks>
    property FooterCaption: string read FFooterCaption write SetFooterCaption;

    /// <summary>
    ///   Captions of user buttons placed at the right of the header (one per line). Pressing raises
    ///   <see cref="OnHeaderButton"/>. Not shown if <c>ShowHeader</c> is off.
    /// </summary>
    property HeaderButtons: TStringList read FHeaderButtons write SetHeaderButtons;

    /// <summary>Code value of the selected item. Assigning selects the item with that value.</summary>
    /// <remarks>
    ///   Empty string if nothing is selected; assigning a nonexistent value clears the selection (SelectedIndex = -1) —
    ///   better than leaving an unrelated item selected. Used to restore a saved code on screen.
    /// </remarks>
    property SelectedValue: string read GetSelectedValue write SetSelectedValue;

    /// <summary>
    ///   Raised when an item's check changes (both mouse and Space). Passes the index.
    /// </summary>
    /// <remarks>
    ///   Not raised when <c>Items[I].Checked</c> is changed by code — only user actions are reported (getting back
    ///   changes the code itself called would recurse).
    /// </remarks>
    property OnCheckClick: TListBoxItemEvent read FOnCheckClick write FOnCheckClick;
    /// <summary>
    ///   Raised when a user button of the header is pressed (index into <c>HeaderButtons</c>).
    /// </summary>
    property OnHeaderButton: TListHeaderButtonEvent read FOnHeaderButton write FOnHeaderButton;
    /// <summary>Index of the selected item. <c>-1</c> if none.</summary>
    /// <remarks>
    ///   Warning: assigning an out-of-range value clears the selection (-1). If 0 stayed in an empty list, code
    ///   later reading <c>Strings.Objects[0]</c> would hit the empty collection and crash — callers may assume it
    ///   falls to -1 after <c>SelectedIndex := 0</c>.
    ///   Warning: assignment alone does not call <c>OnSelect</c> — mixing what code chose with what the user chose would
    ///   run the handler twice or reenter.
    ///   <para>Inserting, deleting, moving and sorting items (through <c>Items</c> or <c>Strings</c>) changes the
    ///   number to follow the selected item. Deleting the selected item gives -1 — not the next item that moved into
    ///   its place.</para>
    /// </remarks>
    property SelectedIndex: Integer read GetCurrentRow write SetSelectedIndex default -1;
    /// <summary>
    ///   Selection background color. With <c>clNone</c> (default), <c>Theme('accent')</c> is painted at alpha 0.5.
    /// </summary>
    property SelectionColor: TColor read FSelectionColor write SetSelectionColor default clNone;
    { Exposes to the designer what the base (TScrollControl) holds. }
    property EmptyText;
    /// <summary>
    ///   Allows changing item order by dragging (default False).
    /// </summary>
    /// <remarks>
    ///   Warning: the default is False so existing behavior is unchanged. When on, an item is moved to where it is
    ///   dropped and <see cref="OnItemMoved"/> is raised.
    /// </remarks>
    property AllowDragReorder: Boolean read FAllowDragReorder write FAllowDragReorder default False;
    /// <summary>
    ///   Whether to show a confirmation dialog when the delete (×) button is pressed (default False).
    /// </summary>
    /// <remarks>
    ///   Warning: the <see cref="OnDeleting"/> hook already existed, but the app had to implement the confirmation
    ///   itself. It is a common requirement, so it was made a property.
    ///   <para>The order is confirmation first, then <c>OnDeleting</c> — if the user cancels, there is no reason
    ///   to call the hook.</para>
    /// </remarks>
    property ConfirmDelete: Boolean read FConfirmDelete write FConfirmDelete default False;
    /// <summary>Confirmation dialog text. If empty, the default text is used.</summary>
    property ConfirmDeleteText: string read FConfirmDeleteText write FConfirmDeleteText;
    /// <summary>
    ///   Whether to show a delete (×) button at the right of the hovered item (default False).
    /// </summary>
    /// <remarks>
    ///   Pressing it confirms in order <see cref="ConfirmDelete"/> → <see cref="OnDeleting"/>, then deletes.
    /// </remarks>
    property ShowDeleteButton: Boolean read FShowDeleteButton write SetShowDeleteButton default False;
    /// <summary>
    ///   Callback on cancel by ESC key etc.
    /// </summary>
  public
    /// <summary>
    ///   Scroll bar auto hide. With True (default) shown only on focus or hover, with False always when overflowing.
    /// </summary>
    /// <remarks>
    ///   In the base it is for descendants (protected) and could not be used from outside — lists commonly keep the bar
    ///   always visible (pairs with <see cref="ScrollBarOverlay"/>), so it is opened here.
    /// </remarks>
    property ScrollBarAutoHide;

  published
    /// <summary>
    ///   Background color. If not set, the theme's, and it is not written to the form file.
    /// </summary>
    /// <remarks>
    ///   The order relative to <c>Style</c> and CSS is in <see cref="TCustomControl.ChosenBackground"/>. <c>clWindow</c>
    ///   is the same as not set.
    /// </remarks>
    property Color;
    /// <summary>Item collection. Editable in the form designer.</summary>
    property Items: TListItems read FItems write SetItems stored IsItemsStored;
    /// <summary>Raised when ESC is pressed in the list (where a drop-down host closes).</summary>
    property OnCancel: TNotifyEvent read FOnCancel write FOnCancel;
    /// <summary>
    ///   Raised when an item is selected (argument is the item index).
    /// </summary>
    /// <remarks>
    ///   The item's own <c>OnSelect</c> is called first, then this.
    /// </remarks>
    property OnSelect: TListBoxItemEvent read FOnSelect write FOnSelect;
    /// <summary>
    ///   Raised when an item is double-clicked (argument is the item index). Not raised if no item is selected.
    /// </summary>
    property OnDblClickItem: TListBoxItemEvent read FOnDblClickItem write FOnDblClickItem;
    /// <summary>
    ///   Draws an item directly with Direct2D. With <c>AHandled := True</c> default rendering (background, icon, text)
    ///   is skipped. Called regardless of <see cref="Style"/>, before <see cref="OnDrawItem"/>.
    /// </summary>
    /// <remarks>Not raised for separators and group headers: those two are section marks, not items.</remarks>
    property OnPaintItem: TListDrawItemEvent read FOnPaintItem write FOnPaintItem;
    /// <summary>
    ///   Delphi's <c>OnDrawItem</c>: draws items on <c>Canvas</c> when <see cref="Style"/> is <c>lbOwnerDrawFixed</c>,
    ///   <c>lbOwnerDrawVariable</c> or <c>lbVirtualOwnerDraw</c>.
    /// </summary>
    /// <remarks>
    ///   <c>Control</c> is this list: <c>(Control as TListBox).Canvas</c>. Not raised for separators and group headers.
    ///   <para>Warning: up to 0.4 this name was <see cref="OnPaintItem"/>.</para>
    /// </remarks>
    property OnDrawItem: TDrawItemEvent read FOnDrawItem write SetOnDrawItem;
    /// <summary>
    ///   Sets the line height: asked per item when <see cref="Style"/> is <c>lbOwnerDrawVariable</c>.
    /// </summary>
    /// <remarks>
    ///   <c>Height</c> holds <see cref="ItemHeight"/>. It is asked again when an item or the list size changes; if the
    ///   height differs for another reason, call <see cref="VirtualItemsChanged"/>. Items with their own <c>Height</c>,
    ///   separators and group headers are not asked.
    /// </remarks>
    property OnMeasureItem: TMeasureItemEvent read FOnMeasureItem write SetOnMeasureItem;
    /// <summary>
    ///   Set when drawing only the text of items yourself: the list draws background, check box and icon.
    ///   <c>ARect</c> is where the text goes, and with <c>AHandled := True</c> the default text is not drawn.
    /// </summary>
    property OnDrawItemText: TListDrawItemEvent read FOnDrawItemText write FOnDrawItemText;
    /// <summary>
    ///   Raised just before deletion. Can be canceled with <c>AAllow := False</c>.
    /// </summary>
    /// <remarks>
    ///   The <see cref="ConfirmDelete"/> confirmation dialog is first, and if the user cancels, this hook is not
    ///   called.
    /// </remarks>
    property OnDeleting: TListBoxAllowEvent read FOnDeleting write FOnDeleting;
    /// <summary>Raised after an item is moved by dragging (passes the new index).</summary>
    property OnItemMoved: TListBoxItemEvent read FOnItemMoved write FOnItemMoved;
  end;

  /// <summary>A list of lines: <c>Items</c>, <c>SelectedIndex</c> (or <c>ItemIndex</c> in code), <c>OnSelect</c>; <c>MultiSelect</c> for several.</summary>
  [ComponentPlatforms(pfidWindows)]
  TListBox = class(TCustomListBox)
  end;

implementation

{$REGION 'uses'}
uses
  Vcl.RichText,        { 조각 렌더 계약 — 항목 설명을 HTML 로 그린다 }
  System.Lang,            { SLangDef — 확인 문구, SLang — 고정폭 글꼴 이름 }
  Vcl.MessageDialog,   { TMessageDialog.Confirm — 삭제 확인 }
  Vcl.OwnerDraw,
  Vcl.UIAutomation,   { UIA_SelectionItem_ElementSelectedEventId }
  Vcl.Style;
{$ENDREGION}

resourcestring
  SListBoxVirtualItems = '가상 모드(VirtualCount, lbVirtual)의 목록에는 항목을 넣을 수 없습니다';
  SListBoxCountNotVirtual = 'Count 는 가상 목록(Style = lbVirtual, lbVirtualOwnerDraw)에서만 0 이상으로 정할 수 있습니다';

{$REGION 'TListItem'}

procedure TListItem.Assign(ASource: TPersistent);
begin
  if not (ASource is TListItem) then
  begin
    inherited;
    Exit;
  end;

  var LFrom := TListItem(ASource);
  IsGroupHeader := LFrom.IsGroupHeader;
  IsSeparator := LFrom.IsSeparator;
  Caption := LFrom.Caption;
  Description := LFrom.Description;
  Checked := LFrom.Checked;
  Color := LFrom.Color;
  Enabled := LFrom.Enabled;
  FontName := LFrom.FontName;
  Height := LFrom.Height;
  Hint := LFrom.Hint;
  IconName := LFrom.IconName;
  ImageIndex := LFrom.ImageIndex;
  Locked := LFrom.Locked;
  Tag := LFrom.Tag;
  Value := LFrom.Value;
  HasValue := LFrom.HasValue;
end;

constructor TListItem.Create(ACollection: TCollection);
begin
  inherited Create(ACollection);

  FColor := clNone;
  FEnabled := True;
  FFontName := '';
  FImageIndex := -1;
end;

procedure TListItem.AdjustCounts(ADelta: Integer);
begin
  // 가상 모드의 재사용 항목(FScratchItem)은 컬렉션이 없어 여기서 걸러진다.
  if not (Collection is TListItems) then
  begin
    Exit;
  end;

  var LItems := TListItems(Collection);

  if FChecked then
  begin
    Inc(LItems.FCheckedCount, ADelta);
  end;

  if not (FIsSeparator or FIsGroupHeader) then
  begin
    Inc(LItems.FCheckableCount, ADelta);
  end;
end;

procedure TListItem.DoSelect;
begin
  if Assigned(FOnSelect) then
  begin
    FOnSelect(Self);
  end;
end;

function TListItem.GetDisplayName: string;
begin
  { 컬렉션 편집기 목록에 보이는 이름 — 캡션이 비면 기본 이름으로 떨어진다. }
  if FCaption <> '' then
  begin
    Result := FCaption;
  end
  else
  begin
    Result := inherited GetDisplayName;
  end;
end;

procedure TListItem.SetChecked(AValue: Boolean);
begin
  if FChecked <> AValue then
  begin
    AdjustCounts(-1);
    FChecked := AValue;
    AdjustCounts(1);
    Changed(False);   { 컬렉션의 Update 가 소유 목록을 다시 재고 그린다 }
  end;
end;

procedure TListItem.SetCollection(AValue: TCollection);
begin
  // 주의: 생성·해제·Clear·다른 컬렉션으로 옮기기가 모두 이 자리를 지난다 — 옛 컬렉션에서
  //   몫을 빼고 새 컬렉션에 더하면 개수가 항목 집합과 어긋날 경로가 없다.
  AdjustCounts(-1);
  if Assigned(Collection) and (Collection.Owner is TCustomListBox) then
    TCustomListBox(Collection.Owner).ItemLeaves(Self);
  inherited;
  AdjustCounts(1);
end;

procedure TListItem.SetColor(AValue: TColor);
begin
  if FColor <> AValue then
  begin
    FColor := AValue;
    Changed(False);   { 컬렉션의 Update 가 소유 목록을 다시 재고 그린다 }
  end;
end;

procedure TListItem.SetDescription(const AValue: string);
begin
  if FDescription <> AValue then
  begin
    FDescription := AValue;
    Changed(False);   { 컬렉션의 Update 가 소유 목록을 다시 재고 그린다 }
  end;
end;

procedure TListItem.SetEnabled(AValue: Boolean);
begin
  if FEnabled <> AValue then
  begin
    FEnabled := AValue;
    Changed(False);   { 컬렉션의 Update 가 소유 목록을 다시 재고 그린다 }
  end;
end;

procedure TListItem.SetFontName(const AValue: string);
begin
  if FFontName <> AValue then
  begin
    FFontName := AValue;
    Changed(False);   { 컬렉션의 Update 가 소유 목록을 다시 재고 그린다 }
  end;
end;

procedure TListItem.SetHeight(AValue: Integer);
begin
  if FHeight <> AValue then
  begin
    FHeight := AValue;
    Changed(False);   { 컬렉션의 Update 가 소유 목록을 다시 재고 그린다 }
  end;
end;

procedure TListItem.SetIconName(const AValue: string);
begin
  if FIconName <> AValue then
  begin
    FIconName := AValue;
    Changed(False);   { 컬렉션의 Update 가 소유 목록을 다시 재고 그린다 }
  end;
end;

procedure TListItem.SetImageIndex(AValue: Integer);
begin
  if FImageIndex <> AValue then
  begin
    FImageIndex := AValue;
    Changed(False);   { 컬렉션의 Update 가 소유 목록을 다시 재고 그린다 }
  end;
end;

procedure TListItem.SetIsGroupHeader(AValue: Boolean);
begin
  if FIsGroupHeader <> AValue then
  begin
    AdjustCounts(-1);
    FIsGroupHeader := AValue;
    AdjustCounts(1);
    Changed(False);   { 컬렉션의 Update 가 소유 목록을 다시 재고 그린다 }
  end;
end;

procedure TListItem.SetIsSeparator(AValue: Boolean);
begin
  if FIsSeparator <> AValue then
  begin
    AdjustCounts(-1);
    FIsSeparator := AValue;
    AdjustCounts(1);
    Changed(False);   { 컬렉션의 Update 가 소유 목록을 다시 재고 그린다 }
  end;
end;

procedure TListItem.SetValue(const AValue: string);
begin
  FValue := AValue;
  FHasValue := True;
end;

function TListItem.StoredValue: string;
begin
  Result := if FHasValue then FValue else FCaption;
end;

function TListItem.IsEmptyValueGiven: Boolean;
begin
  Result := FHasValue and (FValue = '');
end;

procedure TListItem.SetHasValue(AValue: Boolean);
begin
  if FHasValue = AValue then
    Exit;

  FHasValue := AValue;
  if not AValue then
    FValue := '';
  Changed(False);
end;

procedure TListItem.SetLocked(AValue: Boolean);
begin
  if FLocked <> AValue then
  begin
    FLocked := AValue;
    Changed(False);   { 컬렉션의 Update 가 소유 목록을 다시 재고 그린다 }
  end;
end;

procedure TListItem.SetCaption(const AValue: string);
begin
  if FCaption <> AValue then
  begin
    var LNamed := FCaption = '';
    FCaption := AValue;
    Changed(False);   { 컬렉션이 소유 컨트롤에 알려 다시 그린다 }

    { 이름을 처음 얻은 항목만 자리를 찾는다 — 이름을 고칠 때마다 옮기면 항목을 돌며 고치는 코드가 건너뛰거나 두 번 본다 }
    if LNamed and Assigned(Collection) and (Collection.Owner is TCustomListBox) then
      TCustomListBox(Collection.Owner).PlaceSorted(Self);
  end;
end;

{$ENDREGION}

{$REGION 'TListItems'}
procedure TListItems.Update(AItem: TCollectionItem);
begin
  inherited Update(AItem);

  { 소유자는 목록 컨트롤이다 — 배치(높이·구분선)까지 달라질 수 있으므로 다시 재고 그린다. }
  var LOwner := GetOwner;
  if LOwner is TCustomListBox then
  begin
    { 주의: Items.Clear·Delete 는 TListBox.Clear 를 거치지 않는다 — 없어진 줄을 가리키는 호버는 여기서 푼다
      (남겨 두면 그 줄을 읽는 곳이 범위 밖으로 나간다). 선택은 항목을 따라간다(ItemLeaves). }
    var LList := TCustomListBox(LOwner);
    if LList.FHoverIndex >= LList.FItems.Count then
      LList.FHoverIndex := -1;

    LList.UpdateContentSize;
    LList.Invalidate;
  end;
end;

constructor TListItems.Create(AOwner: TPersistent);
begin
  inherited Create(AOwner, TListItem);
end;

procedure TListItems.Assign(ASource: TPersistent);
begin
  if not (ASource is TStrings) then
  begin
    inherited Assign(ASource);
    Exit;
  end;

  { 델파이의 TListBox.Items 는 TStrings 다 — 옮겨 온 Items.Assign(목록) 이 그대로 된다. }
  var LLines := TStrings(ASource);
  BeginUpdate;
  try
    Clear;
    for var I := 0 to LLines.Count - 1 do
    begin
      Add(LLines[I]).Data := LLines.Objects[I];
    end;
  finally
    EndUpdate;
  end;
end;

function TListItems.Add: TListItem;
begin
  Result := TListItem(inherited Add);
end;

function TListItems.Add(const ACaption, AIconName: string): TListItem;
begin
  Result := Add;
  Result.Caption := ACaption;
  Result.IconName := AIconName;
end;

function TListItems.GetItem(AIndex: Integer): TListItem;
begin
  Result := TListItem(inherited Items[AIndex]);
end;

procedure TListItems.SetItem(AIndex: Integer; AValue: TListItem);
begin
  inherited Items[AIndex] := AValue;
end;

{$ENDREGION}

{$REGION 'TListBox'}

{ where the followed item is now }
function TCustomListBox.RowNow(var ARow: TFollowedRow): Integer;
begin
  if (ARow.Item <> nil) and
     ((ARow.Number >= FItems.Count) or (Pointer(FItems[ARow.Number]) <> Pointer(ARow.Item))) then
    ARow.Number := ARow.Item.Index;
  Result := ARow.Number;
end;

procedure TCustomListBox.Follow(var ARow: TFollowedRow; ANumber: Integer);
begin
  ARow.Number := ANumber;
  ARow.Item := if not VirtualMode and (ANumber >= 0) and (ANumber < FItems.Count) then FItems[ANumber] else nil;
end;

procedure TCustomListBox.ItemLeaves(AItem: TListItem);
begin
  if FCurrent.Item = AItem then
    Follow(FCurrent, -1);
  if FAnchor.Item = AItem then
    Follow(FAnchor, -1);
end;

function TCustomListBox.GetCurrentRow: Integer;
begin
  Result := RowNow(FCurrent);
end;

procedure TCustomListBox.SetCurrentRow(AValue: Integer);
begin
  Follow(FCurrent, AValue);
end;

function TCustomListBox.GetAnchorRow: Integer;
begin
  Result := RowNow(FAnchor);
end;

procedure TCustomListBox.SetAnchorRow(AValue: Integer);
begin
  Follow(FAnchor, AValue);
end;

function TCustomListBox.IsItemsStored: Boolean;
begin
  Result := Items.Count > 0;
end;

function TCustomListBox.IsItemHeightStored: Boolean;
begin
  Result := StoredUnlessDefault(Self, FItemHeight = MulDiv(CItemHeightLogical, CurrentPPI, 96));
end;

function TCustomListBox.IsIconSizeStored: Boolean;
begin
  Result := StoredUnlessDefault(Self, FIconSize = MulDiv(CIconSizeLogical, CurrentPPI, 96));
end;

procedure TCustomListBox.SetIconSize(AValue: Integer);
begin
  if FIconSize <> AValue then
  begin
    FIconSize := AValue;
    UpdateContentSize;
    Invalidate;   { 값만 바꾸고 끝내지 않는다 — 코드로 바꿔도 화면이 그대로이던 자리 }
  end;
end;

procedure TCustomListBox.SetTextPadding(AValue: Integer);
begin
  AValue := Max(0, AValue);
  if FTextPadding <> AValue then
  begin
    FTextPadding := AValue;
    Invalidate;
  end;
end;

procedure TCustomListBox.SetItemHeight(AValue: Integer);
begin
  if FItemHeight <> AValue then
  begin
    FItemHeight := AValue;
    UpdateContentSize;
    Invalidate;   { 값만 바꾸고 끝내지 않는다 — 코드로 바꿔도 화면이 그대로이던 자리 }
  end;
end;

procedure TCustomListBox.SetHeaderCaption(const AValue: string);
begin
  if FHeaderCaption <> AValue then
  begin
    FHeaderCaption := AValue;
    UpdateContentSize;
    Invalidate;   { 값만 바꾸고 끝내지 않는다 — 코드로 바꿔도 화면이 그대로이던 자리 }
  end;
end;

procedure TCustomListBox.SetFooterCaption(const AValue: string);
begin
  if FFooterCaption <> AValue then
  begin
    FFooterCaption := AValue;
    UpdateContentSize;
    Invalidate;   { 값만 바꾸고 끝내지 않는다 — 코드로 바꿔도 화면이 그대로이던 자리 }
  end;
end;

procedure TCustomListBox.SetShowDeleteButton(AValue: Boolean);
begin
  if FShowDeleteButton <> AValue then
  begin
    FShowDeleteButton := AValue;
    UpdateContentSize;
    Invalidate;   { 값만 바꾸고 끝내지 않는다 — 코드로 바꿔도 화면이 그대로이던 자리 }
  end;
end;

constructor TCustomListBox.Create(AOwner: TComponent);
begin
  inherited;

  FExtendedSelect := True;

  { 주의: <b>「테두리를 그린다」를 <u>기본값으로 선언</u>한다.</b> <c>TBorder</c> 의 공장 기본은
    <c>Visible = False</c> 인데 이 컨트롤은 <b>그 값을 보지 않고</b> 늘 그려 왔다. Paint 가
    이제 그 값을 보므로(아래), 여기서 기본을 True 로 세워 두지 않으면 <b>모든 목록의
    테두리가 사라진다</b> — 끄개를 살리려다 기본 모양을 바꾸는 셈이 된다.
    주의: <c>InitDefaults</c> 는 <b>현재값과 기본값을 함께</b> 세운다 — <c>stored</c> 판정이
      「기본과 다른가」라서, 이걸로 세워야 <c>.dfm</c> 에 군더더기가 안 실린다. }
  Border.InitDefaults(True, bscRectangle, clNone, 0);

  FItems := TListItems.Create(Self);
  FImagesLink := TImageListLink.Create(Self);
  FImagesLink.OnChange := ImagesLinkChanged;
  FHeaderButtons := TStringList.Create;
  FShowHeader := False;
  FShowFooter := False;
  FScrollBarOverlay := True;
  FHoverButton := -1;
  FHoverHeader := False;
  { FIconSize / FItemHeight 는 물리 픽셀로 보관 — ChangeScale 에서 재계산 }
  { 색 기본값 — clNone 이면 기존 accent + 알파 렌더 그대로(회귀 0). }
  FHoverColor := clNone;
  FSelectionColor := clNone;
  FIconSize := MulDiv(CIconSizeLogical, CurrentPPI, 96);
  FItemHeight := MulDiv(CItemHeightLogical, CurrentPPI, 96);
  FTextPadding := CTextPadLogical;
  FSeparatorMode := lsmNone;
  FSeparatorEvery := 5;
  FSeparatorColor := clNone;
  FHoverIndex := -1;
  CurrentRow := -1;
  AnchorRow := -1;
  FAllowDragReorder := False;
  FConfirmDelete := False;
  FShowDeleteButton := False;
  FDragIndex := -1;
  FDropIndex := -1;
  FIsDragging := False;
  ShowHint := True;
  TabStop := True;
  Width := 200;
  Height := 100;
end;

destructor TCustomListBox.Destroy;
begin
  { 주의: 파사드를 아이템보다 먼저 지운다 — 반대로 하면 TStrings 소멸자가 이미 없는
    컬렉션을 만진다. }
  FreeAndNil(FStrings);
  FreeAndNil(FItems);
  FreeAndNil(FImagesLink);
  FreeAndNil(FHeaderButtons);
  { 가상 모드 재사용 객체 — 컬렉션에 속하지 않으므로 직접 해제한다(Create(nil) 로 만들었다). }
  FreeAndNil(FScratchItem);

  inherited;
end;

function TCustomListBox.GetImages: TImageList;
begin
  Result := FImagesLink.Images;
end;

procedure TCustomListBox.SetHoverColor(AValue: TColor);
begin
  if FHoverColor <> AValue then
  begin
    FHoverColor := AValue;
    Invalidate;
  end;
end;

procedure TCustomListBox.SetSelectionColor(AValue: TColor);
begin
  if FSelectionColor <> AValue then
  begin
    FSelectionColor := AValue;
    Invalidate;
  end;
end;

procedure TCustomListBox.SetImages(AValue: TImageList);
begin
  FImagesLink.Images := AValue;
end;

procedure TCustomListBox.Notification(AComponent: TComponent; AOperation: TOperation);
begin
  inherited;
  if Assigned(FImagesLink) then
  begin
    FImagesLink.HandleNotification(AComponent, AOperation);
  end;
end;

procedure TCustomListBox.SetSeparatorMode(const AValue: TListSeparatorMode);
begin
  if FSeparatorMode <> AValue then
  begin
    FSeparatorMode := AValue;
    Invalidate;
  end;
end;

procedure TCustomListBox.SetSeparatorEvery(const AValue: Integer);
begin
  if FSeparatorEvery <> AValue then
  begin
    FSeparatorEvery := AValue;
    Invalidate;
  end;
end;

procedure TCustomListBox.SetSeparatorColor(const AValue: TColor);
begin
  if FSeparatorColor <> AValue then
  begin
    FSeparatorColor := AValue;
    Invalidate;
  end;
end;

{ AIndex 항목 <b>아래</b>에 구분선을 그을지. }
function TCustomListBox.NeedsSeparatorAfter(AIndex: Integer): Boolean;
begin
  Result := False;

  if FSeparatorMode = lsmNone then
  begin
    Exit;
  end;

  { 마지막 항목 아래에는 긋지 않는다 — 목록 테두리와 겹쳐 두 줄로 보인다. }
  if AIndex >= ItemCount - 1 then
  begin
    Exit;
  end;

  { 이미 구획을 나타내는 항목 앞뒤로는 긋지 않는다(선이 겹친다). }
  if ItemAt(AIndex).IsSeparator or ItemAt(AIndex).IsGroupHeader or
     ItemAt(AIndex + 1).IsSeparator or ItemAt(AIndex + 1).IsGroupHeader then
  begin
    Exit;
  end;

  if FSeparatorMode = lsmAlways then
  begin
    Exit(True);
  end;

  if FSeparatorEvery < 1 then
  begin
    Exit;
  end;

  Result := ((AIndex + 1) mod FSeparatorEvery) = 0;
end;

procedure TCustomListBox.DoCancel;
begin
  if Assigned(FOnCancel) then
  begin
    FOnCancel(Self);
  end;
end;

procedure TCustomListBox.DoDblClickItem(AIndex: Integer);
begin
  if Assigned(FOnDblClickItem) then
  begin
    FOnDblClickItem(Self, AIndex);
  end;
end;

procedure TCustomListBox.DoSelect(AIndex: Integer);
begin
  { 주의: 선택이 바뀐 것을 보조기술에 알린다 — 올리지 않으면 이전 항목을 계속 읽는다. }
  NotifyUIAEvent(UIA_SelectionItem_ElementSelectedEventId);

  if Assigned(FOnSelect) then
  begin
    FOnSelect(Self, AIndex);
  end;
end;

procedure TCustomListBox.SetSelectedIndex(AValue: Integer);
begin
  { 주의: 범위 밖은 <b>선택 없음(-1)</b> 으로 떨어뜨린다. 빈 목록에 0 이 남으면 뒤이어
    Objects[0] 을 읽는 코드가 터진다. }
  if (AValue < 0) or (not Assigned(FItems)) or (AValue >= ItemCount) then
  begin
    AValue := -1;
  end;

  if AValue = CurrentRow then
  begin
    Exit;
  end;

  CurrentRow := AValue;

  { 주의: <b>고른 것은 보여야 한다 — 세터도 예외가 아니다.</b> 글쇠로 옮기는 길
    (<c>SelectByKey</c>)과 접근성 길(<c>SelectItemByUIA</c>)처럼 이 세터도
    <see cref="EnsureItemVisible"/> 을 부른다 — 빠지면 코드가 선택을 옮길 때 표시는 바뀌는데
    목록은 제자리에 남는다.
    주의: <b>부르는 쪽이 기억해야 하는 규칙은 언젠가 잊힌다</b> — 같은 일을 하는 세 길은 같은
    결과를 내야 한다.
    주의: <c>csLoading</c> 에서는 건너뛴다: 스트리밍 도중에는 크기가 아직 정해지지 않아 엉뚱한
    자리로 굴러간다(로드가 끝나면 어차피 다시 그려진다). }
  if not (csLoading in ComponentState) then
  begin
    EnsureItemVisible(CurrentRow);
  end;

  { 주의: OnSelect 는 부르지 않는다 — 코드가 고른 것과 사용자가 고른 것을 섞으면
    핸들러가 두 번 돌거나 재진입한다. 화면만 갱신한다. }
  Invalidate;
end;

procedure TCustomListBox.Loaded;
begin
  inherited;

  if FSorted then
    SortItems;
end;

procedure TCustomListBox.SetSorted(AValue: Boolean);
begin
  if FSorted = AValue then
    Exit;

  FSorted := AValue;
  if FSorted and not (csLoading in ComponentState) then
    SortItems;
end;

{ an item added to a sorted list: to its place among the items between the headers and the lines around it }
procedure TCustomListBox.PlaceSorted(AItem: TListItem);
begin
  if not FSorted or (csLoading in ComponentState) or AItem.IsGroupHeader or AItem.IsSeparator then
    Exit;

  var LAt := AItem.Index;
  var LFirst := LAt;
  while (LFirst > 0) and not (FItems[LFirst - 1].IsGroupHeader or FItems[LFirst - 1].IsSeparator) do
    Dec(LFirst);
  var LLast := LAt;
  while (LLast < FItems.Count - 1) and not (FItems[LLast + 1].IsGroupHeader or FItems[LLast + 1].IsSeparator) do
    Inc(LLast);

  { among the others: after those equal to it }
  var LPlace := LFirst;
  var LAfter := LLast;
  while LPlace < LAfter do
  begin
    var LMiddle := (LPlace + LAfter) div 2;
    var LOther := FItems[if LMiddle < LAt then LMiddle else LMiddle + 1];
    if AnsiCompareText(LOther.Caption, AItem.Caption) <= 0 then
      LPlace := LMiddle + 1
    else
      LAfter := LMiddle;
  end;

  if LPlace <> LAt then
    AItem.Index := LPlace;
end;

procedure TCustomListBox.SortItems;
begin
  FItems.BeginUpdate;
  try
    var LFirst := 0;
    while LFirst < FItems.Count do
    begin
      var LRun := TList<TListItem>.Create;
      try
        while (LFirst + LRun.Count < FItems.Count) and not FItems[LFirst + LRun.Count].IsGroupHeader and
          not FItems[LFirst + LRun.Count].IsSeparator do
          LRun.Add(FItems[LFirst + LRun.Count]);
        LRun.Sort(TComparer<TListItem>.Construct(function(const ALeft, ARight: TListItem): Integer
          begin
            Result := AnsiCompareText(ALeft.Caption, ARight.Caption);
            if Result = 0 then
              Result := ALeft.ID - ARight.ID;
          end));
        for var I := 0 to LRun.Count - 1 do
          LRun[I].Index := LFirst + I;
        LFirst := LFirst + LRun.Count + 1;
      finally
        LRun.Free;
      end;
    end;
  finally
    FItems.EndUpdate;
  end;
end;

procedure TCustomListBox.SetItems(AValue: TListItems);
begin
  FItems.Assign(AValue);
end;

function TCustomListBox.Add(const ACaption: string; const AIconName: string): TListItem;
begin
  Result := FItems.Add(ACaption, AIconName);
  UpdateContentSize;
end;

function TCustomListBox.AddGroupHeader(const ACaption: string): TListItem;
begin
  { 머리글인 것을 먼저 — 이름을 얻을 때 정렬한 목록이 항목으로 보고 옮기지 않게 }
  Result := FItems.Add;
  Result.IsGroupHeader := True;
  Result.Caption := ACaption;
  Result.Enabled := False;   { 키보드 이동에서도 건너뛴다 }
  UpdateContentSize;
end;

function TCustomListBox.AddSeparator: TListItem;
begin
  Result := FItems.Add;
  Result.IsSeparator := True;
  UpdateContentSize;
end;

function TCustomListBox.AddItem(const ACaption, AValue: string; const AIconName: string): TListItem;
begin
  Result := Add(ACaption, AIconName);
  Result.Value := AValue;
end;

{$REGION 'TListBoxStrings'}
constructor TListBoxStrings.Create(AOwner: TCustomListBox);
begin
  inherited Create;

  FOwner := AOwner;
end;

function TListBoxStrings.Get(AIndex: Integer): string;
begin
  { 가상 목록의 줄은 앱에게 묻는다. 없는 번호는 컬렉션이 예외로 답한다 }
  Result := if FOwner.VirtualMode and (AIndex >= 0) and (AIndex < FOwner.ItemCount) then
    FOwner.ItemAt(AIndex).Caption else FOwner.Items[AIndex].Caption;
end;

function TListBoxStrings.GetCount: Integer;
begin
  Result := FOwner.ItemCount;
end;

function TListBoxStrings.GetObject(AIndex: Integer): TObject;
begin
  Result := if FOwner.VirtualMode and (AIndex >= 0) and (AIndex < FOwner.ItemCount) then
    FOwner.ItemObject(AIndex) else FOwner.Items[AIndex].Data;
end;

procedure TListBoxStrings.Put(AIndex: Integer; const AValue: string);
begin
  FOwner.Items[AIndex].Caption := AValue;
end;

procedure TListBoxStrings.PutObject(AIndex: Integer; AValue: TObject);
begin
  FOwner.Items[AIndex].Data := AValue;
end;

procedure TListBoxStrings.SetUpdateState(AUpdating: Boolean);
begin
  if AUpdating then
  begin
    FOwner.Items.BeginUpdate;
  end
  else
  begin
    FOwner.Items.EndUpdate;
    FOwner.Invalidate;
  end;
end;

procedure TListBoxStrings.Clear;
begin
  FOwner.Items.Clear;
  if FOwner.VirtualMode then
  begin
    FOwner.VirtualCount := 0;
  end;

  FOwner.Invalidate;
end;

procedure TListBoxStrings.Delete(AIndex: Integer);
begin
  FOwner.RemoveItemAt(AIndex);
end;

function TListBoxStrings.Add(const AValue: string): Integer;
begin
  { 넣어도 보이지 않는다 — 조용히 받지 않는다 }
  if not FOwner.CanModifyItems then
  begin
    raise EInvalidOperation.Create(SListBoxVirtualItems);
  end;

  Result := FOwner.Items.Add(AValue).Index;
  FOwner.Invalidate;
end;

procedure TListBoxStrings.Insert(AIndex: Integer; const AValue: string);
begin
  if not FOwner.CanModifyItems then
  begin
    raise EInvalidOperation.Create(SListBoxVirtualItems);
  end;

  FOwner.InsertItemAt(AIndex, AValue);
end;
{$ENDREGION}

function TCustomListBox.Strings: TStrings;
begin
  if not Assigned(FStrings) then
  begin
    FStrings := TListBoxStrings.Create(Self);
  end;

  Result := FStrings;
end;

function TCustomListBox.GetSelected(AIndex: Integer): Boolean;
begin
  if (AIndex < 0) or (AIndex >= ItemCount) then
  begin
    Exit(False);
  end;

  { 단일 선택에서는 SelectedIndex 가 곧 선택이다 — 두 축을 따로 두면 어긋난다. }
  if not FMultiSelect then
  begin
    Exit(AIndex = CurrentRow);
  end;

  Result := ItemAt(AIndex).Selected;
end;

function TCustomListBox.ItemCount: Integer;
begin
  if VirtualMode then
  begin
    Result := FVirtualCount;
  end
  else
  begin
    Result := FItems.Count;
  end;
end;

function TCustomListBox.ItemAt(AIndex: Integer): TListItem;
begin
  if not VirtualMode then
  begin
    { 보통 모드 — FItems 를 그대로 쓴다. }
    if (AIndex >= 0) and (AIndex < FItems.Count) then
    begin
      Exit(FItems[AIndex]);
    end;
  end;

  { 가상 모드(또는 범위 밖) — 재사용 객체를 비우고 이벤트에 묻는다.
    주의: 비우지 않으면 이벤트가 채우지 않은 값에 <b>직전 줄의 것</b>이 남는다. }
  if FScratchItem = nil then
  begin
    FScratchItem := TListItem.Create(nil);
  end;

  FScratchItem.Caption := '';
  FScratchItem.Description := '';
  FScratchItem.HasValue := False;
  FScratchItem.ImageIndex := -1;
  FScratchItem.IconName := '';
  FScratchItem.IsSeparator := False;
  FScratchItem.IsGroupHeader := False;
  FScratchItem.Enabled := True;
  FScratchItem.Locked := False;
  FScratchItem.Height := 0;
  FScratchItem.Data := nil;

  { 선택·체크는 컨트롤이 들고 있는 값이다 — 이벤트가 덮어써도 다음 호출에 다시 세운다. }
  FScratchItem.Selected := (AIndex >= 0) and (AIndex <= High(FVirtSelected)) and FVirtSelected[AIndex];
  FScratchItem.Checked := (AIndex >= 0) and (AIndex <= High(FVirtChecked)) and FVirtChecked[AIndex];

  if (AIndex >= 0) and (AIndex < FVirtualCount) and Assigned(FOnData) then
  begin
    var LText := '';
    FOnData(Self, AIndex, LText);
    FScratchItem.Caption := LText;
  end;

  if (AIndex >= 0) and (AIndex < FVirtualCount) and Assigned(FOnGetItem) then
  begin
    FOnGetItem(Self, AIndex, FScratchItem);

    { 이벤트가 실수로 바꿔도 컨트롤이 보관한 값이 이긴다 — 선택 상태의 진실원본은 하나다. }
    FScratchItem.Selected := (AIndex <= High(FVirtSelected)) and FVirtSelected[AIndex];
    FScratchItem.Checked := (AIndex <= High(FVirtChecked)) and FVirtChecked[AIndex];
  end;

  Result := FScratchItem;
end;

function TCustomListBox.VirtualMode: Boolean;
begin
  Result := (FVirtualCount > 0) or (FStyle in [lbVirtual, lbVirtualOwnerDraw]);
end;

function TCustomListBox.OnlyTexts: Boolean;
begin
  Result := VirtualMode and not Assigned(FOnGetItem);
end;

function TCustomListBox.OwnerDrawStyle: Boolean;
begin
  Result := FStyle in [lbOwnerDrawFixed, lbOwnerDrawVariable, lbVirtualOwnerDraw];
end;

procedure TCustomListBox.SetStyle(AValue: TListBoxStyle);
begin
  if FStyle = AValue then
  begin
    Exit;
  end;

  var LWasVirtual := FStyle in [lbVirtual, lbVirtualOwnerDraw];
  FStyle := AValue;
  if LWasVirtual <> (FStyle in [lbVirtual, lbVirtualOwnerDraw]) then
  begin
    if LWasVirtual then
    begin
      VirtualCount := 0;
    end;

    { 다른 목록이 보인다 — 번호가 남으면 남의 줄을 가리킨다 }
    if (FVirtualCount = 0) and not (csLoading in ComponentState) then
    begin
      CurrentRow := -1;
      AnchorRow := -1;
    end;
  end;

  UpdateContentSize;
  Invalidate;
end;

procedure TCustomListBox.SetCount(AValue: Integer);
begin
  if AValue = FVirtualCount then
  begin
    if VirtualMode then
    begin
      VirtualItemsChanged;
      Exit;
    end;
  end;

  if not SetVirtualItemCount(AValue) then
  begin
    raise EInvalidOperation.Create(SListBoxCountNotVirtual);
  end;
end;

procedure TCustomListBox.SetOnDrawItem(const AValue: TDrawItemEvent);
begin
  FOnDrawItem := AValue;
  Invalidate;
end;

procedure TCustomListBox.SetOnMeasureItem(const AValue: TMeasureItemEvent);
begin
  FOnMeasureItem := AValue;
  UpdateContentSize;
end;

function TCustomListBox.DataFind(const AText: string): Integer;
begin
  Result := FOnDataFind(Self, AText);
  if (Result < 0) or (Result >= ItemCount) then
  begin
    Result := -1;
  end;
end;

function TCustomListBox.ItemObject(AIndex: Integer): TObject;
begin
  Result := ItemAt(AIndex).Data;
  if VirtualMode and Assigned(FOnDataObject) and (AIndex >= 0) and (AIndex < FVirtualCount) then
  begin
    FOnDataObject(Self, AIndex, Result);
  end;
end;

procedure TCustomListBox.DrawItem(AIndex: Integer; ARect: TRect; AState: TOwnerDrawState);
begin
  if Assigned(FOnDrawItem) then
  begin
    FOnDrawItem(Self, AIndex, ARect, AState);
    Exit;
  end;

  Canvas.FillRect(ARect);
  if (AIndex >= 0) and (AIndex < ItemCount) then
  begin
    Canvas.TextOut(ARect.Left + 2, ARect.Top, ItemAt(AIndex).Caption);
  end;
end;

procedure TCustomListBox.MeasureItem(AIndex: Integer; var AHeight: Integer);
begin
  if Assigned(FOnMeasureItem) then
  begin
    FOnMeasureItem(Self, AIndex, AHeight);
  end;
end;

procedure TCustomListBox.SetItemSelected(AIndex: Integer; AValue: Boolean);
begin
  if VirtualMode then
  begin
    if (AIndex >= 0) and (AIndex <= High(FVirtSelected)) then
    begin
      FVirtSelected[AIndex] := AValue;
    end;

    Exit;
  end;

  if (AIndex >= 0) and (AIndex < FItems.Count) then
  begin
    FItems[AIndex].Selected := AValue;
  end;
end;

procedure TCustomListBox.SetItemChecked(AIndex: Integer; AValue: Boolean);
begin
  if VirtualMode then
  begin
    if (AIndex >= 0) and (AIndex <= High(FVirtChecked)) then
    begin
      FVirtChecked[AIndex] := AValue;
    end;

    Exit;
  end;

  if (AIndex >= 0) and (AIndex < FItems.Count) then
  begin
    FItems[AIndex].Checked := AValue;
  end;
end;

procedure TCustomListBox.VirtualItemsChanged;
begin
  FItemTopsValid := False;
  UpdateContentSize;
  Invalidate;
end;

procedure TCustomListBox.SetVirtualCount(AValue: Integer);
begin
  if AValue < 0 then
  begin
    AValue := 0;
  end;

  if FVirtualCount = AValue then
  begin
    Exit;
  end;

  FVirtualCount := AValue;
  FItemTopsValid := False;

  { 상태 배열을 새 길이에 맞춘다 — 줄이면 뒤쪽 상태는 버려진다(문서에 적어 둔 그대로). }
  SetLength(FVirtSelected, FVirtualCount);
  SetLength(FVirtChecked, FVirtualCount);

  CurrentRow := -1;
  UpdateContentSize;
  Invalidate;
end;

function TCustomListBox.PreparePrint(const APage: TPrintPageInfo): Integer;
const
  PRINT_ROW_H = 18;   { 인쇄 줄 높이(논리 단위) — 화면 DPI 와 무관하게 종이 기준 }
begin
  FPrintRowsPerPage := 0;

  if APage.ContentRect.Height <= 0 then
  begin
    Exit(0);
  end;

  FPrintRowsPerPage := Trunc(APage.ContentRect.Height / PRINT_ROW_H);
  if (FPrintRowsPerPage <= 0) or (ItemCount = 0) then
  begin
    Exit(0);
  end;

  Result := (ItemCount + FPrintRowsPerPage - 1) div FPrintRowsPerPage;
end;

procedure TCustomListBox.PrintPage(ACanvas: TCanvasBase; const APage: TPrintPageInfo);
const
  PRINT_ROW_H = 18;
  PRINT_FONT_PT = 9;
begin
  if FPrintRowsPerPage <= 0 then
  begin
    Exit;
  end;

  ACanvas.SetFont(Font.Name, PRINT_FONT_PT);

  var LFirst := (APage.PageIndex - 1) * FPrintRowsPerPage;
  var LLast := LFirst + FPrintRowsPerPage - 1;
  if LLast >= ItemCount then
  begin
    LLast := ItemCount - 1;
  end;

  var LY := APage.ContentRect.Top;
  for var I := LFirst to LLast do
  begin
    var LItem := ItemAt(I);

    { 구분선은 글자가 없으므로 선으로 그린다 — 빈 줄만 남으면 목록이 끊긴 것처럼 보인다. }
    if LItem.IsSeparator then
    begin
      ACanvas.DrawLine(APage.ContentRect.Left, LY + PRINT_ROW_H / 2,
        APage.ContentRect.Right, LY + PRINT_ROW_H / 2, TColorArgb.FromColor(clGray), 0.5);
    end
    else
    begin
      var LText := LItem.Caption;
      if FShowCheckBoxes then
      begin
        if LItem.Checked then
        begin
          LText := '[v] ' + LText;
        end
        else
        begin
          LText := '[ ] ' + LText;
        end;
      end;

      ACanvas.DrawText(LText, APage.ContentRect.Left, LY, TColorArgb.FromColor(clBlack));
    end;

    LY := LY + PRINT_ROW_H;
  end;
end;

function TCustomListBox.CanModifyItems: Boolean;
begin
  { 가상 모드는 항목을 앱이 들고 있다 — 컨트롤이 지우거나 옮길 수 없다. }
  Result := not VirtualMode;
end;

procedure TCustomListBox.SelectAll;
begin
  if not FMultiSelect then
  begin
    Exit;
  end;

  { 주의: TListItems 에는 타입이 실린 열거자가 없다(TCollection 기본 열거자는 TCollectionItem
    을 준다) — 인덱스로 돈다. }
  for var I := 0 to ItemCount - 1 do
  begin
    { 구분선은 고를 수 있는 항목이 아니다 — 선택 집합에 넣으면 지우기·복사 같은 조작이
      선만 그어진 빈 줄까지 대상으로 삼는다. }
    SetItemSelected(I, not ItemAt(I).IsSeparator);
  end;

  Invalidate;
end;

procedure TCustomListBox.ClearSelection;
begin
  for var I := 0 to ItemCount - 1 do
  begin
    SetItemSelected(I, False);
  end;

  Invalidate;
end;

procedure TCustomListBox.SetSelected(AIndex: Integer; AValue: Boolean);
begin
  if (AIndex < 0) or (AIndex >= ItemCount) then
  begin
    Exit;
  end;

  { 주의: <b>필드가 아니라 프로퍼티를 지난다.</b> <c>CurrentRow</c> 에 바로 쓰면
    <see cref="SelectedIndex"/> 세터가 하는 일(보이는 데까지 끌어오기·다시 그리기)을 통째로
    건너뛰어, 같은 「고르기」인데 어느 길로 들어오느냐에 따라 결과가 달라진다. }
  if not FMultiSelect then
  begin
    if AValue then
    begin
      SelectedIndex := AIndex;
    end
    else
    if CurrentRow = AIndex then
    begin
      SelectedIndex := -1;
    end;

    Exit;
  end;

  SetItemSelected(AIndex, AValue);

  { 여럿 고르는 중에도 <b>커서 행</b>은 방금 켠 것으로 옮긴다 — 글쇠가 이어서 움직일 자리다. }
  if AValue then
  begin
    SelectedIndex := AIndex;
  end;

  { 주의: <c>Invalidate</c> 는 여기 남는다 — 위 세터는 커서 행이 그대로면 일찍 나가는데,
    <b>항목의 선택 표시</b>는 그와 무관하게 바뀌었다(끄는 경우가 늘 그렇다). }
  Invalidate;
end;

procedure TCustomListBox.SetMultiSelect(AValue: Boolean);
begin
  if FMultiSelect = AValue then
  begin
    Exit;
  end;

  FMultiSelect := AValue;

  { 주의: 끄면 선택을 하나로 정리한다 — 여럿 켜진 채로 두면 화면과 SelectedIndex 가 어긋난다. }
  if not FMultiSelect then
  begin
    for var I := 0 to ItemCount - 1 do
    begin
      SetItemSelected(I, I = CurrentRow);
    end;
  end;

  Invalidate;
end;

function TCustomListBox.SelectedCount: Integer;
begin
  if not FMultiSelect then
  begin
    if (CurrentRow >= 0) and (CurrentRow < ItemCount) then
    begin
      Exit(1);
    end;

    Exit(0);
  end;

  Result := 0;
  for var I := 0 to ItemCount - 1 do
  begin
    if ItemAt(I).Selected then
    begin
      Inc(Result);
    end;
  end;
end;

function TCustomListBox.DeleteSelected: Integer;
begin
  Result := 0;

  { 가상 모드는 지울 대상이 없다 — 0 을 돌려주어 호출자가 알 수 있게 한다. }
  if not CanModifyItems then
  begin
    Exit;
  end;

  { 주의: 뒤에서부터 — 앞에서 지우면 남은 것의 인덱스가 밀린다. }
  for var I := ItemCount - 1 downto 0 do
  begin
    if GetSelected(I) then
    begin
      FItems.Delete(I);
      Inc(Result);
    end;
  end;

  if Result > 0 then
  begin
    CurrentRow := -1;
    Invalidate;
  end;
end;

function TCustomListBox.DeleteAndSelectNext: Integer;
begin
  { a virtual list has no items of its own to delete }
  if not CanModifyItems then
    Exit(0);

  var First := 0;
  while (First < ItemCount) and not GetSelected(First) do
    Inc(First);
  if First = ItemCount then
    Exit(0);

  { the item that will be chosen, found while the numbers still are what they were }
  var Neighbour: TListItem := nil;
  for var I := First + 1 to ItemCount - 1 do
    if IsPickable(I) and not GetSelected(I) then
    begin
      Neighbour := FItems[I];
      Break;
    end;
  if Neighbour = nil then
    for var I := First - 1 downto 0 do
      if IsPickable(I) then
      begin
        Neighbour := FItems[I];
        Break;
      end;

  Result := DeleteSelected;
  if Neighbour = nil then
    Exit;

  SetSelectedIndex(Neighbour.Index);
  if FMultiSelect then
  begin
    Neighbour.Selected := True;
    AnchorRow := Neighbour.Index;
  end;
end;

procedure TCustomListBox.LoadFromJson(const AJson, ANameKey, AValueKey, AIconKey: string);
begin
  ReplaceItems(ParseListItems(AJson, ANameKey, AValueKey, AIconKey));
end;

procedure TCustomListBox.LoadFromJson(AItems: TJsonArray; const ANameKey, AValueKey, AIconKey: string);
begin
  ReplaceItems(ParseListItems(AItems, ANameKey, AValueKey, AIconKey));
end;

procedure TCustomListBox.ReplaceItems(const AItems: TJsonListItems);

  { AItem in the new list; -1 when it is gone. APlain: no item had a value, the captions stand for them }
  function PlaceOf(AReloaded: TReloadedItems; const AItem: TJsonListItem; APlain: Boolean): Integer;
  begin
    Result := if APlain then AReloaded.FindPlain(AItem.Caption) else AReloaded.Find(AItem.Caption, AItem.Value);
  end;

  function Remember(AItem: TListItem): TJsonListItem;
  begin
    Result.Caption := AItem.Caption;
    Result.Value := AItem.Value;
    Result.IconName := '';
  end;

begin
  if not CanModifyItems then
    raise EInvalidOperation.Create(SListBoxVirtualItems);

  var Plain := True;
  var ChosenItems := autofree TList<TJsonListItem>.Create;
  var CheckedItems := autofree TList<TJsonListItem>.Create;
  for var I := 0 to FItems.Count - 1 do
  begin
    var ListItem := FItems[I];
    if ListItem.IsSeparator or ListItem.IsGroupHeader then
      Continue;
    if ListItem.Value <> '' then
      Plain := False;
    if ListItem.Selected then
      ChosenItems.Add(Remember(ListItem));
    if ListItem.Checked then
      CheckedItems.Add(Remember(ListItem));
  end;
  var OldIndex := CurrentRow;
  var Current: TJsonListItem;
  if OldIndex >= FItems.Count then
    OldIndex := -1;
  if OldIndex >= 0 then
    Current := Remember(FItems[OldIndex]);

  FItems.BeginUpdate;
  try
    CurrentRow := -1;
    AnchorRow := -1;
    FHoverIndex := -1;
    ChangeHotPart(NO_PART);
    FItems.Clear;
    { sorted once at the end, not at every item }
    var WasSorted := FSorted;
    FSorted := False;
    try
      for var I := 0 to High(AItems) do
        FItems.Add(AItems[I].Caption, AItems[I].IconName).Value := AItems[I].Value;
    finally
      FSorted := WasSorted;
    end;
    if FSorted then
      SortItems;

    if (OldIndex >= 0) or (ChosenItems.Count > 0) or (CheckedItems.Count > 0) then
    begin
      var Reloaded := autofree TReloadedItems.Create;
      for var I := 0 to FItems.Count - 1 do
        Reloaded.Add(FItems[I].Caption, FItems[I].Value);
      if OldIndex >= 0 then
        CurrentRow := PlaceOf(Reloaded, Current, Plain);
      for var I := 0 to ChosenItems.Count - 1 do
      begin
        var Place := PlaceOf(Reloaded, ChosenItems[I], Plain);
        if Place >= 0 then
          FItems[Place].Selected := True;
      end;
      for var I := 0 to CheckedItems.Count - 1 do
      begin
        var Place := PlaceOf(Reloaded, CheckedItems[I], Plain);
        if Place >= 0 then
          FItems[Place].Checked := True;
      end;
    end;
  finally
    FItems.EndUpdate;
  end;

  { the chosen item has moved: shown, as SelectedIndex shows it }
  if (CurrentRow >= 0) and (CurrentRow <> OldIndex) and not (csLoading in ComponentState) then
    EnsureItemVisible(CurrentRow);
  ItemsReloaded;
end;

procedure TCustomListBox.ItemsReloaded;
begin
end;

function TCustomListBox.GetSelectedValue: string;
begin
  Result := '';
  if (CurrentRow >= 0) and (CurrentRow < ItemCount) then
  begin
    Result := ItemAt(CurrentRow).StoredValue;
  end;
end;

procedure TCustomListBox.SetSelectedValue(const AValue: string);
begin
  { 없는 값을 주면 선택을 푼다 — 엉뚱한 항목이 선택된 채로 남는 것보다 낫다. }
  SelectedIndex := IndexOfValue(AValue);
end;

function TCustomListBox.IndexOfValue(const AValue: string): Integer;
begin
  Result := FindItemValue(ItemCount, AValue,
    function(AIndex: Integer; out AItemValue: string): Boolean
    begin
      var LItem := ItemAt(AIndex);
      Result := not LItem.IsSeparator and not LItem.IsGroupHeader;
      if Result then
        AItemValue := LItem.StoredValue;
    end);
end;

function TCustomListBox.IndexOfNullValue: Integer;
begin
  Result := FindItemValue(ItemCount, '',
    function(AIndex: Integer; out AItemValue: string): Boolean
    begin
      var LItem := ItemAt(AIndex);
      Result := LItem.HasValue and not LItem.IsSeparator and not LItem.IsGroupHeader;
      if Result then
        AItemValue := LItem.Value;
    end);
end;

procedure TCustomListBox.AutoSize;
const
  MAX_ITEMS = 15;
begin
  if csDestroying in ComponentState then
  begin
    Exit;
  end;

  { 처음 MAX_ITEMS 개 항목의 누적 높이(구분선은 얇게) }
  var LCount := Min(ItemCount, MAX_ITEMS);
  var LH := 0;
  for var I := 0 to LCount - 1 do
  begin
    LH := LH + ItemHeightAt(I);
  end;

  if LH < FItemHeight then
  begin
    LH := FItemHeight;
  end;

  { 머리글·바닥글은 뷰포트를 먹으므로 높이에 더한다 — 안 더하면 그 띠가 마지막 줄을 가린다. }
  Height := LH + EffectiveHeaderHeight + EffectiveFooterHeight + MulDiv(2, CurrentPPI, 96);
end;

procedure TCustomListBox.ChangeScale(M, D: Integer; isDpiChange: Boolean);
begin
  { 물리 픽셀로 보관하는 행 높이/아이콘 크기를 새 배율에 맞게 재계산 }
  FIconSize := MulDiv(FIconSize, M, D);
  FItemHeight := MulDiv(FItemHeight, M, D);
  FScrollWidth := MulDiv(FScrollWidth, M, D);
  inherited;
end;

procedure TCustomListBox.Clear;
begin
  FItems.Clear;
  if FStyle in [lbVirtual, lbVirtualOwnerDraw] then
  begin
    VirtualCount := 0;
  end;

  FHoverIndex := -1;
  ChangeHotPart(NO_PART);
  CurrentRow := -1;
  ScrollTop := 0;
  UpdateContentSize;
  Invalidate;
end;

procedure TCustomListBox.CMMouseLeave(var AMsg: TMessage);
begin
  inherited;

  if FHoverIndex >= 0 then
  begin
    FHoverIndex := -1;
    ChangeHotPart(NO_PART);
    Invalidate;
  end;

  { 머리글 호버도 함께 푼다 — 마우스가 나갔는데 버튼이 눌린 듯 남아 있으면 안 된다. }
  if (FHoverButton >= 0) or FHoverHeader then
  begin
    FHoverButton := -1;
    FHoverHeader := False;
    Invalidate;
  end;
end;

procedure TCustomListBox.EnsureItemVisible(AIndex: Integer);
begin
  if (AIndex < 0) or (AIndex >= ItemCount) then
  begin
    Exit;
  end;

  { 주의: 부모 창이 없으면 굴릴 창도 없다 — 아래 ClientHeight 가 핸들을 요구해 「no parent window」
    로 죽는다. 표준 TListBox 처럼 부모 없이도 항목·선택을 다룰 수 있어야 한다(선택 세터가 이 길을 탄다). }
  if not HandleAllocated and (not Assigned(Parent)) and (ParentWindow = 0) then
  begin
    Exit;
  end;

  if InColumns then
  begin
    { 늘어난 폭을 먼저 알린다 — 알리지 않은 자리로는 굴러가지 않는다 }
    EnsureItemTops;
    var LCell := ItemClientRect(AIndex);
    if LCell.Left < 0 then
    begin
      ScrollLeft := ScrollLeft + LCell.Left;
    end
    else
    if LCell.Right > ColumnArea.X then
    begin
      ScrollLeft := ScrollLeft + LCell.Right - ColumnArea.X;
    end;

    Exit;
  end;

  var LTop := 0;
  for var I := 0 to AIndex - 1 do
  begin
    LTop := LTop + ItemHeightAt(I);
  end;

  var LBottom := LTop + ItemHeightAt(AIndex);

  { 항목이 실제로 보이는 창은 머리글과 바닥글 사이다 — 그만큼 좁은 창으로 재지 않으면
    맨 아래 항목이 늘 띠 뒤에 절반쯤 숨는다. }
  var LView := ScrollViewportRect.Height;

  if LTop < ScrollTop then
  begin
    ScrollTop := LTop;
  end
  else
  if LBottom > ScrollTop + LView then
  begin
    ScrollTop := LBottom - LView;
  end;
end;

function TCustomListBox.DeleteButtonRect(AIndex: Integer): TRect;
begin
  Result := TRect.Empty;

  { 주의: CanModifyItems 를 함께 본다 — 가상 모드에서 단추만 그려 두면 누르는 순간 터진다. }
  if not (FShowDeleteButton and CanModifyItems) then
  begin
    Exit;
  end;

  if (AIndex < 0) or (AIndex >= ItemCount) or (ItemAt(AIndex).IsSeparator or ItemAt(AIndex).IsGroupHeader) then
  begin
    Exit;
  end;

  { 주의: 행 위치는 ItemClientRect 한 곳에서만 구한다 — 여기서 AIndex * FItemHeight 로 따로
    셈하면 설명이 붙어 높이가 다른 행이나 머리글이 켜진 목록에서 버튼만 딴 자리에 놓인다. }
  var LTop := ItemClientRect(AIndex).Top;
  var LSize := MulDiv(14, CurrentPPI, 96);
  var LPad := MulDiv(FTextPadding, CurrentPPI, 96);

  { 스크롤바가 보이면 그 안쪽에 둔다 — 겹치면 버튼을 누를 수 없다. }
  var LRight := RowRight(AIndex) - LPad;

  Result := Rect(LRight - LSize, LTop + (FItemHeight - LSize) div 2,
    LRight, LTop + (FItemHeight + LSize) div 2);
end;

function TCustomListBox.GetContentHeight: Integer;
begin
  if InColumns then
  begin
    Exit(System.Math.Min(ColumnRows * FItemHeight, ColumnArea.Y));
  end;

  { 주의: 항목 높이만 센다 — 머리글·바닥글은 ScrollViewportRect 가 이미 뷰포트에서 덜어 냈다.
    여기서 또 더하면 두 번 세는 셈이라 끝까지 내려도 빈 자리가 남는다. }
  if EnsureItemTops then
  begin
    Exit(FItemTops[High(FItemTops)]);
  end;

  Result := 0;

  for var I := 0 to ItemCount - 1 do
  begin
    Result := Result + ItemHeightAt(I);
  end;
end;

function TCustomListBox.HeightForLines(ACount: Integer): Integer;
begin
  Result := EffectiveHeaderHeight + ACount * FItemHeight + EffectiveFooterHeight + 2;
end;

function TCustomListBox.UsualLines: Integer;
begin
  Result := 6;
end;

function TCustomListBox.EffectiveHeaderHeight: Integer;
begin
  if FShowHeader then
  begin
    { 주의: 공통 상수 — 머리글을 가진 컨트롤끼리 높이가 어긋나면 나란히 놨을 때 바로 티가 난다. }
    Result := MulDiv(HEADER_HEIGHT, CurrentPPI, 96);
  end
  else
  begin
    Result := 0;
  end;
end;

function TCustomListBox.EffectiveFooterHeight: Integer;
begin
  if FShowFooter then
  begin
    Result := MulDiv(HEADER_HEIGHT, CurrentPPI, 96);
  end
  else
  begin
    Result := 0;
  end;
end;

function TCustomListBox.ContentTop: Integer;
begin
  Result := EffectiveHeaderHeight - ScrollTop;
end;

function TCustomListBox.ContentBottom: Integer;
begin
  Result := ClientHeight - EffectiveFooterHeight;
end;

function TCustomListBox.ScrollViewportRect: TRect;
begin
  Result := Rect(0, EffectiveHeaderHeight, ClientWidth, ContentBottom);

  { 오버레이가 아니면 세로 바가 <b>자기 자리</b>를 차지한다 — 그 폭만큼 항목 영역을
    좁혀 글자가 바 밑으로 들어가지 않게 한다. 넘치지 않아 바가 없을 때는 좁히지
    않으므로 빈 홈이 남지 않는다. }
  if (not FScrollBarOverlay) and HasVScroll then
  begin
    Dec(Result.Right, EffectiveScrollBarWidth);
  end;

  { 가로 바도 같다 — 두면 마지막 항목이 바 밑에 남는다 }
  if (not FScrollBarOverlay) and (ContentExtent > 0) and HasHScroll then
  begin
    Dec(Result.Bottom, EffectiveScrollBarWidth);
  end;
end;

function TCustomListBox.ScrollBarBoundsRect: TRect;
begin
  { 바는 늘 가장자리에 붙는다(머리글·바닥글 사이). 뷰포트를 좁히는 것과 바를 어디에
    그리는지는 별개다 — 베이스가 두 사각형을 따로 두는 이유가 이것이다. }
  Result := Rect(0, EffectiveHeaderHeight, ClientWidth, ContentBottom);
end;

procedure TCustomListBox.SetScrollBarOverlay(const AValue: Boolean);
begin
  if FScrollBarOverlay = AValue then
  begin
    Exit;
  end;

  FScrollBarOverlay := AValue;

  // 주의: 자리를 비워 둔 띠에서 바를 숨기면 빈 홈만 남는다 — TTreeView.SetScrollBarOverlay 와 같은 짝.
  ScrollBarAutoHide := AValue;
  UpdateContentSize;   { 뷰포트 폭이 달라졌으니 스크롤 범위를 다시 잡는다 }
  Invalidate;
end;

procedure TCustomListBox.SetShowFooter(const AValue: Boolean);
begin
  if FShowFooter = AValue then
  begin
    Exit;
  end;

  FShowFooter := AValue;
  UpdateContentSize;   { 바닥글도 뷰포트를 먹으므로 스크롤 범위가 그만큼 늘어난다 }
  Invalidate;
end;

function TCustomListBox.CheckableCount: Integer;
begin
  // 보통 모드는 컬렉션이 유지하는 값. 가상 모드는 구분선 여부를 이벤트가 정하므로 센다.
  if not VirtualMode then
  begin
    Exit(FItems.FCheckableCount);
  end;

  if OnlyTexts then
  begin
    Exit(ItemCount);
  end;

  // 바닥글이 그릴 때마다 묻는다 — 누적 높이와 같은 주기로 한 번만 센다(HasAnyIcon 의 주의 참조).
  EnsureItemTops;
  if FVirtCheckableValid then
  begin
    Exit(FVirtCheckable);
  end;

  Result := 0;
  for var I := 0 to ItemCount - 1 do
  begin
    var LItem := ItemAt(I);
    if not (LItem.IsSeparator or LItem.IsGroupHeader) then
    begin
      Inc(Result);
    end;
  end;

  FVirtCheckable := Result;
  FVirtCheckableValid := True;
end;

function TCustomListBox.FooterCountText: string;
begin
  { 체크를 쓰는 목록이면 고른 수가 궁금하고, 아니면 몇 개인지가 궁금하다. }
  if FShowCheckBoxes then
  begin
    Result := Format(SLangDef('listbox.footer.selected', '선택 %d / %d'),
      [CheckedCount, CheckableCount]);
  end
  else
  begin
    Result := Format(SLangDef('listbox.footer.count', '항목 %d개'), [CheckableCount]);
  end;
end;

function TCustomListBox.HeaderRect: TRect;
begin
  Result := Rect(0, 0, ClientWidth, EffectiveHeaderHeight);
end;

procedure TCustomListBox.SetHeaderButtons(AValue: TStringList);
begin
  { 주의: 컬렉션 프로퍼티는 참조를 갈아끼우지 않고 Assign 한다 — 대입하면 소유자가 둘이 되어
    이중 해제가 난다. }
  FHeaderButtons.Assign(AValue);
  Invalidate;
end;

procedure TCustomListBox.SetShowHeader(const AValue: Boolean);
begin
  if FShowHeader = AValue then
  begin
    Exit;
  end;

  FShowHeader := AValue;
  UpdateContentSize;   { 머리글이 뷰포트를 먹으므로 스크롤 범위가 그만큼 늘어난다 }
  Invalidate;
end;

{ 머리글 오른쪽 사용자 버튼의 사각형. 오른쪽 끝에서부터 역순으로 배치한다. }
function TCustomListBox.HeaderButtonRect(AIndex: Integer): TRect;
begin
  Result := TRect.Empty;

  var LH := EffectiveHeaderHeight;
  if (LH = 0) or (AIndex < 0) or (AIndex >= FHeaderButtons.Count) then
  begin
    Exit;
  end;

  { 주의: 재는 폰트를 그리는 폰트와 맞춘다. 이 함수는 Paint 밖(마우스 판정)에서도 불리는데,
    그때 남아 있던 폰트로 재면 히트 영역이 화면의 버튼과 어긋난다. }
  D2D.SetFont(Font.Name, Font.Size);

  var LPad := MulDiv(FTextPadding, CurrentPPI, 96);
  var LVPad := MulDiv(3, CurrentPPI, 96);
  var LGap := MulDiv(4, CurrentPPI, 96);
  var LBtnPad := MulDiv(8, CurrentPPI, 96);

  { 오른쪽 끝에서 이 버튼 앞의 버튼들 폭만큼 밀어 놓는다. }
  var LRight := ClientWidth - LPad;

  for var I := FHeaderButtons.Count - 1 downto AIndex + 1 do
  begin
    LRight := LRight - (D2D.TextWidth(FHeaderButtons[I]) + LBtnPad * 2) - LGap;
  end;

  var LW := D2D.TextWidth(FHeaderButtons[AIndex]) + LBtnPad * 2;
  Result := Rect(LRight - LW, LVPad, LRight, LH - LVPad);
end;

function TCustomListBox.HeaderButtonAt(AX, AY: Integer): Integer;
begin
  Result := -1;

  if EffectiveHeaderHeight = 0 then
  begin
    Exit;
  end;

  for var I := 0 to FHeaderButtons.Count - 1 do
  begin
    if PtInRect(HeaderButtonRect(I), Point(AX, AY)) then
    begin
      Exit(I);
    end;
  end;
end;

{ 전부 / 일부 / 없음 을 3-상태 글리프로 옮긴다.
  주의: 셈의 분모는 <b>체크할 수 있는 항목</b>이다 — CheckAll 이 구분선·그룹 머리글을 건너뛰므로
  전체 개수로 재면 그 둘이 섞인 목록에서는 영영 '전부'에 닿지 못해 토글이 한쪽으로만 돈다. }
function TCustomListBox.HeaderCheckState: TCheckGlyphState;
begin
  var LTotal := CheckableCount;
  var LChecked := CheckedCount;

  if (LTotal = 0) or (LChecked = 0) then
  begin
    Result := cgsUnchecked;
  end
  else
  if LChecked = LTotal then
  begin
    Result := cgsChecked;
  end
  else
  begin
    Result := cgsIndeterminate;
  end;
end;

procedure TCustomListBox.ClickCheck;
begin
  { 재정의하는 쪽의 자리 }
end;

procedure TCustomListBox.ToggleAllFromHeader;
begin
  CheckAll(HeaderCheckState <> cgsChecked);

  { 사용자의 조작이므로 알린다. 항목 하나를 특정할 수 없으니 -1 을 넘긴다. }
  ClickCheck;
  if Assigned(FOnCheckClick) then
  begin
    FOnCheckClick(Self, -1);
  end;
end;

function TCustomListBox.CheckBoxWidth: Integer;
begin
  // 상자든 체크 표시든 왼쪽에 같은 폭의 자리를 낸다 — 둘은 그림만 다르다.
  // 스위치는 오른쪽에 놓이므로 왼쪽 자리를 내지 않는다(체크 표시를 함께 쓰는 경우만 뺀다).
  if not ((FShowCheckBoxes and (FCheckStyle = lcsCheckBox)) or FShowCheckMarks) then
  begin
    Exit(0);
  end;

  { 글리프 한 변 + 오른쪽 간격. 아이콘·텍스트가 이 폭만큼 밀린다. }
  Result := MulDiv(16 + CIconGapLogical, CurrentPPI, 96);
end;

function TCustomListBox.CheckedCount: Integer;
begin
  if not VirtualMode then
  begin
    Exit(FItems.FCheckedCount);
  end;

  Result := 0;
  for var I := 0 to High(FVirtChecked) do
  begin
    if FVirtChecked[I] then
    begin
      Inc(Result);
    end;
  end;
end;

procedure TCustomListBox.CheckAll(AChecked: Boolean);
begin
  for var I := 0 to ItemCount - 1 do
  begin
    if not (ItemAt(I).IsSeparator or ItemAt(I).IsGroupHeader) then
    begin
      SetItemChecked(I, AChecked);
    end;
  end;

  Invalidate;
end;

procedure TCustomListBox.ClearChecks;
begin
  for var I := 0 to ItemCount - 1 do
  begin
    SetItemChecked(I, False);
  end;

  Invalidate;
end;

procedure TCustomListBox.SetShowCheckMarks(const AValue: Boolean);
begin
  if FShowCheckMarks <> AValue then
  begin
    FShowCheckMarks := AValue;
    UpdateContentSize;
    Invalidate;
  end;
end;

procedure TCustomListBox.SetShowCheckBoxes(const AValue: Boolean);
begin
  if FShowCheckBoxes <> AValue then
  begin
    FShowCheckBoxes := AValue;
    Invalidate;
  end;
end;

procedure TCustomListBox.SetCheckStyle(const AValue: TListCheckStyle);
begin
  if FCheckStyle <> AValue then
  begin
    FCheckStyle := AValue;
    UpdateContentSize;
    Invalidate;
  end;
end;

function TCustomListBox.SwitchReserveWidth: Integer;
begin
  if not (FShowCheckBoxes and (FCheckStyle = lcsSwitch)) then
  begin
    Exit(0);
  end;

  Result := MulDiv(CSwitchWLogical + CIconGapLogical, CurrentPPI, 96);

  if FShowDeleteButton and CanModifyItems then
  begin
    Result := Result + MulDiv(14 + CIconGapLogical, CurrentPPI, 96);
  end;
end;

function TCustomListBox.SwitchRect(AIndex: Integer): TRect;
begin
  Result := TRect.Empty;

  if not (FShowCheckBoxes and (FCheckStyle = lcsSwitch)) then
  begin
    Exit;
  end;

  if (AIndex < 0) or (AIndex >= ItemCount) or ItemAt(AIndex).IsSeparator or ItemAt(AIndex).IsGroupHeader then
  begin
    Exit;
  end;

  var LW := MulDiv(CSwitchWLogical, CurrentPPI, 96);
  var LH := MulDiv(CSwitchHLogical, CurrentPPI, 96);
  var LTop := ItemClientRect(AIndex).Top;

  { 주의: 삭제(x) 단추와 같은 오른쪽 끝을 쓴다(DeleteButtonRect) — 둘 다 켜졌으면 x 가 바깥이다. }
  var LRight := RowRight(AIndex) - MulDiv(FTextPadding, CurrentPPI, 96);
  if FShowDeleteButton and CanModifyItems then
  begin
    LRight := LRight - MulDiv(14 + CIconGapLogical, CurrentPPI, 96);
  end;

  { 제목 줄 기준 세로 가운데 — 체크 상자·아이콘과 같은 규칙. }
  Result := Rect(LRight - LW, LTop + (FItemHeight - LH) div 2, LRight, LTop + (FItemHeight - LH) div 2 + LH);
end;

function TCustomListBox.GetTextLeft: Integer;
begin
  { 주의: 체크 상자 폭을 여기 한 곳에서 더한다 — 아이콘·텍스트·설명이 모두 이 값을 쓰므로
    한 줄만 고치면 셋이 함께 밀린다. }
  Result := MulDiv(FTextPadding, CurrentPPI, 96) + CheckBoxWidth;

  if HasAnyIcon then
  begin
    Result := Result + FIconSize + MulDiv(CIconGapLogical, CurrentPPI, 96);
  end;
end;

function TCustomListBox.HasAnyIcon: Boolean;
begin
  { 주의: Paint 가 매번 부른다 — 보통 모드는 결과를 캐시한다. 아이콘 없는 목록이면 매 그리기가
    전체 항목을 훑었다(호버 한 번에도). 항목이 바뀌면 UpdateContentSize, 이미지 리스트가
    바뀌면 ImagesLinkChanged 가 버린다.
    주의: 가상 모드도 캐시한다. 캐시하지 않으면 아이콘 없는 목록은 그릴 때마다 전 항목을 이벤트로 묻는다
    (항목 10만 개면 마우스를 한 번 움직일 때마다 10만 번). 가상 항목의 아이콘 유무가 달라지면 높이와 마찬가지로
    VirtualItemsChanged 로 알린다. 누적 높이를 다시 짤 때 이 캐시도 함께 버려진다.
    항목은 한 번만 꺼낸다(ItemAt 이 OnGetItem 을 부르므로 두 번 꺼내면 이벤트도 두 번 돈다). }
  if OnlyTexts then
  begin
    Exit(False);
  end;

  if VirtualMode then
  begin
    EnsureItemTops;
  end;

  if FHasIconValid then
  begin
    Exit(FHasIconCache);
  end;

  Result := False;
  for var I := 0 to ItemCount - 1 do
  begin
    var LItem := ItemAt(I);
    if ItemIcon(FImagesLink.Images, LItem.ImageIndex, LItem.IconName) <> nil then
    begin
      Result := True;
      Break;
    end;
  end;

  FHasIconCache := Result;
  FHasIconValid := True;
end;

procedure TCustomListBox.ImagesLinkChanged(ASender: TObject);
begin
  FHasIconValid := False;
end;

function TCustomListBox.ItemHeightAt(AIndex: Integer): Integer;
begin
  if (AIndex < 0) or (AIndex >= ItemCount) then
  begin
    Exit(FItemHeight);
  end;

  if OnlyTexts or FMeasuring or InColumns then
  begin
    Exit(FItemHeight);
  end;

  { 이미 물은 높이 — 그릴 때마다 줄마다 다시 묻지 않는다 }
  if (FStyle = lbOwnerDrawVariable) and FItemTopsValid and (Length(FItemTops) = ItemCount + 1) and
    (FItemTopsHeight = FItemHeight) and (FItemTopsPPI = CurrentPPI) then
  begin
    Exit(FItemTops[AIndex + 1] - FItemTops[AIndex]);
  end;

  { 가상 모드의 ItemAt 은 이벤트다 — 한 줄에 한 번만 묻는다 }
  var LItem := ItemAt(AIndex);

  { 항목이 자기 높이를 지정했으면 그것이 종류·설명보다 먼저다. }
  if LItem.Height > 0 then
  begin
    Exit(MulDiv(LItem.Height, CurrentPPI, 96));
  end;

  { 구분선만 얇다. 묶음 머리글은 글자가 있으니 보통 줄 높이다 — 구분선 높이로 두면 글자 위쪽이 잘린다.
    머리글은 캡션만 그리므로 설명이 있어도 한 줄이다. }
  if LItem.IsSeparator then
  begin
    Exit(MulDiv(CSeparatorHLogical, CurrentPPI, 96));
  end;

  if LItem.IsGroupHeader then
  begin
    Exit(FItemHeight);
  end;

  if FStyle = lbOwnerDrawVariable then
  begin
    var LHeight := MulDiv(FItemHeight, 96, CurrentPPI);
    { 핸들러가 항목의 자리를 물어도 다시 들어오지 않게 }
    FMeasuring := True;
    try
      MeasureItem(AIndex, LHeight);
    finally
      FMeasuring := False;
    end;

    Exit(MulDiv(Max(1, LHeight), CurrentPPI, 96));
  end;

  Result := FItemHeight;

  { 설명이 있는 항목만 그만큼 높아진다 — 목록이 항목마다 높이를 물어 누적하므로
    한 목록 안에 한 줄짜리와 여러 줄짜리가 섞여 있어도 된다. }
  if LItem.Description <> '' then
  begin
    Inc(Result, DescLineCount(LItem.Description) *
      MulDiv(CDescHeightLogical, CurrentPPI, 96));
  end;
end;

function TCustomListBox.DescLineCount(const ADesc: string): Integer;
begin
  if ADesc = '' then
  begin
    Exit(0);
  end;

  { 주의: <br> 만 센다 — HTML 에서 줄을 나누는 것은 그 태그뿐이고, 날 개행은 공백이 된다
    (Vcl.HtmlText 의 규칙). 그래서 높이 계산과 실제 렌더가 같은 셈을 쓴다. }
  { 받는 꼴은 <br> · <br/> · <br /> (대소문자 무관) 셋이다. ToLower+Replace 두 번은
    그릴 때마다 보이는 항목 수만큼 문자열을 셋씩 새로 만들어서, 제자리에서 훑는다. }
  Result := 1;
  var LLen := Length(ADesc);
  var LPos := Pos('<', ADesc);
  while (LPos > 0) and (LPos + 3 <= LLen) do
  begin
    if CharInSet(ADesc[LPos + 1], ['b', 'B']) and CharInSet(ADesc[LPos + 2], ['r', 'R']) then
    begin
      var LTail := LPos + 3;
      if (LTail <= LLen) and (ADesc[LTail] = ' ') then
      begin
        Inc(LTail);
        // ' ' 뒤에는 반드시 '/' 가 와야 한다 — '<br >' 는 원래 규칙에서도 세지 않았다.
        if (LTail > LLen) or (ADesc[LTail] <> '/') then
        begin
          LTail := 0;
        end;
      end;

      if (LTail > 0) and (LTail <= LLen) and (ADesc[LTail] = '/') then
      begin
        Inc(LTail);
      end;

      if (LTail > 0) and (LTail <= LLen) and (ADesc[LTail] = '>') then
      begin
        Inc(Result);
      end;
    end;

    LPos := Pos('<', ADesc, LPos + 1);
  end;
end;

function TCustomListBox.ItemAtY(AY: Integer): Integer;
begin
  { 주의: 머리글 위·바닥글 아래는 항목이 아니다 — 먼저 잘라내지 않으면 음수 콘텐츠 Y 가
    0번 항목으로 읽혀, 머리글을 눌렀을 때 첫 항목이 선택된다. }
  if (AY < EffectiveHeaderHeight) or (AY >= ContentBottom) then
  begin
    Exit(-1);
  end;

  if InColumns then
  begin
    Exit(ItemAtPoint(0, AY));
  end;

  { 화면 Y → 콘텐츠 Y 로 변환. 누적 높이로 항목 인덱스 산출. }
  var LContentY := AY - ContentTop;
  if EnsureItemTops then
  begin
    Exit(ItemIndexAtContentY(LContentY));
  end;

  var LAcc := 0;
  for var I := 0 to ItemCount - 1 do
  begin
    LAcc := LAcc + ItemHeightAt(I);
    if LContentY < LAcc then
    begin
      Exit(I);
    end;
  end;

  Result := -1;
end;

function TCustomListBox.ItemAtPos(const APos: TPoint; AExisting: Boolean): Integer;
begin
  if not PtInRect(ClientRect, APos) or (APos.Y < EffectiveHeaderHeight) then
  begin
    Exit(-1);
  end;

  Result := ItemAtPoint(APos.X, APos.Y);
  if (Result < 0) and not AExisting then
  begin
    Result := ItemCount;
  end;
end;

procedure TCustomListBox.SetTabWidth(AValue: Integer);
begin
  AValue := Max(0, AValue);
  if FTabWidth <> AValue then
  begin
    FTabWidth := AValue;
    Invalidate;
  end;
end;

procedure TCustomListBox.DrawTabbedText(const ARect: TRect; const AText: string; AColor: TColor; AAlpha: Single;
  AInset: Integer);
begin
  { 대화상자 단위: 글자 평균 폭의 1/4 — LB_SETTABSTOPS 와 같다 }
  const LETTERS = 'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz';
  var LStop := Max(1, FTabWidth * D2D.TextWidth(LETTERS) / (Length(LETTERS) * 4));

  var LAt: Double := 0;
  for var LPart in AText.Split([#9]) do
  begin
    var LRect := ARect;
    LRect.Left := LRect.Left + Round(LAt);
    if LRect.Width <= AInset then
    begin
      Break;
    end;

    if LPart <> '' then
    begin
      D2D.DrawTextRect(LRect, LPart, taLeftJustify, AColor, AAlpha, AInset);
    end;

    { 글이 끝난 자리 다음의 칸 }
    LAt := (Floor((LAt + D2D.TextWidth(LPart)) / LStop) + 1) * LStop;
  end;
end;

function TCustomListBox.ItemAtPoint(AX, AY: Integer): Integer;
begin
  if not InColumns then
  begin
    Exit(ItemAtY(AY));
  end;

  var LTop := EffectiveHeaderHeight;
  if (AX < 0) or (AX >= ColumnArea.X) or (AY < LTop) or (AY >= LTop + ColumnRows * FItemHeight) or (AY >= ContentBottom) then
  begin
    Exit(-1);
  end;

  Result := ((AX + ScrollLeft) div ColumnWidth) * ColumnRows + (AY - LTop) div FItemHeight;
  if Result >= ItemCount then
  begin
    Result := -1;
  end;
end;

function TCustomListBox.InColumns: Boolean;
begin
  Result := (FColumns > 0) and (FStyle <> lbOwnerDrawVariable) and (FItemHeight > 0);
end;

function TCustomListBox.ColumnArea: TPoint;
begin
  { 주의: 창을 만들 수 없는 동안 ClientWidth 를 물으면 「no parent window」다 — PushContentSize 와 같은 까닭 }
  if HandleAllocated or Assigned(Parent) or (ParentWindow <> 0) then
  begin
    Result := Point(ClientWidth, ContentBottom - EffectiveHeaderHeight);
  end
  else
  begin
    Result := Point(Width, Height - EffectiveHeaderHeight - EffectiveFooterHeight);
  end;

  { 주의: HasHScroll 을 묻지 않는다 — 그 답이 내용의 폭에서 오고, 내용의 폭은 여기서 온다 }
  if not FScrollBarOverlay and (ItemCount > System.Math.Max(1, Result.Y div FItemHeight) * FColumns) then
  begin
    Dec(Result.Y, EffectiveScrollBarWidth);
  end;
end;

function TCustomListBox.ColumnRows: Integer;
begin
  Result := System.Math.Max(1, ColumnArea.Y div FItemHeight);
end;

function TCustomListBox.ColumnWidth: Integer;
begin
  Result := System.Math.Max(1, ColumnArea.X div FColumns);
end;

function TCustomListBox.ColumnsExtent: Integer;
begin
  var LColumns := (ItemCount + ColumnRows - 1) div ColumnRows;
  { 다 보이면 굴릴 것이 없다 — 나누고 남은 폭도 }
  Result := if LColumns <= FColumns then ColumnArea.X else LColumns * ColumnWidth;
end;

function TCustomListBox.RowRight(AIndex: Integer): Integer;
begin
  Result := if InColumns then ItemClientRect(AIndex).Right else ScrollViewportRect.Right;
end;

procedure TCustomListBox.SetColumns(AValue: Integer);
begin
  AValue := System.Math.Max(0, AValue);
  if FColumns = AValue then
  begin
    Exit;
  end;

  FColumns := AValue;
  { SetScrollWidth 와 같다 — 목록은 세로 막대만 켠 채로 태어난다 }
  if (FColumns > 0) and (ScrollBarVisible = sbvVertical) then
  begin
    ScrollBarVisible := sbvBoth;
  end
  else
  if (FColumns = 0) and (FScrollWidth = 0) and (ScrollBarVisible = sbvBoth) then
  begin
    ScrollBarVisible := sbvVertical;
  end;

  ScrollTop := 0;
  ScrollLeft := 0;
  FItemTopsValid := False;
  UpdateContentSize;
  Invalidate;
end;

function TCustomListBox.ArrowKeysMoveSelection: Boolean;
begin
  Result := True;
end;

procedure TCustomListBox.KeyDown(var AKey: Word; AShift: TShiftState);
begin
  inherited;

  if FreedInEvent then
  begin
    Exit;
  end;

  { 스페이스 — 지금 선택된 항목의 체크를 토글한다(상자를 보여 줄 때만).
    주의: 키보드만으로도 여럿 고를 수 있어야 한다 — 마우스로만 되면 접근성이 끊긴다. }
  if FShowCheckBoxes and (AKey = VK_SPACE) and
     (CurrentRow >= 0) and (CurrentRow < ItemCount) and
     ItemAt(CurrentRow).Enabled and not ItemAt(CurrentRow).IsGroupHeader and
     not ItemAt(CurrentRow).IsSeparator then
  begin
    SetItemChecked(CurrentRow, not ItemAt(CurrentRow).Checked);
    Invalidate;
    AKey := 0;

    ClickCheck;
    if Assigned(FOnCheckClick) then
    begin
      FOnCheckClick(Self, CurrentRow);
    end;

    Exit;
  end;

  { 여럿 고르기: Ctrl+A 전체, Space 는 그 행을 고르고 Ctrl+Space 는 뒤집는다 }
  if FMultiSelect and not FShowCheckBoxes then
  begin
    if (AKey = Ord('A')) and (ssCtrl in AShift) then
    begin
      SelectAll;
      AKey := 0;

      Exit;
    end;

    if (AKey = VK_SPACE) and IsPickable(CurrentRow) then
    begin
      PickMulti(CurrentRow, AShift * [ssCtrl]);
      Invalidate;
      DoSelect(CurrentRow);
      AKey := 0;

      Exit;
    end;
  end;

  case AKey of
    VK_LEFT, VK_RIGHT:
      { 옆 열의 같은 줄. 거기에 항목이 없으면(마지막 열) 맨 끝 항목 }
      if InColumns and (ItemCount > 0) then
      begin
        var LIdx := if CurrentRow < 0 then 0
          else if AKey = VK_LEFT then CurrentRow - ColumnRows else CurrentRow + ColumnRows;
        if (LIdx >= ItemCount) and (CurrentRow div ColumnRows < (ItemCount - 1) div ColumnRows) then
        begin
          LIdx := ItemCount - 1;
        end;

        if IsPickable(LIdx) then
        begin
          PickByKey(LIdx, AShift);
        end;

        AKey := 0;
      end;
    VK_UP:
      begin
        var LIdx := CurrentRow - 1;
        while (LIdx >= 0) and (ItemAt(LIdx).IsSeparator or ItemAt(LIdx).IsGroupHeader or not ItemAt(LIdx).Enabled) do
        begin
          Dec(LIdx);
        end;

        if LIdx >= 0 then
        begin
          PickByKey(LIdx, AShift);
        end;
      end;
    VK_DOWN:
      begin
        var LIdx := CurrentRow + 1;
        while (LIdx < ItemCount) and (ItemAt(LIdx).IsSeparator or ItemAt(LIdx).IsGroupHeader or not ItemAt(LIdx).Enabled) do
        begin
          Inc(LIdx);
        end;

        if LIdx < ItemCount then
        begin
          PickByKey(LIdx, AShift);
        end;
      end;
    VK_RETURN:
      if (CurrentRow >= 0) and (CurrentRow < ItemCount)
         and not ItemAt(CurrentRow).IsSeparator
         and not ItemAt(CurrentRow).IsGroupHeader
         and ItemAt(CurrentRow).Enabled then
      begin
        ItemAt(CurrentRow).DoSelect;
        DoSelect(CurrentRow);
      end;
    VK_HOME:
      if ItemCount > 0 then
      begin
        var LIdx := 0;
        while (LIdx < ItemCount) and (ItemAt(LIdx).IsSeparator or ItemAt(LIdx).IsGroupHeader or not ItemAt(LIdx).Enabled) do
        begin
          Inc(LIdx);
        end;

        if LIdx < ItemCount then
        begin
          PickByKey(LIdx, AShift);
        end;
      end;
    VK_END:
      if ItemCount > 0 then
      begin
        var LIdx := ItemCount - 1;
        while (LIdx >= 0) and (ItemAt(LIdx).IsSeparator or ItemAt(LIdx).IsGroupHeader or not ItemAt(LIdx).Enabled) do
        begin
          Dec(LIdx);
        end;

        if LIdx >= 0 then
        begin
          PickByKey(LIdx, AShift);
        end;
      end;
    VK_PRIOR, VK_NEXT:
      if ItemCount > 0 then
      begin
        { 한 쪽(보이는 항목 수)만큼 옮긴다. 도착한 곳이 구분선·머리글·비활성이면 같은 방향으로 가까운 선택 가능 항목까지. }
        var LRowHeight := ItemHeightAt(System.Math.Max(CurrentRow, 0));
        var LPage := 1;
        if LRowHeight > 0 then
        begin
          LPage := System.Math.Max(1, ScrollViewportRect.Height div LRowHeight - 1);
        end;

        if InColumns then
        begin
          LPage := ColumnRows * FColumns;
        end;

        var LDirection := 1;
        if AKey = VK_PRIOR then
        begin
          LDirection := -1;
        end;

        var LIdx := System.Math.EnsureRange(CurrentRow + LDirection * LPage, 0, ItemCount - 1);
        while (LIdx >= 0) and (LIdx < ItemCount) and
              (ItemAt(LIdx).IsSeparator or ItemAt(LIdx).IsGroupHeader or not ItemAt(LIdx).Enabled) do
        begin
          Inc(LIdx, -LDirection);   // 끝 쪽으로 밀렸으면 안쪽으로 되돌아온다
        end;

        if (LIdx >= 0) and (LIdx < ItemCount) then
        begin
          PickByKey(LIdx, AShift);
        end;
      end;
    VK_ESCAPE:
      begin
        DoCancel;
      end;
  end;
end;

procedure TCustomListBox.DblClick;
begin
  inherited;

  if FreedInEvent then
  begin
    Exit;
  end;

  { MouseDown 이 이미 선택을 옮겼으므로 SelectedIndex 가 더블클릭된 항목이다. }
  if (CurrentRow >= 0) and (CurrentRow < ItemCount) then
  begin
    DoDblClickItem(CurrentRow);
  end;
end;

procedure TCustomListBox.MouseDown(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer);
begin
  inherited;

  if FreedInEvent then
  begin
    Exit;
  end;

  UpdateContentSize;

  { 베이스가 스크롤바 드래그/히트를 소비했으면 아이템 선택 안 함 }
  if IsScrollDragging or IsScrollBarHit(AX, AY) then
  begin
    Exit;
  end;

  { 오른쪽 단추: 그 줄을 고른다(윈도우 목록의 표준 — 문맥 메뉴가 그 줄을 대상으로). 고르기만 하고 끌기·확인란은 없음. }
  if (AButton = mbRight) and not (FShowHeader and (AY < EffectiveHeaderHeight)) then
  begin
    var LRight := ItemAtPoint(AX, AY);
    if (LRight >= 0) and (LRight < ItemCount) and not ItemAt(LRight).IsSeparator and
      not ItemAt(LRight).IsGroupHeader and ItemAt(LRight).Enabled and (LRight <> CurrentRow) then
    begin
      CurrentRow := LRight;
      Invalidate;
      ItemAt(LRight).DoSelect;
      DoSelect(CurrentRow);
    end;
    Exit;
  end;

  if AButton <> mbLeft then
  begin
    Exit;
  end;

  { 머리글 판정이 가장 먼저 — 아래 판정들은 전부 항목 좌표계를 가정한다. }
  if FShowHeader and (AY < EffectiveHeaderHeight) then
  begin
    { 사용자 버튼이 전체선택보다 우선 — 버튼 위에서도 전체선택이 돌면 안 된다. }
    var LBtn := HeaderButtonAt(AX, AY);
    if LBtn >= 0 then
    begin
      if Assigned(FOnHeaderButton) then
      begin
        FOnHeaderButton(Self, LBtn);
      end;

      Exit;
    end;

    { 전체선택은 항목에 체크 상자가 있을 때만 — 그리지 않은 것을 누를 수는 없다. }
    if FShowCheckBoxes then
    begin
      ToggleAllFromHeader;
    end;

    Exit;
  end;

  var LIndex := ItemAtPoint(AX, AY);

  { 체크 상자가 선택보다 우선한다. 여러 개를 고르는 목록은 상자를 누르면 <b>체크만</b> 바뀌고 선택은 그대로다 — 고르는
    도중 선택이 따라다니면 방해가 된다. 하나를 고르는 목록은 델파이처럼 그 줄도 고른다: 처리기가 ItemIndex 로 줄을
    찾고, 이어서 누른 Space 가 다른 줄을 바꾸지 않는다. }
  var LOnCheck: Boolean;
  if FCheckStyle = lcsSwitch then
  begin
    LOnCheck := PtInRect(SwitchRect(LIndex), Point(AX, AY));
  end
  else
  begin
    LOnCheck := AX - (if InColumns then ItemClientRect(LIndex).Left else -ContentShift) < MulDiv(FTextPadding, CurrentPPI, 96) + CheckBoxWidth;
  end;

  if FShowCheckBoxes and LOnCheck and (LIndex >= 0) and (LIndex < ItemCount) and
     ItemAt(LIndex).Enabled and not ItemAt(LIndex).IsGroupHeader and
     not ItemAt(LIndex).IsSeparator then
  begin
    var LPicks := not FMultiSelect and (LIndex <> CurrentRow);
    if LPicks then
    begin
      CurrentRow := LIndex;
    end;

    SetItemChecked(LIndex, not ItemAt(LIndex).Checked);
    Invalidate;

    ClickCheck;
    if FreedInEvent then
    begin
      Exit;
    end;

    if Assigned(FOnCheckClick) then
    begin
      FOnCheckClick(Self, LIndex);
    end;

    { 처리기가 줄을 지웠거나 다른 줄로 옮겼으면 알릴 것이 없다 }
    if LPicks and not FreedInEvent and (CurrentRow = LIndex) and (LIndex < ItemCount) then
    begin
      ItemAt(LIndex).DoSelect;
      DoSelect(LIndex);
    end;

    Exit;
  end;

  { 삭제(x) 버튼이 선택보다 우선한다 — 같은 행을 공유하므로 지우려다 선택만 바뀌면 곤란하다. }
  if FShowDeleteButton and CanModifyItems and (LIndex >= 0) and (LIndex < ItemCount) and
     PtInRect(DeleteButtonRect(LIndex), Point(AX, AY)) then
  begin
    { 확인이 먼저다 — 사용자가 취소하면 OnDeleting 훅을 부를 이유가 없다. }
    if FConfirmDelete then
    begin
      var LMsg := FConfirmDeleteText;
      if LMsg = '' then
      begin
        LMsg := Format(SLangDef('listbox.confirm.delete', '"%s" 항목을 삭제할까요?'),
          [ItemAt(LIndex).Caption]);
      end;

      if not TMessageDialog.Confirm(LMsg) then
      begin
        Exit;
      end;
    end;

    var LAllow := True;
    if Assigned(FOnDeleting) then
    begin
      FOnDeleting(Self, LIndex, LAllow);
    end;

    if LAllow then
    begin
      RemoveItemAt(LIndex);
    end;

    Exit;
  end;

  if (LIndex >= 0) and (LIndex < ItemCount) and not ItemAt(LIndex).IsSeparator and not ItemAt(LIndex).IsGroupHeader
     and ItemAt(LIndex).Enabled then
  begin
    if FMultiSelect then
    begin
      PickMulti(LIndex, AShift);
    end;

    CurrentRow := LIndex;

    { 드래그 재배치 준비 — 실제 드래그는 MouseMove 에서 임계값을 넘겨야 시작된다.
      (클릭만 해도 드래그로 보면 선택이 흔들린다) }
    { 잠긴 항목은 자리를 옮기지 않는다 — 선택은 되지만 끌 수는 없다. }
    { 주의: 가상 모드에서는 끌기를 시작조차 하지 않는다 — 놓는 순간 FItems 를 인덱싱해 터진다. }
    if FAllowDragReorder and CanModifyItems and not ItemAt(LIndex).Locked then
    begin
      FDragIndex := LIndex;
      FDragStartY := AY;
      FIsDragging := False;
    end;

    Invalidate;

    ItemAt(LIndex).DoSelect;
    DoSelect(CurrentRow);
  end;
end;

function TCustomListBox.DoMouseWheel(AShift: TShiftState; AWheelDelta: Integer; AMousePos: TPoint): Boolean;
begin
  { 여러 열은 가로로만 굴러간다 — 바퀴 하나로 }
  if InColumns then
  begin
    EnsureItemTops;
    Include(AShift, ssShift);
  end;

  Result := inherited DoMouseWheel(AShift, AWheelDelta, AMousePos);
end;

procedure TCustomListBox.MouseMove(AShift: TShiftState; AX, AY: Integer);
begin
  inherited;

  if FreedInEvent then
  begin
    Exit;
  end;

  { 주의: Update 가 아니라 Sync — 마우스가 움직일 때마다 전 항목 높이를 다시 재지 않는다. }
  SyncContentSize;

  { 스크롤바 드래그 중에는 아이템 호버 갱신 안 함 }
  if IsScrollDragging then
  begin
    Exit;
  end;

  { 드래그 재배치 진행 — 임계값(3px)을 넘으면 시작하고, 삽입 위치를 계속 갱신한다. }
  if FDragIndex >= 0 then
  begin
    if not FIsDragging and (Abs(AY - FDragStartY) > 3) then
    begin
      FIsDragging := True;
    end;

    if FIsDragging then
    begin
      var LDrop := ItemAtPoint(AX, AY);
      if LDrop < 0 then
      begin
        LDrop := ItemCount - 1;
      end;

      if LDrop <> FDropIndex then
      begin
        FDropIndex := LDrop;
        Invalidate;
      end;

      Exit;
    end;
  end;

  { 머리글 호버 — 전체선택 상자와 사용자 버튼이 눌린 것처럼 반응해야 누를 수 있다는 게 보인다. }
  if FShowHeader then
  begin
    var LNewBtn := HeaderButtonAt(AX, AY);
    var LNewHdr := (AY < EffectiveHeaderHeight) and (LNewBtn < 0) and FShowCheckBoxes;

    if (LNewBtn <> FHoverButton) or (LNewHdr <> FHoverHeader) then
    begin
      FHoverButton := LNewBtn;
      FHoverHeader := LNewHdr;
      Invalidate;
    end;
  end;

  var LNewHover := ItemAtPoint(AX, AY);
  if (LNewHover < 0) or (LNewHover >= ItemCount) or ItemAt(LNewHover).IsSeparator or ItemAt(LNewHover).IsGroupHeader
     or not ItemAt(LNewHover).Enabled then
  begin
    LNewHover := -1;
  end;

  if LNewHover <> FHoverIndex then
  begin
    FHoverIndex := LNewHover;
    if FHoverSelects and (LNewHover >= 0) then
    begin
      CurrentRow := LNewHover;
    end;
    ChangeHotPart(LNewHover);   { 항목 인덱스가 곧 부분 ID — -1 이 NO_PART 와 맞는다 }

    var LNewHint := '';
    if LNewHover >= 0 then
    begin
      LNewHint := ItemAt(LNewHover).Hint;
    end;

    if Hint <> LNewHint then
    begin
      Hint := LNewHint;
      Application.CancelHint;
    end;

    Invalidate;
  end;
end;

{ an item, and not where the press already moves it in its list }
function TCustomListBox.CanDragFrom(X, Y: Integer): Boolean;
begin
  Result := inherited CanDragFrom(X, Y) and (FDragIndex < 0) and (ItemAtPoint(X, Y) >= 0);
end;

procedure TCustomListBox.CancelPointerTracking;
begin
  inherited;

  if (FDragIndex >= 0) or (FDropIndex >= 0) then
  begin
    FDragIndex := -1;
    FDropIndex := -1;
    Invalidate;
  end;
end;

procedure TCustomListBox.MouseUp(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer);
begin
  if FIsDragging and (FDragIndex >= 0) and (FDropIndex >= 0) and (FDragIndex <> FDropIndex) then
  begin
    { 주의: Extract 로 꺼낸다 — OwnsObjects 목록에서 Remove/Delete 를 쓰면 옮기려던 항목이
      해제된다(Vcl.TreeView.MoveNode 에서 겪은 것과 같은 함정). }
    { 주의: TCollection 은 Index 를 옮기는 것으로 재배치한다 — Extract/Insert 가 없다. }
    var LItem := FItems[FDragIndex];

    var LTarget := FDropIndex;
    if LTarget > ItemCount then
    begin
      LTarget := ItemCount;
    end;

    LItem.Index := LTarget;
    CurrentRow := LTarget;

    if Assigned(FOnItemMoved) then
    begin
      FOnItemMoved(Self, LTarget);
    end;
  end;

  FDragIndex := -1;
  FDropIndex := -1;
  FIsDragging := False;
  Invalidate;

  inherited;
end;

function TCustomListBox.KeepsFontOffsets: Boolean;
begin
  { 설명 줄은 Font.Size - 1 — 스타일의 크기가 와도 제목과 같아지지 않게 차이를 지킨다 }
  Result := True;
end;

function TCustomListBox.DrawsLiteralText: Boolean;
begin
  Result := True;
end;

function TCustomListBox.ShownSelected(AIndex: Integer; AItem: TListItem): Boolean;
begin
  Result := if FMultiSelect then AItem.Selected else AIndex = CurrentRow;
end;

{ 체크 상자 — 제목 줄 기준 세로 가운데(아이콘과 같은 규칙) }
procedure TCustomListBox.PaintCheck(AIndex: Integer; AItem: TListItem; ATop, AShift: Integer; ATextColor: TColor);
begin
  if FShowCheckBoxes and (FCheckStyle = lcsSwitch) and not AItem.IsGroupHeader then
  begin
    TGlyphs.DrawSwitch(D2D, SwitchRect(AIndex), AItem.Checked, AIndex = FHoverIndex,
      AItem.Enabled, CurrentPPI);
  end
  else
  if FShowCheckBoxes and not AItem.IsGroupHeader then
  begin
    var LChkSize := MulDiv(16, CurrentPPI, 96);
    var LChkRect := Rect(
      MulDiv(FTextPadding, CurrentPPI, 96) - AShift,
      ATop + (FItemHeight - LChkSize) div 2,
      MulDiv(FTextPadding, CurrentPPI, 96) + LChkSize - AShift,
      ATop + (FItemHeight + LChkSize) div 2);

    var LChkState := cgsUnchecked;
    if AItem.Checked then
    begin
      LChkState := cgsChecked;
    end;

    TGlyphs.DrawCheckBox(D2D, LChkRect, LChkState, AIndex = FHoverIndex,
      AItem.Enabled, CurrentPPI);
  end
  else
  if FShowCheckMarks and AItem.Checked and not AItem.IsGroupHeader then
  begin
    // 체크 표시 — 상자를 그리지 않는다(하나만 켜지는 목록의 그림이다).
    var LMarkSize := MulDiv(16, CurrentPPI, 96);
    var LMarkCx := MulDiv(FTextPadding, CurrentPPI, 96) + LMarkSize div 2 - AShift;
    var LMarkCy := ATop + FItemHeight div 2;

    D2D.DrawCheckmark(LMarkCx, LMarkCy, MulDiv(10, CurrentPPI, 96), ATextColor);
  end;
end;

procedure TCustomListBox.PaintOwnerItem(AIndex: Integer; const ARect: TRect; AState: TOwnerDrawState; ABack, AFore: TColor);
begin
  var LLook: TOwnerItemLook;
  LLook.Font := Font;
  LLook.BackColor := ABack;
  { 목록에 글자색을 따로 주었으면 그 색이다(입력 칸과 같다) }
  if not ChosenTextColor(ssNormal, LLook.TextColor, 'item') then
  begin
    LLook.TextColor := AFore;
  end;
  PaintOwnerDrawn(D2D, Canvas, ARect, TRect.Create(0, EffectiveHeaderHeight, ClientWidth, ContentBottom), AState, LLook,
    procedure
    begin
      DrawItem(AIndex, ARect, AState);
    end);
end;

function TCustomListBox.PaintsChosenColor: Boolean;
begin
  Result := True;
end;

function TCustomListBox.IsDefaultColor(AValue: TColor): Boolean;
begin
  Result := inherited IsDefaultColor(AValue) or (AValue = clWindow);
end;

procedure TCustomListBox.DoPaintD2D(ACanvas: TD2DCanvas);
begin
  { 콘텐츠 크기 갱신 — 베이스가 뷰포트/PPI 동기화 }
  SetContentSize(Max(ClientWidth, ContentExtent), GetContentHeight);

  { 콘텐츠 배경 box — 미지정 시 기존 Theme('bg') = 회귀 0. 부분(part) 스타일은 아이템
    루프 밖에서 1회만 해석(핫패스) — separator/altrow/item(hover·selected·disabled)
    5개를 여기서 미리 풀어 두고 루프 안에서는 색만 참조한다. }
  var LStyle := ResolvedStyle(ssNormal);
  var LBgCol: TColor;
  { background-color: transparent (said, not left unset): nothing painted - what is under the list shows (About's
    picture behind its packages) }
  if LStyle.Bg = STYLE_TRANSPARENT then
    LBgCol := Theme('bg')
  else if ResolveStyleColor(LStyle.Bg, STYLE_TRANSPARENT, LBgCol) then
  begin
    D2D.FillRect(ClientRect, LBgCol);
  end
  else
  begin
    LBgCol := Theme('bg');
    D2D.Clear(LBgCol);
  end;

  var LSepStyle := ResolvedPartStyle('separator', ssNormal);
  var LSepColor: TColor;
  ResolveStyleColor(LSepStyle.BorderColor, Theme('border'), LSepColor);

  var LAltStyle := ResolvedPartStyle('altrow', ssNormal);
  var LAltDefault: TColor;
  ResolveStyleColor(LAltStyle.Bg, Theme('grid.row.alt.bg'), LAltDefault);

  var LSelStyle := ResolvedPartStyle('item', ssSelected);
  var LSelBg: TColor;
  ResolveStyleColor(LSelStyle.Bg, Theme('accent'), LSelBg);

  var LHoverStyle := ResolvedPartStyle('item', ssHover);
  var LHoverBg: TColor;
  ResolveStyleColor(LHoverStyle.Bg, Theme('accent'), LHoverBg);

  var LItemStyle := ResolvedPartStyle('item', ssNormal);
  var LItemFg: TColor;
  if not ChosenTextColor(ssNormal, LItemFg, 'item') then
  begin
    ResolveStyleColor(LItemStyle.Fg, Theme('text'), LItemFg);
  end;

  { 설명 글자색 — 제목보다 한 단계 흐리게(부연이라는 것이 색으로 읽히게). }
  var LDescFg := Theme('text.secondary');

  var LDisabledStyle := ResolvedPartStyle('item', ssDisabled);
  var LDisabledFg: TColor;
  ResolveStyleColor(LDisabledStyle.Fg, Theme('text.secondary'), LDisabledFg);

  var LBorderColor: TColor;
  ResolveStyleColor(LStyle.BorderColor, Theme('border'), LBorderColor);

  { 포커스가 없을 때 선택 강조를 죽이는 배수(Windows 표준). 주의: 진하게 남겨 두면 키보드가
    지금 어디로 가는지 알 수 없고, 탭으로 들어와도 화면이 달라지지 않는다. 완전히 지우지는
    않는다 — 선택이 어디였는지는 여전히 읽혀야 한다. }
  var LSelFade: Single := 1.0;
  if not Focused then
  begin
    LSelFade := 0.45;
  end;

  { 가로로 굴린 만큼 항목의 내용이 왼쪽으로 간다. 배경·선택·구분선은 늘 보이는 폭이다. }
  var LShift := if InColumns then 0 else ContentShift;
  var LTextLeft := GetTextLeft - LShift;

  { 아이템 영역 우측 끝 — 뷰포트에서 가져온다. 오버레이면 클라이언트 끝과 같고,
    아니면 스크롤바가 차지한 폭만큼 이미 좁혀져 있다(ScrollViewportRect 단일 출처). }
  var LContentRight := ScrollViewportRect.Right - MulDiv(1, CurrentPPI, 96);
  { 글의 오른쪽 끝 — ScrollWidth 가 넓으면 보이는 폭을 넘는다 }
  var LRowRight := Max(LContentRight, ContentExtent - LShift);

  { 현재 DPI 로 스케일된 렌더 상수 — Paint 진입 시점 1회 산출 }
  var LIconLeft := MulDiv(FTextPadding, CurrentPPI, 96) + CheckBoxWidth - LShift;

  { DrawTextRect 의 기본 안쪽 여백(4)과 같은 값 — 제목·설명이 같은 X 에서 시작하도록
    두 곳에서 같은 상수를 쓴다. }
  var LTextInset := MulDiv(4, CurrentPPI, 96);

  { 인셋 픽셀 — 96DPI 기준값을 현재 PPI 로 스케일 }
  var LSepLeft    := MulDiv(6, CurrentPPI, 96);   { 구분선 좌측 여백 }
  var LSepRight   := MulDiv(5, CurrentPPI, 96);   { 구분선 우측 여백 }
  { 텍스트 우측 패딩 — 오른쪽 스위치가 있으면 그 자리까지 비운다(글자가 스위치 밑으로 들어가지 않게). }
  var LTextRPad   := MulDiv(7, CurrentPPI, 96) + SwitchReserveWidth;
  var LColorBarL  := MulDiv(1, CurrentPPI, 96);   { 색상 바 좌측 }
  var LColorBarPY := MulDiv(2, CurrentPPI, 96);   { 색상 바 상하 패딩 }
  var LColorBarR  := MulDiv(5, CurrentPPI, 96);   { 색상 바 우측 }

  { 픽셀 기반 렌더: 콘텐츠 원점은 머리글 아래 - ScrollTop (ContentTop 이 단일 출처) }
  var LHdrH := EffectiveHeaderHeight;
  var LBottom := ContentBottom;
  { 빈 목록 안내 — 판정은 여기서(항목 수의 뜻은 파생만 안다), 그리기는 베이스에서. }
  if ItemCount = 0 then
  begin
    PaintEmptyText;
  end;

  { 첫 보이는 항목부터 시작한다 — 0번부터 스크롤 위치까지 누적하며 건너뛰지 않는다. }
  var LY := ContentTop;
  var LFirst := 0;
  if EnsureItemTops then
  begin
    // 머리글 아래 첫 줄에 걸린 항목. 콘텐츠 밖(-1)이면 0번부터 — 아래 루프가 그대로 건너뛴다.
    LFirst := Max(0, ItemIndexAtContentY(LHdrH - ContentTop));
    LY := ContentTop + FItemTops[LFirst];
  end;

  { 여러 열: 줄마다 제 칸의 왼쪽과 오른쪽으로 바꿔 그린다. 한 열이면 처음 값 그대로다 }
  var LColumns := InColumns;
  var LCellLeft := 0;
  if LColumns then
  begin
    LFirst := (ScrollLeft div ColumnWidth) * ColumnRows;
  end;

  for var I := LFirst to ItemCount - 1 do
  begin
    var LItemH := ItemHeightAt(I);

    if LColumns then
    begin
      var LCell := ItemClientRect(I);
      if LCell.Left >= ClientWidth then
      begin
        Break;
      end;

      LY := LCell.Top;
      LTextLeft := LTextLeft + LCell.Left - LCellLeft;
      LIconLeft := LIconLeft + LCell.Left - LCellLeft;
      LCellLeft := LCell.Left;
      LShift := -LCell.Left;
      LContentRight := LCell.Right - MulDiv(1, CurrentPPI, 96);
      LRowRight := LContentRight;
    end;

    { 뷰포트 밖이면 스킵 — 머리글 뒤로 완전히 들어간 행도 그리지 않는다. }
    if LY + LItemH <= LHdrH then
    begin
      LY := LY + LItemH;
      Continue;
    end;

    if LY >= LBottom then
    begin
      Break;
    end;

    // 주의: ItemAt 이다 — 가상 모드(VirtualCount)에서는 FItems 가 비어 있어, 목록을 직접 인덱싱하면
    //   줄이 생기는 순간부터 그릴 때마다 범위 예외가 난다.
    //   주의: ItemAt 이 돌려준 재사용 객체는 다음 ItemAt 호출에 덮이므로 이 반복 안에서만 쓴다.
    var LItem := ItemAt(I);

    { 구분선 — 가운데 가로선만 그리고 호버/선택 없음. 얇은 높이.
      색은 SeparatorColor 가 이긴다(clNone 이면 종전처럼 스타일→Theme('border')).
      주의: 항목 사이 구분선(NeedsSeparatorAfter)과 <b>같은 프로퍼티</b>를 본다 — 이름은 하나인데
      한쪽에만 듣던 것을 맞춘 것이다. 이 줄은 스타일시트 말고는 색을 정할 길이 아예 없었다:
      UseTheme:=False 는 Bg/Fg 만 메우고(Vcl.Controls.ApplyNoTheme) BorderColor 는 건드리지 않는다. }
    if LItem.IsSeparator then
    begin
      var LItemSep := FSeparatorColor;
      if LItemSep = clNone then
      begin
        LItemSep := LSepColor;
      end;

      var LMid := LY + LItemH div 2;
      D2D.FillRect(Rect(LCellLeft + LSepLeft, LMid, LContentRight - LSepRight, LMid + 1), LItemSep);
      LY := LY + LItemH;
      Continue;
    end;

    { 그룹 머리글 — 선택/호버 없이 캡션만 구분되는 모양으로. 구분선과 달리 글자가 있다. }
    if LItem.IsGroupHeader then
    begin
      D2D.SetFont(Font.Name, Font.Size, True);
      D2D.DrawTextRect(Rect(LSepLeft - LShift, LY, LRowRight, LY + LItemH),
        LItem.Caption, taLeftJustify, LSepColor, 1.0, 0);
      D2D.SetFont(Font.Name, Font.Size, False);
      LY := LY + LItemH;
      Continue;
    end;

    { owner draw — 앱이 직접 그리겠다고 하면 기본 렌더를 통째로 건너뛴다.
      구분선·그룹 머리글에는 발생하지 않는다(항목이 아니라 구획 표시라서). }
    var LSelected := ShownSelected(I, LItem);
    if Assigned(FOnPaintItem) then
    begin
      var LHandled := False;
      FOnPaintItem(Self, D2D, I, Rect(1 - LShift, LY, LRowRight, LY + LItemH),
        LSelected, I = FHoverIndex, LHandled);
      if LHandled then
      begin
        LY := LY + LItemH;
        Continue;
      end;

      { 핸들러가 다른 줄을 물었으면 가상 모드의 임시 항목이 그 줄로 바뀌어 있다 }
      LItem := ItemAt(I);
    end;

    { 델파이의 직접 그리기 — 체크 상자만 목록이 그린다(델파이의 TCheckListBox 와 같다) }
    if OwnerDrawStyle then
    begin
      var LState: TOwnerDrawState := [];
      if LSelected then
      begin
        Include(LState, odSelected);
      end;

      if Focused and (I = CurrentRow) then
      begin
        Include(LState, odFocused);
      end;

      if not (Enabled and LItem.Enabled) then
      begin
        Include(LState, odDisabled);
      end;

      PaintCheck(I, LItem, LY, LShift, LItemFg);
      var LLeft := if CheckBoxWidth > 0 then MulDiv(FTextPadding, CurrentPPI, 96) + CheckBoxWidth else 1;
      PaintOwnerItem(I, Rect(LLeft - LShift, LY, LRowRight - SwitchReserveWidth, LY + LItemH), LState, LBgCol, LItemFg);
      LY := LY + LItemH;
      Continue;
    end;

    { 교차 행 배경(A7 공통 규격) — 선택/호버보다 <b>먼저</b> 깔아 강조가 위에 얹히게 한다.
      AlternateRows.Enabled 가 False(기본)면 clNone 이 와서 아무 것도 그리지 않는다. }
    var LAltBg := AlternateRows.ColorFor(I, clNone, LAltDefault);
    if LAltBg <> clNone then
    begin
      D2D.FillRect(Rect(LCellLeft + 1, LY, LContentRight, LY + LItemH), LAltBg);
    end;

    { 선택/호버 배경 — 비활성 아이템은 호버/선택 무시 }
    if LItem.Enabled then
    begin
      { 색은 프로퍼티 우선(B 축) — clNone 이면 기존 accent + 알파 렌더 그대로. }
      if LSelected then
      begin
        if FSelectionColor <> clNone then
        begin
          D2D.FillRect(Rect(LCellLeft + 1, LY, LContentRight, LY + LItemH), FSelectionColor, LSelFade);
        end
        else
        begin
          D2D.FillRect(Rect(LCellLeft + 1, LY, LContentRight, LY + LItemH), LSelBg, 0.5 * LSelFade);
        end;
      end
      else
      begin
        { hover 배경은 진행률만큼 차오르고 빠진다 — 마우스가 빠져나간 항목도 그려야 하므로
          "지금 hover 인가"가 아니라 세기로 판정한다. }
        var LHoverT := PartHoverAlpha(I);
        if LHoverT > 0.001 then
        begin
          if FHoverColor <> clNone then
          begin
            D2D.FillRect(Rect(LCellLeft + 1, LY, LContentRight, LY + LItemH), FHoverColor, LHoverT);
          end
          else
          begin
            D2D.FillRect(Rect(LCellLeft + 1, LY, LContentRight, LY + LItemH), LHoverBg, 0.25 * LHoverT);
          end;
        end;
      end;
    end;

    { 아이템 색상 바 (호버/선택 위에 그려야 보임) }
    if LItem.Color <> clNone then
    begin
      D2D.FillRect(Rect(LCellLeft + LColorBarL, LY + LColorBarPY, LCellLeft + LColorBarR, LY + LItemH - LColorBarPY), LItem.Color);
    end;

    { 비활성 시 텍스트/아이콘 알파 감소 }
    var LAlpha: Single := 1.0;
    var LTextColor := LItemFg;
    if not LItem.Enabled then
    begin
      LAlpha := 0.4;
      LTextColor := LDisabledFg;
    end;

    { 체크 상자 — 제목 줄 기준 세로 가운데(아이콘과 같은 규칙). }
    PaintCheck(I, LItem, LY, LShift, LTextColor);

    { 아이콘 — Images/ImageIndex 우선, 미지정 시 IconName(레지스트리) }
    var LIcon := ItemIcon(FImagesLink.Images, LItem.ImageIndex, LItem.IconName);
    if LIcon <> nil then
    begin
      { 주의: 아이콘은 <b>제목 줄</b>을 기준으로 세로 가운데다 — 행 전체 기준으로 잡으면
        설명이 붙은 항목에서 아이콘만 아래로 내려가 제목과 어긋난다(좌상 정렬이 기본).
        설명이 없으면 제목 줄 = 행이다. 제목 줄보다 큰 아이콘은 제목과 설명 두 줄에 걸친
        것이라 행 전체의 가운데다. }
      var LIconY := LY + ((if FIconSize > FItemHeight then LItemH else FItemHeight) - FIconSize) div 2;
      LIcon.Draw(D2D, LIconLeft, LIconY, FIconSize, LTextColor, LAlpha);
    end;

    { 텍스트 — 항목별 글꼴(FontName) 지정 시 그 이름으로 임시 전환 후 즉시 원복 }
    if LItem.FontName <> '' then
    begin
      D2D.SetFont(LItem.FontName, Font.Size);
    end;

    { 설명이 있으면 제목은 <b>위쪽 한 줄</b>만 차지한다 — 없으면 행 전체에서
      세로 가운데다(DrawTextRect 가 세로 중앙 정렬이라 rect 만 좁히면 된다). }
    var LTitleH := LItemH;
    var LTextY := LY;
    if LItem.Description <> '' then
    begin
      LTitleH := FItemHeight;
      { 제 높이(Height)가 두 글보다 크면 제목과 설명을 묶어 행의 가운데에 둔다 }
      if LItem.Height > 0 then
      begin
        LTextY := LY + Max(0, LItemH - FItemHeight -
          DescLineCount(LItem.Description) * MulDiv(CDescHeightLogical, CurrentPPI, 96)) div 2;
      end;
    end;

    { 주의: 제목과 설명의 왼쪽을 같은 값으로 맞춘다 — DrawTextRect 는 기본 여백 4 를 안쪽으로
      더하는데 HTML 렌더러(DrawSpans)는 rect 왼쪽에서 바로 시작한다. 그대로 두면 설명만
      4px 왼쪽으로 튀어나온다. 여백을 <b>명시</b>하고 설명 rect 를 그만큼 들여 쓴다. }
    var LTextDrawn := False;
    if Assigned(FOnDrawItemText) then
    begin
      FOnDrawItemText(Self, D2D, I, Rect(LTextLeft + LTextInset, LTextY, LRowRight - LTextRPad, LTextY + LTitleH),
        LSelected, I = FHoverIndex, LTextDrawn);
    end;
    if not LTextDrawn and (FTabWidth > 0) and (Pos(#9, LItem.Caption) > 0) then
    begin
      DrawTabbedText(Rect(LTextLeft, LTextY, LRowRight - LTextRPad, LTextY + LTitleH), LItem.Caption, LTextColor, LAlpha,
        LTextInset);
    end
    else
    if not LTextDrawn then
    begin
      D2D.DrawTextRect(
        Rect(LTextLeft, LTextY, LRowRight - LTextRPad, LTextY + LTitleH),
        LItem.Caption, taLeftJustify, LTextColor, LAlpha, LTextInset);
    end;

    if LItem.FontName <> '' then
    begin
      D2D.SetFont(Font.Name, Font.Size);
    end;

    { 설명 — 주의: HTML 렌더러로 그린다. 태그를 쓸 수 있어야 한다는 요구이고, 색·굵기가
      섞인 짧은 부연을 한 줄에 담기에 맞는다. 글자는 제목보다 한 단계 작고 흐리게. }
    if (LItem.Description <> '') and not LColumns then
    begin
      var LDescRect := Rect(LTextLeft + LTextInset, LTextY + FItemHeight,
        LRowRight - LTextRPad, LY + LItemH);

      var LDescSize := Font.Size - 1;
      if LDescSize < 7 then
      begin
        LDescSize := 7;
      end;

      D2D.SetFont(Font.Name, LDescSize);
      { 주의: 설명의 높이는 <br> 로만 센다(DescLineCount) — 렌더러가 폭에 맞춰 더 접은 줄은
        그 항목 아래로 넘쳐 다음 항목 위에 겹쳤다. 항목의 설명 칸 안으로 자른다. }
      D2D.PushClip(LDescRect);
      try
        var LRich := RichTextRenderer;
        if LRich <> nil then
        begin
          LRich.Draw(D2D, LItem.Description, LDescRect,
            RichTextStyle(LDescFg, Font.Name, LDescSize, SLang('system.font.mono')));
        end;
      finally
        D2D.PopClip;
        D2D.SetFont(Font.Name, Font.Size);
      end;
    end;

    { 삭제(x) 버튼 — 마우스를 올린 행에만 표시한다. 항상 보이면 목록이 어수선해진다. }
    if FShowDeleteButton and CanModifyItems and (I = FHoverIndex) and not LItem.IsSeparator then
    begin
      var LDelRect := DeleteButtonRect(I);
      var LCross := MulDiv(3, CurrentPPI, 96);
      var LCx := (LDelRect.Left + LDelRect.Right) div 2;
      var LCy := (LDelRect.Top + LDelRect.Bottom) div 2;

      { 시그니처는 (x1,y1,x2,y2, 색, 알파, 두께) — 알파와 두께 순서를 헷갈리면
        선이 반투명해지거나 굵기가 안 먹는다. }
      D2D.DrawLine(LCx - LCross, LCy - LCross, LCx + LCross, LCy + LCross,
        Theme('text.secondary'), 1.0, 1.2);
      D2D.DrawLine(LCx + LCross, LCy - LCross, LCx - LCross, LCy + LCross,
        Theme('text.secondary'), 1.0, 1.2);
    end;

    { 드래그 삽입 표시선 — 놓을 자리를 알려 준다. }
    if FIsDragging and (I = FDropIndex) then
    begin
      D2D.FillRect(Rect(LCellLeft + 1, LY, LContentRight, LY + MulDiv(2, CurrentPPI, 96)), Theme('accent'));
    end;

    { 항목 사이 구분선 — 배경·선택 위, 다음 항목 앞. 마지막 줄에는 긋지 않는다. }
    if NeedsSeparatorAfter(I) then
    begin
      var LSepLine := FSeparatorColor;
      if LSepLine = clNone then
      begin
        LSepLine := Theme('border');
      end;

      D2D.DrawHLine(LTextLeft, LContentRight - LTextRPad, LY + LItemH - 1, LSepLine, 0.6);
    end;

    { 키보드 커서 — 화살표가 옮기는 항목(CurrentRow)을 점선으로 두른다.
      주의: Focused 로 막는다 — 포커스가 없는데 점선이 남으면 되레 헷갈린다. }
    if Focused and (I = CurrentRow) then
    begin
      D2D.DrawFocusRect(Rect(LCellLeft + 2, LY + 1, LContentRight - 1, LY + LItemH - 1), LTextColor, 0.55);
    end;

    LY := LY + LItemH;
  end;

  { 머리글 — 항목보다 <b>나중에</b> 그린다. 스크롤로 올라온 행을 덮어야 한다. }
  if FShowHeader then
  begin
    var LHeaderStyle := ResolvedPartStyle('header', ssNormal);
    PushPartStyleFont(D2D, LHeaderStyle, Font.Name, Font.Size);
    var LHeaderBg: TColor;
    ResolveStyleColor(LHeaderStyle.Bg, Theme('grid.header.bg'), LHeaderBg);

    var LHeaderFg: TColor;
    ResolveStyleColor(LHeaderStyle.Fg, Theme('text'), LHeaderFg);

    var LHeaderBorder: TColor;
    ResolveStyleColor(LHeaderStyle.BorderColor, Theme('border'), LHeaderBorder);

    D2D.FillRect(Rect(0, 0, ClientWidth, LHdrH), LHeaderBg);
    D2D.DrawLine(0, LHdrH - 1, ClientWidth, LHdrH - 1, LHeaderBorder, 1.0, 1.0);

    var LHPad := MulDiv(FTextPadding, CurrentPPI, 96);
    var LHGap := MulDiv(CIconGapLogical, CurrentPPI, 96);
    var LCapLeft := LHPad;

    { 주의: 전체선택 상자는 항목에 체크 상자가 있을 때만 — 없으면 화면에 보이지도 않는 상태를
      토글하는 단추가 된다. }
    if FShowCheckBoxes then
    begin
      var LChkSize := MulDiv(16, CurrentPPI, 96);
      var LChkY := (LHdrH - LChkSize) div 2;
      TGlyphs.DrawCheckBox(D2D, Rect(LHPad, LChkY, LHPad + LChkSize, LChkY + LChkSize),
        HeaderCheckState, FHoverHeader, Enabled, CurrentPPI);

      LCapLeft := LHPad + LChkSize + LHGap;
    end;

    var LCap := FHeaderCaption;
    if LCap = '' then
    begin
      LCap := SLangDef('listbox.selectall', '전체');
    end;

    { 사용자 버튼 — 오른쪽 끝부터. 있으면 개수 표시는 버튼 왼쪽으로 밀린다. }
    var LRightEdge := ClientWidth - LHPad;

    for var B := 0 to FHeaderButtons.Count - 1 do
    begin
      var LBR := HeaderButtonRect(B);
      var LBtnR := MulDiv(4, CurrentPPI, 96);

      if B = FHoverButton then
      begin
        D2D.FillRoundRect(LBR, LBtnR, Theme('button.hover'));
      end;

      D2D.DrawRoundRectOutline(LBR, LBtnR, Theme('border'), 0.8);
      D2D.DrawTextRect(LBR, FHeaderButtons[B], taCenter, Theme('text'));

      if B = 0 then
      begin
        LRightEdge := LBR.Left - LHGap;
      end;
    end;

    { 주의: 캡션이 머리글의 남은 폭을 <b>전부</b> 쓴다 — 선택 개수는 바닥글에 둔다. 셋(캡션·
      개수·버튼)이 한 줄을 나눠 가지면 서로 폭을 빼앗아 전부 말줄임표가 된다. }
    D2D.DrawTextRect(Rect(LCapLeft, 0, LRightEdge, LHdrH), LCap, taLeftJustify, LHeaderFg);
    PopPartStyleFont(D2D, Font.Name, Font.Size);
  end;

  { 바닥글 — 선택 개수 등 상태 문구. 머리글과 같은 부분 스타일 어휘를 쓴다. }
  if FShowFooter then
  begin
    var LFooterStyle := ResolvedPartStyle('footer', ssNormal);
    PushPartStyleFont(D2D, LFooterStyle, Font.Name, Font.Size);
    var LFooterBg: TColor;
    ResolveStyleColor(LFooterStyle.Bg, Theme('grid.header.bg'), LFooterBg);

    var LFooterFg: TColor;
    ResolveStyleColor(LFooterStyle.Fg, Theme('text.secondary'), LFooterFg);

    var LFooterBorder: TColor;
    ResolveStyleColor(LFooterStyle.BorderColor, Theme('border'), LFooterBorder);

    var LFtrTop := ContentBottom;
    D2D.FillRect(Rect(0, LFtrTop, ClientWidth, ClientHeight), LFooterBg);
    D2D.DrawLine(0, LFtrTop, ClientWidth, LFtrTop, LFooterBorder, 1.0, 1.0);

    var LFtrPad := MulDiv(FTextPadding, CurrentPPI, 96);

    { 개수는 오른쪽 끝에 붙인다 — 목록이 늘고 줄어도 숫자가 제자리에 있어야 눈이 따라간다.
      왼쪽은 앱이 덧붙이는 문구(FooterCaption) 자리다. }
    if FFooterCaption <> '' then
    begin
      D2D.DrawTextRect(Rect(LFtrPad, LFtrTop, ClientWidth - LFtrPad, ClientHeight),
        FFooterCaption, taLeftJustify, LFooterFg);
    end;

    D2D.DrawTextRect(Rect(LFtrPad, LFtrTop, ClientWidth - LFtrPad, ClientHeight),
      FooterCountText, taRightJustify, LFooterFg);
    PopPartStyleFont(D2D, Font.Name, Font.Size);
  end;

  { 테두리 — Border.Color 를 정해 두면 그 색이 이긴다(스타일시트·Theme('border') 폴백보다
    우선). clNone(기본)이면 종전과 똑같이 스타일→테마 색을 쓴다.

    주의: <b><c>Border.Visible</c> 을 <u>본다</u></b> — 무시하면 탭 안에 목록을 끼우고
      <c>Border.Visible := False</c> 로 꺼도 <b>탭 바로 아래 가로선</b>이 남아, 원인을 페이지
      컨트롤 쪽에서 찾게 된다.
    주의: 배경과 같은 색을 넣어 지우던 기존 쓰임(카드 안의 목록)은 그대로 된다. }
  if not Border.Visible then
  begin
    DrawOverlay;
    PaintScrollBars(D2D);

    Exit;
  end;

  if Border.Color <> clNone then
  begin
    LBorderColor := Border.Color;
  end;

  D2D.DrawRect(ClientRect, LBorderColor, 0.6);

  DrawOverlay;

  { 오버레이 스크롤바 — 호버 && 오버플로 시에만 썸 표시 }
  PaintScrollBars(D2D);
end;

procedure TCustomListBox.DrawOverlay;
begin
end;

procedure TCustomListBox.Resize;
begin
  inherited;

  UpdateContentSize;
end;

procedure TCustomListBox.DefaultHandler(var AMessage);
begin
  if HandleListMessage(Self, TMessage(AMessage)) then
    Exit;

  inherited DefaultHandler(AMessage);
  RefuseListMessage(TMessage(AMessage));
end;

{ ---- Win32 목록의 메시지 ---- }

function TCustomListBox.MessageItemCount: Integer;
begin
  Result := ItemCount;
end;

function TCustomListBox.MessageItemText(AIndex: Integer): string;
begin
  Result := ItemAt(AIndex).Caption;
end;

function TCustomListBox.MessageItemsOwned: Boolean;
begin
  Result := CanModifyItems;
end;

function TCustomListBox.AddMessageItem(const AText: string): Integer;
begin
  Result := FItems.Add(AText).Index;
end;

procedure TCustomListBox.InsertMessageItem(AIndex: Integer; const AText: string);
begin
  InsertItemAt(AIndex, AText);
end;

procedure TCustomListBox.DeleteMessageItem(AIndex: Integer);
begin
  RemoveItemAt(AIndex);
end;

procedure TCustomListBox.ClearMessageItems;
begin
  if CanModifyItems then
    Clear
  else
    VirtualCount := 0;
end;

function TCustomListBox.GetMessageItemData(AIndex: Integer): NativeInt;
begin
  Result := NativeInt(Pointer(ItemObject(AIndex)));
end;

procedure TCustomListBox.SetMessageItemData(AIndex: Integer; AValue: NativeInt);
begin
  FItems[AIndex].Data := TObject(Pointer(AValue));
end;

function TCustomListBox.GetMessageItemIndex: Integer;
begin
  Result := CurrentRow;
end;

procedure TCustomListBox.SetMessageItemIndex(AValue: Integer);
begin
  SelectedIndex := AValue;
end;

function TCustomListBox.SelectsMany: Boolean;
begin
  Result := FMultiSelect;
end;

function TCustomListBox.IsItemChosen(AIndex: Integer): Boolean;
begin
  Result := GetSelected(AIndex);
end;

procedure TCustomListBox.ChooseItem(AIndex: Integer; AValue: Boolean);
begin
  SetSelected(AIndex, AValue);
  if AValue then
    AnchorRow := AIndex;
end;

procedure TCustomListBox.ChooseAll(AValue: Boolean);
begin
  if AValue then
    SelectAll
  else
    ClearSelection;
end;

function TCustomListBox.GetSelectionAnchor: Integer;
begin
  Result := if FMultiSelect and (AnchorRow < ItemCount) then AnchorRow else CurrentRow;
end;

procedure TCustomListBox.SetSelectionAnchor(AValue: Integer);
begin
  AnchorRow := AValue;
end;

function TCustomListBox.IsItemShown(AIndex: Integer): Boolean;
begin
  var LRow := ItemClientRect(AIndex);
  if InColumns then
  begin
    Exit((LRow.Right > 0) and (LRow.Left < ColumnArea.X));
  end;

  Result := (LRow.Bottom > EffectiveHeaderHeight) and (LRow.Top < ContentBottom);
end;

function TCustomListBox.NearestItem(AX, AY: Integer; out AInside: Boolean): Integer;
begin
  var LFirst := EffectiveHeaderHeight;
  var LLast := ContentBottom - 1;
  AInside := (AX >= 0) and (AX < ClientWidth) and (AY >= LFirst) and (AY <= LLast);
  if InColumns then
  begin
    LLast := LFirst + ColumnRows * FItemHeight - 1;
    Result := ItemAtPoint(Max(0, Min(AX, ColumnArea.X - 1)), Max(LFirst, Min(AY, LLast)));
  end
  else
  begin
    Result := ItemAtY(Max(LFirst, Min(AY, LLast)));
  end;

  if Result < 0 then
  begin
    AInside := False;
    Result := ItemCount - 1;
  end;
end;

function TCustomListBox.GetLineHeight(AIndex: Integer): Integer;
begin
  Result := if (AIndex >= 0) and (AIndex < ItemCount) then ItemHeightAt(AIndex) else FItemHeight;
end;

procedure TCustomListBox.SetLineHeight(AValue: Integer);
begin
  ItemHeight := AValue;
end;

function TCustomListBox.SetVirtualItemCount(AValue: Integer): Boolean;
begin
  Result := (AValue >= 0) and (VirtualMode or Assigned(FOnGetItem));
  if Result then
    VirtualCount := AValue;
end;

procedure TCustomListBox.InsertItemAt(AIndex: Integer; const ACaption: string);
begin
  { 주의: TCollection.Insert 는 <b>그 자리에</b> 새 항목을 만든다 — Add 후 Move 가 아니다. }
  var LItem := FItems.Insert(AIndex) as TListItem;
  { 준 자리를 지킨다 — Sorted 여도 }
  LItem.FCaption := ACaption;
  LItem.Changed(False);
  Invalidate;
end;

procedure TCustomListBox.RemoveItemAt(AIndex: Integer);
begin
  FItems.Delete(AIndex);
  FHoverIndex := -1;
  ChangeHotPart(NO_PART);
  UpdateContentSize;
  Invalidate;
end;

{ ---- 가로 스크롤 ---- }

function TCustomListBox.GetScrollWidth: Integer;
begin
  Result := FScrollWidth;
end;

procedure TCustomListBox.SetScrollWidth(AValue: Integer);
begin
  AValue := Max(0, AValue);
  if FScrollWidth = AValue then
    Exit;

  FScrollWidth := AValue;
  { 목록은 세로 바만 켠 채로 태어난다. 바를 아예 끈 목록(sbvNone)은 그대로 둔다 }
  if (FScrollWidth > 0) and (ScrollBarVisible = sbvVertical) then
    ScrollBarVisible := sbvBoth
  else
  if (FScrollWidth = 0) and (FColumns = 0) and (ScrollBarVisible = sbvBoth) then
    ScrollBarVisible := sbvVertical;
  UpdateContentSize;
  Invalidate;
end;

function TCustomListBox.ContentExtent: Integer;
begin
  if InColumns then
  begin
    Exit(ColumnsExtent);
  end;

  Result := if FShowCheckBoxes and (FCheckStyle = lcsSwitch) then 0 else FScrollWidth;
end;

function TCustomListBox.ContentShift: Integer;
begin
  Result := if ContentExtent > 0 then ScrollLeft else 0;
end;

function TCustomListBox.EnsureItemTops: Boolean;
begin
  { 주의: 가상 모드에서도 누적 높이를 든다. 들지 않으면 그리기·마우스 이동·내용 높이가 매번 0번부터 전 항목을
    이벤트로 물어, 항목이 많을수록 마우스를 움직이는 것만으로 멈춘다. 가상 항목의 높이가 달라지면(설명·구분선)
    VirtualItemsChanged 로 알려야 한다 — 줄 수가 같으면 컨트롤은 알 길이 없다. }
  var LCount := ItemCount;
  if FItemTopsValid and (Length(FItemTops) = LCount + 1) and
    (FItemTopsHeight = FItemHeight) and (FItemTopsPPI = CurrentPPI) then
  begin
    if FContentSizeStale then
    begin
      PushContentSize;
    end;

    Exit(True);
  end;

  // 누적 높이를 다시 짠다 — 같은 주기로 드는 가상 모드의 캐시(아이콘 유무·셀 수 있는 항목 수)도 버린다.
  if VirtualMode then
  begin
    FHasIconValid := False;
    FVirtCheckableValid := False;
  end;

  SetLength(FItemTops, LCount + 1);
  FItemTops[0] := 0;
  for var I := 0 to LCount - 1 do
  begin
    FItemTops[I + 1] := FItemTops[I] + ItemHeightAt(I);
  end;

  FItemTopsHeight := FItemHeight;
  FItemTopsPPI := CurrentPPI;
  FItemTopsValid := True;
  Result := True;

  if FContentSizeStale then
  begin
    PushContentSize;
  end;
end;

procedure TCustomListBox.PushContentSize;
begin
  FContentSizeStale := False;

  { 콘텐츠 크기는 베이스로 — SyncViewport 가 핸들/PPI/뷰포트를 처리한다.
    핸들 없을 때 ClientWidth 접근은 핸들을 강제 생성 → 부모 미설정 시 "no parent window".
    콘텐츠 폭은 Paint 에서 실제 ClientWidth 로 재설정되므로 핸들 없으면 0 으로 둔다. }
  var LWidth := 0;
  if HandleAllocated then
  begin
    LWidth := ClientWidth;
  end;

  SetContentSize(Max(LWidth, ContentExtent), if InColumns then GetContentHeight else FItemTops[High(FItemTops)]);
end;

function TCustomListBox.ItemIndexAtContentY(AContentY: Integer): Integer;
begin
  var LCount := Length(FItemTops) - 1;
  if (AContentY < 0) or (LCount <= 0) or (AContentY >= FItemTops[LCount]) then
  begin
    Exit(-1);
  end;

  // FItemTops[LLo] <= AContentY < FItemTops[LHi] 를 지키며 좁힌다.
  var LLo := 0;
  var LHi := LCount;
  while LHi - LLo > 1 do
  begin
    var LMid := (LLo + LHi) div 2;
    if FItemTops[LMid] <= AContentY then
    begin
      LLo := LMid;
    end
    else
    begin
      LHi := LMid;
    end;
  end;

  Result := LLo;
end;

procedure TCustomListBox.SyncContentSize;
begin
  if csDestroying in ComponentState then
  begin
    Exit;
  end;

  var LWidth := 0;
  if HandleAllocated then
  begin
    LWidth := ClientWidth;
  end;

  SetContentSize(Max(LWidth, ContentExtent), GetContentHeight);
end;

procedure TCustomListBox.UpdateContentSize;
begin
  if csDestroying in ComponentState then
  begin
    Exit;
  end;

  { 배치가 바뀌었다는 통지다 — 누적 높이를 버린다. 다시 재는 것은 그 값을 처음 쓸 때다(그리기, 위치 찾기, 스크롤:
    모두 EnsureItemTops 를 거친다). 여기서 바로 재면 항목을 하나 넣을 때마다 전체를 다시 더해, 8,000개를 넣는 데
    3.6초가 걸렸다(항목 수의 제곱). }
  FItemTopsValid := False;
  FHasIconValid := False;
  FContentSizeStale := True;

  if HandleAllocated then
  begin
    Invalidate;
  end;
end;

procedure TCustomListBox.WMGetDlgCode(var AMsg: TWMGetDlgCode);
begin
  { Enter·Esc 는 대화상자의 기본·취소 단추가 먼저다(델파이의 목록과 같다). 받을 단추가 없으면 KeyDown 까지 온다 }
  AMsg.Result := DLGC_WANTARROWS or DLGC_WANTCHARS;
end;

procedure TCustomListBox.CMWantSpecialKey(var AMsg: TWMKey);
begin
  inherited;
  { OnCancel 을 단 목록(드롭다운·팝업 안)은 Esc 를 스스로 쓴다 }
  if (AMsg.CharCode = VK_ESCAPE) and Assigned(FOnCancel) then
    AMsg.Result := 1;
end;

function TCustomListBox.FindItem(const AText: string; AStart: Integer): Integer;
begin
  if VirtualMode and Assigned(FOnDataFind) then
  begin
    Exit(DataFind(AText));
  end;

  Result := FindItemText(ItemCount, AStart, AText, False,
    function(AIndex: Integer): string
    begin
      Result := ItemAt(AIndex).Caption;
    end);
end;

function TCustomListBox.FindExact(const AText: string; AStart: Integer): Integer;
begin
  Result := FindItemText(ItemCount, AStart, AText, True,
    function(AIndex: Integer): string
    begin
      Result := ItemAt(AIndex).Caption;
    end);
end;

function TCustomListBox.SelectString(const AText: string): Boolean;
begin
  var LIndex := FindItem(AText);
  Result := LIndex >= 0;
  if Result then
  begin
    SelectedIndex := LIndex;
  end;
end;

function TCustomListBox.ItemRect(AIndex: Integer): TRect;
begin
  Result := ItemClientRect(AIndex);
end;

procedure TCustomListBox.SelectRange(AFrom, ATo: Integer; AValue: Boolean);
begin
  if not FMultiSelect then
  begin
    Exit;
  end;

  for var I := Max(0, Min(AFrom, ATo)) to Min(ItemCount - 1, Max(AFrom, ATo)) do
  begin
    if not AValue or IsPickable(I) then
    begin
      SetItemSelected(I, AValue);
    end;
  end;

  Invalidate;
end;

function TCustomListBox.SelectedIndices: TArray<Integer>;
begin
  SetLength(Result, ItemCount);
  var LCount := 0;
  for var I := 0 to ItemCount - 1 do
  begin
    if GetSelected(I) then
    begin
      Result[LCount] := I;
      Inc(LCount);
    end;
  end;

  SetLength(Result, LCount);
end;

function TCustomListBox.GetTopIndex: Integer;
begin
  if InColumns then
  begin
    { 맨 왼쪽에 다 보이는 열의 첫 항목 }
    Exit(Min(Max(0, ItemCount - 1), ((ScrollLeft + ColumnWidth - 1) div ColumnWidth) * ColumnRows));
  end;

  EnsureItemTops;
  Result := Max(0, ItemIndexAtContentY(ScrollTop));
end;

procedure TCustomListBox.SetTopIndex(AValue: Integer);
begin
  if (AValue < 0) or (AValue >= ItemCount) then
  begin
    Exit;
  end;

  if InColumns then
  begin
    EnsureItemTops;
    ScrollLeft := (AValue div ColumnRows) * ColumnWidth;
    Exit;
  end;

  EnsureItemTops;
  ScrollTop := FItemTops[AValue];
end;

function TCustomListBox.ItemClientRect(AIndex: Integer): TRect;
begin
  Result := TRect.Empty;
  if (AIndex < 0) or (AIndex >= ItemCount) then
  begin
    Exit;
  end;

  if InColumns then
  begin
    var LLeft := (AIndex div ColumnRows) * ColumnWidth - ScrollLeft;
    var LCellTop := EffectiveHeaderHeight + (AIndex mod ColumnRows) * FItemHeight;
    Exit(Rect(LLeft, LCellTop, LLeft + ColumnWidth, LCellTop + FItemHeight));
  end;

  var LTop := ContentTop;
  if EnsureItemTops then
  begin
    Inc(LTop, FItemTops[AIndex]);
  end
  else
  begin
    for var I := 0 to AIndex - 1 do
    begin
      LTop := LTop + ItemHeightAt(I);
    end;
  end;

  Result := Rect(0, LTop, ClientWidth, LTop + ItemHeightAt(AIndex));
end;

function TCustomListBox.IsPickable(AIndex: Integer): Boolean;
begin
  Result := (AIndex >= 0) and (AIndex < ItemCount) and not ItemAt(AIndex).IsSeparator and
    not ItemAt(AIndex).IsGroupHeader and ItemAt(AIndex).Enabled;
end;

procedure TCustomListBox.PickMulti(AIndex: Integer; AShift: TShiftState);
begin
  if not IsPickable(AIndex) then
  begin
    Exit;
  end;

  if (ssShift in AShift) then
  begin
    var LAnchor := AnchorRow;
    if (LAnchor < 0) or (LAnchor >= ItemCount) then
    begin
      LAnchor := CurrentRow;
    end;

    if LAnchor < 0 then
    begin
      LAnchor := AIndex;
    end;

    AnchorRow := LAnchor;
    if not (ssCtrl in AShift) then
    begin
      for var I := 0 to ItemCount - 1 do
      begin
        SetItemSelected(I, False);
      end;
    end;

    for var I := System.Math.Min(LAnchor, AIndex) to System.Math.Max(LAnchor, AIndex) do
    begin
      if IsPickable(I) then
      begin
        SetItemSelected(I, True);
      end;
    end;
  end
  else
  if ssCtrl in AShift then
  begin
    SetItemSelected(AIndex, not GetSelected(AIndex));
    AnchorRow := AIndex;
  end
  else
  begin
    for var I := 0 to ItemCount - 1 do
    begin
      SetItemSelected(I, False);
    end;

    SetItemSelected(AIndex, True);
    AnchorRow := AIndex;
  end;
end;

procedure TCustomListBox.PickByKey(AIndex: Integer; AShift: TShiftState);
begin
  if FMultiSelect and not ((ssCtrl in AShift) and not (ssShift in AShift)) then
  begin
    PickMulti(AIndex, AShift);
  end;

  SelectByKey(AIndex);
end;

procedure TCustomListBox.KeyPress(var AKey: Char);
const
  TYPEAHEAD_RESET_MS = 1000;
begin
  inherited;

  if FreedInEvent then
  begin
    Exit;
  end;

  if (AKey < ' ') or (ItemCount = 0) then
  begin
    Exit;
  end;

  var LNow := Winapi.Windows.GetTickCount;
  if (FTypeAhead <> '') and (LNow - FTypeAheadTick > TYPEAHEAD_RESET_MS) then
  begin
    FTypeAhead := '';
  end;

  FTypeAheadTick := LNow;

  { 같은 글자를 거듭 치면 그 글자로 시작하는 항목을 차례로 돈다(윈도우 목록과 같다) }
  var LPrefix := FTypeAhead + AKey;
  var LStart := CurrentRow + 1;
  if (Length(FTypeAhead) = 1) and SameText(FTypeAhead, string(AKey)) then
  begin
    LPrefix := string(AKey);
  end
  else
  if FTypeAhead <> '' then
  begin
    { 접두어를 늘려 가는 중이면 지금 고른 행부터 본다 }
    LStart := System.Math.Max(CurrentRow, 0);
  end;

  var LFound := -1;
  { 앱이 찾아 주면 줄마다 묻지 않는다. 바로 다음 줄도 맞으면 그 줄이 먼저다 — 앱은 늘 첫 줄을 답한다 }
  var LAsksApp := VirtualMode and Assigned(FOnDataFind);
  for var I := 0 to if LAsksApp then 0 else ItemCount - 1 do
  begin
    var LIdx := (LStart + I) mod ItemCount;
    if IsPickable(LIdx) and SameText(Copy(ItemAt(LIdx).Caption, 1, Length(LPrefix)), LPrefix) then
    begin
      LFound := LIdx;
      Break;
    end;
  end;

  if LAsksApp and (LFound < 0) then
  begin
    LFound := DataFind(LPrefix);
    if (LFound >= 0) and not IsPickable(LFound) then
    begin
      LFound := -1;
    end;
  end;

  if LFound >= 0 then
  begin
    FTypeAhead := LPrefix;
    PickByKey(LFound, []);
    AKey := #0;
  end
  else
  if Length(LPrefix) > 1 then
  begin
    FTypeAhead := '';
  end;
end;

procedure TCustomListBox.SelectByKey(AIndex: Integer);
begin
  CurrentRow := AIndex;
  EnsureItemVisible(CurrentRow);
  Invalidate;

  DoSelect(CurrentRow);
  { Windows' list: a line chosen with a key is a click too }
  if not FreedInEvent then
  begin
    Click;
  end;
end;

procedure TCustomListBox.SelectItemByUIA(AIndex: Integer);
begin
  if (AIndex < 0) or (AIndex >= ItemCount) then
  begin
    Exit;
  end;

  if ItemAt(AIndex).IsSeparator or not ItemAt(AIndex).Enabled then
  begin
    Exit;
  end;

  CurrentRow := AIndex;
  EnsureItemVisible(CurrentRow);
  Invalidate;

  { 익명 메서드 필드는 지역 복사 후 호출 — 실행 중 자기해제(UAF) 방지 }
  ItemAt(AIndex).DoSelect;
  DoSelect(CurrentRow);
end;

function TCustomListBox.UIARole: TUIARole;
begin
  Result := urList;
end;

function TCustomListBox.AgentOptions: TArray<string>;
begin
  Result := nil;

  for var I := 0 to ItemCount - 1 do
  begin
    var LItem := ItemAt(I);

    { 구분선은 고를 수 없다 — 캡션이 비어 있어도 선택지 자리를 차지하면 안 된다. }
    if LItem.IsSeparator then
    begin
      Continue;
    end;

    Result := Result + [LItem.Caption];
  end;
end;

function TCustomListBox.UIAName: string;
begin
  Result := Hint;
  if Result = '' then
  begin
    Result := Name;
  end;
end;

function TCustomListBox.UIAValue: string;
begin
  Result := '';
end;

function TCustomListBox.UIAPatterns: TUIAPatterns;
begin
  Result := [upSelection, upScroll];
end;

function TCustomListBox.UIAEnabled: Boolean;
begin
  Result := Enabled;
end;

procedure TCustomListBox.UIAInvoke;
begin
  // 리스트 루트는 Invoke 대상 아님(no-op).
end;

function TCustomListBox.UIAToggleState: TUIAToggle;
begin
  Result := utOff;
end;

procedure TCustomListBox.UIAToggle;
begin
  // no-op.
end;

function TCustomListBox.UIAReadOnly: Boolean;
begin
  Result := True;
end;

procedure TCustomListBox.UIASetValue(const AValue: string);
begin
  // no-op.
end;

function TCustomListBox.UIASelectedElements: TUIAElements;
begin
  { 주의: UIAElements 는 뷰포트에 걸치는 항목만 담는다(관례). 선택 항목이 스크롤 밖이면
    GetSelection 이 "선택 없음"으로 읽히므로, 여기서는 화면 여부와 무관하게 낸다.
    경계는 화면 밖 좌표가 될 수 있고 그것이 정확한 보고다. }
  Result := nil;

  if (CurrentRow < 0) or (CurrentRow >= ItemCount) then
  begin
    Exit;
  end;

  if ItemAt(CurrentRow).IsSeparator then
  begin
    Exit;
  end;

  var LRow := ItemClientRect(CurrentRow);
  var LTopLeft := ClientToScreen(LRow.TopLeft);
  var LBotRight := ClientToScreen(LRow.BottomRight);

  SetLength(Result, 1);
  Result[0] := Default(TUIAElement);
  Result[0].Id := CurrentRow;
  Result[0].ParentId := -1;
  Result[0].Role := urListItem;
  Result[0].Name := ItemAt(CurrentRow).Caption;
  Result[0].Bounds := TRect.Create(LTopLeft.X, LTopLeft.Y, LBotRight.X, LBotRight.Y);
  Result[0].Patterns := [upSelectionItem, upInvoke];
  Result[0].Row := -1;
  Result[0].Col := -1;
  Result[0].Selected := True;
  Result[0].Enabled := ItemAt(CurrentRow).Enabled;
  Result[0].Level := -1;
end;

function TCustomListBox.UIAElements: TUIAElements;
var
  LList: TList<TUIAElement>;
begin
  // 프로바이더가 메인 스레드에서 호출한다(VCL 접근 안전). 값복사 스냅샷을 반환한다.
  Result := nil;
  if ItemCount = 0 then
  begin
    Exit;
  end;

  LList := TList<TUIAElement>.Create;
  try
    { 주의: 항목이 적으면 <b>전부</b> 낸다 — 스크롤 밖을 빼면 "세 번째를 고르라"가
      스크롤 위치에 따라 갈리고, 선택 통지도 반쪽이 된다(통지는 가는데 클라이언트가
      그 항목을 못 찾는다). 많으면 종전대로 화면에 걸친 것만 — 성능 때문이다. }
    var LEmitAll := UIAEmitAll(ItemCount);

    var LHdrH := EffectiveHeaderHeight;
    var LY := ContentTop;
    for var I := 0 to ItemCount - 1 do
    begin
      var LItemH := ItemHeightAt(I);

      { 구분선은 언제나 뺀다 — 장식이라 고를 수 없다. }
      if ItemAt(I).IsSeparator then
      begin
        LY := LY + LItemH;
        Continue;
      end;

      if InColumns and not LEmitAll and not IsItemShown(I) then
      begin
        Continue;
      end;

      // 뷰포트 밖(위/아래)은 스킵 — 머리글에 가린 행도 보이지 않는 것으로 친다.
      if not InColumns and not LEmitAll and (LY + LItemH <= LHdrH) then
      begin
        LY := LY + LItemH;
        Continue;
      end;

      if not InColumns and not LEmitAll and (LY >= ContentBottom) then
      begin
        Break;
      end;

      var LClientRect := if InColumns then ItemClientRect(I) else Rect(0, LY, ClientWidth, LY + LItemH);
      var LTopLeft := ClientToScreen(LClientRect.TopLeft);
      var LBotRight := ClientToScreen(LClientRect.BottomRight);

      var LElement := Default(TUIAElement);
      LElement.Id := I;
      LElement.Role := urListItem;
      LElement.Name := ItemAt(I).Caption;
      LElement.Value := '';
      LElement.Bounds := TRect.Create(LTopLeft.X, LTopLeft.Y, LBotRight.X, LBotRight.Y);
      LElement.Patterns := [upSelectionItem, upInvoke];
      LElement.Row := -1;
      LElement.Col := -1;
      LElement.Selected := ShownSelected(I, ItemAt(I));
      LElement.Enabled := ItemAt(I).Enabled;
      LElement.Level := -1;
      LElement.ParentId := -1;

      LList.Add(LElement);

      LY := LY + LItemH;
    end;

    Result := LList.ToArray;
  finally
    LList.Free;
  end;
end;

procedure TCustomListBox.UIAElementInvoke(const AId: Integer);
begin
  // 항목 활성화 = 선택 경로(리스트박스는 선택이 곧 활성화).
  SelectItemByUIA(AId);
end;

procedure TCustomListBox.UIAElementSelect(const AId: Integer);
begin
  SelectItemByUIA(AId);
end;

procedure TCustomListBox.UIAElementExpand(const AId: Integer; AExpand: Boolean);
begin
  // 리스트 항목은 확장/축소 개념 없음(no-op).
end;

function TCustomListBox.UIASelected: Boolean;
begin
  // 리스트 루트는 선택 항목형 컨트롤 아님(Selection 컨테이너).
  Result := False;
end;

procedure TCustomListBox.UIASelectSelf;
begin
  // 선택 항목형 컨트롤 아님(no-op).
end;

procedure TCustomListBox.UIAElementToggle(const AId: Integer);
begin
  // 리스트 항목은 체크 토글 개념 없음(no-op).
end;

function TCustomListBox.UIARange: TUIARange;
begin
  // 리스트박스는 RangeValue 패턴 미지원(Selection 패턴 사용) — 기본값(전부 0) 반환.
  Result := Default(TUIARange);
end;

procedure TCustomListBox.UIARangeSetValue(const AValue: Double);
begin
  // 리스트박스는 RangeValue 패턴 미지원 — 무동작.
end;

function TCustomListBox.UIAExpanded: Boolean;
begin
  // ExpandCollapse 패턴 미지원(no-op).
  Result := False;
end;

procedure TCustomListBox.UIAExpandSelf(const AExpand: Boolean);
begin
  // no-op.
end;

{$ENDREGION}

{$REGION 'TListBox (IEditTarget)'}
function TCustomListBox.CanCut: Boolean;
begin
  Result := False;
end;

function TCustomListBox.CanCopy: Boolean;
begin
  Result := False;
end;

function TCustomListBox.CanPaste: Boolean;
begin
  Result := False;
end;

function TCustomListBox.CanDelete: Boolean;
begin
  Result := SelectedCount > 0;
end;

function TCustomListBox.CanSelectAll: Boolean;
begin
  Result := MultiSelect and (Count > 0);
end;

procedure TCustomListBox.EditCut;
begin
end;

procedure TCustomListBox.EditCopy;
begin
end;

procedure TCustomListBox.EditPaste;
begin
end;

procedure TCustomListBox.EditDelete;
begin
  DeleteSelected;
end;

procedure TCustomListBox.EditSelectAll;
begin
  SelectAll;
end;
{$ENDREGION}

initialization
  { 폼 파일에서 클래스 이름으로 찾도록(GetClass) 등록한다 - Vcl.Labels 의 주석 참고. }
  RegisterClasses([TListBox]);

end.
