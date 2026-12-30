/// <summary>
///   General array-based export source. Receives column names + rows (TArray&lt;TArray&lt;string&gt;&gt;) as they
///   are. Grids and query results only need to pass arrays, and there is no external dependency.
///   The wrapper that exports only a row range of another source (TRangeExportSource) is also here.
/// </summary>
unit Data.Export.Source;

interface

{$REGION 'uses'}
uses
  Data.Export.Types;
{$ENDREGION}

type
  /// <summary>Array-based IExportSource implementation.</summary>
  TArrayExportSource = class(TInterfacedObject, IExportSource)
  strict private
    FColumns: TArray<string>;
    FCursor: Integer;
    FNullMarker: string;
    FRows: TArray<TArray<string>>;
    FTypes: TArray<TExportColType>;
  public
    /// <summary>
    ///   Creates. If ATypes is nil, all columns are regarded as ectText.
    ///   A value equal to ANullMarker is treated as NULL (default EXPORT_NULL).
    /// </summary>
    constructor Create(const AColumns: TArray<string>; const ARows: TArray<TArray<string>>;
      const ATypes: TArray<TExportColType> = nil; const ANullMarker: string = EXPORT_NULL);

    /// <summary>Returns the number of columns.</summary>
    function  ColumnCount: Integer;
    /// <summary>Column name at the index. An empty string if out of range.</summary>
    function  ColumnName(AIndex: Integer): string;
    /// <summary>Column kind at the index. ectText if there is no kind array or it is out of range.</summary>
    function  ColumnType(AIndex: Integer): TExportColType;
    function  MoveNext: Boolean;
    /// <summary>Value at the index of the current row. An empty string if the cursor is outside the rows or out of
/// range.</summary>
    function  Value(AIndex: Integer): string;
    /// <summary>True if the current row's value equals the NULL marker or is out of range.</summary>
    function  IsNull(AIndex: Integer): Boolean;
    /// <summary>Moves the cursor back before the first row.</summary>
    procedure Reset;
  end;

  /// <summary>
  ///   Source wrapper that exports only a row range of another source and reports progress. Columns and values
  ///   are those of the inner source.
  /// </summary>
  TRangeExportSource = class(TInterfacedObject, IExportSource)
  strict private
    FCount: Integer;
    FDone: Integer;
    FFrom: Integer;
    FInner: IExportSource;
    FLastPercent: Integer;
    FSkipped: Integer;

    FOnProgress: TExportProgressProc;
  public
    /// <summary>Creates a row range wrapper.</summary>
    /// <param name="AInner">Source to wrap.</param>
    /// <param name="AFrom">Number of leading rows to skip (0-based start row). Negative is 0.</param>
    /// <param name="ACount">Maximum number of rows to export. Negative means to the end.</param>
    /// <param name="AOnProgress">
    ///   Progress callback (may be nil). If <c>ACount</c> is negative the total row count is unknown, so it is not
    ///   called.
    /// </param>
    /// <remarks>
    ///   Warning: called only when the percentage changes — if the receiver is a window that runs the message
    ///   pump each time, merely calling it for every row makes the export several times slower.
    /// </remarks>
    constructor Create(const AInner: IExportSource; AFrom, ACount: Integer;
      const AOnProgress: TExportProgressProc = nil);

    /// <summary>Returns the number of columns of the inner source.</summary>
    function  ColumnCount: Integer;
    /// <summary>Returns the column name of the inner source.</summary>
    function  ColumnName(AIndex: Integer): string;
    /// <summary>Returns the column kind of the inner source.</summary>
    function  ColumnType(AIndex: Integer): TExportColType;
    /// <summary>Uses the inner source's NULL determination as is.</summary>
    function  IsNull(AIndex: Integer): Boolean;
    function  MoveNext: Boolean;
    /// <summary>Rewinds the inner source and resets the row count and progress state.</summary>
    procedure Reset;
    /// <summary>Returns the current row value of the inner source.</summary>
    function  Value(AIndex: Integer): string;
  end;

implementation

{$REGION 'TRangeExportSource'}

