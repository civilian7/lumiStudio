/// <summary>
///   D2D-based general list control. Supports the 4 view styles Report/LargeIcon/SmallIcon/List, column headers,
///   sorting, a virtual icon hook, selection/hover and keyboard navigation.
/// </summary>
unit Vcl.ListView;

interface

{$REGION 'uses'}
uses
  Vcl.ControlCommands,
  Vcl.ActionTargets,
  System.UITypes,
  System.SysUtils,
  Vcl.Clipbrd,
  System.Classes,
  System.Math,
  System.Types,
  System.Generics.Collections,
  System.Generics.Defaults,
  Winapi.Windows,
  Winapi.Messages,
  Winapi.D2D1,
  Vcl.WinControls,
  Vcl.Controls,
  Vcl.Direct2D,
  Vcl.Glyphs,
  Vcl.ImgList,
  Vcl.Canvas,        { TCanvasBase: canvas of IPrintable.PrintPage }
  Vcl.Printers,         { IPrintable: printing contract }
  Vcl.ScrollControl,
  Vcl.ItemSearch,
  Vcl.Themes,
  Vcl.EditTarget,     { IEditTarget }
  Vcl.Edit,
  Vcl.UIAProvider,
  Vcl.Color;
{$ENDREGION}

type
  /// <summary>
  ///   One display row: an item or a group header.
  /// </summary>
  /// <remarks>
  ///   Warning: with groups on, there are more rows on screen than items. From then on "row" and "item" differ, and
  ///   mixing them mistakes headers for items and selects or deletes the wrong line —
  ///   so row ↔ item conversion is gathered in this one list.
  /// </remarks>
  TListViewRow = record
    /// <summary>Whether this row is a group header.</summary>
    IsHeader: Boolean;
    /// <summary><c>Items</c> index for an item row, -1 for a header.</summary>
    ItemIndex: Integer;
    /// <summary>Group name (value of the group column) for a header, empty string for an item row.</summary>
    GroupText: string;
  end;

  /// <summary>Display style of TListView.</summary>
  TListViewStyle = (
    lvsLargeIcon,
    lvsSmallIcon,
    lvsList,
    lvsReport
  );

  /// <summary>Event handler type passing a list item index.</summary>
  TListItemEvent = procedure(ASender: TObject; AIndex: Integer) of object;

  /// <summary>
  ///   Handler type used to draw cell text yourself in Report mode.
  /// </summary>
  /// <remarks>
  ///   Warning: called after the control has already drawn background, alternate rows, selection/hover highlight,
  ///   icon and grid lines — the app only puts the text on, and <c>AHandled := True</c> skips only the default text
  ///   output.
  ///   (This differs from <c>TListBox.OnPaintItem</c>, which takes over the whole item. There, <c>AHandled := True</c>
  ///   even removes the delete button.)
  /// </remarks>
  TListViewDrawCellEvent = procedure(ASender: TObject; AD2D: TD2DCanvas;
    ARow, AColumn: Integer; const ARect: TRect; const AText: string;
    AAlignment: TAlignment; AColor: TColor; var AHandled: Boolean) of object;

  /// <summary>Column sort direction. Each header press cycles ascending → descending → none.</summary>
  TListSortDirection = (
    lsdNone,
    lsdAscending,
    lsdDescending
  );

  /// <summary>
  ///   One sort level. Stacking several compares in order 1st → 2nd priority (the next level is looked at only
  ///   when the earlier values are equal).
  /// </summary>
  TListSortLevel = record
    Col: Integer;
    Dir: TListSortDirection;
  end;

  /// <summary>
  ///   Column definition of TListView. Decides header and cell width in Report mode.
  /// </summary>
  TListColumn = class(TCollectionItem)
  private
    FAlignment: TAlignment;
    FCaption: string;
    FWidth: Integer;
    procedure SetAlignment(AValue: TAlignment);
    procedure SetCaption(const AValue: string);
    procedure SetWidth(AValue: Integer);
  public
    constructor Create(ACollection: TCollection); override;
  published
    { Warning: must be published for the designer collection editor and the form file streaming to carry the values —
      in public, captions and widths of created columns silently disappear. }

    /// <summary>Horizontal cell text alignment (Report mode). Default taLeftJustify. taRightJustify for size columns etc.</summary>
    property Alignment: TAlignment read FAlignment write SetAlignment default taLeftJustify;
    /// <summary>Caption shown in the column header.</summary>
    property Caption: string read FCaption write SetCaption;
    /// <summary>Column width (logical pixels at 96 DPI). Default 80.</summary>
    property Width: Integer read FWidth write SetWidth default 80;
  end;

  /// <summary>
  ///   Collection of TListColumn. Columns are added/edited at design time.
  /// </summary>
  TListColumns = class(TControlOwnedCollection)
  private
    function  GetColumn(AIndex: Integer): TListColumn;
  protected
    procedure Update(AItem: TCollectionItem); override;
  public
    constructor Create(AOwner: TPersistent);
    /// <summary>Adds a column and returns it.</summary>
    function  Add: TListColumn; overload;
    /// <summary>Adds a column with title, width and alignment (for code assembly).</summary>
    /// <param name="ACaption">Header text.</param>
    /// <param name="AWidth">Column width (96 DPI logical px, default 80).</param>
    /// <param name="AAlignment">Cell alignment (default left).</param>
    /// <returns>The added column.</returns>
    function  Add(const ACaption: string; AWidth: Integer = 80;
      AAlignment: TAlignment = taLeftJustify): TListColumn; overload;
    /// <summary>Accesses a column by index.</summary>
    property Columns[AIndex: Integer]: TListColumn read GetColumn; default;
  end;

  TListItems = class;

  /// <summary>An individual item of TListView.</summary>
  TListItem = class(TCollectionItem)
  private
    FCaption: string;
    FChecked: Boolean;
    FData: TObject;
    FIconName: string;
    FImageIndex: Integer;
    FOwnsData: Boolean;
    FSelected: Boolean;
    FSeq: Integer;      // adding order: the key to restoring the original order when sorting is removed
    FSubItems: TStrings;
    procedure SetCaption(const AValue: string);
    procedure SetChecked(AValue: Boolean);
    procedure SetIconName(const AValue: string);
    procedure SetImageIndex(AValue: Integer);
    procedure SetSubItems(AValue: TStrings);
  protected
    function  GetDisplayName: string; override;
    procedure SetCollection(AValue: TCollection); override;
  public
    constructor Create(ACollection: TCollection); override;
    destructor Destroy; override;

    /// <summary>User-defined data object.</summary>
    property Data: TObject read FData write FData;
    /// <summary>If True, Data is freed automatically in the destructor.</summary>
    property OwnsData: Boolean read FOwnsData write FOwnsData;
    /// <summary>Scrolls only as much as needed for the item to be visible. Always True, as in Delphi.</summary>
    /// <param name="APartialOK">If True, does not scroll when even part of the item is visible.</param>
    function MakeVisible(APartialOK: Boolean): Boolean;
  published
    /// <summary>Caption shown in the first column.</summary>
    property Caption: string read FCaption write SetCaption;
    /// <summary>
    ///   Texts from the 2nd column on. SubItems[0] = 2nd column value.
    ///   Used in Report mode.
    /// </summary>
    property SubItems: TStrings read FSubItems write SetSubItems;
    /// <summary>Icon image index. No icon if -1.</summary>
    property ImageIndex: Integer read FImageIndex write SetImageIndex default -1;
    /// <summary>
    ///   SVG icon name (global registry key). If <see cref="ImageIndex"/> is valid, it takes precedence.
    /// </summary>
    property IconName: string read FIconName write SetIconName;
    /// <summary>
    ///   Check state. Shown only when <see cref="TListView.ShowCheckBoxes"/> is on.
    /// </summary>
    property Checked: Boolean read FChecked write SetChecked default False;

  public
    /// <summary>
    ///   Selection state. Kept in single selection too, so drawing and lookups always see this value.
    /// </summary>
    /// <remarks>
    ///   Do not assign directly; use <see cref="TListView.SelectedIndex"/> or <c>SelectItem</c>/<c>ClearSelection</c>
    ///   — so it does not fall out of step with anchor and focus.
    /// </remarks>
    property Selected: Boolean read FSelected write FSelected;
    /// <summary>
    ///   Adding order (from 0). Removing sorting returns to this order.
    /// </summary>
    /// <remarks>
    ///   Warning: sorting rearranges the list in place, so without this value there is no way back to "no sort" — the
    ///   third state of 3-state sorting requires remembering the original order.
    /// </remarks>
    property Seq: Integer read FSeq;
  end;

  /// <summary>Just before editing an item name. With <c>AAllowEdit</c> set <c>False</c>, the editor does not appear.</summary>
  TListViewEditingEvent = procedure(ASender: TObject; AItem: TListItem; var AAllowEdit: Boolean) of object;
  /// <summary>After editing an item name, before putting it into <c>Caption</c>. Changing <c>AText</c> puts that text in.</summary>
  TListViewEditedEvent = procedure(ASender: TObject; AItem: TListItem; var AText: string) of object;

  /// <summary>
  ///   Collection of <see cref="TListItem"/>. Items can be created and edited in the form designer.
  /// </summary>
  TListItems = class(TControlOwnedCollection)
  public
    { Warning: the default enumerator of TCollection gives TCollectionItem: to use for-in, an enumerator carrying the type
      is needed. }
    type
      TEnumerator = record
      private
        FCollection: TListItems;
        FIndex: Integer;
        function  GetCurrent: TListItem;
      public
        function  MoveNext: Boolean;
        /// <summary>Current item.</summary>
        property Current: TListItem read GetCurrent;
      end;
  private
    { Number of checked items: maintained by the items' SetChecked and SetCollection.
      Warning: kept to eliminate the O(N) traversal because Paint asks for the header 3-state every time. There are
      only two paths (check setter, collection in/out), so add, delete, Clear and Assign all gather here. }
    FCheckedCount: Integer;
    function  GetItem(AIndex: Integer): TListItem;
    procedure SetItem(AIndex: Integer; AValue: TListItem);
  protected
    procedure Update(AItem: TCollectionItem); override;
  public
    constructor Create(AOwner: TPersistent);
    /// <summary>Adds an empty item and returns it.</summary>
    function  Add: TListItem; overload;
    /// <summary>Adds an item with a caption (for code assembly).</summary>
    function  Add(const ACaption: string): TListItem; overload;
    /// <summary>
    ///   Reorders items with a comparer.
    /// </summary>
    /// <remarks>
    ///   Warning: <c>TCollection</c> has no sort — sorts a copy and reassigns <c>Index</c>.
    ///   Wrapped with <c>BeginUpdate</c> so the update notification goes out only once.
    /// </remarks>
    procedure Sort(const AComparer: IComparer<TListItem>);
    /// <summary>Supports for-in iteration.</summary>
    function  GetEnumerator: TEnumerator;
    /// <summary>Accesses an item by index.</summary>
    property Items[AIndex: Integer]: TListItem read GetItem write SetItem; default;
  end;

  { Names of Delphi Vcl.ComCtrls: used by migrated code. The list view only stores the values (see the TCustomListView comment). }
  THotTrackStyle = (htHandPoint, htUnderlineCold, htUnderlineHot);
  THotTrackStyles = set of THotTrackStyle;
  TIconArrangement = (iaTop, iaLeft);

  TIconOptions = class(TPersistent)
  private
    FArrangement: TIconArrangement;
    FAutoArrange: Boolean;
    FWrapText: Boolean;
  public
    constructor Create;
    procedure Assign(ASource: TPersistent); override;
  published
    property Arrangement: TIconArrangement read FArrangement write FArrangement default iaTop;
    property AutoArrange: Boolean read FAutoArrange write FAutoArrange default False;
    property WrapText: Boolean read FWrapText write FWrapText default True;
  end;

  /// <summary>
  ///   D2D-based general list control. ViewStyle switches the Report/LargeIcon/SmallIcon/List modes. Icons are
  ///   provided by overriding ItemIconBitmap.
  /// </summary>
  TCustomListView = class(TScrollControl, IAccessibleControl, IAccessibleSelectionState,
    IPrintable, IEditTarget, IExportTarget, ICommandProvider)
  private
    FDefaultPopupMenu: Boolean;
    { logical size constants at 96 DPI }
    { The header height uses the common standard (Vcl.Controls.HEADER_HEIGHT): kept separately, it would be misaligned
      when placed next to TGrid. }
    const HEADER_HEIGHT_LOGICAL     = HEADER_HEIGHT;
    const ROW_HEIGHT_LOGICAL        = 22;
    const ICON_SIZE_LOGICAL         = 16;
    const ICON_GAP_LOGICAL          = 4;
    const TEXT_PAD_LOGICAL          = 6;
    const HEADER_DIV_PAD_LOGICAL    = 3;
    const LARGE_ICON_SIZE_LOGICAL   = 32;
    const LARGE_CELL_WIDTH_LOGICAL  = 72;
    const LARGE_CELL_HEIGHT_LOGICAL = 56;
    const CELL_PAD_LOGICAL          = 4;
    const SMALL_CELL_WIDTH_LOGICAL  = 120;
    const RESIZE_GRIP_LOGICAL       = 4;
    const MIN_COL_WIDTH_LOGICAL     = 24;
    function  IsColumnsStored: Boolean;
    function  IsItemsStored: Boolean;
  private
    FColumns: TListColumns;
    FGridLines: Boolean;
    FHoverIndex: Integer;
    FImagesLink: TImageListLink;
    FItems: TListItems;
    FResizeStartW: Integer;
    FResizeStartX: Integer;
    FResizingCol: Integer;
    FAnchorIndex: Integer;   { anchor of the Shift range selection }
    FMultiSelect: Boolean;
    FSelectedIndex: Integer;
    FTypeAhead: string;         { prefix being typed to search }
    FTypeAheadTick: Cardinal;   { time the last character was typed (ms) }
    FShowCheckBoxes: Boolean;
    { Delphi compatibility: only stores the value (see the declaration comments) }
    FFlatScrollBars: Boolean;
    FHideSelection: Boolean;
    FHotTrack: Boolean;
    FHotTrackStyles: THotTrackStyles;
    FHoverTime: Integer;
    FIconOptions: TIconOptions;
    FHeaderSort: Boolean;
    FMultiSort: Boolean;
    { Warning: single source of the sort state. Separate column and direction fields would answer "what is priority 1 now"
      in two places in multi-level sorting and diverge. Index 0 is priority 1. }
    FSortLevels: TArray<TListSortLevel>;
    FUpdateCount: Integer;
    { items were added or removed inside a batch (BeginUpdate): reconciled once at EndUpdate }
    FItemsStale: Boolean;
    FShowRowNumbers: Boolean;
    FViewStyle: TListViewStyle;
    { Group headers: unless GroupColumn is -1, a separate display row list is built.
      Warning: at -1 (default) this array is empty and row = item index. }
    FGroupColumn: Integer;
    FPrintRowsPerPage: Integer;   // Values measured by PreparePrint: PrintPage uses them as they are
    FRows: TArray<TListViewRow>;

    FOnDrawCell: TListViewDrawCellEvent;
    FAllowDragReorder: Boolean;
    FDragIndex: Integer;      // item being dragged (-1 = none)
    FDropIndex: Integer;      // insertion mark position (-1 = none)
    FDragStartY: Integer;
    FIsDragging: Boolean;
    FBandActive: Boolean;          { dragging from an empty spot to select with a rectangle }
    FBandStartX, FBandStartY: Integer;   { start point of the rectangle (content coordinates: stays put when scrolling) }
    FBandCurX, FBandCurY: Integer;       { current end point of the rectangle (content coordinates) }
    FBandBase: TArray<Boolean>;    { if started with Ctrl held, the selection state at the start }

    FOnItemDblClick: TListItemEvent;
    FOnItemMoved: TListItemEvent;
    FOnItemChecked: TListItemEvent;
    FAllowItemEdit: Boolean;
    FEditItem: TListItem;          { item whose name is being edited (nil = none) }
    FItemEditor: TEdit;            { created at the first edit }
    FOnEdited: TListViewEditedEvent;
    FOnEditing: TListViewEditingEvent;
    FOnSelect: TNotifyEvent;

    procedure FinishItemEdit(AAccept, ARefocus: Boolean);
    function  ItemCaptionRect(AIndex: Integer): TRect;
    procedure ItemEditorExit(Sender: TObject);
    procedure ItemEditorKeyDown(Sender: TObject; var AKey: Word; AShift: TShiftState);
    procedure CMMouseLeave(var AMsg: TMessage); message CM_MOUSELEAVE;
    function  ColAtX(AX: Integer): Integer;
    function  GetCellColCount: Integer;
    function  GetCellHeight: Integer;
    function  GetCellRowsPerCol: Integer;
    function  GetCellWidth: Integer;
    function  GetCount: Integer;
    function  GetSortColumn: Integer;
    function  GetSortDirection: TListSortDirection;
    function  SortLevelOf(ACol: Integer): Integer;
    function  GetItem(AIndex: Integer): TListItem;
    function  GetLargeIconSize: Integer;
    function  GetRowHeight: Integer;
    function  GetTotalColWidth: Integer;
    function  HeaderDividerAtX(AX: Integer): Integer;
    /// <summary>Moves an item from place <c>AFrom</c> to place <c>ATo</c>.</summary>
    /// <remarks>
    ///   Warning: does not raise <see cref="OnItemMoved"/> — a move by code is already known to the caller, and the
    ///   event is for when the user drags.
    /// </remarks>
    /// <param name="AFrom">Current position of the item to move.</param>
    /// <param name="ATo">Position to put it. Clamped to the end if out of range.</param>
    function  CanDragReorder: Boolean;
    procedure MoveItem(AFrom, ATo: Integer);
    function  GetTopIndex: Integer;
    procedure SetTopIndex(AValue: Integer);
    function  IndexAtY(AY: Integer): Integer;
    function  AllChecked: Boolean;
    function  AnyChecked: Boolean;
    function  CheckBoxRect(AIndex: Integer): TRect;
    function  CheckBoxWidth: Integer;
    function  HeaderCheckRect: TRect;
    procedure SetColumns(AValue: TListColumns);
    procedure SetItems(AValue: TListItems);
    function  GetSelected: TListItem;
    procedure SetSelected(AValue: TListItem);
    procedure SetSelectedIndex(AValue: Integer);
    function  GetItemIndex: Integer;
    procedure UpdateBandSelection;
    function  BandRect: TRect;
    /// <summary>Makes the selection range from the anchor to the given item (Shift click, Shift arrows).</summary>
    procedure ExtendSelectionTo(AIndex: Integer);
    procedure SetMultiSelect(AValue: Boolean);
    procedure SetShowCheckBoxes(AValue: Boolean);
    function  GetImages: TImageList;
    procedure SetGridLines(AValue: Boolean);
    procedure SetImages(AValue: TImageList);
    procedure SetShowRowNumbers(AValue: Boolean);
    procedure SetViewStyle(AValue: TListViewStyle);
    procedure SetGroupColumn(AValue: Integer);
    /// <summary>Rebuilds the display row list mixed with group headers (emptied if GroupColumn is -1).</summary>
    procedure RebuildRows;
    /// <summary>
    ///   Draws the item icon. <see cref="ItemIconBitmap"/> takes precedence, otherwise
    ///   <see cref="Images"/>/<c>IconName</c> is used. Returns the width drawn (0 = no icon).
    /// </summary>
    function  DrawItemIcon(AIndex, AX, AY, ASize: Integer; AColor: TColor): Integer;
    /// <summary>
    ///   Width the item icon takes (icon + trailing gap). 0 if no icon.
    ///   Uses the same test as <see cref="DrawItemIcon"/> but does not draw (for width fitting).
    /// </summary>
    function  ItemIconWidth(AIndex: Integer): Integer;
    procedure SortItems;
    function  ShowsPartOf(AIndex: Integer): Boolean;
    function  GetItemFocused: TListItem;
    procedure SetItemFocused(AValue: TListItem);
    procedure UpdateLayout;
    procedure ItemsChanged(AStructure: Boolean);
    procedure VisibleRange(out AFirst, ALast: Integer);
    procedure WMGetDlgCode(var AMsg: TWMGetDlgCode); message WM_GETDLGCODE;
    procedure SetIconOptions(AValue: TIconOptions);
  protected
    function StandsFor: TCommonControlKind; override;
    { ---- names of Delphi TListView: migrated code republishes them with <c>property X;</c>.
      BorderStyle is that of TBorderedControl (Border.Visible) ---- }
    /// <summary>Check box before items: the Delphi name of <see cref="ShowCheckBoxes"/>.</summary>
    property Checkboxes: Boolean read FShowCheckBoxes write SetShowCheckBoxes stored False;
    /// <summary>Only stores the value: the theme decides the scroll bar look.</summary>
    property FlatScrollBars: Boolean read FFlatScrollBars write FFlatScrollBars default False;
    /// <summary>Only stores the value (default True): the selection stays in a faded color even when focus leaves.</summary>
    property HideSelection: Boolean read FHideSelection write FHideSelection default True;
    /// <summary>Only stores the value: the item under the mouse is always highlighted, and hovering alone does not select.</summary>
    property HotTrack: Boolean read FHotTrack write FHotTrack default False;
    property HotTrackStyles: THotTrackStyles read FHotTrackStyles write FHotTrackStyles default [];
    property HoverTime: Integer read FHoverTime write FHoverTime default -1;
    /// <summary>Only stores the value: the icon view layout fills from the top left to fit the width.</summary>
    property IconOptions: TIconOptions read FIconOptions write SetIconOptions;
    function  DrawsLiteralText: Boolean; override;
    procedure CancelPointerTracking; override;
    function CanDragFrom(X, Y: Integer): Boolean; override;
    /// <summary>Height of the header line (px). 0 unless Report mode.</summary>
    /// <remarks>Warning: needed when a descendant intercepts the mouse — with no way to tell "was the header
    ///   pressed", a descendant that added dragging swallows column width resizing too (the cursor changes at the
    ///   boundary but dragging does not change the width).</remarks>
    function  GetHeaderHeight: Integer;
    /// <summary>Index of the item at that place. -1 for a header or empty spot.</summary>
    /// <remarks>Warning: a descendant must be able to ask "is it on a real line" (for the same reason as
    ///   <see cref="GetHeaderHeight"/>).</remarks>
    function  IndexAt(AX, AY: Integer): Integer;

    // IAccessibleControl: exposes a UIA list (Selection FragmentRoot + item fragments).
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
    /// <summary>Client coordinate rectangle of the given item (by the current ViewStyle).</summary>
    function  ItemClientRect(AIndex: Integer): TRect;

    procedure ChangeScale(M, D: Integer; isDpiChange: Boolean); override;
    procedure DblClick; override;
    procedure Notification(AComponent: TComponent; AOperation: TOperation); override;
    procedure KeyDown(var AKey: Word; AShift: TShiftState); override;
    procedure KeyPress(var AKey: Char); override;

    /// <summary>
    ///   Width of the row number cell. <c>0</c> if <see cref="ShowRowNumbers"/> is off.
    /// </summary>
    /// <remarks>
    ///   Warning: widens by digit count — in a thousand-line list, if "1000" is cut off, there is no point in
    ///   turning numbers on. The minimum width is two digits.
    /// </remarks>
    function  RowNumberGutter: Integer;

    /// <summary>Arrow keys move the selection: scrolling must not eat them.</summary>
    function  ArrowKeysMoveSelection: Boolean; override;

    /// <summary>When <c>suRow</c>, one step = one row.</summary>
    function  ScrollRowHeight: Integer; override;
    function  PaintsChosenColor: Boolean; override;
    function  IsDefaultColor(AValue: TColor): Boolean; override;
    procedure DoPaintD2D(ACanvas: TD2DCanvas); override;
    procedure MouseDown(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer); override;
    procedure MouseMove(AShift: TShiftState; AX, AY: Integer); override;
    procedure MouseUp(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer); override;
    procedure Resize; override;
    procedure Scrolled; override;
    function  ScrollViewportRect: TRect; override;

    /// <summary>
    ///   Returns the item icon bitmap. The default implementation returns nil.
    ///   Override in a subclass to provide system icons etc. based on ImageIndex.
    /// </summary>
    /// <param name="AIndex">Item index (0-based).</param>
    /// <returns>Icon bitmap. No icon is shown if nil.</returns>
    function  ItemIconBitmap(AIndex: Integer): ID2D1Bitmap; virtual;
  public
    constructor Create(AOwner: TComponent); override;
    /// <summary>Starts editing an item name in place (same as F2). Nothing happens if <see cref="AllowItemEdit"/> is off.</summary>
    /// <param name="AIndex">Item to edit. Scrolls into view if off screen.</param>
    procedure BeginItemEdit(AIndex: Integer);
    /// <summary>Ends name editing.</summary>
    /// <param name="AAccept">If <c>True</c>, puts in the edited name; if <c>False</c>, discards it.</param>
    procedure EndItemEdit(AAccept: Boolean);
    /// <summary>Whether an item name is being edited.</summary>
    function  IsEditing: Boolean;
    destructor Destroy; override;
    /// <summary>Commits the text of the item being edited (before a command runs). See <see cref="Vcl.Base.Controls.TControl.FinishEdit"/>.</summary>
    function  FinishEdit: Boolean; override;

    /// <summary>
    ///   Returns the control height at which <paramref name="ARowCount"/> rows are not cut off.
    /// </summary>
    /// <remarks>
    ///   Warning: do not estimate height by eye. Header and row heights follow font and DPI, so a constant
    ///   fitted at 96 DPI cuts the last line at 150%. This function computes with the values being drawn now.
    ///   Warning: meaningful only in <c>lvsReport</c> — other modes have a different notion of a row.
    /// </remarks>
    function  PreferredHeightFor(ARowCount: Integer): Integer;

    /// <summary>Adds an item.</summary>
    /// <param name="ACaption">Caption to show in the first column.</param>
    /// <returns>The added TListItem instance.</returns>
    function  AddItem(const ACaption: string): TListItem;

    /// <summary>Starts bulk adding: layout recalculation is deferred until EndUpdate (prevents O(N²)).</summary>
    procedure BeginUpdate;

    /// <summary>Ends bulk adding: recalculates the deferred layout just once.</summary>
    procedure EndUpdate;

    /// <summary>Removes all items and resets the selection state.</summary>
    procedure ClearItems;

    /// <summary>Clears all selection (the focus item stays).</summary>
    procedure ClearSelection;
    /// <summary>Deletes all selected items. Returns the number deleted.</summary>
    /// <returns>Number of items deleted.</returns>
    /// <remarks>
    ///   Counterpart of VCL <c>TListView.DeleteSelected</c>.
    ///   Warning: deletes from the back — deleting from the front would shift the indexes of the rest out of step.
    /// </remarks>
    function  DeleteSelected: Integer;
    /// <summary>
    ///   Deletes the selected items and selects the next one at that place. The previous one if there is no next. For
    ///   lists deleted by pressing a "delete" button repeatedly.
    /// </summary>
    /// <returns>Number of items deleted. If nothing was selected, 0 and nothing changes.</returns>
    /// <remarks>
    ///   If several were selected, all are deleted and the item following the first place is selected.
    ///   <c>OnSelect</c> is raised only when an item is newly selected — deleting the last one is known from the result.
    /// </remarks>
    function  DeleteAndSelectNext: Integer;

    /// <summary>
    ///   Adjusts vertical scrolling so that the given item is visible. Does nothing if already visible.
    /// </summary>
    /// <param name="AIndex">
    ///   Index of the item to show. Does nothing if out of range.
    /// </param>
    /// <remarks>
    ///   Warning: does not change the selection — for places like logs and inboxes that must follow down to
    ///   newly added items without taking away the item the user selected.
    ///   Moving the selection does this automatically through <see cref="SelectedIndex"/>.
    /// </remarks>
    procedure EnsureVisible(AIndex: Integer);
    /// <summary>
    ///   Sorts items once by caption in ascending order. Always True, as in Delphi.
    /// </summary>
    /// <remarks>The selected item follows the item. The header sort mark is not changed.</remarks>
    function  AlphaSort: Boolean;
    /// <summary>Fills the list of commands offered in the toolbar and default menu (<c>ICommandProvider</c>).</summary>
    procedure ListCommands(AList: TControlCommands);
    /// <summary><c>DefaultPopupMenu</c>.</summary>
    function  ShowsDefaultMenu: Boolean;

    { IPrintable: prints the visible columns as a table (header repeated on each page). }
    /// <summary>Computes the layout for the page and returns the total page count.</summary>
    function  PreparePrint(const APage: TPrintPageInfo): Integer;
    /// <summary>Draws one page.</summary>
    procedure PrintPage(ACanvas: TCanvasBase; const APage: TPrintPageInfo);

    /// <summary>Display row count: with groups on, headers are mixed in, so more than the item count.</summary>
    function  RowCount: Integer;
    /// <summary>Item index corresponding to a display row. <c>-1</c> for a group header row.</summary>
    /// <param name="ARow">Display row index.</param>
    function  RowItemIndex(ARow: Integer): Integer;
    /// <summary>Item starting with <c>AText</c>. Case-insensitive, searches one round starting after <c>AStart</c>. -1 if none (LVM_FINDITEM).</summary>
    function  FindItem(const AText: string; AStart: Integer = -1): Integer;
    /// <summary>Item whose text equals <c>AText</c>. Case-insensitive, searches one round starting after <c>AStart</c>. -1 if none (LVM_FINDITEM).</summary>
    function  FindExact(const AText: string; AStart: Integer = -1): Integer;
    /// <summary>Finds and selects the item starting with <c>AText</c>. If none, leaves the selection and returns False (LVM_FINDITEM).</summary>
    function  SelectString(const AText: string): Boolean;
    /// <summary>Item at that point. -1 if none (LVM_HITTEST).</summary>
    function  ItemAtPos(AX, AY: Integer): Integer;
    /// <summary>Place of an item, relative to the control (LVM_GETITEMRECT).</summary>
    function  ItemRect(AIndex: Integer): TRect;
    /// <summary>Number of lines that fit fully on one screen. In icon and list views, the number of items visible now (LVM_GETCOUNTPERPAGE).</summary>
    function  VisibleRowCount: Integer;
    /// <summary>The item visible at the top. Assigning scrolls so that item comes to the top (leftmost in list view) (LVM_GETTOPINDEX).</summary>
    property TopIndex: Integer read GetTopIndex write SetTopIndex;
    /// <summary>Display row the item is on. <c>-1</c> if none.</summary>
    /// <param name="AItemIndex">Item index.</param>
    function  ItemRow(AItemIndex: Integer): Integer;
    /// <summary>
    ///   Exports the column layout (caption, width) as a JSON string. The app keeps it in a settings file and restores
    ///   it with <see cref="LoadLayout"/>.
    /// </summary>
    /// <returns>JSON holding the layout.</returns>
    /// <remarks>
    ///   Warning: columns are matched by caption — matched by index, the moment one column is inserted all the
    ///   saved widths would shift to the neighbor column. If a caption changes, only that column stays at default.
    /// </remarks>
    function  SaveLayout: string;
    /// <summary>
    ///   Restores the column layout from JSON made by <see cref="SaveLayout"/>.
    /// </summary>
    /// <param name="AJson">Saved JSON. Does nothing if an empty string.</param>
    /// <remarks>
    ///   Columns not in the JSON are not touched — so that columns added since saving do not vanish at width 0.
    ///   Conversely, columns only in the JSON and not present now are silently ignored.
    /// </remarks>
    procedure LoadLayout(const AJson: string);
    /// <summary>
    ///   Exports the visible columns, in the current sort order, to a CSV file (UTF-8 BOM).
    /// </summary>
    /// <param name="AFileName">File path to save.</param>
    /// <param name="ADelimiter">Delimiter. Default comma.</param>
    /// <remarks>
    ///   Warning: a BOM is attached so Excel recognizes UTF-8 — without it Korean opens garbled.
    ///   <para>Delimiters, quotes and newlines in values are wrapped in double quotes and quotes are doubled to escape
    ///   (RFC 4180).</para>
    /// </remarks>
    procedure ExportToCSV(const AFileName: string; ADelimiter: Char = ',');
    /// <summary>Whether it can be exported in this format (IExportTarget).</summary>
    function  CanExport(AFormat: TExportFormat): Boolean;
    /// <summary>Exports to a file (IExportTarget).</summary>
    procedure ExportFile(AFormat: TExportFormat; const AFileName: string);
    /// <summary>Puts the selected items on the clipboard, tab-separated.</summary>
    /// <remarks>
    ///   Warning: being tab-separated, it pastes straight into a spreadsheet. If nothing is selected, does nothing
    ///   (does not copy everything — you would paste something big by mistake).
    /// </remarks>
    procedure CopyToClipboard;

    // IEditTarget: the list is read-only, so only copy and select all return true.
    /// <summary>Always False: a read-only list.</summary>
    function  CanCut: Boolean;
    /// <summary>True if one or more items are selected.</summary>
    function  CanCopy: Boolean;
    /// <summary>Always False: a read-only list.</summary>
    function  CanPaste: Boolean;
    /// <summary>Always False: a read-only list.</summary>
    function  CanDelete: Boolean;
    /// <summary>True if there is one or more items.</summary>
    function  CanSelectAll: Boolean;
    /// <summary>Does nothing (read-only).</summary>
    procedure EditCut;
    /// <summary>Calls <see cref="CopyToClipboard"/>: copies the selected items as tab-separated text.</summary>
    procedure EditCopy;
    /// <summary>Does nothing (read-only).</summary>
    procedure EditPaste;
    /// <summary>Does nothing (read-only).</summary>
    procedure EditDelete;
    /// <summary>Calls <see cref="SelectAll"/>.</summary>
    procedure EditSelectAll;

    /// <summary>Exports the visible columns as a table (&lt;table&gt;) to an HTML file (UTF-8).</summary>
    /// <param name="AFileName">File path to save.</param>
    procedure ExportToHtml(const AFileName: string);
    /// <summary>Selects all. Does nothing if <see cref="MultiSelect"/> is off.</summary>
    procedure SelectAll;
    /// <summary>Number of selected items.</summary>
    /// <returns>Selection count. 0 or 1 in single selection.</returns>
    function  SelectedCount: Integer;
    /// <summary>Returns the indexes of selected items in ascending order.</summary>
    /// <returns>Index array. Empty array if none.</returns>
    function  SelectedIndices: TArray<Integer>;
    /// <summary>Number of the first selected item. -1 if none. Assigning selects only that item.</summary>
    /// <remarks>
    ///   Even in multi-selection it is always a selected item (LVNI_SELECTED of LVM_GETNEXTITEM). The item with
    ///   the keyboard is <see cref="SelectedIndex"/>. Only <c>SelectedIndex</c> is saved in the form.
    /// </remarks>
    property ItemIndex: Integer read GetItemIndex write SetSelectedIndex;

    /// <summary>Current item count.</summary>
    property Count: Integer read GetCount;


    /// <summary>
    ///   Adjusts one column's width to fit the content (the longest of the header caption and all cells).
    /// </summary>
    /// <param name="AIndex">Column index.</param>
    /// <remarks>
    ///   Warning: measuring uses the same font as rendering — measuring with another font cuts text or leaves space.
    ///   The check box cell and left/right padding are included too, so no ellipsis appears after fitting.
    /// </remarks>
    procedure AutoFitColumn(AIndex: Integer);

    /// <summary>Adjusts all columns to fit the content.</summary>
    procedure AutoFitColumns;

    /// <summary>Sets the check state of all items at once.</summary>
    /// <param name="AChecked">State to set.</param>
    procedure CheckAll(AChecked: Boolean);

    /// <summary>Number of checked items.</summary>
    function  CheckedCount: Integer;

    /// <summary>Current priority 1 sort column (-1 means no sorting).</summary>
    property SortColumn: Integer read GetSortColumn;

    /// <summary>Current priority 1 sort direction.</summary>
    property SortDirection: TListSortDirection read GetSortDirection;

    /// <summary>
    ///   Current list of sort levels (from priority 1). Empty means no sorting.
    /// </summary>
    function  SortLevels: TArray<TListSortLevel>;

    /// <summary>
    ///   Sets the sort levels directly and re-sorts. An empty array removes sorting and restores the adding order.
    /// </summary>
    procedure SetSortLevels(const ALevels: TArray<TListSortLevel>);
  published
    /// <summary>Background color. If not set, it is the theme's and is not written to the form file. <c>clDefault</c> resets it.</summary>
    /// <remarks>The order relative to <c>Style</c> and CSS is in <see cref="TCustomControl.ChosenBackground"/>.</remarks>
    property Color;
    /// <summary>
    ///   Whether headers can be pressed to sort (default True). When off, header clicks do nothing and no
    ///   direction arrow is attached.
    /// </summary>
    /// <remarks>
    ///   Warning: some lists' order is itself meaningful — priority, read order, as written in a file.
    ///   Pressing a header there shuffles the lines in a way the user cannot undo
    ///   (returning to the original order takes a third click).
    ///   Warning: the header still eats the click itself — letting that through too would select the row
    ///   under it on pressing the header, which is more surprising.
    /// </remarks>
    property HeaderSort: Boolean read FHeaderSort write FHeaderSort default True;

    /// <summary>
    ///   Whether multi-level sorting is allowed (default False). When on, pressing a header with <c>Ctrl</c>
    ///   keeps the existing sort and adds a priority, and pressing it plainly resets to that one column.
    ///   Priority numbers are shown in the headers.
    /// </summary>
    property MultiSort: Boolean read FMultiSort write FMultiSort default False;

    /// <summary>Column collection. Used in Report mode.</summary>
    property Columns: TListColumns read FColumns write SetColumns stored IsColumnsStored;

    /// <summary>Item collection. Items can be created and edited in the form designer.</summary>
    property Items: TListItems read FItems write SetItems stored IsItemsStored;

    /// <summary>
    ///   SVG image list to get item icons from by <c>ImageIndex</c>.
    /// </summary>
    /// <remarks>
    ///   Setting this property shows the icons of <c>TListItem.ImageIndex</c> without inheriting
    ///   (no need to override <c>ItemIconBitmap</c>).
    /// </remarks>
    property Images: TImageList read GetImages write SetImages;

    /// <summary>
    ///   Draws cell grid lines in Report mode (default False). Counterpart of <c>TListView.GridLines</c>.
    /// </summary>
    property GridLines: Boolean read FGridLines write SetGridLines default False;

    /// <summary>
    ///   Groups items with the same value in this column and puts a group header above them.
    ///   With <c>-1</c> (default) no grouping.
    /// </summary>
    /// <remarks>
    ///   Warning: only consecutive equal values form one group — if scattered, headers of the same name appear
    ///   several times. Sort by that column first (same behavior as Explorer).
    ///   <para>Warning: groups only in <c>lvsReport</c> (the default view). Icon views have no notion of rows.</para>
    ///   <para>With groups on, the number of rows on screen exceeds the item count —
    ///   convert with <see cref="RowItemIndex"/> and <see cref="ItemRow"/>.</para>
    /// </remarks>
    property GroupColumn: Integer read FGroupColumn write SetGroupColumn default -1;
    /// <summary>Numbers rows at the left (from 1). Only in <c>lvsReport</c>.</summary>
    /// <remarks>
    ///   Warning: without numbers there are no words to point at one another. Once lines exceed the screen,
    ///   "third from the top" does not work — numbers are needed to tell by phone or note in records.
    ///   Warning: it is a separate cell — mixing it into the first column would put non-data of that
    ///   column into it and drag it along into sorting and copying.
    ///   Warning: off by default — the width of screens already in use must not change silently.
    /// </remarks>
    property ShowRowNumbers: Boolean read FShowRowNumbers write SetShowRowNumbers default False;

    /// <summary>Display style. Default lvsReport.</summary>
    property ViewStyle: TListViewStyle read FViewStyle write SetViewStyle default lvsReport;

    /// <summary>Shows a default menu on right click (copy, select all, export, print). If a <c>PopupMenu</c> is hooked, that menu
    ///   appears, and changing that menu's <c>DefaultItems</c> shows the default entries too. (Default: True)</summary>
    property DefaultPopupMenu: Boolean read FDefaultPopupMenu write FDefaultPopupMenu default True;

    /// <summary>
    ///   If True (default), the scroll bar is drawn only when pointed at or focused; if False, always while the content
    ///   overflows. Either way the bar is drawn over the items.
    /// </summary>
    property ScrollBarAutoHide default True;

    /// <summary>Selected item index. -1 means no selection. Default -1.</summary>
    /// <remarks>
    ///   Warning: with <see cref="MultiSelect"/> it is the item with the keyboard — if the selection was released
    ///   with Ctrl, it is not selected. Pick items to delete or edit with <see cref="ItemIndex"/>,
    ///   <see cref="Selected"/> or <see cref="SelectedIndices"/>.
    /// </remarks>
    property SelectedIndex: Integer read FSelectedIndex write SetSelectedIndex default -1;

    /// <summary>
    ///   Selected item object. <c>nil</c> if none. Assigning <c>nil</c> clears the selection.
    /// </summary>
    /// <remarks>
    ///   Counterpart of VCL <c>TListView.Selected</c> — kept so that code handling items in hand rather than indexes
    ///   can be moved as is (the item of <see cref="ItemIndex"/>).
    ///   Warning: with several selected, returns only the first item — to know all, use
    ///   <see cref="SelectedIndices"/>.
    /// </remarks>
    property Selected: TListItem read GetSelected write SetSelected;

    /// <summary>
    ///   Item with the keyboard (outlined with a dotted line). <c>nil</c> if none. Arrows and Shift+click start here.
    /// </summary>
    /// <remarks>
    ///   With <see cref="MultiSelect"/>, as in Delphi, the selection stays and only the keyboard moves. In
    ///   single-selection lists the item with the keyboard is the selected item, so <see cref="Selected"/> changes too
    ///   (in Delphi they are separate even here).
    /// </remarks>
    property ItemFocused: TListItem read GetItemFocused write SetItemFocused;

    /// <summary>
    ///   Whether several items can be selected with Ctrl and Shift (default False).
    /// </summary>
    /// <remarks>
    ///   When on, Ctrl+click toggle, Shift+click and Shift+arrow ranges and Ctrl+A select all work.
    ///   When off, only one item is selected.
    /// </remarks>
    property MultiSelect: Boolean read FMultiSelect write SetMultiSelect default False;

    /// <summary>
    ///   Shows check boxes in the first column (default False). The header check box is check/uncheck all, and a
    ///   partially checked state is drawn as indeterminate.
    /// </summary>
    /// <remarks>
    ///   Warning: with check boxes on, the first column's text shifts right by that much. Hit testing and rendering use
    ///   the same <c>CheckBoxWidth</c>, so they do not diverge.
    /// </remarks>
    property ShowCheckBoxes: Boolean read FShowCheckBoxes write SetShowCheckBoxes default False;

    property Align;
    property Anchors;

    /// <summary>
    ///   Set when you want to draw cell text yourself in Report mode (owner draw).
    /// </summary>
    /// <remarks>
    ///   Used when text must be painted in parts within a cell, such as highlighting search terms —
    ///   pairs with <see cref="TD2DCanvas.DrawHighlightedText"/>.
    ///   For the detailed contract see <see cref="TListViewDrawCellEvent"/>.
    /// </remarks>
    property OnDrawCell: TListViewDrawCellEvent read FOnDrawCell write FOnDrawCell;
    /// <summary>Raised when an item is selected.</summary>
    property OnSelect: TNotifyEvent read FOnSelect write FOnSelect;

    { Exposes to the designer the empty list notice the base (TScrollControl) holds. }
    property EmptyText;
    /// <summary>
    ///   Allows changing item order by dragging. After a move <see cref="OnItemMoved"/> is raised.
    /// </summary>
    /// <remarks>
    ///   Warning: works only in report view (lvsReport), and not while grouped — dragging between groups
    ///   leaves no way to decide which group to put it in (the same rule as the sibling <c>TListBox</c>).
    ///   <para>Warning: dragging is not accepted while sorted — moving would bounce back the moment it re-sorts,
    ///   so it looks as if what you moved jumps back. To let users decide the order, remove sorting (press the header
    ///   once more to get <c>lsdNone</c>).</para>
    /// </remarks>
    property AllowDragReorder: Boolean read FAllowDragReorder write FAllowDragReorder default False;
    /// <summary>Raised when an item is double-clicked.</summary>
    property OnItemDblClick: TListItemEvent read FOnItemDblClick write FOnItemDblClick;
    /// <summary>
    ///   Raised after the user drags and moves an item. The argument is where it was dropped.
    /// </summary>
    property OnItemMoved: TListItemEvent read FOnItemMoved write FOnItemMoved;
    /// <summary>When the user changes state by pressing an item's check box or with Space (changes by code are not reported).</summary>
    property OnItemChecked: TListItemEvent read FOnItemChecked write FOnItemChecked;
    /// <summary>Whether the item name (first cell) can be edited in place with F2 (default <c>False</c>).</summary>
    /// <remarks>Enter or pressing elsewhere puts it in, Esc discards. In code use <see cref="BeginItemEdit"/>.</remarks>
    property AllowItemEdit: Boolean read FAllowItemEdit write FAllowItemEdit default False;
    /// <summary>Just before editing a name. Can block.</summary>
    property OnEditing: TListViewEditingEvent read FOnEditing write FOnEditing;
    /// <summary>After editing a name, before putting it in. The text can be changed.</summary>
    property OnEdited: TListViewEditedEvent read FOnEdited write FOnEdited;
  end;

  /// <summary>Rows with columns (or icons): <c>Columns</c>, <c>Items</c>, <c>OnSelect</c>. Unlike Delphi: <c>ViewStyle</c> is <c>lvsReport</c> by default. For editable tables use <c>TGrid</c>.</summary>
  [ComponentPlatforms(pfidWindows)]
  TListView = class(TCustomListView)
  end;

