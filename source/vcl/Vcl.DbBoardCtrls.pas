/// <summary>
///   DB-bound controls that draw a whole record list — tree, organization chart, kanban, Gantt, schedule (pivot is
///   Vcl.DbPivotLink).
/// </summary>
/// <remarks>
///   One record is one item (node, box, card, task, appointment). When the dataset opens or its content changes the
///   items are rebuilt; picking an item moves the dataset to that record, and when the dataset moves the item of that
///   record is selected.
///   <para>Warning: items find their records by key value (<c>KeyField</c>). Record numbers point at other records
///   after sorting or requerying, so leaving <c>KeyField</c> empty relies on the numbers until the next rebuild —
///   always set it on screens that write (kanban move, schedule drag).</para>
///   <para>Warning: <c>First</c>, <c>Last</c> and <c>Locate</c> are notified as "everything changed", so all records
///   are reread each time. When moving through records a lot in code, wrap it in <c>DisableControls</c>.</para>
/// </remarks>
unit Vcl.DbBoardCtrls;

interface

{$REGION 'uses'}
uses
  System.Classes,
  System.SysUtils,
  System.Variants,
  System.Generics.Collections,
  Vcl.WinControls,
  Data.DB,
  Vcl.TreeView,
  Vcl.OrgChart,
  Vcl.Kanban,
  Vcl.Gantt,
  Vcl.Scheduler,
  System.DataBinding;
{$ENDREGION}

