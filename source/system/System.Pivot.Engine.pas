/// <summary>
///   Pivot engine: in-memory cube and axis layout.
/// </summary>
/// <remarks>
///   4 premises of the data structure:
///   1) A leaf cell = a (row leaf, column leaf) combination. One source row belongs to exactly one leaf cell.
///   2) Slots are stored sparsely: allocated only on first touch. This prevents memory blowup from combinatorial
///      explosion.
///   3) Accumulators are typed parallel arrays per measure. No Variant cells.
///      Accumulated as Currency if the measure field is pfkCurrency, otherwise as Double.
///   4) Each row leaf has its own slot list. Cell aggregation sweeps the set of row leaves and filters by a column
///      mask: it does not sweep all slots.
///
///   Implementation note: the accumulator (TMeasureStore) and slot reference (TSlotRef) are nested private types of
///   TPivotEngine (the private type section of the class declaration). Delphi does not allow a forward declaration
///   (TFoo = class;) in the interface section to be completed in the implementation section (a forward class can be
///   completed only within the declaring section), so to split them into separate top-level types while keeping the
///   requirement "do not leave the engine", nested private types are the only way. With this, external units cannot
///   even refer to the type names (true encapsulation), so exposing the array fields as they are does not conflict
///   with the "access through properties" rule.
///
///   The axis tree (TPivotAxisNode), on the other hand, must be read by the view, so it is a top-level public type of
///   the unit. The root is always an invisible container with Level = -1 and is not flattened: lines produced as
///   RowLine/ColLine are only leaf nodes, collapsed nodes, subtotals and grand totals (an intermediate group node
///   shown with expanded children does not itself become a line; instead Span tells the number of leaf lines below,
///   used for header merging).
/// </remarks>
unit System.Pivot.Engine;

interface

{$REGION 'uses'}
uses
  System.Classes,
  System.Generics.Collections,
  System.Pivot.Types;
{$ENDREGION}

resourcestring
  /// <summary>Caption for a NULL (or empty) axis value. To have it translated, read it with <c>SRes(@SPivotBlankCaption)</c>.</summary>
  SPivotBlankCaption = '(비어 있음)';

const
  /// <summary>Largest number of sample values ProfileField collects.</summary>
  PIVOT_PROFILE_SAMPLE_LIMIT = 8;