implementation

{$REGION 'uses'}
uses
  System.Lang,
  Vcl.StdActns,
  System.Json,
  System.JsonHelpers,
  Vcl.Style;
{$ENDREGION}

{$REGION 'TListColumn'}

constructor TListColumn.Create(ACollection: TCollection);
begin
  inherited Create(ACollection);
  FAlignment := taLeftJustify;
  FWidth := 80;
end;

procedure TListColumn.SetAlignment(AValue: TAlignment);
begin
  if FAlignment = AValue then
  begin
    Exit;
  end;

  FAlignment := AValue;
  Changed(False);
end;

procedure TListColumn.SetCaption(const AValue: string);
begin
  if FCaption = AValue then
  begin
    Exit;
  end;

  FCaption := AValue;
  Changed(False);
end;

procedure TListColumn.SetWidth(AValue: Integer);
begin
  if FWidth = AValue then
  begin
    Exit;
  end;

  FWidth := AValue;
  Changed(False);
end;

{$ENDREGION}

{$REGION 'TListColumns'}

constructor TListColumns.Create(AOwner: TPersistent);
begin
  inherited Create(AOwner, TListColumn);
end;

function TListColumns.Add: TListColumn;
begin
  Result := TListColumn(inherited Add);
end;

function TListColumns.Add(const ACaption: string; AWidth: Integer;
  AAlignment: TAlignment): TListColumn;
