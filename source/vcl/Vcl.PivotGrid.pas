/// <summary>
///   Control drawing an Excel style pivot grid on screen. Renders the four quadrants of corner, column headers, row
///   headers and body with D2D. It creates and owns the engine (<see cref="TPivotEngine"/>) and virtual-scrolls only
///   the body in both directions.
/// </summary>
/// <remarks>
///   Includes input (mouse, keyboard), column width adjustment, UIA semantics and export.
///   <see cref="TPivotGrid.Refresh"/> must be called for engine recalculation and screen refresh to happen together
///   (the Source setter does not recalculate automatically).
/// </remarks>
unit Vcl.PivotGrid;

interface

{$REGION 'uses'}
uses
  Vcl.Bar,
  Vcl.ControlCommands,
  Vcl.ActionTargets,
  System.SysUtils,
  System.Classes,
  System.Generics.Collections,
  System.Types,
  System.Variants,
  Winapi.Windows,
  Vcl.WinControls,
  Vcl.WinForms,
  Vcl.Controls,
  Vcl.Direct2D,
  Data.Export.Types,
  System.Pivot.Engine,
  System.Pivot.Types,
  Vcl.ScrollControl,
  Vcl.Themes,
  Vcl.UIAProvider;
{$ENDREGION}

const
  /// <summary>Row height (96DPI logical px).</summary>
  CPIVOT_ROW_H = 22;
  /// <summary>Height of one column header level (96DPI logical px).</summary>
  CPIVOT_HDR_H = 24;
  /// <summary>Indentation width per row header level (96DPI logical px).</summary>
  CPIVOT_INDENT = 14;
  /// <summary>Expand/collapse glyph size (96DPI logical px).</summary>
  CPIVOT_GLYPH = 9;
  /// <summary>Left/right cell text padding (96DPI logical px).</summary>
  CPIVOT_CELL_PAD = 6;
  /// <summary>Default row header width (96DPI logical px).</summary>
  CPIVOT_ROWHDR_W = 160;
  /// <summary>Default body column width (96DPI logical px).</summary>
  CPIVOT_COL_W = 90;
  /// <summary>Minimum of column width and row header width adjustment (96DPI logical px).</summary>
  CPIVOT_MIN_COL_W = 40;

  /// <summary>
  ///   UIA element Id bands: 1 million apart per kind. The Id is material for the RuntimeId, so if they overlap UIA
  ///   mistakes different elements for one, and it goes quietly wrong without an exception, so the bands must be ample
  ///   (for the concrete safe limit see the CUIA_PIVOT_CELL_STEP comment). Id = CUIA_PIVOT_ROWHDR + row line index.
  /// </summary>
  CUIA_PIVOT_ROWHDR = 1000000;
  /// <summary>Start of the column header element Id band. Id = CUIA_PIVOT_COLHDR + column line index.</summary>
  CUIA_PIVOT_COLHDR = 2000000;
  /// <summary>
  ///   Start of the cell element Id band. Id = CUIA_PIVOT_CELL + row line index * CUIA_PIVOT_CELL_STEP
  ///   + column line index.
  /// </summary>
  CUIA_PIVOT_CELL = 10000000;
  /// <summary>
  ///   Row multiplier of the cell Id calculation (= safe upper limit of column line count). Warning: the grounds for no
  ///   collision are left in numbers (the older "based on MaxAxisItems" wording missed that RowLineCount, the flattened
  ///   line count including subtotals, can exceed the leaf limit, and the ROWHDR/COLHDR bands (then 1000 wide) actually
  ///   collided. This time the band width itself is ample regardless of line count, and on top of that only Integer
  ///   overflow is verified by calculation):
  ///
  ///   - Band widths: ROWHDR[1,000,000 .. 1,999,999] · COLHDR[2,000,000 .. 9,999,999] ·
  ///     CELL[10,000,000 .. Integer.MaxValue]. That is, with <c>RowLineCount &lt; 1,000,000</c> ROWHDR does not invade
  ///     COLHDR, and with <c>ColLineCount &lt; 8,000,000</c> COLHDR does not invade CELL: both overwhelmingly exceed
  ///     actual UI rendering scale (tens to hundreds of thousands of lines).
  ///   - Inside CELL (column line count must be below the row multiplier) and the Integer limit: the maximum,
  ///     CUIA_PIVOT_CELL + (RowLineCount-1)*CUIA_PIVOT_CELL_STEP + (ColLineCount-1), must not exceed
  ///     Integer.MaxValue (2,147,483,647). With CUIA_PIVOT_CELL_STEP = 100,000, <c>ColLineCount &lt; 100,000</c>
  ///     (the below-row-multiplier condition, preventing recurrence of the "columns beyond the multiplier invade the
  ///     next row's band" problem), and solving 10,000,000 + (RowLineCount-1)*100,000 + 99,999 ≤ 2,147,483,647 gives
  ///     safety up to <c>RowLineCount ≤ 21,373</c> (≈2,137,383,648 / 100,000).
  ///   - Overall safe limit: up to <c>21,000 row lines and 100,000 column lines</c> the three bands do not overlap each
  ///     other nor exceed the Integer range (a value with margin from the 21,373 above). Actual RowLineCount/
  ///     ColLineCount based on the engine's default MaxAxisItems (10,000 leaves per axis,
  ///     <see cref="TPivotEngine.MaxAxisItems"/>) fall far short of this limit. A collision can recur only in extreme
  ///     configurations where the user raises MaxAxisItems above this limit: UIAElements emits only the visible range
  ///     (virtualization), so the practical impact is limited, but this is not to be overstated.
  /// </summary>
  CUIA_PIVOT_CELL_STEP = 100000;
  /// <summary>
  ///   RowLineCount upper limit guard: above this value, emission of cell UIA elements is omitted (row and column
  ///   headers are kept). The grounds are the same calculation as the CUIA_PIVOT_CELL_STEP comment: solving
  ///   10,000,000 + (RowLineCount-1)*100,000 + 99,999 ≤ Integer.MaxValue (2,147,483,647)
  ///   gives that at RowLineCount ≤ 21,373 is the limit beyond which cell Ids exceed Integer and wrap (overflow).
  ///   Documentation alone is not enough: if the user raises MaxAxisItems and RowLineCount exceeds this, a release
  ///   build ({$Q-}) wraps silently into negative Ids without an exception and shows only as element identity errors in
  ///   screen readers. The limit is 21,000, with margin from 21,373.
  /// </summary>
  CUIA_PIVOT_MAX_ROWLINE = 21000;

type
  /// <summary>Column width adjustment drag state.</summary>
  TPivotResizeKind = (
    prkNone,
    prkRowHeader,
    prkColWidth
  );

  /// <summary>
  ///   Drill-through event. Double-clicking (or UIA Invoke) a body cell fires it with the source row indexes that
  ///   contributed to the cell.
  /// </summary>
  TPivotDrillEvent = procedure(ASender: TObject; const ACell: TPivotCellRef;
    const ARowIndexes: TArray<Integer>) of object;

  /// <summary>
  ///   Excel style pivot grid control. Draws the four quadrants of corner, column headers, row headers and body, each
  ///   axis-aligned clipped to its own rectangle (PushLayer is not used: it is an intermediate surface with alpha, so
  ///   ClearType text inside it gets blurry). Headers follow scrolling only along their own axis, and only the body is
  ///   virtual-rendered in both directions.
  /// </summary>
  [ComponentPlatforms(pfidWindows)]
  TPivotGrid = class(TScrollControl, IAccessibleControl, IViewTarget, IExportTarget, ICommandProvider, IDefaultMenu)
  private
    FChangeListeners: TList<TNotifyEvent>;
    FColWidth: Integer;            // Default width (columns the user has not set)
    FColWidths: TDictionary<string, Integer>;   // Column path -> user-specified width
    FColOffsets: TArray<Integer>;  // Cumulative X (content coordinates). Length = ColLineCount + 1
    FResizeCol: Integer;           // Column whose width is being dragged (-1 = none)

    { Dragging corner field chips: moving between axes and changing nesting order }
    FDragField: TPivotField;     // Field being dragged (nil = none)
    FDragStartPt: TPoint;
    FDragIsMoving: Boolean;        // Whether actual dragging started by passing the threshold
    FDropSlot: Integer;            // Insert position inside the corner (-1 = outside the corner)
    FDropToColumn: Boolean;        // Whether at the position that sends to the column axis
    FAutoLayout: Boolean;
    FDefaultPopupMenu: Boolean;
    FEngine: TPivotEngine;
    FHeaderHeight: Integer;
    FResizeKind: TPivotResizeKind;
    FResizeStartWidth: Integer;
    FResizeStartX: Integer;
    FRowHeaderWidth: Integer;
    FRowHeight: Integer;
    FSelCol: Integer;
    FSelRow: Integer;
    FUiaCellLimitLogged: Boolean;

    FOnDrillThrough: TPivotDrillEvent;
    function  GetFields: TPivotFields;
    procedure SetFields(AValue: TPivotFields);
    function  AncestorAtLevel(ANode: TPivotAxisNode; ALevel: Integer): TPivotAxisNode;
    procedure AutoFitColWidth;
    procedure AutoFitRowHeaderWidth;
    function  BodyCellAt(AX, AY: Integer; out ARow, ACol: Integer): Boolean;
    function  CellRectOf(ARow, ACol: Integer): TRect;
    procedure CMHintShow(var AMsg: TCMHintShow); message CM_HINTSHOW;
    function  ColContentLeft(ALine: Integer): Integer;
    function  ColHeaderLevels: Integer;
    function  ColKeyOf(ALine: Integer): string;
    function  ColLineAtContentX(AX: Integer): Integer;
    function  ColWidthOf(ALine: Integer): Integer;
    procedure ApplyFieldDrop;
    procedure PaintDropIndicator;
    procedure RebuildColOffsets;
    function  TotalColsWidth: Integer;
    function  CornerFieldAt(AX, AY: Integer): Integer;
    function  HeaderAreaHeight: Integer;
    function  RowFieldCount: Integer;
    function  CornerFieldRectOf(AIndex: Integer): TRect;
    procedure CycleLabelSort(AField: TPivotField);
    procedure DrillThroughAt(ARow, ACol: Integer);
    procedure EngineChanged(ASender: TObject);
    function  FormatCellValue(ARowLine, AColLine: Integer; const AMeasureFields: TArray<TPivotField>): string;
    function  GetBodyRect: TRect;
    function  GetColHeaderRect: TRect;
    function  GetCornerRect: TRect;
    function  GetRowHeaderRect: TRect;
    function  GetSource: IPivotDataSource;
    function  HitTestColBoundary(AX, AY: Integer): Boolean;
    function  HitTestRowHeaderBoundary(AX, AY: Integer): Boolean;
    procedure MouseDownBody(AX, AY: Integer);
    procedure MouseDownColHeader(AX, AY: Integer);
    procedure MouseDownCorner(AX, AY: Integer);
    procedure MouseDownRowHeader(AX, AY: Integer);
    function  FieldOfColLine(ALine: Integer): TPivotField;
    function  FieldOfRowLine(ALine: Integer): TPivotField;
    procedure MoveSelection(ADeltaRow, ADeltaCol: Integer);
    procedure MoveSelectionPage(ADir: Integer);
    procedure MoveSelectionToColumn(ACol: Integer);
    function  ScreenRectOf(const AClientRect: TRect): TRect;
    procedure SetSource(const AValue: IPivotDataSource);
    function  SelectedParentRow: TPivotAxisNode;
    procedure UpdateColWidthResize(AX: Integer);
    procedure UpdateRowHeaderResize(AX: Integer);
    function  IsFieldsStored: Boolean;
  protected
    procedure CancelPointerTracking; override;
    procedure ChangeScale(M, D: Integer; isDpiChange: Boolean); override;
    procedure DblClick; override;
    /// <summary>
    ///   Protected virtual dispatcher that raises the OnDrillThrough event. Called, after
    ///   <see cref="TPivotEngine.DrillThrough"/> is invoked by a body cell double-click (or UIA Invoke), with its
    ///   result. Opens no window: composing the screen is the app's job.
    /// </summary>
    procedure DoDrillThrough(const ACell: TPivotCellRef; const ARowIndexes: TArray<Integer>); virtual;
    procedure KeyDown(var Key: Word; Shift: TShiftState); override;
    function  ArrowKeysMoveSelection: Boolean; override;
    /// <summary>
    ///   Maps an axis level to a screen column (0-based) inside the row header. In Compact form all levels share one
    ///   column, so always 0. Adding Outline or Tabular forms only requires changing this function and the row header
    ///   width calculation.
    /// </summary>
    function  LevelColumnOf(ALevel: Integer): Integer; virtual;
    procedure MouseDown(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer); override;
    procedure MouseMove(AShift: TShiftState; AX, AY: Integer); override;
    procedure MouseUp(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer); override;
    /// <summary>
    ///   Builds and shows the right-click menu. Items differ by where was clicked (row header, column header, body).
    /// </summary>
    /// <remarks>
    ///   Warning: all it does is make what the engine <c>can already do</c> (sort, subtotal position, value display
    ///   format, expand/collapse, export) reachable by mouse: nothing is newly calculated here.
    ///   <para>A derived class adds or removes items by overriding this method.</para>
    /// </remarks>
    /// <param name="AX">Client X coordinate.</param>
    /// <param name="AY">Client Y coordinate.</param>
    /// <param name="AScreenPt">Screen coordinates to show the menu at.</param>
    procedure ShowPivotContextMenu(AX, AY: Integer; const AScreenPt: TPoint); virtual;
    procedure FillPivotMenu(LMenu: TPopupMenu; AX, AY: Integer);
    procedure DoPaintD2D(ACanvas: TD2DCanvas); override;
    procedure PaintBody(const AClip: TRect);
    procedure PaintCell(ARowLine, AColLine: Integer; const ARect: TRect; const AMeasureFields: TArray<TPivotField>);
    procedure PaintColHeader(const AClip: TRect);
    procedure PaintColHeaderCell(ANode: TPivotAxisNode; AStartCol, ASpanCols, ALevel: Integer; const AClip: TRect);
    procedure PaintCorner(const AClip: TRect);
    /// <summary>At design time without a Source, draws the control name and a guidance text in the middle instead of an
