/// <summary>
///   Grid selection model. Keeps the selection as a list of rectangular ranges that do not overlap.
/// </summary>
/// <remarks>
///   Putting cells one by one into a hash would create (rows × columns) entries for one select-all. 100,000 rows with
///   20 columns is 2 million. With ranges, select-all is one rectangle.
///
///   It is pure logic with no VCL dependency, so it was taken out of <c>Vcl.Grid</c>.
/// </remarks>
unit Vcl.GridSelection;

interface

{$REGION 'uses'}
uses
  System.Generics.Collections;
{$ENDREGION}

type
  /// <summary>Cell coordinates (Col, Row).</summary>
  TCellCoord = record
    Col: Integer;
    Row: Integer;
    class function Create(ACol, ARow: Integer): TCellCoord; static;
    /// <summary>Restores the column from the upper 32 bits and the row from the lower 32 bits of a 64-bit key.</summary>
    class function FromKey(AKey: Int64): TCellCoord; static; inline;
    /// <summary>Makes a key holding the column in the upper 32 bits and the row in the lower 32 bits.</summary>
    function ToKey: Int64; inline;
  end;

  /// <summary>Rectangular cell range. All four edges are inclusive (Right/Bottom are selected too).</summary>
  TGridRange = record
    Left: Integer;
    Top: Integer;
    Right: Integer;
    Bottom: Integer;

    /// <summary>Creates a range. Normalizes even if left/right or top/bottom come in reversed.</summary>
    /// <param name="ALeft">One column.</param>
    /// <param name="ATop">One row.</param>
    /// <param name="ARight">The other column.</param>
    /// <param name="ABottom">The other row.</param>
    /// <returns>Normalized range.</returns>
    class function Create(ALeft, ATop, ARight, ABottom: Integer): TGridRange; static;

    /// <summary>A range of one cell.</summary>
    /// <param name="ACol">Column.</param>
    /// <param name="ARow">Row.</param>
    /// <returns>1 × 1 range.</returns>
    class function Cell(ACol, ARow: Integer): TGridRange; static;

    /// <summary>A range containing nothing.</summary>
    /// <returns>Empty range.</returns>
    class function Empty: TGridRange; static;

    /// <summary>Returns True if the given cell is inside the range, edges included.</summary>
    function Contains(ACol, ARow: Integer): Boolean; inline;
    /// <summary>Returns True if the given row is within the top and bottom edges. Edge rows are included.</summary>
    /// <remarks>Warning: returns True if the row is within the top and bottom edges even when the left/right edges are reversed and the range is empty.</remarks>
    function IntersectsRow(ARow: Integer): Boolean; inline;
    /// <summary>Returns True if the two ranges share at least one cell, edges included. False if either is empty.</summary>
    function Intersects(const AOther: TGridRange): Boolean;
    /// <summary>Returns True if the right edge is less than the left or the bottom edge is less than the top.</summary>
    function IsEmpty: Boolean; inline;
    /// <summary>Returns the total cell count of the rectangular range, edges included. 0 for an empty range.</summary>
    /// <remarks>Warning: with overflow checking off, a wrong value can be returned when the cell count exceeds the Integer range.</remarks>
    function CellCount: Integer; inline;
  end;

  /// <summary>
  ///   Grid selection state. Kept as a list of non-overlapping rectangular ranges.
  /// </summary>
  /// <remarks>
  ///   Warning: invariant — the ranges in the list do not overlap. It holds by itself because <c>AddRange</c>
  ///   first subtracts the new range from the existing ones. So <c>CellCount</c> can be computed as the sum of areas
  ///   (nothing is counted twice).
  ///
  ///   Coordinates are view indexes — their meaning changes when sort or filter changes, so the grid clears the
  ///   selection. They are not data indexes.
  /// </remarks>
  TGridSelection = class
  private
    FRanges: TList<TGridRange>;
    function  GetRange(AIndex: Integer): TGridRange;
    function  GetRangeCount: Integer;
    /// Cuts out of all existing ranges the part covered by ARange.
    procedure SubtractFromAll(const ARange: TGridRange);
    /// Merges adjacent or containing ranges to keep the count low.
    procedure Coalesce;
  public
    constructor Create;
    destructor Destroy; override;

    /// <summary>Clears the whole selection.</summary>
    procedure Clear;

    /// <summary>Discards the existing selection and selects one range only.</summary>
    /// <param name="ARange">Range to select. If empty, only clears the selection.</param>
    procedure SelectRange(const ARange: TGridRange);

    /// <summary>Adds a range to the selection. Overlapping parts are not duplicated.</summary>
    /// <param name="ARange">Range to add. Does nothing if empty.</param>
    procedure AddRange(const ARange: TGridRange);

    /// <summary>Removes a range from the selection. A straddling range is split into at most four pieces.</summary>
    /// <param name="ARange">Range to remove.</param>
    procedure RemoveRange(const ARange: TGridRange);

    /// <summary>Toggles one cell between selected and unselected.</summary>
    /// <param name="ACol">Column.</param>
    /// <param name="ARow">Row.</param>
    procedure ToggleCell(ACol, ARow: Integer);

    /// <summary>Whether the cell is selected.</summary>
    /// <param name="ACol">Column.</param>
    /// <param name="ARow">Row.</param>
    /// <returns>True if selected.</returns>
    function Contains(ACol, ARow: Integer): Boolean;

    /// <summary>Number of selected cells. Ranges do not overlap, so it is the sum of areas.</summary>
    /// <returns>Cell count. 0 if nothing is selected.</returns>
    function CellCount: Integer;

    /// <summary>Smallest rectangle enclosing the whole selection.</summary>
    /// <returns>Empty range if nothing is selected.</returns>
    function Bounds: TGridRange;

    /// <summary>Expands all selected cells into a coordinate array.</summary>
    /// <remarks>
    ///   Warning: the cost is proportional to the number of selected cells. Calling it with everything selected makes
    ///   a large array, so if you can work by range it is better to iterate <c>Ranges</c> directly.
    /// </remarks>
    /// <returns>Selected cell coordinates. Length 0 if nothing is selected.</returns>
    function ToArray: TArray<TCellCoord>;

    /// <summary>Number of rectangular ranges forming the selection.</summary>
    property RangeCount: Integer read GetRangeCount;

    /// <summary>The rectangular ranges forming the selection.</summary>
    property Ranges[AIndex: Integer]: TGridRange read GetRange;
  end;

