/// <summary>
///   Base of the drop-down button family. TDropDownContent (popup content) + TCustomDropDownButton (popup hosting
///   button). Concrete buttons inherit these.
/// </summary>
unit Vcl.DropDownButton;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.Generics.Collections,
  System.Types,
  System.UITypes,
  Winapi.Windows,
  Winapi.Messages,
  Vcl.ActnList,   { TCustomAction: overriding ActionChange }
  Vcl.WinControls,
  Vcl.Controls,
  Vcl.Buttons,
  Vcl.ButtonTypes,
  Vcl.ImgList,
  Vcl.Style,
  Vcl.Direct2D,
  Vcl.TreeView,
  Vcl.UIAProvider,
  Vcl.ControlEvents,   { TNotifyProc — menu line click }
  Vcl.Color;
{$ENDREGION}

const
  // Messages triggering async open/close of the UIA ExpandCollapse/Invoke patterns.
  // If UIAExpandSelf/UIAInvoke called the blocking drop-down (DropDown's own modal loop ShowAt) directly, the UIA
  // thread would hang inside RunMain (TThread.Synchronize) until the popup closes, so it is delegated to the main
  // thread with PostMessage and returns immediately. WParam <> 0 = Expand (open), 0 = Collapse (close).
  CM_SCUIA_EXPAND = WM_APP + 218;

