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
  /// <summary>Value kind of a source field. Decides the aggregation accumulation type and auto placement rules.</summary>
  TPivotFieldKind = (
    pfkText,
    pfkNumber,
    pfkCurrency,
    pfkDate,
    pfkBoolean,
    /// <summary>Decimal (<c>ftFMTBcd</c>). Values are decimal Variants; sums, minima and maxima are exact to the last digit.</summary>
    pfkDecimal
  );

  /// <summary>Area a field is placed in.</summary>
  TPivotArea = (
    pvaNone,
    pvaFilter,
    pvaRow,
    pvaColumn,
    pvaValue
  );

  /// <summary>Aggregation kind.</summary>
  TPivotAggregate = (
    pvgSum,
    pvgCount,
    pvgAverage,
    pvgMin,
    pvgMax
  );

  /// <summary>Value display format.</summary>
  TPivotShowAs = (
    psNormal,
    psPercentOfGrandTotal,
    psPercentOfRowTotal,
    psPercentOfColumnTotal,
    psRunningTotal,
    psRank
  );

  /// <summary>Axis item sort method.</summary>
  TPivotSortKind = (
    pskNone,
    pskLabelAsc,
    pskLabelDesc,
    pskValueAsc,
    pskValueDesc
  );

  /// <summary>Placement of subtotal nodes.</summary>
  TPivotTotalPosition = (
    ptpTop,
    ptpBottom,
    ptpHidden
  );

  /// <summary>Label filter operator.</summary>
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

  /// <summary>Value filter operator.</summary>
  TPivotValueOp = (
    pvoEquals,
    pvoNotEquals,
    pvoGreater,
    pvoGreaterEqual,
    pvoLess,
    pvoLessEqual,
    pvoBetween
  );

  /// <summary>Top N direction.</summary>
  TPivotTopKind = (
    ptkNone,
    ptkTop,
    ptkBottom
  );

  /// <summary>Top N basis.</summary>
  TPivotTopBasis = (
    ptbItems,
    ptbPercent,
    ptbSum
  );

  /// <summary>Field information a source exposes.</summary>
  TPivotSourceField = record
    Name: string;
    Caption: string;
    Kind: TPivotFieldKind;
  end;

  /// <summary>Content summary of one field. Used to decide row, column and value placement.</summary>
  TPivotFieldProfile = record
    /// <summary>Number of distinct values. A lower bound if Truncated is True.</summary>
    DistinctCount: Integer;
    /// <summary>Number of NULL rows.</summary>
    NullCount: Integer;
    /// <summary>Sample values (display strings). At most SampleLimit.</summary>
    Samples: TArray<string>;
    /// <summary>Whether a limit prevented a full survey. If True, DistinctCount is a lower bound.</summary>
    Truncated: Boolean;
    /// <summary>Whether the profile has ever been computed.</summary>
    Valid: Boolean;
  end;

  /// <summary>Coordinates that point at a cell in events.</summary>
  TPivotCellRef = record
    RowLine: Integer;
    ColLine: Integer;
    Measure: Integer;
    IsTotal: Boolean;
  end;

  /// <summary>Base exception of errors raised during pivot processing.</summary>
  EPivotError = class(Exception);

  /// <summary>
  ///   Source the cube reads. It needs random access and typed values, so the forward-only <c>IExportSource</c> cannot
  ///   replace it.
  /// </summary>
  IPivotDataSource = interface
    ['{3F1A6C24-8B57-4E90-9D3A-71C05E2B4A68}']
    /// <summary>Number of fields.</summary>
    function  FieldCount: Integer;
    /// <summary>Gets field information by index.</summary>
    function  Field(AIndex: Integer): TPivotSourceField;
    /// <summary>Finds a field index by name. -1 if none.</summary>
    function  IndexOfField(const AName: string): Integer;
    /// <summary>Number of rows.</summary>
    function  RowCount: Integer;
    /// <summary>Value of the given row and field. May be NULL.</summary>
    function  GetValue(ARow, AField: Integer): Variant;
  end;

  /// <summary>Filter settings that filter axis items by caption.</summary>
  TPivotLabelFilter = class(TPersistent)
  private
    FEnabled: Boolean;
    FOp: TPivotLabelOp;
    FValue1: string;
    FValue2: string;
  public
    procedure Assign(ASource: TPersistent); override;
  published
    /// <summary>Specifies whether to apply the label filter to axis item captions.</summary>
    property Enabled: Boolean read FEnabled write FEnabled default False;
    /// <summary>Condition comparing captions. Case-insensitive.</summary>
    property Op: TPivotLabelOp read FOp write FOp default ploEquals;
    /// <summary>String compared with the caption. In ploBetween it is the inclusive lower bound.</summary>
    property Value1: string read FValue1 write FValue1;
    /// <summary>Upper bound of the caption range, used only by ploBetween. Inclusive.</summary>
    property Value2: string read FValue2 write FValue2;
  end;

  /// <summary>Filter settings that filter axis items by aggregate value.</summary>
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
    /// <summary>Specifies whether to apply the value filter to axis item aggregates.</summary>
    property Enabled: Boolean read FEnabled write FEnabled default False;
    /// <summary>0-based measure index to take the axis item's aggregate from.</summary>
    /// <remarks>Warning: if out of range the value filter is not applied.</remarks>
    property Measure: Integer read FMeasure write FMeasure default 0;
    /// <summary>Comparison applied to the aggregate. A Null or empty aggregate does not pass.</summary>
    property Op: TPivotValueOp read FOp write FOp default pvoGreater;
    /// <summary>Number compared with the aggregate. In pvoBetween it is the inclusive lower bound.</summary>
    property Value1: Double read FValue1 write FValue1;
    /// <summary>Upper bound of the aggregate range, used only by pvoBetween. Inclusive.</summary>
    property Value2: Double read FValue2 write FValue2;
  end;

  /// <summary>Filter settings keeping only the top or bottom N.</summary>
  TPivotTopFilter = class(TPersistent)
  private
    FBasis: TPivotTopBasis;
    FCount: Double;
    FKind: TPivotTopKind;
    FMeasure: Integer;
  public
    procedure Assign(ASource: TPersistent); override;
  published
    /// <summary>Specifies whether the axis items to keep are decided by item count, cumulative ratio of the aggregate total, or cumulative sum.</summary>
    property Basis: TPivotTopBasis read FBasis write FBasis default ptbItems;
    /// <summary>By Basis, the number of axis items to keep, the percentage of the cumulative ratio or the target of the cumulative sum. Item counts are made integers with Round.</summary>
    /// <remarks>Warning: with ptbItems, 0 or less applies no filter.</remarks>
    property Count: Double read FCount write FCount;
    /// <summary>Specifies whether axis items are kept from the larger or smaller aggregates. ptkNone applies no filter.</summary>
    property Kind: TPivotTopKind read FKind write FKind default ptkNone;
    /// <summary>0-based measure index used to compute ranks and cumulative values of axis items.</summary>
    /// <remarks>Warning: if out of range the top/bottom filter is not applied.</remarks>
    property Measure: Integer read FMeasure write FMeasure default 0;
  end;

  TPivotFields = class;

  /// <summary>
  ///   One field placed on the pivot. In the values area the aggregation settings matter; in the row or column area the
  ///   sort, subtotal and filter settings matter.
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
    /// <summary>Display caption. FieldName is used if Caption is empty.</summary>
    function  DisplayCaption: string;
  published
    /// <summary>How source values are aggregated in the values area: sum, count, average, minimum or maximum.</summary>
    property Aggregate: TPivotAggregate read FAggregate write FAggregate default pvgSum;
    /// <summary>Pivot area to place the field in. pvaNone places it nowhere.</summary>
    property Area: TPivotArea read FArea write SetArea default pvaNone;
    /// <summary>Display name of the field. FieldName is used if empty.</summary>
    property Caption: string read FCaption write FCaption;
    /// <summary>FormatFloat format applied to value cells of the pivot grid. If empty, shown with VarToStr.</summary>
    /// <remarks>Warning: if applying the format fails, shown with VarToStr.</remarks>
    property DisplayFormat: string read FDisplayFormat write FDisplayFormat;
    /// <summary>Name used to find the matching source field in the pivot data source.</summary>
    property FieldName: string read FFieldName write FFieldName;
    /// <summary>Values selected in the report filter area. All allowed if empty.</summary>
    property FilterValues: TStringList read FFilterValues write SetFilterValues;
    /// <summary>Settings that filter row and column axis items by caption.</summary>
    property LabelFilter: TPivotLabelFilter read FLabelFilter;
    /// <summary>Whether to show aggregates as they are or convert to percent of total, running total or rank.</summary>
    property ShowAs: TPivotShowAs read FShowAs write FShowAs default psNormal;
    /// <summary>Whether and in which direction row and column items are sorted: by caption or the aggregate of SortMeasure.</summary>
    property SortKind: TPivotSortKind read FSortKind write FSortKind default pskNone;
    /// <summary>Measure index used as the basis when pskValueAsc/pskValueDesc.</summary>
    property SortMeasure: Integer read FSortMeasure write FSortMeasure default 0;
    /// <summary>Settings keeping the top or bottom items of row and column axes by measure aggregate.</summary>
    property TopFilter: TPivotTopFilter read FTopFilter;
    /// <summary>Places row and column axis subtotals before or after the lower items, or hides them.</summary>
    property TotalPosition: TPivotTotalPosition read FTotalPosition write FTotalPosition default ptpBottom;
    /// <summary>Settings that filter row and column axis items by the aggregate of a given measure.</summary>
    property ValueFilter: TPivotValueFilter read FValueFilter;
  end;

  /// <summary>Manages the settings of fields to place on the pivot, in collection order.</summary>
  TPivotFields = class(TOwnedCollection)
  private
    FOnRemoving: TNotifyEvent;
    function  GetItem(AIndex: Integer): TPivotField;
    procedure SetItem(AIndex: Integer; const AValue: TPivotField);
  protected
    procedure Notify(AItem: TCollectionItem; AAction: TCollectionNotification); override;
  public
    /// <summary>
    ///   Raised just before a field leaves the collection (Sender is the leaving field). The engine uses it to discard
    ///   computed results pointing at that field.
    /// </summary>
    property OnRemoving: TNotifyEvent read FOnRemoving write FOnRemoving;
    constructor Create(AOwner: TPersistent);
    /// <summary>Adds a new field.</summary>
    function  Add: TPivotField;
    /// <summary>Returns the fields of the given area in collection order.</summary>
    function  FieldsInArea(AArea: TPivotArea): TArray<TPivotField>;
    /// <summary>Accesses a pivot field by 0-based index in collection order.</summary>
    property Items[AIndex: Integer]: TPivotField read GetItem write SetItem; default;
  end;

  /// <summary>
  ///   Interface of a memory source filled from code. Lets the implementation be handled with only this interface,
  ///   without holding it in a class variable.
  /// </summary>
  IPivotArraySource = interface(IPivotDataSource)
    ['{A2D74B19-6E38-4F5C-8B0D-15E9C3A7462F}']
    /// <summary>Adds one row. Exception if the number of values differs from the number of fields.</summary>
    /// <param name="AValues">Values in field order. May be NULL</param>
    /// <exception cref="EPivotError">The number of values differs from the number of fields</exception>
    procedure AddRow(const AValues: array of Variant);
  end;

  /// <summary>Memory source filled from code. Used for tests and simple purposes.</summary>
  TPivotArraySource = class(TInterfacedObject, IPivotDataSource, IPivotArraySource)
  private
    FFields: TArray<TPivotSourceField>;
    FRows: TList<TArray<Variant>>;
  public
    constructor Create(const AFields: TArray<TPivotSourceField>);
    destructor Destroy; override;
    /// <summary>Copies values given in field order and appends a row. Raises EPivotError if the count differs from the number of fields.</summary>
    procedure AddRow(const AValues: array of Variant);
    /// <summary>Returns the number of source fields given when the source was made.</summary>
    function  FieldCount: Integer;
    /// <summary>Gets source field information by 0-based index. Returns a default record if out of range.</summary>
    function  Field(AIndex: Integer): TPivotSourceField;
    /// <summary>Finds the 0-based index of the first source field whose name matches case-insensitively. -1 if none.</summary>
    function  IndexOfField(const AName: string): Integer;
    /// <summary>Returns the number of rows added to the source.</summary>
    function  RowCount: Integer;
    /// <summary>Gets a stored value by 0-based row and field index. Returns Null if out of range.</summary>
    /// <remarks>Warning: out of range and a stored Null cannot be told apart by the return value.</remarks>
    function  GetValue(ARow, AField: Integer): Variant;
  end;

/// <summary>Helper making field information records concisely.</summary>
function PivotField(const AName: string; AKind: TPivotFieldKind;
  const ACaption: string = ''): TPivotSourceField;

/// <summary>Creates an array source and returns it as an interface.</summary>
/// <param name="AFields">Field layout</param>
/// <returns>An empty array source</returns>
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
