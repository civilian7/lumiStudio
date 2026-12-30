/// <summary>
///   D2D custom control that takes images from a directory, database and so on and shows them as a resizable
///   thumbnail grid. Uniform cell virtualization renders large numbers of items quickly; images are decoded
///   asynchronously with WIC (Vcl.Image) and kept in a two-level cache (device independent BGRA buffer + lazily
///   created ID2D1Bitmap).
///   The <c>TScrollControl</c> base provides the scrolling/scroll bar/keyboard/DPI/UIA/theme infrastructure.
/// </summary>
unit Vcl.ThumbView;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.Types,
  System.UITypes,
  System.Generics.Collections,
  Winapi.Messages,
  Winapi.D2D1,
  Vcl.WinControls,
  System.Async,          { IAliveToken — UAF guard of worker callbacks (shared) }
  Vcl.Controls,
  Vcl.Direct2D,
  Vcl.ScrollControl,
  Vcl.UIAProvider,
  Vcl.Color;
{$ENDREGION}

type
  /// <summary>Data source kind of a thumbnail item.</summary>
  TThumbSource = (
    tsFile,     // Key = file path
    tsUrl,      // Key = URL (Phase 2 — not handled yet)
    tsData,     // Bytes supplied by OnGetThumbnailData (DB blob and so on)
    tsCustom    // Bitmap rendered in advance by the host (Phase 2/3 — not handled yet)
  );

  /// <summary>
  ///   How to get a thumbnail from the original.
  /// </summary>
  /// <remarks>
  ///   Warning: JPEG (and most camera originals) carry a small thumbnail already made inside EXIF.
  ///   Using it avoids decoding the whole 24MP original, so opening a folder is several times faster.
  ///   In exchange the size is usually 160x120, so it is blurry in large cells — hence it is offered as a choice.
  /// </remarks>
  TThumbnailMode = (
    tnmResize,          /// Always decode the original and scale down (default — quality first)
    tnmEmbeddedFirst,   /// Use the embedded thumbnail if there is one, otherwise scale down the original (speed first)
    tnmEmbeddedOnly     /// Use only the embedded thumbnail (empty cell if none — for skimming large folders)
  );

  /// <summary>How an image is seated in a cell.</summary>
  TThumbFitMode = (
    tfmFit,    /// Fits entirely inside the cell (default). Mixed landscape/portrait leaves margins
    tfmFill    /// Fills the cell and crops the overflowing side around the center
  );

  /// <summary>One item of the thumbnail grid.</summary>
  TThumbItem = record
    /// <summary>Item identifying key. The file path for tsFile, the OnGetThumbnailData lookup key for tsData.</summary>
    Key: string;
    /// <summary>Caption shown at the bottom of the cell (when ShowCaptions=True).</summary>
    Caption: string;
    /// <summary>
    ///   Subtitle shown on one more line below the caption (size, date and so on). If empty, the line does not
    ///   appear.
    /// </summary>
    SubCaption: string;
    /// <summary>Data source kind.</summary>
    Source: TThumbSource;
    /// <summary>Tag value the host uses freely.</summary>
    Tag: Integer;
  end;

  /// <summary>
  ///   Device independent thumbnail buffer filled by a worker. Holds BGRA8 premultiplied pixels and the size; on a
  ///   decode failure it is marked <c>Failed=True</c> to block requesting again.
  /// </summary>
  TThumbBuffer = record
    Bgra: TBytes;
    Width: Integer;
    Height: Integer;
    Failed: Boolean;
  end;

  /// <summary>Worker decode result (key, generation, buffer). Passed to the main thread.</summary>
  TThumbResult = record
    Key: string;
    Gen: Integer;
    Buffer: TThumbBuffer;
  end;

  /// <summary>Callback that supplies an item per index in virtual mode (large DB and so on).</summary>
  TThumbGetItemEvent = procedure(ASender: TObject; AIndex: Integer; var AItem: TThumbItem) of object;

  /// <summary>Callback that supplies the thumbnail bytes (original or pre-made thumbnail) of a tsData item.</summary>
  TThumbDataEvent = procedure(ASender: TObject; const AKey: string; var AData: TBytes) of object;

  /// <summary>Item click/double click event.</summary>
  TThumbItemEvent = procedure(ASender: TObject; AIndex: Integer) of object;

  /// <summary>Event that gives the host a chance to draw over a cell.</summary>
  /// <param name="ASender">The grid.</param>
  /// <param name="AIndex">Index of the cell being drawn.</param>
  /// <param name="AD2D">Canvas being drawn now. Valid only inside this call.</param>
  /// <param name="AImageRect">Rectangle where the picture is (inside the border). Attach badges at its
  ///   corners.</param>
  /// <remarks>
  ///   Warning: this is the only way to put badges and marks on a thumbnail. Baking them into the picture in
  ///   advance makes them scale and crop along with it according to <c>FitMode</c>, so they do not stick to the
  ///   corners, and you cannot change just the mark without baking the picture again.
  ///   Warning: it is called after the picture and border are drawn — what you put on top is not hidden.
  ///   Warning: the caption area is not included (<c>AImageRect</c> is the picture box) — there is no reason to
  ///   draw over the caption, and it would cover the text.
  /// </remarks>
  TThumbOverlayEvent = procedure(ASender: TObject; AIndex: Integer;
    AD2D: TD2DCanvas; const AImageRect: TRect) of object;

  /// <summary>
  ///   Resizable thumbnail grid control. Takes images from directory, collection, virtual or DB sources and renders
  ///   them with uniform cell virtualization. Supports single/multiple selection, hover and keyboard navigation.
  /// </summary>
  [ComponentPlatforms(pfidWindows)]
  TThumbView = class(TScrollControl, IAccessibleControl, IAccessibleMultiSelect,
    IAccessibleSelectionState)
  private type
    /// <summary>Node of the LRU chain — one cache key. The front (<c>Prev</c>) is the one unused longer.</summary>
    TLruNode = class
    public
      Key: string;
      Prev: TLruNode;
      Next: TLruNode;
    end;

    /// <summary>
    ///   Integer set that keeps insertion order and tests membership by hash (for selected and checked indexes).
    ///   Drawing asks for membership on every cell, and a linear list search would cost (visible cells × number
    ///   selected).
    /// </summary>
    TIndexSet = class
    private
      FList: TList<Integer>;
      FSet: TDictionary<Integer, Boolean>;
    public
      constructor Create;
      destructor Destroy; override;
      /// <summary>Adds. Does nothing if already present.</summary>
      procedure Add(AIndex: Integer);
      /// <summary>Removes all.</summary>
      procedure Clear;
      /// <summary>Whether it is in the set — decided by hash, fast regardless of the count.</summary>
      function  Contains(AIndex: Integer): Boolean;
      /// <summary>Number of indexes held.</summary>
      function  Count: Integer;
      /// <summary>Removes. The order of the rest stays. False if it was not there.</summary>
      function  Remove(AIndex: Integer): Boolean;
      /// <summary>Array in insertion order.</summary>
      function  ToArray: TArray<Integer>;
    end;
  private
    FAsyncLoading: Boolean;
    FBitmapCache: TDictionary<string, ID2D1Bitmap>;
    FCache: TDictionary<string, TThumbBuffer>;
    FCacheGen: Integer;
    FCacheLruHead: TLruNode;
    FCacheLruMap: TObjectDictionary<string, TLruNode>;
    FCacheLruTail: TLruNode;
    FCaptionHeight: Integer;
    FFitMode: TThumbFitMode;
    FSubCaptionHeight: Integer;
    FThumbnailMode: TThumbnailMode;
    FHoverColor: TColor;
    FHoverIndex: Integer;
    FItems: TList<TThumbItem>;
    FLastDeviceGen: Cardinal;
    FLive: IAliveToken;
    FMarqueeActive: Boolean;
    FMarqueeAdditive: Boolean;
    FMarqueeAnchor: TPoint;
    FAllowDragReorder: Boolean;
    FChecked: TIndexSet;
    FDragIndex: Integer;
    FDropIndex: Integer;
    FDragStartPt: TPoint;
    FIsDragging: Boolean;
    FShowCheckBoxes: Boolean;
    FMarqueeBase: TArray<Integer>;
    FMarqueeCur: TPoint;
    FMaxCachedThumbs: Integer;
    FMultiSelect: Boolean;
    FPadding: Integer;
    FPending: TDictionary<string, Boolean>;
    FPrefetchRows: Integer;
    FQueue: TObject;
    FSelectedIndex: Integer;
    FSelection: TIndexSet;
    FSelectionAnchor: Integer;
    FSelectionColor: TColor;
    FHighlightBgColor: TColor;
    FHighlightColor: TColor;
    FHighlightText: string;
    FShowCaptions: Boolean;
    FSpacing: Integer;
    FThreadCount: Integer;
    FThumbHeight: Integer;
    FThumbWidth: Integer;
    FViewerOnDblClick: Boolean;
    FViewerZoom: Boolean;
    FVirtualCount: Integer;
    FWorkers: TObjectList<TThread>;

    FOnGetItem: TThumbGetItemEvent;
    FOnGetThumbnailData: TThumbDataEvent;
    FOnDrawItemOverlay: TThumbOverlayEvent;
    FOnItemClick: TThumbItemEvent;
    FOnItemDblClick: TThumbItemEvent;
    FOnCheckChange: TThumbItemEvent;
    FOnItemMoved: TThumbItemEvent;
    FOnSelectionChange: TNotifyEvent;

    function  CaptionHeightPx: Integer;
    function  CellFullHeightPx: Integer;
    function  CellImageContentRect(AIndex: Integer): TRect;
    function  CellImageHeightPx: Integer;
    function  CellImageWidthPx: Integer;
    procedure ClearCaches;
    function  ColumnsForWidth(AWidth: Integer): Integer;
    function  ContentHeightFor(AWidth: Integer): Integer;
    procedure DoItemActivate(AIndex: Integer);
    procedure DoSelectionChange;
    function  EnsureBitmap(const AKey: string; const ABuffer: TThumbBuffer): ID2D1Bitmap;
    procedure EvictIfNeeded;
    function  GetCount: Integer;
    function  GetCheckedIndices: TArray<Integer>;
    function  GetSelection: TArray<Integer>;
    function  GetThumbItem(AIndex: Integer): TThumbItem;
    procedure HandleThumbResult(const AResult: TThumbResult);
    function  CanDragReorder: Boolean;
    function  CheckBoxRect(AIndex: Integer): TRect;
    function  IsSelected(AIndex: Integer): Boolean;
    procedure MarkFailed(const AKey: string);
    procedure MoveSelection(ANewIndex: Integer; AShift: TShiftState);
    procedure OpenViewer(AIndex: Integer);
    function  PaddingPx: Integer;
    procedure RequestThumb(AIndex: Integer);
    procedure RequestVisible;
    function  RowsPerPage: Integer;
    procedure SelectAll;
    procedure SelectRange(AAnchor, AIndex: Integer);
    procedure SelectSingle(AIndex: Integer);
    procedure SetAsyncLoading(AValue: Boolean);
    procedure SetCaptionHeight(AValue: Integer);
    procedure SetHoverColor(AValue: TColor);
    procedure SetMaxCachedThumbs(AValue: Integer);
    procedure SetMultiSelect(AValue: Boolean);
    procedure SetPadding(AValue: Integer);
    procedure SetSelectedIndex(AValue: Integer);
    procedure SetSelectionColor(AValue: TColor);
    procedure SetFitMode(AValue: TThumbFitMode);
    procedure SetHighlightBgColor(AValue: TColor);
    procedure SetHighlightColor(AValue: TColor);
    procedure SetHighlightText(const AValue: string);

    /// <summary>Color actually used for the highlight text and background — resolves <c>clDefault</c> to the