begin
  Result := Add;
  Result.Caption := ACaption;
  Result.Width := AWidth;
  Result.Alignment := AAlignment;
end;

function TListColumns.GetColumn(AIndex: Integer): TListColumn;
begin
  Result := TListColumn(Items[AIndex]);
end;

procedure TListColumns.Update(AItem: TCollectionItem);
begin
  inherited;

  { 같은 유닛 내이므로 private 멤버 UpdateLayout 에 직접 접근 가능 }
  if GetOwner is TCustomListView then
  begin
    TCustomListView(GetOwner).UpdateLayout;
  end;
end;

{$ENDREGION}

{$REGION 'TListItem'}

constructor TListItem.Create(ACollection: TCollection);
begin
  inherited;

  FImageIndex := -1;
  FSubItems := TStringList.Create;
  { 추가 순서를 기록한다 — 정렬을 해제(lsdNone)하면 이 순서로 되돌린다. }
  FSeq := Index;
end;

destructor TListItem.Destroy;
begin
  if FOwnsData then
  begin
    FreeAndNil(FData);
  end;

  FreeAndNil(FSubItems);
  inherited;
end;

function TListItem.GetDisplayName: string;
begin
  if FCaption <> '' then
  begin
    Result := FCaption;
  end
  else
  begin
    Result := inherited GetDisplayName;
  end;
end;

procedure TListItem.SetCaption(const AValue: string);
begin
  if FCaption <> AValue then
  begin
    FCaption := AValue;
    Changed(False);
  end;
end;

procedure TListItem.SetChecked(AValue: Boolean);
begin
  if FChecked <> AValue then
  begin
    FChecked := AValue;

    if Collection is TListItems then
    begin
      if AValue then
      begin
        Inc(TListItems(Collection).FCheckedCount);
      end
      else
      begin
        Dec(TListItems(Collection).FCheckedCount);
      end;
    end;

    Changed(False);
  end;
end;

procedure TListItem.SetCollection(AValue: TCollection);
begin
  // 주의: TCollectionItem 은 생성·해제·Clear 모두 이 자리를 지난다 — 여기서 빼고 더하면
  //   체크 수가 항목 집합과 어긋날 경로가 없다.
  if FChecked and (Collection is TListItems) then
  begin
    Dec(TListItems(Collection).FCheckedCount);
  end;

  inherited;

  if FChecked and (Collection is TListItems) then
  begin
    Inc(TListItems(Collection).FCheckedCount);
  end;
end;

procedure TListItem.SetIconName(const AValue: string);
begin
  if FIconName <> AValue then
  begin
    FIconName := AValue;
    Changed(False);
  end;
end;

procedure TListItem.SetImageIndex(AValue: Integer);
begin
  if FImageIndex <> AValue then
  begin
    FImageIndex := AValue;
    Changed(False);
  end;
end;

procedure TListItem.SetSubItems(AValue: TStrings);
begin
  FSubItems.Assign(AValue);
  Changed(False);
end;

{$ENDREGION}

{$REGION 'TListItems'}

function TListItems.TEnumerator.GetCurrent: TListItem;
begin
  Result := FCollection[FIndex];
end;

function TListItems.TEnumerator.MoveNext: Boolean;
begin
  Inc(FIndex);
  Result := FIndex < FCollection.Count;
end;

function TListItems.GetEnumerator: TEnumerator;
begin
  Result.FCollection := Self;
  Result.FIndex := -1;
end;

procedure TListItems.Update(AItem: TCollectionItem);
begin
  inherited;

  { 주의: 항목을 지우는 컨트롤 API 가 따로 없어 Items.Delete·Item.Free·Items.Clear 가 유일한 길이다. 그 변경을
    리스트뷰가 모르면 표시 행 목록이 옛 항목 번호를 든 채 남아, 그룹 표시 중에는 그릴 때마다 범위를 벗어난다.
    AItem 이 nil 이면 개수·순서가 바뀐 것이고, 아니면 그 항목의 속성만 바뀐 것이다. }
  if Owner is TCustomListView then
  begin
    TCustomListView(Owner).ItemsChanged(AItem = nil);
  end;
end;

constructor TListItems.Create(AOwner: TPersistent);
begin
  inherited Create(AOwner, TListItem);
end;

function TListItems.Add: TListItem;
begin
  Result := TListItem(inherited Add);
end;

function TListItems.Add(const ACaption: string): TListItem;
begin
  Result := Add;
  Result.Caption := ACaption;
end;

function TListItems.GetItem(AIndex: Integer): TListItem;
begin
  Result := TListItem(inherited Items[AIndex]);
end;

procedure TListItems.SetItem(AIndex: Integer; AValue: TListItem);
begin
  inherited SetItem(AIndex, AValue);
end;

procedure TListItems.Sort(const AComparer: IComparer<TListItem>);
begin
  if Count <= 1 then
  begin
    Exit;
  end;

  { 주의: 항목의 Index 를 하나씩 대입해 순서를 맞추지 않는다 — 대입마다 목록에서 제 자리를 찾고 한 칸씩 밀어,
    정렬이 항목 수의 제곱이 된다(2만 항목 148ms 대 제자리 정렬 수 ms). 컬렉션이 든 목록을 제자리에서 정렬한다. }
  var LComparer := AComparer;
  inherited Sort(TComparer<TCollectionItem>.Construct(
    function(const ALeft, ARight: TCollectionItem): Integer
    begin
      Result := LComparer.Compare(TListItem(ALeft), TListItem(ARight));
    end));
end;

{$ENDREGION}

{$REGION 'TListView'}

function TCustomListView.IsItemsStored: Boolean;
begin
  Result := Items.Count > 0;
end;

function TCustomListView.IsColumnsStored: Boolean;
begin
  Result := Columns.Count > 0;
end;

procedure TIconOptions.Assign(ASource: TPersistent);
begin
  if ASource is TIconOptions then
  begin
    FArrangement := TIconOptions(ASource).FArrangement;
    FAutoArrange := TIconOptions(ASource).FAutoArrange;
    FWrapText := TIconOptions(ASource).FWrapText;
  end
  else
  begin
    inherited;
  end;
end;

constructor TIconOptions.Create;
begin
  inherited Create;

  FWrapText := True;
end;

procedure TCustomListView.SetIconOptions(AValue: TIconOptions);
begin
  FIconOptions.Assign(AValue);
end;

function TCustomListView.StandsFor: TCommonControlKind;
begin
  Result := cckListView;
end;

constructor TCustomListView.Create(AOwner: TComponent);
begin
  inherited;
  FDefaultPopupMenu := True;

  FItems := TListItems.Create(Self);
  FColumns := TListColumns.Create(Self);
  FImagesLink := TImageListLink.Create(Self);
  FIconOptions := TIconOptions.Create;
  FHideSelection := True;
  FHoverTime := -1;
  FGridLines := False;
  FViewStyle := lvsReport;
  FAllowDragReorder := False;
  FDragIndex := -1;
  FDropIndex := -1;
  FIsDragging := False;
  FGroupColumn := -1;   { 묶지 않음 — 행 = 항목 인덱스 }
  FSelectedIndex := -1;
  FHoverIndex := -1;
  FHeaderSort := True;
  FSortLevels := nil;
  FShowCheckBoxes := False;
  FResizingCol := -1;
  ScrollBarVisible := sbvBoth;
  TabStop := True;
  Width := 300;
  Height := 200;
end;

destructor TCustomListView.Destroy;
begin
  FEditItem := nil;
  FreeAndNil(FIconOptions);
  FreeAndNil(FImagesLink);
  FreeAndNil(FItems);
  FreeAndNil(FColumns);
  inherited;
end;

procedure TCustomListView.Notification(AComponent: TComponent; AOperation: TOperation);
begin
  inherited;

  { 이미지 리스트가 먼저 파괴되면 링크가 참조를 끊어 준다(dangling 방지). }
  if Assigned(FImagesLink) then
  begin
    FImagesLink.HandleNotification(AComponent, AOperation);
  end;
end;

function TCustomListView.AddItem(const ACaption: string): TListItem;
begin
  Result := nil;

  if csDestroying in ComponentState then
  begin
    Exit;
  end;

  Result := FItems.Add(ACaption);

  { 대량 추가(BeginUpdate~EndUpdate) 중에는 레이아웃 재계산을 보류한다. }
  if FUpdateCount = 0 then
  begin
    UpdateLayout;
  end;
end;

procedure TCustomListView.BeginUpdate;
begin
  Inc(FUpdateCount);
end;

procedure TCustomListView.EndUpdate;
begin
  if FUpdateCount > 0 then
  begin
    Dec(FUpdateCount);
  end;

  if FUpdateCount = 0 then
  begin
    if FItemsStale then
    begin
      FItemsStale := False;
      ItemsChanged(True);
    end
    else
    begin
      UpdateLayout;
    end;
  end;
end;

procedure TCustomListView.ClearItems;
begin
  if csDestroying in ComponentState then
  begin
    Exit;
  end;

  FItems.Clear;
  FSelectedIndex := -1;
  FHoverIndex := -1;
  ScrollTop := 0;
  ScrollLeft := 0;
  UpdateLayout;
end;

procedure TCustomListView.ChangeScale(M, D: Integer; isDpiChange: Boolean);
begin
  inherited;
  UpdateLayout;
end;

procedure TCustomListView.CMMouseLeave(var AMsg: TMessage);
begin
  inherited;

  if FHoverIndex >= 0 then
  begin
    FHoverIndex := -1;
    ChangeHotPart(NO_PART);
    Invalidate;
  end;
end;

function TCustomListView.ColAtX(AX: Integer): Integer;
begin
  Result := -1;
  { 주의: 행 번호 칸은 컬럼이 아니다 — 그 폭을 빼야 컬럼 좌표와 맞는다. }
  var LContentX := AX + ScrollLeft - RowNumberGutter;
  var LX := 0;

  for var I := 0 to FColumns.Count - 1 do
  begin
    var LColW := MulDiv(FColumns[I].Width, CurrentPPI, 96);

    if LContentX < LX + LColW then
    begin
      Result := I;
      Exit;
    end;

    LX := LX + LColW;
  end;
end;

// 헤더에서 AX(클라이언트 좌표) 근처에 '오른쪽 경계'가 있는 컬럼 인덱스를 반환(없으면 -1).
// 컬럼 너비 드래그 리사이즈의 히트테스트에 사용한다.
function TCustomListView.HeaderDividerAtX(AX: Integer): Integer;
begin
  Result := -1;
  var LGrip := MulDiv(RESIZE_GRIP_LOGICAL, CurrentPPI, 96);
  var LEdge := RowNumberGutter - ScrollLeft;

  for var I := 0 to FColumns.Count - 1 do
  begin
    LEdge := LEdge + MulDiv(FColumns[I].Width, CurrentPPI, 96);

    if Abs(AX - LEdge) <= LGrip then
    begin
      Result := I;
      Exit;
    end;
  end;
end;

procedure TCustomListView.DblClick;
begin
  inherited;

  if FreedInEvent then
  begin
    Exit;
  end;

  if csDestroying in ComponentState then
  begin
    Exit;
  end;

  if (FSelectedIndex >= 0) and Assigned(FOnItemDblClick) then
  begin
    FOnItemDblClick(Self, FSelectedIndex);
  end;
end;

procedure TCustomListView.EnsureVisible(AIndex: Integer);
begin
  if (AIndex < 0) or (AIndex >= FItems.Count) then
  begin
    Exit;
  end;

  case FViewStyle of
    lvsReport:
    begin
      var LRowH := GetRowHeight;

      if LRowH <= 0 then
      begin
        Exit;
      end;

      { 그룹 머리글이 섞이면 항목 인덱스 ≠ 행이다 — 변환해서 잰다. }
      var LTop := ItemRow(AIndex) * LRowH;
      var LBottom := LTop + LRowH;
      var LViewH := ClientHeight - GetHeaderHeight;

      { 주의: <b>아직 자리를 못 잡았으면(높이가 머리글보다 작다) 건드리지 않는다.</b> 만들고 바로 고른 첫 항목이
        음수 보기 높이로 재어져 「아래에 있다」가 되고, 그만큼 내려 둔 채로 대화상자가 떴다 — 첫 줄이 머리글 밑에
        반쯤 가려졌다(컴포넌트 가져오기 목록). }
      if LViewH <= 0 then
      begin
        Exit;
      end;

      if LTop < ScrollTop then
      begin
        ScrollTop := LTop;
      end
      else
      if LBottom > ScrollTop + LViewH then
      begin
        ScrollTop := LBottom - LViewH;
      end;
    end;
    lvsLargeIcon, lvsSmallIcon:
    begin
      var LColCount := GetCellColCount;
      var LCellH := GetCellHeight;

      if (LColCount <= 0) or (LCellH <= 0) or (ClientHeight <= 0) then
      begin
        Exit;
      end;

      var LRow := AIndex div LColCount;
      var LTop := LRow * LCellH;
      var LBottom := LTop + LCellH;

      if LTop < ScrollTop then
      begin
        ScrollTop := LTop;
      end
      else
      if LBottom > ScrollTop + ClientHeight then
      begin
        ScrollTop := LBottom - ClientHeight;
      end;
    end;
    lvsList:
    begin
      var LRowsPerCol := GetCellRowsPerCol;
      var LCellW := GetCellWidth;

      if (LRowsPerCol <= 0) or (LCellW <= 0) then
      begin
        Exit;
      end;

      var LCol := AIndex div LRowsPerCol;
      var LLeft := LCol * LCellW;
      var LRight := LLeft + LCellW;

      if LLeft < ScrollLeft then
      begin
        ScrollLeft := LLeft;
      end
      else
      if LRight > ScrollLeft + ClientWidth then
      begin
        ScrollLeft := LRight - ClientWidth;
      end;
    end;
  end;
end;

function TCustomListView.GetCellColCount: Integer;
begin
  Result := 1;

  if not HandleAllocated then
  begin
    Exit;
  end;

  case FViewStyle of
    lvsLargeIcon, lvsSmallIcon:
    begin
      var LCellW := GetCellWidth;

      if LCellW > 0 then
      begin
        Result := Max(1, ClientWidth div LCellW);
      end;
    end;
    lvsList:
    begin
      var LRowsPerCol := GetCellRowsPerCol;

      if LRowsPerCol > 0 then
      begin
        Result := Max(1, (FItems.Count + LRowsPerCol - 1) div LRowsPerCol);
      end;
    end;
  end;
end;

function TCustomListView.GetCellHeight: Integer;
begin
  case FViewStyle of
    lvsLargeIcon:
    begin
      Result := MulDiv(LARGE_CELL_HEIGHT_LOGICAL, CurrentPPI, 96);
    end;
  else
    begin
      Result := GetRowHeight;
    end;
  end;
end;

function TCustomListView.GetCellRowsPerCol: Integer;
begin
  Result := 1;

  if not HandleAllocated then
  begin
    Exit;
  end;

  if FViewStyle = lvsList then
  begin
    var LCellH := GetCellHeight;

    if LCellH > 0 then
    begin
      Result := Max(1, ClientHeight div LCellH);
    end;
  end;
end;

function TCustomListView.GetCellWidth: Integer;
begin
  case FViewStyle of
    lvsLargeIcon:
    begin
      Result := MulDiv(LARGE_CELL_WIDTH_LOGICAL, CurrentPPI, 96);
    end;
    lvsSmallIcon, lvsList:
    begin
      Result := MulDiv(SMALL_CELL_WIDTH_LOGICAL, CurrentPPI, 96);
    end;
  else
    begin
      // lvsReport 는 셀 폭 개념 없음(컬럼 기반) — 호출되지 않음
      Result := 0;
    end;
  end;
end;

function TCustomListView.GetCount: Integer;
begin
  Result := FItems.Count;
end;

{ 체크박스 칸 폭(체크박스 + 오른쪽 여백). ShowCheckBoxes 가 꺼져 있으면 0. }
function TCustomListView.CheckBoxWidth: Integer;
begin
  if not FShowCheckBoxes then
  begin
    Exit(0);
  end;

  Result := MulDiv(ICON_SIZE_LOGICAL + ICON_GAP_LOGICAL, CurrentPPI, 96);
end;

{ 지정 행의 체크박스 사각(클라이언트 좌표). ShowCheckBoxes 가 꺼져 있으면 빈 사각. }
function TCustomListView.CheckBoxRect(AIndex: Integer): TRect;
begin
  Result := TRect.Empty;

  if not FShowCheckBoxes or (FViewStyle <> lvsReport) then
  begin
    Exit;
  end;

  if (AIndex < 0) or (AIndex >= FItems.Count) then
  begin
    Exit;
  end;

  var LRowH := GetRowHeight;
  var LTop := GetHeaderHeight + ItemRow(AIndex) * LRowH - ScrollTop;
  var LSize := MulDiv(ICON_SIZE_LOGICAL, CurrentPPI, 96);
  var LPad := MulDiv(TEXT_PAD_LOGICAL, CurrentPPI, 96);
  var LX := LPad - ScrollLeft;

  Result := Rect(LX, LTop + (LRowH - LSize) div 2, LX + LSize, LTop + (LRowH + LSize) div 2);
end;

{ 헤더의 전체선택 체크박스 사각. }
function TCustomListView.HeaderCheckRect: TRect;
begin
  Result := TRect.Empty;

  if not FShowCheckBoxes or (FViewStyle <> lvsReport) then
  begin
    Exit;
  end;

  var LHeaderH := GetHeaderHeight;
  var LSize := MulDiv(ICON_SIZE_LOGICAL, CurrentPPI, 96);
  var LPad := MulDiv(TEXT_PAD_LOGICAL, CurrentPPI, 96);
  var LX := LPad - ScrollLeft;

  Result := Rect(LX, (LHeaderH - LSize) div 2, LX + LSize, (LHeaderH + LSize) div 2);
end;

function TCustomListView.AllChecked: Boolean;
begin
  Result := (FItems.Count > 0) and (FItems.FCheckedCount = FItems.Count);
end;

function TCustomListView.AnyChecked: Boolean;
begin
  Result := FItems.FCheckedCount > 0;
