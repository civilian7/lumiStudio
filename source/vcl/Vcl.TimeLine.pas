/// <summary>
///   D2D-based timeline control TTimeLine. Provides a vertical event timeline (3 styles) and virtual rendering of
///   large data (hundreds of thousands to a million items). The scroll infrastructure (overlay scroll bar + PPI
///   awareness) comes from the TScrollControl base; uniform row virtualization and index↔Y mapping follow the
///   Vcl.ListBox pattern.
///   <para>Phase 1 scope: only vertical (toVertical) + event (tmEvent) mode is fully rendered.
///   The Orientation/Mode properties are exposed in the API, but non-vertical or non-event combinations fall back
///   to vertical event rendering (horizontal, time axis and Gantt are reserved for Phases 2 to 4).</para>
/// </summary>
unit Vcl.TimeLine;

interface

{$REGION 'uses'}
uses
  System.UITypes,
  System.SysUtils,
  System.Classes,
  System.Types,
  System.Generics.Collections,
  Winapi.Windows,
  Winapi.Messages,
  Vcl.WinControls,
  Vcl.Controls,
  Vcl.Canvas,
  Vcl.Direct2D,
  Vcl.ScrollControl,
  Vcl.UIAProvider,
  System.Json,
  Vcl.Color;
{$ENDREGION}

type
  /// <summary>Timeline item kind. Point in time or range.</summary>
  TTimelineItemKind = (
    tikPoint,
    tikRange
  );

  /// <summary>
  ///   Marker shape on the axis.
  /// </summary>
  TTimeLineMarkerShape = (
    tmsCircle,   /// Circle (default, the original rendering)
    tmsSquare,   /// Square
    tmsDiamond,  /// Diamond
    tmsRing      /// Outline-only circle (the center shows through)
  );

  /// <summary>
  ///   Marker shape per item. Overrides the control-wide default (<c>MarkerShape</c>) individually.
  /// </summary>
  /// <remarks>
  ///   The first value is "follow the default" so that zero-initializing a record gives <c>tisDefault</c> —
  ///   then existing code that does not touch <c>Shape</c> works as before.
  /// </remarks>
  TTimeLineItemShape = (
    tisDefault,   /// Follow the control's MarkerShape (default)
    tisCircle,
    tisSquare,
    tisDiamond,
    tisRing
  );

  /// <summary>Timeline layout direction. Phase 1 fully renders only vertical (horizontal is Phase 2).</summary>
  TTimelineOrientation = (
    toVertical,
    toHorizontal
  );

  /// <summary>Timeline mode. Phase 1 fully renders only event (time axis = Phase 3, Gantt = Phase 4).</summary>
  TTimelineMode = (
    tmEvent,
    tmTimeAxis,
    tmGantt
  );

  /// <summary>Vertical event rendering style.</summary>
  TTimelineEventStyle = (
    tesOneSide,     // One side: the axis is in the left gutter and the content on the right
    tesAlternate,   // Alternating: the axis is in the center, even and odd indexes are placed left and right in turn
    tesCompact      // Compact: time column | marker dot | title (one line)
  );

  /// <summary><see cref="TTimelineItemKind"/> → string conversion helper.</summary>
  TTimelineItemKindHelper = record helper for TTimelineItemKind
    /// <summary>Converts to a human readable display string.</summary>
    /// <returns>Short name for this value.</returns>
    function ToString: string;
  end;

  /// <summary><see cref="TTimelineOrientation"/> → string conversion helper.</summary>
  TTimelineOrientationHelper = record helper for TTimelineOrientation
    /// <summary>Converts to a human readable display string.</summary>
    /// <returns>Short name for this value.</returns>
    function ToString: string;
  end;

  /// <summary><see cref="TTimelineMode"/> → string conversion helper.</summary>
  TTimelineModeHelper = record helper for TTimelineMode
    /// <summary>Converts to a human readable display string.</summary>
    /// <returns>Short name for this value.</returns>
    function ToString: string;
  end;

  /// <summary><see cref="TTimelineEventStyle"/> → string conversion helper.</summary>
  TTimelineEventStyleHelper = record helper for TTimelineEventStyle
    /// <summary>Converts to a human readable display string.</summary>
    /// <returns>Short name for this value.</returns>
    function ToString: string;
  end;

  /// <summary>
  ///   Timeline item (value type). In collection mode it is stored by value, and in virtual mode OnGetItem fills it
  ///   when requested. UserData is not owned; the caller manages its lifetime.
  /// </summary>
  TTimelineItem = record
    /// <summary>Point in time (or the start time of tikRange).</summary>
    Time: TDateTime;
    /// <summary>End of the range (tikRange only). Phase 1 refers to it only for display.</summary>
    EndTime: TDateTime;
    /// <summary>Item kind (point/range).</summary>
    Kind: TTimelineItemKind;
    /// <summary>Title (rendered bold).</summary>
    Title: string;
    /// <summary>Description (rendered in the secondary color).</summary>
    Description: string;
    /// <summary>Optional icon name (Vcl.Svg registry key). If an empty string, only a color dot is drawn.</summary>
    IconName: string;
    /// <summary>Marker/bar color. With Value=0 (default) it is taken as the theme accent.</summary>
    Color: TColorArgb;
    /// <summary>
    ///   Marker shape of this item. With <c>tisDefault</c> (default) the control's <c>MarkerShape</c> is used.
    /// </summary>
    Shape: TTimeLineItemShape;
    /// <summary>
    ///   Opacity of the marker and bar (0 to 1). <c>0</c> (default) counts as opaque (1.0).
    /// </summary>
    /// <remarks>Used to lower only the weight while keeping the same color, such as dimming past
    ///   events.</remarks>
    Alpha: Single;
    /// <summary>
    ///   Row height of this item (96 DPI logical value). With <c>0</c> (default) the control's <c>RowHeight</c>.
    /// </summary>
    /// <remarks>
    ///   Warning: ignored in virtual mode (<c>VirtualCount</c>) — asking the height of every row would make the
    ///   index↔Y mapping no longer O(1) and break scrolling through hundreds of thousands of rows. Used only in
    ///   collection mode.
    /// </remarks>
    Height: Integer;
    /// <summary>Gantt lane index (Phase 4 only). Unused in Phase 1.</summary>
    LaneIndex: Integer;
    /// <summary>User tag.</summary>
    Tag: Integer;
    /// <summary>User JSON data (not owned — managed by the caller, Phase 1 only references it).</summary>
    UserData: TJsonObject;
  end;

  /// <summary>Virtual item supply event. Fills the item at the given index.</summary>
  /// <param name="ASender">Timeline that raised the event.</param>
  /// <param name="AIndex">Requested index (0-based, display order).</param>
  /// <param name="AItem">Item to fill (initialized with Default before the call).</param>
  TTimelineGetItemEvent = procedure(ASender: TObject; AIndex: Integer; var AItem: TTimelineItem) of object;

  /// <summary>
  ///   Event that draws one item row itself (owner draw).
  /// </summary>
  /// <remarks>
  ///   Setting <c>AHandled</c> to True skips the whole default rendering (marker, axis line, text).
  ///   To keep just the axis line and change only the content, leave it False and draw what you need on top —
  ///   this event is called before the default rendering.
  /// </remarks>
  /// <param name="ASender">Timeline.</param>
  /// <param name="AD2D">Canvas to draw on (in BeginDraw state).</param>
  /// <param name="AIndex">Item index.</param>
  /// <param name="AItem">Item value.</param>
  /// <param name="ARect">Viewport rectangle of this row.</param>
  /// <param name="ASelected">True for the selected row.</param>
  /// <param name="AHover">True for the row under the mouse.</param>
  /// <param name="AHandled">Set to True to skip the default rendering.</param>
  TTimelineDrawItemEvent = procedure(ASender: TObject; AD2D: TD2DCanvas; AIndex: Integer;
    const AItem: TTimelineItem; const ARect: TRect; ASelected, AHover: Boolean;
    var AHandled: Boolean) of object;

  /// <summary>Item interaction (click/hover) event.</summary>
  /// <param name="ASender">Timeline that raised the event.</param>
  /// <param name="AIndex">Target item index. -1 if there is no target.</param>
  TTimelineItemEvent = procedure(ASender: TObject; AIndex: Integer) of object;

  /// <summary>
  ///   One timeline entry built at design time — the fields of <see cref="TTimelineItem"/> moved to published.
  /// </summary>
  /// <remarks>
  ///   Warning: there is no <c>UserData</c> — an object reference cannot be stored in a <c>.dfm</c>. Fill it in
  ///   code through <see cref="TTimeLine.Items"/>.
  /// </remarks>
  TTimeLineEntry = class(TCollectionItem)
  private
    FAlpha: Single;
    FColor: TColor;
    FDescription: string;
    FEndTime: TDateTime;
    FHeight: Integer;
    FIconName: string;
    FKind: TTimelineItemKind;
    FLaneIndex: Integer;
    FShape: TTimeLineItemShape;
    FTag: Integer;
    FTime: TDateTime;
    FTitle: string;
    procedure SetTime(AValue: TDateTime);
    procedure SetEndTime(AValue: TDateTime);
    procedure SetKind(AValue: TTimelineItemKind);
    procedure SetTitle(const AValue: string);
    procedure SetDescription(const AValue: string);
    procedure SetIconName(const AValue: string);
    procedure SetColor(AValue: TColor);
    procedure SetShape(AValue: TTimeLineItemShape);
    function  IsAlphaStored: Boolean;
    procedure SetAlpha(AValue: Single);
    procedure SetHeight(AValue: Integer);
    procedure SetLaneIndex(AValue: Integer);
    procedure SetTag(AValue: Integer);
  protected
    function  GetDisplayName: string; override;
  public
    constructor Create(ACollection: TCollection); override;
    /// <summary>Copies all values from an item of the same type.</summary>
    /// <param name="ASource">Source.</param>
    procedure Assign(ASource: TPersistent); override;
    /// <summary>Converts this entry into the value record the timeline draws.</summary>
    /// <returns>The filled record. <c>UserData</c> is nil.</returns>
    function  ToItem: TTimelineItem;
  published
    /// <summary>Point in time (or the start time of a range).</summary>
    property Time: TDateTime read FTime write SetTime;
    /// <summary>End of the range (<c>tikRange</c> only).</summary>
    property EndTime: TDateTime read FEndTime write SetEndTime;
    /// <summary>Point/range.</summary>
    property Kind: TTimelineItemKind read FKind write SetKind default tikPoint;
    /// <summary>Title (bold).</summary>
    property Title: string read FTitle write SetTitle;
    /// <summary>Description (secondary color).</summary>
    property Description: string read FDescription write SetDescription;
    /// <summary>Icon name (SVG registry key). If empty, only a color dot is drawn.</summary>
    property IconName: string read FIconName write SetIconName;
    /// <summary>Marker/bar color. With <c>clNone</c> (default), the theme accent color.</summary>
    property Color: TColor read FColor write SetColor default clNone;
    /// <summary>Marker shape. With <c>tisDefault</c>, the control's <c>MarkerShape</c>.</summary>
    property Shape: TTimeLineItemShape read FShape write SetShape default tisDefault;
    /// <summary>Opacity of the marker and bar (0 to 1). 0 (default) means opaque.</summary>
    property Alpha: Single read FAlpha write SetAlpha stored IsAlphaStored;
    /// <summary>Row height of this entry (96 DPI logical value). With 0 (default) the control's
