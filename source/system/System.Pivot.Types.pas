unit System.Pivot.Types;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.Variants,
  System.Generics.Collections;
{$ENDREGION}

type
  /// <summary>원본 필드의 값 종류. 집계 누적 타입과 자동 배치 규칙을 결정한다.</summary>
  TPivotFieldKind = (
    pfkText,
    pfkNumber,
    pfkCurrency,
    pfkDate,
    pfkBoolean,
    /// <summary>십진수(<c>ftFMTBcd</c>). 값은 십진 Variant 이고, 합계·최솟값·최댓값이 끝자리까지 정확합니다.</summary>
    pfkDecimal
  );

  /// <summary>필드가 놓인 영역.</summary>
  TPivotArea = (
    pvaNone,
    pvaFilter,
    pvaRow,
    pvaColumn,
    pvaValue
  );

  /// <summary>집계 종류.</summary>
  TPivotAggregate = (
    pvgSum,
    pvgCount,
    pvgAverage,
    pvgMin,
    pvgMax
  );

  /// <summary>값 표시 형식.</summary>
  TPivotShowAs = (
    psNormal,
    psPercentOfGrandTotal,
    psPercentOfRowTotal,
    psPercentOfColumnTotal,
    psRunningTotal,
    psRank
  );

  /// <summary>축 항목 정렬 방식.</summary>
  TPivotSortKind = (
    pskNone,
    pskLabelAsc,
    pskLabelDesc,
    pskValueAsc,
    pskValueDesc
  );

  /// <summary>소계 노드의 배치 위치.</summary>
  TPivotTotalPosition = (
    ptpTop,
    ptpBottom,
    ptpHidden
  );

  /// <summary>레이블 필터 연산자.</summary>
  TPivotLabelOp = (
    ploEquals,
    ploNotEquals,
    ploContains,
    ploNotContains,
    ploBeginsWith,
    ploEndsWith,
    ploGreater,
    ploGreaterEqual,
    ploLess,
    ploLessEqual,
    ploBetween
  );

  /// <summary>값 필터 연산자.</summary>
  TPivotValueOp = (
    pvoEquals,
    pvoNotEquals,
    pvoGreater,
    pvoGreaterEqual,
    pvoLess,
    pvoLessEqual,
    pvoBetween
  );

  /// <summary>Top N 방향.</summary>
  TPivotTopKind = (
    ptkNone,
    ptkTop,
    ptkBottom
  );

  /// <summary>Top N 기준.</summary>
  TPivotTopBasis = (
    ptbItems,
    ptbPercent,
    ptbSum
  );

  /// <summary>원본 소스가 노출하는 필드 정보.</summary>
  TPivotSourceField = record
    Name: string;
    Caption: string;
    Kind: TPivotFieldKind;
  end;

  /// <summary>필드 하나의 내용 요약. 행/열/값 배치를 판단하는 데 쓴다.</summary>
  TPivotFieldProfile = record
    /// <summary>서로 다른 값의 개수. Truncated 가 True 면 하한이다.</summary>
    DistinctCount: Integer;
    /// <summary>NULL 인 행 수.</summary>
    NullCount: Integer;
    /// <summary>표본 값(표시용 문자열). 최대 SampleLimit 개.</summary>
    Samples: TArray<string>;
    /// <summary>상한에 걸려 전수 조사를 못 했는지. True 면 DistinctCount 는 하한이다.</summary>
    Truncated: Boolean;
    /// <summary>프로파일이 계산된 적 있는지.</summary>
    Valid: Boolean;
  end;

  /// <summary>이벤트에서 셀을 지목하는 좌표.</summary>
  TPivotCellRef = record
    RowLine: Integer;
    ColLine: Integer;
    Measure: Integer;
    IsTotal: Boolean;
  end;

  /// <summary>피벗 처리 중 발생하는 오류의 기반 예외.</summary>
  EPivotError = class(Exception);

  /// <summary>
  ///   큐브가 읽는 원본. 랜덤 액세스와 타입 있는 값이 필요하므로
  ///   forward-only 인 <c>IExportSource</c> 로는 대체할 수 없다.
  /// </summary>
  IPivotDataSource = interface
    ['{3F1A6C24-8B57-4E90-9D3A-71C05E2B4A68}']
    /// <summary>필드 수.</summary>
    function  FieldCount: Integer;
    /// <summary>인덱스로 필드 정보를 얻는다.</summary>
    function  Field(AIndex: Integer): TPivotSourceField;
    /// <summary>이름으로 필드 인덱스를 찾는다. 없으면 -1.</summary>
    function  IndexOfField(const AName: string): Integer;
    /// <summary>행 수.</summary>
    function  RowCount: Integer;
    /// <summary>지정한 행·필드의 값. NULL 가능.</summary>
    function  GetValue(ARow, AField: Integer): Variant;
  end;

  /// <summary>축 항목을 캡션 기준으로 걸러내는 필터 설정.</summary>
  TPivotLabelFilter = class(TPersistent)
  private
    FEnabled: Boolean;
    FOp: TPivotLabelOp;
    FValue1: string;
    FValue2: string;
  public
    procedure Assign(ASource: TPersistent); override;
  published
    /// <summary>축 항목의 캡션에 레이블 필터를 적용할지 지정한다.</summary>
    property Enabled: Boolean read FEnabled write FEnabled default False;
    /// <summary>캡션을 비교하는 조건. 대소문자를 구분하지 않는다.</summary>
    property Op: TPivotLabelOp read FOp write FOp default ploEquals;
    /// <summary>캡션과 비교할 문자열. ploBetween 에서는 포함되는 하한이다.</summary>
    property Value1: string read FValue1 write FValue1;
    /// <summary>ploBetween 에서만 쓰는 캡션 범위의 상한. 경계값을 포함한다.</summary>
    property Value2: string read FValue2 write FValue2;
  end;

  /// <summary>축 항목을 집계값 기준으로 걸러내는 필터 설정.</summary>
  TPivotValueFilter = class(TPersistent)
  private
    FEnabled: Boolean;
    FMeasure: Integer;
    FOp: TPivotValueOp;
    FValue1: Double;
    FValue2: Double;
  public
    procedure Assign(ASource: TPersistent); override;
  published
    /// <summary>축 항목의 집계값에 값 필터를 적용할지 지정한다.</summary>
    property Enabled: Boolean read FEnabled write FEnabled default False;
    /// <summary>축 항목의 집계값을 가져올 0 기반 측정 인덱스.</summary>
    /// <remarks>주의: 범위를 벗어나면 값 필터를 적용하지 않는다.</remarks>
    property Measure: Integer read FMeasure write FMeasure default 0;
    /// <summary>집계값에 적용할 비교 조건. Null 이거나 비어 있는 집계값은 조건을 통과하지 못한다.</summary>
    property Op: TPivotValueOp read FOp write FOp default pvoGreater;
    /// <summary>집계값과 비교할 수치. pvoBetween 에서는 포함되는 하한이다.</summary>
    property Value1: Double read FValue1 write FValue1;
    /// <summary>pvoBetween 에서만 쓰는 집계값 범위의 상한. 경계값을 포함한다.</summary>
    property Value2: Double read FValue2 write FValue2;
  end;

  /// <summary>상위/하위 N개만 남기는 필터 설정.</summary>
  TPivotTopFilter = class(TPersistent)
  private
    FBasis: TPivotTopBasis;
    FCount: Double;
    FKind: TPivotTopKind;
    FMeasure: Integer;
  public
    procedure Assign(ASource: TPersistent); override;
  published
    /// <summary>남길 축 항목을 항목 수, 집계값 합계에 대한 누적 비율, 누적 합계 중 무엇으로 정할지 지정한다.</summary>
    property Basis: TPivotTopBasis read FBasis write FBasis default ptbItems;
    /// <summary>Basis 에 따라 남길 축 항목 수, 누적 비율의 백분율 또는 누적 합계의 목표값으로 쓴다. 항목 수는 Round 로 정수화한다.</summary>
    /// <remarks>주의: ptbItems 에서 0 이하면 필터를 적용하지 않는다.</remarks>
    property Count: Double read FCount write FCount;
    /// <summary>집계값이 큰 쪽과 작은 쪽 중 어느 쪽부터 축 항목을 남길지 지정한다. ptkNone 이면 필터를 적용하지 않는다.</summary>
    property Kind: TPivotTopKind read FKind write FKind default ptkNone;
    /// <summary>축 항목의 순위와 누적값을 계산하는 데 쓸 0 기반 측정 인덱스.</summary>
    /// <remarks>주의: 범위를 벗어나면 상위/하위 필터를 적용하지 않는다.</remarks>
    property Measure: Integer read FMeasure write FMeasure default 0;
  end;

  TPivotFields = class;

  /// <summary>
  ///   피벗에 배치된 필드 하나. 값 영역에 놓이면 집계 설정이,
  ///   행/열 영역에 놓이면 정렬·소계·필터 설정이 의미를 갖는다.
  /// </summary>
  TPivotField = class(TCollectionItem)
  private
    FAggregate: TPivotAggregate;
    FCaption: string;
    FDisplayFormat: string;
    FArea: TPivotArea;
    FFieldName: string;
    FFilterValues: TStringList;
    FLabelFilter: TPivotLabelFilter;
    FShowAs: TPivotShowAs;
    FSortKind: TPivotSortKind;
    FSortMeasure: Integer;
    FTopFilter: TPivotTopFilter;
    FTotalPosition: TPivotTotalPosition;
    FValueFilter: TPivotValueFilter;
    procedure SetArea(const AValue: TPivotArea);
    procedure SetFilterValues(const AValue: TStringList);
  protected
    function  GetDisplayName: string; override;
  public
    constructor Create(ACollection: TCollection); override;
    destructor Destroy; override;
    procedure Assign(ASource: TPersistent); override;
    /// <summary>표시 캡션. Caption 이 비면 FieldName 을 쓴다.</summary>
    function  DisplayCaption: string;
  published
    /// <summary>값 영역에서 원본 값을 합계, 개수, 평균, 최솟값 또는 최댓값으로 집계하는 방식.</summary>
    property Aggregate: TPivotAggregate read FAggregate write FAggregate default pvgSum;
    /// <summary>필드를 배치할 피벗 영역. pvaNone 이면 어느 영역에도 배치하지 않는다.</summary>
    property Area: TPivotArea read FArea write SetArea default pvaNone;
    /// <summary>필드의 표시 이름. 비어 있으면 FieldName 을 쓴다.</summary>
    property Caption: string read FCaption write FCaption;
    /// <summary>피벗 그리드의 값 셀에 적용할 FormatFloat 서식. 비어 있으면 VarToStr 로 표시한다.</summary>
    /// <remarks>주의: 서식 적용에 실패하면 VarToStr 로 표시한다.</remarks>
    property DisplayFormat: string read FDisplayFormat write FDisplayFormat;
    /// <summary>피벗 데이터 소스에서 대응하는 원본 필드를 찾는 데 쓰는 이름.</summary>
    property FieldName: string read FFieldName write FFieldName;
    /// <summary>보고서 필터 영역에서 선택된 값. 비어 있으면 전체 허용.</summary>
    property FilterValues: TStringList read FFilterValues write SetFilterValues;
    /// <summary>행/열 축 항목을 캡션으로 걸러내는 설정.</summary>
    property LabelFilter: TPivotLabelFilter read FLabelFilter;
    /// <summary>집계 결과를 그대로 표시하거나 합계 대비 백분율, 누계 또는 순위로 변환하는 방식.</summary>
    property ShowAs: TPivotShowAs read FShowAs write FShowAs default psNormal;
    /// <summary>행/열 축 항목의 정렬 여부와 방향. 캡션 또는 SortMeasure 의 집계값을 기준으로 정렬한다.</summary>
    property SortKind: TPivotSortKind read FSortKind write FSortKind default pskNone;
    /// <summary>pskValueAsc/pskValueDesc 일 때 기준이 되는 측정 인덱스.</summary>
    property SortMeasure: Integer read FSortMeasure write FSortMeasure default 0;
    /// <summary>측정 집계값을 기준으로 행/열 축의 상위 또는 하위 항목을 남기는 설정.</summary>
    property TopFilter: TPivotTopFilter read FTopFilter;
    /// <summary>행/열 축의 소계를 하위 항목 앞이나 뒤에 배치하거나 숨긴다.</summary>
    property TotalPosition: TPivotTotalPosition read FTotalPosition write FTotalPosition default ptpBottom;
    /// <summary>행/열 축 항목을 지정한 측정의 집계값으로 걸러내는 설정.</summary>
    property ValueFilter: TPivotValueFilter read FValueFilter;
  end;

  /// <summary>피벗에 배치할 필드의 설정을 컬렉션 순서대로 관리한다.</summary>
  TPivotFields = class(TOwnedCollection)
  private
    FOnRemoving: TNotifyEvent;
    function  GetItem(AIndex: Integer): TPivotField;
    procedure SetItem(AIndex: Integer; const AValue: TPivotField);
  protected
    procedure Notify(AItem: TCollectionItem; AAction: TCollectionNotification); override;
  public
    /// <summary>
    ///   필드가 컬렉션에서 빠지기 직전에 발생한다(Sender 는 빠지는 필드). 엔진이 그 필드를 가리키는 계산 결과를
    ///   버리는 데 쓴다.
    /// </summary>
    property OnRemoving: TNotifyEvent read FOnRemoving write FOnRemoving;
    constructor Create(AOwner: TPersistent);
    /// <summary>새 필드를 추가한다.</summary>
    function  Add: TPivotField;
    /// <summary>지정한 영역의 필드를 컬렉션 순서대로 돌려준다.</summary>
    function  FieldsInArea(AArea: TPivotArea): TArray<TPivotField>;
    /// <summary>컬렉션 순서의 0 기반 인덱스로 피벗 필드에 접근한다.</summary>
    property Items[AIndex: Integer]: TPivotField read GetItem write SetItem; default;
  end;

  /// <summary>
  ///   코드에서 값을 채우는 메모리 소스의 인터페이스.
  ///   구현체를 클래스 변수로 붙들지 않고 이 인터페이스만으로 다룰 수 있게 한다.
  /// </summary>
  IPivotArraySource = interface(IPivotDataSource)
    ['{A2D74B19-6E38-4F5C-8B0D-15E9C3A7462F}']
    /// <summary>행 하나를 추가한다. 값 개수가 필드 수와 다르면 예외.</summary>
    /// <param name="AValues">필드 순서대로의 값. NULL 가능</param>
    /// <exception cref="EPivotError">값 개수가 필드 수와 다를 때 발생</exception>
    procedure AddRow(const AValues: array of Variant);
  end;

  /// <summary>코드에서 값을 채우는 메모리 소스. 테스트와 간단한 용도에 쓴다.</summary>
  TPivotArraySource = class(TInterfacedObject, IPivotDataSource, IPivotArraySource)
  private
    FFields: TArray<TPivotSourceField>;
    FRows: TList<TArray<Variant>>;
  public
    constructor Create(const AFields: TArray<TPivotSourceField>);
    destructor Destroy; override;
    /// <summary>필드 순서대로 받은 값을 복사해 소스 끝에 행을 추가한다. 값 개수가 필드 수와 다르면 EPivotError 를 발생시킨다.</summary>
    procedure AddRow(const AValues: array of Variant);
    /// <summary>소스를 만들 때 지정한 원본 필드 수를 돌려준다.</summary>
    function  FieldCount: Integer;
    /// <summary>0 기반 인덱스로 원본 필드 정보를 얻는다. 범위를 벗어나면 기본값 레코드를 돌려준다.</summary>
    function  Field(AIndex: Integer): TPivotSourceField;
    /// <summary>대소문자를 구분하지 않고 이름이 일치하는 첫 원본 필드의 0 기반 인덱스를 찾는다. 없으면 -1.</summary>
    function  IndexOfField(const AName: string): Integer;
    /// <summary>소스에 추가된 행 수를 돌려준다.</summary>
    function  RowCount: Integer;
    /// <summary>0 기반 행·필드 인덱스로 저장된 값을 얻는다. 인덱스가 범위를 벗어나면 Null 을 돌려준다.</summary>
    /// <remarks>주의: 범위를 벗어난 경우와 저장된 Null 은 반환값으로 구분할 수 없다.</remarks>
    function  GetValue(ARow, AField: Integer): Variant;
  end;

