/// <summary>
///   Wiring that attaches a grid to a <c>TDataSource</c>. Detached from the grid class.
/// </summary>
/// <remarks>
///   Warning: <c>TDBGrid</c> (flat) and <c>TDBBandGrid</c> (band) have diverging inheritance lines - they inherit
///   <c>TGrid</c> and <c>TBandGrid</c> respectively - so single inheritance cannot share the DB wiring. So the wiring
///   is kept as something they have. The grid becomes a thin shell and only passes a few overrides here.
///
///   This class uses only the public API of the grid (<c>Columns</c>, <c>Row</c>, <c>RowCount</c>, <c>Options</c>,
///   <c>Invalidate</c>). Things needing the protected area, such as editor control, stay in the grid side overrides.
/// </remarks>
unit Vcl.GridDataBinder;

interface

{$REGION 'uses'}
uses
  System.Classes,
  System.SysUtils,
  System.Rtti,
  System.Generics.Collections,
  Winapi.Windows,
  Data.DB,
  System.Async,
  System.DataBinding,
  System.Decimals,
  Vcl.Grid;
{$ENDREGION}

type
  TGridDataBinder = class;

/// <summary>The kind if the field value is a number or date, otherwise <c>gvkText</c>.</summary>
/// <param name="ACursor">Cursor that reads the field. <c>gvkText</c> if nil.</param>
/// <param name="AField">Field index of the cursor.</param>
function CursorValueKind(const ACursor: IDataCursor; AField: Integer): TGridValueKind;
/// <summary>Reads the value of a number or date field. Does not go through formatting.</summary>
/// <param name="ACursor">Cursor that reads the field.</param>
/// <param name="AField">Field index of the cursor.</param>
/// <param name="ARecNo">0-based record number. -1 reads the current record without moving (including values being
/// edited).</param>
/// <returns><c>gvkEmpty</c> if empty, <c>gvkText</c> for a field that is neither number nor date.</returns>
function CursorCellValue(const ACursor: IDataCursor; AField: Integer; ARecNo: Integer = -1): TGridCellValue;
/// <summary>Format applied to the field's display text (<c>DisplayFormat</c>). Empty string if none.</summary>
function FieldDisplayFormat(AField: TField): string;

type

  /// <summary>Internal TDataLink that delegates dataset events to the binder.</summary>
  TGridBinderDataLink = class(TDataLink)
  strict private
    FBinder: TGridDataBinder;
  protected
    procedure ActiveChanged; override;
    procedure DataSetChanged; override;
    procedure DataSetScrolled(ADistance: Integer); override;
    procedure EditingChanged; override;
    procedure LayoutChanged; override;
    procedure RecordChanged(AField: TField); override;
    procedure UpdateData; override;
  public
    constructor Create(ABinder: TGridDataBinder);
  end;

  /// <summary>Data-aware grid behavior options.</summary>
  TDBGridOption = (
    dgEditing,        // allow in-cell editing
    dgConfirmDelete,  // delete confirmation dialog
    dgCancelOnExit    // auto Cancel on leaving an empty inserted row
  );
  /// <summary>Option set deciding whether cell editing is allowed, record deletion is confirmed and leaving an empty
/// inserted row auto cancels.</summary>
  TDBGridOptions = set of TDBGridOption;

  /// <summary>All the wiring connecting a grid and a dataset.</summary>
  TGridDataBinder = class
  strict private
    FGrid: TCustomGrid;
    FDataLink: TGridBinderDataLink;
    FOptions: TDBGridOptions;
    FAutoColumns: Boolean;
    /// Whether moving the dataset from the selected row is in progress (prevents scroll notifications from coming back and