/// <c>RowHeight</c>.</summary>
    property Height: Integer read FHeight write SetHeight default 0;
    /// <summary>Gantt lane index.</summary>
    property LaneIndex: Integer read FLaneIndex write SetLaneIndex default 0;
    /// <summary>User tag.</summary>
    property Tag: Integer read FTag write SetTag default 0;
  end;

  /// <summary>List of the design entries of the timeline. When it changes, the timeline rebuilds its items from
/// it.</summary>
  TTimeLineEntries = class(TOwnedCollection)
  private
    function  GetItem(AIndex: Integer): TTimeLineEntry;
  protected
    procedure Update(AItem: TCollectionItem); override;
  public
    /// <summary>Appends an empty entry.</summary>
    /// <returns>The added entry.</returns>
    function  Add: TTimeLineEntry;
    /// <summary>Entry at the index.</summary>
    property Items[AIndex: Integer]: TTimeLineEntry read GetItem; default;
  end;

  /// <summary>
  ///   Vertical event timeline control. Scrolls 100,000+ items smoothly with uniform row virtualization.
  ///   Data is supplied by the runtime collection (AddPoint/AddRange) or by virtual mode
  ///   (VirtualCount + OnGetItem).
  /// </summary>
  [ComponentPlatforms(pfidWindows)]
  TTimeLine = class(TScrollControl, IAccessibleControl)
  private
    { Logical constants at 96 DPI — scaled to the current PPI in Create/Paint }
    const CRowHeightLogical = 64;
    const CMarkerRadiusLogical = 6;
    const CAxisXLogical = 40;      // Center x of the axis in oneSide/compact (from the left)
    const CTextPadLogical = 12;
    const CTimeColLogical = 104;   // Width of the time column in compact
    const CGapLogical = 10;        // Gap between the marker and the content
  private
    FEntries: TTimeLineEntries;
    FEventStyle: TTimelineEventStyle;
    FHoverIndex: Integer;
    FItems: TList<TTimelineItem>;
    FAxisColor: TColor;           // Color of the axis connector line (clNone=theme border)
    FAxisWidth: Single;           // Thickness of the axis connector line (px)
    FMarkerRadius: Integer;       // Physical px — recalculated in ChangeScale
    FMarkerShape: TTimeLineMarkerShape;
    FMode: TTimelineMode;
    FOrientation: TTimelineOrientation;
    FRowHeight: Integer;          // Physical px — recalculated in ChangeScale
    FSelectedIndex: Integer;
    FTimeFormat: string;
    FVirtualCount: Integer;

    FRowTops: TArray<Integer>;    // Cumulative start y when per-item heights are used (length=Count+1)
    FVarRowHeights: Boolean;      // Whether any item has a Height set

    FOnDrawItem: TTimelineDrawItemEvent;
    FOnGetItem: TTimelineGetItemEvent;
    FOnItemClick: TTimelineItemEvent;
    FOnItemHover: TTimelineItemEvent;

    procedure CMMouseLeave(var AMsg: TMessage); message CM_MOUSELEAVE;
    function  GetCount: Integer;
    function  GetItem(AIndex: Integer): TTimelineItem;
    /// <summary>Draws one marker on the axis with the given shape and opacity.</summary>
    procedure PaintMarker(ACX, ACY: Integer; AColor: TColor;
      AShape: TTimeLineItemShape = tisDefault; AAlpha: Single = 1.0);
    procedure SetAxisColor(AValue: TColor);
    procedure SetAxisWidth(AValue: Single);
    procedure SetMarkerShape(AValue: TTimeLineMarkerShape);
    function  MarkerColorOf(const AItem: TTimelineItem): TColor;
    procedure SetEntries(AValue: TTimeLineEntries);
    function  IsEntriesStored: Boolean;
    function  IsAxisWidthStored: Boolean;
    function  IsRowHeightStored: Boolean;
    function  IsTimeFormatStored: Boolean;
    procedure SetEventStyle(AValue: TTimelineEventStyle);
    procedure SetItem(AIndex: Integer; const AValue: TTimelineItem);
    procedure SetMode(AValue: TTimelineMode);
    procedure SetOrientation(AValue: TTimelineOrientation);
    procedure SetRowHeight(AValue: Integer);
    procedure SetSelectedIndex(AValue: Integer);
    procedure SetTimeFormat(const AValue: string);
    procedure SetVirtualCount(AValue: Integer);
    procedure UpdateContentSize;
    /// <summary>Checks whether per-item heights are used and rebuilds the cumulative y table.</summary>
    procedure RebuildRowTops;
    /// <summary>Row height at the index (physical px).</summary>
    function  RowHeightOf(AIndex: Integer): Integer;
    /// <summary>Start y of the index in content coordinates (physical px).</summary>
    function  RowTop(AIndex: Integer): Integer;
    /// <summary>Total content height (physical px).</summary>
    function  TotalHeight: Integer;
    /// <summary>Index at content coordinate y. −1 if out of range.</summary>
    function  RowIndexAt(AContentY: Integer): Integer;
    /// <summary>x coordinate of the axis line/marker (physical px). Computes the position per style.</summary>
    function  AxisX: Integer;
    /// <summary>Renders one row (index AIndex) in viewport coordinates.</summary>
    procedure PaintRow(AIndex: Integer; ATop: Integer);
    procedure WMGetDlgCode(var AMsg: TWMGetDlgCode); message WM_GETDLGCODE;
  protected
    // IAccessibleControl — UIA list (exposes visible items as ListItem fragments).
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
    procedure UIAElementInvoke(const AId: Integer); virtual;
    procedure UIAElementSelect(const AId: Integer); virtual;
    procedure UIAElementExpand(const AId: Integer; AExpand: Boolean);
    function  UIASelected: Boolean;
    procedure UIASelectSelf;
    procedure UIAElementToggle(const AId: Integer);
    function  UIARange: TUIARange;
    procedure UIARangeSetValue(const AValue: Double);
    function  UIAExpanded: Boolean;
    procedure UIAExpandSelf(const AExpand: Boolean);

    procedure ChangeScale(M, D: Integer; isDpiChange: Boolean); override;
    procedure DoPaintD2D(ACanvas: TD2DCanvas); override;
    procedure Loaded; override;
    procedure MouseDown(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer); override;
    /// <summary>Moves between items with the arrows and picks with Enter/Space.</summary>
    /// <remarks>
    ///   Warning: <c>TabStop</c> is on, so what to do after tabbing in is received here.
    ///   <para>Picking and raising <see cref="OnItemClick"/> are kept apart — the arrows only move, and Enter/Space
    ///   execute. If an event fired on every move, browsing and choosing could not be told apart.</para>
    /// </remarks>
    /// <param name="AKey">Virtual key code pressed. Cleared to 0 if handled.</param>
    /// <param name="AShift">Modifier key state.</param>
    procedure KeyDown(var AKey: Word; AShift: TShiftState); override;
    procedure MouseMove(AShift: TShiftState; AX, AY: Integer); override;
    procedure Resize; override;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;

    /// <summary>Removes all (collection) items and resets the state. No effect on virtual mode.</summary>
    procedure Clear;
    /// <summary>Adds a fully filled item to the collection.</summary>
    /// <param name="AItem">Item to add (the value is copied).</param>
    /// <returns>Index of the added item.</returns>
    function Add(const AItem: TTimelineItem): Integer;
    /// <summary>Adds a point item.</summary>
    /// <param name="ATime">Time.</param>
    /// <param name="ATitle">Title.</param>
    /// <param name="ADescription">Description (optional).</param>
    /// <returns>Index of the added item.</returns>
    function AddPoint(const ATime: TDateTime; const ATitle: string; const ADescription: string = ''): Integer; overload;
    /// <summary>Adds a point item with a color and icon.</summary>
    /// <param name="ATime">Time.</param>
    /// <param name="ATitle">Title.</param>
    /// <param name="ADescription">Description.</param>
    /// <param name="AColor">Marker color. With Value=0, the theme accent.</param>
    /// <param name="AIconName">Icon name (optional).</param>
    /// <returns>Index of the added item.</returns>
    function AddPoint(const ATime: TDateTime; const ATitle, ADescription: string; const AColor: TColorArgb; const AIconName: string = ''): Integer; overload;
    /// <summary>Adds a range item.</summary>
    /// <param name="AStartTime">Start time.</param>
    /// <param name="AEndTime">End time.</param>
    /// <param name="ATitle">Title.</param>
    /// <param name="ADescription">Description (optional).</param>
    /// <returns>Index of the added item.</returns>
    function AddRange(const AStartTime, AEndTime: TDateTime; const ATitle: string; const ADescription: string = ''): Integer;
    /// <summary>Scrolls so that the item at the index is visible. Does nothing if out of range.</summary>
    /// <param name="AIndex">Index of the item to show.</param>
    procedure EnsureVisible(AIndex: Integer);
    /// <summary>Returns the item index at the client coordinates. -1 outside the area.</summary>
    /// <param name="AX">Client X.</param>
    /// <param name="AY">Client Y.</param>
    /// <returns>Item index or -1.</returns>
    function ItemAtPos(AX, AY: Integer): Integer;
    /// <summary>Rebuilds the items from <see cref="Entries"/>. Items added in code disappear.</summary>
    procedure RebuildFromEntries;

    /// <summary>Number of items shown (VirtualCount in virtual mode, otherwise the collection count).</summary>
    property Count: Integer read GetCount;
    /// <summary>Item (value) at the index. Writing is valid only in collection mode (ignored in virtual mode).</summary>
    property Items[AIndex: Integer]: TTimelineItem read GetItem write SetItem;
  published
    /// <summary>
    ///   Entries built at design time — editing them rebuilds the items from them. To build in code, leave this
    ///   empty and use <see cref="AddPoint"/> and <see cref="Add"/>.
    /// </summary>
    /// <remarks>
    ///   Warning: items added in code (<see cref="Items"/>) do not appear here — this is the definition and the
    ///   items on screen are its copy. The moment the definition is edited, items added in code disappear.
    /// </remarks>
    property Entries: TTimeLineEntries read FEntries write SetEntries stored IsEntriesStored;
    /// <summary>Layout direction. Phase 1 fully renders only vertical (horizontal falls back to vertical).</summary>
    property Orientation: TTimelineOrientation read FOrientation write SetOrientation default toVertical;
    /// <summary>Timeline mode. Phase 1 fully renders only event (others fall back to event).</summary>
    property Mode: TTimelineMode read FMode write SetMode default tmEvent;
    /// <summary>Vertical event rendering style (one side/alternating/compact).</summary>
    property EventStyle: TTimelineEventStyle read FEventStyle write SetEventStyle default tesOneSide;
    /// <summary>Color of the axis connector line. With <c>clNone</c> (default), <c>Theme('border')</c>.</summary>
    property AxisColor: TColor read FAxisColor write SetAxisColor default clNone;
    /// <summary>Thickness of the axis connector line (px, default 1.0). Minimum 0.5.</summary>
    property AxisWidth: Single read FAxisWidth write SetAxisWidth stored IsAxisWidthStored;
    /// <summary>
    ///   Marker shape on the axis (default circle).
    /// </summary>
    property MarkerShape: TTimeLineMarkerShape read FMarkerShape write SetMarkerShape default tmsCircle;
    /// <summary>Height of one row (logical px at 96 DPI). Scaled by DPI.</summary>
    property RowHeight: Integer read FRowHeight write SetRowHeight stored IsRowHeightStored;
    /// <summary>Selected item index. -1 when nothing is selected.</summary>
    property SelectedIndex: Integer read FSelectedIndex write SetSelectedIndex default -1;
    /// <summary>Time label format (FormatDateTime convention). Default 'yyyy-mm-dd'.</summary>
    property TimeFormat: string read FTimeFormat write SetTimeFormat stored IsTimeFormatStored;
    /// <summary>Number of virtual items. 0 (default) means collection mode, &gt;0 virtual mode (OnGetItem
