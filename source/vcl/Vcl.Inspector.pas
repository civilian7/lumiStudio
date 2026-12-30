/// <summary>
///   The Object Inspector control itself. Inherits TScrollControl and renders directly with D2D, delegating scrolling
///   to the base (overlay scroll bar). Handles display and navigation (expand/collapse, selection, splitter) and
///   in-place editing (text/drop-down/check box).
/// </summary>
unit Vcl.Inspector;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.Types,
  System.Rtti,
  System.TypInfo,
  System.Generics.Collections,
  Winapi.Windows,
  Winapi.Messages,
  Vcl.WinControls,
  Vcl.Graphics,
  Vcl.ComboBox,
  Vcl.Direct2D,
  Vcl.Edit,
  Vcl.HintWindow,
  Vcl.ListBox,
  Vcl.ScrollControl,
  Vcl.UIAProvider,
  Vcl.Inspector.Types,
  Vcl.Inspector.Editors;
{$ENDREGION}

resourcestring
  { Warning: tab headers are text: baked into a picture they are not translated. Hard-coded as literals in Paint,
    only these two would be in English even in an app running in Korean. As resourcestring, gen-resstrings collects
    them into the lang files. }
  /// <summary>Header of the left tab when ShowPages is on.</summary>
  SInspectorTabProperties = '속성';
  /// <summary>Header of the right tab when ShowPages is on.</summary>
  SInspectorTabEvents = '이벤트';
  /// <summary>Default title of the header name column (when <c>HeaderPropText</c> is empty).</summary>
  SInspectorHeaderPropText = '이름';
  /// <summary>Default title of the header value column (when <c>HeaderValueText</c> is empty).</summary>
  SInspectorHeaderValueText = '값';

