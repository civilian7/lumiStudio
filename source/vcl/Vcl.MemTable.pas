/// <summary>
///   메모리 테이블(FireDAC 의 TFDMemTable 자리) — 필드 정의(FieldDefs)와 행(Rows)을 폼 파일에 글자로 담는다.
///   설계 때 넣은 데이터가 그대로 저장되고, 열면(Active) 그 행으로 채워진다.
/// </summary>
/// <remarks>
///   행은 한 줄에 한 레코드, 필드 정의 순서의 CSV 다(<c>"김, 철수",30</c>). 빈 칸은 Null. 바탕은 플랫폼의 메모리
///   데이터셋(Data.MemoryDataSet, TQuery 와 같은 엔진) — 이진 스트림 대신 글자로 두는 까닭은 폼 파일이 글자라서
///   (차이 보기·AI 가 읽고 고치기). 필드 정의는 FieldDefs 로 두고 열 때 데이터셋의 스키마가 된다.
///   지금 데이터를 Rows 로 되쓰려면 <see cref="TMemTable.StoreRows"/>.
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
  /// <summary>필드 정의와 행을 폼 파일에 글자로 담는 메모리 테이블.</summary>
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
    /// <summary>FieldDefs 로 테이블을 만든다(빈 행). 열 때 정의가 바뀌었으면 저절로 다시 만들므로 부르지 않아도 된다.</summary>
    procedure CreateTable;
    /// <summary>빈 테이블을 만들어 연다(델파이의 이름). FieldDefs 가 비었으면 폼에 둔 필드(TField)로 만든다.</summary>
    procedure CreateDataSet;
    /// <summary>모든 행을 비운다(델파이의 이름). <see cref="EmptyTable"/> 과 같다.</summary>
    procedure EmptyDataSet;
    /// <summary>모든 행을 비운다 — 필터·범위·마스터 연결로 가려진 행도. 열린 채로 남고 필드·인덱스·정렬·필터는 그대로다.</summary>
    /// <remarks>변경 기록도 비운다: 지운 행이 변경으로 남지 않고 되돌릴 수 없다. 되돌리거나 지운 것으로 기록하려면
    ///   행마다 <c>Delete</c> 한다. 자동 증가 번호는 이어진다. <see cref="Rows"/> 는 남아, 빈 채로 닫았다 열면 다시 찬다.</remarks>
    procedure EmptyTable;
    /// <summary>테이블을 닫고 없앤다 — 행과 필드 구성. 고치던 행은 버린다.</summary>
    /// <remarks>
    ///   주의: 정의는 남는다. FieldDefs·인덱스 정의·<see cref="Rows"/> 로, 다시 열면 그 정의로 만들고 Rows 로 채운다.
    ///   필드를 다시 정의하려면 먼저 <c>FieldDefs.Clear</c> 를 부른다 — 남은 정의와 같은 이름을 더하면
    ///   <c>EDatabaseError</c> 다. 자동 증가 번호는 처음부터 다시 센다.
    ///   <code>
    ///   Table.DeleteTable;
    ///   Table.FieldDefs.Clear;
    ///   Table.FieldDefs.Add('Id', ftInteger);
    ///   Table.CreateTable;
    ///   Table.Open;
    ///   </code>
    /// </remarks>
    procedure DeleteTable;
    /// <summary>지금 데이터를 Rows 로 되쓴다(필드 정의 순서의 CSV 줄).</summary>
    procedure StoreRows;
    /// <summary>
    ///   바뀐 행을 한 트랜잭션으로 <see cref="TCustomMemoryDataSet.UpdateDataSet"/> 의 테이블에 저장한다. 하나라도 저장하지
    ///   못하면 모두 되돌리고 예외를 낸다.
    /// </summary>
    /// <returns>언제나 0.</returns>
    /// <remarks>
    ///   실패하면 변경은 모두 그대로 남아 고쳐서 다시 부를 수 있다. 다른 사람이 먼저 고친 행은
    ///   <see cref="TCustomMemoryDataSet.UpdateMode"/> 대로 알아챈다.
    /// </remarks>
    function ApplyUpdates: Integer; overload;
    /// <summary>바뀐 행을 한 트랜잭션으로 저장하되, 저장하지 못하는 행을 정한 수까지 건너뛴다.</summary>
    /// <param name="AMaxErrors">
    ///   델파이의 MaxErrors 와 같다. -1 이면 한도 없이 되는 행을 모두 저장한다. 0 이상이면 오류가 그 수를 넘을 때 모두
    ///   되돌린다.
    /// </param>
    /// <returns>저장하지 못한 행의 수. 0 이면 모두 저장했다.</returns>
    /// <remarks>
    ///   저장한 행만 변경 기록에서 빠지고, 저장하지 못한 행은 변경으로 남는다. 까닭은 UpdateDataSet 의
    ///   <c>OnReconcileError</c> 로 온다.
    ///   주의: TQuery 와 TTable 의 ApplyUpdates(-1) 은 뜻이 다르다 — 첫 오류에서 모두 되돌리고 예외를 낸다.
    /// </remarks>
    function ApplyUpdates(AMaxErrors: Integer): Integer; overload;
  published
    /// <summary>행 — 한 줄에 한 레코드, 필드 정의 순서의 CSV. 열려 있을 때 바꾸면 데이터를 다시 채운다.</summary>
    property Rows: TStrings read FRows write SetRows;
    { what the form file and the inspector had on it before (FPC's TMemDataset published them) }
    property Active;
    /// <summary>레코드가 지켜야 할 조건. Post 할 때 본다.</summary>
    property Constraints;
    property FieldDefs;
    /// <summary>이름 있는 인덱스. IndexName 으로 고른다.</summary>
    property IndexDefs;
    /// <summary>정렬할 필드(세미콜론 구분). 필드 뒤에 <c>DESC</c>(내림차순), <c>CIS</c>(대소문자 무시)를 붙일 수 있다.</summary>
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
    /// <summary>True 면 화면과 Edit·Insert·Delete 로 고칠 수 없다. AppendRow 와 LoadFrom 계열은 된다.</summary>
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