/// required).</summary>
    property VirtualCount: Integer read FVirtualCount write SetVirtualCount default 0;
    /// <summary>The constructor turns hints on — with that value it is not written to the <c>.dfm</c>.</summary>
    property ParentShowHint default False;
    /// <summary>Whether to show item hints. Default True.</summary>
    property ShowHint default True;
    /// <summary>Arrows move between items, so it is a tab stop by default.</summary>
    property TabStop default True;

    /// <summary>
    ///   Draws the row yourself (owner draw). Setting <c>AHandled</c> to True skips the default rendering.
    /// </summary>
    property OnDrawItem: TTimelineDrawItemEvent read FOnDrawItem write FOnDrawItem;
    /// <summary>
    ///   Callback that asks for the item to draw. Used when items are not stored in advance but handed over when
    ///   needed.
    /// </summary>
    property OnGetItem: TTimelineGetItemEvent read FOnGetItem write FOnGetItem;
    /// <summary>Occurs when an item is clicked.</summary>
    property OnItemClick: TTimelineItemEvent read FOnItemClick write FOnItemClick;
    /// <summary>Occurs when the hovered item changes.</summary>
    property OnItemHover: TTimelineItemEvent read FOnItemHover write FOnItemHover;
  end;

implementation

{$REGION 'uses'}
uses
  System.Math,
  Vcl.Themes,
  Vcl.Style,
  Vcl.ImgList,
  Vcl.Svg;
{$ENDREGION}