type
  /// <summary>When a mouse button is pressed on the header band (for consumer extensions such as toggling sort).</summary>
  TInspectorHeaderMouseEvent = procedure(ASender: TObject; AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer) of object;

  TCustomObjectInspector = class;

  /// <summary>
  ///   Event where the app fills what to put on the bottom command line.
  /// </summary>
  /// <remarks>
  ///   Warning: the control does not know commands itself. The Delphi IDE's "Quick Edit…" is supplied by the
  ///   component editor (verb), but our inspector is a run-time control and has no such registry. So the app
  ///   builds the list from the currently selected target.
  ///   It is called while painting, so do not put heavy computation in it.
  /// </remarks>
  TInspectorGetCommandsEvent = procedure(ASender: TObject; ACommands: TStrings) of object;

  /// <summary>When an item on the bottom command line is pressed.</summary>
  TInspectorCommandEvent = procedure(ASender: TObject; AIndex: Integer;
    const ACaption: string) of object;

  /// <summary>When the app replaces the bottom status line text. If left empty, the text the control makes is used.</summary>
  TInspectorGetStatusEvent = procedure(ASender: TObject; var AText: string) of object;

  /// <summary>
  ///   Inspector's own in-place combo. It asks the host to commit only when the selection is confirmed (DoConfirm).
  ///   Binding commit to OnChange would apply values while typing, so it is not used.
  /// </summary>
  TInspectorComboEdit = class(TComboBox)
  private
    FInspector: TCustomObjectInspector;
    FShowColorChips: Boolean;
  protected
    procedure DoConfirm; override;
    procedure InitDropItem(AItem: TListItem; AIndex: Integer); override;
  public
    /// <summary>Host inspector to ask for commit. The host assigns it right after creation.</summary>
    property Inspector: TCustomObjectInspector read FInspector write FInspector;
    /// <summary>
    ///   If True, shows a color chip with the TColor carried in Items.Objects[] for each drop-down item.
    ///   The host turns it on when opening the color editor (ieaColorChip).
    /// </summary>
    property ShowColorChips: Boolean read FShowColorChips write FShowColorChips;
  end;

  /// <summary>
  ///   Object Inspector base. Receives the item tree from the source (IInspectorSource), flattens it into rows and
  ///   draws. Colors are all theme tokens (inspector.*), with no published color properties.
  ///   Metrics (row height, gutter, splitter) are kept in device px fields and recomputed in ChangeScale.
  /// </summary>
  TCustomObjectInspector = class(TScrollControl, IAccessibleControl)
  private
    FActivePage: TInspectorPage;
    FCombo: TInspectorComboEdit;
    FComponent: TObject;
    FEdit: TEdit;
    FEditErrorHint: THintWindow;
    FEditingItem: TInspectorItem;
    FEditors: TObjectDictionary<TInspectorItem, TInspectorEditor>;
    FExpandState: TDictionary<string, Boolean>;
    FBooleanCheckClicked: Boolean;
    // The filter string applied now (lowercase, Trim). ApplyFilter sets it, and it is kept to apply the same filter to
    // children made later by lazy expansion ('' means no filter).
    FFilterText: string;
    FFixedSplitter: Boolean;
    FGutterWidth: Integer;
    FHeaderPropText: string;
    FHeaderValueText: string;
    FHot: TInspectorItem;
    FItemHeight: Integer;
    // All targets registered with SetObjects (including the reference one; only references kept, not owned). Used by
    // Notification to find freed non-reference objects and remove them from the list (preventing dangling).
    FMultiObjects: TList<TObject>;
    /// <summary>State of having been told the viewed object is already freed.</summary>
    /// <remarks>
    ///   Warning: <c>Notification</c> protection only works for <c>TComponent</c>. The inspector often views
    ///   <c>TPersistent</c> (relations, links, annotations of a document model …), which have no
    ///   <c>FreeNotification</c>, so there is no way at all to be told of release — that protection is dead code
    ///   against TPersistent (an AV happened: after deleting a child link, the next Paint died in
    ///   <c>TObject.InheritsFrom</c>).
    ///   Warning: so it is made to endure. When the owner says "that is dead" with
    ///   <see cref="ReleaseSubjects"/>, values are not read until it is bound again.
    /// </remarks>
    FSubjectsStale: Boolean;
    /// <summary>Components FreeNotification was hooked on: when detaching, only this list is walked.</summary>
    /// <remarks>
    ///   Warning: do not pick from the target list with <c>is TComponent</c>. By then the object may already be
    ///   freed, and <c>is</c> dereferences the class chain and dies there (an AV in TObject.InheritsFrom
    ///   happened). Store them while alive and walk only those —
    ///   a freed <c>TComponent</c> is removed from this list by <c>Notification</c>.
    /// </remarks>
    FNotified: TList<TComponent>;
    FMultiple: Boolean;   // two or more targets attached with SetObjects (suppresses the early return of the Component setter)
    FObjectVisibility: TMemberVisibility;
    FReadOnly: Boolean;
    FRoots: TInspectorItemList;
    FSearch: TEdit;
    FSelected: TInspectorItem;
    FSettingUpEditor: Boolean;
    FShowGridLines: Boolean;
    FShowGutter: Boolean;
    FShowGutterEdge: Boolean;
    FShowHeader: Boolean;
    FShowItemHint: Boolean;
    FShowPages: Boolean;
    FBoldNonDefault: Boolean;
    FShowCommandBar: Boolean;
    FShowSearch: Boolean;
    FShowStatusBar: Boolean;

    { Bottom command line: filled while painting and read by hit testing (the text width is the click area). }
    FCommands: TStringList;
    FCommandRects: TArray<TRect>;
    FHoverCommand: Integer;

    FOnCommandClick: TInspectorCommandEvent;
    FOnGetCommands: TInspectorGetCommandsEvent;
    FOnGetStatusText: TInspectorGetStatusEvent;
    FSortByCategory: Boolean;
    FSource: IInspectorSource;
    FSplitterDown: Boolean;
    FSplitterHot: Boolean;
    FSplitterPos: Integer;
    FTrackChange: Boolean;
    FUpdating: Integer;
    FVisible: TList<TInspectorItem>;
    { hidden categories (Delphi inspector's View ▸): the category row and what is below it are not visible }
    FHiddenCategories: TStringList;
    FVisibleDirty: Boolean;

    FOnBeforeAddItem: TInspectorItemEvent;
    FOnCollapseItem: TInspectorItemEvent;
    FOnEventDblClick: TInspectorEventDblClick;
    FOnExpandItem: TInspectorItemEvent;
    FOnGetEditorClass: TInspectorEditorClassEvent;
    FOnGetItemCaption: TInspectorCaptionEvent;
    FOnGetItemReadOnly: TInspectorItemEvent;
    FOnGetItemMarked: TInspectorItemEvent;
    FOnHeaderMouseDown: TInspectorHeaderMouseEvent;
    FOnItemSetValue: TInspectorSetValueEvent;
    FOnValueChanged: TNotifyEvent;
    FOnSelectItem: TInspectorItemEvent;
    FOnSplitterPosChanged: TInspectorSplitterEvent;

    procedure ApplyBeforeAddFilter(AList: TInspectorItemList);
    procedure ApplyFilterToChildren(AItem: TInspectorItem);
    procedure BuildAllChildren;
    function  ClampSplitterPos(AValue: Integer): Integer;
    procedure ClearTargets;
    procedure CMMouseLeave(var AMessage: TMessage); message CM_MOUSELEAVE;
    procedure DiscardItemRefs(AItem: TInspectorItem);
    procedure DoSearchChange(ASender: TObject);
    procedure EditorExit(ASender: TObject);
    { a double-click on the open value: an event's handler made, as on the row (the first click opened the editor,
      so the second went to it and no handler was made) }
    procedure EditorDblClick(ASender: TObject);
    procedure EditorKeyDown(ASender: TObject; var AKey: Word; AShift: TShiftState);
    function  EnsureComboEditor: TInspectorComboEdit;
    function  EnsureSearchEdit: TEdit;
    function  EnsureTextEditor: TEdit;
    function  InternalCollapse(AItem: TInspectorItem; AFireEvent: Boolean): Boolean;
    function  InternalExpand(AItem: TInspectorItem; AFireEvent: Boolean): Boolean;
    function  MarkFilter(AItem: TInspectorItem; const ALower: string): Boolean;
    procedure PositionSearch;
    procedure RebuildFromSource;
    procedure RestoreExpandState(AItem: TInspectorItem);
    function  Scaled96(AValue: Integer): Integer;
    procedure SetActivePage(AValue: TInspectorPage);
    procedure SetComponent(AValue: TObject);
    procedure SetFixedSplitter(AValue: Boolean);
    procedure SetGutterWidth(AValue: Integer);
    function  GetHeaderPropText: string;
    function  GetHeaderValueText: string;
    function  IsGutterWidthStored: Boolean;
    function  IsHeaderPropTextStored: Boolean;
    function  IsHeaderValueTextStored: Boolean;
    function  IsItemHeightStored: Boolean;
    function  IsSplitterHit(AX, AY: Integer): Boolean;
    function  IsSplitterPosStored: Boolean;
    procedure SetItemHeight(AValue: Integer);
    procedure SetObjectVisibility(AValue: TMemberVisibility);
    procedure SetSelectedItem(AValue: TInspectorItem);
    procedure SetShowGridLines(AValue: Boolean);
    procedure SetShowGutter(AValue: Boolean);
    procedure SetShowGutterEdge(AValue: Boolean);
    procedure SetShowHeader(AValue: Boolean);
    procedure SetShowItemHint(AValue: Boolean);
    procedure SetShowPages(AValue: Boolean);
    procedure SetBoldNonDefault(AValue: Boolean);
    procedure SetShowSearch(AValue: Boolean);
    procedure SetSortByCategory(AValue: Boolean);
    procedure SetSource(const AValue: IInspectorSource);
    procedure SetSplitterPos(AValue: Integer);
    procedure ShowEditError(AItem: TInspectorItem; const AText: string);
    procedure TrackItemChange(AItem: TInspectorItem; AIndex: Integer);
    procedure UpdateItemHint(AItem: TInspectorItem; AX: Integer);
    procedure WMEraseBkgnd(var AMessage: TWMEraseBkgnd); message WM_ERASEBKGND;
    procedure WMGetDlgCode(var AMessage: TWMGetDlgCode); message WM_GETDLGCODE;
    procedure WMTimer(var AMessage: TWMTimer); message WM_TIMER;
  protected
    /// <summary>
    ///   Follow-up after a value changes. For a class-type property the instance is replaced and child nodes point to
    ///   the old instance, so the whole tree is rebuilt (in this case AItem is freed after the call and must not be
    ///   accessed). Otherwise only re-renders.
    /// </summary>
    procedure AfterValueChanged(AItem: TInspectorItem); virtual;
    /// <summary>
    ///   Starts in-place editing of an item. Does nothing for read-only, category or non-editable (iekNone). On entry
    ///   any existing edit is cancelled first.
    /// </summary>
    procedure BeginEdit(AItem: TInspectorItem); virtual;
    /// <summary>Cancels in-place editing (does not write the value).</summary>
    procedure CancelEdit; virtual;
    /// <summary>
    ///   Commits the value being edited. On conversion failure it raises no exception and keeps the original value, but
    ///   tells the user with a (non-modal) hint bubble (an exception must not escape on focus change paths).
    /// </summary>
    procedure CommitEdit; virtual;
    /// <summary>Returns the separate dialog button for a selected, hovered, or edited row.</summary>
    function  DialogButtonRect(AIndex: Integer): TRect;
    function  BooleanButtonRect(AIndex: Integer): TRect;
    function  ValueButtonRect(AIndex: Integer): TRect;
    /// <summary>
    ///   Veto hook just before setting a value. Injected into editors, it fires OnItemSetValue just before writing the
    ///   value to the source. Returning False cancels the set.
    /// </summary>
    function  DoItemSetValue(AItem: TInspectorItem; var AValue: TValue): Boolean; virtual;
    /// <summary>Editor instance of the item (cached). nil if there is no source or it is a category.</summary>
    function  EditorFor(AItem: TInspectorItem): TInspectorEditor;
    /// <summary>Rectangle to attach the in-place edit control to (same rule as where value text starts).</summary>
    function  EditorRect(AIndex: Integer): TRect;
    /// <summary>Hides the edit control (does not touch the editing state fields).</summary>
    procedure HideEditors;
    /// <summary>
    ///   Content Y origin shared by header/rows/editor/scroll viewport (device px) =
    ///   SearchHeight + TabBarHeight + EffectiveHeaderHeight. The single point of offset computation —
    ///   coordinate functions must go through this value and must not use component heights directly as origin.
    /// </summary>
    function  ContentTop: Integer;
    /// <summary>Header height at the current DPI (0 if hidden).</summary>
    function  EffectiveHeaderHeight: Integer;
    /// <summary>Row height at the current DPI (device px).</summary>
    function  EffectiveItemHeight: Integer;
    /// <summary>Scrolls so that row AIndex is visible.</summary>
    procedure EnsureVisible(AIndex: Integer);
    /// <summary>Rectangle at the left of the value cell for drawing the check box/color chip. Empty rectangle if there is no such trait.</summary>
    function  ExtraRect(AIndex: Integer): TRect;
    /// <summary>± (expand/collapse) glyph rectangle. Meaningless if not Expandable.</summary>
    function  GlyphRect(AIndex: Integer): TRect;
    /// <summary>Display name (with OnGetItemCaption applied).</summary>
    function  ItemCaption(AItem: TInspectorItem): string;
    /// <summary>Item at the client Y coordinate. nil if none.</summary>
    function  ItemAtPos(AY: Integer): TInspectorItem;
    /// <summary>Index of the item in the visible list. -1 if none.</summary>
    function  ItemIndex(AItem: TInspectorItem): Integer;
    /// <summary>Whether the item is read-only (combining control ReadOnly, source and OnGetItemReadOnly).</summary>
    function  IsItemReadOnly(AItem: TInspectorItem): Boolean;
    /// <summary>
    ///   Whether PaintRow draws this row in bold because the value differs from the default (UpdateItemHint shares this
    ///   decision to use the same font as PaintRow when measuring the value cell truncation hint).
    /// </summary>
    function  IsItemValueBold(AItem: TInspectorItem): Boolean;
    /// <summary>Name text cell.</summary>
    function  NameRect(AIndex: Integer): TRect;
    /// <summary>Whole row rectangle (client coordinates, with scroll applied).</summary>
    function  RowRect(AIndex: Integer): TRect;
    /// <summary>Search box height (device px). 0 if ShowSearch is False.</summary>
    function  SearchHeight: Integer;
    /// <summary>Bottom command line height (0 if off).</summary>
    function  CommandBarHeight: Integer;
    /// <summary>Bottom status line height (0 if off).</summary>
    function  StatusBarHeight: Integer;
    /// <summary>
    ///   Bottom end of the area rows are drawn in. The single point paired with <see cref="ContentTop"/>.
    /// </summary>
    /// <remarks>Warning: turning on a bottom line must shrink the viewport by that much — if somewhere still uses
    ///   <c>ClientHeight</c> directly without going through this value, the last row hides under the status line.</remarks>
    function  ContentBottom: Integer;
    procedure BuildCommands;
    function  CommandAt(AX, AY: Integer): Integer;
    function  DefaultStatusText: string;
    procedure ComboDrawItem(ASender: TObject; AD2D: TD2DCanvas; AIndex: Integer;
      const ARect: TRect; ASelected, AHover: Boolean; var AHandled: Boolean);
    procedure PaintBottomBars(AD2D: TD2DCanvas);
    procedure SetShowCommandBar(AValue: Boolean);
    procedure SetShowStatusBar(AValue: Boolean);
    /// <summary>Tab bar height (device px). 0 if ShowPages is False.</summary>
    function  TabBarHeight: Integer;
    /// <summary>If editing, moves the edit control to the current row position. Cancels the edit if the row is out of view.</summary>
    procedure UpdateEditorBounds;
    /// <summary>Value cell rectangle (right of the splitter).</summary>
    function  ValueRect(AIndex: Integer): TRect;
    /// <summary>Rebuilds the visible row list (applies filter and expanded state + reports content height).</summary>
    procedure RebuildVisible;

    procedure PaintHeader(AD2D: TD2DCanvas; const ARect: TRect); virtual;
    procedure PaintRow(AD2D: TD2DCanvas; AIndex: Integer; const ARect: TRect); virtual;
    procedure PaintTabBar(AD2D: TD2DCanvas; const ARect: TRect); virtual;

    procedure ChangeScale(M, D: Integer; isDpiChange: Boolean); override;
    procedure DblClick; override;
    function ImeMessage(AMsg: Cardinal; AWParam: WPARAM; ALParam: LPARAM; out AResult: LRESULT): Boolean; override;
    /// <summary>Arrow keys, Home and End move the selection: keeps the scroll control from swallowing them as scrolling first.</summary>
    function  ArrowKeysMoveSelection: Boolean; override;
    procedure KeyDown(var AKey: Word; AShift: TShiftState); override;
    procedure KeyPress(var AKey: Char); override;
    procedure MouseDown(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer); override;
    procedure MouseMove(AShift: TShiftState; AX, AY: Integer); override;
    procedure MouseUp(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer); override;
    procedure Notification(AComponent: TComponent; AOperation: TOperation); override;

    procedure Paint; override;
    procedure Resize; override;
    procedure Scrolled; override;
    function  ScrollViewportRect: TRect; override;

    /// <summary>The item being edited in place now (nil if none).</summary>
    property EditingItem: TInspectorItem read FEditingItem;
    property Roots: TInspectorItemList read FRoots;
    property VisibleItems: TList<TInspectorItem> read FVisible;

    { IAccessibleControl }
    function  UIARole: TUIARole; virtual;
    function  UIAName: string; virtual;
    function  UIAValue: string; virtual;
    function  UIASelectionKey: NativeInt; override;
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
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
    /// <summary>
    ///   Puts in the typed value and leaves the editor open (before a command runs). If the value cannot go in, shows
    ///   why and returns False —
    ///   the typed text stays. See <see cref="Vcl.Base.Controls.TControl.FinishEdit"/>.
    /// </summary>
    function  FinishEdit: Boolean; override;
    /// <summary>A value is being typed and the typed text differs from the current value (not yet put in).</summary>
    function  EditChanged: Boolean;

    /// <summary>
    ///   Leaves only items whose caption contains AText and hides the rest (case-insensitive). The ancestor chain of
    ///   matched items is expanded automatically. Subtrees not yet lazily expanded are expanded for the search, with a
    ///   depth limit (MAX_FILTER_DEPTH) so a huge object graph does not run away. Any in-place edit in progress is
    ///   cancelled.
    /// </summary>
    /// <param name="AText">Search term. An empty string (whitespace only counts as empty) clears the filter.</param>
    procedure ApplyFilter(const AText: string);
    /// <summary>Suspends screen updates. Pairs with EndUpdate (can be nested).</summary>
    procedure BeginUpdate;
    /// <summary>Collapses all items.</summary>
    procedure CollapseAll;
    /// <summary>Collapses an item. If OnCollapseItem returns False, it is cancelled and returns False.</summary>
    /// <param name="AItem">Target item. Does nothing if nil.</param>
    /// <returns>True if actually collapsed.</returns>
    function  CollapseItem(AItem: TInspectorItem): Boolean;
    /// <summary>Releases BeginUpdate and, at the last pair, recomputes the visible list and re-renders.</summary>
    procedure EndUpdate;
    /// <summary>Expands all items recursively (children are created lazily).</summary>
    procedure ExpandAll;
    /// <summary>
    ///   Expands an item. If it has no children yet, asks the source to create them lazily (BuildChildren).
    ///   If OnExpandItem returns False, it is cancelled and returns False.
    /// </summary>
    /// <param name="AItem">Target item. False if nil, not expandable or already expanded.</param>
    /// <returns>True if actually expanded.</returns>
    function  ExpandItem(AItem: TInspectorItem): Boolean;
    /// <summary>Selects an item. Cancelled if OnSelectItem returns False.</summary>
    /// <param name="AItem">Target item (nil deselects).</param>
    procedure SelectItem(AItem: TInspectorItem);
    /// <summary>Tells that the viewed object has been freed: values are no longer read.</summary>
    /// <remarks>
    ///   Warning: does not rebuild. Calling <c>SetObjects</c> here would free items and editors, but this
    ///   function can be called even inside the edit commit path (edit → command → document change → owner
    ///   notification), which would pull the committing editor out from under itself. Only the references are dropped
    ///   and the screen is drawn with empty values — the owner soon rebinds with <c>SetObjects</c>.
    ///   Warning: does not touch the freed instance — only discards the pointer.
    /// </remarks>
    procedure ReleaseSubjects;
    /// <summary>Whether this object is being viewed now.</summary>
    /// <param name="AObject">Object to check.</param>
    /// <returns>True if it is in the target list.</returns>
    /// <remarks>
    ///   Warning: does not dereference: compares pointers only. This is where an object about to be freed (or
    ///   already freed) is asked about, so using <c>is</c> or accessing a property dies right there.
    ///   <c>ClearTargets</c> had been making that mistake with <c>LObj is TComponent</c>.
    /// </remarks>
    function  IsShowing(AObject: TObject): Boolean;
    /// <summary>Category names of the targets shown now (category rows created under SortByCategory, from the top).</summary>
    function  CategoryNames: TArray<string>;
    /// <summary>Like Delphi, moves a list-selected value (enumeration, Boolean) to the next value: a double-click. True if changed.</summary>
    function  CycleValue(AItem: TInspectorItem): Boolean;
    /// <summary>The visible row named AName (nil if none).</summary>
    function  VisibleItem(const AName: string): TInspectorItem;
    /// <summary>Shows or hides a category (Delphi inspector's View ▸).</summary>
    procedure SetCategoryVisible(const AName: string; AVisible: Boolean);
    function  CategoryVisible(const AName: string): Boolean;
    /// <summary>
    ///   Sets several targets to inspect at once. Passing several shows only common properties, and items with
    ///   differing values are shown empty.
    /// </summary>
    /// <param name="AObjects">Objects to inspect. An empty array empties the inspector.</param>
    /// <remarks>
    ///   Limitation: child nodes (children of class-type properties, e.g. Font.Size) expand only the reference
    ///   object's sub-instance, so editing them applies only to the reference object. Only top-level properties and
    ///   their set elements apply to all objects. If a registered object is a TComponent, its release is watched with
    ///   FreeNotification to prevent dangling references — a plain non-TComponent TObject cannot be watched, so for
    ///   such targets the caller must keep the object alive longer than the inspector (otherwise the next Paint may
    ///   dereference a freed instance).
    /// </remarks>
    procedure SetObjects(const AObjects: array of TObject);
    /// <summary>Rebuilds the item tree from the current source and restores the expanded state.</summary>
    procedure UpdateProperties;

    /// <summary>
    ///   Object to edit. Assigning creates and attaches an RTTI source (TRttiInspectorSource).
    ///   Assigning nil detaches the source and empties the list.
    /// </summary>
    property Component: TObject read FComponent write SetComponent;
    /// <summary>Source that supplies items. Assigning directly uses this source instead of Component.</summary>
    property Source: IInspectorSource read FSource write SetSource;
    /// <summary>The currently selected item (nil if none).</summary>
    property SelectedItem: TInspectorItem read FSelected write SetSelectedItem;
    /// <summary>
    ///   Tab shown now (meaningful only when ShowPages is True). On change, cancels editing, clears the selection and
    ///   rebuilds the visible list.
    /// </summary>
    property ActivePage: TInspectorPage read FActivePage write SetActivePage;

    /// <summary>If True, all items are shown read-only (T5 editing is blocked too).</summary>
    property ReadOnly: Boolean read FReadOnly write FReadOnly default False;
    /// <summary>Gutter width (device px). Recomputed automatically on DPI change.</summary>
    property GutterWidth: Integer read FGutterWidth write SetGutterWidth stored IsGutterWidthStored;
    /// <summary>Row height (device px). Recomputed automatically on DPI change.</summary>
    property ItemHeight: Integer read FItemHeight write SetItemHeight stored IsItemHeightStored;
    /// <summary>Name/value boundary position (device px, client coordinates).</summary>
    property SplitterPos: Integer read FSplitterPos write SetSplitterPos stored IsSplitterPosStored;
    /// <summary>If True, the splitter cannot be moved with the mouse.</summary>
    property FixedSplitter: Boolean read FFixedSplitter write SetFixedSplitter default False;
    /// <summary>Whether to show the top header band.</summary>
    property ShowHeader: Boolean read FShowHeader write SetShowHeader default True;
    /// <summary>Whether to show the left gutter (indent band).</summary>
    property ShowGutter: Boolean read FShowGutter write SetShowGutter default True;
    /// <summary>Whether to show the vertical line at the right edge of the gutter. Default True.</summary>
    /// <remarks>
    ///   Warning: turn it off for deeply nested models. The gutter width is <c>(depth+1)×GutterWidth</c>, so
    ///     the line shifts one step per depth, and with several levels it becomes a staircase of teeth
    ///     (e.g. document → sub object → value, 3 levels).
    ///   Warning: for a one-level model it is better left on — it becomes one neat vertical rule splitting the
    ///     name cell and points out the boundary with the value cell (LumiGenogram has that shape).
    ///   Warning: turning off <c>ShowGutter</c> removes the band itself and with it even the indentation cue.
    ///     This property is split out for when you want to remove only the line.
    /// </remarks>
    property ShowGutterEdge: Boolean read FShowGutterEdge write SetShowGutterEdge default True;
    /// <summary>Whether to show row divider lines.</summary>
    property ShowGridLines: Boolean read FShowGridLines write SetShowGridLines default True;
    /// <summary>
    ///   If True, when the name/value text of the hovered row is wider than the cell (drawn truncated), puts the full
    ///   text in Hint and shows it as the VCL default hint. The name or value text is chosen by the cell under the
    ///   cursor (left/right of the splitter). If not truncated, Hint is emptied — so with this option on you cannot
    ///   keep a Hint value you set yourself (the inspector overwrites it).
    /// </summary>
    property ShowItemHint: Boolean read FShowItemHint write SetShowItemHint default False;
    /// <summary>
    ///   If True, values differing from the default are drawn bold (Delphi option "Bold non default values"). Default True.
    /// </summary>
    property BoldNonDefault: Boolean read FBoldNonDefault write SetBoldNonDefault default True;
    /// <summary>
    ///   If True, shows a two-part Properties/Events tab bar at the top of the client area and limits visible rows to
    ///   items belonging to ActivePage (iikEvent ↔ Events, others ↔ Properties).
    /// </summary>
    property ShowPages: Boolean read FShowPages write SetShowPages default False;
    /// <summary>
    ///   Whether to have a command line at the bottom. Default <c>False</c>.
    /// </summary>
    /// <remarks>
    ///   The same place as the "Quick Edit… / Bind Visually…" line at the bottom of the Delphi IDE's Object Inspector.
    ///   Warning: it is opt-in — turning it on shrinks the row area, so it is off by default so that the layout
    ///   of screens already in use does not change silently.
    ///   Warning: the content is filled by the app with <see cref="OnGetCommands"/>. If nothing is filled, the
    ///   line is not drawn (no empty band is left).
    /// </remarks>
    property ShowCommandBar: Boolean read FShowCommandBar write SetShowCommandBar default False;
    /// <summary>
    ///   If True, shows a filter search box at the very top of the client area (above the tab bar). Typing calls
    ///   ApplyFilter automatically.
    /// </summary>
    property ShowSearch: Boolean read FShowSearch write SetShowSearch default False;
    /// <summary>
    ///   Whether to have a status line at the bottom. Default <c>False</c>.
    /// </summary>
    /// <remarks>
    ///   When a filter is active it says how many are hidden, otherwise "all shown" (the IDE's "All shown").
    ///   Warning: the place that tells why the list got shorter when searching — without it the user reads it
    ///   as properties having disappeared.
    ///   To replace the text use <see cref="OnGetStatusText"/>.
    /// </remarks>
    property ShowStatusBar: Boolean read FShowStatusBar write SetShowStatusBar default False;
    /// <summary>If True, groups by registered categories (passed to the RTTI source).</summary>
    property SortByCategory: Boolean read FSortByCategory write SetSortByCategory default False;
    /// <summary>Title of the header name column. If empty (default), the language's default text.</summary>
    /// <remarks>
    ///   Warning: the default text is decided when read — if the constructor filled it, the designer would put that
    ///   screen text into the <c>.dfm</c>.
    /// </remarks>
    property HeaderPropText: string read GetHeaderPropText write FHeaderPropText stored IsHeaderPropTextStored;
    /// <summary>Title of the header value column. If empty (default), the language's default text.</summary>
    property HeaderValueText: string read GetHeaderValueText write FHeaderValueText stored IsHeaderValueTextStored;
    /// <summary>Lower bound of member visibility for plain TObject targets (passed to the RTTI source).</summary>
    property ObjectVisibility: TMemberVisibility read FObjectVisibility write SetObjectVisibility default mvPublic;
    /// <summary>
    ///   If True, on a mouse press checks whether the pressed row's value was changed by external code (shown text
    ///   differs from actual value) and if so redraws only that row. It does not poll with a timer, so the cost is one
    ///   value read per click.
    /// </summary>
    property TrackChange: Boolean read FTrackChange write FTrackChange default False;

    /// <summary>
    ///   Just before an item is added to the tree (right after the source creates the node). Returning False removes
    ///   the item from the tree (with its children). Called both in top-level building and lazy expansion, and a removed
    ///   item cannot be reached by any path afterwards.
    /// </summary>
    property OnBeforeAddItem: TInspectorItemEvent read FOnBeforeAddItem write FOnBeforeAddItem;
    /// <summary>Just before an item collapses. Returning False cancels.</summary>
    property OnCollapseItem: TInspectorItemEvent read FOnCollapseItem write FOnCollapseItem;
    /// <summary>
    ///   Fires when an iikEvent row is double-clicked on the Events tab (ActivePage = ipEvents).
    ///   AEventName is the event property name (for form designer integration).
    /// </summary>
    property OnEventDblClick: TInspectorEventDblClick read FOnEventDblClick write FOnEventDblClick;
    /// <summary>Just before an item expands. Returning False cancels.</summary>
    property OnExpandItem: TInspectorItemEvent read FOnExpandItem write FOnExpandItem;
    /// <summary>
    ///   Fires right after the editor class of an item is decided. AClass holds the default class chosen by the
    ///   registry; change it to another class or clear it with nil to make that row non-editable.
    ///   The editor is created and cached once per item, so this event also fires once per item.
    /// </summary>
    property OnGetEditorClass: TInspectorEditorClassEvent read FOnGetEditorClass write FOnGetEditorClass;
    /// <summary>Substitutes the display name (an empty string uses the default Caption).</summary>
    property OnGetItemCaption: TInspectorCaptionEvent read FOnGetItemCaption write FOnGetItemCaption;
    /// <summary>Return True to draw a small mark at the corner of the name cell. Called while painting, so it must be light.</summary>
    property OnGetItemMarked: TInspectorItemEvent read FOnGetItemMarked write FOnGetItemMarked;
    /// <summary>Return True to treat the item as read-only.</summary>
    property OnGetItemReadOnly: TInspectorItemEvent read FOnGetItemReadOnly write FOnGetItemReadOnly;
    /// <summary>When a mouse button is pressed on the header band.</summary>
    property OnHeaderMouseDown: TInspectorHeaderMouseEvent read FOnHeaderMouseDown write FOnHeaderMouseDown;
    /// <summary>
    ///   Fires just before a value is written to the source. Returning False cancels the set, and AValue (var) can be
    ///   altered so another value is written.
    ///   Fires exactly once on every value-setting path: in-place editing, check box toggle, dialog and so on.
    /// </summary>
    property OnItemSetValue: TInspectorSetValueEvent read FOnItemSetValue write FOnItemSetValue;
    /// <summary>
    ///   Fires after a value is written (direct input, cycling, dialog). The place where a host such as a form
    ///   designer learns the design changed — <c>OnItemSetValue</c> is a refusal hook before writing and cannot be used
    ///   for this.
    /// </summary>
    property OnValueChanged: TNotifyEvent read FOnValueChanged write FOnValueChanged;
    /// <summary>When an item on the bottom command line is pressed.</summary>
    property OnCommandClick: TInspectorCommandEvent read FOnCommandClick write FOnCommandClick;
    /// <summary>
    ///   Fills the items for the bottom command line. See the currently selected target with <c>Selected</c>.
    /// </summary>
    /// <remarks>Warning: if nothing is filled, the line is not drawn — no empty band is left.</remarks>
    property OnGetCommands: TInspectorGetCommandsEvent read FOnGetCommands write FOnGetCommands;
    /// <summary>Replaces the bottom status line text. If left empty, the text the control makes is used.</summary>
    property OnGetStatusText: TInspectorGetStatusEvent read FOnGetStatusText write FOnGetStatusText;
    /// <summary>Fires after the selected property changes. The changed item is passed as argument.</summary>
    property OnSelectItem: TInspectorItemEvent read FOnSelectItem write FOnSelectItem;
    /// <summary>When the splitter moves. APos can be adjusted.</summary>
    property OnSplitterPosChanged: TInspectorSplitterEvent read FOnSplitterPosChanged write FOnSplitterPosChanged;
  end;

  /// <summary>The Object Inspector exposed to the designer.</summary>
  [ComponentPlatforms(pfidWindows)]
  TObjectInspector = class(TCustomObjectInspector)
  published
    property Align;
    property Anchors;
    property Constraints;
    property Enabled;
    property FixedSplitter;
    property Font;
    property GutterWidth;
    property HeaderPropText;
    property HeaderValueText;
    property Height;
    property Hint;
    property ItemHeight;
    property ObjectVisibility;
    property ParentFont;
    property ParentShowHint;
    property PopupMenu;
    property ReadOnly;
    property ShowGridLines;
    property ShowGutter;
    property ShowGutterEdge;
    property ShowHeader;
    property ShowHint;
    property ShowItemHint;
    property BoldNonDefault;
    property ShowPages;
    property ShowCommandBar;
    property ShowSearch;
    property ShowStatusBar;
    property SortByCategory;
    property SplitterPos;
    property TabOrder;
    property TabStop default True;
    property TrackChange;
    property Visible;
    property Width;

    property OnBeforeAddItem;
    property OnCollapseItem;
    property OnEnter;
    property OnEventDblClick;
    property OnExit;
    property OnExpandItem;
    property OnGetEditorClass;
    property OnGetItemCaption;
    property OnGetItemReadOnly;
    property OnHeaderMouseDown;
    property OnItemSetValue;
    property OnKeyDown;
    property OnCommandClick;
    property OnGetCommands;
    property OnGetStatusText;
    property OnSelectItem;
    property OnSplitterPosChanged;
  end;

implementation

{$REGION 'uses'}
uses
  System.Math,
  System.Log,
  Vcl.Controls,
  Vcl.Style,
  Vcl.Themes,
  Vcl.Inspector.Rtti,
  System.Lang;
{$ENDREGION}

const
  // 96DPI 기준 논리 메트릭. 사용 시점에 Scaled96(= MulDiv(값, CurrentPPI, 96)) 으로 스케일한다.
  // 유닛 전역 var 로 두지 않는다(원본 zObjInspector 는 전역 var 를 ChangeScale 이 덮어써
  // 멀티인스턴스/멀티모니터 DPI 에서 레이아웃이 깨졌다).
  ITEM_HEIGHT_96      = 20;
  GUTTER_WIDTH_96     = 12;
  PLUSMINUS_SIZE_96   = 9;
  CHECKBOX_SIZE_96    = 13;
  COLORCHIP_WIDTH_96  = 13;
  SPLITTER_GRAB_96    = 5;
  SPLITTER_MIN_96     = 30;
  SPLITTER_DEF_96     = 110;
  HEADER_HEIGHT_96    = 22;
  TEXT_PAD_96         = 4;
  TAB_HEIGHT_96       = 24;
  SEARCH_HEIGHT_96    = 26;
  { [platform] around the search box: its border does not touch what is above it (the host's combo box) and the
    tab bar under it - two 1px borders side by side read as one thick line }
  SEARCH_GAP_96       = 3;
  CMDBAR_HEIGHT_96    = 24;
  STATUSBAR_HEIGHT_96 = 20;
  CMDBAR_GAP_96       = 12;   { 명령 사이 간격 }

  // 편집 실패 힌트 버블 — DPI 무관(시간 ms · 타이머 ID).
  EDIT_ERROR_HINT_TIMER_ID = 1;
  EDIT_ERROR_HINT_MS       = 1500;

  // 필터 사전 전개 깊이 상한 — 검색을 위해 지연 확장 노드를 미리 펼칠 때 거대한 객체
  // 그래프에서 폭주하지 않도록 재귀 깊이를 제한한다(순환 참조는 HasAncestorInstance 가
  // 별도로 차단한다).
  MAX_FILTER_DEPTH = 4;

{$REGION 'TInspectorComboEdit'}
procedure TInspectorComboEdit.DoConfirm;
begin
  inherited;

  // 목록에서 값을 고른 시점(확정)에만 커밋한다 — 타이핑 중에는 호출되지 않는다.
  if Assigned(FInspector) then
  begin
    FInspector.CommitEdit;
  end;
end;

procedure TInspectorComboEdit.InitDropItem(AItem: TListItem; AIndex: Integer);
begin
  inherited;

  if not FShowColorChips then
  begin
    Exit;
  end;

  if (AIndex < 0) or (AIndex >= Items.Count) then
  begin
    Exit;
  end;

  // 에디터(TColorInspectorEditor.GetValues)가 Objects[] 에 색을 실어 보낸다.
  AItem.Color := TColor(NativeInt(Items.Objects[AIndex]));
end;
{$ENDREGION}

{$REGION 'TCustomObjectInspector'}
constructor TCustomObjectInspector.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);

  FCommands := TStringList.Create;
  FHoverCommand := -1;

  // csAcceptsControls — 인플레이스 편집기(자식 windowed 컨트롤)를 호스팅한다.
  ControlStyle := ControlStyle +
    [csOpaque, csClickEvents, csCaptureMouse, csDoubleClicks, csAcceptsControls];
  TabStop := True;
  Width := 240;
  Height := 320;

  FEditors := TObjectDictionary<TInspectorItem, TInspectorEditor>.Create([doOwnsValues]);
  FExpandState := TDictionary<string, Boolean>.Create;
  FMultiObjects := TList<TObject>.Create;
  FNotified := TList<TComponent>.Create;
  FRoots := TInspectorItemList.Create(True);
  FVisible := TList<TInspectorItem>.Create;
  FHiddenCategories := TStringList.Create;
  FHiddenCategories.CaseSensitive := False;

  FGutterWidth := GUTTER_WIDTH_96;
  FItemHeight := ITEM_HEIGHT_96;
  FObjectVisibility := mvPublic;
  FShowGridLines := True;
  FBoldNonDefault := True;
  FShowGutter := True;
  FShowGutterEdge := True;
  FShowHeader := True;
  FSplitterPos := SPLITTER_DEF_96;
end;

destructor TCustomObjectInspector.Destroy;
begin
  FCommands.Free;

  // 주의: 편집 상태를 가장 먼저 끊는다 — 이후 편집기(자식 컨트롤)가 해제되며 발생하는
  //   포커스 이동/OnExit 가 CommitEdit 로 재유입해 해제 중인 항목·소스를 만지지 않도록.
  CancelEdit;
  if HandleAllocated then
  begin
    Winapi.Windows.KillTimer(Handle, EDIT_ERROR_HINT_TIMER_ID);
  end;

  if Assigned(FEdit) then
  begin
    FEdit.OnExit := nil;
    FEdit.OnKeyDown := nil;
  end;

  if Assigned(FCombo) then
  begin
    FCombo.Inspector := nil;
    FCombo.OnExit := nil;
    FCombo.OnKeyDown := nil;
  end;

  if Assigned(FSearch) then
  begin
    FSearch.OnChange := nil;
  end;

  // 소유 순서 주의: 에디터가 항목을 역참조하므로 에디터를 먼저 해제한다.
  FreeAndNil(FEditors);
  FVisible.Clear;
  FreeAndNil(FVisible);
  FreeAndNil(FHiddenCategories);
  FreeAndNil(FRoots);
  FreeAndNil(FExpandState);
  FreeAndNil(FMultiObjects);
  FreeAndNil(FNotified);
  if Assigned(FSource) then
  begin
    FSource.Detach;
    FSource := nil;
  end;

  inherited;
end;

procedure TCustomObjectInspector.AfterValueChanged(AItem: TInspectorItem);
begin
  // 클래스형 프로퍼티는 값 설정으로 인스턴스 자체가 교체될 수 있다. 하위 노드는 옛 인스턴스를
  // 물고 있으므로 그대로 두면 dangling — 트리를 다시 만든다.
  // 주의: UpdateProperties 이후 AItem 은 해제된다. 이 줄 뒤에서 AItem 을 만지면 UAF.
  if Assigned(AItem) and Assigned(AItem.PropTypeInfo) and (AItem.PropTypeInfo.Kind = tkClass) then
  begin
    UpdateProperties;
  end
  else
  begin
    Invalidate;
  end;

  if Assigned(FOnValueChanged) then
  begin
    FOnValueChanged(Self);
  end;
end;

procedure TCustomObjectInspector.ApplyBeforeAddFilter(AList: TInspectorItemList);
begin
  if (not Assigned(FOnBeforeAddItem)) or (not Assigned(AList)) then
  begin
    Exit;
  end;

  // 소스는 인스펙터를 모른다(단방향 의존). 따라서 노드가 만들어진 직후 인스펙터가 트리를 훑어
  // veto 를 적용한다 — 자식을 먼저 평가해야 부모가 지워질 때 중복 방문이 생기지 않는다.
  for var I := AList.Count - 1 downto 0 do
  begin
    var LItem := AList[I];
    ApplyBeforeAddFilter(LItem.Children);

    if not FOnBeforeAddItem(Self, LItem) then
    begin
      DiscardItemRefs(LItem);   // 편집기·선택·호버 참조를 먼저 끊는다(해제 후 역참조 방지)
      AList.Delete(I);          // TObjectList(OwnsObjects) — 하위 트리까지 해제된다
    end;
  end;
end;

procedure TCustomObjectInspector.ApplyFilter(const AText: string);

  // 매치된(또는 매치된 자손을 둔) 노드를 펼쳐 조상 체인이 눈에 보이게 한다. 자기 캡션만
  // 매치되고 자손은 매치되지 않은 노드를 펼쳐도, 그 자손들은 MatchesFilter=False 라
  // RebuildVisible(AddNode)이 어차피 걸러내므로 해가 없다.
  procedure ExpandMatched(AItem: TInspectorItem);
  begin
    for var LChild in AItem.Children do
    begin
      ExpandMatched(LChild);
    end;

    if AItem.MatchesFilter then
    begin
      InternalExpand(AItem, False);
    end;
  end;

begin
  // 편집 중 필터가 바뀌면 편집 중이던 행이 가시 목록에서 사라질 수 있다 — 먼저 취소한다.
  CancelEdit;

  var LLower := LowerCase(Trim(AText));

  // 주의: 현재 필터를 보관한다 — 이후 사용자가 깊이 상한 너머의 노드를 펼치면(InternalExpand)
  //   그때 새로 만들어진 자식에도 같은 필터를 재적용해야 필터 결과에 끼어들지 않는다.
  FFilterText := LLower;

  // 필터가 있으면 지연 확장된 자식까지 검색 대상이 되도록 미리 전개한다(깊이 상한 적용).
  if (LLower <> '') and Assigned(FSource) then
  begin
    BuildAllChildren;
  end;

  BeginUpdate;
  try
    for var LRoot in FRoots do
    begin
      MarkFilter(LRoot, LLower);
    end;

    // 필터를 지우면(LLower='') 모든 노드가 다시 보이지만, 검색이 강제로 펼친 노드는 그대로
    // 둔다(Delphi 오브젝트 인스펙터 관례상 검색 해제가 사용자의 펼침 상태를 되접지 않는다).
    if LLower <> '' then
    begin
      for var LRoot in FRoots do
      begin
        ExpandMatched(LRoot);
      end;
    end;

    FVisibleDirty := True;
  finally
    EndUpdate;
  end;
end;

procedure TCustomObjectInspector.ApplyFilterToChildren(AItem: TInspectorItem);
begin
  // 주의: 지연 확장으로 뒤늦게 만들어진 자식은 MatchesFilter 기본값이 True 라, 필터가 켜진 상태
  //   에서 그대로 두면 매치되지 않는 행이 필터 결과에 끼어든다 — 현재 필터를 다시 적용한다.
  //   (판정 로직은 ApplyFilter 와 동일한 MarkFilter 를 재사용한다)
  if (FFilterText = '') or (not Assigned(AItem)) then
  begin
    Exit;
  end;

  for var LChild in AItem.Children do
  begin
    MarkFilter(LChild, FFilterText);
  end;
end;

procedure TCustomObjectInspector.BeginEdit(AItem: TInspectorItem);
begin
  CancelEdit;

  if (not Assigned(AItem)) or IsItemReadOnly(AItem) then
  begin
    Exit;
  end;

  var LEditor := EditorFor(AItem);
  if not Assigned(LEditor) then
  begin
    Exit;
  end;

  var LKind := LEditor.GetEditKind;
  if LKind = iekNone then
  begin
    Exit;
  end;

  var LIndex := ItemIndex(AItem);
  if LIndex < 0 then
  begin
    Exit;
  end;

  // 스크롤 먼저 — 그 다음에 좌표를 계산해야 편집기가 제자리에 놓인다.
  EnsureVisible(LIndex);

  var LRect := EditorRect(LIndex);
  if (LRect.Width <= 0) or (LRect.Height <= 0) then
  begin
    Exit;
  end;

  var LAttrs := LEditor.GetAttributes;

  FEditingItem := AItem;

  // 셋업 중 발생하는 포커스 이동/OnExit 가 CommitEdit 로 재유입해 방금 연 편집기를
  // 곧바로 닫아버리는 것을 막는다.
  FSettingUpEditor := True;
  try
    if LKind = iekText then
    begin
      var LEdit := EnsureTextEditor;
      LEdit.Font.Assign(Font);
      LEdit.Text := LEditor.GetValueText;
      LEdit.BoundsRect := LRect;
      LEdit.Visible := True;
      LEdit.SetFocus;
      LEdit.SelectAll;
    end
    else
    begin
      var LCombo := EnsureComboEditor;
      LCombo.Font.Assign(Font);

      // 주의: 고르기 전용(iekDropDown)이면 입력을 막는다 — 열거형·집합처럼 목록 밖의 값이
      // 성립하지 않는 자리에서 타이핑을 받으면, 사용자는 친 글자가 조용히 버려지는 것을
      // 겪는다(CommitEdit 의 '목록에 없는 자유 입력은 버린다' 분기). 애초에 못 치게 한다.
      if LKind = iekDropDown then
      begin
        LCombo.Style := cbsDropDownList;
      end
      else
      begin
        LCombo.Style := cbsDropDown;
      end;

      // 색상 에디터면 드롭다운 항목마다 칩 미리보기를 낸다(Objects[] 에 실린 TColor).
      LCombo.ShowColorChips := ieaColorChip in LAttrs;

      { 값 자체가 그림인 프로퍼티(브러시 무늬·선 스타일 등)는 에디터가 항목을 직접 그린다.
        특성이 없으면 훅을 <b>떼어</b> 둔다 — 콤보는 재사용되므로, 앞서 편집하던 프로퍼티의
        핸들러가 남아 있으면 엉뚱한 에디터의 그림이 나온다. }
      if ieaOwnerDrawValues in LAttrs then
      begin
        LCombo.OnPaintItem := ComboDrawItem;
      end
      else
      begin
        LCombo.OnPaintItem := nil;
      end;

      // Sorted 를 켜두면 이후 항목까지 계속 정렬되므로, 채운 뒤 한 번 정렬하고 도로 끈다.
      LCombo.Items.Clear;
      LEditor.GetValues(LCombo.Items);
      if ieaSortValues in LAttrs then
      begin
        LCombo.Sorted := True;
        LCombo.Sorted := False;
      end;

      LCombo.Text := LEditor.GetValueText;
      LCombo.BoundsRect := LRect;
      LCombo.Visible := True;
      LCombo.SetFocus;
      LCombo.SelectAll;
    end;
  finally
    FSettingUpEditor := False;
  end;
end;

procedure TCustomObjectInspector.BeginUpdate;
begin
  Inc(FUpdating);
end;

procedure TCustomObjectInspector.BuildAllChildren;

  procedure ExpandNode(AItem: TInspectorItem; ADepth: Integer);
  begin
    // ADepth = MAX_FILTER_DEPTH 인 노드는 자식(depth+1)을 만들지 않고 여기서 멈춘다
    if ADepth >= MAX_FILTER_DEPTH then
    begin
      Exit;
    end;

    if AItem.Expandable and (not AItem.ChildrenBuilt) then
    begin
      FSource.BuildChildren(AItem);
      ApplyBeforeAddFilter(AItem.Children);   // 새로 만들어진 자식에 veto 적용
      ApplyFilterToChildren(AItem);           // 새로 만들어진 자식에 현재 필터 적용
    end;

    for var LChild in AItem.Children do
    begin
      ExpandNode(LChild, ADepth + 1);
    end;
  end;

begin
  for var LRoot in FRoots do
  begin
    ExpandNode(LRoot, 0);
  end;
end;

procedure TCustomObjectInspector.CancelEdit;
begin
  // 주의: 편집 상태를 가장 먼저 끊는다. 이어지는 Hide/포커스 이동이 OnExit → CommitEdit 를
  //   재유입시켜도 (재구축으로 곧 해제될) 항목에 값을 쓰지 않는다 — 재구축 UAF 방어의 핵심.
  FEditingItem := nil;
  HideEditors;
end;

procedure TCustomObjectInspector.ChangeScale(M, D: Integer; isDpiChange: Boolean);
begin
  // device px 로 보관하는 레이아웃 필드를 새 배율로 재계산한다. 나머지 메트릭(글리프·체크박스·
  // 패딩 등)은 전부 Scaled96 으로 사용 시점에 계산하므로 갱신할 필드가 없다 — 유닛 전역 var 로
  // 메트릭을 두지 않는다(원본 zObjInspector 는 전역 var 를 ChangeScale 이 덮어써 멀티인스턴스·
  // 멀티모니터 DPI 에서 레이아웃이 깨졌다).
  FGutterWidth := MulDiv(FGutterWidth, M, D);
  FItemHeight := MulDiv(FItemHeight, M, D);
  FSplitterPos := MulDiv(FSplitterPos, M, D);
  inherited;

  // 인플레이스 편집기는 옛 배율의 좌표/폰트로 떠 있다 — 배율이 바뀌면 편집을 취소한다.
  CancelEdit;

  PositionSearch;
  FVisibleDirty := True;
  Invalidate;
end;

function TCustomObjectInspector.ClampSplitterPos(AValue: Integer): Integer;
begin
  // 핸들이 없으면 ClientWidth 접근이 핸들을 강제 생성한다(Parent 미설정 상태에서
  // "Control has no parent window" EInvalidOperation 발생). 이 경우 클램프를 건너뛰고
  // 입력값을 그대로 돌려준다 — 핸들 생성 후 Resize 가 다시 클램프한다.
  if not HandleAllocated then
  begin
    Result := AValue;
    Exit;
  end;

  var LMin := Scaled96(SPLITTER_MIN_96);
  var LMax := ClientWidth - LMin;
  if LMax < LMin then
  begin
    LMax := LMin;
  end;

  Result := EnsureRange(AValue, LMin, LMax);
end;

procedure TCustomObjectInspector.ClearTargets;
begin
  // 주의: 대상 추적 상태(기준 객체·다중 대상 목록·FreeNotification)를 한 번에 정리한다.
  //   SetSource 가 소스를 교체할 때마다 호출되므로 "소스 종류 ↔ 대상 추적 상태"가 항상
  //   일치한다 — 수동 소스로 바꾼 뒤에도 낡은 FComponent 가 남아 있으면 ① Component 를
  //   같은 객체로 되돌릴 때 세터가 조기 반환해 RTTI 뷰로 복귀하지 못하고, ② 그 객체가
  //   해제되면 Notification 이 관계없는 수동 소스를 날린다.
  { 주의: <b>대상 포인터를 역참조하지 않는다.</b> 여기 오는 시점에 그 객체는 이미 해제됐을
    수 있다(TPersistent 는 해제를 알려 주지 않는다) — `LObj is TComponent` 같은 검사도
    죽은 클래스 포인터를 역참조해 TObject.InheritsFrom 에서 AV 가 난다. 살아 있을 때 담아 둔
    목록만 훑는다. }
  for var LComp in FNotified do
  begin
    LComp.RemoveFreeNotification(Self);
  end;

  FNotified.Clear;
  FComponent := nil;

  FMultiObjects.Clear;
  FMultiple := False;
  { 주의: 대상을 새로 묶는 길은 반드시 여기를 지난다 — 여기서 풀지 않으면 값이 영영 빈칸으로 남는다. }
  FSubjectsStale := False;
end;

procedure TCustomObjectInspector.CMMouseLeave(var AMessage: TMessage);
begin
  inherited;

  if Assigned(FHot) then
  begin
    FHot := nil;
    Invalidate;
  end;

  if FHoverCommand >= 0 then
  begin
    FHoverCommand := -1;
    Invalidate;
  end;

  if FShowItemHint and (Hint <> '') then
  begin
    Hint := '';
  end;
end;

procedure TCustomObjectInspector.CollapseAll;

  procedure CollapseRecursive(AItem: TInspectorItem);
  begin
    InternalCollapse(AItem, True);

    // Expanded 여부와 무관하게 이미 생성된 하위 트리 전체를 순회해 확장상태를 정리한다
    // (그렇지 않으면 FExpandState 에 True 로 남아 재확장 시 이전 상태가 통째로 되살아난다).
    for var LChild in AItem.Children do
    begin
      CollapseRecursive(LChild);
    end;
  end;

begin
  BeginUpdate;
  try
    for var LRoot in FRoots do
    begin
      CollapseRecursive(LRoot);
    end;
  finally
    EndUpdate;
  end;
end;

function TCustomObjectInspector.CollapseItem(AItem: TInspectorItem): Boolean;
begin
  Result := InternalCollapse(AItem, True);
end;

procedure TCustomObjectInspector.CommitEdit;
begin
  if not Assigned(FEditingItem) then
  begin
    Exit;
  end;

  // 주의: 재진입 차단: 항목을 지역으로 복사하고 편집 상태를 먼저 지운다.
  //   (아래 HideEditors 의 Visible:=False → 포커스 이동 → OnExit → CommitEdit 재유입)
  var LItem := FEditingItem;
  FEditingItem := nil;

  var LEditor := EditorFor(LItem);
  if not Assigned(LEditor) then
  begin
    HideEditors;
    Exit;
  end;

  var LKind := LEditor.GetEditKind;
  var LText := '';
  if LKind = iekText then
  begin
    if Assigned(FEdit) then
    begin
      LText := FEdit.TextWithComposition;
    end;
  end
  else
  begin
    if Assigned(FCombo) then
    begin
      LText := FCombo.Text;
    end;
  end;

  HideEditors;

  { 주의: 대상이 죽었다고 통보받은 뒤에는 쓰지 않는다 — 해제된 인스턴스에 RTTI 로 값을
    넣으면 그 자리에서 죽는다. 사용자가 편집하던 중에 그 객체가 지워진 경우다. }
  if FSubjectsStale then
  begin
    Exit;
  end;

  // 값이 그대로면 소스에 쓰지 않는다(불필요한 veto 발화·재구축 회피).
  if LText = LEditor.GetValueText then
  begin
    Exit;
  end;

  // 선택 전용 드롭다운: 목록에 없는 자유 입력은 조용히 버린다(원래 값 유지).
  if (LKind = iekDropDown) and Assigned(FCombo) and (FCombo.Items.IndexOf(LText) < 0) then
  begin
    Invalidate;
    Exit;
  end;

  // SetValueText 는 변환 실패 시 예외 대신 False 를 반환한다. 편집기는 이미 숨겨져 입력 텍스트를
  // 버렸으므로 표시 값은 자동으로 원래 값으로 돌아간다 — 포커스 전환(KillFocus) 경로에서
  // 예외가 새어 나가면 안 되므로 여기서 raise 하지 않는다.
  // veto 훅(DoItemSetValue)은 SetValueRaw 안에서 이미 발화하므로 여기서 다시 부르지 않는다.
  if not LEditor.SetValueText(LText) then
  begin
    // 주의: 조용히 원복만 하면 사용자는 "입력이 씹혔나?" 하고 같은 값을 반복 입력하게 된다.
    //   재진입 위험이 있는 모달 대신 힌트 버블(비모달, 일정 시간 후 자동 소멸)로 알린다.
    TLog.Instance.Warn(Format('값 변환 실패: %s = "%s"', [LItem.QualifiedName, LText]), 'Inspector');
    ShowEditError(LItem, Format(SLangDef('inspector.value.refused', '"%s" 값을 적용할 수 없습니다.'), [LText]));
    Invalidate;
    Exit;
  end;

  AfterValueChanged(LItem);
end;

function TCustomObjectInspector.EditChanged: Boolean;
begin
  Result := False;
  if not Assigned(FEditingItem) or FSettingUpEditor or FSubjectsStale then
  begin
    Exit;
  end;

  var LEditor := EditorFor(FEditingItem);
  if Assigned(LEditor) then
  begin
    var LText := if LEditor.GetEditKind = iekText then FEdit.TextWithComposition else FCombo.Text;
    Result := LText <> LEditor.GetValueText;
  end;
end;

function TCustomObjectInspector.FinishEdit: Boolean;
begin
  if not Assigned(FEditingItem) or FSettingUpEditor or FSubjectsStale then
  begin
    Exit(inherited FinishEdit);
  end;

  var LItem := FEditingItem;
  var LEditor := EditorFor(LItem);
  if Assigned(LEditor) then
  begin
    var LKind := LEditor.GetEditKind;
    var LText := if LKind = iekText then FEdit.TextWithComposition else FCombo.Text;
    var LListed := (LKind <> iekDropDown) or (FCombo.Items.IndexOf(LText) >= 0);
    if LListed and (LText <> LEditor.GetValueText) then
    begin
      if not LEditor.SetValueText(LText) then
      begin
        ShowEditError(LItem, Format(SLangDef('inspector.value.refused', '"%s" 값을 적용할 수 없습니다.'), [LText]));
        Exit(False);
      end;

      { 이 뒤로 LItem·LEditor 는 없을 수 있다: 트리를 다시 만들면 편집도 끝난다 }
      AfterValueChanged(LItem);

      { 값이 되며 글이 다듬어졌으면(037 이 37) 그 글을 보인다 }
      if (FEditingItem = LItem) and (LKind = iekText) and (FEdit.Text <> LEditor.GetValueText) then
      begin
        FEdit.Text := LEditor.GetValueText;
      end;
    end;
  end;

  Result := inherited FinishEdit;
end;

procedure TCustomObjectInspector.BuildCommands;
begin
  FCommands.Clear;
  SetLength(FCommandRects, 0);

  if not FShowCommandBar or not Assigned(FOnGetCommands) then
  begin
    Exit;
  end;

  FOnGetCommands(Self, FCommands);
end;

function TCustomObjectInspector.CommandAt(AX, AY: Integer): Integer;
begin
  Result := -1;

  for var I := 0 to High(FCommandRects) do
  begin
    if PtInRect(FCommandRects[I], Point(AX, AY)) then
    begin
      Result := I;
      Exit;
    end;
  end;
end;

function TCustomObjectInspector.CommandBarHeight: Integer;
begin
  Result := 0;

  { 주의: 채울 것이 없으면 자리도 차지하지 않는다 — 빈 띠는 화면만 먹는다. }
  if FShowCommandBar and (FCommands.Count > 0) then
  begin
    Result := Scaled96(CMDBAR_HEIGHT_96);
  end;
end;

function TCustomObjectInspector.ContentBottom: Integer;
begin
  Result := ClientHeight - CommandBarHeight - StatusBarHeight;

  if Result < ContentTop then
  begin
    Result := ContentTop;
  end;
end;

function TCustomObjectInspector.DefaultStatusText: string;
begin
  { 필터가 없으면 "모두 표시" — IDE 의 'All shown' 자리다. }
  if FFilterText = '' then
  begin
    Result := '모두 표시';
    Exit;
  end;

  Result := Format('%d개 표시 (필터: %s)', [FVisible.Count, FFilterText]);
end;

function TCustomObjectInspector.StatusBarHeight: Integer;
begin
  Result := 0;

  if FShowStatusBar then
  begin
    Result := Scaled96(STATUSBAR_HEIGHT_96);
  end;
end;

procedure TCustomObjectInspector.ComboDrawItem(ASender: TObject; AD2D: TD2DCanvas;
  AIndex: Integer; const ARect: TRect; ASelected, AHover: Boolean; var AHandled: Boolean);
begin
  if not Assigned(FCombo) or not Assigned(FSelected) then
  begin
    Exit;
  end;

  if (AIndex < 0) or (AIndex >= FCombo.Items.Count) then
  begin
    Exit;
  end;

  var LEditor := EditorFor(FSelected);
  if not Assigned(LEditor) then
  begin
    Exit;
  end;

  { 글자색은 <b>여기서</b> 정해 넘긴다 — 에디터마다 제각기 테마를 읽으면 같은 목록 안에서
    색이 갈린다. 목록의 선택 표시는 바탕색으로 하므로(Vcl.ListBox 관례) 글자색은 상태와
    무관하게 같다. 배경·선택 강조는 콤보가 이미 칠한 뒤에 들어온다. }
  var LColor := ThemeColorOr('inspector.value', Theme('text'));

  AHandled := LEditor.DrawValueItem(AD2D, AIndex, FCombo.Items[AIndex], ARect, LColor);
end;

procedure TCustomObjectInspector.PaintBottomBars(AD2D: TD2DCanvas);
begin
  var LPad := Scaled96(TEXT_PAD_96);
  var LBottom := ClientHeight;

  { ── 상태 줄(맨 아래) ── }
  if StatusBarHeight > 0 then
  begin
    var LRect := Rect(0, LBottom - StatusBarHeight, ClientWidth, LBottom);
    AD2D.FillRect(LRect, ThemeColorOr('inspector.header.bg', Theme('bg.secondary')));
    AD2D.DrawHLine(0, ClientWidth, LRect.Top, Theme('border'), 0.5);

    var LText := DefaultStatusText;
    if Assigned(FOnGetStatusText) then
    begin
      FOnGetStatusText(Self, LText);
    end;

    AD2D.DrawTextRect(Rect(LRect.Left + LPad * 2, LRect.Top, LRect.Right - LPad, LRect.Bottom),
      LText, taLeftJustify, Theme('text.secondary'));

    Dec(LBottom, StatusBarHeight);
  end;

  { ── 명령 줄(상태 줄 위) ── }
  if CommandBarHeight = 0 then
  begin
    Exit;
  end;

  var LBar := Rect(0, LBottom - CommandBarHeight, ClientWidth, LBottom);
  AD2D.FillRect(LBar, ThemeColorOr('inspector.header.bg', Theme('bg.secondary')));
  AD2D.DrawHLine(0, ClientWidth, LBar.Top, Theme('border'), 0.5);

  SetLength(FCommandRects, FCommands.Count);

  var LX := LPad * 2;
  var LGap := Scaled96(CMDBAR_GAP_96);

  for var I := 0 to FCommands.Count - 1 do
  begin
    var LW := AD2D.TextWidth(FCommands[I]);
    FCommandRects[I] := Rect(LX, LBar.Top, LX + LW, LBar.Bottom);

    { 링크처럼 보이게 강조색으로 그리고, 가리키면 밑줄 대신 밝기를 올린다
      (D2D 에 밑줄 프리미티브가 없어 선을 따로 긋는다). }
    var LColor := Theme('accent');
    AD2D.DrawTextRect(FCommandRects[I], FCommands[I], taLeftJustify, LColor);

    if I = FHoverCommand then
    begin
      AD2D.DrawHLine(LX, LX + LW, LBar.Bottom - Scaled96(5), LColor, 0.9);
    end;

    Inc(LX, LW + LGap);
  end;
end;

function TCustomObjectInspector.ContentTop: Integer;
begin
  // 주의: 단일 choke point — 검색창/헤더/행/편집기/스크롤 뷰포트가 모두 이 값을 원점으로 삼는다.
  //   구성 요소 높이를 직접 원점으로 쓰는 곳이 남으면 검색창·탭바를 켤 때 좌표가 밀린다.
  Result := SearchHeight + TabBarHeight + EffectiveHeaderHeight;
end;

procedure TCustomObjectInspector.DblClick;
begin
  inherited;

  if not Assigned(FSelected) then
  begin
    Exit;
  end;

  // Events 탭의 이벤트 행은 T6 다이얼로그 에디터 경로를 타지 않고 전용 콜백만 발화한다
  // (폼 디자이너가 이벤트 핸들러를 만들어 붙이는 흐름 — 값 편집이 아니다).
  if (FActivePage = ipEvents) and (FSelected.Kind = iikEvent) then
  begin
    if Assigned(FOnEventDblClick) then
    begin
      FOnEventDblClick(Self, FSelected.Name);
    end;

    Exit;
  end;

  // ieaDialog 에디터(색상·폰트·TStrings 등 — 실제 다이얼로그는 T6)를 더블클릭으로 연다.
  if IsItemReadOnly(FSelected) then
  begin
    Exit;
  end;

  var LEditor := EditorFor(FSelected);
  if not Assigned(LEditor) then
  begin
    Exit;
  end;

  if LEditor.GetEditKind = iekText then
  begin
    if FEditingItem <> FSelected then
      BeginEdit(FSelected);
    Exit;
  end;

  if not (ieaDialog in LEditor.GetAttributes) then
  begin
    // 목록에서 고르는 값: 다음 값으로(델파이 오브젝트 인스펙터의 두 번 누름).
    if not ((LEditor is TBoolInspectorEditor) and FBooleanCheckClicked) then
      CycleValue(FSelected);
    FBooleanCheckClicked := False;
    Exit;
  end;

  // 다이얼로그가 모달 루프를 도는 동안 편집기를 띄워 두지 않는다.
  var LItem := FSelected;
  CancelEdit;

  if LEditor.Edit then
  begin
    AfterValueChanged(LItem);
  end;
end;

function TCustomObjectInspector.DialogButtonRect(AIndex: Integer): TRect;
begin
  Result := TRect.Empty;
  if (AIndex < 0) or (AIndex >= FVisible.Count) then
  begin
    Exit;
  end;

  var LItem := FVisible[AIndex];

  if (LItem <> FSelected) and (LItem <> FHot) and (LItem <> FEditingItem) then
    Exit;

  if IsItemReadOnly(LItem) then
  begin
    Exit;
  end;

  var LEditor := EditorFor(LItem);
  if not Assigned(LEditor) then
  begin
    Exit;
  end;

  if not (ieaDialog in LEditor.GetAttributes) then
  begin
    Exit;
  end;

  if not (LEditor.GetEditKind in [iekNone, iekText]) and not LItem.Expandable then
    Exit;

  Result := ValueButtonRect(AIndex);
end;

function TCustomObjectInspector.BooleanButtonRect(AIndex: Integer): TRect;
begin
  Result := TRect.Empty;
  if (AIndex < 0) or (AIndex >= FVisible.Count) then
    Exit;
  var LItem := FVisible[AIndex];
  if (LItem = FSelected) or (LItem = FHot) then
    if not IsItemReadOnly(LItem) and (EditorFor(LItem) is TBoolInspectorEditor) then
      Result := ValueButtonRect(AIndex);
end;

function TCustomObjectInspector.ValueButtonRect(AIndex: Integer): TRect;
begin
  Result := TRect.Empty;
  var LValueRect := ValueRect(AIndex);

  // 값 셀의 우변은 클라이언트 우변이다. 세로 스크롤바(D2D 오버레이)는 그 위에 겹쳐 그려지고
  // MouseDown 이 IsScrollBarHit 에서 먼저 Exit 하므로, 스크롤바가 떠 있으면 버튼을 그만큼
  // 왼쪽으로 당겨 클릭 가능 영역을 확보한다.
  var LRight := LValueRect.Right;
  if HasVScroll then
  begin
    LRight := LRight - EffectiveScrollBarWidth;
  end;

  var LSize := LValueRect.Height - 2;
  if (LSize <= 0) or (LRight - LValueRect.Left <= LSize + 2) then
  begin
    Exit;
  end;

  Result := Rect(LRight - LSize - 1, LValueRect.Top + 1, LRight - 1, LValueRect.Bottom - 1);
end;

procedure TCustomObjectInspector.DiscardItemRefs(AItem: TInspectorItem);
begin
  if not Assigned(AItem) then
  begin
    Exit;
  end;

  for var LChild in AItem.Children do
  begin
    DiscardItemRefs(LChild);
  end;

  if FEditingItem = AItem then
  begin
    CancelEdit;
  end;

  if FSelected = AItem then
  begin
    FSelected := nil;
  end;

  if FHot = AItem then
  begin
    FHot := nil;
  end;

  FEditors.Remove(AItem);   // doOwnsValues — 에디터도 함께 해제된다
  FVisible.Remove(AItem);
  FVisibleDirty := True;
end;

function TCustomObjectInspector.DoItemSetValue(AItem: TInspectorItem;
  var AValue: TValue): Boolean;
begin
  Result := True;
  if Assigned(FOnItemSetValue) then
  begin
    Result := FOnItemSetValue(Self, AItem, AValue);
  end;
end;

procedure TCustomObjectInspector.DoSearchChange(ASender: TObject);
begin
  ApplyFilter(FSearch.Text);
end;

procedure TCustomObjectInspector.EditorDblClick(ASender: TObject);
begin
  if Assigned(FEditingItem) and (EditorFor(FEditingItem) is TBoolInspectorEditor) then
  begin
    CycleValue(FEditingItem);
    Exit;
  end;
  if not Assigned(FSelected) or (FActivePage <> ipEvents) or (FSelected.Kind <> iikEvent) then
  begin
    Exit;
  end;

  { the editor closed unchanged first: leaving it would write its text back over the handler being made }
  var LEventName := FSelected.Name;
  CancelEdit;
  if Assigned(FOnEventDblClick) then
  begin
    FOnEventDblClick(Self, LEventName);
  end;
end;

procedure TCustomObjectInspector.EditorExit(ASender: TObject);
begin
  // 셋업 중의 포커스 이동은 커밋이 아니다.
  if FSettingUpEditor then
  begin
    Exit;
  end;

  // The list inside the same window takes focus while the combo remains the active editor.
  if (ASender = FCombo) and FCombo.IsDropdownOpen then
    Exit;

  CommitEdit;
end;

function TCustomObjectInspector.EditorFor(AItem: TInspectorItem): TInspectorEditor;
begin
  Result := nil;
  if (not Assigned(AItem)) or (not Assigned(FSource)) then
  begin
    Exit;
  end;

  if FEditors.TryGetValue(AItem, Result) then
  begin
    Exit;
  end;

  var LClass := FindInspectorEditorClass(AItem);

  // 소비자가 레지스트리 선택을 덮어쓸 기회 — nil 로 지우면 그 행은 편집 불가가 된다.
  if Assigned(FOnGetEditorClass) then
  begin
    FOnGetEditorClass(Self, AItem, LClass);
  end;

  if not Assigned(LClass) then
  begin
    Exit;
  end;

  // 값 설정 veto 훅 주입 — 에디터는 소스에 쓰기 직전 DoItemSetValue(→ OnItemSetValue)를 거친다.
  Result := LClass.Create(Self, AItem, FSource, DoItemSetValue);
  FEditors.Add(AItem, Result);
end;

procedure TCustomObjectInspector.EditorKeyDown(ASender: TObject; var AKey: Word;
  AShift: TShiftState);
begin
  case AKey of
    VK_RETURN:
      begin
        CommitEdit;
        AKey := 0;
      end;
    VK_ESCAPE:
      begin
        CancelEdit;
        if CanFocus then
        begin
          SetFocus;
        end;

        Invalidate;
        AKey := 0;
      end;
  end;
end;

function TCustomObjectInspector.EditorRect(AIndex: Integer): TRect;
begin
  Result := TRect.Empty;
  if (AIndex < 0) or (AIndex >= FVisible.Count) then
  begin
    Exit;
  end;

  Result := ValueRect(AIndex);

  // 값 텍스트 시작점과 동일한 규칙(PaintRow 6번 블록) — 체크박스/색상칩이 있으면 그 우측부터.
  //
  // 주의: <b>여기서 여백을 더하지 않는다.</b> 편집기(TEdit·TComboBox)는
  // <c>Standalone = False</c> 라 <b>자기 안에서</b> 논리 4px 을 들여 글자를 그린다
  // (TCustomEdit.GetEditContentRect). 그린 값과 같은 자리에서 시작하라고 여기에도
  // 4px 을 더하면 <b>두 번</b> 들여져, 편집기가 뜨는 순간 글자가 오른쪽으로 4px 튄다
  // ("에디터가 오른쪽으로 뜨면서 텍스트가 흔들린다").
  // 편집기의 <b>왼쪽 끝</b>을 값 칸에 맞추면 그 안쪽 여백이 그린 텍스트의 여백과 같아진다.
  var LExtra := ExtraRect(AIndex);
  if not LExtra.IsEmpty then
  begin
    Result.Left := LExtra.Right;
  end;

  var LEditor := EditorFor(FVisible[AIndex]);
  if Assigned(LEditor) and (LEditor.GetEditKind = iekText) and (ieaDialog in LEditor.GetAttributes) then
  begin
    var LButton := ValueButtonRect(AIndex);
    if not LButton.IsEmpty then
      Result.Right := LButton.Left;
  end;

  // 행 구분선을 덮지 않도록 위아래 1px 을 비운다.
  Inc(Result.Top);
  Dec(Result.Bottom);
end;

function TCustomObjectInspector.EffectiveHeaderHeight: Integer;
begin
  if FShowHeader then
  begin
    Result := Scaled96(HEADER_HEIGHT_96);
  end
  else
  begin
    Result := 0;
  end;
end;

function TCustomObjectInspector.EffectiveItemHeight: Integer;
begin
  Result := System.Math.Max(FItemHeight, 4);
end;

procedure TCustomObjectInspector.EndUpdate;
begin
  if FUpdating > 0 then
  begin
    Dec(FUpdating);
  end;

  if FUpdating = 0 then
  begin
    if FVisibleDirty then
    begin
      RebuildVisible;
    end;

    Invalidate;
  end;
end;

function TCustomObjectInspector.EnsureComboEditor: TInspectorComboEdit;
begin
  if not Assigned(FCombo) then
  begin
    FCombo := TInspectorComboEdit.Create(Self);
    FCombo.Parent := Self;              // 주의: Parent 를 가장 먼저(핸들 확보) — CLAUDE.md
    FCombo.Inspector := Self;
    FCombo.Visible := False;
    FCombo.Standalone := False;         // 셀을 꽉 채우는 인플레이스 편집기 — 테두리 없음
    FCombo.ShowClearButton := False;
    FCombo.AutoFilter := False;         // 기존 값으로 자동 필터되면 전체 목록을 볼 수 없다(Vcl.Grid 동일)
    FCombo.Style := cbsDropDown;        // 합쳐진 콤보의 기본은 고르기 전용 — 여기는 입력을 받는다
    FCombo.OnExit := EditorExit;
    FCombo.OnKeyDown := EditorKeyDown;
    FCombo.OnDblClick := EditorDblClick;
  end;

  Result := FCombo;
end;

function TCustomObjectInspector.EnsureSearchEdit: TEdit;
begin
  if not Assigned(FSearch) then
  begin
    FSearch := TEdit.Create(Self);
    FSearch.Parent := Self;              // 주의: Parent 를 가장 먼저(핸들 확보) — CLAUDE.md
    { [platform] no placeholder text in the search box (the user's rule: no made-up hint lines) }
    FSearch.TextHint := '';
    FSearch.ShowClearButton := True;
    FSearch.SearchIcon := True;
    FSearch.Visible := False;
    FSearch.OnChange := DoSearchChange;
  end;

  Result := FSearch;
end;

function TCustomObjectInspector.EnsureTextEditor: TEdit;
begin
  if not Assigned(FEdit) then
  begin
    FEdit := TEdit.Create(Self);
    FEdit.Parent := Self;               // 주의: Parent 를 가장 먼저(핸들 확보) — CLAUDE.md
    FEdit.Visible := False;
    FEdit.Standalone := False;
    FEdit.ShowClearButton := False;
    FEdit.SpecialKeys := [eskReturn, eskEscape];
    FEdit.OnExit := EditorExit;
    FEdit.OnKeyDown := EditorKeyDown;
  end;

  Result := FEdit;
end;

procedure TCustomObjectInspector.EnsureVisible(AIndex: Integer);
begin
  if (AIndex < 0) or (AIndex >= FVisible.Count) then
  begin
    Exit;
  end;

  var LItemH := EffectiveItemHeight;
  var LViewH := ContentBottom - ContentTop;
  if LViewH <= 0 then
  begin
    Exit;
  end;

  var LTop := AIndex * LItemH;
  if LTop < ScrollTop then
  begin
    ScrollTop := LTop;
    Exit;
  end;

  if LTop + LItemH > ScrollTop + LViewH then
  begin
    ScrollTop := LTop + LItemH - LViewH;
  end;
end;

procedure TCustomObjectInspector.ExpandAll;

  procedure ExpandRecursive(AItem: TInspectorItem);
  begin
    InternalExpand(AItem, True);
    if not AItem.Expanded then
    begin
      Exit;
    end;

    for var LChild in AItem.Children do
    begin
      ExpandRecursive(LChild);
    end;
  end;

begin
  BeginUpdate;
  try
    for var LRoot in FRoots do
    begin
      ExpandRecursive(LRoot);
    end;
  finally
    EndUpdate;
  end;
end;

function TCustomObjectInspector.ExpandItem(AItem: TInspectorItem): Boolean;
begin
  Result := InternalExpand(AItem, True);
end;

function TCustomObjectInspector.ExtraRect(AIndex: Integer): TRect;
begin
  Result := TRect.Empty;
  if (AIndex < 0) or (AIndex >= FVisible.Count) then
  begin
    Exit;
  end;

  var LEditor := EditorFor(FVisible[AIndex]);
  if not Assigned(LEditor) then
  begin
    Exit;
  end;

  var LAttrs := LEditor.GetAttributes;
  var LWidth := 0;
  if ieaColorChip in LAttrs then
  begin
    LWidth := Scaled96(COLORCHIP_WIDTH_96);
  end
  else
  if ieaCheckBox in LAttrs then
  begin
    LWidth := Scaled96(CHECKBOX_SIZE_96);
  end;

  if LWidth = 0 then
  begin
    Exit;
  end;

  var LValue := ValueRect(AIndex);
  var LSize := System.Math.Min(LWidth, LValue.Height - 2);
  if LSize <= 0 then
  begin
    Exit;
  end;

  var LPad := Scaled96(TEXT_PAD_96) div 2;
  var LTop := LValue.Top + (LValue.Height - LSize) div 2;
  Result := Rect(LValue.Left + LPad, LTop, LValue.Left + LPad + LSize, LTop + LSize);
end;

function TCustomObjectInspector.GlyphRect(AIndex: Integer): TRect;
begin
  Result := TRect.Empty;
  if (AIndex < 0) or (AIndex >= FVisible.Count) then
  begin
    Exit;
  end;

  var LRow := RowRect(AIndex);
  var LSize := Scaled96(PLUSMINUS_SIZE_96);
  var LCX := FVisible[AIndex].Level * FGutterWidth + FGutterWidth div 2;
  var LCY := (LRow.Top + LRow.Bottom) div 2;
  Result := Rect(LCX - LSize div 2, LCY - LSize div 2,
    LCX - LSize div 2 + LSize, LCY - LSize div 2 + LSize);
end;

procedure TCustomObjectInspector.HideEditors;
begin
  // 편집기가 포커스를 갖고 있었을 때만 인스펙터로 되돌린다. 사용자가 폼의 다른 컨트롤로
  // 이동해 커밋된 경우(OnExit)에 SetFocus 를 부르면 포커스를 도로 뺏어온다.
  var LRefocus := (Assigned(FEdit) and FEdit.Focused) or (Assigned(FCombo) and FCombo.Focused);

  if Assigned(FCombo) then
  begin
    FCombo.CloseDropdown;
    FCombo.Visible := False;
  end;

  if Assigned(FEdit) then
  begin
    if FEdit.ImeComposing then
      FEdit.CancelComposition;
    FEdit.Visible := False;
  end;

  // 주의: 소멸 중(Destroy → CancelEdit → HideEditors)에는 포커스를 되가져오지 않는다 —
  //   해제 중인 컨트롤에 포커스를 주면 이후 핸들 파괴 경로에서 포커스가 붕 뜬다.
  if LRefocus and (not (csDestroying in ComponentState)) and CanFocus then
  begin
    SetFocus;
  end;
end;

function TCustomObjectInspector.InternalCollapse(AItem: TInspectorItem;
  AFireEvent: Boolean): Boolean;
begin
  Result := False;
  if (not Assigned(AItem)) or (not AItem.Expanded) then
  begin
    Exit;
  end;

  if AFireEvent and Assigned(FOnCollapseItem) and (not FOnCollapseItem(Self, AItem)) then
  begin
    Exit;
  end;

  AItem.Expanded := False;
  FExpandState.AddOrSetValue(AItem.QualifiedName, False);
  FVisibleDirty := True;
  Result := True;
  if FUpdating = 0 then
  begin
    RebuildVisible;
    Invalidate;
  end;
end;

function TCustomObjectInspector.InternalExpand(AItem: TInspectorItem;
  AFireEvent: Boolean): Boolean;
begin
  Result := False;
  if (not Assigned(AItem)) or (not AItem.Expandable) or AItem.Expanded then
  begin
    Exit;
  end;

  if AFireEvent and Assigned(FOnExpandItem) and (not FOnExpandItem(Self, AItem)) then
  begin
    Exit;
  end;

  // 지연 확장 — 자식이 아직 없을 때만 소스에 생성을 요청한다.
  if (not AItem.ChildrenBuilt) and Assigned(FSource) then
  begin
    FSource.BuildChildren(AItem);
    ApplyBeforeAddFilter(AItem.Children);   // 새로 만들어진 자식에 veto 적용
    ApplyFilterToChildren(AItem);           // 새로 만들어진 자식에 현재 필터 적용
  end;

  AItem.Expanded := True;
  FExpandState.AddOrSetValue(AItem.QualifiedName, True);
  FVisibleDirty := True;
  Result := True;
  if FUpdating = 0 then
  begin
    RebuildVisible;
    Invalidate;
  end;
end;

function TCustomObjectInspector.IsItemReadOnly(AItem: TInspectorItem): Boolean;
begin
  Result := True;
  if not Assigned(AItem) then
  begin
    Exit;
  end;

  if FReadOnly or AItem.ReadOnly or (AItem.Kind = iikCategory) then
  begin
    Exit;
  end;

  if Assigned(FSource) and FSource.IsReadOnly(AItem) then
  begin
    Exit;
  end;

  if Assigned(FOnGetItemReadOnly) and FOnGetItemReadOnly(Self, AItem) then
  begin
    Exit;
  end;

  Result := False;
end;

function TCustomObjectInspector.IsItemValueBold(AItem: TInspectorItem): Boolean;
begin
  Result := FBoldNonDefault and Assigned(FSource) and Assigned(AItem) and (not FSource.IsDefaultValue(AItem));
end;

procedure TCustomObjectInspector.SetBoldNonDefault(AValue: Boolean);
begin
  if FBoldNonDefault = AValue then
  begin
    Exit;
  end;

  FBoldNonDefault := AValue;
  Invalidate;
end;

function TCustomObjectInspector.ItemAtPos(AY: Integer): TInspectorItem;
begin
  Result := nil;
  var LContentTop := ContentTop;
  if AY < LContentTop then
  begin
    Exit;
  end;

  var LIndex := (AY - LContentTop + ScrollTop) div EffectiveItemHeight;
  if (LIndex < 0) or (LIndex >= FVisible.Count) then
  begin
    Exit;
  end;

  Result := FVisible[LIndex];
end;

function TCustomObjectInspector.ItemCaption(AItem: TInspectorItem): string;
begin
  Result := '';
  if not Assigned(AItem) then
  begin
    Exit;
  end;

  if Assigned(FOnGetItemCaption) then
  begin
    Result := FOnGetItemCaption(Self, AItem);
  end;

  if Result = '' then
  begin
    Result := AItem.Caption;
  end;

  if Result = '' then
  begin
    Result := AItem.Name;
  end;
end;

function TCustomObjectInspector.ItemIndex(AItem: TInspectorItem): Integer;
begin
  Result := -1;
  if not Assigned(AItem) then
  begin
    Exit;
  end;

  Result := FVisible.IndexOf(AItem);
end;

function TCustomObjectInspector.ImeMessage(AMsg: Cardinal; AWParam: WPARAM;
  ALParam: LPARAM; out AResult: LRESULT): Boolean;
begin
  // The IME can start on a selected row before issuing any WM_CHAR.
  if ((AMsg = WM_IME_STARTCOMPOSITION) or ((AMsg = WM_IME_COMPOSITION) and (ALParam <> 0))) and
    not IsItemReadOnly(FSelected) then
  begin
    var Editor := EditorFor(FSelected);
    if Assigned(Editor) and (Editor.GetEditKind = iekText) then
    begin
      BeginEdit(FSelected);
      if Assigned(FEditingItem) and Assigned(FEdit) and FEdit.Focused then
      begin
        if AMsg = WM_IME_COMPOSITION then
          FEdit.Perform(WM_IME_STARTCOMPOSITION, 0, 0);
        AResult := FEdit.Perform(AMsg, AWParam, ALParam);
        Exit(True);
      end;
    end;
  end;
  Result := inherited ImeMessage(AMsg, AWParam, ALParam, AResult);
end;

procedure TCustomObjectInspector.KeyPress(var AKey: Char);
begin
  inherited;
  if (AKey < ' ') or (AKey = #127) or IsItemReadOnly(FSelected) then
    Exit;

  var Editor := EditorFor(FSelected);
  if not Assigned(Editor) or (Editor.GetEditKind <> iekText) then
    Exit;

  BeginEdit(FSelected);
  if Assigned(FEditingItem) and Assigned(FEdit) then
  begin
    FEdit.Text := AKey;
    FEdit.SelStart := Length(FEdit.Text);
    AKey := #0;
  end;
end;

function TCustomObjectInspector.ArrowKeysMoveSelection: Boolean;
begin
  Result := True;
end;

procedure TCustomObjectInspector.KeyDown(var AKey: Word; AShift: TShiftState);
begin
  inherited;

  if FVisible.Count = 0 then
  begin
    Exit;
  end;

  var LIndex := ItemIndex(FSelected);
  case AKey of
    VK_RETURN, VK_F2:
      begin
        // 폼에 기본 버튼이 있으면 VK_RETURN 은 다이얼로그 매니저가 먼저 가져간다
        // (DLGC_WANTALLKEYS 를 켜면 Tab 순회까지 삼키므로 켜지 않는다). F2 는 항상 도달한다.
        BeginEdit(FSelected);

        // 실제로 편집이 시작된 경우에만 키를 삼킨다 — 편집 불가(iekNone)·읽기전용 항목이면
        // BeginEdit 이 FEditingItem 을 세우지 않으므로 Enter 를 그대로 흘려보내
        // 폼의 기본 버튼이 정상 동작하게 한다.
        if Assigned(FEditingItem) then
        begin
          AKey := 0;
        end;
      end;
    VK_UP:
      begin
        if LIndex > 0 then
        begin
          SelectItem(FVisible[LIndex - 1]);
        end
        else
        if LIndex < 0 then
        begin
          SelectItem(FVisible[0]);
        end;

        EnsureVisible(ItemIndex(FSelected));
        AKey := 0;
      end;
    VK_DOWN:
      begin
        if (LIndex >= 0) and (LIndex < FVisible.Count - 1) then
        begin
          SelectItem(FVisible[LIndex + 1]);
        end
        else
        if LIndex < 0 then
        begin
          SelectItem(FVisible[0]);
        end;

        EnsureVisible(ItemIndex(FSelected));
        AKey := 0;
      end;
    VK_HOME:
      begin
        SelectItem(FVisible[0]);
        EnsureVisible(ItemIndex(FSelected));
        AKey := 0;
      end;
    VK_END:
      begin
        SelectItem(FVisible[FVisible.Count - 1]);
        EnsureVisible(ItemIndex(FSelected));
        AKey := 0;
      end;
    VK_LEFT:
      begin
        if Assigned(FSelected) then
        begin
          if FSelected.Expanded then
          begin
            CollapseItem(FSelected);
          end
          else
          if Assigned(FSelected.Parent) then
          begin
            SelectItem(FSelected.Parent);
            EnsureVisible(ItemIndex(FSelected));
          end;
        end;

        AKey := 0;
      end;
    VK_RIGHT:
      begin
        if Assigned(FSelected) then
        begin
          if FSelected.Expandable and (not FSelected.Expanded) then
          begin
            ExpandItem(FSelected);
          end
          else
          if FSelected.Expanded and (FSelected.Children.Count > 0) then
          begin
            SelectItem(FSelected.Children[0]);
            EnsureVisible(ItemIndex(FSelected));
          end;
        end;

        AKey := 0;
      end;
  end;
end;

function TCustomObjectInspector.MarkFilter(AItem: TInspectorItem;
  const ALower: string): Boolean;
begin
  // 자식을 먼저 평가 — 자식이 하나라도 매치하면 부모(카테고리 포함)도 보여야 한다.
  Result := False;
  for var LChild in AItem.Children do
  begin
    if MarkFilter(LChild, ALower) then
    begin
      Result := True;
    end;
  end;

  if ALower = '' then
  begin
    AItem.MatchesFilter := True;
    Result := True;
    Exit;
  end;

  if Pos(ALower, LowerCase(AItem.Caption)) > 0 then
  begin
    Result := True;
  end;

  AItem.MatchesFilter := Result;
end;

procedure TCustomObjectInspector.MouseDown(AButton: TMouseButton; AShift: TShiftState;
  AX, AY: Integer);
begin
  FBooleanCheckClicked := False;
  inherited;

  if IsScrollDragging or IsScrollBarHit(AX, AY) then
  begin
    Exit;
  end;

  { 주의: 하단 명령 줄을 <b>행 판정보다 먼저</b> 본다 — 뒤에 두면 클릭이 행 선택으로 먼저
    소비되어 링크가 눌리지 않는다. }
  var LCmd := CommandAt(AX, AY);
  if LCmd >= 0 then
  begin
    if Assigned(FOnCommandClick) then
    begin
      FOnCommandClick(Self, LCmd, FCommands[LCmd]);
    end;

    Exit;
  end;

  if CanFocus and (not Focused) then
  begin
    SetFocus;
  end;

  var LSearchH := SearchHeight;
  if FShowPages and (AY >= LSearchH) and (AY < LSearchH + TabBarHeight) then
  begin
    if AX < ClientWidth div 2 then
    begin
      ActivePage := ipProperties;
    end
    else
    begin
      ActivePage := ipEvents;
    end;

    Exit;
  end;

  if AY < ContentTop then
  begin
    if Assigned(FOnHeaderMouseDown) then
    begin
      FOnHeaderMouseDown(Self, AButton, AShift, AX, AY);
    end;

    Exit;
  end;

  if IsSplitterHit(AX, AY) then
  begin
    FSplitterDown := True;
    Exit;
  end;

  var LItem := ItemAtPos(AY);
  if not Assigned(LItem) then
  begin
    Exit;
  end;

  var LIndex := ItemIndex(LItem);

  // TrackChange — 외부 코드가 값을 바꿨는데 화면이 옛 값을 들고 있으면 그 행만 갱신한다.
  TrackItemChange(LItem, LIndex);

  SelectItem(LItem);

  if LItem.Expandable and GlyphRect(LIndex).Contains(Point(AX, AY)) then
  begin
    if LItem.Expanded then
    begin
      CollapseItem(LItem);
    end
    else
    begin
      ExpandItem(LItem);
    end;

    Exit;   // 확장/축소로 가시 인덱스가 바뀌었다 — 아래 편집 경로로 흘리지 않는다.
  end;

  if AButton <> mbLeft then
  begin
    Exit;
  end;

  // 값 셀 밖(이름 셀·거터) 클릭은 선택까지만.
  if not ValueRect(LIndex).Contains(Point(AX, AY)) then
  begin
    Exit;
  end;

  if IsItemReadOnly(LItem) then
  begin
    Exit;
  end;

  var LEditor := EditorFor(LItem);
  if not Assigned(LEditor) then
  begin
    Exit;
  end;

  // 체크박스/색상칩 히트 — 편집기를 열지 않고 즉시 토글/처리한다.
  var LExtra := ExtraRect(LIndex);
  if (not LExtra.IsEmpty) and LExtra.Contains(Point(AX, AY)) and
     (([ieaCheckBox, ieaColorChip] * LEditor.GetAttributes) <> []) then
  begin
    FBooleanCheckClicked := LEditor is TBoolInspectorEditor;
    if LEditor.ExtraClick then
    begin
      AfterValueChanged(LItem);   // 주의: 이후 LItem 은 재구축으로 해제됐을 수 있다
    end;

    Exit;
  end;

  if LEditor is TBoolInspectorEditor then
  begin
    if BooleanButtonRect(LIndex).Contains(Point(AX, AY)) then
    begin
      BeginEdit(LItem);
      if (FEditingItem = LItem) and Assigned(FCombo) then
        FCombo.ShowDropdown;
    end;
    Exit;
  end;

  // Only the ellipsis opens the dialog when the value can be edited inline.
  var LDlgBtn := DialogButtonRect(LIndex);
  if (not LDlgBtn.IsEmpty) and LDlgBtn.Contains(Point(AX, AY)) then
  begin
    CancelEdit;

    if LEditor.Edit then
    begin
      AfterValueChanged(LItem);   // 주의: 이후 LItem 은 재구축으로 해제됐을 수 있다
    end;

    Exit;
  end;

  BeginEdit(LItem);
end;

procedure TCustomObjectInspector.MouseMove(AShift: TShiftState; AX, AY: Integer);
begin
  inherited;

  if FSplitterDown then
  begin
    SetSplitterPos(AX);
    Exit;
  end;

  { 명령 줄 위에서는 링크 밑줄을 켠다. }
  var LCmd := CommandAt(AX, AY);
  if FHoverCommand <> LCmd then
  begin
    FHoverCommand := LCmd;
    Invalidate;
  end;

  // hover 상태 전이에서만 Cursor 를 바꾼다 — 매 MouseMove 마다 무조건 대입하면
  // 스플리터 근처가 아닐 때도 소비자가 지정한 Cursor 를 crDefault 로 덮어써 버린다.
  var LSplitterHot := IsSplitterHit(AX, AY);
  if LSplitterHot <> FSplitterHot then
  begin
    FSplitterHot := LSplitterHot;
    if FSplitterHot then
    begin
      Cursor := crHSplit;
    end
    else
    begin
      Cursor := crDefault;
    end;
  end;

  var LHot := ItemAtPos(AY);
  if LHot <> FHot then
  begin
    FHot := LHot;
    Invalidate;
  end;

  // 잘린 텍스트 힌트 — 커서가 이름/값 어느 셀에 있는지에 따라 대상 텍스트가 달라지므로
  // 행이 그대로여도 X 이동마다 다시 판정한다(변경이 있을 때만 Hint 에 대입).
  UpdateItemHint(LHot, AX);
end;

procedure TCustomObjectInspector.MouseUp(AButton: TMouseButton; AShift: TShiftState;
  AX, AY: Integer);
begin
  inherited;

  FSplitterDown := False;
end;

function TCustomObjectInspector.NameRect(AIndex: Integer): TRect;
begin
  Result := TRect.Empty;
  if (AIndex < 0) or (AIndex >= FVisible.Count) then
  begin
    Exit;
  end;

  var LRow := RowRect(AIndex);
  var LLeft := (FVisible[AIndex].Level + 1) * FGutterWidth + Scaled96(TEXT_PAD_96);
  Result := Rect(LLeft, LRow.Top, System.Math.Max(LLeft, FSplitterPos), LRow.Bottom);
end;

function TCustomObjectInspector.IsShowing(AObject: TObject): Boolean;
begin
  Result := False;

  if not Assigned(AObject) or FSubjectsStale then
  begin
    Exit;
  end;

  if Pointer(FComponent) = Pointer(AObject) then
  begin
    Exit(True);
  end;

  if not Assigned(FMultiObjects) then
  begin
    Exit;
  end;

  for var LObj in FMultiObjects do
  begin
    if Pointer(LObj) = Pointer(AObject) then
    begin
      Exit(True);
    end;
  end;
end;

procedure TCustomObjectInspector.ReleaseSubjects;
begin
  if FSubjectsStale then
  begin
    Exit;
  end;

  FSubjectsStale := True;

  { 주의: 참조만 버린다 — 해제된 인스턴스를 역참조하지 않는다. 항목·편집기는 그대로 두고
    다음 Paint 가 값을 읽지 않게만 막는다. }
  FComponent := nil;

  if Assigned(FMultiObjects) then
  begin
    FMultiObjects.Clear;
  end;

  { 주의: <c>CancelEdit</c> 을 <b>부르지 않는다</b> — 이 함수는 편집 커밋 경로 안에서도 불릴 수
    있어, 거기서 편집기를 접으면 커밋 중인 컨트롤을 밑에서 빼는 셈이 된다. 대신 커밋과
    값 읽기가 이 플래그를 보고 물러난다. }
  Invalidate;
end;

procedure TCustomObjectInspector.Notification(AComponent: TComponent; AOperation: TOperation);
begin
  inherited;

  if AOperation <> opRemove then
  begin
    Exit;
  end;

  { 해제되는 컴포넌트는 감시 목록에서 먼저 뺀다 — 그러지 않으면 ClearTargets 가 죽은
    포인터에 RemoveFreeNotification 을 부른다. }
  if Assigned(FNotified) then
  begin
    FNotified.Remove(AComponent);
  end;

  // 기준 객체(FObjects[0])가 해제되면 전체를 뗀다(기존 동작 — 소스·목록을 통째로 비운다).
  if TObject(AComponent) = FComponent then
  begin
    SetComponent(nil);
    Exit;
  end;

  // 주의: 다중 편집(SetObjects) 의 비-기준 객체가 해제된 경우 — FreeNotification 이 없으면
  //   다음 Paint 에서 GetValueText → ValueTextOn(AItem, FObjects[N]) 이 해제된 인스턴스를
  //   역참조해 AV 가 난다(리뷰 Important). 목록에서 제거하고 남은 객체로 소스를 다시 만든다.
  //   즉시(동기) 처리하는 이유: Notification 은 대상 컴포넌트의 소멸자가 자신의 필드를 이미
  //   정리한 뒤 호출되므로 그 인스턴스 자체를 건드리지만 않으면 안전하고, 남은 객체들은
  //   아직 살아 있어 RTTI 조회가 안전하다. 반대로 여기서 "지연"(FVisibleDirty만 세우고
  //   나중에 재구축)하면 기존 FRoots/FSource 가 해제된 포인터를 계속 들고 있어 다음 Paint
  //   가 여전히 dangling 을 역참조한다 — 지연으로는 이 버그를 막을 수 없으므로 즉시 재구축한다.
  if (not FMultiple) or (FMultiObjects.IndexOf(TObject(AComponent)) < 0) then
  begin
    Exit;
  end;

  var LRemaining := TList<TObject>.Create;
  try
    for var LObj in FMultiObjects do
    begin
      if LObj <> TObject(AComponent) then
      begin
        LRemaining.Add(LObj);
      end;
    end;

    // SetObjects 가 기존 재구축 순서(CancelEdit → FEditors.Clear → ... → BuildRoot)를 그대로
    // 타므로 별도 처리를 두지 않는다. 0개면 Component := nil, 1개면 단일 모드로 자동 전환된다.
    SetObjects(LRemaining.ToArray);
  finally
    LRemaining.Free;
  end;
end;

procedure TCustomObjectInspector.Paint;
begin
  if csDestroying in ComponentState then
  begin
    Exit;
  end;

  if FVisibleDirty then
  begin
    RebuildVisible;
  end;

  if not BeginD2DPaint then
  begin
    Exit;
  end;

  try
    D2D.FillRect(ClientRect, ThemeColorOr('inspector.bg', Theme('bg')));

    var LSearchH := SearchHeight;
    var LTabH := TabBarHeight;
    if FShowPages then
    begin
      PushPartStyleFont(D2D, ResolvedPartStyle('tab', ssNormal), Font.Name, Font.Size);
      PaintTabBar(D2D, Rect(0, LSearchH, ClientWidth, LSearchH + LTabH));
      PopPartStyleFont(D2D, Font.Name, Font.Size);
    end;

    var LHeader := EffectiveHeaderHeight;
    if FShowHeader then
    begin
      PushPartStyleFont(D2D, ResolvedPartStyle('header', ssNormal), Font.Name, Font.Size);
      PaintHeader(D2D, Rect(0, LSearchH + LTabH, ClientWidth, LSearchH + LTabH + LHeader));
      PopPartStyleFont(D2D, Font.Name, Font.Size);
    end;

    var LContentTop := ContentTop;
    var LContentBottom := ContentBottom;
    D2D.PushClip(Rect(0, LContentTop, ClientWidth, LContentBottom));
    try
      var LItemH := EffectiveItemHeight;
      if FVisible.Count > 0 then
      begin
        var LFirst := System.Math.Max(0, ScrollTop div LItemH);
        var LLast := System.Math.Min(FVisible.Count - 1,
          (ScrollTop + LContentBottom - LContentTop) div LItemH);
        PushPartStyleFont(D2D, ResolvedPartStyle('item', ssNormal), Font.Name, Font.Size);
        for var I := LFirst to LLast do
        begin
          PaintRow(D2D, I, RowRect(I));
        end;
        PopPartStyleFont(D2D, Font.Name, Font.Size);
      end;

      // 스플리터 세로선
      D2D.DrawVLine(FSplitterPos, LContentTop, LContentBottom,
        ThemeColorOr('inspector.splitter', Theme('border')));
    finally
      D2D.PopClip;
    end;

    { 하단 줄 — 클립 밖에서 그린다(행 영역에 잘리지 않게). }
    PaintBottomBars(D2D);

    PaintScrollBars(D2D);
  finally
    D2D.EndDraw;
  end;
end;

procedure TCustomObjectInspector.PaintHeader(AD2D: TD2DCanvas; const ARect: TRect);
begin
  if ARect.Height <= 0 then
  begin
    Exit;
  end;

  { 시트(::header)가 값을 주면 그것을, 없으면 inspector.header.* 토큰 그대로 }
  var LHeaderStyle := ResolvedPartStyle('header', ssNormal);
  var LHeaderBg: TColor;
  ResolveStyleColor(LHeaderStyle.Bg, ThemeColorOr('inspector.header.bg', Theme('bg.secondary')), LHeaderBg);
  var LHeaderLine: TColor;
  ResolveStyleColor(LHeaderStyle.BorderColor, ThemeColorOr('inspector.header.line', Theme('border')), LHeaderLine);
  var LColor: TColor;
  ResolveStyleColor(LHeaderStyle.Fg, ThemeColorOr('inspector.header.fg', Theme('text.secondary')), LColor);

  AD2D.FillRect(ARect, LHeaderBg);
  AD2D.DrawHLine(ARect.Left, ARect.Right, ARect.Bottom - 1, LHeaderLine);

  var LPad := Scaled96(TEXT_PAD_96);
  AD2D.DrawTextRect(Rect(ARect.Left + LPad, ARect.Top, FSplitterPos, ARect.Bottom),
    GetHeaderPropText, taLeftJustify, LColor, 1.0, 0);
  AD2D.DrawTextRect(Rect(FSplitterPos + LPad, ARect.Top, ARect.Right, ARect.Bottom),
    GetHeaderValueText, taLeftJustify, LColor, 1.0, 0);
end;

procedure TCustomObjectInspector.PaintRow(AD2D: TD2DCanvas; AIndex: Integer;
  const ARect: TRect);
begin
  var LItem := FVisible[AIndex];

  { 1) 행 배경 }
  if LItem.Kind = iikCategory then
  begin
    AD2D.FillRect(ARect, ThemeColorOr('inspector.category', Theme('bg.tertiary')));
  end;

  { 2) 거터 — 선택/핫 강조보다 먼저 그린다.
    주의: <b>분류 행에는 거터를 덮어쓰지 않는다.</b> 위에서 칠한 분류 배경을 거터가 다시
    덮어써, ± 단추가 앉은 왼쪽 띠만 다른 색이 됐다 — 한 줄짜리 분류 막대가 단추
    자리에서 끊겨 보인다(실측 화면). 분류는 <b>행 전체가 하나의 막대</b>이므로 그 위에
    다른 띠를 얹을 이유가 없다. 아래 3)의 선택 강조를 거터까지 덮게 한 것과 같은 뜻이다. }
  var LGutterRight := (LItem.Level + 1) * FGutterWidth;
  if FShowGutter and (LItem.Kind <> iikCategory) then
  begin
    AD2D.FillRect(Rect(ARect.Left, ARect.Top, LGutterRight, ARect.Bottom),
      ThemeColorOr('inspector.gutter', Theme('bg.secondary')));

    { 주의: 경계선은 <b>따로 끌 수 있다</b> — 중첩이 깊으면 깊이마다 한 칸씩 밀려 계단이 된다.
      까닭은 ShowGutterEdge 프로퍼티 주석 참조. }
    if FShowGutterEdge then
    begin
      AD2D.DrawVLine(LGutterRight - 1, ARect.Top, ARect.Bottom,
        ThemeColorOr('inspector.gutter.edge', Theme('border')));
    end;
  end;

  { 3) 선택/핫 강조 — 거터(± 글리프 자리)까지 <b>행 전체</b>를 덮는다.
    주의: 이 블록은 거터보다 뒤에 둔다. 먼저 두면 거터가 강조를 덮어써 막대가 글리프
    상자 바로 오른쪽에서 시작하고, 버튼과 막대가 맞붙어 보인다. 강조는 "이 행이
    선택됐다" 는 뜻이므로 그 행의 ± 버튼도 포함하는 것이 맞다. }
  { 시트(::item)가 색을 주면 그것을, 없으면 토큰 — 선택은 ssSelected, 핫은 ssHover 의 Bg.
    시트 색은 불투명으로 칠한다(토큰 기본 값만 반투명 강조). }
  var LItemStyle := ResolvedPartStyle('item', ssNormal);
  var LRowColor: TColor;
  if LItem = FSelected then
  begin
    if ResolveStyleColor(ResolvedPartStyle('item', ssSelected).Bg, STYLE_TRANSPARENT, LRowColor) then
    begin
      AD2D.FillRect(ARect, LRowColor);
    end
    else
    begin
      AD2D.FillRect(ARect, ThemeColorOr('inspector.selected', Theme('accent')), 0.18);
    end;
  end
  else
  if LItem = FHot then
  begin
    if ResolveStyleColor(ResolvedPartStyle('item', ssHover).Bg, STYLE_TRANSPARENT, LRowColor) then
    begin
      AD2D.FillRect(ARect, LRowColor);
    end
    else
    begin
      AD2D.FillRect(ARect, ThemeColorOr('inspector.hot', Theme('border')), 0.40);
    end;
  end;

  var LNameColor: TColor;
  ResolveStyleColor(LItemStyle.Fg, ThemeColorOr('inspector.name', Theme('text')), LNameColor);

  { 4) ± 글리프 }
  if LItem.Expandable then
  begin
    var LGlyph := GlyphRect(AIndex);
    // 테두리 — 십자선과 동일한 1px·동일색으로 그린다. DrawRect 는 픽셀 중심(+0.5) 오프셋이
    // 없어 정수 좌표에서 안티앨리어싱이 2px 로 번져 굵고 흐리게 보이므로, 십자선과 같은
    // 선 프리미티브(DrawHLine/DrawVLine)로 상/하/좌/우 4변을 그린다(alpha·width 기본 = full·1px).
    // Right/Bottom 은 배타적 경계이므로 4변 모두 포함 경계(Left,Top)-(Right-1,Bottom-1)로 맞춘다.
    AD2D.DrawHLine(LGlyph.Left, LGlyph.Right - 1, LGlyph.Top, LNameColor);
    AD2D.DrawHLine(LGlyph.Left, LGlyph.Right - 1, LGlyph.Bottom - 1, LNameColor);
    AD2D.DrawVLine(LGlyph.Left, LGlyph.Top, LGlyph.Bottom - 1, LNameColor);
    AD2D.DrawVLine(LGlyph.Right - 1, LGlyph.Top, LGlyph.Bottom - 1, LNameColor);

    var LCX := (LGlyph.Left + LGlyph.Right) div 2;
    var LCY := (LGlyph.Top + LGlyph.Bottom) div 2;
    var LArm := System.Math.Max(1, LGlyph.Width div 2 - 2);
    AD2D.DrawHLine(LCX - LArm, LCX + LArm + 1, LCY, LNameColor);
    if not LItem.Expanded then
    begin
      AD2D.DrawVLine(LCX, LCY - LArm, LCY + LArm + 1, LNameColor);
    end;
  end;

  { 5) 이름 }
  if IsItemReadOnly(LItem) and (LItem.Kind <> iikCategory) then
  begin
    LNameColor := ThemeColorOr('inspector.readonly', Theme('text.disabled'));
  end
  else
  if LItem.Expandable and (LItem.Kind <> iikCategory) then
  begin
    LNameColor := ThemeColorOr('inspector.subprop', Theme('text.link'));
  end;

  AD2D.DrawTextRect(NameRect(AIndex), ItemCaption(LItem), taLeftJustify, LNameColor, 1.0, 0);

  if Assigned(FOnGetItemMarked) and FOnGetItemMarked(Self, LItem) then
  begin
    var LSize := Scaled96(7);
    var LRight := NameRect(AIndex).Right - 1;
    for var I := 0 to LSize - 1 do
      AD2D.DrawHLine(LRight - LSize + I, LRight, ARect.Top + I, Theme('status.warning'));
  end;

  { 6) 값 셀 — 카테고리는 값이 없다 }
  if LItem.Kind <> iikCategory then
  begin
    var LEditor := EditorFor(LItem);
    if Assigned(LEditor) then
    begin
      var LValueRect := ValueRect(AIndex);
      var LTextLeft := LValueRect.Left + Scaled96(TEXT_PAD_96);
      var LAttrs := LEditor.GetAttributes;
      var LExtra := ExtraRect(AIndex);

      if (ieaCheckBox in LAttrs) and (not LExtra.IsEmpty) then
      begin
        AD2D.DrawRect(LExtra, LNameColor, 0.8);
        if LEditor.Checked then
        begin
          AD2D.DrawCheckmark((LExtra.Left + LExtra.Right) div 2,
            (LExtra.Top + LExtra.Bottom) div 2, LExtra.Width - 4,
            ThemeColorOr('inspector.value', Theme('text')));
        end;

        LTextLeft := LExtra.Right + Scaled96(TEXT_PAD_96);
      end
      else
      if (ieaColorChip in LAttrs) and (not LExtra.IsEmpty) then
      begin
        AD2D.FillRect(LExtra, LEditor.ChipColor);
        // 색상칩 테두리 — 하드코딩 검정은 다크 테마에서 튄다. 테마 토큰을 따른다.
        AD2D.DrawRect(LExtra, ThemeColorOr('inspector.chip.border', Theme('border.strong')), 0.8);
        LTextLeft := LExtra.Right + Scaled96(TEXT_PAD_96);
      end;

      // Keep the displayed value clear of the dialog button.
      var LTextRight := LValueRect.Right;
      var LDlgBtn := DialogButtonRect(AIndex);
      if not LDlgBtn.IsEmpty then
      begin
        LTextRight := LDlgBtn.Left;
        AD2D.FillRect(LDlgBtn, ThemeColorOr('inspector.header.bg', Theme('bg.secondary')));
        AD2D.DrawRect(LDlgBtn, LNameColor, 0.8);
        AD2D.DrawTextRect(LDlgBtn, '...', taCenter,
          ThemeColorOr('inspector.value', Theme('text')), 1.0, 0);
      end;
      var LBoolBtn := BooleanButtonRect(AIndex);
      if not LBoolBtn.IsEmpty then
      begin
        LTextRight := LBoolBtn.Left;
        var LX := (LBoolBtn.Left + LBoolBtn.Right) div 2;
        var LY := (LBoolBtn.Top + LBoolBtn.Bottom) div 2;
        var LArm := Scaled96(3);
        AD2D.DrawLine(LX - LArm, LY - 1, LX, LY + LArm - 1, LNameColor);
        AD2D.DrawLine(LX, LY + LArm - 1, LX + LArm, LY - 1, LNameColor);
      end;

      var LNonDefault := IsItemValueBold(LItem);
      var LValueColor := ThemeColorOr('inspector.value', Theme('text'));
      ResolveStyleColor(LItemStyle.Fg, LValueColor, LValueColor);
      if LNonDefault then
      begin
        LValueColor := ThemeColorOr('inspector.value.nondefault', Theme('text'));
        AD2D.SetFont(Font.Name, Font.Size, True);
      end;

      { 주의: <b>대상이 죽었다고 통보받았으면 값을 읽지 않는다.</b> 읽으면 RTTI 가 해제된
        인스턴스를 역참조해 AV 가 난다 — 실측으로 TObject.InheritsFrom 에서 죽었다.
        소유자가 곧 SetObjects 로 다시 묶으므로 이 상태는 한 프레임뿐이다. }
      var LValueText := '';

      if not FSubjectsStale then
      begin
        LValueText := LEditor.GetValueText;
      end;

      LEditor.DisplayText := LValueText;

      AD2D.DrawTextRect(Rect(LTextLeft, LValueRect.Top, LTextRight, LValueRect.Bottom),
        StringReplace(LValueText, '&', '&&', [rfReplaceAll]), taLeftJustify, LValueColor, 1.0, 0);

      // 볼드로 바꿨으면 반드시 원래 폰트로 복원한다(이후 행이 볼드로 오염된다).
      if LNonDefault then
      begin
        AD2D.SetFont(Font.Name, Font.Size, False);
      end;
    end;
  end;

  { 7) 행 구분선 }
  if FShowGridLines then
  begin
    // 주의: <b>거터 위로는 긋지 않는다.</b> 구분선은 옅어서(알파 0.35) 값 칸의 밝은 바탕에서는
    // 거의 보이지 않는데, 거터의 어두운 띠 위에서만 또렷해져 <b>왼쪽에 짧은 가로선</b>이
    // 늘어선 것처럼 보인다("인스펙터 좌측에 수평선은 왜 있나"). 거터는 제
    // 세로 경계선으로 이미 갈려 있어 가로선이 지날 이유가 없다.
    // 주의: 경계선을 껐어도(ShowGutterEdge=False) 거터 위로는 여전히 긋지 않는다 — 가로선이
    //   또렷해 보이는 것은 <b>어두운 띠</b> 때문이지 세로선 때문이 아니다.
    var LGridLeft := ARect.Left;
    if FShowGutter then
    begin
      LGridLeft := LGutterRight;
    end;

    AD2D.DrawHLine(LGridLeft, ARect.Right, ARect.Bottom - 1,
      ThemeColorOr('inspector.grid', Theme('border.subtle')), 0.35);
  end;