/// theme.</summary>
    function  HighlightFg: TColor;
    function  HighlightBg: TColor;
    procedure SetShowCaptions(AValue: Boolean);
    procedure SetShowCheckBoxes(AValue: Boolean);
    procedure SetSubCaptionHeight(AValue: Integer);
    procedure SetThumbnailMode(AValue: TThumbnailMode);
    procedure SetSpacing(AValue: Integer);
    procedure SetThumbHeight(AValue: Integer);
    procedure SetThumbWidth(AValue: Integer);
    procedure SetVirtualCount(AValue: Integer);
    function  SpacingPx: Integer;
    procedure StopWorkers;
    procedure StoreCache(const AKey: string; const ABuffer: TThumbBuffer);
    procedure ToggleSelect(AIndex: Integer);
    procedure TouchLru(const AKey: string);
    procedure UnlinkLru(ANode: TLruNode);
    procedure UpdateContentSize;
    procedure UpdateMarqueeSelection;
    procedure ViewerFetch(ASender: TObject; const AKey: string; out AData: TBytes);
    function  VisibleKeySet: TDictionary<string, Boolean>;
    procedure CMMouseLeave(var AMsg: TMessage); message CM_MOUSELEAVE;
    procedure WMGetDlgCode(var AMsg: TWMGetDlgCode); message WM_GETDLGCODE;
  protected
    // IAccessibleControl — exposes a UIA list (Selection container + fragments of the visible items).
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

    // IAccessibleMultiSelect — reflects the real value of SelectionPattern.CanSelectMultiple.
    function  UIACanSelectMultiple: Boolean;

    procedure ChangeScale(M, D: Integer; isDpiChange: Boolean); override;
    procedure DblClick; override;
    procedure KeyDown(var AKey: Word; AShift: TShiftState); override;
    /// <summary>The grid receives the arrow keys.</summary>
    /// <remarks>Warning: without this, VCL eats the arrows for focus movement (dialog keys) and the cell movement
    ///   in <c>KeyDown</c> never runs — it shows only when placed inside a dialog.</remarks>
    function  WantKeyDlgCode: Word; override;
    /// <summary>Arrow keys, PgUp/PgDn and Home/End move the selection — scrolling follows the selection.</summary>
    /// <remarks>Warning: without this, the base (<c>TScrollControl.KeyDown</c>) eats the arrow keys for scrolling
    ///   and clears <c>Key</c>, so the selection movement below never runs.</remarks>
    function  ArrowKeysMoveSelection: Boolean; override;
    procedure MouseDown(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer); override;
    procedure MouseMove(AShift: TShiftState; AX, AY: Integer); override;
    procedure MouseUp(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer); override;
    procedure Paint; override;
    /// <summary>Replaces a clDefault color with a theme token (other values are used as is).</summary>
    /// <param name="AValue">Source color. Replaced by the theme token if clDefault.</param>
    /// <param name="AToken">Theme key (for example 'accent').</param>
    /// <returns>TColor to actually use.</returns>
    function  ResolveColor(AValue: TColor; const AToken: string): TColor;
    procedure Resize; override;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;

    /// <summary>Clears the whole selection.</summary>
    /// <remarks>
    ///   Warning: the siblings (<c>TListBox</c>, <c>TListView</c>) have it too.
    ///   The selection changes, so <c>OnSelectionChange</c> fires once.
    /// </remarks>
    procedure ClearSelection;

    /// <summary>Scrolls so that the given element is visible (UIA — the selection state does not change).</summary>
    procedure UIAElementScrollIntoView(const AId: Integer); override;

    /// <summary>Adds an item.</summary>
    /// <param name="AKey">Item key (the file path for tsFile, the lookup key for tsData).</param>
    /// <param name="ACaption">Cell caption.</param>
    /// <param name="ASource">Data source kind (default tsData).</param>
    /// <param name="ATag">Host tag value.</param>
    /// <returns>Index of the added item.</returns>
    function Add(const AKey, ACaption: string; ASource: TThumbSource = tsData; ATag: Integer = 0): Integer;
    /// <summary>
    ///   Sets the item's subtitle (one line below the caption). <c>SubCaptionHeight</c> must be greater than 0 for
    ///   it to appear.
    /// </summary>
    /// <remarks>
    ///   Used to add extra information such as file size and date after filling with <c>LoadFromDirectory</c> —
    ///   in virtual mode <c>OnGetItem</c> fills it directly, so this method is not needed.
    /// </remarks>
    /// <param name="AIndex">Item index.</param>
    /// <param name="AValue">Subtitle string.</param>
    procedure SetSubCaption(AIndex: Integer; const AValue: string);
    /// <summary>Adds a file path item (tsFile).</summary>
    /// <param name="APath">Image file path.</param>
    /// <param name="ACaption">Cell caption. If an empty string, the file name is used.</param>
    /// <returns>Index of the added item.</returns>
    function AddFile(const APath: string; const ACaption: string = ''): Integer;
    /// <summary>Clears all items and caches.</summary>
    procedure Clear;
    /// <summary>
    ///   Scans a directory and fills files with extensions lumiimage supports (<see cref="THUMB_EXTENSIONS"/>) as
    ///   tsFile items. Even if the path is missing or inaccessible, no exception is raised and the grid stays
    ///   empty.
    /// </summary>
    /// <param name="APath">Folder path to scan.</param>
    /// <param name="ARecursive">Whether to scan subfolders recursively.</param>
    procedure LoadFromDirectory(const APath: string; ARecursive: Boolean = False);
    /// <summary>Clears the cache and decodes the visible cells again (refreshes thumbnails).</summary>
    procedure Refresh;
    /// <summary>Returns the item index at the client coordinates. -1 outside a cell (including gaps).</summary>
    /// <param name="AX">Client X coordinate.</param>
    /// <param name="AY">Client Y coordinate.</param>
    /// <returns>Item index or -1.</returns>
    function ItemAtPos(AX, AY: Integer): Integer;
    /// <summary>Whether the given item is checked.</summary>
    /// <param name="AIndex">Item index.</param>
    /// <returns>True if checked.</returns>
    function IsChecked(AIndex: Integer): Boolean;
    /// <summary>Sets the check state of the given item. <see cref="OnCheckChange"/> fires if it changes.</summary>
    /// <param name="AIndex">Item index.</param>
    /// <param name="AValue">New check state.</param>
    procedure SetChecked(AIndex: Integer; AValue: Boolean);
    /// <summary>Flips the check state of the given item.</summary>
    /// <param name="AIndex">Item index.</param>
    procedure ToggleChecked(AIndex: Integer);
    /// <summary>Sets the check state of all items at once.</summary>
    /// <remarks>Warning: the event is raised only once (AIndex = -1), not per item — an event for each of thousands
    ///   switched on at once would be unusable.</remarks>
    /// <param name="AValue">True checks all, False unchecks all.</param>
    procedure CheckAll(AValue: Boolean);
    /// <summary>
    ///   Moves an item from position <c>AFrom</c> to position <c>ATo</c>. <see cref="OnItemMoved"/> is not raised
    ///   (the caller already knows about a move made in code).
    /// </summary>
    /// <remarks>Warning: does nothing in virtual mode (<c>VirtualCount</c> &gt; 0) — the control does not hold the
    ///   data.</remarks>
    /// <param name="AFrom">Current position of the item to move.</param>
    /// <param name="ATo">Position to put it. Out of range is clamped to the end.</param>
    procedure MoveItem(AFrom, ATo: Integer);
    /// <summary>Adjusts the vertical scroll position so that the item at the index is visible.</summary>
    /// <param name="AIndex">Index of the item to show. No action if out of range.</param>
    procedure EnsureVisible(AIndex: Integer);

    /// <summary>Current number of items (VirtualCount in virtual mode, otherwise the collection size).</summary>
    property Count: Integer read GetCount;
    /// <summary>Reads an item by index (through OnGetItem in virtual mode).</summary>
    property Items[AIndex: Integer]: TThumbItem read GetThumbItem;
    /// <summary>List of the currently checked indexes (ascending snapshot).</summary>
    property CheckedIndices: TArray<Integer> read GetCheckedIndices;
    /// <summary>List of the currently selected indexes (ascending snapshot).</summary>
    property Selection: TArray<Integer> read GetSelection;
    /// <summary>Index of the focused (last selected) item. -1 means no selection.</summary>
    property SelectedIndex: Integer read FSelectedIndex write SetSelectedIndex;
  published
    /// <summary>Whether to create the thumbnails of visible cells asynchronously in a worker thread pool. If False,
    ///   they are created immediately (synchronously) on the main thread. Either way only visible cells are
    ///   loaded.</summary>
    property AsyncLoading: Boolean read FAsyncLoading write SetAsyncLoading default True;
    /// <summary>Height of the caption area (96 DPI logical value). Applies when ShowCaptions=True.</summary>
    property CaptionHeight: Integer read FCaptionHeight write SetCaptionHeight default 20;
    /// <summary>
    ///   Height of the subtitle line (96 DPI logical value). With <c>0</c> there is no subtitle line.
    /// </summary>
    /// <remarks>
    ///   Cells get taller by this amount only when <c>ShowCaptions</c> is on and this value is greater than 0 —
    ///   items without a subtitle leave the space empty, so the grid stays aligned.
    /// </remarks>
    property SubCaptionHeight: Integer read FSubCaptionHeight write SetSubCaptionHeight default 0;
    /// <summary>
    ///   How the image is seated in the cell. <c>tfmFit</c> (default) makes it fit entirely, <c>tfmFill</c> fills
    ///   the cell and crops the overflowing side.
    /// </summary>
    /// <remarks>
    ///   With mixed landscape and portrait photos, <c>tfmFit</c> puts the margins in different places per cell and
    ///   looks uneven. With <c>tfmFill</c> all cells are filled with the same rectangle.
    /// </remarks>
    property FitMode: TThumbFitMode read FFitMode write SetFitMode default tfmFit;
    /// <summary>
    ///   How to get a thumbnail from the original (scale the original / prefer the embedded thumbnail / embedded
    ///   only).
    /// </summary>
    property ThumbnailMode: TThumbnailMode read FThumbnailMode write SetThumbnailMode default tnmResize;
    /// <summary>Hover highlight color. If clDefault, the theme accent color is used.</summary>
    property HoverColor: TColor read FHoverColor write SetHoverColor default clDefault;
    /// <summary>Maximum number of thumbnails to keep cached in memory. Visible cells are protected from
/// eviction.</summary>
    property MaxCachedThumbs: Integer read FMaxCachedThumbs write SetMaxCachedThumbs default 600;
    { Exposes to the designer the empty-list message the base (TScrollControl) holds.
      Warning: the three siblings (list, table, grid) need it for the same reason — an empty box looks broken. }
    property EmptyText;
    /// <summary>
    ///   Allows reordering items by dragging. <see cref="OnItemMoved"/> fires after a move.
    /// </summary>
    /// <remarks>
    ///   Warning: does not work in virtual mode (<c>VirtualCount</c> &gt; 0) — the control does not hold the items,
    ///   so there is nothing to move. The order is decided by the app there, so the app should change it and call
    ///   <c>Invalidate</c>.
    /// </remarks>
    property AllowDragReorder: Boolean read FAllowDragReorder write FAllowDragReorder default False;
    /// <summary>Whether several items can be selected with Ctrl/Shift combinations and marquee (rubber band)
/// drag.</summary>
    property MultiSelect: Boolean read FMultiSelect write SetMultiSelect default True;
    /// <summary>Outer margin of the grid (96 DPI logical value).</summary>
    property Padding: Integer read FPadding write SetPadding default 12;
    /// <summary>Selection highlight color. If clDefault, the theme accent color is used.</summary>
    property SelectionColor: TColor read FSelectionColor write SetSelectionColor default clDefault;

    /// <summary>
    ///   Search term to highlight in captions and subtitles. With an empty string (default) it draws as usual.
    /// </summary>
    /// <remarks>
    ///   Warning: this tells, on a screen that keeps only the search results, where the match was.
    ///    If the word shows in neither the title nor the subtitle (matched by lyrics or tags), there is simply no
    ///    highlight, and that is normal — nothing is made up.
    /// </remarks>
    property HighlightText: string read FHighlightText write SetHighlightText;

    /// <summary>Color of highlighted text. With <c>clDefault</c> (default), the theme <c>text.inverse</c>.</summary>
    property HighlightColor: TColor read FHighlightColor write SetHighlightColor default clDefault;

    /// <summary>Highlight background color. With <c>clDefault</c> (default), the theme <c>accent</c>.</summary>
    /// <remarks>
    ///   Warning: to look like a highlighter pen, the app sets yellow — if the component picked the color, only that
    ///    color would look out of place in an app that changed themes.
    /// </remarks>
    property HighlightBgColor: TColor read FHighlightBgColor write SetHighlightBgColor default clDefault;
    /// <summary>Whether to show the caption (file name and so on) at the bottom of the cell.</summary>
    property ShowCaptions: Boolean read FShowCaptions write SetShowCaptions default True;
    /// <summary>
    ///   Draws a check box at the top left of the cell. Checking is a different concept from selection, so changing
    ///   one leaves the other as it is (the same rule as the siblings <c>TListView</c> and <c>TListBox</c>).
    /// </summary>
    /// <remarks>
    ///   Warning: the check state is kept by index, the same way as selection. Removing items or reordering shifts
    ///   the indexes, so after changing the list set it up again with <see cref="CheckAll"/> and the like.
    /// </remarks>
    property ShowCheckBoxes: Boolean read FShowCheckBoxes write SetShowCheckBoxes default False;
    /// <summary>Gap between cells (96 DPI logical value).</summary>
    property Spacing: Integer read FSpacing write SetSpacing default 8;
    /// <summary>Number of decoding worker threads. 0 decides automatically from the CPU core count (applied at creation
/// time).</summary>
    property ThreadCount: Integer read FThreadCount write FThreadCount default 0;
    /// <summary>Thumbnail image height (96 DPI logical value). Changing it resets the cache.</summary>
    property ThumbHeight: Integer read FThumbHeight write SetThumbHeight default 128;
    /// <summary>Thumbnail image width (96 DPI logical value). Changing it resets the cache.</summary>
    property ThumbWidth: Integer read FThumbWidth write SetThumbWidth default 128;
    /// <summary>Shows the built-in image viewer overlay on double-click/Enter activation.
    ///   If True, the viewer is opened after calling OnItemDblClick; if False, only the event is raised.</summary>
    property ViewerOnDblClick: Boolean read FViewerOnDblClick write FViewerOnDblClick default True;
    /// <summary>Whether to allow wheel zoom and drag panning in the built-in viewer.</summary>
    property ViewerZoom: Boolean read FViewerZoom write FViewerZoom default True;
    /// <summary>Number of items in virtual mode. If greater than 0, items are supplied by OnGetItem instead of the
/// collection.</summary>
    property VirtualCount: Integer read FVirtualCount write SetVirtualCount default 0;

    /// <summary>Event that supplies an item per index in virtual mode.</summary>
    property OnGetItem: TThumbGetItemEvent read FOnGetItem write FOnGetItem;
    /// <summary>Event that supplies the thumbnail bytes of a tsData item (called on the main thread).</summary>
    property OnGetThumbnailData: TThumbDataEvent read FOnGetThumbnailData write FOnGetThumbnailData;
    /// <summary>A chance to draw over a cell — for putting badges and marks.</summary>
    /// <remarks>Warning: see <see cref="TThumbOverlayEvent"/> for details.</remarks>
    property OnDrawItemOverlay: TThumbOverlayEvent read FOnDrawItemOverlay
      write FOnDrawItemOverlay;
    /// <summary>Occurs after a check state changes. When changed all at once with <c>CheckAll</c>, AIndex is
/// -1.</summary>
    property OnCheckChange: TThumbItemEvent read FOnCheckChange write FOnCheckChange;
    /// <summary>Occurs when an item is clicked once (after the selection changed).</summary>
    /// <remarks>Opening is double-click or Enter, so put it in <see cref="OnItemDblClick"/> — opening here would
    ///   open just by passing with the arrow keys.</remarks>
    property OnItemClick: TThumbItemEvent read FOnItemClick write FOnItemClick;
    /// <summary>Occurs after the user moves an item by dragging. The argument is the position it was dropped
/// at.</summary>
    property OnItemMoved: TThumbItemEvent read FOnItemMoved write FOnItemMoved;
    /// <summary>Item double-click/Enter activation event.</summary>
    property OnItemDblClick: TThumbItemEvent read FOnItemDblClick write FOnItemDblClick;
    /// <summary>Occurs when the selection set changes.</summary>
    property OnSelectionChange: TNotifyEvent read FOnSelectionChange write FOnSelectionChange;

    property Align;
    property Anchors;
    property Constraints;
    property Enabled;
    property Font;
    property ParentFont;
    property PopupMenu;
    property ShowHint;
    property TabOrder;
    property TabStop default True;
    property Visible;
  end;

const
  /// <summary>Extensions lumiimage decodes, used for directory scanning and detection (lowercase, separated by
/// semicolons).</summary>
  THUMB_EXTENSIONS = 'jpg;jpeg;png;bmp;tga;gif;webp;tiff;tif;avif;svg';

  /// <summary>
  ///   Number of bytes to read from the start of a file when looking for the embedded thumbnail. EXIF APP1 is in
  ///   the file header, so this much is enough, and if absent it falls back to scaling the original, so nothing is
  ///   lost.
  /// </summary>
  CThumbExifProbeBytes = 256 * 1024;

