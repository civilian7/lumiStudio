/// <summary>
///   The only path by which data-aware controls reach data. Whether the source is a <c>TDataSet</c>,
///   a JSON DOM or XML, controls see only the interfaces declared here.
/// </summary>
/// <remarks>
///   Warning: why a cursor and not an expression: Delphi LiveBinding abstracted "which value goes where"
///   (expressions) and lost the notion of a record itself. Navigation, edit state and field metadata
///   disappeared, and those are exactly what <c>TDataSet</c> gave for free. Here it is the opposite: expressions are
///   left alone and only the source is turned into a narrow interface.
///
///   <para>Warning: do not make two versions. Giving a control a "TDataSource path" and an "interface path"
///   side by side makes the two paths drift apart. <c>TDataSet</c> comes into this interface through an adapter,
///   and controls know only the interface.</para>
///
///   <para>Warning: capabilities are declared. Sources differ in what they can do (XML may be read-only, JSON
///   PATCH differs from a dataset's state machine). A control looks at
///   <see cref="IFieldBinding.Capabilities"/> and disables the UI of missing features
///   instead of failing at run time. LiveBinding did not do this, and that was a problem.</para>
/// </remarks>
unit System.DataBinding;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.Decimals;
{$ENDREGION}

type
  /// <summary>One feature a data source supports.</summary>
  TDataCapability = (
    /// <summary>Record navigation (next/previous/first/last).</summary>
    dcNavigate,
    /// <summary>Modifying values of an existing record.</summary>
    dcEdit,
    /// <summary>Adding records.</summary>
    dcInsert,
    /// <summary>Deleting records.</summary>
    dcDelete,
    /// <summary>Sorting.</summary>
    dcSort,
    /// <summary>Filtering.</summary>
    dcFilter
  );

  /// <summary>Set of features a data source supports.</summary>
  TDataCapabilities = set of TDataCapability;

  /// <summary>
  ///   Edit state of the source: only what a control really has to tell apart.
  /// </summary>
  /// <remarks>
  ///   Warning: this does not imitate <c>TDataSetState</c>. The only thing a grid needs to know is
  ///   "is there an uncommitted edit now". If there is, the moment the cursor moves to draw another row,
  ///   <c>CheckBrowseMode</c> commits it early, causing the damage where data is committed just by scrolling.
  ///   States such as filtering or searching are left out because controls have no reason to tell them apart.
  /// </remarks>
  TDataState = (
    /// <summary>There is no source or it is closed: values cannot be read.</summary>
    dstInactive,
    /// <summary>Browsing (no uncommitted edit).</summary>
    dstBrowse,
    /// <summary>Editing an existing record.</summary>
    dstEdit,
    /// <summary>Inserting a new record.</summary>
    dstInsert
  );

  /// <summary>Logical type of a field, source neutral. Does not imitate the whole of <c>TFieldType</c>.</summary>
  TDataType = (
    dtUnknown,
    dtString,
    dtInteger,
    dtFloat,
    dtCurrency,
    dtBoolean,
    dtDate,
    dtTime,
    dtDateTime,
    dtBlob,
    dtMemo
  );

  /// <summary>Metadata of one field.</summary>
  TFieldInfo = record
    Name: string;
    DataType: TDataType;
    Size: Integer;
    ReadOnly: Boolean;
    /// <summary>Name shown on screen. If empty, <c>Name</c> is used.</summary>
    DisplayLabel: string;
  end;

  /// <summary>
  ///   The party a source notifies of value and position changes.
  /// </summary>
  /// <remarks>
  ///   Warning: this exists to remove an asymmetry in the contract. On the dataset path <c>TFieldDataLink</c>
  ///   notifies on its own, but on the JSON path the caller had to refresh by hand. Moving more controls over in that
  ///   state would produce controls whose "value does not change" depending on the source.
  /// </remarks>
  IDataObserver = interface
    ['{9E2A5C71-3B48-4D9A-A6E2-7C1F8B4D3E52}']
    /// <summary>The current record or a value changed: the screen must be read again.</summary>
    procedure BindingDataChanged;
  end;

  /// <summary>
  ///   Binding to a single field: the contract used by single-value controls such as <c>TDBEdit</c>.
  /// </summary>
  /// <remarks>
  ///   Warning: the point is that it works per field, not on a whole cursor. All that real data-aware controls use is
  ///   "read/write this field of the current record + edit state", so the contract is narrowed to just that.
  ///   A wider one would force every implementation to fill in methods nobody uses.
  /// </remarks>
  IFieldBinding = interface
    ['{4C4C1E4A-9C4D-4C2B-9B4A-2F1D6B8E5A31}']
    /// <summary>Whether the binding is actually in place (both the source and the field name are valid).</summary>
    function  IsBound: Boolean;
    /// <summary>Bound field name. Empty string if unbound.</summary>
    function  FieldName: string;
    /// <summary>Field metadata. Default value if unbound.</summary>
    function  FieldInfo: TFieldInfo;

    /// <summary>String to show on screen (formatted value). Empty string if unbound.</summary>
    function  GetText: string;
    /// <summary>Writes the value as a string. Ignored if <see cref="CanModify"/> is False.</summary>
    /// <param name="AValue">Value to write.</param>
    procedure SetText(const AValue: string);
    /// <summary>Whether the current value is NULL.</summary>
    function  IsNull: Boolean;
    /// <summary>Clears the value to NULL. Ignored if <see cref="CanModify"/> is False.</summary>
    procedure Clear;

    { Warning: typed accessors, only those real controls use (integer 5, date 4, Boolean 4, float 2, byte 2).
      Working only through GetText would mean rewriting string parsing in every control, and numbers and dates
      would break in round trips depending on the locale. }
    /// <summary>Integer value. 0 if there is no value or it cannot be converted.</summary>
    function  GetAsInteger: Int64;
    /// <summary>Writes an integer value.</summary>
    /// <param name="AValue">Value to write.</param>
    procedure SetAsInteger(const AValue: Int64);
    /// <summary>Floating-point value. 0 if there is no value or it cannot be converted.</summary>
    function  GetAsFloat: Double;
    /// <summary>Writes a floating-point value.</summary>
    /// <param name="AValue">Value to write.</param>
    procedure SetAsFloat(const AValue: Double);
    /// <summary>Boolean value. False if there is no value.</summary>
    function  GetAsBoolean: Boolean;
    /// <summary>Writes a Boolean value.</summary>
    /// <param name="AValue">Value to write.</param>
    procedure SetAsBoolean(const AValue: Boolean);
    /// <summary>Date and time value. 0 if there is no value.</summary>
    function  GetAsDateTime: TDateTime;
    /// <summary>Writes a date and time value.</summary>
    /// <param name="AValue">Value to write.</param>
    procedure SetAsDateTime(const AValue: TDateTime);
    /// <summary>Binary value (BLOB). Empty array if there is no value.</summary>
    function  GetAsBytes: TBytes;
    /// <summary>Writes a binary value.</summary>
    /// <param name="AValue">Value to write.</param>
    procedure SetAsBytes(const AValue: TBytes);
    /// <summary>Whether this field can be changed now (includes read-only and source state).</summary>
    function  CanModify: Boolean;

    /// <summary>
    ///   Starts editing. If already editing, returns True as is.
    /// </summary>
    /// <returns>True if the edit state was entered.</returns>
    function  BeginEdit: Boolean;
    /// <summary>Tells the source that the user changed the value (not committed yet).</summary>
    procedure MarkModified;
    /// <summary>Whether editing is in progress.</summary>
    function  IsEditing: Boolean;
    /// <summary>
    ///   Applies the value being edited to the record (for example when focus leaves).
    /// </summary>
    /// <exception cref="Exception">The source raises an exception if field validation fails; it is not swallowed.</exception>
    procedure CommitRecord;

    /// <summary>Features supported by the source this binding belongs to.</summary>
    function  Capabilities: TDataCapabilities;

    /// <summary>Registers an observer to receive value and position changes.</summary>
    /// <param name="AObserver">Observer to register. Adding the same one twice still calls it only once.</param>
    procedure AddObserver(const AObserver: IDataObserver);
    /// <summary>Removes an observer. Removing one that is not there is harmless.</summary>
    /// <param name="AObserver">Observer to remove.</param>
    procedure RemoveObserver(const AObserver: IDataObserver);
  end;

  /// <summary>
  ///   Implemented along with <see cref="IFieldBinding"/> by bindings that take a decimal number with all its digits.
  ///   Without it <c>SetAsFloat</c> is used to write, and then only up to 15 significant digits remain.
  /// </summary>
  IDecimalFieldBinding = interface
    ['{7D0A6B52-3E0F-4B1B-8C55-0E3B7A4C91D6}']
    /// <summary>Writes a decimal value. A number the field cannot hold raises an exception.</summary>
    /// <param name="AValue">Value to write.</param>
    procedure SetAsDecimal(const AValue: TDecimal);
  end;

  /// <summary>
  ///   Implemented along with <see cref="IDataCursor"/> by cursors that give field values as numbers rather than as
  ///   the displayed text. Without it the grid reads the displayed text as a number.
  /// </summary>
  IDecimalCursor = interface
    ['{5C1E8D94-7B23-4F6A-9A0D-61D2C7E3B805}']
    /// <summary>Whether the field value is a decimal: integer, currency or decimal field. False for float fields.</summary>
    /// <param name="AField">0-based field index.</param>
    function IsDecimalField(AField: Integer): Boolean;
    /// <summary>Whether the field value is a floating-point number (<c>Double</c>, <c>Single</c>).</summary>
    /// <param name="AField">0-based field index.</param>
    function IsRealField(AField: Integer): Boolean;
    /// <summary>Whether the field value is a date (including one with a time). False for time-only fields.</summary>
    /// <param name="AField">0-based field index.</param>
    function IsDateField(AField: Integer): Boolean;
    /// <summary>Value of the given row. False if it is Null or cannot be read.</summary>
    /// <remarks>Warning: like <c>GetAsStringAt</c>, it can change the current record position.</remarks>
    /// <param name="ARecNo">0-based record number.</param>
    /// <param name="AField">0-based field index.</param>
    /// <param name="AValue">The value read.</param>
    function TryGetDecimalAt(ARecNo, AField: Integer; out AValue: TDecimal): Boolean;
    /// <summary>Value of the current record. Also reads a value being edited.</summary>
    /// <param name="AField">0-based field index.</param>
    /// <param name="AValue">The value read.</param>
    function TryGetDecimal(AField: Integer; out AValue: TDecimal): Boolean;
    /// <summary>Value of a float or date field in the given row. False if it is Null or cannot be read.</summary>
    /// <remarks>Warning: like <c>GetAsStringAt</c>, it can change the current record position.</remarks>
    /// <param name="ARecNo">0-based record number.</param>
    /// <param name="AField">0-based field index.</param>
    /// <param name="AValue">The value read. A date is the number of its <c>TDateTime</c>.</param>
    function TryGetRealAt(ARecNo, AField: Integer; out AValue: Double): Boolean;
    /// <summary>Value of a float or date field in the current record. Also reads a value being edited.</summary>
    /// <param name="AField">0-based field index.</param>
    /// <param name="AValue">The value read. A date is the number of its <c>TDateTime</c>.</param>
    function TryGetReal(AField: Integer; out AValue: Double): Boolean;
  end;

  /// <summary>
  ///   Implemented by a dataset that reads its rows in parts. A data grid asks it for the next part when the user
  ///   scrolls near the last row read; a list or board that shows every row asks for the rest at once.
  /// </summary>
  /// <remarks>
  ///   <para>A dataset that has every row after <c>Open</c> does not need it. Unlike Delphi: the grid looks for this
  ///   interface, not for members named <c>SourceEOF</c>, <c>FetchNext</c> and <c>FetchAll</c>; a dataset that only has
  ///   such members shows its first part and no more.</para>
  ///   <para>The calls come on the main thread, never while the dataset is in an edit or insert state.</para>
  ///   <code>
  ///   type
  ///     TOrderDataSet = class(TMemoryTable, IRowFetcher)
  ///       function SourceEOF: Boolean;
  ///       procedure FetchNext;
  ///       procedure FetchAll;
  ///     end;
  ///   </code>
  /// </remarks>
  IRowFetcher = interface
    ['{2B6E5C0B-6B0B-4B0E-9C53-7D0F4B1E8A92}']
    /// <summary>True when the source has no more rows to read.</summary>
    function SourceEOF: Boolean;
    /// <summary>Reads the next part and adds its rows after the last one. The current record must stay the same.</summary>
    procedure FetchNext;
    /// <summary>Reads all the rows that are left. The current record must stay the same.</summary>
    procedure FetchAll;
  end;

  /// <summary>
  ///   Cursor over a set of records, used by controls that handle many records, such as grids.
  /// </summary>
  /// <remarks>
  ///   Warning: value access offers both <c>Variant</c> and typed fast paths. Grid scrolling accesses values
  ///   thousands of times, so with <c>Variant</c> alone every string causes an allocation (a cost already met in the
  ///   ColumnStore conversion). General code uses <c>GetValue</c>; grids use the typed methods.
  /// </remarks>
  IDataCursor = interface
    ['{7A1B9F3E-2D64-4E8C-8B71-5C9E4A2D6F80}']
    { Metadata }
    /// <summary>Number of fields this cursor provides by index.</summary>
    /// <remarks>Warning: a JSON source takes its fields from the keys of the first record, so keys that appear only in
    /// later records are not included.</remarks>
    function  FieldCount: Integer;
    /// <summary>Gets field metadata by index.</summary>
    /// <param name="AIndex">0-based field index.</param>
    function  FieldInfo(AIndex: Integer): TFieldInfo;
    /// <summary>Finds a field index by name (case-insensitive). -1 if not found.</summary>
    /// <param name="AName">Field name to find.</param>
    function  IndexOfField(const AName: string): Integer;

    { Cursor }
    /// <summary>Record count. -1 means unknown (streaming source): the caller must handle it.</summary>
    function  RecordCount: Integer;
    /// <summary>Current record number (0-based). -1 if there is no valid record.</summary>
    function  RecNo: Integer;
    /// <summary>Moves to the given record. Ignored if out of range.</summary>
    /// <param name="ARecNo">0-based record number.</param>
    procedure MoveTo(ARecNo: Integer);

    { Values, relative to the current record }
    /// <summary>True if the given field of the current record is NULL or the field does not exist.</summary>
    /// <param name="AField">0-based field index.</param>
    function  IsNull(AField: Integer): Boolean;
    /// <summary>Display string of the given field of the current record. Empty string if the field does not exist.</summary>
    /// <param name="AField">0-based field index.</param>
    function  GetAsString(AField: Integer): string;
    /// <summary>Reads the given field of the current record as a 64-bit integer. 0 if missing or NULL.</summary>
    /// <param name="AField">0-based field index.</param>
    function  GetAsInteger(AField: Integer): Int64;
    /// <summary>Reads the given field of the current record as a double. 0 if missing or NULL.</summary>
    /// <param name="AField">0-based field index.</param>
    function  GetAsFloat(AField: Integer): Double;
    /// <summary>General value access. Use the typed methods on frequently called paths.</summary>
    function  GetValue(AField: Integer): Variant;

    { Warning: random row access, for grids only.

      A grid scans the 20-50 visible rows on every paint. Moving row by row with MoveTo makes a dataset adapter
      move the real cursor each time (buffer reload), and scrolling becomes noticeably slow.
      Passing the row number lets the adapter optimize itself to move "only when needed",
      and array-like sources (JSON) simply index.

      Warning: side effect: this call can change the current record position (the dataset adapter really
      moves). Do not call it while editing. }

    /// <summary>String value of the given row and field. Empty string if out of range.</summary>
    /// <param name="ARecNo">0-based record number.</param>
    /// <param name="AField">0-based field index.</param>
    function  GetAsStringAt(ARecNo, AField: Integer): string;
    /// <summary>Whether the given row and field is NULL. True if out of range.</summary>
    /// <param name="ARecNo">0-based record number.</param>
    /// <param name="AField">0-based field index.</param>
    function  IsNullAt(ARecNo, AField: Integer): Boolean;

    /// <summary>
    ///   Whether there is an uncommitted edit now.
    /// </summary>
    /// <remarks>
    ///   The paint path uses it to decide whether the current row must be read from live values (the user input
    ///   being edited is not in the record yet). There is no need to ask whether it is safe to move to another row:
    ///   <see cref="GetAsStringAt"/> refuses dangerous moves itself, per source.
    /// </remarks>
    /// <returns>Current edit state of the source.</returns>
    function  State: TDataState;

    /// <summary>
    ///   Announces the start of a span of random row access. Must always be paired with <see cref="EndScan"/>.
    /// </summary>
    /// <remarks>
    ///   Warning: hook it to the grid's paint entry and exit; doing it per cell is pointless. The source has
    ///   two things to do: keep other controls from following the scan cursor while scanning (the dataset's
    ///   <c>DisableControls</c>), and remember the position before scanning and restore it in
    ///   <see cref="EndScan"/> (otherwise the last row drawn becomes the "current record").
    ///
    ///   <para>Array-like sources (JSON) have nothing to do: doing nothing is correct, and is the sign that
    ///   the abstraction is right.</para>
    ///
    ///   <para>Nested calls are counted: an inner <c>EndScan</c> does not end the outer scan.</para>
    /// </remarks>
    procedure BeginScan;
    /// <summary>Ends a scan span. Unmatched calls are ignored.</summary>
    procedure EndScan;

    /// <summary>
    ///   Creates a binding for writing to the given row and field.
    /// </summary>
    /// <remarks>
    ///   Warning: read with <see cref="GetAsStringAt"/> (no allocation), write with this; there is one path each.
    ///   Writing is not put directly on the cursor because the semantics of "writing a value" would then exist in two
    ///   places. This uses the already proven edit semantics of <see cref="IFieldBinding"/> (start editing,
    ///   check capabilities, commit) as they are. An object is created per cell, but writing is not a hot path:
    ///   reads happen thousands of times per scroll, a write once when the user commits a cell edit.
    ///
    ///   <para>Warning: do not cache the returned binding and swap its target. A reference the caller held would
    ///   silently point to another cell. Create a new one each time.</para>
    /// </remarks>
    /// <param name="ARecNo">0-based record number.</param>
    /// <param name="AField">0-based field index.</param>
    /// <returns>Field binding. The object is created even when out of range, with <c>IsBound</c> False.</returns>
    function  BindFieldAt(ARecNo, AField: Integer): IFieldBinding;

    /// <summary>Features this source supports.</summary>
    function  Capabilities: TDataCapabilities;
  end;

  /// <summary>
  ///   Adapter that wraps a <c>TNotifyEvent</c> as an <see cref="IDataObserver"/>.
  /// </summary>
  /// <remarks>
  ///   A managed record cannot implement an interface, so a small object like this is needed for a link to register
  ///   as an observer. The handler is a method pointer, so it does not raise the reference count of the target object:
  ///   no reference cycle arises.
  /// </remarks>
  TNotifyObserver = class(TInterfacedObject, IDataObserver)
  private
    FSender: TObject;
    FHandler: TNotifyEvent;
  public
    /// <summary>Creates the adapter.</summary>
    /// <param name="ASender">Sender to pass to the handler.</param>
    /// <param name="AHandler">Handler that receives notifications.</param>
    constructor Create(ASender: TObject; AHandler: TNotifyEvent);
    /// <summary>On a change notification, calls the handler with the Sender given at creation. No-op without a handler.</summary>
    procedure BindingDataChanged;
  end;

implementation

{$REGION 'TNotifyObserver'}

constructor TNotifyObserver.Create(ASender: TObject; AHandler: TNotifyEvent);
begin
  inherited Create;

  FSender := ASender;
  FHandler := AHandler;
end;

procedure TNotifyObserver.BindingDataChanged;
begin
  if Assigned(FHandler) then
  begin
    FHandler(FSender);
  end;
end;

{$ENDREGION}

end.