end;

procedure TCustomObjectInspector.PaintTabBar(AD2D: TD2DCanvas; const ARect: TRect);
begin
  if ARect.Height <= 0 then
  begin
    Exit;
  end;

  var LMid := ARect.Left + ARect.Width div 2;
  var LPropRect := Rect(ARect.Left, ARect.Top, LMid, ARect.Bottom);
  var LEventRect := Rect(LMid, ARect.Top, ARect.Right, ARect.Bottom);
  var LActiveColor := ThemeColorOr('inspector.tab.active', Theme('bg'));
  var LInactiveColor := ThemeColorOr('inspector.tab.inactive', Theme('tab.bar'));

  if FActivePage = ipProperties then
  begin
    AD2D.FillRect(LPropRect, LActiveColor);
  end
  else
  begin
    AD2D.FillRect(LPropRect, LInactiveColor);
  end;

  if FActivePage = ipEvents then
  begin
    AD2D.FillRect(LEventRect, LActiveColor);
  end
  else
  begin
    AD2D.FillRect(LEventRect, LInactiveColor);
  end;

  var LFg := ThemeColorOr('inspector.tab.fg', Theme('text'));
  AD2D.DrawTextRect(LPropRect, SRes(@SInspectorTabProperties), taCenter, LFg, 1.0, 0);
  AD2D.DrawTextRect(LEventRect, SRes(@SInspectorTabEvents), taCenter, LFg, 1.0, 0);

  AD2D.DrawHLine(ARect.Left, ARect.Right, ARect.Bottom - 1,
    ThemeColorOr('inspector.tab.border', Theme('border')));
