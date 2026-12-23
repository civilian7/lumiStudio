/// <summary>carpet 트레이스 — (a,b) 파라미터 격자를 (x,y) 직교좌표로 워핑한 좌표계.
/// X 격자는 Z[a행][b열], Y 격자는 YGrid[a행][b열]. 상수 a·상수 b 격자선을 그린다.
/// 직교 스케일(XScale/YScale) 사용. 'carpet' 자가 등록.</summary>
unit Charting.Traces.Carpet;

interface

{$REGION 'uses'}
uses
  Charting.Trace,
  Charting.Pipeline,
  Vcl.Canvas;
{$ENDREGION}

type
  /// <summary>carpet 트레이스의 IChartTraceRenderer 구현.</summary>
  TChartCarpetRenderer = class(TInterfacedObject, IChartTraceRenderer)
  public
    /// <summary>Z 격자의 각 행과 각 열을 이어 격자선을 그린다. 두 격자 중 작은 크기까지만 쓴다.</summary>
    procedure Render(const ATrace: TChartTrace; const ACtx: TChartRenderContext;
      const ACanvas: TCanvasBase);
  end;

implementation

{$REGION 'uses'}
uses
  System.Math,
  Charting.Types;
{$ENDREGION}

const
  CP_CARPET_LINE: TChartColor = (Value: $FF4C78A8);
  CP_CARPET_WIDTH = 1.2;

{$REGION 'TChartCarpetRenderer'}
procedure TChartCarpetRenderer.Render(const ATrace: TChartTrace; const ACtx: TChartRenderContext;
  const ACanvas: TCanvasBase);
begin
  var LXg := ATrace.Z;       // X 직교좌표 격자
  var LYg := ATrace.YGrid;   // Y 직교좌표 격자
  var LNa := Min(Length(LXg), Length(LYg));
  if LNa < 2 then
  begin
    Exit;
  end;

  // 열 수 = 두 격자 전 행의 최소 길이 — jagged 입력의 범위 밖 접근 방지.
  var LNb := Min(Length(LXg[0]), Length(LYg[0]));
  for var R := 1 to LNa - 1 do
  begin
    LNb := Min(LNb, Min(Length(LXg[R]), Length(LYg[R])));
  end;

  if LNb < 2 then
  begin
    Exit;
  end;

  // 상수 a 격자선 — 각 a행을 b 방향으로 잇는다
  for var IA := 0 to LNa - 1 do
  begin
    ACanvas.BeginPath;
    for var IB := 0 to LNb - 1 do
    begin
      var LPx := ACtx.XScale.Map(LXg[IA][IB]);
      var LPy := ACtx.YScale.Map(LYg[IA][IB]);
      if IB = 0 then
      begin
        ACanvas.MoveTo(LPx, LPy);
      end
      else
      begin
        ACanvas.LineTo(LPx, LPy);
      end;
    end;

    ACanvas.StrokePath(CP_CARPET_LINE, CP_CARPET_WIDTH);
  end;

  // 상수 b 격자선 — 각 b열을 a 방향으로 잇는다
  for var IB := 0 to LNb - 1 do
  begin
    ACanvas.BeginPath;
    for var IA := 0 to LNa - 1 do
    begin
      var LPx := ACtx.XScale.Map(LXg[IA][IB]);
      var LPy := ACtx.YScale.Map(LYg[IA][IB]);
      if IA = 0 then
      begin
        ACanvas.MoveTo(LPx, LPy);
      end
      else
      begin
        ACanvas.LineTo(LPx, LPy);
      end;
    end;

    ACanvas.StrokePath(CP_CARPET_LINE, CP_CARPET_WIDTH);
  end;
end;
{$ENDREGION}

initialization
  TChartTraceRegistry.RegisterRenderer('carpet', TChartCarpetRenderer.Create);

end.
