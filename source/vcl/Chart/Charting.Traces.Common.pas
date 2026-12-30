/// <summary>Input cleanup and hierarchy building helpers shared by trace renderers.
/// If each renderer copied the same defensive code (filtering NaN and infinity, converting number values to integers,
/// building a tree from parent numbers), one day only one copy would be fixed, so it is kept here in one place.</summary>
unit Charting.Traces.Common;

interface

{$REGION 'uses'}
uses
  Charting.Types,
  Charting.Scale,
  Vcl.Canvas;
{$ENDREGION}

const
  /// <summary>Upper limit when inferring a count from number values (node and category numbers).
  /// Warning: input comes from JSON, so numbers larger than this are discarded so that one absurdly large number does
  /// not cause a huge array allocation.</summary>
  MAX_INDEX_COUNT = 10000;

/// <summary>True if neither NaN nor infinity.</summary>
function IsFinite(AValue: Double): Boolean; inline;

/// <summary>Converts a floating-point value used as a number into an integer. -1 if NaN, infinity or outside the
/// Integer range.</summary>
/// <remarks>Warning: Round raises EInvalidOp for NaN, infinity and out-of-range values: number values must be
/// converted with this.</remarks>
function IndexFromValue(AValue: Double): Integer;

/// <summary>Returns only the values excluding NaN and infinity, in order.</summary>
/// <remarks>Use before computations where one NaN spoils the whole result, such as sorting, quantiles and
/// KDE.</remarks>
function FiniteValues(const AValues: TArray<Double>): TArray<Double>;

/// <summary>Minimum and maximum of the finite values among the first ACount (all if negative). False if there is no
/// finite value at all.</summary>
function FiniteRange(const AValues: TArray<Double>; ACount: Integer; out AMin, AMax: Double): Boolean;

/// <summary>Turns a parent number array (X) into an integer parent array. -1 (root) if itself, outside [0, N) or
/// NaN.</summary>
function ParentIndices(const AParents: TArray<Double>): TArray<Integer>;

/// <summary>Makes per-node child lists from a parent array. Children are in ascending number order.</summary>
/// <remarks>The counts are counted first and allocated at once: appending children one by one gives quadratic copying
/// for a parent with many children.</remarks>
function ChildLists(const AParents: TArray<Integer>): TArray<TArray<Integer>>;

/// <summary>Returns the nodes reached breadth-first from the roots (parent -1) in top→bottom order.</summary>
/// <remarks>Nodes in a cycle are not reached from any root, so they drop out. Going from the back, children come
/// before parents.</remarks>
function TreeOrder(const AParents: TArray<Integer>; const AChildren: TArray<TArray<Integer>>): TArray<Integer>;

/// <summary>Number of columns of a Z grid: counts only columns present in all rows (the length of the shortest row
/// for ragged rows).</summary>
function GridColumns(const AZ: TArray<TArray<Double>>): Integer;

/// <summary>The range one grid axis (X for columns, Y for rows) occupies in data coordinates. ALo is the end on the
/// side of the first cell (index 0): if the coordinates are descending, ALo is greater than AHi.</summary>
/// <param name="ACoords">Axis coordinates (X or Y). If a used coordinate has NaN or infinity, it is treated as having
/// no coordinates.</param>
/// <param name="ACount">Number of cells (or grid points) of that axis.</param>
/// <param name="ACells">If True, cells are painted as in a heatmap: by the Plotly rule, ACount coordinates are cell
/// centers and ACount+1 are cell boundaries. With centers, the outer cells are widened by half the neighbor spacing,
/// and without coordinates the index is the center ([-0.5, N-0.5]).
/// If False, the coordinates are the grid points themselves as in a contour ([C0, C(N-1)], [0, N-1] without
/// coordinates).</param>
/// <remarks>Warning: the renderer and the pipeline's autorange must use this one only: if the two measure separately,
/// cells are off by half a cell or cut off.</remarks>
procedure GridAxisExtent(const ACoords: TArray<Double>; ACount: Integer; ACells: Boolean; out ALo, AHi: Double);