type
  /// <summary>Base of the content going into a drop-down popup. Provides Esc, CloseDropDown and preview/commit signals.</summary>
  TDropDownContent = class(TCustomControl, IAccessibleControl)
  private
    FOnCommit: TNotifyEvent;
    FOnPreview: TNotifyEvent;
    FOnRequestClose: TNotifyEvent;
  protected
    procedure KeyDown(var AKey: Word; AShift: TShiftState); override;
    /// <summary>Raises OnPreview (does not close — live reflection).</summary>
    procedure DoPreview;
    /// <summary>Raises OnCommit and then closes the drop-down.</summary>
    procedure DoCommit;

    // IAccessibleControl — common to popup content (base-lift). TCustomControl has its own HWND, so this content is
    // exposed automatically in the UIA tree while shown as a popup. Derived content (list/multi-column/tree/check)
    // refines role, items and item actions by override. The content is already inside an open popup, so the root's own
    // Expand/Invoke/Value/Range do not apply (no-op).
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
  public
    /// <summary>Image list for rendering item icons (ImageIndex). Set by the host button and referenced only for the popup's lifetime.</summary>
    Images: TImageList;
    /// <summary>Recommended popup size (implemented by subclasses).</summary>
    function PreferredSize: TSize; virtual; abstract;
    /// <summary>Closes the host popup (TPopupControl).</summary>
    procedure CloseDropDown;

    /// <summary>Notifies the host button when the user commits a value. The popup closes after it is raised.</summary>
    property OnCommit: TNotifyEvent read FOnCommit write FOnCommit;
    /// <summary>
    ///   Preview notification before commit. It does not close the popup, so it is raised many times as the value
    ///   changes.
    /// </summary>
    property OnPreview: TNotifyEvent read FOnPreview write FOnPreview;
    /// <summary>Raised when the content asks to close the popup (ESC and so on).</summary>
    property OnRequestClose: TNotifyEvent read FOnRequestClose write FOnRequestClose;
  end;

  /// <summary>Drop-down button base. Button appearance + arrow rendering + popup hosting and lifetime management.</summary>
  TCustomDropDownButton = class(TButtonControl, IAccessibleControl)
  private
    FActivePopup: TObject;
    FAliveFlag: PBoolean;    // Stack-alive flag to detect the body being destroyed during the DropDown modal loop (nil = outside the loop)
    FDroppedDown: Boolean;
    FIconName: string;
    FImageIndex: Integer;
    FImagesLink: TImageListLink;
    FLastCloseTick: Cardinal;
    FShowArrow: Boolean;
    FVariant: TButtonVariant;
    procedure SetShowArrow(AValue: Boolean);

    procedure ContentCommit(ASender: TObject);
    procedure ContentPreview(ASender: TObject);
    function  GetImages: TImageList;
    procedure SetIconName(const AValue: string);
    procedure SetImageIndex(AValue: Integer);
    procedure SetImages(AValue: TImageList);
    procedure SetVariant(AValue: TButtonVariant);
    procedure CMSCUIAExpand(var AMessage: TMessage); message CM_SCUIA_EXPAND;
    procedure CMTextChanged(var AMsg: TMessage); message CM_TEXTCHANGED;
  protected
    /// <summary>Moves the <c>ImageIndex</c> of the linked action to this button.</summary>
    /// <param name="Sender">Action supplying the value.</param>
    /// <param name="CheckDefaults">If True, properties already set are left untouched.</param>
    /// <remarks>
    ///   Caption, enabled, hint and visible are already handled by <c>TControl.ActionChange</c> — only
    ///   <c>ImageIndex</c>, which the action link does not know, is moved here.
    /// </remarks>
    procedure ActionChange(Sender: TObject; CheckDefaults: Boolean); override;
    function  CreateDropContent: TDropDownContent; virtual; abstract;
    procedure DoClick; override;
    procedure DoContentCommit(AContent: TDropDownContent); virtual;
    procedure DoContentPreview(AContent: TDropDownContent); virtual;
    procedure Notification(AComponent: TComponent; AOperation: TOperation); override;
    procedure DoPaintD2D(ACanvas: TD2DCanvas); override;
    // IAccessibleControl — UIA drop-down button (Invoke + ExpandCollapse). Inherited via base-lift by the 4 derived types
    // (TDropDownButton/TListButton/TDropDownTreeViewButton/TDropDownCheckBoxButton).
    // Role/name/value are virtual so derived types can refine them. The drop-down is a blocking modal, so open/close is
    // delegated asynchronously with PostMessage(CM_SCUIA_EXPAND).
    function  UIARole: TUIARole; virtual;
    function  UIAName: string; virtual;
    function  UIAValue: string; virtual;
    function  UIAPatterns: TUIAPatterns; virtual;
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

    /// <summary>F4 and Alt+↓ open the drop-down too — like a combo.</summary>
    procedure KeyDown(var AKey: Word; AShift: TShiftState); override;
    procedure CMWantSpecialKey(var AMsg: TWMKey); message CM_WANTSPECIALKEY;
    /// <summary>Opens by key. The default is <see cref="DropDown"/>.</summary>
    procedure DropDownByKey; virtual;
    /// <summary>Opens the drop-down (popup hosting, modal loop).</summary>
    procedure DropDown; virtual;
    /// <summary>Closes the open drop-down.</summary>
    procedure CloseUp;

    /// <summary>Whether the drop-down is open. Opening and closing are by <see cref="DropDown"/>/<see cref="CloseUp"/>.</summary>
    property DroppedDown: Boolean read FDroppedDown;
  published
    /// <summary>
    ///   Action to link. Caption, hint, enabled and visibility are taken from the action, and clicking runs the
    ///   action.
    /// </summary>
    property Action;
    /// <summary>Text shown on the button.</summary>
    property Caption;
    /// <summary>SVG registry name of the button icon. If <see cref="ImageIndex"/> is valid it takes precedence.</summary>
    property IconName: string read FIconName write SetIconName;
    /// <summary>SVG image list for button icons.</summary>
    property Images: TImageList read GetImages write SetImages;
    /// <summary>Icon index in Images. -1 (default) uses IconName.</summary>
    property ImageIndex: Integer read FImageIndex write SetImageIndex default -1;
    /// <summary>Whether to draw the drop-down arrow at the right end (default True).</summary>
    property ShowArrow: Boolean read FShowArrow write SetShowArrow default True;
    /// <summary>Button appearance variant (default/emphasis/outline and so on). Default <c>bvDefault</c>.</summary>
    property Variant: TButtonVariant read FVariant write SetVariant default bvDefault;
    property Size;
  end;

  TDropDownItems = class;

  /// <summary>Drop-down list item.</summary>
  TDropDownItem = class(TCollectionItem)
  private
    FCaption: string;
    FChecked: Boolean;
    FColor: TColor;
    FEnabled: Boolean;
    FIconName: string;
    FImageIndex: Integer;
    FItems: TDropDownItems;
    FSeparator: Boolean;
    FTag: NativeInt;
    procedure SetItems(AValue: TDropDownItems);
    procedure SetChecked(AValue: Boolean);
    procedure SetEnabled(AValue: Boolean);
    procedure SetIconName(const AValue: string);
    procedure SetCaption(const AValue: string);
    procedure SetColor(AValue: TColor);
    procedure SetImageIndex(AValue: Integer);
  public
    constructor Create(ACollection: TCollection); override;
    destructor Destroy; override;
    /// <summary>Whether it has sub-items — if so this item is not a line to pick but a line opening a submenu.</summary>
    function HasChildren: Boolean;
  published
    /// <summary>Text shown on the item.</summary>
    property Caption: string read FCaption write SetCaption;
    /// <summary>
    ///   Sub-items. If there is even one, hovering this line opens a submenu.
    /// </summary>
    /// <remarks>
    ///   Warning: if there is even one submenu or separator, the drop-down opens as a menu (e.g. AI provider/model
    ///   picker). Then each line's icon, check and disabled state are drawn as the menu's, and the picked line is
    ///   <see cref="TDropDownButton.SelectedItem"/>.
    /// </remarks>
    property Items: TDropDownItems read FItems write SetItems;
    /// <summary>If True, one non-selectable horizontal separator line. Caption and so on are ignored.</summary>
    property Separator: Boolean read FSeparator write FSeparator default False;
    /// <summary>
    ///   Check state. Shown only in <see cref="TDropDownCheckBoxButton"/>.
    /// </summary>
    property Checked: Boolean read FChecked write SetChecked default False;
    /// <summary>Item text color. <c>clNone</c> (default) uses the theme color.</summary>
    property Color: TColor read FColor write SetColor default clNone;
    /// <summary>When False it is drawn gray and cannot be chosen.</summary>
    property Enabled: Boolean read FEnabled write SetEnabled default True;
    /// <summary>SVG registry name of the item icon. If <see cref="ImageIndex"/> is valid it takes precedence.</summary>
    property IconName: string read FIconName write SetIconName;
    /// <summary>Icon index in the drop-down button's Images. -1 (default) uses IconName.</summary>
    property ImageIndex: Integer read FImageIndex write SetImageIndex default -1;
    /// <summary>User data the caller uses freely. The component does not interpret it.</summary>
    property Tag: NativeInt read FTag write FTag default 0;
  end;

  /// <summary>Drop-down list item collection.</summary>
  TDropDownItems = class(TControlOwnedCollection)
  private
    function GetItem(AIndex: Integer): TDropDownItem;
  protected
    { Warning: connects the <c>Changed</c> that items call to repainting — without this override, changing an item's
      caption, color or icon by code left the screen as it was (the default <c>TCollection.Update</c> is empty). }
    procedure Update(AItem: TCollectionItem); override;
  public
    /// <summary>Adds an item with caption and icon.</summary>
    /// <param name="ACaption">Display text.</param>
    /// <param name="AIconName">SVG icon name (optional).</param>
    /// <returns>The added item.</returns>
    function Add(const ACaption: string; const AIconName: string = ''): TDropDownItem;

    /// <summary>Accesses an item by index.</summary>
    property Items[AIndex: Integer]: TDropDownItem read GetItem; default;
  end;

  /// <summary>Drop-down content showing an item list.</summary>
  TDropDownList = class(TDropDownContent)
  private
    FCommittedIndex: Integer;
    FHoverIndex: Integer;
    FScrollHover: Boolean;   // Hover over the scrollbar strip — condition for the common-spec expansion (step 2)
    FScrollTop: Integer;
    { Delta not yet making one notch on high-resolution wheels. Used by <c>WheelNotches</c>. }
    FWheelRem: Integer;
    FSourceItems: TDropDownItems;
    FVisibleRows: Integer;

    function IndexAt(AY: Integer): Integer;
    function MaxScroll: Integer;
    function RowHeightPx: Integer;
    procedure CMMouseLeave(var AMsg: TMessage); message CM_MOUSELEAVE;
  protected
    function  DoMouseWheel(AShift: TShiftState; AWheelDelta: Integer; AMousePos: TPoint): Boolean; override;
    procedure MouseMove(AShift: TShiftState; AX, AY: Integer); override;
    procedure MouseUp(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer); override;
    procedure DoPaintD2D(ACanvas: TD2DCanvas); override;

    // IAccessibleControl — exposes list items (urListItem). Select/Invoke = item selection and commit.
    function  UIAElements: TUIAElements; override;
    procedure UIAElementInvoke(const AId: Integer); override;
    procedure UIAElementSelect(const AId: Integer); override;
  public
    constructor Create(AOwner: TComponent); override;

    /// <summary>Recommended popup size computed from item count, row height and <see cref="VisibleRows"/>.</summary>
    function PreferredSize: TSize; override;

    /// <summary>Index of the last committed item. -1 before commit.</summary>
    property CommittedIndex: Integer read FCommittedIndex;
    /// <summary>Item list to show. The host button passes its own <c>Items</c> (non-owning reference).</summary>
    property SourceItems: TDropDownItems read FSourceItems write FSourceItems;
    /// <summary>Number of rows visible at once without scrolling. With more, a scrollbar appears.</summary>
    property VisibleRows: Integer read FVisibleRows write FVisibleRows;
  end;

  /// <summary>General-purpose drop-down button. Picks one from the Items list.</summary>
  [ComponentPlatforms(pfidWindows)]
  TDropDownButton = class(TCustomDropDownButton)
  private
    FAutoCaption: Boolean;
    FItems: TDropDownItems;
    FMenuPicked: TDropDownItem;
    FSelectedIndex: Integer;
    FSelectedItem: TDropDownItem;
    FVisibleRows: Integer;

    FOnSelect: TNotifyEvent;
    /// <summary>Commits an item — records the selection, changes the caption and raises OnSelect. Used by both the list and menu paths.</summary>
    procedure CommitItem(AItem: TDropDownItem);
    /// <summary>Whether there is a submenu or separator — if so, opens as a menu instead of a list.</summary>
    function  NeedsMenu: Boolean;
    /// <summary>Menu line click — captures the picked item. Warning: creating an anonymous function directly inside a loop
    ///   captures the loop variable as a variable, so every line picks the last item — receive it as an argument to
    ///   capture it separately.</summary>
    function  MenuPick(AItem: TDropDownItem): TNotifyProc;
    procedure ShowAsMenu;
    function  IsItemsStored: Boolean;
  protected
    function  CreateDropContent: TDropDownContent; override;
    procedure DoContentCommit(AContent: TDropDownContent); override;
    procedure SetItems(AValue: TDropDownItems);
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;

    /// <summary>Opens the items — as a menu if there is a submenu or separator, otherwise as a list.</summary>
    procedure DropDown; override;
    /// <summary>Opening by key always unfolds as a menu so that arrows and Enter can pick.</summary>
    procedure DropDownByKey; override;

    /// <summary>Selected top-level item index. -1 if none. Picking a submenu line gives the index of the top-level item holding it.</summary>
    property SelectedIndex: Integer read FSelectedIndex write FSelectedIndex;
    /// <summary>Last picked item (may be a submenu line). nil if never picked.</summary>
    property SelectedItem: TDropDownItem read FSelectedItem;
  published
    /// <summary>Drop-down item list.</summary>
    /// <remarks>
    ///   A setter is required — a published property without a setter fails during DFM streaming with
    ///   EReadError(SReadOnlyProperty) (TCollection is a TPersistent).
    /// </remarks>
    property Items: TDropDownItems read FItems write SetItems stored IsItemsStored;
    /// <summary>Number of rows shown in the drop-down without scrolling (default 8).</summary>
    property VisibleRows: Integer read FVisibleRows write FVisibleRows default 8;
    /// <summary>Whether to change the button text to the item's caption on pick (default True). Turn off if you set the button text yourself.</summary>
    property AutoCaption: Boolean read FAutoCaption write FAutoCaption default True;

    /// <summary>Raised when an item is picked and committed. <see cref="SelectedIndex"/> is already updated.</summary>
    property OnSelect: TNotifyEvent read FOnSelect write FOnSelect;
  end;

  /// <summary>Multi-column list column.</summary>
  TListColumn = class(TCollectionItem)
  private
    FCaption: string;
    FWidth: Integer;
    procedure SetCaption(const AValue: string);
    procedure SetWidth(AValue: Integer);
  public
    constructor Create(ACollection: TCollection); override;
  published
    /// <summary>Column header text.</summary>
    property Caption: string read FCaption write SetCaption;
    /// <summary>Column width (logical px at 96 DPI, default 100).</summary>
    property Width: Integer read FWidth write SetWidth default 100;
  end;

  /// <summary>Collection of <see cref="TListColumn"/>.</summary>
  TListColumns = class(TControlOwnedCollection)
  private
    function GetItem(AIndex: Integer): TListColumn;
  public
    /// <summary>Adds a column with header and width.</summary>
    /// <param name="ACaption">Header text.</param>
    /// <param name="AWidth">Column width (96 DPI logical px, default 100).</param>
    /// <returns>The added column.</returns>
    function Add(const ACaption: string; AWidth: Integer = 100): TListColumn;

    /// <summary>Accesses a column by index.</summary>
    property Items[AIndex: Integer]: TListColumn read GetItem; default;
  end;

  /// <summary>Multi-column list row (cell array).</summary>
  TListRow = class(TCollectionItem)
  private
    FCells: TArray<string>;
    FTag: NativeInt;
  public
    /// <summary>
    ///   Cell texts in column order. If shorter than the column count, the remaining cells are drawn blank.
    /// </summary>
    /// <remarks>Warning: it is a dynamic array, so it is not stored in the <c>.dfm</c> — fill it by code.</remarks>
    property Cells: TArray<string> read FCells write FCells;
    /// <summary>User data the caller uses freely. The component does not interpret it.</summary>
    property Tag: NativeInt read FTag write FTag;
  end;

  /// <summary>Collection of <see cref="TListRow"/>.</summary>
  TListRows = class(TControlOwnedCollection)
  private
    function GetItem(AIndex: Integer): TListRow;
  public
    /// <summary>Adds a row listing cell texts.</summary>
    /// <param name="ACells">Cell texts in column order.</param>
    /// <returns>The added row.</returns>
    function Add(const ACells: array of string): TListRow;

    /// <summary>Accesses a row by index.</summary>
    property Items[AIndex: Integer]: TListRow read GetItem; default;
  end;

  /// <summary>Multi-column list drop-down content (header + rows).</summary>
  TMultiColumnList = class(TDropDownContent)
  private
    FCommittedRow: Integer;
    FHoverRow: Integer;
    FScrollTop: Integer;
    { Delta not yet making one notch on high-resolution wheels. Used by <c>WheelNotches</c>. }
    FWheelRem: Integer;
    FShowHeader: Boolean;
    FSourceColumns: TListColumns;
    FSourceRows: TListRows;
    FVisibleRows: Integer;
    FScrollHover: Boolean;   // Hover over the scrollbar strip — condition for the common-spec expansion (step 2)

    function  HeaderHeightPx: Integer;
    function  MaxScroll: Integer;
    function  RowHeightPx: Integer;
    function  RowAt(AY: Integer): Integer;
    procedure CMMouseLeave(var AMsg: TMessage); message CM_MOUSELEAVE;
  protected
    function  DoMouseWheel(AShift: TShiftState; AWheelDelta: Integer; AMousePos: TPoint): Boolean; override;
    procedure MouseMove(AShift: TShiftState; AX, AY: Integer); override;
    procedure MouseUp(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer); override;
    procedure DoPaintD2D(ACanvas: TD2DCanvas); override;

    // IAccessibleControl — exposes the multi-column list as urDataGrid and each row as urDataItem (name joining cells).
    // Commit is per row (FCommittedRow), so it is exposed as row summary elements instead of per cell.
    function  UIARole: TUIARole; override;
    function  UIAElements: TUIAElements; override;
    procedure UIAElementInvoke(const AId: Integer); override;
    procedure UIAElementSelect(const AId: Integer); override;
  public
    constructor Create(AOwner: TComponent); override;

    /// <summary>Recommended popup size computed from the sum of column widths, row count and header visibility.</summary>
    function PreferredSize: TSize; override;

    /// <summary>Index of the last committed row. -1 before commit.</summary>
    property CommittedRow: Integer read FCommittedRow;
    /// <summary>Whether to show the column header line.</summary>
    property ShowHeader: Boolean read FShowHeader write FShowHeader;
    /// <summary>Column definitions to show. Passed by the host button (non-owning reference).</summary>
    property SourceColumns: TListColumns read FSourceColumns write FSourceColumns;
    /// <summary>Rows to show. Passed by the host button (non-owning reference).</summary>
    property SourceRows: TListRows read FSourceRows write FSourceRows;
    /// <summary>Number of rows visible at once without scrolling.</summary>
    property VisibleRows: Integer read FVisibleRows write FVisibleRows;
  end;

  /// <summary>Multi-column list drop-down button. Row selection.</summary>
  [ComponentPlatforms(pfidWindows)]
  TListButton = class(TCustomDropDownButton)
  private
    FColumns: TListColumns;
    FRows: TListRows;
    FSelectedRow: Integer;
    FShowHeader: Boolean;
    FVisibleRows: Integer;

    FOnSelect: TNotifyEvent;
    procedure SetShowHeader(AValue: Boolean);
    function  IsColumnsStored: Boolean;
    function  IsRowsStored: Boolean;
  protected
    function  CreateDropContent: TDropDownContent; override;
    procedure DoContentCommit(AContent: TDropDownContent); override;
    procedure SetColumns(AValue: TListColumns);
    procedure SetRows(AValue: TListRows);
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;

    /// <summary>Selected row index. -1 if none.</summary>
    property SelectedRow: Integer read FSelectedRow write FSelectedRow;
  published
    /// <summary>Column definitions. Editable in the form designer.</summary>
    property Columns: TListColumns read FColumns write SetColumns stored IsColumnsStored;
    /// <summary>Rows to show. Editable in the form designer.</summary>
    property Rows: TListRows read FRows write SetRows stored IsRowsStored;
    /// <summary>Whether to show the column header line (default False).</summary>
    property ShowHeader: Boolean read FShowHeader write SetShowHeader default False;
    /// <summary>Number of rows shown in the drop-down without scrolling (default 8).</summary>
    property VisibleRows: Integer read FVisibleRows write FVisibleRows default 8;

    /// <summary>Raised when a row is picked and committed. <see cref="SelectedRow"/> is already updated.</summary>
    property OnSelect: TNotifyEvent read FOnSelect write FOnSelect;
  end;

  /// <summary>Drop-down content hosting a tree view. Double-click selects and commits a node.</summary>
  TTreeDropContent = class(TDropDownContent)
  private
    FCommittedNode: TTreeNode;
    FTree: TTreeView;
    procedure TreeNodeDblClick(ANode: TTreeNode);
  protected
    procedure DoPaintD2D(ACanvas: TD2DCanvas); override;

    // IAccessibleControl — delegates to the IAccessibleControl of the hosted TTreeView (reuses the tree's own
    // implementation without reimplementing hierarchy/expansion/selection). The Id space stays the same as
    // FTree.UIAElements.
    function  UIARole: TUIARole; override;
    function  UIAElements: TUIAElements; override;
    procedure UIAElementInvoke(const AId: Integer); override;
    procedure UIAElementSelect(const AId: Integer); override;
    procedure UIAElementExpand(const AId: Integer; AExpand: Boolean); override;
  public
    /// <summary>Creates content by placing an already built tree view inside the popup.</summary>
    /// <param name="ATree">Tree view to host. Ownership is not transferred — the caller keeps it.</param>
    /// <remarks>
    ///   Warning: the popup window is newly created on each open and destroyed on close, so the destructor releases the
    ///   tree's <c>Parent</c>. Otherwise VCL sees it as a child and frees it too.
    /// </remarks>
    constructor CreateHosting(ATree: TTreeView);
    destructor Destroy; override;

    /// <summary>Recommended popup size fitted to the hosted tree's content.</summary>
    function PreferredSize: TSize; override;

    /// <summary>Node committed by double-click. nil before commit.</summary>
    property CommittedNode: TTreeNode read FCommittedNode;
  end;

  /// <summary>Tree view drop-down button. Selects from tree nodes.</summary>
  [ComponentPlatforms(pfidWindows)]
  TDropDownTreeViewButton = class(TCustomDropDownButton)
  private
    FSelectedNode: TTreeNode;
    FTree: TTreeView;

    FOnSelect: TNotifyEvent;
    function  GetRootNodes: TTreeNodes;
  protected
    function  CreateDropContent: TDropDownContent; override;
    procedure DoContentCommit(AContent: TDropDownContent); override;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;

    /// <summary>Currently selected node (nil if none). A read-only object reference, so not streamed.</summary>
    property SelectedNode: TTreeNode read FSelectedNode;
  published
    /// <summary>
    ///   Root nodes of the drop-down tree. Editable in the form designer.
    /// </summary>
    /// <remarks>
    ///   Warning: the internal tree view is the real owner — this just exposes that collection as is.
    ///   A collection property is streamed even with only a read specifier (items are filled into the existing
    ///   collection, not a value assigned).
    /// </remarks>
    property RootNodes: TTreeNodes read GetRootNodes;
    /// <summary>Raised when a node is picked and committed. <see cref="SelectedNode"/> is already updated.</summary>
    property OnSelect: TNotifyEvent read FOnSelect write FOnSelect;
  end;

  /// <summary>Checkbox item list content. Click toggles (does not close).
  /// Has a fixed footer at the bottom (select all/clear all) — the footer stays even when many rows scroll.</summary>
  TCheckDropList = class(TDropDownContent)
  private
    FFooterHover: Integer;
    FHoverIndex: Integer;
    FScrollHover: Boolean;   // Hover over the scrollbar strip — condition for the common-spec expansion (step 2)
    FScrollTop: Integer;
    { Delta not yet making one notch on high-resolution wheels. Used by <c>WheelNotches</c>. }
    FWheelRem: Integer;
    FSourceItems: TDropDownItems;
    FVisibleRows: Integer;

    function  FooterButtonAt(AX, AY: Integer): Integer;
    function  FooterHeightPx: Integer;
    function  IndexAt(AY: Integer): Integer;
    function  ListViewBottom: Integer;
    function  MaxScroll: Integer;
    function  RowHeightPx: Integer;
    procedure SetAllChecked(AValue: Boolean);
    procedure CMMouseLeave(var AMsg: TMessage); message CM_MOUSELEAVE;
  protected
    function  DoMouseWheel(AShift: TShiftState; AWheelDelta: Integer; AMousePos: TPoint): Boolean; override;
    procedure MouseMove(AShift: TShiftState; AX, AY: Integer); override;
    procedure MouseUp(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer); override;
    procedure DoPaintD2D(ACanvas: TD2DCanvas); override;

    // IAccessibleControl — exposes check items (urListItem + Checked). Toggle/Invoke = check toggle.
    // A checklist has no persistent selection state (expressed by checks), so Select is a no-op.
    function  UIAElements: TUIAElements; override;
    procedure UIAElementInvoke(const AId: Integer); override;
    procedure UIAElementToggle(const AId: Integer); override;
  public
    constructor Create(AOwner: TComponent); override;

    /// <summary>Recommended popup size adding item count, <see cref="VisibleRows"/> and fixed footer height.</summary>
    function PreferredSize: TSize; override;

    /// <summary>Item list to show. Passed by the host button (non-owning reference).</summary>
    property SourceItems: TDropDownItems read FSourceItems write FSourceItems;
    /// <summary>Number of rows visible at once without scrolling. The footer is always visible regardless of scrolling.</summary>
    property VisibleRows: Integer read FVisibleRows write FVisibleRows;
  end;

  /// <summary>Checkbox drop-down button (multiple selection). Queries checked items.</summary>
  [ComponentPlatforms(pfidWindows)]
  TDropDownCheckBoxButton = class(TCustomDropDownButton)
  private
    FItems: TDropDownItems;
    FVisibleRows: Integer;

    FOnCheckChange: TNotifyEvent;
    function  IsItemsStored: Boolean;
  protected
    function  CreateDropContent: TDropDownContent; override;
    procedure DoContentPreview(AContent: TDropDownContent); override;
    procedure SetItems(AValue: TDropDownItems);
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;

    /// <summary>Number of checked items.</summary>
    function CheckedCount: Integer;
    /// <summary>Array of checked item captions.</summary>
    function CheckedCaptions: TArray<string>;
  published
    /// <summary>Items of the check list. Editable in the form designer.</summary>
    property Items: TDropDownItems read FItems write SetItems stored IsItemsStored;
    /// <summary>Number of rows shown in the drop-down without scrolling (default 8).</summary>
    property VisibleRows: Integer read FVisibleRows write FVisibleRows default 8;

    /// <summary>
    ///   Raised whenever a check state changes. Comes several times while the drop-down is open
    ///   (a check list is a UI for turning several on and off, not for picking one and closing).
    /// </summary>
    property OnCheckChange: TNotifyEvent read FOnCheckChange write FOnCheckChange;
  end;