/// empty screen.</summary>
    procedure PaintDesignHint;
    procedure PaintRowHeader(const AClip: TRect);
    function  ScrollViewportRect: TRect; override;
    procedure UpdateScrollRange;

    { IAccessibleControl: the root is urDataGrid. UIAElements emits only the visible row headers, column headers and cells
      as fragments (emitting everything would make tens of thousands). }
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
  public
    /// <summary>Fills the command list offered to the toolbar (<c>ICommandProvider</c>).</summary>
    procedure ListCommands(AList: TControlCommands);
    /// <summary>False: shows the menu suited to the clicked place itself.</summary>
    function  ShowsDefaultMenu: Boolean;
    /// <summary>Adds the default menu items of the clicked place (<c>IDefaultMenu</c>).</summary>
    function  FillDefaultMenu(AMenu: TPopupMenu; const ASpot: TPoint): TObject;
    /// <summary>Creates the pivot engine with the control. Scales the 96DPI logical constants to the current DPI to set the
/// initial metrics.</summary>
    constructor Create(AOwner: TComponent); override;
    /// <summary>Frees the owned engine.</summary>
    destructor Destroy; override;
    /// <summary>
    ///   Registers a listener to be called <c>after</c> this grid's own handling (<c>UpdateScrollRange</c>/
    ///   <c>Invalidate</c>) once engine recalculation (<see cref="TPivotEngine.OnChanged"/>) has actually happened.
    ///   <c>Engine.OnChanged</c> is a single handler property, so assigning it directly from outside kills this grid's
    ///   refresh: for several subscribers (e.g. <c>TPivotFieldList</c>) to share safely, register with this method.
    ///   The same handler is not registered twice.
    /// </summary>
    /// <param name="AHandler">Handler to call.</param>
    procedure AddChangeListener(AHandler: TNotifyEvent);
    /// <summary>
    ///   Creates an export source holding the current table. Aggregates are held as unformatted numbers. All needed
    ///   strings are copied at creation time, so changing the pivot layout during export does not affect an already made
    ///   source.
    /// </summary>
    /// <returns>A forward-only source with 1 row header column plus as many columns as all column lines (regardless of
    /// scroll position)</returns>
    /// <param name="AShown">If True, holds aggregates as the text shown on screen (formatted text). Use for documents
    /// people read.</param>
    function  CreateExportSource(AShown: Boolean = False): IExportSource;

    /// <summary>
    ///   Exports the currently visible pivot table to a file. The format is chosen by name.
    /// </summary>
    /// <param name="AFormat">Format name: 'csv', 'tsv', 'html', 'json', 'markdown', 'sql', 'xlsx'.</param>
    /// <param name="AFileName">Path of the file to save.</param>
    /// <exception cref="EExportError">Raised if an unregistered format name is given.</exception>
    /// <remarks>
    ///   Warning: values go out as <c>already formatted strings</c> (including thousands separators and currency
    ///   symbols). If the receiver intends to calculate with them as numbers again, export with formatting off: the same
    ///   convention as grid export.
    ///   Warning: <c>'sql'</c> does not know the connection, so it emits ANSI defaults (<c>"</c> quoting, backslashes as
    ///   is, BLOB as <c>X'..'</c>).
    ///   For a file to load into MySQL or MariaDB, call <c>TDataExport</c> directly with options that turn on
    ///   <c>BackslashEscape</c>: loaded as is, a value ending in <c>\</c> swallows the closing quote.
    /// </remarks>
    procedure ExportTo(const AFormat, AFileName: string);
    /// <summary>Exports the currently visible pivot table to CSV.</summary>
    /// <param name="AFileName">Path of the file to save.</param>
    /// <param name="ADelimiter">Delimiter. Default comma.</param>
    procedure ExportToCSV(const AFileName: string; ADelimiter: Char = ',');
    /// <summary>Exports the currently visible pivot table to an HTML table.</summary>
    /// <param name="AFileName">Path of the file to save.</param>
    procedure ExportToHtml(const AFileName: string);
    /// <summary>Exports the currently visible pivot table to one Excel (.xlsx) sheet.</summary>
    /// <param name="AFileName">Path of the file to save.</param>
    /// <param name="ASheetName">Sheet name. Default 'Sheet1'.</param>
    procedure ExportToXlsx(const AFileName: string; const ASheetName: string = 'Sheet1');
    /// <summary>
    ///   Rebuilds the cube and layout and refreshes the screen. Must be called after changing <see cref="Source"/> or
    ///   the field configuration of <see cref="Engine"/>: setting alone does not recalculate automatically.
    /// </summary>
    procedure Refresh;
    /// <summary>Selects a cell. Line numbers are screen row and column lines; -1 selects nothing.</summary>
    procedure SetSelectedCell(ARow, ACol: Integer);
    /// <summary>Row, column or value field of the selected cell. Without a selected cell, the only field of that area, or
/// nil if several.</summary>
    function  SelectedField(AArea: TPivotArea): TPivotField;
    /// <summary>Expands or collapses the row group of the selected cell.</summary>
    procedure ToggleSelectedRow;
    /// <summary>Whether the selected cell has a row group to expand or collapse.</summary>
    function  CanToggleSelectedRow: Boolean;
    /// <summary>Calls <see cref="OnDrillThrough"/> with the source rows of the selected cell.</summary>
    procedure DrillThroughSelected;
    /// <summary>Whether there is a selected cell, drill down is on and there is a handler.</summary>
    function  CanDrillThrough: Boolean;
    /// <summary>Whether the view command can be done (IViewTarget).</summary>
    function  CanView(ACommand: TViewCommand): Boolean;
    /// <summary>Performs the view command (IViewTarget).</summary>
    procedure ExecuteView(ACommand: TViewCommand);
    /// <summary>Whether it can be exported in this format (IExportTarget).</summary>
    function  CanExport(AFormat: TExportFormat): Boolean;
    /// <summary>Exports to a file (IExportTarget).</summary>
    procedure ExportFile(AFormat: TExportFormat; const AFileName: string);
    /// <summary>
    ///   Removes a handler registered with <see cref="AddChangeListener"/>. Does nothing if not registered.
    /// </summary>
    /// <param name="AHandler">Handler to remove.</param>
    procedure RemoveChangeListener(AHandler: TNotifyEvent);
    /// <summary>Pivot engine this control creates and owns. Fields, aggregation and axis layout are handled through this
/// instance.</summary>
    property Engine: TPivotEngine read FEngine;
    /// <summary>
    ///   Source the cube reads. Delegates to the engine and does not recalculate automatically on setting:
    ///   <see cref="Refresh"/> must be called for it to show on screen.
    /// </summary>
    property Source: IPivotDataSource read GetSource write SetSource;

    /// <summary>
    ///   Fires when a body cell is double-clicked (or UIA Invoke). Opens no window: composing the screen (popup,
    ///   separate grid etc.) is the job of the app that handles this event.
    /// </summary>
    property OnDrillThrough: TPivotDrillEvent read FOnDrillThrough write FOnDrillThrough;
  published
    /// <summary>
    ///   Field configuration: per field, area (row, column, value, filter), aggregation, format. Built in the form
    ///   designer it stays in the DFM, and given a source (Source) it finds them by name and calculates. In code it is
    ///   the same as Engine.Fields.
    /// </summary>
    /// <remarks>It is published, so the layout can be built in the designer too.</remarks>
    property Fields: TPivotFields read GetFields write SetFields stored IsFieldsStored;
    /// <summary>
    ///   Whether, when a source is attached and <c>there is not a single placed field</c>, to compose a plausible pivot
    ///   by itself. Default <c>True</c>.
    /// </summary>
    /// <remarks>
    ///   Warning: it is <c>the beginner's starting line.</c> Without it, assigning <c>Source</c> shows an <c>empty
    ///   table</c> and the user must work out what to put where.
    ///   <para>Warning: if fields are already placed it <c>does not touch them</c>: existing apps that configure in code
    ///   are not affected.</para>
    ///   <para>For the decision rules see <see cref="TPivotEngine.AutoLayout"/>. It is only a starting point, and what
    ///   the user drags wins.</para>
    /// </remarks>
    property AutoLayout: Boolean read FAutoLayout write FAutoLayout default True;
    /// <summary>
    ///   Whether to show the default menu on right click. Default <c>True</c>.
    /// </summary>
    /// <remarks>
    ///   Warning: turning it off <c>removes the way to change sort, subtotals and value display format with the
    ///   mouse</c>: the engine can still do them, so turn it off only when the app attaches its own UI.
    ///   <para>If a VCL <c>PopupMenu</c> is specified, it takes precedence (the default menu does not appear).</para>
    /// </remarks>
    property DefaultPopupMenu: Boolean read FDefaultPopupMenu write FDefaultPopupMenu default True;
  end;

implementation

{$REGION 'uses'}
uses
  System.Math,
  Vcl.PivotActions,              { TPopupMenu — 오른쪽 클릭 메뉴 }
  Data.FmtBcd,
  System.Decimals,
  Data.Export.Manager,   { TDataExport — 형식 이름으로 내보내기 }
  Data.Export.AllFormats,   { 그 형식들을 등록한다 }
  System.Lang,
  System.Log,
  Vcl.Style;
{$ENDREGION}

type
  /// <summary>
  ///   피벗 표시 내용을 그대로 내보내는 forward-only 소스. 생성 시점에 필요한 문자열을
  ///   전부 복사해 둔다 — 엔진을 붙들지 않으므로 내보내는 도중 사용자가 피벗을 바꿔도
  ///   (Refresh 로 재계산해도) 이미 만든 소스는 영향받지 않는다.
  /// </summary>
  TPivotExportSource = class(TInterfacedObject, IExportSource)
  private
    FColumnNames: TArray<string>;
    FCursor: Integer;
    FRows: TArray<TArray<string>>;
    FShown: Boolean;
  public
    constructor Create(AGrid: TPivotGrid; AShown: Boolean);
    function  ColumnCount: Integer;
    function  ColumnName(AIndex: Integer): string;
    function  ColumnType(AIndex: Integer): TExportColType;
    function  IsNull(AIndex: Integer): Boolean;
    function  MoveNext: Boolean;
    procedure Reset;
    function  Value(AIndex: Integer): string;
  end;

{$REGION 'TPivotGrid'}
function TPivotGrid.IsFieldsStored: Boolean;
begin
  Result := Fields.Count > 0;
end;

function TPivotGrid.GetFields: TPivotFields;
begin
  Result := FEngine.Fields;
end;

procedure TPivotGrid.SetFields(AValue: TPivotFields);
begin
  FEngine.Fields.Assign(AValue);
end;

constructor TPivotGrid.Create(AOwner: TComponent);
begin
  inherited;

  { 주의: <b>생성자에서 배율을 입히지 않는다</b> — 여기 넣은 값은 <b>96DPI 논리값</b>이어야 한다.
    컨트롤이 부모에 붙을 때 VCL 이 <c>ScaleForPPI</c> → <c>ChangeScale</c> 을 태우고,
    아래 <c>ChangeScale</c> 이 이 필드들을 다시 <c>MulDiv(F, M, D)</c> 로 올린다.
    생성자가 미리 <c>Screen.PixelsPerInch</c> 로 올려 두면 <b>두 번 곱해져</b> 150%에서
    2.25배가 된다(표 전체가 과도하게 커지고 글자가 칸을 넘친다).
    주의: <c>Screen.PixelsPerInch</c> 는 원천으로도 틀리다 — per-monitor 에서 <b>주 모니터</b>
    값이라, 배율이 다른 모니터에 뜨면 처음부터 어긋난다. }
  FChangeListeners := TList<TNotifyEvent>.Create;
  FColWidth := CPIVOT_COL_W;
  FColWidths := TDictionary<string, Integer>.Create;
  FResizeCol := -1;
  FEngine := TPivotEngine.Create(Self);
  FEngine.OnChanged := EngineChanged;
  FHeaderHeight := CPIVOT_HDR_H;
  FRowHeaderWidth := CPIVOT_ROWHDR_W;
  FRowHeight := CPIVOT_ROW_H;
  FAutoLayout := True;
  FDefaultPopupMenu := True;
  FSelCol := -1;
  FSelRow := -1;

  ShowHint := True;
  TabStop := True;
  Width := 500;
  Height := 300;
end;

destructor TPivotGrid.Destroy;
begin
  FreeAndNil(FEngine);
  FreeAndNil(FColWidths);
  FreeAndNil(FChangeListeners);

  inherited;
end;

procedure TPivotGrid.AddChangeListener(AHandler: TNotifyEvent);
begin
  if not Assigned(FChangeListeners) then
  begin
    Exit;
  end;

  for var LHandler in FChangeListeners do
  begin
    if TMethod(LHandler) = TMethod(AHandler) then
    begin
      Exit;
    end;
  end;

  FChangeListeners.Add(AHandler);
end;

function TPivotGrid.AncestorAtLevel(ANode: TPivotAxisNode; ALevel: Integer): TPivotAxisNode;
begin
  Result := ANode;

  while Assigned(Result) and (Result.Level > ALevel) do
  begin
    Result := Result.Parent;
  end;

  { 이 라인의 깊이가 ALevel 보다 얕으면(즉 이 가지가 그 깊이까지 내려가지 않으면)
    해당 레벨의 조상은 존재하지 않는다 — 헤더 병합 셀을 그리지 않도록 nil 을 돌려준다. }
  if Assigned(Result) and (Result.Level <> ALevel) then
  begin
    Result := nil;
  end;
end;