end;

function TCustomListView.CheckedCount: Integer;
begin
  Result := FItems.FCheckedCount;
end;

procedure TCustomListView.CheckAll(AChecked: Boolean);
begin
  for var I := 0 to FItems.Count - 1 do
  begin
    FItems[I].Checked := AChecked;
  end;

  Invalidate;
end;

procedure TCustomListView.SetMultiSelect(AValue: Boolean);
begin
  if FMultiSelect = AValue then
  begin
    Exit;
  end;

  FMultiSelect := AValue;

  { 주의: 끄는 순간 여러 개가 선택된 채로 남지 않게 한다 — 값만 바꾸고 두면 화면에는
    여러 줄이 선택돼 있는데 컨트롤은 단일선택이라고 믿는 어긋난 상태가 된다
    (형제 TListBox·TThumbView 와 같은 규칙). }
  if not FMultiSelect then
  begin
    for var I := 0 to FItems.Count - 1 do
    begin
      if (I <> FSelectedIndex) and FItems[I].Selected then
      begin
        FItems[I].Selected := False;
      end;
    end;

    Invalidate;
  end;
end;

procedure TCustomListView.SetShowCheckBoxes(AValue: Boolean);
begin
  if FShowCheckBoxes <> AValue then
  begin
    FShowCheckBoxes := AValue;
    UpdateLayout;
    Invalidate;
  end;
end;

procedure TCustomListView.AutoFitColumn(AIndex: Integer);
begin
  if (AIndex < 0) or (AIndex >= FColumns.Count) then
  begin
    Exit;
  end;

  InitD2D;
  if D2D = nil then
  begin
    Exit;
  end;

  { 주의: 렌더와 같은 폰트로 잰다 — 다른 폰트로 재면 글자가 잘리거나 여백이 남는다. }
  D2D.SetFont(Font.Name, Font.Size);

  { 주의: DrawTextRect 는 받은 사각형 안쪽으로 여백 4 를 <b>더</b> 들이고 넘치면 잘라낸다.
    잰 글자 폭만 주면 정확히 그 여백만큼 모자라 가장 긴 값이 '…' 로 끝난다 — 맞춤이
    맞지 않는 것처럼 보이던 원인이다. 양쪽 몫을 여기서 더해 둔다. }
  var LInnerPad := MulDiv(4, CurrentPPI, 96) * 2;

  var LMax := D2D.TextWidth(FColumns[AIndex].Caption) + LInnerPad;

  { 정렬 화살표가 붙는 컬럼은 그만큼 더 필요하다 — 안 그러면 맞춘 직후 캡션이 잘린다. }
  if SortLevelOf(AIndex) >= 0 then
  begin
    LMax := LMax + D2D.TextWidth(' ▲9');
  end;

  for var I := 0 to FItems.Count - 1 do
  begin
    var LText: string;
    if AIndex = 0 then
    begin
      LText := FItems[I].Caption;
    end
    else
    if (AIndex - 1) < FItems[I].SubItems.Count then
    begin
      LText := FItems[I].SubItems[AIndex - 1];
    end
    else
    begin
      LText := '';
    end;

    var LW := D2D.TextWidth(LText) + LInnerPad;

    { 주의: 첫 컬럼은 글자 앞에 아이콘이 붙는다 — 그 폭을 안 세면 아이콘을 가진 행의 캡션이
      맞춘 직후에도 잘린다. 행마다 아이콘 유무가 다르므로 <b>행별로</b> 더한다. }
    if AIndex = 0 then
    begin
      LW := LW + ItemIconWidth(I);
    end;

    if LW > LMax then
    begin
      LMax := LW;
    end;
  end;

  { 셀 좌우 여백 + (첫 컬럼이면) 체크박스 칸. 페인트가 자리를 비우는 것과 같은 값이다. }
  var LPad := MulDiv(TEXT_PAD_LOGICAL, CurrentPPI, 96) * 2;
  var LTotal := LMax + LPad;

  if AIndex = 0 then
  begin
    LTotal := LTotal + CheckBoxWidth;
  end;

  { 물리 px → 96DPI 논리값으로 되돌려 저장한다(Width 는 논리값이다). }
  var LLogical := MulDiv(LTotal, 96, CurrentPPI);
  if LLogical < MIN_COL_WIDTH_LOGICAL then
  begin
    LLogical := MIN_COL_WIDTH_LOGICAL;
  end;

  FColumns[AIndex].Width := LLogical;
end;

procedure TCustomListView.AutoFitColumns;
begin
  for var I := 0 to FColumns.Count - 1 do
  begin
    AutoFitColumn(I);
  end;
end;

function TCustomListView.GetHeaderHeight: Integer;
begin
  Result := MulDiv(HEADER_HEIGHT_LOGICAL, CurrentPPI, 96);
end;

function TCustomListView.GetItem(AIndex: Integer): TListItem;
begin
  Result := FItems[AIndex];
end;

function TCustomListView.GetLargeIconSize: Integer;
begin
  Result := MulDiv(LARGE_ICON_SIZE_LOGICAL, CurrentPPI, 96);
end;

function TCustomListView.GetRowHeight: Integer;
begin
  Result := MulDiv(ROW_HEIGHT_LOGICAL, CurrentPPI, 96);
end;

function TCustomListView.GetTotalColWidth: Integer;
begin
  Result := 0;

  for var I := 0 to FColumns.Count - 1 do
  begin
    Result := Result + MulDiv(FColumns[I].Width, CurrentPPI, 96);
  end;
end;

function TCustomListView.IndexAt(AX, AY: Integer): Integer;
begin
  Result := -1;

  case FViewStyle of
    lvsReport:
    begin
      Result := IndexAtY(AY);
    end;
    lvsLargeIcon, lvsSmallIcon:
    begin
      var LCellW := GetCellWidth;
      var LCellH := GetCellHeight;

      if (LCellW <= 0) or (LCellH <= 0) then
      begin
        Exit;
      end;

      var LColCount := GetCellColCount;
      var LContentX := AX + ScrollLeft;
      var LContentY := AY + ScrollTop;
      var LCol := LContentX div LCellW;
      var LRow := LContentY div LCellH;

      if (LCol < 0) or (LRow < 0) or (LCol >= LColCount) then
      begin
        Exit;
      end;

      var LIdx := LRow * LColCount + LCol;

      if (LIdx >= 0) and (LIdx < FItems.Count) then
      begin
        Result := LIdx;
      end;
    end;
    lvsList:
    begin
      var LCellW := GetCellWidth;
      var LCellH := GetCellHeight;

      if (LCellW <= 0) or (LCellH <= 0) then
      begin
        Exit;
      end;

      var LRowsPerCol := GetCellRowsPerCol;
      var LContentX := AX + ScrollLeft;
      var LContentY := AY + ScrollTop;
      var LCol := LContentX div LCellW;
      var LRow := LContentY div LCellH;

      if (LCol < 0) or (LRow < 0) or (LRow >= LRowsPerCol) then
      begin
        Exit;
      end;

      var LIdx := LCol * LRowsPerCol + LRow;

      if (LIdx >= 0) and (LIdx < FItems.Count) then
      begin
        Result := LIdx;
      end;
    end;
  end;
end;

function TCustomListView.IndexAtY(AY: Integer): Integer;
begin
  var LHeaderH := GetHeaderHeight;

  if AY < LHeaderH then
  begin
    Result := -1;
    Exit;
  end;

  var LRowH := GetRowHeight;

  if LRowH <= 0 then
  begin
    Result := -1;
    Exit;
  end;

  var LContentY := (AY - LHeaderH) + ScrollTop;

  if LContentY < 0 then
  begin
    Result := -1;
    Exit;
  end;

  var LRow := LContentY div LRowH;

  if LRow >= RowCount then
  begin
    Exit(-1);
  end;

  { 주의: 행이 아니라 <b>항목</b> 인덱스를 돌려준다 — 그룹 머리글을 누르면 -1 이 나가야
    선택·편집이 머리글을 항목으로 착각하지 않는다. }
  Result := RowItemIndex(LRow);
end;

function TCustomListView.ItemIconBitmap(AIndex: Integer): ID2D1Bitmap;
begin
  Result := nil;
end;

function TCustomListView.ItemIconWidth(AIndex: Integer): Integer;
begin
  Result := 0;
  if (AIndex < 0) or (AIndex >= FItems.Count) then
  begin
    Exit;
  end;

  { 주의: DrawItemIcon 과 <b>같은 판정</b>을 쓴다(비트맵 우선, 없으면 아이콘 레지스트리) —
    재는 쪽과 그리는 쪽이 다른 규칙을 쓰면 폭 맞춤이 늘 어긋난다. 여기서는 그리지 않고
    자리만 계산한다. }
  if (ItemIconBitmap(AIndex) = nil) and
     (ItemIcon(GetImages, FItems[AIndex].ImageIndex, FItems[AIndex].IconName) = nil) then
  begin
    Exit;
  end;

  Result := MulDiv(ICON_SIZE_LOGICAL + ICON_GAP_LOGICAL, CurrentPPI, 96);
end;

function TCustomListView.DrawItemIcon(AIndex, AX, AY, ASize: Integer; AColor: TColor): Integer;
begin
  Result := 0;
  if (AIndex < 0) or (AIndex >= FItems.Count) then
  begin
    Exit;
  end;

  { 서브클래스가 준 비트맵이 우선 — 시스템 아이콘(탐색기 등)을 그대로 쓰는 경로다. }
  var LBitmap := ItemIconBitmap(AIndex);
  if Assigned(LBitmap) then
  begin
    D2D.DrawBitmap(LBitmap, Rect(AX, AY, AX + ASize, AY + ASize));
    Exit(ASize);
  end;

  var LIcon := ItemIcon(GetImages, FItems[AIndex].ImageIndex, FItems[AIndex].IconName);
  if LIcon = nil then
  begin
    Exit;
  end;

  LIcon.Draw(D2D, AX, AY, ASize, AColor, 1.0);
  Result := ASize;
end;

function TCustomListView.GetImages: TImageList;
begin
  Result := FImagesLink.Images;
end;

procedure TCustomListView.SetImages(AValue: TImageList);
begin
  FImagesLink.Images := AValue;
  Invalidate;
end;

procedure TCustomListView.SetGridLines(AValue: Boolean);
begin
  if FGridLines = AValue then
  begin
    Exit;
  end;

  FGridLines := AValue;
  Invalidate;
end;

function TCustomListView.ArrowKeysMoveSelection: Boolean;
begin
  Result := True;
end;

function TCustomListView.ScrollRowHeight: Integer;
begin
  Result := GetRowHeight;
end;

function TCustomListView.RowNumberGutter: Integer;
begin
  Result := 0;
  if not FShowRowNumbers or (FViewStyle <> lvsReport) then
  begin
    Exit;
  end;

  { 주의: 자릿수만큼 넓힌다 — 「1000」이 잘리면 번호를 켠 뜻이 없다. }
  var LDigits := Max(2, Length(IntToStr(Max(1, FItems.Count))));
  Result := MulDiv(10 + LDigits * 8, CurrentPPI, 96);
end;

procedure TCustomListView.SetShowRowNumbers(AValue: Boolean);
begin
  if FShowRowNumbers = AValue then
  begin
    Exit;
  end;

  FShowRowNumbers := AValue;
  Invalidate;
end;

procedure TCustomListView.KeyPress(var AKey: Char);
const
  TYPEAHEAD_RESET_MS = 1000;
begin
  inherited;

  if FreedInEvent then
  begin
    Exit;
  end;

  if (AKey < ' ') or (FItems.Count = 0) then
  begin
    Exit;
  end;

  var LNow := Winapi.Windows.GetTickCount;
  if (FTypeAhead <> '') and (LNow - FTypeAheadTick > TYPEAHEAD_RESET_MS) then
  begin
    FTypeAhead := '';
  end;

  FTypeAheadTick := LNow;

  { 같은 글자를 거듭 치면 그 글자로 시작하는 항목을 차례로 돈다(탐색기와 같다) }
  var LPrefix := FTypeAhead + AKey;
  var LStart := FSelectedIndex + 1;
  if (Length(FTypeAhead) = 1) and SameText(FTypeAhead, string(AKey)) then
  begin
    LPrefix := string(AKey);
  end
  else
  if FTypeAhead <> '' then
  begin
    LStart := Max(FSelectedIndex, 0);
  end;

  for var I := 0 to FItems.Count - 1 do
  begin
    var LIdx := (LStart + I) mod FItems.Count;
    if SameText(Copy(FItems[LIdx].Caption, 1, Length(LPrefix)), LPrefix) then
    begin
      FTypeAhead := LPrefix;
      SetSelectedIndex(LIdx);
      AKey := #0;

      Exit;
    end;
  end;

  if Length(LPrefix) > 1 then
  begin
    FTypeAhead := '';
  end;
end;

procedure TCustomListView.KeyDown(var AKey: Word; AShift: TShiftState);
begin
  inherited;

  if FreedInEvent then
  begin
    Exit;
  end;

  if csDestroying in ComponentState then
  begin
    Exit;
  end;

  if FItems.Count = 0 then
  begin
    Exit;
  end;

  { Enter: 고른 항목을 연다 — 더블클릭과 같은 활성화(OnItemDblClick). Windows 목록 보기와 같다. }
  if (AKey = VK_RETURN) and (FSelectedIndex >= 0) and (FSelectedIndex < FItems.Count) then
  begin
    if Assigned(FOnItemDblClick) then
    begin
      FOnItemDblClick(Self, FSelectedIndex);
    end;
    AKey := 0;

    Exit;
  end;

  if (AKey = VK_F2) and FAllowItemEdit and (FSelectedIndex >= 0) then
  begin
    AKey := 0;
    BeginItemEdit(FSelectedIndex);

    Exit;
  end;

  { Space: 고른 항목의 체크를 뒤집는다(상자를 보여 줄 때만) — 형제 TListBox 와 같다. 마우스로만 되면 키보드로 켜고 끌 수 없다. }
  if FShowCheckBoxes and (AKey = VK_SPACE) and (FSelectedIndex >= 0) and (FSelectedIndex < FItems.Count) then
  begin
    AKey := 0;
    FItems[FSelectedIndex].Checked := not FItems[FSelectedIndex].Checked;
    Invalidate;
    if Assigned(FOnItemChecked) then
    begin
      FOnItemChecked(Self, FSelectedIndex);
    end;

    Exit;
  end;

  { Ctrl+A 전체 선택 — 다중 선택일 때만. }
  if FMultiSelect and (AKey = Ord('A')) and (ssCtrl in AShift) then
  begin
    SelectAll;
    AKey := 0;

    Exit;
  end;

  var LNew := FSelectedIndex;

  case FViewStyle of
    lvsReport:
    begin
      var LRowH := GetRowHeight;
      var LViewH := ClientHeight - GetHeaderHeight;
      var LPageRows := Max(1, LViewH div Max(1, LRowH));

      case AKey of
        VK_UP:
        begin
          LNew := LNew - 1;
        end;
        VK_DOWN:
        begin
          LNew := LNew + 1;
        end;
        VK_HOME:
        begin
          LNew := 0;
        end;
        VK_END:
        begin
          LNew := FItems.Count - 1;
        end;
        VK_PRIOR:
        begin
          LNew := LNew - LPageRows;
        end;
        VK_NEXT:
        begin
          LNew := LNew + LPageRows;
        end;
      else
        begin
          Exit;
        end;
      end;
    end;
    lvsLargeIcon, lvsSmallIcon:
    begin
      var LColCount := GetCellColCount;
      var LCellH := GetCellHeight;
      var LPageRows := Max(1, ClientHeight div Max(1, LCellH));

      case AKey of
        VK_LEFT:
        begin
          LNew := LNew - 1;
        end;
        VK_RIGHT:
        begin
          LNew := LNew + 1;
        end;
        VK_UP:
        begin
          LNew := LNew - LColCount;
        end;
        VK_DOWN:
        begin
          LNew := LNew + LColCount;
        end;
        VK_HOME:
        begin
          LNew := 0;
        end;
        VK_END:
        begin
          LNew := FItems.Count - 1;
        end;
        VK_PRIOR:
        begin
          LNew := LNew - LPageRows * LColCount;
        end;
        VK_NEXT:
        begin
          LNew := LNew + LPageRows * LColCount;
        end;
      else
        begin
          Exit;
        end;
      end;
    end;
    lvsList:
    begin
      var LRowsPerCol := GetCellRowsPerCol;
      var LCellW := GetCellWidth;
      var LPageCols := Max(1, ClientWidth div Max(1, LCellW));

      case AKey of
        VK_UP:
        begin
          LNew := LNew - 1;
        end;
        VK_DOWN:
        begin
          LNew := LNew + 1;
        end;
        VK_LEFT:
        begin
          LNew := LNew - LRowsPerCol;
        end;
        VK_RIGHT:
        begin
          LNew := LNew + LRowsPerCol;
        end;
        VK_HOME:
        begin
          LNew := 0;
        end;
        VK_END:
        begin
          LNew := FItems.Count - 1;
        end;
        VK_PRIOR:
        begin
          LNew := LNew - LPageCols * LRowsPerCol;
        end;
        VK_NEXT:
        begin
          LNew := LNew + LPageCols * LRowsPerCol;
        end;
      else
        begin
          Exit;
        end;
      end;
    end;
  else
    begin
      Exit;
    end;
  end;

  LNew := EnsureRange(LNew, 0, FItems.Count - 1);

  { Shift 를 누른 채 움직이면 앵커부터 범위를 넓힌다(탐색기와 같다). }
  if FMultiSelect and (ssShift in AShift) then
  begin
    ExtendSelectionTo(LNew);
  end
  else
  begin
    SetSelectedIndex(LNew);
  end;

  AKey := 0;
end;

procedure TCustomListView.MouseDown(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer);
begin
  inherited;

  if FreedInEvent then
  begin
    Exit;
  end;

  if csDestroying in ComponentState then
  begin
    Exit;
  end;

  if IsScrollDragging or IsScrollBarHit(AX, AY) then
  begin
    Exit;
  end;

  if AButton <> mbLeft then
  begin
    Exit;
  end;

  { Report 모드: 헤더 클릭 → 컬럼 정렬 토글 }
  if FViewStyle = lvsReport then
  begin
    var LHeaderH := GetHeaderHeight;

    if AY < LHeaderH then
    begin
      { 컬럼 경계 드래그 → 너비 리사이즈 시작 }
      var LDivCol := HeaderDividerAtX(AX);

      if (LDivCol >= 0) and (LDivCol < FColumns.Count) then
      begin
        { 경계 <b>더블클릭</b>은 그 컬럼을 내용 폭에 맞춘다 — 탐색기·TListView 관행이다. }
        if ssDouble in AShift then
        begin
          AutoFitColumn(LDivCol);
          Exit;
        end;

        FResizingCol  := LDivCol;
        FResizeStartX := AX;
        FResizeStartW := FColumns[LDivCol].Width;
        MouseCapture  := True;
        Exit;
      end;

      { 전체선택 체크박스가 정렬보다 우선한다 — 같은 헤더 칸을 공유하므로
        체크박스를 눌렀는데 정렬까지 바뀌면 놀랍다. }
      if FShowCheckBoxes and PtInRect(HeaderCheckRect, Point(AX, AY)) then
      begin
        CheckAll(not AllChecked);
        if Assigned(FOnItemChecked) then
        begin
          for var I := 0 to FItems.Count - 1 do
          begin
            FOnItemChecked(Self, I);
          end;
        end;

        Exit;
      end;

      var LCol := ColAtX(AX);

      if FHeaderSort and (LCol >= 0) and (LCol < FColumns.Count) then
      begin
        { 주의: 3상태 순환 — 오름 → 내림 → <b>없음</b>.
          "없음"이 있어야 정렬 안 한 원래 순서로 돌아갈 수 있다.
          MultiSort + Ctrl 이면 기존 순위를 유지한 채 이 컬럼을 뒤에 붙인다. }
        var LAdd := FMultiSort and (ssCtrl in AShift);
        var LLevel := SortLevelOf(LCol);

        if LLevel >= 0 then
        begin
          { 이미 정렬 중인 컬럼 — 그 단계만 순환시킨다(순위는 유지). }
          case FSortLevels[LLevel].Dir of
            lsdAscending:
              FSortLevels[LLevel].Dir := lsdDescending;

            else
              begin
                { 내림 다음은 '없음' — 이 단계를 빼낸다. 뒤 단계가 한 칸씩 당겨진다. }
                Delete(FSortLevels, LLevel, 1);
              end;
          end;
        end
        else
        begin
          if not LAdd then
          begin
            FSortLevels := nil;
          end;

          var LNew := Default(TListSortLevel);
          LNew.Col := LCol;
          LNew.Dir := lsdAscending;
          FSortLevels := FSortLevels + [LNew];
        end;

        SortItems;
        Invalidate;
      end;

      Exit;
    end;
  end;

  { 아이템 클릭 → 선택 }
  var LIdx := IndexAt(AX, AY);

  { 체크박스를 눌렀으면 토글만 하고 선택은 바꾸지 않는다 —
    체크와 선택은 서로 다른 개념이라 한 번의 클릭이 둘 다 바꾸면 예측하기 어렵다. }
  if FShowCheckBoxes and (LIdx >= 0) and (LIdx < FItems.Count) and
     PtInRect(CheckBoxRect(LIdx), Point(AX, AY)) then
  begin
    FItems[LIdx].Checked := not FItems[LIdx].Checked;
    Invalidate;
    if Assigned(FOnItemChecked) then
    begin
      FOnItemChecked(Self, LIdx);
    end;

    Exit;
  end;

  if (LIdx >= 0) and (LIdx < FItems.Count) then
  begin
    SetFocus;

    { 탐색기와 같은 규칙 — Ctrl 은 토글, Shift 는 앵커부터 범위, 그냥 클릭은 하나만. }
    if FMultiSelect and (ssShift in AShift) then
    begin
      ExtendSelectionTo(LIdx);

      Exit;
    end;

    if FMultiSelect and (ssCtrl in AShift) then
    begin
      FItems[LIdx].Selected := not FItems[LIdx].Selected;
      FSelectedIndex := LIdx;
      FAnchorIndex := LIdx;

      if Assigned(FOnSelect) then
      begin
        FOnSelect(Self);
      end;

      Invalidate;

      Exit;
    end;

    { 끌기 재배치 준비 — 실제 시작은 MouseMove 에서 임계값을 넘겨야 한다.
      (클릭만 해도 끌기로 보면 선택이 흔들린다 — TListBox 와 같은 규칙) }
    if CanDragReorder then
    begin
      FDragIndex := LIdx;
      FDragStartY := AY;
      FIsDragging := False;
    end;

    SetSelectedIndex(LIdx);

    Exit;
  end;

  { 빈 자리에서 끌기 — 사각형으로 여러 항목을 고른다(탐색기와 같다). Ctrl 을 누르고 시작하면 기존 선택에 보탠다. }
  if FMultiSelect and (FItems.Count > 0) then
  begin
    SetFocus;
    SetLength(FBandBase, FItems.Count);
    for var I := 0 to FItems.Count - 1 do
    begin
      FBandBase[I] := (ssCtrl in AShift) and FItems[I].Selected;
    end;

    FBandStartX := AX + ScrollLeft;
    FBandStartY := AY + ScrollTop;
    FBandCurX := FBandStartX;
    FBandCurY := FBandStartY;
    FBandActive := True;
    MouseCapture := True;
  end;