implementation

{$REGION 'uses'}
uses
  System.Lang,
  Vcl.ButtonRender,
  Vcl.ScrollBarRenderer,
  Vcl.Themes,
  Vcl.PopupControl,
  Vcl.Bar,            { TMenuItems — 하위 메뉴·구분선이 있으면 메뉴로 연다(TDropDownButton.ShowAsMenu) }
  Vcl.Bar.Popup,      { ShowBarPopupItems }
  Vcl.UIAutomation,   { UIA_*PropertyId · ExpandCollapseState_* }
  Vcl.Svg,
  System.Utils;
{$ENDREGION}

const
  CDropArrowAreaW = 20;

{$REGION 'TDropDownContent'}

procedure TDropDownContent.CloseDropDown;
begin
  if Assigned(FOnRequestClose) then
  begin
    FOnRequestClose(Self);
  end;

  if (Parent <> nil) and (Parent is TPopupControl) then
  begin
    TPopupControl(Parent).ClosePopup;
  end;
end;

procedure TDropDownContent.DoCommit;
begin
  if Assigned(FOnCommit) then
  begin
    FOnCommit(Self);
  end;

  CloseDropDown;
end;

procedure TDropDownContent.DoPreview;
begin
  if Assigned(FOnPreview) then
  begin
    FOnPreview(Self);
  end;
end;

procedure TDropDownContent.KeyDown(var AKey: Word; AShift: TShiftState);
begin
  if AKey = VK_ESCAPE then
  begin
    CloseDropDown;
    Exit;
  end;

  inherited;
end;

function TDropDownContent.UIARole: TUIARole;
begin
  // 기본 콘텐츠 = 항목 목록형. 파생(다컬럼=urDataGrid / 트리=urTree)이 필요시 override.
  Result := urList;
end;

function TDropDownContent.UIAName: string;
begin
  Result := Name;
end;

function TDropDownContent.UIAValue: string;
begin
  Result := '';
end;

function TDropDownContent.UIAPatterns: TUIAPatterns;
begin
  Result := [upSelection];
end;

function TDropDownContent.UIAEnabled: Boolean;
begin
  Result := Enabled;
end;

procedure TDropDownContent.UIAInvoke;
begin
  // 콘텐츠 루트 자체는 Invoke 대상 아님(항목이 Invoke 대상) — no-op.
end;

function TDropDownContent.UIAToggleState: TUIAToggle;
begin
  Result := utOff;
end;

procedure TDropDownContent.UIAToggle;
begin
  // Toggle 패턴 미지원 — no-op.
end;

function TDropDownContent.UIAReadOnly: Boolean;
begin
  // Value 패턴 미광고 — 항상 읽기 전용.
  Result := True;
end;

procedure TDropDownContent.UIASetValue(const AValue: string);
begin
  // Value 패턴 미지원 — no-op.
end;

function TDropDownContent.UIAElements: TUIAElements;
begin
  // 파생 콘텐츠가 항목(리스트 항목/행/노드/체크 항목)을 노출하도록 override. 베이스는 빈 목록.
  Result := nil;
end;

procedure TDropDownContent.UIAElementInvoke(const AId: Integer);
begin
  // 파생이 항목 확정/실행을 override.
end;

procedure TDropDownContent.UIAElementSelect(const AId: Integer);
begin
  // 파생이 항목 선택을 override.
end;

procedure TDropDownContent.UIAElementExpand(const AId: Integer; AExpand: Boolean);
begin
  // 파생(트리)이 노드 확장/축소를 override.
end;

function TDropDownContent.UIASelected: Boolean;
begin
  Result := False;
end;

procedure TDropDownContent.UIASelectSelf;
begin
  // 선택 항목형 컨트롤 아님 — no-op.
end;

procedure TDropDownContent.UIAElementToggle(const AId: Integer);
begin
  // 파생(체크리스트)이 항목 체크 토글을 override.
end;

function TDropDownContent.UIARange: TUIARange;
begin
  Result := Default(TUIARange);
end;

procedure TDropDownContent.UIARangeSetValue(const AValue: Double);
begin
  // RangeValue 패턴 미지원 — no-op.
end;

function TDropDownContent.UIAExpanded: Boolean;
begin
  Result := False;
end;

procedure TDropDownContent.UIAExpandSelf(const AExpand: Boolean);
begin
  // 콘텐츠는 이미 열린 팝업 내부 — 루트 확장/축소 개념 없음(no-op).
end;

{$ENDREGION}

{$REGION 'TCustomDropDownButton'}

procedure TCustomDropDownButton.SetShowArrow(AValue: Boolean);
begin
  if FShowArrow <> AValue then
  begin
    FShowArrow := AValue;
    Invalidate;   { 값만 바꾸고 끝내지 않는다 — 코드로 바꿔도 화면이 그대로이던 자리 }
  end;
end;

constructor TCustomDropDownButton.Create(AOwner: TComponent);
begin
  inherited;

  FImageIndex := -1;
  FImagesLink := TImageListLink.Create(Self);
  FShowArrow := True;
  FVariant := bvDefault;
  Width := 120;
  Height := 28;
end;

destructor TCustomDropDownButton.Destroy;
begin
  { DropDown 모달 루프 도중 호스트 폼이 닫혀 본체가 파괴되면 스택의 생존 플래그를 끈다 —
    루프 복귀 후 finally 가 이미 해제된 Self 필드를 만지지 않도록. }
  if FAliveFlag <> nil then
  begin
    FAliveFlag^ := False;
  end;

  FreeAndNil(FImagesLink);
  inherited;
end;

function TCustomDropDownButton.GetImages: TImageList;
begin
  Result := FImagesLink.Images;
end;

procedure TCustomDropDownButton.SetImages(AValue: TImageList);
begin
  FImagesLink.Images := AValue;
end;

procedure TCustomDropDownButton.SetImageIndex(AValue: Integer);
begin
  if FImageIndex <> AValue then
  begin
    FImageIndex := AValue;
    Invalidate;
  end;
end;

procedure TCustomDropDownButton.Notification(AComponent: TComponent; AOperation: TOperation);
begin
  inherited;
  if Assigned(FImagesLink) then
  begin
    FImagesLink.HandleNotification(AComponent, AOperation);
  end;
end;

procedure TCustomDropDownButton.CloseUp;
begin
  if FActivePopup <> nil then
  begin
    TPopupControl(FActivePopup).ClosePopup;
  end;
end;

procedure TCustomDropDownButton.ContentCommit(ASender: TObject);
begin
  DoContentCommit(ASender as TDropDownContent);
end;

procedure TCustomDropDownButton.ContentPreview(ASender: TObject);
begin
  DoContentPreview(ASender as TDropDownContent);
end;

procedure TCustomDropDownButton.DoClick;
begin
  // 직전 닫힘(버튼 재클릭으로 인한 비활성 닫힘) 직후면 재오픈하지 않음 → 토글 닫기
  if GetTickCount - FLastCloseTick < 250 then
  begin
    FLastCloseTick := 0;
    Exit;
  end;

  DropDown;
end;

procedure TCustomDropDownButton.DoContentCommit(AContent: TDropDownContent);
begin
  // 서브클래스가 콘텐츠 타입 값을 읽어 적용
end;

procedure TCustomDropDownButton.DoContentPreview(AContent: TDropDownContent);
begin
  // 서브클래스가 라이브 미리보기 반영
end;

procedure TCustomDropDownButton.CMWantSpecialKey(var AMsg: TWMKey);
begin
  inherited;

  { 열려 있는 동안 포커스는 이 버튼에 있다 — Esc 는 취소 단추가 아니라 열린 것의 것이다 }
  if FDroppedDown and (AMsg.CharCode = VK_ESCAPE) then
  begin
    AMsg.Result := 1;
  end;
end;

procedure TCustomDropDownButton.DropDownByKey;
begin
  DropDown;
end;

procedure TCustomDropDownButton.KeyDown(var AKey: Word; AShift: TShiftState);
begin
  if FDroppedDown and ((AKey = VK_ESCAPE) or (AKey = VK_F4)) then
  begin
    AKey := 0;
    CloseUp;

    Exit;
  end;

  inherited;

  if ((AKey = VK_F4) and (AShift * [ssShift, ssCtrl, ssAlt] = [])) or
    ((AKey = VK_DOWN) and (AShift * [ssShift, ssCtrl, ssAlt] = [ssAlt])) then
  begin
    AKey := 0;
    DropDownByKey;
  end;
end;

procedure TCustomDropDownButton.DropDown;
begin
  if FDroppedDown then
  begin
    Exit;
  end;

  var LContent := CreateDropContent;
  if LContent = nil then
  begin
    Exit;
  end;

  LContent.OnPreview := ContentPreview;
  LContent.OnCommit := ContentCommit;

  var LSz := LContent.PreferredSize;
  LContent.SetBounds(0, 0, LSz.cx, LSz.cy);

  var LPopup := TPopupControl.CreatePopup(LContent);
  FActivePopup := LPopup;

  { ShowAt 은 자체 모달 루프(Application.HandleMessage)를 돈다. 그 도중 호스트 폼이 닫히면
    본체(Self)가 파괴될 수 있으므로 스택 지역 생존 플래그로 감지한다. 파괴되면 Self 필드
    (FActivePopup/FDroppedDown/FLastCloseTick)와 Invalidate(가상)는 만지지 않는다.
    LContent/LPopup(둘 다 Owner=nil)은 지역 참조이므로 항상 해제해 누수를 막는다.
    재진입 대비 이전 플래그 저장/복원. }
  var LPrevFlag := FAliveFlag;
  var LAlive := True;
  FAliveFlag := @LAlive;
  try
    FDroppedDown := True;
    Invalidate;
    { 주의: 목록이 열린 것을 알리지 않으면 스크린리더가 항목을 찾으러 가지 않는다. }
    NotifyUIAProperty(UIA_ExpandCollapseExpandCollapseStatePropertyId,
      Ord(ExpandCollapseState_Collapsed), Ord(ExpandCollapseState_Expanded));

    var LPt := ClientToScreen(Point(0, Height + 2));
    LPopup.AnchorHeight := Height + 4;
    LPopup.Opener := Self;   { 이 컨트롤의 창 안에 띄운다 }
    LPopup.ShowAt(LPt.X, LPt.Y);
  finally
    // AV 회피: 팝업 Free 전 콘텐츠 분리 (Self 생존 여부와 무관하게 지역 객체 정리)
    LContent.Parent := nil;
    LContent.OnPreview := nil;
    LContent.OnCommit := nil;
    LPopup.Free;
    LContent.Free;

    if LAlive then
    begin
      FAliveFlag := LPrevFlag;
      FActivePopup := nil;
      FDroppedDown := False;
      FLastCloseTick := GetTickCount;
      Invalidate;
      NotifyUIAProperty(UIA_ExpandCollapseExpandCollapseStatePropertyId,
        Ord(ExpandCollapseState_Expanded), Ord(ExpandCollapseState_Collapsed));
    end;
  end;
end;

