/// <summary>mesh3d 렌더러 — 정점(X/Y/ZValues) + 면 인덱스(U/V/W = i/j/k 삼각형)를
/// Lambert 음영·페인터 정렬로 채운다. 면 색은 Fill.Color. 정점/면이 없으면 미렌더.</summary>
unit Charting.Traces.Mesh3D;

interface

{$REGION 'uses'}
uses
  Charting.Trace,
  Charting.Scene3D,
  Charting.Prim3D,
  Charting.Pipeline3D,
  Charting.Lighting,
  Vcl.Canvas;
{$ENDREGION}

type
  /// <summary>3D 메시 트레이스 렌더러.</summary>
  TChartMesh3DRenderer = class(TChartTrace3DRendererBase)
  public
    /// <summary>프리미티브를 수집기에 모은다(트레이스 간 통합 깊이 정렬용).</summary>
    procedure Collect(const ATrace: TChartTrace; const AScene: TChartScene3D;
      const APrims: TChartPrim3DList); override;
    /// <summary>단독 렌더 — 수집 후 즉시 flush.</summary>
    procedure Render(const ATrace: TChartTrace; const AScene: TChartScene3D;
      const ACanvas: TCanvasBase);
  end;

implementation

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Math,
  System.Types,
  Charting.Types,
  Charting.Color,
  Charting.Math3D,
  Charting.Traces.Common;
{$ENDREGION}

{$REGION 'TChartMesh3DRenderer'}
procedure TChartMesh3DRenderer.Render(const ATrace: TChartTrace; const AScene: TChartScene3D;
  const ACanvas: TCanvasBase);
begin
  var LList := TChartPrim3DList.Create;
  try
    Collect(ATrace, AScene, LList);
    LList.Flush(ACanvas);
  finally
    LList.Free;
  end;
end;

procedure TChartMesh3DRenderer.Collect(const ATrace: TChartTrace; const AScene: TChartScene3D;
  const APrims: TChartPrim3DList);
begin
  var LNV := Min(Length(ATrace.X), Min(Length(ATrace.Y), Length(ATrace.ZValues)));
  var LNF := Min(Length(ATrace.U), Min(Length(ATrace.V), Length(ATrace.W)));
  if (LNV < 3) or (LNF = 0) then
  begin
    Exit;
  end;

  var LBase := ATrace.Fill.Color;
  // Fill.Color 알파(상위 바이트)=불투명도. colorscale 은 불투명색이라 여기서 base 알파로 통일 적용.
  // 기본색(알파 $FF)/map3D 는 무변경, itemStyle.opacity<1 이 설정된 bar3D 만 반투명(Transparent Bar3D).
  var LBaseAlpha := LBase.Value and $FF000000;
  // Colorscale 지정 시 면을 높이(면의 최대 Z=막대 값)별로 색칠(bar3D 값 색상). 미지정=단색.
  var LScale := ATrace.Colorscale;
  var LUseScale := LScale <> '';
  // 정점별 색(Marker.ColorArray) — 이미지→막대(per-cell 색). 있으면 최우선(colorscale/단색 대체).
  var LVColors := ATrace.Marker.ColorArray;
  var LUseVColor := Length(LVColors) >= LNV;
  var LZMax := 0.0;
  if LUseScale then
  begin
    for var V := 0 to LNV - 1 do
    begin
      if ATrace.ZValues[V] > LZMax then
      begin
        LZMax := ATrace.ZValues[V];
      end;
    end;

    if LZMax <= 0 then
    begin
      LZMax := 1;
    end;
  end;

  for var F := 0 to LNF - 1 do
  begin
      // 주의: NaN·무한·정수 범위 밖 인덱스는 건너뛴다 — Round 가 EInvalidOp 를 내 렌더가 멈춘다.
      if not (CPIsFinite(ATrace.U[F]) and CPIsFinite(ATrace.V[F]) and CPIsFinite(ATrace.W[F])) or
        (Abs(ATrace.U[F]) > MaxInt) or (Abs(ATrace.V[F]) > MaxInt) or (Abs(ATrace.W[F]) > MaxInt) then
      begin
        Continue;
      end;

      var LI := Round(ATrace.U[F]);
      var LJ := Round(ATrace.V[F]);
      var LK := Round(ATrace.W[F]);
      if (LI < 0) or (LJ < 0) or (LK < 0) or (LI >= LNV) or (LJ >= LNV) or (LK >= LNV) then
      begin
        Continue;
      end;

      var LPi := Vec3(ATrace.X[LI], ATrace.Y[LI], ATrace.ZValues[LI]);
      var LPj := Vec3(ATrace.X[LJ], ATrace.Y[LJ], ATrace.ZValues[LJ]);
      var LPk := Vec3(ATrace.X[LK], ATrace.Y[LK], ATrace.ZValues[LK]);

      var LNi := AScene.Normalize(LPi);
      var LNj := AScene.Normalize(LPj);
      var LNk := AScene.Normalize(LPk);
      var LNormal := (LNj - LNi).Cross(LNk - LNi).Normalize;
      var LShade := CPSurfaceShade(LNormal);

      var LPri := AScene.ProjectData(LPi);
      var LPrj := AScene.ProjectData(LPj);
      var LPrk := AScene.ProjectData(LPk);
      if LPri.Behind or LPrj.Behind or LPrk.Behind then
      begin
        Continue;
      end;

      var LFace := LBase;
      if LUseVColor then
      begin
        // 면의 첫 정점 색 — 한 큐브의 8 정점이 같은 셀 색이라 면 전체 동일.
        LFace := LVColors[LI];
      end
      else
      if LUseScale then
      begin
        // 면의 최대 정점 Z(막대 윗면 높이) 로 색 — 한 막대의 모든 면이 같은 값 색.
        var LZc := Max(ATrace.ZValues[LI], Max(ATrace.ZValues[LJ], ATrace.ZValues[LK]));
        LFace := CPColorscale(LScale, LZc / LZMax);
      end;

      var LShaded := CPScaleBrightness(LFace, LShade);
      // 면색의 알파를 base(Fill.Color) 알파로 통일 — colorscale 반투명 지원.
      LShaded := SCArgb((LShaded.Value and $00FFFFFF) or LBaseAlpha);
      APrims.AddTriangle(LPri.Screen, LPrj.Screen, LPrk.Screen,
        (LPri.Depth + LPrj.Depth + LPrk.Depth) / 3, LShaded);
    end;
end;
{$ENDREGION}

initialization
  TChartTrace3DRegistry.RegisterRenderer('mesh3d', TChartMesh3DRenderer.Create);

end.