end;

procedure TCustomObjectInspector.PositionSearch;
begin
  if not Assigned(FSearch) then
  begin
    Exit;
  end;

  // 핸들이 없으면 ClientWidth 접근이 핸들을 강제 생성한다(Parent 미설정 상태에서
  // EInvalidOperation 발생) — ClampSplitterPos 와 동일한 이유로 건너뛴다.
  if not HandleAllocated then
  begin
    Exit;
  end;

  { inset at the sides too: a box flush with the inspector's edge doubles the panel's border line there }
  FSearch.BoundsRect := Rect(Scaled96(SEARCH_GAP_96), Scaled96(SEARCH_GAP_96), ClientWidth - Scaled96(SEARCH_GAP_96),
    SearchHeight - Scaled96(SEARCH_GAP_96));
end;

procedure TCustomObjectInspector.RebuildFromSource;
begin
  // 재구축 순서(UAF 방지): 편집기 무효화 → 에디터 캐시 비우기 → 항목 해제 → 참조 초기화 → 재생성
  CancelEdit;
  FEditors.Clear;
  FVisible.Clear;
  FSelected := nil;
  FHot := nil;
  FRoots.Clear;

  if Assigned(FSource) then
  begin
    FSource.BuildRoot(FRoots);
    ApplyBeforeAddFilter(FRoots);   // OnBeforeAddItem veto — 트리 구축 직후 재귀 적용

    // 검색 필터가 켜진 채로 소스가 바뀌면 새 트리에도 같은 필터를 적용한다(검색창 텍스트·
    // FFilterText·트리 표시 상태를 항상 일치시킨다).
    if FFilterText <> '' then
    begin
      for var LRoot in FRoots do
      begin
        MarkFilter(LRoot, FFilterText);
      end;
    end;

    // BeginUpdate 로 감싸 복원 노드마다 RebuildVisible+Invalidate 가 반복되지 않게 한다.
    BeginUpdate;
    try
      for var LRoot in FRoots do
      begin
        RestoreExpandState(LRoot);
      end;
    finally
      EndUpdate;
    end;
  end;

  RebuildVisible;
  Invalidate;