procedure TCustomDropDownButton.DoPaintD2D(ACanvas: TD2DCanvas);
begin
  { 둥근 모서리 바깥을 부모색으로 먼저 덮는다 — 안 덮으면 네 귀퉁이에 직전 내용이 남는다. }
  D2D.Clear(ParentBgColor);

  var LRect := ClientRect;
  var LState := ButtonState;
  var LColors := ButtonColors(FVariant, LState, Enabled);
  var LStyle := ResolvedStyle(LState);

  { variant 자체를 파트 축으로 노출 — StyleClass 축과 별개로 프리셋이
    variant 별로(::primary/::danger 등) 색을 지정할 수 있다. 미지정 시
    ButtonColors 리터럴 그대로 폴백(회귀 0). }
  var LVariantStyle := ResolvedPartStyle(LowerCase(FVariant.ToString), LState);

  var LM := ButtonMetrics(Size);
  var LRadius := MulDiv(LM.Radius, FCurrentPPI, 96);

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
  var LBorder: TColor;
  if ResolveStyleColor(LStyle.BorderColor, PickColor(LVariantStyle.BorderColor, LColors.Border), LBorder) then
  begin
    if LRadius > 0 then
    begin
      D2D.DrawRoundRectOutline(LRect, LRadius, LBorder, 1.0, 1.0);
    end
    else
    begin
      D2D.DrawRect(LRect, LBorder, 1.0, 1.0);
    end;
  end;

  { 텍스트색 + 콘텐츠 + 화살표 — StyleClass Fg 우선, 그다음 variant 파트, 미지정 시 Variant 색 }
  var LFgDraw: Boolean;
  var LFg := StyleTextColor(LStyle, PickColor(LVariantStyle.Fg, LColors.Fg), LFgDraw);
  if LFgDraw then
  begin
    var LArrowW := 0;
    if FShowArrow then
    begin
      LArrowW := MulDiv(CDropArrowAreaW, FCurrentPPI, 96);
    end;

    var LIconSz := MulDiv(LM.IconSize, FCurrentPPI, 96);
    var LGap := MulDiv(LM.Gap, FCurrentPPI, 96);
    var LPadH := MulDiv(LM.PadH, FCurrentPPI, 96);
    var LPadV := MulDiv(LM.PadV, FCurrentPPI, 96);
    var LContentRect := Rect(LRect.Left, LRect.Top, LRect.Right - LArrowW, LRect.Bottom);

    { Images/ImageIndex 우선 — 유효하면 해당 아이콘을 직접 전달 }
    var LBtnIcon := ItemIcon(FImagesLink.Images, FImageIndex, FIconName);
    DrawButtonContent(D2D, LContentRect, bdIconText, ipLeft,
      FIconName, Caption, '',
      LIconSz, LGap, Rect(LPadH, LPadV, LPadH, LPadV), LFg, LFg,
      Font.Name, PickInt(LStyle.FontSize, Font.Size), LBtnIcon, False, False, Enabled);

    if FShowArrow then
    begin
      DrawDropChevron(D2D, LRect, Theme('text.secondary'), FCurrentPPI);
    end;

    { 포커스 — TButton·TToggleButton 과 <b>같은</b> 표시(글자색 점선).
      주의: 이 블록이 없으면 드롭다운 버튼 4종이 탭을 받아도 화면이 그대로다. }
    if Focused and Enabled then
    begin
      var LInset := MulDiv(3, FCurrentPPI, 96);
      D2D.DrawFocusRect(Rect(LRect.Left + LInset, LRect.Top + LInset,
        LRect.Right - LInset, LRect.Bottom - LInset), LFg, 0.55);
    end;
  end;
end;

procedure TCustomDropDownButton.ActionChange(Sender: TObject; CheckDefaults: Boolean);
begin
  inherited;

  if not (Sender is TCustomAction) then
  begin
    Exit;
  end;

  var LAct := TCustomAction(Sender);

  { TControl.ActionChange 가 Caption/Enabled/Visible/Hint 를 이미 처리했다. }
  if not CheckDefaults or (FImageIndex = -1) then
  begin
    ImageIndex := LAct.ImageIndex;
  end;

  if (LAct.ImageName <> '') and (not CheckDefaults or (IconName = '')) then
  begin
    IconName := LAct.ImageName;
  end;
end;

procedure TCustomDropDownButton.CMTextChanged(var AMsg: TMessage);
begin
  inherited;

  Invalidate;
end;

procedure TCustomDropDownButton.SetIconName(const AValue: string);
begin
  if FIconName <> AValue then
  begin
    FIconName := AValue;
    Invalidate;
  end;
end;

procedure TCustomDropDownButton.SetVariant(AValue: TButtonVariant);
begin
  if FVariant <> AValue then
  begin
    FVariant := AValue;
    Invalidate;
  end;
end;

function TCustomDropDownButton.UIARole: TUIARole;
begin
  // split 버튼 개념(분리된 메인/화살표)이 없는 단일 드롭다운 버튼 → urButton.
  Result := urButton;
end;

function TCustomDropDownButton.UIAName: string;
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

function TCustomDropDownButton.UIAValue: string;
begin
  // 현재 선택을 반영하는 캡션(파생이 DoContentCommit 에서 갱신).
  Result := Caption;
end;

function TCustomDropDownButton.UIAPatterns: TUIAPatterns;
begin
  Result := [upInvoke, upExpandCollapse];
end;

function TCustomDropDownButton.UIAEnabled: Boolean;
begin
  Result := Enabled;
end;

procedure TCustomDropDownButton.UIAInvoke;
begin
  // 드롭다운 버튼의 주 동작 = 드롭다운 열기. DropDown 은 블로킹 모달 루프라 직접 호출하면
  // UIA 스레드가 hang 되므로, ExpandSelf 와 동일하게 PostMessage 로 비동기 위임한다.
  // 마우스 경로(DoClick)는 비활성 시 발생하지 않으므로 UIA 오픈도 동일하게 차단.
  if not Enabled then
  begin
    Exit;
  end;

  if not HandleAllocated then
  begin
    Exit;
  end;

  PostMessage(Handle, CM_SCUIA_EXPAND, WPARAM(Ord(True)), 0);
end;

function TCustomDropDownButton.UIAToggleState: TUIAToggle;
begin
  Result := utOff;
end;

procedure TCustomDropDownButton.UIAToggle;
begin
  // Toggle 패턴 미지원 — 무동작.
end;

function TCustomDropDownButton.UIAReadOnly: Boolean;
begin
  // Value 패턴 미광고(고정 선택형) — 항상 읽기 전용.
  Result := True;
end;

procedure TCustomDropDownButton.UIASetValue(const AValue: string);
begin
  // Value 패턴 미지원 — 무동작.
end;

function TCustomDropDownButton.UIAElements: TUIAElements;
begin
  // 드롭다운 콘텐츠(리스트/트리/체크리스트) 항목의 UIA 노출은 백로그 — 루트 역할 + Expand 만 제공.
  Result := nil;
end;

procedure TCustomDropDownButton.UIAElementInvoke(const AId: Integer);
begin
  // 내부 요소 미노출(no-op).
end;

procedure TCustomDropDownButton.UIAElementSelect(const AId: Integer);
begin
  // 내부 요소 미노출(no-op).
end;

procedure TCustomDropDownButton.UIAElementExpand(const AId: Integer; AExpand: Boolean);
begin
  // 내부 요소 미노출(no-op).
end;

function TCustomDropDownButton.UIASelected: Boolean;
begin
  Result := False;
end;

procedure TCustomDropDownButton.UIASelectSelf;
begin
  // 선택 항목형 컨트롤 아님(no-op).
end;

procedure TCustomDropDownButton.UIAElementToggle(const AId: Integer);
begin
  // 내부 요소 미노출(no-op).
end;

function TCustomDropDownButton.UIARange: TUIARange;
begin
  Result := Default(TUIARange);
end;

procedure TCustomDropDownButton.UIARangeSetValue(const AValue: Double);
begin
  // RangeValue 패턴 미지원 — 무동작.
end;

function TCustomDropDownButton.UIAExpanded: Boolean;
begin
  Result := FDroppedDown;
end;

procedure TCustomDropDownButton.UIAExpandSelf(const AExpand: Boolean);
begin
  // 주의: 블로킹 금지: DropDown 은 ShowAt 의 모달 루프로 팝업이 닫힐 때까지 반환하지 않는다.
  // UIAExpandSelf 는 RunMain(TThread.Synchronize) 안에서 실행되므로 여기서 직접 열면 UIA 스레드가
  // hang 된다. PostMessage 로 메인 스레드에 위임하고 즉시 반환한다.
  // 마우스 경로(DoClick)는 비활성 시 발생하지 않으므로 UIA 오픈/클로즈도 동일하게 차단.
  if not Enabled then
  begin
    Exit;
  end;

  if not HandleAllocated then
  begin
    Exit;
  end;

  PostMessage(Handle, CM_SCUIA_EXPAND, WPARAM(Ord(AExpand)), 0);
end;

procedure TCustomDropDownButton.CMSCUIAExpand(var AMessage: TMessage);
begin
  // UIAExpandSelf/UIAInvoke 가 PostMessage 로 위임한 지연 오픈/클로즈 처리(메인 스레드 실행).
  // 여기서 도는 DropDown 의 모달 루프는 메인 스레드 소유이므로 UIA 스레드와 무관하다.
  // 마우스 경로(DoClick)는 비활성 시 발생하지 않으므로 UIA 오픈/클로즈도 동일하게 차단.
  if not Enabled then
  begin
    Exit;
  end;

  if AMessage.WParam <> 0 then
  begin
    // Expand: 이미 열려 있으면 no-op(중복 방지).
    if not FDroppedDown then
    begin
      DropDown;
    end;
  end
  else
  begin
    // Collapse: 열려 있을 때만 닫는다.
    if FActivePopup <> nil then
    begin
      CloseUp;
    end;
  end;
end;

{$ENDREGION}

{$REGION 'TDropDownItem'}

procedure TDropDownItem.SetCaption(const AValue: string);
begin
  if FCaption <> AValue then
  begin
    FCaption := AValue;
    Changed(True);          { 글자 폭이 달라진다 — 배치까지 }
  end;
end;

procedure TDropDownItem.SetColor(AValue: TColor);
begin
  if FColor <> AValue then
  begin
    FColor := AValue;
    Changed(False);
  end;
end;

procedure TDropDownItem.SetImageIndex(AValue: Integer);
begin
  if FImageIndex <> AValue then
  begin
    FImageIndex := AValue;
    Changed(False);
  end;
end;

procedure TDropDownItem.SetChecked(AValue: Boolean);
begin
  if FChecked <> AValue then
  begin
    FChecked := AValue;
    Changed(False);   { 컬렉션의 Update 가 소유 컨트롤을 다시 그린다 }
  end;
end;

procedure TDropDownItem.SetEnabled(AValue: Boolean);
begin
  if FEnabled <> AValue then
  begin
    FEnabled := AValue;
    Changed(False);   { 컬렉션의 Update 가 소유 컨트롤을 다시 그린다 }
  end;
end;

procedure TDropDownItem.SetIconName(const AValue: string);
begin
  if FIconName <> AValue then
  begin
    FIconName := AValue;
    Changed(False);   { 컬렉션의 Update 가 소유 컨트롤을 다시 그린다 }
  end;
end;

constructor TDropDownItem.Create(ACollection: TCollection);
begin
  inherited;

  FColor := clNone;
  FEnabled := True;
  FImageIndex := -1;
  FItems := TDropDownItems.Create(Self, TDropDownItem);
end;

destructor TDropDownItem.Destroy;
begin
  FItems.Free;

  inherited;
end;

function TDropDownItem.HasChildren: Boolean;
begin
  Result := FItems.Count > 0;
end;

procedure TDropDownItem.SetItems(AValue: TDropDownItems);
begin
  FItems.Assign(AValue);
end;

{$ENDREGION}

{$REGION 'TDropDownItems'}

function TDropDownItems.Add(const ACaption: string; const AIconName: string): TDropDownItem;
begin
  Result := TDropDownItem(inherited Add);
  Result.FCaption := ACaption;
  Result.FIconName := AIconName;
end;

procedure TDropDownItems.Update(AItem: TCollectionItem);
begin
  inherited Update(AItem);

  { 소유자는 드롭다운 계열 컨트롤이다 — 목록을 다시 그리게 한다. }
  var LOwner := GetOwner;
  if LOwner is TControl then
  begin
    TControl(LOwner).Invalidate;
  end;
end;

function TDropDownItems.GetItem(AIndex: Integer): TDropDownItem;
begin
  Result := TDropDownItem(inherited Items[AIndex]);
end;

{$ENDREGION}

{$REGION 'TDropDownList'}

const
  CDDRowH   = 26;
  CDDPadH   = 10;
  CDDIconSz = 16;

constructor TDropDownList.Create(AOwner: TComponent);
begin
  inherited;

  FCommittedIndex := -1;   // -1=미커밋. 0 초기화 시 UIA Selected 가 항목0을 항상 True 로 오보고
  FVisibleRows := 8;
end;

function TDropDownList.RowHeightPx: Integer;
begin
  Result := MulDiv(CDDRowH, FCurrentPPI, 96);
end;

function TDropDownList.MaxScroll: Integer;
begin
  var LCount := 0;

  if FSourceItems <> nil then
  begin
    LCount := FSourceItems.Count;
  end;

  Result := LCount * RowHeightPx - (Height - MulDiv(8, FCurrentPPI, 96));

  if Result < 0 then
  begin
    Result := 0;
  end;
end;

function TDropDownList.IndexAt(AY: Integer): Integer;
begin
  if (FSourceItems = nil) or (RowHeightPx <= 0) then
  begin
    Exit(-1);
  end;

  Result := (AY + FScrollTop) div RowHeightPx;

  if (Result < 0) or (Result >= FSourceItems.Count) then
  begin
    Result := -1;
  end;