/// <summary>필드 정보 레코드를 간결하게 만드는 헬퍼.</summary>
function PivotField(const AName: string; AKind: TPivotFieldKind;
  const ACaption: string = ''): TPivotSourceField;

/// <summary>배열 소스를 만들어 인터페이스로 돌려준다.</summary>
/// <param name="AFields">필드 구성</param>
/// <returns>비어 있는 배열 소스</returns>
function NewPivotArraySource(
  const AFields: TArray<TPivotSourceField>): IPivotArraySource;

implementation

{$REGION 'TPivotLabelFilter'}
procedure TPivotLabelFilter.Assign(ASource: TPersistent);
begin
  if ASource is TPivotLabelFilter then
  begin
    var LSrc := TPivotLabelFilter(ASource);
    FEnabled := LSrc.Enabled;
    FOp := LSrc.Op;
    FValue1 := LSrc.Value1;
    FValue2 := LSrc.Value2;
    Exit;
  end;

  inherited Assign(ASource);
end;
{$ENDREGION}

{$REGION 'TPivotValueFilter'}
procedure TPivotValueFilter.Assign(ASource: TPersistent);
begin
  if ASource is TPivotValueFilter then
  begin
    var LSrc := TPivotValueFilter(ASource);
    FEnabled := LSrc.Enabled;
    FMeasure := LSrc.Measure;
    FOp := LSrc.Op;
    FValue1 := LSrc.Value1;
    FValue2 := LSrc.Value2;
    Exit;
  end;

  inherited Assign(ASource);
