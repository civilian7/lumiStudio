/// <summary>scatter3d/line3d 렌더러 — X/Y/ZValues 점을 씬에 투영. 깊이순 마커(scatter3d),
/// 또는 순서대로 연결한 폴리라인(line3d). 마커 색·크기는 trace.Marker.</summary>
unit Charting.Traces.Scatter3D;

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
  /// <summary>3D 산점 트레이스 렌더러.</summary>
  TChartScatter3DRenderer = class(TChartTrace3DRendererBase)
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
  Charting.Math3D;
{$ENDREGION}

{$REGION 'TChartScatter3DRenderer'}
procedure TChartScatter3DRenderer.Render(const ATrace: TChartTrace; const AScene: TChartScene3D;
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

procedure TChartScatter3DRenderer.Collect(const ATrace: TChartTrace; const AScene: TChartScene3D;
  const APrims: TChartPrim3DList);
begin
  var LN := Min(Length(ATrace.X), Min(Length(ATrace.Y), Length(ATrace.ZValues)));
  if LN = 0 then
  begin
    Exit;
  end;

  var LIsLine := ATrace.TraceType = 'line3d';

  if LIsLine then
  begin
    // 선분마다 프리미티브로 — 통합 수집기에서 깊이순 정렬(3D 선의 앞뒤 정확)
    var LHasPrev := False;
    var LPrev := Default(TChartProjected);
    for var I := 0 to LN - 1 do
    begin
      if IsNan(ATrace.X[I]) or IsNan(ATrace.Y[I]) or IsNan(ATrace.ZValues[I]) then
      begin
        LHasPrev := False;
        Continue;
      end;

      var LP := AScene.ProjectData(Vec3(ATrace.X[I], ATrace.Y[I], ATrace.ZValues[I]));
      if LP.Behind then
      begin
        LHasPrev := False;
        Continue;
      end;

      if LHasPrev then
      begin
        APrims.AddLine(LPrev.Screen, LP.Screen, ATrace.Line.Width,
          (LPrev.Depth + LP.Depth) * 0.5, ATrace.Line.Color);
      end;

      LPrev := LP;
      LHasPrev := True;
    end;

    Exit;
  end;

  // scatter3d: 마커. SizeArray 있으면 bubble3d(포인트별 크기)
  var LSizes := ATrace.Marker.SizeArray;
  var LHasSizes := Length(LSizes) >= LN;
  // ColorArray 있으면 포인트별 색(visualMap). 없거나 0 이면 단색 Marker.Color.
  var LColors := ATrace.Marker.ColorArray;
  var LHasColors := Length(LColors) >= LN;
  var LDefaultR := ATrace.Marker.Size * 0.5;
  if LDefaultR < 2 then
  begin
    LDefaultR := 3;
  end;

  for var I := 0 to LN - 1 do
  begin
    if IsNan(ATrace.X[I]) or IsNan(ATrace.Y[I]) or IsNan(ATrace.ZValues[I]) then
    begin
      Continue;
    end;

    var LP := AScene.ProjectData(Vec3(ATrace.X[I], ATrace.Y[I], ATrace.ZValues[I]));
    if LP.Behind then
    begin
      Continue;
    end;

    var LRadius := LDefaultR;
    if LHasSizes then
    begin
      LRadius := LSizes[I] * 0.5;
    end;

    var LMarkerColor := ATrace.Marker.Color;
    if LHasColors and (LColors[I] <> SCArgb(0)) then
    begin
      LMarkerColor := LColors[I];
    end;

    APrims.AddMarker(LP.Screen, LRadius, LP.Depth, LMarkerColor);
  end;
end;
{$ENDREGION}

initialization
  // scatter3d/line3d 는 한 렌더러가 처리(내부에서 TraceType 으로 분기)
  TChartTrace3DRegistry.RegisterRenderer('scatter3d', TChartScatter3DRenderer.Create);
  TChartTrace3DRegistry.RegisterRenderer('line3d', TChartScatter3DRenderer.Create);

end.