end;

function TCustomObjectInspector.VisibleItem(const AName: string): TInspectorItem;
begin
  for var LItem in FVisible do
  begin
    if SameText(LItem.Name, AName) then
    begin
      Exit(LItem);
    end;
  end;

  Result := nil;
end;

function TCustomObjectInspector.CycleValue(AItem: TInspectorItem): Boolean;
begin
  Result := False;
  if not Assigned(AItem) or IsItemReadOnly(AItem) then
  begin
    Exit;
  end;

  var LEditor := EditorFor(AItem);
  if not Assigned(LEditor) or (LEditor.GetEditKind <> iekDropDown) then
  begin
    Exit;
  end;

  var LValues := TStringList.Create;
  try
    LEditor.GetValues(LValues);
    if LValues.Count < 2 then
    begin
      Exit;
    end;

    var LAt := LValues.IndexOf(LEditor.GetValueText);
    CancelEdit;
    Result := LEditor.SetValueText(LValues[(LAt + 1) mod LValues.Count]);
    if Result then
    begin
      AfterValueChanged(AItem);
    end;
  finally
    LValues.Free;
  end;
end;

function TCustomObjectInspector.CategoryNames: TArray<string>;
begin
  Result := nil;
  for var LRoot in FRoots do
  begin
    if LRoot.Kind = iikCategory then
    begin
      Result := Result + [LRoot.Caption];
    end;
  end;
