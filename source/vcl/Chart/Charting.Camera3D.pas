/// <summary>3D orbit camera: rotates around the target by azimuth, elevation and distance.
/// Computes the view and proj matrices. Pure (unit testable). Z-up world.</summary>
unit Charting.Camera3D;

interface

{$REGION 'uses'}
uses
  Charting.Math3D;
{$ENDREGION}

type
  /// <summary>Orbit camera state.</summary>
  TChartCamera3D = record
    /// <summary>Azimuth (rad): horizontal rotation around the Z axis.</summary>
    Azimuth: Single;
    /// <summary>Elevation (rad): angle above the horizontal plane. Clamped near ±π/2.</summary>
    Elevation: Single;
    /// <summary>Distance from the target.</summary>
    Distance: Single;
    /// <summary>Vertical field of view (rad).</summary>
    FovY: Single;
    /// <summary>Point of regard (usually the center of the normalized cube = origin).</summary>
    Target: TChartVec3;
    /// <summary>If True, orthographic projection: no perspective distortion (ECharts viewControl.projection).</summary>
    Orthographic: Boolean;

    /// <summary>Spherical coordinates → eye position (world).</summary>
    function Eye: TChartVec3;
    /// <summary>Combined Perspective · View matrix. AAspect = viewport width/height.</summary>
    function ViewProj(AAspect: Single): TChartMat4;
  end;

  /// <summary>3D scene specification: camera + per-axis aspect ratio (aspectmode:manual) + depth cueing.</summary>
  TChartScene3DSpec = record
    Camera: TChartCamera3D;
    AspectX: Single;
    AspectY: Single;
    AspectZ: Single;
    /// <summary>Depth cueing strength 0..1 (0 = off). Farther geometry is darker, which increases depth.</summary>
    DepthCue: Single;
  end;

/// <summary>Camera corresponding to the adcp3d default (about 45° azimuth, 30° elevation).</summary>
function DefaultCamera3D: TChartCamera3D;
/// <summary>Default scene specification (default camera + aspect 2:2:1, adcp3d style).</summary>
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
