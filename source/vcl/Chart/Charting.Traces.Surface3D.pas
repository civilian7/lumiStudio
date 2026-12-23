/// <summary>surface 3D 렌더러 — Z 격자를 사각 셀 2삼각형으로, surfacecolor(값→colorscale) +
/// Lambert 음영, 페인터 알고리즘(깊이순)으로 TCanvasBase 에 채운다. NaN 셀은 건너뜀.</summary>
unit Charting.Traces.Surface3D;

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
  /// <summary>3D 곡면 트레이스 렌더러.</summary>
  TChartSurface3DRenderer = class(TChartTrace3DRendererBase)
  public
    /// <summary>프리미티브를 수집기에 모은다(트레이스 간 통합 깊이 정렬용).</summary>
    procedure Collect(const ATrace: TChartTrace; const AScene: TChartScene3D;
      const APrims: TChartPrim3DList); override;
    /// <summary>Z 격자 좌표 도메인(X=열, Y=행, Z=값) 누적 — 점 기반 기본 구현 대체.</summary>
    procedure ExtendBounds(const ATrace: TChartTrace;
      var AXMin, AXMax, AYMin, AYMax, AZMin, AZMax: Double); override;
    /// <summary>컬러바 소스 — 씬 z 범위를 colorscale 로(우선순위 0=최우선).</summary>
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
  Charting.Math3D;
{$ENDREGION}