{$REGION 'TTimeLineEntry'}

constructor TTimeLineEntry.Create(ACollection: TCollection);
begin
  inherited;

  FColor := clNone;
end;

procedure TTimeLineEntry.Assign(ASource: TPersistent);
begin
  if ASource is TTimeLineEntry then
  begin
    var LSrc := TTimeLineEntry(ASource);
    FTime := LSrc.FTime;
    FEndTime := LSrc.FEndTime;
    FKind := LSrc.FKind;
    FTitle := LSrc.FTitle;
    FDescription := LSrc.FDescription;
    FIconName := LSrc.FIconName;
    FColor := LSrc.FColor;
    FShape := LSrc.FShape;
    FAlpha := LSrc.FAlpha;
    FHeight := LSrc.FHeight;
    FLaneIndex := LSrc.FLaneIndex;
    FTag := LSrc.FTag;
    Changed(False);
  end
  else
  begin
    inherited;
  end;
end;

function TTimeLineEntry.GetDisplayName: string;
begin
  Result := FTitle;
  if Result = '' then
  begin
    Result := inherited GetDisplayName;
  end;
end;

function TTimeLineEntry.IsAlphaStored: Boolean;
begin
  Result := FAlpha <> 0;
end;

function TTimeLineEntry.ToItem: TTimelineItem;
begin
  Result := Default(TTimelineItem);
  Result.Time := FTime;
  Result.EndTime := FEndTime;
  Result.Kind := FKind;
  Result.Title := FTitle;
  Result.Description := FDescription;
  Result.IconName := FIconName;
  if FColor <> clNone then
  begin
    Result.Color := TColorArgb.FromColor(FColor);
  end;

  Result.Shape := FShape;
  Result.Alpha := FAlpha;
  Result.Height := FHeight;
  Result.LaneIndex := FLaneIndex;
  Result.Tag := FTag;
end;

procedure TTimeLineEntry.SetTime(AValue: TDateTime);
begin
  FTime := AValue;
  Changed(False);
end;

procedure TTimeLineEntry.SetEndTime(AValue: TDateTime);
begin
  FEndTime := AValue;
  Changed(False);
end;

procedure TTimeLineEntry.SetKind(AValue: TTimelineItemKind);
begin
  FKind := AValue;
  Changed(False);
end;

procedure TTimeLineEntry.SetTitle(const AValue: string);
begin
  FTitle := AValue;
  Changed(False);
end;

procedure TTimeLineEntry.SetDescription(const AValue: string);
begin
  FDescription := AValue;
  Changed(False);
end;

procedure TTimeLineEntry.SetIconName(const AValue: string);
begin
  FIconName := AValue;
  Changed(False);
end;

procedure TTimeLineEntry.SetColor(AValue: TColor);
begin
  FColor := AValue;
  Changed(False);
end;

procedure TTimeLineEntry.SetShape(AValue: TTimeLineItemShape);
begin
  FShape := AValue;
  Changed(False);
end;

procedure TTimeLineEntry.SetAlpha(AValue: Single);
begin
  FAlpha := AValue;
  Changed(False);
end;

procedure TTimeLineEntry.SetHeight(AValue: Integer);
begin
  FHeight := AValue;
  Changed(False);
end;

procedure TTimeLineEntry.SetLaneIndex(AValue: Integer);
begin
  FLaneIndex := AValue;
  Changed(False);
end;

procedure TTimeLineEntry.SetTag(AValue: Integer);
begin
  FTag := AValue;
  Changed(False);
end;

{$ENDREGION}

{$REGION 'TTimeLineEntries'}

function TTimeLineEntries.Add: TTimeLineEntry;
begin
  Result := TTimeLineEntry(inherited Add);
end;

function TTimeLineEntries.GetItem(AIndex: Integer): TTimeLineEntry;
begin
  Result := TTimeLineEntry(inherited GetItem(AIndex));
end;

procedure TTimeLineEntries.Update(AItem: TCollectionItem);
begin
  inherited;

  { 폼을 읽는 동안에는 항목마다 다시 만들지 않는다 — Loaded 가 한 번에 만든다. }
  var LOwner := GetOwner;
  if (LOwner is TTimeLine) and not (csLoading in TTimeLine(LOwner).ComponentState)
    and not (csDestroying in TTimeLine(LOwner).ComponentState) then
  begin
    TTimeLine(LOwner).RebuildFromEntries;
  end;
end;

{$ENDREGION}

{$REGION 'enum helpers'}

function TTimelineItemKindHelper.ToString: string;
begin
  case Self of
    tikPoint:
      Result := 'Point';
    tikRange:
      Result := 'Range';
  else
    Result := '';
  end;
end;

function TTimelineOrientationHelper.ToString: string;
begin
  case Self of
    toVertical:
      Result := 'Vertical';
    toHorizontal:
      Result := 'Horizontal';
  else
    Result := '';
  end;
end;

function TTimelineModeHelper.ToString: string;
begin
  case Self of
    tmEvent:
      Result := 'Event';
    tmTimeAxis:
      Result := 'TimeAxis';
    tmGantt:
      Result := 'Gantt';
  else
    Result := '';
  end;
end;

function TTimelineEventStyleHelper.ToString: string;
begin
  case Self of
    tesOneSide:
      Result := 'OneSide';
    tesAlternate:
      Result := 'Alternate';
    tesCompact:
      Result := 'Compact';
  else
    Result := '';
  end;
end;

{$ENDREGION}

{$REGION 'TTimeLine'}

constructor TTimeLine.Create(AOwner: TComponent);
begin
  inherited;

  FItems := TList<TTimelineItem>.Create;
  FEntries := TTimeLineEntries.Create(Self, TTimeLineEntry);
  { FRowHeight / FMarkerRadius 는 물리 px 로 보관 — ChangeScale 에서 재계산 }
  FRowHeight := MulDiv(CRowHeightLogical, CurrentPPI, 96);
  FMarkerRadius := MulDiv(CMarkerRadiusLogical, CurrentPPI, 96);

  { 축·마커 기본값은 기존 렌더와 같게 둔다(회귀 0) — 축은 테마 border 1px, 마커는 원. }
  FAxisColor := clNone;
  FAxisWidth := 1.0;
  FMarkerShape := tmsCircle;
  FEventStyle := tesOneSide;
  FMode := tmEvent;
  FOrientation := toVertical;
  FHoverIndex := -1;
  FSelectedIndex := -1;
  FVirtualCount := 0;
  FTimeFormat := 'yyyy-mm-dd';
  ShowHint := True;
  TabStop := True;
  Width := 360;
  Height := 480;
end;

destructor TTimeLine.Destroy;
begin
  FreeAndNil(FEntries);
  FreeAndNil(FItems);

  inherited;
end;

function TTimeLine.GetCount: Integer;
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

function TTimeLine.GetItem(AIndex: Integer): TTimelineItem;
begin
  Result := Default(TTimelineItem);
  if (AIndex < 0) or (AIndex >= GetCount) then
  begin
    Exit;
  end;

  if FVirtualCount > 0 then
  begin
    { 가상 모드 — OnGetItem 이 채운다. 미할당이면 빈 아이템. }
    if Assigned(FOnGetItem) then
    begin
      FOnGetItem(Self, AIndex, Result);
    end;
  end
  else
  begin
    Result := FItems[AIndex];
  end;