/// repeating forever)
    FSyncingRow: Boolean;
    { Grid row at the moment the dataset entered edit or insert state. Committed when leaving that row. -1 = not
      editing. }
    FEditGridRow: Integer;
    /// Whether the cursor is being moved to read cell text (prevents syncing in between)
    FReadingCells: Boolean;
    FUpdatingField: Boolean;
    { Cell text read (row and field to text) and the scan state while drawing. See HandleGetCellText. }
    FCellCache: TDictionary<Int64, string>;
    { Values of cells read - cleared together with FCellCache }
    FValueCache: TDictionary<Int64, TGridCellValue>;
    FPaintDepth: Integer;
    FPaintScanOpen: Boolean;
    FPaintPrevReading: Boolean;
    { Dataset that fetches in parts (see FetchMoreRows) - members found once per class, and the deferred fetch. }
    FRtti: TRttiContext;
    FFetchClass: TClass;
    FFetchEofProp: TRttiProperty;
    FFetchNextMethod: TRttiMethod;
    FFetchQueued: Boolean;
    FAlive: IAliveToken;
    /// <summary>
    ///   Value access path. The grid looks only at this, not at fields.
    /// </summary>
    /// <remarks>
    ///   Warning: all scan rules (<c>DisableControls</c>, restoring <c>RecNo</c>, no moving during editing) are inside
    ///   this adapter. When the grid scanned <c>TField</c> directly, the same rules were scattered here, and all three
    ///   were attached one by one only after real bugs.
    ///   Record creation and deletion still handle the dataset directly - not general enough to put in the contract,
    ///   and the grid knows <c>TDataSource</c> anyway.
    /// </remarks>
    FCursor: IDataCursor;
    { StandOnRow: data row the fields read while the handler draws (-1 = none) and how it was stood on }
    FStandRow: Integer;
    FStandHow: (shLive, shLooked, shMoved);
    { Value reader of the same cursor - do not query the interface per cell }
    FNumbers: IDecimalCursor;
    { Field found last time per column. Used after checking the name is unchanged }
    FFieldHints: TArray<Integer>;
    /// Dataset at the time the cursor was created (the cursor is recreated if it changes)
    FCursorDataSet: TDataSet;
    procedure AutoCreateColumns;
    procedure ForgetCells;
    procedure OpenPaintScan(const ACursor: IDataCursor);
    { The dataset's current record is that row and is being edited - the value being typed can be read only there }
    function  IsEditedRow(const ACursor: IDataCursor; ARow: Integer): Boolean;
    { Whether this binder gives the cell text. False if the app swapped OnGetCellText: then the visible text is the
      value }
    function  GivesCellText: Boolean;
    function  GetDataSource: TDataSource;
    procedure SetDataSource(AValue: TDataSource);
  public
    constructor Create(AGrid: TCustomGrid);
    destructor Destroy; override;

    /// <summary>Cursor on the current dataset. nil if none.</summary>
    function  Cursor: IDataCursor;
    /// <summary>Cursor field index matching the column's <c>DataField</c>. -1 if none.</summary>
    /// <param name="ACol">Column index.</param>
    function  FieldIndexOfColumn(ACol: Integer): Integer;
    /// <summary>The dataset changed - makes the grid discard cached aggregates and repaints.</summary>
    procedure RefreshGrid;
    /// <summary>Matches the grid row count to the record count (one extra append row if editable).</summary>
    procedure RefreshRowCount;
    /// <summary>If the screen reached the end of the fetched rows, schedules fetching the next batch.</summary>
    procedure QueueFetchIfNearEnd;
    /// <summary>If more rows remain in the source, fetches the next batch. True if fetched.</summary>
    function  FetchMoreRows: Boolean;

    { --- handlers connected to grid events --- }
    /// <summary>Reads the display string of the field linked to a cell. For the current row being edited or inserted,
/// reads the uncommitted value.</summary>
    /// <param name="AText">The string read. Empty string if there is no field or the row cannot be read.</param>
    /// <remarks>Warning: during edit or insert you cannot move to another row, so that row's cells may show as empty
    ///   strings.</remarks>
    procedure HandleGetCellText(ASender: TObject; ACol, ARow: Integer; var AText: string);
    /// <summary>Fills the range the column does not set with the field's.</summary>
    procedure AddLimits(ACol: Integer; var AContext: TInplaceEditContext);
    /// <summary>If another record is being edited and this row cannot be written, the reason. A dataset edits only one
/// record at a time.</summary>
    function  RowWriteError(ARow: Integer): string;
    /// <summary>Whether it is the new row at the very bottom that has no record yet.</summary>
    function  IsAppendRow(ARow: Integer): Boolean;
    /// <summary>Whether this column shows a real field. Then totals and formats are done in real too.</summary>
    function  IsRealColumn(ACol: Integer): Boolean;
    /// <summary>What the value of the field this column shows is. <c>gvkText</c> if the app sets the text
/// (<c>OnGetCellText</c>, the field's <c>OnGetText</c>).</summary>
    function  ColumnValueKind(ACol: Integer): TGridValueKind;
    /// <summary>Reads the value of a number or date field. The visible text is rounded to the format and cannot be used
/// for calculation.</summary>
    /// <returns>True if this column shows such a field. If False the grid reads the text.</returns>
    function  ReadValue(ACol, ARow: Integer; out AValue: TGridCellValue): Boolean;
    /// <summary>Format of the field applied to the cell text. Empty string if the app swapped
/// <c>OnGetCellText</c>.</summary>
    function  ShownFormat(ACol: Integer): string;
    /// <summary>Applies the input of an editable cell to the field, and inserts a new record when a value is first entered
/// in the bottom append row.</summary>
    /// <remarks>Even after applying the cell value, the dataset's <c>Post</c> is deferred until leaving the
    /// row.</remarks>
    procedure HandleSetCellText(ASender: TObject; ACol, ARow: Integer; const AText: string);

    { --- points called from grid overrides --- }
    /// <summary>
    ///   When the selected row changes, moves the dataset's current record to that row too.
    /// </summary>
    /// <remarks>
    ///   Warning: without this, edit controls attached to the same DataSource do not follow the grid selection - the
    ///   reason for a data-aware grid disappears. Reading cells also moves RecNo (<c>HandleGetCellText</c>), so the
    ///   cursor position after drawing became the "current record": the screen had row 1 selected while the editor
    ///   showed the last record.
    /// </remarks>
    procedure SyncDataSetToRow;
    /// <summary>Matches the grid's selected row to the dataset's current record (the opposite direction is
/// <see cref="SyncDataSetToRow"/>).</summary>
    procedure SyncRowToDataSet;
    /// <summary>
    ///   Opens one drawing as one scan section. The matching <c>EndPaintScan</c> is required.
    /// </summary>
    /// <remarks>
    ///   Warning: the scan is applied on paint entry and exit - per cell it would only repeat opening and closing and
    ///   be meaningless. While scanning visible rows the cursor moves around, but returns to the original position at
    ///   exit.
    /// </remarks>
    /// <param name="AWasReading">Previous state. Pass to <c>EndPaintScan</c> as is.</param>
    /// <returns>True if a scan was actually opened (False if there is no cursor).</returns>
    function  BeginPaintScan(out AWasReading: Boolean): Boolean;
    /// <summary>Closes the paint scan.</summary>
    /// <param name="AWasReading">Previous state <c>BeginPaintScan</c> gave.</param>
    procedure EndPaintScan(AWasReading: Boolean);
    /// <summary>Whether the record of this data row can be read through fields. False for a line without a record (the
/// bottom append row).</summary>
    function  CanStandOnRow(ARow: Integer): Boolean;
    /// <summary>
    ///   Makes field values and <c>RecNo</c> be those of this data row until <c>StepBack</c>. The current record is
    ///   not moved, editing continues and there are no scroll events.
    /// </summary>
    /// <remarks>
    ///   Our datasets read with <c>TCalcRowsDataSet.LookAt</c>. Other datasets move the cursor with the drawing scan
    ///   and put it back - it cannot be moved during editing, so it can stand only on the row being edited.
    /// </remarks>
    /// <returns>True if it stood there.</returns>
    function  StandOnRow(ARow: Integer): Boolean;
    procedure StepBack;
    /// <summary>Handles data-aware only keys (Esc cancel, Insert insert, Ctrl+Delete delete).</summary>
    /// <param name="AKey">Key code. Set to 0 if handled.</param>
    /// <param name="AShift">Modifier keys.</param>
    /// <returns>True if handled - the grid skips default handling.</returns>
    function  HandleKeyDown(var AKey: Word; AShift: TShiftState): Boolean;
    /// <summary>Processing right before a row move - cancels an empty inserted row with <c>dgCancelOnExit</c>.</summary>
    procedure BeforeRowChange;
    { the column's field takes values: False when it is read-only, calculated or looked up, or the data set cannot be
      changed. True without a field or an open data set }
    function  IsFieldWritable(ACol: Integer): Boolean;
    /// <summary>Whether this cell can actually be written through UIA (added on top of the grid common judgment).</summary>
    /// <param name="ARow">Target visible row.</param>
    /// <param name="ACol">Target column.</param>
    /// <returns>True if it can be applied to the dataset.</returns>
    function  IsCellEditable(ARow, ACol: Integer): Boolean;
    /// <summary>Checks whether the linked <c>DataSource</c> is gone and disconnects.</summary>
    /// <param name="AComponent">The component going away.</param>
    /// <param name="AOperation">Notification kind.</param>
    procedure Notification(AComponent: TComponent; AOperation: TOperation);

    { --- points the DataLink calls back --- }
    /// <summary>Discards editor input; on opening the dataset builds columns automatically, on closing cleans up the
/// automatic columns and cursor, then updates the row count and screen.</summary>
    procedure DataLinkActiveChanged;
    /// <summary>Unless reading cells or writing fields, updates the grid row count to the record count and requests a
/// repaint.</summary>
    procedure DataLinkChanged;
    /// <summary>Rebuilds the automatic columns of the active dataset and updates the row count and screen. Skips the
/// notification during a paint scan.</summary>
    procedure DataLinkLayoutChanged;
    /// <summary>Requests a grid repaint unless reading cells or writing fields.</summary>
    /// <param name="AField">Field included in the change notification. The whole grid is repainted regardless of the
    /// field.</param>
    procedure DataLinkRecordChanged(AField: TField);
    procedure DataLinkUpdateData;
    /// <summary>Unless reading cells or writing fields, discards editor input and requests a grid repaint.</summary>
    procedure DataLinkScrolled;
    /// <summary>The dataset entered or left edit or insert state - records the grid row at that time.</summary>
    procedure DataLinkEditingChanged;
    { The cancel button was pressed: puts the record of the cell being typed into edit state - so that the button's
      DataSet.Cancel cancels this cell too }
    procedure EditBeforeGiveUp;

    /// <summary>TDataSource to bind.</summary>
    property DataSource: TDataSource read GetDataSource write SetDataSource;
    /// <summary>Data-aware behavior options.</summary>
    property Options: TDBGridOptions read FOptions write FOptions;
  end;

/// <summary>Width (pixels) of an automatically generated column. As many characters as the field's DisplayWidth, but
/// an unset string width (the field size as is, 255 for SQL text) is reduced to 24 characters - used as is, one
///   column would exceed the screen.</summary>
function AutoColumnWidth(AField: TField): Integer;

implementation

{$REGION 'uses'}
uses
  System.Lang,
  Data.CalcRows,
  Vcl.DataSetBinding,
  Vcl.DbMapping,
  Vcl.Base.Forms,
  Vcl.WinForms,
  System.Log;
{$ENDREGION}

function ValueKindOf(const ANumbers: IDecimalCursor; AField: Integer): TGridValueKind;
begin
  if (AField < 0) or (ANumbers = nil) then
  begin
    Exit(gvkText);
  end;

  Result := if ANumbers.IsDecimalField(AField) then gvkDecimal else if ANumbers.IsRealField(AField) then gvkReal
    else if ANumbers.IsDateField(AField) then gvkDate else gvkText;
end;

{ AKind: ValueKindOf 가 준 것 }
function ReadValueOf(const ANumbers: IDecimalCursor; AKind: TGridValueKind; AField, ARecNo: Integer): TGridCellValue;
begin
  Result := Default(TGridCellValue);
  Result.Kind := AKind;
  if AKind = gvkText then
  begin
    Exit;
  end;

  var LFound := if AKind = gvkDecimal then
    (if ARecNo < 0 then ANumbers.TryGetDecimal(AField, Result.Exact) else ANumbers.TryGetDecimalAt(ARecNo, AField, Result.Exact))
    else (if ARecNo < 0 then ANumbers.TryGetReal(AField, Result.Real) else ANumbers.TryGetRealAt(ARecNo, AField, Result.Real));
  if not LFound then
  begin
    Result.Kind := gvkEmpty;
  end;
end;

function CursorValueKind(const ACursor: IDataCursor; AField: Integer): TGridValueKind;
begin
  var LNumbers: IDecimalCursor;
  Supports(ACursor, IDecimalCursor, LNumbers);
  Result := ValueKindOf(LNumbers, AField);
end;

function CursorCellValue(const ACursor: IDataCursor; AField: Integer; ARecNo: Integer): TGridCellValue;
begin
  var LNumbers: IDecimalCursor;
  Supports(ACursor, IDecimalCursor, LNumbers);
  Result := ReadValueOf(LNumbers, ValueKindOf(LNumbers, AField), AField, ARecNo);
end;

function FieldDisplayFormat(AField: TField): string;
begin
  Result := if AField is TNumericField then TNumericField(AField).DisplayFormat
    else if AField is TDateTimeField then TDateTimeField(AField).DisplayFormat else '';
end;

{$REGION 'TGridBinderDataLink'}

constructor TGridBinderDataLink.Create(ABinder: TGridDataBinder);
begin
  inherited Create;

  FBinder := ABinder;
end;

procedure TGridBinderDataLink.ActiveChanged;
begin
  FBinder.DataLinkActiveChanged;
end;

procedure TGridBinderDataLink.DataSetChanged;
begin
  // 다른 그리드의 그리기가 낸 메아리다 — 내용은 그대로다(IsScanEcho 참조).
  if IsScanEcho(DataSet) then
  begin
    Exit;
  end;

  FBinder.DataLinkChanged;
end;

procedure TGridBinderDataLink.DataSetScrolled(ADistance: Integer);
begin
  FBinder.DataLinkScrolled;
end;

procedure TGridBinderDataLink.EditingChanged;
begin
  FBinder.DataLinkEditingChanged;
end;

procedure TGridBinderDataLink.LayoutChanged;
begin
  FBinder.DataLinkLayoutChanged;
end;

procedure TGridBinderDataLink.UpdateData;
begin
  FBinder.DataLinkUpdateData;
end;

procedure TGridBinderDataLink.RecordChanged(AField: TField);
begin
  FBinder.DataLinkRecordChanged(AField);
end;

{$ENDREGION}

{$REGION 'field mapping'}

// 필드 타입 → 컬럼 타입/에디터 종류. 규칙 자체는 Vcl.DbMapping 이 갖고 있다
// (세로 그리드와 공유 — 한쪽만 고쳐 두 화면이 갈리는 것을 막는다).
procedure MapFieldToColumn(const AField: TField; const AColumn: TGridColumn);
begin
  var LColumnType: TColumnType;
  var LEditorKind: TEditorKind;

  MapFieldToEditor(AField, LColumnType, LEditorKind);

  AColumn.ColumnType := LColumnType;
  AColumn.EditorKind := LEditorKind;
end;

{$ENDREGION}

{$REGION 'TGridDataBinder'}

constructor TGridDataBinder.Create(AGrid: TCustomGrid);
begin
  inherited Create;

  FGrid := AGrid;
  FOptions := [dgEditing, dgConfirmDelete];
  FDataLink := TGridBinderDataLink.Create(Self);
  FCellCache := TDictionary<Int64, string>.Create;
  FValueCache := TDictionary<Int64, TGridCellValue>.Create;
  FAlive := TAsync.NewAliveToken;
  FEditGridRow := -1;
  FStandRow := -1;

  FGrid.DataMode := gdmVirtual;
  FGrid.OnGetCellText := HandleGetCellText;
  FGrid.OnSetCellText := HandleSetCellText;

  { 데이터셋은 바뀔 때마다 통지를 주므로 바닥글 집계를 캐시할 수 있다 — 그릴 때마다 전 레코드를 훑지 않는다.
    값이 바뀔 수 있는 통지는 전부 RefreshGrid 를 거친다. }
  FGrid.FooterCacheInVirtualMode := True;
end;

procedure TGridDataBinder.RefreshGrid;
begin
  ForgetCells;
  FGrid.NotifyDataChanged;
  FGrid.Invalidate;
end;

destructor TGridDataBinder.Destroy;
begin
  { 커서를 먼저 놓는다 — 링크가 사라진 뒤에 커서가 데이터셋을 만지는 일이 없게. }
  FCursor := nil;
  FNumbers := nil;
  FCursorDataSet := nil;

  if Assigned(FAlive) then
  begin
    FAlive.Alive := False;
  end;

  FreeAndNil(FDataLink);
  FreeAndNil(FCellCache);
  FreeAndNil(FValueCache);

  inherited Destroy;
end;

function AutoColumnWidth(AField: TField): Integer;
const
  MAX_AUTO_CHARS = 24;
begin
  var LChars := AField.DisplayWidth;
  if (AField is TStringField) and (LChars = AField.Size) and (LChars > MAX_AUTO_CHARS) then
  begin
    LChars := MAX_AUTO_CHARS;
  end;

  Result := LChars * 8 + 16;
end;

procedure TGridDataBinder.AutoCreateColumns;
begin
  var LDs := FDataLink.DataSet;

  if LDs = nil then
  begin
    Exit;
  end;

  // 사용자가 직접 정의한 컬럼(자동생성 아님)이 있으면 건드리지 않는다.
  if (FGrid.Columns.Count > 0) and (not FAutoColumns) then
  begin
    Exit;
  end;

  // 이전 자동생성분은 비우고 현재 필드로 재생성한다.
  FGrid.Columns.Clear;
  FAutoColumns := True;

  for var I := 0 to LDs.FieldCount - 1 do
  begin
    var LField := LDs.Fields[I];

    if not LField.Visible then
    begin
      Continue;
    end;

    var LCol := FGrid.Columns.AddColumn(LField.DisplayLabel, AutoColumnWidth(LField));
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

function TGridDataBinder.BeginPaintScan(out AWasReading: Boolean): Boolean;
begin
  AWasReading := FReadingCells;

  var LCursor := Cursor;

  if LCursor = nil then
  begin
    Exit(False);
  end;

  { 주의: 스캔은 <b>읽을 것이 생길 때</b> 연다(HandleGetCellText). 그릴 칸이 전부 읽어 둔 것이면 데이터셋을
    건드리지 않는다 — 스캔을 열면 DisableControls/EnableControls 가 같은 데이터 소스의 모든 컨트롤에
    「전부 바뀌었다」를 보내고, 커서가 보이는 행마다 옮겨 다녀 앱의 AfterScroll 이 그만큼 돈다. }
  Inc(FPaintDepth);

  Result := True;
end;

procedure TGridDataBinder.BeforeRowChange;
begin
  // dgCancelOnExit: 빈(미수정) 삽입행에서 다른 행으로 이동하면 자동 취소한다.
  if (dgCancelOnExit in FOptions) and FDataLink.Active and (FDataLink.DataSet <> nil) and
     (FDataLink.DataSet.State = dsInsert) and (not FDataLink.DataSet.Modified) then
  begin
    FDataLink.DataSet.Cancel;
    RefreshRowCount;
  end;
end;

function TGridDataBinder.Cursor: IDataCursor;
begin
  var LDs := FDataLink.DataSet;

  if (LDs = nil) or not FDataLink.Active then
  begin
    Exit(nil);
  end;

  { 같은 DataSource 라도 DataSet 이 갈릴 수 있다 — 어댑터는 생성 시점의 데이터셋을 붙들고
    있으므로 바뀌었으면 새로 만든다. }
  if (FCursor = nil) or (FCursorDataSet <> LDs) then
  begin
    FCursor := TDataSetCursor.Create(LDs);
    Supports(FCursor, IDecimalCursor, FNumbers);
    FCursorDataSet := LDs;
  end;

  Result := FCursor;
end;

procedure TGridDataBinder.DataLinkActiveChanged;
begin
  { 주의: 열리거나 닫히기 전에 편집기를 <b>버리고</b> 닫는다. 닫히는 데이터셋에 값을 쓸 수는
    없고, 다시 열린 데이터셋은 같은 행이라는 보장이 없다. }
  FGrid.CloseEdit(False);

  if FDataLink.Active then
  begin
    AutoCreateColumns;
  end
  else
  begin
    { 닫힌 데이터셋을 붙든 커서를 남겨 두지 않는다. }
    FCursor := nil;
    FNumbers := nil;
    FCursorDataSet := nil;

    if FAutoColumns then
    begin
      FGrid.Columns.Clear;
      FAutoColumns := False;
    end;
  end;

  RefreshRowCount;
  RefreshGrid;
end;

procedure TGridDataBinder.DataLinkChanged;
begin
  if not FReadingCells then
  begin
    ForgetCells;
  end;

  if FUpdatingField or FReadingCells then
  begin
    Exit;
  end;

  RefreshRowCount;
  // First·Last·Locate 는 「스크롤」이 아니라 「전부 바뀌었다」로 온다 — 여기서도 선택을 맞춘다.
  SyncRowToDataSet;
  RefreshGrid;
end;

procedure TGridDataBinder.DataLinkEditingChanged;
begin
  { 편집이 끝나면(Post·Cancel) 값이 달라졌을 수 있고, 삽입이 시작되면 행 번호가 밀린다 — 읽어 둔 것을 버린다.
    편집(수정)이 시작될 때는 버리지 않는다: 편집 중에는 다른 행을 읽을 수 없어, 버리면 그 행 말고는 빈칸이 된다. }
  if not FDataLink.Editing or
     ((FDataLink.DataSet <> nil) and (FDataLink.DataSet.State = dsInsert)) then
  begin
    ForgetCells;
  end;

  if FDataLink.Editing then
  begin
    FEditGridRow := FGrid.Row;
  end
  else
  begin
    FEditGridRow := -1;
    { 취소했다(Post 는 그 앞에서 칸을 확정해 편집기가 없다). 남겨 두면 칸을 떠날 때 취소한 값이 들어간다 }
    if not FUpdatingField and not FReadingCells then
    begin
      FGrid.RecordCancelled;
    end;
  end;
end;

procedure TGridDataBinder.EditBeforeGiveUp;
begin
  var LDs := FDataLink.DataSet;
  if (LDs = nil) or (LDs.State <> dsBrowse) or not FGrid.EditorChanged then
  begin
    Exit;
  end;

  var LRow := FGrid.MapRow(FGrid.Row);
  var LAppends := LRow = LDs.RecordCount;
  if not LAppends and (LRow <> DataSetCurrentRow(LDs)) then
  begin
    Exit;
  end;

  FUpdatingField := True;
  try
    if LAppends then
    begin
      LDs.Append;
    end
    else
    begin
      LDs.Edit;
    end;
  finally
    FUpdatingField := False;
  end;
end;

procedure TGridDataBinder.DataLinkLayoutChanged;
begin
  { 주의: 스캔이 열려 있는 동안 들어오는 통지는 <b>그리드 자신이 만든 것</b>이다 —
    <c>EndScan</c> 의 <c>EnableControls</c> 가 데이터셋 변경 이벤트를 보낸다. 그대로
    <c>Invalidate</c> 하면 페인트가 다음 페인트를 예약해 재도색이 멈추지 않는다. }
  if FReadingCells then
  begin
    Exit;
  end;

  if FDataLink.Active then
  begin
    AutoCreateColumns;
  end;

  RefreshRowCount;
  RefreshGrid;
end;

procedure TGridDataBinder.DataLinkUpdateData;
begin
  { Post 직전이다: 툴바의 저장은 셀을 떠나지 않은 채 온다. 치던 셀을 넣고, 넣을 수 없으면 옛 값을 저장하지 않게 멈춘다. }
  if FUpdatingField or FReadingCells then
  begin
    Exit;
  end;

  var LReason: string;
  if FGrid.InputUnread(LReason) then
  begin
    DatabaseError(LReason);
  end;
end;

procedure TGridDataBinder.DataLinkRecordChanged(AField: TField);
begin
  if not FReadingCells then
  begin
    ForgetCells;
  end;

  if FUpdatingField or FReadingCells then
  begin
    Exit;
  end;

  RefreshGrid;
end;

procedure TGridDataBinder.SyncRowToDataSet;
begin
  { 주의: 선택 행이 데이터셋의 현재 레코드를 따라간다. 따라가지 않으면 네비게이터나 Locate 로 옮긴 뒤에도 강조는
    옛 행에 남고, 그 상태의 Ctrl+Delete 는 강조된 행이 아니라 데이터셋의 현재 레코드를 지운다.
    그리드가 스스로 정렬·필터 중이면 화면 행과 레코드 번호가 달라 맞출 수 없으므로 그대로 둔다. }
  var LDs := FDataLink.DataSet;
  if (LDs <> nil) and LDs.Active and not FSyncingRow and not (LDs.State in [dsEdit, dsInsert]) then
  begin
    var LRecRow := DataSetCurrentRow(LDs);
    if (LRecRow >= 0) and (LRecRow < FGrid.RowCount) and (FGrid.MapRow(LRecRow) = LRecRow) and
       (FGrid.Row <> LRecRow) then
    begin
      FSyncingRow := True;
      try
        FGrid.Row := LRecRow;
      finally
        FSyncingRow := False;
      end;
    end;
  end;
end;

procedure TGridDataBinder.DataLinkScrolled;
begin
  if FUpdatingField or FReadingCells then
  begin
    Exit;
  end;

  { 주의: 커서가 움직였다. 쓰기 자체는 안전하다 — 커밋은 편집 시작 때 고정한 <b>절대 레코드
    번호</b>로 되찾아가므로(DataSetSeekRow) 엉뚱한 레코드에 쓰지 않는다.
    문제는 <b>화면</b>이다. 표시되는 레코드가 밀려도 편집기는 화면 행에 붙어 있어, 사용자
    눈에는 다른 행 위에서 남의 값을 고치는 것처럼 보인다. 그래서 닫는다.
    주의: DataSetChanged/RecordChanged 에서는 닫지 않는다 — 그 둘은 평범한 편집 도중에도
      오므로, 닫아 버리면 글자를 칠 수가 없다. }
  FGrid.CloseEdit(False);

  SyncRowToDataSet;

  // 커서만 움직였고 값은 그대로다 — 집계를 버리지 않는다(행을 옮길 때마다 전 레코드를 다시 훑지 않게).
  FGrid.Invalidate;
end;

procedure TGridDataBinder.EndPaintScan(AWasReading: Boolean);
begin
  if FPaintDepth > 0 then
  begin
    Dec(FPaintDepth);
  end;

  if (FPaintDepth = 0) and FPaintScanOpen then
  begin
    FPaintScanOpen := False;

    var LCursor := Cursor;
    if LCursor <> nil then
    begin
      LCursor.EndScan;
    end;

    FReadingCells := FPaintPrevReading;
  end;

  if FPaintDepth = 0 then
  begin
    QueueFetchIfNearEnd;
  end;
end;

function TGridDataBinder.FetchMoreRows: Boolean;
begin
  { 주의: 나눠 가져오는 데이터셋(FireDAC 의 기본 설정)은 RecordCount 가 「지금까지 가져온 행 수」다. 그것만 믿으면
    그리드는 첫 묶음(50행)에서 끝나고 나머지는 영영 보이지 않는다. 데이터셋 종류에 묶이지 않으려고 이름으로 찾는다 —
    SourceEOF(원본을 다 읽었는가)와 FetchNext(다음 묶음)를 가진 데이터셋이면 그것을 쓴다. }
  Result := False;

  var LDs := FDataLink.DataSet;
  if (LDs = nil) or not LDs.Active or (LDs.State in [dsEdit, dsInsert]) then
  begin
    Exit;
  end;

  if FFetchClass <> LDs.ClassType then
  begin
    FFetchClass := LDs.ClassType;
    FFetchEofProp := nil;
    FFetchNextMethod := nil;

    var LType := FRtti.GetType(LDs.ClassType);
    if LType <> nil then
    begin
      var LProp := LType.GetProperty('SourceEOF');
      var LMethod := LType.GetMethod('FetchNext');
      if (LProp <> nil) and (LMethod <> nil) and (LProp.PropertyType <> nil) and
         (LProp.PropertyType.Handle = TypeInfo(Boolean)) and (Length(LMethod.GetParameters) = 0) then
      begin
        FFetchEofProp := LProp;
        FFetchNextMethod := LMethod;
      end;
    end;
  end;

  if (FFetchEofProp = nil) or FFetchEofProp.GetValue(LDs).AsBoolean then
  begin
    Exit;
  end;

  var LBefore := LDs.RecordCount;
  FFetchNextMethod.Invoke(LDs, []);
  Result := LDs.RecordCount > LBefore;

  if Result then
  begin
    RefreshRowCount;
    RefreshGrid;
  end;
end;

procedure TGridDataBinder.QueueFetchIfNearEnd;
begin
  if FFetchQueued or not FDataLink.Active or (FDataLink.DataSet = nil) then
  begin
    Exit;
  end;

  // 찾아 본 적이 있고 나눠 가져오는 데이터셋이 아니면 할 일이 없다 — 그릴 때마다 드는 값은 이 비교 하나다.
  if (FFetchClass = FDataLink.DataSet.ClassType) and (FFetchEofProp = nil) then
  begin
    Exit;
  end;

  // 화면의 마지막 줄이 가져온 행의 끝(한 화면 앞)까지 왔는가.
  var LLastShown := FGrid.TopRow + 2 * FGrid.VisibleRowCount;
  if LLastShown < FDataLink.DataSet.RecordCount then
  begin
    Exit;
  end;

  { 주의: 지금은 그리는 중이다 — 여기서 행 수를 바꾸면 그리던 프레임 안에서 배치가 달라진다. 메시지 루프로 미룬다. }
  FFetchQueued := True;
  TAsync.PostAlive(FAlive,
    procedure
    begin
      FFetchQueued := False;
      FetchMoreRows;
    end);
end;

function TGridDataBinder.FieldIndexOfColumn(ACol: Integer): Integer;
begin
  Result := -1;

  if (ACol < 0) or (ACol >= FGrid.Columns.Count) then
  begin
    Exit;
  end;

  var LDataField := FGrid.Columns.Items[ACol].DataField;

  if LDataField = '' then
  begin
    Exit;
  end;

  var LCursor := Cursor;

  if LCursor = nil then
  begin
    Exit;
  end;

  var LFields := FDataLink.DataSet.Fields;
  if (ACol < Length(FFieldHints)) and (FFieldHints[ACol] < LFields.Count) and
    SameText(LFields[FFieldHints[ACol]].FieldName, LDataField) then
  begin
    Exit(FFieldHints[ACol]);
  end;

  Result := LCursor.IndexOfField(LDataField);
  if Result >= 0 then
  begin
    if ACol >= Length(FFieldHints) then
    begin
      SetLength(FFieldHints, FGrid.Columns.Count);
    end;

    FFieldHints[ACol] := Result;
  end;
end;

function TGridDataBinder.GetDataSource: TDataSource;
begin
  Result := FDataLink.DataSource;
end;

procedure TGridDataBinder.HandleGetCellText(ASender: TObject; ACol, ARow: Integer;
  var AText: string);
begin
  AText := '';

  var LCursor := Cursor;

  if LCursor = nil then
  begin
    Exit;
  end;

  var LFieldIndex := FieldIndexOfColumn(ACol);

  if LFieldIndex < 0 then
  begin
    Exit;
  end;

  if FStandRow >= 0 then
  begin
    if ARow = FStandRow then
    begin
      AText := LCursor.GetAsString(LFieldIndex);
      Exit;
    end;

    { 서 있는 채로 읽으면 스캔이 그 행을 현재 레코드로 알고 거기로 되돌아온다 }
    var LStandRow := FStandRow;
    StepBack;
    try
      HandleGetCellText(ASender, ACol, ARow, AText);
    finally
      StandOnRow(LStandRow);
    end;
    Exit;
  end;

  { 주의: 편집·삽입 중인 <b>현재</b> 레코드는 이동 없이 라이브 값에서 읽는다. 사용자가 친 값은
    아직 확정되지 않아 임의 행 접근으로는 보이지 않는다. 삽입 중인 레코드는 레코드 수 밖(맨 아래 새 행)일 수
    있어 범위 검사보다 먼저 본다. }
  var LEditing := LCursor.State in [dstEdit, dstInsert];
  if LEditing and (ARow >= 0) and (LCursor.RecNo = ARow) then
  begin
    AText := LCursor.GetAsString(LFieldIndex);

    Exit;
  end;

  { ARow = RecordCount 는 하단 append 행이다 — 아직 값이 없으므로 범위 밖으로 본다. }
  if (ARow < 0) or (ARow >= LCursor.RecordCount) then
  begin
    Exit;
  end;

  { 읽어 둔 칸이면 데이터셋을 건드리지 않는다. 값이 바뀔 수 있는 통지는 전부 RefreshGrid 를 거쳐 이것을 비운다. }
  var LKey := (Int64(ARow) shl 16) or Int64(LFieldIndex and $FFFF);
  if FCellCache.TryGetValue(LKey, AText) then
  begin
    Exit;
  end;

  // 그리는 중의 첫 읽기 — 여기서 스캔을 연다(BeginPaintScan 의 주의 참조).
  OpenPaintScan(LCursor);

  { 페인트 중이면 바깥 스캔이 이미 열려 있어 여기 호출은 카운트만 올린다. 페인트 밖
    (에디터 시작·UIA 조회 등)에서 들어온 경우에만 실제로 열고 닫힌다.
    주의: 위험한 이동(편집 중 다른 행)은 어댑터가 거부하므로 여기서 상태를 다시 보지 않는다. }
  LCursor.BeginScan;
  try
    AText := LCursor.GetAsStringAt(ARow, LFieldIndex);
  finally
    LCursor.EndScan;
  end;

  { 주의: 편집·삽입 중에는 다른 행으로 옮기지 못해 빈 글자가 온다 — 그것은 기억하지 않는다. }
  if not LEditing then
  begin
    if FCellCache.Count >= 50000 then
    begin
      FCellCache.Clear;
    end;

    FCellCache.AddOrSetValue(LKey, AText);
  end;
end;

procedure TGridDataBinder.OpenPaintScan(const ACursor: IDataCursor);
begin
  if (FPaintDepth > 0) and not FPaintScanOpen then
  begin
    FPaintPrevReading := FReadingCells;
    FReadingCells := True;
    FPaintScanOpen := True;
    ACursor.BeginScan;
  end;
end;

function TGridDataBinder.IsEditedRow(const ACursor: IDataCursor; ARow: Integer): Boolean;
begin
  Result := (ARow >= 0) and (ACursor.State in [dstEdit, dstInsert]) and (ACursor.RecNo = ARow);
end;

function TGridDataBinder.CanStandOnRow(ARow: Integer): Boolean;
begin
  var LCursor := Cursor;
  Result := (LCursor <> nil) and (ARow >= 0) and (IsEditedRow(LCursor, ARow) or (ARow < LCursor.RecordCount) and
    ((FDataLink.DataSet is TCalcRowsDataSet) or not (LCursor.State in [dstEdit, dstInsert])));
end;

function TGridDataBinder.StandOnRow(ARow: Integer): Boolean;
begin
  StepBack;
  Result := CanStandOnRow(ARow);
  if not Result then
  begin
    Exit;
  end;

  var LCursor := Cursor;
  if IsEditedRow(LCursor, ARow) then
  begin
    FStandHow := shLive;
  end
  else
  if FDataLink.DataSet is TCalcRowsDataSet then
  begin
    FStandHow := shLooked;
    if not TCalcRowsDataSet(FDataLink.DataSet).LookAt(ARow + 1) then
    begin
      Exit(False);
    end;
  end
  else
  begin
    FStandHow := shMoved;
    OpenPaintScan(LCursor);
    LCursor.BeginScan;
    LCursor.MoveTo(ARow);
    if LCursor.RecNo <> ARow then
    begin
      LCursor.EndScan;
      Exit(False);
    end;
  end;

  FStandRow := ARow;
end;

procedure TGridDataBinder.StepBack;
begin
  if FStandRow < 0 then
  begin
    Exit;
  end;

  FStandRow := -1;
  case FStandHow of
    shLooked:
      if FDataLink.DataSet is TCalcRowsDataSet then
      begin
        TCalcRowsDataSet(FDataLink.DataSet).LookBack;
      end;
    shMoved:
      if FCursor <> nil then
      begin
        FCursor.EndScan;
      end;
  end;
end;

procedure TGridDataBinder.AddLimits(ACol: Integer; var AContext: TInplaceEditContext);
begin
  var LField := FieldIndexOfColumn(ACol);
  if LField >= 0 then
  begin
    AddFieldLimits(FDataLink.DataSet.Fields[LField], AContext);
  end;
end;

function TGridDataBinder.RowWriteError(ARow: Integer): string;
begin
  { 맨 아래 새 행은 데이터셋이 앞의 레코드를 저장하고 연다 }
  var LCursor := Cursor;
  Result := if (LCursor <> nil) and (LCursor.State in [dstEdit, dstInsert]) and (LCursor.RecNo <> ARow) and
    (ARow < LCursor.RecordCount) then
    SLangDef('grid.edit.otherrow', '한 번에 한 행만 편집할 수 있습니다. 앞의 행을 저장한 뒤 넣으십시오.') else '';
end;

function TGridDataBinder.IsAppendRow(ARow: Integer): Boolean;
begin
  var LCursor := Cursor;
  Result := (LCursor <> nil) and (ARow >= LCursor.RecordCount);
end;

function TGridDataBinder.IsRealColumn(ACol: Integer): Boolean;
begin
  var LNumbers: IDecimalCursor;
  Result := Supports(Cursor, IDecimalCursor, LNumbers) and LNumbers.IsRealField(FieldIndexOfColumn(ACol));
end;

function TGridDataBinder.GivesCellText: Boolean;
begin
  var LGetText: TGetCellTextEvent := HandleGetCellText;
  Result := (TMethod(FGrid.OnGetCellText).Code = TMethod(LGetText).Code) and
    (TMethod(FGrid.OnGetCellText).Data = Pointer(Self));
end;

function TGridDataBinder.ColumnValueKind(ACol: Integer): TGridValueKind;
begin
  Result := gvkText;
  if not GivesCellText then
  begin
    Exit;
  end;

  var LField := FieldIndexOfColumn(ACol);
  { 상태 번호를 이름으로 보이는 필드처럼 앱이 글을 정하면 정렬, 필터, 복사도 그 글로 한다 }
  if (LField >= 0) and (Cursor <> nil) and not Assigned(FDataLink.DataSet.Fields[LField].OnGetText) then
  begin
    Result := ValueKindOf(FNumbers, LField);
  end;
end;

function TGridDataBinder.ShownFormat(ACol: Integer): string;
begin
  Result := '';
  if not GivesCellText or (Cursor = nil) then
  begin
    Exit;
  end;

  var LField := FieldIndexOfColumn(ACol);
  if LField >= 0 then
  begin
    Result := FieldDisplayFormat(FDataLink.DataSet.Fields[LField]);
  end;
end;

function TGridDataBinder.ReadValue(ACol, ARow: Integer; out AValue: TGridCellValue): Boolean;
begin
  AValue := Default(TGridCellValue);
  var LCursor := Cursor;
  var LField := FieldIndexOfColumn(ACol);
  var LKind := if (LCursor <> nil) and GivesCellText then ValueKindOf(FNumbers, LField) else gvkText;
  Result := LKind <> gvkText;
  if not Result then
  begin
    Exit;
  end;

  if FStandRow >= 0 then
  begin
    if ARow = FStandRow then
    begin
      AValue := ReadValueOf(FNumbers, LKind, LField, -1);
      Exit;
    end;

    var LStandRow := FStandRow;
    StepBack;
    try
      Result := ReadValue(ACol, ARow, AValue);
    finally
      StandOnRow(LStandRow);
    end;
    Exit;
  end;

  { 편집 중인 행은 이동 없이 읽고, 그동안 다른 행은 읽을 수 없다 — HandleGetCellText 와 같다 }
  var LEditing := LCursor.State in [dstEdit, dstInsert];
  if LEditing and (ARow >= 0) and (LCursor.RecNo = ARow) then
  begin
    AValue := ReadValueOf(FNumbers, LKind, LField, -1);
    Exit;
  end;

  AValue.Kind := gvkEmpty;
  if (ARow < 0) or (ARow >= LCursor.RecordCount) then
  begin
    Exit;
  end;

  var LKey := (Int64(ARow) shl 16) or Int64(LField and $FFFF);
  if FValueCache.TryGetValue(LKey, AValue) then
  begin
    Exit;
  end;

  OpenPaintScan(LCursor);
  LCursor.BeginScan;
  try
    AValue := ReadValueOf(FNumbers, LKind, LField, ARow);
  finally
    LCursor.EndScan;
  end;

  if not LEditing then
  begin
    if FValueCache.Count >= 50000 then
    begin
      FValueCache.Clear;
    end;

    FValueCache.AddOrSetValue(LKey, AValue);
  end;
end;

procedure TGridDataBinder.ForgetCells;
begin
  FCellCache.Clear;
  FValueCache.Clear;
end;

function TGridDataBinder.HandleKeyDown(var AKey: Word; AShift: TShiftState): Boolean;
begin
  Result := False;

  if not FDataLink.Active then
  begin
    Exit;
  end;

  if (AKey = VK_ESCAPE) and (FDataLink.DataSet <> nil) and
     (FDataLink.DataSet.State in [dsEdit, dsInsert]) then
  begin
    AKey := 0;
    FDataLink.DataSet.Cancel;
    RefreshRowCount;
    RefreshGrid;

    Exit(True);
  end;

  if (AKey = VK_INSERT) and (AShift = []) then
  begin
    AKey := 0;

    var LDs := FDataLink.DataSet;

    // 읽기 전용 데이터셋에서는 Insert 가 예외를 낸다 — 키를 조용히 넘긴다.
    if (LDs <> nil) and LDs.CanModify and (not (goReadOnly in FGrid.Options)) and (dgEditing in FOptions) then
    begin
      LDs.Insert;
      RefreshRowCount;
      RefreshGrid;
    end;

    Exit(True);
  end;

  if (AKey = VK_DELETE) and (ssCtrl in AShift) then
  begin
    AKey := 0;

    var LDs := FDataLink.DataSet;

    if (LDs = nil) or (LDs.RecordCount = 0) then
    begin
      Exit(True);
    end;

    if (goReadOnly in FGrid.Options) or (not (dgEditing in FOptions)) then
    begin
      Exit(True);
    end;

    if dgConfirmDelete in FOptions then
    begin
      if Vcl.Base.Forms.Application.MessageBox(PChar(SLang('grid.delete.confirm')),
           PChar(SLang('grid.delete.title')),
           MB_YESNO or MB_ICONQUESTION) <> IDYES then
      begin
        Exit(True);
      end;
    end;

    LDs.Delete;
    RefreshRowCount;
    RefreshGrid;

    Exit(True);
  end;
end;

procedure TGridDataBinder.HandleSetCellText(ASender: TObject; ACol, ARow: Integer;
  const AText: string);
begin
  var LCursor := Cursor;

  if LCursor = nil then
  begin
    Exit;
  end;

  if (goReadOnly in FGrid.Options) or (not (dgEditing in FOptions)) then
  begin
    Exit;
  end;

  if (ACol < 0) or (ACol >= FGrid.Columns.Count) then
  begin
    Exit;
  end;

  var LCol := FGrid.Columns.Items[ACol];

  if LCol.ReadOnly or (LCol.DataField = '') then
  begin
    Exit;
  end;

  var LFieldIndex := LCursor.IndexOfField(LCol.DataField);

  if LFieldIndex < 0 then
  begin
    Exit;
  end;

  var LRecordCount := LCursor.RecordCount;

  if (ARow < 0) or (ARow > LRecordCount) then  // RecordCount == append 행 허용
  begin
    Exit;
  end;

  { 주의: 삽입 여부는 그리드가 판단한다 — 레코드 <b>생성</b>은 계약에 없고(소스마다 의미가
    다르다), 커서는 능력만 알려 준다. }
  var LNeedsAppend := (ARow = LRecordCount) and (LCursor.State <> dstInsert);

  // append 행에서 아직 insert 시작 전인데 빈 텍스트가 커밋된 경우 → 빈 레코드 생성 방지
  if LNeedsAppend and (AText = '') then
  begin
    Exit;
  end;

  if LNeedsAppend and not (dcInsert in LCursor.Capabilities) then
  begin
    Exit;
  end;

  // 커밋 중 DataLink 재진입(DataSetChanged/RecordChanged 등)으로 인한 재도색을
  // 억제하기 위한 가드. 에디터 창이 아직 보이는 상태에서 그리드가 다시 그려지면
  // 화면이 뭉개지므로, 값 반영이 끝날 때까지 하나로 묶어 처리한다.
  ForgetCells;
  FUpdatingField := True;
  try
    try
      if LNeedsAppend then
      begin
        FDataLink.DataSet.Append;  // 하단 append 행 최초 입력 → 신규 레코드 시작
      end;

      { 주의: 셀마다 새 바인딩을 만든다. 하나를 캐시해 대상만 갈아 끼우면 들고 있던 참조가
        조용히 다른 셀을 가리킨다. 쓰기는 사용자가 셀을 확정할 때 한 번이라 부담이 없다. }
      var LBinding := LCursor.BindFieldAt(ARow, LFieldIndex);

      if not LBinding.BeginEdit then
      begin
        { 계산·조회 필드나 읽기전용 소스 — 조용히 삼키면 "입력이 사라지는" 것으로 보인다. }
        TLog.Instance.Warn(Format('셀을 편집할 수 없어 입력을 버렸다: %s (행 %d)',
          [LCol.DataField, ARow]), 'DBGRID');

        Exit;
      end;

      AssignBindingFromText(LBinding, LCol.ColumnType, AText, FormatSettings);

      { 값은 이미 레코드에 들어갔다. 여기서 Post 하지 않는 것이 요점 — 컬럼을 옮길 때마다
        확정되면 여러 컬럼을 채우는 삽입 행이 첫 입력만으로 나간다(확정은 행 이탈 시점). }
      LBinding.CommitRecord;
    except
      on E: Exception do
      begin
        TLog.Instance.Error(Format('셀 편집 반영 실패: %s = "%s" (%s: %s)',
          [LCol.DataField, AText, E.ClassName, E.Message]), 'DBGRID');

        raise;
      end;
    end;
  finally
    FUpdatingField := False;
  end;

  // 신규 레코드(append)가 아니면 RowCount 변동이 없으므로 RefreshRowCount(전체
  // 재배치+재도색)를 생략한다. 스핀 버튼 연타 시 매 클릭마다 발생하던 화면 흐트러짐 방지.
  if LNeedsAppend then
  begin
    RefreshRowCount;
  end;
end;

function TGridDataBinder.IsFieldWritable(ACol: Integer): Boolean;
begin
  Result := True;
  var Data := FDataLink.DataSet;
  if (Data = nil) or not FDataLink.Active or (ACol < 0) or (ACol >= FGrid.Columns.Count) then
    Exit;
  var Field := Data.FindField(FGrid.Columns.Items[ACol].DataField);
  Result := (Field = nil) or (not Field.ReadOnly and (Field.FieldKind = fkData) and Data.CanModify);
end;

function TGridDataBinder.IsCellEditable(ARow, ACol: Integer): Boolean;
begin
  Result := False;

  if not (dgEditing in FOptions) then
  begin
    Exit;
  end;

  var LDs := FDataLink.DataSet;

  if (LDs = nil) or (not FDataLink.Active) then
  begin
    Exit;
  end;

  if (ACol < 0) or (ACol >= FGrid.Columns.Count) then
  begin
    Exit;
  end;

  var LColumn := FGrid.Columns.Items[ACol];

  if LColumn.DataField = '' then
  begin
    Exit;
  end;

  // 계산/조회 필드나 읽기전용 필드는 UIA 로도 쓸 수 없다(HandleSetCellText 의 BeginEdit 이 거부한다).
  var LField := LDs.FindField(LColumn.DataField);

  if (LField = nil) or LField.ReadOnly or (LField.FieldKind <> fkData) then
  begin
    Exit;
  end;

  Result := True;
end;

procedure TGridDataBinder.Notification(AComponent: TComponent; AOperation: TOperation);
begin
  if (AOperation = opRemove) and (FDataLink <> nil) and (AComponent = DataSource) then
  begin
    DataSource := nil;
  end;
end;

procedure TGridDataBinder.RefreshRowCount;
begin
  if FDataLink.Active and (FDataLink.DataSet <> nil) then
  begin
    if (dgEditing in FOptions) and (not (goReadOnly in FGrid.Options)) then
    begin
      FGrid.RowCount := FDataLink.DataSet.RecordCount + 1;
    end
    else
    begin
      FGrid.RowCount := FDataLink.DataSet.RecordCount;
    end;
  end
  else
  begin
    FGrid.RowCount := 0;
  end;
end;

procedure TGridDataBinder.SetDataSource(AValue: TDataSource);
begin
  { 소스가 갈리면 커서를 먼저 놓는다 — 어댑터가 옛 데이터셋을 붙들고 있게 두지 않는다.
    다음 접근에서 새 데이터셋으로 다시 만들어진다. }
  FCursor := nil;
  FNumbers := nil;
  FCursorDataSet := nil;

  FDataLink.DataSource := AValue;

  if AValue <> nil then
  begin
    AValue.FreeNotification(FGrid);
  end;

  RefreshRowCount;
end;

procedure TGridDataBinder.SyncDataSetToRow;
begin
  if FSyncingRow or FReadingCells then
  begin
    Exit;
  end;

  var LDs := FDataLink.DataSet;

  if (LDs = nil) or not LDs.Active or LDs.IsEmpty then
  begin
    Exit;
  end;

  if LDs.State in [dsEdit, dsInsert] then
  begin
    { 같은 행 안에서는 옮기지 않는다 — 커서 이동이 CheckBrowseMode 로 조기 Post 를 부른다
      (셀 읽기 경로가 같은 이유로 이동을 피하는 것과 같은 사정). }
    if (FEditGridRow < 0) or (FGrid.Row = FEditGridRow) then
    begin
      Exit;
    end;

    { 주의: 편집하던 행을 <b>떠났다</b> — 여기서 확정한다. 확정하지 않으면 데이터셋이 그 레코드에서 편집 상태로 남아,
      다른 행의 입력은 전부 버려지고(편집 중에는 커서를 옮기지 못한다) 그 행 말고는 빈칸으로 그려진다.
      고친 것이 있으면 Post, 없으면 Cancel(빈 삽입 행을 남기지 않는다).
      Post 가 거부되면(검증 실패 등) 선택을 편집하던 행으로 되돌리고 예외를 올린다 — 사용자가 고치고 다시 떠나게. }
    var LBackTo := FEditGridRow;
    try
      { 확정하는 동안 데이터셋이 내는 통지가 선택을 현재 레코드로 되돌려 놓지 않게 한다(SyncRowToDataSet) —
        선택은 사용자가 방금 고른 행이어야 한다. }
      FSyncingRow := True;
      try
        if LDs.Modified then
        begin
          LDs.Post;
        end
        else
        begin
          LDs.Cancel;
        end;
      finally
        FSyncingRow := False;
      end;
    except
      FSyncingRow := True;
      try
        FGrid.Row := LBackTo;
      finally
        FSyncingRow := False;
      end;

      raise;
    end;

    RefreshRowCount;
    if LDs.IsEmpty then
    begin
      Exit;
    end;
  end;

  { 주의: 선택은 <b>화면 행</b>이고 레코드는 <b>데이터 행</b>이다. 그리드가 정렬·필터 중이면 둘이 다르다. }
  var LDataRow := FGrid.MapRow(FGrid.Row);
  if LDataRow < 0 then
  begin
    Exit;
  end;

  var LTarget := LDataRow + 1;

  if (LTarget < 1) or (LTarget > LDs.RecordCount) then
  begin
    Exit;
  end;

  if LDs.RecNo = LTarget then
  begin
    Exit;
  end;

  try
    FSyncingRow := True;
    try
      LDs.RecNo := LTarget;
    finally
      FSyncingRow := False;
    end;
  except
    // 데이터셋이 옮기기를 막았다 — 선택도 있던 줄로 되돌린다(그리드가 정렬 중이면 줄과 레코드의 차례가 다르다)
    var LRecordRow := DataSetCurrentRow(LDs);
    FSyncingRow := True;
    try
      for var I := 0 to FGrid.RowCount - 1 do
      begin
        if FGrid.MapRow(I) = LRecordRow then
        begin
          FGrid.Row := I;
          Break;
        end;
      end;
    finally
      FSyncingRow := False;
    end;

    raise;
  end;
end;

{$ENDREGION}

end.
