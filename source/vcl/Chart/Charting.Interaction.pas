/// <summary>Pure interaction computation: transforms axis ranges for zoom and pan. Independent of UI (unit
/// testable).</summary>
unit Charting.Interaction;

interface

{$REGION 'uses'}
uses
  Charting.Math3D;
{$ENDREGION}

type
  /// <summary>Axis domain range [Min, Max].</summary>
  TChartRange = record
    Min: Double;
    Max: Double;
  end;

  /// <summary>Precomputed domain→pixel transform: the hot loops (hover, highlight, drag search) build it once per
  /// trace to remove the axis selection branch and Log10 recomputation from the point loop. Non-positive values on a
  /// log axis return NaN: the same meaning as rendering (TChartLogScale.Map), so points not drawn are not hit
  /// targets.</summary>
  TChartAxisXform = record
    IsLog: Boolean;
    /// <summary>The domain Min if linear, Log10(Min) if log.</summary>
    Base: Double;
    /// <summary>1/span (log span for log). 0 for a degenerate domain.</summary>
    InvSpan: Double;
    PxBase: Single;
    /// <summary>Negative for the Y axis (bottom to top).</summary>
    PxSpan: Single;
    function Apply(AValue: Double): Single;
  end;

  /// <summary>Finds what is close to the cursor among the points of one trace. The points are split into groups, the
  /// range each group occupies is remembered, and groups far from the cursor are skipped: the result is the same as
  /// scanning all points.</summary>
  /// <remarks>The range is the value at creation. Create a new one every time the picture is redrawn.</remarks>
  TChartHitIndex = class
  private type
    TBlock = record
      First: Integer;
      Last: Integer;
      MinX: Double;
      MaxX: Double;
      MinY: Double;
      MaxY: Double;
      procedure Start(AFirst: Integer);
      procedure Take(AX, AY: Double);
      function ReachesX(const AXform: TChartAxisXform; APx, AFar: Single): Boolean;
      function ReachesY(const AXform: TChartAxisXform; APy, AFar: Single): Boolean;
    end;
  private
    FX: TArray<Double>;
    FY: TArray<Double>;
    FCount: Integer;
    { connected points. The line up to the first point of the next group is also within the range }
    FBlocks: TArray<TBlock>;
    { for scattered points, the cells of a grid. First..Last are positions in FOrder }
    FCells: TArray<TBlock>;
    FOrder: TArray<Integer>;
    procedure BuildCells;
    class function Reaches(const AXform: TChartAxisXform; AMin, AMax: Double; AAt, AFar: Single): Boolean; static;
  public
    constructor Create(const AX, AY: TArray<Double>);
    /// <summary>Whether it was built from these arrays.</summary>
    function IsOf(const AX, AY: TArray<Double>): Boolean;
    /// <summary>The point closest to the cursor. It is found only when the squared distance is ABest or less, and ABest
/// is then reduced.</summary>
    /// <returns>Number of the point (the later one on equal distance), -1 if none.</returns>
    function FindPoint(const AXform, AYform: TChartAxisXform; APx, APy: Single; var ABest: Single): Integer;
    /// <summary>The line joining two neighboring points that is closest to the cursor. The rules are the same as
/// FindPoint.</summary>
    /// <returns>Number of the line's first point, -1 if none.</returns>
    function FindSegment(const AXform, AYform: TChartAxisXform; APx, APy: Single; var ABest: Single): Integer;
    /// <summary>The point closest horizontally. It is found only when the distance is less than ABest.</summary>
    /// <returns>Number of the point (the earlier one on equal distance), -1 if none.</returns>
    function FindColumn(const AXform: TChartAxisXform; APx: Single; var ABest: Single): Integer;
  end;

/// <summary>Creates a [AMin, AMax] range record.</summary>
function MakeChartRange(AMin, AMax: Double): TChartRange;
/// <summary>Zoom with a fixed pivot (domain value). AFactor&lt;1 zooms in (narrows the range), &gt;1 zooms
/// out.</summary>
function ZoomRange(const ARange: TChartRange; APivot, AFactor: Double): TChartRange;
/// <summary>Translation in domain units (pan).</summary>
function PanRange(const ARange: TChartRange; ADelta: Double): TChartRange;
/// <summary>
///   Index of the point closest in pixels to (AMx, AMy). -1 if none is within AMaxDist pixels.
///   APxs/APys are the pixel coordinates of the points (NaN skipped).
/// </summary>
function NearestPoint(const APxs, APys: TArray<Single>; AMx, AMy, AMaxDist: Single): Integer;

