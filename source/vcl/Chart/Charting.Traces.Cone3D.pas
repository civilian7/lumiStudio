/// <summary>cone 렌더러 — 3D 벡터장. 각 점(X/Y/ZValues)에서 벡터(U/V/W) 방향으로 화살표.
/// 색은 벡터 크기를 colorscale 로. 깊이순 정렬. 'cone' 트레이스.</summary>
unit Charting.Traces.Cone3D;

interface

{$REGION 'uses'}
uses
  Charting.Trace,
  Charting.Scene3D,
  Charting.Prim3D,
  Charting.Pipeline3D,
  Vcl.Canvas;
{$ENDREGION}

type
  /// <summary>3D 원뿔 트레이스 렌더러.</summary>
  TChartCone3DRenderer = class(TChartTrace3DRendererBase)
  public
    /// <summary>프리미티브를 수집기에 모은다(트레이스 간 통합 깊이 정렬용).</summary>
    procedure Collect(const ATrace: TChartTrace; const AScene: TChartScene3D;
      const APrims: TChartPrim3DList); override;
    /// <summary>컬러바 소스 — 벡터 크기 0..max 를 colorscale 로(우선순위 1, surface 다음).</summary>
    function  TryGetColorbar(const ATrace: TChartTrace; AZMin, AZMax: Single;
      out AScale: string; out AMin, AMax: Single; out APriority: Integer): Boolean; override;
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

{$REGION 'TChartCone3DRenderer'}
// 수집·컬러바가 함께 쓰는 점 수 — 둘이 같은 범위를 봐야 컬러바가 칠한 색과 맞는다.
function ConeCount(const ATrace: TChartTrace): Integer;
begin
  Result := Min(Length(ATrace.X), Min(Length(ATrace.Y), Length(ATrace.ZValues)));
  Result := Min(Result, Min(Length(ATrace.U), Min(Length(ATrace.V), Length(ATrace.W))));
end;

// 벡터 크기. U/V/W 중 하나라도 유한하지 않으면 NaN.
function ConeMag(const ATrace: TChartTrace; AIndex: Integer): Double;
begin
  var LU := ATrace.U[AIndex];
  var LV := ATrace.V[AIndex];
  var LW := ATrace.W[AIndex];
  if not (CPIsFinite(LU) and CPIsFinite(LV) and CPIsFinite(LW)) then
  begin
    Exit(NaN);
  end;

  Result := Sqrt(Sqr(LU) + Sqr(LV) + Sqr(LW));
end;

// 유한한 벡터 크기의 최댓값(없으면 0).
function ConeMaxMag(const ATrace: TChartTrace): Double;
begin
  Result := 0;
  for var I := 0 to ConeCount(ATrace) - 1 do
  begin
    var LMag := ConeMag(ATrace, I);
    if CPIsFinite(LMag) and (LMag > Result) then
    begin
      Result := LMag;
    end;
  end;
end;

procedure TChartCone3DRenderer.Render(const ATrace: TChartTrace; const AScene: TChartScene3D;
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

procedure TChartCone3DRenderer.Collect(const ATrace: TChartTrace; const AScene: TChartScene3D;
  const APrims: TChartPrim3DList);
begin
  var LN := ConeCount(ATrace);
  if LN = 0 then
  begin
    Exit;
  end;

  // 벡터 크기 범위 (colorscale) — 주의: NaN 벡터는 뺀다. 넣으면 Max 가 NaN 을 물어 모든 콘이 끝 색이 된다.
  var LMaxMag := ConeMaxMag(ATrace);
  if LMaxMag <= 0 then
  begin
    Exit;
  end;

  for var I := 0 to LN - 1 do
  begin
    if IsNan(ATrace.X[I]) or IsNan(ATrace.Y[I]) or IsNan(ATrace.ZValues[I]) then
    begin
      Continue;
    end;

    // 크기가 0 이거나 유한하지 않은 벡터는 그리지 않는다 — 0 벡터는 방향이 없어 밑점에 엉뚱한 화살촉이 생긴다.
    var LMag := ConeMag(ATrace, I);
    if not (CPIsFinite(LMag) and (LMag > 0)) then
    begin
      Continue;
    end;

    var LBase := Vec3(ATrace.X[I], ATrace.Y[I], ATrace.ZValues[I]);
    var LTip := Vec3(
      ATrace.X[I] + ATrace.U[I],
      ATrace.Y[I] + ATrace.V[I],
      ATrace.ZValues[I] + ATrace.W[I]);

    var LP0 := AScene.ProjectData(LBase);
    var LP1 := AScene.ProjectData(LTip);
    if LP0.Behind or LP1.Behind then
    begin
      Continue;
    end;

    var LDepth := (LP0.Depth + LP1.Depth) * 0.5;
    var LColor := CPColorscale(ATrace.Colorscale, LMag / LMaxMag);

    // 화살대 + 화살촉 2선 — 같은 깊이로 통합 수집기에 추가
    APrims.AddLine(LP0.Screen, LP1.Screen, 1.5, LDepth, LColor);
    var LAngle := ArcTan2(LP1.Screen.Y - LP0.Screen.Y, LP1.Screen.X - LP0.Screen.X);
    var LWa := LAngle + Pi - 0.5;
    var LWb := LAngle + Pi + 0.5;
    APrims.AddLine(LP1.Screen, PointF(LP1.Screen.X + Cos(LWa) * 6, LP1.Screen.Y + Sin(LWa) * 6),
      1.5, LDepth, LColor);
    APrims.AddLine(LP1.Screen, PointF(LP1.Screen.X + Cos(LWb) * 6, LP1.Screen.Y + Sin(LWb) * 6),
      1.5, LDepth, LColor);
  end;
end;

function TChartCone3DRenderer.TryGetColorbar(const ATrace: TChartTrace; AZMin, AZMax: Single;
  out AScale: string; out AMin, AMax: Single; out APriority: Integer): Boolean;
begin
  // 벡터 크기 0..max — 크기가 전부 0 이면 소스 미제공
  var LMaxMag := ConeMaxMag(ATrace);

  Result := LMaxMag > 0;
  AScale := ATrace.Colorscale;
  AMin := 0;
  AMax := LMaxMag;
  APriority := 1;
end;
{$ENDREGION}

initialization
  TChartTrace3DRegistry.RegisterRenderer('cone', TChartCone3DRenderer.Create);

end.