end;

function TCustomListView.BandRect: TRect;
begin
  Result := Rect(System.Math.Min(FBandStartX, FBandCurX) - ScrollLeft,
    System.Math.Min(FBandStartY, FBandCurY) - ScrollTop,
    System.Math.Max(FBandStartX, FBandCurX) - ScrollLeft,
    System.Math.Max(FBandStartY, FBandCurY) - ScrollTop);
end;

procedure TCustomListView.UpdateBandSelection;
begin
  { 사각형 안을 일정 간격으로 짚어 닿은 항목을 모은다 — 보기 방식마다 항목 모양이 달라 한 곳에서 풀기 위함이다 }
  var LHit: TArray<Boolean> := nil;
  SetLength(LHit, FItems.Count);
  var LBand := BandRect;
  var LStep := System.Math.Max(4, MulDiv(8, CurrentPPI, 96));
  var LY := LBand.Top;
  while True do
  begin
    var LX := LBand.Left;
    while True do
    begin
      var LIdx := IndexAt(LX, LY);
      if (LIdx >= 0) and (LIdx < FItems.Count) then
      begin
        LHit[LIdx] := True;
      end;

      if LX >= LBand.Right then
      begin
        Break;
      end;

      LX := System.Math.Min(LX + LStep, LBand.Right);
    end;

    if LY >= LBand.Bottom then
    begin
      Break;
    end;

    LY := System.Math.Min(LY + LStep, LBand.Bottom);
  end;

  for var I := 0 to FItems.Count - 1 do
  begin
    FItems[I].Selected := LHit[I] or ((I < Length(FBandBase)) and FBandBase[I]);
  end;
end;

procedure TCustomListView.MouseMove(AShift: TShiftState; AX, AY: Integer);
begin
  inherited;

  if FreedInEvent then
  begin
    Exit;
  end;

  if csDestroying in ComponentState then
  begin
    Exit;
  end;

  if IsScrollDragging then
  begin
    Exit;
  end;

  if FBandActive then
  begin
    FBandCurX := AX + ScrollLeft;
    FBandCurY := AY + ScrollTop;
    UpdateBandSelection;
    Invalidate;

    Exit;
  end;

  { 컬럼 너비 리사이즈 진행 중 }
  if FResizingCol >= 0 then
  begin
    var LDelta := MulDiv(AX - FResizeStartX, 96, CurrentPPI);   // 디바이스 → 논리 픽셀
    var LNewW := FResizeStartW + LDelta;

    if LNewW < MIN_COL_WIDTH_LOGICAL then
    begin
      LNewW := MIN_COL_WIDTH_LOGICAL;
    end;

    if FColumns[FResizingCol].Width <> LNewW then
    begin
      FColumns[FResizingCol].Width := LNewW;
      UpdateLayout;
      Invalidate;
    end;

    Exit;
  end;

  { 끌기 재배치 진행 — 임계값(3px)을 넘으면 시작하고 삽입 위치를 계속 갱신한다. }
  if FDragIndex >= 0 then
  begin
    if not FIsDragging and (Abs(AY - FDragStartY) > 3) then
    begin
      FIsDragging := True;
    end;

    if FIsDragging then
    begin
      var LDrop := IndexAtY(AY);

      { FDropIndex 는 「이 항목 앞에 끼운다」 다(표시선이 그 항목 위에 그려진다). 목록 아래 빈 자리로 끌면 맨 끝 —
        항목 수와 같은 값이고, 표시선은 마지막 항목 아래에 그린다. }
      if LDrop < 0 then
      begin
        LDrop := FItems.Count;
      end;

      if LDrop <> FDropIndex then
      begin
        FDropIndex := LDrop;
        Invalidate;
      end;

      Exit;
    end;
  end;

  { 헤더 컬럼 경계 위에서는 좌우 리사이즈 커서 }
  if (FViewStyle = lvsReport) and (AY < GetHeaderHeight) and (HeaderDividerAtX(AX) >= 0) then
  begin
    Cursor := crSizeWE;
  end
  else
  begin
    Cursor := crDefault;
  end;

  var LNewHover := IndexAt(AX, AY);

  if LNewHover <> FHoverIndex then
  begin
    FHoverIndex := LNewHover;
    ChangeHotPart(LNewHover);   { 행 인덱스가 곧 부분 ID — "없음"인 -1 이 NO_PART 와 맞는다 }
    Invalidate;
  end;
end;

{ an item, not the header or the empty place below; and not where the press already moves the item in its list }
function TCustomListView.CanDragFrom(X, Y: Integer): Boolean;
begin
  Result := inherited CanDragFrom(X, Y) and (FDragIndex < 0) and (FResizingCol < 0) and (IndexAt(X, Y) >= 0);
end;

procedure TCustomListView.CancelPointerTracking;
begin
  inherited;

  if (FDragIndex >= 0) or (FDropIndex >= 0) or (FResizingCol >= 0) or FBandActive then
  begin
    FBandActive := False;
    FIsDragging := False;
    FDragIndex := -1;
    FDropIndex := -1;
    FResizingCol := -1;
    Invalidate;
  end;
end;

procedure TCustomListView.MouseUp(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer);
begin
  inherited;

  if FreedInEvent then
  begin
    Exit;
  end;

  if FBandActive then
  begin
    FBandActive := False;
    MouseCapture := False;
    if Assigned(FOnSelect) then
    begin
      FOnSelect(Self);
    end;

    Invalidate;
  end;

  if FResizingCol >= 0 then
  begin
    FResizingCol := -1;
    MouseCapture := False;
  end;

  { 자기 앞(FDragIndex)이나 자기 바로 뒤(FDragIndex + 1) 앞에 끼우는 것은 제자리다. }
  if FIsDragging and (FDragIndex >= 0) and (FDropIndex >= 0) and (FDropIndex <> FDragIndex) and
    (FDropIndex <> FDragIndex + 1) then
  begin
    { 주의: 아래로 옮기면 자기가 빠진 만큼 뒤 항목이 당겨진다 — 「D 앞」 에 놓으려면 D 의 옛 번호보다 하나 앞이다.
      그대로 넘기면 표시선보다 한 칸 아래(D 뒤)에 놓인다. }
    var LTarget := FDropIndex;
    if LTarget > FDragIndex then
    begin
      Dec(LTarget);
    end;

    MoveItem(FDragIndex, LTarget);
    SetSelectedIndex(LTarget);

    if Assigned(FOnItemMoved) then
    begin
      FOnItemMoved(Self, LTarget);
    end;
  end;

  if FDragIndex >= 0 then
  begin
    FDragIndex := -1;
    FDropIndex := -1;
    FIsDragging := False;
    Invalidate;
  end;
end;

function TCustomListView.CanDragReorder: Boolean;
begin
  { 주의: 그룹으로 묶여 있으면 끌기를 받지 않는다 — 그룹 사이로 끌었을 때 어느 그룹에
    넣으라는 뜻인지 정할 수 없다. FRows 가 비어 있지 않으면 그룹 표시 중이다.
    주의: <b>정렬 중에도 받지 않는다.</b> 처음에는 "옮길 수는 있되 다시 정렬하면
    되돌아간다" 고 문서에만 적어 두었는데, 사용자 눈에는 <b>옮긴 것이 제자리로
    튀는</b> 것으로 보인다 — 그룹을 막은 것과 같은 이유(결과가 유지되지 않는다)이므로
    같은 규칙을 적용한다. }
  Result := FAllowDragReorder and (FViewStyle = lvsReport) and
    (Length(FRows) = 0) and (Length(FSortLevels) = 0);
end;

procedure TCustomListView.MoveItem(AFrom, ATo: Integer);
begin
  if (AFrom < 0) or (AFrom >= FItems.Count) or (AFrom = ATo) then
  begin
    Exit;
  end;

  if ATo < 0 then
  begin
    ATo := 0;
  end;

  if ATo >= FItems.Count then
  begin
    ATo := FItems.Count - 1;
  end;

  { 주의: TCollection 은 Index 대입으로 재배치한다 — Remove/Insert 를 쓰면 소유 목록이
    항목을 해제해 옮기려던 것이 사라진다(TListBox 에서 겪은 함정과 같다). }
  FItems[AFrom].Index := ATo;
  UpdateLayout;
  Invalidate;
end;

function TCustomListView.DrawsLiteralText: Boolean;
begin
  Result := True;
end;

function TCustomListView.PaintsChosenColor: Boolean;
begin
  Result := True;
end;

function TCustomListView.IsDefaultColor(AValue: TColor): Boolean;
begin
  Result := inherited IsDefaultColor(AValue) or (AValue = clWindow);
end;