implementation

{$REGION 'uses'}
uses
  System.Math;
{$ENDREGION}

{$REGION 'TCellCoord'}

class function TCellCoord.Create(ACol, ARow: Integer): TCellCoord;
begin
  Result.Col := ACol;
  Result.Row := ARow;
end;

class function TCellCoord.FromKey(AKey: Int64): TCellCoord;
begin
  Result.Col := Integer(AKey shr 32);
  Result.Row := Integer(Cardinal(AKey));
end;

function TCellCoord.ToKey: Int64;
begin
  Result := (Int64(Col) shl 32) or Cardinal(Row);
end;

{$ENDREGION}

{$REGION 'TGridRange'}

class function TGridRange.Cell(ACol, ARow: Integer): TGridRange;
begin
  Result.Left := ACol;
  Result.Top := ARow;
  Result.Right := ACol;
  Result.Bottom := ARow;
end;

class function TGridRange.Create(ALeft, ATop, ARight, ABottom: Integer): TGridRange;
begin
  Result.Left := System.Math.Min(ALeft, ARight);
  Result.Right := System.Math.Max(ALeft, ARight);
  Result.Top := System.Math.Min(ATop, ABottom);
  Result.Bottom := System.Math.Max(ATop, ABottom);
end;

class function TGridRange.Empty: TGridRange;
begin
  { 좌 > 우 로 두어 IsEmpty 가 참이 되게 한다. }
  Result.Left := 0;
  Result.Top := 0;
  Result.Right := -1;
  Result.Bottom := -1;