end;

function TCustomObjectInspector.CategoryVisible(const AName: string): Boolean;
begin
  Result := FHiddenCategories.IndexOf(AName) < 0;
end;

procedure TCustomObjectInspector.SetCategoryVisible(const AName: string; AVisible: Boolean);
begin
  if CategoryVisible(AName) = AVisible then
  begin
    Exit;
  end;

  if AVisible then
  begin
    FHiddenCategories.Delete(FHiddenCategories.IndexOf(AName));
  end
  else
  begin
    FHiddenCategories.Add(AName);
  end;

  RebuildVisible;
  Invalidate;
end;

procedure TCustomObjectInspector.RebuildVisible;

  // 카테고리 행은 자식(재귀 포함) 중 현재 탭에 속하는 항목이 하나라도 있어야 보인다.
  // 빈 카테고리 헤더가 뜨는 것을 막는다(브리프 요구).
  function CategoryHasTabChild(AItem: TInspectorItem; AWantEvent: Boolean): Boolean;
  begin
    Result := False;
    for var LChild in AItem.Children do
    begin
      if LChild.Kind = iikCategory then
      begin
        Result := CategoryHasTabChild(LChild, AWantEvent);
      end
      else
      begin
        Result := (LChild.Kind = iikEvent) = AWantEvent;
      end;

      if Result then
      begin
        Exit;
      end;
    end;
  end;

  procedure AddNode(AItem: TInspectorItem);
  begin
    if not AItem.MatchesFilter then
    begin
      Exit;
    end;

    if (AItem.Kind = iikCategory) and (FHiddenCategories.IndexOf(AItem.Caption) >= 0) then
    begin
      Exit;
    end;

    if FShowPages then
    begin
      var LWantEvent := FActivePage = ipEvents;
      if AItem.Kind = iikCategory then
      begin
        if not CategoryHasTabChild(AItem, LWantEvent) then
        begin
          Exit;
        end;
      end
      else
      if (AItem.Kind = iikEvent) <> LWantEvent then
      begin
        Exit;
      end;
    end;

    FVisible.Add(AItem);
    if AItem.Expanded then
    begin
      for var LChild in AItem.Children do
      begin
        AddNode(LChild);
      end;
    end;
  end;