/// <summary>
///   Extracts the EXIF embedded thumbnail (JPEGInterchangeFormat of IFD1) from JPEG bytes.
/// </summary>
/// <remarks>
///   Very cheap, since it scans only the header without decoding the whole original. Camera and phone photos
///   usually carry it, and files saved again by an editor may not — if absent it returns False, so the caller can
///   fall back to scaling the original.
///
///   EXIF is a TIFF structure inside the APP1 marker (FFE1). It reads IFD0 and then looks for tags $0201 (offset)
///   and $0202 (length) in the following IFD1 (thumbnail directory). The offset is relative to the TIFF header.
/// </remarks>
/// <param name="AJpeg">JPEG original bytes (the leading part is enough — APP1 is in the file header).</param>
/// <param name="AThumb">If found, receives JPEG bytes that are complete on their own.</param>
/// <returns>True if an embedded thumbnail was found.</returns>
function ExtractJpegThumbnail(const AJpeg: TBytes; out AThumb: TBytes): Boolean;

resourcestring
  SThumbViewDecodeFailedFormat = '썸네일 디코드 실패: %s (%s: %s)';
  SThumbViewDirScanFailedFormat = '폴더 스캔 실패: %s (%s: %s)';

implementation

{$REGION 'uses'}
uses
  System.Math,
  System.SyncObjs,
  System.IOUtils,
  Winapi.Windows,
  Winapi.ActiveX,
  Vcl.Image,
  Vcl.Image.Types,
  Vcl.ImageBox,
  Vcl.Style,
  Vcl.Themes,
  Vcl.UIAutomation,   { UIA_SelectionItem_ElementSelectedEventId }
  System.Log,
  System.Lang;
{$ENDREGION}

type
  /// <summary>워커에 전달하는 디코드 요청.</summary>
  TThumbRequest = record
    Key: string;
    Gen: Integer;
    IsFile: Boolean;
    Path: string;
    Data: TBytes;
    BoxW: Integer;
    BoxH: Integer;
    Mode: TThumbnailMode;
  end;

  /// <summary>디코드 결과를 메인 스레드에 전달하는 콜백 타입.</summary>
  TThumbResultProc = reference to procedure(const AResult: TThumbResult);

  /// <summary>생존 토큰 구현.</summary>
  /// <summary>
  ///   워커 풀이 공유하는 LIFO 디코드 요청 큐. 락으로 보호되며 작업/정지 이벤트로 대기 중인
  ///   워커를 깨웁니다. 최근(가시) 요청을 먼저 처리하기 위해 LIFO(맨 뒤에서 꺼냄)로 동작합니다.
  /// </summary>
  TThumbQueue = class
  strict private
    FItems: TList<TThumbRequest>;
    FLock: TCriticalSection;
    FSignal: TEvent;
    FStop: TEvent;
  public
    constructor Create;
    destructor Destroy; override;
    procedure Clear;
    function  Pop(out ARequest: TThumbRequest): Boolean;
    /// <summary>요청을 넣는다. 줄이 넘쳐 버린 오래된 요청의 열쇠를 돌려준다(없으면 빈 배열).</summary>
    function  Push(const ARequest: TThumbRequest): TArray<string>;
    procedure SignalStop;
  end;

  /// <summary>
  ///   썸네일 디코드 워커 스레드. 공유 LIFO 큐(<c>TThumbQueue</c>)에서 요청을 꺼내 디코드하고,
  ///   완료 시 <c>TThread.Queue</c> 로 메인 스레드에 결과를 게시합니다(생존 토큰으로 UAF 차단).
  ///   여러 인스턴스가 하나의 큐를 공유해 워커 풀을 구성합니다.
  /// </summary>
  TThumbLoadThread = class(TThread)
  private
    FLive: IAliveToken;
    FOnResult: TThumbResultProc;
    FQueue: TThumbQueue;
    procedure ProcessRequest(const ARequest: TThumbRequest);
  protected
    procedure Execute; override;
  public
    constructor Create(const AQueue: TThumbQueue; const ALive: IAliveToken; const AOnResult: TThumbResultProc);
  end;

{$REGION '디코드 헬퍼'}

{ straight alpha → premultiplied 인플레이스 변환 (D2D1_ALPHA_MODE_PREMULTIPLIED 요건). }
procedure ThumbPremultiplyBgra(var ABgra: TBytes; APixelCount: Integer);
begin
  for var I := 0 to APixelCount - 1 do
  begin
    var LBase := I * 4;
    var LA := ABgra[LBase + 3];
    if LA < 255 then
    begin
      ABgra[LBase + 0] := Byte(Integer(ABgra[LBase + 0]) * LA div 255);
      ABgra[LBase + 1] := Byte(Integer(ABgra[LBase + 1]) * LA div 255);
      ABgra[LBase + 2] := Byte(Integer(ABgra[LBase + 2]) * LA div 255);
    end;
  end;
end;

{ 원본 크기를 박스 안에 aspect-fit(업스케일 금지)으로 맞춘 크기를 산출한다. }
procedure ThumbComputeFit(ASrcW, ASrcH, ABoxW, ABoxH: Integer; out AW, AH: Integer);
begin
  if (ASrcW <= 0) or (ASrcH <= 0) then
  begin
    AW := ABoxW;
    AH := ABoxH;
    Exit;
  end;

  var LScale := Min(ABoxW / ASrcW, ABoxH / ASrcH);
  if LScale > 1.0 then
  begin
    LScale := 1.0;   // 업스케일 금지
  end;

  AW := Max(1, Round(ASrcW * LScale));
  AH := Max(1, Round(ASrcH * LScale));
end;

{ IImage 를 BGRA8 premultiplied 버퍼로 추출한다(AFitW/H>0 이면 맞춤 리사이즈).
  이미지 데이터는 Vcl.Image.TImageData. }
function ThumbExtractBgra(const AImg: IImage; AFitW, AFitH: Integer; out ABgra: TBytes;
  out AW, AH: Integer): Boolean;
begin
  Result := False;
  ABgra := nil;
  AW := 0;
  AH := 0;
  if (AImg = nil) or AImg.IsEmpty then
  begin
    Exit;
  end;

  if (AFitW > 0) and (AFitH > 0) then
  begin
    AImg.Resize(AFitW, AFitH);
  end;

  AImg.ConvertTo(pfBGRA8);
  var LLock := AImg.Lock;
  try
    AW := LLock.Width;
    AH := LLock.Height;
    SetLength(ABgra, AW * AH * 4);
    for var Y := 0 to AH - 1 do
    begin
      Move((LLock.Pixels + NativeInt(Y) * NativeInt(LLock.Stride))^, ABgra[Y * AW * 4], AW * 4);
    end;
  finally
    AImg.Unlock;
  end;

  ThumbPremultiplyBgra(ABgra, AW * AH);
  Result := AW > 0;
end;

{ 디코드 요청을 처리해 결과 레코드를 만든다. 워커 스레드/메인 스레드 양쪽에서 안전
  (lumiimage 는 스레드-로컬 안전, D2D 를 건드리지 않는 순수 CPU 경로). }
function ExtractJpegThumbnail(const AJpeg: TBytes; out AThumb: TBytes): Boolean;

  { TIFF 는 바이트 순서가 파일마다 다르다(II=리틀, MM=빅). 한 곳에서 흡수한다. }
  function ReadU16(const ABuf: TBytes; AOfs: Integer; ALittle: Boolean): Integer;
  begin
    if (AOfs < 0) or (AOfs + 1 > High(ABuf)) then
    begin
      Exit(-1);
    end;

    if ALittle then
    begin
      Result := ABuf[AOfs] or (ABuf[AOfs + 1] shl 8);
    end
    else
    begin
      Result := (ABuf[AOfs] shl 8) or ABuf[AOfs + 1];
    end;
  end;

  function ReadU32(const ABuf: TBytes; AOfs: Integer; ALittle: Boolean): Int64;
  begin
    if (AOfs < 0) or (AOfs + 3 > High(ABuf)) then
    begin
      Exit(-1);
    end;

    if ALittle then
    begin
      Result := ABuf[AOfs] or (ABuf[AOfs + 1] shl 8) or (ABuf[AOfs + 2] shl 16) or
        (Int64(ABuf[AOfs + 3]) shl 24);
    end
    else
    begin
      Result := (Int64(ABuf[AOfs]) shl 24) or (ABuf[AOfs + 1] shl 16) or
        (ABuf[AOfs + 2] shl 8) or ABuf[AOfs + 3];
    end;
  end;

begin
  Result := False;
  AThumb := nil;

  var LLen := Length(AJpeg);
  if (LLen < 4) or (AJpeg[0] <> $FF) or (AJpeg[1] <> $D8) then
  begin
    Exit;   { SOI 가 아니면 JPEG 이 아니다 }
  end;

  { APP1(FFE1) 세그먼트를 찾는다 — 마커 체인을 따라간다. }
  var LPos := 2;
  var LTiff := -1;
  while LPos + 4 < LLen do
  begin
    if AJpeg[LPos] <> $FF then
    begin
      Break;   { 마커 체인이 깨졌다 }
    end;

    var LMarker := AJpeg[LPos + 1];
    if LMarker in [$D8, $D9, $DA] then
    begin
      Break;   { 스캔 데이터 시작 — 더 볼 것이 없다 }
    end;

    var LSegLen := (AJpeg[LPos + 2] shl 8) or AJpeg[LPos + 3];
    if LSegLen < 2 then
    begin
      Break;
    end;

    if (LMarker = $E1) and (LPos + 10 < LLen) and
       (AJpeg[LPos + 4] = Ord('E')) and (AJpeg[LPos + 5] = Ord('x')) and
       (AJpeg[LPos + 6] = Ord('i')) and (AJpeg[LPos + 7] = Ord('f')) then
    begin
      LTiff := LPos + 10;   { 'Exif' + NUL 2바이트 뒤가 TIFF 헤더 }
      Break;
    end;

    Inc(LPos, 2 + LSegLen);
  end;

  if (LTiff < 0) or (LTiff + 8 > LLen) then
  begin
    Exit;
  end;

  var LLittle := (AJpeg[LTiff] = Ord('I')) and (AJpeg[LTiff + 1] = Ord('I'));
  if not LLittle and not ((AJpeg[LTiff] = Ord('M')) and (AJpeg[LTiff + 1] = Ord('M'))) then
  begin
    Exit;
  end;

  var LIfd0 := ReadU32(AJpeg, LTiff + 4, LLittle);
  if (LIfd0 <= 0) or (LTiff + LIfd0 + 2 > LLen) then
  begin
    Exit;
  end;

  { IFD0 의 항목 수를 읽고 그 끝에서 IFD1 오프셋을 얻는다(항목 하나는 12바이트). }
  var LCount0 := ReadU16(AJpeg, LTiff + LIfd0, LLittle);
  if LCount0 < 0 then
  begin
    Exit;
  end;

  var LIfd1 := ReadU32(AJpeg, LTiff + LIfd0 + 2 + LCount0 * 12, LLittle);
  if (LIfd1 <= 0) or (LTiff + LIfd1 + 2 > LLen) then
  begin
    Exit;   { 썸네일 디렉터리가 없다 }
  end;

  var LCount1 := ReadU16(AJpeg, LTiff + LIfd1, LLittle);
  if LCount1 <= 0 then
  begin
    Exit;
  end;

  var LThumbOfs: Int64 := -1;
  var LThumbLen: Int64 := -1;

  for var I := 0 to LCount1 - 1 do
  begin
    var LEntry := LTiff + LIfd1 + 2 + I * 12;
    var LTag := ReadU16(AJpeg, LEntry, LLittle);
    if LTag < 0 then
    begin
      Break;
    end;

    { 값이 4바이트 이하면 항목 안에 직접 들어 있다 — $0201/$0202 는 LONG 이라 항상 그렇다. }
    if LTag = $0201 then
    begin
      LThumbOfs := ReadU32(AJpeg, LEntry + 8, LLittle);
    end
    else
    if LTag = $0202 then
    begin
      LThumbLen := ReadU32(AJpeg, LEntry + 8, LLittle);
    end;
  end;

  if (LThumbOfs <= 0) or (LThumbLen <= 0) then
  begin
    Exit;
  end;

  var LStart := LTiff + LThumbOfs;
  if LStart + LThumbLen > LLen then
  begin
    Exit;   { 잘린 파일 — 앞부분만 읽어 온 경우가 여기로 온다 }
  end;

  SetLength(AThumb, LThumbLen);
  Move(AJpeg[LStart], AThumb[0], LThumbLen);

  { 꺼낸 것이 정말 JPEG 인지 확인 — 아니면 호출측이 디코더에 쓰레기를 먹인다. }
  Result := (LThumbLen > 4) and (AThumb[0] = $FF) and (AThumb[1] = $D8);
  if not Result then
  begin
    AThumb := nil;
  end;
end;

function DecodeThumbRequest(const ARequest: TThumbRequest): TThumbResult;
begin
  Result := Default(TThumbResult);
  Result.Key := ARequest.Key;
  Result.Gen := ARequest.Gen;
  Result.Buffer.Failed := True;   // 기본 실패 — 성공 시 갱신

  var LImg: IImage := nil;
  try
    { ① 내장 썸네일 — 원본 디코드보다 훨씬 싸다. 파일이면 앞부분만 읽어 EXIF 를 훑는다
      (APP1 은 파일 머리에 있다). }
    if ARequest.Mode <> tnmResize then
    begin
      var LHead: TBytes := nil;
      if ARequest.IsFile then
      begin
        try
          var LStream := TFileStream.Create(ARequest.Path, fmOpenRead or fmShareDenyNone);
          try
            var LReadLen := Min(CThumbExifProbeBytes, LStream.Size);
            if LReadLen > 0 then
            begin
              SetLength(LHead, LReadLen);
              LStream.ReadBuffer(LHead[0], LReadLen);
            end;
          finally
            LStream.Free;
          end;
        except
          LHead := nil;   { 읽기 실패는 아래 원본 경로로 되돌아간다 }
        end;
      end
      else
      begin
        LHead := ARequest.Data;
      end;

      var LEmbedded: TBytes;
      if (Length(LHead) > 0) and ExtractJpegThumbnail(LHead, LEmbedded) then
      begin
        LImg := Vcl.Image.TImageData.FromBytes(LEmbedded);
      end;

      if ((LImg = nil) or LImg.IsEmpty) and (ARequest.Mode = tnmEmbeddedOnly) then
      begin
        Exit;   { 내장 전용 — 없으면 빈 셀로 둔다(대량 폴더를 빠르게 훑는 용도) }
      end;
    end;

    { ② 원본 디코드 — 내장 썸네일이 없거나 tnmResize 인 경우. }
    if (LImg = nil) or LImg.IsEmpty then
    begin
      if ARequest.IsFile then
      begin
        LImg := Vcl.Image.TImageData.FromFile(ARequest.Path);
      end
      else
      begin
        if Length(ARequest.Data) = 0 then
        begin
          Exit;
        end;

        LImg := Vcl.Image.TImageData.FromBytes(ARequest.Data);
      end;
    end;

    if (LImg = nil) or LImg.IsEmpty then
    begin
      Exit;
    end;

    var LFitW := 0;
    var LFitH := 0;
    ThumbComputeFit(LImg.Width, LImg.Height, ARequest.BoxW, ARequest.BoxH, LFitW, LFitH);

    if ThumbExtractBgra(LImg, LFitW, LFitH, Result.Buffer.Bgra,
      Result.Buffer.Width, Result.Buffer.Height) then
    begin
      Result.Buffer.Failed := False;
    end;
  except
    on E: Exception do
    begin
      // 디코드 실패는 플레이스홀더로 남긴다(실패 캐시 → 재요청 차단). 원인만 기록.
      TLog.Instance.Warn(SRes(@SThumbViewDecodeFailedFormat, [ARequest.Key, E.ClassName, E.Message]), 'ThumbView');
      Result.Buffer := Default(TThumbBuffer);
      Result.Buffer.Failed := True;
    end;
  end;