end;

procedure TTimeLine.SetItem(AIndex: Integer; const AValue: TTimelineItem);
begin
  { 가상 모드에서는 저장소가 없으므로 무시한다. }
  if FVirtualCount > 0 then
  begin
    Exit;
  end;

  if (AIndex < 0) or (AIndex >= FItems.Count) then
  begin
    Exit;
  end;

  FItems[AIndex] := AValue;
  Invalidate;
end;

function TTimeLine.Add(const AItem: TTimelineItem): Integer;
begin
  Result := FItems.Add(AItem);
  UpdateContentSize;
end;

function TTimeLine.AddPoint(const ATime: TDateTime; const ATitle: string; const ADescription: string): Integer;
begin
  var LItem := Default(TTimelineItem);
  LItem.Kind := tikPoint;
  LItem.Time := ATime;
  LItem.Title := ATitle;
  LItem.Description := ADescription;
  Result := Add(LItem);
end;

function TTimeLine.AddPoint(const ATime: TDateTime; const ATitle, ADescription: string; const AColor: TColorArgb; const AIconName: string): Integer;
begin
  var LItem := Default(TTimelineItem);
  LItem.Kind := tikPoint;
  LItem.Time := ATime;
  LItem.Title := ATitle;
  LItem.Description := ADescription;
  LItem.Color := AColor;
  LItem.IconName := AIconName;
  Result := Add(LItem);
end;

function TTimeLine.AddRange(const AStartTime, AEndTime: TDateTime; const ATitle: string; const ADescription: string): Integer;
begin
  var LItem := Default(TTimelineItem);
  LItem.Kind := tikRange;
  LItem.Time := AStartTime;
  LItem.EndTime := AEndTime;
  LItem.Title := ATitle;
  LItem.Description := ADescription;
  Result := Add(LItem);
end;

function TTimeLine.IsEntriesStored: Boolean;
begin
  Result := FEntries.Count > 0;
end;

function TTimeLine.IsAxisWidthStored: Boolean;
begin
  Result := not SameValue(FAxisWidth, 1.0);
end;

function TTimeLine.IsRowHeightStored: Boolean;
begin
  Result := FRowHeight <> MulDiv(CRowHeightLogical, CurrentPPI, 96);
end;

function TTimeLine.IsTimeFormatStored: Boolean;
begin
  Result := FTimeFormat <> 'yyyy-mm-dd';
end;

procedure TTimeLine.SetEntries(AValue: TTimeLineEntries);
begin
  FEntries.Assign(AValue);
end;

procedure TTimeLine.Loaded;
begin
  inherited;

  if FEntries.Count > 0 then
  begin
    RebuildFromEntries;
  end;
end;

procedure TTimeLine.RebuildFromEntries;
begin
  FItems.Clear;
  for var I := 0 to FEntries.Count - 1 do
  begin
    FItems.Add(FEntries[I].ToItem);
  end;

  FHoverIndex := -1;
  if FSelectedIndex >= FItems.Count then
  begin
    FSelectedIndex := -1;
  end;

  UpdateContentSize;
  Invalidate;
end;

procedure TTimeLine.Clear;
begin
  FItems.Clear;
  FHoverIndex := -1;
  FSelectedIndex := -1;
  ScrollTop := 0;
  UpdateContentSize;
  Invalidate;
end;

procedure TTimeLine.ChangeScale(M, D: Integer; isDpiChange: Boolean);
begin
  { 물리 px 로 보관하는 행 높이/마커 반경을 새 배율에 맞게 재계산 }
  FRowHeight := MulDiv(FRowHeight, M, D);
  FMarkerRadius := MulDiv(FMarkerRadius, M, D);
  inherited;
end;

procedure TTimeLine.CMMouseLeave(var AMsg: TMessage);
begin
  inherited;

  if FHoverIndex >= 0 then
  begin
    FHoverIndex := -1;
    ChangeHotPart(NO_PART);
    Invalidate;
  end;
end;

procedure TTimeLine.EnsureVisible(AIndex: Integer);
begin
  if (AIndex < 0) or (AIndex >= GetCount) then
  begin
    Exit;
  end;

  var LTop := RowTop(AIndex);
  var LBottom := LTop + RowHeightOf(AIndex);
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

function TTimeLine.ItemAtPos(AX, AY: Integer): Integer;
begin
  Result := RowIndexAt(ScrollTop + AY);
end;

function TTimeLine.AxisX: Integer;
begin
  case FEventStyle of
    tesAlternate:
      Result := ClientWidth div 2;
    tesCompact:
      Result := MulDiv(CTimeColLogical, CurrentPPI, 96) + MulDiv(CGapLogical, CurrentPPI, 96) + FMarkerRadius;
  else
    { tesOneSide (기본) }
    Result := MulDiv(CAxisXLogical, CurrentPPI, 96);
  end;
end;

procedure TTimeLine.PaintMarker(ACX, ACY: Integer; AColor: TColor;
  AShape: TTimeLineItemShape; AAlpha: Single);
begin
  var LR := FMarkerRadius;

  { 아이템이 도형을 지정하지 않았으면 컨트롤 기본값으로 내려간다. }
  var LShape := AShape;
  if LShape = tisDefault then
  begin
    case FMarkerShape of
      tmsSquare:
        begin
          LShape := tisSquare;
        end;

      tmsDiamond:
        begin
          LShape := tisDiamond;
        end;

      tmsRing:
        begin
          LShape := tisRing;
        end;
    else
      LShape := tisCircle;
    end;
  end;

  case LShape of
    tisSquare:
      begin
        D2D.FillRect(Rect(ACX - LR, ACY - LR, ACX + LR, ACY + LR), AColor, AAlpha);
      end;

    tisDiamond:
      begin
        { 마름모 — 네 꼭짓점 폴리곤. 선 두 개로 그리면 이음매가 벌어지므로 채운다. }
        D2D.FillPolygon([
          TPoint.Create(ACX, ACY - LR),
          TPoint.Create(ACX + LR, ACY),
          TPoint.Create(ACX, ACY + LR),
          TPoint.Create(ACX - LR, ACY)], AColor, AAlpha);
      end;

    tisRing:
      begin
        { 가운데가 비치는 링 — 바깥을 채우고 안쪽을 배경색으로 덮는다.
          DrawEllipse 스트로크는 굵기가 반경에 비례하지 않아 작은 마커에서 뭉개진다.
          주의: 안쪽을 덮는 원은 <b>투명도를 적용하지 않는다</b> — 반투명으로 덮으면 바깥 원이
            비쳐 링이 아니라 옅은 원이 된다. }
        D2D.FillCircle(ACX, ACY, LR, AColor, AAlpha);
        var LRingBg: TColor;
        ResolveStyleColor(ResolvedStyle(ssNormal).Bg, Theme('bg'), LRingBg);
        D2D.FillCircle(ACX, ACY, LR - Max(1, LR div 2), LRingBg);
      end;
  else
    D2D.FillCircle(ACX, ACY, LR, AColor, AAlpha);
  end;
end;

procedure TTimeLine.SetAxisColor(AValue: TColor);
begin
  if FAxisColor <> AValue then
  begin
    FAxisColor := AValue;
    Invalidate;
  end;
end;

procedure TTimeLine.SetAxisWidth(AValue: Single);
begin
  if AValue < 0.5 then
  begin
    AValue := 0.5;
  end;

  if not SameValue(FAxisWidth, AValue) then
  begin
    FAxisWidth := AValue;
    Invalidate;
  end;
end;

procedure TTimeLine.SetMarkerShape(AValue: TTimeLineMarkerShape);
begin
  if FMarkerShape <> AValue then
  begin
    FMarkerShape := AValue;
    Invalidate;
  end;
end;

