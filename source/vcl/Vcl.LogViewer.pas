unit Vcl.LogViewer;

interface

{$REGION 'USES'}
uses
  Vcl.ControlCommands,
  Vcl.ActionTargets,
  Vcl.EditTarget,
  System.UITypes,
  Winapi.Windows,
  Winapi.Messages,

  System.SysUtils,
  System.Classes,
  System.Generics.Collections,
  System.DateUtils,
  System.Math,
  System.SyncObjs,
  System.Types,

  Vcl.WinControls,
  Vcl.ExtCtrls,
  Vcl.Clipbrd,
  Vcl.WinForms,

  System.Async,          { IAliveToken: UAF guard for worker callbacks }
  Vcl.Direct2D,
  System.Lang,
  System.Log,
  Vcl.LogHighlighter,
  Vcl.PropertyTypes,
  Vcl.Bar,
  Vcl.Controls,
  Vcl.HintWindow,
  Vcl.ScrollBarRenderer,
  Vcl.Splitter,
  Vcl.TextViewer,
  Vcl.CheckGroup,
  Vcl.PopupControl,
  Vcl.Themes,
  Vcl.UIAProvider,
  Vcl.Color;
{$ENDREGION}

type
  TLogViewerEntryEvent = procedure(Sender: TObject; const AEntry: TLogEntry) of object;

  /// <summary>
  ///   Raised when a link inside a log message is clicked.
  /// </summary>
  /// <param name="ASender">Log viewer.</param>
  /// <param name="AEntryIndex">Filtered index of the clicked entry.</param>
  /// <param name="ALinkText">Display text of the clicked link (the part the regex matched).</param>
  /// <param name="ALinkData">That rule's <c>LinkData</c>. The app decides what to jump to.</param>
  TLogLinkEvent = procedure(ASender: TObject; AEntryIndex: Integer;
    const ALinkText, ALinkData: string) of object;

  /// <summary>Where find looks: message, tag, detail.</summary>
  TLogSearchField = (lsfText, lsfTag, lsfDetail);
  TLogSearchFields = set of TLogSearchField;

  /// <summary>Log viewer columns.</summary>
  TLogColumn = (lcDate, lcTimestamp, lcLevel, lcSource, lcTag, lcMessage);

  /// <summary>Where a point inside the viewer lies (<c>TLogViewer.HitTest</c>).</summary>
  TLogHitArea = (lhNone, lhHeader, lhRow, lhScrollBar);
  /// <summary>Virtual mode: asks the content of one line. <c>AIndex</c> is 0..VirtualCount-1, the oldest is 0.</summary>
  TLogGetEntryEvent = procedure(ASender: TObject; AIndex: Integer; var AEntry: TLogEntry) of object;
  /// <summary>Virtual mode: announces, before drawing, the range of lines about to be asked (both inclusive) — a chance to read them at once.</summary>
  TLogPrepareRangeEvent = procedure(ASender: TObject; AFirst, ALast: Integer) of object;
  /// <summary>The app gives the values to put in the header filter list (virtual mode: the control holds no entries and does not know).</summary>
  TLogColumnValuesEvent = procedure(ASender: TObject; AColumn: TLogColumn; var AValues: TArray<string>) of object;
  /// <summary>When something happened to a column (its width was changed by dragging).</summary>
  TLogColumnEvent = procedure(ASender: TObject; AColumn: TLogColumn) of object;
  /// <summary>When a header is pressed. <paramref name="ARect"/> is the place of that column header (control coordinates).</summary>
  TLogHeaderClickEvent = procedure(ASender: TObject; AColumn: TLogColumn; const ARect: TRect) of object;

  TLogViewer = class;

  /// <summary>Group property of which columns/grid/display elements are shown. Values are delegated to the owning log viewer's fields/setters.</summary>
  TLogVisibility = class(TProperty)
  private
    FLog: TLogViewer;
    function  GetShowBookmarks: Boolean;
    function  GetShowGridHLines: Boolean;
    function  GetShowGridVLines: Boolean;
    function  GetShowHeader: Boolean;
    function  GetShowIndicator: Boolean;
    function  GetShowLevel: Boolean;
    function  GetShowTag: Boolean;
    function  GetShowSource: Boolean;
    function  GetShowDate: Boolean;
    procedure SetShowDate(const AValue: Boolean);
    function  GetShowTimestamp: Boolean;
    function  GetShowHeaderFilters: Boolean;
    procedure SetShowHeaderFilters(const AValue: Boolean);
    procedure SetShowBookmarks(const AValue: Boolean);
    procedure SetShowGridHLines(const AValue: Boolean);
    procedure SetShowGridVLines(const AValue: Boolean);
    procedure SetShowHeader(const AValue: Boolean);
    procedure SetShowIndicator(const AValue: Boolean);
    procedure SetShowLevel(const AValue: Boolean);
    procedure SetShowTag(const AValue: Boolean);
    procedure SetShowSource(const AValue: Boolean);
    procedure SetShowTimestamp(const AValue: Boolean);
  public
    constructor Create(ALog: TLogViewer); reintroduce;
  published
    /// <summary>Whether to show the header (column title row).</summary>
    property ShowHeader: Boolean read GetShowHeader write SetShowHeader default True;
    /// <summary>Whether to show horizontal grid lines.</summary>
    property ShowGridHLines: Boolean read GetShowGridHLines write SetShowGridHLines default False;
    /// <summary>Whether to show vertical grid lines.</summary>
    property ShowGridVLines: Boolean read GetShowGridVLines write SetShowGridVLines default False;
    /// <summary>Whether to show the bookmark column.</summary>
    property ShowBookmarks: Boolean read GetShowBookmarks write SetShowBookmarks default True;
    /// <summary>Whether to show the row number (indicator) column.</summary>
    property ShowIndicator: Boolean read GetShowIndicator write SetShowIndicator default False;
    /// <summary>Whether to show the level badge column.</summary>
    property ShowLevel: Boolean read GetShowLevel write SetShowLevel default False;
    /// <summary>Whether to show the tag column.</summary>
    property ShowTag: Boolean read GetShowTag write SetShowTag default False;
    /// <summary>Whether to show the source column (<c>TLogEntry.Source</c>: program, file). Placed between level and tag.</summary>
    property ShowSource: Boolean read GetShowSource write SetShowSource default False;
    /// <summary>Whether to show the date column (before the time column, format is <c>DateFormat</c>).</summary>
    property ShowDate: Boolean read GetShowDate write SetShowDate default False;
    /// <summary>Whether to show the timestamp column.</summary>
    property ShowTimestamp: Boolean read GetShowTimestamp write SetShowTimestamp default True;
    /// <summary>
    ///   Whether to put a filter button on the headers of the level and tag columns (default False). Pressing it shows
    ///   that column's values as a check list, and filtering happens as checks change (levels in <c>Filter.Levels</c>,
    ///   tags in <c>Filter.ExcludedTags</c>). A filtered column's button has a different color.
    /// </summary>
    property ShowHeaderFilters: Boolean read GetShowHeaderFilters write SetShowHeaderFilters default False;
  end;

  /// <summary>Log filter (level/tag/text) group property. Values are delegated to the owning log viewer's fields/setters.</summary>
  TLogFilter = class(TProperty)
  private
    FLog: TLogViewer;
    function  GetLevels: TLogLevels;
    function  GetTag: string;
    function  GetText: string;
    function  GetExcludedTags: TStrings;
    procedure SetExcludedTags(AValue: TStrings);
    function  GetExcludedSources: TStrings;
    procedure SetExcludedSources(AValue: TStrings);
    procedure SetLevels(const AValue: TLogLevels);
    procedure SetTag(const AValue: string);
    procedure SetText(const AValue: string);
  public
    constructor Create(ALog: TLogViewer); reintroduce;
  published
    /// <summary>Set of log levels to show. Default: all levels.</summary>
    property Levels: TLogLevels read GetLevels write SetLevels default [llTrace, llDebug, llInfo, llWarning, llError, llFatal];
    /// <summary>Tag filter (partial match, case-insensitive). An empty string means no tag filter.</summary>
    property Tag: string read GetTag write SetTag;
    /// <summary>Text filter (partial match, case-insensitive). An empty string means no text filter.</summary>
    property Text: string read GetText write SetText;
    /// <summary>
    ///   Tags to hide (exactly equal tags; an empty tag is an empty line). Tags not listed are shown, including newly
    ///   arrived ones — applied separately from <see cref="Tag"/>, which is a partial match.
    /// </summary>
    property ExcludedTags: TStrings read GetExcludedTags write SetExcludedTags;
    /// <summary>Sources to hide (exactly equal values; an empty source is an empty line). Changed by the source column header button.</summary>
    property ExcludedSources: TStrings read GetExcludedSources write SetExcludedSources;
  end;

  /// <summary>
  ///   High-performance log viewer control.
  ///   Virtual rendering shows hundreds of thousands of lines without delay.
  ///   The Log method can be safely called from any thread.
  /// </summary>
  [ComponentPlatforms(pfidWindows)]
  TLogViewer = class(TCustomControl, IAccessibleControl, IEditTarget, IContentTarget, ICommandProvider)
  private type
    { One message laid out with line breaks (WordWrap). All character positions are from 0. }
    TWrapBlock = class
      Text: string;                                { message (trailing empty lines removed) }
      Segments: TArray<TLogSegment>;
      Starts: TArray<Integer>;                     { position of the first character of each piece }
      LaidAt: TArray<Integer>;                     { message character → laid-out text character (nil = same) }
      LineCount: Integer;
      Layouts: array[Boolean] of TD2DTextLayout;   { [True] = with piece colors removed (selected line, found line) }
      destructor Destroy; override;
      function LaidPos(APos: Integer): Integer;
      function TextPos(ALaid: Integer): Integer;
    end;
  private
    FAlive: IAliveToken;
    FAutoScroll: Boolean;
    FBookmarkWidth: Integer;
    FBookmarks: array[0..9] of Integer;
    FCharWidth: Integer;
    FEntries: TList<TLogEntry>;
    { virtual mode: holds no entries, only the count (lines to draw are asked with OnGetEntry) }
    FVirtualMode: Boolean;
    FVirtualCount: Integer;
    FTagColumnChars: Integer;
    FSourceColumnChars: Integer;
    FOnGetEntry: TLogGetEntryEvent;
    FOnPrepareRange: TLogPrepareRangeEvent;
    FOnGetColumnValues: TLogColumnValuesEvent;
    FExcludedTags: TStringList;
    FExcludedSources: TStringList;
    FFilteredIndices: TList<Integer>;
    FHeaderFilterBusy: Boolean;
    FHeaderFilterColumn: TLogColumn;
    FHeaderFilterValues: TArray<string>;
    FOnFilterChanged: TNotifyEvent;
    FOnHeaderClick: TLogHeaderClickEvent;
    FShowHeaderFilters: Boolean;
    FFilterLevels: TLogLevels;
    FFilterTag: string;
    FFilterTagUpper: string;
    FFilterText: string;
    FFilterTextLower: string;
    FHeaderHeight: Integer;
    FLeftOffset: Integer;
    FLevelWidth: Integer;
    FLineHeight: Integer;
    FLock: TCriticalSection;
    FMaxEntries: Integer;
    FMaxTagLen: Integer;
    FMaxSourceLen: Integer;
    FMouseSelecting: Boolean;
    FNewestFirst: Boolean;
    /// <summary>Entries the worker added and not yet reported to the main thread (for OnEntryAdded). Protected by FLock.</summary>
    FPendingEntries: TList<TLogEntry>;
    /// <summary>Whether a FlushPending scheduled on the main thread has not run yet. Protected by FLock.</summary>
    FPendingFlushPosted: Boolean;
    /// <summary>Whether a repaint is needed at the next FlushPending. Protected by FLock.</summary>
    FPendingUIUpdate: Boolean;
    FDefaultPopupMenu: Boolean;
    FScrollDragging: Boolean;
    FScrollDragOffset: Integer;
    FScrollHintWnd: THintWindow;
    FScrollTimer: TObject;
    FScrollTrackLevels: TLogLevels;
    FSearchFields: TLogSearchFields;
    FSearchIndex: Integer;
    FSearchTerms: TArray<string>;
    FSearchText: string;
    FSelEnd: Integer;
    FSelStart: Integer;
    FShowHeader: Boolean;
    FIndicatorWidth: Integer;
    FShowGridHLines: Boolean;
    FShowGridVLines: Boolean;
    FShowBookmarks: Boolean;
    FShowIndicator: Boolean;
    FShowLevel: Boolean;
    FHighlighter: TLogHighlighter;
    FSegCache: TDictionary<string, TArray<TLogSegment>>;
    FSyntaxHighlight: Boolean;
    FSubscribed: Boolean;
    FShowTag: Boolean;
    FShowSource: Boolean;
    FSourceWidth: Integer;
    FShowTimestamp: Boolean;
    FTagWidth: Integer;
    FTextLeft: Integer;
    FHideSelection: Boolean;
    FTimestampFormat: string;
    FTimestampWidth: Integer;
    FShowDate: Boolean;
    FDateFormat: string;
    FDateWidth: Integer;
    { column widths set by the user (px at 96 DPI, 0 = fit to content) }
    FColumnWidths: array[TLogColumn] of Integer;
    FColumnDragging: Boolean;
    FDragColumn: TLogColumn;
    FDragStartX: Integer;
    FDragStartWidth: Integer;
    FOnColumnResized: TLogColumnEvent;
    FScrollHover: Boolean;   // Hover over the scrollbar strip — condition for the common-spec expansion (step 2)
    FHotIndex: Integer;      // log row under the mouse (filtered index, -1 = none)
    FTopIndex: Integer;
    FUpdateCount: Integer;
    FVisibleCount: Integer;

    { WordWrap: each line has a different height. The position is written as the top line (FTopIndex) and the height
      hidden above in that line (FTopOffset). Heights are measured only for visible lines — nobody knows the total
      height. }
    FWordWrap: Boolean;
    FTopOffset: Integer;
    { The position changed but has not been tidied yet (SettleTop). The worker only marks, and the main thread measures. Protected by FLock }
    FTopDirty: Boolean;
    FEndPending: Boolean;
    { whether the current position is the end (the bottom of the last line is at the bottom of the screen) }
    FAtEnd: Boolean;
    { number of lines that fit on screen at the end (length of the scroll bar). 0 = unknown }
    FEndRows: Double;
    FViewHeight: Integer;
    FWrapWidth: Integer;
    FWrapPitch: Integer;
    FWrapBaseline: Single;
    FWrapShift: Single;
    FWrapFontKey: string;
    { heights of lines (numbers of MapIndex). Protected by FLock }
    FRowHeights: TDictionary<Integer, Integer>;
    { message text → laid-out result. Only on the main thread (like FSegCache) }
    FWrapBlocks: TObjectDictionary<string, TWrapBlock>;

    FFilter: TLogFilter;
    FVisibility: TLogVisibility;

    FOnEntryAdded: TLogViewerEntryEvent;
    FOnLinkClick: TLogLinkEvent;
    FOnSelectionChanged: TNotifyEvent;

    { number of visible lines (after filtering; VirtualCount in virtual mode) }
    function RowCount: Integer;
    { entry number of a filtered line (oldest is 0). In virtual mode the line number is the entry number }
    function RowEntryIndex(ADataIndex: Integer): Integer;
    function RowOfEntryIndex(AEntryIndex: Integer): Integer;
    function EntryAt(AEntryIndex: Integer): TLogEntry;
    function RowEntry(ADataIndex: Integer): TLogEntry;
    procedure SetVirtualMode(AValue: Boolean);
    procedure SetVirtualCount(AValue: Integer);
    procedure SetTagColumnChars(AValue: Integer);
    procedure SetSourceColumnChars(AValue: Integer);
    procedure AskAndSave;
    procedure CalcMetrics;
    procedure CMMouseLeave(var AMsg: TMessage); message CM_MOUSELEAVE;
    procedure DoScrollTimer(Sender: TObject);
    procedure DoUIUpdate;
    function EntryMatchesFilter(const AEntry: TLogEntry): Boolean;
    /// <summary>
    ///   Processes on the main thread all at once the notifications worker threads accumulated: one repaint and
    ///   OnEntryAdded in accumulated order.
    /// </summary>
    procedure FlushPending;
    function FormatEntry(const AEntry: TLogEntry): string;
    function GetBookmarkNumber(AEntryIndex: Integer): Integer;
    function GetEntryCount: Integer;
    function GetFilteredCount: Integer;
    procedure HandleLogEntry(const AEntry: TLogEntry);
    function IndexAtY(AY: Integer): Integer;
    /// <summary>
    ///   Finds the link piece at the given point. False if none.
    /// </summary>
    /// <param name="AIndex">Filtered entry index.</param>
    /// <param name="AX">Client X coordinate.</param>
    /// <param name="AText">Link display text.</param>
    /// <param name="AData">The rule's <c>LinkData</c>.</param>
    /// <remarks>
    ///   Warning: does not cache layout; it re-measures the same way as paint — with a cache, picture and hit
    ///   area would diverge when font or zoom changes (click tests are rare, so re-measuring cost is not a problem).
    /// </remarks>
    /// <param name="AY">Client Y coordinate (which line within the entry, under <c>WordWrap</c>).</param>
    function LinkAt(AIndex, AX, AY: Integer; out AText, AData: string): Boolean;
    function JumpToEntryIndex(AEntryIndex: Integer): Boolean;
    function MapIndex(AVisualIdx: Integer): Integer;
    procedure ExcludedTagsChanged(ASender: TObject);
    procedure FilterChanged;
    procedure HeaderFilterItemCheck(ASender: TObject; AIndex: Integer);
    procedure HeaderPress(AX: Integer);
    procedure PaintHeaderFilterButton(AD2D: TD2DCanvas; AColumn: TLogColumn; ANormal: TColor);
    procedure SetShowHeaderFilters(AValue: Boolean);
    function EntryHasText(const AEntry: TLogEntry; const ALowerText: string): Boolean;
    function FindFrom(const AMatches: TFunc<TLogEntry, Boolean>; AForward: Boolean): Boolean;
    procedure SetSearchTerms(const AValue: TArray<string>);
    procedure SetSearchText(const AValue: string);
    procedure PaintBookmarkBadgeD2D(AD2D: TD2DCanvas; AX, AY, ANumber: Integer);
    procedure PaintD2D;
    { the returned value is the height of that line }
    function PaintLineD2D(AD2D: TD2DCanvas; AFilteredIdx, AY: Integer): Integer;
    procedure PaintWrappedMessage(AD2D: TD2DCanvas; ABlock: TWrapBlock; AX, AY: Integer; AColor: TColor; AIsPlain: Boolean);
    procedure PaintScrollBarD2D(AD2D: TD2DCanvas);

    procedure PruneEntries;
    procedure RebuildFilter;
    procedure ScrollToBottom;
    procedure SetAutoScroll(AValue: Boolean);
    procedure SetFilterLevels(AValue: TLogLevels);
    procedure SetFilterTag(const AValue: string);
    procedure SetFilterText(const AValue: string);
    procedure SetMaxEntries(AValue: Integer);
    procedure SetNewestFirst(AValue: Boolean);
    procedure SetShowHeader(AValue: Boolean);
    procedure SetShowLevel(AValue: Boolean);
    procedure SetShowTag(AValue: Boolean);
    procedure SetShowSource(AValue: Boolean);
    procedure SetShowTimestamp(AValue: Boolean);
    procedure SetSyntaxHighlight(AValue: Boolean);
    procedure SetHideSelection(AValue: Boolean);
    procedure SetTimestampFormat(const AValue: string);
    procedure SetShowDate(AValue: Boolean);
    procedure SetDateFormat(const AValue: string);
    function  IsDateFormatStored: Boolean;
    function  GetColumnWidth(AColumn: TLogColumn): Integer;
    procedure SetColumnWidth(AColumn: TLogColumn; AValue: Integer);
    function  HeaderEdgeAt(AX: Integer; out AColumn: TLogColumn): Boolean;
    procedure ClearSegCache;
    function  GetHighlightRules: TLogHighlightRules;
    function  GetSegments(const AText: string): TArray<TLogSegment>;
    procedure HighlighterChanged(Sender: TObject);
    function  ScrollBarHitLeft: Integer;
    function  ScrollBarLeft: Integer;
    function  ScrollBarThumbRect: TRect;
    procedure ScrollHintHide;
    procedure ScrollHintShow(AFilteredIdx: Integer);
    procedure SetHighlightRules(AValue: TLogHighlightRules);
    function  IsFontStored: Boolean;
    function  IsHighlightRulesStored: Boolean;
    function  IsTimestampFormatStored: Boolean;
    procedure ReadNoHighlightRules(AReader: TReader);
    procedure WriteNoHighlightRules(AWriter: TWriter);
    /// <summary>Changes the hover row and repaints only if it changed.</summary>
    procedure SetHotIndex(AValue: Integer);
    procedure SetScrollTrackLevels(AValue: TLogLevels);
    procedure SetTopIndex(AValue: Integer);
    function  GetTopIndex: Integer;
    procedure SetWordWrap(AValue: Boolean);
    procedure UpdateWrapMetrics(AD2D: TD2DCanvas; AClientHeight: Integer);
    procedure ClearRowHeights;
    function  WrapBlock(const AText: string): TWrapBlock;
    function  WrapLayout(ABlock: TWrapBlock; AIsPlain: Boolean): TD2DTextLayout;
    function  MessageTop(AD2D: TD2DCanvas; ARowTop: Integer): Single;
    function  RowHeight(AIndex: Integer): Integer;
    function  RowTop(AIndex: Integer): Integer;
    function  RowAtY(AY: Integer): Integer;
    function  LastShownRow(AFirst: Integer): Integer;
    procedure TellRange(AFirst, ALast: Integer);
    procedure FindEnd(out AIndex, AOffset: Integer);
    procedure SettleTop;
    procedure SetTopAt(AIndex, AOffset: Integer);
    procedure ScrollByPixels(ADelta: Integer);
    procedure ClampTop;
    procedure CenterRow(AIndex: Integer);
    procedure ShowRow(AIndex: Integer);
    function  AtEnd: Boolean;
    procedure ScrollMetrics(out AContent, AView, AOffset: Integer);
    procedure SetScrollPos(APos: Integer);
    procedure WMGetDlgCode(var AMsg: TWMGetDlgCode); message WM_GETDLGCODE;
  protected
    /// <summary>
    ///   Marks in the form file (<c>NoHighlightRules</c>) the state of having removed all rules.
    /// </summary>
    /// <remarks>
    ///   Warning: the constructor creates the default rules and if left as is they are not written to the form file.
    ///   But an empty collection deletes nothing when read (<c>TReader.ReadCollection</c>), so without recording the
    ///   removed state separately, the default rules come back on reopening.
    /// </remarks>
    procedure DefineProperties(AFiler: TFiler); override;
    procedure DoContextPopup(AMousePos: TPoint; var AHandled: Boolean); override;
    function  DoMouseWheel(AShift: TShiftState; AWheelDelta: Integer; AMousePos: TPoint): Boolean; override;
    procedure KeyDown(var AKey: Word; AShift: TShiftState); override;
    procedure MouseDown(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer); override;
    function CursorAt(X, Y: Single): TCursor; override;
    procedure CancelPointerTracking; override;
    procedure MouseMove(AShift: TShiftState; AX, AY: Integer); override;
    procedure MouseUp(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer); override;
    procedure ApplyLanguage; override;
    /// <summary>After the handle exists: re-measures with the real client size the dimensions that were estimated.</summary>
    procedure DoAfterCreateWnd; override;
    /// <summary>Re-measures dimensions when the font changes and character size differs.</summary>
    /// <remarks>
    ///   Warning: <c>CalcMetrics</c> measures and holds row height, character width, header height and visible
    ///   line count. The ancestor's default only repaints, so without this hook, enlarging the font leaves the old row
    ///   height and text overflows rows.
    ///   Warning: <c>CalcMetrics</c> creates its own offscreen canvas to measure, independent of the control's
    ///   drawing state — safe even when called during creation.
    ///   Warning: but handle and list are a different story. This hook is called the moment the constructor sets
    ///   the font, when neither <c>Parent</c> nor <c>FFilteredIndices</c> exists yet —
    ///   <c>CalcMetrics</c> is guarded not to touch the two (see the comment there).
    /// </remarks>
    procedure MetricsChanged; override;
    function  UsesStyleFont: Boolean; override;
    procedure DoPaintD2D(ACanvas: TD2DCanvas); override;
    procedure Resize; override;
    function DrawsLiteralText: Boolean; override;
    procedure ThemeChanged; override;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;

    // IAccessibleControl: log viewer (role only, no pattern. Per-entry values are not aggregated into UIA Value).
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

    /// <summary>
    ///   Defers repainting and filter recalculation while adding in bulk.
    /// </summary>
    /// <remarks>
    ///   Warning: be sure to pair with <see cref="EndUpdate"/> — nested calls are counted and the last
    ///   <c>EndUpdate</c> updates just once.
    /// </remarks>
    procedure BeginUpdate;
    /// <summary>Removes all log entries, bookmarks and selection.</summary>
    procedure Clear;
    /// <summary>Whether a content command can be done (IContentTarget).</summary>
    function  CanContent(ACommand: TContentCommand): Boolean;
    /// <summary>Performs a content command (IContentTarget).</summary>
    procedure ExecuteContent(ACommand: TContentCommand);
    /// <summary>Removes all numbered bookmarks. Log entries remain.</summary>
    procedure ClearAllBookmarks;
    /// <summary>Copies all entries passing the filter to the clipboard.</summary>
    procedure CopyAll;
    /// <summary>Fills the list of commands offered in the toolbar and default menu (<c>ICommandProvider</c>).</summary>
    procedure ListCommands(AList: TControlCommands);
    /// <summary><c>DefaultPopupMenu</c>.</summary>
    function  ShowsDefaultMenu: Boolean;
    /// <summary>Copies only the selected rows to the clipboard. Does nothing if nothing is selected.</summary>
    procedure CopySelected;
    // IEditTarget: copy only (read-only display). The rest are False, so those actions are grayed out.
    /// <summary>False: cannot cut.</summary>
    function  CanCut: Boolean;
    /// <summary>True if there is something to copy.</summary>
    function  CanCopy: Boolean;
    /// <summary>False: cannot paste.</summary>
    function  CanPaste: Boolean;
    /// <summary>False: cannot delete.</summary>
    function  CanDelete: Boolean;
    /// <summary>False: there is no select all.</summary>
    function  CanSelectAll: Boolean;
    /// <summary>Does nothing.</summary>
    procedure EditCut;
    /// <summary>Copies.</summary>
    procedure EditCopy;
    /// <summary>Does nothing.</summary>
    procedure EditPaste;
    /// <summary>Does nothing.</summary>
    procedure EditDelete;
    /// <summary>Does nothing.</summary>
    procedure EditSelectAll;
    /// <summary>Performs the updates deferred by <see cref="BeginUpdate"/>.</summary>
    procedure EndUpdate;
    /// <summary>Finds text below the current selection and moves to that row.</summary>
    /// <param name="AText">String to find. Case-insensitive.</param>
    /// <returns>True if found. If not found, the selection stays.</returns>
    function  FindNext(const AText: string): Boolean;
    /// <summary>
    ///   Search word. Overpaints matching characters in the messages of all visible lines (over syntax highlighting, on
    ///   selected lines too). Case-insensitive. Empty clears it. <see cref="FindNext"/> and <see cref="FindPrevious"/>
    ///   set this value too.
    /// </summary>
    property SearchText: string read FSearchText write SetSearchText;
    /// <summary>Where find looks (message only by default). Lines found in tag or detail are indicated only by the line band.</summary>
    property SearchFields: TLogSearchFields read FSearchFields write FSearchFields;
    /// <summary>The line found now (screen order, number of <see cref="GetEntry"/>). -1 if none.</summary>
    property SearchIndex: Integer read FSearchIndex;
    /// <summary>
    ///   Column width set by the user (px at 96 DPI). 0 fits to content (default). Dragging a header column boundary
    ///   changes it, and double-clicking the boundary returns to 0. The message column takes the remaining space, so it
    ///   has no width.
    /// </summary>
    property ColumnWidth[AColumn: TLogColumn]: Integer read GetColumnWidth write SetColumnWidth;
    /// <summary>Place of that column header (control coordinates). Empty rectangle for an invisible column.</summary>
    function  HeaderColumnRect(AColumn: TLogColumn): TRect;
    /// <summary>
    ///   Distinct values currently in that column (from all entries, regardless of other filters). Level gives all level
    ///   names; tags are in alphabetical order (an empty tag is an empty string).
    /// </summary>
    function  ColumnValues(AColumn: TLogColumn): TArray<string>;
    /// <summary>Whether a header filter applies to that column (level: some level missing; tag: some tag excluded).</summary>
    function  ColumnFiltered(AColumn: TLogColumn): Boolean;
    /// <summary>Shows that column's value check list below the header (level, tag). Does not return until closed.</summary>
    procedure ShowHeaderFilter(AColumn: TLogColumn);
    /// <summary>Clears all header filters (all levels, no excluded tags).</summary>
    procedure ClearHeaderFilters;
    /// <summary>
    ///   Several words to overpaint (each a case-insensitive partial match). <see cref="SearchText"/> is the short route
    ///   for one word; setting this value makes <c>SearchText</c> the first word. Empty clears it.
    /// </summary>
    property SearchTerms: TArray<string> read FSearchTerms write SetSearchTerms;
    /// <summary>
    ///   App-judged find: walks in screen order from after the line found now (or the selected line if none), selects
    ///   and shows the first line for which <paramref name="AMatches"/> is True. Set the words to overpaint separately
    ///   with <see cref="SearchTerms"/>.
    /// </summary>
    function  FindEntry(const AMatches: TFunc<TLogEntry, Boolean>; AForward: Boolean = True): Boolean;
    /// <summary>
    ///   Selects one line and moves it to the center of the screen (same number as <see cref="GetEntry"/>).
    ///   <c>OnSelectionChanged</c> is raised. Out of range clears the selection.
    /// </summary>
    procedure SelectEntry(AIndex: Integer);
    /// <summary>Finds text above the current selection and moves to that row.</summary>
    /// <param name="AText">String to find. Case-insensitive.</param>
    /// <returns>True if found.</returns>
    function  FindPrevious(const AText: string): Boolean;
    /// <summary>Returns one entry in the order shown on screen (after filtering).</summary>
    /// <param name="AFilteredIndex">
    ///   Index in the filtered list (0 to <see cref="FilteredCount"/>-1).
    ///   Not the index in the whole list.
    /// </param>
    /// <returns>That log entry. An empty record if out of range.</returns>
    function  GetEntry(AFilteredIndex: Integer): TLogEntry;

    /// <summary>
    ///   Moves to a numbered bookmark.
    /// </summary>
    /// <param name="ANumber">
    ///   Bookmark number (0-9)
    /// </param>
    function  GotoBookmark(ANumber: Integer): Boolean;
    /// <summary>Moves to the nearest bookmark below the current position.</summary>
    /// <returns>True if moved. False if there is no bookmark below.</returns>
    function  GotoNextBookmark: Boolean;
    /// <summary>Moves to the nearest bookmark above the current position.</summary>
    /// <returns>True if moved.</returns>
    function  GotoPrevBookmark: Boolean;
    /// <summary>Whether that entry has a bookmark.</summary>
    /// <param name="AEntryIndex">Index in the whole list (before filtering).</param>
    /// <returns>True if there is a bookmark.</returns>
    function  IsBookmarked(AEntryIndex: Integer): Boolean;
    /// <summary>Adds one log line.</summary>
    /// <param name="AText">Body.</param>
    /// <param name="ALevel">Level (default <c>llInfo</c>). Used for color and filtering.</param>
    /// <param name="ATag">Category tag (optional). Basis of the tag filter.</param>
    /// <remarks>
    ///   Warning: safe to call from any thread. Adding the entry is done under a lock, and only the screen update
    ///   and <c>OnEntryAdded</c> are deferred to the main thread — so calling from a worker, the line may not be
    ///   visible immediately (VCL is not thread safe).
    ///   <para>Warning: no need to wrap in <c>Synchronize</c> from a worker — wrapping only takes on unnecessary
    ///   deadlock risk.</para>
    /// </remarks>
    procedure Log(const AText: string; ALevel: TLogLevel = llInfo; const ATag: string = ''); overload;
    /// <summary>Adds one log entry as is (including time): when the recorded time must be kept, as for logs received from another process.</summary>
    /// <param name="AEntry">Log entry.</param>
    procedure Log(const AEntry: TLogEntry); overload;
    /// <summary>Adds one log line with a format string.</summary>
    /// <param name="AFmt"><c>Format</c> format string.</param>
    /// <param name="AArgs">Format arguments.</param>
    /// <param name="ALevel">Level (default <c>llInfo</c>).</param>
    /// <param name="ATag">Category tag (optional).</param>
    procedure Log(const AFmt: string; const AArgs: array of const; ALevel: TLogLevel = llInfo; const ATag: string = ''); overload;
    /// <summary><see cref="Log"/>, safe to call from any thread.</summary>
    /// <param name="AText">Body.</param>
    /// <param name="ALevel">Level (default <c>llInfo</c>).</param>
    /// <param name="ATag">Category tag (optional).</param>
    /// <remarks>
    ///   Warning: completely the same as <see cref="Log"/> — it just passes the call on.
    ///   <para>The name created a distinction that does not exist: because this exists separately, readers take
    ///   it as "that one is safe and <c>Log</c> is not" and misunderstand that <c>Log</c> cannot be used from a worker.
    ///   In fact both are safe (locking and thread detection happen in one place below). It does not pass the add to
    ///   <c>TThread.Queue</c> either — the add happens on the calling thread under a lock, and only the screen update is
    ///   deferred.</para>
    ///   <para>New code uses <see cref="Log"/>.</para>
    /// </remarks>
    procedure LogThreadSafe(const AText: string; ALevel: TLogLevel = llInfo; const ATag: string = '');
      deprecated 'Log 와 같습니다 — Log 를 쓰십시오';
    /// <summary>Reads a text log file and replaces the current content with it.</summary>
    /// <param name="AFileName">Path of the file to read.</param>
    procedure LoadFromFile(const AFileName: string);
    /// <summary>Reads a log from a stream and replaces the current content with it.</summary>
    /// <param name="AStream">Stream to read (from the current position to the end).</param>
    procedure LoadFromStream(AStream: TStream);
    /// <summary>Saves the current entries to a text file.</summary>
    /// <param name="AFileName">Path to save to.</param>
    /// <remarks>Saves <c>everything</c>, regardless of the filter.</remarks>
    procedure SaveToFile(const AFileName: string);
    /// <summary>Writes the current entries to a stream.</summary>
    /// <param name="AStream">Stream to write to.</param>
    procedure SaveToStream(AStream: TStream);
    /// <summary>
    ///   Subscribes to the global logger (<c>TLog.Instance</c>) and shows incoming log messages here automatically.
    /// </summary>
    /// <remarks>
    ///   Warning: call <see cref="UnsubscribeFromLog"/> before the form closes. If the control is freed while the
    ///   subscription remains, the next log message touches an already freed object.
    /// </remarks>
    procedure SubscribeToLog;
    /// <summary>Ends the subscription to the global logger. Does nothing when not subscribed.</summary>
    procedure UnsubscribeFromLog;

    /// <summary>
    ///   Toggles a numbered bookmark on the currently selected row.
    /// </summary>
    /// <param name="ANumber">
    ///   Bookmark number (0~9)
    /// </param>
    procedure ToggleBookmark(ANumber: Integer);

    /// <summary>
    ///   In virtual mode, reports that <c>ACount</c> lines were dropped from the front (the older side).
    ///   <c>VirtualCount</c> decreases by that amount, and the selection, scroll position and bookmarks are shifted to
    ///   keep pointing at the same lines (those that pointed at dropped lines are cleared).
    /// </summary>
    procedure VirtualRemoved(ACount: Integer);
    /// <summary>
    ///   Number of lines in virtual mode. Increasing it counts as appending at the end (newest), and auto scroll
    ///   follows. When the whole content differs, such as after a filter change, use <see cref="VirtualReset"/>.
    /// </summary>
    property VirtualCount: Integer read FVirtualCount write SetVirtualCount;
    /// <summary>Reports that the virtual mode content was replaced as a whole: sets the line count anew and clears the
