/// <summary>radialbar 트레이스 — 값마다 둥근 고리 하나. 12시에서 시계 방향으로 값만큼 돌고, 바깥 고리가 첫 값이다.
/// 스케일 미사용(plot 영역의 가운데). colorway 순환. 'radialbar' 자가 등록.</summary>
unit Charting.Traces.RadialBar;

interface

{$REGION 'uses'}
uses
  Charting.Trace,
  Charting.Pipeline,
  Vcl.Canvas;
{$ENDREGION}

type
  /// <summary>radialbar 트레이스의 IChartTraceRenderer 구현.</summary>
  /// <remarks>
  ///   가득 찬 고리는 세 사분면(270도)이다 — 남은 사분면에 고리의 이름과 값을 적는다.
  ///   끝값은 <c>Base[0]</c> 이고, 없거나 0 이하이면 값 가운데 가장 큰 것이다.
  ///   가운데 구멍은 <c>Hole</c>(반지름의 비, 0 이하이면 0.3)이다.
  /// </remarks>
  TChartRadialBarRenderer = class(TInterfacedObject, IChartTraceRenderer)
  public
    procedure Render(const ATrace: TChartTrace; const ACtx: TChartRenderContext;
      const ACanvas: TCanvasBase);
  end;

/// <summary>고리 하나가 도는 각(라디안). 값이 끝값을 넘으면 가득 찬 고리, 0 이하이거나 수가 아니면 0.</summary>
function RadialBarSweep(AValue, AMax: Double): Single;

implementation

{$REGION 'uses'}
uses
  System.Math,
  System.SysUtils,
  System.Types,
  Charting.Types,
  Charting.Color,
  Charting.Traces.Common;
{$ENDREGION}

const
  { 가득 찬 고리: 세 사분면 }
  FULL_SWEEP = 1.5 * Pi;
  { 12시 }
  START_ANGLE = -0.5 * Pi;

function RadialBarSweep(AValue, AMax: Double): Single;
begin
  if not (IsFinite(AValue) and IsFinite(AMax)) or (AValue <= 0) or (AMax <= 0) then
  begin
    Exit(0);
  end;

  Result := Min(AValue / AMax, 1) * FULL_SWEEP;
end;

{$REGION 'TChartRadialBarRenderer'}
procedure TChartRadialBarRenderer.Render(const ATrace: TChartTrace; const ACtx: TChartRenderContext;
  const ACanvas: TCanvasBase);
begin
  var LCount := Length(ATrace.Y);
  if LCount = 0 then
  begin
    Exit;
  end;

  var LMax: Double := 0;
  if (Length(ATrace.Base) > 0) and IsFinite(ATrace.Base[0]) and (ATrace.Base[0] > 0) then
  begin
    LMax := ATrace.Base[0];
  end
  else
  begin
    for var LValue in ATrace.Y do
    begin
      if IsFinite(LValue) and (LValue > LMax) then
      begin
        LMax := LValue;
      end;
    end;
  end;

  var LPlot := ACtx.PlotRect;
  var LOuter := Min(LPlot.Width, LPlot.Height) * 0.5 * 0.92;
  if LOuter < 8 then
  begin
    Exit;
  end;

  var LHole := if (ATrace.Hole > 0) and (ATrace.Hole < 0.9) then ATrace.Hole else 0.3;
  var LStep := LOuter * (1 - LHole) / LCount;
  var LThick := LStep * 0.72;
  var LCx := (LPlot.Left + LPlot.Right) * 0.5;
  var LCy := (LPlot.Top + LPlot.Bottom) * 0.5;

  ACanvas.SetFont(ACtx.FontName, EnsureRange(LThick * 0.62, 8, 12));
  var LLineH := ACanvas.MeasureText('0').Height;
  for var I := 0 to LCount - 1 do
  begin
    var LRingOuter := LOuter - I * LStep;
    var LRingInner := LRingOuter - LThick;

    { 고리가 갈 길 — 글자 색을 옅게 }
    ACanvas.BeginPath;
    ACanvas.PathArcBand(LCx, LCy, LRingOuter, LRingInner, START_ANGLE, FULL_SWEEP);
    ACanvas.FillPath(ACtx.LabelColor.WithAlphaF(0.1));

    var LSweep := RadialBarSweep(ATrace.Y[I], LMax);
    if LSweep > 0 then
    begin
      ACanvas.BeginPath;
      ACanvas.PathArcBand(LCx, LCy, LRingOuter, LRingInner, START_ANGLE, LSweep);
      ACanvas.FillPath(ColorwayAt(I));
    end;

    { 이름과 값 — 고리가 시작하는 자리의 왼쪽, 비워 둔 사분면에 }
    var LText := '';
    if I < Length(ATrace.Headers) then
    begin
      LText := ATrace.Headers[I] + '  ';
    end;

    if IsFinite(ATrace.Y[I]) then
    begin
      LText := LText + FormatFloat('#,##0.##', ATrace.Y[I]);
    end;

    ACanvas.DrawText(LText.Trim, LCx - 8, LCy - (LRingOuter + LRingInner) * 0.5 - LLineH * 0.5, ACtx.LabelColor,
      ctaRight);
  end;
end;
{$ENDREGION}

initialization
  TChartTraceRegistry.RegisterRenderer('radialbar', TChartRadialBarRenderer.Create,
    [cptNonCartesian, cptItemLegend]);

end.