end;
{$ENDREGION}

{$REGION 'TThumbQueue'}

constructor TThumbQueue.Create;
begin
  inherited Create;
  FItems := TList<TThumbRequest>.Create;
  FLock := TCriticalSection.Create;
  FSignal := TEvent.Create(nil, False, False, '');   // auto-reset — 작업 신호
  FStop := TEvent.Create(nil, True, False, '');       // manual-reset — 종료 신호
end;

destructor TThumbQueue.Destroy;
begin
  FreeAndNil(FItems);
  FreeAndNil(FStop);
  FreeAndNil(FSignal);
  FreeAndNil(FLock);
  inherited;
end;

procedure TThumbQueue.Clear;
begin
  FLock.Enter;
  try
    FItems.Clear;
  finally
    FLock.Leave;
  end;
end;

function TThumbQueue.Pop(out ARequest: TThumbRequest): Boolean;
begin
  while True do
  begin
    FLock.Enter;
    try
      if FItems.Count > 0 then
      begin
        ARequest := FItems.Last;   // LIFO — 최근(가시) 요청 우선
        FItems.Delete(FItems.Count - 1);
        Exit(True);
      end;
    finally
      FLock.Leave;
    end;

    { 빈 큐 — 작업(FSignal) 또는 종료(FStop) 신호 대기. }
    var LHandles: array[0..1] of THandle;
    LHandles[0] := FSignal.Handle;
    LHandles[1] := FStop.Handle;
    var LWait := WaitForMultipleObjects(2, @LHandles[0], False, INFINITE);
    if LWait = WAIT_OBJECT_0 + 1 then
    begin
      Exit(False);   // 종료 신호
    end;
  end;
end;

function TThumbQueue.Push(const ARequest: TThumbRequest): TArray<string>;
const
  MAX_WAITING = 192;
begin
  { 주의: 기다리는 요청에 상한을 둔다. 빠르게 훑어 내려가면 지나간 화면의 요청이 전부 줄에 남아, 멈춘 뒤에도
    워커가 보이지 않는 그림을 끝까지 풀고 캐시가 그것으로 찬다. 넘치면 가장 오래된 것(이미 화면 밖)을 버리고
    그 열쇠를 돌려준다 — 받은 쪽이 「요청 중」 표시를 풀어야 다시 보일 때 새로 청할 수 있다. }
  Result := nil;
  FLock.Enter;
  try
    FItems.Add(ARequest);

    if FItems.Count > MAX_WAITING then
    begin
      var LDrop := FItems.Count - MAX_WAITING;
      SetLength(Result, LDrop);
      for var I := 0 to LDrop - 1 do
      begin
        Result[I] := FItems[I].Key;
      end;

      FItems.DeleteRange(0, LDrop);
    end;
  finally
    FLock.Leave;
  end;

  FSignal.SetEvent;   // 대기 중 워커 하나를 깨움
end;

procedure TThumbQueue.SignalStop;
begin
  FStop.SetEvent;   // manual-reset — 대기 중 모든 워커가 동시에 기상
end;
{$ENDREGION}

{$REGION 'TThumbLoadThread'}

constructor TThumbLoadThread.Create(const AQueue: TThumbQueue; const ALive: IAliveToken;
  const AOnResult: TThumbResultProc);
begin
  { 주의: 생성자 안에서 Start 를 부르면 안 된다.
    TThread.AfterConstruction 이 FCreateSuspended=False 를 보고 InternalStart(True) 로
    <b>한 번 더</b> 시작하는데, 이미 재개된 스레드라 ResumeThread 가 0 을 돌려주고
    EThread('Cannot call Start on a running or suspended thread') 가 난다.
    실제로 이 예외 때문에 Vcl.ThumbView 데모 프레임이 통째로 생성 실패했다.

    Create(False) 가 정답이다 — OS 스레드는 어차피 CREATE_SUSPENDED 로 만들어지고
    재개는 AfterConstruction 이 하므로, <b>생성자 본문이 끝난 뒤에</b> Execute 가 시작된다.
    즉 아래 필드 초기화가 워커보다 먼저 끝나는 것이 보장된다. }
  inherited Create(False);
  FreeOnTerminate := False;
  FQueue := AQueue;
  FLive := ALive;
  FOnResult := AOnResult;
end;