end;

function TGridRange.CellCount: Integer;
begin
  if IsEmpty then
  begin
    Exit(0);
  end;

  Result := (Right - Left + 1) * (Bottom - Top + 1);
end;

function TGridRange.Contains(ACol, ARow: Integer): Boolean;
begin
  Result := (ACol >= Left) and (ACol <= Right) and (ARow >= Top) and (ARow <= Bottom);
end;

function TGridRange.Intersects(const AOther: TGridRange): Boolean;
begin
  if IsEmpty or AOther.IsEmpty then
  begin
    Exit(False);
  end;

  Result := (AOther.Left <= Right) and (AOther.Right >= Left) and
    (AOther.Top <= Bottom) and (AOther.Bottom >= Top);
end;

function TGridRange.IntersectsRow(ARow: Integer): Boolean;
begin
  Result := (ARow >= Top) and (ARow <= Bottom);
end;

function TGridRange.IsEmpty: Boolean;
begin
  Result := (Right < Left) or (Bottom < Top);
end;

{$ENDREGION}

{$REGION 'TGridSelection'}

constructor TGridSelection.Create;
begin
  inherited Create;

  FRanges := TList<TGridRange>.Create;
end;

destructor TGridSelection.Destroy;
begin
  FRanges.Free;

  inherited Destroy;
end;

procedure TGridSelection.AddRange(const ARange: TGridRange);
begin
  if ARange.IsEmpty then
  begin
    Exit;
  end;

  { 겹치는 부분을 먼저 잘라내야 목록이 disjoint 로 유지된다. }
  SubtractFromAll(ARange);
  FRanges.Add(ARange);
  Coalesce;
end;

function TGridSelection.Bounds: TGridRange;
begin
  if FRanges.Count = 0 then
  begin
    Exit(TGridRange.Empty);
  end;

  Result := FRanges[0];

  for var I := 1 to FRanges.Count - 1 do
  begin
    var LR := FRanges[I];
    Result.Left := System.Math.Min(Result.Left, LR.Left);
    Result.Top := System.Math.Min(Result.Top, LR.Top);
    Result.Right := System.Math.Max(Result.Right, LR.Right);
    Result.Bottom := System.Math.Max(Result.Bottom, LR.Bottom);
  end;
end;

function TGridSelection.CellCount: Integer;
begin
  Result := 0;

  for var I := 0 to FRanges.Count - 1 do
  begin
    Result := Result + FRanges[I].CellCount;
  end;
end;

procedure TGridSelection.Clear;
begin
  FRanges.Clear;
end;

procedure TGridSelection.Coalesce;
begin
  { 세로로 맞닿고 좌우가 같은 범위, 가로로 맞닿고 상하가 같은 범위를 합친다.
    쪼개기를 반복해도 범위 수가 늘어나기만 하는 것을 막는 최소한의 정리다. }
  var LMerged := True;

  while LMerged do
  begin
    LMerged := False;

    for var I := 0 to FRanges.Count - 2 do
    begin
      for var J := I + 1 to FRanges.Count - 1 do
      begin
        var LA := FRanges[I];
        var LB := FRanges[J];

        var LVertical := (LA.Left = LB.Left) and (LA.Right = LB.Right) and
          ((LA.Bottom + 1 = LB.Top) or (LB.Bottom + 1 = LA.Top));
        var LHorizontal := (LA.Top = LB.Top) and (LA.Bottom = LB.Bottom) and
          ((LA.Right + 1 = LB.Left) or (LB.Right + 1 = LA.Left));

        if LVertical or LHorizontal then
        begin
          FRanges[I] := TGridRange.Create(
            System.Math.Min(LA.Left, LB.Left), System.Math.Min(LA.Top, LB.Top),
            System.Math.Max(LA.Right, LB.Right), System.Math.Max(LA.Bottom, LB.Bottom));
          FRanges.Delete(J);
          LMerged := True;

          Break;
        end;
      end;

      if LMerged then
      begin
        Break;
      end;
    end;
  end;
