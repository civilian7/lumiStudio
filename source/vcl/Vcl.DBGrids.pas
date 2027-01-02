/// <summary>
///   <c>TDataSource</c>-bound band grid. Groups columns into bands while attached to a dataset.
/// </summary>
/// <remarks>
///   Warning: <c>TDBGrid</c> and this class are on separate inheritance lines — they inherit <c>TGrid</c> and
///   <c>TBandGrid</c>. Single inheritance cannot share the DB wiring, so the wiring is split out into
///   <c>TGridDataBinder</c>, which both grids hold and use.
///   That is why the two classes' overrides look copied from each other; the actual rules are only in the binder.
/// </remarks>
unit Vcl.DBGrids;

{ merged (tools\vclport\merge_units.py): SCDbBandGrid, SCDbGrid, SCDbTreeList, SCDbVerticalGrid }


interface

{$REGION 'uses'}
uses
  System.Classes,
  System.Decimals,
  System.SysUtils,
  System.Types,
  Winapi.Windows,
  Vcl.Graphics,
  Vcl.WinControls,
  Data.DB,
  Vcl.BandGrid,
  Vcl.Grid,
  Vcl.GridDataBinder,
  System.Variants,
  System.Generics.Collections,
  Vcl.TreeList,
  System.DataBinding,
  Vcl.VerticalGrid;
{$ENDREGION}

{ ---- SCDbBandGrid ---- }


type
  /// <summary>TDataSource-bound band grid.</summary>
  /// <remarks>
  ///   Warning: the trap of header sorting (<c>goSorting</c>) is the same as in <see cref="TDBGrid"/> — there is no
  ///   override, so turning it on sorts only the fetched buffer as strings. Hand sorting to the dataset with
  ///   <see cref="TCustomGrid.OnSortRows"/>. The example is in that documentation.
  /// </remarks>
  [ComponentPlatforms(pfidWindows)]
  TDBBandGrid = class(TBandGrid)
  strict private
    FBinder: TGridDataBinder;
    FOnConfirmSaveRows: TGridConfirmSaveRowsEvent;
    function  GetDataSource: TDataSource;
    function  GetDbOptions: TDBGridOptions;
    procedure SetDataSource(AValue: TDataSource);
    procedure SetDbOptions(AValue: TDBGridOptions);
  protected
    procedure TakeGridKey(var Key: Word; Shift: TShiftState); override;
    { If the editor opens in a grid with dgEditing off, what is typed goes nowhere }
    function CanEdit: Boolean; override;
    function ColumnEditable(ACol: Integer): Boolean; override;
    procedure MouseDown(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer); override;
    procedure MouseUp(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer); override;
    procedure Notification(AComponent: TComponent; AOperation: TOperation); override;
    procedure Paint; override;
    procedure SetRow(AValue: Integer); override;
    procedure BeforeGiveUp; override;
    function  UIACellEditable(const ARow, ACol: Integer): Boolean; override;
    function  IsRealColumn(ACol: Integer): Boolean; override;
    function  EditContext(ACol: Integer): TInplaceEditContext; override;
    function  RowWriteError(ADataRow: Integer): string; override;
    function  SavesRecords: Boolean; override;
    function  IsAppendRow(ADataRow: Integer): Boolean; override;
    function  WriteRows(var ACells: TArray<TGridCellWrite>; var ARefused: TArray<TGridRefusedCell>; ADroppedLines: Integer;
      AAsk: Boolean; out AChanged: Integer): Boolean; override;
    function  ColumnValueKind(ACol: Integer): TGridValueKind; override;
    function  ReadCellValue(ACol, ADataRow: Integer; out AValue: TGridCellValue): Boolean; override;
    function  ShownFormat(ACol: Integer): string; override;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;

    /// <summary>Data wiring. Use it when you need details such as cursor access.</summary>
    property Binder: TGridDataBinder read FBinder;
  published
    /// <summary>TDataSource to bind. When set, the dataset's records appear in the grid.</summary>
    property DataSource: TDataSource read GetDataSource write SetDataSource;
    /// <summary>Data-aware behavior options.</summary>
    property DbOptions: TDBGridOptions read GetDbOptions write SetDbOptions
      default [dgEditing, dgConfirmDelete];
    /// <summary>The data wiring keeps it in virtual mode (<see cref="TGridDataBinder"/>).</summary>
    property DataMode default gdmVirtual;
    /// <summary>Asks before paste, cut or the header's check-all modifies and saves two or more rows. If there is a handler, it is asked instead of the confirmation box.</summary>
    /// <remarks>
    ///   If <c>ASave</c> is left True, all rows are saved in one transaction; on failure everything is rolled back
    ///   and <c>EGridRowsNotSaved</c> is raised.
    ///   False (the initial value) changes nothing. Without a handler, a user's paste asks with a confirmation box,
    ///   and <c>PasteFromClipboard</c> called from code raises an exception without saving.
    /// </remarks>
    property OnConfirmSaveRows: TGridConfirmSaveRowsEvent read FOnConfirmSaveRows write FOnConfirmSaveRows;
  end;


{ ---- SCDbGrid ---- }