procedure TCustomListView.DoPaintD2D(ACanvas: TD2DCanvas);
begin
  { 콘텐츠 배경 box — 미지정 시 기존 Theme('bg') = 회귀 0. 부분(part) 스타일은 뷰 모드
    분기 밖에서 1회만 해석(핫패스) — line/altrow/item(hover·selected)/header 를 여기서
    미리 풀고, 4개 뷰 모드(report/icons/list) 가 값만 공유해 쓴다. }
  var LStyle := ResolvedStyle(ssNormal);
  var LBgCol: TColor;
  if ResolveStyleColor(LStyle.Bg, STYLE_TRANSPARENT, LBgCol) then
  begin
    D2D.FillRect(ClientRect, LBgCol);
  end
  else
  begin
    D2D.Clear(Theme('bg'));
  end;

  { 빈 목록 안내 — 판정은 여기서(무엇이 "비었나"는 파생만 안다), 그리기는 베이스에서. }
  if FItems.Count = 0 then
  begin
    PaintEmptyText;
  end;

  var LLineStyle := ResolvedPartStyle('line', ssNormal);
  var LLineColor: TColor;
  ResolveStyleColor(LLineStyle.BorderColor, Theme('border'), LLineColor);

  var LAltStyle := ResolvedPartStyle('altrow', ssNormal);
  var LAltDefault: TColor;
  ResolveStyleColor(LAltStyle.Bg, Theme('grid.row.alt.bg'), LAltDefault);

  var LSelStyle := ResolvedPartStyle('item', ssSelected);
  var LSelBg: TColor;
  ResolveStyleColor(LSelStyle.Bg, Theme('accent'), LSelBg);


  { 포커스가 없을 때 선택 강조를 죽이는 배수(Windows 표준). 주의: 진하게 남겨 두면 키보드가
    지금 어디로 가는지 알 수 없고, 탭으로 들어와도 화면이 달라지지 않는다. 지우지는 않는다 —
    선택이 어디였는지는 여전히 읽혀야 한다. }
  var LSelFade: Single := 1.0;
  if not Focused then
  begin
    LSelFade := 0.45;
  end;

  var LHoverStyle := ResolvedPartStyle('item', ssHover);
  var LHoverBg: TColor;
  ResolveStyleColor(LHoverStyle.Bg, Theme('accent'), LHoverBg);

  var LItemStyle := ResolvedPartStyle('item', ssNormal);
  var LItemFg: TColor;
  if not ChosenTextColor(ssNormal, LItemFg, 'item') then
  begin
    ResolveStyleColor(LItemStyle.Fg, Theme('text'), LItemFg);
  end;
  var LSelFg: TColor;
  { the selection's back is half see-through: the item's own text color, as the list box (the inverse one, white, was not
    readable on it) }
  ResolveStyleColor(LSelStyle.Fg, LItemFg, LSelFg);

  // 아이콘 틴트 — 아이콘·목록 모드가 항목마다 쓰므로 이름 조회를 한 번으로.
  var LIconTint := Theme('text');

  var LHeaderStyle := ResolvedPartStyle('header', ssNormal);
  var LHeaderBg: TColor;
  ResolveStyleColor(LHeaderStyle.Bg, Theme('bg.input'), LHeaderBg);
  var LHeaderFg: TColor;
  ResolveStyleColor(LHeaderStyle.Fg, Theme('text'), LHeaderFg);
  var LHeaderLine: TColor;
  ResolveStyleColor(LHeaderStyle.BorderColor, Theme('border'), LHeaderLine);

  case FViewStyle of
    lvsReport:
    begin
      var LHeaderH  := GetHeaderHeight;
      var LRowH     := GetRowHeight;
      var LIconSize := MulDiv(ICON_SIZE_LOGICAL, CurrentPPI, 96);
      var LIconGap  := MulDiv(ICON_GAP_LOGICAL, CurrentPPI, 96);
      var LTextPad  := MulDiv(TEXT_PAD_LOGICAL, CurrentPPI, 96);

      { ---- 컬럼 헤더 (고정 상단 — 수평 스크롤만 반영) ---- }
      D2D.FillRect(Rect(0, 0, ClientWidth, LHeaderH), LHeaderBg);
      PushPartStyleFont(D2D, LHeaderStyle, Font.Name, Font.Size);

      var LHX := RowNumberGutter - ScrollLeft;

      for var I := 0 to FColumns.Count - 1 do
      begin
        var LColW := MulDiv(FColumns[I].Width, CurrentPPI, 96);

        if LHX + LColW > 0 then
        begin
          { 컬럼 구분선 }
          if I > 0 then
          begin
            var LDivPad := MulDiv(HEADER_DIV_PAD_LOGICAL, CurrentPPI, 96);
            D2D.FillRect(Rect(LHX, LDivPad, LHX + 1, LHeaderH - LDivPad), LHeaderLine);
          end;

          { 헤더 캡션 + 정렬 방향 표시 }
          var LCaption: string;

          LCaption := FColumns[I].Caption;

          var LLvl := SortLevelOf(I);
          if LLvl >= 0 then
          begin
            if FSortLevels[LLvl].Dir = lsdAscending then
            begin
              LCaption := LCaption + ' ▲';
            end
            else
            begin
              LCaption := LCaption + ' ▼';
            end;

            { 단계가 둘 이상일 때만 순위 번호를 붙인다 — 하나뿐이면 군더더기다. }
            if Length(FSortLevels) > 1 then
            begin
              LCaption := LCaption + IntToStr(LLvl + 1);
            end;
          end;

          var LHdrTextLeft := LHX + LTextPad;

          { 헤더 첫 칸의 전체선택 체크박스 — 일부만 체크면 중간 상태로 그린다. }
          if FShowCheckBoxes and (I = 0) then
          begin
            var LHdrState := cgsUnchecked;
            if AllChecked then
            begin
              LHdrState := cgsChecked;
            end
            else
            if AnyChecked then
            begin
              LHdrState := cgsIndeterminate;
            end;

            TGlyphs.DrawCheckBox(D2D, HeaderCheckRect, LHdrState, False, Enabled, CurrentPPI);
            LHdrTextLeft := LHX + LTextPad + CheckBoxWidth;
          end;

          D2D.DrawTextRect(
            Rect(LHdrTextLeft, 0, LHX + LColW - LTextPad, LHeaderH),
            LCaption, FColumns[I].Alignment, LHeaderFg);
        end;

        LHX := LHX + LColW;

        if LHX >= ClientWidth then
        begin
          Break;
        end;
      end;

      PopPartStyleFont(D2D, Font.Name, Font.Size);

      { 헤더 하단 경계선 }
      D2D.FillRect(Rect(0, LHeaderH - 1, ClientWidth, LHeaderH), LHeaderLine);

      { ---- 행 렌더 (보이는 행만) ----
        주의: 헤더 아래로 클립을 건다. 헤더를 <b>먼저</b> 그리고 행을 나중에 그리므로 클립이
        없으면 스크롤 중 첫 행(LRowY < LHeaderH)이 헤더 위를 덮어 그린다.
        축정렬 클립이라 텍스트 품질에는 영향이 없다 — PushLayer 와 달리 알파 중간 표면을
        만들지 않으므로 ClearType 이 깨지지 않는다. }
      D2D.PushClip(Rect(0, LHeaderH, ClientWidth, ClientHeight));

      var LFirst := Integer(0);
      var LLast  := Integer(0);
      VisibleRange(LFirst, LLast);

      // 테마 조회는 이름 문자열로 찾는다 — 행마다 풀지 않고 루프 밖에서 한 번만.
      var LAccent := Theme('accent');
      var LRowNumColor := Theme('text.secondary');

      for var RI := LFirst to LLast do
      begin
        var LRowY := LHeaderH + (RI * LRowH) - ScrollTop;

        { 주의: 그룹을 켜면 <b>행 ≠ 항목</b>이다 — 머리글 행은 항목이 없으므로 여기서 갈라진다.
          아래 본문은 전부 LItem(항목 인덱스)으로 읽는다. }
        var LItem := RowItemIndex(RI);
        if LItem < 0 then
        begin
          { 그룹 머리글 — 행 전체 폭에 굵은 배경 한 줄과 그룹 이름. }
          D2D.FillRect(Rect(0, LRowY, ClientWidth, LRowY + LRowH), LHeaderBg);

          var LGroupPad := MulDiv(TEXT_PAD_LOGICAL, CurrentPPI, 96);
          D2D.DrawTextRect(Rect(LGroupPad - ScrollLeft, LRowY, ClientWidth - LGroupPad,
            LRowY + LRowH), FRows[RI].GroupText, taLeftJustify, LHeaderFg, 1.0, 0, True);

          D2D.FillRect(Rect(0, LRowY + LRowH - 1, ClientWidth, LRowY + LRowH), LHeaderLine);

          Continue;
        end;

        { 교차 행 배경(A7 공통 규격) — 선택/호버보다 <b>먼저</b> 깔아야 강조가 위에 얹힌다.
          AlternateRows.Enabled 가 False(기본)면 ColorFor 가 clNone 을 그대로 돌려주므로
          아무 것도 그리지 않는다 = 종전과 동일. }
        var LAltBg := AlternateRows.ColorFor(RI, clNone, LAltDefault);
        if LAltBg <> clNone then
        begin
          D2D.FillRect(Rect(0, LRowY, ClientWidth, LRowY + LRowH), LAltBg);
        end;

        { 행 선택/호버 배경 }
        if FItems[LItem].Selected then
        begin
          D2D.FillRect(Rect(0, LRowY, ClientWidth, LRowY + LRowH), LSelBg, 0.5 * LSelFade);
        end
        else
        begin
          { hover 배경은 진행률만큼 차오르고 빠진다 — 마우스가 빠져나간 행도 그려야 하므로
            "지금 hover 인가"가 아니라 세기로 판정한다. }
          var LHoverT := PartHoverAlpha(LItem);
          if LHoverT > 0.001 then
          begin
            D2D.FillRect(Rect(0, LRowY, ClientWidth, LRowY + LRowH), LHoverBg, 0.15 * LHoverT);
          end;
        end;

        { 행 하단 구분선 }
        D2D.FillRect(Rect(0, LRowY + LRowH - 1, ClientWidth, LRowY + LRowH),
          LLineColor, 0.2);

        { 키보드 커서 — 화살표가 옮기는 행(FSelectedIndex)을 점선으로 두른다.
          주의: Focused 일 때만 — 포커스가 없는데 점선이 남으면 되레 헷갈린다. }
        if Focused and (LItem = FSelectedIndex) then
        begin
          D2D.DrawFocusRect(Rect(1, LRowY + 1, ClientWidth - 1, LRowY + LRowH - 1),
            LItemFg, 0.55);
        end;

        { 끌기 삽입 표시선 — 놓을 자리를 알려 준다. }
        if FIsDragging and (LItem = FDropIndex) then
        begin
          D2D.FillRect(Rect(0, LRowY, ClientWidth, LRowY + MulDiv(2, CurrentPPI, 96)),
            LAccent);
        end
        else
        if FIsDragging and (FDropIndex = FItems.Count) and (LItem = FItems.Count - 1) then
        begin
          // 맨 끝 — 마지막 항목 아래에.
          D2D.FillRect(Rect(0, LRowY + LRowH - MulDiv(2, CurrentPPI, 96), ClientWidth, LRowY + LRowH), LAccent);
        end;

        { 텍스트 색: 선택 행은 대비색 }
        var LTextColor: TColor;

        if FItems[LItem].Selected then
        begin
          LTextColor := LSelFg;
        end
        else
        begin
          LTextColor := LItemFg;
        end;

        { 주의: 행 번호 — <b>스크롤과 무관하게</b> 왼쪽에 고정한다. 가로로 밀어도
          번호는 그대로 보여야 어느 줄을 보고 있는지 잃지 않는다.
          주의: <b>흐리게</b> 그린다 — 번호는 <b>내용이 아니라 표시</b>라, 진하면 칸의
            글자와 똑같은 무게로 읽힌다. }
        var LGutter := RowNumberGutter;
        if LGutter > 0 then
        begin
          D2D.DrawTextRect(Rect(0, LRowY, LGutter - MulDiv(4, CurrentPPI, 96), LRowY + LRowH),
            IntToStr(LItem + 1), taRightJustify, LRowNumColor, 0.75);
        end;

        { 각 컬럼 셀 렌더 }
        var LCX := LGutter - ScrollLeft;

        for var CI := 0 to FColumns.Count - 1 do
        begin
          var LColW := MulDiv(FColumns[CI].Width, CurrentPPI, 96);

          if LCX + LColW > 0 then
          begin
            var LCellText: string;
            var LTextLeft := LCX + LTextPad;

            if CI = 0 then
            begin
              { 체크박스(옵션) — 아이콘·텍스트보다 앞에 오고, 그만큼 뒤를 밀어낸다.
                주의: 히트 판정(CheckBoxRect)과 <b>같은 CheckBoxWidth</b> 를 써야
                  보이는 위치와 눌리는 위치가 맞는다. }
              if FShowCheckBoxes then
              begin
                { 주의: 행(RI)이 아니라 항목(LItem)으로 — 묶음을 켜면 머리글 행이 끼어 둘이 어긋난다. }
                var LChkRect := CheckBoxRect(LItem);
                var LChkState := cgsUnchecked;
                if FItems[LItem].Checked then
                begin
                  LChkState := cgsChecked;
                end;

                TGlyphs.DrawCheckBox(D2D, LChkRect, LChkState, False, Enabled, CurrentPPI);
                LTextLeft := LCX + LTextPad + CheckBoxWidth;
              end;

              { 첫 번째 컬럼: 아이콘 + 캡션 }
              var LIconX := LCX + LTextPad + CheckBoxWidth;
              var LIconY := LRowY + (LRowH - LIconSize) div 2;
              if DrawItemIcon(LItem, LIconX, LIconY, LIconSize, LTextColor) > 0 then
              begin
                LTextLeft := LIconX + LIconSize + LIconGap;
              end;

              LCellText := FItems[LItem].Caption;
            end
            else
            begin
              { 2번째 이후 컬럼: SubItems[CI-1] }
              var LSubIdx := CI - 1;

              if LSubIdx < FItems[LItem].SubItems.Count then
              begin
                LCellText := FItems[LItem].SubItems[LSubIdx];
              end
              else
              begin
                LCellText := '';
              end;
            end;

            var LCellRect := Rect(LTextLeft, LRowY, LCX + LColW - LTextPad, LRowY + LRowH);

            { 셀 오너드로 — 앱이 직접 그리겠다고 하면 글자 출력을 건너뛴다. 배경·선택
              강조·아이콘은 이미 그려져 있으므로 앱은 <b>글자만</b> 얹으면 된다
              (검색어 강조 등). 컬럼 정렬·색은 그대로 넘겨 준다. }
            var LCellHandled := False;
            if Assigned(FOnDrawCell) then
            begin
              FOnDrawCell(Self, D2D, RI, CI, LCellRect, LCellText,
                FColumns[CI].Alignment, LTextColor, LCellHandled);
            end;

            if not LCellHandled then
            begin
              D2D.DrawTextRect(LCellRect, LCellText, FColumns[CI].Alignment, LTextColor);
            end;
          end;

          LCX := LCX + LColW;

          if LCX >= ClientWidth then
          begin
            Break;
          end;
        end;
      end;

      { 격자선 — 행·열 경계. 셀 내용 위에 얹되 헤더 클립 안에서 그려 헤더를 침범하지 않는다
        (TListView.GridLines 대응). }
      if FGridLines then
      begin
        var LGridColor := LHeaderLine;

        var LGX := -ScrollLeft;
        for var I := 0 to FColumns.Count - 1 do
        begin
          LGX := LGX + MulDiv(FColumns[I].Width, CurrentPPI, 96);
          if LGX > ClientWidth then
          begin
            Break;
          end;

          D2D.FillRect(Rect(LGX - 1, LHeaderH, LGX, ClientHeight), LGridColor, 0.5);
        end;

        for var RI := LFirst to LLast do
        begin
          var LGY := LHeaderH + ((RI + 1) * LRowH) - ScrollTop;
          D2D.FillRect(Rect(0, LGY - 1, ClientWidth, LGY), LGridColor, 0.5);
        end;
      end;

      D2D.PopClip;
    end;
    lvsLargeIcon:
    begin
      var LCellW        := GetCellWidth;
      var LCellH        := GetCellHeight;
      var LColCount     := GetCellColCount;
      var LLargeIcon    := GetLargeIconSize;
      var LCellPad      := MulDiv(CELL_PAD_LOGICAL, CurrentPPI, 96);

      var LFirst := Integer(0);
      var LLast  := Integer(0);
      VisibleRange(LFirst, LLast);

      for var I := LFirst to LLast do
      begin
        var LCol   := I mod LColCount;
        var LRow   := I div LColCount;
        var LCellX := LCol * LCellW - ScrollLeft;
        var LCellY := LRow * LCellH - ScrollTop;

        { 선택/호버 배경 }
        if FItems[I].Selected then
        begin
          D2D.FillRect(Rect(LCellX, LCellY, LCellX + LCellW, LCellY + LCellH),
            LSelBg, 0.5 * LSelFade);
        end
        else
        begin
          { hover 배경은 진행률만큼 차오르고 빠진다. }
          var LHoverT := PartHoverAlpha(I);
          if LHoverT > 0.001 then
          begin
            D2D.FillRect(Rect(LCellX, LCellY, LCellX + LCellW, LCellY + LCellH),
              LHoverBg, 0.15 * LHoverT);
          end;
        end;

        { 키보드 커서 — 화살표가 옮기는 항목(FSelectedIndex)을 점선으로 두른다.
          주의: Focused 일 때만 — 포커스가 없는데 점선이 남으면 되레 헷갈린다. }
        if Focused and (I = FSelectedIndex) then
        begin
          D2D.DrawFocusRect(Rect(LCellX + 1, LCellY + 1,
            LCellX + LCellW - 1, LCellY + LCellH - 1), LItemFg, 0.55);
        end;

        { 아이콘 (셀 가로 중앙, 위쪽 패딩 아래) }
        var LIconX := LCellX + (LCellW - LLargeIcon) div 2;
        var LIconY := LCellY + LCellPad;
        DrawItemIcon(I, LIconX, LIconY, LLargeIcon, LIconTint);

        { 캡션 (아이콘 아래, 가로 중앙) }
        var LTextColor: TColor;

        if FItems[I].Selected then
        begin
          LTextColor := LSelFg;
        end
        else
        begin
          LTextColor := LItemFg;
        end;

        var LCaptionTop := LIconY + LLargeIcon + LCellPad;
        D2D.DrawTextRect(
          Rect(LCellX + LCellPad, LCaptionTop,
               LCellX + LCellW - LCellPad, LCellY + LCellH - LCellPad),
          FItems[I].Caption, taCenter, LTextColor, 1.0, 0);
      end;
    end;
    lvsSmallIcon:
    begin
      var LCellW     := GetCellWidth;
      var LCellH     := GetCellHeight;
      var LColCount  := GetCellColCount;
      var LIconSize  := MulDiv(ICON_SIZE_LOGICAL, CurrentPPI, 96);
      var LIconGap   := MulDiv(ICON_GAP_LOGICAL, CurrentPPI, 96);
      var LTextPad   := MulDiv(TEXT_PAD_LOGICAL, CurrentPPI, 96);

      var LFirst := Integer(0);
      var LLast  := Integer(0);
      VisibleRange(LFirst, LLast);

      for var I := LFirst to LLast do
      begin
        { 가로 우선 흐름: col = I mod colCount, row = I div colCount }
        var LCol   := I mod LColCount;
        var LRow   := I div LColCount;
        var LCellX := LCol * LCellW - ScrollLeft;
        var LCellY := LRow * LCellH - ScrollTop;

        { 선택/호버 배경 }
        if FItems[I].Selected then
        begin
          D2D.FillRect(Rect(LCellX, LCellY, LCellX + LCellW, LCellY + LCellH),
            LSelBg, 0.5 * LSelFade);
        end
        else
        begin
          { hover 배경은 진행률만큼 차오르고 빠진다. }
          var LHoverT := PartHoverAlpha(I);
          if LHoverT > 0.001 then
          begin
            D2D.FillRect(Rect(LCellX, LCellY, LCellX + LCellW, LCellY + LCellH),
              LHoverBg, 0.15 * LHoverT);
          end;
        end;

        { 키보드 커서 — 화살표가 옮기는 항목(FSelectedIndex)을 점선으로 두른다.
          주의: Focused 일 때만 — 포커스가 없는데 점선이 남으면 되레 헷갈린다. }
        if Focused and (I = FSelectedIndex) then
        begin
          D2D.DrawFocusRect(Rect(LCellX + 1, LCellY + 1,
            LCellX + LCellW - 1, LCellY + LCellH - 1), LItemFg, 0.55);
        end;

        { 아이콘 (좌측, 세로 중앙) }
        var LIconY     := LCellY + (LCellH - LIconSize) div 2;
        var LTextLeft  := LCellX + LTextPad;

        if DrawItemIcon(I, LCellX + LTextPad, LIconY, LIconSize, LIconTint) > 0 then
        begin
          LTextLeft := LCellX + LTextPad + LIconSize + LIconGap;
        end;

        { 캡션 }
        var LTextColor: TColor;

        if FItems[I].Selected then
        begin
          LTextColor := LSelFg;
        end
        else
        begin
          LTextColor := LItemFg;
        end;

        D2D.DrawTextRect(
          Rect(LTextLeft, LCellY, LCellX + LCellW - LTextPad, LCellY + LCellH),
          FItems[I].Caption, taLeftJustify, LTextColor, 1.0, 0);
      end;
    end;
    lvsList:
    begin
      var LCellW      := GetCellWidth;
      var LCellH      := GetCellHeight;
      var LRowsPerCol := GetCellRowsPerCol;
      var LIconSize   := MulDiv(ICON_SIZE_LOGICAL, CurrentPPI, 96);
      var LIconGap    := MulDiv(ICON_GAP_LOGICAL, CurrentPPI, 96);
      var LTextPad    := MulDiv(TEXT_PAD_LOGICAL, CurrentPPI, 96);

      var LFirst := Integer(0);
      var LLast  := Integer(0);
      VisibleRange(LFirst, LLast);

      for var I := LFirst to LLast do
      begin
        { 세로 우선 다열: col = I div rowsPerCol, row = I mod rowsPerCol }
        var LCol   := I div LRowsPerCol;
        var LRow   := I mod LRowsPerCol;
        var LCellX := LCol * LCellW - ScrollLeft;
        var LCellY := LRow * LCellH - ScrollTop;

        { 선택/호버 배경 }
        if FItems[I].Selected then
        begin
          D2D.FillRect(Rect(LCellX, LCellY, LCellX + LCellW, LCellY + LCellH),
            LSelBg, 0.5 * LSelFade);
        end
        else
        begin
          { hover 배경은 진행률만큼 차오르고 빠진다. }
          var LHoverT := PartHoverAlpha(I);
          if LHoverT > 0.001 then
          begin
            D2D.FillRect(Rect(LCellX, LCellY, LCellX + LCellW, LCellY + LCellH),
              LHoverBg, 0.15 * LHoverT);
          end;
        end;

        { 키보드 커서 — 화살표가 옮기는 항목(FSelectedIndex)을 점선으로 두른다.
          주의: Focused 일 때만 — 포커스가 없는데 점선이 남으면 되레 헷갈린다. }
        if Focused and (I = FSelectedIndex) then
        begin
          D2D.DrawFocusRect(Rect(LCellX + 1, LCellY + 1,
            LCellX + LCellW - 1, LCellY + LCellH - 1), LItemFg, 0.55);
        end;

        { 아이콘 (좌측, 세로 중앙) }
        var LIconY    := LCellY + (LCellH - LIconSize) div 2;
        var LTextLeft := LCellX + LTextPad;

        if DrawItemIcon(I, LCellX + LTextPad, LIconY, LIconSize, LIconTint) > 0 then
        begin
          LTextLeft := LCellX + LTextPad + LIconSize + LIconGap;
        end;

        { 캡션 }
        var LTextColor: TColor;

        if FItems[I].Selected then
        begin
          LTextColor := LSelFg;
        end
        else
        begin
          LTextColor := LItemFg;
        end;

        D2D.DrawTextRect(
          Rect(LTextLeft, LCellY, LCellX + LCellW - LTextPad, LCellY + LCellH),
          FItems[I].Caption, taLeftJustify, LTextColor, 1.0, 0);
      end;
    end;
  end;

  { 사각형 고르기 — 반투명 채움과 테두리 }
  if FBandActive then
  begin
    var LBand := BandRect;
    D2D.FillRect(LBand, LSelBg, 0.2);
    D2D.FillRect(Rect(LBand.Left, LBand.Top, LBand.Right, LBand.Top + 1), LSelBg, 0.8);
    D2D.FillRect(Rect(LBand.Left, LBand.Bottom - 1, LBand.Right, LBand.Bottom), LSelBg, 0.8);
    D2D.FillRect(Rect(LBand.Left, LBand.Top, LBand.Left + 1, LBand.Bottom), LSelBg, 0.8);
    D2D.FillRect(Rect(LBand.Right - 1, LBand.Top, LBand.Right, LBand.Bottom), LSelBg, 0.8);
  end;

  PaintScrollBars(D2D);

  { 주의: 베이스는 테두리를 저절로 그리지 않는다(TScrollControl 주석) — 이 호출이 없으면 <c>Border.Visible</c> 을
    켜도 아무것도 보이지 않는다. 꺼져 있으면 아무 일도 하지 않는다. }
  DrawBorder;
end;

function TCustomListView.ItemCaptionRect(AIndex: Integer): TRect;
begin
  Result := ItemClientRect(AIndex);
  var LPad := MulDiv(TEXT_PAD_LOGICAL, CurrentPPI, 96);
  case FViewStyle of
    lvsReport:
    begin
      if FColumns.Count = 0 then
        Exit(TRect.Empty);

      var LLeft := RowNumberGutter - ScrollLeft;
      Result.Right := Min(ClientWidth, LLeft + MulDiv(FColumns[0].Width, CurrentPPI, 96));
      Result.Left := Max(0, LLeft + LPad + CheckBoxWidth + ItemIconWidth(AIndex));
    end;
    lvsLargeIcon:
      Result.Top := Result.Top + GetLargeIconSize + MulDiv(CELL_PAD_LOGICAL, CurrentPPI, 96) * 2;
  else
    Result.Left := Result.Left + LPad + ItemIconWidth(AIndex);
  end;
end;

procedure TCustomListView.BeginItemEdit(AIndex: Integer);
begin
  { 고치던 것이 있으면 먼저 넣는다 — 그 이벤트가 목록을 바꿀 수 있으므로 번호는 그 뒤에 본다 }
  EndItemEdit(True);
  if not FAllowItemEdit or (AIndex < 0) or (AIndex >= FItems.Count) then
    Exit;
  { 첫 그리기가 부르는 Resize 가 방금 연 편집을 끝내지 않게 }
  if Assigned(Parent) then
    EnsureWindowCreated;

  var LItem := FItems[AIndex];
  var LAllowed := True;
  if Assigned(FOnEditing) then
    FOnEditing(Self, LItem, LAllowed);
  if not LAllowed or (AIndex >= FItems.Count) or (FItems[AIndex] <> LItem) then
    Exit;

  EnsureVisible(AIndex);
  var LPlace := ItemCaptionRect(AIndex);
  if LPlace.IsEmpty then
    Exit;

  if FItemEditor = nil then
  begin
    FItemEditor := TEdit.Create(Self);
    FItemEditor.Visible := False;
    FItemEditor.Parent := Self;
    FItemEditor.Standalone := False;
    FItemEditor.ShowClearButton := False;
    { 폼의 기본 단추·취소 단추가 먼저 가져가지 않게 }
    FItemEditor.SpecialKeys := [eskReturn, eskEscape];
    FItemEditor.OnExit := ItemEditorExit;
    FItemEditor.OnKeyDown := ItemEditorKeyDown;
  end;

  FItemEditor.Text := LItem.Caption;
  FItemEditor.BoundsRect := LPlace;
  FItemEditor.Visible := True;
  FEditItem := LItem;
  if FItemEditor.CanFocus then
    FItemEditor.SetFocus;
  FItemEditor.SelectAll;
end;

procedure TCustomListView.EndItemEdit(AAccept: Boolean);
begin
  FinishItemEdit(AAccept, Assigned(FItemEditor) and FItemEditor.Focused);
end;

procedure TCustomListView.FinishItemEdit(AAccept, ARefocus: Boolean);
begin
  if FEditItem = nil then
    Exit;

  { 먼저 뗀다 — 편집기를 감추면 OnExit 가 여기로 다시 온다. 버릴 때는 항목이 이미 없을 수 있어 건드리지 않는다 }
  var LItem := FEditItem;
  FEditItem := nil;
  var LText := FItemEditor.Text;
  FItemEditor.Visible := False;

  if AAccept and (LText <> LItem.Caption) then
  begin
    if Assigned(FOnEdited) then
      FOnEdited(Self, LItem, LText);
    LItem.Caption := LText;
  end;

  { 다른 컨트롤로 옮겨 가는 중이면 포커스를 도로 뺏지 않는다 }
  if ARefocus and CanFocus then
    SetFocus;
end;

function TCustomListView.IsEditing: Boolean;
begin
  Result := Assigned(FEditItem);
end;

function TCustomListView.FinishEdit: Boolean;
begin
  EndItemEdit(True);
  Result := inherited FinishEdit;
end;

procedure TCustomListView.ItemEditorExit(Sender: TObject);
begin
  FinishItemEdit(True, False);
end;

procedure TCustomListView.ItemEditorKeyDown(Sender: TObject; var AKey: Word; AShift: TShiftState);
begin
  if (AKey <> VK_RETURN) and (AKey <> VK_ESCAPE) then
    Exit;

  var LAccept := AKey = VK_RETURN;
  AKey := 0;
  EndItemEdit(LAccept);
end;

procedure TCustomListView.Scrolled;
begin
  inherited;
  EndItemEdit(True);
end;

procedure TCustomListView.Resize;
begin
  inherited;
  EndItemEdit(True);
  UpdateLayout;
end;

function TCustomListView.ScrollViewportRect: TRect;
begin
  if FViewStyle = lvsReport then
  begin
    Result := Rect(0, GetHeaderHeight, ClientWidth, ClientHeight);
  end
  else
  begin
    Result := Rect(0, 0, ClientWidth, ClientHeight);
  end;
end;

procedure TCustomListView.SetItems(AValue: TListItems);
begin
  FItems.Assign(AValue);
  UpdateLayout;
end;

procedure TCustomListView.SetColumns(AValue: TListColumns);
begin
  if AValue = FColumns then
  begin
    Exit;
  end;

  FColumns.Assign(AValue);
  UpdateLayout;
end;

function TCustomListView.DeleteSelected: Integer;
begin
  Result := 0;

  BeginUpdate;
  try
    { 주의: 뒤에서부터 — 앞에서 지우면 남은 것의 인덱스가 밀린다. }
    for var I := FItems.Count - 1 downto 0 do
    begin
      if GetItem(I).Selected then
      begin
        FItems.Delete(I);
        Inc(Result);
      end;
    end;
  finally
    EndUpdate;
  end;

  if Result > 0 then
  begin
    SetSelectedIndex(-1);
  end;
end;

function TCustomListView.DeleteAndSelectNext: Integer;
begin
  { the item that will be chosen: the first one left below the first that goes, else the last one left above it }
  var Neighbour: TListItem := nil;
  var Passed := False;
  for var LItem in FItems do
  begin
    if LItem.Selected then
      Passed := True
    else
    begin
      Neighbour := LItem;
      if Passed then
        Break;
    end;
  end;

  Result := DeleteSelected;
  if (Result > 0) and (Neighbour <> nil) then
    SetSelectedIndex(Neighbour.Index);
end;

procedure TCustomListView.ClearSelection;
begin
  for var LItem in FItems do
  begin
    LItem.Selected := False;
  end;

  Invalidate;
end;

procedure TCustomListView.ExtendSelectionTo(AIndex: Integer);
begin
  if (AIndex < 0) or (AIndex >= FItems.Count) then
  begin
    Exit;
  end;

  var LFrom := FAnchorIndex;
  if (LFrom < 0) or (LFrom >= FItems.Count) then
  begin
    LFrom := AIndex;
  end;

  var LLo := LFrom;
  var LHi := AIndex;
  if LLo > LHi then
  begin
    var LTmp := LLo;
    LLo := LHi;
    LHi := LTmp;
  end;

  for var I := 0 to FItems.Count - 1 do
  begin
    FItems[I].Selected := (I >= LLo) and (I <= LHi);
  end;

  { 포커스만 옮긴다 — 앵커는 범위의 기준이므로 그대로 둔다. }
  FSelectedIndex := AIndex;
  EnsureVisible(FSelectedIndex);

  if Assigned(FOnSelect) then
  begin
    FOnSelect(Self);
  end;

  Invalidate;
end;

{ 한 항목의 ACol 번째 컬럼 텍스트. 컬럼 0 은 Caption, 그 외는 SubItems[ACol-1] —
  렌더(PaintItem)와 정렬이 쓰는 규칙과 같다. }