procedure TThumbLoadThread.Execute;
begin
  { the decoder is WIC's, a COM object: this thread in the multithreaded apartment }
  var ComReady := Succeeded(CoInitializeEx(nil, COINIT_MULTITHREADED));
  try
    while not Terminated do
    begin
      var LReq := Default(TThumbRequest);
      if not FQueue.Pop(LReq) then
      begin
        Break;   // 종료 신호
      end;

      if Terminated then
      begin
        Break;
      end;

      ProcessRequest(LReq);
    end;
  finally
    if ComReady then
      CoUninitialize;
  end;
end;

procedure TThumbLoadThread.ProcessRequest(const ARequest: TThumbRequest);
var
  LLive: IAliveToken;
  LProc: TThumbResultProc;
  LResult: TThumbResult;
begin
  LResult := DecodeThumbRequest(ARequest);   // 내부에서 모든 예외를 잡아 Failed 로 표시

  { 클로저 캡처 변수는 var 블록 지역 변수로 복사(인라인 변수 캡처 금지). }
  LLive := FLive;
  LProc := FOnResult;
  if not Assigned(LProc) then
  begin
    Exit;
  end;

  TThread.Queue(nil,
    procedure
    begin
      // 컨트롤이 살아있을 때만 결과 반영 — 소멸했으면 무시(UAF 방지).
      if LLive.Alive then
      begin
        LProc(LResult);
      end;
    end);
end;
{$ENDREGION}

{$REGION 'TThumbView.TIndexSet'}
constructor TThumbView.TIndexSet.Create;
begin
  inherited Create;
  FList := TList<Integer>.Create;
  FSet := TDictionary<Integer, Boolean>.Create;
end;

destructor TThumbView.TIndexSet.Destroy;
begin
  FreeAndNil(FSet);
  FreeAndNil(FList);
  inherited;
end;

procedure TThumbView.TIndexSet.Add(AIndex: Integer);
begin
  if FSet.ContainsKey(AIndex) then
  begin
    Exit;
  end;

  FSet.Add(AIndex, True);
  FList.Add(AIndex);
end;

procedure TThumbView.TIndexSet.Clear;
begin
  FSet.Clear;
  FList.Clear;
end;

function TThumbView.TIndexSet.Contains(AIndex: Integer): Boolean;
begin
  Result := FSet.ContainsKey(AIndex);
end;

function TThumbView.TIndexSet.Count: Integer;
begin
  Result := FList.Count;
end;

function TThumbView.TIndexSet.Remove(AIndex: Integer): Boolean;
begin
  Result := FSet.ContainsKey(AIndex);
  if not Result then
  begin
    Exit;
  end;

  FSet.Remove(AIndex);
  FList.Remove(AIndex);   // 선형이지만 사용자가 하나를 풀 때만 온다
end;

function TThumbView.TIndexSet.ToArray: TArray<Integer>;
begin
  Result := FList.ToArray;
end;
{$ENDREGION}

{$REGION 'TThumbView'}

constructor TThumbView.Create(AOwner: TComponent);
begin
  inherited;

  ControlStyle := ControlStyle + [csOpaque];

  FItems := TList<TThumbItem>.Create;
  FCache := TDictionary<string, TThumbBuffer>.Create;
  FBitmapCache := TDictionary<string, ID2D1Bitmap>.Create;
  FCacheLruMap := TObjectDictionary<string, TLruNode>.Create([doOwnsValues]);
  FPending := TDictionary<string, Boolean>.Create;
  FSelection := TIndexSet.Create;
  FChecked := TIndexSet.Create;
  FAllowDragReorder := False;
  FShowCheckBoxes := False;
  FDragIndex := -1;
  FDropIndex := -1;
  FIsDragging := False;

  FThumbWidth := 128;
  FThumbHeight := 128;
  FSpacing := 8;
  FPadding := 12;
  FCaptionHeight := 20;
  FFitMode := tfmFit;
  FSubCaptionHeight := 0;
  FThumbnailMode := tnmResize;
  FShowCaptions := True;
  FMultiSelect := True;
  FAsyncLoading := True;
  FVirtualCount := 0;
  FSelectedIndex := -1;
  FSelectionAnchor := -1;
  FHoverIndex := -1;
  FCacheGen := 0;
  FMaxCachedThumbs := 600;
  FThreadCount := 0;
  FSelectionColor := clDefault;
  FHighlightColor := clDefault;
  FHighlightBgColor := clDefault;
  FHoverColor := clDefault;
  FViewerOnDblClick := True;
  FViewerZoom := True;
  FMarqueeActive := False;
  FMarqueeAdditive := False;
  FPrefetchRows := 2;
  FLastDeviceGen := 0;

  TabStop := True;
  Width := 400;
  Height := 300;

  FLive := TAsync.NewAliveToken;

  { 워커 풀 — ThreadCount=0 이면 CPU 코어-1(최대 8)로 자동 결정. 모든 워커가 하나의 공유
    LIFO 큐를 소비하고, 결과는 Alive-token 가드된 TThread.Queue 로 메인 스레드에 게시한다. }
  var LQueue := TThumbQueue.Create;
  FQueue := LQueue;

  var LThreads := FThreadCount;
  if LThreads <= 0 then
  begin
    LThreads := Max(1, Integer(TThread.ProcessorCount) - 1);
  end;

  if LThreads > 8 then
  begin
    LThreads := 8;
  end;

  FWorkers := TObjectList<TThread>.Create(True);
  for var I := 0 to LThreads - 1 do
  begin
    FWorkers.Add(TThumbLoadThread.Create(LQueue, FLive, HandleThumbResult));
  end;
end;

destructor TThumbView.Destroy;
begin
  { 소멸 표시 — 이후 메인 큐에 남은 워커 콜백이 이 컨트롤을 건드리지 않게 한다. }
  if Assigned(FLive) then
  begin
    FLive.Alive := False;
  end;

  { 워커 풀 종료(정지 신호 + Terminate + WaitFor) 후 큐 해제. }
  StopWorkers;
  FLive := nil;

  FreeAndNil(FSelection);
  FreeAndNil(FChecked);
  FreeAndNil(FPending);
  FreeAndNil(FCacheLruMap);
  FreeAndNil(FBitmapCache);
  FreeAndNil(FCache);
  FreeAndNil(FItems);

  inherited;
end;

function TThumbView.CaptionHeightPx: Integer;
begin
  if FShowCaptions then
  begin
    Result := MulDiv(FCaptionHeight, CurrentPPI, 96);
    if FSubCaptionHeight > 0 then
    begin
      Inc(Result, MulDiv(FSubCaptionHeight, CurrentPPI, 96));
    end;
  end
  else
  begin
    Result := 0;
  end;
end;

function TThumbView.CellImageContentRect(AIndex: Integer): TRect;
begin
  var LCols := ColumnsForWidth(ClientWidth);
  if LCols < 1 then
  begin
    LCols := 1;
  end;

  var LRow := AIndex div LCols;
  var LCol := AIndex mod LCols;
  var LX := PaddingPx + LCol * (CellImageWidthPx + SpacingPx);
  var LY := PaddingPx + LRow * (CellFullHeightPx + SpacingPx);
  Result := Rect(LX, LY, LX + CellImageWidthPx, LY + CellImageHeightPx);
end;

function TThumbView.CellFullHeightPx: Integer;
begin
  Result := CellImageHeightPx + CaptionHeightPx;
end;

function TThumbView.CellImageHeightPx: Integer;
begin
  Result := Max(1, MulDiv(FThumbHeight, CurrentPPI, 96));
end;

function TThumbView.CellImageWidthPx: Integer;
begin
  Result := Max(1, MulDiv(FThumbWidth, CurrentPPI, 96));
end;

procedure TThumbView.ChangeScale(M, D: Integer; isDpiChange: Boolean);
begin
  inherited;

  { DPI 변경으로 썸네일의 물리 목표 크기가 달라지므로 캐시를 비워 재생성한다. }
  ClearCaches;
  UpdateContentSize;
  Invalidate;
end;

procedure TThumbView.ClearCaches;
begin
  Inc(FCacheGen);   // 진행 중 워커 결과(구세대)를 무효화
  FCache.Clear;
  FBitmapCache.Clear;
  FCacheLruMap.Clear;
  FCacheLruHead := nil;
  FCacheLruTail := nil;
  FPending.Clear;

  if Assigned(FQueue) then
  begin
    TThumbQueue(FQueue).Clear;
  end;
end;

procedure TThumbView.CMMouseLeave(var AMsg: TMessage);
begin
  inherited;

  if FHoverIndex >= 0 then
  begin
    FHoverIndex := -1;
    ChangeHotPart(NO_PART);
    Invalidate;
  end;
end;

function TThumbView.ColumnsForWidth(AWidth: Integer): Integer;
begin
  var LCellW := CellImageWidthPx;
  var LGap := SpacingPx;
  var LAvail := AWidth - 2 * PaddingPx;
  if (LCellW <= 0) or (LAvail < LCellW) then
  begin
    Exit(1);
  end;

  Result := Max(1, (LAvail + LGap) div (LCellW + LGap));
end;

function TThumbView.ContentHeightFor(AWidth: Integer): Integer;
begin
  var LCount := GetCount;
  if LCount = 0 then
  begin
    Exit(0);
  end;

  var LCols := ColumnsForWidth(AWidth);
  var LRows := (LCount + LCols - 1) div LCols;
  Result := 2 * PaddingPx + LRows * CellFullHeightPx + (LRows - 1) * SpacingPx;
end;

procedure TThumbView.DblClick;
begin
  inherited;

  var LPt := DblClickPos;
  var LIndex := ItemAtPos(LPt.X, LPt.Y);
  if LIndex >= 0 then
  begin
    DoItemActivate(LIndex);
  end;
end;

procedure TThumbView.DoItemActivate(AIndex: Integer);
begin
  if (AIndex < 0) or (AIndex >= GetCount) then
  begin
    Exit;
  end;

  { 익명/이벤트 필드는 지역 복사 후 호출 — 실행 중 자기해제(UAF) 방지. }
  var LHandler := FOnItemDblClick;
  if Assigned(LHandler) then
  begin
    LHandler(Self, AIndex);
  end;

  { 내장 이미지 뷰어(Vcl.ImageBox 의 TImageOverlay 재사용). }
  if FViewerOnDblClick then
  begin
    OpenViewer(AIndex);
  end;
end;

procedure TThumbView.DoSelectionChange;
begin
  { 주의: 선택이 바뀐 것을 보조기술에 알린다 — 올리지 않으면 이전 항목을 계속 읽는다. }
  NotifyUIAEvent(UIA_SelectionItem_ElementSelectedEventId);

  Invalidate;

  var LHandler := FOnSelectionChange;
  if Assigned(LHandler) then
  begin
    LHandler(Self);
  end;
end;

function TThumbView.EnsureBitmap(const AKey: string; const ABuffer: TThumbBuffer): ID2D1Bitmap;
begin
  if FBitmapCache.TryGetValue(AKey, Result) then
  begin
    Exit;
  end;

  Result := nil;
  if (ABuffer.Width <= 0) or (ABuffer.Height <= 0) or (Length(ABuffer.Bgra) = 0) then
  begin
    Exit;
  end;

  { CreateBitmap 이 픽셀을 내부로 복사하므로 버퍼는 이후 재사용/해제해도 안전. }
  Result := D2D.CreateBitmapFromBuffer(PCardinal(@ABuffer.Bgra[0]), ABuffer.Width, ABuffer.Height);
  if Result <> nil then
  begin
    FBitmapCache.Add(AKey, Result);
  end;
end;

procedure TThumbView.EnsureVisible(AIndex: Integer);
begin
  if (AIndex < 0) or (AIndex >= GetCount) then
  begin
    Exit;
  end;

  var LCols := ColumnsForWidth(ClientWidth);
  var LRow := AIndex div LCols;
  var LTop := PaddingPx + LRow * (CellFullHeightPx + SpacingPx);
  var LBottom := LTop + CellFullHeightPx;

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

procedure TThumbView.EvictIfNeeded;
begin
  if FCacheLruMap.Count <= FMaxCachedThumbs then
  begin
    Exit;
  end;

  { LRU 축출 — 단, 현재 화면에 보이는 셀의 키는 축출에서 제외한다. MaxCachedThumbs 가
    가시 셀 수보다 작아도 Paint↔RequestThumb 가 서로의 썸네일을 계속 축출하는 재디코딩
    순환(thrash)을 막는다. 보호 대상이 많으면 캐시가 일시적으로 상한을 초과할 수 있다.
    주의: TCache(core)를 쓰지 않는 까닭이 이 보호다 — 그쪽은 상한을 넘는 순간 스스로 축출해
    「보이는 것은 남긴다」를 끼워 넣을 자리가 없다. }
  var LVisible := VisibleKeySet;
  try
    var LNode := FCacheLruHead;
    while Assigned(LNode) and (FCacheLruMap.Count > FMaxCachedThumbs) do
    begin
      var LNext := LNode.Next;
      if Assigned(LVisible) and LVisible.ContainsKey(LNode.Key) then
      begin
        LNode := LNext;   // 보호 대상 — 다음으로 오래된 항목 검사
        Continue;
      end;

      var LKey := LNode.Key;
      UnlinkLru(LNode);
      FCacheLruMap.Remove(LKey);   // 마디를 해제한다(doOwnsValues)
      FCache.Remove(LKey);
      FBitmapCache.Remove(LKey);
      LNode := LNext;
    end;
  finally
    LVisible.Free;
  end;
end;

function TThumbView.GetCount: Integer;
begin
  if FVirtualCount > 0 then
  begin
    Result := FVirtualCount;
  end
  else
  begin
    Result := FItems.Count;
  end;
end;

function TThumbView.GetSelection: TArray<Integer>;
begin
  Result := FSelection.ToArray;
  TArray.Sort<Integer>(Result);
end;

function TThumbView.GetThumbItem(AIndex: Integer): TThumbItem;
begin
  Result := Default(TThumbItem);

  if FVirtualCount > 0 then
  begin
    if (AIndex >= 0) and (AIndex < FVirtualCount) and Assigned(FOnGetItem) then
    begin
      FOnGetItem(Self, AIndex, Result);
    end;

    Exit;
  end;

  if (AIndex >= 0) and (AIndex < FItems.Count) then
  begin
    Result := FItems[AIndex];
  end;
end;

procedure TThumbView.HandleThumbResult(const AResult: TThumbResult);
begin
  if csDestroying in ComponentState then
  begin
    Exit;
  end;

  FPending.Remove(AResult.Key);

  { 크기/세대가 바뀌었으면(썸네일 크기 변경 등) 폐기 — 재요청은 다음 가시 시점에 일어난다. }
  if AResult.Gen <> FCacheGen then
  begin
    Exit;
  end;

  StoreCache(AResult.Key, AResult.Buffer);
  Invalidate;
end;

function TThumbView.CanDragReorder: Boolean;
begin
  { 주의: 가상 모드에서는 컨트롤이 항목을 들고 있지 않아 옮길 대상이 없다. }
  Result := FAllowDragReorder and (FVirtualCount = 0) and (FItems.Count > 1);
end;

function TThumbView.CheckBoxRect(AIndex: Integer): TRect;
begin
  Result := TRect.Empty;

  if not FShowCheckBoxes or (AIndex < 0) or (AIndex >= GetCount) then
  begin
    Exit;
  end;

  { 주의: CellImageContentRect 는 <b>콘텐츠 좌표</b>다(스크롤이 빠져 있지 않다).
    맞히기는 클라이언트 좌표로 들어오므로 여기서 스크롤을 뺀다 — 안 빼면 스크롤한
    뒤 상자가 눈에 보이는 자리와 다른 곳에서 눌린다. }
  var LCell := CellImageContentRect(AIndex);
  if LCell.IsEmpty then
  begin
    Exit;
  end;

  LCell.Offset(0, -ScrollTop);

  { 96DPI 기준 논리값 — 상자 16, 셀 모서리에서 4 띄운다. }
  var LSize := MulDiv(16, CurrentPPI, 96);
  var LPad := MulDiv(4, CurrentPPI, 96);

  Result := Rect(LCell.Left + LPad, LCell.Top + LPad,
                 LCell.Left + LPad + LSize, LCell.Top + LPad + LSize);
end;

function TThumbView.GetCheckedIndices: TArray<Integer>;
begin
  Result := FChecked.ToArray;
  TArray.Sort<Integer>(Result);
end;

function TThumbView.IsChecked(AIndex: Integer): Boolean;
begin
  Result := FChecked.Contains(AIndex);
end;

procedure TThumbView.SetChecked(AIndex: Integer; AValue: Boolean);
begin
  if (AIndex < 0) or (AIndex >= GetCount) then
  begin
    Exit;
  end;

  if AValue = FChecked.Contains(AIndex) then
  begin
    Exit;
  end;

  if AValue then
  begin
    FChecked.Add(AIndex);
  end
  else
  begin
    FChecked.Remove(AIndex);
  end;

  Invalidate;

  if Assigned(FOnCheckChange) then
  begin
    FOnCheckChange(Self, AIndex);
  end;
end;

procedure TThumbView.ToggleChecked(AIndex: Integer);
begin
  SetChecked(AIndex, not IsChecked(AIndex));
end;

procedure TThumbView.CheckAll(AValue: Boolean);
begin
  FChecked.Clear;

  if AValue then
  begin
    for var I := 0 to GetCount - 1 do
    begin
      FChecked.Add(I);
    end;
  end;

  Invalidate;

  { 주의: 항목마다 쏘지 않는다 — 수천 개를 한 번에 켤 때 이벤트가 그만큼 나면 쓸 수 없다. }
  if Assigned(FOnCheckChange) then
  begin
    FOnCheckChange(Self, -1);
  end;
end;

procedure TThumbView.MoveItem(AFrom, ATo: Integer);
begin
  if FVirtualCount > 0 then
  begin
    Exit;
  end;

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

  FItems.Move(AFrom, ATo);

  { 주의: 선택·체크는 <b>인덱스로</b> 들고 있다 — 항목이 자리를 옮기면 그 목록이 엉뚱한
    항목을 가리키게 된다. 옮긴 것 하나만 선택으로 남기고 체크는 비운다(조용히 어긋난
    상태로 두는 것보다 낫다). }
  FChecked.Clear;
  SelectSingle(ATo);
  Invalidate;
end;

procedure TThumbView.SetShowCheckBoxes(AValue: Boolean);
begin
  if FShowCheckBoxes <> AValue then
  begin
    FShowCheckBoxes := AValue;
    Invalidate;
  end;
end;

function TThumbView.IsSelected(AIndex: Integer): Boolean;
begin
  Result := FSelection.Contains(AIndex);
end;

function TThumbView.ItemAtPos(AX, AY: Integer): Integer;
begin
  Result := -1;

  var LCount := GetCount;
  if LCount = 0 then
  begin
    Exit;
  end;

  var LPad := PaddingPx;
  var LGap := SpacingPx;
  var LCellW := CellImageWidthPx;
  var LFullH := CellFullHeightPx;
  var LContentY := ScrollTop + AY;

  if (AX < LPad) or (LContentY < LPad) then
  begin
    Exit;
  end;

  var LRowStride := LFullH + LGap;
  var LColStride := LCellW + LGap;

  var LRowOff := (LContentY - LPad) mod LRowStride;
  if LRowOff >= LFullH then
  begin
    Exit;   // 세로 간격(gap) 영역
  end;

  var LColOff := (AX - LPad) mod LColStride;
  if LColOff >= LCellW then
  begin
    Exit;   // 가로 간격(gap) 영역
  end;

  var LCols := ColumnsForWidth(ClientWidth);
  var LCol := (AX - LPad) div LColStride;
  if LCol >= LCols then
  begin
    Exit;
  end;

  var LRow := (LContentY - LPad) div LRowStride;
  var LIndex := LRow * LCols + LCol;
  if (LIndex >= 0) and (LIndex < LCount) then
  begin
    Result := LIndex;
  end;
end;

function TThumbView.WantKeyDlgCode: Word;
begin
  Result := inherited WantKeyDlgCode or DLGC_WANTARROWS;
end;

function TThumbView.ArrowKeysMoveSelection: Boolean;
begin
  Result := True;
end;

procedure TThumbView.KeyDown(var AKey: Word; AShift: TShiftState);
begin
  inherited;

  var LCount := GetCount;
  if LCount = 0 then
  begin
    Exit;
  end;

  var LCols := ColumnsForWidth(ClientWidth);
  var LCur := FSelectedIndex;
  if LCur < 0 then
  begin
    LCur := 0;
  end;

  var LNew := LCur;

  case AKey of
    VK_LEFT:
      LNew := Max(0, LCur - 1);
    VK_RIGHT:
      LNew := Min(LCount - 1, LCur + 1);
    VK_UP:
      if LCur - LCols >= 0 then
      begin
        LNew := LCur - LCols;
      end;
    VK_DOWN:
      if LCur + LCols < LCount then
      begin
        LNew := LCur + LCols;
      end;
    VK_HOME:
      LNew := 0;
    VK_END:
      LNew := LCount - 1;
    VK_PRIOR:
      LNew := Max(0, LCur - RowsPerPage * LCols);
    VK_NEXT:
      LNew := Min(LCount - 1, LCur + RowsPerPage * LCols);
    VK_RETURN:
      begin
        if FSelectedIndex >= 0 then
        begin
          DoItemActivate(FSelectedIndex);
        end;

        Exit;
      end;
    Ord('A'):
      begin
        if (ssCtrl in AShift) and FMultiSelect then
        begin
          SelectAll;
        end;

        Exit;
      end;
  else
    Exit;
  end;

  MoveSelection(LNew, AShift);
end;

procedure TThumbView.LoadFromDirectory(const APath: string; ARecursive: Boolean);
begin
  Clear;

  if not TDirectory.Exists(APath) then
  begin
    Exit;   // 경로 없음 — 예외 없이 빈 그리드
  end;

  var LOption := TSearchOption.soTopDirectoryOnly;
  if ARecursive then
  begin
    LOption := TSearchOption.soAllDirectories;
  end;

  try
    var LFiles := TDirectory.GetFiles(APath, '*.*', LOption);
    for var LFile in LFiles do
    begin
      var LExt := TPath.GetExtension(LFile);
      if LExt <> '' then
      begin
        LExt := LExt.Substring(1).ToLower;   // '.JPG' → 'jpg'
      end;

      if (LExt <> '') and (Pos(';' + LExt + ';', ';' + THUMB_EXTENSIONS + ';') > 0) then
      begin
        AddFile(LFile, TPath.GetFileName(LFile));
      end;
    end;
  except
    on E: Exception do
    begin
      TLog.Instance.Warn(SRes(@SThumbViewDirScanFailedFormat, [APath, E.ClassName, E.Message]), 'ThumbView');
    end;
  end;

  UpdateContentSize;
  Invalidate;
end;

procedure TThumbView.MarkFailed(const AKey: string);
begin
  var LBuffer := Default(TThumbBuffer);
  LBuffer.Failed := True;
  StoreCache(AKey, LBuffer);
end;

procedure TThumbView.MouseDown(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer);
begin
  inherited;

  UpdateContentSize;

  { 베이스가 스크롤바 드래그/히트를 소비했으면 선택하지 않는다. }
  if IsScrollDragging or IsScrollBarHit(AX, AY) then
  begin
    Exit;
  end;

  if AButton <> mbLeft then
  begin
    Exit;
  end;

  if CanFocus then
  begin
    SetFocus;
  end;

  var LIndex := ItemAtPos(AX, AY);

  { 체크 상자를 눌렀으면 토글만 하고 선택은 건드리지 않는다 — 체크와 선택은 다른
    개념이라 한 번의 클릭이 둘 다 바꾸면 예측하기 어렵다(형제들과 같은 규칙). }
  if FShowCheckBoxes and (LIndex >= 0) and PtInRect(CheckBoxRect(LIndex), Point(AX, AY)) then
  begin
    ToggleChecked(LIndex);

    Exit;
  end;

  if LIndex < 0 then
  begin
    { 빈 영역 누름. 다중선택이면 마퀴(고무줄) 선택을 시작하고, 아니면 선택을 해제한다. }
    if FMultiSelect then
    begin
      FMarqueeActive := True;
      FMarqueeAdditive := ssCtrl in AShift;
      { 콘텐츠 좌표로 추적(세로 스크롤 무관, 가로 스크롤 없음). }
      FMarqueeAnchor := Point(AX, ScrollTop + AY);
      FMarqueeCur := FMarqueeAnchor;
      MouseCapture := True;

      { 시작 시점 선택 스냅샷 — Ctrl 가산 드래그의 기준. }
      FMarqueeBase := FSelection.ToArray;

      if not FMarqueeAdditive then
      begin
        FSelectedIndex := -1;
        FSelectionAnchor := -1;
      end;

      UpdateMarqueeSelection;
      Invalidate;
    end
    else
    begin
      if FSelection.Count > 0 then
      begin
        FSelection.Clear;
        FSelectedIndex := -1;
        FSelectionAnchor := -1;
        DoSelectionChange;
      end;
    end;

    Exit;
  end;

  if FMultiSelect and (ssShift in AShift) and (FSelectionAnchor >= 0) then
  begin
    SelectRange(FSelectionAnchor, LIndex);
  end
  else
  if FMultiSelect and (ssCtrl in AShift) then
  begin
    ToggleSelect(LIndex);
  end
  else
  begin
    SelectSingle(LIndex);
  end;

  { 끌기 재배치 준비 — 실제 시작은 MouseMove 에서 임계값을 넘겨야 한다. }
  if CanDragReorder then
  begin
    FDragIndex := LIndex;
    FDragStartPt := Point(AX, AY);
    FIsDragging := False;
  end;

  EnsureVisible(LIndex);

  var LHandler := FOnItemClick;
  if Assigned(LHandler) then
  begin
    LHandler(Self, LIndex);
  end;
end;

procedure TThumbView.MouseMove(AShift: TShiftState; AX, AY: Integer);
begin
  inherited;

  UpdateContentSize;

  if FMarqueeActive then
  begin
    FMarqueeCur := Point(AX, ScrollTop + AY);
    UpdateMarqueeSelection;
    Invalidate;
    Exit;
  end;

  if IsScrollDragging then
  begin
    Exit;
  end;

  { 끌기 재배치 — 임계값(4px)을 넘으면 시작하고 놓을 자리를 계속 갱신한다.
    격자 배치라 가로·세로 어느 쪽으로 움직여도 시작으로 본다. }
  if FDragIndex >= 0 then
  begin
    if not FIsDragging and
       ((Abs(AX - FDragStartPt.X) > 4) or (Abs(AY - FDragStartPt.Y) > 4)) then
    begin
      FIsDragging := True;
    end;

    if FIsDragging then
    begin
      var LDrop := ItemAtPos(AX, AY);

      { 셀 사이 간격이나 마지막 셀 뒤로 끌면 맨 끝을 뜻한다 — 그러지 않으면 마지막
        자리로 옮길 방법이 마우스에 없다. }
      if LDrop < 0 then
      begin
        LDrop := FItems.Count - 1;
      end;

      if LDrop <> FDropIndex then
      begin
        FDropIndex := LDrop;
        Invalidate;
      end;

      Exit;
    end;
  end;

  var LNew := ItemAtPos(AX, AY);
  if LNew <> FHoverIndex then
  begin
    FHoverIndex := LNew;
    ChangeHotPart(LNew);   { 항목 인덱스가 곧 부분 ID — "없음"인 -1 이 NO_PART 와 맞는다 }
    Invalidate;
  end;
end;

procedure TThumbView.MouseUp(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer);
begin
  inherited;

  if FMarqueeActive and (AButton = mbLeft) then
  begin
    FMarqueeActive := False;
    FMarqueeAdditive := False;
    FMarqueeBase := nil;
    MouseCapture := False;
    DoSelectionChange;
  end;

  if FIsDragging and (FDragIndex >= 0) and (FDropIndex >= 0) and (FDragIndex <> FDropIndex) then
  begin
    var LTarget := FDropIndex;
    MoveItem(FDragIndex, LTarget);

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

procedure TThumbView.MoveSelection(ANewIndex: Integer; AShift: TShiftState);
begin
  if (ANewIndex < 0) or (ANewIndex >= GetCount) then
  begin
    Exit;
  end;

  if FMultiSelect and (ssShift in AShift) then
  begin
    var LAnchor := FSelectionAnchor;
    if LAnchor < 0 then
    begin
      LAnchor := ANewIndex;
    end;

    SelectRange(LAnchor, ANewIndex);
  end
  else
  begin
    SelectSingle(ANewIndex);
  end;

  EnsureVisible(ANewIndex);
end;

function TThumbView.PaddingPx: Integer;
begin
  Result := MulDiv(FPadding, CurrentPPI, 96);
end;

procedure TThumbView.Paint;
begin
  if csDestroying in ComponentState then
  begin
    Exit;
  end;

  if not BeginD2DPaint then
  begin
    Exit;
  end;

  try
    { device-loss 감지 — D2D 비트맵 캐시만 무효화(장치 독립 버퍼 캐시는 유지 → 재디코딩 불필요). }
    if D2D.DeviceGeneration <> FLastDeviceGen then
    begin
      FBitmapCache.Clear;
      FLastDeviceGen := D2D.DeviceGeneration;
    end;

    UpdateContentSize;

    { 시트가 값을 주면 그것을, 없으면 기존 테마 토큰 그대로(무회귀). }
    var LBg: TColor;
    ResolveStyleColor(ResolvedStyle(ssNormal).Bg, Theme('bg'), LBg);
    D2D.Clear(LBg);

    var LCount := GetCount;

    { 빈 격자 안내 — 판정은 여기서(무엇이 "비었나"는 파생만 안다), 그리기는 베이스에서. }
    if LCount = 0 then
    begin
      PaintEmptyText;
    end;

    if LCount > 0 then
    begin
      var LCols := ColumnsForWidth(ClientWidth);
      var LCellW := CellImageWidthPx;
      var LCellH := CellImageHeightPx;
      var LFullH := CellFullHeightPx;
      var LCapH := CaptionHeightPx;
      var LPad := PaddingPx;
      var LGap := SpacingPx;
      var LRowStride := LFullH + LGap;
      var LRadius := MulDiv(6, CurrentPPI, 96);
      var LSelW: Single := Max(1, MulDiv(2, CurrentPPI, 96));
      var LSelColor := ResolveColor(FSelectionColor, 'accent');   // clDefault → 테마 accent
      var LHoverColor := ResolveColor(FHoverColor, 'accent');

      var LFirstRow := Max(0, (ScrollTop - LPad) div LRowStride);
      var LLastRow := (ScrollTop + ClientHeight - LPad) div LRowStride;

      for var LRow := LFirstRow to LLastRow do
      begin
        for var LCol := 0 to LCols - 1 do
        begin
          var LIndex := LRow * LCols + LCol;
          if LIndex >= LCount then
          begin
            Break;
          end;

          var LX := LPad + LCol * (LCellW + LGap);
          var LY := LPad + LRow * (LFullH + LGap) - ScrollTop;
          var LImgRect := Rect(LX, LY, LX + LCellW, LY + LCellH);

          { 플레이스홀더 — 미로드 셀도 항상 자리를 표시. }
          D2D.FillRoundRect(LImgRect, LRadius, Theme('border'), 0.18);

          var LItem := GetThumbItem(LIndex);

          var LBuffer: TThumbBuffer;
          if FCache.TryGetValue(LItem.Key, LBuffer) and not LBuffer.Failed and (Length(LBuffer.Bgra) > 0) then
          begin
            TouchLru(LItem.Key);   // 가시 셀 접근 → LRU 최근 사용 표시(축출 보호)
            var LBmp := EnsureBitmap(LItem.Key, LBuffer);
            if LBmp <> nil then
            begin
              var LScale: Single;
              if FFitMode = tfmFill then
              begin
                { 채우기 — 짧은 변을 셀에 맞춰 넘치는 쪽이 잘리게 한다. 셀 밖으로 나간 부분은
                  클립으로 자른다(자르지 않으면 이웃 셀을 침범한다). }
                LScale := Max(LCellW / LBuffer.Width, LCellH / LBuffer.Height);
              end
              else
              begin
                LScale := Min(LCellW / LBuffer.Width, LCellH / LBuffer.Height);
              end;

              var LDrawW := Max(1, Round(LBuffer.Width * LScale));
              var LDrawH := Max(1, Round(LBuffer.Height * LScale));
              var LDx := LX + (LCellW - LDrawW) div 2;
              var LDy := LY + (LCellH - LDrawH) div 2;

              if FFitMode = tfmFill then
              begin
                D2D.PushClip(LImgRect);
              end;

              D2D.DrawBitmap(LBmp, Rect(LDx, LDy, LDx + LDrawW, LDy + LDrawH));

              if FFitMode = tfmFill then
              begin
                D2D.PopClip;
              end;
            end;
          end;

          { 체크 상자 — 셀 왼쪽 위. 그림 위에 얹히므로 바탕을 깔아 대비를 확보한다
            (밝은 사진 위에 흰 상자를 그리면 보이지 않는다). }
          if FShowCheckBoxes then
          begin
            var LBox := CheckBoxRect(LIndex);
            if not LBox.IsEmpty then
            begin
              D2D.FillRoundRect(LBox, MulDiv(3, CurrentPPI, 96), Theme('surface'), 0.92);
              D2D.DrawRoundRectOutline(LBox, MulDiv(3, CurrentPPI, 96), Theme('border'), 0.9, 1.0);

              if IsChecked(LIndex) then
              begin
                D2D.DrawCheckmark(LBox.CenterPoint.X, LBox.CenterPoint.Y,
                  MulDiv(10, CurrentPPI, 96), Theme('accent'));
              end;
            end;
          end;

          { 끌기 삽입 표시 — 놓을 자리의 셀을 강조색 테두리로 두른다. 격자 배치라
            "사이에 끼우는 선"보다 대상 셀을 가리키는 편이 읽기 쉽다. }
          if FIsDragging and (LIndex = FDropIndex) and (LIndex <> FDragIndex) then
          begin
            D2D.DrawRoundRectOutline(LImgRect, LRadius, Theme('accent'), 1.0,
              MulDiv(2, CurrentPPI, 96));
          end;

          { 선택/호버/기본 테두리(색은 SelectionColor/HoverColor 로 커스터마이즈). }
          if IsSelected(LIndex) then
          begin
            { 주의: 포커스가 없으면 선택 테두리를 죽인다(Windows 표준) — 그대로 진하면 키보드가
              지금 어디로 가는지 알 수 없고, 탭으로 들어와도 화면이 달라지지 않는다.
              지우지는 않는다(선택 자리는 여전히 읽혀야 한다). }
            var LSelAlpha: Single := 1.0;
            if not Focused then
            begin
              LSelAlpha := 0.45;
            end;

            D2D.DrawRoundRectOutline(LImgRect, LRadius, LSelColor, LSelAlpha, LSelW);
          end
          else
          begin
            { hover 테두리는 진행률만큼 강조색으로 물들고, 굵기도 함께 자란다. }
            var LHoverT := PartHoverAlpha(LIndex);
            if LHoverT > 0.001 then
            begin
              D2D.DrawRoundRectOutline(LImgRect, LRadius,
                BlendPartColor(Theme('border'), LHoverColor, LHoverT), 0.5,
                1.0 + (LSelW - 1.0) * LHoverT);
            end
            else
            begin
              D2D.DrawRoundRectOutline(LImgRect, LRadius, Theme('border'), 0.5, 1.0);
            end;
          end;

          { 키보드 커서 — 화살표가 옮기는 셀(FSelectedIndex)을 점선으로 두른다. 선택 테두리와
            달리 <b>캡션까지 포함한 셀 전체</b>를 감싼다.
            주의: Focused 일 때만 — 포커스가 없는데 점선이 남으면 되레 헷갈린다.
            주의: <b>여러 개를 고를 때만</b> 그린다. 하나만 고르는 격자에서는 커서가 곧 선택이라 점선이
              선택 테두리를 <b>한 번 더</b> 두를 뿐이다. 커서와 선택이 갈리는 다중 선택에서만 뜻이 있다. }
          if Focused and FMultiSelect and (LIndex = FSelectedIndex) then
          begin
            var LCursorFg: TColor;
            ResolveStyleColor(ResolvedStyle(ssNormal).Fg, Theme('text'), LCursorFg);
            D2D.DrawFocusRect(Rect(LX - 1, LY - 1, LX + LCellW + 1, LY + LFullH + 1),
              LCursorFg, 0.55);
          end;

          { 주의: 호스트가 얹을 것(뱃지·표식)을 <b>테두리 뒤에</b> 그린다 — 가려지지 않는다. }
          if Assigned(FOnDrawItemOverlay) then
          begin
            FOnDrawItemOverlay(Self, LIndex, D2D, LImgRect);
          end;

          { 캡션. }
          if FShowCaptions and (LCapH > 0) then
          begin
            var LCapRect := Rect(LX, LY + LCellH, LX + LCellW, LY + LFullH);
            var LTextColor: TColor;
            ResolveStyleColor(ResolvedStyle(ssNormal).Fg, Theme('text'), LTextColor);
            if IsSelected(LIndex) then
            begin
              LTextColor := LSelColor;
            end;

            var LSubH := 0;
            if FSubCaptionHeight > 0 then
            begin
              LSubH := MulDiv(FSubCaptionHeight, CurrentPPI, 96);
            end;

            {
              주의: <see cref="HighlightText"/> 가 있으면 캡션에서 그 조각을 강조한다. 목록이
               <b>왜</b> 걸렸는지 그 자리에서 말해 주지 않으면, 제목에도 부제에도 안 보이는
               낱말로 걸린 칸 앞에서 사용자가 멈춘다. 빈 문자열이면 평소와 똑같이 그린다.
            }
            D2D.DrawTextRectHighlight(
              Rect(LCapRect.Left, LCapRect.Top, LCapRect.Right, LCapRect.Bottom - LSubH),
              LItem.Caption, taCenter, LTextColor, FHighlightText,
              HighlightFg, HighlightBg, 1.0, 2);

            { 부제목 — 보조색으로 한 줄. 값이 없으면 자리만 비운다(줄맞춤 유지). }
            if (LSubH > 0) and (LItem.SubCaption <> '') then
            begin
              D2D.DrawTextRectHighlight(
                Rect(LCapRect.Left, LCapRect.Bottom - LSubH, LCapRect.Right, LCapRect.Bottom),
                LItem.SubCaption, taCenter, Theme('text.secondary'), FHighlightText,
                HighlightFg, HighlightBg, 1.0, 2);
            end;
          end;
        end;
      end;
    end;

    { 마퀴(고무줄) 선택 사각형 — 콘텐츠 좌표를 뷰 좌표로 변환해 렌더(세로 스크롤만 보정). }
    if FMarqueeActive then
    begin
      var LMarqueeColor := ResolveColor(FSelectionColor, 'accent');
      var LMR := Rect(
        Min(FMarqueeAnchor.X, FMarqueeCur.X),
        Min(FMarqueeAnchor.Y, FMarqueeCur.Y) - ScrollTop,
        Max(FMarqueeAnchor.X, FMarqueeCur.X),
        Max(FMarqueeAnchor.Y, FMarqueeCur.Y) - ScrollTop);
      D2D.FillRect(LMR, LMarqueeColor, 0.18);
      D2D.DrawRect(LMR, LMarqueeColor, 0.9, Max(1, MulDiv(1, CurrentPPI, 96)));
    end;

    PaintScrollBars(D2D);

    { 주의: <b>테두리를 그린다</b>. 베이스가 <c>TBorderedControl</c> 이라
      <c>Border.Visible</c> 프로퍼티가 있으므로 여기서 <c>DrawBorder</c> 를 불러야 켠 값이 보인다.
      맨 마지막이어야 셀·스크롤바 위에 얹힌다. }
    DrawBorder(ssNormal);
  finally
    D2D.EndDraw;
  end;

  { 가시 + 프리페치 셀만 로드 요청(D2D 프레임 종료 후). 이미 캐시/진행 중이면 무시된다. }
  RequestVisible;
end;

procedure TThumbView.Refresh;
begin
  ClearCaches;
  UpdateContentSize;
  Invalidate;
end;

procedure TThumbView.RequestThumb(AIndex: Integer);
begin
  var LItem := GetThumbItem(AIndex);
  if LItem.Key = '' then
  begin
    Exit;
  end;

  if FCache.ContainsKey(LItem.Key) or FPending.ContainsKey(LItem.Key) then
  begin
    Exit;
  end;

  var LRequest := Default(TThumbRequest);
  LRequest.Key := LItem.Key;
  LRequest.Gen := FCacheGen;
  LRequest.BoxW := CellImageWidthPx;
  LRequest.BoxH := CellImageHeightPx;
  LRequest.Mode := FThumbnailMode;

  case LItem.Source of
    tsFile:
      begin
        LRequest.IsFile := True;
        LRequest.Path := LItem.Key;
      end;
    tsData:
      begin
        LRequest.IsFile := False;

        { 추출 경로 — 호스트가 준 (사전 생성) 썸네일/원본 바이트를 메인 스레드에서 획득(DB 안전). }
        if Assigned(FOnGetThumbnailData) then
        begin
          var LData: TBytes := nil;
          FOnGetThumbnailData(Self, LItem.Key, LData);
          LRequest.Data := LData;
        end;

        if Length(LRequest.Data) = 0 then
        begin
          MarkFailed(LItem.Key);   // 데이터 없음 — 재요청 차단
          Exit;
        end;
      end;
  else
    { tsUrl / tsCustom 은 Phase 2 — 플레이스홀더 유지, 재요청 차단.
      확장점: URL 다운로드 후 FromBytes, 또는 호스트 선렌더 비트맵 훅. }
    MarkFailed(LItem.Key);
    Exit;
  end;

  FPending.Add(LItem.Key, True);

  if FAsyncLoading and Assigned(FQueue) then
  begin
    for var LDropped in TThumbQueue(FQueue).Push(LRequest) do
    begin
      FPending.Remove(LDropped);
    end;
  end
  else
  begin
    HandleThumbResult(DecodeThumbRequest(LRequest));
  end;
end;

procedure TThumbView.RequestVisible;
begin
  var LCount := GetCount;
  if LCount = 0 then
  begin
    Exit;
  end;

  var LCols := ColumnsForWidth(ClientWidth);
  var LRowStride := CellFullHeightPx + SpacingPx;
  if LRowStride <= 0 then
  begin
    Exit;
  end;

  var LPad := PaddingPx;
  var LFirstRow := Max(0, (ScrollTop - LPad) div LRowStride - FPrefetchRows);
  var LLastRow := (ScrollTop + ClientHeight - LPad) div LRowStride + FPrefetchRows;

  for var LRow := LFirstRow to LLastRow do
  begin
    for var LCol := 0 to LCols - 1 do
    begin
      var LIndex := LRow * LCols + LCol;
      if (LIndex >= 0) and (LIndex < LCount) then
      begin
        RequestThumb(LIndex);
      end;
    end;
  end;
end;

procedure TThumbView.Resize;
begin
  inherited;

  UpdateContentSize;
  Invalidate;
end;

function TThumbView.RowsPerPage: Integer;
begin
  Result := Max(1, ClientHeight div (CellFullHeightPx + SpacingPx));
end;

procedure TThumbView.ClearSelection;
begin
  if FSelection.Count = 0 then
  begin
    Exit;
  end;

  FSelection.Clear;
  FSelectedIndex := -1;
  FSelectionAnchor := -1;

  { 주의: 비웠으면 알린다 — 선택을 보고 버튼을 켜고 끄는 쪽이 갱신되지 않으면
    그리드에서 겪은 것과 같은 결함이 된다(정렬이 선택을 비우고 통지하지 않던 자리). }
  DoSelectionChange;
  Invalidate;
end;

procedure TThumbView.SelectAll;
begin
  var LCount := GetCount;
  if LCount = 0 then
  begin
    Exit;
  end;

  FSelection.Clear;
  for var I := 0 to LCount - 1 do
  begin
    FSelection.Add(I);
  end;

  FSelectedIndex := LCount - 1;
  FSelectionAnchor := 0;
  DoSelectionChange;
end;

procedure TThumbView.SelectRange(AAnchor, AIndex: Integer);
begin
  FSelection.Clear;

  var LFrom := Min(AAnchor, AIndex);
  var LTo := Max(AAnchor, AIndex);
  for var I := LFrom to LTo do
  begin
    FSelection.Add(I);
  end;

  FSelectedIndex := AIndex;
  { 앵커는 유지(범위 확장의 기준점). }
  DoSelectionChange;
end;

procedure TThumbView.SelectSingle(AIndex: Integer);
begin
  FSelection.Clear;
  if AIndex >= 0 then
  begin
    FSelection.Add(AIndex);
  end;

  FSelectedIndex := AIndex;
  FSelectionAnchor := AIndex;
  DoSelectionChange;
end;

procedure TThumbView.SetAsyncLoading(AValue: Boolean);
begin
  if FAsyncLoading = AValue then
  begin
    Exit;
  end;

  FAsyncLoading := AValue;
end;

procedure TThumbView.SetMultiSelect(AValue: Boolean);
begin
  if FMultiSelect = AValue then
  begin
    Exit;
  end;

  FMultiSelect := AValue;

  { 다중선택을 끄면 포커스 항목만 남긴다. }
  if not FMultiSelect and (FSelection.Count > 1) then
  begin
    SelectSingle(FSelectedIndex);
  end;
end;

procedure TThumbView.SetPadding(AValue: Integer);
begin
  AValue := Max(0, AValue);
  if FPadding = AValue then
  begin
    Exit;
  end;

  FPadding := AValue;
  UpdateContentSize;
  Invalidate;
end;

procedure TThumbView.SetSelectedIndex(AValue: Integer);
begin
  if (AValue < -1) or (AValue >= GetCount) then
  begin
    Exit;
  end;

  SelectSingle(AValue);
  EnsureVisible(AValue);
end;

procedure TThumbView.SetFitMode(AValue: TThumbFitMode);
begin
  if FFitMode = AValue then
  begin
    Exit;
  end;

  FFitMode := AValue;
  Invalidate;
end;

procedure TThumbView.SetSubCaptionHeight(AValue: Integer);
begin
  if AValue < 0 then
  begin
    AValue := 0;
  end;

  if FSubCaptionHeight = AValue then
  begin
    Exit;
  end;

  FSubCaptionHeight := AValue;
  UpdateContentSize;
  Invalidate;
end;

procedure TThumbView.SetThumbnailMode(AValue: TThumbnailMode);
begin
  if FThumbnailMode = AValue then
  begin
    Exit;
  end;

  FThumbnailMode := AValue;

  { 캐시에 든 것은 옛 방식으로 만든 이미지다 — 방식을 바꾸면 다시 만들어야 한다. }
  ClearCaches;
  Invalidate;
end;

function TThumbView.HighlightFg: TColor;
begin
  if FHighlightColor = clDefault then
  begin
    Result := Theme('text.inverse');
  end
  else
  begin
    Result := FHighlightColor;
  end;
end;

function TThumbView.HighlightBg: TColor;
begin
  if FHighlightBgColor = clDefault then
  begin
    Result := Theme('accent');
  end
  else
  begin
    Result := FHighlightBgColor;
  end;
end;

procedure TThumbView.SetHighlightColor(AValue: TColor);
begin
  if FHighlightColor = AValue then
  begin
    Exit;
  end;

  FHighlightColor := AValue;
  Invalidate;
end;

procedure TThumbView.SetHighlightBgColor(AValue: TColor);
begin
  if FHighlightBgColor = AValue then
  begin
    Exit;
  end;

  FHighlightBgColor := AValue;
  Invalidate;
end;

procedure TThumbView.SetHighlightText(const AValue: string);
begin
  if FHighlightText = AValue then
  begin
    Exit;
  end;

  FHighlightText := AValue;

  { 글자만 바뀌므로 배치는 그대로다 — 다시 그리기만 한다 }
  Invalidate;
end;

procedure TThumbView.SetShowCaptions(AValue: Boolean);
begin
  if FShowCaptions = AValue then
  begin
    Exit;
  end;

  FShowCaptions := AValue;
  UpdateContentSize;
  Invalidate;
end;

procedure TThumbView.SetSpacing(AValue: Integer);
begin
  AValue := Max(0, AValue);
  if FSpacing = AValue then
  begin
    Exit;
  end;

  FSpacing := AValue;
  UpdateContentSize;
  Invalidate;
end;

procedure TThumbView.SetThumbHeight(AValue: Integer);
begin
  AValue := Max(16, AValue);
  if FThumbHeight = AValue then
  begin
    Exit;
  end;

  FThumbHeight := AValue;
  ClearCaches;   // 썸네일 크기가 달라지므로 재생성
  UpdateContentSize;
  Invalidate;
end;

procedure TThumbView.SetThumbWidth(AValue: Integer);
begin
  AValue := Max(16, AValue);
  if FThumbWidth = AValue then
  begin
    Exit;
  end;

  FThumbWidth := AValue;
  ClearCaches;   // 썸네일 크기가 달라지므로 재생성
  UpdateContentSize;
  Invalidate;
end;

procedure TThumbView.SetVirtualCount(AValue: Integer);
begin
  AValue := Max(0, AValue);
  if FVirtualCount = AValue then
  begin
    Exit;
  end;

  FVirtualCount := AValue;
  ClearCaches;
  FSelection.Clear;
  // 체크도 항목 번호가 열쇠다 — 남기면 새 목록의 같은 번호가 체크돼 보이고, 범위 밖 번호까지 돌려준다.
  FChecked.Clear;
  FSelectedIndex := -1;
  FSelectionAnchor := -1;
  FHoverIndex := -1;
  ScrollTop := 0;
  UpdateContentSize;
  Invalidate;
end;

function TThumbView.SpacingPx: Integer;
begin
  Result := MulDiv(FSpacing, CurrentPPI, 96);
end;

procedure TThumbView.StoreCache(const AKey: string; const ABuffer: TThumbBuffer);
begin
  FCache.AddOrSetValue(AKey, ABuffer);
  TouchLru(AKey);   // 최근 사용으로 표시(LRU 맨 뒤)
  EvictIfNeeded;
end;

procedure TThumbView.TouchLru(const AKey: string);
begin
  var LNode: TLruNode;
  if FCacheLruMap.TryGetValue(AKey, LNode) then
  begin
    if LNode = FCacheLruTail then
    begin
      Exit;
    end;

    UnlinkLru(LNode);
  end
  else
  begin
    LNode := TLruNode.Create;
    LNode.Key := AKey;
    FCacheLruMap.Add(AKey, LNode);
  end;

  LNode.Prev := FCacheLruTail;
  LNode.Next := nil;
  if Assigned(FCacheLruTail) then
  begin
    FCacheLruTail.Next := LNode;
  end
  else
  begin
    FCacheLruHead := LNode;
  end;

  FCacheLruTail := LNode;
end;

procedure TThumbView.UnlinkLru(ANode: TLruNode);
begin
  if Assigned(ANode.Prev) then
  begin
    ANode.Prev.Next := ANode.Next;
  end
  else
  begin
    FCacheLruHead := ANode.Next;
  end;

  if Assigned(ANode.Next) then
  begin
    ANode.Next.Prev := ANode.Prev;
  end
  else
  begin
    FCacheLruTail := ANode.Prev;
  end;

  ANode.Prev := nil;
  ANode.Next := nil;
end;

procedure TThumbView.ToggleSelect(AIndex: Integer);
begin
  if not FSelection.Remove(AIndex) then
  begin
    FSelection.Add(AIndex);
  end;

  FSelectedIndex := AIndex;
  FSelectionAnchor := AIndex;
  DoSelectionChange;
end;

procedure TThumbView.UpdateContentSize;
begin
  if csDestroying in ComponentState then
  begin
    Exit;
  end;

  { 핸들 없을 때 ClientWidth 접근은 핸들을 강제 생성 → 부모 미설정 시 "no parent window".
    폭은 Paint 에서 실제 ClientWidth 로 재설정되므로 핸들 없으면 0 으로 둔다. }
  var LWidth := 0;
  if HandleAllocated then
  begin
    LWidth := ClientWidth;
  end;

  SetContentSize(LWidth, ContentHeightFor(LWidth));
end;

procedure TThumbView.SetSubCaption(AIndex: Integer; const AValue: string);
begin
  if (FItems = nil) or (AIndex < 0) or (AIndex >= FItems.Count) then
  begin
    Exit;
  end;

  var LItem := FItems[AIndex];
  if LItem.SubCaption = AValue then
  begin
    Exit;
  end;

  LItem.SubCaption := AValue;
  FItems[AIndex] := LItem;
  Invalidate;
end;

function TThumbView.Add(const AKey, ACaption: string; ASource: TThumbSource; ATag: Integer): Integer;
begin
  var LItem := Default(TThumbItem);
  LItem.Key := AKey;
  LItem.Caption := ACaption;
  LItem.Source := ASource;
  LItem.Tag := ATag;

  Result := FItems.Add(LItem);
  UpdateContentSize;
  Invalidate;
end;

function TThumbView.AddFile(const APath: string; const ACaption: string): Integer;
begin
  var LCaption := ACaption;
  if LCaption = '' then
  begin
    LCaption := TPath.GetFileName(APath);
  end;

  Result := Add(APath, LCaption, tsFile);
end;

procedure TThumbView.Clear;
begin
  FItems.Clear;
  ClearCaches;
  FSelection.Clear;
  // 체크도 항목 번호가 열쇠다 — 남기면 새 목록의 같은 번호가 체크돼 보이고, 범위 밖 번호까지 돌려준다.
  FChecked.Clear;
  FSelectedIndex := -1;
  FSelectionAnchor := -1;
  FHoverIndex := -1;
  ScrollTop := 0;
  UpdateContentSize;
  Invalidate;
end;

procedure TThumbView.WMGetDlgCode(var AMsg: TWMGetDlgCode);
begin
  AMsg.Result := DLGC_WANTARROWS or DLGC_WANTALLKEYS;
end;

procedure TThumbView.OpenViewer(AIndex: Integer);
begin
  var LCount := GetCount;
  if LCount = 0 then
  begin
    Exit;
  end;

  { 모든 항목을 오버레이 소스 배열로 변환(가상 모드는 OnGetItem 경유). tsFile→okFile(경로),
    그 외(tsData/tsUrl/tsCustom)→okData(키, ViewerFetch 로 바이트 공급). }
  var LSources: TArray<TOverlaySource>;
  SetLength(LSources, LCount);
  for var I := 0 to LCount - 1 do
  begin
    var LItem := GetThumbItem(I);
    if LItem.Source = tsFile then
    begin
      LSources[I].Kind := okFile;
      LSources[I].Path := LItem.Key;
      LSources[I].Key := '';
    end
    else
    begin
      LSources[I].Kind := okData;
      LSources[I].Path := '';
      LSources[I].Key := LItem.Key;
    end;
  end;

  TImageOverlay.Show(Self, LSources, AIndex, ViewerFetch, FViewerZoom);
end;

function TThumbView.ResolveColor(AValue: TColor; const AToken: string): TColor;
begin
  if AValue = clDefault then
  begin
    Result := Theme(AToken);
  end
  else
  begin
    Result := AValue;
  end;
end;

procedure TThumbView.SetCaptionHeight(AValue: Integer);
begin
  AValue := Max(0, AValue);
  if FCaptionHeight = AValue then
  begin
    Exit;
  end;

  FCaptionHeight := AValue;
  UpdateContentSize;
  Invalidate;
end;

procedure TThumbView.SetHoverColor(AValue: TColor);
begin
  if FHoverColor = AValue then
  begin
    Exit;
  end;

  FHoverColor := AValue;
  Invalidate;
end;

procedure TThumbView.SetMaxCachedThumbs(AValue: Integer);
begin
  AValue := Max(1, AValue);
  if FMaxCachedThumbs = AValue then
  begin
    Exit;
  end;

  FMaxCachedThumbs := AValue;
  EvictIfNeeded;
  Invalidate;
end;

procedure TThumbView.SetSelectionColor(AValue: TColor);
begin
  if FSelectionColor = AValue then
  begin
    Exit;
  end;

  FSelectionColor := AValue;
  Invalidate;
end;

procedure TThumbView.StopWorkers;
begin
  { 정지 신호 → 대기 중 워커가 즉시 기상. 이후 각 워커 Terminate + WaitFor(TObjectList 해제). }
  if Assigned(FQueue) then
  begin
    TThumbQueue(FQueue).SignalStop;
  end;

  if Assigned(FWorkers) then
  begin
    for var I := 0 to FWorkers.Count - 1 do
    begin
      FWorkers[I].Terminate;
    end;

    FreeAndNil(FWorkers);   // 각 워커 destructor 가 WaitFor 로 완전 종료 대기
  end;

  FreeAndNil(FQueue);   // 모든 워커 종료 후 큐 해제(참조자 없음)
end;

procedure TThumbView.UpdateMarqueeSelection;
begin
  var LCount := GetCount;

  FSelection.Clear;

  { 가산(Ctrl) 드래그면 시작 시점 선택을 먼저 복원한다. }
  if FMarqueeAdditive then
  begin
    for var LIdx in FMarqueeBase do
    begin
      if (LIdx >= 0) and (LIdx < LCount) then
      begin
        FSelection.Add(LIdx);
      end;
    end;
  end;

  if LCount = 0 then
  begin
    Exit;
  end;

  var LRect: TRect;
  LRect.Left := Min(FMarqueeAnchor.X, FMarqueeCur.X);
  LRect.Top := Min(FMarqueeAnchor.Y, FMarqueeCur.Y);
  LRect.Right := Max(FMarqueeAnchor.X, FMarqueeCur.X);
  LRect.Bottom := Max(FMarqueeAnchor.Y, FMarqueeCur.Y);

  var LCols := ColumnsForWidth(ClientWidth);
  var LRowStride := CellFullHeightPx + SpacingPx;
  if LRowStride <= 0 then
  begin
    Exit;
  end;

  { 사각형이 걸치는 행 범위만 순회(전체 항목 스캔 회피 — 가상 모드 대비). }
  var LPad := PaddingPx;
  var LFirstRow := Max(0, (LRect.Top - LPad) div LRowStride);
  var LLastRow := (LRect.Bottom - LPad) div LRowStride;

  for var LRow := LFirstRow to LLastRow do
  begin
    for var LCol := 0 to LCols - 1 do
    begin
      var LIndex := LRow * LCols + LCol;
      if (LIndex < 0) or (LIndex >= LCount) then
      begin
        Continue;
      end;

      var LHit: TRect;
      if IntersectRect(LHit, LRect, CellImageContentRect(LIndex)) then
      begin
        // 가산 드래그면 이미 들어 있을 수 있다 — TIndexSet.Add 가 중복을 걸러 준다.
        FSelection.Add(LIndex);
      end;
    end;
  end;
end;

procedure TThumbView.ViewerFetch(ASender: TObject; const AKey: string; out AData: TBytes);
begin
  AData := nil;
  if csDestroying in ComponentState then
  begin
    Exit;
  end;

  { 내장 뷰어(okData 항목)의 이미지 바이트를 기존 OnGetThumbnailData 경유로 공급. }
  if Assigned(FOnGetThumbnailData) then
  begin
    FOnGetThumbnailData(Self, AKey, AData);
  end;
end;

function TThumbView.VisibleKeySet: TDictionary<string, Boolean>;
begin
  Result := nil;

  var LCount := GetCount;
  if LCount = 0 then
  begin
    Exit;
  end;

  var LRowStride := CellFullHeightPx + SpacingPx;
  if LRowStride <= 0 then
  begin
    Exit;
  end;

  var LCols := ColumnsForWidth(ClientWidth);
  var LPad := PaddingPx;
  var LFirstRow := Max(0, (ScrollTop - LPad) div LRowStride);
  var LLastRow := (ScrollTop + ClientHeight - LPad) div LRowStride;

  Result := TDictionary<string, Boolean>.Create;
  for var LRow := LFirstRow to LLastRow do
  begin
    for var LCol := 0 to LCols - 1 do
    begin
      var LIndex := LRow * LCols + LCol;
      if (LIndex >= 0) and (LIndex < LCount) then
      begin
        var LKey := GetThumbItem(LIndex).Key;
        if LKey <> '' then
        begin
          Result.AddOrSetValue(LKey, True);
        end;
      end;
    end;
  end;
end;

function TThumbView.UIARole: TUIARole;
begin
  Result := urList;
end;

function TThumbView.UIAName: string;
begin
  Result := Hint;
  if Result = '' then
  begin
    Result := Name;
  end;
end;

function TThumbView.UIAValue: string;
begin
  Result := '';
end;

function TThumbView.UIAPatterns: TUIAPatterns;
begin
  Result := [upSelection, upScroll];
end;

function TThumbView.UIAEnabled: Boolean;
begin
  Result := Enabled;
end;

procedure TThumbView.UIAInvoke;
begin
  // 그리드 루트는 Invoke 대상 아님(no-op).
end;

function TThumbView.UIAToggleState: TUIAToggle;
begin
  Result := utOff;
end;

procedure TThumbView.UIAToggle;
begin
  // no-op.
end;

function TThumbView.UIAReadOnly: Boolean;
begin
  Result := True;
end;

procedure TThumbView.UIASetValue(const AValue: string);
begin
  // no-op.
end;

function TThumbView.UIASelectedElements: TUIAElements;
begin
  { 주의: UIAElements 는 뷰포트에 걸치는 칸만 담는다 — 선택 항목이 스크롤 밖이면
    GetSelection 이 "선택 없음"으로 읽힌다. 여기서는 화면 여부와 무관하게 낸다.
    배치식은 UIAElements 와 같다(격자 좌표 → 클라이언트 좌표). }
  Result := nil;

  var LCount := GetCount;
  if LCount = 0 then
  begin
    Exit;
  end;

  var LCols := ColumnsForWidth(ClientWidth);
  if LCols <= 0 then
  begin
    Exit;
  end;

  var LPad := PaddingPx;
  var LGap := SpacingPx;
  var LCellW := CellImageWidthPx;
  var LFullH := CellFullHeightPx;

  var LList := TList<TUIAElement>.Create;
  try
    for var LIndex := 0 to LCount - 1 do
    begin
      if not IsSelected(LIndex) then
      begin
        Continue;
      end;

      var LRow := LIndex div LCols;
      var LCol := LIndex mod LCols;
      var LX := LPad + LCol * (LCellW + LGap);
      var LY := LPad + LRow * (LFullH + LGap) - ScrollTop;

      var LItem := GetThumbItem(LIndex);
      var LTopLeft := ClientToScreen(Point(LX, LY));
      var LBotRight := ClientToScreen(Point(LX + LCellW, LY + LFullH));

      var LElement := Default(TUIAElement);
      LElement.Id := LIndex;
      LElement.ParentId := -1;
      LElement.Role := urListItem;
      LElement.Name := LItem.Caption;
      LElement.Value := '';
      LElement.Bounds := TRect.Create(LTopLeft.X, LTopLeft.Y, LBotRight.X, LBotRight.Y);
      LElement.Patterns := [upSelectionItem, upInvoke];
      LElement.Row := LRow;
      LElement.Col := LCol;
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

function TThumbView.UIAElements: TUIAElements;
begin
  // 프로바이더가 메인 스레드에서 호출한다(VCL 접근 안전). 가시 항목만 값복사 스냅샷으로 반환.
  Result := nil;

  var LCount := GetCount;
  if LCount = 0 then
  begin
    Exit;
  end;

  var LCols := ColumnsForWidth(ClientWidth);
  var LPad := PaddingPx;
  var LGap := SpacingPx;
  var LCellW := CellImageWidthPx;
  var LFullH := CellFullHeightPx;

  { 주의: 항목이 적으면 전부 낸다 — 스크롤 밖을 빼면 같은 지시가 화면 상태에 따라
    다르게 동작하고, 선택 통지도 반쪽이 된다. }
  var LEmitAll := UIAEmitAll(LCount);

  var LList := TList<TUIAElement>.Create;
  try
    for var LIndex := 0 to LCount - 1 do
    begin
      var LRow := LIndex div LCols;
      var LCol := LIndex mod LCols;
      var LX := LPad + LCol * (LCellW + LGap);
      var LY := LPad + LRow * (LFullH + LGap) - ScrollTop;

      { 뷰포트 밖은 스킵. }
      if not LEmitAll and (LY + LFullH <= 0) then
      begin
        Continue;
      end;

      if not LEmitAll and (LY >= ClientHeight) then
      begin
        Break;
      end;

      var LItem := GetThumbItem(LIndex);
      var LClientRect := Rect(LX, LY, LX + LCellW, LY + LFullH);
      var LTopLeft := ClientToScreen(LClientRect.TopLeft);
      var LBotRight := ClientToScreen(LClientRect.BottomRight);

      var LElement := Default(TUIAElement);
      LElement.Id := LIndex;
      LElement.Role := urListItem;
      LElement.Name := LItem.Caption;
      LElement.Value := '';
      LElement.Bounds := TRect.Create(LTopLeft.X, LTopLeft.Y, LBotRight.X, LBotRight.Y);
      LElement.Patterns := [upSelectionItem, upInvoke];
      LElement.Row := LRow;
      LElement.Col := LCol;
      LElement.Selected := IsSelected(LIndex);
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

procedure TThumbView.UIAElementInvoke(const AId: Integer);
begin
  DoItemActivate(AId);
end;

procedure TThumbView.UIAElementSelect(const AId: Integer);
begin
  if (AId < 0) or (AId >= GetCount) then
  begin
    Exit;
  end;

  SelectSingle(AId);
  EnsureVisible(AId);
end;

procedure TThumbView.UIAElementExpand(const AId: Integer; AExpand: Boolean);
begin
  // 그리드 항목은 확장/축소 개념 없음(no-op).
end;

function TThumbView.UIASelected: Boolean;
begin
  Result := False;
end;

procedure TThumbView.UIASelectSelf;
begin
  // 선택 항목형 컨트롤 아님(no-op).
end;

procedure TThumbView.UIAElementToggle(const AId: Integer);
begin
  // 체크 토글 개념 없음(no-op).
end;

function TThumbView.UIARange: TUIARange;
begin
  Result := Default(TUIARange);
end;

procedure TThumbView.UIARangeSetValue(const AValue: Double);
begin
  // RangeValue 패턴 미지원(no-op).
end;

function TThumbView.UIAExpanded: Boolean;
begin
  Result := False;
end;

procedure TThumbView.UIAExpandSelf(const AExpand: Boolean);
begin
  // no-op.
end;

function TThumbView.UIACanSelectMultiple: Boolean;
begin
  Result := FMultiSelect;
end;

procedure TThumbView.UIAElementScrollIntoView(const AId: Integer);
begin
  EnsureVisible(AId);
end;
{$ENDREGION}

var
  ThumbViewResStrings: array[0..1] of TResStringItem;

initialization
  ThumbViewResStrings[0].Res := @SThumbViewDecodeFailedFormat; ThumbViewResStrings[0].Name := 'SThumbViewDecodeFailedFormat';
  ThumbViewResStrings[1].Res := @SThumbViewDirScanFailedFormat; ThumbViewResStrings[1].Name := 'SThumbViewDirScanFailedFormat';
  RegisterLangStrings('Vcl.ThumbView', ThumbViewResStrings);

finalization
  UnregisterLangStrings(ThumbViewResStrings);

end.