// 밝기 계수(0..1)를 RGB 에 곱한 색 (알파 유지)
{$REGION 'TChartSurface3DRenderer'}
procedure TChartSurface3DRenderer.Render(const ATrace: TChartTrace; const AScene: TChartScene3D;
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

procedure TChartSurface3DRenderer.ExtendBounds(const ATrace: TChartTrace;
  var AXMin, AXMax, AYMin, AYMax, AZMin, AZMax: Double);
begin
  var LRows := Length(ATrace.Z);
  if LRows = 0 then
  begin
    Exit;
  end;

  // 컬럼 수 = 전 행의 최소 길이 — Collect 와 같은 격자를 본다(jagged 입력의 범위 밖 접근 방지).
  var LCols := Length(ATrace.Z[0]);
  for var R := 1 to LRows - 1 do
  begin
    LCols := Min(LCols, Length(ATrace.Z[R]));
  end;

  // X/Y — 좌표 배열이 있으면 실제 값, 없으면 격자 인덱스
  for var C := 0 to LCols - 1 do
  begin
    var LXv: Double := C;
    if Length(ATrace.X) >= LCols then
    begin
      LXv := ATrace.X[C];
    end;

    AXMin := Min(AXMin, LXv);
    AXMax := Max(AXMax, LXv);
  end;

  for var R := 0 to LRows - 1 do
  begin
    var LYv: Double := R;
    if Length(ATrace.Y) >= LRows then
    begin
      LYv := ATrace.Y[R];
    end;

    AYMin := Min(AYMin, LYv);
    AYMax := Max(AYMax, LYv);
    for var C := 0 to LCols - 1 do
    begin
      var LZv := ATrace.Z[R][C];
      if not IsNan(LZv) then
      begin
        AZMin := Min(AZMin, LZv);
        AZMax := Max(AZMax, LZv);
      end;
    end;
  end;
end;

function TChartSurface3DRenderer.TryGetColorbar(const ATrace: TChartTrace; AZMin, AZMax: Single;
  out AScale: string; out AMin, AMax: Single; out APriority: Integer): Boolean;
begin
  Result := Length(ATrace.Z) > 0;
  AScale := ATrace.Colorscale;
  AMin := AZMin;
  AMax := AZMax;
  APriority := 0;
end;

procedure TChartSurface3DRenderer.Collect(const ATrace: TChartTrace; const AScene: TChartScene3D;
  const APrims: TChartPrim3DList);
begin
  var LRows := Length(ATrace.Z);
  if LRows < 2 then
  begin
    Exit;
  end;

  // 컬럼 수 = 전 행의 최소 길이 — jagged 입력의 범위 밖 접근 방지.
  var LCols := Length(ATrace.Z[0]);
  for var R := 1 to LRows - 1 do
  begin
    LCols := Min(LCols, Length(ATrace.Z[R]));
  end;

  if LCols < 2 then
  begin
    Exit;
  end;

  // z 범위(colorscale 매핑)
  var LZMin := Infinity;
  var LZMax := NegInfinity;
  for var R := 0 to LRows - 1 do
  begin
    for var C := 0 to LCols - 1 do
    begin
      var LV := ATrace.Z[R][C];
      if not IsNan(LV) then
      begin
        LZMin := Min(LZMin, LV);
        LZMax := Max(LZMax, LV);
      end;
    end;
  end;

  if LZMax <= LZMin then
  begin
    LZMax := LZMin + 1;
  end;

  for var R := 0 to LRows - 2 do
  begin
    for var C := 0 to LCols - 2 do
    begin
        var LZ00 := ATrace.Z[R][C];
        var LZ10 := ATrace.Z[R][C + 1];
        var LZ11 := ATrace.Z[R + 1][C + 1];
        var LZ01 := ATrace.Z[R + 1][C];
        if IsNan(LZ00) or IsNan(LZ10) or IsNan(LZ11) or IsNan(LZ01) then
        begin
          Continue;
        end;

        // X/Y 축 좌표 (없으면 인덱스)
        var LXc: Double := C;
        var LXc1: Double := C + 1;
        var LYr: Double := R;
        var LYr1: Double := R + 1;
        if Length(ATrace.X) >= LCols then
        begin
          LXc := ATrace.X[C]; LXc1 := ATrace.X[C + 1];
        end;

        if Length(ATrace.Y) >= LRows then
        begin
          LYr := ATrace.Y[R]; LYr1 := ATrace.Y[R + 1];
        end;

        var LP00 := Vec3(LXc, LYr, LZ00);
        var LP10 := Vec3(LXc1, LYr, LZ10);
        var LP11 := Vec3(LXc1, LYr1, LZ11);
        var LP01 := Vec3(LXc, LYr1, LZ01);

        // 정규화 공간 법선(조명 안정성) — 셀 대각 두 모서리의 외적
        var LN00 := AScene.Normalize(LP00);
        var LN10 := AScene.Normalize(LP10);
        var LN01 := AScene.Normalize(LP01);
        var LNormal := (LN10 - LN00).Cross(LN01 - LN00).Normalize;
        var LShade := CPSurfaceShade(LNormal);

        // 셀 평균값 색
        var LAvgZ := (LZ00 + LZ10 + LZ11 + LZ01) * 0.25;
        var LBase := CPColorscale(ATrace.Colorscale, (LAvgZ - LZMin) / (LZMax - LZMin));
        var LColor := CPScaleBrightness(LBase, LShade);

        var LPr00 := AScene.ProjectData(LP00);
        var LPr10 := AScene.ProjectData(LP10);
        var LPr11 := AScene.ProjectData(LP11);
        var LPr01 := AScene.ProjectData(LP01);
        if LPr00.Behind or LPr10.Behind or LPr11.Behind or LPr01.Behind then
        begin
          Continue;
        end;

        // 두 삼각형 (00-10-11, 00-11-01) — 통합 수집기에 추가
        APrims.AddTriangle(LPr00.Screen, LPr10.Screen, LPr11.Screen,
          (LPr00.Depth + LPr10.Depth + LPr11.Depth) / 3, LColor);
        APrims.AddTriangle(LPr00.Screen, LPr11.Screen, LPr01.Screen,
          (LPr00.Depth + LPr11.Depth + LPr01.Depth) / 3, LColor);
      end;
    end;
end;
{$ENDREGION}

initialization
  TChartTrace3DRegistry.RegisterRenderer('surface', TChartSurface3DRenderer.Create);

end.
