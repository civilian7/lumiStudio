/// <summary>dumbbell 트레이스 — 각 X 위치에서 Finance.Low~High 두 값을 세로 연결선으로 잇고
/// 양 끝에 원 마커(전/후 비교·격차). Low 끝은 Marker.Color, High 끝은 Marker.ColorArray[0](없으면 Fill.Color).
/// 'dumbbell' 자가 등록.</summary>
unit Charting.Traces.Dumbbell;

interface

{$REGION 'uses'}
uses
  Charting.Trace,
  Charting.Pipeline,
  Vcl.Canvas;
{$ENDREGION}

type
  /// <summary>dumbbell 트레이스의 IChartTraceRenderer 구현.</summary>
  TChartDumbbellRenderer = class(TInterfacedObject, IChartTraceRenderer)
  public
    /// <summary>행마다 양 끝에 원 마커를 그려 두 값의 격차를 보여준다.</summary>
    procedure Render(const ATrace: TChartTrace; const ACtx: TChartRenderContext;
      const ACanvas: TCanvasBase);
  end;

implementation

{$REGION 'uses'}
uses
  System.Math,
  Charting.Types;
{$ENDREGION}

{$REGION 'TChartDumbbellRenderer'}
procedure TChartDumbbellRenderer.Render(const ATrace: TChartTrace; const ACtx: TChartRenderContext;
  const ACanvas: TCanvasBase);
begin
  var LLow := ATrace.Finance.Low;
  var LHigh := ATrace.Finance.High;
  var LCount := Min(Length(ATrace.X), Min(Length(LLow), Length(LHigh)));
  if LCount = 0 then
  begin
    Exit;
  end;

  var LRadius := ATrace.Marker.Size * 0.5;
  if LRadius < 2 then
  begin
    LRadius := 4;
  end;

  // High 끝점 색 — 지정 배열 첫 색, 없으면 Fill.Color
  var LHighColor := ATrace.Fill.Color;
  if Length(ATrace.Marker.ColorArray) > 0 then
  begin
    LHighColor := ATrace.Marker.ColorArray[0];
  end;

  var LLineW := ATrace.Line.Width;
  if LLineW <= 0 then
  begin
    LLineW := 3;
  end;

  for var I := 0 to LCount - 1 do
  begin
    if IsNan(ATrace.X[I]) or IsNan(LLow[I]) or IsNan(LHigh[I]) then
    begin
      Continue;
    end;

    var LCx := ACtx.XScale.Map(ATrace.X[I]);
    var LYLow := ACtx.YScale.Map(LLow[I]);
    var LYHigh := ACtx.YScale.Map(LHigh[I]);

    // 연결선(막대) — 두 값 사이
    ACanvas.DrawLine(LCx, LYLow, LCx, LYHigh, ATrace.Line.Color, LLineW);
    // 양 끝 마커
    ACanvas.FillCircle(LCx, LYLow, LRadius, ATrace.Marker.Color);
    ACanvas.FillCircle(LCx, LYHigh, LRadius, LHighColor);
  end;
end;
{$ENDREGION}

initialization
  TChartTraceRegistry.RegisterRenderer('dumbbell', TChartDumbbellRenderer.Create,
    [cptHighLowDomain]);

end.