procedure TPivotGrid.AutoFitColWidth;
begin
  if (FEngine.ColLineCount = 0) or (FEngine.RowLineCount = 0) then
  begin
    Exit;
  end;

  var LBody := GetBodyRect;

  var LFirstCol := ColLineAtContentX(ScrollLeft);
  var LLastCol := ColLineAtContentX(ScrollLeft + LBody.Width);
  if LLastCol > FEngine.ColLineCount - 1 then
  begin
    LLastCol := FEngine.ColLineCount - 1;
  end;

  var LFirstRow := ScrollTop div FRowHeight;
  var LLastRow := (ScrollTop + LBody.Height) div FRowHeight;
  if LLastRow > FEngine.RowLineCount - 1 then
  begin
    LLastRow := FEngine.RowLineCount - 1;
  end;

  var LMeasureFields := FEngine.Fields.FieldsInArea(pvaValue);
  var LPad := MulDiv(CPIVOT_CELL_PAD, CurrentPPI, 96) * 2;
  var LMaxW := 0;

  for var LCol := LFirstCol to LLastCol do
  begin
    { 열 헤더 캡션 폭도 함께 고려한다. }
    var LHeaderW := MeasureTextWidth(FEngine.ColLine(LCol).Node.Caption) + LPad;
    if LHeaderW > LMaxW then
    begin
      LMaxW := LHeaderW;
    end;

    for var LRow := LFirstRow to LLastRow do
    begin
      var LText := FormatCellValue(LRow, LCol, LMeasureFields);
      if LText = '' then
      begin
        Continue;
      end;

      var LW := MeasureTextWidth(LText) + LPad;
      if LW > LMaxW then
      begin
        LMaxW := LW;
      end;
    end;
  end;

  var LMinWidth := MulDiv(CPIVOT_MIN_COL_W, CurrentPPI, 96);
  if LMaxW < LMinWidth then
  begin
    LMaxW := LMinWidth;
  end;

  { 주의: 자동 맞춤은 "다시 재라"는 뜻이다 — 손으로 정해 둔 폭을 남겨 두면 일부 열만
    맞춰져 왜 안 되는지 알 수 없게 된다. }
  FColWidth := LMaxW;
  FColWidths.Clear;
  UpdateScrollRange;
  Invalidate;
end;

procedure TPivotGrid.AutoFitRowHeaderWidth;
begin
  if FEngine.RowLineCount = 0 then
  begin
    Exit;
  end;

  var LClip := GetRowHeaderRect;
  var LFirstRow := ScrollTop div FRowHeight;
  var LLastRow := (ScrollTop + LClip.Height) div FRowHeight;
  if LLastRow > FEngine.RowLineCount - 1 then
  begin
    LLastRow := FEngine.RowLineCount - 1;
  end;

  var LIndent := MulDiv(CPIVOT_INDENT, CurrentPPI, 96);
  var LGlyphSize := MulDiv(CPIVOT_GLYPH, CurrentPPI, 96);
  var LPad := MulDiv(CPIVOT_CELL_PAD, CurrentPPI, 96);
  var LMaxW := 0;

  for var LRow := LFirstRow to LLastRow do
  begin
    var LLine := FEngine.RowLine(LRow);
    var LTextW := MeasureTextWidth(LLine.Node.Caption)
      + LevelColumnOf(LLine.Depth) * FRowHeaderWidth + LLine.Depth * LIndent + LGlyphSize + LPad * 2;

    if LTextW > LMaxW then
    begin
      LMaxW := LTextW;
    end;
  end;

  var LMinWidth := MulDiv(CPIVOT_MIN_COL_W, CurrentPPI, 96);
  if LMaxW < LMinWidth then
  begin
    LMaxW := LMinWidth;
  end;

  FRowHeaderWidth := LMaxW;
  UpdateScrollRange;
  Invalidate;
end;

function TPivotGrid.BodyCellAt(AX, AY: Integer; out ARow, ACol: Integer): Boolean;
begin
  ARow := -1;
  ACol := -1;

  var LBody := GetBodyRect;
  if (not PtInRect(LBody, Point(AX, AY))) or (FEngine.RowLineCount = 0) or (FEngine.ColLineCount = 0) then
  begin
    Result := False;
    Exit;
  end;

  var LRow := (AY - LBody.Top + ScrollTop) div FRowHeight;
  var LCol := ColLineAtContentX(AX - LBody.Left + ScrollLeft);

  Result := (LRow >= 0) and (LRow < FEngine.RowLineCount) and (LCol >= 0) and (LCol < FEngine.ColLineCount);
  if Result then
  begin
    ARow := LRow;
    ACol := LCol;
  end;
end;

function TPivotGrid.CellRectOf(ARow, ACol: Integer): TRect;
begin
  var LBody := GetBodyRect;
  Result.Left := LBody.Left + ColContentLeft(ACol) - ScrollLeft;
  Result.Right := Result.Left + ColWidthOf(ACol);
  Result.Top := LBody.Top + ARow * FRowHeight - ScrollTop;
  Result.Bottom := Result.Top + FRowHeight;
end;

procedure TPivotGrid.ChangeScale(M, D: Integer; isDpiChange: Boolean);
begin
  FColWidth := MulDiv(FColWidth, M, D);

  { 주의: 개별 지정 폭도 함께 올린다 — 안 하면 DPI 를 바꾼 순간 그 열들만 좁아진다. }
  var LKeys := FColWidths.Keys.ToArray;
  for var LKey in LKeys do
  begin
    FColWidths[LKey] := MulDiv(FColWidths[LKey], M, D);
  end;

  SetLength(FColOffsets, 0);
  FHeaderHeight := MulDiv(FHeaderHeight, M, D);
  FRowHeaderWidth := MulDiv(FRowHeaderWidth, M, D);
  FRowHeight := MulDiv(FRowHeight, M, D);

  inherited;
end;

procedure TPivotGrid.CMHintShow(var AMsg: TCMHintShow);
begin
  { 주의: 머리글 영역이 행 필드 수까지 감안해 커지므로 코너의 필드 이름은 잘리지 않는다 —
    툴팁은 <b>무엇을 할 수 있는지</b>를 알린다. 코너의 필드 이름은 눌러서 정렬하고
    끌어서 축을 옮기는 자리인데, 화면에는 그것을 알리는 단서가 없다.
    (TToolBar.CMHintShow 와 같은 관례: 처리하지 않으면 inherited 를 타지 않고
    직접 '힌트 없음'으로 응답한다.) }
  var LRowFields := FEngine.Fields.FieldsInArea(pvaRow);
  var LPt := AMsg.HintInfo.CursorPos;

  if PtInRect(GetCornerRect, LPt) then
  begin
    for var I := 0 to High(LRowFields) do
    begin
      if PtInRect(CornerFieldRectOf(I), LPt) then
      begin
        AMsg.HintInfo.HintStr := Format('%s'#13#10'%s',
          [LRowFields[I].DisplayCaption, SLang('pivot.hint.fieldchip')]);
        AMsg.HintInfo.CursorRect := CornerFieldRectOf(I);
        AMsg.HintInfo.ReshowTimeout := 0;
        AMsg.Result := 0;

        Exit;
      end;
    end;
  end;

  AMsg.HintInfo.HintStr := '';
  AMsg.Result := 1;
end;

function TPivotGrid.RowFieldCount: Integer;
begin
  Result := Length(FEngine.Fields.FieldsInArea(pvaRow));
end;

function TPivotGrid.HeaderAreaHeight: Integer;
begin
  { 주의: 머리글 영역 높이는 <b>열 레벨 수와 행 필드 수 중 큰 쪽</b>이다.
    열 레벨 수만 보면 열 축이 1단일 때 코너가 한 줄뿐이라 <b>행 필드가 3개여도 첫 1개만
    그려지고</b>, 나머지 필드의 정렬·소계를 바꾸려 해도 보이지 않으니 누를 수 없다. }
  var LLevels := ColHeaderLevels;
  var LFields := RowFieldCount;
  if LFields > LLevels then
  begin
    LLevels := LFields;
  end;

  Result := LLevels * FHeaderHeight;
end;

function TPivotGrid.ColKeyOf(ALine: Integer): string;
begin
  Result := '';

  if (ALine < 0) or (ALine >= FEngine.ColLineCount) then
  begin
    Exit;
  end;

  { 주의: 열을 <b>인덱스가 아니라 경로</b>로 식별한다 — 접거나 펼치면 인덱스가 통째로
    밀리므로, 인덱스로 폭을 기억하면 다른 열의 폭이 된다.
    측정(값) 필드는 축에 자기 레벨로 붙으므로 캡션에 이미 들어 있다. }
  var LParts: TArray<string>;
  var LNode := FEngine.ColLine(ALine).Node;
  while Assigned(LNode) do
  begin
    if LNode.Caption <> '' then
    begin
      LParts := LParts + [LNode.Caption];
    end;

    LNode := LNode.Parent;
  end;

  for var I := High(LParts) downto 0 do
  begin
    if Result <> '' then
    begin
      Result := Result + '/';
    end;

    Result := Result + LParts[I];
  end;
end;

function TPivotGrid.ColWidthOf(ALine: Integer): Integer;
begin
  if not FColWidths.TryGetValue(ColKeyOf(ALine), Result) then
  begin
    Result := FColWidth;
  end;
end;

procedure TPivotGrid.RebuildColOffsets;
begin
  { 누적 X 를 한 번 만들어 두고 그리기·맞히기가 그것만 읽는다 — 매번 더하면
    가로 스크롤 한 번에 열 수만큼 곱셈이 반복된다. }
  var LCount := FEngine.ColLineCount;
  SetLength(FColOffsets, LCount + 1);
  FColOffsets[0] := 0;
  for var I := 0 to LCount - 1 do
  begin
    FColOffsets[I + 1] := FColOffsets[I] + ColWidthOf(I);
  end;
end;

function TPivotGrid.ColContentLeft(ALine: Integer): Integer;
begin
  if Length(FColOffsets) = 0 then
  begin
    RebuildColOffsets;
  end;

  if ALine < 0 then
  begin
    Result := 0;

    Exit;
  end;

  if ALine >= Length(FColOffsets) then
  begin
    Result := FColOffsets[High(FColOffsets)];

    Exit;
  end;

  Result := FColOffsets[ALine];
end;

function TPivotGrid.TotalColsWidth: Integer;
begin
  if Length(FColOffsets) = 0 then
  begin
    RebuildColOffsets;
  end;

  Result := FColOffsets[High(FColOffsets)];
end;

function TPivotGrid.ColLineAtContentX(AX: Integer): Integer;
begin
  { 콘텐츠 X -> 열. 누적 배열을 이분 탐색한다(열이 많아도 로그 시간). }
  if Length(FColOffsets) = 0 then
  begin
    RebuildColOffsets;
  end;

  var LCount := Length(FColOffsets) - 1;
  if (LCount <= 0) or (AX < 0) then
  begin
    Result := -1;

    Exit;
  end;

  if AX >= FColOffsets[LCount] then
  begin
    Result := LCount;   { 마지막 열 <b>다음</b> — 호출부가 범위로 걸러낸다 }

    Exit;
  end;

  var LLo := 0;
  var LHi := LCount - 1;
  while LLo < LHi do
  begin
    var LMid := (LLo + LHi + 1) div 2;
    if FColOffsets[LMid] <= AX then
    begin
      LLo := LMid;
    end
    else
    begin
      LHi := LMid - 1;
    end;
  end;

  Result := LLo;
end;

function TPivotGrid.ColHeaderLevels: Integer;
begin
  Result := 1;

  for var I := 0 to FEngine.ColLineCount - 1 do
  begin
    var LDepth := FEngine.ColLine(I).Depth;
    if LDepth + 1 > Result then
    begin
      Result := LDepth + 1;
    end;
  end;
end;

function TPivotGrid.CornerFieldRectOf(AIndex: Integer): TRect;
begin
  { 코너 영역에서 AIndex 번째(0-based) 행 축 필드 캡션이 차지하는 사각. PaintCorner(그리기)와
    MouseDownCorner(히트테스트)가 반드시 이 함수 하나만 공유해야 판정이 어긋나지 않는다. }
  var LClip := GetCornerRect;
  var LTop := LClip.Top + AIndex * FHeaderHeight;
  Result := Rect(LClip.Left, LTop, LClip.Right, LTop + FHeaderHeight);
end;

function TPivotGrid.CreateExportSource(AShown: Boolean): IExportSource;
begin
  Result := TPivotExportSource.Create(Self, AShown);
end;

procedure TPivotGrid.ExportTo(const AFormat, AFileName: string);
begin
  TDataExport.ExportFile(CreateExportSource(SameText(AFormat, 'html')), AFormat, AFileName, TExportOptions.Default);
end;

procedure TPivotGrid.ExportToCSV(const AFileName: string; ADelimiter: Char = ',');
begin
  { 인용·이스케이프·BOM 은 CSV 라이터가 처리한다 — 여기서 다시 하지 않는다. }
  var LOpts := TExportOptions.Default;
  LOpts.CsvDelimiter := ADelimiter;
  TDataExport.ExportFile(CreateExportSource, 'csv', AFileName, LOpts);
end;

procedure TPivotGrid.ExportToHtml(const AFileName: string);
begin
  TDataExport.ExportFile(CreateExportSource(True), 'html', AFileName, TExportOptions.Default);
end;

procedure TPivotGrid.ExportToXlsx(const AFileName: string; const ASheetName: string = 'Sheet1');
begin
  var LOpts := TExportOptions.Default;
  LOpts.Xlsx.SheetName := ASheetName;
  TDataExport.ExportFile(CreateExportSource, 'xlsx', AFileName, LOpts);
end;

procedure TPivotGrid.CycleLabelSort(AField: TPivotField);
begin
  { 열 헤더 캡션 클릭(MouseDownColHeader)과 코너 캡션 클릭(MouseDownCorner)이 완전히
    같은 순환·같은 갱신 경로를 쓰도록 이 메서드 하나로 묶는다 — 값 정렬(pskValueAsc/
    pskValueDesc)은 이 순환에 들어오지 않는다(이번 UI 진입점은 레이블 정렬만 다룬다). }
  case AField.SortKind of
    pskLabelAsc:
      begin
        AField.SortKind := pskLabelDesc;
      end;
    pskLabelDesc:
      begin
        AField.SortKind := pskNone;
      end;
  else
    begin
      AField.SortKind := pskLabelAsc;
    end;
  end;

  FEngine.RebuildLayout;
end;

procedure TPivotGrid.DblClick;
begin
  var LPt := DblClickPos;

  if HitTestRowHeaderBoundary(LPt.X, LPt.Y) then
  begin
    AutoFitRowHeaderWidth;
    inherited;
    Exit;
  end;

  if HitTestColBoundary(LPt.X, LPt.Y) then
  begin
    AutoFitColWidth;
    inherited;
    Exit;
  end;

  var LRow := 0;
  var LCol := 0;
  if BodyCellAt(LPt.X, LPt.Y, LRow, LCol) then
  begin
    DrillThroughAt(LRow, LCol);
  end;

  inherited;
end;

procedure TPivotGrid.DoDrillThrough(const ACell: TPivotCellRef; const ARowIndexes: TArray<Integer>);
begin
  if Assigned(FOnDrillThrough) then
  begin
    FOnDrillThrough(Self, ACell, ARowIndexes);
  end;
