/// <summary>smith chart — 정규화 임피던스 z=r+jx (X=r, Y=x) 를 반사계수 Γ=(z-1)/(z+1)로
/// 단위원 안에 배치. 등저항 원·실축 격자 + 데이터 점. 'smith' 자가 등록.</summary>
unit Charting.Traces.Smith;

interface

{$REGION 'uses'}
uses
  Charting.Trace,
  Charting.Pipeline,
  Vcl.Canvas;
{$ENDREGION}

type
  /// <summary>smith chart 트레이스 렌더러 구현.</summary>
  TChartSmithRenderer = class(TInterfacedObject, IChartTraceRenderer)
  public
    /// <summary>Smith 격자(단위원, 실축, 저항 원)를 그린 뒤 데이터를 Γ 평면에 그린다.</summary>
    procedure Render(const ATrace: TChartTrace; const ACtx: TChartRenderContext;
      const ACanvas: TCanvasBase);
  end;

implementation

{$REGION 'uses'}
uses
  System.Math,
  Charting.Types,
  Charting.Traces.Common;
{$ENDREGION}

const
  CP_GRID: TChartColor = (Value: $FFDDDDDD);
  CP_AXIS: TChartColor = (Value: $FFAAAAAA);

{$REGION 'TChartSmithRenderer'}
procedure TChartSmithRenderer.Render(const ATrace: TChartTrace; const ACtx: TChartRenderContext;
  const ACanvas: TCanvasBase);
const
  CRValues: array[0..4] of Double = (0.2, 0.5, 1, 2, 5);
begin
  var LPlot := ACtx.PlotRect;
  var LCx := (LPlot.Left + LPlot.Right) * 0.5;
  var LCy := (LPlot.Top + LPlot.Bottom) * 0.5;
  var LR := Min(LPlot.Width, LPlot.Height) * 0.5 * 0.9;

  // 단위원 경계
  CPStrokeCircle(ACanvas, LCx, LCy, LR, CP_AXIS, 1);
  // 실축
  ACanvas.DrawLine(LCx - LR, LCy, LCx + LR, LCy, CP_AXIS, 1);

  // 등저항 원: 중심 (r/(1+r), 0), 반지름 1/(1+r) (Γ 공간)
  for var R in CRValues do
  begin
    var LGCx := R / (1 + R);
    var LGRad := 1 / (1 + R);
    CPStrokeCircle(ACanvas, LCx + LGCx * LR, LCy, LGRad * LR, CP_GRID, 1);
  end;

  // 데이터 점 — Γ=(z-1)/(z+1)
  var LCount := Min(Length(ATrace.X), Length(ATrace.Y));
  var LRad := ATrace.Marker.Size * 0.5;
  if LRad < 2 then
  begin
    LRad := 4;
  end;

  for var I := 0 to LCount - 1 do
  begin
    var LRe := ATrace.X[I];   // r
    var LIm := ATrace.Y[I];   // x
    if IsNan(LRe) or IsNan(LIm) then
    begin
      Continue;
    end;

    var LDen := Sqr(LRe + 1) + Sqr(LIm);
    if LDen <= 0 then
    begin
      Continue;
    end;

    var LGRe := (Sqr(LRe) - 1 + Sqr(LIm)) / LDen;
    var LGIm := 2 * LIm / LDen;
    var LPx := LCx + LGRe * LR;
    var LPy := LCy - LGIm * LR;   // 화면 y 반전
    ACanvas.FillCircle(LPx, LPy, LRad, ATrace.Marker.Color);
  end;
end;
{$ENDREGION}

initialization
  TChartTraceRegistry.RegisterRenderer('smith', TChartSmithRenderer.Create, [cptNonCartesian]);

end.
