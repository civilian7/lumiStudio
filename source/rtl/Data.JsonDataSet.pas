/// <summary>
///   TJsonDataSet: an adapter that exposes a System.Json DOM (TJsonArray) as a TDataSet cursor without copying values.
///   The storage is the attached TJsonArray itself (each item a TJsonObject), and cell reads go straight to the JSON
///   typed accessors at GetFieldData time (extra memory = only the FView index and the schema).
///   Editing writes through to the DOM (Edit/Insert/Append/Delete): at Post, typed values per schema type are written
///   directly into the target TJsonObject. ChangesToJson gives the changes as a payload for resending to REST.
///
///   Lifetime contract: a DOM attached with OwnsJson=False must not be freed externally while the dataset is open (only
///   a reference is held: freeing it first is undefined behavior). With OwnsJson=True this dataset frees it on
///   Detach/destruction. Editing is allowed on a non-owned DOM, but then the original DOM itself is changed (it is
///   write-through, not a copy): the caller must be aware of this when attaching without ownership.
///   Single thread assumed (same as the TMemDataset base).
///
///   Warning: bookmark contract after deletion: a bookmark is the FArray item index (ItemIdx) itself. Delete physically
///   removes the item from the array, so the indexes of all items after the deleted one shift down by 1. A bookmark
///   captured before a deletion may, even if still within range ([0, FArray.Count)) afterwards, no longer point to the
///   same logical row (BookmarkValid only checks the range and does not guarantee logical identity): after an edit
///   (deletion), do not reuse previously kept bookmarks without re-verifying (re-capturing) them.
///
///   Warning: contract types (REST service contract §3): decimal=ftFMTBCD/ftBCD (JSON number, exact if it is an
///   amount (Currency range, up to 4 decimal places) or has up to 15 significant digits; beyond that Post raises
///   EDatabaseError), text/json=ftWideMemo (string), bytes=ftBlob (base64 string), date='yyyy-mm-dd', time='hh:nn:ss',
///   datetime='yyyy-mm-ddThh:nn:ss.zzzZ'.
///   Warning: the value of a datetime field is UTC: on read the 'Z' string is left as is, and on write 'Z' is
///   appended without conversion. (If only writing treated it as local and converted, it would shift by the time zone
///   offset on every edit.)
/// </summary>
unit Data.JsonDataSet;

interface

{$REGION 'uses'}
uses
  System.Classes,
  System.Generics.Collections,
  Data.DB,
  Data.CalcRows,
  System.Json;
{$ENDREGION}

resourcestring
  SSaveNoKeyFields = '저장: 키 필드가 없습니다 — KeyFields 를 정하거나 필드의 ProviderFlags 에 pfInKey 를 켜십시오';
  SSaveNoServiceId = '저장: %s API(%sServiceId)가 없습니다';
  SSaveKindInsert = '추가';
  SSaveKindUpdate = '수정';
  SSaveKindDelete = '삭제';
  SAttachArrayNil = 'AttachArray: 배열이 nil 입니다';
  SAttachJsonRootNil = 'AttachJson: JSON 루트가 nil 입니다';
  SAttachJsonEmptyText = 'AttachJson: 빈 JSON 텍스트는 부착할 수 없습니다';
  SAttachNotAllowedWhileOpen = 'Attach: 데이터셋이 열려 있는 동안에는 부착할 수 없습니다. 먼저 Close 하십시오';
  SAttachJsonRootNotArray = 'AttachJson: 루트가 배열이 아닙니다 — RootPath 로 배열 위치를 지정하십시오';
  SAttachJsonRootPathNotObject = 'AttachJson: RootPath "%s" 해석 불가 — 루트가 오브젝트가 아닙니다';
  SAttachJsonRootPathEmptySegment = 'AttachJson: RootPath "%s" 에 빈 구간이 있습니다';
  SAttachJsonRootPathSegmentNotFound = 'AttachJson: RootPath 구간 "%s" 이(가) 없습니다 (경로: %s)';
  SAttachJsonRootPathMiddleSegmentIsArray = 'AttachJson: RootPath 중간 구간 "%s" 이(가) 배열입니다 — 경로는 오브젝트를 거쳐 배열로 끝나야 합니다';
  SAttachJsonRootPathLastSegmentNotArray = 'AttachJson: RootPath 마지막 구간 "%s" 이(가) 배열이 아닙니다';
  SAttachJsonRootPathSegmentNull = 'AttachJson: RootPath 구간 "%s" 이(가) null 입니다';
  SAttachJsonRootPathSegmentNotObjectOrArray = 'AttachJson: RootPath 구간 "%s" 이(가) 오브젝트/배열이 아닙니다';
  SOpenNoAttachedJson = 'Open: 부착된 JSON 이 없습니다 — AttachArray/AttachJson 을 먼저 호출하십시오';
  SPostTargetNotObject = 'Post: 대상 항목이 오브젝트가 아니라 편집할 수 없습니다';
  SPostFieldTypeEditNotSupported = 'Post: 필드 "%s" 타입은 편집을 지원하지 않습니다';
  SSetFieldDataNestedCellNotEditable = 'SetFieldData: 필드 "%s" 은(는) 중첩 오브젝트/배열(직렬화 텍스트) 셀이라 편집할 수 없습니다';
  SIndexFieldNamesFieldNotFound = 'IndexFieldNames: 필드 "%s" 없음';
  SIndexFieldNamesUnknownDirective = 'IndexFieldNames: 알 수 없는 지시어 "%s"';
  SPostDecimalTooPrecise = 'Post: 필드 "%s" 의 값 %s 는 유효 숫자가 15자리를 넘어 JSON 숫자로 정확히 담을 수 없습니다';
  SPostDecimalNotNumber = 'Post: 필드 "%s" 의 값을 십진수로 바꿀 수 없습니다';
  SReplaceRowWhileEditing = 'ReplaceCurrentRowValues: 편집 중에는 값을 반영할 수 없습니다 — 먼저 Post 또는 Cancel 하십시오';

