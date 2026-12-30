/// <summary>Adapter wrapping a TDataSet as a pivot source.</summary>
unit Vcl.PivotDataSetSource;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.Variants,
  System.Generics.Collections,
  Data.DB,
  System.Pivot.Types;
{$ENDREGION}

{ Warning: must be in the interface section: gen-resstrings.ps1 scans only resourcestring in the
  interface. In the implementation it compiles and Korean shows, but it is never registered
  and gets no translation (silent failure). }
resourcestring
  SPivotSourceNoDataSet = '데이터셋이 지정되지 않아 피벗 소스를 만들 수 없습니다.';
  SPivotSourceClosed = '데이터셋이 닫혀 있어 피벗 소스를 만들 수 없습니다.';

type
  /// <summary>
  ///   Copies the content of a <c>TDataSet</c> once into its own buffer to provide random access.
  ///   It does not keep holding the dataset cursor, so it is safe even if the original is closed or moved after the
  ///   copy.
  /// </summary>
  TPivotDataSetSource = class(TInterfacedObject, IPivotDataSource)
  private
    FFields: TArray<TPivotSourceField>;
    FRows: TList<TArray<Variant>>;
    procedure LoadFrom(ADataSet: TDataSet);
  public
    /// <summary>Copies the dataset content. Raises an exception if closed.</summary>
    /// <param name="ADataSet">Dataset to copy</param>
    /// <exception cref="EPivotError">Raised if the dataset is nil or closed</exception>
    constructor Create(ADataSet: TDataSet);
    destructor Destroy; override;
    /// <summary>Number of fields.</summary>
    function  FieldCount: Integer;
    /// <summary>Gets field information by index. Returns an empty record if out of range.</summary>
    /// <param name="AIndex">Field index</param>
    /// <returns>Field information. A default (empty) record if out of range</returns>
    function  Field(AIndex: Integer): TPivotSourceField;
    /// <summary>Finds the field index by name (case-insensitive). -1 if none.</summary>
    /// <param name="AName">Field name to find</param>
    /// <returns>Field index. -1 if none</returns>
    function  IndexOfField(const AName: string): Integer;
    /// <summary>Number of rows.</summary>
    function  RowCount: Integer;
    /// <summary>Value of the given row and field. Null if out of range.</summary>
    /// <param name="ARow">Row index</param>
    /// <param name="AField">Field index</param>
    /// <returns>Copied value. Null if out of range</returns>
    function  GetValue(ARow, AField: Integer): Variant;
  end;

implementation

{$REGION 'uses'}
uses
  System.Lang;   { SRes — 등록된 resourcestring 의 현재 언어 값 }
{$ENDREGION}

// TFieldType → TPivotFieldKind. 매핑되지 않는 타입은 텍스트로 다룬다.
function KindOfFieldType(AType: TFieldType): TPivotFieldKind;
begin
  case AType of
    ftSmallint, ftInteger, ftWord, ftLargeint, ftFloat, ftSingle, ftExtended,
    ftLongWord, ftShortint, ftByte, ftAutoInc:
      Result := pfkNumber;
    { 주의: ftFMTBcd 는 Currency(소수 4자리·약 92경)에 안 들어가는 값의 형이다 — 통화로 합산하면 NUMERIC(18,6) 이
      소수 4자리로 잘리고 큰 합계는 넘친다. Double 로 합산하면 15자리 뒤가 달라진다. }
    ftFMTBcd:
      Result := pfkDecimal;
    ftCurrency, ftBCD:
      Result := pfkCurrency;
    ftDate, ftTime, ftDateTime, ftTimeStamp, ftTimeStampOffset, ftOraTimeStamp:
      Result := pfkDate;
    ftBoolean:
      Result := pfkBoolean;
  else
    Result := pfkText;
  end;
end;

// 바이너리 BLOB(ftBlob/ftGraphic 등)과 중첩 데이터셋(ftDataSet, TDataSetField)은 값을 복제하지 않는다 —
// 피벗 축/측정으로 쓸 수 없는 데다 큰 바이너리를 메모리에 복제할 이유가 없다. 대신 Null 로 둔다.
// 주의: 메모 계열(ftMemo/ftWideMemo/ftFmtMemo)은 글이다 — SQLite 의 TEXT·MSSQL 의 nvarchar(max) 가 이 형으로
// 오므로, 함께 빼면 텍스트 필드로 보이는 열이 행에 놓는 순간 전부 「(빈 값)」 하나가 된다.
function IsExcludedField(AField: TField): Boolean;
begin
  if AField.DataType in [ftMemo, ftWideMemo, ftFmtMemo] then
  begin
    Exit(False);
  end;

  Result := (AField is TBlobField) or (AField is TDataSetField);
end;