/// selection, bookmarks and found position.</summary>
    procedure VirtualReset(ACount: Integer);
    /// <summary>Total number of entries, regardless of the filter.</summary>
    property EntryCount: Integer read GetEntryCount;
    /// <summary>Number of entries that pass the current filter and are <c>visible on screen</c>.</summary>
    property FilteredCount: Integer read GetFilteredCount;
    /// <summary>Tells whether a point in viewer coordinates is on the header, a line or a scroll bar.</summary>
    /// <param name="ARow">For a line, that line (the same screen line number as <c>SelectedStart</c>), otherwise -1</param>
    /// <param name="AColumn">For the header or a line, that column (<c>lcMessage</c> outside the columns)</param>
    /// <remarks>Used by an app context menu to know the clicked line. The empty area below the last line is
    /// <c>lhNone</c>.</remarks>
    function HitTest(AX, AY: Integer; out ARow: Integer; out AColumn: TLogColumn): TLogHitArea;
    /// <summary>First row of the selection (after filtering). -1 when nothing is selected.</summary>
    property SelectedStart: Integer read FSelStart;
    /// <summary>Last row of the selection (after filtering). -1 when nothing is selected.</summary>
    property SelectedEnd: Integer read FSelEnd;
    /// <summary>Row shown at the top of the screen (after filtering). Assigning it scrolls to that row.</summary>
    property TopIndex: Integer read GetTopIndex write SetTopIndex;
    /// <summary>Syntax highlighting rule engine. Applied to the message text when SyntaxHighlight=True.</summary>
    property Highlighter: TLogHighlighter read FHighlighter;
  published
    /// <summary>
    ///   List of syntax highlighting rules. Edited directly in the design-time object inspector and
    ///   saved in the DFM. Not saved while it is just the default rules added by the constructor.
    /// </summary>
    property HighlightRules: TLogHighlightRules read GetHighlightRules write SetHighlightRules
      stored IsHighlightRulesStored;
    property Align;
    property Anchors;
    /// <summary>
    ///   Whether to follow down to the bottom when a new entry arrives (default True).
    /// </summary>
    /// <remarks>Does not follow while the user has scrolled up.</remarks>
    property AutoScroll: Boolean read FAutoScroll write SetAutoScroll default True;
    property Enabled;
    /// <summary>Log filter (level/tag/text) group.</summary>
    property Filter: TLogFilter read FFilter;
    /// <summary>Font. The constructor sets a fixed-pitch font (10pt), and while unchanged it is not written to
/// form file. The theme decides the color.</summary>
    property Font stored IsFontStored;
    /// <summary>
    ///   Maximum number of entries to keep (default 1000). Beyond it, the <c>oldest ones</c> are discarded first.
    /// </summary>
    property MaxEntries: Integer read FMaxEntries write SetMaxEntries default 1000;
    /// <summary>If True (default), the newest entry is shown at the top. If False, time order.</summary>
    property NewestFirst: Boolean read FNewestFirst write SetNewestFirst default True;

    /// <summary>Shows the default menu (copy, clear, save) on right click. If <c>PopupMenu</c> is set, that menu appears,
    ///   and if that menu's <c>DefaultItems</c> is changed the default items appear with it. (Default: True)</summary>
    property DefaultPopupMenu: Boolean read FDefaultPopupMenu write FDefaultPopupMenu default True;
    /// <summary>
    ///   Log levels shown as scroll bar markers. Default: [llWarning, llError, llFatal]
    /// </summary>
    property ScrollTrackLevels: TLogLevels read FScrollTrackLevels write SetScrollTrackLevels default [llWarning, llError, llFatal];
    /// <summary>Visibility group for columns, grid and display elements.</summary>
    property Visibility: TLogVisibility read FVisibility;
    /// <summary>
    ///   Whether to apply the syntax highlighting of <see cref="HighlightRules"/> to the message text (default False).
    /// </summary>
    property SyntaxHighlight: Boolean read FSyntaxHighlight write SetSyntaxHighlight default False;
    property TabOrder;
    property TabStop default True;
    /// <summary>
    ///   Whether to wrap messages at the message column width and show all of each (default False = shown on one
    ///   line and cut off on the right).
    /// </summary>
    /// <remarks>
    ///   When on, the line height grows to fit the message, and line breaks in the message show as lines. The other
    ///   columns are on the first line. An entry taller than the screen is browsed with the wheel, the arrow keys and
    ///   Page Up/Down.
    /// </remarks>
    property WordWrap: Boolean read FWordWrap write SetWordWrap default False;
    /// <summary>
    ///   <c>Hides</c> the selected row indication when focus is lost (default False = always shown).
    /// </summary>
    /// <remarks>
    ///   While reading a log and operating another control, "where I was looking" often has to remain, so the
    ///   default is <c>always shown</c>. Name and meaning match VCL <c>TListBox.HideSelection</c>.
    /// </remarks>
    property HideSelection: Boolean read FHideSelection write SetHideSelection default False;
    /// <summary>
    ///   Display format of the time column (<c>FormatDateTime</c> rules). If empty, the default format is used.
    /// </summary>
    property TimestampFormat: string read FTimestampFormat write SetTimestampFormat stored IsTimestampFormatStored;
    /// <summary>Display format of the date column (<c>FormatDateTime</c> rules, default yyyy-mm-dd). Turned on with
/// <c>Visibility.ShowDate</c>.</summary>
    property DateFormat: string read FDateFormat write SetDateFormat stored IsDateFormatStored;
    property Visible;

    /// <summary>Fires each time one entry is added. The added entry is passed as the argument.</summary>
    property OnEntryAdded: TLogViewerEntryEvent read FOnEntryAdded write FOnEntryAdded;
    /// <summary>
    ///   Fires when a link in a message is clicked (the <c>IsLink</c> rules of <c>HighlightRules</c>).
    /// </summary>
    property OnLinkClick: TLogLinkEvent read FOnLinkClick write FOnLinkClick;
    /// <summary>
    ///   Fires when the selected row changes. <see cref="SelectedStart"/>/<see cref="SelectedEnd"/> already
    ///   hold the new values.
    /// </summary>
    property OnSelectionChanged: TNotifyEvent read FOnSelectionChanged write FOnSelectionChanged;
    /// <summary>After the filter conditions (level, tag, text, excluded tags) change.
/// <see cref="FilteredCount"/> already holds the new value.</summary>
    property OnFilterChanged: TNotifyEvent read FOnFilterChanged write FOnFilterChanged;
    /// <summary>
    ///   Virtual mode: the control holds no entries. The app reports the line count with <see cref="VirtualCount"/>
    ///   and supplies only the lines to draw, copy or find through <see cref="OnGetEntry"/> (so that hundreds of
    ///   thousands of messages are not kept in memory).
    /// </summary>
    /// <remarks>
    ///   <para><c>Log</c>, <c>LoadFromFile</c> and <c>MaxEntries</c> are not used (calls are ignored).</para>
    ///   <para>The app does the filtering: the control records the <c>Filter</c> values and the header filter
    ///   choices and only raises <c>OnFilterChanged</c>; filter there and report the line count again with
    ///   <c>VirtualReset</c>.</para>
    ///   <para>Numbers are 0..VirtualCount-1 in the order set by the app (the oldest is 0), and the control applies
    ///   <c>NewestFirst</c> by reversing. No level marks appear on the scroll bar. Set the widths of the tag and
    ///   source columns with <c>TagColumnChars</c>, <c>SourceColumnChars</c> or <c>ColumnWidth</c>.</para>
    ///   <para>Call all of these only from the main thread.</para>
    /// </remarks>
    property VirtualMode: Boolean read FVirtualMode write SetVirtualMode default False;
    /// <summary>Width of the tag column (in characters). If 0, fits the longest tag received (12 in virtual mode).</summary>
    property TagColumnChars: Integer read FTagColumnChars write SetTagColumnChars default 0;
    /// <summary>Width of the source column (in characters). If 0, fits the longest value received (12 in virtual
/// mode).</summary>
    property SourceColumnChars: Integer read FSourceColumnChars write SetSourceColumnChars default 0;
    /// <summary>Virtual mode: asks for the content of one line.</summary>
    property OnGetEntry: TLogGetEntryEvent read FOnGetEntry write FOnGetEntry;
    /// <summary>Virtual mode: reports the range of visible lines before drawing.</summary>
    property OnPrepareRange: TLogPrepareRangeEvent read FOnPrepareRange write FOnPrepareRange;
    /// <summary>The app supplies the values of the header filter list. Without it they are gathered from the held entries
/// (an empty list in virtual mode).</summary>
    property OnGetColumnValues: TLogColumnValuesEvent read FOnGetColumnValues write FOnGetColumnValues;
    /// <summary>After the user changes a column width by dragging (or double-clicking) a header border. The new value is
/// in <c>ColumnWidth</c>.</summary>
    property OnColumnResized: TLogColumnEvent read FOnColumnResized write FOnColumnResized;
    /// <summary>When a header is clicked (for a column with the filter button on, before the list appears).</summary>
    property OnHeaderClick: TLogHeaderClickEvent read FOnHeaderClick write FOnHeaderClick;
  end;

implementation

{$REGION 'uses'}
uses
  System.Json,
  Vcl.Dialogs,
  Vcl.StdCtrls,
  Vcl.Canvas,
  Vcl.Style,
  System.Utils;
{$ENDREGION}

type
  TLogViewerHintWindow = class(THintWindow)
  private
    FBorderColor: TColor;
    FFontColor: TColor;
    FLevelChar: string;
    FLevelColor: TColor;
    FMessage: string;
    FTimestamp: string;
    function  Sc(AValue: Integer): Integer;
  protected
    procedure CreateParams(var AParams: TCreateParams); override;
  public
    procedure ActivateHint(ARect: TRect; const AHint: string); override;
    function  CalcHintRect(AMaxWidth: Integer; const AHint: string; AData: TCustomData): TRect; override;
    procedure Paint; override;
    procedure SetContent(const ALevelChar, ATimestamp, AMessage: string; ALevelColor: TColor);
  end;

const
  HintPadX = 10;
  HintPadY = 8;
  HintBadgePad = 3;
  HintBadgeRadius = 4;
  HintLineGap = 4;
  HintTailW = 8;     // 말풍선 꼬리 너비
  HintBodyRadius = 6; // 말풍선 본체 둥근 모서리

{$REGION 'TLogViewerHintWindow'}
procedure TLogViewerHintWindow.CreateParams(var AParams: TCreateParams);
begin
  inherited;
  AParams.Style := AParams.Style and not WS_BORDER;
end;

function TLogViewerHintWindow.Sc(AValue: Integer): Integer;
begin
  Result := MulDiv(AValue, CurrentPPI, 96);
end;

procedure TLogViewerHintWindow.ActivateHint(ARect: TRect; const AHint: string);
var
  LBodyRight, LMidY, LW, LH: Integer;
  LBodyRgn, LTailRgn, LCombined: HRGN;
  LTailPts: array[0..2] of TPoint;
begin
  inherited;

  LW := Width;
  LH := Height;
  LBodyRight := LW - Sc(HintTailW);
  LMidY := LH div 2;

  LBodyRgn := CreateRoundRectRgn(0, 0, LBodyRight + 1, LH + 1,
    Sc(HintBodyRadius), Sc(HintBodyRadius));

  LTailPts[0] := Point(LBodyRight - 1, LMidY - Sc(5));
  LTailPts[1] := Point(LBodyRight + Sc(HintTailW), LMidY);
  LTailPts[2] := Point(LBodyRight - 1, LMidY + Sc(5));
  LTailRgn := CreatePolygonRgn(LTailPts, 3, WINDING);

  LCombined := CreateRectRgn(0, 0, 0, 0);
  CombineRgn(LCombined, LBodyRgn, LTailRgn, RGN_OR);
  SetWindowRgn(Handle, LCombined, True);

  DeleteObject(LBodyRgn);
  DeleteObject(LTailRgn);
end;

procedure TLogViewerHintWindow.SetContent(const ALevelChar, ATimestamp, AMessage: string; ALevelColor: TColor);
begin
  FLevelChar := ALevelChar;
  FTimestamp := ATimestamp;
  FMessage := AMessage;
  FLevelColor := ALevelColor;
end;

function TLogViewerHintWindow.CalcHintRect(AMaxWidth: Integer; const AHint: string; AData: TCustomData): TRect;
var
  LBadgeW, LLineH, LTsW, LMsgW, LTotalW: Integer;
begin
  { 렌더(Paint)와 동일한 D2D(DirectWrite) 엔진으로 측정한다. GDI 측정은 라인 높이가
    작고 폭을 좁게 재어, 2줄(타임스탬프+메시지) 힌트의 하단이 잘리거나 우측이 잘렸다. }
  var LD2D := TD2DCanvas.Create;
  LD2D.LiteralText := True;
  LD2D.PPI := CurrentPPI;   { 주의: 재는 배율과 그리는 배율을 맞춘다 — 갈리면 상자가 글자보다 작게 잡힌다 }
  try
    LD2D.SetFont(SLang('system.font'), 9, True);
    LLineH := LD2D.TextHeight('X');
    LBadgeW := LD2D.TextWidth(FLevelChar) + Sc(HintBadgePad) * 2;

    LD2D.SetFont(SLang('system.font'), 9);
    LTsW := LD2D.TextWidth(FTimestamp);
    LMsgW := LD2D.TextWidth(FMessage);
  finally
    LD2D.Free;
  end;

  LTotalW := LBadgeW + Sc(6) + LTsW;
  if LMsgW > LTotalW then
    LTotalW := LMsgW;

  Result := Rect(0, 0,
    LTotalW + Sc(HintPadX) * 2 + Sc(HintTailW) + 2,
    LLineH * 2 + Sc(HintLineGap) + Sc(HintPadY) * 2 + 2);
end;

procedure TLogViewerHintWindow.Paint;
var
  LRect: TRect;
  LD2D: TD2DCanvas;
  LX, LY, LBadgeW, LBadgeH, LLineH: Integer;
  LBadgeRect: TRect;
begin
  LRect := ClientRect;
  LD2D := TD2DCanvas.Create;
  LD2D.LiteralText := True;
  LD2D.PPI := CurrentPPI;   { 주의: 재는 배율과 그리는 배율을 맞춘다 — 갈리면 상자가 글자보다 작게 잡힌다 }
  try
    if not LD2D.BeginDraw(Canvas, LRect) then
    begin
      Exit;
    end;

    // 측정도 렌더와 동일한 D2D 로 (CalcHintRect 와 일치, 라인높이/폭 불일치 방지)
    LD2D.SetFont(SLang('system.font'), 9, True);
    LLineH := LD2D.TextHeight('X');
    LBadgeW := LD2D.TextWidth(FLevelChar) + Sc(HintBadgePad) * 2;
    LBadgeH := LLineH;

    // 리전으로 형태가 결정되므로 전체를 배경색으로 채움
    LD2D.FillRect(LRect, PlainColor);

    LX := Sc(HintPadX);
    LY := Sc(HintPadY);

    // 레벨 배지 — 둥근 채움 + 흰색 굵은 텍스트
    LBadgeRect := Rect(LX, LY, LX + LBadgeW, LY + LBadgeH);
    LD2D.FillRoundRect(LBadgeRect, Sc(HintBadgeRadius), FLevelColor);
    LD2D.SetFont(SLang('system.font'), 9, True);
    LD2D.DrawText(FLevelChar, LX + Sc(HintBadgePad), LY + (LBadgeH - LLineH) div 2, $FFFFFF);

    // 타임스탬프
    LD2D.SetFont(SLang('system.font'), 9);
    LD2D.DrawText(FTimestamp, LX + LBadgeW + Sc(6), LY, FFontColor);

    // 메시지
    Inc(LY, LLineH + Sc(HintLineGap));
    LD2D.DrawText(FMessage, LX, LY, FFontColor);

    LD2D.EndDraw;
  finally
    LD2D.Free;
  end;
end;

const
  BarGap              = 3;
  HeaderFilterButton  = 16;   { 머리글 거르기 단추의 폭 }
  BookmarkColWidth    = 22;
  ColPadding          = 10;
  ColTextPad          = 6;
  MinColumnWidth      = 24;   { 끌어 줄일 수 있는 가장 좁은 열 }
  SegCacheLimit       = 2048; { 강조 조각 캐시에 두는 줄 수의 한도 }
  WrapBlockLimit      = 256;  { 줄을 바꿔 앉힌 메시지를 두는 한도 }
  RowHeightLimit      = 8192; { 재어 둔 줄 높이의 한도 }
  MinWrapWidth        = 60;   { 메시지 열이 이보다 좁으면 이 너비에서 줄을 바꾼다 }
  ScrollScale         = 1000; { WordWrap 의 스크롤 막대: 한 줄을 나눈 눈금 }
  ScrollScaleRows     = 1000000; { 이보다 많으면 줄 단위 }
  ColumnEdgeGrip      = 3;    { 머리글 경계 양쪽으로 끌 수 있는 자리 }
  LevelBadgePadH      = 4;
  LevelBadgePadV      = 1;
  LevelBadgeRadius    = 4;
  // 스크롤바 폭은 공용 규격(TScrollBarRenderer.Width)을 따른다 — 자체 값 복사 금지
  ScrollBarWidth      = TScrollBarMetrics.Width;
  ScrollThumbMinH     = TScrollBarMetrics.MinThumb;

function LogLevelColor(ALevel: TLogLevel): TColor;
begin
  case ALevel of
    llTrace:   if IsDarkTheme then
    begin
      Result := $909090;
    end
    else
    begin
      Result := $AAAAAA;
    end;

    llDebug:   if IsDarkTheme then
    begin
      Result := $C8A880;
    end
    else
    begin
      Result := $AA8860;
    end;

    llInfo:    if IsDarkTheme then
    begin
      Result := $80C080;
    end
    else
    begin
      Result := $60A060;
    end;

    llWarning: if IsDarkTheme then
    begin
      Result := $60AADD;
    end
    else
    begin
      Result := $4088BB;
    end;

    llError:   if IsDarkTheme then
    begin
      Result := $7070E0;
    end
    else
    begin
      Result := $5050CC;
    end;

    llFatal:   if IsDarkTheme then
    begin
      Result := $6060F0;
    end
    else
    begin
      Result := $4040DD;
    end;

  else
    Result := $909090;
  end;
end;

{ ABase = 교대행 기준이 되는 본문 배경색(캐스케이드 오버레이 이후 값). 호출측이 ::altrow.Bg
  를 해석해 넘긴다 — 함수 자체는 컨트롤 인스턴스가 없어 캐스케이드에 접근할 수 없다. }
function AltRowColor(const ABase: TColor): TColor;
begin
  if IsDarkTheme then
    Result := ABase - $050505
  else
    Result := ABase - $0A0A0A;