function TTimeLine.MarkerColorOf(const AItem: TTimelineItem): TColor;
begin
  { Color.Value=0 → 캐스케이드 ::chip(마커 점도 배지와 같은 개념) 우선, 미지정 시 테마 accent }
  if AItem.Color.Value = 0 then
  begin
    ResolveStyleColor(ResolvedPartStyle('chip', ssNormal).Bg, Theme('accent'), Result);
  end
  else
  begin
    Result := AItem.Color.ToColor;
  end;
end;

procedure TTimeLine.KeyDown(var AKey: Word; AShift: TShiftState);
begin
  if Count > 0 then
  begin
    var LNew := FSelectedIndex;

    case AKey of
      VK_LEFT, VK_UP:    LNew := FSelectedIndex - 1;
      VK_RIGHT, VK_DOWN: LNew := FSelectedIndex + 1;
      VK_HOME:           LNew := 0;
      VK_END:            LNew := Count - 1;

      VK_RETURN, VK_SPACE:
      begin
        if (FSelectedIndex >= 0) and (FSelectedIndex < Count) then
        begin
          var LHandler := FOnItemClick;
          if Assigned(LHandler) then
          begin
            LHandler(Self, FSelectedIndex);
          end;
        end;

        AKey := 0;
        Exit;
      end;
    end;

    if LNew <> FSelectedIndex then
    begin
      if FSelectedIndex < 0 then
      begin
        LNew := 0;
      end;

      if (LNew >= 0) and (LNew < Count) then
      begin
        SelectedIndex := LNew;
      end;

      AKey := 0;
      Exit;
    end;
  end;

  inherited KeyDown(AKey, AShift);
end;

procedure TTimeLine.MouseDown(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer);
begin
  inherited;

  { 베이스가 스크롤바 드래그/히트를 소비했으면 아이템 선택 안 함 }
  if IsScrollDragging or IsScrollBarHit(AX, AY) then
  begin
    Exit;
  end;

  if AButton <> mbLeft then
  begin
    Exit;
  end;

  if not Focused and CanFocus then
  begin
    SetFocus;
  end;

  var LIndex := ItemAtPos(AX, AY);
  if LIndex >= 0 then
  begin
    FSelectedIndex := LIndex;
    Invalidate;

    var LHandler := FOnItemClick;
    if Assigned(LHandler) then
    begin
      LHandler(Self, LIndex);
    end;
  end;
end;

procedure TTimeLine.MouseMove(AShift: TShiftState; AX, AY: Integer);
begin
  inherited;

  { 스크롤바 드래그 중에는 아이템 호버 갱신 안 함 }
  if IsScrollDragging then
  begin
    Exit;
  end;

  var LNewHover := ItemAtPos(AX, AY);
  if LNewHover <> FHoverIndex then
  begin
    FHoverIndex := LNewHover;
    ChangeHotPart(LNewHover);   { 항목 인덱스가 곧 부분 ID — "없음"인 -1 이 NO_PART 와 맞는다 }
    Invalidate;

    var LHandler := FOnItemHover;
    if Assigned(LHandler) then
    begin
      LHandler(Self, LNewHover);
    end;
  end;
end;

procedure TTimeLine.DoPaintD2D(ACanvas: TD2DCanvas);
begin
  { 콘텐츠 크기 갱신 — 베이스가 뷰포트/PPI 동기화 }
  RebuildRowTops;
  SetContentSize(ClientWidth, TotalHeight);

  { 콘텐츠 배경 — 스타일 Bg 우선, 미지정 시 Theme('bg') }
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

  { 균일행 가상화 — 가시 인덱스만 렌더(O(1) 매핑). Phase 1: 방향/모드는 수직 이벤트로 폴백. }
  if (FRowHeight > 0) and (GetCount > 0) then
  begin
    var LCount := GetCount;
    var LFirst := RowIndexAt(ScrollTop);
    if LFirst < 0 then
    begin
      LFirst := 0;
    end;

    var LLast := RowIndexAt(ScrollTop + ClientHeight);
    if LLast < 0 then
    begin
      LLast := LCount - 1;
    end;

    for var I := LFirst to LLast do
    begin
      var LTop := RowTop(I) - ScrollTop;
      PaintRow(I, LTop);
    end;
  end;

  { 테두리 — 본체 Bg 를 해석할 때 쓴 LStyle 을 재사용 }
  var LBorderCol: TColor;
  ResolveStyleColor(LStyle.BorderColor, Theme('border'), LBorderCol);
  D2D.DrawRect(ClientRect, LBorderCol, 0.6);

  { 오버레이 스크롤바 }
  PaintScrollBars(D2D);
end;