constructor TRangeExportSource.Create(const AInner: IExportSource; AFrom, ACount: Integer;
  const AOnProgress: TExportProgressProc);
begin
  inherited Create;

  FInner := AInner;
  FFrom := AFrom;
  if FFrom < 0 then
  begin
    FFrom := 0;
  end;

  FCount := ACount;
  FOnProgress := AOnProgress;
  FLastPercent := -1;
end;

function TRangeExportSource.ColumnCount: Integer;
begin
  Result := FInner.ColumnCount;
end;

function TRangeExportSource.ColumnName(AIndex: Integer): string;
begin
  Result := FInner.ColumnName(AIndex);
end;

function TRangeExportSource.ColumnType(AIndex: Integer): TExportColType;
begin
  Result := FInner.ColumnType(AIndex);
end;

function TRangeExportSource.IsNull(AIndex: Integer): Boolean;
begin
  Result := FInner.IsNull(AIndex);
end;

function TRangeExportSource.MoveNext: Boolean;
begin
  while FSkipped < FFrom do
  begin
    if not FInner.MoveNext then
    begin
      Exit(False);
    end;

    Inc(FSkipped);
  end;

  if (FCount >= 0) and (FDone >= FCount) then
  begin
    Exit(False);
  end;

  Result := FInner.MoveNext;
  if not Result then
  begin
    Exit;
  end;

  Inc(FDone);

  if Assigned(FOnProgress) and (FCount > 0) then
  begin
    var LPercent := FDone * 100 div FCount;
    if LPercent <> FLastPercent then
    begin
      FLastPercent := LPercent;
      FOnProgress(LPercent);
    end;
  end;
end;

procedure TRangeExportSource.Reset;
begin
  FInner.Reset;
  FDone := 0;
  FSkipped := 0;
  FLastPercent := -1;
end;

function TRangeExportSource.Value(AIndex: Integer): string;
begin
  Result := FInner.Value(AIndex);
end;

{$ENDREGION}

{$REGION 'TArrayExportSource'}

constructor TArrayExportSource.Create(const AColumns: TArray<string>; const ARows: TArray<TArray<string>>; const ATypes: TArray<TExportColType>; const ANullMarker: string);
begin
  inherited Create;
  FColumns := AColumns;
  FRows := ARows;
  FTypes := ATypes;
  FNullMarker := ANullMarker;
  FCursor := -1;
end;

function TArrayExportSource.ColumnCount: Integer;
begin
  Result := Length(FColumns);
end;

function TArrayExportSource.ColumnName(AIndex: Integer): string;
begin
  if (AIndex >= 0) and (AIndex < Length(FColumns)) then
    Result := FColumns[AIndex]
  else
    Result := '';
end;

function TArrayExportSource.ColumnType(AIndex: Integer): TExportColType;
begin
  if (AIndex >= 0) and (AIndex < Length(FTypes)) then
    Result := FTypes[AIndex]
  else
    Result := ectText;
end;

function TArrayExportSource.MoveNext: Boolean;
begin
  Inc(FCursor);
  Result := FCursor < Length(FRows);
end;

function TArrayExportSource.Value(AIndex: Integer): string;
begin
  if (FCursor >= 0) and (FCursor < Length(FRows)) and (AIndex >= 0) and (AIndex < Length(FRows[FCursor])) then
    Result := FRows[FCursor][AIndex]
  else
    Result := '';
end;

function TArrayExportSource.IsNull(AIndex: Integer): Boolean;
begin
  { 행/컬럼 범위를 벗어나거나 NULL 마커와 일치하면 NULL 로 본다. }
  if (FCursor < 0) or (FCursor >= Length(FRows)) then
  begin
    Exit(True);
  end;

  if (AIndex < 0) or (AIndex >= Length(FRows[FCursor])) then
  begin
    Exit(True);
  end;

  Result := FRows[FCursor][AIndex] = FNullMarker;
end;

procedure TArrayExportSource.Reset;
begin
  FCursor := -1;
end;

{$ENDREGION}

end.