end;

{ AAccent = 북마크 배지 채움색(캐스케이드 오버레이 이후 값). 그 색을 3/4 로 어둡게 해
  테두리로 쓴다 — AltRowColor 와 같은 이유로 호출측이 색을 해석해 넘긴다. }
function BookmarkBorderColor(const AAccent: TColor): TColor;
var
  LR, LG, LB: Byte;
begin
  LR := Byte(AAccent);
  LG := Byte(AAccent shr 8);
  LB := Byte(AAccent shr 16);
  LR := LR * 3 div 4;
  LG := LG * 3 div 4;
  LB := LB * 3 div 4;
  Result := TColor(LR or (LG shl 8) or (LB shl 16));
end;

{ TLogViewer }

{$ENDREGION}

{$REGION 'TLogVisibility'}
constructor TLogVisibility.Create(ALog: TLogViewer);
begin
  inherited Create(ALog);
  FLog := ALog;
end;

function TLogVisibility.GetShowBookmarks: Boolean;
begin
  Result := FLog.FShowBookmarks;
end;

function TLogVisibility.GetShowGridHLines: Boolean;
begin
  Result := FLog.FShowGridHLines;
end;

function TLogVisibility.GetShowGridVLines: Boolean;
begin
  Result := FLog.FShowGridVLines;
end;

function TLogVisibility.GetShowHeader: Boolean;
begin
  Result := FLog.FShowHeader;
end;

function TLogVisibility.GetShowIndicator: Boolean;
begin
  Result := FLog.FShowIndicator;
end;

function TLogVisibility.GetShowLevel: Boolean;
begin
  Result := FLog.FShowLevel;
end;

function TLogVisibility.GetShowSource: Boolean;
begin
  Result := FLog.FShowSource;
end;

procedure TLogVisibility.SetShowSource(const AValue: Boolean);
begin
  FLog.SetShowSource(AValue);
end;

function TLogVisibility.GetShowTag: Boolean;
begin
  Result := FLog.FShowTag;
end;

function TLogVisibility.GetShowHeaderFilters: Boolean;
begin
  Result := FLog.FShowHeaderFilters;
end;

procedure TLogVisibility.SetShowHeaderFilters(const AValue: Boolean);
begin
  FLog.SetShowHeaderFilters(AValue);
end;

function TLogVisibility.GetShowDate: Boolean;
begin
  Result := FLog.FShowDate;
end;

procedure TLogVisibility.SetShowDate(const AValue: Boolean);
begin
  FLog.SetShowDate(AValue);
end;

function TLogVisibility.GetShowTimestamp: Boolean;
begin
  Result := FLog.FShowTimestamp;
end;

procedure TLogVisibility.SetShowBookmarks(const AValue: Boolean);
begin
  FLog.FShowBookmarks := AValue;
end;

procedure TLogVisibility.SetShowGridHLines(const AValue: Boolean);
begin
  FLog.FShowGridHLines := AValue;
end;

procedure TLogVisibility.SetShowGridVLines(const AValue: Boolean);
begin
  FLog.FShowGridVLines := AValue;
end;

procedure TLogVisibility.SetShowHeader(const AValue: Boolean);
begin
  FLog.SetShowHeader(AValue);
end;

procedure TLogVisibility.SetShowIndicator(const AValue: Boolean);
begin
  FLog.FShowIndicator := AValue;
end;

procedure TLogVisibility.SetShowLevel(const AValue: Boolean);
begin
  FLog.SetShowLevel(AValue);
end;

procedure TLogVisibility.SetShowTag(const AValue: Boolean);
begin
  FLog.SetShowTag(AValue);
end;

procedure TLogVisibility.SetShowTimestamp(const AValue: Boolean);
begin
  FLog.SetShowTimestamp(AValue);
end;
{$ENDREGION}

{$REGION 'TLogFilter'}
constructor TLogFilter.Create(ALog: TLogViewer);
begin
  inherited Create(ALog);
  FLog := ALog;
end;

function TLogFilter.GetLevels: TLogLevels;
begin
  Result := FLog.FFilterLevels;
end;

function TLogFilter.GetTag: string;
begin
  Result := FLog.FFilterTag;
end;

function TLogFilter.GetExcludedSources: TStrings;
begin
  Result := FLog.FExcludedSources;
end;

procedure TLogFilter.SetExcludedSources(AValue: TStrings);
begin
  FLog.FExcludedSources.Assign(AValue);
end;

function TLogFilter.GetExcludedTags: TStrings;
begin
  Result := FLog.FExcludedTags;
end;

procedure TLogFilter.SetExcludedTags(AValue: TStrings);
begin
  FLog.FExcludedTags.Assign(AValue);
end;

function TLogFilter.GetText: string;
begin
  Result := FLog.FFilterText;
end;

procedure TLogFilter.SetLevels(const AValue: TLogLevels);
begin
  FLog.SetFilterLevels(AValue);
end;

procedure TLogFilter.SetTag(const AValue: string);
begin
  FLog.SetFilterTag(AValue);
end;

procedure TLogFilter.SetText(const AValue: string);
begin
  FLog.SetFilterText(AValue);
end;
{$ENDREGION}

{$REGION 'TLogViewer'}

constructor TLogViewer.Create(AOwner: TComponent);
var
  I: Integer;
begin
  inherited Create(AOwner);

  FDefaultPopupMenu := True;
  TabStop := True;
  Width := 600;
  Height := 300;

  Font.Name := SLang('system.font.mono');
  Font.Size := 10;

  FAutoScroll := True;
  FMaxEntries := 1000;

  { 주의: 워커가 예약한 UI 갱신이 파괴된 뷰어를 만지지 않게 하는 표식(HandleLogEntry 참조). }
  FAlive := TAsync.NewAliveToken;
  FShowBookmarks := True;
  FShowTimestamp := True;
  FShowLevel := False;
  FShowTag := False;
  FShowHeader := True;
  FTimestampFormat := 'hh:nn:ss.zzz';
  FDateFormat := 'yyyy-mm-dd';
  FFilterLevels := AllLogLevels;
  FTopIndex := 0;
  FSelStart := -1;
  FSelEnd := -1;
  FSearchIndex := -1;
  FSearchFields := [lsfText];
  FHotIndex := -1;   { 주의: 0 으로 두면 마우스를 올린 적도 없는데 첫 행이 강조된다 }
  FLeftOffset := 0;
  FUpdateCount := 0;
  FMaxTagLen := 0;
  FMouseSelecting := False;
  FNewestFirst := True;
  FSubscribed := False;
  FScrollDragging := False;
  FScrollTrackLevels := [llWarning, llError, llFatal];
  Color := Theme('bg');
  Font.Color := Theme('text');

  for I := 0 to 9 do
    FBookmarks[I] := -1;

  FLock := TCriticalSection.Create;
  FEntries := TList<TLogEntry>.Create;
  FFilteredIndices := TList<Integer>.Create;
  FPendingEntries := TList<TLogEntry>.Create;

  FSegCache := TDictionary<string, TArray<TLogSegment>>.Create;
  FRowHeights := TDictionary<Integer, Integer>.Create;
  FWrapBlocks := TObjectDictionary<string, TWrapBlock>.Create([doOwnsValues]);
  FHighlighter := TLogHighlighter.Create(Self);
  FHighlighter.AddDefaultRules(IsDarkTheme);
  FHighlighter.OnChange := HighlighterChanged;


  FScrollTimer := TTimer.Create(nil);
  TTimer(FScrollTimer).Interval := 50;
  TTimer(FScrollTimer).Enabled := False;
  TTimer(FScrollTimer).OnTimer := DoScrollTimer;

  // 평면 프로퍼티를 OI 에서 그룹핑하는 위임 서브객체. 값은 위 F필드/사설 세터에 위임한다.
  FVisibility := TLogVisibility.Create(Self);
  FExcludedTags := TStringList.Create;
  FExcludedTags.CaseSensitive := True;
  FExcludedTags.Sorted := True;
  FExcludedTags.Duplicates := dupIgnore;
  FExcludedTags.OnChange := ExcludedTagsChanged;
  FExcludedSources := TStringList.Create;
  FExcludedSources.CaseSensitive := True;
  FExcludedSources.Sorted := True;
  FExcludedSources.Duplicates := dupIgnore;
  FExcludedSources.OnChange := ExcludedTagsChanged;
  FFilter := TLogFilter.Create(Self);

  // 주의: 구독은 맨 끝이다 — 구독하는 순간 워커 스레드가 HandleLogEntry 를 부를 수 있는데,
  //   FLock·FEntries 를 만들기 전에 구독하면 그 사이에 온 로그가 nil 을 밟는다.
  SubscribeToLog;
end;

destructor TLogViewer.Destroy;
begin
  { 주의: 가장 먼저 내린다 — UnsubscribeFromLog 는 <b>새</b> 콜백만 막고, 이미 메인 큐에
    들어간 것은 못 막는다. 그것들이 실행될 때 이 표식을 보고 물러난다. }
  { 주의: Assigned 검사를 뺄 수 없다 — 생성자가 이 필드를 채우기 <b>전에</b> 실패하면 델파이가
    곧바로 소멸자를 부르고, 여기서 AV 가 나 <b>원래 실패 원인이 AV 로 덮인다</b>
    (예: 'has no parent window' 가 'Access violation ... Read of address 0' 으로 둔갑한다). }
  if Assigned(FAlive) then
  begin
    FAlive.Alive := False;
  end;

  UnsubscribeFromLog;
  FreeAndNil(FVisibility);
  FreeAndNil(FFilter);
  FreeAndNil(FScrollTimer);
  FreeAndNil(FScrollHintWnd);
  FFilteredIndices.Free;
  FEntries.Free;
  FExcludedTags.Free;
  FExcludedSources.Free;
  FreeAndNil(FPendingEntries);
  FSegCache.Free;
  FWrapBlocks.Free;
  FRowHeights.Free;
  FLock.Free;

  inherited;
end;

{ --- 공개 메서드 (알파벳순) --- }

procedure TLogViewer.BeginUpdate;
begin
  FLock.Enter;
  try
    Inc(FUpdateCount);
  finally
    FLock.Leave;
  end;
end;

procedure TLogViewer.Clear;
var
  I: Integer;
begin
  FLock.Enter;
  try
    FEntries.Clear;
    FFilteredIndices.Clear;
    FVirtualCount := 0;
    for I := 0 to 9 do
      FBookmarks[I] := -1;
    FTopIndex := 0;
    FTopOffset := 0;
    FEndPending := False;
    ClearRowHeights;
    FSelStart := -1;
    FSelEnd := -1;
    FSearchIndex := -1;
    FMaxTagLen := 0;
    FMaxSourceLen := 0;
  finally
    FLock.Leave;
  end;

  if GetCurrentThreadId = MainThreadID then
  begin
    ClearSegCache;
    Invalidate;
  end
  else
  begin
    { 여기도 같은 가드가 필요하다 — Clear 직후 뷰어가 파괴되면 이 코드가 나중에 실행된다. }
    TAsync.PostAlive(FAlive,
      procedure
      begin
        ClearSegCache;
        Invalidate;
      end
    );
  end;
end;


procedure TLogViewer.ClearAllBookmarks;
var
  I: Integer;
begin
  FLock.Enter;
  try
    for I := 0 to 9 do
      FBookmarks[I] := -1;
  finally
    FLock.Leave;
  end;

  Invalidate;
end;

procedure TLogViewer.CopyAll;
var
  LSB: TStringBuilder;
  I, LIdx: Integer;
begin
  LSB := TStringBuilder.Create;
  try
    FLock.Enter;
    try
      if RowCount = 0 then
        Exit;

      for I := 0 to RowCount - 1 do
      begin
        LIdx := RowEntryIndex(MapIndex(I));
        LSB.AppendLine(FormatEntry(EntryAt(LIdx)));
      end;
    finally
      FLock.Leave;
    end;

    Clipboard.AsText := LSB.ToString;
  finally
    LSB.Free;
  end;
end;

procedure TLogViewer.CopySelected;
var
  LSB: TStringBuilder;
  I, LIdx, LStart, LEnd: Integer;
begin
  LSB := TStringBuilder.Create;
  try
    FLock.Enter;
    try
      if (FSelStart < 0) or (FSelEnd < 0) then
        Exit;

      LStart := FSelStart;
      LEnd := FSelEnd;
      if LStart > LEnd then
      begin
        LStart := FSelEnd;
        LEnd := FSelStart;
      end;

      for I := LStart to LEnd do
      begin
        if (I >= 0) and (I < RowCount) then
        begin
          LIdx := RowEntryIndex(MapIndex(I));
          LSB.AppendLine(FormatEntry(EntryAt(LIdx)));
        end;
      end;
    finally
      FLock.Leave;
    end;

    Clipboard.AsText := LSB.ToString;
  finally
    LSB.Free;
  end;
end;

procedure TLogViewer.EndUpdate;
begin
  FLock.Enter;
  try
    Dec(FUpdateCount);
    if FUpdateCount <= 0 then
    begin
      FUpdateCount := 0;
      RebuildFilter;
      if FAutoScroll then
        ScrollToBottom;
    end
    else
      Exit;
  finally
    FLock.Leave;
  end;

  if GetCurrentThreadId = MainThreadID then
    DoUIUpdate
  else
  begin
    TAsync.PostAlive(FAlive,
      procedure
      begin
        DoUIUpdate;
      end
    );
  end;
end;

function TLogViewer.EntryHasText(const AEntry: TLogEntry; const ALowerText: string): Boolean;
begin
  Result := ((lsfText in FSearchFields) and (Pos(ALowerText, LowerCase(AEntry.Text)) > 0))
    or ((lsfTag in FSearchFields) and (Pos(ALowerText, LowerCase(AEntry.Tag)) > 0))
    or ((lsfDetail in FSearchFields) and (Pos(ALowerText, LowerCase(AEntry.Detail)) > 0));
end;

procedure TLogViewer.SetSearchText(const AValue: string);
begin
  if FSearchText <> AValue then
  begin
    if AValue = '' then
    begin
      SetSearchTerms(nil);
    end
    else
    begin
      SetSearchTerms([AValue]);
    end;
  end;
end;

procedure TLogViewer.SetSearchTerms(const AValue: TArray<string>);
begin
  FSearchTerms := nil;
  for var LTerm in AValue do
  begin
    if LTerm <> '' then
    begin
      FSearchTerms := FSearchTerms + [LTerm];
    end;
  end;

  FSearchText := '';
  if Length(FSearchTerms) > 0 then
  begin
    FSearchText := FSearchTerms[0];
  end;

  FSearchIndex := -1;
  Invalidate;
end;

procedure TLogViewer.SelectEntry(AIndex: Integer);
begin
  FLock.Enter;
  try
    if (AIndex < 0) or (AIndex >= RowCount) then
    begin
      AIndex := -1;
    end;

    FSelStart := AIndex;
    FSelEnd := AIndex;
    if AIndex >= 0 then
    begin
      CenterRow(AIndex);
    end;
  finally
    FLock.Leave;
  end;

  Invalidate;
  if Assigned(FOnSelectionChanged) then
  begin
    FOnSelectionChanged(Self);
  end;
end;

function TLogViewer.FindEntry(const AMatches: TFunc<TLogEntry, Boolean>; AForward: Boolean): Boolean;
begin
  Result := Assigned(AMatches) and FindFrom(AMatches, AForward);
end;

{ 주의: FSearchIndex 는 <b>화면 순서</b>의 줄 번호다(선택·그리기와 같은 기준). 전에는 필터 위치를 넣고 그릴 때
  화면 번호와 견주어, NewestFirst 에서 다른 줄에 띠가 칠해지고 다음·이전이 화면과 거꾸로 갔다. }
function TLogViewer.FindFrom(const AMatches: TFunc<TLogEntry, Boolean>; AForward: Boolean): Boolean;
begin
  Result := False;

  FLock.Enter;
  try
    var LCount := RowCount;
    if LCount > 0 then
    begin
      var LStep := -1;
      var LStart := LCount - 1;
      if AForward then
      begin
        LStep := 1;
        LStart := 0;
      end;

      { 지금 찾은 줄, 없으면 선택된 줄의 다음부터 }
      var LFrom := FSearchIndex;
      if LFrom < 0 then
      begin
        LFrom := FSelStart;
      end;

      if (LFrom >= 0) and (LFrom < LCount) then
      begin
        LStart := LFrom + LStep;
      end;

      { 한 바퀴: 끝에서 처음으로 넘어가고, 마지막에는 지금 줄 자신 }
      for var I := 0 to LCount - 1 do
      begin
        var LVisual := ((LStart + I * LStep) mod LCount + LCount) mod LCount;
        if AMatches(RowEntry(MapIndex(LVisual))) then
        begin
          FSearchIndex := LVisual;
          FSelStart := LVisual;
          FSelEnd := LVisual;
          CenterRow(LVisual);
          Result := True;
          Break;
        end;
      end;
    end;
  finally
    FLock.Leave;
  end;

  Invalidate;
  if Result and Assigned(FOnSelectionChanged) then
  begin
    FOnSelectionChanged(Self);
  end;
end;

function TLogViewer.FindNext(const AText: string): Boolean;
begin
  Result := False;
  if AText <> '' then
  begin
    if not SameText(AText, FSearchText) or (Length(FSearchTerms) <> 1) then
    begin
      var LKept := FSearchIndex;
      SetSearchTerms([AText]);
      FSearchIndex := LKept;
    end;

    var LLower := LowerCase(AText);
    Result := FindFrom(function(AEntry: TLogEntry): Boolean
      begin
        Result := EntryHasText(AEntry, LLower);
      end, True);
  end;
end;

function TLogViewer.FindPrevious(const AText: string): Boolean;
begin
  Result := False;
  if AText <> '' then
  begin
    if not SameText(AText, FSearchText) or (Length(FSearchTerms) <> 1) then
    begin
      var LKept := FSearchIndex;
      SetSearchTerms([AText]);
      FSearchIndex := LKept;
    end;

    var LLower := LowerCase(AText);
    Result := FindFrom(function(AEntry: TLogEntry): Boolean
      begin
        Result := EntryHasText(AEntry, LLower);
      end, False);
  end;
end;

function TLogViewer.GetEntry(AFilteredIndex: Integer): TLogEntry;
var
  LIdx: Integer;
begin
  FLock.Enter;
  try
    if (AFilteredIndex >= 0) and (AFilteredIndex < RowCount) then
    begin
      LIdx := RowEntryIndex(MapIndex(AFilteredIndex));
      Result := EntryAt(LIdx);
    end
    else
    begin
      Result.Timestamp := 0;
      Result.Level := llInfo;
      Result.Tag := '';
      Result.Text := '';
    end;
  finally
    FLock.Leave;
  end;
end;

function TLogViewer.GotoBookmark(ANumber: Integer): Boolean;
begin
  Result := False;
  if (ANumber < 0) or (ANumber > 9) then
    Exit;

  FLock.Enter;
  try
    if FBookmarks[ANumber] >= 0 then
      Result := JumpToEntryIndex(FBookmarks[ANumber]);
  finally
    FLock.Leave;
  end;
end;

function TLogViewer.GotoNextBookmark: Boolean;
var
  I, LCurrent, LBestEntry, LFirstEntry: Integer;
begin
  Result := False;

  FLock.Enter;
  try
    if (FSelStart >= 0) and (FSelStart < RowCount) then
      LCurrent := RowEntryIndex(MapIndex(FSelStart))   // 시각→필터 위치 보정(NewestFirst)
    else
      LCurrent := -1;

    LBestEntry := MaxInt;
    LFirstEntry := MaxInt;

    for I := 0 to 9 do
    begin
      if FBookmarks[I] < 0 then
        Continue;

      if FBookmarks[I] < LFirstEntry then
        LFirstEntry := FBookmarks[I];

      if (FBookmarks[I] > LCurrent) and (FBookmarks[I] < LBestEntry) then
        LBestEntry := FBookmarks[I];
    end;

    if LBestEntry < MaxInt then
      Result := JumpToEntryIndex(LBestEntry)
    else
    if LFirstEntry < MaxInt then
      Result := JumpToEntryIndex(LFirstEntry);
  finally
    FLock.Leave;
  end;
end;

function TLogViewer.GotoPrevBookmark: Boolean;
var
  I, LCurrent, LBestEntry, LLastEntry: Integer;
begin
  Result := False;

  FLock.Enter;
  try
    if (FSelStart >= 0) and (FSelStart < RowCount) then
      LCurrent := RowEntryIndex(MapIndex(FSelStart))   // 시각→필터 위치 보정(NewestFirst)
    else
      LCurrent := MaxInt;

    LBestEntry := -1;
    LLastEntry := -1;

    for I := 0 to 9 do
    begin
      if FBookmarks[I] < 0 then
        Continue;

      if FBookmarks[I] > LLastEntry then
        LLastEntry := FBookmarks[I];

      if (FBookmarks[I] < LCurrent) and (FBookmarks[I] > LBestEntry) then
        LBestEntry := FBookmarks[I];
    end;

    if LBestEntry >= 0 then
      Result := JumpToEntryIndex(LBestEntry)
    else
    if LLastEntry >= 0 then
      Result := JumpToEntryIndex(LLastEntry);
  finally
    FLock.Leave;
  end;
end;

function TLogViewer.IsBookmarked(AEntryIndex: Integer): Boolean;
var
  I: Integer;
begin
  FLock.Enter;
  try
    for I := 0 to 9 do
    begin
      if FBookmarks[I] = AEntryIndex then
        Exit(True);
    end;
    Result := False;
  finally
    FLock.Leave;
  end;
end;

procedure TLogViewer.Log(const AText: string; ALevel: TLogLevel; const ATag: string);
var
  LEntry: TLogEntry;
begin
  LEntry.Timestamp := Now;
  LEntry.Level := ALevel;
  LEntry.Tag := ATag;
  LEntry.Text := AText;
  HandleLogEntry(LEntry);
end;

procedure TLogViewer.Log(const AEntry: TLogEntry);
begin
  HandleLogEntry(AEntry);
end;

procedure TLogViewer.Log(const AFmt: string; const AArgs: array of const; ALevel: TLogLevel; const ATag: string);
begin
  Log(Format(AFmt, AArgs), ALevel, ATag);
end;

procedure TLogViewer.LogThreadSafe(const AText: string; ALevel: TLogLevel; const ATag: string);
begin
  { Log 가 이미 어느 스레드에서든 안전하다 — 이 별칭은 옛 이름을 위해 남겨 둔 것뿐이다. }
  Log(AText, ALevel, ATag);
end;

procedure TLogViewer.SubscribeToLog;
begin
  { 주의: 디자인 타임(폼 디자이너)에는 구독하지 않는다 — 그때 이 컨트롤은 IDE 프로세스 안에 있어, 전역 로거에 오는
    IDE·확장(Expert·MCP)의 로그가 디자이너 화면에 쌓인다. 실행할 때만 보인다. }
  if csDesigning in ComponentState then
  begin
    Exit;
  end;

  if not FSubscribed then
  begin
    TLog.Instance.Subscribe(HandleLogEntry);
    FSubscribed := True;
  end;
end;

procedure TLogViewer.UnsubscribeFromLog;
begin
  if FSubscribed then
  begin
    TLog.Instance.Unsubscribe(HandleLogEntry);
    FSubscribed := False;
  end;
end;

procedure TLogViewer.LoadFromFile(const AFileName: string);
var
  LStream: TFileStream;
begin
  LStream := TFileStream.Create(AFileName, fmOpenRead or fmShareDenyWrite);
  try
    LoadFromStream(LStream);
  finally
    LStream.Free;
  end;
end;

procedure TLogViewer.LoadFromStream(AStream: TStream);
var
  LReader: TStreamReader;
  LLine, LTimeStr, LLevelStr, LTag: string;
  LEntry: TLogEntry;
  LPos, LPos2: Integer;
  LLevel: TLogLevel;

  function ParseLevel(const AStr: string): TLogLevel;
  var
    LTrimmed: string;
  begin
    LTrimmed := Trim(AStr);
    for var LL := Low(TLogLevel) to High(TLogLevel) do
    begin
      if SameText(LTrimmed, LL.ToString) then
        Exit(LL);
    end;

    Result := llInfo;
  end;

begin
  BeginUpdate;
  try
    Clear;

    LReader := TStreamReader.Create(AStream, TEncoding.UTF8, True);
    try
      while not LReader.EndOfStream do
      begin
        LLine := LReader.ReadLine;
        if LLine = '' then
          Continue;

        // 형식: [yyyy-mm-dd hh:nn:ss.zzz] LEVEL [tag] message
        //   또는: [yyyy-mm-dd hh:nn:ss.zzz] LEVEL message (태그 없음)
        if (Length(LLine) < 26) or (LLine[1] <> '[') then
          Continue;

        LPos := Pos(']', LLine);
        if LPos < 2 then
          Continue;

        LTimeStr := Copy(LLine, 2, LPos - 2);

        // 타임스탬프 파싱
        try
          LEntry.Timestamp := EncodeDate(
            StrToInt(Copy(LTimeStr, 1, 4)),
            StrToInt(Copy(LTimeStr, 6, 2)),
            StrToInt(Copy(LTimeStr, 9, 2))
          ) + EncodeTime(
            StrToInt(Copy(LTimeStr, 12, 2)),
            StrToInt(Copy(LTimeStr, 15, 2)),
            StrToInt(Copy(LTimeStr, 18, 2)),
            StrToInt(Copy(LTimeStr, 21, 3))
          );
        except
          on E: Exception do
          begin
            ODS('[LogViewer] parse error: %s', [E.Message]);
            Continue;
          end;
        end;

        // '] ' 이후부터 레벨 파싱 (5자 + 공백)
        LPos := LPos + 2; // ']' 다음 공백 건너뜀
        LLevelStr := Copy(LLine, LPos, 5);
        LLevel := ParseLevel(LLevelStr);
        LEntry.Level := LLevel;

        LPos := LPos + 6; // 레벨(5자) + 공백

        // 태그 파싱: [tag] 형태인지 확인
        LTag := '';
        if (LPos <= Length(LLine)) and (LLine[LPos] = '[') then
        begin
          LPos2 := Pos(']', LLine, LPos);
          if LPos2 > LPos then
          begin
            LTag := Copy(LLine, LPos + 1, LPos2 - LPos - 1);
            LPos := LPos2 + 2; // '] ' 건너뜀
          end;
        end;

        LEntry.Tag := LTag;
        LEntry.Text := Copy(LLine, LPos, MaxInt);

        FLock.Enter;
        try
          FEntries.Add(LEntry);
        finally
          FLock.Leave;
        end;
      end;
    finally
      LReader.Free;
    end;

    FLock.Enter;
    try
      RebuildFilter;
    finally
      FLock.Leave;
    end;
  finally
    EndUpdate;
  end;
end;

procedure TLogViewer.SaveToFile(const AFileName: string);
var
  LStream: TFileStream;
begin
  LStream := TFileStream.Create(AFileName, fmCreate);
  try
    SaveToStream(LStream);
  finally
    LStream.Free;
  end;
end;

procedure TLogViewer.SaveToStream(AStream: TStream);
var
  LWriter: TStreamWriter;
  I, LIdx: Integer;
  LEntry: TLogEntry;
  LLine: string;