procedure TTimeLine.PaintRow(AIndex: Integer; ATop: Integer);
begin
  var LItem := GetItem(AIndex);
  var LRowH := RowHeightOf(AIndex);
  var LBottom := ATop + LRowH;
  var LCenterY := ATop + LRowH div 2;

  { owner draw — 기본 렌더 <b>앞에</b> 부른다. AHandled 를 세우면 아래를 통째로 건너뛴다. }
  if Assigned(FOnDrawItem) then
  begin
    var LHandled := False;
    FOnDrawItem(Self, D2D, AIndex, LItem, Rect(0, ATop, ClientWidth, LBottom),
      AIndex = FSelectedIndex, AIndex = FHoverIndex, LHandled);

    if LHandled then
    begin
      Exit;
    end;
  end;

  { 아이템 투명도 — 0 은 "지정 안 함" 이라 불투명으로 본다. }
  var LAlpha: Single := LItem.Alpha;
  if LAlpha <= 0 then
  begin
    LAlpha := 1.0;
  end
  else
  if LAlpha > 1 then
  begin
    LAlpha := 1.0;
  end;
  var LAxisX := AxisX;
  var LMarkerCol := MarkerColorOf(LItem);

  var LTextPad := MulDiv(CTextPadLogical, CurrentPPI, 96);
  var LGap := MulDiv(CGapLogical, CurrentPPI, 96);
  var LRight := ClientWidth - MulDiv(1, CurrentPPI, 96);

  { 제목/보조 텍스트 색 — 행마다 상태가 같으므로 1회씩만 해석해 재사용 }
  var LTitleFg: TColor;
  var LDescFg: TColor;
  ResolveStyleColor(ResolvedPartStyle('item', ssNormal).Fg, Theme('text'), LTitleFg);
  ResolveStyleColor(ResolvedPartStyle('accessory', ssNormal).Fg, Theme('text.secondary'), LDescFg);

  { 선택/호버 행 배경(옅게) }
  if AIndex = FSelectedIndex then
  begin
    var LSelBg: TColor;
    ResolveStyleColor(ResolvedPartStyle('item', ssSelected).Bg, Theme('accent'), LSelBg);

    { 주의: 포커스가 없으면 강조를 죽인다(Windows 표준) — 그대로 진하면 키보드가 지금 어디로
      가는지 알 수 없다. 지우지는 않는다(선택 자리는 여전히 읽혀야 한다). }
    var LSelAlpha: Single := 0.16;
    if not Focused then
    begin
      LSelAlpha := 0.07;
    end;

    D2D.FillRect(Rect(1, ATop, LRight, LBottom), LSelBg, LSelAlpha);

    { 키보드 커서 — 화살표가 옮기는 행을 점선으로 두른다. Focused 일 때만. }
    if Focused then
    begin
      D2D.DrawFocusRect(Rect(MulDiv(2, CurrentPPI, 96), ATop + 1, LRight - 1, LBottom - 1), LTitleFg, 0.55);
    end;
  end
  else
  begin
    { hover 배경은 진행률만큼 차오르고 빠진다. }
    var LHoverT := PartHoverAlpha(AIndex);
    if LHoverT > 0.001 then
    begin
      var LHoverBg: TColor;
      ResolveStyleColor(ResolvedPartStyle('item', ssHover).Bg, Theme('accent'), LHoverBg);
      D2D.FillRect(Rect(1, ATop, LRight, LBottom), LHoverBg, 0.08 * LHoverT);
    end;
  end;

  { 축 연결선(세로) — compact 는 얇은 안내선, 그 외는 마커 열을 관통.
    색·굵기는 프로퍼티로 제어한다(B 축). AxisColor=clNone 이면 테마 border. }
  var LAxisCol := FAxisColor;
  if LAxisCol = clNone then
  begin
    LAxisCol := Theme('border');
  end;

  D2D.DrawLine(LAxisX, ATop, LAxisX, LBottom, LAxisCol, 0.9, FAxisWidth);

  { 마커(색·모양). 아이콘이 있으면 위에 겹쳐 그린다. }
  PaintMarker(LAxisX, LCenterY, LMarkerCol, LItem.Shape, LAlpha);
  if LItem.IconName <> '' then
  begin
    var LIcon := ItemIcon(nil, -1, LItem.IconName);
    if LIcon <> nil then
    begin
      var LIconSz := FMarkerRadius * 2;
      LIcon.Draw(D2D, LAxisX - FMarkerRadius, LCenterY - FMarkerRadius, LIconSz, clWhite, 1.0);
    end;
  end;

  var LTimeText := '';
  if FTimeFormat <> '' then
  begin
    LTimeText := FormatDateTime(FTimeFormat, LItem.Time);
  end;

  { 스타일별 텍스트 배치 }
  case FEventStyle of
    tesCompact:
      begin
        { 시간 열(우측 정렬) | 마커 | 제목(한 줄) }
        var LTimeColW := MulDiv(CTimeColLogical, CurrentPPI, 96);
        D2D.DrawTextRect(Rect(0, ATop, LTimeColW, LBottom), LTimeText, taRightJustify,
          LDescFg);

        var LTitleLeft := LAxisX + FMarkerRadius + LGap;
        D2D.SetFont(Font.Name, Font.Size, True);
        D2D.DrawTextRect(Rect(LTitleLeft, ATop, LRight - LTextPad, LBottom), LItem.Title,
          taLeftJustify, LTitleFg);
        D2D.SetFont(Font.Name, Font.Size, False);
      end;
    tesAlternate:
      begin
        { 축 중앙, 짝수 인덱스는 오른쪽 / 홀수 인덱스는 왼쪽(우측 정렬) }
        var LTitleH := LRowH div 2;
        if (AIndex and 1) = 0 then
        begin
          var LContentLeft := LAxisX + FMarkerRadius + LGap;
          D2D.SetFont(Font.Name, Font.Size, True);
          D2D.DrawTextRect(Rect(LContentLeft, ATop, LRight - LTextPad, ATop + LTitleH),
            LItem.Title, taLeftJustify, LTitleFg);
          D2D.SetFont(Font.Name, Font.Size, False);
          D2D.DrawTextRect(Rect(LContentLeft, ATop + LTitleH, LRight - LTextPad, LBottom),
            LItem.Description, taLeftJustify, LDescFg);
        end
        else
        begin
          var LContentRight := LAxisX - FMarkerRadius - LGap;
          D2D.SetFont(Font.Name, Font.Size, True);
          D2D.DrawTextRect(Rect(LTextPad, ATop, LContentRight, ATop + LTitleH),
            LItem.Title, taRightJustify, LTitleFg);
          D2D.SetFont(Font.Name, Font.Size, False);
          D2D.DrawTextRect(Rect(LTextPad, ATop + LTitleH, LContentRight, LBottom),
            LItem.Description, taRightJustify, LDescFg);
        end;
      end;
  else
    begin
      { tesOneSide (기본): 축 좌측, 콘텐츠 우측(제목 + 설명 + 시간 라벨) }
      var LContentLeft := LAxisX + FMarkerRadius + LGap;
      var LTitleH := LRowH div 2;
      var LTimeW := MulDiv(96, CurrentPPI, 96);

      { 제목(굵게) — 우측 시간 라벨 공간 확보 }
      D2D.SetFont(Font.Name, Font.Size, True);
      D2D.DrawTextRect(Rect(LContentLeft, ATop, LRight - LTimeW - LTextPad, ATop + LTitleH),
        LItem.Title, taLeftJustify, LTitleFg);
      D2D.SetFont(Font.Name, Font.Size, False);

      { 시간 라벨(우측 상단, 보조색) }
      D2D.DrawTextRect(Rect(LRight - LTimeW - LTextPad, ATop, LRight - LTextPad, ATop + LTitleH),
        LTimeText, taRightJustify, LDescFg);

      { 설명(하단, 보조색) }
      D2D.DrawTextRect(Rect(LContentLeft, ATop + LTitleH, LRight - LTextPad, LBottom),
        LItem.Description, taLeftJustify, LDescFg);
    end;
  end;
end;

procedure TTimeLine.Resize;
begin
  inherited;

  UpdateContentSize;
end;

procedure TTimeLine.SetEventStyle(AValue: TTimelineEventStyle);
begin
  if FEventStyle = AValue then
  begin
    Exit;
  end;

  FEventStyle := AValue;
  Invalidate;
end;

procedure TTimeLine.SetMode(AValue: TTimelineMode);
begin
  { Phase 1: 이벤트만 완전 렌더. 그 외 모드는 저장만 하고 이벤트 렌더로 폴백한다. }
  if FMode = AValue then
  begin
    Exit;
  end;

  FMode := AValue;
  Invalidate;
end;

procedure TTimeLine.SetOrientation(AValue: TTimelineOrientation);
begin
  { Phase 1: 수직만 완전 렌더. 수평은 저장만 하고 수직 렌더로 폴백한다. }
  if FOrientation = AValue then
  begin
    Exit;
  end;

  FOrientation := AValue;
  Invalidate;
end;

procedure TTimeLine.SetRowHeight(AValue: Integer);
begin
  { RowHeight 는 물리 px. 최소값 보장. }
  if AValue < MulDiv(16, CurrentPPI, 96) then
  begin
    AValue := MulDiv(16, CurrentPPI, 96);
  end;

  if FRowHeight = AValue then
  begin
    Exit;
  end;

  FRowHeight := AValue;
  UpdateContentSize;
  Invalidate;
end;

procedure TTimeLine.SetSelectedIndex(AValue: Integer);
begin
  if AValue < -1 then
  begin
    AValue := -1;
  end;

  if FSelectedIndex = AValue then
  begin
    Exit;
  end;

  FSelectedIndex := AValue;

  { 주의: <b>고른 것은 보여야 한다 — 세터도 예외가 아니다.</b> 접근성 길
    (<c>UIAElementSelect</c>)은 처음부터 <see cref="EnsureVisible"/> 을 불렀는데 이 세터만
    빠져 있었다 — 코드가 선택을 옮기면 표시는 바뀌는데 눈금은 제자리에 남는다.
    주의: <c>csLoading</c> 에서는 건너뛴다: 스트리밍 도중에는 크기가 아직 정해지지 않았다. }
  if not (csLoading in ComponentState) then
  begin
    EnsureVisible(FSelectedIndex);
  end;

  Invalidate;
end;

procedure TTimeLine.SetTimeFormat(const AValue: string);
begin
  if FTimeFormat = AValue then
  begin
    Exit;
  end;

  FTimeFormat := AValue;
  Invalidate;
end;

procedure TTimeLine.SetVirtualCount(AValue: Integer);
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
  FSelectedIndex := -1;
  FHoverIndex := -1;
  ScrollTop := 0;
  UpdateContentSize;
  Invalidate;
end;

procedure TTimeLine.UpdateContentSize;
begin
  if csDestroying in ComponentState then
  begin
    Exit;
  end;

  { 핸들 없을 때 ClientWidth 접근은 핸들을 강제 생성 → 부모 미설정 시 "no parent window".
    콘텐츠 폭은 Paint 에서 실제 ClientWidth 로 재설정되므로 핸들 없으면 0 으로 둔다. }
  var LWidth := 0;
  if HandleAllocated then
  begin
    LWidth := ClientWidth;
  end;

  RebuildRowTops;
  SetContentSize(LWidth, TotalHeight);
end;