// ───── 3D orbit camera (pure) ─────
/// <summary>Adds a delta (rad) to the azimuth.</summary>
function OrbitAzimuth(ACurrent, ADelta: Single): Single;
/// <summary>Adds a delta (rad) to the elevation, clamped to ±89° (avoids gimbal lock).</summary>
function OrbitElevation(ACurrent, ADelta: Single): Single;
/// <summary>Multiplies the camera distance by a factor, clamped to [0.2, 50] (wheel zoom).</summary>
function DollyDistance(ACurrent, AFactor: Single): Single;
/// <summary>Translates the camera target in the screen right/up plane by a screen drag (ADx,ADy pixels).
/// AScale is the pixel→world conversion (usually distance/view height). Returns the new target.</summary>
function PanTarget(const ATarget: TChartVec3; AAzimuth, AElevation, ADx, ADy, AScale: Single): TChartVec3;

implementation

{$REGION 'uses'}
uses
  System.Math;
{$ENDREGION}

const
  // 한 묶음의 점 수
  BLOCK_POINTS = 256;
  // 이보다 적으면 묶음만으로도 빠르다
  FEWEST_FOR_CELLS = 8192;

{$REGION 'TChartAxisXform'}
function TChartAxisXform.Apply(AValue: Double): Single;
begin
  if IsLog then
  begin
    if AValue <= 0 then
    begin
      Exit(NaN);   // 렌더와 동일 — 로그축의 비양수 점은 미렌더이므로 히트 제외
    end;

    Exit(PxBase + (Log10(AValue) - Base) * InvSpan * PxSpan);
  end;

  Result := PxBase + (AValue - Base) * InvSpan * PxSpan;
end;
{$ENDREGION}

{$REGION 'TChartHitIndex.TBlock'}
procedure TChartHitIndex.TBlock.Start(AFirst: Integer);
begin
  First := AFirst;
  Last := AFirst - 1;
  MinX := Infinity;
  MaxX := NegInfinity;
  MinY := Infinity;
  MaxY := NegInfinity;
end;

procedure TChartHitIndex.TBlock.Take(AX, AY: Double);
begin
  // NaN 은 견주면 거짓이라 들지 않는다
  if AX < MinX then
  begin
    MinX := AX;
  end;

  if AX > MaxX then
  begin
    MaxX := AX;
  end;

  if AY < MinY then
  begin
    MinY := AY;
  end;

  if AY > MaxY then
  begin
    MaxY := AY;
  end;
end;

function TChartHitIndex.TBlock.ReachesX(const AXform: TChartAxisXform; APx, AFar: Single): Boolean;
begin
  Result := Reaches(AXform, MinX, MaxX, APx, AFar);
end;

function TChartHitIndex.TBlock.ReachesY(const AXform: TChartAxisXform; APy, AFar: Single): Boolean;
begin
  Result := Reaches(AXform, MinY, MaxY, APy, AFar);
end;
{$ENDREGION}

{$REGION 'TChartHitIndex'}
constructor TChartHitIndex.Create(const AX, AY: TArray<Double>);
begin
  inherited Create;
  FX := AX;
  FY := AY;
  FCount := Min(Length(AX), Length(AY));
  SetLength(FBlocks, (FCount + BLOCK_POINTS - 1) div BLOCK_POINTS);
  for var I := 0 to High(FBlocks) do
  begin
    var LBlock: TBlock;
    LBlock.Start(I * BLOCK_POINTS);
    LBlock.Last := Min(LBlock.First + BLOCK_POINTS, FCount) - 1;
    for var J := LBlock.First to Min(LBlock.Last + 1, FCount - 1) do
    begin
      LBlock.Take(FX[J], FY[J]);
    end;

    FBlocks[I] := LBlock;
  end;

  if FCount >= FEWEST_FOR_CELLS then
  begin
    BuildCells;
  end;
end;