/// <summary>How many px on screen the minimum adjacent spacing of a position array is: the basis of bar and candle
/// width. 0 if it cannot be measured.</summary>
/// <remarks>Warning: on a log axis Map(0) is NaN, so it cannot be measured as "Map(interval) - Map(0)".
/// Then the smallest screen spacing of neighboring positions is used.</remarks>
function BandPx(const AScale: TChartScale; const APositions: TArray<Double>; ACount: Integer): Single;

/// <summary>Screen coordinate of the reference value ABase. If ABase cannot be drawn (0 or negative, as on a log
/// axis), the axis start position.</summary>
function BaselinePx(const AScale: TChartScale; ABase: Double): Single;

/// <summary>Draws the circumference of a circle of radius AR with a line (an arc path, not a polygon
/// approximation).</summary>
procedure StrokeCircle(const ACanvas: TCanvasBase; ACx, ACy, AR: Single; AColor: TChartColor; AWidth: Single);

implementation

{$REGION 'uses'}
uses
  System.Math,
  Charting.Stats;
{$ENDREGION}

function IsFinite(AValue: Double): Boolean;
begin
  Result := not (IsNan(AValue) or IsInfinite(AValue));
end;

function IndexFromValue(AValue: Double): Integer;
begin
  if (not IsFinite(AValue)) or (Abs(AValue) > MaxInt) then
  begin
    Exit(-1);
  end;

  Result := Round(AValue);
end;

function FiniteValues(const AValues: TArray<Double>): TArray<Double>;
begin
  SetLength(Result, Length(AValues));
  var LN := 0;
  for var LV in AValues do
  begin
    if IsFinite(LV) then
    begin
      Result[LN] := LV;
      Inc(LN);
    end;
  end;

  SetLength(Result, LN);
end;

function FiniteRange(const AValues: TArray<Double>; ACount: Integer; out AMin, AMax: Double): Boolean;
begin
  var LN := ACount;
  if (LN < 0) or (LN > Length(AValues)) then
  begin
    LN := Length(AValues);
  end;

  AMin := Infinity;
  AMax := NegInfinity;
  Result := False;
  for var I := 0 to LN - 1 do
  begin
    var LV := AValues[I];
    if IsFinite(LV) then
    begin
      AMin := Min(AMin, LV);
      AMax := Max(AMax, LV);
      Result := True;
    end;
  end;

  if not Result then
  begin
    AMin := 0;
    AMax := 0;
  end;
end;

function ParentIndices(const AParents: TArray<Double>): TArray<Integer>;
begin
  var LN := Length(AParents);
  SetLength(Result, LN);
  for var I := 0 to LN - 1 do
  begin
    var LP := IndexFromValue(AParents[I]);
    if (LP < 0) or (LP >= LN) or (LP = I) then
    begin
      LP := -1;
    end;

    Result[I] := LP;
  end;
end;

function ChildLists(const AParents: TArray<Integer>): TArray<TArray<Integer>>;
begin
  var LN := Length(AParents);
  SetLength(Result, LN);
  var LCount: TArray<Integer>;
  SetLength(LCount, LN);
  for var I := 0 to LN - 1 do
  begin
    var LP := AParents[I];
    if (LP >= 0) and (LP < LN) then
    begin
      Inc(LCount[LP]);
    end;
  end;

  for var I := 0 to LN - 1 do
  begin
    SetLength(Result[I], LCount[I]);
    LCount[I] := 0;
  end;

  for var I := 0 to LN - 1 do
  begin
    var LP := AParents[I];
    if (LP >= 0) and (LP < LN) then
    begin
      Result[LP][LCount[LP]] := I;
      Inc(LCount[LP]);
    end;
  end;
end;

