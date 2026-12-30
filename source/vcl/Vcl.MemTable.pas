/// <summary>
///   Memory table (in place of FireDAC's TFDMemTable): keeps field definitions (FieldDefs) and rows (Rows) as text in
///   the form file. Data entered at design time is saved as is, and on open (Active) it is filled with those rows.
/// </summary>
/// <remarks>
///   Rows are CSV, one record per line, in field definition order (<c>"김, 철수",30</c>). An empty cell is Null. The
///   base is the platform's memory dataset (Data.MemoryDataSet, the same engine as TQuery). Text is used instead of a
///   binary stream because form files are text (diffing; AI reads and edits them). Keep field definitions in
///   FieldDefs; on open they become the dataset schema.
///   To write the current data back to Rows, use <see cref="TMemTable.StoreRows"/>.
/// </remarks>
unit Vcl.MemTable;

interface

{$REGION 'uses'}
uses
  System.Classes,
  System.SysUtils,
  Data.DB,
  Data.MemoryDataSet;
{$ENDREGION}

type
  /// <summary>Memory table that keeps field definitions and rows as text in the form file.</summary>
  TMemTable = class(TCustomMemoryDataSet)
  private
    FRows: TStrings;
    FFilling: Boolean;
    FMaking: Boolean;
    procedure SetRows(AValue: TStrings);
    procedure RowsChanged(ASender: TObject);
    procedure FillFromRows;
    { the schema FieldDefs give (definitions of no usable type left out), and whether it is the one there }
    function SchemaOfFieldDefs: TArray<TMemoryFieldDef>;
    function SchemaIsCurrent(const ADefs: TArray<TMemoryFieldDef>): Boolean;
    { makes the table with these fields; the index the form file or the program chose stays }
    procedure MakeTable(const ADefs: TArray<TMemoryFieldDef>);
    function GetReadOnly: Boolean;
    procedure SetReadOnly(AValue: Boolean);
  protected
    { closed, the fields may still change: an index is looked up when the table opens }
    function CanResolveIndex: Boolean; override;
    procedure DoAfterOpen; override;
    { FieldDefs are the definitions (the form file's, the field definitions editor's, code's): never rebuilt from
      the schema while they have any; the table opens on them, made again when they changed (Delphi's and FPC's
      memory tables: Active makes the table from the definitions) }
    procedure InternalInitFieldDefs; override;
    { rows came with fields of their own (a file, Data, another table's cursor): FieldDefs follow, or opening would
      make an empty table from the old ones }
    procedure SchemaChanged; override;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
    /// <summary>Creates the table from FieldDefs (empty rows). If the definitions changed on open it is recreated
/// automatically, so calling it is not necessary.</summary>
    procedure CreateTable;
    /// <summary>Creates an empty table and opens it (Delphi's name). If FieldDefs is empty, creates from the fields
/// (TField) placed on the form.</summary>
    procedure CreateDataSet;
    /// <summary>Empties all rows (Delphi's name). Same as <see cref="EmptyTable"/>.</summary>
    procedure EmptyDataSet;
    /// <summary>Empties all rows, including rows hidden by a filter, range or master link. Stays open, and fields,
/// indexes, sort and filter are unchanged.</summary>
    /// <remarks>Also empties the change log: deleted rows do not remain as changes and cannot be reverted. To revert or
    ///   record them as deletions, call <c>Delete</c> per row. Auto-increment numbers continue. <see cref="Rows"/>
    ///   remains, so closing and reopening while empty fills it again.</remarks>
    procedure EmptyTable;
    /// <summary>Closes and removes the table: rows and field structure. A row being edited is discarded.</summary>
    /// <remarks>
    ///   Warning: the definitions remain. From FieldDefs, index definitions and <see cref="Rows"/>, reopening creates
    ///   it with those definitions and fills it from Rows. To redefine fields, call <c>FieldDefs.Clear</c> first:
    ///   adding the same name as a remaining definition raises <c>EDatabaseError</c>. Auto-increment numbers start
    ///   over.
    ///   <code>
    ///   Table.DeleteTable;
    ///   Table.FieldDefs.Clear;
    ///   Table.FieldDefs.Add('Id', ftInteger);
    ///   Table.CreateTable;
    ///   Table.Open;
    ///   </code>
    /// </remarks>
    procedure DeleteTable;
    /// <summary>Writes the current data back to Rows (CSV lines in field definition order).</summary>
    procedure StoreRows;
    /// <summary>
    ///   Saves changed rows to the table of <see cref="TCustomMemoryDataSet.UpdateDataSet"/> in one transaction. If
    ///   even one cannot be saved, everything is rolled back and an exception is raised.
    /// </summary>
    /// <returns>Always 0.</returns>
    /// <remarks>
    ///   On failure all changes remain, so you can fix them and call again. Rows someone else changed first are
    ///   detected according to <see cref="TCustomMemoryDataSet.UpdateMode"/>.
    /// </remarks>
    function ApplyUpdates: Integer; overload;
    /// <summary>Saves changed rows in one transaction, skipping up to a given number of rows that cannot be
/// saved.</summary>
    /// <param name="AMaxErrors">
    ///   Same as Delphi's MaxErrors. -1 saves all rows that can be saved without limit. 0 or more rolls everything back
    ///   when errors exceed that number.
    /// </param>
    /// <returns>Number of rows that could not be saved. 0 means all were saved.</returns>
    /// <remarks>
    ///   Only saved rows leave the change log; unsaved rows remain as changes. The reasons come through
    ///   <c>OnReconcileError</c> of UpdateDataSet.
    ///   Warning: ApplyUpdates(-1) of TQuery and TTable means something different: on the first error it rolls
    ///   everything back and raises an exception.
    /// </remarks>
    function ApplyUpdates(AMaxErrors: Integer): Integer; overload;
  published
    /// <summary>Rows: CSV, one record per line, in field definition order. Changing it while open refills the
/// data.</summary>
    property Rows: TStrings read FRows write SetRows;
    { what the form file and the inspector had on it before (FPC's TMemDataset published them) }
    property Active;
    /// <summary>Conditions a record must satisfy. Checked at Post.</summary>
    property Constraints;
    property FieldDefs;
    /// <summary>Named index. Selected with IndexName.</summary>
    property IndexDefs;
    /// <summary>Fields to sort by (semicolon separated). <c>DESC</c> (descending) and <c>CIS</c> (case-insensitive) may
/// follow a field.</summary>
    property IndexFieldNames;
    property IndexName;
    property Filter;
    property FilterOptions default [];
    property Filtered;
    property MasterSource;
    property MasterFields;
    property DetailFields;
    property Aggregates;
    property AggregatesActive default False;
    property AutoCalcFields default True;
    /// <summary>If True, cannot be changed from the screen or with Edit, Insert or Delete. AppendRow and the LoadFrom
/// family work.</summary>
    property ReadOnly: Boolean read GetReadOnly write SetReadOnly default False;
    property UpdateDataSet;
    property UpdateMode default upWhereChanged;
    property BeforeOpen;
    property AfterOpen;
    property BeforeClose;
    property AfterClose;
    property BeforeInsert;
    property AfterInsert;
    property BeforeEdit;
    property AfterEdit;
    property BeforePost;
    property AfterPost;
    property BeforeCancel;
    property AfterCancel;
    property BeforeDelete;
    property AfterDelete;
    property BeforeRefresh;
    property AfterRefresh;
    property BeforeScroll;
    property AfterScroll;
    property OnDeleteError;
    property OnEditError;
    property OnNewRecord;
    property OnPostError;
    property OnFilterRecord;
    property OnCalcFields;
  end;

implementation

{$REGION 'uses'}
uses
  System.Csv;
{$ENDREGION}

constructor TMemTable.Create(AOwner: TComponent);
begin
  inherited;
  var List := TStringList.Create;
  List.OnChange := RowsChanged;
  FRows := List;
end;

destructor TMemTable.Destroy;
begin
  inherited;
  FRows.Free;
end;

procedure TMemTable.SetRows(AValue: TStrings);
begin
  FRows.Assign(AValue);
end;

procedure TMemTable.RowsChanged(ASender: TObject);
begin
  { 열린 채 고쳤으면(인스펙터의 문자열 편집기) 데이터를 다시 채운다. 읽는 중(csLoading)에는 열 때 채운다. }
  if FFilling or (csLoading in ComponentState) or not Active then
  begin
    Exit;
  end;
  EmptyTable;
  FillFromRows;
  First;
end;

procedure TMemTable.DoAfterOpen;
begin
  { 처음 열 때 비어 있으면 Rows 로 채운다(폼 파일에서 읽은 행). 이미 데이터가 있으면(코드로 넣은 것) 그대로. }
  if OwnsData and (StoredRowCount = 0) and (FRows.Count > 0) then
  begin
    FillFromRows;
    First;
  end;
  inherited;
end;

function TMemTable.SchemaOfFieldDefs: TArray<TMemoryFieldDef>;
begin
  Result := nil;
  for var I := 0 to FieldDefs.Count - 1 do
  begin
    var Def := FieldDefs[I];
    if (Def.Name = '') or not (Def.DataType in [ftString, ftWideString, ftFixedChar, ftFixedWideChar, ftMemo,
      ftWideMemo, ftSmallint, ftInteger, ftWord, ftLargeint, ftLongWord, ftShortint, ftByte, ftBoolean, ftFloat,
      ftSingle, ftExtended, ftCurrency, ftBCD, ftFMTBcd, ftDate, ftTime, ftDateTime, ftTimeStamp, ftBlob,
      ftGraphic, ftBytes, ftVarBytes, ftGuid, ftAutoInc]) then
      Continue;
    var DataType := Def.DataType;
    var Size := Def.Size;
    NormalizeFieldDefType(DataType, Size);
    { a string of no length: Delphi's default for a string field }
    if (DataType in [ftWideString, ftFixedWideChar]) and (Size <= 0) then
      Size := 20;
    var Made := TMemoryFieldDef.Make(Def.Name, DataType, Size);
    Made.Description := Def.Description;
    Result := Result + [Made];
  end;
end;

function TMemTable.SchemaIsCurrent(const ADefs: TArray<TMemoryFieldDef>): Boolean;
begin
  var Current := SchemaDefs;
  if Length(Current) <> Length(ADefs) then
    Exit(False);
  for var I := 0 to High(ADefs) do
  begin
    var DataType := Current[I].DataType;
    var Size := Current[I].Size;
    NormalizeFieldDefType(DataType, Size);
    if not SameText(Current[I].Name, ADefs[I].Name) or (DataType <> ADefs[I].DataType) or (Size <> ADefs[I].Size) then
      Exit(False);
  end;
  Result := True;
end;

procedure TMemTable.MakeTable(const ADefs: TArray<TMemoryFieldDef>);
begin
  var KeptIndex := IndexName;
  var KeptFields := IndexFieldNames;
  FMaking := True;
  try
    SetSchema(ADefs);
  finally
    FMaking := False;
  end;

  if KeptIndex <> '' then
    IndexName := KeptIndex
  else
    IndexFieldNames := KeptFields;
end;

procedure TMemTable.CreateTable;
begin
  MakeTable(SchemaOfFieldDefs);
end;

function TMemTable.CanResolveIndex: Boolean;
begin
  Result := Active and inherited;
end;

function TMemTable.GetReadOnly: Boolean;
begin
  Result := not CanModify;
end;

procedure TMemTable.SetReadOnly(AValue: Boolean);
begin
  if AValue = ReadOnly then
  begin
    Exit;
  end;

  if AValue and Active then
  begin
    CheckBrowseMode;
  end;

  CanModify := not AValue;
end;

procedure TMemTable.EmptyTable;
begin
  InternalEmptyTable;
end;

procedure TMemTable.DeleteTable;
begin
  var KeptIndex := IndexName;
  var KeptFields := IndexFieldNames;
  InternalDeleteTable;
  if KeptIndex <> '' then
    IndexName := KeptIndex
  else
    IndexFieldNames := KeptFields;
end;

procedure TMemTable.InternalInitFieldDefs;
begin
  { FieldDefs first: the schema follows them (the same definitions keep the rows, changed ones make the table
    again); then FieldDefs are the schema's, the field types the table keeps (a string is a wide string) }
  if FieldDefs.Count > 0 then
  begin
    var Defs := SchemaOfFieldDefs;
    if not SchemaIsCurrent(Defs) then
      MakeTable(Defs);
  end
  else if Length(SchemaDefs) = 0 then
    { no definitions: the fields on the form say what the table is }
    MakeTable(SchemaOfFields);
  inherited;
end;

procedure TMemTable.SchemaChanged;
begin
  if not FMaking then
  begin
    inherited InternalInitFieldDefs;
  end;
end;

procedure TMemTable.CreateDataSet;
begin
  CheckInactive;
  if FieldDefs.Count > 0 then
    CreateTable
  else
    MakeTable(SchemaOfFields);
  Open;
end;

procedure TMemTable.EmptyDataSet;
begin
  InternalEmptyTable;
end;

procedure TMemTable.FillFromRows;
begin
  if FRows.Count = 0 then
  begin
    Exit;
  end;

  var Records := TCsv.ReadAll(FRows.Text, TCsvOptions.Default);
  var Kept := ReadOnly;
  CanModify := True;
  FFilling := True;
  DisableControls;
  try
    FillWithoutValidation(Self,
      procedure
      begin
        for var Values in Records do
        begin
          { 빈 줄(필드 하나에 빈 값)은 건너뛴다 }
          if (Length(Values) = 0) or ((Length(Values) = 1) and (Values[0] = '')) then
          begin
            Continue;
          end;
          Append;
          { the values follow the definitions; the fields may be in another order, and calculated ones between them }
          for var I := 0 to FieldDefs.Count - 1 do
          begin
            var Field := FindField(FieldDefs[I].Name);
            if Field = nil then
              Continue;

            var Value := if I < Length(Values) then Values[I] else '';
            if Value <> '' then
              Field.AsString := Value
            else if (I < Length(Values)) or Assigned(MasterSource) or (Field.DefaultExpression <> '') then
              Field.Clear;   { a master's key and a DefaultExpression too: the row says it has none }
          end;
          Post;
        end;
      end);

    MergeChangeLog;   { the form's rows are what there is, not changes to it }
  finally
    EnableControls;
    FFilling := False;
    CanModify := not Kept;
  end;
end;

function TMemTable.ApplyUpdates: Integer;
begin
  Result := SaveDelta(-1);
end;

function TMemTable.ApplyUpdates(AMaxErrors: Integer): Integer;
begin
  // UpdateDataSet 의 -1 은 "첫 오류에서 멈춤"이다
  Result := SaveDelta(if AMaxErrors < 0 then MaxInt else AMaxErrors);
end;

procedure TMemTable.StoreRows;
begin
  if not Active then
  begin
    Exit;
  end;

  var Records: TArray<TArray<string>> := nil;
  { another cursor, on all rows: what a filter, a range or a master hides here belongs to the form too }
  CheckBrowseMode;
  var AllRows := CloneCursor;
  try
    while not AllRows.Eof do
    begin
      var Values: TArray<string> := nil;
      SetLength(Values, FieldDefs.Count);
      for var I := 0 to FieldDefs.Count - 1 do
      begin
        Values[I] := AllRows.FieldByName(FieldDefs[I].Name).AsString;
      end;
      Records := Records + [Values];
      AllRows.Next;
    end;
  finally
    AllRows.Free;
  end;

  FFilling := True;
  try
    FRows.Text := TCsv.WriteAll(Records, TCsvOptions.Default);
  finally
    FFilling := False;
  end;
end;

initialization
  RegisterClasses([TMemTable]);

end.