end;

procedure TPivotGrid.DrillThroughAt(ARow, ACol: Integer);
begin
  var LRowIndexes := FEngine.DrillThrough(ARow, ACol);
  var LCell: TPivotCellRef;
  LCell.RowLine := ARow;
  LCell.ColLine := ACol;
  LCell.Measure := FEngine.MeasureOfColLine(ACol);
  LCell.IsTotal := FEngine.RowLine(ARow).Node.IsTotal or FEngine.ColLine(ACol).Node.IsTotal;

  DoDrillThrough(LCell, LRowIndexes);
end;

procedure TPivotGrid.EngineChanged(ASender: TObject);
begin
  { 축이 달라지면 열 구성도 달라진다 — 누적 배열을 버려 다음 접근에 다시 만든다. }
  SetLength(FColOffsets, 0);

  { 재계산으로 라인 수가 줄면 이전 선택이 범위를 벗어날 수 있다 — 조용히 해제한다. }
  if FSelRow >= FEngine.RowLineCount then
  begin
    FSelRow := -1;
  end;

  if FSelCol >= FEngine.ColLineCount then
  begin
    FSelCol := -1;
  end;

  UpdateScrollRange;
  Invalidate;

  { 그리드 자신의 처리(위)를 먼저 끝낸 뒤 외부 리스너(TPivotFieldList 등)에게 이어서
    알린다 — Engine.OnChanged 자체는 이 메서드 하나만 구독하므로 여러 구독자가 단일
    핸들러 프로퍼티를 놓고 다투지 않는다. 목록 복사본을 순회한다 — 핸들러가 그 자리에서
    AddChangeListener/RemoveChangeListener 를 다시 부를 수 있어(재진입) 원본 리스트를
    그대로 순회하면 예측 불가능해진다. }
  if Assigned(FChangeListeners) and (FChangeListeners.Count > 0) then
  begin
    var LSnapshot := FChangeListeners.ToArray;
    for var LHandler in LSnapshot do
    begin
      LHandler(Self);
    end;
  end;
end;

function TPivotGrid.FormatCellValue(ARowLine, AColLine: Integer;
  const AMeasureFields: TArray<TPivotField>): string;
begin
  var LValue := FEngine.GetDisplayValue(ARowLine, AColLine);

  if VarIsNull(LValue) or VarIsEmpty(LValue) then
  begin
    Result := '';
    Exit;
  end;

  var LMeasure := FEngine.MeasureOfColLine(AColLine);
  var LFormat := '';
  if (LMeasure >= 0) and (LMeasure < Length(AMeasureFields)) then
  begin
    LFormat := AMeasureFields[LMeasure].DisplayFormat;
  end;

  if LFormat = '' then
  begin
    Result := VarToStr(LValue);
    Exit;
  end;

  try
    // Double 로 바꾸면 15자리 뒤가 달라진다 — 십진수와 통화는 제 형으로 서식한다.
    if VarIsFMTBcd(LValue) then
    begin
      Result := FormatBCD(LFormat, VarToBcd(LValue));
    end
    else
    if VarIsType(LValue, varCurrency) then
    begin
      Result := FormatCurr(LFormat, LValue);
    end
    else
    if VarIsType(LValue, varInt64) then
    begin
      Result := TDecimal(Int64(LValue)).Format(LFormat);
    end
    else
    if VarIsType(LValue, varDouble) and FEngine.IsExactMeasure(LMeasure) then
    begin
      Result := TDecimal.FromDouble(LValue).Format(LFormat);
    end
    else
    begin
      Result := FormatFloat(LFormat, LValue);
    end;
  except
    on E: Exception do
    begin
      { 사용자가 DisplayFormat 에 잘못된 서식 문자열을 넣어도 셀 하나 때문에 전체
        렌더링이 죽으면 안 된다 — 원값 문자열로 폴백한다. }
      Result := VarToStr(LValue);
    end;
  end;
end;

function TPivotGrid.GetBodyRect: TRect;
begin
  Result := Rect(FRowHeaderWidth, HeaderAreaHeight, ClientWidth, ClientHeight);
end;

function TPivotGrid.GetColHeaderRect: TRect;
begin
  Result := Rect(FRowHeaderWidth, 0, ClientWidth, HeaderAreaHeight);
end;

function TPivotGrid.GetCornerRect: TRect;
begin
  Result := Rect(0, 0, FRowHeaderWidth, HeaderAreaHeight);
end;

function TPivotGrid.GetRowHeaderRect: TRect;
begin
  Result := Rect(0, HeaderAreaHeight, FRowHeaderWidth, ClientHeight);
end;

function TPivotGrid.GetSource: IPivotDataSource;
begin
  Result := FEngine.Source;
end;

function TPivotGrid.HitTestColBoundary(AX, AY: Integer): Boolean;
begin
  { 주의: 어느 열의 경계인지 함께 기록한다 — 열마다 폭이 따로라 <b>그 열만</b> 넓혀야 한다. }
  FResizeCol := -1;
  Result := False;

  var LClip := GetColHeaderRect;
  if (AY < LClip.Top) or (AY >= LClip.Bottom) or (AX < LClip.Left) or (AX >= LClip.Right) then
  begin
    Exit;
  end;

  if FEngine.ColLineCount = 0 then
  begin
    Exit;
  end;

  var LTolerance := MulDiv(3, CurrentPPI, 96);
  var LFirstCol := ColLineAtContentX(ScrollLeft);
  var LLastCol := ColLineAtContentX(ScrollLeft + LClip.Width) + 1;
  if LLastCol > FEngine.ColLineCount then
  begin
    LLastCol := FEngine.ColLineCount;
  end;

  for var LCol := LFirstCol to LLastCol do
  begin
    var LX := LClip.Left + ColContentLeft(LCol + 1) - ScrollLeft;
    if Abs(AX - LX) <= LTolerance then
    begin
      FResizeCol := LCol;
      Result := True;

      Exit;
    end;
  end;
end;

function TPivotGrid.HitTestRowHeaderBoundary(AX, AY: Integer): Boolean;
begin
  var LTolerance := MulDiv(3, CurrentPPI, 96);
  Result := (AY >= 0) and (AY < ClientHeight) and (Abs(AX - FRowHeaderWidth) <= LTolerance);
end;

function TPivotGrid.ArrowKeysMoveSelection: Boolean;
begin
  // 이 키들은 현재 칸을 옮긴다 — 아니면 스크롤 기반이 먼저 화면을 굴리는 데 쓴다.
  Result := True;
end;

procedure TPivotGrid.KeyDown(var Key: Word; Shift: TShiftState);
begin
  { 앱의 OnKeyDown 이 먼저다(TCustomGrid.KeyDown 과 같다). }
  var LHadFocus := Focused;
  inherited;

  if (Key = 0) or (LHadFocus and not Focused) then
  begin
    Exit;
  end;

  case Key of
    VK_UP:
      begin
        MoveSelection(-1, 0);
        Key := 0;
      end;
    VK_DOWN:
      begin
        MoveSelection(1, 0);
        Key := 0;
      end;
    VK_LEFT:
      begin
        MoveSelection(0, -1);
        Key := 0;
      end;
    VK_RIGHT:
      begin
        MoveSelection(0, 1);
        Key := 0;
      end;
    VK_PRIOR:
      begin
        MoveSelectionPage(-1);
        Key := 0;
      end;
    VK_NEXT:
      begin
        MoveSelectionPage(1);
        Key := 0;
      end;
    VK_HOME:
      begin
        MoveSelectionToColumn(0);
        Key := 0;
      end;
    VK_END:
      begin
        MoveSelectionToColumn(FEngine.ColLineCount - 1);
        Key := 0;
      end;
    VK_RETURN:
      begin
        ToggleSelectedRow;
        Key := 0;
      end;
  end;
end;

function TPivotGrid.LevelColumnOf(ALevel: Integer): Integer;
begin
  { 압축(Compact) 형식 — 모든 레벨이 한 열을 공유하고 들여쓰기로만 깊이를 구분한다.
    개요·테이블 형식을 추가할 때는 이 함수만 재정의하면 된다. }
  Result := 0;
end;

procedure TPivotGrid.MouseDown(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer);
begin
  if IsScrollBarHit(AX, AY) then
  begin
    inherited;
    Exit;
  end;

  if AButton = mbRight then
  begin
    { 주의: VCL PopupMenu 가 걸려 있으면 그쪽에 맡긴다 — 두 메뉴가 겹쳐 뜨지 않게. }
    if FDefaultPopupMenu and (not Assigned(PopupMenu)) then
    begin
      ShowPivotContextMenu(AX, AY, ClientToScreen(Point(AX, AY)));
    end;

    inherited;

    Exit;
  end;

  if AButton = mbLeft then
  begin
    if HitTestRowHeaderBoundary(AX, AY) then
    begin
      FResizeKind := prkRowHeader;
      FResizeStartX := AX;
      FResizeStartWidth := FRowHeaderWidth;
    end
    else
    if HitTestColBoundary(AX, AY) then
    begin
      FResizeKind := prkColWidth;
      FResizeStartX := AX;
      FResizeStartWidth := ColWidthOf(FResizeCol);
    end
    else
    if PtInRect(GetCornerRect, Point(AX, AY)) then
    begin
      MouseDownCorner(AX, AY);
    end
    else
    if PtInRect(GetRowHeaderRect, Point(AX, AY)) then
    begin
      MouseDownRowHeader(AX, AY);
    end
    else
    if PtInRect(GetColHeaderRect, Point(AX, AY)) then
    begin
      MouseDownColHeader(AX, AY);
    end
    else
    if PtInRect(GetBodyRect, Point(AX, AY)) then
    begin
      MouseDownBody(AX, AY);
    end;
  end;

  inherited;
end;

procedure TPivotGrid.MouseDownBody(AX, AY: Integer);
begin
  var LRow := 0;
  var LCol := 0;
  if BodyCellAt(AX, AY, LRow, LCol) then
  begin
    SetSelectedCell(LRow, LCol);
  end;
end;

procedure TPivotGrid.MouseDownColHeader(AX, AY: Integer);
begin
  var LClip := GetColHeaderRect;
  { 그리기와 같은 기준(아래 정렬)으로 되짚는다 — 어긋나면 엉뚱한 레벨이 정렬된다. }
  var LLevel := ColHeaderLevels - 1 - ((LClip.Bottom - 1 - AY) div FHeaderHeight);
  var LCol := ColLineAtContentX(AX - LClip.Left + ScrollLeft);

  if (LCol < 0) or (LCol >= FEngine.ColLineCount) then
  begin
    Exit;
  end;

  if (LLevel < 0) or (LLevel >= ColHeaderLevels) then
  begin
    Exit;
  end;

  var LNode := AncestorAtLevel(FEngine.ColLine(LCol).Node, LLevel);
  if not Assigned(LNode) then
  begin
    Exit;
  end;

  { 이 노드가 그려진 span 의 첫 열을 찾는다 — PaintColHeaderCell 이 글리프를 그리는
    위치와 같은 판정(AncestorAtLevel 비교)을 그대로 재사용한다. }
  var LStartCol := LCol;
  while (LStartCol > 0) and (AncestorAtLevel(FEngine.ColLine(LStartCol - 1).Node, LLevel) = LNode) do
  begin
    Dec(LStartCol);
  end;

  var LLeft := LClip.Left + ColContentLeft(LStartCol) - ScrollLeft;
  var LTextLeft := LLeft + MulDiv(CPIVOT_CELL_PAD, CurrentPPI, 96);
  var LGlyphSize := MulDiv(CPIVOT_GLYPH, CurrentPPI, 96);
  var LHitPad := MulDiv(3, CurrentPPI, 96);

  if (LNode.Children.Count > 0) and (AX >= LTextLeft - LHitPad) and (AX <= LTextLeft + LGlyphSize + LHitPad) then
  begin
    // 누른 단계의 노드를 접는다(행 머리글과 같다 — MouseDownRowHeader 참조).
    FEngine.SetNodeExpanded(LNode, False, not LNode.Expanded);

    Exit;
  end;

  { 글리프가 아니면 캡션 클릭 — 정렬 토글. 측정 레벨 등 필드 목록 범위를 벗어나면 무시한다. }
  var LColFields := FEngine.Fields.FieldsInArea(pvaColumn);
  if (LNode.Level < 0) or (LNode.Level >= Length(LColFields)) then
  begin
    Exit;
  end;

  CycleLabelSort(LColFields[LNode.Level]);
end;

function TPivotGrid.CornerFieldAt(AX, AY: Integer): Integer;
begin
  Result := -1;

  if not PtInRect(GetCornerRect, Point(AX, AY)) then
  begin
    Exit;
  end;

  { CornerFieldRectOf 하나만 공유한다 — 그리기·커서·힌트·클릭이 어긋나지 않는다. }
  var LCount := RowFieldCount;
  for var I := 0 to LCount - 1 do
  begin
    if PtInRect(CornerFieldRectOf(I), Point(AX, AY)) then
    begin
      Result := I;

      Exit;
    end;
  end;
end;

procedure TPivotGrid.MouseDownCorner(AX, AY: Integer);
begin
  { 히트테스트는 CornerFieldAt 하나로 모았다 — 커서·힌트·클릭이 같은 답을 쓴다. }
  var LIndex := CornerFieldAt(AX, AY);
  if LIndex < 0 then
  begin
    Exit;
  end;

  var LRowFields := FEngine.Fields.FieldsInArea(pvaRow);
  if LIndex >= Length(LRowFields) then
  begin
    Exit;
  end;

  { 주의: 여기서 정렬하지 않는다 — 끌기의 시작일 수도 있다. 임계값을 넘기지 않고 놓았을
    때만(MouseUp) 정렬을 순환시킨다. 누르자마자 정렬하면 끌 때마다 정렬이 함께
    바뀐다. }
  FDragField := LRowFields[LIndex];
  FDragStartPt := Point(AX, AY);
  FDragIsMoving := False;
  FDropSlot := -1;
  FDropToColumn := False;
end;

