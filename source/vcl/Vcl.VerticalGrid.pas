/// <summary>
///   Grid where rows are fields and columns are records. It spreads sideways as records increase.
/// </summary>
/// <remarks>
///   Warning: it does not inherit the horizontal grid. <c>TCustomGrid</c> has the premise "row = record" built
///   into sorting, grouping, filtering and the aggregate footer, so flipping the axes means more to block than
///   inheritance gives. It follows the precedent of the object inspector, which by the same judgment implemented
///   its own on top of <c>TScrollControl</c>.
///
///   <para>Instead, what can be reused is reused as is — the five in-place editors (<c>IGridInplaceEditor</c>), the
///   D2D canvas, theme tokens and the scroll control.</para>
///
///   <para>It has two uses. <c>vlsSingleRecord</c> spreads vertically a record with so many fields that a
///   horizontal grid cannot hold it on one screen, and <c>vlsMultiRecord</c> places a few records side by side to
///   compare field by field.</para>
/// </remarks>
unit Vcl.VerticalGrid;

interface

{$REGION 'uses'}
uses
  Vcl.ControlCommands,
  Vcl.Base.Controls,
  Vcl.EditTarget,
  Vcl.ActionTargets,
  System.Types,
  System.Classes,
  System.SysUtils,
  System.Math,
  System.UITypes,
  Winapi.Windows,
  Vcl.WinControls,
  Vcl.Controls,
  Vcl.Direct2D,
  Vcl.Glyphs,
  Vcl.ScrollControl,
  Vcl.Themes,
  Vcl.UIAProvider,
  Vcl.Grid,
  Vcl.Color;
{$ENDREGION}

type
  TCustomVerticalGrid = class;

  /// <summary>How many value columns to show.</summary>
  TVertLayoutStyle = (
    /// <summary>One value column — detail of the current record.</summary>
    vlsSingleRecord,
    /// <summary>N value columns — compare records side by side.</summary>
    vlsMultiRecord
  );

  /// <summary>Where cell values come from.</summary>
  TVertDataMode = (
    /// <summary>The control holds them in an internal array (<c>Cells</c>).</summary>
    vdmManual,
    /// <summary>Asked with <c>OnGetCellText</c> every time it draws.</summary>
    vdmVirtual
  );

  TGetVertCellTextEvent = procedure(ASender: TObject; ARow, ARecord: Integer;
    var AText: string) of object;
  TSetVertCellTextEvent = procedure(ASender: TObject; ARow, ARecord: Integer;
    const AText: string) of object;
  TGetRecordCaptionEvent = procedure(ASender: TObject; ARecord: Integer;
    var ACaption: string) of object;

  /// <summary>One row of the vertical grid — corresponds to a column of the horizontal grid.</summary>
  /// <remarks>
  ///   The property names are deliberately the same as <see cref="TGridColumn"/>, so that someone who used the
  ///   horizontal grid does not have to learn the same concept again under another name.
  /// </remarks>
  TVertGridRow = class(TCollectionItem)
  private
    FAlignment: TAlignment;
    FCategory: string;
    FColumnType: TColumnType;
    FDataField: string;
    FDisplayFormat: string;
    FEditMask: string;
    FEditorKind: TEditorKind;
    FHeight: Integer;
    FIncrement: Double;
    FLookupList: TStrings;
    FLimits: TCellLimits;
    FPickList: TStrings;
    FReadOnly: Boolean;
    FTitle: string;
    FVisible: Boolean;
    function  GetMaxValue: Double;
    function  GetMinValue: Double;
    function  IsMaxValueStored: Boolean;
    function  IsMinValueStored: Boolean;
    procedure SetMaxValue(AValue: Double);
    procedure SetMinValue(AValue: Double);
    procedure SetCategory(const AValue: string);
    procedure SetDisplayFormat(const AValue: string);
    procedure SetHeight(AValue: Integer);
    procedure SetLookupList(AValue: TStrings);
    procedure SetPickList(AValue: TStrings);
    procedure SetTitle(const AValue: string);
    procedure SetVisible(AValue: Boolean);
  protected
    function  GetDisplayName: string; override;
  public
    constructor Create(ACollection: TCollection); override;
    destructor Destroy; override;

    procedure Assign(ASource: TPersistent); override;
    procedure SetIndex(AValue: Integer); override;
    /// <summary>Moves this row into a context for the in-place editor.</summary>
    /// <returns>A value bundle holding only the properties the editor reads.</returns>
    function  ToEditContext: TInplaceEditContext;
  published
    /// <summary>Horizontal alignment of value cells.</summary>
    property Alignment: TAlignment read FAlignment write FAlignment default taLeftJustify;
    /// <summary>Category this row belongs to. Rows with the same string are grouped together. Empty means no
/// category.</summary>
    property Category: string read FCategory write SetCategory;
    /// <summary>Logical type used for display and editing.</summary>
    property ColumnType: TColumnType read FColumnType write FColumnType default ctText;
    /// <summary>Name of the dataset field to bind (<c>TDBVerticalGrid</c> only).</summary>
    property DataField: string read FDataField write FDataField;
    /// <summary>Display format (FormatFloat/FormatDateTime pattern). Raw text if empty.</summary>
    /// <remarks>Used when <see cref="ColumnType"/> is <c>ctNumber</c> or <c>ctDate</c>. Unformatted values go to
    ///   copying and files.</remarks>
    property DisplayFormat: string read FDisplayFormat write SetDisplayFormat;
    /// <summary>Edit mask (TMaskEdit format). Free input if empty.</summary>
    property EditMask: string read FEditMask write FEditMask;
    /// <summary>Kind of cell editor.</summary>
    property EditorKind: TEditorKind read FEditorKind write FEditorKind default ekText;
    /// <summary>Height of this row (96 DPI logical value). If 0, <c>DefaultRowHeight</c> is used.</summary>
    property Height: Integer read FHeight write SetHeight default 0;
    /// <summary>Increment step of ekSpin.</summary>
    property Increment: Double read FIncrement write FIncrement;
    /// <summary>Stored value → display value mapping (one <c>code=name</c> per line).</summary>
    property LookupList: TStrings read FLookupList write SetLookupList;
    /// <summary>Maximum of ekSpin. Enforced only when set (same as <see cref="TGridColumn.MaxValue"/>).</summary>
    property MaxValue: Double read GetMaxValue write SetMaxValue stored IsMaxValueStored;
    /// <summary>Minimum of ekSpin. Enforced only when set.</summary>
    property MinValue: Double read GetMinValue write SetMinValue stored IsMinValueStored;
    /// <summary>Selection list of ekCombo/ekDropDown.</summary>
    property PickList: TStrings read FPickList write SetPickList;
    /// <summary>Whether editing is forbidden.</summary>
    property ReadOnly: Boolean read FReadOnly write FReadOnly default False;
    /// <summary>Row name shown in the left fixed column.</summary>
    property Title: string read FTitle write SetTitle;
    /// <summary>Whether to show it on screen.</summary>
    property Visible: Boolean read FVisible write SetVisible default True;
  end;

  /// <summary>Row collection of the vertical grid.</summary>
  TVertGridRows = class(TControlOwnedCollection)
  private
    function  GetItem(AIndex: Integer): TVertGridRow;
    procedure SetItem(AIndex: Integer; AValue: TVertGridRow);
  protected
    procedure Notify(AItem: TCollectionItem; AAction: TCollectionNotification); override;
    procedure Update(AItem: TCollectionItem); override;
  public
    /// <summary>Creates the collection.</summary>
    /// <param name="AOwner">Owning grid.</param>
    constructor Create(AOwner: TCustomVerticalGrid);

    /// <summary>Adds an empty row.</summary>
    function Add: TVertGridRow;
    /// <summary>Adds a row.</summary>
    /// <param name="ATitle">Row name.</param>
    /// <param name="ADataField">Field name to bind (optional).</param>
    /// <returns>The added row.</returns>
    function AddRow(const ATitle: string; const ADataField: string = ''): TVertGridRow;

    /// <summary>Accesses a row by index.</summary>
    property Items[AIndex: Integer]: TVertGridRow read GetItem write SetItem; default;
  end;

  /// <summary>Implementation body of the vertical grid.</summary>
  TCustomVerticalGrid = class(TScrollControl, IAccessibleControl, IEditTarget, IExportTarget, ICommandProvider)
  strict private
    FDefaultPopupMenu: Boolean;
    /// <summary>
    ///   Names of the collapsed categories.
    /// </summary>
    /// <remarks>
    ///   Warning: the control must hold them, not the rows. Held on rows, the rows of one category would disagree on
    ///   the collapsed state, making a half collapsed category.
    /// </remarks>
    FCollapsed: TStringList;
    /// <summary>Category names met in display order. Negative display lines point here.</summary>
    FCategoryNames: TStringList;
    FActiveEditor: IGridInplaceEditor;
    FDataMode: TVertDataMode;
    FDefaultRowHeight: Integer;
    /// <summary>Record column being edited. -1 if not editing.</summary>
    FEditRecord: Integer;
    { The next EndEdit(True) only writes the value and leaves the editor open (FinishEdit in place) }
    FEditorStays: Boolean;
    { Someone tried to end editing while the value was being written }
    FEditEnded: Boolean;
    FTypedKeptBack: Boolean;   // focus is leaving because of Cancel - leave the cell being edited as is
    FEditInitial: string;      // value the editor showed on opening
    /// <summary>Row index being edited. -1 if not editing.</summary>
    FEditRow: Integer;
    FInplaceEditors: array[TEditorKind] of IGridInplaceEditor;
    FHeaderWidth: Integer;
    FLayoutStyle: TVertLayoutStyle;
    FRecordCount: Integer;
    FRecordHeaderHeight: Integer;
    FRecordIndex: Integer;
    { Whether the last pressed spot was a value cell — decides whether double clicking opens editing of that cell. }
    FClickedCell: Boolean;
    FRecordWidth: Integer;
    FRow: Integer;
    FReadOnly: Boolean;
    FRows: TVertGridRows;
    FShowCategories: Boolean;
    FShowRecordHeader: Boolean;
    /// <summary>Value storage of manual mode. In <c>[row index][record]</c> order.</summary>
    FValues: TArray<TArray<string>>;
    /// <summary>List of lines to draw on screen. 0 or more is a row index, negative is a category line (next
