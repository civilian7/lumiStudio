/// <summary>3D axis and bounding box rendering: projects the 12 edges of the normalized cube and draws them as lines.
/// Edges far from the camera are faint (back wall), near ones dark.</summary>
unit Charting.Axes3D;

interface

{$REGION 'uses'}
uses
  Charting.Scene3D,
  Vcl.Canvas;
{$ENDREGION}

type
  /// <summary>Static helper that draws the bounding box and axis ticks of a 3D scene.</summary>
  TChartAxes3DRenderer = class
  public
    /// <summary>Draws the bounding box wireframe.</summary>
    class procedure DrawBox(const AScene: TChartScene3D; const ACanvas: TCanvasBase);
    /// <summary>Draws the tick marks and value labels of the three axes (X/Y/Z) on the edges at the min corner.
    /// AFontName is the label font (injected layout font, to avoid hard-coding).</summary>
    class procedure DrawTicks(const AScene: TChartScene3D; const ACanvas: TCanvasBase;
      const AFontName: string = '맑은 고딕');
  end;

implementation

{$REGION 'uses'}
uses
  System.Types,
  Charting.Types,
  Charting.Scale,
  Charting.Math3D;
{$ENDREGION}

const
  BOX: TChartColor = (Value: $FFBBBBBB);
  // 큐브 8 꼭짓점 (정규화 전 0/1 격자 — Normalize 가 [-0.5,0.5]×aspect 로 변환하도록
  // 여기선 데이터 코너를 직접 normalize 큐브 좌표로 줄 수 없으니 ProjectNorm 에 [-0.5,0.5]×aspect 전달)
  CORNERS: array[0..7, 0..2] of Single = (
    (-0.5, -0.5, -0.5), (0.5, -0.5, -0.5), (0.5, 0.5, -0.5), (-0.5, 0.5, -0.5),
    (-0.5, -0.5, 0.5), (0.5, -0.5, 0.5), (0.5, 0.5, 0.5), (-0.5, 0.5, 0.5));
  // 12 모서리 (꼭짓점 인덱스 쌍)
  EDGES: array[0..11, 0..1] of Integer = (
    (0, 1), (1, 2), (2, 3), (3, 0),      // 아랫면
    (4, 5), (5, 6), (6, 7), (7, 4),      // 윗면
    (0, 4), (1, 5), (2, 6), (3, 7));     // 기둥

{$REGION 'TChartAxes3DRenderer'}
class procedure TChartAxes3DRenderer.DrawBox(const AScene: TChartScene3D; const ACanvas: TCanvasBase);
begin
  // 각 꼭짓점을 aspect 적용해 투영
  var LScreen: array[0..7] of TChartProjected;
  for var I := 0 to 7 do
  begin
    var LNorm := Vec3(
      CORNERS[I, 0] * AScene.AspectX,
      CORNERS[I, 1] * AScene.AspectY,
      CORNERS[I, 2] * AScene.AspectZ);
    LScreen[I] := AScene.ProjectNorm(LNorm);
  end;

  for var E := 0 to 11 do
  begin
    var LA := LScreen[EDGES[E, 0]];
    var LB := LScreen[EDGES[E, 1]];
    if LA.Behind or LB.Behind then
    begin
      Continue;
    end;

    ACanvas.DrawLine(LA.Screen.X, LA.Screen.Y, LB.Screen.X, LB.Screen.Y, BOX, 1);
  end;
end;

// 한 축의 [AMin,AMax] 구간 nice 틱을 따라 마크+라벨. AOnAxis(v) → 데이터 좌표
class procedure TChartAxes3DRenderer.DrawTicks(const AScene: TChartScene3D; const ACanvas: TCanvasBase;
  const AFontName: string);
type
  TAxisPick = (apX, apY, apZ);

  procedure DrawOne(AAxis: TAxisPick; AMin, AMax: Single);
  begin
    var LScale := TChartLinearScale.Create;
    try
      LScale.SetDomain(AMin, AMax);
      LScale.SetRange(0, 1);
      for var LTick in LScale.Ticks(5) do
      begin
        if LTick.IsMinor then
        begin
          Continue;
        end;

        // 축별 데이터 좌표 (다른 두 축은 min)
        var LData: TChartVec3;
        case AAxis of
          apX: LData := Vec3(LTick.Value, AScene.YMin, AScene.ZMin);
          apY: LData := Vec3(AScene.XMin, LTick.Value, AScene.ZMin);
        else
          LData := Vec3(AScene.XMin, AScene.YMin, LTick.Value);
        end;

        var LP := AScene.ProjectData(LData);
        if LP.Behind then
        begin
          Continue;
        end;

        ACanvas.FillCircle(LP.Screen.X, LP.Screen.Y, 1.5, BOX);
        ACanvas.DrawText(LTick.Text, LP.Screen.X + 3, LP.Screen.Y - 6, Argb($FF777777));
      end;
    finally
      LScale.Free;
    end;
  end;

begin
  ACanvas.SetFont(AFontName, 9);
  DrawOne(apX, AScene.XMin, AScene.XMax);
  DrawOne(apY, AScene.YMin, AScene.YMax);
  DrawOne(apZ, AScene.ZMin, AScene.ZMax);
end;
{$ENDREGION}

end.