function ListViewCellText(AItem: TListItem; ACol: Integer): string;
begin
  if ACol <= 0 then
  begin
    Exit(AItem.Caption);
  end;

  if ACol - 1 < AItem.SubItems.Count then
  begin
    Result := AItem.SubItems[ACol - 1];
  end
  else
  begin
    Result := '';
  end;
end;

{ CSV 한 칸 — 구분자·따옴표·줄바꿈이 있으면 감싼다(RFC 4180). }
function ListViewCsvCell(const AText: string; ADelimiter: Char): string;
begin
  Result := AText;
  if (Pos(ADelimiter, Result) > 0) or (Pos('"', Result) > 0) or
    (Pos(#13, Result) > 0) or (Pos(#10, Result) > 0) then
  begin
    Result := '"' + StringReplace(Result, '"', '""', [rfReplaceAll]) + '"';
  end;
end;

{ HTML 본문에 넣을 수 있게 특수문자를 바꾼다. }
function ListViewHtmlText(const AText: string): string;
begin
  Result := StringReplace(AText, '&', '&amp;', [rfReplaceAll]);
  Result := StringReplace(Result, '<', '&lt;', [rfReplaceAll]);
  Result := StringReplace(Result, '>', '&gt;', [rfReplaceAll]);
  Result := StringReplace(Result, '"', '&quot;', [rfReplaceAll]);
end;

function TCustomListView.PreparePrint(const APage: TPrintPageInfo): Integer;
const
  { 인쇄 줄 높이·글자 크기(논리 단위). 화면 DPI 와 무관하게 종이 기준으로 잡는다. }
  PRINT_ROW_H = 18;
  PRINT_FONT_PT = 9;
begin
  FPrintRowsPerPage := 0;

  var LBodyH := APage.ContentRect.Height - PRINT_ROW_H;   { 머리글 한 줄을 뺀다 }
  if LBodyH <= 0 then
  begin
    Exit(0);
  end;

  FPrintRowsPerPage := Trunc(LBodyH / PRINT_ROW_H);
  if FPrintRowsPerPage <= 0 then
  begin
    Exit(0);
  end;

  if RowCount = 0 then
  begin
    Exit(0);
  end;

  Result := (RowCount + FPrintRowsPerPage - 1) div FPrintRowsPerPage;
end;

procedure TCustomListView.PrintPage(ACanvas: TCanvasBase; const APage: TPrintPageInfo);
const
  PRINT_ROW_H = 18;
  PRINT_FONT_PT = 9;
  PRINT_PAD = 4;
begin
  if (FPrintRowsPerPage <= 0) or (FColumns.Count = 0) then
  begin
    Exit;
  end;

  ACanvas.SetFont(Font.Name, PRINT_FONT_PT);

  { 컬럼 폭은 화면 폭을 지면 폭에 <b>비례 배분</b>한다 — 화면 픽셀을 그대로 쓰면
    종이 폭을 넘거나 한쪽에 몰린다. }
  var LTotalW := 0;
  for var C := 0 to FColumns.Count - 1 do
  begin
    Inc(LTotalW, FColumns[C].Width);
  end;

  if LTotalW <= 0 then
  begin
    Exit;
  end;

  var LScale := APage.ContentRect.Width / LTotalW;
  var LY := APage.ContentRect.Top;

  { 머리글 — <b>페이지마다</b> 반복한다(두 번째 장부터 무슨 컬럼인지 알 수 없으면 표가 아니다). }
  var LX := APage.ContentRect.Left;
  for var C := 0 to FColumns.Count - 1 do
  begin
    var LW := FColumns[C].Width * LScale;
    ACanvas.DrawText(FColumns[C].Caption, LX + PRINT_PAD, LY, TColorArgb.FromColor(clBlack));
    LX := LX + LW;
  end;

  LY := LY + PRINT_ROW_H;
  ACanvas.DrawLine(APage.ContentRect.Left, LY - 2, APage.ContentRect.Right, LY - 2,
    TColorArgb.FromColor(clBlack), 0.7);

  { 본문 — 이 페이지가 맡은 구간만. }
  var LFirst := (APage.PageIndex - 1) * FPrintRowsPerPage;
  var LLast := LFirst + FPrintRowsPerPage - 1;
  if LLast >= RowCount then
  begin
    LLast := RowCount - 1;
  end;

  for var R := LFirst to LLast do
  begin
    var LItemIdx := RowItemIndex(R);

    if LItemIdx < 0 then
    begin
      { 그룹 머리글 행 — 이름만 한 줄로. }
      if (R >= 0) and (R <= High(FRows)) then
      begin
        ACanvas.DrawText(FRows[R].GroupText, APage.ContentRect.Left + PRINT_PAD, LY,
          TColorArgb.FromColor(clBlack));
      end;

      LY := LY + PRINT_ROW_H;

      Continue;
    end;

    LX := APage.ContentRect.Left;
    for var C := 0 to FColumns.Count - 1 do
    begin
      var LW := FColumns[C].Width * LScale;
      ACanvas.DrawText(ListViewCellText(FItems[LItemIdx], C), LX + PRINT_PAD, LY,
        TColorArgb.FromColor(clBlack));
      LX := LX + LW;
    end;

    LY := LY + PRINT_ROW_H;
  end;
end;

function TCustomListView.RowCount: Integer;
begin
  if Length(FRows) > 0 then
  begin
    Result := Length(FRows);
  end
  else
  begin
    Result := FItems.Count;
  end;
end;

function TCustomListView.RowItemIndex(ARow: Integer): Integer;
begin
  if Length(FRows) = 0 then
  begin
    { 묶지 않은 상태 — 행이 곧 항목이다. }
    if (ARow >= 0) and (ARow < FItems.Count) then
    begin
      Result := ARow;
    end
    else
    begin
      Result := -1;
    end;

    Exit;
  end;

  if (ARow < 0) or (ARow > High(FRows)) then
  begin
    Exit(-1);
  end;

  Result := FRows[ARow].ItemIndex;
end;

function TCustomListView.PreferredHeightFor(ARowCount: Integer): Integer;
begin
  { 주의: 테두리 몫까지 더한다 — 안 더하면 마지막 줄의 아래 선이 잘린다. }
  Result := GetHeaderHeight + Max(0, ARowCount) * GetRowHeight +
    (Height - ClientHeight) + 2;
end;

function TCustomListView.ItemRow(AItemIndex: Integer): Integer;
begin
  if Length(FRows) = 0 then
  begin
    if (AItemIndex >= 0) and (AItemIndex < FItems.Count) then
    begin
      Result := AItemIndex;
    end
    else
    begin
      Result := -1;
    end;

    Exit;
  end;

  for var I := 0 to High(FRows) do
  begin
    if FRows[I].ItemIndex = AItemIndex then
    begin
      Exit(I);
    end;
  end;

  Result := -1;
end;

procedure TCustomListView.RebuildRows;
begin
  FRows := nil;

  { 묶지 않거나 컬럼이 범위를 벗어나면 표시 행 목록을 두지 않는다 — 그러면 행=항목이다. }
  if (FGroupColumn < 0) or (FGroupColumn >= FColumns.Count) or (FViewStyle <> lvsReport) then
  begin
    Exit;
  end;

  var LRows: TArray<TListViewRow> := nil;
  var LPrev := '';
  var LFirst := True;

  for var I := 0 to FItems.Count - 1 do
  begin
    var LKey := ListViewCellText(FItems[I], FGroupColumn);

    { 주의: <b>연달아 같은 것</b>만 한 묶음이다 — 흩어져 있으면 같은 이름의 머리글이 여러 번
      나온다. 먼저 그 컬럼으로 정렬하라는 뜻이고, 탐색기도 같은 동작이다. }
    if LFirst or (LKey <> LPrev) then
    begin
      SetLength(LRows, Length(LRows) + 1);
      LRows[High(LRows)].IsHeader := True;
      LRows[High(LRows)].ItemIndex := -1;
      LRows[High(LRows)].GroupText := LKey;

      LPrev := LKey;
      LFirst := False;
    end;

    SetLength(LRows, Length(LRows) + 1);
    LRows[High(LRows)].IsHeader := False;
    LRows[High(LRows)].ItemIndex := I;
    LRows[High(LRows)].GroupText := '';
  end;

  FRows := LRows;
end;

procedure TCustomListView.SetGroupColumn(AValue: Integer);
begin
  if AValue < -1 then
  begin
    AValue := -1;
  end;

  if FGroupColumn = AValue then
  begin
    Exit;
  end;

  FGroupColumn := AValue;
  { UpdateLayout 이 RebuildRows 를 부른다 — 여기서 또 부르면 같은 일을 두 번 한다. }
  UpdateLayout;
  Invalidate;
end;

function TCustomListView.SaveLayout: string;
begin
  var LRoot := TJsonObject.Create;
  try
    LRoot.I['version'] := 1;

    var LCols := LRoot.A['columns'];
    for var C := 0 to FColumns.Count - 1 do
    begin
      var LObj := LCols.AddObject;
      LObj.S['caption'] := FColumns[C].Caption;
      LObj.I['width'] := FColumns[C].Width;
    end;

    Result := LRoot.ToJSON;
  finally
    LRoot.Free;
  end;
end;

procedure TCustomListView.LoadLayout(const AJson: string);
begin
  if Trim(AJson) = '' then
  begin
    Exit;
  end;

  { 주의: TryParseObj 는 깨진 JSON 에 예외 대신 nil 을 준다 — 저장해 둔 레이아웃이
    망가져 있어도 화면은 기본값으로 떠야 한다. }
  var LRoot := TJsonHelper.TryParseObj(AJson);
  if LRoot = nil then
  begin
    Exit;
  end;

  try
    var LCols := LRoot.PathArr('columns');
    if LCols = nil then
    begin
      Exit;
    end;

    BeginUpdate;
    try
      for var I := 0 to LCols.Count - 1 do
      begin
        var LObj := LCols.O[I];

        var LCaption := LObj.Str('caption');
        if LCaption = '' then
        begin
          Continue;
        end;

        { 캡션으로 짝을 찾는다 — 인덱스로 맞추면 컬럼이 하나 늘어난 순간 전부 밀린다. }
        for var C := 0 to FColumns.Count - 1 do
        begin
          if SameText(FColumns[C].Caption, LCaption) then
          begin
            var LWidth := LObj.Int('width', FColumns[C].Width);
            if LWidth > 0 then
            begin
              FColumns[C].Width := LWidth;
            end;

            Break;
          end;
        end;
      end;
    finally
      EndUpdate;
    end;
  finally
    LRoot.Free;
  end;
end;

procedure TCustomListView.ExportToCSV(const AFileName: string; ADelimiter: Char);
var
  LSL: TStringList;
begin
  LSL := TStringList.Create;
  try
    { 머리글 }
    var LLine := '';
    for var C := 0 to FColumns.Count - 1 do
    begin
      if C > 0 then
      begin
        LLine := LLine + ADelimiter;
      end;

      LLine := LLine + ListViewCsvCell(FColumns[C].Caption, ADelimiter);
    end;

    LSL.Add(LLine);

    { 본문 — FItems 는 현재 정렬 순서 그대로다. }
    for var LItem in FItems do
    begin
      LLine := '';
      for var C := 0 to FColumns.Count - 1 do
      begin
        if C > 0 then
        begin
          LLine := LLine + ADelimiter;
        end;

        LLine := LLine + ListViewCsvCell(ListViewCellText(LItem, C), ADelimiter);
      end;

      LSL.Add(LLine);
    end;

    { 주의: BOM 을 붙인다 — 없으면 엑셀이 시스템 코드페이지로 읽어 한글이 깨진다. }
    LSL.SaveToFile(AFileName, TEncoding.UTF8);
  finally
    LSL.Free;
  end;
end;

procedure TCustomListView.ExportToHtml(const AFileName: string);
var
  LSB: TStringBuilder;
  LSL: TStringList;
begin
  LSB := TStringBuilder.Create;
  try
    LSB.AppendLine('<!DOCTYPE html>');
    LSB.AppendLine('<html><head><meta charset="utf-8"></head><body>');
    LSB.AppendLine('<table border="1" cellspacing="0" cellpadding="4">');

    LSB.AppendLine('<thead><tr>');
    for var C := 0 to FColumns.Count - 1 do
    begin
      LSB.AppendLine('<th>' + ListViewHtmlText(FColumns[C].Caption) + '</th>');
    end;

    LSB.AppendLine('</tr></thead><tbody>');

    for var LItem in FItems do
    begin
      LSB.AppendLine('<tr>');
      for var C := 0 to FColumns.Count - 1 do
      begin
        LSB.AppendLine('<td>' + ListViewHtmlText(ListViewCellText(LItem, C)) + '</td>');
      end;

      LSB.AppendLine('</tr>');
    end;

    LSB.AppendLine('</tbody></table></body></html>');

    LSL := TStringList.Create;
    try
      LSL.Text := LSB.ToString;
      LSL.SaveToFile(AFileName, TEncoding.UTF8);
    finally
      LSL.Free;
    end;
  finally
    LSB.Free;
  end;
end;

procedure TCustomListView.SelectAll;
begin
  if not FMultiSelect then
  begin
    Exit;
  end;

  for var LItem in FItems do
  begin
    LItem.Selected := True;
  end;

  Invalidate;
end;

function TCustomListView.SelectedCount: Integer;
begin
  Result := 0;

  for var LItem in FItems do
  begin
    if LItem.Selected then
    begin
      Inc(Result);
    end;
  end;
end;

function TCustomListView.SelectedIndices: TArray<Integer>;
begin
  // 한 번에 잡아 두고 채운다 — 하나씩 이어 붙이면 고른 수의 제곱만큼 복사한다.
  SetLength(Result, FItems.Count);
  var LCount := 0;

  for var I := 0 to FItems.Count - 1 do
  begin
    if FItems[I].Selected then
    begin
      Result[LCount] := I;
      Inc(LCount);
    end;
  end;

  SetLength(Result, LCount);
end;

function TCustomListView.GetSelected: TListItem;
begin
  var LIndex := GetItemIndex;
  Result := if LIndex >= 0 then GetItem(LIndex) else nil;
end;

function TCustomListView.GetItemIndex: Integer;
begin
  if not FMultiSelect then
    Exit(if FSelectedIndex < FItems.Count then FSelectedIndex else -1);

  for var I := 0 to FItems.Count - 1 do
    if FItems[I].Selected then
      Exit(I);

  Result := -1;
end;

procedure TCustomListView.SetSelected(AValue: TListItem);
begin
  if not Assigned(AValue) then
  begin
    SetSelectedIndex(-1);

    Exit;
  end;

  SetSelectedIndex(AValue.Index);
end;

procedure TCustomListView.SetSelectedIndex(AValue: Integer);
begin
  { 범위 밖 인덱스를 그대로 저장하면 이후 DblClick/EnsureVisible/페인트가 무효 인덱스로 FItems 를
    접근해 EListError/AV. [-1, Count-1] 로 클램프한다. }
  if AValue < -1 then
    AValue := -1;
  if AValue >= FItems.Count then
    AValue := FItems.Count - 1;

  { 주의: 인덱스가 같아도 선택 플래그는 다시 맞춘다 — Ctrl 클릭으로 여러 개를 골라 둔 뒤
    같은 항목을 평범하게 클릭하면 '그것만' 남아야 하는데, 인덱스만 보고 빠져나가면
    나머지 선택이 그대로 남는다. }
  var LSame := FSelectedIndex = AValue;

  for var I := 0 to FItems.Count - 1 do
  begin
    FItems[I].Selected := I = AValue;
  end;

  FAnchorIndex := AValue;

  if LSame then
  begin
    Invalidate;

    Exit;
  end;

  FSelectedIndex := AValue;
  EnsureVisible(FSelectedIndex);

  if Assigned(FOnSelect) then
  begin
    FOnSelect(Self);
  end;

  Invalidate;
end;

procedure TCustomListView.SetViewStyle(AValue: TListViewStyle);
begin
  if FViewStyle = AValue then
  begin
    Exit;
  end;

  FViewStyle := AValue;
  ScrollTop := 0;
  ScrollLeft := 0;
  UpdateLayout;
end;

function TCustomListView.GetSortColumn: Integer;
begin
  if Length(FSortLevels) = 0 then
  begin
    Exit(-1);
  end;

  Result := FSortLevels[0].Col;
end;

function TCustomListView.GetSortDirection: TListSortDirection;
begin
  if Length(FSortLevels) = 0 then
  begin
    Exit(lsdNone);
  end;

  Result := FSortLevels[0].Dir;
end;

function TCustomListView.SortLevels: TArray<TListSortLevel>;
begin
  Result := Copy(FSortLevels);
end;

procedure TCustomListView.SetSortLevels(const ALevels: TArray<TListSortLevel>);
begin
  FSortLevels := Copy(ALevels);
  SortItems;
  Invalidate;
end;

{ ACol 이 몇 번째 정렬 순위인지(0 = 1순위). 정렬 중이 아니면 -1. }
function TCustomListView.SortLevelOf(ACol: Integer): Integer;
begin
  for var I := 0 to High(FSortLevels) do
  begin
    if FSortLevels[I].Col = ACol then
    begin
      Exit(I);
    end;
  end;

  Result := -1;
end;

{ 한 단계의 비교 — 컬럼 0 은 Caption, 그 외는 SubItems[col-1]. }
function ListCompareLevel(const A, B: TListItem; const ALevel: TListSortLevel): Integer;
var
  LTextA: string;
  LTextB: string;
begin
  if ALevel.Col = 0 then
  begin
    LTextA := A.Caption;
    LTextB := B.Caption;
  end
  else
  begin
    var LSubIdx := ALevel.Col - 1;

    if LSubIdx < A.SubItems.Count then
    begin
      LTextA := A.SubItems[LSubIdx];
    end
    else
    begin
      LTextA := '';
    end;

    if LSubIdx < B.SubItems.Count then
    begin
      LTextB := B.SubItems[LSubIdx];
    end
    else
    begin
      LTextB := '';
    end;
  end;

  Result := CompareStr(LTextA, LTextB);

  if ALevel.Dir = lsdDescending then
  begin
    Result := -Result;
  end;
end;

procedure TCustomListView.SortItems;
var
  LLevels: TArray<TListSortLevel>;
  LSelected: TListItem;
begin
  if FItems.Count <= 1 then
  begin
    Exit;
  end;

  { 클로저가 캡처하므로 var 블록으로 선언 }
  LLevels := FSortLevels;

  { 정렬 전 선택 아이템 참조 보존 — 정렬 후 인덱스 재동기화용 }
  LSelected := nil;

  if (FSelectedIndex >= 0) and (FSelectedIndex < FItems.Count) then
  begin
    LSelected := FItems[FSelectedIndex];
  end;

  // Shift 범위의 기준점도 항목으로 붙잡는다 — 번호로 두면 정렬 뒤 Shift+클릭이 엉뚱한 항목에서 시작한다.
  var LAnchor: TListItem := nil;
  if (FAnchorIndex >= 0) and (FAnchorIndex < FItems.Count) then
  begin
    LAnchor := FItems[FAnchorIndex];
  end;

  if Length(LLevels) = 0 then
  begin
    { 주의: 정렬 없음 — 추가 순서(Seq)로 되돌린다. 이것이 3상태의 세 번째 상태다. }
    FItems.Sort(TComparer<TListItem>.Construct(
      function(const A, B: TListItem): Integer
      begin
        Result := A.Seq - B.Seq;
      end));
  end
  else
  begin
    FItems.Sort(TComparer<TListItem>.Construct(
      function(const A, B: TListItem): Integer
      begin
        { 앞 단계가 같을 때만 다음 단계를 본다. }
        for var I := 0 to High(LLevels) do
        begin
          Result := ListCompareLevel(A, B, LLevels[I]);
          if Result <> 0 then
          begin
            Exit;
          end;
        end;

        { 모든 단계가 같으면 추가 순서로 — 정렬이 흔들리지 않게 한다. }
        Result := A.Seq - B.Seq;
      end));
  end;

  { 정렬 후 선택 아이템의 새 위치로 재동기화 }
  if Assigned(LSelected) then
  begin
    FSelectedIndex := LSelected.Index;
  end;

  if Assigned(LAnchor) then
  begin
    FAnchorIndex := LAnchor.Index;
  end;
end;

function TCustomListView.AlphaSort: Boolean;
begin
  var LLevels := FSortLevels;
  FSortLevels := [Default(TListSortLevel)];   // 첫 컬럼, 오름차순
  try
    SortItems;
  finally
    FSortLevels := LLevels;
  end;

  Invalidate;
  Result := True;
end;

function TListItem.MakeVisible(APartialOK: Boolean): Boolean;
begin
  if (Collection is TListItems) and (Collection.Owner is TCustomListView) then
  begin
    var LView := TCustomListView(Collection.Owner);
    if not (APartialOK and LView.ShowsPartOf(Index)) then
    begin
      LView.EnsureVisible(Index);
    end;
  end;

  Result := True;
end;

function TCustomListView.ShowsPartOf(AIndex: Integer): Boolean;
begin
  var LArea := ClientRect;
  if FViewStyle = lvsReport then
  begin
    LArea.Top := GetHeaderHeight;
  end;

  Result := not TRect.Intersect(ItemRect(AIndex), LArea).IsEmpty;
end;

function TCustomListView.GetItemFocused: TListItem;
begin
  Result := if (FSelectedIndex >= 0) and (FSelectedIndex < FItems.Count) then FItems[FSelectedIndex] else nil;
end;

procedure TCustomListView.SetItemFocused(AValue: TListItem);
begin
  if not FMultiSelect then
  begin
    SetSelected(AValue);
    Exit;
  end;

  FSelectedIndex := if Assigned(AValue) then AValue.Index else -1;
  FAnchorIndex := FSelectedIndex;
  Invalidate;
end;

procedure TCustomListView.ItemsChanged(AStructure: Boolean);
begin
  if csDestroying in ComponentState then
  begin
    Exit;
  end;

  if not AStructure then
  begin
    Invalidate;
    Exit;
  end;

  { 항목이 늘거나 줄거나 옮겨졌다 — 편집기 자리도, 고치던 항목이 남아 있는지도 알 수 없다 }
  EndItemEdit(False);

  { 묶음 안에서는 표시만 해 두고 EndUpdate 에서 한 번 맞춘다. 선택이 없는 목록은 아래에서 항목 전체의 선택 표시를
    훑으므로, 넣을 때마다 하면 2만 개를 넣는 데 0.9초가 걸렸다(항목 수의 제곱). }
  if FUpdateCount > 0 then
  begin
    FItemsStale := True;
    Exit;
  end;

  { 주의: 현재 항목은 <b>번호</b>로 들고, 강조는 항목의 Selected 표시를 본다. 앞쪽 항목을 지우거나 끼우면 표시는 항목을
    따라가는데 번호는 그대로라, 강조는 C 에 있는데 Selected 는 D 를 돌려준다(앱의 「선택 항목 삭제」 가 D 를 지운다).
    번호가 가리키는 항목이 선택 표시를 잃었으면 표시가 있는 항목으로 다시 맞추고, 없으면 선택이 없는 것이다. }
  if (FSelectedIndex < 0) or (FSelectedIndex >= FItems.Count) or not FItems[FSelectedIndex].Selected then
  begin
    FSelectedIndex := -1;
    for var I := 0 to FItems.Count - 1 do
    begin
      if FItems[I].Selected then
      begin
        FSelectedIndex := I;

        Break;
      end;
    end;
  end;

  if FAnchorIndex >= FItems.Count then
  begin
    FAnchorIndex := FSelectedIndex;
  end;

  if FHoverIndex >= FItems.Count then
  begin
    FHoverIndex := -1;
  end;

  if FDragIndex >= FItems.Count then
  begin
    FDragIndex := -1;
  end;

  if FUpdateCount = 0 then
  begin
    UpdateLayout;
    Invalidate;
  end;
end;

procedure TCustomListView.UpdateLayout;
begin
  if csDestroying in ComponentState then
  begin
    Exit;
  end;

  { 주의: 그룹 표시 행 목록을 여기서 다시 만든다 — 항목 추가·삭제·정렬이 모두 이 경로를 지나므로
    한 곳에만 두면 어디선가 빠뜨릴 일이 없다. 묶지 않은 상태면 즉시 반환한다(비용 0). }
  RebuildRows;

  case FViewStyle of
    lvsReport:
    begin
      var LTotalW := GetTotalColWidth;

      if HandleAllocated and (LTotalW < ClientWidth) then
      begin
        LTotalW := ClientWidth;
      end;

      var LRowH := GetRowHeight;
      SetContentSize(LTotalW, LRowH * RowCount);
    end;
    lvsLargeIcon, lvsSmallIcon:
    begin
      var LContentW := 0;

      if HandleAllocated then
      begin
        LContentW := ClientWidth;
      end;

      var LCellH    := GetCellHeight;
      var LColCount := GetCellColCount;
      var LRowCount := 0;

      if LColCount > 0 then
      begin
        LRowCount := (FItems.Count + LColCount - 1) div LColCount;
      end;

      SetContentSize(LContentW, LRowCount * LCellH);
    end;
    lvsList:
    begin
      var LCellW      := GetCellWidth;
      var LRowsPerCol := GetCellRowsPerCol;
      var LColCount   := 0;

      if LRowsPerCol > 0 then
      begin
        LColCount := (FItems.Count + LRowsPerCol - 1) div LRowsPerCol;
      end;

      var LContentH := 0;

      if HandleAllocated then
      begin
        LContentH := ClientHeight;
      end;

      SetContentSize(LColCount * LCellW, LContentH);
    end;
  end;

  Invalidate;
end;

procedure TCustomListView.VisibleRange(out AFirst, ALast: Integer);
begin
  AFirst := 0;
  ALast := FItems.Count - 1;

  if FItems.Count = 0 then
  begin
    Exit;
  end;

  case FViewStyle of
    lvsReport:
    begin
      var LRowH := GetRowHeight;

      if LRowH <= 0 then
      begin
        Exit;
      end;

      AFirst := ScrollTop div LRowH;

      if AFirst < 0 then
      begin
        AFirst := 0;
      end;

      var LViewH := ClientHeight - GetHeaderHeight;
      ALast := (ScrollTop + LViewH) div LRowH;

      { 그룹 머리글이 섞이면 마지막 <b>행</b>이 항목 수보다 크다. }
      if ALast >= RowCount then
      begin
        ALast := RowCount - 1;
      end;
    end;
    lvsLargeIcon, lvsSmallIcon:
    begin
      var LCellH    := GetCellHeight;
      var LColCount := GetCellColCount;

      if (LCellH <= 0) or (LColCount <= 0) then
      begin
        Exit;
      end;

      var LFirstRow := ScrollTop div LCellH;
      var LLastRow  := (ScrollTop + ClientHeight) div LCellH;
      AFirst := LFirstRow * LColCount;
      ALast  := Min((LLastRow + 1) * LColCount - 1, FItems.Count - 1);

      if AFirst < 0 then
      begin
        AFirst := 0;
      end;
    end;
    lvsList:
    begin
      var LCellW      := GetCellWidth;
      var LRowsPerCol := GetCellRowsPerCol;

      if (LCellW <= 0) or (LRowsPerCol <= 0) then
      begin
        Exit;
      end;

      var LFirstCol := ScrollLeft div LCellW;
      var LLastCol  := (ScrollLeft + ClientWidth) div LCellW;
      AFirst := LFirstCol * LRowsPerCol;
      ALast  := Min((LLastCol + 1) * LRowsPerCol - 1, FItems.Count - 1);

      if AFirst < 0 then
      begin
        AFirst := 0;
      end;
    end;
  end;
end;

procedure TCustomListView.WMGetDlgCode(var AMsg: TWMGetDlgCode);
begin
  AMsg.Result := DLGC_WANTARROWS;
end;

function TCustomListView.FindItem(const AText: string; AStart: Integer): Integer;
begin
  Result := FindItemText(FItems.Count, AStart, AText, False,
    function(AIndex: Integer): string
    begin
      Result := FItems[AIndex].Caption;
    end);
end;

function TCustomListView.FindExact(const AText: string; AStart: Integer): Integer;
begin
  Result := FindItemText(FItems.Count, AStart, AText, True,
    function(AIndex: Integer): string
    begin
      Result := FItems[AIndex].Caption;
    end);
end;

function TCustomListView.SelectString(const AText: string): Boolean;
begin
  var LIndex := FindItem(AText);
  Result := LIndex >= 0;
  if Result then
  begin
    SelectedIndex := LIndex;
  end;
end;

function TCustomListView.ItemAtPos(AX, AY: Integer): Integer;
begin
  Result := IndexAt(AX, AY);
end;

function TCustomListView.ItemRect(AIndex: Integer): TRect;
begin
  Result := ItemClientRect(AIndex);
end;

function TCustomListView.VisibleRowCount: Integer;
begin
  if FViewStyle = lvsReport then
  begin
    Exit(Max(0, ClientHeight - GetHeaderHeight) div Max(1, GetRowHeight));
  end;

  var LFirst, LLast: Integer;
  VisibleRange(LFirst, LLast);
  Result := Max(0, LLast - LFirst + 1);
end;

function TCustomListView.GetTopIndex: Integer;
begin
  var LFirst, LLast: Integer;
  VisibleRange(LFirst, LLast);
  if FViewStyle <> lvsReport then
  begin
    Exit(LFirst);
  end;

  { 맨 위가 그룹 머리글이면 그 아래 첫 항목 }
  Result := RowItemIndex(LFirst);
  while (Result < 0) and (LFirst < RowCount - 1) do
  begin
    Inc(LFirst);
    Result := RowItemIndex(LFirst);
  end;
end;

procedure TCustomListView.SetTopIndex(AValue: Integer);
begin
  if (AValue < 0) or (AValue >= FItems.Count) then
  begin
    Exit;
  end;

  var LRect := ItemClientRect(AValue);
  case FViewStyle of
    lvsReport: ScrollTop := ScrollTop + LRect.Top - GetHeaderHeight;
    lvsList: ScrollLeft := ScrollLeft + LRect.Left;
  else
    ScrollTop := ScrollTop + LRect.Top;
  end;
end;

function TCustomListView.ItemClientRect(AIndex: Integer): TRect;
begin
  Result := TRect.Empty;
  if (AIndex < 0) or (AIndex >= FItems.Count) then
  begin
    Exit;
  end;

  case FViewStyle of
    lvsReport:
    begin
      var LRowH := GetRowHeight;
      { 그룹 머리글이 섞이면 항목 인덱스 ≠ 행이다. }
      var LTop := GetHeaderHeight + (ItemRow(AIndex) * LRowH) - ScrollTop;
      Result := Rect(0, LTop, ClientWidth, LTop + LRowH);
    end;
    lvsLargeIcon, lvsSmallIcon:
    begin
      var LCellW := GetCellWidth;
      var LCellH := GetCellHeight;
      var LColCount := GetCellColCount;
      if LColCount <= 0 then
      begin
        Exit;
      end;

      var LCol := AIndex mod LColCount;
      var LRow := AIndex div LColCount;
      var LCellX := LCol * LCellW - ScrollLeft;
      var LCellY := LRow * LCellH - ScrollTop;
      Result := Rect(LCellX, LCellY, LCellX + LCellW, LCellY + LCellH);
    end;
    lvsList:
    begin
      var LCellW := GetCellWidth;
      var LCellH := GetCellHeight;
      var LRowsPerCol := GetCellRowsPerCol;
      if LRowsPerCol <= 0 then
      begin
        Exit;
      end;

      var LCol := AIndex div LRowsPerCol;
      var LRow := AIndex mod LRowsPerCol;
      var LCellX := LCol * LCellW - ScrollLeft;
      var LCellY := LRow * LCellH - ScrollTop;
      Result := Rect(LCellX, LCellY, LCellX + LCellW, LCellY + LCellH);
    end;
  end;
end;

function TCustomListView.UIARole: TUIARole;
begin
  Result := urList;
end;

function TCustomListView.UIAName: string;
begin
  Result := Hint;
  if Result = '' then
  begin
    Result := Name;
  end;
end;

function TCustomListView.UIAValue: string;
begin
  // 리스트 자체는 단일 Value 를 갖지 않는다.
  Result := '';
end;

function TCustomListView.UIASelectionKey: NativeInt;
begin
  Result := FSelectedIndex;
end;

function TCustomListView.UIAPatterns: TUIAPatterns;
begin
  Result := [upSelection, upScroll];
end;

function TCustomListView.UIAEnabled: Boolean;
begin
  Result := Enabled;
end;

procedure TCustomListView.UIAInvoke;
begin
  // 리스트 루트는 Invoke 대상 아님(no-op).
end;

function TCustomListView.UIAToggleState: TUIAToggle;
begin
  Result := utOff;
end;

procedure TCustomListView.UIAToggle;
begin
  // no-op.
end;

function TCustomListView.UIAReadOnly: Boolean;
begin
  Result := True;
end;

procedure TCustomListView.UIASetValue(const AValue: string);
begin
  // no-op.
end;

function TCustomListView.UIASelectedElements: TUIAElements;
begin
  { 주의: UIAElements 는 뷰포트에 걸치는 항목만 담는다 — 선택 항목이 스크롤 밖이면
    GetSelection 이 "선택 없음"으로 읽힌다. 여기서는 화면 여부와 무관하게 낸다.
    다중 선택이므로 전부 훑되, 담는 것은 선택된 것뿐이라 비용이 작다. }
  Result := nil;

  var LList := TList<TUIAElement>.Create;
  try
    for var I := 0 to FItems.Count - 1 do
    begin
      if not FItems[I].Selected then
      begin
        Continue;
      end;

      var LClientRect := ItemClientRect(I);
      var LTopLeft := ClientToScreen(LClientRect.TopLeft);
      var LBotRight := ClientToScreen(LClientRect.BottomRight);

      var LElement := Default(TUIAElement);
      LElement.Id := I;
      LElement.ParentId := -1;
      LElement.Role := urListItem;
      LElement.Name := FItems[I].Caption;
      LElement.Value := '';
      LElement.Bounds := TRect.Create(LTopLeft.X, LTopLeft.Y, LBotRight.X, LBotRight.Y);
      LElement.Patterns := [upSelectionItem, upInvoke];
      LElement.Row := -1;
      LElement.Col := -1;
      LElement.Selected := True;
      LElement.Enabled := True;
      LElement.Level := -1;
      LList.Add(LElement);
    end;

    Result := LList.ToArray;
  finally
    LList.Free;
  end;
end;

function TCustomListView.UIAElements: TUIAElements;
var
  LList: TList<TUIAElement>;
  LFirst: Integer;
  LLast: Integer;
begin
  // 프로바이더가 메인 스레드에서 호출한다(VCL 접근 안전). 값복사 스냅샷을 반환한다.
  Result := nil;
  if FItems.Count = 0 then
  begin
    Exit;
  end;

  { 주의: 항목이 적으면 <b>전부</b> 낸다 — 스크롤 밖을 빼면 "세 번째를 고르라"가 스크롤
    위치에 따라 갈리고, 선택 통지도 반쪽이 된다. 많으면 종전대로 가시 범위만
    순회한다(전체 순회 금지 — 성능). }
  if UIAEmitAll(FItems.Count) then
  begin
    LFirst := 0;
    LLast := FItems.Count - 1;
  end
  else
  begin
    LFirst := 0;
    LLast := -1;
    VisibleRange(LFirst, LLast);
  end;

  LList := TList<TUIAElement>.Create;
  try
    for var I := LFirst to LLast do
    begin
      if (I < 0) or (I >= FItems.Count) then
      begin
        Continue;
      end;

      var LClientRect := ItemClientRect(I);
      var LTopLeft := ClientToScreen(LClientRect.TopLeft);
      var LBotRight := ClientToScreen(LClientRect.BottomRight);

      var LElement := Default(TUIAElement);
      LElement.Id := I;
      LElement.Role := urListItem;
      LElement.Name := FItems[I].Caption;
      LElement.Value := '';
      LElement.Bounds := TRect.Create(LTopLeft.X, LTopLeft.Y, LBotRight.X, LBotRight.Y);
      LElement.Patterns := [upSelectionItem, upInvoke];
      LElement.Row := -1;
      LElement.Col := -1;
      LElement.Selected := FItems[I].Selected;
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

procedure TCustomListView.UIAElementInvoke(const AId: Integer);
begin
  // 항목 활성화: 선택 후 더블클릭 이벤트 경로를 발생시킨다.
  if (AId < 0) or (AId >= FItems.Count) then
  begin
    Exit;
  end;

  SetSelectedIndex(AId);
  if Assigned(FOnItemDblClick) then
  begin
    FOnItemDblClick(Self, AId);
  end;
end;

procedure TCustomListView.UIAElementSelect(const AId: Integer);
begin
  if (AId < 0) or (AId >= FItems.Count) then
  begin
    Exit;
  end;

  SetSelectedIndex(AId);
end;

procedure TCustomListView.UIAElementExpand(const AId: Integer; AExpand: Boolean);
begin
  // 리스트 항목은 확장/축소 개념 없음(no-op).
end;

function TCustomListView.UIASelected: Boolean;
begin
  // 리스트 루트는 선택 항목형 컨트롤 아님(Selection 컨테이너).
  Result := False;
end;

procedure TCustomListView.UIASelectSelf;
begin
  // 선택 항목형 컨트롤 아님(no-op).
end;

procedure TCustomListView.UIAElementToggle(const AId: Integer);
begin
  // 리스트 항목은 체크 토글 개념 없음(no-op).
end;

function TCustomListView.UIARange: TUIARange;
begin
  // 리스트뷰는 RangeValue 패턴 미지원(Selection 패턴 사용) — 기본값(전부 0) 반환.
  Result := Default(TUIARange);
end;

procedure TCustomListView.UIARangeSetValue(const AValue: Double);
begin
  // 리스트뷰는 RangeValue 패턴 미지원 — 무동작.
end;

function TCustomListView.UIAExpanded: Boolean;
begin
  // ExpandCollapse 패턴 미지원(no-op).
  Result := False;
end;

procedure TCustomListView.UIAExpandSelf(const AExpand: Boolean);
begin
  // no-op.
end;

{$ENDREGION}


{$REGION 'TListView (복사)'}
procedure TCustomListView.CopyToClipboard;
begin
  var LIndices := SelectedIndices;
  if Length(LIndices) = 0 then
  begin
    Exit;
  end;

  var LSB := TStringBuilder.Create;
  try
    { 머리글은 넣지 않는다 — 몇 줄을 고르든 그 줄만 나가는 것이 예상에 맞다. }
    for var LIdx in LIndices do
    begin
      if (LIdx < 0) or (LIdx >= FItems.Count) then
      begin
        Continue;
      end;

      var LItem := FItems[LIdx];

      if LSB.Length > 0 then
      begin
        LSB.AppendLine;
      end;

      LSB.Append(LItem.Caption);

      { 주의: 탭 구분 — 스프레드시트에 그대로 붙는다. 보이는 컬럼 수만큼만 낸다. }
      for var C := 0 to FColumns.Count - 2 do
      begin
        LSB.Append(#9);

        if C < LItem.SubItems.Count then
        begin
          LSB.Append(LItem.SubItems[C]);
        end;
      end;
    end;

    Clipboard.AsText := LSB.ToString;
  finally
    LSB.Free;
  end;
end;
{$ENDREGION}

{$REGION 'TListView (IEditTarget)'}
function TCustomListView.CanCut: Boolean;
begin
  Result := False;
end;

function TCustomListView.CanCopy: Boolean;
begin
  Result := SelectedCount > 0;
end;

function TCustomListView.CanPaste: Boolean;
begin
  Result := False;
end;

function TCustomListView.CanDelete: Boolean;
begin
  Result := False;
end;

function TCustomListView.CanSelectAll: Boolean;
begin
  Result := FItems.Count > 0;
end;

procedure TCustomListView.EditCut;
begin
  { 읽기 전용 — CanCut 이 이미 False 다. }
end;

procedure TCustomListView.EditCopy;
begin
  CopyToClipboard;
end;

procedure TCustomListView.EditPaste;
begin
  { 읽기 전용. }
end;

procedure TCustomListView.EditDelete;
begin
  { 읽기 전용. }
end;

procedure TCustomListView.EditSelectAll;
begin
  SelectAll;
end;
{$ENDREGION}

{$REGION 'TListView (IExportTarget)'}
function TCustomListView.CanExport(AFormat: TExportFormat): Boolean;
begin
  Result := AFormat in [exCsv, exHtml];
end;

procedure TCustomListView.ExportFile(AFormat: TExportFormat; const AFileName: string);
begin
  case AFormat of
    exCsv:
      ExportToCSV(AFileName);
    exHtml:
      ExportToHtml(AFileName);
  end;
end;
{$ENDREGION}

procedure TCustomListView.ListCommands(AList: TControlCommands);

  procedure Style(const AId, ACaption, AIcon: string; AStyle: TListViewStyle);
  begin
    AList.Add(AId, ACaption, AIcon,
      procedure
      begin
        ViewStyle := AStyle;
      end, nil,
      function: Boolean
      begin
        Result := ViewStyle = AStyle;
      end, [cpToolBar]);
  end;

  procedure Edit(const AId: string; ACommand: TEditCommand; APlaces: TCommandPlaces; const AKeys: string);
  begin
    var Action := TEditAction.Create(nil);
    Action.Command := ACommand;
    AList.Add(AId, Action, APlaces, AKeys).NeedsUser := ACommand = ecDelete;
  end;

  procedure Check(const AId, ACaption, AIcon: string; AValue: Boolean);
  begin
    AList.Add(AId, ACaption, AIcon,
      procedure
      begin
        for var I := 0 to Items.Count - 1 do
          Items[I].Checked := AValue;
      end,
      function: Boolean
      begin
        Result := ShowCheckBoxes and (Items.Count > 0);
      end, nil, [cpMenu]).HidesWhenOff := True;
  end;

begin
  Edit('Copy', ecCopy, [cpToolBar, cpMenu], 'Ctrl+C');
  Edit('SelectAll', ecSelectAll, [cpToolBar, cpMenu], 'Ctrl+A');
  Edit('Delete', ecDelete, [], 'Del');
  Check('CheckAll', SLangDef('action.list.checkall', '모두 체크'), 'field-checkbox', True);
  Check('UncheckAll', SLangDef('action.list.uncheckall', '모두 체크 해제'), 'eraser', False);
  AList.Line;
  AList.OpenFolder('ViewStyle', SLangDef('action.list.viewstyle', '보기'), 'list-bullet-outline');
  Style('LargeIcons', SLangDef('action.list.largeicons', '큰 아이콘'), 'grid', lvsLargeIcon);
  Style('SmallIcons', SLangDef('action.list.smallicons', '작은 아이콘'), 'tree', lvsSmallIcon);
  Style('List', SLangDef('action.list.list', '목록'), 'list-bullet', lvsList);
  Style('Details', SLangDef('action.list.details', '자세히'), 'table-outline', lvsReport);
  AList.CloseFolder;
  AList.Line;
  AList.AddExport([exCsv, exHtml]);
  var Print := TPrintAction.Create(nil);
  Print.Command := prPrint;
  AList.Add('Print', Print).NeedsUser := True;
end;

function TCustomListView.ShowsDefaultMenu: Boolean;
begin
  Result := FDefaultPopupMenu;
end;

initialization
  { 폼 파일에서 클래스 이름으로 찾도록(GetClass) 등록한다 - Vcl.Labels 의 주석 참고. }
  RegisterClasses([TListView]);

end.
