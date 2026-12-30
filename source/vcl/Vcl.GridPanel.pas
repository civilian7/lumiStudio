/// <summary>
///   Row/column grid layout container. A simple SC D2D counterpart of the VCL TGridPanel.
/// </summary>
unit Vcl.GridPanel;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Types,
  System.Classes,
  System.Generics.Collections,
  System.UITypes,
  Winapi.Windows,
  Winapi.Messages,
  Vcl.Base.Controls,
  Vcl.WinControls,
  Vcl.Color,
  Vcl.Controls,
  Vcl.Container,
  Vcl.Direct2D,
  Vcl.Themes,
  Vcl.UITypes;      { Theme(): asks tokens for the defaults of cell border lines and text color }
{$ENDREGION}

type
  /// <summary>
  ///   Grid cell size style.
  /// </summary>
  TGridSizeStyle = (
    gssAbsolute,
    gssPercent,
    gssAuto
  );

  /// <summary>
  ///   Grid column/row definition item.
  /// </summary>
  TGridBand = class(TCollectionItem)
  private
    FSizeStyle: TGridSizeStyle;
    FValue: Double;

    procedure SetSizeStyle(AValue: TGridSizeStyle);
    procedure SetValue(AValue: Double);
  public
    constructor Create(ACollection: TCollection); override;
    procedure Assign(ASource: TPersistent); override;

  published
    /// <summary>Size style (default gssPercent).</summary>
    /// <remarks>
    ///   Warning: <c>gssAuto</c> is not "content size" — absolute and percent bands take theirs and the
    ///   remaining space is split evenly among the auto bands. The child's size is not measured.
    ///   <para>They can be mixed: absolute bands take their place first, percent bands share the remaining length,
    ///   and auto bands split the rest evenly.</para>
    /// </remarks>
    property SizeStyle: TGridSizeStyle read FSizeStyle write SetSizeStyle default gssPercent;
    /// <summary>Size value. gssAbsolute: pixels (96 DPI logical), gssPercent: percentage (0-100), gssAuto: ignored.</summary>
    property Value: Double read FValue write SetValue;
  end;

  TCustomGridPanel = class;

  /// <summary>
  ///   Grid column/row collection.
  /// </summary>
  TGridBands = class(TControlOwnedCollection)
  private
    function GetItem(AIndex: Integer): TGridBand;
    procedure SetItem(AIndex: Integer; AValue: TGridBand);
  protected
    procedure Update(AItem: TCollectionItem); override;
  public
    constructor Create(AOwner: TPersistent);

    /// <summary>Adds a new band to the collection (default <c>gssPercent</c>).</summary>
    function Add: TGridBand; overload;
    /// <summary>
    ///   Adds a new band with its size given: a single line when assembling a layout in code.
    /// </summary>
    /// <param name="AValue">Size value. <c>gssAbsolute</c>=pixels (96 DPI logical),
    ///   <c>gssPercent</c>=percentage (0-100), <c>gssAuto</c>=ignored.</param>
    /// <param name="ASizeStyle">Size style (default <c>gssPercent</c>).</param>
    /// <returns>The added band.</returns>
    function Add(AValue: Double; ASizeStyle: TGridSizeStyle = gssPercent): TGridBand; overload;
    /// <summary>
    ///   Redefines the bands at once: deletes all existing bands and fills in the given values.
    /// </summary>
    /// <param name="AValues">Size value of each band. Does nothing if the array is empty.</param>
    /// <param name="ASizeStyle">Size style applied to all bands (default <c>gssPercent</c>).</param>
    /// <remarks>
    ///   Warning: it is wrapped in <c>BeginUpdate</c>/<c>EndUpdate</c>, so no re-layout happens per band.
    /// </remarks>
    procedure SetBands(const AValues: array of Double; ASizeStyle: TGridSizeStyle = gssPercent);
    /// <summary>Accesses a band by index.</summary>
    property Items[AIndex: Integer]: TGridBand read GetItem write SetItem; default;
  end;

  /// <summary>
  ///   Cell placement of one child. Children with none set flow in row-major order.
  /// </summary>
  /// <remarks>
  ///   <c>Col</c>/<c>Row</c> of −1 means "put it in an empty cell"; 0 or more fixes it to that cell. Spanning applies
  ///   in both cases.
  ///   <para>Warning: this is the lightweight version for passing values in code. What gets stored is
  ///   <see cref="TGridPlacementItem"/>, and this record is the channel to read and write it.</para>
  /// </remarks>
  TGridPlacement = record
    /// <summary>Target child.</summary>
    Control: TControl;
    /// <summary>Column to fix to. −1 means automatic.</summary>
    Col: Integer;
    /// <summary>Row to fix to. −1 means automatic.</summary>
    Row: Integer;
    /// <summary>Number of cells to span horizontally (1 or more).</summary>
    ColSpan: Integer;
    /// <summary>Number of cells to span vertically (1 or more).</summary>
    RowSpan: Integer;
  end;

  /// <summary>Where the child control sits within the cell.</summary>
  /// <remarks>
  ///   Warning: unless it is <c>gcaFill</c>, the control keeps its own size — it does not fill the cell, so
  ///   the <c>Caption</c> of the same cell shows too. For example, a button placed at the right of a merged title cell.
  /// </remarks>
  TGridContentAlign = (
    /// <summary>Fills the cell (default): both width and height follow the cell.</summary>
    gcaFill,
    /// <summary>Only the width fills the cell and the height stays its own. Vertically centered.</summary>
    gcaFillWidth,
    /// <summary>Sticks to the left. Keeps its own size, vertically centered.</summary>
    gcaLeft,
    /// <summary>Placed in the center. Keeps its own size.</summary>
    gcaCenter,
    /// <summary>Sticks to the right. Keeps its own size, vertically centered.</summary>
    gcaRight
  );

  /// <summary>How a cell handles text.</summary>
  TGridCellKind = (
    /// <summary>Ordinary text: drawn according to <c>Alignment</c>.</summary>
    gckText,
    /// <summary>Number + unit: the number is right aligned and the unit is attached after it.</summary>
    gckValue
  );

  /// <summary>
  ///   Cell placement of one child: the item edited in the form designer and stored in the <c>.dfm</c>.
  /// </summary>
  /// <remarks>
  ///   Warning: it holds the control by <u>name</u>. A collection item cannot stream a pointer to another
  ///   component — what a <c>.dfm</c> can carry is only values and names. So what is stored is
  ///   <see cref="ControlName"/>, and in <c>Loaded</c> that name is resolved back to the control of the same form.
  ///   A child created by code at run time (without a name) can be assigned directly to <see cref="Control"/> — it is
  ///   not stored, so it needs no name.
  /// </remarks>
  TGridPlacementItem = class(TCollectionItem)
  private
    FAlignment: TAlignment;
    FBackColor: TColor;
    FCaption: string;
    FCellKind: TGridCellKind;
    FCol: Integer;
    FColSpan: Integer;
    FControl: TControl;
    FControlAlign: TGridContentAlign;
    FControlName: string;
    FFontName: string;
    FFontSize: Integer;
    FFontStyle: TFontStyles;
    FEditClass: string;
    FPickList: TStrings;
    FMargins: TPadding;
    FRow: Integer;
    FRowSpan: Integer;
    FTextColor: TColor;
    FUnits: string;

    procedure SetAlignment(AValue: TAlignment);
    procedure SetBackColor(AValue: TColor);
    procedure SetCaption(const AValue: string);
    procedure SetCellKind(AValue: TGridCellKind);
    procedure SetControlAlign(AValue: TGridContentAlign);
    function  GetControlName: string;
    procedure SetEditClass(const AValue: string);
    procedure SetPickList(AValue: TStrings);
    function  IsPickListStored: Boolean;
    procedure MarginsChanged(ASender: TObject);
    procedure SetMargins(AValue: TPadding);
    procedure SetUnits(const AValue: string);
    procedure SetFontName(const AValue: string);
    procedure SetFontSize(AValue: Integer);
    procedure SetFontStyle(AValue: TFontStyles);
    procedure SetCol(AValue: Integer);
    procedure SetColSpan(AValue: Integer);
    procedure SetControl(AValue: TControl);
    procedure SetControlName(const AValue: string);
    procedure SetRow(AValue: Integer);
    procedure SetRowSpan(AValue: Integer);
    procedure SetTextColor(AValue: TColor);
  protected
    /// <summary>The line to show in the Object Inspector list.</summary>
    function  GetDisplayName: string; override;
    /// <summary>Whether the cell holds a control, including one that has only a name so far and whose control was not found.</summary>
    function  HasControl: Boolean;
    /// <summary>Whether the cell has something to keep even if the control is removed (text, background color, merged cells).</summary>
    function  HasCell: Boolean;
    /// <summary>Keeps the cell and removes only the control. Warning: does not notify; called during layout and destruction.</summary>
    procedure ReleaseControl;
    /// <summary>Brings the control of <c>ASource</c> and how it is placed into this cell. Warning: does not notify.</summary>
    procedure TakeControl(ASource: TGridPlacementItem);
  public
    constructor Create(ACollection: TCollection); override;
    destructor Destroy; override;

    /// <summary>Copies the values of another item.</summary>
    /// <param name="ASource">Source to copy.</param>
    procedure Assign(ASource: TPersistent); override;

    /// <summary>
    ///   The child to place. Not streamed — storing is done by <see cref="ControlName"/>.
    /// </summary>
    property Control: TControl read FControl write SetControl;
  published
    /// <summary>
    ///   Text drawn in this cell without a control. When filled, the cell is used like a label.
    /// </summary>
    /// <remarks>
    ///   Warning: being a label is the basic use of a cell. Just add an item and give it a cell and text, with
    ///   no need to create a separate <c>TLabel</c> — a screen with hundreds of labels then does not create hundreds
    ///   of controls (one panel draws them all).
    ///   <para>On an item with <see cref="Control"/> set it is ignored —
    ///   that cell belongs to the control, and the control draws the text.</para>
    /// </remarks>
    property Caption: string read FCaption write SetCaption;
    /// <summary>
    ///   How the text is handled: ordinary text, or number + unit.
    /// </summary>
    /// <remarks>
    ///   Warning: <c>gckValue</c> ignores <see cref="Alignment"/>. The number is always right aligned with the
    ///   unit after it — that is what this kind is for.
    /// </remarks>
    property CellKind: TGridCellKind read FCellKind write SetCellKind default gckText;
    /// <summary>
    ///   Unit attached after the number when <c>gckValue</c> (<c>mg/dL</c>, <c>%</c>, "원" etc.).
    /// </summary>
    /// <remarks>
    ///   Warning: the unit area has the same width throughout a column — it fits the longest unit of that column.
    ///   That way the numbers line up even when unit lengths differ (<c>%</c> and <c>mg/dL</c>).
    ///   Attaching units individually would make the number ends ragged and hard to read.
    /// </remarks>
    property Units: string read FUnits write SetUnits;
    /// <summary>Horizontal alignment of <see cref="Caption"/> (default left). Not used with <c>gckValue</c>.</summary>
    property Alignment: TAlignment read FAlignment write SetAlignment default taLeftJustify;
    /// <summary>Text color of <see cref="Caption"/>. <c>clNone</c> means the theme's <c>text</c>.</summary>
    property TextColor: TColor read FTextColor write SetTextColor default clNone;
    /// <summary>
    ///   Cell background color. With <c>clNone</c> (default) it is not painted.
    /// </summary>
    /// <remarks>
    ///   Warning: cells containing a control are painted too — laying a light background on the item-name column
    ///   is the most common use in a table, and that cell may also have a control.
    ///   A merged cell has its whole combined area painted.
    /// </remarks>
    property BackColor: TColor read FBackColor write SetBackColor default clNone;
    /// <summary>Cell font name. If empty (default), the panel's <c>Font</c> is used.</summary>
    property FontName: string read FFontName write SetFontName;
    /// <summary>Cell font size (pt). 0 (default) means the panel's <c>Font.Size</c>.</summary>
    property FontSize: Integer read FFontSize write SetFontSize default 0;
    /// <summary>Cell font style: only bold and italic are applied (underline and strikeout are not drawn).</summary>
    property FontStyle: TFontStyles read FFontStyle write SetFontStyle default [];
    /// <summary><c>Name</c> of the child to place. The value picked in the form designer.</summary>
    property ControlName: string read GetControlName write SetControlName;
    /// <summary>
    ///   Class name of the editor that edits this cell (<c>TEdit</c>, <c>TComboBox</c> …). If empty (default), it is a
    ///   text cell that cannot be edited.
    /// </summary>
    /// <remarks>
    ///   Normally <see cref="Caption"/> is only drawn as text; when the cell is pressed or entered with Tab, F2 or
    ///   Enter, the editor is created then and placed in the cell. On finishing (Enter, Tab, pressing elsewhere)
    ///   the value returns to <c>Caption</c>, and Esc discards it. Put controls that must always show (buttons etc.) in
    ///   advance with <see cref="ControlName"/> —
    ///   this value is not used in such cells.
    ///   <para>The names in <c>GridCellEditClasses</c> can be used as they are. Other controls must be registered by
    ///   the app with <c>RegisterClass</c>.</para>
    /// </remarks>
    property EditClass: string read FEditClass write SetEditClass;
    /// <summary>Values to choose from when the editor is a combo box.</summary>
    property PickList: TStrings read FPickList write SetPickList stored IsPickListStored;
    /// <summary>
    ///   Margin between the cell walls and the control: left, top, right, bottom (96 DPI logical px, default 0: takes
    ///   the whole cell).
    /// </summary>
    /// <remarks>
    ///   Warning: even with margins larger than the cell, the control does not go outside the cell — it only
    ///   shrinks.
    ///   <para>If the control's own <c>AlignWithMargins</c> is on, its <c>Margins</c> are added too. The margin of text
    ///   is the panel's <c>CellPadding</c>.</para>
    /// </remarks>
    property Margins: TPadding read FMargins write SetMargins;
    /// <summary>
    ///   Where the child sits within the cell (default <c>gcaFill</c>: fills the cell).
    /// </summary>
    /// <remarks>
    ///   Warning: if it does not fill, the child keeps its own size — this keeps a button from stretching to the
    ///   cell height and looking awkward, and the <see cref="Caption"/> of the same cell shows too.
    ///   The use is putting text on a merged title cell and a button at its right.
    ///   <para>Warning: with <c>gcaFill</c> the text is not drawn — the control covers it anyway.</para>
    /// </remarks>
    property ControlAlign: TGridContentAlign read FControlAlign write SetControlAlign default gcaFill;
    /// <summary>Column to fix to (0-based). −1 lets it flow into an empty cell.</summary>
    property Col: Integer read FCol write SetCol default -1;
    /// <summary>Row to fix to (0-based). −1 lets it flow into an empty cell.</summary>
    property Row: Integer read FRow write SetRow default -1;
    /// <summary>Number of cells to span horizontally (1 or more).</summary>
    property ColSpan: Integer read FColSpan write SetColSpan default 1;
    /// <summary>Number of cells to span vertically (1 or more).</summary>
    property RowSpan: Integer read FRowSpan write SetRowSpan default 1;
  end;

  /// <summary>Collection of cell placement items.</summary>
  TGridPlacements = class(TControlOwnedCollection)
  private
    function  GetItem(AIndex: Integer): TGridPlacementItem;
    procedure SetItem(AIndex: Integer; AValue: TGridPlacementItem);
  protected
    procedure Update(AItem: TCollectionItem); override;
  public
    /// <summary>Creates the collection.</summary>
    /// <param name="AOwner">Owning panel.</param>
    constructor Create(AOwner: TPersistent);

    /// <summary>The number if that pointer is an item of this collection, otherwise −1.</summary>
    function  IndexOfItem(AItem: Pointer): Integer;
    /// <summary>Adds an empty placement item.</summary>
    function  Add: TGridPlacementItem; overload;
    /// <summary>Adds an item with child and cell given at once.</summary>
    /// <param name="AControl">Child to place.</param>
    /// <param name="ACol">Column (0-based).</param>
    /// <param name="ARow">Row (0-based).</param>
    /// <param name="AColSpan">Number of cells spanned horizontally.</param>
    /// <param name="ARowSpan">Number of cells spanned vertically.</param>
    /// <returns>The added item.</returns>
    function  Add(AControl: TControl; ACol, ARow: Integer;
      AColSpan: Integer = 1; ARowSpan: Integer = 1): TGridPlacementItem; overload;
    /// <summary>Adds a text cell as a single line (a cell used as a label without a control).</summary>
    /// <param name="ACol">Column (0-based).</param>
    /// <param name="ARow">Row (0-based).</param>
    /// <param name="ACaption">Text to draw in the cell.</param>
    /// <returns>The added item; color and font can be adjusted next.</returns>
    function  AddText(ACol, ARow: Integer; const ACaption: string): TGridPlacementItem;
    /// <summary>
    ///   Adds a number + unit cell as a single line: the number is right aligned, the unit after it.
    /// </summary>
    /// <param name="ACol">Column (0-based).</param>
    /// <param name="ARow">Row (0-based).</param>
    /// <param name="AValue">Number text (e.g. '104', '1,250').</param>
    /// <param name="AUnits">Unit (e.g. 'mg/dL', '%', '원').</param>
    /// <returns>The added item.</returns>
    function  AddValue(ACol, ARow: Integer; const AValue, AUnits: string): TGridPlacementItem;
    /// <summary>
    ///   Finds the text item of that cell (an item without a control). nil if none.
    /// </summary>
    /// <remarks>
    ///   Warning: one cell can have two items — a line of text and a button placed on it are one item each
    ///   (when <c>ControlAlign</c> is not <c>gcaFill</c>). So only the item without a control is returned here —
    ///   otherwise text would be written into the button item and end up lying under the button.
    /// </remarks>
    /// <param name="ACol">Column (0-based).</param>
    /// <param name="ARow">Row (0-based).</param>
    /// <returns>Placement item or nil.</returns>
    function  FindByCell(ACol, ARow: Integer): TGridPlacementItem;
    /// <summary>Finds the placement item of that child. nil if none.</summary>
    /// <param name="AControl">Child to find.</param>
    /// <returns>Placement item or nil.</returns>
    function  FindByControl(AControl: TControl): TGridPlacementItem;
    /// <summary>Finds a placement item by name (case-insensitive). nil if none.</summary>
    /// <param name="AName">The child's <c>Name</c>.</param>
    /// <returns>Placement item or nil.</returns>
    function  FindByName(const AName: string): TGridPlacementItem;

    /// <summary>Accesses an item by index.</summary>
    property Items[AIndex: Integer]: TGridPlacementItem read GetItem write SetItem; default;
  end;

  /// <summary>
  ///   Container that places children in a row and column grid. The size of each cell is given as one of
  ///   absolute, percent or auto.
  /// </summary>
  /// <summary>When a cell editor was created.</summary>
  TGridCellEditorEvent = procedure(ASender: TObject; AItem: TGridPlacementItem; AEditor: TControl) of object;
  /// <summary>When a cell edit ends and the value changes. <c>AText</c> can be rewritten, or <c>AAccept</c> set to False to keep editing.</summary>
  TGridCellEditedEvent = procedure(ASender: TObject; AItem: TGridPlacementItem; var AText: string;
    var AAccept: Boolean) of object;

  TCustomGridPanel = class(TCustomContainer, IDesignCells, ITabCells)
  private
    { the next EndEdit only puts in the value and leaves the editor open (FinishEdit in place) }
    FEditorStays: Boolean;
    FTypedKeptBack: Boolean;   // focus is leaving because of Cancel - leave the cell being edited as is
    FCellPadding: Integer;
    FColumnCollection: TGridBands;
    FControlCollection: TGridPlacements;
    FFlatCellControls: Boolean;
    FGridLineColor: TColor;
    FGridLines: Boolean;
    FRowCollection: TGridBands;
    FUnitWidth: Integer;

    { Which block each cell belonged to in the last layout, used to erase lines inside a merge.
      −1 is an empty cell. AlignControls fills it and PaintGridLines reads it (layout always runs first). }
    FCellOwner: TArray<Integer>;
    FOwnerCols: Integer;
    FOwnerRows: Integer;
    { own size of a child that does not fill its cell: shrunk when the cell is narrow, restored when it widens. }
    FOwnSizes: TDictionary<TControl, TSize>;
    { The cell being edited now and its editor. A finished editor is hidden and freed when the next edit ends: the edit
      ends inside the editor's own key and focus handling, so it cannot be freed on the spot. }
    FEditItem: TGridPlacementItem;
    FEditor: TControl;
    FEndedEditor: TControl;
    { Value read right after putting it into the editor: if unchanged, nothing was edited (so the notation of dates and numbers does not change by itself). }
    FEditStart: string;
    { The last edited cell: F2 and Enter go back into it. }
    FCurrentItem: TGridPlacementItem;
    FOnCreateEditor: TGridCellEditorEvent;
    FOnCellEdited: TGridCellEditedEvent;

    { layout is placing children itself: that SetBounds is not the child moving. }
    FPlacing: Boolean;

    function  HasEditCells: Boolean;
    function  HasTabCells: Boolean;
    function  EditorHasPopup: Boolean;
    procedure EditorExit(ASender: TObject);
    procedure EditorKeyDown(ASender: TObject; var AKey: Word; AShift: TShiftState);
    { The item is going away: if it was the cell being edited, take the editor away too. }
    procedure ForgetItem(AItem: TGridPlacementItem);
    procedure HideEditor;
    function  MoveTab(AFrom: Vcl.Base.Controls.TControl; AStops: TList; ABackwards: Boolean): Boolean;

    procedure PlaceChildren;
    { The designer put a child at AX, AY: send it to that cell (swapping places with that cell's control). Negative returns it to its own cell. }
    procedure DesignPlaceChild(AChild: Vcl.Base.Controls.TControl; AX, AY: Integer);
    /// <summary>The cell (column, row) containing the point. False if outside the grid.</summary>
    function  DesignCellAt(AX, AY: Integer; out ACol, ARow: Integer): Boolean;

    procedure SetCellPadding(AValue: Integer);
    procedure SetColumnCollection(AValue: TGridBands);
    procedure SetFlatCellControls(AValue: Boolean);
    procedure SetControlCollection(AValue: TGridPlacements);
    procedure SetGridLineColor(AValue: TColor);
    procedure SetGridLines(AValue: Boolean);
    procedure SetUnitWidth(AValue: Integer);
    /// <summary>Applies a child's placement information to the collection (creates an item if none).</summary>
    procedure SetPlacement(const AValue: TGridPlacement);
    { move bands and placements by the number of columns (rows) inserted or deleted }
    procedure InsertBand(ABands: TGridBands; AIndex: Integer);
    procedure DeleteBand(ABands: TGridBands; AIndex: Integer);
    procedure SetRowCollection(AValue: TGridBands);
    /// <summary>Notification VCL sends when a child is attached or detached.</summary>
    procedure CMControlChange(var AMsg: TCMControlChange); message CM_CONTROLCHANGE;
    function  IsControlCollectionStored: Boolean;
  protected
    /// <summary>Text cell during design (a placement with only text and no control) → that placement.</summary>
    function  DesignItemAt(AX, AY: Integer): TPersistent; override;
    /// <summary>Moves a text cell during design to the cell it was dragged to (swapping places with that cell's placement).</summary>
    procedure DesignDropItem(AItem: TPersistent; AX, AY: Integer); override;
    { Warning: what was private is raised to protected: a descendant (TLayoutPanel) must compute cell coordinates with
      the same layout rules. With two copies of the rules, the day comes when only one gets fixed. }
    function  CalcBandSizes(ABands: TGridBands; ATotal: Integer): TArray<Integer>;
    function  PlacementOf(AControl: TControl): TGridPlacement;
    procedure AlignControls(AControl: TControl; var ARect: TRect); override;
    function  TakesChildKey(AFrom: Vcl.Base.Controls.TControl; AKey: Word; AShift: TShiftState): Boolean; override;
    /// <summary>Whether that cell can be edited now. Every path, pressing a cell or cycling with Tab, asks this.</summary>
    function  CanEdit(AItem: TGridPlacementItem): Boolean; virtual;
    procedure MouseDown(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer); override;
    procedure KeyDown(var AKey: Word; AShift: TShiftState); override;
    { Block the base layout while placing into a cell: SetBounds of a child with Align calls it and returns it to the whole panel. }
    procedure LayoutChildren; override;
    { A child moved or grew by itself (SetBounds in code, a label sized to its text): place it back inside the cell. }
    procedure ChildBoundsChanged(AChild: Vcl.Base.Controls.TControl); override;
    /// <summary>When a child is attached or detached: at design time the placement item is created and deleted with it.</summary>
    /// <remarks>
    ///   Warning: the item must appear the moment a control is dragged and dropped in the designer so that the
    ///   cell can be set in the Object Inspector. Without an item the child only goes in by automatic flow,
    ///   and code is the only way to set the cell (this control was in that state for a long time).
    ///   It is not created at run time — code that places children has <see cref="SetCell"/> create the item.
    /// </remarks>
    /// <param name="AControl">The child attached or detached.</param>
    /// <param name="AInserting">True while attaching.</param>
    procedure ChangeChild(AControl: TControl; AInserting: Boolean);
    /// <summary>
    ///   After the whole <c>.dfm</c> is read, resolves the placements stored by name to actual controls.
    /// </summary>
    procedure Loaded; override;
    procedure Notification(AComponent: TComponent; AOperation: TOperation); override;
    /// <summary>Draws the background, cell text and cell border lines in one D2D session.</summary>
    procedure DoPaintD2D(ACanvas: TD2DCanvas); override;
    /// <summary>
    ///   Returns the background color of the cell the child sits in, because each cell has its own color.
    /// </summary>
    /// <remarks>
    ///   Warning: without this, a rounded control placed on a dark cell has only its corners filled with the panel
    ///   background color, showing four bright corners. A child asks its parent what color is behind it, and a
    ///   grid has a different color at each place, so one color cannot answer.
    /// </remarks>
    /// <param name="AChild">The asking child.</param>
    /// <returns>That cell's background color. The panel's background color if the cell has none.</returns>
    function  PaintedBgColorFor(AChild: TControl): TColor; override;
    /// <summary>Paints the background of cells with <c>BackColor</c> set (including cells containing controls).</summary>
    procedure PaintCellBackgrounds;
    /// <summary>Draws the <c>Caption</c> of cells without a control: the path that uses a cell as a label.</summary>
    procedure PaintCaptions;
    /// <summary>Applies that item's font to the canvas (empty values are filled from the panel's <c>Font</c>).</summary>
    /// <param name="AItem">Item to take the font from.</param>
    procedure ApplyItemFont(AItem: TGridPlacementItem);
    /// <summary>Measures the width of the longest unit of each column: the space to leave at the right of numbers.</summary>
    /// <returns>Unit width (px) per column index. 0 for a column without units.</returns>
    function  MeasureUnitGutters: TArray<Integer>;
    /// <summary>Draws the cell border lines (only when <see cref="GridLines"/> is on).</summary>
    procedure PaintGridLines;
    /// <summary>
    ///   Runs the layout once more after the window handle is created.
    /// </summary>
    /// <remarks>
    ///   Warning: <c>Realign</c> called from <c>Loaded</c> does nothing. That is because VCL's
    ///   <c>TWinControl.AlignControl</c> just returns if <c>not HandleAllocated</c>. This panel has its size fixed in
    ///   the <c>.dfm</c> and it does not change afterwards, so the layout would never run even once — the
    ///   children would stay at their design-time coordinates.
    /// </remarks>
    procedure CreateWnd; override;
    /// <summary>Reconnects the placements stored by name to the form's current controls.</summary>
    procedure ResolvePlacements;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;

    /// <summary>Commits the cell being edited. False means the value was rejected and the editor remains.</summary>
    function  HoldsTyped: Boolean; override;
    procedure KeepBackTyped(AOn: Boolean); override;
    procedure DropTyped; override;
    function  FinishEdit: Boolean; override;
    /// <summary>See <see cref="Vcl.Base.Controls.TControl.InputUnread"/>.</summary>
    function InputUnread(out AReason: string): Boolean; override;

    /// <summary>
    ///   Called when the collection changes; re-places the children and repaints.
    /// </summary>
    procedure BandChanged;

    /// <summary>
    ///   Makes a child span several cells (cell merge). The position is still set by row-major flow.
    /// </summary>
    /// <remarks>
    ///   Warning: this makes an irregular grid — unspecified children go in one cell at a time in order.
    /// </remarks>
    /// <param name="AControl">Target child.</param>
    /// <param name="AColSpan">Number of cells to span horizontally (1 or more).</param>
    /// <param name="ARowSpan">Number of cells to span vertically (1 or more).</param>
    procedure SetSpan(AControl: TControl; AColSpan, ARowSpan: Integer);
    /// <summary>Fixes a child to the given cell and (optionally) spans it.</summary>
    /// <param name="AControl">Target child.</param>
    /// <param name="ACol">Column index (0-based).</param>
    /// <param name="ARow">Row index (0-based).</param>
    /// <param name="AColSpan">Number of cells to span horizontally (default 1).</param>
    /// <param name="ARowSpan">Number of cells to span vertically (default 1).</param>
    procedure SetCell(AControl: TControl; ACol, ARow: Integer;
      AColSpan: Integer = 1; ARowSpan: Integer = 1);
    /// <summary>
    ///   Puts in or changes the text of that cell: creates it if missing, otherwise only swaps the text.
    /// </summary>
    /// <remarks>
    ///   A shortcut for screens with hundreds of labels. The first time and updates are the same call, so the
    ///   caller needs no "Add the first time, else Caption" branch.
    ///   <para>Warning: the arguments are in column, row order (<c>ACol, ARow</c>) — the same as the other
    ///   members of this component (<c>SetCell</c>, <c>CellRect</c>, <c>AddText</c>) and as VCL
    ///   <c>TStringGrid.Cells[ACol, ARow]</c>. Both are <c>Integer</c>, so swapped arguments still compile —
    ///   keeping one single order is the only way to prevent it.</para>
    /// </remarks>
    /// <param name="ACol">Column index (0-based).</param>
    /// <param name="ARow">Row index (0-based).</param>
    /// <param name="AText">Text to draw in the cell.</param>
    /// <returns>The placement item of that cell; color, font and alignment can be adjusted next.</returns>
    /// <example>
    ///   <code>
    ///   Grid.SetLabel(0, 0, '환자명');
    ///   Grid.SetLabel(1, 0, '%s (%d세)', [LName, LAge]);
    ///   Grid.SetLabel(0, 1, '합계').FontStyle := [fsBold];
    ///   </code>
    /// </example>
    function  SetLabel(ACol, ARow: Integer; const AText: string): TGridPlacementItem; overload;
    /// <summary>
    ///   Puts in or changes the cell text with a format: uses the result of <c>Format(AFormat, AArgs)</c>.
    /// </summary>
    /// <param name="ACol">Column index (0-based).</param>
    /// <param name="ARow">Row index (0-based).</param>
    /// <param name="AFormat">Format string.</param>
    /// <param name="AArgs">Format arguments.</param>
    /// <returns>The placement item of that cell.</returns>
    /// <exception cref="EConvertError">Raised if the format and arguments do not match.</exception>
    function  SetLabel(ACol, ARow: Integer; const AFormat: string;
      const AArgs: array of const): TGridPlacementItem; overload;
    /// <summary>
    ///   Puts in or changes that cell as a number + unit cell: the numeric version of <c>SetLabel</c>.
    /// </summary>
    /// <remarks>
    ///   The number is right aligned and the unit follows it. The unit area width is the same for the whole column, so
    ///   with <c>'%'</c> or <c>'mmol/L'</c> the number ends stand in one line (<see cref="UnitWidth"/>).
    /// </remarks>
    /// <param name="ACol">Column index (0-based).</param>
    /// <param name="ARow">Row index (0-based).</param>
    /// <param name="AValue">Number text.</param>
    /// <param name="AUnits">Unit.</param>
    /// <returns>The placement item of that cell.</returns>
    function  SetValue(ACol, ARow: Integer; const AValue, AUnits: string): TGridPlacementItem;
    /// <summary>
    ///   Starts editing that cell: creates and places the editor of <see cref="TGridPlacementItem.EditClass"/>.
    /// </summary>
    /// <returns>False if the cell cannot be edited, or if the value of another cell being edited is rejected.</returns>
    function  EditCell(ACol, ARow: Integer): Boolean;
    /// <summary>Ends the current edit. If <c>AAccept</c> is False, the edited value is discarded.</summary>
    /// <returns>False if <see cref="OnCellEdited"/> rejected the value and editing continues.</returns>
    function  EndEdit(AAccept: Boolean = True): Boolean;
    /// <summary>The editor that is up now (nil if none).</summary>
    property Editor: TControl read FEditor;
    /// <summary>
    ///   The placement item occupying that cell: for a merged block, asking any inner cell gives the same item. nil if none.
    /// </summary>
    /// <remarks>If a text item and a control item share a cell, the text item is returned.</remarks>
    function  CellItemAt(ACol, ARow: Integer): TGridPlacementItem;
    /// <summary>
    ///   Widens a cell range to the smallest range that does not cut merged blocks. Cuts off what is outside the grid.
    /// </summary>
    procedure ExpandRange(var ACol, ARow, AColSpan, ARowSpan: Integer);
    /// <summary>
    ///   Merges a cell range into one. Texts are joined in order from the top left; color and font are those of the first item.
    /// </summary>
    /// <remarks>Blocks straddling the range go in whole (<see cref="ExpandRange"/>).</remarks>
    /// <returns>The item of the merged cell. nil, without merging, if the range has two or more controls.</returns>
    function  MergeCells(ACol, ARow, AColSpan, ARowSpan: Integer): TGridPlacementItem;
    /// <summary>Splits the block containing that cell again. The content stays in the top left cell.</summary>
    procedure UnmergeCells(ACol, ARow: Integer);
    /// <summary>
    ///   Sets the number of columns and rows. Increasing adds at the end; decreasing deletes from the end (see <see cref="DeleteColumn"/>).
    /// </summary>
    procedure SetGridSize(AColCount, ARowCount: Integer);
    /// <summary>Inserts a column at <c>AIndex</c>. A block straddling that place gets one cell wider.</summary>
    procedure InsertColumn(AIndex: Integer);
    /// <summary>Inserts a row at <c>AIndex</c>. A block straddling that place gets one cell taller.</summary>
    procedure InsertRow(AIndex: Integer);
    /// <summary>
    ///   Deletes a column. A straddling block shrinks by one cell, text cells of that column disappear, and controls
    ///   remain and flow into empty cells. The last remaining column is not deleted.
    /// </summary>
    procedure DeleteColumn(AIndex: Integer);
    /// <summary>Deletes a row: the rules are the same as <see cref="DeleteColumn"/>.</summary>
    procedure DeleteRow(AIndex: Integer);
    /// <summary>Clears all cell placement settings: the children flow one cell at a time in order again.</summary>
    procedure ClearPlacements;
    /// <summary>
    ///   Rectangle occupied by that cell (client coordinates). Empty rectangle if there is no band or it is out of range.
    /// </summary>
    /// <param name="ACol">Column index (0-based).</param>
    /// <param name="ARow">Row index (0-based).</param>
    /// <remarks>Warning: uses the same calculation as layout (<c>AlignControls</c>) — produced in one place so
    ///   guide lines and actual positions do not drift apart.</remarks>
    function  CellRect(ACol, ARow: Integer): TRect; overload;
    /// <summary>
    ///   Cell rectangle including spanning: <c>ACol..ACol+AColSpan-1</c>, <c>ARow..ARow+ARowSpan-1</c>.
    /// </summary>
    /// <param name="ACol">Start column (0-based).</param>
    /// <param name="ARow">Start row (0-based).</param>
    /// <param name="AColSpan">Number of cells spanned horizontally (1 or more).</param>
    /// <param name="ARowSpan">Number of cells spanned vertically (1 or more).</param>
    /// <returns>Rectangle in client coordinates. Empty rectangle if out of range.</returns>
    function  CellRect(ACol, ARow, AColSpan, ARowSpan: Integer): TRect; overload;


  published
    { Re-exposes inherited properties: they must be published, not public, to show in the Object Inspector and be saved
      in the .dfm. }
    property Align;
    property AlignWithMargins;
    property Anchors;
    property Color;
    property Constraints;
    property Enabled;
    property Font;
    property Height;
    property Hint;
    property Margins;
    property Padding;
    property ParentShowHint;
    property ShowHint;
    property Visible;
    property Width;
    property OnClick;
    property OnMouseDown;
    property OnMouseEnter;
    property OnMouseLeave;
    property OnMouseMove;
    property OnMouseUp;
    property OnResize;
    /// <summary>Column definition collection. Column widths are decided by a mix of gssPercent/gssAbsolute/gssAuto.</summary>
    property ColumnCollection: TGridBands read FColumnCollection write SetColumnCollection;
    /// <summary>Row definition collection. Row heights are decided by a mix of gssPercent/gssAbsolute/gssAuto.</summary>
    property RowCollection: TGridBands read FRowCollection write SetRowCollection;
    /// <summary>
    ///   Which cell each child goes in: edited in the form designer and stored in the <c>.dfm</c>.
    /// </summary>
    /// <remarks>
    ///   Warning: placing a child in the designer creates an item automatically. With an item's <c>Col</c>/<c>Row</c>
    ///   at −1, that child flows into an empty cell.
    ///   <para>In code, <see cref="SetCell"/> and <see cref="SetSpan"/> edit the same collection —
    ///   the point is that both paths look at one store.</para>
    /// </remarks>
    property ControlCollection: TGridPlacements read FControlCollection write SetControlCollection stored IsControlCollectionStored;
    /// <summary>Whether to draw cell border lines (default False).</summary>
    /// <remarks>
    ///   Warning: no lines are drawn inside a merged block — merged cells must look like one to be merged.
    ///   Only the outer border and the block boundaries remain.
    /// </remarks>
    property GridLines: Boolean read FGridLines write SetGridLines default False;
    /// <summary>Cell border line color. With <c>clNone</c>, the theme's <c>border</c> is used.</summary>
    property GridLineColor: TColor read FGridLineColor write SetGridLineColor default clNone;
    /// <summary>
    ///   Inner margin of cell text (96 DPI logical px). The margin of a control is per cell: <see cref="TGridPlacementItem.Margins"/>.
    /// </summary>
    /// <remarks>
    ///   Warning: when text touches the cell border lines the table looks cramped. Controls take the whole cell, so they do not use this value.
    /// </remarks>
    property CellPadding: Integer read FCellPadding write SetCellPadding default 3;
    /// <summary>
    ///   Whether to remove the own border of children put into cells (default True).
    /// </summary>
    /// <remarks>
    ///   Warning: a control border inside the cell border looks like a double line. Turns off <c>Border.Visible</c> of
    ///   <see cref="Vcl.Controls.TBorderedControl"/> descendants in cells.
    ///   <para>Warning: not touched at design time — changing a child's property would store that value in the
    ///   <c>.dfm</c>, and the border would not come back even if this option were turned off later.</para>
    /// </remarks>
    property FlatCellControls: Boolean read FFlatCellControls write SetFlatCellControls default True;
    /// <summary>
    ///   Width of the unit area in <c>gckValue</c> cells (96 DPI logical px). With 0 (default), the longest unit
    ///   of the column is measured and it is set automatically.
    /// </summary>
    /// <remarks>
    ///   Warning: automatic is not always best. If widths measured per column differ, number ends look
    ///   misaligned between columns, and when a value changes and a long unit disappears only that column
    ///   narrows and the screen twitches. On screens with several columns side by side or frequently changing values,
    ///   give a fixed width.
    ///   <para>A unit longer than the given width is cut off — size it for the longest unit.</para>
    /// </remarks>
    property UnitWidth: Integer read FUnitWidth write SetUnitWidth default 0;
    /// <summary>After the cell editor is created and the value put in: the place to further set up the editor, such as range or format.</summary>
    property OnCreateEditor: TGridCellEditorEvent read FOnCreateEditor write FOnCreateEditor;
    /// <summary>Just before the edited cell value goes into <c>Caption</c>.</summary>
    property OnCellEdited: TGridCellEditedEvent read FOnCellEdited write FOnCellEdited;
  end;

  [ComponentPlatforms(pfidWindows)]
  TGridPanel = class(TCustomGridPanel)
  end;

/// <summary>Class names usable in <see cref="TGridPlacementItem.EditClass"/> without registering.</summary>
function GridCellEditClasses: TArray<string>;

implementation

{$REGION 'uses'}
uses
  System.TypInfo,
  System.DateUtils,
  System.Decimals,
  Vcl.Edit,
  Vcl.ButtonEdit,
  Vcl.ComboBox,
  Vcl.Memo,
  Vcl.Mask,
  Vcl.Samples.Spin,
  Vcl.DateTimePicker,
  Vcl.CheckControls,
  Vcl.ColorButton,
  System.Math,
  System.Lang;
{$ENDREGION}

{$REGION 'TGridBand'}


constructor TGridBand.Create(ACollection: TCollection);
begin
  inherited;

  FSizeStyle := gssPercent;
  FValue     := 50.0;
end;

procedure TGridBand.Assign(ASource: TPersistent);
begin
  if ASource is TGridBand then
  begin
    FSizeStyle := TGridBand(ASource).FSizeStyle;
    FValue := TGridBand(ASource).FValue;
    Changed(False);

    Exit;
  end;

  inherited;
end;

procedure TGridBand.SetSizeStyle(AValue: TGridSizeStyle);
begin
  if FSizeStyle <> AValue then
  begin
    FSizeStyle := AValue;
    Changed(False);
  end;
end;

procedure TGridBand.SetValue(AValue: Double);
begin
  if AValue < 0 then
  begin
    AValue := 0;
  end;

  if FValue <> AValue then
  begin
    FValue := AValue;
    Changed(False);
  end;
end;

{$ENDREGION}

{$REGION 'TGridBands'}

constructor TGridBands.Create(AOwner: TPersistent);
begin
  inherited Create(AOwner, TGridBand);
end;

procedure TGridBands.Update(AItem: TCollectionItem);
begin
  inherited;

  if Owner is TCustomGridPanel then
  begin
    (Owner as TCustomGridPanel).BandChanged;
  end;
end;

function TGridBands.Add: TGridBand;
begin
  Result := TGridBand(inherited Add);
end;

function TGridBands.Add(AValue: Double; ASizeStyle: TGridSizeStyle): TGridBand;
begin
  Result := Add;
  { 스타일을 먼저 정한다 — Value 세터가 스타일에 따라 값을 클램프하는 경우를 대비. }
  Result.SizeStyle := ASizeStyle;
  Result.Value := AValue;
end;

procedure TGridBands.SetBands(const AValues: array of Double; ASizeStyle: TGridSizeStyle);
begin
  if Length(AValues) = 0 then
  begin
    Exit;
  end;

  { 밴드마다 Update → 재배치가 도는 것을 막는다. }
  BeginUpdate;
  try
    Clear;
    for var I := Low(AValues) to High(AValues) do
    begin
      Add(AValues[I], ASizeStyle);
    end;
  finally
    EndUpdate;
  end;
end;

function TGridBands.GetItem(AIndex: Integer): TGridBand;
begin
  Result := TGridBand(inherited GetItem(AIndex));
end;

procedure TGridBands.SetItem(AIndex: Integer; AValue: TGridBand);
begin
  inherited SetItem(AIndex, AValue);
end;

{$ENDREGION}

{$REGION 'TGridPlacementItem'}

constructor TGridPlacementItem.Create(ACollection: TCollection);
begin
  inherited;

  { 기본은 <b>자동 흐름</b> — 항목만 생기고 칸을 안 정한 자식은 항목이 없는 자식과 똑같이 놓인다. }
  FCol := -1;
  FRow := -1;
  FColSpan := 1;
  FRowSpan := 1;
  FTextColor := clNone;
  FBackColor := clNone;
  FPickList := TStringList.Create;
  FMargins := TPadding.Create;
  FMargins.OnChange := MarginsChanged;
end;

destructor TGridPlacementItem.Destroy;
begin
  if Assigned(Collection) and (Collection.Owner is TCustomGridPanel) then
  begin
    TCustomGridPanel(Collection.Owner).ForgetItem(Self);
  end;

  inherited;
  FreeAndNil(FMargins);
  FreeAndNil(FPickList);
end;

procedure TGridPlacementItem.SetEditClass(const AValue: string);
begin
  if FEditClass <> AValue then
  begin
    FEditClass := AValue;
    Changed(False);
  end;
end;

procedure TGridPlacementItem.SetPickList(AValue: TStrings);
begin
  FPickList.Assign(AValue);
end;

function TGridPlacementItem.IsPickListStored: Boolean;
begin
  Result := FPickList.Count > 0;
end;

procedure TGridPlacementItem.MarginsChanged(ASender: TObject);
begin
  Changed(False);
end;

procedure TGridPlacementItem.SetMargins(AValue: TPadding);
begin
  FMargins.Assign(AValue);
  Changed(False);
end;

function TGridPlacementItem.GetControlName: string;
begin
  { 컨트롤의 이름이 바뀌었으면(디자이너에서 Name 을 고침) 저장되는 이름도 그것이다. }
  if Assigned(FControl) and (FControl.Name <> '') then
  begin
    Exit(FControl.Name);
  end;

  Result := FControlName;
end;

function TGridPlacementItem.HasControl: Boolean;
begin
  Result := Assigned(FControl) or (FControlName <> '');
end;

function TGridPlacementItem.HasCell: Boolean;
begin
  Result := (FCol >= 0) and (FRow >= 0) and
    ((FCaption <> '') or (FEditClass <> '') or (FBackColor <> clNone) or (FColSpan > 1) or (FRowSpan > 1));
end;

procedure TGridPlacementItem.ReleaseControl;
begin
  FControl := nil;
  FControlName := '';
  FControlAlign := gcaFill;
  var LNotify := FMargins.OnChange;
  FMargins.OnChange := nil;
  FMargins.SetBounds(0, 0, 0, 0);
  FMargins.OnChange := LNotify;
end;

procedure TGridPlacementItem.TakeControl(ASource: TGridPlacementItem);
begin
  FControlName := ASource.ControlName;
  FControl := ASource.FControl;
  FControlAlign := ASource.FControlAlign;
  var LNotify := FMargins.OnChange;
  FMargins.OnChange := nil;
  FMargins.Assign(ASource.FMargins);
  FMargins.OnChange := LNotify;
end;

procedure TGridPlacementItem.Assign(ASource: TPersistent);
begin
  if ASource is TGridPlacementItem then
  begin
    var LSrc := TGridPlacementItem(ASource);
    TakeControl(LSrc);
    FEditClass := LSrc.FEditClass;
    FPickList.Assign(LSrc.FPickList);
    FCaption := LSrc.FCaption;
    FCellKind := LSrc.FCellKind;
    FUnits := LSrc.FUnits;
    FAlignment := LSrc.FAlignment;
    FTextColor := LSrc.FTextColor;
    FBackColor := LSrc.FBackColor;
    FFontName := LSrc.FFontName;
    FFontSize := LSrc.FFontSize;
    FFontStyle := LSrc.FFontStyle;
    FCol := LSrc.FCol;
    FRow := LSrc.FRow;
    FColSpan := LSrc.FColSpan;
    FRowSpan := LSrc.FRowSpan;
    Changed(False);

    Exit;
  end;

  inherited;
end;

function TGridPlacementItem.GetDisplayName: string;
begin
  { 컨트롤이 없으면 글자가 그 칸의 정체다 — 목록에서 무엇인지 바로 보이게. }
  var LName := FControlName;
  if (LName = '') and (FCaption <> '') then
  begin
    LName := '"' + FCaption + '"';
  end;

  if LName = '' then
  begin
    LName := '(빈 칸)';
  end;

  if (FCol < 0) or (FRow < 0) then
  begin
    Result := Format('%s — 자동', [LName]);

    Exit;
  end;

  Result := Format('%s — %d행 %d열', [LName, FRow, FCol]);
  if (FColSpan > 1) or (FRowSpan > 1) then
  begin
    Result := Result + Format(' (%dx%d)', [FRowSpan, FColSpan]);
  end;
end;

procedure TGridPlacementItem.SetAlignment(AValue: TAlignment);
begin
  if FAlignment <> AValue then
  begin
    FAlignment := AValue;
    Changed(False);
  end;
end;

procedure TGridPlacementItem.SetCaption(const AValue: string);
begin
  if FCaption <> AValue then
  begin
    FCaption := AValue;
    Changed(False);
  end;
end;

procedure TGridPlacementItem.SetCellKind(AValue: TGridCellKind);
begin
  if FCellKind <> AValue then
  begin
    FCellKind := AValue;
    Changed(False);
  end;
end;

procedure TGridPlacementItem.SetControlAlign(AValue: TGridContentAlign);
begin
  if FControlAlign <> AValue then
  begin
    FControlAlign := AValue;
    Changed(False);
  end;
end;

procedure TGridPlacementItem.SetUnits(const AValue: string);
begin
  if FUnits <> AValue then
  begin
    FUnits := AValue;
    Changed(False);
  end;
end;

procedure TGridPlacementItem.SetBackColor(AValue: TColor);
begin
  if FBackColor <> AValue then
  begin
    FBackColor := AValue;
    Changed(False);
  end;
end;

procedure TGridPlacementItem.SetFontName(const AValue: string);
begin
  if FFontName <> AValue then
  begin
    FFontName := AValue;
    Changed(False);
  end;
end;

procedure TGridPlacementItem.SetFontSize(AValue: Integer);
begin
  if AValue < 0 then
  begin
    AValue := 0;
  end;

  if FFontSize <> AValue then
  begin
    FFontSize := AValue;
    Changed(False);
  end;
end;

procedure TGridPlacementItem.SetFontStyle(AValue: TFontStyles);
begin
  if FFontStyle <> AValue then
  begin
    FFontStyle := AValue;
    Changed(False);
  end;
end;

procedure TGridPlacementItem.SetTextColor(AValue: TColor);
begin
  if FTextColor <> AValue then
  begin
    FTextColor := AValue;
    Changed(False);
  end;
end;

procedure TGridPlacementItem.SetCol(AValue: Integer);
begin
  if FCol <> AValue then
  begin
    FCol := AValue;
    Changed(False);
  end;
end;

procedure TGridPlacementItem.SetColSpan(AValue: Integer);
begin
  if AValue < 1 then
  begin
    AValue := 1;
  end;

  if FColSpan <> AValue then
  begin
    FColSpan := AValue;
    Changed(False);
  end;
end;

procedure TGridPlacementItem.SetControl(AValue: TControl);
begin
  if FControl = AValue then
  begin
    Exit;
  end;

  FControl := AValue;

  if Assigned(FControl) then
  begin
    { 주의: <b>통지를 받겠다고 등록해야 Notification 이 온다.</b> 폼에 얹은 컨트롤의 Owner 는
      대개 <b>폼</b>이고 이 패널은 Parent 일 뿐이다 — Owner 가 아니면 그 컨트롤이 해제돼도
      이쪽으로 통지가 오지 않아, 항목에 해제된 포인터가 남는다.
      주의: FreeNotification 은 여러 번 불러도 안전하다(중복 등록하지 않는다). }
    if Collection.Owner is TComponent then
    begin
      FControl.FreeNotification(TComponent(Collection.Owner));
    end;

    { 이름이 있으면 저장용 이름도 함께 맞춘다 — 코드로 붙였다가 폼을 저장해도 이어진다. }
    if FControl.Name <> '' then
    begin
      FControlName := FControl.Name;
    end;
  end;

  Changed(False);
end;

procedure TGridPlacementItem.SetControlName(const AValue: string);
begin
  if FControlName = AValue then
  begin
    Exit;
  end;

  FControlName := AValue;

  { 이름이 바뀌면 붙들고 있던 컨트롤은 더 이상 그 이름이 아니다 — 다시 풀게 둔다. }
  FControl := nil;
  Changed(False);
end;

procedure TGridPlacementItem.SetRow(AValue: Integer);
begin
  if FRow <> AValue then
  begin
    FRow := AValue;
    Changed(False);
  end;
end;

procedure TGridPlacementItem.SetRowSpan(AValue: Integer);
begin
  if AValue < 1 then
  begin
    AValue := 1;
  end;

  if FRowSpan <> AValue then
  begin
    FRowSpan := AValue;
    Changed(False);
  end;
end;

{$ENDREGION}

{$REGION 'TGridPlacements'}

constructor TGridPlacements.Create(AOwner: TPersistent);
begin
  inherited Create(AOwner, TGridPlacementItem);
end;

function TGridPlacements.Add: TGridPlacementItem;
begin
  Result := TGridPlacementItem(inherited Add);
end;

function TGridPlacements.Add(AControl: TControl; ACol, ARow: Integer;
  AColSpan, ARowSpan: Integer): TGridPlacementItem;
begin
  Result := Add;
  Result.Control := AControl;
  Result.Col := ACol;
  Result.Row := ARow;
  Result.ColSpan := AColSpan;
  Result.RowSpan := ARowSpan;
end;

function TGridPlacements.AddText(ACol, ARow: Integer;
  const ACaption: string): TGridPlacementItem;
begin
  Result := Add(nil, ACol, ARow);
  Result.Caption := ACaption;
end;

function TGridPlacements.AddValue(ACol, ARow: Integer;
  const AValue, AUnits: string): TGridPlacementItem;
begin
  Result := Add(nil, ACol, ARow);
  Result.Caption := AValue;
  Result.Units := AUnits;
  Result.CellKind := gckValue;
end;

function TGridPlacements.IndexOfItem(AItem: Pointer): Integer;
begin
  for var I := 0 to Count - 1 do
  begin
    if Pointer(Items[I]) = AItem then
    begin
      Exit(I);
    end;
  end;

  Result := -1;
end;

function TGridPlacements.FindByCell(ACol, ARow: Integer): TGridPlacementItem;
begin
  for var I := 0 to Count - 1 do
  begin
    var LItem := Items[I];
    if (LItem.Control = nil) and (LItem.Col = ACol) and (LItem.Row = ARow) then
    begin
      Exit(LItem);
    end;
  end;

  Result := nil;
end;

function TGridPlacements.FindByControl(AControl: TControl): TGridPlacementItem;
begin
  Result := nil;
  if AControl = nil then
  begin
    Exit;
  end;

  for var I := 0 to Count - 1 do
  begin
    if Items[I].Control = AControl then
    begin
      Exit(Items[I]);
    end;
  end;

  { 아직 이름을 풀지 못한 항목도 이 자식의 것일 수 있다(.dfm 로드 직후). }
  if AControl.Name <> '' then
  begin
    Result := FindByName(AControl.Name);
  end;
end;

function TGridPlacements.FindByName(const AName: string): TGridPlacementItem;
begin
  Result := nil;
  if AName = '' then
  begin
    Exit;
  end;

  for var I := 0 to Count - 1 do
  begin
    if SameText(Items[I].ControlName, AName) then
    begin
      Exit(Items[I]);
    end;
  end;
end;

function TGridPlacements.GetItem(AIndex: Integer): TGridPlacementItem;
begin
  Result := TGridPlacementItem(inherited Items[AIndex]);
end;

procedure TGridPlacements.SetItem(AIndex: Integer; AValue: TGridPlacementItem);
begin
  inherited SetItem(AIndex, AValue);
end;

procedure TGridPlacements.Update(AItem: TCollectionItem);
begin
  inherited;

  if Owner is TCustomGridPanel then
  begin
    { 고칠 칸이 있으면 Tab 으로 들어올 수 있어야 한다. }
    if not (csDesigning in TCustomGridPanel(Owner).ComponentState) and TCustomGridPanel(Owner).HasEditCells then
    begin
      TCustomGridPanel(Owner).TabStop := True;
    end;

    TCustomGridPanel(Owner).BandChanged;
  end;
end;

{$ENDREGION}

{$REGION '칸 편집기'}
resourcestring
  SCellEditClassUnknown = '칸 편집기 클래스 "%s" 를 찾을 수 없습니다. RegisterClass 로 등록해야 합니다.';

var
  GridPanelTexts: array[0..0] of TResStringItem;

type
  TCellEditClass = class of TComponent;

const
  { 앱이 등록하지 않아도 되는 편집기 }
  CELL_EDIT_CLASSES: array[0..8] of TCellEditClass = (TEdit, TComboBox, TSpinEdit, TDateTimePicker, TCheckBox, TMemo,
    TMaskEdit, TButtonEdit, TColorButton);

function GridCellEditClasses: TArray<string>;
begin
  Result := nil;
  for var LClass in CELL_EDIT_CLASSES do
  begin
    Result := Result + [string(LClass.ClassName)];
  end;
end;

function FindCellEditClass(const AName: string): TComponentClass;
begin
  for var LClass in CELL_EDIT_CLASSES do
  begin
    if SameText(LClass.ClassName, AName) then
    begin
      Exit(LClass);
    end;
  end;

  var LFound := GetClass(AName);
  if (LFound = nil) or not LFound.InheritsFrom(TCustomControl) then
  begin
    raise EClassNotFound.Create(SRes(@SCellEditClassUnknown, [AName]));
  end;

  Result := TComponentClass(LFound);
end;

function ReadCellDate(const AText: string; out AValue: TDateTime): Boolean;
begin
  { 저장된 날짜는 대개 ISO 꼴이다 — PC 의 날짜 형식보다 먼저 읽는다. }
  Result := TryISO8601ToDate(AText.Trim, AValue, False) or TryStrToDateTime(AText.Trim, AValue);
end;

{ 칸의 글자를 편집기에 넣는다. 모르는 컨트롤은 published 인 Text·Checked·Value·Caption 에서 처음 있는 것을 쓴다. }
procedure WriteEditor(AEditor: TControl; const AText: string; APickList: TStrings);
begin
  if AEditor is TComboBox then
  begin
    var LCombo := TComboBox(AEditor);
    LCombo.Items.Assign(APickList);
    { 목록에 없는 값도 보이게 한다 — 고르기 전용 콤보는 목록에 없는 글자를 보이지 못한다. }
    if (AText <> '') and (LCombo.Items.IndexOf(AText) < 0) then
    begin
      LCombo.Items.Insert(0, AText);
    end;

    LCombo.Text := AText;
  end
  else
  if AEditor is TSpinEdit then
  begin
    var LValue: TDecimal;
    if not TryReadNumber(AText, LValue) then
    begin
      LValue := 0;
    end;

    { 적힌 자릿수만큼 — 1.50 은 두 자리다 }
    var LNumber := AText.Trim;
    var LPoint := LNumber.LastIndexOfAny(['.', FormatSettings.DecimalSeparator]);
    { 앞서 정한 범위로 값이 잘리지 않게 넓혀 둔다. 좁히는 것은 OnCreateEditor 의 몫이다. }
    TSpinEdit(AEditor).DecimalPlaces := LNumber.Length - LPoint - 1;
    TSpinEdit(AEditor).Min := -MaxDouble;
    TSpinEdit(AEditor).Max := MaxDouble;
    TSpinEdit(AEditor).Value := LValue.ToDouble;
  end
  else
  if AEditor is TCustomEdit then
  begin
    TCustomEdit(AEditor).Text := AText;
  end
  else
  if AEditor is TMemo then
  begin
    TMemo(AEditor).Text := AText;
  end
  else
  if AEditor is TDateTimePicker then
  begin
    var LDate: TDateTime;
    if not ReadCellDate(AText, LDate) then
    begin
      LDate := System.SysUtils.Date;
    end;

    TDateTimePicker(AEditor).DateTime := LDate;
  end
  else
  if AEditor is TColorButton then
  begin
    var LColor: Integer;
    TColorButton(AEditor).Color := if IdentToColor(AText, LColor) or TryStrToInt(AText, LColor) then TColor(LColor) else clBlack;
  end
  else
  begin
    for var LName in ['Text', 'Checked', 'Value', 'Caption'] do
    begin
      if IsPublishedProp(AEditor, LName) then
      begin
        if LName = 'Checked' then
        begin
          SetOrdProp(AEditor, LName, Ord(SameText(AText, 'True')));
        end
        else
        begin
          SetPropValue(AEditor, LName, AText);
        end;

        Break;
      end;
    end;
  end;
end;

function ReadEditor(AEditor: TControl): string;
begin
  Result := '';
  if AEditor is TSpinEdit then
  begin
    Result := FloatToStrF(TSpinEdit(AEditor).Value, ffFixed, 18, TSpinEdit(AEditor).DecimalPlaces,
      TFormatSettings.Invariant);
  end
  else
  if AEditor is TCustomEdit then
  begin
    Result := TCustomEdit(AEditor).Text;
  end
  else
  if AEditor is TMemo then
  begin
    Result := TMemo(AEditor).Text;
  end
  else
  if AEditor is TDateTimePicker then
  begin
    Result := FormatDateTime('yyyy-mm-dd', TDateTimePicker(AEditor).DateTime);
  end
  else
  if AEditor is TColorButton then
  begin
    Result := ColorToString(TColorButton(AEditor).Color);
  end
  else
  begin
    for var LName in ['Text', 'Checked', 'Value', 'Caption'] do
    begin
      if IsPublishedProp(AEditor, LName) then
      begin
        if LName = 'Checked' then
        begin
          Exit(BoolToStr(GetOrdProp(AEditor, LName) <> 0, True));
        end;

        Exit(string(GetPropValue(AEditor, LName, True)));
      end;
    end;
  end;
end;

type
  { 편집기마다 published 로 내지 않은 것이 있다 }
  TEditorPeek = class(TCustomControl);
  TDateEditorPeek = class(TDateTimePicker);

function TCustomGridPanel.CanEdit(AItem: TGridPlacementItem): Boolean;
begin
  Result := Assigned(AItem) and (AItem.EditClass <> '') and (AItem.Col >= 0) and (AItem.Row >= 0) and Enabled and
    not (csDesigning in ComponentState) and ((AItem = FEditItem) or not AItem.HasControl);
end;

function TCustomGridPanel.HasEditCells: Boolean;
begin
  for var I := 0 to FControlCollection.Count - 1 do
  begin
    if FControlCollection[I].EditClass <> '' then
    begin
      Exit(True);
    end;
  end;

  Result := False;
end;

function TCustomGridPanel.HasTabCells: Boolean;
begin
  Result := False;
  for var I := 0 to FControlCollection.Count - 1 do
  begin
    if CanEdit(FControlCollection[I]) then
    begin
      Exit(True);
    end;
  end;
end;

function TCustomGridPanel.EditCell(ACol, ARow: Integer): Boolean;
begin
  var LItem := CellItemAt(ACol, ARow);
  if not CanEdit(LItem) then
  begin
    Exit(False);
  end;

  if LItem = FEditItem then
  begin
    FEditor.SetFocus;
    Exit(True);
  end;

  if not EndEdit then
  begin
    Exit(False);
  end;

  { OnCellEdited 가 칸을 지웠을 수도 있다 }
  LItem := CellItemAt(ACol, ARow);
  if not CanEdit(LItem) then
  begin
    Exit(False);
  end;

  var LEditor := FindCellEditClass(LItem.EditClass).Create(Self) as TControl;
  try
    LEditor.Visible := False;
    LEditor.Parent := Self;
    if LEditor is TCustomEdit then
    begin
      TCustomEdit(LEditor).Standalone := False;
      TCustomEdit(LEditor).ShowClearButton := False;
      TCustomEdit(LEditor).SpecialKeys := [eskReturn, eskEscape];
    end
    else
    if LEditor is TDateTimePicker then
    begin
      TDateTimePicker(LEditor).ShowBorder := False;
    end;

    if IsPublishedProp(LEditor, 'Alignment') and not (LEditor is TCheckBox) then
    begin
      SetOrdProp(LEditor, 'Alignment', Ord(if LItem.CellKind = gckValue then taRightJustify else LItem.Alignment));
    end;

    if (LEditor is TCustomEdit) or (LEditor is TMemo) or (LEditor is TDateTimePicker) then
    begin
      var LFont := TEditorPeek(LEditor).Font;
      LFont.Assign(Font);
      if LItem.FontName <> '' then
      begin
        LFont.Name := LItem.FontName;
      end;

      if LItem.FontSize > 0 then
      begin
        LFont.Size := LItem.FontSize;
      end;

      LFont.Style := LItem.FontStyle;
    end;

    WriteEditor(LEditor, LItem.Caption, LItem.PickList);
    if Assigned(FOnCreateEditor) then
    begin
      FOnCreateEditor(Self, LItem, LEditor);
    end;

    TEditorPeek(LEditor).OnExit := EditorExit;
    TEditorPeek(LEditor).OnKeyDown := EditorKeyDown;
  except
    LEditor.Free;
    raise;
  end;

  FEditStart := ReadEditor(LEditor);
  FEditor := LEditor;
  FEditItem := LItem;
  FCurrentItem := LItem;
  { 배치는 미리 넣은 컨트롤과 같은 길로 한다 — 칸 전체·여백·칸을 벗어나지 않음이 그대로 지켜진다. }
  LItem.FControl := LEditor;
  LEditor.Visible := True;
  Realign;
  Invalidate;
  LEditor.SetFocus;
  if LEditor is TCustomEdit then
  begin
    TCustomEdit(LEditor).SelectAll;
  end;

  Result := True;
end;

procedure TCustomGridPanel.HideEditor;
begin
  var LEditor := FEditor;
  if Assigned(FEditItem) then
  begin
    FEditItem.FControl := nil;
  end;

  FEditItem := nil;
  FEditor := nil;
  if LEditor = nil then
  begin
    Exit;
  end;

  FreeAndNil(FEndedEditor);
  FEndedEditor := LEditor;
  LEditor.Visible := False;
  Realign;
  Invalidate;
end;

function TCustomGridPanel.EndEdit(AAccept: Boolean): Boolean;
begin
  Result := True;
  var LStays := FEditorStays;
  FEditorStays := False;
  if (FEditor = nil) or (AAccept and FTypedKeptBack) then
  begin
    Exit;
  end;

  var LItem := FEditItem;
  var LText := ReadEditor(FEditor);
  if AAccept and (LText <> FEditStart) then
  begin
    var LAccept := True;
    if Assigned(FOnCellEdited) then
    begin
      FOnCellEdited(Self, LItem, LText, LAccept);
    end;

    if not LAccept then
    begin
      if Assigned(FEditor) then
      begin
        FEditor.SetFocus;
      end;

      Exit(False);
    end;

    { 이벤트가 편집을 끝내거나 칸을 지웠으면 넣을 곳이 없다 }
    if FEditItem <> LItem then
    begin
      Exit;
    end;

    { 제자리에서 확정한다: 값만 넣고 치던 칸은 그대로 둔다 }
    if LStays then
    begin
      FEditStart := LText;
    end
    else
    begin
      HideEditor;
    end;

    LItem.Caption := LText;
  end
  else
  if not LStays then
  begin
    HideEditor;
  end;
end;

procedure TCustomGridPanel.ForgetItem(AItem: TGridPlacementItem);
begin
  if FCurrentItem = AItem then
  begin
    FCurrentItem := nil;
  end;

  if FEditItem = AItem then
  begin
    HideEditor;
  end;
end;

function TCustomGridPanel.EditorHasPopup: Boolean;
begin
  { 목록·달력이 떠 있으면 포커스도 Enter·Esc 도 그것의 것이다. }
  Result := ((FEditor is TDropdownEdit) and TDropdownEdit(FEditor).DroppedDown) or
    ((FEditor is TDateTimePicker) and TDateEditorPeek(FEditor).IsDropdownOpen);
end;

procedure TCustomGridPanel.EditorExit(ASender: TObject);
begin
  if (ASender = FEditor) and not EditorHasPopup then
  begin
    EndEdit;
  end;
end;

procedure TCustomGridPanel.EditorKeyDown(ASender: TObject; var AKey: Word; AShift: TShiftState);
begin
  if (ASender <> FEditor) or EditorHasPopup then
  begin
    Exit;
  end;

  case AKey of
    VK_RETURN:
      begin
        { 여러 줄 편집기의 Enter 는 줄바꿈이다. 마치려면 Ctrl+Enter. }
        if (FEditor is TMemo) and not (ssCtrl in AShift) then
        begin
          Exit;
        end;

        AKey := 0;
        if not FEditor.FinishEdit then
        begin
          Exit;
        end;

        var LWindow := FEditor.WindowControl;
        if Assigned(LWindow) then
        begin
          LWindow.FocusNext(False);
        end;
      end;

    VK_ESCAPE:
      begin
        AKey := 0;
        EndEdit(False);
        SetFocus;
      end;
  end;
end;

function TCustomGridPanel.TakesChildKey(AFrom: Vcl.Base.Controls.TControl; AKey: Word; AShift: TShiftState): Boolean;
begin
  { 편집기가 Enter·Esc 를 스스로 받지 않는 종류(날짜·체크)일 때 — 폼의 기본·취소 단추보다 먼저다. }
  Result := False;
  if Assigned(FEditor) and FEditor.HoldsControl(AFrom) then
  begin
    var LKey := AKey;
    EditorKeyDown(FEditor, LKey, AShift);
    Result := LKey = 0;
  end;
end;

function TCustomGridPanel.InputUnread(out AReason: string): Boolean;
begin
  { 편집기가 읽지 못한 것은 편집기가 먼저 답한다 }
  Result := Assigned(FEditor) and not EditorHasPopup and not FinishEdit;
  AReason := if Result then SLangDef('grid.edit.invalid', '값이 올바르지 않습니다') else '';
end;

function TCustomGridPanel.HoldsTyped: Boolean;
begin
  Result := Assigned(FEditor) and not (csDestroying in ComponentState);
end;

procedure TCustomGridPanel.KeepBackTyped(AOn: Boolean);
begin
  FTypedKeptBack := AOn;
end;

procedure TCustomGridPanel.DropTyped;
begin
  if HoldsTyped then
  begin
    EndEdit(False);
  end;
end;

function TCustomGridPanel.FinishEdit: Boolean;
begin
  if Assigned(FEditor) and not EditorHasPopup then
  begin
    if not FEditor.FinishEdit then
    begin
      Exit(False);
    end;

    FEditorStays := Vcl.Base.Controls.FinishingInPlace;
    if not EndEdit then
    begin
      Exit(False);
    end;
  end;

  Result := inherited FinishEdit;
end;

procedure TCustomGridPanel.MouseDown(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer);
begin
  inherited;

  var LCol, LRow: Integer;
  if (AButton = mbLeft) and not (csDesigning in ComponentState) and HasEditCells and
    DesignCellAt(AX, AY, LCol, LRow) and not EditCell(LCol, LRow) then
  begin
    { 고칠 수 없는 칸을 눌렀다: 하던 편집을 마친다 }
    EndEdit;
  end;
end;

procedure TCustomGridPanel.KeyDown(var AKey: Word; AShift: TShiftState);
begin
  inherited;

  if ((AKey = VK_F2) or (AKey = VK_RETURN)) and (FEditor = nil) and HasEditCells then
  begin
    var LItem := FCurrentItem;
    for var I := 0 to FControlCollection.Count - 1 do
    begin
      if (LItem = nil) and CanEdit(FControlCollection[I]) then
      begin
        LItem := FControlCollection[I];
      end;
    end;

    if Assigned(LItem) and EditCell(LItem.Col, LItem.Row) then
    begin
      AKey := 0;
    end;
  end;
end;

function TCustomGridPanel.MoveTab(AFrom: Vcl.Base.Controls.TControl; AStops: TList; ABackwards: Boolean): Boolean;
begin
  Result := False;
  { 멈출 곳을 칸 차례(행 먼저)로 늘어놓는다: 고칠 칸은 그 항목, 미리 넣은 컨트롤은 그 안의 멈출 컨트롤들. }
  var LStops := TList.Create;
  try
    var LFrom := -1;
    for var R := 0 to FRowCollection.Count - 1 do
    begin
      for var C := 0 to FColumnCollection.Count - 1 do
      begin
        for var I := 0 to FControlCollection.Count - 1 do
        begin
          var LItem := FControlCollection[I];
          if (LItem.Col <> C) or (LItem.Row <> R) then
          begin
            Continue;
          end;

          if CanEdit(LItem) then
          begin
            if (LItem = FEditItem) or ((AFrom = Self) and (LItem = FCurrentItem)) then
            begin
              LFrom := LStops.Count;
            end;

            LStops.Add(LItem);
          end
          else
          if Assigned(LItem.Control) then
          begin
            for var K := 0 to AStops.Count - 1 do
            begin
              if LItem.Control.HoldsControl(Vcl.Base.Controls.TControl(AStops[K])) then
              begin
                LStops.Add(AStops[K]);
              end;
            end;
          end;
        end;
      end;
    end;

    { 칸을 정하지 않은 자식은 뒤에 }
    for var K := 0 to AStops.Count - 1 do
    begin
      var LStop := Vcl.Base.Controls.TControl(AStops[K]);
      if (LStop <> Self) and (LStop <> FEditor) and HoldsControl(LStop) and (LStops.IndexOf(LStop) < 0) then
      begin
        LStops.Add(LStop);
      end;
    end;

    if (LFrom < 0) and Assigned(AFrom) then
    begin
      LFrom := LStops.IndexOf(AFrom);
    end;

    { 값이 거부되면 그 칸에 머문다 }
    if not EndEdit then
    begin
      Exit(True);
    end;

    var LNext: Integer;
    if ABackwards then
    begin
      LNext := if AFrom = nil then LStops.Count - 1 else LFrom - 1;
    end
    else
    begin
      LNext := LFrom + 1;
    end;

    if (LNext < 0) or (LNext >= LStops.Count) then
    begin
      Exit;
    end;

    Result := True;
    if FControlCollection.IndexOfItem(LStops[LNext]) >= 0 then
    begin
      var LItem := TGridPlacementItem(LStops[LNext]);
      EditCell(LItem.Col, LItem.Row);
    end
    else
    begin
      Vcl.Base.Controls.TControl(LStops[LNext]).SetFocus;
    end;
  finally
    LStops.Free;
  end;
end;
{$ENDREGION}

{$REGION 'TGridPanel'}

function TCustomGridPanel.IsControlCollectionStored: Boolean;
begin
  Result := ControlCollection.Count > 0;
end;

constructor TCustomGridPanel.Create(AOwner: TComponent);
begin
  inherited;

  FOwnSizes          := TDictionary<TControl, TSize>.Create;
  FColumnCollection  := TGridBands.Create(Self);
  FControlCollection := TGridPlacements.Create(Self);
  FRowCollection     := TGridBands.Create(Self);
  FGridLineColor     := clNone;
  FCellPadding       := 3;
  FFlatCellControls  := True;

  { 기본 2열 × 1행 }
  FColumnCollection.Add;
  FColumnCollection.Add;
  FRowCollection.Add;
  FRowCollection[0].SizeStyle := gssPercent;
  FRowCollection[0].Value     := 100.0;

  Width  := 185;
  Height := 105;
end;

destructor TCustomGridPanel.Destroy;
begin
  FreeAndNil(FOwnSizes);
  FreeAndNil(FControlCollection);
  FreeAndNil(FColumnCollection);
  FreeAndNil(FRowCollection);
  inherited;
end;

procedure TCustomGridPanel.BandChanged;
begin
  Realign;
  Invalidate;
end;

function TCustomGridPanel.CalcBandSizes(ABands: TGridBands; ATotal: Integer): TArray<Integer>;
var
  LN: Integer;
  LFixed: Integer;
  LPctSum: Double;
  LAutoCount: Integer;
  LRemain: Integer;
  LIdx: Integer;
begin
  LN := ABands.Count;
  if LN = 0 then
  begin
    Exit(nil);
  end;

  SetLength(Result, LN);

  LFixed     := 0;
  LPctSum    := 0;
  LAutoCount := 0;

  { 1차 패스: 절댓값 먼저, 백분율/auto 합산 }
  for var I := 0 to LN - 1 do
  begin
    var LBand := ABands[I];
    if LBand.SizeStyle = gssAbsolute then
    begin
      Result[I] := MulDiv(Round(LBand.Value), CurrentPPI, 96);
      Inc(LFixed, Result[I]);
    end
    else
    if LBand.SizeStyle = gssPercent then
    begin
      LPctSum := LPctSum + LBand.Value;
    end
    else
    begin
      Inc(LAutoCount);
    end;
  end;

  LRemain := Max(0, ATotal - LFixed);

  { 2차 패스: 백분율 — 마지막 percent 밴드에 잔여 보정으로 합계가 정확히 LRemain이 되도록 }
  var LLastPctIdx := -1;
  for var I := 0 to LN - 1 do
  begin
    if ABands[I].SizeStyle = gssPercent then
    begin
      LLastPctIdx := I;
    end;
  end;

  var LPctAssigned := 0;
  for var I := 0 to LN - 1 do
  begin
    if ABands[I].SizeStyle = gssPercent then
    begin
      if LPctSum > 0 then
      begin
        if I = LLastPctIdx then
        begin
          Result[I] := LRemain - LPctAssigned;
        end
        else
        begin
          Result[I] := Round(LRemain * (ABands[I].Value / LPctSum));
          Inc(LPctAssigned, Result[I]);
        end;
      end
      else
      begin
        Result[I] := 0;
      end;
    end;
  end;

  { 3차 패스: auto — 남은 공간 균등분배 }
  if LAutoCount > 0 then
  begin
    var LPctUsed := 0;
    for var I := 0 to LN - 1 do
    begin
      if ABands[I].SizeStyle = gssPercent then
      begin
        Inc(LPctUsed, Result[I]);
      end;
    end;

    var LAutoRemain := Max(0, LRemain - LPctUsed);
    var LAutoSize   := LAutoRemain div LAutoCount;

    LIdx := 0;
    for var I := 0 to LN - 1 do
    begin
      if ABands[I].SizeStyle = gssAuto then
      begin
        if LIdx < LAutoCount - 1 then
          Result[I] := LAutoSize
        else
          Result[I] := LAutoRemain - LAutoSize * (LAutoCount - 1);

        Inc(LIdx);
      end;
    end;
  end;
end;

function TCustomGridPanel.PlacementOf(AControl: TControl): TGridPlacement;
begin
  { 지정이 없으면 한 칸짜리로 순서대로 흘러 들어간다. }
  Result := Default(TGridPlacement);
  Result.Control := AControl;
  Result.Col := -1;
  Result.Row := -1;
  Result.ColSpan := 1;
  Result.RowSpan := 1;

  var LItem := FControlCollection.FindByControl(AControl);
  if LItem = nil then
  begin
    Exit;
  end;

  Result.Col := LItem.Col;
  Result.Row := LItem.Row;
  Result.ColSpan := LItem.ColSpan;
  Result.RowSpan := LItem.RowSpan;
end;

procedure TCustomGridPanel.SetPlacement(const AValue: TGridPlacement);
begin
  if AValue.Control = nil then
  begin
    Exit;
  end;

  var LItem := FControlCollection.FindByControl(AValue.Control);
  if LItem = nil then
  begin
    LItem := FControlCollection.Add;
  end;

  { Control 세터가 FreeNotification 등록과 이름 동기화를 함께 한다. }
  LItem.Control := AValue.Control;
  LItem.Col := AValue.Col;
  LItem.Row := AValue.Row;
  LItem.ColSpan := AValue.ColSpan;
  LItem.RowSpan := AValue.RowSpan;
end;

procedure TCustomGridPanel.SetControlCollection(AValue: TGridPlacements);
begin
  FControlCollection.Assign(AValue);
end;

procedure TCustomGridPanel.SetCellPadding(AValue: Integer);
begin
  if AValue < 0 then
  begin
    AValue := 0;
  end;

  if FCellPadding <> AValue then
  begin
    FCellPadding := AValue;
    BandChanged;
  end;
end;

procedure TCustomGridPanel.SetFlatCellControls(AValue: Boolean);
begin
  if FFlatCellControls <> AValue then
  begin
    FFlatCellControls := AValue;
    BandChanged;
  end;
end;

procedure TCustomGridPanel.SetGridLineColor(AValue: TColor);
begin
  if FGridLineColor <> AValue then
  begin
    FGridLineColor := AValue;
    Invalidate;
  end;
end;

procedure TCustomGridPanel.SetGridLines(AValue: Boolean);
begin
  if FGridLines <> AValue then
  begin
    FGridLines := AValue;
    { 컨트롤이 선만큼 비켜 앉는다 }
    Realign;
    Invalidate;
  end;
end;

procedure TCustomGridPanel.SetUnitWidth(AValue: Integer);
begin
  if AValue < 0 then
  begin
    AValue := 0;
  end;

  if FUnitWidth <> AValue then
  begin
    FUnitWidth := AValue;
    Invalidate;
  end;
end;

procedure TCustomGridPanel.CMControlChange(var AMsg: TCMControlChange);
begin
  inherited;

  ChangeChild(AMsg.Control, AMsg.Inserting);
end;

procedure TCustomGridPanel.ChangeChild(AControl: TControl; AInserting: Boolean);
begin
  { 읽는 중에 들어온 자식은 파일의 항목이 이름으로 찾는다(ResolvePlacements) — 여기서 더하면 항목이 둘이 된다. }
  if not (csDesigning in ComponentState) or (ComponentState * [csLoading, csDestroying] <> []) then
  begin
    Exit;
  end;

  if AInserting then
  begin
    if FControlCollection.FindByControl(AControl) = nil then
    begin
      FControlCollection.Add.Control := AControl;
    end;

    Exit;
  end;

  var LItem := FControlCollection.FindByControl(AControl);
  if not Assigned(LItem) then
  begin
    Exit;
  end;

  { 표의 칸은 컨트롤이 떠나도 남는다(Notification 과 같은 규칙) }
  if LItem.HasCell then
  begin
    LItem.ReleaseControl;
  end
  else
  begin
    LItem.Free;
  end;
end;

procedure TCustomGridPanel.Loaded;
begin
  inherited;

  ResolvePlacements;
  BandChanged;
end;

procedure TCustomGridPanel.CreateWnd;
begin
  inherited;

  { 이름으로 저장된 배치가 아직 안 풀렸으면 여기서 한 번 더 — 자식이 이 시점에는 다 있다. }
  ResolvePlacements;
  Realign;
end;

procedure TCustomGridPanel.ResolvePlacements;
begin
  for var I := 0 to FControlCollection.Count - 1 do
  begin
    var LItem := FControlCollection[I];
    if Assigned(LItem.Control) or (LItem.ControlName = '') then
    begin
      Continue;
    end;

    { 주의: <b>자식 중에서만</b> 찾는다. 폼 전체에서 이름으로 찾으면 이 패널 밖의 컨트롤을
      끌어와 배치하려 들 수 있다 — 배치는 자기 자식에게만 뜻이 있다. }
    for var K := 0 to ControlCount - 1 do
    begin
      if SameText(Controls[K].Name, LItem.ControlName) then
      begin
        LItem.Control := Controls[K];
        Break;
      end;
    end;
  end;
end;

procedure TCustomGridPanel.SetSpan(AControl: TControl; AColSpan, ARowSpan: Integer);
begin
  if AControl = nil then
  begin
    Exit;
  end;

  var LPlace := PlacementOf(AControl);
  LPlace.ColSpan := Max(1, AColSpan);
  LPlace.RowSpan := Max(1, ARowSpan);
  SetPlacement(LPlace);
end;

function TCustomGridPanel.SetLabel(ACol, ARow: Integer; const AText: string): TGridPlacementItem;
begin
  Result := FControlCollection.FindByCell(ACol, ARow);
  if Assigned(Result) then
  begin
    Result.Caption := AText;
    Exit;
  end;

  Result := FControlCollection.AddText(ACol, ARow, AText);
end;

function TCustomGridPanel.SetLabel(ACol, ARow: Integer; const AFormat: string;
  const AArgs: array of const): TGridPlacementItem;
begin
  Result := SetLabel(ACol, ARow, Format(AFormat, AArgs));
end;

function TCustomGridPanel.SetValue(ACol, ARow: Integer; const AValue, AUnits: string): TGridPlacementItem;
begin
  Result := FControlCollection.FindByCell(ACol, ARow);
  if not Assigned(Result) then
  begin
    Result := FControlCollection.AddValue(ACol, ARow, AValue, AUnits);
    Exit;
  end;

  { 이미 글자 칸이던 자리도 수치 칸으로 바뀐다 — 종류를 함께 세워야 단위가 그려진다. }
  Result.CellKind := gckValue;
  Result.Caption := AValue;
  Result.Units := AUnits;
end;

procedure TCustomGridPanel.SetCell(AControl: TControl; ACol, ARow: Integer;
  AColSpan, ARowSpan: Integer);
begin
  if AControl = nil then
  begin
    Exit;
  end;

  var LPlace := PlacementOf(AControl);
  LPlace.Col := Max(0, ACol);
  LPlace.Row := Max(0, ARow);
  LPlace.ColSpan := Max(1, AColSpan);
  LPlace.RowSpan := Max(1, ARowSpan);
  SetPlacement(LPlace);
end;

function TCustomGridPanel.CellItemAt(ACol, ARow: Integer): TGridPlacementItem;
begin
  Result := nil;
  for var I := 0 to FControlCollection.Count - 1 do
  begin
    var LItem := FControlCollection[I];
    if (LItem.Col < 0) or (LItem.Row < 0) or
      (ACol < LItem.Col) or (ACol >= LItem.Col + LItem.ColSpan) or
      (ARow < LItem.Row) or (ARow >= LItem.Row + LItem.RowSpan) then
    begin
      Continue;
    end;

    if (LItem.Control = nil) and (LItem.ControlName = '') then
    begin
      Exit(LItem);
    end;

    if Result = nil then
    begin
      Result := LItem;
    end;
  end;
end;

procedure TCustomGridPanel.ExpandRange(var ACol, ARow, AColSpan, ARowSpan: Integer);
begin
  var LRight := Min(ACol + Max(1, AColSpan), FColumnCollection.Count);
  var LBottom := Min(ARow + Max(1, ARowSpan), FRowCollection.Count);
  ACol := EnsureRange(ACol, 0, Max(0, FColumnCollection.Count - 1));
  ARow := EnsureRange(ARow, 0, Max(0, FRowCollection.Count - 1));
  LRight := Max(LRight, ACol + 1);
  LBottom := Max(LBottom, ARow + 1);

  { 덩어리 하나를 품으면 다른 덩어리에 걸칠 수 있다 — 더 넓어지지 않을 때까지 돈다. }
  var LGrown := True;
  while LGrown do
  begin
    LGrown := False;
    for var I := 0 to FControlCollection.Count - 1 do
    begin
      var LItem := FControlCollection[I];
      var LItemRight := Min(LItem.Col + LItem.ColSpan, FColumnCollection.Count);
      var LItemBottom := Min(LItem.Row + LItem.RowSpan, FRowCollection.Count);
      if (LItem.Col < 0) or (LItem.Row < 0) or (LItem.Col >= LRight) or (LItemRight <= ACol) or
        (LItem.Row >= LBottom) or (LItemBottom <= ARow) then
      begin
        Continue;
      end;

      if (LItem.Col < ACol) or (LItem.Row < ARow) or (LItemRight > LRight) or (LItemBottom > LBottom) then
      begin
        ACol := Min(ACol, LItem.Col);
        ARow := Min(ARow, LItem.Row);
        LRight := Max(LRight, LItemRight);
        LBottom := Max(LBottom, LItemBottom);
        LGrown := True;
      end;
    end;
  end;

  AColSpan := LRight - ACol;
  ARowSpan := LBottom - ARow;
end;

function TCustomGridPanel.MergeCells(ACol, ARow, AColSpan, ARowSpan: Integer): TGridPlacementItem;
begin
  Result := nil;
  if not EndEdit then
  begin
    Exit;
  end;

  ExpandRange(ACol, ARow, AColSpan, ARowSpan);

  { 범위 안의 항목을 왼쪽 위부터 모은다(한 칸에 글자와 컨트롤이 함께 있을 수도 있다). }
  var LInside: TArray<TGridPlacementItem> := nil;
  var LKept: TGridPlacementItem := nil;
  for var R := ARow to ARow + ARowSpan - 1 do
  begin
    for var C := ACol to ACol + AColSpan - 1 do
    begin
      for var I := 0 to FControlCollection.Count - 1 do
      begin
        var LItem := FControlCollection[I];
        if (LItem.Col <> C) or (LItem.Row <> R) then
        begin
          Continue;
        end;

        LInside := LInside + [LItem];
        if Assigned(LItem.Control) or (LItem.ControlName <> '') then
        begin
          if Assigned(LKept) then
          begin
            Exit;
          end;

          LKept := LItem;
        end;
      end;
    end;
  end;

  FControlCollection.BeginUpdate;
  try
    if Length(LInside) = 0 then
    begin
      LKept := FControlCollection.Add;
    end
    else
    if LKept = nil then
    begin
      LKept := LInside[0];
    end;

    var LText := '';
    for var LItem in LInside do
    begin
      if LItem.Caption <> '' then
      begin
        LText := LText + (if LText = '' then '' else ' ') + LItem.Caption;
      end;

      if LItem <> LKept then
      begin
        LItem.Free;
      end;
    end;

    LKept.Caption := LText;
    LKept.Col := ACol;
    LKept.Row := ARow;
    LKept.ColSpan := AColSpan;
    LKept.RowSpan := ARowSpan;
    Result := LKept;
  finally
    FControlCollection.EndUpdate;
  end;
end;

procedure TCustomGridPanel.UnmergeCells(ACol, ARow: Integer);
begin
  EndEdit;
  FControlCollection.BeginUpdate;
  try
    for var I := 0 to FControlCollection.Count - 1 do
    begin
      var LItem := FControlCollection[I];
      if (LItem.Col >= 0) and (LItem.Row >= 0) and
        (ACol >= LItem.Col) and (ACol < LItem.Col + LItem.ColSpan) and
        (ARow >= LItem.Row) and (ARow < LItem.Row + LItem.RowSpan) then
      begin
        LItem.ColSpan := 1;
        LItem.RowSpan := 1;
      end;
    end;
  finally
    FControlCollection.EndUpdate;
  end;
end;

procedure TCustomGridPanel.InsertBand(ABands: TGridBands; AIndex: Integer);
begin
  EndEdit;
  AIndex := EnsureRange(AIndex, 0, ABands.Count);
  var LIsColumn := ABands = FColumnCollection;

  FControlCollection.BeginUpdate;
  try
    { 옆 밴드의 크기를 물려받는다 — 비율은 서로 견주는 값이라 새 밴드가 옆과 같은 폭이 된다. }
    var LNeighbour: TGridBand := nil;
    if ABands.Count > 0 then
    begin
      LNeighbour := ABands[Max(0, AIndex - 1)];
    end;

    var LBand := ABands.Add;
    if Assigned(LNeighbour) then
    begin
      LBand.SizeStyle := LNeighbour.SizeStyle;
      LBand.Value := LNeighbour.Value;
    end;
    LBand.Index := AIndex;

    for var I := 0 to FControlCollection.Count - 1 do
    begin
      var LItem := FControlCollection[I];
      if LIsColumn then
      begin
        if LItem.Col >= AIndex then
        begin
          LItem.Col := LItem.Col + 1;
        end
        else
        if (LItem.Col >= 0) and (LItem.Col + LItem.ColSpan > AIndex) then
        begin
          LItem.ColSpan := LItem.ColSpan + 1;
        end;
      end
      else
      begin
        if LItem.Row >= AIndex then
        begin
          LItem.Row := LItem.Row + 1;
        end
        else
        if (LItem.Row >= 0) and (LItem.Row + LItem.RowSpan > AIndex) then
        begin
          LItem.RowSpan := LItem.RowSpan + 1;
        end;
      end;
    end;
  finally
    FControlCollection.EndUpdate;
  end;
end;

procedure TCustomGridPanel.DeleteBand(ABands: TGridBands; AIndex: Integer);
begin
  if (AIndex < 0) or (AIndex >= ABands.Count) or (ABands.Count = 1) then
  begin
    Exit;
  end;

  EndEdit;

  var LIsColumn := ABands = FColumnCollection;

  FControlCollection.BeginUpdate;
  try
    ABands[AIndex].Free;

    for var I := FControlCollection.Count - 1 downto 0 do
    begin
      var LItem := FControlCollection[I];
      var LStart := if LIsColumn then LItem.Col else LItem.Row;
      var LSpan := if LIsColumn then LItem.ColSpan else LItem.RowSpan;
      if (LStart < 0) or (LStart + LSpan <= AIndex) then
      begin
        Continue;
      end;

      if LStart > AIndex then
      begin
        Dec(LStart);
      end
      else
      if LSpan > 1 then
      begin
        Dec(LSpan);
      end
      else
      begin
        if (LItem.Control = nil) and (LItem.ControlName = '') then
        begin
          LItem.Free;
        end
        else
        begin
          LItem.Col := -1;
          LItem.Row := -1;
          LItem.ColSpan := 1;
          LItem.RowSpan := 1;
        end;

        Continue;
      end;

      if LIsColumn then
      begin
        LItem.Col := LStart;
        LItem.ColSpan := LSpan;
      end
      else
      begin
        LItem.Row := LStart;
        LItem.RowSpan := LSpan;
      end;
    end;
  finally
    FControlCollection.EndUpdate;
  end;
end;

procedure TCustomGridPanel.InsertColumn(AIndex: Integer);
begin
  InsertBand(FColumnCollection, AIndex);
end;

procedure TCustomGridPanel.InsertRow(AIndex: Integer);
begin
  InsertBand(FRowCollection, AIndex);
end;

procedure TCustomGridPanel.DeleteColumn(AIndex: Integer);
begin
  DeleteBand(FColumnCollection, AIndex);
end;

procedure TCustomGridPanel.DeleteRow(AIndex: Integer);
begin
  DeleteBand(FRowCollection, AIndex);
end;

procedure TCustomGridPanel.SetGridSize(AColCount, ARowCount: Integer);
begin
  AColCount := Max(1, AColCount);
  ARowCount := Max(1, ARowCount);

  while FColumnCollection.Count < AColCount do
  begin
    InsertColumn(FColumnCollection.Count);
  end;

  while FColumnCollection.Count > AColCount do
  begin
    DeleteColumn(FColumnCollection.Count - 1);
  end;

  while FRowCollection.Count < ARowCount do
  begin
    InsertRow(FRowCollection.Count);
  end;

  while FRowCollection.Count > ARowCount do
  begin
    DeleteRow(FRowCollection.Count - 1);
  end;
end;

procedure TCustomGridPanel.ClearPlacements;
begin
  if FControlCollection.Count = 0 then
  begin
    Exit;
  end;

  FControlCollection.Clear;
  BandChanged;
end;

procedure TCustomGridPanel.Notification(AComponent: TComponent; AOperation: TOperation);
begin
  inherited;

  { 배치 항목은 컨트롤 참조를 들고 있다 — 자식이 사라지면 함께 지운다. }
  if (AOperation = opRemove) and (AComponent = FEndedEditor) then
  begin
    FEndedEditor := nil;
  end;

  if (AOperation = opRemove) and (AComponent = FEditor) then
  begin
    { 편집기가 밖에서 해제됐다 — 칸은 글자로 돌아간다. }
    if Assigned(FEditItem) then
    begin
      FEditItem.FControl := nil;
    end;

    FEditItem := nil;
    FEditor := nil;
  end;

  if (AOperation = opRemove) and (FControlCollection <> nil) and (AComponent is TControl) then
  begin
    if Assigned(FOwnSizes) then
    begin
      FOwnSizes.Remove(TControl(AComponent));
    end;

    for var I := FControlCollection.Count - 1 downto 0 do
    begin
      if FControlCollection[I].Control <> AComponent then
      begin
        Continue;
      end;

      { 표의 칸은 컨트롤이 지워져도 남는다 — 바탕색·글자·합친 칸이 함께 사라지면 표가 무너진다. }
      if FControlCollection[I].HasCell then
      begin
        FControlCollection[I].ReleaseControl;
      end
      else
      begin
        FControlCollection[I].Free;
      end;
    end;
  end;
end;

procedure TCustomGridPanel.DoPaintD2D(ACanvas: TD2DCanvas);
begin
  { 주의: <b><c>inherited</c> 를 부르면 안 된다</b> — 베이스의 <c>Paint</c> 는
    <c>BeginD2DPaint</c> 로 열고 <b><c>EndDraw</c> 로 닫는다</b>. 그 뒤에 그린 것은
    세션 밖이라 <b>조용히 버려진다</b>(선도 글자도 나오지 않고 오류도 없다 — 실측).
    베이스가 하던 일(<c>DrawContainerFrame</c>)을 이 세션 안에서 직접 한다. }

  DrawContainerFrame(D2D);

  { 배경 → 글자 → 선. 배경이 글자를 덮지 않고, 선이 배경 위에 남는 순서다. }
  PaintCellBackgrounds;
  PaintCaptions;
  PaintGridLines;

  { 편집기에는 테두리가 없으므로 고치는 칸을 테두리로 보인다 }
  if Assigned(FEditItem) then
  begin
    D2D.DrawRect(CellRect(FEditItem.Col, FEditItem.Row, FEditItem.ColSpan, FEditItem.RowSpan), Theme('accent'), 1.0, 1.0);
  end;
end;

procedure TCustomGridPanel.PaintGridLines;
begin
  if not FGridLines then
  begin
    Exit;
  end;

  { 주의: 배치와 <b>같은 계산</b>을 쓴다 — 선을 따로 계산하면 반올림 한 픽셀 때문에
    컨트롤 가장자리와 선이 어긋난다(CellRect 주석과 같은 이유). }
  var LColWidths := CalcBandSizes(FColumnCollection, ClientWidth - Padding.Left - Padding.Right);
  var LRowHeights := CalcBandSizes(FRowCollection, ClientHeight - Padding.Top - Padding.Bottom);
  if (Length(LColWidths) = 0) or (Length(LRowHeights) = 0) then
  begin
    Exit;
  end;

  var LColor := FGridLineColor;
  if LColor = clNone then
  begin
    LColor := Theme('border');
  end;

  var LRight := Padding.Left;
  for var C := 0 to High(LColWidths) do
  begin
    Inc(LRight, LColWidths[C]);
  end;

  var LBottom := Padding.Top;
  for var R := 0 to High(LRowHeights) do
  begin
    Inc(LBottom, LRowHeights[R]);
  end;

  { 바깥 테두리는 언제나 한 바퀴. }
  D2D.DrawRect(Rect(Padding.Left, Padding.Top, LRight, LBottom), LColor, 1);

  var LNCols := Length(LColWidths);
  var LNRows := Length(LRowHeights);

  { 칸 시작 좌표 — AlignControls 와 같은 누적. }
  var LColX: TArray<Integer>;
  SetLength(LColX, LNCols + 1);
  LColX[0] := Padding.Left;
  for var C := 0 to LNCols - 1 do
  begin
    LColX[C + 1] := LColX[C] + LColWidths[C];
  end;

  var LRowY: TArray<Integer>;
  SetLength(LRowY, LNRows + 1);
  LRowY[0] := Padding.Top;
  for var R := 0 to LNRows - 1 do
  begin
    LRowY[R + 1] := LRowY[R] + LRowHeights[R];
  end;

  { 주의: <b>합친 칸 안쪽에는 선을 긋지 않는다.</b> 두 이웃 칸이 <b>같은 덩어리</b>면 그 사이
    경계는 없는 것이다 — 선이 지나가면 합친 것으로 보이지 않는다.
    소유 맵은 배치(AlignControls)가 남긴 것이다. 아직 배치가 돌지 않았거나 격자 크기가
    달라졌으면 맵을 믿지 않고 전부 긋는다. }
  var LHasMap := (Length(FCellOwner) = LNCols * LNRows) and
    (FOwnerCols = LNCols) and (FOwnerRows = LNRows);

  { 세로 선 — 열 사이. }
  for var C := 1 to LNCols - 1 do
  begin
    for var R := 0 to LNRows - 1 do
    begin
      if LHasMap then
      begin
        var LLeftOwner := FCellOwner[R * LNCols + C - 1];
        var LRightOwner := FCellOwner[R * LNCols + C];
        if (LLeftOwner >= 0) and (LLeftOwner = LRightOwner) then
        begin
          Continue;   { 같은 덩어리 안 — 경계가 아니다 }
        end;
      end;

      D2D.DrawVLine(LColX[C], LRowY[R], LRowY[R + 1], LColor);
    end;
  end;

  { 가로 선 — 행 사이. }
  for var R := 1 to LNRows - 1 do
  begin
    for var C := 0 to LNCols - 1 do
    begin
      if LHasMap then
      begin
        var LTopOwner := FCellOwner[(R - 1) * LNCols + C];
        var LBottomOwner := FCellOwner[R * LNCols + C];
        if (LTopOwner >= 0) and (LTopOwner = LBottomOwner) then
        begin
          Continue;
        end;
      end;

      D2D.DrawHLine(LColX[C], LColX[C + 1], LRowY[R], LColor);
    end;
  end;
end;

function TCustomGridPanel.PaintedBgColorFor(AChild: TControl): TColor;
begin
  var LItem := FControlCollection.FindByControl(AChild);
  if Assigned(LItem) and (LItem.BackColor <> clNone) then
  begin
    Exit(LItem.BackColor);
  end;

  Result := inherited PaintedBgColorFor(AChild);
end;

procedure TCustomGridPanel.PaintCellBackgrounds;
begin
  for var I := 0 to FControlCollection.Count - 1 do
  begin
    var LItem := FControlCollection[I];
    if LItem.BackColor = clNone then
    begin
      Continue;
    end;

    { 주의: 컨트롤이 든 칸도 칠한다 — 항목명 열에 바탕을 까는 것이 표에서 가장 흔한 쓰임이다.
      자식은 그 위에 자기 창으로 그려지므로 순서 문제는 없다. }
    var LRect := CellRect(LItem.Col, LItem.Row, LItem.ColSpan, LItem.RowSpan);
    if not LRect.IsEmpty then
    begin
      D2D.FillRect(LRect, LItem.BackColor);
    end;
  end;
end;

procedure TCustomGridPanel.ApplyItemFont(AItem: TGridPlacementItem);
begin
  var LName := AItem.FontName;
  if LName = '' then
  begin
    LName := Font.Name;
  end;

  var LSize := AItem.FontSize;
  if LSize <= 0 then
  begin
    LSize := Font.Size;
  end;

  D2D.SetFont(LName, LSize, fsBold in AItem.FontStyle, fsItalic in AItem.FontStyle);
end;

function TCustomGridPanel.MeasureUnitGutters: TArray<Integer>;
begin
  SetLength(Result, FColumnCollection.Count);
  if Length(Result) = 0 then
  begin
    Exit;
  end;

  var LFixed := 0;
  if FUnitWidth > 0 then
  begin
    LFixed := MulDiv(FUnitWidth, CurrentPPI, 96);
  end;

  { 주의: <b>열마다</b> 가장 긴 단위를 재 둔다 — 그 폭만큼 오른쪽을 비워야 단위 길이가 달라도
    숫자 끝이 한 줄로 선다. 칸마다 제 단위 폭으로 밀면 줄이 어긋난다. }
  for var I := 0 to FControlCollection.Count - 1 do
  begin
    var LItem := FControlCollection[I];
    if (LItem.CellKind <> gckValue) or (LItem.Units = '') then
    begin
      Continue;
    end;

    if (LItem.Col < 0) or (LItem.Col > High(Result)) or Assigned(LItem.Control) then
    begin
      Continue;
    end;

    if LFixed > 0 then
    begin
      Result[LItem.Col] := LFixed;

      Continue;
    end;

    ApplyItemFont(LItem);

    { 주의: 잰 값에 <b>여유 두 픽셀</b>을 준다 — 안티에일리어싱과 반올림 때문에 잰 폭이
      실제 그려지는 폭보다 한두 픽셀 모자랄 수 있고, 그러면 마지막 글자가 '…' 로 잘린다. }
    var LWidth := D2D.TextWidth(LItem.Units) + 2;
    if LWidth > Result[LItem.Col] then
    begin
      Result[LItem.Col] := LWidth;
    end;
  end;
end;

procedure TCustomGridPanel.PaintCaptions;
begin
  if FControlCollection.Count = 0 then
  begin
    Exit;
  end;

  var LTextColor := Theme('text');
  var LGutters := MeasureUnitGutters;
  var LGap := MulDiv(4, CurrentPPI, 96);

  { 칸마다 글꼴이 다를 수 있다 — 바뀐 항목에서만 다시 지정하고, 기본으로 되돌릴 때도
    한 번만 부른다(SetFont 는 포맷 캐시를 다시 뒤진다). }
  var LFontSet := False;
  D2D.SetFont(Font.Name, Font.Size);

  for var I := 0 to FControlCollection.Count - 1 do
  begin
    var LItem := FControlCollection[I];

    { 고치는 칸의 글자는 편집기에 있다 }
    if (LItem.Caption = '') or (LItem = FEditItem) then
    begin
      Continue;
    end;

    { 주의: 칸을 <b>꽉 채우는</b> 컨트롤이 있으면 글자는 그리지 않는다 — 어차피 덮인다.
      채우지 않는 자리(오른쪽 끝 단추 등)라면 글자와 컨트롤이 <b>같은 칸에 함께</b> 산다. }
    if Assigned(LItem.Control) and (LItem.ControlAlign = gcaFill) then
    begin
      Continue;
    end;

    var LRect := CellRect(LItem.Col, LItem.Row, LItem.ColSpan, LItem.RowSpan);
    if LRect.IsEmpty then
    begin
      Continue;
    end;

    var LOwnFont := (LItem.FontName <> '') or (LItem.FontSize > 0) or
      (LItem.FontStyle * [fsBold, fsItalic] <> []);

    if LOwnFont then
    begin
      ApplyItemFont(LItem);
      LFontSet := True;
    end
    else
    if LFontSet then
    begin
      { 앞 칸이 자기 글꼴을 썼으면 되돌린다 — 안 그러면 그 뒤 칸이 남의 글꼴로 그려진다.
        주의: 단위 폭을 재느라 SetFont 를 이미 건드렸으므로, 이 되돌리기는 반드시 필요하다. }
      D2D.SetFont(Font.Name, Font.Size);
      LFontSet := False;
    end;

    var LColor := LItem.TextColor;
    if LColor = clNone then
    begin
      LColor := LTextColor;
    end;

    { 주의: 글자도 자식 컨트롤과 <b>같은 여백</b>에서 시작한다 — 한쪽만 들여쓰면 라벨 칸과
      입력 칸의 글자 왼쪽이 어긋나 보인다.
      주의: DrawTextRect 의 패딩은 <b>좌우 양쪽</b>에 먹으므로 사각형을 좁히지 않고 그대로 넘긴다. }
    var LPad := MulDiv(FCellPadding, CurrentPPI, 96) + 2;

    var LUnitW := 0;
    if (LItem.CellKind = gckValue) and (LItem.Col >= 0) and (LItem.Col <= High(LGutters)) then
    begin
      LUnitW := LGutters[LItem.Col];
    end;

    { 주의: 단위가 차지할 자리 = 단위 폭 + 숫자와의 간격 + <b>오른쪽 여백</b>.
      여백을 빼먹으면 단위 사각형이 그만큼 좁아져 '…' 로 잘린다('mg/dL' 이
      'mg/...' 로 나왔다). 자리를 재는 쪽과 그리는 쪽이 같은 셈을 해야 한다. }
    var LGutter := 0;
    if LUnitW > 0 then
    begin
      LGutter := LUnitW + LGap + LPad;
    end;

    if LGutter = 0 then
    begin
      D2D.DrawTextRect(LRect, LItem.Caption, LItem.Alignment, LColor, 1.0, LPad);

      Continue;
    end;

    { 수치는 단위 자리를 뺀 폭에서 오른쪽 정렬 — 단위가 길든 짧든 숫자 끝이 같은 x 에 온다. }
    var LNumRect := LRect;
    LNumRect.Right := LRect.Right - LGutter;
    D2D.DrawTextRect(LNumRect, LItem.Caption, taRightJustify, LColor, 1.0, LPad);

    { 단위는 그 자리에서 왼쪽 정렬 — 패딩을 0 으로 두어야 숫자와의 간격이 LGap 그대로다. }
    var LUnitRect := Rect(LRect.Right - LPad - LUnitW, LRect.Top,
      LRect.Right - LPad, LRect.Bottom);
    D2D.DrawTextRect(LUnitRect, LItem.Units, taLeftJustify, LColor, 1.0, 0);
  end;
end;

function TCustomGridPanel.CellRect(ACol, ARow: Integer): TRect;
begin
  Result := CellRect(ACol, ARow, 1, 1);
end;

function TCustomGridPanel.CellRect(ACol, ARow, AColSpan, ARowSpan: Integer): TRect;
begin
  Result := TRect.Empty;

  var LColWidths := CalcBandSizes(FColumnCollection, ClientWidth - Padding.Left - Padding.Right);
  var LRowHeights := CalcBandSizes(FRowCollection, ClientHeight - Padding.Top - Padding.Bottom);

  if (ACol < 0) or (ACol > High(LColWidths)) or (ARow < 0) or (ARow > High(LRowHeights)) then
  begin
    Exit;
  end;

  { AlignControls 와 같은 누적 방식 — 반올림 오차까지 같아야 안내선이 자리와 맞는다. }
  var LX := Padding.Left;
  for var C := 0 to ACol - 1 do
  begin
    Inc(LX, LColWidths[C]);
  end;

  var LY := Padding.Top;
  for var R := 0 to ARow - 1 do
  begin
    Inc(LY, LRowHeights[R]);
  end;

  var LColEnd := Min(ACol + Max(1, AColSpan), Length(LColWidths));
  var LRowEnd := Min(ARow + Max(1, ARowSpan), Length(LRowHeights));

  var LW := 0;
  for var C := ACol to LColEnd - 1 do
  begin
    Inc(LW, LColWidths[C]);
  end;

  var LH := 0;
  for var R := ARow to LRowEnd - 1 do
  begin
    Inc(LH, LRowHeights[R]);
  end;

  Result := Rect(LX, LY, LX + LW, LY + LH);
end;

{ ARect 안쪽으로 여백만큼 — 여백이 아무리 커도(음수여도) ARect 를 벗어나지 않는다. }
function InsetWithin(const ARect: TRect; AMargins: TMargins; APPI: Integer): TRect;
begin
  Result.Left := EnsureRange(ARect.Left + MulDiv(AMargins.Left, APPI, 96), ARect.Left, Max(ARect.Left, ARect.Right));
  Result.Top := EnsureRange(ARect.Top + MulDiv(AMargins.Top, APPI, 96), ARect.Top, Max(ARect.Top, ARect.Bottom));
  Result.Right := EnsureRange(ARect.Right - MulDiv(AMargins.Right, APPI, 96), Result.Left, Max(Result.Left, ARect.Right));
  Result.Bottom := EnsureRange(ARect.Bottom - MulDiv(AMargins.Bottom, APPI, 96), Result.Top, Max(Result.Top, ARect.Bottom));
end;

procedure TCustomGridPanel.AlignControls(AControl: TControl; var ARect: TRect);
begin
  { 바탕 배치가 먼저다 — 그것이 앵커대로 늘린 자식도 뒤에서 제 칸으로 돌아온다. }
  inherited;

  if FPlacing or (csDestroying in ComponentState) then
  begin
    Exit;
  end;

  FPlacing := True;
  try
    PlaceChildren;
  finally
    FPlacing := False;
  end;
end;

procedure TCustomGridPanel.LayoutChildren;
begin
  if not FPlacing then
  begin
    inherited;
  end;
end;

procedure TCustomGridPanel.ChildBoundsChanged(AChild: Vcl.Base.Controls.TControl);
begin
  inherited;

  if FPlacing or (csDestroying in ComponentState) or not (AChild is TControl) then
  begin
    Exit;
  end;

  { 디자이너가 끄는 동안은 따라가게 둔다 — 놓으면 DesignPlaceChild 가 칸에 넣는다. }
  FOwnSizes.AddOrSetValue(TControl(AChild), TSize.Create(TControl(AChild).Width, TControl(AChild).Height));
  if (csDesigning in ComponentState) or (csLoading in ComponentState) or (AChild.Align <> alNone) then
  begin
    Exit;
  end;

  Realign;
end;

procedure TCustomGridPanel.PlaceChildren;
var
  LColWidths: TArray<Integer>;
  LRowHeights: TArray<Integer>;
  LCtrlIdx: Integer;
begin
  if csDesigning in ComponentState then
  begin
    ResolvePlacements;
  end;

  LColWidths  := CalcBandSizes(FColumnCollection, ClientWidth  - Padding.Left - Padding.Right);
  LRowHeights := CalcBandSizes(FRowCollection,    ClientHeight - Padding.Top  - Padding.Bottom);

  var LNCols := Length(LColWidths);
  var LNRows := Length(LRowHeights);

  if (LNCols = 0) or (LNRows = 0) then
  begin
    Exit;
  end;

  { 칸 시작 좌표를 미리 누적해 둔다 — 병합 칸의 크기는 걸친 밴드들의 합이라 인덱스로
    바로 꺼낼 수 있어야 한다. }
  var LColX: TArray<Integer>;
  SetLength(LColX, LNCols + 1);
  LColX[0] := Padding.Left;
  for var C := 0 to LNCols - 1 do
  begin
    LColX[C + 1] := LColX[C] + LColWidths[C];
  end;

  var LRowY: TArray<Integer>;
  SetLength(LRowY, LNRows + 1);
  LRowY[0] := Padding.Top;
  for var R := 0 to LNRows - 1 do
  begin
    LRowY[R + 1] := LRowY[R] + LRowHeights[R];
  end;

  { 점유 표 — 병합 칸이 차지한 자리를 뒤따르는 자식이 다시 쓰지 않도록 한다. }
  var LTaken: TArray<Boolean>;
  SetLength(LTaken, LNCols * LNRows);

  { 소유 맵 — 어느 칸이 어느 덩어리에 속하는지. 병합 안쪽 선을 지우려면 이 정보가 필요한데,
    주의: <b>흘려 넣은 자식의 자리는 여기서만 알 수 있다</b>(그리기 쪽에서 다시 계산할 수 없다).
    그래서 배치가 돌 때 기록해 두고 PaintGridLines 가 그것을 읽는다. }
  FOwnerCols := LNCols;
  FOwnerRows := LNRows;
  SetLength(FCellOwner, LNCols * LNRows);
  for var I := 0 to High(FCellOwner) do
  begin
    FCellOwner[I] := -1;
  end;

  var LOwnerId := 0;
  { 경계선은 칸의 왼쪽·위 한 픽셀(마지막 칸은 오른쪽·아래도)에 그린다 — 칸을 채운 컨트롤이 그것을 가리지 않게 한다. }
  var LLine := Ord(FGridLines);

  { 주의: <b>글자만 있는 칸도 자리를 차지한다.</b> 라벨로 쓰는 칸을 비어 있다고 보면,
    칸을 지정하지 않은 자식이 흘러들어 <b>글자 위에 겹쳐</b> 놓인다 — 화면에서는
    "라벨이 사라졌다" 로 보이고 원인을 배치에서 찾기 어렵다. }
  for var I := 0 to FControlCollection.Count - 1 do
  begin
    var LCell := FControlCollection[I];
    { 글자가 없어도 합쳐 둔 칸은 한 덩어리다 — 안쪽에 선도, 흘러드는 자식도 없다. }
    if Assigned(LCell.Control) or
      (LCell.Caption = '') and (LCell.ColSpan = 1) and (LCell.RowSpan = 1) then
    begin
      Continue;
    end;

    if (LCell.Col < 0) or (LCell.Row < 0) then
    begin
      Continue;
    end;

    var LCellColEnd := Min(LCell.Col + LCell.ColSpan, LNCols);
    var LCellRowEnd := Min(LCell.Row + LCell.RowSpan, LNRows);
    Inc(LOwnerId);
    for var R := LCell.Row to LCellRowEnd - 1 do
    begin
      for var C := LCell.Col to LCellColEnd - 1 do
      begin
        if (R >= 0) and (R < LNRows) and (C >= 0) and (C < LNCols) then
        begin
          LTaken[R * LNCols + C] := True;
          FCellOwner[R * LNCols + C] := LOwnerId;
        end;
      end;
    end;
  end;

  { 배치를 두 번 돈다: ① 칸을 지정한 자식 먼저(자리 예약) ② 나머지를 빈 칸에 흘려보낸다.
    순서를 바꾸면 흐르는 자식이 고정 자식의 자리를 먼저 먹는다. }
  for var LPass := 0 to 1 do
  begin
    LCtrlIdx := 0;
    var LScanCell := 0;

    while LCtrlIdx < ControlCount do
    begin
      var LCtrl := Controls[LCtrlIdx];
      Inc(LCtrlIdx);

      if not LCtrl.Visible then
      begin
        Continue;
      end;

      var LPlace := PlacementOf(LCtrl);
      var LFixed := (LPlace.Col >= 0) and (LPlace.Row >= 0);

      { 칸을 정한 자식은 Align 이 있어도 제 칸이다. 칸이 없는 정렬 자식은 판 전체에 대한 것이라 두고 간다. }
      if not LFixed and (LCtrl.Align <> alNone) then
      begin
        Continue;
      end;

      if LFixed <> (LPass = 0) then
      begin
        Continue;
      end;

      var LCol := LPlace.Col;
      var LRow := LPlace.Row;

      if not LFixed then
      begin
        { 빈 칸을 앞에서부터 찾는다. 병합 폭이 남은 열보다 크면 그 줄에서는 건너뛴다. }
        LCol := -1;
        while LScanCell < LNCols * LNRows do
        begin
          var LTryCol := LScanCell mod LNCols;
          var LTryRow := LScanCell div LNCols;
          Inc(LScanCell);

          if LTaken[LTryRow * LNCols + LTryCol] then
          begin
            Continue;
          end;

          if LTryCol + LPlace.ColSpan > LNCols then
          begin
            Continue;
          end;

          LCol := LTryCol;
          LRow := LTryRow;
          Break;
        end;

        if LCol < 0 then
        begin
          Continue;   { 남은 칸이 없다 — 이 자식은 배치하지 않는다 }
        end;
      end;

      if (LCol >= LNCols) or (LRow >= LNRows) then
      begin
        Continue;
      end;

      var LColEnd := Min(LCol + LPlace.ColSpan, LNCols);
      var LRowEnd := Min(LRow + LPlace.RowSpan, LNRows);

      Inc(LOwnerId);
      for var R := LRow to LRowEnd - 1 do
      begin
        for var C := LCol to LColEnd - 1 do
        begin
          LTaken[R * LNCols + C] := True;
          FCellOwner[R * LNCols + C] := LOwnerId;
        end;
      end;

      var LCellRect := Rect(LColX[LCol] + LLine, LRowY[LRow] + LLine,
        LColX[LColEnd] - LLine * Ord(LColEnd = LNCols), LRowY[LRowEnd] - LLine * Ord(LRowEnd = LNRows));

      var LAlign := gcaFill;
      var LOwnItem := FControlCollection.FindByControl(LCtrl);
      if Assigned(LOwnItem) then
      begin
        LAlign := LOwnItem.ControlAlign;
        LCellRect := InsetWithin(LCellRect, LOwnItem.Margins, CurrentPPI);
      end;

      if (LCtrl is TCustomWinControl) and TCustomWinControl(LCtrl).AlignWithMargins then
      begin
        LCellRect := InsetWithin(LCellRect, TCustomWinControl(LCtrl).Margins, CurrentPPI);
      end;

      { 주의: <b>채우지 않는 자리에서는 자식의 크기를 그대로 둔다</b> — 단추가 칸 높이만큼
        늘어나면 표가 아니라 덩어리로 보인다. 칸보다 크면 칸에 맞춰 줄이기만 한다. }
      var LOwnSize: TSize;
      if not FOwnSizes.TryGetValue(LCtrl, LOwnSize) then
      begin
        LOwnSize := TSize.Create(LCtrl.Width, LCtrl.Height);
        FOwnSizes.Add(LCtrl, LOwnSize);
      end;

      var LW := Min(LOwnSize.cx, LCellRect.Width);
      var LH := Min(LOwnSize.cy, LCellRect.Height);

      case LAlign of
        gcaFill:
          LCtrl.SetBounds(LCellRect.Left, LCellRect.Top,
            Max(0, LCellRect.Width), Max(0, LCellRect.Height));

        gcaFillWidth:
          LCtrl.SetBounds(LCellRect.Left,
            LCellRect.Top + (LCellRect.Height - LH) div 2,
            Max(0, LCellRect.Width), LH);

        gcaLeft:
          LCtrl.SetBounds(LCellRect.Left,
            LCellRect.Top + (LCellRect.Height - LH) div 2, LW, LH);

        gcaCenter:
          LCtrl.SetBounds(LCellRect.Left + (LCellRect.Width - LW) div 2,
            LCellRect.Top + (LCellRect.Height - LH) div 2, LW, LH);

        gcaRight:
          LCtrl.SetBounds(LCellRect.Right - LW,
            LCellRect.Top + (LCellRect.Height - LH) div 2, LW, LH);
      end;

      { 주의: 칸 경계선 안에 컨트롤 테두리가 또 있으면 선이 두 겹으로 보인다.
        디자인타임에는 건드리지 않는다 — 자식 프로퍼티를 바꾸면 .dfm 에 저장돼
        나중에 이 옵션을 꺼도 테두리가 돌아오지 않는다. }
      if FFlatCellControls and not (csDesigning in ComponentState) and
         (LCtrl is TBorderedControl) then
      begin
        TBorderedControl(LCtrl).Border.Visible := False;
      end;
    end;
  end;
end;

procedure TCustomGridPanel.DesignPlaceChild(AChild: Vcl.Base.Controls.TControl; AX, AY: Integer);
begin
  if not (AChild is TControl) or (AChild.Parent <> Self) then
  begin
    Exit;
  end;

  var LCol, LRow: Integer;
  if (AX < 0) or (AY < 0) or not DesignCellAt(AX, AY, LCol, LRow) then
  begin
    Realign;
    Exit;
  end;

  ResolvePlacements;
  FControlCollection.BeginUpdate;
  try
    var LItem := FControlCollection.FindByControl(TControl(AChild));
    if LItem = nil then
    begin
      LItem := FControlCollection.Add;
      LItem.Control := TControl(AChild);
    end;

    var LTarget := CellItemAt(LCol, LRow);
    if (LTarget = nil) and LItem.HasCell then
    begin
      { 떠나는 칸에 남길 것이 있다: 컨트롤만 새 칸으로 간다 }
      LTarget := FControlCollection.Add;
      LTarget.Col := LCol;
      LTarget.Row := LRow;
    end;

    if LTarget = nil then
    begin
      LItem.Col := LCol;
      LItem.Row := LRow;
    end
    else
    if LTarget <> LItem then
    begin
      var LMoved := FControlCollection.Add;
      try
        LMoved.TakeControl(LItem);
        if LTarget.HasControl then
        begin
          { 그 칸의 컨트롤과 자리를 바꾼다 }
          LItem.TakeControl(LTarget);
        end
        else
        if LItem.HasCell then
        begin
          LItem.ReleaseControl;
        end
        else
        begin
          LItem.Free;
        end;

        LTarget.TakeControl(LMoved);
      finally
        LMoved.Free;
      end;
    end;
  finally
    FControlCollection.EndUpdate;
  end;
end;

function TCustomGridPanel.DesignCellAt(AX, AY: Integer; out ACol, ARow: Integer): Boolean;
begin
  ACol := -1;
  ARow := -1;
  for var C := 0 to FColumnCollection.Count - 1 do
  begin
    for var R := 0 to FRowCollection.Count - 1 do
    begin
      if PtInRect(CellRect(C, R), Point(AX, AY)) then
      begin
        ACol := C;
        ARow := R;
        Exit(True);
      end;
    end;
  end;

  Result := False;
end;

function TCustomGridPanel.DesignItemAt(AX, AY: Integer): TPersistent;
begin
  Result := nil;
  for var I := 0 to FControlCollection.Count - 1 do
  begin
    var LCell := FControlCollection[I];
    if Assigned(LCell.Control) or (LCell.Col < 0) or (LCell.Row < 0) then
    begin
      Continue;
    end;

    if PtInRect(CellRect(LCell.Col, LCell.Row, LCell.ColSpan, LCell.RowSpan), Point(AX, AY)) then
    begin
      Exit(LCell);
    end;
  end;
end;

procedure TCustomGridPanel.DesignDropItem(AItem: TPersistent; AX, AY: Integer);
begin
  if not (AItem is TGridPlacementItem) then
  begin
    Exit;
  end;

  var LItem := TGridPlacementItem(AItem);
  var LCol, LRow: Integer;
  if not DesignCellAt(AX, AY, LCol, LRow) or ((LCol = LItem.Col) and (LRow = LItem.Row)) then
  begin
    Exit;
  end;

  for var I := 0 to FControlCollection.Count - 1 do
  begin
    var LOther := FControlCollection[I];
    if (LOther <> LItem) and (LOther.Col = LCol) and (LOther.Row = LRow) then
    begin
      LOther.FCol := LItem.Col;
      LOther.FRow := LItem.Row;
    end;
  end;

  LItem.FCol := LCol;
  LItem.FRow := LRow;
  Realign;
  Invalidate;
  DesignModified(Self);
  DesignSelect(Self, LItem);
end;

procedure TCustomGridPanel.SetColumnCollection(AValue: TGridBands);
begin
  FColumnCollection.Assign(AValue);
end;

procedure TCustomGridPanel.SetRowCollection(AValue: TGridBands);
begin
  FRowCollection.Assign(AValue);
end;

{$ENDREGION}

initialization
  { 폼 파일에서 클래스 이름으로 찾도록(GetClass) 등록한다 - Vcl.Labels 의 주석 참고. }
  RegisterClasses([TGridPanel]);
  GridPanelTexts[0].Res := @SCellEditClassUnknown; GridPanelTexts[0].Name := 'SCellEditClassUnknown';
  RegisterLangStrings('Vcl.GridPanel', GridPanelTexts);

finalization
  UnregisterLangStrings(GridPanelTexts);

end.