type
  TDBBoardBinder = class;

  /// <summary>Record one item points at.</summary>
  TDBBoardRecord = record
    /// <summary>Identifying string — text form of the key field value. <c>#record number</c> if there is no key or it is NULL.</summary>
    Id: string;
    /// <summary>Original key field value (passed to <c>Locate</c> as is). Null if there is no key.</summary>
    Key: Variant;
    /// <summary>Record number (from 1) at the time the item was built.</summary>
    RecNo: Integer;
    /// <summary>Fingerprint (<c>RecordFingerprint</c>) of the record read when the item was built.</summary>
    Hash: Cardinal;
  end;

  /// <summary>Request to rebuild the items. A nil cursor means the dataset closed, so only clear.</summary>
  /// <param name="ACursor">Cursor with an open scan section, or nil.</param>
  TDBBoardBuildEvent = procedure(const ACursor: IDataCursor) of object;

  /// <summary>Request to select the item of the current record.</summary>
  /// <param name="AId">Identifying string of the current record. Empty string if there is no record.</param>
  TDBBoardSelectEvent = procedure(const AId: string) of object;

  /// <summary>Body that writes values to a record put into edit state.</summary>
  /// <param name="ADataSet">Dataset in edit state on the target record.</param>
  TDBBoardWriteProc = reference to procedure(ADataSet: TDataSet);

  /// <summary>Link that forwards dataset notifications to <see cref="TDBBoardBinder"/>.</summary>
  TDBBoardDataLink = class(TDataLink)
  strict private
    FBinder: TDBBoardBinder;
  protected
    procedure ActiveChanged; override;
    procedure DataSetChanged; override;
    procedure DataSetScrolled(ADistance: Integer); override;
    procedure EditingChanged; override;
    procedure LayoutChanged; override;
    procedure RecordChanged(AField: TField); override;
  public
    /// <summary>Creates the link.</summary>
    /// <param name="ABinder">Binder that receives the notifications. Not owned.</param>
    constructor Create(ABinder: TDBBoardBinder);
  end;

  /// <summary>
  ///   Dataset connection shared by the controls of this unit — handles when to rebuild, which record is which item,
  ///   and writing.
  /// </summary>
  /// <remarks>
  ///   The ancestors all differ and there can be no common ancestor, so each control holds one and delegates.
  ///   <para>Warning: rebuilding happens only in browse state. Walking records during edit or insert would make cursor
  ///   movement save the unfinished edit. When editing ends (<c>Post</c>, <c>Cancel</c>) the dataset resynchronizes
  ///   and sends "changed", and it builds then.</para>
  ///   <para>Warning: requests that arrive during input handling (mouse, keys) are postponed until handling ends. The
  ///   ancestor's handlers fire events while holding item pointers, so deleting items inside them would make them
  ///   read freed items on return.</para>
  /// </remarks>
  TDBBoardBinder = class
  strict private
    FBuildCount: Integer;
    FInputDepth: Integer;
    FItems: TDictionary<TObject, TDBBoardRecord>;
    FKeyField: string;
    FKeyIndex: Integer;
    FLink: TDBBoardDataLink;
    FOnBuild: TDBBoardBuildEvent;
    FOnSelect: TDBBoardSelectEvent;
    FOwner: TComponent;
    FPending: Boolean;
    FReading: Boolean;
    { Fingerprints of the rows read (row number → fingerprint), record count at the last read, a mark that editing just
      ended, and whether a postponed reread exists — see LinkDataChanged. }
    FRowHashes: TDictionary<Integer, Cardinal>;
    FLoadedCount: Integer;
    FEditEnded: Boolean;
    FQueued: Boolean;
    FSyncing: Boolean;
    function  CurrentId(ADataSet: TDataSet): string;
    function  GetDataSet: TDataSet;
    function  GetDataSource: TDataSource;
    /// <summary>Moves the dataset cursor to that record. Finds it by key, or goes by record number if there is no key.</summary>
    function  Seek(ADataSet: TDataSet; const ARecord: TDBBoardRecord): Boolean;
    procedure QueuedRebuild;
    procedure SetDataSource(AValue: TDataSource);
    procedure SetKeyField(const AValue: string);
  public
    /// <summary>Creates the binder.</summary>
    /// <param name="AOwner">Control holding this binder. Used for free notification and to tell whether it is being destroyed.</param>
    /// <param name="AOnBuild">Handler that rebuilds the items.</param>
    /// <param name="AOnSelect">Handler that selects the item of the current record.</param>
    constructor Create(AOwner: TComponent; AOnBuild: TDBBoardBuildEvent; AOnSelect: TDBBoardSelectEvent);
    /// <summary>Cuts the link and frees itself. Does not touch the dataset.</summary>
    destructor Destroy; override;

    /// <summary>Opens an input handling section. Rebuild requests arriving inside are postponed to <see cref="EndInput"/>.</summary>
    procedure BeginInput;
    /// <summary>Closes the input handling section and does a postponed rebuild if there is one.</summary>
    procedure EndInput;
    /// <summary>Whether the current record can be written — open, modifiable and in browse state.</summary>
    /// <returns>True if it can be written.</returns>
    function  CanWrite: Boolean;
    /// <summary>Empties the item ↔ record mapping. Called by the rebuild handler before deleting the old items.</summary>
    procedure ClearRecords;
    /// <summary>Finds the record an item points at.</summary>
    /// <param name="AItem">Item object.</param>
    /// <param name="ARecord">The record found.</param>
    /// <returns>True if it is an item this binder made.</returns>
    function  Find(AItem: TObject; out ARecord: TDBBoardRecord): Boolean;
    /// <summary>Identifying string of an item.</summary>
    /// <param name="AItem">Item object.</param>
    /// <returns>Identifying string. Empty string if it is not an item this binder made.</returns>
    function  IdOf(AItem: TObject): string;
    /// <summary>Moves the dataset to that item's record. Not done while editing or rebuilding.</summary>
    /// <param name="AItem">Item the user picked.</param>
    /// <remarks>If the record is not found (deleted in the meantime), the items are rebuilt.</remarks>
    procedure GotoRecord(AItem: TObject);
    /// <summary>Called when the link reports "opened/closed".</summary>
    procedure LinkActiveChanged;
    /// <summary>Called when the link reports "content changed".</summary>
    procedure LinkDataChanged;
    /// <summary>Called when the link reports "cursor moved".</summary>
    procedure LinkScrolled;
    /// <summary>The link reports a change of edit state.</summary>
    procedure LinkEditingChanged;
    /// <summary>Called from the control's <c>Notification</c> — cuts the connection when the data source is freed.</summary>
    /// <param name="AComponent">Component being freed.</param>
    procedure SourceRemoved(AComponent: TComponent);
    /// <summary>Moves the cursor to that row and reads the record identification.</summary>
    /// <param name="ACursor">Cursor being scanned.</param>
    /// <param name="ARow">Row counted from 0.</param>
    /// <param name="ARecord">Identification read.</param>
    /// <returns>True if it moved to that row. False means stop the scan.</returns>
    function  ReadRecord(const ACursor: IDataCursor; ARow: Integer; out ARecord: TDBBoardRecord): Boolean;
    /// <summary>Rebuilds the items. Not done while editing; postponed during input handling.</summary>
    procedure Rebuild;
    /// <summary>Notes the record an item points at.</summary>
    /// <param name="AItem">The item just made.</param>
    /// <param name="ARecord">Identification of that record.</param>
    procedure Remember(AItem: TObject; const ARecord: TDBBoardRecord);
    /// <summary>Has the item of the current record selected.</summary>
    procedure SyncSelection;
    /// <summary>Finds an item's record, then edits → writes → saves.</summary>
    /// <param name="AItem">Target item.</param>
    /// <param name="AWrite">Body that writes values to the fields.</param>
    /// <returns>True if saved.</returns>
    /// <exception cref="EDatabaseError">If the save is refused, the edit is canceled and the exception is passed up as is.</exception>
    /// <remarks>Whether it succeeds or fails, the items are rebuilt at the end — so that the screen shows the saved state.</remarks>
    function  WriteRecord(AItem: TObject; const AWrite: TDBBoardWriteProc): Boolean;

    /// <summary>Number of times the items were rebuilt.</summary>
    property BuildCount: Integer read FBuildCount;
    /// <summary>Connected dataset. nil if none.</summary>
    property DataSet: TDataSet read GetDataSet;
    /// <summary>Connected data source.</summary>
    property DataSource: TDataSource read GetDataSource write SetDataSource;
    /// <summary>Name of the field that identifies a record.</summary>
    property KeyField: string read FKeyField write SetKeyField;
    /// <summary>Whether the items are being rebuilt now.</summary>
    property Reading: Boolean read FReading;
  end;

  /// <summary>Tree drawing one record as one node. The hierarchy is built with <c>KeyField</c> and <c>ParentField</c>.</summary>
  /// <remarks>
  ///   A record whose parent value is NULL or has no record with that key becomes a root. Records pointing at each
  ///   other as parents are also raised to roots.
  ///   The expanded state carries over by key across rebuilds.
  ///   <para>Warning: without <c>KeyField</c> no hierarchy can be built, so all become roots, and selection sync
  ///   relies on record numbers.</para>
  ///   <para>Warning: renaming a node in place or dragging it is not written to the dataset — it is gone at the next
  ///   rebuild.</para>
  /// </remarks>
  [ComponentPlatforms(pfidWindows)]
  TDBTreeView = class(TTreeView)
  strict private
    FAutoExpand: Boolean;
    FBinder: TDBBoardBinder;
    FCaptionField: string;
    FParentField: string;
    FSubTextField: string;
    function  AllNodes: TArray<TTreeNode>;
    procedure BuildNodes(const ACursor: IDataCursor);
    function  GetDataSource: TDataSource;
    function  GetKeyField: string;
    procedure SelectId(const AId: string);
    procedure SetCaptionField(const AValue: string);
    procedure SetDataSource(AValue: TDataSource);
    procedure SetKeyField(const AValue: string);
    procedure SetParentField(const AValue: string);
    procedure SetSubTextField(const AValue: string);
  protected
    procedure DblClick; override;
    procedure DoNodeSelect(ANode: TTreeNode); override;
    procedure DoNodeDrop(ADragNode: TTreeNode; ADropIndex: Integer); override;
    procedure KeyDown(var AKey: Word; AShift: TShiftState); override;
    procedure MouseDown(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer); override;
    procedure MouseUp(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer); override;
    procedure Notification(AComponent: TComponent; AOperation: TOperation); override;
  public
    /// <summary>Creates the control and prepares the data link.</summary>
    /// <param name="AOwner">Owner.</param>
    constructor Create(AOwner: TComponent); override;
    /// <summary>Cuts the data connection and frees itself.</summary>
    destructor Destroy; override;

    /// <summary>Identifying string (key value) of the record a node points at.</summary>
    /// <param name="ANode">Node.</param>
    /// <returns>Text form of the key value. Empty string if the node did not come from data.</returns>
    function  NodeId(ANode: TTreeNode): string;
    /// <summary>Number of times the nodes were rebuilt.</summary>
    /// <returns>Count so far.</returns>
    function  RebuildCount: Integer;
    /// <summary>Rereads the dataset and makes new nodes.</summary>
    procedure RefreshData;
  published
    /// <summary>Whether nodes seen for the first time are made expanded. Default True.</summary>
    property AutoExpand: Boolean read FAutoExpand write FAutoExpand default True;
    /// <summary>Field that becomes the node text.</summary>
    property CaptionField: string read FCaptionField write SetCaptionField;
    /// <summary>Data source to read records from.</summary>
    property DataSource: TDataSource read GetDataSource write SetDataSource;
    /// <summary>Field that identifies a record.</summary>
    property KeyField: string read GetKeyField write SetKeyField;
    /// <summary>Field holding the key of the parent record.</summary>
    property ParentField: string read FParentField write SetParentField;
    /// <summary>Field that becomes the node's secondary text (optional).</summary>
    property SubTextField: string read FSubTextField write SetSubTextField;
  end;

  /// <summary>Organization chart drawing one record as one box. The hierarchy is built with <c>KeyField</c> and <c>ParentField</c>.</summary>
  /// <remarks>
  ///   The hierarchy rules are the same as <see cref="TDBTreeView"/>.
  ///   <para>Warning: without <c>KeyField</c> all become top-level boxes, and selection sync relies on record
  ///   numbers.</para>
  ///   <para>Warning: a box picked through the accessibility (UIA) path does not move the dataset — the ancestor gives
  ///   no place to step into that path.</para>
  /// </remarks>
  [ComponentPlatforms(pfidWindows)]
  TDBOrgChart = class(TOrgChart)
  strict private
    FBinder: TDBBoardBinder;
    FCaptionField: string;
    FParentField: string;
    FSubTextField: string;
    function  AllNodes: TArray<TOrgNode>;
    procedure BuildNodes(const ACursor: IDataCursor);
    function  GetDataSource: TDataSource;
    function  GetKeyField: string;
    procedure SelectId(const AId: string);
    procedure SetCaptionField(const AValue: string);
    procedure SetDataSource(AValue: TDataSource);
    procedure SetKeyField(const AValue: string);
    procedure SetParentField(const AValue: string);
    procedure SetSubTextField(const AValue: string);
  protected
    procedure UIAElementInvoke(const AId: Integer); override;
    procedure UIAElementSelect(const AId: Integer); override;
    procedure KeyDown(var AKey: Word; AShift: TShiftState); override;
    procedure MouseDown(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer); override;
    procedure Notification(AComponent: TComponent; AOperation: TOperation); override;
  public
    /// <summary>Creates the control and prepares the data link.</summary>
    /// <param name="AOwner">Owner.</param>
    constructor Create(AOwner: TComponent); override;
    /// <summary>Cuts the data connection and frees itself.</summary>
    destructor Destroy; override;

    /// <summary>Identifying string (key value) of the record a box points at.</summary>
    /// <param name="ANode">Box.</param>
    /// <returns>Text form of the key value. Empty string if the box did not come from data.</returns>
    function  NodeId(ANode: TOrgNode): string;
    /// <summary>Number of times the boxes were rebuilt.</summary>
    /// <returns>Count so far.</returns>
    function  RebuildCount: Integer;
    /// <summary>Rereads the dataset and makes new boxes.</summary>
    procedure RefreshData;
  published
    /// <summary>Field that becomes the box name.</summary>
    property CaptionField: string read FCaptionField write SetCaptionField;
    /// <summary>Data source to read records from.</summary>
    property DataSource: TDataSource read GetDataSource write SetDataSource;
    /// <summary>Field that identifies a record.</summary>
    property KeyField: string read GetKeyField write SetKeyField;
    /// <summary>Field holding the key of the parent record.</summary>
    property ParentField: string read FParentField write SetParentField;
    /// <summary>Field that becomes the small text below the name (job title and so on) (optional).</summary>
    property SubTextField: string read FSubTextField write SetSubTextField;
  end;

  /// <summary>Kanban drawing one record as one card. The <c>StatusField</c> value decides the column the card goes to.</summary>
  /// <remarks>
  ///   Columns are matched by <see cref="TKanbanColumn.Key"/>. A column with an empty key is matched by its header
  ///   (<c>Caption</c>).
  ///   Case is ignored. Dragging a card to another column writes that column's key (or the header if none) to
  ///   <c>StatusField</c> and saves.
  ///   <para>Warning: a record whose status value matches no column has no card. Turning on
  ///   <see cref="AutoColumns"/> creates and appends a column for each such value.</para>
  ///   <para>Warning: card order within a column is dataset order. Reordering within a column has nowhere to be
  ///   saved, so at the next rebuild it reverts to dataset order.</para>
  ///   <para>Warning: a rebuild removes all cards and places them anew, so <c>OnCardRemoved</c> comes for every card
  ///   — it does not mean "the user deleted it". Tell them apart with <see cref="IsRebuilding"/>.</para>
  ///   <para>Warning: adding, deleting and retitling cards are not written to the dataset, so they are off by default.
  ///   To turn them on, modify the dataset yourself in <c>OnAddRequest</c>, <c>OnDeleteRequest</c> and
  ///   <c>OnEditRequest</c>.</para>
  ///   <para>Warning: without <c>KeyField</c> a card finds its record by the record number at the time of the
  ///   rebuild.</para>
  /// </remarks>
  [ComponentPlatforms(pfidWindows)]
  TDBKanban = class(TKanban)
  strict private
    FAutoColumns: Boolean;
    FBinder: TDBBoardBinder;
    FCaptionField: string;
    FLaneField: string;
    FStatusField: string;
    FTextField: string;
    procedure BuildCards(const ACursor: IDataCursor);
    function  ColumnOfStatus(const AStatus: string): TKanbanColumn;
    function  FindCardById(const AId: string): TKanbanCard;
    function  GetDataSource: TDataSource;
    function  GetKeyField: string;
    function  MoveNeedsWrite(const AInfo: TKanbanMoveInfo): Boolean;
    procedure SelectId(const AId: string);
    procedure SetCaptionField(const AValue: string);
    procedure SetDataSource(AValue: TDataSource);
    procedure SetKeyField(const AValue: string);
    procedure SetLaneField(const AValue: string);
    procedure SetStatusField(const AValue: string);
    procedure SetTextField(const AValue: string);
  protected
    procedure DblClick; override;
    procedure DoCardClick(ACard: TKanbanCard); override;
    procedure DoCardMoved(const AInfo: TKanbanMoveInfo); override;
    function  DoCardMoving(const AInfo: TKanbanMoveInfo): Boolean; override;
    procedure KeyDown(var AKey: Word; AShift: TShiftState); override;
    procedure MouseDown(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer); override;
    procedure MouseUp(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer); override;
    procedure Notification(AComponent: TComponent; AOperation: TOperation); override;
  public
    /// <summary>Creates the control and prepares the data link.</summary>
    /// <param name="AOwner">Owner.</param>
    constructor Create(AOwner: TComponent); override;
    /// <summary>Cuts the data connection and frees itself.</summary>
    destructor Destroy; override;

    /// <summary>Status value a column stands for — the column's key, or the header if the key is empty.</summary>
    /// <param name="AColumn">Column.</param>
    /// <returns>Value compared with <c>StatusField</c> and written when a card is moved.</returns>
    function  ColumnStatus(AColumn: TKanbanColumn): string;
    /// <summary>Whether cards are being rebuilt now. Check it in <c>OnCardRemoved</c> to tell it from a user delete.</summary>
    /// <returns>True if rebuilding.</returns>
    function  IsRebuilding: Boolean;
    /// <summary>Number of times the cards were rebuilt.</summary>
    /// <returns>Count so far.</returns>
    function  RebuildCount: Integer;
    /// <summary>Rereads the dataset and places new cards.</summary>
    procedure RefreshData;
  published
    /// <summary>Whether to create and append a column with the value when a status value matching no column is met. Default False.</summary>
    property AutoColumns: Boolean read FAutoColumns write FAutoColumns default False;
    /// <summary>Field that becomes the card title.</summary>
    property CaptionField: string read FCaptionField write SetCaptionField;
    /// <summary>Data source to read records from.</summary>
    property DataSource: TDataSource read GetDataSource write SetDataSource;
    /// <summary>Field that identifies a record. This value also goes into the card's <c>Key</c>.</summary>
    property KeyField: string read GetKeyField write SetKeyField;
    /// <summary>Field holding the key of the lane the card goes to (optional). Moving lanes writes to this field.</summary>
    property LaneField: string read FLaneField write SetLaneField;
    /// <summary>Field that decides the column the card goes to. Moving a card to another column writes to this field.</summary>
    property StatusField: string read FStatusField write SetStatusField;
    /// <summary>Field that becomes the card body (small text below the title) (optional).</summary>
    property TextField: string read FTextField write SetTextField;

    /// <summary>Whether the Delete key can remove a card. Default False, as it is not written to the dataset.</summary>
    property AllowCardDelete default False;
    /// <summary>Whether the card title can be edited in place. Default False, as it is not written to the dataset.</summary>
    property AllowCardEdit default False;
    /// <summary>Buttons drawn on cards. Default none, as they are not written to the dataset.</summary>
    property CardButtons default [];
    /// <summary>Whether to draw an add-card button on column headers. Default False, as it is not written to the dataset.</summary>
    property ShowAddButton default False;
  end;

  /// <summary>Gantt drawing one record as one task row.</summary>
  /// <remarks>
  ///   Task order is dataset order. If the start is NULL the end date is used, and if both are NULL today — the number
  ///   of rows must equal the number of records so that rows and records do not get out of step.
  ///   <para><c>DependsOnField</c> holds the key value of the predecessor task record. Without <c>KeyField</c> it is
  ///   read as a record number (from 1).</para>
  ///   <para>Warning: the ancestor has no bar dragging, so it is read-only.</para>
  ///   <para>Warning: <c>OnTaskClick</c> comes before the dataset goes to that record — the ancestor fires the event
  ///   directly, so there is no way to step in. Use the task passed to the handler.</para>
  ///   <para>Warning: without <c>KeyField</c> selection sync relies on record numbers.</para>
  /// </remarks>
  [ComponentPlatforms(pfidWindows)]
  TDBGantt = class(TGantt)
  strict private
    FBinder: TDBBoardBinder;
    FCaptionField: string;
    FDependsOnField: string;
    FFinishField: string;
    FProgressField: string;
    FProgressPercent: Boolean;
    FStartField: string;
    procedure BuildTasks(const ACursor: IDataCursor);
    function  GetDataSource: TDataSource;
    function  GetKeyField: string;
    procedure SelectId(const AId: string);
    procedure SetCaptionField(const AValue: string);
    procedure SetDataSource(AValue: TDataSource);
    procedure SetDependsOnField(const AValue: string);
    procedure SetFinishField(const AValue: string);
    procedure SetKeyField(const AValue: string);
    procedure SetProgressField(const AValue: string);
    procedure SetProgressPercent(AValue: Boolean);
    procedure SetStartField(const AValue: string);
  protected
    procedure UIAElementInvoke(const AId: Integer); override;
    procedure UIAElementSelect(const AId: Integer); override;
    procedure DoTaskChanged(ATask: TGanttTask); override;
    procedure KeyDown(var AKey: Word; AShift: TShiftState); override;
    procedure MouseDown(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer); override;
    procedure Notification(AComponent: TComponent; AOperation: TOperation); override;
  public
    /// <summary>Creates the control and prepares the data link.</summary>
    /// <param name="AOwner">Owner.</param>
    constructor Create(AOwner: TComponent); override;
    /// <summary>Cuts the data connection and frees itself.</summary>
    destructor Destroy; override;

    /// <summary>Number of times the tasks were rebuilt.</summary>
    /// <returns>Count so far.</returns>
    function  RebuildCount: Integer;
    /// <summary>Rereads the dataset and makes new tasks.</summary>
    procedure RefreshData;
    /// <summary>Identifying string (key value) of the record a task points at.</summary>
    /// <param name="ATask">Task.</param>
    /// <returns>Text form of the key value. Empty string if the task did not come from data.</returns>
    function  TaskId(ATask: TGanttTask): string;
  published
    /// <summary>Field that becomes the task name.</summary>
    property CaptionField: string read FCaptionField write SetCaptionField;
    /// <summary>Data source to read records from.</summary>
    property DataSource: TDataSource read GetDataSource write SetDataSource;
    /// <summary>Field holding the key of the predecessor task record (optional).</summary>
    property DependsOnField: string read FDependsOnField write SetDependsOnField;
    /// <summary>End date field. If NULL, same as the start.</summary>
    property FinishField: string read FFinishField write SetFinishField;
    /// <summary>Field that identifies a record.</summary>
    property KeyField: string read GetKeyField write SetKeyField;
    /// <summary>Progress field (optional).</summary>
    property ProgressField: string read FProgressField write SetProgressField;
    /// <summary>Whether the progress field is 0~100. False (default) reads it as 0~1.</summary>
    property ProgressPercent: Boolean read FProgressPercent write SetProgressPercent default False;
    /// <summary>Start date field.</summary>
    property StartField: string read FStartField write SetStartField;
  end;

  /// <summary>Schedule drawing one record as one appointment.</summary>
  /// <remarks>
  ///   A record with a NULL start makes no appointment (there is no place for it on the calendar). A NULL end is the
  ///   same as the start.
  ///   Dragging an appointment or changing its length writes to <c>StartField</c> and <c>FinishField</c> and saves.
  ///   <para>Warning: clicking an appointment moves the dataset to that record, but moving the dataset does not select
  ///   an appointment — the ancestor's <c>SelectedEvent</c> has no setter.</para>
  ///   <para>Warning: <c>OnEventClick</c> and <c>OnEventChanged</c> come before the dataset moves or saves — the
  ///   ancestor fires the events directly, so there is no way to step in.</para>
  ///   <para>Warning: without <c>KeyField</c> an appointment finds its record by the record number at the time of the
  ///   rebuild.</para>
  /// </remarks>
  [ComponentPlatforms(pfidWindows)]
  TDBScheduler = class(TScheduler)
  strict private
    FAllDayField: string;
    FBinder: TDBBoardBinder;
    FCaptionField: string;
    FFinishField: string;
    FPressed: TSchedulerEvent;
    FPressedFinish: TDateTime;
    FPressedStart: TDateTime;
    FResourceField: string;
    FStartField: string;
    procedure BuildEvents(const ACursor: IDataCursor);
    function  GetDataSource: TDataSource;
    function  GetKeyField: string;
    function  HasEvent(AEvent: TSchedulerEvent): Boolean;
    procedure SelectId(const AId: string);
    procedure SetAllDayField(const AValue: string);
    procedure SetCaptionField(const AValue: string);
    procedure SetDataSource(AValue: TDataSource);
    procedure SetFinishField(const AValue: string);
    procedure SetKeyField(const AValue: string);
    procedure SetResourceField(const AValue: string);
    procedure SetStartField(const AValue: string);
  protected
    /// <summary>
    ///   If there is a data source, appointments are not written to the form file — they are rebuilt from records.
    /// </summary>
    /// <remarks>
    ///   Warning: if the dataset is open in the designer, <c>Events</c> is filled from records. Writing that would
    ///   bring the same appointment in once from the form file and once from the dataset every time the form opens.
    /// </remarks>
    /// <returns>True if it should be written.</returns>
    function  IsEventsStored: Boolean; override;
    procedure UIAElementInvoke(const AId: Integer); override;
    procedure UIAElementSelect(const AId: Integer); override;
    procedure KeyDown(var AKey: Word; AShift: TShiftState); override;
    procedure MouseDown(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer); override;
    procedure MouseUp(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer); override;
    procedure Notification(AComponent: TComponent; AOperation: TOperation); override;
  public
    /// <summary>Creates the control and prepares the data link.</summary>
    /// <param name="AOwner">Owner.</param>
    constructor Create(AOwner: TComponent); override;
    /// <summary>Cuts the data connection and frees itself.</summary>
    destructor Destroy; override;

    /// <summary>Identifying string (key value) of the record an appointment points at.</summary>
    /// <param name="AEvent">Appointment.</param>
    /// <returns>Text form of the key value. Empty string if the appointment did not come from data.</returns>
    function  EventId(AEvent: TSchedulerEvent): string;
    /// <summary>Writes the appointment's current start and end to its record and saves. Called by itself when a drag ends.</summary>
    /// <param name="AEvent">Appointment whose time was changed from code.</param>
    /// <returns>True if saved. For a dataset that cannot be written, False and the appointment returns to the saved values.</returns>
    /// <exception cref="EDatabaseError">If the save is refused, the edit is canceled, the appointment reverted and the exception passed up as is.</exception>
    function  PostEvent(AEvent: TSchedulerEvent): Boolean;
    /// <summary>Number of times the appointments were rebuilt.</summary>
    /// <returns>Count so far.</returns>
    function  RebuildCount: Integer;
    /// <summary>Rereads the dataset and makes new appointments.</summary>
    procedure RefreshData;
  published
    /// <summary>Boolean field holding whether it is an all-day appointment (optional).</summary>
    property AllDayField: string read FAllDayField write SetAllDayField;
    /// <summary>Field that becomes the appointment title.</summary>
    property CaptionField: string read FCaptionField write SetCaptionField;
    /// <summary>Data source to read records from.</summary>
    property DataSource: TDataSource read GetDataSource write SetDataSource;
    /// <summary>End time field. Changing an appointment's length writes to this field.</summary>
    property FinishField: string read FFinishField write SetFinishField;
    /// <summary>Field that identifies a record.</summary>
    property KeyField: string read GetKeyField write SetKeyField;
    /// <summary>Integer field holding the <c>Resources</c> index of the appointment's owner (optional).</summary>
    property ResourceField: string read FResourceField write SetResourceField;
    /// <summary>Start time field. Moving an appointment writes to this field.</summary>
    property StartField: string read FStartField write SetStartField;
  end;