{ 묶음마다 그림의 넓은 자리를 차지하면(차례 없이 흩어진 점) 가까운 점끼리 다시 묶는다 }
procedure TChartHitIndex.BuildCells;
begin
  var LAll: TBlock;
  LAll.Start(0);
  for var I := 0 to High(FBlocks) do
  begin
    if FBlocks[I].MinX <= FBlocks[I].MaxX then
    begin
      LAll.Take(FBlocks[I].MinX, NaN);
      LAll.Take(FBlocks[I].MaxX, NaN);
    end;

    if FBlocks[I].MinY <= FBlocks[I].MaxY then
    begin
      LAll.Take(NaN, FBlocks[I].MinY);
      LAll.Take(NaN, FBlocks[I].MaxY);
    end;
  end;

  var LWidth := LAll.MaxX - LAll.MinX;
  var LHeight := LAll.MaxY - LAll.MinY;
  // 무한대가 섞였거나 한 줄로 놓였으면 격자를 만들 수 없다
  if not ((LWidth > 0) and (LWidth < Infinity) and (LHeight > 0) and (LHeight < Infinity)) then
  begin
    Exit;
  end;

  var LCovered: Double := 0;
  for var I := 0 to High(FBlocks) do
  begin
    if (FBlocks[I].MinX <= FBlocks[I].MaxX) and (FBlocks[I].MinY <= FBlocks[I].MaxY) then
    begin
      LCovered := LCovered + (FBlocks[I].MaxX - FBlocks[I].MinX) / LWidth * ((FBlocks[I].MaxY - FBlocks[I].MinY) / LHeight);
    end;
  end;

  // 차례로 놓인 선이면 묶음들의 넓이를 더해도 그림의 몇 배를 넘지 않는다
  if LCovered <= 8 then
  begin
    Exit;
  end;

  var LSide := Max(1, Round(Sqrt(FCount / BLOCK_POINTS)));
  var LCellOf: TArray<Integer>;
  var LStarts: TArray<Integer>;
  SetLength(LCellOf, FCount);
  SetLength(LStarts, LSide * LSide + 1);
  for var I := 0 to FCount - 1 do
  begin
    if IsNan(FX[I]) or IsNan(FY[I]) then
    begin
      LCellOf[I] := -1;
      Continue;
    end;

    LCellOf[I] := Min(LSide - 1, Trunc((FX[I] - LAll.MinX) / LWidth * LSide)) +
      LSide * Min(LSide - 1, Trunc((FY[I] - LAll.MinY) / LHeight * LSide));
    Inc(LStarts[LCellOf[I] + 1]);
  end;

  SetLength(FCells, LSide * LSide);
  for var I := 0 to High(FCells) do
  begin
    LStarts[I + 1] := LStarts[I + 1] + LStarts[I];
    FCells[I].Start(LStarts[I]);
  end;

  SetLength(FOrder, LStarts[LSide * LSide]);
  for var I := 0 to FCount - 1 do
  begin
    var LCell := LCellOf[I];
    if LCell >= 0 then
    begin
      Inc(FCells[LCell].Last);
      FOrder[FCells[LCell].Last] := I;
      FCells[LCell].Take(FX[I], FY[I]);
    end;
  end;
end;

function TChartHitIndex.IsOf(const AX, AY: TArray<Double>): Boolean;
begin
  // 배열을 쥐고 있으므로 같은 자리면 같은 배열이다
  Result := (Pointer(AX) = Pointer(FX)) and (Pointer(AY) = Pointer(FY)) and (Min(Length(AX), Length(AY)) = FCount);
end;

{ AMin..AMax 가 놓이는 픽셀이 AAt 에서 AFar 안에 드는가. 알 수 없으면 True }
class function TChartHitIndex.Reaches(const AXform: TChartAxisXform; AMin, AMax: Double; AAt, AFar: Single): Boolean;
begin
  if not (AMin <= AMax) then
  begin
    Exit(False);
  end;

  var LFrom := AXform.Apply(AMin);
  var LTo := AXform.Apply(AMax);
  // 로그 축의 0 이하처럼 자리가 없는 끝
  if IsNan(LFrom) or IsNan(LTo) then
  begin
    Exit(True);
  end;

  // 1 은 Single 의 어림을 넘는 여유
  Result := (Min(LFrom, LTo) - AFar - 1 <= AAt) and (Max(LFrom, LTo) + AFar + 1 >= AAt);
end;

function TChartHitIndex.FindPoint(const AXform, AYform: TChartAxisXform; APx, APy: Single; var ABest: Single): Integer;
begin
  Result := -1;
  var LIsCells := FCells <> nil;
  for var LBlock in (if LIsCells then FCells else FBlocks) do
  begin
    var LFar: Single := Sqrt(ABest);
    if not LBlock.ReachesX(AXform, APx, LFar) or not LBlock.ReachesY(AYform, APy, LFar) then
    begin
      Continue;
    end;

    for var J := LBlock.First to LBlock.Last do
    begin
      var LPoint := if LIsCells then FOrder[J] else J;
      var LDx := AXform.Apply(FX[LPoint]) - APx;
      var LDy := AYform.Apply(FY[LPoint]) - APy;
      var LAway := LDx * LDx + LDy * LDy;
      if (LAway < ABest) or ((LAway = ABest) and (LPoint > Result)) then
      begin
        ABest := LAway;
        Result := LPoint;
      end;
    end;
  end;
end;