end;
{$ENDREGION}

{$REGION 'TPivotTopFilter'}
procedure TPivotTopFilter.Assign(ASource: TPersistent);
begin
  if ASource is TPivotTopFilter then
  begin
    var LSrc := TPivotTopFilter(ASource);
    FBasis := LSrc.Basis;
    FCount := LSrc.Count;
    FKind := LSrc.Kind;
    FMeasure := LSrc.Measure;
    Exit;
  end;

  inherited Assign(ASource);
end;
{$ENDREGION}

{$REGION 'TPivotField'}
constructor TPivotField.Create(ACollection: TCollection);
begin
  inherited Create(ACollection);

  FFilterValues := TStringList.Create;
  FLabelFilter := TPivotLabelFilter.Create;
  FTopFilter := TPivotTopFilter.Create;
  FValueFilter := TPivotValueFilter.Create;
  { 열거형 0 번째 값이 아닌 published 기본값은 명시적으로 맞춰준다 }
  FTotalPosition := ptpBottom;
end;

destructor TPivotField.Destroy;
begin
  FreeAndNil(FFilterValues);
  FreeAndNil(FLabelFilter);
  FreeAndNil(FTopFilter);
  FreeAndNil(FValueFilter);

  inherited Destroy;
end;

procedure TPivotField.Assign(ASource: TPersistent);
begin
  if ASource is TPivotField then
  begin
    var LSrc := TPivotField(ASource);
    FAggregate := LSrc.Aggregate;
    FArea := LSrc.Area;
    FCaption := LSrc.Caption;
    FDisplayFormat := LSrc.DisplayFormat;
    FFieldName := LSrc.FieldName;
    FFilterValues.Assign(LSrc.FilterValues);
    FLabelFilter.Assign(LSrc.LabelFilter);
    FShowAs := LSrc.ShowAs;
    FSortKind := LSrc.SortKind;
    FSortMeasure := LSrc.SortMeasure;
    FTopFilter.Assign(LSrc.TopFilter);
    FTotalPosition := LSrc.TotalPosition;
    FValueFilter.Assign(LSrc.ValueFilter);

    Changed(False);
    Exit;
  end;

  inherited Assign(ASource);