implementation

{$REGION 'uses'}
uses
  Vcl.DataSetBinding;
{$ENDREGION}

{$REGION 'cursor helpers'}

const
  { 키가 없는 레코드의 식별 문자열 머리 — 뒤에 레코드 번호가 붙는다. }
  CRecNoPrefix = '#';

{ 현재 행의 표시 글자. 필드가 없으면 빈 문자열. }
function CursorText(const ACursor: IDataCursor; AIndex: Integer): string;
begin
  if AIndex < 0 then
  begin
    Exit('');
  end;

  Result := ACursor.GetAsString(AIndex);
end;

{ 현재 행의 저장 값을 글자로. 표시 서식(DisplayFormat·OnGetText)을 거치지 않아야 키·상태 값끼리 견줄 수 있다. }
function CursorRaw(const ACursor: IDataCursor; AIndex: Integer): string;
begin
  if AIndex < 0 then
  begin
    Exit('');
  end;

  Result := VarToStr(ACursor.GetValue(AIndex));
end;

function CursorDate(const ACursor: IDataCursor; AIndex: Integer; out AValue: TDateTime): Boolean;
begin
  AValue := 0;
  if (AIndex < 0) or ACursor.IsNull(AIndex) then
  begin
    Exit(False);
  end;

  try
    AValue := VarToDateTime(ACursor.GetValue(AIndex));
    Result := True;
  except
    on EVariantError do
    begin
      Result := False;
    end;
    on EConvertError do
    begin
      Result := False;
    end;
  end;
end;

function CursorFloat(const ACursor: IDataCursor; AIndex: Integer; out AValue: Double): Boolean;
begin
  AValue := 0;
  if (AIndex < 0) or ACursor.IsNull(AIndex) then
  begin
    Exit(False);
  end;

  AValue := ACursor.GetAsFloat(AIndex);
  Result := True;
end;

function CursorBool(const ACursor: IDataCursor; AIndex: Integer): Boolean;
begin
  if (AIndex < 0) or ACursor.IsNull(AIndex) then
  begin
    Exit(False);
  end;

  try
    Result := ACursor.GetValue(AIndex);
  except
    on EVariantError do
    begin
      Result := False;
    end;
  end;
end;

{$ENDREGION}

{$REGION 'hierarchy'}

type
  TDBHierRow = record
    Rec: TDBBoardRecord;
    ParentId: string;
    Caption: string;
    SubText: string;
  end;

  { 항목 하나를 만든다. AParent 는 부모 항목(뿌리면 nil), ARow 는 행 배열의 인덱스. }
  TDBHierAddFunc = reference to function(AParent: TObject; ARow: Integer): TObject;

function DbReadHierarchy(ABinder: TDBBoardBinder; const ACursor: IDataCursor;
  const AParentField, ACaptionField, ASubTextField: string): TArray<TDBHierRow>;
begin
  var LParentIdx := ACursor.IndexOfField(AParentField);
  var LCaptionIdx := ACursor.IndexOfField(ACaptionField);
  var LSubIdx := ACursor.IndexOfField(ASubTextField);

  var LCount := ACursor.RecordCount;
  if LCount < 0 then
  begin
    LCount := 0;
  end;

  SetLength(Result, LCount);
  var LUsed := 0;
  for var LRow := 0 to LCount - 1 do
  begin
    if not ABinder.ReadRecord(ACursor, LRow, Result[LUsed].Rec) then
    begin
      Break;
    end;

    Result[LUsed].ParentId := CursorRaw(ACursor, LParentIdx);
    Result[LUsed].Caption := CursorText(ACursor, LCaptionIdx);
    Result[LUsed].SubText := CursorText(ACursor, LSubIdx);
    Inc(LUsed);
  end;

  SetLength(Result, LUsed);
end;

{ 부모가 먼저 만들어지도록 너비 우선으로 항목을 만든다. 형제 순서는 데이터셋 순서다.
  주의: 재귀하지 않는다 — 깊은 사슬에서도 스택이 넘치지 않는다.
  주의: 뿌리에서 닿지 않는 레코드(서로를 부모로 가리키는 고리)는 뿌리로 올린다. 버리면 레코드가 화면에서 사라진다. }