type
  /// <summary>One node of the axis tree. Subtotals and grand totals are proper nodes too.</summary>
  TPivotAxisNode = class
  private
    FCaption: string;
    FChildren: TObjectList<TPivotAxisNode>;
    FExpanded: Boolean;
    FIsGrandTotal: Boolean;
    FIsTotal: Boolean;
    FLeaves: TArray<Integer>;
    FLevel: Integer;
    FMeasureIndex: Integer;
    FParent: TPivotAxisNode;
    FSpan: Integer;
  public
    /// <summary>Creates an empty node. Expanded defaults to True (all expanded), MeasureIndex to -1 (not a measure level).</summary>
    constructor Create;
    /// <summary>Frees the child node list recursively.</summary>
    destructor Destroy; override;
    /// <summary>Display caption. SPivotBlankCaption if the axis value is NULL.</summary>
    property Caption: string read FCaption write FCaption;
    /// <summary>Child node list. Keeps grouped (first appearance) order; owned and freed by this node.</summary>
    property Children: TObjectList<TPivotAxisNode> read FChildren;
    /// <summary>Whether expanded. If False, the children are left out of flattening and this node becomes one line.</summary>
    property Expanded: Boolean read FExpanded write FExpanded;
    /// <summary>Whether it is the grand total node of the whole axis.</summary>
    property IsGrandTotal: Boolean read FIsGrandTotal write FIsGrandTotal;
    /// <summary>Whether it is a subtotal or grand total node.</summary>
    property IsTotal: Boolean read FIsTotal write FIsTotal;
    /// <summary>Leaf indexes this node includes. The aggregation range.</summary>
    property Leaves: TArray<Integer> read FLeaves write FLeaves;
    /// <summary>Field level on the axis (from 0). A subtotal node has the same level value as its siblings.</summary>
    property Level: Integer read FLevel write FLevel;
    /// <summary>Measure index if a measure level node, otherwise -1.</summary>
    property MeasureIndex: Integer read FMeasureIndex write FMeasureIndex;
    /// <summary>Parent node. The parent of a top node is the internal root (Level = -1), which is not flattened.</summary>
    property Parent: TPivotAxisNode read FParent write FParent;
    /// <summary>Number of visible leaf lines below. The header merge width. Valid only after RebuildLayout.</summary>
    property Span: Integer read FSpan write FSpan;
  end;

  /// <summary>One flattened axis line. Corresponds to one row or column actually drawn in the grid.</summary>
  TPivotAxisLine = record
    /// <summary>Axis node this line points to.</summary>
    Node: TPivotAxisNode;
    /// <summary>Depth in the tree (same as Node.Level). Used for display such as indentation.</summary>
    Depth: Integer;
  end;

  /// <summary>
  ///   Reports progress of the source traversal of RebuildCube. Called in 1% steps.
  ///   Setting ACancel to True stops the traversal there and returns the cube to empty
  ///   (no exception: user cancellation is not an error).
  /// </summary>
  /// <param name="ASender">The TPivotEngine raising the event</param>
  /// <param name="APercent">Progress (0~100)</param>
  /// <param name="ACancel">Set to True to cancel the rebuild</param>
  TPivotProgressEvent = procedure(ASender: TObject; APercent: Integer; var ACancel: Boolean) of object;

  /// <summary>
  ///   Pivot engine. Traverses the source once to build a sparse cube (RebuildCube) and re-aggregates for any set of
  ///   row leaves and column mask (Aggregate). On top of it, builds the axis trees and flattens them into lines to draw
  ///   (RebuildLayout).
  /// </summary>
  TPivotEngine = class(TPersistent)
  private type
    /// <summary>Accumulator of one measure. Uses only one of Currency, Variant (decimal), Double, by value kind.</summary>
    TMeasureStore = class
    private
      FKind: TPivotFieldKind;
    public
      /// <summary>Contribution count per slot (number of non-null values). 0 means the slot has no value yet.</summary>
      Counts: TArray<Integer>;
      /// <summary>Sum per slot: Double family.</summary>
      SumF: TArray<Double>;
      /// <summary>Minimum per slot: Double family.</summary>
      MinF: TArray<Double>;
      /// <summary>Maximum per slot: Double family.</summary>
      MaxF: TArray<Double>;
      /// <summary>Per slot, count of integer values and their sum, min and max: Double family. If all values are integers, these are exact to the last digit.</summary>
      WholeCounts: TArray<Integer>;
      SumI: TArray<Int64>;
      MinI: TArray<Int64>;
      MaxI: TArray<Int64>;
      /// <summary>Sum per slot: Currency family.</summary>
      SumC: TArray<Currency>;
      /// <summary>Minimum per slot: Currency family.</summary>
      MinC: TArray<Currency>;
      /// <summary>Maximum per slot: Currency family.</summary>
      MaxC: TArray<Currency>;
      /// <summary>Sum per slot: decimal family. Computation between decimal Variants is exact.</summary>
      SumD: TArray<Variant>;
      /// <summary>Minimum per slot: decimal family.</summary>
      MinD: TArray<Variant>;
      /// <summary>Maximum per slot: decimal family.</summary>
      MaxD: TArray<Variant>;
      /// <summary>Per slot, count of values read as numbers: sum, average, min and max are based on this.</summary>
      NumCounts: TArray<Integer>;
      /// <summary>Takes the measure value kind and creates an empty accumulator.</summary>
      /// <param name="AKind">Value kind of the measure field. pfkCurrency accumulates in the Currency family, pfkDecimal
      ///   in the Variant family, others in the Double family</param>
      constructor Create(AKind: TPivotFieldKind);
      /// <summary>Accumulates one value into a slot. NULL must be filtered out before the call.</summary>
      /// <param name="ASlot">Target slot index</param>
      /// <param name="AValue">Value to accumulate (must be non-null)</param>
      procedure Accumulate(ASlot: Integer; const AValue: Variant);
      /// <summary>Grows the arrays to the slot count. New slots are filled with 0.</summary>
      /// <param name="ACount">Total number of slots to grow to</param>
      procedure Grow(ACount: Integer);
      /// <summary>Whether this measure accumulates as Currency.</summary>
      /// <returns>True for the Currency family, False for the Double family</returns>
      function  IsCurrency: Boolean;
      /// <summary>Whether this measure accumulates as decimal Variant.</summary>
      function  IsDecimal: Boolean;
    end;

    /// <summary>A (column leaf, slot) pair belonging to one row leaf.</summary>
    TSlotRef = record
      /// <summary>Column leaf index this slot belongs to.</summary>
      ColLeaf: Integer;
      /// <summary>Slot index in the measure accumulators' parallel arrays.</summary>
      Slot: Integer;
    end;

    /// <summary>
    ///   One report filter pre-resolved for use during a cube rebuild. The source field index is found only once, and
    ///   the per-caption verdict is kept in <c>Memo</c> so the list search is not repeated for the same caption.
    /// </summary>
    TReportFilter = record
      /// <summary>Source field index.</summary>
      FieldIndex: Integer;
      /// <summary>Allowed value list (the field's FilterValues, not owned).</summary>
      Values: TStringList;
      /// <summary>Caption → allowed. Freed when the rebuild ends.</summary>
      Memo: TDictionary<string, Boolean>;
    end;

    /// <summary>
    ///   Item for Top N sorting. If the aggregate is Null, HasValue is False so it sorts last and counts as 0 in
    ///   percent/sum accumulation.
    /// </summary>
    TTopEntry = record
      /// <summary>Original index within the list to filter (sibling nodes).</summary>
      Index: Integer;
      /// <summary>Aggregate value. 0 if HasValue is False.</summary>
      Value: Double;
      /// <summary>Aggregate value as is. Sorting uses this.</summary>
      Raw: Variant;
      /// <summary>Whether the aggregate was not Null.</summary>
      HasValue: Boolean;
    end;
  private
    FCellCache: TDictionary<Int64, Variant>;
    FCollapsedColPaths: TStringList;
    FCollapsedRowPaths: TStringList;
    { Paths of nodes the user expanded: remembers what was expanded when the default is collapsed
      (DefaultExpanded = False). }
    FExpandedColPaths: TStringList;
    FExpandedRowPaths: TStringList;
    FColLeafCount: Integer;
    FColLeafMap: TDictionary<string, Integer>;
    FColLeafValues: TArray<TArray<Variant>>;
    FColLines: TArray<TPivotAxisLine>;
    FColMasks: TArray<TArray<Boolean>>;
    FColRoot: TPivotAxisNode;
    FColTotalCache: TDictionary<Int64, Variant>;
    FDefaultExpanded: Boolean;
    FDrillThroughEnabled: Boolean;
    FFieldProfiles: TDictionary<Integer, TPivotFieldProfile>;
    FFields: TPivotFields;
    FGrandTotalCache: TDictionary<Int64, Variant>;
    FInRebuild: Boolean;
    FMaxAxisItems: Integer;
    FMeasureFields: TArray<TPivotField>;
    { Row and column fields at cube build time: used to tell whether the field configuration changed since
  (CubeMatchesFields). }
    FCubeRowFields: TArray<TPivotField>;
    FCubeColFields: TArray<TPivotField>;
    FCubeBuilt: Boolean;
    FDestroying: Boolean;
    FPendingCube: Boolean;
    FPendingLayout: Boolean;
    FProfileDistinctLimit: Integer;
    FProfileRowLimit: Integer;
    FRebuildCubeCount: Integer;
    FRowLeafCount: Integer;
    FRowLeafMap: TDictionary<string, Integer>;
    FRowLeafSlots: TObjectList<TList<TSlotRef>>;
    FRowLeafValues: TArray<TArray<Variant>>;
    FRowLines: TArray<TPivotAxisLine>;
    FRowRoot: TPivotAxisNode;
    FRowTotalCache: TDictionary<Int64, Variant>;
    FShowAsCache: TDictionary<Int64, Variant>;
    FSlotCount: Integer;
    FSlotMap: TDictionary<UInt64, Integer>;
    FSlotRows: TObjectList<TList<Integer>>;
    FSource: IPivotDataSource;
    FStores: TObjectList<TMeasureStore>;
    FSuppressChanged: Boolean;
    FUpdateCount: Integer;

    FOnChanged: TNotifyEvent;
    FOnProgress: TPivotProgressEvent;
    /// <summary>
    ///   After rebuilding the axis trees (RebuildLayout), restores each node's Expanded from the collapsed list. Nodes
    ///   not in the list follow DefaultExpanded.
    /// </summary>
    /// <param name="ANode">Node to recurse on (applied from children first)</param>
    /// <param name="ACollapsedPaths">List of collapsed node paths of this axis</param>
    procedure ApplyCollapsedState(ANode: TPivotAxisNode; ACollapsedPaths, AExpandedPaths: TStringList);
    function  CubeMatchesFields: Boolean;
    procedure FieldRemoving(ASender: TObject);
    /// <summary>Label filter: removes child nodes whose Caption fails the condition. Does nothing if Enabled=False.</summary>
    /// <param name="AChildren">Sibling node list (filtered, removed in place)</param>
    /// <param name="AFilter">Label filter settings of the field</param>
    procedure ApplyLabelFilter(AChildren: TObjectList<TPivotAxisNode>; AFilter: TPivotLabelFilter);
    /// <summary>
    ///   Top N filter: orders by aggregate and keeps only the top or bottom N (or by percent or sum accumulation),
    ///   removing the other sibling nodes. Does nothing if Kind=ptkNone or Measure is out of range.
    /// </summary>
    /// <param name="AChildren">Sibling node list (filtered, removed in place)</param>
    /// <param name="AFilter">Top N filter settings of the field</param>
    /// <param name="AIsRowAxis">True for the row axis, False for columns: decides what fills the opposite axis in
    /// aggregation</param>
    procedure ApplyTopFilter(AChildren: TObjectList<TPivotAxisNode>; AFilter: TPivotTopFilter; AIsRowAxis: Boolean);
    /// <summary>Value filter: removes those whose aggregate fails. Does nothing if Enabled=False or Measure is out of range.</summary>
    /// <param name="AChildren">Sibling node list (filtered, removed in place)</param>
    /// <param name="AFilter">Value filter settings of the field</param>
    /// <param name="AIsRowAxis">True for the row axis, False for columns: decides what fills the opposite axis in
    /// aggregation</param>
    procedure ApplyValueFilter(AChildren: TObjectList<TPivotAxisNode>; AFilter: TPivotValueFilter; AIsRowAxis: Boolean);
    /// <summary>Attaches per-measure child nodes to each leaf node of the column tree (only when MeasureCount > 1).</summary>
    /// <param name="ANode">Node to recurse on. Without children, the measure level is attached below it</param>
    procedure AttachMeasureLevel(ANode: TPivotAxisNode);
    /// <summary>
    ///   Gets the measure value of one axis node. It is the criterion for value filter and Top N, computed by Aggregate
    ///   with the node's Leaves and the whole opposite axis (before filtering).
    /// </summary>
    /// <param name="ANode">Axis node to get the value of</param>
    /// <param name="AMeasure">Measure index</param>
    /// <param name="AIsRowAxis">True if ANode is a row axis node, False if a column axis node</param>
    /// <returns>Aggregate. Null if nothing contributed</returns>
    function  AxisNodeMeasureValue(ANode: TPivotAxisNode; AMeasure: Integer; AIsRowAxis: Boolean): Variant;
    /// <summary>
    ///   Groups ALeaves by the value of AFields[AParent.Level + 1] into AParent's children and recurses to fill the
    ///   next levels. With 2 or more children it also inserts a subtotal node according to the TotalPosition of the
    ///   field that made AParent.
    /// </summary>
    /// <param name="AParent">Node whose children are filled. Leaves is filled in this call too</param>
    /// <param name="AFields">Fields placed on the axis (in level order)</param>
    /// <param name="ALeafValues">Field value arrays per leaf index (in AFields order)</param>
    /// <param name="ALeaves">Leaf index list in AParent's range</param>
    /// <param name="AIsRowAxis">True for rows, False for columns: used to decide the opposite axis of value/Top N
    /// filters</param>
    procedure BuildAxisChildren(AParent: TPivotAxisNode; const AFields: TArray<TPivotField>;
      const ALeafValues: TArray<TArray<Variant>>; const ALeaves: TArray<Integer>; AIsRowAxis: Boolean);
    /// <summary>
    ///   Builds the whole tree of one axis (row or column). With no fields, only one node holding all leaves is made
    ///   (it is already the total, so no grand total node). With fields, a grand total node is added at root level
    ///   according to the first field's TotalPosition. If label, value and Top N filters remove all siblings so no
    ///   child remains, no grand total is made either.
    /// </summary>
    /// <param name="ARoot">Internal root of the axis (Level = -1, not flattened)</param>
    /// <param name="AFields">Fields placed on the axis (in level order)</param>
    /// <param name="ALeafValues">Field value arrays per leaf index (in AFields order)</param>
    /// <param name="ALeafCount">Total number of leaves of this axis</param>
    /// <param name="AIsRowAxis">True for the row axis, False for columns</param>
    procedure BuildAxisTree(ARoot: TPivotAxisNode; const AFields: TArray<TPivotField>;
      const ALeafValues: TArray<TArray<Variant>>; ALeafCount: Integer; AIsRowAxis: Boolean);
    /// <summary>Turns one axis value into a display caption.</summary>
    /// <param name="AValue">Axis field value</param>
    /// <returns>SPivotBlankCaption for NULL/empty, otherwise VarToStr</returns>
    function  CaptionOfValue(const AValue: Variant): string;
    /// <summary>Empties all cube and layout data. Called when Source is replaced and at the start of RebuildCube.</summary>
    procedure ClearCube;
    /// <summary>Collects paths of all nodes with children. CollapseAll uses it to sweep the current tree.</summary>
    /// <param name="ANode">Node to recurse on</param>
    /// <param name="ACollapsedPaths">List to fill with paths</param>
    procedure CollectCollapsiblePaths(ANode: TPivotAxisNode; ACollapsedPaths: TStringList);
    /// <summary>
    ///   Total of the given column line: aggregated with all row leaves and that column line's mask (that column's total,
    ///   not the parent subtotal). Used as the denominator of psPercentOfColumnTotal. Cached in FColTotalCache by
    ///   (AColLine, AMeasure), so a wide row layout does not re-aggregate the same column total on every row.
    /// </summary>
    /// <param name="AColLine">Column line index</param>
    /// <param name="AMeasure">Measure index</param>
    /// <returns>Aggregate. Null if out of range</returns>
    function  ColTotalValue(AColLine, AMeasure: Integer): Variant;
    /// <summary>Divides numerator by denominator. Null, not 0, if the numerator is Null or the denominator Null or 0.</summary>
    /// <param name="ANumer">Numerator</param>
    /// <param name="ADenom">Denominator</param>
    /// <returns>ANumer / ADenom, Null if it cannot be computed</returns>
    function  DivideOrNull(const ANumer, ADenom: Variant): Variant;
    /// <summary>Finds the leaf index for the key in the given map, or creates a new one and returns it.</summary>
    function  EnsureLeaf(const AMap: TDictionary<string, Integer>; const AKey: string;
      var ACount: Integer): Integer;
    /// <summary>Flattens the axis tree in preorder into a line array.</summary>
    /// <param name="ARoot">Internal root of the axis. ARoot itself does not become a line; flattened from children</param>
    /// <param name="ALines">Array to fill with the result</param>
    procedure FlattenAxis(ARoot: TPivotAxisNode; var ALines: TArray<TPivotAxisLine>);
    /// <summary>
    ///   Flattens one node. A leaf or collapsed node becomes one line itself (Span := 1); otherwise the children are
    ///   expanded recursively and the number of leaf lines actually produced is put into Span.
    /// </summary>
    /// <param name="ANode">Node to flatten</param>
    /// <param name="AList">List accumulating lines</param>
    procedure FlattenNode(ANode: TPivotAxisNode; AList: TList<TPivotAxisLine>);
    function  GetColLeafCount: Integer;
    function  GetColLineCount: Integer;
    function  GetMeasureCount: Integer;
    function  GetRowLeafCount: Integer;
    function  GetRowLineCount: Integer;
    /// <summary>
    ///   Grand total of the whole axis: aggregated with all row leaves and the full column mask. Used as the denominator
    ///   of psPercentOfGrandTotal. Cached in FGrandTotalCache by AMeasure, so one value is not re-aggregated for every
    ///   cell.
    /// </summary>
    /// <param name="AMeasure">Measure index</param>
    /// <returns>Aggregate</returns>
    function  GrandTotalValue(AMeasure: Integer): Variant;
    /// <summary>Applies one label filter operator to a caption string. All comparisons are case-insensitive.</summary>
    /// <param name="ACaption">Display caption of the axis item</param>
    /// <param name="AFilter">Label filter settings</param>
    /// <returns>True if the condition passes</returns>
    function  LabelFilterPasses(const ACaption: string; AFilter: TPivotLabelFilter): Boolean;
    function  LeafKeyOf(const AValues: TArray<Variant>): string;
    /// <summary>
    ///   Applies the report filter (pvaFilter area) conditions to one source row. A field with empty FilterValues is
    ///   treated as allowing everything.
    /// </summary>
    /// <param name="ARow">Source row index</param>
    /// <param name="AFilters">Filters pre-resolved by PrepareReportFilters</param>
    /// <returns>True if all report filter fields pass</returns>
    function  PassesReportFilters(ARow: Integer; const AFilters: TArray<TReportFilter>): Boolean;
    /// <summary>Makes a node's path string: captions from level 0 to this node joined with #1.</summary>
    /// <param name="ANode">Node to make a path for</param>
    /// <returns>Path string used as key of the collapsed list. Empty string for the root (Level &lt; 0)</returns>
    function  PathOfNode(ANode: TPivotAxisNode): string;
    /// <summary>
    ///   Picks only report filter fields that have FilterValues and exist in the source, and prepares the source field
    ///   index and verdict memo. The caller frees the result's Memo with <c>ReleaseReportFilters</c>.
    /// </summary>
    /// <returns>List of filters to apply to each row</returns>
    function  PrepareReportFilters: TArray<TReportFilter>;
    /// <summary>
    ///   Computes psRank values. Orders the leaf row line values of the given column descending and ranks them from 1
    ///   (ties get the same rank and the next rank is skipped). Null for Null values and subtotal and grand total lines.
    ///   One call fills the ranks of all row lines of that column into FShowAsCache at once, preventing O(N^2) from
    ///   separate calls per row.
    /// </summary>
    /// <param name="ARowLine">Row line index</param>
    /// <param name="AColLine">Column line index</param>
    /// <returns>Rank starting at 1. Null if not a target</returns>
    function  RankAt(ARowLine, AColLine: Integer): Variant;
    /// <summary>
    ///   Recomputes a node's Leaves as the union of the surviving children. Must be called after label, value and Top N
    ///   filters removed children; otherwise grand totals and subtotals include hidden items. This update propagates to
    ///   the root as the BuildAxisChildren recursion returns.
    /// </summary>
    /// <param name="ANode">Node whose Leaves are recomputed (based on its Children at that time)</param>
    procedure RecomputeLeaves(ANode: TPivotAxisNode);
    /// <summary>Frees the memo dictionaries made by PrepareReportFilters.</summary>
    /// <param name="AFilters">Filter list to free</param>
    procedure ReleaseReportFilters(var AFilters: TArray<TReportFilter>);
    /// <summary>Finds each field's source field index. -1 for a field not in the source.</summary>
    /// <param name="AFields">Fields to find</param>
    /// <returns>Source indexes in the same order as AFields</returns>
    function  ResolveFieldIndexes(const AFields: TArray<TPivotField>): TArray<Integer>;
    /// <summary>
    ///   Total of the given row line: aggregated with that row line's Leaves and the full column mask (that row's total,
    ///   not the parent subtotal). Used as the denominator of psPercentOfRowTotal. Cached in FRowTotalCache by
    ///   (ARowLine, AMeasure), so drawing a row line with wide Leaves, such as a subtotal or grand total, across columns
    ///   does not repeat the same whole aggregation once per column.
    /// </summary>
    /// <param name="ARowLine">Row line index</param>
    /// <param name="AMeasure">Measure index</param>
    /// <returns>Aggregate. Null if out of range</returns>
    function  RowTotalValue(ARowLine, AMeasure: Integer): Variant;
    /// <summary>
    ///   Computes psRunningTotal values. Sweeps only the leaf row lines of the given column in axis order and
    ///   accumulates up to the current line. Subtotal and grand total lines are excluded and keep their raw value.
    ///   One call fills the running totals of all row lines of that column into FShowAsCache at once, preventing
    ///   O(N^2) from separate calls per row.
    /// </summary>
    /// <param name="ARowLine">Row line index</param>
    /// <param name="AColLine">Column line index</param>
    /// <returns>Running total (Currency if the measure is Currency, otherwise Double). Null if not a target</returns>
    function  RunningTotalAt(ARowLine, AColLine: Integer): Variant;
    /// <summary>Finds the toggle target node of the axis line, changes Expanded, updates the collapsed list and runs RebuildLayout.</summary>
    /// <param name="ALines">Flattened line array of the axis (FRowLines or FColLines)</param>
    /// <param name="ACollapsedPaths">Collapsed path list of the axis</param>
    /// <param name="ALine">Line index. Ignored if out of range</param>
    /// <param name="AExpanded">True expands, False collapses</param>
    procedure SetDrillThroughEnabled(const AValue: Boolean);
    procedure SetLineExpanded(const ALines: TArray<TPivotAxisLine>; ACollapsedPaths: TStringList;
      ALine: Integer; AExpanded: Boolean);
    procedure SetSource(const AValue: IPivotDataSource);
    function  SlotOf(ARowLeaf, AColLeaf: Integer): Integer;
    /// <summary>
    ///   Sorts sibling nodes (AChildren) according to AField.SortKind. pskNone keeps the appearance order.
    ///   pskLabelAsc/pskLabelDesc compare Caption case-insensitively; pskValueAsc/pskValueDesc compare the aggregate
    ///   based on AField.SortMeasure (sorting is ignored if SortMeasure is out of range). Items with a Null aggregate
    ///   always go last, ascending or descending. TList.Sort is not stable, so the original index is used as
    ///   tie-breaker to keep the order of ties from shifting between calls.
    /// </summary>
    /// <param name="AChildren">Sibling nodes to sort (must be before subtotals and grand totals are attached)</param>
    /// <param name="AField">Field of this level. Reads SortKind/SortMeasure</param>
    /// <param name="AIsRowAxis">True for the row axis, False for columns: used to decide the base axis of value
    /// sorting</param>
    procedure SortAxisChildren(AChildren: TObjectList<TPivotAxisNode>; AField: TPivotField; AIsRowAxis: Boolean);
    /// <summary>Finds the toggle target node. A node without children (leaf) goes up one level to its parent.</summary>
    /// <param name="ANode">Node the axis line points to</param>
    /// <returns>A node that can collapse and expand. nil if none (reaching the root or no children)</returns>
    function  ToggleTargetOf(ANode: TPivotAxisNode): TPivotAxisNode;
    /// <summary>Applies one value filter operator to an aggregate. Always False if the aggregate is Null.</summary>
    /// <param name="AValue">Node's aggregate (result of AxisNodeMeasureValue)</param>
    /// <param name="AFilter">Value filter settings</param>
    /// <returns>True if the condition passes</returns>
    function  ValueFilterPasses(const AValue: Variant; AFilter: TPivotValueFilter): Boolean;
    /// <summary>Takes the values of the given fields from one source row. Null if the index is negative.</summary>
    /// <param name="ARow">Source row index</param>
    /// <param name="AFieldIndexes">Source field indexes found beforehand with ResolveFieldIndexes</param>
    /// <returns>Values in field order</returns>
    function  ValuesOf(ARow: Integer; const AFieldIndexes: TArray<Integer>): TArray<Variant>;
  protected
    /// <summary>
    ///   Protected virtual dispatcher raising the OnChanged event. Called only once after RebuildCube/RebuildLayout
    ///   actually recomputed (including when a deferred request is released by EndUpdate). While EndUpdate runs cube
    ///   and layout in a row, individual calls are suppressed with FSuppressChanged, and it calls itself once after
    ///   both steps are done.
    /// </summary>
    procedure DoChanged; virtual;
    /// <summary>
    ///   Protected virtual dispatcher raising the OnProgress event. Called in 1% steps during the source traversal of
    ///   RebuildCube. With no handler it costs nothing (it only checks Assigned and returns).
    /// </summary>
    /// <param name="APercent">Progress (0~100)</param>
    /// <returns>True if the handler set ACancel to True (the rebuild must be cancelled)</returns>
    function  DoProgress(APercent: Integer): Boolean; virtual;
  public
    /// <summary>Creates the engine. AOwner is passed on as the owner of the Fields collection.</summary>
    /// <param name="AOwner">Owner of the Fields collection. May be nil</param>
    constructor Create(AOwner: TPersistent);
    /// <summary>Frees the Fields collection and the cube and layout data.</summary>
    destructor Destroy; override;
    /// <summary>
    ///   Re-aggregates the slots matching a set of row leaves and a column mask.
    ///   Subtotals and grand totals are obtained with this too (lower aggregates are not re-summed).
    /// </summary>
    /// <param name="AMeasure">Measure index</param>
    /// <param name="ARowLeaves">Row leaf indexes to include</param>
    /// <param name="AColMask">Mask of column leaf inclusion. Length is ColLeafCount</param>
    /// <returns>Aggregate. Null if no value contributed</returns>
    function  Aggregate(AMeasure: Integer; const ARowLeaves: TArray<Integer>;
      const AColMask: TArray<Boolean>): Variant;
    /// <summary>
    ///   Starts deferring recalculation. A counter allowing nested calls; deferred requests run only when EndUpdate
    ///   brings the counter to 0.
    /// </summary>
    procedure BeginUpdate;
    /// <summary>
    ///   Collapses both row and column axes. Puts every node with children (all levels) into the collapsed list, then
    ///   RebuildLayout.
    /// </summary>
    procedure CollapseAll;
    /// <summary>Collapses the toggle target node of the given column line. Calls only RebuildLayout.</summary>
    /// <param name="ALine">Column line index. Ignored if out of range or there is no target</param>
    procedure CollapseCol(ALine: Integer);
    /// <summary>Collapses the toggle target node of the given row line. Calls only RebuildLayout.</summary>
    /// <param name="ALine">Row line index. Ignored if out of range or there is no target</param>
    procedure CollapseRow(ALine: Integer);
    /// <summary>Returns the column line at the given index. Valid only after RebuildLayout.</summary>
    /// <param name="AIndex">Index from 0 to less than ColLineCount</param>
    /// <returns>That column line</returns>
    function  ColLine(AIndex: Integer): TPivotAxisLine;
    /// <summary>
    ///   Creates a new source holding only the given source row indexes. The field layout (names, captions, kinds) is
    ///   the same as Source, and only the given rows are copied in that order. Meant for passing the row indexes
    ///   returned by DrillThrough as they are.
    /// </summary>
    /// <param name="ARowIndexes">Source row indexes to copy, copied in order</param>
    /// <returns>
    ///   A new source with the same field layout. If Source is nil or ARowIndexes is empty, a source with 0 rows
    ///   (not nil). Out-of-range values in ARowIndexes are skipped individually
    /// </returns>
    function  CreateDrillSource(const ARowIndexes: TArray<Integer>): IPivotDataSource;
    /// <summary>
    ///   Traces back the source row indexes that contributed to a cell (row line and column line intersection).
    ///   Subtotal and grand total cells are the union of the leaves below. Picks slots by the row line's Leaves and the
    ///   column line's mask and merges the source row indexes collected per slot.
    /// </summary>
    /// <param name="ARowLine">Row line index</param>
    /// <param name="AColLine">Column line index</param>
    /// <returns>
    ///   Contributing source row indexes (ascending, no duplicates). Empty array if DrillThroughEnabled is False or a
    ///   line index is out of range
    /// </returns>
    function  DrillThrough(ARowLine, AColLine: Integer): TArray<Integer>;
    /// <summary>
    ///   Ends the recalculation deferred by BeginUpdate. When the counter reaches 0, deferred requests run: with a cube
    ///   request, RebuildCube then RebuildLayout in order (cube and layout are sequential steps, not alternatives, so
    ///   rebuilding only the cube without making lines would leave the axes undisplayable); with only a layout request,
    ///   only RebuildLayout. With no request nothing happens. OnChanged is raised once, only if recalculation actually
    ///   happened. If the counter is already 0 nothing happens (it does not go negative).
    /// </summary>
    procedure EndUpdate;
    /// <summary>
    ///   Expands both row and column axes. Clears the collapsed lists, then RebuildLayout.
    /// </summary>
    procedure ExpandAll;
    /// <summary>Expands the toggle target node of the given column line. Calls only RebuildLayout.</summary>
    /// <param name="ALine">Column line index. Ignored if out of range or there is no target</param>
    procedure ExpandCol(ALine: Integer);
    /// <summary>Expands the toggle target node of the given row line. Calls only RebuildLayout.</summary>
    /// <param name="ALine">Row line index. Ignored if out of range or there is no target</param>
    procedure ExpandRow(ALine: Integer);
    /// <summary>
    ///   Collapses or expands one axis node. Unlike <see cref="CollapseRow"/> which collapses by line number, it points
    ///   exactly at which level of group: used when glyphs of several levels sit side by side on one line.
    /// </summary>
    /// <param name="ANode">Node to collapse or expand (must have children).</param>
    /// <param name="AIsRowAxis">True for a row axis node, False for a column axis node.</param>
    /// <param name="AExpanded">True to expand.</param>
    procedure SetNodeExpanded(ANode: TPivotAxisNode; AIsRowAxis, AExpanded: Boolean);
    /// <summary>Alias of GetDisplayValue. Kept for compatibility with existing callers.</summary>
    /// <param name="ARowLine">Row line index</param>
    /// <param name="AColLine">Column line index</param>
    /// <returns>Same as GetDisplayValue(ARowLine, AColLine)</returns>
    /// <remarks>New code uses GetDisplayValue directly. When ShowAs is psNormal the value equals GetRawValue.</remarks>
    function  GetCell(ARowLine, AColLine: Integer): Variant;
    /// <summary>
    ///   Gets the display value of the cell at the given row and column lines: applies the ShowAs of the measure the
    ///   cell belongs to (percent, running total, rank etc.) to the raw value (GetRawValue). The same rules apply to
    ///   subtotal and grand total cells (e.g. psPercentOfGrandTotal of the grand total cell is 1.0).
    /// </summary>
    /// <param name="ARowLine">Row line index</param>
    /// <param name="AColLine">Column line index</param>
    /// <returns>Value with ShowAs applied. Null if out of range. Same as GetRawValue if ShowAs = psNormal</returns>
    /// <remarks>
    ///   Results are cached in FShowAsCache and cleared by RebuildCube/RebuildLayout. Internal computation of
    ///   aggregates and subtotals must use GetRawValue, not this function: otherwise percentages would be computed on
    ///   top of percentages.
    /// </remarks>
    function  GetDisplayValue(ARowLine, AColLine: Integer): Variant;
    /// <summary>
    ///   Gets the raw aggregate of the cell at the given row and column lines (ShowAs not applied). The measure index
    ///   comes from the column line via MeasureOfColLine. Cached in FCellCache until the next
    ///   RebuildCube/RebuildLayout.
    /// </summary>
    /// <param name="ARowLine">Row line index</param>
    /// <param name="AColLine">Column line index</param>
    /// <returns>Aggregate. Null if out of range or nothing contributed</returns>
    function  GetRawValue(ARowLine, AColLine: Integer): Variant;
    /// <summary>
    ///   Finds the measure index the column line belongs to: starts at the line's node and climbs ancestors looking for
    ///   a node with MeasureIndex of 0 or more.
    /// </summary>
    /// <param name="AColLine">Column line index</param>
    /// <returns>Measure index. 0 if there is no measure level</returns>
    function  MeasureOfColLine(AColLine: Integer): Integer;
    /// <summary>Whether the measure counts a money or decimal field. Its average is formatted as decimal even if <c>Double</c>.</summary>
    /// <param name="AMeasure">Measure number.</param>
    function IsExactMeasure(AMeasure: Integer): Boolean;
    /// <summary>
    ///   Summarizes the content of a source field (distinct count, NULL count, sample values). The field list UI uses
    ///   it to decide row and column placement. Computed on demand and cached: asking the same field again does not
    ///   rescan. A separate path so RebuildCube is not made heavy (it does not intervene in cube rebuilds
    ///   automatically).
    /// </summary>
    /// <param name="AFieldIndex">Source field index (0 to less than Source.FieldCount)</param>
    /// <returns>
    ///   Field profile. If AFieldIndex is out of range or Source is nil, an empty record with Valid=False (no
    ///   exception). If either ProfileRowLimit or ProfileDistinctLimit is hit, Truncated=True and DistinctCount is a
    ///   lower bound
    /// </returns>
    function  ProfileField(AFieldIndex: Integer): TPivotFieldProfile;
    /// <summary>
    ///   Re-traverses the source and rebuilds the cube. Call only on area changes, measure changes and report filter
    ///   changes. Within a BeginUpdate section the computation is deferred and only the request is marked.
    /// </summary>
    /// <summary>
    ///   Looks through the source and configures a plausible pivot by itself. Does nothing if fields are already
    ///   placed.
    /// </summary>
    /// <remarks>
    ///   Warning: this is the beginner's starting line. If a raw result set such as
    ///   <c>select * from sales</c> is attached and an empty table appears, the user must figure out alone what
    ///   to put where in the field list. Someone able to write a pivot query needs this control less to begin with.
    ///   <para>The decision looks at the actual content of <see cref="ProfileField"/>: looking only at types,
    ///   numeric codes go in as sums, like '연도', '우편번호', '사번' (2025+2025+…).</para>
    ///   <para>Rules: ① if distinct values are close to the row count, treat as an identifier and leave out
    ///   ② dates go to columns ③ a number with few distinct values is a dimension (code), not put in values
    ///   ④ a number with many distinct values is a value (sum) ⑤ the rest go row → column in order of fewest
    ///   distinct values ⑥ if there is no value at all, put the count of the first dimension (better than an
    ///   empty table).</para>
    ///   <para>Warning: it is only a starting point. If the user drags things elsewhere, that wins.</para>
    /// </remarks>
    procedure AutoLayout;
    /// <summary>Traverses the source once and accumulates measure values of rows passing the report filters, per row and column leaf combination.</summary>
    /// <remarks>If you need axis lines to draw after calling directly, call RebuildLayout.</remarks>
    procedure RebuildCube;
    /// <summary>
    ///   Builds the row and column axis trees and flattens them into lines to draw. Reads only the leaf data made by
    ///   RebuildCube and never touches Source. Call when the axis layout, subtotal positions or expand state change.
    ///   Not called automatically inside RebuildCube. Within a BeginUpdate section the computation is deferred and only
    ///   the request is marked.
    /// </summary>
    procedure RebuildLayout;
    /// <summary>Returns the row line at the given index. Valid only after RebuildLayout.</summary>
    /// <param name="AIndex">Index from 0 to less than RowLineCount</param>
    /// <returns>That row line</returns>
    function  RowLine(AIndex: Integer): TPivotAxisLine;
    /// <summary>Number of column leaves. Valid only after RebuildCube.</summary>
    property ColLeafCount: Integer read GetColLeafCount;
    /// <summary>Number of flattened column lines. Valid only after RebuildLayout.</summary>
    property ColLineCount: Integer read GetColLineCount;
    /// <summary>
    ///   Initial expand state of nodes not in the collapsed list. Default True (all expanded). If False, nodes not in
    ///   the list start collapsed: used only for "start all collapsed".
    /// </summary>
    property DefaultExpanded: Boolean read FDefaultExpanded write FDefaultExpanded;
    /// <summary>
    ///   Whether to collect source row indexes per slot for drill-through. Default True. One source row belongs to
    ///   exactly one leaf slot, so total storage is only as many Integers as source rows, so it can stay on by default.
    ///   Setting False releases the collected indexes right away. Changing this property does not RebuildCube
    ///   automatically: the caller must call it explicitly.
    /// </summary>
    property DrillThroughEnabled: Boolean read FDrillThroughEnabled write SetDrillThroughEnabled;
    /// <summary>Collection of fields placed on the pivot. Configured at design time or run time.</summary>
    property Fields: TPivotFields read FFields;
    /// <summary>
    ///   Leaf count limit of each of the row and column axes (not their product). Default 10000. At the end of
    ///   RebuildCube, if the row or column leaf count exceeds it, EPivotError is raised: nothing is silently cut off.
    ///   0 or less means no limit.
    /// </summary>
    property MaxAxisItems: Integer read FMaxAxisItems write FMaxAxisItems;
    /// <summary>Number of measure fields in the values area. Valid only after RebuildCube.</summary>
    property MeasureCount: Integer read GetMeasureCount;
    /// <summary>
    ///   Limit of distinct values ProfileField collects. Default 200. On reaching it, no more are collected and
    ///   Truncated := True. 0 or less means no limit.
    /// </summary>
    property ProfileDistinctLimit: Integer read FProfileDistinctLimit write FProfileDistinctLimit;
    /// <summary>
    ///   Limit of source rows ProfileField looks through. Default 5000. With more rows, only this many from the start
    ///   are seen and Truncated := True. 0 or less means no limit.
    /// </summary>
    property ProfileRowLimit: Integer read FProfileRowLimit write FProfileRowLimit;
    /// <summary>Number of times RebuildCube ran. Used to verify the recalculation scope contract.</summary>
    property RebuildCubeCount: Integer read FRebuildCubeCount;
    /// <summary>Number of row leaves. Valid only after RebuildCube.</summary>
    property RowLeafCount: Integer read GetRowLeafCount;
    /// <summary>Number of flattened row lines. Valid only after RebuildLayout.</summary>
    property RowLineCount: Integer read GetRowLineCount;
    /// <summary>
    ///   Source the cube reads. Changing it only invalidates the cube: RebuildCube is not called automatically. The
    ///   caller must call RebuildCube explicitly.
    /// </summary>
    property Source: IPivotDataSource read FSource write SetSource;

    /// <summary>Raised once after a cube or layout recalculation actually happened.</summary>
    property OnChanged: TNotifyEvent read FOnChanged write FOnChanged;
    /// <summary>
    ///   Reports the source traversal progress of RebuildCube in 1% steps. If the handler sets ACancel to True, the
    ///   cube is returned to empty and it exits quietly (no exception).
    /// </summary>
    property OnProgress: TPivotProgressEvent read FOnProgress write FOnProgress;
  end;