begin
  FVisible.Clear;
  for var LRoot in FRoots do
  begin
    AddNode(LRoot);
  end;

  // 핸들이 없으면 ClientWidth 접근이 핸들을 강제 생성한다(Parent 미설정 상태에서
  // EInvalidOperation 발생). 이 경우 콘텐츠 크기 계산을 건너뛰고 dirty 를 유지해
  // 핸들 생성 후 첫 Paint(FVisibleDirty 체크) 또는 Resize 에서 다시 계산되게 한다.
  if HandleAllocated then
  begin
    FVisibleDirty := False;
    SetContentSize(ClientWidth, FVisible.Count * EffectiveItemHeight);
  end
  else
  begin
    FVisibleDirty := True;
  end;

  // 주의: 가시 행 목록·행 메트릭이 바뀌는 모든 경로(InternalExpand/Collapse 직접 호출,
  //   EndUpdate 의 일괄 재계산, Paint 의 지연 재계산 등)가 이 함수를 거친다 — 편집 중이면
  //   여기 한 곳에서만 재배치해도 누락 없이 커버된다(호출부마다 흩뿌리지 않는다).
  UpdateEditorBounds;
end;

procedure TCustomObjectInspector.Resize;
begin
  inherited;

  // 폭이 좁아져 SplitterPos 가 범위를 벗어나면 값 열이 클라이언트 밖으로 사라지고
  // 스플리터 히트테스트도 성립하지 않아 마우스로 되돌릴 수 없다 — 매 리사이즈마다 재클램프한다.
  var LPos := ClampSplitterPos(FSplitterPos);
  if LPos <> FSplitterPos then
  begin
    FSplitterPos := LPos;
    Invalidate;
  end;

  PositionSearch;
  FVisibleDirty := True;
  UpdateEditorBounds;
end;

procedure TCustomObjectInspector.RestoreExpandState(AItem: TInspectorItem);
begin
  var LExpanded := False;
  if FExpandState.TryGetValue(AItem.QualifiedName, LExpanded) and LExpanded then
  begin
    InternalExpand(AItem, False);
  end;

  if not AItem.Expanded then
  begin
    Exit;
  end;

  for var LChild in AItem.Children do
  begin
    RestoreExpandState(LChild);
  end;
end;

function TCustomObjectInspector.RowRect(AIndex: Integer): TRect;
begin
  var LItemH := EffectiveItemHeight;
  var LTop := ContentTop + AIndex * LItemH - ScrollTop;
  Result := Rect(0, LTop, ClientWidth, LTop + LItemH);
end;

function TCustomObjectInspector.Scaled96(AValue: Integer): Integer;
begin
  Result := MulDiv(AValue, CurrentPPI, 96);
end;

procedure TCustomObjectInspector.Scrolled;
begin
  inherited;

  // 편집기는 windowed 자식이라 스크롤해도 스스로 움직이지 않는다 — 따라 움직이게 한다.
  // (취소하지 않고 재배치하는 쪽을 택했다: 휠이 살짝 돌아갔다고 입력 중인 텍스트를 버리면
  //  사용자가 작업을 잃는다. 단, 편집 행이 뷰포트를 벗어나면 헤더 위로 떠오르므로 그때는 취소.)
  UpdateEditorBounds;
end;

function TCustomObjectInspector.ScrollViewportRect: TRect;
begin
  Result := Rect(0, ContentTop, ClientWidth, ContentBottom);
end;

procedure TCustomObjectInspector.SetShowCommandBar(AValue: Boolean);
begin
  if FShowCommandBar <> AValue then
  begin
    FShowCommandBar := AValue;
    BuildCommands;
    RebuildVisible;
    Invalidate;
  end;
end;

procedure TCustomObjectInspector.SetShowStatusBar(AValue: Boolean);
begin
  if FShowStatusBar <> AValue then
  begin
    FShowStatusBar := AValue;
    RebuildVisible;
    Invalidate;
  end;
end;

function TCustomObjectInspector.SearchHeight: Integer;
begin
  if FShowSearch then
  begin
    Result := Scaled96(SEARCH_HEIGHT_96 + 2 * SEARCH_GAP_96);
  end
  else
  begin
    Result := 0;
  end;
end;

procedure TCustomObjectInspector.SelectItem(AItem: TInspectorItem);
begin
  if FSelected = AItem then
  begin
    Exit;
  end;

  if Assigned(AItem) and Assigned(FOnSelectItem) and (not FOnSelectItem(Self, AItem)) then
  begin
    Exit;
  end;

  FSelected := AItem;
  Invalidate;
end;

procedure TCustomObjectInspector.SetActivePage(AValue: TInspectorPage);
begin
  if FActivePage = AValue then
  begin
    Exit;
  end;

  // 편집 중인 행은 다른 탭의 가시 목록에서는 존재하지 않을 수 있다 — 먼저 취소한다.
  CancelEdit;
  FActivePage := AValue;
  FSelected := nil;
  FVisibleDirty := True;
  Invalidate;
end;

procedure TCustomObjectInspector.SetComponent(AValue: TObject);
begin
  // 다중 대상(SetObjects) 상태에서는 같은 기준 객체를 다시 대입해도 단일 소스로 되돌려야 한다.
  if (FComponent = AValue) and not FMultiple then
  begin
    Exit;
  end;

  if not Assigned(AValue) then
  begin
    SetSource(nil);   // SetSource → ClearTargets 가 FComponent·감시 목록을 정리한다.
    Exit;
  end;

  var LRtti := TRttiInspectorSource.Create(AValue);
  LRtti.ObjectVisibility := FObjectVisibility;
  LRtti.SortByCategory := FSortByCategory;
  SetSource(LRtti);   // 인터페이스 대입 — 수명은 참조 카운트가 관리한다.

  // 주의: SetSource 가 ClearTargets 로 대상 추적 상태를 비우므로 반드시 그 뒤에 세운다
  //   (SetObjects 와 동일한 순서 — 먼저 세우면 SetSource 가 방금 세운 값을 지운다).
  FComponent := AValue;
  if AValue is TComponent then
  begin
    TComponent(AValue).FreeNotification(Self);
      { 주의: 뗄 때 쓰려고 담아 둔다(위 ClearTargets 설명 참고). }
      if FNotified.IndexOf(TComponent(AValue)) < 0 then
      begin
        FNotified.Add(TComponent(AValue));
      end;
  end;
end;

procedure TCustomObjectInspector.SetFixedSplitter(AValue: Boolean);
begin
  if FFixedSplitter = AValue then
  begin
    Exit;
  end;

  FFixedSplitter := AValue;
  if FFixedSplitter then
  begin
    FSplitterDown := False;
    FSplitterHot := False;
    Cursor := crDefault;
  end;
end;

function TCustomObjectInspector.GetHeaderPropText: string;
begin
  Result := FHeaderPropText;
  if Result = '' then
  begin
    Result := SRes(@SInspectorHeaderPropText);
  end;
end;

function TCustomObjectInspector.GetHeaderValueText: string;
begin
  Result := FHeaderValueText;
  if Result = '' then
  begin
    Result := SRes(@SInspectorHeaderValueText);
  end;
end;

function TCustomObjectInspector.IsHeaderPropTextStored: Boolean;
begin
  Result := FHeaderPropText <> '';
end;

function TCustomObjectInspector.IsHeaderValueTextStored: Boolean;
begin
  Result := FHeaderValueText <> '';
end;

function TCustomObjectInspector.IsGutterWidthStored: Boolean;
begin
  Result := FGutterWidth <> MulDiv(GUTTER_WIDTH_96, CurrentPPI, 96);
end;

function TCustomObjectInspector.IsItemHeightStored: Boolean;
begin
  Result := FItemHeight <> MulDiv(ITEM_HEIGHT_96, CurrentPPI, 96);
end;

function TCustomObjectInspector.IsSplitterPosStored: Boolean;
begin
  Result := FSplitterPos <> MulDiv(SPLITTER_DEF_96, CurrentPPI, 96);
end;

procedure TCustomObjectInspector.SetGutterWidth(AValue: Integer);
begin
  if AValue < 4 then
  begin
    AValue := 4;
  end;

  if FGutterWidth = AValue then
  begin
    Exit;
  end;

  FGutterWidth := AValue;
  Invalidate;

  // 거터 폭은 이름 셀 위치만 바꾸고 값 셀(편집기 위치)에는 영향이 없지만, 다른 메트릭
  // setter 와 동일하게 방어적으로 호출한다 — GutterWidth 는 FVisibleDirty 를 세우지
  // 않아 RebuildVisible 을 거치지 않으므로 여기서 직접 부르지 않으면 누락된다.
  UpdateEditorBounds;
end;

procedure TCustomObjectInspector.SetItemHeight(AValue: Integer);
begin
  if AValue < 4 then
  begin
    AValue := 4;
  end;

  if FItemHeight = AValue then
  begin
    Exit;
  end;

  FItemHeight := AValue;
  FVisibleDirty := True;
  Invalidate;
end;

procedure TCustomObjectInspector.SetObjects(const AObjects: array of TObject);
begin
  CancelEdit;   // 새 소스를 붙이기 전에 편집기를 닫는다(SetSource 와 동일한 UAF 방지 순서)
  if Length(AObjects) = 0 then
  begin
    Component := nil;   // SetSource → ClearTargets 가 감시 목록까지 정리한다.
    Exit;
  end;

  var LRtti := TRttiInspectorSource.Create(AObjects[0]);
  LRtti.ObjectVisibility := FObjectVisibility;
  LRtti.SortByCategory := FSortByCategory;
  LRtti.SetObjects(AObjects);   // 단일 객체는 길이 1인 특수 케이스 — 같은 경로를 탄다.

  SetSource(LRtti);   // 인터페이스 대입 — 수명은 참조 카운트가 관리한다.

  // 주의: SetSource 가 ClearTargets 로 대상 추적 상태(FComponent·FMultiObjects·FMultiple·
  //   FreeNotification)를 비우므로 반드시 그 뒤에 다시 세운다 — 먼저 세우면 SetSource
  //   호출 경로에서 방금 세운 값이 지워진다.
  FComponent := AObjects[0];    // Component getter 가 기준 객체를 가리키도록 유지

  // 주의: 감시 목록 갱신 — 등록된 모든 원소(기준 포함)에 FreeNotification 을 건다. 이걸 빼먹으면
  //   비-기준 객체가 해제됐을 때 통보를 못 받아 다음 Paint 가 dangling 인스턴스를 역참조한다
  //   (리뷰 Important). TComponent 가 아닌 TObject 는 감시할 수 없다 — SetObjects XML doc 참조.
  for var LObj in AObjects do
  begin
    if (not Assigned(LObj)) or FMultiObjects.Contains(LObj) then
    begin
      Continue;
    end;

    FMultiObjects.Add(LObj);
    if LObj is TComponent then
    begin
      TComponent(LObj).FreeNotification(Self);
      if FNotified.IndexOf(TComponent(LObj)) < 0 then
      begin
        FNotified.Add(TComponent(LObj));
      end;
    end;
  end;

  FMultiple := Length(AObjects) > 1;