procedure DbBuildHierarchy(const ARows: TArray<TDBHierRow>; const AAdd: TDBHierAddFunc);
begin
  var LCount := Length(ARows);
  if LCount = 0 then
  begin
    Exit;
  end;

  var LFirstChild: TArray<Integer>;
  var LLastChild: TArray<Integer>;
  var LNextSibling: TArray<Integer>;
  var LBuilt: TArray<Boolean>;
  var LItems: TArray<TObject>;
  SetLength(LFirstChild, LCount);
  SetLength(LLastChild, LCount);
  SetLength(LNextSibling, LCount);
  SetLength(LBuilt, LCount);
  SetLength(LItems, LCount);

  var LIndexOfId := TDictionary<string, Integer>.Create;
  var LSeeds := TList<Integer>.Create;
  var LQueue := TList<Integer>.Create;
  var LParents := TList<Integer>.Create;
  try
    for var I := 0 to LCount - 1 do
    begin
      LFirstChild[I] := -1;
      LLastChild[I] := -1;
      LNextSibling[I] := -1;
      LIndexOfId.AddOrSetValue(ARows[I].Rec.Id, I);
    end;

    for var I := 0 to LCount - 1 do
    begin
      var LParent := -1;
      if (ARows[I].ParentId = '') or not LIndexOfId.TryGetValue(ARows[I].ParentId, LParent) or (LParent = I) then
      begin
        LSeeds.Add(I);
        Continue;
      end;

      if LLastChild[LParent] < 0 then
      begin
        LFirstChild[LParent] := I;
      end
      else
      begin
        LNextSibling[LLastChild[LParent]] := I;
      end;

      LLastChild[LParent] := I;
    end;

    { 고리에 갇힌 레코드가 뒤에서 뿌리로 올라오게 전체를 한 번 더 씨앗으로 넣는다(이미 만든 것은 건너뛴다). }
    for var I := 0 to LCount - 1 do
    begin
      LSeeds.Add(I);
    end;

    for var LSeed in LSeeds do
    begin
      if LBuilt[LSeed] then
      begin
        Continue;
      end;

      LQueue.Clear;
      LParents.Clear;
      LBuilt[LSeed] := True;
      LQueue.Add(LSeed);
      LParents.Add(-1);

      var LHead := 0;
      while LHead < LQueue.Count do
      begin
        var LIndex := LQueue[LHead];
        var LParentItem: TObject := nil;
        if LParents[LHead] >= 0 then
        begin
          LParentItem := LItems[LParents[LHead]];
        end;

        Inc(LHead);
        LItems[LIndex] := AAdd(LParentItem, LIndex);

        var LChild := LFirstChild[LIndex];
        while LChild >= 0 do
        begin
          if not LBuilt[LChild] then
          begin
            LBuilt[LChild] := True;
            LQueue.Add(LChild);
            LParents.Add(LIndex);
          end;

          LChild := LNextSibling[LChild];
        end;
      end;
    end;
  finally
    LParents.Free;
    LQueue.Free;
    LSeeds.Free;
    LIndexOfId.Free;
  end;
end;

{$ENDREGION}

{$REGION 'TDBBoardDataLink'}

constructor TDBBoardDataLink.Create(ABinder: TDBBoardBinder);
begin
  inherited Create;

  FBinder := ABinder;
end;

procedure TDBBoardDataLink.ActiveChanged;
begin
  FBinder.LinkActiveChanged;
end;

procedure TDBBoardDataLink.DataSetChanged;
begin
  { 주의: 읽기 스캔이 끝나며 나가는 EnableControls 의 메아리다 — 내용은 그대로다. 이것을 믿으면 다시 만들기가
    스캔을 부르고 스캔이 다시 만들기를 불러 끝나지 않는다. }
  if IsScanEcho(DataSet) then
  begin
    Exit;
  end;

  FBinder.LinkDataChanged;
end;

procedure TDBBoardDataLink.DataSetScrolled(ADistance: Integer);
begin
  { 조상은 스크롤을 DataSetChanged 로 넘긴다 — 커서만 움직였으니 선택만 맞추면 된다. }
  FBinder.LinkScrolled;
end;

procedure TDBBoardDataLink.EditingChanged;
begin
  FBinder.LinkEditingChanged;
end;

procedure TDBBoardDataLink.LayoutChanged;
begin
  FBinder.LinkDataChanged;
end;

procedure TDBBoardDataLink.RecordChanged(AField: TField);
begin
  { 편집 중의 필드 변화는 Rebuild 가 걸러 낸다. 탐색 상태에서 오는 것(레코드 하나만 새로 읽힌 경우)만 반영된다. }
  FBinder.LinkDataChanged;
end;

{$ENDREGION}

{$REGION 'TDBBoardBinder'}

constructor TDBBoardBinder.Create(AOwner: TComponent; AOnBuild: TDBBoardBuildEvent;
  AOnSelect: TDBBoardSelectEvent);
begin
  inherited Create;
  FRowHashes := TDictionary<Integer, Cardinal>.Create;

  FOwner := AOwner;
  FOnBuild := AOnBuild;
  FOnSelect := AOnSelect;
  FKeyIndex := -1;
  FItems := TDictionary<TObject, TDBBoardRecord>.Create;
  FLink := TDBBoardDataLink.Create(Self);
end;

destructor TDBBoardBinder.Destroy;
begin
  // 미뤄 둔 다시 읽기가 사라진 바인더로 돌아오지 않게 거둔다.
  TThread.RemoveQueuedEvents(QueuedRebuild);
  FreeAndNil(FRowHashes);
  FreeAndNil(FLink);
  FreeAndNil(FItems);

  inherited;
end;

procedure TDBBoardBinder.BeginInput;
begin
  Inc(FInputDepth);
end;

procedure TDBBoardBinder.EndInput;
begin
  if FInputDepth > 0 then
  begin
    Dec(FInputDepth);
  end;

  if (FInputDepth = 0) and FPending then
  begin
    FPending := False;
    Rebuild;
  end;
end;

function TDBBoardBinder.CanWrite: Boolean;
begin
  var LDs := GetDataSet;
  Result := not FReading and FLink.Active and (LDs <> nil) and LDs.Active and LDs.CanModify and
    (LDs.State = dsBrowse);
end;

procedure TDBBoardBinder.ClearRecords;
begin
  FItems.Clear;
end;

function TDBBoardBinder.CurrentId(ADataSet: TDataSet): string;
begin
  Result := '';

  if FKeyField <> '' then
  begin
    var LKeyField := ADataSet.FindField(FKeyField);
    if (LKeyField <> nil) and not LKeyField.IsNull then
    begin
      Result := VarToStr(LKeyField.Value);
    end;
  end;

  if Result = '' then
  begin
    Result := CRecNoPrefix + IntToStr(ADataSet.RecNo);
  end;
end;

function TDBBoardBinder.Find(AItem: TObject; out ARecord: TDBBoardRecord): Boolean;
begin
  Result := (AItem <> nil) and FItems.TryGetValue(AItem, ARecord);
end;

function TDBBoardBinder.GetDataSet: TDataSet;
begin
  Result := FLink.DataSet;
end;

function TDBBoardBinder.GetDataSource: TDataSource;
begin
  Result := FLink.DataSource;
end;

procedure TDBBoardBinder.GotoRecord(AItem: TObject);
begin
  var LRecord: TDBBoardRecord;
  if FReading or FSyncing or not Find(AItem, LRecord) then
  begin
    Exit;
  end;

  { 주의: 편집·삽입 중에는 옮기지 않는다 — 커서 이동이 미완성 편집을 저장시킨다. }
  var LDs := GetDataSet;
  if not FLink.Active or (LDs = nil) or not LDs.Active or (LDs.State <> dsBrowse) then
  begin
    Exit;
  end;

  var LFound: Boolean;
  FSyncing := True;
  try
    LFound := Seek(LDs, LRecord);
  finally
    FSyncing := False;
  end;

  if not LFound then
  begin
    Rebuild;
  end;
end;

function TDBBoardBinder.IdOf(AItem: TObject): string;
begin
  var LRecord: TDBBoardRecord;
  if Find(AItem, LRecord) then
  begin
    Result := LRecord.Id;
  end
  else
  begin
    Result := '';
  end;
end;

procedure TDBBoardBinder.LinkActiveChanged;
begin
  Rebuild;
end;

procedure TDBBoardBinder.LinkDataChanged;
begin
  { 내가 훑거나(FReading) 내가 옮기고 저장하는(FSyncing) 동안의 통지는 내 것이다 — 뒤처리는 그 자리에서 한다. }
  if FReading or FSyncing then
  begin
    Exit;
  end;

  { 주의: 내용이 바뀐 것과 커서만 옮겨진 것(First·Last·Locate)이 같은 통지로 온다. 가리는 법 —
    레코드 수가 달라졌거나 편집이 막 끝났으면 내용이 바뀐 것이다. 그 밖에는 <b>지금 놓인 레코드의 지문</b>을
    그 자리에서 읽어 둔 지문과 견준다(커서를 옮기지 않고 볼 수 있다). 같으면 커서만 옮겨진 것으로 보고
    선택만 지금 맞춘 뒤 다시 읽기는 메시지 루프로 미뤄 한 번으로 합친다 — 앱이 연달아 옮겨 다녀도 옮길 때마다
    전 레코드를 읽지 않는다. 다르면(다시 정렬·다시 조회) 곧바로 다시 읽는다.
    미뤄 둔 다시 읽기는 생략하지 않는다 — 지금 놓인 레코드는 그대로인데 다른 레코드만 달라진 경우를 그것이 맞춘다. }
  var LDs := GetDataSet;
  var LEditEnded := FEditEnded;
  FEditEnded := False;

  var LOnlyMoved := False;
  if not LEditEnded and FLink.Active and (LDs <> nil) and LDs.Active and (LDs.State = dsBrowse) and
     (LDs.RecordCount = FLoadedCount) then
  begin
    var LKnown: Cardinal;
    LOnlyMoved := FRowHashes.TryGetValue(DataSetCurrentRow(LDs), LKnown) and (LKnown = RecordFingerprint(LDs));
  end;

  if not LOnlyMoved then
  begin
    Rebuild;

    Exit;
  end;

  if not FQueued then
  begin
    FQueued := True;
    TThread.ForceQueue(nil, QueuedRebuild);
  end;

  SyncSelection;
end;

procedure TDBBoardBinder.QueuedRebuild;
begin
  FQueued := False;
  Rebuild;
end;

procedure TDBBoardBinder.LinkEditingChanged;
begin
  // 편집이 끝났다(Post·Cancel) — 곧이어 오는 「바뀌었다」는 내용이 바뀐 것이다.
  if not FLink.Editing then
  begin
    FEditEnded := True;
  end;
end;

procedure TDBBoardBinder.LinkScrolled;
begin
  if FReading or FSyncing then
  begin
    Exit;
  end;

  SyncSelection;
end;

function TDBBoardBinder.ReadRecord(const ACursor: IDataCursor; ARow: Integer;
  out ARecord: TDBBoardRecord): Boolean;
begin
  ARecord.Id := '';
  ARecord.Key := Null;
  ARecord.RecNo := ARow + 1;

  ACursor.MoveTo(ARow);
  if ACursor.RecNo <> ARow then
  begin
    Exit(False);
  end;

  // 그 자리의 지문을 적어 둔다 — LinkDataChanged 와 Seek 가 「아직 그 레코드인가」를 본다.
  ARecord.Hash := RecordFingerprint(GetDataSet);
  FRowHashes.AddOrSetValue(ARow, ARecord.Hash);

  if (FKeyIndex >= 0) and not ACursor.IsNull(FKeyIndex) then
  begin
    ARecord.Key := ACursor.GetValue(FKeyIndex);
    ARecord.Id := VarToStr(ARecord.Key);
  end;

  { 키가 없거나 비었으면 레코드 번호로 가른다 — 빈 식별 문자열은 「레코드 없음」과 구별되지 않는다. }
  if ARecord.Id = '' then
  begin
    ARecord.Key := Null;
    ARecord.Id := CRecNoPrefix + IntToStr(ARecord.RecNo);
  end;

  Result := True;