/// task).</summary>
    FVisibleRows: TArray<Integer>;
    FVisibleValid: Boolean;

    FOnGetCellText: TGetVertCellTextEvent;
    FOnGetRecordCaption: TGetRecordCaptionEvent;
    FOnSetCellText: TSetVertCellTextEvent;
    /// <summary>Makes the five editors in advance (one per kind, reused).</summary>
    procedure CreateInplaceEditors;
    procedure EditorExit(ASender: TObject);
    function  FinishEditor: Boolean;
    { Puts in and closes. If it cannot be put in, discards and closes }
    procedure CloseEdit;
    procedure EditorKeyDown(ASender: TObject; var AKey: Word; AShift: TShiftState);
    function  GetCells(ARow, ARecord: Integer): string;
    procedure SetCells(ARow, ARecord: Integer; const AValue: string);
    procedure SetDefaultRowHeight(AValue: Integer);
    procedure SetHeaderWidth(AValue: Integer);
    procedure SetLayoutStyle(AValue: TVertLayoutStyle);
    procedure SetRecordCount(AValue: Integer);
    procedure SetRecordHeaderHeight(AValue: Integer);
    procedure SetRecordIndex(AValue: Integer);
    { Lookup row — goes back and forth between the stored value (code) and the name shown on screen. If not in the
  mapping, the received text stays as is. }
    function  LookupDisplayOf(ARow: TVertGridRow; const ACode: string): string;
    function  LookupCodeOf(ARow: TVertGridRow; const AEditor: IGridInplaceEditor; const AText: string): string;
    { Moves the current row by ADelta among the visible rows (skipping category lines). }
    procedure MoveCurrentRow(ADelta: Integer);
    procedure SetRecordWidth(AValue: Integer);
    procedure SetRow(AValue: Integer);
    procedure SetRows(AValue: TVertGridRows);
    procedure SetShowCategories(AValue: Boolean);
    procedure SetShowRecordHeader(AValue: Boolean);
  protected
    { Whether rows are written to the form file }
    function  IsRowsStored: Boolean; virtual;
    { What to give the editor that opens the cell of this row. The data grid adds the field's range }
    function  EditContext(ARow: Integer): TInplaceEditContext; virtual;
    /// <summary>Row at that point during design.</summary>
    function  DesignItemAt(AX, AY: Integer): TPersistent; override;
    /// <summary>Scales a 96 DPI logical value to the current DPI.</summary>
    /// <param name="AValue">Value based on 96 DPI.</param>
    /// <returns>Device pixel value.</returns>
    function  Scaled96(AValue: Integer): Integer;
    /// <summary>Width of the left fixed column (device pixels).</summary>
    function  ScaledHeaderWidth: Integer;
    /// <summary>Width of one value column (device pixels).</summary>
    function  ScaledRecordWidth: Integer;
    /// <summary>Record header height (device pixels). 0 if not shown.</summary>
    function  ScaledRecordHeaderHeight: Integer;
    /// <summary>Y where the value area starts (below the record header).</summary>
    function  ContentTop: Integer;

    /// <summary>Rebuilds the display line list (reflecting hidden rows).</summary>
    procedure RebuildVisible; virtual;
    /// <summary>Invalidates the display line list — rebuilt on the next access.</summary>
    procedure InvalidateVisible;
    /// <summary>Ensures the display line list is valid.</summary>
    procedure EnsureVisible;
    /// <summary>How many lines in the order visible on screen.</summary>
    function  VisibleRowCount: Integer;
    /// <summary>Row object of line <paramref name="AIndex"/> in display order. nil if none.</summary>
    /// <param name="AIndex">0-based display order.</param>
    function  VisibleRow(AIndex: Integer): TVertGridRow;
    /// <summary>Height (device pixels) of line <paramref name="AIndex"/> in display order.</summary>
    /// <param name="AIndex">0-based display order.</param>
    function  VisibleRowHeight(AIndex: Integer): Integer;
    /// <summary>Top Y (scroll applied) of line <paramref name="AIndex"/> in display order.</summary>
    /// <param name="AIndex">0-based display order.</param>
    function  VisibleRowTop(AIndex: Integer): Integer;
    /// <summary>Display line number at a Y coordinate. -1 if none.</summary>
    /// <param name="AY">Control coordinate Y.</param>
    function  VisibleRowAt(AY: Integer): Integer;
    /// <summary>Gets a row by row collection index. nil if out of range.</summary>
    /// <param name="AIndex">0-based row index.</param>
    function  RowAt(AIndex: Integer): TVertGridRow;
    /// <summary>Whether line <paramref name="AIndex"/> in display order is a category line.</summary>
    /// <param name="AIndex">0-based display order.</param>
    function  IsCategoryRow(AIndex: Integer): Boolean;
    /// <summary>Name of the category line at <paramref name="AIndex"/> in display order. An empty string if it is not a
/// category line.</summary>
    /// <param name="AIndex">0-based display order.</param>
    function  CategoryNameAt(AIndex: Integer): string;
    /// <summary>Area of the collapse glyph of a category line.</summary>
    /// <param name="ARect">Whole area of the category line.</param>
    function  CategoryGlyphRect(const ARect: TRect): TRect;
    /// <summary>Record column number at an X coordinate. -1 if it is the fixed column or none.</summary>
    /// <param name="AX">Control coordinate X.</param>
    function  RecordAt(AX: Integer): Integer;
    /// <summary>Left X of a record column (horizontal scroll applied).</summary>
    /// <param name="ARecord">0-based record column.</param>
    function  RecordLeft(ARecord: Integer): Integer;
    /// <summary>Number of value columns actually drawn — 1 in single mode.</summary>
    function  EffectiveRecordCount: Integer;
    /// <summary>Area of one cell. An empty rectangle if it cannot be drawn.</summary>
    /// <param name="ARow">0-based row index (not display order).</param>
    /// <param name="ARecord">0-based record column.</param>
    function  CellRect(ARow, ARecord: Integer): TRect;

    /// <summary>Gets cell text. Derived classes override it to read from their source.</summary>
    /// <param name="ARow">0-based row index.</param>
    /// <param name="ARecord">0-based record column.</param>
    function  GetCellText(ARow, ARecord: Integer): string; virtual;
    /// <summary>Reads the value of the field the box shows.</summary>
    /// <param name="ARow">0-based row index.</param>
    /// <param name="ARecord">0-based record column.</param>
    /// <param name="AValue">Value read.</param>
    /// <returns>If False (default), the text of the box is itself the value.</returns>
    function  ReadCellValue(ARow, ARecord: Integer; out AValue: TGridCellValue): Boolean; virtual;
    /// <summary>Format already applied to the text of the box. For the data grid, the field's
/// <c>DisplayFormat</c>.</summary>
    /// <param name="ARow">0-based row index.</param>
    function  ShownFormat(ARow: Integer): string; virtual;
    /// <summary>Text drawn on screen: a lookup as its name, numbers and dates with the row's
/// <c>DisplayFormat</c>.</summary>
    /// <param name="ARow">0-based row index.</param>
    /// <param name="ARecord">0-based record column.</param>
    function  GetDisplayText(ARow, ARecord: Integer): string;
    /// <summary>Text for copying or writing to a file: for number and date fields the unformatted value, otherwise the
/// text of the box.</summary>
    /// <param name="ARow">0-based row index.</param>
    /// <param name="ARecord">0-based record column.</param>
    /// <param name="ADecimalPoint">Decimal point.</param>
    function  GetValueText(ARow, ARecord: Integer; ADecimalPoint: Char = '.'): string;
    /// <summary>Writes cell text. Derived classes override it to apply it to their source.</summary>
    /// <param name="ARow">0-based row index.</param>
    /// <param name="ARecord">0-based record column.</param>
    /// <param name="AText">Value to write.</param>
    procedure SetCellText(ARow, ARecord: Integer; const AText: string); virtual;
    /// <summary>Caption of a record column.</summary>
    /// <param name="ARecord">0-based record column.</param>
    function  GetRecordCaption(ARecord: Integer): string; virtual;
    /// <summary>Tells the scroll control the content size.</summary>
    procedure UpdateContentSize;

    procedure PaintCategoryRow(AIndex: Integer; const ARect: TRect); virtual;
    procedure PaintCaptionCell(ARow: TVertGridRow; const ARect: TRect); virtual;
    procedure PaintValueCell(ARow: TVertGridRow; ARowIndex, ARecord: Integer;
      const ARect: TRect); virtual;
    procedure PaintRecordHeader; virtual;
    procedure PaintVisibleRow(AIndex, AY, AHeight: Integer); virtual;

    { IAccessibleControl — one cell is one element. Follows the same convention as the other ~73 D2D controls. }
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
    /// <summary>
    ///   Combines row and record into one element Id.
    /// </summary>
    /// <remarks>
    ///   Warning: using only one of them, RuntimeIds collide when there are several columns and a screen reader sees
    ///   different cells as the same element. A category line has no record, so give -1 as <c>ARecord</c>.
    /// </remarks>
    /// <param name="AVisibleIndex">0-based display order.</param>
    /// <param name="ARecord">0-based record column. -1 for a category line.</param>
    /// <returns>Element Id.</returns>
    function  CellElementId(AVisibleIndex, ARecord: Integer): Integer;

    procedure ChangeScale(M, D: Integer; isDpiChange: Boolean); override;
    procedure DblClick; override;
    procedure DoPaintD2D(ACanvas: TD2DCanvas); override;
    procedure KeyDown(var Key: Word; Shift: TShiftState); override;
    function  ScrollViewportRect: TRect; override;
    function  ArrowKeysMoveSelection: Boolean; override;
    procedure MouseDown(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer); override;
    procedure Resize; override;
    procedure Scrolled; override;
    function  TakesChildKey(AFrom: Vcl.Base.Controls.TControl; AKey: Word; AShift: TShiftState): Boolean; override;
  public
    function  HoldsTyped: Boolean; override;
    procedure KeepBackTyped(AOn: Boolean); override;
    procedure DropTyped; override;
    { Does the editor's text differ from when opened }
    function  EditorChanged: Boolean;
    { The record was cancelled - the cell being edited is discarded too }
    procedure RecordCancelled;
    /// <summary>Commits the box being edited. False means what was typed did not become a value and the editor
/// remains.</summary>
    function  FinishEdit: Boolean; override;
    /// <summary>See <see cref="Vcl.Base.Controls.TControl.InputUnread"/>.</summary>
    function InputUnread(out AReason: string): Boolean; override;
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;

    /// <summary>
    ///   Starts editing the given cell.
    /// </summary>
    /// <param name="ARow">0-based row index.</param>
    /// <param name="ARecord">0-based record column.</param>
    /// <returns>True if the editor appeared. False if read-only or there is no editor.</returns>
    function  BeginEdit(ARow, ARecord: Integer): Boolean;
    /// <summary>
    ///   Ends editing.
    /// </summary>
    /// <param name="AAccept">True applies the editor value to the cell.</param>
    procedure EndEdit(AAccept: Boolean);
    /// <summary>A row is about to be deleted — removes that row's values together and takes back the editing if in
/// progress. The row collection calls it.</summary>
    /// <param name="ARow">Index of the row to be deleted.</param>
    procedure RowRemoving(ARow: Integer);
    /// <summary>When a row changes place, adjusts the values keyed by row number and the current row together. The row
/// calls it.</summary>
    /// <param name="AFrom">Index before the change.</param>
    /// <param name="ATo">Index after the change.</param>
    procedure RowMoved(AFrom, ATo: Integer);
    /// <summary>
    ///   Puts the one cell value now picked on the clipboard. Same as <c>Ctrl+C</c>.
    /// </summary>
    /// <remarks>
    ///   Warning: the siblings (<c>TGrid</c>, <c>TListView</c>, <c>TTreeList</c>) all have it, but only this control
    ///   lacked it, so not even one value could be copied.
    ///   <para>To take the whole table use <see cref="CopyAllToClipboard"/>.</para>
    /// </remarks>
    procedure CopyToClipboard;
    // IEditTarget — copy only.
    /// <summary>True if cutting is possible.</summary>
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
    /// <summary>Whether it can be exported in this format (IExportTarget).</summary>
    function  CanExport(AFormat: TExportFormat): Boolean;
    /// <summary>Exports to a file (IExportTarget).</summary>
    procedure ExportFile(AFormat: TExportFormat; const AFileName: string);
    /// <summary>
    ///   Puts the whole table on the clipboard as tab separated text (pastes into Excel as is).
    /// </summary>
    /// <remarks>
    ///   The first column is the row title, and the following columns are records (several with
    ///   <c>vlsMultiRecord</c>).
    ///   Warning: rows of collapsed categories and hidden rows are not included — if values not on screen came along
    ///   one could not know what was copied.
    ///   <para>Warning: category heading lines are not included — a line without values would misalign the
    ///   table.</para>
    /// </remarks>
    procedure CopyAllToClipboard;
    /// <summary>
    ///   Exports the table now visible to a file. The range included is the same as
    ///   <see cref="CopyAllToClipboard"/>.
    /// </summary>
    /// <remarks>
    ///   Warning: the axes are flipped, so "what is a column" has to be decided — here the row title is the first
    ///   column and the records are the columns after it. It has the same shape as the screen, so one can tell at
    ///   once from the exported file what was taken out.
    ///   <para>The format uses registered names (csv, tsv, html, json, markdown, sql, xlsx).</para>
    ///   Warning: <c>'sql'</c> does not know the connection, so it writes ANSI defaults (<c>"</c> quoting,
    ///   backslash as is, BLOB as <c>X'..'</c>). For a file to load into MySQL or MariaDB, call <c>TDataExport</c>
    ///   directly with options that turn on <c>BackslashEscape</c> — loaded as is, a value ending in <c>\</c> eats
    ///   the closing quote.
    /// </remarks>
    /// <param name="AFormat">Format name.</param>
    /// <param name="AFileName">File path to save.</param>
    procedure ExportTo(const AFormat, AFileName: string);
    /// <summary>Exports the table now visible as CSV.</summary>
    procedure ExportToCSV(const AFileName: string);
    /// <summary>Exports the table now visible as an HTML table.</summary>
    procedure ExportToHtml(const AFileName: string);
    /// <summary>Exports the table now visible as one Excel (.xlsx) sheet.</summary>
    procedure ExportToXlsx(const AFileName: string);
    /// <summary>Whether editing is in progress.</summary>
    function  IsEditing: Boolean;

    /// <summary>Whether a category is collapsed.</summary>
    /// <param name="ACategory">Category name (case ignored).</param>
    /// <returns>True if collapsed.</returns>
    function  IsCategoryCollapsed(const ACategory: string): Boolean;
    /// <summary>Fills the list of commands offered in the toolbar and default menu (<c>ICommandProvider</c>).</summary>
    procedure ListCommands(AList: TControlCommands);
    /// <summary><c>DefaultPopupMenu</c>.</summary>
    function  ShowsDefaultMenu: Boolean;
    /// <summary>Collapses or expands a category.</summary>
    /// <param name="ACategory">Category name (case ignored).</param>
    /// <param name="AValue">True collapses.</param>
    procedure SetCategoryCollapsed(const ACategory: string; AValue: Boolean);

    /// <summary>Cell value of manual mode. In virtual mode the event answers.</summary>
    property Cells[ARow, ARecord: Integer]: string read GetCells write SetCells;
    /// <summary>Selected row (row collection index). -1 if none.</summary>
    property Row: Integer read FRow write SetRow;
    /// <summary>Selected record column. Always 0 in single mode.</summary>
    property RecordIndex: Integer read FRecordIndex write SetRecordIndex;
  published
    /// <summary>Whether to read cell values from the internal array or ask by event.</summary>
    property DataMode: TVertDataMode read FDataMode write FDataMode default vdmManual;
    /// <summary>Default row height (96 DPI logical value).</summary>
    property DefaultRowHeight: Integer read FDefaultRowHeight write SetDefaultRowHeight default 24;
    /// <summary>Width of the left fixed column (96 DPI logical value).</summary>
    property HeaderWidth: Integer read FHeaderWidth write SetHeaderWidth default 120;
    /// <summary>Whether to have one value column or one per record.</summary>
    property LayoutStyle: TVertLayoutStyle read FLayoutStyle write SetLayoutStyle default vlsSingleRecord;

    /// <summary>Shows the default menu (copy, expand, export) on right click. If a <c>PopupMenu</c> is set, that menu
    ///   appears, and if that menu's <c>DefaultItems</c> is changed the default items appear with it. (Default:
    ///   True)</summary>
    property DefaultPopupMenu: Boolean read FDefaultPopupMenu write FDefaultPopupMenu default True;
    /// <summary>Number of value columns (meaningful only in multi mode).</summary>
    property RecordCount: Integer read FRecordCount write SetRecordCount default 1;
    /// <summary>Height of the record header (96 DPI logical value).</summary>
    property RecordHeaderHeight: Integer read FRecordHeaderHeight write SetRecordHeaderHeight default 24;
    /// <summary>Forbids all editing. Individual rows are blocked with <c>TVertGridRow.ReadOnly</c>.</summary>
    property ReadOnly: Boolean read FReadOnly write FReadOnly default False;
    /// <summary>Width of one value column (96 DPI logical value).</summary>
    property RecordWidth: Integer read FRecordWidth write SetRecordWidth default 120;
    /// <summary>Collection of row definitions.</summary>
    property Rows: TVertGridRows read FRows write SetRows stored IsRowsStored;
    /// <summary>Whether to group rows with a filled <c>Category</c> into category lines that can be
/// collapsed.</summary>
    property ShowCategories: Boolean read FShowCategories write SetShowCategories default True;
    /// <summary>Whether to show the record column caption line.</summary>
    property ShowRecordHeader: Boolean read FShowRecordHeader write SetShowRecordHeader default True;

    /// <summary>Asks for cell text in virtual mode.</summary>
    property OnGetCellText: TGetVertCellTextEvent read FOnGetCellText write FOnGetCellText;
    /// <summary>Asks for the caption of a record column.</summary>
    property OnGetRecordCaption: TGetRecordCaptionEvent read FOnGetRecordCaption write FOnGetRecordCaption;
    /// <summary>Reports an edit result in virtual mode.</summary>
    property OnSetCellText: TSetVertCellTextEvent read FOnSetCellText write FOnSetCellText;
  end;

  /// <summary>Grid where rows are fields and columns are records.</summary>
  [ComponentPlatforms(pfidWindows)]
  TVerticalGrid = class(TCustomVerticalGrid)
  published
    property Align;
    property AlternateRows;
    property Anchors;
    property Color;
    property Enabled;
    property Font;
    property ParentFont;
    property ParentShowHint;
    property PopupMenu;
    property ShowHint;
    property TabOrder;
    property TabStop default True;
    property Visible;

    property OnClick;
    property OnDblClick;
    property OnEnter;
    property OnExit;
    property OnKeyDown;
    property OnKeyPress;
    property OnKeyUp;
    property OnMouseDown;
    property OnMouseMove;
    property OnMouseUp;
  end;

implementation

{$REGION 'uses'}
uses
  Vcl.StdActns,
  Vcl.VerticalGridActions,
  System.Lang,
  System.Decimals,
  Vcl.GridFilterBuilder,   { TryParseFilterDate }
  Vcl.Clipbrd,          { CopyToClipboard }
  Data.Export.Types,       { IExportSource }
  Data.Export.Manager,     { TDataExport — 형식 이름으로 내보내기 }
  Data.Export.AllFormats,  { 그 형식들을 등록한다 }
  Vcl.Edit,
  { 편집기 5종의 구상 타입은 여기서만 필요하다 — interface 는 IGridInplaceEditor 만 안다.
    Vcl.GridEditors 의 interface 가 Vcl.Grid 를 use 하므로 이쪽은 implementation 에 둔다. }
  Vcl.GridEditors;
{$ENDREGION}

const
  { 96DPI 기준 논리 메트릭. 사용 시점에 Scaled96 으로 스케일한다. }
  TEXT_PAD_96 = 4;
  GLYPH_SIZE_96 = 14;

{$REGION 'TVertGridRow'}

constructor TVertGridRow.Create(ACollection: TCollection);
begin
  inherited Create(ACollection);

  FAlignment := taLeftJustify;
  FColumnType := ctText;
  FEditorKind := ekText;
  FHeight := 0;
  FIncrement := 1;
  FLookupList := TStringList.Create;
  FLimits.Reset;
  FPickList := TStringList.Create;
  FVisible := True;
end;

destructor TVertGridRow.Destroy;
begin
  FreeAndNil(FLookupList);
  FreeAndNil(FPickList);

  inherited;
end;

procedure TVertGridRow.Assign(ASource: TPersistent);
begin
  if ASource is TVertGridRow then
  begin
    var LSrc := TVertGridRow(ASource);

    FAlignment := LSrc.FAlignment;
    FCategory := LSrc.FCategory;
    FColumnType := LSrc.FColumnType;
    FDataField := LSrc.FDataField;
    FDisplayFormat := LSrc.FDisplayFormat;
    FEditMask := LSrc.FEditMask;
    FEditorKind := LSrc.FEditorKind;
    FHeight := LSrc.FHeight;
    FIncrement := LSrc.FIncrement;
    FLookupList.Assign(LSrc.FLookupList);
    FLimits := LSrc.FLimits;
    FPickList.Assign(LSrc.FPickList);
    FReadOnly := LSrc.FReadOnly;
    FTitle := LSrc.FTitle;
    FVisible := LSrc.FVisible;

    Changed(False);

    Exit;
  end;

  inherited;
end;

function TVertGridRow.GetDisplayName: string;
begin
  if FTitle <> '' then
  begin
    Exit(FTitle);
  end;

  Result := inherited GetDisplayName;
end;

function TVertGridRow.ToEditContext: TInplaceEditContext;
begin
  Result := Default(TInplaceEditContext);

  Result.Alignment := FAlignment;
  Result.ColumnType := FColumnType;
  Result.DisplayFormat := FDisplayFormat;
  Result.EditMask := FEditMask;
  Result.EditorKind := FEditorKind;
  Result.Increment := FIncrement;
  Result.LookupList := FLookupList;
  FLimits.PutInto(Result);
  Result.PickList := FPickList;
end;

function TVertGridRow.GetMaxValue: Double;
begin
  Result := FLimits.Max;
end;

function TVertGridRow.GetMinValue: Double;
begin
  Result := FLimits.Min;
end;

function TVertGridRow.IsMaxValueStored: Boolean;
begin
  Result := FLimits.MaxGiven;
end;

function TVertGridRow.IsMinValueStored: Boolean;
begin
  Result := FLimits.MinGiven;
end;

procedure TVertGridRow.SetMaxValue(AValue: Double);
begin
  FLimits.Max := AValue;
end;

procedure TVertGridRow.SetMinValue(AValue: Double);
begin
  FLimits.Min := AValue;
end;

procedure TVertGridRow.SetCategory(const AValue: string);
begin
  if FCategory = AValue then
  begin
    Exit;
  end;

  FCategory := AValue;
  Changed(True);
end;

procedure TVertGridRow.SetHeight(AValue: Integer);
begin
  if AValue < 0 then
  begin
    AValue := 0;
  end;

  if FHeight = AValue then
  begin
    Exit;
  end;

  FHeight := AValue;
  Changed(True);
end;

procedure TVertGridRow.SetLookupList(AValue: TStrings);
begin
  FLookupList.Assign(AValue);
  Changed(False);
end;

procedure TVertGridRow.SetPickList(AValue: TStrings);
begin
  FPickList.Assign(AValue);
  Changed(False);
end;

procedure TVertGridRow.SetDisplayFormat(const AValue: string);
begin
  if FDisplayFormat = AValue then
  begin
    Exit;
  end;

  FDisplayFormat := AValue;
  Changed(False);
end;

procedure TVertGridRow.SetTitle(const AValue: string);
begin
  if FTitle = AValue then
  begin
    Exit;
  end;

  FTitle := AValue;
  Changed(False);
end;

procedure TVertGridRow.SetVisible(AValue: Boolean);
begin
  if FVisible = AValue then
  begin
    Exit;
  end;

  FVisible := AValue;
  Changed(True);
end;

{$ENDREGION}

{$REGION 'TVertGridRows'}

constructor TVertGridRows.Create(AOwner: TCustomVerticalGrid);
begin
  inherited Create(AOwner, TVertGridRow);
end;

function TVertGridRows.Add: TVertGridRow;
begin
  Result := TVertGridRow(inherited Add);
end;

function TVertGridRows.AddRow(const ATitle: string; const ADataField: string): TVertGridRow;
begin
  Result := Add;
  Result.Title := ATitle;
  Result.DataField := ADataField;
end;

function TVertGridRows.GetItem(AIndex: Integer): TVertGridRow;
begin
  Result := TVertGridRow(inherited Items[AIndex]);
end;

procedure TVertGridRows.SetItem(AIndex: Integer; AValue: TVertGridRow);
begin
  inherited Items[AIndex] := AValue;
end;

procedure TVertGridRow.SetIndex(AValue: Integer);
begin
  { 주의: 수동 모드의 값은 행 번호를 열쇠로 든다. 행의 자리를 바꾸면(Index 대입, Insert) 통지가 오지 않아 값이
    옛 번호에 남고, 제목과 값이 어긋난다 — 자리가 실제로 바뀌었으면 값도 같이 옮긴다. }
  var LOld := Index;

  inherited;

  if (Index <> LOld) and (Collection <> nil) and (Collection.Owner is TCustomVerticalGrid) then
  begin
    TCustomVerticalGrid(Collection.Owner).RowMoved(LOld, Index);
  end;
end;

procedure TVertGridRows.Notify(AItem: TCollectionItem; AAction: TCollectionNotification);
begin
  { 주의: 수동 모드의 값은 <b>행 번호</b>를 열쇠로 든 배열에 있다. 행이 빠질 때 그 칸을 함께 빼지 않으면
    남은 행들이 한 칸씩 밀린 값을 보이고, 행을 비우고 다른 대상의 행을 다시 넣으면 앞 대상의 값이 보인다.
    컬렉션에서 빠지는 것은 어느 길이든 cnExtracting 을 지난다(그때 번호는 아직 유효하다). }
  if (AAction = cnExtracting) and (Owner is TCustomVerticalGrid) then
  begin
    TCustomVerticalGrid(Owner).RowRemoving(AItem.Index);
  end;

  inherited;
end;

procedure TVertGridRows.Update(AItem: TCollectionItem);
begin
  inherited;

  if Owner is TCustomVerticalGrid then
  begin
    var LGrid := TCustomVerticalGrid(Owner);

    { 행이 하나라도 바뀌면 표시 목록과 내용 크기가 함께 흔들린다 — 셋을 늘 같이 한다. }
    LGrid.InvalidateVisible;
    LGrid.UpdateContentSize;
    LGrid.Invalidate;
  end;
end;

{$ENDREGION}

{$REGION 'TCustomVerticalGrid'}

function TCustomVerticalGrid.IsRowsStored: Boolean;
begin
  Result := Rows.Count > 0;
end;

constructor TCustomVerticalGrid.Create(AOwner: TComponent);
begin
  inherited;
  FDefaultPopupMenu := True;

  FCategoryNames := TStringList.Create;
  FCollapsed := TStringList.Create;
  FCollapsed.CaseSensitive := False;
  FDataMode := vdmManual;
  FDefaultRowHeight := 24;
  FHeaderWidth := 120;
  FLayoutStyle := vlsSingleRecord;
  FRecordCount := 1;
  FRecordHeaderHeight := 24;
  FRecordIndex := 0;
  FRecordWidth := 120;
  FRow := -1;
  FRows := TVertGridRows.Create(Self);
  FShowCategories := True;
  FShowRecordHeader := True;
  FEditRow := -1;
  FEditRecord := -1;

  TabStop := True;
  Width := 300;
  Height := 200;

  { 주의: 기본값이 sbvVertical 이라 그냥 두면 <b>가로 스크롤바가 아예 그려지지 않는다</b>.
    세로 그리드는 레코드가 늘수록 가로로 번지는 것이 본질이라 양축을 모두 켠다
    (Vcl.HexViewer·Vcl.ListView 와 같은 처리). 실제 표시 여부는 내용이 뷰포트를 넘는지로
    컨트롤러가 판단하므로, 단일 모드에서 가로바가 헛되이 나오지는 않는다. }
  ScrollBarVisible := sbvBoth;

  CreateInplaceEditors;
end;

destructor TCustomVerticalGrid.Destroy;
begin
  { 편집기는 Owner=Self 라 VCL 이 해제한다 — 인터페이스 참조만 먼저 놓아, 해제된
    컨트롤을 가리키는 참조가 남지 않게 한다. }
  FActiveEditor := nil;
  for var LKind := Low(TEditorKind) to High(TEditorKind) do
  begin
    FInplaceEditors[LKind] := nil;
  end;

  FreeAndNil(FRows);
  FreeAndNil(FCollapsed);
  FreeAndNil(FCategoryNames);

  inherited;
end;

function TCustomVerticalGrid.CellElementId(AVisibleIndex, ARecord: Integer): Integer;
begin
  { 레코드 열이 65535 를 넘으면 화면에 그릴 수도 없는 규모다 — 하위 16비트로 충분하다.
    범주 줄(-1)은 $FFFF 로 접혀 행 요소와 겹치지 않는다. }
  Result := (AVisibleIndex + 1) shl 16 or (ARecord and $FFFF);
end;

function TCustomVerticalGrid.UIARole: TUIARole;
begin
  Result := urTable;
end;

function TCustomVerticalGrid.UIAName: string;
begin
  Result := Name;
end;

function TCustomVerticalGrid.UIAValue: string;
begin
  Result := '';
end;

function TCustomVerticalGrid.UIAPatterns: TUIAPatterns;
begin
  Result := [upGrid];
end;

function TCustomVerticalGrid.UIAEnabled: Boolean;
begin
  Result := Enabled;
end;

procedure TCustomVerticalGrid.UIAInvoke;
begin
end;

function TCustomVerticalGrid.UIAToggleState: TUIAToggle;
begin
  Result := utIndeterminate;
end;

procedure TCustomVerticalGrid.UIAToggle;
begin
end;

function TCustomVerticalGrid.UIAReadOnly: Boolean;
begin
  Result := FReadOnly;
end;

procedure TCustomVerticalGrid.UIASetValue(const AValue: string);
begin
end;

function TCustomVerticalGrid.UIAElements: TUIAElements;
begin
  Result := nil;

  var LCount := VisibleRowCount;
  if LCount = 0 then
  begin
    Exit;
  end;

  var LRecords := EffectiveRecordCount;

  for var I := 0 to LCount - 1 do
  begin
    var LTop := VisibleRowTop(I);
    var LHeight := VisibleRowHeight(I);

    { 범주 줄은 값이 없는 한 덩어리다 — 접기 상태를 ExpandCollapse 로 노출한다. }
    if IsCategoryRow(I) then
    begin
      var LCategory := Default(TUIAElement);
      LCategory.Id := CellElementId(I, -1);
      LCategory.Role := urGroup;
      LCategory.Name := CategoryNameAt(I);
      LCategory.Bounds := Rect(0, LTop, ClientWidth, LTop + LHeight);
      LCategory.Row := I;
      LCategory.Col := -1;
      LCategory.Enabled := Enabled;   // 주의: 제로필 False 방지 — 명시 설정 필수
      LCategory.ParentId := -1;       // 주의: 기본 0 은 "0번 요소가 부모" 로 오해석된다
      LCategory.Expandable := True;
      LCategory.Expanded := not IsCategoryCollapsed(CategoryNameAt(I));
      LCategory.Patterns := [upExpandCollapse];

      Result := Result + [LCategory];

      Continue;
    end;

    var LRow := VisibleRow(I);
    if LRow = nil then
    begin
      Continue;
    end;

    for var J := 0 to LRecords - 1 do
    begin
      var LLeft := RecordLeft(J);

      var LElement := Default(TUIAElement);
      LElement.Id := CellElementId(I, J);
      LElement.Role := urCell;

      { 주의: 이름은 "행 캡션 · 레코드 캡션" — 열이 여럿이면 행 이름만으로는 어느 셀인지 알 수 없다. }
      var LCaption := GetRecordCaption(J);
      if LCaption <> '' then
      begin
        LElement.Name := LRow.Title + ' · ' + LCaption;
      end
      else
      begin
        LElement.Name := LRow.Title;
      end;

      LElement.Value := GetDisplayText(FVisibleRows[I], J);
      LElement.Bounds := Rect(LLeft, LTop, LLeft + ScaledRecordWidth, LTop + LHeight);
      LElement.Row := I;
      LElement.Col := J;
      LElement.Selected := (FRow = FVisibleRows[I]) and (FRecordIndex = J);
      LElement.Focused := LElement.Selected and Focused;
      LElement.Enabled := Enabled;
      LElement.ParentId := -1;
      LElement.Editable := not FReadOnly and not LRow.ReadOnly and
        (FInplaceEditors[LRow.EditorKind] <> nil);
      LElement.Patterns := [upSelectionItem, upValue];

      Result := Result + [LElement];
    end;
  end;
end;

procedure TCustomVerticalGrid.UIAElementInvoke(const AId: Integer);
begin
  UIAElementSelect(AId);
end;

procedure TCustomVerticalGrid.UIAElementSelect(const AId: Integer);
begin
  var LVisibleIndex := (AId shr 16) - 1;
  if (LVisibleIndex < 0) or (LVisibleIndex >= VisibleRowCount) then
  begin
    Exit;
  end;

  if IsCategoryRow(LVisibleIndex) then
  begin
    Exit;
  end;

  Row := FVisibleRows[LVisibleIndex];
  RecordIndex := SmallInt(AId and $FFFF);
end;

procedure TCustomVerticalGrid.UIAElementExpand(const AId: Integer; AExpand: Boolean);
begin
  var LVisibleIndex := (AId shr 16) - 1;
  if not IsCategoryRow(LVisibleIndex) then
  begin
    Exit;
  end;

  SetCategoryCollapsed(CategoryNameAt(LVisibleIndex), not AExpand);
end;

function TCustomVerticalGrid.UIASelected: Boolean;
begin
  Result := False;
end;

procedure TCustomVerticalGrid.UIASelectSelf;
begin
end;

procedure TCustomVerticalGrid.UIAElementToggle(const AId: Integer);
begin
end;

function TCustomVerticalGrid.UIARange: TUIARange;
begin
  Result := Default(TUIARange);
end;

procedure TCustomVerticalGrid.UIARangeSetValue(const AValue: Double);
begin
end;

function TCustomVerticalGrid.UIAExpanded: Boolean;
begin
  Result := False;
end;

procedure TCustomVerticalGrid.UIAExpandSelf(const AExpand: Boolean);
begin
end;

procedure TCustomVerticalGrid.CreateInplaceEditors;

  procedure Wire(AEditor: TCustomEdit);
  begin
    { 주의: Parent 를 가장 먼저 준다 — 이후 설정과 SetFocus 가 윈도우 핸들을 요구한다. }
    AEditor.Parent := Self;
    AEditor.Visible := False;
    AEditor.Standalone := False;      // 테두리 없음 + 사각 + 좁은 패딩(embedded)
    AEditor.ShowClearButton := False; // 셀에서 X 버튼 숨김
    AEditor.OnExit := EditorExit;
    AEditor.OnKeyDown := EditorKeyDown;
  end;

begin
  for var LKind := Low(TEditorKind) to High(TEditorKind) do
  begin
    FInplaceEditors[LKind] := nil;
  end;

  var LText := TGridTextEdit.Create(Self);
  Wire(LText);
  FInplaceEditors[ekText] := LText;

  var LSpin := TGridSpinInplaceEdit.Create(Self);
  Wire(LSpin);
  FInplaceEditors[ekSpin] := LSpin;

  var LCombo := TGridComboInplaceEdit.Create(Self);
  Wire(LCombo);
  LCombo.SelectionOnly := False;
  LCombo.AutoFilter := False;   // 기존값으로 자동 필터링되면 전체 목록을 못 본다
  FInplaceEditors[ekCombo] := LCombo;

  var LDrop := TGridComboInplaceEdit.Create(Self);
  Wire(LDrop);
  LDrop.SelectionOnly := True;
  LDrop.AutoFilter := False;    // 선택 전용에서 일치 항목만 남으면 변경이 불가능해진다
  FInplaceEditors[ekDropDown] := LDrop;

  var LDate := TGridDateInplaceEdit.Create(Self);
  LDate.Parent := Self;
  LDate.Visible := False;
  LDate.ShowBorder := False;
  LDate.ShowSpinButtons := False;
  LDate.OnExit := EditorExit;
  LDate.OnKeyDown := EditorKeyDown;
  FInplaceEditors[ekDate] := LDate;

  var LMemo := TGridMemoInplaceEdit.Create(Self);
  LMemo.Parent := Self;
  LMemo.Visible := False;
  LMemo.OnExit := EditorExit;
  LMemo.OnKeyDown := EditorKeyDown;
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

procedure TCustomVerticalGrid.EditorExit(ASender: TObject);
begin
  if IsEditing then
  begin
    EndEdit(True);
  end;
end;

function TCustomVerticalGrid.TakesChildKey(AFrom: Vcl.Base.Controls.TControl; AKey: Word; AShift: TShiftState): Boolean;
begin
  { 편집기가 Enter·Esc 를 스스로 받지 않는 종류(날짜·체크)도 다른 칸처럼 확정·취소다 — 폼의 단추보다 먼저. }
  Result := False;
  if not IsEditing or FActiveEditor.IsModalActive then
  begin
    Exit;
  end;

  var LEditor := FActiveEditor as TObject;
  if (LEditor is Vcl.Base.Controls.TControl) and Vcl.Base.Controls.TControl(LEditor).HoldsControl(AFrom) then
  begin
    var LKey := AKey;
    EditorKeyDown(AFrom, LKey, AShift);
    Result := LKey = 0;
  end;
end;

function TCustomVerticalGrid.FinishEditor: Boolean;
begin
  var LEditor := FActiveEditor as TObject;
  Result := not (LEditor is Vcl.Base.Controls.TControl) or Vcl.Base.Controls.TControl(LEditor).FinishEdit;
end;

function TCustomVerticalGrid.InputUnread(out AReason: string): Boolean;
begin
  Result := IsEditing and not FActiveEditor.IsModalActive and not FinishEdit;
  AReason := if Result then SLangDef('grid.edit.invalid', '값이 올바르지 않습니다') else '';
end;

function TCustomVerticalGrid.HoldsTyped: Boolean;
begin
  Result := IsEditing and not (csDestroying in ComponentState);
end;

function TCustomVerticalGrid.EditorChanged: Boolean;
begin
  Result := IsEditing;
  if Result then
  begin
    var LAccepted := True;
    var LText := FActiveEditor.GetValue(LAccepted);
    Result := not LAccepted or (LText <> FEditInitial);
  end;
end;

procedure TCustomVerticalGrid.RecordCancelled;
begin
  if HoldsTyped and not FActiveEditor.IsModalActive then
  begin
    EndEdit(False);
  end;
end;

procedure TCustomVerticalGrid.KeepBackTyped(AOn: Boolean);
begin
  FTypedKeptBack := AOn;
end;

procedure TCustomVerticalGrid.DropTyped;
begin
  if HoldsTyped then
  begin
    EndEdit(False);
  end;
end;

function TCustomVerticalGrid.FinishEdit: Boolean;
begin
  if IsEditing and not FActiveEditor.IsModalActive then
  begin
    if not FinishEditor then
    begin
      Exit(False);
    end;

    var LStays := Vcl.Base.Controls.FinishingInPlace;
    FEditorStays := LStays;
    EndEdit(True);
    if IsEditing and (not LStays or EditorChanged) then
    begin
      Exit(False);
    end;
  end;

  Result := inherited FinishEdit;
end;

procedure TCustomVerticalGrid.EditorKeyDown(ASender: TObject; var AKey: Word;
  AShift: TShiftState);
begin
  case AKey of
    VK_RETURN:
    begin
      AKey := 0;
      { 치던 것이 값이 되지 않으면(연도를 두 자리만 친 날짜) 닫지 않는다 }
      if FinishEditor then
      begin
        EndEdit(True);
      end;
    end;

    VK_ESCAPE:
    begin
      AKey := 0;
      EndEdit(False);
    end;
  end;
end;

function TCustomVerticalGrid.IsEditing: Boolean;
begin
  Result := FActiveEditor <> nil;
end;

function TCustomVerticalGrid.EditContext(ARow: Integer): TInplaceEditContext;
begin
  Result := RowAt(ARow).ToEditContext;
end;

function TCustomVerticalGrid.BeginEdit(ARow, ARecord: Integer): Boolean;
begin
  Result := False;
  if FReadOnly then
  begin
    Exit;
  end;

  if IsEditing then
  begin
    EndEdit(True);
    if IsEditing then
    begin
      Exit;
    end;
  end;

  var LRow := RowAt(ARow);
  if (LRow = nil) or LRow.ReadOnly then
  begin
    Exit;
  end;

  { 표시 전용 종류는 편집기가 없다 — 여기서 걸러야 UI 가 "열릴 것처럼" 굴지 않는다. }
  var LEditor := FInplaceEditors[LRow.EditorKind];
  if LEditor = nil then
  begin
    Exit;
  end;

  var LRect := CellRect(ARow, ARecord);
  if LRect.IsEmpty then
  begin
    Exit;
  end;

  FActiveEditor := LEditor;
  FEditRow := ARow;
  FEditRecord := ARecord;

  // 룩업 행은 저장값(코드)이 아니라 명칭으로 편집한다 — 목록에도 명칭이 뜬다.
  FActiveEditor.Activate(LRect, EditContext(ARow), LookupDisplayOf(LRow, GetCellText(ARow, ARecord)));
  var LAccepted := False;
  FEditInitial := FActiveEditor.GetValue(LAccepted);
  FActiveEditor.PostActivate;

  Result := True;
end;

{ 세로 그리드의 내보내기 소스 — 만들 때 <b>보이는 행만</b> 훑어 담아 둔다.
  주의: 엔진을 붙들지 않으므로 내보내는 도중 사용자가 접거나 레코드를 옮겨도 결과가 흔들리지
  않는다(그리드의 내보내기 소스와 같은 규칙). }
type
  TVertGridExportSource = class(TInterfacedObject, IExportSource)
  private
    FColNames: TArray<string>;
    FRows: TArray<TArray<string>>;
    FCursor: Integer;
  public
    { AShown: 화면에 보이는 글로(읽을 문서). False 면 값으로 }
    constructor Create(AGrid: TCustomVerticalGrid; AShown: Boolean);
    function  ColumnCount: Integer;
    function  ColumnName(AIndex: Integer): string;
    function  ColumnType(AIndex: Integer): TExportColType;
    function  MoveNext: Boolean;
    function  Value(AIndex: Integer): string;
    function  IsNull(AIndex: Integer): Boolean;
    procedure Reset;
  end;

constructor TVertGridExportSource.Create(AGrid: TCustomVerticalGrid; AShown: Boolean);
begin
  inherited Create;

  FCursor := -1;

  var LRecCount := AGrid.EffectiveRecordCount;
  FColNames := ['']; { 첫 열 = 행 제목 }
  for var R := 0 to LRecCount - 1 do
  begin
    FColNames := FColNames + [AGrid.GetRecordCaption(R)];
  end;

  { 주의: FVisibleRows 는 strict private 이라 같은 유닛에서도 못 본다 — 공개 접근자를 쓴다. }
  for var I := 0 to AGrid.VisibleRowCount - 1 do
  begin
    if AGrid.IsCategoryRow(I) then
    begin
      Continue;
    end;

    var LRow := AGrid.VisibleRow(I);
    if not Assigned(LRow) then
    begin
      Continue;
    end;

    var LRowIndex := LRow.Index;
    var LLine: TArray<string> := [LRow.Title];
    for var R := 0 to LRecCount - 1 do
    begin
      LLine := LLine + [if AShown then AGrid.GetDisplayText(LRowIndex, R) else AGrid.GetValueText(LRowIndex, R)];
    end;

    FRows := FRows + [LLine];
  end;
end;

function TVertGridExportSource.ColumnCount: Integer;
begin
  Result := Length(FColNames);
end;

function TVertGridExportSource.ColumnName(AIndex: Integer): string;
begin
  if (AIndex >= 0) and (AIndex <= High(FColNames)) then
  begin
    Result := FColNames[AIndex];
  end
  else
  begin
    Result := '';
  end;
end;

function TVertGridExportSource.ColumnType(AIndex: Integer): TExportColType;
begin
  { 값이 행마다 다른 뜻이라(한 열에 금액·날짜·글자가 섞인다) 타입을 단정하지 않는다. }
  Result := ectText;
end;

function TVertGridExportSource.MoveNext: Boolean;
begin
  Inc(FCursor);
  Result := FCursor <= High(FRows);
end;

function TVertGridExportSource.Value(AIndex: Integer): string;
begin
  Result := '';
  if (FCursor < 0) or (FCursor > High(FRows)) then
  begin
    Exit;
  end;

  if (AIndex >= 0) and (AIndex <= High(FRows[FCursor])) then
  begin
    Result := FRows[FCursor][AIndex];
  end;
end;

function TVertGridExportSource.IsNull(AIndex: Integer): Boolean;
begin
  Result := Value(AIndex) = '';
end;

procedure TVertGridExportSource.Reset;
begin
  FCursor := -1;
end;

procedure TCustomVerticalGrid.ExportTo(const AFormat, AFileName: string);
begin
  TDataExport.ExportFile(TVertGridExportSource.Create(Self, SameText(AFormat, 'html')), AFormat, AFileName,
    TExportOptions.Default);
end;

procedure TCustomVerticalGrid.ExportToCSV(const AFileName: string);
begin
  ExportTo('csv', AFileName);
end;

procedure TCustomVerticalGrid.ExportToHtml(const AFileName: string);
begin
  ExportTo('html', AFileName);
end;

procedure TCustomVerticalGrid.ExportToXlsx(const AFileName: string);
begin
  ExportTo('xlsx', AFileName);
end;

procedure TCustomVerticalGrid.CopyToClipboard;
begin
  if (FRow < 0) or (FRow >= FRows.Count) then
  begin
    Exit;
  end;

  Clipboard.AsText := GetValueText(FRow, FRecordIndex, FormatSettings.DecimalSeparator);
end;

procedure TCustomVerticalGrid.CopyAllToClipboard;
begin
  var LSB := TStringBuilder.Create;
  try
    var LRecCount := EffectiveRecordCount;

    { 머리글 줄 — 첫 칸은 비우고(행 제목 열) 레코드 이름을 늘어놓는다. }
    if FLayoutStyle = vlsMultiRecord then
    begin
      for var R := 0 to LRecCount - 1 do
      begin
        LSB.Append(#9);
        LSB.Append(GetRecordCaption(R));
      end;

      LSB.AppendLine;
    end;

    for var I := 0 to High(FVisibleRows) do
    begin
      { 주의: 분류 머리글 줄은 값이 없다 — 담으면 표가 어긋난다. }
      if IsCategoryRow(I) then
      begin
        Continue;
      end;

      var LRowIndex := FVisibleRows[I];
      if (LRowIndex < 0) or (LRowIndex >= FRows.Count) then
      begin
        Continue;
      end;

      LSB.Append(FRows[LRowIndex].Title);

      for var R := 0 to LRecCount - 1 do
      begin
        LSB.Append(#9);
        LSB.Append(GetValueText(LRowIndex, R, FormatSettings.DecimalSeparator));
      end;

      LSB.AppendLine;
    end;

    Clipboard.AsText := LSB.ToString;
  finally
    LSB.Free;
  end;
end;

procedure TCustomVerticalGrid.RowRemoving(ARow: Integer);
begin
  if csDestroying in ComponentState then
  begin
    Exit;
  end;

  // 편집 중인 행 번호가 낡는다 — 받아들이지 않고 닫는다.
  if FEditRow >= 0 then
  begin
    EndEdit(False);
  end;

  if (ARow >= 0) and (ARow <= High(FValues)) then
  begin
    Delete(FValues, ARow, 1);
  end;

  // 현재 행 번호도 따라간다 — 그대로 두면 선택이 아래 행으로 옮겨 간 것처럼 보인다.
  if FRow = ARow then
  begin
    FRow := -1;
  end
  else
  if FRow > ARow then
  begin
    Dec(FRow);
  end;
end;

procedure TCustomVerticalGrid.RowMoved(AFrom, ATo: Integer);
begin
  if csDestroying in ComponentState then
  begin
    Exit;
  end;

  // 편집 중인 행 번호가 낡는다 — 받아들이지 않고 닫는다.
  if FEditRow >= 0 then
  begin
    EndEdit(False);
  end;

  var LNeeded := Max(AFrom, ATo) + 1;
  if Length(FValues) < LNeeded then
  begin
    SetLength(FValues, LNeeded);
  end;

  var LMoved := FValues[AFrom];
  Delete(FValues, AFrom, 1);
  Insert(LMoved, FValues, ATo);

  // 현재 행도 같은 규칙으로 따라간다.
  if FRow = AFrom then
  begin
    FRow := ATo;
  end
  else
  if (AFrom < FRow) and (FRow <= ATo) then
  begin
    Dec(FRow);
  end
  else
  if (ATo <= FRow) and (FRow < AFrom) then
  begin
    Inc(FRow);
  end;

  InvalidateVisible;
  Invalidate;
end;

function TCustomVerticalGrid.LookupDisplayOf(ARow: TVertGridRow; const ACode: string): string;
begin
  Result := ACode;

  if (ARow = nil) or (ARow.LookupList.Count = 0) then
  begin
    Exit;
  end;

  var LIndex := ARow.LookupList.IndexOfName(ACode);
  if LIndex >= 0 then
  begin
    Result := ARow.LookupList.ValueFromIndex[LIndex];
  end;
end;

function TCustomVerticalGrid.LookupCodeOf(ARow: TVertGridRow; const AEditor: IGridInplaceEditor;
  const AText: string): string;
begin
  Result := AText;

  if (ARow = nil) or (ARow.LookupList.Count = 0) then
  begin
    Exit;
  end;

  { 주의: 편집기 목록에는 명칭이 실린다 — 고른 명칭을 코드로 되돌려 저장한다. 명칭이 같은 코드가 둘일 수 있어
    목록에서 고른 자리를 먼저 본다(목록은 대응표의 차례 그대로다). 대응표에 없는 글은 그대로 저장한다. }
  var LList := ARow.LookupList;
  var LPicked := -1;
  var LEditorObject := AEditor as TObject;
  if LEditorObject is TGridComboInplaceEdit then
  begin
    LPicked := TGridComboInplaceEdit(LEditorObject).ItemIndex;
  end;

  if (LPicked >= 0) and (LPicked < LList.Count) and (LList.ValueFromIndex[LPicked] = AText) then
  begin
    Exit(LList.Names[LPicked]);
  end;

  for var I := 0 to LList.Count - 1 do
  begin
    if SameText(LList.ValueFromIndex[I], AText) then
    begin
      Exit(LList.Names[I]);
    end;
  end;
end;

procedure TCustomVerticalGrid.CloseEdit;
begin
  { 셀이 자리를 옮긴다: 넣을 수 없는 것이 남았어도 닫는다 }
  if IsEditing then
  begin
    EndEdit(True);
    EndEdit(False);
  end;
end;

procedure TCustomVerticalGrid.EndEdit(AAccept: Boolean);
begin
  var LStays := FEditorStays;
  FEditorStays := False;
  if (FActiveEditor = nil) or (AAccept and FTypedKeptBack) then
  begin
    FEditEnded := FEditEnded or (FActiveEditor = nil);
    Exit;
  end;

  FEditEnded := False;

  var LEditor := FActiveEditor;
  var LRow := FEditRow;
  var LRecord := FEditRecord;

  { 주의: 상태를 먼저 비운다 — SetCellText 가 통지를 돌리며 EditorExit 로 다시 들어올 수 있다. }
  FActiveEditor := nil;
  FEditRow := -1;
  FEditRecord := -1;

  { a syllable still composed is a part of the value; given up, it must not show in the next edit }
  if (LEditor as TObject) is TCustomWinControl then
  begin
    TCustomWinControl(LEditor as TObject).EndComposition(AAccept);
  end;

  { 편집기가 까닭을 대며 값을 내놓지 않으면 열어 둔다 — 닫으면 친 것이 말없이 사라지고 옛 값이 남는다 }
  var LAccepted := False;
  var LText := '';
  if AAccept then
  begin
    LText := LEditor.GetValue(LAccepted);
    var LState: IErrorState;
    if not LAccepted and not (csDestroying in ComponentState) and Supports(LEditor, IErrorState, LState) and
      (LState.GetErrorText <> '') then
    begin
      FActiveEditor := LEditor;
      FEditRow := LRow;
      FEditRecord := LRecord;

      var LObject := LEditor as TObject;
      if (LObject is TWinControl) and TWinControl(LObject).CanFocus and not TWinControl(LObject).Focused then
      begin
        TWinControl(LObject).SetFocus;
      end;

      Exit;
    end;
  end;

  var LWritten := False;
  try
    if AAccept then
    begin
      if LAccepted then
      begin
        var LRowItem := RowAt(LRow);
        var LCode := LookupCodeOf(LRowItem, LEditor, LText);
        { 손대지 않고 닫은 편집은 아무것도 쓰지 않는다(그리드와 같다) — 새 행의 칸을 지나가기만 해도 NULL 을 넣은
          것이 되어 데이터베이스의 기본값이 들어가지 못한다. 룩업은 명칭이 같은 다른 코드를 골랐을 수 있다. }
        if (LText <> FEditInitial) or (LRowItem <> nil) and (LRowItem.LookupList.Count > 0) and (LCode <> GetCellText(LRow, LRecord)) then
        begin
          SetCellText(LRow, LRecord, LCode);
        end;

        LWritten := True;
      end;
    end;
  finally
    { 제자리에서 확정했거나 받지 않았다: 치던 칸은 그대로다 }
    if LStays and not FEditEnded and (FActiveEditor = nil) and not (csDestroying in ComponentState) then
    begin
      FActiveEditor := LEditor;
      FEditRow := LRow;
      FEditRecord := LRecord;
      if LWritten then
      begin
        FEditInitial := LText;
      end;
    end
    else
    if FActiveEditor <> LEditor then
    begin
      LEditor.Deactivate;
    end;
  end;

  Invalidate;
end;

function TCustomVerticalGrid.Scaled96(AValue: Integer): Integer;
begin
  Result := MulDiv(AValue, FCurrentPPI, 96);
end;

function TCustomVerticalGrid.ScaledHeaderWidth: Integer;
begin
  Result := Scaled96(FHeaderWidth);
end;

function TCustomVerticalGrid.ScaledRecordWidth: Integer;
begin
  Result := Scaled96(FRecordWidth);
end;

function TCustomVerticalGrid.ScaledRecordHeaderHeight: Integer;
begin
  if not FShowRecordHeader then
  begin
    Exit(0);
  end;

  Result := Scaled96(FRecordHeaderHeight);
end;

function TCustomVerticalGrid.ContentTop: Integer;
begin
  Result := ScaledRecordHeaderHeight;
end;

procedure TCustomVerticalGrid.RebuildVisible;
begin
  FVisibleRows := nil;
  FCategoryNames.Clear;

  var LCurrent := '';
  for var I := 0 to FRows.Count - 1 do
  begin
    var LRow := FRows[I];
    if not LRow.Visible then
    begin
      Continue;
    end;

    var LGrouped := FShowCategories and (LRow.Category <> '');

    { 범주가 바뀌는 지점마다 범주 줄을 하나 끼운다. 표시 목록의 음수 원소가 그것이고,
      -(순번+1) 로 담아 FCategoryNames 를 가리킨다. }
    if LGrouped and not SameText(LRow.Category, LCurrent) then
    begin
      LCurrent := LRow.Category;
      FCategoryNames.Add(LCurrent);
      FVisibleRows := FVisibleRows + [-FCategoryNames.Count];
    end;

    if LGrouped and IsCategoryCollapsed(LRow.Category) then
    begin
      Continue;
    end;

    FVisibleRows := FVisibleRows + [I];
  end;

  FVisibleValid := True;
end;

function TCustomVerticalGrid.IsCategoryRow(AIndex: Integer): Boolean;
begin
  EnsureVisible;

  Result := (AIndex >= 0) and (AIndex <= High(FVisibleRows)) and (FVisibleRows[AIndex] < 0);
end;

function TCustomVerticalGrid.CategoryNameAt(AIndex: Integer): string;
begin
  Result := '';
  if not IsCategoryRow(AIndex) then
  begin
    Exit;
  end;

  var LPos := -FVisibleRows[AIndex] - 1;
  if (LPos < 0) or (LPos >= FCategoryNames.Count) then
  begin
    Exit;
  end;

  Result := FCategoryNames[LPos];
end;

function TCustomVerticalGrid.IsCategoryCollapsed(const ACategory: string): Boolean;
begin
  Result := FCollapsed.IndexOf(ACategory) >= 0;
end;

procedure TCustomVerticalGrid.SetCategoryCollapsed(const ACategory: string; AValue: Boolean);
begin
  if ACategory = '' then
  begin
    Exit;
  end;

  var LIndex := FCollapsed.IndexOf(ACategory);
  if AValue = (LIndex >= 0) then
  begin
    Exit;
  end;

  { 주의: 접으면 편집 중인 행이 화면에서 사라질 수 있다 — 편집기가 허공에 떠 있다가
    보이지 않는 셀에 쓴다. 스크롤 경로와 같은 규칙으로 확정하고 닫는다. }
  CloseEdit;

  if AValue then
  begin
    FCollapsed.Add(ACategory);
  end
  else
  begin
    FCollapsed.Delete(LIndex);
  end;

  { 주의: 셋을 늘 같이 한다 — 표시 목록만 다시 만들고 내용 크기를 두면 접었는데도
    스크롤 범위가 그대로 남는다. }
  InvalidateVisible;
  UpdateContentSize;
  Invalidate;
end;

procedure TCustomVerticalGrid.InvalidateVisible;
begin
  FVisibleValid := False;
end;

procedure TCustomVerticalGrid.EnsureVisible;
begin
  if not FVisibleValid then
  begin
    RebuildVisible;
  end;
end;

function TCustomVerticalGrid.VisibleRowCount: Integer;
begin
  EnsureVisible;

  Result := Length(FVisibleRows);
end;

function TCustomVerticalGrid.VisibleRow(AIndex: Integer): TVertGridRow;
begin
  EnsureVisible;

  if (AIndex < 0) or (AIndex > High(FVisibleRows)) then
  begin
    Exit(nil);
  end;

  Result := RowAt(FVisibleRows[AIndex]);
end;

function TCustomVerticalGrid.VisibleRowHeight(AIndex: Integer): Integer;
begin
  { 범주 줄은 행 객체가 없다 — 기본 높이를 쓴다. 0 을 돌려주면 줄이 겹쳐 그려진다. }
  if IsCategoryRow(AIndex) then
  begin
    Exit(Scaled96(FDefaultRowHeight));
  end;

  var LRow := VisibleRow(AIndex);
  if LRow = nil then
  begin
    Exit(0);
  end;

  var LLogical := LRow.Height;
  if LLogical <= 0 then
  begin
    LLogical := FDefaultRowHeight;
  end;

  Result := Scaled96(LLogical);
end;

function TCustomVerticalGrid.VisibleRowTop(AIndex: Integer): Integer;
begin
  Result := ContentTop - ScrollTop;

  for var I := 0 to AIndex - 1 do
  begin
    Result := Result + VisibleRowHeight(I);
  end;
end;

function TCustomVerticalGrid.DesignItemAt(AX, AY: Integer): TPersistent;
begin
  Result := nil;

  var LIndex := VisibleRowAt(AY);
  if LIndex >= 0 then
  begin
    Result := VisibleRow(LIndex);
  end;
end;

function TCustomVerticalGrid.VisibleRowAt(AY: Integer): Integer;
begin
  Result := -1;
  if AY < ContentTop then
  begin
    Exit;
  end;

  var LTop := ContentTop - ScrollTop;
  for var I := 0 to VisibleRowCount - 1 do
  begin
    var LHeight := VisibleRowHeight(I);
    if (AY >= LTop) and (AY < LTop + LHeight) then
    begin
      Exit(I);
    end;

    LTop := LTop + LHeight;
    if LTop > AY then
    begin
      Exit;
    end;
  end;
end;

function TCustomVerticalGrid.RowAt(AIndex: Integer): TVertGridRow;
begin
  if (AIndex < 0) or (AIndex >= FRows.Count) then
  begin
    Exit(nil);
  end;

  Result := FRows[AIndex];
end;

function TCustomVerticalGrid.EffectiveRecordCount: Integer;
begin
  if FLayoutStyle = vlsSingleRecord then
  begin
    Exit(1);
  end;

  Result := Max(0, FRecordCount);
end;

function TCustomVerticalGrid.RecordLeft(ARecord: Integer): Integer;
begin
  { 주의: 고정 열은 가로 스크롤에서 빠진다 — 값 열만 밀린다. }
  Result := ScaledHeaderWidth + ARecord * ScaledRecordWidth - ScrollLeft;
end;

function TCustomVerticalGrid.RecordAt(AX: Integer): Integer;
begin
  Result := -1;
  if AX < ScaledHeaderWidth then
  begin
    Exit;
  end;

  var LWidth := ScaledRecordWidth;
  if LWidth <= 0 then
  begin
    Exit;
  end;

  var LIndex := (AX - ScaledHeaderWidth + ScrollLeft) div LWidth;
  if (LIndex < 0) or (LIndex >= EffectiveRecordCount) then
  begin
    Exit;
  end;

  Result := LIndex;
end;

function TCustomVerticalGrid.CellRect(ARow, ARecord: Integer): TRect;
begin
  Result := TRect.Empty;

  EnsureVisible;

  { 행 인덱스를 표시 순서로 되짚는다 — 숨은 행은 화면에 자리가 없다. }
  var LVisibleIndex := -1;
  for var I := 0 to High(FVisibleRows) do
  begin
    if FVisibleRows[I] = ARow then
    begin
      LVisibleIndex := I;

      Break;
    end;
  end;

  if LVisibleIndex < 0 then
  begin
    Exit;
  end;

  if (ARecord < 0) or (ARecord >= EffectiveRecordCount) then
  begin
    Exit;
  end;

  var LTop := VisibleRowTop(LVisibleIndex);
  var LLeft := RecordLeft(ARecord);

  Result := Rect(LLeft, LTop, LLeft + ScaledRecordWidth, LTop + VisibleRowHeight(LVisibleIndex));
end;

function TCustomVerticalGrid.GetCellText(ARow, ARecord: Integer): string;
begin
  Result := '';

  if FDataMode = vdmVirtual then
  begin
    if Assigned(FOnGetCellText) then
    begin
      FOnGetCellText(Self, ARow, ARecord, Result);
    end;

    Exit;
  end;

  if (ARow < 0) or (ARow > High(FValues)) then
  begin
    Exit;
  end;

  if (ARecord < 0) or (ARecord > High(FValues[ARow])) then
  begin
    Exit;
  end;

  Result := FValues[ARow][ARecord];
end;

function TCustomVerticalGrid.ReadCellValue(ARow, ARecord: Integer; out AValue: TGridCellValue): Boolean;
begin
  AValue := Default(TGridCellValue);
  Result := False;
end;

function TCustomVerticalGrid.ShownFormat(ARow: Integer): string;
begin
  Result := '';
end;

function TCustomVerticalGrid.GetValueText(ARow, ARecord: Integer; ADecimalPoint: Char): string;
begin
  var LValue: TGridCellValue;
  Result := if ReadCellValue(ARow, ARecord, LValue) then LValue.PlainText(ADecimalPoint) else GetCellText(ARow, ARecord);
end;

function TCustomVerticalGrid.GetDisplayText(ARow, ARecord: Integer): string;
begin
  Result := GetCellText(ARow, ARecord);
  var LRow := RowAt(ARow);
  if (LRow = nil) or (Result = '') then
  begin
    Exit;
  end;

  { 룩업이 서식보다 먼저다 — 명칭에는 서식을 입힐 것이 없다 }
  if LRow.LookupList.Count > 0 then
  begin
    Exit(LookupDisplayOf(LRow, Result));
  end;

  var LFormat := LRow.DisplayFormat;
  if (LFormat = '') or not (LRow.ColumnType in [ctNumber, ctDate]) or (ShownFormat(ARow) = LFormat) then
  begin
    Exit;
  end;

  var LValue: TGridCellValue;
  if ReadCellValue(ARow, ARecord, LValue) then
  begin
    if (LValue.Kind = gvkDate) = (LRow.ColumnType = ctDate) then
    begin
      Result := LValue.Format(LFormat);
    end;

    Exit;
  end;

  var LNumber: TDecimal;
  var LDate: TDateTime;
  if (LRow.ColumnType = ctNumber) and TryReadNumber(Result, LNumber) then
  begin
    Result := LNumber.Format(LFormat);
  end
  else
  if (LRow.ColumnType = ctDate) and TryParseFilterDate(Result, LDate) then
  begin
    Result := FormatDateTime(LFormat, LDate);
  end;
end;

procedure TCustomVerticalGrid.SetCellText(ARow, ARecord: Integer; const AText: string);
begin
  if FDataMode = vdmVirtual then
  begin
    { 주의: 가상 모드에도 범위를 검사한다 — 여기서 넘기는 인덱스는 <b>앱 코드</b>가 그대로 받는다.
      편집 도중 RecordCount 가 줄거나 행이 빠지면 EndEdit 가 없는 자리를 가리킬 수 있는데,
      그때 없는 인덱스를 콜백에 넘기면 앱이 배열 밖을 짚는다(우리 쪽에서 막는 것이 맞다). }
    if (ARow >= 0) and (ARow < FRows.Count) and
       (ARecord >= 0) and (ARecord < EffectiveRecordCount) and
       Assigned(FOnSetCellText) then
    begin
      FOnSetCellText(Self, ARow, ARecord, AText);
    end;

    Exit;
  end;

  if (ARow < 0) or (ARecord < 0) then
  begin
    Exit;
  end;

  { 값 배열은 쓰는 시점에 필요한 만큼만 늘린다 — 행·레코드 수가 자주 바뀌므로
    미리 잡아 두면 오히려 어긋난다. }
  if ARow > High(FValues) then
  begin
    SetLength(FValues, ARow + 1);
  end;

  if ARecord > High(FValues[ARow]) then
  begin
    SetLength(FValues[ARow], ARecord + 1);
  end;

  FValues[ARow][ARecord] := AText;
end;

function TCustomVerticalGrid.GetRecordCaption(ARecord: Integer): string;
begin
  Result := '';

  if Assigned(FOnGetRecordCaption) then
  begin
    FOnGetRecordCaption(Self, ARecord, Result);
  end;
end;

function TCustomVerticalGrid.GetCells(ARow, ARecord: Integer): string;
begin
  Result := GetCellText(ARow, ARecord);
end;

procedure TCustomVerticalGrid.SetCells(ARow, ARecord: Integer; const AValue: string);
begin
  SetCellText(ARow, ARecord, AValue);
  Invalidate;
end;

procedure TCustomVerticalGrid.UpdateContentSize;
begin
  var LHeight := 0;
  for var I := 0 to VisibleRowCount - 1 do
  begin
    LHeight := LHeight + VisibleRowHeight(I);
  end;

  { 주의: 가로 내용 크기에 고정 열을 넣지 않는다 — 스크롤되지 않는 폭을 포함시키면
    끝까지 밀었을 때 그 폭만큼 빈 자리가 남는다. }
  SetContentSize(EffectiveRecordCount * ScaledRecordWidth, LHeight);
end;

procedure TCustomVerticalGrid.PaintCaptionCell(ARow: TVertGridRow; const ARect: TRect);
begin
  D2D.FillRect(ARect, ThemeColorOr('grid.header.bg', Theme('bg.secondary')));
  D2D.DrawVLine(ARect.Right - 1, ARect.Top, ARect.Bottom,
    ThemeColorOr('grid.line', Theme('border')));
  D2D.DrawHLine(ARect.Left, ARect.Right, ARect.Bottom - 1,
    ThemeColorOr('grid.line', Theme('border')));

  var LPad := Scaled96(TEXT_PAD_96);
  D2D.DrawTextRect(Rect(ARect.Left + LPad, ARect.Top, ARect.Right - LPad, ARect.Bottom),
    ARow.Title, taLeftJustify, ThemeColorOr('grid.header.fg', Theme('text')), 1.0, 0);
end;

procedure TCustomVerticalGrid.PaintValueCell(ARow: TVertGridRow; ARowIndex, ARecord: Integer;
  const ARect: TRect);
begin
  var LBg := ThemeColorOr('grid.bg', PlainColor);
  LBg := AlternateRows.ColorFor(ARowIndex, LBg, ThemeColorOr('grid.row.alt.bg', LBg));

  var LIsCurrent := (FRow = FVisibleRows[ARowIndex]) and (ARecord = FRecordIndex);

  D2D.FillRect(ARect, LBg);

  { 현재 칸 강조 — 주의: 포커스가 없으면 죽인다(Windows 표준). 그대로 진하면 키보드가 지금
    어디로 가는지 알 수 없고, 탭으로 들어와도 화면이 달라지지 않는다. 지우지는 않는다.
    바탕을 먼저 깔고 <b>덧칠</b>하는 것은 알파로 흐리게 하기 위해서다 — 포커스가 있을 때는
    알파 1.0 이라 원래 색 그대로다. }
  { 주의: 인플레이스 편집기가 포커스를 가져가면 그리드 자신은 <c>Focused</c> 가 아니다 — 그것을
    빼면 <b>칸을 고치는 동안 강조가 흐려진다</b>. }
  var LHasFocus := Focused or (FActiveEditor <> nil);

  if LIsCurrent then
  begin
    var LSelAlpha: Single := 1.0;
    if not LHasFocus then
    begin
      LSelAlpha := 0.45;
    end;

    D2D.FillRect(ARect, ThemeColorOr('grid.selection', Theme('accent')), LSelAlpha);
  end;

  D2D.DrawVLine(ARect.Right - 1, ARect.Top, ARect.Bottom,
    ThemeColorOr('grid.line', Theme('border')));
  D2D.DrawHLine(ARect.Left, ARect.Right, ARect.Bottom - 1,
    ThemeColorOr('grid.line', Theme('border')));

  var LPad := Scaled96(TEXT_PAD_96);
  D2D.DrawTextRect(Rect(ARect.Left + LPad, ARect.Top, ARect.Right - LPad, ARect.Bottom),
    GetDisplayText(FVisibleRows[ARowIndex], ARecord), ARow.Alignment,
    ThemeColorOr('grid.cell.fg', Theme('text')), 1.0, 0);

  { 키보드 커서 — 화살표가 옮기는 칸을 점선으로 두른다. Focused 일 때만. }
  if LIsCurrent and LHasFocus then
  begin
    D2D.DrawFocusRect(Rect(ARect.Left + 1, ARect.Top + 1, ARect.Right - 2, ARect.Bottom - 2),
      ThemeColorOr('grid.cell.fg', Theme('text')), 0.55);
  end;
end;

procedure TCustomVerticalGrid.PaintRecordHeader;
begin
  var LHeight := ScaledRecordHeaderHeight;
  if LHeight <= 0 then
  begin
    Exit;
  end;

  var LBg := ThemeColorOr('grid.header.bg', Theme('bg.secondary'));
  var LFg := ThemeColorOr('grid.header.fg', Theme('text'));
  var LLine := ThemeColorOr('grid.line', Theme('border'));

  { 좌상단 모서리 — 행 캡션 열과 레코드 헤더가 만나는 빈 칸. }
  D2D.FillRect(Rect(0, 0, ScaledHeaderWidth, LHeight), LBg);

  var LPad := Scaled96(TEXT_PAD_96);
  for var I := 0 to EffectiveRecordCount - 1 do
  begin
    var LLeft := RecordLeft(I);
    if LLeft > ClientWidth then
    begin
      Break;
    end;

    var LRight := LLeft + ScaledRecordWidth;
    if LRight < ScaledHeaderWidth then
    begin
      Continue;
    end;

    D2D.FillRect(Rect(LLeft, 0, LRight, LHeight), LBg);
    D2D.DrawVLine(LRight - 1, 0, LHeight, LLine);
    D2D.DrawTextRect(Rect(LLeft + LPad, 0, LRight - LPad, LHeight),
      GetRecordCaption(I), taCenter, LFg, 1.0, 0);
  end;

  D2D.DrawHLine(0, ClientWidth, LHeight - 1, LLine);
end;

function TCustomVerticalGrid.CategoryGlyphRect(const ARect: TRect): TRect;
begin
  var LPad := Scaled96(TEXT_PAD_96);
  var LSize := Min(ARect.Height - LPad, Scaled96(GLYPH_SIZE_96));
  if LSize < 1 then
  begin
    LSize := 1;
  end;

  var LTop := ARect.Top + (ARect.Height - LSize) div 2;

  Result := Rect(ARect.Left + LPad, LTop, ARect.Left + LPad + LSize, LTop + LSize);
end;

procedure TCustomVerticalGrid.PaintCategoryRow(AIndex: Integer; const ARect: TRect);
begin
  var LName := CategoryNameAt(AIndex);

  D2D.FillRect(ARect, ThemeColorOr('grid.group.bg', Theme('bg.tertiary')));
  D2D.DrawHLine(ARect.Left, ARect.Right, ARect.Bottom - 1,
    ThemeColorOr('grid.line', Theme('border')));

  var LGlyph := CategoryGlyphRect(ARect);

  { 주의: 글리프는 공용 렌더러로 그린다 — 손으로 그리면 DPI 스케일이 빠지고 다른 컨트롤과
    모양이 갈린다. }
  TGlyphs.DrawExpand(D2D, LGlyph, not IsCategoryCollapsed(LName), False, FCurrentPPI);

  var LPad := Scaled96(TEXT_PAD_96);
  D2D.DrawTextRect(Rect(LGlyph.Right + LPad, ARect.Top, ARect.Right - LPad, ARect.Bottom),
    LName, taLeftJustify, ThemeColorOr('grid.group.fg', Theme('text')), 1.0, 0);
end;

procedure TCustomVerticalGrid.PaintVisibleRow(AIndex, AY, AHeight: Integer);
begin
  { 범주 줄은 폭을 통째로 쓴다 — 값 열로 나누지 않는다. }
  if IsCategoryRow(AIndex) then
  begin
    PaintCategoryRow(AIndex, Rect(0, AY, ClientWidth, AY + AHeight));

    Exit;
  end;

  var LRow := VisibleRow(AIndex);
  if LRow = nil then
  begin
    Exit;
  end;

  for var I := 0 to EffectiveRecordCount - 1 do
  begin
    var LLeft := RecordLeft(I);
    if LLeft > ClientWidth then
    begin
      Break;
    end;

    var LRight := LLeft + ScaledRecordWidth;
    if LRight < ScaledHeaderWidth then
    begin
      Continue;
    end;

    PaintValueCell(LRow, AIndex, I, Rect(LLeft, AY, LRight, AY + AHeight));
  end;

  { 주의: 캡션 셀을 값 셀보다 <b>나중에</b> 그린다 — 가로로 밀린 값이 고정 열 밑으로 들어가야 한다. }
  PaintCaptionCell(LRow, Rect(0, AY, ScaledHeaderWidth, AY + AHeight));
end;

procedure TCustomVerticalGrid.DoPaintD2D(ACanvas: TD2DCanvas);
begin
  EnsureVisible;

  D2D.FillRect(ClientRect, ThemeColorOr('grid.bg', PlainColor));

  var LContentTop := ContentTop;
  D2D.PushClip(Rect(0, LContentTop, ClientWidth, ClientHeight));
  try
    for var I := 0 to VisibleRowCount - 1 do
    begin
      var LTop := VisibleRowTop(I);
      if LTop > ClientHeight then
      begin
        Break;
      end;

      var LHeight := VisibleRowHeight(I);
      if LTop + LHeight >= LContentTop then
      begin
        PaintVisibleRow(I, LTop, LHeight);
      end;
    end;
  finally
    D2D.PopClip;
  end;

  PaintRecordHeader;

  { 주의: 파생이 직접 부르지 않으면 스크롤바가 보이지 않는다. }
  PaintScrollBars(D2D);
end;

procedure TCustomVerticalGrid.DblClick;
begin
  inherited;

  if FreedInEvent then
  begin
    Exit;
  end;

  { 주의: 값 칸을 눌렀을 때만 편집을 연다. 범주 줄·레코드 머리글·스크롤바를 빠르게 두 번 눌러도 두 번 누르기가
    온다 — 자리를 보지 않으면 누른 곳과 무관한 현재 칸의 편집기가 떴다가 확정된다. }
  if FClickedCell then
  begin
    BeginEdit(FRow, FRecordIndex);
  end;
end;

function TCustomVerticalGrid.ScrollViewportRect: TRect;
begin
  { 주의: 굴러가는 것은 값 영역뿐이다 — 왼쪽의 제목 열과 위의 레코드 머리글은 고정이다. 뷰포트를 전체로 두면
    굴릴 수 있는 범위가 그 고정 폭·높이만큼 모자라, 마지막 레코드 열과 마지막 행에 닿지 못한다. }
  Result := ClientRect;
  Result.Left := Min(Result.Right, Result.Left + ScaledHeaderWidth);
  Result.Top := Min(Result.Bottom, Result.Top + ContentTop);
end;

function TCustomVerticalGrid.ArrowKeysMoveSelection: Boolean;
begin
  // 방향키는 현재 칸을 옮긴다 — 스크롤 기반이 먼저 먹으면 키보드로 칸을 고를 수 없다.
  Result := True;
end;

procedure TCustomVerticalGrid.MoveCurrentRow(ADelta: Integer);
begin
  EnsureVisible;

  // 지금 행의 화면 자리. 없으면(-1) 첫 값 행에서 시작한다.
  var LAt := -1;
  for var I := 0 to High(FVisibleRows) do
  begin
    if (not IsCategoryRow(I)) and (FVisibleRows[I] = FRow) then
    begin
      LAt := I;
    end;
  end;

  var LStep := 1;
  if ADelta < 0 then
  begin
    LStep := -1;
  end;

  var LTarget := LAt;
  var LLeft := Abs(ADelta);
  var LCursor := LAt;
  if LAt < 0 then
  begin
    // 선택이 없으면 방향과 무관하게 맨 위의 값 행부터.
    LCursor := -1;
    LStep := 1;
    LLeft := 1;
  end;

  while LLeft > 0 do
  begin
    Inc(LCursor, LStep);
    if (LCursor < 0) or (LCursor > High(FVisibleRows)) then
    begin
      Break;
    end;

    if not IsCategoryRow(LCursor) then
    begin
      LTarget := LCursor;
      Dec(LLeft);
    end;
  end;

  if (LTarget < 0) or (LTarget = LAt) then
  begin
    Exit;
  end;

  Row := FVisibleRows[LTarget];

  // 옮겨 간 행이 보이게 굴린다(값 영역 기준).
  var LTop := VisibleRowTop(LTarget);
  var LBottom := LTop + VisibleRowHeight(LTarget);
  var LViewHeight := ScrollViewportRect.Height;
  if LTop < ScrollTop then
  begin
    ScrollTop := LTop;
  end
  else
  if LBottom > ScrollTop + LViewHeight then
  begin
    ScrollTop := LBottom - LViewHeight;
  end;
end;

procedure TCustomVerticalGrid.KeyDown(var Key: Word; Shift: TShiftState);
begin
  { 앱의 OnKeyDown 이 먼저다(TCustomGrid.KeyDown 과 같다). }
  var LHadFocus := Focused;
  inherited;

  if FreedInEvent then
  begin
    Exit;
  end;

  if (Key = 0) or (LHadFocus and not Focused) then
  begin
    Exit;
  end;

  { 편집 중 키는 편집기가 먼저 받는다 — 여기 오는 것은 편집기 밖의 키다. }
  if (Key = Ord('C')) and (ssCtrl in Shift) then
  begin
    { 주의: Ctrl+Shift+C 는 표 전체 — 형제 그리드의 관례(선택 복사 / 전체 복사)와 같다. }
    if ssShift in Shift then
    begin
      CopyAllToClipboard;
    end
    else
    begin
      CopyToClipboard;
    end;

    Key := 0;

    Exit;
  end;

  case Key of
    VK_UP, VK_DOWN, VK_PRIOR, VK_NEXT, VK_HOME, VK_END:
    begin
      case Key of
        VK_UP: MoveCurrentRow(-1);
        VK_DOWN: MoveCurrentRow(1);
        VK_PRIOR: MoveCurrentRow(-10);
        VK_NEXT: MoveCurrentRow(10);
        VK_HOME: MoveCurrentRow(-MaxInt div 2);
        VK_END: MoveCurrentRow(MaxInt div 2);
      end;

      Key := 0;

      Exit;
    end;

    VK_LEFT, VK_RIGHT:
    begin
      if Key = VK_LEFT then
      begin
        RecordIndex := Max(0, FRecordIndex - 1);
      end
      else
      begin
        RecordIndex := Min(EffectiveRecordCount - 1, FRecordIndex + 1);
      end;

      Key := 0;

      Exit;
    end;

    VK_F2:
    begin
      Key := 0;
      BeginEdit(FRow, FRecordIndex);

      Exit;
    end;

    VK_RETURN:
    begin
      Key := 0;
      BeginEdit(FRow, FRecordIndex);
    end;
  end;
end;

procedure TCustomVerticalGrid.MouseDown(AButton: TMouseButton; AShift: TShiftState;
  AX, AY: Integer);
begin
  inherited;

  if FreedInEvent then
  begin
    Exit;
  end;

  FClickedCell := False;

  { 스크롤바를 맞은 클릭은 기반 컨트롤이 처리한다 — 여기서 선택까지 바꾸면
    스크롤할 때마다 선택이 튄다. }
  if IsScrollBarHit(AX, AY) then
  begin
    Exit;
  end;

  var LIndex := VisibleRowAt(AY);
  if LIndex < 0 then
  begin
    Exit;
  end;

  if IsCategoryRow(LIndex) then
  begin
    var LName := CategoryNameAt(LIndex);
    SetCategoryCollapsed(LName, not IsCategoryCollapsed(LName));

    Exit;
  end;

  if CanFocus and not Focused then
  begin
    SetFocus;
  end;

  Row := FVisibleRows[LIndex];

  var LRecord := RecordAt(AX);
  if LRecord >= 0 then
  begin
    RecordIndex := LRecord;
    FClickedCell := True;
  end;
end;

procedure TCustomVerticalGrid.ChangeScale(M, D: Integer; isDpiChange: Boolean);
begin
  { 논리 메트릭은 전부 96DPI 기준으로 보관하고 그릴 때 스케일하므로 여기서 고칠 필드가 없다.
    내용 크기만 새 배율로 다시 계산한다. }
  inherited;

  UpdateContentSize;
end;

procedure TCustomVerticalGrid.Resize;
begin
  inherited;

  UpdateContentSize;
end;

procedure TCustomVerticalGrid.Scrolled;
begin
  inherited;

  { 주의: 스크롤하면 편집기가 셀을 벗어난다. 따라 움직이게 하는 대신 확정하고 닫는다 —
    화면 밖으로 나간 편집기에 계속 타이핑되는 편이 더 나쁘다. }
  CloseEdit;

  Invalidate;
end;

procedure TCustomVerticalGrid.SetDefaultRowHeight(AValue: Integer);
begin
  if AValue < 1 then
  begin
    AValue := 1;
  end;

  if FDefaultRowHeight = AValue then
  begin
    Exit;
  end;

  FDefaultRowHeight := AValue;
  UpdateContentSize;
  Invalidate;
end;

procedure TCustomVerticalGrid.SetHeaderWidth(AValue: Integer);
begin
  if AValue < 0 then
  begin
    AValue := 0;
  end;

  if FHeaderWidth = AValue then
  begin
    Exit;
  end;

  FHeaderWidth := AValue;
  Invalidate;
end;

procedure TCustomVerticalGrid.SetLayoutStyle(AValue: TVertLayoutStyle);
begin
  if FLayoutStyle = AValue then
  begin
    Exit;
  end;

  { 주의: 배치가 통째로 달라진다 — 편집기가 가리키던 자리가 남아 있다는 보장이 없다. }
  CloseEdit;

  FLayoutStyle := AValue;

  { 단일 모드로 돌아오면 선택 열이 범위를 벗어날 수 있다. }
  if (FLayoutStyle = vlsSingleRecord) and (FRecordIndex <> 0) then
  begin
    FRecordIndex := 0;
  end;

  UpdateContentSize;
  Invalidate;
end;

procedure TCustomVerticalGrid.SetRecordCount(AValue: Integer);
begin
  if AValue < 0 then
  begin
    AValue := 0;
  end;

  if FRecordCount = AValue then
  begin
    Exit;
  end;

  { 주의: 편집 중이면 버리고 끝낸다 — 줄어든 뒤에는 편집하던 레코드가 없을 수 있고, 그대로
    커밋하면 사라진 자리에 쓴다. 치던 값을 잃는 편이 낫다. }
  EndEdit(False);

  FRecordCount := AValue;

  if FRecordIndex >= EffectiveRecordCount then
  begin
    FRecordIndex := Max(0, EffectiveRecordCount - 1);
  end;

  UpdateContentSize;
  Invalidate;
end;

procedure TCustomVerticalGrid.SetRecordHeaderHeight(AValue: Integer);
begin
  if AValue < 0 then
  begin
    AValue := 0;
  end;

  if FRecordHeaderHeight = AValue then
  begin
    Exit;
  end;

  FRecordHeaderHeight := AValue;
  Invalidate;
end;

procedure TCustomVerticalGrid.SetRecordIndex(AValue: Integer);
begin
  if AValue < 0 then
  begin
    AValue := 0;
  end;

  if AValue >= EffectiveRecordCount then
  begin
    AValue := Max(0, EffectiveRecordCount - 1);
  end;

  if FRecordIndex = AValue then
  begin
    Exit;
  end;

  { 주의: 편집 중이면 <b>지금 레코드에</b> 확정하고 닫는다. 이걸 빠뜨리면 편집기가 그대로
    떠 있다가 옮겨간 레코드에 값을 쓴다 — A 에 치던 값이 B 에 저장된다.
    자매 세터(SetRecordCount·스크롤)는 이미 챙기고 있었는데 여기만 빠져 있었다. }
  if IsEditing then
  begin
    EndEdit(True);
    if IsEditing then
    begin
      Exit;
    end;
  end;

  FRecordIndex := AValue;
  Invalidate;
end;

procedure TCustomVerticalGrid.SetRecordWidth(AValue: Integer);
begin
  if AValue < 1 then
  begin
    AValue := 1;
  end;

  if FRecordWidth = AValue then
  begin
    Exit;
  end;

  FRecordWidth := AValue;
  UpdateContentSize;
  Invalidate;
end;

procedure TCustomVerticalGrid.SetRow(AValue: Integer);
begin
  if AValue < -1 then
  begin
    AValue := -1;
  end;

  if AValue >= FRows.Count then
  begin
    AValue := FRows.Count - 1;
  end;

  if FRow = AValue then
  begin
    Exit;
  end;

  FRow := AValue;
  Invalidate;
end;

procedure TCustomVerticalGrid.SetRows(AValue: TVertGridRows);
begin
  FRows.Assign(AValue);
end;

procedure TCustomVerticalGrid.SetShowCategories(AValue: Boolean);
begin
  if FShowCategories = AValue then
  begin
    Exit;
  end;

  FShowCategories := AValue;
  InvalidateVisible;
  UpdateContentSize;
  Invalidate;
end;

procedure TCustomVerticalGrid.SetShowRecordHeader(AValue: Boolean);
begin
  if FShowRecordHeader = AValue then
  begin
    Exit;
  end;

  FShowRecordHeader := AValue;
  UpdateContentSize;
  Invalidate;
end;

{$ENDREGION}

{$REGION 'TCustomVerticalGrid (복사·내보내기)'}
function TCustomVerticalGrid.CanCut: Boolean;
begin
  Result := False;
end;

function TCustomVerticalGrid.CanCopy: Boolean;
begin
  Result := True;
end;

function TCustomVerticalGrid.CanPaste: Boolean;
begin
  Result := False;
end;

function TCustomVerticalGrid.CanDelete: Boolean;
begin
  Result := False;
end;

function TCustomVerticalGrid.CanSelectAll: Boolean;
begin
  Result := False;
end;

procedure TCustomVerticalGrid.EditCut;
begin
end;

procedure TCustomVerticalGrid.EditCopy;
begin
  CopyToClipboard;
end;

procedure TCustomVerticalGrid.EditPaste;
begin
end;

procedure TCustomVerticalGrid.EditDelete;
begin
end;

procedure TCustomVerticalGrid.EditSelectAll;
begin
end;

function TCustomVerticalGrid.CanExport(AFormat: TExportFormat): Boolean;
begin
  Result := AFormat in [exCsv, exHtml, exXlsx];
end;

procedure TCustomVerticalGrid.ExportFile(AFormat: TExportFormat; const AFileName: string);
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

procedure TCustomVerticalGrid.ListCommands(AList: TControlCommands);

  procedure Edit(const AId: string; ACommand: TEditCommand; const AKeys: string);
  begin
    var Action := TEditAction.Create(nil);
    Action.Command := ACommand;
    AList.Add(AId, Action, [cpToolBar, cpMenu], AKeys).HidesWhenOff := ACommand <> ecCopy;
  end;

  procedure Add(const AId: string; ACommand: TVerticalGridCommand; APlaces: TCommandPlaces);
  begin
    var Action := TVerticalGridAction.Create(nil);
    Action.Command := ACommand;
    var Item := AList.Add(AId, Action, APlaces);
    Item.HidesWhenOff := True;
    Item.NeedsUser := ACommand = vgEdit;
  end;

begin
  Add('Edit', vgEdit, [cpMenu]);
  Edit('Copy', ecCopy, 'Ctrl+C');
  Edit('Paste', ecPaste, 'Ctrl+V');
  Add('CopyAll', vgCopyAll, [cpMenu]);
  AList.Line;
  Add('CollapseCategory', vgCollapseCategory, []);
  Add('ExpandAll', vgExpandAll, [cpToolBar, cpMenu]);
  Add('CollapseAll', vgCollapseAll, [cpToolBar, cpMenu]);
  Add('ShowCategories', vgShowCategories, [cpToolBar, cpMenu]);
  AList.Line;
  Add('FirstRecord', vgFirstRecord, []);
  Add('PriorRecord', vgPriorRecord, []);
  Add('NextRecord', vgNextRecord, []);
  Add('LastRecord', vgLastRecord, []);
  AList.AddExport([exCsv, exXlsx, exHtml]);
end;

function TCustomVerticalGrid.ShowsDefaultMenu: Boolean;
begin
  Result := FDefaultPopupMenu;
end;

end.