type
  /// <summary>The unit for calling the save API of each kind: several records at once as an array, or one at a time.</summary>
  TSaveCallMode = (smArray, smEachRow);

  /// <summary>Kind of save: same as the sending order (delete → update → insert).</summary>
  TSaveKind = (skDelete, skUpdate, skInsert);

  /// <summary>
  ///   One save call: the subclass (service/REST) actually sends it. APayload is owned by the caller. On success True
  ///   and AResponse (freed by the receiver, nil if none); on failure False and AError.
  /// </summary>
  TSaveCallFunc = reference to function(const AServiceId: string; APayload: TJsonObject;
    out AResponse: TJsonObject; out AError: string): Boolean;

  /// <summary>
  ///   Dataset directly on a JSON DOM. Attach the DOM with AttachArray/AttachJson, then Open.
  ///   The schema is taken from user FieldDefs first; if empty it is inferred from the first SchemaSampleCount items.
  ///   Editing (Edit/Insert/Append/Delete) works by DOM write-through when ReadOnly=False (default).
  /// </summary>
  [ComponentPlatforms(pfidWindows)]
  TJsonDataSet = class(TCalcRowsDataSet)
  private type
    /// <summary>One sort key: result of parsing IndexFieldNames.</summary>
    TSortKey = record
      FieldName: string;
      DataType: TFieldType;
      Descending: Boolean;
      CaseInsensitive: Boolean;
    end;

    /// <summary>Schwartzian pre-extracted sort cell: avoids re-accessing JSON in the comparison loop.</summary>
    TSortCell = record
      IsNull: Boolean;
      I: Int64;    // Integer/boolean class
      N: Double;   // Real/date class
      S: string;   // String class
    end;

    /// <summary>Prepares Locate/Lookup keys: case folding etc. computed once outside the loop.</summary>
    TPreparedKey = record
      RawValue: Variant;
      FoldedStr: string;
      IsStringClass: Boolean;
    end;

    /// <summary>
    ///   A set of objects that keeps insertion order: containment and removal are by hash, so O(1).
    /// </summary>
    /// <remarks>
    ///   Warning: the change tracking lists used TList's Contains/Remove, so fixing k rows was O(k²).
    ///   The order is the order ChangesToJson emits, so it must be kept: numbers are assigned on insertion and sorted on
    ///   retrieval.
    /// </remarks>
    TOrderedObjectSet = class
    private
      FItems: TDictionary<TJsonObject, Int64>;
      FNextSeq: Int64;
      function  GetCount: Integer;
    public
      constructor Create;
      destructor Destroy; override;
      /// <summary>Inserts with the last sequence number. False without changing the order if already present.</summary>
      function  Add(AObj: TJsonObject): Boolean;
      /// <summary>Empties all and restarts numbering from 0. Does not free objects (only references are held).</summary>
      procedure Clear;
      /// <summary>Whether it is in: a hash lookup, so O(1).</summary>
      function  Contains(AObj: TJsonObject): Boolean;
      /// <summary>Removes from the set (does not free). False if it was not there.</summary>
      function  Remove(AObj: TJsonObject): Boolean;
      /// <summary>Returns them in insertion order.</summary>
      function  ToArray: TArray<TJsonObject>;
      /// <summary>Number of objects in the set.</summary>
      property Count: Integer read GetCount;
    end;

    /// <summary>One value Post will write to the DOM: all are collected first, so writing happens only after all converted.</summary>
    TPendingKind = (
      pwkNull,
      pwkString,
      pwkInt,
      pwkCurrency,
      pwkFloat,
      pwkBool
    );

    TPendingWrite = record
      B: Boolean;
      C: Currency;
      F: Double;
      I: Int64;
      Kind: TPendingKind;
      Name: string;
      S: string;
    end;
  private
    FAppendBatchDepth: Integer;      // Nesting depth of BeginAppendBatch: if greater than 0, an insert Post does not rebuild the view
    FAppendBatchDirty: Boolean;      // Whether rows were appended while sorted or filtered during the batch: EndAppendBatch rebuilds the view once
    FAppendBatchLastItem: Integer;   // Index of the last item appended during the batch: when it ends the cursor follows that row
    FArray: TJsonArray;              // The attached array (reference only if not owned)
    FCurrentRecord: Integer;         // 0-based against FView. -1=BOF, FView.Count=EOF
    FCursorOpen: Boolean;
    FDeleted: TList<TJsonObject>;    // Objects deleted and Extracted from the array (owned by the adapter: for ChangesToJson/freeing)
    FCalcRows: TObjectDictionary<TJsonObject, TJsonObject>;   // row → that row's fkInternalCalc values (values owned)
    FInternalCalc: TArray<TField>;   // fkInternalCalc fields (while open)
    FInternalCalcDefs: TArray<string>;   // What was added to FieldDefs for those fields: removed on close
    FDecimalAsString: Boolean;      // Writes decimal exactly as a JSON string (no 15-digit limit)
    FDetectIso8601Dates: Boolean;
    FEditActive: Boolean;            // Whether FEditRow is active (dsEdit/dsInsert)
    FEditNew: Boolean;               // Row being inserted: there is no original item
    FEditRow: TDictionary<string, Variant>;  // Edit buffer during dsEdit/dsInsert (field name → value, only touched fields)
    FFieldDefsInferred: Boolean;     // Whether FieldDefs came from automatic inference (Clear on Close to infer again)
    FFilterItemIdx: Integer;         // Index of the active item during the OnFilterRecord callback (-1=inactive)
    FIndexFieldNames: string;
    FInserted: TOrderedObjectSet;    // References to inserted objects (the array owns them: the list only references)
    FOwnsJson: Boolean;
    FReadOnly: Boolean;
    FRoot: TJsonBaseObject;          // Root to free when owned (parent of FArray when RootPath is used)
    FRootPath: string;
    FSchemaSampleCount: Integer;
    FSortKeys: TArray<TSortKey>;
    FUpdated: TOrderedObjectSet;     // References to modified objects (the array owns them: the list only references; excluding Inserted)
    FView: TList<Integer>;           // Display order → FArray item index
    FOriginals: TObjectDictionary<TJsonObject, TJsonObject>;  // Values before the first modification (rows modified, or modified then deleted): values owned
    FKeyFields: string;
    FInsertServiceId: string;
    FUpdateServiceId: string;
    FDeleteServiceId: string;
    FInsertCallMode: TSaveCallMode;
    FUpdateCallMode: TSaveCallMode;
    FDeleteCallMode: TSaveCallMode;
    FSendOriginalValues: Boolean;
    function  KeyObjectOf(AObj: TJsonObject; const AKeys: TArray<string>): TJsonObject;
    { fkInternalCalc fields: values are in a separate object per row. Putting them in the row's JSON would send them to the server }
    procedure ReadyInternalCalcFields;
    procedure DropInternalCalcDefs;
    function  IsInternalCalc(const AName: string): Boolean;
    function  CalcRowOf(AObj: TJsonObject): TJsonObject;
    { A row changed to received values: make it recalculate }
    procedure ForgetCalc(AObj: TJsonObject);
    procedure StoreInternalCalc(AField: TField; const AValue: Variant);
    { Cell: nil if absent. A cell written as null is given as is }
    function  FindCell(AObj: TJsonObject; const AName: string): PJsonDataValue;
    { Position of the row being read. -1 if there is no row to look at, as for the old value of an inserted row }
    function  ReadItemIdx: Int64;
    { Whether the row being edited is read. Then AFound is whether the edit buffer has a value; otherwise read from the original item }
    function  ReadsEdit(AField: TField; out AValue: Variant; out AFound: Boolean): Boolean;
    { Carries over the values of a row the server gave }
    procedure TakeValues(AObj, ASrc: TJsonObject);
    procedure WritePending(AObj: TJsonObject; const AWrite: TPendingWrite);
    procedure MergeReturned(AObj, ASrc: TJsonObject);
    procedure CommitChange(AKind: TSaveKind; AObj: TJsonObject);
    procedure RefreshAfterChanges;
    procedure ApplyEditRowToObject(AObj: TJsonObject);
    procedure ApplyFilterToView;
    procedure ApplySortToView;
    function  BufferToVariant(AField: TField; const ABuffer: TValueBuffer): Variant;
    function  CompareSortCells(const ALeft, ARight: TSortCell; ADataType: TFieldType; ACaseInsensitive: Boolean): Integer;
    function  ExtractSortCell(AItemIdx: Integer; const AFieldName: string; ADataType: TFieldType): TSortCell;
    function  GetCellText(AField: TField; out AText: string): Boolean;
    function  GetCellVariant(AItemIdx: Integer; const AFieldName: string; ADataType: TFieldType): Variant;
    function  GetChangeCount: Integer;
    function  GetItemObject(AItemIdx: Integer): TJsonObject;
    function  IsJsonFieldDefsStored: Boolean;
    procedure InferFieldDefs;
    procedure InternalAttach(ARoot: TJsonBaseObject; AArray: TJsonArray; AOwnsJson: Boolean);
    function  ParseIndexFieldNames(const AText: string): TArray<TSortKey>;
    procedure RebuildView;
    procedure RebuildViewAfterAppend(AItemIdx: Integer);
    function  ResolveRootArray(ARoot: TJsonBaseObject; const APath: string): TJsonArray;
    { AForServer: raises if a number cannot be held exactly as a JSON number }
    function  ToPendingWrite(AField: TField; const AValue: Variant; AForServer: Boolean = True): TPendingWrite;
    procedure ViewChanged;
    function  WriteVariantToBuffer(const AValue: Variant; AField: TField; var ABuffer: TValueBuffer): Boolean;
    procedure CheckCellEditable(AField: TField);
    procedure CheckRequiredFields;
    function  CurrentItem(AField: TField): PJsonDataValue;   // Cell of the current row: nil if absent or null
    procedure StoreEditValue(AField: TField; const AValue: Variant);
    procedure SetIndexFieldNames(const AValue: string);
    procedure SetSchemaSampleCount(const AValue: Integer);
  protected
    /// <summary>What a changed row sends (caller's). A descendant that sends otherwise overrides it.</summary>
    function  PayloadOf(AKind: TSaveKind; AObj: TJsonObject; const AKeys: TArray<string>): TJsonObject; virtual;
    /// <summary>Where a kind of change goes (its service id) and how it is called; empty: no place is set.</summary>
    function  SaveTargetOf(AKind: TSaveKind; out AMode: TSaveCallMode): string; virtual;
    { Calculated fields: asked by TCalcRowsDataSet }
    function  FilteredRow: Int64; override;
    function  RowOfRecNo(ARecNo: Integer): Int64; override;
    function  ShowsNoRow: Boolean; override;
    function  EditsRow: Boolean; override;
    function  MakeCalcExpressions: TCalcExpressions; override;
    function  InternalCalcCount: Integer; override;
    function  InternalCalcField(AIndex: Integer): TField; override;
    function  EditedInternalCalc: TArray<Variant>; override;
    function  WantsInternalCalc(ARow: Int64; AOnlyBlank: Boolean): Boolean; override;
    { Copy of a row to send: the names of calculated and lookup fields are removed }
    function  SentCopy(AObj: TJsonObject): TJsonObject;
    function  GetBookmarkFlag(Buffer: TRecBuf): TBookmarkFlag; override;
    procedure GetBookmarkData(Buffer: TRecBuf; Data: TBookmark); override;
    function  GetCanModify: Boolean; override;
    function  GetRecNo: Integer; override;
    function  GetRecord(Buffer: TRecBuf; GetMode: TGetMode; DoCheck: Boolean): TGetResult; override;
    function  GetRecordCount: Integer; override;
    function  GetRecordSize: Word; override;
    procedure InternalCancel; override;
    procedure InternalClose; override;
    procedure InternalDelete; override;
    procedure InternalEdit; override;
    procedure InternalFirst; override;
    procedure InternalGotoBookmark(Bookmark: TBookmark); override;
    procedure InternalHandleException; override;
    procedure InternalInitFieldDefs; override;
    procedure InternalInsert; override;
    procedure DoOnNewRecord; override;
    procedure InternalLast; override;
    procedure InternalOpen; override;
    procedure InternalPost; override;
    procedure InternalSetToRecord(Buffer: TRecBuf); override;
    function  IsCursorOpen: Boolean; override;
    procedure SetBookmarkFlag(Buffer: TRecBuf; Value: TBookmarkFlag); override;
    procedure SetBookmarkData(Buffer: TRecBuf; Data: TBookmark); override;
    procedure SetFieldData(Field: TField; Buffer: TValueBuffer); override;
    function  GetFieldCurrency(Field: TField; out Value: Currency): Boolean; override;
    function  SetFieldCurrency(Field: TField; const Value: Currency): Boolean; override;
    procedure SetFiltered(Value: Boolean); override;
    procedure SetOnFilterRecord(const Value: TFilterRecordEvent); override;
    procedure SetRecNo(Value: Integer); override;

    /// <summary>
    ///   Whether the server fills an empty Required field: if True, Post passes it empty. Asked only about fields whose
    ///   value was not touched in this edit (a field whose value was erased is always blocked). Default False.
    /// </summary>
    function  LeavesToServer(AField: TField): Boolean; virtual;

    /// <summary>
    ///   Replaces the DOM values of the current row with the values of <paramref name="ASrc"/> literally.
    ///   Keys not in the field list are skipped. Not recorded in change tracking (ChangesToJson).
    /// </summary>
    /// <param name="ASrc">Row the server returned (owned by the caller: only values are cloned).</param>
    /// <exception cref="EDatabaseError">While editing, or when the current item is not an object.</exception>
    /// <remarks>
    ///   Warning: applying by field assignment (Edit/Post) rewrites the values through the field types and changes their
    ///   representation: the concurrency key the server gave (e.g. a modification time string) would differ and the next
    ///   save would be rejected as a conflict. So it writes directly into the DOM.
    /// </remarks>
    procedure ReplaceCurrentRowValues(ASrc: TJsonObject);
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;

    /// <summary>
    ///   Attaches a TJsonArray directly. Raises if the dataset is open.
    ///   With AOwnsJson=True this dataset frees the array on destruction even without Detach/Close.
    /// </summary>
    /// <param name="AArray">Array to attach (each item must be a TJsonObject for field values to be exposed)</param>
    /// <param name="AOwnsJson">Whether ownership is transferred</param>
    /// <exception cref="EDatabaseError">Called while open, or AArray is nil</exception>
    procedure AttachArray(AArray: TJsonArray; AOwnsJson: Boolean);

    /// <summary>
    ///   Attaches a parsed JSON root. Follows ARootPath (a dotted path such as 'data.items', ''=use the RootPath
    ///   property) down to find a TJsonArray. Raises if it cannot be resolved: then ownership is not transferred (the
    ///   caller keeps it).
    /// </summary>
    /// <param name="AJson">Parsed JSON root (TJsonObject or TJsonArray)</param>
    /// <param name="ARootPath">Dotted path to the array. If an empty string, the RootPath property value is used</param>
    /// <param name="AOwnsJson">Whether ownership is transferred (default True)</param>
    /// <exception cref="EDatabaseError">Open state, nil root, path resolution failure</exception>
    procedure AttachJson(AJson: TJsonBaseObject; const ARootPath: string = ''; AOwnsJson: Boolean = True); overload;

    /// <summary>
    ///   Parses JSON text and attaches it (this dataset always owns it). Raises on parse failure.
    /// </summary>
    /// <param name="AJsonText">JSON text (an array if it starts with '[', otherwise RootPath is needed)</param>
    /// <param name="ARootPath">Dotted path to the array. If an empty string, the RootPath property value is used</param>
    /// <exception cref="EDatabaseError">Open state, empty text, path resolution failure</exception>
    procedure AttachJson(const AJsonText: string; const ARootPath: string = ''); overload;

    /// <summary>Detaches. If open, Closes first, and frees the DOM if owned.</summary>
    procedure DetachJson;

    /// <summary>
    ///   Searches the current view linearly by key field values and moves the cursor.
    ///   Supports loPartialKey (string prefix match) and loCaseInsensitive: same semantics as TMemDataset.
    /// </summary>
    function Locate(const KeyFields: string; const KeyValues: Variant; Options: TLocateOptions): Boolean; override;

    /// <summary>Does the same search as Locate but returns the result field values without moving the cursor.</summary>
    function Lookup(const KeyFields: string; const KeyValues: Variant; const ResultFields: string): Variant; override;

    /// <summary>Whether the bookmark is still valid (its row has not been deleted).</summary>
    function BookmarkValid(Bookmark: TBookmark): Boolean; override;
    /// <summary>Compares the order of two bookmarks (<c>TDataSet</c> contract).</summary>
    function CompareBookmarks(Bookmark1, Bookmark2: TBookmark): Integer; override;
    /// <summary>Reads a field value of the current record into the buffer (<c>TDataSet</c> contract).</summary>
    function GetFieldData(Field: TField; var Buffer: TValueBuffer): Boolean; override;

    /// <summary>
    ///   Creates a stream that reads and writes the value of a blob field (text/json=ftWideMemo, bytes=ftBlob, ftMemo).
    ///   A write-mode stream returns the value to the edit buffer when freed (Null if 0 bytes).
    /// </summary>
    /// <param name="Field">Target blob field.</param>
    /// <param name="Mode">Read/write mode.</param>
    /// <returns>A stream the caller frees.</returns>
    /// <exception cref="EDatabaseError">Write mode requested while not editing.</exception>
    function CreateBlobStream(Field: TField; Mode: TBlobStreamMode): TStream; override;

    /// <summary>
    ///   Starts handling several Append/Insert → Post as one batch. During the batch new rows are only appended to the
    ///   end of the view, and re-sorting (<see cref="IndexFieldNames"/>), re-filtering and updating linked controls are
    ///   done only once at <see cref="EndAppendBatch"/>.
    /// </summary>
    /// <remarks>
    ///   Warning: always batch when appending many rows with sorting or filtering on. Without batching, each Post
    ///   re-sorts the whole view, costing O(n² log n) for n rows.
    ///   <para>Always pair them: wrap in <c>try..finally</c>. Nesting is allowed, and only the outermost
    ///   <see cref="EndAppendBatch"/> rebuilds the view. During the batch new rows are at the end of the view
    ///   rather than at their sorted position and the filter is not yet applied. A modification or deletion during the
    ///   batch rebuilds the view as usual, so the appended rows then move to their places too.</para>
    /// </remarks>
    procedure BeginAppendBatch;

    /// <summary>
    ///   Closes the batch opened by <see cref="BeginAppendBatch"/>. When the outermost batch closes, sorting and filtering
    ///   are applied once, the cursor moves to the last appended row (the last row if filtered out), and linked controls
    ///   are notified: the same final state as appending one by one without batching.
    /// </summary>
    procedure EndAppendBatch;

    /// <summary>
    ///   Returns the changes tracked so far as a JSON object for a REST PATCH/PUT payload, in the form
    ///   {"inserted":[...],"updated":[...],"deleted":[...]}, where the items of each array are independent clones
    ///   unrelated to the originals: the caller owns the returned object and must Free it after use. Even if an
    ///   inserted/updated/deleted group is empty, its key exists as an empty array.
    /// </summary>
    /// <returns>A new TJsonObject with the three groups of changes (owned by the caller)</returns>
    function ChangesToJson: TJsonObject;

    /// <summary>
    ///   Resets change tracking (call after a successful send). Frees the objects kept for deletion tracking (FDeleted)
    ///   and empties the inserted/updated/deleted lists. Also called automatically on Attach/Detach.
    /// </summary>
    procedure ClearChanges;

    /// <summary>Whether the attached DOM is owned. Decided at AttachXxx time.</summary>
    property OwnsJson: Boolean read FOwnsJson;

    /// <summary>Number of tracked changes (sum of inserted+updated+deleted).</summary>
    property ChangeCount: Integer read GetChangeCount;

    /// <summary>
    ///   Key field names: KeyFields (separated by ; or ,) if present, otherwise the fields with pfInKey set in
    ///   ProviderFlags. When sending updates and deletes, this is the value telling the server "which row".
    /// </summary>
    function  KeyFieldNames: TArray<string>;
    /// <summary>Whether at least one of the per-kind save APIs (Insert/Update/DeleteServiceId) is set.</summary>
    function  HasPerKindSave: Boolean; virtual;
    /// <summary>
    ///   Saves with per-kind APIs, in the order delete → update → insert. For each kind, once as an array (smArray:
    ///   {"rows":[…]}) or one at a time (smEachRow). An insert is the whole row, an update is
    ///   {"key":{…},"values":{changed fields}} (+ "original" if SendOriginalValues), a delete is {"key":{…}}. Values in the
    ///   response (server-generated keys etc.) are applied to the rows: for an array, the response "rows" in order; one at
    ///   a time, the response's "row" (or the response itself if absent). Only the successful ones are removed from the
    ///   change list.
    ///   Warning: per-kind calls are not one transaction: on failure it stops there and leaves the remaining changes
    ///   (AError).
    /// </summary>
    /// <returns>Number of changes sent (successfully).</returns>
    function  ApplyChangesPerKind(const ACall: TSaveCallFunc; out AError: string): Integer;
    /// <summary>What would be sent, for tests and preview (owned by the caller).</summary>
    function  ChangePayload(AKind: TSaveKind; AObj: TJsonObject): TJsonObject;
    /// <summary>
    ///   Reverts all changes since the last save: modifications to the original values, deleted rows revived (appended at
    ///   the end), inserted rows removed.
    /// </summary>
    procedure CancelUpdates;
    /// <summary>Change targets of this kind (row objects, references only).</summary>
    function  ChangedObjects(AKind: TSaveKind): TArray<TJsonObject>;

    /// <summary>Key fields (separated by ; or ,) that identify a row when sending updates and deletes. If empty, the fields with pfInKey in ProviderFlags.</summary>
    property KeyFields: string read FKeyFields write FKeyFields;
    /// <summary>Service ID for sending inserted rows. If any of the three kind IDs is set, saving is split by kind (ApplyChangesPerKind).</summary>
    property InsertServiceId: string read FInsertServiceId write FInsertServiceId;
    /// <summary>Service ID for sending updated rows: {"key":{…},"values":{changed fields}}.</summary>
    property UpdateServiceId: string read FUpdateServiceId write FUpdateServiceId;
    /// <summary>Service ID for sending deleted rows: {"key":{…}}.</summary>
    property DeleteServiceId: string read FDeleteServiceId write FDeleteServiceId;
    /// <summary>Insert call unit: smArray: once with {"rows":[…]}, smEachRow: one at a time.</summary>
    property InsertCallMode: TSaveCallMode read FInsertCallMode write FInsertCallMode default smArray;
    /// <summary>Update call unit: smArray: once with {"rows":[…]}, smEachRow: one at a time.</summary>
    property UpdateCallMode: TSaveCallMode read FUpdateCallMode write FUpdateCallMode default smArray;
    /// <summary>Delete call unit: smArray: once with {"rows":[…]}, smEachRow: one at a time.</summary>
    property DeleteCallMode: TSaveCallMode read FDeleteCallMode write FDeleteCallMode default smArray;
    /// <summary>When sending updates, also sends the original values of the changed fields as "original" (for concurrent modification checks).</summary>
    property SendOriginalValues: Boolean read FSendOriginalValues write FSendOriginalValues default False;
  published
    property Active;
    /// <summary>Conditions a record must satisfy. Checked at Post.</summary>
    property Constraints;
    property FieldDefs stored IsJsonFieldDefsStored;
    property Filtered;

    /// <summary>
    ///   Writes decimal (ftFMTBCD/ftBCD) fields exactly as JSON strings (default False = JSON number, 15-digit
    ///   limit).
    /// </summary>
    /// <remarks>
    ///   Warning: for amounts and quantities, the server contract exchanges decimal as strings. Reading always reads a
    ///   string exactly into BCD, but writing with this off converts to Double and Post refuses beyond 15 digits. Turning
    ///   this on writes BCD as a string directly, with no digit loss or limit. Leave it off if the server contract is a
    ///   numeric decimal.
    /// </remarks>
    property DecimalAsString: Boolean read FDecimalAsString write FDecimalAsString default False;

    /// <summary>Infers ftDateTime if all string values are in ISO8601 format (default True).</summary>
    property DetectIso8601Dates: Boolean read FDetectIso8601Dates write FDetectIso8601Dates default True;

    /// <summary>
    ///   If True, all editing APIs (Edit/Insert/Append/Delete) raise (standard TDataSet CheckCanModify contract). Default
    ///   False: GetCanModify = (not ReadOnly) and (a DOM is attached).
    /// </summary>
    property ReadOnly: Boolean read FReadOnly write FReadOnly default False;

    /// <summary>
    ///   Multiple sort keys: 'Field [ASC|DESC] [CS|CIS]' joined with ';' (same syntax as TMemDataset).
    ///   An empty string keeps the original order of the attached array.
    /// </summary>
    property IndexFieldNames: string read FIndexFieldNames write SetIndexFieldNames;

    /// <summary>Dotted path where AttachJson finds the array (e.g. 'data.items'). Resolved at Attach time.</summary>
    property RootPath: string read FRootPath write FRootPath;

    /// <summary>Number of leading items used for automatic schema inference (default 50, 0 or less = all).</summary>
    property SchemaSampleCount: Integer read FSchemaSampleCount write SetSchemaSampleCount default 50;

    property BeforeOpen;
    property AfterOpen;
    property BeforeClose;
    property AfterClose;
    property BeforeScroll;
    property AfterScroll;
    property OnFilterRecord;
  end;

implementation

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Variants,
  System.Math,
  System.DateUtils,
  System.Generics.Defaults,
  System.StrUtils,
  System.NetEncoding,
  Data.SqlTimSt,
  Data.FmtBcd,
  Data.DBConsts,
  Data.MemoryDataSet,
  System.Lang;
{$ENDREGION}

const
  CInferMinStrSize = 20;    // 추론 문자열 필드 최소 Size
  CInferMaxStrSize = 1000;  // 추론 문자열 필드 상한 Size
  // 주의: System.Json 은 실수를 유효 숫자 15자리로 쓴다(DoubleToText) — 그 안이면 Double 을 거쳐도 글자가 그대로 돌아온다.
  CMaxExactDecimalDigits = 15;

// 필드 타입 → 비교/추출 클래스 판별 헬퍼(정수 계열 여부)
function IsIntegerType(AType: TFieldType): Boolean;
begin
  Result := AType in [ftInteger, ftLargeInt, ftSmallint, ftWord, ftByte, ftShortint, ftLongWord, ftAutoInc];
end;

function IsStringType(AType: TFieldType): Boolean;
begin
  Result := AType in [ftString, ftWideString, ftFixedChar, ftFixedWideChar];
end;

function IsFloatType(AType: TFieldType): Boolean;
begin
  Result := AType in [ftFloat, Data.DB.ftSingle, ftCurrency];
end;

function IsDateTimeType(AType: TFieldType): Boolean;
begin
  Result := AType in [ftDate, ftTime, ftDateTime, ftTimeStamp];
end;

function IsDecimalType(AType: TFieldType): Boolean;
begin
  Result := AType in [ftBCD, ftFMTBcd];
end;

function IsJsonBlobType(AType: TFieldType): Boolean;
begin
  Result := AType in [ftMemo, ftWideMemo, ftBlob];
end;

function SignificantDigits(const AText: string): Integer;
begin
  Result := 0;
  var LStarted := False;
  for var LCh in AText do
  begin
    if not CharInSet(LCh, ['0'..'9']) then
    begin
      Continue;
    end;

    if (LCh = '0') and not LStarted then
    begin
      Continue;
    end;

    LStarted := True;
    Inc(Result);
  end;
end;

function TryJsonItemToBcd(AItem: PJsonDataValue; out ABcd: TBcd): Boolean;
begin
  var LText := '';
  case AItem.Typ of
    jdtInt, jdtLong:
      begin
        LText := IntToStr(AItem.LongValue);
      end;
    jdtULong:
      begin
        LText := UIntToStr(AItem.ULongValue);
      end;
    jdtFloat:
      begin
        // 금액(소수 4자리까지)이면 15자리에서 자르지 않는다 — 100000000000.1234 는 유효 숫자가 16자리다.
        var LFloat := AItem.FloatValue;
        if (VarType(AItem.VariantValue) = varCurrency) or
          (Abs(LFloat) < 922337203685477.0) and (CurrToFloat(AItem.CurrencyValue) = LFloat) then
          LText := CurrToStr(AItem.CurrencyValue, TFormatSettings.Invariant)
        else
          LText := FloatToStrF(LFloat, ffGeneral, CMaxExactDecimalDigits, 0, TFormatSettings.Invariant);
      end;
    jdtString:
      begin
        LText := AItem.Value;
      end;
  else
    Exit(False);
  end;

  Result := TryStrToBcd(LText, ABcd, TFormatSettings.Invariant);
end;

function TryParseClockTime(const AText: string; out AValue: TDateTime): Boolean;
begin
  AValue := 0;
  var LParts := AText.Split([':']);
  if Length(LParts) <> 3 then
  begin
    Exit(False);
  end;

  var LSecParts := LParts[2].Split(['.']);
  var LHour := 0;
  var LMinute := 0;
  var LSecond := 0;
  var LMSec := 0;
  Result := TryStrToInt(LParts[0], LHour) and TryStrToInt(LParts[1], LMinute) and TryStrToInt(LSecParts[0], LSecond);
  if Result and (Length(LSecParts) > 1) then
  begin
    Result := TryStrToInt(Copy(LSecParts[1] + '00', 1, 3), LMSec);
  end;

  Result := Result and InRange(LHour, 0, 23) and InRange(LMinute, 0, 59) and InRange(LSecond, 0, 59)
    and TryEncodeTime(LHour, LMinute, LSecond, LMSec, AValue);
end;

function TryJsonItemToDateTime(AItem: PJsonDataValue; ADataType: TFieldType; out AValue: TDateTime): Boolean;
begin
  if AItem.Typ in [jdtDateTime, jdtUtcDateTime] then
  begin
    AValue := AItem.DateTimeValue;
    Exit(True);
  end;

  AValue := 0;
  if AItem.Typ <> jdtString then
  begin
    Exit(False);
  end;

  // time 은 계약 리터럴 'hh:nn:ss' 가 먼저다 — 전체 ISO 문자열을 담은 기존 ftTime 셀은 아래 경로로 읽는다.
  if (ADataType = ftTime) and TryParseClockTime(AItem.Value, AValue) then
  begin
    Exit(True);
  end;

  // 추론 정책과 같은 약속 — 'Z' 가 붙은 값은 UTC 그대로 둔다.
  Result := TryISO8601ToDate(AItem.Value, AValue, True);
end;

function DateTimeToContractText(ADataType: TFieldType; const AValue: TDateTime): string;
begin
  case ADataType of
    ftDate:
      begin
        Result := FormatDateTime('yyyy"-"mm"-"dd', AValue, TFormatSettings.Invariant);
      end;
    ftTime:
      begin
        Result := FormatDateTime('hh":"nn":"ss', AValue, TFormatSettings.Invariant);
      end;
  else
    Result := FormatDateTime('yyyy"-"mm"-"dd"T"hh":"nn":"ss"."zzz"Z"', AValue, TFormatSettings.Invariant);
  end;
end;

function BlobTextToBytes(ADataType: TFieldType; const AText: string): TBytes;
begin
  case ADataType of
    ftBlob:
      begin
        Result := TNetEncoding.Base64.DecodeStringToBytes(AText);
      end;
    ftMemo:
      begin
        Result := TEncoding.ANSI.GetBytes(AText);
      end;
  else
    Result := TEncoding.Unicode.GetBytes(AText);
  end;
end;

function BlobBytesToText(ADataType: TFieldType; const ABytes: TBytes): string;
begin
  case ADataType of
    ftBlob:
      begin
        // 주의: TNetEncoding.Base64 는 76자마다 줄을 바꾼다 — JSON 값에 줄바꿈을 섞지 않도록 줄 길이 0 으로 만든다.
        var LEncoding := TBase64Encoding.Create(0);
        try
          Result := LEncoding.EncodeBytesToString(ABytes);
        finally
          LEncoding.Free;
        end;
      end;
    ftMemo:
      begin
        Result := TEncoding.ANSI.GetString(ABytes);
      end;
  else
    Result := TEncoding.Unicode.GetString(ABytes);
  end;
end;

type
  /// <summary>블롭 필드 스트림 — 읽을 때 셀 값을 바이트로 펼치고, 쓰기 모드면 해제될 때 편집 버퍼에 되돌린다.</summary>
  TJsonBlobStream = class(TMemoryStream)
  private
    FDataSet: TJsonDataSet;
    FField: TField;
    FMode: TBlobStreamMode;
    FWritten: Boolean;
    FRefusal: TObject;   // OnValidate 의 예외 — 스트림을 다 치운 뒤에 낸다
  public
    constructor Create(ADataSet: TJsonDataSet; AField: TField; AMode: TBlobStreamMode);
    destructor Destroy; override;
    procedure FreeInstance; override;
    function  Write(const Buffer; Count: Longint): Longint; override;
  end;

{$REGION 'TJsonBlobStream'}

constructor TJsonBlobStream.Create(ADataSet: TJsonDataSet; AField: TField; AMode: TBlobStreamMode);
begin
  inherited Create;
  FDataSet := ADataSet;
  FField := AField;
  FMode := AMode;
  // bmWrite 는 비운 채 시작한다 — TBlobField.Clear 는 아무것도 쓰지 않고 해제해 Null 을 만든다.
  if AMode = bmWrite then
  begin
    Exit;
  end;

  var LText := '';
  if not FDataSet.GetCellText(FField, LText) then
  begin
    Exit;
  end;

  var LBytes := BlobTextToBytes(FField.DataType, LText);
  if Length(LBytes) > 0 then
  begin
    WriteBuffer(LBytes[0], Length(LBytes));
  end;

  // WriteBuffer 가 Write 를 거쳐 FWritten 을 세웠다 — 읽기만 한 bmReadWrite 스트림이 해제 때 쓰지 않게 되돌린다.
  FWritten := False;
  Position := 0;
end;

destructor TJsonBlobStream.Destroy;
begin
  if (FMode = bmWrite) or ((FMode = bmReadWrite) and FWritten) then
  begin
    var LValue: Variant := Null;
    if Size > 0 then
    begin
      var LBytes: TBytes;
      SetLength(LBytes, Size);
      Move(Memory^, LBytes[0], Size);
      LValue := BlobBytesToText(FField.DataType, LBytes);
    end;

    try
      FDataSet.StoreEditValue(FField, LValue);
    except
      FRefusal := TObject(AcquireExceptionObject);
    end;
  end;

  inherited;
end;

procedure TJsonBlobStream.FreeInstance;
begin
  var LRefusal := FRefusal;
  inherited;
  if Assigned(LRefusal) then
  begin
    raise LRefusal;
  end;
end;

function TJsonBlobStream.Write(const Buffer; Count: Longint): Longint;
begin
  FWritten := True;
  Result := inherited Write(Buffer, Count);
end;

{$ENDREGION}

{$REGION 'TJsonDataSet.TOrderedObjectSet'}

constructor TJsonDataSet.TOrderedObjectSet.Create;
begin
  inherited Create;
  FItems := TDictionary<TJsonObject, Int64>.Create;
end;

destructor TJsonDataSet.TOrderedObjectSet.Destroy;
begin
  FreeAndNil(FItems);
  inherited Destroy;
end;

function TJsonDataSet.TOrderedObjectSet.Add(AObj: TJsonObject): Boolean;
begin
  Result := not FItems.ContainsKey(AObj);
  if Result then
  begin
    FItems.Add(AObj, FNextSeq);
    Inc(FNextSeq);
  end;
end;

procedure TJsonDataSet.TOrderedObjectSet.Clear;
begin
  FItems.Clear;
  FNextSeq := 0;
end;

function TJsonDataSet.TOrderedObjectSet.Contains(AObj: TJsonObject): Boolean;
begin
  Result := FItems.ContainsKey(AObj);
end;

function TJsonDataSet.TOrderedObjectSet.GetCount: Integer;
begin
  Result := FItems.Count;
end;

function TJsonDataSet.TOrderedObjectSet.Remove(AObj: TJsonObject): Boolean;
begin
  Result := FItems.ContainsKey(AObj);
  if Result then
  begin
    FItems.Remove(AObj);
  end;
end;

function TJsonDataSet.TOrderedObjectSet.ToArray: TArray<TJsonObject>;
begin
  var LPairs := FItems.ToArray;
  TArray.Sort<TPair<TJsonObject, Int64>>(LPairs, TComparer<TPair<TJsonObject, Int64>>.Construct(
    function(const ALeft, ARight: TPair<TJsonObject, Int64>): Integer
    begin
      Result := CompareValue(ALeft.Value, ARight.Value);
    end));

  SetLength(Result, Length(LPairs));
  for var I := 0 to High(LPairs) do
  begin
    Result[I] := LPairs[I].Key;
  end;
end;

{$ENDREGION}

{$REGION 'TJsonDataSet'}

function TJsonDataSet.IsJsonFieldDefsStored: Boolean;
begin
  Result := FieldDefs.Count > 0;
end;

constructor TJsonDataSet.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  BookmarkSize := SizeOf(Int64);
  FView := TList<Integer>.Create;
  FEditRow := TDictionary<string, Variant>.Create;
  FCalcRows := TObjectDictionary<TJsonObject, TJsonObject>.Create([doOwnsValues]);
  FInserted := TOrderedObjectSet.Create;
  FUpdated := TOrderedObjectSet.Create;
  FDeleted := TList<TJsonObject>.Create;
  FOriginals := TObjectDictionary<TJsonObject, TJsonObject>.Create([doOwnsValues]);
  FCurrentRecord := -1;
  FFilterItemIdx := -1;
  FSchemaSampleCount := 50;
  FDetectIso8601Dates := True;
end;

destructor TJsonDataSet.Destroy;
begin
  if Active then
  begin
    Close;
  end;

  ClearChanges;   // FDeleted 보관분 해제

  if FOwnsJson then
  begin
    FreeAndNil(FRoot);
  end;

  FArray := nil;
  FreeAndNil(FView);
  FreeAndNil(FEditRow);
  FreeAndNil(FCalcRows);
  FreeAndNil(FInserted);
  FreeAndNil(FUpdated);
  FreeAndNil(FDeleted);
  FreeAndNil(FOriginals);
  inherited Destroy;
end;

procedure TJsonDataSet.AttachArray(AArray: TJsonArray; AOwnsJson: Boolean);
begin
  if not Assigned(AArray) then
  begin
    raise EDatabaseError.Create(SRes(@SAttachArrayNil));
  end;

  InternalAttach(AArray, AArray, AOwnsJson);
end;

procedure TJsonDataSet.AttachJson(AJson: TJsonBaseObject; const ARootPath: string; AOwnsJson: Boolean);
begin
  if not Assigned(AJson) then
  begin
    raise EDatabaseError.Create(SRes(@SAttachJsonRootNil));
  end;

  // 경로 해석을 먼저 시도 — 실패(예외) 시 소유권 이관 없음(호출자가 계속 소유)
  var LEffectivePath := ARootPath;
  if LEffectivePath = '' then
  begin
    LEffectivePath := FRootPath;
  end;

  var LArray := ResolveRootArray(AJson, LEffectivePath);
  InternalAttach(AJson, LArray, AOwnsJson);
  FRootPath := LEffectivePath;
end;

procedure TJsonDataSet.AttachJson(const AJsonText: string; const ARootPath: string);
begin
  var LRoot := TJsonBaseObject.Parse(AJsonText);
  if not Assigned(LRoot) then
  begin
    raise EDatabaseError.Create(SRes(@SAttachJsonEmptyText));
  end;

  try
    AttachJson(LRoot, ARootPath, True);
  except
    // 파싱본은 이 메서드가 만든 소유물 — 부착 실패 시 여기서 해제
    LRoot.Free;
    raise;
  end;
end;

procedure TJsonDataSet.DetachJson;
begin
  if Active then
  begin
    Close;
  end;

  if FOwnsJson then
  begin
    FreeAndNil(FRoot);
  end
  else
  begin
    FRoot := nil;
  end;

  FArray := nil;
  FOwnsJson := False;
  ClearChanges;   // 변경 추적 리셋(부착 DOM 이 바뀌므로 이전 DOM 기준 변경분은 무의미)
end;

procedure TJsonDataSet.InternalAttach(ARoot: TJsonBaseObject; AArray: TJsonArray; AOwnsJson: Boolean);
begin
  if Active then
  begin
    raise EDatabaseError.Create(SRes(@SAttachNotAllowedWhileOpen));
  end;

  DetachJson;
  FRoot := ARoot;
  FArray := AArray;
  FOwnsJson := AOwnsJson;
end;

function TJsonDataSet.ResolveRootArray(ARoot: TJsonBaseObject; const APath: string): TJsonArray;
begin
  if APath = '' then
  begin
    if not (ARoot is TJsonArray) then
    begin
      raise EDatabaseError.Create(SRes(@SAttachJsonRootNotArray));
    end;

    Exit(TJsonArray(ARoot));
  end;

  if not (ARoot is TJsonObject) then
  begin
    raise EDatabaseError.Create(SRes(@SAttachJsonRootPathNotObject, [APath]));
  end;

  var LCur := TJsonObject(ARoot);
  var LSegments := APath.Split(['.']);
  for var I := 0 to High(LSegments) do
  begin
    var LSeg := LSegments[I].Trim;
    if LSeg = '' then
    begin
      raise EDatabaseError.Create(SRes(@SAttachJsonRootPathEmptySegment, [APath]));
    end;

    if not LCur.Contains(LSeg) then
    begin
      raise EDatabaseError.Create(SRes(@SAttachJsonRootPathSegmentNotFound, [LSeg, APath]));
    end;

    case LCur.Types[LSeg] of
      jdtArray:
        begin
          if I <> High(LSegments) then
          begin
            raise EDatabaseError.Create(SRes(@SAttachJsonRootPathMiddleSegmentIsArray, [LSeg]));
          end;

          Exit(LCur.A[LSeg]);
        end;
      jdtObject:
        begin
          if I = High(LSegments) then
          begin
            raise EDatabaseError.Create(SRes(@SAttachJsonRootPathLastSegmentNotArray, [LSeg]));
          end;

          LCur := LCur.O[LSeg];
          if not Assigned(LCur) then
          begin
            raise EDatabaseError.Create(SRes(@SAttachJsonRootPathSegmentNull, [LSeg]));
          end;
        end;
    else
      raise EDatabaseError.Create(SRes(@SAttachJsonRootPathSegmentNotObjectOrArray, [LSeg]));
    end;
  end;

  // 도달 불가(위 루프에서 배열 반환 또는 예외) — 컴파일러 경고 억제용
  Result := nil;
end;

{ ---- 스키마 ---- }

procedure TJsonDataSet.InferFieldDefs;
type
  TInferClass = (
    icNone,
    icInt,
    icFloat,
    icBool,
    icDate,
    icStr,
    icText,   // jdtObject/jdtArray 직렬화 텍스트
    icMixed
  );
  TColInfo = record
    Name: string;
    Cls: TInferClass;
    MaxLen: Integer;
    AllIso: Boolean;   // 문자열 값 전부 ISO8601 인지(icStr 전용)
    HasValue: Boolean;
  end;
var
  LCols: TList<TColInfo>;
  LByName: TDictionary<string, Integer>;
begin
  LCols := TList<TColInfo>.Create;
  LByName := TDictionary<string, Integer>.Create;
  try
    var LSample := FArray.Count;
    if (FSchemaSampleCount > 0) and (FSchemaSampleCount < LSample) then
    begin
      LSample := FSchemaSampleCount;
    end;

    for var I := 0 to LSample - 1 do
    begin
      // 항목이 오브젝트가 아니면(스칼라/null) 추론에서 제외
      if FArray.Types[I] <> jdtObject then
      begin
        Continue;
      end;

      var LObj := FArray.O[I];
      if not Assigned(LObj) then
      begin
        Continue;
      end;

      for var K := 0 to LObj.Count - 1 do
      begin
        var LColIdx: Integer;
        if not LByName.TryGetValue(LObj.Names[K], LColIdx) then
        begin
          var LNew := Default(TColInfo);
          LNew.Name := LObj.Names[K];
          LNew.Cls := icNone;
          LNew.AllIso := True;
          LColIdx := LCols.Add(LNew);
          LByName.Add(LNew.Name, LColIdx);
        end;

        var LItem := LObj.Items[K];
        if LItem.IsNull then
        begin
          Continue;
        end;

        var LCol := LCols[LColIdx];
        LCol.HasValue := True;

        // 값의 타입 클래스 판정 + 텍스트 길이 추적(혼합/문자열 폴백 사이징용)
        var LCls: TInferClass;
        var LLen: Integer;
        case LItem.Typ of
          jdtInt, jdtLong, jdtULong:
            begin
              LCls := icInt;
              LLen := Length(LItem.Value);
            end;
          jdtFloat:
            begin
              LCls := icFloat;
              LLen := Length(LItem.Value);
            end;
          jdtBool:
            begin
              LCls := icBool;
              LLen := 5;
            end;
          jdtDateTime, jdtUtcDateTime:
            begin
              LCls := icDate;
              LLen := 24;
            end;
          jdtString:
            begin
              LCls := icStr;
              var LStr := LItem.Value;
              LLen := Length(LStr);
              if LCol.AllIso then
              begin
                var LDummy: TDateTime;
                LCol.AllIso := TryISO8601ToDate(LStr, LDummy, True);
              end;
            end;
          jdtArray:
            begin
              LCls := icText;
              LLen := Length(LItem.ArrayValue.ToJSON);
            end;
          jdtObject:
            begin
              LCls := icText;
              LLen := Length(LItem.ObjectValue.ToJSON);
            end;
        else
          Continue;
        end;

        if LLen > LCol.MaxLen then
        begin
          LCol.MaxLen := LLen;
        end;

        if LCol.Cls = icNone then
        begin
          LCol.Cls := LCls;
        end
        else
        if LCol.Cls <> LCls then
        begin
          LCol.Cls := icMixed;   // 서로 다른 타입 클래스 혼합 → 문자열 폴백
        end;

        LCols[LColIdx] := LCol;
      end;
    end;

    // FieldDefs 생성 — 최초 등장 순서 유지
    FieldDefs.Clear;
    for var C := 0 to LCols.Count - 1 do
    begin
      var LCol := LCols[C];
      var LType := ftWideString;
      var LSize := EnsureRange(LCol.MaxLen, CInferMinStrSize, CInferMaxStrSize);
      case LCol.Cls of
        icInt:
          begin
            LType := ftLargeint;
            LSize := 0;
          end;
        icFloat:
          begin
            LType := ftFloat;
            LSize := 0;
          end;
        icBool:
          begin
            LType := ftBoolean;
            LSize := 0;
          end;
        icDate:
          begin
            LType := ftDateTime;
            LSize := 0;
          end;
        icStr:
          begin
            if FDetectIso8601Dates and LCol.HasValue and LCol.AllIso then
            begin
              LType := ftDateTime;
              LSize := 0;
            end;
          end;
      end;

      FieldDefs.Add(LCol.Name, LType, LSize);
    end;
  finally
    LByName.Free;
    LCols.Free;
  end;
end;

procedure TJsonDataSet.InternalInitFieldDefs;
begin
  // 사용자 FieldDefs 우선 — Open 전 정의돼 있으면 그대로 사용(추론 산물이면 재추론)
  if (FieldDefs.Count > 0) and not FFieldDefsInferred then
  begin
    Exit;
  end;

  // 부착 전 FieldDefs.Update 등 RTL 경유 호출 방어 — 추론 원본이 없으면 아무것도 하지 않음
  if not Assigned(FArray) then
  begin
    Exit;
  end;

  InferFieldDefs;
  FFieldDefsInferred := True;
end;

{ ---- 커서 골격 (TMemDataset 이식) ---- }

function TJsonDataSet.GetRecordSize: Word;
begin
  Result := SizeOf(Int64);   // payload — RecInfo 는 TDataSet 표준 외에 별도
end;

function TJsonDataSet.GetRecordCount: Integer;
begin
  Result := FView.Count;
end;

function TJsonDataSet.GetRecord(Buffer: TRecBuf; GetMode: TGetMode; DoCheck: Boolean): TGetResult;
begin
  if FView.Count = 0 then
  begin
    Exit(grEOF);
  end;

  case GetMode of
    gmCurrent:
      if (FCurrentRecord < 0) or (FCurrentRecord >= FView.Count) then
      begin
        Exit(grError);
      end;
    gmNext:
      begin
        Inc(FCurrentRecord);
        if FCurrentRecord >= FView.Count then
        begin
          FCurrentRecord := FView.Count;
          Exit(grEOF);
        end;
      end;
    gmPrior:
      begin
        Dec(FCurrentRecord);
        if FCurrentRecord < 0 then
        begin
          FCurrentRecord := -1;
          Exit(grBOF);
        end;
      end;
  end;

  var LItemIdx := FView[FCurrentRecord];
  var LP := PRowBuffer(Pointer(Buffer));
  LP.Row := LItemIdx;
  LP.BookmarkFlag := bfCurrent;
  LP.Bookmark := LItemIdx;
  Result := grOK;

  GetCalcFields(Buffer);   // 계산 필드가 없으면 바로 돌아온다
end;

procedure TJsonDataSet.InternalFirst;
begin
  FCurrentRecord := -1;
end;

procedure TJsonDataSet.InternalLast;
begin
  FCurrentRecord := FView.Count;
end;

procedure TJsonDataSet.InternalGotoBookmark(Bookmark: TBookmark);
begin
  if Length(Bookmark) < SizeOf(Int64) then
  begin
    Exit;
  end;

  var LItemIdx := PInt64(@Bookmark[0])^;
  for var I := 0 to FView.Count - 1 do
  begin
    if FView[I] = LItemIdx then
    begin
      FCurrentRecord := I;
      Exit;
    end;
  end;

  FCurrentRecord := -1;
end;

procedure TJsonDataSet.InternalSetToRecord(Buffer: TRecBuf);
begin
  var LItemIdx := PRowBuffer(Pointer(Buffer)).Bookmark;
  for var I := 0 to FView.Count - 1 do
  begin
    if FView[I] = LItemIdx then
    begin
      FCurrentRecord := I;
      Exit;
    end;
  end;

  FCurrentRecord := -1;
end;

function TJsonDataSet.GetBookmarkFlag(Buffer: TRecBuf): TBookmarkFlag;
begin
  Result := PRowBuffer(Pointer(Buffer)).BookmarkFlag;
end;

procedure TJsonDataSet.SetBookmarkFlag(Buffer: TRecBuf; Value: TBookmarkFlag);
begin
  PRowBuffer(Pointer(Buffer)).BookmarkFlag := Value;
end;

procedure TJsonDataSet.GetBookmarkData(Buffer: TRecBuf; Data: TBookmark);
begin
  if Length(Data) >= SizeOf(Int64) then
  begin
    PInt64(@Data[0])^ := PRowBuffer(Pointer(Buffer)).Bookmark;
  end;
end;

procedure TJsonDataSet.SetBookmarkData(Buffer: TRecBuf; Data: TBookmark);
begin
  if Length(Data) >= SizeOf(Int64) then
  begin
    PRowBuffer(Pointer(Buffer)).Bookmark := PInt64(@Data[0])^;
  end;
end;

function TJsonDataSet.CompareBookmarks(Bookmark1, Bookmark2: TBookmark): Integer;
begin
  if (Length(Bookmark1) < SizeOf(Int64)) or (Length(Bookmark2) < SizeOf(Int64)) then
  begin
    Exit(0);
  end;

  var LV1 := PInt64(@Bookmark1[0])^;
  var LV2 := PInt64(@Bookmark2[0])^;
  Result := System.Math.CompareValue(LV1, LV2);
end;

function TJsonDataSet.BookmarkValid(Bookmark: TBookmark): Boolean;
begin
  if (Length(Bookmark) < SizeOf(Int64)) or not Assigned(FArray) then
  begin
    Exit(False);
  end;

  var LV := PInt64(@Bookmark[0])^;
  Result := (LV >= 0) and (LV < FArray.Count);
end;

procedure TJsonDataSet.SetRecNo(Value: Integer);
begin
  if (Value < 1) or (Value > FView.Count) then
  begin
    Exit;
  end;

  CheckBrowseMode;
  DoBeforeScroll;
  FCurrentRecord := Value - 1;
  Resync([rmCenter]);
  DoAfterScroll;
end;

function TJsonDataSet.GetRecNo: Integer;
begin
  if LookedRecNo > 0 then
  begin
    Exit(LookedRecNo);
  end;

  if (FCurrentRecord < 0) or (FCurrentRecord >= FView.Count) then
  begin
    Result := 0;
  end
  else
  begin
    Result := FCurrentRecord + 1;
  end;
end;

function TJsonDataSet.GetCanModify: Boolean;
begin
  Result := (not FReadOnly) and Assigned(FArray);
end;

function TJsonDataSet.IsCursorOpen: Boolean;
begin
  Result := FCursorOpen;
end;

procedure TJsonDataSet.InternalHandleException;
begin
  // RTL 기본 팝업 억제 — 예외는 호출자 흐름으로 전파
end;

procedure TJsonDataSet.InternalOpen;
begin
  if not Assigned(FArray) then
  begin
    raise EDatabaseError.Create(SRes(@SOpenNoAttachedJson));
  end;

  InternalInitFieldDefs;
  // DefaultFields(deprecated) 대체: 디자인타임 영속 필드가 없으면 런타임 자동 생성
  if not (lcPersistent in Fields.LifeCycles) then
  begin
    CreateFields;
  end;

  ReadyCalcExpressions;
  ReadyInternalCalcFields;
  BindFields(True);
  FCurrentRecord := -1;
  FCursorOpen := True;
  FCalcRows.Clear;
  CalcInternalRows(0, FArray.Count - 1, True);   // 정렬·필터가 읽기 전에

  // Open 전에 설정된 IndexFieldNames 를 이 시점(FieldDefs 확정 후)에 해석
  FSortKeys := ParseIndexFieldNames(FIndexFieldNames);
  RebuildView;
end;

procedure TJsonDataSet.InternalClose;
begin
  DropCalcExpressions;
  BindFields(False);
  if lcAutomatic in Fields.LifeCycles then
  begin
    DestroyFields;
  end;

  FCursorOpen := False;
  FView.Clear;
  FSortKeys := nil;
  FCalcRows.Clear;
  FInternalCalc := nil;
  DropInternalCalcDefs;

  // 추론 산물 FieldDefs 는 비움 — 다음 Open 에서 (새 DOM 기준) 재추론
  if FFieldDefsInferred then
  begin
    FieldDefs.Clear;
    FFieldDefsInferred := False;
  end;
end;

function TJsonDataSet.CreateBlobStream(Field: TField; Mode: TBlobStreamMode): TStream;
begin
  if (Mode <> bmRead) and not (State in dsEditModes + [dsInternalCalc]) then
  begin
    DatabaseError(SNotEditing, Self);
  end;

  Result := TJsonBlobStream.Create(Self, Field, Mode);
end;

function TJsonDataSet.GetCellText(AField: TField; out AText: string): Boolean;
begin
  AText := '';
  Result := False;
  if not FCursorOpen then
  begin
    Exit;
  end;

  var LEditValue: Variant;
  var LEdited: Boolean;
  if ReadsEdit(AField, LEditValue, LEdited) then
  begin
    if LEdited and not (VarIsNull(LEditValue) or VarIsEmpty(LEditValue)) then
    begin
      AText := VarToStr(LEditValue);
      Exit(True);
    end;

    if LEdited or FEditNew then
    begin
      Exit;
    end;
  end;

  var LItem := CurrentItem(AField);
  if not Assigned(LItem) then
  begin
    Exit;
  end;

  case LItem.Typ of
    jdtArray:
      begin
        AText := LItem.ArrayValue.ToJSON;
      end;
    jdtObject:
      begin
        AText := LItem.ObjectValue.ToJSON;
      end;
  else
    AText := LItem.Value;
  end;

  Result := True;
end;

procedure TJsonDataSet.StoreEditValue(AField: TField; const AValue: Variant);
begin
  if State = dsInternalCalc then
  begin
    StoreInternalCalc(AField, AValue);
    Exit;
  end;

  var LBefore: Variant;
  var LHadValue := FEditRow.TryGetValue(AField.FieldName, LBefore);
  FEditRow.AddOrSetValue(AField.FieldName, AValue);
  try
    ValidateNewValue(AField);
    if FEditActive then
    begin
      CheckFieldConstraint(AField);
    end;
  except
    if FEditActive then
    begin
      if LHadValue then
        FEditRow.AddOrSetValue(AField.FieldName, LBefore)
      else
        FEditRow.Remove(AField.FieldName);
    end;

    raise;
  end;

  // OnValidate 가 편집을 끝냈으면(Cancel) 알릴 변경이 없다
  if not FEditActive then
  begin
    Exit;
  end;

  SetModified(True);
  DataEvent(deFieldChange, NativeInt(AField));
end;

procedure TJsonDataSet.ReplaceCurrentRowValues(ASrc: TJsonObject);
begin
  CheckActive;
  // 주의: CheckBrowseMode 를 쓰지 않는다 — 그것은 편집 중인 행을 조용히 Post 해 버려, 사용자의 미확정 값과
  //   서버 값이 한 행에서 섞인다. 편집 중이면 부르는 쪽의 순서 오류이므로 예외로 알린다.
  if State in dsEditModes then
  begin
    raise EDatabaseError.Create(SRes(@SReplaceRowWhileEditing));
  end;

  if not Assigned(ASrc) or IsEmpty then
  begin
    Exit;
  end;

  // 주의: FCurrentRecord 가 아니라 활성 버퍼에서 읽는다 — Resync 뒤 내부 커서는 활성 행이 아닐 수 있다.
  var LItemIdx := Integer(PRowBuffer(Pointer(ActiveBuffer)).Row);
  var LObj := GetItemObject(LItemIdx);
  if not Assigned(LObj) then
  begin
    raise EDatabaseError.Create(SRes(@SPostTargetNotObject));
  end;

  TakeValues(LObj, ASrc);
  CalcInternalRows(LItemIdx, LItemIdx, False);

  if (Length(FSortKeys) > 0) or Filtered or Assigned(OnFilterRecord) then
  begin
    RebuildView;
  end;

  var LPos := FView.IndexOf(LItemIdx);
  if LPos >= 0 then
  begin
    FCurrentRecord := LPos;
  end
  else
  if FCurrentRecord >= FView.Count then
  begin
    FCurrentRecord := FView.Count - 1;   // 필터로 빠졌으면 마지막 행에 선다(InternalPost 와 같은 규칙)
  end;

  Resync([]);
end;

{ ---- 편집 (write-through) ---- }

procedure TJsonDataSet.InternalEdit;
begin
  if (FCurrentRecord < 0) or (FCurrentRecord >= FView.Count) then
  begin
    Exit;
  end;

  FEditRow.Clear;
  FEditActive := True;
  FEditNew := False;
end;

procedure TJsonDataSet.InternalInsert;
begin
  FEditRow.Clear;
  FEditActive := True;
  FEditNew := True;
end;

procedure TJsonDataSet.DoOnNewRecord;
begin
  AssignDefaultExpressions(Self);
  CalcInternalOfEdit;
  inherited;
end;

procedure TJsonDataSet.InternalCancel;
begin
  // Post 이전에는 DOM 을 전혀 건드리지 않는다(편집 버퍼 FEditRow 에만 누적) — 롤백할 것이 없다
  FEditRow.Clear;
  FEditActive := False;
end;

function TJsonDataSet.LeavesToServer(AField: TField): Boolean;
begin
  Result := False;
end;

procedure TJsonDataSet.CheckRequiredFields;
begin
  for var I := 0 to FieldCount - 1 do
  begin
    var LField := Fields[I];
    if not LField.Required or LField.ReadOnly or (LField.FieldKind <> fkData) or (LField.DataType = ftAutoInc) or
       not LField.IsNull then
    begin
      Continue;
    end;

    if FEditRow.ContainsKey(LField.FieldName) or not LeavesToServer(LField) then
    begin
      DatabaseErrorFmt(SNeedField, [LField.DisplayName], Self);
    end;
  end;
end;

procedure TJsonDataSet.InternalPost;
begin
  CalcInternalOfEdit;
  CheckRequiredFields;
  CheckRowConstraints(Self);
  case State of
    dsInsert:
      begin
        var LObj := FArray.AddObject;   // 배열 말미에 새 빈 오브젝트 추가(Insert/Append 모두 v1 은 말미 추가)
        try
          ApplyEditRowToObject(LObj);
        except
          // 실패 시 방금 추가한 빈 오브젝트를 되돌려 엔진 일관성을 유지한다
          FArray.Delete(FArray.Count - 1);
          raise;
        end;

        var LNewItemIdx := FArray.Count - 1;
        FInserted.Add(LObj);

        if FAppendBatchDepth > 0 then
        begin
          // 정렬·필터 재적용은 EndAppendBatch 가 한 번에 한다 — 그때까지는 뷰 끝에 둔다.
          FView.Add(LNewItemIdx);
          FCurrentRecord := FView.Count - 1;
          FAppendBatchLastItem := LNewItemIdx;
          if (Length(FSortKeys) > 0) or Filtered or Assigned(OnFilterRecord) then
          begin
            FAppendBatchDirty := True;
          end;
        end
        else
        begin
          RebuildViewAfterAppend(LNewItemIdx);
        end;
      end;
    dsEdit:
      begin
        if (FCurrentRecord < 0) or (FCurrentRecord >= FView.Count) then
        begin
          Exit;
        end;

        var LItemIdx := FView[FCurrentRecord];
        var LObj := GetItemObject(LItemIdx);
        if not Assigned(LObj) then
        begin
          raise EDatabaseError.Create(SRes(@SPostTargetNotObject));
        end;

        { 서버로 가지 않는 필드만 고쳤으면 변경이 아니다 }
        var LChanges := FEditRow.Count = 0;
        for var LName in FEditRow.Keys do
        begin
          LChanges := LChanges or not IsInternalCalc(LName);
        end;

        { 처음 고치기 전 값을 남긴다 — 수정을 보낼 때 「바뀐 필드」와 키(키가 바뀐 경우)를 알려고. 갓 추가한 행은 원래가 없다. }
        if LChanges and not FInserted.Contains(LObj) and not FOriginals.ContainsKey(LObj) then
        begin
          FOriginals.Add(LObj, LObj.Clone);
        end;

        ApplyEditRowToObject(LObj);

        if LChanges and not FInserted.Contains(LObj) and not FUpdated.Contains(LObj) then
        begin
          FUpdated.Add(LObj);   // 삽입 직후 수정(inserted 유지)은 제외 — 이미 FInserted 에 있음
        end;

        // 정렬/필터 활성 시 편집으로 위치가 바뀔 수 있음 — 뷰 재계산 + 커서가 행을 따라감
        if (Length(FSortKeys) > 0) or Filtered or Assigned(OnFilterRecord) then
        begin
          RebuildView;
          var LPos := FView.IndexOf(LItemIdx);
          if LPos >= 0 then
          begin
            FCurrentRecord := LPos;
          end
          else
          if FCurrentRecord >= FView.Count then
          begin
            FCurrentRecord := FView.Count - 1;
          end;
        end;
      end;
  end;

  FEditRow.Clear;
  FEditActive := False;
end;

procedure TJsonDataSet.InternalDelete;
begin
  if (FCurrentRecord < 0) or (FCurrentRecord >= FView.Count) then
  begin
    Exit;
  end;

  var LItemIdx := FView[FCurrentRecord];

  // 묶음 중이면 커서가 따라갈 마지막 추가 항목의 인덱스도 함께 당긴다.
  if FAppendBatchDepth > 0 then
  begin
    if LItemIdx = FAppendBatchLastItem then
    begin
      FAppendBatchLastItem := -1;
    end
    else
    if LItemIdx < FAppendBatchLastItem then
    begin
      Dec(FAppendBatchLastItem);
    end;
  end;

  // 배열에서 물리 제거 + 소유권 이관 — 오브젝트/배열 항목이면 Extract, 스칼라/null 이면 nil 반환.
  //   어느 쪽이든 Extract 내부에서 Delete(Index) 가 수행되어 배열이 물리적으로 줄어든다.
  var LExtracted := FArray.Extract(LItemIdx);
  if Assigned(LExtracted) then
  begin
    if LExtracted is TJsonObject then
    begin
      var LObj := TJsonObject(LExtracted);
      if FInserted.Contains(LObj) then
      begin
        // 갓 삽입한 행을 다시 삭제 = insert→delete phantom. 서버에 전송된 적 없으므로 deleted 로
        //   추적하지 않고 조용히 해제한다(FInserted 에서도 제외).
        FInserted.Remove(LObj);
        FCalcRows.Remove(LObj);
        LObj.Free;
      end
      else
      begin
        FUpdated.Remove(LObj);   // 존재하지 않으면 no-op — 삭제되므로 수정 추적은 무의미
        FDeleted.Add(LObj);      // ChangesToJson 계약을 위해 어댑터가 보관(소유권 이관받음)
      end;
    end
    else
    begin
      LExtracted.Free;   // 배열 항목 등 — 변경 추적 대상 아님, 소유권만 이관받아 즉시 해제(누수 방지)
    end;
  end;

  // 주의: 배열 인덱스 시프트: 삭제된 항목보다 뒤에 있던 항목들의 ItemIdx 가 전부 1씩 당겨진다 —
  //   증분 보정 대신 뷰 전체를 재구성한다(유닛 상단 doc 의 "삭제 후 북마크 재검증" 계약 참조).
  RebuildView;

  if FCurrentRecord >= FView.Count then
  begin
    FCurrentRecord := FView.Count - 1;
  end;
end;

procedure TJsonDataSet.BeginAppendBatch;
begin
  if FAppendBatchDepth = 0 then
  begin
    FAppendBatchLastItem := -1;
  end;

  Inc(FAppendBatchDepth);
end;

procedure TJsonDataSet.EndAppendBatch;
begin
  if FAppendBatchDepth <= 0 then
  begin
    Exit;
  end;

  Dec(FAppendBatchDepth);
  if (FAppendBatchDepth > 0) or not FAppendBatchDirty then
  begin
    Exit;
  end;

  FAppendBatchDirty := False;
  if not FCursorOpen then
  begin
    Exit;
  end;

  // 하나씩 붙였을 때와 같은 최종 상태 — 뷰 전체를 다시 짓고 커서는 마지막 추가 행을 따라간다.
  RebuildView;
  var LPos := -1;
  if FAppendBatchLastItem >= 0 then
  begin
    LPos := FView.IndexOf(FAppendBatchLastItem);
  end;

  if LPos >= 0 then
  begin
    FCurrentRecord := LPos;
  end
  else
  begin
    FCurrentRecord := FView.Count - 1;
  end;

  if Active and (State = dsBrowse) then
  begin
    Resync([]);
  end;
end;

procedure TJsonDataSet.RebuildViewAfterAppend(AItemIdx: Integer);
begin
  if (Length(FSortKeys) > 0) or Filtered or Assigned(OnFilterRecord) then
  begin
    RebuildView;
    var LPos := FView.IndexOf(AItemIdx);
    if LPos >= 0 then
    begin
      FCurrentRecord := LPos;
    end
    else
    begin
      FCurrentRecord := FView.Count - 1;
    end;
  end
  else
  begin
    FView.Add(AItemIdx);
    FCurrentRecord := FView.Count - 1;
  end;
end;

procedure TJsonDataSet.ApplyEditRowToObject(AObj: TJsonObject);
begin
  // 주의: 먼저 전부 바꿔 보고 그다음 쓴다 — 한 칸이 실패해 예외가 나도 DOM 은 그대로다.
  //   (바로 쓰면 앞 칸이 이미 기록된 채 예외가 나서 반쯤 고친 행이 남는다.)
  var LWrites: TArray<TPendingWrite> := [];
  for var LPair in FEditRow do
  begin
    var LField := FindField(LPair.Key);
    if not Assigned(LField) then
    begin
      Continue;   // 필드 목록에 없는 키(방어적) — 무시
    end;

    LWrites := LWrites + [ToPendingWrite(LField, LPair.Value, LField.FieldKind = fkData)];
  end;

  for var LWrite in LWrites do
  begin
    WritePending(if IsInternalCalc(LWrite.Name) then CalcRowOf(AObj) else AObj, LWrite);
  end;
end;

procedure TJsonDataSet.WritePending(AObj: TJsonObject; const AWrite: TPendingWrite);
begin
  case AWrite.Kind of
    pwkNull:
      begin
        AObj.Values[AWrite.Name] := Null;   // 명시적 null 기록(JDO 표현 = jdtObject + FObj=nil)
      end;
    pwkString:
      begin
        AObj.S[AWrite.Name] := AWrite.S;
      end;
    pwkInt:
      begin
        AObj.L[AWrite.Name] := AWrite.I;
      end;
    pwkCurrency:
      begin
        AObj.C[AWrite.Name] := AWrite.C;
      end;
    pwkFloat:
      begin
        AObj.F[AWrite.Name] := AWrite.F;
      end;
    pwkBool:
      begin
        AObj.B[AWrite.Name] := AWrite.B;
      end;
  end;
end;

function TJsonDataSet.ToPendingWrite(AField: TField; const AValue: Variant; AForServer: Boolean): TPendingWrite;
begin
  Result := Default(TPendingWrite);
  Result.Name := AField.FieldName;
  if VarIsNull(AValue) or VarIsEmpty(AValue) then
  begin
    Result.Kind := pwkNull;
    Exit;
  end;

  var LType := AField.DataType;
  // 블롭 값은 편집 버퍼에 이미 글(text·json) 또는 base64 글(bytes)로 들어 있다.
  if IsStringType(LType) or IsJsonBlobType(LType) then
  begin
    Result.Kind := pwkString;
    Result.S := VarToStr(AValue);
    Exit;
  end;

  if IsIntegerType(LType) then
  begin
    Result.Kind := pwkInt;
    Result.I := AValue;
    Exit;
  end;

  if IsFloatType(LType) and (VarType(AValue) = varCurrency) then
  begin
    Result.Kind := pwkCurrency;
    Result.C := AValue;
    Exit;
  end;

  if IsFloatType(LType) then
  begin
    Result.Kind := pwkFloat;
    Result.F := AValue;
    Exit;
  end;

  if IsDecimalType(LType) then
  begin
    var LText := '';
    var LBcd: TBcd;
    try
      LBcd := VarToBcd(AValue);
      if VarType(AValue) = varCurrency then
        LText := CurrToStr(AValue, TFormatSettings.Invariant)   // 소수 끝의 0 을 붙이지 않는다
      else
        LText := BcdToStr(LBcd, TFormatSettings.Invariant);
    except
      // 변환 실패는 셋 중 어느 것으로도 온다 — 값의 Variant 종류에 따라 VarToBcd 가 던지는 예외가 다르다.
      on E: EVariantError do
      begin
        raise EDatabaseError.Create(SRes(@SPostDecimalNotNumber, [AField.FieldName]));
      end;
      on E: EConvertError do
      begin
        raise EDatabaseError.Create(SRes(@SPostDecimalNotNumber, [AField.FieldName]));
      end;
      on E: EBcdException do
      begin
        raise EDatabaseError.Create(SRes(@SPostDecimalNotNumber, [AField.FieldName]));
      end;
    end;

    if FDecimalAsString or not AForServer then
    begin
      Result.Kind := pwkString;   // 정확한 10진 문자열 — 자릿수 한도 없음
      Result.S := LText;
      Exit;
    end;

    if SignificantDigits(LText) > CMaxExactDecimalDigits then
    begin
      // 금액이면 JSON 숫자로 정확히 나간다(TJsonObject.C)
      var LAmount: Currency;
      if BCDToCurr(LBcd, LAmount) and (BcdCompare(CurrToBCD(LAmount), LBcd) = 0) then
      begin
        Result.Kind := pwkCurrency;
        Result.C := LAmount;
        Exit;
      end;

      raise EDatabaseError.Create(SRes(@SPostDecimalTooPrecise, [AField.FieldName, LText]));
    end;

    Result.Kind := pwkFloat;
    Result.F := StrToFloat(LText, TFormatSettings.Invariant);
    Exit;
  end;

  if IsDateTimeType(LType) then
  begin
    Result.Kind := pwkString;
    Result.S := DateTimeToContractText(LType, VarToDateTime(AValue));
    Exit;
  end;

  if LType = ftBoolean then
  begin
    Result.Kind := pwkBool;
    Result.B := AValue;
    Exit;
  end;

  raise EDatabaseError.Create(SRes(@SPostFieldTypeEditNotSupported, [AField.FieldName]));
end;

function TJsonDataSet.BufferToVariant(AField: TField; const ABuffer: TValueBuffer): Variant;
begin
  if IsStringType(AField.DataType) then
  begin
    Result := string(PChar(@ABuffer[0]));
  end
  else
  if IsIntegerType(AField.DataType) then
  begin
    case AField.DataType of
      ftLargeInt:
        Result := PInt64(@ABuffer[0])^;
      ftSmallint:
        Result := PSmallInt(@ABuffer[0])^;
      ftWord:
        Result := PWord(@ABuffer[0])^;
      ftByte:
        Result := PByte(@ABuffer[0])^;
      ftShortint:
        Result := PShortInt(@ABuffer[0])^;
      ftLongWord:
        Result := PCardinal(@ABuffer[0])^;
    else
      // ftInteger / ftAutoInc — 4바이트
      Result := PInteger(@ABuffer[0])^;
    end;
  end
  else
  if IsFloatType(AField.DataType) then
  begin
    if AField.DataType = Data.DB.ftSingle then
    begin
      Result := PSingle(@ABuffer[0])^;
    end
    else
    begin
      Result := PDouble(@ABuffer[0])^;
    end;
  end
  else
  if IsDateTimeType(AField.DataType) then
  begin
    case AField.DataType of
      ftDate:
        begin
          var LTS: TTimeStamp;
          LTS.Date := PInteger(@ABuffer[0])^;
          LTS.Time := 0;
          Result := TimeStampToDateTime(LTS);
        end;
      ftTime:
        Result := PInteger(@ABuffer[0])^ / MSecsPerDay;
      ftTimeStamp:
        Result := SQLTimeStampToDateTime(PSQLTimeStamp(@ABuffer[0])^);
    else
      Result := TimeStampToDateTime(MSecsToTimeStamp(PDouble(@ABuffer[0])^));
    end;
  end
  else
  if IsDecimalType(AField.DataType) then
  begin
    if AField.DataType = ftBCD then
      Result := PCurrency(@ABuffer[0])^   // TBCDField 의 버퍼는 Currency(DataSize 8)
    else
      Result := VarFMTBcdCreate(PBcd(@ABuffer[0])^);
  end
  else
  if AField.DataType = ftBoolean then
  begin
    Result := PWordBool(@ABuffer[0])^;
  end
  else
  begin
    Result := Null;   // 블롭은 CreateBlobStream 이 다룬다 — 여기는 그 밖의 미지원 타입
  end;
end;

function TJsonDataSet.WriteVariantToBuffer(const AValue: Variant; AField: TField; var ABuffer: TValueBuffer): Boolean;
begin
  Result := False;
  if VarIsNull(AValue) or VarIsEmpty(AValue) then
  begin
    Exit;
  end;

  Result := True;
  if ABuffer = nil then
  begin
    Exit;   // null 여부 프로브
  end;

  try
    if IsStringType(AField.DataType) then
    begin
      var LStr := VarToStr(AValue);
      var LLen := Length(LStr);
      var LMaxChars := (Length(ABuffer) div SizeOf(Char)) - 1;
      if (LMaxChars >= 0) and (LLen > LMaxChars) then
      begin
        LLen := LMaxChars;
      end;

      FillChar(ABuffer[0], (LLen + 1) * SizeOf(Char), 0);
      if LLen > 0 then
      begin
        Move(PChar(LStr)^, ABuffer[0], LLen * SizeOf(Char));
      end;
    end
    else
    if IsIntegerType(AField.DataType) then
    begin
      var LI64: Int64 := AValue;
      case AField.DataType of
        ftLargeInt:
          PInt64(@ABuffer[0])^ := LI64;
        ftSmallint:
          if (LI64 >= Low(SmallInt)) and (LI64 <= High(SmallInt)) then
          begin
            PSmallInt(@ABuffer[0])^ := SmallInt(LI64);
          end
          else
          begin
            Exit(False);
          end;
        ftWord:
          if (LI64 >= 0) and (LI64 <= High(Word)) then
          begin
            PWord(@ABuffer[0])^ := Word(LI64);
          end
          else
          begin
            Exit(False);
          end;
        ftByte:
          if (LI64 >= 0) and (LI64 <= High(Byte)) then
          begin
            PByte(@ABuffer[0])^ := Byte(LI64);
          end
          else
          begin
            Exit(False);
          end;
        ftShortint:
          if (LI64 >= Low(ShortInt)) and (LI64 <= High(ShortInt)) then
          begin
            PShortInt(@ABuffer[0])^ := ShortInt(LI64);
          end
          else
          begin
            Exit(False);
          end;
        ftLongWord:
          if (LI64 >= 0) and (LI64 <= High(Cardinal)) then
          begin
            PCardinal(@ABuffer[0])^ := Cardinal(LI64);
          end
          else
          begin
            Exit(False);
          end;
      else
        // ftInteger / ftAutoInc — 4바이트
        if (LI64 >= Low(Integer)) and (LI64 <= High(Integer)) then
        begin
          PInteger(@ABuffer[0])^ := Integer(LI64);
        end
        else
        begin
          Exit(False);
        end;
      end;
    end
    else
    if IsFloatType(AField.DataType) then
    begin
      var LD: Double := AValue;
      if AField.DataType = Data.DB.ftSingle then
      begin
        if (LD >= -3.4028234663852886E+38) and (LD <= 3.4028234663852886E+38) then
        begin
          PSingle(@ABuffer[0])^ := LD;
        end
        else
        begin
          Exit(False);
        end;
      end
      else
      begin
        PDouble(@ABuffer[0])^ := LD;
      end;
    end
    else
    if IsDateTimeType(AField.DataType) then
    begin
      var LDt: TDateTime := VarToDateTime(AValue);
      case AField.DataType of
        ftDate:
          PInteger(@ABuffer[0])^ := DateTimeToTimeStamp(LDt).Date;
        ftTime:
          PInteger(@ABuffer[0])^ := DateTimeToTimeStamp(LDt).Time;
        ftTimeStamp:
          PSQLTimeStamp(@ABuffer[0])^ := DateTimeToSQLTimeStamp(LDt);
      else
        PDouble(@ABuffer[0])^ := TimeStampToMSecs(DateTimeToTimeStamp(LDt));
      end;
    end
    else
    if IsDecimalType(AField.DataType) then
    begin
      if AField.DataType = ftBCD then
        PCurrency(@ABuffer[0])^ := VarAsType(AValue, varCurrency)   // TBCDField 의 버퍼는 Currency(DataSize 8)
      else
        PBcd(@ABuffer[0])^ := VarToBcd(AValue);
    end
    else
    if AField.DataType = ftBoolean then
    begin
      PWordBool(@ABuffer[0])^ := Boolean(AValue);
    end
    else
    begin
      Result := False;   // 미지원 필드 타입(v1) — Null 표시
    end;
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

function TJsonDataSet.GetChangeCount: Integer;
begin
  Result := FInserted.Count + FUpdated.Count + FDeleted.Count;
end;

function TJsonDataSet.ChangesToJson: TJsonObject;
begin
  Result := TJsonObject.Create;
  try
    var LIns := Result.A['inserted'];
    for var LObj in FInserted.ToArray do
    begin
      LIns.Add(SentCopy(LObj));
    end;

    var LUpd := Result.A['updated'];
    for var LObj in FUpdated.ToArray do
    begin
      LUpd.Add(SentCopy(LObj));
    end;

    var LDel := Result.A['deleted'];
    for var LObj in FDeleted do
    begin
      LDel.Add(SentCopy(LObj));
    end;
  except
    Result.Free;
    raise;
  end;
end;

procedure TJsonDataSet.ClearChanges;
begin
  for var LObj in FDeleted do
  begin
    FCalcRows.Remove(LObj);
    LObj.Free;
  end;

  FDeleted.Clear;
  FInserted.Clear;
  FUpdated.Clear;
  FOriginals.Clear;
end;

{ ---- 종류별 저장 ---- }

function TJsonDataSet.KeyFieldNames: TArray<string>;
begin
  Result := nil;
  for var S in FKeyFields.Split([';', ','], TStringSplitOptions.ExcludeEmpty) do
  begin
    Result := Result + [Trim(S)];
  end;

  if Length(Result) > 0 then
  begin
    Exit;
  end;

  for var I := 0 to FieldCount - 1 do
  begin
    if pfInKey in Fields[I].ProviderFlags then
    begin
      Result := Result + [Fields[I].FieldName];
    end;
  end;
end;

function TJsonDataSet.HasPerKindSave: Boolean;
begin
  Result := (FInsertServiceId <> '') or (FUpdateServiceId <> '') or (FDeleteServiceId <> '');
end;

function TJsonDataSet.ChangedObjects(AKind: TSaveKind): TArray<TJsonObject>;
begin
  case AKind of
    skInsert:
      begin
        Result := FInserted.ToArray;
      end;
    skUpdate:
      begin
        Result := FUpdated.ToArray;
      end;
  else
    Result := FDeleted.ToArray;
  end;
end;

function TJsonDataSet.KeyObjectOf(AObj: TJsonObject; const AKeys: TArray<string>): TJsonObject;
begin
  { 원래 값이 있으면 그것으로 — 키를 고친 행도 서버는 옛 키로 찾는다. }
  var LSrc := AObj;
  var LOrig: TJsonObject;
  if FOriginals.TryGetValue(AObj, LOrig) then
  begin
    LSrc := LOrig;
  end;

  Result := TJsonObject.Create;
  for var K in AKeys do
  begin
    if LSrc.Contains(K) then
    begin
      Result.Values[K] := LSrc.Values[K];
    end;
  end;
end;

function TJsonDataSet.PayloadOf(AKind: TSaveKind; AObj: TJsonObject; const AKeys: TArray<string>): TJsonObject;
begin
  case AKind of
    skInsert:
      begin
        Result := SentCopy(AObj);
      end;
    skDelete:
      begin
        Result := TJsonObject.Create;
        Result.O['key'] := KeyObjectOf(AObj, AKeys);
      end;
  else
    begin
      Result := TJsonObject.Create;
      Result.O['key'] := KeyObjectOf(AObj, AKeys);
      var LValues := Result.O['values'];
      var LOrig: TJsonObject;
      if not FOriginals.TryGetValue(AObj, LOrig) then
      begin
        LOrig := nil;
      end;

      { 바뀐 필드 — 지금 값과 원래 값의 이름을 모두 본다(지운 필드도 바뀐 것). }
      var LNames := TList<string>.Create;
      try
        for var I := 0 to AObj.Count - 1 do
        begin
          LNames.Add(AObj.Names[I]);
        end;

        if Assigned(LOrig) then
        begin
          for var I := 0 to LOrig.Count - 1 do
          begin
            if not LNames.Contains(LOrig.Names[I]) then
            begin
              LNames.Add(LOrig.Names[I]);
            end;
          end;
        end;

        for var N in LNames do
        begin
          var LChanged := not Assigned(LOrig) or (AObj.Contains(N) <> LOrig.Contains(N)) or
            (AObj.Contains(N) and ((AObj.Types[N] <> LOrig.Types[N]) or (AObj.S[N] <> LOrig.S[N])));
          if not LChanged then
          begin
            Continue;
          end;

          if AObj.Contains(N) then
          begin
            LValues.Values[N] := AObj.Values[N];
          end
          else
          begin
            LValues.O[N] := nil;   { 없어진 필드 — null 로 }
          end;

          if FSendOriginalValues and Assigned(LOrig) then
          begin
            if LOrig.Contains(N) then
            begin
              Result.O['original'].Values[N] := LOrig.Values[N];
            end
            else
            begin
              Result.O['original'].O[N] := nil;
            end;
          end;
        end;
      finally
        LNames.Free;
      end;
    end;
  end;
end;

function TJsonDataSet.SaveTargetOf(AKind: TSaveKind; out AMode: TSaveCallMode): string;
begin
  case AKind of
    skInsert:
      begin
        AMode := FInsertCallMode;
        Result := FInsertServiceId;
      end;
    skUpdate:
      begin
        AMode := FUpdateCallMode;
        Result := FUpdateServiceId;
      end;
  else
    begin
      AMode := FDeleteCallMode;
      Result := FDeleteServiceId;
    end;
  end;
end;

function TJsonDataSet.ChangePayload(AKind: TSaveKind; AObj: TJsonObject): TJsonObject;
begin
  Result := PayloadOf(AKind, AObj, KeyFieldNames);
end;

procedure TJsonDataSet.MergeReturned(AObj, ASrc: TJsonObject);
begin
  if not Assigned(AObj) or not Assigned(ASrc) then
  begin
    Exit;
  end;

  TakeValues(AObj, ASrc);
  ForgetCalc(AObj);
end;

procedure TJsonDataSet.CommitChange(AKind: TSaveKind; AObj: TJsonObject);
begin
  case AKind of
    skInsert:
      begin
        FInserted.Remove(AObj);
      end;
    skUpdate:
      begin
        FUpdated.Remove(AObj);
        FOriginals.Remove(AObj);
      end;
    skDelete:
      begin
        FDeleted.Remove(AObj);
        FOriginals.Remove(AObj);
        FCalcRows.Remove(AObj);
        AObj.Free;
      end;
  end;
end;

procedure TJsonDataSet.RefreshAfterChanges;
begin
  if not Active then
  begin
    Exit;
  end;

  CalcInternalRows(0, FArray.Count - 1, True);
  RebuildView;
  if FCurrentRecord >= FView.Count then
  begin
    FCurrentRecord := FView.Count - 1;
  end;

  Resync([]);
end;

function TJsonDataSet.ApplyChangesPerKind(const ACall: TSaveCallFunc; out AError: string): Integer;
const
  KIND_ORDER: array[0..2] of TSaveKind = (skDelete, skUpdate, skInsert);
begin
  Result := 0;
  AError := '';
  if State in dsEditModes then
  begin
    Post;
  end;

  var LKeys := KeyFieldNames;
  if ((FUpdated.Count > 0) or (FDeleted.Count > 0)) and (Length(LKeys) = 0) then
  begin
    AError := SRes(@SSaveNoKeyFields);
    Exit;
  end;

  try
    for var LKind in KIND_ORDER do
    begin
      var LObjs := ChangedObjects(LKind);
      if Length(LObjs) = 0 then
      begin
        Continue;
      end;

      var LId: string;
      var LMode: TSaveCallMode;
      var LKindName: string;
      var LPropName: string;
      case LKind of
        skInsert:
          begin
            LId := SaveTargetOf(LKind, LMode);
            LKindName := SRes(@SSaveKindInsert);
            LPropName := 'Insert';
          end;
        skUpdate:
          begin
            LId := SaveTargetOf(LKind, LMode);
            LKindName := SRes(@SSaveKindUpdate);
            LPropName := 'Update';
          end;
      else
        begin
          LId := SaveTargetOf(LKind, LMode);
          LKindName := SRes(@SSaveKindDelete);
          LPropName := 'Delete';
        end;
      end;

      if LId = '' then
      begin
        AError := Format(SRes(@SSaveNoServiceId), [LKindName, LPropName]);
        Exit;
      end;

      if LMode = smArray then
      begin
        var LPayload := TJsonObject.Create;
        var LResp: TJsonObject := nil;
        try
          var LRows := LPayload.A['rows'];
          for var O in LObjs do
          begin
            LRows.Add(PayloadOf(LKind, O, LKeys));
          end;

          var LErr: string;
          if not ACall(LId, LPayload, LResp, LErr) then
          begin
            AError := LErr;
            Exit;
          end;

          { 응답 rows — 보낸 차례대로 서버 값(새 키 등)을 반영한다. }
          if (LKind <> skDelete) and Assigned(LResp) and LResp.Contains('rows') and (LResp.Types['rows'] = jdtArray) then
          begin
            var LBack := LResp.A['rows'];
            for var I := 0 to System.Math.Min(LBack.Count, Length(LObjs)) - 1 do
            begin
              if LBack.Types[I] = jdtObject then
              begin
                MergeReturned(LObjs[I], LBack.O[I]);
              end;
            end;
          end;

          for var O in LObjs do
          begin
            CommitChange(LKind, O);
            Inc(Result);
          end;
        finally
          LPayload.Free;
          LResp.Free;
        end;
      end
      else
      begin
        for var O in LObjs do
        begin
          var LPayload := PayloadOf(LKind, O, LKeys);
          var LResp: TJsonObject := nil;
          try
            var LErr: string;
            if not ACall(LId, LPayload, LResp, LErr) then
            begin
              AError := LErr;
              Exit;
            end;

            if (LKind <> skDelete) and Assigned(LResp) then
            begin
              if LResp.Contains('row') and (LResp.Types['row'] = jdtObject) then
              begin
                MergeReturned(O, LResp.O['row']);
              end
              else
              begin
                MergeReturned(O, LResp);
              end;
            end;

            CommitChange(LKind, O);
            Inc(Result);
          finally
            LPayload.Free;
            LResp.Free;
          end;
        end;
      end;
    end;
  finally
    { 서버 값을 반영했거나 삭제를 확정했으면 화면을 다시 — 실패로 멈춘 경우에도 이미 성공한 것은 반영돼 있다. }
    if Result > 0 then
    begin
      RefreshAfterChanges;
    end;
  end;
end;

procedure TJsonDataSet.CancelUpdates;
begin
  if State in dsEditModes then
  begin
    Cancel;
  end;

  { 수정 — 원래 값으로 }
  for var O in FUpdated.ToArray do
  begin
    var LOrig: TJsonObject;
    if FOriginals.TryGetValue(O, LOrig) then
    begin
      O.Assign(LOrig);
      ForgetCalc(O);
    end;
  end;

  { 추가 — 배열에서 뺀다(배열이 소유하므로 Delete 가 해제한다) }
  for var O in FInserted.ToArray do
  begin
    for var I := FArray.Count - 1 downto 0 do
    begin
      if GetItemObject(I) = O then
      begin
        FCalcRows.Remove(O);
        FArray.Delete(I);
        Break;
      end;
    end;
  end;

  { 삭제 — 되살린다(배열 끝에. 고친 뒤 지운 행은 원래 값으로) }
  for var O in FDeleted.ToArray do
  begin
    var LOrig: TJsonObject;
    if FOriginals.TryGetValue(O, LOrig) then
    begin
      O.Assign(LOrig);
      ForgetCalc(O);
    end;

    FArray.Add(O);   { 소유권이 배열로 돌아간다 }
  end;

  FDeleted.Clear;   { 해제하지 않는다 — 배열이 가졌다 }
  FInserted.Clear;
  FUpdated.Clear;
  FOriginals.Clear;
  RefreshAfterChanges;
end;

{ ---- 셀 읽기 (DOM 직결) ---- }

function TJsonDataSet.GetItemObject(AItemIdx: Integer): TJsonObject;
begin
  if (AItemIdx < 0) or (AItemIdx >= FArray.Count) then
  begin
    Exit(nil);
  end;

  if FArray.Types[AItemIdx] <> jdtObject then
  begin
    Exit(nil);   // 스칼라/null 항목 — 모든 필드 Null 취급
  end;

  Result := FArray.O[AItemIdx];
end;

{$REGION '계산 필드'}
function TJsonDataSet.RowOfRecNo(ARecNo: Integer): Int64;
begin
  Result := if (ARecNo >= 1) and (ARecNo <= FView.Count) then FView[ARecNo - 1] else -1;
end;

function TJsonDataSet.FilteredRow: Int64;
begin
  Result := FFilterItemIdx;
end;

function TJsonDataSet.ShowsNoRow: Boolean;
begin
  Result := FView.Count = 0;
end;

function TJsonDataSet.EditsRow: Boolean;
begin
  Result := FEditActive;
end;

function TJsonDataSet.MakeCalcExpressions: TCalcExpressions;
begin
  Result := CalcExpressionsOf(Self);
end;

function TJsonDataSet.InternalCalcCount: Integer;
begin
  Result := Length(FInternalCalc);
end;

function TJsonDataSet.InternalCalcField(AIndex: Integer): TField;
begin
  Result := FInternalCalc[AIndex];
end;

function TJsonDataSet.EditedInternalCalc: TArray<Variant>;
begin
  Result := nil;
  if not FEditActive then
  begin
    Exit;
  end;

  for var LField in FInternalCalc do
  begin
    var LValue: Variant := Null;
    if not FEditRow.TryGetValue(LField.FieldName, LValue) and not FEditNew then
    begin
      LValue := GetCellVariant(PRowBuffer(Pointer(ActiveBuffer)).Row, LField.FieldName, LField.DataType);
    end;

    Result := Result + [LValue];
  end;
end;

function TJsonDataSet.WantsInternalCalc(ARow: Int64; AOnlyBlank: Boolean): Boolean;
begin
  var LObj := GetItemObject(ARow);
  Result := Assigned(LObj) and not (AOnlyBlank and FCalcRows.ContainsKey(LObj));
  if Result then
  begin
    { 처리기가 아무것도 넣지 않은 행도 셈한 행이다. 서버가 같은 이름의 열을 보냈어도 처리기의 값이 먼저다 }
    var LCalc := CalcRowOf(LObj);
    for var LField in FInternalCalc do
    begin
      if IsWorkedOut(LField) and not LCalc.Contains(LField.FieldName) then
      begin
        LCalc.Values[LField.FieldName] := Null;
      end;
    end;
  end;
end;

procedure TJsonDataSet.ReadyInternalCalcFields;
begin
  FInternalCalc := nil;
  for var I := 0 to FieldCount - 1 do
  begin
    var LField := Fields[I];
    if (LField.FieldKind <> fkInternalCalc) or (LField.FieldName = '') then
    begin
      Continue;
    end;

    FInternalCalc := FInternalCalc + [LField];
    if FieldDefs.IndexOf(LField.FieldName) < 0 then
    begin
      FieldDefs.Add(LField.FieldName, LField.DataType, LField.Size);
      FInternalCalcDefs := FInternalCalcDefs + [LField.FieldName];
    end;

    FieldDefs[FieldDefs.IndexOf(LField.FieldName)].InternalCalcField := True;
  end;
end;

procedure TJsonDataSet.DropInternalCalcDefs;
begin
  for var LName in FInternalCalcDefs do
  begin
    var LPlace := FieldDefs.IndexOf(LName);
    if LPlace >= 0 then
    begin
      FieldDefs[LPlace].Free;
    end;
  end;

  FInternalCalcDefs := nil;
end;

function TJsonDataSet.IsInternalCalc(const AName: string): Boolean;
begin
  Result := False;
  for var LField in FInternalCalc do
  begin
    Result := Result or SameText(LField.FieldName, AName);
  end;
end;

function TJsonDataSet.CalcRowOf(AObj: TJsonObject): TJsonObject;
begin
  if not FCalcRows.TryGetValue(AObj, Result) then
  begin
    Result := TJsonObject.Create;
    FCalcRows.Add(AObj, Result);
  end;
end;

procedure TJsonDataSet.ForgetCalc(AObj: TJsonObject);
begin
  { 셈하는 처리기가 없으면 프로그램이 넣은 값이다 }
  if CalculatesInternal then
  begin
    FCalcRows.Remove(AObj);
  end;
end;

procedure TJsonDataSet.StoreInternalCalc(AField: TField; const AValue: Variant);
begin
  { 보통 필드에 쓰는 것은 버린다 — OnCalcFields 는 계산 필드만 채운다 }
  if AField.FieldKind <> fkInternalCalc then
  begin
    Exit;
  end;

  if CalculatesEdit then
  begin
    FEditRow.AddOrSetValue(AField.FieldName, AValue);
    Exit;
  end;

  var LObj := GetItemObject(PRowBuffer(Pointer(CalcBuffer)).Row);
  if Assigned(LObj) then
  begin
    WritePending(CalcRowOf(LObj), ToPendingWrite(AField, AValue, False));
  end;
end;

function TJsonDataSet.SentCopy(AObj: TJsonObject): TJsonObject;
begin
  Result := AObj.Clone;
  for var I := 0 to FieldCount - 1 do
  begin
    if (Fields[I].FieldKind <> fkData) and Result.Contains(Fields[I].FieldName) then
    begin
      Result.Remove(Fields[I].FieldName);
    end;
  end;
end;

procedure TJsonDataSet.TakeValues(AObj, ASrc: TJsonObject);
begin
  for var I := 0 to ASrc.Count - 1 do
  begin
    var LName := ASrc.Names[I];
    if not Assigned(FindField(LName)) then
    begin
      Continue;
    end;

    // Values[] 대입은 타입을 그대로 옮기고 배열·오브젝트는 복제한다(System.Json Assign).
    var LTarget := if IsInternalCalc(LName) then CalcRowOf(AObj) else AObj;
    LTarget.Values[LName] := ASrc.Values[LName];
  end;
end;

function TJsonDataSet.FindCell(AObj: TJsonObject; const AName: string): PJsonDataValue;
begin
  Result := nil;
  if not Assigned(AObj) then
  begin
    Exit;
  end;

  if (Length(FInternalCalc) > 0) and IsInternalCalc(AName) then
  begin
    var LCalc: TJsonObject;
    if FCalcRows.TryGetValue(AObj, LCalc) then
    begin
      var LPlace := LCalc.IndexOf(AName);
      if LPlace >= 0 then
      begin
        Exit(LCalc.Items[LPlace]);
      end;
    end;
  end;

  var LKeyIdx := AObj.IndexOf(AName);
  if LKeyIdx >= 0 then
  begin
    Result := AObj.Items[LKeyIdx];
  end;
end;

function TJsonDataSet.ReadItemIdx: Int64;
begin
  if FFilterItemIdx >= 0 then
  begin
    Exit(FFilterItemIdx);
  end;

  if FEditActive and FEditNew and (State in [dsOldValue, dsCurValue]) then
  begin
    Exit(-1);
  end;

  { 계산 중이면 현재 행이 아니라 계산하는 행이다 — 뒤에 올 행을 미리 읽으며 셈한다 }
  var LBuffer := Pointer(if State in [dsCalcFields, dsInternalCalc] then CalcBuffer else ActiveBuffer);
  Result := if LBuffer = nil then -1 else PRowBuffer(LBuffer).Row;
end;

function TJsonDataSet.ReadsEdit(AField: TField; out AValue: Variant; out AFound: Boolean): Boolean;
begin
  AFound := False;
  AValue := Null;
  Result := FEditActive and ((State in [dsEdit, dsInsert, dsNewValue]) or CalculatesEdit);
  if Result then
  begin
    AFound := FEditRow.TryGetValue(AField.FieldName, AValue);
  end;
end;
{$ENDREGION}

function TJsonDataSet.CurrentItem(AField: TField): PJsonDataValue;
begin
  Result := nil;
  Result := FindCell(GetItemObject(ReadItemIdx), AField.FieldName);
  if Assigned(Result) and Result.IsNull then
  begin
    Result := nil;
  end;
end;

function TJsonDataSet.GetFieldData(Field: TField; var Buffer: TValueBuffer): Boolean;
begin
  Result := False;
  if not FCursorOpen then
  begin
    Exit;
  end;

  if Field.FieldKind in [fkCalculated, fkLookup] then
  begin
    Exit(ReadCalcField(Field, Buffer));
  end;

  // 편집 중이면 편집 버퍼가 우선 — dsEdit 이고 아직 손대지 않은 필드는 원본 DOM 값으로 폴백(아래 계속).
  //   dsInsert 는 원본 항목이 없으므로 편집 버퍼에 없는 필드는 곧바로 Null.
  var LEditValue: Variant;
  var LEdited: Boolean;
  if ReadsEdit(Field, LEditValue, LEdited) then
  begin
    if LEdited then
    begin
      Exit(WriteVariantToBuffer(LEditValue, Field, Buffer));
    end;

    if FEditNew then
    begin
      Exit(False);
    end;
  end;

  var LItem := CurrentItem(Field);
  if not Assigned(LItem) then
  begin
    Exit;
  end;

  Result := True;
  if Buffer = nil then
  begin
    Exit;   // null 여부 프로브
  end;

  // typed 접근자 직결 — JDO 관용 변환 실패는 Null 로 표시(무예외 표시 우선)
  try
    if IsStringType(Field.DataType) then
    begin
      var LStr: string;
      case LItem.Typ of
        jdtArray:
          LStr := LItem.ArrayValue.ToJSON;   // 중첩 셀 = 직렬화 텍스트(읽기 전용)
        jdtObject:
          LStr := LItem.ObjectValue.ToJSON;
      else
        LStr := LItem.Value;
      end;

      var LLen := Length(LStr);
      var LMaxChars := (Length(Buffer) div SizeOf(Char)) - 1;
      if (LMaxChars >= 0) and (LLen > LMaxChars) then
      begin
        LLen := LMaxChars;
      end;

      FillChar(Buffer[0], (LLen + 1) * SizeOf(Char), 0);
      if LLen > 0 then
      begin
        Move(PChar(LStr)^, Buffer[0], LLen * SizeOf(Char));
      end;
    end
    else
    if IsIntegerType(Field.DataType) then
    begin
      var LI64 := LItem.LongValue;
      case Field.DataType of
        ftLargeInt:
          PInt64(@Buffer[0])^ := LI64;
        ftSmallint:
          if (LI64 >= Low(SmallInt)) and (LI64 <= High(SmallInt)) then
          begin
            PSmallInt(@Buffer[0])^ := SmallInt(LI64);
          end
          else
          begin
            Exit(False);
          end;
        ftWord:
          if (LI64 >= 0) and (LI64 <= High(Word)) then
          begin
            PWord(@Buffer[0])^ := Word(LI64);
          end
          else
          begin
            Exit(False);
          end;
        ftByte:
          if (LI64 >= 0) and (LI64 <= High(Byte)) then
          begin
            PByte(@Buffer[0])^ := Byte(LI64);
          end
          else
          begin
            Exit(False);
          end;
        ftShortint:
          if (LI64 >= Low(ShortInt)) and (LI64 <= High(ShortInt)) then
          begin
            PShortInt(@Buffer[0])^ := ShortInt(LI64);
          end
          else
          begin
            Exit(False);
          end;
        ftLongWord:
          if (LI64 >= 0) and (LI64 <= High(Cardinal)) then
          begin
            PCardinal(@Buffer[0])^ := Cardinal(LI64);
          end
          else
          begin
            Exit(False);
          end;
      else
        // ftInteger / ftAutoInc — 4바이트
        if (LI64 >= Low(Integer)) and (LI64 <= High(Integer)) then
        begin
          PInteger(@Buffer[0])^ := Integer(LI64);
        end
        else
        begin
          Exit(False);
        end;
      end;
    end
    else
    if IsFloatType(Field.DataType) then
    begin
      var LD := LItem.FloatValue;
      if Field.DataType = Data.DB.ftSingle then
      begin
        if (LD >= -3.4028234663852886E+38) and (LD <= 3.4028234663852886E+38) then
        begin
          PSingle(@Buffer[0])^ := LD;
        end
        else
        begin
          Exit(False);
        end;
      end
      else
      begin
        // ftFloat / ftCurrency(TCurrencyField 는 TFloatField 파생 — Double 버퍼)
        PDouble(@Buffer[0])^ := LD;
      end;
    end
    else
    if IsDateTimeType(Field.DataType) then
    begin
      var LDt: TDateTime;
      if not TryJsonItemToDateTime(LItem, Field.DataType, LDt) then
      begin
        Exit(False);
      end;

      case Field.DataType of
        ftDate:
          PInteger(@Buffer[0])^ := DateTimeToTimeStamp(LDt).Date;
        ftTime:
          PInteger(@Buffer[0])^ := DateTimeToTimeStamp(LDt).Time;
        ftTimeStamp:
          PSQLTimeStamp(@Buffer[0])^ := DateTimeToSQLTimeStamp(LDt);
      else
        PDouble(@Buffer[0])^ := TimeStampToMSecs(DateTimeToTimeStamp(LDt));
      end;
    end
    else
    if IsDecimalType(Field.DataType) then
    begin
      var LBcd: TBcd;
      if not TryJsonItemToBcd(LItem, LBcd) then
      begin
        Exit(False);
      end;

      if Field.DataType = ftBCD then
      begin
        // TBCDField 의 버퍼는 Currency(DataSize 8). 범위를 넘는 값은 담을 수 없다.
        var LAmount: Currency;
        if not BCDToCurr(LBcd, LAmount) then
          raise EDatabaseError.Create(SRes(@SPostDecimalNotNumber, [Field.FieldName]));

        PCurrency(@Buffer[0])^ := LAmount;
      end
      else
        PBcd(@Buffer[0])^ := LBcd;
    end
    else
    if Field.DataType = ftBoolean then
    begin
      PWordBool(@Buffer[0])^ := LItem.BoolValue;
    end
    else
    begin
      Result := False;   // 블롭(text·json·bytes)은 CreateBlobStream 이 읽는다 — 여기 오는 것은 그 밖의 미지원 타입
    end;
  except
    on EJsonCastException do
    begin
      Result := False;
    end;
    on EConvertError do
    begin
      Result := False;
    end;
  end;
end;

procedure TJsonDataSet.CheckCellEditable(AField: TField);
begin
  // 중첩 오브젝트/배열(직렬화 텍스트) 셀 편집 차단 — dsEdit 이고 원본 DOM 값이 실제 배열/오브젝트인
  //   경우만(명시적 null 로 기록된 jdtObject+FObj=nil 셀은 스칼라 취급 — 덮어쓰기 허용).
  //   dsInsert 는 아직 원본 항목이 없으므로 이 검사 대상이 아니다(신규 필드는 항상 스칼라 편집 가능).
  if State = dsEdit then
  begin
    var LItemIdx := PRowBuffer(Pointer(ActiveBuffer)).Row;
    var LObj := GetItemObject(LItemIdx);
    if Assigned(LObj) then
    begin
      var LKeyIdx := LObj.IndexOf(AField.FieldName);
      if LKeyIdx >= 0 then
      begin
        var LCurItem := LObj.Items[LKeyIdx];
        if (LCurItem.Typ in [jdtArray, jdtObject]) and not LCurItem.IsNull then
        begin
          raise EDatabaseError.CreateFmt(
            SRes(@SSetFieldDataNestedCellNotEditable), [AField.FieldName]);
        end;
      end;
    end;
  end;
end;

procedure TJsonDataSet.SetFieldData(Field: TField; Buffer: TValueBuffer);
begin
  if Field.FieldKind in [fkCalculated, fkLookup] then
  begin
    WriteCalcField(Field, Buffer);
    Exit;
  end;

  if not (State in [dsEdit, dsInsert, dsInternalCalc]) then
  begin
    Exit;
  end;

  CheckCellEditable(Field);

  var LValue: Variant;
  if Buffer = nil then
  begin
    LValue := Null;
  end
  else
  begin
    LValue := BufferToVariant(Field, Buffer);
  end;

  StoreEditValue(Field, LValue);
end;

// ftCurrency·ftFloat 필드의 버퍼는 Double 이라 큰 금액의 소수가 틀어진다 — JSON 에 적힌 금액을 그대로 건넨다.
function TJsonDataSet.GetFieldCurrency(Field: TField; out Value: Currency): Boolean;
begin
  Value := 0;
  Result := False;
  if not FCursorOpen or not (Field.DataType in [ftCurrency, ftFloat]) or (Field.FieldKind in [fkCalculated, fkLookup]) then
  begin
    Exit;
  end;

  var LEditValue: Variant;
  var LEdited: Boolean;
  if ReadsEdit(Field, LEditValue, LEdited) and (LEdited or FEditNew) then
  begin
    Result := LEdited and (VarType(LEditValue) = varCurrency);
    if Result then
      Value := TVarData(LEditValue).VCurrency;
    Exit;
  end;

  var LItem := CurrentItem(Field);
  if not Assigned(LItem) or not (LItem.Typ in [jdtInt, jdtLong, jdtULong, jdtFloat, jdtString]) then
  begin
    Exit;
  end;

  try
    var LAmount := LItem.CurrencyValue;
    // 소수가 넷을 넘는 실수 필드는 Double 이 원래 값이다
    Result := (Field.DataType = ftCurrency) or (CurrToFloat(LAmount) = LItem.FloatValue);
    if Result then
      Value := LAmount;
  except
    on EConvertError do
    begin
      Result := False;   // Double 쪽이 하던 대로 Null 로 다룬다
    end;
  end;
end;

function TJsonDataSet.SetFieldCurrency(Field: TField; const Value: Currency): Boolean;
begin
  Result := (State in [dsEdit, dsInsert, dsInternalCalc]) and not (Field.FieldKind in [fkCalculated, fkLookup]) and
    ((Field.DataType = ftCurrency) or ((Field.DataType = ftFloat) and not CurrFitsFloat(Value)));
  if not Result then
  begin
    Exit;
  end;

  CheckCellEditable(Field);
  StoreEditValue(Field, Value);
end;

function TJsonDataSet.GetCellVariant(AItemIdx: Integer; const AFieldName: string; ADataType: TFieldType): Variant;
begin
  Result := Null;
  var LObj := GetItemObject(AItemIdx);
  if not Assigned(LObj) then
  begin
    Exit;
  end;

  var LItem := FindCell(LObj, AFieldName);
  if not Assigned(LItem) or LItem.IsNull then
  begin
    Exit;
  end;

  try
    if IsIntegerType(ADataType) then
    begin
      Result := LItem.LongValue;
    end
    else
    if IsFloatType(ADataType) then
    begin
      Result := LItem.VariantValue;
      if VarType(Result) <> varCurrency then   // Double 이 담지 못하는 금액만 Currency 로 온다
        Result := LItem.FloatValue;
    end
    else
    if IsDateTimeType(ADataType) then
    begin
      var LDt: TDateTime;
      if TryJsonItemToDateTime(LItem, ADataType, LDt) then
      begin
        Result := LDt;
      end;
    end
    else
    if IsDecimalType(ADataType) then
    begin
      var LBcd: TBcd;
      if TryJsonItemToBcd(LItem, LBcd) then
      begin
        Result := VarFMTBcdCreate(LBcd);
      end;
    end
    else
    if ADataType = ftBoolean then
    begin
      Result := LItem.BoolValue;
    end
    else
    begin
      case LItem.Typ of
        jdtArray:
          Result := LItem.ArrayValue.ToJSON;
        jdtObject:
          Result := LItem.ObjectValue.ToJSON;
      else
        Result := LItem.Value;
      end;
    end;
  except
    on EJsonCastException do
    begin
      Result := Null;
    end;
    on EConvertError do
    begin
      Result := Null;
    end;
  end;
end;

{ ---- 뷰 파이프라인 (Reset → Filter → Sort) ---- }

procedure TJsonDataSet.RebuildView;
begin
  FView.Clear;
  if Assigned(FArray) then
  begin
    FView.Capacity := FArray.Count;
    for var I := 0 to FArray.Count - 1 do
    begin
      FView.Add(I);
    end;
  end;

  ApplyFilterToView;
  ApplySortToView;
end;

procedure TJsonDataSet.ApplyFilterToView;
var
  LKeep: TList<Integer>;
begin
  if not FCursorOpen then
  begin
    Exit;
  end;

  if not Filtered then
  begin
    Exit;
  end;

  if not Assigned(OnFilterRecord) then
  begin
    Exit;
  end;

  if FView.Count = 0 then
  begin
    Exit;
  end;

  LKeep := TList<Integer>.Create;
  try
    LKeep.Capacity := FView.Count;
    var LSaved := SetTempState(dsFilter);
    try
      for var I := 0 to FView.Count - 1 do
      begin
        var LAccept := True;
        FFilterItemIdx := FView[I];   // 콜백 내 필드 읽기를 평가 대상 항목으로 라우팅
        try
          OnFilterRecord(Self, LAccept);
        finally
          FFilterItemIdx := -1;
        end;

        if LAccept then
        begin
          LKeep.Add(FView[I]);
        end;
      end;
    finally
      RestoreState(LSaved);
      ForgetFilterBuffer;
    end;

    FView.Clear;
    FView.AddRange(LKeep.ToArray);
  finally
    LKeep.Free;
  end;
end;

procedure TJsonDataSet.SetFiltered(Value: Boolean);
begin
  if Filtered = Value then
  begin
    Exit;
  end;

  inherited SetFiltered(Value);
  if FCursorOpen then
  begin
    RebuildView;
    ViewChanged;
  end;
end;

procedure TJsonDataSet.SetOnFilterRecord(const Value: TFilterRecordEvent);
begin
  inherited SetOnFilterRecord(Value);
  if FCursorOpen and Filtered then
  begin
    RebuildView;
    ViewChanged;
  end;
end;

procedure TJsonDataSet.ViewChanged;
begin
  if Active then
  begin
    DataEvent(deDataSetChange, 0);
    Resync([]);
    First;
  end;
end;

{ ---- 정렬 ---- }

function TJsonDataSet.ParseIndexFieldNames(const AText: string): TArray<TSortKey>;
var
  LKeys: TList<TSortKey>;
begin
  LKeys := TList<TSortKey>.Create;
  try
    for var LPart in AText.Split([';', ','], TStringSplitOptions.ExcludeEmpty) do
    begin
      var LTokens := LPart.Trim.Split([' ', #9], TStringSplitOptions.ExcludeEmpty);
      if Length(LTokens) = 0 then
      begin
        Continue;
      end;

      var LKey := Default(TSortKey);
      var LDef := FieldDefs.Find(LTokens[0]);
      if not Assigned(LDef) then
      begin
        raise EDatabaseError.Create(SRes(@SIndexFieldNamesFieldNotFound, [LTokens[0]]));
      end;

      LKey.FieldName := LDef.Name;
      LKey.DataType := LDef.DataType;

      for var I := 1 to High(LTokens) do
      begin
        if SameText(LTokens[I], 'ASC') then
        begin
          LKey.Descending := False;
        end
        else
        if SameText(LTokens[I], 'DESC') then
        begin
          LKey.Descending := True;
        end
        else
        if SameText(LTokens[I], 'CIS') then
        begin
          LKey.CaseInsensitive := True;
        end
        else
        if SameText(LTokens[I], 'CS') then
        begin
          LKey.CaseInsensitive := False;
        end
        else
        begin
          raise EDatabaseError.Create(SRes(@SIndexFieldNamesUnknownDirective, [LTokens[I]]));
        end;
      end;

      LKeys.Add(LKey);
    end;

    Result := LKeys.ToArray;
  finally
    LKeys.Free;
  end;
end;

procedure TJsonDataSet.SetIndexFieldNames(const AValue: string);
begin
  if FIndexFieldNames = AValue then
  begin
    Exit;
  end;

  if FCursorOpen then
  begin
    // 파싱 실패(예외) 시 기존 정렬 상태 보존
    var LSortKeys := ParseIndexFieldNames(AValue);
    FIndexFieldNames := AValue;
    FSortKeys := LSortKeys;
    RebuildView;
    ViewChanged;
  end
  else
  begin
    FIndexFieldNames := AValue;   // Open 시점에 해석
  end;
end;

function TJsonDataSet.ExtractSortCell(AItemIdx: Integer; const AFieldName: string; ADataType: TFieldType): TSortCell;
begin
  Result := Default(TSortCell);
  Result.IsNull := True;

  var LObj := GetItemObject(AItemIdx);
  if not Assigned(LObj) then
  begin
    Exit;
  end;

  var LItem := FindCell(LObj, AFieldName);
  if not Assigned(LItem) or LItem.IsNull then
  begin
    Exit;
  end;

  try
    if IsIntegerType(ADataType) then
    begin
      Result.I := LItem.LongValue;   // Int64 원본 유지 — Double 경유 정밀도 손실 회피
    end
    else
    if IsFloatType(ADataType) then
    begin
      Result.N := LItem.FloatValue;
    end
    else
    if IsDateTimeType(ADataType) then
    begin
      var LDt: TDateTime;
      if not TryJsonItemToDateTime(LItem, ADataType, LDt) then
      begin
        Exit;   // 변환 실패 셀은 Null 취급 정렬
      end;

      Result.N := LDt;
    end
    else
    if IsDecimalType(ADataType) then
    begin
      var LBcd: TBcd;
      if not TryJsonItemToBcd(LItem, LBcd) then
      begin
        Exit;
      end;

      // 정렬 비교만 한다 — 값 보존과 달리 15자리 너머의 차이까지 가를 필요는 없다.
      Result.N := BcdToDouble(LBcd);
    end
    else
    if ADataType = ftBoolean then
    begin
      Result.I := Ord(LItem.BoolValue);
    end
    else
    begin
      case LItem.Typ of
        jdtArray:
          Result.S := LItem.ArrayValue.ToJSON;
        jdtObject:
          Result.S := LItem.ObjectValue.ToJSON;
      else
        Result.S := LItem.Value;
      end;
    end;

    Result.IsNull := False;
  except
    on EJsonCastException do
    begin
      Result.IsNull := True;
    end;
    on EConvertError do
    begin
      Result.IsNull := True;
    end;
  end;
end;

function TJsonDataSet.CompareSortCells(const ALeft, ARight: TSortCell; ADataType: TFieldType; ACaseInsensitive: Boolean): Integer;
begin
  // Null 은 오름차순 기준 맨 앞
  if ALeft.IsNull and ARight.IsNull then
  begin
    Exit(0);
  end;

  if ALeft.IsNull then
  begin
    Exit(-1);
  end;

  if ARight.IsNull then
  begin
    Exit(1);
  end;

  if IsIntegerType(ADataType) or (ADataType = ftBoolean) then
  begin
    Result := System.Math.CompareValue(ALeft.I, ARight.I);
  end
  else
  if IsFloatType(ADataType) or IsDecimalType(ADataType) or IsDateTimeType(ADataType) then
  begin
    Result := System.Math.CompareValue(ALeft.N, ARight.N);
  end
  else
  begin
    if ACaseInsensitive then
    begin
      Result := CompareText(ALeft.S, ARight.S);
    end
    else
    begin
      Result := CompareStr(ALeft.S, ARight.S);
    end;
  end;
end;

procedure TJsonDataSet.ApplySortToView;
var
  LKeyTable: TArray<TSortCell>;
begin
  if Length(FSortKeys) = 0 then
  begin
    Exit;
  end;

  var LArr := FView.ToArray;
  var LCount := Length(LArr);
  var LKeyCount := Length(FSortKeys);
  if LCount = 0 then
  begin
    Exit;
  end;

  // Schwartzian 사전추출 — flat [pos * LKeyCount + k], 비교 루프에서 JSON 재접근 없음
  SetLength(LKeyTable, LCount * LKeyCount);
  for var I := 0 to LCount - 1 do
  begin
    for var K := 0 to LKeyCount - 1 do
    begin
      LKeyTable[I * LKeyCount + K] := ExtractSortCell(LArr[I], FSortKeys[K].FieldName, FSortKeys[K].DataType);
    end;
  end;

  var LPositions: TArray<Integer>;
  SetLength(LPositions, LCount);
  for var I := 0 to LCount - 1 do
  begin
    LPositions[I] := I;
  end;

  var LComparer := TComparer<Integer>.Construct(
    function(const ALeft, ARight: Integer): Integer
    begin
      Result := 0;
      for var K := 0 to LKeyCount - 1 do
      begin
        Result := CompareSortCells(LKeyTable[ALeft * LKeyCount + K], LKeyTable[ARight * LKeyCount + K],
          FSortKeys[K].DataType, FSortKeys[K].CaseInsensitive);
        if FSortKeys[K].Descending then
        begin
          Result := -Result;
        end;

        if Result <> 0 then
        begin
          Exit;
        end;
      end;
    end);

  TArray.Sort<Integer>(LPositions, LComparer);

  FView.Clear;
  FView.Capacity := LCount;
  for var I := 0 to LCount - 1 do
  begin
    FView.Add(LArr[LPositions[I]]);
  end;
end;

{ ---- Locate / Lookup ---- }

function TJsonDataSet.Locate(const KeyFields: string; const KeyValues: Variant; Options: TLocateOptions): Boolean;

  procedure ScrollToVisible(AVisibleIdx: Integer);
  begin
    CheckBrowseMode;
    DoBeforeScroll;
    FCurrentRecord := AVisibleIdx;
    Resync([rmCenter]);
    DoAfterScroll;
  end;

var
  LFieldNames: TArray<string>;
  LDataTypes: TArray<TFieldType>;
  LValues: TArray<Variant>;
  LPrepared: TArray<TPreparedKey>;
begin
  Result := False;
  CheckActive;

  // 키 필드 해석
  var LParts := KeyFields.Split([';', ','], TStringSplitOptions.ExcludeEmpty);
  SetLength(LFieldNames, Length(LParts));
  SetLength(LDataTypes, Length(LParts));
  for var I := 0 to High(LParts) do
  begin
    var LField := FieldByName(LParts[I].Trim);
    LFieldNames[I] := LField.FieldName;
    LDataTypes[I] := LField.DataType;
  end;

  // 키 값 언팩(스칼라 → 1원소 배열)
  if VarIsArray(KeyValues) then
  begin
    SetLength(LValues, VarArrayHighBound(KeyValues, 1) - VarArrayLowBound(KeyValues, 1) + 1);
    for var I := 0 to High(LValues) do
    begin
      LValues[I] := KeyValues[VarArrayLowBound(KeyValues, 1) + I];
    end;
  end
  else
  begin
    SetLength(LValues, 1);
    LValues[0] := KeyValues;
  end;

  if Length(LValues) <> Length(LFieldNames) then
  begin
    Exit;
  end;

  // 키 사전 준비 — 대소문자 접기 1회
  SetLength(LPrepared, Length(LFieldNames));
  for var I := 0 to High(LFieldNames) do
  begin
    LPrepared[I].RawValue := LValues[I];
    LPrepared[I].IsStringClass := IsStringType(LDataTypes[I]);
    if LPrepared[I].IsStringClass then
    begin
      var LKeyStr := VarToStr(LValues[I]);
      if loCaseInsensitive in Options then
      begin
        LPrepared[I].FoldedStr := AnsiLowerCase(LKeyStr);
      end
      else
      begin
        LPrepared[I].FoldedStr := LKeyStr;
      end;
    end;
  end;

  for var J := 0 to FView.Count - 1 do
  begin
    var LMatch := True;
    for var I := 0 to High(LFieldNames) do
    begin
      if LPrepared[I].IsStringClass then
      begin
        var LCellStr := VarToStr(GetCellVariant(FView[J], LFieldNames[I], LDataTypes[I]));
        if loCaseInsensitive in Options then
        begin
          LCellStr := AnsiLowerCase(LCellStr);
        end;

        if loPartialKey in Options then
        begin
          LMatch := StartsStr(LPrepared[I].FoldedStr, LCellStr);
        end
        else
        begin
          LMatch := LCellStr = LPrepared[I].FoldedStr;
        end;
      end
      else
      begin
        LMatch := VarCompareValue(GetCellVariant(FView[J], LFieldNames[I], LDataTypes[I]), LPrepared[I].RawValue) = vrEqual;
      end;

      if not LMatch then
      begin
        Break;
      end;
    end;

    if LMatch then
    begin
      ScrollToVisible(J);
      Exit(True);
    end;
  end;
end;

function TJsonDataSet.Lookup(const KeyFields: string; const KeyValues: Variant; const ResultFields: string): Variant;
begin
  Result := Null;
  CheckActive;

  // 검색은 Locate 와 동일하되 커서 이동 없이 결과 필드만 반환 — 북마크 보존 재사용
  var LBookmark := Bookmark;
  DisableControls;
  try
    if not Locate(KeyFields, KeyValues, []) then
    begin
      Exit;
    end;

    var LResParts := ResultFields.Split([';', ','], TStringSplitOptions.ExcludeEmpty);
    if Length(LResParts) = 1 then
    begin
      Result := FieldByName(LResParts[0].Trim).Value;
    end
    else
    if Length(LResParts) > 1 then
    begin
      Result := VarArrayCreate([0, High(LResParts)], varVariant);
      for var I := 0 to High(LResParts) do
      begin
        Result[I] := FieldByName(LResParts[I].Trim).Value;
      end;
    end;

    if BookmarkValid(LBookmark) then
    begin
      Bookmark := LBookmark;
    end
    else
    begin
      First;
    end;
  finally
    EnableControls;
  end;
end;

procedure TJsonDataSet.SetSchemaSampleCount(const AValue: Integer);
begin
  FSchemaSampleCount := AValue;
end;

{$ENDREGION}

end.