end;

function TDropDownList.PreferredSize: TSize;
begin
  Result.cx := MulDiv(160, FCurrentPPI, 96);

  var LCount := 0;

  if FSourceItems <> nil then
  begin
    LCount := FSourceItems.Count;
  end;

  var LShown := LCount;

  if (FVisibleRows > 0) and (LShown > FVisibleRows) then
  begin
    LShown := FVisibleRows;
  end;

  Result.cy := LShown * RowHeightPx + MulDiv(8, FCurrentPPI, 96);
end;

function TDropDownList.DoMouseWheel(AShift: TShiftState; AWheelDelta: Integer; AMousePos: TPoint): Boolean;
begin
  var LMax := MaxScroll;

  if LMax > 0 then
  begin
    FScrollTop := FScrollTop - WheelNotches(FWheelRem, AWheelDelta) * RowHeightPx;

    if FScrollTop < 0 then
    begin
      FScrollTop := 0;
    end;

    if FScrollTop > LMax then
    begin
      FScrollTop := LMax;
    end;

    Invalidate;
    Exit(True);
  end;

  Result := inherited DoMouseWheel(AShift, AWheelDelta, AMousePos);
end;

procedure TDropDownList.CMMouseLeave(var AMsg: TMessage);
begin

  if FScrollHover then
  begin
    FScrollHover := False;
    Invalidate;
  end;
  inherited;

  if FHoverIndex >= 0 then
  begin
    FHoverIndex := -1;
    ChangeHotPart(NO_PART);
    Invalidate;
  end;
end;

procedure TDropDownList.MouseMove(AShift: TShiftState; AX, AY: Integer);
begin

  { 스크롤바 띠 호버 — 공용 규격의 2단계(트랙+화살표) 전환 조건.
    다른 모든 컨트롤과 동일하게 동작해야 하므로 팝업도 예외를 두지 않는다.
    주의: 확장된 동안은 넓어진 띠로 잰다 — 얇은 띠로 재면 넓어진 쪽으로 옮기는 순간 접힌다. }
  var LBarW := TScrollBarRenderer.BarThickness(FCurrentPPI);
  if FScrollHover then
  begin
    LBarW := TScrollBarRenderer.ExpandedThickness(FCurrentPPI);
  end;

  var LOnBar := (MaxScroll > 0) and (AX >= Width - LBarW - MulDiv(2, FCurrentPPI, 96));
  if LOnBar <> FScrollHover then
  begin
    FScrollHover := LOnBar;
    Invalidate;
  end;
  inherited;

  var LIdx := IndexAt(AY);

  if LIdx <> FHoverIndex then
  begin
    FHoverIndex := LIdx;
    ChangeHotPart(LIdx);   { 항목 인덱스가 곧 부분 ID — "없음"인 -1 이 NO_PART 와 맞는다 }
    Invalidate;
  end;
end;

procedure TDropDownList.MouseUp(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer);
begin
  inherited;

  if AButton = mbLeft then
  begin
    var LIdx := IndexAt(AY);

    if (LIdx >= 0) and FSourceItems[LIdx].Enabled then
    begin
      FCommittedIndex := LIdx;
      DoCommit;
    end;
  end;
end;

procedure TDropDownList.DoPaintD2D(ACanvas: TD2DCanvas);
begin
  var LStyle := ResolvedStyle(ssNormal);
  var LBg: TColor;
  ResolveStyleColor(LStyle.Bg, Theme('menu.bg'), LBg);
  D2D.Clear(LBg);

  var LRowH   := RowHeightPx;
  var LPad    := MulDiv(CDDPadH, FCurrentPPI, 96);
  var LIconSz := MulDiv(CDDIconSz, FCurrentPPI, 96);
  var LTop    := MulDiv(4, FCurrentPPI, 96);

  D2D.SetFont(Font.Name, Font.Size);

  { 항목 색 — 루프 밖에서 상태당 1회만 해석(핫패스, TSegmentedButton 과 동일 패턴) }
  var LItemStyle := ResolvedPartStyle('item', ssNormal);
  var LFgNormal: TColor;
  ResolveStyleColor(LItemStyle.Fg, Theme('menu.item.fg'), LFgNormal);
  var LItemDisabledStyle := ResolvedPartStyle('item', ssDisabled);
  var LFgDisabled: TColor;
  ResolveStyleColor(LItemDisabledStyle.Fg, Theme('menu.item.disabled.fg'), LFgDisabled);
  var LItemHoverStyle := ResolvedPartStyle('item', ssHover);
  var LHoverBg: TColor;
  ResolveStyleColor(LItemHoverStyle.Bg, Theme('menu.item.hover.bg'), LHoverBg);

  { 행 렌더링 — 클립 영역 안에서 FScrollTop 오프셋 적용 }
  var LClipRect := Rect(0, LTop, Width, Height - LTop);
  D2D.PushClip(LClipRect);

  if FSourceItems <> nil then
  begin
    for var I := 0 to FSourceItems.Count - 1 do
    begin
      var LItem    := FSourceItems[I];
      var LRowTop  := LTop + I * LRowH - FScrollTop;
      var LRowRect := Rect(0, LRowTop, Width, LRowTop + LRowH);

      { hover 배경은 진행률만큼 차오르고 빠진다. }
      if LItem.Enabled then
      begin
        var LHoverT := PartHoverAlpha(I);
        if LHoverT > 0.001 then
        begin
          D2D.FillRect(LRowRect, LHoverBg, LHoverT);
        end;
      end;

      var LFg := LFgNormal;

      if not LItem.Enabled then
      begin
        LFg := LFgDisabled;
      end;

      var LX  := LPad;
      var LCY := LRowRect.Top + (LRowH - LIconSz) div 2;

      { 색 스와치 }
      if LItem.Color <> clNone then
      begin
        D2D.FillRoundRect(Rect(LX, LCY, LX + LIconSz, LCY + LIconSz), MulDiv(3, FCurrentPPI, 96), LItem.Color);
        LX := LX + LIconSz + MulDiv(6, FCurrentPPI, 96);
      end
      else
      begin
        { 아이콘 — Images/ImageIndex 우선, 미지정 시 IconName(레지스트리) }
        var LIcon := ItemIcon(Images, LItem.ImageIndex, LItem.IconName);
        if LIcon <> nil then
        begin
          LIcon.DrawState(D2D, LX, LCY, LIconSz, LFg, LItem.Enabled);
          LX := LX + LIconSz + MulDiv(6, FCurrentPPI, 96);
        end;
      end;

      { 캡션 }
      D2D.DrawTextRect(Rect(LX, LRowRect.Top, Width - LPad, LRowRect.Bottom), LItem.Caption, taLeftJustify, LFg);

      { 체크 표시 }
      if LItem.Checked then
      begin
        D2D.DrawTextRect(Rect(Width - LPad - LIconSz, LRowRect.Top, Width - LPad, LRowRect.Bottom),
          'v', taCenter, Theme('accent'));
      end;
    end;
  end;

  D2D.PopClip;

  { 스크롤바 — 행수 초과 시. 공용 렌더러에 위임.
    팝업은 수명이 짧아 호버 확장을 쓰지 않는다(Expanded=False → 얇은 썸만). }
  var LMax := MaxScroll;

  if LMax > 0 then
  begin
    var LSbPad  := MulDiv(2, FCurrentPPI, 96);
    var LSbTop  := MulDiv(4, FCurrentPPI, 96);
    var LSbView := Height - MulDiv(8, FCurrentPPI, 96);
    var LSbW    := TScrollBarRenderer.BarThickness(FCurrentPPI);

    var LState := Default(TScrollBarState);
    LState.Orientation := sboVertical;
    LState.Bounds      := Rect(Width - LSbW - LSbPad, LSbTop, Width - LSbPad, LSbTop + LSbView);
    LState.ContentSize := LSbView + LMax;
    LState.ViewSize    := LSbView;
    LState.Offset      := FScrollTop;
    LState.PPI         := FCurrentPPI;
    LState.Expanded    := FScrollHover;
    LState.ShowArrows  := True;

    TScrollBarRenderer.Paint(D2D, LState);
  end;

  var LOuterBorder: TColor;
  ResolveStyleColor(LStyle.BorderColor, Theme('border'), LOuterBorder);
  D2D.DrawRoundRectOutline(ClientRect, ControlRadius(ThemeMetric('radius.lg', 8), FCurrentPPI), LOuterBorder, 0.5);
end;

function TDropDownList.UIAElements: TUIAElements;
begin
  // 프로바이더가 메인 스레드에서 호출한다(VCL 접근 안전). 값복사 스냅샷을 반환한다.
  Result := nil;
  if FSourceItems = nil then
  begin
    Exit;
  end;

  var LList := TList<TUIAElement>.Create;
  try
    var LRowH := RowHeightPx;
    var LTop := MulDiv(4, FCurrentPPI, 96);

    for var I := 0 to FSourceItems.Count - 1 do
    begin
      var LRowTop := LTop + I * LRowH - FScrollTop;
      var LTopLeft := ClientToScreen(Point(0, LRowTop));
      var LBotRight := ClientToScreen(Point(Width, LRowTop + LRowH));

      var LElement := Default(TUIAElement);
      LElement.Id := I;
      LElement.Role := urListItem;
      LElement.Name := UIACaptionName(FSourceItems[I].Caption);
      LElement.Value := '';
      LElement.Bounds := TRect.Create(LTopLeft.X, LTopLeft.Y, LBotRight.X, LBotRight.Y);
      LElement.Patterns := [upSelectionItem, upInvoke];
      LElement.Row := -1;
      LElement.Col := -1;
      LElement.Selected := (I = FCommittedIndex);
      LElement.Checked := FSourceItems[I].Checked;
      LElement.Enabled := FSourceItems[I].Enabled;
      LElement.Level := -1;
      LElement.Expandable := False;
      LElement.Expanded := False;
      LElement.ParentId := -1;

      LList.Add(LElement);
    end;

    Result := LList.ToArray;
  finally
    LList.Free;
  end;
end;

procedure TDropDownList.UIAElementSelect(const AId: Integer);
begin
  if (FSourceItems = nil) or (AId < 0) or (AId >= FSourceItems.Count) then
  begin
    Exit;
  end;

  if not FSourceItems[AId].Enabled then
  begin
    Exit;
  end;

  // 항목 선택 = 확정(커밋 후 드롭다운 닫힘).
  FCommittedIndex := AId;
  DoCommit;
end;

procedure TDropDownList.UIAElementInvoke(const AId: Integer);
begin
  UIAElementSelect(AId);
end;

{$ENDREGION}

{$REGION 'TDropDownButton'}

function TDropDownButton.IsItemsStored: Boolean;
begin
  Result := Items.Count > 0;
end;

constructor TDropDownButton.Create(AOwner: TComponent);
begin
  inherited;

  FItems := TDropDownItems.Create(Self, TDropDownItem);
  FSelectedIndex := -1;
  FVisibleRows := 8;
  FAutoCaption := True;
end;

function TDropDownButton.NeedsMenu: Boolean;
begin
  for var I := 0 to FItems.Count - 1 do
  begin
    if FItems[I].Separator or FItems[I].HasChildren then
    begin
      Exit(True);
    end;
  end;

  Result := False;
end;

procedure TDropDownButton.DropDown;
begin
  if NeedsMenu then
  begin
    ShowAsMenu;
  end
  else
  begin
    inherited;
  end;
end;

procedure TDropDownButton.DropDownByKey;
begin
  if FItems.Count > 0 then
  begin
    ShowAsMenu;
  end
  else
  begin
    DropDown;
  end;
end;

function TDropDownButton.MenuPick(AItem: TDropDownItem): TNotifyProc;
begin
  Result :=
    procedure(ASender: TObject)
    begin
      FMenuPicked := AItem;
    end;
end;

procedure TDropDownButton.ShowAsMenu;

  { 항목 나무를 메뉴 나무로 옮긴다 — 메뉴 엔진(Vcl.Bar.Popup)이 하위 메뉴·구분선·체크·비활성을 이미 그린다. }
  procedure Mirror(ASource: TDropDownItems; ATarget: TMenuItems; AHandlers: TComponent);
  begin
    for var I := 0 to ASource.Count - 1 do
    begin
      var LSrc := ASource[I];
      var LDst := ATarget.Add;

      if LSrc.Separator then
      begin
        LDst.Caption := '-';
        Continue;
      end;

      LDst.Caption := LSrc.Caption;
      LDst.IconName := LSrc.IconName;
      LDst.Enabled := LSrc.Enabled;
      LDst.Checked := LSrc.Checked;

      if LSrc.HasChildren then
      begin
        Mirror(LSrc.Items, LDst.Items, AHandlers);
      end
      else
      begin
        LDst.OnClick := MapEvent(AHandlers, MenuPick(LSrc));
      end;
    end;
  end;

