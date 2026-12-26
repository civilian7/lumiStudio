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
    procedure SetRows(AValue: TStrings);
    procedure RowsChanged(ASender: TObject);
    procedure FillFromRows;
    { the schema FieldDefs give (definitions of no usable type left out), and whether it is the one there }
    function SchemaOfFieldDefs: TArray<TMemoryFieldDef>;
    function SchemaIsCurrent(const ADefs: TArray<TMemoryFieldDef>): Boolean;
  protected
    procedure DoAfterOpen; override;
    { FieldDefs are the definitions (the form file's, the field definitions editor's, code's): never rebuilt from
      the schema while they have any; the table opens on them, made again when they changed (Delphi's and FPC's
      memory tables: Active makes the table from the definitions) }
    procedure InternalInitFieldDefs; override;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
    /// <summary>FieldDefs 로 테이블을 만든다(빈 행). 열 때 정의가 바뀌었으면 저절로 다시 만들므로 부르지 않아도 된다.</summary>
    procedure CreateTable;
    /// <summary>모든 행을 비운다 — 필터·범위·마스터 연결로 가려진 행도. 열린 채로 남고 필드·인덱스·정렬·필터는 그대로다.</summary>
    /// <remarks>변경 기록도 비운다: 지운 행이 변경으로 남지 않고 되돌릴 수 없다. 되돌리거나 지운 것으로 기록하려면
    ///   행마다 <c>Delete</c> 한다. 자동 증가 번호는 이어진다. <see cref="Rows"/> 는 남아, 빈 채로 닫았다 열면 다시 찬다.</remarks>
    procedure EmptyTable;
    /// <summary>테이블을 없앤다 — 행과 필드 구성. 닫혀 있어야 한다.</summary>
    /// <remarks>FieldDefs·인덱스 정의·<see cref="Rows"/> 는 남아, 다시 열면 그 정의로 만들고 Rows 로 채운다. 자동 증가
    ///   번호는 처음부터 다시 센다.</remarks>
    procedure DeleteTable;
    /// <summary>지금 데이터를 Rows 로 되쓴다(필드 정의 순서의 CSV 줄).</summary>
    procedure StoreRows;
  published
    /// <summary>행 — 한 줄에 한 레코드, 필드 정의 순서의 CSV. 열려 있을 때 바꾸면 데이터를 다시 채운다.</summary>
    property Rows: TStrings read FRows write SetRows;
    { what the form file and the inspector had on it before (FPC's TMemDataset published them) }
    property Active;
    property FieldDefs;
    property Filtered;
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
    property BeforeScroll;
    property AfterScroll;
    property OnDeleteError;
    property OnEditError;
    property OnNewRecord;
    property OnPostError;
    property OnFilterRecord;
  end;

implementation

{$REGION 'uses'}
uses
  System.Math,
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
  if (RecordCount = 0) and (FRows.Count > 0) then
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

procedure TMemTable.CreateTable;
begin
  SetSchema(SchemaOfFieldDefs);
end;

procedure TMemTable.EmptyTable;
begin
  InternalEmptyTable;
end;

procedure TMemTable.DeleteTable;
begin
  InternalDeleteTable;
end;

procedure TMemTable.InternalInitFieldDefs;
begin
  { FieldDefs first: the schema follows them (the same definitions keep the rows, changed ones make the table
    again); then FieldDefs are the schema's, the field types the table keeps (a string is a wide string) }
  if FieldDefs.Count > 0 then
  begin
    var Defs := SchemaOfFieldDefs;
    if not SchemaIsCurrent(Defs) then
      SetSchema(Defs);
  end;
  inherited;
end;

procedure TMemTable.FillFromRows;
begin
  if FRows.Count = 0 then
  begin
    Exit;
  end;

  var Records := TCsv.ReadAll(FRows.Text, TCsvOptions.Default);
  FFilling := True;
  DisableControls;
  try
    for var Values in Records do
    begin
      { 빈 줄(필드 하나에 빈 값)은 건너뛴다 }
      if (Length(Values) = 0) or ((Length(Values) = 1) and (Values[0] = '')) then
      begin
        Continue;
      end;
      Append;
      for var Index := 0 to Min(Length(Values), FieldCount) - 1 do
      begin
        if Values[Index] = '' then
        begin
          Fields[Index].Clear;
        end
        else
        begin
          Fields[Index].AsString := Values[Index];
        end;
      end;
      Post;
    end;
  finally
    EnableControls;
    FFilling := False;
  end;
end;

procedure TMemTable.StoreRows;
begin
  if not Active then
  begin
    Exit;
  end;

  var Records: TArray<TArray<string>> := nil;
  var Mark := GetBookmark;
  DisableControls;
  try
    First;
    while not Eof do
    begin
      var Values: TArray<string> := nil;
      SetLength(Values, FieldCount);
      for var Index := 0 to FieldCount - 1 do
      begin
        Values[Index] := if Fields[Index].IsNull then '' else Fields[Index].AsString;
      end;
      Records := Records + [Values];
      Next;
    end;
    if BookmarkValid(Mark) then
    begin
      GotoBookmark(Mark);
    end;
  finally
    FreeBookmark(Mark);
    EnableControls;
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