function TChartHitIndex.FindSegment(const AXform, AYform: TChartAxisXform; APx, APy: Single; var ABest: Single): Integer;
begin
  Result := -1;
  for var LBlock in FBlocks do
  begin
    var LFar: Single := Sqrt(ABest);
    if not LBlock.ReachesX(AXform, APx, LFar) or not LBlock.ReachesY(AYform, APy, LFar) then
    begin
      Continue;
    end;

    for var J := LBlock.First to Min(LBlock.Last, FCount - 2) do
    begin
      if IsNan(FX[J]) or IsNan(FY[J]) or IsNan(FX[J + 1]) or IsNan(FY[J + 1]) then
      begin
        Continue;
      end;

      // 커서에서 선분까지의 제곱거리
      var LAx := AXform.Apply(FX[J]);
      var LAy := AYform.Apply(FY[J]);
      var LVx := AXform.Apply(FX[J + 1]) - LAx;
      var LVy := AYform.Apply(FY[J + 1]) - LAy;
      var LLength := LVx * LVx + LVy * LVy;
      var LAlong: Single := 0;
      if LLength > 0 then
      begin
        LAlong := EnsureRange(((APx - LAx) * LVx + (APy - LAy) * LVy) / LLength, 0.0, 1.0);
      end;

      var LAway: Single := Sqr(LAx + LAlong * LVx - APx) + Sqr(LAy + LAlong * LVy - APy);
      if LAway <= ABest then
      begin
        ABest := LAway;
        Result := J;
      end;
    end;
  end;
end;

function TChartHitIndex.FindColumn(const AXform: TChartAxisXform; APx: Single; var ABest: Single): Integer;
begin
  Result := -1;
  for var LBlock in FBlocks do
  begin
    if not LBlock.ReachesX(AXform, APx, ABest) then
    begin
      Continue;
    end;

    for var J := LBlock.First to LBlock.Last do
    begin
      var LAway := Abs(AXform.Apply(FX[J]) - APx);
      if LAway < ABest then
      begin
        ABest := LAway;
        Result := J;
      end;
    end;
  end;
end;
{$ENDREGION}

function OrbitAzimuth(ACurrent, ADelta: Single): Single;
begin
  Result := ACurrent + ADelta;
end;

function OrbitElevation(ACurrent, ADelta: Single): Single;
begin
  Result := EnsureRange(ACurrent + ADelta, DegToRad(-89), DegToRad(89));
end;

function DollyDistance(ACurrent, AFactor: Single): Single;
begin
  Result := EnsureRange(ACurrent * AFactor, 0.2, 50);
end;

function PanTarget(const ATarget: TChartVec3; AAzimuth, AElevation, ADx, ADy, AScale: Single): TChartVec3;
begin
  // eye→target 방향(=−시선 방향의 반대). LDir 은 단위벡터
  var LEl := EnsureRange(AElevation, DegToRad(-89), DegToRad(89));
  var LDir := Vec3(
    Cos(LEl) * Cos(AAzimuth),
    Cos(LEl) * Sin(AAzimuth),
    Sin(LEl));
  var LForward := LDir.Scale(-1);             // 카메라가 바라보는 방향
  var LRight := LForward.Cross(Vec3(0, 0, 1)).Normalize;
  var LUp := LRight.Cross(LForward).Normalize;

  // 드래그 방향으로 장면이 따라오도록: 우로 끌면 target 은 좌로, 아래로 끌면 target 은 위로
  Result := ATarget + LRight.Scale(-ADx * AScale) + LUp.Scale(ADy * AScale);
end;

function MakeChartRange(AMin, AMax: Double): TChartRange;
begin
  Result.Min := AMin;
  Result.Max := AMax;
end;

function ZoomRange(const ARange: TChartRange; APivot, AFactor: Double): TChartRange;
begin
  // 피벗을 고정점으로 양끝을 AFactor 배율로 당김/밈
  Result.Min := APivot + (ARange.Min - APivot) * AFactor;
  Result.Max := APivot + (ARange.Max - APivot) * AFactor;
end;

function PanRange(const ARange: TChartRange; ADelta: Double): TChartRange;
begin
  Result.Min := ARange.Min + ADelta;
  Result.Max := ARange.Max + ADelta;
end;

function NearestPoint(const APxs, APys: TArray<Single>; AMx, AMy, AMaxDist: Single): Integer;
begin
  Result := -1;
  var LCount := Length(APxs);
  if Length(APys) < LCount then
  begin
    LCount := Length(APys);
  end;

  var LBest := AMaxDist * AMaxDist;
  for var I := 0 to LCount - 1 do
  begin
    if APxs[I] <> APxs[I] then   // NaN
    begin
      Continue;
    end;

    var LDx := APxs[I] - AMx;
    var LDy := APys[I] - AMy;
    var LD2 := LDx * LDx + LDy * LDy;
    if LD2 <= LBest then
    begin
      LBest := LD2;
      Result := I;
    end;
  end;
end;

end.