begin
  if FDroppedDown then
  begin
    Exit;
  end;

  var LMenu := TMenuItems.Create(nil);
  { 항목에 건 람다의 주인 — 메뉴와 함께 풀어, 펼칠 때마다 어댑터가 이 버튼 아래 쌓이지 않게 한다. }
  var LHandlers := TComponent.Create(nil);
  var LPrevFlag := FAliveFlag;
  var LAlive := True;
  FAliveFlag := @LAlive;
  try
    Mirror(FItems, LMenu, LHandlers);
    FMenuPicked := nil;
    FDroppedDown := True;
    Invalidate;

    var LPt := ClientToScreen(Point(0, Height + 2));
    { 주의: 메뉴는 닫힐 때까지 돌아오지 않는다(모달). 그 사이 이 버튼이 풀릴 수 있어 생존 플래그를 본다. }
    ShowBarPopupItems(LMenu, LPt.X, LPt.Y, ZoomFactor);
  finally
    LMenu.Free;
    LHandlers.Free;

    if LAlive then
    begin
      FAliveFlag := LPrevFlag;
      FDroppedDown := False;
      FLastCloseTick := GetTickCount;
      Invalidate;
    end;
  end;

  if LAlive and Assigned(FMenuPicked) then
  begin
    var LPicked := FMenuPicked;
    FMenuPicked := nil;
    CommitItem(LPicked);
  end;
end;

procedure TDropDownButton.CommitItem(AItem: TDropDownItem);
begin
  FSelectedItem := AItem;

  { 최상위 인덱스 — 하위 메뉴의 줄이면 그 줄을 품은 최상위 항목까지 거슬러 오른다. }
  var LTop := AItem;
  while (LTop.Collection <> nil) and (LTop.Collection.Owner is TDropDownItem) do
  begin
    LTop := TDropDownItem(LTop.Collection.Owner);
  end;

  if LTop.Collection = FItems then
  begin
    FSelectedIndex := LTop.Index;
  end
  else
  begin
    FSelectedIndex := -1;
  end;

  if FAutoCaption and (AItem.Caption <> '') then
  begin
    Caption := AItem.Caption;
  end;

  Invalidate;

  if Assigned(FOnSelect) then
  begin
    FOnSelect(Self);
  end;
end;

destructor TDropDownButton.Destroy;
begin
  FItems.Free;

  inherited;
end;

procedure TDropDownButton.SetItems(AValue: TDropDownItems);
begin
  FItems.Assign(AValue);
end;

function TDropDownButton.CreateDropContent: TDropDownContent;
begin
  var LList := TDropDownList.Create(nil);
  LList.SourceItems := FItems;
  LList.VisibleRows := FVisibleRows;
  LList.Images := GetImages;   // 항목 ImageIndex 렌더용
  Result := LList;
end;

procedure TDropDownButton.DoContentCommit(AContent: TDropDownContent);
begin
  var LIdx := TDropDownList(AContent).CommittedIndex;

  if LIdx >= 0 then
  begin
    CommitItem(FItems[LIdx]);
  end;
end;

{$ENDREGION}

{$REGION 'TListColumn / TListColumns'}

procedure TListColumn.SetCaption(const AValue: string);
begin
  if FCaption <> AValue then
  begin
    FCaption := AValue;

    { 값만 바꾸고 끝내지 않는다 — 컬렉션의 Update 가 이 알림을 받아 다시 그린다. }
    Changed(True);
  end;
end;

procedure TListColumn.SetWidth(AValue: Integer);
begin
  if FWidth <> AValue then
  begin
    FWidth := AValue;

    { 값만 바꾸고 끝내지 않는다 — 컬렉션의 Update 가 이 알림을 받아 다시 그린다. }
    Changed(True);
  end;
end;

constructor TListColumn.Create(ACollection: TCollection);
begin
  inherited;

  FWidth := 100;
end;

function TListColumns.Add(const ACaption: string; AWidth: Integer): TListColumn;
begin
  Result := TListColumn(inherited Add);
  Result.FCaption := ACaption;
  Result.FWidth := AWidth;
end;

function TListColumns.GetItem(AIndex: Integer): TListColumn;
begin
  Result := TListColumn(inherited Items[AIndex]);
end;

{$ENDREGION}

{$REGION 'TListRow / TListRows'}

function TListRows.Add(const ACells: array of string): TListRow;
begin
  Result := TListRow(inherited Add);
  SetLength(Result.FCells, Length(ACells));
  for var I := 0 to High(ACells) do
  begin
    Result.FCells[I] := ACells[I];
  end;
end;

function TListRows.GetItem(AIndex: Integer): TListRow;
begin
  Result := TListRow(inherited Items[AIndex]);
end;

{$ENDREGION}

{$REGION 'TMultiColumnList'}

const
  CMCHeaderH = 26;
  CMCRowH    = 24;
  CMCPadH    = 8;

constructor TMultiColumnList.Create(AOwner: TComponent);
begin
  inherited;

  FCommittedRow := -1;   // -1=미커밋. 0 초기화 시 UIA Selected 가 행0을 항상 True 로 오보고
  FShowHeader := False;
  FVisibleRows := 8;
end;

function TMultiColumnList.HeaderHeightPx: Integer;
begin
  if not FShowHeader then
  begin
    Exit(0);
  end;

  Result := MulDiv(CMCHeaderH, FCurrentPPI, 96);
end;

function TMultiColumnList.RowHeightPx: Integer;
begin
  Result := MulDiv(CMCRowH, FCurrentPPI, 96);
end;

function TMultiColumnList.RowAt(AY: Integer): Integer;
begin
  if (FSourceRows = nil) or (RowHeightPx <= 0) then
  begin
    Exit(-1);
  end;

  if AY < HeaderHeightPx then
  begin
    Exit(-1);
  end;

  Result := (AY - HeaderHeightPx + FScrollTop) div RowHeightPx;

  if (Result < 0) or (Result >= FSourceRows.Count) then
  begin
    Result := -1;
  end;
end;

function TMultiColumnList.MaxScroll: Integer;
begin
  var LCount := 0;

  if FSourceRows <> nil then
  begin
    LCount := FSourceRows.Count;
  end;

  Result := LCount * RowHeightPx - (Height - HeaderHeightPx - MulDiv(4, FCurrentPPI, 96));

  if Result < 0 then
  begin
    Result := 0;
  end;
end;

function TMultiColumnList.PreferredSize: TSize;
begin
  var LW := MulDiv(CMCPadH, FCurrentPPI, 96) * 2;

  if FSourceColumns <> nil then
  begin
    for var I := 0 to FSourceColumns.Count - 1 do
    begin
      LW := LW + MulDiv(FSourceColumns[I].Width, FCurrentPPI, 96);
    end;
  end;

  var LCount := 0;

  if FSourceRows <> nil then
  begin
    LCount := FSourceRows.Count;
  end;

  var LShown := LCount;

  if (FVisibleRows > 0) and (LShown > FVisibleRows) then
  begin
    LShown := FVisibleRows;
  end;

  Result.cx := LW;
  Result.cy := HeaderHeightPx + LShown * RowHeightPx + MulDiv(4, FCurrentPPI, 96);
end;

function TMultiColumnList.DoMouseWheel(AShift: TShiftState; AWheelDelta: Integer; AMousePos: TPoint): Boolean;
begin
  var LMax := MaxScroll;

  if LMax > 0 then
  begin
    FScrollTop := FScrollTop - WheelNotches(FWheelRem, AWheelDelta) * RowHeightPx;

    if FScrollTop < 0 then
    begin
      FScrollTop := 0;
    end;

    if FScrollTop > LMax then
    begin
      FScrollTop := LMax;
    end;

    Invalidate;
    Exit(True);
  end;

  Result := inherited DoMouseWheel(AShift, AWheelDelta, AMousePos);
end;

procedure TMultiColumnList.CMMouseLeave(var AMsg: TMessage);
begin

  if FScrollHover then
  begin
    FScrollHover := False;
    Invalidate;
  end;
  inherited;

  if FHoverRow >= 0 then
  begin
    FHoverRow := -1;
    ChangeHotPart(NO_PART);
    Invalidate;
  end;
end;

procedure TMultiColumnList.MouseMove(AShift: TShiftState; AX, AY: Integer);
begin

  { 스크롤바 띠 호버 — 공용 규격의 2단계(트랙+화살표) 전환 조건.
    다른 모든 컨트롤과 동일하게 동작해야 하므로 팝업도 예외를 두지 않는다.
    주의: 확장된 동안은 넓어진 띠로 잰다 — 얇은 띠로 재면 넓어진 쪽으로 옮기는 순간 접힌다. }
  var LBarW := TScrollBarRenderer.BarThickness(FCurrentPPI);
  if FScrollHover then
  begin
    LBarW := TScrollBarRenderer.ExpandedThickness(FCurrentPPI);
  end;

  var LOnBar := (MaxScroll > 0) and (AX >= Width - LBarW - MulDiv(2, FCurrentPPI, 96));
  if LOnBar <> FScrollHover then
  begin
    FScrollHover := LOnBar;
    Invalidate;
  end;
  inherited;

  var LRow := RowAt(AY);

  if LRow <> FHoverRow then
  begin
    FHoverRow := LRow;
    ChangeHotPart(LRow);   { 행 인덱스가 곧 부분 ID — "없음"인 -1 이 NO_PART 와 맞는다 }
    Invalidate;
  end;
end;

procedure TMultiColumnList.MouseUp(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer);
begin
  inherited;

  if AButton = mbLeft then
  begin
    var LRow := RowAt(AY);

    if LRow >= 0 then
    begin
      FCommittedRow := LRow;
      DoCommit;
    end;
  end;
end;

procedure TMultiColumnList.DoPaintD2D(ACanvas: TD2DCanvas);
begin
  var LStyle := ResolvedStyle(ssNormal);
  var LBg: TColor;
  ResolveStyleColor(LStyle.Bg, Theme('menu.bg'), LBg);
  D2D.Clear(LBg);
  var LBorderCol: TColor;
  ResolveStyleColor(LStyle.BorderColor, Theme('border'), LBorderCol);

  var LPad     := MulDiv(CMCPadH, FCurrentPPI, 96);
  var LHeaderH := HeaderHeightPx;
  var LRowH    := RowHeightPx;
  var LPadBot  := MulDiv(4, FCurrentPPI, 96);

  D2D.SetFont(Font.Name, Font.Size);

  { 헤더 — 고정(스크롤 영향 없음) }
  if FShowHeader then
  begin
    var LHeaderStyle := ResolvedPartStyle('header', ssNormal);
    var LHeaderFg: TColor;
    ResolveStyleColor(LHeaderStyle.Fg, Theme('text.secondary'), LHeaderFg);

    if FSourceColumns <> nil then
    begin
      var LX := LPad;

      for var C := 0 to FSourceColumns.Count - 1 do
      begin
        var LCW := MulDiv(FSourceColumns[C].Width, FCurrentPPI, 96);

        D2D.DrawTextRect(Rect(LX, 0, LX + LCW, LHeaderH), FSourceColumns[C].Caption,
          taLeftJustify, LHeaderFg);

        LX := LX + LCW;
      end;
    end;

    D2D.DrawHLine(0, Width, LHeaderH, LBorderCol);
  end;

  { 항목 색 — 루프 밖에서 1회만 해석(핫패스) }
  var LItemStyle := ResolvedPartStyle('item', ssNormal);
  var LItemFg: TColor;
  ResolveStyleColor(LItemStyle.Fg, Theme('menu.item.fg'), LItemFg);
  var LItemHoverStyle := ResolvedPartStyle('item', ssHover);
  var LHoverBg: TColor;
  ResolveStyleColor(LItemHoverStyle.Bg, Theme('menu.item.hover.bg'), LHoverBg);

  { 행 렌더링 — 헤더 아래 클립 영역, FScrollTop 오프셋 적용 }
  var LClipRect := Rect(0, LHeaderH, Width, Height - LPadBot);
  D2D.PushClip(LClipRect);

  if FSourceRows <> nil then
  begin
    for var R := 0 to FSourceRows.Count - 1 do
    begin
      var LRowTop  := LHeaderH + R * LRowH - FScrollTop;
      var LRowRect := Rect(0, LRowTop, Width, LRowTop + LRowH);

      { hover 배경은 진행률만큼 차오르고 빠진다. }
      var LHoverT := PartHoverAlpha(R);
      if LHoverT > 0.001 then
      begin
        D2D.FillRect(LRowRect, LHoverBg, LHoverT);
      end;

      var LRow := FSourceRows[R];
      var LX   := LPad;

      if FSourceColumns <> nil then
      begin
        for var C := 0 to FSourceColumns.Count - 1 do
        begin
          var LCW   := MulDiv(FSourceColumns[C].Width, FCurrentPPI, 96);
          var LCell := '';

          if C <= High(LRow.Cells) then
          begin
            LCell := LRow.Cells[C];
          end;

          D2D.DrawTextRect(Rect(LX, LRowTop, LX + LCW, LRowTop + LRowH), LCell,
            taLeftJustify, LItemFg);

          LX := LX + LCW;
        end;
      end;
    end;
  end;

  D2D.PopClip;

  { 스크롤바 — 헤더 아래부터, 행수 초과 시만. 공용 렌더러에 위임. }
  var LMax := MaxScroll;

  if LMax > 0 then
  begin
    var LSbPad  := MulDiv(2, FCurrentPPI, 96);
    var LSbView := Height - LHeaderH - LPadBot;
    var LSbW    := TScrollBarRenderer.BarThickness(FCurrentPPI);

    var LState := Default(TScrollBarState);
    LState.Orientation := sboVertical;
    LState.Bounds      := Rect(Width - LSbW - LSbPad, LHeaderH, Width - LSbPad, LHeaderH + LSbView);
    LState.ContentSize := LSbView + LMax;
    LState.ViewSize    := LSbView;
    LState.Offset      := FScrollTop;
    LState.PPI         := FCurrentPPI;
    LState.Expanded    := FScrollHover;
    LState.ShowArrows  := True;

    TScrollBarRenderer.Paint(D2D, LState);
  end;

  D2D.DrawRoundRectOutline(ClientRect, ControlRadius(ThemeMetric('radius.lg', 8), FCurrentPPI), LBorderCol, 0.5);