end;

function TPivotField.DisplayCaption: string;
begin
  if FCaption <> '' then
  begin
    Result := FCaption;
    Exit;
  end;

  Result := FFieldName;
end;

function TPivotField.GetDisplayName: string;
begin
  Result := DisplayCaption;
end;

procedure TPivotField.SetArea(const AValue: TPivotArea);
begin
  if FArea <> AValue then
  begin
    FArea := AValue;
    Changed(False);
  end;
end;

procedure TPivotField.SetFilterValues(const AValue: TStringList);
begin
  FFilterValues.Assign(AValue);
end;
{$ENDREGION}

{$REGION 'TPivotFields'}
constructor TPivotFields.Create(AOwner: TPersistent);
begin
  inherited Create(AOwner, TPivotField);
end;

procedure TPivotFields.Notify(AItem: TCollectionItem; AAction: TCollectionNotification);
begin
  // Delete 는 통지를 둘 보낸다(cnDeleting 뒤에 cnExtracting) — 개체가 아직 살아 있는 첫 통지에서 알린다.
  if (AAction in [cnDeleting, cnExtracting]) and Assigned(FOnRemoving) then
  begin
    FOnRemoving(AItem);
  end;

  inherited;
end;

function TPivotFields.Add: TPivotField;
begin
  Result := TPivotField(inherited Add);