end;

procedure TDBBoardBinder.Rebuild;
begin
  if (csDestroying in FOwner.ComponentState) or FReading then
  begin
    Exit;
  end;

  if FInputDepth > 0 then
  begin
    FPending := True;
    Exit;
  end;

  var LDs := GetDataSet;
  var LActive := FLink.Active and (LDs <> nil) and LDs.Active;

  { 주의: 편집·삽입 중에는 만들지 않는다. Post·Cancel 은 상태를 탐색으로 돌린 뒤 반드시 다시 맞추며
    「바뀌었다」를 보내므로 그때 만든다. 상태가 바뀌는 순간(EditingChanged)에 훑으면 저장이 아직 끝나지 않은
    데이터셋의 커서를 옮기게 된다. }
  if LActive and (LDs.State <> dsBrowse) then
  begin
    Exit;
  end;

  FReading := True;
  try
    Inc(FBuildCount);
    FKeyIndex := -1;
    FRowHashes.Clear;

    if LActive then
    begin
      // 전 레코드를 한 번에 보인다 — 나눠 가져오는 데이터셋이면 남은 행을 마저 가져온 뒤에 읽는다.
      FetchAllRows(LDs);

      var LCursor: IDataCursor := TDataSetCursor.Create(LDs);
      if FKeyField <> '' then
      begin
        FKeyIndex := LCursor.IndexOfField(FKeyField);
      end;

      LCursor.BeginScan;
      try
        FOnBuild(LCursor);
      finally
        LCursor.EndScan;
      end;
    end
    else
    begin
      FOnBuild(nil);
    end;
  finally
    FReading := False;
  end;

  FLoadedCount := -1;
  if LActive then
  begin
    FLoadedCount := LDs.RecordCount;
  end;

  SyncSelection;
end;

procedure TDBBoardBinder.Remember(AItem: TObject; const ARecord: TDBBoardRecord);
begin
  FItems.AddOrSetValue(AItem, ARecord);
end;

function TDBBoardBinder.Seek(ADataSet: TDataSet; const ARecord: TDBBoardRecord): Boolean;
begin
  var LKeyField: TField := nil;
  if (FKeyField <> '') and not VarIsNull(ARecord.Key) then
  begin
    LKeyField := ADataSet.FindField(FKeyField);
  end;

  try
    if LKeyField = nil then
    begin
      { 주의: 키가 없으면 만들 때의 레코드 번호뿐이다 — 그 뒤로 순서가 달라졌으면 다른 레코드다.
        그래서 옮긴 뒤에 지문을 견준다. 다르면 그 자리에 다른 레코드가 와 있는 것이므로 실패로 답한다 —
        엉뚱한 레코드에 쓰느니 쓰지 않는다. }
      if ADataSet.RecNo <> ARecord.RecNo then
      begin
        ADataSet.RecNo := ARecord.RecNo;
      end;

      Exit((ADataSet.RecNo = ARecord.RecNo) and (RecordFingerprint(ADataSet) = ARecord.Hash));
    end;

    { 이미 그 레코드 위면 움직이지 않는다. 아니면 키로 찾고, 찾은 것이 정말 그 키인지 확인한다. }
    if not ADataSet.IsEmpty and (VarToStr(LKeyField.Value) = ARecord.Id) then
    begin
      Exit(True);
    end;

    Result := ADataSet.Locate(FKeyField, ARecord.Key, []) and (VarToStr(LKeyField.Value) = ARecord.Id);
  except
    on EDatabaseError do
    begin
      Result := False;
    end;
    on EVariantError do
    begin
      Result := False;
    end;
  end;
end;

procedure TDBBoardBinder.SetDataSource(AValue: TDataSource);
begin
  FLink.DataSource := AValue;

  if AValue <> nil then
  begin
    AValue.FreeNotification(FOwner);
  end;
end;

procedure TDBBoardBinder.SetKeyField(const AValue: string);
begin
  if FKeyField = AValue then
  begin
    Exit;
  end;

  FKeyField := AValue;
  Rebuild;
end;

procedure TDBBoardBinder.SourceRemoved(AComponent: TComponent);
begin
  if (FLink <> nil) and (AComponent = FLink.DataSource) then
  begin
    SetDataSource(nil);
  end;
end;

procedure TDBBoardBinder.SyncSelection;
begin
  if (csDestroying in FOwner.ComponentState) or FReading or FSyncing then
  begin
    Exit;
  end;

  var LId := '';
  var LDs := GetDataSet;
  if FLink.Active and (LDs <> nil) and LDs.Active then
  begin
    { 편집·삽입 중의 레코드는 아직 자리가 없다 — 선택을 그대로 둔다. }
    if LDs.State <> dsBrowse then
    begin
      Exit;
    end;

    if not LDs.IsEmpty then
    begin
      LId := CurrentId(LDs);
    end;
  end;

  { 컨트롤이 선택을 바꾸며 내는 통지가 데이터셋을 다시 옮기지 않게 막는다. }
  FSyncing := True;
  try
    FOnSelect(LId);
  finally
    FSyncing := False;
  end;
end;

function TDBBoardBinder.WriteRecord(AItem: TObject; const AWrite: TDBBoardWriteProc): Boolean;
begin
  Result := False;

  var LRecord: TDBBoardRecord;
  if not CanWrite or not Find(AItem, LRecord) then
  begin
    Rebuild;
    Exit;
  end;

  var LDs := GetDataSet;

  { 내 Locate·Post 가 내는 통지로 중간에 다시 만들지 않는다 — 끝에 한 번만 만든다. }
  FSyncing := True;
  try
    try
      if Seek(LDs, LRecord) then
      begin
        LDs.Edit;
        AWrite(LDs);
        LDs.Post;
        Result := True;
      end;
    except
      if LDs.State in [dsEdit, dsInsert] then
      begin
        LDs.Cancel;
      end;

      raise;
    end;
  finally
    FSyncing := False;
    Rebuild;
  end;
end;

{$ENDREGION}

{$REGION 'TDBTreeView'}

constructor TDBTreeView.Create(AOwner: TComponent);
begin
  inherited;

  FAutoExpand := True;
  FBinder := TDBBoardBinder.Create(Self, BuildNodes, SelectId);
end;

destructor TDBTreeView.Destroy;
begin
  FreeAndNil(FBinder);

  inherited;
end;

function TDBTreeView.AllNodes: TArray<TTreeNode>;
begin
  var LList := TList<TTreeNode>.Create;
  try
    for var I := 0 to RootNodes.Count - 1 do
    begin
      LList.Add(RootNodes[I]);
    end;

    { 목록을 걸으며 뒤에 자식을 붙인다 — 재귀 없이 전체를 돈다. }
    var LHead := 0;
    while LHead < LList.Count do
    begin
      var LNode := LList[LHead];
      Inc(LHead);

      for var I := 0 to LNode.Children.Count - 1 do
      begin
        LList.Add(LNode.Children[I]);
      end;
    end;

    Result := LList.ToArray;
  finally
    LList.Free;
  end;
end;

procedure TDBTreeView.BuildNodes(const ACursor: IDataCursor);
begin
  var LExpanded := TDictionary<string, Boolean>.Create;
  try
    for var LNode in AllNodes do
    begin
      var LId := FBinder.IdOf(LNode);
      if (LId <> '') and LNode.HasChildren then
      begin
        LExpanded.AddOrSetValue(LId, LNode.Expanded);
      end;
    end;

    FBinder.ClearRecords;

    { 끌던 노드가 지워진다 — 조상이 쥔 포인터를 먼저 놓게 한다. }
    CancelNodeDrag;

    BeginUpdate;
    RootNodes.BeginUpdate;
    try
      RootNodes.Clear;

      if ACursor <> nil then
      begin
        var LRows := DbReadHierarchy(FBinder, ACursor, FParentField, FCaptionField, FSubTextField);

        DbBuildHierarchy(LRows,
          function(AParent: TObject; ARow: Integer): TObject
          begin
            var LNode: TTreeNode;
            if AParent = nil then
            begin
              LNode := RootNodes.Add(LRows[ARow].Caption, LRows[ARow].SubText);
            end
            else
            begin
              LNode := TTreeNode(AParent).AddChild(LRows[ARow].Caption, LRows[ARow].SubText);
            end;

            FBinder.Remember(LNode, LRows[ARow].Rec);
            Result := LNode;
          end);

        for var LNode in AllNodes do
        begin
          if not LNode.HasChildren then
          begin
            Continue;
          end;

          var LOpen := FAutoExpand;
          if not LExpanded.TryGetValue(FBinder.IdOf(LNode), LOpen) then
          begin
            LOpen := FAutoExpand;
          end;

          LNode.Expanded := LOpen;
        end;
      end;
    finally
      RootNodes.EndUpdate;
      EndUpdate;
    end;

    BuildFlatList;
    Invalidate;
  finally
    LExpanded.Free;
  end;
end;

procedure TDBTreeView.DblClick;
begin
  FBinder.BeginInput;
  try
    inherited;
  finally
    FBinder.EndInput;
  end;
end;

procedure TDBTreeView.DoNodeSelect(ANode: TTreeNode);
begin
  { 이벤트보다 먼저 옮긴다 — OnNodeSelected 처리기가 데이터셋에서 그 레코드를 읽을 수 있다. }
  if FBinder <> nil then
  begin
    FBinder.GotoRecord(ANode);
  end;

  inherited;
end;

function TDBTreeView.GetDataSource: TDataSource;
begin
  Result := FBinder.DataSource;
end;

function TDBTreeView.GetKeyField: string;
begin
  Result := FBinder.KeyField;
end;

procedure TDBTreeView.DoNodeDrop(ADragNode: TTreeNode; ADropIndex: Integer);
begin
  if not Assigned(ADragNode) then
  begin
    inherited;

    Exit;
  end;

  var LOldParent := ADragNode.Parent;

  inherited;

  { 주의: 끌어 옮긴 결과로 <b>부모가 달라졌으면</b> 그 레코드의 ParentField 에 쓴다. 쓰지 않으면 화면에서만 옮겨지고
    다음에 다시 읽을 때 제자리로 돌아간다. 같은 부모 안의 순서는 데이터셋의 순서가 정하므로 쓰지 않는다.
    쓸 수 없는 데이터셋이거나 저장이 거부되면 바인더가 다시 읽어 저장된 자리로 되돌린다. }
  if (ADragNode.Parent = LOldParent) or (FParentField = '') then
  begin
    Exit;
  end;

  if not FBinder.CanWrite then
  begin
    RefreshData;

    Exit;
  end;

  var LParentKey: Variant := Null;
  if ADragNode.Parent <> nil then
  begin
    var LRecord: TDBBoardRecord;
    if FBinder.Find(ADragNode.Parent, LRecord) then
    begin
      LParentKey := LRecord.Key;
    end;
  end;

  var LField := FParentField;
  FBinder.WriteRecord(ADragNode,
    procedure(ADataSet: TDataSet)
    begin
      ADataSet.FieldByName(LField).Value := LParentKey;
    end);
end;

