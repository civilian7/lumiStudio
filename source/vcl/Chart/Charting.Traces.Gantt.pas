/// <summary>gantt 트레이스 — 각 작업의 가로 막대(X=시작, Finance.High=종료, Y=행).
/// Finance.Low[i](분기점)가 있으면 start~mid=Fill.Color, mid~end=Fill.Color2 2색 세그먼트.
/// Headers[i] 가 있으면 막대 중앙에 라벨. Marker.ColorArray[i] 로 막대별 개별 색. 'gantt' 자가 등록.</summary>
unit Charting.Traces.Gantt;

interface

{$REGION 'uses'}
uses
  Charting.Trace,
  Charting.Pipeline,
  Vcl.Canvas;
{$ENDREGION}

type
  /// <summary>gantt 트레이스의 IChartTraceRenderer 구현.</summary>
  TChartGanttRenderer = class(TInterfacedObject, IChartTraceRenderer)
  public
    /// <summary>작업 막대를 start 에서 end 까지 그린다. 분기점이 있으면 두 색으로 나누고 Headers 라벨을 가운데에 찍는다.</summary>
    procedure Render(const ATrace: TChartTrace; const ACtx: TChartRenderContext;
      const ACanvas: TCanvasBase);
  end;

implementation

{$REGION 'uses'}
uses
  System.Math,
  System.Types,
  Charting.Types,
  Charting.Color;
{$ENDREGION}

const
  CP_GANTT_C1: TChartColor = (Value: $FFE6A817);   // 주작업(금색)
  CP_GANTT_C2: TChartColor = (Value: $FF5470C6);   // 버퍼/실제(파랑)

{$REGION 'TChartGanttRenderer'}
procedure TChartGanttRenderer.Render(const ATrace: TChartTrace; const ACtx: TChartRenderContext;
  const ACanvas: TCanvasBase);
begin
  var LHigh := ATrace.Finance.High;
  var LLow := ATrace.Finance.Low;
  var LCount := Min(Length(ATrace.X), Min(Length(LHigh), Length(ATrace.Y)));
  if LCount = 0 then
  begin
    Exit;
  end;

  var LHasMid := Length(LLow) >= LCount;
  var LHasLabel := Length(ATrace.Headers) >= LCount;

  // 막대 색 — 기본은 Fill.Color(미지정 muted blue 면 금색으로), 2색 세그먼트 색은 Fill.Color2.
  var LC1 := ATrace.Fill.Color;
  if LC1 = CP_DEFAULT_SERIES_COLOR then
  begin
    LC1 := CP_GANTT_C1;
  end;

  var LC2 := ATrace.Fill.Color2;
  if LC2 = SCArgb(0) then
  begin
    LC2 := CP_GANTT_C2;
  end;

  // 행 1단위 픽셀 높이의 60% 가 막대 높이
  var LUnitPx := Abs(ACtx.YScale.Map(0) - ACtx.YScale.Map(1));
  var LHalfH := LUnitPx * 0.3;
  if LHalfH < 2 then
  begin
    LHalfH := 2;
  end;

  if LHasLabel then
  begin
    ACanvas.SetFont(ACtx.FontName, 10);
  end;

  for var I := 0 to LCount - 1 do
  begin
    if IsNan(ATrace.X[I]) or IsNan(LHigh[I]) or IsNan(ATrace.Y[I]) then
    begin
      Continue;
    end;

    var LX0 := ACtx.XScale.Map(ATrace.X[I]);
    var LX1 := ACtx.XScale.Map(LHigh[I]);
    var LYc := ACtx.YScale.Map(ATrace.Y[I]);
    var LLeft := Min(LX0, LX1);
    var LRight := Max(LX0, LX1);
    var LTop := LYc - LHalfH;
    var LBot := LYc + LHalfH;

    // 막대별 개별 색(ColorArray) 우선, 없으면 기본 2색 체계
    var LBarC1 := LC1;
    if (I <= High(ATrace.Marker.ColorArray)) and (ATrace.Marker.ColorArray[I] <> SCArgb(0)) then
    begin
      LBarC1 := ATrace.Marker.ColorArray[I];
    end;

    // 분기점(Finance.Low)이 start~end 안이면 2색 세그먼트, 아니면 단색.
    if LHasMid and (not IsNan(LLow[I])) and (LLow[I] > Min(ATrace.X[I], LHigh[I]))
      and (LLow[I] < Max(ATrace.X[I], LHigh[I])) then
    begin
      var LxMid := ACtx.XScale.Map(LLow[I]);
      ACanvas.FillRect(TRectF.Create(LLeft, LTop, LxMid, LBot), LBarC1);
      ACanvas.FillRect(TRectF.Create(LxMid, LTop, LRight, LBot), LC2);
    end
    else
    begin
      ACanvas.FillRect(TRectF.Create(LLeft, LTop, LRight, LBot), LBarC1);
    end;

    // 막대 내 라벨 — 막대 폭보다 텍스트가 크면 클립으로 잘린다.
    if LHasLabel and (ATrace.Headers[I] <> '') then
    begin
      var LRect := TRectF.Create(LLeft, LTop, LRight, LBot);
      ACanvas.PushClip(LRect);
      try
        ACanvas.DrawText(ATrace.Headers[I], (LLeft + LRight) * 0.5, LYc - 7,
          SCArgb($FFFFFFFF), ctaCenter);
      finally
        ACanvas.PopClip;
      end;
    end;
  end;
end;
{$ENDREGION}

initialization
  TChartTraceRegistry.RegisterRenderer('gantt', TChartGanttRenderer.Create);

end.