end;

function TPivotFields.FieldsInArea(AArea: TPivotArea): TArray<TPivotField>;
begin
  var LList := TList<TPivotField>.Create;
  try
    for var I := 0 to Count - 1 do
    begin
      if Items[I].Area = AArea then
      begin
        LList.Add(Items[I]);
      end;
    end;

    Result := LList.ToArray;
  finally
    LList.Free;
  end;
end;

function TPivotFields.GetItem(AIndex: Integer): TPivotField;
begin
  Result := TPivotField(inherited Items[AIndex]);
end;

procedure TPivotFields.SetItem(AIndex: Integer; const AValue: TPivotField);
begin
  inherited Items[AIndex] := AValue;
end;
{$ENDREGION}

{$REGION 'TPivotArraySource'}
constructor TPivotArraySource.Create(const AFields: TArray<TPivotSourceField>);
begin
  inherited Create;

  FFields := AFields;
  FRows := TList<TArray<Variant>>.Create;
end;

destructor TPivotArraySource.Destroy;
begin
  FreeAndNil(FRows);

  inherited Destroy;
end;

procedure TPivotArraySource.AddRow(const AValues: array of Variant);
begin
  if Length(AValues) <> Length(FFields) then
  begin
    raise EPivotError.CreateFmt('행의 값 개수(%d)가 필드 수(%d)와 다릅니다.',
      [Length(AValues), Length(FFields)]);
  end;

  var LRow: TArray<Variant>;
  SetLength(LRow, Length(AValues));
  for var I := 0 to High(AValues) do
  begin
    LRow[I] := AValues[I];
  end;

  FRows.Add(LRow);
end;

function TPivotArraySource.Field(AIndex: Integer): TPivotSourceField;
begin
  if (AIndex < 0) or (AIndex >= Length(FFields)) then
  begin
    Result := Default(TPivotSourceField);
    Exit;
  end;

  Result := FFields[AIndex];
end;

function TPivotArraySource.FieldCount: Integer;
begin
  Result := Length(FFields);
end;

function TPivotArraySource.GetValue(ARow, AField: Integer): Variant;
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

function TPivotArraySource.IndexOfField(const AName: string): Integer;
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

function TPivotArraySource.RowCount: Integer;
begin
  Result := FRows.Count;
end;
{$ENDREGION}

function PivotField(const AName: string; AKind: TPivotFieldKind;
  const ACaption: string): TPivotSourceField;
begin
  Result.Name := AName;
  Result.Kind := AKind;
  if ACaption <> '' then
  begin
    Result.Caption := ACaption;
  end
  else
  begin
    Result.Caption := AName;
  end;
end;

function NewPivotArraySource(
  const AFields: TArray<TPivotSourceField>): IPivotArraySource;
begin
  Result := TPivotArraySource.Create(AFields);
end;

end.