procedure TPivotGrid.MouseDownRowHeader(AX, AY: Integer);
begin
  var LClip := GetRowHeaderRect;
  var LLine := (AY - LClip.Top + ScrollTop) div FRowHeight;
  if (LLine < 0) or (LLine >= FEngine.RowLineCount) then
  begin
    Exit;
  end;

  var LLineInfo := FEngine.RowLine(LLine);
  var LIndent := MulDiv(CPIVOT_INDENT, CurrentPPI, 96);
  var LGlyphSize := MulDiv(CPIVOT_GLYPH, CurrentPPI, 96);
  var LHitPad := MulDiv(3, CurrentPPI, 96);

  { PaintRowHeader 와 완전히 같은 판정(같은 레벨 루프·같은 LIsFirst 계산)을 재사용한다 —
    그리는 위치와 누르는 위치가 어긋나면 엉뚱한 그룹이 접힌다. }
  for var LLevel := 0 to LLineInfo.Depth do
  begin
    var LAncestor := AncestorAtLevel(LLineInfo.Node, LLevel);
    if (not Assigned(LAncestor)) or (LAncestor.Children.Count = 0) then
    begin
      Continue;
    end;

    var LIsFirst := LLine = 0;
    if not LIsFirst then
    begin
      var LPrevAncestor := AncestorAtLevel(FEngine.RowLine(LLine - 1).Node, LLevel);
      LIsFirst := LPrevAncestor <> LAncestor;
    end;

    if not LIsFirst then
    begin
      Continue;
    end;

    var LGX := LClip.Left + LevelColumnOf(LLevel) * FRowHeaderWidth + LLevel * LIndent;
    if (AX >= LGX - LHitPad) and (AX <= LGX + LGlyphSize + LHitPad) then
    begin
      { 주의: 누른 글리프의 <b>그 단계</b>를 접는다. 줄 번호만 넘기면 엔진은 그 줄의 가장 안쪽 그룹을 고른다 —
        바깥 그룹의 글리프를 눌러도 안쪽이 접히고, 바깥은 마우스로 접을 수 없다. }
      FEngine.SetNodeExpanded(LAncestor, True, not LAncestor.Expanded);

      Exit;
    end;
  end;

  FSelRow := LLine;
  Invalidate;
end;

procedure TPivotGrid.MouseMove(AShift: TShiftState; AX, AY: Integer);
begin
  if FResizeKind = prkRowHeader then
  begin
    UpdateRowHeaderResize(AX);
    inherited;
    Exit;
  end;

  if FResizeKind = prkColWidth then
  begin
    UpdateColWidthResize(AX);
    inherited;
    Exit;
  end;

  if Assigned(FDragField) then
  begin
    if not FDragIsMoving and
       ((Abs(AX - FDragStartPt.X) > 4) or (Abs(AY - FDragStartPt.Y) > 4)) then
    begin
      FDragIsMoving := True;
    end;

    if FDragIsMoving then
    begin
      var LOldSlot := FDropSlot;
      var LOldCol := FDropToColumn;

      FDropSlot := -1;
      FDropToColumn := False;

      if PtInRect(GetCornerRect, Point(AX, AY)) then
      begin
        { 코너 안 — 어느 칩 <b>사이</b>에 넣을지. 칩 높이의 절반을 경계로 본다. }
        var LRel := AY - GetCornerRect.Top;
        FDropSlot := (LRel + FHeaderHeight div 2) div FHeaderHeight;
        if FDropSlot > RowFieldCount then
        begin
          FDropSlot := RowFieldCount;
        end;
      end
      else
      if PtInRect(GetColHeaderRect, Point(AX, AY)) then
      begin
        FDropToColumn := True;
      end;

      Cursor := crDrag;

      if (FDropSlot <> LOldSlot) or (FDropToColumn <> LOldCol) then
      begin
        Invalidate;
      end;

      inherited;

      Exit;
    end;
  end;

  if HitTestRowHeaderBoundary(AX, AY) or HitTestColBoundary(AX, AY) then
  begin
    Cursor := crHSplit;
  end
  else
  if CornerFieldAt(AX, AY) >= 0 then
  begin
    { 주의: 누를 수 있다는 단서가 없었다 — 코너의 필드 이름은 정렬을 순환시키는 자리인데
      커서도 그대로여서 아는 사람만 썼다. }
    Cursor := crHandPoint;
  end
  else
  if Cursor <> crDefault then
  begin
    Cursor := crDefault;
  end;

  inherited;
end;

procedure TPivotGrid.CancelPointerTracking;
begin
  inherited;

  if (FResizeKind <> prkNone) or (FDragField <> nil) then
  begin
    FResizeKind := prkNone;
    FDragField := nil;
    Invalidate;
  end;
end;

procedure TPivotGrid.MouseUp(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer);
begin
  if FResizeKind <> prkNone then
  begin
    FResizeKind := prkNone;
    UpdateScrollRange;
    Invalidate;
  end;

  if Assigned(FDragField) then
  begin
    if FDragIsMoving then
    begin
      ApplyFieldDrop;
    end
    else
    begin
      { 임계값을 넘기지 않았다 = 그냥 누른 것 — 정렬을 순환시킨다. }
      CycleLabelSort(FDragField);
    end;

    FDragField := nil;
    FDragIsMoving := False;
    FDropSlot := -1;
    FDropToColumn := False;
    Cursor := crDefault;
    Invalidate;
  end;

  inherited;
end;

procedure TPivotGrid.ApplyFieldDrop;
begin
  if not Assigned(FDragField) then
  begin
    Exit;
  end;

  if FDropToColumn then
  begin
    { 축을 옮기면 leaf 구성이 달라진다 — 큐브부터 다시 만들어야 한다(Refresh). }
    FDragField.Area := pvaColumn;
    Refresh;

    Exit;
  end;

  if FDropSlot < 0 then
  begin
    Exit;   { 받는 자리가 아니다 — 아무 일도 하지 않는다(되돌림) }
  end;

  { 행 축 안에서 <b>중첩 순서</b> 바꾸기. 순서는 컬렉션 순서가 정하므로 Index 를 옮긴다.
    주의: 다른 축 필드가 사이에 섞여 있으므로, 목표 자리의 <b>행 필드</b>가 컬렉션에서
    몇 번째인지 되짚어 그 자리로 넣는다. }
  var LRowFields := FEngine.Fields.FieldsInArea(pvaRow);
  var LFrom := -1;
  for var I := 0 to High(LRowFields) do
  begin
    if LRowFields[I] = FDragField then
    begin
      LFrom := I;

      Break;
    end;
  end;

  if LFrom < 0 then
  begin
    Exit;
  end;

  var LTo := FDropSlot;
  if LTo > LFrom then
  begin
    Dec(LTo);   { 자기 자신을 뺀 뒤의 자리 }
  end;

  if (LTo = LFrom) or (LTo < 0) or (LTo > High(LRowFields)) then
  begin
    Exit;
  end;

  FDragField.Index := LRowFields[LTo].Index;
  Refresh;
end;

procedure TPivotGrid.MoveSelection(ADeltaRow, ADeltaCol: Integer);
begin
  if (FEngine.RowLineCount = 0) or (FEngine.ColLineCount = 0) then
  begin
    Exit;
  end;

  var LRow := FSelRow;
  var LCol := FSelCol;

  if (LRow < 0) or (LCol < 0) then
  begin
    LRow := 0;
    LCol := 0;
  end
  else
  begin
    LRow := EnsureRange(LRow + ADeltaRow, 0, FEngine.RowLineCount - 1);
    LCol := EnsureRange(LCol + ADeltaCol, 0, FEngine.ColLineCount - 1);
  end;

  SetSelectedCell(LRow, LCol);
end;

procedure TPivotGrid.MoveSelectionPage(ADir: Integer);
begin
  if FEngine.RowLineCount = 0 then
  begin
    Exit;
  end;

  var LPageRows := GetBodyRect.Height div FRowHeight;
  if LPageRows < 1 then
  begin
    LPageRows := 1;
  end;

  MoveSelection(ADir * LPageRows, 0);
end;

procedure TPivotGrid.MoveSelectionToColumn(ACol: Integer);
begin
  if (FEngine.RowLineCount = 0) or (FEngine.ColLineCount = 0) then
  begin
    Exit;
  end;

  var LRow := FSelRow;
  if LRow < 0 then
  begin
    LRow := 0;
  end;

  SetSelectedCell(LRow, EnsureRange(ACol, 0, FEngine.ColLineCount - 1));
end;

procedure TPivotGrid.DoPaintD2D(ACanvas: TD2DCanvas);
begin
  var LBg: TColor;
  ResolveStyleColor(ResolvedStyle(ssNormal).Bg, Theme('bg'), LBg);
  D2D.FillRect(ClientRect, LBg);

  if (csDesigning in ComponentState) and (not Assigned(FEngine.Source)) then
  begin
    PaintDesignHint;
  end
  else
  begin
    { 머리글은 ::header, 본문은 ::item 의 글꼴 }
    PushPartStyleFont(D2D, ResolvedPartStyle('header', ssNormal), Font.Name, Font.Size);
    PaintCorner(GetCornerRect);
    PaintColHeader(GetColHeaderRect);
    PaintRowHeader(GetRowHeaderRect);
    PopPartStyleFont(D2D, Font.Name, Font.Size);
    PushPartStyleFont(D2D, ResolvedPartStyle('item', ssNormal), Font.Name, Font.Size);
    PaintBody(GetBodyRect);
    PopPartStyleFont(D2D, Font.Name, Font.Size);
    PaintDropIndicator;
  end;

  PaintScrollBars(D2D);
end;

procedure TPivotGrid.PaintBody(const AClip: TRect);
begin
  D2D.PushClip(AClip);
  try
    if FEngine.RowLineCount = 0 then
    begin
      Exit;
    end;

    var LMeasureFields := FEngine.Fields.FieldsInArea(pvaValue);

    var LFirstRow := ScrollTop div FRowHeight;
    var LLastRow := (ScrollTop + AClip.Height) div FRowHeight;
    if LLastRow > FEngine.RowLineCount - 1 then
    begin
      LLastRow := FEngine.RowLineCount - 1;
    end;

    var LFirstCol := ColLineAtContentX(ScrollLeft);
    var LLastCol := ColLineAtContentX(ScrollLeft + AClip.Width);
    if LLastCol > FEngine.ColLineCount - 1 then
    begin
      LLastCol := FEngine.ColLineCount - 1;
    end;

    for var LRow := LFirstRow to LLastRow do
    begin
      for var LCol := LFirstCol to LLastCol do
      begin
        PaintCell(LRow, LCol, CellRectOf(LRow, LCol), LMeasureFields);
      end;
    end;
  finally
    D2D.PopClip;
  end;
end;

procedure TPivotGrid.PaintCell(ARowLine, AColLine: Integer; const ARect: TRect;
  const AMeasureFields: TArray<TPivotField>);
begin
  var LRowNode := FEngine.RowLine(ARowLine).Node;
  var LColNode := FEngine.ColLine(AColLine).Node;
  var LIsTotal := LRowNode.IsTotal or LColNode.IsTotal;
  var LIsSelected := (ARowLine = FSelRow) and (AColLine = FSelCol);
  var LTextColor := Theme('text');

  if LIsSelected then
  begin
    D2D.FillRect(ARect, Theme('grid.row.selected.bg'));
    LTextColor := Theme('grid.row.selected.fg');
  end
  else
  if LIsTotal then
  begin
    D2D.FillRect(ARect, Theme('bg.secondary'));
  end;

  if LIsTotal then
  begin
    D2D.SetFont(Font.Name, Font.Size, True);
  end;

  var LText := FormatCellValue(ARowLine, AColLine, AMeasureFields);
  var LPad := MulDiv(CPIVOT_CELL_PAD, CurrentPPI, 96);
  D2D.DrawTextRect(ARect, LText, taRightJustify, LTextColor, 1.0, LPad);

  if LIsTotal then
  begin
    D2D.SetFont(Font.Name, Font.Size, False);
  end;

  if LIsSelected and Focused then
  begin
    D2D.DrawRect(ARect, Theme('grid.focus.border'));
  end;

  D2D.DrawVLine(ARect.Right - 1, ARect.Top, ARect.Bottom, Theme('grid.line'));
  D2D.DrawHLine(ARect.Left, ARect.Right, ARect.Bottom - 1, Theme('grid.line'));
end;

procedure TPivotGrid.PaintColHeader(const AClip: TRect);
begin
  D2D.PushClip(AClip);
  try
    D2D.FillRect(AClip, Theme('bg.secondary'));

    if FEngine.ColLineCount = 0 then
    begin
      Exit;
    end;

    var LLevels := ColHeaderLevels;

    for var LLevel := 0 to LLevels - 1 do
    begin
      var LSpanNode: TPivotAxisNode := nil;
      var LSpanStart := 0;

      for var LCol := 0 to FEngine.ColLineCount - 1 do
      begin
        var LNode := AncestorAtLevel(FEngine.ColLine(LCol).Node, LLevel);

        if LNode <> LSpanNode then
        begin
          if Assigned(LSpanNode) then
          begin
            PaintColHeaderCell(LSpanNode, LSpanStart, LCol - LSpanStart, LLevel, AClip);
          end;

          LSpanNode := LNode;
          LSpanStart := LCol;
        end;
      end;

      if Assigned(LSpanNode) then
      begin
        PaintColHeaderCell(LSpanNode, LSpanStart, FEngine.ColLineCount - LSpanStart, LLevel, AClip);
      end;
    end;
  finally
    D2D.PopClip;
  end;
end;

procedure TPivotGrid.PaintColHeaderCell(ANode: TPivotAxisNode; AStartCol, ASpanCols, ALevel: Integer;
  const AClip: TRect);