begin
  LWriter := TStreamWriter.Create(AStream, TEncoding.UTF8);
  try
    FLock.Enter;
    try
      for I := 0 to RowCount - 1 do
      begin
        LIdx := RowEntryIndex(MapIndex(I));
        LEntry := EntryAt(LIdx);

        // 고정 형식: [yyyy-mm-dd hh:nn:ss.zzz] LEVEL [tag] message
        LLine := Format('[%s] %-5s ', [
          FormatDateTime('yyyy-mm-dd hh:nn:ss.zzz', LEntry.Timestamp),
          LEntry.Level.ToString
        ]);
        if LEntry.Tag <> '' then
          LLine := LLine + '[' + LEntry.Tag + '] ';
        LLine := LLine + LEntry.Text;

        LWriter.WriteLine(LLine);
      end;
    finally
      FLock.Leave;
    end;
  finally
    LWriter.Free;
  end;
end;

procedure TLogViewer.ToggleBookmark(ANumber: Integer);
var
  LEntryIdx: Integer;
begin
  if (ANumber < 0) or (ANumber > 9) then
    Exit;

  FLock.Enter;
  try
    if (FSelStart < 0) or (FSelStart >= RowCount) then
      Exit;

    LEntryIdx := RowEntryIndex(MapIndex(FSelStart));

    if FBookmarks[ANumber] = LEntryIdx then
      FBookmarks[ANumber] := -1
    else
      FBookmarks[ANumber] := LEntryIdx;
  finally
    FLock.Leave;
  end;

  Invalidate;
end;

{ --- Private 메서드 --- }

procedure TLogViewer.DoAfterCreateWnd;
begin
  inherited;

  { 핸들이 없어 어림잡아 두었던 치수를 실제 클라이언트 크기로 다시 잰다. }
  CalcMetrics;
end;

procedure TLogViewer.MetricsChanged;
begin
  // 주의: 행 높이·글자 폭이 글꼴에서 나오므로 다시 재지 않으면 옛 값으로 그린다.
  CalcMetrics;

  inherited;
end;

procedure TLogViewer.CalcMetrics;
begin
  { 렌더(DrawRow/헤더, Font.Name·Font.Size 사용)와 동일한 D2D(DirectWrite) 엔진으로
    컬럼 폭·행 높이를 측정한다. GDI 측정은 한글 폭을 좁게, 라인 높이를 작게 재어
    컬럼 경계에서 텍스트가 넘치거나 잘리는 문제가 있었다. }
  var LD2D := TD2DCanvas.Create;
  LD2D.LiteralText := True;
  LD2D.PPI := CurrentPPI;   { 주의: 재는 배율과 그리는 배율을 맞춘다 — 갈리면 상자가 글자보다 작게 잡힌다 }
  try
    LD2D.SetFont(Font.Name, Font.Size);
    FLineHeight := Max(LD2D.TextHeight('Wg') + Sc(8), Sc(24));
    FCharWidth := LD2D.TextWidth('M');

    if FShowHeader then
      FHeaderHeight := Max(FLineHeight, Sc(24))
    else
      FHeaderHeight := 0;

    { 주의: <c>ClientHeight</c> 는 <b>핸들을 만든다</b>(TWinControl.GetClientRect → Handle).
      Parent 가 아직 없으면 그 자리에서 'has no parent window' 다 — 생성자가 글꼴을
      정하면서 CM_FONTCHANGED → MetricsChanged → 여기로 들어오므로, 코드로 짓는 길
      (AddControl<T>)에서는 <b>생성자가 통째로 죽었다</b>. .dfm 에서 드러나지 않았던
      까닭은 스트리밍 중에는 소유 폼이 csReading 이라 VCL 이 폼 핸들을 부모로 대신
      붙여 주기 때문이다(Vcl.WinControls.TWinControl.CreateWnd).
      핸들이 없으면 Height 로 어림하고, 핸들이 서면 DoAfterCreateWnd 가 다시 잰다. }
    var LClientH := Height;
    if HandleAllocated then
    begin
      LClientH := ClientHeight;
    end;

    if ((LClientH - FHeaderHeight) > 0) and (FLineHeight > 0) then
      FVisibleCount := (LClientH - FHeaderHeight) div FLineHeight
    else
      FVisibleCount := 1;

    if FShowBookmarks then
      FBookmarkWidth := Sc(BookmarkColWidth)
    else
      FBookmarkWidth := 0;

    FIndicatorWidth := 0;
    if FShowIndicator then
    begin
      { 주의: 목록은 생성자 뒷부분에서야 만들어진다 — 위 경로로 여기 들어오면 아직 nil 이다. }
      var LMaxNum := 0;
      if Assigned(FFilteredIndices) then
      begin
        LMaxNum := RowCount;
      end;

      if LMaxNum < 1 then
      begin
        LMaxNum := 1;
      end;

      FIndicatorWidth := LD2D.TextWidth(IntToStr(LMaxNum)) + Sc(12);
      if FIndicatorWidth < Sc(30) then
      begin
        FIndicatorWidth := Sc(30);
      end;

    end;

    FTimestampWidth := 0;
    if FShowTimestamp then
    begin
      { 주의: <b>실제 TimestampFormat 으로 재야 한다.</b> 고정 표본('00:00:00.000')으로 재면
        날짜를 포함한 서식('yyyy-mm-dd hh:nn:ss')에서 <b>컬럼이 좁아 잘린다</b>.
        가장 넓게 나오는 표본(12/30 23:59:59.999 — 두 자리 월/일, 모든 자리가 채워진 시각)으로
        재서 어떤 서식이든 들어가게 한다. }
      var LSample := FormatDateTime(FTimestampFormat,
        EncodeDate(2026, 12, 30) + EncodeTime(23, 59, 59, 999));

      FTimestampWidth := Max(
        LD2D.TextWidth(LSample),
        LD2D.TextWidth(SLangDef('log.header.timestamp', '시각'))) + Sc(ColPadding);
    end;

    FDateWidth := 0;
    if FShowDate then
    begin
      FDateWidth := Max(
        LD2D.TextWidth(FormatDateTime(FDateFormat, EncodeDate(2026, 12, 30))),
        LD2D.TextWidth(SLangDef('log.header.date', '날짜'))) + Sc(ColPadding);
    end;

    FLevelWidth := 0;
    if FShowLevel then
      FLevelWidth := LD2D.TextWidth('W') + Sc(LevelBadgePadH) * 2 + Sc(ColPadding) + Sc(4);

    { 머리글 단추가 들어갈 자리 }
    if FShowLevel and FShowHeaderFilters then
    begin
      FLevelWidth := Max(FLevelWidth, LD2D.TextWidth(SLangDef('log.header.level', '레벨')) + Sc(HeaderFilterButton) + Sc(ColPadding));
    end;

    FTagWidth := 0;
    var LTagChars := if FTagColumnChars > 0 then FTagColumnChars else if FVirtualMode then 12 else FMaxTagLen;
    if FShowTag and (LTagChars > 0) then
      FTagWidth := Max(
        (LTagChars + 1) * FCharWidth,
        LD2D.TextWidth(SLangDef('log.header.tag', '태그'))) + Sc(ColPadding);

    if (FTagWidth > 0) and FShowHeaderFilters then
    begin
      Inc(FTagWidth, Sc(HeaderFilterButton));
    end;

    FSourceWidth := 0;
    var LSourceChars := if FSourceColumnChars > 0 then FSourceColumnChars else if FVirtualMode then 12 else FMaxSourceLen;
    if FShowSource and (LSourceChars > 0) then
      FSourceWidth := Max(
        (LSourceChars + 1) * FCharWidth,
        LD2D.TextWidth(SLangDef('log.header.source', '출처'))) + Sc(ColPadding);

    if (FSourceWidth > 0) and FShowHeaderFilters then
    begin
      Inc(FSourceWidth, Sc(HeaderFilterButton));
    end;

    { 사용자가 정한 너비는 잰 값을 이긴다 }
    if FShowSource and (FColumnWidths[lcSource] > 0) then
    begin
      FSourceWidth := Max(Sc(MinColumnWidth), Sc(FColumnWidths[lcSource]));
    end;

    if FShowDate and (FColumnWidths[lcDate] > 0) then
    begin
      FDateWidth := Max(Sc(MinColumnWidth), Sc(FColumnWidths[lcDate]));
    end;

    if FShowTimestamp and (FColumnWidths[lcTimestamp] > 0) then
    begin
      FTimestampWidth := Max(Sc(MinColumnWidth), Sc(FColumnWidths[lcTimestamp]));
    end;

    if FShowLevel and (FColumnWidths[lcLevel] > 0) then
    begin
      FLevelWidth := Max(Sc(MinColumnWidth), Sc(FColumnWidths[lcLevel]));
    end;

    if FShowTag and (FColumnWidths[lcTag] > 0) then
    begin
      FTagWidth := Max(Sc(MinColumnWidth), Sc(FColumnWidths[lcTag]));
    end;

    FTextLeft := FBookmarkWidth + FIndicatorWidth + Sc(BarGap) + FDateWidth + FTimestampWidth + FLevelWidth + FSourceWidth +
      FTagWidth;

    UpdateWrapMetrics(LD2D, LClientH);
  finally
    LD2D.Free;
  end;
end;

procedure TLogViewer.ApplyLanguage;
begin
  { 팝업 메뉴 재생성 (언어 변경 반영) }
  Invalidate;
end;

// FSegCache 는 메인 스레드에서만 접근한다(Paint 의 GetSegments 와 경합 방지).
// 워커 스레드에서 무효화가 필요하면 TAsync.Post 로 메인 스레드에 위임할 것.
procedure TLogViewer.ClearSegCache;
begin
  FSegCache.Clear;

  { 굵은 조각은 폭이 달라 줄이 바뀌는 자리도 달라진다 }
  FWrapBlocks.Clear;
  FLock.Enter;
  try
    ClearRowHeights;
  finally
    FLock.Leave;
  end;
end;

function TLogViewer.GetHighlightRules: TLogHighlightRules;
begin
  Result := FHighlighter.Rules;
end;

procedure TLogViewer.SetHighlightRules(AValue: TLogHighlightRules);
begin
  FHighlighter.Rules.Assign(AValue);
end;

function TLogViewer.IsHighlightRulesStored: Boolean;
begin
  { 생성자와 같은 기본 규칙을 따로 만들어 견준다 — 하나라도 다르면 쓴다. }
  var LDefault := TLogHighlighter.Create(nil);
  try
    LDefault.AddDefaultRules(IsDarkTheme);
    var LRules := FHighlighter.Rules;
    if LRules.Count <> LDefault.Rules.Count then
    begin
      Exit(True);
    end;

    for var I := 0 to LRules.Count - 1 do
    begin
      var A := LRules[I];
      var B := LDefault.Rules[I];
      if (A.Pattern <> B.Pattern) or (A.DefaultKind <> B.DefaultKind) or (A.Color <> B.Color)
        or (A.BgColor <> B.BgColor) or (A.Bold <> B.Bold) or (A.Italic <> B.Italic)
        or (A.Enabled <> B.Enabled) then
      begin
        Exit(True);
      end;
    end;

    Result := False;
  finally
    LDefault.Free;
  end;
end;

function TLogViewer.IsTimestampFormatStored: Boolean;
begin
  Result := FTimestampFormat <> 'hh:nn:ss.zzz';
end;

function TLogViewer.IsFontStored: Boolean;
begin
  Result := not (SameText(Font.Name, SLang('system.font.mono')) and (Font.Size = 10) and (Font.Style = [])
    and (Font.Charset = DEFAULT_CHARSET) and (Font.Pitch = TFontPitch.fpDefault));
end;

procedure TLogViewer.DefineProperties(AFiler: TFiler);
begin
  inherited;

  AFiler.DefineProperty('NoHighlightRules', ReadNoHighlightRules, WriteNoHighlightRules,
    FHighlighter.Rules.Count = 0);
end;

procedure TLogViewer.ReadNoHighlightRules(AReader: TReader);
begin
  if AReader.ReadBoolean then
  begin
    FHighlighter.Rules.Clear;
  end;
end;

procedure TLogViewer.WriteNoHighlightRules(AWriter: TWriter);
begin
  AWriter.WriteBoolean(True);
end;

function TLogViewer.GetSegments(const AText: string): TArray<TLogSegment>;
begin
  if not FSegCache.TryGetValue(AText, Result) then
  begin
    Result := FHighlighter.Tokenize(AText);
    { 화면에 보이는 줄만 쓰는 캐시다: 긴 로그를 훑으면 줄마다 하나씩 끝없이 쌓였다(글 전체가 키라 메모리가 로그만큼
      한 번 더 든다). 한도를 넘으면 비우고 보이는 줄부터 다시 채운다. }
    if FSegCache.Count >= SegCacheLimit then
    begin
      FSegCache.Clear;
    end;

    FSegCache.AddOrSetValue(AText, Result);
  end;
end;

procedure TLogViewer.HighlighterChanged(Sender: TObject);
begin
  ClearSegCache;
  Invalidate;
end;

procedure TLogViewer.SetSyntaxHighlight(AValue: Boolean);
begin
  if FSyntaxHighlight = AValue then
  begin
    Exit;
  end;

  FSyntaxHighlight := AValue;
  ClearSegCache;
  Invalidate;
end;

function TLogViewer.DoMouseWheel(AShift: TShiftState; AWheelDelta: Integer; AMousePos: TPoint): Boolean;
var
  LDelta: Integer;
begin
  Result := True;

  if ssShift in AShift then
  begin
    { 줄을 바꾸면 옆으로 넘치는 것이 없다 }
    if FWordWrap then
    begin
      Exit;
    end;

    if AWheelDelta > 0 then
      Dec(FLeftOffset, FCharWidth * 3)
    else
      Inc(FLeftOffset, FCharWidth * 3);

    if FLeftOffset < 0 then
      FLeftOffset := 0;

    Invalidate;
    Exit;
  end;

  LDelta := 3;
  if AWheelDelta > 0 then
  begin
    if FWordWrap then
    begin
      ScrollByPixels(-LDelta * FLineHeight);
      SettleTop;
    end
    else
      SetTopIndex(FTopIndex - LDelta);

    if FNewestFirst then
    begin
      if (FTopIndex = 0) and (FTopOffset = 0) then
        FAutoScroll := True;
    end
    else
      FAutoScroll := False;
  end
  else
  begin
    if FWordWrap then
      ScrollByPixels(LDelta * FLineHeight)
    else
      SetTopIndex(FTopIndex + LDelta);

    if FNewestFirst then
      FAutoScroll := False
    else
    begin
      FLock.Enter;
      try
        if AtEnd then
          FAutoScroll := True;
      finally
        FLock.Leave;
      end;
    end;
  end;

  { 주의: 목록이 흐르면 커서 아래의 행이 바뀐다 — 마우스는 그대로라 MouseMove 가 오지 않으므로
    여기서 다시 잡지 않으면 강조가 엉뚱한 행에 남는다. }
  var LPt := ScreenToClient(AMousePos);
  if (LPt.X < ScrollBarHitLeft) and not (FShowHeader and (LPt.Y < FHeaderHeight)) then
  begin
    SetHotIndex(IndexAtY(LPt.Y));
  end;
end;


procedure TLogViewer.DoScrollTimer(Sender: TObject);
var
  LDir: Integer;
begin
  if not FMouseSelecting then
  begin
    TTimer(FScrollTimer).Enabled := False;
    Exit;
  end;

  LDir := TTimer(FScrollTimer).Tag;

  FLock.Enter;
  try
    if LDir < 0 then
    begin
      if FWordWrap then
      begin
        ScrollByPixels(-FLineHeight);
        SettleTop;
      end
      else
        SetTopIndex(FTopIndex - 1);

      FSelEnd := FTopIndex;
      FAutoScroll := False;
    end
    else
    if LDir > 0 then
    begin
      if FWordWrap then
      begin
        ScrollByPixels(FLineHeight);
        SettleTop;
      end
      else
        SetTopIndex(FTopIndex + 1);

      FSelEnd := LastShownRow(FTopIndex);
      if FSelEnd >= RowCount then
        FSelEnd := RowCount - 1;

      if AtEnd then
        FAutoScroll := True;
    end;
  finally
    FLock.Leave;
  end;

  Invalidate;
end;

procedure TLogViewer.DoUIUpdate;
begin
  Invalidate;
end;


function TLogViewer.EntryMatchesFilter(const AEntry: TLogEntry): Boolean;
begin
  if not (AEntry.Level in FFilterLevels) then
    Exit(False);

  if (FExcludedTags.Count > 0) and (FExcludedTags.IndexOf(AEntry.Tag) >= 0) then
  begin
    Exit(False);
  end;

  if (FExcludedSources.Count > 0) and (FExcludedSources.IndexOf(AEntry.Source) >= 0) then
  begin
    Exit(False);
  end;

  if (FFilterTagUpper <> '') and
     (Pos(FFilterTagUpper, UpperCase(AEntry.Tag)) = 0) then
    Exit(False);

  if (FFilterTextLower <> '') and
     (Pos(FFilterTextLower, LowerCase(AEntry.Text)) = 0) and
     (Pos(FFilterTextLower, LowerCase(AEntry.Tag)) = 0) then
    Exit(False);

  Result := True;
end;

procedure TLogViewer.FlushPending;
begin
  var LUIUpdate: Boolean;
  var LEntries: TArray<TLogEntry>;

  FLock.Enter;
  try
    LUIUpdate := FPendingUIUpdate;
    FPendingUIUpdate := False;
    LEntries := FPendingEntries.ToArray;
    FPendingEntries.Clear;
    // 표시를 여기서 내린다 — 이 뒤에 들어오는 항목은 새 예약을 만든다(놓치는 것이 없다).
    FPendingFlushPosted := False;
  finally
    FLock.Leave;
  end;

  if LUIUpdate then
  begin
    DoUIUpdate;
  end;

  // 주의: 핸들러가 이 뷰어를 해제할 수 있다 — 표식을 지역으로 잡아 두고 매번 확인한다.
  //   Self 의 필드(FAlive)를 다시 읽으면 해제된 메모리를 읽는다.
  var LAlive := FAlive;
  for var LEntry in LEntries do
  begin
    if not LAlive.Alive then
    begin
      Break;
    end;

    if Assigned(FOnEntryAdded) then
    begin
      FOnEntryAdded(Self, LEntry);
    end;
  end;
end;

function TLogViewer.FormatEntry(const AEntry: TLogEntry): string;
begin
Result := BuildString(
  procedure(LSB: TStringBuilder)
  begin
    if FShowDate and FShowTimestamp then
      LSB.Append('[').Append(FormatDateTime(FDateFormat, AEntry.Timestamp)).Append(' ')
        .Append(FormatDateTime(FTimestampFormat, AEntry.Timestamp)).Append('] ')
    else
    if FShowDate then
      LSB.Append('[').Append(FormatDateTime(FDateFormat, AEntry.Timestamp)).Append('] ')
    else
    if FShowTimestamp then
      LSB.Append('[').Append(FormatDateTime(FTimestampFormat, AEntry.Timestamp)).Append('] ');

    if FShowLevel then
      LSB.Append(Format('%-5s ', [AEntry.Level.ToString]));

    if FShowSource and (AEntry.Source <> '') then
      LSB.Append(AEntry.Source).Append(' ');

    if FShowTag and (AEntry.Tag <> '') then
      LSB.Append('[').Append(AEntry.Tag).Append('] ');

    LSB.Append(AEntry.Text);
  end);
end;
function TLogViewer.GetBookmarkNumber(AEntryIndex: Integer): Integer;
var
  I: Integer;
begin
  // 호출자가 Lock을 잡고 있음
  Result := -1;
  for I := 0 to 9 do
  begin
    if FBookmarks[I] = AEntryIndex then
      Exit(I);
  end;
end;

procedure TLogViewer.HandleLogEntry(const AEntry: TLogEntry);
var
  LNeedUIUpdate: Boolean;