procedure TDBTreeView.KeyDown(var AKey: Word; AShift: TShiftState);
begin
  FBinder.BeginInput;
  try
    inherited;
  finally
    FBinder.EndInput;
  end;
end;

procedure TDBTreeView.MouseDown(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer);
begin
  FBinder.BeginInput;
  try
    inherited;
  finally
    FBinder.EndInput;
  end;
end;

procedure TDBTreeView.MouseUp(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer);
begin
  FBinder.BeginInput;
  try
    inherited;
  finally
    FBinder.EndInput;
  end;
end;

function TDBTreeView.NodeId(ANode: TTreeNode): string;
begin
  Result := FBinder.IdOf(ANode);
end;

procedure TDBTreeView.Notification(AComponent: TComponent; AOperation: TOperation);
begin
  inherited;

  if (AOperation = opRemove) and (FBinder <> nil) then
  begin
    FBinder.SourceRemoved(AComponent);
  end;
end;

function TDBTreeView.RebuildCount: Integer;
begin
  Result := FBinder.BuildCount;
end;

procedure TDBTreeView.RefreshData;
begin
  FBinder.Rebuild;
end;

procedure TDBTreeView.SelectId(const AId: string);
begin
  var LTarget: TTreeNode := nil;
  if AId <> '' then
  begin
    for var LNode in AllNodes do
    begin
      if FBinder.IdOf(LNode) = AId then
      begin
        LTarget := LNode;
        Break;
      end;
    end;
  end;

  if LTarget = nil then
  begin
    SelectedIndex := -1;
    Exit;
  end;

  if SelectedNode = LTarget then
  begin
    Exit;
  end;

  { 접힌 가지 안의 노드는 표시 목록에 없어 고를 수 없다 — 조상을 펼친다. }
  var LOpened := False;
  var LParent := LTarget.Parent;
  while LParent <> nil do
  begin
    if not LParent.Expanded then
    begin
      LParent.Expanded := True;
      LOpened := True;
    end;

    LParent := LParent.Parent;
  end;

  if LOpened then
  begin
    BuildFlatList;
  end;

  SelectNode(LTarget);

  { 검색 필터에 걸러진 노드는 고를 수 없다 — 다른 레코드의 노드가 골라진 채 남지 않게 지운다. }
  if SelectedNode <> LTarget then
  begin
    SelectedIndex := -1;
  end;
end;

procedure TDBTreeView.SetCaptionField(const AValue: string);
begin
  if FCaptionField <> AValue then
  begin
    FCaptionField := AValue;
    FBinder.Rebuild;
  end;
end;

procedure TDBTreeView.SetDataSource(AValue: TDataSource);
begin
  FBinder.DataSource := AValue;
end;

procedure TDBTreeView.SetKeyField(const AValue: string);
begin
  FBinder.KeyField := AValue;
end;

procedure TDBTreeView.SetParentField(const AValue: string);
begin
  if FParentField <> AValue then
  begin
    FParentField := AValue;
    FBinder.Rebuild;
  end;
end;

procedure TDBTreeView.SetSubTextField(const AValue: string);
begin
  if FSubTextField <> AValue then
  begin
    FSubTextField := AValue;
    FBinder.Rebuild;
  end;
end;

{$ENDREGION}

{$REGION 'TDBOrgChart'}

constructor TDBOrgChart.Create(AOwner: TComponent);
begin
  inherited;

  FBinder := TDBBoardBinder.Create(Self, BuildNodes, SelectId);
end;

destructor TDBOrgChart.Destroy;
begin
  FreeAndNil(FBinder);

  inherited;
end;

function TDBOrgChart.AllNodes: TArray<TOrgNode>;
begin
  var LList := TList<TOrgNode>.Create;
  try
    for var I := 0 to Roots.Count - 1 do
    begin
      LList.Add(Roots[I]);
    end;

    var LHead := 0;
    while LHead < LList.Count do
    begin
      var LNode := LList[LHead];
      Inc(LHead);

      for var I := 0 to LNode.Children.Count - 1 do
      begin
        LList.Add(LNode.Children[I]);
      end;
    end;

    Result := LList.ToArray;
  finally
    LList.Free;
  end;
end;

procedure TDBOrgChart.BuildNodes(const ACursor: IDataCursor);
begin
  FBinder.ClearRecords;

  BeginUpdate;
  Roots.BeginUpdate;
  try
    { 컬렉션으로 지운다 — 조상이 그 길에서 선택 포인터를 끊는다. }
    Roots.Clear;

    if ACursor <> nil then
    begin
      var LRows := DbReadHierarchy(FBinder, ACursor, FParentField, FCaptionField, FSubTextField);

      DbBuildHierarchy(LRows,
        function(AParent: TObject; ARow: Integer): TObject
        begin
          var LNode: TOrgNode;
          if AParent = nil then
          begin
            LNode := Roots.Add(LRows[ARow].Caption, LRows[ARow].SubText);
          end
          else
          begin
            LNode := TOrgNode(AParent).AddChild(LRows[ARow].Caption, LRows[ARow].SubText);
          end;

          FBinder.Remember(LNode, LRows[ARow].Rec);
          Result := LNode;
        end);
    end;
  finally
    Roots.EndUpdate;
    EndUpdate;
  end;

  Invalidate;
end;

function TDBOrgChart.GetDataSource: TDataSource;
begin
  Result := FBinder.DataSource;
end;

function TDBOrgChart.GetKeyField: string;
begin
  Result := FBinder.KeyField;
end;

procedure TDBOrgChart.UIAElementInvoke(const AId: Integer);
begin
  FBinder.BeginInput;
  try
    inherited;

    // 보조기술로 고른 것도 사용자의 선택이다 — 데이터셋을 그 레코드로 옮긴다.
    if SelectedNode <> nil then
    begin
      FBinder.GotoRecord(SelectedNode);
    end;
  finally
    FBinder.EndInput;
  end;
end;

procedure TDBOrgChart.UIAElementSelect(const AId: Integer);
begin
  FBinder.BeginInput;
  try
    inherited;

    if SelectedNode <> nil then
    begin
      FBinder.GotoRecord(SelectedNode);
    end;
  finally
    FBinder.EndInput;
  end;
end;

procedure TDBOrgChart.KeyDown(var AKey: Word; AShift: TShiftState);
begin
  FBinder.BeginInput;
  try
    var LBefore := SelectedNode;

    inherited;

    if (SelectedNode <> nil) and (SelectedNode <> LBefore) then
    begin
      FBinder.GotoRecord(SelectedNode);
    end;
  finally
    FBinder.EndInput;
  end;
end;

procedure TDBOrgChart.MouseDown(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer);
begin
  FBinder.BeginInput;
  try
    { 조상이 고르기 전에 먼저 옮긴다 — OnNodeClick 처리기가 데이터셋에서 그 레코드를 읽을 수 있다. }
    if AButton = mbLeft then
    begin
      var LNode := NodeAt(AX, AY);
      if (LNode <> nil) and (LNode <> SelectedNode) then
      begin
        FBinder.GotoRecord(LNode);
      end;
    end;

    inherited;
  finally
    FBinder.EndInput;
  end;
end;

function TDBOrgChart.NodeId(ANode: TOrgNode): string;
begin
  Result := FBinder.IdOf(ANode);
end;

procedure TDBOrgChart.Notification(AComponent: TComponent; AOperation: TOperation);
begin
  inherited;

  if (AOperation = opRemove) and (FBinder <> nil) then
  begin
    FBinder.SourceRemoved(AComponent);
  end;
end;

function TDBOrgChart.RebuildCount: Integer;
begin
  Result := FBinder.BuildCount;
end;

procedure TDBOrgChart.RefreshData;
begin
  FBinder.Rebuild;
end;

procedure TDBOrgChart.SelectId(const AId: string);
begin
  if AId = '' then
  begin
    Exit;
  end;

  for var LNode in AllNodes do
  begin
    if FBinder.IdOf(LNode) = AId then
    begin
      SelectNode(LNode);
      Exit;
    end;
  end;
end;

procedure TDBOrgChart.SetCaptionField(const AValue: string);
begin
  if FCaptionField <> AValue then
  begin
    FCaptionField := AValue;
    FBinder.Rebuild;
  end;
end;

procedure TDBOrgChart.SetDataSource(AValue: TDataSource);
begin
  FBinder.DataSource := AValue;
end;

procedure TDBOrgChart.SetKeyField(const AValue: string);
begin
  FBinder.KeyField := AValue;
end;

procedure TDBOrgChart.SetParentField(const AValue: string);
begin
  if FParentField <> AValue then
  begin
    FParentField := AValue;
    FBinder.Rebuild;
  end;
end;

procedure TDBOrgChart.SetSubTextField(const AValue: string);
begin
  if FSubTextField <> AValue then
  begin
    FSubTextField := AValue;
    FBinder.Rebuild;
  end;
end;

{$ENDREGION}

{$REGION 'TDBKanban'}

constructor TDBKanban.Create(AOwner: TComponent);
begin
  inherited;

  AllowCardDelete := False;
  AllowCardEdit := False;
  CardButtons := [];
  ShowAddButton := False;

  FBinder := TDBBoardBinder.Create(Self, BuildCards, SelectId);
end;

destructor TDBKanban.Destroy;
begin
  FreeAndNil(FBinder);

  inherited;
end;

procedure TDBKanban.BuildCards(const ACursor: IDataCursor);
begin
  FBinder.ClearRecords;

  BeginUpdate;
  try
    { 카드마다 배치를 다시 재지 않게 열의 카드 목록을 잠근다. 도중에 붙는 열(AutoColumns)은 잠그지 않는다. }
    var LLocked := Columns.Count;
    for var I := 0 to LLocked - 1 do
    begin
      Columns[I].Cards.BeginUpdate;
    end;

    try
      { 컬렉션으로 지운다 — 조상이 그 길에서 선택·끌기·편집 포인터를 끊는다. }
      for var I := 0 to LLocked - 1 do
      begin
        Columns[I].Cards.Clear;
      end;

      if ACursor <> nil then
      begin
        var LStatusIdx := ACursor.IndexOfField(FStatusField);
        var LCaptionIdx := ACursor.IndexOfField(FCaptionField);
        var LTextIdx := ACursor.IndexOfField(FTextField);
        var LLaneIdx := ACursor.IndexOfField(FLaneField);

        for var LRow := 0 to ACursor.RecordCount - 1 do
        begin
          var LRecord: TDBBoardRecord;
          if not FBinder.ReadRecord(ACursor, LRow, LRecord) then
          begin
            Break;
          end;

          var LStatus := CursorRaw(ACursor, LStatusIdx);
          var LColumn := ColumnOfStatus(LStatus);
          if (LColumn = nil) and FAutoColumns and (LStatus <> '') then
          begin
            LColumn := Columns.Add(LStatus, LStatus);
          end;

          if LColumn = nil then
          begin
            Continue;
          end;

          var LCard := LColumn.Cards.Add(CursorText(ACursor, LCaptionIdx), CursorText(ACursor, LTextIdx),
            CursorRaw(ACursor, LLaneIdx));
          LCard.Key := LRecord.Id;
          FBinder.Remember(LCard, LRecord);
        end;
      end;
    finally
      for var I := 0 to LLocked - 1 do
      begin
        Columns[I].Cards.EndUpdate;
      end;
    end;
  finally
    EndUpdate;
  end;

  BoardChanged;
end;

function TDBKanban.ColumnOfStatus(const AStatus: string): TKanbanColumn;
begin
  for var I := 0 to Columns.Count - 1 do
  begin
    if SameText(ColumnStatus(Columns[I]), AStatus) then
    begin
      Exit(Columns[I]);
    end;
  end;

  Result := nil;