end;

procedure TCustomObjectInspector.SetObjectVisibility(AValue: TMemberVisibility);
begin
  if FObjectVisibility = AValue then
  begin
    Exit;
  end;

  FObjectVisibility := AValue;
  if Assigned(FComponent) then
  begin
    var LComponent := FComponent;
    FComponent := nil;      // 강제 재부착(같은 대상이라도 소스를 새 설정으로 다시 만든다)
    SetComponent(LComponent);
  end;
end;

procedure TCustomObjectInspector.SetSelectedItem(AValue: TInspectorItem);
begin
  SelectItem(AValue);
end;

procedure TCustomObjectInspector.SetShowGridLines(AValue: Boolean);
begin
  if FShowGridLines = AValue then
  begin
    Exit;
  end;

  FShowGridLines := AValue;
  Invalidate;
end;

procedure TCustomObjectInspector.SetShowGutter(AValue: Boolean);
begin
  if FShowGutter = AValue then
  begin
    Exit;
  end;

  FShowGutter := AValue;
  Invalidate;
end;

procedure TCustomObjectInspector.SetShowGutterEdge(AValue: Boolean);
begin
  if FShowGutterEdge = AValue then
  begin
    Exit;
  end;

  FShowGutterEdge := AValue;
  Invalidate;
end;

procedure TCustomObjectInspector.SetShowHeader(AValue: Boolean);
begin
  if FShowHeader = AValue then
  begin
    Exit;
  end;

  FShowHeader := AValue;
  FVisibleDirty := True;
  Invalidate;
end;

procedure TCustomObjectInspector.SetShowItemHint(AValue: Boolean);
begin
  if FShowItemHint = AValue then
  begin
    Exit;
  end;

  FShowItemHint := AValue;

  // 끄면 인스펙터가 넣어 둔 잘린-텍스트 힌트를 남기지 않는다.
  if not FShowItemHint then
  begin
    Hint := '';
  end;
end;

procedure TCustomObjectInspector.SetShowPages(AValue: Boolean);
begin
  if FShowPages = AValue then
  begin
    Exit;
  end;

  CancelEdit;
  FShowPages := AValue;
  FSelected := nil;
  FVisibleDirty := True;
  Invalidate;
end;

procedure TCustomObjectInspector.SetShowSearch(AValue: Boolean);
begin
  if FShowSearch = AValue then
  begin
    Exit;
  end;

  FShowSearch := AValue;
  if FShowSearch then
  begin
    EnsureSearchEdit.Visible := True;
  end
  else
  begin
    if Assigned(FSearch) then
    begin
      FSearch.Text := '';
      FSearch.Visible := False;
    end;

    // 검색창을 끄면 필터도 함께 해제한다 — 숨긴 채로 필터가 남으면 트리가 빈 채로 보인다.
    ApplyFilter('');
  end;

  PositionSearch;
  FVisibleDirty := True;
  Invalidate;
end;

procedure TCustomObjectInspector.SetSortByCategory(AValue: Boolean);
begin
  if FSortByCategory = AValue then
  begin
    Exit;
  end;

  FSortByCategory := AValue;
  if Assigned(FComponent) then
  begin
    var LComponent := FComponent;
    FComponent := nil;
    SetComponent(LComponent);
  end;
end;

procedure TCustomObjectInspector.SetSource(const AValue: IInspectorSource);
begin
  if FSource = AValue then
  begin
    Exit;
  end;

  // ① 편집기 무효화 → ② 에디터 캐시 비우기 → ③ 항목 해제 → ④ 선택 초기화 → ⑤ 새 소스 부착
  CancelEdit;
  FEditors.Clear;
  FVisible.Clear;
  FSelected := nil;
  FHot := nil;
  FRoots.Clear;

  // 주의: 사용자가 Source 를 직접 대입하면(수동 소스 등) 이전 Component/SetObjects 가 남긴 대상
  //   추적 상태(FComponent·FMultiObjects·FMultiple·FreeNotification)가 새 소스와 어긋난다 —
  //   여기서 통째로 정리해 "소스 종류 ↔ 대상 추적 상태" 일관성을 지킨다. SetComponent/
  //   SetObjects 는 이 메서드 호출이 끝난 뒤에 자기 상태를 세우므로 지워지지 않는다.
  ClearTargets;

  if Assigned(FSource) then
  begin
    FSource.Detach;
  end;

  FSource := AValue;
  if Assigned(FSource) then
  begin
    FSource.Attach(Self);
  end;

  RebuildFromSource;
end;

procedure TCustomObjectInspector.SetSplitterPos(AValue: Integer);
begin
  var LPos := ClampSplitterPos(AValue);
  if Assigned(FOnSplitterPosChanged) then
  begin
    FOnSplitterPosChanged(Self, LPos);
    LPos := ClampSplitterPos(LPos);
  end;

  if FSplitterPos = LPos then
  begin
    Exit;
  end;

  FSplitterPos := LPos;
  Invalidate;
  UpdateEditorBounds;   // 값 셀의 좌변이 움직였다 — 편집 중이면 편집기도 따라간다.
end;

procedure TCustomObjectInspector.ShowEditError(AItem: TInspectorItem; const AText: string);
begin
  if (not Assigned(AItem)) or (not HandleAllocated) then
  begin
    Exit;
  end;

  var LIndex := ItemIndex(AItem);
  if LIndex < 0 then
  begin
    Exit;
  end;

  if not Assigned(FEditErrorHint) then
  begin
    FEditErrorHint := THintWindow.Create(Self);
  end;

  FEditErrorHint.Font.Name := Font.Name;
  FEditErrorHint.Font.Size := Font.Size;

  // 실패한 행 바로 아래에 잠깐 띄운다(모달 아님) — 일정 시간 뒤 타이머가 숨긴다.
  var LRow := RowRect(LIndex);
  var LAnchor := ClientToScreen(Point(LRow.Left, LRow.Bottom));
  var LRect := FEditErrorHint.CalcHintRect(300, AText, nil);
  Winapi.Windows.OffsetRect(LRect, LAnchor.X, LAnchor.Y);
  FEditErrorHint.ActivateHint(LRect, AText);

  Winapi.Windows.SetTimer(Handle, EDIT_ERROR_HINT_TIMER_ID, EDIT_ERROR_HINT_MS, nil);
end;

function TCustomObjectInspector.TabBarHeight: Integer;
begin
  if FShowPages then
  begin
    Result := Scaled96(TAB_HEIGHT_96);
  end
  else
  begin
    Result := 0;
  end;
end;

function TCustomObjectInspector.IsSplitterHit(AX, AY: Integer): Boolean;
begin
  // Keep the grab area on the name side so it cannot steal a click on the value text.
  Result := not FFixedSplitter and (AY >= ContentTop) and (AX <= FSplitterPos) and
    (AX >= FSplitterPos - Scaled96(SPLITTER_GRAB_96));
end;

procedure TCustomObjectInspector.TrackItemChange(AItem: TInspectorItem; AIndex: Integer);
begin
  if (not FTrackChange) or (not Assigned(AItem)) or (AIndex < 0) then
  begin
    Exit;
  end;

  if AItem.Kind = iikCategory then
  begin
    Exit;
  end;

  var LEditor := EditorFor(AItem);
  if not Assigned(LEditor) then
  begin
    Exit;
  end;

  // 폴링하지 않는다 — 클릭 시점에 한 번만 실제 값을 읽어 마지막으로 그린 텍스트와 비교한다.
  var LText := LEditor.GetValueText;
  if LText = LEditor.DisplayText then
  begin
    Exit;
  end;

  LEditor.DisplayText := LText;
  if not HandleAllocated then
  begin
    Exit;
  end;

  var LRect := RowRect(AIndex);
  Invalidate;  { the control's own: Handle is a message-only window (windowless SC), InvalidateRect on it paints nothing }
end;

procedure TCustomObjectInspector.UpdateEditorBounds;
begin
  if not Assigned(FEditingItem) then
  begin
    Exit;
  end;

  var LIndex := ItemIndex(FEditingItem);
  if LIndex < 0 then
  begin
    // 편집 중이던 행이 가시 목록에서 사라졌다(재구축/필터) — 편집기를 떼어낸다.
    CancelEdit;
    Exit;
  end;

  var LRect := EditorRect(LIndex);

  // 행이 뷰포트를 완전히 벗어나거나 걸치면 편집기가 헤더 위/컨트롤 밖에 떠 보인다 — 취소한다.
  var LViewport := ScrollViewportRect;
  if LRect.IsEmpty or (not LViewport.Contains(LRect)) then
  begin
    CancelEdit;
    Invalidate;
    Exit;
  end;

  if Assigned(FEdit) and FEdit.Visible then
  begin
    FEdit.BoundsRect := LRect;
  end;

  if Assigned(FCombo) and FCombo.Visible then
  begin
    FCombo.BoundsRect := LRect;
  end;
end;

procedure TCustomObjectInspector.UpdateItemHint(AItem: TInspectorItem; AX: Integer);
begin
  if not FShowItemHint then
  begin
    Exit;
  end;

  var LHint := '';
  var LIndex := ItemIndex(AItem);
  if LIndex >= 0 then
  begin
    InitD2D;
    if Assigned(D2D) then
    begin
      D2D.SetFont(Font.Name, Font.Size);

      if AX <= FSplitterPos then
      begin
        // 이름 셀 — PaintRow 5번 블록과 같은 사각형.
        var LText := ItemCaption(AItem);
        if D2D.TextWidth(LText) > NameRect(LIndex).Width then
        begin
          LHint := LText;
        end;
      end
      else
      if AItem.Kind <> iikCategory then
      begin
        // 값 셀 — 실제 텍스트가 시작하는 지점(체크박스/색상칩 우측)부터 잰다.
        var LEditor := EditorFor(AItem);
        if Assigned(LEditor) then
        begin
          // 볼드로 그려지는 행이면(PaintRow 6번 블록과 동일 기준) 같은 폰트로 측정해야
          // 화면상 볼드 값의 잘림 여부와 힌트 표시 여부가 일치한다.
          var LBold := IsItemValueBold(AItem);
          if LBold then
          begin
            D2D.SetFont(Font.Name, Font.Size, True);
          end;

          var LText := LEditor.GetValueText;
          var LWidth := EditorRect(LIndex).Width;
          var LDlgBtn := DialogButtonRect(LIndex);
          if not LDlgBtn.IsEmpty then
          begin
            LWidth := LWidth - LDlgBtn.Width;
          end;

          if D2D.TextWidth(LText) > LWidth then
          begin
            LHint := LText;
          end;

          // 볼드로 바꿨으면 반드시 원래 폰트로 복원한다(PaintRow 와 동일한 이유).
          if LBold then
          begin
            D2D.SetFont(Font.Name, Font.Size, False);
          end;
        end;
      end;
    end;
  end;

  if Hint <> LHint then
  begin
    Hint := LHint;
  end;

  if (LHint <> '') and (not ShowHint) then
  begin
    ShowHint := True;
  end;
end;

procedure TCustomObjectInspector.UpdateProperties;
begin
  RebuildFromSource;
end;

function TCustomObjectInspector.ValueRect(AIndex: Integer): TRect;
begin
  var LRow := RowRect(AIndex);
  Result := Rect(FSplitterPos + 1, LRow.Top, ClientWidth, LRow.Bottom);
end;

procedure TCustomObjectInspector.WMEraseBkgnd(var AMessage: TWMEraseBkgnd);
begin
  AMessage.Result := 1;   // D2D 가 전체를 칠한다(깜빡임 방지)
end;

procedure TCustomObjectInspector.WMGetDlgCode(var AMessage: TWMGetDlgCode);
begin
  inherited;

  AMessage.Result := AMessage.Result or DLGC_WANTARROWS;
end;

procedure TCustomObjectInspector.WMTimer(var AMessage: TWMTimer);
begin
  inherited;

  // 편집 실패 힌트 버블을 일정 시간 뒤 자동으로 숨긴다.
  if AMessage.TimerID = EDIT_ERROR_HINT_TIMER_ID then
  begin
    Winapi.Windows.KillTimer(Handle, EDIT_ERROR_HINT_TIMER_ID);
    if Assigned(FEditErrorHint) then
    begin
      FEditErrorHint.ReleaseHandle;
    end;
  end;
end;
{$ENDREGION}

{$REGION 'TCustomObjectInspector (IAccessibleControl)'}
function TCustomObjectInspector.UIARole: TUIARole;
begin
  Result := urTree;
end;

/// <summary>
///   접근성 이름. ShowItemHint = True 일 때는 Hint 가 잘린 텍스트 툴팁으로
///   계속 덮어쓰이므로 그 임시 텍스트를 노출하지 않도록 Name 을 쓴다. False(기본값)면
///   다른 SC 컨트롤과 동일하게 Hint 를 우선하고, 비어 있으면 Name 으로 대체한다.
/// </summary>
function TCustomObjectInspector.UIAName: string;
begin
  if FShowItemHint then
  begin
    Result := Name;
    Exit;
  end;

  Result := Hint;
  if Result = '' then
  begin
    Result := Name;
  end;
end;

function TCustomObjectInspector.UIAValue: string;
begin
  Result := '';   // 인스펙터 자체는 단일 값을 갖지 않는다.
end;

function TCustomObjectInspector.UIASelectionKey: NativeInt;
begin
  { 선택은 항목 <b>객체</b>다 — 포인터를 키로 쓴다(nil 이면 0). }
  Result := NativeInt(FSelected);
end;

function TCustomObjectInspector.UIAPatterns: TUIAPatterns;
begin
  Result := [upSelection];
end;

function TCustomObjectInspector.UIAEnabled: Boolean;
begin
  Result := Enabled;
end;

procedure TCustomObjectInspector.UIAInvoke;
begin
  // 루트는 Invoke 대상이 아니다(no-op).
end;

function TCustomObjectInspector.UIAToggleState: TUIAToggle;
begin
  Result := utOff;
end;

procedure TCustomObjectInspector.UIAToggle;
begin
  // no-op.
end;

function TCustomObjectInspector.UIAReadOnly: Boolean;
begin
  Result := FReadOnly;
end;

procedure TCustomObjectInspector.UIASetValue(const AValue: string);
begin
  // no-op.
end;

function TCustomObjectInspector.UIAElements: TUIAElements;
var
  LList: TList<TUIAElement>;
  LLastAtLevel: TDictionary<Integer, Integer>;
begin
  // 프로바이더가 메인 스레드에서 호출한다. 가시 행의 값복사 스냅샷을 반환한다.
  Result := nil;
  if FVisible.Count = 0 then
  begin
    Exit;
  end;

  LList := TList<TUIAElement>.Create;
  LLastAtLevel := TDictionary<Integer, Integer>.Create;
  try
    for var I := 0 to FVisible.Count - 1 do
    begin
      var LItem := FVisible[I];

      var LElement := Default(TUIAElement);
      LElement.Id := I;
      LElement.Role := urTreeItem;
      LElement.Name := ItemCaption(LItem);
      if Assigned(FSource) and (LItem.Kind <> iikCategory) then
      begin
        LElement.Value := FSource.GetValueText(LItem);
      end;

      LElement.Level := LItem.Level;
      LElement.Expandable := LItem.Expandable;
      LElement.Expanded := LItem.Expanded;
      LElement.Selected := LItem = FSelected;
      LElement.Enabled := Enabled;   // 주의: 제로필 False 방지 — 명시 설정 필수
      LElement.Patterns := [upSelectionItem, upExpandCollapse];

      // 부모 Id — 가시 목록은 DFS preorder 라 직전 상위 레벨 항목이 부모다.
      if LItem.Level <= 0 then
      begin
        LElement.ParentId := -1;   // 주의: 기본 0 은 "0번 항목이 부모" 로 오해석된다
      end
      else
      begin
        var LParentIdx := -1;
        if not LLastAtLevel.TryGetValue(LItem.Level - 1, LParentIdx) then
        begin
          LParentIdx := -1;
        end;

        LElement.ParentId := LParentIdx;
      end;

      LLastAtLevel.AddOrSetValue(LItem.Level, I);

      var LRow := RowRect(I);
      var LTopLeft := ClientToScreen(Point(LRow.Left, LRow.Top));
      var LBotRight := ClientToScreen(Point(LRow.Right, LRow.Bottom));
      LElement.Bounds := TRect.Create(LTopLeft.X, LTopLeft.Y, LBotRight.X, LBotRight.Y);

      LList.Add(LElement);
    end;

    Result := LList.ToArray;
  finally
    LLastAtLevel.Free;
    LList.Free;
  end;
end;

procedure TCustomObjectInspector.UIAElementInvoke(const AId: Integer);
begin
  UIAElementSelect(AId);
end;

procedure TCustomObjectInspector.UIAElementSelect(const AId: Integer);
begin
  if (AId < 0) or (AId >= FVisible.Count) then
  begin
    Exit;
  end;

  SelectItem(FVisible[AId]);
  EnsureVisible(AId);
end;

procedure TCustomObjectInspector.UIAElementExpand(const AId: Integer; AExpand: Boolean);
begin
  if (AId < 0) or (AId >= FVisible.Count) then
  begin
    Exit;
  end;

  var LItem := FVisible[AId];
  if AExpand then
  begin
    ExpandItem(LItem);
  end
  else
  begin
    CollapseItem(LItem);
  end;
end;

function TCustomObjectInspector.UIASelected: Boolean;
begin
  Result := False;
end;

procedure TCustomObjectInspector.UIASelectSelf;
begin
  // no-op.
end;

procedure TCustomObjectInspector.UIAElementToggle(const AId: Integer);
begin
  if (AId < 0) or (AId >= FVisible.Count) then
  begin
    Exit;
  end;

  var LItem := FVisible[AId];
  if IsItemReadOnly(LItem) then
  begin
    Exit;
  end;

  var LEditor := EditorFor(LItem);
  if not Assigned(LEditor) then
  begin
    Exit;
  end;

  // 체크박스/색상칩 행만 토글 대상이다(ExtraClick).
  if ([ieaCheckBox, ieaColorChip] * LEditor.GetAttributes) = [] then
  begin
    Exit;
  end;

  if LEditor.ExtraClick then
  begin
    AfterValueChanged(LItem);   // 주의: 이후 LItem 은 해제됐을 수 있다
  end;
end;

function TCustomObjectInspector.UIARange: TUIARange;
begin
  Result := Default(TUIARange);
end;

procedure TCustomObjectInspector.UIARangeSetValue(const AValue: Double);
begin
  // no-op.
end;

function TCustomObjectInspector.UIAExpanded: Boolean;
begin
  Result := False;
end;

procedure TCustomObjectInspector.UIAExpandSelf(const AExpand: Boolean);
begin
  // no-op.
end;
{$ENDREGION}

var
  InspectorResStrings: array[0..3] of TResStringItem;

initialization
  InspectorResStrings[0].Res := @SInspectorTabProperties; InspectorResStrings[0].Name := 'SInspectorTabProperties';
  InspectorResStrings[1].Res := @SInspectorTabEvents; InspectorResStrings[1].Name := 'SInspectorTabEvents';
  InspectorResStrings[2].Res := @SInspectorHeaderPropText; InspectorResStrings[2].Name := 'SInspectorHeaderPropText';
  InspectorResStrings[3].Res := @SInspectorHeaderValueText; InspectorResStrings[3].Name := 'SInspectorHeaderValueText';
  RegisterLangStrings('Vcl.Inspector', InspectorResStrings);

finalization
  UnregisterLangStrings(InspectorResStrings);

end.
