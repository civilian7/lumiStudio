/// <summary>3D 궤도(orbit) 카메라 — target 을 중심으로 방위각·고도각·거리로 회전.
/// view·proj 행렬을 산출한다. 순수(단위 테스트 가능). Z-up 월드.</summary>
unit Charting.Camera3D;

interface

{$REGION 'uses'}
uses
  Charting.Math3D;
{$ENDREGION}

type
  /// <summary>궤도 카메라 상태.</summary>
  TChartCamera3D = record
    /// <summary>방위각(rad) — Z축 둘레 수평 회전.</summary>
    Azimuth: Single;
    /// <summary>고도각(rad) — 수평면 위 각도. ±π/2 근처는 클램프된다.</summary>
    Elevation: Single;
    /// <summary>target 으로부터 거리.</summary>
    Distance: Single;
    /// <summary>수직 시야각(rad).</summary>
    FovY: Single;
    /// <summary>주시점(보통 정규화 큐브 중심 = 원점).</summary>
    Target: TChartVec3;
    /// <summary>True 면 orthographic(정사영) 투영 — 원근 왜곡 없음(ECharts viewControl.projection).</summary>
    Orthographic: Boolean;

    /// <summary>구면좌표 → eye 위치(월드).</summary>
    function Eye: TChartVec3;
    /// <summary>Perspective · View 결합 행렬. AAspect=뷰포트 폭/높이.</summary>
    function ViewProj(AAspect: Single): TChartMat4;
  end;

  /// <summary>3D 씬 스펙 — 카메라 + 축별 종횡비(aspectmode:manual) + 깊이 큐잉.</summary>
  TChartScene3DSpec = record
    Camera: TChartCamera3D;
    AspectX: Single;
    AspectY: Single;
    AspectZ: Single;
    /// <summary>깊이 큐잉 강도 0..1 (0=꺼짐). 먼 기하일수록 어두워져 깊이감↑.</summary>
    DepthCue: Single;
  end;

/// <summary>adcp3d 기본값에 대응하는 카메라(약 45° 방위·30° 고도).</summary>
function DefaultCamera3D: TChartCamera3D;
/// <summary>기본 씬 스펙(기본 카메라 + aspect 2:2:1, adcp3d 풍).</summary>
function DefaultScene3DSpec: TChartScene3DSpec;

implementation

{$REGION 'uses'}
uses
  System.Math;
{$ENDREGION}

function DefaultCamera3D: TChartCamera3D;
begin
  Result.Azimuth := DegToRad(45);
  Result.Elevation := DegToRad(28);
  Result.Distance := 3.2;
  Result.FovY := DegToRad(45);
  Result.Target := Vec3(0, 0, 0);
  Result.Orthographic := False;
end;

function DefaultScene3DSpec: TChartScene3DSpec;
begin
  Result.Camera := DefaultCamera3D;
  Result.AspectX := 2;
  Result.AspectY := 2;
  Result.AspectZ := 1;
  Result.DepthCue := 0.35;   // 기본 켜짐 — 은은한 깊이감
end;

{$REGION 'TChartCamera3D'}
function TChartCamera3D.Eye: TChartVec3;
begin
  var LEl := EnsureRange(Elevation, DegToRad(-89), DegToRad(89));
  var LDir := Vec3(
    Cos(LEl) * Cos(Azimuth),
    Cos(LEl) * Sin(Azimuth),
    Sin(LEl));
  Result := Target + LDir.Scale(Distance);
end;

function TChartCamera3D.ViewProj(AAspect: Single): TChartMat4;
begin
  var LView := Mat4LookAt(Eye, Target, Vec3(0, 0, 1));
  var LProj: TChartMat4;
  if Orthographic then
  begin
    // 정사영 — 원근 프러스텀 대신 거리·FovY 로 뷰박스 크기를 맞춰 원근과 유사 스케일.
    var LHalfH := Distance * Tan(FovY / 2);
    var LHalfW := LHalfH * AAspect;
    LProj := Mat4Ortho(-LHalfW, LHalfW, -LHalfH, LHalfH, 0.05, 100);
  end
  else
  begin
    LProj := Mat4Perspective(FovY, AAspect, 0.05, 100);
  end;

  Result := LProj.Mult(LView);
end;
{$ENDREGION}

end.