end;

function TDBKanban.ColumnStatus(AColumn: TKanbanColumn): string;
begin
  if AColumn = nil then
  begin
    Exit('');
  end;

  Result := AColumn.Key;
  if Result = '' then
  begin
    Result := AColumn.Caption;
  end;
end;

procedure TDBKanban.DblClick;
begin
  FBinder.BeginInput;
  try
    inherited;
  finally
    FBinder.EndInput;
  end;
end;

procedure TDBKanban.DoCardClick(ACard: TKanbanCard);
begin
  { 이벤트보다 먼저 옮긴다 — OnCardClick 처리기가 데이터셋에서 그 레코드를 읽을 수 있다. }
  if FBinder <> nil then
  begin
    FBinder.GotoRecord(ACard);
  end;

  inherited;
end;

procedure TDBKanban.DoCardMoved(const AInfo: TKanbanMoveInfo);
begin
  if (FBinder <> nil) and MoveNeedsWrite(AInfo) then
  begin
    var LColumnChanged := AInfo.FromColumn <> AInfo.ToColumn;
    var LStatus := ColumnStatus(AInfo.ToColumn);
    var LLaneChanged := (FLaneField <> '') and (Lanes.Count > 0) and (AInfo.FromLane <> AInfo.ToLane);
    var LLane := AInfo.ToLane;

    { 주의: 저장이 거부되면 여기서 예외가 올라가고 OnCardMoved 는 나가지 않는다 — 옮겨지지 않은 것이다.
      카드는 바인더가 다시 만들어 저장된 열로 돌려놓는다. }
    FBinder.WriteRecord(AInfo.Card,
      procedure(ADataSet: TDataSet)
      begin
        if LColumnChanged then
        begin
          ADataSet.FieldByName(FStatusField).AsString := LStatus;
        end;

        if LLaneChanged then
        begin
          ADataSet.FieldByName(FLaneField).AsString := LLane;
        end;
      end);
  end;

  inherited;
end;

function TDBKanban.DoCardMoving(const AInfo: TKanbanMoveInfo): Boolean;
begin
  Result := inherited DoCardMoving(AInfo);

  { 쓸 수 없는 데이터셋이면 옮기기 자체를 받지 않는다 — 카드가 제자리로 돌아가는 것이 곧 설명이다. }
  if Result and (FBinder <> nil) and MoveNeedsWrite(AInfo) then
  begin
    var LDs := FBinder.DataSet;
    Result := FBinder.CanWrite;

    if Result and (AInfo.FromColumn <> AInfo.ToColumn) then
    begin
      Result := LDs.FindField(FStatusField) <> nil;
    end;
  end;
end;

function TDBKanban.FindCardById(const AId: string): TKanbanCard;
begin
  for var I := 0 to Columns.Count - 1 do
  begin
    var LCards := Columns[I].Cards;
    for var J := 0 to LCards.Count - 1 do
    begin
      if (LCards[J].Key = AId) and (FBinder.IdOf(LCards[J]) = AId) then
      begin
        Exit(LCards[J]);
      end;
    end;
  end;

  Result := nil;
end;

function TDBKanban.GetDataSource: TDataSource;
begin
  Result := FBinder.DataSource;
end;

function TDBKanban.GetKeyField: string;
begin
  Result := FBinder.KeyField;
end;

function TDBKanban.IsRebuilding: Boolean;
begin
  Result := (FBinder <> nil) and FBinder.Reading;
end;

procedure TDBKanban.KeyDown(var AKey: Word; AShift: TShiftState);
begin
  FBinder.BeginInput;
  try
    var LBefore := SelectedCard;

    inherited;

    if (SelectedCard <> nil) and (SelectedCard <> LBefore) then
    begin
      FBinder.GotoRecord(SelectedCard);
    end;
  finally
    FBinder.EndInput;
  end;
end;

procedure TDBKanban.MouseDown(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer);
begin
  FBinder.BeginInput;
  try
    inherited;
  finally
    FBinder.EndInput;
  end;
end;

procedure TDBKanban.MouseUp(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer);
begin
  { 주의: 조상은 카드를 옮긴 뒤에도 그 카드 포인터로 날아가는 자리를 잰다. 저장 뒤의 다시 만들기가 그 사이에
    카드를 지우지 않게, 조상의 처리가 끝날 때까지 미룬다. }
  FBinder.BeginInput;
  try
    inherited;
  finally
    FBinder.EndInput;
  end;
end;

function TDBKanban.MoveNeedsWrite(const AInfo: TKanbanMoveInfo): Boolean;
begin
  Result := (AInfo.FromColumn <> AInfo.ToColumn) or
    ((FLaneField <> '') and (Lanes.Count > 0) and (AInfo.FromLane <> AInfo.ToLane));
end;

procedure TDBKanban.Notification(AComponent: TComponent; AOperation: TOperation);
begin
  inherited;

  if (AOperation = opRemove) and (FBinder <> nil) then
  begin
    FBinder.SourceRemoved(AComponent);
  end;
end;

function TDBKanban.RebuildCount: Integer;
begin
  Result := FBinder.BuildCount;
end;

procedure TDBKanban.RefreshData;
begin
  FBinder.Rebuild;
end;

procedure TDBKanban.SelectId(const AId: string);
begin
  if AId = '' then
  begin
    SetSelectedCard(nil);
  end
  else
  begin
    SetSelectedCard(FindCardById(AId));
  end;
end;

procedure TDBKanban.SetCaptionField(const AValue: string);
begin
  if FCaptionField <> AValue then
  begin
    FCaptionField := AValue;
    FBinder.Rebuild;
  end;
end;

procedure TDBKanban.SetDataSource(AValue: TDataSource);
begin
  FBinder.DataSource := AValue;
end;

procedure TDBKanban.SetKeyField(const AValue: string);
begin
  FBinder.KeyField := AValue;
end;

procedure TDBKanban.SetLaneField(const AValue: string);
begin
  if FLaneField <> AValue then
  begin
    FLaneField := AValue;
    FBinder.Rebuild;
  end;
end;

procedure TDBKanban.SetStatusField(const AValue: string);
begin
  if FStatusField <> AValue then
  begin
    FStatusField := AValue;
    FBinder.Rebuild;
  end;
end;

procedure TDBKanban.SetTextField(const AValue: string);
begin
  if FTextField <> AValue then
  begin
    FTextField := AValue;
    FBinder.Rebuild;
  end;
end;

{$ENDREGION}

{$REGION 'TDBGantt'}

constructor TDBGantt.Create(AOwner: TComponent);
begin
  inherited;

  FBinder := TDBBoardBinder.Create(Self, BuildTasks, SelectId);
end;

destructor TDBGantt.Destroy;
begin
  FreeAndNil(FBinder);

  inherited;
end;

procedure TDBGantt.BuildTasks(const ACursor: IDataCursor);
begin
  FBinder.ClearRecords;

  BeginUpdate;
  Tasks.BeginUpdate;
  try
    Tasks.Clear;

    if ACursor <> nil then
    begin
      var LCaptionIdx := ACursor.IndexOfField(FCaptionField);
      var LStartIdx := ACursor.IndexOfField(FStartField);
      var LFinishIdx := ACursor.IndexOfField(FFinishField);
      var LProgressIdx := ACursor.IndexOfField(FProgressField);
      var LDependsIdx := ACursor.IndexOfField(FDependsOnField);

      var LIndexOfId := TDictionary<string, Integer>.Create;
      var LDepends := TList<string>.Create;
      try
        for var LRow := 0 to ACursor.RecordCount - 1 do
        begin
          var LRecord: TDBBoardRecord;
          if not FBinder.ReadRecord(ACursor, LRow, LRecord) then
          begin
            Break;
          end;

          var LStart: TDateTime;
          var LFinish: TDateTime;
          var LHasStart := CursorDate(ACursor, LStartIdx, LStart);
          var LHasFinish := CursorDate(ACursor, LFinishIdx, LFinish);

          { 날짜가 없는 레코드도 줄은 차지한다 — 빼면 그 아래 줄부터 레코드와 한 칸씩 어긋난다. }
          if not LHasStart then
          begin
            if LHasFinish then
            begin
              LStart := LFinish;
            end
            else
            begin
              LStart := Date;
            end;
          end;

          if not LHasFinish then
          begin
            LFinish := LStart;
          end;

          var LTask := Tasks.Add(CursorText(ACursor, LCaptionIdx), LStart, LFinish);

          var LProgress: Double;
          if CursorFloat(ACursor, LProgressIdx, LProgress) then
          begin
            if FProgressPercent then
            begin
              LProgress := LProgress / 100;
            end;

            LTask.Progress := LProgress;
          end;

          FBinder.Remember(LTask, LRecord);
          LIndexOfId.AddOrSetValue(LRecord.Id, LTask.Index);
          LDepends.Add(CursorRaw(ACursor, LDependsIdx));
        end;

        { 선행 작업은 키로 적혀 있고 조상은 인덱스를 받는다 — 전부 만든 뒤에야 바꿀 수 있다. }
        for var I := 0 to LDepends.Count - 1 do
        begin
          if LDepends[I] = '' then
          begin
            Continue;
          end;

          var LIndex := -1;
          if not LIndexOfId.TryGetValue(LDepends[I], LIndex) then
          begin
            if not LIndexOfId.TryGetValue(CRecNoPrefix + LDepends[I], LIndex) then
            begin
              LIndex := -1;
            end;
          end;

          if (LIndex >= 0) and (LIndex <> I) then
          begin
            Tasks[I].DependsOn := LIndex;
          end;
        end;
      finally
        LDepends.Free;
        LIndexOfId.Free;
      end;
    end;
  finally
    Tasks.EndUpdate;
    EndUpdate;
  end;

  Invalidate;
end;

function TDBGantt.GetDataSource: TDataSource;
begin
  Result := FBinder.DataSource;
end;

function TDBGantt.GetKeyField: string;
begin
  Result := FBinder.KeyField;
end;

procedure TDBGantt.UIAElementInvoke(const AId: Integer);
begin
  FBinder.BeginInput;
  try
    inherited;

    // 보조기술로 고른 것도 사용자의 선택이다 — 데이터셋을 그 레코드로 옮긴다.
    if SelectedTask <> nil then
    begin
      FBinder.GotoRecord(SelectedTask);
    end;
  finally
    FBinder.EndInput;
  end;
end;

procedure TDBGantt.UIAElementSelect(const AId: Integer);
begin
  FBinder.BeginInput;
  try
    inherited;

    if SelectedTask <> nil then
    begin
      FBinder.GotoRecord(SelectedTask);
    end;
  finally
    FBinder.EndInput;
  end;
end;

procedure TDBGantt.DoTaskChanged(ATask: TGanttTask);
begin
  { 주의: 끌어 옮긴 기간을 그 레코드의 시작·끝 필드에 쓴다. 쓰지 않으면 화면에서만 옮겨지고 다시 읽을 때
    제자리로 돌아간다. 쓸 수 없는 데이터셋이거나 저장이 거부되면 다시 읽어 저장된 기간으로 되돌린다. }
  if (FStartField = '') or not FBinder.CanWrite then
  begin
    RefreshData;

    Exit;
  end;

  var LStart := ATask.Start;
  var LFinish := ATask.Finish;
  var LStartField := FStartField;
  var LFinishField := FFinishField;

  FBinder.WriteRecord(ATask,
    procedure(ADataSet: TDataSet)
    begin
      FieldSetDateTime(ADataSet.FieldByName(LStartField), LStart);

      if LFinishField <> '' then
      begin
        FieldSetDateTime(ADataSet.FieldByName(LFinishField), LFinish);
      end;
    end);

  inherited;
