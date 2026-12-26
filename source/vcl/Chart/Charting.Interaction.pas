/// <summary>인터랙션 순수 계산 — 줌/팬에 따른 축 range 변환. UI 비의존(단위 테스트 가능).</summary>
unit Charting.Interaction;

interface

{$REGION 'uses'}
uses
  Charting.Math3D;
{$ENDREGION}

type
  /// <summary>축 도메인 범위 [Min, Max].</summary>
  TChartRange = record
    Min: Double;
    Max: Double;
  end;

  /// <summary>도메인→픽셀 변환 사전계산 — 핫루프(호버/강조/드래그 탐색)가 트레이스당 1회
  /// 구성해 포인트 루프의 축 선택 분기·Log10 재계산을 제거한다. 로그축의 비양수 값은
  /// NaN 반환 — 렌더(TChartLogScale.Map)와 동일 의미로, 그려지지 않은 점은 히트 대상이 아니다.</summary>
  TChartAxisXform = record
    IsLog: Boolean;
    /// <summary>선형이면 도메인의 Min, 로그면 Log10(Min).</summary>
    Base: Double;
    /// <summary>1/스팬(로그는 로그 스팬). 퇴화 도메인이면 0.</summary>
    InvSpan: Double;
    PxBase: Single;
    /// <summary>Y 축은 음수다(아래에서 위로).</summary>
    PxSpan: Single;
    function Apply(AValue: Double): Single;
  end;

  /// <summary>한 트레이스의 점들에서 커서에 가까운 것을 찾는다. 점을 묶음으로 나눠 묶음마다 차지하는 범위를
  /// 기억하고 커서에서 먼 묶음은 건너뛴다 — 모든 점을 훑은 것과 결과가 같다.</summary>
  /// <remarks>범위는 만들 때의 값이다. 그림을 다시 그릴 때마다 새로 만들 것.</remarks>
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
    { 이어진 점들. 다음 묶음의 첫 점까지의 선도 범위에 든다 }
    FBlocks: TArray<TBlock>;
    { 흩어진 점들이면 격자의 칸들. First..Last 는 FOrder 의 자리다 }
    FCells: TArray<TBlock>;
    FOrder: TArray<Integer>;
    procedure BuildCells;
    class function Reaches(const AXform: TChartAxisXform; AMin, AMax: Double; AAt, AFar: Single): Boolean; static;
  public
    constructor Create(const AX, AY: TArray<Double>);
    /// <summary>이 배열들로 만든 것인가.</summary>
    function IsOf(const AX, AY: TArray<Double>): Boolean;
    /// <summary>커서에 가장 가까운 점. 제곱 거리가 ABest 이하일 때만 찾은 것이고, 그때 ABest 를 줄인다.</summary>
    /// <returns>점의 번호(같은 거리면 뒤의 것), 없으면 -1.</returns>
    function FindPoint(const AXform, AYform: TChartAxisXform; APx, APy: Single; var ABest: Single): Integer;
    /// <summary>커서에 가장 가까운, 이웃한 두 점을 잇는 선. 규칙은 FindPoint 와 같다.</summary>
    /// <returns>선의 첫 점의 번호, 없으면 -1.</returns>
    function FindSegment(const AXform, AYform: TChartAxisXform; APx, APy: Single; var ABest: Single): Integer;
    /// <summary>가로로 가장 가까운 점. 거리가 ABest 보다 작을 때만 찾은 것이다.</summary>
    /// <returns>점의 번호(같은 거리면 앞의 것), 없으면 -1.</returns>
    function FindColumn(const AXform: TChartAxisXform; APx: Single; var ABest: Single): Integer;
  end;

/// <summary>[AMin, AMax] 범위 레코드 생성.</summary>
function MakeChartRange(AMin, AMax: Double): TChartRange;
/// <summary>피벗(도메인 값) 고정 줌. AFactor&lt;1 확대(범위 축소), &gt;1 축소.</summary>
function ZoomRange(const ARange: TChartRange; APivot, AFactor: Double): TChartRange;
/// <summary>도메인 단위 평행이동(팬).</summary>
function PanRange(const ARange: TChartRange; ADelta: Double): TChartRange;
/// <summary>
///   (AMx, AMy)에 픽셀상 가장 가까운 점 인덱스. AMaxDist 픽셀 이내가 없으면 -1.
///   APxs/APys 는 점들의 픽셀 좌표 (NaN 은 건너뜀).
/// </summary>
function NearestPoint(const APxs, APys: TArray<Single>; AMx, AMy, AMaxDist: Single): Integer;

// ───── 3D 궤도 카메라 (순수) ─────
/// <summary>방위각에 델타(rad)를 더한다.</summary>
function OrbitAzimuth(ACurrent, ADelta: Single): Single;
/// <summary>고도각에 델타(rad)를 더하되 ±89°로 클램프(짐벌락 회피).</summary>
function OrbitElevation(ACurrent, ADelta: Single): Single;
/// <summary>카메라 거리에 배율을 곱하되 [0.2, 50] 으로 클램프(휠 줌).</summary>
function DollyDistance(ACurrent, AFactor: Single): Single;
/// <summary>화면 드래그(ADx,ADy 픽셀)로 카메라 target 을 화면 right/up 평면에서 평행이동.
/// AScale 은 픽셀→월드 환산(보통 거리/뷰높이). 새 target 을 반환.</summary>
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