procedure TTimeLine.RebuildRowTops;
begin
  FVarRowHeights := False;
  FRowTops := nil;

  { 가상 모드는 아이템별 높이를 쓰지 않는다 — 행마다 OnGetItem 을 불러 높이를 물으면
    수십만 행에서 인덱스↔Y 매핑이 O(1) 이 아니게 된다. }
  if (FVirtualCount > 0) or (FItems = nil) or (FItems.Count = 0) then
  begin
    Exit;
  end;

  for var I := 0 to FItems.Count - 1 do
  begin
    if FItems[I].Height > 0 then
    begin
      FVarRowHeights := True;
      Break;
    end;
  end;

  if not FVarRowHeights then
  begin
    Exit;   { 전부 기본 높이 — 곱셈 한 번이면 되므로 표를 만들지 않는다 }
  end;

  SetLength(FRowTops, FItems.Count + 1);
  FRowTops[0] := 0;
  for var I := 0 to FItems.Count - 1 do
  begin
    var LH := FRowHeight;
    if FItems[I].Height > 0 then
    begin
      LH := MulDiv(FItems[I].Height, CurrentPPI, 96);
    end;

    FRowTops[I + 1] := FRowTops[I] + LH;
  end;
end;

function TTimeLine.RowHeightOf(AIndex: Integer): Integer;
begin
  if FVarRowHeights and (AIndex >= 0) and (AIndex + 1 < Length(FRowTops)) then
  begin
    Result := FRowTops[AIndex + 1] - FRowTops[AIndex];
    Exit;
  end;

  Result := FRowHeight;
end;

function TTimeLine.RowTop(AIndex: Integer): Integer;
begin
  if FVarRowHeights and (AIndex >= 0) and (AIndex < Length(FRowTops)) then
  begin
    Result := FRowTops[AIndex];
    Exit;
  end;

  Result := AIndex * FRowHeight;
end;

function TTimeLine.TotalHeight: Integer;
begin
  if FVarRowHeights and (Length(FRowTops) > 0) then
  begin
    Result := FRowTops[High(FRowTops)];
    Exit;
  end;

  Result := GetCount * FRowHeight;
end;

function TTimeLine.RowIndexAt(AContentY: Integer): Integer;
begin
  Result := -1;
  if (AContentY < 0) or (GetCount = 0) then
  begin
    Exit;
  end;

  if not FVarRowHeights then
  begin
    if FRowHeight <= 0 then
    begin
      Exit;
    end;

    Result := AContentY div FRowHeight;
    if Result >= GetCount then
    begin
      Result := -1;
    end;

    Exit;
  end;

  { 누적 표에서 이분 탐색 — 행이 많아도 로그 시간이다. }
  var LLo := 0;
  var LHi := High(FRowTops) - 1;
  while LLo <= LHi do
  begin
    var LMid := (LLo + LHi) div 2;
    if AContentY < FRowTops[LMid] then
    begin
      LHi := LMid - 1;
    end
    else
    if AContentY >= FRowTops[LMid + 1] then
    begin
      LLo := LMid + 1;
    end
    else
    begin
      Result := LMid;
      Exit;
    end;
  end;
end;

procedure TTimeLine.WMGetDlgCode(var AMsg: TWMGetDlgCode);
begin
  AMsg.Result := DLGC_WANTARROWS or DLGC_WANTCHARS;
end;

function TTimeLine.UIARole: TUIARole;
begin
  Result := urList;
end;

function TTimeLine.UIAName: string;
begin
  Result := Hint;
  if Result = '' then
  begin
    Result := Name;
  end;
end;

function TTimeLine.UIAValue: string;
begin
  Result := '';
end;

function TTimeLine.UIASelectionKey: NativeInt;
begin
  Result := FSelectedIndex;
end;

function TTimeLine.UIAPatterns: TUIAPatterns;
begin
  Result := [upSelection, upScroll];
end;

function TTimeLine.UIAEnabled: Boolean;
begin
  Result := Enabled;
end;

procedure TTimeLine.UIAInvoke;
begin
  // 타임라인 루트는 Invoke 대상 아님(no-op).
end;

function TTimeLine.UIAToggleState: TUIAToggle;
begin
  Result := utOff;
end;

procedure TTimeLine.UIAToggle;
begin
  // no-op.
end;

function TTimeLine.UIAReadOnly: Boolean;
begin
  Result := True;
end;

procedure TTimeLine.UIASetValue(const AValue: string);
begin
  // no-op.
end;

function TTimeLine.UIAElements: TUIAElements;
begin
  // 프로바이더가 메인 스레드에서 호출한다(VCL 접근 안전). 뷰포트에 걸친 가시 아이템만 노출한다.
  Result := nil;
  if (FRowHeight <= 0) or (GetCount = 0) then
  begin
    Exit;
  end;

  var LList := TList<TUIAElement>.Create;
  try
    var LCount := GetCount;

    { 주의: 항목이 적으면 전부 낸다 — 스크롤 밖을 빼면 같은 지시가 화면 상태에 따라
      다르게 동작하고, 선택 통지도 반쪽이 된다. }
    var LFirst := 0;
    var LLast := LCount - 1;
    if not UIAEmitAll(LCount) then
    begin
      LFirst := RowIndexAt(ScrollTop);
      if LFirst < 0 then
      begin
        LFirst := 0;
      end;

      LLast := RowIndexAt(ScrollTop + ClientHeight);
      if LLast < 0 then
      begin
        LLast := LCount - 1;
      end;

      if LLast >= LCount then
      begin
        LLast := LCount - 1;
      end;
    end;

    for var I := LFirst to LLast do
    begin
      var LItem := GetItem(I);
      var LTop := RowTop(I) - ScrollTop;
      var LClientRect := Rect(0, LTop, ClientWidth, LTop + RowHeightOf(I));
      var LTopLeft := ClientToScreen(LClientRect.TopLeft);
      var LBotRight := ClientToScreen(LClientRect.BottomRight);

      var LElement := Default(TUIAElement);
      LElement.Id := I;
      LElement.Role := urListItem;
      LElement.Name := LItem.Title;
      LElement.Value := LItem.Description;
      LElement.Bounds := TRect.Create(LTopLeft.X, LTopLeft.Y, LBotRight.X, LBotRight.Y);
      LElement.Patterns := [upSelectionItem, upInvoke];
      LElement.Row := -1;
      LElement.Col := -1;
      LElement.Selected := (I = FSelectedIndex);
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

procedure TTimeLine.UIAElementInvoke(const AId: Integer);
begin
  UIAElementSelect(AId);
end;

procedure TTimeLine.UIAElementSelect(const AId: Integer);
begin
  if (AId < 0) or (AId >= GetCount) then
  begin
    Exit;
  end;

  FSelectedIndex := AId;
  EnsureVisible(AId);
  Invalidate;

  var LHandler := FOnItemClick;
  if Assigned(LHandler) then
  begin
    LHandler(Self, AId);
  end;
end;

procedure TTimeLine.UIAElementExpand(const AId: Integer; AExpand: Boolean);
begin
  // 타임라인 항목은 확장/축소 개념 없음(no-op).
end;

function TTimeLine.UIASelected: Boolean;
begin
  // 루트는 선택 항목형 컨트롤 아님(Selection 컨테이너).
  Result := False;
end;

procedure TTimeLine.UIASelectSelf;
begin
  // 선택 항목형 컨트롤 아님(no-op).
end;

procedure TTimeLine.UIAElementToggle(const AId: Integer);
begin
  // 타임라인 항목은 체크 토글 개념 없음(no-op).
end;

function TTimeLine.UIARange: TUIARange;
begin
  // RangeValue 패턴 미지원 — 기본값 반환.
  Result := Default(TUIARange);
end;

procedure TTimeLine.UIARangeSetValue(const AValue: Double);
begin
  // RangeValue 패턴 미지원 — 무동작.
end;

function TTimeLine.UIAExpanded: Boolean;
begin
  // ExpandCollapse 패턴 미지원.
  Result := False;
end;

procedure TTimeLine.UIAExpandSelf(const AExpand: Boolean);
begin
  // no-op.
end;

{$ENDREGION}

end.