end;

procedure TDBGantt.KeyDown(var AKey: Word; AShift: TShiftState);
begin
  FBinder.BeginInput;
  try
    var LBefore := SelectedTask;

    inherited;

    if (SelectedTask <> nil) and (SelectedTask <> LBefore) then
    begin
      FBinder.GotoRecord(SelectedTask);
    end;
  finally
    FBinder.EndInput;
  end;
end;

procedure TDBGantt.MouseDown(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer);
begin
  FBinder.BeginInput;
  try
    var LBefore := SelectedTask;

    inherited;

    if (SelectedTask <> nil) and (SelectedTask <> LBefore) then
    begin
      FBinder.GotoRecord(SelectedTask);
    end;
  finally
    FBinder.EndInput;
  end;
end;

procedure TDBGantt.Notification(AComponent: TComponent; AOperation: TOperation);
begin
  inherited;

  if (AOperation = opRemove) and (FBinder <> nil) then
  begin
    FBinder.SourceRemoved(AComponent);
  end;
end;

function TDBGantt.RebuildCount: Integer;
begin
  Result := FBinder.BuildCount;
end;

procedure TDBGantt.RefreshData;
begin
  FBinder.Rebuild;
end;

procedure TDBGantt.SelectId(const AId: string);
begin
  if AId = '' then
  begin
    Exit;
  end;

  for var I := 0 to Tasks.Count - 1 do
  begin
    if FBinder.IdOf(Tasks[I]) <> AId then
    begin
      Continue;
    end;

    { 주의: 조상의 선택 인덱스에는 세터가 없다. 접근성 경로의 「고르기」가 같은 일(인덱스 대입 + 보이게 스크롤)을
      이벤트 없이 하므로 그것을 쓴다. }
    if SelectedTask <> Tasks[I] then
    begin
      UIAElementSelect(I);
    end;

    Exit;
  end;
end;

procedure TDBGantt.SetCaptionField(const AValue: string);
begin
  if FCaptionField <> AValue then
  begin
    FCaptionField := AValue;
    FBinder.Rebuild;
  end;
end;

procedure TDBGantt.SetDataSource(AValue: TDataSource);
begin
  FBinder.DataSource := AValue;
end;

procedure TDBGantt.SetDependsOnField(const AValue: string);
begin
  if FDependsOnField <> AValue then
  begin
    FDependsOnField := AValue;
    FBinder.Rebuild;
  end;
end;

procedure TDBGantt.SetFinishField(const AValue: string);
begin
  if FFinishField <> AValue then
  begin
    FFinishField := AValue;
    FBinder.Rebuild;
  end;
end;

procedure TDBGantt.SetKeyField(const AValue: string);
begin
  FBinder.KeyField := AValue;
end;

procedure TDBGantt.SetProgressField(const AValue: string);
begin
  if FProgressField <> AValue then
  begin
    FProgressField := AValue;
    FBinder.Rebuild;
  end;
end;

procedure TDBGantt.SetProgressPercent(AValue: Boolean);
begin
  if FProgressPercent <> AValue then
  begin
    FProgressPercent := AValue;
    FBinder.Rebuild;
  end;
end;

procedure TDBGantt.SetStartField(const AValue: string);
begin
  if FStartField <> AValue then
  begin
    FStartField := AValue;
    FBinder.Rebuild;
  end;
end;

function TDBGantt.TaskId(ATask: TGanttTask): string;
begin
  Result := FBinder.IdOf(ATask);
end;

{$ENDREGION}

{$REGION 'TDBScheduler'}

constructor TDBScheduler.Create(AOwner: TComponent);
begin
  inherited;

  FBinder := TDBBoardBinder.Create(Self, BuildEvents, SelectId);
end;

destructor TDBScheduler.Destroy;
begin
  FreeAndNil(FBinder);

  inherited;
end;

procedure TDBScheduler.BuildEvents(const ACursor: IDataCursor);
begin
  FBinder.ClearRecords;

  { 누르고 있던 일정이 지워진다 — 놓을 때 해제된 일정을 읽지 않게 한다. }
  FPressed := nil;

  BeginUpdate;
  Events.BeginUpdate;
  try
    { 컬렉션으로 지운다 — 조상이 그 길에서 선택·끌기·판정 목록의 포인터를 끊는다. }
    Events.Clear;

    if ACursor <> nil then
    begin
      var LCaptionIdx := ACursor.IndexOfField(FCaptionField);
      var LStartIdx := ACursor.IndexOfField(FStartField);
      var LFinishIdx := ACursor.IndexOfField(FFinishField);
      var LAllDayIdx := ACursor.IndexOfField(FAllDayField);
      var LResourceIdx := ACursor.IndexOfField(FResourceField);

      for var LRow := 0 to ACursor.RecordCount - 1 do
      begin
        var LRecord: TDBBoardRecord;
        if not FBinder.ReadRecord(ACursor, LRow, LRecord) then
        begin
          Break;
        end;

        var LStart: TDateTime;
        var LFinish: TDateTime;
        if not CursorDate(ACursor, LStartIdx, LStart) then
        begin
          Continue;
        end;

        if not CursorDate(ACursor, LFinishIdx, LFinish) then
        begin
          LFinish := LStart;
        end;

        var LEvent := Events.Add(CursorText(ACursor, LCaptionIdx), LStart, LFinish);
        LEvent.AllDay := CursorBool(ACursor, LAllDayIdx);

        if (LResourceIdx >= 0) and not ACursor.IsNull(LResourceIdx) then
        begin
          LEvent.ResourceIndex := Integer(ACursor.GetAsInteger(LResourceIdx));
        end;

        FBinder.Remember(LEvent, LRecord);
      end;
    end;
  finally
    Events.EndUpdate;
    EndUpdate;
  end;

  Invalidate;
end;

function TDBScheduler.EventId(AEvent: TSchedulerEvent): string;
begin
  Result := FBinder.IdOf(AEvent);
end;

function TDBScheduler.IsEventsStored: Boolean;
begin
  Result := inherited IsEventsStored and (DataSource = nil);
end;

function TDBScheduler.GetDataSource: TDataSource;
begin
  Result := FBinder.DataSource;
end;

function TDBScheduler.GetKeyField: string;
begin
  Result := FBinder.KeyField;
end;

function TDBScheduler.HasEvent(AEvent: TSchedulerEvent): Boolean;
begin
  for var I := 0 to Events.Count - 1 do
  begin
    if Events[I] = AEvent then
    begin
      Exit(True);
    end;
  end;

  Result := False;
end;

procedure TDBScheduler.UIAElementInvoke(const AId: Integer);
begin
  FBinder.BeginInput;
  try
    inherited;

    // 보조기술로 고른 것도 사용자의 선택이다 — 데이터셋을 그 레코드로 옮긴다.
    if SelectedEvent <> nil then
    begin
      FBinder.GotoRecord(SelectedEvent);
    end;
  finally
    FBinder.EndInput;
  end;
end;

procedure TDBScheduler.UIAElementSelect(const AId: Integer);
begin
  FBinder.BeginInput;
  try
    inherited;

    if SelectedEvent <> nil then
    begin
      FBinder.GotoRecord(SelectedEvent);
    end;
  finally
    FBinder.EndInput;
  end;
end;

procedure TDBScheduler.KeyDown(var AKey: Word; AShift: TShiftState);
begin
  FBinder.BeginInput;
  try
    inherited;
  finally
    FBinder.EndInput;
  end;
end;

procedure TDBScheduler.MouseDown(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer);
begin
  FBinder.BeginInput;
  try
    inherited;

    FPressed := nil;

    { 조상은 끄는 일정과 끌기 전 시각을 내놓지 않는다. 누른 일정(= 방금 골라진 것)의 시각을 따로 적어 두고
      놓을 때 견준다. }
    var LEvent := SelectedEvent;
    if (AButton = mbLeft) and (LEvent <> nil) and HasEvent(LEvent) then
    begin
      FPressed := LEvent;
      FPressedStart := LEvent.Start;
      FPressedFinish := LEvent.Finish;

      FBinder.GotoRecord(LEvent);
    end;
  finally
    FBinder.EndInput;
  end;
end;

procedure TDBScheduler.MouseUp(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer);
begin
  FBinder.BeginInput;
  try
    inherited;

    var LEvent := FPressed;
    FPressed := nil;

    { OnEventChanged 처리기가 일정을 지웠을 수 있다 — 아직 있는지 보고 쓴다. }
    if (LEvent <> nil) and HasEvent(LEvent) and
       ((LEvent.Start <> FPressedStart) or (LEvent.Finish <> FPressedFinish)) then
    begin
      PostEvent(LEvent);
    end;
  finally
    FBinder.EndInput;
  end;
end;

procedure TDBScheduler.Notification(AComponent: TComponent; AOperation: TOperation);
begin
  inherited;

  if (AOperation = opRemove) and (FBinder <> nil) then
  begin
    FBinder.SourceRemoved(AComponent);
  end;
end;

function TDBScheduler.PostEvent(AEvent: TSchedulerEvent): Boolean;
begin
  if AEvent = nil then
  begin
    Exit(False);
  end;

  var LStart := AEvent.Start;
  var LFinish := AEvent.Finish;

  Result := FBinder.WriteRecord(AEvent,
    procedure(ADataSet: TDataSet)
    begin
      FieldSetDateTime(ADataSet.FieldByName(FStartField), LStart);

      if FFinishField <> '' then
      begin
        FieldSetDateTime(ADataSet.FieldByName(FFinishField), LFinish);
      end;
    end);
end;

function TDBScheduler.RebuildCount: Integer;
begin
  Result := FBinder.BuildCount;
end;

procedure TDBScheduler.RefreshData;
begin
  FBinder.Rebuild;
end;

procedure TDBScheduler.SelectId(const AId: string);
begin
  // 데이터셋의 현재 레코드에 해당하는 일정을 강조한다. 일정이 없는 레코드(시작이 NULL)면 강조를 지운다.
  var LFound: TSchedulerEvent := nil;
  if AId <> '' then
  begin
    for var I := 0 to Events.Count - 1 do
    begin
      if FBinder.IdOf(Events[I]) = AId then
      begin
        LFound := Events[I];
        Break;
      end;
    end;
  end;

  SelectedEvent := LFound;
end;

procedure TDBScheduler.SetAllDayField(const AValue: string);
begin
  if FAllDayField <> AValue then
  begin
    FAllDayField := AValue;
    FBinder.Rebuild;
  end;
end;

procedure TDBScheduler.SetCaptionField(const AValue: string);
begin
  if FCaptionField <> AValue then
  begin
    FCaptionField := AValue;
    FBinder.Rebuild;
  end;
end;

procedure TDBScheduler.SetDataSource(AValue: TDataSource);
begin
  FBinder.DataSource := AValue;
end;

procedure TDBScheduler.SetFinishField(const AValue: string);
begin
  if FFinishField <> AValue then
  begin
    FFinishField := AValue;
    FBinder.Rebuild;
  end;
end;

procedure TDBScheduler.SetKeyField(const AValue: string);
begin
  FBinder.KeyField := AValue;
end;

procedure TDBScheduler.SetResourceField(const AValue: string);
begin
  if FResourceField <> AValue then
  begin
    FResourceField := AValue;
    FBinder.Rebuild;
  end;
end;

procedure TDBScheduler.SetStartField(const AValue: string);
begin
  if FStartField <> AValue then
  begin
    FStartField := AValue;
    FBinder.Rebuild;
  end;
end;

{$ENDREGION}



end.