implementation

{$REGION 'uses'}
uses
  System.Generics.Defaults,
  System.Math,
  System.StrUtils,
  System.SysUtils,
  System.Variants,
  System.Decimals,
  System.Log,
  System.Lang;
{$ENDREGION}

{$REGION 'TPivotAxisNode'}
constructor TPivotAxisNode.Create;
begin
  inherited Create;

  FChildren := TObjectList<TPivotAxisNode>.Create(True);
  FExpanded := True;
  FMeasureIndex := -1;
end;

destructor TPivotAxisNode.Destroy;
begin
  FreeAndNil(FChildren);

  inherited Destroy;
end;
{$ENDREGION}

{ 정수의 합. 넘치면 한 바퀴 돈 값이 된다 — 넘쳤는지는 실수의 합으로 가린다(WholeOr). }
{$PUSH}{$Q-}{$R-}
function AddWhole(ALeft, ARight: Int64): Int64;
begin
  Result := ALeft + ARight;
end;
{$POP}

const
  { 15자리까지는 Double 도, Double 을 적은 글도 정수를 끝자리까지 담는다 }
  CLongWhole = 1E15;
  { 여기부터 Double 에는 소수가 없다 }
  CNoFraction = 9007199254740992.0;
  { Int64 에 담기는 크기(9.22E18)에서 실수의 합이 틀어질 수 있는 만큼을 뺀 것 }
  CLargestWhole = 9.2E18;

{ 정수만 센 결과. 15자리를 넘으면 정수로, 그 안이면 하던 대로 Double 로 준다. Int64 를 넘치면 15자리까지
  맞는 실수다. }
function WholeOr(const ARough: Double; AWhole: Int64; AIsWhole: Boolean): Variant;
begin
  if AIsWhole and (System.Abs(ARough) >= CLongWhole) and (System.Abs(ARough) < CLargestWhole) then
  begin
    Result := AWhole;
  end
  else
  begin
    Result := ARough;
  end;
end;

{$REGION 'TPivotEngine.TMeasureStore'}
constructor TPivotEngine.TMeasureStore.Create(AKind: TPivotFieldKind);
begin
  inherited Create;

  FKind := AKind;
end;

procedure TPivotEngine.TMeasureStore.Accumulate(ASlot: Integer; const AValue: Variant);
begin
  // 개수는 값이 있기만 하면 센다(글자 필드를 「개수」로 집계하는 경우).
  Inc(Counts[ASlot]);

  { 주의: 숫자로 읽히지 않는 값(글자, 빈 문자열)은 합계·평균·최솟값·최댓값에 넣지 않고 건너뛴다. 그대로 변환하면
    값 하나 때문에 큐브 재계산 전체가 예외로 끝난다 — 글자 필드를 값 영역에 둔 순간, 숫자 열에 빈 문자열이
    섞인 순간이다. }
  var LNumber: Double;
  if VarIsNumeric(AValue) or VarIsType(AValue, varBoolean) or VarIsType(AValue, varDate) then
  begin
    LNumber := AValue;
  end
  else
  if not TryReadNumber(VarToStr(AValue), LNumber) then
  begin
    Exit;
  end;

  var LFirst := NumCounts[ASlot] = 0;
  Inc(NumCounts[ASlot]);

  if FKind = pfkDecimal then
  begin
    // 십진 Variant 가 아닌 값(다른 원본이 준 글자·날짜)은 수로 바꾼 것을 보탠다. 글자끼리 더하면 이어 붙는다.
    var LDecimal: Variant := LNumber;
    if VarIsNumeric(AValue) then
    begin
      LDecimal := AValue;
    end;

    if LFirst then
    begin
      SumD[ASlot] := LDecimal;
      MinD[ASlot] := LDecimal;
      MaxD[ASlot] := LDecimal;
    end
    else
    begin
      SumD[ASlot] := SumD[ASlot] + LDecimal;
      if LDecimal < MinD[ASlot] then
      begin
        MinD[ASlot] := LDecimal;
      end;

      if LDecimal > MaxD[ASlot] then
      begin
        MaxD[ASlot] := LDecimal;
      end;
    end;
  end
  else
  if FKind = pfkCurrency then
  begin
    var LValue: Currency;
    if VarIsNumeric(AValue) then
    begin
      // 통화는 변환 오차가 없게 값 그대로 받는다.
      LValue := AValue;
    end
    else
    begin
      { 글자는 적힌 금액 그대로 — Double 을 거치면 큰 금액의 소수가 틀어진다 }
      var LExact: TDecimal;
      if not (TryReadNumber(VarToStr(AValue), LExact) and LExact.TryToCurrency(LValue)) then
        LValue := FloatToCurr(LNumber);
    end;

    SumC[ASlot] := SumC[ASlot] + LValue;
    // 금액의 합이 Currency 에 담기는지 가늠한다(CurrencySum).
    SumF[ASlot] := SumF[ASlot] + LNumber;

    if LFirst then
    begin
      MinC[ASlot] := LValue;
      MaxC[ASlot] := LValue;
    end
    else
    begin
      if LValue < MinC[ASlot] then
      begin
        MinC[ASlot] := LValue;
      end;

      if LValue > MaxC[ASlot] then
      begin
        MaxC[ASlot] := LValue;
      end;
    end;
  end
  else
  begin
    SumF[ASlot] := SumF[ASlot] + LNumber;

    if VarIsType(AValue, varInt64) or VarIsType(AValue, varInteger) or VarIsType(AValue, varSmallint) or
      VarIsType(AValue, varShortInt) or VarIsType(AValue, varByte) or VarIsType(AValue, varWord) or
      VarIsType(AValue, varLongWord) then
    begin
      var LWhole: Int64 := AValue;
      if (WholeCounts[ASlot] = 0) or (LWhole < MinI[ASlot]) then
      begin
        MinI[ASlot] := LWhole;
      end;

      if (WholeCounts[ASlot] = 0) or (LWhole > MaxI[ASlot]) then
      begin
        MaxI[ASlot] := LWhole;
      end;

      SumI[ASlot] := AddWhole(SumI[ASlot], LWhole);
      Inc(WholeCounts[ASlot]);
    end;

    if LFirst then
    begin
      MinF[ASlot] := LNumber;
      MaxF[ASlot] := LNumber;
    end
    else
    begin
      if LNumber < MinF[ASlot] then
      begin
        MinF[ASlot] := LNumber;
      end;

      if LNumber > MaxF[ASlot] then
      begin
        MaxF[ASlot] := LNumber;
      end;
    end;
  end;
end;

procedure TPivotEngine.TMeasureStore.Grow(ACount: Integer);
begin
  if ACount <= Length(Counts) then
  begin
    Exit;
  end;

  { 동적 배열은 SetLength 로 늘어난 새 슬롯을 0 으로 채워준다 }
  SetLength(Counts, ACount);
  SetLength(NumCounts, ACount);

  if IsDecimal then
  begin
    SetLength(SumD, ACount);
    SetLength(MinD, ACount);
    SetLength(MaxD, ACount);
    Exit;
  end;

  SetLength(SumF, ACount);
  SetLength(MinF, ACount);
  SetLength(MaxF, ACount);
  SetLength(SumC, ACount);
  SetLength(MinC, ACount);
  SetLength(MaxC, ACount);

  if not IsCurrency then
  begin
    SetLength(WholeCounts, ACount);
    SetLength(SumI, ACount);
    SetLength(MinI, ACount);
    SetLength(MaxI, ACount);
  end;
end;

function TPivotEngine.TMeasureStore.IsCurrency: Boolean;
begin
  Result := FKind = pfkCurrency;
end;

function TPivotEngine.TMeasureStore.IsDecimal: Boolean;
begin
  Result := FKind = pfkDecimal;
end;
{$ENDREGION}

{ 집계값 둘을 견준다. 십진 Variant 끼리는 끝자리까지, 그 밖은 Double 로. }
function ComparePivotNumbers(const ALeft, ARight: Variant): Integer;
begin
  if (VarIsCustom(ALeft) and VarIsCustom(ARight)) or (VarIsType(ALeft, varInt64) and VarIsType(ARight, varInt64)) then
  begin
    Exit(if ALeft < ARight then -1 else if ALeft > ARight then 1 else 0);
  end;

  Result := System.Math.CompareValue(Double(ALeft), Double(ARight));
end;

{ 금액의 합. Currency 는 922조까지라 그보다 크면 넘쳐 음수가 되기도 한다 — 그때는 15자리까지 맞는 실수의 합 ARough 를 준다. }
function CurrencySum(const ASum: Currency; const ARough: Double): Variant;
const
  CLargest = 922337203000000.0;
begin
  if System.Abs(ARough) > CLargest then
  begin
    Result := ARough;
  end
  else
  begin
    Result := ASum;
  end;
end;

{ 금액의 평균. 합이 15자리를 넘으면 실수로 나눈 몫의 끝이 틀어지므로 소수 넷째 자리까지의 금액으로 준다. }
function CurrencyAverage(const ASum: Currency; const ARough: Double; ACount: Integer): Variant;
const
  CExact = 99999999999.0;
begin
  var LSum := CurrencySum(ASum, ARough);
  if VarIsType(LSum, varCurrency) and (System.Abs(ARough) > CExact) then
  begin
    Result := (TDecimal(ASum) / TDecimal(ACount)).Round(4).ToCurrency;
  end
  else
  begin
    Result := Double(LSum) / ACount;
  end;
end;