// 행 하나에 담을 값. 메모는 글로, 날짜 계열은 TDateTime 으로 맞춘다.
function FieldValueOf(AField: TField; AKind: TPivotFieldKind): Variant;
begin
  if IsExcludedField(AField) or AField.IsNull then
  begin
    Exit(Null);
  end;

  if AField.DataType in [ftMemo, ftWideMemo, ftFmtMemo] then
  begin
    Exit(AField.AsString);
  end;

  { 주의: 타임스탬프 필드의 Value 는 TDateTime 이 아니라 SQLTimeStamp 사용자 정의 Variant 다 — 날짜 묶기·정렬이
    기대하는 형으로 맞춘다. }
  if AKind = pfkDate then
  begin
    Exit(AField.AsDateTime);
  end;

  Result := AField.Value;
end;

{$REGION 'TPivotDataSetSource'}
constructor TPivotDataSetSource.Create(ADataSet: TDataSet);
begin
  inherited Create;

  if not Assigned(ADataSet) then
  begin
    raise EPivotError.Create(SRes(@SPivotSourceNoDataSet));
  end;

  if not ADataSet.Active then
  begin
    raise EPivotError.Create(SRes(@SPivotSourceClosed));
  end;

  FRows := TList<TArray<Variant>>.Create;
  LoadFrom(ADataSet);
end;

destructor TPivotDataSetSource.Destroy;
begin
  FreeAndNil(FRows);

  inherited Destroy;
end;

function TPivotDataSetSource.Field(AIndex: Integer): TPivotSourceField;
begin
  if (AIndex < 0) or (AIndex >= Length(FFields)) then
  begin
    Result := Default(TPivotSourceField);
    Exit;
  end;

  Result := FFields[AIndex];
end;

function TPivotDataSetSource.FieldCount: Integer;
begin
  Result := Length(FFields);
end;

function TPivotDataSetSource.GetValue(ARow, AField: Integer): Variant;
begin
  if (ARow < 0) or (ARow >= FRows.Count) then
  begin
    Result := Null;
    Exit;
  end;

  if (AField < 0) or (AField >= Length(FFields)) then
  begin
    Result := Null;
    Exit;
  end;

  Result := FRows[ARow][AField];
end;

function TPivotDataSetSource.IndexOfField(const AName: string): Integer;
begin
  for var I := 0 to High(FFields) do
  begin
    if SameText(FFields[I].Name, AName) then
    begin
      Result := I;
      Exit;
    end;
  end;

  Result := -1;
end;

procedure TPivotDataSetSource.LoadFrom(ADataSet: TDataSet);
begin
  SetLength(FFields, ADataSet.FieldCount);
  for var I := 0 to ADataSet.FieldCount - 1 do
  begin
    FFields[I].Name := ADataSet.Fields[I].FieldName;
    // 캡션은 DisplayLabel — 비어 있으면 VCL 이 FieldName 을 대신 돌려준다.
    FFields[I].Caption := ADataSet.Fields[I].DisplayLabel;
    FFields[I].Kind := KindOfFieldType(ADataSet.Fields[I].DataType);
  end;

  // 빈 데이터셋은 정상 — 필드 구성만 있고 행 0개인 소스가 된다.
  if ADataSet.IsEmpty then
  begin
    Exit;
  end;

  { 주의: 단방향 데이터셋(dbExpress TSQLQuery 의 기본값, FireDAC Unidirectional)은 First·북마크가 예외다 —
    지금 행부터 끝까지 앞으로만 읽는다. 열고 바로 넘긴 쿼리라면 지금 행이 첫 행이다. }
  var LUni := ADataSet.IsUniDirectional;
  ADataSet.DisableControls;
  var LBookmark: TBookmark := nil;
  if not LUni then
  begin
    LBookmark := ADataSet.GetBookmark;
  end;

  try
    if not LUni then
    begin
      ADataSet.First;
    end;

    while not ADataSet.Eof do
    begin
      var LRow: TArray<Variant>;
      SetLength(LRow, ADataSet.FieldCount);
      for var I := 0 to ADataSet.FieldCount - 1 do
      begin
        LRow[I] := FieldValueOf(ADataSet.Fields[I], FFields[I].Kind);
      end;

      FRows.Add(LRow);
      ADataSet.Next;
    end;
  finally
    // 북마크가 유효하지 않을 수 있으니 확인 후 복원 — 실패가 예외로 번지면 안 된다.
    if not LUni then
    begin
      if ADataSet.BookmarkValid(LBookmark) then
      begin
        ADataSet.GotoBookmark(LBookmark);
      end;

      ADataSet.FreeBookmark(LBookmark);
    end;

    ADataSet.EnableControls;
  end;
end;

function TPivotDataSetSource.RowCount: Integer;
begin
  Result := FRows.Count;
end;
{$ENDREGION}

var
  PivotDataSetSourceResStrings: array[0..1] of TResStringItem;

initialization
  PivotDataSetSourceResStrings[0].Res := @SPivotSourceNoDataSet; PivotDataSetSourceResStrings[0].Name := 'SPivotSourceNoDataSet';
  PivotDataSetSourceResStrings[1].Res := @SPivotSourceClosed; PivotDataSetSourceResStrings[1].Name := 'SPivotSourceClosed';
  RegisterLangStrings('Vcl.PivotDataSetSource', PivotDataSetSourceResStrings);

finalization
  UnregisterLangStrings(PivotDataSetSourceResStrings);

end.
