/// <summary>arrow/quiver 트레이스 — 각 (X,Y)에서 벡터 (U,V)로 화살표.
/// 과학·공학 벡터장 시각화. 화살촉은 끝점 기준 삼각형. 'arrow' 자가 등록.</summary>
unit Charting.Traces.Arrow;

interface

{$REGION 'uses'}
uses
  Charting.Trace,
  Charting.Pipeline,
  Vcl.Canvas;
{$ENDREGION}

type
  /// <summary>'arrow' 트레이스 렌더러. 각 점에서 (U,V) 벡터 방향으로 화살표를 그린다.</summary>
  TChartArrowRenderer = class(TInterfacedObject, IChartTraceRenderer)
  public
    /// <summary>점마다 선분과 끝 화살촉을 그린다. X/Y/U/V 중 NaN 이 있으면 건너뛴다.</summary>
    procedure Render(const ATrace: TChartTrace; const ACtx: TChartRenderContext;
      const ACanvas: TCanvasBase);
  end;

implementation

{$REGION 'uses'}
uses
  System.Math;
{$ENDREGION}

const
  CP_HEAD_LEN = 8;      // 화살촉 길이(px)
  CP_HEAD_ANG = 0.5;    // 화살촉 반각(rad)

{$REGION 'TChartArrowRenderer'}
procedure TChartArrowRenderer.Render(const ATrace: TChartTrace; const ACtx: TChartRenderContext;
  const ACanvas: TCanvasBase);
begin
  var LCount := Min(Length(ATrace.X), Length(ATrace.Y));
  LCount := Min(LCount, Min(Length(ATrace.U), Length(ATrace.V)));
  if LCount = 0 then
  begin
    Exit;
  end;

  for var I := 0 to LCount - 1 do
  begin
    if IsNan(ATrace.X[I]) or IsNan(ATrace.Y[I]) or IsNan(ATrace.U[I]) or IsNan(ATrace.V[I]) then
    begin
      Continue;
    end;

    var LX0 := ACtx.XScale.Map(ATrace.X[I]);
    var LY0 := ACtx.YScale.Map(ATrace.Y[I]);
    var LX1 := ACtx.XScale.Map(ATrace.X[I] + ATrace.U[I]);
    var LY1 := ACtx.YScale.Map(ATrace.Y[I] + ATrace.V[I]);

    ACanvas.DrawLine(LX0, LY0, LX1, LY1, ATrace.Line.Color, ATrace.Line.Width);

    // 화살촉 — 끝점에서 화살 방향 반대로 두 날개
    var LAngle := ArcTan2(LY1 - LY0, LX1 - LX0);
    var LWa := LAngle + Pi - CP_HEAD_ANG;
    var LWb := LAngle + Pi + CP_HEAD_ANG;
    ACanvas.DrawLine(LX1, LY1, LX1 + Cos(LWa) * CP_HEAD_LEN, LY1 + Sin(LWa) * CP_HEAD_LEN,
      ATrace.Line.Color, ATrace.Line.Width);
    ACanvas.DrawLine(LX1, LY1, LX1 + Cos(LWb) * CP_HEAD_LEN, LY1 + Sin(LWb) * CP_HEAD_LEN,
      ATrace.Line.Color, ATrace.Line.Width);
  end;
end;
{$ENDREGION}

initialization
  TChartTraceRegistry.RegisterRenderer('arrow', TChartArrowRenderer.Create);

end.
