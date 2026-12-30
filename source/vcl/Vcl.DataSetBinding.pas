/// <summary>
///   Adapter that presents a <c>TDataSet</c> as an <see cref="IFieldBinding"/>.
/// </summary>
/// <remarks>
///   Warning: it wraps <c>TFieldDataLink</c> instead of discarding it. Its notification wiring (record movement,
///   dataset state change, field change) is long proven, and rebuilding it here would create new bugs of the
///   "value sometimes does not change" kind from subtle timing differences. The interface covers only value access
///   and edit state.
/// </remarks>
unit Vcl.DataSetBinding;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.Variants,
  System.DateUtils,
  System.Rtti,
  System.Hash,
  Data.DB,
  Vcl.DBCtrls,
  System.DataBinding,
  System.Decimals,
  System.Internal.FloatText,
  System.Math;
{$ENDREGION}

type
  /// <summary>
  ///   Adapter that exposes one <c>TFieldDataLink</c> as an <see cref="IFieldBinding"/>.
  /// </summary>
  /// <remarks>
  ///   The link's lifetime is managed by its owner (<c>TDBFieldLink</c>) — this adapter only holds a reference and
  ///   does not free it. Being an interface it is reference counted, and owning the link too would decide the free
  ///   order in two places and cause a double free.
  /// </remarks>
  TDataSetFieldBinding = class(TInterfacedObject, IFieldBinding, IDecimalFieldBinding)
  private
    FDataLink: TFieldDataLink;
    /// <summary>Bound field. nil if not bound.</summary>
    function  Field: TField;
  public
    /// <summary>Creates the adapter.</summary>
    /// <param name="ADataLink">Link to wrap. Not owned.</param>
    constructor Create(ADataLink: TFieldDataLink);

    { IFieldBinding }
    /// <summary>Returns True if the link has a connected field.</summary>
    function  IsBound: Boolean;
    /// <summary>Returns the field name set on the link. Empty string if there is no link.</summary>
    function  FieldName: string;
    /// <summary>Returns the connected field's name, logical type, size, read-only flag and display name. Defaults if there is no field.</summary>
    function  FieldInfo: TFieldInfo;
    /// <summary>Returns the connected field's editing string (<c>Text</c>). Empty string if there is no field.</summary>
    function  GetText: string;
    /// <summary>Writes the editing string (<c>Text</c>) to a modifiable connected field.</summary>
    procedure SetText(const AValue: string);
    /// <summary>Returns True if there is no connected field or the value is Null.</summary>
    function  IsNull: Boolean;
    /// <summary>Clears the value of a modifiable connected field to Null.</summary>
    procedure Clear;
    /// <summary>Reads the connected field's value as a 64-bit integer. 0 if there is no field or it is Null.</summary>
    function  GetAsInteger: Int64;
    /// <summary>Writes a 64-bit integer value to a modifiable connected field.</summary>
    procedure SetAsInteger(const AValue: Int64);
    /// <summary>Reads the connected field's value as a double. 0 if there is no field or it is Null.</summary>
    function  GetAsFloat: Double;
    /// <summary>Writes a double value to a modifiable connected field.</summary>
    procedure SetAsFloat(const AValue: Double);
    /// <summary>Writes a decimal number to a modifiable field with its digits as is. A number the field cannot hold is an exception.</summary>
    procedure SetAsDecimal(const AValue: TDecimal);
    /// <summary>Reads the connected field's value as a boolean. False if there is no field or it is Null.</summary>
    function  GetAsBoolean: Boolean;
    /// <summary>Writes a boolean value to a modifiable connected field.</summary>
    procedure SetAsBoolean(const AValue: Boolean);
    /// <summary>Reads the connected field's value as date/time. 0 if there is no field or it is Null.</summary>
    function  GetAsDateTime: TDateTime;
    /// <summary>Writes a date/time value to a modifiable connected field.</summary>
    procedure SetAsDateTime(const AValue: TDateTime);
    /// <summary>Reads the connected field's value as a byte array. nil if there is no field or it is Null.</summary>
    function  GetAsBytes: TBytes;
    /// <summary>Writes a byte array to a modifiable connected field.</summary>
    procedure SetAsBytes(const AValue: TBytes);
    /// <summary>Asks the link whether the field can be modified. False if there is no link.</summary>
    function  CanModify: Boolean;
    /// <summary>Requests editing through the link. False if there is no link.</summary>
    function  BeginEdit: Boolean;
    /// <summary>Marks on the link that the control's input value changed.</summary>
    procedure MarkModified;
    /// <summary>Returns True if the link is editing.</summary>
    function  IsEditing: Boolean;
    /// <summary>Applies the control's modified value with the link's <c>UpdateRecord</c>. Validation exceptions propagate to the caller.</summary>
    procedure CommitRecord;
    /// <summary>Returns navigation, edit, insert, delete, sort and filter capabilities as a fixed set. Check actual modifiability with <see cref="CanModify"/>.</summary>
    function  Capabilities: TDataCapabilities;
    { Warning: does nothing. Notifications of the dataset path are already sent directly to the control by
      TFieldDataLink.OnDataChange, so sending here again would update the screen twice for one change.
      It fills the contract so that the caller (link) need not know the kind of source. }
    /// <summary>Ignores observer registration requests. Change notifications are sent by the link's <c>OnDataChange</c>.</summary>
    procedure AddObserver(const AObserver: IDataObserver);
    /// <summary>Ignores observer removal requests.</summary>
    procedure RemoveObserver(const AObserver: IDataObserver);
  end;

  /// <summary>
  ///   Adapter that presents a <c>TDataSet</c> as an <see cref="IDataCursor"/> (for grids).
  /// </summary>
  /// <remarks>
  ///   Warning: it minimizes cursor movement. A grid walks the visible rows on every paint, so if the requested row is
  ///   already current it does not move. The dataset's <c>RecNo</c> is 1-based and the contract is 0-based, so it
  ///   converts here.
  ///
  ///   <para>Warning: this adapter alone cannot replace <c>TDBGrid</c>. For a grid to walk cells it needs three more
  ///   things that are not here — (1) <c>DisableControls</c> while walking (otherwise edit controls on the same
  ///   <c>DataSource</c> follow the scan cursor), (2) restoring <c>RecNo</c> after walking (otherwise the last drawn
  ///   row becomes the "current record"), (3) not moving at all during edit or insert (<c>CheckBrowseMode</c> would
  ///   <c>Post</c> an unfinished edit early — damage where mere scrolling commits data).
  ///   <c>Vcl.DBGrids.HandleGetCellText</c> has all three, and each is the trace of a real bug fix. Until the
  ///   contract gains the concepts of edit state and scan range, swapping it in would regress.</para>
  ///
  ///   <para>Warning: the three rules the grid had are now here — <c>DisableControls</c> and <c>RecNo</c> restoration
  ///   for the scan section are handled by <see cref="BeginScan"/>/<see cref="EndScan"/>, and "do not move to another
  ///   row while editing" by <c>EnsureRow</c>. All three are traces of real bug fixes, so dropping any one
  ///   regresses.</para>
  /// </remarks>
  TDataSetCursor = class(TInterfacedObject, IDataCursor, IDecimalCursor)
  private
    FDataSet: TDataSet;
    /// <summary>Scan nesting depth. Keeps an inner <c>EndScan</c> from ending the outer scan.</summary>
    FScanDepth: Integer;
    /// <summary>Position at scan start (1-based). -1 if not valid.</summary>
    FScanSavedRecNo: Integer;
    /// <summary>Whether this scan actually called <c>DisableControls</c>.</summary>
    FScanDisabled: Boolean;
    { The app's scroll handlers detached while walking (see BeginScan). }
    FScanBeforeScroll: TDataSetNotifyEvent;
    FScanAfterScroll: TDataSetNotifyEvent;
    FOnRowEntered: TProc<Integer>;
    FEnteredRow: Integer;
    /// <summary>Moves to the requested row (does not move if already on it). True on success.</summary>
    function  EnsureRow(ARecNo: Integer): Boolean;
    /// <summary>Gets a field by index. nil if out of range.</summary>
    function  FieldAt(AIndex: Integer): TField;
  public
    /// <summary>Called each time the cursor lands on a new row while walking (that row number, from 0). Used when the walker has something more to read per row.</summary>
    property OnRowEntered: TProc<Integer> read FOnRowEntered write FOnRowEntered;
    /// <summary>Creates the adapter.</summary>
    /// <param name="ADataSet">Dataset to wrap. Not owned.</param>
    constructor Create(ADataSet: TDataSet);
    destructor Destroy; override;

    { IDataCursor }
    /// <summary>Returns the number of fields of the dataset. 0 if there is no dataset.</summary>
    function  FieldCount: Integer;
    /// <summary>Returns the given field's name, logical type, size, read-only flag and display name. Defaults if there is no field.</summary>
    function  FieldInfo(AIndex: Integer): TFieldInfo;
    /// <summary>Finds a field name case-insensitively and returns its 0-based index. -1 if none.</summary>
    function  IndexOfField(const AName: string): Integer;
    /// <summary>Returns the record count reported by the active dataset. 0 if there is no dataset or it is inactive.</summary>
    function  RecordCount: Integer;
    /// <summary>Returns the active dataset's <c>RecNo</c> minus 1 as a 0-based position. -1 if there is no dataset or it is inactive.</summary>
    function  RecNo: Integer;
    /// <summary>Attempts to move to the given 0-based row. Does not move to another row during edit or insert.</summary>
    /// <remarks>Warning: a failed move is not reported. Check the result with <see cref="RecNo"/>.</remarks>
    procedure MoveTo(ARecNo: Integer);
    /// <summary>Returns True if the given field does not exist in the current row or its value is Null.</summary>
    function  IsNull(AField: Integer): Boolean;
    /// <summary>Returns the display string (<c>DisplayText</c>) of the given field in the current row. Empty string if there is no field.</summary>
    function  GetAsString(AField: Integer): string;
    /// <summary>Reads the given field's value in the current row as a 64-bit integer. 0 if there is no field or it is Null.</summary>
    function  GetAsInteger(AField: Integer): Int64;
    /// <summary>Reads the given field's value in the current row as a double. 0 if there is no field or it is Null.</summary>
    function  GetAsFloat(AField: Integer): Double;
    /// <summary>Returns the <c>Value</c> of the given field in the current row. Null if there is no field.</summary>
    function  GetValue(AField: Integer): Variant;
    /// <summary>Moves to the given 0-based row and reads the field's display string. Empty string if it cannot move or there is no field.</summary>
    function  GetAsStringAt(ARecNo, AField: Integer): string;
    /// <summary>True for integer, currency and decimal fields.</summary>
    function  IsDecimalField(AField: Integer): Boolean;
    /// <summary>True for floating point fields.</summary>
    function  IsRealField(AField: Integer): Boolean;
    /// <summary>True for date fields. False for fields holding only a time.</summary>
    function  IsDateField(AField: Integer): Boolean;
    /// <summary>Reads the value of the given 0-based row as a decimal. False if Null or it cannot move.</summary>
    function  TryGetDecimalAt(ARecNo, AField: Integer; out AValue: TDecimal): Boolean;
    /// <summary>Reads the current row's value as a decimal. False if Null.</summary>
    function  TryGetDecimal(AField: Integer; out AValue: TDecimal): Boolean;
    /// <summary>Reads the floating point or date value of the given 0-based row. False if Null or it cannot move.</summary>
    function  TryGetRealAt(ARecNo, AField: Integer; out AValue: Double): Boolean;
    /// <summary>Reads the floating point or date value of the current row. False if Null.</summary>
    function  TryGetReal(AField: Integer; out AValue: Double): Boolean;
    /// <summary>Moves to the given 0-based row and checks whether the field is Null. True if it cannot move or there is no field.</summary>
    function  IsNullAt(ARecNo, AField: Integer): Boolean;
    /// <summary>Returns the dataset state as inactive, browse, edit or insert.</summary>
    function  State: TDataState;
    /// <summary>When the first scan starts, saves the active dataset's position and blocks updates of the connected controls.</summary>
    procedure BeginScan;
    /// <summary>When the outermost scan ends, returns to the saved row if possible and allows control updates again.</summary>
    procedure EndScan;
    /// <summary>Creates a new binding fixed to the given 0-based row and field index.</summary>
    function  BindFieldAt(ARecNo, AField: Integer): IFieldBinding;
    /// <summary>Returns navigation, edit, insert, delete, sort and filter capabilities as a fixed set.</summary>
    /// <remarks>Warning: does not check whether the individual dataset actually supports them.</remarks>
    function  Capabilities: TDataCapabilities;
  end;

  /// <summary>
  ///   Writable binding fixed to a specific row and field of a <c>TDataSet</c> (for grid cells).
  /// </summary>
  /// <remarks>
  ///   Warning: a different thing from <see cref="TDataSetFieldBinding"/>, which uses <c>TFieldDataLink</c>. That one
  ///   is for single-value controls that follow the current record; this one is fixed to the given row — a grid must
  ///   modify the cell the user picked wherever the cursor is.
  ///
  ///   <para>Value writes are applied to the field immediately (same as <c>TDataSetFieldBinding</c>).
  ///   Reverting is the dataset's <c>Cancel</c>, so there is no reason to keep pending values as with a JSON source.
  ///   <see cref="CommitRecord"/> does not <c>Post</c> — committing one cell is not committing the record, and
  ///   deciding when the row is left is the grid's job.</para>
  /// </remarks>
  TDataSetRowBinding = class(TInterfacedObject, IFieldBinding, IDecimalFieldBinding)
  private
    FDataSet: TDataSet;
    /// <summary>The fixed 0-based row number.</summary>
    FRecNo: Integer;
    FFieldIndex: Integer;
    /// <summary>
    ///   Gets only the field object without moving the cursor. nil if out of range.
    /// </summary>
    /// <remarks>
    ///   Metadata and capability queries must not cause row movement — merely asking <c>CanModify</c> would have the
    ///   side effect of moving the on-screen selection.
    /// </remarks>
    function  FieldObject: TField;
    /// <summary>Moves to the target row and returns the field. nil if it cannot move.</summary>
    function  Field: TField;
    /// <summary>Moves to the target row and enters edit state. True on success.</summary>
    function  EnsureEditing: Boolean;
  public
    /// <summary>Creates the binding.</summary>
    /// <param name="ADataSet">Target dataset. Not owned.</param>
    /// <param name="ARecNo">0-based row number.</param>
    /// <param name="AFieldIndex">0-based field index.</param>
    constructor Create(ADataSet: TDataSet; ARecNo, AFieldIndex: Integer);

    { IFieldBinding }
    /// <summary>Checks, without moving the cursor, whether the target field and row are valid. A current row being edited or inserted counts even beyond the record count.</summary>
    function  IsBound: Boolean;
    /// <summary>Returns the target field's name without moving the cursor. Empty string if there is no field.</summary>
    function  FieldName: string;
    /// <summary>Returns the target field's name, logical type, size, read-only flag and display name without moving the cursor. Defaults if there is no field.</summary>
    function  FieldInfo: TFieldInfo;
    /// <summary>Moves to the target row and reads the field's editing string (<c>Text</c>). Empty string if it cannot move or there is no field.</summary>
    function  GetText: string;
    /// <summary>If the target row can be edited, writes the editing string (<c>Text</c>) straight to the field.</summary>
    procedure SetText(const AValue: string);
    /// <summary>Returns True if it cannot move to the target row, there is no field or the value is Null.</summary>
    function  IsNull: Boolean;
    /// <summary>If the target row can be edited, clears the field value to Null.</summary>
    procedure Clear;
    /// <summary>Moves to the target row and reads the field value as a 64-bit integer. 0 if the field cannot be read or is Null.</summary>
    function  GetAsInteger: Int64;
    /// <summary>If the target row can be edited, writes a 64-bit integer value straight to the field.</summary>
    procedure SetAsInteger(const AValue: Int64);
    /// <summary>Moves to the target row and reads the field value as a double. 0 if the field cannot be read or is Null.</summary>
    function  GetAsFloat: Double;
    /// <summary>If the target row can be edited, writes a double value straight to the field.</summary>
    procedure SetAsFloat(const AValue: Double);
    /// <summary>Writes a decimal number to a modifiable field with its digits as is. A number the field cannot hold is an exception.</summary>
    procedure SetAsDecimal(const AValue: TDecimal);
    /// <summary>Moves to the target row and reads the field value as a boolean. False if the field cannot be read or is Null.</summary>
    function  GetAsBoolean: Boolean;
    /// <summary>If the target row can be edited, writes a boolean value straight to the field.</summary>
    procedure SetAsBoolean(const AValue: Boolean);
    /// <summary>Moves to the target row and reads the field value as date/time. 0 if the field cannot be read or is Null.</summary>
    function  GetAsDateTime: TDateTime;
    /// <summary>If the target row can be edited, writes a date/time value straight to the field.</summary>
    procedure SetAsDateTime(const AValue: TDateTime);
    /// <summary>Moves to the target row and reads the field value as a byte array. nil if the field cannot be read or is Null.</summary>
    function  GetAsBytes: TBytes;
    /// <summary>If the target row can be edited, writes a byte array straight to the field.</summary>
    procedure SetAsBytes(const AValue: TBytes);
    /// <summary>Checks, without moving the cursor, for a valid row and a writable dataset and data field.</summary>
    function  CanModify: Boolean;
    /// <summary>If modifiable, moves to the target row and starts editing. True even if that row is already being edited or inserted.</summary>
    function  BeginEdit: Boolean;
    /// <summary>Writing directly to the field makes the dataset mark itself modified, so nothing extra is done.</summary>
    procedure MarkModified;
    /// <summary>Returns True if the target row is the current row and the dataset is in edit or insert.</summary>
    function  IsEditing: Boolean;
    /// <summary>The value is already applied to the field, so this does nothing.</summary>
    /// <remarks>Warning: this call does not <c>Post</c> the record. The grid commits the record.</remarks>
    procedure CommitRecord;
    /// <summary>Returns navigation, edit, insert, delete, sort and filter capabilities as a fixed set. Check actual modifiability with <see cref="CanModify"/>.</summary>
    function  Capabilities: TDataCapabilities;
    { Notifications of the dataset path are received by the grid through its own TDataLink — sending here again would
      update twice for one change (same situation as TDataSetFieldBinding). }
    /// <summary>Ignores observer registration requests. The grid receives notifications from its own data link.</summary>
    procedure AddObserver(const AObserver: IDataObserver);
    /// <summary>Ignores observer removal requests.</summary>
    procedure RemoveObserver(const AObserver: IDataObserver);
  end;

/// <summary>
///   Translates a <c>TFieldType</c> into the source-neutral <see cref="TDataType"/>.
/// </summary>
/// <param name="AType">VCL field type.</param>
/// <returns>The corresponding logical type. <c>dtUnknown</c> for unknown types.</returns>
function FieldTypeToDataType(AType: TFieldType): TDataType;

/// <summary>Whether the "dataset changed" notification being received now is an echo sent when the grid's read scan ended.</summary>
/// <param name="ADataSet">Dataset that sent the notification.</param>
/// <returns>True if it is an echo — the content is unchanged, so there is nothing to reread or redraw.</returns>
/// <remarks>Checked at the very start of the data link's <c>DataSetChanged</c>. The notification comes synchronously on the sending thread, so it is true only inside it.</remarks>
function IsScanEcho(ADataSet: TDataSet): Boolean;

/// <summary>If the dataset fetches in pieces, fetches the remaining rows. Controls that must show all records at once call it before reading.</summary>
/// <param name="ADataSet">Target dataset. Does nothing if closed or being edited.</param>
/// <remarks>Warning: if not called, with FireDAC's default settings only the first batch (50 rows) appears in the list. On queries with very many rows this call takes long.</remarks>
procedure FetchAllRows(ADataSet: TDataSet);

/// <summary>Reads a field value as true/false. It need not be a boolean field (numbers are true if not 0, text true/y/yes/t/1).</summary>
/// <param name="AField">Field to read (must not be nil or NULL).</param>
/// <returns>True or false.</returns>
function FieldAsBoolean(AField: TField): Boolean;
/// <summary>Writes true/false to fit the field's type (boolean, number 0/1; text follows the notation it holds now).</summary>
/// <param name="AField">Field to write.</param>
/// <param name="AValue">Value to write.</param>
procedure FieldSetBoolean(AField: TField; AValue: Boolean);
/// <summary>Reads a field value as date/time. It need not be a date field (numbers are date values, text ISO 8601 or the regional format).</summary>
/// <param name="AField">Field to read (must not be nil or NULL).</param>
/// <returns>Date/time. 0 for text that could not be read.</returns>
function FieldAsDateTime(AField: TField): TDateTime;
/// <summary>Writes date/time to fit the field's type (date field, number, ISO 8601 text).</summary>
/// <param name="AField">Field to write.</param>
/// <param name="AValue">Value to write.</param>
procedure FieldSetDateTime(AField: TField; const AValue: TDateTime);

/// <summary>Fingerprint of the record currently positioned — a hash chaining the values of the non-BLOB fields.</summary>
/// <param name="ADataSet">An open dataset.</param>
/// <returns>Fingerprint. Rereading the same record gives the same value, and if any value differs it (almost always) differs.</returns>
/// <remarks>Record list controls use it to check "is that item on screen still that record" without moving the cursor.</remarks>
function RecordFingerprint(ADataSet: TDataSet): Cardinal;

/// <summary>Row the dataset cursor is on (from 0). While inserting, with no record number, the line after the last one.</summary>
function DataSetCurrentRow(ADataSet: TDataSet): Integer;

implementation

threadvar
  GScanEchoDataSet: TDataSet;

{ TFieldType → TDataType 매핑표. else-if 체인 대신 표로 둔다 — 새 타입을 붙일 때
  코드가 아니라 이 표만 늘어난다. }
type
  TFieldTypeMap = record
    Src: TFieldType;
    Dst: TDataType;
  end;

const
  CFieldTypeMap: array[0..19] of TFieldTypeMap = (
    (Src: ftString;       Dst: dtString),
    (Src: ftWideString;   Dst: dtString),
    (Src: ftFixedChar;    Dst: dtString),
    (Src: ftFixedWideChar;Dst: dtString),
    (Src: ftGuid;         Dst: dtString),
    (Src: ftSmallint;     Dst: dtInteger),
    (Src: ftInteger;      Dst: dtInteger),
    (Src: ftWord;         Dst: dtInteger),
    (Src: ftLargeint;     Dst: dtInteger),
    (Src: ftAutoInc;      Dst: dtInteger),
    (Src: ftFloat;        Dst: dtFloat),
    (Src: ftExtended;     Dst: dtFloat),
    (Src: ftSingle;       Dst: dtFloat),
    (Src: ftCurrency;     Dst: dtCurrency),
    (Src: ftBCD;          Dst: dtCurrency),
    (Src: ftFMTBcd;       Dst: dtCurrency),
    (Src: ftBoolean;      Dst: dtBoolean),
    (Src: ftDate;         Dst: dtDate),
    (Src: ftTime;         Dst: dtTime),
    (Src: ftDateTime;     Dst: dtDateTime)
  );

function FieldTypeToDataType(AType: TFieldType): TDataType;
begin
  Result := dtUnknown;

  for var I := Low(CFieldTypeMap) to High(CFieldTypeMap) do
  begin
    if CFieldTypeMap[I].Src = AType then
    begin
      Exit(CFieldTypeMap[I].Dst);
    end;
  end;

  { BLOB 계열은 종류가 많아 표 대신 범위로 본다. }
  if AType in [ftMemo, ftWideMemo, ftFmtMemo] then
  begin
    Exit(dtMemo);
  end;

  if AType in [ftBlob, ftGraphic, ftTypedBinary, ftOraBlob, ftBytes, ftVarBytes] then
  begin
    Result := dtBlob;
  end;
end;

{ 요청 행으로 옮긴다(이미 그 행이면 움직이지 않는다). 커서와 행 바인딩이 같은 규칙을
  쓰도록 유닛 함수로 둔다 — 두 벌이 되면 한쪽만 고쳐지고 미묘하게 갈린다. }
function IsScanEcho(ADataSet: TDataSet): Boolean;
begin
  Result := (ADataSet <> nil) and (GScanEchoDataSet = ADataSet);
end;

function DataSetCurrentRow(ADataSet: TDataSet): Integer;
begin
  Result := -1;
  if (ADataSet = nil) or not ADataSet.Active then
  begin
    Exit;
  end;

  Result := ADataSet.RecNo - 1;

  { 주의: 삽입 중에는 레코드 번호가 없는 데이터셋이 있다(ClientDataSet·FireDAC 은 -1 을 준다). 그 레코드를
    「행 번호를 모른다」로 두면 그리드의 맨 아래 새 행이 첫 칸만 받고 나머지 칸의 입력을 버린다. 맨 끝 다음 줄로 본다. }
  if (Result < 0) and (ADataSet.State = dsInsert) then
  begin
    Result := ADataSet.RecordCount;
  end;
end;

procedure FetchAllRows(ADataSet: TDataSet);
begin
  if (ADataSet = nil) or not ADataSet.Active or (ADataSet.State in [dsEdit, dsInsert]) then
  begin
    Exit;
  end;

  { 데이터셋 종류에 묶이지 않으려고 이름으로 찾는다 — SourceEOF(원본을 다 읽었는가)와 FetchAll 을 가진
    데이터셋(FireDAC)이면 남은 행을 마저 가져온다. 그런 멤버가 없으면 이미 전부 든 데이터셋이다. }
  var LContext := TRttiContext.Create;
  var LType := LContext.GetType(ADataSet.ClassType);
  if LType = nil then
  begin
    Exit;
  end;

  var LEof := LType.GetProperty('SourceEOF');
  var LFetch := LType.GetMethod('FetchAll');
  if (LEof = nil) or (LFetch = nil) or (LEof.PropertyType = nil) or
     (LEof.PropertyType.Handle <> TypeInfo(Boolean)) or (Length(LFetch.GetParameters) <> 0) then
  begin
    Exit;
  end;

  if not LEof.GetValue(ADataSet).AsBoolean then
  begin
    LFetch.Invoke(ADataSet, []);
  end;
end;

{ 주의: 참·거짓을 <b>불리언 필드가 아닌 필드</b>에 두는 DB 가 흔하다 — SQLite 에는 불리언 형이 없어 정수로 오고,
  오래된 스키마는 'Y'/'N' 글자를 쓴다. 그런 필드에 TField.AsBoolean 을 쓰면 변환 예외가 나, 체크박스·스위치·토글을
  묶는 순간 폼이 죽는다. 숫자는 0 이 아니면 참, 글자는 흔한 표기로 읽고, 쓸 때는 그 필드의 형에 맞춰 쓴다. }
function FieldAsBoolean(AField: TField): Boolean;
begin
  if AField.DataType = ftBoolean then
  begin
    Exit(AField.AsBoolean);
  end;

  if AField is TNumericField then
  begin
    Exit(AField.AsFloat <> 0);
  end;

  var LText := Trim(AField.AsString);
  Result := SameText(LText, 'true') or SameText(LText, 'y') or SameText(LText, 'yes') or
    SameText(LText, 't') or (LText = '1');
end;

procedure FieldSetBoolean(AField: TField; AValue: Boolean);
begin
  if AField.DataType = ftBoolean then
  begin
    AField.AsBoolean := AValue;
  end
  else
  if AField is TNumericField then
  begin
    AField.AsInteger := Ord(AValue);
  end
  else
  begin
    { 글자 필드 — 지금 든 값의 표기를 따른다(Y/N 을 쓰던 필드에 True/False 를 넣지 않는다). }
    var LOld := Trim(AField.AsString);
    if SameText(LOld, 'y') or SameText(LOld, 'n') then
    begin
      if AValue then
      begin
        AField.AsString := 'Y';
      end
      else
      begin
        AField.AsString := 'N';
      end;
    end
    else
    if (LOld = '1') or (LOld = '0') then
    begin
      AField.AsString := IntToStr(Ord(AValue));
    end
    else
    begin
      AField.AsString := BoolToStr(AValue, True);
    end;
  end;
end;

const
  { 날짜·시각 필드 — FPC 의 db 에는 델파이의 ftTimeStampOffset 이 없다 }
  DateTimeFieldTypes = [ftDate, ftTime, ftDateTime, ftTimeStamp, ftOraTimeStamp];

{ 주의: 날짜를 <b>날짜 필드가 아닌 필드</b>에 두는 DB 도 흔하다 — SQLite 는 날짜를 글자(ISO 8601)나 숫자로 둔다.
  그런 필드에 TField.AsDateTime 을 쓰면 변환 예외가 나 날짜 컨트롤을 묶는 순간 폼이 죽는다. 숫자는 날짜 값으로,
  글자는 ISO 8601 → 지역 형식 순으로 읽고(읽지 못하면 0), 쓸 때는 그 필드의 형에 맞춰 쓴다. }
function FieldAsDateTime(AField: TField): TDateTime;
begin
  if AField.DataType in DateTimeFieldTypes then
  begin
    Exit(AField.AsDateTime);
  end;

  if AField is TNumericField then
  begin
    Exit(AField.AsFloat);
  end;

  var LText := Trim(AField.AsString);
  if LText = '' then
  begin
    Exit(0);
  end;

  if not TryISO8601ToDate(LText, Result, False) then
  begin
    Result := StrToDateTimeDef(LText, 0);
  end;
end;

procedure FieldSetDecimal(AField: TField; const AValue: TDecimal);
begin
  if AField is TNumericField then
  begin
    AField.AsDecimal := AValue;
  end
  else
  begin
    AField.AsFloat := AValue.ToDouble;
  end;
end;

procedure FieldSetDateTime(AField: TField; const AValue: TDateTime);
begin
  if AField.DataType in DateTimeFieldTypes then
  begin
    AField.AsDateTime := AValue;
  end
  else
  if AField is TNumericField then
  begin
    AField.AsFloat := AValue;
  end
  else
  if Frac(AValue) = 0 then
  begin
    AField.AsString := FormatDateTime('yyyy"-"mm"-"dd', AValue);
  end
  else
  begin
    AField.AsString := FormatDateTime('yyyy"-"mm"-"dd"T"hh":"nn":"ss', AValue);
  end;
end;

function RecordFingerprint(ADataSet: TDataSet): Cardinal;
begin
  Result := 0;
  if (ADataSet = nil) or not ADataSet.Active then
  begin
    Exit;
  end;

  var LHash := THashBobJenkins.Create;
  for var I := 0 to ADataSet.FieldCount - 1 do
  begin
    var LField := ADataSet.Fields[I];

    // 큰 값(BLOB·메모)은 읽는 값이 비싸다 — 지문에서는 뺀다.
    if LField.IsBlob then
    begin
      Continue;
    end;

    if LField.IsNull then
    begin
      LHash.Update(#1);
    end
    else
    begin
      LHash.Update(LField.AsString);
    end;

    LHash.Update(#0);
  end;

  Result := Cardinal(LHash.HashAsInteger);
end;

function DataSetSeekRow(ADataSet: TDataSet; ARecNo: Integer): Boolean;
begin
  Result := False;
  if (ADataSet = nil) or not ADataSet.Active or (ARecNo < 0) then
  begin
    Exit;
  end;

  { 주의: 이미 그 행이면 움직이지 않는다 — 이 한 줄이 그리드 스크롤 비용을 좌우한다. }
  if DataSetCurrentRow(ADataSet) = ARecNo then
  begin
    Exit(True);
  end;

  { 주의: 편집·삽입 중에는 다른 행으로 옮기지 않는다. 커서 이동이 CheckBrowseMode 를 부르고,
    그것이 미완성 편집을 조기 Post 시킨다 — 스크롤이나 리페인트만으로 입력 중인 값이
    확정되는 데이터 손상이다. 다른 행은 편집이 끝난 뒤 리페인트에서 갱신된다. }
  if ADataSet.State in [dsEdit, dsInsert] then
  begin
    Exit;
  end;

  try
    ADataSet.RecNo := ARecNo + 1;
    Result := ADataSet.RecNo = ARecNo + 1;
  except
    { RecNo 를 지원하지 않는 단방향 데이터셋도 있다 — 그 경우 이 소스는 그리드에
      쓸 수 없다. 예외를 그리기 코드로 올리지 않고 실패로 알린다. }
    Result := False;
  end;
end;

{ TDataSetState → 계약의 상태. 컨트롤이 구분해야 하는 셋 외에는 전부 dstBrowse 다 —
  dsFilter·dsSetKey 등은 "미확정 편집이 있는가" 물음에 영향을 주지 않는다. }
function DataSetStateOf(ADataSet: TDataSet): TDataState;
begin
  if (ADataSet = nil) or not ADataSet.Active then
  begin
    Exit(dstInactive);
  end;

  case ADataSet.State of
    dsEdit:
      Result := dstEdit;

    dsInsert:
      Result := dstInsert;
  else
    Result := dstBrowse;
  end;
end;

{$REGION 'TDataSetCursor'}

constructor TDataSetCursor.Create(ADataSet: TDataSet);
begin
  inherited Create;

  FDataSet := ADataSet;
  FScanSavedRecNo := -1;
end;

destructor TDataSetCursor.Destroy;
begin
  { 주의: 스캔이 열린 채로 해제되면 데이터셋이 영원히 DisableControls 상태로 남는다 —
    화면이 통째로 갱신을 멈추고, 원인이 여기라는 것을 알아내기 어렵다. }
  if FScanDisabled then
  begin
    FScanDepth := 1;
    EndScan;
  end;

  inherited;
end;

function TDataSetCursor.FieldAt(AIndex: Integer): TField;
begin
  if (FDataSet = nil) or (AIndex < 0) or (AIndex >= FDataSet.FieldCount) then
  begin
    Exit(nil);
  end;

  Result := FDataSet.Fields[AIndex];
end;

function TDataSetCursor.EnsureRow(ARecNo: Integer): Boolean;
begin
  Result := DataSetSeekRow(FDataSet, ARecNo);

  if Result and Assigned(FOnRowEntered) and (FScanDepth > 0) and (ARecNo <> FEnteredRow) then
  begin
    FEnteredRow := ARecNo;
    FOnRowEntered(ARecNo);
  end;
end;

function TDataSetCursor.FieldCount: Integer;
begin
  if FDataSet = nil then
  begin
    Exit(0);
  end;

  Result := FDataSet.FieldCount;
end;

function TDataSetCursor.FieldInfo(AIndex: Integer): TFieldInfo;
begin
  Result := Default(TFieldInfo);

  var LField := FieldAt(AIndex);
  if LField = nil then
  begin
    Exit;
  end;

  Result.Name := LField.FieldName;
  Result.DataType := FieldTypeToDataType(LField.DataType);
  Result.Size := LField.Size;
  Result.ReadOnly := LField.ReadOnly;
  Result.DisplayLabel := LField.DisplayLabel;
end;

function TDataSetCursor.IndexOfField(const AName: string): Integer;
begin
  Result := -1;
  if FDataSet = nil then
  begin
    Exit;
  end;

  for var I := 0 to FDataSet.FieldCount - 1 do
  begin
    if SameText(FDataSet.Fields[I].FieldName, AName) then
    begin
      Exit(I);
    end;
  end;
end;

function TDataSetCursor.RecordCount: Integer;
begin
  if (FDataSet = nil) or not FDataSet.Active then
  begin
    Exit(0);
  end;

  Result := FDataSet.RecordCount;
end;

function TDataSetCursor.RecNo: Integer;
begin
  if (FDataSet = nil) or not FDataSet.Active then
  begin
    Exit(-1);
  end;

  { 데이터셋은 1-based, 계약은 0-based. 삽입 중인 레코드는 DataSetCurrentRow 가 자리를 정한다. }
  Result := DataSetCurrentRow(FDataSet);
end;

procedure TDataSetCursor.MoveTo(ARecNo: Integer);
begin
  EnsureRow(ARecNo);
end;

function TDataSetCursor.IsNull(AField: Integer): Boolean;
begin
  var LField := FieldAt(AField);
  Result := (LField = nil) or LField.IsNull;
end;

function TDataSetCursor.GetAsString(AField: Integer): string;
begin
  var LField := FieldAt(AField);
  if LField = nil then
  begin
    Exit('');
  end;

  { 주의: 메모 필드의 DisplayText 는 내용이 아니라 「(MEMO)」 같은 표식이다. 긴 글을 TEXT 로 두는 DB(SQLite·
    PostgreSQL)는 평범한 이름·제목 열도 메모 필드로 오므로, 그대로 쓰면 그리드와 목록의 칸이 전부 표식으로 찬다.
    메모는 내용을 준다(앱이 OnGetText 를 달았으면 그것이 정한 글을 따른다). }
  if (LField.DataType in [ftMemo, ftWideMemo, ftFmtMemo]) and not Assigned(LField.OnGetText) then
  begin
    Exit(LField.AsString);
  end;

  Result := LField.DisplayText;
end;

function TDataSetCursor.GetAsInteger(AField: Integer): Int64;
begin
  var LField := FieldAt(AField);
  if (LField = nil) or LField.IsNull then
  begin
    Exit(0);
  end;

  Result := LField.AsLargeInt;
end;

function TDataSetCursor.GetAsFloat(AField: Integer): Double;
begin
  var LField := FieldAt(AField);
  if (LField = nil) or LField.IsNull then
  begin
    Exit(0);
  end;

  Result := LField.AsFloat;
end;

function TDataSetCursor.GetValue(AField: Integer): Variant;
begin
  var LField := FieldAt(AField);
  if LField = nil then
  begin
    Exit(Null);
  end;

  Result := LField.Value;
end;

function TDataSetCursor.GetAsStringAt(ARecNo, AField: Integer): string;
begin
  if not EnsureRow(ARecNo) then
  begin
    Exit('');
  end;

  Result := GetAsString(AField);
end;

function TDataSetCursor.IsDecimalField(AField: Integer): Boolean;
begin
  var LField := FieldAt(AField);
  Result := (LField <> nil) and (LField.DataType in [ftShortint, ftByte, ftSmallint, ftWord, ftInteger, ftLongWord,
    ftLargeint, ftAutoInc, ftCurrency, ftBCD, ftFMTBcd]);
end;

function TDataSetCursor.IsRealField(AField: Integer): Boolean;
begin
  var LField := FieldAt(AField);
  Result := (LField <> nil) and (LField.DataType in [ftFloat, ftSingle, ftExtended]);
end;

function TDataSetCursor.TryGetDecimalAt(ARecNo, AField: Integer; out AValue: TDecimal): Boolean;
begin
  AValue := TDecimal.Zero;
  Result := EnsureRow(ARecNo) and TryGetDecimal(AField, AValue);
end;

function TDataSetCursor.TryGetDecimal(AField: Integer; out AValue: TDecimal): Boolean;
begin
  AValue := TDecimal.Zero;
  var LField := FieldAt(AField);
  Result := (LField <> nil) and not LField.IsNull;
  if Result then
  begin
    AValue := LField.AsDecimal;
  end;
end;

function TDataSetCursor.IsDateField(AField: Integer): Boolean;
begin
  var LField := FieldAt(AField);
  Result := (LField <> nil) and (LField.DataType in [ftDate, ftDateTime, ftTimeStamp]);
end;

function TDataSetCursor.TryGetRealAt(ARecNo, AField: Integer; out AValue: Double): Boolean;
begin
  AValue := 0;
  Result := EnsureRow(ARecNo) and TryGetReal(AField, AValue);
end;

function TDataSetCursor.TryGetReal(AField: Integer; out AValue: Double): Boolean;
begin
  AValue := 0;
  var LField := FieldAt(AField);
  Result := (LField <> nil) and not LField.IsNull;
  if not Result then
  begin
    Exit;
  end;

  if IsDateField(AField) then
  begin
    AValue := LField.AsDateTime;
  end
  else
  if LField.DataType = ftSingle then
  begin
    // Single 의 0.1 은 Double 로 0.100000001490116 이다 — 적힌 수로 읽어 필드의 DisplayText 와 같게 반올림한다.
    AValue := ShownSingle(LField.AsFloat);
  end
  else
  begin
    AValue := LField.AsFloat;
  end;
end;

function TDataSetCursor.IsNullAt(ARecNo, AField: Integer): Boolean;
begin
  if not EnsureRow(ARecNo) then
  begin
    Exit(True);
  end;

  Result := IsNull(AField);
end;

function TDataSetCursor.State: TDataState;
begin
  Result := DataSetStateOf(FDataSet);
end;

procedure TDataSetCursor.BeginScan;
begin
  Inc(FScanDepth);

  { 중첩된 안쪽 호출은 아무것도 하지 않는다 — 위치 저장은 바깥 스캔의 것이어야 한다. }
  if FScanDepth <> 1 then
  begin
    Exit;
  end;

  FScanSavedRecNo := -1;
  FScanDisabled := False;
  FEnteredRow := -1;

  if (FDataSet = nil) or not FDataSet.Active then
  begin
    Exit;
  end;

  { 주의: 훑기 전 위치를 기억하고, 훑는 동안 같은 DataSource 에 붙은 컨트롤이 스캔 커서를
    따라다니지 않게 막는다. 안 막으면 화면은 1행을 고른 채인데 편집기에는 마지막으로
    그린 레코드가 떠 있다. }
  { 주의: 편집·삽입 중에는 컨트롤을 끄지 않는다. 그 상태에서는 커서를 옮기지 않으므로(DataSetSeekRow) 끌 까닭이 없고,
    껐다 켜면 데이터셋이 「전부 바뀌었다」고 알려 같은 데이터 소스의 입력 칸이 치고 있던 글자를 필드 값으로 덮는다. }
  if FDataSet.State in [dsEdit, dsInsert] then
  begin
    Exit;
  end;

  FScanSavedRecNo := FDataSet.RecNo;
  FDataSet.DisableControls;
  FScanDisabled := True;

  { 주의: 훑는 동안은 앱의 BeforeScroll·AfterScroll 을 떼어 둔다. 값을 읽으려고 옮기는 것은 앱이 보는
    「레코드 이동」이 아니다 — 붙여 두면 그리거나 목록을 채울 때마다 처리기가 읽은 행 수만큼 돌아,
    거기서 디테일을 다시 여는 앱은 화면이 그려질 때마다 질의를 쏟아 낸다. 커서는 끝에서 제자리로 돌아온다. }
  FScanBeforeScroll := FDataSet.BeforeScroll;
  FScanAfterScroll := FDataSet.AfterScroll;
  FDataSet.BeforeScroll := nil;
  FDataSet.AfterScroll := nil;
end;

procedure TDataSetCursor.EndScan;
begin
  { 짝이 맞지 않는 호출은 무시한다 — 페인트 경로에서 예외를 던질 이유가 없다. }
  if FScanDepth = 0 then
  begin
    Exit;
  end;

  Dec(FScanDepth);
  if FScanDepth > 0 then
  begin
    Exit;
  end;

  if not FScanDisabled then
  begin
    Exit;
  end;

  FScanDisabled := False;
  try
    { 주의: 읽으려고 옮긴 커서는 반드시 되돌린다. 안 그러면 마지막으로 그린 행이 "현재
      레코드"가 된다. 편집 중이었다면 애초에 움직이지 않았으므로 되돌릴 것도 없다. }
    if (FDataSet <> nil) and FDataSet.Active and (FScanSavedRecNo >= 1) and
       not (FDataSet.State in [dsEdit, dsInsert]) and (FDataSet.RecNo <> FScanSavedRecNo) then
    begin
      try
        FDataSet.RecNo := FScanSavedRecNo;
      except
        { 스캔 중 레코드가 지워졌거나 RecNo 를 못 쓰는 소스면 되돌릴 수 없다. 복원 실패는
          화면 선택이 어긋나는 정도이고, 여기서 예외를 올리면 페인트가 통째로 죽는다. }
      end;
    end;
  finally
    if FDataSet <> nil then
    begin
      // 떼어 둔 앱의 스크롤 처리기를 되돌린다 — 커서를 제자리에 놓은 뒤라 처리기는 이 왕복을 보지 못한다.
      FDataSet.BeforeScroll := FScanBeforeScroll;
      FDataSet.AfterScroll := FScanAfterScroll;
      FScanBeforeScroll := nil;
      FScanAfterScroll := nil;

      { 주의: EnableControls 는 커서가 제자리로 돌아왔어도 「전부 바뀌었다」(deDataSetChange)를 무조건 보낸다.
        그릴 때마다 나가는 이 통지는 메아리다 — 받는 쪽이 그대로 믿으면 같은 데이터셋의 그리드 둘이 서로를
        끝없이 다시 그리고, 목록 콤보는 그릴 때마다 전 레코드를 다시 읽는다. 보내는 동안 표시를 세워
        우리 쪽 링크들이 IsScanEcho 로 걸러 내게 한다. }
      var LPrevEcho := GScanEchoDataSet;
      GScanEchoDataSet := FDataSet;
      try
        FDataSet.EnableControlsUnchanged;
      finally
        GScanEchoDataSet := LPrevEcho;
      end;
    end;
  end;

  FScanSavedRecNo := -1;
end;

function TDataSetCursor.BindFieldAt(ARecNo, AField: Integer): IFieldBinding;
begin
  { 주의: 매번 새로 만든다 — 하나를 캐시해 대상만 갈아 끼우면 호출자가 들고 있던 참조가
    조용히 다른 셀을 가리킨다. 쓰기는 뜨거운 경로가 아니라 이 할당이 문제되지 않는다. }
  Result := TDataSetRowBinding.Create(FDataSet, ARecNo, AField);
end;

function TDataSetCursor.Capabilities: TDataCapabilities;
begin
  Result := [dcNavigate, dcEdit, dcInsert, dcDelete, dcSort, dcFilter];
end;

{$ENDREGION}

{$REGION 'TDataSetFieldBinding'}

constructor TDataSetFieldBinding.Create(ADataLink: TFieldDataLink);
begin
  inherited Create;

  FDataLink := ADataLink;
end;

function TDataSetFieldBinding.Field: TField;
begin
  if FDataLink = nil then
  begin
    Exit(nil);
  end;

  Result := FDataLink.Field;
end;

function TDataSetFieldBinding.IsBound: Boolean;
begin
  Result := Field <> nil;
end;

function TDataSetFieldBinding.FieldName: string;
begin
  if FDataLink = nil then
  begin
    Exit('');
  end;

  Result := FDataLink.FieldName;
end;

function TDataSetFieldBinding.FieldInfo: TFieldInfo;
begin
  Result := Default(TFieldInfo);

  var LField := Field;
  if LField = nil then
  begin
    Exit;
  end;

  Result.Name := LField.FieldName;
  Result.DataType := FieldTypeToDataType(LField.DataType);
  Result.Size := LField.Size;
  Result.ReadOnly := LField.ReadOnly;
  Result.DisplayLabel := LField.DisplayLabel;
end;

function TDataSetFieldBinding.GetText: string;
begin
  var LField := Field;
  if LField = nil then
  begin
    Exit('');
  end;

  { 주의: 메모·BLOB 필드의 Text 는 내용이 아니라 「(MEMO)」 같은 종류 이름이다. 그대로 보이면 그 글자 뒤에
    친 것이 필드에 쓰여 본문을 덮는다. 내용은 AsString 으로 읽고 쓴다. }
  if LField is TBlobField then
  begin
    Exit(LField.AsString);
  end;

  { Text 는 서식이 적용된 편집용 문자열이다(DisplayText 가 아니다) — 기존 컨트롤 동작 유지. }
  Result := LField.Text;
end;

procedure TDataSetFieldBinding.SetText(const AValue: string);
begin
  var LField := Field;
  if (LField = nil) or not CanModify then
  begin
    Exit;
  end;

  if LField is TBlobField then
  begin
    LField.AsString := AValue;
    Exit;
  end;

  LField.Text := AValue;
end;

function TDataSetFieldBinding.IsNull: Boolean;
begin
  var LField := Field;
  Result := (LField = nil) or LField.IsNull;
end;

{ 타입별 접근자 — TField 로 그대로 위임한다. 미바인딩·읽기전용이면 무해한 기본값. }

procedure TDataSetFieldBinding.Clear;
begin
  var LField := Field;
  if (LField <> nil) and CanModify then
  begin
    LField.Clear;
  end;
end;

function TDataSetFieldBinding.GetAsInteger: Int64;
begin
  var LField := Field;
  if (LField = nil) or LField.IsNull then
  begin
    Exit(0);
  end;

  Result := LField.AsLargeInt;
end;

procedure TDataSetFieldBinding.SetAsInteger(const AValue: Int64);
begin
  var LField := Field;
  if (LField <> nil) and CanModify then
  begin
    LField.AsLargeInt := AValue;
  end;
end;

function TDataSetFieldBinding.GetAsFloat: Double;
begin
  var LField := Field;
  if (LField = nil) or LField.IsNull then
  begin
    Exit(0);
  end;

  Result := LField.AsFloat;
end;

procedure TDataSetFieldBinding.SetAsFloat(const AValue: Double);
begin
  var LField := Field;
  if (LField <> nil) and CanModify then
  begin
    LField.AsFloat := AValue;
  end;
end;

procedure TDataSetFieldBinding.SetAsDecimal(const AValue: TDecimal);
begin
  var LField := Field;
  if (LField <> nil) and CanModify then
  begin
    FieldSetDecimal(LField, AValue);
  end;
end;

function TDataSetFieldBinding.GetAsBoolean: Boolean;
begin
  var LField := Field;
  if (LField = nil) or LField.IsNull then
  begin
    Exit(False);
  end;

  Result := FieldAsBoolean(LField);
end;

procedure TDataSetFieldBinding.SetAsBoolean(const AValue: Boolean);
begin
  var LField := Field;
  if (LField <> nil) and CanModify then
  begin
    FieldSetBoolean(LField, AValue);
  end;
end;

function TDataSetFieldBinding.GetAsDateTime: TDateTime;
begin
  var LField := Field;
  if (LField = nil) or LField.IsNull then
  begin
    Exit(0);
  end;

  Result := FieldAsDateTime(LField);
end;

procedure TDataSetFieldBinding.SetAsDateTime(const AValue: TDateTime);
begin
  var LField := Field;
  if (LField <> nil) and CanModify then
  begin
    FieldSetDateTime(LField, AValue);
  end;
end;

function TDataSetFieldBinding.GetAsBytes: TBytes;
begin
  var LField := Field;
  if (LField = nil) or LField.IsNull then
  begin
    Exit(nil);
  end;

  Result := LField.AsBytes;
end;

procedure TDataSetFieldBinding.SetAsBytes(const AValue: TBytes);
begin
  var LField := Field;
  if (LField <> nil) and CanModify then
  begin
    LField.AsBytes := AValue;
  end;
end;

function TDataSetFieldBinding.CanModify: Boolean;
begin
  Result := (FDataLink <> nil) and FDataLink.CanModify;
end;

function TDataSetFieldBinding.BeginEdit: Boolean;
begin
  if FDataLink = nil then
  begin
    Exit(False);
  end;

  if FDataLink.Editing then
  begin
    Exit(True);
  end;

  { 주의: 데이터셋은 편집 상태로 들어가면서 「레코드가 바뀌었다」고 알린다(deRecordChange). 컨트롤은 대개
    값을 <b>바꾼 뒤에</b> 이것을 부르므로, 그 통지를 그대로 넘기면 컨트롤이 방금 받은 입력을 필드의 옛 값으로
    덮는다 — 첫 글자가 사라지고, 스위치의 첫 클릭이 튕겨 돌아온다. 들어가는 동안은 통지를 넘기지 않는다.
    레코드 내용은 그대로이므로 놓치는 것이 없다. }
  var LSaved := FDataLink.OnDataChange;
  FDataLink.OnDataChange := nil;
  try
    Result := FDataLink.Edit;
  finally
    FDataLink.OnDataChange := LSaved;
  end;
end;

procedure TDataSetFieldBinding.MarkModified;
begin
  if FDataLink <> nil then
  begin
    FDataLink.Modified;
  end;
end;

function TDataSetFieldBinding.IsEditing: Boolean;
begin
  Result := (FDataLink <> nil) and FDataLink.Editing;
end;

procedure TDataSetFieldBinding.CommitRecord;
begin
  if FDataLink <> nil then
  begin
    { 검증 실패 예외는 그대로 전파한다 — 호출측(컨트롤)이 포커스를 붙잡아야 한다. }
    FDataLink.UpdateRecord;
  end;
end;

procedure TDataSetFieldBinding.AddObserver(const AObserver: IDataObserver);
begin
  { TFieldDataLink 가 이미 통지한다 — 위 선언부 주석 참조. }
end;

procedure TDataSetFieldBinding.RemoveObserver(const AObserver: IDataObserver);
begin
end;

function TDataSetFieldBinding.Capabilities: TDataCapabilities;
begin
  { TDataSet 은 전부 할 수 있다고 본다 — 개별 데이터셋의 제약(읽기전용 쿼리 등)은
    CanModify 가 런타임에 답한다. }
  Result := [dcNavigate, dcEdit, dcInsert, dcDelete, dcSort, dcFilter];
end;

{$ENDREGION}

{$REGION 'TDataSetRowBinding'}

constructor TDataSetRowBinding.Create(ADataSet: TDataSet; ARecNo, AFieldIndex: Integer);
begin
  inherited Create;

  FDataSet := ADataSet;
  FRecNo := ARecNo;
  FFieldIndex := AFieldIndex;
end;

function TDataSetRowBinding.FieldObject: TField;
begin
  if (FDataSet = nil) or not FDataSet.Active or
     (FFieldIndex < 0) or (FFieldIndex >= FDataSet.FieldCount) then
  begin
    Exit(nil);
  end;

  Result := FDataSet.Fields[FFieldIndex];
end;

function TDataSetRowBinding.Field: TField;
begin
  Result := nil;
  if not DataSetSeekRow(FDataSet, FRecNo) then
  begin
    Exit;
  end;

  Result := FieldObject;
end;

function TDataSetRowBinding.EnsureEditing: Boolean;
begin
  Result := False;
  if not CanModify then
  begin
    Exit;
  end;

  if not DataSetSeekRow(FDataSet, FRecNo) then
  begin
    Exit;
  end;

  if FDataSet.State in [dsEdit, dsInsert] then
  begin
    Exit(True);
  end;

  { 값을 쓰려면 편집 상태여야 한다. 여기서 열지 않으면 호출측이 BeginEdit 을 잊었을 때
    TField 대입이 예외를 던진다 — 조용히 무시하는 것보다 열어 주는 편이 낫고,
    되돌리기는 데이터셋의 Cancel 이 그대로 맡는다. }
  FDataSet.Edit;
  Result := FDataSet.State in [dsEdit, dsInsert];
end;

function TDataSetRowBinding.IsBound: Boolean;
begin
  Result := False;
  if (FieldObject = nil) or (FRecNo < 0) then
  begin
    Exit;
  end;

  if FRecNo < FDataSet.RecordCount then
  begin
    Exit(True);
  end;

  { 주의: 삽입 중인 레코드는 <c>RecordCount</c> 밖일 수 있다(데이터셋마다 다르다). 그리드의
    하단 append 행이 정확히 이 경우다 — 여기서 미바인딩으로 답하면 첫 컬럼을 채운 뒤
    나머지 컬럼 입력이 <b>조용히 사라진다</b>. }
  Result := (FDataSet.State in [dsEdit, dsInsert]) and (DataSetCurrentRow(FDataSet) = FRecNo);
end;

function TDataSetRowBinding.FieldName: string;
begin
  var LField := FieldObject;
  if LField = nil then
  begin
    Exit('');
  end;

  Result := LField.FieldName;
end;

function TDataSetRowBinding.FieldInfo: TFieldInfo;
begin
  Result := Default(TFieldInfo);

  var LField := FieldObject;
  if LField = nil then
  begin
    Exit;
  end;

  Result.Name := LField.FieldName;
  Result.DataType := FieldTypeToDataType(LField.DataType);
  Result.Size := LField.Size;
  Result.ReadOnly := LField.ReadOnly;
  Result.DisplayLabel := LField.DisplayLabel;
end;

function TDataSetRowBinding.GetText: string;
begin
  var LField := Field;
  if LField = nil then
  begin
    Exit('');
  end;

  // 메모·BLOB 은 내용을 읽는다(TDataSetFieldBinding.GetText 의 주의 참조).
  if LField is TBlobField then
  begin
    Exit(LField.AsString);
  end;

  { Text 는 편집용 서식 문자열이다 — 화면 표시용 DisplayText 는 커서의 GetAsStringAt 이 준다. }
  Result := LField.Text;
end;

procedure TDataSetRowBinding.SetText(const AValue: string);
begin
  if not EnsureEditing then
  begin
    Exit;
  end;

  if FieldObject is TBlobField then
  begin
    FieldObject.AsString := AValue;
    Exit;
  end;

  FieldObject.Text := AValue;
end;

function TDataSetRowBinding.IsNull: Boolean;
begin
  var LField := Field;
  Result := (LField = nil) or LField.IsNull;
end;

procedure TDataSetRowBinding.Clear;
begin
  if not EnsureEditing then
  begin
    Exit;
  end;

  FieldObject.Clear;
end;

function TDataSetRowBinding.GetAsInteger: Int64;
begin
  var LField := Field;
  if (LField = nil) or LField.IsNull then
  begin
    Exit(0);
  end;

  Result := LField.AsLargeInt;
end;

procedure TDataSetRowBinding.SetAsInteger(const AValue: Int64);
begin
  if not EnsureEditing then
  begin
    Exit;
  end;

  FieldObject.AsLargeInt := AValue;
end;

function TDataSetRowBinding.GetAsFloat: Double;
begin
  var LField := Field;
  if (LField = nil) or LField.IsNull then
  begin
    Exit(0);
  end;

  Result := LField.AsFloat;
end;

procedure TDataSetRowBinding.SetAsFloat(const AValue: Double);
begin
  if not EnsureEditing then
  begin
    Exit;
  end;

  FieldObject.AsFloat := AValue;
end;

procedure TDataSetRowBinding.SetAsDecimal(const AValue: TDecimal);
begin
  if not EnsureEditing then
  begin
    Exit;
  end;

  FieldSetDecimal(FieldObject, AValue);
end;

function TDataSetRowBinding.GetAsBoolean: Boolean;
begin
  var LField := Field;
  if (LField = nil) or LField.IsNull then
  begin
    Exit(False);
  end;

  Result := FieldAsBoolean(LField);
end;

procedure TDataSetRowBinding.SetAsBoolean(const AValue: Boolean);
begin
  if not EnsureEditing then
  begin
    Exit;
  end;

  FieldSetBoolean(FieldObject, AValue);
end;

function TDataSetRowBinding.GetAsDateTime: TDateTime;
begin
  var LField := Field;
  if (LField = nil) or LField.IsNull then
  begin
    Exit(0);
  end;

  Result := FieldAsDateTime(LField);
end;

procedure TDataSetRowBinding.SetAsDateTime(const AValue: TDateTime);
begin
  if not EnsureEditing then
  begin
    Exit;
  end;

  FieldSetDateTime(FieldObject, AValue);
end;

function TDataSetRowBinding.GetAsBytes: TBytes;
begin
  var LField := Field;
  if (LField = nil) or LField.IsNull then
  begin
    Exit(nil);
  end;

  Result := LField.AsBytes;
end;

procedure TDataSetRowBinding.SetAsBytes(const AValue: TBytes);
begin
  if not EnsureEditing then
  begin
    Exit;
  end;

  FieldObject.AsBytes := AValue;
end;

function TDataSetRowBinding.CanModify: Boolean;
begin
  var LField := FieldObject;
  if (LField = nil) or not IsBound then
  begin
    Exit(False);
  end;

  { 계산·조회 필드는 쓸 수 없다 — 쓸 수 있다고 답하면 그리드가 편집기를 열어 놓고
    대입에서 예외가 난다. }
  Result := FDataSet.CanModify and not LField.ReadOnly and (LField.FieldKind = fkData);
end;

function TDataSetRowBinding.BeginEdit: Boolean;
begin
  Result := EnsureEditing;
end;

procedure TDataSetRowBinding.MarkModified;
begin
  { 값을 TField 에 직접 쓰므로 데이터셋이 이미 수정됨으로 표시한다 — 따로 알릴 것이 없다. }
end;

function TDataSetRowBinding.IsEditing: Boolean;
begin
  Result := (FDataSet <> nil) and FDataSet.Active and
    (FDataSet.State in [dsEdit, dsInsert]) and (FDataSet.RecNo = FRecNo + 1);
end;

procedure TDataSetRowBinding.CommitRecord;
begin
  { 주의: 값은 SetXxx 시점에 이미 필드에 들어갔으므로 반영할 것이 없고, Post 는 하지 않는다 —
    셀 하나의 확정이 레코드의 확정은 아니다(행을 벗어날 때 확정하는 것은 그리드의 몫).
    여기서 Post 하면 컬럼을 옮길 때마다 레코드가 확정되어, 여러 컬럼을 채우는 삽입 행이
    첫 컬럼 입력만으로 서버에 나간다. }
end;

function TDataSetRowBinding.Capabilities: TDataCapabilities;
begin
  Result := [dcNavigate, dcEdit, dcInsert, dcDelete, dcSort, dcFilter];
end;

procedure TDataSetRowBinding.AddObserver(const AObserver: IDataObserver);
begin
  { 그리드가 자기 TDataLink 로 통지를 받는다 — 위 선언부 주석 참조. }
end;

procedure TDataSetRowBinding.RemoveObserver(const AObserver: IDataObserver);
begin
end;

{$ENDREGION}

end.
