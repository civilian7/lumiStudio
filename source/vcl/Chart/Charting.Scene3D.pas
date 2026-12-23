/// <summary>3D 씬 — 데이터 좌표를 정규화 큐브(aspectratio 적용)로 매핑하고 MVP·뷰포트로
/// 화면 픽셀에 투영한다. 깊이(페인터 정렬 키)도 반환. 순수 변환(테스트 가능).</summary>
unit Charting.Scene3D;

interface

{$REGION 'uses'}
uses
  System.Types,
  Charting.Math3D,
  Charting.Camera3D;
{$ENDREGION}

type
  /// <summary>투영 결과 — 화면 좌표 + 깊이(카메라 거리, 클수록 가까움).</summary>
  TChartProjected = record
    Screen: TPointF;
    Depth: Single;
    Behind: Boolean;   // near 평면 뒤(w<=0)면 True
  end;

  /// <summary>씬 컨텍스트 — 데이터 범위·MVP·뷰포트 보관, ProjectData 로 투영.</summary>
  TChartScene3D = record
    MVP: TChartMat4;
    PlotRect: TRectF;
    XMin: Single; XMax: Single;
    YMin: Single; YMax: Single;
    ZMin: Single; ZMax: Single;
    AspectX: Single; AspectY: Single; AspectZ: Single;

    /// <summary>데이터 좌표 → 정규화 큐브 [-0.5,0.5]×aspect.</summary>
    function Normalize(const AData: TChartVec3): TChartVec3;
    /// <summary>데이터 좌표 → 화면 픽셀 + 깊이.</summary>
    function ProjectData(const AData: TChartVec3): TChartProjected;
    /// <summary>정규화 좌표 → 화면 픽셀 + 깊이 (축/박스용).</summary>
    function ProjectNorm(const ANorm: TChartVec3): TChartProjected;
  end;

/// <summary>카메라·데이터 범위·뷰포트로 씬 컨텍스트를 구성.</summary>
function BuildScene3D(const ASpec: TChartScene3DSpec; const APlotRect: TRectF;
  AXMin, AXMax, AYMin, AYMax, AZMin, AZMax: Single): TChartScene3D;

implementation

function BuildScene3D(const ASpec: TChartScene3DSpec; const APlotRect: TRectF;
  AXMin, AXMax, AYMin, AYMax, AZMin, AZMax: Single): TChartScene3D;
begin
  Result.PlotRect := APlotRect;
  Result.XMin := AXMin; Result.XMax := AXMax;
  Result.YMin := AYMin; Result.YMax := AYMax;
  Result.ZMin := AZMin; Result.ZMax := AZMax;
  Result.AspectX := ASpec.AspectX;
  Result.AspectY := ASpec.AspectY;
  Result.AspectZ := ASpec.AspectZ;

  var LAspect: Single := 1;
  if APlotRect.Height > 0 then
  begin
    LAspect := APlotRect.Width / APlotRect.Height;
  end;

  Result.MVP := ASpec.Camera.ViewProj(LAspect);
end;

{$REGION 'TChartScene3D'}
function TChartScene3D.Normalize(const AData: TChartVec3): TChartVec3;
begin
  var LDx := XMax - XMin; if LDx = 0 then
  begin
    LDx := 1;
  end;

  var LDy := YMax - YMin; if LDy = 0 then
  begin
    LDy := 1;
  end;

  var LDz := ZMax - ZMin; if LDz = 0 then
  begin
    LDz := 1;
  end;

  Result := Vec3(
    ((AData.X - XMin) / LDx - 0.5) * AspectX,
    ((AData.Y - YMin) / LDy - 0.5) * AspectY,
    ((AData.Z - ZMin) / LDz - 0.5) * AspectZ);
end;

function TChartScene3D.ProjectNorm(const ANorm: TChartVec3): TChartProjected;
begin
  var LW: Single;
  var LNdc := MVP.Transform(ANorm, LW);
  Result.Behind := LW <= 0;
  // NDC [-1,1] → 뷰포트 픽셀 (y 반전)
  Result.Screen.X := PlotRect.Left + (LNdc.X * 0.5 + 0.5) * PlotRect.Width;
  Result.Screen.Y := PlotRect.Bottom - (LNdc.Y * 0.5 + 0.5) * PlotRect.Height;
  Result.Depth := -LNdc.Z;   // NDC z 가 작을수록 가까움 → 부호 반전해 클수록 가까움
end;

function TChartScene3D.ProjectData(const AData: TChartVec3): TChartProjected;
begin
  Result := ProjectNorm(Normalize(AData));
end;
{$ENDREGION}

end.