end;

function TMultiColumnList.UIARole: TUIARole;
begin
  Result := urDataGrid;
end;

function TMultiColumnList.UIAElements: TUIAElements;
begin
  // 프로바이더가 메인 스레드에서 호출한다(VCL 접근 안전). 값복사 스냅샷을 반환한다.
  Result := nil;
  if FSourceRows = nil then
  begin
    Exit;
  end;

  var LList := TList<TUIAElement>.Create;
  try
    var LRowH := RowHeightPx;
    var LHeaderH := HeaderHeightPx;

    for var R := 0 to FSourceRows.Count - 1 do
    begin
      var LRowTop := LHeaderH + R * LRowH - FScrollTop;
      var LTopLeft := ClientToScreen(Point(0, LRowTop));
      var LBotRight := ClientToScreen(Point(Width, LRowTop + LRowH));

      var LRow := FSourceRows[R];

      // 행 요약 이름 = 비어있지 않은 셀을 구분자로 연결(스크린리더가 행 전체를 읽도록).
      var LName := '';
      for var C := 0 to High(LRow.Cells) do
      begin
        if LRow.Cells[C] = '' then
        begin
          Continue;
        end;

        if LName <> '' then
        begin
          LName := LName + ' | ';
        end;

        LName := LName + LRow.Cells[C];
      end;

      var LElement := Default(TUIAElement);
      LElement.Id := R;
      LElement.Role := urDataItem;
      LElement.Name := LName;
      LElement.Value := '';
      LElement.Bounds := TRect.Create(LTopLeft.X, LTopLeft.Y, LBotRight.X, LBotRight.Y);
      LElement.Patterns := [upSelectionItem, upInvoke];
      LElement.Row := R;
      LElement.Col := -1;
      LElement.Selected := (R = FCommittedRow);
      LElement.Enabled := True;
      LElement.Level := -1;
      LElement.Expandable := False;
      LElement.Expanded := False;
      LElement.ParentId := -1;

      LList.Add(LElement);
    end;

    Result := LList.ToArray;
  finally
    LList.Free;
  end;
end;

procedure TMultiColumnList.UIAElementSelect(const AId: Integer);
begin
  if (FSourceRows = nil) or (AId < 0) or (AId >= FSourceRows.Count) then
  begin
    Exit;
  end;

  // 행 선택 = 확정(커밋 후 드롭다운 닫힘).
  FCommittedRow := AId;
  DoCommit;
end;

procedure TMultiColumnList.UIAElementInvoke(const AId: Integer);
begin
  UIAElementSelect(AId);
end;

{$ENDREGION}

{$REGION 'TListButton'}

function TListButton.IsRowsStored: Boolean;
begin
  Result := Rows.Count > 0;
end;

function TListButton.IsColumnsStored: Boolean;
begin
  Result := Columns.Count > 0;
end;

procedure TListButton.SetShowHeader(AValue: Boolean);
begin
  if FShowHeader <> AValue then
  begin
    FShowHeader := AValue;
    Invalidate;   { 값만 바꾸고 끝내지 않는다 — 코드로 바꿔도 화면이 그대로이던 자리 }
  end;
end;

constructor TListButton.Create(AOwner: TComponent);
begin
  inherited;

  FColumns := TListColumns.Create(Self, TListColumn);
  FRows := TListRows.Create(Self, TListRow);
  FSelectedRow := -1;
  FShowHeader := False;
  FVisibleRows := 8;
end;

destructor TListButton.Destroy;
begin
  FRows.Free;
  FColumns.Free;

  inherited;
end;

procedure TListButton.SetColumns(AValue: TListColumns);
begin
  FColumns.Assign(AValue);
end;

procedure TListButton.SetRows(AValue: TListRows);
begin
  FRows.Assign(AValue);
end;

function TListButton.CreateDropContent: TDropDownContent;
begin
  var LList := TMultiColumnList.Create(nil);
  LList.SourceColumns := FColumns;
  LList.SourceRows := FRows;
  LList.ShowHeader := FShowHeader;
  LList.VisibleRows := FVisibleRows;
  Result := LList;
end;

procedure TListButton.DoContentCommit(AContent: TDropDownContent);
begin
  var LRow := TMultiColumnList(AContent).CommittedRow;

  if LRow >= 0 then
  begin
    FSelectedRow := LRow;

    if (LRow <= FRows.Count - 1) and (Length(FRows[LRow].Cells) > 0) then
    begin
      Caption := FRows[LRow].Cells[0];
    end;

    Invalidate;

    if Assigned(FOnSelect) then
    begin
      FOnSelect(Self);
    end;
  end;
end;

{$ENDREGION}

{$REGION 'TTreeDropContent'}

constructor TTreeDropContent.CreateHosting(ATree: TTreeView);
begin
  inherited Create(nil);

  FTree := ATree;

  if FTree <> nil then
  begin
    FTree.Parent := Self;
    FTree.Align := alClient;
    FTree.AlignWithMargins := True;
    FTree.OnNodeDblClick := TreeNodeDblClick;
    FTree.BuildFlatList;
    FTree.Invalidate;
  end;
end;

destructor TTreeDropContent.Destroy;
begin
  // 트리는 버튼 소유 — 콘텐츠와 함께 free 되지 않도록 분리
  if FTree <> nil then
  begin
    FTree.OnNodeDblClick := nil;
    FTree.Parent := nil;
  end;

  inherited;
end;

function TTreeDropContent.PreferredSize: TSize;
begin
  Result.cx := MulDiv(240, FCurrentPPI, 96);
  Result.cy := MulDiv(300, FCurrentPPI, 96);
end;

procedure TTreeDropContent.DoPaintD2D(ACanvas: TD2DCanvas);
begin
  var LStyle := ResolvedStyle(ssNormal);
  var LBg: TColor;
  ResolveStyleColor(LStyle.Bg, Theme('menu.bg'), LBg);
  D2D.Clear(LBg);
  var LBorderCol: TColor;
  ResolveStyleColor(LStyle.BorderColor, Theme('border'), LBorderCol);
  D2D.DrawRoundRectOutline(ClientRect, ControlRadius(ThemeMetric('radius.lg', 8), FCurrentPPI), LBorderCol, 0.5);
end;

procedure TTreeDropContent.TreeNodeDblClick(ANode: TTreeNode);
begin
  FCommittedNode := ANode;
  DoCommit;
end;

function TTreeDropContent.UIARole: TUIARole;
begin
  Result := urTree;
end;

function TTreeDropContent.UIAElements: TUIAElements;
var
  LAcc: IAccessibleControl;
begin
  // 트리 계층(Level/Expandable/Expanded/ParentId)은 FTree 의 IAccessibleControl 이 이미 계산한다.
  Result := nil;
  if (FTree <> nil) and Supports(FTree, IAccessibleControl, LAcc) then
  begin
    Result := LAcc.UIAElements;
  end;
end;

procedure TTreeDropContent.UIAElementSelect(const AId: Integer);
var
  LAcc: IAccessibleControl;
begin
  if (FTree <> nil) and Supports(FTree, IAccessibleControl, LAcc) then
  begin
    LAcc.UIAElementSelect(AId);
  end;
end;

procedure TTreeDropContent.UIAElementInvoke(const AId: Integer);
var
  LAcc: IAccessibleControl;
begin
  if (FTree <> nil) and Supports(FTree, IAccessibleControl, LAcc) then
  begin
    LAcc.UIAElementInvoke(AId);
  end;
end;

procedure TTreeDropContent.UIAElementExpand(const AId: Integer; AExpand: Boolean);
var
  LAcc: IAccessibleControl;
begin
  if (FTree <> nil) and Supports(FTree, IAccessibleControl, LAcc) then
  begin
    LAcc.UIAElementExpand(AId, AExpand);
  end;
end;

{$ENDREGION}

{$REGION 'TDropDownTreeViewButton'}

constructor TDropDownTreeViewButton.Create(AOwner: TComponent);
begin
  inherited;

  FTree := TTreeView.Create(Self);
end;

destructor TDropDownTreeViewButton.Destroy;
begin
  // FTree 는 Owner=Self 라 inherited 가 해제. 명시 free 불필요.
  inherited;
end;

function TDropDownTreeViewButton.CreateDropContent: TDropDownContent;
begin
  Result := TTreeDropContent.CreateHosting(FTree);
end;

procedure TDropDownTreeViewButton.DoContentCommit(AContent: TDropDownContent);
begin
  FSelectedNode := TTreeDropContent(AContent).CommittedNode;

  if FSelectedNode <> nil then
  begin
    Caption := FSelectedNode.Text;
    Invalidate;

    if Assigned(FOnSelect) then
    begin
      FOnSelect(Self);
    end;
  end;
end;

function TDropDownTreeViewButton.GetRootNodes: TTreeNodes;
begin
  Result := FTree.RootNodes;
end;

{$ENDREGION}

{$REGION 'TCheckDropList'}

const
  CCkRowH    = 26;
  CCkPadH    = 8;
  CCkBoxSz   = 14;
  CCkFooterH = 34;   // 푸터(전체선택/전체해제) 논리 높이(96DPI 기준)
  CCkFooterPad = 6;  // 푸터 좌우/버튼 간 여백
  CCkFooterBtnPad = 5;  // 푸터 버튼 상하 여백

constructor TCheckDropList.Create(AOwner: TComponent);
begin
  inherited;

  FFooterHover := -1;
  FHoverIndex := -1;
  FVisibleRows := 8;
end;

function TCheckDropList.RowHeightPx: Integer;
begin
  Result := MulDiv(CCkRowH, FCurrentPPI, 96);
end;

function TCheckDropList.FooterHeightPx: Integer;
begin
  Result := MulDiv(CCkFooterH, FCurrentPPI, 96);
end;

function TCheckDropList.ListViewBottom: Integer;
begin
  { 스크롤되는 리스트 영역의 하단 경계 — 그 아래는 고정 푸터 }
  Result := Height - FooterHeightPx;
end;

function TCheckDropList.FooterButtonAt(AX, AY: Integer): Integer;
begin
  { 0 = 전체선택, 1 = 전체해제, -1 = 푸터 버튼 영역 아님 }
  Result := -1;

  if AY < ListViewBottom then
  begin
    Exit;
  end;

  var LPad := MulDiv(CCkFooterPad, FCurrentPPI, 96);
  var LBtnW := (Width - 2 * LPad - LPad) div 2;

  if (AX >= LPad) and (AX < LPad + LBtnW) then
  begin
    Result := 0;
  end
  else
  if (AX >= LPad + LBtnW + LPad) and (AX <= Width - LPad) then
  begin
    Result := 1;
  end;
end;

procedure TCheckDropList.SetAllChecked(AValue: Boolean);
begin
  if FSourceItems = nil then
  begin
    Exit;
  end;

  var LChanged := False;

  for var I := 0 to FSourceItems.Count - 1 do
  begin
    if FSourceItems[I].Enabled and (FSourceItems[I].Checked <> AValue) then
    begin
      FSourceItems[I].Checked := AValue;
      LChanged := True;
    end;
  end;

  if LChanged then
  begin
    Invalidate;
    DoPreview;
  end;
end;

function TCheckDropList.IndexAt(AY: Integer): Integer;
begin
  if (FSourceItems = nil) or (RowHeightPx <= 0) then
  begin
    Exit(-1);
  end;

  Result := (AY + FScrollTop) div RowHeightPx;

  if (Result < 0) or (Result >= FSourceItems.Count) then
  begin
    Result := -1;
  end;
end;

function TCheckDropList.MaxScroll: Integer;
begin
  var LCount := 0;

  if FSourceItems <> nil then
  begin
    LCount := FSourceItems.Count;
  end;

  { 뷰포트 높이 = ListViewBottom - 상단 패딩(4). 푸터 높이는 ListViewBottom 에 이미 반영됨. }
  Result := LCount * RowHeightPx - (ListViewBottom - MulDiv(4, FCurrentPPI, 96));

  if Result < 0 then
  begin
    Result := 0;
  end;
end;

function TCheckDropList.PreferredSize: TSize;
begin
  Result.cx := MulDiv(180, FCurrentPPI, 96);

  var LCount := 0;

  if FSourceItems <> nil then
  begin
    LCount := FSourceItems.Count;
  end;

  var LShown := LCount;

  if (FVisibleRows > 0) and (LShown > FVisibleRows) then
  begin
    LShown := FVisibleRows;
  end;

  { 행 영역 + 상하 패딩 + 고정 푸터 }
  Result.cy := LShown * RowHeightPx + MulDiv(8, FCurrentPPI, 96) + FooterHeightPx;
end;

function TCheckDropList.DoMouseWheel(AShift: TShiftState; AWheelDelta: Integer; AMousePos: TPoint): Boolean;
begin
  var LMax := MaxScroll;

  if LMax > 0 then
  begin
    FScrollTop := FScrollTop - WheelNotches(FWheelRem, AWheelDelta) * RowHeightPx;

    if FScrollTop < 0 then
    begin
      FScrollTop := 0;
    end;

    if FScrollTop > LMax then
    begin
      FScrollTop := LMax;
    end;

    Invalidate;
    Exit(True);
  end;

  Result := inherited DoMouseWheel(AShift, AWheelDelta, AMousePos);
end;

procedure TCheckDropList.CMMouseLeave(var AMsg: TMessage);
begin

  if FScrollHover then
  begin
    FScrollHover := False;
    Invalidate;
  end;
  inherited;

  if (FHoverIndex >= 0) or (FFooterHover >= 0) then
  begin
    FHoverIndex := -1;
    FFooterHover := -1;
    ChangeHotPart(NO_PART);
    Invalidate;
  end;