{ 십진 합계의 평균. 나눗셈은 끝없이 이어질 수 있으므로 15자리까지, 합계의 소수가 더 길면 그 자리까지 남긴다. }
function AverageOf(const ASum: Variant; ACount: Integer): Variant;
begin
  Result := ASum / ACount;

  var LSum, LAverage: TDecimal;
  if not (VarIsCustom(ASum) and TryReadNumber(VarToStr(ASum), LSum) and TryReadNumber(VarToStr(Result), LAverage)) then
  begin
    Exit;
  end;

  LAverage := LAverage.Round(Max(LSum.Decimals, 15 - LAverage.IntegerDigits));
  // 십진 Variant 를 만드는 유닛은 dbrtl 에 있다 — 여기서는 같은 형의 0 에 글을 더해 만든다.
  Result := (ASum - ASum) + LAverage.ToText(0, FormatSettings.DecimalSeparator);
end;

{$REGION 'TPivotEngine'}
constructor TPivotEngine.Create(AOwner: TPersistent);
begin
  inherited Create;

  FFields := TPivotFields.Create(AOwner);
  FFields.OnRemoving := FieldRemoving;
  FFieldProfiles := TDictionary<Integer, TPivotFieldProfile>.Create;
  FCellCache := TDictionary<Int64, Variant>.Create;
  FShowAsCache := TDictionary<Int64, Variant>.Create;
  FRowTotalCache := TDictionary<Int64, Variant>.Create;
  FColTotalCache := TDictionary<Int64, Variant>.Create;
  FGrandTotalCache := TDictionary<Int64, Variant>.Create;
  FColLeafMap := TDictionary<string, Integer>.Create;
  FRowLeafMap := TDictionary<string, Integer>.Create;
  FRowLeafSlots := TObjectList<TList<TSlotRef>>.Create(True);
  FSlotMap := TDictionary<UInt64, Integer>.Create;
  FSlotRows := TObjectList<TList<Integer>>.Create(True);
  FStores := TObjectList<TMeasureStore>.Create(True);
  FCollapsedColPaths := TStringList.Create;
  FCollapsedColPaths.Sorted := True;
  FCollapsedColPaths.Duplicates := dupIgnore;
  FCollapsedRowPaths := TStringList.Create;
  FCollapsedRowPaths.Sorted := True;
  FCollapsedRowPaths.Duplicates := dupIgnore;
  FExpandedColPaths := TStringList.Create;
  FExpandedColPaths.Sorted := True;
  FExpandedColPaths.Duplicates := dupIgnore;
  FExpandedRowPaths := TStringList.Create;
  FExpandedRowPaths.Sorted := True;
  FExpandedRowPaths.Duplicates := dupIgnore;
  FDefaultExpanded := True;
  FDrillThroughEnabled := True;
  FMaxAxisItems := 10000;
  FProfileRowLimit := 5000;
  FProfileDistinctLimit := 200;
end;

destructor TPivotEngine.Destroy;
begin
  // 필드 컬렉션이 해제되며 보내는 통지에 반응하지 않는다(FieldRemoving).
  FDestroying := True;

  FSource := nil;
  FreeAndNil(FRowRoot);
  FreeAndNil(FColRoot);
  FreeAndNil(FFieldProfiles);
  FreeAndNil(FCellCache);
  FreeAndNil(FShowAsCache);
  FreeAndNil(FRowTotalCache);
  FreeAndNil(FColTotalCache);
  FreeAndNil(FGrandTotalCache);
  FreeAndNil(FStores);
  FreeAndNil(FSlotMap);
  FreeAndNil(FSlotRows);
  FreeAndNil(FRowLeafSlots);
  FreeAndNil(FRowLeafMap);
  FreeAndNil(FColLeafMap);
  FreeAndNil(FCollapsedColPaths);
  FreeAndNil(FCollapsedRowPaths);
  FreeAndNil(FExpandedColPaths);
  FreeAndNil(FExpandedRowPaths);
  FreeAndNil(FFields);

  inherited Destroy;
end;

function TPivotEngine.Aggregate(AMeasure: Integer; const ARowLeaves: TArray<Integer>;
  const AColMask: TArray<Boolean>): Variant;
begin
  Result := Null;

  if (AMeasure < 0) or (AMeasure >= FStores.Count) then
  begin
    Exit;
  end;

  var LStore := FStores[AMeasure];
  var LAggregate := FMeasureFields[AMeasure].Aggregate;
  var LCount := 0;
  var LNumCount := 0;
  var LSumF: Double := 0;
  var LMinF: Double := 0;
  var LMaxF: Double := 0;
  var LWholeCount := 0;
  var LSumI: Int64 := 0;
  var LMinI: Int64 := 0;
  var LMaxI: Int64 := 0;
  var LSumC: Currency := 0;
  var LMinC: Currency := 0;
  var LMaxC: Currency := 0;
  var LSumD: Variant := Null;
  var LMinD: Variant := Null;
  var LMaxD: Variant := Null;
  var LHasValue := False;

  for var LRowLeaf in ARowLeaves do
  begin
    if (LRowLeaf < 0) or (LRowLeaf >= FRowLeafSlots.Count) then
    begin
      Continue;
    end;

    for var LRef in FRowLeafSlots[LRowLeaf] do
    begin
      if (LRef.ColLeaf < 0) or (LRef.ColLeaf >= Length(AColMask)) then
      begin
        Continue;
      end;

      if not AColMask[LRef.ColLeaf] then
      begin
        Continue;
      end;

      if LStore.Counts[LRef.Slot] = 0 then
      begin
        Continue;
      end;

      Inc(LCount, LStore.Counts[LRef.Slot]);

      // 이 슬롯에 숫자로 읽힌 값이 없으면 합계·최솟값·최댓값에 보탤 것이 없다.
      if LStore.NumCounts[LRef.Slot] = 0 then
      begin
        Continue;
      end;

      Inc(LNumCount, LStore.NumCounts[LRef.Slot]);

      if LStore.IsDecimal then
      begin
        if not LHasValue then
        begin
          LSumD := LStore.SumD[LRef.Slot];
          LMinD := LStore.MinD[LRef.Slot];
          LMaxD := LStore.MaxD[LRef.Slot];
        end
        else
        begin
          LSumD := LSumD + LStore.SumD[LRef.Slot];
          if LStore.MinD[LRef.Slot] < LMinD then
          begin
            LMinD := LStore.MinD[LRef.Slot];
          end;

          if LStore.MaxD[LRef.Slot] > LMaxD then
          begin
            LMaxD := LStore.MaxD[LRef.Slot];
          end;
        end;
      end
      else
      if LStore.IsCurrency then
      begin
        LSumC := LSumC + LStore.SumC[LRef.Slot];
        LSumF := LSumF + LStore.SumF[LRef.Slot];

        if not LHasValue then
        begin
          LMinC := LStore.MinC[LRef.Slot];
          LMaxC := LStore.MaxC[LRef.Slot];
        end
        else
        begin
          if LStore.MinC[LRef.Slot] < LMinC then
          begin
            LMinC := LStore.MinC[LRef.Slot];
          end;

          if LStore.MaxC[LRef.Slot] > LMaxC then
          begin
            LMaxC := LStore.MaxC[LRef.Slot];
          end;
        end;
      end
      else
      begin
        LSumF := LSumF + LStore.SumF[LRef.Slot];

        if LStore.WholeCounts[LRef.Slot] > 0 then
        begin
          LSumI := AddWhole(LSumI, LStore.SumI[LRef.Slot]);
          LMinI := if LWholeCount = 0 then LStore.MinI[LRef.Slot] else Min(LMinI, LStore.MinI[LRef.Slot]);
          LMaxI := if LWholeCount = 0 then LStore.MaxI[LRef.Slot] else Max(LMaxI, LStore.MaxI[LRef.Slot]);
          Inc(LWholeCount, LStore.WholeCounts[LRef.Slot]);
        end;

        if not LHasValue then
        begin
          LMinF := LStore.MinF[LRef.Slot];
          LMaxF := LStore.MaxF[LRef.Slot];
        end
        else
        begin
          if LStore.MinF[LRef.Slot] < LMinF then
          begin
            LMinF := LStore.MinF[LRef.Slot];
          end;

          if LStore.MaxF[LRef.Slot] > LMaxF then
          begin
            LMaxF := LStore.MaxF[LRef.Slot];
          end;
        end;
      end;

      LHasValue := True;
    end;
  end;

  if LCount = 0 then
  begin
    Result := Null;
    Exit;
  end;

  // 개수가 아닌 집계는 숫자로 읽힌 값이 하나도 없으면 값이 없는 것이다.
  if (LAggregate <> pvgCount) and (LNumCount = 0) then
  begin
    Result := Null;
    Exit;
  end;

  case LAggregate of
    pvgCount:
      begin
        Result := LCount;
      end;
    pvgSum:
      begin
        if LStore.IsDecimal then
        begin
          Result := LSumD;
        end
        else
        if LStore.IsCurrency then
        begin
          Result := CurrencySum(LSumC, LSumF);
        end
        else
        begin
          Result := WholeOr(LSumF, LSumI, LWholeCount = LNumCount);
        end;
      end;
    pvgAverage:
      begin
        if LStore.IsDecimal then
        begin
          Result := AverageOf(LSumD, LNumCount);
        end
        else
        if LStore.IsCurrency then
        begin
          Result := CurrencyAverage(LSumC, LSumF, LNumCount);
        end
        else
        begin
          Result := LSumF / LNumCount;
          var LSum := WholeOr(LSumF, LSumI, LWholeCount = LNumCount);
          if VarIsType(LSum, varInt64) then
          begin
            { 합이 길면 십진수로 나눈다. 평균도 길어 소수를 담지 못하면 정수로 준다 }
            var LAverage := TDecimal(LSumI) / TDecimal(Int64(LNumCount));
            var LRough := LAverage.ToDouble;
            Result := WholeOr(LRough, LAverage.Round(0).ToInt64, (Frac(LRough) = 0) or (System.Abs(LRough) >= CNoFraction));
          end;
        end;
      end;
    pvgMin:
      begin
        if LStore.IsDecimal then
        begin
          Result := LMinD;
        end
        else
        if LStore.IsCurrency then
        begin
          Result := LMinC;
        end
        else
        begin
          Result := WholeOr(LMinF, LMinI, LWholeCount = LNumCount);
        end;
      end;
    pvgMax:
      begin
        if LStore.IsDecimal then
        begin
          Result := LMaxD;
        end
        else
        if LStore.IsCurrency then
        begin
          Result := LMaxC;
        end
        else
        begin
          Result := WholeOr(LMaxF, LMaxI, LWholeCount = LNumCount);
        end;
      end;
  end;
end;

procedure TPivotEngine.ApplyCollapsedState(ANode: TPivotAxisNode; ACollapsedPaths, AExpandedPaths: TStringList);
begin
  { 주의: 배치를 다시 짤 때마다 트리가 새로 만들어진다. 접은 것만 기억하면 기본이 접힘일 때 사용자가 편 노드가
    매번 기본값으로 돌아가 어떤 노드도 펼 수 없다 — 편 것도 따로 기억한다. }
  for var LChild in ANode.Children do
  begin
    var LPath := PathOfNode(LChild);
    if ACollapsedPaths.IndexOf(LPath) >= 0 then
    begin
      LChild.Expanded := False;
    end
    else
    if AExpandedPaths.IndexOf(LPath) >= 0 then
    begin
      LChild.Expanded := True;
    end
    else
    begin
      LChild.Expanded := FDefaultExpanded;
    end;

    ApplyCollapsedState(LChild, ACollapsedPaths, AExpandedPaths);
  end;
end;

procedure TPivotEngine.ApplyLabelFilter(AChildren: TObjectList<TPivotAxisNode>; AFilter: TPivotLabelFilter);
begin
  if not AFilter.Enabled then
  begin
    Exit;
  end;

  for var I := AChildren.Count - 1 downto 0 do
  begin
    if not LabelFilterPasses(AChildren[I].Caption, AFilter) then
    begin
      AChildren.Delete(I);
    end;
  end;
end;

procedure TPivotEngine.ApplyTopFilter(AChildren: TObjectList<TPivotAxisNode>; AFilter: TPivotTopFilter;
  AIsRowAxis: Boolean);
var
  { 익명 메서드(정렬 비교자)가 캡처하므로 인라인이 아닌 var 블록으로 선언해야 한다 }
  LDescending: Boolean;
begin
  if AFilter.Kind = ptkNone then
  begin
    Exit;
  end;

  if (AFilter.Measure < 0) or (AFilter.Measure >= MeasureCount) then
  begin
    Exit;
  end;

  if (AFilter.Basis = ptbItems) and (AFilter.Count <= 0) then
  begin
    Exit;
  end;

  { (형제 인덱스, 집계값) 목록을 모은다. Null 은 HasValue=False 로 표시해 정렬에서
    맨 뒤로 보내고, 누적에는 0 으로 취급한다 }
  var LEntries := TList<TTopEntry>.Create;
  try
    for var I := 0 to AChildren.Count - 1 do
    begin
      var LRaw := AxisNodeMeasureValue(AChildren[I], AFilter.Measure, AIsRowAxis);
      var LEntry: TTopEntry;
      LEntry.Index := I;
      LEntry.HasValue := not (VarIsNull(LRaw) or VarIsEmpty(LRaw));
      LEntry.Raw := LRaw;

      if LEntry.HasValue then
      begin
        LEntry.Value := LRaw;
      end
      else
      begin
        LEntry.Value := 0;
      end;

      LEntries.Add(LEntry);
    end;

    LDescending := AFilter.Kind = ptkTop;

    LEntries.Sort(TComparer<TTopEntry>.Construct(
      function(const ALeft, ARight: TTopEntry): Integer
      begin
        if ALeft.HasValue <> ARight.HasValue then
        begin
          if ALeft.HasValue then
          begin
            Result := -1;
          end
          else
          begin
            Result := 1;
          end;

          Exit;
        end;

        if not ALeft.HasValue then
        begin
          Result := 0;
          Exit;
        end;

        if LDescending then
        begin
          Result := ComparePivotNumbers(ARight.Raw, ALeft.Raw);
        end
        else
        begin
          Result := ComparePivotNumbers(ALeft.Raw, ARight.Raw);
        end;
      end));

    var LKeep: TArray<Boolean>;
    SetLength(LKeep, AChildren.Count);

    case AFilter.Basis of
      ptbItems:
        begin
          var LKeepCount := Round(AFilter.Count);

          for var I := 0 to LEntries.Count - 1 do
          begin
            LKeep[LEntries[I].Index] := I < LKeepCount;
          end;
        end;
      ptbPercent:
        begin
          var LTotal: Double := 0;

          for var LEntry in LEntries do
          begin
            LTotal := LTotal + LEntry.Value;
          end;

          var LThreshold := LTotal * (AFilter.Count / 100);
          var LRunning: Double := 0;

          for var I := 0 to LEntries.Count - 1 do
          begin
            LRunning := LRunning + LEntries[I].Value;
            LKeep[LEntries[I].Index] := True;

            if LRunning >= LThreshold then
            begin
              Break;
            end;
          end;
        end;
      ptbSum:
        begin
          var LRunning: Double := 0;

          for var I := 0 to LEntries.Count - 1 do
          begin
            LRunning := LRunning + LEntries[I].Value;
            LKeep[LEntries[I].Index] := True;

            if LRunning >= AFilter.Count then
            begin
              Break;
            end;
          end;
        end;
    end;

    for var I := AChildren.Count - 1 downto 0 do
    begin
      if not LKeep[I] then
      begin
        AChildren.Delete(I);
      end;
    end;
  finally
    LEntries.Free;
  end;
end;

procedure TPivotEngine.ApplyValueFilter(AChildren: TObjectList<TPivotAxisNode>; AFilter: TPivotValueFilter;
  AIsRowAxis: Boolean);
begin
  if not AFilter.Enabled then
  begin
    Exit;
  end;

  if (AFilter.Measure < 0) or (AFilter.Measure >= MeasureCount) then
  begin
    Exit;
  end;

  for var I := AChildren.Count - 1 downto 0 do
  begin
    var LValue := AxisNodeMeasureValue(AChildren[I], AFilter.Measure, AIsRowAxis);

    if not ValueFilterPasses(LValue, AFilter) then
    begin
      AChildren.Delete(I);
    end;
  end;
end;

procedure TPivotEngine.AttachMeasureLevel(ANode: TPivotAxisNode);
begin
  if ANode.Children.Count = 0 then
  begin
    for var M := 0 to MeasureCount - 1 do
    begin
      var LChild := TPivotAxisNode.Create;
      LChild.Level := ANode.Level + 1;
      LChild.Parent := ANode;
      LChild.Caption := FMeasureFields[M].DisplayCaption;
      LChild.MeasureIndex := M;
      LChild.Leaves := ANode.Leaves;
      LChild.IsTotal := ANode.IsTotal;
      LChild.IsGrandTotal := ANode.IsGrandTotal;
      ANode.Children.Add(LChild);
    end;

    Exit;
  end;

  for var LChild in ANode.Children do
  begin
    AttachMeasureLevel(LChild);
  end;
end;

