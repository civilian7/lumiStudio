/// <summary>3D 표면 조명 — ambient + key/fill 2광 diffuse + 헤드라이트 specular 근사.
/// 법선(정규화 큐브 공간)을 받아 밝기 계수(0..1)를 반환한다. 순수(단위 테스트 가능).
/// 면 방향이 일관되지 않을 수 있어 diffuse 는 양면(|N·L|) 처리.</summary>
unit Charting.Lighting;

interface

{$REGION 'uses'}
uses
  Charting.Math3D;
{$ENDREGION}

/// <summary>법선으로부터 표면 밝기 계수(0..1)를 계산. surface/mesh3d 공용.</summary>
function CPSurfaceShade(const ANormal: TChartVec3): Single;

implementation

{$REGION 'uses'}
uses
  System.Math;
{$ENDREGION}

const
  CP_AMBIENT = 0.30;        // 환경광 바닥
  CP_DIFFUSE = 0.55;        // 확산 강도
  CP_KEY_W = 0.70;          // 키 라이트 비중
  CP_FILL_W = 0.30;         // 필 라이트 비중
  CP_SPECULAR = 0.18;       // 하이라이트 강도
  CP_SHININESS = 24;        // 하이라이트 집중도

function CPSurfaceShade(const ANormal: TChartVec3): Single;
begin
  var LKey := Vec3(0.4, 0.3, 0.85).Normalize;
  var LFill := Vec3(-0.5, -0.2, 0.6).Normalize;

  // 양면 diffuse (면 winding 무관) — 키/필 두 광의 가중 합
  var LNdKey := Abs(ANormal.Dot(LKey));
  var LNdFill := Abs(ANormal.Dot(LFill));
  var LDiffuse := CP_DIFFUSE * (CP_KEY_W * LNdKey + CP_FILL_W * LNdFill);

  // 헤드라이트 근사 specular — 키 라이트 정면일수록 좁고 강한 하이라이트
  var LSpec := CP_SPECULAR * Power(LNdKey, CP_SHININESS);

  Result := EnsureRange(CP_AMBIENT + LDiffuse + LSpec, 0, 1);
end;

end.