end;

procedure TCheckDropList.MouseMove(AShift: TShiftState; AX, AY: Integer);
begin

  { 스크롤바 띠 호버 — 공용 규격의 2단계(트랙+화살표) 전환 조건.
    다른 모든 컨트롤과 동일하게 동작해야 하므로 팝업도 예외를 두지 않는다.
    주의: 확장된 동안은 넓어진 띠로 잰다 — 얇은 띠로 재면 넓어진 쪽으로 옮기는 순간 접힌다. }
  var LBarW := TScrollBarRenderer.BarThickness(FCurrentPPI);
  if FScrollHover then
  begin
    LBarW := TScrollBarRenderer.ExpandedThickness(FCurrentPPI);
  end;

  var LOnBar := (MaxScroll > 0) and (AX >= Width - LBarW - MulDiv(2, FCurrentPPI, 96));
  if LOnBar <> FScrollHover then
  begin
    FScrollHover := LOnBar;
    Invalidate;
  end;
  inherited;

  var LNeedInvalidate := False;

  var LFooterBtn := FooterButtonAt(AX, AY);

  if LFooterBtn <> FFooterHover then
  begin
    FFooterHover := LFooterBtn;
    LNeedInvalidate := True;
  end;

  { 푸터 영역 위에서는 행 호버 해제 }
  var LIdx := -1;

  if AY < ListViewBottom then
  begin
    LIdx := IndexAt(AY);
  end;

  if LIdx <> FHoverIndex then
  begin
    FHoverIndex := LIdx;
    ChangeHotPart(LIdx);   { 항목 인덱스가 곧 부분 ID — "없음"인 -1 이 NO_PART 와 맞는다 }
    LNeedInvalidate := True;
  end;

  if LNeedInvalidate then
  begin
    Invalidate;
  end;
end;

procedure TCheckDropList.MouseUp(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer);
begin
  inherited;

  if AButton <> mbLeft then
  begin
    Exit;
  end;

  { 푸터 버튼 우선 처리 — 전체선택/전체해제 }
  var LFooterBtn := FooterButtonAt(AX, AY);

  if LFooterBtn = 0 then
  begin
    SetAllChecked(True);
    Exit;
  end;

  if LFooterBtn = 1 then
  begin
    SetAllChecked(False);
    Exit;
  end;

  { 리스트 영역 행 토글 (푸터 영역 제외) }
  if AY < ListViewBottom then
  begin
    var LIdx := IndexAt(AY);

    if (LIdx >= 0) and FSourceItems[LIdx].Enabled then
    begin
      FSourceItems[LIdx].Checked := not FSourceItems[LIdx].Checked;
      Invalidate;
      DoPreview;
    end;
  end;
end;

procedure TCheckDropList.DoPaintD2D(ACanvas: TD2DCanvas);
begin
  var LStyle := ResolvedStyle(ssNormal);
  var LBg: TColor;
  ResolveStyleColor(LStyle.Bg, Theme('menu.bg'), LBg);
  D2D.Clear(LBg);

  var LRowH := RowHeightPx;
  var LPad  := MulDiv(CCkPadH, FCurrentPPI, 96);
  var LBox  := MulDiv(CCkBoxSz, FCurrentPPI, 96);
  var LTop  := MulDiv(4, FCurrentPPI, 96);

  D2D.SetFont(Font.Name, Font.Size);

  { 항목 색 — 루프 밖에서 상태당 1회만 해석(핫패스) }
  var LItemStyle := ResolvedPartStyle('item', ssNormal);
  var LFgNormal: TColor;
  ResolveStyleColor(LItemStyle.Fg, Theme('menu.item.fg'), LFgNormal);
  var LItemDisabledStyle := ResolvedPartStyle('item', ssDisabled);
  var LFgDisabled: TColor;
  ResolveStyleColor(LItemDisabledStyle.Fg, Theme('menu.item.disabled.fg'), LFgDisabled);
  var LItemHoverStyle := ResolvedPartStyle('item', ssHover);
  var LHoverBg: TColor;
  ResolveStyleColor(LItemHoverStyle.Bg, Theme('menu.item.hover.bg'), LHoverBg);

  if FSourceItems <> nil then
  begin
    D2D.PushClip(Rect(0, LTop, Width, ListViewBottom));

    for var I := 0 to FSourceItems.Count - 1 do
    begin
      var LItem    := FSourceItems[I];
      var LRowTop  := LTop + I * LRowH - FScrollTop;
      var LRowRect := Rect(0, LRowTop, Width, LRowTop + LRowH);

      { hover 배경은 진행률만큼 차오르고 빠진다. }
      if LItem.Enabled then
      begin
        var LHoverT := PartHoverAlpha(I);
        if LHoverT > 0.001 then
        begin
          D2D.FillRect(LRowRect, LHoverBg, LHoverT);
        end;
      end;

      var LFg := LFgNormal;

      if not LItem.Enabled then
      begin
        LFg := LFgDisabled;
      end;

      { 체크박스 글리프 }
      var LBoxY    := LRowTop + (LRowH - LBox) div 2;
      var LBoxRect := Rect(LPad, LBoxY, LPad + LBox, LBoxY + LBox);

      if LItem.Checked then
      begin
        D2D.FillRoundRect(LBoxRect, MulDiv(2, FCurrentPPI, 96), Theme('accent'));
        D2D.DrawLine(LBoxRect.Left + MulDiv(3, FCurrentPPI, 96), LBoxY + LBox div 2,
          LBoxRect.Left + MulDiv(6, FCurrentPPI, 96), LBoxRect.Bottom - MulDiv(3, FCurrentPPI, 96),
          $FFFFFF, 1.0, 1.5);
        D2D.DrawLine(LBoxRect.Left + MulDiv(6, FCurrentPPI, 96), LBoxRect.Bottom - MulDiv(3, FCurrentPPI, 96),
          LBoxRect.Right - MulDiv(2, FCurrentPPI, 96), LBoxY + MulDiv(3, FCurrentPPI, 96),
          $FFFFFF, 1.0, 1.5);
      end
      else
      begin
        D2D.DrawRoundRectOutline(LBoxRect, MulDiv(2, FCurrentPPI, 96), Theme('border'), 0.8);
      end;

      { 캡션 }
      var LTextX := LPad + LBox + MulDiv(8, FCurrentPPI, 96);
      D2D.DrawTextRect(Rect(LTextX, LRowTop, Width - LPad, LRowTop + LRowH), LItem.Caption, taLeftJustify, LFg);
    end;

    D2D.PopClip;
  end;

  { 스크롤바 — 뷰포트(푸터 위쪽)에만 표시. 공용 렌더러에 위임. }
  var LMax := MaxScroll;

  if LMax > 0 then
  begin
    var LSbPad  := MulDiv(2, FCurrentPPI, 96);
    var LSbView := ListViewBottom - LTop;
    var LSbW    := TScrollBarRenderer.BarThickness(FCurrentPPI);

    var LState := Default(TScrollBarState);
    LState.Orientation := sboVertical;
    LState.Bounds      := Rect(Width - LSbW - LSbPad, LTop, Width - LSbPad, LTop + LSbView);
    LState.ContentSize := LSbView + LMax;
    LState.ViewSize    := LSbView;
    LState.Offset      := FScrollTop;
    LState.PPI         := FCurrentPPI;
    LState.Expanded    := FScrollHover;
    LState.ShowArrows  := True;

    TScrollBarRenderer.Paint(D2D, LState);
  end;

  { 고정 푸터 — 전체선택 / 전체해제 (스크롤 영향 없음) }
  var LFooterTop := ListViewBottom;

  { 상단 구분선 }
  D2D.DrawLine(0, LFooterTop, Width, LFooterTop, Theme('border'), 1.0, 1.0);

  var LFPad   := MulDiv(CCkFooterPad, FCurrentPPI, 96);
  var LBPad   := MulDiv(CCkFooterBtnPad, FCurrentPPI, 96);
  var LBtnW   := (Width - 2 * LFPad - LFPad) div 2;
  var LBtnTop := LFooterTop + LBPad;
  var LBtnBot := Height - LBPad;
  var LRadius := MulDiv(4, FCurrentPPI, 96);

  var LBtnCaptions: array[0..1] of string;
  LBtnCaptions[0] := SLang('dropdown.selectall');
  LBtnCaptions[1] := SLang('dropdown.deselectall');

  for var I := 0 to 1 do
  begin
    var LBtnLeft := LFPad + I * (LBtnW + LFPad);
    var LBtnRect := Rect(LBtnLeft, LBtnTop, LBtnLeft + LBtnW, LBtnBot);

    var LBtnBg := Theme('button.bg');

    if FFooterHover = I then
    begin
      LBtnBg := Theme('button.hover');
    end;

    D2D.FillRoundRect(LBtnRect, LRadius, LBtnBg);
    D2D.DrawRoundRectOutline(LBtnRect, LRadius, Theme('border'), 0.8);
    D2D.DrawTextRect(LBtnRect, LBtnCaptions[I], taCenter, Theme('button.fg'));
  end;

  var LOuterBorder: TColor;
  ResolveStyleColor(LStyle.BorderColor, Theme('border'), LOuterBorder);
  D2D.DrawRoundRectOutline(ClientRect, ControlRadius(ThemeMetric('radius.lg', 8), FCurrentPPI), LOuterBorder, 0.5);
end;

function TCheckDropList.UIAElements: TUIAElements;
begin
  // 프로바이더가 메인 스레드에서 호출한다(VCL 접근 안전). 값복사 스냅샷을 반환한다.
  // 고정 푸터(전체선택/전체해제)는 항목이 아니므로 노출하지 않는다.
  Result := nil;
  if FSourceItems = nil then
  begin
    Exit;
  end;

  var LList := TList<TUIAElement>.Create;
  try
    var LRowH := RowHeightPx;
    var LTop := MulDiv(4, FCurrentPPI, 96);

    for var I := 0 to FSourceItems.Count - 1 do
    begin
      var LRowTop := LTop + I * LRowH - FScrollTop;
      var LTopLeft := ClientToScreen(Point(0, LRowTop));
      var LBotRight := ClientToScreen(Point(Width, LRowTop + LRowH));

      var LElement := Default(TUIAElement);
      LElement.Id := I;
      LElement.Role := urListItem;
      LElement.Name := UIACaptionName(FSourceItems[I].Caption);
      LElement.Value := '';
      LElement.Bounds := TRect.Create(LTopLeft.X, LTopLeft.Y, LBotRight.X, LBotRight.Y);
      LElement.Patterns := [upSelectionItem, upToggle, upInvoke];
      LElement.Row := -1;
      LElement.Col := -1;
      LElement.Selected := False;
      LElement.Checked := FSourceItems[I].Checked;
      LElement.Enabled := FSourceItems[I].Enabled;
      LElement.Level := -1;
      LElement.Expandable := False;
      LElement.Expanded := False;
      LElement.ParentId := -1;

      LList.Add(LElement);
    end;

    Result := LList.ToArray;
  finally
    LList.Free;
  end;
end;

procedure TCheckDropList.UIAElementToggle(const AId: Integer);
begin
  if (FSourceItems = nil) or (AId < 0) or (AId >= FSourceItems.Count) then
  begin
    Exit;
  end;

  if not FSourceItems[AId].Enabled then
  begin
    Exit;
  end;

  // 항목 활성화/토글 = 체크 전환(라이브 미리보기, 드롭다운은 닫지 않음).
  FSourceItems[AId].Checked := not FSourceItems[AId].Checked;
  Invalidate;
  DoPreview;
end;

procedure TCheckDropList.UIAElementInvoke(const AId: Integer);
begin
  UIAElementToggle(AId);
end;

{$ENDREGION}

{$REGION 'TDropDownCheckBoxButton'}

function TDropDownCheckBoxButton.IsItemsStored: Boolean;
begin
  Result := Items.Count > 0;
end;

constructor TDropDownCheckBoxButton.Create(AOwner: TComponent);
begin
  inherited;

  FItems := TDropDownItems.Create(Self, TDropDownItem);
  FVisibleRows := 8;
end;

destructor TDropDownCheckBoxButton.Destroy;
begin
  FItems.Free;

  inherited;
end;

procedure TDropDownCheckBoxButton.SetItems(AValue: TDropDownItems);
begin
  FItems.Assign(AValue);
end;

function TDropDownCheckBoxButton.CheckedCaptions: TArray<string>;
begin
  SetLength(Result, 0);

  for var I := 0 to FItems.Count - 1 do
  begin
    if FItems[I].Checked then
    begin
      SetLength(Result, Length(Result) + 1);
      Result[High(Result)] := FItems[I].Caption;
    end;
  end;
end;

function TDropDownCheckBoxButton.CheckedCount: Integer;
begin
  Result := 0;

  for var I := 0 to FItems.Count - 1 do
  begin
    if FItems[I].Checked then
    begin
      Inc(Result);
    end;
  end;
end;

function TDropDownCheckBoxButton.CreateDropContent: TDropDownContent;
begin
  var LList := TCheckDropList.Create(nil);
  LList.SourceItems := FItems;
  LList.VisibleRows := FVisibleRows;
  Result := LList;
end;

procedure TDropDownCheckBoxButton.DoContentPreview(AContent: TDropDownContent);
begin
  Invalidate;

  if Assigned(FOnCheckChange) then
  begin
    FOnCheckChange(Self);
  end;
end;

{$ENDREGION}

end.