begin
  var LLeft := AClip.Left + ColContentLeft(AStartCol) - ScrollLeft;
  var LRight := AClip.Left + ColContentLeft(AStartCol + ASpanCols) - ScrollLeft;

  if (LRight < AClip.Left) or (LLeft > AClip.Right) then
  begin
    { 화면 밖 — 스팬은 계속 셈해야 하므로 PaintColHeader 의 루프는 그대로 두고
      여기서 D2D 호출만 생략한다(가상화 비용 절감). }
    Exit;
  end;

  { 주의: 머리글 영역이 행 필드 수만큼 높아질 수 있으므로 열 레벨은 <b>아래쪽에 붙인다</b> —
    마지막 레벨이 본문에 닿아야 어느 열의 머리글인지 읽힌다. }
  var LTop := AClip.Bottom - (ColHeaderLevels - ALevel) * FHeaderHeight;
  var LRect := Rect(LLeft, LTop, LRight, LTop + FHeaderHeight);
  var LIsTotal := ANode.IsTotal;

  if LIsTotal then
  begin
    D2D.SetFont(Font.Name, Font.Size, True);
  end;

  var LTextLeft := LRect.Left + MulDiv(CPIVOT_CELL_PAD, CurrentPPI, 96);

  { 자식이 있는 노드만 접고 펼 수 있다 — 열 헤더는 병합 셀 하나가 곧 그 노드의 유일한
    표시 지점이므로(행 헤더처럼 여러 줄로 나뉘지 않는다) 글리프 위치가 모호하지 않다. }
  if ANode.Children.Count > 0 then
  begin
    var LGlyphSize := MulDiv(CPIVOT_GLYPH, CurrentPPI, 96);
    var LGlyphCX := LTextLeft + LGlyphSize div 2;
    var LGlyphCY := (LRect.Top + LRect.Bottom) div 2;

    if ANode.Expanded then
    begin
      D2D.DrawArrow(LGlyphCX, LGlyphCY, adDown, Theme('text.secondary'), LGlyphSize div 2);
    end
    else
    begin
      D2D.DrawArrow(LGlyphCX, LGlyphCY, adRight, Theme('text.secondary'), LGlyphSize div 2);
    end;

    LTextLeft := LTextLeft + LGlyphSize + MulDiv(CPIVOT_CELL_PAD, CurrentPPI, 96);
  end;

  D2D.DrawTextRect(Rect(LTextLeft, LRect.Top, LRect.Right, LRect.Bottom), ANode.Caption,
    taLeftJustify, Theme('text'), 1.0, 0);

  if LIsTotal then
  begin
    D2D.SetFont(Font.Name, Font.Size, False);
  end;

  D2D.DrawVLine(LRect.Right - 1, LRect.Top, LRect.Bottom, Theme('grid.line'));
  D2D.DrawHLine(LRect.Left, LRect.Right, LRect.Bottom - 1, Theme('grid.line'));
end;

procedure TPivotGrid.PaintDropIndicator;
begin
  if not (Assigned(FDragField) and FDragIsMoving) then
  begin
    Exit;
  end;

  var LAccent := Theme('accent');

  if FDropToColumn then
  begin
    { 열 축 전체를 테두리로 감싼다 — "여기로 보내면 열이 된다"는 뜻이 한눈에 보여야 한다. }
    var LRect := GetColHeaderRect;
    D2D.FillRect(LRect, LAccent, 0.12);
    D2D.DrawRect(LRect, LAccent, 1.0, MulDiv(2, CurrentPPI, 96));

    Exit;
  end;

  if FDropSlot >= 0 then
  begin
    { 코너 안 삽입선 — 칩 <b>사이</b>에 굵은 가로선. }
    var LCorner := GetCornerRect;
    var LY := LCorner.Top + FDropSlot * FHeaderHeight;
    if LY > LCorner.Bottom - 1 then
    begin
      LY := LCorner.Bottom - 1;
    end;

    D2D.FillRect(Rect(LCorner.Left, LY, LCorner.Right, LY + MulDiv(2, CurrentPPI, 96)), LAccent);
  end;
end;

procedure TPivotGrid.PaintCorner(const AClip: TRect);
begin
  D2D.PushClip(AClip);
  try
    D2D.FillRect(AClip, Theme('bg.secondary'));

    { 압축 형식은 행 헤더에 필드별 머리글 칸이 없다 — 대신 코너(엑셀의 "행 레이블")에
      행 축 필드 캡션을 세로로 쌓아 그린다. 주의: 머리글 영역 높이가 행 필드 수까지 감안하므로
      (HeaderAreaHeight) <b>잘라내지 않는다</b>. CornerFieldRectOf 는 MouseDownCorner 의 히트테스트와 반드시
      같은 사각을 돌려줘야 한다. }
    var LRowFields := FEngine.Fields.FieldsInArea(pvaRow);
    var LCount := Length(LRowFields);

    var LPad := MulDiv(CPIVOT_CELL_PAD, CurrentPPI, 96);
    var LGlyphSize := MulDiv(CPIVOT_GLYPH, CurrentPPI, 96);

    for var I := 0 to LCount - 1 do
    begin
      var LRect := CornerFieldRectOf(I);
      var LField := LRowFields[I];
      var LTextRight := LRect.Right - LPad;

      { 정렬 상태 글리프 — 열 헤더 정렬과 같은 수단(D2D.DrawArrow + adUp/adDown)을
        재사용한다(TCustomGrid.PaintSortIndicator 와 같은 관례). }
      if LField.SortKind in [pskLabelAsc, pskLabelDesc] then
      begin
        var LGlyphCX := LTextRight - LGlyphSize div 2;
        var LGlyphCY := (LRect.Top + LRect.Bottom) div 2;
        var LDir := adUp;
        if LField.SortKind = pskLabelDesc then
        begin
          LDir := adDown;
        end;

        D2D.DrawArrow(LGlyphCX, LGlyphCY, LDir, Theme('text.secondary'), LGlyphSize div 2);
        LTextRight := LTextRight - LGlyphSize - LPad;
      end;

      D2D.DrawTextRect(Rect(LRect.Left + LPad, LRect.Top, LTextRight, LRect.Bottom),
        LField.DisplayCaption, taLeftJustify, Theme('text'), 1.0, 0);

      if I > 0 then
      begin
        D2D.DrawHLine(AClip.Left, AClip.Right, LRect.Top, Theme('grid.line'));
      end;
    end;

    D2D.DrawVLine(AClip.Right - 1, AClip.Top, AClip.Bottom, Theme('grid.line'));
    D2D.DrawHLine(AClip.Left, AClip.Right, AClip.Bottom - 1, Theme('grid.line'));
  finally
    D2D.PopClip;
  end;
end;

procedure TPivotGrid.PaintDesignHint;
begin
  var LText := Name + ' (TPivotGrid) — Source 가 설정되지 않았습니다';
  D2D.DrawTextRect(ClientRect, LText, taCenter, Theme('text.secondary'), 1.0, 0);
end;

procedure TPivotGrid.PaintRowHeader(const AClip: TRect);
begin
  D2D.PushClip(AClip);
  try
    D2D.FillRect(AClip, Theme('bg.secondary'));

    if FEngine.RowLineCount = 0 then
    begin
      Exit;
    end;

    var LFirstRow := ScrollTop div FRowHeight;
    var LLastRow := (ScrollTop + AClip.Height) div FRowHeight;
    if LLastRow > FEngine.RowLineCount - 1 then
    begin
      LLastRow := FEngine.RowLineCount - 1;
    end;

    var LIndent := MulDiv(CPIVOT_INDENT, CurrentPPI, 96);
    var LPad := MulDiv(CPIVOT_CELL_PAD, CurrentPPI, 96);
    var LGlyphSize := MulDiv(CPIVOT_GLYPH, CurrentPPI, 96);

    for var LRow := LFirstRow to LLastRow do
    begin
      var LLine := FEngine.RowLine(LRow);
      var LNode := LLine.Node;
      var LTop := AClip.Top + LRow * FRowHeight - ScrollTop;
      var LRect := Rect(AClip.Left, LTop, AClip.Right, LTop + FRowHeight);
      var LIsTotal := LNode.IsTotal;

      if LIsTotal then
      begin
        D2D.FillRect(LRect, Theme('bg.secondary'));
        D2D.SetFont(Font.Name, Font.Size, True);
      end;

      { 주의: 확장/축소 글리프는 이 줄이 그 조상의 표시 구간(Span) 첫 줄일 때만 그린다.
        평탄화 구조상 한 그룹의 모든 leaf 라인이 같은 조상으로 수렴하므로(중간 그룹
        노드 자신은 줄이 되지 않는다), 아무 줄에나 그리면 사용자가 엉뚱한 줄을 눌러도
        같은 그룹이 접혀 버린다. 깊이가 얕은 조상까지 전부 검사해 다단 중첩도 지원한다.
        MouseDownRowHeader 는 이 판정을 그대로 재사용한다. }
      for var LLevel := 0 to LLine.Depth do
      begin
        var LAncestor := AncestorAtLevel(LNode, LLevel);
        if (not Assigned(LAncestor)) or (LAncestor.Children.Count = 0) then
        begin
          Continue;
        end;

        var LIsFirst := LRow = 0;
        if not LIsFirst then
        begin
          var LPrevAncestor := AncestorAtLevel(FEngine.RowLine(LRow - 1).Node, LLevel);
          LIsFirst := LPrevAncestor <> LAncestor;
        end;

        if not LIsFirst then
        begin
          Continue;
        end;

        var LGX := AClip.Left + LevelColumnOf(LLevel) * FRowHeaderWidth + LLevel * LIndent + LGlyphSize div 2;
        var LGY := (LRect.Top + LRect.Bottom) div 2;

        if LAncestor.Expanded then
        begin
          D2D.DrawArrow(LGX, LGY, adDown, Theme('text.secondary'), LGlyphSize div 2);
        end
        else
        begin
          D2D.DrawArrow(LGX, LGY, adRight, Theme('text.secondary'), LGlyphSize div 2);
        end;
      end;

      var LTextLeft := AClip.Left + LevelColumnOf(LLine.Depth) * FRowHeaderWidth
        + LLine.Depth * LIndent + LGlyphSize + LPad;
      D2D.DrawTextRect(Rect(LTextLeft, LRect.Top, LRect.Right, LRect.Bottom), LNode.Caption,
        taLeftJustify, Theme('text'), 1.0, 0);

      if LIsTotal then
      begin
        D2D.SetFont(Font.Name, Font.Size, False);
      end;

      D2D.DrawHLine(LRect.Left, LRect.Right, LRect.Bottom - 1, Theme('grid.line'));
    end;

    D2D.DrawVLine(AClip.Right - 1, AClip.Top, AClip.Bottom, Theme('grid.line'));
  finally
    D2D.PopClip;
  end;
end;

function TPivotGrid.FieldOfRowLine(ALine: Integer): TPivotField;
begin
  Result := nil;

  if (ALine < 0) or (ALine >= FEngine.RowLineCount) then
  begin
    Exit;
  end;

  { 축 노드의 Level 이 곧 행 필드의 순번이다. 소계·총합계 노드는 자기 부모 레벨을
    가리키므로 그 필드를 돌려준다(그 필드의 소계이기 때문이다). }
  var LFields := FEngine.Fields.FieldsInArea(pvaRow);
  var LLevel := FEngine.RowLine(ALine).Node.Level;
  if (LLevel >= 0) and (LLevel < Length(LFields)) then
  begin
    Result := LFields[LLevel];
  end;
end;

function TPivotGrid.FieldOfColLine(ALine: Integer): TPivotField;
begin
  Result := nil;

  if (ALine < 0) or (ALine >= FEngine.ColLineCount) then
  begin
    Exit;
  end;

  var LFields := FEngine.Fields.FieldsInArea(pvaColumn);
  var LLevel := FEngine.ColLine(ALine).Node.Level;
  if (LLevel >= 0) and (LLevel < Length(LFields)) then
  begin
    Result := LFields[LLevel];
  end;
end;

procedure TPivotGrid.FillPivotMenu(LMenu: TPopupMenu; AX, AY: Integer);

  { 정렬 3종. 클로저는 파라미터(AField/AKind)만 캡처한다 —
    주의: 인라인 변수를 캡처하면 컴파일되지 않고, 루프 변수를 캡처하면 슬롯을 공유한다. }
  procedure AddSort(AField: TPivotField; const ACaption: string; AKind: TPivotSortKind);
  begin
    var LItem := LMenu.AddItem(ACaption,
      procedure(ASender: TObject)
      begin
        AField.SortKind := AKind;
        { 주의: 큐브가 아니라 <b>배치만</b> 다시 만든다 — Refresh 는 원본을 통째로 다시
          훑으므로, 정렬을 한 번 누를 때마다 전 행을 재스캔하게 된다. }
        FEngine.RebuildLayout;
      end);

    LItem.Checked := AField.SortKind = AKind;
  end;

  { 소계 위치 3종. }
  procedure AddTotal(AField: TPivotField; const ACaption: string; APos: TPivotTotalPosition);
  begin
    var LItem := LMenu.AddItem(ACaption,
      procedure(ASender: TObject)
      begin
        AField.TotalPosition := APos;
        { 주의: 큐브가 아니라 <b>배치만</b> 다시 만든다 — Refresh 는 원본을 통째로 다시
          훑으므로, 정렬을 한 번 누를 때마다 전 행을 재스캔하게 된다. }
        FEngine.RebuildLayout;
      end);

    LItem.Checked := AField.TotalPosition = APos;
  end;

  { 값 표시 형식. }
  procedure AddShowAs(AField: TPivotField; const ACaption: string; AShow: TPivotShowAs);
  begin
    var LItem := LMenu.AddItem(ACaption,
      procedure(ASender: TObject)
      begin
        AField.ShowAs := AShow;
        { 주의: 큐브가 아니라 <b>배치만</b> 다시 만든다 — Refresh 는 원본을 통째로 다시
          훑으므로, 정렬을 한 번 누를 때마다 전 행을 재스캔하게 된다. }
        FEngine.RebuildLayout;
      end);

    LItem.Checked := AField.ShowAs = AShow;
  end;

  { 축 이동. 주의: 끌기로는 <b>행↔열</b>까지만 닿는다 — 필터·값 영역은 화면에 놓을 자리가
    없으므로 여기서 연다(그래서 이 메뉴가 드래그의 짝이다). }
  procedure AddMoveTo(AField: TPivotField; const ACaption: string; AArea: TPivotArea);
  begin
    var LItem := LMenu.AddItem(ACaption,
      procedure(ASender: TObject)
      begin
        AField.Area := AArea;
        { 축이 바뀌면 leaf 구성이 달라진다 — 큐브부터 다시 만든다. }
        Refresh;
      end);

    LItem.Enabled := AField.Area <> AArea;
  end;

  procedure AddFieldMoves(AField: TPivotField);
  begin
    AddMoveTo(AField, SLang('pivot.menu.movetorow'), pvaRow);
    AddMoveTo(AField, SLang('pivot.menu.movetocol'), pvaColumn);
    AddMoveTo(AField, SLang('pivot.menu.movetovalue'), pvaValue);
    AddMoveTo(AField, SLang('pivot.menu.movetofilter'), pvaFilter);
    LMenu.AddItem(SLang('pivot.menu.removefield'),
      procedure(ASender: TObject)
      begin
        AField.Area := pvaNone;
        Refresh;
      end);
    LMenu.AddSeparator;
  end;

  procedure AddAxisItems(AField: TPivotField);
  begin
    if not Assigned(AField) then
    begin
      Exit;
    end;

    AddSort(AField, SLang('pivot.menu.sort.asc'), pskLabelAsc);
    AddSort(AField, SLang('pivot.menu.sort.desc'), pskLabelDesc);
    AddSort(AField, SLang('pivot.menu.sort.clear'), pskNone);
    LMenu.AddSeparator;

    AddTotal(AField, SLang('pivot.menu.subtotal.top'), ptpTop);
    AddTotal(AField, SLang('pivot.menu.subtotal.bottom'), ptpBottom);
    AddTotal(AField, SLang('pivot.menu.subtotal.hidden'), ptpHidden);
    LMenu.AddSeparator;

    AddFieldMoves(AField);
  end;