begin
  LNeedUIUpdate := False;

  { 가상 모드에서는 항목을 들지 않는다 }
  if FVirtualMode then
    Exit;

  FLock.Enter;
  try
    FEntries.Add(AEntry);

    if Length(AEntry.Tag) > FMaxTagLen then
      FMaxTagLen := Length(AEntry.Tag);
    if Length(AEntry.Source) > FMaxSourceLen then
      FMaxSourceLen := Length(AEntry.Source);

    { 주의: 가지치기는 필터 목록을 통째로 다시 만든다 — 방금 넣은 항목도 거기 들어간다.
      그 뒤에 또 넣으면 그 줄이 화면에 두 번 나온다. }
    var LPruned := False;
    if (FMaxEntries > 0) and (FEntries.Count > FMaxEntries + FMaxEntries div 10) then
    begin
      var LBefore := FEntries.Count;
      PruneEntries;
      // 실제로 잘라 냈을 때만이다 — 그냥 돌아온 경우에는 필터 목록이 그대로다.
      LPruned := FEntries.Count <> LBefore;
    end;

    if EntryMatchesFilter(AEntry) then
    begin
      if not LPruned then
      begin
        FFilteredIndices.Add(FEntries.Count - 1);
      end;

      FTopDirty := True;

      if FUpdateCount = 0 then
      begin
        if FAutoScroll then
          ScrollToBottom;

        LNeedUIUpdate := True;
      end;
    end;
  finally
    FLock.Leave;
  end;

  if GetCurrentThreadId = MainThreadID then
  begin
    if LNeedUIUpdate then
      DoUIUpdate;

    if Assigned(FOnEntryAdded) then
      FOnEntryAdded(Self, AEntry);
  end
  else
  begin
    if LNeedUIUpdate or Assigned(FOnEntryAdded) then
    begin
      // 주의: 항목마다 메인 큐에 하나씩 넣지 않는다 — 초당 수천 건이면 큐가 넘쳐 메인 스레드가
      //   알림 처리만 하다 멈춘다. 알림은 버퍼에 쌓고, 예약은 「아직 안 돈 것이 없을 때」
      //   딱 하나만 한다. 쌓인 것은 FlushPending 이 순서대로 한꺼번에 처리한다.
      var LPost := False;
      FLock.Enter;
      try
        if LNeedUIUpdate then
        begin
          FPendingUIUpdate := True;
        end;

        if Assigned(FOnEntryAdded) then
        begin
          FPendingEntries.Add(AEntry);
        end;

        if not FPendingFlushPosted then
        begin
          FPendingFlushPosted := True;
          LPost := True;
        end;
      finally
        FLock.Leave;
      end;

      if LPost then
      begin
        { 주의: Self 가 아니라 <b>생존 표식</b>을 함께 넘긴다 — 이 뷰어가 이미 파괴됐으면
          PostAlive 가 실행을 건너뛴다. 예약한 것을 취소할 방법이 없으므로(ForceQueue 는
          대상이 없고 RemoveQueuedEvents 는 남의 큐까지 지운다) "실행돼도 아무것도
          만지지 않게" 하는 쪽으로 막는다. }
        TAsync.PostAlive(FAlive,
          procedure
          begin
            FlushPending;
          end
        );
      end;
    end;
  end;
end;

function TLogViewer.GetEntryCount: Integer;
begin
  FLock.Enter;
  try
    Result := if FVirtualMode then FVirtualCount else FEntries.Count;
  finally
    FLock.Leave;
  end;
end;

function TLogViewer.GetFilteredCount: Integer;
begin
  FLock.Enter;
  try
    Result := RowCount;
  finally
    FLock.Leave;
  end;
end;

function TLogViewer.HitTest(AX, AY: Integer; out ARow: Integer; out AColumn: TLogColumn): TLogHitArea;
begin
  ARow := -1;
  AColumn := lcMessage;

  if (AX < 0) or (AY < 0) or (AX >= ClientWidth) or (AY >= ClientHeight) then
  begin
    Exit(lhNone);
  end;

  if AX >= ScrollBarHitLeft then
  begin
    Exit(lhScrollBar);
  end;

  for var LColumn := Low(TLogColumn) to High(TLogColumn) do
  begin
    var LRect := HeaderColumnRect(LColumn);

    if (LRect.Right > LRect.Left) and (AX >= LRect.Left) and (AX < LRect.Right) then
    begin
      AColumn := LColumn;
      Break;
    end;
  end;

  if FShowHeader and (AY < FHeaderHeight) then
  begin
    Exit(lhHeader);
  end;

  FLock.Enter;
  try
    if FLineHeight <= 0 then
    begin
      Exit(lhNone);
    end;

    var LRow := RowAtY(AY);

    if (LRow < 0) or (LRow >= RowCount) then
    begin
      Exit(lhNone);
    end;

    ARow := LRow;
    Result := lhRow;
  finally
    FLock.Leave;
  end;
end;

function TLogViewer.IndexAtY(AY: Integer): Integer;
begin
  FLock.Enter;
  try
    if FLineHeight <= 0 then
      Exit(-1);   // 나눗셈 예외 방지

    Result := RowAtY(AY);
    if Result >= RowCount then
      Result := RowCount - 1;

    if Result < 0 then
      Result := -1;
  finally
    FLock.Leave;
  end;
end;

function TLogViewer.LinkAt(AIndex, AX, AY: Integer; out AText, AData: string): Boolean;
begin
  Result := False;
  AText := '';
  AData := '';

  { 강조가 꺼져 있으면 조각 자체가 만들어지지 않는다 — 링크도 없다. }
  if not FSyntaxHighlight or not Assigned(FOnLinkClick) then
  begin
    Exit;
  end;

  if (AIndex < 0) or (AIndex >= RowCount) then
  begin
    Exit;
  end;

  var LEntry := RowEntry(MapIndex(AIndex));
  var LD2D := TD2DCanvas.Create;
  LD2D.LiteralText := True;
  LD2D.PPI := CurrentPPI;   { 주의: 재는 배율과 그리는 배율을 맞춘다 — 갈리면 상자가 글자보다 작게 잡힌다 }
  try
    if FWordWrap then
    begin
      LD2D.SetFont(Font.Name, Font.Size);
      var LBlock := WrapBlock(LEntry.Text);
      var LInside, LTrailing: Boolean;
      var LAt := WrapLayout(LBlock, False).HitTestPoint(AX - FTextLeft - Sc(ColTextPad),
        AY - MessageTop(LD2D, RowTop(AIndex)), LInside, LTrailing);
      if LInside then
      begin
        LAt := LBlock.TextPos(LAt);
        for var I := 0 to High(LBlock.Segments) do
        begin
          if LBlock.Segments[I].IsLink and (LAt >= LBlock.Starts[I]) and
             (LAt < LBlock.Starts[I] + Length(LBlock.Segments[I].Text)) then
          begin
            AText := LBlock.Segments[I].Text;
            AData := LBlock.Segments[I].LinkData;
            Exit(True);
          end;
        end;
      end;

      Exit;
    end;

    { 페인트와 <b>같은 폰트 설정</b>으로 재야 폭이 일치한다(본문은 0.9배). }
    var LMsgSize := Font.Size * 0.9;
    var LSegX := FTextLeft + Sc(ColTextPad);

    for var LSeg in GetSegments(LEntry.Text) do
    begin
      LD2D.SetFont(Font.Name, LMsgSize, LSeg.Bold, LSeg.Italic);
      var LSegW := LD2D.TextWidth(LSeg.Text);

      if LSeg.IsLink and (AX >= LSegX) and (AX < LSegX + LSegW) then
      begin
        AText := LSeg.Text;
        AData := LSeg.LinkData;

        Exit(True);
      end;

      Inc(LSegX, LSegW);
    end;
  finally
    LD2D.Free;
  end;
end;

function TLogViewer.JumpToEntryIndex(AEntryIndex: Integer): Boolean;
var
  I: Integer;
begin
  Result := False;

  if FVirtualMode then
  begin
    if (AEntryIndex < 0) or (AEntryIndex >= FVirtualCount) then
      Exit;

    var LRow := MapIndex(AEntryIndex);
    FSelStart := LRow;
    FSelEnd := LRow;
    CenterRow(LRow);
    Invalidate;
    Exit(True);
  end;

  for I := 0 to RowCount - 1 do
  begin
    if RowEntryIndex(I) = AEntryIndex then
    begin
      var LVis := MapIndex(I);   // 필터-위치 → 시각 인덱스(NewestFirst 시 역순 보정)
      FSelStart := LVis;
      FSelEnd := LVis;
      CenterRow(LVis);
      Invalidate;
      Exit(True);
    end;
  end;
end;

function TLogViewer.RowCount: Integer;
begin
  if FVirtualMode then
    Result := FVirtualCount
  else
  if Assigned(FFilteredIndices) then
    Result := FFilteredIndices.Count
  else
    Result := 0;
end;

function TLogViewer.RowEntryIndex(ADataIndex: Integer): Integer;
begin
  if FVirtualMode then
    Result := ADataIndex
  else
    Result := FFilteredIndices[ADataIndex];
end;

function TLogViewer.RowOfEntryIndex(AEntryIndex: Integer): Integer;
begin
  if not FVirtualMode then
    Exit(FFilteredIndices.IndexOf(AEntryIndex));

  Result := if (AEntryIndex >= 0) and (AEntryIndex < FVirtualCount) then AEntryIndex else -1;
end;

function TLogViewer.EntryAt(AEntryIndex: Integer): TLogEntry;
begin
  if not FVirtualMode then
    Exit(FEntries[AEntryIndex]);

  Result := Default(TLogEntry);
  if Assigned(FOnGetEntry) and (AEntryIndex >= 0) and (AEntryIndex < FVirtualCount) then
    FOnGetEntry(Self, AEntryIndex, Result);
end;

function TLogViewer.RowEntry(ADataIndex: Integer): TLogEntry;
begin
  Result := EntryAt(RowEntryIndex(ADataIndex));
end;

procedure TLogViewer.SetVirtualMode(AValue: Boolean);
begin
  if FVirtualMode = AValue then
    Exit;

  Clear;
  FVirtualMode := AValue;
  FVirtualCount := 0;
  CalcMetrics;
  Invalidate;
end;

procedure TLogViewer.SetVirtualCount(AValue: Integer);
begin
  if AValue < 0 then
    AValue := 0;
  if (not FVirtualMode) or (AValue = FVirtualCount) then
    Exit;

  var LAdded := AValue - FVirtualCount;
  FVirtualCount := AValue;

  { 끝(최신)에 붙었다. 최신이 위면 보이는 줄이 그만큼 밀리니, 따라가지 않을 때는 같은 줄을 보고 있게 당긴다 }
  if (LAdded > 0) and FNewestFirst then
  begin
    if FSelStart >= 0 then
      Inc(FSelStart, LAdded);
    if FSelEnd >= 0 then
      Inc(FSelEnd, LAdded);
    if FSearchIndex >= 0 then
      Inc(FSearchIndex, LAdded);
    if not FAutoScroll then
      Inc(FTopIndex, LAdded);
  end;

  if FSelStart >= FVirtualCount then
    FSelStart := FVirtualCount - 1;
  if FSelEnd >= FVirtualCount then
    FSelEnd := FVirtualCount - 1;
  if FSearchIndex >= FVirtualCount then
    FSearchIndex := -1;

  if LAdded < 0 then
    ClearRowHeights;

  if FAutoScroll and (LAdded > 0) then
    ScrollToBottom
  else
    ClampTop;

  if FShowIndicator then
    CalcMetrics;
  if FUpdateCount = 0 then
    Invalidate;
end;

procedure TLogViewer.VirtualReset(ACount: Integer);
begin
  if not FVirtualMode then
    Exit;

  FVirtualCount := Max(0, ACount);
  FSelStart := -1;
  FSelEnd := -1;
  FSearchIndex := -1;
  FHotIndex := -1;
  for var I := 0 to 9 do
    FBookmarks[I] := -1;
  FTopIndex := 0;
  FTopOffset := 0;
  FEndPending := False;
  ClearRowHeights;
  if FAutoScroll then
    ScrollToBottom;
  ClearSegCache;
  if FShowIndicator then
    CalcMetrics;
  Invalidate;
  if Assigned(FOnSelectionChanged) then
    FOnSelectionChanged(Self);
end;

procedure TLogViewer.VirtualRemoved(ACount: Integer);
begin
  if (not FVirtualMode) or (ACount <= 0) then
    Exit;

  ACount := Min(ACount, FVirtualCount);
  Dec(FVirtualCount, ACount);

  { 북마크는 항목 번호다: 같은 항목을 가리키게 당기고, 빠진 항목의 것은 푼다 }
  for var I := 0 to 9 do
    if FBookmarks[I] >= 0 then
      FBookmarks[I] := if FBookmarks[I] >= ACount then FBookmarks[I] - ACount else -1;

  { 선택·스크롤은 화면 줄이다. 최신이 위면 오래된 줄은 아래 끝에서 빠지니 그대로고, 아니면 위에서 빠진 만큼 당긴다 }
  if not FNewestFirst then
  begin
    if (FSelStart >= 0) or (FSelEnd >= 0) then
    begin
      var LFirst := Min(FSelStart, FSelEnd) - ACount;
      var LLast := Max(FSelStart, FSelEnd) - ACount;
      if LLast < 0 then
      begin
        FSelStart := -1;
        FSelEnd := -1;
      end
      else
      begin
        var LForward := FSelStart <= FSelEnd;
        LFirst := Max(0, LFirst);
        FSelStart := if LForward then LFirst else LLast;
        FSelEnd := if LForward then LLast else LFirst;
      end;
    end;

    FSearchIndex := if FSearchIndex >= ACount then FSearchIndex - ACount else -1;
    if FTopIndex < ACount then
      FTopOffset := 0;
    FTopIndex := Max(0, FTopIndex - ACount);
  end;

  ClearRowHeights;

  if FSelStart >= FVirtualCount then
    FSelStart := FVirtualCount - 1;
  if FSelEnd >= FVirtualCount then
    FSelEnd := FVirtualCount - 1;
  if FSearchIndex >= FVirtualCount then
    FSearchIndex := -1;

  ClampTop;
  Invalidate;
end;

procedure TLogViewer.SetTagColumnChars(AValue: Integer);
begin
  AValue := Max(0, AValue);
  if FTagColumnChars <> AValue then
  begin
    FTagColumnChars := AValue;
    CalcMetrics;
    Invalidate;
  end;
end;

procedure TLogViewer.SetSourceColumnChars(AValue: Integer);
begin
  AValue := Max(0, AValue);
  if FSourceColumnChars <> AValue then
  begin
    FSourceColumnChars := AValue;
    CalcMetrics;
    Invalidate;
  end;
end;

function TLogViewer.MapIndex(AVisualIdx: Integer): Integer;
begin
  // 호출자가 Lock을 관리함
  if FNewestFirst then
    Result := RowCount - 1 - AVisualIdx
  else
    Result := AVisualIdx;
end;

procedure TLogViewer.KeyDown(var AKey: Word; AShift: TShiftState);
begin
  case AKey of
  Ord('0')..Ord('9'):
    begin
      if (ssCtrl in AShift) and (ssShift in AShift) then
      begin
        ToggleBookmark(AKey - Ord('0'));
        AKey := 0;
      end
      else
      if (ssCtrl in AShift) and not (ssShift in AShift) then
      begin
        GotoBookmark(AKey - Ord('0'));
        AKey := 0;
      end;
    end;
  Ord('C'):
    begin
      if ssCtrl in AShift then
      begin
        CopySelected;
        AKey := 0;
      end;
    end;
  Ord('A'):
    begin
      if ssCtrl in AShift then
      begin
        FLock.Enter;
        try
          if RowCount > 0 then
          begin
            FSelStart := 0;
            FSelEnd := RowCount - 1;
          end;
        finally
          FLock.Leave;
        end;
        Invalidate;
        AKey := 0;
      end;
    end;
  VK_F2:
    begin
      if ssShift in AShift then
        GotoPrevBookmark
      else
        GotoNextBookmark;

      AKey := 0;
    end;
  VK_F3:
    begin
      if FSearchText <> '' then
      begin
        if ssShift in AShift then
          FindPrevious(FSearchText)
        else
          FindNext(FSearchText);
      end;
      AKey := 0;
    end;
  VK_HOME:
    begin
      if ssCtrl in AShift then
      begin
        SetTopIndex(0);
        FSelStart := 0;
        FSelEnd := 0;
        FAutoScroll := False;
        Invalidate;
      end;
      AKey := 0;
    end;
  VK_END:
    begin
      if ssCtrl in AShift then
      begin
        FLock.Enter;
        try
          ScrollToBottom;
          if RowCount > 0 then
          begin
            FSelStart := RowCount - 1;
            FSelEnd := FSelStart;
          end;
        finally
          FLock.Leave;
        end;
        FAutoScroll := True;
        Invalidate;
      end;
      AKey := 0;
    end;
  VK_UP:
    begin
      FLock.Enter;
      try
        { 화면보다 긴 줄은 먼저 그 안을 거슬러 오른다 }
        SettleTop;
        if FWordWrap and (FSelStart >= 0) and (FSelStart = FTopIndex) and (FTopOffset > 0) and
           (RowHeight(FSelStart) > FViewHeight) then
          ScrollByPixels(-FLineHeight)
        else
        if FSelStart > 0 then
        begin
          Dec(FSelStart);
          FSelEnd := FSelStart;
          if FWordWrap then
            ShowRow(FSelStart)
          else
          if FSelStart < FTopIndex then
            SetTopIndex(FSelStart);
        end;
      finally
        FLock.Leave;
      end;
      FAutoScroll := False;
      Invalidate;
      AKey := 0;
    end;
  VK_DOWN:
    begin
      FLock.Enter;
      try
        { 화면보다 긴 줄은 끝까지 훑고 나서 다음 줄로 간다 }
        SettleTop;
        var LTall := False;
        if FWordWrap and (FSelStart >= FTopIndex) and (FSelStart < RowCount) and (RowHeight(FSelStart) > FViewHeight) then
        begin
          var LSelTop := RowTop(FSelStart);
          LTall := (LSelTop < FHeaderHeight + FViewHeight) and
            (LSelTop + RowHeight(FSelStart) > FHeaderHeight + FViewHeight);
        end;

        if LTall then
          ScrollByPixels(FLineHeight)
        else
        if FSelStart < RowCount - 1 then
        begin
          Inc(FSelStart);
          FSelEnd := FSelStart;
          if FWordWrap then
            ShowRow(FSelStart)
          else
          if FSelStart >= FTopIndex + FVisibleCount then
            SetTopIndex(FSelStart - FVisibleCount + 1);
        end;
        if (FSelStart >= RowCount - 1) and (not FWordWrap or AtEnd) then
          FAutoScroll := True;
      finally
        FLock.Leave;
      end;
      Invalidate;
      AKey := 0;
    end;
  VK_PRIOR:
    begin
      { 줄을 바꿀 때는 한 줄을 겹쳐, 잘려 보이던 줄을 다음 화면에서 읽는다 }
      if FWordWrap then
        ScrollByPixels(-Max(FLineHeight, FViewHeight - FWrapPitch))
      else
        SetTopIndex(FTopIndex - FVisibleCount);
      FAutoScroll := False;
      AKey := 0;
    end;
  VK_NEXT:
    begin
      if FWordWrap then
        ScrollByPixels(Max(FLineHeight, FViewHeight - FWrapPitch))
      else
        SetTopIndex(FTopIndex + FVisibleCount);
      FLock.Enter;
      try
        if AtEnd then
          FAutoScroll := True;
      finally
        FLock.Leave;
      end;
      AKey := 0;
    end;
  end;

  inherited;
end;

procedure TLogViewer.MouseDown(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer);
var
  LIdx: Integer;
  LThumbRect: TRect;
  LNewTop, LMaxIdx, LCount, LView, LPos: Integer;
begin
  inherited;

  if not Focused then
  begin
    try
      SetFocus;
    except
      on EInvalidOperation do;
    end;
  end;

  { 오른쪽 단추: 누른 줄이 선택 밖이면 그 줄을 고른다(안이면 그대로) — 문맥 메뉴가 누른 줄을 두고 나온다 }
  if AButton = mbRight then
  begin
    var LRow: Integer;
    var LColumn: TLogColumn;

    if HitTest(AX, AY, LRow, LColumn) = lhRow then
    begin
      var LFirst := Min(FSelStart, FSelEnd);
      var LLast := Max(FSelStart, FSelEnd);

      if (FSelStart < 0) or (FSelEnd < 0) or (LRow < LFirst) or (LRow > LLast) then
      begin
        FSelStart := LRow;
        FSelEnd := LRow;
        Invalidate;

        if Assigned(FOnSelectionChanged) then
        begin
          FOnSelectionChanged(Self);
        end;
      end;
    end;

    Exit;
  end;

  if AButton <> mbLeft then
    Exit;

  { 머리글 }
  if FShowHeader and (AY < FHeaderHeight) and (AX < ScrollBarHitLeft) then
  begin
    { 열 경계: 끌면 너비, 두 번 누르면 내용에 맞춤. 필터 단추보다 먼저다(경계 양쪽 몇 px 뿐이라 단추는 남는다). }
    var LEdge: TLogColumn;
    if HeaderEdgeAt(AX, LEdge) then
    begin
      if ssDouble in AShift then
      begin
        SetColumnWidth(LEdge, 0);
        if Assigned(FOnColumnResized) then
        begin
          FOnColumnResized(Self, LEdge);
        end;
      end
      else
      begin
        FColumnDragging := True;
        FDragColumn := LEdge;
        FDragStartX := AX;
        FDragStartWidth := HeaderColumnRect(LEdge).Width;
        MouseCapture := True;
      end;

      Exit;
    end;

    HeaderPress(AX);
    Exit;
  end;

  // 스크롤바 영역 클릭 처리
  if AX >= ScrollBarHitLeft then
  begin
    LThumbRect := ScrollBarThumbRect;

    // 썸 드래그 시작
    if (LThumbRect.Bottom > LThumbRect.Top) and PtInRect(LThumbRect, Point(AX, AY)) then
    begin
      FScrollDragging := True;
      FScrollDragOffset := AY - LThumbRect.Top;
      MouseCapture := True;
      Exit;
    end;

    // 트랙 빈 영역 클릭 → 해당 위치로 이동 후 드래그 모드
    FLock.Enter;
    try
      ScrollMetrics(LCount, LView, LPos);
      LMaxIdx := LCount - LView;
      if LMaxIdx > 0 then
      begin
        LNewTop := MulDiv(AY, LMaxIdx, ClientHeight);
        SetScrollPos(LNewTop);
        FAutoScroll := AtEnd;
      end;
    finally
      FLock.Leave;
    end;

    LThumbRect := ScrollBarThumbRect;
    if LThumbRect.Bottom > LThumbRect.Top then
    begin
      FScrollDragging := True;
      FScrollDragOffset := (LThumbRect.Bottom - LThumbRect.Top) div 2;
      MouseCapture := True;
    end;

    Invalidate;
    Exit;
  end;

  // 헤더 영역 클릭 무시
  if FShowHeader and (AY < FHeaderHeight) then
    Exit;

  // 로그 영역 클릭
  LIdx := IndexAtY(AY);

  { 주의: 링크가 선택보다 우선한다 — 같은 행을 공유하므로 링크를 누르려다 선택만 바뀌면 곤란하다
    (삭제 버튼이 선택보다 우선하는 Vcl.ListBox 와 같은 규칙). }
  if LIdx >= 0 then
  begin
    var LLinkText: string;
    var LLinkData: string;
    if LinkAt(LIdx, AX, AY, LLinkText, LLinkData) then
    begin
      FOnLinkClick(Self, LIdx, LLinkText, LLinkData);

      Exit;
    end;
  end;

  if LIdx >= 0 then
  begin
    if ssShift in AShift then
      FSelEnd := LIdx
    else
    begin
      FSelStart := LIdx;
      FSelEnd := LIdx;
    end;

    FMouseSelecting := True;
    MouseCapture := True;
    Invalidate;
    if Assigned(FOnSelectionChanged) then
      FOnSelectionChanged(Self);
  end;
end;

procedure TLogViewer.SetHotIndex(AValue: Integer);
begin
  if FHotIndex <> AValue then
  begin
    FHotIndex := AValue;
    Invalidate;
  end;
end;

procedure TLogViewer.CMMouseLeave(var AMsg: TMessage);
begin
  inherited;

  { 나간 뒤에도 강조가 남으면 「저 행에 마우스가 있다」는 거짓 신호가 된다. }
  SetHotIndex(-1);
end;

procedure TLogViewer.MouseMove(AShift: TShiftState; AX, AY: Integer);
var
  LIdx: Integer;
  LNewTop, LMaxIdx, LCount, LView, LPos: Integer;
begin
  inherited;

  if FColumnDragging then
  begin
    var LDragged := Max(Sc(MinColumnWidth), FDragStartWidth + AX - FDragStartX);
    SetColumnWidth(FDragColumn, Max(1, MulDiv(LDragged, 96, CurrentPPI)));
    Exit;
  end;

  { 스크롤바 띠 호버 — 공용 규격의 2단계(트랙+화살표) 전환 조건 }
  var LOnBar := AX >= ScrollBarHitLeft;
  if LOnBar <> FScrollHover then
  begin
    FScrollHover := LOnBar;
    Invalidate;
  end;

  { 로그 행 호버 — 눌리면 선택될 행을 미리 보여 준다. 스크롤바 띠·머리글 위,
    그리고 썸을 끄는 동안에는 가리키는 행이 없다. }
  var LHotRow := -1;
  if (not LOnBar) and (not FScrollDragging) and
     not (FShowHeader and (AY < FHeaderHeight)) then
  begin
    LHotRow := IndexAtY(AY);
  end;

  SetHotIndex(LHotRow);

  // 스크롤바 썸 드래그
  if FScrollDragging then
  begin
    FLock.Enter;
    try
      ScrollMetrics(LCount, LView, LPos);
      LMaxIdx := LCount - LView;
      if LMaxIdx > 0 then
      begin
        { 엄지의 실제 길이로 나눠야 끝까지 간다 }
        var LTravel := Max(1, ClientHeight - ScrollBarThumbRect.Height);
        LNewTop := MulDiv(AY - FScrollDragOffset, LMaxIdx, LTravel);
        if LNewTop < 0 then
          LNewTop := 0;
        if LNewTop > LMaxIdx then
          LNewTop := LMaxIdx;
        SetScrollPos(LNewTop);
        FAutoScroll := AtEnd;
      end;

      ScrollHintShow(FTopIndex);
    finally
      FLock.Leave;
    end;

    Invalidate;
    Exit;
  end;

  // 로그 영역 텍스트 선택
  if not FMouseSelecting then
    Exit;

  if AY < FHeaderHeight then
    TTimer(FScrollTimer).Tag := -1
  else
  if AY >= ClientHeight then
    TTimer(FScrollTimer).Tag := 1
  else
    TTimer(FScrollTimer).Tag := 0;

  TTimer(FScrollTimer).Enabled := (TTimer(FScrollTimer).Tag <> 0);

  LIdx := IndexAtY(AY);
  if LIdx < 0 then
    LIdx := 0;

  if LIdx <> FSelEnd then
  begin
    FSelEnd := LIdx;
    Invalidate;
  end;
end;

procedure TLogViewer.MouseUp(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer);
begin
  inherited;

  if AButton = mbLeft then
  begin
    if FColumnDragging then
    begin
      FColumnDragging := False;
      MouseCapture := False;
      if Assigned(FOnColumnResized) then
      begin
        FOnColumnResized(Self, FDragColumn);
      end;
    end;

    if FScrollDragging then
    begin
      FScrollDragging := False;
      MouseCapture := False;
      ScrollHintHide;
      Invalidate;
    end;

    if FMouseSelecting then
    begin
      FMouseSelecting := False;
      MouseCapture := False;
      TTimer(FScrollTimer).Enabled := False;
    end;
  end;
end;

function TLogViewer.UsesStyleFont: Boolean;
begin
  { 글자마다 크기·굵기·글꼴을 따로 정하는 그림이다 — 글꼴 덮어쓰기를 받으면 모두 같아진다 }
  Result := False;
end;

procedure TLogViewer.DoPaintD2D(ACanvas: TD2DCanvas);
begin
  CalcMetrics;

  PaintD2D;
end;

procedure TLogViewer.PaintD2D;
var
  I, LY, LFilteredIdx: Integer;
  LD: TD2DCanvas;
begin
  LD := D2D;
  LD.SetFont(Font.Name, Font.Size);

  { 콘텐츠 배경 box — 미지정 시 기존 Theme('bg') = 회귀 0. ResolvedStyle 은 라인 루프
    밖에서 1회만 호출(핫패스). 헤더/라인 렌더는 기존 Theme 그대로 — 무변경. }
  var LStyle := ResolvedStyle(ssNormal);
  var LBgCol: TColor;
  if ResolveStyleColor(LStyle.Bg, STYLE_TRANSPARENT, LBgCol) then
  begin
    LD.FillRect(ClientRect, LBgCol);
  end
  else
  begin
    LD.Clear(Theme('bg'));
  end;

  FLock.Enter;
  try
    { 헤더 — Vcl.Grid 헤더와 동일한 스타일 }
    if FShowHeader then
    begin
      var LHdrBg: TColor := $333333;
      var LHdrFont: TColor := $CCCCCC;
      var LHdrLine: TColor := $444444;
      if not IsDarkTheme then
      begin
        LHdrBg := $F0F0F0;
        LHdrFont := $333333;
        LHdrLine := $CCCCCC;
      end;

      LD.FillRect(Rect(0, 0, ScrollBarLeft, FHeaderHeight), LHdrBg);
      LD.DrawHLine(0, ScrollBarLeft, FHeaderHeight - 1, LHdrLine);

      LD.SetFont(Font.Name, Font.Size);
      var LX := FBookmarkWidth + FIndicatorWidth + Sc(BarGap);
      var LHdrY := (FHeaderHeight - LD.TextHeight('W')) div 2;

      { 인디케이터 구분선 }
      if FShowIndicator then
        LD.DrawVLine(FBookmarkWidth + FIndicatorWidth - 1, 0, FHeaderHeight, LHdrLine);

      if FShowDate then
      begin
        LD.DrawText(SLangDef('log.header.date', '날짜'), LX + Sc(ColTextPad), LHdrY, LHdrFont);
        Inc(LX, FDateWidth);
        LD.DrawVLine(LX - 1, 0, FHeaderHeight, LHdrLine);
      end;

      if FShowTimestamp then
      begin
        LD.DrawText(SLangDef('log.header.timestamp', '시각'), LX + Sc(ColTextPad), LHdrY, LHdrFont);
        Inc(LX, FTimestampWidth);
        LD.DrawVLine(LX - 1, 0, FHeaderHeight, LHdrLine);
      end;

      if FShowLevel then
      begin
        var LLvlText := SLangDef('log.header.level', '레벨');
        var LLvlTW := LD.TextWidth(LLvlText);
        if FShowHeaderFilters then
        begin
          LD.DrawText(LLvlText, LX + Sc(ColTextPad), LHdrY, LHdrFont);
          PaintHeaderFilterButton(LD, lcLevel, LHdrFont);
        end
        else
        begin
          LD.DrawText(LLvlText, LX + (FLevelWidth - LLvlTW) div 2, LHdrY, LHdrFont);
        end;
        Inc(LX, FLevelWidth);
        LD.DrawVLine(LX - 1, 0, FHeaderHeight, LHdrLine);
      end;

      if FShowSource then
      begin
        LD.DrawText(SLangDef('log.header.source', '출처'), LX + Sc(ColTextPad), LHdrY, LHdrFont);
        if FShowHeaderFilters and (FSourceWidth > 0) then
        begin
          PaintHeaderFilterButton(LD, lcSource, LHdrFont);
        end;

        Inc(LX, FSourceWidth);
        LD.DrawVLine(LX - 1, 0, FHeaderHeight, LHdrLine);
      end;

      if FShowTag then
      begin
        LD.DrawText(SLangDef('log.header.tag', '태그'), LX + Sc(ColTextPad), LHdrY, LHdrFont);
        if FShowHeaderFilters and (FTagWidth > 0) then
        begin
          PaintHeaderFilterButton(LD, lcTag, LHdrFont);
        end;

        Inc(LX, FTagWidth);
        LD.DrawVLine(LX - 1, 0, FHeaderHeight, LHdrLine);
      end;

      LD.DrawText(SLangDef('log.header.message', '메시지'), LX + Sc(ColTextPad), LHdrY, LHdrFont);
    end;

    if RowCount = 0 then
    begin
      PaintScrollBarD2D(LD);
      Exit;
    end;

    { 가상 모드의 항목은 앱이 알리지 않고 바꿀 수 있다 — 그릴 때마다 다시 잰다 }
    if FWordWrap and FVirtualMode then
    begin
      ClearRowHeights;
    end;

    SettleTop;

    if (not FWordWrap) and FVirtualMode and Assigned(FOnPrepareRange) then
    begin
      var LFirstRow := MapIndex(FTopIndex);
      var LLastRow := MapIndex(Min(RowCount - 1, FTopIndex + FVisibleCount));
      FOnPrepareRange(Self, Min(LFirstRow, LLastRow), Max(LFirstRow, LLastRow));
    end;

    { 행 렌더링 }
    var LRowEnds: TArray<Integer> := nil;
    if FWordWrap then
    begin
      { 맨 위 줄은 앞이 가려져 있을 수 있다 — 머리글을 덮지 않게 자른다 }
      LD.PushClip(TRectF.Create(0, FHeaderHeight, ClientWidth, ClientHeight));
      try
        LY := FHeaderHeight - FTopOffset;
        LFilteredIdx := FTopIndex;
        while (LFilteredIdx < RowCount) and (LY < ClientHeight) do
        begin
          Inc(LY, PaintLineD2D(LD, LFilteredIdx, LY));
          LRowEnds := LRowEnds + [LY];
          Inc(LFilteredIdx);
        end;
      finally
        LD.PopClip;
      end;
    end
    else
    for I := 0 to FVisibleCount do
    begin
      LFilteredIdx := FTopIndex + I;
      if LFilteredIdx >= RowCount then
        Break;

      LY := FHeaderHeight + I * FLineHeight;
      PaintLineD2D(LD, LFilteredIdx, LY);
    end;

    { 그리드 라인 }
    if FShowGridHLines or FShowGridVLines then
    begin
      var LGridLineColor: TColor;
      if IsDarkTheme then LGridLineColor := $333333
      else
      begin
        LGridLineColor := $CCCCCC;
      end;

      var LSbLeft := ScrollBarLeft;

      if FShowGridHLines and FWordWrap then
      begin
        for var LRowEnd in LRowEnds do
        begin
          LD.DrawHLine(0, LSbLeft, LRowEnd - 1, LGridLineColor, 0.5);
        end;
      end
      else
      if FShowGridHLines then
      begin
        for I := 0 to FVisibleCount do
        begin
          LY := FHeaderHeight + (I + 1) * FLineHeight - 1;
          LD.DrawHLine(0, LSbLeft, LY, LGridLineColor, 0.5);
        end;
      end;

      if FShowGridVLines then
      begin
        var LX := FBookmarkWidth + Sc(BarGap);
        if FShowDate then
        begin
          LD.DrawVLine(LX + FDateWidth - 1, FHeaderHeight, ClientHeight, LGridLineColor, 0.5);
          Inc(LX, FDateWidth);
        end;

        if FShowTimestamp then
        begin
          LD.DrawVLine(LX + FTimestampWidth - 1, FHeaderHeight, ClientHeight, LGridLineColor, 0.5);
          Inc(LX, FTimestampWidth);
        end;
        if FShowLevel then
        begin
          LD.DrawVLine(LX + FLevelWidth - 1, FHeaderHeight, ClientHeight, LGridLineColor, 0.5);
          Inc(LX, FLevelWidth);
        end;
        if FShowSource then
        begin
          LD.DrawVLine(LX + FSourceWidth - 1, FHeaderHeight, ClientHeight, LGridLineColor, 0.5);
          Inc(LX, FSourceWidth);
        end;
        if FShowTag then
          LD.DrawVLine(LX + FTagWidth - 1, FHeaderHeight, ClientHeight, LGridLineColor, 0.5);
      end;
    end;

    PaintScrollBarD2D(LD);
  finally
    FLock.Leave;
  end;
end;

function TLogViewer.PaintLineD2D(AD2D: TD2DCanvas; AFilteredIdx, AY: Integer): Integer;
var
  LEntryIdx: Integer;
  LEntry: TLogEntry;
  LRect: TRect;
  LX: Integer;
  LIsSelected, LIsSearchHit: Boolean;
  LSelMin, LSelMax: Integer;
  LLevelColor: TColor;
  LText: string;
  LDataIdx: Integer;
begin
  LDataIdx := MapIndex(AFilteredIdx);
  LEntryIdx := RowEntryIndex(LDataIdx);
  LEntry := EntryAt(LEntryIdx);
  LLevelColor := LogLevelColor(LEntry.Level);

  Result := FLineHeight;
  var LBlock: TWrapBlock := nil;
  if FWordWrap then
  begin
    LBlock := WrapBlock(LEntry.Text);
    Result := FLineHeight + (LBlock.LineCount - 1) * FWrapPitch;
    FRowHeights.AddOrSetValue(LDataIdx, Result);
  end;

  if FSelStart <= FSelEnd then begin LSelMin := FSelStart; LSelMax := FSelEnd; end
  else begin LSelMin := FSelEnd; LSelMax := FSelStart; end;
  LIsSelected := (AFilteredIdx >= LSelMin) and (AFilteredIdx <= LSelMax)
    and (FSelStart >= 0) and (FSelEnd >= 0);
  LIsSearchHit := (AFilteredIdx = FSearchIndex) and (FSearchText <> '');

  { 행 배경 — 선택/검색 하이라이트는 채도를 낮춰 은은하게(강한 accent 원색 지양).
    part 는 상태별로 1회씩만 해석해 재사용한다(행마다 최대 2회, 가시 행 수만큼만 호출되므로
    핫패스 부담은 없다). }
  var LAccessoryFg: TColor;
  ResolveStyleColor(ResolvedPartStyle('accessory', ssNormal).Fg, Theme('text.secondary'), LAccessoryFg);

  LRect := Rect(0, AY, ScrollBarLeft, AY + Result);

  { HideSelection 이면 포커스가 없을 때 선택 밴드를 그리지 않는다 —
    그 행은 아래 검색 히트/교대 배경 규칙을 그대로 탄다. }
  if LIsSelected and FHideSelection and not Focused then
  begin
    LIsSelected := False;
  end;

  if LIsSelected then
  begin
    var LSelBg: TColor;
    ResolveStyleColor(ResolvedPartStyle('item', ssSelected).Bg, Theme('accent'), LSelBg);
    AD2D.FillRect(LRect, LSelBg, 0.30);
  end
  else
  if LIsSearchHit then
  begin
    var LSearchBg: TColor;
    ResolveStyleColor(ResolvedPartStyle('search', ssNormal).Bg, Theme('accent'), LSearchBg);
    AD2D.FillRect(LRect, LSearchBg, 0.22);
  end
  else
  if not Odd(AFilteredIdx) then
  begin
    var LAltBase: TColor;
    ResolveStyleColor(ResolvedPartStyle('altrow', ssNormal).Bg, Theme('bg'), LAltBase);
    AD2D.FillRect(LRect, AltRowColor(LAltBase));
  end;

  { 행 호버 — 배경을 갈아 끼우지 않고 <b>얇게 덮는다</b>. 아래에 깔린 검색 히트·교대
    배경이 비쳐 보여야 「호버라서 밝은 것」과 「찾은 행이라서 밝은 것」이 섞이지 않는다.
    선택된 행에는 덧칠하지 않는다 — 이미 자기를 알리고 있다. }
  if (AFilteredIdx = FHotIndex) and not LIsSelected then
  begin
    var LHoverBg: TColor;
    ResolveStyleColor(ResolvedPartStyle('item', ssHover).Bg, Theme('grid.row.hover.bg'), LHoverBg);
    AD2D.FillRect(LRect, LHoverBg, 0.45);
  end;

  { 인디케이터 (행 번호) }
  if FShowIndicator then
  begin
    var LNumStr := IntToStr(AFilteredIdx + 1);
    var LNumW := AD2D.TextWidth(LNumStr);
    var LIndRight := FBookmarkWidth + FIndicatorWidth - Sc(6);
    var LNumY := AY + (FLineHeight - AD2D.TextHeight(LNumStr)) div 2;
    AD2D.DrawText(LNumStr, LIndRight - LNumW, LNumY, LAccessoryFg);
  end;

  { 북마크 배지 }
  var LBmNum := GetBookmarkNumber(LEntryIdx);
  if LBmNum >= 0 then
    PaintBookmarkBadgeD2D(AD2D, Sc(3), AY + Sc(2), LBmNum);

  LX := FBookmarkWidth + FIndicatorWidth + Sc(BarGap) - FLeftOffset;
  var LTextY := AY + (FLineHeight - AD2D.TextHeight('Wg')) div 2;

  { 타임스탬프 }
  { 주의: 사용자가 좁힌 열의 글은 그 칸에서 잘린다 — 안 자르면 옆 열 위로 넘친다. }
  if FShowDate then
  begin
    AD2D.PushClip(TRectF.Create(LX, AY, LX + FDateWidth - 1, AY + FLineHeight));
    AD2D.DrawText(FormatDateTime(FDateFormat, LEntry.Timestamp), LX + Sc(ColTextPad), LTextY, LAccessoryFg);
    AD2D.PopClip;
    Inc(LX, FDateWidth);
  end;

  if FShowTimestamp then
  begin
    LText := FormatDateTime(FTimestampFormat, LEntry.Timestamp);
    AD2D.PushClip(TRectF.Create(LX, AY, LX + FTimestampWidth - 1, AY + FLineHeight));
    AD2D.DrawText(LText, LX + Sc(ColTextPad), LTextY, LAccessoryFg);
    AD2D.PopClip;
    Inc(LX, FTimestampWidth);
  end;

  { 레벨 배지 — 컬럼 가운데 정렬, 작은 폰트의 컴팩트 칩(텍스트 높이 기준으로 타이트하게) }
  if FShowLevel then
  begin
    LText := Copy(LEntry.Level.ToString, 1, 1);
    var LSmallSize := Font.Size * 0.7;
    AD2D.SetFont(Font.Name, LSmallSize, True);
    var LBadgeTextH := AD2D.TextHeight(LText);
    var LBadgeW := AD2D.TextWidth(LText) + Sc(LevelBadgePadH) * 2;
    var LBadgeH := LBadgeTextH + Sc(2);
    var LBadgeX := LX + (FLevelWidth - LBadgeW) div 2;
    var LBadgeY := AY + (FLineHeight - LBadgeH) div 2;
    AD2D.FillRoundRect(Rect(LBadgeX, LBadgeY, LBadgeX + LBadgeW, LBadgeY + LBadgeH),
      Sc(3), LLevelColor);
    AD2D.DrawText(LText, LBadgeX + Sc(LevelBadgePadH),
      LBadgeY + (LBadgeH - LBadgeTextH) div 2, $FFFFFF);
    AD2D.SetFont(Font.Name, Font.Size, False);
    Inc(LX, FLevelWidth);
  end;

  { 출처: 빈 줄도 칸만큼 민다(태그와 같다) }
  if FShowSource then
  begin
    if LEntry.Source <> '' then
    begin
      AD2D.PushClip(TRectF.Create(LX, AY, LX + FSourceWidth - 1, AY + FLineHeight));
      AD2D.DrawText(LEntry.Source, LX + Sc(ColTextPad), LTextY, LAccessoryFg);
      AD2D.PopClip;
    end;

    Inc(LX, FSourceWidth);
  end;

  { 태그 }
  { 주의: 태그가 빈 줄도 칸만큼 민다 — 안 밀면 메시지가 태그 칸에서 시작해 줄마다 시작 자리가 달라진다. }
  if FShowTag then
  begin
    if LEntry.Tag <> '' then
    begin
      AD2D.PushClip(TRectF.Create(LX, AY, LX + FTagWidth - 1, AY + FLineHeight));
      AD2D.DrawText(LEntry.Tag, LX + Sc(ColTextPad), LTextY, LAccessoryFg);
      AD2D.PopClip;
    end;

    Inc(LX, FTagWidth);
  end;

  if Assigned(LBlock) then
  begin
    var LColor := Font.Color;
    if LIsSelected then
    begin
      ResolveStyleColor(ResolvedPartStyle('item', ssSelected).Fg, Theme('text'), LColor);
    end;

    PaintWrappedMessage(AD2D, LBlock, LX + Sc(ColTextPad), AY, LColor, LIsSelected or LIsSearchHit);
    Exit;
  end;

  { 메시지 — 멀티라인은 첫 줄 + [...] 표시 }
  var LMsg := LEntry.Text;
  var LHasMultiLine := (Pos(#10, LMsg) > 0) or (Pos(#13, LMsg) > 0);
  if LHasMultiLine then
  begin
    var LCR := Pos(#13, LMsg);
    var LLF := Pos(#10, LMsg);
    var LBreak: Integer;
    if (LCR > 0) and (LLF > 0) then
      LBreak := Min(LCR, LLF)
    else
    if LCR > 0 then
      LBreak := LCR
    else
      LBreak := LLF;
    LMsg := Copy(LMsg, 1, LBreak - 1);
  end;

  var LMsgX := LX + Sc(ColTextPad);
  var LMsgEndX: Integer;

  { 메시지 본문은 타임스탬프/레벨보다 살짝 작은 폰트로 렌더(가독성·밀도 균형).
    블록 종료 시 기본 폰트로 복원한다. }
  var LMsgSize := Font.Size * 0.9;
  var LMsgY := AY + (FLineHeight - Round(AD2D.TextHeight('Wg') * 0.9)) div 2;
  { 조각: 구문 강조가 있으면 그 조각들, 선택된 줄·찾은 줄은 한 색의 한 조각 }
  var LSegments: TArray<TLogSegment>;
  if FSyntaxHighlight and not LIsSelected and not LIsSearchHit then
  begin
    LSegments := GetSegments(LMsg);
  end
  else
  begin
    SetLength(LSegments, 1);
    LSegments[0] := Default(TLogSegment);
    LSegments[0].Text := LMsg;
    LSegments[0].Color := clLogDefault;
    LSegments[0].BgColor := clLogDefault;
    if LIsSelected then
    begin
      ResolveStyleColor(ResolvedPartStyle('item', ssSelected).Fg, Theme('text'), LSegments[0].Color);
    end;
  end;

  { 조각 배경 }
  var LSegLeft: TArray<Integer>;
  SetLength(LSegLeft, Length(LSegments) + 1);
  LSegLeft[0] := LMsgX;
  for var I := 0 to High(LSegments) do
  begin
    AD2D.SetFont(Font.Name, LMsgSize, LSegments[I].Bold, LSegments[I].Italic);
    LSegLeft[I + 1] := LSegLeft[I] + AD2D.TextWidth(LSegments[I].Text);
    if LSegments[I].BgColor <> clLogDefault then
    begin
      AD2D.FillRect(Rect(LSegLeft[I], AY + 1, LSegLeft[I + 1], AY + FLineHeight - 1), LSegments[I].BgColor);
    end;
  end;

  LMsgEndX := LSegLeft[High(LSegLeft)];

  { 찾는 말과 일치하는 글자 — 조각 배경 위, 글자 아래. 선택된 줄·찾은 줄에서도 보인다. }
  if (Length(FSearchTerms) > 0) and (lsfText in FSearchFields) then
  begin
    { 글자 수 만큼 앞의 폭: 조각마다 제 글꼴로 잰다 }
    var LeftOfChar := function(ACount: Integer): Integer
      begin
        Result := LMsgX;
        for var I := 0 to High(LSegments) do
        begin
          var LLength := Length(LSegments[I].Text);
          if ACount >= LLength then
          begin
            Result := LSegLeft[I + 1];
            Dec(ACount, LLength);
          end
          else
          begin
            AD2D.SetFont(Font.Name, LMsgSize, LSegments[I].Bold, LSegments[I].Italic);
            Exit(LSegLeft[I] + AD2D.TextWidth(Copy(LSegments[I].Text, 1, ACount)));
          end;
        end;
      end;

    var LMatchBg: TColor;
    ResolveStyleColor(ResolvedPartStyle('match', ssNormal).Bg, Theme('accent'), LMatchBg);
    var LLowerMsg := LowerCase(LMsg);
    for var LTerm in FSearchTerms do
    begin
      var LLowerFind := LowerCase(LTerm);
      var LAt := Pos(LLowerFind, LLowerMsg);
      while LAt > 0 do
      begin
        AD2D.FillRect(Rect(LeftOfChar(LAt - 1), AY + 1, LeftOfChar(LAt - 1 + Length(LLowerFind)), AY + FLineHeight - 1),
          LMatchBg, 0.45);
        LAt := Pos(LLowerFind, LLowerMsg, LAt + Length(LLowerFind));
      end;
    end;
  end;

  { 조각 글자 }
  for var I := 0 to High(LSegments) do
  begin
    AD2D.SetFont(Font.Name, LMsgSize, LSegments[I].Bold, LSegments[I].Italic);
    var LSegColor := Font.Color;
    if LSegments[I].Color <> clLogDefault then
    begin
      LSegColor := LSegments[I].Color;
    end;

    AD2D.DrawText(LSegments[I].Text, LSegLeft[I], LMsgY, LSegColor);

    { 링크는 밑줄로 구분한다 — 색만으로는 강조 규칙과 구별되지 않는다. }
    if LSegments[I].IsLink then
    begin
      var LUnderY := LMsgY + Round(AD2D.TextHeight('Wg') * 0.9);
      AD2D.DrawLine(LSegLeft[I], LUnderY, LSegLeft[I + 1], LUnderY, LSegColor);
    end;
  end;

  { [...] 버튼 }
  if LHasMultiLine then
  begin
    var LBtnX := LMsgEndX + Sc(6);
    var LBtnW := AD2D.TextWidth('[...]') + Sc(6);
    var LBtnH := FLineHeight - Sc(4);
    var LBtnBorder: TColor;
    var LBtnFg: TColor;
    ResolveStyleColor(ResolvedPartStyle('button', ssNormal).BorderColor, Theme('border'), LBtnBorder);
    ResolveStyleColor(ResolvedPartStyle('button', ssNormal).Fg, Theme('accent'), LBtnFg);
    AD2D.FillRoundRect(Rect(LBtnX, AY + Sc(2), LBtnX + LBtnW, AY + Sc(2) + LBtnH),
      Sc(3), LBtnBorder);
    AD2D.DrawText('[...]', LBtnX + Sc(3), AY + Sc(2) + (LBtnH - AD2D.TextHeight('[...]')) div 2, LBtnFg);
  end;

  AD2D.SetFont(Font.Name, Font.Size, False, False);
end;

procedure TLogViewer.PaintScrollBarD2D(AD2D: TD2DCanvas);
var
  LSbLeft, LTrackH, LCount, I, LIdx, LY, LFilteredIdx: Integer;
  LEntry: TLogEntry;
begin
  LSbLeft := ScrollBarLeft;
  LTrackH := ClientHeight;
  LCount := RowCount;

  var LTrackBg: TColor;
  ResolveStyleColor(ResolvedPartStyle('scrollbar', ssNormal).Bg, Theme('bg'), LTrackBg);
  AD2D.FillRect(Rect(LSbLeft, 0, ClientWidth, LTrackH), LTrackBg);

  if LTrackH < 2 then
    Exit;

  { 레벨 마커 }
  if (LCount > 0) and (FScrollTrackLevels <> []) and not FVirtualMode then
  begin
    { 주의: 같은 픽셀 줄에 같은 수준의 표시를 거듭 칠하지 않는다. 항목이 수십만이면 트랙 한 줄에 수백 개가 겹쳐,
      프레임마다 항목 수만큼 사각형을 칠하게 된다. }
    var LLastY := -1;
    var LLastLevel := -1;
    for I := 0 to LCount - 1 do
    begin
      LIdx := RowEntryIndex(I);
      LEntry := EntryAt(LIdx);

      if LEntry.Level in FScrollTrackLevels then
      begin
        LY := MulDiv(I, LTrackH, LCount);
        if (LY = LLastY) and (Ord(LEntry.Level) = LLastLevel) then
        begin
          Continue;
        end;

        LLastY := LY;
        LLastLevel := Ord(LEntry.Level);
        AD2D.FillRect(Rect(LSbLeft + Sc(2), LY, ClientWidth - Sc(2), LY + Sc(2)),
          LogLevelColor(LEntry.Level));
      end;
    end;

    { 북마크 마커 }
    for I := 0 to 9 do
    begin
      if FBookmarks[I] < 0 then
        Continue;
      LFilteredIdx := RowOfEntryIndex(FBookmarks[I]);
      if LFilteredIdx < 0 then
        Continue;
      LY := MulDiv(LFilteredIdx, LTrackH, LCount);
      var LMarkBg: TColor;
      ResolveStyleColor(ResolvedPartStyle('chip', ssNormal).Bg, Theme('accent'), LMarkBg);
      AD2D.FillRect(Rect(LSbLeft + Sc(2), LY, ClientWidth - Sc(2), LY + Sc(3)),
        LMarkBg);
    end;
  end;

  { 스크롤바 — 공용 렌더러에 위임해 다른 컨트롤과 같은 모양을 낸다.
    레벨/북마크 마커는 위에서 트랙에 이미 그렸으므로 그 위에 얹힌다. }
  var LContent, LView, LPos: Integer;
  ScrollMetrics(LContent, LView, LPos);
  if LContent > LView then
  begin
    var LState := Default(TScrollBarState);
    LState.Orientation := sboVertical;
    LState.Bounds      := Rect(LSbLeft, 0, ClientWidth, LTrackH);
    LState.ContentSize := LContent;
    LState.ViewSize    := LView;
    LState.Offset      := LPos;
    LState.PPI         := CurrentPPI;
    LState.Expanded    := FScrollHover or FScrollDragging;
    LState.ThumbHot    := FScrollHover;
    LState.Dragging    := FScrollDragging;
    LState.HotArrow    := sbpNone;
    LState.ShowArrows  := True;

    TScrollBarRenderer.Paint(AD2D, LState);
  end;
end;

procedure TLogViewer.PaintBookmarkBadgeD2D(AD2D: TD2DCanvas; AX, AY, ANumber: Integer);
var
  LW, LH, LMidX: Integer;
  LFillColor: TColor;
  LBorderColor: TColor;
  LText: string;
  LTextW, LTextH: Integer;
begin
  // 호출자(PaintLineD2D)가 Lock을 잡고 있음
  // GDI PaintBookmarkBadge 와 동일한 좌표·색상 로직
  LW := FBookmarkWidth - Sc(6);
  LH := FLineHeight - Sc(4);
  LMidX := AX + LW div 2;
  ResolveStyleColor(ResolvedPartStyle('chip', ssNormal).Bg, Theme('accent'), LFillColor);
  LBorderColor := BookmarkBorderColor(LFillColor);

  // 방패(shield) 상단 사각형 (전체 너비 × 2/3 높이)
  AD2D.FillRect(Rect(AX, AY, AX + LW, AY + LH * 2 div 3), LFillColor);

  // 방패 하단 삼각형 (왼쪽 중간 → 오른쪽 중간 → 바닥 중앙)
  AD2D.FillTriangle(
    Point(AX,       AY + LH * 2 div 3),
    Point(AX + LW,  AY + LH * 2 div 3),
    Point(LMidX,    AY + LH),
    LFillColor);

  // 방패 윤곽선 (5변)
  var LY23 := AY + LH * 2 div 3;
  AD2D.DrawLine(AX,      AY,    AX + LW, AY,    LBorderColor, 1.0, 1.0);
  AD2D.DrawLine(AX + LW, AY,    AX + LW, LY23,  LBorderColor, 1.0, 1.0);
  AD2D.DrawLine(AX + LW, LY23,  LMidX,   AY + LH, LBorderColor, 1.0, 1.0);
  AD2D.DrawLine(LMidX,   AY + LH, AX,    LY23,  LBorderColor, 1.0, 1.0);
  AD2D.DrawLine(AX,      LY23,  AX,      AY,    LBorderColor, 1.0, 1.0);

  // 숫자 텍스트
  LText := IntToStr(ANumber);
  AD2D.SetFont(Font.Name, Font.Size - 1, True);
  LTextW := AD2D.TextWidth(LText);
  LTextH := AD2D.TextHeight(LText);
  AD2D.DrawText(LText, LMidX - LTextW div 2, AY + (LH * 2 div 3 - LTextH) div 2 + Sc(2), $FFFFFF);
  AD2D.SetFont(Font.Name, Font.Size, False);
end;


procedure TLogViewer.PruneEntries;
var
  LRemoveCount, I: Integer;
begin
  // 호출자가 이미 Lock을 잡고 있음
  if FMaxEntries <= 0 then
    Exit;

  LRemoveCount := FEntries.Count - FMaxEntries;
  if LRemoveCount <= 0 then
    Exit;

  // 북마크 인덱스 조정
  for I := 0 to 9 do
  begin
    if FBookmarks[I] >= 0 then
    begin
      if FBookmarks[I] < LRemoveCount then
        FBookmarks[I] := -1
      else
        FBookmarks[I] := FBookmarks[I] - LRemoveCount;
    end;
  end;

  { 화면의 줄 번호(선택·맨 위 줄)는 걸러진 목록 기준이다 — 잘려 나가는 줄 가운데 걸러진 목록에 있던 것이
    몇 개인지 세어 두었다가, 아래에서 그만큼 당긴다. }
  var LFilteredGone := 0;
  while (LFilteredGone < RowCount) and (RowEntryIndex(LFilteredGone) < LRemoveCount) do
  begin
    Inc(LFilteredGone);
  end;

  FEntries.DeleteRange(0, LRemoveCount);

  { 주의: 잘라 낸 줄의 강조 세그먼트가 캐시에 그대로 남아 있었다 — 키가 줄 텍스트라
    유니크한 줄마다 항목이 늘고, 비우는 곳은 하이라이터 규칙이 바뀔 때뿐이었다.
    엔트리는 MaxEntries 로 잘리는데 캐시는 앱이 도는 내내 쌓여, <b>메모리 상한을 두려던
    MaxEntries 의 의도를 무효로</b> 만들고 있었다.
    주의: 캐시는 메인 스레드 전용이므로(ClearSegCache 주석) 워커에서 부른 경우 미룬다. }
  if GetCurrentThreadId = MainThreadID then
  begin
    ClearSegCache;
  end
  else
  begin
    TAsync.PostAlive(FAlive,
      procedure
      begin
        ClearSegCache;
      end);
  end;

  { 주의: 태그 열 폭의 기준값도 다시 잰다 — 늘리기만 하면 긴 태그를 가진 줄이 잘려 나간 뒤에도
    열이 영구히 넓은 채로 남는다. }
  FMaxTagLen := 0;
  FMaxSourceLen := 0;
  for I := 0 to FEntries.Count - 1 do
  begin
    if Length(FEntries[I].Source) > FMaxSourceLen then
      FMaxSourceLen := Length(FEntries[I].Source);
    if Length(FEntries[I].Tag) > FMaxTagLen then
      FMaxTagLen := Length(FEntries[I].Tag);
  end;

  RebuildFilter;

  { 주의: 오래된 줄이 위에 있는 차례(NewestFirst = False)에서는 앞줄이 잘리면 남은 줄의 번호가 전부 당겨진다.
    선택과 맨 위 줄을 같이 당기지 않으면 고른 줄이 다른 줄이 되어 복사가 엉뚱한 것을 집고, 보던 자리가 튄다.
    최신이 위인 차례에서는 잘리는 것이 아래쪽이라 번호가 그대로다. }
  if (not FNewestFirst) and (LFilteredGone > 0) then
  begin
    if FSelEnd >= 0 then
    begin
      FSelEnd := FSelEnd - LFilteredGone;
      FSelStart := FSelStart - LFilteredGone;

      if FSelEnd < 0 then
      begin
        // 고른 줄이 전부 잘려 나갔다.
        FSelStart := -1;
        FSelEnd := -1;
      end
      else
      if FSelStart < 0 then
      begin
        FSelStart := 0;
      end;
    end;

    FTopIndex := FTopIndex - LFilteredGone;
    if FTopIndex < 0 then
    begin
      FTopIndex := 0;
      FTopOffset := 0;
    end;
  end;
end;

procedure TLogViewer.RebuildFilter;
var
  I: Integer;
begin
  // 호출자가 이미 Lock을 잡고 있음
  ClearRowHeights;
  { 가상 모드: 거르는 것은 앱이다(OnFilterChanged 에서 VirtualReset) }
  if FVirtualMode then
  begin
    FSearchIndex := -1;
    Exit;
  end;

  FFilteredIndices.Clear;
  for I := 0 to FEntries.Count - 1 do
  begin
    if EntryMatchesFilter(FEntries[I]) then
      FFilteredIndices.Add(I);
  end;

  if FSelStart >= RowCount then
    FSelStart := RowCount - 1;
  if FSelEnd >= RowCount then
    FSelEnd := RowCount - 1;
  FSearchIndex := -1;
end;

procedure TLogViewer.Resize;
begin
  inherited;
  CalcMetrics;
  Invalidate;
end;

procedure TLogViewer.ScrollToBottom;
begin
  // 호출자가 Lock을 관리함
  if FNewestFirst then
  begin
    FTopIndex := 0;
    FTopOffset := 0;
    FEndPending := False;
    FTopDirty := True;
  end
  else
  if FWordWrap then
    FEndPending := True   { 워커에서 불릴 수 있다: 재는 것은 메인 스레드에서(SettleTop) }
  else
  begin
    FTopIndex := RowCount - FVisibleCount;
    if FTopIndex < 0 then
      FTopIndex := 0;
  end;
end;

procedure TLogViewer.SetAutoScroll(AValue: Boolean);
begin
  if FAutoScroll <> AValue then
  begin
    { 미뤄 둔 "끝으로" 는 지금의 끝이다 — 끈 뒤에 들어온 줄을 따라가지 않는다 }
    SettleTop;
    FAutoScroll := AValue;
    if FAutoScroll then
    begin
      FLock.Enter;
      try
        ScrollToBottom;
      finally
        FLock.Leave;
      end;
      Invalidate;
    end;
  end;
end;

procedure TLogViewer.FilterChanged;
begin
  if Assigned(FOnFilterChanged) and not (csDestroying in ComponentState) then
  begin
    FOnFilterChanged(Self);
  end;
end;

procedure TLogViewer.ExcludedTagsChanged(ASender: TObject);
begin
  if csDestroying in ComponentState then
  begin
    Exit;
  end;

  FLock.Enter;
  try
    RebuildFilter;
    if FAutoScroll then
    begin
      ScrollToBottom;
    end;
  finally
    FLock.Leave;
  end;

  Invalidate;
  FilterChanged;
end;

procedure TLogViewer.SetShowHeaderFilters(AValue: Boolean);
begin
  if FShowHeaderFilters <> AValue then
  begin
    FShowHeaderFilters := AValue;
    CalcMetrics;
    Invalidate;
  end;
end;

procedure TLogViewer.ClearHeaderFilters;
begin
  SetFilterLevels(AllLogLevels);
  FExcludedTags.Clear;
  FExcludedSources.Clear;
end;

function TLogViewer.HeaderColumnRect(AColumn: TLogColumn): TRect;
begin
  Result := TRect.Empty;
  if not FShowHeader then
  begin
    Exit;
  end;

  var LLeft := FBookmarkWidth + FIndicatorWidth + Sc(BarGap);
  var LWidths: array[TLogColumn] of Integer;
  LWidths[lcDate] := if FShowDate then FDateWidth else 0;
  LWidths[lcTimestamp] := if FShowTimestamp then FTimestampWidth else 0;
  LWidths[lcLevel] := if FShowLevel then FLevelWidth else 0;
  LWidths[lcSource] := if FShowSource then FSourceWidth else 0;
  LWidths[lcTag] := if FShowTag then FTagWidth else 0;
  for var LColumn := lcDate to lcTag do
  begin
    if LColumn = AColumn then
    begin
      if LWidths[LColumn] > 0 then
      begin
        Result := Rect(LLeft, 0, LLeft + LWidths[LColumn], FHeaderHeight);
      end;

      Exit;
    end;

    Inc(LLeft, LWidths[LColumn]);
  end;

  Result := Rect(LLeft, 0, ScrollBarLeft, FHeaderHeight);
end;

function TLogViewer.ColumnFiltered(AColumn: TLogColumn): Boolean;
begin
  case AColumn of
    lcLevel: Result := FFilterLevels <> AllLogLevels;
    lcSource: Result := FExcludedSources.Count > 0;
    lcTag: Result := FExcludedTags.Count > 0;
  else
    Result := False;
  end;
end;

function TLogViewer.ColumnValues(AColumn: TLogColumn): TArray<string>;
begin
  Result := nil;
  if Assigned(FOnGetColumnValues) and (AColumn in [lcSource, lcTag]) then
  begin
    FOnGetColumnValues(Self, AColumn, Result);
    Exit;
  end;

  case AColumn of
    lcLevel:
      for var LLevel := Low(TLogLevel) to High(TLogLevel) do
      begin
        if LLevel in AllLogLevels then
        begin
          Result := Result + [LLevel.ToString];
        end;
      end;
    lcSource, lcTag:
      begin
        var LTags := TStringList.Create;
        try
          LTags.CaseSensitive := True;
          LTags.Sorted := True;
          LTags.Duplicates := dupIgnore;
          FLock.Enter;
          try
            for var I := 0 to FEntries.Count - 1 do
            begin
              LTags.Add(if AColumn = lcSource then FEntries[I].Source else FEntries[I].Tag);
            end;
          finally
            FLock.Leave;
          end;

          Result := LTags.ToStringArray;
        finally
          LTags.Free;
        end;
      end;
  end;
end;

procedure TLogViewer.PaintHeaderFilterButton(AD2D: TD2DCanvas; AColumn: TLogColumn; ANormal: TColor);
begin
  var LRect := HeaderColumnRect(AColumn);
  var LColor := ANormal;
  var LMark := #$25BE;   { ▾ }
  if ColumnFiltered(AColumn) then
  begin
    { 걸린 열: 강조색의 채운 세모 }
    ResolveStyleColor(ResolvedPartStyle('filter', ssSelected).Fg, Theme('accent'), LColor);
    LMark := #$25BC;   { ▼ }
  end;

  var LMarkWidth := AD2D.TextWidth(LMark);
  AD2D.DrawText(LMark, LRect.Right - Sc(HeaderFilterButton) + (Sc(HeaderFilterButton) - LMarkWidth) div 2 - 1,
    (FHeaderHeight - AD2D.TextHeight(LMark)) div 2, LColor);
end;

{ 머리글에서 AX 가 어느 열의 오른쪽 경계 위인지. 메시지 열은 경계가 없다. }
function TLogViewer.HeaderEdgeAt(AX: Integer; out AColumn: TLogColumn): Boolean;
begin
  Result := False;
  AColumn := lcDate;

  { 좁은 열이 붙어 있으면 오른쪽 열의 경계가 이긴다(왼쪽 열은 제 오른쪽 경계의 왼쪽 자리로도 잡힌다) }
  for var LColumn := lcTag downto lcDate do
  begin
    var LRect := HeaderColumnRect(LColumn);
    if (not LRect.IsEmpty) and (Abs(AX - LRect.Right) <= Sc(ColumnEdgeGrip)) then
    begin
      AColumn := LColumn;
      Exit(True);
    end;
  end;
end;

function TLogViewer.CursorAt(X, Y: Single): TCursor;
begin
  var LEdge: TLogColumn;
  if FColumnDragging or
     (FShowHeader and (Y < FHeaderHeight) and (X < ScrollBarHitLeft) and HeaderEdgeAt(Round(X), LEdge)) then
  begin
    Exit(crSizeWE);
  end;

  Result := inherited CursorAt(X, Y);
end;

procedure TLogViewer.CancelPointerTracking;
begin
  inherited;
  FColumnDragging := False;
end;

function TLogViewer.GetColumnWidth(AColumn: TLogColumn): Integer;
begin
  Result := FColumnWidths[AColumn];
end;

procedure TLogViewer.SetColumnWidth(AColumn: TLogColumn; AValue: Integer);
begin
  { 메시지 열은 남는 자리다 }
  if AColumn = lcMessage then
  begin
    Exit;
  end;

  AValue := Max(0, AValue);
  if FColumnWidths[AColumn] <> AValue then
  begin
    FColumnWidths[AColumn] := AValue;
    CalcMetrics;
    Invalidate;
  end;
end;

procedure TLogViewer.SetShowDate(AValue: Boolean);
begin
  if FShowDate <> AValue then
  begin
    FShowDate := AValue;
    CalcMetrics;
    Invalidate;
  end;
end;

procedure TLogViewer.SetDateFormat(const AValue: string);
begin
  var LFormat := AValue;
  if LFormat = '' then
  begin
    LFormat := 'yyyy-mm-dd';
  end;

  if FDateFormat <> LFormat then
  begin
    FDateFormat := LFormat;
    CalcMetrics;
    Invalidate;
  end;
end;

function TLogViewer.IsDateFormatStored: Boolean;
begin
  Result := FDateFormat <> 'yyyy-mm-dd';
end;

procedure TLogViewer.HeaderPress(AX: Integer);
begin
  for var LColumn := Low(TLogColumn) to High(TLogColumn) do
  begin
    var LRect := HeaderColumnRect(LColumn);
    if (AX >= LRect.Left) and (AX < LRect.Right) then
    begin
      if Assigned(FOnHeaderClick) then
      begin
        FOnHeaderClick(Self, LColumn, LRect);
      end;

      if FShowHeaderFilters and (LColumn in [lcLevel, lcSource, lcTag]) then
      begin
        ShowHeaderFilter(LColumn);
      end;

      Exit;
    end;
  end;
end;

procedure TLogViewer.ShowHeaderFilter(AColumn: TLogColumn);
begin
  var LRect := HeaderColumnRect(AColumn);
  if LRect.IsEmpty or not (AColumn in [lcLevel, lcSource, lcTag]) then
  begin
    Exit;
  end;

  FHeaderFilterColumn := AColumn;
  FHeaderFilterValues := ColumnValues(AColumn);

  var LList := TCheckGroup.Create(nil);
  try
    LList.Items.Add(SLangDef('log.filter.all', '(모두 선택)'));
    for var LValue in FHeaderFilterValues do
    begin
      if LValue = '' then
      begin
        LList.Items.Add(if AColumn = lcSource then SLangDef('log.filter.nosource', '(출처 없음)')
          else SLangDef('log.filter.notag', '(태그 없음)'));
      end
      else
      begin
        LList.Items.Add(LValue);
      end;
    end;

    FHeaderFilterBusy := True;
    try
      var LAll := True;
      for var I := 0 to High(FHeaderFilterValues) do
      begin
        var LOn := if AColumn = lcLevel then TLogLevel(I) in FFilterLevels
          else if AColumn = lcSource then FExcludedSources.IndexOf(FHeaderFilterValues[I]) < 0
          else FExcludedTags.IndexOf(FHeaderFilterValues[I]) < 0;
        LList.Checked[I + 1] := LOn;
        LAll := LAll and LOn;
      end;

      LList.Checked[0] := LAll;
    finally
      FHeaderFilterBusy := False;
    end;

    LList.Width := 220;
    LList.ScaleForPPI(CurrentPPI);
    LList.Height := LList.PreferredHeight;
    LList.OnItemCheck := HeaderFilterItemCheck;

    var LPopup := TPopupControl.CreatePopup(LList);
    try
      var LPlace := ClientToScreen(Point(LRect.Left, LRect.Bottom));
      LPopup.AnchorHeight := FHeaderHeight;
      LPopup.Opener := Self;
      LPopup.ShowAt(LPlace.X, LPlace.Y);
    finally
      { 팝업 해제 전에 내용을 떼어 낸다(Vcl.ColorButton 과 같은 순서) }
      LList.Parent := nil;
      LList.OnItemCheck := nil;
      LPopup.Free;
    end;
  finally
    LList.Free;
    FHeaderFilterValues := nil;
  end;
end;

{ 체크를 바꾸는 대로 건다: 목록은 열린 채다 }
procedure TLogViewer.HeaderFilterItemCheck(ASender: TObject; AIndex: Integer);
begin
  if FHeaderFilterBusy then
  begin
    Exit;
  end;

  var LList := TCheckGroup(ASender);
  FHeaderFilterBusy := True;
  try
    if AIndex = 0 then
    begin
      for var I := 1 to Length(FHeaderFilterValues) do
      begin
        LList.Checked[I] := LList.Checked[0];
      end;
    end
    else
    begin
      var LAll := True;
      for var I := 1 to Length(FHeaderFilterValues) do
      begin
        LAll := LAll and LList.Checked[I];
      end;

      LList.Checked[0] := LAll;
    end;
  finally
    FHeaderFilterBusy := False;
  end;

  if FHeaderFilterColumn = lcLevel then
  begin
    var LLevels: TLogLevels := [];
    for var I := 0 to High(FHeaderFilterValues) do
    begin
      if LList.Checked[I + 1] then
      begin
        Include(LLevels, TLogLevel(I));
      end;
    end;

    SetFilterLevels(LLevels);
  end
  else
  begin
    { 제외 목록: 목록에 없는(지금 들어 있지 않은) 태그·출처의 제외는 그대로 둔다 }
    var LExcluded := if FHeaderFilterColumn = lcSource then FExcludedSources else FExcludedTags;
    LExcluded.BeginUpdate;
    try
      for var I := 0 to High(FHeaderFilterValues) do
      begin
        var LAt := LExcluded.IndexOf(FHeaderFilterValues[I]);
        if LList.Checked[I + 1] then
        begin
          if LAt >= 0 then
          begin
            LExcluded.Delete(LAt);
          end;
        end
        else
        if LAt < 0 then
        begin
          LExcluded.Add(FHeaderFilterValues[I]);
        end;
      end;
    finally
      LExcluded.EndUpdate;
    end;
  end;
end;

procedure TLogViewer.SetFilterLevels(AValue: TLogLevels);
begin
  if FFilterLevels <> AValue then
  begin
    FFilterLevels := AValue;
    FLock.Enter;
    try
      RebuildFilter;
      if FAutoScroll then
        ScrollToBottom;
    finally
      FLock.Leave;
    end;
    Invalidate;
    FilterChanged;
  end;
end;

procedure TLogViewer.SetFilterTag(const AValue: string);
begin
  if FFilterTag <> AValue then
  begin
    FFilterTag := AValue;
    FFilterTagUpper := UpperCase(AValue);
    FLock.Enter;
    try
      RebuildFilter;
      if FAutoScroll then
        ScrollToBottom;
    finally
      FLock.Leave;
    end;
    Invalidate;
    FilterChanged;
  end;
end;

procedure TLogViewer.SetFilterText(const AValue: string);
begin
  if FFilterText <> AValue then
  begin
    FFilterText := AValue;
    FFilterTextLower := LowerCase(AValue);
    FLock.Enter;
    try
      RebuildFilter;
      if FAutoScroll then
        ScrollToBottom;
    finally
      FLock.Leave;
    end;
    Invalidate;
    FilterChanged;
  end;
end;

procedure TLogViewer.SetMaxEntries(AValue: Integer);
begin
  if AValue < 0 then
    AValue := 0;
  FMaxEntries := AValue;
end;

procedure TLogViewer.SetNewestFirst(AValue: Boolean);
begin
  if FNewestFirst <> AValue then
  begin
    FNewestFirst := AValue;
    FLock.Enter;
    try
      FTopDirty := True;
      if FAutoScroll then
        ScrollToBottom;
    finally
      FLock.Leave;
    end;
    Invalidate;
  end;
end;

procedure TLogViewer.SetShowHeader(AValue: Boolean);
begin
  if FShowHeader <> AValue then
  begin
    FShowHeader := AValue;
    CalcMetrics;
    Invalidate;
  end;
end;

procedure TLogViewer.SetShowLevel(AValue: Boolean);
begin
  if FShowLevel <> AValue then
  begin
    FShowLevel := AValue;
    Invalidate;
  end;
end;

procedure TLogViewer.SetShowSource(AValue: Boolean);
begin
  if FShowSource <> AValue then
  begin
    FShowSource := AValue;
    CalcMetrics;
    Invalidate;
  end;
end;

procedure TLogViewer.SetShowTag(AValue: Boolean);
begin
  if FShowTag <> AValue then
  begin
    FShowTag := AValue;
    Invalidate;
  end;
end;

procedure TLogViewer.SetShowTimestamp(AValue: Boolean);
begin
  if FShowTimestamp <> AValue then
  begin
    FShowTimestamp := AValue;
    Invalidate;
  end;
end;

procedure TLogViewer.ScrollHintHide;
begin
  if FScrollHintWnd <> nil then
    FScrollHintWnd.ReleaseHandle;
end;

procedure TLogViewer.ScrollHintShow(AFilteredIdx: Integer);
var
  LEntry: TLogEntry;
  LHint: TLogViewerHintWindow;
  LText: string;
  LRect: TRect;
  LScreenPt: TPoint;
  LThumbRect: TRect;
  I, LFrom, LTo, LFoundIdx: Integer;
begin
  // 호출자가 Lock을 잡고 있음
  if (AFilteredIdx < 0) or (AFilteredIdx >= RowCount) then
  begin
    ScrollHintHide;
    Exit;
  end;

  // 현재 뷰포트 범위 내에서 특이 레벨 항목 검색
  LFrom := AFilteredIdx;
  LTo := LastShownRow(AFilteredIdx);
  if LTo >= RowCount then
    LTo := RowCount - 1;

  LFoundIdx := -1;
  for I := LFrom to LTo do
  begin
    if RowEntry(I).Level in FScrollTrackLevels then
    begin
      LFoundIdx := I;
      Break;
    end;
  end;

  if LFoundIdx < 0 then
  begin
    ScrollHintHide;
    Exit;
  end;

  LEntry := RowEntry(LFoundIdx);

  if FScrollHintWnd = nil then
    FScrollHintWnd := TLogViewerHintWindow.Create(Self);

  FScrollHintWnd.Color := Theme('tab.bar');
  FScrollHintWnd.Font.Name := SLang('system.font');
  FScrollHintWnd.Font.Size := 9;

  LHint := TLogViewerHintWindow(FScrollHintWnd);
  LHint.FFontColor := Theme('text');
  LHint.FBorderColor := Theme('border');
  LHint.SetContent(
    Copy(LEntry.Level.ToString, 1, 1),
    FormatDateTime(FTimestampFormat, LEntry.Timestamp),
    Copy(LEntry.Text, 1, 120),
    LogLevelColor(LEntry.Level)
  );

  LText := LHint.FTimestamp + LHint.FMessage;

  // 썸 위치 기준으로 툴팁 배치
  LThumbRect := ScrollBarThumbRect;
  LScreenPt := ClientToScreen(Point(ScrollBarLeft, (LThumbRect.Top + LThumbRect.Bottom) div 2));

  LRect := FScrollHintWnd.CalcHintRect(500, LText, nil);
  OffsetRect(LRect, LScreenPt.X - LRect.Right - 4, LScreenPt.Y - LRect.Bottom div 2);
  FScrollHintWnd.ActivateHint(LRect, LText);
end;

procedure TLogViewer.SetScrollTrackLevels(AValue: TLogLevels);
begin
  if FScrollTrackLevels <> AValue then
  begin
    FScrollTrackLevels := AValue;
    Invalidate;
  end;
end;

procedure TLogViewer.ThemeChanged;
begin
  Color := Theme('bg');
  Font.Color := Theme('text');
  inherited;

  if Assigned(FHighlighter) then
  begin
    FHighlighter.RefreshThemeColors(IsDarkTheme);
  end;

  ClearSegCache;

  Invalidate;
end;

procedure TLogViewer.SetHideSelection(AValue: Boolean);
begin
  if FHideSelection <> AValue then
  begin
    FHideSelection := AValue;
    Invalidate;
  end;
end;

procedure TLogViewer.SetTimestampFormat(const AValue: string);
begin
  if FTimestampFormat <> AValue then
  begin
    FTimestampFormat := AValue;
    Invalidate;
  end;
end;

procedure TLogViewer.SetTopIndex(AValue: Integer);
var
  LMax: Integer;
begin
  if FWordWrap then
  begin
    SetTopAt(AValue, 0);
    Exit;
  end;

  LMax := RowCount - FVisibleCount;
  if LMax < 0 then
    LMax := 0;
  if AValue > LMax then
    AValue := LMax;
  if AValue < 0 then
    AValue := 0;

  if FTopIndex <> AValue then
  begin
    FTopIndex := AValue;
    Invalidate;
  end;
end;

function TLogViewer.ScrollBarHitLeft: Integer;
begin
  Result := ScrollBarLeft;

  { 주의: 확장(호버·끌기) 중에는 띠가 안쪽으로 넓어져 내용 위에 겹친다 — 그 자리까지 띠로 쳐야
    넓어진 쪽으로 옮기는 순간 접히지 않고, 거기서 누른 클릭이 행 선택으로 새지 않는다. }
  if FScrollHover or FScrollDragging then
  begin
    Result := ClientWidth - TScrollBarRenderer.ExpandedThickness(CurrentPPI);
  end;
end;

function TLogViewer.ScrollBarLeft: Integer;
begin
  // 주의: 공용 렌더러가 PPI 로 올린 폭으로 그리므로 판정도 같은 폭이어야 한다.
  Result := ClientWidth - TScrollBarRenderer.BarThickness(CurrentPPI);
end;

function TLogViewer.ScrollBarThumbRect: TRect;
var
  LTrackH, LThumbH, LThumbY, LCount, LMaxIdx, LView, LPos: Integer;
begin
  ScrollMetrics(LCount, LView, LPos);
  LTrackH := ClientHeight;

  if (LCount <= LView) or (LTrackH < MulDiv(ScrollThumbMinH, CurrentPPI, 96)) then
  begin
    Result := Rect(0, 0, 0, 0);
    Exit;
  end;

  LThumbH := MulDiv(LView, LTrackH, LCount);
  if LThumbH < MulDiv(ScrollThumbMinH, CurrentPPI, 96) then
    LThumbH := MulDiv(ScrollThumbMinH, CurrentPPI, 96);

  LMaxIdx := LCount - LView;
  if LMaxIdx > 0 then
    LThumbY := MulDiv(LPos, LTrackH - LThumbH, LMaxIdx)
  else
    LThumbY := 0;

  Result := Rect(ScrollBarLeft, LThumbY, ClientWidth, LThumbY + LThumbH);
end;

{ 메시지는 데이터다: & 도 글자다 }
function TLogViewer.DrawsLiteralText: Boolean;
begin
  Result := True;
end;

{ ---- 자동 줄 바꿈(WordWrap) ---- }

destructor TLogViewer.TWrapBlock.Destroy;
begin
  Layouts[False].Free;
  Layouts[True].Free;
  inherited;
end;

function TLogViewer.TWrapBlock.LaidPos(APos: Integer): Integer;
begin
  Result := if LaidAt = nil then APos else LaidAt[APos];
end;

function TLogViewer.TWrapBlock.TextPos(ALaid: Integer): Integer;
begin
  if LaidAt = nil then
  begin
    Exit(ALaid);
  end;

  { ALaid 이하인 마지막 글자 }
  var LLow := 0;
  var LHigh := High(LaidAt);
  while LLow < LHigh do
  begin
    var LMid := (LLow + LHigh + 1) div 2;
    if LaidAt[LMid] <= ALaid then
      LLow := LMid
    else
      LHigh := LMid - 1;
  end;

  Result := LLow;
end;

{ AText with word joiners (U+2060, no width) between the syllables of Korean words, so that a line does not break inside
  one: the rule of the platform's other text (TD2DCanvas.DrawTextRect). A word of more than AWidest syllables gets none:
  no line holds it, it breaks between syllables either way, and laying out that many joiners takes seconds. AAt: where
  each character went (the end too); nil when nothing was put in. }
function JoinHangulWords(const AText: string; AWidest: Integer; out AAt: TArray<Integer>): string;
var
  LJoined: TArray<Boolean>;

  function IsHangul(AIndex: Integer): Boolean;
  begin
    Result := (AText[AIndex] >= #$AC00) and (AText[AIndex] <= #$D7A3);
  end;

  function IsJoined(AIndex: Integer): Boolean;
  begin
    Result := LJoined[AIndex];
  end;

begin
  AAt := nil;
  SetLength(LJoined, Length(AText) + 1);
  var LCount := 0;
  var LFirst := 1;
  while LFirst <= Length(AText) do
  begin
    var LNext := LFirst + 1;
    if IsHangul(LFirst) then
    begin
      while (LNext <= Length(AText)) and IsHangul(LNext) do
      begin
        Inc(LNext);
      end;

      if LNext - LFirst <= AWidest then
      begin
        for var I := LFirst + 1 to LNext - 1 do
        begin
          LJoined[I] := True;
          Inc(LCount);
        end;
      end;
    end;

    LFirst := LNext;
  end;

  if LCount = 0 then
  begin
    Exit(AText);
  end;

  SetLength(Result, Length(AText) + LCount);
  SetLength(AAt, Length(AText) + 1);
  var LLength := 0;
  for var I := 1 to Length(AText) do
  begin
    if (I > 1) and IsJoined(I) then
    begin
      Inc(LLength);
      Result[LLength] := #$2060;
    end;

    AAt[I - 1] := LLength;
    Inc(LLength);
    Result[LLength] := AText[I];
  end;

  AAt[Length(AText)] := LLength;
end;

{ 줄 높이는 내용·글꼴·배율·메시지 열의 너비를 따른다 — 바뀌면 다시 잰다 }
procedure TLogViewer.UpdateWrapMetrics(AD2D: TD2DCanvas; AClientHeight: Integer);
begin
  var LViewHeight := Max(1, AClientHeight - FHeaderHeight);
  var LViewChanged := LViewHeight <> FViewHeight;
  FViewHeight := LViewHeight;
  if not FWordWrap then
  begin
    Exit;
  end;

  var LClientW := if HandleAllocated then ClientWidth else Width;
  var LWidth := Max(Sc(MinWrapWidth),
    LClientW - TScrollBarRenderer.BarThickness(CurrentPPI) - FTextLeft - Sc(ColTextPad) * 2);
  var LKey := Format('%s|%d|%d|%d', [Font.Name, Font.Size, CurrentPPI, FLineHeight]);
  if (LWidth = FWrapWidth) and (LKey = FWrapFontKey) and not LViewChanged then
  begin
    Exit;
  end;

  FLock.Enter;
  try
    if (LWidth <> FWrapWidth) or (LKey <> FWrapFontKey) then
    begin
      if LKey <> FWrapFontKey then
      begin
        { 한글은 대체 글꼴이라 줄이 더 높다. 모든 줄을 같은 간격으로 앉히고, 첫 줄은 다른 열과 밑줄(baseline)을 맞춘다 }
        var LHeight, LBaseline: Single;
        AD2D.SetFont(Font.Name, Font.Size * 0.9);
        AD2D.MeasureTextLine(LHeight, LBaseline, 'Wg');
        var LTallHeight, LTallBaseline: Single;
        AD2D.MeasureTextLine(LTallHeight, LTallBaseline, 'Wg가');
        FWrapPitch := Max(1, Ceil(Max(LHeight, LTallHeight)));
        FWrapBaseline := Max(LBaseline, LTallBaseline);
        FWrapShift := LBaseline - FWrapBaseline;
      end;

      { 맨 위 줄의 가운데를 읽고 있었으면 그 비율의 자리를 지킨다 }
      var LOldHeight := 0;
      if (FTopOffset > 0) and (FTopIndex < RowCount) then
      begin
        FRowHeights.TryGetValue(MapIndex(FTopIndex), LOldHeight);
      end;

      FWrapWidth := LWidth;
      FWrapFontKey := LKey;
      FWrapBlocks.Clear;
      ClearRowHeights;
      if LOldHeight > 0 then
      begin
        FTopOffset := MulDiv(FTopOffset, RowHeight(FTopIndex), LOldHeight);
      end;
    end;

    FEndRows := 0;
    FTopDirty := True;
  finally
    FLock.Leave;
  end;
end;

{ 호출자가 Lock 을 잡고 있음 }
procedure TLogViewer.ClearRowHeights;
begin
  FRowHeights.Clear;
  FTopDirty := True;
end;

function TLogViewer.WrapBlock(const AText: string): TWrapBlock;
begin
  if FWrapBlocks.TryGetValue(AText, Result) then
  begin
    Exit;
  end;

  if FWrapBlocks.Count >= WrapBlockLimit then
  begin
    FWrapBlocks.Clear;
  end;

  Result := TWrapBlock.Create;
  FWrapBlocks.Add(AText, Result);
  Result.Text := AText.TrimRight([#13, #10]);

  { 강조 규칙은 한 줄씩 건다 — 줄을 바꾸지 않을 때 첫 줄만 보고 거는 것과 같은 결과다 }
  var LAt := 1;
  while LAt <= Length(Result.Text) do
  begin
    var LEnd := LAt;
    while (LEnd <= Length(Result.Text)) and (Result.Text[LEnd] <> #13) and (Result.Text[LEnd] <> #10) do
    begin
      Inc(LEnd);
    end;

    if (LEnd > LAt) and FSyntaxHighlight then
    begin
      var LStart := LAt - 1;
      for var LSegment in GetSegments(Copy(Result.Text, LAt, LEnd - LAt)) do
      begin
        Result.Segments := Result.Segments + [LSegment];
        Result.Starts := Result.Starts + [LStart];
        Inc(LStart, Length(LSegment.Text));
      end;
    end;

    LAt := LEnd + 1;
  end;

  Result.LineCount := Max(1, Length(WrapLayout(Result, False).LineMetrics));
end;

function TLogViewer.WrapLayout(ABlock: TWrapBlock; AIsPlain: Boolean): TD2DTextLayout;
begin
  Result := ABlock.Layouts[AIsPlain];
  if Assigned(Result) then
  begin
    Exit;
  end;

  { a syllable is wider than one pixel: a word of more syllables than that fits in no line }
  Result := TD2DTextLayout.Create(JoinHangulWords(ABlock.Text, FWrapWidth, ABlock.LaidAt), Font.Name,
    Font.Size * 0.9 * CurrentPPI / 96);
  ABlock.Layouts[AIsPlain] := Result;
  Result.SetMaxSize(FWrapWidth, 1000000);
  Result.SetWordWrap(True);
  Result.SetLineSpacing(FWrapPitch, FWrapBaseline);

  { 굵기·기울임은 색을 뺀 것에도 둔다 — 빼면 폭이 달라져, 줄을 선택할 때마다 높이가 바뀐다 }
  for var I := 0 to High(ABlock.Segments) do
  begin
    var LStart := ABlock.LaidPos(ABlock.Starts[I]);
    var LLength := ABlock.LaidPos(ABlock.Starts[I] + Length(ABlock.Segments[I].Text)) - LStart;
    if ABlock.Segments[I].Bold or ABlock.Segments[I].Italic then
    begin
      Result.SetRunFont(LStart, LLength, Font.Name, 0, if ABlock.Segments[I].Bold then 600 else 400,
        ABlock.Segments[I].Italic);
    end;

    if not AIsPlain then
    begin
      if ABlock.Segments[I].Color <> clLogDefault then
      begin
        Result.SetRunColor(LStart, LLength, ToArgb(ABlock.Segments[I].Color));
      end;

      if ABlock.Segments[I].IsLink then
      begin
        Result.SetRunUnderline(LStart, LLength, True);
      end;
    end;
  end;
end;

{ 메시지 글의 위: AD2D 의 글꼴은 컨트롤의 글꼴이어야 한다 }
function TLogViewer.MessageTop(AD2D: TD2DCanvas; ARowTop: Integer): Single;
begin
  Result := ARowTop + (FLineHeight - Round(AD2D.TextHeight('Wg') * 0.9)) div 2 + FWrapShift;
end;

procedure TLogViewer.PaintWrappedMessage(AD2D: TD2DCanvas; ABlock: TWrapBlock; AX, AY: Integer; AColor: TColor;
  AIsPlain: Boolean);
begin
  var LLayout := WrapLayout(ABlock, AIsPlain);
  var LTop := MessageTop(AD2D, AY);

  { 글자 범위를 칠한다: 줄마다 한 띠(글꼴이 갈리면 DirectWrite 가 한 줄을 여럿으로 나눠 준다) }
  var FillRange := procedure(AStart, ALength: Integer; ABack: TColor; AAlpha: Single)
    begin
      var LFrom := ABlock.LaidPos(AStart);
      var LLine := -1;
      var LLeft: Single := 0;
      var LRight: Single := 0;
      var Flush := procedure
        begin
          if (LLine >= 0) and (LRight > LLeft) then
          begin
            AD2D.FillRect(Rect(AX + Round(LLeft), Round(LTop) + LLine * FWrapPitch,
              AX + Round(LRight), Round(LTop) + (LLine + 1) * FWrapPitch), ABack, AAlpha);
          end;
        end;

      for var LRect in LLayout.RangeRects(LFrom, ABlock.LaidPos(AStart + ALength) - LFrom) do
      begin
        var LAtLine := Floor((LRect.Top + LRect.Bottom) / 2 / FWrapPitch);
        if LAtLine <> LLine then
        begin
          Flush();
          LLine := LAtLine;
          LLeft := LRect.Left;
          LRight := LRect.Right;
        end
        else
        begin
          LLeft := Min(LLeft, LRect.Left);
          LRight := Max(LRight, LRect.Right);
        end;
      end;

      Flush();
    end;

  if not AIsPlain then
  begin
    for var I := 0 to High(ABlock.Segments) do
    begin
      if ABlock.Segments[I].BgColor <> clLogDefault then
      begin
        FillRange(ABlock.Starts[I], Length(ABlock.Segments[I].Text), ABlock.Segments[I].BgColor, 1.0);
      end;
    end;
  end;

  if (Length(FSearchTerms) > 0) and (lsfText in FSearchFields) then
  begin
    var LMatchBg: TColor;
    ResolveStyleColor(ResolvedPartStyle('match', ssNormal).Bg, Theme('accent'), LMatchBg);
    var LLowerText := LowerCase(ABlock.Text);
    for var LTerm in FSearchTerms do
    begin
      var LLowerFind := LowerCase(LTerm);
      var LAt := Pos(LLowerFind, LLowerText);
      while LAt > 0 do
      begin
        FillRange(LAt - 1, Length(LLowerFind), LMatchBg, 0.45);
        LAt := Pos(LLowerFind, LLowerText, LAt + Length(LLowerFind));
      end;
    end;
  end;

  LLayout.DrawTo(AD2D, AX, LTop, ToArgb(AColor));
end;

{ 메인 스레드에서만(글을 앉힌다). 높이의 캐시는 워커도 비우므로 여기서 잠근다 }
function TLogViewer.RowHeight(AIndex: Integer): Integer;
begin
  if not FWordWrap then
  begin
    Exit(FLineHeight);
  end;

  FLock.Enter;
  try
    var LDataIdx := MapIndex(AIndex);
    if not FRowHeights.TryGetValue(LDataIdx, Result) then
    begin
      Result := FLineHeight + (WrapBlock(RowEntry(LDataIdx).Text).LineCount - 1) * FWrapPitch;
      if FRowHeights.Count >= RowHeightLimit then
      begin
        FRowHeights.Clear;
      end;

      FRowHeights.AddOrSetValue(LDataIdx, Result);
    end;
  finally
    FLock.Leave;
  end;
end;

{ 줄의 위(클라이언트 Y). 화면 위의 줄은 -MaxInt, 화면 아래의 줄은 MaxInt }
function TLogViewer.RowTop(AIndex: Integer): Integer;
begin
  if AIndex < FTopIndex then
  begin
    Exit(-MaxInt);
  end;

  Result := FHeaderHeight - FTopOffset;
  for var I := FTopIndex to AIndex - 1 do
  begin
    Inc(Result, RowHeight(I));
    if Result >= FHeaderHeight + FViewHeight then
    begin
      Exit(MaxInt);
    end;
  end;
end;

{ 그 높이의 줄. 마지막 줄 아래는 RowCount 이상이다 }
function TLogViewer.RowAtY(AY: Integer): Integer;
begin
  if not FWordWrap then
  begin
    Exit(FTopIndex + (AY - FHeaderHeight) div FLineHeight);
  end;

  SettleTop;

  { 화면 밖은 재지 않는다: 끌어서 벗어난 자리는 맨 위·맨 아래 줄이고, 거기서부터는 타이머가 넘긴다 }
  var LRest := EnsureRange(AY - FHeaderHeight, 0, FViewHeight - 1) + FTopOffset;
  Result := FTopIndex;
  while Result < RowCount do
  begin
    Dec(LRest, RowHeight(Result));
    if LRest < 0 then
    begin
      Break;
    end;

    Inc(Result);
  end;
end;

{ AFirst 를 맨 위에 둘 때 화면에 걸리는 마지막 줄 }
function TLogViewer.LastShownRow(AFirst: Integer): Integer;
begin
  if not FWordWrap then
  begin
    Exit(AFirst + FVisibleCount);
  end;

  Result := AFirst;
  if AFirst >= RowCount then
  begin
    Exit;
  end;

  var LRest := FViewHeight - RowHeight(AFirst);
  if AFirst = FTopIndex then
  begin
    Inc(LRest, FTopOffset);
  end;

  while (LRest > 0) and (Result < RowCount - 1) do
  begin
    Inc(Result);
    Dec(LRest, RowHeight(Result));
  end;
end;

{ 가상 모드: 곧 물을 줄(화면 번호)의 범위를 앱에 알린다 }
procedure TLogViewer.TellRange(AFirst, ALast: Integer);
begin
  if FVirtualMode and Assigned(FOnPrepareRange) then
  begin
    var LFirst := MapIndex(EnsureRange(AFirst, 0, RowCount - 1));
    var LLast := MapIndex(EnsureRange(ALast, 0, RowCount - 1));
    FOnPrepareRange(Self, Min(LFirst, LLast), Max(LFirst, LLast));
  end;
end;

{ 마지막 줄의 아래가 화면 아래에 오는 자리. 마지막 줄부터 거슬러 화면만큼만 잰다 }
procedure TLogViewer.FindEnd(out AIndex, AOffset: Integer);
begin
  AIndex := 0;
  AOffset := 0;
  var LRest := FViewHeight;
  for var I := RowCount - 1 downto 0 do
  begin
    var LHeight := RowHeight(I);
    if LHeight >= LRest then
    begin
      AIndex := I;
      AOffset := LHeight - LRest;
      Break;
    end;

    Dec(LRest, LHeight);
  end;

  FEndRows := RowCount;
  if RowCount > 0 then
  begin
    FEndRows := RowCount - AIndex - AOffset / RowHeight(AIndex);
  end;
end;

{ 적어 둔 자리를 보이는 줄의 높이로 다듬는다: 위로 넘친 만큼 앞 줄로, 끝을 지나면 끝으로 }
procedure TLogViewer.SettleTop;
begin
  if (not FWordWrap) or (GetCurrentThreadId <> MainThreadID) then
  begin
    Exit;
  end;

  FLock.Enter;
  try
    if not (FTopDirty or FEndPending) then
    begin
      Exit;
    end;

    { 주의: 표시를 먼저 내린다 — 아래에서 부르는 앱의 이벤트가 TopIndex 를 물으면 다시 들어온다 }
    var LToEnd := FEndPending or (FAtEnd and FAutoScroll and not FNewestFirst);
    FEndPending := False;
    FTopDirty := False;
    FAtEnd := False;
    if RowCount = 0 then
    begin
      FTopIndex := 0;
      FTopOffset := 0;
      Exit;
    end;

    if not LToEnd then
    begin
      FTopIndex := EnsureRange(FTopIndex, 0, RowCount - 1);
      TellRange(FTopIndex, FTopIndex + FVisibleCount + 1);

      while (FTopOffset < 0) and (FTopIndex > 0) do
      begin
        Dec(FTopIndex);
        Inc(FTopOffset, RowHeight(FTopIndex));
      end;

      FTopOffset := Max(0, FTopOffset);
      while (FTopIndex < RowCount - 1) and (FTopOffset >= RowHeight(FTopIndex)) do
      begin
        Dec(FTopOffset, RowHeight(FTopIndex));
        Inc(FTopIndex);
      end;

      var LRest := FViewHeight + FTopOffset;
      var LRow := FTopIndex;
      while (LRow < RowCount) and (LRest > 0) do
      begin
        Dec(LRest, RowHeight(LRow));
        Inc(LRow);
      end;

      LToEnd := (LRow >= RowCount) and (LRest >= 0);
    end;

    if LToEnd then
    begin
      TellRange(RowCount - 1 - FVisibleCount, RowCount - 1);
      FindEnd(FTopIndex, FTopOffset);
      FAtEnd := True;
    end;
  finally
    FLock.Leave;
  end;
end;

function TLogViewer.GetTopIndex: Integer;
begin
  SettleTop;
  Result := FTopIndex;
end;

{ AOffset 은 줄의 위에서 아래로 px. 음수면 그만큼 앞 줄이 보인다 }
procedure TLogViewer.SetTopAt(AIndex, AOffset: Integer);
begin
  FLock.Enter;
  try
    FTopIndex := Max(0, Min(AIndex, RowCount - 1));
    FTopOffset := AOffset;
    FAtEnd := False;
    FEndPending := False;
    FTopDirty := True;
  finally
    FLock.Leave;
  end;

  Invalidate;
end;

procedure TLogViewer.ScrollByPixels(ADelta: Integer);
begin
  SettleTop;
  SetTopAt(FTopIndex, FTopOffset + ADelta);
end;

{ 줄 수가 바뀐 뒤: 보던 자리를 지키되 끝을 넘지 않는다 }
procedure TLogViewer.ClampTop;
begin
  if FWordWrap then
    FTopDirty := True
  else
    SetTopIndex(FTopIndex);
end;

procedure TLogViewer.CenterRow(AIndex: Integer);
begin
  if not FWordWrap then
  begin
    SetTopIndex(AIndex - FVisibleCount div 2);
    Exit;
  end;

  if (AIndex < 0) or (AIndex >= RowCount) then
  begin
    Exit;
  end;

  var LHeight := RowHeight(AIndex);
  if LHeight <= FViewHeight then
  begin
    SetTopAt(AIndex, -((FViewHeight - LHeight) div 2));
    Exit;
  end;

  { 화면보다 긴 줄: 찾는 말이 있으면 그 자리가 보이게, 아니면 처음부터 }
  var LOffset := 0;
  if (AIndex = FSearchIndex) and (FSearchText <> '') and (lsfText in FSearchFields) then
  begin
    var LBlock := WrapBlock(RowEntry(MapIndex(AIndex)).Text);
    var LAt := Pos(LowerCase(FSearchText), LowerCase(LBlock.Text));
    if LAt > 0 then
    begin
      var LPoint: TPointF;
      WrapLayout(LBlock, False).HitTestPosition(LBlock.LaidPos(LAt - 1), False, LPoint);
      LOffset := Max(0, Round(LPoint.Y) - FViewHeight div 3);
    end;
  end;

  SetTopAt(AIndex, LOffset);
end;

{ 줄이 다 보이게 가장 조금 움직인다. 화면보다 긴 줄은 첫 줄부터 }
procedure TLogViewer.ShowRow(AIndex: Integer);
begin
  if not FWordWrap then
  begin
    if AIndex < FTopIndex then
      SetTopIndex(AIndex)
    else
    if AIndex >= FTopIndex + FVisibleCount then
      SetTopIndex(AIndex - FVisibleCount + 1);
    Exit;
  end;

  SettleTop;
  var LHeight := RowHeight(AIndex);
  var LTop := RowTop(AIndex);
  if (LTop < FHeaderHeight) or (LHeight >= FViewHeight) then
    SetTopAt(AIndex, 0)
  else
  if (LTop = MaxInt) or (LTop + LHeight > FHeaderHeight + FViewHeight) then
    SetTopAt(AIndex, LHeight - FViewHeight);
end;

function TLogViewer.AtEnd: Boolean;
begin
  if not FWordWrap then
  begin
    Exit(FTopIndex >= RowCount - FVisibleCount);
  end;

  SettleTop;
  Result := FAtEnd;
end;

{ 스크롤 막대의 눈금: 줄 번호다. WordWrap 에서는 한 줄을 ScrollScale 로 나눠 긴 줄 안의 자리도 나타낸다(전체 높이는
  모른다 — 모든 줄을 재야 한다) }
procedure TLogViewer.ScrollMetrics(out AContent, AView, AOffset: Integer);
begin
  if not FWordWrap then
  begin
    AContent := RowCount;
    AView := FVisibleCount;
    AOffset := FTopIndex;
    Exit;
  end;

  FLock.Enter;
  try
    SettleTop;
    AContent := 0;
    AView := 1;
    AOffset := 0;
    if RowCount = 0 then
    begin
      Exit;
    end;

    { 가상 모드에서는 보이지 않는 끝의 줄을 묻지 않고, 끝에 가 보기 전에는 지금 보이는 줄 수로 어림한다 }
    var LRows := FEndRows;
    var LLast := LastShownRow(FTopIndex);
    if (not FVirtualMode) or (LLast = RowCount - 1) then
    begin
      var LIndex, LOffset: Integer;
      FindEnd(LIndex, LOffset);
      LRows := FEndRows;
    end
    else
    begin
      if LRows <= 0 then
      begin
        LRows := LLast - FTopIndex + 1;
        FEndRows := LRows;
      end;

      LRows := Min(LRows, RowCount * 0.9);
    end;

    var LScale := if RowCount <= ScrollScaleRows then ScrollScale else 1;
    AContent := RowCount * LScale;
    AView := EnsureRange(Round(LRows * LScale), 1, AContent);
    AOffset := AContent - AView;
    if not FAtEnd then
    begin
      AOffset := Min(AOffset, Round((FTopIndex + FTopOffset / RowHeight(FTopIndex)) * LScale));
    end;
  finally
    FLock.Leave;
  end;
end;

{ ScrollMetrics 의 눈금으로 옮긴다 }
procedure TLogViewer.SetScrollPos(APos: Integer);
begin
  if not FWordWrap then
  begin
    SetTopIndex(APos);
    Exit;
  end;

  var LContent, LView, LOffset: Integer;
  ScrollMetrics(LContent, LView, LOffset);
  if APos >= LContent - LView then
  begin
    FEndPending := True;
    Invalidate;
    Exit;
  end;

  var LScale := Max(1, LContent div Max(1, RowCount));
  var LRow := APos div LScale;
  SetTopAt(LRow, MulDiv(APos mod LScale, RowHeight(LRow), LScale));
end;

procedure TLogViewer.SetWordWrap(AValue: Boolean);
begin
  if FWordWrap = AValue then
  begin
    Exit;
  end;

  FLock.Enter;
  try
    { 끝을 따라가고 있었으면 끝에 남고, 고른 줄이 보였으면 바꾼 뒤에도 보이게 한다 }
    var LFollows := FAutoScroll and (not FNewestFirst) and AtEnd;
    var LShown := -1;
    if (FSelEnd >= TopIndex) and (FSelEnd < RowCount) and (FSelEnd <= LastShownRow(FTopIndex)) then
    begin
      LShown := FSelEnd;
    end;

    FWordWrap := AValue;
    FLeftOffset := 0;
    FTopOffset := 0;
    FEndPending := False;
    FWrapBlocks.Clear;
    ClearRowHeights;
    CalcMetrics;
    if LFollows then
      ScrollToBottom
    else
      ClampTop;
    if LShown >= 0 then
    begin
      ShowRow(LShown);
    end;
  finally
    FLock.Leave;
  end;

  Invalidate;
end;

procedure TLogViewer.WMGetDlgCode(var AMsg: TWMGetDlgCode);
begin
  AMsg.Result := DLGC_WANTARROWS or DLGC_WANTCHARS;
end;

function TLogViewer.UIARole: TUIARole;
begin
  Result := urText;
end;

function TLogViewer.UIAName: string;
begin
  Result := Hint;
  if Result = '' then
  begin
    Result := Name;
  end;
end;

/// <summary>
///   UIA Value — <b>현재 화면에 보이는 행만</b> 의 로그 텍스트를 반환한다(필터·정렬 적용 후 기준).
/// </summary>
/// <remarks>
///   로그 전체를 문자열화하지 않는다: 1만 줄이면 1MB 문자열이 되고 UIA 는 값을 요청할 때마다
///   그 비용을 다시 치른다. 화면 밖 로그는 Scroll 패턴(<c>upScroll</c>)이나
///   <see cref="TopIndex"/> 로 이동해 읽는다. 전체 덤프가 필요하면 기존 복사/내보내기 API 를 쓴다.
/// </remarks>
function TLogViewer.UIAValue: string;
begin
  Result := '';

  if RowCount = 0 then
  begin
    Exit;
  end;

  var LFirst := Max(0, TopIndex);
  var LLast := Min(RowCount - 1, LastShownRow(LFirst));

  var LSB := TStringBuilder.Create;
  try
    for var I := LFirst to LLast do
    begin
      LSB.AppendLine(FormatEntry(RowEntry(MapIndex(I))));
    end;

    Result := LSB.ToString;
  finally
    LSB.Free;
  end;
end;

function TLogViewer.UIAPatterns: TUIAPatterns;
begin
  // upScroll 은 광고하지 않는다 — TLogViewer 는 TCustomControl 파생이라 TScrollControl 의
  // 공통 Scroll 구현(IAccessibleScroll)을 상속받지 않는다. 행 단위 자체 스크롤(TopIndex)이라
  // 픽셀 모델과 맞지 않아 따로 구현해야 하며, 지금은 가시 영역 판독(upValue)까지만 지원한다.
  Result := [upValue];
end;

function TLogViewer.UIAEnabled: Boolean;
begin
  Result := Enabled;
end;

procedure TLogViewer.UIAInvoke;
begin
  // Invoke 패턴 미지원(no-op).
end;

function TLogViewer.UIAToggleState: TUIAToggle;
begin
  Result := utOff;
end;

procedure TLogViewer.UIAToggle;
begin
  // Toggle 패턴 미지원(no-op).
end;

function TLogViewer.UIAReadOnly: Boolean;
begin
  Result := True;
end;

procedure TLogViewer.UIASetValue(const AValue: string);
begin
  // Value 패턴 미지원(no-op).
end;

function TLogViewer.UIAElements: TUIAElements;
begin
  Result := nil;
end;

procedure TLogViewer.UIAElementInvoke(const AId: Integer);
begin
  // 단일 요소 — 내부 요소 없음.
end;

procedure TLogViewer.UIAElementSelect(const AId: Integer);
begin
  // 단일 요소 — 내부 요소 없음.
end;

procedure TLogViewer.UIAElementExpand(const AId: Integer; AExpand: Boolean);
begin
  // 단일요소 — 확장/축소 개념 없음(no-op).
end;

function TLogViewer.UIASelected: Boolean;
begin
  Result := False;
end;

procedure TLogViewer.UIASelectSelf;
begin
  // 선택 항목형 컨트롤 아님(no-op).
end;

procedure TLogViewer.UIAElementToggle(const AId: Integer);
begin
  // 토글 가능한 내부 요소 없음(no-op).
end;

function TLogViewer.UIARange: TUIARange;
begin
  Result := Default(TUIARange);
end;

procedure TLogViewer.UIARangeSetValue(const AValue: Double);
begin
  // RangeValue 패턴 미지원 — 무동작.
end;

function TLogViewer.UIAExpanded: Boolean;
begin
  Result := False;
end;

procedure TLogViewer.UIAExpandSelf(const AExpand: Boolean);
begin
  // no-op.
end;

{$ENDREGION}

{$REGION 'TLogViewer (IEditTarget)'}
function TLogViewer.CanCut: Boolean;
begin
  Result := False;
end;

function TLogViewer.CanCopy: Boolean;
begin
  Result := EntryCount > 0;
end;

function TLogViewer.CanPaste: Boolean;
begin
  Result := False;
end;

function TLogViewer.CanDelete: Boolean;
begin
  Result := False;
end;

function TLogViewer.CanSelectAll: Boolean;
begin
  Result := False;
end;

procedure TLogViewer.EditCut;
begin
end;

procedure TLogViewer.EditCopy;
begin
  CopySelected;
end;

procedure TLogViewer.EditPaste;
begin
end;

procedure TLogViewer.EditDelete;
begin
end;

procedure TLogViewer.EditSelectAll;
begin
end;
{$ENDREGION}

{$REGION 'TLogViewer (IContentTarget)'}
function TLogViewer.CanContent(ACommand: TContentCommand): Boolean;
begin
  Result := (ACommand = ccClear) and (EntryCount > 0);
end;

procedure TLogViewer.ExecuteContent(ACommand: TContentCommand);
begin
  if ACommand = ccClear then
  begin
    Clear;
  end;
end;
{$ENDREGION}

procedure TLogViewer.ListCommands(AList: TControlCommands);

  procedure Level(ALevel: TLogLevel; const AId, ACaption: string);
  begin
    AList.Add(AId, ACaption, '',
      procedure
      begin
        if ALevel in FFilterLevels then
          SetFilterLevels(FFilterLevels - [ALevel])
        else
          SetFilterLevels(FFilterLevels + [ALevel]);
      end, nil,
      function: Boolean
      begin
        Result := ALevel in FFilterLevels;
      end);
  end;

begin
  AList.Add('AutoScroll', SLangDef('action.log.autoscroll', '자동 스크롤'), 'arrow-to-bottom',
    procedure
    begin
      AutoScroll := not AutoScroll;
    end, nil,
    function: Boolean
    begin
      Result := AutoScroll;
    end, [cpToolBar]);
  AList.Add('NewestFirst', SLangDef('action.log.newestfirst', '최신 항목을 위에'), 'sort',
    procedure
    begin
      NewestFirst := not NewestFirst;
    end, nil,
    function: Boolean
    begin
      Result := NewestFirst;
    end, [cpToolBar]);
  AList.Line;
  AList.Add('Copy', SLangDef('log.copy_selected', '선택 복사'), 'copy',
    procedure
    begin
      CopySelected;
    end,
    function: Boolean
    begin
      Result := (FSelStart >= 0) and (FSelEnd >= 0);
    end, nil, [cpToolBar, cpMenu], 'Ctrl+C');
  AList.Add('CopyAll', SLangDef('action.log.copyall', '모두 복사'), 'copy',
    procedure
    begin
      CopyAll;
    end,
    function: Boolean
    begin
      Result := RowCount > 0;
    end, nil, [cpMenu]);
  AList.Line;
  AList.Add('WordWrap', SLangDef('action.log.wordwrap', '자동 줄 바꿈'), 'wrap',
    procedure
    begin
      WordWrap := not WordWrap;
    end, nil,
    function: Boolean
    begin
      Result := WordWrap;
    end);
  AList.OpenFolder('Levels', SLangDef('action.log.levels', '로그 레벨'), 'filter');
  Level(llTrace, 'LevelTrace', 'Trace');
  Level(llDebug, 'LevelDebug', 'Debug');
  Level(llInfo, 'LevelInfo', 'Info');
  Level(llWarning, 'LevelWarning', 'Warning');
  Level(llError, 'LevelError', 'Error');
  Level(llFatal, 'LevelFatal', 'Fatal');
  AList.CloseFolder;
  AList.Line;
  AList.Add('Save', SLangDef('action.log.save', '파일로 저장...'), 'file-save',
    procedure
    begin
      AskAndSave;
    end,
    function: Boolean
    begin
      Result := RowCount > 0;
    end).NeedsUser := True;
  AList.Add('Clear', SLangDef('log.clear', '지우기'), 'eraser',
    procedure
    begin
      Clear;
    end,
    function: Boolean
    begin
      Result := RowCount > 0;
    end).NeedsUser := True;
  AList.AddCall('FilterText', SLangDef('action.log.call.filter', '글자로 거르기'),
    procedure(AParams, AResult: TJsonObject)
    begin
      SetFilterText(AParams.S['text']);
      AResult.I['rowCount'] := RowCount;
    end).
    Param('text', pkText, 'Show only the lines with this text; empty shows all');
end;

{ the row under the mouse is selected when none is, so that there is something to copy }
procedure TLogViewer.DoContextPopup(AMousePos: TPoint; var AHandled: Boolean);
begin
  if (FSelStart < 0) and (AMousePos.Y >= 0) then
  begin
    FLock.Enter;
    try
      var LIndex := IndexAtY(AMousePos.Y);
      if LIndex >= 0 then
      begin
        FSelStart := LIndex;
        FSelEnd := LIndex;
        Invalidate;
      end;
    finally
      FLock.Leave;
    end;
  end;
  inherited;
end;

procedure TLogViewer.AskAndSave;
begin
  var LDialog := autofree TSaveDialog.Create(nil);
  LDialog.DefaultExt := 'log';
  LDialog.Filter := SLangDef('action.log.filter', '로그 파일') + ' (*.log;*.txt)|*.log;*.txt';
  LDialog.Options := LDialog.Options + [ofOverwritePrompt, ofPathMustExist];
  if LDialog.Execute then
    SaveToFile(LDialog.FileName);
end;

function TLogViewer.ShowsDefaultMenu: Boolean;
begin
  Result := FDefaultPopupMenu;
end;

end.
