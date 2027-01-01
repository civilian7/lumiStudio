unit Vcl.Grid;

interface

{$REGION 'uses'}
uses
  Vcl.Bar,
  Vcl.ControlCommands,
  Vcl.ActionTargets,
  Vcl.Style,
  Winapi.Windows,
  Winapi.Messages,
  Winapi.D2D1,
  System.SysUtils,
  System.Classes,
  System.Decimals,
  System.Generics.Collections,
  System.Generics.Defaults,
  System.Types,
  System.Math,
  System.UITypes,
  Vcl.WinControls,
  Vcl.Graphics,
  Vcl.WinForms,
  Vcl.Menus,
  Vcl.StdCtrls,
  Vcl.Clipbrd,
  Vcl.Dialogs,
  System.IOUtils,
  Vcl.Controls,
  Vcl.Canvas,
  Vcl.ComboBox,
  System.DataBinding,
  Vcl.DateTimePicker,
  Vcl.Direct2D,
  Vcl.GridChangeTracker,
  Vcl.GridFilterBuilder,
  Vcl.GridSelection,
  Vcl.GridStyleRules,
  Vcl.GridUndo,
  Vcl.HintWindow,
  Vcl.ScrollBarRenderer,
  Vcl.Mask,
  Vcl.Memo,
  Vcl.Printers,
  Vcl.PropertyTypes,
  Vcl.EditTarget,     { IEditTarget }
  Vcl.UIAProvider,
  Data.Export.Types;
{$ENDREGION}

resourcestring
  /// <summary>Filter of the file selection dialog of an ekImage cell.</summary>
  SGridImageFilter = '이미지 파일|*.bmp;*.png;*.jpg;*.jpeg;*.gif;*.ico|모든 파일|*.*';
  SGridFilterRebuildFormat = '필터 재구성 — 조건 %d개, 전체 %d행 중 %d행 통과';
  SGridFilterTreeRootNotGroup = '필터 트리 JSON 최상위가 그룹이 아닙니다 — 기존 트리를 유지합니다';
  SGridLookupKeyFieldNotFoundFormat = '룩업 키 필드를 찾지 못했습니다: "%s" (컬럼 %d)';
  SGridLookupDisplayFieldFallbackFormat = '룩업 표시 필드를 찾지 못해 키 필드를 씁니다: "%s"';
  SGridLookupListTruncatedFormat = '룩업 목록이 %d 행을 넘어 잘랐습니다 (컬럼 %d)';
  SGridLookupListEmptyFormat = '룩업 목록이 비었습니다 — 소스가 아직 열리지 않았을 수 있습니다 (컬럼 %d, 키 "%s")';
  SGridLookupListStoppedFormat = '룩업 목록이 %d 행 중 %d 행만 읽고 멈췄습니다 — dsEdit/dsInsert 중 커서 이동 거부로 추정 (컬럼 %d)';
  SGridPasteCellsChangedFormat = '붙여넣기 — %d개 셀 변경';
  SGridFilterCommitFormat = '필터 확정 col=%d accept=%s text="%s"';
  SGridFilterInputFormat = '필터 입력 col=%d text="%s"';
  SGridColorCountMismatch = 'GRID_COLOR_COUNT 가 TGridColors 멤버 수와 다릅니다';
  SGridPasteOverflowDroppedFormat = '붙여넣기: 행이 모자라 %d 줄을 버렸습니다 (OnPasteOverflow 로 받아 처리할 수 있습니다)';

const
  /// <summary>
  ///   NULL marker - kept equal to SCQueryResult.NULL_MARKER (FBDb).
  ///   The value is defined here to make the grid independent of FBDb (both must be synchronized if it changes).
  /// </summary>
  NullMarker = #1'NULL';
  WM_GRID_SHOWEDITOR = WM_USER + 100;
  /// <summary>
  ///   Internal message that defers starting the filter row edit until after MouseDown has ended.
  ///   WParam = column index. (Opening at once would lose focus back to the grid's SetFocus.)
  /// </summary>
  CM_SCGRID_FILTEREDIT = WM_USER + 101;

  /// <summary>
  ///   Number of members of <c>TGridColors</c>. All members are <c>TColor</c>, so it is scanned like an array to tell
  ///   which members the app changed (to avoid writing each member by hand).
  ///   Increase this value when adding members - an <c>Assert</c> in the implementation's <c>initialization</c>
  ///   catches a mismatch.
  /// </summary>
  GRID_COLOR_COUNT = 23;

  /// <summary>Side length of the fill handle (96 DPI logical value). The actual size is scaled by the current
/// DPI.</summary>
  FILL_HANDLE_SIZE_96 = 7;

  /// <summary>Amount one horizontal scroll arrow moves (px). The same width as the existing wheel and keyboard
/// movement.</summary>
  HSCROLL_STEP_96 = 40;

  /// <summary>Side of the detail expand toggle (96 DPI logical value).</summary>
  DETAIL_TOGGLE_SIZE_96 = 12;

type
  TCustomGrid = class;

  /// <summary>What the pressed mouse is doing in the grid - none, selecting cells, sizing column width or row height,
/// moving columns or rows.</summary>
  TGridPointerAction = (gpaNone, gpaSelectCells, gpaSizeColumn, gpaSizeRow, gpaMoveColumn, gpaMoveRow);

  /// <summary>
  ///   List of row numbers - keeps insertion order and answers <c>Contains</c> by hash (set of selected rows).
  /// </summary>
  /// <remarks>
  ///   Warning: after select all (Ctrl+A) it holds as many as there are rows. <c>TList.Contains</c> is linear, so
  ///   asking per row when drawing or copying would be O(rows × selection). Additions and removals keep a count table
  ///   in step through <c>TList</c>'s virtual <c>Notify</c>, so callers use it as a plain <c>TList</c>.
  /// </remarks>
  TGridRowList = class(TList<Integer>)
  private
    FCounts: TDictionary<Integer, Integer>;
  protected
    procedure Notify(const AItem: Integer; AAction: TCollectionNotification); override;
  public
    constructor Create;
    destructor Destroy; override;

    /// <summary>Whether the row is in the list - O(1).</summary>
    function  Contains(const AValue: Integer): Boolean; reintroduce;
  end;

  /// <summary>
  ///   Event by which the app supplies the value list to put in the filter drop-down.
  /// </summary>
  /// <remarks>
  ///   Warning: if the grid collects it itself in virtual mode it calls <c>OnGetCellText</c> as many times as there
  ///   are rows - with a million rows, one press of a filter arrow freezes the screen. It is always cheaper for
  ///   whoever holds the data (app, server) to extract it with <c>DISTINCT</c>.
  ///   <para>With <c>AHandled := True</c> the grid does not collect by itself.</para>
  /// </remarks>
  TGridFilterValuesEvent = procedure(ASender: TObject; ACol: Integer;
    AValues: TStrings; var AHandled: Boolean) of object;
  /// <summary>
  ///   Raised when a paste was truncated because there were not enough rows.
  /// </summary>
  /// <remarks>
  ///   Warning: if it truncated silently the user would move on believing it was pasted. Pasting 100 lines with only
  ///   20 going in does not show on screen - there is no way to know where the other 80 went.
  ///   <para>With <c>AAddRows := True</c> the grid creates the missing rows and pastes the rest (possible only in
  ///   internal mode).</para>
  /// </remarks>
  TGridPasteOverflowEvent = procedure(ASender: TObject; ADroppedLines: Integer;
    var AAddRows: Boolean) of object;

  /// <summary>A cell that a pasted value could not enter, and why.</summary>
  TGridRefusedCell = record
    Col: Integer;
    /// <summary>Data row.</summary>
    DataRow: Integer;
    /// <summary>The row visible on screen at paste time (from 0).</summary>
    ViewRow: Integer;
    /// <summary>The text that was to be pasted.</summary>
    Text: string;
    Reason: string;
  end;

  /// <summary>Some of the pasted values could not be entered. The rest have already gone in
/// (<see cref="Changed"/>).</summary>
  EGridPasteRefused = class(Exception)
  private
    FCells: TArray<TGridRefusedCell>;
    FChanged: Integer;
    FDroppedLines: Integer;
  public
    constructor Create(const AMessage: string; const ACells: TArray<TGridRefusedCell>; AChanged, ADroppedLines: Integer);

    /// <summary>Cells a value could not enter. The cell's value is unchanged.</summary>
    property Cells: TArray<TGridRefusedCell> read FCells;
    /// <summary>Number of cells whose value changed.</summary>
    property Changed: Integer read FChanged;
    /// <summary>Number of lines discarded for lack of rows to paste into. Counted only by the data grid.</summary>
    property DroppedLines: Integer read FDroppedLines;
  end;

  /// <summary>The data grid did not save several rows, or failed while saving and reverted all. No row changed.</summary>
  EGridRowsNotSaved = class(EGridPasteRefused)
  private
    FViewRow: Integer;
  public
    constructor Create(const AMessage: string; const ACells: TArray<TGridRefusedCell>; ADroppedLines, AViewRow: Integer);

    /// <summary>The row that could not be saved - the row visible on screen at the start (from 0). -1 if no single row is
/// at fault.</summary>
    property ViewRow: Integer read FViewRow;
  end;

  /// <summary>One cell when writing many cells at once.</summary>
  TGridCellWrite = record
    Col: Integer;
    /// <summary>Data row.</summary>
    DataRow: Integer;
    /// <summary>The row visible on screen when writing started (from 0).</summary>
    ViewRow: Integer;
    /// <summary>The text that was to be pasted.</summary>
    Text: string;
    /// <summary>Value to put in the cell. The code for a lookup column.</summary>
    Value: string;
  end;

  /// <summary>
  ///   Asks before the data grid modifies and saves several rows. With a handler, no confirm window appears.
  /// </summary>
  /// <param name="ARowCount">Number of rows whose values change.</param>
  /// <param name="ARefused">Cells that will not change because they did not accept the value, and why.</param>
  /// <param name="ADroppedLines">Number of lines that cannot be pasted for lack of rows.</param>
  /// <param name="ASave">Set True to save. The initial value is False, and with False nothing changes.</param>
  TGridConfirmSaveRowsEvent = procedure(ASender: TObject; ARowCount: Integer; const ARefused: TArray<TGridRefusedCell>;
    ADroppedLines: Integer; var ASave: Boolean) of object;

  /// <summary>Where cell values come from.</summary>
  TGridDataMode = (
    /// <summary>Held in an array inside the grid (default). Put and read with <c>Cells[]</c>.</summary>
    gdmInternal,
    /// <summary>
    ///   Asks <c>OnGetCellText</c> on every draw. Used to show large data without copying.
    /// </summary>
    gdmVirtual
  );

  /// <summary>Sort direction.</summary>
  TSortOrder = (
    /// <summary>Not sorted.</summary>
    soNone,
    /// <summary>Ascending.</summary>
    soAscending,
    /// <summary>Descending.</summary>
    soDescending
  );

  /// <summary>Kind of value a column holds. Used for sort comparison, default alignment and editor selection.</summary>
  TColumnType = (
    /// <summary>String (default). Compared lexicographically.</summary>
    ctText,
    /// <summary>Number. Compared by value and right aligned.</summary>
    ctNumber,
    /// <summary>Date and time.</summary>
    ctDate,
    /// <summary>Binary data. Not drawn as text.</summary>
    ctBlob,
    /// <summary>True/false. Drawn as a check mark.</summary>
    ctBoolean
  );

  /// <summary>When a check box cell can be pressed to change it.</summary>
  /// <remarks>
  ///   Warning: a check box for selecting is not "editing". Putting a selection check in a read-only grid is very
  ///   common, and if toggling is tied to the edit path it dies the moment <c>goReadOnly</c> is turned on - and since
  ///   the header master check is still alive, select all works while individual rows silently do not (a shape whose
  ///   cause is hard to find).
  /// </remarks>
  TGridCheckMode = (
    cmEdit,     /// Follows the edit path (default). Does not change if goReadOnly
    cmAlways,   /// Changes on click even in a read-only grid
    cmNever     /// Only displays
  );

  /// <summary>Where to align the header text.</summary>
  TGridTitleAlign = (
    gtaAuto,     /// Follows the column Alignment (default)
    gtaLeft,
    gtaCenter,
    gtaRight
  );

  /// <summary>How many presses start editing in this column's cells.</summary>
  /// <remarks>
  ///   One column overrides the grid wide <c>AutoEdit</c>. A column often edited, such as remarks, opens on one press,
  ///   and a column that must not open by mistake, such as a code, can need two presses.
  /// </remarks>
  TGridEditTrigger = (
    etDefault,   /// Follows the grid's AutoEdit (default)
    etClick,     /// Edit on one press
    etDblClick   /// Edit on two presses (double click, Enter, F2)
  );

  /// <summary>Whether this column's cells are merged vertically automatically between neighboring rows with the same
/// value.</summary>
  /// <remarks>
  ///   For columns where equal values come in a row when sorted, such as department or team. Merging is based on
  ///   screen order, so it changes with sort and filter.
  ///   <para><c>amEqualWithinLeft</c> is hierarchical merging - set it on the team column to merge teams only within
  ///   a department column. The same team name in another department does not merge across the department
  ///   boundary.</para>
  /// </remarks>
  TGridAutoMerge = (
    amNone,             /// Does not merge (default)
    amEqual,            /// Merges if the value equals the row above
    amEqualWithinLeft   /// Only when the value equals the row above and the automatic merge columns to the left are also merged for the two
/// rows
  );

  /// <summary>
  ///   Cell editor kind
  /// </summary>
  TEditorKind = (
    ekText,       // basic text (TGridTextEdit)
    ekCombo,      // drop-down combo box (PickList + free input)
    ekDropDown,   // drop-down only (choose only from PickList)
    ekCheckBox,   // YES/empty toggle (switches at once without an editor)
    ekSpin,       // numeric spin (Min/Max/Increment, ▲▼)
    ekDate,       // date + calendar drop-down (TDateTimePicker)
    ekProgress,   // progress bar (display only, read only)
    ekButton,     // cell button (OnCellButtonClick on click)
    ekMemo,       // multiline drop-down editor (TMemo in place)
    ekImage       // image (cell value = file path, display only and read only)
  );

  /// <summary>
  ///   NULL cell display style
  /// </summary>
  TNullStyle = (
    nsNone,       // shown as an empty cell (existing)
    nsText,       // <NULL> text only (NullFont color)
    nsHighlight   // red background + <NULL> text
  );

  /// <summary>
  ///   Cell merge range
  /// </summary>
  TMergeRange = record
    Col: Integer;       // anchor column
    Row: Integer;       // anchor row (visual)
    ColSpan: Integer;   // >= 1
    RowSpan: Integer;   // >= 1
  end;

  /// <summary>
  ///   Print layout computed in 96 DPI logical units - for the common print infrastructure (<c>Vcl.Printers</c>).
  /// </summary>
  /// <remarks>
  ///   Warning: the D2D canvas is made at printer resolution but knows the DPI and scales by itself, so here only the
  ///   same logical coordinates as drawing on screen are handled - the calculation that converted fonts to the target
  ///   PPI disappears entirely.
  /// </remarks>
  TGridPrintLayoutF = record
    /// <summary>Indexes of the printed (visible) columns.</summary>
    VisCols: TArray<Integer>;
    /// <summary>Print width of each column (logical units, distributed in proportion to the page width).</summary>
    ColWidths: TArray<Single>;
    RowH: Single;
    HeaderH: Single;
    FooterH: Single;
    TitleH: Single;
    /// <summary>Print area without margins (logical units).</summary>
    Content: TRectF;
    RowsPerPage: Integer;
    TotalPages: Integer;
  end;

  /// <summary>Aggregate function to show in the footer.</summary>
  TFooterFunction = (
    /// <summary>No aggregate (default).</summary>
    ffNone,
    /// <summary>Row count.</summary>
    ffCount,
    /// <summary>Sum.</summary>
    ffSum,
    /// <summary>Average.</summary>
    ffAverage,
    /// <summary>Maximum value.</summary>
    ffMax,
    /// <summary>Minimum value.</summary>
    ffMin
  );

  /// <summary>What the value of the field a cell shows is.</summary>
  TGridValueKind = (
    /// <summary>Neither number nor date - the cell's text is the value.</summary>
    gvkText,
    /// <summary>A number or date field that is empty (Null).</summary>
    gvkEmpty,
    /// <summary>Integer, currency, decimal.</summary>
    gvkDecimal,
    /// <summary>Real number.</summary>
    gvkReal,
    /// <summary>Date.</summary>
    gvkDate
  );

  /// <summary>Value of the field the cell shows. The cell's text is rounded to the format and cannot be used for
/// calculation.</summary>
  TGridCellValue = record
    Kind: TGridValueKind;
    /// <summary>Value of <c>gvkDecimal</c>.</summary>
    Exact: TDecimal;
    /// <summary>Value of <c>gvkReal</c>, or the <c>TDateTime</c> of <c>gvkDate</c>.</summary>
    Real: Double;
    /// <summary>Formatted text. Empty string if empty.</summary>
    /// <param name="AFormat">Format of <c>FormatFloat</c> or <c>FormatDateTime</c>.</param>
    function  Format(const AFormat: string): string;
    /// <summary>Unformatted text: numbers without separators, reals to 15 significant digits, dates as
/// <c>yyyy-mm-dd hh:nn:ss</c>.</summary>
    /// <param name="ADecimalPoint">Decimal point. A period for files, this PC's one for the clipboard.</param>
    function  PlainText(ADecimalPoint: Char = '.'): string;
    /// <summary>As a comparable number. False if empty, text or not a number (NaN).</summary>
    function  TryToDouble(out AValue: Double): Boolean;
  end;

  /// <summary>Sum of one column - used by both footer and group subtotals.</summary>
  /// <remarks>Only real fields are added in <c>Double</c>. The rest are added in decimal, correct to the last
  /// digit.</remarks>
  TGridTotal = record
    { Columns of real fields }
    IsReal: Boolean;
    Reals: TRealTotal;
    { Other columns }
    Exact: TDecimalTotal;
    /// <summary>Cells that could not be read as numbers (excluding blanks).</summary>
    Unread: Integer;
    /// <summary>Merges separately counted ones.</summary>
    procedure Merge(const AOther: TGridTotal);
    /// <summary>Text of sum, average, maximum and minimum. Empty string if nothing was counted.</summary>
    /// <param name="AFormat">Column format. If empty, thousands commas and up to two decimals.</param>
    function  Text(AFunction: TFooterFunction; const AFormat: string): string;
    /// <summary>Sum, average, maximum and minimum. <c>gvkEmpty</c> if nothing was counted.</summary>
    function  Value(AFunction: TFooterFunction): TGridCellValue;
  end;

  /// <summary>
  ///   Turns the aggregate function into a short label to attach in the footer.
  /// </summary>
  TFooterFunctionHelper = record helper for TFooterFunction
    /// <summary>'SUM', 'AVG', 'CNT', 'MAX', 'MIN'. Empty string for <c>ffNone</c>.</summary>
    /// <returns>Abbreviation of the aggregate kind.</returns>
    function ToString: string;
  end;

  /// <summary>What to draw in the left indicator column.</summary>
  TIndicatorMode = (
    /// <summary>Draws nothing (only the current row mark).</summary>
    imNone,
    /// <summary>Row number (from 1).</summary>
    imRowNumber
  );

  /// <summary>
  ///   Indicator row number display mode
  /// </summary>
  TIndicatorNumberMode = (
    inmAll,         // all row numbers
    inmInterval,    // at intervals (1, 5, 10, 15...)
    inmCurrentOnly  // current row only
  );

  /// <summary>
  ///   Indicator settings. Manages mode, number display, font and width together.
  /// </summary>
  TIndicator = class(TProperty)
  private
    FFont: TFont;
    FMode: TIndicatorMode;
    FNumberInterval: Integer;
    FNumberMode: TIndicatorNumberMode;
    FSelectAllOnHeaderClick: Boolean;
    FSelectColumnOnHeaderClick: Boolean;
    FWidth: Integer;

    procedure FontChanged(Sender: TObject);
    procedure SetMode(AValue: TIndicatorMode);
    procedure SetNumberInterval(AValue: Integer);
    procedure SetNumberMode(AValue: TIndicatorNumberMode);
    procedure SetWidth(AValue: Integer);
  public
    constructor Create(AOwner: TPersistent = nil); reintroduce;
    destructor Destroy; override;
    procedure Assign(ASource: TPersistent); override;

    /// <summary>
    ///   Indicator font
    /// </summary>
    property Font: TFont read FFont;
    /// <summary>
    ///   Indicator display mode (none / row number)
    /// </summary>
    property Mode: TIndicatorMode read FMode write SetMode;
    /// <summary>
    ///   Row number interval (inmInterval mode, default 5)
    /// </summary>
    property NumberInterval: Integer read FNumberInterval write SetNumberInterval;
    /// <summary>
    ///   Row number display mode (all / interval / current only)
    /// </summary>
    property NumberMode: TIndicatorNumberMode read FNumberMode write SetNumberMode;
    /// <summary>
    ///   Whether clicking the indicator header selects all (default: True)
    /// </summary>
    property SelectAllOnHeaderClick: Boolean read FSelectAllOnHeaderClick write FSelectAllOnHeaderClick;
    /// <summary>
    ///   Whether clicking a column header selects the whole column (default: True)
    /// </summary>
    property SelectColumnOnHeaderClick: Boolean read FSelectColumnOnHeaderClick write FSelectColumnOnHeaderClick;
    /// <summary>
    ///   Indicator column width (96 DPI logical value, default 40)
    /// </summary>
    property Width: Integer read FWidth write SetWidth;
  end;

  /// <summary>
  ///   Group property of grouping display options. Values are delegated to the owning grid's fields and setters.
  ///   (group-by-box band and close button, group summary, pinned group header, scrollbar group markers)
  /// </summary>
  TGridGrouping = class(TProperty)
  private
    FGrid: TCustomGrid;
    function  GetShowByBox: Boolean;
    function  GetShowByBoxCloseButton: Boolean;
    function  GetShowMarkers: Boolean;
    function  GetShowSummaries: Boolean;
    function  GetStickyHeaders: Boolean;
    procedure SetShowByBox(const AValue: Boolean);
    procedure SetShowByBoxCloseButton(const AValue: Boolean);
    procedure SetShowMarkers(const AValue: Boolean);
    procedure SetShowSummaries(const AValue: Boolean);
    procedure SetStickyHeaders(const AValue: Boolean);
  public
    constructor Create(AGrid: TCustomGrid); reintroduce;
  published
    /// <summary>
    ///   Shows a group box band above the column header. If True, the header and data area move down by the band
    ///   height (30px at 96 DPI). Dropping a column dragged from the header onto the band groups it with
    ///   GroupByColumn. Default: False.
    /// </summary>
    property ShowByBox: Boolean read GetShowByBox write SetShowByBox default False;
    /// <summary>
    ///   Shows a close button on the right of the group-by-box band. Highlighted on hover, and clicking it removes all
    ///   groups (ClearGrouping). Appears only when ShowByBox=True and there is at least one group. Default: False.
    /// </summary>
    property ShowByBoxCloseButton: Boolean read GetShowByBoxCloseButton write SetShowByBoxCloseButton default False;
    /// <summary>
    ///   Shows on group header rows each group's aggregate summary (reusing the columns' FooterFunction) aligned to
    ///   the column positions. Only columns whose FooterFunction is not ffNone, excluding the grouping column. No
    ///   effect if not grouped. Default: True.
    /// </summary>
    property ShowSummaries: Boolean read GetShowSummaries write SetShowSummaries default True;
    /// <summary>
    ///   While scrolling in a grouped state, pins the header of the group the top visible row belongs to at the top
    ///   of the data area (nested groups stack per level). Default: False.
    /// </summary>
    property StickyHeaders: Boolean read GetStickyHeaders write SetStickyHeaders default False;
    /// <summary>
    ///   In a grouped state, marks the start position of each group (level 0) on the vertical scrollbar track. Group
    ///   boundaries in the whole data can be seen at a glance. Default: True.
    /// </summary>
    property ShowMarkers: Boolean read GetShowMarkers write SetShowMarkers default True;
  end;

  /// <summary>Cell coordinates (Col, Row). The actual definition is in <c>Vcl.GridSelection</c>.</summary>
  TCellCoord = Vcl.GridSelection.TCellCoord;
  /// <summary>Rectangular cell range. The actual definition is in <c>Vcl.GridSelection</c>.</summary>
  TGridRange = Vcl.GridSelection.TGridRange;

  /// <summary>Selection unit.</summary>
  /// <remarks>
  ///   <c>smCell</c> is always one cell (ignores <c>goMultiSelect</c>).
  ///   <c>smRow</c> is by row, and <c>goMultiSelect</c> turns on multiple rows.
  ///   <c>smRange</c> is Excel style range selection and is always multiple.
  /// </remarks>
  TSelectionMode = (
    smCell,
    smRow,
    smRange
  );

  /// <summary>
  ///   Scrollbar display mode.
  ///   sbsOverlay: does not take up content area (overlay) and is shown only when content overflows and the mouse is
  ///   over the grid (auto hide).
  /// </summary>
  TScrollBarStyle = (
    sbsAuto,
    sbsAlways,
    blsNone,
    sbsOverlay
  );

  /// <summary>How much of the screen to include when exporting.</summary>
  /// <remarks>
  ///   Warning: by default nothing is on - only data rows are output.
  ///   Even if you group by region, see subtotals and then export, a flat list without grouping or subtotals comes out
  ///   - that is the contract, and it must stay so that existing users do not break.
  ///   <para>If you need the same shape as the screen, choose and turn it on here.</para>
  /// </remarks>
  TGridExportOption = (
    /// <summary>Outputs group header rows (in the first column <c>Title: value (count)</c>).</summary>
    geoGroupHeaders,
    /// <summary>Outputs group subtotal rows (values in columns with aggregates).</summary>
    geoGroupFooters,
    /// <summary>Outputs one grand total row at the very end (based on <c>FooterFunction</c>).</summary>
    geoTotals
  );
  /// <summary>Elements to add to the export (set of <see cref="TGridExportOption"/>).</summary>
  TGridExportOptions = set of TGridExportOption;

  /// <summary>One grid behavior or display switch.</summary>
  TGridOption = (
    /// <summary>Blocks editing.</summary>
    goReadOnly,
    /// <summary>Allows sorting by pressing the header. Off by default.</summary>
    /// <remarks>
    ///   Warning: it is opt-in. Pressing a header changing the table's order is an irreversible kind of surprise - in
    ///   tables where input order has meaning (work order, voucher line numbers), pressing it carelessly destroys that
    ///   meaning, and undo does not bring it back.
    ///   <para>Turn it on only on screens where the order may change.</para>
    /// </remarks>
    goSorting,
    /// <summary>Allows using the header filter button. Off by default.</summary>
    /// <remarks>
    ///   Warning: it is opt-in. A filter hides rows - a user who filtered without knowing it was on thinks the data
    ///   disappeared. Turn it on only on screens that use filters.
    ///   <para>For columns with many distinct values, see also <see cref="FilterValueLimit"/> and
    ///   <see cref="OnGetFilterValues"/>.</para>
    /// </remarks>
    goFiltering,
    /// <summary>Allows changing column width by dragging the header boundary.</summary>
    goColResize,
    /// <summary>Allows selecting several rows together.</summary>
    goMultiSelect,
    /// <summary>Paints every other row in a different background color.</summary>
    goAlternateRows,
    /// <summary>Draws grid lines.</summary>
    goGridLines,
    /// <summary>Continues the vertical grid lines below the last row.</summary>
    goGridLinesFullHeight,

    /// <summary>
    ///   Draws only horizontal grid lines (must be turned on together with <c>goGridLines</c>).
    /// </summary>
    /// <remarks>
    ///   Warning: in a number table, vertical lines break the eye's reading of digits - scanning amounts up and down,
    ///   the vertical line interrupts every time. With only horizontal lines rows are easy to follow and columns are
    ///   told apart by alignment alone.
    ///   <para>Existing screens do not change - it is an additive option that changes things only when turned on.</para>
    /// </remarks>
    goGridLinesHorzOnly,
    /// <summary>
    ///   Does not draw the border of the current row or cell. Off by default (= the border is drawn).
    /// </summary>
    /// <remarks>
    ///   Turn it on in tables where the selection background already says "this line now", as with <c>smRow</c>.
    ///   In quote or watch list panels with low row height and many rows, a 1px rectangle mixes with grid lines and
    ///   group lines and rows look cut.
    ///   <para>Warning: do not turn it on with <c>smCell</c> - in that mode this border is the only mark of the current
    ///   cell, so turning it off makes it impossible to know where input goes.</para>
    ///   <para>Warning: it cannot be turned off through the theme. On the selected line the border color changes from
    ///   <c>grid.focus.border</c> to <c>SelectionFont</c> (text color), so matching that color to the background
    ///   makes even the text disappear. Hence it is exposed as a switch, not a color.</para>
    ///   <para>The range selection border (<c>PaintSelectionBorder</c>) is separate - this option applies only to the
    ///   current row or cell border.</para>
    /// </remarks>
    goHideFocusRect,
    /// <summary>Draws the outer border of the control.</summary>
    goBorder,
    /// <summary>Shows the left indicator column.</summary>
    goIndicator,
    /// <summary>Points at the current row with an arrow.</summary>
    goRowPointer,
    /// <summary>
    ///   Typing a character jumps to the row starting with it in the current column (incremental search).
    /// </summary>
    /// <remarks>
    ///   Warning: when on, typing is search, not starting an edit - the two cannot be used together in an editable
    ///   grid. Suits grids used as lists (read only).
    ///   <para>Pressing the same character repeatedly cycles to the next candidate, and after 1 second the collected
    ///   characters are discarded (the Windows list convention).</para>
    ///   <para>Warning: a different feature from <see cref="TCustomGrid.ShowFindPanel"/> - that one highlights every
    ///   match of the text typed in the find box, while this one moves rows.</para>
    /// </remarks>
    goIncrementalSearch
  );

  /// <summary>Set of <see cref="TGridOption"/>.</summary>
  TGridOptions = set of TGridOption;

  /// <summary>
  ///   One sort level. Stacking several compares in order 1st, then 2nd (the next level is looked at only when the
  ///   earlier values are equal).
  /// </summary>
  TSortKey = record
    /// <summary>Index of the column to sort by.</summary>
    ColIndex: Integer;
    /// <summary>Sort direction.</summary>
    Order: TSortOrder;
  end;

  /// <summary>
  ///   Column filter. Manages the list of values to exclude.
  /// </summary>
  TColumnFilter = class
    ColIndex: Integer;
    Active: Boolean;
    ExcludedValues: TDictionary<string, Boolean>;
    constructor Create(AColIndex: Integer);
    destructor Destroy; override;
  end;

  /// <summary>Brightness of the grid color palette.</summary>
  TGridTheme = (
    /// <summary>Dark background.</summary>
    gtDark,
    /// <summary>Light background.</summary>
    gtLight
  );

  /// <summary>
  ///   Color set the grid uses. If not specified it is filled from the global theme.
  /// </summary>
  TGridColors = record
    AltRow: TColor;
    Background: TColor;
    FocusRect: TColor;
    FontColor: TColor;
    GridLine: TColor;
    HeaderBg: TColor;
    DeletedFont: TColor;
    IndicatorModified: TColor;
    InsertedBg: TColor;
    HeaderFont: TColor;
    HeaderLine: TColor;
    NavBarBg: TColor;
    NavBarBorder: TColor;
    NavBarText: TColor;
    ModifiedBg: TColor;
    NullBg: TColor;
    NullFont: TColor;
    /// <summary>Guide and secondary text that is not a value (empty table, filter row, new item row, second line, preview
/// line).</summary>
    HintFont: TColor;
    ScrollThumb: TColor;
    ScrollThumbHover: TColor;
    ScrollTrack: TColor;
    Selection: TColor;
    SelectionFont: TColor;
  end;


  /// <summary>
  ///   Event by which the app supplies text for the preview band below a row.
  /// </summary>
  /// <param name="Sender">The grid.</param>
  /// <param name="ADataRow">Data row index - points to the same record even when sorted or filtered.</param>
  /// <param name="AText">Text to draw in the band. If left empty the band of that row looks empty.</param>
  TGetRowPreviewEvent = procedure(Sender: TObject; ADataRow: Integer; var AText: string) of object;

  TGetCellTextEvent = procedure(Sender: TObject; ACol, ARow: Integer; var AText: string) of object;
  TSetCellTextEvent = procedure(Sender: TObject; ACol, ARow: Integer; const AText: string) of object;
  THeaderClickEvent = procedure(Sender: TObject; ACol: Integer) of object;
  THeaderRightClickEvent = procedure(Sender: TObject; ACol: Integer; const AScreenPt: TPoint; var AHandled: Boolean) of object;
  TCellClickEvent = procedure(Sender: TObject; ACol, ARow: Integer) of object;
  /// <summary>Asks the number of detail rows attached to a master row. 0 means nothing to expand.</summary>
  /// <remarks>
  ///   Warning: <c>AMasterRow</c> is a data row - the app sees the same record even when sorted or filtered. If the
  ///   view row were passed, the app would have to know the sort state, and every time the grid changed the sort the
  ///   app's cache would go wrong.
  /// </remarks>
  TGridDetailCountEvent = procedure(Sender: TObject; AMasterRow: Integer;
    var ACount: Integer) of object;

  /// <summary>Asks the display text of a detail cell.</summary>
  TGridDetailTextEvent = procedure(Sender: TObject; AMasterRow, ADetailRow,
    ACol: Integer; var AText: string) of object;
  /// <summary>When dragging the fill handle ends - the app does the actual filling.</summary>
  /// <remarks>
  ///   Warning: the grid does not touch values. What to fill and how (copy or arithmetic series, how many days to add
  ///   to dates) is the app's domain rule, not for the component to decide.
  ///   <c>ATarget</c> includes <c>ASource</c> - subtract it if you want only the newly filled cells.
  ///
  ///   <c>AShift</c> carries the modifier keys held when the drag started. Excel tells "copy" and "series fill" apart
  ///   with Ctrl, but which does what is the app's decision.
  ///
  ///   The grid wraps this call in an undo batch, so values written to <c>Cells</c> here are undone together with one
  ///   Ctrl+Z.
  /// </remarks>
  TGridFillRangeEvent = procedure(Sender: TObject; const ASource, ATarget: TGridRange;
    AShift: TShiftState) of object;
  TNextCellEvent = procedure(Sender: TObject; AFromCol, AFromRow: Integer; ABackwards: Boolean;
    var ACol, ARow: Integer) of object;
  TCanEditEvent = procedure(Sender: TObject; ACol, ARow: Integer; var ACanEdit: Boolean) of object;
  /// <param name="ARow">Data row index.</param>
  /// <param name="AEditor">The control over the cell: a <c>TComboBox</c>, a <c>TButtonEdit</c> … A text cell's is a <c>TMaskEdit</c>, for <c>TEdit</c> too.</param>
  TPrepareEditorEvent = procedure(Sender: TObject; ACol, ARow: Integer; AEditor: TControl) of object;
  /// <summary>Asks whether a check cell can be changed in this row. If False it is drawn faint and left out of clicks
/// and header select all.</summary>
  /// <param name="ADataRow">Data row index.</param>
  TCanCheckEvent = procedure(Sender: TObject; ACol, ADataRow: Integer; var ACanCheck: Boolean) of object;
  /// <summary>The user changed a check in a check column - whether one cell or header select all, reported
/// once.</summary>
  /// <param name="ACol">Column whose check changed.</param>
  TGridCheckChangeEvent = procedure(Sender: TObject; ACol: Integer) of object;
  TSortCompareEvent = procedure(Sender: TObject; ACol, ARow1, ARow2: Integer; var ACompare: Integer) of object;
  /// <summary>
  ///   Event that leaves sorting entirely to the app. <c>AMap</c> is an array of data row numbers in display order;
  ///   put it in the new order and return it, and the grid draws it as is.
  /// </summary>
  /// <remarks>
  ///   Warning: <see cref="TSortCompareEvent"/> works pair by pair, so it only swaps the comparison while the grid
  ///   does the sorting - in virtual mode with 100,000 rows <c>OnGetCellText</c> is called roughly N log N × 2
  ///   times. In a structure where the server already sorts with <c>ORDER BY</c>, that work is entirely wasted.
  ///   <para>With <c>AHandled := True</c> the grid does not sort and uses the given order as is. Setting only True
  ///   without touching the array gives "the original order".</para>
  /// </remarks>
  TGridSortRowsEvent = procedure(Sender: TObject; const AKeys: TArray<TSortKey>;
    var AMap: TArray<Integer>; var AHandled: Boolean) of object;
  /// <summary>State of a cell (Delphi's <c>Vcl.Grids.TGridDrawState</c>) - received by
/// <c>TDBGrid.OnDrawColumnCell</c>.</summary>
  TGridDrawStateKind = (gdSelected, gdFocused, gdFixed, gdRowSelected, gdHotTrack, gdPressed);
  TGridDrawState = set of TGridDrawStateKind;

  TDrawCellEvent = procedure(Sender: TObject; AD2D: TD2DCanvas; ACol, ARow: Integer; ARect: TRect; var AHandled: Boolean) of object;

  /// <summary>What to write in column headers.</summary>
  TGridHeaderStyle = (
    /// <summary>Column title only (default).</summary>
    ghsTitle,
    /// <summary>Excel style column letters only - <c>A</c>, <c>B</c>, <c>C</c> ...</summary>
    ghsLetter,
    /// <summary>Column letter and title together - <c>A · Owner</c>.</summary>
    ghsBoth
  );

  /// <summary>
  ///   Asks for the cell format in virtual mode. Fill the <c>Flags</c> of <paramref name="AStyle"/> only for cells
  ///   that get formatting.
  /// </summary>
  /// <remarks>
  ///   Warning: called on every draw as many times as there are visible cells - do not compute or query here; answer
  ///   with values already at hand.
  /// </remarks>
  TGetCellStyleEvent = procedure(Sender: TObject; ACol, ADataRow: Integer;
    var AStyle: TGridCellStyle) of object;
  TDrawIndicatorEvent = procedure(Sender: TObject; AD2D: TD2DCanvas; ARow: Integer; ARect: TRect; var AHandled: Boolean) of object;
  TGetRowHeightEvent = procedure(Sender: TObject; ARow: Integer; var AHeight: Integer) of object;
  TEditEvent = procedure(Sender: TObject; ACol, ARow: Integer; var AHandled: Boolean) of object;
  /// <summary>Right before the editor value is written to the cell - the app may reject it by business rules.</summary>
  /// <param name="ADataRow">Data row index (the same record regardless of sort and filter).</param>
  /// <param name="AValue">Stored value returned by the editor (the code for lookup columns).</param>
  /// <param name="AErrorText">Reason for rejection. If left empty, the default text.</param>
  /// <param name="AAccept">If set to False the editor stays open and shows the reason.</param>
  TValidateEditEvent = procedure(Sender: TObject; ACol, ADataRow: Integer; const AValue: string;
    var AErrorText: string; var AAccept: Boolean) of object;
  /// <summary>Right after the value has gone into the cell. The place to hook saving, recalculation and updating other
/// cells.</summary>
  /// <param name="ADataRow">Data row index.</param>
  TEditCommittedEvent = procedure(Sender: TObject; ACol, ADataRow: Integer;
    const AOldValue, ANewValue: string) of object;
  TCellButtonEvent = procedure(Sender: TObject; ACol, ARow: Integer) of object;

  /// <summary>The app fills the lookup list itself. Entries have the form <c>'CODE=name'</c>.</summary>
  /// <param name="ACol">Target column index.</param>
  /// <param name="AList">List to fill. Empty on entry.</param>
  TGridLookupEvent = procedure(Sender: TObject; ACol: Integer; AList: TStrings) of object;

  /// <summary>
  ///   The user is trying to change row order by dragging the indicator. In virtual mode it is a request to move it
  ///   for them.
  /// </summary>
  /// <param name="AFrom">Row where the drag started (screen index).</param>
  /// <param name="ATo">Row where it was dropped (screen index).</param>
  /// <param name="AHandled">Set <c>True</c> if the app actually moved it.</param>
  /// <remarks>
  ///   Warning: in virtual mode (<c>gdmVirtual</c>) the grid does not own the rows, so it cannot move them itself.
  ///   But blocking dragging altogether would also remove the way for the owner to move them - so it only requests,
  ///   and the app does the actual move. <c>AllowRowMove</c> has meaning in virtual mode only with this event
  ///   attached.
  ///   <para>The app moves its own data, sets <c>AHandled := True</c> and if needed calls <c>Invalidate</c> to redraw.
  ///   Leaving <c>False</c> treats it as if nothing happened (nothing is left in the undo history either).</para>
  /// </remarks>
  TGridRowMoveRequestEvent = procedure(Sender: TObject; AFrom, ATo: Integer;
    var AHandled: Boolean) of object;

  /// <summary>
  ///   Information bundle the in-place editor needs to edit one cell.
  /// </summary>
  /// <remarks>
  ///   Warning: it is for detaching the editor from the column. Passing the whole <see cref="TGridColumn"/> would
  ///   keep controls that do not use the "row = record" axis (vertical grid and so on) from reusing the same editor.
  ///   It holds only the properties the editor actually reads.
  ///
  ///   <para>Warning: <c>LookupList</c>/<c>PickList</c> are held by reference only - not owned, and not guaranteed
  ///   valid after the <c>Activate</c> call ends. Values the editor uses later must be copied by value.</para>
  /// </remarks>
  TInplaceEditContext = record
    Alignment: TAlignment;
    ColumnType: TColumnType;
    DisplayFormat: string;
    EditMask: string;
    EditorKind: TEditorKind;
    /// <summary>Name of a custom editor (<see cref="TGridColumn.EditorName"/>). Empty means EditorKind was used.</summary>
    EditorName: string;
    /// <summary>Whether to commit as soon as something is picked from the list
/// (<see cref="TGridColumn.CommitOnPick"/>).</summary>
    CommitOnPick: Boolean;
    Increment: Double;
    LookupList: TStrings;
    { Only the side the app set is a range. MinValue or MaxValue of an unset side has no meaning }
    HasMaxValue: Boolean;
    HasMinValue: Boolean;
    MaxValue: Double;
    MinValue: Double;
    PickList: TStrings;
  end;

  /// <summary>A column's (row's) <c>MinValue</c> and <c>MaxValue</c>, and whether the app set them.</summary>
  /// <remarks>
  ///   Warning: even unset they read as 0 and 100 (the range a progress bar draws). Blocking typed values with those
  ///   numbers would let a limit nobody set change the value, so the number editor looks only at the set side.
  /// </remarks>
  TCellLimits = record
  private
    FMax: Double;
    FMaxGiven: Boolean;
    FMin: Double;
    FMinGiven: Boolean;
    procedure SetMax(AValue: Double);
    procedure SetMin(AValue: Double);
  public
    /// <summary>Reverts to the unset 0..100.</summary>
    procedure Reset;
    /// <summary>Records the range for the editor to see. If the two are equal there is no range.</summary>
    procedure PutInto(var AContext: TInplaceEditContext);
    property Max: Double read FMax write SetMax;
    property MaxGiven: Boolean read FMaxGiven;
    property Min: Double read FMin write SetMin;
    property MinGiven: Boolean read FMinGiven;
  end;

  /// <summary>When to show the cell tooltip.</summary>
  TCellHintMode = (
    /// Not shown (default).
    chmNone,
    /// Only when the text is truncated. Same rule as the header tooltip.
    chmWhenTruncated,
    /// Always shown.
    chmAlways
  );

  /// <summary>
  ///   One grid column. Created and edited in the collection editor of the form designer.
  /// </summary>
  /// <remarks>
  ///   Gathers screen display (<see cref="Title"/>, <see cref="Width"/>), value interpretation
  ///   (<see cref="ColumnType"/>), editor selection (<see cref="EditorKind"/>) and aggregation
  ///   (<see cref="FooterFunction"/>) in one place.
  /// </remarks>
  TGridColumn = class(TCollectionItem)
  private
    FAlignment: TAlignment;
    FAutoMerge: TGridAutoMerge;
    FCheckExclusive: Boolean;
    FCheckKeyColumn: Integer;
    FCheckMode: TGridCheckMode;
    FCheckOnSpace: Boolean;
    { Keys of checked rows (values of the column CheckKeyColumn points to). Created at the first check. }
    FCheckedKeys: TDictionary<string, Boolean>;
    FCommitOnPick: Boolean;
    FTitleAlignment: TGridTitleAlign;
    FAutoWidth: Boolean;
    FCanGroup: Boolean;
    FColumnType: TColumnType;
    FDisplayFormat: string;
    FEditorKind: TEditorKind;
    FEditorName: string;
    FImeMode: TImeMode;
    FEditMask: string;
    FEditTrigger: TGridEditTrigger;
    FFilterable: Boolean;
    FFooterBold: Boolean;
    FFooterFunction: TFooterFunction;
    FFooterText: string;
    FHeaderDiagonal: Boolean;
    FHeaderGroup: string;
    FMinWidth: Integer;
    FSubTextColor: TColor;
    FSubTextColumn: Integer;
    FSubTextFontDelta: Integer;
    FLookupList: TStrings;
    FLookupCursor: IDataCursor;
    FLookupDisplayField: string;
    FLookupKeyField: string;
    { Warning: whether the list has been settled. Count cannot tell "a truly empty source" from "not yet read", so looking
      at Count would read it again on every paint. }
    FLookupLoaded: Boolean;
    { Warning: whether we filled that list (cursor, event). A list the app put in by hand must not be deleted. }
    FLookupOwned: Boolean;
    { Code to LookupList index (the first entry wins - same as IndexOfName). Discarded when the list changes. }
    FLookupIndex: TDictionary<string, Integer>;
    FLookupIndexCount: Integer;
    FLookupIndexMode: string;
    FPickList: TStrings;
    FReadOnly: Boolean;
    FSearchable: Boolean;
    FCellHintMode: TCellHintMode;
    FShowCellHint: Boolean;
    FShowHeaderCheckBox: Boolean;
    FSortable: Boolean;
    FSortOrder: TSortOrder;
    FDataField: string;
    FTitle: string;
    FVisible: Boolean;
    FWidth: Integer;
    FButtonCaption: string;
    FIncrement: Double;
    FLimits: TCellLimits;

    function  GetMaxValue: Double;
    function  GetMinValue: Double;
    function  IsMaxValueStored: Boolean;
    function  IsMinValueStored: Boolean;
    procedure SetMaxValue(AValue: Double);
    procedure SetMinValue(AValue: Double);
    procedure SetLookupList(AValue: TStrings);
    procedure SetSubTextColor(AValue: TColor);
    procedure SetSubTextColumn(AValue: Integer);
    procedure SetSubTextFontDelta(AValue: Integer);
    procedure SetCheckKeyColumn(AValue: Integer);
    { Changes the check of one key. True if actually changed - notifying is the caller's job. }
    function  StoreKeyCheck(const AKey: string; AChecked: Boolean): Boolean;
    { The remembered checks were changed by code - makes the header state cache stale and repaints. }
    procedure CheckedKeysChanged;
    function  GetKeyChecked(const AKey: string): Boolean;
    procedure SetKeyChecked(const AKey: string; AValue: Boolean);
    procedure SetLookupCursor(const AValue: IDataCursor);
    procedure SetLookupDisplayField(const AValue: string);
    procedure SetLookupKeyField(const AValue: string);
    procedure SetPickList(AValue: TStrings);
    function  GetGrid: TCustomGrid;
    function  GetEditable: Boolean;
    procedure SetImeMode(AValue: TImeMode);
    procedure SetAlignment(AValue: TAlignment);
    procedure SetAutoMerge(AValue: TGridAutoMerge);
    procedure SetColumnType(AValue: TColumnType);
    procedure SetDataField(const AValue: string);
    procedure SetFooterBold(AValue: Boolean);
    procedure SetFooterFunction(AValue: TFooterFunction);
    procedure SetDisplayFormat(const AValue: string);
    procedure SetFooterText(const AValue: string);
    procedure SetHeaderGroup(const AValue: string);
    procedure SetTitle(const AValue: string);
    procedure SetVisible(AValue: Boolean);
    procedure SetWidth(AValue: Integer);
    /// <summary>Invalidates the lookup cache. Deletes only lists we filled.</summary>
    procedure InvalidateLookup;
    /// <summary>Marks the lookup list as settled.</summary>
    /// <param name="AOwned">True if we (cursor, event) filled it, False if the app put it in.</param>
    procedure SetLookupLoaded(AOwned: Boolean);
    procedure LookupListChanged(ASender: TObject);
    function  LookupIndexKey(const AName: string): string;
    function  LookupIndexMode: string;
    /// <summary>Finds the display value of a code in LookupList - decides the same as IndexOfName, but with a
/// dictionary.</summary>
    /// <remarks>
    ///   Warning: calling IndexOfName (linear + locale comparison) per cell takes seconds for 100,000 cells with a
    ///   1,000 item list. Case insensitivity folds with AnsiUpperCase/UpperCase following the list's CaseSensitive and
    ///   UseLocale. Characters that locale comparison considers equal besides case (ignorable characters and so on)
    ///   are distinguished by the dictionary, so it can rarely differ from IndexOfName - in practice not in code
    ///   values.
    /// </remarks>
    function  FindLookupDisplay(const AValue: string; out ADisplay: string): Boolean;
  protected
    procedure SetIndex(AValue: Integer); override;
    function  GetDisplayName: string; override;
  public
    constructor Create(ACollection: TCollection); override;
    destructor Destroy; override;

    procedure Assign(ASource: TPersistent); override;
    /// <summary>Moves this column into a context for the in-place editor.</summary>
    /// <returns>A value bundle holding only the properties the editor reads.</returns>
    function  ToEditContext: TInplaceEditContext;

    /// <summary>
    ///   Keys of the checked rows - only rows now in the grid, in data row order (<see cref="CheckKeyColumn"/>).
    /// </summary>
    /// <returns>Array of keys. Empty array if the column does not remember by key.</returns>
    /// <remarks>
    ///   Warning: even if remembered, keys not in the current list are not returned - if rows that disappeared from
    ///   the screen after the query condition changed were also processed as "selected" (delete, bulk change), rows
    ///   the user did not see would change.
    ///   Rows hidden by the grid's filter are rows in the grid, so they are included - same as an ordinary check
    ///   column.
    /// </remarks>
    function  CheckedKeys: TArray<string>;
    /// <summary>Changes the checks to only these keys (clears all first). Empty keys are discarded.</summary>
    procedure SetCheckedKeys(const AKeys: TArray<string>);
    /// <summary>Clears all remembered checks (including keys not in the list).</summary>
    procedure ClearCheckedKeys;
    /// <summary>Forgets checks of keys not now in the grid - so that after re-querying, rows that disappeared and came
/// back do not appear checked.</summary>
    procedure ForgetAbsentCheckedKeys;
    /// <summary>Whether the row of that key is checked. Writing changes the check of that key (remembered even if the row
/// is not there now).</summary>
    property KeyChecked[const AKey: string]: Boolean read GetKeyChecked write SetKeyChecked;
    /// <summary>
    ///   Whether the column's cells can be edited now: neither the grid nor the column is read-only and, in a data
    ///   grid, the field can be written (not read-only, calculated or looked up). False without a grid.
    /// </summary>
    /// <remarks>To forbid editing set <see cref="ReadOnly"/>. One cell can still be refused in <c>OnCanEdit</c>.</remarks>
    property Editable: Boolean read GetEditable;

    /// <summary>The grid this column belongs to. nil if the collection is not attached yet.</summary>
    property Grid: TCustomGrid read GetGrid;
    /// <summary>
    ///   Current sort direction of this column. Sorting is decided by <see cref="TCustomGrid.SortKeys"/>.
    /// </summary>
    property SortOrder: TSortOrder read FSortOrder write FSortOrder;
    /// <summary>
    ///   Cursor to read the lookup list from. A dataset, JSON or REST source all attach the same way.
    ///   It works only when set together with <see cref="LookupKeyField"/>.
    /// </summary>
    /// <remarks>
    ///   Warning: only a reference is held. Being an interface it is reference counted, so even if the app releases
    ///   the cursor it stays alive while the column holds it. It is released only when nil is put in or the column
    ///   goes away.
    ///   Warning: if <see cref="LookupList"/> was filled by hand, that one wins - the cursor is not read.
    ///   Warning: the list is read once, when first needed - for a dataset attach it after <c>Open</c>,
    ///   or if opened later call <see cref="TCustomGrid.RefreshLookup"/>.
    /// </remarks>
    property LookupCursor: IDataCursor read FLookupCursor write SetLookupCursor;
    /// <summary>Name of the field holding the value to store (case insensitive).</summary>
    property LookupKeyField: string read FLookupKeyField write SetLookupKeyField;
    /// <summary>Name of the field holding the value to show on screen. If empty the key field is used.</summary>
    property LookupDisplayField: string read FLookupDisplayField write SetLookupDisplayField;
    /// <summary>Whether the lookup list has already been settled.</summary>
    property LookupLoaded: Boolean read FLookupLoaded;
    /// <summary>Delphi name of <c>DataField</c> (<c>Columns[I].FieldName</c> of <c>TDBGrid</c>).</summary>
    property FieldName: string read FDataField write SetDataField;
  published
    /// <summary>Horizontal alignment of cell text (default left). Number columns are usually set to right.</summary>
    property Alignment: TAlignment read FAlignment write SetAlignment default taLeftJustify;
    /// <summary>
    ///   Whether to merge this column's cells vertically between neighboring rows with the same value (default
    ///   <c>amNone</c>).
    /// </summary>
    /// <remarks>
    ///   <para>Merging is recomputed for the visible rows on every draw - it follows sort, filter and grouping, and is
    ///   broken at group headers and the new item row. Empty values are not merged together.</para>
    ///   <para>Warning: editing a merged cell puts the same value into all rows of that range (one undo step).
    ///   Changing only the anchor cell would split the merge at once and reveal the old values in the other
    ///   rows.</para>
    ///   <para>Warning: ignored in grids that stack columns in several lines (<c>RowLineCount &gt; 1</c>) - merging in
    ///   that layout happens only in the lattice inside a row.</para>
    ///   <para>Can be used together with manual <c>MergeCells</c>. Where both cover the same cell, manual wins.</para>
    /// </remarks>
    property AutoMerge: TGridAutoMerge read FAutoMerge write SetAutoMerge default amNone;

    /// <summary>
    ///   When an <c>ekCheckBox</c> cell can be pressed to change it. Default <c>cmEdit</c>.
    /// </summary>
    /// <remarks>
    ///   To put a selection check in a read-only grid, set <c>cmAlways</c> - no need to open the whole grid for
    ///   editing.
    ///   <para>Warning: <c>cmAlways</c> overrides both <c>goReadOnly</c> and the column's <c>ReadOnly</c>.
    ///   That is the very purpose of this value.</para>
    /// </remarks>
    property CheckMode: TGridCheckMode read FCheckMode write FCheckMode default cmEdit;
    /// <summary>
    ///   If True only one row is on in this column (radio). Turning one row on turns off the other row that was on.
    /// </summary>
    /// <remarks>
    ///   For columns where one is chosen among many, such as "main contact" or "default address". The glyph is drawn
    ///   round.
    ///   <para>Warning: pressing the row that is on does not turn it off - like a radio. To empty it, clear the value
    ///   with Delete.</para>
    ///   <para>Warning: header select all (<c>ShowHeaderCheckBox</c>) is ignored - turning everything on is
    ///   meaningless.</para>
    ///   <para>Turning off the other rows is also reported per row through <see cref="TCustomGrid.OnEditCommitted"/>,
    ///   and they are undone together in one undo step.</para>
    /// </remarks>
    property CheckExclusive: Boolean read FCheckExclusive write FCheckExclusive default False;
    /// <summary>
    ///   When checks are remembered by the row's key, the number of the column holding that key. Default <c>-1</c>
    ///   (not remembered - the check is the cell value).
    /// </summary>
    /// <remarks>
    ///   When given, this check column does not use the cell value - a check means "the row's key is in the set of
    ///   checked keys". So even when a re-query replaces all rows, rows with the same key appear checked. Used for
    ///   selection check columns (with <c>CheckMode = cmAlways</c>).
    ///   <para>Read and clear with <see cref="CheckedKeys"/> and <see cref="ClearCheckedKeys"/>; when the user changes
    ///   them, <see cref="TCustomGrid.OnCheckChange"/>.</para>
    ///   <para>Warning: a row with an empty key cannot be checked - non-record rows such as total rows drop out that
    ///   way (and out of header select all). Block rows that have a key but must be left out with
    ///   <see cref="TCustomGrid.OnCanCheck"/>.</para>
    ///   <para>Warning: a check is not data but a selection mark - it is not kept in undo or change tracking.</para>
    ///   <para>Warning: pointing at itself, an out of range number or another check column that remembers by key
    ///   counts as none.</para>
    /// </remarks>
    property CheckKeyColumn: Integer read FCheckKeyColumn write SetCheckKeyColumn default -1;
    /// <summary>
    ///   If True, Space changes this column's check of the row even when focus is in another column. Default False.
    /// </summary>
    /// <remarks>
    ///   For selection check columns - go up and down the list with arrows and pick with Space. Space when focus is on
    ///   a check column always changes that cell regardless of this value.
    ///   <para>Warning: with several columns turned on, the first one takes it. While on, Space does not start cell
    ///   editing.</para>
    /// </remarks>
    property CheckOnSpace: Boolean read FCheckOnSpace write FCheckOnSpace default False;
    /// <summary>
    ///   If True, picking an item from the list ends editing in combo and drop-down cells. Default False.
    /// </summary>
    /// <remarks>
    ///   By default (False) the picked value stays in the editor and Enter must be pressed once more to commit. When
    ///   on:
    ///   <para>· Pressing a list line with the mouse commits that value and stays in the cell.</para>
    ///   <para>· Pressing Enter with the list open closes it, commits and then moves as Enter during editing does
    ///   (<c>grid.editEnterAction</c>). Type a name and one Enter finishes it.</para>
    ///   <para>Warning: changing the value with arrows or letters while the list is closed is not committing - you are
    ///   browsing.</para>
    /// </remarks>
    property CommitOnPick: Boolean read FCommitOnPick write FCommitOnPick default False;

    /// <summary>
    ///   Header text alignment. Default <c>gtaAuto</c> - follows <see cref="Alignment"/>.
    /// </summary>
    /// <remarks>
    ///   Warning: in a number column, values on the right with only the header on the left make the eye read two
    ///   columns separately - scanning numbers in the table gets that much slower.
    ///   <para>Warning: since the default is <c>gtaAuto</c>, headers of right aligned columns go right. To keep it
    ///   always left, specify <c>gtaLeft</c>.</para>
    /// </remarks>
    property TitleAlignment: TGridTitleAlign read FTitleAlignment write FTitleAlignment default gtaAuto;
    /// <summary>
    ///   Takes the remaining space automatically. If True, Width is used as the minimum width.
    /// </summary>
    property AutoWidth: Boolean read FAutoWidth write FAutoWidth default False;
    /// <summary>
    ///   Whether this column can be grouped by. If False, group-by-box drops and GroupByColumn calls are all ignored.
    ///   (Default: True)
    /// </summary>
    property CanGroup: Boolean read FCanGroup write FCanGroup default True;
    /// <summary>
    ///   Kind of value this column holds. Sort comparison and default alignment follow it.
    /// </summary>
    property ColumnType: TColumnType read FColumnType write SetColumnType default ctText;
    /// <summary>Name of the dataset field to bind (TDBGrid only). If empty, an unbound (calculated) column.</summary>
    property DataField: string read FDataField write SetDataField;
    /// <summary>
    ///   Display format (FormatFloat/FormatDateTime pattern). If empty the raw text is used.
    /// </summary>
    property DisplayFormat: string read FDisplayFormat write SetDisplayFormat;
    /// <summary>
    ///   Edit mask (TMaskEdit format). If empty, free input.
    /// </summary>
    property EditMask: string read FEditMask write FEditMask;
    /// <summary>
    ///   Cell editor kind. ekCheckBox toggles immediately on click.
    /// </summary>
    /// <remarks>Warning: if <see cref="EditorName"/> is not empty, that one wins.</remarks>
    property EditorKind: TEditorKind read FEditorKind write FEditorKind default ekText;
    /// <summary>
    ///   The control that edits this column's cells, by class name: <c>TEdit</c>, <c>TComboBox</c>, <c>TCheckBox</c>,
    ///   <c>TNumberEdit</c>, <c>TFileEdit</c> … If empty (default) <see cref="EditorKind"/> is used.
    /// </summary>
    /// <remarks>
    ///   <para><c>GridEditorNames</c> lists the names that work as they are. A control class of the program works after
    ///   <c>RegisterClass</c>, and a name given to <see cref="TGridEditors"/> works too. Case insensitive.</para>
    ///   <para>Set the control up (a button's click, a filter) in the grid's <c>OnPrepareEditor</c>.</para>
    ///   <para>Warning: an unknown name is ignored and <c>EditorKind</c> is used.</para>
    /// </remarks>
    /// <example><code>Grid.Columns[3].EditorName := 'TNumberEdit';</code></example>
    property EditorName: string read FEditorName write FEditorName;
    /// <summary>
    ///   The input method's state when a cell of this column gets the focus: <c>imHanguel</c> starts in Korean,
    ///   <c>imSAlpha</c> in English. <c>imDontCare</c> (default) leaves it, or takes the grid's <c>ImeMode</c>.
    /// </summary>
    /// <remarks>
    ///   The user can still switch. It has no effect where nothing is typed with an input method: a column that is not
    ///   <see cref="Editable"/>, and cells of numbers, dates and checks, where the input method is off.
    /// </remarks>
    property ImeMode: TImeMode read FImeMode write SetImeMode default imDontCare;
    /// <summary>
    ///   Whether this column's header has a filter button (default True).
    /// </summary>
    /// <remarks>
    ///   Without <c>goFiltering</c> in the grid's <c>Options</c> there is no filter regardless of this value.
    /// </remarks>
    property Filterable: Boolean read FFilterable write FFilterable default True;
    /// <summary>
    ///   How many presses start editing in this column's cells. With <c>etDefault</c> (default) it follows the grid's
    ///   <c>AutoEdit</c>.
    /// </summary>
    /// <remarks>
    ///   Editing opened by Enter, F2 or typing always works regardless of this value - this value only decides how
    ///   many mouse presses open it.
    /// </remarks>
    property EditTrigger: TGridEditTrigger read FEditTrigger write FEditTrigger default etDefault;
    /// <summary>
    ///   Whether Find (Ctrl+F) searches this column (default True). Turning off columns users never search, such as
    ///   codes and internal keys, reduces unexpected matches.
    /// </summary>
    /// <remarks>
    ///   Warning: affects only visible text - filter, sort and export do not look at this value. Hidden columns
    ///   (<c>Visible = False</c>) are not searched regardless of it.
    /// </remarks>
    property Searchable: Boolean read FSearchable write FSearchable default True;
    /// <summary>
    ///   Stored value to display value table (<c>code=name</c>, one per line). Empty means no lookup.
    /// </summary>
    /// <remarks>
    ///   For the column common in business screens that "stores a code and shows a name".
    ///   <code>
    ///   Col.LookupList.Text := 'A=우수'#13#10'B=보통'#13#10'C=미흡';
    ///   Col.EditorKind := ekDropDown;   // the drop-down shows names, picking stores the code
    ///   </code>
    ///   <para>Warning: a code not in the table is shown as the code itself - hiding the value would keep you from
    ///   noticing bad data.</para>
    ///   <para>Find, filter and export work on the display value shown on screen.</para>
    /// </remarks>
    property LookupList: TStrings read FLookupList write SetLookupList;
    /// <summary>
    ///   Choice list the <c>ekCombo</c>/<c>ekDropDown</c> editor shows (one per line).
    /// </summary>
    /// <remarks>
    ///   Warning: different from <see cref="LookupList"/> - here the picked text is stored as is, while there it is
    ///   converted to the code before storing.
    /// </remarks>
    property PickList: TStrings read FPickList write SetPickList;
    /// <summary>
    ///   Aggregate to show in the footer (default <c>ffNone</c> = no aggregate).
    ///   Visible only when <c>ShowFooter</c> is on.
    /// </summary>
    property FooterFunction: TFooterFunction read FFooterFunction write SetFooterFunction default ffNone;
    /// <summary>
    ///   Text to show in the footer cell. If not empty it is shown instead of the <see cref="FooterFunction"/>
    ///   aggregate ("합계", "3건", an amount the app computed separately). It follows the column's
    ///   <see cref="Alignment"/>, and export and accessibility use this text too.
    /// </summary>
    property FooterText: string read FFooterText write SetFooterText;
    /// <summary>Whether to draw the footer cell in bold (default False).</summary>
    property FooterBold: Boolean read FFooterBold write SetFooterBold default False;
    /// <summary>
    ///   Draws a diagonal line from top left to bottom right in the header cell (to mark disabled or placeholder and
    ///   so on). (Default: False)
    /// </summary>
    property HeaderDiagonal: Boolean read FHeaderDiagonal write FHeaderDiagonal default False;
    /// <summary>
    ///   Puts a band header one level above neighboring columns that share the same name.
    ///   If empty they are not grouped.
    /// </summary>
    property HeaderGroup: string read FHeaderGroup write SetHeaderGroup;
    /// <summary>
    ///   Lower limit a column can shrink to (96 DPI logical px, default 30). Especially important with
    ///   <c>AutoWidth</c>.
    /// </summary>
    property MinWidth: Integer read FMinWidth write FMinWidth default 30;

    /// <summary>
    ///   Index of another column to use for the second line of the cell. -1 (default) draws one line.
    /// </summary>
    /// <remarks>
    ///   <para>Stacks two lines in one cell (for example the Korean name above and the English name below). The header
    ///   stays one line - unlike stacking with bands, which makes the header two levels too.</para>
    ///   <para>Warning: it takes no separate value but points to a column - that way virtual mode, dataset mode and
    ///   lookups are all read through the same path (<c>GetCell</c>) and the data does not exist twice. The pointed
    ///   column is usually set to <c>Visible := False</c> so it does not appear horizontally.</para>
    ///   <para>Warning: if the pointed column's value is empty, one line is drawn (no blank line is left).</para>
    ///   <para>Warning: find highlight, alignment and ellipsis on both lines go through the existing paths - drawing
    ///   yourself with <c>OnDrawCell</c> silently loses the highlight the grid gave.</para>
    ///   <para>Warning: affects only what is visible - export and printing read values by column, so the second line
    ///   does not follow (if the pointed column is visible it goes out as its own column).</para>
    /// </remarks>
    property SubTextColumn: Integer read FSubTextColumn write SetSubTextColumn default -1;
    /// <summary>Text color of the second line. <c>clNone</c> (default) is the theme's secondary text color.</summary>
    property SubTextColor: TColor read FSubTextColor write SetSubTextColor default clNone;
    /// <summary>Font size difference of the second line (pt). Default -1 - drawn one step smaller.</summary>
    property SubTextFontDelta: Integer read FSubTextFontDelta write SetSubTextFontDelta default -1;
    /// <summary>Blocks editing of this column only. Block the whole grid with <c>goReadOnly</c>.</summary>
    property ReadOnly: Boolean read FReadOnly write FReadOnly default False;
    /// <summary>
    ///   Shows a tooltip when the cell text is truncated (default: False)
    /// </summary>
    property ShowCellHint: Boolean read FShowCellHint write FShowCellHint default False;
    /// <summary>When to show the cell tooltip. Default <c>chmNone</c>.</summary>
    /// <remarks>
    ///   <para>Warning: <c>chmWhenTruncated</c> judges by what is drawn - it compares with the actual available width
    ///   minus indentation, check box, icon, padding and the second line font
    ///   (<see cref="TCustomGrid.CellTextAvailWidth"/>). The header tooltip already follows the same rule.</para>
    ///   <para>Warning: the app cannot make this judgment from outside - both the tree indentation width and the
    ///   second line font calculation exist only inside the control. An app estimating would be off at the edges and
    ///   show none where needed or show one where fine.</para>
    ///   <para>If even one line is truncated, all lines of the cell are included, one per line (it is common for the
    ///   Korean to fit while only the English is cut).</para>
    ///   <para><see cref="ShowCellHint"/> keeps working with the same meaning as <c>chmAlways</c>.</para>
    /// </remarks>
    property CellHintMode: TCellHintMode read FCellHintMode write FCellHintMode default chmNone;
    /// <summary>
    ///   Shows a master check box in the header of an ekCheckBox column (select all or none).
    ///   Clicking the header toggles the check state of all rows at once, and the check box reflects the all, some or
    ///   none state. (Default: False)
    /// </summary>
    property ShowHeaderCheckBox: Boolean read FShowHeaderCheckBox write FShowHeaderCheckBox default False;
    /// <summary>
    ///   Whether pressing the header can sort by this column (default True).
    /// </summary>
    /// <remarks>Without <c>goSorting</c> in the grid's <c>Options</c> it does not sort regardless of this
    /// value.</remarks>
    property Sortable: Boolean read FSortable write FSortable default True;
    /// <summary>Text shown in the header.</summary>
    property Title: string read FTitle write SetTitle;
    /// <summary>False hides the column. The data stays.</summary>
    property Visible: Boolean read FVisible write SetVisible default True;
    /// <summary>
    ///   Column width (96 DPI logical px, default 100). Used as the minimum width if <c>AutoWidth</c> is True.
    /// </summary>
    property Width: Integer read FWidth write SetWidth default 100;
    /// <summary>
    ///   Caption of the ekButton cell button (default: '...')
    /// </summary>
    property ButtonCaption: string read FButtonCaption write FButtonCaption;
    /// <summary>
    ///   ekSpin increment step (default: 1)
    /// </summary>
    property Increment: Double read FIncrement write FIncrement;
    /// <summary>
    ///   Maximum of ekSpin/ekProgress (default: 100)
    /// </summary>
    /// <remarks>
    ///   ekSpin blocks only when set. Typing a larger number leaves the cell open and shows the reason. When not set
    ///   it follows the field's range, and without that there is no range. Setting it to the same number as
    ///   <c>MinValue</c> means no range. ekProgress is 0..100 even when not set.
    /// </remarks>
    property MaxValue: Double read GetMaxValue write SetMaxValue stored IsMaxValueStored;
    /// <summary>
    ///   Minimum of ekSpin/ekProgress (default: 0). ekSpin blocks only when set (see <see cref="MaxValue"/>).
    /// </summary>
    property MinValue: Double read GetMinValue write SetMinValue stored IsMinValueStored;
  end;

  /// <summary>
  ///   Common interface of in-place cell editors. Implemented by the TGrid* subclass per kind.
  ///   All implementing objects are TComponent based, so reference counting is not involved (lifetime is
  ///   Owner=grid).
  /// </summary>
  IGridInplaceEditor = interface
    ['{5F2A0E10-1C4B-4E7A-9B3D-8C2F6A1D0E11}']
    /// <summary>Places, initializes, shows and focuses the control to fit the cell area.</summary>
    /// <param name="ACellRect">Cell area the editor covers (control coordinates).</param>
    /// <param name="AContext">Type, format and list information of the edit target.</param>
    /// <param name="AText">Initial display text.</param>
    procedure Activate(const ACellRect: TRect; const AContext: TInplaceEditContext;
      const AText: string);
    /// <summary>Post processing right after entering edit (auto drop-down of a combo and so on). No-op if none.</summary>
    procedure PostActivate;
    /// <summary>Retrieves the value to commit. AAccepted:=False if validation fails (cancels the commit).</summary>
    function  GetValue(out AAccepted: Boolean): string;
    /// <summary>Ends editing and hides the control.</summary>
    procedure Deactivate;
    /// <summary>Whether this editor is showing its own popup (drop-down, calendar) now.</summary>
    /// <remarks>
    ///   Warning: <c>TPopupControl.ShowAt</c> moves focus into the popup with <c>SetForegroundWindow</c>. Then the
    ///   editor loses focus and the grid's <c>EditorExit</c> closes the edit - the list vanishes before you can pick.
    ///   Likewise, if the grid intercepts Enter and Esc first, the list cannot be picked from.
    ///
    ///   The editor itself knows its state, so the judgment is put here. If the grid treated combos and calendars
    ///   specially by type, the grid would have to be changed every time an editor is added.
    /// </remarks>
    /// <returns>True if a popup is open.</returns>
    function  IsModalActive: Boolean;
  end;

  /// <summary>
  ///   Editor that can answer whether text can go into a cell without opening it (optional).
  /// </summary>
  /// <remarks>
  ///   Pasting and <see cref="TCustomGrid.EditCellValue"/> do not open the editor. If the editor refuses some values
  ///   by itself, it must refuse by the same rule here so nothing slips through that way.
  /// </remarks>
  IGridCellRule = interface
    ['{9A6E0C35-5D1B-4C8F-A2E7-40B3D9F1682C}']
    /// <summary>Why it cannot be put into this cell. Empty string if it can.</summary>
    /// <remarks>Warning: also called while another cell is being edited. Do not look at or change the editor's
    /// state.</remarks>
    function  CellError(const AContext: TInplaceEditContext; const AText: string): string;
  end;

  /// <summary>
  ///   Channel through which an editor tells the grid to end editing.
  /// </summary>
  /// <remarks>
  ///   Warning: the grid wires the ten built in editors directly to its <c>OnExit</c>/<c>OnKeyDown</c>, so they do
  ///   not need this. But for editors registered with <see cref="TGridEditors"/> the grid does not know the control
  ///   type and cannot wire them - the editor must report through this channel. Otherwise editing does not close on
  ///   Enter, Esc or focus leaving (it does close on the grid's own events such as pressing another cell).
  /// </remarks>
  IGridEditorHost = interface
    ['{2B9D4C61-7A55-4F0E-8D31-3E6C90A4B712}']
    /// <summary>Commits the edited value and closes the editor (Enter, focus leaving).</summary>
    procedure EditorCommit;
    /// <summary>Discards the edit and closes the editor (Esc).</summary>
    procedure EditorCancel;
  end;

  /// <summary>
  ///   Editor that accepts the host (<see cref="IGridEditorHost"/>). Optional.
  /// </summary>
  /// <remarks>
  ///   Right after creating an editor with the factory the grid asks for this interface with <c>Supports</c> and, if
  ///   implemented, passes itself. The editor keeps the reference and calls <c>EditorCommit</c>/<c>EditorCancel</c>
  ///   on Enter, Esc and focus leaving.
  ///   <para>Warning: use the host reference weakly - the grid is the editor's Owner, so the grid always lives
  ///   longer. Still, take care not to call after <c>Deactivate</c>.</para>
  /// </remarks>
  IGridEditorHostAware = interface
    ['{7C4E1F83-06B2-4A9D-B5E0-1F28D3C6A055}']
    /// <summary>The grid passes itself. Called once right after creating the editor.</summary>
    procedure SetEditorHost(const AHost: IGridEditorHost);
  end;

  /// <summary>An editor that is not a control itself but holds the control that edits (optional).</summary>
  IGridEditorControl = interface
    ['{4D0B6A72-93E1-4C5F-8A27-6E1F90C3B58D}']
    /// <summary>The control shown in the cell. Never nil; the editor or the grid frees it.</summary>
    function  EditorControl: TControl;
  end;

  /// <summary>
  ///   Factory that creates a custom cell editor.
  /// </summary>
  /// <param name="AOwner">Grid that will own the editor. Passing it as the created control's <c>Owner</c> ties the
  ///   lifetime to the grid. Set the Parent with it too.</param>
  /// <returns>The newly created editor.</returns>
  /// <remarks>
  ///   Warning: called only once per grid and the result is cached - not created per cell.
  ///   Create the control with <c>Visible := False</c> and show it in <see cref="IGridInplaceEditor.Activate"/>.
  /// </remarks>
  TGridEditorFactory = reference to function(AOwner: TWinControl): IGridInplaceEditor;

  /// <summary>
  ///   Cell editor registry - <see cref="TGridColumn.EditorName"/> looks editors up here.
  /// </summary>
  /// <remarks>
  ///   Warning: <see cref="TEditorKind"/> is a closed enumeration, so adding a new editor would require changing the
  ///   grid engine. This registry removes that constraint - the app or a separate unit adds with <c>Register</c>, and
  ///   the grid looks it up by name only (the engine does not know which editors exist).
  ///   <para>Warning: the existing <c>EditorKind</c> works as before. If a column's <c>EditorName</c> is empty it
  ///   takes the enumeration path (ten kinds) - saved <c>.dfm</c> files do not break.</para>
  ///   <para>Names are case insensitive.</para>
  ///   <example>
  ///   <code>
  ///   TGridEditors.Register('color',
  ///     function(AOwner: TWinControl): IGridInplaceEditor
  ///     begin
  ///       Result := TMyColorCellEditor.Create(AOwner);
  ///     end);
  ///
  ///   Grid.Columns[2].EditorName := 'color';
  ///   </code>
  ///   </example>
  /// </remarks>
  TGridEditors = class
  strict private
    class var FItems: TDictionary<string, TGridEditorFactory>;
    class var FNames: TArray<string>;
    class constructor Create;
    class destructor Destroy;
  public
    /// <summary>Registers an editor by name. An existing same name is overwritten.</summary>
    /// <param name="AName">Name to write in the column's <c>EditorName</c>. An empty string is ignored.</param>
    /// <param name="AFactory">Editor factory. Ignored if nil.</param>
    class procedure Register(const AName: string; const AFactory: TGridEditorFactory); static;
    /// <summary>Unregisters. Does nothing for a name that does not exist.</summary>
    /// <remarks>Warning: instances already created and held by grids are not reclaimed - unregistering is usually
    ///   only used in <c>finalization</c>.</remarks>
    class procedure Unregister(const AName: string); static;
    /// <summary>Finds a factory by name.</summary>
    /// <param name="AName">Name to find (case insensitive).</param>
    /// <param name="AFactory">The factory found.</param>
    /// <returns>True if found.</returns>
    class function  Find(const AName: string; out AFactory: TGridEditorFactory): Boolean; static;
    /// <summary>Returns all registered names (for designer drop-downs and diagnostics).</summary>
    class function  Names: TArray<string>; static;
  end;

  /// <summary>
  ///   Collection of <see cref="TGridColumn"/>. Columns are created and edited in the form designer.
  /// </summary>
  TGridColumnClass = class of TGridColumn;

  /// <summary>The columns of a grid, in display order.</summary>
  TGridColumns = class(TControlOwnedCollection)
  private
    function GetItem(AIndex: Integer): TGridColumn;
    procedure SetItem(AIndex: Integer; AValue: TGridColumn);
  protected
    procedure Update(AItem: TCollectionItem); override;
    /// <summary>
    ///   Tells the grid when a column comes in or goes out.
    /// </summary>
    /// <remarks>
    ///   Warning: <c>Update</c> comes only when an item's value changes - not on add or delete. Descendants holding an
    ///   array parallel to the columns (band membership of the band grid) would shift all later membership by one the
    ///   moment one column is deleted without this notification.
    /// </remarks>
    procedure Notify(AItem: TCollectionItem; AAction: TCollectionNotification); override;
  public
    constructor Create(AOwner: TCustomGrid; AColumnClass: TGridColumnClass = nil);

    /// <summary>Adds an empty column.</summary>
    /// <returns>The added column.</returns>
    function Add: TGridColumn;
    /// <summary>Adds a column with title and width.</summary>
    /// <param name="ATitle">Header text.</param>
    /// <param name="AWidth">Column width (96 DPI logical px, default 100).</param>
    /// <returns>The added column.</returns>
    function AddColumn(const ATitle: string; AWidth: Integer = 100): TGridColumn; overload;
    /// <summary>Adds a column with title, value kind and width.</summary>
    /// <param name="ATitle">Header text.</param>
    /// <param name="AColumnType">Kind of value. Sort comparison and default alignment follow it.</param>
    /// <param name="AWidth">Column width (96 DPI logical px, default 100).</param>
    /// <returns>The added column.</returns>
    function AddColumn(const ATitle: string; AColumnType: TColumnType; AWidth: Integer = 100): TGridColumn; overload;

    /// <summary>Accesses a column by index.</summary>
    property Items[AIndex: Integer]: TGridColumn read GetItem write SetItem; default;
  end;

  /// <summary>
  ///   Column statistics cache record of conditional formatting (performance optimization of DataBar, ColorScale,
  ///   TopBottom)
  /// </summary>
  TRuleStats = record
    MinV: Double;
    MaxV: Double;
    Threshold: Double;
    HasNumeric: Boolean;
  end;

  /// <summary>
  ///   Display row kind. Used only when grouping is active.
  /// </summary>
  TDisplayRowKind = (
    drData,         // ordinary data row
    drGroupHeader,  // group header row
    drGroupFooter,  // group footer (subtotal) row - summary shown at the end of an expanded group
    drDetailHeader, // one line of detail column titles
    drDetail        // detail data row
  );

  /// <summary>
  ///   Grouped display row record. Represents a group header or data row.
  /// </summary>
  TDisplayRow = record
    Kind: TDisplayRowKind;
    DataRow: Integer;      // drData: actual data row index
    Level: Integer;        // drGroupHeader: nesting level (0..)
    GroupCol: Integer;     // drGroupHeader: grouping column
    GroupValue: string;    // drGroupHeader: group key value
    ChildCount: Integer;   // drGroupHeader: number of data rows below
    PathKey: string;       // drGroupHeader: unique path key (identifies the collapsed state)
    /// <summary>drDetail: which detail row within the master (0-based).</summary>
    /// <remarks>
    ///   Warning: <c>DataRow</c> of <c>drDetailHeader</c> and <c>drDetail</c> is the master data row.
    /// </remarks>
    DetailRow: Integer;
  end;

  /// <summary>Where a custom menu item appears.</summary>
  TGridMenuLocation = (
    /// <summary>When right clicking a column header.</summary>
    gmlHeader,
    /// <summary>When right clicking the data area.</summary>
    gmlBody,
    /// <summary>When right clicking the footer.</summary>
    gmlFooter
  );

  /// <summary>Set of <see cref="TGridMenuLocation"/>.</summary>
  TGridMenuLocations = set of TGridMenuLocation;

  /// <summary>
  ///   Click event of a custom menu item. ACol/ARow are the context at click time (-1 if none).
  /// </summary>
  TGridMenuClickEvent = procedure(Sender: TObject; ACol, ARow: Integer) of object;

  /// <summary>
  ///   Custom item to add to the grid context menu. Locations specifies where it appears.
  /// </summary>
  TGridMenuItem = class(TCollectionItem)
  private
    FCaption: string;
    FEnabled: Boolean;
    FLocations: TGridMenuLocations;
    FTag: Integer;
    FOnClick: TGridMenuClickEvent;
  protected
    function GetDisplayName: string; override;
  public
    constructor Create(ACollection: TCollection); override;
    procedure Assign(ASource: TPersistent); override;
  published
    /// <summary>Menu display text. '-' shows as a separator.</summary>
    property Caption: string read FCaption write FCaption;
    /// <summary>When False it is drawn gray and cannot be chosen.</summary>
    property Enabled: Boolean read FEnabled write FEnabled default True;
    /// <summary>Set of menu positions where this item appears (header/body/footer). Default: [gmlBody].</summary>
    property Locations: TGridMenuLocations read FLocations write FLocations default [gmlBody];
    /// <summary>User data the caller uses freely. The component does not interpret it.</summary>
    property Tag: Integer read FTag write FTag default 0;
    /// <summary>
    ///   Raised when the item is pressed. The column and row numbers of the right clicked place are passed as
    ///   arguments (-1 if the place cannot be identified).
    /// </summary>
    property OnClick: TGridMenuClickEvent read FOnClick write FOnClick;
  end;

  /// <summary>
  ///   Collection of <see cref="TGridMenuItem"/>. Holds items to append to the grid's default context menu.
  /// </summary>
  TGridMenuItems = class(TControlOwnedCollection)
  private
    function GetItem(AIndex: Integer): TGridMenuItem;
    procedure SetItem(AIndex: Integer; AValue: TGridMenuItem);
  public
    /// <summary>Adds an empty menu item.</summary>
    /// <returns>The added menu item.</returns>
    function Add: TGridMenuItem; overload;
    /// <summary>Adds a menu item with caption and click handler (for assembling in code).</summary>
    /// <param name="ACaption">Menu text.</param>
    /// <param name="AOnClick">Click handler.</param>
    /// <param name="ALocations">Where this item appears (default body).</param>
    /// <returns>The added menu item.</returns>
    function Add(const ACaption: string; AOnClick: TGridMenuClickEvent = nil;
      ALocations: TGridMenuLocations = [gmlBody]): TGridMenuItem; overload;
    /// <summary>Accesses a menu item by index.</summary>
    property Items[AIndex: Integer]: TGridMenuItem read GetItem write SetItem; default;
  end;

  /// <summary>Which area a cell belongs to - the value that separates render passes.</summary>
  TGridFixedKind = (
    /// <summary>The middle area scrolled horizontally.</summary>
    gfkNone,
    /// <summary>Fixed on the left (<c>FixedCols</c>).</summary>
    gfkLeft,
    /// <summary>Fixed on the right (<c>FixedColsRight</c>).</summary>
    gfkRight
  );

  /// <summary>
  ///   Where one cell goes. The only layout information that rendering, hit testing and coordinate calculation all
  ///   look at.
  /// </summary>
  /// <remarks>
  ///   Warning: independent of the row. It holds only column layout, so it can be built once and cached. The renderer
  ///   computes the actual pixel Y as <c>row top + Line × line height</c> - holding Y here would mean rebuilding the
  ///   list for each row.
  ///
  ///   <para><c>X</c> is the offset from the origin of that pass (scroll not applied). The renderer only adds the
  ///   pass's origin, so the list need not be rebuilt when scrolling.</para>
  /// </remarks>
  TGridCellSlot = record
    /// <summary>Column index.</summary>
    Col: Integer;
    /// <summary>Which line within the row. Always 0 in a flat grid.</summary>
    Line: Integer;
    /// <summary>Number of lines this cell takes. Always 1 in a flat grid.</summary>
    LineSpan: Integer;
    /// <summary>Left offset from the pass origin.</summary>
    X: Integer;
    Width: Integer;
    Fixed: TGridFixedKind;
  end;

  /// <summary>Who draws the cell content.</summary>
  TGridCellPainter = (
    /// <summary>The grid draws.</summary>
    gcpGrid,
    /// <summary>The grid draws, and after the row is drawn the handler draws on top.</summary>
    gcpGridThenHandler,
    /// <summary>The handler draws. The grid paints only the background, without selection marks.</summary>
    gcpHandler
  );

  /// <summary>One cell for the handler to draw.</summary>
  TGridHandledCell = record
    Col: Integer;
    /// <summary>Screen row number.</summary>
    Row: Integer;
    /// <summary>Data row number.</summary>
    DataRow: Integer;
    /// <summary>The cell. Grid lines not included.</summary>
    Bounds: TRect;
    /// <summary>The area that may be drawn - includes grid lines, excludes the part hidden by fixed columns.</summary>
    Clip: TRect;
    /// <summary>Whether the selection highlight has been painted.</summary>
    Selected: Boolean;
    /// <summary>Whether that highlight is that of row selection.</summary>
    RowSelected: Boolean;
    /// <summary>Background color, text color and font style the grid painted.</summary>
    Ground: TColor;
    FontColor: TColor;
    FontStyle: TFontStyles;
  end;

  /// <summary>
  ///   Values that need not be recomputed per cell while drawing one data row.
  /// </summary>
  /// <remarks>
  ///   Warning: made to merge the cell rendering that had been duplicated per pass (scroll area, left fixed, right
  ///   fixed) into one. While duplicated, only one side did get fixed - the strikeout of deleted rows was not drawn
  ///   in fixed columns.
  /// </remarks>
  TRowPaintCtx = record
    /// <summary>Screen row number (the display row in group mode).</summary>
    Row: Integer;
    /// <summary>Data row number (result of <c>MapRow</c>).</summary>
    DataRow: Integer;
    /// <summary>Row top Y.</summary>
    Y: Integer;
    /// <summary>Row height.</summary>
    Height: Integer;
    RowSelected: Boolean;
    /// <summary>Whether the selection highlight should be shown now (reflects <c>HideSelection</c>).</summary>
    SelVisible: Boolean;
    /// <summary>Whether any merge is applied to this row.</summary>
    HasRowMerge: Boolean;
    RowState: TGridRowState;
    BgColor: TColor;
    FontColor: TColor;
    /// <summary>Indent width of group mode (px). 0 means no indent.</summary>
    GroupIndent: Integer;
    /// <summary>First visible column to apply the indent to. -1 if none.</summary>
    FirstVisCol: Integer;
    /// <summary>The place where the columns being drawn now are visible (scroll area or fixed area).</summary>
    Pane: TRect;
  end;

  /// <summary>
  ///   Common base of the data grid drawn with D2D. What goes on the palette is <see cref="TGrid"/>, and the
  ///   descendants (tree list, DB grid, band grid) share this class.
  /// </summary>
  /// <remarks>
  ///   <para>How content is held is decided by <see cref="DataMode"/> - the default <c>gdmInternal</c> reads the
  ///   internal array (<see cref="Cells"/>), and <c>gdmVirtual</c> asks <see cref="OnGetCellText"/> on every
  ///   draw.</para>
  ///   <para>Warning: if using virtual mode, set <see cref="DataMode"/> first - assigning only the callback leaves
  ///   the default <c>gdmInternal</c> reading the internal array, and the screen comes out silently blank.</para>
  ///   <para>Wrap bulk filling in <see cref="BeginUpdate"/>/<see cref="EndUpdate"/>.</para>
  /// </remarks>
  TCustomGrid = class(TCustomControl, IPrintable, IGridEditorHost, IEditTarget, IUndoTarget, IExportTarget,
    ILineSized, ICommandProvider, IDefaultMenu)
  private
    { The next HideEditor(True) only writes the value and leaves the editor open (FinishEdit in place) }
    FEditorStays: Boolean;
    { While writing the value someone tried to end editing - the row is being deleted or re-sorted. Must not leave it
      open }
    FEditEnded: Boolean;
    FTypedKeptBack: Boolean;   // focus is leaving because of Cancel - leave the cell being edited as is
    { IPrintable - PreparePrint computes it and PrintPage reuses it for every page. }
    FPrintLayoutF: TGridPrintLayoutF;
    FPrintTitle: string;

    FAlternateRowInterval: Integer;
    FAlternateEmptyRows: Boolean;
    FAutoEdit: Boolean;
    FAutoFitMaxWidth: Integer;
    FEmptyText: string;
    FShowEmptyText: Boolean;
    { Loading overlay - covers the data area and blocks input while Loading=True. }
    FLoading: Boolean;
    FLoadingAngle: Integer;
    FLoadingSpinnerRect: TRect;
    FLoadingText: string;
    FLoadingTimer: UINT_PTR;
    FTabNavigatesOut: Boolean;
    FAutoFitPadding: Integer;
    FChangeTracker: TChangeTracker;
    FCol: Integer;
    FColors: TGridColors;
    { The value computed last from theme and sheet. When the app assigns to Colors, which members it changed on purpose
      is told from the difference with this. }
    FThemeColors: TGridColors;
    { Font of the header and cell part styles (::header, ::item) - filled by InitThemeColors }
    FHeaderPartStyle: TResolvedStyle;
    FItemPartStyle: TResolvedStyle;
    FGridLineWidth: Single;
    FColorOverrides: TGridColors;
    FThemeColorsKnown: Boolean;
    FHasFormText: Boolean;
    FHasColorOverride: array[0..GRID_COLOR_COUNT - 1] of Boolean;
    FEditTracking: Boolean;
    FFixedCols: Integer;
    FFixedRows: Integer;
    FFixedColsRight: Integer;
    FColumns: TGridColumns;
    FDataMode: TGridDataMode;
    FDefaultColWidth: Integer;
    FDefaultRowHeight: Integer;
    FDragInsertPos: Integer;
    FDraggingCol: Integer;
    FDragStartX: Integer;
    FDragX: Integer;          // current mouse X during column drag (for the ghost position)
    FDragY: Integer;          // current mouse Y during column drag (for deciding the group-by-box drop)
    FHoverBtnCol: Integer;    // hovered ekButton cell (column/view row, -1 none)
    FHoverBtnRow: Integer;
    { Data row under the mouse (view row, -1 none).
      Warning: hot tracking is on not only header columns and ekButton cells but also the main surface, data rows.
        The five descendants (TreeList, BandGrid, DbGrid, DbTreeList, DbBandGrid) inherit it as is. }
    FHoverRow: Integer;
    FPressBtnCol: Integer;    // pressed ekButton cell (column/view row, -1 none)
    FPressBtnRow: Integer;
    FEditing: Boolean;
    { The reason OnValidateEdit rejected - drawn below the editor. Cleared on the next commit attempt or cancel. }
    FEditErrorText: string;
    { Words appended after the reason: how to revert. Not given to whoever asks for the reason }
    FEditErrorHint: string;
    { Value right after opening the editor - if equal to this at close, the edit was not touched (see HideEditor). }
    FEditInitialValue: string;
    FEditInitialKnown: Boolean;
    { The editor is closing because it lost focus - the grid does not take focus back (see EditorExit). }
    FEditorLosingFocus: Boolean;
    FRefocusingEditor: Boolean;
    FEditCol: Integer;
    FEditRow: Integer;
    FEditDataRow: Integer;   { Data row at edit start - commits to the original row even if sorting or filtering changes the view mapping during
      editing }
    { Starting an edit by typing a character - the combo does not open its list itself, and the typed character opens the
      filtered list. }
    FEditStartedByTyping: Boolean;
    { OnKeyPress already saw the character that started the edit. Not reported again when it reaches the editor }
    FToldChar: Char;
    { the text of the cell that what is being typed replaces; '' once a letter was taken }
    FTypedOver: string;
    { the input method's state made for the cell with the focus }
    FImeOfCell: TImeMode;
    { the control of a class in EditorName whose input method the grid turned off while it is open: it takes text itself }
    FImeOffEditor: TObject;
    FEditSession: Cardinal;  { Increases at every edit start - HideEditor uses it to detect that a new edit began during commit }
    FInplaceEditors: array[TEditorKind] of IGridInplaceEditor;
    { Instances of user editors registered by name, for this grid only. Created with the factory at first use and cached
      here - not created per cell. Keys are lower case (case insensitive). }
    FNamedEditors: TDictionary<string, IGridInplaceEditor>;
    { goIncrementalSearch - the collected characters and the time of the last input. The buffer is discarded after the
      time passes. }
    FIncSearch: string;
    FIncSearchTick: Cardinal;
    FRowPreviewHeight: Integer;               // preview band height (96 DPI logical px). 0=off
    FOnGetRowPreview: TGetRowPreviewEvent;  // the app supplies the text for the band
    { Touch pan (drag to scroll) - the previous contact point and the remaining pixels of vertical movement.
      Warning: the grid's vertical scroll unit is the row, so pixels cannot be moved directly. Remaining pixels are
      accumulated and moved when they exceed one row height - otherwise slow dragging does not work at all. }
    FPanActive: Boolean;
    FPanLastX: Integer;
    FPanLastY: Integer;
    FPanRestY: Integer;
    FTouchScroll: Boolean;
    FActiveEditor: IGridInplaceEditor;
    FFooterHeight: Integer;
    FHasActiveFilters: Boolean;
    FHeaderClickCol: Integer;
    FHeaderHeight: Integer;
    FHoverHeaderCol: Integer;
    { PERF: caches layout values during a paint frame. Computed once on entering Paint and marked
      FPaintCacheValid=True - ContentTop/DataBottom/IndicatorOffset/FixedColsWidth do not change during the frame, so
      repeated calls from PaintRow/PaintHeader/PaintFooter skip recomputation. Released when Paint ends. }
    FPaintCacheValid: Boolean;
    FCachedContentTop: Integer;
    FCachedDataBottom: Integer;
    FCachedIndicatorOffset: Integer;
    FCachedFixedColsWidth: Integer;
    FCachedFixedRightWidth: Integer;
    FCachedFixedRightStart: Integer;
    /// <summary>Column layout slot cache. Rebuilt if <c>FCellSlotsValid</c> is False.</summary>
    FCellSlots: TArray<TGridCellSlot>;
    FCellSlotsValid: Boolean;
    { Scale at which the slots were made. Slots hold pixel widths multiplied by the scale, so they are invalid if the
      scale differs. }
    FCellSlotsPPI: Integer;
    FMerges: TList<TMergeRange>;
    { Automatic merge - ranges recomputed for visible rows on each draw by column AutoMerge (screen row coordinates).
      Readers see FMerges and this together (MergeCount/MergeItem). }
    FAutoMerges: TList<TMergeRange>;
    FIndicatorDragAnchor: Integer;
    FIndicatorDragging: Boolean;
    { Row order drag - indicator dragging moves rows only when AllowRowMove is on. }
    FAllowRowMove: Boolean;
    FRowMoveFrom: Integer;
    FRowMoveTo: Integer;
    FHScrollDragging: Boolean;
    FHScrollDragStartX: Integer;
    FHScrollDragStartLeft: Integer;
    FHideSelection: Boolean;
    FHintRow: Integer;
    FHScrollBarStyle: TScrollBarStyle;
    FHScrollHover: Boolean;
    FMouseOver: Boolean;          // mouse hover over the grid (for showing the sbsOverlay scrollbar)
    FVScrollBarStyle: TScrollBarStyle;
    FVScrollHover: Boolean;
    FBorderEdges: TBorderEdges;
    FIndicator: TIndicator;
    FNullStyle: TNullStyle;
    FSelection: TGridSelection;
    FSelAnchorCol: Integer;
    FSelAnchorRow: Integer;
    FOptions: TGridOptions;
    FSelectionMode: TSelectionMode;
    FResizeColIndex: Integer;
    FResizeRowIndex: Integer;
    FResizeStartHeight: Integer;
    FResizeStartWidth: Integer;
    FResizeStartX: Integer;
    FResizeStartY: Integer;
    FResizing: Boolean;
    FRowResizable: Boolean;
    FRowResizing: Boolean;
    FRow: Integer;
    FRows: TObjectList<TObject>;
    FScrollDragging: Boolean;
    FScrollDragStartLeft: Integer;
    FScrollDragStartX: Integer;
    FScrollLeft: Integer;
    FSelectedRows: TGridRowList;
    FShowFooter: Boolean;
    FShowHeader: Boolean;
    FShowingFilterPopup: Boolean;
    FStyleRules: TGridStyleRules;
    FRuleStatsCache: TDictionary<Integer, TRuleStats>;
    { Data stamp, row count and rule version at the time the rule statistics cache was filled - reused if all three are
      the same (internal mode). }
    FRuleStatsRows: Integer;
    FRuleStatsRulesVer: Cardinal;
    FRuleStatsStamp: Cardinal;
    { Footer aggregate cache (internal mode only) - key=column index, value=aggregate text and number of cells not
      counted. Valid only while FDataStamp and the row count are the same. }
    FFooterCache: TDictionary<Integer, TPair<string, Integer>>;
    FFooterCacheRows: Integer;
    FFooterCacheStamp: Cardinal;
    { Whether to cache footer values in virtual mode too. Turn on only when whoever holds the values reports every change
      with NotifyDataChanged. }
    FFooterCacheInVirtualMode: Boolean;
    { Header master check state cache (internal mode, without OnCanCheck) - key=column, value=0/1/2. Same rule as the
      footer cache. }
    FHeaderCheckCache: TDictionary<Integer, Integer>;
    FHeaderCheckRows: Integer;
    { Whether there has been any column that remembers checks by key (TGridColumn.CheckKeyColumn) - fast branch of
      GetCell. }
    FHasKeyedChecks: Boolean;
    FHeaderCheckStamp: Cardinal;
    { Data stamp and key signature when group sort and aggregation last finished - if only collapse and expand changed,
      sort and aggregation are skipped and only display rows are rebuilt. FGroupChildCounts and FGroupEmitFooters are
      the result. }
    FGroupBuildStamp: Cardinal;
    FGroupBuildSig: string;
    FGroupChildCounts: TDictionary<string, Integer>;
    FGroupEmitFooters: Boolean;
    { Increases whenever internal data or view (filter, group) changes. See DataChanged. }
    FDataStamp: Cardinal;
    FSortKeys: TList<TSortKey>;
    FSortMap: TList<Integer>;
    { Something requiring a re-sort happened inside a batch update (BeginUpdate) - EndUpdate sorts once. }
    FSortPending: Boolean;
    FMovingColumn: Boolean;   // MoveColumn is changing the collection order (see TGridColumn.SetIndex)
    FSelectionNotifyPending: Boolean;   // selection was emptied during a batch - reported once in EndUpdate
    FFilteredMap: TList<Integer>;
    FFilters: TObjectDictionary<Integer, TColumnFilter>;
    FTheme: TGridTheme;
    FTopRow: Integer;
    FUpdateCount: Integer;
    FVisibleRowCount: Integer;
    FVirtualRowCount: Integer;
    FVScrollDragging: Boolean;
    FVScrollDragStartTopRow: Integer;
    FVScrollDragStartY: Integer;

    { Grouping - gdmInternal only. Not entered if IsGrouped=False. }
    FGroupColumns: TList<Integer>;
    FDisplayRows: TList<TDisplayRow>;
    FCollapsedGroups: TDictionary<string, Boolean>;
    { Group summary - key=PathKey + #2 + column index to formatted aggregate string. Filled by BuildDisplayRows }
    FGroupAggCache: TDictionary<string, string>;
    { Same key to unformatted aggregate. Used by export }
    FGroupAggPlain: TDictionary<string, string>;
    FShowGroupSummaries: Boolean;
    FStickyGroupHeaders: Boolean;   // pins the current group header at the top when scrolling
    FShowGroupMarkers: Boolean;     // shows group start positions as markers on the vertical scrollbar
    FGrouping: TGridGrouping;     // group property that bundles the grouping display flags above (delegation)
    FGroupMarkerHint: THintWindow;   // tooltip of the scrollbar group markers (theme hint)
    { Truncated text tooltip - shown at the cell's place (does not follow the cursor). }
    FCellHint: THintWindow;
    { Timer (Vcl.Timers.TTimer) that runs only while the balloon is up - hides it when the table becomes invisible }
    FCellHintWatch: TComponent;
    FCellHintText: string;
    FCellHintCol: Integer;
    FGroupMarkerHintText: string;      // marker hint currently shown (prevents duplicates)

    { Context (right click) menu }
    FCustomMenuItems: TGridMenuItems;
    FDefaultPopupMenus: Boolean;
    { Where the menu was last opened - used when merging default items into the app's PopupMenu }
    FMenuLocation: TGridMenuLocation;
    FMenuCol: Integer;
    FMenuRow: Integer;

    { ekImage bitmap cache - key=file path. Invalidated on device loss }
    FImageCache: TDictionary<string, ID2D1Bitmap>;
    FImageCacheGen: Cardinal;

    { BLOB cell binary store - key=cell coordinates (column, data row). The cell string holds only a marker }
    FCellBlobs: TDictionary<Int64, TBytes>;
    { Group box band UI - active only when ShowGroupByBox=True }
    FShowGroupByBox: Boolean;
    FGroupChipRects: TArray<TRect>;
    FGroupChipCloseRects: TArray<TRect>;
    FShowGroupByBoxClose: Boolean;  // shows the close (remove all groups) button on the right of the band
    FGroupByCloseHover: Boolean;
    FGroupByCloseRect: TRect;

    { Filter row - the condition input row right below the header. Active only when ShowFilterRow=True. }
    FShowFooterFunction: Boolean;
    FExportOptions: TGridExportOptions;
    FShowNewItemRow: Boolean;
    FShowFilterRow: Boolean;
    FFilterExprs: TDictionary<Integer, string>;   // column to condition expression
    FFilterEdit: TObject;                         // TEdit - moves over the clicked column
    FFilterEditCol: Integer;
    FFilterTree: TFilterNode;                   // filter builder condition tree (the root is always a group)
    FFilterEvalRow: Integer;                      // the row the tree evaluation callback is looking at now (for closure reuse)
    FFilterEvalValueProc: TFilterValueProc;     // not created anew in each row loop - created only once
    FFilterEvalKindProc: TFilterColumnKindProc;
    FFilterEvalNumberProc: TFilterNumberProc;
    FShowFilterPanel: Boolean;
    FFilterPanelClearRect: TRect;

    { Find panel - active only when ShowFindPanel=True. Placed right below the group box. }
    FShowFindPanel: Boolean;
    FFindText: string;
    FFindEdit: TObject;             // TEdit - held as TObject to avoid a circular uses
    FFindCloseRect: TRect;
    FFindCloseHover: Boolean;
    FFindMatchInfo: string;         // progress display such as '3 / 17'
    FFindHighlightColor: TColor;    // matched text color

    { Mouse drag cell selection }
    FDetailColumns: TGridColumns;
    FDetailSlots: TArray<TGridCellSlot>;
    FDetailSlotsValid: Boolean;
    FDetailIndent: Integer;
    FDetailRowHeight: Integer;
    FShowDetailHeader: Boolean;

    FCellDragging: Boolean;
    FCellDragAnchorCol: Integer;
    FCellDragAnchorRow: Integer;
    /// Ctrl drag - adds without clearing the existing selection.
    FCellDragAdditive: Boolean;
    /// Range added last in an additive drag. On the next update only this is removed and added anew.
    FCellDragLastRange: TGridRange;
    FAutoEditPending: Boolean;
    FAutoScrollTimer: UINT_PTR;
    FLastToggleTick: UInt64;
    FLastDragX: Integer;
    FLastDragY: Integer;

    { Fill handle drag }
    FFillDragging: Boolean;
    /// Modifier keys held when the drag started - passed to OnFillRange.
    FFillShift: TShiftState;
    /// Source range where the drag started.
    FFillSource: TGridRange;
    /// Target range the current mouse position points to. Includes the source.
    FFillTarget: TGridRange;

    FOnCanCheck: TCanCheckEvent;
    FOnCheckChange: TGridCheckChangeEvent;
    FOnCanEdit: TCanEditEvent;
    FOnPrepareEditor: TPrepareEditorEvent;
    FOnNextCell: TNextCellEvent;
    FOnCellButtonClick: TCellButtonEvent;
    FOnCellClick: TCellClickEvent;
    FOnEdit: TEditEvent;
    FOnEditCommitted: TEditCommittedEvent;
    FOnValidateEdit: TValidateEditEvent;
    FOnFillRange: TGridFillRangeEvent;
    FOnGetDetailCount: TGridDetailCountEvent;
    FOnGetDetailText: TGridDetailTextEvent;
    FOnGetLookupValues: TGridLookupEvent;

    { Undo }
    FUndo: TGridUndoStack;
    FUndoEnabled: Boolean;
    /// Depth of open batches - nothing is recorded if 0.
    FUndoBatchDepth: Integer;
    /// Batch being collected now.
    FUndoBatch: TList<TGridCellEdit>;
    /// Row operations inside the batch (and cell changes before them) - stacked as one step when closed.
    FUndoBatchSteps: TList<TGridUndoEntry>;
    /// Undoing - writes at this time are not recorded again.
    FUndoApplying: Boolean;
    FOnGetRowHeight: TGetRowHeightEvent;
    FOnDrawCell: TDrawCellEvent;
    FOnDrawIndicator: TDrawIndicatorEvent;
    FHasCellStyles: Boolean;
    FHeaderStyle: TGridHeaderStyle;
    FOnGetCellHint: TGetCellTextEvent;
    FOnGetCellStyle: TGetCellStyleEvent;
    FOnGetCellText: TGetCellTextEvent;
    FOnHeaderClick: THeaderClickEvent;
    FOnHeaderRightClick: THeaderRightClickEvent;
    FOnSelectionChanged: TNotifyEvent;
    FOnSetCellText: TSetCellTextEvent;
    FFilterValueLimit: Integer;
    FOnGetFilterValues: TGridFilterValuesEvent;
    FOnPasteOverflow: TGridPasteOverflowEvent;
    FOnRowMoveRequest: TGridRowMoveRequestEvent;
    FOnSortRows: TGridSortRowsEvent;
    FOnSortCompare: TSortCompareEvent;
    FOnFilterChanged: TNotifyEvent;
    FOnScrollEnd: TNotifyEvent;
    FScrollEndFiring: Boolean;

    procedure BuildRuleStats(ARuleIndex: Integer; out AStats: TRuleStats);
    function  GetRuleStats(ARuleIndex: Integer): TRuleStats;
    function  InterpolateColor(AColor1, AColor2: TColor; AT: Double): TColor;
    function  EvalDataBar(ACol, ADataRow: Integer; out AFraction: Single; out ABarColor: TColor): Boolean;
    /// <summary>Footer aggregate value - in internal mode returns the cache until the data changes.</summary>
    /// <remarks>
    ///   Warning: scanning all rows on every draw makes drawing much slower with many rows (on hover redraws too).
    ///   In virtual mode the data is on the app's side and changes cannot be known, so it is not cached.
    /// </remarks>
    function CalcFooterValue(ACol: Integer): string;
    function ComputeFooterValue(ACol: Integer; out AUnread: Integer): string;
    function ReadFooter(ACol: Integer; out AUnread: Integer): string;
    procedure AddCellTo(var ATotal: TGridTotal; ACol, ADataRow: Integer);
    { Format to show the total: the column's, else the field's }
    function TotalFormat(ACol: Integer): string;
    function TotalOf(ACol: Integer): TGridTotal;
    { Total row value as text to write to a file }
    function PlainFooterValue(ACol: Integer): string;
    { Cell text used for calculation and comparison: the field's value unformatted if present, else the cell text }
    function CellValueText(ACol, ADataRow: Integer): string;
    { The value if the column shows a number (date if ADate) field. False if empty or the text must be read }
    function TryGetFieldNumber(ACol, ADataRow: Integer; ADate: Boolean; out AValue: Double): Boolean;
    { The number of a cell. Text is read too }
    function TryGetCellNumber(ACol, ADataRow: Integer; out AValue: Double): Boolean;
    /// <summary>Marks that internal data or view (filter, group, columns) changed - makes derived caches stale.</summary>
    /// <remarks>
    ///   Warning: every path that changes rows or cells must call this. If missing, the footer shows the old total.
    ///   Callers now: SetCell, AddRow, SetRowCells, SetRowCount, InsertRowAt, InsertEditableRow,
    ///   DeleteRow, DeleteRowsCore, MoveRow, MoveColumn, RestoreRow, DiscardAllChanges, Clear, SetDataMode,
    ///   RebuildFilterMap, RebuildRows, BuildDisplayRows, column collection Update.
    /// </remarks>
    procedure DataChanged; inline;
    /// <summary>Deletes at once ascending, unique, in-range data rows (including the undo record).</summary>
    procedure DeleteRowsCore(const ARows: TArray<Integer>);
    function  NormalizeDeleteRows(const ADataRows: TArray<Integer>): TArray<Integer>;
    procedure BuildDisplayRows;
    /// <summary>Back end of BuildDisplayRows - emits only display rows from the already sorted FSortMap and
/// FGroupChildCounts.</summary>
    procedure EmitGroupDisplayRows;
    function  GroupBuildSignature: string;
    function  IsGroupRow(AVisualRow: Integer): Boolean;
    function  GroupRowAt(AVisualRow: Integer): TDisplayRow;
    procedure ToggleGroupCollapse(const APathKey: string);
    procedure PaintGroupHeaderRow(ARow, AY: Integer);
    procedure PaintGroupFooterRow(ARow, AY: Integer);
    procedure PaintGroupSummaryCells(const APathKey: string; AY: Integer);
    procedure PaintStickyGroupHeaders;
    function  GroupMarkerHintAt(AY: Integer): string;
    function  GetGroupedColumnCount: Integer;
    function  GroupBoxChipHit(AX, AY: Integer; out AChipIndex: Integer; out AIsClose: Boolean): Boolean;
    function  GroupBoxHeight: Integer;
    /// <summary>Width on each side for detecting column boundary drag (current DPI).</summary>
    /// <remarks>
    ///   Warning: the point is that it is a function, not a constant. With a constant (4) it stays 4px at high scale -
    ///   columns widen 1.5 times but only the band that grabs the boundary stays narrow, so dragging is hard.
    ///   Being a function, every call site follows the scale.
    /// </remarks>
    function  ResizeHitZone: Integer;
    /// <summary>Width the header sort button takes (current DPI).</summary>
    /// <remarks>
    ///   Warning: the drawn place and the pressed place must both look at this one. With separate constants, what is
    ///   seen and what is pressed diverge at high scale.
    /// </remarks>
    function  SortBtnW: Integer;
    /// <summary>Width the header filter button takes (current DPI).</summary>
    /// <remarks>Warning: a function for the same reason as <see cref="SortBtnW"/>.</remarks>
    function  FilterBtnW: Integer;
    /// <summary>Whether that column header has a filter button (<c>goFiltering</c> + <c>Filterable</c>).</summary>
    function  HasFilterBtn(AColIndex: Integer): Boolean;
    /// <summary>
    ///   Width the sort button must step aside by within the header cell - the filter button's width if there is one,
    ///   otherwise 0.
    /// </summary>
    function  SortBtnShift(AColIndex: Integer): Integer;
    /// <summary>Margin auto fit adds to the text width (current DPI).</summary>
    /// <remarks>
    ///   Warning: the <c>AutoFitPadding</c> property is a 96 DPI logical value. The text width is already physical
    ///   pixels, so scale it here before adding - otherwise at high scale only the margin gets relatively narrow and
    ///   text sticks to the column boundary.
    /// </remarks>
    function  ScaledAutoFitPadding: Integer;
    /// <summary>Scales a 96 DPI logical value up to this grid's current scale.</summary>
    /// <remarks>
    ///   Warning: drawing, measuring and hit testing must all go through this. Scaling only one side splits what is
    ///   seen from what is pressed, and since development is at 96 DPI it does not show.
    /// </remarks>
    function  Sc96(AValue: Integer): Integer; inline;
    procedure PaintGroupByBox;
    procedure SetShowGroupByBox(AValue: Boolean);
    procedure SetShowGroupSummaries(AValue: Boolean);
    /// <summary>Whether the cell's check can be pressed to change it.</summary>
    /// <remarks>
    ///   Warning: separate from editability. A selection check is not editing, so it often has to be open in read-only
    ///   grids too (<c>cmAlways</c>).
    ///   <para>Warning: the judgment is gathered here alone - if drawing, click handling and UIA each judge
    ///   separately, a "visible but not pressable" state arises.</para>
    /// </remarks>
    /// <param name="ACol">Column index.</param>
    /// <param name="ARow">Screen row index.</param>
    /// <returns>True if it can be changed.</returns>
    function  CanToggleCheck(ACol, ARow: Integer): Boolean;
    /// <summary>Whether the state allows holding two or more selections.</summary>
    /// <remarks>
    ///   Warning: <c>smCell</c> is always one cell regardless of <c>goMultiSelect</c>. If multiple is needed use
    ///   <c>smRange</c>. <c>goMultiSelect</c> only turns on multiple rows of <c>smRow</c>.
    /// </remarks>
    /// <returns>True if multiple selection is allowed.</returns>
    function IsMultiSelect: Boolean;
    /// <summary>Whether it is in Excel style rectangular range selection mode.</summary>
    /// <returns>True if <c>SelectionMode</c> is <c>smRange</c>.</returns>
    function IsRangeSelect: Boolean;
    /// <summary>Selects a whole column. Interprets Shift/Ctrl combinations.</summary>
    /// <param name="ACol">Target column.</param>
    /// <param name="AShift">Modifier keys pressed. Shift=range from the anchor column, Ctrl=add to the
    /// selection.</param>
    procedure SelectColumnRange(ACol: Integer; AShift: TShiftState);
    function FindMerge(ACol, ARow: Integer; out AMerge: TMergeRange): Boolean;
    /// <summary>Whether one cell is selected - the judgment in cell selection mode.</summary>
    /// <remarks>
    ///   Warning: cell rendering and merged cell rendering must use the same rule. With the rule in two places they
    ///   diverge - merged cells alone failed to draw cell selection and looked like "clicking does not work".
    /// </remarks>
    /// <param name="ACol">Column index.</param>
    /// <param name="ARow">Display row index.</param>
    /// <returns>True if selected. Always False in row selection mode.</returns>
    function IsCellSelected(ACol, ARow: Integer): Boolean;
    /// <summary>Whether it is the active cell within a range selection - the cell to leave unpainted rather than in the
/// selection color.</summary>
    /// <remarks>
    ///   Excel paints the range blue but leaves the one reference cell unpainted. Without it you cannot see where
    ///   input starts. Both the ordinary cell and merged cell renderers use it.
    /// </remarks>
    /// <param name="ACol">Column index.</param>
    /// <param name="ARow">Display row index.</param>
    /// <returns>True if it is the active cell to leave empty. False if the selection is a single cell.</returns>
    function IsRangeActiveCell(ACol, ARow: Integer): Boolean;
    /// <summary>Horizontal width a merge covers (sum of column widths of the anchor line).</summary>
    /// <param name="AMerge">Target merge.</param>
    function MergeSpanWidth(const AMerge: TMergeRange): Integer;
    function MergedCellRect(const AMerge: TMergeRange): TRect;
    procedure PaintMergedCells;
    /// <summary>Draws the boundary line between the fixed area and the scroll area.</summary>
    /// <remarks>
    ///   Warning: not drawn per row. Merged cells skip row rendering and are drawn separately later, so drawing per
    ///   row changes the number of strokes stacked at the same place depending on merges and values, making the
    ///   thickness look uneven.
    /// </remarks>
    /// <param name="ATop">Start Y of the boundary line.</param>
    /// <param name="ABottom">End Y of the boundary line.</param>
    procedure PaintFixedSeparators(ATop, ABottom: Integer);
    /// <summary>Draws the detail title line and data rows.</summary>
    /// <param name="ACanvas">Canvas.</param>
    /// <param name="ARow">Display row index.</param>
    /// <param name="AY">Row top Y.</param>
    procedure PaintDetailRow(ARow, AY: Integer);
    /// <summary>Rectangle of a master row's detail expand toggle. Empty rectangle if there is nothing to expand.</summary>
    /// <param name="AVisualRow">Display row index.</param>
    function  DetailToggleRect(AVisualRow: Integer): TRect;
    /// <summary>Display row of the detail expand toggle at the coordinates. -1 if none.</summary>
    /// <param name="AX">Control coordinate X.</param>
    /// <param name="AY">Control coordinate Y.</param>
    function  DetailToggleAt(AX, AY: Integer): Integer;
    /// <summary>Whether a merge spans several rows. Such a cell is seen in row selection as the label of the group - it is
/// neither painted nor outlined whichever row is selected.</summary>
    function  MergeSpansRows(const AMerge: TMergeRange): Boolean;
    /// <summary>Segments of the row selection border - excluding merged cells spanning several rows, one per run of
/// consecutive columns.</summary>
    function  RowFrameParts(ARow: Integer): TArray<TRect>;
    procedure PaintFocusCell;
    /// <summary>Rectangle of the fill handle. Empty rectangle if the handle is not to be shown.</summary>
    /// <returns>Handle area in control coordinates.</returns>
    function FillHandleRect: TRect;
    /// <summary>Whether the fill handle is to be shown.</summary>
    /// <remarks>
    ///   Warning: not shown without <c>OnFillRange</c>. A handle that does nothing when dragged is a lie.
    /// </remarks>
    /// <returns>True if the handle can be drawn.</returns>
    function CanShowFillHandle: Boolean;
    /// <summary>Gets the fill target range from the drag position.</summary>
    /// <remarks>
    ///   The rectangle enclosing both the source and the cell now pointed at - it grows horizontally and vertically
    ///   together, so dragging diagonally widens at once.
    /// </remarks>
    /// <param name="AX">Control coordinate X.</param>
    /// <param name="AY">Control coordinate Y.</param>
    /// <returns>Target range including the source.</returns>
    function FillTargetAt(AX, AY: Integer): TGridRange;
    /// <summary>Draws the fill handle and the outline of the target range being dragged.</summary>
    procedure PaintFillHandle;
    /// <summary>Recomputes the target of the drag in progress from the last mouse position.</summary>
    /// <remarks>
    ///   Warning: used by both the auto scroll timer and MouseMove. The drag kind must be told apart only here so the
    ///   scroll side is not missed when adding a new drag - when the fill drag was added, auto scroll was in fact
    ///   missing.
    /// </remarks>
    procedure UpdateActiveDragTarget;
    /// <summary>Reports that the fill drag ended. Raises <c>OnFillRange</c>.</summary>
    /// <param name="ASource">Range where the drag started.</param>
    /// <param name="ATarget">Range to fill. Includes <c>ASource</c>.</param>
    /// <param name="AShift">Modifier keys held when the drag started.</param>
    procedure DoFillRange(const ASource, ATarget: TGridRange; AShift: TShiftState); virtual;
    /// <summary>Puts one cell change into the undo batch. Recorded only when a batch is open.</summary>
    /// <param name="ACol">Column.</param>
    /// <param name="ARow">Data row.</param>
    /// <param name="AOldValue">Value before the change.</param>
    /// <param name="ANewValue">Value after the change.</param>
    procedure RecordUndo(ACol, ARow: Integer; const AOldValue, ANewValue: string);
    procedure ApplyUndoBlob(ACol, ARow: Integer; const AData: TBytes);
    /// <summary>Writes one batch back into the cells.</summary>
    /// <param name="ABatch">Batch to apply.</param>
    /// <param name="AUseOld">True for <c>OldValue</c> (undo), False for <c>NewValue</c> (redo).</param>
    procedure ApplyUndoBatch(const ABatch: TGridUndoBatch; AUseOld: Boolean);
    procedure ApplyUndoEntry(const AEntry: TGridUndoEntry; AUndoing: Boolean);
    /// <summary>Undo and redo write back one cell. When change tracking, adjusts the tracker too.</summary>
    /// <param name="ACol">Column.</param>
    /// <param name="ARow">Data row.</param>
    /// <param name="AValue">Value to write.</param>
    procedure ApplyUndoCell(ACol, ARow: Integer; const AValue: string);
    /// <summary>Body of <c>InsertRow</c> - can specify the screen position (for restoring).</summary>
    /// <param name="AIndex">Data row to insert.</param>
    /// <param name="AViewIndex">Screen position. -1 uses the <c>AddToSortMap</c> rule.</param>
    procedure InsertRowAt(AIndex, AViewIndex: Integer);
    /// <summary>Puts a new data row into the screen order list (FSortMap).</summary>
    /// <param name="ADataRow">Data row to put in. The later entries must already have been shifted by one.</param>
    /// <param name="AViewIndex">Screen position to place it. -1 means the data position when there is no sort, the
    /// very end when there is.</param>
    procedure AddToSortMap(ADataRow, AViewIndex: Integer);
    /// <summary>Detaches the cell changes collected in the batch as one step and appends it to
/// <c>FUndoBatchSteps</c>.</summary>
    procedure FlushUndoCells;
    /// <summary>Stacks one operation. If a batch is open it is collected until closed.</summary>
    /// <param name="AEntry">Operation to stack.</param>
    procedure PushUndoEntry(const AEntry: TGridUndoEntry);
    function  SnapshotRow(ADataRow: Integer): TGridRowSnapshot;
    procedure RestoreRow(const ASnapshot: TGridRowSnapshot);
    /// <summary>Restores several deleted rows at once - the same as calling <see cref="RestoreRow"/> in array
/// order.</summary>
    procedure RestoreRows(const ASnapshots: TArray<TGridRowSnapshot>);
    procedure RecordRowsDeleted(const ARows: TArray<TGridRowSnapshot>);
    procedure RecordRowInserted(ADataRow: Integer);
    procedure RecordRowMoved(AFrom, ATo: Integer);
    /// <summary>The data area rectangle minus the sides covered by the control border (<c>goBorder</c>,
    /// <c>BorderEdges</c>).</summary>
    /// <remarks>
    ///   Warning: the border is drawn after the cells (the <c>goBorder</c> and <c>BorderEdges</c> blocks at the end of
    ///   Paint) - so a line on the far left or top of the data area is covered by the border and disappears.
    ///   Defect seen: selecting a cell of the first column, the left side of the focus rectangle was not visible (top,
    ///   bottom and right were). It appeared only in grids with <c>goBorder</c> on and stayed hidden long.
    ///   Warning: so focus and selection borders are drawn inset by this thickness.
    /// </remarks>
    function  FrameClip: TRect;
    /// <summary>Draws the outer border of each selection range. Shows the selected chunk at a glance like Excel.</summary>
    /// <remarks>
    ///   Warning: rectangles are obtained with <c>CellRect</c>. Scroll, fixed column and multi line rules are already
    ///   in there, so recomputing here would make the two diverge.
    /// </remarks>
    procedure PaintSelectionBorder;
    procedure SetNullStyle(AValue: TNullStyle);
    function ColAtX(AX: Integer): Integer;
    /// <summary>
    ///   Column neighboring left or right on the same line.
    /// </summary>
    /// <remarks>
    ///   Warning: searched in column index order. A slot's X restarts from 0 in each pass (scroll, left fixed, right
    ///   fixed), so comparing X across passes reverses the order.
    ///   <para>Hidden columns have no slot, so they are skipped naturally.</para>
    /// </remarks>
    /// <param name="ACol">Current column.</param>
    /// <param name="ADelta">+1 is right, -1 is left.</param>
    /// <returns>Column to move to. <paramref name="ACol"/> itself if there is nowhere further.</returns>
    function NextCellCol(ACol, ADelta: Integer): Integer;
    /// <summary>
    ///   Moves to the line above or below within the same row.
    /// </summary>
    /// <remarks>
    ///   A flat grid has one line so this is always False - the caller then moves rows.
    ///   A column stretched vertically (covering several lines) has itself above and below, so also False.
    /// </remarks>
    /// <param name="ACol">Current column.</param>
    /// <param name="ADelta">+1 is down, -1 is up.</param>
    /// <param name="ANewCol">Column to move to.</param>
    /// <returns>True if there is somewhere to move within the same row.</returns>
    function NextCellLine(ACol, ADelta: Integer; out ANewCol: Integer): Boolean;
    /// <summary>
    ///   Column horizontally nearest on the specified line.
    /// </summary>
    /// <remarks>
    ///   Warning: used when crossing a row boundary. Keeping the column and moving only the row jumps two cells down
    ///   on screen - pressing down on the second line, the first line of the next row is the cell directly below.
    ///   <para>Itself is also a candidate - a vertically stretched column covers the target line too, so staying in
    ///   place is right.</para>
    /// </remarks>
    /// <param name="ACol">Reference column (the horizontal position is taken from it).</param>
    /// <param name="ATargetLine">Line to move to.</param>
    /// <returns>Column index. -1 if not found.</returns>
    function NearestColInLine(ACol, ATargetLine: Integer): Integer;
    function DataRight: Integer;
    /// <summary>Width of the vertical scrollbar strip (px). Taken from the common spec (TScrollBarRenderer) and DPI
/// scaled.</summary>
    function VScrollW: Integer;
    function GetEffectiveHScrollHeight: Integer;
    procedure ApplyFilters;
    procedure RebuildFilterMap;
    { Helper that splits only the FFilterTree judgment out of the row loop of RebuildFilterMap - the row number is passed
      in a field (FFilterEvalRow). Creating a closure per row would allocate a capture frame per row, and capturing the
      loop variable has the trap of iterations sharing a slot. }
    function  EvaluateFilterTreeRow(ARow: Integer): Boolean;
    /// <summary>Creates the two callbacks used for tree evaluation only once (they capture fields, so no reason to create
/// per row).</summary>
    procedure EnsureFilterEvalProcs;
    /// <summary>As what value the filter compares this column - maps the column type to the model's kind.</summary>
    function  FilterColumnKind(ACol: Integer): TFilterColumnKind;
    /// <summary>Column name to use in the filter summary. Empty string if out of range.</summary>
    function  FilterColumnName(ACol: Integer): string;
    /// <summary>Empties the builder tree - deletes children and resets the root combine mode to fgkAnd.</summary>
    procedure ResetFilterTreeNodes;
    procedure DoSort;
    procedure ClearSelectionAndNotify;
    procedure UpdateActiveFiltersFlag;
    function FindSortKeyIndex(AColIndex: Integer): Integer;
    function FixedColsWidth: Integer;
    /// <summary>Sum of widths of the right fixed columns. 0 if none fixed.</summary>
    function FixedColsRightWidth: Integer;
    /// <summary>
    ///   Column index where right fixing starts. At or above this value it is a right fixed column.
    /// </summary>
    /// <returns><c>FColumns.Count</c> if none fixed (= not applicable).</returns>
    function FixedRightStartIndex: Integer;
    function FooterAreaHeight: Integer;
    function HasHeaderGroups: Boolean;
    function IsFixedCol(AColIndex: Integer): Boolean;
    procedure CreateInplaceEditors;
    procedure EditorExit(Sender: TObject);
    /// <summary>Whether the currently open editor is showing its own popup.</summary>
    /// <returns>True if a popup is open.</returns>
    function  EditorHasPopup: Boolean;
    procedure IndicatorChanged(Sender: TObject);
    procedure EditorKeyDown(Sender: TObject; var Key: Word; Shift: TShiftState);
    { Is it the editor editing the cell now, or a control inside it }
    function  EditorHolds(AControl: Vcl.Base.Controls.TControl): Boolean;
    { The editor commits what was being typed as the value (FinishEdit) }
    function  FinishEditor: Boolean;
    procedure EditorKeyPress(Sender: TObject; var Key: Char);
    { Characters typed into the editor are also seen by the grid's OnKeyPress }
    procedure TellEditorChar(Sender: TObject; var Key: Char);
    procedure WireControl(AControl: TControl);
    procedure SetImeOfEditor(AEditor: TObject);
    procedure PutBackImeOfEditor;
    procedure ControlEditorKeyDown(Sender: TObject; var Key: Word; Shift: TShiftState);
    procedure NamedEditorKeyDown(Sender: TObject; var Key: Word; Shift: TShiftState);
    procedure MemoEditorKeyDown(Sender: TObject; var Key: Word; Shift: TShiftState);
    function  GetEffectiveEditorKind(ACol: Integer): TEditorKind;

    { IGridEditorHost - the channel through which registered user editors report the end of editing.
      The ten built in editors use OnExit/OnKeyDown wiring and do not take this path. }
    procedure EditorCommit;
    procedure EditorCancel;
    /// <summary>Turns a stored value into the text shown on screen - lookup substitution and display format.</summary>
    /// <param name="ADataRow">
    ///   Give the data row to also see the cell format (<c>csfNumberFormat</c>). <c>-1</c> (default) looks only at
    ///   the column format - for places that do not know the row (measuring header width and so on).
    /// </param>
    function FormatDisplayValue(const AValue: string; AColumn: TGridColumn;
      ADataRow: Integer = -1): string;
    procedure SetEditTracking(AValue: Boolean);
    procedure ToggleBoolean;
    { Flips the check of that cell (column ACol, screen row ARow). True if changed. ToggleBoolean calls this for the
      focus cell. }
    function ToggleCheckAt(ACol, ARow: Integer): Boolean;
    { Does this column remember checks by key. If so, AKeyCol is the column holding the key. }
    function KeyedCheckColumn(ACol: Integer; out AKeyCol: Integer): Boolean;
    procedure DoCheckChange(ACol: Integer);
    function GetActualRowHeight(ARow: Integer): Integer;
    { Default row height needed if any two line (SubTextColumn) column is visible. 0 if none. }
    function SubTextRowHeight: Integer;
    /// <summary>If there is a truncated line, returns the cell's whole text as tooltip text (empty string if
/// none).</summary>
    /// <param name="ACol">Column.</param>
    /// <param name="ARow">Screen row.</param>
    /// <returns>The whole text joined with line breaks. Empty string if no line is truncated.</returns>
    function TruncatedCellHint(ACol, ARow: Integer): string;
    function GetCell(ACol, ARow: Integer): string;
    function GetRowCount: Integer;
    /// <summary>Header master check state (0=none 1=some 2=all) - in internal mode returns the cache until the data
/// changes.</summary>
    /// <remarks>
    ///   Warning: scanning all rows on every draw is slow with many rows. The header is redrawn on hover too. A check
    ///   change goes through SetCell, so DataChanged makes the cache stale.
    /// </remarks>
    function HeaderCheckState(ACol: Integer): Integer;
    function ComputeHeaderCheckState(ACol: Integer): Integer;
    procedure ToggleHeaderCheck(ACol: Integer);
    function GetSelectedCell(AIndex: Integer): TCellCoord;
    function GetSelectedCellCount: Integer;
    function GetSelectedRange(AIndex: Integer): TGridRange;
    function GetSelectedRangeCount: Integer;
    function GetSelectionBounds: TGridRange;
    function GetSelectedRow(AIndex: Integer): Integer;
    function GetSelectedRowCount: Integer;
    procedure InitThemeColors(ATheme: TGridTheme);
    procedure InvalidateHeaderBand;
    procedure InvalidateHScrollBand;
    procedure InvalidateVScrollBand;
    /// <summary>Scans the selected cells in data coordinates. Returns the number of cells scanned.</summary>
    /// <remarks>Group header and subtotal rows are skipped. 0 if not in internal mode.</remarks>
    function  EnumSelectedCells(AProc: TProc<Integer, Integer>): Integer;
    /// <summary>
    ///   Draws one data cell entirely: background, highlight, conditional formatting and content.
    /// </summary>
    /// <remarks>
    ///   Warning: shared by the three passes (scroll area, left fixed, right fixed) - do not duplicate it per pass.
    /// </remarks>
    /// <param name="ACanvas">Canvas to pass to cell content rendering.</param>
    /// <param name="ACtx">Values computed only once per row.</param>
    /// <param name="ACol">Column index.</param>
    /// <param name="AX">Left X of the cell.</param>
    /// <param name="AWidth">Cell width.</param>
    /// <param name="AFillBg">
    ///   True paints the row background first. The fixed area has scrolled cells passing underneath, so it must be
    ///   True there.
    /// </param>
    procedure PaintDataCell(const ACtx: TRowPaintCtx;
      ACol, AX, AWidth: Integer; AFillBg: Boolean);
    /// <summary>Draws one footer cell (aggregate value). Shared by the three passes.</summary>
    /// <param name="ACol">Column index.</param>
    /// <param name="AX">Left X of the cell.</param>
    /// <param name="AWidth">Cell width.</param>
    /// <param name="ATop">Footer top Y.</param>
    /// <param name="ABottom">Footer bottom Y.</param>
    procedure PaintFooterCell(ACol, AX, AWidth, ATop, ABottom: Integer);
    procedure PaintCell(ACol, ARow, AX, AY, AW, AH: Integer);
    { Background color of rows that are neither selected nor hovered }
    function  RowGround(ARow: Integer): TColor;
    procedure PaintFooter;
    procedure PaintHeader;
    procedure PaintHScrollBar;
    procedure PaintHeaderCol(AColIndex, AX, ATop, ABot, AW, ATextY: Integer);
    procedure PaintRow(ARow, AY: Integer);
    procedure PaintSortIndicator(AX, AY: Integer; AOrder: TSortOrder);
    procedure PaintVScrollBar;
    function RowAtY(AY: Integer): Integer;
    function RowTop(ARow: Integer): Integer;
    procedure SetActualRowHeight(ARow, AValue: Integer);
    procedure SetFooterHeight(AValue: Integer);
    procedure PaintFooterBox(AX, AWidth, ATop, ABottom: Integer);
    procedure SetAlternateEmptyRows(AValue: Boolean);
    procedure PushPartFont(const APart: TResolvedStyle);
    procedure PopPartFont;
    procedure SetHeaderHeight(AValue: Integer);
    procedure SetCell(ACol, ARow: Integer; const AValue: string);
    procedure SetCol(AValue: Integer);
    procedure SetColumns(AValue: TGridColumns);
    procedure SetDataMode(AValue: TGridDataMode);
    procedure SetFixedCols(AValue: Integer);
    procedure SetFixedColsRight(AValue: Integer);
    procedure SetFixedRows(AValue: Integer);
    procedure SetHeaderStyle(AValue: TGridHeaderStyle);
    procedure SetDefaultRowHeight(AValue: Integer);
    procedure SetBorderEdges(const AValue: TBorderEdges);
    procedure SetOptions(AValue: TGridOptions);
    procedure SetEditorMode(AValue: Boolean);
    procedure SetSelectionMode(AValue: TSelectionMode);
    procedure SetDetailColumns(AValue: TGridColumns);
    function  IsColumnsStored: Boolean;
    function  IsCustomMenuItemsStored: Boolean;
    function  IsDetailColumnsStored: Boolean;
    function  IsThemeStored: Boolean;
    procedure SetDetailIndent(AValue: Integer);
    procedure SetDetailRowHeight(AValue: Integer);
    procedure SetShowDetailHeader(AValue: Boolean);
    procedure SetOnGetDetailCount(AValue: TGridDetailCountEvent);
    procedure SetHScrollBarStyle(AValue: TScrollBarStyle);
    procedure SetVScrollBarStyle(AValue: TScrollBarStyle);
    procedure SetShowFooter(AValue: Boolean);
    procedure SetShowHeader(AValue: Boolean);
    procedure SetRowCount(AValue: Integer);
    function  GetColors: TGridColors;
    procedure SetColors(const AValue: TGridColors);
    procedure SetTheme(AValue: TGridTheme);
    procedure SetTopRow(AValue: Integer);
    /// <summary>
    ///   Picks the image file of an ekImage cell (cell value = file path).
    /// </summary>
    /// <remarks>
    ///   Handled as an "immediate action" like a check box without an editor object - if an in-place editor showed a
    ///   modal dialog, the focus and lifetime rules would break. An app wanting its own picker UI can intercept it in
    ///   <c>OnEdit</c> with <c>Handled</c>.
    /// </remarks>
    procedure PickImageFile;
    function TotalColumnsWidth: Integer;
    procedure UpdateIndicatorOffset;
    procedure UpdateScrollBars;
    function VScrollBarLeft: Integer;
    /// <summary>Moves the horizontal scroll position. Clamps to the range and repaints.</summary>
    /// <param name="AValue">Desired scroll position (px).</param>
    procedure ScrollHorzTo(AValue: Integer);
    function VScrollBarState: TScrollBarState;
    /// <summary>Current state of the horizontal scrollbar. Makes drawing and judging use the same values.</summary>
    /// <returns>State to pass to the renderer.</returns>
    function HScrollBarState: TScrollBarState;
    function HScrollHitBounds(out ATop, ABot: Integer): Boolean;

    procedure StartAutoScrollTimer;
    procedure StopAutoScrollTimer;
    procedure StartLoadingTimer;
    procedure StopLoadingTimer;
    procedure SetLoading(AValue: Boolean);
    procedure SetLoadingText(const AValue: string);
    procedure SetEmptyText(const AValue: string);
    procedure SetShowEmptyText(AValue: Boolean);
    procedure PaintEmptyText;
    procedure PaintLoadingOverlay;
    /// <summary>Whether one press opens editing in this column - the column's <c>EditTrigger</c> overrides the grid's
/// <c>AutoEdit</c>.</summary>
    function  EffectiveAutoEdit(ACol: Integer): Boolean;
    /// <summary>Whether the cell of a screen row has text. Group header and new item rows count as empty.</summary>
    function  IsCellFilled(ACol, AVisualRow: Integer): Boolean;
    /// <summary>Ctrl+Up/Down - finds the end row of the data block by Excel rules.</summary>
    function  BlockEdgeRow(ACol, ARow, ADir: Integer): Integer;
    /// <summary>Ctrl+Left/Right - finds the end column of the data block by Excel rules (visible columns only).</summary>
    function  BlockEdgeCol(ACol, ARow, ADir: Integer): Integer;
    procedure WMDestroy(var Message: TWMDestroy); message WM_DESTROY;
    procedure UpdateDragSelection;
    procedure WMChar(var Message: TWMChar); message WM_CHAR;
    /// <summary>When a gesture starts on this control - tells Windows it will take pans.</summary>
    procedure WMGestureNotify(var AMsg: TMessage); message WM_GESTURENOTIFY;
    /// <summary>Turns a pan gesture into row and horizontal scrolling.</summary>
    procedure WMGesture(var AMsg: TMessage); message WM_GESTURE;
    /// <summary>
    ///   Body of <c>goIncrementalSearch</c> - collects typed characters and moves to the row starting with them in the
    ///   current column.
    /// </summary>
    /// <param name="AChar">The character just typed.</param>
    procedure IncrementalSearchChar(AChar: Char);
    /// <summary>Height of the preview band attached to this row (device px). 0 means no band.</summary>
    function  PreviewBandHeight(ARow: Integer): Integer;
    /// <summary>Text to draw in the preview band - asks <see cref="OnGetRowPreview"/>.</summary>
    function  RowPreviewText(ARow: Integer): string;
    procedure WMGetDlgCode(var Message: TWMGetDlgCode); message WM_GETDLGCODE;
    procedure WMGridShowEditor(var Message: TMessage); message WM_GRID_SHOWEDITOR;
    /// <summary>
    ///   So that in the form designer header column boundaries can be dragged to set widths and headers pressed to
    ///   select or dragged to reorder - takes the mouse only at those places (the rest is the designer's: selecting
    ///   and moving the grid).
    /// </summary>
    procedure CMDesignHitTest(var AMsg: TCMDesignHitTest); message CM_DESIGNHITTEST;
    procedure WMTimer(var Message: TWMTimer); message WM_TIMER;
    procedure CMDialogKey(var AMsg: TCMDialogKey); message CM_DIALOGKEY;
    procedure CMMouseLeave(var AMsg: TMessage); message CM_MOUSELEAVE;
    procedure CellHintWatchTick(ASender: TObject);
    procedure WMIMEStartComposition(var Message: TMessage); message WM_IME_STARTCOMPOSITION;
    procedure WMIMEComposition(var Message: TMessage); message WM_IME_COMPOSITION;
    procedure WMIMEEndComposition(var Message: TMessage); message WM_IME_ENDCOMPOSITION;
    procedure WMIMEChar(var Message: TMessage); message WM_IME_CHAR;
    function  CompositionEditor: TWinControl;
    procedure TypeOverEditor;
    { an input method would take the digits and the space for a composition, which these cells have no use for }
    function  CellTakesComposedText: Boolean;
    { after another cell got the focus, or its column changed }
    procedure FollowImeOfCell;
    { its column's ImeMode, or the grid's; imDisable for a check, a date, a number }
    function  ImeModeOfCell: TImeMode;
    function  ForwardImeToEditor(var AMessage: TMessage): Boolean;
    procedure SettleEditorComposition(const AEditor: IGridInplaceEditor; AAccept: Boolean);
  protected
    function  PaintsChosenColor: Boolean; override;
    procedure ColorApplied; override;
    procedure FontApplied; override;
    function  IsDefaultColor(AValue: TColor): Boolean; override;
    /// <summary>
    ///   Decides the editor to use for this column - if <see cref="TGridColumn.EditorName"/> is found in the registry
    ///   (<see cref="TGridEditors"/>) returns that, otherwise the default editor of
    ///   <see cref="GetEffectiveEditorKind"/>.
    /// </summary>
    /// <param name="ACol">Column index.</param>
    /// <returns>The editor. nil for kinds without an editor (check box, progress bar and so on).</returns>
    /// <remarks>Warning: an unregistered name is silently ignored and it falls back to the default path - blocking
    ///   cell editing entirely over one wrong name would make the cause hard to find.
    ///   <para>Virtual - descendant grids that create editors with their own method (Delphi's <c>CreateEditor</c>)
    ///   override it.</para></remarks>
    function  ResolveInplaceEditor(ACol: Integer): IGridInplaceEditor; virtual;
    /// <summary>Starts editing the selected cell. Does nothing if the cell cannot be edited or is already being
/// edited.</summary>
    procedure ShowEditor;
    /// <summary>Ends editing. If validation rejects, the editor stays (<see cref="IsEditing"/>).</summary>
    /// <param name="AAccept">True writes the value into the cell, False discards it.</param>
    procedure HideEditor(AAccept: Boolean);
    /// <summary>Call after changing the value of the cell being edited in code and matching the editor's text. The current
///   text becomes the "untouched text", so if the user later types it back to the first value it still counts as
///   edited.</summary>
    procedure EditorTextWasSet;
    /// <summary>Whether a cell is being edited.</summary>
    property IsEditing: Boolean read FEditing;
    function  DrawsLiteralText: Boolean; override;
    procedure CancelPointerTracking; override;
    /// <summary>Column at the header column boundary (resize place). -1 if none. The same judgment as the resize start in
/// MouseDown.</summary>
    function  ColResizeEdgeAt(X, Y: Integer): Integer;
    /// <summary>Where the dragged column would go if dropped at AX (before that column). Descendants narrow the droppable
/// places.</summary>
    function  FindInsertCol(AX: Integer): Integer; virtual;
    /// <summary>Whether this column can be moved by dragging the header. By default all True.</summary>
    function  CanMoveColumn(ACol: Integer): Boolean; virtual;
    /// <summary>What the pressed mouse is doing now.</summary>
    function  PointerAction: TGridPointerAction;
    /// <summary>What the pressed mouse will do has been decided (<see cref="PointerAction"/>). Comes before
/// OnMouseDown.</summary>
    procedure PointerActionStarted; virtual;
    { Starts dragging where the mouse was pressed - MouseMove and MouseUp take over from there. Used by descendant grids
      without an indicator at their own handle place (fixed column). }
    procedure StartSizingColumn(ACol, AX: Integer);
    procedure StartSizingRow(ARow, AY: Integer);
    procedure StartMovingColumn(ACol, AX, AY: Integer);
    procedure StartMovingRow(ARow: Integer);
    /// <summary>After a row was moved - drag, Alt+arrow, <c>MoveRow</c> and undo all. Data row numbers.</summary>
    procedure RowWasMoved(AFrom, ATo: Integer); virtual;
    /// <summary>After the height of one row changed. Data row number.</summary>
    procedure RowHeightWasSet(ARow: Integer); virtual;
    /// <summary>Row count, column count or column width may have changed - every changing path passes here (once at the
///   end during batch updates). Descendants compare what differs.</summary>
    procedure LayoutMayHaveChanged; virtual;
    /// <summary>Moves the current cell. A screen row while sorted or filtered.</summary>
    /// <param name="AKeepAnchor">True keeps the selection anchor cell and selects from it to the new cell (same as
    /// Shift+move).</param>
    /// <param name="AShow">True scrolls so the new cell is visible.</param>
    procedure MoveCurrentTo(ACol, ARow: Integer; AKeepAnchor, AShow: Boolean);
    /// <summary>Column header during design to that column.</summary>
    function  DesignItemAt(AX, AY: Integer): TPersistent; override;
    /// <summary>True - column dragging uses the grid's own drag (insertion mark, bands).</summary>
    function  DesignOwnsMouse: Boolean; override;
    /// <summary>
    ///   Raises <see cref="OnRowMoveRequest"/> (virtual mode only).
    /// </summary>
    /// <param name="AFrom">Row where the drag started.</param>
    /// <param name="ATo">Row where it was dropped.</param>
    /// <param name="AHandled">Comes back True if the app actually moved it.</param>
    procedure DoRowMoveRequest(AFrom, ATo: Integer; var AHandled: Boolean); virtual;

    /// <summary>Horizontal width the text can actually use in that cell (px).</summary>
    /// <param name="ACol">Column.</param>
    /// <param name="ARow">Screen row.</param>
    /// <returns>Available width minus padding. Descendants further subtract indentation and so on.</returns>
    /// <remarks>
    ///   Warning: the drawing side and the judging side must see the same value. With the available width computed in
    ///   two places they will diverge, and the symptom is the tooltip appearing wrongly, hard to notice by eye.
    ///   <c>TTreeList</c> overrides this to subtract indentation, check box and icon.
    /// </remarks>
    function CellTextAvailWidth(ACol, ARow: Integer): Integer; virtual;
    /// <summary>Horizontal coordinate where the text starts in that cell (control based).</summary>
    /// <param name="ACol">Column.</param>
    /// <param name="ARow">Screen row.</param>
    /// <returns>Left x of the text. Descendants add indentation and so on.</returns>
    /// <remarks>
    ///   Warning: a pair with <see cref="CellTextAvailWidth"/> - one the width, one the start point.
    ///   Both are needed to put a tooltip exactly over the text, and both must see the same rule.
    /// </remarks>
    function CellTextLeft(ACol, ARow: Integer): Integer; virtual;
    /// <summary>Shows the truncated text tooltip at the cell's place (hides if the text is empty).</summary>
    /// <param name="ACol">Column. -1 hides.</param>
    /// <param name="ARow">Screen row.</param>
    /// <param name="AText">Text to show. An empty string hides.</param>
    procedure ShowCellHintAt(ACol, ARow: Integer; const AText: string);
    /// <summary>Whether master-detail is on (both the events and detail columns are needed).</summary>
    /// <remarks>
    ///   Warning: there is no separate switch - without someone to fill it there is nothing to expand (the same rule
    ///   as the fill handle being turned on by the presence of <c>OnFillRange</c>).
    /// </remarks>
    /// <returns>True if detail can be expanded.</returns>
    function  HasDetails: Boolean;
    /// <summary>Whether screen rows are not 1:1 with data rows (grouping or master-detail).</summary>
    /// <returns>True if the display row list must be used.</returns>
    function  UseDisplayRows: Boolean;
    /// <summary>Key holding the detail expanded state. Based on the data row.</summary>
    /// <remarks>
    ///   Warning: keyed by view index, one sort would expand the wrong row. A prefix is added so it does not mix with
    ///   group path keys.
    /// </remarks>
    /// <param name="AMasterDataRow">Master data row.</param>
    function  DetailPathKey(AMasterDataRow: Integer): string;
    /// <summary>Whether that master row's detail is expanded.</summary>
    /// <param name="AMasterDataRow">Master data row.</param>
    function  IsDetailExpanded(AMasterDataRow: Integer): Boolean;
    /// <summary>Whether a display row is detail (including the title line).</summary>
    /// <param name="AVisualRow">Display row index.</param>
    function  IsDetailRow(AVisualRow: Integer): Boolean;
    /// <summary>Rebuilds the display row list. Both grouping and master-detail call this.</summary>
    procedure RebuildRows;
    /// <summary>Appends detail title and data rows below an expanded master row.</summary>
    /// <param name="AMasterDataRow">Master data row.</param>
    procedure AppendDetailRows(AMasterDataRow: Integer);
    /// <summary>Number of detail rows attached to a master data row. Negative counts as 0.</summary>
    /// <param name="AMasterDataRow">Master data row.</param>
    /// <returns>Number of detail rows. 0 if none.</returns>
    function  DetailRowCount(AMasterDataRow: Integer): Integer;
    /// <summary>Display text of a detail cell.</summary>
    /// <param name="AMasterDataRow">Master data row.</param>
    /// <param name="ADetailRow">Row index within the detail.</param>
    /// <param name="ACol">Detail column index.</param>
    /// <returns>String to show. Empty string if there is no event.</returns>
    function  DetailCellText(AMasterDataRow, ADetailRow, ACol: Integer): string;
    /// <summary>Moves a column to another position. Row data and sort keys follow.</summary>
    /// <remarks>
    ///   Warning: descendants holding an array parallel to the columns (band membership and so on) must override this
    ///   and shuffle it too. Otherwise every column move attaches that information to the wrong column.
    /// </remarks>
    /// <param name="AFromIndex">Column to move.</param>
    /// <param name="AToIndex">Where to move it.</param>
    procedure MoveColumn(AFromIndex, AToIndex: Integer); virtual;
    /// <summary>
    ///   Builds the column layout. Descendants providing another layout (bands, multiple lines) override here.
    /// </summary>
    /// <remarks>
    ///   Warning: the only layout hook this grid opens. Rendering, hit testing and coordinate calculation look only at
    ///   the result list, so overriders need not duplicate long render functions.
    /// </remarks>
    /// <param name="ASlots">List to fill. Cleared before the call.</param>
    procedure BuildCellSlots(var ASlots: TArray<TGridCellSlot>); virtual;
    /// <summary>Invalidates the layout slots - rebuilt on next access.</summary>
    procedure InvalidateCellSlots;
    /// <summary>
    ///   Recomputes row count, visible rows and scroll range. Call after a descendant changes the layout.
    /// </summary>
    procedure UpdateMetrics;
    /// <summary>Slot list (rebuilt if needed).</summary>
    function  CellSlots: TArray<TGridCellSlot>;
    /// <summary>Finds the slot of a column. False for a hidden column.</summary>
    /// <param name="ACol">Column index.</param>
    /// <param name="ASlot">The slot found.</param>
    function  SlotOfColumn(ACol: Integer; out ASlot: TGridCellSlot): Boolean;
    /// <summary>Slot the column takes in that row. For a detail row it is found in the detail slots.</summary>
    /// <param name="ACol">Column index.</param>
    /// <param name="AVisualRow">Display row index.</param>
    /// <param name="ASlot">The slot found.</param>
    /// <returns>True if found.</returns>
    function  SlotOfColumnInRow(ACol, AVisualRow: Integer; out ASlot: TGridCellSlot): Boolean;
    /// <summary>
    ///   Cell slots that row uses. A detail row gets the detail slots.
    /// </summary>
    /// <remarks>
    ///   Warning: this must be the only place that knows slots differ by row kind. If this branch is scattered over
    ///   CellRect, hit testing, rendering and keyboard, one gets missed and screen and click silently diverge.
    /// </remarks>
    /// <param name="AVisualRow">Display row index.</param>
    /// <returns>Slot array to use for that row.</returns>
    function  SlotsForRow(AVisualRow: Integer): TArray<TGridCellSlot>;
    /// <summary>Builds the detail row layout.</summary>
    /// <param name="ASlots">List to fill.</param>
    procedure BuildDetailCellSlots(var ASlots: TArray<TGridCellSlot>); virtual;
    /// <summary>Detail slots (cached). Rebuilt when invalidated.</summary>
    /// <returns>Detail column layout.</returns>
    function  DetailCellSlots: TArray<TGridCellSlot>;
    /// <summary>Screen X of a slot - reflects the pass origin and scroll.</summary>
    /// <param name="ASlot">Target slot.</param>
    function  SlotScreenX(const ASlot: TGridCellSlot): Integer;
    /// <summary>Whether there is any slot belonging to that fixed direction.</summary>
    /// <remarks>
    ///   Warning: the judgment to open a render pass must be made by slots. Deciding by column count
    ///   (<c>FixedCols</c>), when a descendant grid fixes by another rule (band level fixing) the slots have fixed
    ///   columns but the drawing side skips them entirely - that place stays blank.
    /// </remarks>
    /// <param name="AKind">Fixed direction.</param>
    function  HasFixedSlots(AKind: TGridFixedKind): Boolean;
    /// <summary>
    ///   Column header at the coordinates - looks at the vertical position too.
    /// </summary>
    /// <remarks>
    ///   Warning: <c>ColAtX</c> looks only at X. With columns stacked in several lines there are two or more headers
    ///   at the same X and only the first line is ever hit - hover did not catch second line headers, so the sort and
    ///   filter buttons never appeared. Header area judgment must use this one.
    ///
    ///   The rectangle is obtained by the same rule as the drawing side (<c>SlotScreenX</c> +
    ///   <c>ColumnHeaderTop/Bottom</c>).
    /// </remarks>
    /// <param name="AX">Control coordinate X.</param>
    /// <param name="AY">Control coordinate Y.</param>
    /// <returns>Column index. -1 if not the header area or an empty spot.</returns>
    function  HeaderColAtPos(AX, AY: Integer): Integer;
    /// <summary>Column at the coordinates - looks down to the line within the row. <c>ColAtX</c> hits only the first
/// line.</summary>
    /// <param name="AX">Control coordinate X.</param>
    /// <param name="AY">Control coordinate Y.</param>
    /// <returns>Column index. -1 if none.</returns>
    function  CellColAtPos(AX, AY: Integer): Integer;
    /// <summary>Class of the columns. Called from the constructor.</summary>
    function  ColumnClass: TGridColumnClass; virtual;
    /// <summary>A cell of the data area was pressed with the left button. The base calls <see cref="OnCellClick"/>.</summary>
    /// <param name="ACol">Current column.</param>
    /// <param name="ADataRow">Data row.</param>
    /// <param name="AOnColumn">Whether a column was pressed. False means the indicator or right of the last
    /// column.</param>
    procedure CellPressed(ACol, ADataRow: Integer; AOnColumn: Boolean); virtual;
    /// <summary>A column header was pressed with the left button - excluding the filter button and the width adjusting
/// boundary.</summary>
    procedure HeaderPressed(ACol: Integer); virtual;
    /// <summary>Who draws the cells of this data row. Asked per cell.</summary>
    function  CellPainter(ADataRow: Integer): TGridCellPainter; virtual;
    /// <summary>Cell for the handler to draw. The drawing is done in <see cref="PaintHandledCells"/>.</summary>
    procedure QueueHandledCell(const ACell: TGridHandledCell); virtual;
    /// <summary>
    ///   All visible rows have been drawn - draws the collected cells. Drawing them all at once makes Direct2D and GDI
    ///   switch only once (<c>Vcl.CanvasFrame</c>: every switch reads the screen).
    /// </summary>
    procedure PaintHandledCells; virtual;
    /// <summary>
    ///   If the cell shows just one line of text, that text.
    /// </summary>
    /// <returns>False if it cannot be drawn with text alone, such as check, progress bar, picture, button, two lines,
    /// find highlight or NULL mark.</returns>
    function  PlainCellText(ACol, ADataRow: Integer; out AText: string): Boolean;
    /// <summary>Redraws the cell content with <c>Canvas.Font</c> (only while drawing). The background is not
/// painted.</summary>
    procedure PaintCellAgain(ACol, ARow: Integer; const ARect, AClip: TRect);
    /// <summary>Font of the row (with <c>::item</c> applied).</summary>
    procedure AssignItemFont(AFont: TFont);
    /// <summary>Rectangle of one column header cell. Obtained by the same rule as the drawing side.</summary>
    /// <param name="ACol">Column index.</param>
    /// <returns>Rectangle in control coordinates. Empty rectangle if there is no slot.</returns>
    function  HeaderColRect(ACol: Integer): TRect;
    /// <summary>
    ///   How many lines one data row has. Always 1 in a flat grid.
    /// </summary>
    /// <remarks>Row height becomes <c>existing row height × this value</c>.</remarks>
    function  RowLineCount: Integer; virtual;
    /// <summary>
    ///   Vertical segment taken by <c>ASpan</c> lines from <c>ALine</c> within a row.
    /// </summary>
    /// <remarks>
    ///   Warning: the line height rule must be only here. If <c>CellRect</c>, <c>CellColAtPos</c>,
    ///   <c>MergedCellRect</c> and <c>PaintRow</c> each computed <c>row height div line count</c>, then giving lines
    ///   different heights would require changing all four places, and missing one silently makes screen and click
    ///   diverge.
    ///
    ///   The default is equal division. A descendant giving each line a different height only needs to override this.
    /// </remarks>
    /// <param name="ARowHeight">Whole row height (px).</param>
    /// <param name="ALine">Start line (0-based).</param>
    /// <param name="ASpan">Number of lines taken (1 or more).</param>
    /// <param name="AOffset">Offset from the row top (px).</param>
    /// <param name="AHeight">Segment height (px). At least 1.</param>
    procedure LineBounds(ARowHeight, ALine, ASpan: Integer; out AOffset, AHeight: Integer); virtual;
    /// <summary>Fills Y and height of the row render context to match the lines the slot takes.</summary>
    /// <param name="ACtx">Context to fill.</param>
    /// <param name="ARowY">Row top Y.</param>
    /// <param name="ARowHeight">Whole row height.</param>
    /// <param name="ASlot">Target slot.</param>
    /// <param name="AMultiLine">Whether it is a multi line grid. If False the whole row is used.</param>
    procedure SetRowCtxLine(var ACtx: TRowPaintCtx; ARowY, ARowHeight: Integer;
      const ASlot: TGridCellSlot; AMultiLine: Boolean);
    /// <summary>Which line within a row a vertical coordinate is. Pairs with <c>LineBounds</c>.</summary>
    /// <param name="ARowHeight">Whole row height (px).</param>
    /// <param name="AOffset">Offset from the row top (px).</param>
    /// <returns>Line index (0-based). Out of range is clamped to the nearest line.</returns>
    function  LineAtOffset(ARowHeight, AOffset: Integer): Integer; virtual;
    /// <summary>
    ///   Whole header height (including band lines). A flat grid is just <c>HeaderHeight</c>.
    /// </summary>
    /// <remarks>
    ///   Warning: as the band hierarchy deepens the header must get that much taller. Places using coordinates below
    ///   the header, such as <c>ContentTop</c>, must look at this function, not <c>FHeaderHeight</c>.
    /// </remarks>
    function  HeaderTotalHeight: Integer; virtual;
    /// <summary>
    ///   Height the band lines take within the header. Column headers go below it.
    /// </summary>
    /// <remarks>
    ///   A flat grid uses half the header if there is any <c>HeaderGroup</c> (existing behavior).
    /// </remarks>
    function  HeaderBandsHeight: Integer; virtual;
    /// <summary>
    ///   Draws the band area of the header. A flat grid draws the one <c>HeaderGroup</c> line.
    /// </summary>
    /// <param name="ACanvas">Canvas.</param>
    /// <param name="ATop">Top Y of the band area.</param>
    /// <param name="ABottom">Bottom Y of the band area.</param>
    /// <param name="AKind">The pass being drawn (scroll, left fixed, right fixed).</param>
    /// <param name="ABaseX">Base X of this pass - a slot's X is added to it.</param>
    /// <param name="AClipLeft">Left clip boundary.</param>
    /// <param name="AClipRight">Right clip boundary.</param>
    procedure PaintHeaderBandArea(ATop, ABottom: Integer;
      AKind: TGridFixedKind; ABaseX, AClipLeft, AClipRight: Integer); virtual;
    /// <summary>
    ///   Top Y of a column header cell. By default below the band area.
    /// </summary>
    /// <remarks>
    ///   Warning: a column not belonging to a band must extend its header up into the band area - otherwise blank
    ///   space as many as the band lines remains above that column, growing with a deeper hierarchy.
    /// </remarks>
    /// <param name="ACol">Column index.</param>
    /// <param name="ABandTop">Top of the band area (= top of the whole header).</param>
    /// <param name="AColTop">Default top, below the band area, where column headers go.</param>
    /// <returns>Y at which to start drawing this column header.</returns>
    function  ColumnHeaderTop(ACol, ABandTop, AColTop: Integer): Integer; virtual;
    /// <summary>
    ///   Bottom Y of a column header cell. By default the bottom of the header area.
    /// </summary>
    /// <remarks>
    ///   A descendant stacking columns in several lines cuts at one line height - otherwise the upper line's header
    ///   covers the lower line.
    /// </remarks>
    /// <param name="ACol">Column index.</param>
    /// <param name="AColTop">Top of this column header (result of <see cref="ColumnHeaderTop"/>).</param>
    /// <param name="AColBot">Bottom of the header area.</param>
    /// <returns>Y where this column header ends.</returns>
    function  ColumnHeaderBottom(ACol, AColTop, AColBot: Integer): Integer; virtual;
    /// <summary>
    ///   Whether the coordinates are in the band area (above the column headers).
    /// </summary>
    /// <remarks>
    ///   Warning: sort, filter and resize must not trigger on a band line - that line refers to a group, not a column.
    ///   Header judgment was only <c>Y &lt; ContentTop</c>, so band lines were treated as column headers; this
    ///   separates them.
    ///
    ///   <para>A column not belonging to a band whose header rises to the top counts as a column header - on screen
    ///   that spot really is a column header.</para>
    /// </remarks>
    /// <param name="AX">Control coordinate X.</param>
    /// <param name="AY">Control coordinate Y.</param>
    function  IsBandAreaPos(AX, AY: Integer): Boolean;

    /// <summary>
    ///   Screen rectangle of a cell (for subclasses - used for drag handles, change marks and so on).
    /// </summary>
    function GetCellBoundingRect(ACol, ARow: Integer): TRect;
    /// <summary>
    ///   Evaluates the conditional formatting style to apply to a cell.
    /// </summary>
    /// <param name="ACol">Column index to evaluate</param>
    /// <param name="ADataRow">Data row index (after MapRow)</param>
    /// <param name="ABg">Returns the background color (clDefault = unchanged)</param>
    /// <param name="AFg">Returns the font color (clDefault = unchanged)</param>
    /// <param name="AStyle">Returns the font style</param>
    /// <returns>True if at least one rule matches</returns>
    function  EvalCellStyle(ACol, ADataRow: Integer;
      out ABg, AFg: TColor; out AStyle: TFontStyles): Boolean;
    /// <summary>Evaluates only the conditional formatting rules - does not look at cell assigned formats.</summary>
    /// <remarks>
    ///   Warning: <see cref="EvalCellStyle"/> calls this first and overlays the cell assignment on it. Putting both in
    ///   one function would make the early-out for no conditional rules skip cell assignments too.
    /// </remarks>
    function  EvalRuleStyle(ACol, ADataRow: Integer;
      out ABg, AFg: TColor; out AStyle: TFontStyles): Boolean;
    /// <summary>
    ///   Resolves the format assigned to a cell - overlays <c>OnGetCellStyle</c> on the stored one of internal mode.
    /// </summary>
    function  ResolveCellStyle(ACol, ADataRow: Integer): TGridCellStyle;
    /// <summary>Horizontal alignment the cell actually uses - the column value if there is no cell assignment.</summary>
    function  CellAlignment(ACol, ADataRow: Integer): TAlignment;
    /// <summary>
    ///   Is any cell format applied - if not, the drawing path pays no lookup cost at all.
    /// </summary>
    /// <remarks>Warning: having only the event attached also counts as having one. Looking only at the stored ones
    /// would miss virtual mode entirely.</remarks>
    function  HasAnyCellStyle: Boolean; inline;
    /// <summary>
    ///   Row index at screen (X, Y) coordinates - protected exposure of RowAtY.
    /// </summary>
    function GetRowAt(AY: Integer): Integer;
    /// <summary>
    ///   Column index at screen X coordinate.
    /// </summary>
    function GetColAt(AX: Integer): Integer;

    function ColLeft(AColIndex: Integer): Integer;
    function ContentTop: Integer;
    /// <summary>Number of rows actually fixed - <c>FixedRows</c> clamped to the data row count, 0 in group mode.</summary>
    function EffectiveFixedRows: Integer;
    /// <summary>Y where the fixed row strip starts (right below the header and filter row). Same as <c>ContentTop</c> if
/// there are no fixed rows.</summary>
    function FixedRowsTop: Integer;
    /// <summary>Height of the fixed row strip (pixels). 0 if there are no fixed rows.</summary>
    function FixedRowsHeight: Integer;
    /// <summary>First row of the scroll area - <c>FTopRow</c> kept from going below the fixed row count.</summary>
    function FirstScrollRow: Integer;
    /// <summary>Total number of manual plus automatic merges. Readers iterate with this.</summary>
    function MergeCount: Integer;
    /// <summary>Returns manual merges first, then automatic ones.</summary>
    function MergeItem(AIndex: Integer): TMergeRange;
    /// <summary>Whether there is any column with AutoMerge on.</summary>
    function HasAnyAutoMerge: Boolean;
    /// <summary>Whether they belong to the same auto merge group - same value (excluding empty), and in hierarchical mode
/// the left columns also in the same group.</summary>
    function AutoMergeEqual(ACol, ARow1, ARow2: Integer): Boolean;
    /// <summary>Nearest visible auto merge column to the left of <c>ACol</c>. -1 if none.</summary>
    function LeftAutoMergeColumn(ACol: Integer): Integer;
    /// <summary>Recomputes automatic merge ranges for the visible row range. Called by Paint.</summary>
    procedure RebuildAutoMerges;
    /// <summary>Computes automatic merge ranges for the visible rows within one strip (fixed row strip, scroll
/// strip).</summary>
    procedure BuildAutoMergeBand(AFirst, ALast: Integer);
    /// <summary>Finds only the automatic merge range (when spreading an edited value over the whole range).</summary>
    function FindAutoMerge(ACol, ARow: Integer; out AMerge: TMergeRange): Boolean;
    /// <summary>Asks <c>OnValidateEdit</c>. True if there is no handler.</summary>
    function DoValidateEdit(ACol, ADataRow: Integer; const AValue: string; out AErrorText: string): Boolean;
    { Do the cell's editor and the app's validation accept text for a cell that was not opened. If not, there is a
      reason }
    function AcceptsValue(ACol, ADataRow: Integer; const AValue: string; out AError: string): Boolean;
    { Does this cell accept this value whatever state the row is in - AcceptsValue without RowWriteError }
    function AcceptsText(ACol, ADataRow: Integer; const AValue: string; out AError: string): Boolean;
    { A cell that cannot be written whatever the value, because it is read-only or OnCanEdit blocks it }
    function CellWriteBlocked(ACol, ADataRow: Integer): Boolean;
    { AStopped: pasting stopped at the last cell }
    function RefusedText(const ACells: TArray<TGridRefusedCell>; AStopped: Boolean): string;
    { One line per cell. If many, the first few and the number remaining }
    function RefusedList(const ACells: TArray<TGridRefusedCell>; AStopped: Boolean): string;
    { PasteFromClipboard calls it with the clipboard text. AAsk: the user asked for it, so asking is allowed }
    function PasteText(const AText: string; AAsk: Boolean = False): Integer;
    { Whether rows are stored records. Then writing to several rows goes through WriteRows, and missing lines are
      reported too }
    function SavesRecords: Boolean; virtual;
    { The new row at the very bottom that has no record yet }
    function IsAppendRow(ADataRow: Integer): Boolean; virtual;
    { Takes over wholly a write that touches two or more rows. The data grid saves all or changes none.
      False means it did not take it: the caller writes ACells (only the changing cells may remain) one cell at a
      time. ARefused are cells already refused }
    function WriteRows(var ACells: TArray<TGridCellWrite>; var ARefused: TArray<TGridRefusedCell>; ADroppedLines: Integer;
      AAsk: Boolean; out AChanged: Integer): Boolean; virtual;
    { If ACells touches two or more rows and the rows are records, leaves it to WriteRows }
    function WroteRows(var ACells: TArray<TGridCellWrite>; var ARefused: TArray<TGridRefusedCell>; ADroppedLines: Integer;
      AAsk: Boolean; out AChanged: Integer): Boolean;
    /// <summary>Fires <c>OnEditCommitted</c>. Call only after the value has actually gone into the cell.</summary>
    procedure DoEditCommitted(ACol, ADataRow: Integer; const AOldValue, ANewValue: string);
    /// <summary>Returns focus to the rejected editor. Re-entry only once.</summary>
    procedure RefocusEditor;
    /// <summary>Draws the rejection reason below the editor.</summary>
    procedure PaintEditError;
    /// <summary>Asks <c>OnCanCheck</c>. True if there is no handler or it is not a data row.</summary>
    function  CanCheckRow(ACol, ADataRow: Integer): Boolean;
    function IndicatorOffset: Integer;
    procedure ShowFilterPopup(ACol: Integer; const AScreenPt: TPoint);
    { Scroll state access - used by subclasses (TDataGrid and so on) for NavBar horizontal scrolling }
    function GetScrollLeft: Integer;
    procedure SetScrollLeftValue(AValue: Integer);
    function GetScrollDragging: Boolean;
    procedure SetScrollDragging(AValue: Boolean);
    function GetScrollDragStartX: Integer;
    procedure SetScrollDragStartX(AValue: Integer);
    function GetScrollDragStartLeft: Integer;
    procedure SetScrollDragStartLeft(AValue: Integer);

    property ScrollLeft: Integer read GetScrollLeft write SetScrollLeftValue;
    property ScrollDragging: Boolean read GetScrollDragging write SetScrollDragging;
    property ScrollDragStartX: Integer read GetScrollDragStartX write SetScrollDragStartX;
    property ScrollDragStartLeft: Integer read GetScrollDragStartLeft write SetScrollDragStartLeft;

    function GetTotalColumnsWidth: Integer;
    function GetIndicatorOffset: Integer;
    function GetDataRight: Integer;
    /// <summary>Bottom end of where rows are drawn (below it are the footer and horizontal bar).</summary>
    function DataBottom: Integer;

    procedure CreateParams(var Params: TCreateParams); override;
    procedure DblClick; override;
    procedure DoEnter; override;
    procedure DoExit; override;
    function DoMouseWheel(Shift: TShiftState; WheelDelta: Integer; MousePos: TPoint): Boolean; override;
    procedure KeyDown(var Key: Word; Shift: TShiftState); override;
    /// <summary>
    ///   What the grid does with keys (moving cells, opening edit, deleting ...). Comes after <c>KeyDown</c> calls
    ///   <c>OnKeyDown</c> - it does not come if the handler set <c>Key</c> to 0 or moved focus. Descendant grids put
    ///   their own keys here too.
    /// </summary>
    procedure TakeGridKey(var Key: Word; Shift: TShiftState); virtual;
    /// <summary>Whether it is a column showing a real (<c>Double</c>) field. Then totals and display format are done in
/// real too.</summary>
    function IsRealColumn(ACol: Integer): Boolean; virtual;
    { What to give the editor that opens this column's cells. The data grid adds the field's range }
    function EditContext(ACol: Integer): TInplaceEditContext; virtual;
    { Why this row cannot be written now. Empty string if it can. The data grid edits only one record }
    function RowWriteError(ADataRow: Integer): string; virtual;
    /// <summary>If the column shows a number or date field, its kind. Then sort, filter, copy and export use the value,
/// not the cell text.</summary>
    /// <param name="ACol">Column.</param>
    /// <returns><c>gvkText</c> (default) means the cell text is the value. So is a column whose text the app
    /// sets.</returns>
    function ColumnValueKind(ACol: Integer): TGridValueKind; virtual;
    /// <summary>
    ///   Reads the value of the field the cell shows. Totals and conditional formatting always use it; sort, filter,
    ///   copy and export use it when <see cref="ColumnValueKind"/> is not <c>gvkText</c>.
    /// </summary>
    /// <param name="ACol">Column.</param>
    /// <param name="ADataRow">Data row.</param>
    /// <param name="AValue">The value read.</param>
    /// <returns>If False (default) the grid reads the cell text.</returns>
    function ReadCellValue(ACol, ADataRow: Integer; out AValue: TGridCellValue): Boolean; virtual;
    /// <summary>Format already applied to the cell text (<c>GetCell</c>). The data grid: the field's
/// <c>DisplayFormat</c>.</summary>
    /// <param name="ACol">Column.</param>
    function ShownFormat(ACol: Integer): string; virtual;
    /// <summary>Whether the cell's text can be changed now. If False the editor is not opened.</summary>
    function CanEdit: Boolean; virtual;
    { whether the cells of the column can be edited: TGridColumn.Editable. A data grid asks the field too }
    function ColumnEditable(ACol: Integer): Boolean; virtual;
    function NamedEditor(ACol: Integer): string;
    procedure MouseDown(Button: TMouseButton; Shift: TShiftState; X, Y: Integer); override;
    procedure MouseMove(Shift: TShiftState; X, Y: Integer); override;
    procedure MouseUp(Button: TMouseButton; Shift: TShiftState; X, Y: Integer); override;
    function  KeepsFontOffsets: Boolean; override;
    procedure Paint; override;
    procedure Resize; override;

    /// <summary>
    ///   Changes the current row (Row). Subclasses (for example data-aware grids) override it to add behavior when
    ///   moving rows (for example auto cancelling an unmodified inserted row).
    /// </summary>
    procedure SetRow(AValue: Integer); virtual;

    /// <summary>
    ///   Protected virtual dispatcher that raises <c>OnSelectionChanged</c>.
    /// </summary>
    /// <remarks>
    ///   Warning: there were 35 places that change the selection but only 8 that reported it. Sort and filter in
    ///   particular flip view coordinates, so they emptied the selection without reporting - an app enabling and
    ///   disabling a "delete selected rows" button from it keeps the button on after sorting. Pressing it does
    ///   nothing, so the user sees a broken grid.
    ///   <para>Gathering the firing in one place also makes missed spots easy to find.</para>
    /// </remarks>
    procedure DoSelectionChanged; virtual;
    function WantedImeMode: TImeMode; override;
    /// <summary>
    ///   Called after the top row changes (after vertical scrolling). By default does nothing - descendants override
    ///   it (the Delphi grid's <c>TopLeftChanged</c> hooks here).
    /// </summary>
    procedure TopRowChanged; virtual;
    /// <summary>
    ///   Called when a column comes in or goes out. Descendants holding an array parallel to the columns override it
    ///   to adjust that array too.
    /// </summary>
    /// <param name="AColumn">Target column. With <c>cnDeleting</c> it is still in the collection.</param>
    /// <param name="AAction">Whether it is an add or a delete.</param>
    procedure ColumnNotify(AColumn: TGridColumn; AAction: TCollectionNotification); virtual;
    /// <summary>About to sort rows by the sort keys. A descendant that sorted by itself sets <c>AHandled</c> to
/// True.</summary>
    /// <param name="AHandled">True skips the base sort (sort map).</param>
    /// <remarks>
    ///   Warning: the header sort button changes the sort keys and calls sort without going through
    ///   <c>SortByColumn</c>. If a descendant whose rows are not flat (a tree) overrides only <c>SortByColumn</c>,
    ///   the base flat sort runs on header click.
    /// </remarks>
    procedure CustomSort(var AHandled: Boolean); virtual;
    /// <summary>A column is about to be removed - clean up sort, filter, group and cell values tied to that column number
/// and shift down the later numbers.</summary>
    /// <param name="AIndex">Index of the column to be removed (still in the collection).</param>
    procedure ColumnRemoving(AIndex: Integer);
    /// <summary>
    ///   Called after a theme change. Subclasses override it for extra theme handling.
    /// </summary>
    procedure DoThemeChanged; virtual;

    /// <summary>
    ///   Global theme change observer - after syncing gtDark/gtLight, reapplies colors and repaints.
    /// </summary>
    procedure ThemeChanged; override;

    /// <summary>
    ///   Returns the height of the extra top area such as a toolbar.
    /// </summary>
    function GetExtraTopHeight: Integer; virtual;
    /// <summary>Find panel height (0 when off). Placed below the group box.</summary>
    function FindPanelHeight: Integer;
    { ILineSized }
    function HeightForLines(ACount: Integer): Integer;
    function UsualLines: Integer;

    /// <summary>Filter row height (0 when off). Placed below the header.</summary>
    function FilterRowHeight: Integer;
    /// <summary>Height of the bottom filter summary panel (0 when off or there is no filter).</summary>
    function FilterPanelHeight: Integer;
    /// <summary>Draws the filter row (per column condition cells + funnel mark).</summary>
    procedure PaintFilterRow;
    /// <summary>Draws the bottom filter summary panel (current conditions + clear).</summary>
    procedure PaintFilterPanel;
    procedure SetShowFooterFunction(AValue: Boolean);
    procedure SetShowFilterRow(AValue: Boolean);
    procedure SetShowFilterPanel(AValue: Boolean);
    /// <summary>Shows an input box in cell <paramref name="ACol"/> of the filter row.</summary>
    procedure BeginFilterEdit(ACol: Integer);
    /// <summary>Commits the condition being typed and hides the input box.</summary>
    procedure EndFilterEdit(AAccept: Boolean);
    procedure FilterEditKeyDown(ASender: TObject; var AKey: Word; AShift: TShiftState);
    /// <summary>Commits the condition when the input box loses focus (same result as Enter).</summary>
    procedure FilterEditExit(ASender: TObject);
    /// <summary>
    ///   Applies the condition immediately whenever the input box text changes (the input box stays open).
    /// </summary>
    procedure FilterEditChanged(ASender: TObject);
    /// <summary>Deferred filter edit start (runs after MouseDown ends).</summary>
    procedure CMGridFilterEdit(var AMsg: TMessage); message CM_SCGRID_FILTEREDIT;
    /// <summary>Makes the current conditions into one human readable line (for the bottom panel).</summary>
    function FilterSummary: string;
    /// <summary>
    ///   Attaches a column chooser submenu (a check item per column) to the context menu.
    /// </summary>
    /// <param name="AMenu">Popup menu (<c>TPopupMenu</c>) to add items to.</param>
    procedure AddColumnChooserMenu(AMenu: TObject);
    /// <summary>Judges the cell text with one condition expression.</summary>
    function MatchesFilterExpr(const AText, AValueText, AExpr: string; AColumnType: TColumnType): Boolean;
    /// <summary>
    ///   Text to highlight in this column's cells. The find term takes priority, otherwise the partial match
    ///   condition on the filter row is used. Empty string if nothing to highlight.
    /// </summary>
    /// <param name="ACol">Column index.</param>
    /// <returns>Substring to highlight.</returns>
    /// <remarks>
    ///   Comparison operator (<c>&gt;100</c>) or range (<c>10..20</c>) conditions are not highlighted - the text is
    ///   not in the cell; it is the result of comparing values, so there is nowhere to highlight.
    /// </remarks>
    function CellHighlightText(ACol: Integer): string;
    /// <summary>Whether the new item row can actually be shown (internal data + not grouped).</summary>
    function NewItemRowEnabled: Boolean;
    /// <summary>
    ///   Does this column actually appear on screen. Copy, paste and export look at this.
    /// </summary>
    /// <remarks>
    ///   Warning: different from <c>Columns[i].Visible</c>. A descendant can remove a column from the screen for other
    ///   reasons too - in the band grid, collapsing or hiding a band makes its columns disappear.
    ///   Looking only at <c>Visible</c> mixes columns not on screen into copy and export, and worse, paste writes
    ///   values into invisible columns.
    /// </remarks>
    /// <param name="ACol">Column index.</param>
    /// <returns>True if it appears on screen.</returns>
    function IsColumnDisplayed(ACol: Integer): Boolean; virtual;
    /// <summary>Index of the leftmost visible column. -1 if there is no visible column.</summary>
    function FirstVisibleColumn: Integer;
    /// <summary>Nearest visible column from ACol toward ADelta (+1/-1). -1 if none.</summary>
    function DisplayedColFrom(ACol, ADelta: Integer): Integer;
    /// <summary>Sets selection and anchor to the single current cell (FCol, FRow) - the same as keyboard movement
/// does.</summary>
    procedure SyncSelectionToCurrent;
    /// <summary>
    ///   Whether rows can be dragged to move now - true only when order has meaning.
    /// </summary>
    function CanMoveRows: Boolean;
    procedure SetShowNewItemRow(AValue: Boolean);
    /// <summary>Draws the find panel (background, close button, match count).</summary>
    procedure PaintFindPanel;
    /// <summary>Creates the find input box and places it in the panel.</summary>
    procedure UpdateFindEditBounds;
    procedure SetShowFindPanel(AValue: Boolean);
    procedure SetRowPreviewHeight(AValue: Integer);
    procedure SetFindText(const AValue: string);
    /// <summary>Performs incremental search when the input box text changes.</summary>
    procedure FindEditChanged(ASender: TObject);
    /// <summary>Handles Enter/Esc/F3 in the input box.</summary>
    procedure FindEditKeyDown(ASender: TObject; var AKey: Word; AShift: TShiftState);
    /// <summary>
    ///   Finds the next match in the <paramref name="AForward"/> direction and moves (cycles).
    /// </summary>
    function FindStep(AForward: Boolean): Boolean;
    /// <summary>Recomputes the match count and current position and updates the panel display string.</summary>
    procedure UpdateFindMatchInfo;
    /// <summary>
    ///   Returns the height of the extra bottom area such as a navigation bar.
    /// </summary>
    function GetExtraBottomHeight: Integer; virtual;
    /// <summary>
    ///   Draws the extra top area.
    /// </summary>
    procedure DoPaintExtraTop; virtual;
    /// <summary>
    ///   Draws the extra bottom area.
    /// </summary>
    procedure DoPaintExtraBottom; virtual;
    /// <summary>
    ///   Whether to paint the row selection highlight (<c>smRow</c>) over the whole row width. Default True.
    ///   Returning False leaves row background and text color unchanged by the selection, and only columns for which
    ///   <see cref="SelectionCoversColumn"/> is True are highlighted per cell.
    ///   <see cref="TTreeList"/> uses it to apply "the selection bar only to the item name column".
    /// </summary>
    function  SelectionCoversWholeRow: Boolean; virtual;
    /// <summary>
    ///   Whether to paint the row selection highlight on this column too. Default True (all columns).
    /// </summary>
    /// <param name="ACol">Column index (0-based).</param>
    function  SelectionCoversColumn(ACol: Integer): Boolean; virtual;
    /// <summary>
    ///   Mouse down handling of the extra top and bottom areas. Returning True skips default handling.
    /// </summary>
    function DoExtraMouseDown(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer): Boolean; virtual;
    /// <summary>
    ///   Mouse move handling of the extra top and bottom areas. Returning True skips default handling.
    /// </summary>
    function DoExtraMouseMove(AShift: TShiftState; AX, AY: Integer): Boolean; virtual;
    /// <summary>
    ///   Mouse up handling of the extra top and bottom areas.
    /// </summary>
    procedure DoExtraMouseUp(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer); virtual;
    /// <summary>
    ///   Shows the header context menu.
    /// </summary>
    /// <param name="ACol">
    ///   Target column index
    /// </param>
    /// <param name="AScreenPt">
    ///   Screen coordinates
    /// </param>
    function  GetImageBitmap(const APath: string): ID2D1Bitmap;
    procedure OpenBlobViewer(ACol, ADataRow: Integer);
    procedure ShowGridContextMenu(ALocation: TGridMenuLocation; ACol, ARow: Integer; const AScreenPt: TPoint);
    function  FillGridMenu(LMenu: TPopupMenu; ALocation: TGridMenuLocation; ACol, ARow: Integer): TObject;
    procedure SetCustomMenuItems(AValue: TGridMenuItems);
    procedure DoHeaderContextMenu(ACol: Integer; const AScreenPt: TPoint); virtual;
    /// <summary>
    ///   Shows the data area context menu.
    /// </summary>
    /// <param name="ARow">
    ///   Target row index
    /// </param>
    /// <param name="AScreenPt">
    ///   Screen coordinates
    /// </param>
    procedure DoDataContextMenu(ARow: Integer; const AScreenPt: TPoint); virtual;
    procedure DoFooterContextMenu(ACol: Integer; const AScreenPt: TPoint); virtual;
    /// <summary>
    ///   If the column's lookup list is not settled yet, fills it from the source. Does nothing if already settled
    ///   (cheap even when called every time on a hot path).
    /// </summary>
    /// <param name="AColumn">Target column. nil is ignored.</param>
    procedure EnsureLookupLoaded(AColumn: TGridColumn);
    /// <summary>Scans the column's <c>LookupCursor</c> and fills <c>LookupList</c>.</summary>
    /// <param name="AColumn">Target column. Must have a cursor and key field.</param>
    procedure LoadLookupFromCursor(AColumn: TGridColumn);
  public
    /// <summary>See <see cref="Vcl.Base.Controls.TControl.KeyHints"/>.</summary>
    procedure KeyHints(const AAdd: Vcl.Base.Controls.TKeyHintProc); override;
    /// <summary>Keys it says it will take. Esc only when there is a use for it (the find panel open) - otherwise it goes
    ///   to the dialog's cancel. Esc during editing is taken by the editor.</summary>
    function WantKeys: TWantKeys; override;
    { Enter and Esc that the cell editor does not take itself (date, app registered editor) also commit and cancel like
      other cells }
    function TakesChildKey(AFrom: Vcl.Base.Controls.TControl; AKey: Word; AShift: TShiftState): Boolean; override;
    function  HoldsTyped: Boolean; override;
    procedure KeepBackTyped(AOn: Boolean); override;
    procedure DropTyped; override;
    { Does the editor's text differ from when opened }
    function  EditorChanged: Boolean;
    { The record was cancelled - the cell being edited is discarded too }
    procedure RecordCancelled;
    { Commits the cell being edited. False means the value was rejected and the editor remains. }
    function FinishEdit: Boolean; override;
    function TellWayBack(const AHint: string): Boolean; override;
    /// <summary>See <see cref="Vcl.Base.Controls.TControl.InputUnread"/>.</summary>
    function InputUnread(out AReason: string): Boolean; override;
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;

    /// <summary>
    ///   Closes the editor if a cell is being edited. Does nothing if not.
    /// </summary>
    /// <param name="AAccept">True applies the typed value, False discards it.</param>
    /// <remarks>
    ///   Warning: the path called by whoever changes data underneath. When a dataset closes or the record window
    ///   moves, the row the editor pointed at is no longer the same record, so leaving it lets one confirm key change
    ///   the wrong record. Closing with <c>AAccept = False</c> is right then - losing what was typed is better than
    ///   overwriting another row.
    /// </remarks>
    procedure CloseEdit(AAccept: Boolean);

    /// <summary>
    ///   Whether the cell editor is open (same name as in the Delphi grid). Setting True opens the editor of the
    ///   current cell, setting False applies the typed value and closes (<see cref="CloseEdit"/>(True)).
    /// </summary>
    property EditorMode: Boolean read FEditing write SetEditorMode;

    /// <summary>
    ///   Auto adjusts column width to the data.
    /// </summary>
    procedure AutoFitColumn(AColIndex: Integer);
    /// <summary>
    ///   Infers a column's data type (ctNumber/ctDate/ctBoolean) by sampling cell values. Skips if not already
    ///   ctText. Automatically corrects columns that were left aligned because DeclType was empty to the right
    ///   alignment according to actual values.
    /// </summary>
    procedure InferColumnType(AColIndex: Integer);
    /// <summary>
    ///   Performs InferColumnType and AutoFitColumn together in one scan of the same sample rows. The result is the
    ///   same as calling the two methods separately, but the number of row scans is halved.
    /// </summary>
    procedure InferTypeAndAutoFit(AColIndex: Integer);
    /// <summary>Adds an empty row at the very bottom (internal mode only).</summary>
    /// <returns>Data index of the added row.</returns>
    /// <remarks>
    ///   Warning: rows added inside <c>BeginUpdate</c>~<c>EndUpdate</c> are not stacked in undo - that shape is data
    ///   filling code, and stacking would make Ctrl+Z right after filling delete the rows just filled. Rows added
    ///   outside a batch are stacked. To be undoable inside a batch too, wrap in <see cref="BeginUndoBatch"/>.
    /// </remarks>
    function AddRow: Integer;
    /// <summary>
    ///   Adds an empty row at the very bottom, and if change tracking, records it as an "inserted row".
    /// </summary>
    /// <returns>Data index of the added row. -1 in virtual mode.</returns>
    /// <remarks>
    ///   Warning: when adding rows by user action use this, not <see cref="AddRow"/>. <c>AddRow</c> is for loading
    ///   data and leaves nothing in the tracker - a row added with it in an edit tracked grid shows on screen but its
    ///   INSERT is missing on save.
    ///   When change tracking (<see cref="EditTracking"/>) is off it is the same as <c>AddRow</c>.
    /// </remarks>
    function AddEditableRow: Integer;
    /// <summary>
    ///   Sets all cells of one row by array (internal mode only). Produces the same final state as repeating SetCell
    ///   per cell but removes the virtual setter calls.
    /// </summary>
    procedure SetRowCells(ARow: Integer; const AValues: TArray<string>);
    /// <summary>
    ///   Sets the binary of a BLOB cell (ARow=data row index). The cell display string is updated to the
    ///   '(BLOB n bytes)' marker. An empty array removes the BLOB.
    /// </summary>
    procedure SetCellBlob(ACol, ARow: Integer; const AData: TBytes);
    /// <summary>Returns the BLOB binary of the specified cell (empty array if none).</summary>
    function  GetCellBlob(ACol, ARow: Integer): TBytes;
    /// <summary>Whether BLOB binary is stored in the specified cell.</summary>
    function  HasCellBlob(ACol, ARow: Integer): Boolean;
    /// <summary>Expands or collapses the detail of a master row.</summary>
    /// <remarks>
    ///   Warning: pass a data row. Passing a view row expands the wrong row when the sort changes - for a row chosen
    ///   on screen, go through <c>MapRow</c>.
    /// </remarks>
    /// <param name="AMasterDataRow">Master data row.</param>
    procedure ToggleDetail(AMasterDataRow: Integer);
    /// <summary>
    ///   Defers repaint and layout recalculation while bulk filling.
    /// </summary>
    /// <remarks>
    ///   Warning: always pair with <see cref="EndUpdate"/> - nested calls are counted and update only once at the last
    ///   <c>EndUpdate</c>.
    /// </remarks>
    procedure BeginUpdate;
    /// <summary>
    ///   Repaints only a particular row.
    /// </summary>
    procedure InvalidateRow(ARow: Integer);
    /// <summary>
    ///   Repaints only a particular cell.
    /// </summary>
    procedure InvalidateCell(ACol, ARow: Integer);
    /// <summary>Clears all rows and cell contents. Column definitions remain.</summary>
    procedure Clear;
    /// <summary>Unmerges all merged cells back to the original lattice.</summary>
    procedure ClearMerges;
    /// <summary>Copies the selection (or the current cell if none) to the clipboard as tab separated text.</summary>
    procedure CopyToClipboard;
    /// <summary>
    ///   Pastes tabular clipboard text starting at the current cell (Ctrl+V).
    /// </summary>
    /// <returns>Number of cells whose value actually changed. 0 means nothing to paste or everything was
    /// blocked.</returns>
    /// <remarks>
    ///   Tabs separate columns and line breaks rows - ranges copied from Excel or Google Sheets come in as is.
    ///   Values wrapped in double quotes (containing tabs or line breaks, with inner <c>""</c> meaning <c>"</c>) are
    ///   unwrapped, so multi line cells copied by Excel come in as one cell.
    ///   <para>Blocked places are skipped (read-only grid or column, <c>OnCanEdit</c> refusal, display-only editors).
    ///   If there is not enough room it asks <see cref="OnPasteOverflow"/>, and with no answer fills only what there
    ///   is - data swelling on an accidental paste is harder to undo. Added rows are made with
    ///   <see cref="AddEditableRow"/>, so they stay in change tracking.</para>
    ///   <para>Values the cell editor or <c>OnValidateEdit</c> refuses (numbers out of range, non-numeric text) are
    ///   not put in; the rest are pasted and then the cells that did not go in and why are reported in one
    ///   exception.</para>
    ///   <para>Values go through <see cref="EditCellValue"/>, so they are recorded in change tracking
    ///   (<see cref="ChangeTracker"/>), and everything including added rows is undone in one undo step.</para>
    ///   Warning: a value that starts with a quote but is not closed is read as one cell to the end (the same rule as
    ///   Excel).
    ///   <para>In the data grid, when it touches two or more rows it does not show a window but asks
    ///   <c>OnConfirmSaveRows</c>. Without a handler nothing changes and <see cref="EGridRowsNotSaved"/> is raised.
    ///   Call a paste the user asked for through <see cref="EditPaste"/>.</para>
    /// </remarks>
    /// <exception cref="EGridPasteRefused">When there are cells that could not go in. Other cells have already gone
    /// in.</exception>
    /// <exception cref="EGridRowsNotSaved">When the data grid did not save several rows. No row changed.</exception>
    function  PasteFromClipboard: Integer;
    /// <summary>Text of a cell value when sent out by copy or export - NULL is empty, lookup is the name.</summary>
    function  CellTransferText(ACol, ADataRow: Integer): string;
    /// <summary>Text when copying - number and date fields give the unformatted value, others
/// <c>CellTransferText</c>.</summary>
    function  CellCopyText(ACol, ADataRow: Integer): string;
    /// <summary>Visible columns in screen order - line, fixed zone (left, middle, right), from the left.</summary>
    function  ColumnsInScreenOrder: TArray<Integer>;
    /// <summary>Turns pasted text into the value to put in a cell - a lookup column turns the name back into the
/// code.</summary>
    function  PastedToStored(ACol: Integer; const AText: string): string;
    /// <summary>
    ///   Writes a value into one cell through the same path as a user edit - editability check, change tracking, undo
    ///   record and <c>OnEditCommitted</c> all at once.
    /// </summary>
    /// <param name="ACol">Column index.</param>
    /// <param name="ADataRow">Warning: data row index.</param>
    /// <param name="AValue">Value to write.</param>
    /// <returns>True if the value actually changed. False if blocked or the same value.</returns>
    /// <remarks>
    ///   Blocking conditions: <c>goReadOnly</c>, column <c>ReadOnly</c>, display-only editor (progress, button,
    ///   image), <c>OnCanEdit</c> refusal, a value the cell editor does not accept (a number beyond the column's
    ///   <c>MinValue</c>/<c>MaxValue</c>), <c>OnValidateEdit</c> refusal. When writing several cells, wrapping in
    ///   <see cref="BeginUndoBatch"/> returns them all in one undo step (otherwise one step per cell).
    ///   Warning: <c>Cells[..] :=</c> does none of this - it is for loading data.
    /// </remarks>
    function  EditCellValue(ACol, ADataRow: Integer; const AValue: string): Boolean; overload;
    /// <summary>Does the same, and if the value was refused gives the reason too.</summary>
    /// <param name="AError">Reason the editor's rule or <c>OnValidateEdit</c> refused. Empty if the cell cannot be
    /// edited or the value is the same.</param>
    function  EditCellValue(ACol, ADataRow: Integer; const AValue: string; out AError: string): Boolean; overload;
    /// <summary>Leaves the grid with Tab or Shift+Tab - where cell movement ended, or when Ctrl is held.</summary>
    /// <returns>True if it left. Reaching the end without Ctrl leaves only when the form's <c>KeyEntry</c> is
    /// on.</returns>
    function  LeaveByTab(AShift: TShiftState): Boolean;
    /// <summary>
    ///   Cell that the key finishing a cell (Tab, Enter after editing) goes to. Asks the app's
    ///   <see cref="OnNextCell"/>.
    /// </summary>
    /// <returns>False means there is no cell to go to - if it was the place to leave, it has already moved to the
    /// next input cell.</returns>
    function  NextCellByKey(AKey: Word; AShift: TShiftState; out ACol, ARow: Integer): Boolean;
    procedure StepByKey(AKey: Word; AShift: TShiftState);
    /// <summary>F4 and Alt+Down: starts editing the cell and opens that editor's list, calendar or palette.</summary>
    function  OpenCellByKey: Boolean;
    /// <summary>Whether the current cell's editor has something to drop down and the cell can be edited.</summary>
    function  OpensByKey: Boolean;
    // IEditTarget - used when a toolbar or menu asks the focused control for standard editing.
    /// <summary>True when copying is possible and editing is allowed. Cut goes as far as deleting rows, so it is false
    /// in a grid where editing is blocked.</summary>
    function  CanCut: Boolean;
    /// <summary>True if there is at least one column and row.</summary>
    function  CanCopy: Boolean;
    /// <summary>True when editing is allowed and the clipboard has Unicode text.</summary>
    function  CanPaste: Boolean;
    /// <summary>True when editing is allowed and there is a selected row.</summary>
    function  CanDelete: Boolean;
    /// <summary>True if there is at least one row.</summary>
    function  CanSelectAll: Boolean;
    /// <summary>Copies with <see cref="CopyToClipboard"/> and then deletes the selected rows with
/// <see cref="EditDelete"/>.</summary>
    /// <remarks>Warning: deletes the selected rows entirely, not the cell contents. With no selected row it only
    /// copies.</remarks>
    procedure EditCut;
    /// <summary>Calls <see cref="CopyToClipboard"/>.</summary>
    procedure EditCopy;
    /// <summary>Paste the user asked for (Ctrl+V, menu, toolbar). Same as <see cref="PasteFromClipboard"/>, but in the
    ///   data grid, when it touches several rows it asks with a confirm window before saving.</summary>
    procedure EditPaste;
    /// <summary>Deletes all selected rows. Calls <c>DeleteRow</c> per row, so one undo step each remains.</summary>
    procedure EditDelete;
    /// <summary>Calls <c>SelectAll</c>.</summary>
    procedure EditSelectAll;

    /// <summary>Deletes a row.</summary>
    /// <param name="AIndex">Warning: a data row index (not a view row). To delete the cursor position use
    ///   <see cref="DeleteCurrentRow"/>.</param>
    procedure DeleteRow(AIndex: Integer);
    /// <summary>
    ///   Deletes the row under the current cursor. Even with sort or filter applied, the row visible on screen is
    ///   deleted.
    /// </summary>
    /// <remarks>
    ///   Warning: <see cref="DeleteRow"/> takes a data row and <see cref="Row"/> is a view row, so connecting them
    ///   directly deletes the wrong record under sort or filter. This does that conversion.
    /// </remarks>
    /// <returns>True if deleted. False if there is no valid row.</returns>
    function  DeleteCurrentRow: Boolean;
    /// <summary>
    ///   Deletes several data rows at once. One undo returns them all to their places.
    /// </summary>
    /// <param name="ADataRows">Warning: data row indexes. Order, duplicates and out of range values are filtered
    /// automatically.</param>
    /// <remarks>
    ///   Warning: calling <see cref="DeleteRow"/> repeatedly creates one undo step per row, so after deleting ten
    ///   lines Ctrl+Z must be pressed ten times. Also deleting from the small index first pulls the later indexes and
    ///   deletes wrong rows - this method deletes from the largest. Does nothing in virtual mode.
    /// </remarks>
    procedure DeleteRows(const ADataRows: TArray<Integer>);
    /// <summary>
    ///   Returns the data indexes of the selected rows in ascending order.
    /// </summary>
    /// <returns>
    ///   If there is a row selection, those rows; if a cell range selection, the rows the range spans; if neither, the
    ///   current row. Rows without data such as group headers are left out. No duplicates.
    /// </returns>
    /// <remarks>
    ///   Warning: <see cref="SelectedRow"/> is a view row. When handling data such as delete or export use this result
    ///   - passing a view row as is under sort or filter touches another record.
    /// </remarks>
    function  SelectedDataRows: TArray<Integer>;
    /// <summary>
    ///   Puts the value of the line just above into the current cell - validated like typed by a person and left in
    ///   undo. Text being typed changes to that value. To bind it to a key, put it in
    ///   <c>Application.FieldKeys</c>.
    /// </summary>
    /// <returns>True if it went in. False on the first line, a cell that cannot be edited or refusal by
    /// validation.</returns>
    function  CopyFromAbove: Boolean;
    /// <summary>Performs the updates deferred by <see cref="BeginUpdate"/>.</summary>
    procedure EndUpdate;
    /// <summary>Inserts an empty row at the specified place (internal mode only).</summary>
    /// <param name="AIndex">Data row index to insert at. Equal to the row count appends at the end.</param>
    procedure InsertRow(AIndex: Integer);
    /// <summary>Reads a CSV file and replaces the current content.</summary>
    /// <param name="AFileName">Path of the file to read.</param>
    procedure LoadFromFile(const AFileName: string);
    /// <summary>Reads CSV from a stream and replaces the current content.</summary>
    /// <param name="AStream">Stream to read (from the current position to the end).</param>
    procedure LoadFromStream(AStream: TStream);
    /// <summary>
    ///   Merges cells.
    /// </summary>
    /// <remarks>
    ///   Warning: the meaning of <c>ARowSpan</c> differs by layout. In a flat grid it is the number of data rows, and
    ///   in a grid stacking columns in several lines it is the number of lines within one data row - merging does not
    ///   cross rows and happens only in the lattice within a row.
    /// </remarks>
    /// <param name="ACol">Anchor column.</param>
    /// <param name="ARow">Anchor row.</param>
    /// <param name="AColSpan">Number of columns to merge horizontally (1 or more).</param>
    /// <param name="ARowSpan">Number of rows (flat) or lines (multi line) to merge vertically. 1 or more.</param>
    procedure MergeCells(ACol, ARow, AColSpan, ARowSpan: Integer);

    /// <summary>Converts a screen (view) row number into a data row number.</summary>
    /// <param name="AVisualRow">Row number in the order visible on screen.</param>
    /// <returns>Data row number. <c>-1</c> for rows without data such as group headers and subtotals.</returns>
    /// <remarks>
    ///   Warning: with sort, filter or group the screen row and data row differ. To call data APIs such as
    ///   <c>Cells</c> or <see cref="SetCellStyle"/> with a row chosen on screen, always go through this.
    ///   <para>Warning: it is public so the app can call it.</para>
    /// </remarks>
    function  MapRow(AVisualRow: Integer): Integer;
    /// <summary>Number of data rows - rows held by the grid (internal mode) or owner (virtual mode), regardless of
/// filter, group and new item row.</summary>
    /// <returns>The number of stored rows in internal mode, the reported number in virtual mode.</returns>
    /// <remarks>
    ///   Warning: <see cref="RowCount"/> is the screen row count - 0 if the filter hides everything, and 1 even on an
    ///   empty table if the new item row is on. Ask "is there data to lose" with this.
    /// </remarks>
    function  DataRowCount: Integer;

    /// <summary>Turns a column number into Excel style column letters - <c>0</c>→<c>A</c>, <c>25</c>→<c>Z</c>,
/// <c>26</c>→<c>AA</c>.</summary>
    /// <remarks>
    ///   Warning: Excel column names are not base 26. There is no letter for 0 (A is 1), so 1 more must be subtracted
    ///   at each carry - that is why after <c>Z</c> comes <c>AA</c>.
    /// </remarks>
    class function ColumnLetter(AIndex: Integer): string; static;
    /// <summary>Writes a cell as an Excel style address - column 2, data row 4 gives <c>C5</c>.</summary>
    /// <param name="ACol">Column number (0-based).</param>
    /// <param name="ADataRow">Data row number (0-based). For a screen row go through <see cref="MapRow"/>
    /// first.</param>
    /// <remarks>Warning: row numbers are written from 1 (Excel custom). Columns are letters, so 0-basedness does not
    /// show.</remarks>
    class function CellReference(ACol, ADataRow: Integer): string; static;

    /// <summary>Assigns a format directly to one cell (Excel style "Format Cells").</summary>
    /// <param name="ACol">Column index.</param>
    /// <param name="ADataRow">Data row index (not a screen row - convert with <c>MapRow</c> if needed).</param>
    /// <param name="AStyle">Format to assign. Only items in <c>Flags</c> apply.</param>
    /// <remarks>
    ///   Warning: internal mode (<c>gdmInternal</c>) only. In virtual mode the app holds the rows, so it answers with
    ///   <see cref="OnGetCellStyle"/> - the same branch as values (<c>OnGetCellText</c>). Calling it in virtual mode
    ///   does nothing.
    ///   <para>The format hangs on the row object, so it follows sort, filter and row insert and delete as is.</para>
    /// </remarks>
    procedure SetCellStyle(ACol, ADataRow: Integer; const AStyle: TGridCellStyle);
    /// <summary>Reads the format assigned to a cell. Returns an empty format (<c>IsEmpty</c>) if none.</summary>
    function  GetCellStyle(ACol, ADataRow: Integer): TGridCellStyle;
    /// <summary>Clears the format assignment of one cell.</summary>
    procedure ClearCellStyle(ACol, ADataRow: Integer);
    /// <summary>Clears cell format assignments of the whole grid. Conditional formatting rules are not touched.</summary>
    procedure ClearCellStyles;
    /// <summary>
    ///   Assigns a format to the whole currently selected range - corresponds to selecting a range in Excel and
    ///   formatting it.
    /// </summary>
    /// <param name="AStyle">Format to assign. Only items in <c>Flags</c> apply.</param>
    /// <returns>Number of cells formatted.</returns>
    /// <remarks>Discontinuous selections (several rectangles) are handled as is.</remarks>
    function  SetSelectionStyle(const AStyle: TGridCellStyle): Integer;
    /// <summary>Clears the cell format assignments of the currently selected range.</summary>
    /// <returns>Number of cells cleared.</returns>
    /// <remarks>
    ///   Warning: passing an empty format to <see cref="SetSelectionStyle"/> does not clear - that one covers only the
    ///   assigned items, so an empty format does nothing.
    /// </remarks>
    function  ClearSelectionStyle: Integer;

    /// <summary>Saves the current content to a CSV file.</summary>
    /// <param name="AFileName">Path to save to.</param>
    procedure SaveToFile(const AFileName: string);
    /// <summary>Writes the current content to a stream as CSV.</summary>
    /// <param name="AStream">Stream to write to.</param>
    procedure SaveToStream(AStream: TStream);
    /// <summary>
    ///   Exports only visible columns to a file in RFC4180 CSV format. Saved with a UTF-8 BOM (compatible with Korean
    ///   in Excel).
    /// </summary>
    /// <param name="AFileName">Path of the file to save</param>
    /// <param name="ADelimiter">Field delimiter (default: comma). Fields containing the delimiter, quotes or line
    /// breaks are quoted automatically.</param>
    procedure ExportToCSV(const AFileName: string; ADelimiter: Char = ',');

    /// <summary>Whether to output group headers, subtotals and totals when exporting.</summary>
    /// <remarks>
    ///   Warning: the default is <c>[]</c> - only data rows. To export in the same shape as the screen turn on
    ///   <c>[geoGroupHeaders, geoGroupFooters]</c>.
    ///   <para>Without grouping the first two have no effect. <c>geoTotals</c> gets values only when there is a column
    ///   with <see cref="TGridColumn.FooterFunction"/> set.</para>
    /// </remarks>
    property ExportOptions: TGridExportOptions read FExportOptions write FExportOptions default [];
    /// <summary>
    ///   Exports only visible columns to a file as an HTML table. Saved as UTF-8.
    /// </summary>
    /// <param name="AFileName">Path of the file to save</param>
    /// <param name="AApplyStyles">If True, conditional formatting colors and styles are applied as inline style
    /// attributes.</param>
    procedure ExportToHtml(const AFileName: string; AApplyStyles: Boolean = True);
    /// <summary>
    ///   Exports only visible columns to a file in XLSX format. Cells convertible to numbers are written as number
    ///   cells, others as string cells.
    /// </summary>
    /// <param name="AFileName">Path of the file to save</param>
    /// <param name="ASheetName">Sheet name (default: Sheet1)</param>
    /// <exception cref="EExportError">Raised when creating or saving the workbook fails</exception>
    procedure ExportToXlsx(const AFileName: string; const ASheetName: string = 'Sheet1');
    /// <summary>Whether it can be exported in this format (IExportTarget).</summary>
    function  CanExport(AFormat: TExportFormat): Boolean;
    /// <summary>Exports to a file (IExportTarget).</summary>
    procedure ExportFile(AFormat: TExportFormat; const AFileName: string);
    /// <summary>Reads one xlsx sheet and fills the grid entirely (existing content is erased).</summary>
    /// <param name="AFileName">Path of the xlsx to read.</param>
    /// <param name="ASheetIndex">Sheet number (0 = first sheet).</param>
    /// <param name="AFirstRowIsHeader">
    ///   True (default) uses the first row as column titles and fills data from the second row. False titles the
    ///   columns <c>A</c>, <c>B</c>, <c>C</c> ... and treats the first row as data.
    /// </param>
    /// <returns>Number of data rows filled.</returns>
    /// <exception cref="EXlsxImportError">When the file or sheet cannot be opened or the sheet exceeds the
    /// limit.</exception>
    /// <remarks>
    ///   Warning: internal mode (<c>gdmInternal</c>) only. In virtual mode the app holds the data, so there is nowhere
    ///   for the grid to fill - then the app calls <c>TXlsxImport.ReadSheet</c> itself.
    ///   <para>Excel merged cells are carried over with <see cref="MergeCells"/>. Sort, filter and group are cleared
    ///   before importing - filling while screen order and data order differ puts merges in wrong places.</para>
    /// </remarks>
    function  ImportFromXlsx(const AFileName: string; ASheetIndex: Integer = 0;
      AFirstRowIsHeader: Boolean = True): Integer;
    /// <summary>
    ///   Makes the visible columns and data rows into an FBExport source (IExportSource). TDataExport can export it in
    ///   any format (csv/tsv/json/xlsx/...). Group header rows are excluded; number and date fields give unformatted
    ///   values, others display text (NULL is told by IsNull).
    ///   The source is a streaming cursor that iterates the grid directly, so rows are not loaded into memory - do not
    ///   free the grid or change data before you finish using the source (finish exporting).
    /// </summary>
    function BuildExportSource: IExportSource;
    /// <summary>
    ///   Prints the grid on the default printer. Repeats column headers on every page and shows the page number at the
    ///   bottom.
    /// </summary>
    /// <param name="ATitle">Title at the top of the page. Omitted if an empty string.</param>
    /// <remarks>
    ///   Goes through the common print infrastructure (<c>Vcl.Printers</c>) - if the vector (XPS) backend is usable it
    ///   goes that way, otherwise D2D raster. The same render path as the screen.
    /// </remarks>
    procedure Print(const ATitle: string = '');

    /// <summary>
    ///   Shows the print preview window - see page by page how it will go to paper and print right away.
    /// </summary>
    /// <param name="ATitle">Title at the top of the page. Omitted if an empty string.</param>
    /// <remarks>
    ///   Uses the common preview window (<c>Vcl.PrintPreview</c>) - preview and printing go through the same
    ///   <see cref="PrintPage"/>, so screen and paper do not diverge.
    /// </remarks>
    procedure PrintPreview(const ATitle: string = '');

    { IPrintable - contract of the common print infrastructure (Vcl.Printers). Draws on paper with D2D. }

    /// <summary>
    ///   Computes the print layout for the given paper and returns the total page count (<c>IPrintable</c>).
    /// </summary>
    /// <param name="APage">Paper information (96 DPI logical units).</param>
    /// <returns>Total page count. 0 if there is no visible column or row.</returns>
    function  PreparePrint(const APage: TPrintPageInfo): Integer;

    /// <summary>
    ///   Draws one page on the canvas with the computed layout (<c>IPrintable</c>).
    /// </summary>
    /// <param name="ACanvas">Canvas to draw on. Coordinates are 96 DPI logical units.</param>
    /// <param name="APage">Information of the page to draw.</param>
    /// <remarks>Always called after <see cref="PreparePrint"/> - the layout is not recomputed.</remarks>
    procedure PrintPage(ACanvas: TCanvasBase; const APage: TPrintPageInfo);

    /// <summary>Selects all rows. Does nothing without <c>goMultiSelect</c>.</summary>
    procedure SelectAll;
    /// <summary>Unmerges the merge containing the specified cell back to the original lattice.</summary>
    procedure UnmergeCells(ACol, ARow: Integer);

    /// <summary>
    ///   Clears the filter of a particular column. Removes both that column's checklist filter and the builder tree
    ///   conditions (erases every ground for <c>IsColumnFiltered</c> returning True).
    ///   Condition expressions typed in the filter row remain on screen and are not touched.
    ///   Only if something was removed is the filter reapplied and <c>OnFilterChanged</c> raised.
    /// </summary>
    /// <param name="ACol">Column index to clear.</param>
    procedure ClearFilter(ACol: Integer);
    /// <summary>Whether any column filter or filter expression is applied. The value is cached, so calls are
/// cheap.</summary>
    function  HasActiveFilters: Boolean;
    /// <summary>
    ///   Clears all three filters - column checklists, filter row conditions, builder tree.
    ///   If the filter row editor is open, the edit is cancelled and closed (so the remaining text on screen does not
    ///   disagree with the actual state). Reapplies the filter and raises <c>OnFilterChanged</c>.
    /// </summary>
    /// <remarks>
    ///   To keep only the builder tree, use the individual clearing means instead of this method -
    ///   to clear only the builder tree it is <c>ClearFilterTree</c>.
    /// </remarks>
    procedure ClearAllFilters;
    /// <summary>Removes all sorting so data order shows as is.</summary>
    /// <remarks>
    ///   Warning: <c>SortByColumn(-1, soNone)</c> does not remove it - that method adds one key, so a sort key without
    ///   a column remains. Filter and group have <c>ClearAllFilters</c> and <c>ClearGrouping</c> respectively, only
    ///   sort had none.
    /// </remarks>
    procedure ClearSorting;
    /// <summary>
    ///   Returns the list of distinct values of a particular column (sorted).
    /// </summary>
    function GetDistinctValues(ACol: Integer): TArray<string>; overload;
    /// <summary>
    ///   Returns the list of distinct values of a particular column (sorted). Also tells whether it was truncated by
    ///   <see cref="FilterValueLimit"/>.
    /// </summary>
    /// <param name="ACol">Column index.</param>
    /// <param name="ATruncated">True if the limit was hit and only some were collected.</param>
    /// <returns>List of distinct values (ascending).</returns>
    function GetDistinctValues(ACol: Integer; out ATruncated: Boolean): TArray<string>; overload;
    /// <summary>
    ///   Returns whether a particular column has an active filter. True not only for a column checklist but also when
    ///   the builder tree holds a condition looking at that column (the header filter mark uses this value).
    ///   Filter row condition expressions are visible on screen as is, so they are not included here.
    /// </summary>
    /// <param name="ACol">Column index to check.</param>
    /// <returns>True if a filter is applied.</returns>
    function IsColumnFiltered(ACol: Integer): Boolean;
    /// <summary>
    ///   Sets a filter with a list of values to exclude on a particular column.
    /// </summary>
    procedure SetColumnFilter(ACol: Integer; const AExcluded: TArray<string>);

    /// <summary>
    ///   Root of the filter builder condition tree (always a group). Without children no filter is applied.
    /// </summary>
    /// <remarks>
    ///   Warning: this tree is combined with the checklist and filter row by AND - a row failing any of the three is
    ///   filtered out. After changing the tree directly, call <see cref="ApplyFilters"/> to reapply.
    ///   Warning: do not hold child node references obtained here for long - <see cref="ShowFilterBuilder"/>,
    ///   <see cref="LoadFilterTree"/> and <see cref="ClearFilterTree"/> free all existing children. The root itself
    ///   stays the same instance while the grid lives.
    /// </remarks>
    property FilterTree: TFilterNode read FFilterTree;
    /// <summary>Empties the filter builder tree. Checklists and the filter row are not touched.</summary>
    procedure ClearFilterTree;
    /// <summary>Saves the filter builder tree as JSON.</summary>
    function  SaveFilterTree: string;
    /// <summary>
    ///   Reads the filter builder tree back from JSON. If the format is wrong, the existing tree is left and only a
    ///   log is written.
    /// </summary>
    /// <param name="AJson">JSON to read.</param>
    procedure LoadFilterTree(const AJson: string);
    /// <summary>
    ///   Opens the filter builder dialog. Pressing OK applies the tree and reapplies the filter.
    /// </summary>
    /// <returns>True if the user pressed OK.</returns>
    function  ShowFilterBuilder: Boolean;

    /// <summary>
    ///   Inserts an editable row (recorded as rsInserted in the ChangeTracker).
    /// </summary>
    procedure InsertEditableRow(AIndex: Integer);
    /// <summary>
    ///   Marks a row as deleted (shows rsDeleted without actually deleting).
    /// </summary>
    procedure DeleteEditableRow(AIndex: Integer);
    /// <summary>
    ///   Restores a row marked as deleted.
    /// </summary>
    procedure UndeleteRow(AIndex: Integer);
    /// <summary>
    ///   Reverts all changes (restores cell OldValue, removes inserted rows).
    /// </summary>
    procedure DiscardAllChanges;

    /// <summary>
    ///   Maps a screen row (visual) to a data row. They differ when sort or filter is applied.
    ///   Conversion is required when calling ChangeTracker.GetRowState/IsCellModified.
    /// </summary>
    function VisualToDataRow(AVisualRow: Integer): Integer;

    /// <summary>
    ///   Scrolls vertically and horizontally so the specified cell is visible. The current cell (Col/Row) and
    ///   selection are not changed (only scrolls) - to move the selection too, set Col/Row.
    ///   Out of range coordinates are ignored.
    /// </summary>
    /// <param name="ACol">Target column index.</param>
    /// <param name="AVisualRow">Target screen row (visual) index.</param>
    procedure MakeCellVisible(ACol, AVisualRow: Integer);

    /// <summary>
    ///   Per row height (DefaultRowHeight is used if 0). Writing takes a 96 DPI logical value.
    /// </summary>
    /// <remarks>
    ///   Warning: reading gives screen px - the actual height including scale, line count and preview band, which
    ///   differs from the written value. Do not write back as in <c>ActualRowHeight[R] := ActualRowHeight[R]</c>.
    /// </remarks>
    property ActualRowHeight[ARow: Integer]: Integer read GetActualRowHeight write SetActualRowHeight;
    /// <summary>
    ///   Cell text (internal mode). <c>ARow</c> is a data row, not a screen row.
    /// </summary>
    /// <remarks>
    ///   Warning: if <see cref="DataMode"/> is <c>gdmVirtual</c>, putting it here does not show on screen - that mode
    ///   asks <see cref="OnGetCellText"/>.
    /// </remarks>
    property Cells[ACol, ARow: Integer]: string read GetCell write SetCell;
    /// <summary>Footer aggregate value of a column (sum, average and so on). Empty string for a column without an
/// aggregate.</summary>
    /// <param name="ACol">Column index.</param>
    /// <remarks>
    ///   Numbers are read with <c>TryReadNumber</c> ("1,234" is 1234 too). All rows passing the filter are included,
    ///   and collapsing groups does not change it. Cells that cannot be read as numbers are left out - how many is
    ///   <see cref="FooterUnreadCount"/>.
    /// </remarks>
    function  FooterValue(ACol: Integer): string;
    /// <summary>Number of cells that have text but could not be read as numbers and were left out of the footer
/// aggregates (sum, average, maximum, minimum). Empty cells are not counted.</summary>
    /// <param name="ACol">Column index.</param>
    function  FooterUnreadCount(ACol: Integer): Integer;
    /// <summary>Tells that data outside the grid (virtual mode) changed - makes it discard cached aggregates.</summary>
    /// <remarks>Does not repaint. To change the screen too, call <c>Invalidate</c> as well.</remarks>
    procedure NotifyDataChanged;
    /// <summary>
    ///   Whether to cache footer aggregates and conditional formatting statistics (data bars, color scales,
    ///   top/bottom) in virtual mode too. Default False.
    /// </summary>
    /// <remarks>
    ///   Warning: in virtual mode the values are outside the grid, so the grid does not know when they change. So by
    ///   default it re-aggregates all rows on every draw (with many rows it goes over all of them on each scroll and
    ///   hover). Turn this on only if you call <see cref="NotifyDataChanged"/> whenever values change - turning it on
    ///   without reporting leaves old aggregates.
    /// </remarks>
    property FooterCacheInVirtualMode: Boolean read FFooterCacheInVirtualMode write FFooterCacheInVirtualMode;
    /// <summary>
    ///   Cell change tracker. Created only when <see cref="EditTracking"/> is True (otherwise nil).
    /// </summary>
    property ChangeTracker: TChangeTracker read FChangeTracker;
    /// <summary>Column index of the current cell.</summary>
    property Col: Integer read FCol write SetCol;
    /// <summary>
    ///   Grid color set. When assigned, only the members you changed are fixed as app specified values, and the rest
    ///   keep following the theme and style sheet.
    /// </summary>
    /// <remarks>
    ///   Warning: members differing from the theme computed values at assignment time are remembered as "changed by
    ///   the app on purpose" and kept even when the theme changes (otherwise the assigned values would silently vanish
    ///   at the next theme change). So
    ///   <c>LC := Grid.Colors; LC.Background := clWhite; Grid.Colors := LC;</c> fixes only Background and the other 21
    ///   keep following the theme.
    ///   For colors to apply to several controls at once use a style sheet (<c>TGrid::header { bg: ... }</c>), not
    ///   this property.
    ///   Warning: the getter returns a copy of the value, so <c>Grid.Colors.Background := clWhite;</c> does not compile
    ///   (E2064). An intended restriction - exposing the field directly would let that assignment bypass the setter,
    ///   not be recorded as an override and silently vanish at the next theme change. Take the record, change it and
    ///   give it back whole.
    /// </remarks>
    property Colors: TGridColors read GetColors write SetColors;
    /// <summary>
    ///   Edit tracking mode. If True, a ChangeTracker is created and cell changes are tracked.
    /// </summary>
    property EditTracking: Boolean read FEditTracking write SetEditTracking;
    /// <summary>
    ///   Row of the current cell. Based on screen rows (after sort and filter).
    /// </summary>
    /// <remarks>
    ///   Warning: <c>Cells[]</c> and <c>DeleteRow</c> take data rows - passing this value as is touches the wrong
    ///   record under sort or filter. Go through <c>MapRow</c>.
    /// </remarks>
    property Row: Integer read FRow write SetRow;
    /// <summary>Number of data rows. Assigning grows or truncates (internal mode).</summary>
    property RowCount: Integer read GetRowCount write SetRowCount;
    /// <summary>
    ///   Number of selected cells (cell selection mode)
    /// </summary>
    property SelectedCellCount: Integer read GetSelectedCellCount;
    /// <summary>
    ///   Coordinates of a selected cell (cell selection mode).
    ///   Warning: O(N) lookup - for repeated iteration GetSelectedCellsSnapshot is recommended.
    /// </summary>
    property SelectedCells[AIndex: Integer]: TCellCoord read GetSelectedCell;
    /// <summary>Number of rectangular ranges making up the selection. Usually 1 even with select all.</summary>
    property SelectedRangeCount: Integer read GetSelectedRangeCount;
    /// <summary>
    ///   A rectangular range of the selection. Ranges do not overlap, so iterating them does not duplicate cells.
    /// </summary>
    property SelectedRanges[AIndex: Integer]: TGridRange read GetSelectedRange;
    /// <summary>Smallest rectangle enclosing the whole selection. Empty range if nothing is selected.</summary>
    property Selection: TGridRange read GetSelectionBounds;
    /// <summary>Discards the existing selection and selects one rectangular range.</summary>
    /// <param name="ALeft">One column.</param>
    /// <param name="ATop">One row (view index).</param>
    /// <param name="ARight">Opposite column.</param>
    /// <param name="ABottom">Opposite row (view index).</param>
    procedure SelectRange(ALeft, ATop, ARight, ABottom: Integer);
    /// <summary>Adds a rectangular range to the existing selection. Overlapping parts are not duplicated.</summary>
    /// <param name="ALeft">One column.</param>
    /// <param name="ATop">One row (view index).</param>
    /// <param name="ARight">Opposite column.</param>
    /// <param name="ABottom">Opposite row (view index).</param>
    procedure AddSelectedRange(ALeft, ATop, ARight, ABottom: Integer);
    /// <summary>
    ///   Returns all selected cells at once as TArray&lt;TCellCoord&gt;.
    ///   Reading SelectedCells[i] in a loop is O(N²) - this method guarantees O(N).
    /// </summary>
    function GetSelectedCellsSnapshot: TArray<TCellCoord>;
    /// <summary>Adds a column as a group key. gdmInternal only. Duplicates ignored.</summary>
    procedure GroupByColumn(AColIndex: Integer);
    /// <summary>Removes a group key column.</summary>
    procedure UngroupColumn(AColIndex: Integer);
    /// <summary>Removes all grouping and returns to ordinary sorting.</summary>
    procedure ClearGrouping;
    /// <summary>
    ///   Whether grouping is possible in this grid now. Showing the group box, drop handling, the right click menu and
    ///   <see cref="LoadLayout"/> all look at this one.
    /// </summary>
    /// <remarks>
    ///   Warning: the judgment used to be scattered, so in virtual mode only the group box showed -
    ///   <c>GroupByColumn</c> exits at once but the box did not look at <c>DataMode</c>, so dropping a column where it
    ///   said "drag here" did nothing. From the same root, group restore of <c>LoadLayout</c> also failed silently.
    ///   <para>In virtual mode the grid does not own rows, so there is nothing to group - no space is given to what
    ///   cannot be done.</para>
    /// </remarks>
    /// <returns>True if grouping can be accepted.</returns>
    function  CanGroup: Boolean;
    /// <summary>Whether <c>TGridAction</c> targets this grid. False for descendants whose cells are not the
/// grid's.</summary>
    function  TakesGridCommands: Boolean; virtual;
    /// <summary>Fills the list of commands this grid offers to toolbars and default menus
/// (<c>ICommandProvider</c>).</summary>
    /// <param name="AList">List to fill.</param>
    procedure ListCommands(AList: TControlCommands); virtual;
    /// <summary>False - shows by itself the menu matching the pressed place (header, body, summary line).</summary>
    function  ShowsDefaultMenu: Boolean;
    /// <summary>Adds the default menu items of the last pressed place (<c>IDefaultMenu</c>).</summary>
    function  FillDefaultMenu(AMenu: TPopupMenu; const ASpot: TPoint): TObject;
    /// <summary>Whether grouping is active now (gdmInternal + FGroupColumns.Count > 0).</summary>
    function  IsGrouped: Boolean;
    /// <summary>
    ///   Whether that row is the empty row for entering a new item (one line at the very bottom). Not a data row.
    /// </summary>
    /// <param name="ARow">View row index.</param>
    /// <returns>True for the new item row.</returns>
    function  IsNewItemRow(ARow: Integer): Boolean;
    /// <summary>
    ///   Moves a row from position <paramref name="AFrom"/> to <paramref name="ATo"/>.
    /// </summary>
    /// <param name="AFrom">Row to move (view = data index, valid only without sort or filter).</param>
    /// <param name="ATo">Where to put it.</param>
    /// <returns>True if actually moved.</returns>
    /// <remarks>
    ///   With sort, filter or group applied, screen order differs from stored order, so it does nothing - moving in
    ///   that state would put it somewhere other than where the user saw.
    /// </remarks>
    function  MoveRow(AFrom, ATo: Integer): Boolean;
    /// <summary>
    ///   Moves the current row up (<c>-1</c>) or down (<c>+1</c>) by one and the cursor follows.
    ///   The same action Alt+Up/Down calls.
    /// </summary>
    /// <param name="ADelta">Number of rows to move. Negative is up.</param>
    /// <returns>True if moved. False if <c>AllowRowMove</c> is off, sort, filter or group is applied, or the end was
    ///   reached.</returns>
    /// <remarks>
    ///   Warning: in virtual mode <see cref="OnRowMoveRequest"/> must handle it for the move to happen - because the
    ///   grid does not own the rows. The new item row is not moved.
    /// </remarks>
    function  MoveCurrentRow(ADelta: Integer): Boolean;
    /// <summary>
    ///   Asks whether <see cref="MoveCurrentRow"/> could succeed now. Used to set the enabled state of buttons and
    ///   menus.
    /// </summary>
    /// <param name="ADelta">Number of rows to move. Negative is up. False if 0.</param>
    /// <returns>True if the current row can be moved that far.</returns>
    /// <remarks>
    ///   Warning: always False if <c>AllowRowMove</c> is off - if you added row move buttons and pressing does
    ///   nothing, check that first.
    /// </remarks>
    function  CanMoveCurrentRow(ADelta: Integer): Boolean;

    /// <summary>
    ///   Returns the rectangle of a cell (in client coordinates).
    /// </summary>
    /// <param name="ACol">Column index.</param>
    /// <param name="ARow">Row index (screen order).</param>
    /// <returns>Cell rectangle. Empty rectangle if off screen or the index is wrong.</returns>
    /// <remarks>
    ///   Used when the app draws a drop position indicator line in drag and drop. If the app records rectangles in
    ///   <c>OnDrawCell</c> and works backwards, it relies on the assumption of a constant line height, which breaks
    ///   silently when the grid changes it.
    /// </remarks>
    function  CellRect(ACol, ARow: Integer): TRect;

    /// <summary>
    ///   Returns the index (screen order) of the row at the client coordinates.
    /// </summary>
    /// <param name="AX">Client X. Returns -1 outside the data area.</param>
    /// <param name="AY">Client Y.</param>
    /// <returns>Row index. -1 if there is no row at that place.</returns>
    /// <remarks>
    ///   Warning: <c>AX</c> is taken too in order to filter out places outside the data area. Returning a row number
    ///   over the indicator or scrollbar would make the app drop in the wrong place.
    /// </remarks>
    function  RowAtPos(AX, AY: Integer): Integer;

    /// <summary>Expands all groups.</summary>
    procedure ExpandAllGroups;
    /// <summary>Collapses all groups.</summary>
    procedure CollapseAllGroups;
    /// <summary>Number of columns grouped now.</summary>
    property GroupedColumnCount: Integer read GetGroupedColumnCount;
    /// <summary>Index of the <paramref name="AIndex"/>th group key column. -1 if none.</summary>
    /// <param name="AIndex">Group key ordinal (0 = outermost group).</param>
    /// <returns>Column index, -1 if out of range.</returns>
    function  GroupedColumn(AIndex: Integer): Integer;

    /// <summary>
    ///   Opens the find panel and focuses the input box (same as Ctrl+F).
    /// </summary>
    procedure ShowFind;
    /// <summary>Closes the find panel and clears highlights (same as Esc).</summary>
    procedure HideFind;
    /// <summary>
    ///   Moves to the matching cell after the current selection. Wraps to the beginning at the end.
    /// </summary>
    /// <returns>True if a match was found and moved to.</returns>
    function  FindNext: Boolean;
    /// <summary>Moves to the matching cell before the current selection. Wraps to the end at the beginning.</summary>
    /// <returns>True if a match was found and moved to.</returns>
    function  FindPrevious: Boolean;
    /// <summary>
    ///   Whether the cell text matches the current <see cref="FindText"/> (case insensitive partial match).
    /// </summary>
    /// <param name="ACol">Column index.</param>
    /// <param name="ARow">Row in screen order (same numbering as <see cref="Row"/>).</param>
    /// <returns>True if the search term is not empty and is contained in the cell text.</returns>
    function  IsFindMatch(ACol, ARow: Integer): Boolean;

    /// <summary>
    ///   Find term. Setting it immediately highlights matching cells and moves to the first match (incremental
    ///   search). An empty string removes the highlight.
    /// </summary>
    property FindText: string read FFindText write SetFindText;

    /// <summary>
    ///   Extracts column width, order, visibility, sort and group state as one JSON chunk.
    /// </summary>
    /// <returns>
    ///   JSON that can be given back to <see cref="LoadLayout"/> as is. Meant to be kept in a settings file.
    /// </returns>
    /// <remarks>
    ///   Warning: <c>virtual</c> so descendants can add their state - the band grid adds band collapse, order and
    ///   fixing here. Otherwise column width and order come back while only the bands are restored expanded, which is
    ///   more confusing.
    /// </remarks>
    function  SaveLayout: string; virtual;
    /// <summary>
    ///   Reads JSON made by <see cref="SaveLayout"/> and restores column width, order, visibility, sort and group.
    /// </summary>
    /// <param name="AJson">Saved layout JSON. Does nothing if an empty string.</param>
    /// <remarks>
    ///   Columns not in the JSON are not touched - so that columns added after saving do not disappear. Conversely,
    ///   keys only in the JSON and not present now are silently ignored.
    /// </remarks>
    procedure LoadLayout(const AJson: string); virtual;
    /// <summary>
    ///   Number of selected rows (row selection mode)
    /// </summary>
    property SelectedRowCount: Integer read GetSelectedRowCount;
    /// <summary>
    ///   Selected row index (row selection mode)
    /// </summary>
    property SelectedRow[AIndex: Integer]: Integer read GetSelectedRow;
    /// <summary>Whether the specified display row is in the selection set (row selection mode).</summary>
    /// <param name="ARow">Display row index.</param>
    /// <returns>True if selected.</returns>
    /// <remarks>Warning: different from <see cref="Row"/> (the current row) - being the current row does not put it
    ///   in the selection set (without <c>goMultiSelect</c> the set is always empty).</remarks>
    function  IsRowSelected(ARow: Integer): Boolean;
    /// <summary>
    ///   Puts or removes the specified display row in the selection set (row selection mode).
    /// </summary>
    /// <param name="ARow">Display row index. Out of range does nothing.</param>
    /// <param name="AValue">True=select, False=deselect.</param>
    /// <remarks>
    ///   Warning: neither repaints nor raises <see cref="OnSelectionChanged"/> - so that screen and events do not
    ///   shake on every row in a restore loop setting many rows. The caller calls <c>Invalidate</c> after the loop.
    /// </remarks>
    procedure SetRowSelected(ARow: Integer; AValue: Boolean);
    /// <summary>
    ///   Sorts by column index and sort direction.
    /// </summary>
    /// <remarks>
    ///   Warning: why it is <c>virtual</c> - <c>TTreeList</c> cannot use <c>FSortMap</c>, which shuffles row order
    ///   (the visible row index is the tree's flattened index). The tree overrides this method and sorts sibling nodes
    ///   among themselves.
    /// </remarks>
    procedure SortByColumn(AColIndex: Integer; AOrder: TSortOrder); virtual;
    /// <summary>
    ///   List of multi sort levels. The first one has top priority.
    /// </summary>
    /// <remarks>Warning: changing the list alone does not re-sort - use <see cref="SortByColumn"/>.</remarks>
    property SortKeys: TList<TSortKey> read FSortKeys;
    /// <summary>Row visible at the top of the screen (screen row based). Assigning scrolls to that row.</summary>
    property TopRow: Integer read FTopRow write SetTopRow;

    /// <summary>Raised when the filter changes and the set of visible rows differs.</summary>
    property OnFilterChanged: TNotifyEvent read FOnFilterChanged write FOnFilterChanged;
    /// <summary>
    ///   Raised when vertical scrolling reaches the bottom. Used for infinite scroll that appends the next page.
    /// </summary>
    property OnScrollEnd: TNotifyEvent read FOnScrollEnd write FOnScrollEnd;
    /// <summary>Number of rows visible on screen at once (excluding partially visible rows).</summary>
    property VisibleRowCount: Integer read FVisibleRowCount;

    /// <summary>
    ///   Alternating row background interval. Changes background every N rows (default 1 = every row)
    /// </summary>
    property AlternateRowInterval: Integer read FAlternateRowInterval write FAlternateRowInterval default 1;
    /// <summary>
    ///   Whether to continue the stripes (<c>goAlternateRows</c>) into the empty space below the data. Default True.
    ///   False paints only rows with data, so with few rows it does not look as if there are more empty rows.
    /// </summary>
    property AlternateEmptyRows: Boolean read FAlternateEmptyRows write SetAlternateEmptyRows default True;
    /// <summary>
    ///   Enters edit mode immediately on cell click (default: False)
    /// </summary>
    property AutoEdit: Boolean read FAutoEdit write FAutoEdit default False;
    /// <summary>
    ///   Notice to show in the middle of the data area when there is not a single data row. If empty (default) the
    ///   language resource <c>grid.empty</c> ("표시할 데이터가 없습니다") is used.
    /// </summary>
    /// <remarks>
    ///   A blank screen cannot tell "not loaded yet" from "loaded but nothing there" - this text separates the two.
    ///   During a query <see cref="Loading"/> covers this text.
    ///   <para>If the new item row is on, it is drawn below that line.</para>
    /// </remarks>
    property EmptyText: string read FEmptyText write SetEmptyText;
    /// <summary>Whether to show <see cref="EmptyText"/> when there is no data (default True).</summary>
    property ShowEmptyText: Boolean read FShowEmptyText write SetShowEmptyText default True;
    /// <summary>
    ///   If True, covers the data area semi-transparently, shows a spinner and <see cref="LoadingText"/>, and blocks
    ///   mouse and keyboard input. Turn on when a query starts and off when it ends.
    /// </summary>
    /// <remarks>
    ///   Warning: the moment it is turned on, a cell edit in progress is discarded - committing a value the query
    ///   result will overwrite leaves it unclear which remains.
    ///   <para>Scrollbars and headers are not covered. Wheel scrolling works.</para>
    ///   <para>If querying on a worker thread, change this value only on the main thread
    ///   (<c>TThread.Queue</c>).</para>
    /// </remarks>
    property Loading: Boolean read FLoading write SetLoading default False;
    /// <summary>Text of the loading overlay. If empty the language resource <c>grid.loading</c>
/// ("불러오는 중...").</summary>
    property LoadingText: string read FLoadingText write SetLoadingText;
    /// <summary>
    ///   If True the Tab key moves focus out of the grid. If False it moves between cells.
    /// </summary>
    property TabNavigatesOut: Boolean read FTabNavigatesOut write FTabNavigatesOut default False;
    /// <summary>
    ///   Maximum width for auto fit (default: 500)
    /// </summary>
    property AutoFitMaxWidth: Integer read FAutoFitMaxWidth write FAutoFitMaxWidth default 500;
    /// <summary>Margin auto fit adds to the text width. A logical value based on 96 DPI.</summary>
    /// <remarks>Warning: do not put physical pixels - it is scaled up to the current scale where used.</remarks>
    property AutoFitPadding: Integer read FAutoFitPadding write FAutoFitPadding default 12;
    /// <summary>Column definitions. Edited in the form designer's collection editor.</summary>
    property Columns: TGridColumns read FColumns write SetColumns stored IsColumnsStored;
    /// <summary>
    ///   Where cell content comes from (default <c>gdmInternal</c>).
    /// </summary>
    /// <remarks>
    ///   Warning: even with <see cref="OnGetCellText"/> attached, it is not called unless this value is
    ///   <c>gdmVirtual</c> - the default reads the internal array, so the screen comes out silently blank.
    /// </remarks>
    property DataMode: TGridDataMode read FDataMode write SetDataMode default gdmInternal;
    /// <summary>Default width used when creating a new column (96 DPI logical px, default 100).</summary>
    property DefaultColWidth: Integer read FDefaultColWidth write FDefaultColWidth default 100;
    /// <summary>
    ///   Number of fixed columns. That many from the left are unaffected by scrolling.
    /// </summary>
    property FixedCols: Integer read FFixedCols write SetFixedCols default 0;
    /// <summary>
    ///   Number of columns to fix at the right end. That many are unaffected by horizontal scrolling.
    /// </summary>
    /// <remarks>
    ///   Used to attach columns that must always be visible, such as total or status, on the right.
    ///   If the sum of left and right fixed counts is at least the number of visible columns, there is nothing left to
    ///   scroll, so the right fixing is ignored (left takes priority).
    /// </remarks>
    property FixedColsRight: Integer read FFixedColsRight write SetFixedColsRight default 0;
    /// <summary>
    ///   Number of rows to fix at the top. That many stick right below the header and are unaffected by vertical
    ///   scrolling.
    /// </summary>
    /// <remarks>
    ///   Like Excel's "Freeze Panes", the first N rows in screen order are fixed - with sort or filter, the first N
    ///   rows of the result become fixed rows (it does not pin particular records).
    ///   <para>Warning: ignored in group mode - a group header would be the first row, which is meaningless.
    ///   The new item row is not counted.</para>
    ///   <para>If fixed rows fill the whole data area the scroll area becomes 0, so keep it smaller than the number of
    ///   visible rows.</para>
    /// </remarks>
    property FixedRows: Integer read FFixedRows write SetFixedRows default 0;
    /// <summary>What to write in column headers. Default <c>ghsTitle</c> (title only).</summary>
    /// <remarks>
    ///   Warning: <c>ghsLetter</c> and <c>ghsBoth</c> assign letters by column number, not visible order. Hiding or
    ///   dragging columns keeps the same letter for the same column - if the address changed with position you could
    ///   not say "column C".
    /// </remarks>
    property HeaderStyle: TGridHeaderStyle read FHeaderStyle write SetHeaderStyle default ghsTitle;
    /// <summary>
    ///   Row height (96 DPI logical px, default 24). To give rows different heights use <c>ActualRowHeight[]</c>.
    /// </summary>
    property DefaultRowHeight: Integer read FDefaultRowHeight write SetDefaultRowHeight default 24;
    /// <summary>Footer line height (96 DPI logical px, default 24).</summary>
    property FooterHeight: Integer read FFooterHeight write SetFooterHeight default 28;
    /// <summary>Header line height (96 DPI logical px). The default is the platform common standard height.</summary>
    property HeaderHeight: Integer read FHeaderHeight write SetHeaderHeight default HEADER_HEIGHT;
    /// <summary>Set of edges to draw individually (default empty set = not used).</summary>
    /// <remarks>
    ///   Warning: orthogonal to <c>goBorder</c> - that one draws only all four sides at once.
    ///   To choose sides one by one, turn <c>goBorder</c> off and fill this set.
    ///   Example: to outline only left and right where a toolbar already draws the top and a footer the bottom,
    ///   <c>BorderEdges := [beLeft, beRight]</c>.
    ///   <para>Warning: the same rule as <c>TBorderedControl.BorderEdges</c> - the habit from that one must work here
    ///   too. This control is not its descendant (so it has no <c>Border</c> property either), so the same thing is
    ///   kept separately.</para>
    ///   <para>Warning: the color is the grid line color (<c>Colors.GridLine</c>) - it must be the same color as the
    ///   <c>goBorder</c> border so that mixing the two looks like one set.</para>
    /// </remarks>
    property BorderEdges: TBorderEdges read FBorderEdges write SetBorderEdges default [];
    /// <summary>
    ///   Indicator settings (mode, number display, font, width)
    /// </summary>
    property Indicator: TIndicator read FIndicator;
    /// <summary>
    ///   List of conditional formatting rules. Sets cell/row background, font color, bold and italic by value.
    /// </summary>
    property ConditionalFormats: TGridStyleRules read FStyleRules;
    /// <summary>
    ///   Shows the default context menu (sort, group, copy, aggregate and so on) on header, body and footer on right
    ///   click. If a VCL PopupMenu is assigned, that takes priority. (Default: True)
    /// </summary>
    property DefaultPopupMenus: Boolean read FDefaultPopupMenus write FDefaultPopupMenus default True;
    /// <summary>
    ///   Custom context menu items. Each item is added below the default menu according to its Locations
    ///   (header/body/footer).
    /// </summary>
    property CustomMenuItems: TGridMenuItems read FCustomMenuItems write SetCustomMenuItems stored IsCustomMenuItemsStored;
    /// <summary>
    ///   Set of grid behavior and display switches. Turns sort, filter, multi select, grid lines and so on on and off.
    /// </summary>
    /// <remarks>
    ///   Warning: sort (<c>goSorting</c>) and filter (<c>goFiltering</c>) are off by default. Both are actions by
    ///   which the user changes the table, so whoever builds the screen must turn them on intentionally.
    ///   <para>Warning: a form that does not write <c>Options</c> in the form file has sort and filter off. Turn them on
    ///   explicitly in the form if needed.</para>
    ///   <para>The left indicator column (<c>goIndicator</c>) is on by default instead - the current row mark and row
    ///   selection happen there. Remove it from <c>Options</c> on screens that do not need it.</para>
    /// </remarks>
    property Options: TGridOptions read FOptions write SetOptions
      default [goColResize, goAlternateRows, goGridLines, goIndicator, goRowPointer];
    /// <summary>
    ///   How the horizontal scrollbar is shown. Default <c>sbsAuto</c> - reserves strip height only when scrolling is
    ///   needed.
    /// </summary>
    /// <remarks>
    ///   Warning: <c>sbsOverlay</c> takes no height but covers the content at that place.
    ///   Editing the last row, the horizontal bar covers it, so it is not recommended for editable grids.
    /// </remarks>
    property HScrollBarStyle: TScrollBarStyle read FHScrollBarStyle write SetHScrollBarStyle default sbsAuto;
    /// <summary>
    ///   How the vertical scrollbar is shown. Default <c>sbsAuto</c> - reserves strip width only when scrolling is
    ///   needed.
    /// </summary>
    /// <remarks>
    ///   Warning: <c>sbsOverlay</c> takes no width but covers the content at that place.
    ///   Values of the rightmost column go under the bar.
    /// </remarks>
    property VScrollBarStyle: TScrollBarStyle read FVScrollBarStyle write SetVScrollBarStyle default sbsAuto;
    /// <summary>
    ///   Whether vertical (height) resizing of data rows is allowed. If False, row boundary drag and cursor are
    ///   disabled. (Default True)
    /// </summary>
    property RowResizable: Boolean read FRowResizable write FRowResizable default True;
    /// <summary>
    ///   Selection unit - one cell (default) or a whole row.
    /// </summary>
    /// <remarks>To select several rows, <c>goMultiSelect</c> in <c>Options</c> is also needed.</remarks>
    property SelectionMode: TSelectionMode read FSelectionMode write SetSelectionMode default smCell;
    /// <summary>
    ///   Allows scrolling by dragging with a finger on a touch screen (default True).
    /// </summary>
    /// <remarks>
    ///   Warning: when off, finger drag is converted to mouse drag and becomes cell range selection - turn off only on
    ///   screens that want that (input screens selecting ranges by touch).
    ///   <para>Vertical moves by row. Movement short of one row height is accumulated and moved when it exceeds it, so
    ///   dragging slowly also responds.</para>
    /// </remarks>
    property TouchScroll: Boolean read FTouchScroll write FTouchScroll default True;
    /// <summary>
    ///   Height of the preview band attached below each data row (96 DPI logical px). <c>0</c> (default) means none.
    /// </summary>
    /// <remarks>
    ///   A place to show long descriptions and remarks over the whole row width without being bound to column width
    ///   (corresponds to DevExpress's Preview Section). <see cref="OnGetRowPreview"/> supplies the text.
    ///   <para>Warning: the band is not a cell - cell rectangles, editors and click judgment take only the place
    ///   excluding the band. Pressing the band does not open an editor.</para>
    ///   <para>Not attached to group headers or detail rows.</para>
    /// </remarks>
    property RowPreviewHeight: Integer read FRowPreviewHeight write SetRowPreviewHeight default 0;
    /// <summary>Supplies the text to put in the preview band. If not assigned the band looks empty.</summary>
    property OnGetRowPreview: TGetRowPreviewEvent read FOnGetRowPreview write FOnGetRowPreview;
    /// <summary>
    ///   If True, hides the cell/row selection highlight when the grid loses focus.
    ///   Shows the cell selector only while focused (default False).
    /// </summary>
    property HideSelection: Boolean read FHideSelection write FHideSelection default False;
    /// <summary>
    ///   NULL cell display style
    /// </summary>
    property NullStyle: TNullStyle read FNullStyle write SetNullStyle default nsHighlight;
    /// <summary>
    ///   Whether to show the footer line. The column's <c>FooterFunction</c> aggregate appears there.
    /// </summary>
    property ShowFooter: Boolean read FShowFooter write SetShowFooter default False;
    /// <summary>
    ///   Whether to show which aggregate it is (SUM/AVG/CNT/MAX/MIN) to the left of the footer value. Default False.
    /// </summary>
    /// <remarks>
    ///   Added because the value alone does not tell sum from average, but even three letters take much space in a
    ///   narrow number column - so it is off by default and turned on only on screens that need it.
    ///   When the cell is narrow and it would overlap the value, it is omitted regardless of this value (cutting the
    ///   aggregate value is worse).
    /// </remarks>
    property ShowFooterFunction: Boolean read FShowFooterFunction write SetShowFooterFunction default False;
    /// <summary>Whether to show the column header line.</summary>
    property ShowHeader: Boolean read FShowHeader write SetShowHeader default True;
    /// <summary>
    ///   Group of grouping display options (band, close button, summary, pinned header, scrollbar markers).
    ///   For the sub-properties see TGridGrouping.
    /// </summary>
    property Grouping: TGridGrouping read FGrouping;
    /// <summary>
    ///   Whether to show the find panel. Default False - opens with <c>Ctrl+F</c> and closes with <c>Esc</c>.
    /// </summary>
    /// <remarks>
    ///   The panel sits right below the group box, above the header. Typing a search term highlights matching cells
    ///   immediately (incremental search), and <c>Enter</c>/<c>F3</c> move to the next match, combined with
    ///   <c>Shift+</c> to the previous.
    /// </remarks>
    property ShowFindPanel: Boolean read FShowFindPanel write SetShowFindPanel default False;
    /// <summary>
    ///   Color of the find matched characters. Default <c>clRed</c>.
    /// </summary>
    /// <remarks>
    ///   Warning: only the text color changes, the background is not inverted - inversion colors the whole cell,
    ///   making it harder to see which characters matched, and goes against the convention of other controls
    ///   (autocomplete, search suggestions).
    /// </remarks>
    property FindHighlightColor: TColor read FFindHighlightColor write FFindHighlightColor default clRed;
    /// <summary>
    ///   Whether dragging the indicator can change row order. Default False.
    /// </summary>
    /// <remarks>
    ///   When on, indicator dragging becomes "move row" - when off it is "select row range" as before.
    ///   The two are the same gesture and cannot be had at once.
    ///   <para>With sort, filter or group applied it does not move regardless of this value. Screen order differs from
    ///   stored order, so moving would put it somewhere other than where the user saw.</para>
    ///   <para>When on, Alt+Up/Down also move the current row by one (<see cref="MoveCurrentRow"/>).
    ///   It is the way to change order without a mouse and the only way for screen reader users.</para>
    /// </remarks>
    property AllowRowMove: Boolean read FAllowRowMove write FAllowRowMove default False;
    /// <summary>
    ///   Whether to have a new row input line at the very bottom. Typing there creates a row.
    /// </summary>
    property ShowNewItemRow: Boolean read FShowNewItemRow write SetShowNewItemRow default False;
    /// <summary>
    ///   Whether to have a per column filter input line below the header. Filters as you type.
    /// </summary>
    property ShowFilterRow: Boolean read FShowFilterRow write SetShowFilterRow default False;
    /// <summary>
    ///   Whether to show the current filter summary panel at the bottom. Default False.
    ///   With no condition at all it takes no space even when on.
    /// </summary>
    property ShowFilterPanel: Boolean read FShowFilterPanel write SetShowFilterPanel default False;
    property TabStop default True;
    /// <summary>
    ///   The grid's own light/dark theme. Initialized to match the global theme on creation.
    /// </summary>
    /// <remarks>
    ///   Warning: if set differently from the global theme, the colors of in-place editors do not follow.
    ///   The editors (text, combo, spin, calendar, memo) take colors from the global theme and style cascade like other
    ///   Platform controls, so they do not know this property which exists only on the grid.
    ///   It goes wrong in ways like a dark cell and a bright input box when editing starts.
    ///
    ///   Using one theme for the whole app, this problem does not occur. If screens need different light or dark,
    ///   change the global theme instead of this property.
    ///   <para>Warning: the constructor and theme changes set the value from the global theme, so if equal to it, it
    ///   is not written to the form file.</para>
    /// </remarks>
    property Theme: TGridTheme read FTheme write SetTheme stored IsThemeStored nodefault;

    /// <summary>
    ///   Raised right before cell editing starts. Can be blocked with <c>AAllow := False</c>.
    /// </summary>
    property OnCanEdit: TCanEditEvent read FOnCanEdit write FOnCanEdit;
    /// <summary>
    ///   Raised each time a cell's editor opens, when the cell's text is in it: set up the control here, such as
    ///   the <c>Buttons</c> of a <c>TButtonEdit</c> or the filter of a <c>TFileEdit</c>.
    /// </summary>
    /// <remarks>
    ///   Not raised for cells without an editor, such as a check. Warning: columns with the same editor share one
    ///   control, so what is set for one column must be set back for the others.
    /// </remarks>
    property OnPrepareEditor: TPrepareEditorEvent read FOnPrepareEditor write FOnPrepareEditor;
    /// <summary>
    ///   Right before going to the next cell by Tab or Enter after editing. <c>ACol</c> and <c>ARow</c> hold the cell
    ///   to go to and can be changed - to skip automatically calculated cells or send from the last column to the code
    ///   cell of the next line.
    /// </summary>
    /// <remarks>
    ///   The row number is a screen row like <c>Row</c>. -1 arrives if there is no cell to go to. Putting -1 leaves
    ///   the grid and goes to the next input cell. Not raised when moving with arrow keys and mouse.
    /// </remarks>
    property OnNextCell: TNextCellEvent read FOnNextCell write FOnNextCell;
    /// <summary>
    ///   Asks whether a check cell can be changed in this row. Leaving False draws it faint, clicking does not change
    ///   it, and header select all leaves it out.
    /// </summary>
    /// <remarks>
    ///   Different from <see cref="OnCanEdit"/> - that is the edit gate of <c>cmEdit</c> mode, while this is a per row
    ///   gate of the check itself, including <c>cmAlways</c>. Used for "closed rows cannot be picked". Asked per row
    ///   on every draw, so answer lightly.
    /// </remarks>
    property OnCanCheck: TCanCheckEvent read FOnCanCheck write FOnCanCheck;
    /// <summary>
    ///   Raised after the user changes the check of a check column - pressing a cell or Space, and header select all,
    ///   each counts once.
    /// </summary>
    /// <remarks>
    ///   A place to show the selected count or enable buttons. <see cref="OnEditCommitted"/> comes per changed cell,
    ///   so it is called as many times as there are rows for one select all - no need to count and collect those.
    ///   <para>Warning: changes by code (<c>Cells[]</c> assignment, <see cref="TGridColumn.SetCheckedKeys"/> and so
    ///   on) are not reported.</para>
    /// </remarks>
    property OnCheckChange: TGridCheckChangeEvent read FOnCheckChange write FOnCheckChange;
    /// <summary>
    ///   Raised when an ekButton cell button is clicked. A place to show a lookup window and pick a value.
    /// </summary>
    /// <remarks>
    ///   If writing several cells at once, such as code and name, wrap with <c>BeginUndoBatch</c>/<c>EndUndoBatch</c>
    ///   - that way one undo reverts them together. <c>ARow</c> is a screen row, so convert it to a data row with
    ///   <c>VisualToDataRow</c> before writing to <c>Cells[]</c>.
    /// </remarks>
    property OnCellButtonClick: TCellButtonEvent read FOnCellButtonClick write FOnCellButtonClick;
    /// <summary>Raised when a cell is pressed. The column and row numbers are passed as arguments.</summary>
    property OnCellClick: TCellClickEvent read FOnCellClick write FOnCellClick;
    /// <summary>
    ///   Raised right before drawing a cell. Drawing yourself and marking it handled skips the default rendering.
    /// </summary>
    property OnDrawCell: TDrawCellEvent read FOnDrawCell write FOnDrawCell;
    /// <summary>Raised right before drawing the left indicator cell (a place to draw yourself).</summary>
    property OnDrawIndicator: TDrawIndicatorEvent read FOnDrawIndicator write FOnDrawIndicator;
    /// <summary>
    ///   Asks the cell format in virtual mode. In internal mode use <see cref="SetCellStyle"/> and this event is not
    ///   needed.
    /// </summary>
    /// <remarks>
    ///   Warning: even in internal mode, if this event is attached it is called to overlay on the assigned format - to
    ///   let code add different rules per row. It takes priority over conditional formatting.
    /// </remarks>
    property OnGetCellStyle: TGetCellStyleEvent read FOnGetCellStyle write FOnGetCellStyle;
    /// <summary>
    ///   Raised right before cell editing starts. Setting <c>AHandled := True</c> does not show the grid's in-place
    ///   editor, so use it to edit yourself with a dialog or the like.
    /// </summary>
    /// <remarks>
    ///   Warning: not a commit time event - the new value is not passed. Validation before commit is
    ///   <see cref="OnValidateEdit"/>, processing after commit is <see cref="OnEditCommitted"/>.
    /// </remarks>
    property OnEdit: TEditEvent read FOnEdit write FOnEdit;
    /// <summary>
    ///   Raised right after a value goes into a cell. A place to hook saving, recalculation and updating other cells.
    /// </summary>
    /// <remarks>
    ///   Raised on in-place edit commit, check toggle, Delete and Ctrl+0, paste (per cell), image path selection, BLOB
    ///   viewer edit and automatic merge propagation (per row). Not raised on direct <c>Cells[]</c> assignment or
    ///   undo and redo - those are not user edits.
    ///   <para>In virtual mode <see cref="OnSetCellText"/> is where the value is received back, and this event is
    ///   where it is reported after that.</para>
    ///   <para>A lookup writing several fields at once (code+name) is bundled into one undo step by writing to
    ///   <c>Cells[]</c> wrapped in <c>BeginUndoBatch</c>/<c>EndUndoBatch</c> inside the handler.</para>
    /// </remarks>
    property OnEditCommitted: TEditCommittedEvent read FOnEditCommitted write FOnEditCommitted;
    /// <summary>
    ///   Raised right before writing the editor value into the cell. Setting <c>AAccept := False</c> does not discard
    ///   the value but keeps the editor open and shows <c>AErrorText</c> below it.
    /// </summary>
    /// <remarks>
    ///   A place to hook business rules such as "quantity cannot exceed stock". When rejected you cannot go to another
    ///   cell by Enter, Tab, arrows or mouse click, and must fix the value or cancel with Esc.
    ///   <para>Warning: not asked for paste or check toggle - to block per cell use <see cref="OnCanEdit"/>.</para>
    ///   <para>If the control is being destroyed it discards without asking - a closing window cannot be
    ///   stopped.</para>
    /// </remarks>
    property OnValidateEdit: TValidateEditEvent read FOnValidateEdit write FOnValidateEdit;
    /// <summary>
    ///   Raised when the fill handle at the bottom right of the selection is dragged and dropped. The app does the
    ///   value filling. The handle is shown only when this event is attached.
    /// </summary>
    property OnFillRange: TGridFillRangeEvent read FOnFillRange write FOnFillRange;
    /// <summary>Detail columns. Kept separately since it is normal for them to differ from the master.</summary>
    property DetailColumns: TGridColumns read FDetailColumns write SetDetailColumns stored IsDetailColumnsStored;
    /// <summary>Width to indent detail rows from the left (96 DPI logical value). Default 24.</summary>
    property DetailIndent: Integer read FDetailIndent write SetDetailIndent default 24;
    /// <summary>Detail row height (96 DPI logical value). 0 uses the master row height.</summary>
    property DetailRowHeight: Integer read FDetailRowHeight write SetDetailRowHeight default 0;
    /// <summary>Whether to show the detail column title line. Default True.</summary>
    property ShowDetailHeader: Boolean read FShowDetailHeader write SetShowDetailHeader default True;
    /// <summary>
    ///   Asks the number of detail rows attached to a master row. Master-detail is turned on only when this event is
    ///   attached.
    /// </summary>
    property OnGetDetailCount: TGridDetailCountEvent read FOnGetDetailCount
      write SetOnGetDetailCount;
    /// <summary>Asks the display text of a detail cell.</summary>
    property OnGetDetailText: TGridDetailTextEvent read FOnGetDetailText write FOnGetDetailText;
    /// <summary>
    ///   The app fills the lookup list itself. Called when the column's <c>LookupList</c> is empty and there is no
    ///   <c>LookupCursor</c> or <c>LookupKeyField</c> is empty.
    /// </summary>
    property OnGetLookupValues: TGridLookupEvent read FOnGetLookupValues write FOnGetLookupValues;
    /// <summary>
    ///   Clears that column's lookup cache. Read again from the source when next needed.
    /// </summary>
    /// <param name="ACol">Column index. Ignored if out of range.</param>
    /// <remarks>Lists the app filled itself are not erased - only the source judgment is redone.</remarks>
    procedure RefreshLookup(ACol: Integer);
    /// <summary>Clears the lookup cache of all columns.</summary>
    procedure RefreshAllLookups;
    /// <summary>
    ///   Whether to record undo. Works only in internal data mode (<c>gdmInternal</c>).
    /// </summary>
    /// <remarks>
    ///   In virtual mode the app holds the data, so the grid cannot revert it.
    ///   Data-aware descendants have the dataset's own edit lifecycle, so use that.
    /// </remarks>
    property UndoEnabled: Boolean read FUndoEnabled write FUndoEnabled default True;
    /// <summary>Whether there is something left to undo.</summary>
    /// <returns>True if undo is possible.</returns>
    function CanUndo: Boolean;
    /// <summary>Whether there is something left to redo.</summary>
    /// <returns>True if redo is possible.</returns>
    function CanRedo: Boolean;
    /// <summary>Reverts the most recent operation. Same as Ctrl+Z.</summary>
    /// <returns>True if reverted.</returns>
    function Undo: Boolean;
    /// <summary>Applies the undone operation again. Same as Ctrl+Y.</summary>
    /// <returns>True if redone.</returns>
    function Redo: Boolean;
    /// <summary>Calls <see cref="Undo"/> (<c>IUndoTarget</c>).</summary>
    procedure EditUndo;
    /// <summary>Calls <see cref="Redo"/> (<c>IUndoTarget</c>).</summary>
    procedure EditRedo;
    /// <summary>Erases all undo and redo records.</summary>
    procedure ClearUndo;
    /// <summary>
    ///   Opens an undo batch. Cell changes until it is closed are undone at once.
    /// </summary>
    /// <remarks>
    ///   Warning: always pair with <c>EndUndoBatch</c> using <c>try..finally</c>. Nesting is safe; when the outermost
    ///   pair closes it is stacked as one batch.
    ///   Values written to <c>Cells</c> without opening a batch are not recorded - so that data loading does not fill
    ///   the undo record.
    /// </remarks>
    procedure BeginUndoBatch;
    /// <summary>Closes the undo batch and stacks it. Stacks nothing if it holds no change.</summary>
    procedure EndUndoBatch;
    /// <summary>
    ///   Customizes cell hint text. Called in columns where ShowCellHint is on.
    /// </summary>
    property OnGetCellHint: TGetCellTextEvent read FOnGetCellHint write FOnGetCellHint;
    /// <summary>
    ///   Callback that asks cell text in virtual mode.
    /// </summary>
    /// <remarks>
    ///   Warning: called only when <see cref="DataMode"/> is <c>gdmVirtual</c> - left at the default
    ///   <c>gdmInternal</c>, this handler is never called and the screen comes out blank.
    ///   Warning: called on every draw, so return quickly.
    /// </remarks>
    property OnGetCellText: TGetCellTextEvent read FOnGetCellText write FOnGetCellText;
    /// <summary>Raised when a column header is pressed (before sort handling).</summary>
    property OnHeaderClick: THeaderClickEvent read FOnHeaderClick write FOnHeaderClick;
    /// <summary>
    ///   Header right click - if the handler handles it, set AHandled := True (blocks the default context menu).
    /// </summary>
    property OnHeaderRightClick: THeaderRightClickEvent read FOnHeaderRightClick write FOnHeaderRightClick;
    /// <summary>Raised when the current cell or the set of selected rows changes.</summary>
    property OnSelectionChanged: TNotifyEvent read FOnSelectionChanged write FOnSelectionChanged;
    /// <summary>
    ///   Callback that returns the value edited in virtual mode. Saving is the caller's responsibility.
    /// </summary>
    property OnSetCellText: TSetCellTextEvent read FOnSetCellText write FOnSetCellText;
    /// <summary>
    ///   Callback that asks the row height. If not assigned <see cref="DefaultRowHeight"/> is used.
    ///   The height received and the height to return are screen px (already scaled).
    /// </summary>
    property OnGetRowHeight: TGetRowHeightEvent read FOnGetRowHeight write FOnGetRowHeight;
    /// <summary>
    ///   Maximum number of distinct values the filter drop-down collects. Default 1000. 0 is unlimited.
    /// </summary>
    /// <remarks>
    ///   Warning: without a limit, pressing a filter arrow scans all rows. In virtual mode the app callback is called
    ///   as many times as there are rows, and with large data it simply stops.
    ///   <para>If it overflows, the list is cut and the search guide changes to report that it was cut - cutting
    ///   silently makes the user look for a missing value and think the filter is broken.</para>
    ///   <para>For columns with many distinct values from the start (order numbers and so on), it is better for the
    ///   app to supply them with <see cref="OnGetFilterValues"/>.</para>
    /// </remarks>
    property FilterValueLimit: Integer read FFilterValueLimit write FFilterValueLimit default 1000;
    /// <summary>The app supplies the value list of the filter drop-down. If <c>AHandled</c> is set the grid does not
/// collect.</summary>
    property OnGetFilterValues: TGridFilterValuesEvent read FOnGetFilterValues write FOnGetFilterValues;
    /// <summary>Raised when a paste was cut because there were not enough rows. If not handled, a warning is left in the
/// log.</summary>
    property OnPasteOverflow: TGridPasteOverflowEvent read FOnPasteOverflow write FOnPasteOverflow;
    /// <summary>
    ///   In virtual mode, when dragging rows to move, requests that they be moved for it.
    /// </summary>
    /// <remarks>
    ///   Warning: only with this event attached does <c>AllowRowMove</c> have meaning in virtual mode
    ///   (<c>gdmVirtual</c>). Without it the grid has no way to move them, so dragging does not even start.
    ///   In internal mode (<c>gdmInternal</c>) the grid moves them itself, so it is not called.
    /// </remarks>
    property OnRowMoveRequest: TGridRowMoveRequestEvent
      read FOnRowMoveRequest write FOnRowMoveRequest;
    /// <summary>
    ///   Leaves sorting entirely to the app. Used in structures where the server already sorts.
    /// </summary>
    /// <remarks>
    ///   Warning: if this handler sets <c>AHandled</c>, <see cref="OnSortCompare"/> is not called - because the grid
    ///   does no comparison at all.
    /// </remarks>
    property OnSortRows: TGridSortRowsEvent read FOnSortRows write FOnSortRows;
    /// <summary>
    ///   Assign to do the sort comparison yourself. Marking it handled skips the default comparison.
    /// </summary>
    property OnSortCompare: TSortCompareEvent read FOnSortCompare write FOnSortCompare;
  published
    { Re-exposes inherited properties: they must be published, not public, to show in the Object Inspector and be saved
      in the .dfm. }
    property Align;
    property Anchors;
    property Font;
    property ParentFont;
    property PopupMenu;
    property TabOrder;
    property OnClick;
    property OnDblClick;
    property OnKeyDown;
    property OnKeyPress;
    property OnMouseDown;
    property OnMouseMove;
    property OnMouseUp;
    { Delphi shaped wheel events - if not published, the form file looks for the floor (TControl) OnMouseWheel.
      For each notch not handled by OnMouseWheel, OnMouseWheelDown and OnMouseWheelUp come, and if not handled there
      either, it scrolls. }
    property OnMouseWheel;
    property OnMouseWheelDown;
    property OnMouseWheelUp;
  end;

  /// <summary>An editable table without a dataset: <c>Columns</c>, then <c>Cells</c> in code, or <c>DataMode = gdmVirtual</c> with <c>OnGetCellText</c>. For a dataset use <c>TDBGrid</c>.</summary>
  /// <remarks>
  ///   Data grid that goes on the palette. Uses the features of <see cref="TCustomGrid"/> as is and exposes the
  ///   properties to the designer.
  ///
  /// </remarks>
  [ComponentPlatforms(pfidWindows)]
  TGrid = class(TCustomGrid, IAccessibleControl, IAccessibleEditable,
    IAccessibleGrid, IAccessibleScroll, IAccessibleMultiSelect,
    IAccessibleSelectionEdit, IAccessibleFocus, IAccessibleSelectionState)
  protected
    /// <summary>Creates one UIA element of the specified cell.</summary>
    /// <param name="ACol">Column index.</param>
    /// <param name="AVisualRow">Visible (sort and filter applied) row index.</param>
    /// <param name="ASelected">Selection state. The caller decides.</param>
    /// <returns>The filled element.</returns>
    /// <remarks>
    ///   Warning: the cell element is composed only here. <c>UIAElements</c> (visible range) and
    ///   <c>UIASelectedElements</c> (including selection scrolled out) must produce the same shape, and with two
    ///   copies only one gets fixed and the cells automation sees diverge from the screen.
    /// </remarks>
    function  BuildCellElement(ACol, AVisualRow: Integer; ASelected: Boolean): TUIAElement;

    { IAccessibleSelectionState - selected cells are reported even when scrolled out. }
    function  UIASelectedElements: TUIAElements;
    /// <summary>Reverse computes UIA element Id to (visible row, column). False for header element Ids. False if
/// invalid.</summary>
    function  UIADecodeId(const AId: Integer; out ARow, ACol: Integer): Boolean;
    /// <summary>If the UIA element Id is a column header item, returns the column index (False for the header
/// container).</summary>
    function  UIADecodeHeaderId(const AId: Integer; out ACol: Integer): Boolean;
    /// <summary>Grid name of the UIA AutomationId (component Name, grid if none).</summary>
    function  UIAGridKey: string;
    /// <summary>Column key of the UIA AutomationId (DataField, c+ordinal if none).</summary>
    function  UIAColumnKey(ACol: Integer): string;
    /// <summary>Cycles sorting as if the specified column header was clicked (none to ascending to descending to
/// none).</summary>
    procedure UIAHeaderSort(const ACol: Integer);
    /// <summary>Whether the specified (visible row, column) cell is editable (judges grid/column read-only, BLOB, group
/// row). DB descendants extend it.</summary>
    function  UIACellEditable(const ARow, ACol: Integer): Boolean; virtual;

    // IAccessibleEditable - writing cell values (ValuePattern.SetValue).
    procedure UIAElementSetValue(const AId: Integer; const AValue: string);

    // IAccessibleMultiSelect / IAccessibleSelectionEdit - Selection pattern (multi select).
    function  UIACanSelectMultiple: Boolean;
    function  UIAElementAddToSelection(const AId: Integer): Boolean;
    function  UIAElementRemoveFromSelection(const AId: Integer): Boolean;

    // IAccessibleFocus - per cell keyboard focus.
    procedure UIAElementSetFocus(const AId: Integer);
    /// <summary>Leaves the selection set as is and moves only the current cell to the (visible row, column) of the
/// specified Id.</summary>
    /// <param name="AId">Target cell element Id.</param>
    procedure UIAMoveCurrentCell(const AId: Integer);

    // IAccessibleGrid - total row and column counts of IGridProvider + realizing off screen cells.
    function  UIAGridRowCount: Integer;
    function  UIAGridColumnCount: Integer;
    procedure UIAGridScrollCellIntoView(const ARow, ACol: Integer);

    // IAccessibleScroll - Scroll/ScrollItem patterns.
    function  UIAScrollInfo: TUIAScrollInfo;
    procedure UIAScroll(const AHorz, AVert: TUIAScrollAmount);
    procedure UIAScrollToPercent(const AHorzPercent, AVertPercent: Double);
    procedure UIAElementScrollIntoView(const AId: Integer);

    // IAccessibleControl - exposes the UIA composite (grid FragmentRoot + cell fragments).
    // Some are exposed as virtual so tree descendants (TTreeList) can extend role, element snapshot and expand
    // behavior.
    function  UIARole: TUIARole; virtual;
    function  UIAName: string;
    function  UIAValue: string;
    function  UIAPatterns: TUIAPatterns;
    function  UIAEnabled: Boolean;
    procedure UIAInvoke;
    function  UIAToggleState: TUIAToggle;
    procedure UIAToggle;
    function  UIAReadOnly: Boolean;
    procedure UIASetValue(const AValue: string);
    function  UIAElements: TUIAElements; virtual;
    procedure UIAElementInvoke(const AId: Integer);
    procedure UIAElementSelect(const AId: Integer);
    procedure UIAElementExpand(const AId: Integer; AExpand: Boolean); virtual;
    function  UIASelected: Boolean;
    procedure UIASelectSelf;
    procedure UIAElementToggle(const AId: Integer);
    function  UIARange: TUIARange;
    procedure UIARangeSetValue(const AValue: Double);
    function  UIAExpanded: Boolean;
    procedure UIAExpandSelf(const AExpand: Boolean);
  published
    property Align;
    property AlternateRowInterval;
    property AlternateEmptyRows;
    property AutoFitMaxWidth;
    property AutoFitPadding;
    property Anchors;
    property Columns;
    property EmptyText;
    property ShowEmptyText;
    property DataMode;
    property DefaultColWidth;
    property DefaultRowHeight;
    property FixedCols;
    property FixedRows;
    property HeaderStyle;
    property Font;
    property FooterHeight;
    property HeaderHeight;
    property BorderEdges;
    property Indicator;
    property NullStyle;
    property Options;
    property HScrollBarStyle;
    property VScrollBarStyle;
    property ParentFont;
    property PopupMenu;
    property SelectionMode;
    property ShowFooter;
    property ShowHeader;
    property Grouping;
    property DefaultPopupMenus;
    property CustomMenuItems;
    property TabOrder;
    property TabStop;
    property Theme;
    property ConditionalFormats;
    /// <summary>Detail columns. Built in the designer's collection editor.</summary>
    property DetailColumns;
    /// <summary>The constructor turns cell hints on - if that value, it is not written to the form file.</summary>
    property ParentShowHint default False;
    /// <summary>Whether to show truncated cell text as a hint. Default True.</summary>
    property ShowHint default True;

    property OnCanCheck;
    property OnCheckChange;
    property OnCanEdit;
    property OnPrepareEditor;
    property OnEditCommitted;
    property OnValidateEdit;
    property OnCellButtonClick;
    property OnCellClick;
    property OnClick;
    property OnFillRange;
    property OnDblClick;
    property OnDrawCell;
    property OnDrawIndicator;
    property OnGetCellHint;
    property OnGetCellText;
    property OnGetRowHeight;
    property OnHeaderClick;
    property OnHeaderRightClick;
    property OnKeyDown;
    property OnKeyPress;
    property OnMouseDown;
    property OnMouseMove;
    property OnMouseUp;
    property OnSelectionChanged;
    property OnSetCellText;
    property OnSortCompare;
    property OnSortRows;
  end;

// Change to SQL generation (BuildChangeSQLList) is DB only, so it is split into the SCGridSql unit.

/// <summary>Is the value of a check box cell on.</summary>
/// <param name="AText">Cell value. <c>'1'</c>, <c>'true'</c> and <c>'YES'</c> are on (case insensitive).</param>
/// <returns><c>True</c> if on.</returns>
/// <remarks>
///   Warning: do not write the same judgment again in the app. Written separately in several places, one of them
///   leaves out <c>'YES'</c>, giving a defect where it can be turned on but not off (<c>ToggleBoolean</c>) and UIA
///   reports the check state reversed. This is the only definition.
///   Warning: use it to interpret values received by <c>OnSetCellText</c> - the grid passes <c>'1'</c> when turning on
///   and <c>'0'</c> when turning off, but header select all passes <c>'YES'</c>/empty. Both paths must be received
///   by one function so they do not diverge.
/// </remarks>
function GridIsChecked(const AText: string): Boolean;

/// <summary>The names <see cref="TGridColumn.EditorName"/> takes as they are: control classes, and what
/// <see cref="TGridEditors"/> was given. Sorted.</summary>
function GridEditorNames: TArray<string>;

implementation

{$REGION 'uses'}
uses
  Vcl.Forms,          { UsesKeyEntry }
  System.StrUtils,
  System.Json,
  System.JsonHelpers,
  Vcl.GridActions,
  Vcl.CellEditClasses,
  Vcl.GridEditorAdapters,   { the editors by class name that are not the grid's own }
  Vcl.Color,
  System.CrashReport,
  System.Csv,         { 붙여넣기 — 따옴표로 감싼 탭 구분 값 }
  Vcl.Edit,
  Vcl.Glyphs,
  Vcl.GridBlobViewer,
  Vcl.Ime,
  Winapi.Imm,
  Vcl.GridEditors,
  Vcl.GridFilter,
  Vcl.GridFilterBuilderDlg,
  Vcl.PrintPreview,
  System.Lang,
  Vcl.ListBox,
  System.Log,         { 필터·찾기 진단 로그 }
  Vcl.PopupControl,
  System.Settings,
  Vcl.Themes,
  Vcl.Timers,
  System.Utils,
  Data.Export.Manager,
  Data.Export.AllFormats,   { ExportToCSV·ExportToXlsx 가 쓰는 포맷을 등록한다 }
  Vcl.UIAutomation,   { UIA_SelectionItem_ElementSelectedEventId }
  Data.Excel.Import.Xlsx;
{$ENDREGION}

function KindOfEditor(const AName: string; AKind: TEditorKind): TEditorKind; forward;

type
  TEditorPeek = class(TCustomControl);

  { TGridColors 를 배열처럼 훑기 위한 뷰. 멤버가 전부 TColor 라 메모리 배치가
    TColor 배열과 같다 — 22개 멤버를 손으로 나열하지 않으려는 것이고, 멤버가
    바뀌면 아래 initialization 의 Assert 가 잡는다. }
  TGridColorArray = array[0..GRID_COLOR_COUNT - 1] of TColor;
  PGridColorArray = ^TGridColorArray;

const
  { 셀 버튼 hover 전환용 부분 ID 인코딩 — (열, 행) 두 좌표를 정수 하나로 접는다.
    주의: 열 수가 이 값을 넘으면 다른 행과 ID 가 겹친다(현실적으로 없다). }
  CGridColsPerRow = 4096;

  { 주의: <b>여기 있는 치수는 전부 96DPI 논리값이다</b> — 쓰는 자리에서
    <c>MulDiv(값, FCurrentPPI, 96)</c> 으로 올린다. 이름의 <c>_96</c> 이 그 약속이다.
    맨값으로 쓰면 <b>고배율에서 그대로 남아</b> 열 경계 잡는 폭이 상대적으로 좁아져 끌기
    어렵고, 자동 맞춤이 정렬·필터 버튼 자리를 실제보다 좁게 잡아 <b>머리글이 버튼과 겹친다</b>. }
  RESIZE_HIT_ZONE_96 = 4;   { 열 경계 드래그를 감지하는 좌우 폭 }
  FILTER_BTN_W_96 = 20;     { 머리글 필터 버튼이 차지하는 폭(단추 + 오른쪽 여백) }
  FILTER_BOX_96 = 16;       { 머리글 필터 단추(네모 ▼)의 한 변 }
  SORT_BTN_W_96 = 16;       { 머리글 정렬 버튼이 차지하는 폭 }
  DefaultAutoFitMaxWidth = 500;
  AUTOFIT_PAD_96 = 12;      { 자동 맞춤이 글자 폭에 더하는 여백 }

  { 그리기 치수 — Paint 루틴 안에 맨숫자로 박으면 고배율에서 패딩·배지·선만 96DPI 크기로
    남는다(글자는 커지는데 여백은 그대로라 겹친다). }
  PAD_XS_96 = 2;            { 셀 안쪽 미세 여백 }
  PAD_SM_96 = 4;            { 셀·머리글 좌우 패딩 }
  LINE_W_96 = 2;            { 고정 영역 경계 등 강조 구분선 두께 }
  BADGE_R_96 = 10;          { 머리글 정렬·필터 배지 반지름 }
  FILTER_DOT_R_96 = 2;      { 필터 아이콘 점 반지름 }
  FILTER_DOT_GAP_96 = 4;    { 필터 아이콘 점 사이 간격 }
  SORT_ICON_OFS_96 = 14;    { 정렬 아이콘 중심을 열 오른쪽 끝에서 띄우는 거리 }
  SORT_IDX_OFS_96 = 24;     { 다중 정렬 순번을 오른쪽 끝에서 띄우는 거리 }
  BLOB_PAD_96 = 6;          { BLOB 셀 텍스트 패딩 }
  FOOTER_BOX_V_96 = 3;      { 푸터 띠와 값 상자 사이 — 위아래 }
  FOOTER_BOX_H_96 = 1;      { 좌우 }
  FOOTER_TAG_GAP_96 = 12;   { 푸터에서 집계 이름과 값 사이 최소 간격 }
  ROW_ARROW_LEFT_96 = 3;    { 행 표시 화살표의 좌측 여백 }
  ROW_ARROW_MAX_96 = 12;    { 행 표시 화살표의 최대 크기 }
  CHANGE_BAR_W_96 = 3;      { 행 좌측 변경 표시 막대 폭 }
  SCROLL_MARK_H_96 = 2;     { 세로 스크롤바 위 마커 두께 }
  GROUPBOX_H_96 = 30;     { 그룹박스 밴드 높이 (96DPI 논리 픽셀) }
  FINDPANEL_H_96 = 30;    { 찾기 패널 높이 (96DPI 논리 픽셀) }
  FILTERROW_H_96 = 24;    { 필터 조건 행 높이 (96DPI 논리 픽셀) }
  FILTERPANEL_H_96 = 26;  { 하단 필터 요약 패널 높이 (96DPI 논리 픽셀) }
  CHIP_RADIUS_96 = 4;     { 그룹 칩 모서리 반지름 (96DPI) }
  CHIP_PAD_X_96 = 8;      { 칩 좌우 패딩 (96DPI) }
  CHIP_CLOSE_W_96 = 16;   { 칩 × 버튼 폭 (96DPI) }
  CHIP_ARROW_W_96 = 14;   { 칩 정렬 화살표 영역 폭 (96DPI) }
  AutoScrollTimerId = 1;
  AutoScrollInterval = 50;
  LoadingTimerId = 2;
  LoadingInterval = 70;      { 회전 표시 한 칸(30°) 간격 — 약 2.4초에 한 바퀴 }
  LOADING_SPINNER_R_96 = 12; { 회전 표시 반지름 (96DPI) }

  { UIA 요소 Id 공간 — 셀 Id 는 (가시행 * 컬럼수 + 컬럼) 이라 0..(행수*컬럼수-1) 범위를 쓴다.
    헤더 요소는 그 위쪽의 별도 대역을 사용해 셀 Id 와 절대 충돌하지 않게 한다(음수 Id 는
    ParentId<0 = "최상위" 규약과 충돌하므로 쓰지 않는다). }
  UIA_HEADER_BASE_ID = 2000000000;              { 헤더 컨테이너 요소 Id }
  UIA_HEADER_ITEM_BASE_ID = UIA_HEADER_BASE_ID + 1;  { 컬럼 헤더 아이템 = BASE + 1 + 컬럼인덱스 }

/// <summary>셀 버튼의 (열, 행) 좌표를 hover 전환용 부분 ID 하나로 접는다. 없으면 NO_PART.</summary>
function CellBtnPartId(ACol, ARow: Integer): Integer;
begin
  if (ACol < 0) or (ARow < 0) then
  begin
    Exit(NO_PART);
  end;

  Result := ARow * CGridColsPerRow + ACol;
end;

type
  TRowData = class
    { 주의: TArray<string> 로 선언한다 — `array of string` 은 익명 동적 배열 타입이라
      Delphi 12 에서는 TArray<string> 과 별개 타입으로 취급되고, SetRowCells 의
      `Cells := Copy(AValues)` 가 E2010(Incompatible types) 로 막힌다. 13 은 이 대입을
      허용하지만 거기에 기대면 12 에서만 깨진다. 런타임 표현은 동일하다. }
    Cells: TArray<string>;
    RowHeight: Integer;

    { 주의: 셀 서식은 <행 인덱스가 아니라 행 객체>에 매단다. 정렬·필터는 FSortMap 만 다시
      만들어 데이터 행 인덱스가 안정적이지만, InsertRow/DeleteRow 는 인덱스를 밀어
      (행, 열) 키 사전으로 들면 서식이 엉뚱한 행에 남는다. 여기 두면 둘 다 저절로 따라온다.
      비어 있으면 길이 0 으로 두어 서식 없는 행이 메모리를 쓰지 않게 한다. }
    Styles: TArray<TGridCellStyle>;

    { 셀에 딸린 바이너리와 디테일 펼침도 같은 까닭으로 여기 둔다 — (행, 열) 번호를 열쇠로 한 사전에 두면
      행을 끼우거나 지울 때 옆 행의 것이 된다. 비어 있으면 길이 0. }
    Blobs: TArray<TBytes>;
    DetailExpanded: Boolean;
  end;

  /// <summary>
  ///   그리드를 직접 순회하는 스트리밍 내보내기 소스.
  ///   전 행을 메모리에 적재(materialize)하지 않고, 보이는 컬럼 인덱스·이름만 스냅샷한 뒤
  ///   행 값은 MoveNext 시점에 그리드에서 직접 읽는다 — gdmVirtual 대용량에서 O(1) 메모리.
  ///   주의: Export 는 동기 호출이므로 소스 수명 동안 그리드 인스턴스가 살아있음을 전제한다.
  /// </summary>
  TGridExportSource = class(TInterfacedObject, IExportSource)
  private
    FColNames: TArray<string>;
    FDataRow: Integer;
    FGrid: TCustomGrid;
    FOptions: TGridExportOptions;
    FRowCache: TArray<string>;
    FRowCached: Boolean;
    { 합계 행은 데이터가 끝난 <b>뒤</b> 한 번 더 나간다 — 그리드에 그런 '행' 이 없기 때문이다. }
    FTotalsDone: Boolean;
    FViewRow: Integer;
    FVisCols: TArray<Integer>;
    { 열마다 필드의 값을 쓰는지(룩업 열은 명칭을 쓴다) }
    FKinds: TArray<TGridValueKind>;
    procedure EnsureRowCache;
    { 지금 가리키는 행이 데이터가 아니면(그룹 머리글·소계) 그 종류. }
    function  CurrentKind: TDisplayRowKind;
    procedure FillGroupHeaderCache;
    procedure FillGroupFooterCache;
    procedure FillTotalsCache;
  public
    constructor Create(AGrid: TCustomGrid);
    function  ColumnCount: Integer;
    function  ColumnName(AIndex: Integer): string;
    function  ColumnType(AIndex: Integer): TExportColType;
    function  IsNull(AIndex: Integer): Boolean;
    function  MoveNext: Boolean;
    procedure Reset;
    function  Value(AIndex: Integer): string;
  end;



{$REGION 'TGridExportSource'}

constructor TGridExportSource.Create(AGrid: TCustomGrid);
begin
  inherited Create;

  FGrid := AGrid;
  FOptions := AGrid.ExportOptions;
  FViewRow := -1;
  FDataRow := -1;
  FRowCached := False;
  FTotalsDone := False;

  { 보이는 컬럼 인덱스·이름만 스냅샷(가벼움) — 행 데이터는 순회 시점에 그리드에서 직접 읽는다 }
  SetLength(FVisCols, AGrid.Columns.Count);
  SetLength(FColNames, AGrid.Columns.Count);
  SetLength(FKinds, AGrid.Columns.Count);
  var LN := 0;
  for var I := 0 to AGrid.Columns.Count - 1 do
  begin
    if not AGrid.IsColumnDisplayed(I) then
    begin
      Continue;
    end;

    FVisCols[LN] := I;
    FColNames[LN] := AGrid.Columns[I].Title;
    FKinds[LN] := if AGrid.Columns[I].LookupList.Count > 0 then gvkText else AGrid.ColumnValueKind(I);
    Inc(LN);
  end;

  SetLength(FVisCols, LN);
  SetLength(FColNames, LN);
  SetLength(FRowCache, LN);
end;

function TGridExportSource.ColumnCount: Integer;
begin
  Result := Length(FVisCols);
end;

function TGridExportSource.ColumnName(AIndex: Integer): string;
begin
  Result := FColNames[AIndex];
end;

function TGridExportSource.ColumnType(AIndex: Integer): TExportColType;
begin
  // 컬럼 타입을 넘겨야 JSON·SQL 이 숫자를 숫자로 쓴다 — 안 넘기면 전부 텍스트라 "id": "1" 이 나온다.
  // 라이터는 값이 정규 숫자 표기일 때만 숫자로 쓰므로('00123' 같은 글자는 글자로 남는다) 넘겨도 안전하다.
  case FKinds[AIndex] of
    gvkDecimal, gvkReal:
      Exit(ectFloat);
    gvkDate:
      Exit(ectDateTime);
  end;

  case FGrid.Columns[FVisCols[AIndex]].ColumnType of
    ctNumber:
      begin
        Result := ectFloat;
      end;
    ctBoolean:
      begin
        Result := ectBoolean;
      end;
  else
    Result := ectText;
  end;
end;

procedure TGridExportSource.EnsureRowCache;
begin
  { 현재 행 값 지연 캐시 — Value/IsNull 이중 호출 시 GetCell 을 행당 1회로 제한 }
  if FRowCached then
  begin
    Exit;
  end;

  { 합계 행은 그리드에 실재하지 않는다 — MoveNext 가 만든 가상 행이다. }
  if FTotalsDone and (FViewRow >= FGrid.GetRowCount) then
  begin
    FillTotalsCache;
    FRowCached := True;
    Exit;
  end;

  case CurrentKind of
    drGroupHeader:
    begin
      FillGroupHeaderCache;
      FRowCached := True;
      Exit;
    end;

    drGroupFooter:
    begin
      FillGroupFooterCache;
      FRowCached := True;
      Exit;
    end;
  end;

  for var C := 0 to High(FVisCols) do
  begin
    { 필드의 값을 그대로 — 보이는 글은 서식에 맞춰 반올림되어 있다 }
    var LCell: TGridCellValue;
    if (FKinds[C] <> gvkText) and FGrid.ReadCellValue(FVisCols[C], FDataRow, LCell) then
    begin
      FRowCache[C] := if LCell.Kind = gvkEmpty then NullMarker else LCell.PlainText;
      Continue;
    end;

    var LValue := FGrid.GetCell(FVisCols[C], FDataRow);
    if LValue <> NullMarker then
    begin
      LValue := FGrid.CellTransferText(FVisCols[C], FDataRow);
    end;

    FRowCache[C] := LValue;
  end;

  FRowCached := True;
end;

procedure TGridExportSource.FillGroupHeaderCache;
begin
  for var C := 0 to High(FVisCols) do
  begin
    FRowCache[C] := '';
  end;

  if Length(FRowCache) = 0 then
  begin
    Exit;
  end;

  { 화면과 같은 글자를 첫 열에 넣는다 — 제목이 있으면 '제목: 값 (개수)'. }
  var LGR := FGrid.GroupRowAt(FViewRow);
  var LTitle := '';
  if (LGR.GroupCol >= 0) and (LGR.GroupCol < FGrid.Columns.Count) then
  begin
    LTitle := FGrid.Columns[LGR.GroupCol].Title;
  end;

  if LTitle <> '' then
  begin
    FRowCache[0] := LTitle + ': ' + LGR.GroupValue + '  (' + IntToStr(LGR.ChildCount) + ')';
  end
  else
  begin
    FRowCache[0] := LGR.GroupValue + '  (' + IntToStr(LGR.ChildCount) + ')';
  end;
end;

procedure TGridExportSource.FillGroupFooterCache;
begin
  var LGR := FGrid.GroupRowAt(FViewRow);
  var LAny := False;

  { 화면이 그리는 것과 함께 세어 둔 것을 읽는다 — 집계를 여기서 다시 세면 두 벌이 된다. }
  for var C := 0 to High(FVisCols) do
  begin
    var LText := '';
    if FGrid.FGroupAggPlain.TryGetValue(LGR.PathKey + #2 + IntToStr(FVisCols[C]), LText) then
    begin
      LAny := True;
    end;

    FRowCache[C] := LText;
  end;

  { 어느 열에도 집계가 없으면 빈 줄이 나간다 — 그 자리에 '소계' 라벨이라도 남긴다
    (화면에서는 왼쪽에 따로 그려지는 글자다). }
  if not LAny and (Length(FRowCache) > 0) then
  begin
    FRowCache[0] := SLangDef('grid.group.subtotal', '소계');
  end;
end;

procedure TGridExportSource.FillTotalsCache;
begin
  for var C := 0 to High(FVisCols) do
  begin
    FRowCache[C] := FGrid.PlainFooterValue(FVisCols[C]);
  end;
end;

function TGridExportSource.IsNull(AIndex: Integer): Boolean;
begin
  EnsureRowCache;
  Result := FRowCache[AIndex] = NullMarker;
end;

function TGridExportSource.CurrentKind: TDisplayRowKind;
begin
  Result := drData;

  if FGrid.IsGrouped and FGrid.IsGroupRow(FViewRow) then
  begin
    Result := FGrid.GroupRowAt(FViewRow).Kind;
  end;
end;

function TGridExportSource.MoveNext: Boolean;
begin
  Inc(FViewRow);

  { 주의: 옵션이 켜진 종류만 통과시킨다 — 그룹 행을 <b>무조건</b> 건너뛰면 화면에서
    묶고 소계까지 본 뒤 내보내도 평평한 목록만 나온다. }
  while FViewRow < FGrid.GetRowCount do
  begin
    case CurrentKind of
      drGroupHeader:
        if geoGroupHeaders in FOptions then
        begin
          Break;
        end;

      drGroupFooter:
        if geoGroupFooters in FOptions then
        begin
          Break;
        end;

      drData:
        { 주의: 디테일 행과 「새 항목」 행도 그룹 행이 아니라 이 갈래로 온다 — 데이터 행이 없으면(MapRow < 0) 건너뛴다.
          그대로 내보내면 펼친 자리마다, 그리고 표 끝에 빈 행이 들어간다. }
        if FGrid.MapRow(FViewRow) >= 0 then
        begin
          Break;
        end;
    else
      { 디테일 행은 컬럼 구성이 아예 다르다 — 같은 표에 섞으면 열이 어긋난다. }
    end;

    Inc(FViewRow);
  end;

  Result := FViewRow < FGrid.GetRowCount;

  if Result then
  begin
    FDataRow := FGrid.MapRow(FViewRow);
    FRowCached := False;
    Exit;
  end;

  { 데이터가 끝났다 — 합계 행을 한 번 더 낸다(그리드에 그런 '행' 이 없어 여기서 만든다). }
  if (geoTotals in FOptions) and not FTotalsDone then
  begin
    FTotalsDone := True;

    { 주의: 어느 열에도 집계 함수가 없으면 <b>내지 않는다</b> — 빈 줄 하나가 붙으면 받는
      쪽에서는 데이터인지 여백인지 알 수 없다. }
    var LHasAny := False;
    for var C := 0 to High(FVisCols) do
    begin
      if FGrid.CalcFooterValue(FVisCols[C]) <> '' then
      begin
        LHasAny := True;
        Break;
      end;
    end;

    if LHasAny then
    begin
      FDataRow := -1;
      FRowCached := False;
      Result := True;
    end;
  end;
end;

procedure TGridExportSource.Reset;
begin
  FViewRow := -1;
  FDataRow := -1;
  FRowCached := False;
  FTotalsDone := False;
end;

function TGridExportSource.Value(AIndex: Integer): string;
begin
  EnsureRowCache;
  { NULL 마커는 원문 노출 대신 빈 문자열 반환 — 라이터는 IsNull 을 먼저 보므로 안전 }
  if FRowCache[AIndex] = NullMarker then
  begin
    Result := '';
  end
  else
  begin
    Result := FRowCache[AIndex];
  end;
end;

{$ENDREGION}

{$REGION 'TIndicator'}

constructor TIndicator.Create(AOwner: TPersistent);
begin
  inherited Create(AOwner);

  FFont := TFont.Create;
  FFont.Name := 'Consolas';
  FFont.Size := 8;
  FFont.OnChange := FontChanged;
  FMode := imNone;
  FNumberInterval := 5;
  FNumberMode := inmAll;
  FSelectAllOnHeaderClick := True;
  FSelectColumnOnHeaderClick := True;
  FWidth := 40;
end;

destructor TIndicator.Destroy;
begin
  FFont.Free;

  inherited;
end;

procedure TIndicator.Assign(ASource: TPersistent);
begin
  if ASource is TIndicator then
  begin
    BeginUpdate;
    try
      FFont.Assign(TIndicator(ASource).Font);
      FMode := TIndicator(ASource).Mode;
      FNumberInterval := TIndicator(ASource).NumberInterval;
      FNumberMode := TIndicator(ASource).NumberMode;
      FWidth := TIndicator(ASource).Width;
    finally
      EndUpdate;
    end;
  end
  else
    inherited;
end;

procedure TIndicator.FontChanged(Sender: TObject);
begin
  Changed;
end;

procedure TIndicator.SetMode(AValue: TIndicatorMode);
begin
  if FMode <> AValue then
  begin
    FMode := AValue;
    Changed;
  end;
end;

procedure TIndicator.SetNumberInterval(AValue: Integer);
begin
  if AValue < 1 then
  begin
    AValue := 1;
  end;

  if FNumberInterval <> AValue then
  begin
    FNumberInterval := AValue;
    Changed;
  end;
end;

procedure TIndicator.SetNumberMode(AValue: TIndicatorNumberMode);
begin
  if FNumberMode <> AValue then
  begin
    FNumberMode := AValue;
    Changed;
  end;
end;

procedure TIndicator.SetWidth(AValue: Integer);
begin
  if AValue < 20 then
  begin
    AValue := 20;
  end;

  if FWidth <> AValue then
  begin
    FWidth := AValue;
    Changed;
  end;
end;


{$ENDREGION}

{$REGION 'TGridGrouping'}
constructor TGridGrouping.Create(AGrid: TCustomGrid);
begin
  inherited Create(AGrid);
  FGrid := AGrid;
end;

function TGridGrouping.GetShowByBox: Boolean;
begin
  Result := FGrid.FShowGroupByBox;
end;

function TGridGrouping.GetShowByBoxCloseButton: Boolean;
begin
  Result := FGrid.FShowGroupByBoxClose;
end;

function TGridGrouping.GetShowMarkers: Boolean;
begin
  Result := FGrid.FShowGroupMarkers;
end;

function TGridGrouping.GetShowSummaries: Boolean;
begin
  Result := FGrid.FShowGroupSummaries;
end;

function TGridGrouping.GetStickyHeaders: Boolean;
begin
  Result := FGrid.FStickyGroupHeaders;
end;

procedure TGridGrouping.SetShowByBox(const AValue: Boolean);
begin
  FGrid.SetShowGroupByBox(AValue);
end;

procedure TGridGrouping.SetShowByBoxCloseButton(const AValue: Boolean);
begin
  // 원 프로퍼티가 세터 없이 필드 직접 write 였으므로 무효화 없이 동작 보존한다.
  FGrid.FShowGroupByBoxClose := AValue;
end;

procedure TGridGrouping.SetShowMarkers(const AValue: Boolean);
begin
  // 원 프로퍼티가 세터 없이 필드 직접 write 였으므로 무효화 없이 동작 보존한다.
  FGrid.FShowGroupMarkers := AValue;
end;

procedure TGridGrouping.SetShowSummaries(const AValue: Boolean);
begin
  FGrid.SetShowGroupSummaries(AValue);
end;

procedure TGridGrouping.SetStickyHeaders(const AValue: Boolean);
begin
  // 원 프로퍼티가 세터 없이 필드 직접 write 였으므로 무효화 없이 동작 보존한다.
  FGrid.FStickyGroupHeaders := AValue;
end;
{$ENDREGION}

{$REGION 'TGridColumn'}
{ TCellLimits }

procedure TCellLimits.Reset;
begin
  FMin := 0;
  FMax := 100;
  FMinGiven := False;
  FMaxGiven := False;
end;

procedure TCellLimits.SetMax(AValue: Double);
begin
  FMax := AValue;
  FMaxGiven := True;
end;

procedure TCellLimits.SetMin(AValue: Double);
begin
  FMin := AValue;
  FMinGiven := True;
end;

procedure TCellLimits.PutInto(var AContext: TInplaceEditContext);
begin
  { 이 라이브러리의 다른 범위처럼 둘이 같으면(0 과 0) 범위가 없다. 최솟값만 100 으로 정한 것은 그것과 다르다. }
  var LNone := FMaxGiven and (FMin = FMax);
  AContext.HasMaxValue := FMaxGiven and not LNone;
  AContext.HasMinValue := FMinGiven and not LNone;
  AContext.MaxValue := FMax;
  AContext.MinValue := FMin;
end;

function TGridColumn.GetEditable: Boolean;
begin
  var Owning := GetGrid;
  Result := Assigned(Owning) and Owning.ColumnEditable(Index);
end;

procedure TGridColumn.SetImeMode(AValue: TImeMode);
begin
  if FImeMode = AValue then
    Exit;
  FImeMode := AValue;
  var Owning := GetGrid;
  if Assigned(Owning) then
    Owning.FollowImeOfCell;
end;

constructor TGridColumn.Create(ACollection: TCollection);
begin
  inherited Create(ACollection);

  FAlignment := taLeftJustify;
  FAutoMerge := amNone;
  FCheckExclusive := False;
  FCheckKeyColumn := -1;
  FCanGroup := True;
  FColumnType := ctText;
  FEditorKind := ekText;
  FImeMode := imDontCare;
  FEditTrigger := etDefault;
  FFilterable := True;
  FSearchable := True;
  FFooterFunction := ffNone;
  FHeaderDiagonal := False;
  FHeaderGroup := '';
  FMinWidth := 30;
  FCellHintMode := chmNone;
  FSubTextColor := clNone;
  FSubTextColumn := -1;
  FSubTextFontDelta := -1;
  FLookupList := TStringList.Create;
  { 주의: Changing 도 건다 — BeginUpdate 는 Changing 만 부르고 Changed 는 EndUpdate 까지 미룬다. }
  TStringList(FLookupList).OnChanging := LookupListChanged;
  TStringList(FLookupList).OnChange := LookupListChanged;
  FLookupIndexCount := -1;
  FPickList := TStringList.Create;
  FReadOnly := False;
  FShowHeaderCheckBox := False;
  FCheckMode := cmEdit;
  FTitleAlignment := gtaAuto;
  FSortable := True;
  FSortOrder := soNone;
  FTitle := '';
  FVisible := True;
  FWidth := 100;
  FButtonCaption := '...';
  FIncrement := 1;
  FLimits.Reset;
end;

destructor TGridColumn.Destroy;
begin
  FLookupList.Free;
  FLookupIndex.Free;
  FPickList.Free;
  FCheckedKeys.Free;

  inherited;
end;

procedure TGridColumn.LookupListChanged(ASender: TObject);
begin
  FLookupIndexCount := -1;
end;

function TGridColumn.LookupIndexMode: string;
begin
  var LCaseSensitive := False;
  if FLookupList is TStringList then
  begin
    LCaseSensitive := TStringList(FLookupList).CaseSensitive;
  end;

  Result := IntToStr(Ord(LCaseSensitive)) + IntToStr(Ord(FLookupList.UseLocale)) + FLookupList.NameValueSeparator;
end;

function TGridColumn.LookupIndexKey(const AName: string): string;
begin
  { IndexOfName 이 쓰는 TStringList.CompareStrings 와 같은 갈래로 접는다. }
  if (FLookupList is TStringList) and TStringList(FLookupList).CaseSensitive then
  begin
    Result := AName;
  end
  else
  if FLookupList.UseLocale then
  begin
    Result := AnsiUpperCase(AName);
  end
  else
  begin
    Result := UpperCase(AName);
  end;
end;

function TGridColumn.FindLookupDisplay(const AValue: string; out ADisplay: string): Boolean;
begin
  ADisplay := '';

  var LMode := LookupIndexMode;
  if (FLookupIndex = nil) or (FLookupIndexCount <> FLookupList.Count) or (FLookupIndexMode <> LMode) then
  begin
    if FLookupIndex = nil then
    begin
      FLookupIndex := TDictionary<string, Integer>.Create;
    end;

    FLookupIndex.Clear;
    var LSep := FLookupList.NameValueSeparator;
    for var I := 0 to FLookupList.Count - 1 do
    begin
      var LItem := FLookupList[I];
      var LPos := AnsiPos(LSep, LItem);
      if LPos = 0 then
      begin
        Continue;
      end;

      var LKey := LookupIndexKey(Copy(LItem, 1, LPos - 1));
      if not FLookupIndex.ContainsKey(LKey) then
      begin
        FLookupIndex.Add(LKey, I);
      end;
    end;

    FLookupIndexCount := FLookupList.Count;
    FLookupIndexMode := LMode;
  end;

  var LIdx := -1;
  Result := FLookupIndex.TryGetValue(LookupIndexKey(AValue), LIdx);
  if Result then
  begin
    ADisplay := FLookupList.ValueFromIndex[LIdx];
  end;
end;

procedure TGridColumn.Assign(ASource: TPersistent);
var
  LSrc: TGridColumn;
begin
  if ASource is TGridColumn then
  begin
    LSrc := TGridColumn(ASource);
    FAlignment := LSrc.FAlignment;
    FAutoMerge := LSrc.FAutoMerge;
    FCheckExclusive := LSrc.FCheckExclusive;
    { 체크된 키는 옮기지 않는다 — 열의 모양이 아니라 그 그리드에서 사용자가 고른 것이다. }
    SetCheckKeyColumn(LSrc.FCheckKeyColumn);
    FCheckOnSpace := LSrc.FCheckOnSpace;
    FCommitOnPick := LSrc.FCommitOnPick;
    FCanGroup := LSrc.FCanGroup;
    FColumnType := LSrc.FColumnType;
    FDisplayFormat := LSrc.FDisplayFormat;
    FEditorKind := LSrc.FEditorKind;
    FEditorName := LSrc.FEditorName;
    FImeMode := LSrc.FImeMode;
    FEditMask := LSrc.FEditMask;
    FEditTrigger := LSrc.FEditTrigger;
    FFilterable := LSrc.FFilterable;
    FSearchable := LSrc.FSearchable;
    FFooterFunction := LSrc.FFooterFunction;
    FFooterText := LSrc.FFooterText;
    FFooterBold := LSrc.FFooterBold;
    FPickList.Assign(LSrc.FPickList);
    FHeaderDiagonal := LSrc.FHeaderDiagonal;
    FHeaderGroup := LSrc.FHeaderGroup;
    FMinWidth := LSrc.FMinWidth;
    FReadOnly := LSrc.FReadOnly;
    FShowHeaderCheckBox := LSrc.FShowHeaderCheckBox;
  FCheckMode := LSrc.FCheckMode;
  FTitleAlignment := LSrc.FTitleAlignment;
    FSortable := LSrc.FSortable;
    FTitle := LSrc.FTitle;
    FVisible := LSrc.FVisible;
    FWidth := LSrc.FWidth;
    FButtonCaption := LSrc.FButtonCaption;
    FIncrement := LSrc.FIncrement;
    FLimits := LSrc.FLimits;

    { 주의: 룩업 설정도 함께 옮긴다 — 빠뜨리면 컬럼을 복사한 그리드에서 코드가 그대로 보인다.
      공급원(LookupCursor·필드명)까지 옮기고 적재 상태는 되돌린다 — 목록은 복사본이
      스스로 다시 읽어야 원본과 수명이 얽히지 않는다. }
    FLookupList.Assign(LSrc.FLookupList);
    FLookupCursor := LSrc.FLookupCursor;
    FLookupKeyField := LSrc.FLookupKeyField;
    FLookupDisplayField := LSrc.FLookupDisplayField;
    FLookupLoaded := False;
    FLookupOwned := False;
    Changed(False);
  end
  else
    inherited;
end;

function TGridColumn.ToEditContext: TInplaceEditContext;
begin
  Result := Default(TInplaceEditContext);

  Result.Alignment := FAlignment;
  Result.ColumnType := FColumnType;
  Result.DisplayFormat := FDisplayFormat;
  Result.EditMask := FEditMask;
  Result.EditorKind := KindOfEditor(FEditorName, FEditorKind);
  Result.EditorName := FEditorName;
  Result.CommitOnPick := FCommitOnPick;
  Result.Increment := FIncrement;
  Result.LookupList := FLookupList;
  FLimits.PutInto(Result);
  Result.PickList := FPickList;
end;

function TGridColumn.GetMaxValue: Double;
begin
  Result := FLimits.Max;
end;

function TGridColumn.GetMinValue: Double;
begin
  Result := FLimits.Min;
end;

function TGridColumn.IsMaxValueStored: Boolean;
begin
  Result := FLimits.MaxGiven;
end;

function TGridColumn.IsMinValueStored: Boolean;
begin
  Result := FLimits.MinGiven;
end;

procedure TGridColumn.SetMaxValue(AValue: Double);
begin
  FLimits.Max := AValue;
end;

procedure TGridColumn.SetMinValue(AValue: Double);
begin
  FLimits.Min := AValue;
end;

function TGridColumn.GetDisplayName: string;
begin
  if FTitle <> '' then
    Result := FTitle
  else
    Result := inherited GetDisplayName;
end;

procedure TGridColumn.SetIndex(AValue: Integer);
begin
  { 주의: 열의 자리를 바꾸는 길은 MoveColumn 하나여야 한다. Columns.Insert 나 Index 대입으로 자리만 바꾸면 셀 값·정렬·
    필터·그룹·변경 추적이 옛 번호에 남아 옆 열의 것이 된다. 여기로 온 자리 바꿈을 MoveColumn 으로 돌려보낸다
    (MoveColumn 이 마지막에 다시 이리로 오므로 그때는 그대로 지나간다). }
  var LGrid := GetGrid;
  if (LGrid <> nil) and not LGrid.FMovingColumn and (Index >= 0) and (AValue <> Index) and
     (AValue >= 0) and (AValue < Collection.Count) and
     not (csLoading in LGrid.ComponentState) and not (csDestroying in LGrid.ComponentState) then
  begin
    LGrid.MoveColumn(Index, AValue);

    Exit;
  end;

  inherited SetIndex(AValue);
end;

function TGridColumn.GetGrid: TCustomGrid;
begin
  if (Collection <> nil) and (Collection is TGridColumns) then
    Result := TCustomGrid(TOwnedCollection(Collection).Owner)
  else
    Result := nil;
end;

procedure TGridColumn.SetAlignment(AValue: TAlignment);
begin
  if FAlignment <> AValue then
  begin
    FAlignment := AValue;
    Changed(False);
  end;
end;

procedure TGridColumn.SetSubTextColor(AValue: TColor);
begin
  if FSubTextColor <> AValue then
  begin
    FSubTextColor := AValue;
    Changed(False);
  end;
end;

procedure TGridColumn.SetSubTextColumn(AValue: Integer);
begin
  if AValue < -1 then
  begin
    AValue := -1;
  end;

  if FSubTextColumn <> AValue then
  begin
    FSubTextColumn := AValue;

    { 행 높이 기본값이 두 줄 여부에 달려 있다 — 컬렉션에 구조 변경으로 알린다. }
    Changed(True);
  end;
end;

procedure TGridColumn.SetCheckKeyColumn(AValue: Integer);
begin
  if AValue < -1 then
  begin
    AValue := -1;
  end;

  if FCheckKeyColumn = AValue then
  begin
    Exit;
  end;

  FCheckKeyColumn := AValue;

  var LGrid := Grid;
  if Assigned(LGrid) then
  begin
    { 주의: 셀을 읽는 길목(GetCell)이 이 표시 하나로 갈린다 — 키로 기억하는 열이 없는 그리드는 한 번의 비교만 치른다.
      도로 끄지는 않는다(열마다 다시 확인하므로 틀린 답은 없다). }
    if AValue >= 0 then
    begin
      LGrid.FHasKeyedChecks := True;
    end;

    CheckedKeysChanged;
  end;
end;

function TGridColumn.StoreKeyCheck(const AKey: string; AChecked: Boolean): Boolean;
begin
  Result := False;

  if AKey = '' then
  begin
    Exit;
  end;

  if AChecked then
  begin
    if FCheckedKeys = nil then
    begin
      FCheckedKeys := TDictionary<string, Boolean>.Create;
    end;

    if not FCheckedKeys.ContainsKey(AKey) then
    begin
      FCheckedKeys.Add(AKey, True);
      Result := True;
    end;
  end
  else
  if Assigned(FCheckedKeys) and FCheckedKeys.ContainsKey(AKey) then
  begin
    FCheckedKeys.Remove(AKey);
    Result := True;
  end;
end;

procedure TGridColumn.CheckedKeysChanged;
begin
  var LGrid := Grid;
  if Assigned(LGrid) then
  begin
    LGrid.DataChanged;
    LGrid.Invalidate;
  end;
end;

function TGridColumn.GetKeyChecked(const AKey: string): Boolean;
begin
  Result := Assigned(FCheckedKeys) and FCheckedKeys.ContainsKey(AKey);
end;

procedure TGridColumn.SetKeyChecked(const AKey: string; AValue: Boolean);
begin
  if StoreKeyCheck(AKey, AValue) then
  begin
    CheckedKeysChanged;
  end;
end;

function TGridColumn.CheckedKeys: TArray<string>;
begin
  Result := nil;

  var LGrid := Grid;
  var LKeyCol: Integer;
  if (FCheckedKeys = nil) or (FCheckedKeys.Count = 0) or (LGrid = nil) or
     not LGrid.KeyedCheckColumn(Index, LKeyCol) then
  begin
    Exit;
  end;

  { 같은 키의 행이 둘이어도 키는 한 번만 낸다. }
  var LSeen := TDictionary<string, Boolean>.Create;
  try
    var LFound := TList<string>.Create;
    try
      for var I := 0 to LGrid.DataRowCount - 1 do
      begin
        var LKey := LGrid.GetCell(LKeyCol, I);
        if (LKey <> '') and FCheckedKeys.ContainsKey(LKey) and not LSeen.ContainsKey(LKey) then
        begin
          LSeen.Add(LKey, True);
          LFound.Add(LKey);
        end;
      end;

      Result := LFound.ToArray;
    finally
      LFound.Free;
    end;
  finally
    LSeen.Free;
  end;
end;

procedure TGridColumn.SetCheckedKeys(const AKeys: TArray<string>);
begin
  if Assigned(FCheckedKeys) then
  begin
    FCheckedKeys.Clear;
  end;

  for var I := 0 to High(AKeys) do
  begin
    StoreKeyCheck(AKeys[I], True);
  end;

  CheckedKeysChanged;
end;

procedure TGridColumn.ClearCheckedKeys;
begin
  if Assigned(FCheckedKeys) and (FCheckedKeys.Count > 0) then
  begin
    FCheckedKeys.Clear;
    CheckedKeysChanged;
  end;
end;

procedure TGridColumn.ForgetAbsentCheckedKeys;
begin
  if (FCheckedKeys = nil) or (FCheckedKeys.Count = 0) then
  begin
    Exit;
  end;

  { 지금 있는 것만 남기면 된다 — CheckedKeys 가 바로 그 목록이다. }
  var LPresent := CheckedKeys;
  if Length(LPresent) = FCheckedKeys.Count then
  begin
    Exit;
  end;

  FCheckedKeys.Clear;
  for var I := 0 to High(LPresent) do
  begin
    FCheckedKeys.Add(LPresent[I], True);
  end;

  CheckedKeysChanged;
end;

procedure TGridColumn.SetSubTextFontDelta(AValue: Integer);
begin
  if FSubTextFontDelta <> AValue then
  begin
    FSubTextFontDelta := AValue;
    Changed(False);
  end;
end;

procedure TGridColumn.SetLookupList(AValue: TStrings);
begin
  FLookupList.Assign(AValue);
  { 앱이 목록을 갈아 끼웠다 — 다음 조회에서 공급원 판정을 다시 한다.
    주의: 여기서 InvalidateLookup 을 부르면 방금 대입한 목록을 지울 수 있다
    (직전이 우리 소유였다면). 그래서 플래그만 내린다. }
  FLookupLoaded := False;
  FLookupOwned := False;
end;

procedure TGridColumn.SetLookupCursor(const AValue: IDataCursor);
begin
  if FLookupCursor = AValue then
  begin
    Exit;
  end;

  FLookupCursor := AValue;
  InvalidateLookup;
end;

procedure TGridColumn.SetLookupDisplayField(const AValue: string);
begin
  if FLookupDisplayField = AValue then
  begin
    Exit;
  end;

  FLookupDisplayField := AValue;
  InvalidateLookup;
end;

procedure TGridColumn.SetLookupKeyField(const AValue: string);
begin
  if FLookupKeyField = AValue then
  begin
    Exit;
  end;

  FLookupKeyField := AValue;
  InvalidateLookup;
end;

procedure TGridColumn.InvalidateLookup;
begin
  { 주의: 우리가 채운 목록만 지운다 — 앱이 손수 넣은 것을 컴포넌트가 버리면 안 된다. }
  if FLookupOwned and Assigned(FLookupList) then
  begin
    FLookupList.Clear;
  end;

  FLookupLoaded := False;
  FLookupOwned := False;

  { 주의: 이웃 setter 와 같이 컬렉션에 알린다 — 이것이 없으면 커서를 물려도 화면은 다음 우연한
    리페인트까지 옛 값을 보인다. }
  Changed(False);
end;

procedure TGridColumn.SetLookupLoaded(AOwned: Boolean);
begin
  FLookupLoaded := True;
  FLookupOwned := AOwned;
end;

procedure TGridColumn.SetPickList(AValue: TStrings);
begin
  FPickList.Assign(AValue);
end;

procedure TGridColumn.SetColumnType(AValue: TColumnType);
begin
  if FColumnType <> AValue then
  begin
    FColumnType := AValue;

    { 타입에 따라 정렬 자동 설정 }
    case AValue of
      ctNumber:
        FAlignment := taRightJustify;
      ctDate:
        FAlignment := taCenter;
      ctBoolean:
        FAlignment := taCenter;
    else
      FAlignment := taLeftJustify;
    end;

    Changed(False);
  end;
end;

procedure TGridColumn.SetDataField(const AValue: string);
begin
  if FDataField = AValue then
  begin
    Exit;
  end;

  FDataField := AValue;
  Changed(False);
end;

{ 푸터 글·굵기는 배치를 바꾸지 않는다: 다시 그리기만 한다(집계 캐시와도 무관) }
procedure TGridColumn.SetFooterText(const AValue: string);
begin
  if FFooterText <> AValue then
  begin
    FFooterText := AValue;
    var LGrid := GetGrid;
    if Assigned(LGrid) then
    begin
      LGrid.Invalidate;
    end;
  end;
end;

procedure TGridColumn.SetFooterBold(AValue: Boolean);
begin
  if FFooterBold <> AValue then
  begin
    FFooterBold := AValue;
    var LGrid := GetGrid;
    if Assigned(LGrid) then
    begin
      LGrid.Invalidate;
    end;
  end;
end;

procedure TGridColumn.SetDisplayFormat(const AValue: string);
begin
  if FDisplayFormat <> AValue then
  begin
    FDisplayFormat := AValue;
    // 합계의 글도 이 서식이다.
    Changed(False);
  end;
end;

procedure TGridColumn.SetFooterFunction(AValue: TFooterFunction);
begin
  if FFooterFunction <> AValue then
  begin
    FFooterFunction := AValue;
    Changed(False);
  end;
end;

procedure TGridColumn.SetAutoMerge(AValue: TGridAutoMerge);
begin
  if FAutoMerge <> AValue then
  begin
    FAutoMerge := AValue;
    Changed(False);
  end;
end;

procedure TGridColumn.SetHeaderGroup(const AValue: string);
begin
  if FHeaderGroup <> AValue then
  begin
    FHeaderGroup := AValue;
    Changed(False);
  end;
end;

procedure TGridColumn.SetTitle(const AValue: string);
begin
  if FTitle <> AValue then
  begin
    FTitle := AValue;
    Changed(False);
  end;
end;

procedure TGridColumn.SetVisible(AValue: Boolean);
begin
  if FVisible <> AValue then
  begin
    FVisible := AValue;
    Changed(False);
  end;
end;

procedure TGridColumn.SetWidth(AValue: Integer);
begin
  if AValue < FMinWidth then
    AValue := FMinWidth;

  if FWidth <> AValue then
  begin
    FWidth := AValue;
    Changed(False);
  end;
end;

{$ENDREGION}

{$REGION 'TGridColumns'}

constructor TGridColumns.Create(AOwner: TCustomGrid; AColumnClass: TGridColumnClass);
begin
  if AColumnClass = nil then
  begin
    AColumnClass := TGridColumn;
  end;

  inherited Create(AOwner, AColumnClass);
end;

function TGridColumns.Add: TGridColumn;
begin
  Result := TGridColumn(inherited Add);
end;

function TGridColumns.AddColumn(const ATitle: string; AWidth: Integer): TGridColumn;
begin
  Result := Add;
  Result.FTitle := ATitle;
  Result.FWidth := AWidth;
end;

function TGridColumns.AddColumn(const ATitle: string; AColumnType: TColumnType; AWidth: Integer): TGridColumn;
begin
  Result := Add;
  Result.FTitle := ATitle;
  Result.FWidth := AWidth;
  Result.ColumnType := AColumnType;
end;

function TGridColumns.GetItem(AIndex: Integer): TGridColumn;
begin
  Result := TGridColumn(inherited Items[AIndex]);
end;

procedure TGridColumns.SetItem(AIndex: Integer; AValue: TGridColumn);
begin
  inherited Items[AIndex] := AValue;
end;

procedure TGridColumns.Notify(AItem: TCollectionItem; AAction: TCollectionNotification);
begin
  inherited Notify(AItem, AAction);

  var LGrid := TCustomGrid(Owner);
  if (LGrid <> nil) and (AItem is TGridColumn) then
  begin
    LGrid.ColumnNotify(TGridColumn(AItem), AAction);
  end;
end;

procedure TGridColumns.Update(AItem: TCollectionItem);
var
  LGrid: TCustomGrid;
begin
  LGrid := TCustomGrid(Owner);
  if LGrid <> nil then
  begin
    { 주의: 컬럼 폭·표시·순서가 바뀌면 배치 슬롯이 낡는다. 집계 대상(FooterFunction)도 여기로 온다. }
    LGrid.InvalidateCellSlots;
    LGrid.DataChanged;

    { 주의: 디테일 컬럼이 0→N 이 되는 순간 HasDetails 가 켜져 행 매핑이 표시 행으로 넘어간다 —
      아직 만들어지지 않았으면 여기서 만든다(앱이 이벤트를 먼저 붙이고 컬럼을 나중에 더하는
      순서도 있다). 비어 있을 때만 보므로 컬럼 폭 드래그마다 재빌드하지는 않는다. }
    if LGrid.UseDisplayRows and (LGrid.FDisplayRows.Count = 0) then
    begin
      LGrid.RebuildRows;
    end;

    LGrid.UpdateMetrics;
    LGrid.UpdateScrollBars;
    LGrid.Invalidate;
  end;
end;

{$ENDREGION}

{$REGION 'TGridRowList'}
constructor TGridRowList.Create;
begin
  FCounts := TDictionary<Integer, Integer>.Create;
  inherited Create;
end;

destructor TGridRowList.Destroy;
begin
  // 주의: inherited 가 Clear 하며 Notify 를 부르므로 개수표는 그 뒤에 푼다.
  inherited;
  FCounts.Free;
end;

function TGridRowList.Contains(const AValue: Integer): Boolean;
begin
  Result := FCounts.ContainsKey(AValue);
end;

procedure TGridRowList.Notify(const AItem: Integer; AAction: TCollectionNotification);
begin
  inherited;

  case AAction of
    cnAdded:
      begin
        var LCount := 0;
        FCounts.TryGetValue(AItem, LCount);
        FCounts.AddOrSetValue(AItem, LCount + 1);
      end;

    cnRemoved,
    cnExtracted:
      begin
        var LCount := 0;
        if FCounts.TryGetValue(AItem, LCount) then
        begin
          if LCount <= 1 then
          begin
            FCounts.Remove(AItem);
          end
          else
          begin
            FCounts[AItem] := LCount - 1;
          end;
        end;
      end;
  end;
end;
{$ENDREGION}
{$REGION 'TCustomGrid'}

function TCustomGrid.IsDefaultColor(AValue: TColor): Boolean;
begin
  Result := inherited IsDefaultColor(AValue) or (AValue = clWindow);
end;

procedure TCustomGrid.ColorApplied;
begin
  inherited;
  if FThemeColorsKnown then
  begin
    InitThemeColors(FTheme);
  end;
end;

procedure TCustomGrid.FontApplied;
begin
  inherited;
  { 폼에서 받은 글꼴색은 셀의 글자색이다. 폼의 글꼴이 도로 비면 테마의 것으로 돌아간다 }
  if FThemeColorsKnown and (FontIsTaken or FHasFormText) then
  begin
    InitThemeColors(FTheme);
  end;
end;

function TCustomGrid.PaintsChosenColor: Boolean;
begin
  Result := True;
end;

constructor TCustomGrid.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);

  ControlStyle := ControlStyle + [csOpaque, csDoubleClicks];
  TabStop := True;
  Width := 400;
  Height := 300;

  FAutoFitMaxWidth := DefaultAutoFitMaxWidth;
  FAutoFitPadding := AUTOFIT_PAD_96;
  FCol := 0;
  FColumns := TGridColumns.Create(Self, ColumnClass);
  FDetailColumns := TGridColumns.Create(Self);
  FDetailIndent := 24;      // 96DPI 논리값
  FDetailRowHeight := 0;    // 0 = 마스터 행 높이와 동일
  FShowDetailHeader := True;
  FStyleRules := TGridStyleRules.Create(Self);
  FRuleStatsCache := TDictionary<Integer, TRuleStats>.Create;
  FFooterCache := TDictionary<Integer, TPair<string, Integer>>.Create;
  FFooterCacheRows := -1;
  FHeaderCheckCache := TDictionary<Integer, Integer>.Create;
  FHeaderCheckRows := -1;
  FGroupChildCounts := TDictionary<string, Integer>.Create;
  FRuleStatsRows := -1;
  FDataMode := gdmInternal;
  FDefaultColWidth := 100;
  FAlternateRowInterval := 1;
  FAlternateEmptyRows := True;
  FDefaultRowHeight := 24;
  FDraggingCol := -1;
  FDragInsertPos := -1;
  FDragX := 0;
  FDragY := 0;
  FHoverBtnCol := -1;
  FHoverBtnRow := -1;
  FHoverRow := -1;
  FPressBtnCol := -1;
  FPressBtnRow := -1;
  FEditing := False;
  FEditCol := -1;
  FEditRow := -1;
  FEditDataRow := -1;
  FFixedCols := 0;
  FFixedColsRight := 0;
  FCachedFixedRightStart := 0;
  FCachedFixedRightWidth := 0;
  FFooterHeight := 28;   { 값 상자와 그 위아래 여백이 들어가게 본문 행보다 조금 높다 }
  FHeaderClickCol := -1;
  FHeaderHeight := HEADER_HEIGHT;
  FHintRow := -1;
  ShowHint := True;
  ParentShowHint := False;
  FHoverHeaderCol := -1;
  FIndicator := TIndicator.Create(Self);
  FIndicator.OnChanged := IndicatorChanged;
  FMerges := TList<TMergeRange>.Create;
  FAutoMerges := TList<TMergeRange>.Create;
  FNullStyle := nsHighlight;
  FOptions := [goColResize, goAlternateRows, goGridLines, goIndicator, goRowPointer];
  FRowResizable := True;
  FResizing := False;
  FRowResizing := False;
  FSelectionMode := smCell;
  FShowFooter := False;
  FShowFooterFunction := False;
  FRowMoveFrom := -1;
  FRowMoveTo := -1;
  FShowEmptyText := True;
  FShowHeader := True;
  FFindHighlightColor := clRed;
  FRow := 0;
  FRows := TObjectList<TObject>.Create(True);
  FScrollLeft := 0;
  { 터치 끌기 스크롤은 기본으로 켠다 — 없던 동작이 생기는 것이라 기존 앱을 깨지 않는다. }
  FTouchScroll := True;
  { 주의: 기본은 영역 예약이다. 오버레이는 폭·높이를 아끼는 대신 그 자리의 콘텐츠를 가리는데,
    편집 가능한 그리드에서는 마지막 행을 편집할 때 가로바가 덮는 화면이 흔하다. }
  FHScrollBarStyle := sbsAuto;
  FVScrollBarStyle := sbsAuto;
  FSelection := TGridSelection.Create;
  FUndo := TGridUndoStack.Create;
  FUndoBatch := TList<TGridCellEdit>.Create;
  FUndoBatchSteps := TList<TGridUndoEntry>.Create;
  FUndoEnabled := True;
  FSelectedRows := TGridRowList.Create;
  FSortKeys := TList<TSortKey>.Create;
  FSortMap := TList<Integer>.Create;
  FFilters := TObjectDictionary<Integer, TColumnFilter>.Create([doOwnsValues]);
  FFilterExprs := TDictionary<Integer, string>.Create;
  FFilterEditCol := -1;
  { 루트는 항상 그룹이다 — 자식이 없으면 "필터 없음". }
  FFilterTree := TFilterNode.Create(fnkGroup);
  FFilteredMap := TList<Integer>.Create;
  FGroupColumns := TList<Integer>.Create;
  FDisplayRows := TList<TDisplayRow>.Create;
  FCollapsedGroups := TDictionary<string, Boolean>.Create;
  FGroupAggCache := TDictionary<string, string>.Create;
  FGroupAggPlain := TDictionary<string, string>.Create;
  FShowGroupSummaries := True;
  FStickyGroupHeaders := False;
  FShowGroupMarkers := True;
  FShowGroupByBoxClose := False;
  FGroupByCloseHover := False;
  FGrouping := TGridGrouping.Create(Self);
  FCustomMenuItems := TGridMenuItems.Create(Self, TGridMenuItem);
  FDefaultPopupMenus := True;
  FImageCache := TDictionary<string, ID2D1Bitmap>.Create;
  FImageCacheGen := 0;
  FCellBlobs := TDictionary<Int64, TBytes>.Create;
  // 전역 SC 테마에 맞춰 초기화한다. 테마 미초기화 시 IsDarkTheme 는 Light 로
  // 보므로(Vcl.Themes 규약), 다른 SC 컨트롤과 달리 그리드만 다크로 뜨던 문제를 막는다.
  if IsDarkTheme then
    FTheme := gtDark
  else
    FTheme := gtLight;

  FTopRow := 0;
  FUpdateCount := 0;
  FVisibleRowCount := 0;
  FVirtualRowCount := 0;

  CreateInplaceEditors;

  InitThemeColors(FTheme);
end;

{$REGION 'TGridEditors'}

class constructor TGridEditors.Create;
begin
  { a unit that registers may be initialized before this one }
  if FItems = nil then
    FItems := TDictionary<string, TGridEditorFactory>.Create;
end;

class destructor TGridEditors.Destroy;
begin
  FreeAndNil(FItems);
end;

class procedure TGridEditors.Register(const AName: string; const AFactory: TGridEditorFactory);
begin
  if (Trim(AName) = '') or not Assigned(AFactory) then
  begin
    Exit;
  end;

  if FItems = nil then
    FItems := TDictionary<string, TGridEditorFactory>.Create;
  if not FItems.ContainsKey(LowerCase(Trim(AName))) then
    FNames := FNames + [Trim(AName)];
  FItems.AddOrSetValue(LowerCase(Trim(AName)), AFactory);
end;

class procedure TGridEditors.Unregister(const AName: string);
begin
  if FItems = nil then
    Exit;
  FItems.Remove(LowerCase(Trim(AName)));
  var Left: TArray<string> := nil;
  for var One in FNames do
    if not SameText(One, Trim(AName)) then
      Left := Left + [One];
  FNames := Left;
end;

class function TGridEditors.Find(const AName: string; out AFactory: TGridEditorFactory): Boolean;
begin
  AFactory := nil;
  Result := Assigned(FItems) and FItems.TryGetValue(LowerCase(Trim(AName)), AFactory);
end;

class function TGridEditors.Names: TArray<string>;
begin
  Result := Copy(FNames);
end;

const
  { the controls the grid's own editors are }
  OWN_EDITORS: array[0..6] of record
    Name: string;
    Kind: TEditorKind;
  end = ((Name: 'TEdit'; Kind: ekText), (Name: 'TMaskEdit'; Kind: ekText), (Name: 'TMemo'; Kind: ekMemo),
    (Name: 'TComboBox'; Kind: ekCombo), (Name: 'TCheckBox'; Kind: ekCheckBox), (Name: 'TSpinEdit'; Kind: ekSpin),
    (Name: 'TDateTimePicker'; Kind: ekDate));

{ The grid's own editor a class name stands for; False: another control, or no name. }
function FindOwnEditor(const AName: string; out AKind: TEditorKind): Boolean;
begin
  for var I := Low(OWN_EDITORS) to High(OWN_EDITORS) do
    if SameText(OWN_EDITORS[I].Name, Trim(AName)) then
    begin
      AKind := OWN_EDITORS[I].Kind;
      Exit(True);
    end;
  Result := False;
end;

function KindOfEditor(const AName: string; AKind: TEditorKind): TEditorKind;
begin
  { a combo box that only picks is a TComboBox too }
  if not FindOwnEditor(AName, Result) or ((Result = ekCombo) and (AKind = ekDropDown)) then
    Result := AKind;
end;

function GridEditorNames: TArray<string>;
begin
  var Found := autofree TStringList.Create;
  Found.Sorted := True;
  Found.Duplicates := dupIgnore;
  for var I := Low(OWN_EDITORS) to High(OWN_EDITORS) do
    Found.Add(OWN_EDITORS[I].Name);
  for var One in CellEditClassNames do
    Found.Add(One);
  for var One in TGridEditors.Names do
    { the short names from before class names worked }
    if not MatchText(One, ['color', 'font', 'fontsize', 'number']) then
      Found.Add(One);
  Result := Found.ToStringArray;
end;

{ The control that edits: the editor itself, or the one it holds. nil for nil. }
function ControlOfEditor(const AEditor: IGridInplaceEditor): TObject;
begin
  var Holder: IGridEditorControl;
  if Supports(AEditor, IGridEditorControl, Holder) then
    Result := Holder.EditorControl
  else
    Result := AEditor as TObject;
end;

{$ENDREGION}

{ Puts a cell editor's control in the grid, hidden, to be left by the keys and with the focus }
procedure TCustomGrid.WireControl(AControl: TControl);
begin
  if AControl is TCustomEdit then
  begin
    var LEdit := TCustomEdit(AControl);
    LEdit.Parent := Self;
    LEdit.Visible := False;
    LEdit.Standalone := False;      // 테두리 없음 + 사각 + 좁은 패딩(embedded)
    LEdit.ShowClearButton := False; // 셀에서 X 버튼 숨김
    LEdit.OnExit := EditorExit;
    LEdit.OnKeyDown := EditorKeyDown;
    LEdit.OnKeyPress := TellEditorChar;

    { 주의: Enter·Esc 를 편집기가 직접 받게 한다. 맡겨 두지 않으면 폼의 대화상자 키 처리가 먼저 가져가 편집기의
      키 처리(EditorKeyDown)에 닿지 않는다 — Enter 는 그리드의 CM_DIALOGKEY 가 삼켜 편집이 확정되지 않고,
      Esc 는 대화상자를 닫는다. Tab 은 편집을 열 때 그리드의 설정에 맞춰 정한다(ShowEditor). }
    LEdit.SpecialKeys := [eskReturn, eskEscape];
  end
  else
  begin
    AControl.Visible := False;
    AControl.Parent := Self;
    TEditorPeek(AControl).OnExit := EditorExit;
    TEditorPeek(AControl).OnKeyDown := ControlEditorKeyDown;
  end;
  AControl.ControlStyle := AControl.ControlStyle + [csNoDesignVisible];
end;

{ An edit box and a memo have an ImeMode of their own, over the inherited one }
procedure MakeImeMode(AControl: TObject; AMode: TImeMode);
begin
  if AControl is TCustomEdit then
    TCustomEdit(AControl).ImeMode := AMode
  else if AControl is TCustomMemo then
    TCustomMemo(AControl).ImeMode := AMode
  else if AControl is TCustomWinControl then
    TEditorPeek(AControl).ImeMode := AMode;
end;

{ One editor serves all its columns. The state the grid made for the cell stays: made again, it would undo the switch the
  user made before the first letter. }
procedure TCustomGrid.SetImeOfEditor(AEditor: TObject);
begin
  PutBackImeOfEditor;
  var IsOwn := NamedEditor(FCol) = '';
  if not (AEditor is TCustomWinControl) or not (IsOwn or TCustomWinControl(AEditor).TakesComposedText) then
    Exit;
  var Mode := ImeModeOfCell;
  MakeImeMode(AEditor, if (Mode <> imDisable) and (Mode = FImeOfCell) then imDontCare else Mode);
  if not IsOwn and (Mode = imDisable) then
    FImeOffEditor := AEditor;
end;

{ Left off, the control would say it takes no text, for its other columns too }
procedure TCustomGrid.PutBackImeOfEditor;
begin
  var Editor := FImeOffEditor;
  FImeOffEditor := nil;
  if Assigned(Editor) then
    MakeImeMode(Editor, imDontCare);
end;

{ The arrows, and Enter in a memo, are the control's own. }
procedure TCustomGrid.ControlEditorKeyDown(Sender: TObject; var Key: Word; Shift: TShiftState);
begin
  if Sender is TCustomMemo then
    MemoEditorKeyDown(Sender, Key, Shift)
  else if not (Key in [VK_UP, VK_DOWN]) then
    EditorKeyDown(Sender, Key, Shift);
end;

procedure TCustomGrid.CreateInplaceEditors;
begin
  for var LKind := Low(TEditorKind) to High(TEditorKind) do
  begin
    FInplaceEditors[LKind] := nil;
  end;

  if FNamedEditors = nil then
  begin
    FNamedEditors := TDictionary<string, IGridInplaceEditor>.Create;
  end
  else
  begin
    FNamedEditors.Clear;
  end;

  { 텍스트 }
  var LText := TGridTextEdit.Create(Self);
  WireControl(LText);
  LText.OnKeyPress := EditorKeyPress;   // ctNumber 숫자 필터
  FInplaceEditors[ekText] := LText;

  { 스핀 }
  var LSpin := TGridSpinInplaceEdit.Create(Self);
  WireControl(LSpin);
  FInplaceEditors[ekSpin] := LSpin;

  { 콤보(자유입력) }
  var LCombo := TGridComboInplaceEdit.Create(Self);
  WireControl(LCombo);
  LCombo.SelectionOnly := False;
  { 거르기는 <b>직접 친 글자</b>에만 걸린다(콤보의 DoChange) — 펼쳐서 열 때는 기존 값이 있어도 전체 목록이다. }
  LCombo.AutoFilter := True;
  FInplaceEditors[ekCombo] := LCombo;

  { 드롭다운(선택 전용) }
  var LDrop := TGridComboInplaceEdit.Create(Self);
  WireControl(LDrop);
  LDrop.SelectionOnly := True;
  LDrop.AutoFilter := False;    // 선택 전용에서 기존값 일치 시 그 항목만 남아 변경 불가 → 필터 비활성
  FInplaceEditors[ekDropDown] := LDrop;

  { 날짜 }
  var LDate := TGridDateInplaceEdit.Create(Self);
  LDate.Parent := Self;
  LDate.Visible := False;
  LDate.ShowBorder := False;
  LDate.ShowSpinButtons := False;
  LDate.OnExit := EditorExit;
  LDate.OnKeyDown := EditorKeyDown;
  FInplaceEditors[ekDate] := LDate;

  { 메모(셀 아래 팝업 — 테두리 유지) }
  var LMemo := TGridMemoInplaceEdit.Create(Self);
  LMemo.Parent := Self;
  LMemo.Visible := False;
  LMemo.ScrollBars := ssBoth;
  LMemo.OnExit := EditorExit;
  LMemo.OnKeyDown := MemoEditorKeyDown;
  LMemo.OnKeyPress := TellEditorChar;
  FInplaceEditors[ekMemo] := LMemo;

  { 주의: 디자인 화면에서는 Visible = False 여도 컨트롤이 보인다(VCL 은 csNoDesignVisible 이 없으면 숨김을 무시한다) —
    칸 편집기는 셀을 편집할 때만 쓰는 부품이라 폼 디자이너에 빈 상자·▾ 로 드러나지 않게 한다. }
  for var LKind := Low(TEditorKind) to High(TEditorKind) do
  begin
    if Assigned(FInplaceEditors[LKind]) and ((FInplaceEditors[LKind] as TObject) is TControl) then
    begin
      var LCtl := TControl(FInplaceEditors[LKind] as TObject);
      LCtl.ControlStyle := LCtl.ControlStyle + [csNoDesignVisible];
    end;
  end;
end;

destructor TCustomGrid.Destroy;
begin
  TCrashReport.Breadcrumb('Grid.Destroy begin rows=' + IntToStr(FRows.Count));
  FOnScrollEnd := nil;
  FreeAndNil(FGrouping);
  FIndicator.Free;
  StopAutoScrollTimer;
  StopLoadingTimer;
  FChangeTracker.Free;
  FMerges.Free;
  FAutoMerges.Free;
  FSelection.Free;
  FUndoBatchSteps.Free;
  FUndoBatch.Free;
  FUndo.Free;
  FSortKeys.Free;
  FSortMap.Free;
  FFilteredMap.Free;
  FFilters.Free;
  FFilterExprs.Free;
  FreeAndNil(FFilterTree);
  FGroupColumns.Free;
  FDisplayRows.Free;
  FCollapsedGroups.Free;
  FGroupAggCache.Free;
  FGroupAggPlain.Free;
  FCustomMenuItems.Free;
  FImageCache.Free;
  FCellBlobs.Free;
  FGroupMarkerHint.Free;
  FSelectedRows.Free;
  FRows.Free;
  FColumns.Free;
  FDetailColumns.Free;
  FStyleRules.Free;
  FRuleStatsCache.Free;
  FFooterCache.Free;
  FreeAndNil(FHeaderCheckCache);
  FreeAndNil(FGroupChildCounts);
  FActiveEditor := nil;
  for var LKind := Low(TEditorKind) to High(TEditorKind) do
  begin
    FInplaceEditors[LKind] := nil;
  end;
  { 인터페이스 참조만 끊는다 — 편집기 컨트롤 자체는 Owner(=이 그리드)가 해제한다. }
  FreeAndNil(FNamedEditors);
  TCrashReport.Breadcrumb('Grid.Destroy calling inherited');
  inherited;
end;

procedure TCustomGrid.CloseEdit(AAccept: Boolean);
begin
  HideEditor(AAccept);
end;

procedure TCustomGrid.SetEditorMode(AValue: Boolean);
begin
  if AValue = FEditing then
    Exit;

  if AValue then
    ShowEditor
  else
    HideEditor(True);
end;

procedure TCustomGrid.AutoFitColumn(AColIndex: Integer);
var
  LMaxW, LW, LRowCount: Integer;
begin
  if (AColIndex < 0) or (AColIndex >= FColumns.Count) then
    Exit;

  { 헤더 타이틀 너비 — 정렬/필터 버튼이 호버 시 나타날 영역까지 감안해야
    헤더 텍스트가 아이콘에 가려지지 않는다. }
  var LHeaderW := MeasureTextWidth(FColumns[AColIndex].Title);
  if FColumns[AColIndex].Sortable and (goSorting in FOptions) then
    Inc(LHeaderW, SortBtnW);

  if FColumns[AColIndex].Filterable and (goFiltering in FOptions) then
    Inc(LHeaderW, FilterBtnW);
  LMaxW := LHeaderW;

  { 데이터 행 스캔 (최대 200행 샘플링 — 대용량 결과 성능 보장) }
  LRowCount := Min(GetRowCount, 200);
  for var R := 0 to LRowCount - 1 do
  begin
    var LText := GetCell(AColIndex, MapRow(R));
    if LText = NullMarker then
      LText := '<NULL>';
    if LText <> '' then
    begin
      LW := MeasureTextWidth(LText);
      if LW > LMaxW then
        LMaxW := LW;
    end;
  end;

  LMaxW := LMaxW + ScaledAutoFitPadding;
  LMaxW := Max(LMaxW, Sc96(FColumns[AColIndex].MinWidth));

  { 그리드 너비의 60%와 FAutoFitMaxWidth 중 작은 값으로 제한 }
  var LMaxLimit := Min(Sc96(FAutoFitMaxWidth), MulDiv(ClientWidth, 60, 100));
  LMaxW := Min(LMaxW, LMaxLimit);

  FColumns[AColIndex].Width := MulDiv(LMaxW, 96, FCurrentPPI);
  Invalidate;
end;

procedure TCustomGrid.InferColumnType(AColIndex: Integer);
const
  SAMPLE_LIMIT = 200;
var
  LCol: TGridColumn;
  LRowCount, LChecked, LNumeric, LDate, LBool: Integer;
  LDummyD: Double;
  LDummyDT: TDateTime;
  LFmt: TFormatSettings;
begin
  if (AColIndex < 0) or (AColIndex >= FColumns.Count) then
  begin
    Exit;
  end;

  LCol := FColumns[AColIndex];
  { DeclType 기반 판정이 이미 내려진 컬럼은 존중 }
  if LCol.ColumnType <> ctText then
  begin
    Exit;
  end;

  LFmt := TFormatSettings.Invariant;
  LRowCount := Min(GetRowCount, SAMPLE_LIMIT);
  if LRowCount = 0 then
  begin
    Exit;
  end;

  LChecked := 0;
  LNumeric := 0;
  LDate := 0;
  LBool := 0;

  for var R := 0 to LRowCount - 1 do
  begin
    var LText := GetCell(AColIndex, MapRow(R));
    if (LText = '') or (LText = NullMarker) then
    begin
      Continue;
    end;

    Inc(LChecked);

    { 숫자 (',' 천단위 구분자 허용) }
    if TryReadNumber(LText, LDummyD) then
      Inc(LNumeric);
    { 날짜/시간 — 다양한 구분자 허용 }
    if TryStrToDateTime(LText, LDummyDT) or
       TryStrToDateTime(LText, LDummyDT, LFmt) or
       TryStrToDate(LText, LDummyDT) or
       TryStrToDate(LText, LDummyDT, LFmt) then
      Inc(LDate);
    { 불리언 — 흔한 표현 }
    var LLower := LText.Trim.ToLower;
    if (LLower = 'true') or (LLower = 'false') or
       (LLower = 't') or (LLower = 'f') or
       (LLower = 'yes') or (LLower = 'no') or
       (LLower = '0') or (LLower = '1') then
      Inc(LBool);
  end;

  if LChecked = 0 then
  begin
    Exit;
  end;

  { 90% 이상 일관되면 타입 결정. 우선순위: number > date > boolean.
    숫자가 불리언(0/1)과 중복될 수 있으므로 숫자 우선. }
  if LNumeric * 10 >= LChecked * 9 then
    LCol.ColumnType := ctNumber
  else
  if LDate * 10 >= LChecked * 9 then
    LCol.ColumnType := ctDate
  else
  if LBool * 10 >= LChecked * 9 then
    LCol.ColumnType := ctBoolean;
end;

procedure TCustomGrid.InferTypeAndAutoFit(AColIndex: Integer);
const
  SAMPLE_LIMIT = 200;
var
  LCol: TGridColumn;
  LRowCount, LChecked, LNumeric, LDate, LBool: Integer;
  LMaxW, LW: Integer;
  LDoInfer: Boolean;
  LDummyD: Double;
  LDummyDT: TDateTime;
  LFmt: TFormatSettings;
begin
  if (AColIndex < 0) or (AColIndex >= FColumns.Count) then
    Exit;

  LCol := FColumns[AColIndex];

  { 타입 추론은 InferColumnType 과 동일하게 ctText 컬럼에서만 수행한다.
    AutoFitColumn 은 타입과 무관하게 항상 수행. }
  LDoInfer := LCol.ColumnType = ctText;

  { --- AutoFitColumn 의 헤더 너비 산출과 동일 --- }
  LMaxW := MeasureTextWidth(FColumns[AColIndex].Title);
  if FColumns[AColIndex].Sortable and (goSorting in FOptions) then
    Inc(LMaxW, SortBtnW);
  if FColumns[AColIndex].Filterable and (goFiltering in FOptions) then
    Inc(LMaxW, FilterBtnW);

  { 두 메서드 모두 Min(GetRowCount, 200) 동일 샘플 — InferColumnType 은
    SAMPLE_LIMIT, AutoFitColumn 은 리터럴 200 으로 같은 값. }
  LRowCount := Min(GetRowCount, SAMPLE_LIMIT);

  LFmt := TFormatSettings.Invariant;
  LChecked := 0;
  LNumeric := 0;
  LDate := 0;
  LBool := 0;

  for var R := 0 to LRowCount - 1 do
  begin
    var LText := GetCell(AColIndex, MapRow(R));

    { --- AutoFitColumn 의 셀 너비 측정 (NULL 마커는 '<NULL>' 로 치환) --- }
    var LFitText := LText;
    if LFitText = NullMarker then
      LFitText := '<NULL>';

    if LFitText <> '' then
    begin
      LW := MeasureTextWidth(LFitText);
      if LW > LMaxW then
        LMaxW := LW;
    end;

    { --- InferColumnType 의 타입 카운팅 (ctText 컬럼에서만) --- }
    if LDoInfer then
    begin
      if (LText = '') or (LText = NullMarker) then
        Continue;

      Inc(LChecked);

      if TryReadNumber(LText, LDummyD) then
        Inc(LNumeric);
      if TryStrToDateTime(LText, LDummyDT) or
         TryStrToDateTime(LText, LDummyDT, LFmt) or
         TryStrToDate(LText, LDummyDT) or
         TryStrToDate(LText, LDummyDT, LFmt) then
        Inc(LDate);

      var LLower := LText.Trim.ToLower;
      if (LLower = 'true') or (LLower = 'false') or
         (LLower = 't') or (LLower = 'f') or
         (LLower = 'yes') or (LLower = 'no') or
         (LLower = '0') or (LLower = '1') then
        Inc(LBool);
    end;
  end;

  { --- 타입 결정 — InferColumnType 과 동일 (LChecked = 0 이면 변경 없음) --- }
  if LDoInfer and (LChecked > 0) then
  begin
    if LNumeric * 10 >= LChecked * 9 then
      LCol.ColumnType := ctNumber
    else
    if LDate * 10 >= LChecked * 9 then
      LCol.ColumnType := ctDate
    else
    if LBool * 10 >= LChecked * 9 then
      LCol.ColumnType := ctBoolean;
  end;

  { --- 너비 확정 — AutoFitColumn 과 동일 --- }
  LMaxW := LMaxW + ScaledAutoFitPadding;
  LMaxW := Max(LMaxW, Sc96(FColumns[AColIndex].MinWidth));

  var LMaxLimit := Min(Sc96(FAutoFitMaxWidth), MulDiv(ClientWidth, 60, 100));
  LMaxW := Min(LMaxW, LMaxLimit);

  FColumns[AColIndex].Width := MulDiv(LMaxW, 96, FCurrentPPI);
  Invalidate;
end;

function TCustomGrid.AddRow: Integer;
var
  LRow: TRowData;
begin
  DataChanged;

  { 가상 모드는 셀 저장소(FRows)를 쓰지 않는다 — 여기에 추가하면 FVirtualRowCount 크기의 FSortMap 에
    엉뚱한 인덱스가 섞여 뷰 매핑이 중복된다. InsertRow/DeleteRow 와 동일하게 내부 모드에서만 허용. }
  if FDataMode <> gdmInternal then
    Exit(-1);

  LRow := TRowData.Create;
  LRow.RowHeight := 0;
  SetLength(LRow.Cells, FColumns.Count);
  FRows.Add(LRow);
  Result := FRows.Count - 1;

  FSortMap.Add(Result);

  { 주의: 표시 순서에 넣은 <b>뒤에</b> 기록한다 — 스냅샷이 화면 위치를 함께 담는다. }
  RecordRowInserted(Result);

  { 활성 필터가 있으면 FFilteredMap 을 재구성한다 — FSortMap 만 갱신하면 필터맵과 불일치해
    GetRowCount 과다·MapRow 오행이 된다(데이터 무결성). 배치 중(FUpdateCount>0)에는 EndUpdate 가
    1회 재구성하므로 여기서는 즉시 모드에서만 수행(대량 추가 O(n^2) 회피). }
  if HasActiveFilters and (FUpdateCount = 0) then
    RebuildFilterMap;

  if FUpdateCount = 0 then
  begin
    UpdateIndicatorOffset;
    if UseDisplayRows then
      RebuildRows;
    UpdateScrollBars;
    Invalidate;
  end;
end;

function TCustomGrid.AddEditableRow: Integer;
begin
  if FDataMode <> gdmInternal then
  begin
    Exit(-1);
  end;

  if FChangeTracker = nil then
  begin
    Exit(AddRow);
  end;

  InsertEditableRow(FRows.Count);
  Result := FRows.Count - 1;
end;

procedure TCustomGrid.SetRowCells(ARow: Integer; const AValues: TArray<string>);
var
  LRow: TRowData;
begin
  DataChanged;

  { 가상 모드는 셀 저장소가 없으므로 셀 단위 SetCell 과 동일하게 처리한다. }
  if FDataMode = gdmVirtual then
  begin
    if Assigned(FOnSetCellText) then
      for var J := 0 to High(AValues) do
        FOnSetCellText(Self, J, ARow, AValues[J]);
    Exit;
  end;

  if (ARow < 0) or (ARow >= FRows.Count) then
    Exit;

  LRow := TRowData(FRows[ARow]);

  { 셀 단위 SetCell 반복과 정확히 동일한 최종 상태:
    - 인덱스 0..High(AValues) 는 AValues 값
    - AValues 가 컬럼 수보다 짧으면 나머지는 빈 문자열 패딩 (SetCell 미호출 시와 동일)
    - AValues 가 컬럼 수보다 길면 SetCell 이 배열을 확장하던 것과 동일하게 더 긴 길이 유지 }
  LRow.Cells := Copy(AValues);
  if Length(LRow.Cells) < FColumns.Count then
    SetLength(LRow.Cells, FColumns.Count);

  if FUpdateCount = 0 then
    InvalidateRow(ARow);
end;

procedure TCustomGrid.BeginUpdate;
begin
  Inc(FUpdateCount);
end;

function TCustomGrid.CanToggleCheck(ACol, ARow: Integer): Boolean;
begin
  Result := False;

  if (ACol < 0) or (ACol >= FColumns.Count) then
  begin
    Exit;
  end;

  if GetEffectiveEditorKind(ACol) <> ekCheckBox then
  begin
    Exit;
  end;

  if FColumns[ACol].CheckMode = cmNever then
  begin
    Exit;
  end;

  if (ARow < 0) or (ARow >= GetRowCount) then
  begin
    Exit;
  end;

  { 그룹 머리글·디테일·새 항목 줄에는 바꿀 값이 없다. }
  if (IsGrouped and IsGroupRow(ARow)) or IsDetailRow(ARow) or IsNewItemRow(ARow) then
  begin
    Exit;
  end;

  { 행별 관문 — cmAlways 보다 먼저 본다. 「마감된 행」은 조회 전용 그리드에서도 못 고른다. }
  if not CanCheckRow(ACol, MapRow(ARow)) then
  begin
    Exit;
  end;

  { 주의: cmAlways 는 goReadOnly·컬럼 ReadOnly 를 넘어선다 — 그것이 이 값의 목적이다. }
  if FColumns[ACol].CheckMode = cmAlways then
  begin
    Exit(Enabled);
  end;

  { cmEdit — 편집이 열려 있어야 바뀐다. }
  if goReadOnly in FOptions then
  begin
    Exit;
  end;

  Result := Enabled and not FColumns[ACol].ReadOnly;
end;

function TCustomGrid.KeyedCheckColumn(ACol: Integer; out AKeyCol: Integer): Boolean;
begin
  AKeyCol := -1;

  if (ACol < 0) or (ACol >= FColumns.Count) then
  begin
    Exit(False);
  end;

  var LKeyCol := FColumns[ACol].FCheckKeyColumn;
  { 자기 자신·범위 밖·키로 기억하는 다른 체크 열은 키가 될 수 없다(뒤의 둘은 끝없이 서로를 읽는다). }
  if (LKeyCol < 0) or (LKeyCol >= FColumns.Count) or (LKeyCol = ACol) or (FColumns[LKeyCol].FCheckKeyColumn >= 0) then
  begin
    Exit(False);
  end;

  AKeyCol := LKeyCol;
  Result := True;
end;

procedure TCustomGrid.DoCheckChange(ACol: Integer);
begin
  if Assigned(FOnCheckChange) then
  begin
    FOnCheckChange(Self, ACol);
  end;
end;

function TCustomGrid.CanCheckRow(ACol, ADataRow: Integer): Boolean;
begin
  Result := True;

  { 키로 기억하는 열: 키가 없는 행(합계 행 따위)은 기억할 것이 없다. }
  var LKeyCol: Integer;
  if FHasKeyedChecks and (ADataRow >= 0) and KeyedCheckColumn(ACol, LKeyCol) and (GetCell(LKeyCol, ADataRow) = '') then
  begin
    Exit(False);
  end;

  if (ADataRow >= 0) and Assigned(FOnCanCheck) then
  begin
    FOnCanCheck(Self, ACol, ADataRow, Result);
  end;
end;

function TCustomGrid.CanEdit: Boolean;
var
  LCanEdit: Boolean;
begin
  Result := False;

  { 그룹헤더 행에서는 편집 금지 }
  if IsGrouped and IsGroupRow(FRow) then
    Exit;

  { 디테일 행은 선택·이동만 되고 편집은 없다(설계 범위). }
  if IsDetailRow(FRow) then
  begin
    Exit;
  end;

  if not ColumnEditable(FCol) then
    Exit;

  if (FRow < 0) or (FRow >= GetRowCount) then
    Exit;

  if (FChangeTracker <> nil) and
     (FChangeTracker.GetRowState(MapRow(FRow)) = rsDeleted) then
    Exit;

  LCanEdit := True;
  if Assigned(FOnCanEdit) then
    // 다른 이벤트와 같이 데이터 행을 넘긴다 — 붙여넣기 경로(EditCellValue)도 데이터 행으로 묻는다.
    FOnCanEdit(Self, FCol, MapRow(FRow), LCanEdit);

  Result := LCanEdit;
end;

function TCustomGrid.CellRect(ACol, ARow: Integer): TRect;
var
  LX, LY, LH: Integer;
begin
  { 배치는 슬롯 하나가 답한다 — 이 규칙이 CellRect·MergedCellRect·ColAtX 에 따로 있으면
    하나만 놓쳐도 위치가 어긋난다. }
  LY := RowTop(ARow);
  { 주의: 미리보기 밴드는 셀이 아니다 — 행 높이에서 빼야 편집기·클릭 판정이 그 자리를 덮지 않는다. }
  LH := GetActualRowHeight(ARow) - PreviewBandHeight(ARow);

  var LW := Sc96(FColumns[ACol].Width);
  var LSlot: TGridCellSlot;

  if SlotOfColumnInRow(ACol, ARow, LSlot) then
  begin
    LX := SlotScreenX(LSlot);

    { 주의: 슬롯 폭을 쓴다 — 다중 줄에서 마지막 컬럼은 남는 폭만큼 늘어나 있다. }
    LW := LSlot.Width;

    if RowLineCount > 1 then
    begin
      var LLineTop: Integer;
      var LLineH: Integer;
      LineBounds(LH, LSlot.Line, LSlot.LineSpan, LLineTop, LLineH);

      LY := LY + LLineTop;
      LH := LLineH;
    end;
  end
  else
    LX := IndicatorOffset + ColLeft(ACol) - FScrollLeft;

  Result := Rect(LX, LY, LX + LW, LY + LH);

  { 머지 앵커이면 머지 영역 반환 }
  var LMergeC: TMergeRange;
  if (MergeCount > 0) and FindMerge(ACol, ARow, LMergeC) and
     (LMergeC.Col = ACol) and (LMergeC.Row = ARow) then
    Result := MergedCellRect(LMergeC);
end;

procedure TCustomGrid.Clear;
begin
  DataChanged;

  HideEditor(False);
  FRows.Clear;
  FMerges.Clear;
  FSortMap.Clear;
  FFilteredMap.Clear;   { 활성 필터가 있어도 빈 그리드로 — 미정리 시 GetRowCount 가 옛 필터 카운트로 유령 행 표시 }
  ClearSelectionAndNotify;
  if FChangeTracker <> nil then
    FChangeTracker.Clear;
  { 행 번호를 열쇠로 든 바이너리 — 비우지 않으면 다음에 채운 행이 앞 문서의 것을 제 것으로 내놓는다. }
  FCellBlobs.Clear;
  { 실행 취소 기록도 행 번호를 들고 있다 — 남기면 Ctrl+Z 가 앞 문서의 값을 새 문서의 같은 번호 행에 쓴다. }
  FUndo.Clear;
  FRow := 0;
  FCol := 0;
  FTopRow := 0;
  FScrollLeft := 0;

  if IsGrouped then
    FDisplayRows.Clear;
  FCollapsedGroups.Clear;

  if FUpdateCount = 0 then
  begin
    UpdateScrollBars;
    Invalidate;
  end;
end;

procedure TCustomGrid.ClearMerges;
begin
  FMerges.Clear;
  Invalidate;
end;

function TCustomGrid.ColAtX(AX: Integer): Integer;
begin
  Result := -1;

  if AX >= DataRight then
  begin
    Exit;
  end;

  var LSlots := CellSlots;

  { 주의: 고정 영역을 먼저 본다 — 스크롤 셀이 그 밑을 지나가므로 순서를 뒤집으면
    눈에 보이는 것과 다른 컬럼이 잡힌다. }
  for var LPass := 0 to 2 do
  begin
    var LKind := gfkLeft;
    if LPass = 1 then
    begin
      LKind := gfkRight;
    end
    else
    if LPass = 2 then
    begin
      LKind := gfkNone;
    end;

    for var S := 0 to High(LSlots) do
    begin
      if LSlots[S].Fixed <> LKind then
      begin
        Continue;
      end;

      var LSX := SlotScreenX(LSlots[S]);
      if (AX >= LSX) and (AX < LSX + LSlots[S].Width) then
      begin
        Exit(LSlots[S].Col);
      end;
    end;
  end;
end;

function TCustomGrid.CellColAtPos(AX, AY: Integer): Integer;
begin
  var LLines := RowLineCount;
  if LLines <= 1 then
  begin
    { 평면 그리드는 줄이 하나라 X 만으로 충분하다. }
    Exit(ColAtX(AX));
  end;

  Result := -1;

  var LRow := RowAtY(AY);
  if LRow < 0 then
  begin
    Exit(ColAtX(AX));
  end;

  var LRowTop := RowTop(LRow);
  var LRowH := GetActualRowHeight(LRow);
  var LLine := LineAtOffset(LRowH, AY - LRowTop);

  var LSlots := SlotsForRow(LRow);
  for var S := 0 to High(LSlots) do
  begin
    { 이 줄을 덮는 슬롯만 본다 — 세로로 늘어난 컬럼은 여러 줄을 덮는다. }
    if (LLine < LSlots[S].Line) or (LLine >= LSlots[S].Line + LSlots[S].LineSpan) then
    begin
      Continue;
    end;

    var LSX := SlotScreenX(LSlots[S]);
    if (AX >= LSX) and (AX < LSX + LSlots[S].Width) then
    begin
      Exit(LSlots[S].Col);
    end;
  end;
end;

function TCustomGrid.NextCellCol(ACol, ADelta: Integer): Integer;
begin
  Result := ACol;

  var LCur: TGridCellSlot;
  if not SlotOfColumn(ACol, LCur) then
  begin
    { 슬롯이 없는 컬럼(숨김 등)은 옛 방식대로 인덱스로 움직인다. }
    Exit(Max(0, Min(FColumns.Count - 1, ACol + ADelta)));
  end;

  var LSlots := CellSlots;
  var LBest := -1;

  for var S := 0 to High(LSlots) do
  begin
    if LSlots[S].Col = ACol then
    begin
      Continue;
    end;

    { 줄이 겹치지 않으면 같은 줄이 아니다. }
    if (LSlots[S].Line >= LCur.Line + LCur.LineSpan) or
       (LCur.Line >= LSlots[S].Line + LSlots[S].LineSpan) then
    begin
      Continue;
    end;

    if ADelta > 0 then
    begin
      if LSlots[S].Col < ACol then
      begin
        Continue;
      end;

      if (LBest < 0) or (LSlots[S].Col < LBest) then
      begin
        LBest := LSlots[S].Col;
      end;
    end
    else
    begin
      if LSlots[S].Col > ACol then
      begin
        Continue;
      end;

      if (LBest < 0) or (LSlots[S].Col > LBest) then
      begin
        LBest := LSlots[S].Col;
      end;
    end;
  end;

  if LBest >= 0 then
  begin
    Result := LBest;
  end;
end;

function TCustomGrid.NearestColInLine(ACol, ATargetLine: Integer): Integer;
begin
  Result := -1;

  var LCur: TGridCellSlot;
  if not SlotOfColumn(ACol, LCur) then
  begin
    Exit;
  end;

  { 주의: 같은 패스끼리만 가로 거리를 비교한다 — 슬롯 X 는 패스마다 0 부터 다시 센다. }
  var LSlots := CellSlots;
  var LBestDist := 0;

  for var S := 0 to High(LSlots) do
  begin
    if LSlots[S].Fixed <> LCur.Fixed then
    begin
      Continue;
    end;

    if (ATargetLine < LSlots[S].Line) or
       (ATargetLine >= LSlots[S].Line + LSlots[S].LineSpan) then
    begin
      Continue;
    end;

    var LDist := Abs(LSlots[S].X - LCur.X);
    if (Result < 0) or (LDist < LBestDist) then
    begin
      LBestDist := LDist;
      Result := LSlots[S].Col;
    end;
  end;
end;

function TCustomGrid.NextCellLine(ACol, ADelta: Integer; out ANewCol: Integer): Boolean;
begin
  Result := False;
  ANewCol := ACol;

  var LLines := RowLineCount;
  if LLines <= 1 then
  begin
    Exit;
  end;

  var LCur: TGridCellSlot;
  if not SlotOfColumn(ACol, LCur) then
  begin
    Exit;
  end;

  var LTarget: Integer;
  if ADelta > 0 then
  begin
    LTarget := LCur.Line + LCur.LineSpan;
  end
  else
  begin
    LTarget := LCur.Line - 1;
  end;

  if (LTarget < 0) or (LTarget >= LLines) then
  begin
    Exit;
  end;

  var LBest := NearestColInLine(ACol, LTarget);
  if (LBest < 0) or (LBest = ACol) then
  begin
    Exit;
  end;

  ANewCol := LBest;
  Result := True;
end;

function TCustomGrid.GetCellBoundingRect(ACol, ARow: Integer): TRect;
begin
  Result := CellRect(ACol, ARow);
end;

function TCustomGrid.GetRowAt(AY: Integer): Integer;
begin
  Result := RowAtY(AY);
end;

function TCustomGrid.GetColAt(AX: Integer): Integer;
begin
  Result := ColAtX(AX);
end;

function TCustomGrid.ColLeft(AColIndex: Integer): Integer;
var
  I: Integer;
begin
  Result := 0;
  for I := 0 to AColIndex - 1 do
  begin
    if FColumns[I].Visible then
      Result := Result + Sc96(FColumns[I].Width);
  end;
end;

{ 값이 없는 셀 — 비었거나 공백뿐이거나 NULL 표시 }
function IsBlankCellText(const AText: string): Boolean;
begin
  Result := (AText = NullMarker) or (AText.Trim = '');
end;

function TCustomGrid.FooterValue(ACol: Integer): string;
begin
  Result := CalcFooterValue(ACol);
end;

procedure TCustomGrid.NotifyDataChanged;
begin
  DataChanged;
end;

function TCustomGrid.CalcFooterValue(ACol: Integer): string;
begin
  { 앱이 정한 글이 집계보다 먼저다 }
  if (ACol >= 0) and (ACol < FColumns.Count) and (FColumns[ACol].FooterText <> '') then
  begin
    Exit(FColumns[ACol].FooterText);
  end;

  var LUnread: Integer;
  Result := ReadFooter(ACol, LUnread);
end;

function TCustomGrid.FooterUnreadCount(ACol: Integer): Integer;
begin
  ReadFooter(ACol, Result);
end;

function TCustomGrid.ReadFooter(ACol: Integer; out AUnread: Integer): string;
begin
  if (FDataMode <> gdmInternal) and not FFooterCacheInVirtualMode then
  begin
    Exit(ComputeFooterValue(ACol, AUnread));
  end;

  var LRows := FSortMap.Count;
  if (FFooterCacheStamp <> FDataStamp) or (FFooterCacheRows <> LRows) then
  begin
    FFooterCache.Clear;
    FFooterCacheStamp := FDataStamp;
    FFooterCacheRows := LRows;
  end;

  var LCached: TPair<string, Integer>;
  if not FFooterCache.TryGetValue(ACol, LCached) then
  begin
    LCached.Key := ComputeFooterValue(ACol, LCached.Value);
    FFooterCache.Add(ACol, LCached);
  end;

  AUnread := LCached.Value;
  Result := LCached.Key;
end;

procedure TCustomGrid.DataChanged;
begin
  Inc(FDataStamp);
end;

function TCustomGrid.ComputeFooterValue(ACol: Integer; out AUnread: Integer): string;
begin
  Result := '';
  AUnread := 0;
  if (ACol < 0) or (ACol >= FColumns.Count) then
    Exit;

  var LFunc := FColumns[ACol].FooterFunction;
  if (LFunc = ffNone) or (FSortMap.Count = 0) then
    Exit;

  { 주의: 화면 행이 아니라 데이터 행(FSortMap — 필터를 지난 모든 행)을 돈다. 화면 행을 돌면 그룹을 접을 때마다
    전체 합계가 접은 만큼 작아진다. }
  if LFunc = ffCount then
  begin
    Exit(IntToStr(FSortMap.Count));
  end;

  { Sum/Average/Max/Min: 숫자 값 필요 }
  var LTotal := TotalOf(ACol);
  AUnread := LTotal.Unread;
  Result := LTotal.Text(LFunc, TotalFormat(ACol));
end;

function TCustomGrid.TotalOf(ACol: Integer): TGridTotal;
begin
  Result := Default(TGridTotal);
  Result.IsReal := IsRealColumn(ACol);
  for var I := 0 to FSortMap.Count - 1 do
  begin
    AddCellTo(Result, ACol, FSortMap[I]);
  end;
end;

function TCustomGrid.TotalFormat(ACol: Integer): string;
begin
  Result := if FColumns[ACol].ColumnType = ctNumber then FColumns[ACol].DisplayFormat else '';
  if Result = '' then
  begin
    Result := ShownFormat(ACol);
  end;
end;

function TCustomGrid.PlainFooterValue(ACol: Integer): string;
begin
  { 앱이 정한 글과 개수는 보이는 그대로, 합계는 서식 없는 수로 }
  Result := CalcFooterValue(ACol);
  if (Result <> '') and (FColumns[ACol].FooterText = '') and (FColumns[ACol].FooterFunction <> ffCount) then
  begin
    Result := TotalOf(ACol).Value(FColumns[ACol].FooterFunction).PlainText;
  end;
end;

procedure TCustomGrid.AddCellTo(var ATotal: TGridTotal; ACol, ADataRow: Integer);
begin
  var LValue: TGridCellValue;
  if ReadCellValue(ACol, ADataRow, LValue) then
  begin
    case LValue.Kind of
      gvkDecimal:
        ATotal.Exact.Add(LValue.Exact);
      gvkReal:
        if IsNan(LValue.Real) then
        begin
          Inc(ATotal.Unread);
        end
        else
        begin
          ATotal.IsReal := True;
          ATotal.Reals.Add(LValue.Real);
        end;
      gvkDate:
        Inc(ATotal.Unread);
    end;

    Exit;
  end;

  var LText := GetCell(ACol, ADataRow);
  if ATotal.IsReal then
  begin
    var LReal: Double;
    if TryReadNumber(LText, LReal) then
    begin
      ATotal.Reals.Add(LReal);
      Exit;
    end;
  end
  else
  if ATotal.Exact.TryAdd(LText) then
  begin
    Exit;
  end;

  if not IsBlankCellText(LText) then
  begin
    Inc(ATotal.Unread);
  end;
end;

function TCustomGrid.RowWriteError(ADataRow: Integer): string;
begin
  Result := '';
end;

function TCustomGrid.SavesRecords: Boolean;
begin
  Result := False;
end;

function TCustomGrid.IsAppendRow(ADataRow: Integer): Boolean;
begin
  Result := False;
end;

function TCustomGrid.WriteRows(var ACells: TArray<TGridCellWrite>; var ARefused: TArray<TGridRefusedCell>;
  ADroppedLines: Integer; AAsk: Boolean; out AChanged: Integer): Boolean;
begin
  AChanged := 0;
  Result := False;
end;

function TCustomGrid.WroteRows(var ACells: TArray<TGridCellWrite>; var ARefused: TArray<TGridRefusedCell>;
  ADroppedLines: Integer; AAsk: Boolean; out AChanged: Integer): Boolean;
begin
  AChanged := 0;
  var LManyRows := False;
  for var I := 1 to High(ACells) do
  begin
    if ACells[I].DataRow <> ACells[0].DataRow then
    begin
      LManyRows := True;

      Break;
    end;
  end;

  Result := LManyRows and SavesRecords and WriteRows(ACells, ARefused, ADroppedLines, AAsk, AChanged);
end;

function TCustomGrid.EditContext(ACol: Integer): TInplaceEditContext;
begin
  Result := FColumns[ACol].ToEditContext;
end;

function TCustomGrid.IsRealColumn(ACol: Integer): Boolean;
begin
  Result := False;
end;

function TCustomGrid.ColumnValueKind(ACol: Integer): TGridValueKind;
begin
  Result := gvkText;
end;

function TCustomGrid.ReadCellValue(ACol, ADataRow: Integer; out AValue: TGridCellValue): Boolean;
begin
  AValue := Default(TGridCellValue);
  Result := False;
end;

function TCustomGrid.ShownFormat(ACol: Integer): string;
begin
  Result := '';
end;

function TCustomGrid.CellValueText(ACol, ADataRow: Integer): string;
begin
  var LValue: TGridCellValue;
  Result := if (ColumnValueKind(ACol) <> gvkText) and ReadCellValue(ACol, ADataRow, LValue) then LValue.PlainText
    else GetCell(ACol, ADataRow);
end;

function TCustomGrid.TryGetFieldNumber(ACol, ADataRow: Integer; ADate: Boolean; out AValue: Double): Boolean;
begin
  AValue := 0;
  Result := False;
  var LKind := ColumnValueKind(ACol);
  if (LKind = gvkText) or ((LKind = gvkDate) <> ADate) then
  begin
    Exit;
  end;

  var LValue: TGridCellValue;
  Result := ReadCellValue(ACol, ADataRow, LValue) and LValue.TryToDouble(AValue);
end;

function TCustomGrid.TryGetCellNumber(ACol, ADataRow: Integer; out AValue: Double): Boolean;
begin
  var LValue: TGridCellValue;
  Result := if ReadCellValue(ACol, ADataRow, LValue) then (LValue.Kind <> gvkDate) and LValue.TryToDouble(AValue)
    else TryReadNumber(GetCell(ACol, ADataRow), AValue);
end;

function TGridCellValue.Format(const AFormat: string): string;
begin
  case Kind of
    gvkDecimal:
      Result := Exact.Format(AFormat);
    gvkReal:
      Result := FormatFloat(AFormat, Real);
    gvkDate:
      Result := FormatDateTime(AFormat, Real);
  else
    Result := '';
  end;
end;

function TGridCellValue.PlainText(ADecimalPoint: Char): string;
begin
  Result := '';
  case Kind of
    gvkDecimal:
      Result := Exact.ToText(0, ADecimalPoint);
    gvkReal:
      Result := if IsNan(Real) or IsInfinite(Real) then FloatToStr(Real)
        else TDecimal.FromDouble(Real).ToText(0, ADecimalPoint);
    gvkDate:
      begin
        Result := FormatDateTime('yyyy"-"mm"-"dd', Real);
        if Frac(Real) <> 0 then
        begin
          Result := Result + FormatDateTime(' hh":"nn":"ss', Real);
          { 초보다 잘게 적힌 시각도 잃지 않는다 }
          var LFraction := FormatDateTime('zzz', Real);
          if LFraction <> '000' then
          begin
            Result := Result + '.' + LFraction;
          end;
        end;
      end;
  end;
end;

function TGridCellValue.TryToDouble(out AValue: Double): Boolean;
begin
  AValue := Real;
  case Kind of
    gvkDecimal:
      Result := Exact.TryToDouble(AValue);
    gvkReal, gvkDate:
      Result := not IsNan(Real);
  else
    Result := False;
  end;
end;

procedure TGridTotal.Merge(const AOther: TGridTotal);
begin
  IsReal := IsReal or AOther.IsReal;
  Reals.Merge(AOther.Reals);
  Exact.Merge(AOther.Exact);
  Inc(Unread, AOther.Unread);
end;

function TGridTotal.Value(AFunction: TFooterFunction): TGridCellValue;
begin
  Result := Default(TGridCellValue);
  Result.Kind := gvkEmpty;
  if IsReal and (Reals.Count > 0) then
  begin
    Result.Kind := gvkReal;
    case AFunction of
      ffSum: Result.Real := Reals.Sum;
      ffAverage: Result.Real := Reals.Average;
      ffMax: Result.Real := Reals.Max;
      ffMin: Result.Real := Reals.Min;
    end;
  end;

  if not IsReal and (Exact.Count > 0) then
  begin
    Result.Kind := gvkDecimal;
    case AFunction of
      ffSum: Result.Exact := Exact.Sum;
      ffAverage: Result.Exact := Exact.Average;
      ffMax: Result.Exact := Exact.Max;
      ffMin: Result.Exact := Exact.Min;
    end;
  end;
end;

function TGridTotal.Text(AFunction: TFooterFunction; const AFormat: string): string;
begin
  Result := Value(AFunction).Format(if AFormat <> '' then AFormat else '#,##0.##');
end;

function TCustomGrid.FixedRowsTop: Integer;
begin
  { 필터 행은 헤더 바로 아래에 붙는다 — 데이터 시작점을 그만큼 더 내린다. }
  if FShowHeader then
    Result := HeaderTotalHeight + GetExtraTopHeight + FilterRowHeight
  else
    Result := GetExtraTopHeight;
end;

function TCustomGrid.EffectiveFixedRows: Integer;
begin
  if (FFixedRows <= 0) or IsGrouped then
  begin
    Exit(0);
  end;

  var LDataRows := GetRowCount;
  if NewItemRowEnabled then
  begin
    Dec(LDataRows);
  end;

  Result := Max(0, Min(FFixedRows, LDataRows));
end;

function TCustomGrid.FixedRowsHeight: Integer;
begin
  Result := 0;
  for var I := 0 to EffectiveFixedRows - 1 do
  begin
    Inc(Result, GetActualRowHeight(I));
  end;
end;

function TCustomGrid.FirstScrollRow: Integer;
begin
  Result := Max(FTopRow, EffectiveFixedRows);
end;

function TCustomGrid.MergeCount: Integer;
begin
  Result := FMerges.Count + FAutoMerges.Count;
end;

function TCustomGrid.MergeItem(AIndex: Integer): TMergeRange;
begin
  if AIndex < FMerges.Count then
  begin
    Result := FMerges[AIndex];
  end
  else
  begin
    Result := FAutoMerges[AIndex - FMerges.Count];
  end;
end;

function TCustomGrid.HasAnyAutoMerge: Boolean;
begin
  for var I := 0 to FColumns.Count - 1 do
  begin
    if FColumns[I].Visible and (FColumns[I].AutoMerge <> amNone) then
    begin
      Exit(True);
    end;
  end;

  Result := False;
end;

function TCustomGrid.LeftAutoMergeColumn(ACol: Integer): Integer;
begin
  for var I := ACol - 1 downto 0 do
  begin
    if FColumns[I].Visible and (FColumns[I].AutoMerge <> amNone) then
    begin
      Exit(I);
    end;
  end;

  Result := -1;
end;

function TCustomGrid.AutoMergeEqual(ACol, ARow1, ARow2: Integer): Boolean;
begin
  Result := False;

  { 그룹 머리글·새 항목 행은 MapRow 가 -1 이라 묶음을 끊는다. }
  var LData1 := MapRow(ARow1);
  var LData2 := MapRow(ARow2);
  if (LData1 < 0) or (LData2 < 0) then
  begin
    Exit;
  end;

  var LText1 := GetCell(ACol, LData1);
  if (LText1 = '') or (LText1 <> GetCell(ACol, LData2)) then
  begin
    Exit;
  end;

  if FColumns[ACol].AutoMerge = amEqualWithinLeft then
  begin
    var LLeft := LeftAutoMergeColumn(ACol);
    if (LLeft >= 0) and not AutoMergeEqual(LLeft, ARow1, ARow2) then
    begin
      Exit;
    end;
  end;

  Result := True;
end;

procedure TCustomGrid.BuildAutoMergeBand(AFirst, ALast: Integer);
begin
  if ALast < AFirst then
  begin
    Exit;
  end;

  var LRowCount := GetRowCount;

  for var LCol := 0 to FColumns.Count - 1 do
  begin
    if not FColumns[LCol].Visible or (FColumns[LCol].AutoMerge = amNone) then
    begin
      Continue;
    end;

    var LStart := AFirst;
    for var LRow := AFirst to ALast do
    begin
      var LJoinsNext := (LRow < ALast) and AutoMergeEqual(LCol, LRow, LRow + 1);
      if LJoinsNext then
      begin
        Continue;
      end;

      { [LStart..LRow] 가 한 묶음. 화면 밖(위·아래)으로 이어지는지도 본다 — 그래야 맨 위 한 칸만
        보이는 묶음도 병합 칸으로 그려져 스크롤해도 모습이 이어진다. }
      var LLen := LRow - LStart + 1;
      var LExtendsUp := (LStart > 0) and (LStart = AFirst) and AutoMergeEqual(LCol, LStart - 1, LStart);
      var LExtendsDown := (LRow = ALast) and (LRow + 1 < LRowCount) and AutoMergeEqual(LCol, LRow, LRow + 1);

      if (LLen >= 2) or LExtendsUp or LExtendsDown then
      begin
        var LMerge: TMergeRange;
        LMerge.Col := LCol;
        LMerge.Row := LStart;
        LMerge.ColSpan := 1;
        LMerge.RowSpan := LLen;
        FAutoMerges.Add(LMerge);
      end;

      LStart := LRow + 1;
    end;
  end;
end;

procedure TCustomGrid.RebuildAutoMerges;
begin
  FAutoMerges.Clear;

  { 다중 줄 배치의 병합은 행 안의 격자 얘기라 여기 규칙과 맞지 않는다. }
  if (RowLineCount > 1) or not HasAnyAutoMerge then
  begin
    Exit;
  end;

  var LRowCount := GetRowCount;
  if LRowCount = 0 then
  begin
    Exit;
  end;

  { 고정 행 띠와 스크롤 띠를 따로 센다 — 한 묶음이 띠 경계를 넘으면 두 조각으로 그려진다. }
  var LFixed := EffectiveFixedRows;
  BuildAutoMergeBand(0, LFixed - 1);

  var LFirst := FirstScrollRow;
  var LLast := Min(LRowCount - 1, LFirst + FVisibleRowCount);   { 아래 잘린 행까지 }
  BuildAutoMergeBand(LFirst, LLast);
end;

function TCustomGrid.DoValidateEdit(ACol, ADataRow: Integer; const AValue: string;
  out AErrorText: string): Boolean;
begin
  AErrorText := '';
  Result := True;

  if Assigned(FOnValidateEdit) then
  begin
    FOnValidateEdit(Self, ACol, ADataRow, AValue, AErrorText, Result);
  end;
end;

function TCustomGrid.AcceptsValue(ACol, ADataRow: Integer; const AValue: string; out AError: string): Boolean;
begin
  AError := RowWriteError(ADataRow);
  Result := (AError = '') and AcceptsText(ACol, ADataRow, AValue, AError);
end;

function TCustomGrid.AcceptsText(ACol, ADataRow: Integer; const AValue: string; out AError: string): Boolean;
begin
  AError := '';

  { 비우는 것은 수가 아니다 }
  var LRule: IGridCellRule;
  if (AValue <> '') and (AValue <> NullMarker) and Supports(ResolveInplaceEditor(ACol), IGridCellRule, LRule) then
  begin
    AError := LRule.CellError(EditContext(ACol), AValue);
  end;

  Result := (AError = '') and DoValidateEdit(ACol, ADataRow, AValue, AError);
  if not Result and (AError = '') then
  begin
    AError := SLangDef('grid.edit.invalid', '값이 올바르지 않습니다');
  end;
end;

function TCustomGrid.RefusedText(const ACells: TArray<TGridRefusedCell>; AStopped: Boolean): string;
begin
  Result := Format(SLangDef('grid.paste.refused', '붙여넣지 못한 셀이 %d개 있습니다.'), [Length(ACells)]) +
    RefusedList(ACells, AStopped);
end;

function TCustomGrid.RefusedList(const ACells: TArray<TGridRefusedCell>; AStopped: Boolean): string;
const
  CShown = 10;
  CTextLength = 40;
begin
  Result := '';
  for var I := 0 to Min(Length(ACells), CShown) - 1 do
  begin
    { 멈춘 셀은 목록이 길어도 보인다 }
    var LCell := ACells[if AStopped and (I = CShown - 1) then High(ACells) else I];
    var LTitle := FColumns[LCell.Col].Title;
    if LTitle = '' then
    begin
      LTitle := Format(SLangDef('grid.paste.refused.column', '%d열'), [LCell.Col + 1]);
    end;

    var LText := LCell.Text.Replace(#13, ' ').Replace(#10, ' ');
    if Length(LText) > CTextLength then
    begin
      LText := LText.Substring(0, CTextLength) + '...';
    end;

    Result := Result + sLineBreak + Format(SLangDef('grid.paste.refused.cell', '%d행 %s: "%s" - %s'),
      [LCell.ViewRow + 1, LTitle, LText, LCell.Reason]);
  end;

  if Length(ACells) > CShown then
  begin
    Result := Result + sLineBreak + Format(SLangDef('grid.paste.refused.more', '외 %d개'), [Length(ACells) - CShown]);
  end;

  if AStopped then
  begin
    Result := Result + sLineBreak + SLangDef('grid.paste.refused.stopped', '여기서 붙여넣기를 멈췄습니다. 나머지는 붙이지 않았습니다.');
  end;
end;

constructor EGridPasteRefused.Create(const AMessage: string; const ACells: TArray<TGridRefusedCell>;
  AChanged, ADroppedLines: Integer);
begin
  inherited Create(AMessage);

  FCells := ACells;
  FChanged := AChanged;
  FDroppedLines := ADroppedLines;
end;

constructor EGridRowsNotSaved.Create(const AMessage: string; const ACells: TArray<TGridRefusedCell>;
  ADroppedLines, AViewRow: Integer);
begin
  inherited Create(AMessage, ACells, 0, ADroppedLines);

  FViewRow := AViewRow;
end;

procedure TCustomGrid.DoEditCommitted(ACol, ADataRow: Integer; const AOldValue, ANewValue: string);
begin
  if Assigned(FOnEditCommitted) then
  begin
    FOnEditCommitted(Self, ACol, ADataRow, AOldValue, ANewValue);
  end;
end;

procedure TCustomGrid.RefocusEditor;
begin
  { EditorExit(포커스 이탈) 안에서 불리면 SetFocus 가 다시 Exit 를 부를 수 있다 — 한 번만 되돌린다. }
  if FRefocusingEditor or (FActiveEditor = nil) then
  begin
    Exit;
  end;

  var LObj := ControlOfEditor(FActiveEditor);
  if (LObj is TWinControl) and TWinControl(LObj).CanFocus then
  begin
    FRefocusingEditor := True;
    try
      TWinControl(LObj).SetFocus;
    finally
      FRefocusingEditor := False;
    end;
  end;
end;

procedure TCustomGrid.PaintEditError;
begin
  if not FEditing or (FEditErrorText = '') or (D2D = nil) or
     (FEditCol < 0) or (FEditCol >= FColumns.Count) or (FEditRow < 0) then
  begin
    Exit;
  end;

  var LCell := CellRect(FEditCol, FEditRow);
  var LPad := Sc96(PAD_SM_96);
  var LText := if FEditErrorHint = '' then FEditErrorText else FEditErrorText + ' ' + FEditErrorHint;
  var LH := D2D.TextHeight(LText) + 2 * LPad;
  var LW := Max(LCell.Width, D2D.TextWidth(LText) + 2 * LPad);

  { 편집기 바로 아래. 오른쪽·아래로 넘치면 안쪽으로 밀어 넣는다 — 잘리면 사유를 못 읽는다. }
  var LLeft := Min(LCell.Left, ClientWidth - LW);
  var LTop := LCell.Bottom;
  if LTop + LH > ClientHeight then
  begin
    LTop := LCell.Top - LH;
  end;

  var LBox := Rect(Max(0, LLeft), LTop, Max(0, LLeft) + LW, LTop + LH);
  D2D.FillRect(LBox, FColors.Background);
  D2D.DrawRect(LBox, clRed, 1.0, Sc96(LINE_W_96));
  D2D.DrawTextRect(LBox, LText, taLeftJustify, clRed, 1.0, LPad);
end;

function TCustomGrid.FindAutoMerge(ACol, ARow: Integer; out AMerge: TMergeRange): Boolean;
begin
  for var I := 0 to FAutoMerges.Count - 1 do
  begin
    var LM := FAutoMerges[I];
    if (LM.Col = ACol) and (ARow >= LM.Row) and (ARow < LM.Row + LM.RowSpan) then
    begin
      AMerge := LM;

      Exit(True);
    end;
  end;

  Result := False;
end;

function TCustomGrid.ContentTop: Integer;
begin
  { PERF: paint 프레임 캐시 — 프레임 내 불변 }
  if FPaintCacheValid then
    Exit(FCachedContentTop);

  { 주의: ContentTop 은 <b>스크롤 영역</b>의 시작이다. 고정 행 띠는 그 위(FixedRowsTop~)에 놓이므로
    「머리글 아래인가」를 물을 자리는 ContentTop 이 아니라 FixedRowsTop 이다. }
  Result := FixedRowsTop + FixedRowsHeight;
end;

function TCustomGrid.DataBottom: Integer;
begin
  { PERF: paint 프레임 캐시 — 프레임 내 불변 }
  if FPaintCacheValid then
    Exit(FCachedDataBottom);

  Result := ClientHeight - GetExtraBottomHeight - FilterPanelHeight -
    FooterAreaHeight - GetEffectiveHScrollHeight;
end;

function TCustomGrid.VScrollW: Integer;
begin
  Result := TScrollBarRenderer.BarThickness(CurrentPPI);
end;

function TCustomGrid.DataRight: Integer;
begin
  { sbsOverlay 는 콘텐츠 위에 떠서 그려지므로 너비를 차지하지 않는다. }
  if FVScrollBarStyle in [blsNone, sbsOverlay] then
    Result := ClientWidth
  else
  if (FVScrollBarStyle = sbsAuto) and (GetRowCount <= FVisibleRowCount) then
    Result := ClientWidth
  else
    Result := ClientWidth - VScrollW;
end;

function TCustomGrid.VScrollBarLeft: Integer;
begin
  { overlay 모드에서 수직 스크롤바는 클라이언트 오른쪽 끝 VScrollW 폭에 그려진다.
    비-overlay 는 DataRight(= ClientWidth - VScrollW) 에서 시작. }
  if FVScrollBarStyle = sbsOverlay then
    Result := ClientWidth - VScrollW
  else
    Result := DataRight;

  { 주의: 확장(호버·끌기) 중에는 띠가 안쪽으로 넓어져 내용 위에 겹친다 — 그 넓어진 자리로 재야
    넓어진 쪽으로 옮기는 순간 접히지 않고, 거기서 누른 클릭도 셀로 새지 않는다. }
  if FVScrollHover or FVScrollDragging then
  begin
    Result := System.Math.Min(Result, ClientWidth - TScrollBarRenderer.ExpandedThickness(CurrentPPI));
  end;
end;

procedure TCustomGrid.ScrollHorzTo(AValue: Integer);
begin
  var LMax := System.Math.Max(0, TotalColumnsWidth - (DataRight - IndicatorOffset));
  var LNew := EnsureRange(AValue, 0, LMax);

  if FScrollLeft <> LNew then
  begin
    FScrollLeft := LNew;
    Invalidate;
  end;
end;

procedure TCustomGrid.SetHScrollBarStyle(AValue: TScrollBarStyle);
begin
  if FHScrollBarStyle = AValue then
  begin
    Exit;
  end;

  FHScrollBarStyle := AValue;

  { 주의: 배치를 다시 잡아야 한다 — 오버레이는 높이를 차지하지 않지만 그 외 방식은 띠를
    예약하므로 DataBottom 이 달라지고 보이는 행 수가 바뀐다. }
  UpdateMetrics;
  Invalidate;
end;

procedure TCustomGrid.SetVScrollBarStyle(AValue: TScrollBarStyle);
begin
  if FVScrollBarStyle = AValue then
  begin
    Exit;
  end;

  FVScrollBarStyle := AValue;

  { 폭이 달라지면 DataRight 가 바뀌어 가로 스크롤 한계도 함께 달라진다. }
  UpdateMetrics;
  ScrollHorzTo(FScrollLeft);
  Invalidate;
end;

function TCustomGrid.VScrollBarState: TScrollBarState;
begin
  Result := Default(TScrollBarState);

  var LLeft := DataRight;

  if FVScrollBarStyle = sbsOverlay then
  begin
    LLeft := ClientWidth - VScrollW;
  end;

  Result.Orientation := sboVertical;
  Result.Bounds := Rect(LLeft, ContentTop, ClientWidth, DataBottom);
  { 고정 행은 스크롤 대상이 아니다 — 길이·위치 모두 고정 행을 뺀 값으로 넘긴다. }
  var LFixed := EffectiveFixedRows;
  Result.ContentSize := GetRowCount - LFixed;
  Result.ViewSize := FVisibleRowCount;
  Result.Offset := FTopRow - LFixed;
  Result.PPI := CurrentPPI;
  Result.Expanded := FVScrollHover or FVScrollDragging;
  Result.ThumbHot := FVScrollHover;
  Result.Dragging := FVScrollDragging;
  Result.HotArrow := sbpNone;
  Result.ShowArrows := True;
end;

function TCustomGrid.HScrollBarState: TScrollBarState;
begin
  Result := Default(TScrollBarState);

  var LTop: Integer;
  var LBot: Integer;

  if FHScrollBarStyle = sbsOverlay then
  begin
    LBot := DataBottom;
    LTop := LBot - VScrollW;
  end
  else
  begin
    LTop := DataBottom + FooterAreaHeight;
    LBot := LTop + GetEffectiveHScrollHeight;
  end;

  Result.Orientation := sboHorizontal;
  Result.Bounds := Rect(0, LTop, DataRight, LBot);
  Result.ContentSize := TotalColumnsWidth;
  Result.ViewSize := DataRight;
  Result.Offset := FScrollLeft;
  Result.PPI := CurrentPPI;
  Result.Expanded := FHScrollHover or FHScrollDragging;
  Result.ThumbHot := FHScrollHover;
  Result.Dragging := FHScrollDragging;
  Result.HotArrow := sbpNone;
  Result.ShowArrows := True;
end;

function TCustomGrid.HScrollHitBounds(out ATop, ABot: Integer): Boolean;
begin
  { overlay/비overlay 공통으로 수평 스크롤바 띠의 Y 범위와 활성 여부를 반환.
    PaintHScrollBar 의 paint 좌표와 정확히 일치하도록 계산. }
  if FHScrollBarStyle = sbsOverlay then
  begin
    ABot := DataBottom;
    ATop := ABot - VScrollW;
    { 내용이 가시폭을 초과할 때만 히트 허용 (PaintHScrollBar: LNeedScroll 조건과 동일) }
    Result := TotalColumnsWidth > (DataRight - IndicatorOffset);
  end
  else
  begin
    ATop := DataBottom + FooterAreaHeight;
    ABot := ATop + GetEffectiveHScrollHeight;
    Result := GetEffectiveHScrollHeight > 0;
  end;

  { 세로바와 같은 까닭으로 확장 중에는 위쪽으로 넓어진 띠까지 판정한다. }
  if Result and (FHScrollHover or FHScrollDragging) then
  begin
    ATop := System.Math.Min(ATop, ABot - TScrollBarRenderer.ExpandedThickness(CurrentPPI));
  end;
end;

function TCustomGrid.GetEffectiveHScrollHeight: Integer;
begin
  { blsNone/sbsOverlay 는 높이를 차지하지 않는다(오버레이는 콘텐츠 위에 표시). }
  if FHScrollBarStyle in [blsNone, sbsOverlay] then
    Exit(0);

  if FHScrollBarStyle = sbsAuto then
  begin
    var LVisibleW := ClientWidth - VScrollW - IndicatorOffset;
    if TotalColumnsWidth <= LVisibleW then
      Exit(0);
  end;

  // 주의: 세로바 폭과 같은 값이어야 모서리가 맞는다. 생성 시점 DPI 로 굳힌 필드를 쓰던 때는
  //   배율을 바꾸면 가로바만 96DPI 폭으로 남았다.
  Result := VScrollW;
end;

function TCustomGrid.FindMerge(ACol, ARow: Integer; out AMerge: TMergeRange): Boolean;
begin
  Result := False;

  { 주의: 다중 줄에서는 RowSpan 의 뜻이 다르다 — "데이터 행 수"가 아니라 "행 안의 줄 수"다.
    머지는 한 데이터 행 <b>안의 격자</b>에서만 일어나므로 행은 정확히 일치해야 하고,
    세로 범위는 줄로 따진다. }
  var LLines := RowLineCount;

  if LLines > 1 then
  begin
    var LSlot: TGridCellSlot;
    if not SlotOfColumn(ACol, LSlot) then
    begin
      Exit;
    end;

    for var I := 0 to MergeCount - 1 do
    begin
      var LM := MergeItem(I);
      if ARow <> LM.Row then
      begin
        Continue;
      end;

      var LAnchor: TGridCellSlot;
      if not SlotOfColumn(LM.Col, LAnchor) then
      begin
        Continue;
      end;

      if LSlot.Fixed <> LAnchor.Fixed then
      begin
        Continue;
      end;

      { 주의: 범위를 <b>기하학적으로</b> 따진다. 세로로 합칠 때 아래 줄의 컬럼은 인덱스가 전혀
        다르므로(지역=0 아래가 담당자=2) 컬럼 인덱스 범위로 보면 덮인 셀을 놓친다. }
      if (LSlot.Line < LAnchor.Line) or (LSlot.Line >= LAnchor.Line + LM.RowSpan) then
      begin
        Continue;
      end;

      var LSpanW := MergeSpanWidth(LM);
      if (LSlot.X + LSlot.Width <= LAnchor.X) or (LSlot.X >= LAnchor.X + LSpanW) then
      begin
        Continue;
      end;

      AMerge := LM;

      Exit(True);
    end;

    Exit;
  end;

  { PERF-7: Row 범위 체크를 먼저 — PaintRow 내 컬럼 × 2 pass 반복 호출에서
    대부분의 머지가 다른 행 소속이므로 빠른 escape 로 Col 체크·out 할당을 생략. }
  for var I := 0 to MergeCount - 1 do
  begin
    var LM := MergeItem(I);
    if (ARow < LM.Row) or (ARow >= LM.Row + LM.RowSpan) then
      Continue;
    if (ACol >= LM.Col) and (ACol < LM.Col + LM.ColSpan) then
    begin
      AMerge := LM;
      Exit(True);
    end;
  end;
end;

function TCustomGrid.IsCellSelected(ACol, ARow: Integer): Boolean;
begin
  if FSelectionMode = smRow then
  begin
    Exit(False);
  end;

  { 명시적 셀 선택이 없으면 현재 셀(FCol/FRow) 하나가 선택이다. }
  if FSelection.RangeCount = 0 then
  begin
    Exit((ARow = FRow) and (ACol = FCol));
  end;

  Result := FSelection.Contains(ACol, ARow);
end;

function TCustomGrid.IsRangeActiveCell(ACol, ARow: Integer): Boolean;
begin
  Result := IsRangeSelect and (ACol = FCol) and (ARow = FRow) and (FSelection.CellCount > 1);
end;

function TCustomGrid.MergeSpanWidth(const AMerge: TMergeRange): Integer;
begin
  { 주의: 슬롯 폭을 쓴다. 다중 줄에서 마지막 컬럼은 남는 폭만큼 늘어나 있어 Columns[].Width 로
    더하면 머지 영역이 짧아진다. }
  Result := 0;

  for var C := AMerge.Col to AMerge.Col + AMerge.ColSpan - 1 do
  begin
    if (C >= FColumns.Count) or (C < 0) or not FColumns[C].Visible then
    begin
      Continue;
    end;

    var LCS: TGridCellSlot;
    if SlotOfColumn(C, LCS) then
      Result := Result + LCS.Width
    else
      Result := Result + Sc96(FColumns[C].Width);
  end;
end;

function TCustomGrid.MergedCellRect(const AMerge: TMergeRange): TRect;
var
  LX, LY, LW, LH: Integer;
begin
  { X 좌표 — 주의: CellRect 와 같은 규칙을 써야 한다. 좌·우 고정을 여기서 빠뜨리면
    고정 컬럼이 머지 앵커일 때만 위치가 어긋난다(평소에는 멀쩡해 더 늦게 드러난다). }
  var LSlot: TGridCellSlot;
  if SlotOfColumn(AMerge.Col, LSlot) then
    LX := SlotScreenX(LSlot)
  else
    LX := IndicatorOffset + ColLeft(AMerge.Col) - FScrollLeft;

  LW := MergeSpanWidth(AMerge);

  LY := RowTop(AMerge.Row);

  var LLines := RowLineCount;
  if LLines > 1 then
  begin
    { 다중 줄 — RowSpan 은 행 안의 줄 수다. }
    var LRowH := GetActualRowHeight(AMerge.Row);
    var LAnchorLine := 0;
    var LAnchorSlot: TGridCellSlot;
    if SlotOfColumn(AMerge.Col, LAnchorSlot) then
    begin
      LAnchorLine := LAnchorSlot.Line;
    end;

    var LLineTop: Integer;
    LineBounds(LRowH, LAnchorLine, AMerge.RowSpan, LLineTop, LH);
    LY := LY + LLineTop;
  end
  else
  begin
    { 전체 높이 — 평면은 데이터 행 수만큼 }
    LH := 0;
    for var R := AMerge.Row to AMerge.Row + AMerge.RowSpan - 1 do
      LH := LH + GetActualRowHeight(R);
  end;

  Result := Rect(LX, LY, LX + LW, LY + LH);
end;

function TCustomGrid.HasAnyCellStyle: Boolean;
begin
  Result := FHasCellStyles or Assigned(FOnGetCellStyle);
end;

class function TCustomGrid.ColumnLetter(AIndex: Integer): string;
begin
  Result := '';

  if AIndex < 0 then
  begin
    Exit;
  end;

  { 주의: 26진수가 아니다 — A 가 1 이라 0 자리가 없다. 자리를 넘길 때마다 1 을 더 빼야
    Z(25) 다음이 AA(26) 가 된다. 그냥 26으로 나누면 Z 다음이 BA 로 튄다. }
  var LN := AIndex;

  repeat
    Result := Char(Ord('A') + LN mod 26) + Result;
    LN := LN div 26 - 1;
  until LN < 0;
end;

class function TCustomGrid.CellReference(ACol, ADataRow: Integer): string;
begin
  Result := ColumnLetter(ACol) + IntToStr(ADataRow + 1);
end;

procedure TCustomGrid.SetHeaderStyle(AValue: TGridHeaderStyle);
begin
  if FHeaderStyle <> AValue then
  begin
    FHeaderStyle := AValue;
    Invalidate;
  end;
end;

procedure TCustomGrid.SetCellStyle(ACol, ADataRow: Integer; const AStyle: TGridCellStyle);
begin
  { 가상 모드는 행 객체가 없다 — OnGetCellStyle 로 답해야 한다. }
  if FDataMode <> gdmInternal then
  begin
    Exit;
  end;

  if (ADataRow < 0) or (ADataRow >= FRows.Count) or (ACol < 0) or (ACol >= FColumns.Count) then
  begin
    Exit;
  end;

  var LRow := TRowData(FRows[ADataRow]);

  { 서식이 처음 붙는 행에서만 배열을 만든다 — 서식 없는 행은 0 바이트로 둔다. }
  if Length(LRow.Styles) <= ACol then
  begin
    var LOld := Length(LRow.Styles);
    SetLength(LRow.Styles, FColumns.Count);
    for var I := LOld to High(LRow.Styles) do
    begin
      LRow.Styles[I].Clear;
    end;
  end;

  LRow.Styles[ACol] := AStyle;

  if not AStyle.IsEmpty then
  begin
    FHasCellStyles := True;
  end;

  Invalidate;
end;

function TCustomGrid.GetCellStyle(ACol, ADataRow: Integer): TGridCellStyle;
begin
  Result.Clear;

  if FDataMode <> gdmInternal then
  begin
    Exit;
  end;

  if (ADataRow < 0) or (ADataRow >= FRows.Count) or (ACol < 0) then
  begin
    Exit;
  end;

  var LRow := TRowData(FRows[ADataRow]);
  if ACol < Length(LRow.Styles) then
  begin
    Result := LRow.Styles[ACol];
  end;
end;

procedure TCustomGrid.ClearCellStyle(ACol, ADataRow: Integer);
begin
  var LEmpty: TGridCellStyle;
  LEmpty.Clear;
  SetCellStyle(ACol, ADataRow, LEmpty);
end;

procedure TCustomGrid.ClearCellStyles;
begin
  if FDataMode = gdmInternal then
  begin
    for var I := 0 to FRows.Count - 1 do
    begin
      TRowData(FRows[I]).Styles := nil;
    end;
  end;

  { 주의: 이벤트는 건드리지 않는다 — 그것은 앱이 건 것이지 이 API 가 지정한 서식이 아니다. }
  FHasCellStyles := False;
  Invalidate;
end;

function TCustomGrid.EnumSelectedCells(AProc: TProc<Integer, Integer>): Integer;
begin
  Result := 0;

  if (FDataMode <> gdmInternal) or not Assigned(AProc) then
  begin
    Exit;
  end;

  { 주의: 선택은 <뷰 좌표>다(정렬·필터·그룹이 끼면 데이터 행과 다르다). MapRow 로 옮긴다. }
  for var I := 0 to SelectedRangeCount - 1 do
  begin
    var LRange := SelectedRanges[I];

    for var LViewRow := LRange.Top to LRange.Bottom do
    begin
      var LDataRow := MapRow(LViewRow);
      if LDataRow < 0 then
      begin
        Continue;   { 그룹 머리글·소계 행 }
      end;

      for var LCol := LRange.Left to LRange.Right do
      begin
        AProc(LCol, LDataRow);
        Inc(Result);
      end;
    end;
  end;
end;

function TCustomGrid.SetSelectionStyle(const AStyle: TGridCellStyle): Integer;
var
  LStyle: TGridCellStyle;   { 주의: 클로저가 캡처하므로 var 블록에 둔다(인라인 변수 캡처 금지) }
begin
  LStyle := AStyle;

  Result := EnumSelectedCells(
    procedure(ACol, ADataRow: Integer)
    begin
      var LCur := GetCellStyle(ACol, ADataRow);
      LCur.Merge(LStyle);
      SetCellStyle(ACol, ADataRow, LCur);
    end);
end;

function TCustomGrid.ClearSelectionStyle: Integer;
begin
  Result := EnumSelectedCells(
    procedure(ACol, ADataRow: Integer)
    begin
      ClearCellStyle(ACol, ADataRow);
    end);
end;

procedure TCustomGrid.MergeCells(ACol, ARow, AColSpan, ARowSpan: Integer);
var
  LMerge: TMergeRange;
begin
  if (AColSpan < 1) or (ARowSpan < 1) then
    Exit;
  if (AColSpan = 1) and (ARowSpan = 1) then
    Exit;
  { 범위 밖 ACol/ARow 거부 — stale merge 가 PaintMergedCells 에서 OOB AV 유발 }
  if (ACol < 0) or (ACol >= FColumns.Count) or (ARow < 0) or (ARow >= FRows.Count) then
    Exit;

  LMerge.Col := ACol;
  LMerge.Row := ARow;
  LMerge.ColSpan := AColSpan;
  LMerge.RowSpan := ARowSpan;
  FMerges.Add(LMerge);
  Invalidate;
end;

procedure TCustomGrid.PaintMergedCells;
var
  LRect: TRect;
  LDataRow: Integer;
  LText: string;
  LBgColor: TColor;
  LSelected: Boolean;
  LCT, LDB: Integer;
  LCondBg, LCondFg: TColor;
  LCondStyle: TFontStyles;
begin
  { 고정 행 띠 안의 병합도 그린다 — 클립을 스크롤 영역(ContentTop)에 묶으면 거기가 빈칸이 된다. }
  LCT := FixedRowsTop;
  LDB := DataBottom;

  for var I := 0 to MergeCount - 1 do
  begin
    var LM := MergeItem(I);

    { 컬럼 축소(SetColumns/LoadFromFile/MoveColumn) 후 정리되지 않은 stale merge
      방어 — LM.Col 이 범위 밖이거나 컬럼이 숨김이면 건너뛴다 (OOB AV 차단). }
    if (LM.Col < 0) or (LM.Col >= FColumns.Count) or not FColumns[LM.Col].Visible then
      Continue;

    LRect := MergedCellRect(LM);

    { 가시 영역 체크 }
    if (LRect.Bottom <= LCT) or (LRect.Top >= LDB) then
      Continue;
    { 역전/0-크기 방어 — Merge 계산 실패 시 AV 차단 }
    if (LRect.Right <= LRect.Left) or (LRect.Bottom <= LRect.Top) then
      Continue;

    { 배경색 결정 — 주의: 셀 선택도 봐야 한다. 그리드 기본값이 smCell 이라 행 선택만 보면
      머지 셀은 어떤 선택도 그리지 않아 "클릭이 안 된다"로 보인다. }
    LSelected := ((FSelectionMode = smRow) and not MergeSpansRows(LM) and FSelectedRows.Contains(LM.Row) and
      SelectionCoversColumn(LM.Col)) or IsCellSelected(LM.Col, LM.Row);
    LSelected := LSelected and ((not FHideSelection) or Focused) and
      not IsRangeActiveCell(LM.Col, LM.Row);

    LDataRow := MapRow(LM.Row);
    var LCondMatch := EvalCellStyle(LM.Col, LDataRow, LCondBg, LCondFg, LCondStyle);

    if LSelected then
      LBgColor := FColors.Selection
    else if LCondMatch and (LCondBg <> clDefault) then
      LBgColor := LCondBg
    else if (goAlternateRows in FOptions) and (FAlternateRowInterval > 0) and
      ((LM.Row div FAlternateRowInterval) mod 2 = 1) then
      LBgColor := FColors.AltRow
    else
      LBgColor := FColors.Background;

    D2D.FillRect(LRect, LBgColor);

    { 폰트 색상 }
    var LFontColor: TColor;
    if LSelected then
      LFontColor := FColors.SelectionFont
    else if LCondMatch and (LCondFg <> clDefault) then
      LFontColor := LCondFg
    else
      LFontColor := FColors.FontColor;

    { 텍스트 그리기 }
    LText := GetCell(LM.Col, LDataRow);
    if LCondMatch and (LCondStyle <> []) then
      D2D.SetFont(Font.Name, Font.Size, fsBold in LCondStyle, fsItalic in LCondStyle);

    if (LText <> '') then
    begin
      if LText = NullMarker then
      begin
        // nsNone 은 빈 칸이다.
        if FNullStyle <> nsNone then
        begin
          if FNullStyle = nsHighlight then
            D2D.FillRect(LRect, FColors.NullBg);
          D2D.DrawTextRect(LRect, '<NULL>', FColumns[LM.Col].Alignment, FColors.NullFont);
        end;
      end
      else
      begin
        LText := FormatDisplayValue(LText, FColumns[LM.Col], LDataRow);
        D2D.DrawTextRect(LRect, LText, FColumns[LM.Col].Alignment, LFontColor);
      end;
    end;
    if LCondMatch and (LCondStyle <> []) then
      D2D.SetFont(Font.Name, Font.Size);

    { 테두리 그리드라인 — 가로만 켜는 선택지를 본다. }
    if goGridLines in FOptions then
    begin
      if not (goGridLinesHorzOnly in FOptions) then
      begin
        D2D.DrawVLine(LRect.Right - 1, LRect.Top, LRect.Bottom, FColors.GridLine);
      end;

      D2D.DrawHLine(LRect.Left, LRect.Right, LRect.Bottom - 1, FColors.GridLine);
    end;
  end;
end;

function TCustomGrid.CanShowFillHandle: Boolean;
begin
  Result := False;

  { 주의: 핸들을 띄우려면 채울 사람이 있어야 한다. 그리드는 값을 건드리지 않는다. }
  if not Assigned(FOnFillRange) then
  begin
    Exit;
  end;

  if (goReadOnly in FOptions) or FEditing then
  begin
    Exit;
  end;

  if FSelectionMode = smRow then
  begin
    Exit;
  end;

  { 불연속 선택에는 핸들을 띄우지 않는다 — 무엇을 늘릴지 규정할 수 없다. }
  Result := FSelection.RangeCount = 1;
end;

function TCustomGrid.FillHandleRect: TRect;
begin
  Result := TRect.Empty;

  if not CanShowFillHandle then
  begin
    Exit;
  end;

  var LRange := FSelection.Ranges[0];
  var LLastCol := FColumns.Count - 1;
  var LLastRow := GetRowCount - 1;

  if (LRange.Right > LLastCol) or (LRange.Bottom > LLastRow) then
  begin
    Exit;
  end;

  var LCell := CellRect(LRange.Right, LRange.Bottom);

  if LCell.IsEmpty then
  begin
    Exit;
  end;

  { 우하단 모서리에 걸치게 둔다 — 안쪽에만 두면 셀 내용과 겹쳐 읽기 나쁘다. }
  var LSize := MulDiv(FILL_HANDLE_SIZE_96, FCurrentPPI, 96);
  var LHalf := LSize div 2;

  Result := Rect(LCell.Right - 1 - LHalf, LCell.Bottom - 1 - LHalf,
    LCell.Right - 1 + LSize - LHalf, LCell.Bottom - 1 + LSize - LHalf);
end;

function TCustomGrid.FillTargetAt(AX, AY: Integer): TGridRange;
begin
  var LRow := RowAtY(AY);
  var LCol := CellColAtPos(AX, AY);

  if LCol < 0 then
  begin
    LCol := ColAtX(AX);
  end;

  var LLastRow := GetRowCount - 1;

  { 주의: 경계 밖으로 벗어나면 <b>화면 끝 칸</b>까지만 잡는다. 데이터 끝까지 뛰어 버리면
    자동 스크롤이 무의미해진다 — 한 칸씩 스크롤하며 범위가 따라 늘어나야 한다. }
  if LRow < 0 then
  begin
    if AY >= DataBottom then
    begin
      LRow := System.Math.Min(FTopRow + FVisibleRowCount, LLastRow);
    end
    else
    if AY < ContentTop then
    begin
      LRow := FTopRow;
    end
    else
      LRow := FFillSource.Top;
  end;

  if LCol < 0 then
  begin
    if AX >= DataRight then
    begin
      LCol := ColAtX(DataRight - 1);
    end
    else
    if AX < IndicatorOffset then
    begin
      LCol := ColAtX(IndicatorOffset);
    end
    else
      LCol := FFillSource.Right;

    { 화면에 컬럼이 안 잡히면 원본 자리를 유지한다. }
    if LCol < 0 then
    begin
      LCol := FFillSource.Right;
    end;
  end;

  LRow := EnsureRange(LRow, 0, LLastRow);
  LCol := EnsureRange(LCol, 0, FColumns.Count - 1);

  { 가로·세로를 함께 늘린다 — 원본과 지금 가리키는 칸을 모두 감싸는 사각형이다.
    엑셀은 축 하나로 잠그지만, 여기서는 대각선으로 끌어 한 번에 넓히는 쪽을 택했다. }
  Result := TGridRange.Create(
    System.Math.Min(FFillSource.Left, LCol), System.Math.Min(FFillSource.Top, LRow),
    System.Math.Max(FFillSource.Right, LCol), System.Math.Max(FFillSource.Bottom, LRow));
end;

procedure TCustomGrid.UpdateActiveDragTarget;
begin
  if FCellDragging then
  begin
    UpdateDragSelection;

    Exit;
  end;

  if not FFillDragging then
  begin
    Exit;
  end;

  var LNewTarget := FillTargetAt(FLastDragX, FLastDragY);

  if (LNewTarget.Left <> FFillTarget.Left) or (LNewTarget.Top <> FFillTarget.Top) or
     (LNewTarget.Right <> FFillTarget.Right) or (LNewTarget.Bottom <> FFillTarget.Bottom) then
  begin
    FFillTarget := LNewTarget;
    Invalidate;
  end;
end;

procedure TCustomGrid.DoFillRange(const ASource, ATarget: TGridRange; AShift: TShiftState);
begin
  if not Assigned(FOnFillRange) then
  begin
    Exit;
  end;

  { 주의: 앱이 채우는 값들을 묶음 하나로 감싼다. 그래야 200칸을 채워도 Ctrl+Z 한 번에
    돌아간다 — 앱이 실행취소를 신경 쓰지 않아도 되는 이유다. }
  BeginUndoBatch;
  try
    FOnFillRange(Self, ASource, ATarget, AShift);
  finally
    EndUndoBatch;
  end;
end;

procedure TCustomGrid.RecordUndo(ACol, ARow: Integer; const AOldValue, ANewValue: string);
begin
  if FUndoApplying or not FUndoEnabled or (FUndoBatchDepth = 0) then
  begin
    Exit;
  end;

  if AOldValue = ANewValue then
  begin
    Exit;
  end;

  var LEdit: TGridCellEdit;
  LEdit.Col := ACol;
  LEdit.Row := ARow;
  LEdit.OldValue := AOldValue;
  LEdit.NewValue := ANewValue;
  LEdit.HasBlob := False;

  FUndoBatch.Add(LEdit);
end;

procedure TCustomGrid.BeginUndoBatch;
begin
  if not FUndoEnabled or (FDataMode <> gdmInternal) then
  begin
    Exit;
  end;

  Inc(FUndoBatchDepth);

  if FUndoBatchDepth = 1 then
  begin
    FUndoBatch.Clear;
    FUndoBatchSteps.Clear;
  end;
end;

procedure TCustomGrid.EndUndoBatch;
begin
  if FUndoBatchDepth = 0 then
  begin
    Exit;
  end;

  Dec(FUndoBatchDepth);

  if FUndoBatchDepth > 0 then
  begin
    Exit;
  end;

  if FUndoBatchSteps.Count = 0 then
  begin
    FUndo.Push(FUndoBatch.ToArray);
    FUndoBatch.Clear;

    Exit;
  end;

  FlushUndoCells;

  if FUndoBatchSteps.Count = 1 then
  begin
    FUndo.Push(FUndoBatchSteps[0]);
  end
  else
  begin
    var LEntry := Default(TGridUndoEntry);
    LEntry.Kind := gukCompound;
    LEntry.Steps := FUndoBatchSteps.ToArray;
    FUndo.Push(LEntry);
  end;

  FUndoBatchSteps.Clear;
end;

procedure TCustomGrid.FlushUndoCells;
begin
  if FUndoBatch.Count = 0 then
  begin
    Exit;
  end;

  var LEntry := Default(TGridUndoEntry);
  LEntry.Kind := gukCells;
  LEntry.Cells := FUndoBatch.ToArray;
  FUndoBatchSteps.Add(LEntry);
  FUndoBatch.Clear;
end;

procedure TCustomGrid.PushUndoEntry(const AEntry: TGridUndoEntry);
begin
  if FUndoBatchDepth = 0 then
  begin
    FUndo.Push(AEntry);

    Exit;
  end;

  { 주의: 앞서 모인 셀 변경을 먼저 떼어 둔다 — 셀 변경은 그때의 데이터 위치를 담고 있어, 행 조작과
    순서가 섞이면 되돌릴 때 엉뚱한 행에 값이 들어간다. 되돌리기는 이 순서의 역순으로 돈다. }
  FlushUndoCells;
  FUndoBatchSteps.Add(AEntry);
end;

procedure TCustomGrid.AddToSortMap(ADataRow, AViewIndex: Integer);
begin
  var LPos := AViewIndex;

  { 정렬이 없으면 화면 순서 = 저장 순서다. 주의: 끝에 붙이면 가운데 끼운 행이 화면 맨 아래에
    나타나고 커서는 엉뚱한 행을 가리킨다(되살린 행도 마찬가지). 정렬 중이면 어디가 맞는지
    다음 정렬이 정하므로 끝에 둔다. }
  if (LPos < 0) and (FSortKeys.Count = 0) then
  begin
    LPos := ADataRow;
  end;

  if (LPos >= 0) and (LPos <= FSortMap.Count) then
  begin
    FSortMap.Insert(LPos, ADataRow);
  end
  else
  begin
    FSortMap.Add(ADataRow);
  end;
end;

function TCustomGrid.SnapshotRow(ADataRow: Integer): TGridRowSnapshot;
begin
  Result := Default(TGridRowSnapshot);
  Result.Index := ADataRow;
  Result.ViewIndex := -1;

  if (ADataRow < 0) or (ADataRow >= FRows.Count) then
  begin
    Exit;
  end;

  var LRow := TRowData(FRows[ADataRow]);
  { 주의: 배열을 <b>복사</b>해 둔다 — 참조만 들고 있으면 행이 해제될 때 같이 사라진다. }
  Result.Cells := Copy(LRow.Cells);
  Result.Blobs := Copy(LRow.Blobs);
  Result.RowHeight := LRow.RowHeight;

  { 주의: 화면 위치를 목록 앞에서부터 찾으면 행을 하나 붙일 때마다 목록 전체를 훑는다 — 수만 행을 채우면
    제곱 시간이다. 흔한 두 자리(방금 끝에 붙인 행, 정렬이 없어 번호가 곧 위치인 행)를 먼저 본다. }
  var LLast := FSortMap.Count - 1;
  if (LLast >= 0) and (FSortMap[LLast] = ADataRow) then
    Result.ViewIndex := LLast
  else
  if (ADataRow <= LLast) and (FSortMap[ADataRow] = ADataRow) then
    Result.ViewIndex := ADataRow
  else
    Result.ViewIndex := FSortMap.IndexOf(ADataRow);
  Result.TrackedInsert := Assigned(FChangeTracker) and (FChangeTracker.GetRowState(ADataRow) = rsInserted);
end;

procedure TCustomGrid.RestoreRow(const ASnapshot: TGridRowSnapshot);
begin
  DataChanged;

  var LIndex := ASnapshot.Index;
  if LIndex < 0 then
  begin
    LIndex := 0;
  end;

  if LIndex > FRows.Count then
  begin
    LIndex := FRows.Count;
  end;

  InsertRowAt(LIndex, ASnapshot.ViewIndex);

  if (LIndex >= 0) and (LIndex < FRows.Count) then
  begin
    var LRow := TRowData(FRows[LIndex]);
    LRow.Cells := Copy(ASnapshot.Cells);
    LRow.Blobs := Copy(ASnapshot.Blobs);
    LRow.RowHeight := ASnapshot.RowHeight;

    if ASnapshot.TrackedInsert and Assigned(FChangeTracker) then
    begin
      FChangeTracker.TrackRowInserted(LIndex);
    end;
  end;
end;

procedure TCustomGrid.RestoreRows(const ASnapshots: TArray<TGridRowSnapshot>);
begin
  { 주의: 행마다 RestoreRow 를 부르면 FSortMap 전체 시프트·FRows.Insert·추적기 딕셔너리 재구성이
    행마다 돌아 k 행 되살리기가 O(k·n) 이다(10만 행 중 1만 행이 3.6초).
    삭제(DeleteRowsCore)와 짝을 맞춰 한 번에 끼운다. 결과는 배열 순서대로 RestoreRow 를 부른 것과
    같아야 한다(되살린 행의 화면 위치까지). }
  DataChanged;

  if (FDataMode <> gdmInternal) or (Length(ASnapshots) = 0) then
  begin
    Exit;
  end;

  var LOldCount := FRows.Count;
  var LCount := Length(ASnapshots);

  { 빠른 길은 인덱스가 오름차순이고 그 시점 범위 안일 때만이다 — 그래야 각 행의 최종 위치가 곧
    스냅숏의 인덱스다. 아니면(손으로 만든 기록 등) 한 행씩 되살린다. }
  for var I := 0 to LCount - 1 do
  begin
    var LIdx := ASnapshots[I].Index;
    if (LIdx < 0) or (LIdx > LOldCount + I) or ((I > 0) and (LIdx <= ASnapshots[I - 1].Index)) then
    begin
      for var LSnap in ASnapshots do
      begin
        RestoreRow(LSnap);
      end;

      Exit;
    end;
  end;

  HideEditor(False);

  { 옛 행 j 의 새 번호 = j + (스냅숏 i 앞에 끼워질 옛 행 수 Index[i] - i 가 j 이하인 i 의 수).
    그 값은 i 를 따라 줄지 않으므로 한 번 훑어 구한다. }
  var LNewOf: TArray<Integer>;
  SetLength(LNewOf, LOldCount);
  var LBefore := 0;
  for var J := 0 to LOldCount - 1 do
  begin
    while (LBefore < LCount) and (ASnapshots[LBefore].Index - LBefore <= J) do
    begin
      Inc(LBefore);
    end;

    LNewOf[J] := J + LBefore;
  end;

  { FRows — 뒤에서부터 채워 옛 행을 제자리로 민다. }
  var LTotal := LOldCount + LCount;
  FRows.OwnsObjects := False;
  try
    FRows.Count := LTotal;
    var LSrc := LOldCount - 1;
    var LSnapIdx := LCount - 1;
    for var LDst := LTotal - 1 downto 0 do
    begin
      if (LSnapIdx >= 0) and (ASnapshots[LSnapIdx].Index = LDst) then
      begin
        var LRow := TRowData.Create;
        LRow.Cells := Copy(ASnapshots[LSnapIdx].Cells);
        LRow.Blobs := Copy(ASnapshots[LSnapIdx].Blobs);
        LRow.RowHeight := ASnapshots[LSnapIdx].RowHeight;
        FRows[LDst] := LRow;
        Dec(LSnapIdx);
      end
      else
      begin
        FRows[LDst] := FRows[LSrc];
        Dec(LSrc);
      end;
    end;
  finally
    FRows.OwnsObjects := True;
  end;

  { FSortMap — 옛 항목은 새 번호로 옮기고, 되살린 행은 한 행씩 끼웠을 때의 자리에 둔다.
    k 번째 삽입 위치는 그 시점 목록 기준이므로, 뒤의 삽입부터 거꾸로 「남은 빈칸 중 p 번째」를
    차지시키면 최종 자리가 나온다(빈칸 수는 펜윅 트리로 센다). }
  var LMapOld := FSortMap.Count;
  var LMapTotal := LMapOld + LCount;
  var LPositions: TArray<Integer>;
  SetLength(LPositions, LCount);
  for var I := 0 to LCount - 1 do
  begin
    var LPos := ASnapshots[I].ViewIndex;
    if (LPos < 0) and (FSortKeys.Count = 0) then
    begin
      LPos := ASnapshots[I].Index;
    end;

    if (LPos < 0) or (LPos > LMapOld + I) then
    begin
      LPos := LMapOld + I;
    end;

    LPositions[I] := LPos;
  end;

  var LFenwick: TArray<Integer>;
  SetLength(LFenwick, LMapTotal + 1);
  for var I := 1 to LMapTotal do
  begin
    Inc(LFenwick[I]);
    var LParent := I + (I and -I);
    if LParent <= LMapTotal then
    begin
      Inc(LFenwick[LParent], LFenwick[I]);
    end;
  end;

  var LTopBit := 1;
  while LTopBit * 2 <= LMapTotal do
  begin
    LTopBit := LTopBit * 2;
  end;

  var LSlotOwner: TArray<Integer>;
  SetLength(LSlotOwner, LMapTotal);
  for var I := 0 to LMapTotal - 1 do
  begin
    LSlotOwner[I] := -1;
  end;

  for var I := LCount - 1 downto 0 do
  begin
    // 빈칸 중 LPositions[I] 번째(0 부터) — 누적합이 그 값 이하인 가장 긴 접두사 바로 다음 칸.
    var LRemain := LPositions[I];
    var LPos := 0;
    var LBit := LTopBit;
    while LBit > 0 do
    begin
      var LNext := LPos + LBit;
      if (LNext <= LMapTotal) and (LFenwick[LNext] <= LRemain) then
      begin
        LPos := LNext;
        Dec(LRemain, LFenwick[LNext]);
      end;

      LBit := LBit shr 1;
    end;

    LSlotOwner[LPos] := I;
    var P := LPos + 1;
    while P <= LMapTotal do
    begin
      Dec(LFenwick[P]);
      P := P + (P and -P);
    end;
  end;

  var LNewMap: TArray<Integer>;
  SetLength(LNewMap, LMapTotal);
  var LOldPos := 0;
  for var I := 0 to LMapTotal - 1 do
  begin
    if LSlotOwner[I] >= 0 then
    begin
      LNewMap[I] := ASnapshots[LSlotOwner[I]].Index;
    end
    else
    begin
      var LData := FSortMap[LOldPos];
      Inc(LOldPos);
      if (LData >= 0) and (LData < LOldCount) then
      begin
        LData := LNewOf[LData];
      end
      else
      if LData >= LOldCount then
      begin
        // 옛 행 수 이상을 가리키는 항목은 모든 삽입 위치보다 뒤다(한 행씩 밀던 때와 같다).
        LData := LData + LCount;
      end;

      LNewMap[I] := LData;
    end;
  end;

  FSortMap.Clear;
  FSortMap.AddRange(LNewMap);

  { 머지 — 행마다 InsertRowAt 과 같은 규칙. 머지는 보통 몇 개라 행 수와 곱해도 싸다. }
  if FMerges.Count > 0 then
  begin
    for var LSnap in ASnapshots do
    begin
      var LIndex := LSnap.Index;
      for var I := 0 to FMerges.Count - 1 do
      begin
        var LM := FMerges[I];
        if (LIndex >= LM.Row) and (LIndex < LM.Row + LM.RowSpan) then
        begin
          Inc(LM.RowSpan);
          FMerges[I] := LM;
        end
        else
        if LIndex <= LM.Row then
        begin
          Inc(LM.Row);
          FMerges[I] := LM;
        end;
      end;
    end;
  end;

  if Assigned(FChangeTracker) then
  begin
    var LIndexes: TArray<Integer>;
    SetLength(LIndexes, LCount);
    for var I := 0 to LCount - 1 do
    begin
      LIndexes[I] := ASnapshots[I].Index;
    end;

    FChangeTracker.InsertRows(LIndexes);

    for var LSnap in ASnapshots do
    begin
      if LSnap.TrackedInsert then
      begin
        FChangeTracker.TrackRowInserted(LSnap.Index);
      end;
    end;
  end;

  if HasActiveFilters and (FUpdateCount = 0) then
  begin
    RebuildFilterMap;
  end;

  if FUpdateCount = 0 then
  begin
    if UseDisplayRows then
    begin
      RebuildRows;
    end;

    UpdateScrollBars;
    Invalidate;
  end;
end;

procedure TCustomGrid.RecordRowsDeleted(const ARows: TArray<TGridRowSnapshot>);
begin
  if FUndoApplying or (not FUndoEnabled) or (FDataMode <> gdmInternal) then
  begin
    Exit;
  end;

  var LEntry := Default(TGridUndoEntry);
  LEntry.Kind := gukRowsDeleted;
  LEntry.Rows := ARows;
  PushUndoEntry(LEntry);
end;

procedure TCustomGrid.RecordRowInserted(ADataRow: Integer);
begin
  if FUndoApplying or (not FUndoEnabled) or (FDataMode <> gdmInternal) then
  begin
    Exit;
  end;

  { 주의: <b>묶음 갱신(BeginUpdate) 안에서 넣은 행은 쌓지 않는다</b> — 그것은 데이터를 채우는 코드다.
    쌓으면 적재 직후의 Ctrl+Z 가 방금 채운 행을 지운다. 사용자의 조작으로 여러 행을 넣는 경우(붙여넣기 등)는
    실행 취소 묶음(BeginUndoBatch)으로 감싸므로 그대로 쌓인다. }
  if (FUpdateCount > 0) and (FUndoBatchDepth = 0) then
  begin
    { 주의: 쌓지 않은 삽입이 <b>가운데</b>에 들어가면 그 뒤 행의 번호가 밀려, 쌓여 있던 기록이 다른 행을 가리킨다.
      맨 끝에 붙는 것은 앞의 번호를 건드리지 않으므로 그대로 둔다. }
    if ADataRow < FRows.Count - 1 then
    begin
      FUndo.Clear;
    end;

    Exit;
  end;

  var LEntry := Default(TGridUndoEntry);
  LEntry.Kind := gukRowsInserted;
  LEntry.Rows := [SnapshotRow(ADataRow)];
  PushUndoEntry(LEntry);
end;

procedure TCustomGrid.RecordRowMoved(AFrom, ATo: Integer);
begin
  if FUndoApplying or (not FUndoEnabled) or (FDataMode <> gdmInternal) then
  begin
    Exit;
  end;

  var LEntry := Default(TGridUndoEntry);
  LEntry.Kind := gukRowMoved;
  LEntry.FromIndex := AFrom;
  LEntry.ToIndex := ATo;
  PushUndoEntry(LEntry);
end;

procedure TCustomGrid.ApplyUndoEntry(const AEntry: TGridUndoEntry; AUndoing: Boolean);
begin
  case AEntry.Kind of
    gukCompound:
      begin
        BeginUpdate;
        try
          { 되돌릴 때는 일어난 역순, 다시할 때는 일어난 순서 그대로. }
          if AUndoing then
          begin
            for var I := High(AEntry.Steps) downto 0 do
            begin
              ApplyUndoEntry(AEntry.Steps[I], True);
            end;
          end
          else
          begin
            for var I := 0 to High(AEntry.Steps) do
            begin
              ApplyUndoEntry(AEntry.Steps[I], False);
            end;
          end;
        finally
          EndUpdate;
        end;
      end;

    gukCells:
      begin
        ApplyUndoBatch(AEntry.Cells, AUndoing);
      end;

    gukRowsDeleted:
      begin
        FUndoApplying := True;
        BeginUpdate;
        try
          if AUndoing then
          begin
            RestoreRows(AEntry.Rows);
          end
          else
          begin
            { 다시 지운다 — 한 번에 압축한다(행마다 DeleteRow 면 O(k·n)). 인덱스는 모두 삭제
              직전 기준이라 큰 것부터 하나씩 지운 결과와 같다. }
            var LIdx: TArray<Integer>;
            SetLength(LIdx, Length(AEntry.Rows));
            for var I := 0 to High(AEntry.Rows) do
            begin
              LIdx[I] := AEntry.Rows[I].Index;
            end;

            DeleteRowsCore(NormalizeDeleteRows(LIdx));
          end;
        finally
          EndUpdate;
          FUndoApplying := False;
        end;
      end;

    gukRowsInserted:
      begin
        FUndoApplying := True;
        BeginUpdate;
        try
          if AUndoing then
          begin
            for var I := High(AEntry.Rows) downto 0 do
            begin
              DeleteRow(AEntry.Rows[I].Index);
            end;
          end
          else
          begin
            for var I := 0 to High(AEntry.Rows) do
            begin
              RestoreRow(AEntry.Rows[I]);
            end;
          end;
        finally
          EndUpdate;
          FUndoApplying := False;
        end;
      end;

    gukRowMoved:
      begin
        FUndoApplying := True;
        try
          if AUndoing then
          begin
            MoveRow(AEntry.ToIndex, AEntry.FromIndex);
          end
          else
          begin
            MoveRow(AEntry.FromIndex, AEntry.ToIndex);
          end;
        finally
          FUndoApplying := False;
        end;
      end;
  end;
end;

procedure TCustomGrid.ApplyUndoCell(ACol, ARow: Integer; const AValue: string);
begin
  { 주의: 추적기를 맞추지 않으면 되돌린 셀이 여전히 「수정됨」으로 남아 저장 때 UPDATE 가 나간다.
    원래 값으로 돌아가면 추적기가 알아서 항목을 지운다. }
  if Assigned(FChangeTracker) and (ARow >= 0) then
  begin
    FChangeTracker.TrackCellChange(ACol, ARow, GetCell(ACol, ARow), AValue);
  end;

  SetCell(ACol, ARow, AValue);
end;

procedure TCustomGrid.ApplyUndoBlob(ACol, ARow: Integer; const AData: TBytes);
begin
  if (FDataMode <> gdmInternal) or (ARow < 0) or (ARow >= FRows.Count) or (ACol < 0) or
     (ACol >= FColumns.Count) then
  begin
    Exit;
  end;

  var LRow := TRowData(FRows[ARow]);
  if Length(LRow.Blobs) <= ACol then
  begin
    SetLength(LRow.Blobs, FColumns.Count);
  end;

  LRow.Blobs[ACol] := AData;
end;

procedure TCustomGrid.ApplyUndoBatch(const ABatch: TGridUndoBatch; AUseOld: Boolean);
begin
  FUndoApplying := True;
  BeginUpdate;
  try
    { 주의: 묶음 안에서 같은 셀이 여러 번 바뀌었을 수 있다 — 되돌릴 때는 역순으로 써야 맨 처음
      값이 남는다. }
    if AUseOld then
    begin
      for var I := High(ABatch) downto 0 do
      begin
        if ABatch[I].HasBlob then
        begin
          ApplyUndoBlob(ABatch[I].Col, ABatch[I].Row, ABatch[I].OldBlob);
        end;

        ApplyUndoCell(ABatch[I].Col, ABatch[I].Row, ABatch[I].OldValue);
      end;
    end
    else
    begin
      for var I := 0 to High(ABatch) do
      begin
        if ABatch[I].HasBlob then
        begin
          ApplyUndoBlob(ABatch[I].Col, ABatch[I].Row, ABatch[I].NewBlob);
        end;

        ApplyUndoCell(ABatch[I].Col, ABatch[I].Row, ABatch[I].NewValue);
      end;
    end;
  finally
    EndUpdate;
    FUndoApplying := False;
  end;
end;

function TCustomGrid.CanUndo: Boolean;
begin
  Result := FUndoEnabled and (FDataMode = gdmInternal) and FUndo.CanUndo;
end;

function TCustomGrid.CanRedo: Boolean;
begin
  Result := FUndoEnabled and (FDataMode = gdmInternal) and FUndo.CanRedo;
end;

procedure TCustomGrid.ClearUndo;
begin
  FUndo.Clear;
end;

function TCustomGrid.Undo: Boolean;
begin
  Result := False;

  if not CanUndo then
  begin
    Exit;
  end;

  if FEditing then
  begin
    HideEditor(False);
  end;

  var LEntry: TGridUndoEntry;

  if not FUndo.PopUndo(LEntry) then
  begin
    Exit;
  end;

  ApplyUndoEntry(LEntry, True);

  Result := True;
end;

procedure TCustomGrid.EditUndo;
begin
  Undo;
end;

procedure TCustomGrid.EditRedo;
begin
  Redo;
end;

function TCustomGrid.Redo: Boolean;
begin
  Result := False;

  if not CanRedo then
  begin
    Exit;
  end;

  if FEditing then
  begin
    HideEditor(False);
  end;

  var LEntry: TGridUndoEntry;

  if not FUndo.PopRedo(LEntry) then
  begin
    Exit;
  end;

  ApplyUndoEntry(LEntry, False);

  Result := True;
end;

procedure TCustomGrid.PaintFillHandle;
begin
  var LClip := Rect(0, FixedRowsTop, DataRight, DataBottom);

  if LClip.IsEmpty then
  begin
    Exit;
  end;

  D2D.PushClip(LClip);
  try
    { 드래그 중인 대상 범위 윤곽 — 어디까지 번질지 보여 준다. }
    if FFillDragging then
    begin
      var LA := CellRect(FFillTarget.Left, FFillTarget.Top);
      var LB := CellRect(FFillTarget.Right, FFillTarget.Bottom);
      var LRect := Rect(System.Math.Min(LA.Left, LB.Left), System.Math.Min(LA.Top, LB.Top),
        System.Math.Max(LA.Right, LB.Right), System.Math.Max(LA.Bottom, LB.Bottom));

      if not LRect.IsEmpty then
      begin
        D2D.DrawDashedRect(LRect, FColors.FocusRect, MulDiv(4, FCurrentPPI, 96), 1.0,
          System.Math.Max(1, MulDiv(1, FCurrentPPI, 96)));
      end;
    end;

    var LHandle := FillHandleRect;

    if not LHandle.IsEmpty then
    begin
      D2D.FillRect(LHandle, FColors.FocusRect);
      D2D.DrawRect(LHandle, FColors.Background, 1.0, 1.0);
    end;
  finally
    D2D.PopClip;
  end;
end;

procedure TCustomGrid.PaintFixedSeparators(ATop, ABottom: Integer);
begin
  if ABottom <= ATop then
  begin
    Exit;
  end;

  if HasFixedSlots(gfkLeft) then
  begin
    D2D.DrawVLine(IndicatorOffset + FixedColsWidth - 1, ATop, ABottom,
      FColors.HeaderLine, 1.0, Sc96(LINE_W_96));
  end;

  if HasFixedSlots(gfkRight) then
  begin
    { 좌측과 대칭 — 경계선을 안쪽(왼쪽)에 긋는다. }
    D2D.DrawVLine(DataRight - FixedColsRightWidth, ATop, ABottom,
      FColors.HeaderLine, 1.0, Sc96(LINE_W_96));
  end;
end;

procedure TCustomGrid.PaintDetailRow(ARow, AY: Integer);
begin
  var LD := D2D;
  var LH := GetActualRowHeight(ARow);
  var LDR := FDisplayRows[ARow];
  var LIsHeader := LDR.Kind = drDetailHeader;
  var LDR2 := DataRight;

  var LBg := FColors.Background;

  if LIsHeader then
  begin
    LBg := FColors.HeaderBg;
  end;

  LD.FillRect(Rect(0, AY, LDR2, AY + LH), LBg);

  { 들여쓴 왼쪽 여백에 세로선 — 디테일임을 알아보게 한다. }
  var LIndentX := IndicatorOffset + MulDiv(FDetailIndent, FCurrentPPI, 96);
  LD.DrawVLine(LIndentX - 1, AY, AY + LH, FColors.GridLine);

  var LSelVisible := (not FHideSelection) or Focused;

  for var LSlot in SlotsForRow(ARow) do
  begin
    var LX := IndicatorOffset - FScrollLeft + LSlot.X;

    if (LX + LSlot.Width <= IndicatorOffset) or (LX >= LDR2) then
    begin
      Continue;
    end;

    var LRect := Rect(LX, AY, LX + LSlot.Width, AY + LH);
    var LColor := FColors.FontColor;
    var LText := '';

    if LIsHeader then
    begin
      LText := FDetailColumns[LSlot.Col].Title;
      LColor := FColors.HeaderFont;
    end
    else
    begin
      LText := DetailCellText(LDR.DataRow, LDR.DetailRow, LSlot.Col);
    end;

    { 선택 표시는 마스터와 같은 규칙을 쓴다. }
    if not LIsHeader and IsCellSelected(LSlot.Col, ARow) and LSelVisible then
    begin
      LD.FillRect(LRect, FColors.Selection);
      LColor := FColors.SelectionFont;
    end;

    LD.DrawTextRect(LRect, LText, FDetailColumns[LSlot.Col].Alignment, LColor);

    if (goGridLines in FOptions) and not (goGridLinesHorzOnly in FOptions) then
    begin
      LD.DrawVLine(LRect.Right - 1, AY, AY + LH, FColors.GridLine);
    end;
  end;

  LD.DrawHLine(0, LDR2, AY + LH - 1, FColors.GridLine);
end;

function TCustomGrid.DetailToggleRect(AVisualRow: Integer): TRect;
begin
  Result := TRect.Empty;

  if not HasDetails or IsDetailRow(AVisualRow) then
  begin
    Exit;
  end;

  var LDataRow := MapRow(AVisualRow);

  if (LDataRow < 0) or (DetailRowCount(LDataRow) = 0) then
  begin
    Exit;
  end;

  var LSize := MulDiv(DETAIL_TOGGLE_SIZE_96, FCurrentPPI, 96);
  var LPad := MulDiv(2, FCurrentPPI, 96);
  var LTop := RowTop(AVisualRow);
  var LH := GetActualRowHeight(AVisualRow);

  Result := Rect(LPad, LTop + (LH - LSize) div 2, LPad + LSize, LTop + (LH + LSize) div 2);
end;

function TCustomGrid.DetailToggleAt(AX, AY: Integer): Integer;
begin
  Result := -1;

  if not HasDetails or (AY < FixedRowsTop) or (AY >= DataBottom) then
  begin
    Exit;
  end;

  var LRow := RowAtY(AY);

  if LRow < 0 then
  begin
    Exit;
  end;

  var LR := DetailToggleRect(LRow);

  if not LR.IsEmpty and PtInRect(LR, Point(AX, AY)) then
  begin
    Result := LRow;
  end;
end;

function TCustomGrid.MergeSpansRows(const AMerge: TMergeRange): Boolean;
begin
  { 다중 줄 배치에서 RowSpan 은 한 행 안의 줄 수다. }
  Result := (AMerge.RowSpan > 1) and (RowLineCount = 1);
end;

function TCustomGrid.RowFrameParts(ARow: Integer): TArray<TRect>;
begin
  Result := nil;

  var LTop := RowTop(ARow);
  var LBottom := LTop + GetActualRowHeight(ARow) - PreviewBandHeight(ARow);
  var LScrollLeft := IndicatorOffset + FixedColsWidth;
  var LScrollRight := DataRight - FixedColsRightWidth;

  { 주의: 가로 끝은 <b>보이는 열의 양 끝</b>이다 — 클립 폭으로 잡으면 열 합계가 화면보다 좁을 때
    빈 자리까지 두르게 된다. 스크롤 열은 고정 열 밑으로 들어간 만큼 잘라, 병합 열이 만든 틈이
    고정 열 위에 생기지 않게 한다. }
  for var LSlot in CellSlots do
  begin
    var LMerge: TMergeRange;
    if (MergeCount > 0) and FindMerge(LSlot.Col, ARow, LMerge) and MergeSpansRows(LMerge) then
    begin
      Continue;
    end;

    var LLeft := SlotScreenX(LSlot);
    var LRight := LLeft + LSlot.Width;

    if LSlot.Fixed = gfkNone then
    begin
      LLeft := System.Math.Max(LLeft, LScrollLeft);
      if FixedColsRightWidth > 0 then
      begin
        LRight := System.Math.Min(LRight, LScrollRight);
      end;
    end;

    if LRight <= LLeft then
    begin
      Continue;
    end;

    { 앞 구간에 닿거나 겹치면(다중 줄의 다른 줄) 잇는다. }
    var LLast := High(Result);
    if (LLast >= 0) and (LLeft <= Result[LLast].Right) and (LRight >= Result[LLast].Left) then
    begin
      Result[LLast].Left := System.Math.Min(Result[LLast].Left, LLeft);
      Result[LLast].Right := System.Math.Max(Result[LLast].Right, LRight);
    end
    else
    begin
      Result := Result + [Rect(LLeft, LTop, LRight, LBottom)];
    end;
  end;
end;

procedure TCustomGrid.PaintFocusCell;
begin
  { 앱이 테두리를 끈 표 — smRow 처럼 선택 배경만으로 「지금 이 줄」이 전해지는 자리다.
    주의: 색으로는 끌 수 없어서(선택된 줄에서는 SelectionFont 를 쓰므로 배경색과 맞추면
    글자까지 사라진다) 스위치로 연다. }
  if goHideFocusRect in FOptions then
  begin
    Exit;
  end;

  { 편집 중이면 에디터가 그 자리를 덮는다. }
  if FEditing then
  begin
    Exit;
  end;

  { 선택 표시 규칙과 같게 간다 — 둘이 갈라지면 선택은 보이는데 포커스는 안 보이는 상태가 생긴다. }
  if FHideSelection and not Focused then
  begin
    Exit;
  end;

  if (FCol < 0) or (FCol >= FColumns.Count) or not FColumns[FCol].Visible then
  begin
    Exit;
  end;

  if (FRow < 0) or (FRow >= GetRowCount) then
  begin
    Exit;
  end;

  if IsGrouped and IsGroupRow(FRow) then
  begin
    Exit;
  end;

  { 주의: 테두리 두께만큼 들인 클립 — 이유는 <c>FrameClip</c> 설명 참고. }
  var LClip := FrameClip;

  if LClip.IsEmpty then
  begin
    Exit;
  end;

  { 줄을 고르는 표에서는 그 줄의 높이 — CellRect 는 병합의 첫 칸이면 병합 전체를 돌려준다. }
  var LRect := CellRect(FCol, FRow);

  if FSelectionMode = smRow then
  begin
    LRect.Top := RowTop(FRow);
    LRect.Bottom := LRect.Top + GetActualRowHeight(FRow) - PreviewBandHeight(FRow);
  end;

  if LRect.IsEmpty or (LRect.Bottom <= LClip.Top) or (LRect.Top >= LClip.Bottom) then
  begin
    Exit;
  end;

  { 주의: <b>고르는 단위가 줄이면 테두리도 줄을 두른다.</b> <c>smRow</c> 인데 칸 하나만
    둘러 두면 <b>고른 것</b>(행 전체)과 <b>표시된 것</b>(칸 하나)이 어긋나, 사용자는
    그 칸만 무슨 뜻이 있는 줄로 읽는다. }
  var LParts: TArray<TRect> := [LRect];

  if FSelectionMode = smRow then
  begin
    LParts := RowFrameParts(FRow);
  end;

  { 선택 배경 위에 그릴 때는 회색 테두리가 묻힌다 — 선택 글자색이 그 배경에서 읽히도록
    고른 색이므로 그것을 쓴다. }
  var LColor := FColors.FocusRect;

  if IsCellSelected(FCol, FRow) or
     ((FSelectionMode = smRow) and FSelectedRows.Contains(FRow) and SelectionCoversColumn(FCol)) then
  begin
    LColor := FColors.SelectionFont;
  end;

  D2D.PushClip(LClip);
  try
    for var LPart in LParts do
    begin
      { 주의: <b>네 변을 모두 테두리 안쪽으로 물린다.</b> 오른쪽·아래만 <c>-1</c> 로 당기면
        데이터 영역 경계에 닿는 왼쪽·위 변이 나중에 그려지는 컨트롤 테두리에 덮여 —
        첫 열에서 <b>왼쪽 변이 사라진다</b>. }
      D2D.DrawRect(Rect(
        System.Math.Max(LPart.Left, LClip.Left),
        System.Math.Max(LPart.Top, LClip.Top),
        System.Math.Min(LPart.Right - 1, LClip.Right),
        System.Math.Min(LPart.Bottom - 1, LClip.Bottom)), LColor, 1.0,
        System.Math.Max(1, MulDiv(1, FCurrentPPI, 96)));
    end;
  finally
    D2D.PopClip;
  end;
end;

function TCustomGrid.FrameClip: TRect;
begin
  { 테두리는 폭 1(논리)로 그린다 — DrawRect 가 반폭을 안으로 들이므로 실제로 먹는 것은
    1px 이다. DPI 를 따라 굵어지므로 여기서도 같은 식으로 잰다. }
  var LThick := System.Math.Max(1, MulDiv(1, FCurrentPPI, 96));
  var LEdges := FBorderEdges;

  if goBorder in FOptions then
  begin
    LEdges := [beTop, beBottom, beLeft, beRight];
  end;

  { 스크롤 막대·헤더·바닥줄이 사이에 있는 변은 테두리에 닿지 않으므로 들이지 않는다. }
  Result := Rect(0, FixedRowsTop, DataRight, DataBottom);

  if beLeft in LEdges then
  begin
    Result.Left := LThick;
  end;

  if beTop in LEdges then
  begin
    Result.Top := System.Math.Max(Result.Top, LThick);
  end;

  if beRight in LEdges then
  begin
    Result.Right := System.Math.Min(Result.Right, ClientWidth - LThick);
  end;

  if beBottom in LEdges then
  begin
    Result.Bottom := System.Math.Min(Result.Bottom, ClientHeight - LThick);
  end;
end;

procedure TCustomGrid.PaintSelectionBorder;
begin
  if not IsRangeSelect then
  begin
    Exit;
  end;

  { 셀 하나뿐이면 테두리가 오히려 지저분하다 — 선택 배경만으로 충분하다. }
  if FSelection.CellCount <= 1 then
  begin
    Exit;
  end;

  { 주의: 포커스 사각과 같은 이유로 테두리 두께만큼 들인다(<c>FrameClip</c> 설명 참고) —
    범위 선택도 첫 열·첫 행에 닿으면 그 변이 덮인다. }
  var LClip := FrameClip;

  if LClip.IsEmpty then
  begin
    Exit;
  end;

  var LThick := MulDiv(2, FCurrentPPI, 96);
  var LLastCol := FColumns.Count - 1;
  var LLastRow := GetRowCount - 1;

  D2D.PushClip(LClip);
  try
    for var I := 0 to FSelection.RangeCount - 1 do
    begin
      var LR := FSelection.Ranges[I];

      { 컬럼 범위는 실제 존재하는 것으로 좁힌다. 행은 화면 밖이어도 CellRect 가
        음수/큰 Y 를 돌려주므로 클립이 알아서 잘라 준다. }
      var LLeft := System.Math.Max(0, LR.Left);
      var LRight := System.Math.Min(LLastCol, LR.Right);
      var LTop := System.Math.Max(0, LR.Top);
      var LBottom := System.Math.Min(LLastRow, LR.Bottom);

      if (LLeft > LRight) or (LTop > LBottom) then
      begin
        Continue;
      end;

      var LA := CellRect(LLeft, LTop);
      var LB := CellRect(LRight, LBottom);

      var LRect := Rect(System.Math.Min(LA.Left, LB.Left), System.Math.Min(LA.Top, LB.Top),
        System.Math.Max(LA.Right, LB.Right), System.Math.Max(LA.Bottom, LB.Bottom));

      if LRect.IsEmpty then
      begin
        Continue;
      end;

      { 테두리에 닿는 변을 안쪽으로 물린다 — 굵기가 2 라 그만큼 더 들인다. }
      LRect.Left := System.Math.Max(LRect.Left, LClip.Left);
      LRect.Top := System.Math.Max(LRect.Top, LClip.Top);
      LRect.Right := System.Math.Min(LRect.Right, LClip.Right);
      LRect.Bottom := System.Math.Min(LRect.Bottom, LClip.Bottom);

      if (LRect.Right <= LRect.Left) or (LRect.Bottom <= LRect.Top) then
      begin
        Continue;
      end;

      D2D.DrawRect(LRect, FColors.FocusRect, 1.0, LThick);
    end;
  finally
    D2D.PopClip;
  end;
end;

procedure TCustomGrid.SetNullStyle(AValue: TNullStyle);
begin
  if FNullStyle <> AValue then
  begin
    FNullStyle := AValue;
    Invalidate;
  end;
end;

procedure TCustomGrid.UnmergeCells(ACol, ARow: Integer);
begin
  for var I := FMerges.Count - 1 downto 0 do
  begin
    if (FMerges[I].Col = ACol) and (FMerges[I].Row = ARow) then
    begin
      FMerges.Delete(I);
      Invalidate;
      Exit;
    end;
  end;
end;

function TCustomGrid.GroupedColumn(AIndex: Integer): Integer;
begin
  if (AIndex < 0) or (AIndex >= FGroupColumns.Count) then
  begin
    Exit(-1);
  end;

  Result := FGroupColumns[AIndex];
end;

function GridIsChecked(const AText: string): Boolean;
begin
  Result := (AText = '1') or SameText(AText, 'true') or SameText(AText, 'YES');
end;

{ 컬럼을 배치 저장에서 식별할 키. DataField 가 정본이고, 없으면 제목, 그것도 없으면
  위치로 떨어진다(위치 폴백은 컬럼 구성이 바뀌면 어긋날 수 있다 — DataField 를 권장). }
function GridColumnKey(AColumn: TGridColumn; AIndex: Integer): string;
begin
  if AColumn.DataField <> '' then
  begin
    Exit(AColumn.DataField);
  end;

  if AColumn.Title <> '' then
  begin
    Exit(AColumn.Title);
  end;

  Result := Format('#%d', [AIndex]);
end;

{ 주의: 루프 안에서 만드는 클로저는 이 팩토리를 거친다 — 루프 변수를 직접 캡처하면 반복마다
  같은 슬롯을 공유해 마지막 컬럼 하나에만 붙는다(D13 캡처 함정). }
function MakeColumnToggleProc(AColumn: TGridColumn): TMenuClickEvent;
begin
  Result :=
    procedure(ASender: TObject)
    begin
      AColumn.Visible := not AColumn.Visible;
    end;
end;

function TCustomGrid.SaveLayout: string;
begin
  var LRoot := TJsonObject.Create;
  try
    LRoot.I['version'] := 1;

    var LCols := LRoot.A['columns'];
    for var I := 0 to FColumns.Count - 1 do
    begin
      var LCol := FColumns[I];
      var LObj := LCols.AddObject;
      LObj.S['key'] := GridColumnKey(LCol, I);
      LObj.I['width'] := LCol.Width;
      LObj.B['visible'] := LCol.Visible;
      LObj.I['index'] := I;
    end;

    var LSort := LRoot.A['sort'];
    for var I := 0 to FSortKeys.Count - 1 do
    begin
      var LKey := FSortKeys[I];
      if (LKey.ColIndex < 0) or (LKey.ColIndex >= FColumns.Count) then
      begin
        Continue;
      end;

      var LObj := LSort.AddObject;
      LObj.S['key'] := GridColumnKey(FColumns[LKey.ColIndex], LKey.ColIndex);
      LObj.I['order'] := Ord(LKey.Order);
    end;

    var LGroups := LRoot.A['groups'];
    for var I := 0 to FGroupColumns.Count - 1 do
    begin
      var LIdx := FGroupColumns[I];
      if (LIdx >= 0) and (LIdx < FColumns.Count) then
      begin
        LGroups.Add(GridColumnKey(FColumns[LIdx], LIdx));
      end;
    end;

    Result := LRoot.ToJSON;
  finally
    LRoot.Free;
  end;
end;

procedure TCustomGrid.LoadLayout(const AJson: string);
begin
  if Trim(AJson) = '' then
  begin
    Exit;
  end;

  var LRoot := TJsonHelper.TryParseObj(AJson);
  if LRoot = nil then
  begin
    Exit;
  end;
  try
    { 키 → 현재 컬럼 인덱스. 저장 시점과 컬럼 구성이 달라도 이름으로 다시 맞춘다. }
    var LMap := TDictionary<string, Integer>.Create;
    try
      for var I := 0 to FColumns.Count - 1 do
      begin
        LMap.AddOrSetValue(GridColumnKey(FColumns[I], I), I);
      end;

      var LCols := LRoot.PathArr('columns');
      if Assigned(LCols) then
      begin
        { ①먼저 폭·표시 여부를 적용한다. 순서는 Index 를 옮기면서 컬렉션이 재배치되므로
          모든 값을 읽은 뒤 ②에서 따로 처리한다. }
        var LOrder := TList<TPair<Integer, Integer>>.Create;   { (원하는 자리, 현재 인덱스) }
        try
          for var LI := 0 to LCols.Count - 1 do
          begin
            if (LCols.Types[LI] <> jdtObject) then
            begin
              Continue;
            end;

            var LObj := LCols.O[LI];
            var LKey := LObj.Str('key');
            var LIdx: Integer;
            if (LKey = '') or not LMap.TryGetValue(LKey, LIdx) then
            begin
              Continue;   { 지금은 없는 컬럼 — 무시 }
            end;

            var LCol := FColumns[LIdx];
            var LWidth := LObj.Int('width', LCol.Width);
            if LWidth > 0 then
            begin
              LCol.Width := LWidth;
            end;

            LCol.Visible := LObj.Bool('visible', LCol.Visible);
            LOrder.Add(TPair<Integer, Integer>.Create(LObj.Int('index', LIdx), LIdx));
          end;

          { ②순서 — 저장된 자리 순으로 훑으며 컬렉션 Index 를 옮긴다. 옮길 때마다 다른
            항목의 인덱스가 밀리므로, 키로 현재 위치를 다시 찾아서 이동한다. }
          LOrder.Sort(TComparer<TPair<Integer, Integer>>.Construct(
            function(const L, R: TPair<Integer, Integer>): Integer
            begin
              Result := L.Key - R.Key;
            end));

          for var LTarget := 0 to LOrder.Count - 1 do
          begin
            var LSrcIdx := LOrder[LTarget].Value;
            if (LSrcIdx >= 0) and (LSrcIdx < FColumns.Count) and (LTarget < FColumns.Count) then
            begin
              var LCol := FColumns[LSrcIdx];
              if LCol.Index <> LTarget then
              begin
                LCol.Index := LTarget;

                { 이동으로 나머지 항목 위치가 바뀌었으니 키맵을 다시 만든다. }
                LMap.Clear;
                for var J := 0 to FColumns.Count - 1 do
                begin
                  LMap.AddOrSetValue(GridColumnKey(FColumns[J], J), J);
                end;

                for var J := 0 to LOrder.Count - 1 do
                begin
                  var LPair := LOrder[J];
                  var LNewIdx: Integer;
                  if LMap.TryGetValue(GridColumnKey(FColumns[LPair.Value], LPair.Value), LNewIdx) then
                  begin
                    LOrder[J] := TPair<Integer, Integer>.Create(LPair.Key, LNewIdx);
                  end;
                end;
              end;
            end;
          end;
        finally
          LOrder.Free;
        end;
      end;

      { 키맵 재구축 — 위에서 순서를 바꿨을 수 있다. }
      LMap.Clear;
      for var I := 0 to FColumns.Count - 1 do
      begin
        LMap.AddOrSetValue(GridColumnKey(FColumns[I], I), I);
      end;

      { 그룹 — 저장된 순서가 곧 그룹 계층이다. }
      ClearGrouping;
      var LGroups := LRoot.PathArr('groups');
      if Assigned(LGroups) then
      begin
        for var LI := 0 to LGroups.Count - 1 do
        begin
          var LIdx: Integer;
          if LMap.TryGetValue(LGroups.S[LI], LIdx) then
          begin
            GroupByColumn(LIdx);
          end;
        end;
      end;

      { 정렬 — 마지막에 적용한다(그룹화가 표시 행을 다시 만들기 때문). }
      var LSort := LRoot.PathArr('sort');
      if Assigned(LSort) and (LSort.Count > 0) then
      begin
        FSortKeys.Clear;
        for var I := 0 to FColumns.Count - 1 do
        begin
          FColumns[I].FSortOrder := soNone;
        end;

        for var LI := 0 to LSort.Count - 1 do
        begin
          if (LSort.Types[LI] <> jdtObject) then
          begin
            Continue;
          end;

          var LObj := LSort.O[LI];
          var LIdx: Integer;
          if not LMap.TryGetValue(LObj.Str('key'), LIdx) then
          begin
            Continue;
          end;

          var LKey: TSortKey;
          LKey.ColIndex := LIdx;
          LKey.Order := TSortOrder(LObj.Int('order', Ord(soAscending)));
          FSortKeys.Add(LKey);
          FColumns[LIdx].FSortOrder := LKey.Order;
        end;

        if FSortKeys.Count > 0 then
        begin
          DoSort;
        end;
      end;
    finally
      LMap.Free;
    end;
  finally
    LRoot.Free;
  end;

  UpdateMetrics;
  Invalidate;
end;

procedure TCustomGrid.ClearSorting;
begin
  if FSortKeys.Count = 0 then
  begin
    Exit;
  end;

  FSortKeys.Clear;

  for var I := 0 to FColumns.Count - 1 do
  begin
    FColumns[I].FSortOrder := soNone;
  end;

  { 뷰 순서가 바뀌므로 뷰 좌표 키인 선택을 정리하고 <알린다> — SortByColumn 과 같은 이유다. }
  FSelectedRows.Clear;
  FSelection.Clear;
  DoSelectionChanged;

  DoSort;
  Invalidate;
end;

procedure TCustomGrid.SortByColumn(AColIndex: Integer; AOrder: TSortOrder);
var
  LKey: TSortKey;
begin
  FSortKeys.Clear;
  LKey.ColIndex := AColIndex;
  LKey.Order := AOrder;
  FSortKeys.Add(LKey);

  if (AColIndex >= 0) and (AColIndex < FColumns.Count) then
  begin
    for var I := 0 to FColumns.Count - 1 do
      FColumns[I].FSortOrder := soNone;
    FColumns[AColIndex].FSortOrder := AOrder;
  end;

  { 뷰 순서가 바뀌므로 뷰 인덱스 기반 선택을 정리한다 — 미정리 시 정렬 후 Ctrl+C 가 엉뚱한 행을
    복사한다(FSelection/FSelectedRows 는 뷰 좌표 키, M3). }
  FSelectedRows.Clear;
  FSelection.Clear;

  { 주의: 비웠으면 <b>알려야 한다</b>. 이 통지를 빠뜨려서, 선택을 보고 버튼을 켜고 끄는
    앱은 정렬 뒤에도 버튼이 켜진 채 남았다. }
  DoSelectionChanged;

  DoSort;
  Invalidate;
end;

type
  TNumberCellKind = (nckBlank, nckNumber, nckText);

  /// <summary>정렬 키 한 개의 행별 사전 추출값 — 인덱스 = 데이터 행.</summary>
  /// <remarks>숫자 열의 순서: 빈 셀, 숫자(값 순), 숫자로 읽지 못한 글(글자 순).</remarks>
  TSortKeyColumn = record
    IsNumber: Boolean;
    Ascending: Boolean;
    Col: Integer;
    { 필드의 값으로 정렬하는 열에는 없다 }
    Texts: TArray<string>;
    Kinds: TArray<TNumberCellKind>;
    Nums: TArray<Double>;
    { Double 이 가리지 못할 만큼 긴 수가 있다 — Nums 가 같으면 십진수로 한 번 더 견준다 }
    HasLong: Boolean;
    Exacts: TArray<TDecimal>;
  end;

/// <summary>
///   정렬 비교자가 쓸 셀 글자·숫자를 행마다 <b>한 번만</b> 뽑아 둡니다(Schwartzian).
/// </summary>
/// <remarks>
///   주의: 비교할 때마다 GetCell 두 번 + TryReadNumber 두 번을 부르면 — 10만 행 숫자 정렬
///   한 번에 비교가 약 200만 번이다. 비교 결과는 셀을 직접 비교한 것과 <b>똑같이</b> 나오게
///   뽑으므로(같은 TryReadNumber·같은 CompareText) 같은 정렬 알고리즘이면 순서도 같다.
/// </remarks>
function BuildSortKeyColumns(AGrid: TCustomGrid; const AKeys: TArray<TSortKey>;
  AMap: TList<Integer>): TArray<TSortKeyColumn>;
const
  CDoubleDigits = 15;
begin
  var LSize := 0;
  for var I := 0 to AMap.Count - 1 do
  begin
    if AMap[I] >= LSize then
    begin
      LSize := AMap[I] + 1;
    end;
  end;

  SetLength(Result, Length(AKeys));
  for var K := 0 to High(AKeys) do
  begin
    var LCol := AKeys[K].ColIndex;
    Result[K].Col := LCol;
    Result[K].Ascending := AKeys[K].Order = soAscending;
    { 수나 날짜의 필드는 칸의 글이 아니라 값으로 — 글은 서식에 맞춰 반올림되어 있고 날짜는 적힌 순서도 다르다 }
    var LField := if LCol < AGrid.FColumns.Count then AGrid.ColumnValueKind(LCol) else gvkText;
    Result[K].IsNumber := (LField <> gvkText) or
      ((LCol < AGrid.FColumns.Count) and (AGrid.FColumns[LCol].ColumnType = ctNumber));
    if LField = gvkText then
    begin
      SetLength(Result[K].Texts, LSize);
    end
    else
    if LField = gvkDecimal then
    begin
      SetLength(Result[K].Exacts, LSize);
    end;

    if Result[K].IsNumber then
    begin
      SetLength(Result[K].Kinds, LSize);
      SetLength(Result[K].Nums, LSize);
    end;

    for var I := 0 to AMap.Count - 1 do
    begin
      var LRow := AMap[I];
      if LRow < 0 then
      begin
        Continue;
      end;

      if LField <> gvkText then
      begin
        var LValue: TGridCellValue;
        AGrid.ReadCellValue(LCol, LRow, LValue);
        Result[K].Kinds[LRow] := if LValue.TryToDouble(Result[K].Nums[LRow]) then nckNumber else nckBlank;
        if LField = gvkDecimal then
        begin
          Result[K].Exacts[LRow] := LValue.Exact;
          Result[K].HasLong := Result[K].HasLong or (LValue.Exact.SignificantDigits > CDoubleDigits);
        end;

        Continue;
      end;

      var LText := AGrid.GetCell(LCol, LRow);
      Result[K].Texts[LRow] := LText;
      if Result[K].IsNumber then
      begin
        Result[K].Kinds[LRow] := if TryReadNumber(LText, Result[K].Nums[LRow]) then nckNumber else
          if IsBlankCellText(LText) then nckBlank else nckText;
        Result[K].HasLong := Result[K].HasLong or ((Length(LText) > CDoubleDigits) and (Result[K].Kinds[LRow] = nckNumber));
      end;
    end;
  end;
end;

{ Double 로는 같은 두 수를 끝자리까지 }
function CompareLongNumbers(const AKey: TSortKeyColumn; ALeft, ARight: Integer): Integer;
begin
  if AKey.Exacts <> nil then
  begin
    Exit(TDecimal.Compare(AKey.Exacts[ALeft], AKey.Exacts[ARight]));
  end;

  Result := 0;
  var LLeft, LRight: TDecimal;
  if (AKey.Texts <> nil) and (AKey.Texts[ALeft] <> AKey.Texts[ARight]) and TryReadNumber(AKey.Texts[ALeft], LLeft) and
    TryReadNumber(AKey.Texts[ARight], LRight) then
  begin
    Result := TDecimal.Compare(LLeft, LRight);
  end;
end;

/// <summary>사전 추출값으로 한 키를 비교합니다 — 방향(오름·내림)은 적용하지 않습니다.</summary>
function CompareRowSortKey(const AKey: TSortKeyColumn; ALeft, ARight: Integer): Integer;
begin
  { 주의: 숫자끼리는 값으로, 글과는 글자로 견주면 순서가 돌아(9 < 10 < "1개" < 9) 숫자들까지 섞인다. }
  if AKey.IsNumber and (AKey.Kinds[ALeft] <> AKey.Kinds[ARight]) then
  begin
    Result := Ord(AKey.Kinds[ALeft]) - Ord(AKey.Kinds[ARight]);
  end
  else
  if AKey.IsNumber and (AKey.Kinds[ALeft] = nckNumber) then
  begin
    var LValA := AKey.Nums[ALeft];
    var LValB := AKey.Nums[ARight];
    if LValA < LValB then
    begin
      Result := -1;
    end
    else
    if LValA > LValB then
    begin
      Result := 1;
    end
    else
    begin
      Result := if AKey.HasLong then CompareLongNumbers(AKey, ALeft, ARight) else 0;
    end;
  end
  else
  if AKey.Texts = nil then
  begin
    Result := 0;
  end
  else
  begin
    Result := CompareText(AKey.Texts[ALeft], AKey.Texts[ARight]);
  end;
end;

procedure TCustomGrid.DoSort;
var
  LKeys: TArray<TSortKeyColumn>;
  LComparer: IComparer<Integer>;
begin
  { 행을 다른 방식으로 정렬하는 파생(트리)에게 먼저 묻는다 — CustomSort 참조. }
  var LSortedByDescendant := False;
  CustomSort(LSortedByDescendant);
  if LSortedByDescendant then
  begin
    Exit;
  end;

  FMerges.Clear;

  { Rebuild FSortMap from filters or full row set }
  FSortMap.Clear;
  if HasActiveFilters then
  begin
    for var I := 0 to FFilteredMap.Count - 1 do
      FSortMap.Add(FFilteredMap[I]);
  end
  else
  if FDataMode = gdmInternal then
  begin
    while FSortMap.Count < FRows.Count do
      FSortMap.Add(FSortMap.Count);
  end
  else
  begin
    while FSortMap.Count < FVirtualRowCount do
      FSortMap.Add(FSortMap.Count);
  end;

  if FSortKeys.Count = 0 then
  begin
    if UseDisplayRows then
      RebuildRows;
    Invalidate;
    Exit;
  end;

  { 주의: 앱이 정렬을 가져갈 기회를 <b>비교자를 만들기 전에</b> 준다. 서버 정렬이면
    여기서 끝나고, 그리드는 GetCell 을 한 번도 부르지 않는다. }
  if Assigned(FOnSortRows) then
  begin
    var LMap := FSortMap.ToArray;
    var LHandled := False;
    FOnSortRows(Self, FSortKeys.ToArray, LMap, LHandled);

    if LHandled then
    begin
      FSortMap.Clear;
      FSortMap.AddRange(LMap);

      if UseDisplayRows then
        RebuildRows;

      Invalidate;
      Exit;
    end;
  end;

  LKeys := BuildSortKeyColumns(Self, FSortKeys.ToArray, FSortMap);

  LComparer := TDelegatedComparer<Integer>.Create(
    function(const ALeft, ARight: Integer): Integer
    begin
      Result := 0;

      for var K := 0 to High(LKeys) do
      begin
        Result := CompareRowSortKey(LKeys[K], ALeft, ARight);

        if Assigned(FOnSortCompare) then
          FOnSortCompare(Self, LKeys[K].Col, ALeft, ARight, Result);

        if not LKeys[K].Ascending then
          Result := -Result;

        if Result <> 0 then
          Break;
      end;
    end
  );

  FSortMap.Sort(LComparer);
  if UseDisplayRows then
    RebuildRows;
  Invalidate;
end;


{$ENDREGION}

{$REGION 'TColumnFilter'}
constructor TColumnFilter.Create(AColIndex: Integer);
begin
  inherited Create;
  ColIndex := AColIndex;
  Active := False;
  ExcludedValues := TDictionary<string, Boolean>.Create;
end;

destructor TColumnFilter.Destroy;
begin
  ExcludedValues.Free;
  inherited;
end;

{ TCustomGrid - Filter methods }

{$ENDREGION}

{$REGION 'TCustomGrid'}
function TCustomGrid.HasActiveFilters: Boolean;
begin
  { PERF: 캐시된 플래그 반환. GetRowCount 가 paint 당 수십~수백 번 호출하며
    이전엔 매번 FFilters.Values 를 선형 스캔했다. 플래그는 필터가 변경되는
    모든 지점(UpdateActiveFiltersFlag 호출)에서 갱신된다. }
  Result := FHasActiveFilters;
end;

procedure TCustomGrid.UpdateActiveFiltersFlag;
begin
  { FFilters 또는 개별 필터의 Active/ExcludedValues 가 변경되는 모든 지점에서 호출.
    HasActiveFilters 의 과거 선형 스캔 로직과 동일한 판정을 1회 수행해 캐싱. }
  FHasActiveFilters := False;
  for var LFilter in FFilters.Values do
  begin
    if LFilter.Active and (LFilter.ExcludedValues.Count > 0) then
    begin
      FHasActiveFilters := True;
      Break;
    end;
  end;

  { 필터 행 조건도 '활성 필터' 다 — 이걸 빼면 조건을 넣어도 RebuildFilterMap 이
    early-exit 해서 아무 일도 일어나지 않는다. }
  if not FHasActiveFilters and Assigned(FFilterExprs) then
  begin
    for var LPair in FFilterExprs do
    begin
      if Trim(LPair.Value) <> '' then
      begin
        FHasActiveFilters := True;

        Break;
      end;
    end;
  end;

  { 빌더 트리도 '활성 필터' 다 — 빼면 조건을 넣어도 RebuildFilterMap 이 early-exit 해서
    아무 일도 일어나지 않는다(필터 행을 넣을 때와 같은 함정). }
  if not FHasActiveFilters and Assigned(FFilterTree) then
  begin
    FHasActiveFilters := FFilterTree.HasConditions;
  end;
end;

procedure TCustomGrid.ApplyFilters;
begin
  // 필터 기준 변경에 의한 재적용 — 맵 재구성 후 OnFilterChanged 를 통지한다.
  { 필터로 표시 집합·순서가 바뀌므로 뷰 인덱스 기반 선택을 정리(M3 — 필터 후 Ctrl+C 오행 방지). }
  FSelectedRows.Clear;
  FSelection.Clear;
  DoSelectionChanged;   { 주의: 비웠으면 알린다 — 정렬 쪽과 같은 이유 }

  RebuildFilterMap;

  if Assigned(FOnFilterChanged) then
    FOnFilterChanged(Self);
end;

{ 숫자로 못 읽으면 날짜로 한 번 더 본다 — ctDate 셀은 'yyyy-mm-dd hh:nn:ss' 같은 문자열로
  들어 있어 TryStrToFloat 만으로는 늘 실패한다(그러면 그 조건이 아무 행도 통과시키지 못한다).
  셀·기준값·범위 하한상한 모두 이 함수 하나를 거치게 해 규칙을 통일한다.
  주의: 날짜 폴백은 ctDate 에서만이다 — ctNumber 까지 태우면 품번 '3-5-2024' 가 날짜로 읽힌다
  (빌더 트리의 EvaluateFilterNode 와 같은 규칙). }
function TryParseNumericOrDate(const AInput: string; AColumnType: TColumnType; out AValue: Double): Boolean;
begin
  // 날짜 열은 날짜로 먼저 — 「> 2024」 가 일련번호로 읽히지 않게(빌더 트리와 같은 규칙).
  var LDate: TDateTime := 0;
  if (AColumnType = ctDate) and TryParseFilterDate(AInput, LDate) then
  begin
    AValue := LDate;
    Exit(True);
  end;

  // 숫자 열 판정(InferColumnType)과 같은 규칙으로 읽는다 — 천 단위 쉼표·점 소수.
  if TryParseFilterNumber(AInput, AValue) then
  begin
    Exit(True);
  end;

  Result := False;

  if AColumnType <> ctDate then
  begin
    Exit;
  end;

  Result := TryParseFilterDate(AInput, LDate);

  if Result then
  begin
    AValue := LDate;
  end;
end;

type
  { 필터 행의 조건식 하나를 읽어 둔 것 — 행마다 다시 읽지 않는다 }
  TFilterRowTest = record
    Column: Integer;
    ColumnType: TColumnType;
    IsNumeric: Boolean;
    IsRange: Boolean;
    Op: string;
    Rest: string;
    { 기준값(범위는 하한과 상한)을 읽었는지 }
    HasReference: Boolean;
    Low: Double;
    High: Double;
    LowText: string;
    HighText: string;
    constructor Create(AColumn: Integer; const AExpr: string; AColumnType: TColumnType);
    { 값이 이미 있어도 글이 있어야 판정할 수 있는지: 글자를 찾거나, Double 로는 기준값과 같아 보일 때 }
    function NeedsText(const ANumber: Double): Boolean;
    { AText: 칸의 글, AValueText: 숫자·날짜 열에서 견줄 값의 글. AHasNumber 면 그 값이 ANumber 다 }
    function Matches(const AText, AValueText: string; AHasNumber: Boolean; const ANumber: Double): Boolean;
  end;

constructor TFilterRowTest.Create(AColumn: Integer; const AExpr: string; AColumnType: TColumnType);
begin
  Self := Default(TFilterRowTest);
  Column := AColumn;
  ColumnType := AColumnType;
  { 숫자·날짜는 비교 연산자를 해석한다. 텍스트는 부분일치가 기본이고 '=' 로 완전일치. }
  IsNumeric := AColumnType in [ctNumber, ctDate];
  Rest := Trim(AExpr);

  { 범위 — 10..20 }
  var LDotPos := Pos('..', Rest);
  if IsNumeric and (LDotPos > 1) then
  begin
    IsRange := True;
    LowText := Trim(Copy(Rest, 1, LDotPos - 1));
    HighText := Trim(Copy(Rest, LDotPos + 2));
    HasReference := TryParseNumericOrDate(LowText, AColumnType, Low) and TryParseNumericOrDate(HighText, AColumnType, High);
    Exit;
  end;

  { 연산자 접두어 }
  for var LCandidate in TArray<string>.Create('>=', '<=', '<>', '>', '<', '=') do
  begin
    if Rest.StartsWith(LCandidate) then
    begin
      Op := LCandidate;
      Rest := Trim(Copy(Rest, Length(LCandidate) + 1));

      Break;
    end;
  end;

  HasReference := IsNumeric and TryParseNumericOrDate(Rest, AColumnType, Low);
end;

function TFilterRowTest.NeedsText(const ANumber: Double): Boolean;
begin
  Result := not HasReference or ((ColumnType = ctNumber) and
    (SameValue(ANumber, Low) or (IsRange and SameValue(ANumber, High))));
end;

function TFilterRowTest.Matches(const AText, AValueText: string; AHasNumber: Boolean; const ANumber: Double): Boolean;
begin
  if IsNumeric and not HasReference and IsRange then
  begin
    Exit(False);
  end;

  var LVal: Double := ANumber;
  var LHasValue := IsNumeric and HasReference and (AHasNumber or TryParseNumericOrDate(AValueText, ColumnType, LVal));
  if IsRange then
  begin
    if not LHasValue then
    begin
      Exit(False);
    end;

    if ColumnType = ctNumber then
    begin
      Exit((CompareFilterNumbers(AValueText, LowText, LVal, Low) >= 0) and
        (CompareFilterNumbers(AValueText, HighText, LVal, High) <= 0));
    end;

    { 상한이 시각 없는 날짜면 그날 끝까지 포함한다('=' · '<=' 와 같은 규칙). }
    if (ColumnType = ctDate) and SameValue(Frac(High), 0) then
    begin
      Exit((LVal >= Low) and (LVal < High + 1));
    end;

    Exit((LVal >= Low) and (LVal <= High));
  end;

  if IsNumeric then
  begin
    if not HasReference then
    begin
      { 기준값이 숫자가 아니면 사용자가 글자를 찾는 것으로 본다 — 텍스트 비교로 떨어진다. }
      Exit(ContainsText(AText, Rest));
    end;

    if not LHasValue then
    begin
      { 주의: 기준값은 숫자인데 셀을 못 읽었다(빈 셀·문자 혼입). 어떤 비교도 만족할 수 없지만
        '같지 않다'는 참이다 — 빈 셀이 섞인 숫자 컬럼에 <> 를 걸면 그 행들이야말로 조건을
        만족한다. ContainsText 로 떨어뜨리지 않는다(빌더 트리의 EvaluateFilterNode 와 같은 규칙). }
      Exit(Op = '<>');
    end;

    if ColumnType = ctNumber then
    begin
      var LOrder := CompareFilterNumbers(AValueText, Rest, LVal, Low);
      if Op = '>=' then
      begin
        Exit(LOrder >= 0);
      end;

      if Op = '<=' then
      begin
        Exit(LOrder <= 0);
      end;

      if Op = '<>' then
      begin
        Exit(LOrder <> 0);
      end;

      if Op = '>' then
      begin
        Exit(LOrder > 0);
      end;

      if Op = '<' then
      begin
        Exit(LOrder < 0);
      end;

      Exit(LOrder = 0);
    end;

    if Op = '>=' then
    begin
      Exit(LVal >= Low);
    end;

    if Op = '<=' then
    begin
      { 시각 없는 날짜의 상한은 그날 끝까지다 — '<=YYYY-MM-DD' 가 그날 13시 행을 빼면 안 된다. }
      if (ColumnType = ctDate) and SameValue(Frac(Low), 0) then
      begin
        Exit(LVal < Low + 1);
      end;

      Exit(LVal <= Low);
    end;

    { 주의: 날짜에 시각이 붙어 있으면 '=' 를 값 일치로 보면 안 된다. ctDate 셀은
      'yyyy-mm-dd hh:nn:ss' 로 들어 있어 =YYYY-MM-DD 가 45514.0 과 45514.54 를 견주게 되고
      그날 행이 하나도 안 걸린다. 기준값에 시각이 없으면 그날 하루 전체를 뜻하는 것으로 본다. }
    var LDayWide := (ColumnType = ctDate) and SameValue(Frac(Low), 0);

    if Op = '<>' then
    begin
      if LDayWide then
      begin
        Exit((LVal < Low) or (LVal >= Low + 1));
      end;

      Exit(not SameValue(LVal, Low));
    end;

    if Op = '>' then
    begin
      // 시각 없는 날짜보다 「뒤」는 그날이 끝난 뒤다 — 같은 날의 행이 '=' 와 '>' 에 함께 걸리면 안 된다.
      if LDayWide then
      begin
        Exit(LVal >= Low + 1);
      end;

      Exit(LVal > Low);
    end;

    if Op = '<' then
    begin
      Exit(LVal < Low);
    end;

    { '=' 또는 연산자 없음 }
    if LDayWide then
    begin
      Exit((LVal >= Low) and (LVal < Low + 1));
    end;

    Exit(SameValue(LVal, Low));
  end;

  if Op = '=' then
  begin
    Exit(SameText(AText, Rest));
  end;

  if Op = '<>' then
  begin
    Exit(not SameText(AText, Rest));
  end;

  Result := ContainsText(AText, Rest);
end;

function TCustomGrid.MatchesFilterExpr(const AText, AValueText, AExpr: string;
  AColumnType: TColumnType): Boolean;
begin
  Result := Trim(AExpr) = '';
  if not Result then
  begin
    var LTest := TFilterRowTest.Create(-1, AExpr, AColumnType);
    Result := LTest.Matches(AText, AValueText, False, 0);
  end;
end;

procedure TCustomGrid.RebuildFilterMap;
var
  LTotalRows, I: Integer;
  LPass: Boolean;
  LValue: string;

  function MatchesFilterRow(ARow: Integer; const ATest: TFilterRowTest): Boolean;
  begin
    { 주의: 숫자·날짜는 저장값으로 견준다(DisplayFormat 의 쉼표·서식이 끼면 숫자로 못 읽는다).
      그 외에는 화면에 보이는 글자로 — 룩업 컬럼에서 '우수'로 거를 수 있어야 한다. }
    var LNumber: Double := 0;
    var LHasNumber := ATest.IsNumeric and TryGetFieldNumber(ATest.Column, ARow, ATest.ColumnType = ctDate, LNumber);
    if LHasNumber and not ATest.NeedsText(LNumber) then
    begin
      Exit(ATest.Matches('', '', True, LNumber));
    end;

    var LText := GetCell(ATest.Column, ARow);
    if not ATest.IsNumeric then
    begin
      Exit(ATest.Matches(FormatDisplayValue(LText, FColumns[ATest.Column]), '', False, 0));
    end;

    var LValueText := if ColumnValueKind(ATest.Column) = gvkText then LText else CellValueText(ATest.Column, ARow);
    Result := ATest.Matches(LText, LValueText, LHasNumber, LNumber);
  end;

begin
  DataChanged;

  // FFilteredMap 을 현재 FRows/필터 기준으로 재구성한다(OnFilterChanged 는 발화하지 않음 —
  // 행 삽입/삭제 등 필터 기준이 바뀌지 않은 경우에도 안전하게 호출할 수 있도록 분리).
  FFilteredMap.Clear;

  { 캐시 플래그를 먼저 재계산 — 아래 HasActiveFilters 분기와 GetRowCount 모두 갱신값 사용. }
  UpdateActiveFiltersFlag;

  if not HasActiveFilters then
  begin
    DoSort;
    Invalidate;
    Exit;
  end;

  if FDataMode = gdmInternal then
    LTotalRows := FRows.Count
  else
    LTotalRows := FVirtualRowCount;

  { 주의: 루프 밖에서 한 번만 판정한다 — HasConditions 는 트리 전체를 재귀로 훑으므로 행마다
    부르면 행 수 × 노드 수가 된다(값은 루프 도중 바뀌지 않는다). }
  var LTreeActive := Assigned(FFilterTree) and FFilterTree.HasConditions;

  if LTreeActive then
  begin
    EnsureFilterEvalProcs;
  end;

  var LTests: TArray<TFilterRowTest> := nil;
  if Assigned(FFilterExprs) then
  begin
    for var LPair in FFilterExprs do
    begin
      if (Trim(LPair.Value) <> '') and (LPair.Key >= 0) and (LPair.Key < FColumns.Count) then
      begin
        LTests := LTests + [TFilterRowTest.Create(LPair.Key, LPair.Value, FColumns[LPair.Key].ColumnType)];
      end;
    end;
  end;

  for I := 0 to LTotalRows - 1 do
  begin
    LPass := True;

    for var LFilter in FFilters.Values do
    begin
      if not LFilter.Active or (LFilter.ExcludedValues.Count = 0) then
        Continue;

      LValue := GetCell(LFilter.ColIndex, I);
      if LFilter.ExcludedValues.ContainsKey(LValue) then
      begin
        LPass := False;
        Break;
      end;
    end;

    { 필터 행 조건 — 체크리스트와 AND 로 결합한다. }
    if LPass then
    begin
      for var T := 0 to High(LTests) do
      begin
        if not MatchesFilterRow(I, LTests[T]) then
        begin
          LPass := False;

          Break;
        end;
      end;
    end;

    { 빌더 트리 — 체크리스트·필터 행과 AND 로 결합한다. 트리가 비면 EvaluateFilterNode 가
      곧바로 True 라 기존 경로와 같다. }
    if LPass and LTreeActive then
    begin
      LPass := EvaluateFilterTreeRow(I);
    end;

    if LPass then
      FFilteredMap.Add(I);
  end;

  TLog.Instance.Debug(SRes(@SGridFilterRebuildFormat, [FFilterExprs.Count, LTotalRows, FFilteredMap.Count]), 'GRID');

  { 커서/스크롤 클램프는 GetRowCount 기준 — grouped 모드에서 FRow 는 FDisplayRows 인덱스(그룹 헤더
    포함)라 FFilteredMap.Count 로 클램프하면 커서가 부당하게 위로 당겨진다(M5). }
  var LRowCount := GetRowCount;
  if FRow >= LRowCount then
    FRow := LRowCount - 1;
  if FRow < 0 then
    FRow := 0;
  if FTopRow >= LRowCount then
    FTopRow := 0;

  DoSort;
  Invalidate;
end;

function TCustomGrid.EvaluateFilterTreeRow(ARow: Integer): Boolean;
begin
  EnsureFilterEvalProcs;

  { 주의: 클로저는 행 번호를 캡처하지 않는다 — 필드로 넘긴다. 행마다 클로저를 새로 만들면
    캡처 프레임이 행 수만큼 할당되고, 루프 변수를 캡처하면 슬롯을 공유하는 함정도 있다.
    주의: 행 번호가 필드라 재진입에 약하다 — 가상 모드의 OnGetCellText 가 필터를 다시 돌리면
    바깥 루프의 행 번호가 덮여 엉뚱한 행을 판정한다. 저장·복원으로 막는다. }
  var LSaved := FFilterEvalRow;
  try
    FFilterEvalRow := ARow;
    Result := EvaluateFilterNode(FFilterTree, FFilterEvalValueProc, FFilterEvalKindProc, FFilterEvalNumberProc);
  finally
    FFilterEvalRow := LSaved;
  end;
end;

procedure TCustomGrid.EnsureFilterEvalProcs;
begin
  if Assigned(FFilterEvalValueProc) then
  begin
    Exit;
  end;

  { 세 클로저가 캡처하는 것은 Self 뿐이다 — 그리드가 사는 동안 그대로 재사용한다. }
  FFilterEvalValueProc :=
    function(ACol: Integer): string
    begin
      Result := '';

      if (ACol < 0) or (ACol >= FColumns.Count) then
      begin
        Exit;
      end;

      { 주의: 숫자·날짜는 저장값, 그 외는 화면 글자 — 필터 행과 같은 규칙이다. }
      Result := if FColumns[ACol].ColumnType in [ctNumber, ctDate] then CellValueText(ACol, FFilterEvalRow)
        else FormatDisplayValue(GetCell(ACol, FFilterEvalRow), FColumns[ACol]);
    end;

  FFilterEvalNumberProc :=
    function(ACol: Integer; out AValue: Double): Boolean
    begin
      Result := (ACol >= 0) and (ACol < FColumns.Count) and
        TryGetFieldNumber(ACol, FFilterEvalRow, FColumns[ACol].ColumnType = ctDate, AValue);
    end;

  FFilterEvalKindProc :=
    function(ACol: Integer): TFilterColumnKind
    begin
      Result := FilterColumnKind(ACol);
    end;
end;

function TCustomGrid.FilterColumnKind(ACol: Integer): TFilterColumnKind;
begin
  Result := fckText;

  if (ACol < 0) or (ACol >= FColumns.Count) then
  begin
    Exit;
  end;

  { 주의: ctNumber 와 ctDate 를 나눠 넘긴다 — 날짜 폴백을 숫자 컬럼까지 태우면 품번 '3-5-2024'
    같은 값이 날짜로 오인된다. }
  case FColumns[ACol].ColumnType of
    ctNumber:
      begin
        Result := fckNumber;
      end;
    ctDate:
      begin
        Result := fckDate;
      end;
  end;
end;

function TCustomGrid.FilterColumnName(ACol: Integer): string;
begin
  Result := '';

  if (ACol < 0) or (ACol >= FColumns.Count) then
  begin
    Exit;
  end;

  Result := FColumns[ACol].Title;
end;

procedure TCustomGrid.ResetFilterTreeNodes;
begin
  if not Assigned(FFilterTree) then
  begin
    Exit;
  end;

  FFilterTree.Children.Clear;

  { 주의: 루트 결합 방식도 되돌린다 — OR 로 바꿔 둔 채 비우면 다음에 넣는 조건들이 OR 루트에
    붙어 "하나만 맞아도 통과"가 된다. }
  FFilterTree.GroupKind := fgkAnd;
end;

procedure TCustomGrid.SetColumnFilter(ACol: Integer; const AExcluded: TArray<string>);
var
  LFilter: TColumnFilter;
begin
  if not FFilters.TryGetValue(ACol, LFilter) then
  begin
    LFilter := TColumnFilter.Create(ACol);
    FFilters.Add(ACol, LFilter);
  end;

  LFilter.ExcludedValues.Clear;
  for var I := 0 to High(AExcluded) do
    LFilter.ExcludedValues.AddOrSetValue(AExcluded[I], True);

  LFilter.Active := LFilter.ExcludedValues.Count > 0;
  ApplyFilters;
end;

procedure TCustomGrid.ClearFilter(ACol: Integer);
begin
  var LChanged := FFilters.ContainsKey(ACol);

  if LChanged then
  begin
    FFilters.Remove(ACol);
  end;

  { 주의: 빌더 트리의 조건도 지워야 한다 — IsColumnFiltered 가 트리까지 보고 헤더에 표시를
    붙이므로, 여기서 체크리스트만 지우면 '필터 지우기' 메뉴가 눌러도 아무 일이 없는
    죽은 메뉴가 된다(표시는 그대로, 행 수도 그대로). }
  if Assigned(FFilterTree) and FFilterTree.RemoveColumn(ACol) then
  begin
    LChanged := True;
  end;

  if LChanged then
  begin
    ApplyFilters;
  end;
end;

procedure TCustomGrid.ClearAllFilters;
begin
  { 주의: 이름 그대로 세 필터를 모두 지운다 — 체크리스트만 지우고 나면 빌더 트리가 남아
    HasActiveFilters 는 True 인데 FFilteredMap 은 비어 있어 화면이 통째로 빈다.
    필터 행 편집기가 열려 있으면 함께 닫는다 — 화면에 남은 조건과 상태가 어긋나면 안 된다
    (SetShowFilterRow 과 같은 순서). }
  EndFilterEdit(False);

  FFilters.Clear;
  FFilterExprs.Clear;
  ResetFilterTreeNodes;

  { 선택 정리(M3)·맵 재구성·OnFilterChanged 통지는 ApplyFilters 가 한다. }
  ApplyFilters;
end;

procedure TCustomGrid.ClearFilterTree;
begin
  if not Assigned(FFilterTree) then
  begin
    Exit;
  end;

  ResetFilterTreeNodes;
  ApplyFilters;
end;

function TCustomGrid.SaveFilterTree: string;
begin
  Result := FilterNodeToJson(FFilterTree);
end;

procedure TCustomGrid.LoadFilterTree(const AJson: string);
begin
  { 주의: 임시 트리로 먼저 읽는다 — 실패했을 때 걸어 둔 필터가 날아가면 안 된다. }
  var LNew := FilterNodeFromJson(AJson);

  if not Assigned(LNew) then
  begin
    Exit;
  end;

  try
    { 주의: 최상위가 그룹이 아니면 기존 트리를 손대지 않고 빠져나간다 — Assign 은 종류가 다르면
      조용히 무시하므로, 로그 없이 ApplyFilters 까지 하면 "성공한 척"이 된다. }
    if LNew.Kind <> fnkGroup then
    begin
      TLog.Instance.Warn(SRes(@SGridFilterTreeRootNotGroup), 'GRID');

      Exit;
    end;

    FFilterTree.Assign(LNew);
  finally
    LNew.Free;
  end;

  ApplyFilters;
end;

function TCustomGrid.ShowFilterBuilder: Boolean;
begin
  var LNames := TStringList.Create;
  try
    { 인덱스가 곧 ColIndex 다 — 숨긴 컬럼도 자리를 지켜야 인덱스가 밀리지 않는다. }
    for var I := 0 to FColumns.Count - 1 do
    begin
      LNames.Add(FColumns[I].Title);
    end;

    Result := EditFilterTree(FFilterTree, LNames,
      function(ACol: Integer): TFilterColumnKind
      begin
        Result := FilterColumnKind(ACol);
      end,
      { 숨긴 컬럼·제목 없는 컬럼은 고르게 두지 않는다 — 화면에 없는 컬럼 때문에 행이
        사라지면 사용자가 원인을 찾을 방법이 없다. 이름은 그대로 넘겨 두므로 이미 그
        컬럼을 보고 있던 조건은 제 이름으로 보인다. }
      function(ACol: Integer): Boolean
      begin
        // 주의: 화면에 있는지는 IsColumnDisplayed 로 본다 — Visible 만 보면 밴드 그리드가 접은 밴드의 열도 골랐다.
        Result := (ACol >= 0) and (ACol < FColumns.Count) and
          IsColumnDisplayed(ACol) and (Trim(FColumns[ACol].Title) <> '');
      end);
  finally
    LNames.Free;
  end;

  if Result then
  begin
    ApplyFilters;
  end;
end;

function TCustomGrid.IsColumnFiltered(ACol: Integer): Boolean;
var
  LFilter: TColumnFilter;
begin
  Result := FFilters.TryGetValue(ACol, LFilter) and LFilter.Active and (LFilter.ExcludedValues.Count > 0);

  if Result then
  begin
    Exit;
  end;

  { 주의: 빌더 트리도 헤더에 표시가 붙어야 한다 — 행이 걸러졌는데 어느 컬럼 때문인지 화면에
    아무 단서가 없으면 사용자는 필터가 아니라 데이터가 사라졌다고 여긴다. }
  Result := Assigned(FFilterTree) and FFilterTree.UsesColumn(ACol);
end;

function TCustomGrid.GetDistinctValues(ACol: Integer): TArray<string>;
begin
  var LTruncated: Boolean;
  Result := GetDistinctValues(ACol, LTruncated);
end;

function TCustomGrid.GetDistinctValues(ACol: Integer; out ATruncated: Boolean): TArray<string>;
var
  LSet: TDictionary<string, Boolean>;
  LTotalRows, I: Integer;
  LValue: string;
begin
  ATruncated := False;

  { 앱이 공급하면 그리드는 모으지 않는다 — 데이터를 들고 있는 쪽이 언제나 싸다. }
  if Assigned(FOnGetFilterValues) then
  begin
    var LList := TStringList.Create;
    try
      var LHandled := False;
      FOnGetFilterValues(Self, ACol, LList, LHandled);
      if LHandled then
      begin
        Result := LList.ToStringArray;

        Exit;
      end;
    finally
      LList.Free;
    end;
  end;

  LSet := TDictionary<string, Boolean>.Create;
  try
    if FDataMode = gdmInternal then
      LTotalRows := FRows.Count
    else
      LTotalRows := FVirtualRowCount;

    for I := 0 to LTotalRows - 1 do
    begin
      LValue := GetCell(ACol, I);
      LSet.TryAdd(LValue, True);

      { 주의: 상한에 걸리면 <b>거기서 멈춘다</b> — 끝까지 훑는 것 자체가 비용이다.
        (가상 모드면 이 한 번이 OnGetCellText 호출 한 번이다.) }
      if (FFilterValueLimit > 0) and (LSet.Count >= FFilterValueLimit) then
      begin
        ATruncated := True;
        Break;
      end;
    end;

    Result := LSet.Keys.ToArray;
    TArray.Sort<string>(Result);
  finally
    LSet.Free;
  end;
end;

procedure TCustomGrid.ShowFilterPopup(ACol: Integer; const AScreenPt: TPoint);
var
  LValues: TArray<string>;
  LExcluded: TArray<string>;
  LFilter: TColumnFilter;
  LPopup: TGridFilterPopup;
begin
  if FShowingFilterPopup then
    Exit;
  FShowingFilterPopup := True;
  try

  var LTruncated: Boolean;
  LValues := GetDistinctValues(ACol, LTruncated);
  if Length(LValues) = 0 then
    Exit;

  { 현재 제외된 값 목록 }
  LExcluded := nil;
  if FFilters.TryGetValue(ACol, LFilter) and LFilter.Active then
    LExcluded := LFilter.ExcludedValues.Keys.ToArray;

  LPopup := TGridFilterPopup.Create;
  try
    { 콜백은 그리드(Self)를 참조로 캡처한다. 팝업이 열린 동안 호스트 폼이 닫히면
      해제된 그리드에서 SetColumnFilter/ClearFilter → ApplyFilters → Invalidate 가
      실행되므로, 그리드 생존 여부를 먼저 확인한다. }
    LPopup.Show(ACol, LValues, LExcluded, AScreenPt.X, AScreenPt.Y,
      procedure(AFilterCol: Integer; const AExcludedValues: TArray<string>)
      begin
        if csDestroying in ComponentState then
        begin
          Exit;
        end;

        { 주의: 값이 많아 목록이 잘린 열에서는 팝업이 실은 값만 돌려준다. 그대로 갈아 끼우면 목록에 실리지 못한 값의
          제외가 조용히 풀린다(아무것도 바꾸지 않고 「적용」만 눌러도). 목록에 없던 기존 제외는 그대로 지킨다. }
        var LMerged := TList<string>.Create;
        try
          LMerged.AddRange(AExcludedValues);

          if LTruncated then
          begin
            var LShown := TDictionary<string, Boolean>.Create;
            try
              for var LShownValue in LValues do
              begin
                LShown.AddOrSetValue(LShownValue, True);
              end;

              for var LOldExcluded in LExcluded do
              begin
                if not LShown.ContainsKey(LOldExcluded) then
                begin
                  LMerged.Add(LOldExcluded);
                end;
              end;
            finally
              LShown.Free;
            end;
          end;

          SetColumnFilter(AFilterCol, LMerged.ToArray);
        finally
          LMerged.Free;
        end;
      end,
      procedure(AFilterCol: Integer)
      begin
        if not (csDestroying in ComponentState) then
          ClearFilter(AFilterCol);
      end,
      LTruncated);
  finally
    LPopup.Free;
  end;

  finally
    FShowingFilterPopup := False;
  end;
end;

procedure TCustomGrid.EnsureLookupLoaded(AColumn: TGridColumn);
begin
  if not Assigned(AColumn) or AColumn.LookupLoaded then
  begin
    Exit;
  end;

  { ① 앱이 직접 채운 목록이 이긴다 — 이 변경 전부터 그렇게 쓰던 코드가 그대로 돌아야 한다. }
  if AColumn.LookupList.Count > 0 then
  begin
    AColumn.SetLookupLoaded(False);

    Exit;
  end;

  { ② 커서 }
  if Assigned(AColumn.LookupCursor) and (AColumn.LookupKeyField <> '') then
  begin
    { 주의: 실패해도 확정한다 — 안 그러면 셀을 그릴 때마다 같은 예외가 되풀이된다.
      예외 자체는 삼키지 않고 그대로 올려 보낸다. }
    try
      LoadLookupFromCursor(AColumn);
    finally
      { 주의: 빈 결과는 소유권을 주장하지 않는다 — 안 그러면 나중에 앱이 LookupList 를 직접
        채우고 RefreshLookup 을 불러도 InvalidateLookup 이 FLookupOwned 를 보고 그 목록을 지운다. }
      AColumn.SetLookupLoaded(AColumn.LookupList.Count > 0);
    end;

    Exit;
  end;

  { ③ 이벤트 }
  if Assigned(FOnGetLookupValues) then
  begin
    FOnGetLookupValues(Self, AColumn.Index, AColumn.LookupList);

    { 주의: 빈 결과는 소유권을 주장하지 않는다 — 위 ②와 같은 이유. }
    AColumn.SetLookupLoaded(AColumn.LookupList.Count > 0);

    Exit;
  end;

  { ④ 공급원이 없다 — 다시 묻지 않도록 확정만 해 둔다. }
  AColumn.SetLookupLoaded(False);
end;

function TCustomGrid.FormatDisplayValue(const AValue: string;
  AColumn: TGridColumn; ADataRow: Integer = -1): string;
var
  LFloat: Double;
begin
  { 주의: nil 이면 여기서 끝낸다 — EnsureLookupLoaded 는 nil 을 막지만 바로 아래에서
    AColumn.LookupList 를 무방비로 쓰므로, 신호만 주는 게 아니라 실제로 막아야 한다. }
  if not Assigned(AColumn) then
  begin
    Exit(AValue);
  end;

  { 룩업 목록이 아직 없으면 여기서 한 번 채운다 — 이미 확정됐으면 즉시 반환이라 핫패스에서도 싸다. }
  EnsureLookupLoaded(AColumn);

  Result := AValue;

  { 주의: 룩업이 DisplayFormat 보다 먼저다 — 저장값(코드)을 표시값(명칭)으로 바꾼 뒤에는
    숫자 서식을 적용할 이유가 없다. 목록에 없는 코드는 그대로 둔다(값을 감추지 않는다). }
  if (AColumn.LookupList.Count > 0) and (AValue <> '') and (AValue <> NullMarker) then
  begin
    var LDisplay: string;
    if AColumn.FindLookupDisplay(AValue, LDisplay) then
    begin
      Exit(LDisplay);
    end;

    Exit;
  end;

  { 셀 지정 서식이 컬럼 서식을 덮는다. 빈 문자열로 지정하면 <서식을 끄는> 뜻이다. }
  var LFormat := AColumn.DisplayFormat;

  if (ADataRow >= 0) and HasAnyCellStyle then
  begin
    var LStyle := ResolveCellStyle(AColumn.Index, ADataRow);
    if csfNumberFormat in LStyle.Flags then
    begin
      LFormat := LStyle.NumberFormat;
    end;
  end;

  if (LFormat = '') or (AValue = '') or (AValue = NullMarker) then
    Exit;

  { 칸의 글에 이미 입혀진 서식이 있으면 그 글을 되읽지 않는다 — 반올림된 자리를 되살릴 수 없다 }
  if ADataRow >= 0 then
  begin
    var LShown := ShownFormat(AColumn.Index);
    if LShown = LFormat then
    begin
      Exit;
    end;

    var LValue: TGridCellValue;
    if (LShown <> '') and ReadCellValue(AColumn.Index, ADataRow, LValue) and
      ((LValue.Kind = gvkDate) = (AColumn.ColumnType = ctDate)) then
    begin
      Exit(LValue.Format(LFormat));
    end;
  end;

  case AColumn.ColumnType of
    ctNumber:
    begin
      { 실수 필드가 아니면 적힌 자릿수대로 — 같은 금액이 숫자 입력칸·필드의 표시와 같은 글이 된다 }
      if IsRealColumn(AColumn.Index) then
      begin
        if TryReadNumber(AValue, LFloat) then
          Result := FormatFloat(LFormat, LFloat);
      end
      else
      begin
        var LExact: TDecimal;
        if TryReadNumber(AValue, LExact) then
          Result := LExact.Format(LFormat);
      end;
    end;

    ctDate:
    begin
      { SQLite 날짜 형식: ISO 8601 (YYYY-MM-DD HH:NN:SS) }
      var LDT: TDateTime;
      if TryStrToDateTime(AValue, LDT) then
        Result := FormatDateTime(LFormat, LDT);
    end;
  end;
end;

procedure TCustomGrid.LoadLookupFromCursor(AColumn: TGridColumn);
const
  { 끝을 모르는 소스가 끝없이 흐를 때의 안전판. 넘으면 잘라내고 로그로 알린다. }
  MAX_LOOKUP_ROWS = 10000;
begin
  var LCursor := AColumn.LookupCursor;
  var LKey := LCursor.IndexOfField(AColumn.LookupKeyField);

  if LKey < 0 then
  begin
    TLog.Instance.Warn(SRes(@SGridLookupKeyFieldNotFoundFormat, [AColumn.LookupKeyField, AColumn.Index]), 'GRID');

    Exit;
  end;

  var LDisp := LKey;

  if AColumn.LookupDisplayField <> '' then
  begin
    LDisp := LCursor.IndexOfField(AColumn.LookupDisplayField);

    if LDisp < 0 then
    begin
      TLog.Instance.Warn(SRes(@SGridLookupDisplayFieldFallbackFormat, [AColumn.LookupDisplayField]), 'GRID');
      LDisp := LKey;
    end;
  end;

  { 주의: 정렬 안 된 TStringList.IndexOfName 은 선형 탐색이라 상한(MAX_LOOKUP_ROWS)까지 차면
    최악 O(n²)로 페인트 도중(FormatDisplayValue 지연 로드) 화면이 굳는다. 스캔 동안만
    쓰는 사전으로 중복 판정을 O(1)로 낮춘다. TStringList 기본이 대소문자 무시 비교라
    사전 키도 ToUpper 로 정규화해 기존 판정 결과와 맞춘다. }
  var LSeen := TDictionary<string, Boolean>.Create;
  try
    { 주의: 스캔은 BeginScan/EndScan 으로 감싼다 — 위치 복원뿐 아니라 훑는 동안 같은 커서를 보는
      다른 컨트롤이 따라다니지 않게 막아 준다(DisableControls). 수동으로 RecNo 만 되돌리면
      그 사이 다른 화면의 현재 행이 1만 번 튄다. }
    LCursor.BeginScan;
    try
      AColumn.LookupList.BeginUpdate;
      try
        AColumn.LookupList.Clear;

        { 주의: RecordCount 는 -1(모름)일 수 있다 — 스트리밍 소스다. 그때는 MoveTo 뒤 RecNo 가
          요청한 값과 같은지로 끝을 판단한다. }
        var LCount := LCursor.RecordCount;
        var I := 0;
        { 주의: 상한을 넘어 잘렸으면 그쪽 로그로 이미 원인이 남는다 — 아래 dsEdit/dsInsert 경고와
          중복되지 않도록 구분해 둔다. }
        var LCapped := False;

        while (LCount < 0) or (I < LCount) do
        begin
          if I >= MAX_LOOKUP_ROWS then
          begin
            TLog.Instance.Warn(SRes(@SGridLookupListTruncatedFormat, [MAX_LOOKUP_ROWS, AColumn.Index]), 'GRID');

            LCapped := True;
            Break;
          end;

          LCursor.MoveTo(I);

          if LCursor.RecNo <> I then
          begin
            Break;
          end;

          { 주의: 같은 코드가 둘이면 첫 것만 담는다 — 표시 변환(FormatDisplayValue)은 IndexOfName 이라
            어차피 첫 것이 이기지만, 걸러 두지 않으면 드롭다운에는 두 줄이 그대로 뜬다. }
          var LCode := LCursor.GetAsString(LKey);
          var LCodeKey := LCode.ToUpper;

          if not LSeen.ContainsKey(LCodeKey) then
          begin
            LSeen.Add(LCodeKey, True);
            AColumn.LookupList.Add(LCode + '=' + LCursor.GetAsString(LDisp));
          end;

          Inc(I);
        end;

        { 주의: 로그조차 없으면 원인을 찾을 단서가 0이다 — 데이터셋 미오픈(RecordCount=0)이거나
          dsEdit/dsInsert 중이라 커서 이동이 거부돼 목록이 비거나 잘렸을 때를 알린다.
          주의: 비교는 중복 제거 뒤의 LookupList.Count 가 아니라 실제로 훑은 행 수(I)로 한다 —
          소스에 중복 코드가 있어 목록이 줄어든 정상 상황을 오탐하지 않기 위해서다. }
        if AColumn.LookupList.Count = 0 then
        begin
          TLog.Instance.Warn(SRes(@SGridLookupListEmptyFormat, [AColumn.Index, AColumn.LookupKeyField]), 'GRID');
        end
        else
        if (not LCapped) and (LCount > 0) and (I < LCount) then
        begin
          TLog.Instance.Warn(SRes(@SGridLookupListStoppedFormat, [LCount, I, AColumn.Index]), 'GRID');
        end;
      finally
        AColumn.LookupList.EndUpdate;
      end;
    finally
      LCursor.EndScan;
    end;
  finally
    LSeen.Free;
  end;
end;

procedure TCustomGrid.EditorExit(Sender: TObject);
begin
  if not FEditing then
  begin
    Exit;
  end;

  { 주의: 편집기가 자기 팝업을 띄워 포커스를 넘긴 것뿐이면 편집을 끝내지 않는다.
    여기서 닫으면 드롭다운이 열리자마자 주인이 사라진다. }
  if EditorHasPopup then
  begin
    Exit;
  end;

  { 주의: 포커스가 이미 다른 컨트롤로 가는 중이다. 편집을 닫으며 그리드가 포커스를 도로 가져오면 사용자가 누른
    컨트롤이 포커스를 받지 못한다(다른 입력 칸을 눌렀는데 그리드에 남는다). 검증이 거부한 경우에만 편집기가
    포커스를 되찾는다(RefocusEditor). }
  FEditorLosingFocus := True;
  try
    HideEditor(True);
  finally
    FEditorLosingFocus := False;
  end;
end;

function TCustomGrid.EditorHasPopup: Boolean;
begin
  Result := (FActiveEditor <> nil) and FActiveEditor.IsModalActive;
end;

procedure TCustomGrid.NamedEditorKeyDown(Sender: TObject; var Key: Word; Shift: TShiftState);
begin
  { 다른 키는 그 편집기의 것이다(목록을 넘기는 화살표). Enter·Esc 는 스스로 알리거나 TakesChildKey 로 온다. }
  if Key = VK_TAB then
  begin
    EditorKeyDown(Sender, Key, Shift);
  end;
end;

procedure TCustomGrid.MemoEditorKeyDown(Sender: TObject; var Key: Word; Shift: TShiftState);
begin
  if EditorHasPopup then
  begin
    Exit;
  end;

  case Key of
    VK_RETURN:
    begin
      if ssCtrl in Shift then
      begin
        { Ctrl+Enter: 확정 }
        HideEditor(True);
        Key := 0;
      end;
      { 일반 Enter: 줄바꿈 — TMemo 기본 처리에 위임 }
    end;

    VK_ESCAPE:
    begin
      { Esc: 취소 }
      HideEditor(False);
      Key := 0;
    end;
  end;
end;

type
  { where Enter moves after an edit (the application's setting grid.editEnterAction: 0, 1, 2) }
  TEditEnterAction = (eaNone, eaRight, eaDown);

function GridEditEnterAction: TEditEnterAction;
begin
  var Value := TAppConfig.Default.ReadInteger('grid.editEnterAction', Ord(eaDown));
  { a damaged file's number out of range: the default }
  Result := if (Value >= Ord(Low(TEditEnterAction))) and (Value <= Ord(High(TEditEnterAction))) then
    TEditEnterAction(Value) else eaDown;
end;

procedure TCustomGrid.EditorKeyDown(Sender: TObject; var Key: Word; Shift: TShiftState);
begin
  { 열린 목록을 둔 채 Tab: 목록부터 Enter 처럼 마치고, 칸을 확정하고 옮긴다. }
  if (Key = VK_TAB) and EditorHasPopup and (Sender is Vcl.Base.Controls.TControl) and
    not Vcl.Base.Controls.TControl(Sender).LeaveByKey then
  begin
    Key := 0;

    Exit;
  end;

  { 주의: 팝업이 열려 있으면 Enter·Esc 는 그 목록의 것이다. Key 를 건드리지 않고 넘겨
    편집기가 처리하게 둔다 — 여기서 삼키면 목록에서 아무것도 고를 수 없다. }
  if EditorHasPopup then
  begin
    Exit;
  end;

  var LRowBefore := FRow;
  var LColBefore := FCol;

  { 치던 것이 값이 되지 않으면(연도를 두 자리만 친 날짜) 닫지 않는다 — 되돌아온 앞의 값을 보고 다시 친다. }
  if (Key in [VK_RETURN, VK_TAB]) and FEditing and not FinishEditor then
  begin
    Key := 0;

    Exit;
  end;

  case Key of
    VK_RETURN:
    begin
      HideEditor(True);

      { 검증이 거부해 편집기가 남아 있으면 옮기지 않는다. }
      if FEditing then
      begin
        Key := 0;

        Exit;
      end;

      StepByKey(VK_RETURN, Shift);
      Key := 0;
    end;

    { 주의: <b>편집 중 ↑/↓ 는 확정하고 그 칸으로 옮긴다</b>(엑셀과 같다). 편집기가 키를
      먹게 두면 한 열을 죽 채워 넣는 입력이 칸마다 Enter → 방향키 → 다시 편집으로 세 동작이 된다.
      주의: <b>첫 행에서 ↑ · 마지막 행에서 ↓ 는 확정만</b> 한다 — 갈 곳이 없을 때 Enter 와
      같아지는 것이 자연스럽다(가장자리에서 아무 반응이 없으면 확정됐는지 알 수 없다).
      주의: <b>편집기가 화살표를 <u>제 뜻으로</u> 쓰는 종류는 건드리지 않는다</b> — 스핀은
      값을 올리고 내리며, 날짜는 연·월·일 조각을 바꾼다. 그 둘에서 행이 움직이면 값을
      고칠 방법이 사라진다. 목록(콤보)은 팝업이 열려 있을 때만 목록의 것인데, 그 판정은
      맨 위 <c>EditorHasPopup</c> 가 이미 하고 있다. }
    VK_UP,
    VK_DOWN:
    begin
      if (FEditCol >= 0) and (FEditCol < FColumns.Count)
        and (NamedEditor(FEditCol) = '') and (GetEffectiveEditorKind(FEditCol) in [ekSpin, ekDate]) then
      begin
        Exit;
      end;

      HideEditor(True);

      if FEditing then
      begin
        Key := 0;

        Exit;
      end;

      if Key = VK_DOWN then
      begin
        if FRow < GetRowCount - 1 then
        begin
          SetRow(FRow + 1);
        end;
      end
      else
      begin
        if FRow > 0 then
        begin
          SetRow(FRow - 1);
        end;
      end;

      Key := 0;
    end;

    VK_ESCAPE:
    begin
      HideEditor(False);
      Key := 0;
    end;

    VK_TAB:
    begin
      HideEditor(True);

      if FEditing then
      begin
        Key := 0;

        Exit;
      end;

      if (FTabNavigatesOut or (ssCtrl in Shift)) and LeaveByTab(Shift + [ssCtrl]) then
      begin
        Key := 0;

        Exit;
      end;

      StepByKey(VK_TAB, Shift);
      Key := 0;
    end;
  end;

  { 주의: 확정하고 옮긴 것도 사용자가 고른 칸이 바뀐 것이다 — 그리드에서 방향키로 옮길 때처럼 알린다. 알리지 않으면
    고른 행의 상세를 보이는 화면이 앞 행에 머문다. }
  if (FRow <> LRowBefore) or (FCol <> LColBefore) then
  begin
    DoSelectionChanged;
  end;
end;

procedure TCustomGrid.TellEditorChar(Sender: TObject; var Key: Char);
begin
  var LTold := FToldChar;
  FToldChar := #0;
  if (LTold = #0) or (LTold <> Key) then
  begin
    KeyPress(Key);
  end;
end;

procedure TCustomGrid.EditorKeyPress(Sender: TObject; var Key: Char);
begin
  TellEditorChar(Sender, Key);
  if Key = #0 then
  begin
    { the letter that opened the editor is refused: the cell keeps what it had }
    if (FTypedOver <> '') and (Sender is TCustomEdit) and (TCustomEdit(Sender).Text = '') then
    begin
      TCustomEdit(Sender).Text := FTypedOver;
      TCustomEdit(Sender).SelectAll;
    end;

    FTypedOver := '';
    Exit;
  end;

  FTypedOver := '';

  { 숫자 컬럼: 숫자/부호/소수점만 허용 }
  if (FEditCol >= 0) and (FEditCol < FColumns.Count) then
  begin
    if FColumns[FEditCol].ColumnType = ctNumber then
    begin
      if not CharInSet(Key, ['0'..'9', '-', '.', ',', #8]) then
      begin
        Key := #0;
      end;
    end;
  end;
end;

procedure TCustomGrid.EditorCommit;
begin
  if not FEditing then
  begin
    Exit;
  end;

  { 편집기가 자기 팝업(드롭다운·달력·팔레트)을 띄워 포커스를 넘긴 것뿐이면 끝내지 않는다 —
    EditorExit 와 같은 판단이다. 여기서 닫으면 목록이 열리자마자 주인이 사라진다. }
  if EditorHasPopup then
  begin
    Exit;
  end;

  { 주의: 포커스가 이미 다른 컨트롤로 가는 중이다. 편집을 닫으며 그리드가 포커스를 도로 가져오면 사용자가 누른
    컨트롤이 포커스를 받지 못한다(다른 입력 칸을 눌렀는데 그리드에 남는다). 검증이 거부한 경우에만 편집기가
    포커스를 되찾는다(RefocusEditor). }
  FEditorLosingFocus := True;
  try
    HideEditor(True);
  finally
    FEditorLosingFocus := False;
  end;
end;

procedure TCustomGrid.EditorCancel;
begin
  if not FEditing then
  begin
    Exit;
  end;

  HideEditor(False);
end;

function TCustomGrid.ResolveInplaceEditor(ACol: Integer): IGridInplaceEditor;
begin
  Result := nil;
  if (ACol < 0) or (ACol >= FColumns.Count) then
  begin
    Exit;
  end;

  var LName := NamedEditor(ACol);
  if LName <> '' then
  begin
    var LKey := LowerCase(LName);

    { 이 그리드가 이미 만들어 둔 것이 없으면 지금 만든다(그리드당 1회). }
    if not FNamedEditors.TryGetValue(LKey, Result) then
    begin
      Result := nil;

      var LFactory: TGridEditorFactory;
      if TGridEditors.Find(LName, LFactory) then
      begin
        Result := LFactory(Self);

        { 편집 종료를 알릴 통로를 넘긴다(선택 구현). 구현하지 않은 편집기는 Enter·Esc·
          포커스 이탈로 닫히지 않는다 — 다른 셀 클릭·스크롤 등 그리드 자신의 이벤트로만 닫힌다. }
        var LAware: IGridEditorHostAware;
        if Supports(Result, IGridEditorHostAware, LAware) then
        begin
          LAware.SetEditorHost(Self);
        end;

        { 편집을 열 때 이 편집기의 Tab 을 달라고 한다(ShowEditor). 받을 곳이 없으면 삼켜져 칸에 갇힌다. }
        var LEditorObject := Result as TObject;
        if (LEditorObject is TCustomEdit) and not Assigned(TEdit(LEditorObject).OnKeyDown) then
        begin
          TEdit(LEditorObject).OnKeyDown := NamedEditorKeyDown;
        end;
      end
      else
      begin
        { any other control, by its class }
        var ControlClass := CellEditClass(LName);
        if Assigned(ControlClass) then
        begin
          Result := TGridControlInplaceEdit.CreateFor(Self, ControlClass);
          WireControl(ControlOfEditor(Result) as TControl);
        end;
      end;

      { 주의: nil 도 캐시한다 — 등록되지 않은 이름이면 편집을 시도할 때마다 등록소를 다시
        뒤지게 되는데, 그 결과는 바뀌지 않는다. }
      FNamedEditors.AddOrSetValue(LKey, Result);
    end;

    if Result <> nil then
    begin
      Exit;
    end;

    { 주의: 등록되지 않은 이름 — 조용히 기본 편집기로 되돌아간다. }
  end;

  Result := FInplaceEditors[GetEffectiveEditorKind(ACol)];
end;

{ The column's editor that is not one of the grid's own: '' when it is }
function TCustomGrid.NamedEditor(ACol: Integer): string;
begin
  var Kind: TEditorKind;
  Result := Trim(FColumns[ACol].EditorName);
  if FindOwnEditor(Result, Kind) then
    Result := '';
end;

function TCustomGrid.ColumnEditable(ACol: Integer): Boolean;
begin
  Result := (ACol >= 0) and (ACol < FColumns.Count) and not (goReadOnly in FOptions) and not FColumns[ACol].ReadOnly and
    (FColumns[ACol].ColumnType <> ctBlob);
end;

function TCustomGrid.GetEffectiveEditorKind(ACol: Integer): TEditorKind;
begin
  if (ACol < 0) or (ACol >= FColumns.Count) then
    Result := ekText
  else
  if FindOwnEditor(FColumns[ACol].EditorName, Result) then
    Result := KindOfEditor(FColumns[ACol].EditorName, FColumns[ACol].EditorKind)
  else
  if FColumns[ACol].EditorKind <> ekText then
    Result := FColumns[ACol].EditorKind
  else
  if FColumns[ACol].ColumnType = ctBoolean then
    Result := ekCheckBox
  else
    Result := ekText;
end;

procedure TCustomGrid.SetEditTracking(AValue: Boolean);
begin
  if FEditTracking = AValue then
    Exit;

  FEditTracking := AValue;
  if AValue then
  begin
    if FChangeTracker = nil then
      FChangeTracker := TChangeTracker.Create;
  end
  else
  begin
    FreeAndNil(FChangeTracker);
  end;
end;

procedure TCustomGrid.ToggleBoolean;
begin
  ToggleCheckAt(FCol, FRow);
end;

function TCustomGrid.ToggleCheckAt(ACol, ARow: Integer): Boolean;
var
  LDataRow: Integer;
  LOldValue, LNewValue: string;
  LNow: UInt64;
begin
  Result := False;

  { 주의: <b>여기가 맞는 관문이다.</b> <c>CanEdit</c> 는 <b>글자를 고칠 수 있는가</b>를
    묻는다 — 체크 토글은 편집이 아니다. <c>CanEdit</c> 를 보면 <c>CheckMode</c> 를
    <c>cmAlways</c> 로 열어도 <c>goReadOnly</c> 그리드에서는 여기서 다시 막힌다.
    판정을 두 곳에 두면 한쪽만 여는 일이 반드시 생긴다 — 관문은 하나여야 한다. }
  if not CanToggleCheck(ACol, ARow) then
    Exit;

  { 더블클릭 시 2회 토글 방지 (300ms 디바운스) }
  LNow := GetTickCount64;
  if (LNow - FLastToggleTick) < 300 then
    Exit;
  FLastToggleTick := LNow;

  LDataRow := MapRow(ARow);
  LOldValue := GetCell(ACol, LDataRow);

  { 키로 기억하는 체크는 고른 표시다 — 데이터의 변경으로 치지 않는다(변경 추적·실행 취소 없음, SetCell 참조). }
  var LKeyCol: Integer;
  var LTracked := (FChangeTracker <> nil) and not KeyedCheckColumn(ACol, LKeyCol);

  { 주의: <b>판정은 <see cref="GridIsChecked"/> 하나로 한다.</b> 여기 판정이 그리기·머리글보다
    <b>좁으면</b>, 셀 값을 'YES' 로 주는 데이터 원본에서 <b>켤 수는 있는데 끌 수가
    없다</b> — 'YES' 를 못 알아보고 매번 "꺼짐"으로 판단해 다시 '1' 을 쓴다.
    주의: 쓰는 값은 <b>'1'/'0' 그대로</b> 둔다 — 이 값을 문자 그대로 저장해 온 앱이 있을 수 있다.
    읽는 쪽만 넓다. }
  if GridIsChecked(LOldValue) then
    LNewValue := '0'
  else
    LNewValue := '1';

  { 라디오 열 — 켜진 행을 다시 눌러도 꺼지지 않고, 켜면 나머지를 끈다(실행취소 한 번). }
  var LExclusive := FColumns[ACol].CheckExclusive;
  if LExclusive and (LNewValue = '0') then
  begin
    Exit;
  end;

  if LTracked then
    FChangeTracker.TrackCellChange(ACol, LDataRow, LOldValue, LNewValue);

  BeginUndoBatch;
  try
    SetCell(ACol, LDataRow, LNewValue);
    DoEditCommitted(ACol, LDataRow, LOldValue, LNewValue);

    if LExclusive then
    begin
      { 주의: 보이는 행만 돌면 필터에 가려진 행의 체크가 남아, 필터를 풀었을 때 둘이 켜져 있다.
        내부 모드는 저장된 행 전부를 돈다. 가상 모드는 그리드가 가려진 행을 알 수 없어 보이는 행만 돈다. }
      var LTotal := GetRowCount;
      if FDataMode = gdmInternal then
      begin
        LTotal := FRows.Count;
      end;

      for var LRow := 0 to LTotal - 1 do
      begin
        var LOtherRow := LRow;
        if FDataMode <> gdmInternal then
        begin
          LOtherRow := MapRow(LRow);
        end;

        if (LOtherRow < 0) or (LOtherRow = LDataRow) then
        begin
          Continue;
        end;

        var LOtherOld := GetCell(ACol, LOtherRow);
        if not GridIsChecked(LOtherOld) then
        begin
          Continue;
        end;

        if LTracked then
          FChangeTracker.TrackCellChange(ACol, LOtherRow, LOtherOld, '0');

        SetCell(ACol, LOtherRow, '0');
        DoEditCommitted(ACol, LOtherRow, LOtherOld, '0');
      end;
    end;
  finally
    EndUndoBatch;
  end;
  Invalidate;

  Result := True;
  DoCheckChange(ACol);
end;

procedure TCustomGrid.InsertEditableRow(AIndex: Integer);
var
  LRow: TRowData;
begin
  DataChanged;

  if FDataMode <> gdmInternal then
    Exit;

  if FChangeTracker = nil then
    Exit;

  if AIndex < 0 then
    AIndex := 0;
  if AIndex > FRows.Count then
    AIndex := FRows.Count;

  { 편집 중 삽입은 데이터 인덱스를 시프트시켜 FEditDataRow 가 다른 행을 가리키게 된다 —
    커밋 전에 편집을 먼저 종료한다(DeleteRow 와 동일 패턴, H1 계열). }
  HideEditor(False);

  { 실제 행 추가 }
  LRow := TRowData.Create;
  LRow.RowHeight := 0;
  SetLength(LRow.Cells, FColumns.Count);
  FRows.Insert(AIndex, LRow);

  { SortMap 조정 }
  for var I := 0 to FSortMap.Count - 1 do
  begin
    if FSortMap[I] >= AIndex then
      FSortMap[I] := FSortMap[I] + 1;
  end;
  AddToSortMap(AIndex, -1);

  { ChangeTracker 키 인덱스 조정 — Row >= AIndex 항목을 +1 시프트(FChanges/FRowStates/FModifiedRows 일괄) }
  FChangeTracker.ShiftRows(AIndex, 1);

  { 새 행을 rsInserted로 마킹 }
  FChangeTracker.TrackRowInserted(AIndex);

  { 주의: 표시 위치·삽입 표시가 정해진 <b>뒤에</b> 기록한다 — 다시하기가 둘 다 되살린다. }
  RecordRowInserted(AIndex);

  { 활성 필터 시 FFilteredMap 재구성(삽입 시프트 + 신규 행 판정). 배치 중엔 EndUpdate. }
  if HasActiveFilters and (FUpdateCount = 0) then
    RebuildFilterMap;

  if FUpdateCount = 0 then
  begin
    UpdateIndicatorOffset;
    if UseDisplayRows then
      RebuildRows;   { 표시 행 모드: FDisplayRows.DataRow 재계산(삽입 후 셀 밀림 방지) }
    UpdateScrollBars;
    Invalidate;
  end;
end;

procedure TCustomGrid.DeleteEditableRow(AIndex: Integer);
begin
  if FChangeTracker = nil then
    Exit;

  if (AIndex < 0) or (AIndex >= FRows.Count) then
    Exit;

  { 주의: 아직 저장된 적 없는 새 행은 「지움 표시」가 아니라 그냥 없앤다. 표시만 하면 삽입 상태가 삭제 상태에 덮여,
    저장할 때 있지도 않은 행의 DELETE 가 나가고, 되살리면 INSERT 가 빠진다. }
  if FChangeTracker.GetRowState(AIndex) = rsInserted then
  begin
    DeleteRow(AIndex);

    Exit;
  end;

  FChangeTracker.TrackRowDeleted(AIndex);
  Invalidate;
end;

procedure TCustomGrid.UndeleteRow(AIndex: Integer);
begin
  if FChangeTracker = nil then
    Exit;

  if FChangeTracker.GetRowState(AIndex) = rsDeleted then
  begin
    FChangeTracker.ClearRowState(AIndex);
    Invalidate;
  end;
end;

procedure TCustomGrid.DiscardAllChanges;
var
  LChanges: TArray<TCellChange>;
  LInserted: TArray<Integer>;
  I: Integer;
begin
  DataChanged;

  if FChangeTracker = nil then
    Exit;

  // 편집 중인 칸이 사라질 행에 있을 수 있다 — 받아들이지 않고 닫는다.
  if FEditing then
  begin
    HideEditor(False);
  end;

  BeginUpdate;
  try
    { 수정된 셀들의 OldValue 복원 }
    LChanges := FChangeTracker.GetAllChanges;
    for I := 0 to High(LChanges) do
      SetCell(LChanges[I].Col, LChanges[I].Row, LChanges[I].OldValue);
  finally
    EndUpdate;
  end;

  { 삽입된 행들을 역순으로 제거 }
  LInserted := FChangeTracker.GetInsertedRows;
  for I := High(LInserted) downto 0 do
  begin
    if (LInserted[I] >= 0) and (LInserted[I] < FRows.Count) then
    begin
      FRows.Delete(LInserted[I]);

      { SortMap 조정 }
      for var J := FSortMap.Count - 1 downto 0 do
      begin
        if FSortMap[J] = LInserted[I] then
          FSortMap.Delete(J)
        else
        if FSortMap[J] > LInserted[I] then
          FSortMap[J] := FSortMap[J] - 1;
      end;
    end;
  end;

  FChangeTracker.Clear;

  { 주의: 행을 직접 뺐으므로 그 행 번호를 든 것들을 여기서 다시 맞춘다. 맞추지 않으면 필터 중에는 빈 유령 행이 남고,
    그룹·디테일 중에는 표시 행이 다른 데이터를 가리켜 그 뒤의 편집이 다른 행에 쓰인다.
    실행 취소 기록과 병합·선택도 옛 번호를 들고 있어 함께 비운다. }
  if Length(LInserted) > 0 then
  begin
    FUndo.Clear;
    FMerges.Clear;
    ClearSelectionAndNotify;

    if HasActiveFilters then
    begin
      RebuildFilterMap;
    end;

    DoSort;
  end;

  if FUpdateCount = 0 then
  begin
    UpdateIndicatorOffset;
    UpdateScrollBars;
    Invalidate;
  end;
end;

procedure TCustomGrid.EndUpdate;
begin
  Dec(FUpdateCount);
  if FUpdateCount <= 0 then
  begin
    FUpdateCount := 0;

    { 배치 중 행 삽입/삭제·셀 변경으로 FFilteredMap 이 어긋났을 수 있어, 필터 활성 시 1회 재구성한다
      (개별 뮤테이션은 배치 중 재구성을 건너뛰어 O(n^2) 를 피하고 여기서 한 번에 정리). }
    if HasActiveFilters then
      RebuildFilterMap
    else
    if FSortPending then
      DoSort;

    FSortPending := False;

    if FSelectionNotifyPending then
    begin
      FSelectionNotifyPending := False;
      DoSelectionChanged;
    end;

    UpdateIndicatorOffset;
    if UseDisplayRows then
      RebuildRows;
    UpdateMetrics;
    UpdateScrollBars;
    Invalidate;
  end;
end;

procedure TCustomGrid.InvalidateRow(ARow: Integer);
var
  LY, LH: Integer;
  LR: TRect;
begin
  if FUpdateCount > 0 then
  begin
    Exit;
  end;

  { 고정 행은 언제나 보인다 — 스크롤 범위 밖이어도 걸러 내지 않는다. }
  if (ARow >= EffectiveFixedRows) and
     ((ARow < FTopRow) or (ARow >= FTopRow + FVisibleRowCount + 1)) then
  begin
    Exit;
  end;

  LY := RowTop(ARow);
  LH := GetActualRowHeight(ARow);
  LR := Rect(0, LY, ClientWidth, LY + LH);

  if HandleAllocated then
    Invalidate;  { the control's own: Handle is a message-only window (windowless SC), InvalidateRect on it paints nothing }
end;

procedure TCustomGrid.InvalidateCell(ACol, ARow: Integer);
var
  LR: TRect;
begin
  if FUpdateCount > 0 then
  begin
    Exit;
  end;

  { 고정 행은 언제나 보인다 — 스크롤 범위 밖이어도 걸러 내지 않는다. }
  if (ARow >= EffectiveFixedRows) and
     ((ARow < FTopRow) or (ARow >= FTopRow + FVisibleRowCount + 1)) then
  begin
    Exit;
  end;

  if (ACol < 0) or (ACol >= FColumns.Count) then
  begin
    Exit;
  end;

  LR := CellRect(ACol, ARow);
  if LR.IsEmpty then
  begin
    Exit;
  end;

  if HandleAllocated then
    Invalidate;  { the control's own: Handle is a message-only window (windowless SC), InvalidateRect on it paints nothing }
end;

procedure TCustomGrid.InvalidateHeaderBand;
var
  LR: TRect;
begin
  { 헤더 호버 컬럼 변경 시 헤더 띠만 다시 그린다 — 전체 Invalidate 회피.
    PaintHeader 가 칠하는 영역과 정확히 동일한 사각형. }
  if FUpdateCount > 0 then
  begin
    Exit;
  end;

  if not FShowHeader then
  begin
    Exit;
  end;

  if not HandleAllocated then
  begin
    Exit;
  end;

  LR := Rect(0, GetExtraTopHeight, ClientWidth, GetExtraTopHeight + HeaderTotalHeight);
  Invalidate;  { the control's own: Handle is a message-only window (windowless SC), InvalidateRect on it paints nothing }
end;

procedure TCustomGrid.InvalidateHScrollBand;
var
  LR: TRect;
  LTop: Integer;
begin
  { 수평 스크롤바 호버 변경 시 스크롤바 띠만 다시 그린다 — PaintHScrollBar 가
    칠하는 영역과 정확히 동일한 사각형. }
  if FUpdateCount > 0 then
  begin
    Exit;
  end;

  if not HandleAllocated then
  begin
    Exit;
  end;

  if GetEffectiveHScrollHeight <= 0 then
  begin
    Exit;
  end;

  LTop := DataBottom + FooterAreaHeight;
  LR := Rect(0, LTop, DataRight, LTop + GetEffectiveHScrollHeight);
  // 확장된 띠는 위쪽 내용에 겹친다 — 접힐 때 그 자리도 다시 그려야 잔상이 남지 않는다.
  LR.Top := System.Math.Min(LR.Top, LR.Bottom - TScrollBarRenderer.ExpandedThickness(CurrentPPI));
  Invalidate;  { the control's own: Handle is a message-only window (windowless SC), InvalidateRect on it paints nothing }
end;

procedure TCustomGrid.InvalidateVScrollBand;
var
  LR: TRect;
begin
  { 수직 스크롤바 호버 변경 시 스크롤바 띠만 다시 그린다 — PaintVScrollBar 가
    칠하는 영역과 정확히 동일한 사각형. }
  if FUpdateCount > 0 then
  begin
    Exit;
  end;

  if not HandleAllocated then
  begin
    Exit;
  end;

  LR := Rect(DataRight, 0, ClientWidth, DataBottom);
  // 확장된 띠는 왼쪽 내용에 겹친다 — 접힐 때 그 자리도 다시 그려야 잔상이 남지 않는다.
  LR.Left := System.Math.Min(LR.Left, ClientWidth - TScrollBarRenderer.ExpandedThickness(CurrentPPI));
  Invalidate;  { the control's own: Handle is a message-only window (windowless SC), InvalidateRect on it paints nothing }
end;

function TCustomGrid.SubTextRowHeight: Integer;
begin
  Result := 0;

  for var I := 0 to FColumns.Count - 1 do
  begin
    if FColumns[I].Visible and (FColumns[I].SubTextColumn >= 0) then
    begin
      { 한 줄 + 작은 한 줄 ≈ 기본의 1.4배. 24 → 34 로, 앱이 손으로 박던 값과 같아진다. }
      Result := Sc96(FDefaultRowHeight) + MulDiv(Sc96(FDefaultRowHeight), 40, 100);
      Exit;
    end;
  end;
end;

function TCustomGrid.CellTextAvailWidth(ACol, ARow: Integer): Integer;
begin
  Result := 0;
  if (ACol < 0) or (ACol >= FColumns.Count) then
  begin
    Exit;
  end;

  { 기본 그리기(DrawTextRect)의 좌우 패딩 4 씩 — 헤더 툴팁 판정이 쓰는 8 과 같은 값이다. }
  Result := Sc96(FColumns[ACol].Width) - 8;
end;

function TCustomGrid.CellTextLeft(ACol, ARow: Integer): Integer;
begin
  Result := 0;
  if (ACol < 0) or (ACol >= FColumns.Count) then
  begin
    Exit;
  end;

  { 기본 그리기(DrawTextRect)의 좌측 패딩 — CellTextAvailWidth 가 빼는 8 의 절반이다. }
  Result := CellRect(ACol, ARow).Left + 4;
end;

procedure TCustomGrid.ShowCellHintAt(ACol, ARow: Integer; const AText: string);
begin
  { 같은 셀·같은 글이면 그대로 둔다 — 매 마우스 이동마다 다시 띄우면 깜빡인다. }
  if (AText = FCellHintText) and (ACol = FCellHintCol) and (ARow = FHintRow) then
  begin
    Exit;
  end;

  FCellHintText := AText;
  FCellHintCol := ACol;
  FHintRow := ARow;

  if AText = '' then
  begin
    if Assigned(FCellHint) then
    begin
      { a hint that fits in the form is drawn on its overlay and has no window: this takes either away }
      FCellHint.ReleaseHandle;
    end;

    if Assigned(FCellHintWatch) then
    begin
      Vcl.Timers.TTimer(FCellHintWatch).Enabled := False;
    end;

    Exit;
  end;

  { 주의: 풍선은 따로 뜬 창이라 표가 가려져도 남는다 — 마우스가 움직이지 않은 채 표가 든 쪽(탭)이 숨으면 떠날 때의
    통지(CMMouseLeave)가 오지 않는다. 떠 있는 동안만 표가 보이는지 살핀다. }
  if FCellHintWatch = nil then
  begin
    var LWatch := Vcl.Timers.TTimer.Create(Self);
    LWatch.Interval := 200;
    LWatch.OnTimer := CellHintWatchTick;
    FCellHintWatch := LWatch;
  end;

  Vcl.Timers.TTimer(FCellHintWatch).Enabled := True;

  if FCellHint = nil then
  begin
    FCellHint := THintWindow.Create(Self);
  end;

  { 테마 색·글꼴 — 그리드와 같은 글꼴이라야 툴팁이 <b>셀 글자의 연장</b>으로 읽힌다. }
  var LHintStyle := ResolvedPartStyle('hint', ssNormal);
  var LHintBg: TColor;
  ResolveStyleColor(LHintStyle.Bg, Vcl.Themes.Theme('bg'), LHintBg);
  FCellHint.Color := LHintBg;
  FCellHint.Font.Name := Canvas.Font.Name;
  FCellHint.Font.Size := Canvas.Font.Size;

  { 주의: <b>커서가 아니라 셀 자리에 띄운다.</b> 이 툴팁은 잘린 글자의 <b>연장</b>이라,
    커서를 따라다니면 눈이 원래 글자와 이어 읽지 못하고 셀 안에서 움직일 때마다 툴팁이
    같이 흔들린다. 글자가 시작하는 자리에 맞추면 잘린 부분만 이어 보인다. }
  var LCell := CellRect(ACol, ARow);
  var LRect := FCellHint.CalcHintRect(Width * 2, AText, nil);
  var LTopLeft := ClientToScreen(Point(CellTextLeft(ACol, ARow) - 4, LCell.Top));
  OffsetRect(LRect, LTopLeft.X, LTopLeft.Y);

  FCellHint.ActivateHint(LRect, AText);
end;

procedure TCustomGrid.CellHintWatchTick(ASender: TObject);
begin
  if not Showing then
  begin
    ShowCellHintAt(-1, -1, '');
  end;
end;

function TCustomGrid.TruncatedCellHint(ACol, ARow: Integer): string;
begin
  Result := '';

  var LAvail := CellTextAvailWidth(ACol, ARow);
  if LAvail <= 0 then
  begin
    Exit;
  end;

  var LDataRow := MapRow(ARow);
  if LDataRow < 0 then
  begin
    Exit;
  end;

  var LMain := FormatDisplayValue(GetCell(ACol, LDataRow), FColumns[ACol], LDataRow);

  { 둘째 줄(SubTextColumn)이 있으면 그 줄도 잰다 — 위는 들어가는데 아래만 잘리는 경우가 흔하다. }
  var LSub := '';
  var LSubCol := FColumns[ACol].SubTextColumn;
  if (LSubCol >= 0) and (LSubCol < FColumns.Count) and (LSubCol <> ACol) then
  begin
    LSub := FormatDisplayValue(GetCell(LSubCol, LDataRow), FColumns[LSubCol], LDataRow);
  end;

  { 주의: <b>여기는 그리기 <u>밖</u>이다</b> — <c>MouseMove</c> 가 부른다. 그때 <c>D2D</c> 는
    아직 <c>nil</c> 일 수 있는데(첫 <c>Paint</c> 전, 또는 디바이스 재생성 직후) 그대로 쓰면
    <b>마우스를 올리는 순간 AV</b> 다.
    주의: <c>InitD2D</c> 로 <b>깨워서</b> 쓴다 — 재기만 하고 나가면 첫 이동에서는 툴팁이 영영
    안 뜬다. 그래도 없으면 잘렸는지 알 수 없으므로 <b>띄우지 않는다</b>(빈 문자열). }
  InitD2D;
  if D2D = nil then
  begin
    Exit;
  end;

  { 주의: <b>줄마다 제 글꼴로 잰다.</b> 둘째 줄은 작은 글씨라 같은 글자라도 더 들어간다 —
    한 글꼴로 재면 아래 줄에 툴팁이 잘못 뜬다. }
  var LCut := False;

  D2D.SetFont(Canvas.Font.Name, Canvas.Font.Size);
  if (LMain <> '') and (D2D.TextWidth(LMain) > LAvail) then
  begin
    LCut := True;
  end;

  if LSub <> '' then
  begin
    var LSubSize := Canvas.Font.Size + FColumns[ACol].SubTextFontDelta;
    if LSubSize < 6 then
    begin
      LSubSize := 6;
    end;

    D2D.SetFont(Canvas.Font.Name, LSubSize);
    if D2D.TextWidth(LSub) > LAvail then
    begin
      LCut := True;
    end;

    { 주의: 글꼴을 되돌린다 — 이 캔버스는 곧이어 셀을 그리는 데 그대로 쓰인다. }
    D2D.SetFont(Canvas.Font.Name, Canvas.Font.Size);
  end;

  if not LCut then
  begin
    Exit;
  end;

  { 잘린 줄이 하나라도 있으면 <b>그 셀의 전부</b>를 보여 준다 — 어느 줄이 잘렸는지 따져
    한 줄만 내면 사용자는 나머지를 보려고 다시 마우스를 옮겨야 한다. }
  Result := LMain;
  if LSub <> '' then
  begin
    if Result <> '' then
    begin
      Result := Result + sLineBreak;
    end;

    Result := Result + LSub;
  end;
end;

function TCustomGrid.GetActualRowHeight(ARow: Integer): Integer;
begin
  // 주의: 행 높이 프로퍼티는 96DPI 논리값이고 여기서 화면 px 로 올린다. 맨값을 쓰면
  //   고배율에서 글자만 커지고 행·머리글·열 폭은 96DPI 크기로 남는다(열 폭도 같은 규칙 — Sc96).
  if (FDataMode = gdmInternal) and (ARow >= 0) and (ARow < FRows.Count) then
  begin
    Result := Sc96(TRowData(FRows[ARow]).RowHeight);
    if Result <= 0 then
      Result := Sc96(FDefaultRowHeight);
  end
  else
    Result := Sc96(FDefaultRowHeight);

  { 주의: 두 줄 컬럼이 있으면 기본 높이를 <b>자동으로</b> 늘린다 — 앱이 숫자를 박게 두면
    글꼴·배율이 바뀔 때마다 어긋난다. 행별로 명시한 높이와 OnGetRowHeight 는 그대로 이긴다. }
  if Result = Sc96(FDefaultRowHeight) then
  begin
    var LNeed := SubTextRowHeight;
    if LNeed > Result then
    begin
      Result := LNeed;
    end;
  end;

  { 이벤트로 오버라이드 가능 (virtual/internal 모두) }
  if Assigned(FOnGetRowHeight) then
    FOnGetRowHeight(Self, ARow, Result);

  { 주의: 줄 수를 <b>마지막에</b> 곱한다 — 앱이 이벤트로 준 높이도 줄 수만큼 늘어나야 한다.
    평면 그리드는 RowLineCount = 1 이라 결과가 같다. }
  var LLines := RowLineCount;
  if LLines > 1 then
  begin
    Result := Result * LLines;
  end;

  { 주의: 디테일 행은 자체 높이를 쓸 수 있다. 줄 수를 곱한 <b>뒤</b>에 덮어쓴다 —
    디테일은 다중 줄이 아니므로 곱셈이 끼면 안 된다. }
  if IsDetailRow(ARow) and (FDetailRowHeight > 0) then
  begin
    Result := MulDiv(FDetailRowHeight, FCurrentPPI, 96);
  end;

  { 미리보기 밴드 — 데이터 행 아래에 한 칸을 더 붙인다(긴 설명·비고를 컬럼 폭에 묶이지
    않고 행 전체 폭으로 보여 주는 자리). 주의: 셀 사각형은 이만큼 <b>빼고</b> 잡는다
    (PreviewBandHeight 참조) — 안 그러면 편집기와 클릭 판정이 미리보기까지 덮는다. }
  Inc(Result, PreviewBandHeight(ARow));
end;

function TCustomGrid.PreviewBandHeight(ARow: Integer): Integer;
begin
  Result := 0;
  if FRowPreviewHeight <= 0 then
  begin
    Exit;
  end;

  { 데이터 행에만 붙인다 — 그룹 머리글·디테일 행에는 미리보기가 없다. }
  if IsDetailRow(ARow) then
  begin
    Exit;
  end;

  if IsGrouped and (ARow >= 0) and (ARow < FDisplayRows.Count) and
    (FDisplayRows[ARow].Kind <> drData) then
  begin
    Exit;
  end;

  Result := MulDiv(FRowPreviewHeight, FCurrentPPI, 96);
end;

function TCustomGrid.RowPreviewText(ARow: Integer): string;
begin
  Result := '';
  if not Assigned(FOnGetRowPreview) then
  begin
    Exit;
  end;

  var LDataRow := MapRow(ARow);
  if LDataRow < 0 then
  begin
    Exit;
  end;

  FOnGetRowPreview(Self, LDataRow, Result);
end;

function TCustomGrid.GetCell(ACol, ARow: Integer): string;
var
  LRow: TRowData;
begin
  Result := '';

  { 키로 기억하는 체크 열: 값은 셀이 아니라 「이 행의 키가 체크됐는가」다. 읽는 길이 여기 하나라 그리기·머리글·
    정렬·내보내기가 모두 같은 답을 본다. }
  if FHasKeyedChecks then
  begin
    var LKeyCol: Integer;
    if KeyedCheckColumn(ACol, LKeyCol) then
    begin
      Exit(if FColumns[ACol].GetKeyChecked(GetCell(LKeyCol, ARow)) then '1' else '0');
    end;
  end;

  if FDataMode = gdmVirtual then
  begin
    { ARow < 0 (MapRow 이 매핑 불가로 -1 반환)이면 콜백에 음수 행을 넘기지 않는다 — 사용자 코드의
      음수 배열 인덱스 방지. }
    if (ARow >= 0) and Assigned(FOnGetCellText) then
      FOnGetCellText(Self, ACol, ARow, Result);
    Exit;
  end;

  if (ARow >= 0) and (ARow < FRows.Count) then
  begin
    LRow := TRowData(FRows[ARow]);
    if (ACol >= 0) and (ACol < Length(LRow.Cells)) then
      Result := LRow.Cells[ACol];
  end;
end;

function TCustomGrid.DataRowCount: Integer;
begin
  if FDataMode = gdmInternal then
  begin
    Result := FRows.Count;
  end
  else
  begin
    Result := FVirtualRowCount;
  end;
end;

function TCustomGrid.GetRowCount: Integer;
begin
  if UseDisplayRows then
    Result := FDisplayRows.Count
  else
  if HasActiveFilters then
    Result := FFilteredMap.Count
  else
  if FDataMode = gdmInternal then
    Result := FRows.Count
  else
    Result := FVirtualRowCount;

  { 새 항목 행은 데이터가 없는 한 줄을 맨 아래에 더한다. MapRow 는 이 인덱스를
    범위 밖으로 보고 -1(데이터 없음)을 돌려주므로 셀 조회·트래커가 그대로 안전하다. }
  if NewItemRowEnabled then
  begin
    Inc(Result);
  end;
end;

function TCustomGrid.IsColumnDisplayed(ACol: Integer): Boolean;
begin
  Result := (ACol >= 0) and (ACol < FColumns.Count) and FColumns[ACol].Visible;
end;

function TCustomGrid.DisplayedColFrom(ACol, ADelta: Integer): Integer;
begin
  { 주의: 키로 옮겨 가는 칸은 보이는 열이어야 한다. 숨긴 열에 서면 편집기가 옆 칸 자리에 뜨고, 친 값과 Delete 가
    보이지 않는 열에 써진다. }
  Result := ACol + ADelta;
  while (Result >= 0) and (Result < FColumns.Count) and not IsColumnDisplayed(Result) do
  begin
    Inc(Result, ADelta);
  end;

  if (Result < 0) or (Result >= FColumns.Count) then
  begin
    Result := -1;
  end;
end;

procedure TCustomGrid.SyncSelectionToCurrent;
begin
  { 주의: 현재 칸을 코드로 옮기는 길(Row·Col 대입, 편집기 안의 Enter·Tab·방향키, 증분 검색)도 키보드 이동과 같은
    선택 상태를 남겨야 한다. 행 목록만 채우면 칸 모드에서 강조와 복사가 옛 칸에 남고(복사는 행 전체로 바뀐다),
    앵커를 두면 다음 Shift+이동이 옛 자리에서 범위를 잡는다. }
  FSelectedRows.Clear;

  if FSelectionMode = smRow then
  begin
    FSelection.Clear;
    if FRow >= 0 then
    begin
      FSelectedRows.Add(FRow);
    end;
  end
  else
  if (FCol >= 0) and (FCol < FColumns.Count) and (FRow >= 0) then
  begin
    FSelection.SelectRange(TGridRange.Cell(FCol, FRow));
  end
  else
  begin
    FSelection.Clear;
  end;

  FSelAnchorCol := FCol;
  FSelAnchorRow := FRow;
end;

function TCustomGrid.FirstVisibleColumn: Integer;
begin
  for var I := 0 to FColumns.Count - 1 do
  begin
    if FColumns[I].Visible then
    begin
      Exit(I);
    end;
  end;

  Result := -1;
end;

function TCustomGrid.CanMoveRows: Boolean;
begin
  { 화면 순서 = 저장 순서일 때만 옮긴다. 정렬·필터·그룹 중 하나라도 걸리면 두 순서가
    갈라져, 사용자가 놓은 자리와 실제로 들어가는 자리가 달라진다. }
  { 주의: 마스터-디테일도 막는다 — 디테일 행이 끼면 화면 행 번호가 데이터 행 번호와 갈라지는데, 이동 경로는 모두
    Row 를 데이터 행으로 쓴다(펼친 디테일 위에서 「위로」를 누르면 다른 마스터가 옮겨졌다). }
  Result := FAllowRowMove and not IsGrouped and not HasActiveFilters and
    (FSortKeys.Count = 0) and not UseDisplayRows;

  if not Result then
  begin
    Exit;
  end;

  { 주의: 가상 모드는 행을 그리드가 소유하지 않아 <b>직접 옮길 수 없다</b>. 그렇다고 끌기를
    막아 두면 소유자가 대신 옮길 창구까지 사라진다 — OnRowMoveRequest 가 붙어 있으면
    「요청만 하는」 이동을 허용한다. }
  if FDataMode <> gdmInternal then
  begin
    Result := Assigned(FOnRowMoveRequest);
  end;
end;

procedure TCustomGrid.DoRowMoveRequest(AFrom, ATo: Integer; var AHandled: Boolean);
begin
  if Assigned(FOnRowMoveRequest) then
  begin
    FOnRowMoveRequest(Self, AFrom, ATo, AHandled);
  end;
end;

function TCustomGrid.RowAtPos(AX, AY: Integer): Integer;
begin
  Result := -1;

  { 주의: 자료 영역 밖은 걸러 낸다 — 인디케이터·스크롤바 위에서도 행 번호를 돌려주면
    앱이 엉뚱한 자리에 놓는다. 가로 범위는 AutoWidth·TotalColumnsWidth 와 <b>같은
    두 값</b>으로 잰다(IndicatorOffset ~ DataRight) — 셈을 새로 만들지 않는다. }
  if (AX < IndicatorOffset) or (AX >= DataRight) then
  begin
    Exit;
  end;

  Result := RowAtY(AY);
end;

function TCustomGrid.MoveRow(AFrom, ATo: Integer): Boolean;
begin
  DataChanged;

  Result := False;

  if not CanMoveRows or (AFrom = ATo) then
  begin
    Exit;
  end;

  { 가상 모드는 자료가 앱의 것이다 — 옮겨 달라고 요청하고 결과를 그대로 돌려준다.
    내부 배열(FRows)은 건드리지 않으며 실행 취소 이력에도 남기지 않는다. }
  if FDataMode <> gdmInternal then
  begin
    if (AFrom < 0) or (AFrom >= GetRowCount) or (ATo < 0) or (ATo >= GetRowCount) then
    begin
      Exit;
    end;

    DoRowMoveRequest(AFrom, ATo, Result);
    if Result then
    begin
      Invalidate;
      RowWasMoved(AFrom, ATo);
    end;

    Exit;
  end;

  if (AFrom < 0) or (AFrom >= FRows.Count) or (ATo < 0) or (ATo >= FRows.Count) then
  begin
    Exit;
  end;

  FRows.Move(AFrom, ATo);
  RecordRowMoved(AFrom, ATo);

  // 변경 추적의 표시도 행을 따라 옮긴다(TChangeTracker.MoveRow 의 주의 참조).
  if FChangeTracker <> nil then
  begin
    FChangeTracker.MoveRow(AFrom, ATo);
  end;

  { 뷰 인덱스 기반 선택은 순서가 바뀌면 엉뚱한 행을 가리킨다 — 정렬·필터와 같은 규칙. }
  ClearSelectionAndNotify;
  FMerges.Clear;

  DoSort;   { FSortMap 재구성(정렬키가 없으므로 항등 매핑이 다시 만들어진다) }
  FRow := ATo;
  Invalidate;

  Result := True;
  RowWasMoved(AFrom, ATo);
end;

function TCustomGrid.PointerAction: TGridPointerAction;
begin
  if FResizing then
  begin
    Result := gpaSizeColumn;
  end
  else
  if FRowResizing then
  begin
    Result := gpaSizeRow;
  end
  else
  if FDraggingCol >= 0 then
  begin
    Result := gpaMoveColumn;
  end
  else
  if FRowMoveFrom >= 0 then
  begin
    Result := gpaMoveRow;
  end
  else
  if FCellDragging or FIndicatorDragging then
  begin
    Result := gpaSelectCells;
  end
  else
  begin
    Result := gpaNone;
  end;
end;

procedure TCustomGrid.PointerActionStarted;
begin
end;

function TCustomGrid.CanMoveColumn(ACol: Integer): Boolean;
begin
  Result := True;
end;

procedure TCustomGrid.StartSizingColumn(ACol, AX: Integer);
begin
  FResizing := True;
  FResizeColIndex := ACol;
  FResizeStartX := AX;
  FResizeStartWidth := Sc96(FColumns[ACol].Width);
  PointerActionStarted;
end;

procedure TCustomGrid.StartSizingRow(ARow, AY: Integer);
begin
  FRowResizing := True;
  FResizeRowIndex := ARow;
  FResizeStartY := AY;
  FResizeStartHeight := GetActualRowHeight(ARow);
  PointerActionStarted;
end;

procedure TCustomGrid.StartMovingColumn(ACol, AX, AY: Integer);
begin
  FDraggingCol := ACol;
  FDragStartX := AX;
  FDragX := AX;
  FDragY := AY;
  FDragInsertPos := ACol;
  PointerActionStarted;
end;

procedure TCustomGrid.StartMovingRow(ARow: Integer);
begin
  FRowMoveFrom := ARow;
  FRowMoveTo := ARow;
  PointerActionStarted;
end;

procedure TCustomGrid.RowWasMoved(AFrom, ATo: Integer);
begin
end;

procedure TCustomGrid.RowHeightWasSet(ARow: Integer);
begin
end;

procedure TCustomGrid.LayoutMayHaveChanged;
begin
end;

procedure TCustomGrid.MoveCurrentTo(ACol, ARow: Integer; AKeepAnchor, AShow: Boolean);
begin
  if FEditing then
  begin
    HideEditor(True);
    if FEditing then
    begin
      Exit;   { 검증 거부 — 편집기가 남아 있는 동안은 옮기지 않는다 }
    end;
  end;

  var LAnchorCol := FSelAnchorCol;
  var LAnchorRow := FSelAnchorRow;
  FCol := ACol;
  FRow := ARow;
  SyncSelectionToCurrent;

  if AKeepAnchor and IsRangeSelect and (LAnchorCol >= 0) and (LAnchorRow >= 0) then
  begin
    FSelAnchorCol := LAnchorCol;
    FSelAnchorRow := LAnchorRow;

    if FSelectionMode = smRow then
    begin
      FSelectedRows.Clear;
      for var I := Min(LAnchorRow, ARow) to Max(LAnchorRow, ARow) do
      begin
        FSelectedRows.Add(I);
      end;
    end
    else
    begin
      FSelection.SelectRange(TGridRange.Create(LAnchorCol, LAnchorRow, ACol, ARow));
    end;
  end;

  if AShow then
  begin
    MakeCellVisible(ACol, ARow);
  end;

  Invalidate;
end;

function TCustomGrid.NewItemRowEnabled: Boolean;
begin
  { 주의: 그룹 모드에서는 넣지 않는다 — 표시 행이 그룹 헤더·푸터와 섞여 있어 '맨 아래 한 줄'이
    어느 그룹에 속하는지 정할 수 없다. 가상 모드도 행을 그리드가 소유하지 않아 제외. }
  Result := FShowNewItemRow and (FDataMode = gdmInternal) and not IsGrouped;
end;

function TCustomGrid.IsNewItemRow(ARow: Integer): Boolean;
begin
  Result := NewItemRowEnabled and (ARow >= 0) and (ARow = GetRowCount - 1);
end;

procedure TCustomGrid.AddSelectedRange(ALeft, ATop, ARight, ABottom: Integer);
begin
  FSelection.AddRange(TGridRange.Create(ALeft, ATop, ARight, ABottom));
  Invalidate;

  DoSelectionChanged;
end;

function TCustomGrid.UseDisplayRows: Boolean;
begin
  { 그룹화든 마스터-디테일이든 화면 행이 데이터 행과 1:1 이 아니면 표시 행을 쓴다. }
  Result := IsGrouped or HasDetails;
end;

function TCustomGrid.DetailPathKey(AMasterDataRow: Integer): string;
begin
  { 주의: 데이터 행 기준이다. 뷰 인덱스로 잡으면 정렬 한 번에 엉뚱한 행이 펼쳐진다. }
  Result := 'D:' + IntToStr(AMasterDataRow);
end;

function TCustomGrid.IsDetailExpanded(AMasterDataRow: Integer): Boolean;
begin
  { 주의: 그룹은 <b>접힌</b> 것을 사전에 담지만 디테일은 <b>펼친</b> 것을 담는다 —
    디테일은 닫혀 있는 것이 기본이라 담는 쪽을 뒤집는다. 같은 사전을 쓰되 키 접두어로 가른다. }
  { 주의: 내부 모드에서는 <b>행 객체</b>에 적는다 — 행 번호 열쇠는 행을 끼우거나 지우면 옆 행을 가리킨다.
    가상 모드는 행의 정체를 앱이 쥐고 있어 번호 말고는 열쇠가 없다. }
  if FDataMode = gdmInternal then
  begin
    Result := (AMasterDataRow >= 0) and (AMasterDataRow < FRows.Count) and
      TRowData(FRows[AMasterDataRow]).DetailExpanded;
    Exit;
  end;

  Result := FCollapsedGroups.ContainsKey(DetailPathKey(AMasterDataRow));
end;

function TCustomGrid.IsDetailRow(AVisualRow: Integer): Boolean;
begin
  Result := False;

  if not UseDisplayRows or (AVisualRow < 0) or (AVisualRow >= FDisplayRows.Count) then
  begin
    Exit;
  end;

  Result := FDisplayRows[AVisualRow].Kind in [drDetailHeader, drDetail];
end;

procedure TCustomGrid.ToggleDetail(AMasterDataRow: Integer);
begin
  if AMasterDataRow < 0 then
  begin
    Exit;
  end;

  if FDataMode = gdmInternal then
  begin
    if AMasterDataRow >= FRows.Count then
    begin
      Exit;
    end;

    var LMaster := TRowData(FRows[AMasterDataRow]);
    LMaster.DetailExpanded := not LMaster.DetailExpanded;
  end
  else
  begin
    var LKey := DetailPathKey(AMasterDataRow);

    if FCollapsedGroups.ContainsKey(LKey) then
    begin
      FCollapsedGroups.Remove(LKey);
    end
    else
    begin
      FCollapsedGroups.AddOrSetValue(LKey, True);
    end;
  end;

  RebuildRows;
  UpdateMetrics;
  Invalidate;
end;

procedure TCustomGrid.AppendDetailRows(AMasterDataRow: Integer);
begin
  if not HasDetails or not IsDetailExpanded(AMasterDataRow) then
  begin
    Exit;
  end;

  var LCount := DetailRowCount(AMasterDataRow);

  if LCount = 0 then
  begin
    Exit;
  end;

  if FShowDetailHeader then
  begin
    var LHdr := Default(TDisplayRow);
    LHdr.Kind := drDetailHeader;
    LHdr.DataRow := AMasterDataRow;
    LHdr.GroupCol := -1;
    LHdr.DetailRow := -1;
    FDisplayRows.Add(LHdr);
  end;

  for var D := 0 to LCount - 1 do
  begin
    var LDet := Default(TDisplayRow);
    LDet.Kind := drDetail;
    LDet.DataRow := AMasterDataRow;
    LDet.GroupCol := -1;
    LDet.DetailRow := D;
    FDisplayRows.Add(LDet);
  end;
end;

procedure TCustomGrid.RebuildRows;
begin
  DataChanged;

  { 주의: 수동 병합은 <b>화면 행</b> 번호로 적혀 있다. 그룹 머리글이나 펼친 디테일이 사이에 끼면 그 번호가 다른 줄을
    가리켜, 병합이 머리글·디테일 줄을 덮거나 엉뚱한 데이터 행을 묶는다. 정렬·필터 때와 같이 비운다. }
  if (FMerges.Count > 0) and (IsGrouped or HasDetails) then
  begin
    FMerges.Clear;
  end;

  if IsGrouped then
  begin
    { 그룹 경로 — 데이터행 emit 안에서 디테일도 함께 넣는다. }
    BuildDisplayRows;

    Exit;
  end;

  FDisplayRows.Clear;

  if not HasDetails then
  begin
    Exit;
  end;

  { 주의: 보이는 행의 출처는 FSortMap 하나다 — MapRow 의 비-그룹 경로가 그것만 본다.
    필터·정렬을 여기서 다시 해석하면 두 곳이 갈라진다. }
  for var I := 0 to FSortMap.Count - 1 do
  begin
    var LDataRow := FSortMap[I];

    var LRow := Default(TDisplayRow);
    LRow.Kind := drData;
    LRow.DataRow := LDataRow;
    LRow.GroupCol := -1;
    LRow.DetailRow := -1;
    FDisplayRows.Add(LRow);

    AppendDetailRows(LDataRow);
  end;
end;

function TCustomGrid.HasDetails: Boolean;
begin
  { 주의: 스위치를 따로 두지 않는다 — 채울 사람이 없으면 펼칠 것도 없다. }
  Result := Assigned(FOnGetDetailCount) and (FDetailColumns.Count > 0);
end;

function TCustomGrid.DetailRowCount(AMasterDataRow: Integer): Integer;
begin
  Result := 0;

  if not HasDetails or (AMasterDataRow < 0) then
  begin
    Exit;
  end;

  FOnGetDetailCount(Self, AMasterDataRow, Result);

  if Result < 0 then
  begin
    Result := 0;
  end;
end;

function TCustomGrid.DetailCellText(AMasterDataRow, ADetailRow, ACol: Integer): string;
begin
  Result := '';

  if not Assigned(FOnGetDetailText) then
  begin
    Exit;
  end;

  FOnGetDetailText(Self, AMasterDataRow, ADetailRow, ACol, Result);
end;

function TCustomGrid.IsColumnsStored: Boolean;
begin
  Result := FColumns.Count > 0;
end;

function TCustomGrid.IsCustomMenuItemsStored: Boolean;
begin
  Result := FCustomMenuItems.Count > 0;
end;

function TCustomGrid.IsDetailColumnsStored: Boolean;
begin
  Result := FDetailColumns.Count > 0;
end;

function TCustomGrid.IsThemeStored: Boolean;
begin
  if IsDarkTheme then
  begin
    Result := FTheme <> gtDark;
  end
  else
  begin
    Result := FTheme <> gtLight;
  end;
end;

procedure TCustomGrid.SetDetailColumns(AValue: TGridColumns);
begin
  FDetailColumns.Assign(AValue);
  InvalidateCellSlots;
  { 주의: 컬럼이 0→N 이 되면 HasDetails 가 켜져 행 매핑이 표시 행으로 넘어간다 —
    여기서 다시 만들지 않으면 FDisplayRows 가 빈 채로 남아 그리드가 통째로 빈다. }
  RebuildRows;
  Invalidate;
end;

procedure TCustomGrid.SetDetailIndent(AValue: Integer);
begin
  if FDetailIndent = AValue then
  begin
    Exit;
  end;

  FDetailIndent := AValue;
  InvalidateCellSlots;
  Invalidate;
end;

procedure TCustomGrid.SetDetailRowHeight(AValue: Integer);
begin
  if FDetailRowHeight = AValue then
  begin
    Exit;
  end;

  FDetailRowHeight := AValue;
  Invalidate;
end;

procedure TCustomGrid.SetShowDetailHeader(AValue: Boolean);
begin
  if FShowDetailHeader = AValue then
  begin
    Exit;
  end;

  FShowDetailHeader := AValue;
  { 제목 줄 자체가 표시 행 하나이므로 행 목록을 다시 만들어야 한다. }
  RebuildRows;
  Invalidate;
end;

procedure TCustomGrid.SetOnGetDetailCount(AValue: TGridDetailCountEvent);
begin
  FOnGetDetailCount := AValue;
  InvalidateCellSlots;
  { 주의: 이 이벤트가 붙는 순간 마스터-디테일이 켜진다(HasDetails). 데모·앱이 대개 행을 먼저 채우고
    이벤트를 나중에 붙이므로, 여기서 다시 만들지 않으면 빈 그리드로 보인다. }
  RebuildRows;
  Invalidate;
end;

function TCustomGrid.IsMultiSelect: Boolean;
begin
  case FSelectionMode of
    smRow:
      Result := goMultiSelect in FOptions;
    smRange:
      Result := True;
  else
    { smCell — 언제나 셀 하나. 다중이 필요하면 smRange 를 쓴다. }
    Result := False;
  end;
end;

function TCustomGrid.IsRangeSelect: Boolean;
begin
  Result := FSelectionMode = smRange;
end;

procedure TCustomGrid.SelectColumnRange(ACol: Integer; AShift: TShiftState);
begin
  if (ACol < 0) or (ACol >= FColumns.Count) then
  begin
    Exit;
  end;

  var LLastRow := GetRowCount - 1;

  if LLastRow < 0 then
  begin
    Exit;
  end;

  FSelectedRows.Clear;

  if IsRangeSelect and (ssShift in AShift) then
  begin
    FSelection.SelectRange(TGridRange.Create(FSelAnchorCol, 0, ACol, LLastRow));
  end
  else
  if IsRangeSelect and (ssCtrl in AShift) then
  begin
    var LColRange := TGridRange.Create(ACol, 0, ACol, LLastRow);

    { 이미 통째로 들어 있으면 빼는 것이 자연스럽다(토글). }
    if FSelection.Contains(ACol, 0) and FSelection.Contains(ACol, LLastRow) then
    begin
      FSelection.RemoveRange(LColRange);
    end
    else
    begin
      FSelection.AddRange(LColRange);
    end;
  end
  else
  begin
    { 이미 그 컬럼만 선택돼 있으면 해제 — 기존 헤더 클릭 토글 동작을 유지한다. }
    var LBounds := FSelection.Bounds;
    var LOnlyThisCol := (FSelection.RangeCount = 1) and (LBounds.Left = ACol) and
      (LBounds.Right = ACol) and (LBounds.Top = 0) and (LBounds.Bottom = LLastRow);

    if LOnlyThisCol then
    begin
      FSelection.Clear;
    end
    else
    begin
      FSelection.SelectRange(TGridRange.Create(ACol, 0, ACol, LLastRow));
    end;
  end;

  FCol := ACol;

  if not (ssShift in AShift) then
  begin
    FSelAnchorCol := ACol;
  end;
end;

function TCustomGrid.GetSelectedCell(AIndex: Integer): TCellCoord;
begin
  { 범위를 순서대로 훑어 AIndex 번째 셀을 찾는다. 반복 순회에는
    GetSelectedCellsSnapshot 이나 SelectedRanges 를 쓸 것. }
  if AIndex >= 0 then
  begin
    var LSeen := 0;

    for var I := 0 to FSelection.RangeCount - 1 do
    begin
      var LR := FSelection.Ranges[I];

      if AIndex < LSeen + LR.CellCount then
      begin
        var LOffset := AIndex - LSeen;
        var LWidth := LR.Right - LR.Left + 1;

        Exit(TCellCoord.Create(LR.Left + LOffset mod LWidth, LR.Top + LOffset div LWidth));
      end;

      LSeen := LSeen + LR.CellCount;
    end;
  end;

  Result := TCellCoord.Create(-1, -1);
end;

function TCustomGrid.GetSelectedCellCount: Integer;
begin
  Result := FSelection.CellCount;
end;

function TCustomGrid.GetSelectedCellsSnapshot: TArray<TCellCoord>;
begin
  Result := FSelection.ToArray;
end;

function TCustomGrid.GetSelectedRange(AIndex: Integer): TGridRange;
begin
  Result := FSelection.Ranges[AIndex];
end;

function TCustomGrid.GetSelectedRangeCount: Integer;
begin
  Result := FSelection.RangeCount;
end;

function TCustomGrid.GetSelectionBounds: TGridRange;
begin
  Result := FSelection.Bounds;
end;

procedure TCustomGrid.SelectRange(ALeft, ATop, ARight, ABottom: Integer);
begin
  FSelectedRows.Clear;
  FSelection.SelectRange(TGridRange.Create(ALeft, ATop, ARight, ABottom));
  Invalidate;

  DoSelectionChanged;
end;

function TCustomGrid.GetSelectedRow(AIndex: Integer): Integer;
begin
  if (AIndex >= 0) and (AIndex < FSelectedRows.Count) then
    Result := FSelectedRows[AIndex]
  else
    Result := -1;
end;

function TCustomGrid.GetSelectedRowCount: Integer;
begin
  Result := FSelectedRows.Count;
end;

function TCustomGrid.IsRowSelected(ARow: Integer): Boolean;
begin
  Result := FSelectedRows.Contains(ARow);
end;

procedure TCustomGrid.SetRowSelected(ARow: Integer; AValue: Boolean);
begin
  if (ARow < 0) or (ARow >= RowCount) then
  begin
    Exit;
  end;

  if AValue then
  begin
    if not FSelectedRows.Contains(ARow) then
    begin
      FSelectedRows.Add(ARow);
    end;
  end
  else
  begin
    FSelectedRows.Remove(ARow);
  end;
end;

procedure TCustomGrid.EditorTextWasSet;
begin
  if FEditing and (FActiveEditor <> nil) then
  begin
    var LAccepted := False;
    FEditInitialValue := FActiveEditor.GetValue(LAccepted);
    FEditInitialKnown := True;
  end;
end;

procedure TCustomGrid.HideEditor(AAccept: Boolean);
var
  LDataRow: Integer;
  LOldValue, LNewValue: string;
  LAccepted: Boolean;
begin
  var LStays := FEditorStays;
  FEditorStays := False;
  if not FEditing or (AAccept and FTypedKeptBack) then
  begin
    FEditEnded := FEditEnded or not FEditing;
    Exit;
  end;

  FEditErrorHint := '';

  FEditEnded := False;

  { 재진입 방지: EditorExit → HideEditor(True) 가 다시 호출되지 않도록 }
  FEditing := False;

  { 주의: <b>커밋 도중에 앱 코드가 돈다</b>(검증·OnSetCellText·OnEditCommitted). 그 안에서 앱이 다음 칸의 편집을
    시작하는 것은 흔한 꼴이다(입력 뒤 자동 이동). 그러면 편집 상태 필드들은 이미 <b>새 편집</b>의 것이다 —
    그것을 읽어 커밋을 이어 가면 다른 칸에 쓰고, 끝에서 정리하면 방금 연 편집기를 닫아 버린다.
    이 편집의 칸·행·편집기를 여기서 집어 두고, 끝에서는 그 사이 새 편집이 시작됐는지부터 본다. }
  var LSession := FEditSession;
  var LEditor := FActiveEditor;
  var LCol := FEditCol;
  var LViewRow := FEditRow;

  SettleEditorComposition(LEditor, AAccept);

  if AAccept and (LCol >= 0) and (LViewRow >= 0) and (LEditor <> nil) then
  begin
    LAccepted := True;
    LNewValue := LEditor.GetValue(LAccepted);

    { 편집기가 까닭을 대며 값을 내놓지 않는다(숫자 칸의 틀린 식). 닫으면 친 것이 말없이 사라지므로 앱의 검증이
      거부했을 때처럼 열어 둔다. }
    var LState: IErrorState;
    if not LAccepted and not (csDestroying in ComponentState) and Supports(LEditor, IErrorState, LState) and
      (LState.GetErrorText <> '') then
    begin
      FEditing := True;
      FEditErrorText := LState.GetErrorText;
      RefocusEditor;
      Invalidate;

      Exit;
    end;

    { 주의: 손대지 않고 닫은 편집은 아무것도 쓰지 않는다. 편집기는 셀 값을 제 표현으로 바꿔 든다 — 못 읽은 날짜는
      오늘, 빈 숫자는 최솟값, 범위 밖 숫자는 잘린 값, NULL 은 빈 글자, 서식 있는 날짜는 그 서식. 그대로 받아들이면
      열었다 닫기만 해도 값이 바뀌고 변경으로 잡힌다. 열 때의 표현과 같으면 손대지 않은 것이다. }
    { 주의: 룩업 컬럼에서는 명칭이 같아도 고른 코드가 다를 수 있다(같은 이름의 두 항목) — 글자만 견주면 다른 항목을
      고른 것이 「손대지 않음」 으로 버려진다. 목록에서 고른 항목의 코드가 셀의 코드와 다르면 바뀐 것이다. }
    var LPickedOther := False;
    if LAccepted and FEditInitialKnown and (LNewValue = FEditInitialValue) and
      (LCol < FColumns.Count) and (FColumns[LCol].LookupList.Count > 0) and
      ((ControlOfEditor(LEditor)) is TGridComboInplaceEdit) then
    begin
      var LIndex := TGridComboInplaceEdit(ControlOfEditor(LEditor)).ItemIndex;
      LPickedOther := (LIndex >= 0) and (LIndex < FColumns[LCol].LookupList.Count) and
        (FColumns[LCol].LookupList.Names[LIndex] <> GetCell(LCol, MapRow(LViewRow)));
    end;

    if LAccepted and FEditInitialKnown and (LNewValue = FEditInitialValue) and not LPickedOther then
    begin
      LAccepted := False;
    end;

    { 룩업 컬럼은 화면에서 명칭을 고른다 — 저장은 코드로 되돌린다.
      주의: 대응표에 없는 글자를 직접 입력했다면 그대로 저장한다. 임의로 버리면
      사용자가 친 값이 조용히 사라진다(그런 코드가 정말 없는지는 앱이 판단할 몫이다). }
    if LAccepted and (LCol >= 0) and (LCol < FColumns.Count) and
      (FColumns[LCol].LookupList.Count > 0) then
    begin
      var LList := FColumns[LCol].LookupList;

      { 주의: 명칭이 같은 코드가 둘 있을 수 있다(「영업부」 가 두 지점에). 명칭으로 앞에서부터 찾으면 언제나 첫 코드가
        저장된다 — 목록에서 고른 <b>자리</b>를 먼저 본다. 목록은 대응표의 차례 그대로 채워진다. }
      var LPicked := -1;
      var LEditorObject := ControlOfEditor(LEditor);
      if LEditorObject is TGridComboInplaceEdit then
      begin
        LPicked := TGridComboInplaceEdit(LEditorObject).ItemIndex;
      end;

      if (LPicked >= 0) and (LPicked < LList.Count) and (LList.ValueFromIndex[LPicked] = LNewValue) then
      begin
        LNewValue := LList.Names[LPicked];
      end
      else
      begin
        for var I := 0 to LList.Count - 1 do
        begin
          if SameText(LList.ValueFromIndex[I], LNewValue) then
          begin
            LNewValue := LList.Names[I];

            Break;
          end;
        end;
      end;
    end;

    if LAccepted then
    begin
      { 편집 시작 시 고정한 데이터 행에 커밋한다 — 편집 중 정렬/필터가 뷰 매핑을 바꿨어도
        (MapRow(LViewRow)를 다시 조회하면 다른 행을 가리킴) 원래 셀에 쓴다. SetCell/GetCell 이
        경계를 방어하므로 삭제된 행이어도 안전. }
      LDataRow := FEditDataRow;

      { 앱 검증 — 거부되면 편집기를 열어 둔 채 사유를 보인다. 파괴 중이면 묻지 않는다(닫히는
        창을 막을 수는 없다). 값이 그대로면 묻지 않는다 — 안 바꾼 것을 거부할 이유가 없다. }
      if not (csDestroying in ComponentState) and (LCol >= 0) and (LCol < FColumns.Count) and
         (LDataRow >= 0) and (GetCell(LCol, LDataRow) <> LNewValue) then
      begin
        var LError: string;
        if not DoValidateEdit(LCol, LDataRow, LNewValue, LError) then
        begin
          FEditing := True;
          if LError = '' then
          begin
            LError := SLangDef('grid.edit.invalid', '값이 올바르지 않습니다');
          end;

          FEditErrorText := LError;
          RefocusEditor;
          Invalidate;

          Exit;
        end;
      end;

      { 데이터 행 범위 가드 — InsertRow/InsertEditableRow/SetRowCount 는 진입 시 HideEditor(False)를
        먼저 호출해 이 분기에 도달하지 않는 것이 정상 경로이지만, 방어적으로 현재 존재하는 데이터
        행에만 커밋한다(경합·누락 경로로 인한 유령 UPDATE 재유입 방지). }
      { 주의: <b>컬럼</b>도 같은 이유로 검사한다 — 편집 중 컬럼이 지워지면 LCol 이 범위를 벗어나는데,
        SetCell 은 그것을 막지 않는다. 내부 모드는 행 배열을 늘려 <b>유령 셀</b>을 만들고(나중에
        컬럼이 늘면 그 값이 되살아난다), 가상 모드는 낡은 인덱스를 그대로 앱 콜백에 넘겨
        <b>다른 필드</b>에 쓴다(db 그리드). 행만 보고 컬럼을 안 본 것은 빠진 차원이다. }
      if (LCol >= 0) and (LCol < FColumns.Count) and
         (((FDataMode = gdmInternal) and (LDataRow >= 0) and (LDataRow < FRows.Count)) or
          ((FDataMode = gdmVirtual) and (LDataRow >= 0) and (LDataRow < FVirtualRowCount))) then
      begin
        { 변경 추적 }
        LOldValue := GetCell(LCol, LDataRow);

        BeginUndoBatch;
        try
          { 값이 들어가지 않으면(필드의 OnValidate, 앱의 OnSetCellText) 검증이 거부했을 때처럼 편집기를 친 글과 함께
            열어 둔다. 닫으면 친 것이 말없이 사라진다. }
          try
            SetCell(LCol, LDataRow, LNewValue);
          except
            on E: Exception do
            begin
              if (FEditSession = LSession) and (FActiveEditor = LEditor) and not (csDestroying in ComponentState) then
              begin
                FEditing := True;
                FEditErrorText := E.Message;
                RefocusEditor;
                Invalidate;
              end;

              raise;
            end;
          end;

          if FChangeTracker <> nil then
          begin
            FChangeTracker.TrackCellChange(LCol, LDataRow, LOldValue, LNewValue);
          end;

          DoEditCommitted(LCol, LDataRow, LOldValue, LNewValue);

          { 주의: 자동 병합된 칸은 <b>범위의 모든 행</b>에 같은 값을 쓴다 — 앵커만 바꾸면 그 순간
            묶음이 갈라져 나머지 행이 옛 값으로 드러난다. 같은 실행취소 묶음에 넣는다. }
          var LAuto: TMergeRange;
          if (FColumns[LCol].AutoMerge <> amNone) and FindAutoMerge(LCol, LViewRow, LAuto) then
          begin
            for var LRow := LAuto.Row to LAuto.Row + LAuto.RowSpan - 1 do
            begin
              var LOtherRow := MapRow(LRow);
              if (LOtherRow < 0) or (LOtherRow = LDataRow) then
              begin
                Continue;
              end;

              var LOtherOld := GetCell(LCol, LOtherRow);
              if FChangeTracker <> nil then
              begin
                FChangeTracker.TrackCellChange(LCol, LOtherRow, LOtherOld, LNewValue);
              end;

              SetCell(LCol, LOtherRow, LNewValue);
              DoEditCommitted(LCol, LOtherRow, LOtherOld, LNewValue);
            end;
          end;
        finally
          EndUndoBatch;
        end;
      end;
    end;
  end;

  if FEditSession <> LSession then
  begin
    { 커밋 도중 새 편집이 시작됐다 — 지금의 편집 상태는 그 편집의 것이니 건드리지 않는다.
      옛 편집기가 새 편집에 다시 쓰이지 않았다면 그것만 닫는다. }
    if (LEditor <> nil) and (LEditor <> FActiveEditor) then
    begin
      LEditor.Deactivate;
    end;

    Invalidate;
    Exit;
  end;

  FEditErrorText := '';

  { 값은 들어갔고 치던 칸은 그대로다: 커서, 선택, 되돌리기가 남는다 }
  if LStays and not FEditEnded and Assigned(LEditor) and (LEditor = FActiveEditor) and (LCol < FColumns.Count) and
    (MapRow(LViewRow) = FEditDataRow) and not (csDestroying in ComponentState) then
  begin
    FEditing := True;
    var LKept := False;
    FEditInitialValue := LEditor.GetValue(LKept);
    Invalidate;
    Exit;
  end;

  if FActiveEditor <> nil then
  begin
    FActiveEditor.Deactivate;
    PutBackImeOfEditor;
  end;
  FActiveEditor := nil;
  FEditCol := -1;
  FEditRow := -1;
  FEditDataRow := -1;

  if CanFocus and not FEditorLosingFocus then
  begin
    SetFocus;
  end;

  Invalidate;
end;

procedure TCustomGrid.PushPartFont(const APart: TResolvedStyle);
begin
  var LBold := -1;
  var LItalic := -1;
  if APart.FontStyleSet then
  begin
    LBold := Ord(fsBold in APart.FontStyle);
    LItalic := Ord(fsItalic in APart.FontStyle);
  end;
  var LSize := -1;
  if APart.FontSize > 0 then
    LSize := APart.FontSize;
  D2D.PushStyleFont(APart.FontName, LSize, LBold, LItalic);
  D2D.SetFont(Font.Name, Font.Size);
end;

procedure TCustomGrid.PopPartFont;
begin
  D2D.PopStyleFont;
  D2D.SetFont(Font.Name, Font.Size);
end;

procedure TCustomGrid.InitThemeColors(ATheme: TGridTheme);
begin
  { 각 색상은 캐스케이드(부분 스타일)가 명시 지정했으면 그 값을, 아니면 기존과 똑같이
    ThemeColorOr(로드된 테마가 grid.*/scrollbar.* 토큰을 명시 정의했으면 그 값, 아니면
    아래 기본 팔레트)를 쓴다 — ResolveStyleColor 의 2번째 인자(ADefault)에 원래의 ThemeColorOr
    호출을 그대로 넣어 폴백 자리에 남겨 뒀으므로, 스타일시트가 해당 부분을 지정하지 않는 한
    오늘과 정확히 같은 값이 나온다(무회귀). wave3 의 다른 유닛 40여 곳과 같은 관용구
    (task-7-findings-r1.md §1).
    주의: InitThemeColors 는 생성자·ThemeChanged·SetTheme 에서만(테마 변경 시 1회) 호출되고
    Paint 마다 호출되지 않으므로, 여기서 ResolvedPartStyle 을 매번 다시 읽어도 핫패스
    비용이 없다 — FColors 자체가 이미 그 결과를 캐시하는 자리다.
    주의: 부분 이름은 가능한 한 3파 어휘를 재사용한다: 격자선은 그 어휘가 만들어진 이유 그대로
    `line`, 헤더 3색(Bg/Fg/BorderColor)은 `header`, 셀 기본/선택 텍스트·배경은 `item`
    (ssNormal/ssSelected/ssDisabled), 교대행은 `altrow`. 그리드에만 있는 개념(포커스/필터
    아이콘·변경 표시기·삽입/NULL 마커·그룹 내비게이션 밴드·자체 스크롤바)만 새 부분
    `focus`/`modified`/`inserted`/`null`/`navbar`/`scrollbar` 로 좁게 새로 도입한다. }
  var LBodyStyle := ResolvedStyle(ssNormal);
  var LAltRowStyle := ResolvedPartStyle('altrow', ssNormal);
  var LItemStyle := ResolvedPartStyle('item', ssNormal);
  var LItemDisabledStyle := ResolvedPartStyle('item', ssDisabled);
  var LItemSelectedStyle := ResolvedPartStyle('item', ssSelected);
  var LLineStyle := ResolvedPartStyle('line', ssNormal);
  var LHeaderStyle := ResolvedPartStyle('header', ssNormal);
  var LFocusStyle := ResolvedPartStyle('focus', ssNormal);
  { 앱이 정한 Color — 셀의 바탕이고 교대행도 그 색이다. Colors 로 따로 정한 색은 아래에서 다시 이긴다 }
  var LChosenBg: TColor;
  if ChosenBackground(ssNormal, LChosenBg) then
  begin
    LBodyStyle.Bg := LChosenBg;
    LAltRowStyle.Bg := LChosenBg;
  end;
  { 폼에서 받은 글꼴색 }
  FHasFormText := FontIsTaken;
  if FHasFormText then
  begin
    var LFormText: TColor;
    if ChosenTextColor(ssNormal, LFormText, 'item') then
    begin
      LItemStyle.Fg := LFormText;
    end;
  end;
  FHeaderPartStyle := LHeaderStyle;
  FItemPartStyle := LItemStyle;
  FGridLineWidth := 1.0;
  var LModifiedStyle := ResolvedPartStyle('modified', ssNormal);
  var LInsertedStyle := ResolvedPartStyle('inserted', ssNormal);
  var LNavBarStyle := ResolvedPartStyle('navbar', ssNormal);
  var LNullStyle := ResolvedPartStyle('null', ssNormal);
  var LScrollStyle := ResolvedPartStyle('scrollbar', ssNormal);
  var LScrollHoverStyle := ResolvedPartStyle('scrollbar', ssHover);

  case ATheme of
    gtDark:
    begin
      ResolveStyleColor(LAltRowStyle.Bg, ThemeColorOr('grid.row.alt.bg', $252525), FColors.AltRow);
      ResolveStyleColor(LBodyStyle.Bg, ThemeColorOr('grid.bg', $1E1E1E), FColors.Background);
      ResolveStyleColor(LItemDisabledStyle.Fg, ThemeColorOr('grid.cell.deleted.fg', $666666), FColors.DeletedFont);
      ResolveStyleColor(LFocusStyle.BorderColor, ThemeColorOr('grid.focus.border', $666666), FColors.FocusRect);
      ResolveStyleColor(LItemStyle.Fg, ThemeColorOr('grid.cell.fg', $CCCCCC), FColors.FontColor);
      ResolveStyleColor(LLineStyle.BorderColor, ThemeColorOr('grid.line', $333333), FColors.GridLine);
      FGridLineWidth := 1.0;
      if LLineStyle.BorderWidth > 0 then
        FGridLineWidth := LLineStyle.BorderWidth;
      ResolveStyleColor(LHeaderStyle.Bg, ThemeColorOr('grid.header.bg', $333333), FColors.HeaderBg);
      ResolveStyleColor(LModifiedStyle.BorderColor, ThemeColorOr('grid.indicator.modified', $0088FF), FColors.IndicatorModified);
      ResolveStyleColor(LInsertedStyle.Bg, ThemeColorOr('grid.row.inserted.bg', $224400), FColors.InsertedBg);
      ResolveStyleColor(LHeaderStyle.Fg, ThemeColorOr('grid.header.fg', $CCCCCC), FColors.HeaderFont);
      ResolveStyleColor(LHeaderStyle.BorderColor, ThemeColorOr('grid.header.line', $444444), FColors.HeaderLine);
      ResolveStyleColor(LModifiedStyle.Bg, ThemeColorOr('grid.cell.modified.bg', $002244), FColors.ModifiedBg);
      ResolveStyleColor(LNavBarStyle.Bg, ThemeColorOr('grid.navbar.bg', $2D2D2D), FColors.NavBarBg);
      ResolveStyleColor(LNavBarStyle.BorderColor, ThemeColorOr('grid.navbar.border', $444444), FColors.NavBarBorder);
      ResolveStyleColor(LNavBarStyle.Fg, ThemeColorOr('grid.navbar.fg', $AAAAAA), FColors.NavBarText);
      ResolveStyleColor(LNullStyle.Bg, ThemeColorOr('grid.cell.null.bg', $3333CC), FColors.NullBg);
      ResolveStyleColor(LNullStyle.Fg, ThemeColorOr('grid.cell.null.fg', $AAAAFF), FColors.NullFont);
      { 앱의 테마가 밝은데 그리드만 어두우면 앱의 흐린 글자색은 이 바탕에서 읽히지 않는다 }
      FColors.HintFont := if IsThemeStored then TColor($9A9A9A) else ThemeColorOr('text.secondary', $808080);
      ResolveStyleColor(LScrollStyle.Fg, ThemeColorOr('scrollbar.thumb', $555555), FColors.ScrollThumb);
      ResolveStyleColor(LScrollHoverStyle.Fg, ThemeColorOr('scrollbar.thumb.hover', $777777), FColors.ScrollThumbHover);
      ResolveStyleColor(LScrollStyle.Bg, ThemeColorOr('scrollbar.track', $383838), FColors.ScrollTrack);
      ResolveStyleColor(LItemSelectedStyle.Bg, ThemeColorOr('grid.row.selected.bg', $78502A), FColors.Selection);
      ResolveStyleColor(LItemSelectedStyle.Fg, ThemeColorOr('grid.row.selected.fg', $FFFFFF), FColors.SelectionFont);
    end;

    gtLight:
    begin
      ResolveStyleColor(LAltRowStyle.Bg, ThemeColorOr('grid.row.alt.bg', $F5F5F5), FColors.AltRow);
      ResolveStyleColor(LBodyStyle.Bg, ThemeColorOr('grid.bg', $FFFFFF), FColors.Background);
      ResolveStyleColor(LItemDisabledStyle.Fg, ThemeColorOr('grid.cell.deleted.fg', $AAAAAA), FColors.DeletedFont);
      ResolveStyleColor(LFocusStyle.BorderColor, ThemeColorOr('grid.focus.border', $999999), FColors.FocusRect);
      ResolveStyleColor(LItemStyle.Fg, ThemeColorOr('grid.cell.fg', $222222), FColors.FontColor);
      ResolveStyleColor(LLineStyle.BorderColor, ThemeColorOr('grid.line', $E0E0E0), FColors.GridLine);
      if LLineStyle.BorderWidth > 0 then
        FGridLineWidth := LLineStyle.BorderWidth;
      ResolveStyleColor(LHeaderStyle.Bg, ThemeColorOr('grid.header.bg', $F0F0F0), FColors.HeaderBg);
      ResolveStyleColor(LModifiedStyle.BorderColor, ThemeColorOr('grid.indicator.modified', $0066CC), FColors.IndicatorModified);
      ResolveStyleColor(LInsertedStyle.Bg, ThemeColorOr('grid.row.inserted.bg', $D0FFD0), FColors.InsertedBg);
      ResolveStyleColor(LHeaderStyle.Fg, ThemeColorOr('grid.header.fg', $222222), FColors.HeaderFont);
      ResolveStyleColor(LHeaderStyle.BorderColor, ThemeColorOr('grid.header.line', $CCCCCC), FColors.HeaderLine);
      ResolveStyleColor(LModifiedStyle.Bg, ThemeColorOr('grid.cell.modified.bg', $D0E8FF), FColors.ModifiedBg);
      ResolveStyleColor(LNavBarStyle.Bg, ThemeColorOr('grid.navbar.bg', $F0F0F0), FColors.NavBarBg);
      ResolveStyleColor(LNavBarStyle.BorderColor, ThemeColorOr('grid.navbar.border', $CCCCCC), FColors.NavBarBorder);
      ResolveStyleColor(LNavBarStyle.Fg, ThemeColorOr('grid.navbar.fg', $444444), FColors.NavBarText);
      ResolveStyleColor(LNullStyle.Bg, ThemeColorOr('grid.cell.null.bg', $8080FF), FColors.NullBg);
      ResolveStyleColor(LNullStyle.Fg, ThemeColorOr('grid.cell.null.fg', $0000CC), FColors.NullFont);
      FColors.HintFont := if IsThemeStored then TColor($6E6E6E) else ThemeColorOr('text.secondary', $6E6E6E);
      ResolveStyleColor(LScrollStyle.Fg, ThemeColorOr('scrollbar.thumb', $BBBBBB), FColors.ScrollThumb);
      ResolveStyleColor(LScrollHoverStyle.Fg, ThemeColorOr('scrollbar.thumb.hover', $999999), FColors.ScrollThumbHover);
      ResolveStyleColor(LScrollStyle.Bg, ThemeColorOr('scrollbar.track', $E0E0E0), FColors.ScrollTrack);
      ResolveStyleColor(LItemSelectedStyle.Bg, ThemeColorOr('grid.row.selected.bg', $F0DDC8), FColors.Selection);
      ResolveStyleColor(LItemSelectedStyle.Fg, ThemeColorOr('grid.row.selected.fg', $000000), FColors.SelectionFont);
    end;
  end;

  { 테마 계산 결과를 기준값으로 남긴다 — 다음 SetColors 가 '앱이 어느 멤버를 바꾸었나'
    를 이것과 비교해 판별한다. }
  FThemeColors := FColors;
  FThemeColorsKnown := True;

  { 앱이 일부러 지정한 멤버는 테마가 바뀌어도 유지한다 — FColors 를 통째로 덮어쓰면
    Colors 대입이 다음 테마 변경 때 조용히 사라진다. }
  for var I := 0 to GRID_COLOR_COUNT - 1 do
  begin
    if FHasColorOverride[I] then
    begin
      PGridColorArray(@FColors)^[I] := PGridColorArray(@FColorOverrides)^[I];
    end;
  end;
end;

procedure TCustomGrid.InsertRow(AIndex: Integer);
begin
  InsertRowAt(AIndex, -1);
end;

procedure TCustomGrid.InsertRowAt(AIndex, AViewIndex: Integer);
var
  LRow: TRowData;
  I: Integer;
begin
  DataChanged;

  if FDataMode <> gdmInternal then
    Exit;

  if AIndex < 0 then
    AIndex := 0;
  if AIndex > FRows.Count then
    AIndex := FRows.Count;

  { 편집 중 삽입은 데이터 인덱스를 시프트시켜 FEditDataRow 가 다른 행을 가리키게 된다 —
    커밋 전에 편집을 먼저 종료한다(DeleteRow 와 동일 패턴, H1 계열). }
  HideEditor(False);

  LRow := TRowData.Create;
  SetLength(LRow.Cells, FColumns.Count);
  FRows.Insert(AIndex, LRow);

  for I := 0 to FSortMap.Count - 1 do
  begin
    if FSortMap[I] >= AIndex then
      FSortMap[I] := FSortMap[I] + 1;
  end;
  AddToSortMap(AIndex, AViewIndex);

  { 머지 범위 조정 }
  for I := 0 to FMerges.Count - 1 do
  begin
    var LM := FMerges[I];
    if (AIndex >= LM.Row) and (AIndex < LM.Row + LM.RowSpan) then
    begin
      Inc(LM.RowSpan);
      FMerges[I] := LM;
    end
    else
    if AIndex <= LM.Row then
    begin
      Inc(LM.Row);
      FMerges[I] := LM;
    end;
  end;

  { ChangeTracker 키 시프트 — 미적용 시 삽입 이후 행들의 변경마커/저장이 잘못된 행을 가리킨다(H1). }
  if FChangeTracker <> nil then
    FChangeTracker.ShiftRows(AIndex, 1);

  { 주의: 표시 순서·추적기 키를 맞춘 <b>뒤에</b> 기록한다 — 스냅샷이 화면 위치와 추적 상태를
    읽는데, 그 전에 읽으면 밀려나기 전의 옛 행 상태를 담는다. }
  RecordRowInserted(AIndex);

  { 활성 필터 시 FFilteredMap 재구성(삽입 인덱스 이후 데이터 인덱스 시프트 + 신규 행 필터 판정).
    배치 중에는 EndUpdate 가 재구성. }
  if HasActiveFilters and (FUpdateCount = 0) then
    RebuildFilterMap;

  if FUpdateCount = 0 then
  begin
    if UseDisplayRows then
      RebuildRows;   { 표시 행 모드: FDisplayRows.DataRow 재계산(누락 시 삽입 후 모든 셀 한 칸 밀림) }
    UpdateScrollBars;
    Invalidate;
  end;
end;

function TCustomGrid.FindSortKeyIndex(AColIndex: Integer): Integer;
begin
  for var I := 0 to FSortKeys.Count - 1 do
  begin
    if FSortKeys[I].ColIndex = AColIndex then
      Exit(I);
  end;
  Result := -1;
end;

function TCustomGrid.FindInsertCol(AX: Integer): Integer;
var
  LX: Integer;
begin
  LX := IndicatorOffset - FScrollLeft;
  for var I := 0 to FColumns.Count - 1 do
  begin
    if not FColumns[I].Visible then
      Continue;

    if AX < LX + Sc96(FColumns[I].Width) div 2 then
      Exit(I);

    LX := LX + Sc96(FColumns[I].Width);
  end;
  Result := FColumns.Count;
end;

function TCustomGrid.IsFixedCol(AColIndex: Integer): Boolean;
var
  I, LCount: Integer;
begin
  Result := False;
  if FFixedCols = 0 then
    Exit;

  LCount := 0;
  for I := 0 to FColumns.Count - 1 do
  begin
    if FColumns[I].Visible then
    begin
      Inc(LCount);
      if I = AColIndex then
        Exit(LCount <= FFixedCols);
    end;
  end;
end;

function TCustomGrid.FixedRightStartIndex: Integer;
var
  I, LCount, LVisible: Integer;
begin
  { PERF: paint 프레임 캐시 — 프레임 내 불변 }
  if FPaintCacheValid then
    Exit(FCachedFixedRightStart);

  { FColumns.Count = "우측 고정 없음" — 이 값보다 작은 인덱스만 고정 대상이 된다. }
  Result := FColumns.Count;
  if FFixedColsRight <= 0 then
    Exit;

  { 주의: 좌우 고정의 합이 보이는 컬럼을 다 먹으면 스크롤할 것이 남지 않는다.
    그 경우 우측 고정을 포기한다 — 좌측이 먼저 선언된 의도다. }
  LVisible := 0;
  for I := 0 to FColumns.Count - 1 do
  begin
    if FColumns[I].Visible then
      Inc(LVisible);
  end;

  if FFixedCols + FFixedColsRight >= LVisible then
    Exit;

  LCount := 0;
  for I := FColumns.Count - 1 downto 0 do
  begin
    if not FColumns[I].Visible then
      Continue;

    Inc(LCount);
    Result := I;

    if LCount >= FFixedColsRight then
      Break;
  end;
end;

function TCustomGrid.FixedColsRightWidth: Integer;
begin
  { PERF: paint 프레임 캐시 — 프레임 내 불변 }
  if FPaintCacheValid then
    Exit(FCachedFixedRightWidth);

  { 좌측과 같은 이유로 슬롯에서 뽑는다. }
  Result := 0;

  for var LSlot in CellSlots do
  begin
    if (LSlot.Fixed = gfkRight) and (LSlot.X + LSlot.Width > Result) then
    begin
      Result := LSlot.X + LSlot.Width;
    end;
  end;
end;

procedure TCustomGrid.SetFixedCols(AValue: Integer);
begin
  if FFixedCols = AValue then
  begin
    Exit;
  end;

  FFixedCols := AValue;
  FPaintCacheValid := False;
  InvalidateCellSlots;
  Invalidate;
end;

procedure TCustomGrid.SetFixedRows(AValue: Integer);
begin
  if AValue < 0 then
  begin
    AValue := 0;
  end;

  if FFixedRows = AValue then
  begin
    Exit;
  end;

  FFixedRows := AValue;
  FPaintCacheValid := False;

  { 고정 행 수 아래로 내려가 있던 TopRow 를 끌어올리고 보이는 행 수를 다시 센다. }
  if HandleAllocated then
  begin
    SetTopRow(FTopRow);
    UpdateMetrics;
  end;

  Invalidate;
end;

procedure TCustomGrid.SetFixedColsRight(AValue: Integer);
begin
  if FFixedColsRight = AValue then
  begin
    Exit;
  end;

  FFixedColsRight := AValue;
  FPaintCacheValid := False;
  InvalidateCellSlots;
  Invalidate;
end;

procedure TCustomGrid.BuildCellSlots(var ASlots: TArray<TGridCellSlot>);
begin
  ASlots := nil;

  var LFixedRightStart := FixedRightStartIndex;
  var LVisCount := 0;

  { 패스별 기준점부터의 오프셋을 각각 누적한다. }
  var LScrollX := 0;
  var LLeftX := 0;
  var LRightX := 0;

  for var I := 0 to FColumns.Count - 1 do
  begin
    if not FColumns[I].Visible then
    begin
      Continue;
    end;

    Inc(LVisCount);

    var LSlot := Default(TGridCellSlot);
    LSlot.Col := I;
    LSlot.Line := 0;
    LSlot.LineSpan := 1;
    LSlot.Width := Sc96(FColumns[I].Width);

    if LVisCount <= FFixedCols then
    begin
      LSlot.Fixed := gfkLeft;
      LSlot.X := LLeftX;
      LLeftX := LLeftX + LSlot.Width;
    end
    else
    if I >= LFixedRightStart then
    begin
      LSlot.Fixed := gfkRight;
      LSlot.X := LRightX;
      LRightX := LRightX + LSlot.Width;
    end
    else
    begin
      LSlot.Fixed := gfkNone;
      LSlot.X := LScrollX;
      LScrollX := LScrollX + LSlot.Width;
    end;

    ASlots := ASlots + [LSlot];
  end;

  { 주의: 스크롤 영역 오프셋은 <b>좌측 고정 폭을 포함</b>해야 한다 — LX 를
    IndicatorOffset - FScrollLeft 에서 시작해 고정 컬럼 폭까지 더해 나간 누적과 같다. 빠뜨리면 좌측 고정이 있을 때 가운데 컬럼이
    통째로 왼쪽으로 밀린다. }
  for var I := 0 to High(ASlots) do
  begin
    if ASlots[I].Fixed = gfkNone then
    begin
      ASlots[I].X := ASlots[I].X + LLeftX;
    end;
  end;
end;

procedure TCustomGrid.InvalidateCellSlots;
begin
  { 주의: 한쪽만 비우면 갈라진다 — 디테일 컬럼도 같은 사건(컬럼 변경·DPI·고정)에 영향을 받는다. }
  FCellSlotsValid := False;
  FDetailSlotsValid := False;
end;

function TCustomGrid.CellSlots: TArray<TGridCellSlot>;
begin
  { 주의: 배율이 바뀌는 길(모니터 이동·시스템 배율 변경)이 여럿이고 전부가 무효화를 부르지는 않는다 —
    읽는 자리에서 배율을 대조해, 달라졌으면 디테일 쪽까지 함께 버린다. }
  if FCellSlotsPPI <> FCurrentPPI then
  begin
    InvalidateCellSlots;
    FCellSlotsPPI := FCurrentPPI;
  end;

  if not FCellSlotsValid then
  begin
    BuildCellSlots(FCellSlots);
    FCellSlotsValid := True;
  end;

  Result := FCellSlots;
end;

procedure TCustomGrid.SetRowCtxLine(var ACtx: TRowPaintCtx; ARowY, ARowHeight: Integer;
  const ASlot: TGridCellSlot; AMultiLine: Boolean);
begin
  if not AMultiLine then
  begin
    ACtx.Y := ARowY;
    ACtx.Height := ARowHeight;

    Exit;
  end;

  var LTop: Integer;
  var LH: Integer;
  LineBounds(ARowHeight, ASlot.Line, ASlot.LineSpan, LTop, LH);

  ACtx.Y := ARowY + LTop;
  ACtx.Height := LH;
end;

procedure TCustomGrid.LineBounds(ARowHeight, ALine, ASpan: Integer;
  out AOffset, AHeight: Integer);
begin
  var LLines := RowLineCount;

  if LLines <= 1 then
  begin
    AOffset := 0;
    AHeight := ARowHeight;

    Exit;
  end;

  { 균등 분할. 나머지를 버리지 않도록 경계마다 비례식을 다시 쓴다 — div 로 줄 높이를
    구해 곱하면 마지막 줄 아래에 자투리가 남는다. }
  var LStart := EnsureRange(ALine, 0, LLines);
  var LEnd := EnsureRange(ALine + ASpan, LStart, LLines);

  AOffset := MulDiv(ARowHeight, LStart, LLines);
  AHeight := MulDiv(ARowHeight, LEnd, LLines) - AOffset;

  if AHeight < 1 then
  begin
    AHeight := 1;
  end;
end;

function TCustomGrid.LineAtOffset(ARowHeight, AOffset: Integer): Integer;
begin
  var LLines := RowLineCount;

  if (LLines <= 1) or (ARowHeight <= 0) then
  begin
    Exit(0);
  end;

  { LineBounds 의 역이다 — 줄마다 경계를 훑어 찾는다. 규칙을 나눠 갖지 않으려는 것이다. }
  for var I := 0 to LLines - 1 do
  begin
    var LTop: Integer;
    var LH: Integer;
    LineBounds(ARowHeight, I, 1, LTop, LH);

    if AOffset < LTop + LH then
    begin
      Exit(I);
    end;
  end;

  Result := LLines - 1;
end;

function TCustomGrid.RowLineCount: Integer;
begin
  Result := 1;
end;

function TCustomGrid.HeaderTotalHeight: Integer;
begin
  Result := Sc96(FHeaderHeight);
end;

function TCustomGrid.ColumnHeaderTop(ACol, ABandTop, AColTop: Integer): Integer;
begin
  { 묶음이 없는 컬럼은 묶음 줄까지 합친 한 칸이다 — 제목이 세로 가운데에 오고 세로선이 끝까지 간다. }
  if (ABandTop < AColTop) and (FColumns[ACol].HeaderGroup = '') then
  begin
    Exit(ABandTop);
  end;

  Result := AColTop;
end;

function TCustomGrid.ColumnHeaderBottom(ACol, AColTop, AColBot: Integer): Integer;
begin
  { 평면 그리드는 컬럼 헤더가 한 줄뿐이라 헤더 바닥까지 쓴다. }
  Result := AColBot;
end;

function TCustomGrid.IsBandAreaPos(AX, AY: Integer): Boolean;
begin
  Result := False;

  var LBandsH := HeaderBandsHeight;
  if LBandsH <= 0 then
  begin
    Exit;
  end;

  var LTop := GetExtraTopHeight;
  if (AY < LTop) or (AY >= LTop + LBandsH) then
  begin
    Exit;
  end;

  { 헤더가 밴드 영역까지 올라온 컬럼(밴드 없는 컬럼)은 그 자리가 실제로 컬럼 헤더다. }
  var LCol := ColAtX(AX);
  if (LCol >= 0) and (ColumnHeaderTop(LCol, LTop, LTop + LBandsH) <= AY) then
  begin
    Exit;
  end;

  Result := True;
end;

function TCustomGrid.HeaderBandsHeight: Integer;
begin
  { 평면 그리드의 밴드는 HeaderGroup 한 줄뿐이고, 헤더 높이 <b>안에서</b> 절반을 쓴다
    (기존 동작 유지 — 헤더가 높아지지 않는다). }
  if HasHeaderGroups then
  begin
    Result := Sc96(FHeaderHeight) div 2;
  end
  else
  begin
    Result := 0;
  end;
end;

procedure TCustomGrid.PaintHeaderBandArea(ATop, ABottom: Integer;
  AKind: TGridFixedKind; ABaseX, AClipLeft, AClipRight: Integer);

  { 묶음 하나 — 제목 칸과 그 아래 가로선. 묶음 없는 열은 헤더 전체 높이를 쓰므로(ColumnHeaderTop) 선이 없다. }
  procedure PaintGroup(const AGroup: string; ALeft, ARight: Integer);
  begin
    if (AGroup = '') or (ARight <= AClipLeft) or (ALeft >= AClipRight) then
    begin
      Exit;
    end;

    D2D.FillRect(Rect(ALeft, ATop, ARight, ABottom), FColors.HeaderBg);
    D2D.DrawTextRect(Rect(ALeft + Sc96(PAD_SM_96), ATop, ARight - Sc96(PAD_SM_96), ABottom), AGroup, taCenter,
      FColors.HeaderFont);
    D2D.DrawHLine(ALeft, ARight, ABottom - 1, FColors.HeaderLine);

    if goGridLines in FOptions then
    begin
      D2D.DrawVLine(ARight - 1, ATop, ABottom, FColors.HeaderLine);
    end;
  end;

begin
  if not HasHeaderGroups then
  begin
    Exit;
  end;

  var LSlots := CellSlots;
  var LGroupStartX := ABaseX;
  var LCurGroup := '';
  var LX := ABaseX;
  var LStarted := False;

  for var S := 0 to High(LSlots) do
  begin
    if LSlots[S].Fixed <> AKind then
    begin
      Continue;
    end;

    LX := ABaseX + LSlots[S].X;
    var LGroup := FColumns[LSlots[S].Col].HeaderGroup;

    if not LStarted then
    begin
      LGroupStartX := LX;
      LCurGroup := LGroup;
      LStarted := True;
    end
    else
    if LGroup <> LCurGroup then
    begin
      { 그룹이 바뀌는 지점에서 앞 그룹을 그린다. }
      PaintGroup(LCurGroup, LGroupStartX, LX);
      LGroupStartX := LX;
      LCurGroup := LGroup;
    end;

    LX := LX + LSlots[S].Width;
  end;

  { 마지막 그룹 }
  PaintGroup(LCurGroup, LGroupStartX, LX);
end;

procedure TCustomGrid.BuildDetailCellSlots(var ASlots: TArray<TGridCellSlot>);
begin
  ASlots := nil;

  var LX := MulDiv(FDetailIndent, FCurrentPPI, 96);

  for var I := 0 to FDetailColumns.Count - 1 do
  begin
    if not FDetailColumns[I].Visible then
    begin
      Continue;
    end;

    var LSlot := Default(TGridCellSlot);
    LSlot.Col := I;
    LSlot.Line := 0;
    LSlot.LineSpan := 1;
    LSlot.X := LX;
    LSlot.Width := Sc96(FDetailColumns[I].Width);
    LSlot.Fixed := gfkNone;

    ASlots := ASlots + [LSlot];
    LX := LX + LSlot.Width;
  end;
end;

function TCustomGrid.DetailCellSlots: TArray<TGridCellSlot>;
begin
  if FCellSlotsPPI <> FCurrentPPI then
  begin
    InvalidateCellSlots;
    FCellSlotsPPI := FCurrentPPI;
  end;

  if not FDetailSlotsValid then
  begin
    BuildDetailCellSlots(FDetailSlots);
    FDetailSlotsValid := True;
  end;

  Result := FDetailSlots;
end;

function TCustomGrid.SlotsForRow(AVisualRow: Integer): TArray<TGridCellSlot>;
begin
  if IsDetailRow(AVisualRow) then
  begin
    Exit(DetailCellSlots);
  end;

  Result := CellSlots;
end;

function TCustomGrid.SlotOfColumnInRow(ACol, AVisualRow: Integer;
  out ASlot: TGridCellSlot): Boolean;
begin
  Result := False;

  for var LSlot in SlotsForRow(AVisualRow) do
  begin
    if LSlot.Col = ACol then
    begin
      ASlot := LSlot;

      Exit(True);
    end;
  end;
end;

function TCustomGrid.SlotOfColumn(ACol: Integer; out ASlot: TGridCellSlot): Boolean;
begin
  Result := False;

  var LSlots := CellSlots;
  for var S := 0 to High(LSlots) do
  begin
    if LSlots[S].Col = ACol then
    begin
      ASlot := LSlots[S];

      Exit(True);
    end;
  end;
end;

function TCustomGrid.HasFixedSlots(AKind: TGridFixedKind): Boolean;
begin
  for var LSlot in CellSlots do
  begin
    if LSlot.Fixed = AKind then
    begin
      Exit(True);
    end;
  end;

  Result := False;
end;

function TCustomGrid.HeaderColAtPos(AX, AY: Integer): Integer;
begin
  Result := -1;

  var LTop := GetExtraTopHeight;
  var LBot := LTop + HeaderTotalHeight;

  if (AY < LTop) or (AY >= LBot) then
  begin
    Exit;
  end;

  var LColTop := LTop + HeaderBandsHeight;

  for var LSlot in CellSlots do
  begin
    var LX := SlotScreenX(LSlot);

    if (AX < LX) or (AX >= LX + LSlot.Width) then
    begin
      Continue;
    end;

    var LCTop := ColumnHeaderTop(LSlot.Col, LTop, LColTop);
    var LCBot := ColumnHeaderBottom(LSlot.Col, LCTop, LBot);

    if (AY >= LCTop) and (AY < LCBot) then
    begin
      Exit(LSlot.Col);
    end;
  end;
end;

function TCustomGrid.HeaderColRect(ACol: Integer): TRect;
begin
  Result := TRect.Empty;

  var LSlot: TGridCellSlot;

  if not SlotOfColumn(ACol, LSlot) then
  begin
    Exit;
  end;

  var LTop := GetExtraTopHeight;
  var LBot := LTop + HeaderTotalHeight;
  var LColTop := ColumnHeaderTop(ACol, LTop, LTop + HeaderBandsHeight);
  var LColBot := ColumnHeaderBottom(ACol, LColTop, LBot);
  var LX := SlotScreenX(LSlot);

  Result := Rect(LX, LColTop, LX + LSlot.Width, LColBot);
end;

function TCustomGrid.SlotScreenX(const ASlot: TGridCellSlot): Integer;
begin
  { 패스 기준점 + 슬롯 오프셋. 스크롤은 가운데 영역에만 적용된다. }
  case ASlot.Fixed of
    gfkLeft:
      Result := IndicatorOffset + ASlot.X;

    gfkRight:
      Result := DataRight - FixedColsRightWidth + ASlot.X;
  else
    Result := IndicatorOffset - FScrollLeft + ASlot.X;
  end;
end;

function TCustomGrid.FixedColsWidth: Integer;
begin
  { PERF: paint 프레임 캐시 — 프레임 내 불변 }
  if FPaintCacheValid then
    Exit(FCachedFixedColsWidth);

  { 주의: 슬롯에서 뽑는다. "앞에서 FFixedCols 개"라는 컬럼 개수 규칙으로 따로 세면,
    파생 그리드가 다른 규칙으로 고정을 정할 때(밴드 단위 고정) 이 폭만 다른 규칙을
    따라 화면이 어긋난다. 배치를 아는 것은 슬롯 하나뿐이다. }
  Result := 0;

  for var LSlot in CellSlots do
  begin
    if (LSlot.Fixed = gfkLeft) and (LSlot.X + LSlot.Width > Result) then
    begin
      Result := LSlot.X + LSlot.Width;
    end;
  end;
end;

function TCustomGrid.FooterAreaHeight: Integer;
begin
  if FShowFooter then
    Result := Sc96(FFooterHeight)
  else
    Result := 0;
end;

function TCustomGrid.HasHeaderGroups: Boolean;
begin
  for var I := 0 to FColumns.Count - 1 do
  begin
    if FColumns[I].HeaderGroup <> '' then
      Exit(True);
  end;

  Result := False;
end;

function TCustomGrid.IndicatorOffset: Integer;
begin
  { PERF: paint 프레임 캐시 — 프레임 내 불변 }
  if FPaintCacheValid then
    Exit(FCachedIndicatorOffset);

  if goIndicator in FOptions then
    Result := Sc96(FIndicator.Width)
  else
    Result := 0;
end;

procedure TCustomGrid.MoveColumn(AFromIndex, AToIndex: Integer);
var
  LRow: TRowData;
  LTemp: string;
begin
  DataChanged;

  if AFromIndex = AToIndex then
    Exit;
  if (AFromIndex < 0) or (AFromIndex >= FColumns.Count) then
    Exit;
  if (AToIndex < 0) or (AToIndex >= FColumns.Count) then
    Exit;

  { 편집 중인 칸은 옛 열 번호를 쥐고 있다 — 받아들이고 닫은 뒤에 옮긴다. }
  if FEditing then
  begin
    HideEditor(True);
  end;

  { 행 데이터 이동 }
  if FDataMode = gdmInternal then
  begin
    for var I := 0 to FRows.Count - 1 do
    begin
      LRow := TRowData(FRows[I]);

      { 주의: 칸 배열이 열 수보다 짧을 수 있다(열을 늘린 뒤 아직 값을 넣지 않은 행). 그대로 두면 그 행은 옮기지 않고
        지나가, 끝에 더한 열을 가운데로 끼울 때 값이 옆 열에 남는다. 열 수에 맞춰 놓고 옮긴다. }
      if Length(LRow.Cells) < FColumns.Count then
      begin
        SetLength(LRow.Cells, FColumns.Count);
      end;

      if Length(LRow.Cells) > Max(AFromIndex, AToIndex) then
      begin
        LTemp := LRow.Cells[AFromIndex];
        if AFromIndex < AToIndex then
        begin
          for var J := AFromIndex to AToIndex - 1 do
            LRow.Cells[J] := LRow.Cells[J + 1];
        end
        else
        begin
          for var J := AFromIndex downto AToIndex + 1 do
            LRow.Cells[J] := LRow.Cells[J - 1];
        end;
        LRow.Cells[AToIndex] := LTemp;
      end;

      { 칸마다 딸린 서식과 바이너리도 같은 자리로 옮긴다 — 값만 옮기면 서식이 옆 열에 남는다. }
      if Length(LRow.Styles) > Max(AFromIndex, AToIndex) then
      begin
        var LStyle := LRow.Styles[AFromIndex];
        if AFromIndex < AToIndex then
        begin
          for var J := AFromIndex to AToIndex - 1 do
            LRow.Styles[J] := LRow.Styles[J + 1];
        end
        else
        begin
          for var J := AFromIndex downto AToIndex + 1 do
            LRow.Styles[J] := LRow.Styles[J - 1];
        end;
        LRow.Styles[AToIndex] := LStyle;
      end
      else
      if Length(LRow.Styles) > Min(AFromIndex, AToIndex) then
      begin
        { 서식 배열이 옮기는 구간보다 짧다 — 열 수만큼 늘린 뒤 같은 규칙으로 옮긴다. }
        var LOldLen := Length(LRow.Styles);
        SetLength(LRow.Styles, FColumns.Count);
        for var J := LOldLen to High(LRow.Styles) do
          LRow.Styles[J].Clear;

        var LStyle := LRow.Styles[AFromIndex];
        if AFromIndex < AToIndex then
        begin
          for var J := AFromIndex to AToIndex - 1 do
            LRow.Styles[J] := LRow.Styles[J + 1];
        end
        else
        begin
          for var J := AFromIndex downto AToIndex + 1 do
            LRow.Styles[J] := LRow.Styles[J - 1];
        end;
        LRow.Styles[AToIndex] := LStyle;
      end;

      if Length(LRow.Blobs) > 0 then
      begin
        if Length(LRow.Blobs) < FColumns.Count then
          SetLength(LRow.Blobs, FColumns.Count);

        var LBlob := LRow.Blobs[AFromIndex];
        if AFromIndex < AToIndex then
        begin
          for var J := AFromIndex to AToIndex - 1 do
            LRow.Blobs[J] := LRow.Blobs[J + 1];
        end
        else
        begin
          for var J := AFromIndex downto AToIndex + 1 do
            LRow.Blobs[J] := LRow.Blobs[J - 1];
        end;
        LRow.Blobs[AToIndex] := LBlob;
      end;
    end;
  end
  else
  if FCellBlobs.Count > 0 then
  begin
    { 가상 모드의 바이너리는 (열, 행) 열쇠의 사전에 있다 — 열 번호를 따라 열쇠를 다시 짠다. }
    var LBlobPairs := FCellBlobs.ToArray;
    FCellBlobs.Clear;
    for var LPair in LBlobPairs do
    begin
      var LCoord := TCellCoord.FromKey(LPair.Key);
      LCoord.Col := MovedColumnIndex(LCoord.Col, AFromIndex, AToIndex);
      FCellBlobs.AddOrSetValue(LCoord.ToKey, LPair.Value);
    end;
  end;

  { 주의: <b>열 번호로 묶인 것은 전부 따라 옮긴다.</b> 하나라도 빠뜨리면 그것은 옛 자리에 들어온
    <b>다른 열</b>을 가리킨다 — 「고친 셀」 표시가 옆 열에 붙고, 저장할 변경이 엉뚱한 컬럼으로 나가고,
    필터와 그룹이 다른 열의 값으로 계산된다. 화면은 멀쩡해 보여서 데이터가 틀어진 뒤에야 드러난다. }

  { 정렬 }
  for var K := 0 to FSortKeys.Count - 1 do
  begin
    var LKey := FSortKeys[K];
    LKey.ColIndex := MovedColumnIndex(LKey.ColIndex, AFromIndex, AToIndex);
    FSortKeys[K] := LKey;
  end;

  { 변경 추적(편집을 켠 적이 있을 때만 있다)·실행 취소 }
  if Assigned(FChangeTracker) then
  begin
    FChangeTracker.MoveColumn(AFromIndex, AToIndex);
  end;

  FUndo.MoveColumn(AFromIndex, AToIndex);

  { 값 목록 필터 — 열쇠가 열 번호라 사전을 다시 짠다. 필터 객체는 그대로 옮긴다. }
  if FFilters.Count > 0 then
  begin
    var LFilterPairs := FFilters.ToArray;
    for var LPair in LFilterPairs do
    begin
      FFilters.ExtractPair(LPair.Key);
    end;

    for var LPair in LFilterPairs do
    begin
      LPair.Value.ColIndex := MovedColumnIndex(LPair.Key, AFromIndex, AToIndex);
      FFilters.Add(LPair.Value.ColIndex, LPair.Value);
    end;
  end;

  { 조건식 필터 }
  if FFilterExprs.Count > 0 then
  begin
    var LExprPairs := FFilterExprs.ToArray;
    FFilterExprs.Clear;
    for var LPair in LExprPairs do
    begin
      FFilterExprs.AddOrSetValue(MovedColumnIndex(LPair.Key, AFromIndex, AToIndex), LPair.Value);
    end;
  end;

  if FFilterEditCol >= 0 then
  begin
    FFilterEditCol := MovedColumnIndex(FFilterEditCol, AFromIndex, AToIndex);
  end;

  { 필터 빌더의 조건 트리 }
  if Assigned(FFilterTree) then
  begin
    FFilterTree.MoveColumn(AFromIndex, AToIndex);
  end;

  { 조건부 서식 — 규칙이 검사하는 열 번호도 따라간다(그대로 두면 다른 열을 검사해 칠한다). }
  if Assigned(FStyleRules) then
  begin
    for var LRuleIndex := 0 to FStyleRules.Count - 1 do
    begin
      FStyleRules[LRuleIndex].TestColumn :=
        MovedColumnIndex(FStyleRules[LRuleIndex].TestColumn, AFromIndex, AToIndex);
    end;
  end;

  { 그룹 기준 }
  for var K := 0 to FGroupColumns.Count - 1 do
  begin
    FGroupColumns[K] := MovedColumnIndex(FGroupColumns[K], AFromIndex, AToIndex);
  end;

  { 병합 — 한 열짜리는 따라 옮긴다. 여러 열에 걸친 병합은 옮긴 구간과 겹치면 더는 한 덩어리가 아니므로 푼다. }
  var LLow := Min(AFromIndex, AToIndex);
  var LHigh := Max(AFromIndex, AToIndex);
  for var K := FMerges.Count - 1 downto 0 do
  begin
    var LMerge := FMerges[K];
    if LMerge.ColSpan <= 1 then
    begin
      LMerge.Col := MovedColumnIndex(LMerge.Col, AFromIndex, AToIndex);
      FMerges[K] := LMerge;
    end
    else
    if (LMerge.Col <= LHigh) and (LMerge.Col + LMerge.ColSpan - 1 >= LLow) then
    begin
      FMerges.Delete(K);
    end;
  end;

  { 포커스는 같은 데이터를 따라간다. 범위 선택은 열이 섞여 뜻을 잃으므로 지운다. }
  FCol := MovedColumnIndex(FCol, AFromIndex, AToIndex);
  FSelAnchorCol := MovedColumnIndex(FSelAnchorCol, AFromIndex, AToIndex);
  FSelection.Clear;

  { 체크의 키 열을 가리키는 번호도 같은 데이터를 따라간다. }
  for var I := 0 to FColumns.Count - 1 do
  begin
    if FColumns[I].FCheckKeyColumn >= 0 then
    begin
      FColumns[I].FCheckKeyColumn := MovedColumnIndex(FColumns[I].FCheckKeyColumn, AFromIndex, AToIndex);
    end;
  end;

  { 열 번호를 열쇠로 쓰는 캐시 }
  FFooterCache.Clear;
  FHeaderCheckCache.Clear;
  FGroupAggCache.Clear;
  FGroupAggPlain.Clear;

  { 컬럼 컬렉션에서 이동 }
  FMovingColumn := True;
  try
    FColumns[AFromIndex].Index := AToIndex;
  finally
    FMovingColumn := False;
  end;

  Invalidate;
end;

function TCustomGrid.PasteFromClipboard: Integer;
begin
  Result := if goReadOnly in FOptions then 0 else PasteText(Clipboard.AsText);
end;

function TCustomGrid.PasteText(const AText: string; AAsk: Boolean): Integer;
var
  LRefused: TArray<TGridRefusedCell>;
  LStopped: Boolean;

  procedure Refuse(const AWrite: TGridCellWrite; const AReason: string);
  begin
    var LCell: TGridRefusedCell;
    LCell.Col := AWrite.Col;
    LCell.DataRow := AWrite.DataRow;
    LCell.ViewRow := AWrite.ViewRow;
    LCell.Text := AWrite.Text;
    LCell.Reason := AReason;
    LRefused := LRefused + [LCell];
  end;

  { 줄마다 대상 행 하나 — 시작 열부터 화면 차례로 }
  function CellWrites(ATargets, AViewRows, AVisCols: TList<Integer>; AStartColPos: Integer;
    const ALines: TArray<TArray<string>>): TArray<TGridCellWrite>;
  begin
    Result := nil;
    var LCount := 0;
    for var I := 0 to High(ALines) do
    begin
      for var J := 0 to Min(High(ALines[I]), AVisCols.Count - 1 - AStartColPos) do
      begin
        if LCount = Length(Result) then
        begin
          SetLength(Result, Max(16, LCount * 2));
        end;

        Result[LCount].Col := AVisCols[AStartColPos + J];
        Result[LCount].DataRow := ATargets[I];
        Result[LCount].ViewRow := AViewRows[I];
        Result[LCount].Text := ALines[I][J];
        Result[LCount].Value := PastedToStored(Result[LCount].Col, ALines[I][J]);
        Inc(LCount);
      end;
    end;

    SetLength(Result, LCount);
  end;

begin
  Result := 0;
  LRefused := nil;
  LStopped := False;
  var LDropped := 0;

  if goReadOnly in FOptions then
  begin
    Exit;
  end;

  if AText = '' then
  begin
    Exit;
  end;

  { 편집 중이면 먼저 확정한다 — 그러지 않으면 붙여넣은 값을 에디터가 도로 덮어쓴다. }
  if FEditing then
  begin
    HideEditor(True);
    if FEditing then
    begin
      Exit;   { 검증 거부 — 편집기가 남아 있으면 붙여넣지 않는다 }
    end;
  end;

  { 주의: 줄·탭으로 그냥 자르지 않는다 — 엑셀은 줄바꿈·탭이 든 셀을 큰따옴표로 감싸 내보내므로,
    그렇게 자르면 여러 줄 셀 하나가 여러 행으로 흩어지고 따옴표가 값에 남는다. }
  var LLines := TCsv.ReadAll(AText, TCsvOptions.Tsv);

  { 줄 끝의 빈 줄은 버린다 — 엑셀은 범위 끝에 개행을 하나 더 붙인다. }
  var LLineCount := Length(LLines);
  while (LLineCount > 0) and (Length(LLines[LLineCount - 1]) <= 1) and
        ((Length(LLines[LLineCount - 1]) = 0) or (LLines[LLineCount - 1][0] = '')) do
  begin
    Dec(LLineCount);
  end;

  if LLineCount = 0 then
  begin
    Exit;
  end;

  { 붙여넣기 전체가 실행취소 한 번이다 — 셀 하나씩 되돌리게 두면 쓸 수 없다. 늘린 행도 함께 묶인다. }
  BeginUndoBatch;
  try

    { 붙여넣기 시작 위치 — 현재 셀. 보이는 컬럼만 화면 차례로 채운다(숨긴 컬럼을 건너뛴다). }
    var LVisCols := TList<Integer>.Create;
    try
      LVisCols.AddRange(ColumnsInScreenOrder);

      var LStartColPos := LVisCols.IndexOf(FCol);
      if LStartColPos < 0 then
      begin
        LStartColPos := 0;
      end;

      { 이 그리드에서 행 단위로 복사하면 첫 줄이 컬럼 제목이다 — 그것을 데이터로 붙이지 않는다. }
      var LFirstLine := 0;
      if Length(LLines[0]) = LVisCols.Count then
      begin
        var LIsHeader := LVisCols.Count > 0;
        for var LC := 0 to LVisCols.Count - 1 do
        begin
          if LLines[0][LC] <> FColumns[LVisCols[LC]].Title then
          begin
            LIsHeader := False;

            Break;
          end;
        end;

        if LIsHeader then
        begin
          LFirstLine := 1;
        end;
      end;

      var LWanted := LLineCount - LFirstLine;
      if LWanted <= 0 then
      begin
        Exit;
      end;

      { 주의: 쓸 <b>데이터 행</b>을 쓰기 전에 모두 정한다. 쓰는 도중에는 행의 화면 자리가 움직인다 — 그룹 열을 바꾸면
        그 자리에서 다시 정렬되고, 행을 늘리면 필터·정렬이 다시 돈다. 줄마다 화면 행을 다시 읽으면 남의 행에 쓰거나
        방금 붙인 행이 걸러져 나머지 줄이 버려진다. 그룹 머리글·디테일 행은 줄을 쓰지 않고 건너뛰고, 「새 항목」 행은
        데이터의 끝으로 본다. }
      var LTargets := TList<Integer>.Create;
      var LViewRows := TList<Integer>.Create;
      try
        var LRowCount := GetRowCount;
        var LView := FRow;
        while (LTargets.Count < LWanted) and (LView >= 0) and (LView < LRowCount) do
        begin
          if IsNewItemRow(LView) then
          begin
            Break;
          end;

          var LDataRow := MapRow(LView);
          if LDataRow >= 0 then
          begin
            LTargets.Add(LDataRow);
            LViewRows.Add(LView);
          end;

          Inc(LView);
        end;

        { 이미 있는 레코드 아래의 새 행에는 이어 쓰지 않는다 — 값을 넣으면 앞의 레코드가 말없이 저장되고 새 레코드가 생긴다. }
        if (LTargets.Count > 1) and IsAppendRow(LTargets.Last) then
        begin
          LTargets.Delete(LTargets.Count - 1);
        end;

        var LMissing := LWanted - LTargets.Count;
        var LWrites: TArray<TGridCellWrite> := nil;

        if SavesRecords then
        begin
          if (LMissing > 0) and Assigned(FOnPasteOverflow) then
          begin
            var LIgnored := False;
            FOnPasteOverflow(Self, LMissing, LIgnored);
          end;

          LWrites := CellWrites(LTargets, LViewRows, LVisCols, LStartColPos, Copy(LLines, LFirstLine, LTargets.Count));
          if WroteRows(LWrites, LRefused, LMissing, AAsk, Result) then
          begin
            LRefused := nil;   { 저장하기 전에 알렸다 }

            Exit;
          end;

          { 알릴 처리기가 없으면 끝에 함께 알린다 }
          LDropped := if Assigned(FOnPasteOverflow) then 0 else LMissing;
          LMissing := 0;
        end;

        BeginUpdate;
        try
          if LMissing > 0 then
          begin
            { 주의: 조용히 자르지 않는다 — 100줄을 붙여도 20줄만 들어간 것을 사용자가 알 방법이 없다. 한 번 물어보고,
              앱이 원하면 행을 만들어 마저 붙인다. }
            var LAddRows := False;
            if Assigned(FOnPasteOverflow) then
            begin
              FOnPasteOverflow(Self, LMissing, LAddRows);
            end
            else
            begin
              TLog.Instance.Warn(SRes(@SGridPasteOverflowDroppedFormat, [LMissing]), 'Grid');
            end;

            { 행을 만들 수 없는 모드면 앱이 원해도 늘릴 수 없다. }
            if LAddRows and (FDataMode = gdmInternal) then
            begin
              { 주의: 변경 추적 중이면 늘린 행을 「삽입된 행」으로 남긴다 — AddRow 로 늘리면 화면에는 보이는데
                저장할 때 INSERT 가 빠진다(AddEditableRow 가 가른다). }
              for var K := 1 to LMissing do
              begin
                var LNewRow := AddEditableRow;
                if LNewRow < 0 then
                begin
                  Break;
                end;

                LTargets.Add(LNewRow);
                LViewRows.Add(LRowCount + K - 1);
              end;
            end;
          end;

          if not SavesRecords then
          begin
            LWrites := CellWrites(LTargets, LViewRows, LVisCols, LStartColPos, Copy(LLines, LFirstLine, LTargets.Count));
          end;

          for var LWrite in LWrites do
          begin
            { 받지 않는 값은 자르거나 바꾸지 않는다. 그 셀만 두고 나머지를 마저 붙인 뒤 한 번에 알린다. }
            var LReason: string;
            try
              if EditCellValue(LWrite.Col, LWrite.DataRow, LWrite.Value, LReason) then
              begin
                Inc(Result);
              end
              else
              if LReason <> '' then
              begin
                Refuse(LWrite, LReason);
              end;
            except
              on E: EConvertError do
              begin
                Refuse(LWrite, E.Message);
              end;

              on E: EAbort do
              begin
                if LRefused = nil then
                begin
                  raise;
                end;

                LStopped := True;

                Break;
              end;

              { 값의 잘못인지 알 수 없다(데이터셋이 앞 행을 저장하지 못했을 수도 있다) — 여기서 멈춘다 }
              on E: Exception do
              begin
                Refuse(LWrite, E.Message);
                E.Message := RefusedText(LRefused, True);

                raise;
              end;
            end;
          end;
        finally
          EndUpdate;
        end;
      finally
        LViewRows.Free;
        LTargets.Free;
      end;
    finally
      LVisCols.Free;
    end;
  finally
    EndUndoBatch;
  end;

  if Result > 0 then
  begin
    Invalidate;
  end;

  TLog.Instance.Debug(SRes(@SGridPasteCellsChangedFormat, [Result]), 'GRID');

  if (LRefused <> nil) or (LDropped > 0) then
  begin
    var LText := if LRefused <> nil then RefusedText(LRefused, LStopped) else '';
    if LDropped > 0 then
    begin
      LText := (if LText = '' then '' else LText + sLineBreak) +
        Format(SLangDef('grid.paste.dropped', '행이 모자라 %d줄은 붙여넣지 않았습니다.'), [LDropped]);
    end;

    raise EGridPasteRefused.Create(LText, LRefused, Result, LDropped);
  end;
end;

function TCustomGrid.CellTransferText(ACol, ADataRow: Integer): string;
begin
  Result := GetCell(ACol, ADataRow);
  if Result = NullMarker then
  begin
    Exit('');
  end;

  { 룩업 컬럼은 화면에 보이는 명칭을 내보낸다 — 코드를 내보내면 엑셀에서 「A」 만 보이고 인쇄(명칭)와 어긋난다.
    붙여넣기(PastedToStored)가 명칭을 코드로 되돌린다. }
  if (ACol >= 0) and (ACol < FColumns.Count) and (FColumns[ACol].LookupList.Count > 0) then
  begin
    var LDisplay: string;
    if FColumns[ACol].FindLookupDisplay(Result, LDisplay) then
    begin
      Result := LDisplay;
    end;
  end;
end;

function TCustomGrid.CellCopyText(ACol, ADataRow: Integer): string;
begin
  { 보이는 글을 복사하면 서식이 버린 자리가 붙인 곳에서 사라진다 }
  var LValue: TGridCellValue;
  Result := if (FColumns[ACol].LookupList.Count = 0) and (ColumnValueKind(ACol) <> gvkText) and
    ReadCellValue(ACol, ADataRow, LValue) then
    LValue.PlainText(FormatSettings.DecimalSeparator) else CellTransferText(ACol, ADataRow);
end;

function TCustomGrid.ColumnsInScreenOrder: TArray<Integer>;
begin
  { 주의: 컬럼 인덱스 차례와 화면 차례는 다를 수 있다 — 밴드 그리드는 밴드를 왼쪽·오른쪽에 고정하거나 여러 줄로 놓아 인덱스가
    큰 열을 앞에 둔다. 복사·붙여넣기가 인덱스 차례로 열을 세면 붙인 값이 화면의 오른쪽 이웃이 아닌 엉뚱한 열에 들어간다.
    배치를 아는 것은 슬롯뿐이다 — 슬롯을 화면 차례로 늘어놓는다. }
  var LSlots := CellSlots;
  var LOrder: TArray<Integer>;
  SetLength(LOrder, Length(LSlots));
  for var I := 0 to High(LSlots) do
  begin
    LOrder[I] := I;
  end;

  TArray.Sort<Integer>(LOrder, TComparer<Integer>.Construct(
    function(const A, B: Integer): Integer

      function Rank(AFixed: TGridFixedKind): Integer;
      begin
        case AFixed of
          gfkLeft:
            Result := 0;
          gfkRight:
            Result := 2;
        else
          Result := 1;
        end;
      end;

    begin
      Result := LSlots[A].Line - LSlots[B].Line;
      if Result = 0 then
      begin
        Result := Rank(LSlots[A].Fixed) - Rank(LSlots[B].Fixed);
      end;

      if Result = 0 then
      begin
        Result := LSlots[A].X - LSlots[B].X;
      end;

      if Result = 0 then
      begin
        Result := A - B;
      end;
    end));

  Result := nil;
  for var I in LOrder do
  begin
    var LCol := LSlots[I].Col;
    if IsColumnDisplayed(LCol) and not TArray.Contains<Integer>(Result, LCol) then
    begin
      Result := Result + [LCol];
    end;
  end;
end;

function TCustomGrid.PastedToStored(ACol: Integer; const AText: string): string;
begin
  Result := AText;

  if (ACol < 0) or (ACol >= FColumns.Count) or (FColumns[ACol].LookupList.Count = 0) then
  begin
    Exit;
  end;

  { 이미 코드면 그대로 둔다. 명칭이면 코드로 — 코드 대신 명칭이 저장되면 화면에는 그 글이 그대로 보여 드러나지 않고
    DB 에 명칭이 들어간다. 대응표에 없는 글은 그대로 둔다(그런 코드가 정말 없는지는 앱이 판단할 몫이다). }
  var LDisplay: string;
  if FColumns[ACol].FindLookupDisplay(AText, LDisplay) then
  begin
    Exit;
  end;

  var LList := FColumns[ACol].LookupList;
  for var I := 0 to LList.Count - 1 do
  begin
    if SameText(LList.ValueFromIndex[I], AText) then
    begin
      Exit(LList.Names[I]);
    end;
  end;
end;

function TCustomGrid.EditCellValue(ACol, ADataRow: Integer; const AValue: string): Boolean;
begin
  var LError: string;
  Result := EditCellValue(ACol, ADataRow, AValue, LError);
end;

function TCustomGrid.CellWriteBlocked(ACol, ADataRow: Integer): Boolean;
begin
  Result := True;

  if (goReadOnly in FOptions) or (ACol < 0) or (ACol >= FColumns.Count) or (ADataRow < 0) then
  begin
    Exit;
  end;

  if (FDataMode = gdmInternal) and (ADataRow >= FRows.Count) then
  begin
    Exit;
  end;

  if FColumns[ACol].ReadOnly then
  begin
    Exit;
  end;

  { 표시 전용 에디터는 값을 손으로 넣을 자리가 아니다. }
  if GetEffectiveEditorKind(ACol) in [ekProgress, ekButton, ekImage] then
  begin
    Exit;
  end;

  { 앱이 셀 단위로 막을 기회를 준다 — 인플레이스 편집과 같은 규칙. }
  if Assigned(FOnCanEdit) then
  begin
    var LCanEdit := True;
    FOnCanEdit(Self, ACol, ADataRow, LCanEdit);
    if not LCanEdit then
    begin
      Exit;
    end;
  end;

  Result := False;
end;

function TCustomGrid.EditCellValue(ACol, ADataRow: Integer; const AValue: string; out AError: string): Boolean;
begin
  AError := '';
  Result := False;

  if CellWriteBlocked(ACol, ADataRow) then
  begin
    Exit;
  end;

  var LOld := GetCell(ACol, ADataRow);
  if LOld = AValue then
  begin
    Exit;
  end;

  { 주의: 편집기의 규칙(열의 범위)과 앱의 검증(OnValidateEdit)은 인플레이스 편집만 지키는 문이 아니다. 붙여넣기도
    값을 쓰는 길이므로 여기서도 묻는다 — 묻지 않으면 필수값·범위를 막아 둔 열에 Ctrl+V 로 아무 값이나 들어간다. }
  if not AcceptsValue(ACol, ADataRow, AValue, AError) then
  begin
    Exit;
  end;

  { 인플레이스 편집 커밋과 같은 순서 — 값 → 추적 → 커밋 통지. 들어가지 않은 값은 변경으로 남지 않는다. 묶음은
    호출측 묶음에 합쳐진다. }
  BeginUndoBatch;
  try
    SetCell(ACol, ADataRow, AValue);
  finally
    EndUndoBatch;
  end;

  if Assigned(FChangeTracker) then
  begin
    FChangeTracker.TrackCellChange(ACol, ADataRow, LOld, AValue);
  end;

  DoEditCommitted(ACol, ADataRow, LOld, AValue);
  Result := True;
end;

procedure TCustomGrid.CopyToClipboard;

  { 주의: 붙여넣기는 따옴표를 푸는 TSV 로 읽는다(엑셀과 같다) — 탭·줄바꿈·따옴표가 든 값을 감싸지 않고 내보내면 여러
    줄 메모 하나가 다음 행을 덮어쓴다. 같은 규칙으로 쓴다. }
  procedure Put(const ARows: TArray<TArray<string>>; ATrimLast: Boolean);
  begin
    var LText := TCsv.WriteAll(ARows, TCsvOptions.Tsv);
    if ATrimLast and LText.EndsWith(#13#10) then
    begin
      SetLength(LText, Length(LText) - 2);
    end;

    Clipboard.AsText := LText;
  end;

begin
  var LRows: TArray<TArray<string>>;

  { 셀 선택 모드: 다중 셀 선택 시 해당 셀만, 아니면 현재 셀만 }
  if (FSelectionMode <> smRow) and (FSelectedRows.Count = 0) then
  begin
    if FSelection.RangeCount > 0 then
    begin
      { 선택 전체를 감싸는 사각형을 훑는다. 주의: 화면에 없는 열(숨김·접힌 밴드)과 데이터가 없는 행(그룹 머리글·
        디테일·새 항목)은 담지 않는다 — 붙여넣기는 보이는 열에만 쓰므로, 담으면 값이 한 칸씩 밀린다. }
      var LBounds := FSelection.Bounds;
      var LScreenCols := ColumnsInScreenOrder;
      for var R := LBounds.Top to LBounds.Bottom do
      begin
        var LDataRow := MapRow(R);
        if LDataRow < 0 then
        begin
          Continue;
        end;

        var LCells: TArray<string> := nil;
        for var C in LScreenCols do
        begin
          if FSelection.Contains(C, R) then
          begin
            LCells := LCells + [CellCopyText(C, LDataRow)];
          end;
        end;

        if Length(LCells) > 0 then
        begin
          LRows := LRows + [LCells];
        end;
      end;

      Put(LRows, False);

      Exit;
    end;

    { 단일 셀 }
    if (FCol >= 0) and (FCol < FColumns.Count) and (FRow >= 0) and (MapRow(FRow) >= 0) then
    begin
      Put([[CellCopyText(FCol, MapRow(FRow))]], True);
    end;

    Exit;
  end;

  { 행 단위: 첫 줄은 컬럼 제목(엑셀에 붙였을 때 읽히게). 이 그리드에 다시 붙이면 붙여넣기가 그 줄을 건너뛴다. }
  var LHeader: TArray<string> := nil;
  var LRowCols := ColumnsInScreenOrder;
  for var J in LRowCols do
  begin
    LHeader := LHeader + [FColumns[J].Title];
  end;

  LRows := [LHeader];

  { 주의: 고른 행이 있으면 그것만 담는다 — goMultiSelect 가 꺼져 있어도 현재 행은 고른 행이다(SyncSelectionToCurrent).
    다중 선택을 조건으로 걸면 한 행을 복사하려 해도 표 전체가 담기고, 잘라내기는 전체를 복사해 둔 채 한 행만 지운다. }
  for var I := 0 to GetRowCount - 1 do
  begin
    { 고른 행이 없으면 현재 행이다 — 현재 행을 코드로 정하면(같은 번호를 다시 대입하는 것 포함) 고른 행 목록이 빈 채로
      남을 수 있고, 그때 표 전체를 담으면 Ctrl+C 한 번에 모든 행이 붙는다. }
    if FSelectedRows.Count > 0 then
    begin
      if not FSelectedRows.Contains(I) then
      begin
        Continue;
      end;
    end
    else
    if I <> FRow then
    begin
      Continue;
    end;

    var LDataRow := MapRow(I);
    if LDataRow < 0 then
    begin
      Continue;
    end;

    var LCells: TArray<string> := nil;
    for var J in LRowCols do
    begin
      LCells := LCells + [CellCopyText(J, LDataRow)];
    end;

    LRows := LRows + [LCells];
  end;

  Put(LRows, False);
end;

procedure TCustomGrid.CMDialogKey(var AMsg: TCMDialogKey);
begin
  { 주의: <b>포커스가 이 그리드(또는 그 셀 편집기) 안에 있을 때만</b> Enter 를 삼킨다.
    CM_DIALOGKEY 는 폼의 <b>모든</b> 자식에게 뿌려지므로, 조건 없이 삼키면 폼에 그리드가 하나만
    있어도(숨어 있어도) 다른 입력 칸·기본 단추의 Enter 가 사라진다. }
  if (AMsg.CharCode = VK_RETURN) and
     (Focused or (Assigned(Screen.ActiveControl) and ContainsControl(Screen.ActiveControl))) then
  begin
    AMsg.Result := 1;
    Exit;
  end;

  inherited;
end;

procedure TCustomGrid.CMMouseLeave(var AMsg: TMessage);
begin
  { 주의: <b>우리가 띄운 창은 우리가 감춘다</b> — <c>Application.CancelHint</c> 는 VCL 힌트만
    닫는다. 안 감추면 마우스가 그리드를 떠나도 툴팁이 화면에 남는다. }
  ShowCellHintAt(-1, -1, '');

  { PERF: 호버 상태 해제 시 영향받는 띠만 무효화 — 전체 grid repaint 회피.
    각 호버 플래그는 해당 paint 메서드(헤더/스크롤바)에서만 읽히므로
    그 띠만 다시 그려도 렌더 결과는 전체 무효화와 픽셀 동일. }
  if FHoverRow >= 0 then
  begin
    FHoverRow := -1;
    Invalidate;
  end;

  if FHoverHeaderCol >= 0 then
  begin
    FHoverHeaderCol := -1;
    InvalidateHeaderBand;
  end;

  if FHScrollHover then
  begin
    FHScrollHover := False;
    InvalidateHScrollBand;
  end;

  if FVScrollHover then
  begin
    FVScrollHover := False;
    InvalidateVScrollBand;
  end;

  { 그리드 이탈 — sbsOverlay 스크롤바 자동 숨김 }
  if FMouseOver then
  begin
    FMouseOver := False;
    if (FVScrollBarStyle = sbsOverlay) or (FHScrollBarStyle = sbsOverlay) then
      Invalidate;
  end;

  { ekButton 호버/눌림 해제 }
  if (FHoverBtnCol >= 0) or (FPressBtnCol >= 0) then
  begin
    FHoverBtnCol := -1;
    FHoverBtnRow := -1;
    ChangeHotPart(NO_PART);
    FPressBtnCol := -1;
    FPressBtnRow := -1;
    Invalidate;
  end;

  { group-by-box 닫기 버튼 호버 해제 }
  if FGroupByCloseHover then
  begin
    FGroupByCloseHover := False;
    Invalidate;
  end;

  { 스크롤바 그룹 마커 힌트 숨김 }
  if FGroupMarkerHintText <> '' then
  begin
    FGroupMarkerHintText := '';
    if Assigned(FGroupMarkerHint) then
      FGroupMarkerHint.ReleaseHandle;
  end;

  inherited;
end;

procedure TCustomGrid.CreateParams(var Params: TCreateParams);
begin
  inherited;
end;

procedure TCustomGrid.DblClick;
var
  LPt: TPoint;
  LColX, I: Integer;
begin
  if FLoading then
  begin
    inherited;
    Exit;
  end;

  LPt := DblClickPos;

  { 헤더 컬럼 경계 더블클릭 → 자동 너비 조정 }
  if (goColResize in FOptions) and (LPt.Y < FixedRowsTop) then
  begin
    LColX := IndicatorOffset - FScrollLeft;
    for I := 0 to FColumns.Count - 1 do
    begin
      if not FColumns[I].Visible then
        Continue;

      LColX := LColX + Sc96(FColumns[I].Width);
      if Abs(LPt.X - LColX) <= ResizeHitZone then
      begin
        AutoFitColumn(I);
        FResizing := False;
        FDraggingCol := -1;
        FHeaderClickCol := -1;
        Exit;
      end;
    end;
  end;

  { BLOB 셀 더블클릭 → 콘텐츠 종류별 뷰어 팝업(부모폼 중앙, 읽기전용 반영) }
  if (LPt.Y >= FixedRowsTop) and (LPt.Y < DataBottom) then
  begin
    var LBCol := ColAtX(LPt.X);
    var LBVisRow := RowAtY(LPt.Y);
    if (LBCol >= 0) and (LBCol < FColumns.Count) and (LBVisRow >= 0) and
       (not (IsGrouped and IsGroupRow(LBVisRow))) and
       (FColumns[LBCol].ColumnType = ctBlob) then
    begin
      OpenBlobViewer(LBCol, MapRow(LBVisRow));
      inherited;
      Exit;
    end;
  end;

  { 데이터 영역 더블클릭 → 셀 편집 (PostMessage로 지연)
    주의: 누른 자리가 <b>현재 칸</b>일 때만이다. 스크롤바를 빠르게 두 번 누르거나 인디케이터·그룹 머리·빈 영역을
    두 번 눌러도 더블클릭이 온다 — 자리를 보지 않으면 누른 곳과 무관한 칸의 편집이 열리고 체크 칸이 뒤집힌다. }
  if (LPt.Y >= FixedRowsTop) and (LPt.Y < DataBottom) and
     (CellColAtPos(LPt.X, LPt.Y) = FCol) and (RowAtY(LPt.Y) = FRow) and CanEdit then
  begin
    PostMessage(Handle, WM_GRID_SHOWEDITOR, 0, 0);
  end;

  inherited;
end;

procedure TCustomGrid.DeleteRow(AIndex: Integer);
var
  LDataRow, I: Integer;
begin
  DataChanged;

  if FDataMode <> gdmInternal then
    Exit;

  if (AIndex < 0) or (AIndex >= FRows.Count) then
    Exit;

  HideEditor(False);

  { 주의: 지우기 <b>전에</b> 통째로 담아 둔다 — 지운 뒤에는 되살릴 재료가 없다. }
  RecordRowsDeleted([SnapshotRow(AIndex)]);

  LDataRow := AIndex;
  FSortMap.Remove(LDataRow);
  for I := 0 to FSortMap.Count - 1 do
  begin
    if FSortMap[I] > LDataRow then
      FSortMap[I] := FSortMap[I] - 1;
  end;

  FRows.Delete(AIndex);

  { 머지 범위 조정 }
  for I := FMerges.Count - 1 downto 0 do
  begin
    var LM := FMerges[I];
    if (AIndex >= LM.Row) and (AIndex < LM.Row + LM.RowSpan) then
    begin
      Dec(LM.RowSpan);
      if LM.RowSpan < 1 then
        FMerges.Delete(I)
      else
        FMerges[I] := LM;
    end
    else
    if AIndex < LM.Row then
    begin
      Dec(LM.Row);
      FMerges[I] := LM;
    end;
  end;

  { ChangeTracker — 삭제 행의 항목 제거 후 이후 행 키를 -1 시프트(미적용 시 변경마커/저장이 잘못된 행 지목). }
  if FChangeTracker <> nil then
  begin
    FChangeTracker.DropRow(AIndex);
    FChangeTracker.ShiftRows(AIndex + 1, -1);
  end;

  { 선택 정리 — FSelectedRows/FSelection 는 뷰 인덱스 기반이라 데이터 인덱스로 Remove 하면
    엉뚱한 행이 선택 해제되고 나머지도 시프트되지 않는다(H4). 구조 변경 시 선택을 비워 오행 복사/표시 방지. }
  ClearSelectionAndNotify;

  { 활성 필터 시 FFilteredMap 재구성(삭제된 데이터 인덱스가 맵에 잔존해 GetRowCount 과다·MapRow
    오행·DoSort 오손 방지). 배치 중에는 EndUpdate 가 재구성. }
  if HasActiveFilters and (FUpdateCount = 0) then
    RebuildFilterMap;

  if FRow >= GetRowCount then
    FRow := GetRowCount - 1;
  if FRow < 0 then
    FRow := 0;

  if FUpdateCount = 0 then
  begin
    if UseDisplayRows then
      RebuildRows;
    UpdateScrollBars;
    Invalidate;
  end;
end;

function TCustomGrid.DeleteCurrentRow: Boolean;
begin
  Result := False;

  { 주의: DeleteRow 가 조용히 빠져나가는 조건을 여기서 먼저 본다 — 그러지 않으면 아무것도 지우지
    않고도 True 를 돌려주어, 반환값을 믿는 호출자가 지워진 줄 안다. }
  if FDataMode <> gdmInternal then
  begin
    Exit;
  end;

  var LDataRow := MapRow(FRow);

  if (LDataRow < 0) or (LDataRow >= FRows.Count) then
  begin
    Exit;
  end;

  DeleteRow(LDataRow);
  Result := True;
end;

procedure TCustomGrid.DeleteRows(const ADataRows: TArray<Integer>);
begin
  if (FDataMode <> gdmInternal) or (Length(ADataRows) = 0) then
  begin
    Exit;
  end;

  var LRows := NormalizeDeleteRows(ADataRows);

  BeginUndoBatch;
  BeginUpdate;
  try
    DeleteRowsCore(LRows);
  finally
    EndUpdate;
    EndUndoBatch;
  end;
end;

function TCustomGrid.NormalizeDeleteRows(const ADataRows: TArray<Integer>): TArray<Integer>;
begin
  var LSorted := Copy(ADataRows);
  TArray.Sort<Integer>(LSorted);

  { 범위 밖·중복을 걸러 오름차순 유일 목록으로 — DeleteRow 가 조용히 건너뛰던 것과 같다. }
  SetLength(Result, Length(LSorted));
  var LCount := 0;
  for var I := 0 to High(LSorted) do
  begin
    var LIdx := LSorted[I];
    if (LIdx < 0) or (LIdx >= FRows.Count) then
    begin
      Continue;
    end;

    if (LCount > 0) and (Result[LCount - 1] = LIdx) then
    begin
      Continue;
    end;

    Result[LCount] := LIdx;
    Inc(LCount);
  end;

  SetLength(Result, LCount);
end;

procedure TCustomGrid.DeleteRowsCore(const ARows: TArray<Integer>);
begin
  { 주의: 행마다 DeleteRow 를 부르면 FSortMap.IndexOf·Remove·전체 시프트·FRows.Delete 가 행마다
    돌아 k 행 삭제가 O(k·n) 이다(10만 행 중 1만 행이 4.9초, 정렬 중 7.8초).
    여기서는 표시(mask)를 한 번 만들고 FRows·FSortMap·머지·추적기를 한 번씩만 압축한다.
    결과(남는 행·순서·실행취소로 되살린 모습)는 큰 인덱스부터 DeleteRow 를 반복한 것과 같다. }
  DataChanged;

  if Length(ARows) = 0 then
  begin
    Exit;
  end;

  HideEditor(False);

  var LTotal := FRows.Count;
  var LDeleted: TArray<Boolean>;
  SetLength(LDeleted, LTotal);
  for var LIdx in ARows do
  begin
    LDeleted[LIdx] := True;
  end;

  { LBelow[i] = i 보다 작은 삭제 행 수 — 인덱스 재매핑(새 인덱스 = i - LBelow[i])에 쓴다. }
  var LBelow: TArray<Integer>;
  SetLength(LBelow, LTotal + 1);
  for var I := 0 to LTotal - 1 do
  begin
    LBelow[I + 1] := LBelow[I] + Ord(LDeleted[I]);
  end;

  { 실행취소 스냅숏 — 큰 인덱스부터 하나씩 지우던 때와 같은 ViewIndex 를 담아야 되살릴 때
    화면 위치가 같다. 그때 행 r 의 ViewIndex 는 「원래 위치 - r 보다 큰 삭제 행 중 앞에 있던 수」
    이므로, 큰 것부터 훑으며 앞선 위치를 펜윅 트리로 센다. }
  var LPosOf: TArray<Integer>;
  SetLength(LPosOf, LTotal);
  for var I := 0 to LTotal - 1 do
  begin
    LPosOf[I] := -1;
  end;

  for var I := 0 to FSortMap.Count - 1 do
  begin
    var LData := FSortMap[I];
    if (LData >= 0) and (LData < LTotal) and (LPosOf[LData] < 0) then
    begin
      LPosOf[LData] := I;
    end;
  end;

  var LSnaps: TArray<TGridRowSnapshot>;
  SetLength(LSnaps, Length(ARows));
  var LFenwick: TArray<Integer>;
  SetLength(LFenwick, FSortMap.Count + 1);
  for var K := High(ARows) downto 0 do
  begin
    var LIdx := ARows[K];
    var LRow := TRowData(FRows[LIdx]);
    var LSnap := Default(TGridRowSnapshot);
    LSnap.Index := LIdx;
    LSnap.Cells := Copy(LRow.Cells);
    // 바이너리도 함께 — 빠뜨리면 되돌렸을 때 표시 글자만 돌아오고 내용은 없다(한 행 삭제의 SnapshotRow 와 같아야 한다).
    LSnap.Blobs := Copy(LRow.Blobs);
    LSnap.RowHeight := LRow.RowHeight;
    LSnap.TrackedInsert := Assigned(FChangeTracker) and (FChangeTracker.GetRowState(LIdx) = rsInserted);
    LSnap.ViewIndex := -1;

    var LPos := LPosOf[LIdx];
    if LPos >= 0 then
    begin
      var LBefore := 0;
      var P := LPos;
      while P > 0 do
      begin
        Inc(LBefore, LFenwick[P]);
        P := P and (P - 1);
      end;

      LSnap.ViewIndex := LPos - LBefore;

      P := LPos + 1;
      while P <= FSortMap.Count do
      begin
        Inc(LFenwick[P]);
        P := P + (P and -P);
      end;
    end;

    LSnaps[K] := LSnap;
  end;

  RecordRowsDeleted(LSnaps);

  var LWrite := 0;
  for var I := 0 to FSortMap.Count - 1 do
  begin
    var LData := FSortMap[I];
    if (LData >= 0) and (LData < LTotal) then
    begin
      if LDeleted[LData] then
      begin
        Continue;
      end;

      LData := LData - LBelow[LData];
    end
    else
    if LData >= LTotal then
    begin
      LData := LData - LBelow[LTotal];
    end;

    FSortMap[LWrite] := LData;
    Inc(LWrite);
  end;

  FSortMap.Count := LWrite;

  { 주의: 소유 리스트라 항목 대입·축소가 해제를 부른다 — 압축하는 동안만 소유를 내려 두고
    지울 행은 직접 해제한다. }
  FRows.OwnsObjects := False;
  try
    LWrite := 0;
    for var I := 0 to LTotal - 1 do
    begin
      if LDeleted[I] then
      begin
        FRows[I].Free;
        FRows[I] := nil;
        Continue;
      end;

      FRows[LWrite] := FRows[I];
      Inc(LWrite);
    end;

    FRows.Count := LWrite;
  finally
    FRows.OwnsObjects := True;
  end;

  { 머지 — 걸친 삭제 행만큼 줄이고, 위쪽 삭제 행만큼 올린다(모두 걸치면 없앤다). }
  for var I := FMerges.Count - 1 downto 0 do
  begin
    var LM := FMerges[I];
    var LStart := System.Math.Min(System.Math.Max(LM.Row, 0), LTotal);
    var LEnd := System.Math.Min(System.Math.Max(LM.Row + LM.RowSpan, 0), LTotal);
    var LInside := 0;
    if LEnd > LStart then
    begin
      LInside := LBelow[LEnd] - LBelow[LStart];
    end;

    if (LInside > 0) and (LInside >= LM.RowSpan) then
    begin
      FMerges.Delete(I);

      Continue;
    end;

    var LAbove := LBelow[LStart];
    if (LInside = 0) and (LAbove = 0) then
    begin
      Continue;
    end;

    LM.RowSpan := LM.RowSpan - LInside;
    LM.Row := LM.Row - LAbove;
    FMerges[I] := LM;
  end;

  if FChangeTracker <> nil then
  begin
    FChangeTracker.DropRows(ARows);
  end;

  { 선택은 뷰 인덱스 기반이라 구조가 바뀌면 비운다 — DeleteRow 와 같은 이유(H4). }
  ClearSelectionAndNotify;

  if HasActiveFilters and (FUpdateCount = 0) then
  begin
    RebuildFilterMap;
  end;

  if FRow >= GetRowCount then
  begin
    FRow := GetRowCount - 1;
  end;

  if FRow < 0 then
  begin
    FRow := 0;
  end;

  if FUpdateCount = 0 then
  begin
    if UseDisplayRows then
    begin
      RebuildRows;
    end;

    UpdateScrollBars;
    Invalidate;
  end;
end;

function TCustomGrid.SelectedDataRows: TArray<Integer>;
begin
  var LViewRows := TList<Integer>.Create;
  try
    if FSelectedRows.Count > 0 then
    begin
      LViewRows.AddRange(FSelectedRows.ToArray);
    end
    else
    if FSelection.RangeCount > 0 then
    begin
      for var I := 0 to FSelection.RangeCount - 1 do
      begin
        var LRange := FSelection.Ranges[I];
        for var R := LRange.Top to LRange.Bottom do
        begin
          LViewRows.Add(R);
        end;
      end;
    end
    else
    if FRow >= 0 then
    begin
      LViewRows.Add(FRow);
    end;

    var LDataRows := TList<Integer>.Create;
    try
      for var LViewRow in LViewRows do
      begin
        var LDataRow := MapRow(LViewRow);
        if (LDataRow >= 0) and not LDataRows.Contains(LDataRow) then
        begin
          LDataRows.Add(LDataRow);
        end;
      end;

      LDataRows.Sort;
      Result := LDataRows.ToArray;
    finally
      LDataRows.Free;
    end;
  finally
    LViewRows.Free;
  end;
end;

procedure TCustomGrid.DoEnter;
begin
  inherited;
  { 포커스 테두리/선택 강조(HideSelection) 갱신 }
  Invalidate;
end;

procedure TCustomGrid.DoExit;
begin
  inherited;
  Invalidate;
end;

procedure TCustomGrid.WMGestureNotify(var AMsg: TMessage);
var
  LConfig: GESTURECONFIG;
begin
  inherited;

  if not FTouchScroll then
  begin
    Exit;
  end;

  { 주의: 이 메시지에 응답해 "무엇을 받겠다"고 알려야 팬이 온다 — 응답하지 않으면 손가락 끌기가
    마우스 드래그로 변환돼 셀 범위 선택이 되어 버린다. }
  FillChar(LConfig, SizeOf(LConfig), 0);
  LConfig.dwID := GID_PAN;
  LConfig.dwWant := GC_PAN or GC_PAN_WITH_INERTIA or
    GC_PAN_WITH_SINGLE_FINGER_VERTICALLY or GC_PAN_WITH_SINGLE_FINGER_HORIZONTALLY;
  LConfig.dwBlock := GC_PAN_WITH_GUTTER;

  SetGestureConfig(Handle, 0, 1, @LConfig, SizeOf(GESTURECONFIG));

  AMsg.Result := 0;
end;

procedure TCustomGrid.WMGesture(var AMsg: TMessage);
var
  LInfo: GESTUREINFO;
begin
  if not FTouchScroll then
  begin
    inherited;

    Exit;
  end;

  FillChar(LInfo, SizeOf(LInfo), 0);
  LInfo.cbSize := SizeOf(GESTUREINFO);

  if not GetGestureInfo(HGESTUREINFO(AMsg.LParam), LInfo) then
  begin
    inherited;

    Exit;
  end;

  try
    if LInfo.dwID <> GID_PAN then
    begin
      inherited;

      Exit;
    end;

    if (LInfo.dwFlags and GF_BEGIN) <> 0 then
    begin
      FPanActive := True;
      FPanLastX := LInfo.ptsLocation.x;
      FPanLastY := LInfo.ptsLocation.y;
      FPanRestY := 0;
    end
    else
    if FPanActive then
    begin
      { 가로는 픽셀 그대로. 손가락을 왼쪽으로 끌면 내용이 왼쪽으로 가야 하므로 반대 부호. }
      ScrollHorzTo(FScrollLeft - (LInfo.ptsLocation.x - FPanLastX));

      { 세로는 행 단위다 — 픽셀을 모았다가 한 행을 넘을 때 옮기고 나머지는 남겨 둔다. }
      Inc(FPanRestY, LInfo.ptsLocation.y - FPanLastY);

      { 현재 맨 위 행의 실제 높이를 기준 삼는다(가변 행높이 대응). ActualRowHeight 는
        행 인덱스를 받는 배열형 프로퍼티다. }
      var LRowH := System.Math.Max(1, ActualRowHeight[FTopRow]);
      var LSteps := FPanRestY div LRowH;
      if LSteps <> 0 then
      begin
        SetTopRow(FTopRow - LSteps);
        Dec(FPanRestY, LSteps * LRowH);
      end;

      FPanLastX := LInfo.ptsLocation.x;
      FPanLastY := LInfo.ptsLocation.y;
    end;

    if (LInfo.dwFlags and GF_END) <> 0 then
    begin
      FPanActive := False;
      FPanRestY := 0;
    end;

    AMsg.Result := 0;
  finally
    CloseGestureInfoHandle(HGESTUREINFO(AMsg.LParam));
  end;
end;

function TCustomGrid.DoMouseWheel(Shift: TShiftState; WheelDelta: Integer; MousePos: TPoint): Boolean;
var
  LDelta: Integer;
begin
  { 이벤트가 먼저다(OnMouseWheel, 이어서 OnMouseWheelDown·Up) — 처리했다고 하면 굴리지 않는다. }
  if inherited DoMouseWheel(Shift, WheelDelta, MousePos) then
  begin
    Exit(True);
  end;

  Result := True;
  LDelta := System.Math.IfThen(WheelDelta > 0, -3, 3);

  { 주의: 편집 중에 화면을 굴리면 편집을 먼저 확정한다. 편집기는 열 때의 자리에 떠 있어, 그대로 굴리면 다른 행
    위에 겹쳐 남의 행을 고치는 것처럼 보인다. 확정이 거절되면(검증 실패) 굴리지 않는다. }
  if FEditing then
  begin
    HideEditor(True);
    if FEditing then
    begin
      Exit;
    end;
  end;

  if ssShift in Shift then
  begin
    FScrollLeft := Max(0, Min(FScrollLeft + LDelta * 20,
      TotalColumnsWidth - (DataRight - IndicatorOffset)));
    UpdateScrollBars;
    Invalidate;
  end
  else
    SetTopRow(FTopRow + LDelta);
end;

{$REGION 'TGridMenuItem'}
constructor TGridMenuItem.Create(ACollection: TCollection);
begin
  inherited Create(ACollection);
  FEnabled := True;
  FLocations := [gmlBody];
  FTag := 0;
end;

procedure TGridMenuItem.Assign(ASource: TPersistent);
begin
  if ASource is TGridMenuItem then
  begin
    FCaption := TGridMenuItem(ASource).FCaption;
    FEnabled := TGridMenuItem(ASource).FEnabled;
    FLocations := TGridMenuItem(ASource).FLocations;
    FTag := TGridMenuItem(ASource).FTag;
    FOnClick := TGridMenuItem(ASource).FOnClick;
    Exit;
  end;

  inherited Assign(ASource);
end;

function TGridMenuItem.GetDisplayName: string;
begin
  if FCaption <> '' then
    Result := FCaption
  else
    Result := inherited GetDisplayName;
end;
{$ENDREGION}

{$REGION 'TGridMenuItems'}
function TGridMenuItems.Add: TGridMenuItem;
begin
  Result := TGridMenuItem(inherited Add);
end;

function TGridMenuItems.Add(const ACaption: string; AOnClick: TGridMenuClickEvent;
  ALocations: TGridMenuLocations): TGridMenuItem;
begin
  Result := Add;
  Result.Caption := ACaption;
  Result.OnClick := AOnClick;
  Result.Locations := ALocations;
end;

function TGridMenuItems.GetItem(AIndex: Integer): TGridMenuItem;
begin
  Result := TGridMenuItem(inherited Items[AIndex]);
end;

procedure TGridMenuItems.SetItem(AIndex: Integer; AValue: TGridMenuItem);
begin
  inherited Items[AIndex] := AValue;
end;
{$ENDREGION}

const
  // 그림 셀 비트맵 캐시의 상한(경로 수). 한 화면에 보이는 그림 칸보다 넉넉하게 잡는다.
  GRID_IMAGE_CACHE_MAX = 512;

function TCustomGrid.GetImageBitmap(const APath: string): ID2D1Bitmap;
begin
  Result := nil;
  if (APath = '') or (D2D = nil) then
    Exit;

  { 디바이스 로스/재생성 감지 → 캐시 무효화(비트맵은 렌더타깃 종속) }
  if D2D.DeviceGeneration <> FImageCacheGen then
  begin
    FImageCacheGen := D2D.DeviceGeneration;
    FImageCache.Clear;
  end;

  if FImageCache.TryGetValue(APath, Result) then
    Exit;

  { 주의: 상한 없이 쌓으면 그림이 많은 목록을 훑는 동안 지나간 그림의 GPU 비트맵을 전부 쥐고 있게 된다.
    넘치면 통째로 비운다 — 화면에 보이는 것은 이번 그리기에서 곧바로 다시 올라오므로, 보이는 칸 수보다
    넉넉한 상한이면 다시 읽는 것은 넘칠 때 한 번뿐이다. }
  if FImageCache.Count >= GRID_IMAGE_CACHE_MAX then
  begin
    FImageCache.Clear;
  end;

  { 최초 1회만 로드. 실패해도 nil 을 캐시해 반복 로드 시도 방지 }
  try
    Result := D2D.CreateBitmapFromFile(APath);
  except
    Result := nil;
  end;
  FImageCache.AddOrSetValue(APath, Result);
end;

procedure TCustomGrid.SetCellBlob(ACol, ARow: Integer; const AData: TBytes);
begin
  if (ACol < 0) or (ACol >= FColumns.Count) then
    Exit;

  { 주의: 내부 모드에서는 <b>행 객체</b>에 매단다(TRowData 의 설명 참조). 행 번호를 열쇠로 한 사전에 두면
    행을 끼우거나 지운 뒤 바이너리가 옆 행의 것이 된다. 가상 모드는 행의 정체를 앱이 쥐고 있어 사전에 둔다. }
  if FDataMode = gdmInternal then
  begin
    if (ARow < 0) or (ARow >= FRows.Count) then
      Exit;

    var LRow := TRowData(FRows[ARow]);

    { 주의: 실행 취소에 <b>바이너리도</b> 남긴다. 글자((BLOB n bytes))만 남기면 되돌린 칸이 글자는 옛것인데
      바이너리는 새것이라, 저장하면 새 바이너리가 그대로 나간다. }
    var LOldBlob: TBytes := nil;
    if ACol < Length(LRow.Blobs) then
    begin
      LOldBlob := LRow.Blobs[ACol];
    end;

    var LOldText := GetCell(ACol, ARow);
    var LNewText := '';
    if Length(AData) > 0 then
    begin
      LNewText := Format('(BLOB %d bytes)', [Length(AData)]);
    end;

    BeginUndoBatch;
    try
      if Length(AData) = 0 then
      begin
        if ACol < Length(LRow.Blobs) then
          LRow.Blobs[ACol] := nil;
      end
      else
      begin
        if Length(LRow.Blobs) <= ACol then
          SetLength(LRow.Blobs, FColumns.Count);
        LRow.Blobs[ACol] := AData;
      end;

      SetCell(ACol, ARow, LNewText);

      if FUndoEnabled and (not FUndoApplying) and (FUndoBatchDepth > 0) then
      begin
        var LEdit: TGridCellEdit;
        LEdit.Col := ACol;
        LEdit.Row := ARow;
        LEdit.OldValue := LOldText;
        LEdit.NewValue := LNewText;
        LEdit.HasBlob := True;
        LEdit.OldBlob := LOldBlob;
        LEdit.NewBlob := AData;
        FUndoBatch.Add(LEdit);
      end;
    finally
      EndUndoBatch;
    end;

    Exit;
  end;

  var LKey := TCellCoord.Create(ACol, ARow).ToKey;
  if Length(AData) = 0 then
  begin
    FCellBlobs.Remove(LKey);
    SetCell(ACol, ARow, '');
    Exit;
  end;

  FCellBlobs.AddOrSetValue(LKey, AData);
  SetCell(ACol, ARow, Format('(BLOB %d bytes)', [Length(AData)]));
end;

function TCustomGrid.GetCellBlob(ACol, ARow: Integer): TBytes;
begin
  if FDataMode = gdmInternal then
  begin
    Result := nil;
    if (ARow >= 0) and (ARow < FRows.Count) and (ACol >= 0) then
    begin
      var LRow := TRowData(FRows[ARow]);
      if ACol < Length(LRow.Blobs) then
        Result := LRow.Blobs[ACol];
    end;
    Exit;
  end;

  if not FCellBlobs.TryGetValue(TCellCoord.Create(ACol, ARow).ToKey, Result) then
    SetLength(Result, 0);
end;

function TCustomGrid.HasCellBlob(ACol, ARow: Integer): Boolean;
begin
  if FDataMode = gdmInternal then
  begin
    Exit(Length(GetCellBlob(ACol, ARow)) > 0);
  end;

  Result := FCellBlobs.ContainsKey(TCellCoord.Create(ACol, ARow).ToKey);
end;

procedure TCustomGrid.OpenBlobViewer(ACol, ADataRow: Integer);
begin
  if (ACol < 0) or (ACol >= FColumns.Count) then
    Exit;

  var LData := GetCellBlob(ACol, ADataRow);

  { 주의: 뷰어에서 고칠 수 있는지는 칸 편집과 같은 관문을 따른다 — 조회 전용 그리드·열뿐 아니라 지움 표시가 붙은
    행과 앱이 막은 칸(OnCanEdit)에서도 읽기만 한다. }
  var LReadOnly := (goReadOnly in FOptions) or FColumns[ACol].ReadOnly;
  if (not LReadOnly) and (FChangeTracker <> nil) and (FChangeTracker.GetRowState(ADataRow) = rsDeleted) then
  begin
    LReadOnly := True;
  end;

  if (not LReadOnly) and Assigned(FOnCanEdit) then
  begin
    var LCanEdit := True;
    FOnCanEdit(Self, ACol, ADataRow, LCanEdit);
    LReadOnly := not LCanEdit;
  end;

  var LTitle := FColumns[ACol].Title;
  if LTitle = '' then
    LTitle := 'BLOB';

  var LOut: TBytes;
  if ShowBlobViewer(GetParentForm(Self), LTitle, LData, LReadOnly, LOut) then
  begin
    { 텍스트 편집 확정 — 새 바이트 반영 + 변경 추적 }
    var LOld := GetCell(ACol, ADataRow);
    SetCellBlob(ACol, ADataRow, LOut);

    { 주의: 칸의 글은 「(BLOB n bytes)」 라 길이가 같으면 내용이 달라져도 그대로다. 글로 견주면 바뀐 것을 놓쳐
      저장에서 빠진다 — 바이트가 달라졌으면 글과 무관하게 변경으로 적는다. }
    if FChangeTracker <> nil then
    begin
      var LSame := Length(LOut) = Length(LData);
      if LSame and (Length(LOut) > 0) then
      begin
        LSame := CompareMem(@LOut[0], @LData[0], Length(LOut));
      end;

      if not LSame then
      begin
        FChangeTracker.TrackCellTouched(ACol, ADataRow, LOld, GetCell(ACol, ADataRow));
      end;
    end;

    DoEditCommitted(ACol, ADataRow, LOld, GetCell(ACol, ADataRow));

    Invalidate;
  end;
end;

{ Virtual extension points - base implementations }

function TCustomGrid.GetExtraTopHeight: Integer;
begin
  Result := GroupBoxHeight + FindPanelHeight;
end;

function TCustomGrid.HeightForLines(ACount: Integer): Integer;
begin
  { ContentTop 까지가 머리 부분, DataBottom 아래가 바닥 부분이다 — 옆으로 넘치면 가로 막대도 든다. }
  Result := ContentTop + ACount * Sc96(FDefaultRowHeight) + GetExtraBottomHeight + FilterPanelHeight +
    FooterAreaHeight + GetEffectiveHScrollHeight + 1;
end;

function TCustomGrid.UsualLines: Integer;
begin
  Result := 6;
end;

function TCustomGrid.FindPanelHeight: Integer;
begin
  if FShowFindPanel then
  begin
    Exit(MulDiv(FINDPANEL_H_96, FCurrentPPI, 96));
  end;

  Result := 0;
end;

function TCustomGrid.IsFindMatch(ACol, ARow: Integer): Boolean;
begin
  if FFindText = '' then
  begin
    Exit(False);
  end;

  if (ACol < 0) or (ACol >= FColumns.Count) or (ARow < 0) then
  begin
    Exit(False);
  end;

  if not FColumns[ACol].Searchable then
  begin
    Exit(False);
  end;

  { 주의: ARow 는 화면에 보이는 순서(뷰 행)다. GetCell 은 원본 데이터 행을 받으므로 반드시
    MapRow 로 옮겨야 한다 — 정렬·필터·그룹이 걸리면 두 값이 갈라져 엉뚱한 셀을 검사한다.
    그룹 헤더 행은 MapRow 가 -1 을 돌려주므로 일치가 아니다. }
  var LDataRow := MapRow(ARow);
  if LDataRow < 0 then
  begin
    Exit(False);
  end;

  { 주의: 화면에 보이는 글자로 찾는다 — 룩업 컬럼에서 사용자는 '우수'를 검색하지 코드 'A'를
    검색하지 않는다. DisplayFormat 이 걸린 컬럼도 마찬가지다. }
  Result := ContainsText(FormatDisplayValue(GetCell(ACol, LDataRow), FColumns[ACol], LDataRow),
    FFindText);
end;

function TCustomGrid.FindStep(AForward: Boolean): Boolean;
begin
  Result := False;

  if FFindText = '' then
  begin
    Exit;
  end;

  var LRows := GetRowCount;
  if (LRows <= 0) or (FColumns.Count = 0) then
  begin
    Exit;
  end;

  { 보이는 컬럼만 훑는다 — 숨긴 컬럼으로 이동하면 커서가 사라진 것처럼 보인다. }
  var LCols := TList<Integer>.Create;
  try
    for var I := 0 to FColumns.Count - 1 do
    begin
      if FColumns[I].Visible then
      begin
        LCols.Add(I);
      end;
    end;

    if LCols.Count = 0 then
    begin
      Exit;
    end;

    { 현재 위치를 (행, 보이는컬럼순번) 선형 좌표로 바꿔 한 칸씩 옮긴다. }
    var LColPos := LCols.IndexOf(FCol);
    if LColPos < 0 then
    begin
      LColPos := 0;
    end;

    var LTotal := LRows * LCols.Count;
    var LStart := FRow * LCols.Count + LColPos;

    for var LStep := 1 to LTotal do
    begin
      var LPos: Integer;
      if AForward then
      begin
        LPos := (LStart + LStep) mod LTotal;
      end
      else
      begin
        LPos := ((LStart - LStep) mod LTotal + LTotal) mod LTotal;
      end;

      var LRow := LPos div LCols.Count;
      var LCol := LCols[LPos mod LCols.Count];

      if IsFindMatch(LCol, LRow) then
      begin
        SetCol(LCol);
        SetRow(LRow);
        MakeCellVisible(LCol, LRow);
        UpdateFindMatchInfo;
        Invalidate;

        Exit(True);
      end;
    end;
  finally
    LCols.Free;
  end;
end;

function TCustomGrid.FindNext: Boolean;
begin
  Result := FindStep(True);
end;

function TCustomGrid.FindPrevious: Boolean;
begin
  Result := FindStep(False);
end;

procedure TCustomGrid.UpdateFindMatchInfo;
begin
  FFindMatchInfo := '';
  if FFindText = '' then
  begin
    Exit;
  end;

  { 주의: 전수 집계에 상한을 둔다 — 가상 모드나 수십만 행에서 매 입력마다 전부 세면
    타이핑이 끊긴다. 상한을 넘으면 '999+' 로 알린다. }
  const LMaxScan = 20000;

  var LCount := 0;
  var LCurrent := 0;
  var LScanned := 0;
  var LRows := GetRowCount;

  for var LRow := 0 to LRows - 1 do
  begin
    for var LCol := 0 to FColumns.Count - 1 do
    begin
      if not FColumns[LCol].Visible then
      begin
        Continue;
      end;

      Inc(LScanned);
      if LScanned > LMaxScan then
      begin
        Break;
      end;

      if IsFindMatch(LCol, LRow) then
      begin
        Inc(LCount);
        if (LRow = FRow) and (LCol = FCol) then
        begin
          LCurrent := LCount;
        end;
      end;
    end;

    if LScanned > LMaxScan then
    begin
      Break;
    end;
  end;

  if LScanned > LMaxScan then
  begin
    FFindMatchInfo := Format('%d+', [LCount]);

    Exit;
  end;

  if LCount = 0 then
  begin
    FFindMatchInfo := SLangDef('grid.find.nomatch', 'No match');

    Exit;
  end;

  FFindMatchInfo := Format('%d / %d', [LCurrent, LCount]);
end;

function TCustomGrid.FilterRowHeight: Integer;
begin
  if FShowFilterRow and FShowHeader then
  begin
    Exit(MulDiv(FILTERROW_H_96, FCurrentPPI, 96));
  end;

  Result := 0;
end;

function TCustomGrid.FilterPanelHeight: Integer;
begin
  { 조건이 없으면 자리를 차지하지 않는다 — 빈 띠가 늘 떠 있으면 눈에 거슬린다. }
  if FShowFilterPanel and (FilterSummary <> '') then
  begin
    Exit(MulDiv(FILTERPANEL_H_96, FCurrentPPI, 96));
  end;

  Result := 0;
end;


function TCustomGrid.CellHighlightText(ACol: Integer): string;
begin
  { 찾기가 우선 — 지금 찾고 있는 것이 눈에 먼저 들어와야 한다. }
  if FFindText <> '' then
  begin
    Exit(FFindText);
  end;

  Result := '';

  if not FShowFilterRow or not Assigned(FFilterExprs) then
  begin
    Exit;
  end;

  if (ACol < 0) or (ACol >= FColumns.Count) then
  begin
    Exit;
  end;

  var LExpr := '';
  if not FFilterExprs.TryGetValue(ACol, LExpr) then
  begin
    Exit;
  end;

  LExpr := Trim(LExpr);
  if LExpr = '' then
  begin
    Exit;
  end;

  { 숫자·날짜는 값을 견주는 것이라 셀 안에 강조할 글자가 없다. }
  if FColumns[ACol].ColumnType in [ctNumber, ctDate] then
  begin
    Exit;
  end;

  { 연산자로 시작하는 조건도 마찬가지 — '=영업' 의 '영업' 만 강조하면 완전일치라는
    뜻이 흐려지고, '<>' 는 오히려 일치하지 않는 것을 찾는 조건이다. }
  for var LOp in TArray<string>.Create('>=', '<=', '<>', '>', '<', '=') do
  begin
    if LExpr.StartsWith(LOp) then
    begin
      Exit;
    end;
  end;

  Result := LExpr;
end;

function TCustomGrid.FilterSummary: string;
begin
  Result := '';

  if Assigned(FFilterExprs) then
  begin
    for var LPair in FFilterExprs do
    begin
      if Trim(LPair.Value) = '' then
      begin
        Continue;
      end;

      if (LPair.Key < 0) or (LPair.Key >= FColumns.Count) then
      begin
        Continue;
      end;

      if Result <> '' then
      begin
        Result := Result + '  AND  ';
      end;

      Result := Result + Format('%s %s', [FColumns[LPair.Key].Title, Trim(LPair.Value)]);
    end;
  end;

  { 주의: 빌더 트리 요약도 넣는다 — 여기가 비면 FilterPanelHeight 가 0 이라 요약 패널 자체가
    안 뜬다. 행이 사라졌는데 이유도 되돌릴 버튼도 화면에 없게 된다.
    문구는 다이얼로그 트리와 같은 함수(DescribeFilterTree)로 만든다. }
  var LTree := DescribeFilterTree(FFilterTree,
    function(ACol: Integer): string
    begin
      Result := FilterColumnName(ACol);
    end);

  if LTree = '' then
  begin
    Exit;
  end;

  if Result <> '' then
  begin
    Result := Result + '  AND  ';
  end;

  Result := Result + LTree;
end;

procedure TCustomGrid.AddColumnChooserMenu(AMenu: TObject);
begin
  var LMenu := AMenu as TPopupMenu;
  if not Assigned(LMenu) or (FColumns.Count = 0) then
  begin
    Exit;
  end;

  var LSub := LMenu.AddSubmenu(SLangDef('grid.menu.columns', '열 선택'));

  for var I := 0 to FColumns.Count - 1 do
  begin
    var LCol := FColumns[I];
    var LCaption := LCol.Title;
    if LCaption = '' then
    begin
      LCaption := Format('#%d', [I]);
    end;

    { 주의: 클로저가 캡처하는 것은 팩토리 파라미터(LCol)뿐이다 — 루프 변수(I)를 직접
      캡처하면 반복마다 같은 슬롯을 공유해 마지막 컬럼만 토글된다. }
    var LItem := LSub.AddItem(LCaption, MakeColumnToggleProc(LCol));
    LItem.Checked := LCol.Visible;
  end;
end;

function TFooterFunctionHelper.ToString: string;
begin
  case Self of
    ffCount:
      Result := 'CNT';
    ffSum:
      Result := 'SUM';
    ffAverage:
      Result := 'AVG';
    ffMax:
      Result := 'MAX';
    ffMin:
      Result := 'MIN';
  else
    { ffNone }
    Result := '';
  end;
end;

procedure TCustomGrid.SetShowNewItemRow(AValue: Boolean);
begin
  if FShowNewItemRow <> AValue then
  begin
    FShowNewItemRow := AValue;
    UpdateMetrics;
    Invalidate;
  end;
end;

procedure TCustomGrid.SetShowFooterFunction(AValue: Boolean);
begin
  if FShowFooterFunction <> AValue then
  begin
    FShowFooterFunction := AValue;
    Invalidate;
  end;
end;

procedure TCustomGrid.SetShowFilterRow(AValue: Boolean);
begin
  if FShowFilterRow = AValue then
  begin
    Exit;
  end;

  FShowFilterRow := AValue;

  if not FShowFilterRow then
  begin
    EndFilterEdit(False);
    FFilterExprs.Clear;
    ApplyFilters;
  end;

  FPaintCacheValid := False;
  UpdateMetrics;
  Invalidate;
end;

procedure TCustomGrid.SetShowFilterPanel(AValue: Boolean);
begin
  if FShowFilterPanel = AValue then
  begin
    Exit;
  end;

  FShowFilterPanel := AValue;
  FPaintCacheValid := False;
  UpdateMetrics;
  Invalidate;
end;

procedure TCustomGrid.PaintFilterRow;
begin
  var LH := FilterRowHeight;
  if LH <= 0 then
  begin
    Exit;
  end;

  var LD := D2D;
  if LD = nil then
  begin
    Exit;
  end;

  var LTop := GetExtraTopHeight + HeaderTotalHeight;

  LD.FillRect(Rect(0, LTop, ClientWidth, LTop + LH), FColors.NavBarBg);
  LD.DrawHLine(0, ClientWidth, LTop + LH - 1, FColors.HeaderLine);

  { 컬럼 칸 — 헤더와 같은 x 레이아웃(고정/비고정·스크롤). }
  var LPad := MulDiv(4, FCurrentPPI, 96);
  var LX := IndicatorOffset - FScrollLeft;
  var LFixedRight := IndicatorOffset + FixedColsWidth;

  for var I := 0 to FColumns.Count - 1 do
  begin
    var LCol := FColumns[I];
    if not LCol.Visible then
    begin
      Continue;
    end;

    var LW := Sc96(LCol.Width);
    var LCellX := LX;
    if IsFixedCol(I) then
    begin
      LCellX := LX + FScrollLeft;
    end;

    if (LCellX + LW > IndicatorOffset) and (LCellX < ClientWidth) then
    begin
      var LRect := Rect(LCellX, LTop, LCellX + LW, LTop + LH - 1);

      { 고정 컬럼 영역을 침범하지 않도록 클립 }
      if not IsFixedCol(I) and (LRect.Left < LFixedRight) then
      begin
        LRect.Left := LFixedRight;
      end;

      if LRect.Right > LRect.Left then
      begin
        LD.DrawVLine(LRect.Right - 1, LTop, LTop + LH - 1, FColors.HeaderLine);

        var LExpr := '';
        if Assigned(FFilterExprs) then
        begin
          FFilterExprs.TryGetValue(I, LExpr);
        end;

        if not LCol.Filterable then
        begin
          { 필터를 걸 수 없는 컬럼은 칸을 비워 둔다(입력 가능한 것처럼 보이지 않게). }
          Continue;
        end;

        if LExpr <> '' then
        begin
          LD.DrawTextRect(Rect(LRect.Left + LPad, LRect.Top, LRect.Right - LPad, LRect.Bottom),
            LExpr, LCol.Alignment, FColors.NavBarText);
        end
        else
        begin
          LD.DrawTextRect(Rect(LRect.Left + LPad, LRect.Top, LRect.Right - LPad, LRect.Bottom),
            SLangDef('grid.filterrow.hint', '...'), taLeftJustify, FColors.HintFont);
        end;
      end;
    end;

    Inc(LX, LW);
  end;
end;

procedure TCustomGrid.PaintFilterPanel;
begin
  var LH := FilterPanelHeight;
  if LH <= 0 then
  begin
    { 주의: 패널이 사라졌으면 '지우기' 자리도 지운다 — 남겨 두면 그 띠(데이터 하단)를 클릭할 때
      MouseDown 이 삼켜 행 선택이 안 된다. }
    FFilterPanelClearRect := TRect.Empty;

    Exit;
  end;

  var LD := D2D;
  if LD = nil then
  begin
    Exit;
  end;

  var LTop := ClientHeight - GetExtraBottomHeight - LH;

  LD.FillRect(Rect(0, LTop, ClientWidth, LTop + LH), FColors.NavBarBg);
  LD.DrawHLine(0, ClientWidth, LTop, FColors.HeaderLine);

  var LPad := MulDiv(8, FCurrentPPI, 96);
  var LClearText := SLangDef('grid.filterpanel.clear', 'Clear');
  var LClearW := LD.TextWidth(LClearText) + LPad * 2;

  FFilterPanelClearRect := Rect(ClientWidth - LPad - LClearW, LTop + Sc96(PAD_XS_96),
    ClientWidth - LPad, LTop + LH - Sc96(PAD_XS_96));
  LD.DrawTextRect(FFilterPanelClearRect, LClearText, taCenter, FColors.Selection);

  LD.DrawTextRect(Rect(LPad, LTop, FFilterPanelClearRect.Left - LPad, LTop + LH),
    FilterSummary, taLeftJustify, FColors.NavBarText);
end;

procedure TCustomGrid.BeginFilterEdit(ACol: Integer);
begin
  if (ACol < 0) or (ACol >= FColumns.Count) or not FColumns[ACol].Filterable then
  begin
    Exit;
  end;

  if not Assigned(FFilterEdit) then
  begin
    var LEdit := TEdit.Create(Self);
    LEdit.Parent := Self;      { Parent 먼저 — 핸들 확보 }
    LEdit.Standalone := False; { 셀 안에 들어가는 입력란 — 테두리 없이 좁은 패딩 }
    { 주의: 클리어(×) 버튼은 남긴다 — 셀 편집기와 달리 필터 칸에서는 "조건을 지운다" 가
      잦은 동작이라, 글자를 지우는 것보다 한 번에 비우는 편이 빠르다.
      누르면 OnChange 가 돌아 필터도 곧바로 풀린다. }
    LEdit.ShowClearButton := True;
    { 주의: 조건은 <b>치는 즉시</b> 반영한다. Enter 를 기다리면 안 된다 —
      한글은 조합 중 Enter 를 IME 가 확정에 써 버려 OnKeyDown 까지 오지 않는다.
      사용자에게는 "값을 넣었는데 아무 일도 안 일어나는" 상태로 보인다.
      OnCompositionChange 도 함께 걸어 조합 중인 글자까지 즉시 반영한다. }
    LEdit.OnChange := FilterEditChanged;
    LEdit.OnCompositionChange := FilterEditChanged;
    LEdit.OnKeyDown := FilterEditKeyDown;
    { 주의: 포커스를 잃을 때도 확정한다 — Enter 를 눌러야만 반영되면, 조건을 치고 그리드를
      클릭한 사용자에게는 "필터가 동작하지 않는다" 로 보인다. }
    LEdit.OnExit := FilterEditExit;
    FFilterEdit := LEdit;
  end;

  FFilterEditCol := ACol;

  var LExpr := '';
  if Assigned(FFilterExprs) then
  begin
    FFilterExprs.TryGetValue(ACol, LExpr);
  end;

  { 칸 위치 계산 — PaintFilterRow 와 같은 x 규칙. }
  var LTop := GetExtraTopHeight + HeaderTotalHeight;
  var LX := IndicatorOffset - FScrollLeft;
  for var I := 0 to ACol - 1 do
  begin
    if FColumns[I].Visible then
    begin
      Inc(LX, Sc96(FColumns[I].Width));
    end;
  end;

  if IsFixedCol(ACol) then
  begin
    LX := LX + FScrollLeft;
  end;

  var LEditCtl := TEdit(FFilterEdit);
  LEditCtl.Text := LExpr;
  LEditCtl.SetBounds(LX, LTop, Sc96(FColumns[ACol].Width), FilterRowHeight - 1);
  LEditCtl.Visible := True;
  if LEditCtl.CanFocus then
  begin
    LEditCtl.SetFocus;
    LEditCtl.SelectAll;
  end;
end;

procedure TCustomGrid.EndFilterEdit(AAccept: Boolean);
begin
  if not Assigned(FFilterEdit) or not TEdit(FFilterEdit).Visible then
  begin
    Exit;
  end;

  { 주의: 조합 중인 글자까지 읽는다 — 한글을 치고 Enter 를 누르면 IME 가 그 Enter 로 조합을
    확정하는데, Text 만 보면 확정 직전 값이라 마지막 글자가 빠진다. }
  var LText := Trim(TEdit(FFilterEdit).TextWithComposition);
  var LCol := FFilterEditCol;

  TLog.Instance.Debug(SRes(@SGridFilterCommitFormat, [LCol, BoolToStr(AAccept, True), LText]), 'GRID');

  TEdit(FFilterEdit).Visible := False;
  FFilterEditCol := -1;

  if not AAccept then
  begin
    Invalidate;

    Exit;
  end;

  if LText = '' then
  begin
    FFilterExprs.Remove(LCol);
  end
  else
  begin
    FFilterExprs.AddOrSetValue(LCol, LText);
  end;

  ApplyFilters;
  Invalidate;
end;

procedure TCustomGrid.FilterEditKeyDown(ASender: TObject; var AKey: Word; AShift: TShiftState);
begin
  case AKey of
    VK_RETURN:
      begin
        EndFilterEdit(True);
        AKey := 0;
      end;

    VK_ESCAPE:
      begin
        EndFilterEdit(False);
        AKey := 0;
      end;
  end;
end;

procedure TCustomGrid.FilterEditChanged(ASender: TObject);
begin
  if not Assigned(FFilterEdit) or (FFilterEditCol < 0) then
  begin
    Exit;
  end;

  { 조합 중인 글자까지 읽는다 — '영'만 쳤을 때도 바로 걸러져야 한다. }
  var LText := Trim(TEdit(FFilterEdit).TextWithComposition);

  var LOld := '';
  FFilterExprs.TryGetValue(FFilterEditCol, LOld);
  if LOld = LText then
  begin
    Exit;
  end;

  if LText = '' then
  begin
    FFilterExprs.Remove(FFilterEditCol);
  end
  else
  begin
    FFilterExprs.AddOrSetValue(FFilterEditCol, LText);
  end;

  TLog.Instance.Debug(SRes(@SGridFilterInputFormat, [FFilterEditCol, LText]), 'GRID');

  { 주의: 입력란은 닫지 않는다 — 계속 타이핑하는 중이다. }
  ApplyFilters;
end;

procedure TCustomGrid.FilterEditExit(ASender: TObject);
begin
  EndFilterEdit(True);
end;

procedure TCustomGrid.CMGridFilterEdit(var AMsg: TMessage);
begin
  BeginFilterEdit(AMsg.WParam);
end;

procedure TCustomGrid.PaintFindPanel;
begin
  var LH := FindPanelHeight;
  if LH <= 0 then
  begin
    Exit;
  end;

  var LD := D2D;
  if LD = nil then
  begin
    Exit;
  end;

  var LTop := GroupBoxHeight;   { 그룹박스 아래에 붙는다 }

  LD.FillRect(Rect(0, LTop, ClientWidth, LTop + LH), FColors.NavBarBg);
  LD.DrawHLine(0, ClientWidth, LTop + LH - 1, FColors.HeaderLine);

  var LPad := MulDiv(8, FCurrentPPI, 96);
  var LCloseW := MulDiv(16, FCurrentPPI, 96);

  { 닫기(×) — 우측 끝 }
  FFindCloseRect := Rect(ClientWidth - LPad - LCloseW, LTop + (LH - LCloseW) div 2,
    ClientWidth - LPad, LTop + (LH + LCloseW) div 2);

  if FFindCloseHover then
  begin
    LD.FillRect(FFindCloseRect, FColors.Selection, 0.35);
  end;

  LD.DrawClose((FFindCloseRect.Left + FFindCloseRect.Right) div 2,
    (FFindCloseRect.Top + FFindCloseRect.Bottom) div 2,
    LCloseW div 2, FColors.NavBarText);

  { 일치 개수 — 닫기 버튼 왼쪽 }
  if FFindMatchInfo <> '' then
  begin
    var LInfoW := LD.TextWidth(FFindMatchInfo) + LPad;
    var LInfoRect := Rect(FFindCloseRect.Left - LPad - LInfoW, LTop,
      FFindCloseRect.Left - LPad, LTop + LH);
    LD.DrawTextRect(LInfoRect, FFindMatchInfo, taRightJustify, FColors.NavBarText);
  end;
end;

procedure TCustomGrid.UpdateFindEditBounds;
begin
  if not FShowFindPanel then
  begin
    if Assigned(FFindEdit) then
    begin
      TEdit(FFindEdit).Visible := False;
    end;

    Exit;
  end;

  if not Assigned(FFindEdit) then
  begin
    { 주의: 입력란은 직접 그리지 않고 TEdit 을 얹는다 — IME(한글 조합)·선택·클립보드를
      직접 만들면 그리드가 편집기 하나를 더 갖는 셈이 된다. }
    var LEdit := TEdit.Create(Self);
    LEdit.Parent := Self;      { 주의: Parent 를 먼저 — 핸들이 있어야 SetBounds/SetFocus 가 산다 }
    LEdit.TextHint := SLangDef('grid.find.hint', 'Find...');
    LEdit.OnChange := FindEditChanged;
    { 주의: 한글은 조합이 끝나야 OnChange 가 온다 — 조합 중에도 찾아 주려면 이 이벤트가 필요하다.
      '김'을 치는 동안 아무 반응이 없으면 증분 검색이 아니다. }
    LEdit.OnCompositionChange := FindEditChanged;
    LEdit.OnKeyDown := FindEditKeyDown;
    FFindEdit := LEdit;
  end;

  var LH := FindPanelHeight;
  var LPad := MulDiv(8, FCurrentPPI, 96);
  var LEditH := MulDiv(22, FCurrentPPI, 96);
  var LEditW := MulDiv(220, FCurrentPPI, 96);
  var LTop := GroupBoxHeight + (LH - LEditH) div 2;

  TEdit(FFindEdit).SetBounds(LPad, LTop, LEditW, LEditH);
  TEdit(FFindEdit).Visible := True;
end;

procedure TCustomGrid.SetRowPreviewHeight(AValue: Integer);
begin
  if AValue < 0 then
  begin
    AValue := 0;
  end;

  if FRowPreviewHeight = AValue then
  begin
    Exit;
  end;

  FRowPreviewHeight := AValue;

  { 행 높이가 달라졌다 — 스크롤 범위까지 다시 잡아야 마지막 행이 잘리지 않는다. }
  UpdateScrollBars;
  Invalidate;
end;

procedure TCustomGrid.SetShowFindPanel(AValue: Boolean);
begin
  if FShowFindPanel = AValue then
  begin
    Exit;
  end;

  FShowFindPanel := AValue;

  if not FShowFindPanel then
  begin
    { 닫을 때는 강조도 함께 걷는다 — 패널이 사라졌는데 노란 셀이 남으면 지울 방법이 없다. }
    FFindText := '';
    FFindMatchInfo := '';
  end;

  FPaintCacheValid := False;
  UpdateFindEditBounds;
  UpdateMetrics;
  Invalidate;
end;

procedure TCustomGrid.SetFindText(const AValue: string);
begin
  if FFindText = AValue then
  begin
    Exit;
  end;

  FFindText := AValue;

  { 증분 검색 — 입력 즉시 첫 일치로 옮긴다. 이미 보고 있는 셀이 일치하면 그대로 둔다
    (한 글자 칠 때마다 화면이 튀지 않게). }
  if (FFindText <> '') and not IsFindMatch(FCol, FRow) then
  begin
    FindStep(True);
  end;

  UpdateFindMatchInfo;
  Invalidate;
end;

procedure TCustomGrid.FindEditChanged(ASender: TObject);
begin
  if Assigned(FFindEdit) then
  begin
    { 주의: TextWithComposition — 조합 중인 글자까지 포함한다. Text 만 읽으면 한글을 다 치고
      확정하기 전까지 검색어가 비어 있다. }
    SetFindText(TEdit(FFindEdit).TextWithComposition);
  end;
end;

procedure TCustomGrid.FindEditKeyDown(ASender: TObject; var AKey: Word; AShift: TShiftState);
begin
  case AKey of
    VK_RETURN:
      begin
        if ssShift in AShift then
        begin
          FindPrevious;
        end
        else
        begin
          FindNext;
        end;

        AKey := 0;
      end;

    VK_F3:
      begin
        if ssShift in AShift then
        begin
          FindPrevious;
        end
        else
        begin
          FindNext;
        end;

        AKey := 0;
      end;

    VK_ESCAPE:
      begin
        HideFind;
        AKey := 0;
      end;
  end;
end;

procedure TCustomGrid.ShowFind;
begin
  ShowFindPanel := True;

  if Assigned(FFindEdit) and TEdit(FFindEdit).CanFocus then
  begin
    TEdit(FFindEdit).SetFocus;
    TEdit(FFindEdit).SelectAll;
  end;
end;

procedure TCustomGrid.HideFind;
begin
  ShowFindPanel := False;

  if CanFocus then
  begin
    SetFocus;
  end;
end;

function TCustomGrid.GetExtraBottomHeight: Integer;
begin
  Result := 0;
end;

function TCustomGrid.Sc96(AValue: Integer): Integer;
begin
  Result := MulDiv(AValue, FCurrentPPI, 96);
end;

function TCustomGrid.ColResizeEdgeAt(X, Y: Integer): Integer;
begin
  Result := -1;
  if not (goColResize in FOptions) then
  begin
    Exit;
  end;

  for var LSlot in CellSlots do
  begin
    var LEdge := SlotScreenX(LSlot) + LSlot.Width;
    if Abs(X - LEdge) > ResizeHitZone then
    begin
      Continue;
    end;

    var LHR := HeaderColRect(LSlot.Col);
    if LHR.IsEmpty or (Y < LHR.Top) or (Y >= LHR.Bottom) then
    begin
      Continue;
    end;

    Exit(LSlot.Col);
  end;
end;

procedure TCustomGrid.CMDesignHitTest(var AMsg: TCMDesignHitTest);
begin
  { 끄는 중(열 폭·열 순서)에는 계속 받는다 — 놓기(MouseUp)까지 그리드가 받아야 끝난다.
    열 경계는 단추를 누르지 않아도 받아 크기 조절 커서를 보인다. }
  if FResizing or (FDraggingCol >= 0) or (ColResizeEdgeAt(AMsg.XPos, AMsg.YPos) >= 0) then
  begin
    AMsg.Result := 1;
    Exit;
  end;

  { 열 머리글 — 고르기·끌기(DesignItemAt). }
  inherited;
end;

function TCustomGrid.DesignItemAt(AX, AY: Integer): TPersistent;
begin
  Result := nil;

  if IsBandAreaPos(AX, AY) then
  begin
    Exit;
  end;

  var LCol := HeaderColAtPos(AX, AY);
  if (LCol >= 0) and (LCol < FColumns.Count) then
  begin
    Result := FColumns[LCol];
  end;
end;

function TCustomGrid.DesignOwnsMouse: Boolean;
begin
  Result := True;
end;

function TCustomGrid.ResizeHitZone: Integer;
begin
  Result := Sc96(RESIZE_HIT_ZONE_96);
end;

function TCustomGrid.SortBtnW: Integer;
begin
  Result := Sc96(SORT_BTN_W_96);
end;

function TCustomGrid.FilterBtnW: Integer;
begin
  Result := Sc96(FILTER_BTN_W_96);
end;

function TCustomGrid.HasFilterBtn(AColIndex: Integer): Boolean;
begin
  Result := (goFiltering in FOptions) and (AColIndex >= 0) and (AColIndex < FColumns.Count) and
    FColumns[AColIndex].Filterable;
end;

function TCustomGrid.SortBtnShift(AColIndex: Integer): Integer;
begin
  Result := 0;
  if HasFilterBtn(AColIndex) then
  begin
    Result := FilterBtnW;
  end;
end;

function TCustomGrid.ScaledAutoFitPadding: Integer;
begin
  Result := Sc96(FAutoFitPadding);
end;

function TCustomGrid.GroupBoxHeight: Integer;
begin
  { 주의: CanGroup 을 함께 본다 — 못 하는 일에 자리를 내주면 사용자가 끌어다 놓고 기다린다. }
  if FShowGroupByBox and CanGroup then
    Result := Sc96(GROUPBOX_H_96)
  else
    Result := 0;
end;

procedure TCustomGrid.SetShowGroupByBox(AValue: Boolean);
begin
  if FShowGroupByBox = AValue then
    Exit;

  FShowGroupByBox := AValue;
  FPaintCacheValid := False;
  FCachedIndicatorOffset := 0;
  UpdateMetrics;        { ContentTop 변경 → FVisibleRowCount 재계산(SetShowHeader/Footer 패턴) }
  UpdateScrollBars;
  Invalidate;
end;

procedure TCustomGrid.SetShowGroupSummaries(AValue: Boolean);
begin
  if FShowGroupSummaries = AValue then
    Exit;

  FShowGroupSummaries := AValue;
  { False→True 전환 시 FGroupAggCache 가 비어 있으므로 재빌드해야 요약이 표시된다 }
  if IsGrouped then
    RebuildRows;

  Invalidate;
end;

function TCustomGrid.GroupBoxChipHit(AX, AY: Integer; out AChipIndex: Integer;
  out AIsClose: Boolean): Boolean;
begin
  Result := False;
  AChipIndex := -1;
  AIsClose := False;

  { × 버튼 우선 판정 (칩 body보다 작은 영역) }
  for var I := 0 to High(FGroupChipCloseRects) do
  begin
    if PtInRect(FGroupChipCloseRects[I], Point(AX, AY)) then
    begin
      AChipIndex := I;
      AIsClose := True;
      Result := True;
      Exit;
    end;
  end;

  { 칩 body 판정 }
  for var I := 0 to High(FGroupChipRects) do
  begin
    if PtInRect(FGroupChipRects[I], Point(AX, AY)) then
    begin
      AChipIndex := I;
      AIsClose := False;
      Result := True;
      Exit;
    end;
  end;
end;

procedure TCustomGrid.PaintGroupByBox;
begin
  var LH := GroupBoxHeight;
  if LH <= 0 then
    Exit;

  var LD := D2D;
  if LD = nil then
    Exit;

  { 밴드 배경 }
  LD.FillRect(Rect(0, 0, ClientWidth, LH), FColors.NavBarBg);
  { 하단 경계선 }
  LD.DrawHLine(0, ClientWidth, LH - 1, FColors.HeaderLine);

  SetLength(FGroupChipRects, 0);
  SetLength(FGroupChipCloseRects, 0);
  FGroupByCloseRect := Rect(0, 0, 0, 0);

  if FGroupColumns.Count = 0 then
  begin
    var LPH := MulDiv(8, FCurrentPPI, 96);
    var LPlaceholderRect := Rect(LPH, 0, ClientWidth - LPH, LH);
    LD.DrawTextRect(LPlaceholderRect,
      SLangDef('grid.group.dropzone', '이 곳에 열 머리글을 끌어다 놓으면 그 열로 묶습니다'),
      taLeftJustify, FColors.NavBarText, 0.45);
    Exit;
  end;

  var LPadX := MulDiv(CHIP_PAD_X_96, FCurrentPPI, 96);
  var LCloseW := MulDiv(CHIP_CLOSE_W_96, FCurrentPPI, 96);
  var LArrowW := MulDiv(CHIP_ARROW_W_96, FCurrentPPI, 96);
  var LRadius := MulDiv(CHIP_RADIUS_96, FCurrentPPI, 96);
  var LChipMarginV := MulDiv(5, FCurrentPPI, 96);
  var LChipH := LH - LChipMarginV * 2;
  var LChipTop := LChipMarginV;
  var LGapBetween := MulDiv(16, FCurrentPPI, 96);   { 칩 사이 간격 — 연결자 '>' 가 들어갈 폭 확보 }

  SetLength(FGroupChipRects, FGroupColumns.Count);
  SetLength(FGroupChipCloseRects, FGroupColumns.Count);

  var LX := MulDiv(8, FCurrentPPI, 96);
  for var I := 0 to FGroupColumns.Count - 1 do
  begin
    var LColIdx := FGroupColumns[I];
    var LTitle := '';
    if (LColIdx >= 0) and (LColIdx < FColumns.Count) then
      LTitle := FColumns[LColIdx].Title;

    { 칩 폭 = 좌패딩 + 텍스트 + 화살표 + × + 우패딩 }
    var LTextW := LD.TextWidth(LTitle);
    var LChipW := LPadX + LTextW + LArrowW + LCloseW + LPadX;
    var LChipRect := Rect(LX, LChipTop, LX + LChipW, LChipTop + LChipH);
    FGroupChipRects[I] := LChipRect;

    { 칩 배경 (Selection 색 반투명) }
    LD.FillRoundRect(LChipRect, LRadius, FColors.Selection, 0.3);

    { 제목 텍스트 }
    var LTitleRect := Rect(LChipRect.Left + LPadX, LChipRect.Top,
      LChipRect.Right - LArrowW - LCloseW, LChipRect.Bottom);
    LD.DrawTextRect(LTitleRect, LTitle, taLeftJustify, FColors.NavBarText, 1.0, 0, False);

    { 정렬 화살표 }
    var LSortOrder := soNone;
    if (LColIdx >= 0) and (LColIdx < FColumns.Count) then
      LSortOrder := FColumns[LColIdx].FSortOrder;

    if LSortOrder <> soNone then
    begin
      var LArrowAreaLeft := LChipRect.Right - LArrowW - LCloseW;
      var LArrowX := LArrowAreaLeft + (LArrowW - 8) div 2;
      var LArrowY := (LChipRect.Top + LChipRect.Bottom) div 2;
      PaintSortIndicator(LArrowX, LArrowY, LSortOrder);
    end;

    { × 버튼 — 중심에 두 대각선으로 렌더 }
    var LCloseRect := Rect(LChipRect.Right - LCloseW, LChipRect.Top,
      LChipRect.Right, LChipRect.Bottom);
    FGroupChipCloseRects[I] := LCloseRect;
    var LChipXCX := (LCloseRect.Left + LCloseRect.Right) div 2;
    var LChipXCY := (LCloseRect.Top + LCloseRect.Bottom) div 2;
    LD.DrawClose(LChipXCX, LChipXCY, MulDiv(6, FCurrentPPI, 96), FColors.NavBarText, 0.85, STROKE_THIN);

    LX := LX + LChipW + LGapBetween;

    { 연결자 > }
    if I < FGroupColumns.Count - 1 then
    begin
      var LSepRect := Rect(LX - LGapBetween, 0, LX, LH);
      LD.DrawTextRect(LSepRect, '>', taCenter, FColors.NavBarText, 0.55, 0, False);
    end;
  end;

  { 밴드 우측 닫기 버튼(전체 그룹 해제) — 옵션, 호버 강조 }
  if FShowGroupByBoxClose then
  begin
    var LMargin := MulDiv(8, FCurrentPPI, 96);
    var LBtnSz := LH - MulDiv(10, FCurrentPPI, 96);
    if LBtnSz < MulDiv(14, FCurrentPPI, 96) then
      LBtnSz := MulDiv(14, FCurrentPPI, 96);

    var LBtnTop := (LH - LBtnSz) div 2;
    var LBtnRect := Rect(ClientWidth - LMargin - LBtnSz, LBtnTop,
      ClientWidth - LMargin, LBtnTop + LBtnSz);
    FGroupByCloseRect := LBtnRect;

    var LCCX := (LBtnRect.Left + LBtnRect.Right) div 2;
    var LCCY := (LBtnRect.Top + LBtnRect.Bottom) div 2;
    if FGroupByCloseHover then
      LD.FillCircle(LCCX, LCCY, LBtnSz div 2, FColors.Selection, 0.5);

    { × 마크 — 원 중심에 정확히 맞춰 캔버스 헬퍼로 렌더 }
    LD.DrawClose(LCCX, LCCY, MulDiv(6, FCurrentPPI, 96), FColors.NavBarText, 0.9, STROKE_THIN);
  end;
end;

procedure TCustomGrid.DoPaintExtraTop;
begin
  { 기본 구현 없음 }
end;

procedure TCustomGrid.DoPaintExtraBottom;
begin
  { 기본 구현 없음 }
end;

function TCustomGrid.SelectionCoversWholeRow: Boolean;
begin
  { 그리드의 기본은 행 전체 강조 — 기존 동작 유지(회귀 0). }
  Result := True;
end;

function TCustomGrid.SelectionCoversColumn(ACol: Integer): Boolean;
begin
  Result := True;
end;

function TCustomGrid.DoExtraMouseDown(AButton: TMouseButton; AShift: TShiftState;
  AX, AY: Integer): Boolean;
begin
  Result := False;
end;

function TCustomGrid.DoExtraMouseMove(AShift: TShiftState; AX, AY: Integer): Boolean;
begin
  Result := False;
end;

procedure TCustomGrid.DoExtraMouseUp(AButton: TMouseButton; AShift: TShiftState;
  AX, AY: Integer);
begin
  { 기본 구현 없음 }
end;

procedure TCustomGrid.DoHeaderContextMenu(ACol: Integer; const AScreenPt: TPoint);
begin
  ShowGridContextMenu(gmlHeader, ACol, -1, AScreenPt);
end;

procedure TCustomGrid.DoDataContextMenu(ARow: Integer; const AScreenPt: TPoint);
begin
  var LDataRow := -1;
  if (ARow >= 0) and (not (IsGrouped and IsGroupRow(ARow))) then
    LDataRow := MapRow(ARow);

  ShowGridContextMenu(gmlBody, FCol, LDataRow, AScreenPt);
end;

procedure TCustomGrid.DoFooterContextMenu(ACol: Integer; const AScreenPt: TPoint);
begin
  ShowGridContextMenu(gmlFooter, ACol, -1, AScreenPt);
end;

procedure TCustomGrid.SetCustomMenuItems(AValue: TGridMenuItems);
begin
  FCustomMenuItems.Assign(AValue);
end;

procedure TCustomGrid.ListCommands(AList: TControlCommands);
begin
  ListGridCommands(AList);
end;

function TCustomGrid.ShowsDefaultMenu: Boolean;
begin
  Result := False;
end;

function TCustomGrid.FillDefaultMenu(AMenu: TPopupMenu; const ASpot: TPoint): TObject;
begin
  Result := FillGridMenu(AMenu, FMenuLocation, FMenuCol, FMenuRow);
end;

{ LMenu 에 이 자리의 항목을 더한다. 돌려준 것은 항목보다 오래 살아야 한다 }
function TCustomGrid.FillGridMenu(LMenu: TPopupMenu; ALocation: TGridMenuLocation; ACol, ARow: Integer): TObject;

  { 푸터 집계함수 항목 — 클로저는 파라미터(ACaption/AFunc) + 외부 파라미터(ACol)만 캡처 }
  procedure AddFooterFunc(const ACaption: string; AFunc: TFooterFunction);
  begin
    var LItem := LMenu.AddItem(ACaption,
      procedure(Sender: TObject)
      begin
        if (ACol >= 0) and (ACol < FColumns.Count) then
        begin
          FColumns[ACol].FooterFunction := AFunc;
          Invalidate;
        end;
      end);

    if (ACol >= 0) and (ACol < FColumns.Count) then
      LItem.Checked := FColumns[ACol].FooterFunction = AFunc;
  end;

  { 사용자 지정 항목 — 클로저는 파라미터(AItem) + 외부 파라미터(ACol/ARow)만 캡처 }
  procedure AddCustomEntry(AItem: TGridMenuItem);
  begin
    var LMI := LMenu.AddItem(AItem.Caption,
      procedure(Sender: TObject)
      begin
        if Assigned(AItem.OnClick) then
          AItem.OnClick(Self, ACol, ARow);
      end);
    LMI.Enabled := AItem.Enabled;
  end;

begin
  var LFirst := LMenu.Items.Count;
  Result := nil;
  { ---- 기본 항목 ---- }
  if FDefaultPopupMenus then
  begin
    case ALocation of
      gmlHeader:
        begin
          if (ACol >= 0) and (ACol < FColumns.Count) and FColumns[ACol].Sortable then
          begin
            LMenu.AddItem(SLangDef('grid.menu.sort.asc', '오름차순 정렬'),
              procedure(Sender: TObject)
              begin
                SortByColumn(ACol, soAscending);
              end);
            LMenu.AddItem(SLangDef('grid.menu.sort.desc', '내림차순 정렬'),
              procedure(Sender: TObject)
              begin
                SortByColumn(ACol, soDescending);
              end);
            LMenu.AddItem(SLangDef('grid.menu.sort.clear', '정렬 해제'),
              procedure(Sender: TObject)
              begin
                SortByColumn(ACol, soNone);
              end);
            LMenu.AddSeparator;
          end;

          if (ACol >= 0) and (ACol < FColumns.Count) and FColumns[ACol].CanGroup and
             CanGroup and (not FGroupColumns.Contains(ACol)) then
            LMenu.AddItem(SLangDef('grid.menu.group.by', '이 열로 그룹화'),
              procedure(Sender: TObject)
              begin
                GroupByColumn(ACol);
              end);

          if (ACol >= 0) and FGroupColumns.Contains(ACol) then
            LMenu.AddItem(SLangDef('grid.menu.group.remove', '그룹에서 빼기'),
              procedure(Sender: TObject)
              begin
                UngroupColumn(ACol);
              end);

          if IsGrouped then
          begin
            LMenu.AddItem(SLangDef('grid.menu.expand.all', '모두 확장'),
              procedure(Sender: TObject)
              begin
                ExpandAllGroups;
              end);
            LMenu.AddItem(SLangDef('grid.menu.collapse.all', '모두 축소'),
              procedure(Sender: TObject)
              begin
                CollapseAllGroups;
              end);
            LMenu.AddItem(SLangDef('grid.menu.group.clear', '그룹 모두 해제'),
              procedure(Sender: TObject)
              begin
                ClearGrouping;
              end);
          end;

          if IsColumnFiltered(ACol) then
            LMenu.AddItem(SLangDef('grid.menu.filter.clear', '필터 지우기'),
              procedure(Sender: TObject)
              begin
                ClearFilter(ACol);
              end);

          LMenu.AddSeparator;
          LMenu.AddItem(SLangDef('grid.menu.column.hide', '이 열 숨기기'),
            procedure(Sender: TObject)
            begin
              if (ACol >= 0) and (ACol < FColumns.Count) then
                FColumns[ACol].Visible := False;
            end);

          { 열 선택 — 숨긴 열을 다시 꺼낼 유일한 수단이다. '열 숨기기' 만 있고
            되돌릴 길이 없으면 사용자는 열을 잃어버린 것으로 받아들인다. }
          AddColumnChooserMenu(LMenu);
        end;

      gmlBody:
        begin
          var LCommands := CommandsOf(Self);
          Result := LCommands;
          FillCommandMenu(LMenu, LCommands);
        end;

      gmlFooter:
        begin
          AddFooterFunc(SLangDef('grid.footer.sum', '합계'), ffSum);
          AddFooterFunc(SLangDef('grid.footer.avg', '평균'), ffAverage);
          AddFooterFunc(SLangDef('grid.footer.count', '개수'), ffCount);
          AddFooterFunc(SLangDef('grid.footer.min', '최소'), ffMin);
          AddFooterFunc(SLangDef('grid.footer.max', '최대'), ffMax);
          LMenu.AddSeparator;
          AddFooterFunc(SLangDef('grid.footer.none', '없음'), ffNone);
        end;
    end;
  end;

  { 앞에 아무 항목도 없던 구분선(열이 아닌 자리의 헤더 메뉴)은 뺀다 }
  while (LMenu.Items.Count > LFirst) and LMenu.Items[LFirst].IsSeparator do
    LMenu.Items[LFirst].Free;

  { ---- 사용자 지정 항목 ---- }
  var LFirstCustom := True;
  for var CI := 0 to FCustomMenuItems.Count - 1 do
  begin
    var LItem := FCustomMenuItems[CI];
    if not (ALocation in LItem.Locations) then
      Continue;

    { 기본 항목과 사용자 항목 사이 구분선 1회 }
    if LFirstCustom and (LMenu.Items.Count > 0) then
      LMenu.AddSeparator;
    LFirstCustom := False;

    if LItem.Caption = '-' then
    begin
      LMenu.AddSeparator;
      Continue;
    end;

    AddCustomEntry(LItem);
  end;
end;

procedure TCustomGrid.ShowGridContextMenu(ALocation: TGridMenuLocation;
  ACol, ARow: Integer; const AScreenPt: TPoint);
begin
  FMenuLocation := ALocation;
  FMenuCol := ACol;
  FMenuRow := ARow;

  { VCL PopupMenu 가 지정되면 그쪽 우선(VCL 기본 처리에 맡김) }
  if Assigned(PopupMenu) then
    Exit;

  if not FDefaultPopupMenus then
  begin
    { 기본 메뉴 비활성 — 사용자 항목만 있으면 표시 }
    var LHasCustom := False;
    for var CI := 0 to FCustomMenuItems.Count - 1 do
    begin
      if ALocation in FCustomMenuItems[CI].Locations then
      begin
        LHasCustom := True;
        Break;
      end;
    end;

    if not LHasCustom then
      Exit;
  end;

  var LMenu := TPopupMenu.Create(nil);
  var LKept: TObject := nil;
  try
    LKept := FillGridMenu(LMenu, ALocation, ACol, ARow);
    if LMenu.Items.Count > 0 then
      LMenu.Popup(AScreenPt.X, AScreenPt.Y);
  finally
    LMenu.Free;
    LKept.Free;
  end;
end;

procedure TCustomGrid.ClearSelectionAndNotify;
begin
  { 주의: 선택을 비웠으면 알린다. 화면 행 번호로 든 선택은 행이 지워지거나 옮겨지면 비울 수밖에 없는데,
    알리지 않으면 선택에 따라 단추를 켜고 끄는 앱에서 지운 뒤에도 단추가 켜진 채 남는다.
    묶음 중에는 알리지 않고 적어 두었다가 EndUpdate 에서 한 번 알린다. }
  var LHad := (FSelectedRows.Count > 0) or (FSelection.RangeCount > 0);
  FSelectedRows.Clear;
  FSelection.Clear;

  if not LHad then
  begin
    Exit;
  end;

  if FUpdateCount > 0 then
  begin
    FSelectionNotifyPending := True;
  end
  else
  begin
    DoSelectionChanged;
  end;
end;

procedure TCustomGrid.DoSelectionChanged;
begin
  FollowImeOfCell;

  { 주의: 선택이 바뀐 것을 보조기술에 알린다 — 올리지 않으면 이전 항목을 계속 읽는다. }
  NotifyUIAEvent(UIA_SelectionItem_ElementSelectedEventId);

  { 주의: 여기만 필드를 직접 부른다 — 나머지는 전부 이 디스패처를 거친다. }
  if Assigned(FOnSelectionChanged) then
  begin
    FOnSelectionChanged(Self);
  end;
end;

procedure TCustomGrid.ColumnNotify(AColumn: TGridColumn; AAction: TCollectionNotification);
begin
  { 기반은 슬롯만 버린다 — 나란한 배열을 들고 있는 것은 파생이다. }
  InvalidateCellSlots;

  { 주의: 지울 때는 통지가 둘(cnDeleting, cnExtracting) 온다 — 한 번만 처리한다. 컬렉션에서 빠지는 것은
    어느 길이든 cnExtracting 을 지나고, 그때 인덱스는 아직 유효하다. }
  if (AAction = cnExtracting) and not (csDestroying in ComponentState) then
  begin
    ColumnRemoving(AColumn.Index);
  end;
end;

procedure TCustomGrid.ColumnRemoving(AIndex: Integer);

  { 지워지는 열을 가리키면 -1, 그 뒤의 열이면 한 칸 당긴 번호. }
  function Shifted(ACol: Integer): Integer;
  begin
    if ACol = AIndex then
    begin
      Result := -1;
    end
    else
    if ACol > AIndex then
    begin
      Result := ACol - 1;
    end
    else
    begin
      Result := ACol;
    end;
  end;

begin
  { 주의: <b>열 번호로 묶인 것은 열이 지워질 때 함께 정리한다.</b> 남겨 두면 정렬 키·필터·그룹이 없는 열이나
    <b>옆 열</b>을 가리킨다 — 다시 조회해 컬럼을 새로 만든 뒤 머리글을 누르면 범위를 벗어나고, 옛 필터가 같은 번호의
    새 열에 조용히 걸린다. 내부 모드에서는 셀 값이 한 칸씩 옆 열로 밀린다. }
  if (AIndex < 0) or (FSortKeys = nil) then
  begin
    Exit;
  end;

  { 필터 빌더의 조건 트리와 조건부 서식 — 지워지는 열을 보던 것은 없애고, 그 뒤의 열을 보던 것은 한 칸 당긴다.
    그대로 두면 조건이 옆 열의 값으로 평가되고, 마지막 열을 보던 조건은 범위를 벗어나 모든 행을 떨군다. }
  if Assigned(FFilterTree) then
  begin
    FFilterTree.RemoveColumn(AIndex);
    FFilterTree.MoveColumn(AIndex, FColumns.Count - 1);
  end;

  if Assigned(FStyleRules) then
  begin
    for var LRuleIndex := FStyleRules.Count - 1 downto 0 do
    begin
      var LRule := FStyleRules[LRuleIndex];
      if LRule.TestColumn = AIndex then
      begin
        FStyleRules.Delete(LRuleIndex);
      end
      else
      if LRule.TestColumn > AIndex then
      begin
        LRule.TestColumn := LRule.TestColumn - 1;
      end;
    end;
  end;

  if FEditing then
  begin
    HideEditor(False);
  end;

  var LViewChanged := False;

  // 정렬
  for var K := FSortKeys.Count - 1 downto 0 do
  begin
    var LKey := FSortKeys[K];
    var LNew := Shifted(LKey.ColIndex);
    if LNew < 0 then
    begin
      FSortKeys.Delete(K);
      LViewChanged := True;
    end
    else
    begin
      LKey.ColIndex := LNew;
      FSortKeys[K] := LKey;
    end;
  end;

  // 필터(값 목록·조건식)
  if FFilters.Count > 0 then
  begin
    var LKeys := FFilters.Keys.ToArray;
    TArray.Sort<Integer>(LKeys);
    for var LCol in LKeys do
    begin
      var LNew := Shifted(LCol);
      if LNew = LCol then
      begin
        Continue;
      end;

      LViewChanged := True;
      var LPair := FFilters.ExtractPair(LCol);
      if LNew < 0 then
      begin
        LPair.Value.Free;
      end
      else
      begin
        FFilters.Add(LNew, LPair.Value);
      end;
    end;
  end;

  if FFilterExprs.Count > 0 then
  begin
    var LKeys := FFilterExprs.Keys.ToArray;
    TArray.Sort<Integer>(LKeys);
    for var LCol in LKeys do
    begin
      var LNew := Shifted(LCol);
      if LNew = LCol then
      begin
        Continue;
      end;

      LViewChanged := True;
      var LExpr := FFilterExprs[LCol];
      FFilterExprs.Remove(LCol);
      if LNew >= 0 then
      begin
        FFilterExprs.Add(LNew, LExpr);
      end;
    end;
  end;

  // 그룹
  for var K := FGroupColumns.Count - 1 downto 0 do
  begin
    var LNew := Shifted(FGroupColumns[K]);
    if LNew < 0 then
    begin
      FGroupColumns.Delete(K);
      LViewChanged := True;
    end
    else
    begin
      FGroupColumns[K] := LNew;
    end;
  end;

  // 셀 값·서식·바이너리 — 그 열의 칸을 빼서 뒤의 값이 제 열을 따라오게 한다.
  if FDataMode = gdmInternal then
  begin
    for var I := 0 to FRows.Count - 1 do
    begin
      var LRow := TRowData(FRows[I]);
      if Length(LRow.Cells) > AIndex then
      begin
        Delete(LRow.Cells, AIndex, 1);
      end;

      if Length(LRow.Styles) > AIndex then
      begin
        Delete(LRow.Styles, AIndex, 1);
      end;

      if Length(LRow.Blobs) > AIndex then
      begin
        Delete(LRow.Blobs, AIndex, 1);
      end;
    end;
  end;

  // 변경 추적도 열 번호를 든다 — 지워진 열의 것은 버리고 뒤 열의 것은 당긴다.
  if FChangeTracker <> nil then
  begin
    FChangeTracker.RemoveColumn(AIndex);
  end;

  // 실행 취소 기록은 열 번호를 들고 있다 — 지워진 열의 것을 되살릴 수 없으므로 비운다.
  FUndo.Clear;

  // 포커스 열
  if FCol > AIndex then
  begin
    Dec(FCol);
  end;

  if FCol >= FColumns.Count - 1 then
  begin
    FCol := System.Math.Max(0, FColumns.Count - 2);
  end;

  DataChanged;

  // 정렬·필터·그룹이 달라졌으면 보기를 다시 짠다. 묶음 중이면 EndUpdate 가 한다.
  if LViewChanged then
  begin
    if FUpdateCount = 0 then
    begin
      RebuildFilterMap;
      DoSort;
    end
    else
    begin
      FSortPending := True;
    end;
  end;
end;

procedure TCustomGrid.CustomSort(var AHandled: Boolean);
begin
  // 기반은 정렬 맵으로 정렬한다.
end;

procedure TCustomGrid.DoThemeChanged;
begin
  { 기본 구현 없음 — 서브클래스에서 추가 테마 처리 }
end;

procedure TCustomGrid.ThemeChanged;
begin
  { 전역 테마 변경 — gtDark/gtLight 를 전역 테마에 맞춰 갱신 후 색 재적용. }
  if IsDarkTheme then
    FTheme := gtDark
  else
    FTheme := gtLight;

  InitThemeColors(FTheme);
  DoThemeChanged;
  Invalidate;
end;

procedure TCustomGrid.KeyDown(var Key: Word; Shift: TShiftState);
begin
  { 글쇠로 고치거나 옮기면 풍선은 걷는다(마우스가 다시 움직이면 다시 뜬다) }
  ShowCellHintAt(-1, -1, '');

  if FLoading and not FEditing then
  begin
    Key := 0;

    Exit;
  end;

  { 주의: 앱의 OnKeyDown 이 먼저, 키 하나에 한 번이다(델파이와 같다). 그리드가 먼저 하면 핸들러는 이미 옮겨 간 줄을 보고,
    그리드가 쓴 키는 0 으로 온다. }
  var LHadFocus := Focused;
  inherited;

  if FreedInEvent then
  begin
    Exit;
  end;

  { 핸들러가 다음 칸으로 보냈으면 이 그리드의 키가 아니다 — 편집기를 열면 포커스를 도로 가져온다 }
  if (Key = 0) or (LHadFocus and not Focused) then
  begin
    Exit;
  end;

  TakeGridKey(Key, Shift);
end;

procedure TCustomGrid.TakeGridKey(var Key: Word; Shift: TShiftState);
var
  LNewRow, LNewCol, LRowCount: Integer;
  LShift, LCtrl: Boolean;
begin
  if FEditing then
  begin
    Exit;
  end;

  LRowCount := GetRowCount;
  LNewRow := FRow;
  LNewCol := FCol;
  LShift := ssShift in Shift;
  LCtrl := ssCtrl in Shift;

  { Alt+↑↓: 현재 행을 한 칸 옮긴다. 드래그와 같은 규칙(AllowRowMove·정렬/필터/그룹 없음)을 따른다. }
  if (ssAlt in Shift) and (Key in [VK_UP, VK_DOWN]) and CanMoveRows then
  begin
    if Key = VK_UP then
    begin
      MoveCurrentRow(-1);
    end
    else
    begin
      MoveCurrentRow(1);
    end;

    Key := 0;

    Exit;
  end;

  { 찾기 — Ctrl+F 로 열고 F3/Shift+F3 로 순회한다. 패널이 닫혀 있어도 F3 는
    마지막 검색어로 계속 이동한다(편집기 관례). }
  if LCtrl and (Key = Ord('F')) then
  begin
    ShowFind;
    Key := 0;

    Exit;
  end;

  if LCtrl and (Key = Ord('V')) then
  begin
    EditPaste;
    Key := 0;

    Exit;
  end;

  if (Key = VK_F3) and (FFindText <> '') then
  begin
    if LShift then
    begin
      FindPrevious;
    end
    else
    begin
      FindNext;
    end;

    Key := 0;

    Exit;
  end;

  if (Key = VK_ESCAPE) and FShowFindPanel then
  begin
    HideFind;
    Key := 0;

    Exit;
  end;

  { Ctrl+화살표 — Excel 규칙으로 데이터 블록의 끝까지 건너뛴다. 아래 case 는 건너뛰되
    행/열 적용·Shift 범위 확장은 그대로 타야 하므로 case 의 키만 비운다. }
  var LCaseKey := Key;
  { 줄을 옮길 수 없는 그리드의 Alt+↓ 는 F4 처럼 칸의 목록을 펼친다(맨 아래) — 줄은 그대로다 }
  if (Key = VK_DOWN) and (ssAlt in Shift) and OpensByKey then
  begin
    LCaseKey := 0;
  end;

  if LCtrl and (Key in [VK_UP, VK_DOWN, VK_LEFT, VK_RIGHT]) then
  begin
    LCaseKey := 0;

    case Key of
      VK_UP:
        LNewRow := BlockEdgeRow(FCol, FRow, -1);

      VK_DOWN:
        LNewRow := BlockEdgeRow(FCol, FRow, 1);

      VK_LEFT:
      begin
        if FSelectionMode <> smRow then
        begin
          LNewCol := BlockEdgeCol(FCol, FRow, -1);
        end
        else
        begin
          FScrollLeft := 0;
          UpdateScrollBars;
          Invalidate;
        end;
      end;

      VK_RIGHT:
      begin
        if FSelectionMode <> smRow then
        begin
          LNewCol := BlockEdgeCol(FCol, FRow, 1);
        end
        else
        begin
          FScrollLeft := Max(0, TotalColumnsWidth - (DataRight - IndicatorOffset));
          UpdateScrollBars;
          Invalidate;
        end;
      end;
    end;
  end;

  case LCaseKey of
    VK_UP:
    begin
      { 주의: 다중 줄이면 같은 행의 위 줄로 먼저 간다 — 없을 때만 행을 옮긴다. }
      var LUpCol: Integer;
      if NextCellLine(FCol, -1, LUpCol) then
      begin
        LNewCol := LUpCol;
      end
      else
      begin
        LNewRow := Max(0, FRow - 1);

        { 행을 넘을 때는 반대쪽 끝 줄로 되감는다 — 그러지 않으면 화면상 두 칸을 건너뛴다. }
        if (LNewRow <> FRow) and (RowLineCount > 1) then
        begin
          var LWrapUp := NearestColInLine(FCol, RowLineCount - 1);
          if LWrapUp >= 0 then
          begin
            LNewCol := LWrapUp;
          end;
        end;
      end;
    end;

    VK_DOWN:
    begin
      var LDnCol: Integer;
      if NextCellLine(FCol, 1, LDnCol) then
      begin
        LNewCol := LDnCol;
      end
      else
      begin
        LNewRow := Min(LRowCount - 1, FRow + 1);

        if (LNewRow <> FRow) and (RowLineCount > 1) then
        begin
          var LWrapDn := NearestColInLine(FCol, 0);
          if LWrapDn >= 0 then
          begin
            LNewCol := LWrapDn;
          end;
        end;
      end;
    end;

    VK_LEFT:
    begin
      if IsGrouped and IsGroupRow(FRow) and (GroupRowAt(FRow).Kind = drGroupHeader) then
      begin
        { 그룹헤더 ← : 접기 }
        var LGRLeft := GroupRowAt(FRow);
        if not FCollapsedGroups.ContainsKey(LGRLeft.PathKey) then
        begin
          FCollapsedGroups.AddOrSetValue(LGRLeft.PathKey, True);
          RebuildRows;
          var LRCLeft := GetRowCount;
          if FRow >= LRCLeft then
            FRow := Max(0, LRCLeft - 1);
          if FTopRow >= LRCLeft then
            FTopRow := Max(0, LRCLeft - 1);
          UpdateScrollBars;
          Invalidate;
        end;
        Key := 0;
      end
      else
      begin
        if FSelectionMode <> smRow then
          LNewCol := NextCellCol(FCol, -1)
        else
        begin
          FScrollLeft := Max(0, FScrollLeft - 40);
          UpdateScrollBars;
          Invalidate;
        end;
      end;
    end;

    VK_RIGHT:
    begin
      if IsGrouped and IsGroupRow(FRow) and (GroupRowAt(FRow).Kind = drGroupHeader) then
      begin
        { 그룹헤더 → : 펼치기 }
        var LGRRight := GroupRowAt(FRow);
        if FCollapsedGroups.ContainsKey(LGRRight.PathKey) then
        begin
          FCollapsedGroups.Remove(LGRRight.PathKey);
          RebuildRows;
          UpdateScrollBars;
          Invalidate;
        end;
        Key := 0;
      end
      else
      begin
        if FSelectionMode <> smRow then
          LNewCol := NextCellCol(FCol, 1)
        else
        begin
          FScrollLeft := Min(FScrollLeft + 40,
            Max(0, TotalColumnsWidth - (DataRight - IndicatorOffset)));
          UpdateScrollBars;
          Invalidate;
        end;
      end;
    end;

    VK_PRIOR:
      LNewRow := Max(0, FRow - FVisibleRowCount);

    VK_NEXT:
      LNewRow := Min(LRowCount - 1, FRow + FVisibleRowCount);

    VK_HOME:
    begin
      if LCtrl then
        LNewRow := 0
      else
      if FSelectionMode <> smRow then
      begin
        var LFirstCol := DisplayedColFrom(-1, 1);
        if LFirstCol >= 0 then
        begin
          LNewCol := LFirstCol;
        end;
      end;
    end;

    VK_END:
    begin
      if LCtrl then
        LNewRow := LRowCount - 1
      else
      if FSelectionMode <> smRow then
      begin
        var LLastCol := DisplayedColFrom(FColumns.Count, -1);
        if LLastCol >= 0 then
        begin
          LNewCol := LLastCol;
        end;
      end;
    end;

    VK_RETURN:
    begin
      if IsGrouped and IsGroupRow(FRow) and (GroupRowAt(FRow).Kind = drGroupHeader) then
      begin
        { 그룹헤더 Enter: 접기/펼치기 토글 }
        ToggleGroupCollapse(GroupRowAt(FRow).PathKey);
        Key := 0;
      end
      else
      begin
        if CanEdit then
          PostMessage(Handle, WM_GRID_SHOWEDITOR, 0, 0);
        Key := 0;
      end;
    end;

    VK_F2:
    begin
      if CanEdit then
        PostMessage(Handle, WM_GRID_SHOWEDITOR, 0, 0);
      Key := 0;
    end;

    VK_DELETE:
    begin
      { ekProgress/ekButton 은 읽기전용 — Delete 로 값 삭제 금지.
        ekImage 는 이제 편집 가능하므로(경로 선택) Delete 로 비우는 것도 허용한다. }
      if CanEdit and (not (GetEffectiveEditorKind(FCol) in [ekProgress, ekButton])) then
      begin
        var LDelDataRow := MapRow(FRow);
        var LDelOld := GetCell(FCol, LDelDataRow);

        // 비우는 것도 편집이다 — 앱의 검증이 빈 값을 거부하면 비우지 않는다(EditCellValue 의 주의 참조).
        var LDelError: string;
        if (LDelOld <> '') and DoValidateEdit(FCol, LDelDataRow, '', LDelError) then
        begin
          if FChangeTracker <> nil then
            FChangeTracker.TrackCellChange(FCol, LDelDataRow, LDelOld, '');
          BeginUndoBatch;
          try
            SetCell(FCol, LDelDataRow, '');
            DoEditCommitted(FCol, LDelDataRow, LDelOld, '');
          finally
            EndUndoBatch;
          end;
          Invalidate;
        end;
      end;
    end;

    VK_APPS:
    begin
      if (FRow >= 0) and (FRow < LRowCount) and
         (FCol >= 0) and (FCol < FColumns.Count) then
      begin
        var LCellR := CellRect(FCol, FRow);
        var LScreenPt := ClientToScreen(Point(LCellR.Left, LCellR.Bottom));
        DoDataContextMenu(FRow, LScreenPt);
      end;
      Key := 0;
    end;

    VK_TAB:
    begin
      if FTabNavigatesOut then
      begin
        { Tab을 다이얼로그 시스템에 전달하여 다음 컨트롤로 이동 }
      end
      else
      if LCtrl or (FSelectionMode = smRow) then
      begin
        { 행을 고르는 그리드에는 옆 칸이 없다 }
        LeaveByTab(Shift);
        Key := 0;

        Exit;
      end
      else
      begin
        Key := 0;
        if not NextCellByKey(VK_TAB, Shift, LNewCol, LNewRow) then
        begin
          Exit;
        end;
      end;
    end;
  end;

  { PgDn·Ctrl+End 는 마지막 레코드로 간다. 그 아래 새 행에 서면 데이터셋은 앞의 레코드에 남아, 고른 줄과 저장·삭제할
    레코드가 달라진다. 새 행에는 마지막 줄에서 ↓ 로 간다. }
  if ((Key = VK_NEXT) or ((Key = VK_END) and LCtrl)) and (LNewRow > 0) and (LNewRow <> FRow) and
    IsAppendRow(MapRow(LNewRow)) then
  begin
    LNewRow := LNewRow - 1;
  end;

  { Shift+F10: 컨텍스트 메뉴 (Windows 표준 단축키) }
  if (Key = VK_F10) and LShift then
  begin
    if (FRow >= 0) and (FRow < LRowCount) and
       (FCol >= 0) and (FCol < FColumns.Count) then
    begin
      var LCellR := CellRect(FCol, FRow);
      var LScreenPt := ClientToScreen(Point(LCellR.Left, LCellR.Bottom));
      DoDataContextMenu(FRow, LScreenPt);
    end;
    Key := 0;
  end;

  { Ctrl+0: NULL 설정 }
  if (Key = Ord('0')) and LCtrl and CanEdit then
  begin
    { 주의: NULL 로 만드는 것도 편집이다 — Delete 와 같은 관문을 지난다. 값이 없는 줄(새 항목 행)과 값을 직접 쓰지
      않는 칸(진행 막대·단추·체크)에서는 하지 않고, 앱의 검증이 빈 값을 거부하면 하지 않는다. }
    var LNullDataRow := MapRow(FRow);
    var LNullError: string;
    if (LNullDataRow >= 0) and
       (not (GetEffectiveEditorKind(FCol) in [ekProgress, ekButton, ekCheckBox])) and
       (GetCell(FCol, LNullDataRow) <> NullMarker) and
       DoValidateEdit(FCol, LNullDataRow, '', LNullError) then
    begin
      var LNullOld := GetCell(FCol, LNullDataRow);
      if FChangeTracker <> nil then
      begin
        FChangeTracker.TrackCellChange(FCol, LNullDataRow, LNullOld, NullMarker);
      end;

      BeginUndoBatch;
      try
        SetCell(FCol, LNullDataRow, NullMarker);
        DoEditCommitted(FCol, LNullDataRow, LNullOld, NullMarker);
      finally
        EndUndoBatch;
      end;
      Invalidate;
    end;

    Key := 0;
  end;

  { Ctrl+Z: 실행취소 / Ctrl+Y·Ctrl+Shift+Z: 다시하기 }
  if (Key = Ord('Z')) and LCtrl then
  begin
    if LShift then
    begin
      Redo;
    end
    else
    begin
      Undo;
    end;

    Key := 0;
  end;

  if (Key = Ord('Y')) and LCtrl then
  begin
    Redo;
    Key := 0;
  end;

  { Ctrl+C: 복사 }
  if (Key = Ord('C')) and LCtrl then
  begin
    CopyToClipboard;
    Key := 0;
  end;

  { Ctrl+A: 전체 선택 }
  if (Key = Ord('A')) and LCtrl and IsMultiSelect then
  begin
    if FSelectionMode = smRow then
    begin
      FSelectedRows.Clear;
      for var I := 0 to LRowCount - 1 do
        FSelectedRows.Add(I);
    end
    else
    begin
      // 행이나 열이 없으면 고를 칸이 없다(뒤집힌 경계는 범위가 「정규화」해 없는 칸을 골라 버린다).
      if (LRowCount > 0) and (FColumns.Count > 0) then
      begin
        FSelection.SelectRange(TGridRange.Create(0, 0, FColumns.Count - 1, LRowCount - 1));
      end
      else
      begin
        FSelection.Clear;
      end;
    end;
    Invalidate;
    DoSelectionChanged;
    Key := 0;
  end;

  { 행/열 변경 적용 }
  if (LNewRow <> FRow) or (LNewCol <> FCol) then
  begin
    if IsMultiSelect and LShift then
    begin
      if FSelectionMode = smRow then
      begin
        { Shift+이동: 앵커 행부터 목표 행까지 범위 선택 }
        FSelectedRows.Clear;
        for var I := Min(FSelAnchorRow, LNewRow) to Max(FSelAnchorRow, LNewRow) do
          FSelectedRows.Add(I);
      end
      else
      begin
        { Shift+이동: 앵커 셀부터 목표 셀까지 사각 범위 선택 }
        FSelection.SelectRange(TGridRange.Create(FSelAnchorCol, FSelAnchorRow, LNewCol, LNewRow));
      end;
    end
    else
    begin
      { 일반 이동 — 앵커도 갱신 }
      FSelectedRows.Clear;
      if FSelectionMode = smRow then
      begin
        FSelection.Clear;
        FSelectedRows.Add(LNewRow);
      end
      else
        FSelection.SelectRange(TGridRange.Cell(LNewCol, LNewRow));

      FSelAnchorCol := LNewCol;
      FSelAnchorRow := LNewRow;
    end;

    FRow := LNewRow;
    FCol := LNewCol;

    if (FRow >= EffectiveFixedRows) and (FRow < FTopRow) then
      SetTopRow(FRow)
    else
    if FRow >= FTopRow + FVisibleRowCount then
      SetTopRow(FRow - FVisibleRowCount + 1);

    if (FSelectionMode <> smRow) and (FCol >= 0) and (FCol < FColumns.Count) then
    begin
      if ColLeft(FCol) < FScrollLeft then
        FScrollLeft := ColLeft(FCol)
      else
      if ColLeft(FCol) + Sc96(FColumns[FCol].Width) > FScrollLeft + (DataRight - IndicatorOffset) then
        FScrollLeft := ColLeft(FCol) + Sc96(FColumns[FCol].Width) - (DataRight - IndicatorOffset);
      UpdateScrollBars;
    end;

    Invalidate;

    DoSelectionChanged;
  end;

  { F4·Alt+↓: 칸의 목록을 펼친다 }
  if (((Key = VK_F4) and (Shift * [ssShift, ssCtrl, ssAlt] = [])) or
    ((Key = VK_DOWN) and (Shift * [ssShift, ssCtrl, ssAlt] = [ssAlt]))) and OpenCellByKey then
  begin
    Key := 0;
  end;
end;

function TCustomGrid.NextCellByKey(AKey: Word; AShift: TShiftState; out ACol, ARow: Integer): Boolean;
begin
  ACol := -1;
  ARow := -1;
  var LBackwards := (AKey = VK_TAB) and (ssShift in AShift);
  var LAction := if AKey = VK_TAB then eaRight else GridEditEnterAction;
  if LBackwards then
  begin
    { Shift+Tab 은 줄의 첫 칸에서 앞 줄로 넘어가지 않는다 }
    ACol := DisplayedColFrom(FCol, -1);
    ARow := FRow;
  end
  else
  case LAction of
    eaRight:
    begin
      ACol := DisplayedColFrom(FCol, 1);
      ARow := FRow;
      if (ACol < 0) and (FRow < GetRowCount - 1) then
      begin
        ACol := Max(0, DisplayedColFrom(-1, 1));
        ARow := FRow + 1;
      end;
    end;

    eaDown:
      if FRow < GetRowCount - 1 then
      begin
        ACol := FCol;
        ARow := FRow + 1;
      end;
  else
    ACol := FCol;
    ARow := FRow;
  end;

  var LHadNext := ACol >= 0;
  if not LHadNext then
  begin
    ARow := -1;
  end;

  if Assigned(FOnNextCell) then
  begin
    FOnNextCell(Self, FCol, FRow, LBackwards, ACol, ARow);
  end;

  Result := (ACol >= 0) and (ACol < FColumns.Count) and (ARow >= 0) and (ARow < GetRowCount);
  if Result then
  begin
    Exit;
  end;

  { 앱이 갈 칸을 없앴으면 다음 입력 칸으로 나간다. 원래 없었으면 Tab 만 나간다 }
  if LHadNext then
  begin
    LeaveByTab(AShift + [ssCtrl]);
  end
  else
  if AKey = VK_TAB then
  begin
    LeaveByTab(AShift);
  end;
end;

procedure TCustomGrid.StepByKey(AKey: Word; AShift: TShiftState);
begin
  var LCol, LRow: Integer;
  if NextCellByKey(AKey, AShift, LCol, LRow) then
  begin
    SetCol(LCol);
    SetRow(LRow);
  end;
end;

function TCustomGrid.LeaveByTab(AShift: TShiftState): Boolean;
begin
  var LWindow := WindowControl;
  Result := Assigned(LWindow) and ((ssCtrl in AShift) or UsesKeyEntry(Self));
  if Result then
  begin
    { 닫힌 편집기에 포커스가 남아 있으면 Shift+Tab 이 앞 칸이 아니라 이 그리드로 온다 }
    if not Focused and CanFocus then
    begin
      SetFocus;
    end;

    LWindow.FocusNext(ssShift in AShift);
  end;
end;

procedure TCustomGrid.KeyHints(const AAdd: Vcl.Base.Controls.TKeyHintProc);
begin
  if not OpensByKey then
  begin
    Exit;
  end;

  if NamedEditor(FCol) <> '' then
  begin
    { 칸에서 누른 F4 는 편집기를 열어 그 편집기에 전해진다 }
    var LEditor := ControlOfEditor(ResolveInplaceEditor(FCol));
    if LEditor is Vcl.Base.Controls.TControl then
    begin
      Vcl.Base.Controls.TControl(LEditor).KeyHints(AAdd);
    end;

    Exit;
  end;

  case GetEffectiveEditorKind(FCol) of
    ekCombo, ekDropDown: AAdd(VK_F4, SLangDef('fieldkey.list', '목록'));
    ekDate: AAdd(VK_F4, SLangDef('fieldkey.calendar', '달력'));
  end;
end;

function TCustomGrid.OpensByKey: Boolean;
begin
  Result := not FEditing and (FCol >= 0) and (FCol < FColumns.Count) and
    ((NamedEditor(FCol) <> '') or (GetEffectiveEditorKind(FCol) in [ekCombo, ekDropDown, ekDate, ekMemo])) and
    CanEdit;
end;

function TCustomGrid.OpenCellByKey: Boolean;
begin
  Result := OpensByKey;
  if not Result then
  begin
    Exit;
  end;

  { 주의: 콤보는 여기서 스스로 목록을 펼치고, 닫힐 때까지 돌아오지 않는다 — 돌아왔을 때 이 그리드가 없을 수도 있다 }
  var LOpensItself := (NamedEditor(FCol) = '') and
    (GetEffectiveEditorKind(FCol) in [ekCombo, ekDropDown, ekMemo]);
  ShowEditor;
  if not LOpensItself and FEditing and ((ControlOfEditor(FActiveEditor)) is TWinControl) and not EditorHasPopup then
  begin
    TWinControl(ControlOfEditor(FActiveEditor)).Perform(WM_KEYDOWN, VK_F4, 1);
  end;
end;

function TCustomGrid.CopyFromAbove: Boolean;
begin
  Result := False;
  if (FRow < 1) or (FCol < 0) or (FCol >= FColumns.Count) or (IsGrouped and (IsGroupRow(FRow) or IsGroupRow(FRow - 1))) or
    IsDetailRow(FRow) or IsDetailRow(FRow - 1) then
  begin
    Exit;
  end;

  { 치던 것은 버린다 — 그 자리에 윗줄의 값이 들어간다 }
  if FEditing then
  begin
    if EditorHasPopup then
    begin
      Exit;
    end;

    HideEditor(False);
  end;

  var LAbove := GetCell(FCol, MapRow(FRow - 1));
  var LRow := MapRow(FRow);
  if GetCell(FCol, LRow) = LAbove then
  begin
    Exit(True);
  end;

  Result := EditCellValue(FCol, LRow, LAbove);
  Invalidate;
end;

procedure TCustomGrid.LoadFromFile(const AFileName: string);
begin
  var LStream := TFileStream.Create(AFileName, fmOpenRead or fmShareDenyWrite);
  try
    LoadFromStream(LStream);
  finally
    LStream.Free;
  end;
end;

procedure TCustomGrid.LoadFromStream(AStream: TStream);
begin
  var LBytes: TBytes;
  SetLength(LBytes, AStream.Size - AStream.Position);
  if Length(LBytes) > 0 then
  begin
    AStream.ReadBuffer(LBytes[0], Length(LBytes));
  end;

  // BOM 이 있으면 건너뛴다.
  var LSkip := 0;
  if (Length(LBytes) >= 3) and (LBytes[0] = $EF) and (LBytes[1] = $BB) and (LBytes[2] = $BF) then
  begin
    LSkip := 3;
  end;

  { 주의: 따옴표를 푸는 TSV 로 읽는다 — 줄·탭으로 그냥 자르면 탭·줄바꿈이 든 값이 열과 행을 깨뜨린다. }
  var LLines := TCsv.ReadAll(TEncoding.UTF8.GetString(LBytes, LSkip, Length(LBytes) - LSkip), TCsvOptions.Tsv);
  if Length(LLines) < 1 then
  begin
    Exit;
  end;

  BeginUpdate;
  try
    Clear;
    FColumns.Clear;

    { 첫 줄: 헤더 }
    for var I := 0 to High(LLines[0]) do
    begin
      FColumns.AddColumn(LLines[0][I]);
    end;

    { 나머지: 데이터. 칸이 하나도 없는 줄(파일 끝의 빈 줄)만 건너뛴다 — 값이 모두 빈 행은 행이다. }
    for var I := 1 to High(LLines) do
    begin
      var LParts := LLines[I];
      if (Length(LParts) = 0) or ((Length(LParts) = 1) and (LParts[0] = '') and (FColumns.Count > 1)) then
      begin
        Continue;
      end;

      var LRow := AddRow;
      for var J := 0 to Min(High(LParts), FColumns.Count - 1) do
      begin
        SetCell(J, LRow, LParts[J]);
      end;
    end;
  finally
    EndUpdate;
  end;
end;

function TCustomGrid.MapRow(AVisualRow: Integer): Integer;
begin
  if UseDisplayRows then
  begin
    if (AVisualRow >= 0) and (AVisualRow < FDisplayRows.Count) then
    begin
      if FDisplayRows[AVisualRow].Kind = drData then
        Result := FDisplayRows[AVisualRow].DataRow
      else
        Result := -1;
    end
    else
      Result := -1;
  end
  else
  begin
    { 범위 밖(배치 중 stale 등)이면 raw 통과 대신 -1 을 반환한다(M2) — raw 통과는 필터를 우회한
      원본 행 데이터를 노출하거나 정렬 매핑을 건너뛴다. GetCell/SetCell·트래커·콜백은 -1 을
      "데이터 행 없음"으로 안전 처리(음수 가드/경계검사/dict 미스). }
    if (AVisualRow >= 0) and (AVisualRow < FSortMap.Count) then
      Result := FSortMap[AVisualRow]
    else
      Result := -1;
  end;
end;

function TCustomGrid.VisualToDataRow(AVisualRow: Integer): Integer;
begin
  Result := MapRow(AVisualRow);
end;

procedure TCustomGrid.MakeCellVisible(ACol, AVisualRow: Integer);
begin
  var LRowCount := GetRowCount;
  if (AVisualRow < 0) or (AVisualRow >= LRowCount) then
  begin
    Exit;
  end;

  // 수직 — 대상 행이 가시 범위 밖이면 최소 이동으로 끌어온다(키보드 이동과 동일한 규칙).
  // 고정 행은 언제나 보이므로 끌어올 것이 없다 — SetTopRow 로 넘기면 맨 위로 튄다.
  if (AVisualRow >= EffectiveFixedRows) and (AVisualRow < FTopRow) then
  begin
    SetTopRow(AVisualRow);
  end
  else
  if (FVisibleRowCount > 0) and (AVisualRow >= FTopRow + FVisibleRowCount) then
  begin
    SetTopRow(AVisualRow - FVisibleRowCount + 1);
  end;

  // 수평 — 고정 컬럼(좌·우)은 스크롤 영향을 받지 않으므로 대상에서 제외한다.
  if (ACol < FFixedCols) or (ACol < 0) or (ACol >= FColumns.Count) then
  begin
    Exit;
  end;

  if ACol >= FixedRightStartIndex then
  begin
    Exit;
  end;

  { 주의: 가용 폭에서 우측 고정 폭을 뺀다 — 빼지 않으면 마지막 스크롤 컬럼을 "보이게" 맞춰도
    우측 고정 띠 뒤에 가려진다. }
  var LViewWidth := DataRight - IndicatorOffset - FixedColsRightWidth;
  if LViewWidth <= 0 then
  begin
    Exit;
  end;

  var LNewLeft := FScrollLeft;
  if ColLeft(ACol) < LNewLeft then
  begin
    LNewLeft := ColLeft(ACol);
  end
  else
  if ColLeft(ACol) + Sc96(FColumns[ACol].Width) > LNewLeft + LViewWidth then
  begin
    LNewLeft := ColLeft(ACol) + Sc96(FColumns[ACol].Width) - LViewWidth;
  end;

  if LNewLeft < 0 then
  begin
    LNewLeft := 0;
  end;

  if LNewLeft <> FScrollLeft then
  begin
    FScrollLeft := LNewLeft;
    UpdateScrollBars;
    Invalidate;
  end;
end;

procedure TCustomGrid.MouseDown(Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
var
  LCol, LRow, LDataRow, I: Integer;
  LRowCount: Integer;
  LNavY: Integer;
  LPt: TPoint;
begin
  { 좌클릭 시에만 SetFocus — 우클릭 시 SetFocus가 팝업 표시를 방해함.
    주의: 디자인 중에는 하지 않는다 — 포커스를 받으면 디자이너가 그리드를 골라, 방금 고른 열이 풀린다. }
  if (Button = mbLeft) and CanFocus and not (csDesigning in ComponentState) then
    Winapi.Windows.SetFocus(Handle);

  { 주의: 끌기 앵커는 누를 때마다 비운다 — 데이터 칸을 눌렀을 때만 아래에서 다시 잡힌다. 남겨 두면 스크롤바나 열
    경계를 끌다가 현재 칸 위에서 뗄 때, 이전에 눌렀던 칸의 앵커가 일치해 체크가 뒤집힌다. }
  if Button = mbLeft then
  begin
    FCellDragAnchorCol := -1;
    FCellDragAnchorRow := -1;
  end;

  { 로딩 중에는 아무것도 받지 않는다 — 조회 결과가 덮어쓸 화면에서 고르거나 편집하게
    두면 결과가 오는 순간 사라진다. }
  if FLoading then
  begin
    inherited;
    Exit;
  end;

  if FEditing then
  begin
    HideEditor(True);

    { 검증이 거부해 편집기가 남아 있으면 클릭으로도 떠나지 못한다. }
    if FEditing then
    begin
      inherited;
      Exit;
    end;
  end;

  { 추가 영역 마우스 처리 (NavBar, ToolBar 등) }
  if DoExtraMouseDown(Button, Shift, X, Y) then
  begin
    inherited;
    Exit;
  end;

  LRowCount := GetRowCount;
  LNavY := DataBottom;

  { 디테일 펼침 토글 — 인디케이터 자리에 있으므로 셀·스크롤바 판정보다 먼저 본다. }
  if Button = mbLeft then
  begin
    var LDetailRow := DetailToggleAt(X, Y);

    if LDetailRow >= 0 then
    begin
      ToggleDetail(MapRow(LDetailRow));
      inherited;

      Exit;
    end;
  end;

  { 채우기 핸들 — 셀 판정보다 먼저 본다. 핸들은 셀 위에 겹쳐 있으므로 나중에 보면
    아래 셀이 먼저 선택을 가져가 버린다. }
  if Button = mbLeft then
  begin
    var LHandleR := FillHandleRect;

    if not LHandleR.IsEmpty and PtInRect(LHandleR, Point(X, Y)) then
    begin
      FFillDragging := True;
      FFillSource := FSelection.Ranges[0];
      FFillTarget := FFillSource;
      { 보조키는 시작 시점 것을 쓴다 — 놓을 때 키를 뗐다고 뜻이 바뀌면 예측이 안 된다. }
      FFillShift := Shift;
      inherited;
      Exit;
    end;
  end;

  { 수직 스크롤바 영역 클릭 — overlay 모드에서 스크롤바는 ClientWidth-VScrollW 부터 시작하므로
    VScrollBarLeft 로 판정(비-overlay 는 DataRight 와 동일). }
  if (X >= VScrollBarLeft) and (Y >= ContentTop) and (Y < LNavY) then
  begin
    if Button = mbLeft then
    begin
      { 주의: 판정을 렌더러에 맡긴다 — 그리는 쪽과 같은 기하를 써야 보이는 썸이 잡힌다. }
      var LVState := VScrollBarState;

      case TScrollBarRenderer.HitTest(LVState, X, Y) of
        sbpThumb:
          begin
            FVScrollDragging := True;
            FVScrollDragStartY := Y;
            FVScrollDragStartTopRow := FTopRow;
          end;

        sbpArrowLess:
          SetTopRow(Max(0, FTopRow - 1));

        sbpArrowMore:
          SetTopRow(FTopRow + 1);

        sbpTrackBefore, sbpTrackAfter:
          begin
            { 클릭 지점이 썸 가운데가 되도록 옮긴다. }
            var LThumb := TScrollBarRenderer.ThumbRect(LVState);
            SetTopRow(TScrollBarRenderer.OffsetFromThumbPos(LVState, Y - LThumb.Height div 2) +
              EffectiveFixedRows);
          end;
      end;
    end;

    inherited;
    Exit;
  end;

  { 수평 스크롤바 히트 — overlay 모드에서는 GetEffectiveHScrollHeight=0 이므로
    HScrollHitBounds 로 Y 범위와 활성 여부를 판정(paint 좌표와 일치). }
  var LHMouseDownTop, LHMouseDownBot: Integer;
  if HScrollHitBounds(LHMouseDownTop, LHMouseDownBot) and
     (Y >= LHMouseDownTop) and (Y < LHMouseDownBot) and
     (X >= 0) and (X < DataRight) then
  begin
    if Button = mbLeft then
    begin
      { 세로바와 같은 규칙 — 판정은 렌더러가 한다. }
      var LHState := HScrollBarState;

      case TScrollBarRenderer.HitTest(LHState, X, Y) of
        sbpThumb:
          begin
            FHScrollDragging := True;
            FHScrollDragStartX := X;
            FHScrollDragStartLeft := FScrollLeft;
          end;

        sbpArrowLess:
          ScrollHorzTo(FScrollLeft - HSCROLL_STEP_96);

        sbpArrowMore:
          ScrollHorzTo(FScrollLeft + HSCROLL_STEP_96);

        sbpTrackBefore, sbpTrackAfter:
          begin
            var LHThumb := TScrollBarRenderer.ThumbRect(LHState);
            ScrollHorzTo(TScrollBarRenderer.OffsetFromThumbPos(LHState,
              X - LHThumb.Width div 2));
          end;
      end;
    end;
    inherited;
    Exit;
  end;

  { 필터 조건 행 클릭 — 칸을 열어 조건을 입력받는다. }
  if FShowFilterRow and FShowHeader then
  begin
    var LFilterTop := GetExtraTopHeight + HeaderTotalHeight;
    if (Y >= LFilterTop) and (Y < LFilterTop + FilterRowHeight) then
    begin
      if Button = mbLeft then
      begin
        { 주의: 즉시 열지 않고 메시지로 미룬다 — 이 핸들러 맨 앞에서 그리드가 자기에게
          SetFocus 를 걸고, inherited 도 포커스를 만진다. 여기서 바로 에디트에 포커스를
          주면 곧바로 빼앗겨 OnExit 가 돌고 입력란이 닫힌다(입력이 아예 안 되는 것처럼 보인다). }
        PostMessage(Handle, CM_SCGRID_FILTEREDIT, ColAtX(X), 0);
      end;

      inherited;

      Exit;
    end;
  end;

  { 하단 필터 패널의 '지우기' }
  if FShowFilterPanel and (Button = mbLeft) and PtInRect(FFilterPanelClearRect, Point(X, Y)) then
  begin
    { 주의: 요약 패널에 뜬 것을 모두 지운다 — 빌더 트리 요약도 여기 표시되므로 필터 행만
      지우면 '지우기' 를 눌러도 조건이 남아 있는 것처럼 보인다. }
    EndFilterEdit(False);
    FFilterExprs.Clear;
    ResetFilterTreeNodes;
    ApplyFilters;
    Invalidate;
    inherited;

    Exit;
  end;

  { 찾기 패널 클릭 — 닫기(×) 외에는 삼키기만 한다(입력란은 자식 컨트롤이 직접 받는다). }
  if FShowFindPanel and (Y >= GroupBoxHeight) and (Y < GroupBoxHeight + FindPanelHeight) then
  begin
    if (Button = mbLeft) and PtInRect(FFindCloseRect, Point(X, Y)) then
    begin
      HideFind;
    end;

    inherited;

    Exit;
  end;

  { 그룹박스 밴드 클릭 처리 — Y < GroupBoxHeight 이면 헤더/셀 처리로 내려가지 않음 }
  if FShowGroupByBox and (Y < GroupBoxHeight) then
  begin
    if Button = mbLeft then
    begin
      { 우측 닫기 버튼 → 전체 그룹 해제 }
      if FShowGroupByBoxClose and PtInRect(FGroupByCloseRect, Point(X, Y)) then
      begin
        ClearGrouping;
        inherited;
        Exit;
      end;

      var LChipIdx: Integer;
      var LIsClose: Boolean;
      if GroupBoxChipHit(X, Y, LChipIdx, LIsClose) then
      begin
        if LIsClose then
          UngroupColumn(FGroupColumns[LChipIdx])
        else
        begin
          { 칩 body 클릭 → 그룹 컬럼의 정렬 방향 토글 (오름차↔내림차) }
          var LGroupCol := FGroupColumns[LChipIdx];
          var LIdx := FindSortKeyIndex(LGroupCol);
          if LIdx >= 0 then
          begin
            var LKey := FSortKeys[LIdx];
            if LKey.Order = soAscending then
              LKey.Order := soDescending
            else
              LKey.Order := soAscending;

            FSortKeys[LIdx] := LKey;
            FColumns[LGroupCol].FSortOrder := LKey.Order;
          end
          else
          begin
            var LNewKey: TSortKey;
            LNewKey.ColIndex := LGroupCol;
            LNewKey.Order := soAscending;   { 정렬키 미존재 시 첫 클릭은 오름차순(관례) }
            FSortKeys.Add(LNewKey);
            FColumns[LGroupCol].FSortOrder := soAscending;
          end;

          DoSort;
          RebuildRows;
          Invalidate;
        end;
      end;
    end;

    inherited;
    Exit;
  end;

  { 인디케이터 영역 클릭 }
  if (goIndicator in FOptions) and (X < Sc96(FIndicator.Width)) then
  begin
    { 인디케이터 헤더 클릭 → 전체 선택 토글 (옵션) }
    if (Y < FixedRowsTop) and FIndicator.SelectAllOnHeaderClick then
    begin
      LRowCount := GetRowCount;

      if FSelectionMode = smRow then
      begin
        if FSelectedRows.Count >= LRowCount then
        begin
          FSelectedRows.Clear;
          Invalidate;

          DoSelectionChanged;
        end
        else
          SelectAll;
      end
      else
      begin
        if FSelection.CellCount >= LRowCount * FColumns.Count then
        begin
          FSelection.Clear;
          Invalidate;

          DoSelectionChanged;
        end
        else
          SelectAll;
      end;

      inherited;
      Exit;
    end;

    { 행 리사이즈 히트 테스트 (행 하단 경계선 ±3px).
      gdmVirtual 모드는 FRows 가 비어 있어 SetActualRowHeight 가 무동작 — 커서만
      crVSplit 로 바뀌고 실제 리사이즈는 silent no-op 이 된다. 내부 모드에서만 처리. }
    if (Button = mbLeft) and (FDataMode = gdmInternal) and FRowResizable then
    begin
      var LRY := ContentTop;
      for var R := FirstScrollRow to GetRowCount - 1 do
      begin
        LRY := LRY + GetActualRowHeight(R);
        if LRY >= DataBottom then
          Break;

        if Abs(Y - LRY) <= ResizeHitZone then
        begin
          StartSizingRow(R, Y);
          inherited;
          Exit;
        end;
      end;
    end;

    { 인디케이터 데이터 영역 클릭 → 행 전체 컬럼 선택 }
    if Button = mbLeft then
    begin
      LRow := RowAtY(Y);
      if (LRow >= 0) and (LRow < LRowCount) then
      begin
        { 주의: 모드를 바꾸지 않는다 — 여기서 smCell 로 덮어쓰면 smRange 로 놓고
          인디케이터를 누를 때 모드가 풀린다. }
        var LLastCol := FColumns.Count - 1;

        if IsRangeSelect and (ssShift in Shift) then
        begin
          FSelection.SelectRange(TGridRange.Create(0, FSelAnchorRow, LLastCol, LRow));
        end
        else
        if IsRangeSelect and (ssCtrl in Shift) then
        begin
          { Ctrl+클릭: 해당 행 토글 }
          var LRowRange := TGridRange.Create(0, LRow, LLastCol, LRow);

          if FSelection.Contains(0, LRow) then
          begin
            FSelection.RemoveRange(LRowRange);
          end
          else
          begin
            FSelection.AddRange(LRowRange);
          end;
        end
        else
        begin
          FSelection.SelectRange(TGridRange.Create(0, LRow, LLastCol, LRow));
        end;

        FRow := LRow;
        FCol := 0;

        { 인디케이터 드래그 시작 — AllowRowMove 면 '행 이동', 아니면 기존 '범위 선택'. }
        if CanMoveRows and not IsNewItemRow(LRow) then
        begin
          StartMovingRow(LRow);
        end
        else
        begin
          FIndicatorDragging := True;
          FIndicatorDragAnchor := LRow;
          PointerActionStarted;
        end;

        Invalidate;

        DoSelectionChanged;
      end;
    end;

    inherited;
    Exit;
  end;

  { 헤더 영역 클릭 }
  if Y < FixedRowsTop then
  begin
    { 주의: 밴드 줄은 컬럼이 아니라 묶음을 가리킨다 — 정렬·필터·리사이즈가 걸리면 안 된다. }
    if IsBandAreaPos(X, Y) then
    begin
      inherited;

      Exit;
    end;

    { 우클릭 → 외부 OnHeaderRightClick 우선, 미처리 시 기본 컨텍스트 메뉴 }
    if Button = mbRight then
    begin
      LCol := ColAtX(X);
      if LCol >= 0 then
      begin
        LPt := ClientToScreen(Point(X, Y));
        var LHandled := False;
        if Assigned(FOnHeaderRightClick) then
          FOnHeaderRightClick(Self, LCol, LPt, LHandled);
        if not LHandled then
          DoHeaderContextMenu(LCol, LPt);
      end;

      inherited;
      Exit;
    end;

    { 컬럼 리사이즈 시작 감지 — 주의: 슬롯 기준. 컬럼 폭을 누적하는 옛 계산은 고정·다중 줄·
      밴드를 모르므로 둘째 줄에서는 경계가 엉뚱한 곳에 잡혔다. }
    if goColResize in FOptions then
    begin
      for var LSlot in CellSlots do
      begin
        var LEdge := SlotScreenX(LSlot) + LSlot.Width;

        if Abs(X - LEdge) > ResizeHitZone then
        begin
          Continue;
        end;

        var LHR := HeaderColRect(LSlot.Col);

        if LHR.IsEmpty or (Y < LHR.Top) or (Y >= LHR.Bottom) then
        begin
          Continue;
        end;

        StartSizingColumn(LSlot.Col, X);
        inherited;

        Exit;
      end;
    end;

    { 주의: 디자인 중 — 정렬·필터·체크는 하지 않고 열 끌기만 시작한다(놓으면 순서가 바뀐다).
      열을 Object Inspector 에 올리는 것은 기반(DesignItemAt)이 한다. }
    if csDesigning in ComponentState then
    begin
      LCol := HeaderColAtPos(X, Y);
      if (Button = mbLeft) and (LCol >= 0) then
      begin
        FHeaderClickCol := -1;
        StartMovingColumn(LCol, X, Y);
      end;

      inherited;
      Exit;
    end;

    { 주의: 대상 컬럼을 한 번만 찾고 버튼 칸은 그 헤더 사각형 안에서 잰다 — 그리는 쪽과
      같은 기하다. 체크박스·필터·정렬이 각자 컬럼 폭을 누적하면 세 벌의 계산이 생기고,
      고정·다중 줄·밴드를 따로 챙겨야 한다. }
    var LHdrCol := HeaderColAtPos(X, Y);
    var LHdrRect := TRect.Empty;

    if LHdrCol >= 0 then
    begin
      LHdrRect := HeaderColRect(LHdrCol);
    end;

    { 헤더 마스터 체크박스 — ShowHeaderCheckBox 컬럼 헤더 클릭 시 전체 토글 }
    if (Button = mbLeft) and (LHdrCol >= 0) and
       (GetEffectiveEditorKind(LHdrCol) = ekCheckBox) and FColumns[LHdrCol].ShowHeaderCheckBox and
       not FColumns[LHdrCol].CheckExclusive then
    begin
      ToggleHeaderCheck(LHdrCol);
      HeaderPressed(LHdrCol);

      if Assigned(FOnHeaderClick) then
      begin
        FOnHeaderClick(Self, LHdrCol);
      end;

      inherited;

      Exit;
    end;

    { 필터 단추 영역 — 엑셀처럼 머리글 칸 오른쪽 끝. 열 경계(크기 바꾸기)는 비켜 둔다. }
    if (Button = mbLeft) and (LHdrCol >= 0) and HasFilterBtn(LHdrCol) and
       (X >= LHdrRect.Right - FilterBtnW) and (X < LHdrRect.Right - ResizeHitZone) then
    begin
      LPt := ClientToScreen(Point(LHdrRect.Left, FixedRowsTop));
      ShowFilterPopup(LHdrCol, LPt);
      inherited;

      Exit;
    end;

    { 소트 버튼 영역 (컬럼 헤더 우측 SortBtnW px) }
    if (goSorting in FOptions) and (Button = mbLeft) and (LHdrCol >= 0) then
    begin
      I := LHdrCol;

      begin
        if (X >= LHdrRect.Right - SortBtnShift(I) - SortBtnW) and
           (X < LHdrRect.Right - Max(ResizeHitZone, SortBtnShift(I))) and
           FColumns[I].Sortable then
        begin
          if ssCtrl in Shift then
          begin
            { Ctrl+클릭: 멀티 컬럼 정렬 — 순환: 내림차→오름차→없음 }
            var LIdx := FindSortKeyIndex(I);
            if LIdx >= 0 then
            begin
              var LExisting := FSortKeys[LIdx];
              case LExisting.Order of
                soDescending:
                begin
                  LExisting.Order := soAscending;
                  FSortKeys[LIdx] := LExisting;
                  FColumns[I].FSortOrder := soAscending;
                end;

                soAscending:
                begin
                  { 제거 }
                  FSortKeys.Delete(LIdx);
                  FColumns[I].FSortOrder := soNone;
                end;
              end;
            end
            else
            if FSortKeys.Count < 3 then
            begin
              var LKey: TSortKey;
              LKey.ColIndex := I;
              LKey.Order := soDescending;
              FSortKeys.Add(LKey);
              FColumns[I].FSortOrder := soDescending;
            end;
          end
          else
          begin
            { 일반 클릭: 단일 컬럼 정렬 — 순환: 내림차→오름차→없음 }
            var LIdx := FindSortKeyIndex(I);
            if LIdx >= 0 then
            begin
              var LExisting := FSortKeys[LIdx];
              case LExisting.Order of
                soDescending:
                begin
                  for var J := 0 to FSortKeys.Count - 1 do
                    FColumns[FSortKeys[J].ColIndex].FSortOrder := soNone;
                  FSortKeys.Clear;

                  var LKey: TSortKey;
                  LKey.ColIndex := I;
                  LKey.Order := soAscending;
                  FSortKeys.Add(LKey);
                  FColumns[I].FSortOrder := soAscending;
                end;

                soAscending:
                begin
                  { 정렬 해제 }
                  for var J := 0 to FSortKeys.Count - 1 do
                    FColumns[FSortKeys[J].ColIndex].FSortOrder := soNone;
                  FSortKeys.Clear;
                end;
              end;
            end
            else
            begin
              { 새 컬럼 — 기존 정렬 초기화, 내림차순으로 시작 }
              for var J := 0 to FSortKeys.Count - 1 do
                FColumns[FSortKeys[J].ColIndex].FSortOrder := soNone;
              FSortKeys.Clear;

              var LKey: TSortKey;
              LKey.ColIndex := I;
              LKey.Order := soDescending;
              FSortKeys.Add(LKey);
              FColumns[I].FSortOrder := soDescending;
            end;
          end;

          DoSort;
          HeaderPressed(I);

          if Assigned(FOnHeaderClick) then
            FOnHeaderClick(Self, I);

          inherited;
          Exit;
        end;
      end;
    end;

    { Alt+클릭 — 컬럼 전체 선택. 정렬·컬럼 드래그와 겹치지 않는 제스처라
      SelectColumnOnHeaderClick 옵션과 무관하게 언제나 동작한다. }
    if (Button = mbLeft) and (ssAlt in Shift) and IsRangeSelect then
    begin
      LCol := ColAtX(X);
      if LCol >= 0 then
      begin
        SelectColumnRange(LCol, Shift);
        Invalidate;

        DoSelectionChanged;
      end;

      inherited;
      Exit;
    end;

    { 컬럼 드래그 시작 (소트 버튼 외 헤더 영역) }
    if Button = mbLeft then
    begin
      LCol := ColAtX(X);
      if LCol >= 0 then
      begin
        FHeaderClickCol := LCol;
        if LHdrCol >= 0 then
        begin
          HeaderPressed(LHdrCol);
        end;

        if CanMoveColumn(LCol) then
        begin
          StartMovingColumn(LCol, X, Y);
        end;
      end;
    end;

    inherited;
    Exit;
  end;

  { 푸터 영역 우클릭 → 푸터 컨텍스트 메뉴 }
  if FShowFooter and (Y >= DataBottom) and (Y < DataBottom + Sc96(FFooterHeight)) then
  begin
    if Button = mbRight then
    begin
      LCol := ColAtX(X);
      if LCol >= 0 then
      begin
        LPt := ClientToScreen(Point(X, Y));
        DoFooterContextMenu(LCol, LPt);
      end;
    end;
    inherited;
    Exit;
  end;

  { 데이터 영역 우클릭 → 데이터 컨텍스트 메뉴 }
  if Button = mbRight then
  begin
    LRow := RowAtY(Y);
    if (LRow >= 0) and (LRow < LRowCount) then
    begin
      { 우클릭한 자리가 이미 선택에 들어 있으면 선택을 유지하고(여러 개를 고른 채 메뉴를 여는 경우),
        아니면 그 자리 하나로 옮긴다 — 칸 모드에서는 칸까지 옮겨야 메뉴의 명령이 누른 칸에 간다. }
      var LMenuCol := CellColAtPos(X, Y);
      var LKeep: Boolean;
      if FSelectionMode = smRow then
      begin
        LKeep := FSelectedRows.Contains(LRow);
      end
      else
      begin
        LKeep := (LMenuCol >= 0) and FSelection.Contains(LMenuCol, LRow);
      end;

      FRow := LRow;
      if (FSelectionMode <> smRow) and (LMenuCol >= 0) then
      begin
        FCol := LMenuCol;
      end;

      if not LKeep then
      begin
        SyncSelectionToCurrent;
        DoSelectionChanged;
      end;
      Invalidate;
    end;

    LPt := ClientToScreen(Point(X, Y));
    DoDataContextMenu(LRow, LPt);
    inherited;
    Exit;
  end;

  { 데이터 영역 클릭 — 주의: 줄까지 보는 판정을 쓴다. 다중 줄에서 X 만 보면 첫 줄만 잡힌다. }
  LRow := RowAtY(Y);
  LCol := CellColAtPos(X, Y);

  { 머지 셀 클릭 → 앵커로 리다이렉트 }
  if (MergeCount > 0) and (LCol >= 0) and (LRow >= 0) then
  begin
    var LMD: TMergeRange;
    if FindMerge(LCol, LRow, LMD) then
    begin
      LCol := LMD.Col;
      LRow := LMD.Row;
    end;
  end;

  if (LRow < 0) or (LRow >= LRowCount) then
  begin
    inherited;
    Exit;
  end;

  LDataRow := MapRow(LRow);

  { 그룹헤더/그룹푸터 행 클릭 → 데이터 선택 안 함. 헤더만 접기/펼치기 토글 }
  if IsGrouped and IsGroupRow(LRow) then
  begin
    if (Button = mbLeft) and (GroupRowAt(LRow).Kind = drGroupHeader) then
      ToggleGroupCollapse(GroupRowAt(LRow).PathKey);
    inherited;
    Exit;
  end;

  { 행/셀 선택 }
  if FSelectionMode = smRow then
  begin
    { 행 선택 모드 }
    if (goMultiSelect in FOptions) then
    begin
      if ssCtrl in Shift then
      begin
        if FSelectedRows.Contains(LRow) then
          FSelectedRows.Remove(LRow)
        else
          FSelectedRows.Add(LRow);
      end
      else
      if ssShift in Shift then
      begin
        // 기준은 앵커다(칸 모드·키보드와 같다) — 현재 행을 쓰면 Shift+클릭을 거듭할 때 범위의 기준이 옮겨 다닌다.
        FSelectedRows.Clear;
        var LAnchorRow := FSelAnchorRow;
        if (LAnchorRow < 0) or (LAnchorRow >= LRowCount) then
        begin
          LAnchorRow := FRow;
        end;

        for I := Min(LAnchorRow, LRow) to Max(LAnchorRow, LRow) do
          FSelectedRows.Add(I);
      end
      else
      begin
        FSelectedRows.Clear;
        FSelectedRows.Add(LRow);
      end;
    end
    else
    begin
      FSelectedRows.Clear;
      FSelectedRows.Add(LRow);
    end;
  end
  else
  begin
    { 셀 선택 모드 }
    FSelectedRows.Clear;

    if LCol >= 0 then
    begin
      if IsRangeSelect then
      begin
        if ssCtrl in Shift then
        begin
          FSelection.ToggleCell(LCol, LRow);
        end
        else
        if ssShift in Shift then
        begin
          { 주의: 앵커는 FSelAnchor 다 — FRow/FCol 을 쓰면 드래그 뒤에 Shift+클릭할 때
            키보드와 기준이 어긋난다. }
          FSelection.SelectRange(TGridRange.Create(FSelAnchorCol, FSelAnchorRow, LCol, LRow));
        end
        else
        begin
          FSelection.SelectRange(TGridRange.Cell(LCol, LRow));
        end;
      end
      else
      begin
        FSelection.SelectRange(TGridRange.Cell(LCol, LRow));
      end;
    end;
  end;

  FRow := LRow;
  if LCol >= 0 then
    FCol := LCol;

  { 앵커 갱신 (Shift 미사용 시) }
  if not (ssShift in Shift) then
  begin
    FSelAnchorRow := LRow;
    if LCol >= 0 then
      FSelAnchorCol := LCol;
  end;

  { 드래그 셀 선택 시작 }
  if (Button = mbLeft) and (LCol >= 0) then
  begin
    FCellDragging := True;
    FCellDragAnchorCol := LCol;
    FCellDragAnchorRow := LRow;
    { Ctrl 드래그면 기존 선택 위에 범위를 더한다 — 시작 시점에 정해 두어야
      드래그 도중 키를 떼도 성격이 바뀌지 않는다. }
    FCellDragAdditive := IsRangeSelect and (ssCtrl in Shift);
    FCellDragLastRange := TGridRange.Empty;
    FAutoEditPending := EffectiveAutoEdit(LCol);
    PointerActionStarted;
  end;

  Invalidate;

  CellPressed(FCol, LDataRow, LCol >= 0);

  { ekButton 셀 클릭: 눌림 표시 + OnCellButtonClick 발생 (편집 진입 없음) }
  if (Button = mbLeft) and (LCol >= 0) and
     (LCol < FColumns.Count) and
     (GetEffectiveEditorKind(LCol) = ekButton) then
  begin
    FPressBtnCol := LCol;
    FPressBtnRow := LRow;
    Invalidate;
    if Assigned(FOnCellButtonClick) then
      FOnCellButtonClick(Self, LCol, LDataRow);
  end;

  DoSelectionChanged;

  inherited;
end;

procedure TCustomGrid.MouseMove(Shift: TShiftState; X, Y: Integer);
var
  I: Integer;
  LX: Integer;
begin
  { 그리드 진입 — sbsOverlay 스크롤바를 표시하기 위해 호버 상태 추적 }
  if not FMouseOver then
  begin
    FMouseOver := True;
    if (FVScrollBarStyle = sbsOverlay) or (FHScrollBarStyle = sbsOverlay) then
      Invalidate;
  end;

  { 채우기 핸들 드래그 중 — 셀 드래그와 같은 규칙으로 경계 밖이면 자동 스크롤 }
  if FFillDragging and (ssLeft in Shift) then
  begin
    FLastDragX := X;
    FLastDragY := Y;

    if (Y < FixedRowsTop) or (Y >= DataBottom) or
       (X < IndicatorOffset) or (X >= DataRight) then
    begin
      StartAutoScrollTimer;
    end
    else
    begin
      StopAutoScrollTimer;
    end;

    UpdateActiveDragTarget;

    inherited;
    Exit;
  end;

  { 수직 스크롤바 Thumb 드래그 중 }
  if FVScrollDragging then
  begin
    { 주의: 드래그 시작 시점의 썸 위치를 렌더러에게 되물어 거기서부터 옮긴다. 트랙 길이를
      여기서 다시 계산하면 그리는 쪽과 어긋나 썸이 마우스를 따라오지 않는다. }
    var LVState := VScrollBarState;
    var LStartState := LVState;
    var LFixed := EffectiveFixedRows;
    LStartState.Offset := FVScrollDragStartTopRow - LFixed;

    var LStartThumb := TScrollBarRenderer.ThumbRect(LStartState);

    if not LStartThumb.IsEmpty then
    begin
      SetTopRow(TScrollBarRenderer.OffsetFromThumbPos(LVState,
        LStartThumb.Top + (Y - FVScrollDragStartY)) + LFixed);
    end;

    inherited;
    Exit;
  end;

  { 수평 스크롤바 Thumb 드래그 중 }
  if FHScrollDragging then
  begin
    var LHState := HScrollBarState;
    var LHStartState := LHState;
    LHStartState.Offset := FHScrollDragStartLeft;

    var LHStartThumb := TScrollBarRenderer.ThumbRect(LHStartState);

    if not LHStartThumb.IsEmpty then
    begin
      ScrollHorzTo(TScrollBarRenderer.OffsetFromThumbPos(LHState,
        LHStartThumb.Left + (X - FHScrollDragStartX)));
    end;
    inherited;
    Exit;
  end;

  { 수평 스크롤바 호버 감지 — overlay 모드 포함, HScrollHitBounds 로 Y 범위 판정 }
  begin
    var LHMoveTop, LHMoveBot: Integer;
    var LHActive := HScrollHitBounds(LHMoveTop, LHMoveBot);
    var LNewHover := LHActive and
      (Y >= LHMoveTop) and (Y < LHMoveBot) and
      (X >= 0) and (X < DataRight);
    if LNewHover <> FHScrollHover then
    begin
      FHScrollHover := LNewHover;
      { PERF: 스크롤바 띠만 무효화 — 호버 색상만 바뀌므로 그리드 전체 repaint 불필요 }
      InvalidateHScrollBand;
    end;
  end;

  { 수직 스크롤바 호버 감지 — overlay 모드에서는 VScrollBarLeft 기준 }
  begin
    var LNewVHover := (X >= VScrollBarLeft) and (X < ClientWidth) and
      (Y >= FixedRowsTop) and (Y < DataBottom);
    if LNewVHover <> FVScrollHover then
    begin
      FVScrollHover := LNewVHover;
      { PERF: 스크롤바 띠만 무효화 — 호버 색상만 바뀌므로 그리드 전체 repaint 불필요 }
      InvalidateVScrollBand;
    end;
  end;

  { 힌트: 스크롤바 그룹 마커 / 헤더 / 셀 }
  if ShowHint then
  begin
    { 수직 스크롤바 그룹 마커 위 → 그룹 정보 툴팁(Vcl.HintWindow, 그룹헤더와 동일 정보) }
    if FShowGroupMarkers and IsGrouped and (X >= VScrollBarLeft) and
       (Y >= FixedRowsTop) and (Y < DataBottom) then
    begin
      var LMkHint := GroupMarkerHintAt(Y);
      if LMkHint <> FGroupMarkerHintText then
      begin
        FGroupMarkerHintText := LMkHint;

        { VCL 기본 힌트 억제 — 그리드 Hint 가 남아 있으면 표준(비테마) 툴팁이
          테마 힌트와 겹쳐 뜬다. 스크롤바 위에서는 테마 힌트(Vcl.HintWindow)만 표시. }
        Hint := '';
        FHintRow := -1;
        Application.CancelHint;

        if LMkHint <> '' then
        begin
          if FGroupMarkerHint = nil then
            FGroupMarkerHint := THintWindow.Create(Self);

          { 테마 색/폰트 명시 지정(TCustomHintWindow 기본값 clInfoBk 대체). 힌트 표시마다(핫패스
            아님) 1회 해석한다. }
          var LHintStyle := ResolvedPartStyle('hint', ssNormal);
          var LHintBg: TColor;
          ResolveStyleColor(LHintStyle.Bg, Vcl.Themes.Theme('bg'), LHintBg);
          FGroupMarkerHint.Color := LHintBg;
          FGroupMarkerHint.Font.Name := SLang('system.font');
          FGroupMarkerHint.Font.Size := 9;

          var LHRect := FGroupMarkerHint.CalcHintRect(400, LMkHint, nil);
          var LCurPt := Mouse.CursorPos;
          { 스크롤바가 우측이므로 커서 왼쪽에 표시(화면 밖 방지는 ActivateHint 가 보정) }
          OffsetRect(LHRect, LCurPt.X - LHRect.Width - 14, LCurPt.Y + 2);
          FGroupMarkerHint.ActivateHint(LHRect, LMkHint);
        end
        else
        if Assigned(FGroupMarkerHint) then
          FGroupMarkerHint.ReleaseHandle;
      end;
    end
    else
    begin
    { 스크롤바 밖으로 이동 → 마커 힌트 숨김 }
    if FGroupMarkerHintText <> '' then
    begin
      FGroupMarkerHintText := '';
      if Assigned(FGroupMarkerHint) then
        FGroupMarkerHint.ReleaseHandle;
    end;

    var LHintRow := RowAtY(Y);
    var LHintCol := ColAtX(X);
    var LNewHint := '';

    { 헤더 영역: 컬럼명이 잘렸으면 전체 컬럼명 툴팁 }
    if (LHintCol >= 0) and (LHintCol < Columns.Count) and
       (Y < FixedRowsTop) and not IsBandAreaPos(X, Y) then
    begin
      var LCol := Columns[LHintCol];
      if MeasureTextWidth(LCol.Title) + 8 > Sc96(LCol.Width) then
        LNewHint := LCol.Title;
    end
    { 셀 영역: 툴팁을 낼 컬럼인지 — CellHintMode 가 정한다.
      주의: ShowCellHint 는 chmAlways 의 옛 이름으로 계속 동작한다(기존 화면 보호). }
    else if (LHintCol >= 0) and (LHintCol < Columns.Count) and
       (LHintRow >= 0) and (LHintRow < GetRowCount) and
       (Columns[LHintCol].ShowCellHint or
        (Columns[LHintCol].CellHintMode <> chmNone)) then
    begin
      var LTruncOnly := not Columns[LHintCol].ShowCellHint and
        (Columns[LHintCol].CellHintMode = chmWhenTruncated);

      if LTruncOnly then
      begin
        { 주의: 잘리지 않았으면 <b>빈 문자열</b>이 돌아온다 — 그때는 툴팁을 내지 않는다.
          짧은 글자에도 뜨는 툴팁은 성가시고, 정작 필요한 자리와 구분되지 않는다. }
        LNewHint := TruncatedCellHint(LHintCol, LHintRow);

        { 앱이 문구를 다듬고 싶으면 여기서도 훅을 준다 — 단 <b>잘렸을 때만</b> 부른다. }
        if (LNewHint <> '') and Assigned(FOnGetCellHint) then
        begin
          FOnGetCellHint(Self, LHintCol, LHintRow, LNewHint);
        end;
      end
      else
      begin
        if Assigned(FOnGetCellHint) then
          FOnGetCellHint(Self, LHintCol, LHintRow, LNewHint)
        else
          // Cells 는 데이터 행으로 읽는다 — 정렬·필터 중에는 화면 행과 다르다.
          LNewHint := Cells[LHintCol, MapRow(LHintRow)];
      end;

      if Length(LNewHint) > 500 then
        LNewHint := Copy(LNewHint, 1, 500) + '...';
    end;

    { 주의: <b>셀 툴팁은 셀 자리에, 나머지는 커서 자리에.</b> 잘린 글자의 툴팁은
      그 글자의 <b>연장</b>이라 커서를 따라다니면 눈이 이어 읽지 못한다. 헤더 툴팁은
      머리 칸이 좁아 그 자리에 겹쳐 띄우면 되레 가려지므로 커서 자리에 둔다. }
    var LIsCellHint := (LNewHint <> '') and (LHintCol >= 0) and (LHintRow >= 0) and
      (Y >= FixedRowsTop);

    if LIsCellHint then
    begin
      { VCL 기본 힌트를 비운다 — 남겨 두면 표준 툴팁이 겹쳐 뜬다(그룹 마커와 같은 이유). }
      if Hint <> '' then
      begin
        Hint := '';
        Application.CancelHint;
      end;

      ShowCellHintAt(LHintCol, LHintRow, LNewHint);
    end
    else
    begin
      ShowCellHintAt(-1, -1, '');

      if (Hint <> LNewHint) or (FHintRow <> LHintRow) then
      begin
        Hint := LNewHint;
        FHintRow := LHintRow;
        Application.CancelHint;
        if LNewHint <> '' then
          Application.ActivateHint(Mouse.CursorPos);
      end;
    end;
    end;
  end;

  { 추가 영역 마우스 이동 처리 (NavBar, ToolBar 등) }
  if DoExtraMouseMove(Shift, X, Y) then
  begin
    inherited;
    Exit;
  end;

  { 행 리사이즈 드래그 중 }
  if FRowResizing then
  begin
    var LNewH := FResizeStartHeight + (Y - FResizeStartY);
    if LNewH < 16 then
      LNewH := 16;
    SetActualRowHeight(FResizeRowIndex, LNewH);
    inherited;
    Exit;
  end;

  { 컬럼 드래그 중 }
  if FDraggingCol >= 0 then
  begin
    if Abs(X - FDragStartX) > 4 then
    begin
      FDragX := X;
      FDragY := Y;
      FDragInsertPos := FindInsertCol(X);
      Cursor := crDrag;
      Invalidate;
    end
    else
    if FShowGroupByBox and (Y < GroupBoxHeight) then
    begin
      { X 이동이 작아도 위쪽 group-by-box 로 올리면 드롭 강조 갱신 }
      FDragY := Y;
      Invalidate;
    end;

    inherited;
    Exit;
  end;

  { 컬럼 리사이즈 중 }
  if FResizing then
  begin
    if (FResizeColIndex >= 0) and (FResizeColIndex < FColumns.Count) then
    begin
      FColumns[FResizeColIndex].Width :=
        Max(FColumns[FResizeColIndex].MinWidth,
          MulDiv(FResizeStartWidth + (X - FResizeStartX), 96, FCurrentPPI));
    end;

    inherited;
    Exit;
  end;

  { 행 이동 드래그 → 놓을 자리만 추적한다(실제 이동은 MouseUp). }
  if (FRowMoveFrom >= 0) and (ssLeft in Shift) then
  begin
    var LOverRow := RowAtY(Y);
    if (LOverRow >= 0) and (LOverRow < GetRowCount) and not IsNewItemRow(LOverRow) and
      (LOverRow <> FRowMoveTo) then
    begin
      FRowMoveTo := LOverRow;
      Invalidate;
    end;

    inherited;

    Exit;
  end;

  { 인디케이터 드래그 → 전체 컬럼 셀 선택 }
  if FIndicatorDragging and (ssLeft in Shift) then
  begin
    var LDragRow := RowAtY(Y);
    if (LDragRow >= 0) and (LDragRow < GetRowCount) then
    begin
      FSelection.SelectRange(TGridRange.Create(0, FIndicatorDragAnchor,
        FColumns.Count - 1, LDragRow));
      FRow := LDragRow;
      Invalidate;

      DoSelectionChanged;
    end;

    inherited;
    Exit;
  end;

  { 인디케이터 영역에서 행 리사이즈 커서.
    gdmVirtual 모드는 행 리사이즈가 무동작이므로 crVSplit 커서도 표시하지 않는다. }
  if (goIndicator in FOptions) and (X < Sc96(FIndicator.Width)) and (Y >= ContentTop) and
     (FDataMode = gdmInternal) and FRowResizable then
  begin
    var LRY := ContentTop;
    var LFoundResize := False;
    for var R := FirstScrollRow to GetRowCount - 1 do
    begin
      LRY := LRY + GetActualRowHeight(R);
      if LRY >= DataBottom then
        Break;

      if Abs(Y - LRY) <= ResizeHitZone then
      begin
        Cursor := crVSplit;
        LFoundResize := True;
        Break;
      end;
    end;

    if not LFoundResize then
    begin
      if Cursor <> crDefault then
        Cursor := crDefault;
    end;

    inherited;
    Exit;
  end;

  { 마우스 드래그 셀 선택 }
  if FCellDragging and (ssLeft in Shift) then
  begin
    FLastDragX := X;
    FLastDragY := Y;

    { 보이는 영역 밖이면 자동 스크롤 타이머 시작 }
    if (Y < FixedRowsTop) or (Y >= DataBottom) or
       (X < IndicatorOffset) or (X >= DataRight) then
    begin
      StartAutoScrollTimer;
    end
    else
    begin
      StopAutoScrollTimer;
    end;

    UpdateActiveDragTarget;

    inherited;
    Exit;
  end;

  { 헤더 영역에서 리사이즈 커서 및 호버 — 밴드 줄은 제외한다. }
  if (Y < FixedRowsTop) and (X < DataRight) and not IsBandAreaPos(X, Y) then
  begin
    if goColResize in FOptions then
    begin
      LX := IndicatorOffset - FScrollLeft;
      for I := 0 to FColumns.Count - 1 do
      begin
        if not FColumns[I].Visible then
          Continue;

        LX := LX + Sc96(FColumns[I].Width);
        if Abs(X - LX) <= ResizeHitZone then
        begin
          Cursor := crHSplit;
          inherited;
          Exit;
        end;
      end;
    end;

    { 헤더 호버 컬럼 감지 — 주의: 줄까지 본다. X 만 보면 다중 줄에서 첫 줄만 잡힌다. }
    var LNewHoverCol := HeaderColAtPos(X, Y);
    if FHoverHeaderCol <> LNewHoverCol then
    begin
      FHoverHeaderCol := LNewHoverCol;
      { PERF: 헤더 띠만 무효화 — 호버 컬럼은 PaintHeaderCol 에서만 읽힘 }
      InvalidateHeaderBand;
    end;

    { 헤더 툴팁: 컬럼 제목이 잘리면 표시 }
    if ShowHint and (LNewHoverCol >= 0) and (LNewHoverCol < Columns.Count) then
    begin
      var LTitle := Columns[LNewHoverCol].Title;
      var LTitleW := MeasureTextWidth(LTitle) + ScaledAutoFitPadding;
      var LNewHint := '';
      if LTitleW > Sc96(Columns[LNewHoverCol].Width) then
        LNewHint := LTitle;
      if Hint <> LNewHint then
      begin
        Hint := LNewHint;
        Application.CancelHint;
        if LNewHint <> '' then
          Application.ActivateHint(Mouse.CursorPos);
      end;
    end;

    if Cursor <> crDefault then
      Cursor := crDefault;
  end
  else
  begin
    if FHoverHeaderCol >= 0 then
    begin
      FHoverHeaderCol := -1;
      { PERF: 헤더 띠만 무효화 — 호버 컬럼은 PaintHeaderCol 에서만 읽힘 }
      InvalidateHeaderBand;
    end;

    if Cursor <> crDefault then
      Cursor := crDefault;
  end;

  { 채우기 핸들 위에서는 십자 커서 — 위 분기들이 crDefault 로 되돌린 뒤에 덮어쓴다. }
  if not FCellDragging then
  begin
    var LFillR := FillHandleRect;

    if not LFillR.IsEmpty and PtInRect(LFillR, Point(X, Y)) then
    begin
      if Cursor <> crCross then
      begin
        Cursor := crCross;
      end;
    end;
  end;

  { group-by-box 닫기 버튼 호버 추적 }
  var LNewCloseHover := FShowGroupByBox and FShowGroupByBoxClose and
    (Y < GroupBoxHeight) and PtInRect(FGroupByCloseRect, Point(X, Y));
  if LNewCloseHover <> FGroupByCloseHover then
  begin
    FGroupByCloseHover := LNewCloseHover;
    Invalidate;
  end;

  { ekButton 셀 호버 추적 — 데이터 영역의 버튼 셀 위일 때만 }
  var LNewBtnCol := -1;
  var LNewBtnRow := -1;
  if (not FCellDragging) and (Y >= FixedRowsTop) and (Y < DataBottom) and (X < DataRight) then
  begin
    var LHRow := RowAtY(Y);
    var LHCol := ColAtX(X);
    if (LHRow >= 0) and (LHCol >= 0) and (LHCol < FColumns.Count) and
       (not (IsGrouped and IsGroupRow(LHRow))) and
       (GetEffectiveEditorKind(LHCol) = ekButton) then
    begin
      LNewBtnCol := LHCol;
      LNewBtnRow := LHRow;
    end;
  end;

  if (LNewBtnCol <> FHoverBtnCol) or (LNewBtnRow <> FHoverBtnRow) then
  begin
    FHoverBtnCol := LNewBtnCol;
    FHoverBtnRow := LNewBtnRow;
    ChangeHotPart(CellBtnPartId(LNewBtnCol, LNewBtnRow));
    Invalidate;
  end;

  { 데이터 행 호버 — 그룹 머리·바닥은 제 배경을 따로 칠하므로 대상에서 뺀다.
    주의: 행을 여기서 다시 잰다 — 위 ekButton 블록의 LHRow 는 그 블록 안에서만 살아 있고,
      그 블록은 끌고 있는 중이면 통째로 건너뛴다. }
  var LNewHoverRow := -1;
  if (Y >= FixedRowsTop) and (Y < DataBottom) and (X < DataRight) then
  begin
    var LRowUnder := RowAtY(Y);
    if (LRowUnder >= 0) and not (IsGrouped and IsGroupRow(LRowUnder)) then
    begin
      LNewHoverRow := LRowUnder;
    end;
  end;

  if FHoverRow <> LNewHoverRow then
  begin
    FHoverRow := LNewHoverRow;
    Invalidate;
  end;

  inherited;
end;

procedure TCustomGrid.CancelPointerTracking;
begin
  inherited;

  if FVScrollDragging or FHScrollDragging or FRowResizing or FResizing or
     (FDraggingCol >= 0) or (FRowMoveFrom >= 0) then
  begin
    FVScrollDragging := False;
    FHScrollDragging := False;
    FRowResizing := False;
    FResizing := False;
    FDraggingCol := -1;
    FRowMoveFrom := -1;
    FRowMoveTo := -1;
    Invalidate;
  end;

  { 주의: 칸 끌기·채우기 핸들 끌기·인디케이터 끌기도 여기서 접는다. 남겨 두면 떼는 소식을 놓친 끌기가 다음 번
    마우스 떼기(어느 단추든, 어디서든)에서 끝난 것으로 처리돼, 옛 범위로 채우기 이벤트가 나가고 선택이 바뀐다. }
  if FFillDragging or FCellDragging or FIndicatorDragging or FAutoEditPending or (FPressBtnCol >= 0) then
  begin
    FFillDragging := False;
    FCellDragging := False;
    FIndicatorDragging := False;
    FAutoEditPending := False;
    FPressBtnCol := -1;
    FPressBtnRow := -1;
    FCellDragAnchorCol := -1;
    FCellDragAnchorRow := -1;
    Invalidate;
  end;

  StopAutoScrollTimer;
end;

procedure TCustomGrid.MouseUp(Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
begin
  DoExtraMouseUp(Button, Shift, X, Y);

  { 채우기 핸들 드래그 종료 — 값을 채우는 것은 앱의 몫이라 이벤트만 발생시킨다. }
  if FFillDragging then
  begin
    FFillDragging := False;
    StopAutoScrollTimer;

    var LSource := FFillSource;
    var LTarget := FFillTarget;

    if (LTarget.Left <> LSource.Left) or (LTarget.Top <> LSource.Top) or
       (LTarget.Right <> LSource.Right) or (LTarget.Bottom <> LSource.Bottom) then
    begin
      { 채운 범위가 새 선택이 된다 — 엑셀과 같다. }
      FSelection.SelectRange(LTarget);
      DoFillRange(LSource, LTarget, FFillShift);

      DoSelectionChanged;
    end;

    Invalidate;
    inherited;
    Exit;
  end;

  { ekButton 눌림 해제 }
  if FPressBtnCol >= 0 then
  begin
    FPressBtnCol := -1;
    FPressBtnRow := -1;
    Invalidate;
  end;

  if FRowResizing then
  begin
    FRowResizing := False;
    Cursor := crDefault;
    Invalidate;
    inherited;
    Exit;
  end;

  if FCellDragging then
  begin
    StopAutoScrollTimer;
    FCellDragging := False;
  end;

  if FVScrollDragging then
    FVScrollDragging := False;
  if FHScrollDragging then
    FHScrollDragging := False;

  if FIndicatorDragging then
    FIndicatorDragging := False;

  { 행 이동 확정 }
  if FRowMoveFrom >= 0 then
  begin
    var LFromRow := FRowMoveFrom;
    var LToRow := FRowMoveTo;
    FRowMoveFrom := -1;
    FRowMoveTo := -1;

    { 주의: 끌기는 <b>화면 행</b>으로 잡지만 MoveRow 는 <b>데이터 행</b>을 받는다. 디테일이 펼쳐져 있으면 그 둘이
      어긋나므로 바꿔서 넘긴다. 데이터 행이 아닌 줄(디테일·소계)에 놓으면 옮기지 않는다. }
    if (LToRow >= 0) and (FDataMode = gdmInternal) then
    begin
      LFromRow := MapRow(LFromRow);
      LToRow := MapRow(LToRow);
    end;

    if (LToRow >= 0) and (LFromRow >= 0) then
    begin
      MoveRow(LFromRow, LToRow);
    end;

    Invalidate;
  end;

  if FDraggingCol >= 0 then
  begin
    var LFrom := FDraggingCol;
    var LTo := FindInsertCol(X);
    if LTo > LFrom then
      Dec(LTo);
    var LDragMoved := Abs(X - FDragStartX) > 4;
    FDraggingCol := -1;
    FDragInsertPos := -1;
    Cursor := crDefault;

    { 컬럼 드래그를 그룹박스로 드롭 → 그룹화 (reorder 대신).
      밴드 위에서 놓으면 X 이동 여부와 무관하게 그룹화(수직 드래그 허용). }
    if FShowGroupByBox and (Y < GroupBoxHeight) and not (csDesigning in ComponentState) then
    begin
      GroupByColumn(LFrom);
      FHeaderClickCol := -1;
      inherited;
      Exit;
    end;

    if LDragMoved and (LFrom <> LTo) and (LTo >= 0) and (LTo < FColumns.Count) then
    begin
      MoveColumn(LFrom, LTo);

      { 디자인 중 끈 것 — 열 순서가 DFM 에 남도록. }
      if csDesigning in ComponentState then
      begin
        DesignModified(Self);
      end;
    end
    else if not LDragMoved and (FHeaderClickCol >= 0) and (FSelectionMode <> smRow) and
      FIndicator.SelectColumnOnHeaderClick then
    begin
      SelectColumnRange(FHeaderClickCol, Shift);
      Invalidate;

      DoSelectionChanged;
    end
    else
      Invalidate;

    FHeaderClickCol := -1;
    inherited;
    Exit;
  end;

  { 끌어 옮길 수 없는 열의 머리글을 누른 것 — 끌기는 없었어도 누르면 열을 고르는 것은 같다. }
  if (FHeaderClickCol >= 0) and (Button = mbLeft) and (FSelectionMode <> smRow) and
     FIndicator.SelectColumnOnHeaderClick and (HeaderColAtPos(X, Y) = FHeaderClickCol) then
  begin
    SelectColumnRange(FHeaderClickCol, Shift);
    Invalidate;

    DoSelectionChanged;
  end;

  FHeaderClickCol := -1;

  if FResizing then
  begin
    FResizing := False;
    Cursor := crDefault;
    UpdateScrollBars;
    Invalidate;

    { 디자인타임에 끈 것 — 열 Width 가 DFM 에 남도록 디자이너에 알린다. }
    if csDesigning in ComponentState then
    begin
      var LForm := GetParentForm(Self);
      if Assigned(LForm) and Assigned(LForm.Designer) then
      begin
        LForm.Designer.Modified;
      end;
    end;
  end;

  { 주의: <b>체크는 편집을 거치지 않는다</b> — 누른 그 자리에서 바로 바꾼다. ShowEditor 안에서
    토글하면 <c>CanEdit</c> 를 통과해야 해서, 조회 전용 그리드에서는 체크만 열어 둘
    방법이 없고, AutoEdit 를 켜도 <c>FAutoEditPending</c> 가 맞물려야 해서 클릭 한 번에
    안 켜지는 일이 생긴다(머리글 마스터는 그 경로를 안 타므로 <b>전체 선택만 되고 개별
    행은 조용히 먹통</b>이 된다). }
  if (Button = mbLeft) and not FEditing and (FCol >= 0) and (FRow >= 0) and
     CanToggleCheck(FCol, FRow) then
  begin
    { 주의: 누른 자리와 놓은 자리가 <b>같은 칸</b>일 때만 바꿈. 범위를 끌어 고르다가
      체크 칸에서 손을 떼면 고르려던 것이 <b>값을 바꿔 버린다</b> — 되돌릴 길도 없다. }
    var LPt := Point(X, Y);
    if PtInRect(CellRect(FCol, FRow), LPt) and
       (FCellDragAnchorCol = FCol) and (FCellDragAnchorRow = FRow) then
    begin
      ToggleBoolean;
      FAutoEditPending := False;
      Invalidate;

      inherited;
      Exit;
    end;
  end;

  { AutoEdit: 데이터 셀 단순 클릭 시 즉시 편집 모드 }
  if FAutoEditPending and (Button = mbLeft) and not FEditing and
     (FCol >= 0) and (FRow >= 0) and CanEdit then
    PostMessage(Handle, WM_GRID_SHOWEDITOR, 0, 0);
  FAutoEditPending := False;

  inherited;
end;

function TCustomGrid.KeepsFontOffsets: Boolean;
begin
  { 열의 보조 글자는 Font.Size + SubTextFontDelta — 스타일의 크기가 와도 본문과 같아지지 않게 차이를 지킨다 }
  Result := True;
end;

function TCustomGrid.DrawsLiteralText: Boolean;
begin
  Result := True;
end;

procedure TCustomGrid.Paint;
var
  I, LY, LRow, LRowCount: Integer;
  LDR: Integer;
begin
  if csDestroying in ComponentState then
    Exit;

  { 런타임에 프리셋/스타일시트를 다시 불러오면(LoadFromText·ApplyPreset) 앱 시트 세대가
    올라간다. FColors 는 InitThemeColors 가 그 시점에 22개 부분 스타일을 한 번에 풀어
    담아두는 자리인데, 지금까지는 생성자·ThemeChanged·SetTheme 에서만 다시 불렸다 —
    즉 테마(다크/라이트) 전환에는 반응해도 시트 재로드에는 반응하지 않아, 프리셋을
    바꿔도 그리드만 옛 색으로 남는 구멍이 있었다. StyleCacheStampChanged 는 컨트롤측
    ResolvedStyle 캐시가 이미 매번 비교하는 판정(테마 세대·시트 세대·폼 스코프·StyleClass)
    을 그대로 재사용하므로, 여기서 새 비교 로직을 만들지 않는다. }
  if StyleCacheStampChanged then
  begin
    InitThemeColors(FTheme);
  end;

  { D2D 초기화 + BeginDraw — 페인트 핵심 영역 try/finally 로 EndDraw 보장.
    D2D 렌더타겟이 Drawing 상태에 갇히면 다음 BeginDraw 가 실패해 무한 흰 화면 발생. }
  InitD2D;
  if (D2D = nil) or not D2D.BeginDraw(Canvas, ClientRect) then
    Exit;
  try
  { 주의: 배율을 세운다 — BeginD2DPaint 를 거치지 않아 캔버스 PPI 가 만든 순간의 값에 굳는다
    (Vcl.TreeView.Paint 의 같은 줄). 글꼴은 아래에서 칸마다 다시 세운다. }
  PrepareCanvasFont;

  { 조건부 서식 통계 캐시 — EvalCellStyle/EvalDataBar 에서 고급 규칙(DataBar/ColorScale/
    TopBottom) 최초 접근 시 BuildRuleStats 로 lazy 계산(규칙마다 전 행을 훑는다).
    주의: 내부 모드는 데이터·행 수·규칙이 그대로면 버리지 않는다 — 그러지 않으면 호버로 다시
      그릴 때마다 전 행을 다시 훑는다. 가상 모드는 데이터가 앱 쪽이라 매번 비운다 — 값이 바뀔 때마다
      NotifyDataChanged 로 알리겠다고 한 앱(FooterCacheInVirtualMode)만 내부 모드처럼 다룬다. }
  var LStatsRows := GetRowCount;
  if ((FDataMode <> gdmInternal) and not FFooterCacheInVirtualMode) or (FRuleStatsStamp <> FDataStamp) or
    (FRuleStatsRows <> LStatsRows) or (FRuleStatsRulesVer <> FStyleRules.Version) then
  begin
    FRuleStatsCache.Clear;
    FRuleStatsStamp := FDataStamp;
    FRuleStatsRows := LStatsRows;
    FRuleStatsRulesVer := FStyleRules.Version;
  end;

  { PERF: 레이아웃 값 프레임 캐시 — 캐시 비활성 상태에서 실측 후 플래그 ON.
    ContentTop/DataBottom/IndicatorOffset/FixedColsWidth 는 paint 중 불변이므로
    PaintRow/PaintHeader/PaintFooter 의 반복 호출에서 재계산을 생략한다.
    DataRight 는 UpdateMetrics 가 FVisibleRowCount 를 갱신하면 값이 바뀔 수
    있으므로 의도적으로 캐시에서 제외 — 항상 실시간 계산. }
  FPaintCacheValid := False;
  FCachedIndicatorOffset := IndicatorOffset;
  FCachedFixedColsWidth := FixedColsWidth;
  { 주의: 시작 인덱스를 폭보다 먼저 채운다 — FixedColsRightWidth 가 그것을 읽는다. }
  FCachedFixedRightStart := FixedRightStartIndex;
  FCachedFixedRightWidth := FixedColsRightWidth;
  FCachedContentTop := ContentTop;
  FCachedDataBottom := DataBottom;
  FPaintCacheValid := True;

  D2D.SetFont(Font.Name, Font.Size);
  Canvas.Font.Assign(Font);

  LDR := DataRight;

  { 컨테이너 전체 배경 box — 스타일 background 지정 시 그 색, 미지정 시 기존
    FColors.Background = 회귀 0. ResolvedStyle 은 행/셀 루프 밖에서 1회만 호출(핫패스).
    셀/행 렌더(PaintRow/PaintHeader 등)는 기존 Theme/FColors 그대로 — 무변경. }
  var LStyle := ResolvedStyle(ssNormal);
  var LBgCol: TColor;
  if ResolveStyleColor(LStyle.Bg, STYLE_TRANSPARENT, LBgCol) then
  begin
    D2D.FillRect(ClientRect, LBgCol);
  end
  else
  begin
    D2D.Clear(FColors.Background);
  end;

  { 상단 추가 영역 (툴바 등) }
  DoPaintExtraTop;

  { 그룹박스 밴드 }
  if FShowGroupByBox then
    PaintGroupByBox;

  { 찾기 패널 — 그룹박스 아래, 헤더 위 }
  if FShowFindPanel then
  begin
    PaintFindPanel;
  end;

  { 헤더 — ::header 의 글꼴 }
  PushPartFont(FHeaderPartStyle);
  PaintHeader;
  PopPartFont;

  { 필터 조건 행 — 헤더 바로 아래 }
  if FShowFilterRow then
  begin
    PushPartFont(FHeaderPartStyle);
    PaintFilterRow;
    PopPartFont;
  end;

  { 행 그리기 }
  LRowCount := GetRowCount;
  UpdateMetrics;

  { 자동 병합은 보이는 행에 대해 프레임마다 다시 셈한다 — PaintRow 가 병합된 칸을 건너뛰고
    PaintMergedCells 가 그리므로 행 루프보다 먼저 있어야 한다. }
  RebuildAutoMerges;

  { 행은 ::item 의 글꼴 }
  PushPartFont(FItemPartStyle);

  { 고정 행 — 머리글 바로 아래 띠. 세로 스크롤과 무관하게 언제나 같은 자리다. }
  var LFixedRows := EffectiveFixedRows;
  if LFixedRows > 0 then
  begin
    var LFY := FixedRowsTop;
    for I := 0 to LFixedRows - 1 do
    begin
      PaintRow(I, LFY);
      LFY := LFY + GetActualRowHeight(I);
    end;

    { 고정 컬럼 경계와 같은 선 — 어디까지가 고정인지 보여 준다. }
    D2D.DrawHLine(0, LDR, ContentTop - 1, FColors.HeaderLine, 1.0, Sc96(LINE_W_96));
  end;

  LY := ContentTop;
  var LFirstScroll := FirstScrollRow;
  for I := 0 to LRowCount - 1 do
  begin
    LRow := LFirstScroll + I;
    if LRow >= LRowCount then
      Break;
    if LY >= DataBottom then
      Break;

    PaintRow(LRow, LY);
    LY := LY + GetActualRowHeight(LRow);
  end;

  PopPartFont;

  { 처리기가 예외를 내도 부분 글꼴이 남지 않게 되돌린 뒤에 부른다 }
  PaintHandledCells;

  var LDataEndY := LY; { 마지막 데이터 행 아래 Y — 세로선 확장 시작점 }

  { 빈 영역 줄무늬 연장 }
  if (goAlternateRows in FOptions) and FAlternateEmptyRows and (LY < DataBottom) then
  begin
    var LRH := Sc96(FDefaultRowHeight);
    var LEmptyRow := FTopRow + (LY - ContentTop) div LRH;
    while LY < DataBottom do
    begin
      var LRowH := LRH;
      if LY + LRowH > DataBottom then
        LRowH := DataBottom - LY;

      if (FAlternateRowInterval > 0) and ((LEmptyRow div FAlternateRowInterval) mod 2 = 1) then
        D2D.FillRect(Rect(0, LY, LDR, LY + LRowH), FColors.AltRow);

      Inc(LEmptyRow);
      LY := LY + LRH;
    end;
  end;

  { 빈 영역 세로선 확장 (인디케이터 + 컬럼) }
  if (goGridLinesFullHeight in FOptions) and (goGridLines in FOptions) and
     (LDataEndY < DataBottom) and (D2D <> nil) then
  begin
    { 인디케이터 배경 + 경계선 }
    if (goIndicator in FOptions) and (Sc96(FIndicator.Width) > 0) then
    begin
      D2D.FillRect(Rect(0, LDataEndY, Sc96(FIndicator.Width), DataBottom), FColors.HeaderBg);
      D2D.DrawVLine(Sc96(FIndicator.Width) - 1, LDataEndY, DataBottom, FColors.HeaderLine);
    end;

    { 컬럼 세로선 }
    var LLineX := IndicatorOffset - FScrollLeft;
    for I := 0 to FColumns.Count - 1 do
    begin
      if FColumns[I].Visible then
      begin
        LLineX := LLineX + Sc96(FColumns[I].Width);
        D2D.DrawVLine(LLineX - 1, LDataEndY, DataBottom, FColors.GridLine);
      end;
    end;
  end;

  { 데이터가 없을 때의 안내문 — 로딩 중에는 오버레이가 대신한다 }
  if FShowEmptyText and not FLoading then
  begin
    PaintEmptyText;
  end;

  { 머지 셀 (2nd pass) }
  if MergeCount > 0 then
    PaintMergedCells;

  { 고정 영역 경계 — 주의: 데이터 영역 전체에 <b>한 번</b> 긋는다. 행마다 그으면 그 자리에
    무엇이 겹치는지가 행마다 달라진다(머지 셀은 PaintRow 를 건너뛰고 PaintMergedCells 가
    나중에 자기 테두리를 덧그린다) — 굵기가 들쭉날쭉해 보이던 원인이다. }
  PaintFixedSeparators(FixedRowsTop, DataBottom);

  { 선택 범위 테두리 · 현재 셀 — 셀 위에 덮어 그린다 }
  PaintSelectionBorder;
  PaintFocusCell;
  PaintFillHandle;
  PaintEditError;

  { 그룹 헤더 고정(스크롤 시 상단 고정) — 데이터 행 위에 오버레이 }
  PushPartFont(FItemPartStyle);
  PaintStickyGroupHeaders;

  { 푸터 }
  if FShowFooter then
    PaintFooter;

  { 하단 필터 요약 패널 }
  if FShowFilterPanel then
  begin
    PaintFilterPanel;
  end;
  PopPartFont;

  { 행 이동 중 — 놓을 자리에 굵은 선을 그어 어디로 가는지 보여 준다. }
  if (FRowMoveFrom >= 0) and (FRowMoveTo >= 0) and (FRowMoveTo <> FRowMoveFrom) then
  begin
    var LDropY := RowTop(FRowMoveTo);
    { 아래쪽으로 끌면 그 행 <b>다음</b>에 놓이므로 선도 아래 경계에 긋는다. }
    if FRowMoveTo > FRowMoveFrom then
    begin
      Inc(LDropY, GetActualRowHeight(FRowMoveTo));
    end;

    if (LDropY >= ContentTop) and (LDropY <= DataBottom) then
    begin
      D2D.DrawHLine(0, DataRight, LDropY, FColors.Selection, 1.0);
      D2D.DrawHLine(0, DataRight, LDropY + 1, FColors.Selection, 0.6);
    end;
  end;

  { 포커스 표시(active cell/row 파란 테두리)는 그리지 않음 — 선택 배경만으로 표시.
    포커스 획득 전후 외관을 동일하게 유지. }

  { 드래그 중 마우스가 group-by-box 밴드 위에 있는가(=그룹화 드롭). 그룹 불가 컬럼은 제외 }
  var LOverGroupBand := (FDraggingCol >= 0) and (FDraggingCol < FColumns.Count) and
    FColumns[FDraggingCol].CanGroup and FShowGroupByBox and
    (FDragY >= 0) and (FDragY < GroupBoxHeight);

  { 컬럼 드래그 삽입 표시선 — 밴드 위(그룹화)일 땐 표시 안 함 }
  if (FDraggingCol >= 0) and (FDragInsertPos >= 0) and (not LOverGroupBand) then
  begin
    var LInsertX := IndicatorOffset - FScrollLeft;
    for I := 0 to FDragInsertPos - 1 do
    begin
      if (I < FColumns.Count) and FColumns[I].Visible then
        LInsertX := LInsertX + Sc96(FColumns[I].Width);
    end;

    if D2D <> nil then
      D2D.DrawVLine(LInsertX, 0, DataBottom, FColors.Selection, 0.8, Sc96(LINE_W_96));
  end;

  { group-by-box 드롭 강조 — 밴드를 accent 로 채우고 테두리 표시 }
  if LOverGroupBand and (D2D <> nil) then
  begin
    var LBandRect := Rect(0, 0, ClientWidth, GroupBoxHeight);
    D2D.FillRect(LBandRect, FColors.Selection, 0.18);
    D2D.DrawRect(LBandRect, FColors.Selection, 1.0, Sc96(LINE_W_96));
  end;

  { 컬럼 드래그 고스트 — 끌리는 컬럼을 반투명하게 커서를 따라 그린다(실제 이동 후) }
  if (FDraggingCol >= 0) and (FDraggingCol < FColumns.Count) and
     (D2D <> nil) and (Abs(FDragX - FDragStartX) > 4) then
  begin
    { 끌리는 컬럼의 원래 좌측 x 와 그랩 오프셋 → 커서가 잡은 지점을 유지하며 따라오게 }
    var LColLeft := IndicatorOffset - FScrollLeft;
    for I := 0 to FDraggingCol - 1 do
    begin
      if (I < FColumns.Count) and FColumns[I].Visible then
        LColLeft := LColLeft + Sc96(FColumns[I].Width);
    end;

    var LGW := Sc96(FColumns[FDraggingCol].Width);
    var LGhostX := FDragX - (FDragStartX - LColLeft);

    { 클라이언트 범위로 클램프 }
    if LGhostX < IndicatorOffset then
      LGhostX := IndicatorOffset;
    if LGhostX + LGW > ClientWidth then
      LGhostX := ClientWidth - LGW;

    { 본문 밴드(옅게) — 어느 컬럼을 끄는지 시야 강조 }
    D2D.FillRect(Rect(LGhostX, FixedRowsTop, LGhostX + LGW, DataBottom), FColors.Selection, 0.12);

    { 헤더 고스트 — 반투명 배경 + 강조 테두리 + 제목 }
    if FShowHeader then
    begin
      var LHdrTop := GetExtraTopHeight;
      var LHdrBot := LHdrTop + HeaderTotalHeight;
      D2D.FillRect(Rect(LGhostX, LHdrTop, LGhostX + LGW, LHdrBot), FColors.HeaderBg, 0.9);
      D2D.DrawRect(Rect(LGhostX, LHdrTop, LGhostX + LGW, LHdrBot), FColors.Selection, 1.0, 1.5);
      D2D.DrawTextRect(Rect(LGhostX + Sc96(PAD_SM_96), LHdrTop + 1, LGhostX + LGW - Sc96(PAD_SM_96), LHdrBot - 1),
        FColumns[FDraggingCol].Title, taLeftJustify, FColors.HeaderFont);
    end;
  end;

  { 로딩 오버레이 — 데이터 영역 위에, 스크롤바 아래 }
  if FLoading then
  begin
    PaintLoadingOverlay;
    StartLoadingTimer;   { 핸들이 다시 만들어져도 그리는 순간 다시 돈다 }
  end;

  { 수평 스크롤바 }
  PaintHScrollBar;

  { 수직 스크롤바 }
  PaintVScrollBar;

  { 하단 추가 영역 (내비게이션 바 등) }
  DoPaintExtraBottom;

  { 테두리 — goBorder 옵션이 있을 때만. 포커스 여부와 무관하게 색 고정(강조 안 함).

    주의: <b>이 컨트롤에는 <c>Border</c> 프로퍼티가 <u>없다</u></b>(쓰면 <c>E2003</c>).
      <c>TCustomGrid</c> 는 <c>TCustomControl</c> 자손인데 그쪽에는
      보더 설정이 없다 — 목록·메모가 쓰는 <c>Border.Visible</c> 은 여기 해당 사항이 없다.
    주의: 그래서 「<c>Border.Visible</c> 이 안 먹는 컨트롤」 목록에도 들어가지 않는다 —
      <b>없는 프로퍼티는 안 먹는 것이 아니다.</b>
    주의: <b>한 변씩</b> 고르려면 <see cref="BorderEdges"/> 다 — 이 네모와
      직교하므로 둘을 함께 켜면 겹쳐 그린다. }
  if (D2D <> nil) and (goBorder in FOptions) then
  begin
    D2D.DrawRect(Rect(0, 0, ClientWidth, ClientHeight), FColors.GridLine);
  end;

  { 주의: <b>가장자리 낱개</b>는 <c>goBorder</c> 와 따로 논다 — 한 변씩 고르고 싶을 때 쓴다.
    (<see cref="BorderEdges"/> 의 설명 참조. <c>TBorderedControl</c> 과 같은 규칙이다.) }
  if (D2D <> nil) and (FBorderEdges <> []) then
  begin
    var LEdgeW: Single := System.Math.Max(1, MulDiv(1, FCurrentPPI, 96));

    if beTop in FBorderEdges then
    begin
      D2D.DrawHLine(0, ClientWidth, 0, FColors.GridLine, 1.0, LEdgeW);
    end;

    if beBottom in FBorderEdges then
    begin
      D2D.DrawHLine(0, ClientWidth, ClientHeight - 1, FColors.GridLine, 1.0, LEdgeW);
    end;

    if beLeft in FBorderEdges then
    begin
      D2D.DrawVLine(0, 0, ClientHeight, FColors.GridLine, 1.0, LEdgeW);
    end;

    if beRight in FBorderEdges then
    begin
      D2D.DrawVLine(ClientWidth - 1, 0, ClientHeight, FColors.GridLine, 1.0, LEdgeW);
    end;
  end;

  finally
    { PERF: 프레임 캐시 해제 — paint 밖에서는 레이아웃 함수가 항상 실시간 계산.
      예외 발생 시에도 반드시 해제하여 stale 캐시가 다음 프레임으로 누수되지 않도록. }
    FPaintCacheValid := False;

    { D2D 프레임 종료 — 예외 발생해도 반드시 호출. }
    if D2D <> nil then
      D2D.EndDraw;
  end;
end;

procedure TCustomGrid.BuildRuleStats(ARuleIndex: Integer; out AStats: TRuleStats);
var
  LRule: TGridStyleRule;
  LRowCount: Integer;
  I: Integer;
  LNum: Double;
  LValues: TList<Double>;
  LArr: TArray<Double>;
  LN: Integer;
begin
  AStats := Default(TRuleStats);
  if (ARuleIndex < 0) or (ARuleIndex >= FStyleRules.Count) then
    Exit;

  LRule := FStyleRules[ARuleIndex];
  if (LRule.TestColumn < 0) or (LRule.TestColumn >= FColumns.Count) then
    Exit;

  LRowCount := GetRowCount;
  if LRowCount = 0 then
    Exit;

  AStats.MinV := System.Math.MaxDouble;
  AStats.MaxV := -System.Math.MaxDouble;

  LValues := TList<Double>.Create;
  try
    for I := 0 to LRowCount - 1 do
    begin
      if TryGetCellNumber(LRule.TestColumn, MapRow(I), LNum) then
      begin
        LValues.Add(LNum);

        if LNum < AStats.MinV then
          AStats.MinV := LNum;

        if LNum > AStats.MaxV then
          AStats.MaxV := LNum;
      end;
    end;

    if LValues.Count = 0 then
    begin
      AStats.HasNumeric := False;
      Exit;
    end;

    AStats.HasNumeric := True;

    { TopBottom: 정렬 후 N번째 경계값 계산 }
    if LRule.RuleType = grtTopBottom then
    begin
      LArr := LValues.ToArray;
      TArray.Sort<Double>(LArr);
      LN := System.Math.Min(System.Math.Max(LRule.TopBottomCount, 1), Length(LArr));

      if LRule.TopBottomLowest then
      begin
        { 하위 N개: N번째 작은 값 이하 }
        AStats.Threshold := LArr[LN - 1];
      end
      else
      begin
        { 상위 N개: Length-N 번째 값 이상 }
        AStats.Threshold := LArr[Length(LArr) - LN];
      end;
    end;
  finally
    LValues.Free;
  end;
end;

function TCustomGrid.GetRuleStats(ARuleIndex: Integer): TRuleStats;
begin
  if not FRuleStatsCache.TryGetValue(ARuleIndex, Result) then
  begin
    BuildRuleStats(ARuleIndex, Result);
    FRuleStatsCache.Add(ARuleIndex, Result);
  end;
end;

function TCustomGrid.InterpolateColor(AColor1, AColor2: TColor; AT: Double): TColor;
var
  LRgb1: COLORREF;
  LRgb2: COLORREF;
  LR: Byte;
  LG: Byte;
  LB: Byte;
begin
  LRgb1 := Vcl.Graphics.ColorToRGB(AColor1);
  LRgb2 := Vcl.Graphics.ColorToRGB(AColor2);
  LR := Round(GetRValue(LRgb1) + (Integer(GetRValue(LRgb2)) - Integer(GetRValue(LRgb1))) * AT);
  LG := Round(GetGValue(LRgb1) + (Integer(GetGValue(LRgb2)) - Integer(GetGValue(LRgb1))) * AT);
  LB := Round(GetBValue(LRgb1) + (Integer(GetBValue(LRgb2)) - Integer(GetBValue(LRgb1))) * AT);
  Result := Winapi.Windows.RGB(LR, LG, LB);
end;

function TCustomGrid.EvalDataBar(ACol, ADataRow: Integer;
  out AFraction: Single; out ABarColor: TColor): Boolean;
var
  I: Integer;
  LRule: TGridStyleRule;
  LStats: TRuleStats;
  LNum: Double;
  LFrac: Single;
  LColor: TColor;
begin
  Result := False;
  AFraction := 0;
  ABarColor := clDefault;

  for I := 0 to FStyleRules.Count - 1 do
  begin
    LRule := FStyleRules[I];
    if not LRule.Enabled then
      Continue;

    if LRule.RuleType <> grtDataBar then
      Continue;

    if (LRule.TestColumn < 0) or (LRule.TestColumn >= FColumns.Count) then
      Continue;

    { 적용 대상 컬럼 확인 }
    if not LRule.ApplyToRow and (ACol <> LRule.TestColumn) then
      Continue;

    LStats := GetRuleStats(I);
    if not LStats.HasNumeric then
      Continue;

    if not TryGetCellNumber(LRule.TestColumn, ADataRow, LNum) then
      Continue;

    { 비율 계산 — min=max 이면 1.0 }
    if System.Math.SameValue(LStats.MaxV, LStats.MinV) then
      LFrac := 1.0
    else
      LFrac := (LNum - LStats.MinV) / (LStats.MaxV - LStats.MinV);

    LFrac := System.Math.EnsureRange(LFrac, 0.0, 1.0);

    { 막대 색 — clDefault이면 기본 파란색 계열 적용 }
    if LRule.BarColor <> clDefault then
      LColor := LRule.BarColor
    else
      LColor := $00C88246; // RGB(70, 130, 200) — 기본 파란색

    AFraction := LFrac;
    ABarColor := LColor;
    Result := True;

    { 마지막 매칭 규칙 우선 — break 하지 않고 계속 (EvalCellStyle 과 동일 패턴) }
  end;
end;

function TCustomGrid.ResolveCellStyle(ACol, ADataRow: Integer): TGridCellStyle;
begin
  Result.Clear;

  if (FDataMode = gdmInternal) and (ADataRow >= 0) and (ADataRow < FRows.Count) and
     (ACol >= 0) then
  begin
    var LRow := TRowData(FRows[ADataRow]);
    if ACol < Length(LRow.Styles) then
    begin
      Result := LRow.Styles[ACol];
    end;
  end;

  { 이벤트는 저장분 <위에> 덧씌운다 — 앱이 코드로 규칙을 얹을 수 있게. }
  if Assigned(FOnGetCellStyle) then
  begin
    FOnGetCellStyle(Self, ACol, ADataRow, Result);
  end;
end;

function TCustomGrid.CellAlignment(ACol, ADataRow: Integer): TAlignment;
begin
  Result := FColumns[ACol].Alignment;

  { 서식이 걸린 셀이 하나도 없으면 조회 비용을 아예 치르지 않는다. }
  if not HasAnyCellStyle then
  begin
    Exit;
  end;

  var LStyle := ResolveCellStyle(ACol, ADataRow);
  if csfAlignment in LStyle.Flags then
  begin
    Result := LStyle.Alignment;
  end;
end;

function TCustomGrid.EvalCellStyle(ACol, ADataRow: Integer;
  out ABg, AFg: TColor; out AStyle: TFontStyles): Boolean;
begin
  { 조건부 서식이 아래, 셀 지정이 위. }
  Result := EvalRuleStyle(ACol, ADataRow, ABg, AFg, AStyle);

  if not HasAnyCellStyle then
  begin
    Exit;
  end;

  var LStyle := ResolveCellStyle(ACol, ADataRow);
  if LStyle.IsEmpty then
  begin
    Exit;
  end;

  if csfBackColor in LStyle.Flags then
  begin
    ABg := LStyle.BackColor;
  end;

  if csfFontColor in LStyle.Flags then
  begin
    AFg := LStyle.FontColor;
  end;

  if csfFontStyle in LStyle.Flags then
  begin
    AStyle := LStyle.FontStyle;
  end;

  Result := True;
end;

function TCustomGrid.EvalRuleStyle(ACol, ADataRow: Integer;
  out ABg, AFg: TColor; out AStyle: TFontStyles): Boolean;
var
  I: Integer;
  LRule: TGridStyleRule;
  LTestVal: string;
  LNum: Double;
  LNum1: Double;
  LNum2: Double;
  LIsNum: Boolean;
  LIsNum2: Boolean;
  LCmp1: Integer;
  LCmp2: Integer;
begin
  Result := False;
  ABg := clDefault;
  AFg := clDefault;
  AStyle := [];

  { 규칙 없으면 즉시 반환 (early-out) }
  if FStyleRules.Count = 0 then
    Exit;

  for I := 0 to FStyleRules.Count - 1 do
  begin
    LRule := FStyleRules[I];
    if not LRule.Enabled then
      Continue;

    { 이 셀에 적용 대상인지 확인 }
    if not LRule.ApplyToRow and (ACol <> LRule.TestColumn) then
      Continue;

    { 테스트 컬럼 범위 가드 — 가상모드 OnGetCellText 에 범위외 인덱스 전달 방지(AV) }
    if (LRule.TestColumn < 0) or (LRule.TestColumn >= FColumns.Count) then
      Continue;

    { grtDataBar는 EvalDataBar/PaintRow에서 처리 — EvalCellStyle에서는 건너뜀 }
    if LRule.RuleType = grtDataBar then
      Continue;

    { 테스트 컬럼 값 취득 — NullMarker는 빈 문자열로 처리 }
    LTestVal := GetCell(LRule.TestColumn, ADataRow);
    if LTestVal = NullMarker then
      LTestVal := '';

    { grtColorScale — 셀 배경을 min→max 그라데이션으로 }
    if LRule.RuleType = grtColorScale then
    begin
      var LStats := GetRuleStats(I);
      if not LStats.HasNumeric then
        Continue;

      if not TryGetCellNumber(LRule.TestColumn, ADataRow, LNum) then
        Continue;

      var LT: Double;
      if System.Math.SameValue(LStats.MaxV, LStats.MinV) then
        LT := 1.0
      else
        LT := System.Math.EnsureRange(
          (LNum - LStats.MinV) / (LStats.MaxV - LStats.MinV), 0.0, 1.0);

      var LMinC := LRule.ScaleMinColor;
      if LMinC = clDefault then
        LMinC := $006969F8; { RGB(248, 105, 105) 연한 빨강 }

      var LMaxC := LRule.ScaleMaxColor;
      if LMaxC = clDefault then
        LMaxC := $0069BE69; { RGB(105, 190, 105) 연한 초록 }

      ABg := InterpolateColor(LMinC, LMaxC, LT);
      Result := True;
      Continue;
    end;

    { grtTopBottom — 상위/하위 N개 강조 }
    if LRule.RuleType = grtTopBottom then
    begin
      var LStats := GetRuleStats(I);
      if not LStats.HasNumeric then
        Continue;

      if not TryGetCellNumber(LRule.TestColumn, ADataRow, LNum) then
        Continue;

      var LTopMatch: Boolean;
      if LRule.TopBottomLowest then
        LTopMatch := LNum <= LStats.Threshold
      else
        LTopMatch := LNum >= LStats.Threshold;

      if not LTopMatch then
        Continue;

      { 매칭 — BackColor/FontColor/FontBold 적용 }
      if LRule.BackColor <> clDefault then
        ABg := LRule.BackColor;

      if LRule.FontColor <> clDefault then
        AFg := LRule.FontColor;

      if LRule.FontBold then
        Include(AStyle, fsBold);

      if LRule.FontItalic then
        Include(AStyle, fsItalic);

      Result := True;
      Continue;
    end;

    { grtCondition — 기존 값기반 처리 (무회귀) }
    { 빈값/비빈값 연산자는 수치 변환 없이 즉시 처리 }
    if LRule.Operator = gcoIsEmpty then
    begin
      if LTestVal <> '' then
        Continue;
    end
    else
    if LRule.Operator = gcoNotEmpty then
    begin
      if LTestVal = '' then
        Continue;
    end
    else
    if LRule.Operator = gcoContains then
    begin
      if not System.StrUtils.ContainsText(LTestVal, LRule.Value1) then
        Continue;
    end
    else
    if LRule.Operator = gcoStartsWith then
    begin
      if not System.StrUtils.StartsText(LRule.Value1, LTestVal) then
        Continue;
    end
    else
    begin
      { 수치 비교 가능하면 수치로, 아니면 문자열 대소문자 무시 비교 }
      LIsNum := TryReadNumber(CellValueText(LRule.TestColumn, ADataRow), LNum) and TryReadNumber(LRule.Value1, LNum1);

      case LRule.Operator of
        gcoEqual:
          if LIsNum then
          begin
            if LNum <> LNum1 then
              Continue;
          end
          else
          begin
            if not System.SysUtils.SameText(LTestVal, LRule.Value1) then
              Continue;
          end;

        gcoNotEqual:
          if LIsNum then
          begin
            if LNum = LNum1 then
              Continue;
          end
          else
          begin
            if System.SysUtils.SameText(LTestVal, LRule.Value1) then
              Continue;
          end;

        gcoGreater:
          if LIsNum then
          begin
            if LNum <= LNum1 then
              Continue;
          end
          else
          begin
            if System.SysUtils.CompareText(LTestVal, LRule.Value1) <= 0 then
              Continue;
          end;

        gcoGreaterEqual:
          if LIsNum then
          begin
            if LNum < LNum1 then
              Continue;
          end
          else
          begin
            if System.SysUtils.CompareText(LTestVal, LRule.Value1) < 0 then
              Continue;
          end;

        gcoLess:
          if LIsNum then
          begin
            if LNum >= LNum1 then
              Continue;
          end
          else
          begin
            if System.SysUtils.CompareText(LTestVal, LRule.Value1) >= 0 then
              Continue;
          end;

        gcoLessEqual:
          if LIsNum then
          begin
            if LNum > LNum1 then
              Continue;
          end
          else
          begin
            if System.SysUtils.CompareText(LTestVal, LRule.Value1) > 0 then
              Continue;
          end;

        gcoBetween:
          begin
            LIsNum2 := LIsNum and TryReadNumber(LRule.Value2, LNum2);
            if LIsNum2 then
            begin
              { 역순 입력(Value1>Value2)도 허용 — 경계 정규화 }
              if LNum1 > LNum2 then
              begin
                var LSwap := LNum1;
                LNum1 := LNum2;
                LNum2 := LSwap;
              end;

              if (LNum < LNum1) or (LNum > LNum2) then
                Continue;
            end
            else
            begin
              LCmp1 := System.SysUtils.CompareText(LTestVal, LRule.Value1);
              LCmp2 := System.SysUtils.CompareText(LTestVal, LRule.Value2);
              if (LCmp1 < 0) or (LCmp2 > 0) then
                Continue;
            end;
          end;
      end;
    end;

    { 매칭 — 스타일 누적 (마지막 매칭 우선, clDefault 항목은 덮지 않음) }
    if LRule.BackColor <> clDefault then
      ABg := LRule.BackColor;

    if LRule.FontColor <> clDefault then
      AFg := LRule.FontColor;

    if LRule.FontBold then
      Include(AStyle, fsBold);

    if LRule.FontItalic then
      Include(AStyle, fsItalic);

    Result := True;
  end;
end;

procedure TCustomGrid.PaintCell(ACol, ARow, AX, AY,
  AW, AH: Integer);
var
  LText: string;
  LDataRow: Integer;
  LRect: TRect;
  LHandled: Boolean;
  LAlign: TAlignment;
begin
  LDataRow := MapRow(ARow);
  LRect := Rect(AX, AY, AX + AW, AY + AH);

  { 주의: 맞춤은 <여기 한 곳>에서 푼다 — 아래 8곳이 각자 맞춤을 풀면 셀 지정 맞춤을
    넣을 때 8곳을 다 손대야 하고, 하나라도 빠뜨리면 같은 셀이 경로에 따라 다르게 정렬된다. }
  LAlign := CellAlignment(ACol, LDataRow);

  { 새 항목 행 — 데이터가 없다. 첫 보이는 컬럼에만 안내를 흐리게 적고 나머지는 비워 둔다. }
  if IsNewItemRow(ARow) then
  begin
    if ACol = FirstVisibleColumn then
    begin
      D2D.DrawTextRect(LRect, SLangDef('grid.newitem.hint', '여기에 입력하면 행이 추가됩니다'),
        taLeftJustify, FColors.HintFont);
    end;

    Exit;
  end;

  { 커스텀 드로잉 }
  if Assigned(FOnDrawCell) then
  begin
    LHandled := False;
    FOnDrawCell(Self, D2D, ACol, LDataRow, LRect, LHandled);
    if LHandled then
      Exit;
  end;

  { 텍스트 }
  LText := GetCell(ACol, LDataRow);

  { BLOB 셀: 자동 감지 + 렌더링 }
  { 주의: 표식의 꼴(「(BLOB)」 또는 「(BLOB 크기)」)까지 맞춘다 — 앞머리만 보면 「(BLOB 정책 참고)」 같은 보통 글이
    「BLOB」 으로 바뀌어 보이고, 복사·내보내기는 원문을 내 화면과 어긋난다. }
  if LText.StartsWith('(BLOB') and LText.EndsWith(')') and
    ((Length(LText) = 6) or (LText.Chars[5] = ' ')) then
  begin
    D2D.SetFont(Font.Name, Font.Size);
    D2D.DrawTextRect(LRect, 'BLOB', taLeftJustify, FColors.NullFont, 0.6, Sc96(BLOB_PAD_96), True);
    Exit;
  end;

  { 체크박스 컬럼: 빈 값이어도 박스를 그려야 하므로 먼저 처리 }
  if GetEffectiveEditorKind(ACol) = ekCheckBox then
  begin
    var LChecked := GridIsChecked(LText);

    { 주의: 글리프는 Vcl.Glyphs 가 단일 출처다 — TCheckBox 와 같은 모양이 된다(리뷰 359).
      크기도 하드코딩 14 가 아니라 DPI 로 스케일한다. }
    var LBoxSize := MulDiv(14, CurrentPPI, 96);
    var LBoxX := AX + (AW - LBoxSize) div 2;
    var LBoxY := AY + (AH - LBoxSize) div 2;

    var LGlyphState := cgsUnchecked;
    if LChecked then
    begin
      LGlyphState := cgsChecked;
    end;

    { 행별로 못 고르는 칸은 흐리게 — 눌러도 안 바뀌는 이유가 보여야 한다. }
    var LCellEnabled := Enabled and CanCheckRow(ACol, LDataRow);
    var LBoxRect := Rect(LBoxX, LBoxY, LBoxX + LBoxSize, LBoxY + LBoxSize);

    if FColumns[ACol].CheckExclusive then
    begin
      TGlyphs.DrawRadio(D2D, LBoxRect, LChecked, False, LCellEnabled, CurrentPPI);
    end
    else
    begin
      TGlyphs.DrawCheckBox(D2D, LBoxRect, LGlyphState, False, LCellEnabled, CurrentPPI);
    end;

    Exit;
  end;

  { 진행바 컬럼: 읽기전용 — 에디터 없이 셀 안에 직접 렌더 }
  if GetEffectiveEditorKind(ACol) = ekProgress then
  begin
    var LProgressRect := Rect(AX + Sc96(PAD_XS_96), AY + Sc96(PAD_XS_96), AX + AW - Sc96(PAD_XS_96), AY + AH - Sc96(PAD_XS_96));
    var LMinV := FColumns[ACol].MinValue;
    var LMaxV := FColumns[ACol].MaxValue;
    var LCurV: Double;
    if not TryGetCellNumber(ACol, LDataRow, LCurV) then
      LCurV := LMinV;
    LCurV := Max(LMinV, Min(LMaxV, LCurV));
    var LRange := LMaxV - LMinV;
    var LFillW: Integer;
    if LRange > 0 then
      LFillW := Round((LCurV - LMinV) / LRange * LProgressRect.Width)
    else
      LFillW := 0;

    { 배경 }
    D2D.DrawRect(LProgressRect, FColors.GridLine, 1.0, 1.0);
    { 채움 }
    if LFillW > 0 then
    begin
      var LFillRect := Rect(LProgressRect.Left, LProgressRect.Top,
                             LProgressRect.Left + LFillW, LProgressRect.Bottom);
      D2D.FillRect(LFillRect, FColors.Selection);
    end;
    { 퍼센트 텍스트 }
    var LPct: Integer;
    if LRange > 0 then
      LPct := Round((LCurV - LMinV) / LRange * 100)
    else
      LPct := 0;
    var LPctText := IntToStr(LPct) + '%';
    D2D.DrawTextRect(LProgressRect, LPctText, taCenter, Canvas.Font.Color);
    Exit;
  end;

  { 이미지 컬럼: 셀 값=파일 경로. 종횡비 유지하며 셀에 맞춰 표시(읽기전용) }
  if GetEffectiveEditorKind(ACol) = ekImage then
  begin
    var LBmp := GetImageBitmap(LText);
    if LBmp <> nil then
    begin
      var LPad := 2;
      var LAvailW := AW - LPad * 2;
      var LAvailH := AH - LPad * 2;
      if (LAvailW > 0) and (LAvailH > 0) then
      begin
        var LSz := D2D.BitmapSize(LBmp);
        if (LSz.cx > 0) and (LSz.cy > 0) then
        begin
          { 종횡비 유지 축소(확대는 원본 크기까지만) }
          var LScale := Min(LAvailW / LSz.cx, LAvailH / LSz.cy);
          if LScale > 1 then
            LScale := 1;
          var LDrawW := Round(LSz.cx * LScale);
          var LDrawH := Round(LSz.cy * LScale);
          var LImgX := AX + (AW - LDrawW) div 2;
          var LImgY := AY + (AH - LDrawH) div 2;
          D2D.DrawBitmap(LBmp, Rect(LImgX, LImgY, LImgX + LDrawW, LImgY + LDrawH));
        end;
      end;
    end;
    Exit;
  end;

  { 버튼 컬럼: 에디터 없이 셀 안에 버튼 직접 렌더(호버/눌림 효과) }
  if GetEffectiveEditorKind(ACol) = ekButton then
  begin
    var LBtnPad := 3;
    var LBtnRect := Rect(AX + LBtnPad, AY + LBtnPad, AX + AW - LBtnPad, AY + AH - LBtnPad);

    var LBtnPress := (ACol = FPressBtnCol) and (ARow = FPressBtnRow);

    { 버튼 배경 — 기본 위에 호버/눌림 오버레이.
      주의: 호버는 "지금 그 셀인가"가 아니라 세기로 판정한다 — 마우스가 이미 옆 셀로 옮겨간
        버튼도 빠지는 동안 계속 그려져야 전환이 끊기지 않는다. 눌림은 즉시. }
    var LBtnHoverT := PartHoverAlpha(CellBtnPartId(ACol, ARow));

    D2D.FillRect(LBtnRect, FColors.HeaderBg);
    if LBtnPress then
    begin
      D2D.FillRect(LBtnRect, FColors.Selection, 0.55);
    end
    else
    if LBtnHoverT > 0.001 then
    begin
      D2D.FillRect(LBtnRect, FColors.Selection, 0.28 * LBtnHoverT);
    end;

    { 버튼 테두리 — 호버/눌림 시 강조. 호버는 색이 진행률만큼 옮겨간다. }
    if LBtnPress then
    begin
      D2D.DrawRect(LBtnRect, FColors.Selection, 1.0, 1.0);
    end
    else
    begin
      D2D.DrawRect(LBtnRect,
        BlendPartColor(FColors.GridLine, FColors.Selection, LBtnHoverT), 1.0, 1.0);
    end;

    { 버튼 캡션 — 눌림 시 1px 아래로 살짝 이동(촉각 피드백) }
    var LCaption := FColumns[ACol].ButtonCaption;
    if LCaption = '' then
      LCaption := '...';

    var LCapRect := LBtnRect;
    if LBtnPress then
      OffsetRect(LCapRect, 0, 1);

    D2D.DrawTextRect(LCapRect, LCaption, taCenter, Canvas.Font.Color);
    Exit;
  end;

  { ekMemo: 셀 표시 — 줄바꿈을 공백으로 치환해 한 줄 표시 }
  if GetEffectiveEditorKind(ACol) = ekMemo then
  begin
    if (LText <> '') and (LText <> NullMarker) then
    begin
      var LMemoDisp := LText.Replace(#13#10, ' ', [rfReplaceAll])
                            .Replace(#10, ' ', [rfReplaceAll])
                            .Replace(#13, ' ', [rfReplaceAll]);
      D2D.DrawTextRect(LRect, LMemoDisp, LAlign, Canvas.Font.Color);
    end;
    Exit;
  end;

  if LText = '' then
    Exit;

  { nsNone 은 「빈 칸으로」 다 — 표식 글자(#1'NULL')를 그대로 그리지 않는다. }
  if (FNullStyle = nsNone) and (LText = NullMarker) then
    Exit;

  { NULL 마커 감지 }
  if (FNullStyle <> nsNone) and (LText = NullMarker) then
  begin
    LRect := Rect(AX, AY, AX + AW, AY + AH);
    if (FNullStyle = nsHighlight) and (FColors.NullBg <> 0) then
    begin
      { 선택된 셀이면 NullBg 대신 Selection 배경 유지 }
      var LIsSel := (ARow = FRow) and (ACol = FCol);
      if not LIsSel then
        D2D.FillRect(LRect, FColors.NullBg);
    end;
    D2D.DrawTextRect(LRect, '<NULL>', LAlign, FColors.NullFont);
    Exit;
  end;

  { DisplayFormat 적용 }
  LText := FormatDisplayValue(LText, FColumns[ACol], LDataRow);

  LRect := Rect(AX, AY, AX + AW, AY + AH);

  { 찾기 강조 — 일치하는 <b>글자만</b> 색과 배경이 바뀐다(캔버스 공용 프리미티브).
    주의: 패널이 닫혀 있어도 검색어가 남아 있으면 강조한다 — F3 는 패널 없이도 돌기 때문에
    강조만 사라지면 지금 어디를 찾고 있는지 알 수 없다.
    현재 셀은 이미 선택색이라 강조를 겹치지 않는다. }
  var LHighlight := CellHighlightText(ACol);

  { ── 둘째 줄(SubTextColumn) ──
    주의: 위·아래 <b>모두 같은 강조 경로</b>를 탄다. 앱이 OnDrawCell 로 두 줄을 직접 그리면
    그리드가 해 주던 찾기 강조가 조용히 사라지는데(앱에서 실측), 그것을 없애려고 둔 기능이다. }
  var LSub := '';
  if FColumns[ACol].SubTextColumn >= 0 then
  begin
    var LSubCol := FColumns[ACol].SubTextColumn;
    if (LSubCol < FColumns.Count) and (LSubCol <> ACol) then
    begin
      LSub := GetCell(LSubCol, LDataRow);
      if LSub = NullMarker then
      begin
        LSub := '';
      end
      else
      begin
        LSub := FormatDisplayValue(LSub, FColumns[LSubCol], LDataRow);
      end;
    end;
  end;

  if LSub <> '' then
  begin
    { 두 줄을 칸 <b>가운데</b>에 모은다 — 위아래로 나누기만 하면 행이 높을 때 서로 멀어진다. }
    var LMainH := D2D.TextHeight('Ag');
    var LDelta := FColumns[ACol].SubTextFontDelta;
    var LSubSize := Canvas.Font.Size + LDelta;
    if LSubSize < 6 then
    begin
      LSubSize := 6;
    end;

    D2D.SetFont(Canvas.Font.Name, LSubSize);
    var LSubH := D2D.TextHeight('Ag');

    { 글꼴을 되돌린다 — 위 줄은 원래 크기로 그려야 한다. }
    D2D.SetFont(Canvas.Font.Name, Canvas.Font.Size);

    var LTotal := LMainH + LSubH;
    var LTop := LRect.Top + (LRect.Height - LTotal) div 2;
    if LTop < LRect.Top then
    begin
      LTop := LRect.Top;
    end;

    var LMainRect := Rect(LRect.Left, LTop, LRect.Right, LTop + LMainH);
    var LSubRect := Rect(LRect.Left, LTop + LMainH, LRect.Right, LTop + LTotal);

    if LHighlight <> '' then
    begin
      D2D.DrawTextRectHighlight(LMainRect, LText, LAlign, Canvas.Font.Color,
        LHighlight, FFindHighlightColor, clNone);
    end
    else
    begin
      D2D.DrawTextRect(LMainRect, LText, LAlign, Canvas.Font.Color);
    end;

    { 주의: 그리드에서 <c>Theme</c> 는 <b>프로퍼티</b>(TGridTheme)라 <c>Theme('...')</c> 로
      토큰을 물을 수 없다 — 색은 그리드가 이미 들고 있는 집합에서 고른다.
      HintFont 는 "값이 아닌 보조 글자" 자리라 둘째 줄의 성격과 맞는다. }
    var LSubColor := FColumns[ACol].SubTextColor;
    if (LSubColor = clNone) or (LSubColor = clDefault) then
    begin
      LSubColor := FColors.HintFont;
    end;

    D2D.SetFont(Canvas.Font.Name, LSubSize);
    try
      if LHighlight <> '' then
      begin
        D2D.DrawTextRectHighlight(LSubRect, LSub, LAlign, LSubColor,
          LHighlight, FFindHighlightColor, clNone);
      end
      else
      begin
        D2D.DrawTextRect(LSubRect, LSub, LAlign, LSubColor);
      end;
    finally
      { 주의: 반드시 되돌린다 — 캔버스는 <b>다음 셀에도 그대로</b> 쓰인다. 안 되돌리면
        그 뒤 모든 셀이 작은 글씨가 되는데, 오류는 나지 않는다(앱에서 실측한 함정). }
      D2D.SetFont(Canvas.Font.Name, Canvas.Font.Size);
    end;

    Exit;
  end;

  if LHighlight <> '' then
  begin
    { 배경은 칠하지 않는다(clNone) — 글자색만 바꾼다. }
    D2D.DrawTextRectHighlight(LRect, LText, LAlign, Canvas.Font.Color,
      LHighlight, FFindHighlightColor, clNone);

    Exit;
  end;

  D2D.DrawTextRect(LRect, LText, LAlign, Canvas.Font.Color);
end;

procedure TCustomGrid.PaintFooterCell(ACol, AX, AWidth, ATop, ABottom: Integer);
begin
  var LD := D2D;

  LD.FillRect(Rect(AX, ATop, AX + AWidth, ABottom), FColors.HeaderBg);

  var LText := CalcFooterValue(ACol);
  if LText <> '' then
  begin
    PaintFooterBox(AX, AWidth, ATop, ABottom);

    var LRect := Rect(AX + Sc96(PAD_SM_96), ATop, AX + AWidth - Sc96(PAD_SM_96), ABottom);
    var LOwnText := FColumns[ACol].FooterText <> '';
    if FColumns[ACol].FooterBold then
    begin
      LD.SetFont(Font.Name, Font.Size, True);
    end;

    { 어떤 집계인지 왼쪽에 흐리게 표시 — 값만 있으면 합계인지 평균인지 알 수 없다.
      주의: 칸이 좁아 값과 겹칠 것 같으면 생략한다(값이 잘리는 쪽이 더 나쁘다). }
    if FShowFooterFunction and not LOwnText then
    begin
      var LTag := FColumns[ACol].FooterFunction.ToString;
      if (LTag <> '') and
        (AWidth - Sc96(PAD_SM_96) * 2 > LD.TextWidth(LTag) + LD.TextWidth(LText) + Sc96(FOOTER_TAG_GAP_96)) then
      begin
        LD.DrawTextRect(LRect, LTag, taLeftJustify, FColors.NullFont, 0.85);
      end;
    end;

    { 푸터 집계값은 항상 우측정렬(숫자 합계/평균 등), 앱이 정한 글은 열의 정렬대로 }
    var LAlign := taRightJustify;
    if LOwnText then
    begin
      LAlign := FColumns[ACol].Alignment;
    end;

    LD.DrawTextRect(LRect, LText, LAlign, FColors.HeaderFont);
    if FColumns[ACol].FooterBold then
    begin
      LD.SetFont(Font.Name, Font.Size);
    end;
  end;
end;

{ 푸터는 띠 한 장이고, 값이 있는 칸만 얇은 테두리의 상자다(열 사이 세로줄은 없다). 글자 자리는 본문 셀과 같다 —
  상자는 그 바깥에 그려 글이 여백만큼 밀리지 않는다. }
procedure TCustomGrid.PaintFooterBox(AX, AWidth, ATop, ABottom: Integer);
begin
  var LBox := Rect(AX + Sc96(FOOTER_BOX_H_96), ATop + Sc96(FOOTER_BOX_V_96),
    AX + AWidth - Sc96(FOOTER_BOX_H_96) - 1, ABottom - Sc96(FOOTER_BOX_V_96));
  if (LBox.Right - LBox.Left < Sc96(4)) or (LBox.Bottom - LBox.Top < Sc96(4)) then
  begin
    Exit;
  end;

  D2D.FillRect(LBox, FColors.Background);
  D2D.DrawRect(LBox, FColors.HeaderLine);
end;

procedure TCustomGrid.PaintFooter;
var
  LX, LW: Integer;
  LDR, LTop, LBot: Integer;
  LD: TD2DCanvas;
begin
  if not FShowFooter then
    Exit;

  LD := D2D;
  LDR := DataRight;
  LTop := DataBottom;
  LBot := LTop + Sc96(FFooterHeight);

  { 띠 위에 선을 긋지 않는다: 칸이 제 자리를 다시 채워, 열이 끝난 오른쪽 빈 곳에만 선이 남았다 }
  LD.FillRect(Rect(0, LTop, LDR, LBot), FColors.HeaderBg);

  var LIndOfs := IndicatorOffset;
  var LFixedW := FixedColsWidth;
  var LScrollAreaLeft := LIndOfs + LFixedW;

  var LScrollAreaRight := LDR - FixedColsRightWidth;
  var LSlots := CellSlots;

  { ---- Pass 1: 비고정 컬럼 ---- }
  LD.PushClip(Rect(LScrollAreaLeft, LTop, LScrollAreaRight, LBot));

  for var S := 0 to High(LSlots) do
  begin
    if LSlots[S].Fixed <> gfkNone then
    begin
      Continue;
    end;

    LX := LIndOfs - FScrollLeft + LSlots[S].X;
    LW := LSlots[S].Width;

    if (LX + LW > LScrollAreaLeft) and (LX < LScrollAreaRight) then
    begin
      PaintFooterCell(LSlots[S].Col, LX, LW, LTop, LBot);
    end;
  end;

  LD.PopClip;

  { ---- Pass 2: 좌측 고정 컬럼 ---- }
  if HasFixedSlots(gfkLeft) then
  begin
    LD.PushClip(Rect(LIndOfs, LTop, LScrollAreaLeft, LBot));

    for var S := 0 to High(LSlots) do
    begin
      if LSlots[S].Fixed = gfkLeft then
      begin
        PaintFooterCell(LSlots[S].Col, LIndOfs + LSlots[S].X, LSlots[S].Width, LTop, LBot);
      end;
    end;

    LD.DrawVLine(LScrollAreaLeft - 1, LTop, LBot, FColors.HeaderLine, 1.0, Sc96(LINE_W_96));
    LD.PopClip;
  end;

  { ---- Pass 3: 우측 고정 컬럼 ---- }
  if HasFixedSlots(gfkRight) then
  begin
    LD.PushClip(Rect(LScrollAreaRight, LTop, LDR, LBot));

    for var S := 0 to High(LSlots) do
    begin
      if LSlots[S].Fixed = gfkRight then
      begin
        PaintFooterCell(LSlots[S].Col, LScrollAreaRight + LSlots[S].X, LSlots[S].Width, LTop, LBot);
      end;
    end;

    LD.DrawVLine(LScrollAreaRight, LTop, LBot, FColors.HeaderLine, 1.0, Sc96(LINE_W_96));
    LD.PopClip;
  end;

  { 인디케이터 영역 }
  if goIndicator in FOptions then
  begin
    LD.FillRect(Rect(0, LTop, Sc96(FIndicator.Width), LBot), FColors.HeaderBg);

    if goGridLines in FOptions then
      LD.DrawVLine(Sc96(FIndicator.Width) - 1, LTop, LBot, FColors.HeaderLine);
  end;
end;

function TCustomGrid.HeaderCheckState(ACol: Integer): Integer;
begin
  { 주의: OnCanCheck 가 걸려 있으면 캐시하지 않는다 — 앱 상태에 따라 답이 바뀌어도 데이터
    스탬프는 오르지 않으므로 낡은 상태를 그리게 된다. 가상 모드도 데이터가 앱 쪽이라 같다. }
  if (FDataMode <> gdmInternal) or Assigned(FOnCanCheck) then
  begin
    Exit(ComputeHeaderCheckState(ACol));
  end;

  var LRows := GetRowCount;
  if (FHeaderCheckStamp <> FDataStamp) or (FHeaderCheckRows <> LRows) then
  begin
    FHeaderCheckCache.Clear;
    FHeaderCheckStamp := FDataStamp;
    FHeaderCheckRows := LRows;
  end;

  if FHeaderCheckCache.TryGetValue(ACol, Result) then
  begin
    Exit;
  end;

  Result := ComputeHeaderCheckState(ACol);
  FHeaderCheckCache.Add(ACol, Result);
end;

function TCustomGrid.ComputeHeaderCheckState(ACol: Integer): Integer;
begin
  Result := 0;
  var LTotal := GetRowCount;
  if LTotal = 0 then
    Exit;

  { 주의: 화면 행을 데이터 행으로 옮겨 센다 — 화면 인덱스를 그대로 GetCell 에 넘기면
    정렬·필터가 걸릴 때 엉뚱한 행을 세고, 새 항목 줄까지 세어 「전체」가 되지 않는다.
    행별로 못 고르는 행은 분모에서 뺀다 — 고를 수 있는 것이 다 켜졌으면 「전체」다. }
  var LChecked := 0;
  var LCountable := 0;
  for var I := 0 to LTotal - 1 do
  begin
    var LDataRow := MapRow(I);
    if (LDataRow < 0) or not CanCheckRow(ACol, LDataRow) then
    begin
      Continue;
    end;

    Inc(LCountable);
    if GridIsChecked(GetCell(ACol, LDataRow)) then
      Inc(LChecked);
  end;

  if (LChecked = 0) or (LCountable = 0) then
    Result := 0
  else
  if LChecked = LCountable then
    Result := 2
  else
    Result := 1;
end;

procedure TCustomGrid.ToggleHeaderCheck(ACol: Integer);
begin
  { 라디오 열은 전체 선택이 뜻이 없다. }
  if FColumns[ACol].CheckExclusive then
  begin
    Exit;
  end;

  { 주의: 칸 하나를 못 바꾸는 열은 머리글로도 못 바꾼다 — 칸의 관문(CanToggleCheck)에서 행과 무관한 부분을 그대로 본다.
    보여 주기만 하는 열(cmNever)과 조회 전용 그리드·열(cmAlways 가 아닌 한)에서는 아무것도 하지 않는다. }
  if (FColumns[ACol].CheckMode = cmNever) or not Enabled then
  begin
    Exit;
  end;

  if (FColumns[ACol].CheckMode <> cmAlways) and ((goReadOnly in FOptions) or FColumns[ACol].ReadOnly) then
  begin
    Exit;
  end;

  // 칸을 눌러 바꿀 때와 같은 값을 쓴다(ToggleBoolean 참조) — 한 열에 두 가지 표기가 섞이지 않게.
  var LNewVal := '1';
  if HeaderCheckState(ACol) = 2 then
  begin
    LNewVal := '0';
  end;

  var LKeyCol: Integer;
  var LKeyed := KeyedCheckColumn(ACol, LKeyCol);
  var LTracked := (FChangeTracker <> nil) and not LKeyed;
  var LChanged := False;

  { 필드에 붙은 열이면 행마다 레코드가 바뀐다 — 한 셀씩 쓰면 첫 레코드만 바뀌고 나머지는 말없이 버려진다. }
  if SavesRecords and not LKeyed and (FColumns[ACol].DataField <> '') then
  begin
    var LList := autofree TList<TGridCellWrite>.Create;
    for var I := 0 to GetRowCount - 1 do
    begin
      var LWrite := Default(TGridCellWrite);
      LWrite.Col := ACol;
      LWrite.DataRow := MapRow(I);
      LWrite.ViewRow := I;
      LWrite.Text := LNewVal;
      LWrite.Value := LNewVal;
      if (LWrite.DataRow >= 0) and not IsAppendRow(LWrite.DataRow) and CanCheckRow(ACol, LWrite.DataRow) and
        (GridIsChecked(GetCell(ACol, LWrite.DataRow)) <> GridIsChecked(LNewVal)) then
      begin
        LList.Add(LWrite);
      end;
    end;

    var LWrites := LList.ToArray;
    var LRefused: TArray<TGridRefusedCell> := nil;
    var LCount: Integer;
    if WroteRows(LWrites, LRefused, 0, True, LCount) then
    begin
      Invalidate;
      if LCount > 0 then
      begin
        DoCheckChange(ACol);
      end;

      Exit;
    end;
  end;

  { 헤더 체크는 열 전체를 한 번에 바꾼다 — 실행취소도 한 번이어야 한다.
    행별로 못 고르는 행은 건드리지 않는다. }
  BeginUndoBatch;
  try
    for var I := 0 to GetRowCount - 1 do
    begin
      var LDataRow := MapRow(I);
      if (LDataRow < 0) or IsAppendRow(LDataRow) or not CanCheckRow(ACol, LDataRow) then
      begin
        Continue;
      end;

      var LOld := GetCell(ACol, LDataRow);
      if GridIsChecked(LOld) = GridIsChecked(LNewVal) then
      begin
        Continue;
      end;

      if LTracked then
        FChangeTracker.TrackCellChange(ACol, LDataRow, LOld, LNewVal);

      SetCell(ACol, LDataRow, LNewVal);
      DoEditCommitted(ACol, LDataRow, LOld, LNewVal);
      LChanged := True;
    end;
  finally
    EndUndoBatch;
  end;

  Invalidate;

  { 행마다가 아니라 한 번 — 전체 선택은 사용자에게 한 동작이다. }
  if LChanged then
  begin
    DoCheckChange(ACol);
  end;
end;

procedure TCustomGrid.PaintHeaderCol(AColIndex, AX, ATop, ABot, AW, ATextY: Integer);
var
  LTitle: string;
  LRect: TRect;
  LD: TD2DCanvas;
begin
  LD := D2D;

  { ekCheckBox + ShowHeaderCheckBox: 헤더 마스터 체크박스(전체/일부/없음).
    텍스트·정렬·필터 표시를 생략하고 체크박스만 그린다. }
  if (GetEffectiveEditorKind(AColIndex) = ekCheckBox) and
     FColumns[AColIndex].ShowHeaderCheckBox and not FColumns[AColIndex].CheckExclusive then
  begin
    LD.FillRect(Rect(AX, ATop, AX + AW, ABot), FColors.HeaderBg);

    { 주의: 글리프는 Vcl.Glyphs 가 단일 출처다. 부분 선택(1)은 렌더러의 cgsIndeterminate 가
      가운데 가로 막대로 표현하므로 여기서 따로 그리지 않는다. }
    var LState := HeaderCheckState(AColIndex);
    var LBoxSize := MulDiv(14, CurrentPPI, 96);
    var LBoxX := AX + (AW - LBoxSize) div 2;
    var LBoxY := ATop + (ABot - ATop - LBoxSize) div 2;

    var LGlyphState := cgsUnchecked;
    if LState = 2 then
    begin
      LGlyphState := cgsChecked;
    end
    else
    if LState = 1 then
    begin
      LGlyphState := cgsIndeterminate;
    end;

    TGlyphs.DrawCheckBox(LD, Rect(LBoxX, LBoxY, LBoxX + LBoxSize, LBoxY + LBoxSize),
      LGlyphState, AColIndex = FHoverHeaderCol, Enabled, CurrentPPI);

    Exit;
  end;

  LTitle := FColumns[AColIndex].Title;

  { 주의: 엑셀식 열 글자는 <컬럼 번호>로 붙인다 — 보이는 순서가 아니다. 열을 숨기거나
    끌어 옮겨도 같은 열이 같은 글자를 지켜야 「C열」이라고 말할 수 있다. }
  case FHeaderStyle of
    ghsLetter:
      LTitle := ColumnLetter(AColIndex);

    ghsBoth:
      begin
        if LTitle = '' then
        begin
          LTitle := ColumnLetter(AColIndex);
        end
        else
        begin
          LTitle := ColumnLetter(AColIndex) + ' · ' + LTitle;
        end;
      end;
  end;

  LD.FillRect(Rect(AX, ATop, AX + AW, ABot), FColors.HeaderBg);
  LRect := Rect(AX + Sc96(PAD_SM_96), ATop + 1, AX + AW - Sc96(PAD_SM_96) - SortBtnShift(AColIndex), ABot - 1);
  { 주의: 머리글 맞춤은 값의 맞춤을 따라간다(gtaAuto) — 숫자 컬럼에서 값은 오른쪽인데
    머리글만 왼쪽이면 눈이 두 줄을 따로 읽는다. }
  var LTitleAlign := FColumns[AColIndex].Alignment;
  case FColumns[AColIndex].TitleAlignment of
    gtaLeft:   LTitleAlign := taLeftJustify;
    gtaCenter: LTitleAlign := taCenter;
    gtaRight:  LTitleAlign := taRightJustify;
  end;

  LD.DrawTextRect(LRect, LTitle, LTitleAlign, FColors.HeaderFont);

  { 정렬/필터 아이콘은 다음 조건에서만 표시:
      - 활성 상태(현재 정렬/필터가 적용됨) — 상태 피드백 필수
      - 해당 컬럼에 호버 중 — 조작 가능성 힌트
    유휴 상태 컬럼에서는 헤더 텍스트가 전체 너비를 사용하도록 숨긴다. }
  var LHover := (AColIndex = FHoverHeaderCol);
  var LSortIdx := -1;
  if FColumns[AColIndex].Sortable and (goSorting in FOptions) then
    LSortIdx := FindSortKeyIndex(AColIndex);
  var LFilterActive := (goFiltering in FOptions) and FColumns[AColIndex].Filterable
                      and IsColumnFiltered(AColIndex);

  { 정렬 표시 }
  if FColumns[AColIndex].Sortable and (goSorting in FOptions) and (LHover or (LSortIdx >= 0)) then
  begin
    var LSortRight := AX + AW - SortBtnShift(AColIndex);
    var LSortCX := LSortRight - Sc96(SORT_ICON_OFS_96) + Sc96(PAD_SM_96);
    var LSortCY := ATop + (ABot - ATop) div 2;

    LD.FillCircle(LSortCX, LSortCY, Sc96(BADGE_R_96), FColors.HeaderBg, 0.9);

    if LSortIdx >= 0 then
    begin
      PaintSortIndicator(LSortRight - Sc96(SORT_ICON_OFS_96), LSortCY, FSortKeys[LSortIdx].Order);

      if FSortKeys.Count > 1 then
      begin
        LD.SetFont(Font.Name, 7);
        LD.DrawText(IntToStr(LSortIdx + 1), LSortRight - Sc96(SORT_IDX_OFS_96), ATop + Sc96(PAD_XS_96), FColors.HeaderFont);
        LD.SetFont(Font.Name, Font.Size);
      end;
    end
    else
    begin
      { 호버 힌트 — 비활성 상태 상/하 삼각형. HeaderFont 색으로 밝게. }
      var LHintSz := MulDiv(3, FCurrentPPI, 96);
      var LHintGap := MulDiv(3, FCurrentPPI, 96);
      LD.DrawArrow(LSortCX, LSortCY - LHintGap, adUp, FColors.HeaderFont, LHintSz);
      LD.DrawArrow(LSortCX, LSortCY + LHintGap, adDown, FColors.HeaderFont, LHintSz);
    end;
  end;

  { 필터 단추 — 엑셀처럼 머리글 칸 오른쪽 끝의 네모 ▼, 늘 보인다(필터를 켠 컬럼만).
    주의: 마우스를 올려야 보이면 거를 수 있는 열인지 알 길이 없다 — 엑셀 자동 필터와 같이 늘 둔다.
    걸려 있으면 강조색으로 채워 어느 열이 걸렀는지 한눈에 보이게 한다. }
  if HasFilterBtn(AColIndex) then
  begin
    var LBox := Min(Sc96(FILTER_BOX_96), (ABot - ATop) - Sc96(PAD_XS_96) * 2);
    var LRight := AX + AW - (FilterBtnW - Sc96(FILTER_BOX_96)) div 2 - 1;
    var LTop := ATop + ((ABot - ATop) - LBox) div 2;
    var LBoxRect := Rect(LRight - LBox, LTop, LRight, LTop + LBox);
    var LArrowColor := FColors.HeaderFont;
    if LFilterActive then
    begin
      LD.FillRoundRect(LBoxRect, Sc96(2), FColors.FocusRect);
      LArrowColor := Vcl.Themes.Theme('text.inverse');
    end
    else
    begin
      var LFill := FColors.HeaderBg;
      if LHover then
      begin
        LFill := Vcl.Themes.Theme('button.hover');
      end;

      LD.FillRoundRect(LBoxRect, Sc96(2), LFill);
      LD.DrawRoundRectOutline(LBoxRect, Sc96(2), FColors.HeaderLine);
    end;

    LD.DrawArrow((LBoxRect.Left + LBoxRect.Right) div 2, (LBoxRect.Top + LBoxRect.Bottom) div 2 + 1, adDown,
      LArrowColor, MulDiv(4, FCurrentPPI, 96));
  end;

  if goGridLines in FOptions then
    LD.DrawVLine(AX + AW - 1, ATop, ABot, FColors.HeaderLine);

  { 헤더 대각선 — 좌상단→우하단 (옵션) }
  if FColumns[AColIndex].HeaderDiagonal then
    LD.DrawLine(AX, ATop, AX + AW - 1, ABot - 1, FColors.HeaderLine, 1.0, 1.0);
end;

procedure TCustomGrid.PaintHeader;
var
  LX, LW: Integer;
  LDR, LTop, LBot, LTextY: Integer;
  LColTop, LColBot: Integer;
begin
  if not FShowHeader then
    Exit;

  LDR := DataRight;
  LTop := GetExtraTopHeight;
  LBot := LTop + HeaderTotalHeight;

  var LD := D2D;

  { 헤더 배경 — 전체 너비로 채움 (컬럼 오른쪽 빈 영역 포함).
    하단 구분선은 컬럼 셀 fill 에 덮이지 않도록 PaintHeader 끝에서 그린다. }
  LD.FillRect(Rect(0, LTop, ClientWidth, LBot), FColors.HeaderBg);

  { 밴드 줄 높이는 훅이 답한다 — 평면은 HeaderGroup 유무로 0 또는 절반. }
  var LBandsH := HeaderBandsHeight;
  LColTop := LTop + LBandsH;
  LColBot := LBot;

  var LColH := LColBot - LColTop;
  LTextY := LColTop + (LColH - LD.TextHeight('Wg')) div 2;
  var LIndOfs := IndicatorOffset;
  var LFixedW := FixedColsWidth;
  var LScrollAreaLeft := LIndOfs + LFixedW;

  var LFixedRightStart := FixedRightStartIndex;
  var LScrollAreaRight := LDR - FixedColsRightWidth;
  var LSlots := CellSlots;

  { ---- Pass 1: 비고정 컬럼 (D2D 클리핑) ---- }
  LD.PushClip(Rect(LScrollAreaLeft, LTop, LScrollAreaRight, LBot));

  for var S := 0 to High(LSlots) do
  begin
    if LSlots[S].Fixed <> gfkNone then
    begin
      Continue;
    end;

    LX := LIndOfs - FScrollLeft + LSlots[S].X;
    LW := LSlots[S].Width;

    if (LW > 0) and (LX + LW > LScrollAreaLeft) and (LX < LScrollAreaRight) then
    begin
      { 밴드에 속하지 않은 컬럼은 밴드 영역까지 헤더를 늘린다(빈칸 방지). }
      var LCTop := ColumnHeaderTop(LSlots[S].Col, LTop, LColTop);
      var LCBot := ColumnHeaderBottom(LSlots[S].Col, LCTop, LColBot);
      var LCTextY := LCTop + ((LCBot - LCTop) - LD.TextHeight('Wg')) div 2;
      PaintHeaderCol(LSlots[S].Col, LX, LCTop, LCBot, LW, LCTextY);
    end;
  end;

  { 밴드 영역 — 평면은 HeaderGroup 한 줄, 파생은 계층 밴드. }
  PaintHeaderBandArea(LTop, LColTop, gfkNone, LIndOfs - FScrollLeft,
    LScrollAreaLeft, LScrollAreaRight);

  LD.PopClip;

  { ---- Pass 2: 좌측 고정 컬럼 ---- }
  if HasFixedSlots(gfkLeft) then
  begin
    LD.PushClip(Rect(LIndOfs, LTop, LScrollAreaLeft, LBot));

    for var S := 0 to High(LSlots) do
    begin
      if LSlots[S].Fixed = gfkLeft then
      begin
        var LCTop := ColumnHeaderTop(LSlots[S].Col, LTop, LColTop);
        var LCBot := ColumnHeaderBottom(LSlots[S].Col, LCTop, LColBot);
        var LCTextY := LCTop + ((LCBot - LCTop) - LD.TextHeight('Wg')) div 2;
        PaintHeaderCol(LSlots[S].Col, LIndOfs + LSlots[S].X,
          LCTop, LCBot, LSlots[S].Width, LCTextY);
      end;
    end;

    PaintHeaderBandArea(LTop, LColTop, gfkLeft, LIndOfs,
      LIndOfs, LScrollAreaLeft);

    LD.DrawVLine(LScrollAreaLeft - 1, LTop, LBot, FColors.HeaderLine, 1.0, Sc96(LINE_W_96));
    LD.PopClip;
  end;

  { ---- Pass 3: 우측 고정 컬럼 ---- }
  if HasFixedSlots(gfkRight) then
  begin
    LD.PushClip(Rect(LScrollAreaRight, LTop, LDR, LBot));

    for var S := 0 to High(LSlots) do
    begin
      if LSlots[S].Fixed = gfkRight then
      begin
        var LCTop := ColumnHeaderTop(LSlots[S].Col, LTop, LColTop);
        var LCBot := ColumnHeaderBottom(LSlots[S].Col, LCTop, LColBot);
        var LCTextY := LCTop + ((LCBot - LCTop) - LD.TextHeight('Wg')) div 2;
        PaintHeaderCol(LSlots[S].Col, LScrollAreaRight + LSlots[S].X,
          LCTop, LCBot, LSlots[S].Width, LCTextY);
      end;
    end;

    { 밴드도 같은 영역에 그린다 — 없으면 우측 고정 컬럼 위만 빈 띠가 된다. }
    PaintHeaderBandArea(LTop, LColTop, gfkRight, LScrollAreaRight,
      LScrollAreaRight, LDR);

    LD.DrawVLine(LScrollAreaRight, LTop, LBot, FColors.HeaderLine, 1.0, Sc96(LINE_W_96));
    LD.PopClip;
  end;

  { 인디케이터 헤더 }
  if goIndicator in FOptions then
  begin
    LD.FillRect(Rect(0, LTop, Sc96(FIndicator.Width), LBot), FColors.HeaderBg);

    { 체크마크 — 캔버스 헬퍼(폴리곤). 직선 두 개로 그리면 꺾이는 지점에서 두께가 튄다
      (DrawCheckmark 주석의 리뷰 108 참조). }
    var LCX := Sc96(FIndicator.Width) div 2;
    var LCY := LTop + Sc96(FHeaderHeight) div 2;
    LD.DrawCheckmark(LCX, LCY, MulDiv(10, FCurrentPPI, 96), FColors.HeaderFont);

    if goGridLines in FOptions then
      LD.DrawVLine(Sc96(FIndicator.Width) - 1, LTop, LBot, FColors.HeaderLine);
  end;

  { 헤더 하단 구분선 — 컬럼 셀 fill 위에 그려 전체 너비에서 항상 보이도록 }
  LD.DrawHLine(0, ClientWidth, LBot - 1, FColors.HeaderLine);
end;

function TCustomGrid.ColumnClass: TGridColumnClass;
begin
  Result := TGridColumn;
end;

procedure TCustomGrid.CellPressed(ACol, ADataRow: Integer; AOnColumn: Boolean);
begin
  if Assigned(FOnCellClick) then
  begin
    FOnCellClick(Self, ACol, ADataRow);
  end;
end;

procedure TCustomGrid.HeaderPressed(ACol: Integer);
begin
  // 기반은 할 일이 없다 — OnHeaderClick 은 정렬 단추와 전체 체크가 스스로 부른다.
end;

function TCustomGrid.CellPainter(ADataRow: Integer): TGridCellPainter;
begin
  Result := gcpGrid;
end;

procedure TCustomGrid.QueueHandledCell(const ACell: TGridHandledCell);
begin
end;

procedure TCustomGrid.PaintHandledCells;
begin
end;

function TCustomGrid.PlainCellText(ACol, ADataRow: Integer; out AText: string): Boolean;
begin
  AText := '';
  if (GetEffectiveEditorKind(ACol) in [ekCheckBox, ekProgress, ekImage, ekButton]) or
     (FColumns[ACol].SubTextColumn >= 0) or (CellHighlightText(ACol) <> '') then
  begin
    Exit(False);
  end;

  var LText := GetCell(ACol, ADataRow);
  if LText = NullMarker then
  begin
    Exit(FNullStyle = nsNone);
  end;

  if LText.StartsWith('(BLOB') and LText.EndsWith(')') then
  begin
    Exit(False);
  end;

  Result := True;
  AText := if GetEffectiveEditorKind(ACol) = ekMemo then
    LText.Replace(#13#10, ' ', [rfReplaceAll]).Replace(#10, ' ', [rfReplaceAll]).Replace(#13, ' ', [rfReplaceAll])
    else FormatDisplayValue(LText, FColumns[ACol], ADataRow);
end;

procedure TCustomGrid.PaintCellAgain(ACol, ARow: Integer; const ARect, AClip: TRect);
begin
  D2D.PopStyleFont;
  D2D.PushClip(AClip);
  try
    D2D.SetFont(Canvas.Font.Name, Canvas.Font.Size, fsBold in Canvas.Font.Style, fsItalic in Canvas.Font.Style);
    PaintCell(ACol, ARow, ARect.Left, ARect.Top, ARect.Width, ARect.Height);
  finally
    D2D.PopClip;
    PushPartFont(FItemPartStyle);
  end;
end;

procedure TCustomGrid.AssignItemFont(AFont: TFont);
begin
  AFont.Assign(Font);
  if FItemPartStyle.FontName <> '' then
  begin
    AFont.Name := FItemPartStyle.FontName;
  end;

  if FItemPartStyle.FontSize > 0 then
  begin
    AFont.Size := FItemPartStyle.FontSize;
  end;

  if FItemPartStyle.FontStyleSet then
  begin
    AFont.Style := FItemPartStyle.FontStyle;
  end;
end;

function TCustomGrid.RowGround(ARow: Integer): TColor;
begin
  Result := if (goAlternateRows in FOptions) and (FAlternateRowInterval > 0) and
    ((ARow div FAlternateRowInterval) mod 2 = 1) then FColors.AltRow else FColors.Background;
end;

procedure TCustomGrid.PaintDataCell(const ACtx: TRowPaintCtx;
  ACol, AX, AWidth: Integer; AFillBg: Boolean);
var
  LCondBg: TColor;
  LCondFg: TColor;
  LCondStyle: TFontStyles;
begin
  var LD := D2D;
  var LY := ACtx.Y;
  var LH := ACtx.Height;

  { 고정 영역은 스크롤된 셀이 이 자리를 지나가므로 배경부터 덮는다. }
  if AFillBg then
  begin
    LD.FillRect(Rect(AX, LY, AX + AWidth, LY + LH), ACtx.BgColor);
  end;

  var LCellSelected := IsCellSelected(ACol, ACtx.Row);

  { 병합된 칸은 뒤에 PaintMergedCells 가 통째로 그린다 }
  var LPainter := CellPainter(ACtx.DataRow);
  var LMerge: TMergeRange;
  if (LPainter <> gcpGrid) and ACtx.HasRowMerge and FindMerge(ACol, ACtx.Row, LMerge) then
  begin
    LPainter := gcpGrid;
  end;

  var LHandled := Default(TGridHandledCell);
  if LPainter <> gcpGrid then
  begin
    LHandled.Col := ACol;
    LHandled.Row := ACtx.Row;
    LHandled.DataRow := ACtx.DataRow;
    LHandled.Bounds := Rect(AX, LY, AX + AWidth, LY + LH);
    LHandled.Clip := TRect.Intersect(LHandled.Bounds, ACtx.Pane);
    LHandled.Selected := ((ACtx.RowSelected and SelectionCoversColumn(ACol)) or LCellSelected) and ACtx.SelVisible and
      not IsRangeActiveCell(ACol, ACtx.Row);
    LHandled.RowSelected := LHandled.Selected and ACtx.RowSelected;
    LHandled.Ground := RowGround(ACtx.Row);
    LHandled.FontColor := FColors.FontColor;
    if goGridLines in FOptions then
    begin
      { 아래 선은 미리보기 밴드가 있으면 밴드 밑에 있고, 여러 줄로 쌓은 행에서는 마지막 줄에만 있다 }
      var LLine := System.Math.Max(1, Round(FGridLineWidth));
      Dec(LHandled.Bounds.Right, LLine);
      if LHandled.Bounds.Bottom = RowTop(ACtx.Row) + GetActualRowHeight(ACtx.Row) then
      begin
        Dec(LHandled.Bounds.Bottom, LLine);
      end;
    end;

    if (ACol = ACtx.FirstVisCol) and (ACtx.GroupIndent > 0) and (AWidth > ACtx.GroupIndent + 8) then
    begin
      Inc(LHandled.Bounds.Left, ACtx.GroupIndent);
    end;
  end;

  if LPainter = gcpHandler then
  begin
    LD.FillRect(Rect(AX, LY, AX + AWidth, LY + LH), LHandled.Ground);
    if goGridLines in FOptions then
    begin
      LD.DrawVLine(AX + AWidth - 1, LY, LY + LH, FColors.GridLine, 1.0, FGridLineWidth);
    end;

    QueueHandledCell(LHandled);
    Exit;
  end;

  LHandled.Ground := if (FHoverRow = ACtx.Row) and not (ACtx.RowSelected and SelectionCoversWholeRow) then
    BlendColor(ACtx.BgColor, FColors.Selection, 0.18) else ACtx.BgColor;

  { 셀 스타일의 글꼴 모양은 선택·수정된 셀에서도 남는다. 배경과 글자색은 일반 셀에만. }
  var LCondMatch := EvalCellStyle(ACol, ACtx.DataRow, LCondBg, LCondFg, LCondStyle);

  if IsRangeActiveCell(ACol, ACtx.Row) then
  begin
    { 범위 안이라도 활성 셀은 비워 둔다 — 배경을 확실히 덮어야 앞 패스가 칠한 색이 남지 않는다. }
    LD.FillRect(Rect(AX, LY, AX + AWidth, LY + LH), ACtx.BgColor);
    LHandled.Ground := ACtx.BgColor;
    LHandled.Selected := False;
    Canvas.Font.Color := ACtx.FontColor;
  end
  else
  if ((ACtx.RowSelected and SelectionCoversColumn(ACol)) or LCellSelected) and ACtx.SelVisible then
  begin
    LD.FillRect(Rect(AX, LY, AX + AWidth, LY + LH), FColors.Selection);
    LHandled.Ground := FColors.Selection;
    Canvas.Font.Color := FColors.SelectionFont;
  end
  else if (ACtx.RowState = rsNormal) and (FChangeTracker <> nil) and
          FChangeTracker.IsCellModified(ACol, ACtx.DataRow) then
  begin
    LD.FillRect(Rect(AX, LY, AX + AWidth, LY + LH), FColors.ModifiedBg);
    LHandled.Ground := FColors.ModifiedBg;
    Canvas.Font.Color := ACtx.FontColor;
  end
  else
  begin
    { 조건부 서식 — 일반(else) 케이스에만 적용. 선택/수정 우선. }
    if LCondMatch then
    begin
      if LCondBg <> clDefault then
      begin
        LD.FillRect(Rect(AX, LY, AX + AWidth, LY + LH), LCondBg);
        LHandled.Ground := LCondBg;
      end;

      if LCondFg <> clDefault then
        Canvas.Font.Color := LCondFg
      else
        Canvas.Font.Color := ACtx.FontColor;
    end
    else
      Canvas.Font.Color := ACtx.FontColor;

    { 데이터바 — 배경 위, PaintCell(텍스트) 아래에 부분 막대 오버레이 }
    var LBarFrac: Single;
    var LBarCol: TColor;
    if EvalDataBar(ACol, ACtx.DataRow, LBarFrac, LBarCol) then
    begin
      var LBarW := Round(AWidth * LBarFrac);
      if LBarW > 0 then
      begin
        var LPad := System.Math.Max(1, LH div 10);
        LD.FillRect(Rect(AX, LY + LPad, AX + LBarW, LY + LH - LPad), LBarCol, 0.5);
      end;
    end;
  end;

  if LCondMatch and (LCondStyle <> []) then
    D2D.SetFont(Font.Name, Font.Size, fsBold in LCondStyle, fsItalic in LCondStyle);

  if LPainter <> gcpGrid then
  begin
    LHandled.FontColor := Canvas.Font.Color;
    if LCondMatch then
    begin
      LHandled.FontStyle := LCondStyle;
    end;

    QueueHandledCell(LHandled);
  end;

  if (ACol = ACtx.FirstVisCol) and (ACtx.GroupIndent > 0) and (AWidth > ACtx.GroupIndent + 8) then
    PaintCell(ACol, ACtx.Row, AX + ACtx.GroupIndent, LY, AWidth - ACtx.GroupIndent, LH)
  else
    PaintCell(ACol, ACtx.Row, AX, LY, AWidth, LH);

  { 조건부 서식 D2D 폰트 복원 }
  if LCondMatch and (LCondStyle <> []) then
    D2D.SetFont(Font.Name, Font.Size);

  if goGridLines in FOptions then
    LD.DrawVLine(AX + AWidth - 1, LY, LY + LH, FColors.GridLine, 1.0, FGridLineWidth);

  if ACtx.RowState = rsDeleted then
    LD.DrawHLine(AX + Sc96(PAD_XS_96), AX + AWidth - Sc96(PAD_XS_96), LY + LH div 2, FColors.DeletedFont);
end;

procedure TCustomGrid.PaintRow(ARow, AY: Integer);
var
  LX, LW, LH: Integer;
  LRowSelected: Boolean;
  LBgColor, LFontColor: TColor;
  LDR, LDataRow: Integer;
  LRowState: TGridRowState;
  LD: TD2DCanvas;
  LHasRowMerge: Boolean;
begin
  { 디테일 제목·데이터 행: 컬럼이 다르므로 별도 렌더 후 즉시 반환 }
  if IsDetailRow(ARow) then
  begin
    PaintDetailRow(ARow, AY);

    Exit;
  end;

  { 그룹헤더/그룹푸터 행: 별도 렌더 후 즉시 반환 }
  if IsGrouped and (ARow >= 0) and (ARow < FDisplayRows.Count) then
  begin
    if FDisplayRows[ARow].Kind = drGroupHeader then
    begin
      PaintGroupHeaderRow(ARow, AY);
      Exit;
    end;

    if FDisplayRows[ARow].Kind = drGroupFooter then
    begin
      PaintGroupFooterRow(ARow, AY);
      Exit;
    end;
  end;

  LD := D2D;

  { 주의: 셀을 그릴 높이에서 미리보기 밴드를 뺀다 — 셀 배경·격자선이 밴드까지 덮으면
    미리보기 글자가 그 위에 겹쳐 보인다. 밴드는 이 행 렌더 끝에서 따로 그린다. }
  var LPreviewH := PreviewBandHeight(ARow);
  LH := GetActualRowHeight(ARow) - LPreviewH;

  LRowSelected := (FSelectionMode = smRow) and FSelectedRows.Contains(ARow);
  { 선택 강조 가시성 — HideSelection 이 켜져 있으면 포커스가 있을 때만 표시 }
  var LSelVisible := (not FHideSelection) or Focused;
  LDR := DataRight;
  LDataRow := MapRow(ARow);

  { PERF-7: 이 행에 걸리는 머지가 하나라도 있는지 1회 검사. 없으면 아래
    컬럼 × 2 pass 루프에서 FindMerge 호출을 완전히 생략 (O(merges × cols × 2)
    → O(merges)). 대부분의 데이터 행은 머지가 없음. }
  LHasRowMerge := False;
  if MergeCount > 0 then
    for var K := 0 to MergeCount - 1 do
    begin
      var LRM := MergeItem(K);
      if (ARow >= LRM.Row) and (ARow < LRM.Row + LRM.RowSpan) then
      begin
        LHasRowMerge := True;
        Break;
      end;
    end;

  if FChangeTracker <> nil then
    LRowState := FChangeTracker.GetRowState(LDataRow)
  else
    LRowState := rsNormal;

  { 행 배경색 — SelectionCoversWholeRow 가 False 면(TreeList 의 이름 열 전용 모드)
    행 전체를 선택색으로 칠하지 않는다. 강조는 아래 컬럼 루프가 셀 단위로 담당한다. }
  if LRowSelected and SelectionCoversWholeRow then
    LBgColor := FColors.Selection
  else
  if (LRowState = rsInserted) and (FChangeTracker <> nil) then
    LBgColor := FColors.InsertedBg
  else if (goAlternateRows in FOptions) and (FAlternateRowInterval > 0) and
    ((ARow div FAlternateRowInterval) mod 2 = 1) then
    LBgColor := FColors.AltRow
  else
    LBgColor := FColors.Background;

  LD.FillRect(Rect(0, AY, LDR, AY + LH), LBgColor);

  { 호버 — 선택색 위에는 덧칠하지 않는다. 선택과 호버가 겹치면 어느 쪽이 선택인지
    알 수 없어지고, 마우스를 움직이는 것만으로 선택이 옮겨간 것처럼 보인다. }
  if (FHoverRow = ARow) and not (LRowSelected and SelectionCoversWholeRow) then
  begin
    LD.FillRect(Rect(0, AY, LDR, AY + LH), FColors.Selection, 0.18);
  end;

  { 폰트 색상 — 행 전체 강조가 아닐 때는 일반 글자색을 기본으로 두고,
    강조가 실제로 칠해지는 셀에서만 컬럼 루프가 SelectionFont 로 덮어쓴다.
    (여기서 무조건 SelectionFont 를 쓰면 강조 밖 셀이 배경과 같은 색 글자가 되어 안 보인다.) }
  if LRowSelected and SelectionCoversWholeRow then
    LFontColor := FColors.SelectionFont
  else
  if LRowState = rsDeleted then
    LFontColor := FColors.DeletedFont
  else
    LFontColor := FColors.FontColor;
  Canvas.Font.Color := LFontColor;

  var LIndOfs := IndicatorOffset;
  var LFixedW := FixedColsWidth;
  var LScrollAreaLeft := LIndOfs + LFixedW;

  { 그룹 모드 데이터행 들여쓰기 — 첫 보이는 컬럼의 내용을 그룹 깊이만큼 우측으로.
    배경/그리드선은 별도로 그려지므로 PaintCell 의 AX/AW 만 조정한다. }
  var LGroupIndent := 0;
  var LFirstVisCol := -1;
  if IsGrouped then
  begin
    LGroupIndent := FGroupColumns.Count * MulDiv(16, FCurrentPPI, 96);
    for var FV := 0 to FColumns.Count - 1 do
    begin
      if FColumns[FV].Visible then
      begin
        LFirstVisCol := FV;
        Break;
      end;
    end;
  end;

  { 행 단위로 한 번만 계산해 세 패스가 공유한다. }
  var LCtx := Default(TRowPaintCtx);
  LCtx.Row := ARow;
  LCtx.DataRow := LDataRow;
  LCtx.Y := AY;
  LCtx.Height := LH;
  LCtx.RowSelected := LRowSelected;
  LCtx.SelVisible := LSelVisible;
  LCtx.HasRowMerge := LHasRowMerge;
  LCtx.RowState := LRowState;
  LCtx.BgColor := LBgColor;
  LCtx.FontColor := LFontColor;
  LCtx.GroupIndent := LGroupIndent;
  LCtx.FirstVisCol := LFirstVisCol;

  var LFixedRightStart := FixedRightStartIndex;
  var LScrollAreaRight := LDR - FixedColsRightWidth;
  var LSlots := SlotsForRow(ARow);

  { 줄 배치는 LineBounds 하나가 답한다 — 평면 그리드는 RowLineCount = 1 이라 행 높이 그대로다. }
  var LMultiLine := RowLineCount > 1;

  { ---- Pass 1: 비고정 컬럼 (D2D 클리핑) ---- }
  LD.PushClip(Rect(LScrollAreaLeft, AY, LScrollAreaRight, AY + LH));
  LCtx.Pane := Rect(LScrollAreaLeft, AY, LScrollAreaRight, Min(AY + LH, DataBottom));

  for var S := 0 to High(LSlots) do
  begin
    if LSlots[S].Fixed <> gfkNone then
    begin
      Continue;
    end;

    LX := LIndOfs - FScrollLeft + LSlots[S].X;
    LW := LSlots[S].Width;

    if (LW <= 0) or (LX + LW <= LScrollAreaLeft) or (LX >= LScrollAreaRight) then
    begin
      Continue;
    end;

    var LMerge: TMergeRange;
    if LHasRowMerge and FindMerge(LSlots[S].Col, ARow, LMerge) and
       ((LMerge.Col <> LSlots[S].Col) or (LMerge.Row <> ARow)) then
    begin
      Continue;
    end;

    SetRowCtxLine(LCtx, AY, LH, LSlots[S], LMultiLine);
    PaintDataCell(LCtx, LSlots[S].Col, LX, LW, False);
  end;

  LD.PopClip;

  { ---- Pass 2: 좌측 고정 컬럼 ---- }
  if HasFixedSlots(gfkLeft) then
  begin
    LD.PushClip(Rect(LIndOfs, AY, LScrollAreaLeft, AY + LH));
    LCtx.Pane := Rect(LIndOfs, AY, LScrollAreaLeft, Min(AY + LH, DataBottom));

    for var S := 0 to High(LSlots) do
    begin
      if LSlots[S].Fixed <> gfkLeft then
      begin
        Continue;
      end;

      LX := LIndOfs + LSlots[S].X;
      LW := LSlots[S].Width;

      var LMerge2: TMergeRange;
      if LHasRowMerge and FindMerge(LSlots[S].Col, ARow, LMerge2) and
         ((LMerge2.Col <> LSlots[S].Col) or (LMerge2.Row <> ARow)) then
      begin
        Continue;
      end;

      SetRowCtxLine(LCtx, AY, LH, LSlots[S], LMultiLine);
      PaintDataCell(LCtx, LSlots[S].Col, LX, LW, True);
    end;

    LD.PopClip;
  end;

  { ---- Pass 3: 우측 고정 컬럼 ---- }
  if HasFixedSlots(gfkRight) then
  begin
    LD.PushClip(Rect(LScrollAreaRight, AY, LDR, AY + LH));
    LCtx.Pane := Rect(LScrollAreaRight, AY, LDR, Min(AY + LH, DataBottom));

    for var S := 0 to High(LSlots) do
    begin
      if LSlots[S].Fixed <> gfkRight then
      begin
        Continue;
      end;

      LX := LScrollAreaRight + LSlots[S].X;
      LW := LSlots[S].Width;

      var LMerge3: TMergeRange;
      if LHasRowMerge and FindMerge(LSlots[S].Col, ARow, LMerge3) and
         ((LMerge3.Col <> LSlots[S].Col) or (LMerge3.Row <> ARow)) then
      begin
        Continue;
      end;

      SetRowCtxLine(LCtx, AY, LH, LSlots[S], LMultiLine);
      PaintDataCell(LCtx, LSlots[S].Col, LX, LW, True);
    end;

    LD.PopClip;
  end;

  { 인디케이터 }
  if goIndicator in FOptions then
  begin
    LD.FillRect(Rect(0, AY, Sc96(FIndicator.Width), AY + LH), FColors.HeaderBg);

    var LIndHandled := False;
    if Assigned(FOnDrawIndicator) then
      FOnDrawIndicator(Self, LD, MapRow(ARow), Rect(0, AY, Sc96(FIndicator.Width), AY + LH), LIndHandled);

    if not LIndHandled then
    begin
      { 행 포인터 ▶ }
      if (goRowPointer in FOptions) and (ARow = FRow) then
      begin
        var LArrowSize := Min(LH, Sc96(ROW_ARROW_MAX_96)) div 2;
        var LCY := AY + LH div 2;
        LD.DrawArrow(Sc96(ROW_ARROW_LEFT_96) + LArrowSize div 2, LCY, adRight, FColors.SelectionFont, LArrowSize);
      end;

      { 행 번호 }
      if FIndicator.Mode = imRowNumber then
      begin
        var LShowNum := False;
        var LIsCurrent := (ARow = FRow);

        case FIndicator.NumberMode of
          inmAll:
            LShowNum := True;
          inmInterval:
            LShowNum := LIsCurrent or ((ARow + 1) mod FIndicator.NumberInterval = 0) or (ARow = 0);
          inmCurrentOnly:
            LShowNum := LIsCurrent;
        end;

        if LShowNum then
        begin
          var LHasSelectedCell := False;
          if (FSelectionMode <> smRow) and (FSelection.RangeCount > 0) then
            for var C := 0 to FColumns.Count - 1 do
              if FSelection.Contains(C, ARow) then
              begin
                LHasSelectedCell := True;
                Break;
              end;

          var LBold := LRowSelected or LHasSelectedCell or LIsCurrent;
          var LNumColor: TColor;
          if LBold then LNumColor := FColors.SelectionFont
          else
          begin
            LNumColor := FColors.NavBarText;
          end;

          LD.SetFont(FIndicator.Font.Name, FIndicator.Font.Size, LBold);
          var LNum := IntToStr(ARow + 1);
          LD.DrawText(LNum, Sc96(FIndicator.Width) - LD.TextWidth(LNum) - Sc96(PAD_SM_96),
            AY + (LH - LD.TextHeight('0')) div 2, LNumColor);
          LD.SetFont(Font.Name, Font.Size);
        end;
      end;
    end;

    { 변경 마커 }
    if FChangeTracker <> nil then
    begin
      var LBarColor: TColor := clNone;
      case LRowState of
        rsInserted: LBarColor := $00CC00;
        rsDeleted:  LBarColor := $0000CC;
      else
        if FChangeTracker.IsRowModified(LDataRow) then
          LBarColor := FColors.IndicatorModified;
      end;
      if LBarColor <> clNone then
        LD.FillRect(Rect(0, AY, Sc96(CHANGE_BAR_W_96), AY + LH), LBarColor);
    end;

    if goGridLines in FOptions then
      LD.DrawVLine(Sc96(FIndicator.Width) - 1, AY, AY + LH, FColors.HeaderLine);

    { 디테일 펼침 토글 — 공용 글리프를 쓴다(밴드 접기와 같은 수단). }
    var LDetailToggle := DetailToggleRect(ARow);

    if not LDetailToggle.IsEmpty then
    begin
      TGlyphs.DrawExpand(LD, LDetailToggle, IsDetailExpanded(LDataRow), False,
        CurrentPPI, egkDefault, FColors.HeaderFont);
    end;
  end;

  { 미리보기 밴드 — 셀을 다 그린 뒤 행 아래쪽에 행 전체 폭으로 한 줄 놓는다.
    주의: 컬럼 폭에 묶이지 않는 것이 요점이다(긴 설명·비고를 자르지 않고 보여 주는 자리). }
  if LPreviewH > 0 then
  begin
    var LText := RowPreviewText(ARow);
    if LText <> '' then
    begin
      var LPad := MulDiv(6, FCurrentPPI, 96);
      LD.DrawTextRect(Rect(IndicatorOffset + LPad, AY + LH, LDR - LPad, AY + LH + LPreviewH),
        LText, taLeftJustify, FColors.HintFont, 1.0, 0, True);
    end;
  end;

  { 행 하단 그리드라인 — 미리보기 밴드까지 <b>포함</b>한 아래에 긋는다(밴드는 그 행의 일부다). }
  if goGridLines in FOptions then
    LD.DrawHLine(0, LDR, AY + LH + LPreviewH - 1, FColors.GridLine, 1.0, FGridLineWidth);
end;

procedure TCustomGrid.PaintSortIndicator(AX, AY: Integer; AOrder: TSortOrder);
begin
  { 캔버스 헬퍼로 그린다(DPI 스케일된다). DrawArrow 는 중심 좌표를 받으므로 기존 좌상단 기준(폭 8·높이 5)의 중심으로 옮긴다. }
  var LSize := MulDiv(4, FCurrentPPI, 96);
  var LDir := adUp;
  if AOrder <> soAscending then
  begin
    LDir := adDown;
  end;

  D2D.DrawArrow(AX + LSize, AY + LSize div 2, LDir, FColors.HeaderFont, LSize);
end;

procedure TCustomGrid.PaintHScrollBar;
var
  LD: TD2DCanvas;
  LLeft, LTop, LRight, LBot: Integer;
  LContentW, LVisibleW, LTrackW: Integer;
begin
  { sbsOverlay 는 높이를 차지하지 않으므로 GetEffectiveHScrollHeight=0 이지만,
    오버레이로 그려야 하므로 즉시 Exit 하지 않는다. }
  if (GetEffectiveHScrollHeight <= 0) and (FHScrollBarStyle <> sbsOverlay) then
  begin
    Exit;
  end;

  LD := D2D;
  if LD = nil then
  begin
    Exit;
  end;

  LLeft := 0;
  LRight := DataRight;
  if FHScrollBarStyle = sbsOverlay then
  begin
    { 콘텐츠 하단 안쪽에 오버레이 }
    LBot := DataBottom;
    LTop := LBot - VScrollW;
  end
  else
  begin
    LTop := DataBottom + FooterAreaHeight;
    LBot := LTop + GetEffectiveHScrollHeight;
  end;

  LContentW := TotalColumnsWidth;
  LVisibleW := LRight - LLeft;
  LTrackW := LRight - LLeft;
  var LNeedScroll := (LTrackW >= 20) and (LContentW > LVisibleW);

  { sbsOverlay: 내용 넘침 + 마우스 호버 시에만 표시 }
  if FHScrollBarStyle = sbsOverlay then
  begin
    if (not LNeedScroll) or (not FMouseOver) then
      Exit;
  end;

  { blsNone: 스크롤바 숨김 }
  if FHScrollBarStyle = blsNone then
    Exit;

  { sbsAuto: 스크롤 불필요 시 빈 띠만 }
  if (FHScrollBarStyle = sbsAuto) and not LNeedScroll then
  begin
    LD.FillRect(Rect(LLeft, LTop, LRight, LBot), FColors.Background);
    Exit;
  end;

  { 주의: 영역을 예약하는 방식도 오버레이와 같은 모습으로 — 띠를 콘텐츠 배경색으로 깔고
    트랙 색은 렌더러가 확장 단계에서만 얹는다. 여기서 ScrollTrack 을 미리 칠하면
    마우스를 올리지 않아도 회색 띠가 늘 보여 오버레이와 달라 보였다. }
  if FHScrollBarStyle <> sbsOverlay then
  begin
    LD.FillRect(Rect(LLeft, LTop, LRight, LBot), FColors.Background);
  end;

  if not LNeedScroll then
    Exit;

  { 트랙+썸+화살표는 공용 렌더러에 위임. }
  var LState := Default(TScrollBarState);
  LState.Orientation := sboHorizontal;
  LState.Bounds      := Rect(LLeft, LTop, LRight, LBot);
  LState.ContentSize := LContentW;
  LState.ViewSize    := LVisibleW;
  LState.Offset      := FScrollLeft;
  LState.PPI         := CurrentPPI;
  LState.Expanded    := FHScrollHover or FHScrollDragging;
  LState.ThumbHot    := FHScrollHover;
  LState.Dragging    := FHScrollDragging;
  LState.HotArrow    := sbpNone;
  LState.ShowArrows  := True;

  TScrollBarRenderer.Paint(LD, LState);
end;

procedure TCustomGrid.PaintVScrollBar;
var
  LDR, LNavY, LVScrollY, LVScrollH: Integer;
  LRowCount: Integer;
  LD: TD2DCanvas;
begin
  LDR := DataRight;
  LNavY := DataBottom;
  LVScrollY := ContentTop;
  LVScrollH := LNavY - ContentTop;
  LD := D2D;

  if LD <> nil then
  begin
    { 고정 행은 스크롤 대상이 아니다 — VScrollBarState 와 같은 셈이어야 썸이 맞는다. }
    var LFixed := EffectiveFixedRows;
    LRowCount := GetRowCount - LFixed;
    var LNeedScroll := (LVScrollH >= 20) and (LRowCount > FVisibleRowCount);

    { sbsOverlay: 내용 넘침 + 마우스 호버 시에만 콘텐츠 위에 오버레이로 표시.
      그 외에는 트랙도 그리지 않아 콘텐츠가 전체 너비를 사용. }
    if FVScrollBarStyle = sbsOverlay then
    begin
      if (not LNeedScroll) or (not FMouseOver) then
        Exit;
      LDR := ClientWidth - VScrollW;
    end;

    { 수직 스크롤바는 헤더 아래(ContentTop)부터 시작 — 그룹박스/헤더 영역은 덮지 않음 }
    { blsNone: 스크롤바 영역 숨김 }
    if FVScrollBarStyle = blsNone then
    begin
      LD.FillRect(Rect(LDR, ContentTop, ClientWidth, LNavY), FColors.Background);
      Exit;
    end;

    { sbsAuto: 스크롤 불필요 시 빈 띠만 }
    if (FVScrollBarStyle = sbsAuto) and not LNeedScroll then
    begin
      LD.FillRect(Rect(LDR, ContentTop, ClientWidth, LNavY), FColors.Background);
      Exit;
    end;

    { 주의: 영역을 예약하는 방식도 오버레이와 같은 모습으로 — 띠를 콘텐츠 배경색으로 깔고
      트랙 색은 렌더러가 확장 단계에서만 얹는다. 오버레이는 콘텐츠 위에 떠야 하므로
      아예 깔지 않는다. }
    if FVScrollBarStyle <> sbsOverlay then
    begin
      LD.FillRect(Rect(LDR, ContentTop, ClientWidth, LNavY), FColors.Background);
    end;

    if not LNeedScroll then
      Exit;

    { 트랙+썸+화살표는 공용 렌더러에 위임. 행 단위 스크롤이므로
      행 수를 그대로 콘텐츠/뷰 길이로 넘긴다 — 픽셀 환산 없이 같은 비율이 나온다. }
    var LState := Default(TScrollBarState);
    LState.Orientation := sboVertical;
    LState.Bounds      := Rect(LDR, ContentTop, ClientWidth, LNavY);
    LState.ContentSize := LRowCount;
    LState.ViewSize    := FVisibleRowCount;
    LState.Offset      := FTopRow - LFixed;
    LState.PPI         := CurrentPPI;
    LState.Expanded    := FVScrollHover or FVScrollDragging;
    LState.ThumbHot    := FVScrollHover;
    LState.Dragging    := FVScrollDragging;
    LState.HotArrow    := sbpNone;
    LState.ShowArrows  := True;

    TScrollBarRenderer.Paint(LD, LState);

    { 아래 마커들이 쓰는 썸 위치 — 공용 기하에서 다시 얻는다 }
    var LThumbRect := TScrollBarRenderer.ThumbRect(LState);

    { 그룹 시작 위치 마커 — 그룹화 시 트랙에 레벨0 그룹 헤더 위치를 표시 }
    if FShowGroupMarkers and IsGrouped and (LRowCount > 0) then
    begin
      var LMkW := Max((ClientWidth - LDR) - Sc96(PAD_SM_96), Sc96(CHANGE_BAR_W_96));
      for var DRi := 0 to FDisplayRows.Count - 1 do
      begin
        if (FDisplayRows[DRi].Kind = drGroupHeader) and (FDisplayRows[DRi].Level = 0) then
        begin
          var LMkY := LVScrollY + MulDiv(LVScrollH, DRi, LRowCount);
          LD.FillRect(Rect(LDR + Sc96(PAD_XS_96), LMkY, LDR + Sc96(PAD_XS_96) + LMkW, LMkY + Sc96(SCROLL_MARK_H_96)), FColors.Selection, 0.9);
        end;
      end;
    end;

    { 변경 행 마커 }
    if FChangeTracker <> nil then
    begin
      var LTrackW := ClientWidth - LDR;
      var LTickX := LDR + LTrackW div 2 - 1;
      var LTickW := Max(LTrackW div 3, Sc96(CHANGE_BAR_W_96));

      { 주의: 추적기의 행 번호는 데이터 행이다. 스크롤 트랙은 화면 행 기준이라, 정렬·필터 중에는 화면 위치로
        바꿔야 그 행이 실제로 있는 자리에 찍힌다. 화면에 없는 행(걸러진 행)은 찍지 않는다. }
      var LChanges := FChangeTracker.GetAllChanges;
      if Length(LChanges) > 0 then
      begin
        var LViewOf := TDictionary<Integer, Integer>.Create;
        try
          for var LView := 0 to LRowCount - 1 do
          begin
            var LDataOfView := MapRow(LView);
            if LDataOfView >= 0 then
            begin
              LViewOf.AddOrSetValue(LDataOfView, LView);
            end;
          end;

          for var I := 0 to High(LChanges) do
          begin
            var LViewRow: Integer;
            if LViewOf.TryGetValue(LChanges[I].Row, LViewRow) then
            begin
              var LTickY := LVScrollY + MulDiv(LVScrollH, LViewRow, LRowCount);
              LD.FillRect(Rect(LTickX, LTickY, LTickX + LTickW, LTickY + Sc96(SCROLL_MARK_H_96)),
                FColors.IndicatorModified);
            end;
          end;
        finally
          LViewOf.Free;
        end;
      end;

      var LInserted := FChangeTracker.GetInsertedRows;
      for var I := 0 to High(LInserted) do
      begin
        var LTickY := LVScrollY + MulDiv(LVScrollH, LInserted[I], LRowCount);
        LD.FillRect(Rect(LTickX, LTickY, LTickX + LTickW, LTickY + Sc96(SCROLL_MARK_H_96)), $00CC00);
      end;

      var LDeleted := FChangeTracker.GetDeletedRows;
      for var I := 0 to High(LDeleted) do
      begin
        var LTickY := LVScrollY + MulDiv(LVScrollH, LDeleted[I], LRowCount);
        LD.FillRect(Rect(LTickX, LTickY, LTickX + LTickW, LTickY + Sc96(SCROLL_MARK_H_96)), $0000CC);
      end;
    end;
  end;
end;

procedure TCustomGrid.RefreshLookup(ACol: Integer);
begin
  if (ACol < 0) or (ACol >= FColumns.Count) then
  begin
    Exit;
  end;

  FColumns[ACol].InvalidateLookup;
  Invalidate;
end;

procedure TCustomGrid.RefreshAllLookups;
begin
  { 주의: 컬럼마다 Changed 가 나가면 TGridColumns.Update 가 컬럼 수만큼 돌아 슬롯·메트릭·
    스크롤바를 전부 다시 만든다. 컬렉션 갱신을 묶어 한 번으로 접는다. }
  FColumns.BeginUpdate;
  try
    for var I := 0 to FColumns.Count - 1 do
    begin
      FColumns[I].InvalidateLookup;
    end;
  finally
    FColumns.EndUpdate;
  end;

  Invalidate;
end;

procedure TCustomGrid.Resize;
begin
  inherited;
  UpdateMetrics;
  UpdateScrollBars;

  if FEditing then
    HideEditor(True);
end;

function TCustomGrid.RowAtY(AY: Integer): Integer;
var
  LY, LH, LRowCount: Integer;
begin
  Result := -1;

  { 고정 행 띠 — 스크롤 영역보다 먼저 본다. }
  var LFixed := EffectiveFixedRows;
  if LFixed > 0 then
  begin
    LY := FixedRowsTop;
    if (AY >= LY) and (AY < ContentTop) then
    begin
      for var I := 0 to LFixed - 1 do
      begin
        LH := GetActualRowHeight(I);
        if (AY >= LY) and (AY < LY + LH) then
        begin
          Exit(I);
        end;

        LY := LY + LH;
      end;

      Exit;
    end;
  end;

  if (AY < ContentTop) or (AY >= DataBottom) then
    Exit;

  LRowCount := GetRowCount;
  LY := ContentTop;
  for var I := FirstScrollRow to LRowCount - 1 do
  begin
    LH := GetActualRowHeight(I);
    if (AY >= LY) and (AY < LY + LH) then
    begin
      Result := I;
      Exit;
    end;

    LY := LY + LH;
    if LY >= DataBottom then
      Break;
  end;
end;

function TCustomGrid.RowTop(ARow: Integer): Integer;
begin
  { 고정 행은 스크롤과 무관하게 띠 안의 제자리다. }
  if ARow < EffectiveFixedRows then
  begin
    Result := FixedRowsTop;
    for var I := 0 to ARow - 1 do
      Result := Result + GetActualRowHeight(I);

    Exit;
  end;

  Result := ContentTop;
  for var I := FirstScrollRow to ARow - 1 do
    Result := Result + GetActualRowHeight(I);
end;

procedure TCustomGrid.SaveToFile(const AFileName: string);
begin
  var LStream := TFileStream.Create(AFileName, fmCreate);
  try
    SaveToStream(LStream);
  finally
    LStream.Free;
  end;
end;

procedure TCustomGrid.SaveToStream(AStream: TStream);
begin
  { 주의: 화면 행이 아니라 <b>모든 데이터 행</b>을 저장한다 — 화면 행으로 훑으면 필터에 걸린 행이 파일에서 사라지고,
    디테일·「새 항목」 행이 빈 행으로 들어가 다시 열 때마다 하나씩 는다. 값의 탭·줄바꿈·따옴표는 TSV 규칙으로
    감싼다(LoadFromStream 이 같은 규칙으로 푼다). 열 순서는 컬럼 순서 그대로다(파일은 화면 배치가 아니라 데이터다). }
  var LRows: TArray<TArray<string>>;
  var LHeader: TArray<string>;
  SetLength(LHeader, FColumns.Count);
  for var I := 0 to FColumns.Count - 1 do
  begin
    LHeader[I] := FColumns[I].Title;
  end;

  LRows := [LHeader];

  var LDataCount := FVirtualRowCount;
  if FDataMode = gdmInternal then
  begin
    LDataCount := FRows.Count;
  end;

  for var R := 0 to LDataCount - 1 do
  begin
    var LCells: TArray<string>;
    SetLength(LCells, FColumns.Count);
    for var I := 0 to FColumns.Count - 1 do
    begin
      LCells[I] := GetCell(I, R);
    end;

    LRows := LRows + [LCells];
  end;

  var LBytes := TEncoding.UTF8.GetBytes(TCsv.WriteAll(LRows, TCsvOptions.Tsv));
  if Length(LBytes) > 0 then
  begin
    AStream.WriteBuffer(LBytes[0], Length(LBytes));
  end;
end;

function TCustomGrid.BuildExportSource: IExportSource;
begin
  { 그리드를 직접 순회하는 라이브 커서 소스 — 전 행을 materialize 하지 않아
    gdmVirtual 대용량에서도 O(1) 메모리. 보이는 컬럼·그룹 헤더 제외 계약은 소스가 유지한다. }
  Result := TGridExportSource.Create(Self);
end;

procedure TCustomGrid.ExportToCSV(const AFileName: string; ADelimiter: Char = ',');
begin
  { FBExport 위임 — 인용/이스케이프/BOM 은 CSV 라이터가 처리 }
  var LOpts := TExportOptions.Default;
  LOpts.CsvDelimiter := ADelimiter;
  TDataExport.ExportFile(BuildExportSource, 'csv', AFileName, LOpts);
end;

procedure TCustomGrid.ExportToHtml(const AFileName: string; AApplyStyles: Boolean = True);
var
  LSL: TStringList;
  I, R: Integer;
begin
  { 조건부 서식 통계 캐시는 Paint 에서만 비워지므로, 내보내기 전 1회 비워
    데이터/정렬 변경 후 stale min/max/Threshold 사용을 방지한다. }
  FRuleStatsCache.Clear;

  LSL := TStringList.Create;
  try
    var LSB := TStringBuilder.Create;
    try
      LSB.AppendLine('<!DOCTYPE html>');
      LSB.AppendLine('<html><head><meta charset="utf-8"></head><body>');
      LSB.AppendLine('<table border="1" cellspacing="0" cellpadding="4">');

      { 헤더 행 }
      LSB.AppendLine('<thead><tr>');
      for I := 0 to FColumns.Count - 1 do
      begin
        if not IsColumnDisplayed(I) then
          Continue;
        var LTitle := FColumns[I].Title;
        LTitle := System.StrUtils.ReplaceStr(LTitle, '&', '&amp;');
        LTitle := System.StrUtils.ReplaceStr(LTitle, '<', '&lt;');
        LTitle := System.StrUtils.ReplaceStr(LTitle, '>', '&gt;');
        LTitle := System.StrUtils.ReplaceStr(LTitle, '"', '&quot;');
        LSB.AppendFormat('<th>%s</th>', [LTitle]);
      end;
      LSB.AppendLine('</tr></thead>');

      { 데이터 행 }
      LSB.AppendLine('<tbody>');
      for R := 0 to GetRowCount - 1 do
      begin
        if IsGrouped and IsGroupRow(R) then
          Continue;
        var LDataRow := MapRow(R);
        { 디테일 행·「새 항목」 행은 데이터가 없다 — 빈 행으로 내보내지 않는다. }
        if LDataRow < 0 then
        begin
          Continue;
        end;

        LSB.Append('<tr>');
        for I := 0 to FColumns.Count - 1 do
        begin
          if not IsColumnDisplayed(I) then
            Continue;
          var LText := CellTransferText(I, LDataRow);

          { HTML 이스케이프 — & 를 먼저 치환해야 이중 이스케이프 방지 }
          LText := System.StrUtils.ReplaceStr(LText, '&', '&amp;');
          LText := System.StrUtils.ReplaceStr(LText, '<', '&lt;');
          LText := System.StrUtils.ReplaceStr(LText, '>', '&gt;');
          LText := System.StrUtils.ReplaceStr(LText, '"', '&quot;');

          { 조건부 서식 스타일 }
          var LStyleAttr := '';
          if AApplyStyles then
          begin
            var LBg: TColor;
            var LFg: TColor;
            var LCellStyle: TFontStyles;
            if EvalCellStyle(I, LDataRow, LBg, LFg, LCellStyle) then
            begin
              var LSS := TStringBuilder.Create;
              try
                if LBg <> clDefault then
                begin
                  var LBgRGB := Vcl.Graphics.ColorToRGB(LBg);
                  LSS.AppendFormat('background-color:#%.2x%.2x%.2x;',
                    [GetRValue(LBgRGB), GetGValue(LBgRGB), GetBValue(LBgRGB)]);
                end;
                if LFg <> clDefault then
                begin
                  var LFgRGB := Vcl.Graphics.ColorToRGB(LFg);
                  LSS.AppendFormat('color:#%.2x%.2x%.2x;',
                    [GetRValue(LFgRGB), GetGValue(LFgRGB), GetBValue(LFgRGB)]);
                end;
                if fsBold in LCellStyle then
                  LSS.Append('font-weight:bold;');
                if fsItalic in LCellStyle then
                  LSS.Append('font-style:italic;');
                if LSS.Length > 0 then
                  LStyleAttr := Format(' style="%s"', [LSS.ToString]);
              finally
                LSS.Free;
              end;
            end;
          end;

          if LStyleAttr <> '' then
            LSB.AppendFormat('<td%s>%s</td>', [LStyleAttr, LText])
          else
            LSB.AppendFormat('<td>%s</td>', [LText]);
        end;
        LSB.AppendLine('</tr>');
      end;

      LSB.AppendLine('</tbody></table>');
      LSB.AppendLine('</body></html>');

      LSL.Text := LSB.ToString;
    finally
      LSB.Free;
    end;

    LSL.SaveToFile(AFileName, TEncoding.UTF8);
  finally
    LSL.Free;
  end;
end;

procedure TCustomGrid.ExportToXlsx(const AFileName: string; const ASheetName: string = 'Sheet1');
begin
  { FBExport 위임 — 시트생성·타입셀(왕복 숫자감지)·핸들수명은 xlsx 라이터가 처리 }
  var LOpts := TExportOptions.Default;
  LOpts.Xlsx.SheetName := ASheetName;
  TDataExport.ExportFile(BuildExportSource, 'xlsx', AFileName, LOpts);
end;

function TCustomGrid.ImportFromXlsx(const AFileName: string; ASheetIndex: Integer = 0;
  AFirstRowIsHeader: Boolean = True): Integer;
begin
  Result := 0;

  if FDataMode <> gdmInternal then
  begin
    Exit;
  end;

  var LData := TXlsxImport.ReadSheet(AFileName, ASheetIndex);
  if (LData.RowCount <= 0) or (LData.ColCount <= 0) then
  begin
    Exit;
  end;

  var LFirstData := 0;
  if AFirstRowIsHeader then
  begin
    LFirstData := 1;
  end;

  BeginUpdate;
  try
    { 주의: 정렬·필터·그룹을 <먼저> 푼다. 화면 순서와 데이터 순서가 어긋난 채로 채우면
      병합이 엉뚱한 자리에 생기고, 옛 필터가 새 데이터를 걸러 유령 행이 남는다. }
    ClearGrouping;
    ClearAllFilters;
    ClearSorting;

    Clear;
    FColumns.Clear;

    for var C := 0 to LData.ColCount - 1 do
    begin
      var LTitle := '';
      if AFirstRowIsHeader then
      begin
        LTitle := LData.Cell(0, C);
      end;

      { 제목 칸이 비어 있어도 열은 있어야 한다 — 엑셀식 이름으로 채운다. }
      if LTitle = '' then
      begin
        LTitle := ColumnLetter(C);
      end;

      FColumns.AddColumn(LTitle);
    end;

    for var R := LFirstData to LData.RowCount - 1 do
    begin
      var LRow := AddRow;
      for var C := 0 to LData.ColCount - 1 do
      begin
        SetCell(C, LRow, LData.Cell(R, C));
      end;

      Inc(Result);
    end;

    { 병합 — 머리글 행을 뺐으면 그만큼 위로 당긴다. 데이터 영역 밖은 버린다. }
    for var I := 0 to High(LData.Merges) do
    begin
      var LM := LData.Merges[I];
      var LTop := LM.Row - LFirstData;

      if (LTop < 0) or (LTop >= Result) or (LM.Col < 0) or (LM.Col >= LData.ColCount) then
      begin
        Continue;
      end;

      if (LM.RowSpan <= 1) and (LM.ColSpan <= 1) then
      begin
        Continue;
      end;

      MergeCells(LM.Col, LTop, LM.ColSpan, System.Math.Min(LM.RowSpan, Result - LTop));
    end;
  finally
    EndUpdate;
  end;
end;

procedure TCustomGrid.PrintPreview(const ATitle: string = '');
begin
  if GetRowCount = 0 then
  begin
    Exit;
  end;

  TPrintPreviewForm.Execute(Self as IPrintable, ATitle);
end;

function TCustomGrid.PreparePrint(const APage: TPrintPageInfo): Integer;
begin
  Result := 0;
  FPrintLayoutF := Default(TGridPrintLayoutF);
  FPrintTitle := APage.Title;

  { 보이는 컬럼 수집 }
  for var I := 0 to FColumns.Count - 1 do
  begin
    { 주의: 화면·복사·내보내기와 같은 판정(IsColumnDisplayed)을 쓴다 — Visible 만 보면 밴드 그리드에서 숨기거나 접은
      밴드의 열이 종이에만 나온다. }
    if IsColumnDisplayed(I) then
    begin
      SetLength(FPrintLayoutF.VisCols, Length(FPrintLayoutF.VisCols) + 1);
      FPrintLayoutF.VisCols[High(FPrintLayoutF.VisCols)] := I;
    end;
  end;

  if (Length(FPrintLayoutF.VisCols) = 0) or (GetRowCount = 0) then
  begin
    Exit;
  end;

  FPrintLayoutF.Content := APage.ContentRect;

  { 주의: 폰트를 대상 PPI 로 환산하지 않는다 — 캔버스가 DPI 를 알고 스스로 확대한다.
    화면과 같은 논리 크기를 그대로 쓰는 것이 이 경로의 요점이다.
    pt → 96DPI 논리 px 는 * 96/72. 행 높이는 글자 높이의 1.6배. }
  var LFontPx := Font.Size * 96 / 72;
  FPrintLayoutF.RowH := System.Math.Max(1, LFontPx * 1.6);
  FPrintLayoutF.HeaderH := FPrintLayoutF.RowH;
  FPrintLayoutF.FooterH := FPrintLayoutF.RowH;

  FPrintLayoutF.TitleH := 0;
  if FPrintTitle <> '' then
  begin
    FPrintLayoutF.TitleH := FPrintLayoutF.RowH * 1.5;
  end;

  var LDataH := FPrintLayoutF.Content.Height - FPrintLayoutF.TitleH -
    FPrintLayoutF.HeaderH - FPrintLayoutF.FooterH;
  FPrintLayoutF.RowsPerPage := System.Math.Max(1, Trunc(LDataH / FPrintLayoutF.RowH));

  { 컬럼 폭 — 화면 폭 비율대로 인쇄 폭에 배분한다. }
  var LTotalW := 0;
  for var I := 0 to High(FPrintLayoutF.VisCols) do
  begin
    Inc(LTotalW, FColumns[FPrintLayoutF.VisCols[I]].Width);
  end;

  SetLength(FPrintLayoutF.ColWidths, Length(FPrintLayoutF.VisCols));
  for var I := 0 to High(FPrintLayoutF.VisCols) do
  begin
    if LTotalW > 0 then
    begin
      FPrintLayoutF.ColWidths[I] := FPrintLayoutF.Content.Width *
        FColumns[FPrintLayoutF.VisCols[I]].Width / LTotalW;
    end
    else
    begin
      FPrintLayoutF.ColWidths[I] := FPrintLayoutF.Content.Width / Length(FPrintLayoutF.VisCols);
    end;
  end;

  FPrintLayoutF.TotalPages := System.Math.Max(1,
    (GetRowCount + FPrintLayoutF.RowsPerPage - 1) div FPrintLayoutF.RowsPerPage);
  Result := FPrintLayoutF.TotalPages;
end;

procedure TCustomGrid.PrintPage(ACanvas: TCanvasBase; const APage: TPrintPageInfo);

  { 셀 하나 — 테두리를 긋고, 글자는 칸 안으로 잘라서 정렬해 찍는다.
    TCanvasBase.DrawText 에는 사각형·생략부호가 없으므로 클립으로 넘침을 막는다. }
  procedure DrawCell(const ARect: TRectF; const AText: string; AAlign: TAlignment;
    const AFill: TColorArgb; AFilled: Boolean);
  begin
    if AFilled then
    begin
      ACanvas.FillRect(ARect, AFill);
    end;

    ACanvas.StrokeRect(ARect, TColorArgb.FromARGB($FF, $80, $80, $80), 1);

    if AText = '' then
    begin
      Exit;
    end;

    var LPad := 3.0;
    var LTextR := RectF(ARect.Left + LPad, ARect.Top, ARect.Right - LPad, ARect.Bottom);
    if LTextR.Right <= LTextR.Left then
    begin
      Exit;
    end;

    var LSize := ACanvas.MeasureText(AText);
    var LY := ARect.Top + (ARect.Height - LSize.cy) / 2;

    var LX := LTextR.Left;
    var LAlign := taLeftJustify;
    case AAlign of
      taRightJustify:
        begin
          LX := LTextR.Right;
          LAlign := taRightJustify;
        end;

      taCenter:
        begin
          LX := (LTextR.Left + LTextR.Right) / 2;
          LAlign := taCenter;
        end;
    end;

    ACanvas.PushClip(LTextR);
    try
      ACanvas.DrawText(AText, LX, LY, TColorArgb.FromARGB($FF, 0, 0, 0), LAlign);
    finally
      ACanvas.PopClip;
    end;
  end;

begin
  if Length(FPrintLayoutF.VisCols) = 0 then
  begin
    Exit;
  end;

  var LFontSize := Font.Size;
  var LY := FPrintLayoutF.Content.Top;

  { 제목 — 매 페이지 반복 }
  if FPrintTitle <> '' then
  begin
    ACanvas.SetFont(Font.Name, LFontSize * 1.2, True);
    var LSize := ACanvas.MeasureText(FPrintTitle);
    ACanvas.DrawText(FPrintTitle, FPrintLayoutF.Content.Left,
      LY + (FPrintLayoutF.TitleH - LSize.cy) / 2, TColorArgb.FromARGB($FF, 0, 0, 0));
    LY := LY + FPrintLayoutF.TitleH;
  end;

  { 컬럼 헤더 — 연회색 배경·굵게·매 페이지 반복 }
  ACanvas.SetFont(Font.Name, LFontSize, True);
  var LX := FPrintLayoutF.Content.Left;
  for var I := 0 to High(FPrintLayoutF.VisCols) do
  begin
    DrawCell(RectF(LX, LY, LX + FPrintLayoutF.ColWidths[I], LY + FPrintLayoutF.HeaderH),
      FColumns[FPrintLayoutF.VisCols[I]].Title, taLeftJustify,
      TColorArgb.FromARGB($FF, $D8, $D8, $D8), True);
    LX := LX + FPrintLayoutF.ColWidths[I];
  end;

  LY := LY + FPrintLayoutF.HeaderH;

  { 데이터 행 }
  ACanvas.SetFont(Font.Name, LFontSize, False);
  var LRowCount := GetRowCount;
  var LStart := (APage.PageIndex - 1) * FPrintLayoutF.RowsPerPage;
  var LEnd := System.Math.Min(LStart + FPrintLayoutF.RowsPerPage - 1, LRowCount - 1);

  for var R := LStart to LEnd do
  begin
    if IsGrouped and IsGroupRow(R) then
    begin
      Continue;
    end;

    { 새 항목 행은 데이터가 없다 — 종이에 빈 칸만 찍히면 오해를 부른다. }
    if IsNewItemRow(R) then
    begin
      Continue;
    end;

    var LDataRow := MapRow(R);
    { 디테일 행도 데이터 행이 없다 — 빈 칸만 찍지 않는다. }
    if LDataRow < 0 then
    begin
      Continue;
    end;

    LX := FPrintLayoutF.Content.Left;
    for var I := 0 to High(FPrintLayoutF.VisCols) do
    begin
      var LColumn := FColumns[FPrintLayoutF.VisCols[I]];

      { 화면에 보이는 글자를 그대로 찍는다 — 룩업 코드가 아니라 명칭이 나와야 한다. }
      var LText := FormatDisplayValue(GetCell(FPrintLayoutF.VisCols[I], LDataRow), LColumn, LDataRow);
      if LText = NullMarker then
      begin
        LText := '';
      end;

      DrawCell(RectF(LX, LY, LX + FPrintLayoutF.ColWidths[I], LY + FPrintLayoutF.RowH),
        LText, LColumn.Alignment, TColorArgb.FromARGB(0, 0, 0, 0), False);
      LX := LX + FPrintLayoutF.ColWidths[I];
    end;

    LY := LY + FPrintLayoutF.RowH;
  end;

  { 페이지 번호 — 하단 고정, 오른쪽 정렬 }
  var LPageText := Format('%d / %d', [APage.PageIndex, System.Math.Max(1, APage.PageCount)]);
  var LFooterSize := ACanvas.MeasureText(LPageText);
  ACanvas.DrawText(LPageText, FPrintLayoutF.Content.Right,
    FPrintLayoutF.Content.Bottom - FPrintLayoutF.FooterH +
      (FPrintLayoutF.FooterH - LFooterSize.cy) / 2,
    TColorArgb.FromARGB($FF, 0, 0, 0), taRightJustify);
end;

procedure TCustomGrid.Print(const ATitle: string = '');
begin
  if GetRowCount = 0 then
  begin
    Exit;
  end;

  var LOptions := TPrintOptions.Default;
  LOptions.Title := ATitle;
  TPrintJob.Print(Self, LOptions);
end;

procedure TCustomGrid.SelectAll;
var
  LRowCount: Integer;
begin
  LRowCount := GetRowCount;

  if FSelectionMode = smRow then
  begin
    FSelectedRows.Clear;
    for var I := 0 to LRowCount - 1 do
      FSelectedRows.Add(I);
  end
  else
  begin
    // 행이나 열이 없으면 고를 칸이 없다(Ctrl+A 와 같다).
    if (LRowCount > 0) and (FColumns.Count > 0) then
    begin
      FSelection.SelectRange(TGridRange.Create(0, 0, FColumns.Count - 1, LRowCount - 1));
    end
    else
    begin
      FSelection.Clear;
    end;
  end;

  Invalidate;

  DoSelectionChanged;
end;

procedure TCustomGrid.SetActualRowHeight(ARow, AValue: Integer);
begin
  if (FDataMode = gdmInternal) and (ARow >= 0) and (ARow < FRows.Count) then
  begin
    if AValue < 16 then
      AValue := 16;

    var LChanged := TRowData(FRows[ARow]).RowHeight <> AValue;
    TRowData(FRows[ARow]).RowHeight := AValue;

    if FUpdateCount = 0 then
    begin
      if HandleAllocated then
      begin
        UpdateMetrics;   { 보이는 행 수가 달라진다 }
      end;
      Invalidate;
    end;

    if LChanged then
    begin
      RowHeightWasSet(ARow);
    end;
  end;
end;

procedure TCustomGrid.SetAlternateEmptyRows(AValue: Boolean);
begin
  if FAlternateEmptyRows <> AValue then
  begin
    FAlternateEmptyRows := AValue;
    Invalidate;
  end;
end;

procedure TCustomGrid.SetFooterHeight(AValue: Integer);
begin
  if AValue < 16 then
    AValue := 16;

  if FFooterHeight <> AValue then
  begin
    FFooterHeight := AValue;
    UpdateMetrics;
    Invalidate;
  end;
end;

procedure TCustomGrid.SetHeaderHeight(AValue: Integer);
begin
  if AValue < 16 then
    AValue := 16;

  if FHeaderHeight <> AValue then
  begin
    FHeaderHeight := AValue;
    UpdateMetrics;
    Invalidate;
  end;
end;

procedure TCustomGrid.SetCell(ACol, ARow: Integer; const AValue: string);
var
  LRow: TRowData;
begin
  { 값이 바뀌면 옛 값의 풍선은 틀린 말이다 }
  ShowCellHintAt(-1, -1, '');
  DataChanged;

  { 키로 기억하는 체크 열: 셀에 쓰지 않고 그 행의 키를 넣거나 뺀다. 가상 모드에서도 그리드가 쥔다
    (OnSetCellText 를 부르지 않는다). 고른 표시라 실행 취소에 남기지 않는다. }
  if FHasKeyedChecks then
  begin
    var LKeyCol: Integer;
    if KeyedCheckColumn(ACol, LKeyCol) then
    begin
      if FColumns[ACol].StoreKeyCheck(GetCell(LKeyCol, ARow), GridIsChecked(AValue)) and (FUpdateCount = 0) then
      begin
        Invalidate;
      end;

      Exit;
    end;
  end;

  if FDataMode = gdmVirtual then
  begin
    { ARow < 0 (MapRow=-1)이면 콜백에 음수 행을 넘기지 않는다(사용자 코드 음수 인덱스 방지). }
    if (ARow >= 0) and Assigned(FOnSetCellText) then
      FOnSetCellText(Self, ACol, ARow, AValue);
    Exit;
  end;

  if (ARow < 0) or (ARow >= FRows.Count) then
    Exit;

  LRow := TRowData(FRows[ARow]);

  if ACol >= Length(LRow.Cells) then
    SetLength(LRow.Cells, ACol + 1);

  if (ACol >= 0) and (ACol < Length(LRow.Cells)) then
  begin
    { 주의: 기록은 값을 바꾸기 <b>전</b>에 옛 값을 집어야 한다. }
    RecordUndo(ACol, ARow, LRow.Cells[ACol], AValue);

    var LOldValue := LRow.Cells[ACol];
    LRow.Cells[ACol] := AValue;

    { 주의: ARow 는 <b>데이터 행</b>이고 InvalidateRow 는 <b>화면 행</b>을 받는다. 정렬·필터·그룹 중에는 둘이 달라,
      그대로 넘기면 다른 줄이 다시 그려지고 바뀐 값은 다음 전체 그리기까지 옛 값으로 보인다. }
    { 주의: 그룹 중에는 값이 바뀌면 <b>소속과 소계</b>도 달라진다. 그룹 열의 값이면 그 행이 다른 그룹으로 가야 하고,
      다른 열이면 그룹 소계가 달라진다. 다시 짜지 않으면 머리글의 개수·합계가 옛 값으로 남고 행이 맞지 않는 그룹에
      머문다. 포커스는 고친 행을 따라간다. 묶음 중이면 EndUpdate 가 한 번 한다. }
    if IsGrouped and (LOldValue <> AValue) then
    begin
      if FUpdateCount > 0 then
      begin
        FSortPending := True;
      end
      else
      if FGroupColumns.Contains(ACol) then
      begin
        var LFocusData := MapRow(FRow);
        DoSort;

        if LFocusData >= 0 then
        begin
          for var V := 0 to GetRowCount - 1 do
          begin
            if MapRow(V) = LFocusData then
            begin
              FRow := V;
              Break;
            end;
          end;
        end;
      end
      else
      if FShowGroupSummaries then
      begin
        RebuildRows;
      end;
    end;

    if FUpdateCount = 0 then
    begin
      if (FSortKeys.Count > 0) or HasActiveFilters or IsGrouped or UseDisplayRows then
      begin
        Invalidate;
      end
      else
      begin
        InvalidateRow(ARow);
      end;
    end;
  end;
end;

procedure TCustomGrid.SetCol(AValue: Integer);
begin
  if AValue < 0 then
    AValue := 0;
  if AValue >= FColumns.Count then
    AValue := FColumns.Count - 1;

  if FCol <> AValue then
  begin
    if FEditing then
    begin
      HideEditor(True);
      if FEditing then
      begin
        Exit;   { 검증 거부 — 편집기가 남아 있는 동안은 옮기지 않는다 }
      end;
    end;

    FCol := AValue;
    SyncSelectionToCurrent;
    FollowImeOfCell;

    // 옮겨 간 칸이 보이게 가로로 굴린다(키보드 이동과 같다).
    if (FSelectionMode <> smRow) and (FCol >= 0) and (FCol < FColumns.Count) and IsColumnDisplayed(FCol) then
    begin
      var LViewWidth := DataRight - IndicatorOffset;
      if ColLeft(FCol) < FScrollLeft then
      begin
        FScrollLeft := ColLeft(FCol);
        UpdateScrollBars;
      end
      else
      if ColLeft(FCol) + Sc96(FColumns[FCol].Width) > FScrollLeft + LViewWidth then
      begin
        FScrollLeft := ColLeft(FCol) + Sc96(FColumns[FCol].Width) - LViewWidth;
        UpdateScrollBars;
      end;
    end;

    Invalidate;
  end;
end;

procedure TCustomGrid.SetColumns(AValue: TGridColumns);
begin
  FColumns.Assign(AValue);
end;

procedure TCustomGrid.SetDataMode(AValue: TGridDataMode);
begin
  DataChanged;

  if FDataMode <> AValue then
  begin
    HideEditor(False);
    FDataMode := AValue;

    if FDataMode = gdmInternal then
    begin
      FVirtualRowCount := 0;
      FSortMap.Clear;
      while FSortMap.Count < FRows.Count do
        FSortMap.Add(FSortMap.Count);
    end;

    UpdateScrollBars;
    Invalidate;
  end;
end;

procedure TCustomGrid.SetDefaultRowHeight(AValue: Integer);
begin
  if AValue < 16 then
    AValue := 16;

  if FDefaultRowHeight <> AValue then
  begin
    FDefaultRowHeight := AValue;
    UpdateMetrics;
    Invalidate;
  end;
end;

procedure TCustomGrid.IndicatorChanged(Sender: TObject);
begin
  Invalidate;
end;

procedure TCustomGrid.SetBorderEdges(const AValue: TBorderEdges);
begin
  if FBorderEdges = AValue then
  begin
    Exit;
  end;

  FBorderEdges := AValue;
  Invalidate;
end;

procedure TCustomGrid.SetOptions(AValue: TGridOptions);
begin
  if FOptions <> AValue then
  begin
    FOptions := AValue;
    FollowImeOfCell;
    UpdateMetrics;
    { Handle 가 아직 없는 경우 (Parent 설정 전 생성자 단계 등) ClientWidth
      접근 시 'has no parent window' 발생 — 핸들 가용 시에만 갱신 }
    if HandleAllocated then
      UpdateScrollBars;
    Invalidate;
  end;
end;

procedure TCustomGrid.SetSelectionMode(AValue: TSelectionMode);
begin
  if FSelectionMode <> AValue then
  begin
    FSelectionMode := AValue;
    FSelectedRows.Clear;
    FSelection.Clear;
    Invalidate;
  end;
end;

procedure TCustomGrid.SetShowFooter(AValue: Boolean);
begin
  if FShowFooter <> AValue then
  begin
    FShowFooter := AValue;
    UpdateMetrics;
    Invalidate;
  end;
end;

procedure TCustomGrid.SetShowHeader(AValue: Boolean);
begin
  if FShowHeader <> AValue then
  begin
    FShowHeader := AValue;
    UpdateMetrics;
    Invalidate;
  end;
end;

procedure TCustomGrid.SetRow(AValue: Integer);
var
  LRowCount: Integer;
begin
  LRowCount := GetRowCount;
  if AValue < 0 then
    AValue := 0;
  if AValue >= LRowCount then
    AValue := LRowCount - 1;
  if AValue < 0 then
    AValue := 0;

  if FRow <> AValue then
  begin
    if FEditing then
    begin
      HideEditor(True);
      if FEditing then
      begin
        Exit;   { 검증 거부 — 편집기가 남아 있는 동안은 옮기지 않는다 }
      end;
    end;

    var LOldRow := FRow;
    FRow := AValue;
    SyncSelectionToCurrent;

    if (FRow >= EffectiveFixedRows) and (FRow < FTopRow) then
      SetTopRow(FRow)
    else
    if FRow >= FTopRow + FVisibleRowCount then
      SetTopRow(FRow - FVisibleRowCount + 1)
    else
    begin
      { 스크롤 불필요 — 이전 행 + 새 행만 갱신 }
      InvalidateRow(LOldRow);
      InvalidateRow(FRow);
    end;
  end;
end;

procedure TCustomGrid.SetRowCount(AValue: Integer);
var
  LRow: TRowData;
begin
  DataChanged;

  if AValue < 0 then
    AValue := 0;

  { 편집 중 행 수 변경(특히 축소)은 FEditDataRow 를 범위 밖으로 만들 수 있다 —
    커밋 전에 편집을 먼저 종료한다(DeleteRow 와 동일 패턴, H1 계열).
    주의: 가상 모드에서 <b>행 수가 그대로면 닫지 않는다.</b> 데이터셋에 묶인 그리드는 데이터셋이 바뀔 때마다
      같은 행 수로 이 세터를 부르는데, 그 통지는 평범한 편집 도중에도 온다 — 그때마다 닫으면 치던 글자가
      사라진다. 행 수가 같으면 편집 중인 행은 그대로 있다. }
  if (FDataMode <> gdmVirtual) or (AValue <> FVirtualRowCount) then
  begin
    HideEditor(False);
  end;

  if FDataMode = gdmVirtual then
  begin
    { 주의: 행 수가 그대로이고 정렬·필터가 없으면 맵은 이미 0..N-1 이다 — 다시 채우지 않는다. 데이터셋에 묶인
      그리드는 통지마다 같은 행 수로 이리 오는데, 매번 다시 채우면 통지 하나에 행 수만큼 든다. }
    var LMapIntact := (AValue = FVirtualRowCount) and (FSortMap.Count = AValue) and
      (FSortKeys.Count = 0) and not HasActiveFilters;
    FVirtualRowCount := AValue;

    if not LMapIntact then
    begin
      FSortMap.Clear;
      FSortMap.Capacity := AValue;
      while FSortMap.Count < AValue do
        FSortMap.Add(FSortMap.Count);
    end;

    { 활성 필터 시 FFilteredMap 재구성(가상 모드도 동일 불변식). 배치 중엔 EndUpdate 가 재구성.
      주의: 이 시점의 표시 순서는 데이터 순서다 — 정렬이 걸려 있으면 <b>다시 건다</b>. 그러지 않으면
        머리글의 정렬 화살표는 그대로인데 행은 정렬되지 않은 채로 보인다. 필터를 다시 짜는 길은 끝에서
        정렬까지 하므로, 필터가 없을 때만 따로 건다. }
    if FUpdateCount = 0 then
    begin
      if HasActiveFilters then
        RebuildFilterMap
      else
      if FSortKeys.Count > 0 then
        DoSort;
    end
    else
    if FSortKeys.Count > 0 then
      FSortPending := True;

    if FUpdateCount = 0 then
    begin
      UpdateIndicatorOffset;
      { 표시 행 가상 모드: FDisplayRows.DataRow 재계산 — 누락 시 축소 후 DataRow 가 FVirtualRowCount 를
        넘어 GetCell→OnGetCellText 가 범위 밖 행으로 호출돼 EListError/AV(내부 분기와 동일 불변식). }
      if UseDisplayRows then
        RebuildRows;
      UpdateScrollBars;
      Invalidate;
    end;
  end
  else
  begin
    while FRows.Count < AValue do
    begin
      LRow := TRowData.Create;
      SetLength(LRow.Cells, FColumns.Count);
      FRows.Add(LRow);
      FSortMap.Add(FRows.Count - 1);
    end;

    if FRows.Count > AValue then
    begin
      { 주의: 지울 행을 표시 순서 목록에서 <b>하나씩 찾아 빼면</b> 행마다 목록 전체를 훑는다(지울 행 수 × 전체 행 수).
        한 번 훑으면서 남을 행만 앞으로 당긴다 — 남는 행들의 표시 순서는 그대로다. }
      var LKept := 0;
      for var LSi := 0 to FSortMap.Count - 1 do
      begin
        if FSortMap[LSi] < AValue then
        begin
          FSortMap[LKept] := FSortMap[LSi];
          Inc(LKept);
        end;
      end;
      FSortMap.Count := LKept;

      { 주의: 기록 없이 행을 잘라 낸다 — 쌓여 있던 실행 취소가 없어진 행을 가리킬 수 있어 비운다. }
      if FRows.Count > AValue then
      begin
        FUndo.Clear;
      end;

      while FRows.Count > AValue do
      begin
        FRows.Delete(FRows.Count - 1);
      end;
    end;

    { 제거된 행의 변경추적 항목 정리 — 미정리 시 GetAllChanges/GetDeletedRows 가 더 이상 없는 행의
      변경을 반환해 앱이 유령 행을 저장한다. }
    if FChangeTracker <> nil then
      FChangeTracker.DropRowsFrom(AValue);

    { 제거된 행을 참조하는 머지 정리 — 앵커가 잘리면 삭제, 스팬만 넘치면 축소(잔존 dead-row 머지 오render 방지). }
    for var LMi := FMerges.Count - 1 downto 0 do
    begin
      var LM := FMerges[LMi];
      if LM.Row >= AValue then
        FMerges.Delete(LMi)
      else
      if LM.Row + LM.RowSpan > AValue then
      begin
        LM.RowSpan := AValue - LM.Row;
        if LM.RowSpan < 1 then
          FMerges.Delete(LMi)
        else
          FMerges[LMi] := LM;
      end;
    end;

    { 축소로 사라진 행의 유령 선택/커서를 정리한다(범위 밖 선택 잔존 방지). }
    for var LSel := FSelectedRows.Count - 1 downto 0 do
      if FSelectedRows[LSel] >= AValue then
        FSelectedRows.Delete(LSel);
    FSelection.Clear;   { 뷰키 셀선택은 축소 후 오행을 가리킬 수 있어 정리(M3 계열) }
    if FRow >= AValue then
      FRow := AValue - 1;
    if FRow < 0 then
      FRow := 0;

    { 활성 필터 시 FFilteredMap 재구성 — AddRow/InsertRow/DeleteRow 와 동일 불변식(안 하면
      GetRowCount 과다·MapRow 오행으로 유령/빈 행). 배치 중엔 EndUpdate 가 재구성. }
    if HasActiveFilters and (FUpdateCount = 0) then
      RebuildFilterMap;

    if FUpdateCount = 0 then
    begin
      UpdateIndicatorOffset;
      if UseDisplayRows then
        RebuildRows;
      UpdateScrollBars;
      Invalidate;
    end;
  end;
end;

function TCustomGrid.GetColors: TGridColors;
begin
  { 값 복사로 돌려준다 — 필드를 노출하면 Grid.Colors.X := v 가 컴파일되고, 그 대입은
    SetColors 를 거치지 않아 다음 테마 변경 때 사라진다. }
  Result := FColors;
end;

procedure TCustomGrid.SetColors(const AValue: TGridColors);
begin
  { 대입값 중 '현재 테마가 계산해 준 값과 다른' 멤버만 앱이 일부러 바꾼 것으로 본다.
    이렇게 해야 흔한 관용구
      LC := Grid.Colors; LC.Background := clWhite; Grid.Colors := LC;
    에서 Background 하나만 고정되고 나머지 21개는 테마를 계속 따라간다. 대입값 전체를
    오버라이드로 잡으면 이 관용구가 그리드를 테마에서 통째로 떼어 놓는다. }
  for var I := 0 to GRID_COLOR_COUNT - 1 do
  begin
    if PGridColorArray(@AValue)^[I] <> PGridColorArray(@FThemeColors)^[I] then
    begin
      FHasColorOverride[I] := True;
      PGridColorArray(@FColorOverrides)^[I] := PGridColorArray(@AValue)^[I];
    end;
  end;

  FColors := AValue;
  Invalidate;
end;

procedure TCustomGrid.SetTheme(AValue: TGridTheme);
begin
  if FTheme <> AValue then
  begin
    FTheme := AValue;
    InitThemeColors(AValue);
    DoThemeChanged;
    Invalidate;
  end;
end;

procedure TCustomGrid.SetTopRow(AValue: Integer);
var
  LMax, LRowCount, LY, LAvailH: Integer;
begin
  { 스크롤하면 풍선이 가리키던 칸이 그 자리에 없다 }
  if AValue <> FTopRow then
  begin
    ShowCellHintAt(-1, -1, '');
  end;

  LRowCount := GetRowCount;

  { 고정 행 아래로는 내려가지 않는다 — 고정 행은 스크롤 영역에 두 번 그려질 수 없다. }
  var LFixed := EffectiveFixedRows;

  { 가변 높이 기반 최대값 계산 }
  LMax := LRowCount - 1;
  LAvailH := DataBottom - ContentTop;
  LY := 0;
  for var I := LRowCount - 1 downto LFixed do
  begin
    LY := LY + GetActualRowHeight(I);
    if LY > LAvailH then
    begin
      LMax := I + 1;
      Break;
    end;

    if I = LFixed then
      LMax := LFixed;
  end;

  if LMax < LFixed then
    LMax := LFixed;

  if AValue < LFixed then
    AValue := LFixed;
  if AValue > LMax then
    AValue := LMax;

  if FTopRow <> AValue then
  begin
    FTopRow := AValue;
    UpdateScrollBars;
    Invalidate;

    if not (csDestroying in ComponentState) then
    begin
      TopRowChanged;
    end;

    { 스크롤이 끝 근처에 도달하면 이벤트 발생 (재진입 방지) }
    if Assigned(FOnScrollEnd) and not FScrollEndFiring
       and not (csDestroying in ComponentState)
       and (FTopRow + FVisibleRowCount >= LRowCount - 5) then
    begin
      FScrollEndFiring := True;
      try
        FOnScrollEnd(Self);
      finally
        FScrollEndFiring := False;
      end;
    end;
  end;
end;

procedure TCustomGrid.TopRowChanged;
begin
  { 재정의하는 쪽의 자리 }
end;

procedure TCustomGrid.PickImageFile;
begin
  var LDataRow := MapRow(FRow);
  if LDataRow < 0 then
  begin
    Exit;
  end;

  var LCurrent := GetCell(FCol, LDataRow);

  var LDlg := TOpenDialog.Create(nil);
  try
    LDlg.Filter := SRes(@SGridImageFilter);
    LDlg.Options := LDlg.Options + [ofFileMustExist, ofPathMustExist];
    LDlg.FileName := LCurrent;

    if not LDlg.Execute(Handle) then
    begin
      Exit;
    end;

    if LDlg.FileName = LCurrent then
    begin
      Exit;
    end;

    if FChangeTracker <> nil then
    begin
      FChangeTracker.TrackCellChange(FCol, LDataRow, LCurrent, LDlg.FileName);
    end;

    BeginUndoBatch;
    try
      SetCell(FCol, LDataRow, LDlg.FileName);
      DoEditCommitted(FCol, LDataRow, LCurrent, LDlg.FileName);
    finally
      EndUndoBatch;
    end;
  finally
    LDlg.Free;
  end;

  Invalidate;
end;

procedure TCustomGrid.ShowEditor;
var
  LRect: TRect;
  LDataRow: Integer;
  LHandled: Boolean;
  LEditorKind: TEditorKind;
  LEditorText: string;
begin
  if FEditing then
    Exit;

  if not CanEdit then
    Exit;

  if (FCol < 0) or (FCol >= FColumns.Count) then
    Exit;

  if (FRow < 0) or (FRow >= GetRowCount) then
    Exit;

  { 주의: 처음 그려지기 전에 편집을 열면(만들자마자, OnShow 에서) 첫 그리기가 부르는 Resize 가 편집을 끝낸다 —
    치던 값이 그대로 들어가고 나머지 글자는 다음 편집으로 간다. 그 Resize 를 편집을 열기 전에 마친다. }
  if Assigned(Parent) then
    EnsureWindowCreated;

  { 주의: 새 항목 행에서 편집을 시작하면 그 자리에 실제 행을 만든다 — 빈 줄은 자동으로 한 칸
    아래로 내려간다(GetRowCount 가 +1 이므로 FRow 는 그대로 새 데이터 행을 가리킨다).
    AddRow 가 실패하면(가상 모드 등) 편집을 열지 않는다. }
  if IsNewItemRow(FRow) then
  begin
    { 주의: 필터가 걸려 있으면 새 항목 행에서 입력을 받지 않는다. 방금 만든 빈 행은 필터에 걸러져 화면에서 사라지고,
      친 값은 갈 곳이 없어 버려지며, 시도할 때마다 숨은 빈 행이 하나씩 쌓인다(필터를 풀면 나타난다). }
    if HasActiveFilters then
    begin
      Exit;
    end;

    { 주의: 편집기가 열리지 않을 칸에서는 행을 만들지 않는다. 값을 직접 받지 않는 칸(진행 막대·단추)에서 키를
      누르거나 두 번 누를 때마다 빈 행이 하나씩 쌓인다. }
    if GetEffectiveEditorKind(FCol) in [ekProgress, ekButton] then
    begin
      Exit;
    end;

    { 변경을 추적하는 중이면 「새로 넣은 행」으로 표시되게 만든다 — 그냥 더하면 저장할 때 INSERT 가 빠진다. }
    var LNewDataRow := AddEditableRow;
    if LNewDataRow < 0 then
    begin
      Exit;
    end;

    UpdateMetrics;

    { 새 행이 화면의 어디에 놓였는지 찾아 선택을 맞춘다 — 정렬 중에는 맨 아래가 아닐 수 있다. }
    if MapRow(FRow) <> LNewDataRow then
    begin
      for var I := 0 to GetRowCount - 1 do
      begin
        if MapRow(I) = LNewDataRow then
        begin
          FRow := I;

          Break;
        end;
      end;
    end;
  end;

  { OnEdit 이벤트: 사용자가 처리한 경우 기본 동작 생략 }
  if Assigned(FOnEdit) then
  begin
    LHandled := False;
    FOnEdit(Self, FCol, MapRow(FRow), LHandled);
    if LHandled then
      Exit;
  end;

  LEditorKind := GetEffectiveEditorKind(FCol);

  { 체크박스: 에디터 대신 즉시 토글 }
  if LEditorKind = ekCheckBox then
  begin
    if FAutoEditPending then
    begin
      var LMousePt := ScreenToClient(Mouse.CursorPos);
      var LCellR := CellRect(FCol, FRow);
      if PtInRect(LCellR, LMousePt) then
      begin
        ToggleBoolean;
      end;
    end
    else
    begin
      ToggleBoolean;
    end;

    Exit;
  end;

  { 이미지: 에디터 대신 파일 선택 — 셀 값이 파일 경로다(체크박스와 같은 "즉시 동작" 갈래).
    앱이 자체 선택 UI 를 쓰려면 위쪽 OnEdit 에서 Handled 로 가로채면 된다. }
  if LEditorKind = ekImage then
  begin
    PickImageFile;

    Exit;
  end;

  { 편집기 결정 — 컬럼에 EditorName 이 있으면 등록소의 사용자 편집기가, 없으면 기본 10종이 온다. }
  var LEditor := ResolveInplaceEditor(FCol);

  { 읽기전용 종류: 에디터 없음 }
  if LEditor = nil then
  begin
    Exit;
  end;

  LRect := CellRect(FCol, FRow);

  { 가시 영역 밖이면 진입 안 함 }
  if (LRect.Right <= 0) or (LRect.Left >= ClientWidth) then
  begin
    Exit;
  end;

  if LRect.Left < 0 then
  begin
    LRect.Left := 0;
  end;

  LDataRow := MapRow(FRow);

  FEditing := True;
  Inc(FEditSession);
  FTypedOver := '';
  FEditCol := FCol;
  FEditRow := FRow;
  FEditDataRow := LDataRow;   { 편집 대상 데이터 행을 고정 — 커밋 시 라이브 매핑 재조회로 오행에 쓰지 않게 }

  LEditorText := GetCell(FCol, LDataRow);
  if LEditorText = NullMarker then
  begin
    LEditorText := '';
  end;

  { 빈 셀을 편집하러 들어오는 길에서는 표시 변환을 거치지 않으므로 여기서도 확인한다. }
  EnsureLookupLoaded(FColumns[FCol]);

  { 룩업 컬럼은 저장값(코드)이 아니라 표시값(명칭)으로 편집한다 — 목록에도 명칭이 뜨므로
    코드를 그대로 넣으면 아무 항목과도 맞지 않는다. }
  if FColumns[FCol].LookupList.Count > 0 then
  begin
    LEditorText := FormatDisplayValue(LEditorText, FColumns[FCol]);
  end;

  FActiveEditor := LEditor;
  var EditingControl := ControlOfEditor(LEditor);
  SetImeOfEditor(EditingControl);

  FActiveEditor.Activate(LRect, EditContext(FCol), LEditorText);
  if Assigned(FOnPrepareEditor) and (EditingControl is TControl) then
  begin
    var Session := FEditSession;
    FOnPrepareEditor(Self, FEditCol, FEditDataRow, TControl(EditingControl));
    { the handler closed it, or opened another }
    if not FEditing or (FEditSession <> Session) then
      Exit;
  end;

  var LInitialAccepted := False;
  FEditInitialValue := FActiveEditor.GetValue(LInitialAccepted);
  FEditInitialKnown := True;

  { 편집기의 Tab 은 언제나 그리드가 다룬다(EditorKeyDown). 폼에 맡기면 Shift+Tab 이 앞 칸이 아니라 편집기를 담은 이
    그리드로 가서, 나가려면 두 번 눌러야 한다. }
  var LEditorObject := ControlOfEditor(FActiveEditor);
  if LEditorObject is TCustomEdit then
  begin
    TCustomEdit(LEditorObject).SpecialKeys := TCustomEdit(LEditorObject).SpecialKeys + [eskTab];
  end;

  { 주의: 콤보는 여기서 목록을 펼치고, 그것은 <b>고르거나 닫을 때까지 돌아오지 않는</b> 모달 루프다. 처음 값은 그
    전에 읽어 두어야 한다 — 뒤에 읽으면 고른 값이 「처음 값」이 되어 손대지 않은 편집으로 버려진다.
    돌아왔을 때는 이 편집이 끝났거나 새 편집이 시작됐을 수 있으므로 아래에서 편집 상태를 더 만지지 않는다. }
  if not (FEditStartedByTyping and (LEditorObject is TGridComboInplaceEdit)) then
  begin
    LEditor.PostActivate;
  end;
end;

function TCustomGrid.TotalColumnsWidth: Integer;
var
  LAutoCol: Integer;
  LFixedW, LAvailW: Integer;
begin
  LAutoCol := -1;
  LFixedW := 0;
  for var I := 0 to FColumns.Count - 1 do
  begin
    { 주의: 배치와 같은 판정이다 — 파생 그리드가 접거나 숨긴 열(밴드)은 폭을 차지하지 않는다. 그것까지 세면
      가로 스크롤이 빈 자리까지 굴러간다. }
    if not IsColumnDisplayed(I) then
      Continue;
    if FColumns[I].AutoWidth then
      LAutoCol := I
    else
      Inc(LFixedW, Sc96(FColumns[I].Width));
  end;

  if LAutoCol >= 0 then
  begin
    { 주의: <see cref="DataRight"/> 를 쓴다 — <c>sbsOverlay</c>·<c>blsNone</c> 에서는
      스크롤바가 자리를 차지하지 않는다. AutoWidth 쪽만 고치고 여기를 두면 총폭이
      스크롤바 폭만큼 작게 나와, 그 값을 쓰는 <b>가로 스크롤 한계</b>가 어긋난다.
      「같은 것을 두 곳에서 셈하면 갈라진다」의 나머지 한 곳이 여기였다. }
    LAvailW := DataRight - IndicatorOffset;
    var LAutoW := LAvailW - LFixedW;
    if LAutoW < Sc96(FColumns[LAutoCol].Width) then
      LAutoW := Sc96(FColumns[LAutoCol].Width);
    Result := LFixedW + LAutoW;
  end
  else
  begin
    Result := 0;
    for var I := 0 to FColumns.Count - 1 do
    begin
      if IsColumnDisplayed(I) then
        Inc(Result, Sc96(FColumns[I].Width));
    end;
  end;
end;

procedure TCustomGrid.UpdateIndicatorOffset;
var
  LMaxRow, LNeeded: Integer;
begin
  if not (goIndicator in FOptions) or (FIndicator.Mode <> imRowNumber) then
    Exit;

  LMaxRow := GetRowCount;
  if LMaxRow = 0 then
    LMaxRow := 1;

  LNeeded := MulDiv(MeasureTextWidth(IntToStr(LMaxRow)) + Sc96(12), 96, FCurrentPPI);
  if LNeeded < 40 then
    LNeeded := 40;

  if FIndicator.Width <> LNeeded then
  begin
    FIndicator.Width := LNeeded;
    Invalidate;
  end;
end;

procedure TCustomGrid.UpdateMetrics;
var
  LY, LRowCount: Integer;
begin
  FVisibleRowCount := 0;
  LRowCount := GetRowCount;
  LY := ContentTop;
  for var I := FirstScrollRow to LRowCount - 1 do
  begin
    var LNextY := LY + GetActualRowHeight(I);
    if LNextY > DataBottom then
      Break;

    LY := LNextY;
    Inc(FVisibleRowCount);
  end;
end;

procedure TCustomGrid.UpdateScrollBars;
var
  LTotalW, LVisibleW: Integer;
begin
  { Parent 미설정 / 핸들 미생성 시 ClientWidth 접근하면 EInvalidOperation }
  if not HandleAllocated then
  begin
    if FUpdateCount = 0 then
    begin
      LayoutMayHaveChanged;
    end;
    Exit;
  end;

  { 주의: 행 수가 줄면 맨 위 행·선택 행이 없는 행을 가리킬 수 있다(다시 조회, 많은 행 삭제, 트리 모두 접기).
    그대로면 그리기가 한 줄도 그리지 않아 휠을 굴릴 때까지 빈 화면이다. 행 수가 바뀌는 길은 전부 여기를 지나므로
    여기서 한 번 맞춘다. }
  var LRowTotal := GetRowCount;
  if (LRowTotal > 0) and (FTopRow >= LRowTotal) then
  begin
    FTopRow := Max(EffectiveFixedRows, LRowTotal - Max(1, FVisibleRowCount));
  end;

  if FRow >= Max(1, LRowTotal) then
  begin
    FRow := Max(0, LRowTotal - 1);
  end;

  { 주의: 자동 폭은 DataRight 에서 나오고, 그것은 세로 막대가 필요한지(보이는 행 수)를 본다. 행을 더하는 길은 보이는
    행 수를 다시 세지 않고 여기로 오므로 먼저 센다 — 옛 수로 재면 막대가 있는 줄 알고 좁힌 폭이 그대로 남는다. }
  UpdateMetrics;

  { AutoWidth 컬럼 폭 갱신 }
  for var I := 0 to FColumns.Count - 1 do
  begin
    if FColumns[I].Visible and FColumns[I].AutoWidth then
    begin
      var LFixedW := 0;
      for var J := 0 to FColumns.Count - 1 do
      begin
        if FColumns[J].Visible and not FColumns[J].AutoWidth then
          Inc(LFixedW, Sc96(FColumns[J].Width));
      end;

      { 주의: <b>DataRight 를 쓴다.</b> <c>ClientWidth - VScrollW</c> 를 직접 셈하면 안 된다 —
        <see cref="DataRight"/> 는 <c>blsNone</c>·<c>sbsOverlay</c>·자리를 안 쓰는 <c>sbsAuto</c> 를
        제대로 가려낸다. 두 계산이 어긋나면 <b>오버레이 스크롤바에서도 오른쪽에 빈 띠</b>가 남는다.
        주의: 같은 것을 두 곳에서 셈하면 언젠가 반드시 갈라진다 — 근거를 하나로 모은다. }
      var LAvailW := DataRight - IndicatorOffset;
      var LAutoW := LAvailW - LFixedW;
      if LAutoW < Sc96(FColumns[I].MinWidth) then
        LAutoW := Sc96(FColumns[I].MinWidth);
      { 주의: 세터를 거치지 않고 필드에 쓴다(세터는 Changed 로 이 함수를 다시 부른다). 그래서 슬롯 캐시는
        여기서 직접 버린다 — 안 버리면 그리기와 히트 테스트가 옛 폭으로 돈다. }
      var LNewWidth := MulDiv(LAutoW, 96, FCurrentPPI);
      if FColumns[I].FWidth <> LNewWidth then
      begin
        FColumns[I].FWidth := LNewWidth;
        InvalidateCellSlots;
      end;
      Break;
    end;
  end;

  { 수평 스크롤 위치 보정 }
  LTotalW := TotalColumnsWidth;
  LVisibleW := DataRight - IndicatorOffset;
  if FScrollLeft > LTotalW - LVisibleW then
    FScrollLeft := Max(0, LTotalW - LVisibleW);

  if FUpdateCount = 0 then
  begin
    LayoutMayHaveChanged;
  end;
end;

procedure TCustomGrid.IncrementalSearchChar(AChar: Char);
const
  { 이 시간(ms) 이 지나면 모아 둔 글자를 버린다 — 윈도우 목록·탐색기의 관용값. }
  INCSEARCH_RESET_MS = 1000;
begin
  var LRowCount := GetRowCount;
  if (LRowCount = 0) or (FCol < 0) or (FCol >= FColumns.Count) then
  begin
    Exit;
  end;

  var LNow := Winapi.Windows.GetTickCount;
  if (FIncSearch <> '') and (LNow - FIncSearchTick > INCSEARCH_RESET_MS) then
  begin
    FIncSearch := '';
  end;

  FIncSearchTick := LNow;

  var LPrefix := FIncSearch + AChar;
  var LStart := FRow;

  { 주의: 같은 글자를 거듭 누르면 다음 후보로 넘어간다 — 그러지 않으면 첫 후보에 갇혀
    나머지에 닿을 방법이 없다. 글자가 늘어나는 경우에는 현재 행부터 다시 본다. }
  if (Length(FIncSearch) = 1) and SameText(FIncSearch, string(AChar)) then
  begin
    LPrefix := string(AChar);
    LStart := FRow + 1;
  end;

  var LFound := -1;
  for var I := 0 to LRowCount - 1 do
  begin
    var LRow := (LStart + I) mod LRowCount;
    var LDataRow := MapRow(LRow);
    if LDataRow < 0 then
    begin
      Continue;   { 그룹 머리글 등 데이터 행이 아닌 줄은 건너뛴다. }
    end;

    var LText := FormatDisplayValue(GetCell(FCol, LDataRow), FColumns[FCol], LDataRow);
    if SameText(Copy(LText, 1, Length(LPrefix)), LPrefix) then
    begin
      LFound := LRow;

      Break;
    end;
  end;

  { 맞는 행이 없으면 버퍼를 늘리지 않는다 — 오타 한 글자로 이후 타이핑이 전부 빗나가지 않게. }
  if LFound < 0 then
  begin
    Exit;
  end;

  FIncSearch := LPrefix;
  Row := LFound;
end;

procedure TCustomGrid.WMChar(var Message: TWMChar);
var
  LCh: Char;
begin
  LCh := Char(Message.CharCode);

  if FLoading then
  begin
    Exit;
  end;

  { 주의: 체크 칸은 스페이스로 바꾼다 — 마우스와 같은 관문(CanToggleCheck)을 지난다. 편집 경로(CanEdit)로 보내면
    조회 전용 그리드에 열어 둔 체크(cmAlways)가 키보드로는 바뀌지 않는다. 다른 글자는 체크를 뒤집지 않는다. }
  if (not FEditing) and (FCol >= 0) and (FCol < FColumns.Count) and
     (GetEffectiveEditorKind(FCol) = ekCheckBox) then
  begin
    if LCh = ' ' then
    begin
      if CanToggleCheck(FCol, FRow) then
      begin
        ToggleBoolean;
        Invalidate;
      end;

      Exit;
    end;

    if not (goIncrementalSearch in FOptions) then
    begin
      Exit;
    end;
  end;

  { 다른 열에 있어도 Space 로 그 행을 고르는 체크 열(TGridColumn.CheckOnSpace) — 앞의 것이 받는다. }
  { a Japanese input method types the wide one }
  if ((LCh = ' ') or (LCh = #$3000)) and not FEditing then
  begin
    for var I := 0 to FColumns.Count - 1 do
    begin
      if FColumns[I].CheckOnSpace and (GetEffectiveEditorKind(I) = ekCheckBox) then
      begin
        if ToggleCheckAt(I, FRow) then
        begin
          Invalidate;
        end;

        Exit;
      end;
    end;
  end;

  { 증분 검색이 켜져 있으면 타이핑은 <b>행 이동</b>이다 — 편집 시작보다 먼저 본다. }
  if (goIncrementalSearch in FOptions) and not FEditing and (LCh >= #32) then
  begin
    IncrementalSearchChar(LCh);

    Exit;
  end;

  if not FEditing and CanEdit and (LCh >= #32) then
  begin
    { 앱의 OnKeyPress 가 먼저 본다(델파이와 같다): 막으면 편집을 열지 않고, 바꾸면 바꾼 글자로 시작한다 }
    KeyPress(LCh);
    if (LCh = #0) or FreedInEvent or FEditing or not Focused then
    begin
      Exit;
    end;

    Message.CharCode := Ord(LCh);
    FEditStartedByTyping := True;
    try
      ShowEditor;
    finally
      FEditStartedByTyping := False;
    end;

    { 첫 입력 문자로 기존 값을 대체하도록 지우고 그대로 전달. 고르기 전용 콤보는 그 글자로 시작하는 항목을 고르므로
      지금 값을 지우지 않는다. }
    var LObject: TObject := if FEditing and (FActiveEditor <> nil) then ControlOfEditor(FActiveEditor) else nil;
    if (LObject is TCustomEdit) or (LObject is TCustomMemo) then
    begin
      if GetEffectiveEditorKind(FEditCol) <> ekDropDown then
      begin
        TypeOverEditor;
      end;

      FToldChar := LCh;
      PostMessage(TWinControl(LObject).Handle, WM_CHAR, Message.CharCode, Message.KeyData);
    end
    else
    { a date: its first digit }
    if (LObject is TDateTimePicker) and CharInSet(LCh, ['0'..'9']) then
    begin
      PostMessage(TWinControl(LObject).Handle, WM_CHAR, Message.CharCode, Message.KeyData);
    end;
  end
  else
    inherited;
end;

procedure TCustomGrid.WMGetDlgCode(var Message: TWMGetDlgCode);
begin
  inherited;
  Message.Result := Message.Result or DLGC_WANTARROWS or DLGC_WANTCHARS or DLGC_WANTALLKEYS;
  if not FTabNavigatesOut then
    Message.Result := Message.Result or DLGC_WANTTAB;
end;

function TCustomGrid.EditorHolds(AControl: Vcl.Base.Controls.TControl): Boolean;
begin
  var LEditor := ControlOfEditor(FActiveEditor);
  Result := FEditing and (LEditor is Vcl.Base.Controls.TControl) and
    Vcl.Base.Controls.TControl(LEditor).HoldsControl(AControl);
end;

function TCustomGrid.FinishEditor: Boolean;
begin
  var LEditor := ControlOfEditor(FActiveEditor);
  Result := not (LEditor is Vcl.Base.Controls.TControl) or Vcl.Base.Controls.TControl(LEditor).FinishEdit;
end;

function TCustomGrid.TakesChildKey(AFrom: Vcl.Base.Controls.TControl; AKey: Word; AShift: TShiftState): Boolean;
begin
  Result := False;
  if EditorHasPopup or not EditorHolds(AFrom) then
  begin
    Exit;
  end;

  var LKey := AKey;
  EditorKeyDown(AFrom, LKey, AShift);
  Result := LKey = 0;
end;

function TCustomGrid.InputUnread(out AReason: string): Boolean;
begin
  { 치던 셀을 먼저 확정해 본다. 거부된 셀도 다시 본다 — 그 사이에 고쳤을 수 있다 }
  if FEditing and not EditorHasPopup then
  begin
    try
      FinishEdit;
    except
      { 셀에 들어가지 않으면(필드의 OnValidate) 편집기가 까닭과 함께 남는다 }
      if not FEditing or (FEditErrorText = '') then
      begin
        raise;
      end;
    end;
  end;

  Result := FEditing and not EditorHasPopup;
  AReason := '';
  if Result then
  begin
    AReason := if FEditErrorText <> '' then FEditErrorText else SLangDef('grid.edit.invalid', '값이 올바르지 않습니다');
  end;
end;

function TCustomGrid.TellWayBack(const AHint: string): Boolean;
begin
  Result := FEditing and (FEditErrorText <> '');
  if Result then
  begin
    FEditErrorHint := AHint;
    Invalidate;
  end;
end;

function TCustomGrid.HoldsTyped: Boolean;
begin
  Result := FEditing and not (csDestroying in ComponentState);
end;

function TCustomGrid.EditorChanged: Boolean;
begin
  Result := FEditing and Assigned(FActiveEditor);
  if Result then
  begin
    var LAccepted := True;
    var LText := FActiveEditor.GetValue(LAccepted);
    Result := not LAccepted or not FEditInitialKnown or (LText <> FEditInitialValue);
  end;
end;

procedure TCustomGrid.RecordCancelled;
begin
  if HoldsTyped and not EditorHasPopup then
  begin
    HideEditor(False);
  end;
end;

procedure TCustomGrid.KeepBackTyped(AOn: Boolean);
begin
  FTypedKeptBack := AOn;
end;

procedure TCustomGrid.DropTyped;
begin
  if HoldsTyped then
  begin
    HideEditor(False);
  end;
end;

function TCustomGrid.FinishEdit: Boolean;
begin
  if FEditing and not EditorHasPopup then
  begin
    if not FinishEditor then
    begin
      Exit(False);
    end;

    var LStays := Vcl.Base.Controls.FinishingInPlace;
    FEditorStays := LStays;
    HideEditor(True);
    { 검증이 거부하면 편집기가 남는다 }
    if FEditing and (not LStays or (FEditErrorText <> '')) then
    begin
      Exit(False);
    end;
  end;

  Result := inherited FinishEdit;
end;

function TCustomGrid.WantKeys: TWantKeys;
begin
  Result := inherited WantKeys;
  if not FShowFindPanel then
  begin
    Exclude(Result, wkEscape);
  end;
end;

procedure TCustomGrid.WMGridShowEditor(var Message: TMessage);
begin
  if not FEditing and CanEdit then
    ShowEditor;
end;

procedure TCustomGrid.WMTimer(var Message: TWMTimer);
begin
  if Message.TimerID = AutoScrollTimerId then
  begin
    if not (FCellDragging or FFillDragging) then
    begin
      StopAutoScrollTimer;
      Exit;
    end;

    var LRowCount := GetRowCount;
    var LScrolled := False;

    { 수직 스크롤 }
    if FLastDragY < ContentTop then
    begin
      { 위로 스크롤 }
      if FTopRow > 0 then
      begin
        SetTopRow(FTopRow - 1);
        LScrolled := True;
      end;
    end
    else
    if FLastDragY >= DataBottom then
    begin
      { 아래로 스크롤 }
      if FTopRow + FVisibleRowCount < LRowCount then
      begin
        SetTopRow(FTopRow + 1);
        LScrolled := True;
      end;
    end;

    { 수평 스크롤 }
    var LDataLeft := IndicatorOffset;
    var LDataW := DataRight - LDataLeft;
    var LTotalW := TotalColumnsWidth;
    var LMaxScroll := Max(0, LTotalW - LDataW);

    if FLastDragX < LDataLeft then
    begin
      if FScrollLeft > 0 then
      begin
        FScrollLeft := Max(0, FScrollLeft - 40);
        LScrolled := True;
      end;
    end
    else
    if FLastDragX >= DataRight then
    begin
      if FScrollLeft < LMaxScroll then
      begin
        FScrollLeft := Min(LMaxScroll, FScrollLeft + 40);
        LScrolled := True;
      end;
    end;

    if LScrolled then
    begin
      UpdateActiveDragTarget;
    end;
  end
  else
  if Message.TimerID = LoadingTimerId then
  begin
    if not FLoading then
    begin
      StopLoadingTimer;

      Exit;
    end;

    FLoadingAngle := (FLoadingAngle + 30) mod 360;

    { 회전 표시 자리만 다시 그린다 — 전체를 다시 그리면 큰 그리드에서 70ms 마다 전부 칠한다. }
    if not FLoadingSpinnerRect.IsEmpty then
    begin
      Invalidate;  { the control's own: Handle is a message-only window (windowless SC), InvalidateRect on it paints nothing }
    end;
  end
  else
    inherited;
end;

procedure TCustomGrid.WMDestroy(var Message: TWMDestroy);
begin
  { 창이 없어지면 타이머도 함께 죽는다 — 표식을 비워야 다음 Paint 가 다시 건다. }
  FLoadingTimer := 0;

  inherited;
end;

procedure TCustomGrid.StartLoadingTimer;
begin
  if (FLoadingTimer = 0) and HandleAllocated then
  begin
    FLoadingTimer := SetTimer(Handle, LoadingTimerId, LoadingInterval, nil);
  end;
end;

procedure TCustomGrid.StopLoadingTimer;
begin
  if (FLoadingTimer <> 0) and HandleAllocated then
  begin
    KillTimer(Handle, LoadingTimerId);
  end;

  FLoadingTimer := 0;
end;

procedure TCustomGrid.SetLoading(AValue: Boolean);
begin
  if FLoading = AValue then
  begin
    Exit;
  end;

  FLoading := AValue;
  FLoadingAngle := 0;

  if FLoading then
  begin
    { 편집 중이던 값은 버린다 — 조회 결과와 어느 쪽이 남을지 정할 수 없다. }
    if FEditing then
    begin
      HideEditor(False);
    end;
  end
  else
  begin
    StopLoadingTimer;
    FLoadingSpinnerRect := TRect.Empty;
  end;

  Invalidate;
end;

procedure TCustomGrid.SetLoadingText(const AValue: string);
begin
  if FLoadingText <> AValue then
  begin
    FLoadingText := AValue;
    if FLoading then
    begin
      Invalidate;
    end;
  end;
end;

procedure TCustomGrid.SetEmptyText(const AValue: string);
begin
  if FEmptyText <> AValue then
  begin
    FEmptyText := AValue;
    Invalidate;
  end;
end;

procedure TCustomGrid.SetShowEmptyText(AValue: Boolean);
begin
  if FShowEmptyText <> AValue then
  begin
    FShowEmptyText := AValue;
    Invalidate;
  end;
end;

procedure TCustomGrid.PaintEmptyText;
begin
  var LDataRows := GetRowCount;
  if NewItemRowEnabled then
  begin
    Dec(LDataRows);
  end;

  if (LDataRows > 0) or (D2D = nil) then
  begin
    Exit;
  end;

  var LText := FEmptyText;
  if LText = '' then
  begin
    LText := SLangDef('grid.empty', '표시할 데이터가 없습니다');
  end;

  { 새 항목 행이 있으면 그 아래부터가 빈 자리다. }
  var LTop := ContentTop;
  if NewItemRowEnabled then
  begin
    Inc(LTop, GetActualRowHeight(0));
  end;

  var LArea := Rect(IndicatorOffset, LTop, DataRight, DataBottom);
  if (LArea.Width <= 0) or (LArea.Height <= 0) then
  begin
    Exit;
  end;

  var LH := D2D.TextHeight(LText);
  var LCY := (LArea.Top + LArea.Bottom) div 2;
  D2D.DrawTextRect(Rect(LArea.Left, LCY - LH div 2, LArea.Right, LCY + LH - LH div 2), LText,
    taCenter, FColors.HintFont);
end;

procedure TCustomGrid.PaintLoadingOverlay;
begin
  if D2D = nil then
  begin
    Exit;
  end;

  var LArea := Rect(0, FixedRowsTop, ClientWidth, DataBottom);
  if (LArea.Width <= 0) or (LArea.Height <= 0) then
  begin
    FLoadingSpinnerRect := TRect.Empty;

    Exit;
  end;

  D2D.FillRect(LArea, FColors.Background, 0.65);

  var LText := FLoadingText;
  if LText = '' then
  begin
    LText := SLangDef('grid.loading', '불러오는 중...');
  end;

  var LR := Sc96(LOADING_SPINNER_R_96);
  var LGap := Sc96(PAD_SM_96);
  var LTextH := D2D.TextHeight(LText);
  var LTotalH := 2 * LR + LGap + LTextH;
  var LCX := (LArea.Left + LArea.Right) div 2;
  var LTop := (LArea.Top + LArea.Bottom - LTotalH) div 2;
  var LCY := LTop + LR;

  { 회전 표시 — 270° 호가 30° 씩 돈다. 타이머는 이 사각형만 다시 그린다. }
  var LPad := Sc96(2);
  FLoadingSpinnerRect := Rect(LCX - LR - LPad, LCY - LR - LPad, LCX + LR + LPad, LCY + LR + LPad);
  D2D.DrawArc(LCX, LCY, LR, 0, 360, FColors.GridLine, 1.0, Sc96(2));
  D2D.DrawArc(LCX, LCY, LR, FLoadingAngle, 270, FColors.Selection, 1.0, Sc96(2));

  var LTextTop := LCY + LR + LGap;
  D2D.DrawTextRect(Rect(LArea.Left, LTextTop, LArea.Right, LTextTop + LTextH), LText,
    taCenter, FColors.FontColor);
end;

function TCustomGrid.EffectiveAutoEdit(ACol: Integer): Boolean;
begin
  Result := FAutoEdit;

  if (ACol >= 0) and (ACol < FColumns.Count) then
  begin
    case FColumns[ACol].EditTrigger of
      etClick:
        Result := True;

      etDblClick:
        Result := False;
    end;
  end;
end;

function TCustomGrid.IsCellFilled(ACol, AVisualRow: Integer): Boolean;
begin
  var LDataRow := MapRow(AVisualRow);
  Result := (LDataRow >= 0) and (GetCell(ACol, LDataRow) <> '');
end;

function TCustomGrid.BlockEdgeRow(ACol, ARow, ADir: Integer): Integer;
begin
  Result := ARow;

  var LLast := GetRowCount - 1;
  if (LLast < 0) or (ACol < 0) or (ACol >= FColumns.Count) then
  begin
    Exit;
  end;

  var LNext := ARow + ADir;
  if (LNext < 0) or (LNext > LLast) then
  begin
    Exit;
  end;

  { Excel 규칙: 지금 칸과 다음 칸이 모두 차 있으면 블록의 끝까지, 아니면 빈 칸을 건너
    다음 채워진 칸까지. 끝까지 아무것도 없으면 끝 행. }
  if IsCellFilled(ACol, ARow) and IsCellFilled(ACol, LNext) then
  begin
    Result := LNext;
    while (Result + ADir >= 0) and (Result + ADir <= LLast) and IsCellFilled(ACol, Result + ADir) do
    begin
      Result := Result + ADir;
    end;
  end
  else
  begin
    Result := LNext;
    while (Result >= 0) and (Result <= LLast) and not IsCellFilled(ACol, Result) do
    begin
      Result := Result + ADir;
    end;

    if (Result < 0) or (Result > LLast) then
    begin
      if ADir > 0 then
      begin
        Result := LLast;
      end
      else
      begin
        Result := 0;
      end;
    end;
  end;
end;

function TCustomGrid.BlockEdgeCol(ACol, ARow, ADir: Integer): Integer;
begin
  Result := ACol;

  var LCols := TList<Integer>.Create;
  try
    for var I := 0 to FColumns.Count - 1 do
    begin
      if IsColumnDisplayed(I) then
      begin
        LCols.Add(I);
      end;
    end;

    var LPos := LCols.IndexOf(ACol);
    var LLast := LCols.Count - 1;
    if (LPos < 0) or (LLast < 0) then
    begin
      Exit;
    end;

    var LNext := LPos + ADir;
    if (LNext < 0) or (LNext > LLast) then
    begin
      Exit;
    end;

    { BlockEdgeRow 와 같은 규칙을 보이는 컬럼 순번 위에서 적용한다. }
    var LEnd: Integer;
    if IsCellFilled(LCols[LPos], ARow) and IsCellFilled(LCols[LNext], ARow) then
    begin
      LEnd := LNext;
      while (LEnd + ADir >= 0) and (LEnd + ADir <= LLast) and IsCellFilled(LCols[LEnd + ADir], ARow) do
      begin
        LEnd := LEnd + ADir;
      end;
    end
    else
    begin
      LEnd := LNext;
      while (LEnd >= 0) and (LEnd <= LLast) and not IsCellFilled(LCols[LEnd], ARow) do
      begin
        LEnd := LEnd + ADir;
      end;

      if (LEnd < 0) or (LEnd > LLast) then
      begin
        if ADir > 0 then
        begin
          LEnd := LLast;
        end
        else
        begin
          LEnd := 0;
        end;
      end;
    end;

    Result := LCols[LEnd];
  finally
    LCols.Free;
  end;
end;

function TCustomGrid.CanMoveCurrentRow(ADelta: Integer): Boolean;
begin
  var LTarget := FRow + ADelta;
  Result := (ADelta <> 0) and CanMoveRows and (FRow >= 0) and (LTarget >= 0) and
    (LTarget < GetRowCount) and not IsNewItemRow(FRow) and not IsNewItemRow(LTarget);
end;

function TCustomGrid.MoveCurrentRow(ADelta: Integer): Boolean;
begin
  Result := False;

  var LTarget := FRow + ADelta;
  if (FRow < 0) or (LTarget < 0) or (LTarget >= GetRowCount) or
     IsNewItemRow(FRow) or IsNewItemRow(LTarget) then
  begin
    Exit;
  end;

  if FEditing then
  begin
    HideEditor(True);
    if FEditing then
    begin
      Exit;
    end;
  end;

  if not MoveRow(FRow, LTarget) then
  begin
    Exit;
  end;

  { MoveRow 는 선택을 비운다 — 옮긴 행을 다시 현재 행으로 세워 커서가 따라가게 한다. }
  FRow := LTarget;
  FSelectedRows.Clear;
  if FSelectionMode = smRow then
  begin
    FSelection.Clear;
    FSelectedRows.Add(LTarget);
  end
  else
  begin
    FSelection.SelectRange(TGridRange.Cell(Max(0, FCol), LTarget));
  end;

  FSelAnchorCol := FCol;
  FSelAnchorRow := LTarget;
  MakeCellVisible(Max(0, FCol), LTarget);
  Invalidate;

  DoSelectionChanged;
  Result := True;
end;

procedure TCustomGrid.StartAutoScrollTimer;
begin
  if FAutoScrollTimer = 0 then
    FAutoScrollTimer := SetTimer(Handle, AutoScrollTimerId, AutoScrollInterval, nil);
end;

procedure TCustomGrid.StopAutoScrollTimer;
begin
  { HandleAllocated 가드 — Destroy 경로에서 Handle 을 읽으면 죽어가는 컨트롤의
    윈도우 핸들이 HandleNeeded→CreateWnd 로 부활(resurrect)할 수 있다. }
  if (FAutoScrollTimer <> 0) and HandleAllocated then
  begin
    KillTimer(Handle, AutoScrollTimerId);
    FAutoScrollTimer := 0;
  end
  else
    FAutoScrollTimer := 0;
end;

procedure TCustomGrid.UpdateDragSelection;
var
  LDragRow, LDragCol: Integer;
  LRowCount: Integer;
begin
  { 다중 선택이 아니면 드래그 선택 무시 }
  if not IsMultiSelect then
  begin
    Exit;
  end;

  LRowCount := GetRowCount;

  { 마우스 위치에서 행/컬럼 결정 (범위 밖이면 클램프) }
  if FLastDragY < ContentTop then
    LDragRow := FTopRow
  else
  if FLastDragY >= DataBottom then
    LDragRow := Min(FTopRow + FVisibleRowCount, LRowCount - 1)
  else
    LDragRow := RowAtY(FLastDragY);

  LDragCol := ColAtX(FLastDragX);

  { X가 왼쪽 밖이면 첫 번째 보이는 컬럼 }
  if (LDragCol < 0) and (FLastDragX < IndicatorOffset) then
  begin
    for var I := 0 to FColumns.Count - 1 do
    begin
      if FColumns[I].Visible then
      begin
        LDragCol := I;
        Break;
      end;
    end;
  end;

  { X가 오른쪽 밖이면 마지막 보이는 컬럼 }
  if (LDragCol < 0) and (FLastDragX >= DataRight) then
  begin
    for var I := FColumns.Count - 1 downto 0 do
    begin
      if FColumns[I].Visible then
      begin
        LDragCol := I;
        Break;
      end;
    end;
  end;

  if (LDragRow < 0) or (LDragRow >= LRowCount) or (LDragCol < 0) then
    Exit;

  if (LDragRow = FRow) and (LDragCol = FCol) then
    Exit;

  FRow := LDragRow;
  FCol := LDragCol;

  if FSelectionMode = smRow then
  begin
    FSelectedRows.Clear;
    for var R := Min(FCellDragAnchorRow, LDragRow) to Max(FCellDragAnchorRow, LDragRow) do
      FSelectedRows.Add(R);
  end
  else
  begin
    { 주의: Ctrl 드래그는 기존 선택에 더한다(불연속 범위). FCellDragAdditive 는 드래그 시작 때 정해진다. }
    var LDragRange := TGridRange.Create(FCellDragAnchorCol, FCellDragAnchorRow,
      LDragCol, LDragRow);

    if FCellDragAdditive then
    begin
      FSelection.RemoveRange(FCellDragLastRange);
      FSelection.AddRange(LDragRange);
      FCellDragLastRange := LDragRange;
    end
    else
      FSelection.SelectRange(LDragRange);
  end;

  Invalidate;

  DoSelectionChanged;
end;

function TCustomGrid.CompositionEditor: TWinControl;
begin
  Result := nil;
  if FEditing and (FActiveEditor <> nil) and ((ControlOfEditor(FActiveEditor)) is TCustomWinControl) and
    TCustomWinControl(ControlOfEditor(FActiveEditor)).TakesComposedText then
  begin
    Result := TWinControl(ControlOfEditor(FActiveEditor));
  end;
end;

{ Empties the editor for the text whose first letter opened it. What it held comes back when that is refused
  (EditorKeyPress). }
procedure TCustomGrid.TypeOverEditor;
begin
  var LObject := ControlOfEditor(FActiveEditor);
  if LObject is TCustomEdit then
  begin
    FTypedOver := TCustomEdit(LObject).Text;
    TCustomEdit(LObject).Text := '';
    TCustomEdit(LObject).SelStart := 0;
  end
  else
  if LObject is TCustomMemo then
  begin
    FTypedOver := TCustomMemo(LObject).Text;
    TCustomMemo(LObject).Text := '';
  end;
end;

function TCustomGrid.CellTakesComposedText: Boolean;
begin
  Result := True;
  if (goIncrementalSearch in FOptions) or (FCol < 0) or (FCol >= FColumns.Count) then
  begin
    Exit;
  end;

  if GetEffectiveEditorKind(FCol) = ekCheckBox then
  begin
    Exit(False);
  end;

  { not edited here: the letters are the program's (OnKeyPress) }
  if not ColumnEditable(FCol) then
  begin
    Exit;
  end;

  if NamedEditor(FCol) <> '' then
  begin
    var LEditor := ResolveInplaceEditor(FCol);
    if (LEditor <> nil) and ((ControlOfEditor(LEditor)) is TCustomWinControl) then
    begin
      Exit(TCustomWinControl(ControlOfEditor(LEditor)).TakesComposedText);
    end;
  end;

  Result := not (GetEffectiveEditorKind(FCol) in [ekSpin, ekDate, ekProgress, ekButton, ekImage]) and
    (FColumns[FCol].ColumnType <> ctNumber);
end;

function TCustomGrid.ImeModeOfCell: TImeMode;
begin
  if not CellTakesComposedText then
    Exit(imDisable);
  Result := inherited WantedImeMode;
  if ColumnEditable(FCol) and not (goIncrementalSearch in FOptions) and (FColumns[FCol].ImeMode <> imDontCare) then
    Result := FColumns[FCol].ImeMode;
end;

function TCustomGrid.WantedImeMode: TImeMode;
begin
  FImeOfCell := ImeModeOfCell;
  Result := FImeOfCell;
end;

procedure TCustomGrid.FollowImeOfCell;
begin
  if HandleAllocated and Focused and not (csDestroying in ComponentState) and (FImeOfCell <> ImeModeOfCell) then
  begin
    ResetIme;
    SetIme;
  end;
end;

function TCustomGrid.ForwardImeToEditor(var AMessage: TMessage): Boolean;
begin
  { 주의: 한글 키 한 번이 만든 조합 메시지들(시작·조합 글자)은 <b>키를 받은 창</b>, 곧 그리드 앞으로 줄을 선다.
    시작 메시지에서 편집기를 열어 포커스를 옮겨도 뒤따르는 조합 글자 메시지는 여전히 그리드로 온다.
    편집기에 건네지 않으면 편집기는 첫 글자가 조합 중임을 모른다 — 화면에 안 보이고, 그 한 글자만 치고
    칸을 떠나면 확정되지 못한 채 사라진다. }
  var LEdit := CompositionEditor;
  Result := LEdit <> nil;
  if Result then
  begin
    AMessage.Result := SendMessage(LEdit.Handle, AMessage.Msg, AMessage.WParam, AMessage.LParam);
  end;
end;

procedure TCustomGrid.WMIMEStartComposition(var Message: TMessage);
begin
  if FEditing then
  begin
    if not ForwardImeToEditor(Message) then
    begin
      inherited;
    end;

    Exit;
  end;

  { 편집을 시작하지 않는 경우는 기본 처리에 맡긴다 — 조합이 끝난 글자가 WM_CHAR 로 와서 증분 검색과
    OnKeyPress 가 영문과 같은 길로 받는다. }
  if FLoading or (goIncrementalSearch in FOptions) or not CanEdit then
  begin
    inherited;

    Exit;
  end;

  { 고르기 전용 콤보는 조합 글자를 받지 않는다 — 전처럼 목록을 펼친다 }
  FEditStartedByTyping := (FCol >= 0) and (FCol < FColumns.Count) and (GetEffectiveEditorKind(FCol) = ekCombo);
  try
    ShowEditor;
  finally
    FEditStartedByTyping := False;
  end;

  var LEdit := CompositionEditor;
  if LEdit = nil then
  begin
    { 주의: 편집기가 열리지 않았거나(체크 토글·그림 고르기·화면 밖의 칸) 글자를 받지 않는 편집기다.
      시작된 조합을 받을 곳이 없으니 버린다 — 두면 조합 창이 그리드 구석에 뜬 채 남는다. }
    ImeCancel(Handle);
    Message.Result := 0;

    Exit;
  end;

  { IME 조합 시작 시 기존 값을 지워 대체 입력 준비 }
  if GetEffectiveEditorKind(FEditCol) in [ekText, ekSpin, ekCombo, ekMemo] then
  begin
    TypeOverEditor;
  end;

  Message.Result := SendMessage(LEdit.Handle, Message.Msg, Message.WParam, Message.LParam);
end;

procedure TCustomGrid.WMIMEComposition(var Message: TMessage);
begin
  if not ForwardImeToEditor(Message) then
  begin
    inherited;
  end;
end;

procedure TCustomGrid.WMIMEEndComposition(var Message: TMessage);
begin
  if not ForwardImeToEditor(Message) then
  begin
    inherited;
  end;
end;

procedure TCustomGrid.WMIMEChar(var Message: TMessage);
begin
  if not ForwardImeToEditor(Message) then
  begin
    inherited;
  end;
end;

procedure TCustomGrid.SettleEditorComposition(const AEditor: IGridInplaceEditor; AAccept: Boolean);
begin
  if (AEditor <> nil) and ((ControlOfEditor(AEditor)) is TCustomWinControl) then
  begin
    TCustomWinControl(ControlOfEditor(AEditor)).EndComposition(AAccept);
  end;
end;

{ Protected scroll state accessors }

function TCustomGrid.GetScrollLeft: Integer;
begin
  Result := FScrollLeft;
end;

procedure TCustomGrid.SetScrollLeftValue(AValue: Integer);
begin
  FScrollLeft := AValue;
end;

function TCustomGrid.GetScrollDragging: Boolean;
begin
  Result := FScrollDragging;
end;

procedure TCustomGrid.SetScrollDragging(AValue: Boolean);
begin
  FScrollDragging := AValue;
end;

function TCustomGrid.GetScrollDragStartX: Integer;
begin
  Result := FScrollDragStartX;
end;

procedure TCustomGrid.SetScrollDragStartX(AValue: Integer);
begin
  FScrollDragStartX := AValue;
end;

function TCustomGrid.GetScrollDragStartLeft: Integer;
begin
  Result := FScrollDragStartLeft;
end;

procedure TCustomGrid.SetScrollDragStartLeft(AValue: Integer);
begin
  FScrollDragStartLeft := AValue;
end;

function TCustomGrid.GetTotalColumnsWidth: Integer;
begin
  Result := TotalColumnsWidth;
end;

function TCustomGrid.GetIndicatorOffset: Integer;
begin
  Result := IndicatorOffset;
end;

function TCustomGrid.GetDataRight: Integer;
begin
  Result := DataRight;
end;

{$REGION 'TCustomGrid — Grouping'}

function TCustomGrid.IsGrouped: Boolean;
begin
  Result := (FDataMode = gdmInternal) and (FGroupColumns.Count > 0);
end;

function TCustomGrid.IsGroupRow(AVisualRow: Integer): Boolean;
begin
  { 그룹헤더·그룹푸터 모두 비데이터 행 — 선택/편집/내보내기 스킵 대상 }
  Result := IsGrouped
    and (AVisualRow >= 0)
    and (AVisualRow < FDisplayRows.Count)
    and (FDisplayRows[AVisualRow].Kind in [drGroupHeader, drGroupFooter]);
end;

function TCustomGrid.GroupRowAt(AVisualRow: Integer): TDisplayRow;
begin
  Result := Default(TDisplayRow);
  if (AVisualRow >= 0) and (AVisualRow < FDisplayRows.Count) then
    Result := FDisplayRows[AVisualRow];
end;

function TCustomGrid.GetGroupedColumnCount: Integer;
begin
  Result := FGroupColumns.Count;
end;

{ 그룹 요약 누적기 — BuildDisplayRows 내부 전용 }
type
  TGroupAggAcc = class
    Path: string;
    Parent: TGroupAggAcc;
    Rows: Integer;        // 그룹 내 데이터행 수
    Totals: TArray<TGridTotal>;   // 요약 컬럼마다
  end;

function TCustomGrid.GroupBuildSignature: string;
begin
  { 정렬·집계 결과를 좌우하는 것 중 데이터 스탬프가 모르는 것 — 그룹 열·정렬 키·요약 표시. }
  var LSB := TStringBuilder.Create;
  try
    for var I := 0 to FGroupColumns.Count - 1 do
    begin
      LSB.Append(FGroupColumns[I]).Append(',');
    end;

    LSB.Append('|');
    for var I := 0 to FSortKeys.Count - 1 do
    begin
      LSB.Append(FSortKeys[I].ColIndex).Append(':').Append(Ord(FSortKeys[I].Order)).Append(',');
    end;

    LSB.Append('|').Append(Ord(FShowGroupSummaries)).Append('|').Append(FSortMap.Count);
    Result := LSB.ToString;
  finally
    LSB.Free;
  end;
end;

procedure TCustomGrid.BuildDisplayRows;
var
  LGroupCols: TList<TSortKey>;
  LComparer: IComparer<Integer>;
  LAggCols: TList<Integer>;
  LAggs: TDictionary<string, TGroupAggAcc>;
  LGroups: TObjectList<TGroupAggAcc>;
  LKeys: TArray<TSortKeyColumn>;
begin
  DataChanged;

  FDisplayRows.Clear;
  FGroupAggCache.Clear;
  FGroupAggPlain.Clear;
  FGroupChildCounts.Clear;
  FGroupBuildSig := '';
  if FGroupColumns.Count = 0 then
    Exit;

  LGroupCols := TList<TSortKey>.Create;
  try
    { 그룹 컬럼(오름차순) + 기존 FSortKeys(그룹 컬럼과 중복 제외) 결합 }
    for var GC := 0 to FGroupColumns.Count - 1 do
    begin
      var LKey: TSortKey;
      LKey.ColIndex := FGroupColumns[GC];
      LKey.Order := soAscending;
      LGroupCols.Add(LKey);
    end;

    for var SK := 0 to FSortKeys.Count - 1 do
    begin
      var LAlreadyGrouped := False;
      for var GC := 0 to FGroupColumns.Count - 1 do
      begin
        if FSortKeys[SK].ColIndex = FGroupColumns[GC] then
        begin
          LAlreadyGrouped := True;
          Break;
        end;
      end;

      if not LAlreadyGrouped then
        LGroupCols.Add(FSortKeys[SK]);
    end;

    { FSortMap을 결합 키 순서로 재정렬 — 같은 그룹 데이터행이 인접하도록 }
    LKeys := BuildSortKeyColumns(Self, LGroupCols.ToArray, FSortMap);

    LComparer := TDelegatedComparer<Integer>.Create(
      function(const ALeft, ARight: Integer): Integer
      begin
        Result := 0;
        for var K := 0 to High(LKeys) do
        begin
          Result := CompareRowSortKey(LKeys[K], ALeft, ARight);

          { 주의: <b>그룹은 글자가 똑같아야 한 그룹</b>인데 정렬은 대소문자를 가리지 않고 숫자는 값으로 견준다.
            그래서 정렬이 「같다」고 한 행들 사이에 글자가 다른 행이 끼면(a, A, a / 1, 1.0, 1) 같은 그룹이
            조각나 머리글이 여러 번 나온다. 그룹 기준 열에서는 동률을 글자 그대로 한 번 더 갈라,
            글자가 같은 행끼리 붙여 놓는다. }
          if (Result = 0) and (K < FGroupColumns.Count) then
            Result := CompareStr(LKeys[K].Texts[ALeft], LKeys[K].Texts[ARight]);

          if not LKeys[K].Ascending then
            Result := -Result;

          if Result <> 0 then
            Break;
        end;

        { 안정 정렬 보장 — 동률(같은 그룹·정렬값)은 원본 데이터행 순서 유지.
          TList.Sort 는 불안정(QuickSort)이라 tie-breaker 없으면 접기/펼치기로
          BuildDisplayRows 재호출 시마다 동률 행 순서가 뒤바뀐다. }
        if Result = 0 then
          Result := ALeft - ARight;
      end
    );
    FSortMap.Sort(LComparer);

    { 각 그룹 경로별 데이터행 수(ChildCount) + 그룹 요약 집계 사전 계산 }
    LAggCols := TList<Integer>.Create;
    LAggs := TDictionary<string, TGroupAggAcc>.Create;
    LGroups := TObjectList<TGroupAggAcc>.Create;
    try
      { 요약 대상 컬럼 = FooterFunction<>ffNone 이고 그룹 기준 컬럼이 아닌 것 }
      if FShowGroupSummaries then
      begin
        for var CI := 0 to FColumns.Count - 1 do
        begin
          if (FColumns[CI].FooterFunction <> ffNone) and (not FGroupColumns.Contains(CI)) then
            LAggCols.Add(CI);
        end;
      end;

      { 정렬되어 있어 같은 그룹의 행은 이어진다 — 그룹이 바뀔 때만 경로를 만들어 찾는다. 셀은 가장 안쪽 그룹에 한 번만
        더하고, 바깥 그룹은 안쪽 것을 합쳐 얻는다. }
      var LLevels := FGroupColumns.Count;
      var LOpen: TArray<TGroupAggAcc>;
      SetLength(LOpen, LLevels);
      var LLast: TArray<string>;
      SetLength(LLast, LLevels);
      for var RI := 0 to FSortMap.Count - 1 do
      begin
        var LDataRow := FSortMap[RI];
        var LChanged := 0;
        while (LChanged < LLevels) and (LOpen[LChanged] <> nil) and (LKeys[LChanged].Texts[LDataRow] = LLast[LChanged]) do
        begin
          Inc(LChanged);
        end;

        for var L := LChanged to LLevels - 1 do
        begin
          LLast[L] := LKeys[L].Texts[LDataRow];
          var LPath := IntToStr(FGroupColumns[L]) + '=' + LLast[L];
          if L > 0 then
          begin
            LPath := LOpen[L - 1].Path + #1 + LPath;
          end;

          var LGroup: TGroupAggAcc;
          if not LAggs.TryGetValue(LPath, LGroup) then
          begin
            LGroup := TGroupAggAcc.Create;
            LGroups.Add(LGroup);
            LAggs.Add(LPath, LGroup);
            LGroup.Path := LPath;
            LGroup.Parent := if L > 0 then LOpen[L - 1] else nil;
            SetLength(LGroup.Totals, LAggCols.Count);
            for var AC := 0 to LAggCols.Count - 1 do
            begin
              LGroup.Totals[AC].IsReal := IsRealColumn(LAggCols[AC]);
            end;
          end;

          LOpen[L] := LGroup;
        end;

        var LInner := LOpen[LLevels - 1];
        Inc(LInner.Rows);
        for var AC := 0 to LAggCols.Count - 1 do
        begin
          if FColumns[LAggCols[AC]].FooterFunction <> ffCount then
          begin
            AddCellTo(LInner.Totals[AC], LAggCols[AC], LDataRow);
          end;
        end;
      end;

      { 안쪽 그룹은 바깥 그룹보다 늘 뒤에 만들어진다 — 뒤에서부터 합친다. }
      for var I := LGroups.Count - 1 downto 0 do
      begin
        var LGroup := LGroups[I];
        FGroupChildCounts.Add(LGroup.Path, LGroup.Rows);
        if LGroup.Parent <> nil then
        begin
          Inc(LGroup.Parent.Rows, LGroup.Rows);
        end;

        { 경로 × 요약 컬럼마다 보일 글과 내보낼 글 }
        for var AC := 0 to LAggCols.Count - 1 do
        begin
          if LGroup.Parent <> nil then
          begin
            LGroup.Parent.Totals[AC].Merge(LGroup.Totals[AC]);
          end;

          var LFunction := FColumns[LAggCols[AC]].FooterFunction;
          var LText := if LFunction = ffCount then IntToStr(LGroup.Rows)
            else LGroup.Totals[AC].Text(LFunction, TotalFormat(LAggCols[AC]));
          if LText <> '' then
          begin
            var LAggKey := LGroup.Path + #2 + IntToStr(LAggCols[AC]);
            FGroupAggCache.Add(LAggKey, LText);
            FGroupAggPlain.Add(LAggKey, if LFunction = ffCount then LText else LGroup.Totals[AC].Value(LFunction).PlainText);
          end;
        end;
      end;

      { 그룹 푸터(소계) 행은 표시할 요약 컬럼이 있을 때만 생성 }
      FGroupEmitFooters := FShowGroupSummaries and (LAggCols.Count > 0);
    finally
      LAggs.Free;
      LGroups.Free;
      LAggCols.Free;
    end;
  finally
    LGroupCols.Free;
  end;

  FGroupBuildSig := GroupBuildSignature;
  FGroupBuildStamp := FDataStamp;
  EmitGroupDisplayRows;
end;

procedure TCustomGrid.EmitGroupDisplayRows;
var
  LLastVals: TArray<string>;
begin
  { 주의: Clear 는 용량까지 버려 접을 때마다 10만 칸을 다시 늘려 가며 옮기게 된다. 개수만 비운다. }
  FDisplayRows.Count := 0;
  if FDisplayRows.Capacity < FSortMap.Count then
  begin
    FDisplayRows.Capacity := FSortMap.Count;
  end;

  { 데이터 행 레코드는 DataRow 만 다르다 — 루프 밖에서 한 번 초기화해 둔다. }
  var LDataDR := Default(TDisplayRow);
  LDataDR.Kind := drData;
  LDataDR.GroupCol := -1;
  LDataDR.DetailRow := -1;

  { FSortMap 순회하며 디스플레이행 생성(접힘 반영) }
  SetLength(LLastVals, FGroupColumns.Count);
  for var I := 0 to FGroupColumns.Count - 1 do
    LLastVals[I] := #0; // 실제 셀값과 구별되는 초기 더미값

  var LEmitFooters := FGroupEmitFooters;

  { 펼친(접히지 않은) 그룹의 푸터 대기 스택 — 레벨 0..LOpenCount-1 이 열림 prefix }
  var LOpenKeys: TArray<string>;
  var LOpenCols: TArray<Integer>;
  SetLength(LOpenKeys, FGroupColumns.Count);
  SetLength(LOpenCols, FGroupColumns.Count);
  var LOpenCount := 0;

  var LCollapsedAtLevel := -1; // 현재 접힌 그룹 레벨(-1=없음)

  for var RI := 0 to FSortMap.Count - 1 do
  begin
    var LDataRow := FSortMap[RI];

    { 값이 변경된 첫 레벨 탐색 }
    var LChangeFrom := FGroupColumns.Count;
    for var L := 0 to FGroupColumns.Count - 1 do
    begin
      var LVal := GetCell(FGroupColumns[L], LDataRow);
      if LVal <> LLastVals[L] then
      begin
        LChangeFrom := L;
        Break;
      end;
    end;

    { 접힘 레벨보다 상위(낮은 인덱스) 레벨에서 값이 바뀌면 접힘 해제 }
    if (LCollapsedAtLevel >= 0) and (LChangeFrom <= LCollapsedAtLevel) then
      LCollapsedAtLevel := -1;

    { 변경 레벨부터 그룹헤더 행 emit }
    if LChangeFrom < FGroupColumns.Count then
    begin
      { 닫히는 그룹(레벨 >= LChangeFrom)의 푸터를 깊은 레벨부터 emit }
      if LEmitFooters then
      begin
        while LOpenCount > LChangeFrom do
        begin
          Dec(LOpenCount);
          var LFtr: TDisplayRow;
          LFtr.Kind := drGroupFooter;
          LFtr.DataRow := -1;
          LFtr.Level := LOpenCount;
          LFtr.GroupCol := LOpenCols[LOpenCount];
          LFtr.GroupValue := '';
          LFtr.ChildCount := 0;
          LFtr.PathKey := LOpenKeys[LOpenCount];
          FDisplayRows.Add(LFtr);
        end;
      end;

      for var L := LChangeFrom to FGroupColumns.Count - 1 do
      begin
        var LVal := GetCell(FGroupColumns[L], LDataRow);
        LLastVals[L] := LVal;

        if LCollapsedAtLevel >= 0 then
          Continue; // 상위 그룹이 접혀 있으므로 헤더 추가 생략

        { 이 레벨까지의 경로키 빌드 }
        var LPathKey := '';
        for var PL := 0 to L do
        begin
          var LPart := IntToStr(FGroupColumns[PL]) + '=' + LLastVals[PL];
          if PL = 0 then
            LPathKey := LPart
          else
            LPathKey := LPathKey + #1 + LPart;
        end;

        var LHdrRow: TDisplayRow;
        LHdrRow.Kind := drGroupHeader;
        LHdrRow.DataRow := -1;
        LHdrRow.Level := L;
        LHdrRow.GroupCol := FGroupColumns[L];
        LHdrRow.GroupValue := LVal;
        LHdrRow.ChildCount := 0;
        FGroupChildCounts.TryGetValue(LPathKey, LHdrRow.ChildCount);
        LHdrRow.PathKey := LPathKey;
        FDisplayRows.Add(LHdrRow);

        if FCollapsedGroups.ContainsKey(LPathKey) then
        begin
          { 접힌 그룹: 데이터행만 숨기고 헤더+푸터(소계)는 모두 표시.
            자식이 없으므로 푸터를 헤더 직후 즉시 emit. }
          if LEmitFooters then
          begin
            var LCFtr: TDisplayRow;
            LCFtr.Kind := drGroupFooter;
            LCFtr.DataRow := -1;
            LCFtr.Level := L;
            LCFtr.GroupCol := FGroupColumns[L];
            LCFtr.GroupValue := '';
            LCFtr.ChildCount := 0;
            LCFtr.PathKey := LPathKey;
            FDisplayRows.Add(LCFtr);
          end;

          LCollapsedAtLevel := L; // 이 그룹 접힘 — 하위 데이터 skip
          Break;
        end;

        { 펼친 그룹 → 푸터 대기 스택에 push }
        LOpenKeys[L] := LPathKey;
        LOpenCols[L] := FGroupColumns[L];
        LOpenCount := L + 1;
      end;
    end;

    { 데이터행 emit — 접힌 그룹 하위가 아닐 때만 }
    if LCollapsedAtLevel < 0 then
    begin
      LDataDR.DataRow := LDataRow;
      FDisplayRows.Add(LDataDR);

      AppendDetailRows(LDataRow);
    end;
  end;

  { 마지막에 남은 열린 그룹들의 푸터 emit(깊은 레벨부터) }
  if LEmitFooters then
  begin
    while LOpenCount > 0 do
    begin
      Dec(LOpenCount);
      var LFtr: TDisplayRow;
      LFtr.Kind := drGroupFooter;
      LFtr.DataRow := -1;
      LFtr.Level := LOpenCount;
      LFtr.GroupCol := LOpenCols[LOpenCount];
      LFtr.GroupValue := '';
      LFtr.ChildCount := 0;
      LFtr.PathKey := LOpenKeys[LOpenCount];
      FDisplayRows.Add(LFtr);
    end;
  end;
end;

procedure TCustomGrid.ToggleGroupCollapse(const APathKey: string);
begin
  if FCollapsedGroups.ContainsKey(APathKey) then
    FCollapsedGroups.Remove(APathKey)
  else
    FCollapsedGroups.AddOrSetValue(APathKey, True);

  { 주의: 접기/펼치기는 표시 행만 바꾼다 — 매번 RebuildRows 로 전 행을 다시 정렬·집계하면
    10만 행에서 한 번 누를 때 0.6초가 걸린다. 마지막 구성 뒤로 데이터·보기가
    그대로면(스탬프·서명이 같으면) 정렬된 FSortMap 과 집계를 그대로 쓰고 표시 행만 다시 낸다. }
  if IsGrouped and (FGroupBuildSig <> '') and (FGroupBuildStamp = FDataStamp) and
     (FGroupBuildSig = GroupBuildSignature) then
  begin
    DataChanged;
    EmitGroupDisplayRows;
    FGroupBuildStamp := FDataStamp;
  end
  else
  begin
    RebuildRows;
  end;

  var LCount := FDisplayRows.Count;
  if FRow >= LCount then
    FRow := LCount - 1;

  if FRow < 0 then
    FRow := 0;

  if FTopRow >= LCount then
    FTopRow := LCount - 1;

  if FTopRow < 0 then
    FTopRow := 0;

  UpdateScrollBars;
  Invalidate;
end;

procedure TCustomGrid.PaintGroupHeaderRow(ARow, AY: Integer);
begin
  if (ARow < 0) or (ARow >= FDisplayRows.Count) then
    Exit;

  var LGR := FDisplayRows[ARow];
  if LGR.Kind <> drGroupHeader then
    Exit;

  var LD := D2D;
  var LH := Sc96(FDefaultRowHeight);
  var LDR := DataRight;

  LD.FillRect(Rect(0, AY, LDR, AY + LH), FColors.HeaderBg);
  LD.DrawHLine(0, LDR, AY + LH - 1, FColors.HeaderLine);

  var LIndentPx := MulDiv(16, FCurrentPPI, 96);
  var LArrowSize := MulDiv(5, FCurrentPPI, 96);
  var LPad := MulDiv(4, FCurrentPPI, 96);
  var LIndOfs := IndicatorOffset;

  var LArrowCX := LIndOfs + LGR.Level * LIndentPx + LPad + LArrowSize;
  var LCY := AY + LH div 2;

  { 접힘/펼침 표시 — 네모 박스 안에 +/−. 접힘=[+], 펼침=[−] }
  var LBoxHalf := MulDiv(5, FCurrentPPI, 96);
  var LBoxInset := MulDiv(2, FCurrentPPI, 96);
  var LBox := Rect(LArrowCX - LBoxHalf, LCY - LBoxHalf, LArrowCX + LBoxHalf, LCY + LBoxHalf);
  LD.DrawRect(LBox, FColors.HeaderFont, 1.0, 1.0);
  { 가로선(−) 은 항상 }
  LD.DrawLine(LBox.Left + LBoxInset, LCY, LBox.Right - LBoxInset, LCY, FColors.HeaderFont, 1.0, 1.0);
  { 세로선 추가 시 [+] — 접힌 그룹일 때만 }
  if FCollapsedGroups.ContainsKey(LGR.PathKey) then
    LD.DrawLine(LArrowCX, LBox.Top + LBoxInset, LArrowCX, LBox.Bottom - LBoxInset, FColors.HeaderFont, 1.0, 1.0);

  var LTextX := LArrowCX + LBoxHalf + MulDiv(6, FCurrentPPI, 96);
  var LTitle := '';
  if (LGR.GroupCol >= 0) and (LGR.GroupCol < FColumns.Count) then
    LTitle := FColumns[LGR.GroupCol].Title;

  var LText: string;
  if LTitle <> '' then
    LText := LTitle + ': ' + LGR.GroupValue + '  (' + IntToStr(LGR.ChildCount) + ')'
  else
    LText := LGR.GroupValue + '  (' + IntToStr(LGR.ChildCount) + ')';

  { 그룹 헤더는 제목+개수만 표시. 집계 요약은 항상 그룹 푸터(소계) 행에서 렌더한다
    (접힌 그룹도 헤더+푸터를 모두 표시). }
  LD.DrawTextRect(Rect(LTextX, AY, LDR - LPad, AY + LH), LText, taLeftJustify, FColors.HeaderFont);
end;

procedure TCustomGrid.PaintGroupFooterRow(ARow, AY: Integer);
begin
  if (ARow < 0) or (ARow >= FDisplayRows.Count) then
    Exit;

  var LGR := FDisplayRows[ARow];
  if LGR.Kind <> drGroupFooter then
    Exit;

  var LD := D2D;
  var LH := Sc96(FDefaultRowHeight);
  var LDR := DataRight;
  var LIndentPx := MulDiv(16, FCurrentPPI, 96);
  var LIndOfs := IndicatorOffset;
  var LPad := MulDiv(4, FCurrentPPI, 96);

  { 그룹 푸터 밴드 — 전체 푸터와 동일 톤(HeaderBg) }
  LD.FillRect(Rect(0, AY, LDR, AY + LH), FColors.HeaderBg);
  LD.DrawHLine(0, LDR, AY + LH - 1, FColors.HeaderLine);

  { 좌측에 소계 라벨(그룹 깊이만큼 들여쓰기) }
  var LLabelX := LIndOfs + (LGR.Level + 1) * LIndentPx + LPad;
  LD.DrawTextRect(Rect(LLabelX, AY, LDR - LPad, AY + LH), SLangDef('grid.group.subtotal', '소계'), taLeftJustify, FColors.NavBarText, 0.75);

  { 각 요약 컬럼 위치에 우측정렬로 집계값 렌더 }
  PaintGroupSummaryCells(LGR.PathKey, AY);
end;

procedure TCustomGrid.PaintGroupSummaryCells(const APathKey: string; AY: Integer);

  procedure PaintOne(ACol, AX, AWidth, AY, AHeight, APad: Integer);
  begin
    var LSummary: string;
    if FGroupAggCache.TryGetValue(APathKey + #2 + IntToStr(ACol), LSummary) then
    begin
      PaintFooterBox(AX, AWidth, AY, AY + AHeight - 1);
      D2D.DrawTextRect(Rect(AX + APad, AY, AX + AWidth - APad, AY + AHeight),
        LSummary, taRightJustify, FColors.HeaderFont);
    end;
  end;

begin
  var LD := D2D;
  var LH := Sc96(FDefaultRowHeight);
  var LDR := DataRight;
  var LIndOfs := IndicatorOffset;
  var LPad := MulDiv(4, FCurrentPPI, 96);
  var LScrollAreaLeft := LIndOfs + FixedColsWidth;
  var LScrollAreaRight := LDR - FixedColsRightWidth;
  var LSlots := CellSlots;

  { 비고정 컬럼 — 가로 스크롤 오프셋 반영, 스크롤 영역 클리핑 }
  LD.PushClip(Rect(LScrollAreaLeft, AY, LScrollAreaRight, AY + LH));
  for var S := 0 to High(LSlots) do
  begin
    if LSlots[S].Fixed <> gfkNone then
      Continue;

    var LCX := LIndOfs - FScrollLeft + LSlots[S].X;
    if (LCX + LSlots[S].Width > LScrollAreaLeft) and (LCX < LScrollAreaRight) then
    begin
      PaintOne(LSlots[S].Col, LCX, LSlots[S].Width, AY, LH, LPad);
    end;
  end;
  LD.PopClip;

  { 좌측 고정 컬럼 }
  if HasFixedSlots(gfkLeft) then
  begin
    LD.PushClip(Rect(LIndOfs, AY, LScrollAreaLeft, AY + LH));
    for var S := 0 to High(LSlots) do
    begin
      if LSlots[S].Fixed = gfkLeft then
      begin
        PaintOne(LSlots[S].Col, LIndOfs + LSlots[S].X, LSlots[S].Width, AY, LH, LPad);
      end;
    end;
    LD.PopClip;
  end;

  { 우측 고정 컬럼 }
  if HasFixedSlots(gfkRight) then
  begin
    LD.PushClip(Rect(LScrollAreaRight, AY, LDR, AY + LH));
    for var S := 0 to High(LSlots) do
    begin
      if LSlots[S].Fixed = gfkRight then
      begin
        PaintOne(LSlots[S].Col, LScrollAreaRight + LSlots[S].X, LSlots[S].Width, AY, LH, LPad);
      end;
    end;
    LD.PopClip;
  end;
end;

procedure TCustomGrid.PaintStickyGroupHeaders;
begin
  if not (FStickyGroupHeaders and IsGrouped) then
    Exit;

  if (FGroupColumns.Count = 0) or (FDisplayRows.Count = 0) then
    Exit;

  var LTop := FTopRow;
  if (LTop <= 0) or (LTop >= FDisplayRows.Count) then
    Exit;

  { 최상단 가시 행의 레벨별 그룹 값 추출 }
  var LValues: TArray<string>;
  SetLength(LValues, FGroupColumns.Count);

  var LFirst := FDisplayRows[LTop];
  if LFirst.Kind = drData then
  begin
    for var L := 0 to FGroupColumns.Count - 1 do
      LValues[L] := GetCell(FGroupColumns[L], LFirst.DataRow);
  end
  else
  begin
    { 그룹헤더/푸터: PathKey(col=val#1col=val...) 파싱 — 상위 레벨만 알 수 있음 }
    var LParts := LFirst.PathKey.Split([#1]);
    for var L := 0 to FGroupColumns.Count - 1 do
    begin
      if L < Length(LParts) then
      begin
        var LEq := Pos('=', LParts[L]);
        if LEq > 0 then
          LValues[L] := Copy(LParts[L], LEq + 1, MaxInt)
        else
          LValues[L] := #1;   // 매칭 불가 표시
      end
      else
        LValues[L] := #1;     // 이 레벨 정보 없음(헤더가 더 상위)
    end;
  end;

  { 레벨별 governing 헤더를 <b>먼저 모은다</b> — 그려 가면서 정하면 shove(밀어올리기)
    계산에 필요한 스택 전체 높이를 알 수 없다. }
  var LH := Sc96(FDefaultRowHeight);
  var LPinned: TArray<Integer>;

  for var L := 0 to FGroupColumns.Count - 1 do
  begin
    if LValues[L] = #1 then
      Break;   // 더 깊은 레벨 정보 없음

    { 이 레벨까지의 경로키(빌드와 동일 포맷) }
    var LKey := '';
    for var PL := 0 to L do
    begin
      var LPart := IntToStr(FGroupColumns[PL]) + '=' + LValues[PL];
      if PL = 0 then
        LKey := LPart
      else
        LKey := LKey + #1 + LPart;
    end;

    { LKey 헤더를 FTopRow 이하에서 역방향 검색 }
    var LHdrIdx := -1;
    for var I := LTop downto 0 do
    begin
      if (FDisplayRows[I].Kind = drGroupHeader) and (FDisplayRows[I].PathKey = LKey) then
      begin
        LHdrIdx := I;
        Break;
      end;
    end;

    { 헤더가 없거나(접힘 등) 이미 최상단이면 고정 불필요 }
    if (LHdrIdx < 0) or (LHdrIdx = LTop) then
      Continue;

    LPinned := LPinned + [LHdrIdx];
  end;

  if Length(LPinned) = 0 then
    Exit;

  { 주의: shove — 다음 그룹 헤더가 올라오면 고정 스택을 <b>위로 밀어낸다</b>.
    없으면 새 그룹이 시작됐는데도 이전 그룹 헤더가 화면 상단에 남아, 스크롤 중
    "지금 보고 있는 것이 어느 그룹인지"가 한 행 분량만큼 어긋난다. }
  var LStackBottom := ContentTop + Length(LPinned) * LH;
  var LShove := 0;
  var LY := ContentTop;

  for var I := LTop to FDisplayRows.Count - 1 do
  begin
    { 자기 자신(최상단 행)은 밀어내는 주체가 아니다 — 이미 고정 목록이 대표한다. }
    if (I > LTop) and (FDisplayRows[I].Kind = drGroupHeader) then
    begin
      if LY < LStackBottom then
      begin
        LShove := LY - LStackBottom;   // 음수 = 위로
      end;

      Break;
    end;

    LY := LY + GetActualRowHeight(I);

    { 스택 바닥을 지났으면 더 볼 필요가 없다 — 밀어낼 헤더는 이미 지나갔다. }
    if LY >= LStackBottom then
      Break;
  end;

  { 밀린 스택은 헤더 영역을 침범하므로 데이터 영역으로 잘라 낸다. }
  var LClipped := LShove < 0;
  if LClipped then
    D2D.PushClip(Rect(0, ContentTop, DataRight, DataBottom));

  try
    var LPinY := ContentTop + LShove;
    for var I := 0 to High(LPinned) do
    begin
      PaintGroupHeaderRow(LPinned[I], LPinY);
      LPinY := LPinY + LH;
    end;
  finally
    if LClipped then
      D2D.PopClip;
  end;
end;

function TCustomGrid.GroupMarkerHintAt(AY: Integer): string;
begin
  Result := '';
  if not (FShowGroupMarkers and IsGrouped) then
    Exit;

  var LRowCount := GetRowCount;
  if LRowCount <= 0 then
    Exit;

  var LVScrollY := ContentTop;
  var LVScrollH := DataBottom - ContentTop;
  if LVScrollH <= 0 then
    Exit;

  { 마우스 Y 에서 가장 가까운 레벨0 그룹 헤더 마커(허용 오차 내) 탐색 }
  var LTol := MulDiv(5, FCurrentPPI, 96);
  var LBestIdx := -1;
  var LBestDist := LTol + 1;
  for var DRi := 0 to FDisplayRows.Count - 1 do
  begin
    if (FDisplayRows[DRi].Kind = drGroupHeader) and (FDisplayRows[DRi].Level = 0) then
    begin
      var LMkY := LVScrollY + MulDiv(LVScrollH, DRi, LRowCount);
      var LDist := Abs(AY - LMkY);
      if (LDist <= LTol) and (LDist < LBestDist) then
      begin
        LBestDist := LDist;
        LBestIdx := DRi;
      end;
    end;
  end;

  if LBestIdx < 0 then
    Exit;

  var LGR := FDisplayRows[LBestIdx];
  var LTitle := '';
  if (LGR.GroupCol >= 0) and (LGR.GroupCol < FColumns.Count) then
    LTitle := FColumns[LGR.GroupCol].Title;

  if LTitle <> '' then
    Result := LTitle + ': ' + LGR.GroupValue + '  (' + IntToStr(LGR.ChildCount) + ')'
  else
    Result := LGR.GroupValue + '  (' + IntToStr(LGR.ChildCount) + ')';
end;

function TCustomGrid.TakesGridCommands: Boolean;
begin
  Result := True;
end;

function TCustomGrid.CanGroup: Boolean;
begin
  { 가상 모드는 행을 그리드가 소유하지 않는다 — 묶을 대상이 없다. }
  Result := FDataMode = gdmInternal;
end;

procedure TCustomGrid.GroupByColumn(AColIndex: Integer);
begin
  if not CanGroup then
    Exit;

  if (AColIndex < 0) or (AColIndex >= FColumns.Count) then
    Exit;

  { 그룹화 불가 컬럼은 무시 }
  if not FColumns[AColIndex].CanGroup then
    Exit;

  if FGroupColumns.Contains(AColIndex) then
    Exit;

  FGroupColumns.Add(AColIndex);
  RebuildRows;
  UpdateScrollBars;
  Invalidate;
end;

procedure TCustomGrid.UngroupColumn(AColIndex: Integer);
begin
  if FGroupColumns.Remove(AColIndex) < 0 then
    Exit;

  FCollapsedGroups.Clear;
  { 주의: 그룹은 행 순서(정렬 맵)를 그룹 기준으로 다시 짜 놓는다. 풀 때 되돌리지 않으면 정렬 키가 없는데도
    화면 순서가 저장 순서와 달라, 「화면 순서 = 저장 순서」를 믿는 코드가 다른 행을 다룬다. DoSort 가 정렬 키대로
    맵을 다시 만들고 표시 행까지 다시 짠다. }
  DoSort;
  UpdateScrollBars;
  Invalidate;
end;

procedure TCustomGrid.ClearGrouping;
begin
  if FGroupColumns.Count = 0 then
    Exit;

  FGroupColumns.Clear;
  FCollapsedGroups.Clear;
  FDisplayRows.Clear;
  // 정렬 맵을 정렬 키대로 되돌리고, 표시 행(디테일을 쓰는 그리드)도 다시 짠다 — UngroupColumn 의 주의 참조.
  DoSort;

  var LNewRC := GetRowCount;
  if FRow >= LNewRC then
    FRow := Max(0, LNewRC - 1);
  if FTopRow >= LNewRC then
    FTopRow := Max(0, LNewRC - 1);

  UpdateScrollBars;
  Invalidate;
end;

procedure TCustomGrid.ExpandAllGroups;
begin
  if not IsGrouped then
    Exit;

  FCollapsedGroups.Clear;
  RebuildRows;
  UpdateScrollBars;
  Invalidate;
end;

procedure TCustomGrid.CollapseAllGroups;
begin
  if not IsGrouped then
    Exit;

  { 현재 최상위(Level=0) 그룹헤더 경로키만 수집하여 접힘 등록 }
  FCollapsedGroups.Clear;
  for var I := 0 to FDisplayRows.Count - 1 do
  begin
    var LDR := FDisplayRows[I];
    if (LDR.Kind = drGroupHeader) and (LDR.Level = 0) then
      FCollapsedGroups.AddOrSetValue(LDR.PathKey, True);
  end;

  RebuildRows;

  var LCnt := GetRowCount;
  if FRow >= LCnt then
    FRow := Max(0, LCnt - 1);
  if FTopRow >= LCnt then
    FTopRow := Max(0, LCnt - 1);

  UpdateScrollBars;
  Invalidate;
end;

{$ENDREGION}

{$REGION 'TGrid'}
function TGrid.UIARole: TUIARole;
begin
  Result := urDataGrid;
end;

function TGrid.UIAName: string;
begin
  Result := Hint;
  if Result = '' then
  begin
    Result := Name;
  end;
end;

function TGrid.UIAValue: string;
begin
  // 그리드 자체는 단일 Value 를 갖지 않는다.
  Result := '';
end;

function TGrid.UIAPatterns: TUIAPatterns;
begin
  // upScroll: IAccessibleScroll 구현과 짝 — 프로바이더가 둘 다 있을 때만 Scroll 패턴을 부착한다.
  // upSelection: 셀이 SelectionItem 을 광고하므로 컨테이너(루트)도 Selection 을 광고해야 정합이 맞다
  // (미광고 시 클라이언트가 "선택된 셀 열거"를 아예 못 했다).
  Result := [upGrid, upScroll, upSelection];
end;

function TGrid.UIAEnabled: Boolean;
begin
  Result := Enabled;
end;

procedure TGrid.UIAInvoke;
begin
  // 그리드 루트는 Invoke 대상 아님(no-op).
end;

function TGrid.UIAToggleState: TUIAToggle;
begin
  Result := utOff;
end;

procedure TGrid.UIAToggle;
begin
  // no-op.
end;

function TGrid.UIAReadOnly: Boolean;
begin
  Result := True;
end;

procedure TGrid.UIASetValue(const AValue: string);
begin
  // no-op.
end;

function TGrid.UIASelectedElements: TUIAElements;
begin
  { 주의: UIAElements 는 가시 행 범위만 담는다(전체 데이터셋 순회 금지). 선택이 스크롤 밖이면
    GetSelection 이 "선택 없음"으로 읽히므로, 여기서는 선택 목록에서 직접 만든다.
    담는 것이 선택된 셀뿐이라 전체 순회보다 훨씬 싸다. }
  Result := nil;

  var LColCount := FColumns.Count;
  if LColCount <= 0 then
  begin
    Exit;
  end;

  var LRowCount := GetRowCount;
  var LList := TList<TUIAElement>.Create;
  try
    if FSelectionMode <> smRow then
    begin
      { 셀 모드 — 선택 셀 좌표 스냅샷 그대로. }
      for var LCoord in GetSelectedCellsSnapshot do
      begin
        if (LCoord.Row < 0) or (LCoord.Row >= LRowCount) then
        begin
          Continue;
        end;

        if (LCoord.Col < 0) or (LCoord.Col >= LColCount) or (not FColumns[LCoord.Col].Visible) then
        begin
          Continue;
        end;

        LList.Add(BuildCellElement(LCoord.Col, LCoord.Row, True));
      end;
    end
    else
    begin
      { 행 모드 — 선택 행의 보이는 컬럼 전부가 선택 셀이다(화면 규칙과 동일). }
      for var I := 0 to SelectedRowCount - 1 do
      begin
        var LRow := SelectedRow[I];
        if (LRow < 0) or (LRow >= LRowCount) then
        begin
          Continue;
        end;

        for var LCol := 0 to LColCount - 1 do
        begin
          if not FColumns[LCol].Visible then
          begin
            Continue;
          end;

          LList.Add(BuildCellElement(LCol, LRow, True));
        end;
      end;
    end;

    Result := LList.ToArray;
  finally
    LList.Free;
  end;
end;

function TGrid.BuildCellElement(ACol, AVisualRow: Integer;
  ASelected: Boolean): TUIAElement;
begin
  { 주의: 셀 요소 구성은 여기 한 곳 — UIAElements(가시 범위)와 UIASelectedElements(스크롤 밖
    선택 포함)가 같은 모양을 내야 한다. 두 벌이면 한쪽만 고쳐져 자동화가 보는 셀과
    화면이 갈라진다. Selected 만 호출자가 정한다(가시 루프는 미리 만든 집합을,
    선택 목록은 항상 True 를 넘긴다). }
  var LDataRow := VisualToDataRow(AVisualRow);
  var LColCount := FColumns.Count;
  var LCol := ACol;
  var LVisualRow := AVisualRow;

  var LText := Cells[LCol, LDataRow];
  if LText = NullMarker then
  begin
    LText := '';
  end;

  // 셀 사각형(client) → 스크린 좌표로 변환.
  var LClientRect := CellRect(LCol, LVisualRow);
  var LTopLeft := ClientToScreen(LClientRect.TopLeft);
  var LBotRight := ClientToScreen(LClientRect.BottomRight);

  Result := Default(TUIAElement);
  Result.Id := LVisualRow * LColCount + LCol;
  Result.Role := urCell;

  var LTitle := FColumns[LCol].Title;
  if LTitle <> '' then
  begin
    Result.Name := LTitle + ': ' + LText;
  end
  else
  begin
    Result.Name := LText;
  end;

  Result.Value := LText;
  Result.Bounds := TRect.Create(LTopLeft.X, LTopLeft.Y, LBotRight.X, LBotRight.Y);
  // upValue 포함: 프래그먼트 ValuePattern 광고가 Patterns 조건부로 일반화되어도 셀 값 노출을 유지한다(무회귀).
  Result.Patterns := [upGridItem, upSelectionItem, upValue];
  Result.Row := LVisualRow;
  Result.Col := LCol;
  { 셀 AutomationId — <그리드 이름>.r<보이는 행>.<열 키>. UI 자동화가 「행 n 의 처방번호」로 바로 찾는다.
    행은 GetItem(row, col) 과 같은 보이는(visual) 행이다(정렬·묶음 뒤의 화면 순서). }
  Result.AutomationId := Format('%s.r%d.%s', [UIAGridKey, LVisualRow, UIAColumnKey(LCol)]);
  // 셀 편집 가능 여부(ValuePattern.SetValue / IsReadOnly 의 근거). 주의: TUIAElement.Editable 은
  // 제로필 False(=읽기전용)가 안전값이므로, 편집 가능한 셀에만 명시적으로 True 를 설정한다.
  Result.Editable := UIACellEditable(LVisualRow, LCol);

  // 체크박스 컬럼은 Toggle 패턴 + 실제 체크 상태를 노출한다(UIA 로 체크 토글 가능).
  if GetEffectiveEditorKind(LCol) = ekCheckBox then
  begin
    Result.Patterns := Result.Patterns + [upToggle];
    { 주의: <b>여기가 좁았다</b> — <c>'YES'</c> 를 빠뜨려 <b>UIA 가 체크된 셀을 꺼짐으로
      보고</b>했다(스크린리더가 "선택 안 됨" 이라고 읽는다). 판정은
      <see cref="GridIsChecked"/> 하나로 한다. }
    Result.Checked := GridIsChecked(LText);
  end;
  // 그리드 셀은 계층 트리의 최상위(플랫) 요소 — 프래그먼트 계층 Navigate 가 형제 인접·잎으로
  // 동작하도록 ParentId=-1 로 명시(Default 는 0 이므로 반드시 설정). 트리 파생(TTreeList)은
  // override 에서 트리 메타를 보강한다.
  Result.ParentId := -1;
  // 그리드 셀은 트리 계층 미해당 → Level=-1(Default 는 0 이므로 반드시 설정, UIA Level 오노출 방지).
  // 트리 파생(TTreeList)은 override 에서 실제 노드 Level 로 덮어쓴다.
  Result.Level := -1;
  // 그리드 셀은 항상 활성으로 노출.
  Result.Enabled := True;
  // 키보드 포커스 = 그리드가 포커스를 가졌고 이 셀이 현재 셀일 때(HasKeyboardFocus).
  Result.Focused := Focused and (FCol = LCol) and (FRow = LVisualRow);

  Result.Selected := ASelected;
end;

function TGrid.UIAElements: TUIAElements;
var
  LList: TList<TUIAElement>;
  LSelCellKeys: TDictionary<Int64, Byte>;
  LSelRowSet: TDictionary<Integer, Byte>;
  LColCount: Integer;
  LRowCount: Integer;
  LFirst: Integer;
  LLast: Integer;
begin
  // 프로바이더가 메인 스레드에서 호출한다(VCL 접근 안전). 값복사 스냅샷을 반환한다.
  Result := nil;
  LColCount := FColumns.Count;
  if LColCount <= 0 then
  begin
    Exit;
  end;

  // 행이 0개여도 헤더 요소는 방출한다(컬럼명 확인·정렬은 빈 그리드에서도 가능해야 한다).
  LRowCount := GetRowCount;
  if LRowCount < 0 then
  begin
    LRowCount := 0;
  end;

  { 주의: 요소가 적으면 <b>전부</b> 낸다 — 스크롤 밖 행을 빼면 "세 번째 행을 고르라"가
    스크롤 위치에 따라 갈리고, 선택 통지도 반쪽이 된다.
    주의: 그리드는 <b>셀 단위</b>라 요소 수가 행×열이다 — 행 수로 재면 열이 많을 때
    한계를 훌쩍 넘는다. 곱으로 잰다. 대용량 그리드는 종전대로 가시 행만 순회한다
    (전체 데이터셋 순회 금지 — 성능). }
  if UIAEmitAll(LRowCount * LColCount) then
  begin
    LFirst := 0;
    LLast := LRowCount;
  end
  else
  begin
    LFirst := FTopRow;
    if LFirst < 0 then
    begin
      LFirst := 0;
    end;

    LLast := FTopRow + FVisibleRowCount;
    if LLast > LRowCount then
    begin
      LLast := LRowCount;
    end;
  end;

  LList := TList<TUIAElement>.Create;
  LSelCellKeys := TDictionary<Int64, Byte>.Create;
  LSelRowSet := TDictionary<Integer, Byte>.Create;
  try
    // ---- 헤더(컨테이너 1개 + 컬럼별 헤더 아이템) ----
    // 주의: 계층 규약: 헤더 컨테이너는 셀과 마찬가지로 ParentId=-1(루트 직속)이고, 헤더 아이템만
    // ParentId=헤더컨테이너Id 를 갖는다. 셀의 ParentId=-1 플랫 규약은 그대로라 IGridProvider.GetItem·
    // 셀 프래그먼트 조회·형제 탐색이 전혀 바뀌지 않는다. 헤더 요소는 Row=-1/Col=-1(컨테이너) 로 두어
    // GetItem(row>=0, col>=0) 의 선형 탐색에 절대 걸리지 않는다.
    if FShowHeader then
    begin
      var LHeadTop := GetExtraTopHeight;
      var LHeadBot := LHeadTop + HeaderTotalHeight;

      var LHdrTL := ClientToScreen(Point(IndicatorOffset, LHeadTop));
      var LHdrBR := ClientToScreen(Point(DataRight, LHeadBot));

      var LHeader := Default(TUIAElement);
      LHeader.Id := UIA_HEADER_BASE_ID;
      LHeader.Role := urHeader;
      LHeader.Bounds := TRect.Create(LHdrTL.X, LHdrTL.Y, LHdrBR.X, LHdrBR.Y);
      LHeader.Patterns := [];
      LHeader.Row := -1;
      LHeader.Col := -1;
      LHeader.Level := -1;
      LHeader.ParentId := -1;
      LHeader.Enabled := True;
      LList.Add(LHeader);

      for var LCol := 0 to LColCount - 1 do
      begin
        if not FColumns[LCol].Visible then
        begin
          Continue;
        end;

        var LColX := IndicatorOffset + ColLeft(LCol);
        if not IsFixedCol(LCol) then
        begin
          LColX := LColX - FScrollLeft;
        end;

        var LItemTL := ClientToScreen(Point(LColX, LHeadTop));
        var LItemBR := ClientToScreen(Point(LColX + Sc96(FColumns[LCol].Width), LHeadBot));

        var LItem := Default(TUIAElement);
        LItem.Id := UIA_HEADER_ITEM_BASE_ID + LCol;
        LItem.Role := urHeaderItem;

        var LCaption := FColumns[LCol].Title;
        if LCaption = '' then
        begin
          LCaption := FColumns[LCol].DataField;
        end;

        LItem.Name := LCaption;
        LItem.Value := LCaption;
        LItem.Bounds := TRect.Create(LItemTL.X, LItemTL.Y, LItemBR.X, LItemBR.Y);
        // Invoke = 정렬 토글(헤더 클릭과 동일). 정렬 불가 컬럼도 요소로는 노출하되 Invoke 는 no-op 이 된다.
        LItem.Patterns := [upInvoke];
        LItem.Row := -1;
        LItem.Col := LCol;
        LItem.AutomationId := Format('%s.header.%s', [UIAGridKey, UIAColumnKey(LCol)]);
        LItem.Level := -1;
        LItem.ParentId := UIA_HEADER_BASE_ID;
        LItem.Enabled := True;
        LList.Add(LItem);
      end;
    end;

    // 선택 상태를 사전 구축(셀 모드=셀 좌표 집합, 행 모드=행 집합). 모두 visual 좌표 기준.
    if FSelectionMode <> smRow then
    begin
      for var LCoord in GetSelectedCellsSnapshot do
      begin
        LSelCellKeys.AddOrSetValue(LCoord.ToKey, 0);
      end;
    end
    else
    begin
      for var I := 0 to SelectedRowCount - 1 do
      begin
        LSelRowSet.AddOrSetValue(SelectedRow[I], 0);
      end;
    end;

    for var LVisualRow := LFirst to LLast - 1 do
    begin
      { 데이터 행으로 바꾸지 않는다 — 선택 판정도 BuildCellElement 도 visual 좌표를
        쓴다(위 주석 참조). }
      for var LCol := 0 to LColCount - 1 do
      begin
        if not FColumns[LCol].Visible then
        begin
          Continue;
        end;

        var LCellSelected: Boolean;
        if FSelectionMode <> smRow then
        begin
          LCellSelected := ((FCol = LCol) and (FRow = LVisualRow)) or
            LSelCellKeys.ContainsKey(TCellCoord.Create(LCol, LVisualRow).ToKey);
        end
        else
        begin
          LCellSelected := (FRow = LVisualRow) or LSelRowSet.ContainsKey(LVisualRow);
        end;

        LList.Add(BuildCellElement(LCol, LVisualRow, LCellSelected));
      end;
    end;

    Result := LList.ToArray;
  finally
    LSelRowSet.Free;
    LSelCellKeys.Free;
    LList.Free;
  end;
end;

procedure TGrid.UIAElementInvoke(const AId: Integer);
var
  LHeaderCol: Integer;
begin
  // 컬럼 헤더 아이템 Invoke = 헤더 클릭(정렬 토글).
  if UIADecodeHeaderId(AId, LHeaderCol) then
  begin
    UIAHeaderSort(LHeaderCol);
    Exit;
  end;

  // 셀 활성화(옵션) — 선택으로 위임.
  UIAElementSelect(AId);
end;

function TGrid.UIAGridKey: string;
begin
  Result := Name;
  if Result = '' then
    Result := 'grid';
end;

function TGrid.UIAColumnKey(ACol: Integer): string;
begin
  { 데이터 필드 이름이 열 이름표다(캡션은 언어·표시가 바뀐다). 없으면 열 순번. }
  Result := FColumns[ACol].DataField;
  if Result = '' then
    Result := 'c' + IntToStr(ACol);
end;

function TGrid.UIADecodeHeaderId(const AId: Integer; out ACol: Integer): Boolean;
begin
  ACol := -1;
  Result := False;

  if AId < UIA_HEADER_ITEM_BASE_ID then
  begin
    Exit;
  end;

  var LCol := AId - UIA_HEADER_ITEM_BASE_ID;
  if (LCol < 0) or (LCol >= FColumns.Count) then
  begin
    Exit;
  end;

  ACol := LCol;
  Result := True;
end;

procedure TGrid.UIAHeaderSort(const ACol: Integer);
begin
  if not (goSorting in FOptions) then
  begin
    Exit;
  end;

  if (ACol < 0) or (ACol >= FColumns.Count) then
  begin
    Exit;
  end;

  if not FColumns[ACol].Sortable then
  begin
    Exit;
  end;

  // 정렬 순환(없음→오름차순→내림차순→없음). SortByColumn 이 다른 컬럼의 정렬 키·뷰 선택을 정리한다.
  case FColumns[ACol].SortOrder of
    soNone:
      SortByColumn(ACol, soAscending);
    soAscending:
      SortByColumn(ACol, soDescending);
  else
    SortByColumn(ACol, soNone);
  end;

  if Assigned(FOnHeaderClick) then
  begin
    FOnHeaderClick(Self, ACol);
  end;
end;

function TGrid.UIACanSelectMultiple: Boolean;
begin
  Result := goMultiSelect in FOptions;
end;

function TGrid.UIAElementAddToSelection(const AId: Integer): Boolean;
var
  LRow: Integer;
  LCol: Integer;
begin
  Result := False;

  if not UIADecodeId(AId, LRow, LCol) then
  begin
    Exit;
  end;

  // 다중 선택이 꺼져 있으면 "추가"는 불가 — 조용히 단일 선택으로 격하하지 않고 실패를 보고한다
  // (프로바이더가 UIA_E_INVALIDOPERATION 으로 매핑).
  if not (goMultiSelect in FOptions) then
  begin
    Exit;
  end;

  if FSelectionMode = smRow then
  begin
    if not FSelectedRows.Contains(LRow) then
    begin
      FSelectedRows.Add(LRow);
    end;
  end
  else
  begin
    FSelection.AddRange(TGridRange.Cell(LCol, LRow));
  end;

  Invalidate;
  Result := True;
end;

function TGrid.UIAElementRemoveFromSelection(const AId: Integer): Boolean;
var
  LRow: Integer;
  LCol: Integer;
begin
  Result := False;

  if not UIADecodeId(AId, LRow, LCol) then
  begin
    Exit;
  end;

  if FSelectionMode = smRow then
  begin
    FSelectedRows.Remove(LRow);
    // 현재 행/셀은 선택 집합과 무관하게 항상 Selected 로 보고된다(UIAElements 규약) — 해제할 수 없으므로
    // 정직하게 실패를 보고한다(거짓 성공 금지).
    Result := FRow <> LRow;
  end
  else
  begin
    FSelection.RemoveRange(TGridRange.Cell(LCol, LRow));
    Result := (FRow <> LRow) or (FCol <> LCol);
  end;

  Invalidate;
end;

procedure TGrid.UIAElementSetFocus(const AId: Integer);
var
  LHeaderCol: Integer;
begin
  if CanFocus then
  begin
    SetFocus;
  end;

  // 헤더 아이템은 현재 셀 개념이 없다 — 컨트롤 포커스만 준다.
  if UIADecodeHeaderId(AId, LHeaderCol) then
  begin
    Exit;
  end;

  // 셀 포커스 = 현재 셀 이동(키보드 포커스는 그리드 컨트롤이 보유).
  // 주의: 선택 집합은 건드리지 않는다 — UIA 클라이언트는 SelectionItem 패턴 조작(Select/AddToSelection)
  //  직전에 항상 대상 요소에 SetFocus 를 먼저 건다. 여기서 선택을 갈아엎으면 AddToSelection 이
  //  누적되지 못하고 매번 단일 선택으로 무너진다.
  UIAMoveCurrentCell(AId);
end;

procedure TGrid.UIAMoveCurrentCell(const AId: Integer);
var
  LColCount: Integer;
  LRow: Integer;
  LCol: Integer;
begin
  LColCount := FColumns.Count;
  if LColCount <= 0 then
  begin
    Exit;
  end;

  // Id → (visual)Row/Col 역산.
  LRow := AId div LColCount;
  LCol := AId mod LColCount;

  if (LCol < 0) or (LCol >= FColumns.Count) then
  begin
    Exit;
  end;

  if (LRow < 0) or (LRow >= GetRowCount) then
  begin
    Exit;
  end;

  // 현재 셀 이동. SetCol/SetRow 가 스크롤·재그리기·이벤트를 처리한다.
  Col := LCol;
  Row := LRow;
end;

procedure TGrid.UIAElementSelect(const AId: Integer);
var
  LColCount: Integer;
  LRow: Integer;
  LCol: Integer;
begin
  LColCount := FColumns.Count;
  if LColCount <= 0 then
  begin
    Exit;
  end;

  LRow := AId div LColCount;
  LCol := AId mod LColCount;

  if (LCol < 0) or (LCol >= FColumns.Count) then
  begin
    Exit;
  end;

  if (LRow < 0) or (LRow >= GetRowCount) then
  begin
    Exit;
  end;

  // 현재 셀 이동 + UIA Select 계약(= 나머지 선택을 모두 해제하고 이 요소만 선택)을 선택 집합에도
  // 반영한다. 현재 셀만 옮기고 집합을 비워두면, 이후 SetFocus 로 현재 셀이 다른 곳으로 옮겨질 때
  // 앞서 Select 한 셀이 선택 목록에서 조용히 사라진다(GetSelection 이 항상 1개만 보고).
  UIAMoveCurrentCell(AId);

  if FSelectionMode = smRow then
  begin
    // SetRow 가 이미 FSelectedRows 를 [현재 행] 하나로 재설정한다.
    Exit;
  end;

  FSelection.SelectRange(TGridRange.Cell(LCol, LRow));
  Invalidate;
end;

procedure TGrid.UIAElementExpand(const AId: Integer; AExpand: Boolean);
begin
  // 그리드 셀은 확장/축소 개념 없음(no-op). 트리 계열 하위에서 override.
end;

function TGrid.UIASelected: Boolean;
begin
  // 그리드 루트는 선택 항목형 컨트롤 아님.
  Result := False;
end;

procedure TGrid.UIASelectSelf;
begin
  // 선택 항목형 컨트롤 아님(no-op).
end;

procedure TGrid.UIAElementToggle(const AId: Integer);
var
  LRow: Integer;
  LCol: Integer;
begin
  if not UIADecodeId(AId, LRow, LCol) then
  begin
    Exit;
  end;

  // 체크박스 컬럼만 토글 대상(그 외 셀은 upToggle 미광고).
  if GetEffectiveEditorKind(LCol) <> ekCheckBox then
  begin
    Exit;
  end;

  // ToggleBoolean 은 현재 셀(FCol/FRow)을 대상으로 하므로 먼저 셀을 이동한다(CanEdit 도 현재 셀 기준).
  Col := LCol;
  Row := LRow;

  if (FCol <> LCol) or (FRow <> LRow) then
  begin
    Exit;
  end;

  // ToggleBoolean 의 300ms 디바운스는 더블클릭 2회 토글 방지용이다 — UIA 는 사용자 더블클릭이
  // 아니므로, 연속 토글이 조용히 무시되지 않도록 디바운스를 해제하고 정식 경로를 호출한다.
  FLastToggleTick := 0;
  ToggleBoolean;
end;

function TGrid.UIADecodeId(const AId: Integer; out ARow, ACol: Integer): Boolean;
begin
  ARow := -1;
  ACol := -1;
  Result := False;

  var LColCount := FColumns.Count;
  if (LColCount <= 0) or (AId < 0) then
  begin
    Exit;
  end;

  // 헤더 요소 Id 대역은 셀이 아니다(UIADecodeHeaderId 담당).
  if AId >= UIA_HEADER_BASE_ID then
  begin
    Exit;
  end;

  // Id 인코딩: 가시행 * 컬럼수 + 컬럼(UIAElements 와 동일).
  ARow := AId div LColCount;
  ACol := AId mod LColCount;

  if (ARow < 0) or (ARow >= GetRowCount) then
  begin
    Exit;
  end;

  Result := True;
end;

function TGrid.UIACellEditable(const ARow, ACol: Integer): Boolean;
begin
  Result := False;

  if goReadOnly in FOptions then
  begin
    Exit;
  end;

  if (ACol < 0) or (ACol >= FColumns.Count) then
  begin
    Exit;
  end;

  if FColumns[ACol].ReadOnly then
  begin
    Exit;
  end;

  if FColumns[ACol].ColumnType = ctBlob then
  begin
    Exit;
  end;

  if (ARow < 0) or (ARow >= GetRowCount) then
  begin
    Exit;
  end;

  // 그룹 헤더 행은 편집 불가.
  if IsGrouped and IsGroupRow(ARow) then
  begin
    Exit;
  end;

  // 삭제 마킹된 행은 편집 불가.
  if (FChangeTracker <> nil) and (FChangeTracker.GetRowState(MapRow(ARow)) = rsDeleted) then
  begin
    Exit;
  end;

  // 주의: OnCanEdit 은 여기서 호출하지 않는다 — 스냅샷은 가시 셀 전체를 훑으므로 사용자 핸들러를
  // 대량 호출하게 된다. 실제 쓰기 시점의 CanEdit 이 OnCanEdit 을 포함해 최종 판정한다.
  Result := True;
end;

procedure TGrid.UIAElementSetValue(const AId: Integer; const AValue: string);
var
  LRow: Integer;
  LCol: Integer;
  LDataRow: Integer;
  LOldValue: string;
begin
  if not UIADecodeId(AId, LRow, LCol) then
  begin
    Exit;
  end;

  if not UIACellEditable(LRow, LCol) then
  begin
    Exit;
  end;

  // 현재 셀을 대상 셀로 이동(스크롤·이벤트 포함) 후 CanEdit(OnCanEdit 포함)으로 최종 확인한다.
  Col := LCol;
  Row := LRow;

  if (FCol <> LCol) or (FRow <> LRow) then
  begin
    Exit;
  end;

  if not CanEdit then
  begin
    Exit;
  end;

  // 인플레이스 에디터를 흉내내지 않고, 에디터 커밋(HideEditor)과 동일한 정식 경로를 사용한다:
  // 변경 추적(ChangeTracker) → SetCell(내부 모드는 셀 배열, 가상 모드는 OnSetCellText).
  LDataRow := MapRow(FRow);
  if LDataRow < 0 then
  begin
    Exit;
  end;

  LOldValue := GetCell(LCol, LDataRow);
  if FChangeTracker <> nil then
  begin
    FChangeTracker.TrackCellChange(LCol, LDataRow, LOldValue, AValue);
  end;

  SetCell(LCol, LDataRow, AValue);
  DoEditCommitted(LCol, LDataRow, LOldValue, AValue);
  Invalidate;
end;

function TGrid.UIAGridRowCount: Integer;
begin
  // 스냅샷(가시 행)이 아니라 컨트롤의 실제 총 행수(정렬/필터/그룹 반영 후 표시 행수).
  Result := GetRowCount;
end;

function TGrid.UIAGridColumnCount: Integer;
begin
  // 숨겨진 컬럼을 포함한 전체 컬럼 수 — 요소 Id/Col 인덱스 공간과 일치시킨다.
  // (숨겨진 컬럼의 셀은 방출되지 않으므로 GetItem 이 nil 을 반환한다.)
  Result := FColumns.Count;
end;

procedure TGrid.UIAGridScrollCellIntoView(const ARow, ACol: Integer);
begin
  MakeCellVisible(ACol, ARow);
end;

procedure TGrid.UIAElementScrollIntoView(const AId: Integer);
var
  LRow: Integer;
  LCol: Integer;
begin
  if not UIADecodeId(AId, LRow, LCol) then
  begin
    Exit;
  end;

  MakeCellVisible(LCol, LRow);
end;

function TGrid.UIAScrollInfo: TUIAScrollInfo;
begin
  Result := Default(TUIAScrollInfo);
  // -1 = UIA_ScrollPatternNoScroll(해당 축 스크롤 불가). 뷰 크기는 100%(전체가 보임).
  Result.HorizontalScrollPercent := -1;
  Result.VerticalScrollPercent := -1;
  Result.HorizontalViewSize := 100;
  Result.VerticalViewSize := 100;

  // 수직 — 행 단위. 최대 TopRow 는 SetTopRow 가 가변 행높이로 다시 클램프하므로 근사치로 충분하다.
  var LRowCount := GetRowCount;
  if (LRowCount > 0) and (FVisibleRowCount > 0) and (LRowCount > FVisibleRowCount) then
  begin
    Result.VerticallyScrollable := True;
    var LMaxTop := LRowCount - FVisibleRowCount;
    Result.VerticalScrollPercent := Min(100.0, Max(0.0, FTopRow * 100 / LMaxTop));
    Result.VerticalViewSize := Min(100.0, FVisibleRowCount * 100 / LRowCount);
  end;

  // 수평 — 픽셀 단위(전체 컬럼 너비 vs 데이터 표시 영역 너비).
  var LViewWidth := DataRight - IndicatorOffset;
  var LTotalWidth := GetTotalColumnsWidth;
  if (LViewWidth > 0) and (LTotalWidth > LViewWidth) then
  begin
    Result.HorizontallyScrollable := True;
    var LMaxLeft := LTotalWidth - LViewWidth;
    Result.HorizontalScrollPercent := Min(100.0, Max(0.0, FScrollLeft * 100 / LMaxLeft));
    Result.HorizontalViewSize := Min(100.0, LViewWidth * 100 / LTotalWidth);
  end;
end;

procedure TGrid.UIAScroll(const AHorz, AVert: TUIAScrollAmount);
begin
  // 수직 — 소증분=1행, 대증분=1페이지.
  case AVert of
    saSmallDecrement:
      TopRow := FTopRow - 1;
    saSmallIncrement:
      TopRow := FTopRow + 1;
    saLargeDecrement:
      TopRow := FTopRow - Max(1, FVisibleRowCount);
    saLargeIncrement:
      TopRow := FTopRow + Max(1, FVisibleRowCount);
  end;

  // 수평 — 소증분=40px(휠/키보드와 동일), 대증분=표시 영역 1페이지.
  var LViewWidth := DataRight - IndicatorOffset;
  var LMaxLeft := Max(0, GetTotalColumnsWidth - LViewWidth);
  var LNewLeft := FScrollLeft;
  case AHorz of
    saSmallDecrement:
      LNewLeft := FScrollLeft - 40;
    saSmallIncrement:
      LNewLeft := FScrollLeft + 40;
    saLargeDecrement:
      LNewLeft := FScrollLeft - Max(40, LViewWidth);
    saLargeIncrement:
      LNewLeft := FScrollLeft + Max(40, LViewWidth);
  end;

  LNewLeft := Max(0, Min(LNewLeft, LMaxLeft));
  if LNewLeft <> FScrollLeft then
  begin
    FScrollLeft := LNewLeft;
    UpdateScrollBars;
    Invalidate;
  end;
end;

procedure TGrid.UIAScrollToPercent(const AHorzPercent, AVertPercent: Double);
begin
  // 음수(UIA_ScrollPatternNoScroll)는 해당 축 변경 없음.
  if AVertPercent >= 0 then
  begin
    var LRowCount := GetRowCount;
    var LMaxTop := Max(0, LRowCount - FVisibleRowCount);
    TopRow := Round(Min(100.0, AVertPercent) / 100 * LMaxTop);
  end;

  if AHorzPercent >= 0 then
  begin
    var LViewWidth := DataRight - IndicatorOffset;
    var LMaxLeft := Max(0, GetTotalColumnsWidth - LViewWidth);
    var LNewLeft := Round(Min(100.0, AHorzPercent) / 100 * LMaxLeft);
    if LNewLeft <> FScrollLeft then
    begin
      FScrollLeft := LNewLeft;
      UpdateScrollBars;
      Invalidate;
    end;
  end;
end;

function TGrid.UIARange: TUIARange;
begin
  // 그리드는 RangeValue 패턴 미지원(Grid/Selection 패턴 사용) — 기본값(전부 0) 반환.
  Result := Default(TUIARange);
end;

procedure TGrid.UIARangeSetValue(const AValue: Double);
begin
  // 그리드는 RangeValue 패턴 미지원 — 무동작.
end;

function TGrid.UIAExpanded: Boolean;
begin
  // ExpandCollapse 패턴 미지원(no-op).
  Result := False;
end;

procedure TGrid.UIAExpandSelf(const AExpand: Boolean);
begin
  // no-op.
end;
{$ENDREGION}

{$REGION 'TCustomGrid (IEditTarget)'}
function TCustomGrid.CanCut: Boolean;
begin
  { 잘라내기는 지우기까지다 — 편집이 막힌 그리드에서는 복사만 된다. }
  Result := CanCopy and CanEdit;
end;

function TCustomGrid.CanCopy: Boolean;
begin
  Result := (FColumns.Count > 0) and (GetRowCount > 0);
end;

function TCustomGrid.CanPaste: Boolean;
begin
  Result := CanEdit and Clipboard.HasFormat(CF_UNICODETEXT);
end;

function TCustomGrid.CanDelete: Boolean;
begin
  Result := CanEdit and (SelectedRowCount > 0);
end;

function TCustomGrid.CanSelectAll: Boolean;
begin
  Result := GetRowCount > 0;
end;

procedure TCustomGrid.EditCut;

  function BlankCell(ACol, AViewRow, ADataRow: Integer): TGridCellWrite;
  begin
    Result := Default(TGridCellWrite);
    Result.Col := ACol;
    Result.DataRow := ADataRow;
    Result.ViewRow := AViewRow;
  end;

begin
  { 그리드에는 '잘라내기' 가 따로 없다 — 복사한 뒤 지운다(셀 편집기가 열려 있지 않을 때). }
  CopyToClipboard;

  { 주의: 칸 선택이면 행을 지우지 않고 고른 칸만 비운다 — EditDelete 는 고른 <b>행</b>만 보므로 칸 범위에서는
    아무것도 지우지 않아 잘라내기가 복사와 같아진다. }
  if (FSelectionMode <> smRow) and (FSelectedRows.Count = 0) then
  begin
    var LList := autofree TList<TGridCellWrite>.Create;
    if FSelection.RangeCount > 0 then
    begin
      var LBounds := FSelection.Bounds;
      for var R := LBounds.Top to LBounds.Bottom do
      begin
        var LDataRow := MapRow(R);
        if (LDataRow < 0) or IsAppendRow(LDataRow) then
        begin
          Continue;
        end;

        for var C := LBounds.Left to LBounds.Right do
        begin
          if FSelection.Contains(C, R) and IsColumnDisplayed(C) then
          begin
            LList.Add(BlankCell(C, R, LDataRow));
          end;
        end;
      end;
    end
    else
    if (FCol >= 0) and (FRow >= 0) and (MapRow(FRow) >= 0) then
    begin
      LList.Add(BlankCell(FCol, FRow, MapRow(FRow)));
    end;

    var LWrites := LList.ToArray;
    var LRefused: TArray<TGridRefusedCell> := nil;
    var LChanged: Integer;
    if WroteRows(LWrites, LRefused, 0, True, LChanged) then
    begin
      Invalidate;

      Exit;
    end;

    BeginUndoBatch;
    try
      BeginUpdate;
      try
        for var LWrite in LWrites do
        begin
          EditCellValue(LWrite.Col, LWrite.DataRow, '');
        end;
      finally
        EndUpdate;
      end;
    finally
      EndUndoBatch;
    end;

    Invalidate;

    Exit;
  end;

  EditDelete;
end;

procedure TCustomGrid.EditCopy;
begin
  CopyToClipboard;
end;

procedure TCustomGrid.EditPaste;
begin
  if not (goReadOnly in FOptions) then
  begin
    PasteText(Clipboard.AsText, True);
  end;
end;

procedure TCustomGrid.EditDelete;
begin
  { 선택된 행을 뒤에서부터 지운다 — 앞에서 지우면 남은 인덱스가 밀린다.
    각 삭제가 되돌리기에 남으므로 실수해도 복구된다. }
  if SelectedRowCount = 0 then
  begin
    Exit;
  end;

  { 주의: 선택은 <b>화면 행</b> 번호이고 삭제는 <b>데이터 행</b> 번호를 받는다. 정렬·필터·그룹 상태에서 화면 번호를
    그대로 넘기면 고른 행이 아닌 다른 레코드가 지워진다. SelectedDataRows 가 바꿔 주고, DeleteRows 가
    한 묶음의 실행 취소로 지운다. }
  DeleteRows(SelectedDataRows);
end;

procedure TCustomGrid.EditSelectAll;
begin
  SelectAll;
end;
{$ENDREGION}

{$REGION 'TCustomGrid (IExportTarget)'}
function TCustomGrid.CanExport(AFormat: TExportFormat): Boolean;
begin
  Result := (AFormat in [exCsv, exHtml, exXlsx]) and (GetRowCount > 0);
end;

procedure TCustomGrid.ExportFile(AFormat: TExportFormat; const AFileName: string);
begin
  case AFormat of
    exCsv:
      ExportToCSV(AFileName);
    exHtml:
      ExportToHtml(AFileName);
    exXlsx:
      ExportToXlsx(AFileName);
  end;
end;
{$ENDREGION}

var
  GridResStrings: array[0..12] of TResStringItem;

initialization
  GridResStrings[0].Res := @SGridImageFilter; GridResStrings[0].Name := 'SGridImageFilter';
  GridResStrings[1].Res := @SGridFilterRebuildFormat; GridResStrings[1].Name := 'SGridFilterRebuildFormat';
  GridResStrings[2].Res := @SGridFilterTreeRootNotGroup; GridResStrings[2].Name := 'SGridFilterTreeRootNotGroup';
  GridResStrings[3].Res := @SGridLookupKeyFieldNotFoundFormat; GridResStrings[3].Name := 'SGridLookupKeyFieldNotFoundFormat';
  GridResStrings[4].Res := @SGridLookupDisplayFieldFallbackFormat; GridResStrings[4].Name := 'SGridLookupDisplayFieldFallbackFormat';
  GridResStrings[5].Res := @SGridLookupListTruncatedFormat; GridResStrings[5].Name := 'SGridLookupListTruncatedFormat';
  GridResStrings[6].Res := @SGridLookupListEmptyFormat; GridResStrings[6].Name := 'SGridLookupListEmptyFormat';
  GridResStrings[7].Res := @SGridLookupListStoppedFormat; GridResStrings[7].Name := 'SGridLookupListStoppedFormat';
  GridResStrings[8].Res := @SGridPasteCellsChangedFormat; GridResStrings[8].Name := 'SGridPasteCellsChangedFormat';
  GridResStrings[9].Res := @SGridFilterCommitFormat; GridResStrings[9].Name := 'SGridFilterCommitFormat';
  GridResStrings[10].Res := @SGridFilterInputFormat; GridResStrings[10].Name := 'SGridFilterInputFormat';
  GridResStrings[11].Res := @SGridColorCountMismatch; GridResStrings[11].Name := 'SGridColorCountMismatch';
  GridResStrings[12].Res := @SGridPasteOverflowDroppedFormat; GridResStrings[12].Name := 'SGridPasteOverflowDroppedFormat';
  RegisterLangStrings('Vcl.Grid', GridResStrings);
  { 폼 파일에서 클래스 이름으로 찾도록(GetClass) 등록한다 - Vcl.Labels 의 주석 참고. }
  RegisterClasses([TGrid]);
  { TGridColors 를 TColor 배열로 훑는 코드(SetColors/InitThemeColors)가 성립하는지
    확인한다. 멤버를 추가하고 GRID_COLOR_COUNT 를 안 늘리면 여기서 걸린다 —
    안 걸리면 새 멤버가 조용히 오버라이드 대상에서 빠진다. }
  Assert(SizeOf(TGridColors) = GRID_COLOR_COUNT * SizeOf(TColor),
    SRes(@SGridColorCountMismatch));

finalization
  UnregisterLangStrings(GridResStrings);

end.
