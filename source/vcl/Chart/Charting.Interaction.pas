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

/// <summary>[AMin, AMax] 범위 레코드 생성.</summary>
function CPRange(AMin, AMax: Double): TChartRange;
/// <summary>피벗(도메인 값) 고정 줌. AFactor&lt;1 확대(범위 축소), &gt;1 축소.</summary>
function CPZoomRange(const ARange: TChartRange; APivot, AFactor: Double): TChartRange;
/// <summary>도메인 단위 평행이동(팬).</summary>
function CPPanRange(const ARange: TChartRange; ADelta: Double): TChartRange;
/// <summary>
///   (AMx, AMy)에 픽셀상 가장 가까운 점 인덱스. AMaxDist 픽셀 이내가 없으면 -1.
///   APxs/APys 는 점들의 픽셀 좌표 (NaN 은 건너뜀).
/// </summary>
function CPNearestPoint(const APxs, APys: TArray<Single>; AMx, AMy, AMaxDist: Single): Integer;

// ───── 3D 궤도 카메라 (순수) ─────
/// <summary>방위각에 델타(rad)를 더한다.</summary>
function CPOrbitAzimuth(ACurrent, ADelta: Single): Single;
/// <summary>고도각에 델타(rad)를 더하되 ±89°로 클램프(짐벌락 회피).</summary>
function CPOrbitElevation(ACurrent, ADelta: Single): Single;
/// <summary>카메라 거리에 배율을 곱하되 [0.2, 50] 으로 클램프(휠 줌).</summary>
function CPDollyDistance(ACurrent, AFactor: Single): Single;
/// <summary>화면 드래그(ADx,ADy 픽셀)로 카메라 target 을 화면 right/up 평면에서 평행이동.
/// AScale 은 픽셀→월드 환산(보통 거리/뷰높이). 새 target 을 반환.</summary>
function CPPanTarget(const ATarget: TChartVec3; AAzimuth, AElevation, ADx, ADy, AScale: Single): TChartVec3;

implementation

{$REGION 'uses'}
uses
  System.Math;
{$ENDREGION}

function CPOrbitAzimuth(ACurrent, ADelta: Single): Single;
begin
  Result := ACurrent + ADelta;
end;

function CPOrbitElevation(ACurrent, ADelta: Single): Single;
begin
  Result := EnsureRange(ACurrent + ADelta, DegToRad(-89), DegToRad(89));
end;

function CPDollyDistance(ACurrent, AFactor: Single): Single;
begin
  Result := EnsureRange(ACurrent * AFactor, 0.2, 50);
end;

function CPPanTarget(const ATarget: TChartVec3; AAzimuth, AElevation, ADx, ADy, AScale: Single): TChartVec3;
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

function CPRange(AMin, AMax: Double): TChartRange;
begin
  Result.Min := AMin;
  Result.Max := AMax;
end;

function CPZoomRange(const ARange: TChartRange; APivot, AFactor: Double): TChartRange;
begin
  // 피벗을 고정점으로 양끝을 AFactor 배율로 당김/밈
  Result.Min := APivot + (ARange.Min - APivot) * AFactor;
  Result.Max := APivot + (ARange.Max - APivot) * AFactor;
end;

function CPPanRange(const ARange: TChartRange; ADelta: Double): TChartRange;
begin
  Result.Min := ARange.Min + ADelta;
  Result.Max := ARange.Max + ADelta;
end;

function CPNearestPoint(const APxs, APys: TArray<Single>; AMx, AMy, AMaxDist: Single): Integer;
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