function TPivotEngine.AxisNodeMeasureValue(ANode: TPivotAxisNode; AMeasure: Integer; AIsRowAxis: Boolean): Variant;
begin
  if AIsRowAxis then
  begin
    { 행 축 노드 — 그 노드의 (행) Leaves 와 전체 열 마스크로 집계한다 }
    var LColMask: TArray<Boolean>;
    SetLength(LColMask, FColLeafCount);

    for var I := 0 to FColLeafCount - 1 do
    begin
      LColMask[I] := True;
    end;

    Result := Aggregate(AMeasure, ANode.Leaves, LColMask);
    Exit;
  end;

  { 열 축 노드 — 전체 행과, 그 노드의 (열) Leaves 로 만든 열 마스크로 집계한다 }
  var LAllRows: TArray<Integer>;
  SetLength(LAllRows, FRowLeafCount);

  for var I := 0 to FRowLeafCount - 1 do
  begin
    LAllRows[I] := I;
  end;

  var LColMask: TArray<Boolean>;
  SetLength(LColMask, FColLeafCount);

  for var LLeaf in ANode.Leaves do
  begin
    if (LLeaf >= 0) and (LLeaf < FColLeafCount) then
    begin
      LColMask[LLeaf] := True;
    end;
  end;

  Result := Aggregate(AMeasure, LAllRows, LColMask);
end;

procedure TPivotEngine.BeginUpdate;
begin
  Inc(FUpdateCount);
end;

procedure TPivotEngine.BuildAxisChildren(AParent: TPivotAxisNode; const AFields: TArray<TPivotField>;
  const ALeafValues: TArray<TArray<Variant>>; const ALeaves: TArray<Integer>; AIsRowAxis: Boolean);
begin
  AParent.Leaves := ALeaves;
  var LLevel := AParent.Level + 1;

  if LLevel >= Length(AFields) then
  begin
    Exit;
  end;

  { ALeaves 를 AFields[LLevel] 값으로 그룹핑한다 — 첫 등장 순서를 유지한다 }
  var LOrder := TList<string>.Create;
  var LGroups := TObjectDictionary<string, TList<Integer>>.Create([doOwnsValues]);
  try
    for var LLeaf in ALeaves do
    begin
      var LValue := ALeafValues[LLeaf][LLevel];
      var LKey := LeafKeyOf([LValue]);
      var LList: TList<Integer>;

      if not LGroups.TryGetValue(LKey, LList) then
      begin
        LList := TList<Integer>.Create;
        LGroups.Add(LKey, LList);
        LOrder.Add(LKey);
      end;

      LList.Add(LLeaf);
    end;

    for var LKey in LOrder do
    begin
      var LChild := TPivotAxisNode.Create;
      LChild.Level := LLevel;
      LChild.Parent := AParent;
      var LFirstLeaf := LGroups[LKey][0];
      LChild.Caption := CaptionOfValue(ALeafValues[LFirstLeaf][LLevel]);
      AParent.Children.Add(LChild);
      BuildAxisChildren(LChild, AFields, ALeafValues, LGroups[LKey].ToArray, AIsRowAxis);

      { 가지치기 — LChild 가 "더 내려갈 필드가 있어 원래 자식을 가질 예정이었던 그룹 노드"
        (LLevel + 1 < Length(AFields))인데도 하위 레벨 필터로 자식이 하나도 남지 않았으면
        LChild 자신을 제거한다. 진짜 leaf(더 내려갈 필드가 없어 애초에 자식이 없는 노드,
        LLevel + 1 >= Length(AFields))는 Children.Count = 0 이 정상 상태이므로 대상이
        아니다 — 이 Level 기준으로 둘을 구분한다. 재귀가 부모 방향으로 되돌아가며 이
        판정이 자연스럽게 반복되므로, 손자가 지워져 자식이 텅 빈 노드도 다음 단계에서
        연쇄적으로 가지치기된다 }
      if (LLevel + 1 < Length(AFields)) and (LChild.Children.Count = 0) then
      begin
        AParent.Children.Remove(LChild);
      end;
    end;
  finally
    FreeAndNil(LGroups);
    FreeAndNil(LOrder);
  end;

  { 항목 숨김 필터 — 레이블 → 값 → Top N 순으로 이 레벨의 형제 노드(AFields[LLevel] 값으로
    그룹핑된 노드들)를 걸러낸다. 보고서 필터(RebuildCube)와 달리 원본 행이 아니라 축
    항목 자체를 감춘다. 소계·총합계를 붙이기 전에 반드시 적용해야 숨긴 항목이 소계에
    남지 않는다 }
  ApplyLabelFilter(AParent.Children, AFields[LLevel].LabelFilter);
  ApplyValueFilter(AParent.Children, AFields[LLevel].ValueFilter, AIsRowAxis);
  ApplyTopFilter(AParent.Children, AFields[LLevel].TopFilter, AIsRowAxis);

  { 필터로 살아남은 자식이 바뀌었으므로 AParent.Leaves 를 그 합집합으로 다시 계산한다.
    재귀 호출이 부모 방향으로 되돌아가며 이 갱신이 루트까지 전파되므로, 숨긴 항목은
    모든 상위 소계·총합계에서도 함께 빠진다 }
  RecomputeLeaves(AParent);

  { 정렬 — 필터·가지치기가 끝나고 소계·총합계가 붙기 전에 이 레벨의 형제 노드를 정렬한다.
    소계·총합계는 정렬 대상이 아니며 TotalPosition 이 정한 자리에 그대로 놓인다 }
  SortAxisChildren(AParent.Children, AFields[LLevel], AIsRowAxis);

  { 소계 — AParent 자신을 만든 필드의 TotalPosition 이 기준이다. 자식이 2개 이상일 때만 의미가 있다 }
  if (AParent.Level >= 0) and (AParent.Children.Count >= 2) then
  begin
    var LOwnField := AFields[AParent.Level];

    if LOwnField.TotalPosition <> ptpHidden then
    begin
      var LSub := TPivotAxisNode.Create;
      LSub.Level := LLevel;
      LSub.Parent := AParent;
      LSub.IsTotal := True;
      LSub.Leaves := AParent.Leaves;
      LSub.Caption := AParent.Caption + ' 소계';

      if LOwnField.TotalPosition = ptpTop then
      begin
        AParent.Children.Insert(0, LSub);
      end
      else
      begin
        AParent.Children.Add(LSub);
      end;
    end;
  end;
end;

procedure TPivotEngine.BuildAxisTree(ARoot: TPivotAxisNode; const AFields: TArray<TPivotField>;
  const ALeafValues: TArray<TArray<Variant>>; ALeafCount: Integer; AIsRowAxis: Boolean);
begin
  var LAllLeaves: TArray<Integer>;
  SetLength(LAllLeaves, ALeafCount);
  for var I := 0 to ALeafCount - 1 do
  begin
    LAllLeaves[I] := I;
  end;

  if Length(AFields) = 0 then
  begin
    { 필드가 없으면 leaf 전체를 담는 노드 하나 — 이미 총합이므로 총합계는 만들지 않는다 }
    var LNode := TPivotAxisNode.Create;
    LNode.Level := 0;
    LNode.Parent := ARoot;
    LNode.Leaves := LAllLeaves;
    ARoot.Children.Add(LNode);
    Exit;
  end;

  BuildAxisChildren(ARoot, AFields, ALeafValues, LAllLeaves, AIsRowAxis);

  { 총합계 — 축의 첫 번째 필드의 TotalPosition 을 따른다. 레이블·값·Top N 필터로 형제가
    전부 걸러져 자식이 하나도 남지 않았으면(더할 것이 없으므로) 총합계도 만들지 않는다.
    Leaves 는 ARoot.Leaves — BuildAxisChildren 이 필터 적용 후 다시 계산해 둔 값이라
    숨긴 항목이 빠져 있다 }
  if (AFields[0].TotalPosition <> ptpHidden) and (ARoot.Children.Count > 0) then
  begin
    var LGrand := TPivotAxisNode.Create;
    LGrand.Level := 0;
    LGrand.Parent := ARoot;
    LGrand.IsGrandTotal := True;
    LGrand.IsTotal := True;
    LGrand.Leaves := ARoot.Leaves;
    LGrand.Caption := '총합계';

    if AFields[0].TotalPosition = ptpTop then
    begin
      ARoot.Children.Insert(0, LGrand);
    end
    else
    begin
      ARoot.Children.Add(LGrand);
    end;
  end;
end;

function TPivotEngine.CaptionOfValue(const AValue: Variant): string;
begin
  if VarIsNull(AValue) or VarIsEmpty(AValue) then
  begin
    Result := SRes(@SPivotBlankCaption);
  end
  else
  begin
    Result := VarToStr(AValue);
  end;
end;

procedure TPivotEngine.ClearCube;
begin
  FCellCache.Clear;
  FShowAsCache.Clear;
  FRowTotalCache.Clear;
  FColTotalCache.Clear;
  FGrandTotalCache.Clear;
  FColLeafCount := 0;
  FColLeafMap.Clear;
  SetLength(FColLeafValues, 0);
  SetLength(FColLines, 0);
  SetLength(FColMasks, 0);
  FreeAndNil(FColRoot);
  SetLength(FMeasureFields, 0);
  SetLength(FCubeRowFields, 0);
  SetLength(FCubeColFields, 0);
  FCubeBuilt := False;
  FRowLeafCount := 0;
  FRowLeafMap.Clear;
  FRowLeafSlots.Clear;
  SetLength(FRowLeafValues, 0);
  SetLength(FRowLines, 0);
  FreeAndNil(FRowRoot);
  FSlotCount := 0;
  FSlotMap.Clear;
  FSlotRows.Clear;
  FStores.Clear;
end;

procedure TPivotEngine.FieldRemoving(ASender: TObject);
begin
  { 주의: 계산 결과는 필드 개체를 가리키고 있다(측정 필드 목록, 축 노드). 필드가 해제되면 그것들을 그대로 읽는
    그리기·집계가 해제된 개체를 건드린다 — 다시 계산할 때까지 빈 상태로 둔다. }
  if not FDestroying then
  begin
    ClearCube;
  end;
end;

function TPivotEngine.CubeMatchesFields: Boolean;

  function Same(const ALeft, ARight: TArray<TPivotField>): Boolean;
  begin
    Result := Length(ALeft) = Length(ARight);
    if Result then
    begin
      for var I := 0 to High(ALeft) do
      begin
        if ALeft[I] <> ARight[I] then
        begin
          Exit(False);
        end;
      end;
    end;
  end;

begin
  Result := Same(FCubeRowFields, FFields.FieldsInArea(pvaRow)) and
    Same(FCubeColFields, FFields.FieldsInArea(pvaColumn)) and
    Same(FMeasureFields, FFields.FieldsInArea(pvaValue));
end;

procedure TPivotEngine.CollapseAll;
begin
  FCollapsedRowPaths.Clear;
  FCollapsedColPaths.Clear;
  FExpandedRowPaths.Clear;
  FExpandedColPaths.Clear;

  if Assigned(FRowRoot) then
  begin
    CollectCollapsiblePaths(FRowRoot, FCollapsedRowPaths);
  end;

  if Assigned(FColRoot) then
  begin
    CollectCollapsiblePaths(FColRoot, FCollapsedColPaths);
  end;

  RebuildLayout;
end;

procedure TPivotEngine.CollapseCol(ALine: Integer);
begin
  SetLineExpanded(FColLines, FCollapsedColPaths, ALine, False);
end;

procedure TPivotEngine.CollapseRow(ALine: Integer);
begin
  SetLineExpanded(FRowLines, FCollapsedRowPaths, ALine, False);
end;

procedure TPivotEngine.CollectCollapsiblePaths(ANode: TPivotAxisNode; ACollapsedPaths: TStringList);
begin
  for var LChild in ANode.Children do
  begin
    if LChild.Children.Count > 0 then
    begin
      ACollapsedPaths.Add(PathOfNode(LChild));
    end;

    CollectCollapsiblePaths(LChild, ACollapsedPaths);
  end;
end;

function TPivotEngine.ColLine(AIndex: Integer): TPivotAxisLine;
begin
  Result := FColLines[AIndex];
end;

function TPivotEngine.ColTotalValue(AColLine, AMeasure: Integer): Variant;
begin
  Result := Null;

  if (AColLine < 0) or (AColLine >= Length(FColMasks)) then
  begin
    Exit;
  end;

  { ARowLine 은 이 캐시 키에 넣지 않는다 — 열 총합은 행과 무관하므로, 키를
    (AColLine, AMeasure) 로 잡아야 넓은 행 구성(총합계·소계 등)에서 행마다 반복
    집계되지 않고 그 열의 모든 행이 결과를 공유한다 }
  var LKey := (Int64(AColLine) shl 32) or Int64(AMeasure);

  if FColTotalCache.TryGetValue(LKey, Result) then
  begin
    Exit;
  end;

  var LAllRowLeaves: TArray<Integer>;
  SetLength(LAllRowLeaves, FRowLeafCount);

  for var I := 0 to FRowLeafCount - 1 do
  begin
    LAllRowLeaves[I] := I;
  end;

  Result := Aggregate(AMeasure, LAllRowLeaves, FColMasks[AColLine]);
  FColTotalCache.AddOrSetValue(LKey, Result);
end;

function TPivotEngine.CreateDrillSource(const ARowIndexes: TArray<Integer>): IPivotDataSource;
begin
  var LFieldCount := 0;

  if Assigned(FSource) then
  begin
    LFieldCount := FSource.FieldCount;
  end;

  { 필드 구성(이름·캡션·종류)을 원본과 동일하게 맞춘다 }
  var LFields: TArray<TPivotSourceField>;
  SetLength(LFields, LFieldCount);

  for var I := 0 to LFieldCount - 1 do
  begin
    LFields[I] := FSource.Field(I);
  end;

  { NewPivotArraySource 가 인터페이스를 돌려주므로 인터페이스 변수 하나만 들고 다닌다 —
    객체 참조와 인터페이스 참조를 섞지 않는다 }
  var LDrill := NewPivotArraySource(LFields);

  if Assigned(FSource) then
  begin
    for var LRow in ARowIndexes do
    begin
      { 범위를 벗어난 인덱스는 예외 없이 건너뛴다 }
      if (LRow < 0) or (LRow >= FSource.RowCount) then
      begin
        Continue;
      end;

      var LValues: TArray<Variant>;
      SetLength(LValues, LFieldCount);

      for var I := 0 to LFieldCount - 1 do
      begin
        LValues[I] := FSource.GetValue(LRow, I);
      end;

      LDrill.AddRow(LValues);
    end;
  end;

  Result := LDrill;
end;

function TPivotEngine.DivideOrNull(const ANumer, ADenom: Variant): Variant;
begin
  Result := Null;

  if VarIsNull(ANumer) or VarIsEmpty(ANumer) then
  begin
    Exit;
  end;

  if VarIsNull(ADenom) or VarIsEmpty(ADenom) then
  begin
    Exit;
  end;

  var LDenom: Double := ADenom;

  { 부동소수 오차를 감안해 정확히 0 비교 대신 IsZero 를 쓴다. 0 이면 Null — "비중 0%"는
    거짓말이므로 0 을 돌려주지 않는다 }
  if System.Math.IsZero(LDenom) then
  begin
    Exit;
  end;

  var LNumer: Double := ANumer;
  Result := LNumer / LDenom;
end;

procedure TPivotEngine.DoChanged;
begin
  if FSuppressChanged then
  begin
    Exit;
  end;

  if Assigned(FOnChanged) then
  begin
    FOnChanged(Self);
  end;
end;

function TPivotEngine.DoProgress(APercent: Integer): Boolean;
begin
  Result := False;

  if not Assigned(FOnProgress) then
  begin
    Exit;
  end;

  FOnProgress(Self, APercent, Result);
end;

function TPivotEngine.DrillThrough(ARowLine, AColLine: Integer): TArray<Integer>;
begin
  SetLength(Result, 0);

  if not FDrillThroughEnabled then
  begin
    Exit;
  end;

  if (ARowLine < 0) or (ARowLine >= Length(FRowLines)) then
  begin
    Exit;
  end;

  if (AColLine < 0) or (AColLine >= Length(FColMasks)) then
  begin
    Exit;
  end;

  var LColMask := FColMasks[AColLine];

  { Aggregate 와 같은 순회 — 행 라인의 Leaves 를 훑으며 그 leaf 의 슬롯 목록을
    열 마스크로 걸러, 살아남은 슬롯의 원본 행 인덱스를 모두 합친다. 소계·총합계는
    Leaves 자체가 하위 leaf 들의 합집합이므로 자연스럽게 합집합이 된다 }
  var LRows := TList<Integer>.Create;
  try
    for var LRowLeaf in FRowLines[ARowLine].Node.Leaves do
    begin
      if (LRowLeaf < 0) or (LRowLeaf >= FRowLeafSlots.Count) then
      begin
        Continue;
      end;

      for var LRef in FRowLeafSlots[LRowLeaf] do
      begin
        if (LRef.ColLeaf < 0) or (LRef.ColLeaf >= Length(LColMask)) then
        begin
          Continue;
        end;

        if not LColMask[LRef.ColLeaf] then
        begin
          Continue;
        end;

        if (LRef.Slot < 0) or (LRef.Slot >= FSlotRows.Count) then
        begin
          Continue;
        end;

        LRows.AddRange(FSlotRows[LRef.Slot]);
      end;
    end;

    LRows.Sort;

    { 성질상 중복이 없어야 하지만(원본 행 하나는 정확히 하나의 슬롯에 속한다) 방어적으로
      중복을 제거한다 }
    var LUnique := TList<Integer>.Create;
    try
      var LPrevRow := -1;
      var LHasPrev := False;

      for var LRow in LRows do
      begin
        if LHasPrev and (LRow = LPrevRow) then
        begin
          Continue;
        end;

        LUnique.Add(LRow);
        LPrevRow := LRow;
        LHasPrev := True;
      end;

      Result := LUnique.ToArray;
    finally
      LUnique.Free;
    end;
  finally
    LRows.Free;
  end;