type
  /// <summary>Data-aware grid behavior options. Defined in <c>Vcl.GridDataBinder</c>.</summary>
  TDBGridOption = Vcl.GridDataBinder.TDBGridOption;
  TDBGridOptions = Vcl.GridDataBinder.TDBGridOptions;

  { Type found in Delphi's Vcl.Grids — a handler parameter, so it is made visible together with TDBGrid }
  TGridDrawState = Vcl.Grid.TGridDrawState;
const
  gdSelected = Vcl.Grid.gdSelected;
  gdFocused = Vcl.Grid.gdFocused;
  gdFixed = Vcl.Grid.gdFixed;
  gdRowSelected = Vcl.Grid.gdRowSelected;
  gdHotTrack = Vcl.Grid.gdHotTrack;
  gdPressed = Vcl.Grid.gdPressed;

type
  TCustomDBGrid = class;
  TColumn = class;

  /// <summary>Header of a <see cref="TColumn"/> (Delphi's <c>TColumnTitle</c>).</summary>
  TColumnTitle = class(TPersistent)
  strict private
    FColumn: TColumn;
    function  GetCaption: string;
    procedure SetCaption(const AValue: string);
  public
    constructor Create(AColumn: TColumn);
    property Caption: string read GetCaption write SetCaption;
  end;

  /// <summary>
  ///   Column of <see cref="TDBGrid"/>. In a form file set <c>DataField</c> and <c>Title = "Name"</c>; Delphi's
  ///   <c>FieldName</c> and <c>Title.Caption</c> work in code only.
  /// </summary>
  /// <remarks>
  ///   Warning: the type of <c>Grid.Columns[0]</c> is <see cref="TGridColumn"/> and its <c>Title</c> is a string.
  ///   This <c>Title.Caption</c> is used from the <c>Column</c> given by an event or from
  ///   <c>TColumn(Grid.Columns[0])</c>.
  /// </remarks>
  TColumn = class(TGridColumn)
  strict private
    FTitleView: TColumnTitle;
    function  GetField: TField;
    function  GetTitle: TColumnTitle;
  public
    destructor Destroy; override;
    /// <summary>Field this column shows. nil if there is no dataset or no such field.</summary>
    property Field: TField read GetField;
    /// <summary>Header. The text is <c>Title.Caption</c>.</summary>
    property Title: TColumnTitle read GetTitle;
  end;

  TDBGridClickEvent = procedure(Column: TColumn) of object;
  TDrawColumnCellEvent = procedure(Sender: TObject; const Rect: TRect; DataCol: Integer; Column: TColumn;
    State: TGridDrawState) of object;

  /// <summary>TDataSource-bound data-aware grid.</summary>
  /// <remarks>
  ///   Warning: read before turning on header sorting (<c>goSorting</c>). This class does not override
  ///   <c>SortByColumn</c>. So if you just turn it on, the base grid sorts only the currently fetched buffer by
  ///   comparing <c>GetCell</c> strings — with a large dataset only part, not all, is sorted, and number and date
  ///   columns are compared as text too (1, 10, 2, 20, 3 …).
  ///   <para>Sorting must be done by whoever holds the data. Hand it over entirely with the base
  ///   <see cref="TCustomGrid.OnSortRows"/> and the grid only repaints — unlike <c>OnSortCompare</c> (pairwise),
  ///   the grid never calls <c>GetCell</c>.</para>
  ///   <para>Warning: how to hand it over is the app's choice. With a client dataset one line of
  ///   <c>IndexFieldNames</c> is enough; with a server query you change <c>ORDER BY</c> and fetch again. If the
  ///   component chose one, the other would be blocked, so it does not choose.</para>
  /// </remarks>
  /// <example>
  ///   <code>
  ///   grid.Options := grid.Options + [goSorting];
  ///   grid.OnSortRows := GridSortRows;
  ///
  ///   procedure TForm1.GridSortRows(Sender: TObject; const AKeys: TArray&lt;TSortKey&gt;;
  ///     var AMap: TArray&lt;Integer&gt;; var AHandled: Boolean);
  ///   begin
  ///     if Length(AKeys) = 0 then
  ///       Exit;
  ///
  ///     var LField := grid.Columns[AKeys[0].ColIndex].FieldName;
  ///     if AKeys[0].Order = soDescending then
  ///       LField := LField + ':D';
  ///
  ///     ClientDataSet1.IndexFieldNames := LField;
  ///
  ///     { The dataset changed the order, so the grid just draws in the original order. }
  ///     AHandled := True;
  ///   end;
  ///   </code>
  /// </example>
  TCustomDBGrid = class(TGrid)
  strict private
    FBinder: TGridDataBinder;
    FDefaultDrawing: Boolean;
    { Cell that OnDrawColumnCell will draw in this paint }
    FHandledCells: TList<TGridHandledCell>;
    { Cell the handler is drawing now. Row -1 means not drawing }
    FHandledCell: TGridHandledCell;
    { Original Canvas clip while drawing (0 = none) }
    FCanvasClip: HRGN;
    { Column of the cell or header pressed with the left button. Whether it is a click is decided on release }
    FPressedColumn: TColumn;
    FPressedTitle: Boolean;
    FPressedRow: Integer;
    FPressedAt: TPoint;
    FOnConfirmSaveRows: TGridConfirmSaveRowsEvent;
    FOnCellClick: TDBGridClickEvent;
    FOnDrawColumnCell: TDrawColumnCellEvent;
    FOnTitleClick: TDBGridClickEvent;
    procedure ClipToHandledCell;
    procedure DrawHandledCell;
    { Whether it was released where it was pressed }
    function  ReleasedOnPressed(AX, AY: Integer): Boolean;
    procedure SetDefaultDrawing(AValue: Boolean);
    function  GetDataSource: TDataSource;
    function  GetDbOptions: TDBGridOptions;
    procedure SetDataSource(AValue: TDataSource);
    function GetReadOnly: Boolean;
    procedure SetReadOnly(AValue: Boolean);
    function GetSelectedField: TField;
    procedure SetSelectedField(AValue: TField);
    procedure SetDbOptions(AValue: TDBGridOptions);
  protected
    procedure TakeGridKey(var Key: Word; Shift: TShiftState); override;
    { If the editor opens in a grid with dgEditing off, what is typed goes nowhere }
    function CanEdit: Boolean; override;
    function ColumnEditable(ACol: Integer): Boolean; override;
    function  ColumnClass: TGridColumnClass; override;
    procedure CellPressed(ACol, ADataRow: Integer; AOnColumn: Boolean); override;
    procedure HeaderPressed(ACol: Integer); override;
    function  CellPainter(ADataRow: Integer): TGridCellPainter; override;
    procedure QueueHandledCell(const ACell: TGridHandledCell); override;
    procedure PaintHandledCells; override;
    /// <summary>
    ///   After a click or key input changes the selection, moves the dataset cursor to that row.
    /// </summary>
    /// <remarks>
    ///   Warning: the base grid assigns <c>FRow</c> directly in the mouse and keyboard paths, so overriding
    ///   <c>SetRow</c> alone does not catch user input. So it is matched once more after input handling.
    /// </remarks>
    procedure MouseDown(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer); override;
    procedure MouseUp(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer); override;
    procedure Notification(AComponent: TComponent; AOperation: TOperation); override;
    procedure Paint; override;
    procedure SetRow(AValue: Integer); override;
    procedure BeforeGiveUp; override;
    function  UIACellEditable(const ARow, ACol: Integer): Boolean; override;
    function  IsRealColumn(ACol: Integer): Boolean; override;
    function  EditContext(ACol: Integer): TInplaceEditContext; override;
    function  RowWriteError(ADataRow: Integer): string; override;
    function  SavesRecords: Boolean; override;
    function  IsAppendRow(ADataRow: Integer): Boolean; override;
    function  WriteRows(var ACells: TArray<TGridCellWrite>; var ARefused: TArray<TGridRefusedCell>; ADroppedLines: Integer;
      AAsk: Boolean; out AChanged: Integer): Boolean; override;
    function  ColumnValueKind(ACol: Integer): TGridValueKind; override;
    function  ReadCellValue(ACol, ADataRow: Integer; out AValue: TGridCellValue): Boolean; override;
    function  ShownFormat(ACol: Integer): string; override;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;

    /// <summary>Supplies a column's lookup list from a dataset.</summary>
    /// <param name="ACol">Target column index.</param>
    /// <param name="ADataSource">Dataset holding the list. nil releases the lookup.</param>
    /// <param name="AKeyField">Field name of the value to store.</param>
    /// <param name="ADisplayField">Field name of the value to show. If empty, the key field is used.</param>
    /// <remarks>
    ///   Warning: it is a method, not a property, because the lookup source differs per column (the department
    ///   column uses the department table, the grade column the grade table). One property on the grid would allow
    ///   only one column to use a lookup, which is useless.
    ///   Warning: this is an imperative call — even if <c>LookupList</c> of the target column is already filled, it
    ///   is cleared and attached again (otherwise, by priority, that list would win and the cursor would never be
    ///   read).
    ///   Warning: the list is read only once, when first needed — for a dataset, call this method after Open, or if
    ///   opened later, call <see cref="TCustomGrid.RefreshLookup"/>.
    /// </remarks>
    procedure BindLookup(ACol: Integer; ADataSource: TDataSource;
      const AKeyField: string; const ADisplayField: string = '');

    /// <summary>
    ///   Inside <see cref="OnDrawColumnCell"/>, lets the grid draw the cell content. The background is drawn with
    ///   the current <c>Canvas.Brush</c> and the text with <c>Canvas.Font</c>, so to change only colors, change those
    ///   two and call it.
    /// </summary>
    /// <param name="Rect">Cell the handler received.</param>
    /// <param name="DataCol">Column number the handler received.</param>
    /// <param name="Column">Column the handler received.</param>
    /// <param name="State">State the handler received.</param>
    procedure DefaultDrawColumnCell(const Rect: TRect; DataCol: Integer; Column: TColumn; State: TGridDrawState);

    /// <summary>The field of the focused cell. Nil: no cell is focused, or its column has no field. Setting it moves
    /// the focus to that field's column in the same row.</summary>
    /// <remarks>A field that no visible column shows leaves the focus where it is.</remarks>
    property SelectedField: TField read GetSelectedField write SetSelectedField;
    /// <summary>Data wiring. Use it when you need details such as cursor access.</summary>
    property Binder: TGridDataBinder read FBinder;
  published
    /// <summary>Whether no cell can be edited. The same as <c>goReadOnly</c> in <c>Options</c>, and the form file
    /// has it there.</summary>
    property ReadOnly: Boolean read GetReadOnly write SetReadOnly stored False default False;
    /// <summary>TDataSource to bind. When set, the dataset's records appear in the grid.</summary>
    property DataSource: TDataSource read GetDataSource write SetDataSource;
    /// <summary>Data-aware behavior options. (Named DbOptions to avoid clashing with the inherited TGrid.Options
    ///   rendering options.)</summary>
    property DbOptions: TDBGridOptions read GetDbOptions write SetDbOptions
      default [dgEditing, dgConfirmDelete];
    /// <summary>The input method's state in the cells of columns that do not say their own
    /// (<see cref="TGridColumn.ImeMode"/>).</summary>
    property ImeMode;
    /// <summary>Rows are read from the dataset, so virtual mode is the default.</summary>
    property DataMode default gdmVirtual;
    /// <summary>
    ///   Whether the grid draws the cell before <see cref="OnDrawColumnCell"/>. <c>False</c> paints only the
    ///   background — the selection indication is also up to the handler, and without a handler cells look empty.
    /// </summary>
    property DefaultDrawing: Boolean read FDefaultDrawing write SetDefaultDrawing default True;
    /// <summary>
    ///   Fired when a cell is clicked — when the button is released over the cell it was pressed on. The dataset is
    ///   already on that row.
    /// </summary>
    /// <remarks>Not fired for the indicator, header, filter row, empty space, keyboard movement or drag range selection.</remarks>
    property OnCellClick: TDBGridClickEvent read FOnCellClick write FOnCellClick;
    /// <summary>
    ///   Fired when a cell is drawn. What is drawn on <c>Canvas</c> appears in the cell. Inside the handler, field
    ///   values and <c>RecNo</c> are those of that row.
    /// </summary>
    /// <remarks>
    ///   If <c>DefaultDrawing</c> is True, you draw over what the grid already drew. To change only colors, change
    ///   <c>Canvas.Brush.Color</c> and <c>Canvas.Font.Color</c> and call <see cref="DefaultDrawColumnCell"/>.
    ///   Warning: do not move or close the dataset inside the handler. Anything drawn outside the cell is clipped.
    /// </remarks>
    property OnDrawColumnCell: TDrawColumnCellEvent read FOnDrawColumnCell write FOnDrawColumnCell;
    /// <summary>
    ///   Fired when a column header is clicked — when the button is released over the header it was pressed on. Also
    ///   fired when the sort button is pressed.
    /// </summary>
    /// <remarks>Not fired for dragging a column to move it or resizing it, the filter button or the indicator header.</remarks>
    property OnTitleClick: TDBGridClickEvent read FOnTitleClick write FOnTitleClick;
    /// <summary>Asks before paste, cut or the header's check-all modifies and saves two or more rows. If there is a handler, it is asked instead of the confirmation box.</summary>
    /// <remarks>
    ///   If <c>ASave</c> is left True, all rows are saved in one transaction; on failure everything is rolled back
    ///   and <c>EGridRowsNotSaved</c> is raised.
    ///   False (the initial value) changes nothing. Without a handler, a user's paste asks with a confirmation box,
    ///   and <c>PasteFromClipboard</c> called from code raises an exception without saving.
    /// </remarks>
    property OnConfirmSaveRows: TGridConfirmSaveRowsEvent read FOnConfirmSaveRows write FOnConfirmSaveRows;
  end;

  /// <summary>A table of a dataset: set <c>DataSource</c>; <c>Columns</c> pick and title the fields.</summary>
  [ComponentPlatforms(pfidWindows)]
  TDBGrid = class(TCustomDBGrid)
  published
    /// <summary>Background color. If not set, it is the theme's and is not written to the form file. <c>clDefault</c> resets it.</summary>
    /// <remarks>The order relative to <c>Style</c> and CSS is in <see cref="TCustomControl.ChosenBackground"/>.</remarks>
    property Color;
  end;


{ ---- SCDbTreeList ---- }


type
  TDBTreeList = class;

  /// <summary>How the hierarchy is determined.</summary>
  TTreeListHierarchyMode = (
    hmSelfRef,   // KeyField/ParentField self-reference
    hmLevel      // LevelField depth based (trusts dataset order)
  );

  /// <summary>Data-aware tree list behavior options.</summary>
  TDBTreeListOption = (
    dtEditing,
    dtConfirmDelete
  );
  /// <summary>Set of <see cref="TDBTreeListOption"/>.</summary>
  TDBTreeListOptions = set of TDBTreeListOption;

  /// <summary>Internal TDataLink that delegates dataset events to TDBTreeList.</summary>
  TDBTreeListDataLink = class(TDataLink)
  strict private
    FTreeList: TDBTreeList;
  protected
    procedure ActiveChanged; override;
    procedure DataSetChanged; override;
    procedure DataSetScrolled(ADistance: Integer); override;
    procedure EditingChanged; override;
    procedure LayoutChanged; override;
    procedure UpdateData; override;
  public
    constructor Create(ATreeList: TDBTreeList);
  end;

  /// <summary>Display text per column and field values read from one record.</summary>
  TTreeListRecord = record
    Texts: TArray<string>;
    Values: TArray<TGridCellValue>;
  end;

  /// <summary>TDataSource-bound data-aware tree list.</summary>
  [ComponentPlatforms(pfidWindows)]
  TDBTreeList = class(TTreeList)
  strict private
    FAutoColumns: Boolean;
    { Record count at the last build (-1 = not built) — if it differs, the structure changed by add, delete or filter. }
    FBuiltCount: Integer;
    FDataLink: TDBTreeListDataLink;
    /// <summary>There is a record being edited (not inserted) — when it ends, checks whether it belongs to the cell being typed.</summary>
    FEditsRecord: Boolean;
    FHierarchyMode: TTreeListHierarchyMode;
    FKeyField: string;
    FLevelField: string;
    FNodeKeys: TDictionary<TTreeListNode, string>;   // Node → KeyField value (key for restoring state on rebuild)
    FOptions: TDBTreeListOptions;
    FParentField: string;
    /// <summary>Puts in the cell being typed while the dataset posts that record — writes to the field only.</summary>
    FPosting: Boolean;
    FRootValue: Variant;
    /// <summary>The tree itself is moving or modifying a record — that notification does not touch the cell being typed.</summary>
    FWriting: Boolean;
    /// <summary>Creates one node and records Tag (RecNo) and key (FNodeKeys).</summary>
    function  AddNodeWithValues(AParent: TTreeListNode; const ARecord: TTreeListRecord; ARecNo: Integer;
      AHasKey: Boolean; const ANodeKey: string): TTreeListNode;
    /// <summary>Collects all nodes in pre-order — not recursive, so a deep chain does not overflow the stack.</summary>
    function  AllNodes: TArray<TTreeListNode>;
    procedure AssignFieldFromText(AField: TField; AColumnType: TColumnType; const AText: string);
    procedure AutoCreateColumns;
    procedure BuildTree;
    /// <summary>Whether the dataset's current record belongs to that node. Does not move the cursor.</summary>
    function  IsNodeRecord(ANode: TTreeListNode): Boolean;
    /// <summary>Moves the dataset cursor to that node's record. False if not found.</summary>
    function  SeekNodeRecord(ANode: TTreeListNode): Boolean;
    procedure BuildTreeLevel;
    procedure BuildTreeSelfRef;
    /// <summary>Collects the <see cref="KeyField"/> values of expanded nodes (those with children).</summary>
    function  CaptureExpandedKeys: TArray<string>;
    /// <summary>Collects the <see cref="KeyField"/> values of checked (or selected) nodes in the current tree.</summary>
    /// <param name="AChecked">True = checked nodes, False = selected nodes.</param>
    /// <returns>Array of key values. Empty if there is no key field or no such node.</returns>
    function  CaptureKeys(AChecked: Boolean): TArray<string>;

    function  GetDataSource: TDataSource;
    /// <summary>Reads the current record's display text and values per column from the fields found in advance.</summary>
    function  ReadRowValues(const AFields: TArray<TField>): TTreeListRecord;
    /// <summary>Field of the column. nil if none.</summary>
    function  FieldOfColumn(ACol: Integer): TField;
    /// <summary>Rewrites the node cells of the current record with live field values. Does not move the cursor.</summary>
    procedure RefreshCurrentNode;
    /// <summary>Finds the field for DataField once per column (nil if none).</summary>
    function  ResolveColumnFields: TArray<TField>;
    /// <summary>Restores the checks and selection captured with <see cref="CaptureKeys"/> on the rebuilt tree.</summary>
    procedure RestoreKeys(const ACheckedKeys, ASelectedKeys, AExpandedKeys: TArray<string>);
    procedure SetDataSource(AValue: TDataSource);
    function  IsRootValueStored: Boolean;
    procedure SetKeyField(const AValue: string);
    procedure SetLevelField(const AValue: string);
    procedure SetParentField(const AValue: string);
    /// <summary>Modifies one field of a node's record and saves it.</summary>
    procedure WriteRecord(ANode: TTreeListNode; const AFieldName: string; AColumnType: TColumnType; const AText: string);
  protected
    procedure BeforeGiveUp; override;
    procedure DataLinkActiveChanged; virtual;
    procedure DataLinkChanged; virtual;
    procedure DataLinkEditingChanged; virtual;
    procedure DataLinkLayoutChanged; virtual;
    procedure DataLinkUpdateData; virtual;
    procedure KeyDown(var Key: Word; Shift: TShiftState); override;
    procedure Notification(AComponent: TComponent; AOperation: TOperation); override;
    function  ColumnValueKind(ACol: Integer): TGridValueKind; override;
    function  IsRealColumn(ACol: Integer): Boolean; override;
    function  EditContext(ACol: Integer): TInplaceEditContext; override;
    function  ReadCell(ANode: TTreeListNode; ACol: Integer): string; override;
    function  ReadNodeValue(ANode: TTreeListNode; ACol: Integer; out AValue: TGridCellValue): Boolean; override;
    function  ShownFormat(ACol: Integer): string; override;
    procedure WriteCell(ANode: TTreeListNode; ACol: Integer; const AText: string); override;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;

    /// <summary>
    ///   List of <see cref="KeyField"/> values of checked nodes.
    /// </summary>
    /// <returns>Array of key values. Empty if nothing is checked or the key field is empty.</returns>
    /// <remarks>
    ///   Warning: <c>hmLevel</c> mode has no key field, so it is always an empty array. In that mode check state is
    ///   also not preserved when the dataset refreshes (when recreating nodes there is no way to know which record
    ///   was which node) — if you use checks, use <c>hmSelfRef</c>.
    /// </remarks>
    function  CheckedKeys: TArray<string>;
    { Nodes are records }
    function  OwnsStructure: Boolean; override;
  published
    /// <summary>TDataSource to bind.</summary>
    property DataSource: TDataSource read GetDataSource write SetDataSource;
    /// <summary>Unique key field name (hmSelfRef).</summary>
    property KeyField: string read FKeyField write SetKeyField;
    /// <summary>Parent key field name (hmSelfRef).</summary>
    property ParentField: string read FParentField write SetParentField;
    /// <summary>Parent value treated as a top-level node (default Null).</summary>
    property RootValue: Variant read FRootValue write FRootValue stored IsRootValueStored;
    /// <summary>Depth field name (hmLevel).</summary>
    property LevelField: string read FLevelField write SetLevelField;
    /// <summary>How the hierarchy is determined.</summary>
    property HierarchyMode: TTreeListHierarchyMode read FHierarchyMode write FHierarchyMode default hmSelfRef;
    /// <summary>Data-aware behavior options (avoids clashing with the inherited Options render options).</summary>
    property DbOptions: TDBTreeListOptions read FOptions write FOptions default [dtEditing, dtConfirmDelete];
  end;


{ ---- SCDbVerticalGrid ---- }


type
  TDBVerticalGrid = class;

  /// <summary>Internal link that delegates dataset events to <see cref="TDBVerticalGrid"/>.</summary>
  TDBVertGridDataLink = class(TDataLink)
  strict private
    FGrid: TDBVerticalGrid;
  protected
    procedure ActiveChanged; override;
    procedure DataSetChanged; override;
    procedure DataSetScrolled(ADistance: Integer); override;
    procedure EditingChanged; override;
    procedure LayoutChanged; override;
    procedure RecordChanged(AField: TField); override;
    procedure UpdateData; override;
  public
    /// <summary>Creates the link.</summary>
    /// <param name="AGrid">Grid that receives the notifications.</param>
    constructor Create(AGrid: TDBVerticalGrid);
  end;

  /// <summary>Vertical grid bound to a dataset.</summary>
  [ComponentPlatforms(pfidWindows)]
  TDBVerticalGrid = class(TVerticalGrid)
  strict private
    FAutoRows: Boolean;
    { Rows as they were right after being auto-created in the designer. If they differ, the user edited them }
    FAutoRowsAsMade: TBytes;
    FCursor: IDataCursor;
    /// Dataset at the time the cursor was created (the cursor is recreated if it changes)
    FCursorDataSet: TDataSet;
    FDataLink: TDBVertGridDataLink;
    /// <summary>
    ///   Whether the cursor is being moved to read cells.
    /// </summary>
    /// <remarks>
    ///   Warning: this is the guard that breaks the repaint loop. <c>EnableControls</c> in <c>EndScan</c> fires a
    ///   dataset change notification, and passing it straight to <c>Invalidate</c> would make painting schedule the
    ///   next paint so the screen repaints without stopping. Notifications arriving during a scan were made by this
    ///   control itself, so they can be ignored.
    /// </remarks>
    FReadingCells: Boolean;
    procedure AutoCreateRows;
    /// <summary>Cursor on the current dataset. nil if none.</summary>
    function  Cursor: IDataCursor;
    /// <summary>Cursor field index for the row's <c>DataField</c>. -1 if none.</summary>
    function  FieldIndexOfRow(ARow: Integer): Integer;
    { All rows written out (for comparison) }
    function  RowsWritten: TBytes;
    { An auto row edited in the designer becomes the user's }
    procedure KeepChangedRows;
    { Whether the app decides the text the row's field shows (OnGetText) }
    function  HasOwnText(ARow: Integer): Boolean;
    function  GetDataSource: TDataSource;
    /// <summary>Fits the number of value columns in multi mode to the dataset record count.</summary>
    procedure RefreshRecordCount;
    procedure ReleaseCursor;
    procedure SetDataSource(AValue: TDataSource);
  protected
    procedure DataLinkActiveChanged; virtual;
    procedure DataLinkChanged; virtual;
    procedure DataLinkLayoutChanged; virtual;
    procedure DataLinkRecordChanged(AField: TField); virtual;
    procedure DataLinkUpdateData; virtual;
    procedure DataLinkScrolled; virtual;
    { Editing ended. Post commits the cell before that, so an open cell means it was canceled }
    procedure DataLinkCancelled;
    procedure BeforeGiveUp; override;

    function  IsRowsStored: Boolean; override;
    function  GetCellText(ARow, ARecord: Integer): string; override;
    function  ReadCellValue(ARow, ARecord: Integer; out AValue: TGridCellValue): Boolean; override;
    function  ShownFormat(ARow: Integer): string; override;
    function  EditContext(ARow: Integer): TInplaceEditContext; override;
    procedure SetCellText(ARow, ARecord: Integer; const AText: string); override;
    procedure Notification(AComponent: TComponent; AOperation: TOperation); override;
    /// <summary>
    ///   Groups one paint into a single scan section.
    /// </summary>
    /// <remarks>
    ///   Warning: the scan is hooked at paint entry/exit — hooking per cell would only repeat opening and closing,
    ///   which is meaningless. While visible cells are walked the cursor moves around, but it returns to the
    ///   original position on exit.
    /// </remarks>
    procedure Paint; override;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
  published
    /// <summary><c>TDataSource</c> to bind. When set, fields are created as rows automatically.</summary>
    property DataSource: TDataSource read GetDataSource write SetDataSource;
  end;


implementation

{$REGION 'uses'}
uses
  Vcl.GridRowSaver,
  { TDataSetCursor — 룩업 소스로 데이터셋을 감싸는 커서. }
  Vcl.DataSetBinding,
  Data.MemoryDataSet,
  Vcl.Glyphs,
  // cgsChecked — 노드 체크 상태 판정(TCheckGlyphState)
  System.Lang,
  System.Log,
  Vcl.Base.Forms,
  Vcl.WinForms,
  Vcl.DbMapping;
{$ENDREGION}

{ ---- SCDbBandGrid ---- }


{$REGION 'TDBBandGrid'}

constructor TDBBandGrid.Create(AOwner: TComponent);
begin
  inherited;

  FBinder := TGridDataBinder.Create(Self);
end;

destructor TDBBandGrid.Destroy;
begin
  FreeAndNil(FBinder);

  inherited;
end;

function TDBBandGrid.GetDataSource: TDataSource;
begin
  Result := FBinder.DataSource;
end;

function TDBBandGrid.GetDbOptions: TDBGridOptions;
begin
  Result := FBinder.Options;
end;

function TDBBandGrid.CanEdit: Boolean;
begin
  Result := (dgEditing in FBinder.Options) and inherited CanEdit;
end;

function TDBBandGrid.ColumnEditable(ACol: Integer): Boolean;
begin
  { asked before the constructor made the binder }
  Result := inherited ColumnEditable(ACol) and Assigned(FBinder) and (dgEditing in FBinder.Options) and
    FBinder.IsFieldWritable(ACol);
end;

procedure TDBBandGrid.TakeGridKey(var Key: Word; Shift: TShiftState);
begin
  if FBinder.HandleKeyDown(Key, Shift) then
  begin
    Exit;
  end;

  inherited;

  FBinder.SyncDataSetToRow;
end;

procedure TDBBandGrid.MouseDown(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer);
begin
  inherited;

  FBinder.SyncDataSetToRow;
end;

procedure TDBBandGrid.MouseUp(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer);
begin
  inherited;

  FBinder.SyncDataSetToRow;
end;

procedure TDBBandGrid.Notification(AComponent: TComponent; AOperation: TOperation);
begin
  inherited;

  if FBinder <> nil then
  begin
    FBinder.Notification(AComponent, AOperation);
  end;
end;

procedure TDBBandGrid.Paint;
begin
  var LWasReading: Boolean;

  if not FBinder.BeginPaintScan(LWasReading) then
  begin
    inherited;

    Exit;
  end;

  try
    inherited;
  finally
    FBinder.EndPaintScan(LWasReading);
  end;
end;

procedure TDBBandGrid.SetDataSource(AValue: TDataSource);
begin
  FBinder.DataSource := AValue;
end;

procedure TDBBandGrid.SetDbOptions(AValue: TDBGridOptions);
begin
  FBinder.Options := AValue;
end;

procedure TDBBandGrid.BeforeGiveUp;
begin
  FBinder.EditBeforeGiveUp;
end;

procedure TDBBandGrid.SetRow(AValue: Integer);
begin
  FBinder.BeforeRowChange;

  inherited;

  FBinder.SyncDataSetToRow;
end;

function TDBBandGrid.RowWriteError(ADataRow: Integer): string;
begin
  Result := FBinder.RowWriteError(ADataRow);
end;

function TDBBandGrid.SavesRecords: Boolean;
begin
  Result := FBinder.Cursor <> nil;
end;

function TDBBandGrid.IsAppendRow(ADataRow: Integer): Boolean;
begin
  Result := FBinder.IsAppendRow(ADataRow);
end;

function TDBBandGrid.WriteRows(var ACells: TArray<TGridCellWrite>; var ARefused: TArray<TGridRefusedCell>; ADroppedLines: Integer;
  AAsk: Boolean; out AChanged: Integer): Boolean;
begin
  Result := SaveGridRows(Self, FBinder, FOnConfirmSaveRows, ACells, ARefused, ADroppedLines, AAsk, AChanged);
end;

function TDBBandGrid.EditContext(ACol: Integer): TInplaceEditContext;
begin
  Result := inherited EditContext(ACol);
  FBinder.AddLimits(ACol, Result);
end;

function TDBBandGrid.IsRealColumn(ACol: Integer): Boolean;
begin
  Result := FBinder.IsRealColumn(ACol);
end;

function TDBBandGrid.ColumnValueKind(ACol: Integer): TGridValueKind;
begin
  Result := FBinder.ColumnValueKind(ACol);
end;

function TDBBandGrid.ReadCellValue(ACol, ADataRow: Integer; out AValue: TGridCellValue): Boolean;
begin
  Result := FBinder.ReadValue(ACol, ADataRow, AValue);
end;

function TDBBandGrid.ShownFormat(ACol: Integer): string;
begin
  Result := FBinder.ShownFormat(ACol);
end;

function TDBBandGrid.UIACellEditable(const ARow, ACol: Integer): Boolean;
begin
  Result := inherited UIACellEditable(ARow, ACol);

  if not Result then
  begin
    Exit;
  end;

  Result := FBinder.IsCellEditable(ARow, ACol);
end;

{$ENDREGION}


{ ---- SCDbGrid ---- }
   // TMemoryDataSet - registered with the grid (the form file's Data Access)
{$ENDREGION}

{$REGION 'TDBGrid'}

const
  { 칸 테두리와 글 사이 — TD2DCanvas.DrawTextRect 의 기본 여백과 같게 }
  CellTextPadding = 4;

constructor TColumnTitle.Create(AColumn: TColumn);
begin
  inherited Create;

  FColumn := AColumn;
end;

function TColumnTitle.GetCaption: string;
begin
  Result := TGridColumn(FColumn).Title;
end;

procedure TColumnTitle.SetCaption(const AValue: string);
begin
  TGridColumn(FColumn).Title := AValue;
end;

destructor TColumn.Destroy;
begin
  FreeAndNil(FTitleView);

  inherited;
end;

function TColumn.GetField: TField;
begin
  var LGrid := Grid;
  Result := nil;
  if (LGrid is TCustomDBGrid) and (TCustomDBGrid(LGrid).DataSource <> nil) and
     (TCustomDBGrid(LGrid).DataSource.DataSet <> nil) and (DataField <> '') then
  begin
    Result := TCustomDBGrid(LGrid).DataSource.DataSet.FindField(DataField);
  end;
end;

function TColumn.GetTitle: TColumnTitle;
begin
  if FTitleView = nil then
  begin
    FTitleView := TColumnTitle.Create(Self);
  end;

  Result := FTitleView;
end;

constructor TCustomDBGrid.Create(AOwner: TComponent);
begin
  inherited;

  FDefaultDrawing := True;
  FHandledCell.Row := -1;
  FHandledCells := TList<TGridHandledCell>.Create;
  FBinder := TGridDataBinder.Create(Self);
end;

destructor TCustomDBGrid.Destroy;
begin
  FreeAndNil(FBinder);
  FreeAndNil(FHandledCells);

  inherited;
end;

function TCustomDBGrid.ColumnClass: TGridColumnClass;
begin
  Result := TColumn;
end;

procedure TCustomDBGrid.BindLookup(ACol: Integer; ADataSource: TDataSource;
  const AKeyField: string; const ADisplayField: string);
begin
  if (ACol < 0) or (ACol >= Columns.Count) then
  begin
    Exit;
  end;

  var LColumn := Columns[ACol];

  if not Assigned(ADataSource) or not Assigned(ADataSource.DataSet) then
  begin
    { 주의: 세 속성이 각자 Changed 를 내보내면 TGridColumns.Update 가 세 번 돈다. 묶어서 한 번으로. }
    Columns.BeginUpdate;
    try
      LColumn.LookupCursor := nil;
      LColumn.LookupKeyField := '';
      LColumn.LookupDisplayField := '';
    finally
      Columns.EndUpdate;
    end;

    Exit;
  end;

  { 주의: 명령형 호출이므로 기존 목록을 비우고 물린다 — 그러지 않으면 우선순위 ①(앱이 직접 채운
    목록이 이긴다)에 막혀 커서를 영영 읽지 않고, 실패 신호도 남지 않는다. }
  LColumn.LookupList.Clear;

  { 주의: 세 속성이 각자 Changed 를 내보내면 TGridColumns.Update 가 세 번 돈다. 묶어서 한 번으로. }
  Columns.BeginUpdate;
  try
    { 커서는 인터페이스라 컬럼이 붙들고 있는 동안 살아 있다 — 여기서 수명을 따로 관리하지 않는다. }
    LColumn.LookupCursor := TDataSetCursor.Create(ADataSource.DataSet);
    LColumn.LookupKeyField := AKeyField;
    LColumn.LookupDisplayField := ADisplayField;
  finally
    Columns.EndUpdate;
  end;
end;

function TCustomDBGrid.GetDataSource: TDataSource;
begin
  Result := FBinder.DataSource;
end;

function TCustomDBGrid.GetDbOptions: TDBGridOptions;
begin
  Result := FBinder.Options;
end;

function TCustomDBGrid.CanEdit: Boolean;
begin
  Result := (dgEditing in FBinder.Options) and inherited CanEdit;
end;

function TCustomDBGrid.ColumnEditable(ACol: Integer): Boolean;
begin
  { asked before the constructor made the binder }
  Result := inherited ColumnEditable(ACol) and Assigned(FBinder) and (dgEditing in FBinder.Options) and
    FBinder.IsFieldWritable(ACol);
end;

procedure TCustomDBGrid.TakeGridKey(var Key: Word; Shift: TShiftState);
begin
  if FBinder.HandleKeyDown(Key, Shift) then
  begin
    Exit;
  end;

  inherited;

  { 방향키로 선택을 옮겼으면 데이터셋 커서도 따라간다(MouseDown 과 같은 사정). }
  FBinder.SyncDataSetToRow;
end;

procedure TCustomDBGrid.MouseDown(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer);
begin
  FPressedColumn := nil;
  FPressedAt := Point(AX, AY);

  inherited;

  FBinder.SyncDataSetToRow;
end;

procedure TCustomDBGrid.CellPressed(ACol, ADataRow: Integer; AOnColumn: Boolean);
begin
  inherited;

  if AOnColumn and (ACol >= 0) and (ACol < Columns.Count) then
  begin
    FPressedColumn := Columns[ACol] as TColumn;
    FPressedTitle := False;
    FPressedRow := ADataRow;
  end;
end;

procedure TCustomDBGrid.HeaderPressed(ACol: Integer);
begin
  inherited;

  FPressedColumn := Columns[ACol] as TColumn;
  FPressedTitle := True;
end;

function TCustomDBGrid.ReleasedOnPressed(AX, AY: Integer): Boolean;
begin
  { 누르는 동안 컬럼이 다시 만들어졌을 수 있다 — 사라진 것을 건드리지 않게 목록에서 찾는다 }
  var LCol := -1;
  for var I := 0 to Columns.Count - 1 do
  begin
    if Columns[I] = FPressedColumn then
    begin
      LCol := I;
      Break;
    end;
  end;

  if LCol < 0 then
  begin
    Exit(False);
  end;

  if FPressedTitle then
  begin
    Exit(HeaderColAtPos(AX, AY) = LCol);
  end;

  { 반쯤 가린 칸을 누르면 그 칸이 다 보이게 밀린다 — 마우스가 그대로면 클릭이다 }
  Result := (Abs(AX - FPressedAt.X) <= Mouse.DragThreshold) and (Abs(AY - FPressedAt.Y) <= Mouse.DragThreshold) or
    (CellColAtPos(AX, AY) = LCol) and (MapRow(RowAtPos(AX, AY)) = FPressedRow);
end;

procedure TCustomDBGrid.MouseUp(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer);
begin
  { 기반이 컬럼을 옮기기 전의 자리로 본다 — 옮긴 뒤에는 늘 누른 컬럼이 마우스 밑에 있다 }
  var LClicked := (AButton = mbLeft) and (FPressedColumn <> nil) and ReleasedOnPressed(AX, AY);
  var LColumn := FPressedColumn;
  FPressedColumn := nil;

  inherited;

  { 드래그로 선택을 끌고 다닌 경우 놓는 시점의 행이 최종이다. }
  FBinder.SyncDataSetToRow;

  if not LClicked then
  begin
    Exit;
  end;

  { 처리기가 그리드를 없앨 수 있다 — 부른 뒤에는 아무것도 하지 않는다 }
  if FPressedTitle then
  begin
    if Assigned(FOnTitleClick) then
    begin
      FOnTitleClick(LColumn);
    end;
  end
  else
  if Assigned(FOnCellClick) and (DataSource <> nil) and (DataSetCurrentRow(DataSource.DataSet) = FPressedRow) then
  begin
    { 레코드가 없는 줄(맨 아래 추가 행)이면 데이터셋은 다른 행에 있다 — 그 행을 클릭한 것으로 알리지 않는다 }
    FOnCellClick(LColumn);
  end;
end;

procedure TCustomDBGrid.SetDefaultDrawing(AValue: Boolean);
begin
  if FDefaultDrawing <> AValue then
  begin
    FDefaultDrawing := AValue;
    Invalidate;
  end;
end;

function TCustomDBGrid.CellPainter(ADataRow: Integer): TGridCellPainter;
begin
  if (csDesigning in ComponentState) or (FDefaultDrawing and not Assigned(FOnDrawColumnCell)) or
     not FBinder.CanStandOnRow(ADataRow) then
  begin
    Exit(gcpGrid);
  end;

  Result := if FDefaultDrawing then gcpGridThenHandler else gcpHandler;
end;

procedure TCustomDBGrid.QueueHandledCell(const ACell: TGridHandledCell);
begin
  if Assigned(FOnDrawColumnCell) and not ACell.Clip.IsEmpty then
  begin
    FHandledCells.Add(ACell);
  end;
end;

procedure TCustomDBGrid.PaintHandledCells;
begin
  if FHandledCells.Count = 0 then
  begin
    Exit;
  end;

  var LRegion := CreateRectRgn(0, 0, 0, 0);
  FCanvasClip := if GetClipRgn(Canvas.Handle, LRegion) = 1 then LRegion else 0;
  try
    for var I := 0 to FHandledCells.Count - 1 do
    begin
      FHandledCell := FHandledCells[I];
      if ((I > 0) and (FHandledCells[I - 1].DataRow = FHandledCell.DataRow)) or
         FBinder.StandOnRow(FHandledCell.DataRow) then
      begin
        DrawHandledCell;
      end;
    end;
  finally
    FHandledCells.Clear;
    FHandledCell.Row := -1;
    FBinder.StepBack;
    SelectClipRgn(Canvas.Handle, FCanvasClip);
    FCanvasClip := 0;
    DeleteObject(LRegion);
    Canvas.Font.Assign(Font);
  end;
end;

procedure TCustomDBGrid.ClipToHandledCell;
begin
  SelectClipRgn(Canvas.Handle, FCanvasClip);
  IntersectClipRect(Canvas.Handle, FHandledCell.Clip.Left, FHandledCell.Clip.Top, FHandledCell.Clip.Right,
    FHandledCell.Clip.Bottom);
end;

procedure TCustomDBGrid.DrawHandledCell;
begin
  if FHandledCell.Col >= Columns.Count then
  begin
    Exit;   // 앞 칸의 처리기가 컬럼을 지웠다
  end;

  ClipToHandledCell;
  AssignItemFont(Canvas.Font);
  Canvas.Font.Color := FHandledCell.FontColor;
  Canvas.Font.Style := Canvas.Font.Style + FHandledCell.FontStyle;
  Canvas.Brush.Style := bsSolid;
  Canvas.Brush.Color := FHandledCell.Ground;

  var LState: TGridDrawState := [];
  if FHandledCell.Selected then
  begin
    Include(LState, gdSelected);
  end;

  if FHandledCell.RowSelected then
  begin
    Include(LState, gdRowSelected);
  end;

  if (FHandledCell.Row = Row) and (FHandledCell.Col = Col) then
  begin
    Include(LState, gdFocused);
  end;

  FOnDrawColumnCell(Self, FHandledCell.Bounds, FHandledCell.Col, Columns[FHandledCell.Col] as TColumn, LState);
end;

procedure TCustomDBGrid.DefaultDrawColumnCell(const Rect: TRect; DataCol: Integer; Column: TColumn; State: TGridDrawState);
begin
  if Column = nil then
  begin
    Exit;
  end;

  Canvas.FillRect(Rect);

  var LPainting := FHandledCell.Row >= 0;
  var LDataRow := -1;
  if LPainting then
  begin
    LDataRow := FHandledCell.DataRow;
  end
  else
  if DataSource <> nil then
  begin
    LDataRow := DataSetCurrentRow(DataSource.DataSet);
  end;

  if LDataRow < 0 then
  begin
    Exit;
  end;

  var LText: string;
  if PlainCellText(Column.Index, LDataRow, LText) then
  begin
    if LText = '' then
    begin
      Exit;
    end;

    var LArea := Rect;
    LArea.Inflate(-CellTextPadding, 0);
    var LFormat: TTextFormat := [tfSingleLine, tfVerticalCenter, tfEndEllipsis, tfNoPrefix];
    case CellAlignment(Column.Index, LDataRow) of
      taRightJustify:
        Include(LFormat, tfRight);
      taCenter:
        Include(LFormat, tfCenter);
    end;

    Canvas.TextRect(LArea, LText, LFormat);
  end
  else
  if LPainting then
  begin
    { 체크·진행바·그림 같은 것은 그리드가 Direct2D 로 그린다 }
    PaintCellAgain(Column.Index, FHandledCell.Row, Rect, FHandledCell.Clip);
    ClipToHandledCell;
  end;
end;

procedure TCustomDBGrid.Notification(AComponent: TComponent; AOperation: TOperation);
begin
  inherited;

  if FBinder <> nil then
  begin
    FBinder.Notification(AComponent, AOperation);
  end;
end;

procedure TCustomDBGrid.Paint;
begin
  var LWasReading: Boolean;

  if not FBinder.BeginPaintScan(LWasReading) then
  begin
    inherited;

    Exit;
  end;

  try
    inherited;
  finally
    FBinder.EndPaintScan(LWasReading);
  end;
end;

function TCustomDBGrid.GetReadOnly: Boolean;
begin
  Result := goReadOnly in Options;
end;

procedure TCustomDBGrid.SetReadOnly(AValue: Boolean);
begin
  Options := if AValue then Options + [goReadOnly] else Options - [goReadOnly];
end;

function TCustomDBGrid.GetSelectedField: TField;
begin
  Result := if (Col >= 0) and (Col < Columns.Count) and (Columns[Col] is TColumn) then TColumn(Columns[Col]).Field else nil;
end;

procedure TCustomDBGrid.SetSelectedField(AValue: TField);
begin
  if AValue = nil then
    Exit;
  for var I := 0 to Columns.Count - 1 do
    if Columns[I].Visible and (Columns[I] is TColumn) and (TColumn(Columns[I]).Field = AValue) then
    begin
      Col := I;
      Exit;
    end;
end;

procedure TCustomDBGrid.SetDataSource(AValue: TDataSource);
begin
  FBinder.DataSource := AValue;
end;

procedure TCustomDBGrid.SetDbOptions(AValue: TDBGridOptions);
begin
  FBinder.Options := AValue;
end;

procedure TCustomDBGrid.BeforeGiveUp;
begin
  FBinder.EditBeforeGiveUp;
end;

procedure TCustomDBGrid.SetRow(AValue: Integer);
begin
  FBinder.BeforeRowChange;

  inherited;

  { 선택 행을 데이터셋의 현재 레코드로 만든다 — 같은 DataSource 에 붙은 편집 컨트롤이
    그리드 선택을 따라오게 하는 지점이다(SyncDataSetToRow 의 remarks 참조). }
  FBinder.SyncDataSetToRow;
end;

function TCustomDBGrid.RowWriteError(ADataRow: Integer): string;
begin
  Result := FBinder.RowWriteError(ADataRow);
end;

function TCustomDBGrid.SavesRecords: Boolean;
begin
  Result := FBinder.Cursor <> nil;
end;

function TCustomDBGrid.IsAppendRow(ADataRow: Integer): Boolean;
begin
  Result := FBinder.IsAppendRow(ADataRow);
end;

function TCustomDBGrid.WriteRows(var ACells: TArray<TGridCellWrite>; var ARefused: TArray<TGridRefusedCell>; ADroppedLines: Integer;
  AAsk: Boolean; out AChanged: Integer): Boolean;
begin
  Result := SaveGridRows(Self, FBinder, FOnConfirmSaveRows, ACells, ARefused, ADroppedLines, AAsk, AChanged);
end;

function TCustomDBGrid.EditContext(ACol: Integer): TInplaceEditContext;
begin
  Result := inherited EditContext(ACol);
  FBinder.AddLimits(ACol, Result);
end;

function TCustomDBGrid.IsRealColumn(ACol: Integer): Boolean;
begin
  Result := FBinder.IsRealColumn(ACol);
end;

function TCustomDBGrid.ColumnValueKind(ACol: Integer): TGridValueKind;
begin
  Result := FBinder.ColumnValueKind(ACol);
end;

function TCustomDBGrid.ReadCellValue(ACol, ADataRow: Integer; out AValue: TGridCellValue): Boolean;
begin
  Result := FBinder.ReadValue(ACol, ADataRow, AValue);
end;

function TCustomDBGrid.ShownFormat(ACol: Integer): string;
begin
  Result := FBinder.ShownFormat(ACol);
end;

function TCustomDBGrid.UIACellEditable(const ARow, ACol: Integer): Boolean;
begin
  // 그리드 공통 판정(goReadOnly·컬럼 ReadOnly·BLOB·삭제행 등)이 먼저.
  Result := inherited UIACellEditable(ARow, ACol);

  if not Result then
  begin
    Exit;
  end;

  Result := FBinder.IsCellEditable(ARow, ACol);
end;

{$ENDREGION}


{ ---- SCDbTreeList ---- }


{$REGION 'field mapping'}

// 필드 타입 → 컬럼 타입/에디터 종류 매핑(자립 구현 — db 패키지 비의존, Vcl.DBGrids.pas 와 동일).
procedure MapFieldToColumn(const AField: TField; const AColumn: TGridColumn);
begin
  case AField.DataType of
    ftShortint, ftByte, ftSmallint, ftWord, ftInteger, ftLongWord, ftLargeint:
      begin
        AColumn.ColumnType := ctNumber;
        AColumn.EditorKind := ekSpin;
      end;

    ftSingle, ftFloat, ftCurrency, ftBCD, ftFMTBcd, ftExtended:
      begin
        AColumn.ColumnType := ctNumber;
        AColumn.EditorKind := ekText;
      end;

    ftBoolean:
      begin
        AColumn.ColumnType := ctBoolean;
        AColumn.EditorKind := ekCheckBox;
      end;

    ftDate, ftTime, ftDateTime, ftTimeStamp:
      begin
        AColumn.ColumnType := ctDate;
        AColumn.EditorKind := ekDate;
      end;

    ftBlob, ftGraphic:
      begin
        AColumn.ColumnType := ctBlob;
        AColumn.EditorKind := ekImage;
      end;
  else
    begin
      AColumn.ColumnType := ctText;
      AColumn.EditorKind := ekText;
    end;
  end;
end;

{$ENDREGION}

{$REGION 'TDBTreeListDataLink'}

constructor TDBTreeListDataLink.Create(ATreeList: TDBTreeList);
begin
  inherited Create;

  FTreeList := ATreeList;
end;

procedure TDBTreeListDataLink.ActiveChanged;
begin
  FTreeList.DataLinkActiveChanged;
end;

procedure TDBTreeListDataLink.DataSetChanged;
begin
  if IsScanEcho(DataSet) then
  begin
    Exit;
  end;

  FTreeList.DataLinkChanged;
end;

procedure TDBTreeListDataLink.DataSetScrolled(ADistance: Integer);
begin
  // 주의: 조상은 스크롤을 DataSetChanged 로 넘긴다 — 트리는 현재 레코드를 표시하지 않으므로
  //   커서가 움직였다고 다시 읽거나 그릴 것이 없다. 다른 그리드가 스크롤할 때마다 트리 전체를 그렸다.
end;

procedure TDBTreeListDataLink.EditingChanged;
begin
  FTreeList.DataLinkEditingChanged;
end;

procedure TDBTreeListDataLink.LayoutChanged;
begin
  FTreeList.DataLinkLayoutChanged;
end;

procedure TDBTreeListDataLink.UpdateData;
begin
  FTreeList.DataLinkUpdateData;
end;

{$ENDREGION}

{$REGION 'TDBTreeList'}

constructor TDBTreeList.Create(AOwner: TComponent);
begin
  inherited;

  FHierarchyMode := hmSelfRef;
  FOptions := [dtEditing, dtConfirmDelete];
  FRootValue := Null;
  FBuiltCount := -1;
  FNodeKeys := TDictionary<TTreeListNode, string>.Create;

  FDataLink := TDBTreeListDataLink.Create(Self);
end;

destructor TDBTreeList.Destroy;
begin
  FreeAndNil(FDataLink);
  FreeAndNil(FNodeKeys);

  inherited;
end;

function TDBTreeList.AddNodeWithValues(AParent: TTreeListNode; const ARecord: TTreeListRecord;
  ARecNo: Integer; AHasKey: Boolean; const ANodeKey: string): TTreeListNode;
begin
  if AParent = nil then
  begin
    Result := Nodes.Add(ARecord.Texts);
  end
  else
  begin
    Result := AParent.AddChild(ARecord.Texts);
  end;

  Result.Values := ARecord.Values;
  Result.Tag := ARecNo;

  { 노드의 <b>정체</b>를 키 값으로 적어 둔다 — Tag(RecNo)는 레코드가 추가·삭제되면 다른
    레코드를 가리키므로 재구축 후 체크·선택을 되돌리는 근거로 쓸 수 없다. }
  if AHasKey then
  begin
    FNodeKeys.AddOrSetValue(Result, ANodeKey);
  end;
end;

function TDBTreeList.AllNodes: TArray<TTreeListNode>;
begin
  var LResult := TList<TTreeListNode>.Create;
  var LStack := TList<TTreeListNode>.Create;
  try
    for var I := Nodes.Roots.Count - 1 downto 0 do
    begin
      LStack.Add(Nodes.Roots[I]);
    end;

    while LStack.Count > 0 do
    begin
      var LNode := LStack.Last;
      LStack.Delete(LStack.Count - 1);
      LResult.Add(LNode);
      for var I := LNode.Children.Count - 1 downto 0 do
      begin
        LStack.Add(LNode.Children[I]);
      end;
    end;

    Result := LResult.ToArray;
  finally
    LStack.Free;
    LResult.Free;
  end;
end;

function TDBTreeList.ResolveColumnFields: TArray<TField>;
begin
  var LDs := FDataLink.DataSet;
  SetLength(Result, Columns.Count);
  for var I := 0 to Columns.Count - 1 do
  begin
    var LFld := Columns[I].DataField;
    if LFld <> '' then
    begin
      Result[I] := LDs.FindField(LFld);
    end;
  end;
end;

function TDBTreeList.ReadRowValues(const AFields: TArray<TField>): TTreeListRecord;
begin
  SetLength(Result.Texts, Length(AFields));
  SetLength(Result.Values, Length(AFields));
  var LCursor: IDataCursor := TDataSetCursor.Create(FDataLink.DataSet);
  for var I := 0 to High(AFields) do
  begin
    Result.Values[I] := Default(TGridCellValue);
    if AFields[I] <> nil then
    begin
      Result.Texts[I] := AFields[I].DisplayText;
      { 앱이 글을 정하는 필드는 그 글로 정렬한다 }
      if not Assigned(AFields[I].OnGetText) then
      begin
        Result.Values[I] := CursorCellValue(LCursor, AFields[I].Index);
      end;
    end;
  end;
end;

function TDBTreeList.FieldOfColumn(ACol: Integer): TField;
begin
  Result := nil;
  if FDataLink.Active and (ACol >= 0) and (ACol < Columns.Count) and (Columns[ACol].DataField <> '') then
  begin
    Result := FDataLink.DataSet.FindField(Columns[ACol].DataField);
  end;
end;

function TDBTreeList.ColumnValueKind(ACol: Integer): TGridValueKind;
begin
  Result := gvkText;
  var LField := FieldOfColumn(ACol);
  if (LField <> nil) and not Assigned(LField.OnGetText) and not Assigned(OnGetCellText) then
  begin
    var LCursor: IDataCursor := TDataSetCursor.Create(FDataLink.DataSet);
    Result := CursorValueKind(LCursor, LField.Index);
  end;
end;

function TDBTreeList.EditContext(ACol: Integer): TInplaceEditContext;
begin
  Result := inherited EditContext(ACol);
  AddFieldLimits(FieldOfColumn(ACol), Result);
end;

function TDBTreeList.IsRealColumn(ACol: Integer): Boolean;
begin
  Result := ColumnValueKind(ACol) = gvkReal;
end;

function TDBTreeList.ShownFormat(ACol: Integer): string;
begin
  Result := if Assigned(OnGetCellText) then '' else FieldDisplayFormat(FieldOfColumn(ACol));
end;

function TDBTreeList.ReadNodeValue(ANode: TTreeListNode; ACol: Integer; out AValue: TGridCellValue): Boolean;
begin
  { 편집 중인 레코드는 라이브 필드에서 — ReadCell 과 같다 }
  var LField := FieldOfColumn(ACol);
  if (ANode <> nil) and (LField <> nil) and not Assigned(LField.OnGetText) and
    (LField.DataSet.State in [dsEdit, dsInsert]) and (LField.DataSet.RecNo = ANode.Tag) then
  begin
    var LCursor: IDataCursor := TDataSetCursor.Create(LField.DataSet);
    AValue := CursorCellValue(LCursor, LField.Index);
    Exit(AValue.Kind <> gvkText);
  end;

  Result := inherited ReadNodeValue(ANode, ACol, AValue);
end;

function TDBTreeList.CaptureKeys(AChecked: Boolean): TArray<string>;
begin
  Result := nil;
  if FNodeKeys.Count = 0 then
  begin
    Exit;
  end;

  var LResult := TList<string>.Create;
  try
    for var LNode in AllNodes do
    begin
      var LWanted: Boolean;
      if AChecked then
      begin
        LWanted := LNode.CheckState = cgsChecked;
      end
      else
      begin
        LWanted := LNode.Selected;
      end;

      var LKey: string;
      if LWanted and FNodeKeys.TryGetValue(LNode, LKey) then
      begin
        LResult.Add(LKey);
      end;
    end;

    Result := LResult.ToArray;
  finally
    LResult.Free;
  end;
end;

function TDBTreeList.CaptureExpandedKeys: TArray<string>;
begin
  Result := nil;
  if FNodeKeys.Count = 0 then
  begin
    Exit;
  end;

  var LResult := TList<string>.Create;
  try
    for var LNode in AllNodes do
    begin
      var LKey: string;
      if LNode.Expanded and LNode.HasChildren and FNodeKeys.TryGetValue(LNode, LKey) then
      begin
        LResult.Add(LKey);
      end;
    end;

    Result := LResult.ToArray;
  finally
    LResult.Free;
  end;
end;

function TDBTreeList.OwnsStructure: Boolean;
begin
  Result := False;
end;

function TDBTreeList.CheckedKeys: TArray<string>;
begin
  Result := CaptureKeys(True);
end;

procedure TDBTreeList.RestoreKeys(const ACheckedKeys, ASelectedKeys, AExpandedKeys: TArray<string>);
begin
  if (Length(ACheckedKeys) = 0) and (Length(ASelectedKeys) = 0) and (Length(AExpandedKeys) = 0) then
  begin
    Exit;
  end;

  var LChecked := TDictionary<string, Boolean>.Create;
  var LSelected := TDictionary<string, Boolean>.Create;
  var LExpanded := TDictionary<string, Boolean>.Create;
  // 주의: 펼침은 노드마다 가시 목록을 다시 짓는다 — 묶지 않으면 펼친 노드 수 × 전체 노드가 된다.
  BeginUpdate;
  try
    for var LKey in ACheckedKeys do
    begin
      LChecked.AddOrSetValue(LKey, True);
    end;

    for var LKey in ASelectedKeys do
    begin
      LSelected.AddOrSetValue(LKey, True);
    end;

    for var LKey in AExpandedKeys do
    begin
      LExpanded.AddOrSetValue(LKey, True);
    end;

    for var LNode in AllNodes do
    begin
      var LKey: string;
      if FNodeKeys.TryGetValue(LNode, LKey) then
      begin
        if LChecked.ContainsKey(LKey) then
        begin
          { 잎만 세운다 — 부모는 자손 집계라 자식이 서면 따라 선다. 부모에 먼저 쓰면
            그 시점에 아직 서지 않은 자식까지 덮어써 체크가 번진다. }
          if not LNode.HasChildren then
          begin
            LNode.Checked := True;
          end;
        end;

        LNode.Selected := LSelected.ContainsKey(LKey);

        if LNode.HasChildren and LExpanded.ContainsKey(LKey) then
        begin
          LNode.Expanded := True;
        end;
      end;
    end;
  finally
    EndUpdate;
    LExpanded.Free;
    LSelected.Free;
    LChecked.Free;
  end;

  { 노드에 되돌린 선택을 화면(그리드의 행 선택 집합)에도 반영한다 — 재구축 중에 돌아간
    RebuildVisible 은 아직 복원 전의 상태(전부 해제)를 보고 갔다. }
  if MultiSelect then
  begin
    for var I := 0 to RowCount - 1 do
    begin
      var LNode := VisibleNode(I);
      SetRowSelected(I, Assigned(LNode) and LNode.Selected);
    end;
  end;

  Invalidate;
end;

procedure TDBTreeList.AssignFieldFromText(AField: TField; AColumnType: TColumnType; const AText: string);
begin
  // ctBoolean 은 빈값을 NULL 이 아니라 False 로 저장(체크박스 미체크 = False).
  if AColumnType = ctBoolean then
  begin
    FieldSetBoolean(AField, SameText(AText, 'True') or (AText = '1') or SameText(AText, 'Y'));
    Exit;
  end;

  if AText = '' then
  begin
    AField.Clear;
    Exit;
  end;

  case AColumnType of
    ctNumber:
    begin
      { Double 은 15자리까지만 담는다 — 적힌 자릿수를 필드에 그대로 준다. 필드가 담지 못하는 수는 예외다. }
      var LNumber: TDecimal;
      if (AField is TNumericField) and TDecimal.TryParse(AText, LNumber, FormatSettings) then
      begin
        AField.AsDecimal := LNumber;
      end
      else
      begin
        AField.AsFloat := StrToFloat(AText, FormatSettings);
      end;
    end;

    ctDate:
    begin
      AField.AsDateTime := StrToDateTime(AText, FormatSettings);
    end;
  else
    begin
      AField.AsString := AText;
    end;
  end;
end;

procedure TDBTreeList.AutoCreateColumns;
begin
  var LDs := FDataLink.DataSet;
  if LDs = nil then
  begin
    Exit;
  end;

  // 사용자가 직접 정의한 컬럼(자동생성 아님)이 있으면 건드리지 않는다.
  if (Columns.Count > 0) and (not FAutoColumns) then
  begin
    Exit;
  end;

  // 이전 자동생성분은 비우고 현재 필드로 재생성한다.
  Columns.Clear;
  FAutoColumns := True;

  for var I := 0 to LDs.FieldCount - 1 do
  begin
    var LField := LDs.Fields[I];
    if not LField.Visible then
    begin
      Continue;
    end;

    var LCol := Columns.AddColumn(LField.DisplayLabel, AutoColumnWidth(LField));
    LCol.DataField := LField.FieldName;
    LCol.ReadOnly := LField.ReadOnly;
    MapFieldToColumn(LField, LCol);

    // 필드 마스크/서식을 컬럼에 반영(에디터·표시에 사용됨).
    if LField.EditMask <> '' then
    begin
      LCol.EditMask := LField.EditMask;
    end;

    if (LField is TNumericField) and (TNumericField(LField).DisplayFormat <> '') then
    begin
      LCol.DisplayFormat := TNumericField(LField).DisplayFormat;
    end
    else
    if (LField is TDateTimeField) and (TDateTimeField(LField).DisplayFormat <> '') then
    begin
      LCol.DisplayFormat := TDateTimeField(LField).DisplayFormat;
    end;
  end;
end;

procedure TDBTreeList.BuildTree;
begin
  FBuiltCount := -1;

  { 주의: 데이터셋이 바뀔 때마다 노드를 <b>통째로 다시 만든다</b> — 그대로 두면 사용자가 켠
    체크와 다중 선택이 매번 조용히 사라진다(레코드는 그대로인데 화면만 초기화되므로 버그로
    보이지도 않는다). 노드가 파괴되기 전에 <b>키 값</b>으로 떠 두고, 새 노드에 되돌린다.
    주의: 캡처는 반드시 FNodeKeys 를 비우기 <b>전에</b> — 비운 뒤에는 어느 노드가 어느 레코드였는지
    알 수 없다. }
  var LCheckedKeys := CaptureKeys(True);
  var LSelectedKeys := CaptureKeys(False);
  // 추가·삭제·필터로 다시 지을 때 펼쳐 둔 가지가 접히지 않게 한다.
  var LExpandedKeys := CaptureExpandedKeys;

  { 아래 경로들이 노드를 해제한다 — 해제된 포인터를 키로 든 항목을 남기지 않는다. }
  FNodeKeys.Clear;

  var LDs := FDataLink.DataSet;
  if (LDs = nil) or (not LDs.Active) then
  begin
    Nodes.Clear;
    Exit;
  end;

  // 모드별 필수 필드명이 아직 설정되지 않았으면(디자인타임 배선 도중 등) 구축을 시도하지 않는다.
  // 설정 미완료는 정상 상태이므로 별도 로깅 없이 조용히 스킵한다.
  if FHierarchyMode = hmLevel then
  begin
    if FLevelField = '' then
    begin
      Nodes.Clear;
      Exit;
    end;
  end
  else
  begin
    if (FKeyField = '') or (FParentField = '') then
    begin
      Nodes.Clear;
      Exit;
    end;
  end;

  LDs.DisableControls;
  try
    var LBm := LDs.GetBookmark;
    try
      if FHierarchyMode = hmLevel then
      begin
        BuildTreeLevel;
      end
      else
      begin
        BuildTreeSelfRef;
      end;

      { EnableControls 가 곧바로 DataSetChanged 를 보낸다 — 그 전에 적어 둬야 재구축이 되풀이되지 않는다. }
      FBuiltCount := LDs.RecordCount;
    finally
      if LDs.BookmarkValid(LBm) then
      begin
        LDs.GotoBookmark(LBm);
      end;

      LDs.FreeBookmark(LBm);
    end;
  finally
    LDs.EnableControls;
  end;

  { 새 노드가 다 만들어진 뒤에 되돌린다(FNodeKeys 가 다시 채워져 있어야 짝을 찾는다). }
  RestoreKeys(LCheckedKeys, LSelectedKeys, LExpandedKeys);
end;

procedure TDBTreeList.BuildTreeLevel;
begin
  var LDs := FDataLink.DataSet;

  // 필드가 없으면(오타 등) 예외 대신 경고 로그 후 조용히 종료한다.
  var LLevelFld := LDs.FindField(FLevelField);
  if LLevelFld = nil then
  begin
    TLog.Instance.Warn(Format('트리 구축: 필드 %s 를 찾을 수 없음', [FLevelField]), 'TreeList');
    Nodes.Clear;
    Exit;
  end;

  // 컬럼·키 필드는 레코드마다가 아니라 한 번만 찾는다.
  var LFields := ResolveColumnFields;
  var LKeyFld: TField := nil;
  if FKeyField <> '' then
  begin
    LKeyFld := LDs.FindField(FKeyField);
  end;

  var LStack := TList<TTreeListNode>.Create;   // index = level
  try
    BeginUpdate;
    try
      Nodes.Clear;
      LStack.Clear;

      LDs.First;
      while not LDs.Eof do
      begin
        var LLevel := LLevelFld.AsInteger;
        if LLevel < 0 then
        begin
          LLevel := 0;
        end;

        var LParent: TTreeListNode := nil;
        if (LLevel > 0) and (LLevel - 1 < LStack.Count) then
        begin
          LParent := LStack[LLevel - 1];
        end;

        var LNodeKey := '';
        if LKeyFld <> nil then
        begin
          LNodeKey := LKeyFld.AsString;
        end;

        var LNode := AddNodeWithValues(LParent, ReadRowValues(LFields), LDs.RecNo, LKeyFld <> nil, LNodeKey);

        // 스택을 현재 레벨까지 맞춘다.
        while LStack.Count > LLevel do
        begin
          LStack.Delete(LStack.Count - 1);
        end;

        if LStack.Count = LLevel then
        begin
          LStack.Add(LNode);
        end
        else
        begin
          LStack[LLevel] := LNode;
        end;

        LDs.Next;
      end;
    finally
      EndUpdate;
    end;
  finally
    LStack.Free;
  end;
end;

procedure TDBTreeList.BuildTreeSelfRef;
begin
  var LDs := FDataLink.DataSet;

  // 필드가 없으면(오타 등) 예외 대신 경고 로그 후 조용히 종료한다.
  var LKeyFld := LDs.FindField(FKeyField);
  if LKeyFld = nil then
  begin
    TLog.Instance.Warn(Format('트리 구축: 필드 %s 를 찾을 수 없음', [FKeyField]), 'TreeList');
    Nodes.Clear;
    Exit;
  end;

  var LParFld := LDs.FindField(FParentField);
  if LParFld = nil then
  begin
    TLog.Instance.Warn(Format('트리 구축: 필드 %s 를 찾을 수 없음', [FParentField]), 'TreeList');
    Nodes.Clear;
    Exit;
  end;

  { 주의: 레코드를 한 번만 읽어(필드는 한 번 찾아 둔다) 부모 → 자식 목록을 만들고, 루트에서
    내려가며 노드를 만든다. 전체 O(n). 「부모가 준비된 레코드를 붙인다」를 반복하면 패스
    수만큼 O(n) 이 되풀이된다.
    형제 순서는 <b>데이터셋 순서</b>다. 사전(TDictionary) 열거 순서를 쓰면 해시에 따라
    갈려 같은 데이터도 레코드 수가 바뀌면 순서가 달라진다.
    같은 키가 둘 이상이면 자식은 뒤의 레코드 밑으로 간다(키 → 레코드 사전이 마지막 것을 남긴다). }
  var LFields := ResolveColumnFields;
  var LRootText := VarToStr(FRootValue);

  var LRecNos := TList<Integer>.Create;
  var LKeys := TList<string>.Create;
  // FNodeKeys 에는 AsString 을 적는다 — 부모 판정용 LKeys(VarToStr(Value))와 갈리는 타입이 있다.
  var LNodeKeys := TList<string>.Create;
  var LParents := TList<string>.Create;
  var LValues := TList<TTreeListRecord>.Create;
  var LKeyToRec := TDictionary<string, Integer>.Create;
  try
    LDs.First;
    while not LDs.Eof do
    begin
      var LKey := VarToStr(LKeyFld.Value);
      LKeyToRec.AddOrSetValue(LKey, LKeys.Count);
      LRecNos.Add(LDs.RecNo);
      LKeys.Add(LKey);
      LNodeKeys.Add(LKeyFld.AsString);
      LParents.Add(VarToStr(LParFld.Value));
      LValues.Add(ReadRowValues(LFields));
      LDs.Next;
    end;

    var LCount := LKeys.Count;

    { 자식 목록 — 레코드 순서를 지키는 연결 목록(첫 자식·다음 형제·마지막 자식). }
    var LFirstChild: TArray<Integer>;
    var LLastChild: TArray<Integer>;
    var LNextSibling: TArray<Integer>;
    SetLength(LFirstChild, LCount);
    SetLength(LLastChild, LCount);
    SetLength(LNextSibling, LCount);
    for var I := 0 to LCount - 1 do
    begin
      LFirstChild[I] := -1;
      LLastChild[I] := -1;
      LNextSibling[I] := -1;
    end;

    var LRoots := TList<Integer>.Create;
    try
      for var I := 0 to LCount - 1 do
      begin
        var LPar := LParents[I];
        var LParIdx := -1;

        // RootValue 판정: 부모값이 비었거나 RootValue 와 같거나 Key맵에 없으면 루트.
        if (LPar = '') or SameText(LPar, LRootText) or (not LKeyToRec.TryGetValue(LPar, LParIdx)) then
        begin
          LRoots.Add(I);
          Continue;
        end;

        if LLastChild[LParIdx] < 0 then
        begin
          LFirstChild[LParIdx] := I;
        end
        else
        begin
          LNextSibling[LLastChild[LParIdx]] := I;
        end;

        LLastChild[LParIdx] := I;
      end;

      var LBuilt: TArray<Boolean>;
      SetLength(LBuilt, LCount);

      BeginUpdate;
      try
        Nodes.Clear;

        { 루트마다 너비 우선으로 내려간다 — 재귀가 아니라 깊은 사슬에서도 스택이 넘치지 않는다. }
        var LQueueIdx := TList<Integer>.Create;
        var LQueueNode := TList<TTreeListNode>.Create;
        try
          for var LRoot in LRoots do
          begin
            LQueueIdx.Clear;
            LQueueNode.Clear;
            LBuilt[LRoot] := True;
            LQueueIdx.Add(LRoot);
            LQueueNode.Add(AddNodeWithValues(nil, LValues[LRoot], LRecNos[LRoot], True, LNodeKeys[LRoot]));

            var LHead := 0;
            while LHead < LQueueIdx.Count do
            begin
              var LIdx := LQueueIdx[LHead];
              var LNode := LQueueNode[LHead];
              Inc(LHead);

              var LChild := LFirstChild[LIdx];
              while LChild >= 0 do
              begin
                if not LBuilt[LChild] then
                begin
                  LBuilt[LChild] := True;
                  LQueueIdx.Add(LChild);
                  LQueueNode.Add(AddNodeWithValues(LNode, LValues[LChild], LRecNos[LChild], True, LNodeKeys[LChild]));
                end;

                LChild := LNextSibling[LChild];
              end;
            end;
          end;
        finally
          LQueueNode.Free;
          LQueueIdx.Free;
        end;

        // 순환/미아: 루트에서 닿지 않은 레코드는 루트로 폴백 + 로깅.
        for var I := 0 to LCount - 1 do
        begin
          if LBuilt[I] then
          begin
            Continue;
          end;

          AddNodeWithValues(nil, LValues[I], LRecNos[I], True, LNodeKeys[I]);
          TLog.Instance.Warn(Format('트리 구축: 부모 미해결 레코드 RecNo=%d 를 루트로 폴백', [LRecNos[I]]), 'TreeList');
        end;
      finally
        EndUpdate;
      end;
    finally
      LRoots.Free;
    end;
  finally
    LKeyToRec.Free;
    LValues.Free;
    LParents.Free;
    LNodeKeys.Free;
    LKeys.Free;
    LRecNos.Free;
  end;
end;

procedure TDBTreeList.DataLinkActiveChanged;
begin
  if FDataLink.Active then
  begin
    AutoCreateColumns;
    BuildTree;
  end
  else
  begin
    if FAutoColumns then
    begin
      Columns.Clear;
      FAutoColumns := False;
    end;

    Nodes.Clear;
    FBuiltCount := -1;
  end;

  Invalidate;
end;

function TDBTreeList.SeekNodeRecord(ANode: TTreeListNode): Boolean;
begin
  Result := False;

  var LDs := FDataLink.DataSet;
  if (LDs = nil) or not LDs.Active or (ANode = nil) then
  begin
    Exit;
  end;

  LDs.RecNo := ANode.Tag;

  { 주의: 노드는 지을 때의 <b>레코드 번호</b>를 들고 있다. 그 뒤로 데이터셋의 순서가 달라지면(정렬 변경, 건수가 같은
    재조회·필터 교체, 정렬 키 수정) 그 번호는 다른 레코드다 — 그대로 쓰면 다른 레코드를 고치거나 지운다.
    키 필드가 있으면 그 값으로 확인하고, 어긋났으면 키로 다시 찾는다. 다음 통지에서 트리를 다시 짓게 표시해 둔다. }
  var LKey: string;
  if (FKeyField = '') or not FNodeKeys.TryGetValue(ANode, LKey) then
  begin
    Exit(LDs.RecNo = ANode.Tag);
  end;

  var LKeyFld := LDs.FindField(FKeyField);
  if LKeyFld = nil then
  begin
    Exit(LDs.RecNo = ANode.Tag);
  end;

  if LKeyFld.AsString = LKey then
  begin
    Exit(True);
  end;

  FBuiltCount := -1;
  Result := LDs.Locate(FKeyField, LKey, []);
  if Result then
  begin
    ANode.Tag := LDs.RecNo;
  end;
end;

procedure TDBTreeList.DataLinkChanged;
begin
  var LDs := FDataLink.DataSet;

  { 편집·삽입 중에는 손대지 않는다 — 재구축은 커서를 옮겨 조기 Post 를 부르고, 편집 중인
    값은 ReadCell 이 라이브 필드에서 읽는다. }
  if (LDs <> nil) and LDs.Active and (LDs.State = dsBrowse) then
  begin
    { 레코드 수가 바뀌었으면 추가·삭제·필터다 — 노드의 Tag(RecNo)가 전부 어긋났으므로 다시 짓는다.
      같으면 값만 바뀐 것이고, Post·Cancel 뒤의 커서는 바로 그 레코드 위에 있다. }
    if (LDs.RecordCount >= 0) and (LDs.RecordCount <> FBuiltCount) then
    begin
      BuildTree;
    end
    else
    begin
      RefreshCurrentNode;
    end;
  end;

  Invalidate;
end;

function TDBTreeList.IsNodeRecord(ANode: TTreeListNode): Boolean;
begin
  var LDs := FDataLink.DataSet;
  if (ANode = nil) or (LDs = nil) or not LDs.Active then
  begin
    Exit(False);
  end;

  { SeekNodeRecord 와 같은 까닭으로 키가 있으면 키로 본다 }
  var LKey: string;
  var LKeyFld: TField := if FKeyField <> '' then LDs.FindField(FKeyField) else nil;
  if (LKeyFld <> nil) and FNodeKeys.TryGetValue(ANode, LKey) then
  begin
    Exit(LKeyFld.AsString = LKey);
  end;

  Result := LDs.RecNo = ANode.Tag;
end;

procedure TDBTreeList.DataLinkEditingChanged;
begin
  if FDataLink.Editing then
  begin
    FEditsRecord := FDataLink.DataSet.State = dsEdit;
    Exit;
  end;

  { 취소했다(Post 는 DataLinkUpdateData 가 먼저 셀을 넣는다). 남겨 두면 셀을 떠날 때 취소한 값이 들어간다. 다른 레코드의
    편집이 끝난 것이면 치던 셀은 그대로 둔다 — 트리는 현재 레코드가 아닌 노드도 고친다. }
  var LEdited := FEditsRecord;
  FEditsRecord := False;
  if LEdited and not FWriting and HoldsTyped and IsNodeRecord(VisibleNode(Row)) then
  begin
    RecordCancelled;
  end;
end;

procedure TDBTreeList.DataLinkUpdateData;
begin
  { Post 직전이다 — TGridDataBinder.DataLinkUpdateData 와 같다. 치던 셀이 다른 레코드의 것이면 이 Post 와 상관없다 }
  if FWriting or FPosting or not HoldsTyped or not IsNodeRecord(VisibleNode(Row)) then
  begin
    Exit;
  end;

  FPosting := True;
  try
    var LReason: string;
    if InputUnread(LReason) then
    begin
      DatabaseError(LReason);
    end;
  finally
    FPosting := False;
  end;
end;

procedure TDBTreeList.BeforeGiveUp;
begin
  { TGridDataBinder.EditBeforeGiveUp 와 같다: 셀은 떠날 때에야 레코드를 고치기 시작하므로, 먼저 편집 상태로 두어야
    취소 처리기의 DataSet.Cancel 이 할 일이 있다. 고치던 노드의 레코드로 옮긴다 }
  var LDs := FDataLink.DataSet;
  if not (dtEditing in FOptions) or (LDs = nil) or (LDs.State <> dsBrowse) or not EditorChanged then
  begin
    Exit;
  end;

  FWriting := True;
  try
    if SeekNodeRecord(VisibleNode(Row)) then
    begin
      FDataLink.Edit;
    end;
  finally
    FWriting := False;
  end;
end;

procedure TDBTreeList.DataLinkLayoutChanged;
begin
  if FDataLink.Active then
  begin
    AutoCreateColumns;
    BuildTree;
  end;

  Invalidate;
end;

function TDBTreeList.GetDataSource: TDataSource;
begin
  Result := FDataLink.DataSource;
end;


procedure TDBTreeList.KeyDown(var Key: Word; Shift: TShiftState);
begin
  var LDs := FDataLink.DataSet;

  if (Key = VK_DELETE) and (ssCtrl in Shift) and (dtEditing in FOptions)
    and (LDs <> nil) and LDs.Active and (not LDs.IsEmpty) then
  begin
    var LConfirm := True;
    if dtConfirmDelete in FOptions then
    begin
      LConfirm := Vcl.Base.Forms.Application.MessageBox(PChar(SLang('dbtreelist.delete.confirm')),
        PChar(SLang('dbtreelist.delete.title')), MB_YESNO or MB_ICONQUESTION) = IDYES;
    end;

    if LConfirm then
    begin
      var LSel := Selected;
      if LSel <> nil then
      begin
        // 고른 노드의 레코드를 확실히 찾았을 때만 지운다 — 못 찾으면 다른 레코드를 지우게 된다.
        if SeekNodeRecord(LSel) then
        begin
          LDs.Delete;   // 레코드 수가 줄어 DataLinkChanged 가 재구축한다
        end;
      end;
    end;

    Key := 0;
    Exit;
  end;

  inherited;
end;

procedure TDBTreeList.Notification(AComponent: TComponent; AOperation: TOperation);
begin
  inherited;

  if (AOperation = opRemove) and (FDataLink <> nil) and (AComponent = DataSource) then
  begin
    DataSource := nil;
  end;
end;

function TDBTreeList.ReadCell(ANode: TTreeListNode; ACol: Integer): string;
begin
  // ANode 가 nil 이면 inherited(ANode.Cells 접근)로 위임 시 AV 이므로 즉시 빈 문자열 반환.
  if ANode = nil then
  begin
    Result := '';
    Exit;
  end;

  var LDs := FDataLink.DataSet;
  if (LDs = nil) or (not FDataLink.Active) then
  begin
    Result := inherited ReadCell(ANode, ACol);   // 노드 Cells 폴백
    Exit;
  end;

  // 편집/삽입 중인 현재 레코드는 RecNo 이동 없이 라이브 필드에서 읽는다
  // (이동하면 CheckBrowseMode 로 조기 Post 가 유발되므로 — Vcl.DBGrids.HandleGetCellText 참고).
  if (LDs.State in [dsEdit, dsInsert]) and (LDs.RecNo = ANode.Tag) then
  begin
    Result := '';
    if (ACol >= 0) and (ACol < Columns.Count) then
    begin
      var LFld := Columns[ACol].DataField;
      if LFld <> '' then
      begin
        var LF := LDs.FindField(LFld);
        if LF <> nil then
        begin
          Result := LF.DisplayText;
        end;
      end;
    end;

    Exit;
  end;

  { 주의: 그리기 중에 커서를 옮기지 않는다 — 셀 값은 구축 때 노드에 담아 두었고 바뀌면
    DataLinkChanged 가 고쳐 쓴다. 셀마다 RecNo 를 옮겨 읽으면 그린 뒤 데이터셋의
    현재 레코드가 마지막에 그린 행으로 가 있고(같은 데이터셋을 쓰는 다른 컨트롤이 따라
    움직인다), 그 이동의 통지가 다시 그리기를 불러 끝없이 돌 수도 있다. }
  Result := inherited ReadCell(ANode, ACol);
end;

procedure TDBTreeList.RefreshCurrentNode;
begin
  var LDs := FDataLink.DataSet;
  if LDs.IsEmpty then
  begin
    Exit;
  end;

  var LRecNo := LDs.RecNo;
  for var LNode in AllNodes do
  begin
    if LNode.Tag = LRecNo then
    begin
      var LValues := ReadRowValues(ResolveColumnFields);
      for var I := 0 to High(LValues.Texts) do
      begin
        LNode.Cells[I] := LValues.Texts[I];
      end;

      LNode.Values := LValues.Values;

      Exit;
    end;
  end;
end;

function TDBTreeList.IsRootValueStored: Boolean;
begin
  Result := not VarIsNull(FRootValue);
end;

procedure TDBTreeList.SetDataSource(AValue: TDataSource);
begin
  FDataLink.DataSource := AValue;

  if AValue <> nil then
  begin
    AValue.FreeNotification(Self);
  end;
end;

procedure TDBTreeList.SetLevelField(const AValue: string);
begin
  if FLevelField = AValue then
  begin
    Exit;
  end;

  FLevelField := AValue;

  // 깊이 필드가 바뀌면 계층이 달라진다 — 키·부모 필드와 같이 다시 짓는다.
  if FDataLink.Active then
  begin
    BuildTree;
  end;
end;

procedure TDBTreeList.SetKeyField(const AValue: string);
begin
  if FKeyField = AValue then
  begin
    Exit;
  end;

  FKeyField := AValue;

  if FDataLink.Active then
  begin
    BuildTree;
  end;
end;

procedure TDBTreeList.SetParentField(const AValue: string);
begin
  if FParentField = AValue then
  begin
    Exit;
  end;

  FParentField := AValue;

  if FDataLink.Active then
  begin
    BuildTree;
  end;
end;

procedure TDBTreeList.WriteCell(ANode: TTreeListNode; ACol: Integer; const AText: string);
begin
  if not (dtEditing in FOptions) then
  begin
    Exit;
  end;

  var LDs := FDataLink.DataSet;
  if (LDs = nil) or (not LDs.Active) or (ANode = nil) then
  begin
    Exit;
  end;

  if (ACol < 0) or (ACol >= Columns.Count) then
  begin
    Exit;
  end;

  var LFldName := Columns[ACol].DataField;
  if LFldName = '' then
  begin
    Exit;
  end;

  { 데이터셋이 Post 하며 묻는다: 그 Post 가 값을 넣고, 거부되면 그 Post 가 멈춘다 }
  if FPosting then
  begin
    var LPosted := LDs.FindField(LFldName);
    if LPosted <> nil then
    begin
      AssignFieldFromText(LPosted, Columns[ACol].ColumnType, AText);
    end;

    Exit;
  end;

  FWriting := True;
  try
    WriteRecord(ANode, LFldName, Columns[ACol].ColumnType, AText);
  finally
    FWriting := False;
  end;
end;

procedure TDBTreeList.WriteRecord(ANode: TTreeListNode; const AFieldName: string; AColumnType: TColumnType;
  const AText: string);
begin
  var LDs := FDataLink.DataSet;
  if not SeekNodeRecord(ANode) then
  begin
    Exit;
  end;

  if not FDataLink.Edit then
  begin
    Exit;
  end;

  { 주의: 글자를 필드 형으로 바꾸다 실패하거나(숫자 칸에 글자) Post 가 거부되면 편집을 거둔다. 남겨 두면 다음 셀을
    쓸 때의 커서 이동이 이 반쯤 고친 레코드를 확정해 버린다. }
  try
    var LField := LDs.FindField(AFieldName);
    if LField <> nil then
    begin
      AssignFieldFromText(LField, AColumnType, AText);
    end;

    // 노드 셀은 Post 의 통지(DataLinkChanged → RefreshCurrentNode)가 필드의 표시 글자로 고쳐 쓴다.
    LDs.Post;
  except
    LDs.Cancel;
    raise;
  end;
end;

{$ENDREGION}


{ ---- SCDbVerticalGrid ---- }


{$REGION 'TDBVertGridDataLink'}

constructor TDBVertGridDataLink.Create(AGrid: TDBVerticalGrid);
begin
  inherited Create;

  FGrid := AGrid;
end;

procedure TDBVertGridDataLink.ActiveChanged;
begin
  FGrid.DataLinkActiveChanged;
end;

procedure TDBVertGridDataLink.DataSetChanged;
begin
  if IsScanEcho(DataSet) then
  begin
    Exit;
  end;

  FGrid.DataLinkChanged;
end;

procedure TDBVertGridDataLink.DataSetScrolled(ADistance: Integer);
begin
  FGrid.DataLinkScrolled;
end;

procedure TDBVertGridDataLink.EditingChanged;
begin
  if not Editing then
  begin
    FGrid.DataLinkCancelled;
  end;
end;

procedure TDBVertGridDataLink.LayoutChanged;
begin
  FGrid.DataLinkLayoutChanged;
end;

procedure TDBVertGridDataLink.UpdateData;
begin
  FGrid.DataLinkUpdateData;
end;

procedure TDBVertGridDataLink.RecordChanged(AField: TField);
begin
  FGrid.DataLinkRecordChanged(AField);
end;

{$ENDREGION}

{$REGION 'TDBVerticalGrid'}

constructor TDBVerticalGrid.Create(AOwner: TComponent);
begin
  inherited;

  FDataLink := TDBVertGridDataLink.Create(Self);
end;

destructor TDBVerticalGrid.Destroy;
begin
  { 커서를 먼저 놓는다 — 링크가 사라진 뒤에 커서가 데이터셋을 만지는 일이 없게. }
  ReleaseCursor;

  FreeAndNil(FDataLink);

  inherited;
end;

procedure TDBVerticalGrid.ReleaseCursor;
begin
  FCursor := nil;
  FCursorDataSet := nil;
end;

function TDBVerticalGrid.Cursor: IDataCursor;
begin
  var LDs := FDataLink.DataSet;
  if (LDs = nil) or not FDataLink.Active then
  begin
    Exit(nil);
  end;

  { 같은 DataSource 라도 DataSet 이 갈릴 수 있다 — 어댑터는 생성 시점의 데이터셋을
    붙들고 있으므로 바뀌었으면 새로 만든다. }
  if (FCursor = nil) or (FCursorDataSet <> LDs) then
  begin
    FCursor := TDataSetCursor.Create(LDs);
    FCursorDataSet := LDs;
  end;

  Result := FCursor;
end;

function TDBVerticalGrid.FieldIndexOfRow(ARow: Integer): Integer;
begin
  Result := -1;

  var LRow := RowAt(ARow);
  if (LRow = nil) or (LRow.DataField = '') then
  begin
    Exit;
  end;

  var LCursor := Cursor;
  if LCursor = nil then
  begin
    Exit;
  end;

  Result := LCursor.IndexOfField(LRow.DataField);
end;

function TDBVerticalGrid.RowsWritten: TBytes;
begin
  var Stream := TBytesStream.Create;
  try
    var Writer := TWriter.Create(Stream, 4096);
    try
      Writer.WriteCollection(Rows);
    finally
      Writer.Free;
    end;
    Result := Copy(Stream.Bytes, 0, Stream.Size);
  finally
    Stream.Free;
  end;
end;

procedure TDBVerticalGrid.KeepChangedRows;
begin
  if not FAutoRows or not (csDesigning in ComponentState) then
    Exit;
  var Now := RowsWritten;
  if (Length(Now) <> Length(FAutoRowsAsMade)) or not CompareMem(Pointer(Now), Pointer(FAutoRowsAsMade), Length(Now)) then
    FAutoRows := False;
end;

{ 필드에서 저절로 나온 행은 적지 않는다. 적으면 다음에 열 때 정해 둔 행이 되어, 필드가 바뀌어도 따라가지 않는다 }
function TDBVerticalGrid.IsRowsStored: Boolean;
begin
  KeepChangedRows;
  Result := inherited and not (FAutoRows and (csDesigning in ComponentState));
end;

procedure TDBVerticalGrid.AutoCreateRows;
begin
  var LDs := FDataLink.DataSet;
  if LDs = nil then
  begin
    Exit;
  end;

  KeepChangedRows;
  // 사용자가 직접 정의한 행(자동생성 아님)이 있으면 건드리지 않는다.
  if (Rows.Count > 0) and not FAutoRows then
  begin
    Exit;
  end;

  Rows.Clear;
  FAutoRows := True;

  for var I := 0 to LDs.FieldCount - 1 do
  begin
    var LField := LDs.Fields[I];
    if not LField.Visible then
    begin
      Continue;
    end;

    var LRow := Rows.AddRow(LField.DisplayLabel, LField.FieldName);
    LRow.ReadOnly := LField.ReadOnly;

    var LColumnType: TColumnType;
    var LEditorKind: TEditorKind;
    MapFieldToEditor(LField, LColumnType, LEditorKind);
    LRow.ColumnType := LColumnType;
    LRow.EditorKind := LEditorKind;

    if LField.EditMask <> '' then
    begin
      LRow.EditMask := LField.EditMask;
    end;

    if (LField is TNumericField) and (TNumericField(LField).DisplayFormat <> '') then
    begin
      LRow.DisplayFormat := TNumericField(LField).DisplayFormat;
    end
    else
    if (LField is TDateTimeField) and (TDateTimeField(LField).DisplayFormat <> '') then
    begin
      LRow.DisplayFormat := TDateTimeField(LField).DisplayFormat;
    end;
  end;

  if csDesigning in ComponentState then
    FAutoRowsAsMade := RowsWritten;
end;

procedure TDBVerticalGrid.RefreshRecordCount;
begin
  { 단일 모드는 값 열이 언제나 하나다 — 레코드 수를 따라갈 이유가 없다. }
  if LayoutStyle = vlsSingleRecord then
  begin
    Exit;
  end;

  var LCursor := Cursor;
  if LCursor = nil then
  begin
    RecordCount := 0;

    Exit;
  end;

  RecordCount := LCursor.RecordCount;
end;

function TDBVerticalGrid.GetCellText(ARow, ARecord: Integer): string;
begin
  var LCursor := Cursor;
  if LCursor = nil then
  begin
    { 데이터셋이 없으면 수동/가상 모드로 동작한다 — 디자인타임에도 모양을 볼 수 있어야 한다. }
    Exit(inherited GetCellText(ARow, ARecord));
  end;

  Result := '';

  var LFieldIndex := FieldIndexOfRow(ARow);
  if LFieldIndex < 0 then
  begin
    Exit;
  end;

  { 단일 모드는 언제나 현재 레코드를 본다. }
  if LayoutStyle = vlsSingleRecord then
  begin
    Exit(LCursor.GetAsString(LFieldIndex));
  end;

  if (ARecord < 0) or (ARecord >= LCursor.RecordCount) then
  begin
    Exit;
  end;

  { 주의: 편집·삽입 중인 <b>현재</b> 레코드는 이동 없이 라이브 값에서 읽는다. 사용자가 친 값은
    아직 확정되지 않아 임의 행 접근으로는 보이지 않는다. }
  if (LCursor.State in [dstEdit, dstInsert]) and (LCursor.RecNo = ARecord) then
  begin
    Exit(LCursor.GetAsString(LFieldIndex));
  end;

  { 페인트 중이면 바깥 스캔이 이미 열려 있어 여기 호출은 카운트만 올린다. 페인트 밖
    (편집기 시작 등)에서 들어온 경우에만 실제로 열고 닫힌다.
    주의: 위험한 이동(편집 중 다른 레코드)은 어댑터가 거부하므로 여기서 상태를 다시 보지 않는다. }
  LCursor.BeginScan;
  try
    Result := LCursor.GetAsStringAt(ARecord, LFieldIndex);
  finally
    LCursor.EndScan;
  end;
end;

function TDBVerticalGrid.HasOwnText(ARow: Integer): Boolean;
begin
  var LField := FieldIndexOfRow(ARow);
  Result := (LField >= 0) and Assigned(FDataLink.DataSet.Fields[LField].OnGetText);
end;

function TDBVerticalGrid.EditContext(ARow: Integer): TInplaceEditContext;
begin
  Result := inherited EditContext(ARow);

  var LField := FieldIndexOfRow(ARow);
  if LField >= 0 then
  begin
    AddFieldLimits(FDataLink.DataSet.Fields[LField], Result);
  end;
end;

function TDBVerticalGrid.ShownFormat(ARow: Integer): string;
begin
  var LField := FieldIndexOfRow(ARow);
  Result := if LField >= 0 then FieldDisplayFormat(FDataLink.DataSet.Fields[LField]) else '';
end;

function TDBVerticalGrid.ReadCellValue(ARow, ARecord: Integer; out AValue: TGridCellValue): Boolean;
begin
  AValue := Default(TGridCellValue);
  var LCursor := Cursor;
  var LField := FieldIndexOfRow(ARow);
  Result := (CursorValueKind(LCursor, LField) <> gvkText) and not HasOwnText(ARow);
  if not Result then
  begin
    Exit;
  end;

  { 현재 레코드와 편집 중인 레코드는 옮기지 않고 읽는다 — GetCellText 와 같다 }
  if (LayoutStyle = vlsSingleRecord) or
    ((LCursor.State in [dstEdit, dstInsert]) and (LCursor.RecNo = ARecord)) then
  begin
    AValue := CursorCellValue(LCursor, LField);
    Exit;
  end;

  AValue.Kind := gvkEmpty;
  if (ARecord < 0) or (ARecord >= LCursor.RecordCount) then
  begin
    Exit;
  end;

  LCursor.BeginScan;
  try
    AValue := CursorCellValue(LCursor, LField, ARecord);
  finally
    LCursor.EndScan;
  end;
end;

procedure TDBVerticalGrid.SetCellText(ARow, ARecord: Integer; const AText: string);
begin
  var LCursor := Cursor;
  if LCursor = nil then
  begin
    inherited SetCellText(ARow, ARecord, AText);

    Exit;
  end;

  if ReadOnly then
  begin
    Exit;
  end;

  var LRow := RowAt(ARow);
  if (LRow = nil) or LRow.ReadOnly then
  begin
    Exit;
  end;

  var LFieldIndex := FieldIndexOfRow(ARow);
  if LFieldIndex < 0 then
  begin
    Exit;
  end;

  { 단일 모드에서 고칠 대상은 화면에 보이는 그 레코드 — 곧 현재 레코드다. }
  var LTarget := ARecord;
  if LayoutStyle = vlsSingleRecord then
  begin
    LTarget := LCursor.RecNo;
  end;

  { 주의: 셀마다 새 바인딩을 만든다 — 하나를 캐시해 대상만 갈아 끼우면 들고 있던 참조가
    조용히 다른 셀을 가리킨다. 쓰기는 사용자가 셀을 확정할 때 한 번이라 부담이 없다. }
  var LBinding := LCursor.BindFieldAt(LTarget, LFieldIndex);
  if not LBinding.BeginEdit then
  begin
    { 계산·조회 필드나 읽기전용 소스 — 조용히 삼키면 "입력이 사라지는" 것으로 보인다. }
    TLog.Instance.Warn(System.SysUtils.Format('셀을 편집할 수 없어 입력을 버렸다: %s (레코드 %d)',
      [LRow.DataField, LTarget]), 'DBVGRID');

    Exit;
  end;

  try
    AssignBindingFromText(LBinding, LRow.ColumnType, AText, FormatSettings);

    { 값은 이미 레코드에 들어갔다. 여기서 Post 하지 않는 것이 요점 — 행을 옮길 때마다
      확정되면 여러 필드를 채우는 삽입 레코드가 첫 입력만으로 나간다. }
    LBinding.CommitRecord;
  except
    on E: Exception do
    begin
      TLog.Instance.Error(System.SysUtils.Format('셀 편집 반영 실패: %s = "%s" (%s: %s)',
        [LRow.DataField, AText, E.ClassName, E.Message]), 'DBVGRID');
      raise;
    end;
  end;
end;

procedure TDBVerticalGrid.Paint;
begin
  var LCursor := Cursor;
  if LCursor = nil then
  begin
    inherited;

    Exit;
  end;

  var LWasReading := FReadingCells;

  FReadingCells := True;
  LCursor.BeginScan;
  try
    inherited;
  finally
    LCursor.EndScan;
    FReadingCells := LWasReading;
  end;
end;

procedure TDBVerticalGrid.DataLinkActiveChanged;
begin
  if FDataLink.Active then
  begin
    AutoCreateRows;
  end
  else
  begin
    { 닫힌 데이터셋을 붙든 커서를 남겨 두지 않는다. }
    ReleaseCursor;

    KeepChangedRows;
    if FAutoRows then
    begin
      Rows.Clear;
      FAutoRows := False;
    end;
  end;

  RefreshRecordCount;
  Invalidate;
end;

procedure TDBVerticalGrid.DataLinkChanged;
begin
  if FReadingCells then
  begin
    Exit;
  end;

  RefreshRecordCount;
  Invalidate;
end;

procedure TDBVerticalGrid.DataLinkLayoutChanged;
begin
  if FReadingCells then
  begin
    Exit;
  end;

  if FDataLink.Active then
  begin
    AutoCreateRows;
  end;

  RefreshRecordCount;
  Invalidate;
end;

procedure TDBVerticalGrid.DataLinkUpdateData;
begin
  if FReadingCells then
  begin
    Exit;
  end;

  { Post 직전이다 — TGridDataBinder.DataLinkUpdateData 와 같다 }
  var LReason: string;
  if InputUnread(LReason) then
  begin
    DatabaseError(LReason);
  end;
end;

procedure TDBVerticalGrid.DataLinkCancelled;
begin
  if not FReadingCells then
  begin
    RecordCancelled;
  end;
end;

procedure TDBVerticalGrid.BeforeGiveUp;
begin
  { TGridDataBinder.EditBeforeGiveUp 와 같다. 여러 레코드를 펼친 그리드는 고치는 열이 현재 레코드가 아닐 수 있어 그대로 둔다 }
  if (LayoutStyle = vlsSingleRecord) and FDataLink.Active and not FDataLink.Editing and EditorChanged then
  begin
    FDataLink.Edit;
  end;
end;

procedure TDBVerticalGrid.DataLinkRecordChanged(AField: TField);
begin
  if FReadingCells then
  begin
    Exit;
  end;

  Invalidate;
end;

procedure TDBVerticalGrid.DataLinkScrolled;
begin
  if FReadingCells then
  begin
    Exit;
  end;

  { 단일 모드는 현재 레코드가 곧 화면 내용이라 이동만으로 전부 다시 그려야 한다. }
  Invalidate;
end;

procedure TDBVerticalGrid.Notification(AComponent: TComponent; AOperation: TOperation);
begin
  inherited;

  if (AOperation = opRemove) and (FDataLink <> nil) and (AComponent = DataSource) then
  begin
    DataSource := nil;
  end;
end;

function TDBVerticalGrid.GetDataSource: TDataSource;
begin
  Result := FDataLink.DataSource;
end;

procedure TDBVerticalGrid.SetDataSource(AValue: TDataSource);
begin
  { 소스가 갈리면 커서를 먼저 놓는다 — 어댑터가 옛 데이터셋을 붙들고 있게 두지 않는다. }
  ReleaseCursor;

  FDataLink.DataSource := AValue;

  if AValue <> nil then
  begin
    AValue.FreeNotification(Self);
  end;

  RefreshRecordCount;
  Invalidate;
end;

{$ENDREGION}


initialization
  { Vcl.DBGrids }

  { the form file finds them by name (the palette's Data Controls page; the data source and the in-memory dataset
    they are bound to: Data Access) }
  RegisterClasses([TDataSource, TMemoryDataSet, TDBGrid]);


end.