begin
  if not Assigned(FEngine) then
  begin
    Exit;
  end;

  var LPt := Point(AX, AY);

  if PtInRect(GetRowHeaderRect, LPt) then
  begin
    var LLine := (AY - GetRowHeaderRect.Top + ScrollTop) div FRowHeight;
    AddAxisItems(FieldOfRowLine(LLine));
  end
  else
  if PtInRect(GetColHeaderRect, LPt) then
  begin
    var LCol: Integer;
    var LRow: Integer;
    if BodyCellAt(AX, GetBodyRect.Top, LRow, LCol) then
    begin
      AddAxisItems(FieldOfColLine(LCol));
    end;
  end
  else
  if PtInRect(GetBodyRect, LPt) then
  begin
    var LRow: Integer;
    var LCol: Integer;
    if BodyCellAt(AX, AY, LRow, LCol) then
    begin
      { 값 표시 형식은 <b>측정 필드</b>의 성질이다 — 이 열이 어느 측정인지 엔진에 묻는다. }
      var LMeasures := FEngine.Fields.FieldsInArea(pvaValue);
      var LIdx := FEngine.MeasureOfColLine(LCol);
      if (LIdx >= 0) and (LIdx < Length(LMeasures)) then
      begin
        var LField := LMeasures[LIdx];
        AddShowAs(LField, SLang('pivot.menu.showas.normal'), psNormal);
        AddShowAs(LField, SLang('pivot.menu.showas.rowpercent'), psPercentOfRowTotal);
        AddShowAs(LField, SLang('pivot.menu.showas.colpercent'), psPercentOfColumnTotal);
        AddShowAs(LField, SLang('pivot.menu.showas.grandpercent'), psPercentOfGrandTotal);
        AddShowAs(LField, SLang('pivot.menu.showas.running'), psRunningTotal);
        AddShowAs(LField, SLang('pivot.menu.showas.rank'), psRank);
        LMenu.AddSeparator;

        AddFieldMoves(LField);
      end;

      if FEngine.DrillThroughEnabled then
      begin
        LMenu.AddItem(SLang('pivot.menu.drillthrough'),
          procedure(ASender: TObject)
          begin
            DrillThroughAt(LRow, LCol);
          end);
        LMenu.AddSeparator;
      end;
    end;
  end;

  LMenu.AddItem(SLang('pivot.menu.expand.all'),
    procedure(ASender: TObject)
    begin
      FEngine.ExpandAll;
    end);
  LMenu.AddItem(SLang('pivot.menu.collapse.all'),
    procedure(ASender: TObject)
    begin
      FEngine.CollapseAll;
    end);
  LMenu.AddSeparator;

  LMenu.AddItem(SLang('pivot.menu.refresh'),
    procedure(ASender: TObject)
    begin
      Refresh;
    end);
end;

procedure TPivotGrid.ShowPivotContextMenu(AX, AY: Integer; const AScreenPt: TPoint);
begin
  var LMenu := TPopupMenu.Create(nil);
  try
    FillPivotMenu(LMenu, AX, AY);

    if LMenu.Items.Count > 0 then
    begin
      LMenu.Popup(AScreenPt.X, AScreenPt.Y);
    end;
  finally
    { 주의: 추적 루프가 끝난 뒤에 해제한다 — Popup 은 닫힐 때까지 돌아오지 않는다. }
    LMenu.Free;
  end;
end;

function TPivotGrid.ShowsDefaultMenu: Boolean;
begin
  Result := False;
end;

function TPivotGrid.FillDefaultMenu(AMenu: TPopupMenu; const ASpot: TPoint): TObject;
begin
  Result := nil;
  FillPivotMenu(AMenu, ASpot.X, ASpot.Y);
end;

procedure TPivotGrid.ListCommands(AList: TControlCommands);

  procedure Add(const AId: string; ACommand: TPivotCommand; APlaces: TCommandPlaces; AField: TPivotActionField = pfRow);
  begin
    var LAction := TPivotAction.Create(nil);
    LAction.Command := ACommand;
    LAction.Field := AField;
    AList.Add(AId, LAction, APlaces);
  end;

begin
  Add('ExpandAll', pcExpandAll, [cpToolBar]);
  Add('CollapseAll', pcCollapseAll, [cpToolBar]);
  AList.Line;
  AList.OpenFolder('ShowAs', SLangDef('action.pivot.showas', '값 표시 형식'), 'calculator');
  Add('ShowNormal', pcShowNormal, [cpToolBar], pfValue);
  Add('ShowPercentOfRow', pcShowPercentOfRow, [cpToolBar], pfValue);
  Add('ShowPercentOfColumn', pcShowPercentOfColumn, [cpToolBar], pfValue);
  Add('ShowPercentOfTotal', pcShowPercentOfTotal, [cpToolBar], pfValue);
  Add('ShowRunningTotal', pcShowRunningTotal, [cpToolBar], pfValue);
  Add('ShowRank', pcShowRank, [cpToolBar], pfValue);
  AList.CloseFolder;
  Add('Refresh', pcRefresh, [cpToolBar]);
  AList.Line;
  AList.AddExport([exCsv, exXlsx, exHtml]);
  Add('SortRowsAscending', pcSortAscending, []);
  Add('SortRowsDescending', pcSortDescending, []);
  Add('SortColumnsAscending', pcSortAscending, [], pfColumn);
  Add('SortColumnsDescending', pcSortDescending, [], pfColumn);
  Add('SubtotalTop', pcSubtotalTop, []);
  Add('SubtotalBottom', pcSubtotalBottom, []);
  Add('SubtotalHidden', pcSubtotalHidden, []);
  Add('ToggleRow', pcToggleRow, []);
  Add('DrillThrough', pcDrillThrough, []);
end;

procedure TPivotGrid.Refresh;
begin
  { 큐브·레이아웃 재계산을 하나의 갱신 구간으로 묶는다 — 그렇지 않으면 RebuildCube 와
    RebuildLayout 이 각각 OnChanged 를 발생시켜 EngineChanged(UpdateScrollRange+Invalidate)
    가 중복 호출된다. EndUpdate 는 밀린 요청을 순차 수행한 뒤 OnChanged 를 한 번만 낸다. }
  FEngine.BeginUpdate;
  try
    { 주의: 배치가 비어 있으면 여기서 한 번 채운다 — 빈 표를 내놓고 사용자에게 알아서
      하라고 하지 않는다. 이미 배치돼 있으면 AutoLayout 이 스스로 빠진다. }
    if FAutoLayout then
    begin
      FEngine.AutoLayout;
    end;

    FEngine.RebuildCube;
    FEngine.RebuildLayout;
  finally
    FEngine.EndUpdate;
  end;
end;

procedure TPivotGrid.RemoveChangeListener(AHandler: TNotifyEvent);
begin
  if not Assigned(FChangeListeners) then
  begin
    Exit;
  end;

  for var I := FChangeListeners.Count - 1 downto 0 do
  begin
    if TMethod(FChangeListeners[I]) = TMethod(AHandler) then
    begin
      FChangeListeners.Delete(I);
    end;
  end;
end;

function TPivotGrid.ScreenRectOf(const AClientRect: TRect): TRect;
begin
  var LTopLeft := ClientToScreen(AClientRect.TopLeft);
  var LBottomRight := ClientToScreen(AClientRect.BottomRight);
  Result := TRect.Create(LTopLeft, LBottomRight);
end;

function TPivotGrid.ScrollViewportRect: TRect;
begin
  { 헤더가 차지하는 영역을 뺀 본문만 뷰포트로 삼는다 — 오버레이 스크롤바도 본문 가장자리에 붙는다. }
  Result := GetBodyRect;
end;

procedure TPivotGrid.SetSelectedCell(ARow, ACol: Integer);
begin
  FSelRow := ARow;
  FSelCol := ACol;

  var LContentLeft := ColContentLeft(ACol);
  var LContentTop := ARow * FRowHeight;

  ScrollIntoView(LContentLeft, LContentLeft + ColWidthOf(ACol), False);
  ScrollIntoView(LContentTop, LContentTop + FRowHeight, True);

  Invalidate;
end;

procedure TPivotGrid.SetSource(const AValue: IPivotDataSource);
begin
  FEngine.Source := AValue;
end;

function TPivotGrid.SelectedField(AArea: TPivotArea): TPivotField;
begin
  Result := nil;
  case AArea of
    pvaRow: Result := FieldOfRowLine(FSelRow);
    pvaColumn: Result := FieldOfColLine(FSelCol);
    pvaValue:
      if (FSelCol >= 0) and (FSelCol < FEngine.ColLineCount) then
      begin
        var LMeasures := FEngine.Fields.FieldsInArea(pvaValue);
        var LIndex := FEngine.MeasureOfColLine(FSelCol);
        if (LIndex >= 0) and (LIndex < Length(LMeasures)) then
        begin
          Result := LMeasures[LIndex];
        end;
      end;
  end;

  if Result = nil then
  begin
    var LFields := FEngine.Fields.FieldsInArea(AArea);
    if Length(LFields) = 1 then
    begin
      Result := LFields[0];
    end;
  end;
end;

function TPivotGrid.CanDrillThrough: Boolean;
begin
  Result := Assigned(FOnDrillThrough) and FEngine.DrillThroughEnabled and (FSelRow >= 0) and
    (FSelRow < FEngine.RowLineCount) and (FSelCol >= 0) and (FSelCol < FEngine.ColLineCount);
end;

procedure TPivotGrid.DrillThroughSelected;
begin
  if CanDrillThrough then
  begin
    DrillThroughAt(FSelRow, FSelCol);
  end;
end;

{ 고른 줄에서 펼치고 접을 묶음 — 자식이 없으면 부모. 없으면 nil. }
function TPivotGrid.SelectedParentRow: TPivotAxisNode;
begin
  Result := nil;
  if (FSelRow < 0) or (FSelRow >= FEngine.RowLineCount) then
  begin
    Exit;
  end;

  Result := FEngine.RowLine(FSelRow).Node;
  if Result.Children.Count = 0 then
  begin
    Result := Result.Parent;
  end;

  if Assigned(Result) and (Result.Level < 0) then
  begin
    Result := nil;
  end;
end;

function TPivotGrid.CanToggleSelectedRow: Boolean;
begin
  Result := Assigned(SelectedParentRow);
end;

procedure TPivotGrid.ToggleSelectedRow;
begin
  var LTarget := SelectedParentRow;
  if not Assigned(LTarget) then
  begin
    Exit;
  end;

  if LTarget.Expanded then
  begin
    FEngine.CollapseRow(FSelRow);
  end
  else
  begin
    FEngine.ExpandRow(FSelRow);
  end;
end;

procedure TPivotGrid.UpdateColWidthResize(AX: Integer);
begin
  var LMinWidth := MulDiv(CPIVOT_MIN_COL_W, CurrentPPI, 96);
  var LNewWidth := FResizeStartWidth + (AX - FResizeStartX);
  if LNewWidth < LMinWidth then
  begin
    LNewWidth := LMinWidth;
  end;

  if FResizeCol >= 0 then
  begin
    { 주의: 열마다 폭을 따로 기억한다. 경로로 저장하므로 접었다 펴도 그대로 따라온다. }
    FColWidths.AddOrSetValue(ColKeyOf(FResizeCol), LNewWidth);
  end
  else
  begin
    FColWidth := LNewWidth;
  end;

  UpdateScrollRange;
  Invalidate;
end;

procedure TPivotGrid.UpdateRowHeaderResize(AX: Integer);
begin
  var LMinWidth := MulDiv(CPIVOT_MIN_COL_W, CurrentPPI, 96);
  var LNewWidth := FResizeStartWidth + (AX - FResizeStartX);
  if LNewWidth < LMinWidth then
  begin
    LNewWidth := LMinWidth;
  end;

  FRowHeaderWidth := LNewWidth;
  Invalidate;
end;

procedure TPivotGrid.UpdateScrollRange;
begin
  { 열마다 폭이 다를 수 있으므로 누적 합을 쓴다. }
  RebuildColOffsets;
  SetContentSize(TotalColsWidth, FEngine.RowLineCount * FRowHeight);
end;

function TPivotGrid.UIARole: TUIARole;
begin
  Result := urDataGrid;
end;

function TPivotGrid.UIAName: string;
begin
  { 접근성 이름은 Hint(HTML 툴팁 → HelpText 로 별도 보고됨)가 아니라 평문 이름을 쓴다. }
  Result := Name;
end;

function TPivotGrid.UIAValue: string;
begin
  Result := '';
end;

function TPivotGrid.UIASelectionKey: NativeInt;
begin
  { 주의: 셀 선택이라 값이 <b>둘</b>이다 — 한쪽만 보면 같은 행에서 열만 옮길 때 조용해진다. }
  Result := (NativeInt(FSelRow) shl 32) or Cardinal(FSelCol);
end;

function TPivotGrid.UIAPatterns: TUIAPatterns;
begin
  { upGrid: IGridProvider 로 (행,열) 좌표 탐색을 지원한다.
    upScroll: TScrollControl 이 이미 IAccessibleScroll 을 구현하므로(상속) 프로바이더가
    Scroll 패턴을 부착할 수 있다.
    upSelection: 셀 요소가 upSelectionItem 을 광고하므로 컨테이너도 Selection 을 광고해야
    "선택된 셀 열거" 가 가능하다. }
  Result := [upGrid, upScroll, upSelection];