end;

procedure TPivotEngine.EndUpdate;
begin
  if FUpdateCount <= 0 then
  begin
    Exit;
  end;

  Dec(FUpdateCount);

  if FUpdateCount = 0 then
  begin
    if FPendingCube then
    begin
      { 큐브와 레이아웃은 대체 관계가 아니라 순차 단계다 — RebuildCube 는 leaf 셀과
        누적기만 만들 뿐 축 라인을 만들지 않으므로, 큐브를 다시 만들면 레이아웃도
        반드시 뒤따라야 한다("가장 무거운 것만 수행"은 결함이었다). 두 호출이 각자
        발생시키는 OnChanged 는 억제해 두었다가 끝난 뒤 한 번만 발생시킨다 }
      FSuppressChanged := True;
      try
        RebuildCube;
        RebuildLayout;
      finally
        FSuppressChanged := False;
      end;

      DoChanged;
    end
    else
    if FPendingLayout then
    begin
      RebuildLayout;
    end;
  end;
end;

function TPivotEngine.EnsureLeaf(const AMap: TDictionary<string, Integer>; const AKey: string;
  var ACount: Integer): Integer;
begin
  if AMap.TryGetValue(AKey, Result) then
  begin
    Exit;
  end;

  Result := ACount;
  Inc(ACount);
  AMap.Add(AKey, Result);
end;

procedure TPivotEngine.ExpandAll;
begin
  FCollapsedRowPaths.Clear;
  FCollapsedColPaths.Clear;
  FExpandedRowPaths.Clear;
  FExpandedColPaths.Clear;

  // 기본이 접힘이면 「전부 폄」 을 편 목록으로 남겨야 배치를 다시 짠 뒤에도 유지된다.
  if not FDefaultExpanded then
  begin
    if Assigned(FRowRoot) then
    begin
      CollectCollapsiblePaths(FRowRoot, FExpandedRowPaths);
    end;

    if Assigned(FColRoot) then
    begin
      CollectCollapsiblePaths(FColRoot, FExpandedColPaths);
    end;
  end;

  RebuildLayout;
end;

procedure TPivotEngine.ExpandCol(ALine: Integer);
begin
  SetLineExpanded(FColLines, FCollapsedColPaths, ALine, True);
end;

procedure TPivotEngine.ExpandRow(ALine: Integer);
begin
  SetLineExpanded(FRowLines, FCollapsedRowPaths, ALine, True);
end;

procedure TPivotEngine.FlattenAxis(ARoot: TPivotAxisNode; var ALines: TArray<TPivotAxisLine>);
begin
  var LList := TList<TPivotAxisLine>.Create;
  try
    for var LChild in ARoot.Children do
    begin
      FlattenNode(LChild, LList);
    end;

    ALines := LList.ToArray;
  finally
    LList.Free;
  end;
end;

procedure TPivotEngine.FlattenNode(ANode: TPivotAxisNode; AList: TList<TPivotAxisLine>);
begin
  if (ANode.Children.Count = 0) or (not ANode.Expanded) then
  begin
    var LLine: TPivotAxisLine;
    LLine.Node := ANode;
    LLine.Depth := ANode.Level;
    AList.Add(LLine);
    ANode.Span := 1;
    Exit;
  end;

  var LStartCount := AList.Count;

  for var LChild in ANode.Children do
  begin
    FlattenNode(LChild, AList);
  end;

  ANode.Span := AList.Count - LStartCount;
end;

function TPivotEngine.GetCell(ARowLine, AColLine: Integer): Variant;
begin
  Result := GetDisplayValue(ARowLine, AColLine);
end;

function TPivotEngine.GetColLeafCount: Integer;
begin
  Result := FColLeafCount;
end;

function TPivotEngine.GetColLineCount: Integer;
begin
  Result := Length(FColLines);
end;

function TPivotEngine.GetDisplayValue(ARowLine, AColLine: Integer): Variant;
begin
  Result := Null;

  if (ARowLine < 0) or (ARowLine >= Length(FRowLines)) then
  begin
    Exit;
  end;

  if (AColLine < 0) or (AColLine >= Length(FColLines)) then
  begin
    Exit;
  end;

  var LKey := (Int64(ARowLine) shl 32) or Int64(AColLine);

  if FShowAsCache.TryGetValue(LKey, Result) then
  begin
    Exit;
  end;

  Result := GetRawValue(ARowLine, AColLine);
  var LMeasure := MeasureOfColLine(AColLine);

  if (LMeasure >= 0) and (LMeasure <= High(FMeasureFields)) then
  begin
    { 내부 계산(Row/Col/GrandTotalValue, RunningTotalAt, RankAt)은 반드시 GetRawValue 를
      써야 한다 — 여기서 GetDisplayValue 를 재귀 호출하면 백분율이 백분율 위에 겹친다 }
    case FMeasureFields[LMeasure].ShowAs of
      psPercentOfGrandTotal:
        begin
          Result := DivideOrNull(Result, GrandTotalValue(LMeasure));
        end;
      psPercentOfRowTotal:
        begin
          Result := DivideOrNull(Result, RowTotalValue(ARowLine, LMeasure));
        end;
      psPercentOfColumnTotal:
        begin
          Result := DivideOrNull(Result, ColTotalValue(AColLine, LMeasure));
        end;
      psRunningTotal:
        begin
          Result := RunningTotalAt(ARowLine, AColLine);
        end;
      psRank:
        begin
          Result := RankAt(ARowLine, AColLine);
        end;
    end;
  end;

  { RunningTotalAt/RankAt 은 같은 열의 다른 라인 값도 함께 캐시해 두므로, 여기서 한 번 더
    써도 값이 바뀌지 않는다(이미 채워진 키를 덮어쓸 뿐) }
  FShowAsCache.AddOrSetValue(LKey, Result);
end;

function TPivotEngine.GetMeasureCount: Integer;
begin
  Result := Length(FMeasureFields);
end;

function TPivotEngine.GetRawValue(ARowLine, AColLine: Integer): Variant;
begin
  Result := Null;

  if (ARowLine < 0) or (ARowLine >= Length(FRowLines)) then
  begin
    Exit;
  end;

  if (AColLine < 0) or (AColLine >= Length(FColLines)) then
  begin
    Exit;
  end;

  var LKey := (Int64(ARowLine) shl 32) or Int64(AColLine);

  if FCellCache.TryGetValue(LKey, Result) then
  begin
    Exit;
  end;

  var LMeasure := MeasureOfColLine(AColLine);
  Result := Aggregate(LMeasure, FRowLines[ARowLine].Node.Leaves, FColMasks[AColLine]);
  FCellCache.Add(LKey, Result);
end;

function TPivotEngine.GetRowLeafCount: Integer;
begin
  Result := FRowLeafCount;
end;

function TPivotEngine.GetRowLineCount: Integer;
begin
  Result := Length(FRowLines);
end;

function TPivotEngine.GrandTotalValue(AMeasure: Integer): Variant;
begin
  { 측정 하나에 값 하나뿐이므로 AMeasure 만으로 캐시한다 — 셀마다(행·열 조합마다)
    전체 leaf 를 다시 훑지 않는다 }
  var LKey := Int64(AMeasure);

  if FGrandTotalCache.TryGetValue(LKey, Result) then
  begin
    Exit;
  end;

  var LAllRowLeaves: TArray<Integer>;
  SetLength(LAllRowLeaves, FRowLeafCount);

  for var I := 0 to FRowLeafCount - 1 do
  begin
    LAllRowLeaves[I] := I;
  end;

  var LAllColMask: TArray<Boolean>;
  SetLength(LAllColMask, FColLeafCount);

  for var I := 0 to FColLeafCount - 1 do
  begin
    LAllColMask[I] := True;
  end;

  Result := Aggregate(AMeasure, LAllRowLeaves, LAllColMask);
  FGrandTotalCache.AddOrSetValue(LKey, Result);
end;

function TPivotEngine.LabelFilterPasses(const ACaption: string; AFilter: TPivotLabelFilter): Boolean;
begin
  case AFilter.Op of
    ploEquals:
      begin
        Result := SameText(ACaption, AFilter.Value1);
      end;
    ploNotEquals:
      begin
        Result := not SameText(ACaption, AFilter.Value1);
      end;
    ploContains:
      begin
        Result := ContainsText(ACaption, AFilter.Value1);
      end;
    ploNotContains:
      begin
        Result := not ContainsText(ACaption, AFilter.Value1);
      end;
    ploBeginsWith:
      begin
        Result := StartsText(AFilter.Value1, ACaption);
      end;
    ploEndsWith:
      begin
        Result := EndsText(AFilter.Value1, ACaption);
      end;
    ploGreater:
      begin
        Result := CompareText(ACaption, AFilter.Value1) > 0;
      end;
    ploGreaterEqual:
      begin
        Result := CompareText(ACaption, AFilter.Value1) >= 0;
      end;
    ploLess:
      begin
        Result := CompareText(ACaption, AFilter.Value1) < 0;
      end;
    ploLessEqual:
      begin
        Result := CompareText(ACaption, AFilter.Value1) <= 0;
      end;
    ploBetween:
      begin
        Result := (CompareText(ACaption, AFilter.Value1) >= 0) and (CompareText(ACaption, AFilter.Value2) <= 0);
      end;
  else
    Result := True;
  end;
end;