end;

function TGridSelection.Contains(ACol, ARow: Integer): Boolean;
begin
  for var I := 0 to FRanges.Count - 1 do
  begin
    if FRanges[I].Contains(ACol, ARow) then
    begin
      Exit(True);
    end;
  end;

  Result := False;
end;

function TGridSelection.GetRange(AIndex: Integer): TGridRange;
begin
  if (AIndex < 0) or (AIndex >= FRanges.Count) then
  begin
    Exit(TGridRange.Empty);
  end;

  Result := FRanges[AIndex];
end;

function TGridSelection.GetRangeCount: Integer;
begin
  Result := FRanges.Count;
end;

procedure TGridSelection.RemoveRange(const ARange: TGridRange);
begin
  if ARange.IsEmpty then
  begin
    Exit;
  end;

  SubtractFromAll(ARange);
  Coalesce;
end;

procedure TGridSelection.SelectRange(const ARange: TGridRange);
begin
  FRanges.Clear;

  if not ARange.IsEmpty then
  begin
    FRanges.Add(ARange);
  end;
end;

procedure TGridSelection.SubtractFromAll(const ARange: TGridRange);
begin
  { 걸치는 범위를 위/아래/왼/오 최대 네 조각으로 쪼갠다. 쪼갠 조각은 원본과 ARange 어디에도
    겹치지 않으므로 disjoint 불변식이 유지된다. }
  for var I := FRanges.Count - 1 downto 0 do
  begin
    var LR := FRanges[I];

    if not LR.Intersects(ARange) then
    begin
      Continue;
    end;

    FRanges.Delete(I);

    { 위 조각 }
    if LR.Top < ARange.Top then
    begin
      FRanges.Add(TGridRange.Create(LR.Left, LR.Top, LR.Right, ARange.Top - 1));
    end;

    { 아래 조각 }
    if LR.Bottom > ARange.Bottom then
    begin
      FRanges.Add(TGridRange.Create(LR.Left, ARange.Bottom + 1, LR.Right, LR.Bottom));
    end;

    { 가운데 띠에서 왼쪽·오른쪽 조각 — 위/아래 조각과 겹치지 않도록 행을 좁힌다. }
    var LMidTop := System.Math.Max(LR.Top, ARange.Top);
    var LMidBottom := System.Math.Min(LR.Bottom, ARange.Bottom);

    if LMidTop <= LMidBottom then
    begin
      if LR.Left < ARange.Left then
      begin
        FRanges.Add(TGridRange.Create(LR.Left, LMidTop, ARange.Left - 1, LMidBottom));
      end;

      if LR.Right > ARange.Right then
      begin
        FRanges.Add(TGridRange.Create(ARange.Right + 1, LMidTop, LR.Right, LMidBottom));
      end;
    end;
  end;
end;

function TGridSelection.ToArray: TArray<TCellCoord>;
begin
  SetLength(Result, CellCount);
  var LIndex := 0;

  for var I := 0 to FRanges.Count - 1 do
  begin
    var LR := FRanges[I];

    for var R := LR.Top to LR.Bottom do
    begin
      for var C := LR.Left to LR.Right do
      begin
        Result[LIndex] := TCellCoord.Create(C, R);
        Inc(LIndex);
      end;
    end;
  end;
end;

procedure TGridSelection.ToggleCell(ACol, ARow: Integer);
begin
  if Contains(ACol, ARow) then
  begin
    RemoveRange(TGridRange.Cell(ACol, ARow));
  end
  else
  begin
    AddRange(TGridRange.Cell(ACol, ARow));
  end;
end;

{$ENDREGION}

end.