end;

function TPivotGrid.UIAEnabled: Boolean;
begin
  Result := Enabled;
end;

procedure TPivotGrid.UIAInvoke;
begin
  // Invoke 패턴 미지원 — 무동작.
end;

function TPivotGrid.UIAToggleState: TUIAToggle;
begin
  Result := utOff;
end;

procedure TPivotGrid.UIAToggle;
begin
  // Toggle 패턴 미지원 — 무동작.
end;

function TPivotGrid.UIAReadOnly: Boolean;
begin
  Result := True;
end;

procedure TPivotGrid.UIASetValue(const AValue: string);
begin
  // Value 패턴 미지원 — 무동작.
end;

function TPivotGrid.UIAElements: TUIAElements;
begin
  Result := nil;

  if (FEngine.RowLineCount = 0) or (FEngine.ColLineCount = 0) then
  begin
    Exit;
  end;

  var LBodyRect := GetBodyRect;
  var LRowHdrRect := GetRowHeaderRect;
  var LColHdrRect := GetColHeaderRect;

  var LFirstRow := ScrollTop div FRowHeight;
  var LLastRow := (ScrollTop + LBodyRect.Height) div FRowHeight;
  if LLastRow > FEngine.RowLineCount - 1 then
  begin
    LLastRow := FEngine.RowLineCount - 1;
  end;

  var LFirstCol := ColLineAtContentX(ScrollLeft);
  var LLastCol := ColLineAtContentX(ScrollLeft + LBodyRect.Width);
  if LLastCol > FEngine.ColLineCount - 1 then
  begin
    LLastCol := FEngine.ColLineCount - 1;
  end;

  var LMeasureFields := FEngine.Fields.FieldsInArea(pvaValue);
  var LList := TList<TUIAElement>.Create;
  try
    { 행 헤더 — 보이는 행 라인만. }
    for var LRow := LFirstRow to LLastRow do
    begin
      var LLine := FEngine.RowLine(LRow);
      var LTop := LRowHdrRect.Top + LRow * FRowHeight - ScrollTop;
      var LRect := Rect(LRowHdrRect.Left, LTop, LRowHdrRect.Right, LTop + FRowHeight);

      var LItem := Default(TUIAElement);
      LItem.Id := CUIA_PIVOT_ROWHDR + LRow;
      LItem.Role := urHeaderItem;
      LItem.Name := LLine.Node.Caption;
      if LItem.Name = '' then
      begin
        LItem.Name := Format('pivot.rowhdr.%d', [LRow]);
      end;
      LItem.Value := LItem.Name;
      LItem.Bounds := ScreenRectOf(LRect);
      LItem.Row := LRow;
      LItem.Col := -1;
      LItem.Level := LLine.Depth;
      LItem.ParentId := -1;
      LItem.Enabled := True;
      LItem.Expandable := LLine.Node.Children.Count > 0;
      LItem.Expanded := LLine.Node.Expanded;
      if LItem.Expandable then
      begin
        LItem.Patterns := [upExpandCollapse];
      end;
      LList.Add(LItem);
    end;

    { 열 헤더 — 보이는 열 라인만. }
    for var LCol := LFirstCol to LLastCol do
    begin
      var LColNode := FEngine.ColLine(LCol).Node;
      var LLeft := LColHdrRect.Left + ColContentLeft(LCol) - ScrollLeft;
      var LRect := Rect(LLeft, LColHdrRect.Top, LLeft + ColWidthOf(LCol), LColHdrRect.Bottom);

      var LItem := Default(TUIAElement);
      LItem.Id := CUIA_PIVOT_COLHDR + LCol;
      LItem.Role := urHeaderItem;
      LItem.Name := LColNode.Caption;
      if LItem.Name = '' then
      begin
        LItem.Name := Format('pivot.colhdr.%d', [LCol]);
      end;
      LItem.Value := LItem.Name;
      LItem.Bounds := ScreenRectOf(LRect);
      LItem.Row := -1;
      LItem.Col := LCol;
      LItem.Level := LColNode.Level;
      LItem.ParentId := -1;
      LItem.Enabled := True;
      LItem.Expandable := LColNode.Children.Count > 0;
      LItem.Expanded := LColNode.Expanded;
      if LItem.Expandable then
      begin
        LItem.Patterns := [upExpandCollapse];
      end;
      LList.Add(LItem);
    end;

    { 셀 — 보이는 행×열 교차만(전체를 내면 수만 개가 된다). Id 충돌 방지 근거는
      CUIA_PIVOT_CELL_STEP 선언부 주석 참조. RowLineCount 가 CUIA_PIVOT_MAX_ROWLINE 을
      넘으면 셀 Id 가 Integer 를 넘겨 랩할 수 있으므로 셀 요소만 생략한다(행·열 헤더는
      위에서 이미 방출됨 — 접근성이 통째로 죽지 않는다). }
    if FEngine.RowLineCount > CUIA_PIVOT_MAX_ROWLINE then
    begin
      if not FUiaCellLimitLogged then
      begin
        TLog.Instance.Warn(Format(
          '피벗 그리드 행 라인 수(%d)가 UIA 셀 Id 안전 상한(%d)을 초과해 셀 접근성 요소를 생략합니다.',
          [FEngine.RowLineCount, CUIA_PIVOT_MAX_ROWLINE]), 'PIVOT');
        FUiaCellLimitLogged := True;
      end;
    end
    else
    begin
      for var LRow := LFirstRow to LLastRow do
      begin
        for var LCol := LFirstCol to LLastCol do
        begin
          var LItem := Default(TUIAElement);
          LItem.Id := CUIA_PIVOT_CELL + LRow * CUIA_PIVOT_CELL_STEP + LCol;
          LItem.Role := urDataItem;
          LItem.Name := FormatCellValue(LRow, LCol, LMeasureFields);
          if LItem.Name = '' then
          begin
            LItem.Name := Format('pivot.cell.%d.%d', [LRow, LCol]);
          end;
          LItem.Value := LItem.Name;
          LItem.Bounds := ScreenRectOf(CellRectOf(LRow, LCol));
          LItem.Row := LRow;
          LItem.Col := LCol;
          LItem.Level := -1;
          LItem.ParentId := -1;
          LItem.Enabled := True;
          LItem.Selected := (LRow = FSelRow) and (LCol = FSelCol);
          LItem.Patterns := [upInvoke, upSelectionItem];
          LList.Add(LItem);
        end;
      end;
    end;

    Result := LList.ToArray;
  finally
    LList.Free;
  end;
end;

procedure TPivotGrid.UIAElementInvoke(const AId: Integer);
begin
  if AId < CUIA_PIVOT_CELL then
  begin
    Exit;
  end;

  var LOffset := AId - CUIA_PIVOT_CELL;
  var LRow := LOffset div CUIA_PIVOT_CELL_STEP;
  var LCol := LOffset mod CUIA_PIVOT_CELL_STEP;

  if (LRow < 0) or (LRow >= FEngine.RowLineCount) or (LCol < 0) or (LCol >= FEngine.ColLineCount) then
  begin
    Exit;
  end;

  DrillThroughAt(LRow, LCol);
end;

procedure TPivotGrid.UIAElementSelect(const AId: Integer);
begin
  if AId < CUIA_PIVOT_CELL then
  begin
    Exit;
  end;

  var LOffset := AId - CUIA_PIVOT_CELL;
  var LRow := LOffset div CUIA_PIVOT_CELL_STEP;
  var LCol := LOffset mod CUIA_PIVOT_CELL_STEP;

  if (LRow < 0) or (LRow >= FEngine.RowLineCount) or (LCol < 0) or (LCol >= FEngine.ColLineCount) then
  begin
    Exit;
  end;

  SetSelectedCell(LRow, LCol);
end;

procedure TPivotGrid.UIAElementExpand(const AId: Integer; AExpand: Boolean);
begin
  { 대역 하한만 보고 큰 값부터 캐스케이드로 내려가면, 대역이 겹치는 상황(상수를 잘못
    바꾸는 등)에서 행 헤더 Id 가 열 헤더로 오판되는 사고가 조용히 재발할 수 있다
    (Task 11 리뷰에서 실제로 발생). 그래서 각 대역을 [하한, 다음 대역 시작) 범위로
    명시적으로 검사한다 — 나중에 상수 하나만 바뀌어도 다른 대역과 겹치는 순간 이
    조건 자체가 거짓이 되어 자연히 무시(Exit)되지, 엉뚱한 분기로 새지 않는다. }
  if (AId >= CUIA_PIVOT_COLHDR) and (AId < CUIA_PIVOT_CELL) then
  begin
    var LCol := AId - CUIA_PIVOT_COLHDR;
    if AExpand then
    begin
      FEngine.ExpandCol(LCol);
    end
    else
    begin
      FEngine.CollapseCol(LCol);
    end;

    Exit;
  end;

  if (AId >= CUIA_PIVOT_ROWHDR) and (AId < CUIA_PIVOT_COLHDR) then
  begin
    var LRow := AId - CUIA_PIVOT_ROWHDR;
    if AExpand then
    begin
      FEngine.ExpandRow(LRow);
    end
    else
    begin
      FEngine.CollapseRow(LRow);
    end;
  end;
end;

function TPivotGrid.UIASelected: Boolean;
begin
  Result := False;
end;

procedure TPivotGrid.UIASelectSelf;
begin
  // 선택 항목형 컨트롤 아님.
end;

procedure TPivotGrid.UIAElementToggle(const AId: Integer);
begin
  // 체크박스형 요소 없음 — 무동작.
end;

function TPivotGrid.UIARange: TUIARange;
begin
  Result := Default(TUIARange);
end;

procedure TPivotGrid.UIARangeSetValue(const AValue: Double);
begin
  // RangeValue 패턴 미지원 — 무동작.
end;

function TPivotGrid.UIAExpanded: Boolean;
begin
  Result := False;
end;

procedure TPivotGrid.UIAExpandSelf(const AExpand: Boolean);
begin
  // ExpandCollapse 패턴 미지원 — 무동작.
end;
{$ENDREGION}

{$REGION 'TPivotExportSource'}
{ 집계값을 구분 기호 없는 수로. 수가 아니면 있는 그대로 }
function PlainPivotValue(const AValue: Variant): string;
begin
  if VarIsNull(AValue) or VarIsEmpty(AValue) then
  begin
    Exit('');
  end;

  Result := VarToStr(AValue);
  var LNumber: TDecimal;
  if VarIsType(AValue, varCurrency) then
  begin
    Result := TDecimal(Currency(AValue)).ToString;
  end
  else
  if (VarIsNumeric(AValue) or VarIsCustom(AValue)) and TryReadNumber(Result, LNumber) then
  begin
    Result := LNumber.ToString;
  end;
end;

constructor TPivotExportSource.Create(AGrid: TPivotGrid; AShown: Boolean);
begin
  inherited Create;

  FShown := AShown;

  FCursor := -1;

  var LRowFields := AGrid.Engine.Fields.FieldsInArea(pvaRow);
  var LCaptions: TArray<string>;
  SetLength(LCaptions, Length(LRowFields));
  for var I := 0 to High(LRowFields) do
  begin
    LCaptions[I] := LRowFields[I].DisplayCaption;
  end;

  var LColCount := AGrid.Engine.ColLineCount;
  SetLength(FColumnNames, 1 + LColCount);
  FColumnNames[0] := string.Join(' / ', LCaptions);

  for var LCol := 0 to LColCount - 1 do
  begin
    FColumnNames[LCol + 1] := AGrid.Engine.ColLine(LCol).Node.Caption;
  end;

  var LMeasureFields := AGrid.Engine.Fields.FieldsInArea(pvaValue);
  var LRowCount := AGrid.Engine.RowLineCount;
  SetLength(FRows, LRowCount);

  for var LRow := 0 to LRowCount - 1 do
  begin
    SetLength(FRows[LRow], 1 + LColCount);
    FRows[LRow][0] := AGrid.Engine.RowLine(LRow).Node.Caption;

    for var LCol := 0 to LColCount - 1 do
    begin
      FRows[LRow][LCol + 1] := if AShown then AGrid.FormatCellValue(LRow, LCol, LMeasureFields)
        else PlainPivotValue(AGrid.Engine.GetDisplayValue(LRow, LCol));
    end;
  end;
end;

function TPivotExportSource.ColumnCount: Integer;
begin
  Result := Length(FColumnNames);
end;

function TPivotExportSource.ColumnName(AIndex: Integer): string;
begin
  Result := FColumnNames[AIndex];
end;

function TPivotExportSource.ColumnType(AIndex: Integer): TExportColType;
begin
  { 첫 열은 행 머리글이다. 서식을 입힌 글(천단위 구분·통화 기호 등)은 수로 되읽지 않는다 }
  Result := if FShown or (AIndex = 0) then ectText else ectFloat;
end;

function TPivotExportSource.IsNull(AIndex: Integer): Boolean;
begin
  Result := FRows[FCursor][AIndex] = '';
end;

function TPivotExportSource.MoveNext: Boolean;
begin
  Inc(FCursor);
  Result := FCursor < Length(FRows);
end;

procedure TPivotExportSource.Reset;
begin
  FCursor := -1;
end;

function TPivotExportSource.Value(AIndex: Integer): string;
begin
  Result := FRows[FCursor][AIndex];
end;
{$ENDREGION}

{$REGION 'TPivotGrid (새로 고침·내보내기)'}
function TPivotGrid.CanView(ACommand: TViewCommand): Boolean;
begin
  Result := (ACommand = vwRefresh) or ((ACommand in [vwExpandAll, vwCollapseAll]) and (FEngine.RowLineCount > 0));
end;

procedure TPivotGrid.ExecuteView(ACommand: TViewCommand);
begin
  case ACommand of
    vwRefresh:
      Refresh;
    vwExpandAll:
      FEngine.ExpandAll;
    vwCollapseAll:
      FEngine.CollapseAll;
  end;
end;

function TPivotGrid.CanExport(AFormat: TExportFormat): Boolean;
begin
  Result := AFormat in [exCsv, exHtml, exXlsx];
end;

procedure TPivotGrid.ExportFile(AFormat: TExportFormat; const AFileName: string);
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

end.