function TPivotEngine.LeafKeyOf(const AValues: TArray<Variant>): string;
begin
  var LBuilder := TStringBuilder.Create;
  try
    for var I := 0 to High(AValues) do
    begin
      if I > 0 then
      begin
        LBuilder.Append(#1);
      end;

      { NULL 은 #0 한 글자로 표기해 빈 문자열과 구분한다 }
      if VarIsNull(AValues[I]) or VarIsEmpty(AValues[I]) then
      begin
        LBuilder.Append(#0);
      end
      else
      begin
        LBuilder.Append(VarToStr(AValues[I]));
      end;
    end;

    Result := LBuilder.ToString;
  finally
    LBuilder.Free;
  end;
end;

function TPivotEngine.IsExactMeasure(AMeasure: Integer): Boolean;
begin
  Result := (AMeasure >= 0) and (AMeasure < FStores.Count) and (FStores[AMeasure].IsCurrency or FStores[AMeasure].IsDecimal);
end;

function TPivotEngine.MeasureOfColLine(AColLine: Integer): Integer;
begin
  Result := 0;

  if (AColLine < 0) or (AColLine >= Length(FColLines)) then
  begin
    Exit;
  end;

  var LNode := FColLines[AColLine].Node;

  while Assigned(LNode) do
  begin
    if LNode.MeasureIndex >= 0 then
    begin
      Result := LNode.MeasureIndex;
      Exit;
    end;

    LNode := LNode.Parent;
  end;
end;

function TPivotEngine.PassesReportFilters(ARow: Integer; const AFilters: TArray<TReportFilter>): Boolean;
begin
  Result := True;

  for var I := 0 to High(AFilters) do
  begin
    var LText := CaptionOfValue(FSource.GetValue(ARow, AFilters[I].FieldIndex));

    // 주의: 판정은 여전히 TStringList.IndexOf 가 한다(대소문자 무시·CaseSensitive 설정을 그대로
    //   따르도록). 해시로 바꾼 것은 「같은 캡션을 또 묻지 않는 것」뿐이다 — 필터 필드의
    //   서로 다른 값은 행 수보다 훨씬 적다.
    var LPass: Boolean;
    if not AFilters[I].Memo.TryGetValue(LText, LPass) then
    begin
      LPass := AFilters[I].Values.IndexOf(LText) >= 0;
      AFilters[I].Memo.Add(LText, LPass);
    end;

    if not LPass then
    begin
      Result := False;
      Exit;
    end;
  end;
end;

function TPivotEngine.PathOfNode(ANode: TPivotAxisNode): string;
begin
  if (not Assigned(ANode)) or (ANode.Level < 0) then
  begin
    Result := '';
    Exit;
  end;

  if (not Assigned(ANode.Parent)) or (ANode.Parent.Level < 0) then
  begin
    Result := ANode.Caption;
    Exit;
  end;

  Result := PathOfNode(ANode.Parent) + #1 + ANode.Caption;
end;

function TPivotEngine.PrepareReportFilters: TArray<TReportFilter>;
begin
  Result := nil;

  for var LField in FFields.FieldsInArea(pvaFilter) do
  begin
    { FilterValues 가 비어 있으면 전체 허용 }
    if LField.FilterValues.Count = 0 then
    begin
      Continue;
    end;

    var LIdx := FSource.IndexOfField(LField.FieldName);
    if LIdx < 0 then
    begin
      Continue;
    end;

    var LFilter: TReportFilter;
    LFilter.FieldIndex := LIdx;
    LFilter.Values := LField.FilterValues;
    LFilter.Memo := TDictionary<string, Boolean>.Create;
    Result := Result + [LFilter];
  end;
end;
function TPivotEngine.ProfileField(AFieldIndex: Integer): TPivotFieldProfile;
begin
  Result := Default(TPivotFieldProfile);

  if (not Assigned(FSource)) or (AFieldIndex < 0) or (AFieldIndex >= FSource.FieldCount) then
  begin
    Exit;
  end;

  if FFieldProfiles.TryGetValue(AFieldIndex, Result) then
  begin
    Exit;
  end;

  { 순수 메모리 스캔이다 — 세 소스(배열·데이터셋·SQL) 모두 자체 버퍼를 갖고 있어
    이 스캔이 DB 나 외부로 추가 질의를 내보내지 않는다. }
  var LDistinctSeen := TDictionary<string, Boolean>.Create;
  try
    var LSamples: TArray<string>;
    var LNullCount := 0;
    var LTruncated := False;
    var LRowLimit := FSource.RowCount;

    if (FProfileRowLimit > 0) and (LRowLimit > FProfileRowLimit) then
    begin
      LRowLimit := FProfileRowLimit;
      { 행 상한에 걸리면 나머지 행은 보지 못했으므로 조사 자체가 불완전하다 —
        고유값 상한과 무관하게 하한으로 취급한다 }
      LTruncated := True;
    end;

    for var I := 0 to LRowLimit - 1 do
    begin
      var LValue := FSource.GetValue(I, AFieldIndex);

      if VarIsNull(LValue) or VarIsEmpty(LValue) then
      begin
        { NULL 은 고유값으로 세지 않는다 — NullCount 로만 집계한다 }
        Inc(LNullCount);
        Continue;
      end;

      { 캡션 변환은 축 캡션과 같은 규칙을 쓴다 — CaptionOfValue 재사용 }
      var LCaption := CaptionOfValue(LValue);

      if LDistinctSeen.ContainsKey(LCaption) then
      begin
        Continue;
      end;

      if (FProfileDistinctLimit > 0) and (LDistinctSeen.Count >= FProfileDistinctLimit) then
      begin
        LTruncated := True;
        Break;
      end;

      LDistinctSeen.Add(LCaption, True);

      if Length(LSamples) < PIVOT_PROFILE_SAMPLE_LIMIT then
      begin
        { 표본은 등장 순서대로 앞에서 채운다 }
        LSamples := LSamples + [LCaption];
      end;
    end;

    Result.DistinctCount := LDistinctSeen.Count;
    Result.NullCount := LNullCount;
    Result.Samples := LSamples;
    Result.Truncated := LTruncated;
    Result.Valid := True;
  finally
    LDistinctSeen.Free;
  end;

  FFieldProfiles.AddOrSetValue(AFieldIndex, Result);
end;

function TPivotEngine.RankAt(ARowLine, AColLine: Integer): Variant;
begin
  Result := Null;

  if (ARowLine < 0) or (ARowLine >= Length(FRowLines)) then
  begin
    Exit;
  end;

  if (AColLine < 0) or (AColLine >= Length(FColLines)) then
  begin
    Exit;
  end;

  { (라인 인덱스, 원값) 쌍을 모은다 — 소계·총합계·Null 라인은 곧바로 Null 로 캐시해 두고
    순위 대상에서 뺀다 }
  var LEntries := TList<TPair<Integer, Variant>>.Create;
  try
    for var I := 0 to High(FRowLines) do
    begin
      var LKey := (Int64(I) shl 32) or Int64(AColLine);

      if FRowLines[I].Node.IsTotal then
      begin
        FShowAsCache.AddOrSetValue(LKey, Null);
        Continue;
      end;

      var LRaw := GetRawValue(I, AColLine);

      if VarIsNull(LRaw) or VarIsEmpty(LRaw) then
      begin
        FShowAsCache.AddOrSetValue(LKey, Null);
        Continue;
      end;

      LEntries.Add(TPair<Integer, Variant>.Create(I, LRaw));
    end;

    { 값 내림차순 정렬 — 동점은 같은 순위, 다음 순위는 건너뛴다(1, 1, 3) }
    LEntries.Sort(TComparer<TPair<Integer, Variant>>.Construct(
      function(const ALeft, ARight: TPair<Integer, Variant>): Integer
      begin
        Result := ComparePivotNumbers(ARight.Value, ALeft.Value);
      end));

    var LRank := 0;
    var LPrevValue: Variant := 0;
    var LHasPrev := False;

    for var I := 0 to LEntries.Count - 1 do
    begin
      var LEntry := LEntries[I];

      var LTie := LHasPrev;
      if LTie then
      begin
        LTie := if VarIsCustom(LEntry.Value) then LEntry.Value = LPrevValue
          else System.Math.SameValue(Double(LEntry.Value), Double(LPrevValue));
      end;

      if not LTie then
      begin
        LRank := I + 1;
      end;

      var LKey := (Int64(LEntry.Key) shl 32) or Int64(AColLine);
      FShowAsCache.AddOrSetValue(LKey, LRank);
      LPrevValue := LEntry.Value;
      LHasPrev := True;
    end;
  finally
    LEntries.Free;
  end;

  var LResultKey := (Int64(ARowLine) shl 32) or Int64(AColLine);
  FShowAsCache.TryGetValue(LResultKey, Result);
end;

procedure TPivotEngine.AutoLayout;
type
  TCandidate = record
    Index: Integer;
    Kind: TPivotFieldKind;
    Distinct: Integer;
  end;
begin
  if not Assigned(FSource) then
  begin
    Exit;
  end;

  { 이미 사람이(또는 코드가) 배치해 두었으면 건드리지 않는다. }
  for var I := 0 to FFields.Count - 1 do
  begin
    if FFields[I].Area <> pvaNone then
    begin
      Exit;
    end;
  end;

  var LRows := FSource.RowCount;
  if LRows = 0 then
  begin
    Exit;
  end;

  var LDims: TArray<TCandidate>;
  var LDates: TArray<TCandidate>;
  var LMeasures: TArray<TCandidate>;

  for var I := 0 to FSource.FieldCount - 1 do
  begin
    var LProfile := ProfileField(I);
    if not LProfile.Valid then
    begin
      Continue;
    end;

    var LCand: TCandidate;
    LCand.Index := I;
    LCand.Kind := FSource.Field(I).Kind;
    LCand.Distinct := LProfile.DistinctCount;

    { ①식별자 — 고유값이 행 수의 8할을 넘으면 묶어도 한 줄씩이라 표가 되지 않는다.
      주의: Truncated 면 DistinctCount 는 하한이므로 그것만으로도 판정에 충분하다. }
    if (not LProfile.Truncated) and (LRows > 4) and (LCand.Distinct > (LRows * 4) div 5) then
    begin
      { 숫자면 값으로는 여전히 쓸 만하다(금액·수량이 대개 여기 든다). }
      if LCand.Kind in [pfkNumber, pfkCurrency, pfkDecimal] then
      begin
        LMeasures := LMeasures + [LCand];
      end;

      Continue;
    end;

    case LCand.Kind of
      pfkDate:
        begin
          LDates := LDates + [LCand];
        end;
      pfkNumber, pfkCurrency:
        begin
          { ③고유값이 적은 숫자는 코드다 — 합계를 내면 뜻이 없다. }
          if LCand.Distinct <= 24 then
          begin
            LDims := LDims + [LCand];
          end
          else
          begin
            LMeasures := LMeasures + [LCand];
          end;
        end;
    else
      begin
        LDims := LDims + [LCand];
      end;
    end;
  end;

  { 고유값이 적은 것부터 — 축에는 값이 적은 쪽이 읽기 쉽다. }
  for var I := 0 to High(LDims) - 1 do
  begin
    for var J := 0 to High(LDims) - 1 - I do
    begin
      if LDims[J].Distinct > LDims[J + 1].Distinct then
      begin
        var LTmp := LDims[J];
        LDims[J] := LDims[J + 1];
        LDims[J + 1] := LTmp;
      end;
    end;
  end;

  BeginUpdate;
  try
    { ⑤행에 최대 2개. }
    var LRowsUsed := 0;
    for var I := 0 to High(LDims) do
    begin
      if LRowsUsed >= 2 then
      begin
        Break;
      end;

      var LField := FFields.Add;
      LField.FieldName := FSource.Field(LDims[I].Index).Name;
      LField.Area := pvaRow;
      Inc(LRowsUsed);
    end;

    { ②날짜가 있으면 열, 없으면 남은 차원 하나를 열로. }
    if Length(LDates) > 0 then
    begin
      var LField := FFields.Add;
      LField.FieldName := FSource.Field(LDates[0].Index).Name;
      LField.Area := pvaColumn;
    end
    else
    if High(LDims) >= LRowsUsed then
    begin
      var LField := FFields.Add;
      LField.FieldName := FSource.Field(LDims[LRowsUsed].Index).Name;
      LField.Area := pvaColumn;
    end;

    { ④값 — 최대 2개까지. }
    var LValuesUsed := 0;
    for var I := 0 to High(LMeasures) do
    begin
      if LValuesUsed >= 2 then
      begin
        Break;
      end;

      var LField := FFields.Add;
      LField.FieldName := FSource.Field(LMeasures[I].Index).Name;
      LField.Area := pvaValue;
      LField.Aggregate := pvgSum;
      Inc(LValuesUsed);
    end;

    { ⑥값이 없으면 개수라도 낸다 — 빈 칸만 있는 표보다 낫다. }
    if (LValuesUsed = 0) and (LRowsUsed > 0) then
    begin
      var LField := FFields.Add;
      LField.FieldName := FSource.Field(LDims[0].Index).Name;
      LField.Area := pvaValue;
      LField.Aggregate := pvgCount;
    end;
  finally
    EndUpdate;
  end;
end;

procedure TPivotEngine.RebuildCube;
begin
  { 재진입 가드 — RebuildLayout 과 플래그를 공유한다. 이 함수 안에서 RebuildLayout 을
    부르는 경로는 없으므로 문제되지 않는다. EndUpdate 가 두 함수를 연달아 부를 때는
    각 호출이 자신의 finally 에서 플래그를 풀고 돌아오므로 다음 호출이 정상 진입한다.
    가드가 트립되면(주로 OnChanged 핸들러가 동기적으로 재계산을 다시 요청하는 경우)
    호출부가 알 수 있도록 로그를 남긴다 — 아무 흔적 없이 사라지지 않게 한다 }
  if FInRebuild then
  begin
    TLog.Instance.Debug('재계산 재진입 차단 — 호출이 무시됨(RebuildCube)', 'PIVOT');
    Exit;
  end;

  { DoChanged 는 FInRebuild 가 풀린 뒤(가드 밖)에서 발생시킨다 — OnChanged 핸들러가
    동기적으로 RebuildCube/RebuildLayout 을 다시 호출하는 흔한 패턴(변경을 보고 다시
    계산)을 이 가드가 삼켜버리지 않게 하기 위함이다. 실제로 재계산이 수행된 경우에만
    아래에서 LDidWork 를 True 로 남긴다. 지연(BeginUpdate)·취소·상한 예외 경로는 try
    안에서 곧바로 Exit/raise 하므로 이 값을 결코 읽지 않는다(초기값을 미리 지정하면
    "쓰고 안 읽는 대입"으로 힌트가 나므로 선언만 해 둔다) }
  var LDidWork: Boolean;
  var LFilters: TArray<TReportFilter> := nil;
  FInRebuild := True;
  try
    if FUpdateCount > 0 then
    begin
      FPendingCube := True;
      Exit;
    end;

    FPendingCube := False;
    ClearCube;
    Inc(FRebuildCubeCount);

    if Assigned(FSource) then
    begin
      FMeasureFields := FFields.FieldsInArea(pvaValue);
      FCubeRowFields := FFields.FieldsInArea(pvaRow);
      FCubeColFields := FFields.FieldsInArea(pvaColumn);
      FCubeBuilt := True;

      // 주의: 필드 이름 → 원본 인덱스는 루프 밖에서 한 번만 푼다. IndexOfField 는 이름 선형 비교라
      //   행마다 부르면 (행 수 × 필드 수 × 원본 필드 수) 번 SameText 가 돈다.
      var LRowIndexes := ResolveFieldIndexes(FFields.FieldsInArea(pvaRow));
      var LColIndexes := ResolveFieldIndexes(FFields.FieldsInArea(pvaColumn));
      var LMeasureIndexes := ResolveFieldIndexes(FMeasureFields);
      LFilters := PrepareReportFilters;

      { 측정별 누적기 준비 — 값 종류는 원본 필드에서 가져온다 }
      for var I := 0 to High(FMeasureFields) do
      begin
        var LIdx := LMeasureIndexes[I];
        var LKind := pfkNumber;
        if LIdx >= 0 then
        begin
          LKind := FSource.Field(LIdx).Kind;
        end;

        FStores.Add(TMeasureStore.Create(LKind));
      end;

      var LTotalRows := FSource.RowCount;
      var LLastPercent := -1;
      var LCancelled := False;

      { 원본을 한 번만 순회 }
      for var LRow := 0 to LTotalRows - 1 do
      begin
        if Assigned(FOnProgress) then
        begin
          { 1% 단위로만 알린다 — 매 행마다 부르면 그 자체가 병목이 된다.
            행 수가 100 미만이면 매 행이 1% 이상이라 자연스럽게 매 행 호출된다 }
          var LPercent := (LRow + 1) * 100 div LTotalRows;

          if LPercent <> LLastPercent then
          begin
            LLastPercent := LPercent;

            if DoProgress(LPercent) then
            begin
              LCancelled := True;
              Break;
            end;
          end;
        end;

        if not PassesReportFilters(LRow, LFilters) then
        begin
          Continue;
        end;

        var LRowValues := ValuesOf(LRow, LRowIndexes);
        var LColValues := ValuesOf(LRow, LColIndexes);
        var LRowKey := LeafKeyOf(LRowValues);
        var LColKey := LeafKeyOf(LColValues);
        var LPrevRowCount := FRowLeafCount;
        var LPrevColCount := FColLeafCount;
        var LRowLeaf := EnsureLeaf(FRowLeafMap, LRowKey, FRowLeafCount);
        var LColLeaf := EnsureLeaf(FColLeafMap, LColKey, FColLeafCount);

        if LRowLeaf = LPrevRowCount then
        begin
          { 새로 생긴 행 leaf — 축 트리 구성에 쓸 값 배열을 보관한다.
            배로 늘리고 루프가 끝난 뒤 개수에 맞춰 자른다(leaf 마다 +1 재할당 방지) }
          if FRowLeafCount > Length(FRowLeafValues) then
          begin
            SetLength(FRowLeafValues, Max(16, Length(FRowLeafValues) * 2));
          end;

          FRowLeafValues[LRowLeaf] := LRowValues;
        end;

        if LColLeaf = LPrevColCount then
        begin
          if FColLeafCount > Length(FColLeafValues) then
          begin
            SetLength(FColLeafValues, Max(16, Length(FColLeafValues) * 2));
          end;

          FColLeafValues[LColLeaf] := LColValues;
        end;

        var LSlot := SlotOf(LRowLeaf, LColLeaf);

        if FDrillThroughEnabled then
        begin
          { 슬롯당 기여 원본 행 인덱스를 모은다. 원본 행 하나는 정확히 하나의 슬롯에
            속하므로(슬롯 안에서는 여러 행이 모일 수 있다), 전체 저장량은 원본 행
            수만큼의 Integer 뿐이다 }
          while FSlotRows.Count <= LSlot do
          begin
            FSlotRows.Add(TList<Integer>.Create);
          end;

          FSlotRows[LSlot].Add(LRow);
        end;

        for var M := 0 to High(FMeasureFields) do
        begin
          var LIdx := LMeasureIndexes[M];
          if LIdx < 0 then
          begin
            Continue;
          end;

          var LValue := FSource.GetValue(LRow, LIdx);
          if VarIsNull(LValue) or VarIsEmpty(LValue) then
          begin
            Continue;
          end;

          FStores[M].Accumulate(LSlot, LValue);
        end;
      end;

      SetLength(FRowLeafValues, FRowLeafCount);
      SetLength(FColLeafValues, FColLeafCount);

      if LCancelled then
      begin
        { 사용자 취소는 오류가 아니다 — 큐브를 빈 상태로 되돌리고 조용히 빠져나온다 }
        ClearCube;
        TLog.Instance.Debug('큐브 재구성이 사용자 요청으로 취소되었습니다', 'PIVOT');
        Exit;
      end;
    end;

    { 축 항목 상한 — 행 축·열 축 각각의 leaf 수에 대한 상한이지 둘의 곱이 아니다.
      조용히 잘라내지 않고 예외를 던지되, 던지기 전에 큐브를 정리된 상태로 되돌려
      반쯤 만들어진 큐브가 남지 않게 한다. 0 이하면 상한 없음이다 }
    if (FMaxAxisItems > 0) and (FRowLeafCount > FMaxAxisItems) then
    begin
      var LCount := FRowLeafCount;
      var LMax := FMaxAxisItems;
      ClearCube;
      TLog.Instance.Warn(Format('행 축 leaf 수 상한 초과 — %d개(상한 %d)', [LCount, LMax]), 'PIVOT');
      raise EPivotError.CreateFmt(
        '행 축의 항목이 너무 많습니다(%d개, 상한 %d). 필드를 줄이거나 필터를 추가하세요.',
        [LCount, LMax]);
    end;

    if (FMaxAxisItems > 0) and (FColLeafCount > FMaxAxisItems) then
    begin
      var LCount := FColLeafCount;
      var LMax := FMaxAxisItems;
      ClearCube;
      TLog.Instance.Warn(Format('열 축 leaf 수 상한 초과 — %d개(상한 %d)', [LCount, LMax]), 'PIVOT');
      raise EPivotError.CreateFmt(
        '열 축의 항목이 너무 많습니다(%d개, 상한 %d). 필드를 줄이거나 필터를 추가하세요.',
        [LCount, LMax]);
    end;

    TLog.Instance.Debug(Format('큐브 재구성 — 행 leaf %d, 열 leaf %d, 슬롯 %d',
      [FRowLeafCount, FColLeafCount, FSlotCount]), 'PIVOT');

    LDidWork := True;
  finally
    ReleaseReportFilters(LFilters);
    FInRebuild := False;
  end;

  if LDidWork then
  begin
    DoChanged;
  end;
end;

procedure TPivotEngine.RebuildLayout;
begin
  { 주의: 배치는 큐브를 만들 때의 필드 구성을 전제로 한다(leaf 값 배열의 길이가 그때의 필드 수다). 그 뒤에 행·열·
    값 필드를 더하거나 옮겼는데 배치만 다시 짜면 배열을 범위 밖으로 읽는다 — 구성이 달라졌으면 큐브부터 다시 만든다. }
  if FCubeBuilt and (not FInRebuild) and (FUpdateCount = 0) and not CubeMatchesFields then
  begin
    RebuildCube;
  end;

  { 재진입 가드 — RebuildCube 와 플래그를 공유한다(자세한 내용은 RebuildCube 주석 참조).
    가드가 트립되면 호출부가 알 수 있도록 로그를 남긴다 }
  if FInRebuild then
  begin
    TLog.Instance.Debug('재계산 재진입 차단 — 호출이 무시됨(RebuildLayout)', 'PIVOT');
    Exit;
  end;

  { DoChanged 를 가드 밖(FInRebuild 해제 이후)에서 발생시키는 이유·LDidWork 를 초기값
    없이 선언하는 이유는 RebuildCube 의 동일한 주석을 참조 }
  var LDidWork: Boolean;
  FInRebuild := True;
  try
    if FUpdateCount > 0 then
    begin
      FPendingLayout := True;
      Exit;
    end;

    FPendingLayout := False;
    FreeAndNil(FRowRoot);
    FreeAndNil(FColRoot);
    FCellCache.Clear;
    FShowAsCache.Clear;
    FRowTotalCache.Clear;
    FColTotalCache.Clear;
    FGrandTotalCache.Clear;
    SetLength(FColMasks, 0);
    SetLength(FRowLines, 0);
    SetLength(FColLines, 0);

    FRowRoot := TPivotAxisNode.Create;
    FRowRoot.Level := -1;
    FColRoot := TPivotAxisNode.Create;
    FColRoot.Level := -1;

    var LRowFields := FFields.FieldsInArea(pvaRow);
    var LColFields := FFields.FieldsInArea(pvaColumn);

    BuildAxisTree(FRowRoot, LRowFields, FRowLeafValues, FRowLeafCount, True);
    BuildAxisTree(FColRoot, LColFields, FColLeafValues, FColLeafCount, False);

    if MeasureCount > 1 then
    begin
      AttachMeasureLevel(FColRoot);
    end;

    { RebuildLayout 이 트리를 새로 만들면 노드 객체가 통째로 바뀌므로, 경로 기반
      접힘 목록으로 이전 Expanded 상태를 되살린다(목록에 없으면 DefaultExpanded) }
    ApplyCollapsedState(FRowRoot, FCollapsedRowPaths, FExpandedRowPaths);
    ApplyCollapsedState(FColRoot, FCollapsedColPaths, FExpandedColPaths);

    FlattenAxis(FRowRoot, FRowLines);
    FlattenAxis(FColRoot, FColLines);

    { 열 라인마다 열 마스크를 한 번만 만들어 보관한다 — 셀마다 새로 만들지 않는다 }
    SetLength(FColMasks, Length(FColLines));

    for var I := 0 to High(FColLines) do
    begin
      var LMask: TArray<Boolean>;
      SetLength(LMask, FColLeafCount);

      for var LLeaf in FColLines[I].Node.Leaves do
      begin
        LMask[LLeaf] := True;
      end;

      FColMasks[I] := LMask;
    end;

    LDidWork := True;
  finally
    FInRebuild := False;
  end;

  if LDidWork then
  begin
    DoChanged;
  end;
end;

procedure TPivotEngine.RecomputeLeaves(ANode: TPivotAxisNode);
begin
  var LLeaves := TList<Integer>.Create;
  try
    for var LChild in ANode.Children do
    begin
      LLeaves.AddRange(LChild.Leaves);
    end;

    ANode.Leaves := LLeaves.ToArray;
  finally
    LLeaves.Free;
  end;
end;

procedure TPivotEngine.ReleaseReportFilters(var AFilters: TArray<TReportFilter>);
begin
  for var I := 0 to High(AFilters) do
  begin
    FreeAndNil(AFilters[I].Memo);
  end;

  AFilters := nil;
end;

function TPivotEngine.ResolveFieldIndexes(const AFields: TArray<TPivotField>): TArray<Integer>;
begin
  SetLength(Result, Length(AFields));

  for var I := 0 to High(AFields) do
  begin
    Result[I] := FSource.IndexOfField(AFields[I].FieldName);
  end;
end;

function TPivotEngine.RowLine(AIndex: Integer): TPivotAxisLine;
begin
  Result := FRowLines[AIndex];
end;

function TPivotEngine.RowTotalValue(ARowLine, AMeasure: Integer): Variant;
begin
  Result := Null;

  if (ARowLine < 0) or (ARowLine >= Length(FRowLines)) then
  begin
    Exit;
  end;

  { AColLine 은 이 캐시 키에 넣지 않는다 — 행 총합은 열과 무관하므로, 키를
    (ARowLine, AMeasure) 로 잡아야 넓은 열 구성에서 같은 행(특히 Leaves 가 전체 leaf 인
    총합계·소계 행)을 열마다 반복 집계하지 않고 그 행의 모든 열이 결과를 공유한다 }
  var LKey := (Int64(ARowLine) shl 32) or Int64(AMeasure);

  if FRowTotalCache.TryGetValue(LKey, Result) then
  begin
    Exit;
  end;

  var LAllColMask: TArray<Boolean>;
  SetLength(LAllColMask, FColLeafCount);

  for var I := 0 to FColLeafCount - 1 do
  begin
    LAllColMask[I] := True;
  end;

  Result := Aggregate(AMeasure, FRowLines[ARowLine].Node.Leaves, LAllColMask);
  FRowTotalCache.AddOrSetValue(LKey, Result);
end;

function TPivotEngine.RunningTotalAt(ARowLine, AColLine: Integer): Variant;
begin
  Result := Null;

  if (ARowLine < 0) or (ARowLine >= Length(FRowLines)) then
  begin
    Exit;
  end;

  if (AColLine < 0) or (AColLine >= Length(FColLines)) then
  begin
    Exit;
  end;

  var LMeasure := MeasureOfColLine(AColLine);

  if (LMeasure < 0) or (LMeasure >= FStores.Count) then
  begin
    Exit;
  end;

  var LIsCurrency := FStores[LMeasure].IsCurrency;
  var LIsDecimal := FStores[LMeasure].IsDecimal;
  var LSumC: Currency := 0;
  var LSumD: Variant := 0;
  var LSumF: Double := 0;
  var LSumI: Int64 := 0;
  var LIsWhole := True;

  { 같은 열의 leaf 행 라인만 축 순서대로 훑어 누적한다. 소계·총합계 라인은 누계 대상에서
    빼고 원값을 그대로 캐시해 둔다. 한 번의 호출로 그 열 전체를 채우므로, 행마다 따로
    호출하면 O(N^2) 이 되는 것을 막는다 }
  for var I := 0 to High(FRowLines) do
  begin
    var LKey := (Int64(I) shl 32) or Int64(AColLine);

    if FRowLines[I].Node.IsTotal then
    begin
      FShowAsCache.AddOrSetValue(LKey, GetRawValue(I, AColLine));
      Continue;
    end;

    var LRaw := GetRawValue(I, AColLine);

    if not (VarIsNull(LRaw) or VarIsEmpty(LRaw)) then
    begin
      if LIsDecimal then
      begin
        LSumD := LSumD + LRaw;
      end
      else
      if LIsCurrency then
      begin
        LSumF := LSumF + Double(LRaw);
        // 넘친 합은 실수로 온다(CurrencySum) — 그러면 누계도 실수다.
        if VarIsType(LRaw, varCurrency) or (System.Abs(LSumF) < 900000000000000.0) then
        begin
          var LValue: Currency := LRaw;
          LSumC := LSumC + LValue;
        end;
      end
      else
      begin
        var LValue: Double := LRaw;
        LSumF := LSumF + LValue;
        // 15자리까지의 정수는 Double 로, 그보다 긴 정수는 Int64 로 온다(WholeOr).
        LIsWhole := LIsWhole and (VarIsType(LRaw, varInt64) or ((System.Abs(LValue) < CLongWhole) and (Frac(LValue) = 0)));
        if LIsWhole then
        begin
          LSumI := AddWhole(LSumI, if VarIsType(LRaw, varInt64) then Int64(LRaw) else Trunc(LValue));
        end;
      end;
    end;

    var LRunning: Variant;

    if LIsDecimal then
    begin
      LRunning := LSumD;
    end
    else
    if LIsCurrency then
    begin
      LRunning := CurrencySum(LSumC, LSumF);
    end
    else
    begin
      LRunning := WholeOr(LSumF, LSumI, LIsWhole);
    end;

    FShowAsCache.AddOrSetValue(LKey, LRunning);
  end;

  var LResultKey := (Int64(ARowLine) shl 32) or Int64(AColLine);
  FShowAsCache.TryGetValue(LResultKey, Result);
end;

procedure TPivotEngine.SetDrillThroughEnabled(const AValue: Boolean);
begin
  if FDrillThroughEnabled = AValue then
  begin
    Exit;
  end;

  FDrillThroughEnabled := AValue;

  if not FDrillThroughEnabled then
  begin
    { 끄는 순간 이미 모아 둔 슬롯별 원본 행 인덱스를 즉시 해제해 메모리를 돌려준다 }
    FSlotRows.Clear;
  end;
end;

procedure TPivotEngine.SetLineExpanded(const ALines: TArray<TPivotAxisLine>; ACollapsedPaths: TStringList;
  ALine: Integer; AExpanded: Boolean);
begin
  if (ALine < 0) or (ALine >= Length(ALines)) then
  begin
    Exit;
  end;

  var LTarget := ToggleTargetOf(ALines[ALine].Node);

  if not Assigned(LTarget) then
  begin
    Exit;
  end;

  SetNodeExpanded(LTarget, ACollapsedPaths = FCollapsedRowPaths, AExpanded);
end;

procedure TPivotEngine.SetNodeExpanded(ANode: TPivotAxisNode; AIsRowAxis, AExpanded: Boolean);
begin
  // 접고 펼 수 있는 것은 자식이 있는 진짜 그룹뿐이다(축의 내부 루트는 아니다).
  if (not Assigned(ANode)) or (ANode.Level < 0) or (ANode.Children.Count = 0) then
  begin
    Exit;
  end;

  var LTarget := ANode;
  LTarget.Expanded := AExpanded;
  var LPath := PathOfNode(LTarget);

  var ACollapsedPaths := FCollapsedColPaths;
  var LExpandedPaths := FExpandedColPaths;
  if AIsRowAxis then
  begin
    ACollapsedPaths := FCollapsedRowPaths;
    LExpandedPaths := FExpandedRowPaths;
  end;

  if AExpanded then
  begin
    var LIndex := ACollapsedPaths.IndexOf(LPath);

    if LIndex >= 0 then
    begin
      ACollapsedPaths.Delete(LIndex);
    end;

    LExpandedPaths.Add(LPath);
  end
  else
  begin
    var LIndex := LExpandedPaths.IndexOf(LPath);

    if LIndex >= 0 then
    begin
      LExpandedPaths.Delete(LIndex);
    end;

    ACollapsedPaths.Add(LPath);
  end;

  RebuildLayout;
end;

procedure TPivotEngine.SetSource(const AValue: IPivotDataSource);
begin
  if FSource = AValue then
  begin
    Exit;
  end;

  FSource := AValue;
  ClearCube;

  { 필드 프로파일 캐시는 원본이 바뀔 때만 무효화한다. ClearCube 는 RebuildCube 시작
    시에도 호출되는데, RebuildCube/RebuildLayout 은 이미 배치된 필드만 재계산할 뿐
    Source 자체를 다시 읽지 않으므로(원본이 그대로다) 그 안에서 프로파일 캐시까지
    비우면 매 RebuildCube 마다 헛되이 재스캔하게 된다 — 그래서 ClearCube 안이 아니라
    여기서만 비운다. }
  FFieldProfiles.Clear;
end;

function TPivotEngine.SlotOf(ARowLeaf, AColLeaf: Integer): Integer;
begin
  var LKey := (UInt64(ARowLeaf) shl 32) or UInt64(AColLeaf);

  if FSlotMap.TryGetValue(LKey, Result) then
  begin
    Exit;
  end;

  Result := FSlotCount;
  Inc(FSlotCount);
  FSlotMap.Add(LKey, Result);

  for var LStore in FStores do
  begin
    LStore.Grow(FSlotCount);
  end;

  while FRowLeafSlots.Count <= ARowLeaf do
  begin
    FRowLeafSlots.Add(TList<TSlotRef>.Create);
  end;

  var LRef: TSlotRef;
  LRef.ColLeaf := AColLeaf;
  LRef.Slot := Result;
  FRowLeafSlots[ARowLeaf].Add(LRef);
end;

{ 축 레이블 둘을 견준다. 둘 다 숫자로 읽히면 수로, 둘 다 날짜로 읽히면 날짜로, 아니면 글자로 견준다.
  주의: 글자로만 견주면 숫자 축이 1, 10, 11, 12, 2 … 로, 날짜 축이 지역 날짜 표기의 글자 순으로 선다. }
function ComparePivotLabels(const ALeft, ARight: string): Integer;
begin
  var LLeftNumber, LRightNumber: Double;
  if TryReadNumber(ALeft, LLeftNumber) and TryReadNumber(ARight, LRightNumber) then
  begin
    // 15자리를 넘는 수 둘은 Double 로 같아 보일 수 있다 — 그때만 끝자리까지 견준다.
    Result := System.Math.CompareValue(LLeftNumber, LRightNumber);
    var LLeftExact, LRightExact: TDecimal;
    if (Result = 0) and TryReadNumber(ALeft, LLeftExact) and TryReadNumber(ARight, LRightExact) then
    begin
      Result := TDecimal.Compare(LLeftExact, LRightExact);
    end;

    Exit;
  end;

  var LLeftDate, LRightDate: TDateTime;
  if TryStrToDateTime(ALeft, LLeftDate) and TryStrToDateTime(ARight, LRightDate) then
  begin
    Exit(System.Math.CompareValue(Double(LLeftDate), Double(LRightDate)));
  end;

  Result := CompareText(ALeft, ARight);
end;

procedure TPivotEngine.SortAxisChildren(AChildren: TObjectList<TPivotAxisNode>; AField: TPivotField;
  AIsRowAxis: Boolean);
var
  { 정렬 비교자(익명 메서드)가 캡처하므로 var 블록으로 선언한다 }
  LDescending: Boolean;
  LUseValue: Boolean;
  LKeys: TArray<string>;
  LValues: TArray<Variant>;
  LHasValues: TArray<Boolean>;
begin
  if AField.SortKind = pskNone then
  begin
    { 정렬하지 않는다 — 원본 등장 순서를 그대로 유지한다 }
    Exit;
  end;

  if AChildren.Count < 2 then
  begin
    Exit;
  end;

  LUseValue := (AField.SortKind = pskValueAsc) or (AField.SortKind = pskValueDesc);

  if LUseValue and ((AField.SortMeasure < 0) or (AField.SortMeasure >= MeasureCount)) then
  begin
    { SortMeasure 가 범위를 벗어나면 정렬을 무시하고 기존 순서를 유지한다(예외가 아니다) }
    Exit;
  end;

  LDescending := (AField.SortKind = pskLabelDesc) or (AField.SortKind = pskValueDesc);

  SetLength(LKeys, AChildren.Count);
  SetLength(LValues, AChildren.Count);
  SetLength(LHasValues, AChildren.Count);

  for var I := 0 to AChildren.Count - 1 do
  begin
    if LUseValue then
    begin
      var LRaw := AxisNodeMeasureValue(AChildren[I], AField.SortMeasure, AIsRowAxis);
      LHasValues[I] := not (VarIsNull(LRaw) or VarIsEmpty(LRaw));

      if LHasValues[I] then
      begin
        LValues[I] := LRaw;
      end
      else
      begin
        LValues[I] := 0;
      end;
    end
    else
    begin
      LKeys[I] := AChildren[I].Caption;
      LHasValues[I] := True;
    end;
  end;

  var LOrder: TArray<Integer>;
  SetLength(LOrder, AChildren.Count);

  for var I := 0 to AChildren.Count - 1 do
  begin
    LOrder[I] := I;
  end;

  TArray.Sort<Integer>(LOrder, TComparer<Integer>.Construct(
    function(const ALeft, ARight: Integer): Integer
    begin
      if LUseValue then
      begin
        { Null 집계값은 오름차순·내림차순 관계없이 항상 맨 뒤로 보낸다 }
        if LHasValues[ALeft] <> LHasValues[ARight] then
        begin
          if LHasValues[ALeft] then
          begin
            Result := -1;
          end
          else
          begin
            Result := 1;
          end;

          Exit;
        end;

        if LHasValues[ALeft] then
        begin
          if LDescending then
          begin
            Result := ComparePivotNumbers(LValues[ARight], LValues[ALeft]);
          end
          else
          begin
            Result := ComparePivotNumbers(LValues[ALeft], LValues[ARight]);
          end;
        end
        else
        begin
          Result := 0;
        end;
      end
      else
      begin
        if LDescending then
        begin
          Result := ComparePivotLabels(LKeys[ARight], LKeys[ALeft]);
        end
        else
        begin
          Result := ComparePivotLabels(LKeys[ALeft], LKeys[ARight]);
        end;
      end;

      { 동점이면 원래 인덱스로 승부한다 — TList.Sort/TArray.Sort 는 안정 정렬이 아니므로
        이 tie-breaker 가 없으면 동점 항목의 순서가 호출마다 흔들릴 수 있다 }
      if Result = 0 then
      begin
        Result := ALeft - ARight;
      end;
    end));

  { 정렬된 순서대로 다시 채운다. Extract 대신 OwnsObjects 를 잠시 꺼서 Clear 가 노드를
    해제하지 않게 한다 — 노드 소유권은 그대로 AChildren 이 유지한다 }
  var LOriginal := AChildren.ToArray;
  var LOwnsObjects := AChildren.OwnsObjects;
  AChildren.OwnsObjects := False;
  try
    AChildren.Clear;

    for var LIndex in LOrder do
    begin
      AChildren.Add(LOriginal[LIndex]);
    end;
  finally
    AChildren.OwnsObjects := LOwnsObjects;
  end;
end;

function TPivotEngine.ToggleTargetOf(ANode: TPivotAxisNode): TPivotAxisNode;
begin
  Result := ANode;

  { 진짜 leaf(자식 없음)는 접고 펼 대상이 될 수 없다 — 부모로 한 단계 올라간다.
    이미 접혀 있는 노드는 자식이 있으므로(Children.Count > 0) 그대로 자기 자신이 대상이다 }
  if Assigned(Result) and (Result.Children.Count = 0) then
  begin
    Result := Result.Parent;
  end;

  { 축의 내부 루트(Level < 0)에 닿았거나 여전히 자식이 없으면 접고 펼 대상이 없다 }
  if Assigned(Result) and ((Result.Level < 0) or (Result.Children.Count = 0)) then
  begin
    Result := nil;
  end;
end;

function TPivotEngine.ValueFilterPasses(const AValue: Variant; AFilter: TPivotValueFilter): Boolean;
begin
  Result := False;

  if VarIsNull(AValue) or VarIsEmpty(AValue) then
  begin
    Exit;
  end;

  var LValue: Double := AValue;

  case AFilter.Op of
    pvoEquals:
      begin
        Result := System.Math.SameValue(LValue, AFilter.Value1);
      end;
    pvoNotEquals:
      begin
        Result := not System.Math.SameValue(LValue, AFilter.Value1);
      end;
    pvoGreater:
      begin
        Result := LValue > AFilter.Value1;
      end;
    pvoGreaterEqual:
      begin
        Result := LValue >= AFilter.Value1;
      end;
    pvoLess:
      begin
        Result := LValue < AFilter.Value1;
      end;
    pvoLessEqual:
      begin
        Result := LValue <= AFilter.Value1;
      end;
    pvoBetween:
      begin
        Result := (LValue >= AFilter.Value1) and (LValue <= AFilter.Value2);
      end;
  end;
end;

function TPivotEngine.ValuesOf(ARow: Integer; const AFieldIndexes: TArray<Integer>): TArray<Variant>;
begin
  SetLength(Result, Length(AFieldIndexes));

  for var I := 0 to High(AFieldIndexes) do
  begin
    var LIdx := AFieldIndexes[I];
    if LIdx >= 0 then
    begin
      Result[I] := FSource.GetValue(ARow, LIdx);
    end
    else
    begin
      Result[I] := Null;
    end;
  end;
end;
{$ENDREGION}

var
  PivotEngineResStrings: array[0..0] of TResStringItem;

initialization
  PivotEngineResStrings[0].Res := @SPivotBlankCaption; PivotEngineResStrings[0].Name := 'SPivotBlankCaption';
  RegisterLangStrings('System.Pivot.Engine', PivotEngineResStrings);

finalization
  UnregisterLangStrings(PivotEngineResStrings);

end.