function TreeOrder(const AParents: TArray<Integer>; const AChildren: TArray<TArray<Integer>>): TArray<Integer>;
begin
  var LN := Length(AParents);
  SetLength(Result, LN);
  var LTail := 0;
  for var I := 0 to LN - 1 do
  begin
    if AParents[I] < 0 then
    begin
      Result[LTail] := I;
      Inc(LTail);
    end;
  end;

  // 고리가 없으면 각 노드는 부모에게서 한 번만 들어오므로 LTail 은 LN 을 넘지 않는다.
  var LHead := 0;
  while LHead < LTail do
  begin
    for var LKid in AChildren[Result[LHead]] do
    begin
      Result[LTail] := LKid;
      Inc(LTail);
    end;

    Inc(LHead);
  end;

  SetLength(Result, LTail);
end;

function GridColumns(const AZ: TArray<TArray<Double>>): Integer;
begin
  if Length(AZ) = 0 then
  begin
    Exit(0);
  end;

  Result := Length(AZ[0]);
  for var R := 1 to High(AZ) do
  begin
    Result := Min(Result, Length(AZ[R]));
  end;
end;

procedure GridAxisExtent(const ACoords: TArray<Double>; ACount: Integer; ACells: Boolean; out ALo, AHi: Double);

  // 앞 AN 개 좌표가 모두 유한한지.
  function AllFinite(AN: Integer): Boolean;
  begin
    for var I := 0 to AN - 1 do
    begin
      if not IsFinite(ACoords[I]) then
      begin
        Exit(False);
      end;
    end;

    Result := True;
  end;

begin
  var LN := Max(ACount, 0);
  if not ACells then
  begin
    if (LN > 0) and (Length(ACoords) >= LN) and AllFinite(LN) then
    begin
      ALo := ACoords[0];
      AHi := ACoords[LN - 1];
    end
    else
    begin
      ALo := 0;
      AHi := Max(LN - 1, 0);
    end;

    Exit;
  end;

  if (LN > 0) and (Length(ACoords) = LN + 1) and AllFinite(LN + 1) then
  begin
    ALo := ACoords[0];
    AHi := ACoords[LN];
    Exit;
  end;

  if (LN > 0) and (Length(ACoords) >= LN) and AllFinite(LN) then
  begin
    if LN = 1 then
    begin
      ALo := ACoords[0] - 0.5;
      AHi := ACoords[0] + 0.5;
    end
    else
    begin
      ALo := ACoords[0] - (ACoords[1] - ACoords[0]) * 0.5;
      AHi := ACoords[LN - 1] + (ACoords[LN - 1] - ACoords[LN - 2]) * 0.5;
    end;

    Exit;
  end;

  ALo := -0.5;
  AHi := LN - 0.5;
end;

function BandPx(const AScale: TChartScale; const APositions: TArray<Double>; ACount: Integer): Single;
begin
  var LN := ACount;
  if (LN < 0) or (LN > Length(APositions)) then
  begin
    LN := Length(APositions);
  end;

  Result := Abs(AScale.Map(MinAdjacentSpacing(APositions, LN)) - AScale.Map(0));
  if IsFinite(Result) then
  begin
    Exit;
  end;

  Result := 0;
  var LPrev: Single := NaN;
  for var I := 0 to LN - 1 do
  begin
    var LPx := AScale.Map(APositions[I]);
    if not IsFinite(LPx) then
    begin
      Continue;
    end;

    var LDelta := Abs(LPx - LPrev);
    if IsFinite(LDelta) and (LDelta > 0) and ((Result = 0) or (LDelta < Result)) then
    begin
      Result := LDelta;
    end;

    LPrev := LPx;
  end;
end;

function BaselinePx(const AScale: TChartScale; ABase: Double): Single;
begin
  Result := AScale.Map(ABase);
  if not IsFinite(Result) then
  begin
    Result := AScale.Map(AScale.DomainMin);
  end;
end;

procedure StrokeCircle(const ACanvas: TCanvasBase; ACx, ACy, AR: Single; AColor: TChartColor; AWidth: Single);
begin
  ACanvas.BeginPath;
  ACanvas.PathArc(ACx, ACy, AR, 0, 2 * Pi);
  ACanvas.StrokePath(AColor, AWidth);
end;

end.
